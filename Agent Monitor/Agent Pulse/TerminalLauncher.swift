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
    private let quietThreshold: TimeInterval = 0.5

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
            PulseLogger.info("liveState: startup → streaming", category: .terminal)
        case .streaming:
            break
        case .quiet:
            liveState = .streaming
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
            PulseLogger.info("quietTimer fired, running prompt detection", category: .terminal)
            self?.runPromptDetection()
        }
    }

    func didReceiveBell() {
        PulseMetrics.increment("bellEvents")
        PulseLogger.info("Bell received", category: .terminal)

        switch liveState {
        case .quiet, .needsApproval:
            runPromptDetection()
        default:
            break
        }
    }

    private func runPromptDetection() {
        guard let snapshot = snapshotLastLines(20) else {
            PulseLogger.warning("runPromptDetection: no terminal buffer available", category: .terminal)
            liveState = .quiet
            return
        }

        PulseLogger.info("runPromptDetection: snapshot (\(snapshot.count) chars): \(String(snapshot.suffix(200)))", category: .terminal)

        if let prompt = TerminalPromptDetector.detect(snapshot) {
            PulseMetrics.increment("promptDetections")
            PulseLogger.info("Prompt detected: \(prompt.questionLine) (\(prompt.options.count) options)", category: .terminal)
            liveState = .needsApproval(prompt: prompt)
        } else {
            PulseLogger.debug("runPromptDetection: no prompt detected", category: .terminal)
            liveState = .quiet
        }
    }

    func terminate() {
        // Send exit command to the shell gracefully
        let exitCmd = Array("exit\n".utf8)
        terminalView?.send(data: exitCmd[...])
        isRunning = false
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

    /// Snapshot the last `lines` rows of the visible terminal buffer as plain text.
    /// Used by the prompt detector after activity quiets. Returns nil if the view
    /// has not been instantiated yet.
    func snapshotLastLines(_ lines: Int = 20) -> String? {
        guard let view = terminalView, let terminal = view.terminal else { return nil }
        let startRow = max(0, terminal.rows - lines)
        let endRow = max(startRow, terminal.rows - 1)
        return terminal.getText(
            start: Position(col: 0, row: startRow),
            end: Position(col: terminal.cols, row: endRow)
        )
    }
    
    deinit {
        terminate()
    }
}
