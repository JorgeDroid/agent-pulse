---
module: bug-capture
description: BugReporter — on-demand snapshot of app state for diagnosing terminal↔widget inconsistencies. Triggered by ⌘⇧B or menu item.
---

# Bug Capture

## Purpose
Most painful bugs in Agent Pulse are **terminal ↔ widget inconsistencies**: the
widget shows different options than the TUI, a widget click doesn't reach the
PTY, the widget keeps showing approval after the user already resolved it in
the terminal. These are hard to reproduce from a verbal description and
impossible to debug retroactively without a snapshot of the exact state at the
moment of failure.

`BugReporter` fixes that: one keyboard shortcut (⌘⇧B) dumps everything the app
knows about its current state into a timestamped folder, then opens Finder
there so the user can add their own context.

This module closes the diagnostic gap that motivates
[[decisions/007-approval-flow-incomplete]] and the broader observability work in
[[decisions/002-observability-first]] — `PulseLogger`/`PulseMetrics` give
*continuous* telemetry; `BugReporter` gives a *triggered* snapshot.

## Surfaces

### App-writable dump folder
`~/Library/Application Support/AgentPulse/bugs/<YYYY-MM-DD-HHMMSS-uuid>/`

Sandbox-safe (the app's container), no permission prompts. Each bug capture
creates one subfolder containing:

| File | Contents |
|---|---|
| `report.md` | Pre-filled bug template (see `bugs/TEMPLATE.md` in repo root). Mismatch type left blank for user to fill. |
| `agent-state.json` | Every `AgentState` snapshot: id, project, status, pendingApproval (incl. `options`), lastActivity, timestamps. |
| `jsonl-tail.txt` | Last 200 lines of the active agent's `.jsonl`. |
| `metrics.json` | `PulseMetrics` snapshot — counters, timers, gauges. |
| `app-info.txt` | Git commit hash (compiled in via Info.plist), build date, macOS version, locale. |
| `terminal-tail.txt` | Last ~40 visible lines from SwiftTerm's buffer (per active agent). |
| `widget-state.json` | What `CompactApprovalCard` would render *right now*: variant, options, button enablement. |

### Repo `bugs/` folder (tracked)
The user manually copies meaningful dumps from the App Support folder into
`bugs/<YYYY-MM-DD-short-slug>/` in the repo. Tracked in git. This is what
future Claude sessions see; the App Support folder is scratch space the user
can wipe freely.

## Triggers
| Trigger | Location | Behavior |
|---|---|---|
| ⌘⇧B (global within app) | `PulseCommands` | Captures everything, opens Finder to the new folder. |
| "Report Bug…" menu item | `MenuBarMenuView` | Same as ⌘⇧B. |
| Per-agent "Report Bug" kebab item | (future) Agent row menu in Dashboard | Captures with that agent marked as the focal agent in `report.md`. |

## What it does NOT capture
- **Other users' projects.** Only agents currently visible to this `ClaudeLogMonitor`.
- **Screenshots.** macOS sandbox screenshot APIs require ScreenCaptureKit permission. Out of scope for v1 — user adds screenshots manually.
- **TUI permission prompts in raw form.** SwiftTerm gives us the rendered visible buffer (`terminal-tail.txt`); we cannot recover the structured option list because Claude Code's permission state is local to its CLI process (see [[decisions/007-approval-flow-incomplete]]). The whole point of BugReporter is to make this gap visible so the user can pin the actual TUI options into `report.md` manually.

## Observability hooks
- **Log:** `PulseLogger.info(.ui, "BugReporter capture started")` / `…completed in \(ms)ms`
- **Metric counter:** `bug_captures_total` (incremented per capture)
- **Metric timer:** `bug_capture_duration_ms` (snapshot serialization time)

## Files
| File | Responsibility |
|---|---|
| `BugReporter.swift` (new) | `static func capture(focal: AgentState?) -> URL` — does all the work, returns folder URL. Pure I/O + serialization. |
| `Agent_PulseApp.swift` | Wires ⌘⇧B in `PulseCommands` and "Report Bug…" item in `MenuBarMenuView`. |
| `bugs/README.md`, `bugs/TEMPLATE.md`, `bugs/EXAMPLE-options-drift.md` | Repo-level docs for the manual workflow. |

## Related decisions
- [[decisions/002-observability-first]] — continuous telemetry; BugReporter is the snapshot complement.
- [[decisions/007-approval-flow-incomplete]] — the canonical bug class this exists to debug.
- [[decisions/012-bug-capture-snapshots]] (new) — design rationale.
