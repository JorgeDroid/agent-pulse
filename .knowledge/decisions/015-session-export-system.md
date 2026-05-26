---
decision: 015-session-export-system
status: 📝 Proposed
date: 2026-05-25
supersedes: none
related: 012-bug-capture-snapshots, 013-completed-state
---

# 015. Session Export System — ZIP package with Markdown report + raw JSONL log

## Decision
Implement a session export feature that allows developers to package an active or completed agent session into a `.zip` file using `NSSavePanel` and macOS `/usr/bin/ditto`.

The exported ZIP archive will contain:
1. `session_report.md`: A beautifully structured Markdown summary including agent metadata, status, metrics, and a sequential Activity Timeline (Thinking → Action → Result → System).
2. `timeline_events.json`: A structured JSON array of all captured `TimelineEvent` records.
3. `session_log.jsonl`: The raw log of the Claude Code session, enabling other team members to load and replay the session locally using the **Test Mode** (Simulator) feature of Agent Pulse.

The UI will expose an "Export" button (share icon) in the header of the `ActivityTimelineView`.

## Rationale
- **Collaboration-ready formats**: Teams share session logs to debug agent behaviors, analyze tool usage, or document complex workflows. Offering both a rich Markdown document (for quick reading/GH issues) and a raw `.jsonl` file (for playback) meets both human and automated needs.
- **Offline playback**: Exporting the `.jsonl` file guarantees that any developer can load it back into their local Agent Pulse client in Test Mode, reconstructing the exact timeline, active actions, and status transitions.
- **Mac-native Save Panel**: Utilizing `NSSavePanel` provides a consistent macOS experience, letting the user decide exactly where to save their export.
- **Zero-dependency zipping**: Standard Xcode projects avoid heavy third-party compression libraries when possible. Running `/usr/bin/ditto -c -k <source> <zip>` via `Process` is highly robust, standard across macOS, and handles compression cleanly in a temporary directory.

## Trade-offs
- Exporting requires access to the agent's active JSONL files. Since `ClaudeLogMonitor` already tracks the active file descriptors and file offsets, it can resolve the file path via `jsonlFiles(forAgentId:)`.
- Requires UI interaction inside the Dashboard window. Exposing it in the `ActivityTimelineView` is optimal since it is contextually tied to the agent whose session is being viewed.

## Observability
- Add `session_exports_total` counter to track exports.
- Log export status, size, and duration to standard `PulseLogger` under `.ui` category.
