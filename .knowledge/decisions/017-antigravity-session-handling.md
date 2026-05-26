---
decision: 017-antigravity-session-handling
status: 📝 Approved
date: 2026-05-25
supersedes: none
related: 016-multi-agent-support
---

# 017. Antigravity Session Handling — Naming, CWD Mapping, and Tab Autowiring

## Decision
Document the detailed architecture and technical learnings for monitoring, naming, and auto-wiring terminal bridges for **Antigravity CLI** (`agy`) sessions. Implement a mutable-name state model, tail-based reverse transcript CWD resolution, and brain-folder fallbacks.

## Context & Session Design of `agy`

Through reverse-engineering and session logs, we discovered how Antigravity CLI structures and targets workspaces:

1. **Diagnostic Birthplace (The Brain Folder)**:
   - Every Antigravity conversation is born inside a sandbox/brain directory: `~/.gemini/antigravity-cli/brain/<uuid>/`.
   - The CLI writes `transcript.jsonl` and session configurations inside this folder.
   - When run, it reads `.antigravitycli/<config>.json` in the brain directory, which specifies the target workspace.

2. **Project Metadata Parsing (`.antigravitycli/` JSON)**:
   - Config JSONs contain a `"name"` absolute path string, and/or a `"projectResources"` resource collection.
   - Project resources have a `"gitFolder"` with a `"folderUri"` URI string.
   - We must parse both raw paths and file URLs (i.e. starting with `file:///`) to robustly resolve CWD paths across different project setups.

3. **CWD Mapping in transcripts**:
   - `transcript.jsonl` contains tool execution logs.
   - Tool calls to `list_dir`, `run_command`, etc. record their working directories inside `args` as `DirectoryPath` or `Cwd`.
   - Literal paths inside JSON strings are escaped with double quotes (e.g. `"\"/Users/leo/Documents/cody/agent-monitor\""`), which must be unescaped.

---

## Technical Solutions Shipped

### 1. Mutable State Model (`AgentState.swift`)
- Modified `Agent.projectName` from `let` to `var`.
- Allows `AntigravityMonitor` to update the cached agent name dynamically in subsequent scan loops without destroying or duplicating the agent session inside `agentMap`.

### 2. Cache & Initialization Drift Mitigation
- On startup, a newly discovered `transcript.jsonl` contains no tool calls or workspace metadata, so the CWD resolver defaults to a fallback (or brain folder).
- To prevent the agent from being permanently bound to a generic hash name (like `agy-7a98dda9`), `processTranscript` updates the cached agent's `projectName` on every polling scan cycle once the real directory is resolved.

### 3. CWD Fallback and Naming for Brain Sessions
- `isValidProjectURL` validates and filters out raw brain paths containing `.gemini` or `antigravity-cli` for regular projects.
- **The Fallback**: If no project-level URL is parsed from metadata or transcripts (common for sandbox or test runs), `resolvedCwd` defaults to `entry` (the session directory itself).
- **Naming Rule**: If the resolved CWD is an internal brain folder, the session is named `agy-<short-uuid>` (e.g. `agy-7a98dda9`). Otherwise, it gets the folder's name (e.g. `agent-monitor`).
- This allows CWD comparison in `autoWireTerminalBridges` (`agentCwd == tabPath`) to match perfectly for both sandbox runs and actual project workspaces!

### 4. Reverse Chronological Tail Parsing
- Read only the last 128KB of `transcript.jsonl` (tail) instead of the first 128KB, avoiding reading massive files into memory.
- Loop lines in reverse order (`.reversed()`) to return the *most recent CWD* instantly, supporting directory transitions correctly.

---

## Observability & Verification
- **Logging**: Added debug logs inside `parseCwdFromTranscript` and CWD fallback blocks.
- **Verification**: Verified that building with `xcodebuild` succeeds perfectly and the terminal tab matching resolves cleanly.
