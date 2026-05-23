# Agent Pulse: Buffer-Driven Status Detector + Real Approval Flow

Implements the fix for both bugs in [[007-approval-flow-incomplete]] using a redesigned source of truth, after the probe in the previous version of this file proved JSONL was the wrong layer.

---

## ⏸ Status (resumed 2026-05-23)

**Phase G — Critical SwiftTerm wiring fix in progress.** Manual verification revealed buffer-driven detection chain was silently broken at the source.

### Phase G — Root cause of widget-stays-blue bug

`LocalProcessTerminalView` consumes the entire `terminalDelegate` slot (`MacLocalTerminalView.swift:85`: `terminalDelegate = self`) and only forwards a subset to `processDelegate` (`sizeChanged`, `setTerminalTitle`, `hostCurrentDirectoryUpdate`, `processTerminated`). The protocol methods we need — `rangeChanged`, `scrolled`, `bell` — are either overridden as empty stubs (rangeChanged, scrolled) or fall through to `NSSound.beep()` (bell default extension). They **never** reach `processDelegate` and thus **never** reach our Coordinator. Additionally, `notifyUpdateChanges` defaults to `false`, so `rangeChanged` would not fire even if the delegate path were correct.

**Fix**: Introduce `PulseProcessTerminalView: LocalProcessTerminalView` that:
1. Overrides `rangeChanged`, `scrolled`, `bell` to forward to closure handlers owned by `TerminalLauncher`.
2. Sets `notifyUpdateChanges = true` on construction so `rangeChanged` actually fires.
3. Continues to call super for `bell` so the system beep is preserved.

`TerminalLauncher.makeOrReuseView` instantiates this subclass and wires `output/bell` handlers directly to its own `didReceiveOutput()` / `didReceiveBell()` methods — bypassing the broken Coordinator path entirely. The Coordinator wiring for these methods stays in place as a no-op fallback (harmless) for any future SwiftTerm update that flips the delegate semantics.

**Secondary fix (autoWireTerminalBridges)**: matched `storageDir == tabPath`, but storage dir is `~/.claude/projects/-Users-…` while tab path is the real project cwd. Now uses `resolveAgentCwd(agentId:)`.

**Tests**: `TerminalPromptDetectorTests` covers literal Claude Code prompt fixtures (numbered options with `❯`, `Esc to cancel` footer, multi-line spacing, no-match cases).

### Earlier phase status

| Phase | Status | Notes |
|---|---|---|
| A — Revert probe | ✅ **Done** | |
| Knowledge update | ✅ **Done** | |
| B — SwiftTerm callbacks | ✅ **Done** | `LiveTerminalState`, `didReceiveOutput/Bell`, `runPromptDetection`, coordinator wiring. |
| C — `TerminalPromptDetector` | ✅ **Done** | `TerminalPromptDetector.swift` with `ApprovalOption`, `DetectedPrompt`, regex parser. |
| D — `ApprovalOption` + dispatch | ✅ **Done** | `ControlMode`/`ApprovalSource`, `observeLiveState` bridge, `sendApprovalOption`, timer gate, `approveAgent` compat. |
| E — UI (dynamic option buttons) | ✅ **Done** | Option buttons in `ApprovalDetailView` + `CompactApprovalCard`. "Watching" subscript on agent rows. |
| F — Tests + manual verification | ⏸ **Manual only** | Unit tests written and compile. Three bugs found & fixed during manual test: (1) `observeLiveState` never set `agent.status` for streaming/idle — only cleared approvals. Now updates status to `.active`/`.idle` for all `.owned` agent state changes. (2) Early return in `openTerminal` (existing tab found) skipped `controlMode` and bridge wiring — extracted into `ensureOwnedBridge` called from both paths. (3) `openTerminalForRecentSession` never wired the bridge — gap partially closed: reopening from agent list now re-bridges via directory match. Manual verification steps below remain. |

**Manual verification (required before shipping):**
1. Open a tab in Pulse, run `claude` inside.
2. Ask Claude to do a non-pre-approved Bash. Watch widget transition Streaming → Quiet → NeedsApproval, showing labels "Yes" / option 2 / "No".
3. Click an option button. Verify Claude Code accepts and the prompt clears.
4. Run a long-running command (e.g. `sleep 5`). Verify widget stays Streaming throughout.
5. Press Esc on a prompt yourself. Verify widget returns to Streaming without false approval.

