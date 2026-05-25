---
decision: 014-anomaly-detection-architecture
status: ✅ Implemented
date: 2026-05-24
supersedes: none
related: 012-bug-capture-snapshots, 013-completed-state
---

# 014. Anomaly detection — rule registry + throttle, Swift-native (no DSL)

## Decision
Implement automatic anomaly capture as a closed set of Swift rules registered with an `AnomalyDetector` ObservableObject. Each rule is one of:

- **Category A (snapshot):** `(_ agents: [Agent]) -> AnomalyHit?`, evaluated on every `ClaudeLogMonitor.$agents` publish.
- **Category B (action→effect):** subscribe to `WidgetActionBus` events, arm a watchdog, check downstream state at watchdog expiry.

On match, `AnomalyDetector` calls `BugReporter.capture(focal: agent, kind: .auto(ruleName: ...))`. Throttle is per-`(ruleName, agentId)`, 60s, NSLock-protected.

## Rationale
- **Rules in Swift, not in a DSL.** The user describes behaviors in plain language; I translate each into a Rule struct. The expressiveness ceiling is the language itself, not a custom mini-grammar. Adding a rule is a 10-line PR.
- **Combine for plumbing.** `ClaudeLogMonitor` already publishes via `@Published`; subscribing is one `.sink`. `WidgetActionBus` is a `PassthroughSubject<WidgetAction, Never>` — minimal.
- **Throttle prevents catastrophic spam.** Without it, a single steady-state mismatch could write thousands of folders per second.
- **Compose with [[decisions/012-bug-capture-snapshots]].** Auto-captures use the same `BugReporter.capture(...)` path; just a different output subfolder and a pre-filled `mismatch_type`. Manual ⌘⇧B captures continue to work unchanged.

## Alternatives considered
- **JSON/YAML rule DSL.** Rejected: more code (parser + validator + safe predicate evaluation) for less expressiveness. The user is not editing rule files; we are.
- **NSPredicate-based rules.** Rejected: only handles Category A, can't express timing.
- **A separate "rules service" daemon.** Rejected: massive overkill for a local single-process app.
- **Just log to Console.app, no capture.** Rejected: same problem as before — logs scroll past, the user can't pin the state at the moment of failure.

## Trade-offs
- Adding a rule requires a rebuild. Acceptable: the user wants the behavior baked into the binary, not tweaked at runtime.
- Category B rules carry timer state — small leak risk if not cleaned up. Each watchdog is a `DispatchWorkItem` cancelled on observation or invalidated on detector deinit.
- The 60s throttle is hardcoded for v1. Per-rule throttle override is easy to add later if some rule wants longer/shorter.

## Observability
Per-rule counters (`evaluations_total`, `fires_total`, `throttled_total`) via `PulseMetrics`. Every fire logs the rule name, agent id, and resulting folder URL under `.ui` info.
