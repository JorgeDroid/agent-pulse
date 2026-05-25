---
decision: 012-bug-capture-snapshots
status: ✅ Implemented
date: 2026-05-24
supersedes: none
related: 002-observability-first, 007-approval-flow-incomplete
---

# 012. On-demand bug capture snapshots

## Decision
Add a `BugReporter` module that, on user trigger (⌘⇧B), dumps a full snapshot
of app state to `~/Library/Application Support/AgentPulse/bugs/<id>/` and
opens Finder there.

## Rationale
- **`os.Logger` is continuous and lossy.** Console.app shows the firehose but
  the user can't easily pin "here is the exact state at the moment X went
  wrong." By the time they realize the widget is showing the wrong options,
  the relevant log lines have scrolled past.
- **Terminal↔widget bugs are stateful.** Diagnosing them requires correlating
  three independent state machines (JSONL parse → AgentState, widget render,
  PTY buffer). Asking the user to manually paste all three is a tax that means
  bugs go unreported.
- **The fix is asymmetric.** Capture is one keystroke for the user but yields
  ~10x the diagnostic value vs. a written description. The ROI is unambiguous.
- **Sandbox-safe.** Dumping to App Support requires no permission prompt and
  doesn't depend on the user having granted access to any particular folder.
- **Repo separation.** Scratch dumps live in App Support; curated tickets the
  user wants to keep get copied into `bugs/` and committed. Future Claude
  sessions read the committed ones.

## Alternatives considered
- **Always-on session recording.** Tail every JSONL + metrics to a rolling log.
  Rejected: too much disk for normal operation; same lossy-firehose problem as
  Console.app; the *trigger* is what makes captures useful.
- **Submit bugs to a remote endpoint.** Rejected: no backend exists; privacy
  surface (user's JSONL contains prompts); local-first is the project's style.
- **Pure screenshot tool.** Rejected: doesn't capture structured state
  (`PendingApproval.options`); user can take screenshots themselves.

## Trade-offs
- User still has to fill in "Expected vs Actual" and the TUI option list — the
  app cannot read Claude Code's permission prompt state (decision 007).
- Adds one Swift file (~150 lines) + small `PulseCommands` change.
- Dump folder grows unbounded; we accept this v1 and add a "trim to last 50
  captures" sweep later if it becomes a problem.

## Observability
- `bug_captures_total` counter, `bug_capture_duration_ms` timer.
- Each capture logs start + completion (with duration + folder URL) under the
  `ui` category.
