---
name: 008-buffer-driven-status
description: For terminals Pulse owns the PTY of, live status (active/quiet/needs-approval) and approval options come from the SwiftTerm callbacks and a terminal-buffer pattern matcher — not from JSONL. JSONL is kept only for sessions Pulse doesn't own.
metadata:
  type: decision
  date: 2026-05-22
  status: superseded
  superseded-by: 019-unified-terminal-state-engine
---

> **Status: superseded by [[019-unified-terminal-state-engine]] (2026-05-26).**
> The buffer-driven pattern matcher described here works for Claude but did not generalize to Antigravity CLI and OpenCode (introduced in [[016-multi-agent-support]]). ADR 019 extracts the state machine into a provider-agnostic `TerminalActivityProbe` + pluggable `TerminalSignalDetector` chain, and forbids provider monitors from writing `Agent.status`. The body below is retained for historical context.

# Buffer-Driven Live Status for Pulse-Owned Terminals

## Decision
For terminals Pulse owns (the user opened a tab in Pulse and started a Claude Code session inside), the **source of truth for live status is the PTY itself**: SwiftTerm's `rangeChanged` and `handleBell` callbacks drive an activity heartbeat, and a small `TerminalPromptDetector` scans the buffer text after activity quiets to identify permission prompts and their options. Approval responses are delivered via `TerminalLauncher.send(text:)` directly to the PTY.

JSONL transcripts continue to drive the "exists / project name / recent" view and live status for sessions Pulse **doesn't** own (Claude Code running in a separate terminal app). An `Agent.controlMode: .owned | .watching` flag routes status updates to the right source.

## Status
In progress — implementing per the PLAN.md at the project root.

## Context
The previous attempts to fix [[007-approval-flow-incomplete]] all relied on JSONL events to drive the agent's `.needsApproval` transition. Empirically (see probe results in 007), that approach is fragile:
- The 5-second `permissionDelay` timer races against fast `tool_result` arrivals and Xcode debug-session restarts.
- Even with the duplicate-session confusion ruled out, transitions were inconsistent during testing.
- And critically: even if the transition worked, the JSONL has no record of **what options the TUI is showing** for Bash/Edit-style permission prompts. Those options live only in the rendered terminal screen.

Meanwhile, `NativeTerminalView.Coordinator` already conforms to `TerminalViewDelegate` and implements every callback as an empty stub. The PTY emits perfectly good signals; we just weren't listening.

## Rationale
1. **Race-free**: `rangeChanged` fires synchronously on every buffer update on the main thread. Quiet-after-output is a deterministic state transition.
2. **Renders what the user sees**: `terminal.getText()` returns the buffer after SwiftTerm has parsed ANSI sequences — no escape codes to strip. The options we extract are the options Claude Code is actually showing.
3. **Closes the approval loop**: `terminalView.send(data:)` is the same channel Claude Code is reading from. Sending `"1\n"` is functionally identical to the user typing 1 + Enter.
4. **No new dependencies**: every primitive is in the codebase or in SwiftTerm. The probe (since reverted) proved each one works end-to-end.
5. **Backward-compatible for watched sessions**: existing JSONL parser stays for `.watching` agents; only `.owned` agents get the new path.

## Architecture

### `TerminalLauncher` gains live state
```swift
enum LiveTerminalState: Equatable {
    case startup
    case streaming                              // bytes flowing
    case quiet                                  // no bytes for quietThreshold
    case needsApproval(prompt: DetectedPrompt)  // quiet + detector matched
}

@Published private(set) var liveState: LiveTerminalState = .startup
private(set) var lastOutputAt: Date = .distantPast
private var quietTimer: Timer?
private let quietThreshold: TimeInterval = 0.5
```

`didReceiveOutput()` is called by the Coordinator on every `rangeChanged`. It updates `lastOutputAt`, clears `.needsApproval`/`.quiet` back to `.streaming`, and schedules `quietTimer`. On timer fire: snapshot the last ~20 rows, run `TerminalPromptDetector.detect(_:)`, and either set `.needsApproval(prompt)` or stay `.quiet`.

