# PLAN — Provider-Agnostic Terminal State Engine

> Re-engineer terminal status tracking so **all** providers (Claude Code, Antigravity CLI, OpenCode) share one buffer-driven state machine and produce three canonical statuses: **working / waiting / done**.
>
> Driving ADR: [.knowledge/decisions/019-unified-terminal-state-engine.md](.knowledge/decisions/019-unified-terminal-state-engine.md).
> Supersedes: [008-buffer-driven-status](.knowledge/decisions/008-buffer-driven-status.md).

---

## 1. Problem Statement

Decision 008 introduced a buffer-driven live state machine that worked when Claude Code was the only provider. Decision 016 added `AgentMonitorProtocol` with `AntigravityMonitor` and `OpenCodeMonitor`. The buffer machine did not generalize:

1. The detection regex in `TerminalLauncher.detectAskUserQuestion` is tailored to Claude's TUI footer.
2. `bindLiveState` lives inside `ClaudeLogMonitor` and only fires for Claude-owned agents.
3. Every provider now writes `Agent.status` from its own data source. The aggregator accepts the last write, so the **buffer signal — the only ground truth — loses races against data-derived writes** even for Claude.

User-visible result: terminal tracking has regressed across **all** providers, including Claude. Anomaly rule R4 (the regression net for 008) cannot catch this because the non-Claude providers route around the launcher entirely.

## 2. Goal & Three Canonical Statuses

| Status                  | Meaning                                                                                                       | Primary signal                                          |
| ----------------------- | ------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------- |
| `.working`              | Terminal is actively producing output                                                                         | PTY byte event within last 500 ms                       |
| `.waiting(WaitingKind)` | Terminal is quiet and the visible content looks like a prompt                                                 | Last N rows match a `TerminalSignalDetector`            |
| `.done(DoneKind)`       | Process exited, **or** PTY is quiet and the visible content matches a completion phrase / idle shell prompt  | `processTerminated` event, completion detector, or stale shell prompt |

`WaitingKind`: `.shell`, `.toolApproval`, `.freeText`, `.unknown`
`DoneKind`: `.processExited`, `.completionPhrase`, `.shellPromptIdle`

Legacy migration:

| Old case            | New case                       |
| ------------------- | ------------------------------ |
| `.active`           | `.working`                     |
| `.idle`             | `.waiting(.unknown)`           |
| `.needsApproval`    | `.waiting(.toolApproval)`      |
| `.completed`        | `.done(.processExited)`        |

## 3. Architecture

### 3.1 `TerminalActivityProbe` — new, in `Terminal/`

Owned by `TerminalLauncher` for the launcher's full lifetime. Replaces inline state-machine code currently in `TerminalLauncher` per ADR 008.

```swift
final class TerminalActivityProbe: ObservableObject {
    @Published private(set) var observedState: TerminalObservedState = .working
    init(detectors: [TerminalSignalDetector], snapshotRows: @escaping () -> [String])
    func notifyBytes()              // call from PulseProcessTerminalView.rangeChanged
    func notifyBell()               // call from handleBell
    func notifyProcessTerminated()  // call from processTerminated
    func shutdown()                 // cancel timers
}

enum TerminalObservedState: Equatable {
    case working
    case waiting(WaitingHint)
    case done(DoneHint)
}

struct WaitingHint: Equatable {
    var kind: WaitingKind
    var detectedBy: String
    var rawSnippet: String?
    var approvalOptions: [String]?    // present when kind == .toolApproval
}

struct DoneHint: Equatable {
    var kind: DoneKind
    var detectedBy: String
    var rawSnippet: String?
    var exitCode: Int32?
}
```

State-transition logic:

- **byte event** → `observedState = .working`; reset `quietTimer (500ms)`.
- **`quietTimer` fires** → run detectors against last 20 rows. First positive `detectWaiting` → `.waiting(hint)`. Else first positive `detectDone` → `.done(hint)`. Else hold previous and arm `staleTimer`.
- **`staleTimer (3s)` fires** → if still no bytes and `ShellPromptDetector` matches, transition to `.done(.shellPromptIdle)`. Otherwise stay in `.waiting(.unknown)`.
- **`tuiRescanTimer (1s, debounced)`** while in `.waiting(*)` → rerun detectors. TUIs redraw constantly and starve `quietTimer` (lesson from ADR 008).
- **`notifyBell()`** → immediate detector rerun. Bells coincide with prompt renders for Claude and many other TUIs.
- **`notifyProcessTerminated()`** → fire `.done(.processExited)` immediately; cancel all timers.

