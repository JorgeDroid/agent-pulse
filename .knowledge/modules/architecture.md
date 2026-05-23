---
module: architecture
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**/*.swift"]
---

# Agent Pulse Architecture

## Overview

Agent Pulse is a native macOS application that monitors Claude Code agent activity in real-time. It parses JSONL log files, tracks agent states, and provides UI for approval workflows and terminal management.

## Core Architecture Layers

### 1. **Log Monitoring & Parsing**
- **ClaudeLogMonitor**: Central observable that scans directories for JSONL files
  - Watches `~/.claude/projects/` for agent session logs
  - Parses JSONL records (types: `assistant`, `user`, `system`, `progress`)
  - Tracks agent states: Active, Idle, NeedsApproval
  - Manages timers for permission delays and state transitions
  - **Recent Sessions detection** (added 2026-05-22): pure `computeRecentSessions(rootURL:openTabPaths:)` enumerates all `.jsonl` files in `/projects/`, dedupes by directory, sorts by mod date, excludes paths already open in tabs, and limits to 10. Refreshed via dedicated 5s timer (`recentSessionsTimer`), independent of JSONL parsing.

### 2. **State Management**
- **AgentState.swift**: Core data models
  - `Agent`: Represents a running Claude Code agent with status, tools, approvals
  - `PendingApproval`: Tool use request awaiting permission
  - `AgentStatus`: Enum for Active/Idle/NeedsApproval
  - `TerminalTab`: Terminal emulator session representation
  - `RecentSession`: Inactive session shown in "Recientes" UI section (id=dirPath, projectName, directoryURL, lastActivity, source)

### 3. **Terminal Integration**
- **TerminalLauncher**: Wraps SwiftTerm's LocalProcessTerminalView
  - Spawns login shell in specified directory
  - Manages process lifecycle and I/O
- **TerminalTabBar + TerminalTabButton**: Tab UI for multiple shells
- **NativeTerminalView**: NSViewRepresentable bridge to SwiftTerm

### 4. **UI Layer**
- **ContentView**: Main agent list + terminal combined window
- **RecentSessionsView + RecentSessionRow**: Collapsible "Recientes (N)" section under active agents, with play button to open terminal
- **FloatingWindowManager + FloatingPanel**: Always-on-top macOS panel
- **ApprovalDetailView**: Full-screen modal for approval detail
- **CompactApprovalCard**: Inline approval card in floating overlay
- **HeaderView, AgentListView, StatusDot**: Smaller UI components

### 5. **Access & Simulation**
- **FolderAccessManager**: Grants access to ~/.claude directory
- **SimulatorManager**: Test mode - replays JSONL files at variable speed

## Data Flow

```
FileSystem (.jsonl logs)
    ↓
ClaudeLogMonitor.scanDirectory()       (every 1s)
    ↓
readNewLines() → parseRecord()
    ↓
Agent state updated (activeToolIds, pendingApprovals, status)
    ↓
publishState() → @Published agents array
    ↓
ContentView + FloatingAgentView rerender
    ↓
User interaction (approve, dismiss, open terminal)
    ↓
Flag file written or timer triggered

────────────────────────────────────────────

ClaudeLogMonitor.loadRecentSessions()  (every 5s, independent)
    ↓
computeRecentSessions(rootURL:openTabPaths:) → [RecentSession]
    ↓
DispatchQueue.main → @Published recentSessions
    ↓
RecentSessionsView renders if !recentSessions.isEmpty
    ↓
User taps play button → openTerminalForRecentSession()
```

## Key Timers

- **pollTimer** (1s): JSONL scanDirectory for active session tailing
- **recentSessionsTimer** (5s): Refresh recent sessions list (cheaper than pollTimer's file reads)
- **permissionDelay** (5s): After tool_use seen, wait before marking "Needs Approval"
- **textIdleDelay** (5s): After no tool_use, wait before marking "Idle"
- **cleanupTimer** (300s): Remove stale /tmp/claude-agent-monitor flag files
- **Playback timer** (SimulatorManager): Variable-speed test mode simulation

## Key Patterns

### Pure compute / impure orchestrate
`computeRecentSessions` is a pure function (no instance state, no side effects) so it is unit-testable. `loadRecentSessions` is the orchestrator: pulls live `terminalTabs`, calls the pure function, dispatches the result to `@Published`. This pattern lets us validate the scanning logic in isolation (Swift script + temp directories), unblocking development when Xcode test bundles fail to load due to code signing issues.

### Path normalization for filesystem comparisons
On macOS, `/tmp` and `/var` are symlinks to `/private/tmp` and `/private/var`. When comparing paths from different sources (e.g., `TerminalTab.directory.path` vs. `FileManager.enumerator` results), normalize both sides with `URL.resolvingSymlinksInPath().path` to avoid false negatives.

## Module Organization

| Module | Purpose |
|--------|---------|
| State | Data models (Agent, PendingApproval, RecentSession, TerminalTab) |
| Monitoring | JSONL parsing, log tailing, state updates, recent sessions scanning |
| Terminal | Shell integration via SwiftTerm |
| UI | SwiftUI views and window management |
| Access | Folder permissions and test simulation |
| App | Entry point and scene setup |
