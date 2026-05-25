# [BUG-2026-05-24-EXAMPLE] Widget shows Approve/Dismiss while terminal asks "1) yes  2) yes always  3) no"

**Mismatch type:** `OPTIONS_DRIFT`
**Severity:** high
**Captured by:** manual (illustrative example — not a real captured bug)
**Status:** open

---

## TL;DR
The Claude Code TUI is asking the user to pick between 3 distinct Bash permission options, but the floating widget collapses the prompt into a generic Approve/Dismiss pair. The user has no way to pick "yes always" from the widget — they have to alt-tab to the terminal.

## Repro
1. Open a project that triggers a `Bash` tool call to an unfamiliar command (e.g. `curl https://...`).
2. Let Claude Code reach the permission prompt in the terminal.
3. Look at the widget's CompactApprovalCard.

**Reliability:** always

## Expected
Widget renders one button per option Claude offered, with labels matching the TUI ("yes", "yes always", "no").

## Actual
Widget renders the static pair: `[Approve] [Dismiss]`. Clicking Approve sends `1\n`, which happens to match "yes" — but the user can't choose "yes always" from the widget at all.

---

## State at moment of capture

### Active agent
- **ID:** `b1f0e2a3-...`
- **Project:** `cody/agent-monitor`
- **JSONL path:** `<HOME>/.claude/projects/.../b1f0e2a3.jsonl`
- **Status:** `needsApproval`

### Widget snapshot
- **Variant rendered:** `singleBar`
- **Approval card visible:** yes
- **Options shown in card:** `["Approve", "Dismiss"]`
- **Buttons enabled:** yes

### Terminal snapshot
- **PTY alive:** yes
- **Last ~20 lines of TUI output:** see `terminal-tail.txt`
- **Options Claude actually printed:** `["1) yes", "2) yes, and don't ask again for curl on this project", "3) no"]`

### Action taken
- **Button clicked:** `Approve` (index 0)
- **Payload sent to PTY:** `"1\n"`
- **Timestamp:** `2026-05-24T14:32:11Z`

### Response observed
- **Next JSONL message:** `jsonl-tail.txt:182` — tool_use result for the Bash call (succeeded)
- **Visible TUI change:** yes — terminal proceeded with the Bash call
- **AgentState transition:** `needsApproval` → `active`

---

## Hypothesis
Per `.knowledge/decisions/007-approval-flow-incomplete.md`: for `Bash` and `Edit` tools, the JSONL doesn't carry the option list — it lives only in Claude Code's local TUI permission prompt. The widget's CompactApprovalCard has no way to know the options exist beyond "yes/no" without a side-channel (hook into Claude Code's permission state, or scraping the TUI via SwiftTerm).

For `ExitPlanMode` and similar tools the options *are* in the JSONL `input` — the fix there is to extract them into `PendingApproval.options` and render dynamic buttons.

Related:
- [[decisions/007-approval-flow-incomplete]]
- [[decisions/008-dynamic-approval-options]]

## Attempted fixes
None yet — this is the canonical example used in the bugs/ README.

## Resolution
Open. Likely splits into two tickets:
1. JSONL-derivable options (`ExitPlanMode` etc.) — extract + render dynamically.
2. TUI-only options (`Bash`, `Edit` permission prompts) — needs side-channel design.
