# Decision: Observability-First Architecture

## Decision
Implement structured observability (PulseLogger, PulseMetrics, PulseTrace) as a first-class requirement before implementing features, not as an afterthought.

## Status
Implemented (Refactoring Phase 1.1)

## Context
Previous versions had debug `print()` statements scattered throughout the codebase with no structure:
- Debugging production issues required reading source code
- Performance metrics not collected
- State transitions not logged
- Parse failures silently ignored

## Rationale
By defining observability requirements in `patterns-conventions.md` before coding:
1. **Debugging**: All critical state changes logged with category and level
2. **Monitoring**: Metrics collected (counters, timers, gauges) for real-time observability
3. **Tracing**: Complex operations emit start/end events with duration
4. **Compliance**: Every feature has logging, tracing, and metrics defined (Gate 3)

## Implementation
- **PulseLogger**: Structured logging via `os.Logger` with categories (Monitoring, Parse, State, Terminal, UI, Error)
- **PulseMetrics**: Counters (agentsDetected, parseErrors), Timers (scanDuration), Gauges (activeAgents)
- **PulseTrace**: Span-like events for complex operations (fullScan, parseRecord, etc.)
- **Constants.swift**: Centralized all magic numbers for observability, timers, file I/O, UI

## Consequences
- **Easier**: Production debugging, performance analysis, error investigation
- **Harder**: More code upfront (logging calls on every feature)
- **Tradeoff**: Small runtime overhead (logging is fast; metrics use NSLock) vs. significantly better observability

## Related Decisions
- [[03-thread-safe-state-actor]]: StateManager actor encapsulates logging of state changes
- [[04-codable-jsonl-parsing]]: Parse failures logged with line numbers and context
