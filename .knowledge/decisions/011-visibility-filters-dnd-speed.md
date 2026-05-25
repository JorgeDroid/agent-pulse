# 011 — Visibility Filters, DND Bypass, Auto-Cleanup, and Playback Speed UI

**Status**: 🔄 In Progress
**Context**:
As of May 24, 2026, the Agent Pulse app on branch `feature/filter-terminal-sessions` has several in-progress improvements from Plan v1.1.
These include:
1. **DND / Focus Mode Bypass**: Critical alerts/notifications when agent status changes to `.needsApproval` must bypass Do Not Disturb / Focus modes.
2. **Auto-Cleanup of Legacy Flag Files**: The legacy hook flag file `/tmp/claude-agent-monitor/approve.flag` must be cleaned up automatically on turn completion, monitoring stop, and cancellation to avoid stale approval blockages.
3. **Variable Playback Speed UI**: Adjustable simulation playback speed controls (0.5x, 1.0x, 2.0x, etc.) are implemented in the logic, but need quick-access UI controls.
4. **Header Visibility Filters (Thinking vs Action / System vs Agent)**: Buttons to filter the agent list by system logs (watched sessions) vs agent interactions (owned sessions).
5. **HUD Resize Fix**: Fixing window auto-sizing by implementing `anchorTopRight()` positioning on the floating HUD window and using preferred content size hosting.

## Decisions

### 1. DND Bypass
We use `UNNotificationContent`'s `.critical` interruption level and `.defaultCritical` sound (available on macOS 12.0+) for `.needsApproval` notifications. This ensures high-urgency notifications bypass System Do Not Disturb.

### 2. Auto-Cleanup
We explicitly remove `/tmp/claude-agent-monitor/approve.flag` at three lifecycle points:
- In `stopMonitoring()`
- When `turn_duration` is parsed in JSONL (indicating session turn completion)
- In a new `cancelApproval(for:)` function called when dismissing the approval sheet.

### 3. Playback Speed UI
We provide:
- A horizontal pill selectors group in `ContentView`'s header allowing one-click selection of speeds.
- Click-to-cycle speed button in the floating HUD widget `testModePill`.

### 4. Visibility Filters
We define two state filters:
- `filterSystem`: Shows/hideswatched sessions (`.watching` controlMode, i.e., system logs).
- `filterInteractions`: Shows/hides owned sessions (`.owned` controlMode, i.e., active agent interactions).
Toggles are placed in the Header with tooltips and intuitive icons (`server.rack` and `cpu`).

### 5. anchorTopRight positioning
We add `anchorTopRight()` as a method on `FloatingPanel` to reliably anchor the panel at the top-right of the screen with a 20pt margin:
```swift
func anchorTopRight() {
    if let screen = NSScreen.main {
        let screenFrame = screen.visibleFrame
        let x = screenFrame.maxX - frame.width - 20
        let y = screenFrame.maxY - frame.height - 20
        setFrameOrigin(NSPoint(x: x, y: y))
    }
}
```

## Consequences
- No more stale approval locks.
- Developers get instant, reliable notifications that break through quiet hours when Claude Code is waiting for them.
- Clean list filters let developers clear visual clutter of idle/watching background sessions.
- Perfectly fitted floating HUD that scales beautifully to multiple agents.
