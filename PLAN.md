# PLAN.md — Anomaly Detection + `.completed` Agent State

**Status:** Active
**Date:** 2026-05-24
**Owner:** assistant + user
**Knowledge:** [[modules/anomaly-detection]] · [[decisions/013-completed-state]] · [[decisions/014-anomaly-detection-architecture]]
**Closes user request:** "captura automática de comportamientos que yo te voy describiendo" — 4 patterns enumerated below.
**Composes with:** previously-shipped [[modules/bug-capture]] / [[decisions/012-bug-capture-snapshots]] (commit `f9d8a6f`).

> Other plans (`PLAN_v1.1.md`, Pulse Bar / 3-column dashboard work) remain valid. This plan is **additive** and may bundle with their commit if convenient.

---

## Goal
Automatically capture each occurrence of behaviors the user has flagged as broken, without requiring them to press ⌘⇧B. Each described behavior becomes a permanent Swift rule in `AnomalyDetector`.

## Non-goals
- Runtime-editable rules / JSON DSL (rejected in [[decisions/014-anomaly-detection-architecture]]).
- Notifying the user when an anomaly fires (silent capture is fine for v1; they can browse the folder).
- A UI surface for browsing captured anomalies (deferred — Finder works for v1).

## Success criteria
- [ ] 4 rules registered + firing per spec:
  1. `unusual_approval_shape` (cat A)
  2. `idle_click_skipped_resume` (cat B)
  3. `widget_click_not_reflected_in_terminal` (cat B)
  4. `completed_misclassified_as_idle` (cat A — regression net for [[decisions/013-completed-state]])
- [ ] `AgentStatus.completed` exists; blue color token; transitioned to from `.active` when terminal process ends.
- [ ] Every `switch` on `AgentStatus` handles `.completed` (Swift exhaustiveness will enforce this).
- [ ] Bug captured by an auto rule lands in `~/Library/Application Support/AgentPulse/bugs/auto/<rule>/<id>/` with `mismatch_type` pre-filled.
- [ ] Manual ⌘⇧B captures still work and now land in `…/bugs/manual/<id>/`.
- [ ] **Bug fix:** clicking an idle agent in the widget opens its terminal with `claude --resume` (matches Recent Sessions behavior).
- [ ] Throttle: same rule + agent fires at most once per 60s.
- [ ] Build is green; manually verified by reproducing 1-2 of the patterns.

---

## Architecture

```
ClaudeLogMonitor.$agents ──► AnomalyDetector (subscribes)
                              │
WidgetActionBus.events ───────┤  ←─ Widget click handlers publish here
                              ▼
                       for each rule:
                         evaluate predicate
                         check throttle (rule, agent)
                         if passes → BugReporter.capture(focal:, kind: .auto(ruleName:))
                              │
                              ▼
                       ~/Library/.../bugs/auto/<rule>/<id>/
                       (Finder NOT auto-opened for auto-captures —
                        only for manual ⌘⇧B captures.)
```

### File layout

```
Agent Monitor/Agent Pulse/
   WidgetActionBus.swift              (NEW — ~40 LOC, Combine subject + WidgetAction enum)
   AnomalyDetector.swift              (NEW — ~250 LOC, rule registry + Combine subs + throttle)
   BugReporter.swift                  (modified — add CaptureKind, route to auto/ vs manual/)
   AgentState.swift                   (modified — add .completed case)
   ClaudeLogMonitor.swift             (modified — terminal-end → .completed, publish openIdleAgent)
   FloatingWindowManager.swift        (modified — publish approvalOption on click)
   Agent_PulseApp.swift               (modified — own AnomalyDetector + WidgetActionBus, env-inject)
   Theme/PulseTheme.swift             (modified — add PulseColor.completed token)
   StatusDotView.swift                (modified — handle .completed case)
   [any other exhaustive switches]    (modified — handle .completed)
```

---

## Detailed designs

### WidgetActionBus

```swift
enum WidgetAction {
    case openIdleAgent(agentId: String, expectedResume: Bool)
    case approvalOption(agentId: String, label: String, payload: String)
}

final class WidgetActionBus: ObservableObject {
    let publisher = PassthroughSubject<WidgetAction, Never>()
    func publish(_ action: WidgetAction) { publisher.send(action) }
}
```

