# Agent Pulse

## Workflow Rule
**Never write code without a plan.** Before any implementation:
1. Call `read_knowledge_base` with no arguments to load the full knowledge base.
2. Update `.knowledge/` files to reflect the design intent via `write_knowledge_file`.
3. Call `write_plan` to record the implementation plan in `PLAN.md`.
Only then write code — in the order defined in `PLAN.md`.

## Observability Gate
Every feature must have logging, tracing, and metrics defined in `.knowledge/conventions.md ## Observability` before coding starts.

## Environment Rule
Always use Docker for services, databases, and tools — never install software directly on the host.

## Build & Verify
- Build: `xcodebuild -project "Agent Monitor/Agent Pulse.xcodeproj" -scheme "Agent Pulse" build`
- Verify: `xcodebuild -project "Agent Monitor/Agent Pulse.xcodeproj" -scheme "Agent Pulse" build`

## Purpose
Agent Pulse is an observability and session coordination dashboard for AI coding agents (including Claude Code, Antigravity CLI, and OpenCode). It tails transcripts, monitors databases, and intercepts terminal processes to show live streams of thought processes, tool executions, pending approvals, and terminal activity in a unified, beautiful macOS glassmorphic HUD, giving developers full visibility and control over their agent sessions.

## Key Constraints
- **Zero Dependencies**: Keep the codebase lightweight, relying on native Swift, Combine, SwiftUI, and C-APIs (like `sqlite3`) instead of external Swift Packages.
- **Background Queue Execution**: All directory scanning, JSONL log tailing, and database queries must run on background serial queues to keep the UI smooth and avoid layout or execution stuttering.
- **Thread-safe batch updates**: Combine background data scans with a single atomic main-thread publish step to prevent race conditions or SwiftUI layout crashes.
- **Observability Gate**: Every feature must have proper logging (`PulseLogger`), tracing, and metrics (`PulseMetrics`) defined before implementation.

