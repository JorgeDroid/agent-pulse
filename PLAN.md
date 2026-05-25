# PLAN.md — Bug Capture (BugReporter)

**Status:** Active  
**Date:** 2026-05-24  
**Owner:** assistant + user  
**Knowledge:** [[modules/bug-capture]] · [[decisions/012-bug-capture-snapshots]]  
**Closes user request:** "is it possible to create a bug log storage on this folder so you can catch terminal-widget inconsistencies"

> Other plan documents (`PLAN_v1.1.md`, plus the in-flight Pulse Bar / approval-card / 3-column dashboard work) remain valid. This plan is **additive** and does not block them. It is scoped to one feature: a triggered snapshot of app state for diagnosing bugs.

---

## Goal
Give the user one keystroke (⌘⇧B) that produces a complete, structured snapshot of the app's current state, written to a sandbox-safe location, so terminal↔widget inconsistencies can be diagnosed asynchronously.

## Non-goals
- Continuous session recording (rejected in decision 012).
- Remote submission / telemetry pipeline.
- Automatic detection of inconsistencies — the user still triggers; the app captures.
- Screenshot capture (out of scope v1; user adds manually).
- Reading Claude Code's TUI permission prompt state (impossible per [[decisions/007-approval-flow-incomplete]]).

## Success criteria
- [ ] ⌘⇧B inside any Agent Pulse window writes a complete bug folder + opens Finder.
- [ ] Menu bar item "Report Bug…" does the same.
- [ ] Each capture contains: `report.md`, `agent-state.json`, `jsonl-tail.txt`, `metrics.json`, `app-info.txt`, `terminal-tail.txt`, `widget-state.json`.
- [ ] Capture completes in < 500ms for a typical session (≤ 10 agents, JSONL ≤ 50MB).
- [ ] Capture works with **zero** filesystem permission prompts (writes only to app's App Support container).
- [ ] `bug_captures_total` counter and `bug_capture_duration_ms` timer published via `PulseMetrics`.
- [ ] `bugs/README.md`, `bugs/TEMPLATE.md`, `bugs/EXAMPLE-options-drift.md` exist in repo root (✅ done before this plan).
- [ ] Build is green; manually verified by triggering capture and inspecting the folder.

---

## Architecture

```
User presses ⌘⇧B (or clicks menu item)
        │
        ▼
PulseCommands / MenuBarMenuView
        │  reads from environment
        ▼
BugReporter.capture(
   focal: AgentState?,           // optional — the agent the user was looking at
   logMonitor: ClaudeLogMonitor, // for agents + JSONL paths
   floatingManager: FloatingWindowManager, // for widget render state
   simulator: SimulatorManager   // for test-mode flag
) -> URL
        │
        ▼
   Writes ~/Library/Application Support/AgentPulse/bugs/<id>/
        │
        ▼
   NSWorkspace.shared.activateFileViewerSelecting([folderURL])
```

`BugReporter` is **pure**: takes its inputs, writes to disk, returns the URL. No state, no singleton. Single static `capture(...)` entry point so it's trivially testable.

---

## File layout
```
Agent Monitor/Agent Pulse/
   BugReporter.swift                  (NEW, ~180 LOC)
   Agent_PulseApp.swift               (modified — adds ⌘⇧B + menu item)
```
No other source files change.

---

## BugReporter contract

```swift
enum BugReporter {
    struct CaptureResult {
        let folderURL: URL
        let durationMs: Int
    }

    /// Snapshots all available app state to a new timestamped folder under
    /// ~/Library/Application Support/AgentPulse/bugs/<YYYY-MM-DD-HHMMSS-uuid>/
    /// and opens Finder there. Returns the folder URL.
    static func capture(
        focal: AgentState?,
        logMonitor: ClaudeLogMonitor,
        floatingManager: FloatingWindowManager,
        simulator: SimulatorManager
    ) -> CaptureResult
}
```

### What each output file contains

**`report.md`** — copy of `bugs/TEMPLATE.md` with these fields pre-filled:
- timestamp, captured-by, mismatch type blank
- "Active agent" block populated from `focal` (or first agent with `needsApproval`, else first agent)
- "Widget snapshot" block populated from `floatingManager` state
- Everything else left as the template's placeholder text for the user to fill

**`agent-state.json`** — array of objects, one per agent in `logMonitor.agents`:
```json
{
  "id": "uuid",
  "projectName": "string",
  "jsonlPath": "/...",
  "status": "active|needsApproval|idle|streaming",
  "lastActivity": "ISO8601",
  "pendingApproval": {
     "toolUseId": "string",
     "toolName": "Bash|Edit|...",
     "summary": "string",
     "options": ["...", "..."]   // may be empty
  } | null,
  "currentTool": "string|null",
  "messageCount": 123
}
```

**`jsonl-tail.txt`** — for the focal agent only (or first `needsApproval` agent): last 200 lines of its `.jsonl`. If no focal agent, empty file with a one-line note.

**`metrics.json`** — `PulseMetrics.snapshot()` serialized as JSON.

**`app-info.txt`** — plain text:
```
commit:  <git sha or "unknown">
build:   <Info.plist CFBundleVersion>
date:    <ISO8601 capture time>
macOS:   <ProcessInfo.processInfo.operatingSystemVersionString>
locale:  <Locale.current.identifier>
testMode: <true/false from SimulatorManager>
```

**`terminal-tail.txt`** — last ~40 visible lines from SwiftTerm's buffer for the focal agent. Read via `TerminalLauncher.snapshotVisibleBuffer()` (helper to add if not already present — see "Spike" below).

**`widget-state.json`**:
```json
{
  "isFloating": true,
  "agentCount": 3,
  "renderedVariant": "singleBar|multiBar|wideMultiBar|empty",
  "approvalCardVisible": true,
  "approvalCardOptions": ["Approve", "Dismiss"]
}
```

### Error handling
- Folder create failure → `PulseLogger.error(.error, ...)`, return result with empty folderURL. UX shows nothing — silent failure is acceptable for v1 (the user will notice Finder didn't open).
- Per-file write failure → log + continue with remaining files; the folder still exists.
- JSONL read failure → write `jsonl-tail.txt` with a one-line error message; don't abort the whole capture.

---

## UX wiring

### Keyboard shortcut
In `PulseCommands` (`Agent_PulseApp.swift:104`):
```swift
Button("Report Bug…") {
    BugReporter.capture(focal: nil, logMonitor: …, floatingManager: …, simulator: …)
}
.keyboardShortcut("b", modifiers: [.command, .shift])
```

Problem: `PulseCommands` only has `logMonitor` injected today; it needs `floatingManager` and `simulator`. Either:
- (a) Extend `PulseCommands` to take all four (preferred — small change), or
- (b) Make the capture lazy: read from a shared singleton.

Pick **(a)**. Cleaner, no new singletons.

### Menu bar item
In `MenuBarMenuView` (`Agent_PulseApp.swift:127`), after the floating toggle:
```swift
Divider()
Button("Report Bug…") {
    _ = BugReporter.capture(focal: nil, logMonitor: logMonitor,
                            floatingManager: floatingManager, simulator: simulator)
}
.keyboardShortcut("b", modifiers: [.command, .shift])
```

### Per-agent kebab item (deferred to v1.1)
A "Report Bug" item in each Dashboard row's kebab menu that passes that agent as `focal`. Out of scope for this plan to keep the diff small.

---

## Spike: do we have a "snapshot visible buffer" API on the terminal?

Before writing `BugReporter`, check whether `TerminalLauncher` (or whatever owns the SwiftTerm view per agent) exposes a "give me the last N rows of visible buffer as plain text" method.

- If **yes**: use it for `terminal-tail.txt`.
- If **no**: write `terminal-tail.txt` with `"<terminal snapshot not implemented in v1 — paste manually>"` and add a TODO. Adding such an API is its own ~30-line change and shouldn't block this plan.

This is the only unknown. Resolved via `knw_search "TerminalLauncher snapshot visible buffer"`; if no hit, treat as "no" and ship the v1 stub.

---

## Observability (Gate 3)

| Hook | Type | Location |
|---|---|---|
| `bug_captures_total` | counter, `PulseMetrics` | `BugReporter.capture` start |
| `bug_capture_duration_ms` | timer, `PulseMetrics` | `BugReporter.capture` span |
| `"BugReporter capture started"` | log `.ui` info | `BugReporter.capture` first line |
| `"BugReporter capture completed in \(ms)ms → \(folderURL.lastPathComponent)"` | log `.ui` info | `BugReporter.capture` last line |
| `"BugReporter failed: \(error)"` | log `.error` error | per-file catch blocks |

---

## Step-by-step execution

1. ✅ **Done** — Repo scaffolding (`bugs/README.md`, `bugs/TEMPLATE.md`, `bugs/EXAMPLE-options-drift.md`).
2. ✅ **Done** — Knowledge module + decision (`modules/bug-capture.md`, `decisions/012-bug-capture-snapshots.md`).
3. ✅ **Done** — This PLAN.md.
4. **Spike** — `knw_search` for terminal buffer snapshot API. Decide whether `terminal-tail.txt` is real or a stub.
5. **Write `BugReporter.swift`** — pure module, all logic, no UI imports.
6. **Wire `PulseCommands`** — extend ctor to take all 4 envs; add ⌘⇧B button.
7. **Wire `MenuBarMenuView`** — "Report Bug…" item.
8. **Build** — `xcodebuild -scheme "Agent Pulse" -destination 'platform=macOS' build`.
9. **Manual verify** — run app, press ⌘⇧B, confirm Finder opens to a folder with all 7 files present and well-formed.
10. **Commit** — single commit: `"Bugs: BugReporter snapshot helper + ⌘⇧B trigger"`.

---

## Risks & mitigations

| Risk | Mitigation |
|---|---|
| `PulseCommands` env extension breaks the existing ⌘T/⌘D shortcuts | Small surgical change; bind types explicitly; build will catch regressions. |
| Capture writes a huge JSONL tail and freezes UI for a beat | Tail is 200 lines via `String.split` from the end; bounded. Run capture on main thread (it's fast enough) for v1; can move off-thread if metrics show > 100ms. |
| App Support folder creation fails on first launch | `FileManager.url(for: .applicationSupportDirectory, ...)` is universally available; we still wrap in try and log on failure. |
| User can't find the dump folder | Finder auto-opens after capture. Also surface the path in a toast (deferred to v1.1 — out of scope here). |
| Privacy: JSONL contains prompts and project paths | The folder is local-only, never transmitted. README warns about scrubbing before sharing. |

---

## Out of scope (future tickets)
- Per-agent kebab "Report Bug" with `focal` populated.
- Toast/HUD confirming capture (e.g. "Bug folder copied to clipboard").
- Auto-trim oldest captures when count > 50.
- Screenshot capture via ScreenCaptureKit.
- "Diff" view that compares widget-state.json vs JSONL-derived expected state.
- Background submission to a remote bug tracker.
