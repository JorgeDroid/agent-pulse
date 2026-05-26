import Combine
import Foundation

/// Automatic rule-based capture of suspicious behaviors. Each rule the user has
/// flagged in conversation lives here as a Swift struct.
/// See .knowledge/modules/anomaly-detection.md and decisions/014.
@MainActor
final class AnomalyDetector: ObservableObject {
    @Published private(set) var firesByRule: [String: Int] = [:]

    private var throttle: [String: Date] = [:]
    private let throttleSeconds: TimeInterval = 60
    private var cancellables = Set<AnyCancellable>()
    private weak var logMonitor: ClaudeLogMonitor?
    private weak var floatingManager: FloatingWindowManager?
    private weak var simulator: SimulatorManager?

    private var snapshotRules: [SnapshotRule] = []
    private let actionRules: [ActionRule] = [
        IdleClickSkippedResumeRule(),
        WidgetClickNotReflectedRule()
    ]

    func start(
        logMonitor: ClaudeLogMonitor,
        floatingManager: FloatingWindowManager,
        simulator: SimulatorManager,
        bus: WidgetActionBus = .shared
    ) {
        self.logMonitor = logMonitor
        self.floatingManager = floatingManager
        self.simulator = simulator

        self.snapshotRules = [
            UnusualApprovalShapeRule(),
            CompletedMisclassifiedAsIdleRule(),
            WorkingWithZeroBytesRule(logMonitor: logMonitor),
            MissingDetectorRule()
        ]

        logMonitor.$agents
            .receive(on: DispatchQueue.main)
            .sink { [weak self] agents in self?.evaluateSnapshots(agents) }
            .store(in: &cancellables)

        for rule in actionRules {
            rule.bind(bus: bus, logMonitor: logMonitor) { [weak self] hit in
                Task { @MainActor in self?.fire(hit) }
            }
            .store(in: &cancellables)
        }

        PulseLogger.info("AnomalyDetector started — \(snapshotRules.count) snapshot rules, \(actionRules.count) action rules", category: .ui)
    }

    private func evaluateSnapshots(_ agents: [Agent]) {
        for rule in snapshotRules {
            PulseMetrics.increment("anomaly_rule_evaluations_total_\(rule.name)")
            if let hit = rule.evaluate(agents: agents) {
                fire(hit)
            }
        }
    }

    private func fire(_ hit: AnomalyHit) {
        let key = "\(hit.ruleName):\(hit.focalAgent.id)"
        if let last = throttle[key], Date().timeIntervalSince(last) < throttleSeconds {
            PulseMetrics.increment("anomaly_rule_throttled_total_\(hit.ruleName)")
            PulseLogger.debug("Anomaly throttled: \(hit.ruleName)/\(hit.focalAgent.id)", category: .state)
            return
        }
        throttle[key] = Date()
        PulseMetrics.increment("anomaly_rule_fires_total_\(hit.ruleName)")
        firesByRule[hit.ruleName, default: 0] += 1

        guard let lm = logMonitor, let fm = floatingManager, let sim = simulator else {
            PulseLogger.warning("AnomalyDetector fired but env refs are nil", category: .ui)
            return
        }
        let result = BugReporter.capture(
            focal: hit.focalAgent,
            logMonitor: lm,
            floatingManager: fm,
            simulator: sim,
            kind: .auto(hit: hit)
        )
        PulseLogger.info("Anomaly fired: \(hit.ruleName) for \(hit.focalAgent.id) → \(result.folderURL?.lastPathComponent ?? "<no folder>")", category: .ui)
    }
}

// MARK: - Rule protocols + AnomalyHit

struct AnomalyHit {
    let ruleName: String
    let mismatchType: String   // pre-fills `mismatch_type` in report.md
    let hypothesis: String     // pre-fills the "Hypothesis" section in report.md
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
    func bind(
        bus: WidgetActionBus,
        logMonitor: ClaudeLogMonitor,
        fire: @escaping (AnomalyHit) -> Void
    ) -> AnyCancellable
}

