---
decision: 019-unified-terminal-state-engine
status: 📝 Proposed
date: 2026-05-26
supersedes: 008-buffer-driven-status
related: 013-completed-state, 016-multi-agent-support, 017-antigravity-session-handling
---

# 019. Unified, Provider-Agnostic Terminal State Engine

## Context

Decision [[008-buffer-driven-status]] introduced a buffer-driven live state
machine that watched the PTY to drive `AgentStatus`. It worked while
Claude Code was the only provider. Decision [[016-multi-agent-support]] added
`AgentMonitorProtocol` with `AntigravityMonitor` and `OpenCodeMonitor`. The
buffer-driven machine did not generalize:

1. The detection regex in `TerminalLauncher.detectAskUserQuestion` is tuned
   to Claude's TUI footer and matches nothing for `agy` or OpenCode.
2. The Combine wiring `bindLiveState` lives inside `ClaudeLogMonitor` and
   only fires for Claude-owned agents.
3. Every provider now writes `Agent.status` from its own data source
   (JSONL tail / transcript.jsonl tail / SQLite poll). The aggregator
   accepts the last write. The terminal signal — the only ground-truth
   source — loses races against stale data-derived writes even for Claude.

Observed user impact: **terminal tracking has regressed across all
providers, including Claude**. This is the canonical regression net for
[[008-buffer-driven-status]] that anomaly rule R4 was supposed to catch but
cannot, because the new providers route around the launcher entirely.

## Decision

Re-engineer the terminal state path around three principles:

### Principle 1 — Terminal observation is canonical

The visible terminal buffer is the ground truth for live status. Provider
data sources (JSONL, SQLite, transcripts) are **enrichment**, not status.
A provider monitor is forbidden from writing to `Agent.status`.

### Principle 2 — Three canonical statuses

`AgentStatus` is redefined to expose a content-driven three-state model:

| Case                       | Meaning                                                                                  |
| -------------------------- | ---------------------------------------------------------------------------------------- |
| `.working`                 | PTY is producing output above a low rate threshold within the last 500 ms.               |
| `.waiting(WaitingKind)`    | PTY is quiet and the visible content matches a prompt detector.                          |
| `.done(DoneKind)`          | Process exited, or PTY is quiet **and** the visible content matches a completion phrase. |

`WaitingKind`: `.shell`, `.toolApproval`, `.freeText`, `.unknown`
`DoneKind`: `.processExited`, `.completionPhrase`, `.shellPromptIdle`

The legacy `.active / .idle / .needsApproval / .completed` axis is
migrated. `.needsApproval` becomes `.waiting(.toolApproval)`;
`.completed` becomes `.done(.processExited)`.

### Principle 3 — Detectors are single-purpose and pluggable

Each prompt or completion pattern lives in its own
`TerminalSignalDetector` implementation, named after what it matches
(e.g. `ClaudeAskUserQuestionDetector`, `AntigravityPromptDetector`,
`OpenCodePromptDetector`, `ShellPromptDetector`, `ProcessGoneDetector`,
`CompletionPhraseDetector`). Detectors are pure functions on the last
K visible rows. No regex is shared across providers. New providers
ship by adding detectors, not by mutating existing ones.

## Architecture

### `TerminalActivityProbe`

Owned by `TerminalLauncher` for the launcher's lifetime. Inputs:

- byte-rate events from `PulseProcessTerminalView.rangeChanged`
- bell events from `bellPressed` (fast path)
- termination events from `processTerminated`
- a closure that snapshots the last N visible rows on demand

Outputs: `@Published var observedState: TerminalObservedState`.

State machine:

- **byte event** → `observedState = .working`, reset `quietTimer`.
- **quietTimer (500 ms)** → run detector chain. First positive
  `detectWaiting` → `.waiting(hint)`. Else first positive `detectDone`
  → `.done(hint)`. Else hold previous; arm `staleTimer`.
- **staleTimer (3 s)** → if still no bytes and `ShellPromptDetector`
  matches, transition to `.done(.shellPromptIdle)`. Otherwise stay in
  `.waiting(.unknown)`.
- **tuiRescanTimer (1 s, debounced)** while `.waiting` → rerun
  detectors. TUIs redraw constantly and starve `quietTimer`
  (see [[008-buffer-driven-status]]).
