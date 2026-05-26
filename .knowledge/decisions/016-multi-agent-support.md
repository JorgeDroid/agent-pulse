---
decision: 016-multi-agent-support
status: 📝 Approved
date: 2026-05-25
supersedes: none
related: 015-session-export-system
---

# 016. Multi-Agent Support — Refactoring Monitoring Architecture for Antigravity CLI & OpenCode

## Decision
Introduce an abstract `AgentMonitorProtocol` to refactor Agent Pulse's monitoring architecture from a hardcoded Claude-only system into a modular, multi-agent hub. We will support:
1. **Claude Code** (via existing `ClaudeLogMonitor`)
2. **Antigravity CLI** (`agy`) (via a new `AntigravityMonitor` parsing JSONL transcripts at `~/.gemini/antigravity-cli/brain/`)
3. **OpenCode** (via a new `OpenCodeMonitor` querying the SQLite database at `~/.local/share/opencode/opencode.db` or parsing its diagnostic logs at `~/.local/share/opencode/log/`)

### Protocol Design
```swift
protocol AgentMonitorProtocol: AnyObject, ObservableObject {
    var agents: [Agent] { get }
    var recentSessions: [RecentSession] { get }
    func startMonitoring()
    func stopMonitoring()
    func openTerminalForRecentSession(_ session: RecentSession)
}
```

### Antigravity CLI Integration
Antigravity CLI transcripts are stored in JSONL at `~/.gemini/antigravity-cli/brain/<uuid>/.system_generated/logs/transcript.jsonl`.
We will watch the `brain` directory using `FileManager` and `FSEvents` (or standard folder scanning), and tail `transcript.jsonl` files.
We map its step types (`USER_INPUT`, `PLANNER_RESPONSE`, `TOOL_CALL`, `SYSTEM`) to `AgentStatus` transitions.

### OpenCode Integration
OpenCode uses a central SQLite database. Since macOS includes `sqlite3` natively in the SDK, we will query this database using Swift's native SQLite C-bindings or basic polling to extract the active session state and messages without pulling in external package dependencies.

## Rationale
- **Modular Multi-Agent Hub**: Decoupling the UI from Claude-specific log formats makes the app generic and extensible.
- **Dependency-Free SQLite**: Querying `opencode.db` using the standard Swift `sqlite3` C interface keeps the Xcode project lightweight and compilation-fast.
- **Antigravity CLI First-Class Citizen**: Since Antigravity CLI stores fully structured transcripts with detailed tool calls and statuses, we can reconstruct rich interactive timelines.

## Trade-offs
- Reading a local SQLite database in real-time requires polling or file-watching `opencode.db-wal` (write-ahead log) changes to detect updates. SQLite polling at a moderate frequency (e.g. 2s) is very light on system resources.

## Observability
- **Logs**: Distinct category tags (`"AntigravityMonitor"`, `"OpenCodeMonitor"`) in `PulseLogger`.
- **Metrics**: 
  - `antigravity_sessions_total`
  - `opencode_sessions_total`
  - `db_queries_latency_ms` for SQLite queries.
