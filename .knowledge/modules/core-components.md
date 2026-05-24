---
module: core-components
updated: 2026-05-23
files: ["Agent Monitor/Agent Pulse/**/*.swift"]
---

# Core Components

> UI components (`StatusDotView`, `ToolIconView`, `CommandPreviewView`, `PulseButton`, `GlassPanel`, etc.) are documented in [[design-system]] and [[ui-views]] after the 2026-05-23 redesign. This module covers data layer + lifecycle managers.

## State Models (AgentState.swift)

### Agent
Main data structure representing a Claude Code agent instance:
- `id`: Unique identifier (UUID string)
- `projectName`: Display name derived from folder path
- `source`: `AgentSource` (terminal / web / ide / unknown)
- `status`: `.active` / `.idle` / `.needsApproval` (`AgentStatus`)
- `lastUpdate`: Timestamp of last JSONL record
- `controlMode`: `.owned` (Pulse spawned the terminal) or `.watching` (read-only observation)
- `activeToolIds`: Set of currently executing tool IDs
- `activeToolDescriptions`: Map of tool ID → human-readable action text
- `pendingApprovals`: Array of `PendingApproval` records
- `backgroundAgentToolIds`: Tools running in background (don't block)
- `currentForegroundToolCount`: Computed count of non-background tools
- `currentActionText`: First active tool's description or nil
- `primaryApproval`: First pending approval or nil

### ControlMode (NEW 2026-05-23)
- `.owned` — Pulse spawned this terminal and can send keystrokes (PTY direct)
- `.watching` — read-only observation of an external session (status only)

### ApprovalSource (NEW 2026-05-23)
Discriminates how an approval was detected:
- `.ownedTerminal(prompt: DetectedPrompt)` — buffer-detected interactive prompt with numbered options
- `.jsonl(rawInput: [String: AnyCodable])` — JSONL-only signal (legacy hook-based approval path)

### PendingApproval
Tool use request awaiting user permission:
- `id`: tool_use ID (or UUID for owned-terminal prompts)
- `toolName`: "Bash", "Edit", "Write", "Prompt", etc.
- `description`: Formatted action text for display
- `rawInput`: Full tool input dict for detail views
- `timestamp`: When approval was created
- `source`: `ApprovalSource`
- `commandPreview` (computed): Extracted bash command if present
- `filePath` (computed): Extracted file path for Edit/Write/Read
- `options` (computed): Returns `[ApprovalOption]` when `source == .ownedTerminal`, else nil

### ApprovalOption (in TerminalPromptDetector.swift)
- `id`: Option index ("1", "2", "3", …)
- `label`: Display text (possibly multi-line after continuation absorption)
- `payload`: PTY write payload (`"\(id)\n"`)
- `isDefault`: True when the option is marked `❯` in the terminal

### AgentStatus
Enum with 3 states:
- `.active` — tool_use in flight
- `.idle` — no active tools
- `.needsApproval` — approval prompt detected (buffer-driven) or JSONL signal aged into approval window

### TerminalTab
Represents a terminal emulator session:
- `id`: UUID (auto-generated)
- `agentId`: Optional agent ID (nil for standalone shells)
- `agentName`: Display name
- `directory`: Working directory URL

## Log Monitoring (ClaudeLogMonitor.swift)

`@ObservableObject` managing live JSONL parsing + terminal-buffer bridging:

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

### Live state bridging (NEW — see [[008-buffer-driven-status]])
- `observeLiveState(launcher:agentId:)`: Sinks the launcher's `@Published var liveState` into `agentMap[id].status` and `.pendingApprovals` for `.owned` agents
- `autoWireTerminalBridges()`: Periodically reconciles open tabs ↔ agents by cwd / project-name match, calling `observeLiveState` for new owned terminals
- `resolveLauncher(for agentId:)`: Tab lookup with cwd + projectName fallbacks for Recent Sessions tabs that lack `agentId`

### Published state
- `agents`: `@Published` array sorted by lastUpdate
- `agentNeedingApproval`: Single agent ID requiring attention (drives widget reveal + notification)
- `terminalTabs`: Open terminal sessions
- `activeTerminalTabId`: Current terminal to display
- `recentSessions`: Discovered project sessions outside open tabs (5s timer)

### Timers
- `permissionDelay` (5s): Wait after tool_use before "Needs Approval" status (JSONL path only — buffer path is immediate)
- `textIdleDelay` (5s): Wait after text-only message before "Idle"
- `permissionTimers`, `waitingTimers`: Per-agent timer storage
- `recentSessionsTimer` (5s): Re-scan ~/.claude/projects/

### Terminal Methods
- `openTerminal(for:in:)`: Create tab for agent + launch shell; sets `controlMode = .owned`; wires liveState observer
- `openNewTerminal()`: Create standalone shell tab (`controlMode` stays at default `.watching`)
- `openTerminalForRecentSession(_:)`: Reopen a project's last session via `claude --resume <id>` in its real cwd
- `closeTerminal(for:)`: Close tab and terminate process
- `getLauncher(for:)`: Retrieve TerminalLauncher for tab

### Approval
- `sendApprovalOption(_:for:)`: Looks up the launcher via `resolveLauncher`, writes the option payload directly into the PTY (`launcher.send(text:)`). Used by every owned-terminal approval click.
- `approveAgent(_:)`: Legacy fallback — writes `/tmp/claude-agent-monitor/approve.flag` (read by `approve_hook.sh`). Used when `controlMode == .watching` and no PTY is available.

## Terminal Emulation (TerminalLauncher.swift + PulseProcessTerminalView.swift)

Wraps SwiftTerm's `LocalProcessTerminalView` via `PulseProcessTerminalView` subclass — necessary because `LocalProcessTerminalView` silently swallows `rangeChanged`/`scrolled`/`bell` callbacks (see [[009-pulse-process-terminal-view]]).

### `TerminalLauncher` — **owns the NSView for its lifetime** ([[006-terminallauncher-owns-nsview]])

- `init(directory:startupCommand:)`: Store target cwd and optional first command (e.g. `claude --resume <id>`)
- `makeOrReuseView(processDelegate:)`: First call creates the `PulseProcessTerminalView`, wires `onOutput` → `didReceiveOutput()` / `onBell` → `didReceiveBell()`, starts the shell, sends the startup command. Subsequent calls refresh the SwiftUI Coordinator delegate and return the **same** NSView — no process restart, no startup-command replay.
- `send(text:)`: Direct PTY write (used by `sendApprovalOption`)
- `terminate()`: Send exit command gracefully
- `snapshotLastLines(_:)`: Snapshot the last N rows of the visible terminal buffer for prompt detection (anchored to `buffer.yDisp + terminal.rows - 1` — terminal.rows alone reads scrollback, not the visible area)

### Live state machine
`@Published var liveState: LiveTerminalState` — `.startup → .streaming → .quiet → .needsApproval(prompt:)`

- `quietTimer` (500ms): If no output for 500ms, run `runPromptDetection()` once
- `streamingDetectionTimer` (1s, debounced): Required because Claude Code's TUI redraws continuously (cursor blink, spinner), preventing `quietTimer` from ever firing during a live prompt. Periodically runs detection while `.streaming`.
- `didReceiveBell()`: Always runs detection — Claude Code rings BEL when putting up a permission prompt

### Environment setup
- TERM=xterm-256color, COLORTERM=truecolor
- TERM_PROGRAM=AgentPulse
- Preserves HOME, USER, SHELL from system

### cwd handling
The `directory` passed in must be the **real project path** read from the JSONL's `cwd` field, not the `~/.claude/projects/<encoded>` storage dir, or `claude --resume` will fail inside the terminal. Resolution helpers live in `ClaudeLogMonitor`:
- `readSessionCwd(from jsonlURL:)` — scans the first 64 KB of a JSONL for the first `cwd` on a user/assistant line
- `resolveAgentCwd(agentId:)` — reverse-lookup of `fileToAgentID` to find an agent's storage dir, then `readSessionCwd` on the most-recent JSONL in it
- `computeRecentSessions(...)` — uses `readSessionCwd` to populate `RecentSession.directoryURL`

See [[005-claude-resume-real-cwd]].

## Prompt Detection (TerminalPromptDetector.swift)

Pure parser that surfaces any interactive numbered-option prompt from a terminal buffer snapshot. Format-agnostic — works for both Claude Code permission prompts and `AskUserQuestion` shapes.

### Algorithm
1. Find the LATEST line containing `Esc to cancel` (the footer common to both prompt shapes)
2. Scan upward from the footer to the topmost numbered option, skipping blank lines and indented description / continuation lines
3. Forward-parse options from topmost option to footer, absorbing wrapped / indented description lines into the most recent option's label
4. Question line = first non-blank line above the topmost option (within 5 lines)
5. Validate: must have ≥2 options AND the question line should end with `?` (defense against scrollback that quotes the footer text)

### Option marker glyph
Regex accepts any single non-whitespace character as the default-option marker — Claude Code uses `❯`, some terminal renderings show `>`. Box-drawing border glyphs are stripped before parsing.

Returns `DetectedPrompt(questionLine:, options:, footerSeen:)` or nil. See ADR [[010-ui-redesign-glass-tokens]] for the approval card UI that consumes this.

## Access Management (FolderAccessManager.swift)

Manages ~/.claude folder permissions:
- `hasAccess`: `@Published` boolean
- `monitoredFolderURL`: `@Published` URL or nil
- `claudeFolderMissing`: True when default ~/.claude doesn't exist
- `grantAccess()`: One-tap for ~/.claude
- `promptForAccess()`: NSOpenPanel for custom folder
- `clearAccess()`: Revoke and forget
- Persists via UserDefaults

## Simulation (SimulatorManager.swift)

Test mode replays JSONL files:
- `isTesting`: `@Published` boolean
- `testFolderURL`: Temporary test directory
- `playbackSpeed`: 0.5x–4.0x selector
- `linesProcessed`, `totalLines`: Progress tracking
- `startTestMode()`: File picker → simulation setup
- `stopTestMode()`: Cleanup and exit
- `cycleSpeed()`: Round-robin speed change
- `baseDelay` (0.5s) / `currentDelay`: Adjustable feed rate

## Floating Window (FloatingWindowManager.swift, FloatingPanel.swift)

Always-on-top panel management:
- `FloatingPanel`: `NSPanel` subclass (`.nonactivatingPanel`, `.titled` with hidden titlebar, floating level, transparent backing, isMovableByWindowBackground)
- `FloatingWindowManager`: Show/hide/position lifecycle
- `showOnLaunch()`: Auto-show on app start
- `show()`: Create or focus existing panel
- `hide()`: Close panel
- Position: top-right corner of main screen, 280pt wide × auto height

The hosted SwiftUI view is `FloatingAgentView` — see [[ui-views]] for layout.

## State & Parsing Infrastructure

### JSONLModels.swift
Type-safe Codable structs replacing dictionary force-casting:

**JSONLRecord**: type (assistant/user/system), content (`[AnyCodable]`), turn_duration (ms)

**ToolUse**: id, name, input (`AnyCodable`)

**ToolResult**: tool_use_id (matches ToolUse.id), content (`AnyCodable`)

**AnyCodable**: Recursive JSON handling enum (null/bool/int/double/string/array/dictionary). Properties `asString`, `asDictionary`, `asArray` for safe unwrapping. Replaces `[String: Any]` force-casting throughout the parser.

### StateManager (in AgentState.swift)
Swift Concurrency actor protecting shared state:
- Thread-safe dictionary access: agentMap, fileOffsets
- Timer management methods (create, cancel, cleanup)
- Methods marked async (enforces correct call patterns)
- Prevents race conditions at compile time

### Constants.swift
Centralized configuration:
- Timers: permissionDelay=5s, textIdleDelay=5s, pollInterval=1s
- FileIO: tailReadSize=8KB, staleThreshold=5min
- UI: window dimensions, animation durations, dot sizes — many superseded by `PulseSpacing` / `PulseRadius` tokens after the redesign but still used for component-specific sizes
- Paths: ~/.claude/projects, /tmp/claude-agent-monitor
- Logging: subsystem, debug flags
- Simulator: speeds [0.5x, 1.0x, 2.0x, 4.0x], baseDelay=0.5s

## Observability (Observability.swift)

### PulseLogger
Static methods: `debug()`, `info()`, `warning()`, `error()`. Categories: `.monitoring`, `.parse`, `.state`, `.terminal`, `.ui`, `.error`. Wraps `os.Logger` (visible in Console.app). `debug()` wrapped in `#if DEBUG`.

### PulseMetrics
Counters / timers / gauges. Thread-safe via `NSLock`. `snapshot()` for diagnostics.

### PulseTrace
Span tracking (`start()` / `end()`). Latency measurement integrated with `PulseMetrics.recordTimer`.

## Hook Cleanup (Phase 2.5)
- `approveAgent()` writes JSON flag with ISO8601 timestamp
- `cleanupOldFlagFiles()` removes >60s old flags
- Runs on startup + every 5 minutes
- Prevents orphaned flags from stale sessions
- Used by the legacy hook-based approval path; the buffer-driven path (`sendApprovalOption`) bypasses this entirely
