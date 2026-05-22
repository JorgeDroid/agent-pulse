import Foundation
import SwiftTerm
import Combine

class TerminalLauncher: ObservableObject {
    private var terminalView: LocalProcessTerminalView?
    private let directory: URL
    @Published var isRunning: Bool = false
    
    init(directory: URL) {
        self.directory = directory
    }
    
    func setup(view: LocalProcessTerminalView) {
        self.terminalView = view
        startProcess()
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
    
    func terminate() {
        // Send exit command to the shell gracefully
        let exitCmd = Array("exit\n".utf8)
        terminalView?.send(data: exitCmd[...])
        isRunning = false
    }
    
    deinit {
        terminate()
    }
}
