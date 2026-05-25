import Foundation
import AppKit
import SwiftTerm
import Combine

enum LiveTerminalState: Equatable {
    case startup
    case streaming
    case quiet
    case needsApproval(prompt: DetectedPrompt)
}

class TerminalLauncher: ObservableObject {
    private(set) var terminalView: PulseProcessTerminalView?
    private let directory: URL
    private let startupCommand: String?
    @Published var isRunning: Bool = false
    @Published private(set) var liveState: LiveTerminalState = .startup
    private(set) var lastOutputAt: Date = .distantPast
    private var quietTimer: Timer?
    private var streamingDetectionTimer: Timer?
    private let quietThreshold: TimeInterval = 0.5
    /// Period for re-running prompt detection while in .streaming state.
    /// Needed because Claude Code's TUI redraws continuously (cursor blink,
    /// progress spinner), so the quiet-timer path never fires during a live
    /// prompt and we'd otherwise miss it forever.
    private let streamingDetectionPeriod: TimeInterval = 1.0
    private var lastDetectionRunAt: Date = .distantPast

    init(directory: URL, startupCommand: String? = nil) {
        self.directory = directory
        self.startupCommand = startupCommand
    }

    /// Returns the launcher's persistent terminal NSView, creating it (and starting the
    /// shell process + startup command) on first call. Subsequent calls reuse the same
    /// view so SwiftUI can tear down and re-instantiate `NativeTerminalView` on tab
    /// switches without re-starting the process or re-sending the startup command.
    ///
    /// Uses `PulseProcessTerminalView` (subclass) so `rangeChanged` / `scrolled` / `bell`
    /// are routed to closures wired below — `LocalProcessTerminalView` swallows these
    /// callbacks and they never reach `processDelegate`. See decisions/009.
    func makeOrReuseView(processDelegate: LocalProcessTerminalViewDelegate) -> PulseProcessTerminalView {
        if let existing = terminalView {
            existing.processDelegate = processDelegate
            return existing
        }
        let view = PulseProcessTerminalView(frame: .zero)
        view.processDelegate = processDelegate
        view.onOutput = { [weak self] in self?.didReceiveOutput() }
        view.onBell = { [weak self] in self?.didReceiveBell() }
        view.onProcessExit = { [weak self] code in
            PulseLogger.info("Terminal process exited code=\(code ?? -1)", category: .terminal)
            DispatchQueue.main.async { self?.isRunning = false }
        }
        self.terminalView = view
        startProcess()
        if let cmd = startupCommand {
            sendStartupCommand(cmd)
        }
        return view
    }

