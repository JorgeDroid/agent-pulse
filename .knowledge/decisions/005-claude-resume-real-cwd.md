---
name: 005-claude-resume-real-cwd
description: Terminals launched for a session must use the project's real cwd, not the ~/.claude/projects/<encoded> storage directory, or `claude --resume` fails.
metadata:
  type: decision
  date: 2026-05-22
---

# Decision: Resolve Real Project cwd Before Launching `claude --resume`

## Decision
When launching a terminal for an agent or a recent session, the terminal's working directory must be the **real project path** (e.g. `/Users/leo/Documents/cody/agent-monitor`), read from the JSONL transcript's `cwd` field — never the `~/.claude/projects/<encoded>` storage directory where the JSONL lives.

## Status
Implemented (2026-05-22)

## Context
The Claude Code CLI resolves which project's session store to look in based on the current working directory:

1. Take `cwd`
2. Encode it by replacing `/` with `-` (e.g. `/Users/leo/Documents/cody/agent-monitor` → `-Users-leo-Documents-cody-agent-monitor`)
3. Look for `~/.claude/projects/<encoded-cwd>/<session-id>.jsonl`

If the terminal launches in `~/.claude/projects/-Users-leo-Documents-cody-agent-monitor/`, the CLI computes a *different* encoded path and reports **"No conversation found with session ID"**.

Initial implementation of recent-sessions and active-agent tabs both used `fileURL.deletingLastPathComponent()` (the storage dir) as the launch directory. `claude --resume <id>` always failed.

## Rationale
- **The storage dir → real cwd mapping is not safely reversible.** `-Users-leo-foo-bar` could decode to `/Users/leo/foo/bar` or `/Users/leo/foo-bar`. Decoding by guess-and-test against the filesystem is unreliable.
- **The JSONL itself records the cwd** on every `user` and `assistant` message line (`"cwd": "/Users/leo/Documents/cody/agent-monitor"`). This is authoritative and survives project moves recorded mid-session.
- **First few lines (`permission-mode`, `file-history-snapshot`, `ai-title`) don't have `cwd`** — must scan past them. 64 KB chunk read is enough for all observed sessions without slurping huge files.

## Implementation
**`ClaudeLogMonitor.readSessionCwd(from:)`** — reads up to 64 KB of the JSONL, returns the first non-empty `cwd` from a JSON-parseable line where that path still exists on disk. Returns nil otherwise (caller falls back to storage dir as a last resort).

**Two consumers:**

- `computeRecentSessions(...)` — extended its `dirActivity` tuple to keep the JSONL URL of the most-recent session per project, then calls `readSessionCwd` to populate `RecentSession.directoryURL`.

- `openTerminal(for: agent, in: directory)` — calls `resolveAgentCwd(agentId:)` which reverse-looks-up the agent's storage dir via `fileToAgentID`, picks the most-recently-modified `.jsonl` in it, and runs `readSessionCwd`. Falls back to the caller-supplied `directory` (`accessManager.monitoredFolderURL`) only if resolution fails.

## Consequences
- `claude --resume <id>` now works for both recent sessions and active agent tabs.
- Adds a small read (≤64 KB) per recent-session refresh (every 5s) — negligible.
- Path on disk is validated before being used as cwd; if a project was deleted/moved, we fall back to the storage dir (terminal still opens, but resume will fail with the same "no conversation" error — same as before, no regression).

## Alternatives Considered
- **Decode storage-dir name → path.** Ambiguous (dashes in original paths). Rejected.
- **Track cwd per agent at agent-creation time.** Considered, but added a field to `Agent` and complicated `generateAgent` flow. The lazy read-on-launch approach is more contained.

## Related
- [[004-codable-jsonl-parsing]]: cwd extraction reuses the same JSONL line-parse pattern.
- [[006-terminallauncher-owns-nsview]]: companion fix for the terminal-content-swap regression discovered while testing this.
