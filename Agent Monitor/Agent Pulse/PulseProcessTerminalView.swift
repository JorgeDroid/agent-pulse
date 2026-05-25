import AppKit
import SwiftTerm

/// `LocalProcessTerminalView` consumes the `TerminalViewDelegate` slot and only
/// forwards a subset of methods (size/title/dir/termination) to `processDelegate`.
/// In particular `rangeChanged`, `scrolled`, and `bell` are intercepted and dropped
/// before any application code can react — which broke the buffer-driven prompt
/// detector. See [[009-pulse-process-terminal-view]] for the full root cause.
///
/// This subclass overrides those methods to forward to closure handlers owned by
/// `TerminalLauncher` and flips `notifyUpdateChanges = true` so `rangeChanged`
/// actually fires.
final class PulseProcessTerminalView: LocalProcessTerminalView {
    /// Fired on `rangeChanged` and `scrolled` — any visible buffer movement.
    var onOutput: (() -> Void)?

    /// Fired on `bell` (BEL character from the child process). Coincides with
    /// Claude Code rendering a permission prompt.
    var onBell: (() -> Void)?

    /// Fired when the subprocess exits (user types `exit`, claude exits, or kill).
    /// Used by `TerminalLauncher` to flip `isRunning=false` and by
    /// `ClaudeLogMonitor` to transition the agent to `.completed`.
    var onProcessExit: ((Int32?) -> Void)?

    private var rangeChangedCount = 0
    private var bellCount = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        notifyUpdateChanges = true
        NSLog("[Pulse] PulseProcessTerminalView init, notifyUpdateChanges=\(notifyUpdateChanges)")
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        notifyUpdateChanges = true
        NSLog("[Pulse] PulseProcessTerminalView init(coder), notifyUpdateChanges=\(notifyUpdateChanges)")
    }

    override func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        rangeChangedCount += 1
        if rangeChangedCount <= 5 || rangeChangedCount % 50 == 0 {
            NSLog("[Pulse] rangeChanged #\(rangeChangedCount) y=\(startY)..\(endY) handler=\(onOutput != nil)")
        }
        onOutput?()
    }

    override func scrolled(source: TerminalView, position: Double) {
        NSLog("[Pulse] scrolled position=\(position) handler=\(onOutput != nil)")
        onOutput?()
    }

    /// Overridden against `Terminal` (lowercase), not `TerminalView`. SwiftTerm's
    /// `MacTerminalView.bell(source: Terminal)` is the actual hook fired by the
    /// escape-sequence parser; the `TerminalViewDelegate.bell(source: TerminalView)`
    /// path is the downstream re-broadcast, which has only a default extension impl.
    override func bell(source: Terminal) {
        bellCount += 1
        NSLog("[Pulse] bell #\(bellCount) handler=\(onBell != nil)")
        super.bell(source: source)
        onBell?()
    }

    override func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        NSLog("[Pulse] processTerminated exitCode=\(exitCode ?? -1) handler=\(onProcessExit != nil)")
        super.processTerminated(source, exitCode: exitCode)
        onProcessExit?(exitCode)
    }
}
