---
name: 006-terminallauncher-owns-nsview
description: TerminalLauncher persistently owns its LocalProcessTerminalView so SwiftUI tab switching never restarts the shell process or replays the startup command.
metadata:
  type: decision
  date: 2026-05-22
---

# Decision: `TerminalLauncher` Owns the `LocalProcessTerminalView` Persistently

## Decision
The `LocalProcessTerminalView` (SwiftTerm's NSView) is **owned by `TerminalLauncher` for the launcher's entire lifetime**. SwiftUI's `NativeTerminalView` does not create the NSView — it asks the launcher to hand it back via `makeOrReuseView(processDelegate:)`. The shell process and the optional `startupCommand` only run on first creation; subsequent calls (tab switches, view rebuilds) reuse the existing view and only refresh the SwiftUI Coordinator delegate.

## Status
Implemented (2026-05-22)

## Context
Two interacting SwiftUI behaviors broke terminal tab switching:

**Problem 1 — View recycling kept old content.**
`NativeTerminalView` is an `NSViewRepresentable`. When the active tab changed, SwiftUI saw the same view type and *recycled the backing NSView*, calling only `updateNSView` — never `makeNSView`. The new launcher was bound to the SwiftUI struct, but `launcher.setup(view:)` (which actually attaches the launcher to a terminal) was never re-called. Result: tab title updated correctly, but the terminal pane kept showing the previous tab's process output.

**Problem 2 — `.id(activeId)` overcorrected by restarting processes.**
The intuitive fix was `.id(activeId)` on `NativeTerminalView` to force a fresh NSView per tab. This *did* swap content correctly — but `makeNSView` then re-ran `launcher.setup(view:)` *every time the active tab changed*, which restarted the shell and re-sent `claude --resume <id>`. User-visible symptom: close tab B, focus returns to tab A → tab A's terminal re-runs its resume command.

The two requirements are in tension under standard `NSViewRepresentable` usage: SwiftUI wants to own NSView lifecycle, but a terminal session has process-level state SwiftUI knows nothing about.

## Rationale
- A `LocalProcessTerminalView` wraps a forked PTY child and a long-running shell. Its lifecycle must match the **session**, not the **SwiftUI view tree**.
- The model object (`TerminalLauncher`) is the natural session owner — it's `@Published` and kept alive by `terminalLaunchers[tabId]` in `ClaudeLogMonitor`.
- `NSViewRepresentable.makeNSView` is allowed to return an existing NSView; SwiftUI re-parents it into the new view hierarchy and removes it cleanly on teardown.
- Coordinator (delegate) gets recreated per SwiftUI rebuild, so we must refresh `view.processDelegate` on reuse.

## Implementation
**`TerminalLauncher.makeOrReuseView(processDelegate:)`** — replaces the old `setup(view:)`:

```swift
func makeOrReuseView(processDelegate: LocalProcessTerminalViewDelegate) -> LocalProcessTerminalView {
    if let existing = terminalView {
        existing.processDelegate = processDelegate   // bind to new Coordinator
        return existing                              // process keeps running
    }
    let view = LocalProcessTerminalView(frame: .zero)
    view.processDelegate = processDelegate
    self.terminalView = view
    startProcess()
    if let cmd = startupCommand { sendStartupCommand(cmd) }
    return view
}
```

**`NativeTerminalView.makeNSView`** just delegates:

```swift
let terminalView = launcher.makeOrReuseView(processDelegate: context.coordinator)
```

**`.id(activeId)` on `NativeTerminalView` in `TerminalWindowView`** is kept — it triggers `makeNSView` per tab so the right NSView gets pulled back into the hierarchy. The launcher's idempotency makes this cheap.

Required `import AppKit` in `TerminalLauncher.swift` because `LocalProcessTerminalView(frame: .zero)` (`CGRect.zero`) is now constructed here.

## Consequences
- Tab switches show the correct terminal content (Problem 1 ✓).
- Closing a tab and returning to a previously-active tab does **not** restart its process or replay its startup command (Problem 2 ✓).
- `TerminalLauncher` now owns an `NSView`, which is an AppKit/SwiftUI boundary blur — but it keeps process lifetime correct, which is the more important invariant.

## Alternatives Considered
- **ZStack with opacity / `.hidden()` per tab.** Renders all terminals at once; each gets its own NSView naturally. Rejected: memory/CPU for inactive terminals, and SwiftUI's view identity rules still apply.
- **Track "is started" on the launcher and gate `setup()`.** Cleaner-looking but doesn't solve Problem 1 — without `.id()`, SwiftUI would still bind a new launcher to the old NSView via the recycled struct.
- **Replace `NSViewRepresentable` with a custom `NSViewControllerRepresentable` / direct AppKit hosting.** More invasive than necessary.

## Pitfall to remember
`NSViewRepresentable` view recycling is the SwiftUI default. **Any setup with side effects in `makeNSView`** (starting processes, opening sockets, kicking off animations) will silently fail to re-run on data changes unless you either:
1. Move side effects out of the view layer (this decision), or
2. Force re-creation with `.id(...)` AND make the side effects idempotent.

## Related
- [[005-claude-resume-real-cwd]]: the bug that exposed both problems while we were testing resume.