### 3.2 `TerminalSignalDetector` protocol — new

```swift
protocol TerminalSignalDetector {
    var name: String { get }
    func detectWaiting(rows: [String]) -> WaitingHint?
    func detectDone(rows: [String]) -> DoneHint?
}
```

Pure functions on visible rows. The probe runs them in order; first match wins. Detectors live in `Terminal/Detectors/`. **No regex is shared across providers.** New provider = new detector, never mutate an existing one.

#### Detector roster (v1)

| Detector                         | Matches                                                       | Status produced                          |
| -------------------------------- | ------------------------------------------------------------- | ---------------------------------------- |
| `ProcessGoneDetector`            | `processAliveFlag == false`                                   | `.done(.processExited)`                  |
| `ClaudeAskUserQuestionDetector`  | Claude AskUserQuestion footer with ≥2 numbered options        | `.waiting(.toolApproval)` (Claude)       |
| `AntigravityPromptDetector`      | `agy>` prompt, `Continue?` / `[y/N]` style                    | `.waiting(.toolApproval)` (Antigravity)  |
| `OpenCodePromptDetector`         | OpenCode TUI input glyph + approval list                      | `.waiting(.toolApproval)` (OpenCode)     |
| `ShellPromptDetector`            | trailing `$ ` / `% ` / `# ` after blank line                  | `.waiting(.shell)` (any)                 |
| `ClaudeTurnFooterDetector`       | Claude `✻ … tokens, … s` per-turn footer                      | `.done(.completionPhrase)` (Claude)      |
| `CompletionPhraseDetector`       | whitelist: "Session ended", "Goodbye", "exited with code"     | `.done(.completionPhrase)` (any)         |

Each detector ships with **at least 3 positive + 3 negative fixture rows** sourced from real `bugs/` snapshots, and a unit test.

### 3.3 `AgentStateAggregator` — new layer

Splits `ClaudeLogMonitor`'s dual responsibility (provider + aggregator) into two.

- **Provider monitors** (`ClaudeLogMonitor`, `AntigravityMonitor`, `OpenCodeMonitor`) become pure discovery + enrichment. They publish:
  - `agents: [Agent]` — sessions they discovered.
  - `dataDerivedStatus: [UUID: DataDerivedStatus]` — fallback status (`.activeTurn / .pendingApproval / .idle`).
  They no longer write `Agent.status`. **This is a protocol-level invariant.**
- **`AgentStateAggregator`** owns:
  - the union of agents across providers
  - `currentTerminalAgentId`, `terminalsByAgent`, `singleAttentionAgentId`
  - terminal-management methods today on `ClaudeLogMonitor` (`openTerminalForAgent`, `closeTerminal`, `launcher(for:)`, `sendApproval(optionIndex:)`, etc.)
  - subscriptions to every owned `TerminalLauncher.probe.observedState`
  - the merge rule that produces final `Agent.status`.

#### Merge rule

```
finalStatus(agent) =
  if probe[agent].observedState exists:
    map probe state directly       // probe wins, always
  else if dataDerived[agent] == .pendingApproval:
    .waiting(.toolApproval)
  else if dataDerived[agent] == .activeTurn:
    .working
  else if dataDerived[agent] == .idle:
    .waiting(.unknown)
  else:
    hold previous for 1s, then .waiting(.unknown)
```

The merge runs on every input publish. The 1 s hold on the fallback path damps flapping at the data-source boundary.

## 4. Files

### 4.1 New