### AnomalyDetector

```swift
struct AnomalyHit {
    let ruleName: String
    let mismatchType: String  // e.g. "OPTIONS_DRIFT"
    let hypothesis: String    // pre-filled in report.md
    let focalAgent: Agent
}

protocol Rule {
    var name: String { get }
    var mismatchType: String { get }
    var hypothesis: String { get }
}

protocol SnapshotRule: Rule {
    func evaluate(agents: [Agent]) -> AnomalyHit?
}

protocol ActionRule: Rule {
    func bind(bus: WidgetActionBus, logMonitor: ClaudeLogMonitor, fire: @escaping (AnomalyHit) -> Void) -> AnyCancellable
}

@MainActor
final class AnomalyDetector: ObservableObject {
    @Published private(set) var firesByRule: [String: Int] = [:]
    private var throttle: [String: Date] = [:]   // key: "<rule>:<agent>"
    private let throttleSeconds: TimeInterval = 60
    private var cancellables = Set<AnyCancellable>()
    private weak var logMonitor: ClaudeLogMonitor?
    private weak var floatingManager: FloatingWindowManager?
    private weak var simulator: SimulatorManager?

    let snapshotRules: [SnapshotRule] = [UnusualApprovalShapeRule(),
                                          CompletedMisclassifiedAsIdleRule()]
    let actionRules: [ActionRule]     = [IdleClickSkippedResumeRule(),
                                          WidgetClickNotReflectedRule()]

    func start(logMonitor: ClaudeLogMonitor, bus: WidgetActionBus,
               floatingManager: FloatingWindowManager, simulator: SimulatorManager) {
        self.logMonitor = logMonitor; self.floatingManager = floatingManager; self.simulator = simulator

        logMonitor.$agents
            .sink { [weak self] agents in self?.evaluateSnapshots(agents) }
            .store(in: &cancellables)

        for rule in actionRules {
            rule.bind(bus: bus, logMonitor: logMonitor) { [weak self] hit in self?.fire(hit) }
                .store(in: &cancellables)
        }
    }

    private func evaluateSnapshots(_ agents: [Agent]) {
        for rule in snapshotRules {
            PulseMetrics.increment("anomaly_rule_evaluations_total_\(rule.name)")
            if let hit = rule.evaluate(agents: agents) { fire(hit) }
        }
    }

    private func fire(_ hit: AnomalyHit) {
        let key = "\(hit.ruleName):\(hit.focalAgent.id)"
        if let last = throttle[key], Date().timeIntervalSince(last) < throttleSeconds {
            PulseMetrics.increment("anomaly_rule_throttled_total_\(hit.ruleName)")
            return
        }
        throttle[key] = Date()
        PulseMetrics.increment("anomaly_rule_fires_total_\(hit.ruleName)")
        firesByRule[hit.ruleName, default: 0] += 1
        guard let lm = logMonitor, let fm = floatingManager, let sim = simulator else { return }
        let result = BugReporter.capture(focal: hit.focalAgent, logMonitor: lm,
                                         floatingManager: fm, simulator: sim,
                                         kind: .auto(rule: hit))
        PulseLogger.info("Anomaly fired: \(hit.ruleName) for \(hit.focalAgent.id) → \(result.folderURL?.lastPathComponent ?? "<no folder>")", category: .ui)
    }
}
```

### Rules

