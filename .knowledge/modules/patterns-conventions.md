# Patterns & Conventions

## Purpose
Coding standards and patterns for Agent Pulse. These rules apply to all source files and are non-negotiable for reliability, maintainability, and observability.

## Core Patterns

### State Management
- Use `@StateObject` for lifecycle-owned observables (ClaudeLogMonitor, FolderAccessManager, etc.)
- Use `@ObservedObject` for dependencies injected via environment
- Use `@EnvironmentObject` to propagate down the view tree
- Use `@Published` properties on ObservableObjects for reactive updates
- Use `@State` for local view state (UI toggles, sheets, selections)
- **Thread Safety**: Wrap mutable state in serial DispatchQueue or Swift actor to prevent races

### View Composition
- Keep views focused: one primary responsibility per view
- Compose complex UIs from smaller subviews (extract to avoid duplication)
- Use `@ViewBuilder` sparingly for conditional content
- Extract constants like colors, fonts, sizes to `Constants.swift` (no magic numbers in code)

### File I/O & Timers
- Always use `defer { cleanup() }` when opening resources (files, timers)
- Invalidate timers in `stopMonitoring()` AND `deinit`
- Wrap dictionary access with serial queue lock when accessed from multiple threads
- Use `try?` only for truly optional operations; log failures via `PulseLogger`

### JSONL Parsing
- Use `Codable` structs for type safety over dictionary force-unwrapping
- Log all parse failures (never silently ignore malformed JSONL)
- Validate tool_use IDs match tool_results (data integrity)

## Naming Conventions

### Files
- One primary struct/class per file, named to match
- UI-focused files end with "View" (TerminalWindowView, HeaderView)
- Manager/service files use "Manager" (FloatingWindowManager, FolderAccessManager)
- Test files: `*Tests.swift` or `*Tests.swift` in Agent PulseTests/

### Types
- Enums: PascalCase, semantic names (AgentStatus, not AgentState enum)
- Structs: PascalCase (Agent, PendingApproval, TerminalTab)
- Protocols: PascalCase with descriptive suffix (TerminalViewDelegate)
- Private helpers: camelCase prefixed with underscore or mark private

### Variables
- @Published properties: camelCase (agents, isFloating)
- Computed properties: camelCase (currentActionText, currentForegroundToolCount)
- Booleans: is/has prefix (isRunning, hasAccess, isTesting)
- Constants: UPPER_SNAKE_CASE in `Constants.swift` only; otherwise camelCase

## Error Handling

### Strategy
- **File I/O**: Use `try?` for non-critical; log failures via PulseLogger
- **JSONL Parsing**: Use `try` with Codable; catch and log with context (file path, line number)
- **Process Management**: Catch termination in delegate; log exit code
- **Timer Operations**: Guard against timer invalidation on background threads; use serial queue

### Logging Failures
```swift
do {
    let record = try JSONDecoder().decode(JSONLRecord.self, from: data)
    // process
} catch {
    PulseLogger.error("Parse failed at line \(lineNum): \(error)")
    metrics.recordParseFailure()
}
```

## Observability

### Logging (via os.Logger)
Every feature must log:
- **Start/Stop**: "Monitoring started" / "Monitoring stopped"
- **Errors**: Always log with context (file, line, code, recovery action)
- **State Transitions**: "Agent \(id) \(oldStatus) → \(newStatus)"
- **Performance**: Long operations (>100ms JSONL parse) log duration
- **Resources**: Timer creation/invalidation, file handle open/close

**Categories**:
- `"Monitoring"`: File scanning, JSONL tailing, directory watch
- `"Parse"`: JSONL record decode, field extraction, validation
- `"State"`: Agent state machine, timer callbacks, approval flow
- `"Terminal"`: Process spawn, I/O, termination
- `"UI"`: View lifecycle, animations, user interactions
- `"Error"`: All errors logged to this category
- `"Antigravity"`: Antigravity CLI transcript scanning and parsing
- `"OpenCode"`: OpenCode SQLite polling and change detection

**Levels**:
- `.debug`: Low-level tracing (every line read, offset moved)
- `.info`: Feature starts/stops (monitoring started, agent detected)
- `.warning`: Recoverable failures (malformed JSONL, missing field)
- `.error`: Failures requiring attention (parse crash, timer leak, I/O error)

Example:
```swift
PulseLogger.info("Monitoring started in \(folderPath)", category: "Monitoring")
PulseLogger.debug("Read \(lines.count) lines from \(filePath)", category: "Parse")
PulseLogger.warning("Unknown tool type: \(toolName)", category: "Parse")
PulseLogger.error("JSONL decode failed: \(error)", category: "Parse")
```

### Metrics (counters, timers, gauges)
Track every major operation:

**Counters** (cumulative):
- `agentsDetected`: Number of agents found so far
- `toolsProcessed`: Total tools parsed
- `approvalsGranted`: User approvals given
- `parseErrors`: JSONL parse failures
- `timerLeaks`: Timers not properly invalidated

**Timers** (duration):
- `scanDuration`: Full directory scan time (per iteration)
- `parseTime`: JSONL record parse time (per record)
- `uiUpdateLatency`: Time from state change to view render
- `fileReadLatency`: Disk I/O duration per file

