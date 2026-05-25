---
module: anomaly-detection
description: AnomalyDetector — automatic rule-based capture of behaviors the user has flagged as suspicious. Subscribes to ClaudeLogMonitor state + WidgetActionBus events. Each match triggers a BugReporter auto-capture.
---

# Anomaly Detection

## Purpose
[[modules/bug-capture]] handles **manual** snapshots (⌘⇧B). This module handles **automatic** snapshots: when behaviors the user has flagged as broken happen in the wild, capture them without requiring the user to press anything.

This exists because the user has been describing behaviors verbally ("when the widget shows more than 3 options", "when clicking idle doesn't resume") and we want each of those described patterns to translate into a permanent automated check.

## Two rule categories

### Category A — State snapshot rules
Pure functions of `Agent` (or `[Agent]`). Run on every publish of `ClaudeLogMonitor.$agents`. No state, no timing.

Example: `unusual_approval_shape`
```
fired when agent.primaryApproval.options has count != 3
   OR labels don't approximately match {yes, yes_always|always, no|reject}
```

### Category B — Action→effect rules
Stateful. Watch for a user action (widget click), arm a watchdog (5–10s), then check whether the expected downstream effect was observed.

Example: `widget_click_not_reflected_in_terminal`
```
on .approvalOption(agentId, payload):
  start 8s watchdog
  if during window, agent emits new JSONL message OR transitions out of needsApproval → OK
  else → fire anomaly
```

The bridge between widget actions and rules is the `WidgetActionBus` (small Combine subject).

## Throttle
Per `(ruleName, agentId)` pair: max 1 anomaly capture per 60s. Prevents a steady-state mismatch from filling the disk with thousands of duplicate captures.

## Output
Each match calls `BugReporter.capture(..., kind: .auto(ruleName: …))`, which routes the dump to:
`~/Library/Application Support/AgentPulse/bugs/auto/<ruleName>/<timestamp>-<id>/`

(Manual captures via ⌘⇧B continue to land in `…/bugs/manual/<id>/`.)

Auto-capture `report.md` files come pre-filled with:
- `mismatch_type` set from the rule (e.g. `OPTIONS_DRIFT` for `unusual_approval_shape`)
- "Captured by" set to `AnomalyDetector / <rule>`
- "Hypothesis" set to the rule's `description` field

## Adding a new rule
1. User describes a behavior in conversation.
2. We classify Category A or B and write a `Rule` struct in `AnomalyDetector.swift`.
3. Register it in `AnomalyDetector.allRules`.
4. Build, ship. Next time the behavior happens, it captures itself.

## Observability hooks
- `anomaly_rule_evaluations_total{rule}` — counter, every time a rule's predicate runs
- `anomaly_rule_fires_total{rule}` — counter, every time a rule fires (passed throttle)
- `anomaly_rule_throttled_total{rule}` — counter, fires suppressed by throttle
- `PulseLogger.info(.ui, "Anomaly fired: \(rule) for agent \(id) → \(folderURL)")`
- `PulseLogger.debug(.state, "Anomaly throttled: \(rule)/\(agent)")`

## Files
| File | Responsibility |
|---|---|
| `AnomalyDetector.swift` (new) | Rule registry + Combine subscriptions + throttle map. ObservableObject so SwiftUI can show a "X anomalies captured today" badge later. |
| `WidgetActionBus.swift` (new) | `PassthroughSubject<WidgetAction, Never>` published by widget click handlers; consumed by Category B rules. |
| `BugReporter.swift` | Extended with `kind: CaptureKind` param. |
| `Agent_PulseApp.swift` | Owns `@StateObject AnomalyDetector`. Wires bus + logMonitor into it on init. |
| `FloatingWindowManager.swift` / approval button handlers | Publish `WidgetAction.approvalOption(…)` to the bus on click. |
| `ClaudeLogMonitor.swift` | Publish `WidgetAction.openIdleAgent(…)` from the widget's idle-agent click path. |

## Initial rule set (shipped 2026-05-24)

| Rule | Cat | Predicate |
|---|---|---|
| `unusual_approval_shape` | A | `primaryApproval.options.count != 3` or labels outside canonical set |
| `idle_click_skipped_resume` | B | On `.openIdleAgent`: within 5s, the launched terminal command must contain `claude --resume` |
| `widget_click_not_reflected_in_terminal` | B | On `.approvalOption`: within 8s, agent must emit new JSONL OR exit `needsApproval` |
| `completed_misclassified_as_idle` | A | Terminal process ended but agent status still `.idle` after `.completed` was supposed to fire (regression net for [[decisions/013-completed-state]]) |

## Related decisions
- [[decisions/012-bug-capture-snapshots]] — manual capture path this composes with.
- [[decisions/013-completed-state]] — new `.completed` agent state.
- [[decisions/014-anomaly-detection-architecture]] — design rationale for rule registry + throttle.
