---
module: conventions
updated: 2026-05-22
files: [src/**/*.ts]
---

## Purpose
Coding standards and patterns for this project. These rules apply to all source files and are non-negotiable.

## Patterns
- **Adapter Pattern for Multi-Agent Interactions**: Decouple the primary aggregator (`AgentStateAggregator`) from provider-specific logic (Claude, Antigravity, OpenCode). `AgentMonitorProtocol` defines interaction adapters (`approveAgent`, `cancelApproval`, `sendApprovalOption`, `ensureOwnedBridge`) implemented by each sub-monitor, allowing new providers to be integrated seamlessly without interfering with existing ones.
- **Buffer Observation Beats Inference** ([[decisions/019-unified-terminal-state-engine]]): When a `TerminalLauncher` exists for an agent, its `TerminalActivityProbe.observedState` is the canonical truth for `working / waiting / done`. Data-derived status (from JSONL, SQLite, transcripts) is a fallback used only when no probe is available. **No provider monitor may write `Agent.status`**.
- **Single-Purpose Detectors**: Each prompt or completion pattern lives in its own `TerminalSignalDetector` implementation under `Terminal/Detectors/`, named after what it matches. No regex is shared across providers. Adding a new provider means adding a new detector, never mutating an existing one.

## Decisions
- **Terminal Resolver Delegate**: Sub-monitors resolve their active `TerminalLauncher` through a weak `TerminalResolver` delegate back to the aggregator (`AgentStateAggregator`), maintaining a single source of truth for terminal coordination.
- **Three Canonical Statuses**: `AgentStatus` is `.working / .waiting(WaitingKind) / .done(DoneKind)`. Legacy `.active / .idle / .needsApproval / .completed` cases are migrated:
  - `.active → .working`
  - `.idle → .waiting(.unknown)`
  - `.needsApproval → .waiting(.toolApproval)`
  - `.completed → .done(.processExited)`

## Files
```
src/  — describe your source layout here
```

## Observability
### 1. Anomaly False Positive Check & Process Survival
- **Logging**:
  - `PulseLogger.info("Agent transition \(agentId): \(previous) -> .completed (process exited)", category: .state)`: Logs when an owned agent transitions to completed because its launcher process exits.
- **Metrics**:
  - `agentCompletedExited`: Counter incremented when an agent's terminal launcher process ends, prompting state transition to `.completed`.
  - `anomalyFalsePositivesPrevented`: Counter incremented in AnomalyDetector to track when `CompletedMisclassifiedAsIdleRule` prevents false positives due to a running process.

### 2. PTY Approvals for Multi-Agent
- **Logging**:
  - `PulseLogger.info("PTY approval sent: 'y\n' for \(provider) (\(agentId))", category: .state)`: Logs when a y/n approval is written directly to the PTY.
  - `PulseLogger.info("PTY approval cancelled: sent 'n\n' for \(provider) (\(agentId))", category: .state)`: Logs when a y/n approval is cancelled/dismissed.
- **Metrics**:
  - `approvalsSent`: Counter incremented when "y" is written to PTY.
  - `approvalsCancelled`: Counter incremented when "n" is written to PTY.

### 3. General Sounds & Notifications
- **Directives**: Directives that affect user feedback generally—such as playing the success sound on turn completion or triggering a native system notification for a pending approval—must be centralized in the main aggregator loop (`AgentStateAggregator`). They must never be duplicated by individual provider monitors, keeping providers focused entirely on discovery and enrichment.
- **Logging**:
  - `PulseLogger.info("Agent transition \(agent.id) (\(agent.projectName)): \(prev) -> \(agent.status)", category: .state)`: Logs general state transitions monitored at the aggregator level.
- **Metrics**:
  - `approvalNotificationsFired`: Counter incremented when an approval notification is posted.
  - `successSoundsPlayed`: Counter incremented when a success/completion sound is played.

### 4. Terminal Activity Probe & Aggregator (per [[decisions/019-unified-terminal-state-engine]])
- **Logger category**: `.terminalProbe` (new). Provider-agnostic; one logger for all probe + aggregator events.
- **Logging**:
  - `PulseLogger.info("Probe \(agentId): \(old) -> \(new) via \(detector)", category: .terminalProbe)`: every probe state transition.
  - `PulseLogger.debug("Probe detector match: \(detector) on \(agentId): \(rowSnippetTruncated)", category: .terminalProbe)`: every positive detector hit.
  - `PulseLogger.debug("Probe bell rerun for \(agentId)", category: .terminalProbe)`: every BEL fast-path run.
  - `PulseLogger.info("Aggregator merge \(agentId): probe=\(probe?) data=\(data?) -> \(final) [winner=\(precedenceLayer)]", category: .terminalProbe)`: every merge.
  - `PulseLogger.warn("Aggregator fallback for \(agentId) (\(provider)) — no probe available", category: .terminalProbe)`: each fallback.
- **Metrics**:
  - Counters: `terminal_probe_transitions_total{provider,fromState,toState}`, `terminal_probe_detector_matches_total{detector,kind}`, `terminal_probe_detector_no_match_total{detector}`, `terminal_aggregator_merge_total{precedenceWinner}`, `terminal_aggregator_fallback_total{provider}`.
  - Timers: `terminal_probe_detect_ms{detector}` (target <1 ms p99), `terminal_aggregator_merge_ms` (target <1 ms p99).
  - Gauges: `agents_in_state{state,provider}`, `agents_with_probe`, `agents_without_probe`.
- **Tracing**: span `probe.evaluation` start at first byte → end at next stable state, attributes `agentId`, `detector`, `provider`.
- **Anomaly rules** (added to AnomalyDetector):
  - **R5 (Cat A)**: `.working` for >120 s with zero PTY byte events → probe-wiring regression net.
  - **R6 (Cat A)**: `.waiting(.unknown)` for >10 min → missing detector for this provider; capture for triage.
  - **R7 (Cat B)**: On widget approval click in `.waiting(.toolApproval)`, within 5 s the probe must transition away. Otherwise PTY write failed to reach prompt.