**Build:** green at 23:45 after Phase E+F landed.

---

## What the probe taught us
- **`tool_use` IS written to JSONL before user approval** (verified by reading the live JSONL while a prompt was pending — lines were there with a multi-second gap to their `tool_result`).
- **JSONL-driven status is still unreliable** for live state: lag, missed events when Pulse restarts, and ambiguous "active for >5s" heuristics. Test runs showed the widget either staying Idle or going Active and never advancing to Needs Approval, depending on subtle timing.
- **SwiftTerm already exposes everything we need** for terminals Pulse owns: `rangeChanged` (activity heartbeat), `handleBell` (attention signal), `terminal.getText` (buffer snapshot), `terminalView.send(data:)` (PTY input).
- **The Claude Code permission prompt has a fixed shape** we can pattern-match: `Do you want to proceed?` header, lines like `❯ 1. Yes` / `  2. <label>` / `  3. <label>`, then `Esc to cancel · Tab to amend · ctrl+e to explain` footer.

## Source-of-truth split

| Source | Used for | Rationale |
|---|---|---|
| **Terminal buffer + PTY callbacks** | Live status (Streaming / Quiet / NeedsApproval) and option extraction for **owned** terminals | Real-time, race-free, exposes the labels the user actually sees |
| **JSONL transcript** | Project existence, recent sessions, "Watching" agents (CC running outside Pulse), historical tool stats | Only on-disk source we have for sessions we don't own |

A new `Agent.controlMode: .owned | .watching` flag drives which source feeds the status field.

## Observability (CLAUDE.md Gate 3)
- `category: .terminal` — every state transition, buffer snapshot, bell, detector match/miss
- `category: .state` — approval dispatch (sendApprovalOption), PTY write success/failure
- `PulseMetrics`: `terminalActivityEvents`, `bellEvents`, `promptDetections`, `approvalsSent`, `approvalsFailed`

## Phase A — Revert probe instrumentation
Remove from `ClaudeLogMonitor`:
- `probeDumpTerminalForAgent(_:)` and its caller in `startPermissionTimer`
- The `"1\n"` PTY send and pre-approve buffer dump inside `approveAgent`

Remove from `TerminalLauncher`:
- `probeDumpBuffer(lines:)`

Keep:
- `TerminalLauncher.send(text:)` — promoted from probe to real API
- `readSessionCwd` / `resolveAgentCwd` (unrelated, from earlier fix)

## Phase B — Wire SwiftTerm callbacks on the launcher

### New on `TerminalLauncher`
```swift
enum LiveTerminalState: Equatable {
    case startup
    case streaming
    case quiet
    case needsApproval(prompt: DetectedPrompt)
}

@Published private(set) var liveState: LiveTerminalState = .startup
private(set) var lastOutputAt: Date = .distantPast
private var quietTimer: Timer?
private let quietThreshold: TimeInterval = 0.5  // tunable
```

### Activity API (called from Coordinator)
```swift
func didReceiveOutput()  // rangeChanged / requestRedraw / scrolled
func didReceiveBell()    // handleBell
```

`didReceiveOutput`:
1. `lastOutputAt = Date()`
2. If state was `.quiet` or `.needsApproval`, drop back to `.streaming` and clear timer; otherwise just refresh timer.
3. Schedule (or reschedule) `quietTimer` for `quietThreshold`. On fire, transition to `.quiet` and call `runPromptDetection()`.

`didReceiveBell`: bump `PulseMetrics.bellEvents`, log. If currently `.quiet` or `.needsApproval`, immediately re-run detection (bell often coincides with prompt render).

### `runPromptDetection()`
- Calls `snapshotLastLines(n: 20)` (uses `terminal.getText`).
- Passes the snapshot to `TerminalPromptDetector.detect(_:)`.
- If a match, set `liveState = .needsApproval(prompt: detected)`.
- Else leave `liveState = .quiet`.

