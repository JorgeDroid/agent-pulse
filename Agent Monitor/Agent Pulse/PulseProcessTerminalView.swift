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

    override init(frame: CGRect) {
        super.init(frame: frame)
        notifyUpdateChanges = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        notifyUpdateChanges = true
    }

    override func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        onOutput?()
    }

    override func scrolled(source: TerminalView, position: Double) {
        onOutput?()
    }

    /// Overridden against `Terminal` (lowercase), not `TerminalView`. SwiftTerm's
    /// `MacTerminalView.bell(source: Terminal)` is the actual hook fired by the
    /// escape-sequence parser; the `TerminalViewDelegate.bell(source: TerminalView)`
    /// path is the downstream re-broadcast, which has only a default extension impl.
    override func bell(source: Terminal) {
        super.bell(source: source)
        onBell?()
    }
}
