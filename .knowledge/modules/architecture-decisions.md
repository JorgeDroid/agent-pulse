---
module: architecture-decisions
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**/*.swift", "PLAN_v1.1.md", "README.md"]
---

# Architecture Decisions

## 1. Polling vs File Watchers

**Decision**: Use polling loop (1s timer) instead of FileSystemEventStreamCreate

**Rationale**:
- Simpler, more reliable cross-platform (though macOS-only for now)
- Avoids FSEvent latency/buffering quirks
- Easy to pause/resume for test mode
- Predictable CPU usage at fixed interval

**Trade-off**: Slight delay (up to 1s) vs lower complexity

## 2. Offset Tracking via Dictionary

**Decision**: Track file offsets in memory (fileOffsets dict) rather than persistent state

**Rationale**:
- Offset data is ephemeral; session-scoped is fine
- Avoids writing plist/JSON for each scan
- Simpler debugging (offsets lost on restart, that's OK)
- Fast lookup and update

**Trade-off**: On app restart, some logs might be re-parsed (but not harmful)

## 3. Warm-Start with Tail Read

**Decision**: On initial scan, only read recent 8KB of files modified within 5 minutes

**Rationale**:
- Avoid parsing stale sessions on first launch
- Only capture in-flight agent activity
- Reduces startup latency for large log archives
- Assumes active sessions generate recent writes

**Trade-off**: Very old agents in fresh logs will be missed; acceptable

## 4. Timers for State Transitions

**Decision**: Use Timer-based delays (permissionDelay, textIdleDelay) rather than immediate state changes

**Rationale**:
- Approval warning only fires if tool genuinely stalls (prevents flicker)
- Idle state waits for confirmation (few seconds of silence), not just missing tool_use
- Matches user expectations (give agent time to think)

**Trade-off**: ~5s latency before "Needs Approval" appears

**Tuning**: permissionDelay=5s, textIdleDelay=5s (both settable)

## 5. Floating Panel as Always-On-Top

**Decision**: Separate NSPanel for overlay, not a child window of main app

**Rationale**:
- Can stay visible during other app focus (works across Spaces)
- Borderless, transparent titlebar (compact HUD feel)
- Independently positioned and movable
- Auto-saves position via setFrameAutosaveName

**Trade-off**: Separate window lifecycle to manage

## 6. Approval Flag File Pattern

**Decision**: Write `/tmp/claude-agent-monitor/approve.flag` as signal to hooks

**Rationale**:
- Out-of-process communication (hooks read file system)
- No need for inter-process sockets or named pipes
- Flag is ephemeral (/tmp clears on reboot)
- Hooks delete file after reading

**Trade-off**: Polling by hooks (they must check file existence)

## 7. JSONL Parsing Over Database

**Decision**: Parse raw JSONL, don't import into database

**Rationale**:
- JSONL is already streaming-friendly (line-oriented)
- No schema migration or migrations
- Real-time parsing means zero lag
- Avoids coupling to database library

**Trade-off**: Can't do complex queries; limited to in-memory state

## 8. SwiftUI Observable vs Combine Publisher

**Decision**: Use @Published on ObservableObject (Combine) rather than experimental @Observable

**Rationale**:
- iOS 17+ still new; targeting broader macOS/iOS compatibility
- Well-established pattern; every team member knows it
- Fine-grained control with @Published properties
- Environment injection via @EnvironmentObject is standard

**Trade-off**: Slightly more boilerplate than @Observable macro

## 9. Terminal via SwiftTerm (Local Process)

**Decision**: Embed SwiftTerm for native terminal emulation, spawn local shell processes

**Rationale**:
- Full xterm-256color terminal for real shell use
- No ssh/remote overhead
- User can run any local shell command
- Integrates naturally with Finder file picker

**Trade-off**: Terminal is local only; can't monitor remote agents

## 10. Test Mode with File Simulation

**Decision**: Simulate JSONL playback by tapping file handle at variable speed

**Rationale**:
- Reuses real monitoring code (no test-only branches)
- Verify timing, approval flows, UI state transitions
- Adjustable playback speed helps stress-test (4.0x)
- Clean teardown (temp dir cleanup on stop)

**Trade-off**: Simulation can't capture real-world concurrency issues

## 11. Agent Grouping by Directory

**Decision**: Map agents to project folders (one per parent dir of .jsonl)

**Rationale**:
- Multiple .jsonl files in same project → one Agent
- Project name derived from folder path
- Stable agent ID (UUID) across monitoring sessions
- Natural correspondence to Claude Code folder structure

**Trade-off**: File-level or user-level agents would require different grouping logic

## 12. Foreground vs Background Tool Distinction

**Decision**: Track backgroundAgentToolIds separately from activeToolIds

**Rationale**:
- Some tools (Task, Agent, AskUserQuestion) are fire-and-forget
- Don't block approval flow or change "Active" status
- Approval only triggers for "foreground" tools (Bash, Edit, Write)
- Reduces approval spam

**Trade-off**: Explicit allowlist of exempt tools required

## 13. Status Dot Pulse Animation

**Decision**: SwiftUI animation with opacity + scale, no custom drawing

**Rationale**:
- Native SwiftUI is fast and smooth
- Easy to adjust duration per status (.active 1.0s, .needsApproval 0.6s)
- Accessible (respects system animation settings)
- Minimal CPU impact

**Trade-off**: Can't do ultra-custom pulse shapes (acceptable)

## 14. Floating Panel vs Main Window Coordination

**Decision**: Both views independently subscribe to same ObservableObjects

**Rationale**:
- Independent lifecycle (open/close one without affecting other)
- Both see agent updates in real-time
- No synchronization hassle
- Memory-safe via weak self in closures

**Trade-off**: State duplication (content shown in both); OK because read-only

## 15. Menu Bar Icon Dynamic Updates

**Decision**: Icon changes based on agent status (red > green > blue)

**Rationale**:
- Quick glance without opening windows
- Matches system UI conventions (battery, wifi)
- Notification center + menu bar together cover most use cases
- No performance impact (computed every frame)

**Trade-off**: Icon only shows single "most important" status

## 16. UserDefaults for Folder Access Persistence

**Decision**: Store access grant boolean + folder path in UserDefaults

**Rationale**:
- Built-in, no external files needed
- Scoped to app (~/Library/Preferences/com.agent.pulse.plist)
- One-liner read/write
- Survives app quit/relaunch

**Trade-off**: Unencrypted; not suitable for secrets (only storing a path anyway)

## 17. Notification Interruptible + TimeSensitive

**Decision**: Set UNNotificationRequest with interruptionLevel=.timeSensitive

**Rationale**:
- Breaks through Focus modes (needed for approval alerts)
- Sound + badge guaranteed (within Focus policy)
- Marks as "critical" in notification center

**Trade-off**: User must grant permission on first launch

## 18. NSView Representable for Terminal

**Decision**: Use NSViewRepresentable (not UIViewRepresentable)

**Rationale**:
- macOS app only (Agent Pulse is native macOS)
- SwiftTerm's LocalProcessTerminalView is NSView
- Simpler bridge than UIView

**Trade-off**: Not portable to iOS (acceptable)

## 19. Bash Command Syntax Highlighting in Approval

**Decision**: Simple word-based regex matching (paths, bash keywords) with color

**Rationale**:
- Fast, no dependency
- Readable preview without full syntax highlighting
- Highlights files (green), commands (orange), rest (white)
- Prevents accidental approval of harmful commands

**Trade-off**: Not full syntax highlighting (acceptable for short previews)

## 20. Structured Logging to JSONL (Future)

**Decision**: Agent Pulse reads JSONL but doesn't write it (hooks handle that)

**Rationale**:
- Separation of concerns (Claude Code = writer, Pulse = reader)
- No file locking conflicts
- Hooks already produce JSONL format
- Pulse stays pure observer

**Trade-off**: Can't write Agent Pulse events to same log (OK; not needed)
