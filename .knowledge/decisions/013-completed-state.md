---
decision: 013-completed-state
status: ✅ Implemented
date: 2026-05-24
supersedes: none
related: 008-buffer-driven-status, 014-anomaly-detection-architecture
---

# 013. Add `.completed` agent state (blue)

## Decision
Extend `AgentStatus` with a new case `.completed`, rendered in blue. Wire `ClaudeLogMonitor` to transition an agent into `.completed` when its terminal process ends successfully.

`.idle` semantics tighten to mean: "agent registered, but no terminal attached, OR no recent activity for a stale-threshold (5 min+)". Process-ended is no longer conflated with idle.

## Rationale
- **`idle` was overloaded.** Both "I opened this an hour ago and walked away" and "the Claude Code process exited cleanly 3 seconds ago" mapped to the same state. Visually identical, semantically different.
- **The user reported it as a real source of confusion** while testing the widget — a freshly-finished session is meaningfully different from a stale one, and the UI should reflect that.
- **Color enables fast triage.** Blue = "this finished, you can ignore or archive". Slate-grey idle = "this is stale, click to resume if you care."

## State transitions
```
.active ──(no tool for 5s)──► .idle
.active ──(approval required for 5s)──► .needsApproval
.needsApproval ──(option chosen, terminal resumes)──► .active
.active ──(terminal process terminated)──► .completed       (NEW)
.completed ──(terminal re-spawned via .openTerminal)──► .active
.idle ──(terminal re-spawned)──► .active
```

## Anomaly net
A Category A rule `completed_misclassified_as_idle` fires if we ever observe an agent in `.idle` whose terminal process has ended within the last 30s. Protects the invariant against regression.

## Trade-offs
- Every exhaustive `switch` on `AgentStatus` needs a new branch. Swift will fail the build if any are missed — that's the point.
- One new color token (`PulseColor.completed`, OKLCH ~`oklch(0.78 0.14 240)` — peer of the existing accents).
- `MenuBarMenuView`'s "X running / Y need approval" summary may want to add "Z completed" — deferred to v1.1 to keep this change small.