**Gauges** (current state):
- `activeAgents`: Agents currently running
- `pendingApprovals`: Tools waiting for user
- `terminalSessions`: Open terminal tabs
- `memoryUsage`: Current heap size

Example:
```swift
let start = Date()
let duration = Date().timeIntervalSince(start)
PulseMetrics.recordTimer("scanDuration", duration: duration)
PulseMetrics.increment("agentsDetected")
PulseMetrics.setGauge("activeAgents", value: agents.count)
```

### Tracing (spans)
For complex operations, emit start/end events:
```swift
PulseTrace.start("fullScan")
// ... scan logic ...
PulseTrace.end("fullScan")
```

## Decisions

### No Force Unwraps (!)
Never use `!` unless the value is **guaranteed safe** by the compiler or runtime (e.g., accessing `self.property` from closure after capturing `[weak self]` guard). All other force unwraps hide crashes.

**Alternative**: Use optional chaining, guard let, or default values.

### No Silent Failures
Never `try?` without logging. If an operation can fail, the failure must be recorded for debugging.

**Alternative**: Use `do/catch` with `PulseLogger.error()`.

### Logging Before Coding
Observability requirements must be defined in this file before implementation starts.

**Why**: Logs are not afterthoughts; they enable debugging production issues.

## Constraints

### Do Not
- Use force unwrap `!` (except guaranteed-safe cases)
- Modify state from background threads directly (use serial queue or actor)
- Ignore parse errors (always log)
- Create timers without deinit/cleanup
- Hardcode numbers >10 in source code (use Constants.swift)

### Never
- Skip @Published updates for observable state (users won't see changes)
- Access `agentMap` dictionary concurrently (use serial queue)
- Close FileHandle without try/finally (leak resources)

### Always
- Log at monitoring start/stop
- Validate JSONL before processing
- Clean up timers in stopMonitoring() AND deinit
- Emit metrics for every counted operation
- Wrap background thread state updates with DispatchQueue.main.async

## Files
```
Agent Monitor/Agent Pulse/
├── Core/
│   ├── Observability.swift          ← PulseLogger, PulseMetrics, PulseTrace
│   ├── Constants.swift              ← All magic numbers
│   ├── ClaudeLogMonitor.swift       ← Monitoring engine (thread-safe)
│   ├── AgentState.swift             ← Codable models
│   └── TerminalLauncher.swift       ← Shell process management
├── UI/
│   ├── Agent_PulseApp.swift         ← @main entry point
│   ├── ContentView.swift            ← Main layout
│   ├── Components/                  ← Shared UI (StatusDotView, etc.)
│   └── ...View.swift                ← Feature views
├── Access/
│   ├── FolderAccessManager.swift    ← Permissions
│   └── SimulatorManager.swift       ← Test mode
└── Tests/
    ├── ParseTests.swift
    ├── StateTests.swift
    └── MonitoringTests.swift
```

## Testing & Simulation

### Unit Test Pattern
```swift
func testParseValidRecord() {
    let jsonData = MockData.validToolUse
    let record = try JSONDecoder().decode(JSONLRecord.self, from: jsonData)
    XCTAssertEqual(record.type, "assistant")
}
```

### Simulator Pattern
- Load real JSONL file via file picker
- Feed lines at 0.5x–4.0x speed
- Real monitoring system processes simulated logs
- Verify approval flow, state transitions, UI updates

### Debug Builds
Wrap debug prints with `#if DEBUG` or use `PulseLogger` with `.debug` level.

```swift
#if DEBUG
print("Debugging: \(value)")
#endif
```

## Threading Model

### Main Thread
- All @Published updates
- All SwiftUI state changes
- UI rendering

### Background (DispatchQueue.global)
- File I/O (scanning, reading)
- JSON parsing (Codable)
- Heavy computation

### Serial Queue
- All `agentMap` mutations
- All timer creation/invalidation
- State consistency

Pattern:
```swift
let serialQueue = DispatchQueue(label: "com.agent.pulse.state", attributes: .initiallyInactive)

// Write
serialQueue.sync {
    agentMap[id] = agent
}

// Read
serialQueue.sync {
    return agentMap[id]
}
```

### SwiftUI Layout Constraints & Recursion Prevention
- **No Infinite Height/Width in Lazy Containers**: Never use `.frame(maxHeight: .infinity)` or `.frame(maxWidth: .infinity)` inside rows of `LazyVStack` or `LazyHStack` embedded in a `ScrollView`. This is a non-negotiable safety constraint to prevent the SwiftUI layout engine from recursing endlessly and triggering Darwin stack-probing crashes (`___chkstk_darwin` EXC_BAD_ACCESS).
- **Connector/Timeline Lines**: To draw vertical line connectors, allow them to stretch naturally inside the top-aligned `HStack` without specifying infinite frames.
- **Single Main-Thread Publishing Turn**: Always batch all updates from filesystem/DB scans in the background, then publish them exactly once on the main thread. Avoid consecutive, rapid main-thread dispatches that can trigger layout thrashing.
