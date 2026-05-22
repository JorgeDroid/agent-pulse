# Decision: Swift Concurrency Actor for Thread-Safe State

## Decision
Use Swift Concurrency `actor` (StateManager) to encapsulate all mutable state access and eliminate race conditions in agent tracking and timer management.

## Status
Implemented (Refactoring Phase 1.1)

## Context
Previous version:
- `agentMap` dictionary accessed from timer callbacks and file scan thread without synchronization
- `permissionTimers` and `waitingTimers` could be modified concurrently
- Potential for silent corruption of agent state if multiple threads access simultaneously

## Rationale
- **Actor isolation**: Compiler enforces that all state mutations happen serially
- **No locks**: Unlike `DispatchQueue(serial:)`, actors have better syntax and compiler support
- **Type safety**: `await` makes async calls explicit and hard to miss
- **Memory safe**: No shared references, no use-after-free bugs

## Implementation
```swift
actor StateManager {
    private var agents: [String: Agent] = [:]
    private var permissionTimers: [String: Timer] = [:]
    
    func updateAgent(_ agent: Agent) {
        agents[agent.id] = agent
        // All changes serialize
    }
    
    func cleanup() {
        permissionTimers.values.forEach { $0.invalidate() }
        permissionTimers.removeAll()
    }
}
```

Consolidate StateManager in AgentState.swift alongside Agent, PendingApproval, TerminalTab.

## Consequences
- **Easier**: No manual locking; compiler enforces correctness
- **Harder**: Must `await` all StateManager calls; async/await can be contagious
- **Tradeoff**: Small async overhead vs. elimination of concurrency bugs

## Alternatives Considered
- `DispatchQueue(serial:)` with manual locking (chosen decision for gradual adoption)
- Global `NSLock` (too coarse; blocks other operations)
- `@MainActor` only (doesn't work; file scan happens on background thread)

## Related Decisions
- [[002-observability-first]]: StateManager logs all state transitions
- [[004-codable-jsonl-parsing]]: Parse errors logged before state updates
