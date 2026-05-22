---
type: architectural-decision
status: implemented
date: 2026-05-22
phase: 1-3-refactoring
---

# Refactoring Decisions (v1.2) — Phase 1-3

## 021. Actor-Based State Management for Thread Safety

**Decision**: Use Swift Concurrency `actor StateManager` to protect shared state (agentMap, fileOffsets, timers)

**Rationale**:
- Compiler enforces serial access; no manual locking needed
- Type-safe: async/await enforces correct call patterns
- Eliminates race conditions at compile time
- Simpler than DispatchQueue.serial or NSLock

**Implementation**: StateManager actor inlined into AgentState.swift with methods:
- `updateAgent(_:)`, `getAgent(_:)`, `allAgents()`
- `getFileOffset(_:)`, `setFileOffset(_:_:)`
- Timer management: `setPermissionTimer()`, `cancelPermissionTimer()`, etc.

**Trade-off**: All state access is async; requires `await` at call sites

---

## 022. Codable JSONL Parsing with AnyCodable

**Decision**: Define Codable structs (JSONLRecord, ToolUse, ToolResult, AnyCodable) instead of force-casting dictionaries

**Rationale**:
- Type safety: compiler catches schema mismatches
- Explicit error handling: decode failures are clear, not silent
- Validation at parse time: invalid records rejected immediately
- AnyCodable enum handles JSON flexibility (mixed types in input arrays)

**Implementation**:
- JSONLRecord: top-level (type, content[], turn_duration)
- ToolUse: {id, name, input}
- ToolResult: {tool_use_id, content}
- AnyCodable: enum with cases for null, bool, int, double, string, array, dictionary

**Trade-off**: More verbose than dictionary access; worth the type safety

---

## 023. Centralized Observability Infrastructure

**Decision**: Create PulseLogger, PulseMetrics, PulseTrace for structured logging and metrics

**Rationale**:
- Single source of truth for logging (category enum: monitoring, parse, state, terminal, ui, error)
- Metrics collection: counters, timers, gauges with thread-safe NSLock
- Trace spans for performance tracking
- Complies with CLAUDE.md hard gate: observability before coding

**Implementation** (Observability.swift):
- PulseLogger: wrapper around os.Logger with categories and debug wrapping
- PulseMetrics: in-memory counters, timers, gauges with snapshot
- PulseTrace: start/end span tracking for latency measurement

**Trade-off**: Additional file (~100 lines); small size justified by clarity

---

## 024. Magic Numbers Extraction to Constants

**Decision**: Centralize all hardcoded values (timers, dimensions, paths) in Constants.swift

**Rationale**:
- Single source of truth for tunable values
- Easier to find and change configuration without scanning codebase
- Future: can expose to SettingsView for runtime tuning
- Reduces cognitive load (no memorizing magic numbers)

**Implementation**:
- Constants.Timers: permissionDelay, textIdleDelay, pollInterval, cleanupInterval
- Constants.FileIO: tailReadSize, staleThreshold, paths
- Constants.UI: window dimensions, animation durations, padding
- Constants.Simulator: playback speeds, base delay
- Constants.Logging: subsystem, debug flags

**Trade-off**: Extra indirection when accessing values; justified by maintainability

---

## 025. Hook Auto-Cleanup with Timestamp Validation

**Decision**: Write approval flag files as JSON with ISO8601 timestamp; auto-delete files >60s old

**Rationale**:
- Handles orphaned flags (if Claude Code crashes without reading)
- Timestamp proves when approval was requested (for audit)
- Cleanup runs on startup + every 5 minutes (periodic safety net)
- Prevents stale approval flags interfering with future sessions

**Implementation**:
- Flag format: `{"timestamp": "2026-05-22T...", "agentId": "..."}`
- cleanupOldFlagFiles() scans /tmp/claude-agent-monitor and removes >60s old files
- Called in startMonitoring() + via Timer every 300s

**Trade-off**: Additional timer overhead; negligible given 5-minute interval

---

## Summary

These five decisions form the refactoring foundation:
1. **Threading** (actor) → eliminates race conditions
2. **Parsing** (Codable) → eliminates silent failures
3. **Observability** (PulseLogger) → enables production debugging
4. **Maintainability** (Constants) → single source of truth
5. **Reliability** (Hook cleanup) → prevents orphaned state

All tied to CLAUDE.md hard gates and proven with 9+ successful builds.