    private func sendStartupCommand(_ command: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let tv = self?.terminalView else { return }
            let data = Array((command + "\n").utf8)
            tv.send(data: data[...])
        }
    }
    
    private func startProcess() {
        guard let terminalView = terminalView else { return }

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let shellName = URL(fileURLWithPath: shell).lastPathComponent
        // argv[0] with leading dash is the Unix convention that tells the shell it is a login shell
        let loginExecName = "-\(shellName)"

        let workingDirectory = directory.path

        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "xterm-256color"
        environment["COLORTERM"] = "truecolor"
        environment["TERM_PROGRAM"] = "AgentPulse"
        // Ensure HOME/USER are set so shell rc files are found
        if environment["HOME"] == nil {
            environment["HOME"] = NSHomeDirectory()
        }
        if environment["USER"] == nil {
            environment["USER"] = NSUserName()
        }
        environment["SHELL"] = shell

        let envStrings = environment.map { "\($0.key)=\($0.value)" }

        terminalView.startProcess(
            executable: shell,
            args: [],
            environment: envStrings,
            execName: loginExecName,
            currentDirectory: workingDirectory
        )
        DispatchQueue.main.async { self.isRunning = true }
    }
    
    func didReceiveOutput() {
        PulseMetrics.increment("terminalActivityEvents")
        lastOutputAt = Date()

        switch liveState {
        case .startup:
            liveState = .streaming
            NSLog("[Pulse] liveState: startup → streaming")
            PulseLogger.info("liveState: startup → streaming", category: .terminal)
        case .streaming:
            break
        case .quiet:
            liveState = .streaming
            NSLog("[Pulse] liveState: quiet → streaming")
            PulseLogger.info("liveState: quiet → streaming", category: .terminal)
        case .needsApproval:
            // Don't leave .needsApproval on spurious output — the prompt text
            // is still in the buffer. Reschedule the quiet timer; the next
            // detection run will re-evaluate and transition if the prompt
            // actually disappeared.
            PulseLogger.info("liveState: staying needsApproval, rescheduling timer", category: .terminal)
        }

        quietTimer?.invalidate()
        quietTimer = Timer.scheduledTimer(withTimeInterval: quietThreshold, repeats: false) { [weak self] _ in
            NSLog("[Pulse] quietTimer fired, running prompt detection")
            PulseLogger.info("quietTimer fired, running prompt detection", category: .terminal)
            self?.runPromptDetection()
        }

        // Claude Code's TUI redraws continuously, so the quiet timer rarely
        // fires while a prompt is on screen. Run detection periodically during
        // streaming too — debounced via lastDetectionRunAt so we don't thrash.
        if streamingDetectionTimer == nil {
            streamingDetectionTimer = Timer.scheduledTimer(withTimeInterval: streamingDetectionPeriod, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                if case .needsApproval = self.liveState { return } // already detected
                if Date().timeIntervalSince(self.lastDetectionRunAt) < self.streamingDetectionPeriod * 0.5 { return }
                NSLog("[Pulse] streamingDetectionTimer fired, running prompt detection")
                self.runPromptDetection()
            }
        }
    }

    func didReceiveBell() {
        PulseMetrics.increment("bellEvents")
        NSLog("[Pulse] Bell received (state=\(liveState))")
        PulseLogger.info("Bell received", category: .terminal)

        // Claude Code rings the BEL when it puts up a permission prompt, but the
        // launcher may be in any state (startup, streaming, quiet, …). Always
        // run detection — it's cheap and the prompt may be visible regardless.
        runPromptDetection()
    }

    private func runPromptDetection() {
        lastDetectionRunAt = Date()
        guard let snapshot = snapshotLastLines(60) else {
            NSLog("[Pulse] runPromptDetection: NO terminal buffer available")
            PulseLogger.warning("runPromptDetection: no terminal buffer available", category: .terminal)
            liveState = .quiet
            return
        }

        let hasMarker = snapshot.contains("Do you want to proceed?")
        NSLog("[Pulse] runPromptDetection: snapshot=\(snapshot.count) chars, hasMarker=\(hasMarker)")
        if !hasMarker {
            // Dump the entire snapshot so we can see what's actually in the buffer
            // versus what the user sees on screen.
            PulseLogger.warning("runPromptDetection: marker MISSING. FULL snapshot follows:\n\(snapshot)", category: .terminal)
        } else {
            PulseLogger.info("runPromptDetection: snapshot (\(snapshot.count) chars), hasMarker=true: tail=\(String(snapshot.suffix(500)))", category: .terminal)
        }

        if let prompt = TerminalPromptDetector.detect(snapshot) {
            PulseMetrics.increment("promptDetections")
            NSLog("[Pulse] Prompt DETECTED: \(prompt.options.count) options")
            PulseLogger.info("Prompt detected: \(prompt.questionLine) (\(prompt.options.count) options)", category: .terminal)
            liveState = .needsApproval(prompt: prompt)
            streamingDetectionTimer?.invalidate()
            streamingDetectionTimer = nil
        } else {
            NSLog("[Pulse] runPromptDetection: no prompt detected (hasMarker=\(hasMarker))")
            PulseLogger.info("runPromptDetection: no prompt detected (hasMarker=\(hasMarker))", category: .terminal)
            liveState = .quiet
        }
    }

    func terminate() {
        // Send exit command to the shell gracefully
        let exitCmd = Array("exit\n".utf8)
        terminalView?.send(data: exitCmd[...])
        isRunning = false
        quietTimer?.invalidate()
        quietTimer = nil
        streamingDetectionTimer?.invalidate()
        streamingDetectionTimer = nil
    }

    /// Writes raw text into the PTY (e.g. an option keystroke "1\n" to answer a
    /// Claude Code permission prompt). No-op if the view hasn't been instantiated yet.
    func send(text: String) {
        guard let view = terminalView else {
            PulseLogger.warning("send(text:) called with no terminal view", category: .terminal)
            return
        }
        let bytes = Array(text.utf8)
        view.send(data: bytes[...])
        PulseLogger.debug("PTY write: \(text.count) bytes", category: .terminal)
    }

    /// Snapshot the last `lines` rows of the **visible** terminal buffer as plain text.
    /// Used by the prompt detector. Returns nil if the view has not been instantiated yet.
    ///
    /// `terminal.getText` takes BUFFER-absolute row indices (yDisp + offset), not
    /// screen-relative ones. Using `terminal.rows` directly grabs the top N rows of
    /// the buffer (scrollback), not the bottom of the visible area — which silently
    /// broke the detector before. Anchor to `buffer.yDisp + terminal.rows - 1`.
    func snapshotLastLines(_ lines: Int = 60) -> String? {
        guard let view = terminalView, let terminal = view.terminal else { return nil }
        let yDisp = terminal.buffer.yDisp
        let bottomRow = yDisp + terminal.rows - 1
        let startRow = max(0, bottomRow - lines + 1)
        let text = terminal.getText(
            start: Position(col: 0, row: startRow),
            end: Position(col: terminal.cols, row: bottomRow)
        )
        NSLog("[Pulse] snapshot rows \(startRow)..\(bottomRow) (yDisp=\(yDisp), rows=\(terminal.rows), cols=\(terminal.cols)) → \(text.count) chars")
        PulseLogger.debug("snapshotLastLines: rows \(startRow)-\(bottomRow) (yDisp=\(yDisp), rows=\(terminal.rows), cols=\(terminal.cols)), got \(text.count) chars", category: .terminal)
        return text
    }
    
    deinit {
        terminate()
    }
}
