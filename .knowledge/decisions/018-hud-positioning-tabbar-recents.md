# Decision: Drag-Preserved HUD Positioning & TabBar Recent Sessions Dropdown

## Context
1. **HUD Jumping on Dynamic Resize**: The floating HUD / monitor panel (`FloatingPanel`) resizes its frame dynamically via `NSHostingController.preferredContentSize` as agents join, leave, or request approvals. A window did-resize observer was previously hardcoded to always call `anchorTopRight()`, which forced the HUD back to the screen's top-right corner. If the user dragged it elsewhere, any subsequent state change (e.g. an approval card sliding out) caused the window to jarringly jump back to the default corner.
2. **TabBar Tab Access Constraints**: Once a terminal tab is open, the empty-state screen containing recent sessions disappears. Users could not easily view or resume other historical/recent sessions from their sidebar unless they clicked around the UI. Providing direct, lightweight session coordination inside the tab bar was required.

## Decision
1. **Preserve User Window Drag Placement**:
   - Subscribed `FloatingPanel` to `NSWindow.didMoveNotification`.
   - Maintained a private state `lastTopRight: NSPoint?` representing the top-right corner coordinates of the window relative to the screen.
   - When the user drags the window, `didMoveNotification` fires, updating `lastTopRight` to the current top-right corner (`frame.maxX`, `frame.maxY`).
   - When the window resizes, `didResizeNotification` fires. Instead of resetting to screen top-right, we compute the new origin such that the window's top-right corner remains *at the exact same coordinate* (`lastTopRight`) where the user placed it, ensuring resizes expand smoothly leftward and downward in place.
2. **TabBar Recent Sessions Dropdown**:
   - Added a recent sessions dropdown button in `TerminalTabBar` directly to the left of the `+` button.
   - Used the `clock.arrow.circlepath` system icon, matching the recents icon.
   - Implemented a standard SwiftUI `Menu` that lists all available `recentSessions` (with their corresponding provider icons and short paths).
   - Clicking a session triggers `logMonitor.openTerminalForRecentSession(session)`, giving the developer instant, click-to-resume terminal tabs anywhere in the app.

## Consequences
- **Aesthetics & Fluidity**: The HUD panel remains perfectly in place where the user positioned it, smoothly expanding or shrinking without breaking flow or jarring jumps.
- **Improved UX**: Historical workspaces can be popped into new terminal tabs instantly while another session is running, facilitating real-time multi-agent workflows.
