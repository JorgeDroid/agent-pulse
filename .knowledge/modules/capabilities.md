---
module: capabilities
updated: 2026-05-23
files: ["Agent Monitor/Agent Pulse/**/*.swift"]
---

# Agent Pulse Capabilities

## Core Monitoring

### Live Agent Detection
- Scans ~/.claude/projects/ every 1 second
- Detects new JSONL session files automatically
- Groups multiple .jsonl files in same project folder → single Agent entity
- Derives agent name from folder path

### Recent Sessions Discovery (added 2026-05-22)
- Independent 5s timer (`recentSessionsTimer`) scans `~/.claude/projects/` for all `.jsonl` files
- Dedupes by directory (newest mod date wins per project)
- Excludes directories that already have an open terminal tab (normalized via `resolvingSymlinksInPath`)
- Sorted by mod date, limited to 10
- Pure `computeRecentSessions(rootURL:openTabPaths:)` for unit-testable scanning logic
- Published as `@Published var recentSessions: [RecentSession]` for SwiftUI binding

### Tool Use Tracking
- Parses JSONL for tool_use blocks (assistant messages)
- Recognizes: Bash, Edit, Write, Read, Glob, Grep, WebFetch, WebSearch, Task, Agent, AskUserQuestion, NotebookEdit
- Extracts tool name, input (command, file path, etc.)
- Generates human-readable descriptions per tool type

### Agent State Machine (JSONL layer)
- **Idle**: No active tools for 5+ seconds
- **Active**: Tool use detected, waiting for result
- **Needs Approval**: Tool running without approval for 5+ seconds
- Transitions tracked in real-time via timer events

### Live Terminal State Machine (buffer-driven, see [[008-buffer-driven-status]])
- `LiveTerminalState`: `.startup → .streaming → .quiet → .needsApproval`
- Driven by SwiftTerm `rangeChanged` / `bell` callbacks via `PulseProcessTerminalView` subclass ([[009-pulse-process-terminal-view]])
- `TerminalPromptDetector` parses the last 60 buffer lines for footer-anchored numbered-option prompts (works for both Claude Code permission prompts and `AskUserQuestion` shapes)
- Bridges to JSONL-layer status via `observeLiveState` in `ClaudeLogMonitor`

### Approval Workflow (shipped 2026-05-23, commit `6b37104`)
- Format-agnostic detection: any prompt ending in `?` with ≥2 numbered options and an `Esc to cancel` footer is recognized
- Options surfaced as dynamic buttons in the widget — default option (marked `❯`) styled prominently
- Click an option → `launcher.send(text: "\(id)\n")` writes the keystroke directly into the PTY
- Keyboard navigation: ↑/↓ cycles focus, Enter sends, Esc dismisses
- Legacy `approveAgent()` still writes `/tmp/claude-agent-monitor/approve.flag` as a fallback for non-owned terminals (read by `approve_hook.sh` Claude Code hook)

## User Interface

> Holistic redesign shipped 2026-05-23 per [[010-ui-redesign-glass-tokens]] — see [[design-system]] for tokens and [[ui-views]] for surface-by-surface detail.

### Surfaces
- **Floating widget** (`FloatingAgentView`) — always-on-top, 280pt, `.glassPanel(.primary)` with hairline border that turns amber when an approval is showing.
- **Dashboard window** (`ContentView`, `⌘D`) — full agent list + recent sessions + optional embedded terminal, 480×640 default, resizable.
- **Terminal window** (`TerminalWindowView`, `⇧⌘T`) — tabbed SwiftTerm with mint-underlined active tab.
- **Menu bar dropdown** (`MenuBarMenuView`) — summary counts + open-dashboard / open-terminal / show-overlay / quit.
- **Onboarding** (`OnboardingView`) — rendered inside the floating widget when `~/.claude` access hasn't been granted.

### Status semantics
- Mint (`PulseColor.streaming`) = active agent
- Slate (`PulseColor.idle`) = registered but idle
- **Amber (`PulseColor.approval`) = needs decision** — replaces the pre-redesign red, freeing red for actual errors
- Red (`PulseColor.error`) = error states only (used sparingly)
- All accents are OKLCH siblings at L≈0.78 / C≈0.14–0.16 — they read as peers, not warring intensities