### Coordinator changes (`NativeTerminalView.Coordinator`)
Currently every delegate method is a no-op stub. Implement:
- `rangeChanged(...)` → `parent.launcher.didReceiveOutput()`
- `handleBell(...)` → `parent.launcher.didReceiveBell()`

Hold a weak ref to the launcher in the Coordinator (already accessible via `parent.launcher`).

## Phase C — `TerminalPromptDetector` (pure parser)

New file `TerminalPromptDetector.swift`. Pure functions, no SwiftTerm dependency — operates on plain `String`.

```swift
struct ApprovalOption: Identifiable, Equatable {
    let id: String           // "1", "2", ...
    let label: String        // "Yes"
    let payload: String      // "1\n"
    let isDefault: Bool      // true if "❯" marked this line
}

struct DetectedPrompt: Equatable {
    let questionLine: String                 // "Do you want to proceed?"
    let options: [ApprovalOption]            // ordered
    let footerSeen: Bool                     // saw "Esc to cancel · Tab to amend"
}

enum TerminalPromptDetector {
    static func detect(_ buffer: String) -> DetectedPrompt? { ... }
}
```

### Parsing rules (v1)
- Find the **last** occurrence of `"Do you want to proceed?"` in the buffer (most recent prompt).
- From the next non-empty line forward, match lines against `^\s*(❯\s*)?(\d+)\.\s+(.+?)\s*$`.
- Stop at first non-matching line OR at the footer line containing `Esc to cancel`.
- Require at least 2 options for a positive match (avoid false positives on stray "1." lines).
- `payload` = `"\(index)\n"` (index from the regex, not array position).
- `isDefault` set on the option whose line had `❯`.

Variant patterns to handle but defer to v2:
- AskUserQuestion in TUI form (different header)
- y/N single-key prompts
- Multi-page prompts that scroll

