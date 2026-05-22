---
module: core-components
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**/*.swift"]
---

# Core Components

## State Models (AgentState.swift)

### Agent
Main data structure representing a Claude Code agent instance:
- `id`: Unique identifier (UUID string)
- `projectName`: Display name derived from folder path
- `status`: Active, Idle, or NeedsApproval
- `lastUpdate`: Timestamp of last JSONL record
- `activeToolIds`: Set of currently executing tool IDs
- `activeToolDescriptions`: Map of tool ID → human-readable action text
- `pendingApprovals`: Array of PendingApproval records
- `backgroundAgentToolIds`: Tools running in background (don't block)
- `currentForegroundToolCount`: Computed count of non-background tools
- `currentActionText`: First active tool's description or nil
- `primaryApproval`: First pending approval or nil

### PendingApproval
Tool use request awaiting user permission:
- `id`: tool_use ID from JSONL
- `toolName`: "Bash", "Edit", "Write", etc.
- `description`: Formatted action text for display
- `rawInput`: Full tool input dict for detail views
- `timestamp`: When approval was created
- `commandPreview`: Extracted bash command if present
- `filePath`: Extracted file path for Edit/Write/Read

### AgentStatus
Enum with 3 states:
- `.active` = tool_use in flight
- `.idle` = no active tools
- `.needsApproval` = approval timer expired

### TerminalTab
Represents a terminal emulator session:
- `id`: UUID (auto-generated)
- `agentId`: Optional agent ID (nil for standalone shells)
- `agentName`: Display name
- `directory`: Working directory URL

## Log Monitoring (ClaudeLogMonitor.swift)

@ObservableObject managing live JSONL parsing:

### Scanning
- `startMonitoring(in:)`: Begin polling for new files and appends
- `scanDirectory(at:initial:)`: Directory walk, tracks file offsets
- `readNewLines()`: Tail read from last offset to current size
- `stopMonitoring()`: Cancel all timers and file watchers

### Parsing
- `parseRecord()`: JSONL line → Agent state updates
  - Recognizes `type: "assistant"` with tool_use blocks
  - Recognizes `type: "user"` with tool_result blocks
  - Recognizes `type: "system"` turn_duration (marks idle)
  - Tracks which tools are active/completed
- `formatTool()`: Tool name + input → human-readable description

### State
- `agents`: @Published array sorted by lastUpdate
- `agentNeedingApproval`: Single agent ID requiring attention (for notification)
- `terminalTabs`: Open terminal sessions
- `activeTerminalTabId`: Current terminal to display

### Timers
- `permissionDelay` (5s): Wait after tool_use before "Needs Approval" status
- `textIdleDelay` (5s): Wait after text-only message before "Idle"
- `permissionTimers`, `waitingTimers`: Per-agent timer storage

### Terminal Methods
- `openTerminal(for:in:)`: Create tab for agent + launch shell
- `openNewTerminal()`: Create standalone shell tab
- `closeTerminal(for:)`: Close tab and terminate process
- `getLauncher(for:)`: Retrieve TerminalLauncher for tab

### Approval
- `approveAgent()`: Write `/tmp/claude-agent-monitor/approve.flag`
- Resets `agentNeedingApproval` and clears pending approvals

## Terminal Emulation (TerminalLauncher.swift)

Wraps SwiftTerm's LocalProcessTerminalView:
- `init(directory:)`: Store target work directory
- `setup(view:)`: Configure terminal and start shell
- `startProcess()`: Spawn login shell with environment vars
- `terminate()`: Send exit command gracefully
- `isRunning`: @Published boolean

Environment setup:
- TERM=xterm-256color, COLORTERM=truecolor
- TERM_PROGRAM=AgentPulse
- Preserves HOME, USER, SHELL from system

## Access Management (FolderAccessManager.swift)

Manages ~/.claude folder permissions:
- `hasAccess`: @Published boolean
- `monitoredFolderURL`: @Published URL or nil
- `grantAccess()`: One-tap for ~/.claude
- `promptForAccess()`: NSOpenPanel for custom folder
- `clearAccess()`: Revoke and forget
- Persists via UserDefaults

## Simulation (SimulatorManager.swift)

Test mode replays JSONL files:
- `isTesting`: @Published boolean
- `testFolderURL`: Temporary test directory
- `playbackSpeed`: 0.5x–4.0x selector
- `linesProcessed`, `totalLines`: Progress tracking
- `startTestMode()`: File picker → simulation setup
- `stopTestMode()`: Cleanup and exit
- `cycleSpeed()`: Round-robin speed change
- `baseDelay` (0.5s) / `currentDelay`: Adjustable feed rate

## Floating Window (FloatingWindowManager.swift, FloatingPanel.swift)

Always-on-top panel management:
- `FloatingPanel`: NSPanel subclass (floating level, transparent, movable)
- `FloatingWindowManager`: Show/hide/position lifecycle
- `showOnLaunch()`: Auto-show on app start
- `show()`: Create or focus existing panel
- `hide()`: Close panel
- Position: top-right corner of main screen, 280×240 nominal