| File                                                                                | Purpose                                                              |
| ----------------------------------------------------------------------------------- | -------------------------------------------------------------------- |
| `Agent Monitor/Agent Pulse/Terminal/TerminalActivityProbe.swift`                    | Buffer-driven state machine, timers, `observedState` publisher.       |
| `Agent Monitor/Agent Pulse/Terminal/TerminalSignalDetector.swift`                   | Protocol + shared types (`WaitingHint`, `DoneHint`, kinds).           |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/ClaudeAskUserQuestionDetector.swift`  | Migrated from current `detectAskUserQuestion`.                        |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/ClaudeTurnFooterDetector.swift`       | New.                                                                  |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/AntigravityPromptDetector.swift`      | New.                                                                  |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/OpenCodePromptDetector.swift`         | New.                                                                  |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/ShellPromptDetector.swift`            | New.                                                                  |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/ProcessGoneDetector.swift`            | New.                                                                  |
| `Agent Monitor/Agent Pulse/Terminal/Detectors/CompletionPhraseDetector.swift`       | New.                                                                  |
| `Agent Monitor/Agent Pulse/AgentStateAggregator.swift`                              | Merges probe + data-derived; owns terminal coordination.              |
| `Agent Monitor/Agent Pulse/Tests/TerminalActivityProbeTests.swift`                  | Unit tests with injected clock + fake rows.                           |
| `Agent Monitor/Agent Pulse/Tests/Detectors/*.swift` (7 files)                       | One test file per detector.                                           |
| `.knowledge/decisions/019-unified-terminal-state-engine.md`                         | ADR — already drafted in this plan cycle.                             |

### 4.2 Modified

| File                                                | Change                                                                                                                                          |
| --------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| `TerminalLauncher.swift`                            | Replace inline `quietTimer / tuiRescanTimer / detectAskUserQuestion` with a single `TerminalActivityProbe` instance. Wire byte/bell/termination events into it. Expose `probe.observedState` publisher. Drop the inline regex. |
| `AgentMonitorProtocol.swift`                        | Add `var dataDerivedStatus: [UUID: DataDerivedStatus] { get }` published property. **Remove** any obligation or path to write `Agent.status`.   |
| `ClaudeLogMonitor.swift`                            | Strip the buffer-driven path (`bindLiveState`, `liveState` sink). Keep only JSONL discovery + enrichment. Publish `dataDerivedStatus` instead. Hand `currentTerminalAgentId` and terminal-management methods to the aggregator. |
| `AntigravityMonitor.swift`                          | Stop touching `Agent.status`. Publish `dataDerivedStatus` only.                                                                                 |
| `OpenCodeMonitor.swift`                             | Same.                                                                                                                                           |
| `AgentState.swift`                                  | Redefine `AgentStatus` cases. Add `WaitingKind`, `DoneKind`. Provide a `init(legacy:)` mapping used by fixtures.                                |
| `ContentView.swift`, `TerminalTabBar.swift`, `TerminalWindowView.swift`, `FloatingPanel.swift`, `ActivityTimelineView.swift` | Replace `case .active / .idle / .needsApproval / .completed` switches with new cases. Map status dot + breathing pulse per ADR 010. |
| `AnomalyDetector.swift`                             | Update existing rules to new status cases. Add R5/R6/R7 (see §5).                                                                              |
| `Observability.swift`                               | Add counters/timers/gauges listed in §5.                                                                                                        |
| `.knowledge/architecture.md`                        | Add Core Architecture Layers section (probe + aggregator). **Done in this plan cycle.**                                                          |
| `.knowledge/conventions.md`                         | Add Patterns "Buffer Observation Beats Inference" and "Single-Purpose Detectors". Add Observability §4. **Done in this plan cycle.**             |
| `.knowledge/decisions/008-buffer-driven-status.md`  | Add `superseded-by: 019` header. **Done in this plan cycle.**                                                                                  |

### 4.3 Deleted

None. ADR 008 is superseded in place.

## 5. Observability (per Gate 3)

### 5.1 Logger category
`.terminalProbe` — new, provider-agnostic.

### 5.2 Logging
- `terminal.probe.transition` — every state change, with `agentId`, `oldState`, `newState`, `detector`.
- `terminal.probe.detector.match` — every positive detector hit (`detectorName`, `rowSnippet` truncated, `agentId`).
- `terminal.probe.bell` — every BEL fast-path run.
- `terminal.aggregator.merge` — every merge (`terminalObserved`, `dataDerived`, `finalStatus`, `precedenceWinner`).
- `terminal.aggregator.fallback` — when no probe is available and the data-derived path drives status.

