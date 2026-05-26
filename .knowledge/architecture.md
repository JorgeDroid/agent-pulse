---
module: architecture
updated: 2026-05-22
files: []
---

## Purpose
Agent Pulse is a comprehensive observability dashboard and terminal session coordinator for AI coding agents. It unifies logs, database states, and active terminal tabs in a single, responsive glassmorphic layout, solving the visibility problem in agentic software engineering.

## Decisions
- **Abstract AgentMonitor Protocol**: Introduced `AgentMonitorProtocol` to decouple the UI from specific log monitors. This allows adding providers like Claude Code, Antigravity CLI, and OpenCode seamlessly.
- **PTY Buffer Interception**: Subclassed `LocalProcessTerminalView` as `PulseProcessTerminalView` to intercept output ranges, bells, and terminations before they are consumed/dropped by parent components.
- **Background Serial Queues**: Scan and parsing operations are offloaded to background GCD queues (`com.agent.pulse.antigravity`, etc.) to prevent blocking the UI.
- **Unified Terminal State Engine** ([[decisions/019-unified-terminal-state-engine]]): A provider-agnostic `TerminalActivityProbe` owned by each `TerminalLauncher` publishes a canonical `working / waiting / done` state to a new `AgentStateAggregator`. Provider monitors are forbidden from writing `Agent.status` — they only contribute discovery and enrichment. Supersedes [[decisions/008-buffer-driven-status]] which was Claude-coupled.

## Core Architecture Layers

1. **Discovery & Enrichment (provider monitors)** — `ClaudeLogMonitor`, `AntigravityMonitor`, `OpenCodeMonitor`. Each `AgentMonitorProtocol` implementer publishes:
   - `agents: [Agent]` — sessions it has discovered.
   - `dataDerivedStatus: [UUID: DataDerivedStatus]` — fallback status when no terminal is owned (`.activeTurn / .pendingApproval / .idle`).
   No provider may write `Agent.status` directly.
2. **Terminal observation (`TerminalActivityProbe`)** — owned by `TerminalLauncher` for its full lifetime. Consumes byte events, bells, and process-termination from `PulseProcessTerminalView`, plus a row-snapshot closure. Runs a chain of `TerminalSignalDetector` instances and publishes `observedState: TerminalObservedState` (`.working / .waiting(WaitingHint) / .done(DoneHint)`).
3. **Aggregation (`AgentStateAggregator`)** — new layer between monitors and UI. Owns the union of agents, `currentTerminalAgentId`, `terminalsByAgent`, `singleAttentionAgentId`, all terminal-management methods. Runs the merge rule: probe wins when present; otherwise `dataDerivedStatus` fills in.
4. **UI** — SwiftUI views depend on `AgentStateAggregator` (not on individual provider monitors).

## Patterns
The monitoring system uses a unified state publishing model:

```
Provider Monitors ──► dataDerivedStatus ──┐
                                          ├──► AgentStateAggregator (merge) ──► SwiftUI HUD / Dashboard
TerminalLaunchers ──► TerminalActivityProbe ──┘
```

## Constraints
- Do not perform disk I/O or database queries directly on the Main Thread.
- Never write to or modify log/session folders owned by other CLI processes.

## Tech Stack
- **Language**: Swift — for native macOS performance, system integrations, and thread-safety.
- **UI Framework**: SwiftUI — for reactive updates and modern glassmorphic animations.
- **State management**: Combine — for declarative streams and state synchronization.
- **PTY Integration**: SwiftTerm — for high-performance virtual terminal emulation.