```swift
struct UnusualApprovalShapeRule: SnapshotRule {
    let name = "unusual_approval_shape"
    let mismatchType = "OPTIONS_DRIFT"
    let hypothesis = "Approval has option shape outside the canonical 3-option pattern…"

    private let canonicalLabels: Set<String> = ["yes", "no", "always", "yes_always", "deny", "reject", "approve", "dismiss"]

    func evaluate(agents: [Agent]) -> AnomalyHit? {
        for agent in agents {
            guard let approval = agent.primaryApproval, let opts = approval.options else { continue }
            let shapeWeird = opts.count != 3
            let labels = Set(opts.map { $0.label.lowercased().trimmingCharacters(in: .whitespaces) })
            let unfamiliar = labels.subtracting(canonicalLabels).count > 0
            if shapeWeird || unfamiliar {
                return AnomalyHit(ruleName: name, mismatchType: mismatchType, hypothesis: hypothesis, focalAgent: agent)
            }
        }
        return nil
    }
}

struct CompletedMisclassifiedAsIdleRule: SnapshotRule {
    let name = "completed_misclassified_as_idle"
    let mismatchType = "STATE_DRIFT"
    let hypothesis = "Agent is .idle but its terminal process recently ended; should have transitioned to .completed."

    func evaluate(agents: [Agent]) -> AnomalyHit? {
        // For v1: only flag if status == .idle AND the agent had pending tools cleared within last 30s.
        // Caller's responsibility is to actually transition to .completed in the right place;
        // this rule is the regression net.
        for agent in agents where agent.status == .idle {
            if agent.activeToolIds.isEmpty && agent.lastUpdate.timeIntervalSinceNow > -30 && agent.controlMode == .owned {
                // Heuristic: owned terminal recently went idle right after tools cleared → suspicious.
                return AnomalyHit(ruleName: name, mismatchType: mismatchType, hypothesis: hypothesis, focalAgent: agent)
            }
        }
        return nil
    }
}

struct IdleClickSkippedResumeRule: ActionRule {
    let name = "idle_click_skipped_resume"
    let mismatchType = "RESUME_SKIPPED"
    let hypothesis = "User clicked an idle agent in the widget; expected terminal to launch with `claude --resume`."

    func bind(bus: WidgetActionBus, logMonitor: ClaudeLogMonitor, fire: @escaping (AnomalyHit) -> Void) -> AnyCancellable {
        return bus.publisher
            .compactMap { action -> (agentId: String, expectedResume: Bool)? in
                if case let .openIdleAgent(id, expected) = action { return (id, expected) } else { return nil }
            }
            .sink { event in
                // The publisher itself encodes whether the click handler used the --resume path.
                // If expectedResume is false → the click handler did NOT take the resume branch → fire.
                if !event.expectedResume,
                   let agent = logMonitor.agents.first(where: { $0.id == event.agentId }) {
                    fire(AnomalyHit(ruleName: self.name, mismatchType: self.mismatchType, hypothesis: self.hypothesis, focalAgent: agent))
                }
            }
    }
}

struct WidgetClickNotReflectedRule: ActionRule {
    let name = "widget_click_not_reflected_in_terminal"
    let mismatchType = "NO_OPTION_SENT"
    let hypothesis = "User clicked a widget option; expected JSONL activity or status change within 8s; none observed."
    private let watchdogSeconds: TimeInterval = 8

    func bind(bus: WidgetActionBus, logMonitor: ClaudeLogMonitor, fire: @escaping (AnomalyHit) -> Void) -> AnyCancellable {
        return bus.publisher
            .compactMap { action -> (agentId: String, label: String)? in
                if case let .approvalOption(id, label, _) = action { return (id, label) } else { return nil }
            }
            .sink { event in
                guard let before = logMonitor.agents.first(where: { $0.id == event.agentId }) else { return }
                let beforeUpdate = before.lastUpdate
                let beforeStatus = before.status
                DispatchQueue.main.asyncAfter(deadline: .now() + self.watchdogSeconds) {
                    guard let after = logMonitor.agents.first(where: { $0.id == event.agentId }) else { return }
                    let progressed = after.lastUpdate > beforeUpdate || after.status != beforeStatus
                    if !progressed {
                        fire(AnomalyHit(ruleName: self.name, mismatchType: self.mismatchType, hypothesis: self.hypothesis, focalAgent: after))
                    }
                }
            }
    }
}
```

### BugReporter extension

Add:
```swift
enum CaptureKind {
    case manual
    case auto(rule: AnomalyHit)
}
```

`capture(...)` gains `kind: CaptureKind = .manual` parameter. Behavior changes:
- Folder path:
  - `.manual` → `…/bugs/manual/<id>/`
  - `.auto(rule)` → `…/bugs/auto/<rule.ruleName>/<id>/`
- `report.md` pre-fills:
  - `mismatch_type` from `rule.mismatchType`
  - `Captured by` becomes `AnomalyDetector / <ruleName>`
  - `Hypothesis` section starts with `rule.hypothesis`
