# 009 — `PulseProcessTerminalView` subclass for SwiftTerm callback forwarding

**Status**: Accepted (2026-05-23)
**Related**: [[008-buffer-driven-status]], [[007-approval-flow-incomplete]], [[006-terminallauncher-owns-nsview]]

## Context

Phase B of [[008-buffer-driven-status]] wired `rangeChanged`, `scrolled`, `bell`, and `requestRedraw` on the `NativeTerminalView.Coordinator` (which conforms to both `LocalProcessTerminalViewDelegate` and `TerminalViewDelegate`). Manual verification (2026-05-23) showed the widget stayed Blue (Idle) while the terminal clearly displayed `Do you want to proceed?`. None of the activity callbacks fired. The bug had been silent because there was no log to indicate "buffer detector never observed any output."

## Root cause

`LocalProcessTerminalView` (SwiftTerm 1.13) is **not** a thin pass-through to `processDelegate`. In `MacLocalTerminalView.swift`:

- Line 85 (`setup()`): `terminalDelegate = self` — `LocalProcessTerminalView` consumes the entire `TerminalViewDelegate` slot.
- Line 149: `open func rangeChanged(...) { }` — empty stub. Not forwarded.
- Line 145: `open func scrolled(...) { // noting }` — empty stub. Not forwarded.
- `bell` is **not** overridden, so the protocol's default extension runs (`NSSound.beep()`). Not forwarded.

Only `sizeChanged`, `setTerminalTitle`, `hostCurrentDirectoryUpdate`, and `processTerminated` are explicitly forwarded to `processDelegate`. The class docstring (lines 56–66) even warns: *"If you must change the `delegate` make sure that you proxy the values in your implementation … If you want additional control over the delegate methods implemented in this class, you can subclass this and override the methods."*

Additionally, `notifyUpdateChanges` defaults to `false` (`MacTerminalView.swift:617`). Without setting it `true`, `rangeChanged` would never be invoked even by a correctly-wired delegate.

## Decision

Introduce a `PulseProcessTerminalView: LocalProcessTerminalView` subclass that:

1. Sets `notifyUpdateChanges = true` so `rangeChanged` actually fires.
2. Overrides `rangeChanged`, `scrolled`, and `bell` to invoke closure handlers (`onOutput`, `onBell`) supplied by the launcher.
3. Calls `super.bell(source:)` so the system beep still happens.

`TerminalLauncher.makeOrReuseView` instantiates `PulseProcessTerminalView`, wires `onOutput` → `didReceiveOutput()` and `onBell` → `didReceiveBell()`, then stores it.

The existing Coordinator wiring (`Coordinator.rangeChanged`, `Coordinator.handleBell`, `Coordinator.requestRedraw`) is retained as a harmless no-op fallback — but the source of truth is the subclass's closure path. **Do not rely on Coordinator-routed delegate callbacks for activity tracking on `LocalProcessTerminalView`.**

## Consequences

- **Pro**: Buffer-driven detector now sees real activity. Quiet timer fires. `runPromptDetection()` runs after 500ms of silence. `liveState` transitions correctly.
- **Pro**: Closure handlers keep the launcher self-contained — no protocol contortions, no Coordinator dependency.
- **Pro**: `notifyUpdateChanges = true` is local to our subclass; doesn't affect SwiftTerm's other use cases.
- **Con**: We now depend on `LocalProcessTerminalView` being subclassable. It's `open class` in SwiftTerm and the docs explicitly recommend subclassing for exactly this use case, so this is stable.
- **Con**: If SwiftTerm ever decides to start forwarding `rangeChanged` to `processDelegate`, our subclass's override would still take precedence — no double-fire risk.

## Test coverage

- Unit: `TerminalPromptDetectorTests` covers the regex against real Claude Code prompt fixtures (boxed and unboxed, with and without the `❯` default marker, with and without the `Esc to cancel` footer).
- Integration: manual — run `claude` in a Pulse-owned tab, trigger a Bash prompt, observe Streaming → Quiet → NeedsApproval transition with red dot + option labels visible in the widget.
