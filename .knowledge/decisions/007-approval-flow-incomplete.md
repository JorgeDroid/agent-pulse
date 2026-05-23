---
name: 007-approval-flow-incomplete
description: Open issues — approval UI only models a binary Approve/Dismiss and the Approve button writes a flag file to /tmp that no in-process consumer reads, so it never reaches the terminal.
metadata:
  type: decision
  date: 2026-05-22
  status: open
---

# Open Issues: Approval UI Surface & Approval Delivery Channel

## Status
**Open — being addressed by [[008-buffer-driven-status]].** Two related defects in the approval pipeline, both rooted in `PendingApproval`'s minimal data model and the file-flag IPC mechanism.

## Empirical findings from the 2026-05-22 probe
A throwaway probe (`probeDumpBuffer` + `"1\n"` PTY send wired into `approveAgent`) ran against the live app to verify assumptions. Two important things were learned and contradict claims earlier in this document:

1. **`tool_use` IS written to the JSONL before user approval** — not after, as initially claimed in an earlier draft. Verified by reading the live JSONL while a TUI prompt was pending: the `tool_use` line was already there, with a multi-second gap to its later `tool_result`. The author's earlier "JSONL is post-approval only" hypothesis was wrong.

2. **But JSONL is still the wrong source of truth for live status**, for a different reason: even though the lines exist, Pulse's status transitions in practice are unreliable. In repeated tests the widget either stayed Idle or moved to Active and never reached NeedsApproval, depending on:
   - Whether duplicate sessions confused agent keying
   - Whether the 5-second permission timer fired before Pulse was killed/relaunched (Xcode debug runs commonly interrupt it)
   - Race conditions when a `tool_result` arrives within the 5s window

The actual fix needs a different layer of evidence — see [[008-buffer-driven-status]].

The probe code has been reverted. `TerminalLauncher.send(text:)` survives as the real PTY-input API.

## Issue 1 — Widget approval card doesn't show all the options Claude Code presents

### Symptom
For some tools, the in-terminal Claude Code prompt shows multiple options (e.g. Bash: "yes once / yes for this pattern / no / edit"; `AskUserQuestion`: multiple labelled options). The Agent Pulse widget collapses every prompt into one static Approve / Dismiss pair.

### Root cause
`PendingApproval` (in `AgentState.swift`) only carries:
- `id` (tool_use id)
- `toolName`
- `description` (auto-formatted summary string)
- `rawInput: [String: AnyCodable]`
- `timestamp`

There is **no field for prompt options / choices**. `ClaudeLogMonitor.parseRecord` builds a `PendingApproval` from the `tool_use` block but never inspects the input for a `questions[].options[]` array (the `AskUserQuestion` shape) or for permission-mode metadata. Downstream, `ApprovalDetailView` and `FloatingWindowManager.CompactApprovalCard` render the same two buttons regardless of tool.

### What the JSONL actually carries
For `AskUserQuestion`, the input dict looks like:
```json
{ "questions": [
  { "question": "…", "header": "…", "multiSelect": false,
    "options": [ {"label": "A", "description": "…"}, {"label": "B", ...} ] } ] }
```
None of `options[]` is extracted today. For other tools the "options" Claude Code shows in the TUI are not in the JSONL at all — they come from Claude Code's permission prompt UI, which is local to the CLI process. Agent Pulse cannot recover them from the transcript.