// MARK: - Snapshot rules

/// Approval prompt has option shape outside the canonical 3-option pattern, or
/// labels that don't match the canonical set. Flags new approval UIs we haven't
/// seen before so the widget can be updated to handle them.
struct UnusualApprovalShapeRule: SnapshotRule {
    let name = "unusual_approval_shape"
    let mismatchType = "OPTIONS_DRIFT"
    let hypothesis = "Approval has option shape outside the canonical 3-option pattern (count != 3 or labels outside {yes, no, always, deny, approve, dismiss, reject, yes_always}). Widget may not be rendering the right buttons. Check options array in agent-state.json against `terminal-tail.txt`."

    private let canonicalLabels: Set<String> = [
        "yes", "no", "always", "yes_always", "yes always",
        "deny", "reject", "approve", "dismiss",
        "1. yes", "2. no", "3. always",
        "1) yes", "2) no", "3) always"
    ]

    func evaluate(agents: [Agent]) -> AnomalyHit? {
        for agent in agents {
            guard let approval = agent.primaryApproval, let opts = approval.options, !opts.isEmpty else { continue }
            let shapeWeird = opts.count != 3
            let labels = Set(opts.map {
                $0.label.lowercased()
                    .trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "0123456789).:"))
                    .trimmingCharacters(in: .whitespaces)
            })
            let unfamiliar = !labels.subtracting(canonicalLabels).isEmpty
            if shapeWeird || unfamiliar {
                return AnomalyHit(
                    ruleName: name, mismatchType: mismatchType, hypothesis: hypothesis,
                    focalAgent: agent
                )
            }
        }
        return nil
    }
}

/// Owned agent went idle with tools just cleared — suspect that the terminal
/// process actually ended and we missed the `.completed` transition. Regression
/// net for decisions/013.
struct CompletedMisclassifiedAsIdleRule: SnapshotRule {
    let name = "completed_misclassified_as_idle"
    let mismatchType = "STATE_DRIFT"
    let hypothesis = "Agent is .idle but its terminal process may have ended recently. Should have transitioned to .completed. Inspect launcher.isRunning at moment of capture."

    func evaluate(agents: [Agent]) -> AnomalyHit? {
        for agent in agents where agent.status == .idle && agent.controlMode == .owned {
            let secondsSinceUpdate = -agent.lastUpdate.timeIntervalSinceNow
            if agent.activeToolIds.isEmpty && secondsSinceUpdate < 30 {
                if agent.isTerminalRunning {
                    PulseMetrics.increment("anomalyFalsePositivesPrevented")
                    continue
                }
                return AnomalyHit(
                    ruleName: name, mismatchType: mismatchType, hypothesis: hypothesis,
                    focalAgent: agent
                )
            }
        }
        return nil
    }
}

// MARK: - Action rules (Category B)

/// User clicked an idle agent in the widget; the click path did NOT route through
/// the `claude --resume <sessionId>` branch. After the fix in this same commit
/// this should fire rarely — only when we genuinely couldn't resolve a sessionId.
struct IdleClickSkippedResumeRule: ActionRule {
    let name = "idle_click_skipped_resume"
    let mismatchType = "RESUME_SKIPPED"
    let hypothesis = "User clicked an idle agent; expected terminal to launch with `claude --resume <sessionId>`. The WidgetActionBus event reported `expectedResume: false`. Likely cause: no JSONL session id could be resolved for this agent, or the click handler routed through a path that doesn't construct a resume command."

    func bind(
        bus: WidgetActionBus,
        logMonitor: ClaudeLogMonitor,
        fire: @escaping (AnomalyHit) -> Void
    ) -> AnyCancellable {
        bus.publisher
            .compactMap { action -> (agentId: String, expected: Bool, reason: String)? in
                if case let .openIdleAgent(id, expected, reason) = action {
                    return (id, expected, reason)
                }
                return nil
            }
            .sink { event in
                guard !event.expected,
                      let agent = logMonitor.agents.first(where: { $0.id == event.agentId }) else { return }
                fire(AnomalyHit(
                    ruleName: self.name,
                    mismatchType: self.mismatchType,
                    hypothesis: self.hypothesis + " Reason recorded by click handler: \(event.reason).",
                    focalAgent: agent
                ))
            }
    }
}