### 5.3 Metrics
Counters:
- `terminal_probe_transitions_total{provider, fromState, toState}`
- `terminal_probe_detector_matches_total{detector, kind}`
- `terminal_probe_detector_no_match_total{detector}` (dead-code signal)
- `terminal_aggregator_merge_total{precedenceWinner}`
- `terminal_aggregator_fallback_total{provider}`

Timers:
- `terminal_probe_detect_ms{detector}` — target p99 <1 ms
- `terminal_aggregator_merge_ms` — target p99 <1 ms

Gauges:
- `agents_in_state{state, provider}`
- `agents_with_probe`
- `agents_without_probe`

### 5.4 Tracing
Span `probe.evaluation`: start at first byte → end at next stable state. Attributes: `agentId`, `detector`, `provider`.

### 5.5 Anomaly rules
- **R5 (Cat A)**: `.working` for >120 s with zero PTY byte events → probe-wiring regression net.
- **R6 (Cat A)**: `.waiting(.unknown)` for >10 min → missing detector for this provider; capture for triage.
- **R7 (Cat B)**: On widget approval click in `.waiting(.toolApproval)`, within 5 s the probe must transition away. Otherwise PTY write failed to reach prompt.

## 6. Phased Rollout

### Phase 1 — Knowledge & Decision Lock ✅ (this cycle)
- [x] Draft `decisions/019-unified-terminal-state-engine.md`.
- [x] Patch `.knowledge/architecture.md` (Core Architecture Layers).
- [x] Patch `.knowledge/conventions.md` (Patterns, Decisions, Observability §4).
- [x] Mark `decisions/008-buffer-driven-status.md` superseded.
- [x] Write `PLAN.md`.

**Exit**: Knowledge files committed; PLAN.md committed; no source touched.

### Phase 2 — Probe & Detector Skeleton
1. Create `Terminal/TerminalActivityProbe.swift` with public API; no internal timers yet.
2. Create `Terminal/TerminalSignalDetector.swift` protocol + shared types.
3. Stub all 7 detectors returning `nil` for both methods.
4. Wire `TerminalLauncher` to instantiate the probe and pump byte/bell/termination events into it. Leave the legacy state machine in place but make it advisory.

**Exit**: App compiles. Status behavior is unchanged (probe always publishes `.working`).

### Phase 3 — Implement Detectors With Fixtures (lowest-risk first)
1. `ProcessGoneDetector` — trivial.
2. `ShellPromptDetector` — regex against trailing prompt glyphs.
3. `ClaudeAskUserQuestionDetector` — port from current `detectAskUserQuestion` verbatim; add fixtures.
4. `AntigravityPromptDetector` — gather real fixtures from `bugs/` snapshots; match `Continue?` / `[y/N]` / `agy>`.
5. `OpenCodePromptDetector` — capture fixtures during this phase; lock pattern after real-world capture.
6. `ClaudeTurnFooterDetector` — match `✻ … tokens, … s` footer.
7. `CompletionPhraseDetector` — small whitelist: `Session ended`, `Goodbye`, `Done.`, `exited with code`.

Per detector: 3+ positive fixtures, 3+ negative fixtures, unit tests green.

**Exit**: All detectors pass their fixture suites.

### Phase 4 — Probe State Machine
1. Implement `quietTimer`, `tuiRescanTimer`, `staleTimer`, bell fast-path, `processTerminated` handling.
2. Wire `probe.observedState` publisher into `TerminalLauncher`'s public surface (preserve API shape so callers compile).
3. Remove the legacy state-machine code in `TerminalLauncher`.
4. Unit tests: synthetic byte streams + row snapshots → expected transitions.

**Exit**: `TerminalLauncher` tests green. Manual smoke: open a Claude terminal; observe `working / waiting / done` transitions in `.terminalProbe` log category.

### Phase 5 — Aggregator Split
1. Create `AgentStateAggregator.swift`. Move `agents`, `recentSessions`, `currentTerminalAgentId`, `terminalsByAgent`, `singleAttentionAgentId`, terminal-management methods, approval-write methods from `ClaudeLogMonitor` into it.
2. Provider monitors become dependencies of the aggregator. They publish `agents` per-provider plus `dataDerivedStatus`.
3. Aggregator subscribes to all three monitors' outputs **and** every owned `TerminalLauncher.probe.observedState`. Runs the merge rule. Publishes final `agents`.
4. Repoint every UI `@EnvironmentObject` from `ClaudeLogMonitor` to `AgentStateAggregator`.