### Approval card (both compact and full-window)
- Glass panel container (nested), question line in `PulseFont.h1`, tool badge tinted amber
- Command preview block: `PulseFont.code` (JetBrains Mono) on `PulseColor.glass2`
- Dynamic option buttons: `.pulse(.primary)` for default, `.pulse(.secondary)` for others
- ≤2 options → horizontal layout; 3+ → vertical with `lineLimit(3)`
- Full keyboard navigation (↑/↓/Enter/Esc) with VoiceOver labels per option
- Bash-syntax highlighter in `ApprovalDetailView` colors paths mint, bash keywords tool-palette-orange

### Menu Bar Status Icon
- `exclamationmark.circle.fill` — any agent `.needsApproval`
- `waveform.path.ecg` — any agent `.active`
- `waveform.path` — idle / no agents
- (Tints follow system menu bar, not PulseColor)

### Terminal Emulation
- Launch shell in user-selected directory
- Support for zsh, bash, fish, etc.
- Environment variables preserved (HOME, USER, SHELL)
- Process lifecycle management (exit command)
- Multi-tab support with per-tab working directory

## Simulation & Testing

### Test Mode
- Load JSONL file via file picker
- Replay at variable speed: 0.5x, 1.0x, 2.0x, 4.0x
- Real monitoring system processes simulated logs
- No network, no external dependencies
- Full approval workflow testable in test mode
- Auto-cleanup on exit

### Playback Speed Control
- Cyclic menu: 0.5x → 1.0x → 2.0x → 4.0x → 0.5x
- Speed display in header during test mode
- Allows stress-testing UI responsiveness
- Useful for demo/presentation scenarios

### Standalone Swift Test Scripts
- For logic that can't run in Xcode test target (e.g., code signing failures with Team IDs), pure functions can be validated via standalone Swift scripts that copy the function + fixtures into `/tmp/test_*.swift`
- Used during Recent Sessions development to verify 7 invariants (sorting, dedup, exclusion, filtering, limits) before integrating with the app

## Access & Permissions

### Folder Access Workflow
- One-tap "Grant Access" for ~/.claude
- Or browse to custom Claude Code folder
- Persistent permission (UserDefaults)
- Validates folder exists before granting
- Handles missing folder gracefully

### Notification Permissions
- Requests UNUserNotificationCenter permission on launch
- Time-sensitive level (breaks through Focus modes)
- Approval alerts + agent completion sounds
- Respects system notification settings

### Terminal Spawning
- Uses standard ProcessInfo for shell detection
- Inherits user's default shell and environment
- No special privileges required
- All operations within user home directory

## File System Integration

### Log File Monitoring
- Watches for new JSONL files in project directories
- Efficient offset-based tailing (no re-reading entire file)
- Detects appends within 1 second
- Handles large files (8KB warm-start for efficiency)
- Robust JSONL parsing: empty lines and malformed JSON skipped silently (degraded to debug logs)

### Approval Flag File (legacy fallback)
- Writes `/tmp/claude-agent-monitor/approve.flag` on `approveAgent()` call
- Ephemeral storage (cleared on reboot)
- `Resources/approve_hook.sh` registered as a Claude Code `preToolUse` hook reads and clears the file
- Primary approval path is now PTY-direct (see Approval Workflow above); this remains as a fallback for non-owned terminals

### Simulator Temp Directories
- Creates isolated `/tmp/ClaudeSimulator-UUID/projects/TestAgent/` structure
- Writes empty session.jsonl
- Feeds JSONL lines at controlled speed
- Cleanup on stop (recursive removeItem)

## Audio & Visual Feedback

