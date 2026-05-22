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

### 2. **State Management**
- **AgentState.swift**: Core data models
  - `Agent`: Represents a running Claude Code agent with status, tools, approvals
  - `PendingApproval`: Tool use request awaiting permission
  - `AgentStatus`: Enum for Active/Idle/NeedsApproval
  - `TerminalTab`: Terminal emulator session representation

### 3. **Terminal Integration**
- **TerminalLauncher**: Wraps SwiftTerm's LocalProcessTerminalView
  - Spawns login shell in specified directory
  - Manages process lifecycle and I/O
- **TerminalTabBar + TerminalTabButton**: Tab UI for multiple shells
- **NativeTerminalView**: NSViewRepresentable bridge to SwiftTerm

### 4. **UI Layer**
- **ContentView**: Main agent list + terminal combined window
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
ClaudeLogMonitor.scanDirectory()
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
```

## Key Timers

- **permissionDelay** (5s): After tool_use seen, wait before marking "Needs Approval"
- **textIdleDelay** (5s): After no tool_use, wait before marking "Idle"
- **Playback timer** (SimulatorManager): Variable-speed test mode simulation

## Module Organization

| Module | Purpose |
|--------|---------|
| State | Data models (Agent, PendingApproval, etc.) |
| Monitoring | JSONL parsing, log tailing, state updates |
| Terminal | Shell integration via SwiftTerm |
| UI | SwiftUI views and window management |
| Access | Folder permissions and test simulation |
| App | Entry point and scene setup |
