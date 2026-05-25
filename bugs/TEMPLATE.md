# [BUG-YYYY-MM-DD] <short title — what's broken in plain English>

**Mismatch type:** `OPTIONS_DRIFT` | `STALE_WIDGET` | `STALE_TERMINAL` | `WRONG_OPTION_SENT` | `NO_OPTION_SENT` | `OTHER`
**Severity:** blocker | high | medium | low
**Captured by:** BugReporter v<version> | manual
**Status:** open | investigating | fixed (commit <sha>) | wont-fix

---

## TL;DR
<one paragraph — what happened, what should have happened>

## Repro
1. <step>
2. <step>
3. <step>

**Reliability:** always | intermittent (<N>%) | once

## Expected
<one sentence>

## Actual
<one sentence>

---

## State at moment of capture
*(auto-filled by BugReporter — leave as-is unless filing manually)*

### Active agent
- **ID:** `<agent uuid>`
- **Project:** `<project name>`
- **JSONL path:** `<HOME>/.claude/projects/.../<file>.jsonl`
- **Status:** active | needsApproval | idle | streaming

### Widget snapshot
- **Variant rendered:** singleBar | multiBar | wideMultiBar | empty
- **Approval card visible:** yes | no
- **Options shown in card:** `["...", "...", "..."]`
- **Buttons enabled:** yes | no

### Terminal snapshot
- **PTY alive:** yes | no
- **Last ~20 lines of TUI output:** see `terminal-tail.txt`
- **Options Claude actually printed:** `["...", "...", "..."]` *(fill by inspection — app cannot see TUI directly)*

### Action taken
- **Button clicked:** `<label>` (index `<n>`)
- **Payload sent to PTY:** `<bytes>` (e.g. `"1\n"`, `"y\n"`)
- **Timestamp:** `<ISO8601>`

### Response observed
- **Next JSONL message:** see `jsonl-tail.txt:<line>`
- **Visible TUI change:** yes — `<what>` | no
- **AgentState transition:** `<old>` → `<new>` (or "none")

---

## Hypothesis
<your best guess at root cause — link related decisions in `.knowledge/decisions/`>

Related:
- [[decisions/007-approval-flow-incomplete]]
- [[decisions/...]]

## Attempted fixes
<empty until someone tries>

## Resolution
<empty until fixed — fill with: commit sha, what changed, why this won't regress>