For unknown prompt shapes: return `nil` (we'll add a generic "approval suspected, options unknown" fallback in Phase D using `bellCount` if needed; not in v1).

## Phase D — Data model + dispatch

### `AgentState.swift`
Add `controlMode: ControlMode` to `Agent` (default `.watching`, set to `.owned` when a launcher is created for the agent).

Replace `PendingApproval` with a richer model (or extend it):
```swift
struct PendingApproval: Identifiable {
    let id: String           // tool_use id when watching, otherwise UUID
    let toolName: String
    let description: String
    let timestamp: Date
    let source: ApprovalSource    // .ownedTerminal(prompt: DetectedPrompt) | .jsonl(rawInput: [String:AnyCodable])
}
```

Helpers: `var options: [ApprovalOption]?` returns options for `.ownedTerminal` case.

### `ClaudeLogMonitor`
- Bridge: observe each launcher's `liveState` (Combine sink). On `.needsApproval(prompt)`, find the launcher's `agent.id`, set agent's `pendingApprovals` to a single `PendingApproval(source: .ownedTerminal(prompt))`, set `status = .needsApproval`, and update `agentNeedingApproval`.
- On launcher returning to `.streaming` / `.quiet` (no detected prompt), clear approval state if it came from `.ownedTerminal`.
- New: `func sendApprovalOption(_ option: ApprovalOption, for agentId: String)`. Looks up launcher via `terminalTabs` + `terminalLaunchers`. Calls `launcher.send(text: option.payload)`. Clears the agent's pending approval. Increments `approvalsSent` metric.
- Keep existing JSONL-based `startPermissionTimer` ONLY for `controlMode == .watching` agents (where we have no PTY). For `.owned`, the buffer detector is authoritative.

### Backward compat
Keep `approveAgent(_:)` for the brief transition window: if agent is `.owned` and has a `.ownedTerminal` approval, pick the first option (or the `isDefault` one) and call `sendApprovalOption`. Otherwise, the legacy flag-file write. Delete the wrapper after Phase E lands.

## Phase E — UI

### `ApprovalDetailView`
- If `agent.primaryApproval?.options` is non-nil and non-empty: render one button per option, vertically stacked. Style: primary (`.borderedProminent`) for the `isDefault` option; secondary (`.bordered`) for others. Plus a "Dismiss" button at the bottom.
- Else: keep current Approve/Dismiss.
- Replace the "Approve writes a flag file…" disclaimer with: "Sends your choice directly to the terminal" (in the options branch).
- On click: call `logMonitor.sendApprovalOption(option, for: agent.id)`.

### `FloatingWindowManager.CompactApprovalCard`
Same change. Horizontal layout if 2 options, vertical if 3+.

### Agent rows
Show "Watching" subscript when `agent.controlMode == .watching`. No regression for owned agents.

## Phase F — Tests

New `Agent_MonitorTests`:
1. `TerminalPromptDetector` against the **exact buffer text** captured in screenshots (eval prompt, open prompt, etc.). Fixtures inline.
2. Detector rejects:
   - Empty buffer
   - Buffer with no "Do you want to proceed?" string
   - Only one numbered option (false positive avoidance)
   - "Do you want to proceed?" followed by no numbered lines (just question, no options)
3. Detector handles:
   - `❯` on option 1
   - `❯` on option 2
   - Footer line stops parsing
   - Multiple consecutive prompts in buffer (uses the last one)
4. Activity state transitions on `TerminalLauncher`:
   - `startup → streaming` on first `didReceiveOutput`
   - `streaming → quiet` after `quietThreshold` of no output
   - `quiet → needsApproval` when detector matches
   - `needsApproval → streaming` on next `didReceiveOutput` (user typed something → keystroke went through)

Manual verification (mandatory before claiming done):
1. Open a tab in Pulse, run `claude` inside.
2. Ask Claude to do a non-pre-approved Bash. Watch widget transition Streaming → Quiet → NeedsApproval, showing labels "Yes" / option 2 / "No".
3. Click an option button. Verify Claude Code accepts and the prompt clears.
4. Run a long-running command (e.g. `sleep 5`). Verify widget stays Streaming throughout.
5. Press Esc on a prompt yourself. Verify widget returns to Streaming without false approval.

## Files touched

| File | Phase |
|---|---|
| `Agent Monitor/Agent Pulse/PLAN.md` | This file — A |
| `Agent Monitor/Agent Pulse/ClaudeLogMonitor.swift` | A revert, D bridge & dispatch |
| `Agent Monitor/Agent Pulse/TerminalLauncher.swift` | A revert, B callbacks/state |
| `Agent Monitor/Agent Pulse/TerminalView.swift` | B coordinator wiring |
| `Agent Monitor/Agent Pulse/TerminalPromptDetector.swift` (NEW) | C |
| `Agent Monitor/Agent Pulse/AgentState.swift` | D data model |
| `Agent Monitor/Agent Pulse/ApprovalDetailView.swift` | E |
| `Agent Monitor/Agent Pulse/FloatingWindowManager.swift` | E |
| `Agent Monitor/Agent PulseTests/Agent_MonitorTests.swift` | F |
| `.knowledge/decisions/007-approval-flow-incomplete.md` | Amend with empirical finding |
| `.knowledge/decisions/008-buffer-driven-status.md` (NEW) | The new architecture |
| `.knowledge/modules/core-components.md` | Reflect new APIs |

## Order of execution

1. Phase A — revert probe (clean baseline)
2. Knowledge update (record findings before they fade)
3. Phase B — launcher state + coordinator
4. Phase C — detector + unit tests (independent of UI; testable in isolation)
5. Phase D — bridge detector → agent.pendingApprovals; dispatch via PTY
6. Phase E — UI
7. Phase F — manual verification

## Risks & mitigations

| Risk | Mitigation |
|---|---|
| `quietThreshold` too short → flicker between Streaming/Quiet during normal output bursts | Start at 500ms; if too eager, bump to 750–1000ms. Easy tune. |
| Prompt regex misses an option line because of trailing whitespace / weird chars | Loose regex with `\s*` everywhere; tests with literal screenshot text. |
| Detector false positive on shell output that *quotes* "Do you want to proceed?" | Require ≥2 numbered option lines following + footer hint preferred. |
| Two simultaneous Claude Code sessions in the same project conflate agent state | Already broken today (same JSONL → same agentId). Out of scope for this fix; flag as known issue. |
| Multi-question AskUserQuestion in TUI | Out of v1. v1 handles first-question-only. Document. |
| Detector runs while terminal is mid-redraw and gets a partial buffer | Only triggered after `quietThreshold` of no `rangeChanged`, so guaranteed stable. |