### Animations
- **Breathing pulse** (`.breathing()` modifier): 2.6s, opacity 0.55→1.0, scale 0.96→1.04 — applied to streaming/approval status dots, onboarding hero icon, widget header waveform when any agent is active. The connective visual tissue of the design.
- **Pulse ring** (`PulseRing` view): expanding halo overlay (0.6→2.4 scale, 0.55→0 opacity) under status dots when `.needsApproval`.
- Approval card insert: `.move(edge: .bottom).combined(with: .opacity)` driven by `PulseMotion.snap`.
- Recent Sessions section expand/collapse via `PulseMotion.ease`.
- All animations respect `accessibilityReduceMotion` (no-op when on).

### Sound Notifications
- "Glass" sound on agent completion (success signal)
- System notification sound on approval needed
- Optional in system settings (user control)

### Visual Indicators
- Status color encoded via OKLCH sibling palette (mint streaming / amber approval / slate idle) — see [[design-system]] for full token catalog
- Amber `exclamationmark.triangle.fill` for approval-needed (replaces pre-redesign orange)
- Text truncation with ellipsis (long names)
- **Inter** for UI / display, **JetBrains Mono** for code / paths / meta — bundled as variable TTFs in `Resources/Fonts/` and registered at app launch via `FontRegistrar`

### Light mode
- Adaptive text + glass + hairlines via `Color.adaptive(light:dark:)` resolved through `NSColor` dynamic provider
- State accents (mint / amber / slate / etc.) stay dark-mode-tuned in both modes — saturated signals pop on either background

### Accessibility
- `accessibilityReduceMotion` honored by all breathing / pulse / state-transition animations
- `accessibilityReduceTransparency` honored by `.glassPanel` (falls back to opaque `windowBackgroundColor`)
- Approval option buttons carry `.accessibilityLabel("Option N: <label>. Default selection.")` + `.accessibilityHint("Press Enter to send this choice to the terminal")` + `.accessibilityAddTraits(.isButton)`
- `accessibilityIncreaseContrast` not yet wired

## Network & External

### No Network Requirements
- Operates entirely locally
- No API calls or external services
- Reads from local file system
- Writes to /tmp (local only)
- Fully functional offline

### Data Privacy
- All logs remain on user's machine
- No telemetry or crash reporting
- No persistent database (memory-only state)
- Folder access scoped to ~/.claude

## Performance Characteristics

### CPU
- Idle: <1% (no file changes)
- Active monitoring: ~2-5% (depends on log volume)
- Recent sessions scan: ~1% per 5s tick (enumerator on ~/.claude/projects/)
- Test mode 4.0x: ~10-15% (aggressive parsing)
- Breathing animations are GPU-side (Core Animation), negligible CPU impact

### Memory
- Baseline: ~50-80 MB (SwiftUI + views)
- Per agent: ~1-5 MB (depends on log size)
- Typical session (5 agents): ~150 MB
- Scales linearly with agent count
- Bundled variable fonts: ~1.2 MB total in bundle

### Disk I/O
- 1 scan per second (1 syscall per file)
- Typical offset movement: 1-10 KB per second
- No caching (files re-read from fresh offset)
- Test simulation writes ~100 KB/s at 4.0x playback
- Recent sessions enumeration: 1 full directory walk every 5s (no file reads, only attributes)

## Limitations & Future

### Current Limitations
- macOS only (SwiftUI + NSView, requires Tahoe-era materials)
- Single machine (no remote agent monitoring)
- In-memory state (lost on app restart)
- No persistent log storage
- Bash syntax highlighting is basic
- Terminal is local shell only (no SSH support)
- Recent Sessions list limited to 10 entries (no pagination/search)
- Light mode accents not yet tuned (kept at dark-mode L=0.78; may need L≈0.55 variants if light mode becomes primary)

### Planned Enhancements
- Persistence layer for historical agent logs
- Remote agent monitoring (over network)
- Rich approval previews (diff view for Edit)
- Customizable status definitions
- Plugin system for tool handlers
- Export agent activity reports
- Recent Sessions: search/filter, pagination, pinned favorites
- Phase 5b — 3-column NSSplitView on TerminalWindowView (sessions sidebar / terminal / activity timeline) — requires adding an event log to `ClaudeLogMonitor`