**Exit**: UI shows all three providers' agents with buffer-driven status when a terminal is owned, data-derived status otherwise. `ClaudeLogMonitor` no longer writes `Agent.status`.

### Phase 6 — AgentStatus Migration
1. Redefine `AgentStatus` cases in `AgentState.swift`.
2. Compiler-driven sweep: every `switch agent.status` site migrated atomically per file.
3. Approval-flow: `case .waiting(.toolApproval)` reads `agent.pendingApproval` for options (no change to approval payload pipeline).
4. Status dot + breathing-pulse palette mapped per ADR 010:
   - `working` → green sibling + breathing pulse
   - `waiting(.toolApproval)` → amber sibling
   - `waiting(.shell / .freeText / .unknown)` → cyan sibling
   - `done` → muted sibling, no pulse
5. Update anomaly rules in `AnomalyDetector.swift`; add R5/R6/R7.

**Exit**: Build green. UI renders new statuses correctly on all three providers.

### Phase 7 — Verification
1. Open a Claude session → assert `working` during output, `waiting(.toolApproval)` on `AskUserQuestion`, `done(.processExited)` on `/exit`.
2. Open an Antigravity session → same checks against `agy` prompt + completion phrase.
3. Open an OpenCode session → same checks.
4. Trigger ⌘⇧B in each state on each provider; verify `BugReporter` snapshot includes `probe.observedState` and the detector that fired.
5. Run a 10-minute multi-agent session; confirm `AnomalyDetector` reports zero false positives.

**Exit**: Manual UAT passes. Merge to main.

## 7. Risks & Mitigations

| Risk                                                                                                                | Mitigation                                                                                                                                       |
| ------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| OpenCode TUI has no clear textual prompt — purely glyph-based. Detector may have low signal.                        | Phase 3 captures real fixtures before locking the regex. Fall back to `ShellPromptDetector` + 3 s `staleTimer` → `waiting(.unknown)`.            |
| Merge rule flaps at the provider boundary (JSONL says `idle` while probe still says `working` for ~500 ms).          | Probe always wins when present. Hold previous status for 1 s on conflicting transitions only when probe is absent.                               |
| TUI redraws spam `working` and we never see `waiting`.                                                              | Keep ADR 008's `tuiRescanTimer` pattern. Rerun detectors every 1 s while `.waiting` and byte rate is below threshold.                              |
| Migration of `AgentStatus` cases breaks many UI sites at once.                                                       | Phase 6 is compiler-driven — every site is flagged. Squash-commit per phase. No backwards-compat shim.                                            |
| Probe runs on main thread (lives alongside NSView).                                                                  | Detectors are pure on `String` rows; each detector budget <1 ms p99. Timers on `RunLoop.main` because NSView teardown order requires it.          |
| OpenCode/Antigravity sessions resumed without an owned terminal.                                                     | Aggregator's fallback path handles this — `dataDerivedStatus` drives UI when no probe.                                                            |
| `bugs/` may lack OpenCode prompt fixtures.                                                                          | Add a Phase 3 sub-step: capture two OpenCode `bugs/` snapshots manually (one mid-tool, one awaiting approval) before writing the detector.        |

## 8. Non-Goals

- Remote / SSH terminal support.
- Multi-question `AskUserQuestion` — v1 still handles only the first question.
- Replacing JSONL-based approval-payload extraction — useful as enrichment to populate `WaitingHint.approvalOptions` when the detector cannot read them from screen alone.
- New providers beyond Claude / Antigravity / OpenCode.

## 9. Open Questions (resolve before Phase 2)

1. **AgentStatus migration shape** — full migration to `.working / .waiting / .done` (proposed) or keep legacy cases as wrappers? Default: full migration.
2. **`dataDerivedStatus` enum surface** — three cases (`.activeTurn / .pendingApproval / .idle`) or richer? Default: three cases; we lift extra detail through the `Agent` model instead.
3. **OpenCode prompt fixtures availability** — do current `bugs/` snapshots include OpenCode prompt content? If not, schedule a manual capture before Phase 3.5.