/// User clicked an approval option; expected JSONL progress or status change
/// within 8s. None observed → the click did not actually reach Claude Code.
struct WidgetClickNotReflectedRule: ActionRule {
    let name = "widget_click_not_reflected_in_terminal"
    let mismatchType = "NO_OPTION_SENT"
    let hypothesis = "User clicked a widget option; expected PTY progress or status change within 5s; none observed. PTY write may have failed, gone to wrong launcher, or Claude Code may have crashed."
    private let watchdogSeconds: TimeInterval = 5

    func bind(
        bus: WidgetActionBus,
        logMonitor: ClaudeLogMonitor,
        fire: @escaping (AnomalyHit) -> Void
    ) -> AnyCancellable {
        bus.publisher
            .compactMap { action -> (agentId: String, label: String)? in
                if case let .approvalOption(id, label, _) = action {
                    return (id, label)
                }
                return nil
            }
            .sink { event in
                guard let before = logMonitor.agents.first(where: { $0.id == event.agentId }) else { return }
                let beforeUpdate = before.lastUpdate
                let beforeStatus = before.status
                let watchdog = self.watchdogSeconds
                DispatchQueue.main.asyncAfter(deadline: .now() + watchdog) {
                    guard let after = logMonitor.agents.first(where: { $0.id == event.agentId }) else { return }
                    let progressed = after.lastUpdate > beforeUpdate || after.status != beforeStatus
                    if !progressed {
                        fire(AnomalyHit(
                            ruleName: self.name,
                            mismatchType: self.mismatchType,
                            hypothesis: self.hypothesis + " Clicked label: '\(event.label)'.",
                            focalAgent: after
                        ))
                    }
                }
            }
    }
}

/// R5: Active (.working) for >120s with zero PTY byte events
struct WorkingWithZeroBytesRule: SnapshotRule {
    let name = "working_with_zero_bytes"
    let mismatchType = "PROBE_WIRING_REGRESSION"
    let hypothesis = "Agent status is active (.working) for >120s with zero PTY bytes. The probe may have failed to transition out of working, indicating a wiring regression."
    private weak var logMonitor: ClaudeLogMonitor?

    init(logMonitor: ClaudeLogMonitor?) {
        self.logMonitor = logMonitor
    }

    func evaluate(agents: [Agent]) -> AnomalyHit? {
        guard let lm = logMonitor else { return nil }
        for agent in agents where agent.status == .active && agent.controlMode == .owned {
            if let launcher = lm.resolveLauncher(for: agent.id) {
                let secondsSinceOutput = -launcher.lastOutputAt.timeIntervalSinceNow
                if secondsSinceOutput > 120 {
                    return AnomalyHit(
                        ruleName: name,
                        mismatchType: mismatchType,
                        hypothesis: hypothesis + " Seconds since last output: \(Int(secondsSinceOutput))s.",
                        focalAgent: agent
                    )
                }
            }
        }
        return nil
    }
}

/// R6: Idle (.waiting.unknown) for >10 minutes in an owned session
struct MissingDetectorRule: SnapshotRule {
    let name = "missing_detector"
    let mismatchType = "MISSING_DETECTOR"
    let hypothesis = "Agent has been idle in an owned session for >10 minutes. A prompt detector may be missing or failed to fire for this provider."

    func evaluate(agents: [Agent]) -> AnomalyHit? {
        for agent in agents where agent.status == .idle && agent.controlMode == .owned {
            let idleTime = -agent.lastUpdate.timeIntervalSinceNow
            if idleTime > 600 {
                return AnomalyHit(
                    ruleName: name,
                    mismatchType: mismatchType,
                    hypothesis: hypothesis,
                    focalAgent: agent
                )
            }
        }
        return nil
    }
}