- **bellPressed** → immediate detector rerun. Bells coincide with prompt
  renders for Claude and many other TUIs.
- **processTerminated** → fire `.done(.processExited)` immediately,
  cancel all timers.

### `AgentStateAggregator`

A new layer between `AgentMonitorProtocol` implementations and the UI.
Today `ClaudeLogMonitor` doubles as both the Claude provider and the
aggregator. We split:

- `ClaudeLogMonitor`, `AntigravityMonitor`, `OpenCodeMonitor` become
  pure providers: discovery + enrichment. They publish
  `agents: [Agent]` and `dataDerivedStatus: [UUID: DataDerivedStatus]`.
  They no longer write `Agent.status`.
- `AgentStateAggregator` owns the union of agents, `currentTerminalAgentId`,
  `terminalsByAgent`, `singleAttentionAgentId`, and terminal-management
  methods that today live on `ClaudeLogMonitor`.
- For each agent, the aggregator runs the **status merge rule**:

```
finalStatus(agent) =
  if probe[agent].observedState exists:
    map probe state directly (it wins, always)
  else if dataDerived[agent] == .pendingApproval:
    .waiting(.toolApproval)
  else if dataDerived[agent] == .activeTurn:
    .working
  else if dataDerived[agent] == .idle:
    .waiting(.unknown)
  else:
    hold previous for 1 s, then .waiting(.unknown)
```

The merge runs whenever any input publishes. Holding previous status for
1 s on the fallback path damps flapping at the data-source boundary.

### Detector roster (v1)

| Detector                          | Matches                                                       | Used for                          |
| --------------------------------- | ------------------------------------------------------------- | --------------------------------- |
| `ProcessGoneDetector`             | `processAliveFlag == false`                                   | `.done(.processExited)`           |
| `ClaudeAskUserQuestionDetector`   | Claude AskUserQuestion footer, ≥2 numbered options            | `.waiting(.toolApproval)` (Claude) |
| `AntigravityPromptDetector`       | `agy>` prompt, `Continue?` / `[y/N]` style                    | `.waiting(.toolApproval)` (Antigravity) |
| `OpenCodePromptDetector`          | OpenCode TUI input glyph + approval list                      | `.waiting(.toolApproval)` (OpenCode) |
| `ShellPromptDetector`             | trailing `$ ` / `% ` / `# ` after blank line                  | `.waiting(.shell)` (any)          |
| `ClaudeTurnFooterDetector`        | Claude `✻ … tokens, … s` per-turn footer                      | `.done(.completionPhrase)` (Claude) |
| `CompletionPhraseDetector`        | small whitelist: "Session ended", "Goodbye", "exited with code" | `.done(.completionPhrase)` (any) |

## Consequences

- Buffer-driven status is restored for Claude and granted for the first
  time to Antigravity and OpenCode.
- New providers integrate by writing a discovery + enrichment monitor
  and one detector; the rest is free.
- `AgentStatus` semantics change (case migration required across UI).
  We accept the migration as a one-shot, compiler-driven sweep.
- `ClaudeLogMonitor` loses terminal-coordination responsibilities to
  `AgentStateAggregator`; this also unblocks better testing because the
  provider monitors no longer need a terminal harness to unit-test.

## Anomaly net additions

- **R5 (Cat A)**: `.working` for >120 s with zero PTY byte events —
  probe wiring regression net.
- **R6 (Cat A)**: `.waiting(.unknown)` for >10 min — missing detector
  signal; capture for triage.
- **R7 (Cat B)**: On widget approval click while
  `.waiting(.toolApproval)`, within 5 s the probe must transition away
  from `.waiting(.toolApproval)`. Otherwise: PTY write did not reach
  the prompt.

## Related

- [[008-buffer-driven-status]] — superseded by this decision.
- [[013-completed-state]] — `.completed` is now `.done(.processExited)`.
- [[016-multi-agent-support]] — protocol that this decision constrains
  (providers may not write status).
- [[017-antigravity-session-handling]] — Antigravity transcript parsing
  becomes pure enrichment; status no longer derives from it.
- [[014-anomaly-detection-architecture]] — adds rules R5–R7.
