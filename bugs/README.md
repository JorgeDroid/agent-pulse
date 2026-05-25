# Agent Pulse — Bug Capture

This folder tracks **terminal ↔ widget inconsistencies** and other bugs that are
hard to diagnose without a snapshot of app state at the moment of failure.

Two surfaces feed it:

| Surface | Location | Purpose |
|---|---|---|
| Dump folder | `~/Library/Application Support/AgentPulse/bugs/` | Where the app's `BugReporter` writes automated snapshots (⌘⇧B, or "File → Report Bug…"). Scratch space — not tracked in git. |
| Tracked tickets | `bugs/` (this folder) | Curated reports you decide to keep. Tracked in git so I can read them later. |

## Workflow

When you hit a bug:

1. **Repro it** with the widget + terminal visible.
2. Press **⌘⇧B** (or use the menu bar item "Report Bug…").  
   `BugReporter` writes a timestamped folder to `~/Library/Application Support/AgentPulse/bugs/<id>/` containing:
   - `report.md` — pre-filled with everything the app knows (see [TEMPLATE.md](TEMPLATE.md))
   - `agent-state.json` — every `AgentState` snapshot (incl. `pendingApproval.options`)
   - `jsonl-tail.txt` — last 200 lines of the active agent's `.jsonl`
   - `metrics.json` — `PulseMetrics` snapshot at moment of capture
   - `app-info.txt` — commit hash, build date, macOS version
3. **Finder opens** to that folder (the app does this for you).
4. Add your own context to `report.md` — "Expected", "Actual", "Steps to repro" (the app fills the rest).
5. (Optional) Drop a screenshot of the widget + terminal side-by-side into the folder.
6. **If it matters**: copy the folder into `bugs/<YYYY-MM-DD-short-slug>/` here and commit. That makes it permanent and visible to future Claude sessions.

## What to capture for terminal↔widget bugs specifically

These are the ones with the worst diagnosability and the highest payoff for capturing well. The template asks for them; the app pre-fills as much as it can:

- **Widget options shown** — exact label list rendered in `CompactApprovalCard`
- **Terminal options shown** — what Claude Code actually printed (screenshot or paste of the TUI)
- **Action taken** — which widget button you pressed
- **Payload sent** — what `WidgetApprovalSender` actually wrote to the PTY
- **Terminal response** — next JSONL message after the action
- **Mismatch type**:
  - `OPTIONS_DRIFT` — widget options ≠ terminal options
  - `STALE_WIDGET` — widget kept showing approval after user resolved it in terminal
  - `STALE_TERMINAL` — terminal kept waiting after user clicked in widget
  - `WRONG_OPTION_SENT` — widget sent option N but terminal received option M
  - `NO_OPTION_SENT` — widget click did nothing observable in PTY

These tags are what I grep for first when reading bug history.

## Anti-patterns

- Don't paste raw multi-MB JSONL into the report. Trim to ±20 lines around the failure. The auto-capture already does this.
- Don't include `~/.claude/projects/.../uuid.jsonl` paths from someone else's machine without scrubbing. Use `<HOME>/.claude/...` in the report body.
- Don't track screenshots of OTHER apps' windows — only Agent Pulse + the terminal pane being monitored.