### Implications for fix
- For `AskUserQuestion`: options ARE in the JSONL → easy. Extract them into a new `PendingApproval.options: [ApprovalOption]?` and render dynamic buttons.
- For Bash/Edit permission-mode prompts: options are NOT in the JSONL → requires a separate channel from Claude Code (e.g. a hook that writes them to a sidecar file, or reading Claude Code's permission state directly). Cannot be fixed from transcript alone.

### Affected files
- `Agent Monitor/Agent Pulse/AgentState.swift` (PendingApproval struct)
- `Agent Monitor/Agent Pulse/ClaudeLogMonitor.swift` (parseRecord, ~line 535)
- `Agent Monitor/Agent Pulse/ApprovalDetailView.swift` (buttons block, ~line 131)
- `Agent Monitor/Agent Pulse/FloatingWindowManager.swift` (CompactApprovalCard buttons, ~line 286)

---

## Issue 2 — Clicking "Approve" never reaches the terminal

### Symptom
Clicking the green Approve button in the widget appears to do nothing — Claude Code in the terminal still sits at its permission prompt. No keystroke is sent. No IPC happens.

### Root cause
`ClaudeLogMonitor.approveAgent(_:)` writes:
```
/tmp/claude-agent-monitor/approve.flag
{"timestamp": "<iso>", "agentId": "<id>"}
```
…and clears `agentNeedingApproval`. That is the **entire** effect. There is no PTY input write, no `kill` signal, no socket. The widget itself shows the disclaimer "*Approve writes a flag file that Claude Code Hooks can read*" (`ApprovalDetailView.swift:151`).

The intended consumer is `Agent Monitor/Agent Pulse/Resources/approve_hook.sh`, which:
1. Must be installed by the user as a `preToolUse` hook in `~/.claude/settings.json`.
2. Checks for `$FLAG_FILE`, removes it, and `exit 0` (= allow).
3. If no flag is present, also `exit 0` (= allow normally — but this is `preToolUse`, so it doesn't gate anything by itself).

If the hook isn't installed, clicking Approve has zero observable effect in Claude Code. Even when installed, the hook has three further problems:

1. **The hook fires on the next `preToolUse` event, not on the current prompt.** A pending permission prompt is already past `preToolUse` — it's blocked waiting for stdin. The flag file is consumed by the *next* tool invocation, which then auto-approves whatever that next tool happens to be. The button does not unblock the prompt the user clicked it on.
2. **The hook is unconditional.** It doesn't compare `agentId` or `tool_use_id` from the flag against the tool being approved. Any subsequent tool from any agent will consume the flag.
3. **`preToolUse` exit 0 means "proceed normally"**, not "force-allow". To actually bypass a permission prompt that's already pending, Claude Code would need a different mechanism (e.g. a permission-decision hook or direct PTY input).

### What's needed for a real fix
The right channel is one of:
- **Write to the agent's PTY directly** (the launcher already owns the `LocalProcessTerminalView` — see [[006-terminallauncher-owns-nsview]] — so `send(data:)` could deliver "y\n" or option numbers). This requires knowing which option to send, which ties back to Issue 1.
- **Use Claude Code's permission-decision hook** (if/when available) keyed by `tool_use_id` so the approval is unambiguous.

A PTY-input approach is feasible and pairs naturally with the option-aware UI from Issue 1: render the dynamic options Claude Code presented, and on click send the matching keystroke through `launcher.terminalView?.send(data:)`.

### Affected files
- `Agent Monitor/Agent Pulse/ClaudeLogMonitor.swift` (approveAgent, ~line 710)
- `Agent Monitor/Agent Pulse/Resources/approve_hook.sh`
- `Agent Monitor/Agent Pulse/ApprovalDetailView.swift` (disclaimer text, ~line 151)
- `Agent Monitor/Agent Pulse/TerminalLauncher.swift` (would need a public `send(...)` method if going the PTY route)

---

## Why these two issues are linked
Both stem from the same architectural shortcut: the approval flow models *the user's intent* as a single bit ("approve") and never carries the structured choice space. Fixing Issue 1 (extract options, render dynamic UI) is a prerequisite for any meaningful fix to Issue 2 (you can't send the right keystroke if you don't know which option the user picked). A coherent design should:

1. Extend `PendingApproval` with an `options: [ApprovalOption]` (label + payload).
2. Populate it from `AskUserQuestion` input today; leave it `nil` for other tools until a side-channel exists.
3. Render dynamic buttons; clicking sends the option's payload through the launcher's PTY.
4. Keep the flag-file path as a separate "preauthorize next call" feature, documented as such — not as the primary approval channel.

## Related
- [[006-terminallauncher-owns-nsview]]: the launcher's persistent ownership of the terminal view makes PTY-input approval feasible — `launcher.terminalView?.send(data:)` already works.
- [[004-codable-jsonl-parsing]]: extending `PendingApproval` should reuse the `AnyCodable` typing.
