---
module: capabilities
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**/*.swift"]
---

# Agent Pulse Capabilities

## Core Monitoring

### Live Agent Detection
- Scans ~/.claude/projects/ every 1 second
- Detects new JSONL session files automatically
- Groups multiple .jsonl files in same project folder → single Agent entity
- Derives agent name from folder path

### Tool Use Tracking
- Parses JSONL for tool_use blocks (assistant messages)
- Recognizes: Bash, Edit, Write, Read, Glob, Grep, WebFetch, WebSearch, Task, Agent, AskUserQuestion, NotebookEdit
- Extracts tool name, input (command, file path, etc.)
- Generates human-readable descriptions per tool type

### Agent State Machine
- **Idle**: No active tools for 5+ seconds
- **Active**: Tool use detected, waiting for result
- **Needs Approval**: Tool running without approval for 5+ seconds
- Transitions tracked in real-time via timer events

### Approval Workflow
- Detects approval-required tools (Bash, Edit, Write, etc.)
- Waits 5 seconds before escalating (gives agent time)
- Displays approval detail with command/file preview
- User approves → flag file written
- Hooks read flag, approve tool, continue agent
- Auto-dismissable via UI

## User Interface

### Main Terminal Window
- Tabbed terminal emulator (via SwiftTerm)
- Multiple shell sessions (agent-tied or standalone)
- Full xterm-256color support
- Keyboard shortcuts: ⌘T (new), ⇧⌘T (focus)
- Resizable, ~800×500 default

### Floating Monitor Overlay
- Always-on-top HUD (280pt wide, 240pt base height)
- Can be pinned/unpinned from main window
- Shows compact agent list or approval card
- Auto-hides when main window loses focus (optional)
- Position remembered via macOS window frame saver
- Vibrancy effect (native macOS aesthetic)

### Agent List View
- Live-updating list sorted by most recent activity
- Pulsing status indicators (color-coded)
- Current action text (e.g., "Running: npm install")
- Tap to open terminal for agent
- Filter toggle: show active only (non-idle)

### Approval Detail
- Full-screen modal with approval context
- Tool icon + name + description
- Command preview (bash code, monospaced)
- File path display (for edit/write operations)
- Approve/Dismiss buttons
- Helper text explaining flag file mechanism

### Menu Bar Status Icon
- Reflects highest-priority agent status
- Red (exclamation.circle.fill) = approval needed
- Green (waveform.path.ecg) = agents active
- Blue (waveform.path) = idle
- Click → menu with agent count, toggles, quit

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

### Approval Flag File
- Writes `/tmp/claude-agent-monitor/approve.flag` on approval
- Ephemeral storage (cleared on reboot)
- Claude Code hooks read and clear file
- No permanent side effects

### Simulator Temp Directories
- Creates isolated `/tmp/ClaudeSimulator-UUID/projects/TestAgent/` structure
- Writes empty session.jsonl
- Feeds JSONL lines at controlled speed
- Cleanup on stop (recursive removeItem)

## Audio & Visual Feedback

### Animations
- Status dot pulse: 1.0s normal, 0.6s urgent (approval)
- Halo glow effect around pulsing dots
- Transition animations for approval card (slide up + fade)
- Smooth tab switching in terminal

### Sound Notifications
- "Glass" sound on agent completion (success signal)
- System notification sound on approval needed
- Optional in system settings (user control)

### Visual Indicators
- Color-coded status (green/blue/red)
- Icon badges (orange exclamation for approval)
- Text truncation with ellipsis (long names)
- Monospaced fonts for code/paths (readability)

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
- Test mode 4.0x: ~10-15% (aggressive parsing)
- Animations run on 60 FPS CADisplayLink (macOS default)

### Memory
- Baseline: ~50-80 MB (SwiftUI + views)
- Per agent: ~1-5 MB (depends on log size)
- Typical session (5 agents): ~150 MB
- Scales linearly with agent count

### Disk I/O
- 1 scan per second (1 syscall per file)
- Typical offset movement: 1-10 KB per second
- No caching (files re-read from fresh offset)
- Test simulation writes ~100 KB/s at 4.0x playback

## Limitations & Future

### Current Limitations
- macOS only (SwiftUI + NSView)
- Single machine (no remote agent monitoring)
- In-memory state (lost on app restart)
- No persistent log storage
- Bash syntax highlighting is basic
- Terminal is local shell only (no SSH support)

### Planned Enhancements
- Persistence layer for historical agent logs
- Remote agent monitoring (over network)
- Rich approval previews (diff view for Edit)
- Customizable status definitions
- Plugin system for tool handlers
- Export agent activity reports