- Finder auto-open: **only** for `.manual`. Auto-captures stay silent; user browses on demand.

### `.completed` state

`AgentStatus`:
```swift
case completed = "Completed"
```

`PulseColor.completed` (new token):
```swift
static let completed = Color.oklch(0.78, 0.14, 240) // blue peer of streaming/approval
```

Transition wiring in `ClaudeLogMonitor`: when a `TerminalLauncher` reports its process ended (via existing callback or new one we add), transition that agent to `.completed`. The `[Agent]` is already published, so UI updates automatically.

All exhaustive switches on `AgentStatus` get a `.completed` branch — Swift's exhaustiveness check will surface every one at build time.

### Bug fix: idle click → --resume

The current click handler probably uses a code path that doesn't go through `openTerminal(for: agent, in:)` (which already resolves cwd via JSONL and runs `claude --resume`). Find the widget's idle-agent click and route it through the correct method. While there, publish `WidgetAction.openIdleAgent(agentId, expectedResume: true)` on the bus so the rule has data.

---

## Observability (Gate 3)

| Hook | Type | Where |
|---|---|---|
| `anomaly_rule_evaluations_total_<rule>` | counter | every snapshot rule evaluation |
| `anomaly_rule_fires_total_<rule>` | counter | every rule fire (post-throttle) |
| `anomaly_rule_throttled_total_<rule>` | counter | every suppressed fire |
| `"Anomaly fired: <rule> for <agent> → <folder>"` | info `.ui` | `AnomalyDetector.fire` |
| `"Anomaly throttled: <rule>/<agent>"` | debug `.state` | `AnomalyDetector.fire` |
| `"Agent transition <id>: <old> → .completed"` | info `.state` | `ClaudeLogMonitor` process-end handler |

---

## Step-by-step execution

1. ✅ **Done** — Knowledge + this PLAN.
2. **AgentState.swift** — add `.completed` case.
3. **PulseTheme.swift** — add `PulseColor.completed`.
4. **StatusDotView + other switches** — handle `.completed` (Swift will tell me where).
5. **ClaudeLogMonitor** — process-end callback → transition to `.completed`; publish `openIdleAgent` on widget idle click.
6. **WidgetActionBus.swift** — new file, ~40 LOC.
7. **AnomalyDetector.swift** — new file with 4 rules.
8. **BugReporter.swift** — extend with `CaptureKind`; route folders.
9. **FloatingWindowManager.swift** — publish `approvalOption` on click; route idle-click through correct resume path.
10. **Agent_PulseApp.swift** — own + start `AnomalyDetector` and `WidgetActionBus`.
11. **Build** — xcodebuild; fix any exhaustive-switch misses or signature drift.
12. **Manual verify** — easy ones: trigger an unusual approval shape via simulator OR click an idle agent and check `…/bugs/auto/idle_click_skipped_resume/`.
13. **Commit** — single commit: `"Anomaly: auto-capture 4 rules + .completed state + idle-click resume fix"`.

---

## Risks & mitigations

| Risk | Mitigation |
|---|---|
| Adding `.completed` breaks N callsites with non-exhaustive switches | Swift's `switch` exhaustiveness catches all at build time. |
| AnomalyDetector creates feedback loop (capture triggers UI update → re-evaluate) | `BugReporter.capture` does not mutate `agents`; no loop. |
| Disk fills with auto-captures | 60s throttle per `(rule, agent)`. If still problematic, add weekly trim sweep later. |
| Watchdog leaks if AnomalyDetector deinits mid-window | `DispatchWorkItem.cancel()` in deinit; minor — acceptable for v1. |
| `idle_click_skipped_resume` rule fires before the fix lands → noisy on first run | Acceptable; that's the point. It will go quiet once the fix is in. |
| Heuristic in `completed_misclassified_as_idle` is fuzzy | Fine — it's a regression net, false positives are cheap (a folder), false negatives the real concern. |

---

## Out of scope (future)
- Notification ("Captured anomaly: …") with a "View" action.
- UI badge in the menu bar: "3 anomalies today".
- Per-rule throttle override.
- User-editable rule files (JSON DSL).
- Auto-purge of `bugs/auto/` older than N days.
