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
    @Published var probe: TerminalActivityProbe!
    private(set) var lastOutputAt: Date = .distantPast
    private var cancellables = Set<AnyCancellable>()

    init(directory: URL, startupCommand: String? = nil) {
        self.directory = directory
        self.startupCommand = startupCommand
        
        let detectors: [TerminalSignalDetector] = [
            ProcessGoneDetector(),
            ClaudeAskUserQuestionDetector(),
            AntigravityPromptDetector(),
            OpenCodePromptDetector(),
            ShellPromptDetector(),
            ClaudeTurnFooterDetector(),
            CompletionPhraseDetector()
        ]
        
        self.probe = TerminalActivityProbe(detectors: detectors) { [weak self] in
            self?.snapshotLastRows(20) ?? []
        }
        
        // Wire probe's observedState publisher to liveState for backward compatibility
        self.probe.$observedState
            .map { observed -> LiveTerminalState in
                switch observed {
                case .working:
                    return .streaming
                case .waiting(let hint):
                    if hint.kind == .toolApproval {
                        let prompt = DetectedPrompt(
                            questionLine: hint.rawSnippet ?? "Action approval required",
                            options: (hint.approvalOptions ?? []).enumerated().map { index, option in
                                ApprovalOption(id: UUID().uuidString, label: option, payload: "\(index + 1)", isDefault: index == 0)
                            },
                            footerSeen: true
                        )
                        return .needsApproval(prompt: prompt)
                    } else {
                        return .quiet
                    }
                case .done:
                    return .quiet
                }
            }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.liveState = state
            }
            .store(in: &cancellables)
    }
    
    func snapshotLastRows(_ count: Int = 20) -> [String] {
        return snapshotLastLines(count)?.components(separatedBy: "\n") ?? []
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
            DispatchQueue.main.async {
                self?.isRunning = false
                self?.probe.notifyProcessTerminated()
            }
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
        probe.notifyBytes()
    }

    func didReceiveBell() {
        PulseMetrics.increment("bellEvents")
        PulseLogger.info("Bell received", category: .terminal)
        probe.notifyBell()
    }

    func terminate() {
        // Send exit command to the shell gracefully
        let exitCmd = Array("exit\n".utf8)
        terminalView?.send(data: exitCmd[...])
        isRunning = false
        probe.shutdown()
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
