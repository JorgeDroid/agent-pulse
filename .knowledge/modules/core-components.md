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

Wraps SwiftTerm's LocalProcessTerminalView and **owns the NSView for its lifetime** (see [[006-terminallauncher-owns-nsview]]):
- `init(directory:startupCommand:)`: Store target cwd and optional first command (e.g. `claude --resume <id>`)
- `makeOrReuseView(processDelegate:)`: First call creates the `LocalProcessTerminalView`, starts the shell, sends the startup command. Subsequent calls refresh the SwiftUI Coordinator delegate and return the **same** NSView — no process restart, no startup-command replay. Called from `NativeTerminalView.makeNSView`.
- `startProcess()`: Spawn login shell (`-<shellName>` argv0 convention) with environment vars
- `terminate()`: Send exit command gracefully
- `isRunning`: @Published boolean

Environment setup:
- TERM=xterm-256color, COLORTERM=truecolor
- TERM_PROGRAM=AgentPulse
- Preserves HOME, USER, SHELL from system

### cwd handling
The `directory` passed in must be the **real project path** read from the JSONL's `cwd` field, not the `~/.claude/projects/<encoded>` storage dir, or `claude --resume` will fail inside the terminal. Resolution helpers live in `ClaudeLogMonitor`:
- `readSessionCwd(from jsonlURL:)` — scans the first 64 KB of a JSONL for the first `cwd` on a user/assistant line (leading `permission-mode` / `file-history-snapshot` / `ai-title` lines have no cwd).
- `resolveAgentCwd(agentId:)` — reverse-lookup of `fileToAgentID` to find an agent's storage dir, then `readSessionCwd` on the most-recent JSONL in it.
- `computeRecentSessions(...)` — uses `readSessionCwd` to populate `RecentSession.directoryURL`.

See [[005-claude-resume-real-cwd]].

## Approval Flow (OPEN ISSUES — see [[007-approval-flow-incomplete]])

Current state is intentionally documented as **incomplete**:

- `PendingApproval` (in `AgentState.swift`) carries `rawInput` but **no structured `options` field**, so the widget renders only a static Approve / Dismiss pair even when Claude Code presents multiple choices (e.g. `AskUserQuestion.questions[].options[]` is in the JSONL but ignored).
- `ClaudeLogMonitor.approveAgent(_:)` writes `/tmp/claude-agent-monitor/approve.flag` and clears UI state. **There is no direct PTY/IPC channel to the terminal.**
- The intended consumer is `Resources/approve_hook.sh` registered as a Claude Code `preToolUse` hook. Without that setup, clicking Approve has zero effect on the running agent. With it, the hook only auto-allows the *next* tool call — it cannot unblock a prompt already waiting on stdin and it doesn't match on `tool_use_id`.
- The widget itself prints the disclaimer "Approve writes a flag file that Claude Code Hooks can read" (`ApprovalDetailView.swift`).

A real fix needs (a) options extraction into `PendingApproval`, and (b) PTY input via `launcher.terminalView?.send(data:)` — now feasible because of [[006-terminallauncher-owns-nsview]].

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