`didReceiveBell()` is called on `handleBell`. Bell rings often coincide with prompt render, so we re-run detection immediately as a fast path.

### `TerminalPromptDetector` (pure)
```swift
struct ApprovalOption: Identifiable, Equatable {
    let id: String        // "1", "2", ...
    let label: String     // "Yes"
    let payload: String   // "1\n"
    let isDefault: Bool   // true if ❯ marked this line in the buffer
}

struct DetectedPrompt: Equatable {
    let questionLine: String
    let options: [ApprovalOption]
    let footerSeen: Bool
}

enum TerminalPromptDetector {
    static func detect(_ buffer: String) -> DetectedPrompt? { ... }
}
```

Regex: matches lines like `^\s*(❯\s*)?(\d+)\.\s+(.+?)\s*$` following the most recent `Do you want to proceed?` header, stopping at the `Esc to cancel · Tab to amend …` footer or the first non-matching line. Requires ≥2 options to declare a match (anti-false-positive).

### `ClaudeLogMonitor` bridges launcher → agent
A Combine sink on each launcher's `liveState`:
- `.needsApproval(prompt)` → upsert a `PendingApproval` on the agent with `source: .ownedTerminal(prompt)`, set `agent.status = .needsApproval`, publish `agentNeedingApproval`.
- `.streaming` / `.quiet` (no match) → clear approval if it came from `.ownedTerminal`. Do not touch approvals from `.jsonl` (watched agents).

New API replaces `approveAgent`:
```swift
func sendApprovalOption(_ option: ApprovalOption, for agentId: String)
```
Looks up the launcher, calls `launcher.send(text: option.payload)`, clears `pendingApprovals`, clears `agentNeedingApproval`. The existing 5-second permission timer continues to drive status only for `.watching` agents.

### UI
`ApprovalDetailView` and `FloatingWindowManager.CompactApprovalCard` render one button per option when `approval.options != nil`, with the `isDefault` option styled as the primary CTA. Else they fall back to today's Approve / Dismiss. Disclaimer text becomes "Sends your choice directly to the terminal" for the options branch.

## Consequences
- Live state for owned terminals is real-time and matches what the user sees.
- Options shown in the widget exactly mirror Claude Code's TUI.
- Approval delivery is one PTY write — no IPC, no hook installation required.
- `Resources/approve_hook.sh` and the `/tmp/claude-agent-monitor/approve.flag` mechanism become a fallback for `.watching` agents only (documented as such).
- New code surface: ~270 LOC plus tests. Bounded.

## Alternatives Considered
- **Stick with JSONL + heuristics.** Already proven unreliable. Rejected.
- **Hook into Claude Code's permission API directly.** No stable public surface for an external observer to make permission decisions per-tool-use; even when `preToolUse` hooks exist, they can't unblock a currently-pending prompt (see [[007-approval-flow-incomplete]]).
- **Read `/dev/ptmx` directly or shell out to a TUI scraper.** SwiftTerm already does the hard work; bypassing it would re-implement ANSI parsing.

## Pitfalls to remember
- `NSViewRepresentable.makeNSView` side effects don't auto-replay; the Coordinator's empty stubs are easy to miss — they silently drop signals (see [[006-terminallauncher-owns-nsview]] for an analogous lesson).
- The detector must be content-only — no styling assumptions (no ANSI codes in `getText()` output, but also no guarantee on whitespace runs in the question line).
- Multi-question AskUserQuestion in TUI mode is out of scope for v1; handle the first question only and document the limitation.

## Related
- [[007-approval-flow-incomplete]]: the bugs this decision closes; contains the empirical probe findings that motivate this design.
- [[006-terminallauncher-owns-nsview]]: makes this feasible — because the launcher persistently owns the NSView, its `terminal.getText()` reads a stable buffer regardless of SwiftUI rebuilds.
- [[005-claude-resume-real-cwd]]: separate fix; unrelated.
