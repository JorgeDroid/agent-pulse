# Decision: Codable Structs for Type-Safe JSONL Parsing

## Decision
Use `Codable` protocol and strongly-typed structs (JSONLRecord, ToolUse, ToolResult, AnyCodable) instead of dictionary force-unwrapping and `as?` type casts.

## Status
Implemented (Refactoring Phase 1.2)

## Context
Previous version:
- JSONL parsing relied on `as? [String: Any]` with fallback to empty dict `[:]`
- Silent failures: if a tool field was missing, it defaulted to empty string without logging
- Hard to debug: force-unwrapped values crashed with no context (line number, field name)
- No validation: malformed JSONL accepted without error

## Rationale
- **Type safety**: Compiler catches missing fields; no more `as?` guessing
- **Debugging**: `Codable` errors include field names and line numbers
- **Logging**: All failures logged via PulseLogger with context
- **Validation**: toolUseId matched to toolResultId before state updates

## Implementation
```swift
// JSONLModels.swift
struct JSONLRecord: Codable {
    let type: String
    let content: [AnyCodable]?
    let turnDuration: TimeInterval?
}

struct ToolUse: Codable {
    let id: String
    let name: String
    let input: AnyCodable
}

// AnyCodable for flexible JSON input handling
enum AnyCodable: Codable {
    case null, bool(Bool), int(Int), double(Double), string(String)
    case array([AnyCodable])
    case dictionary([String: AnyCodable])
}
```

In `ClaudeLogMonitor.parseRecord()`:
```swift
do {
    let record = try JSONDecoder().decode(JSONLRecord.self, from: jsonData)
    // Process with confidence; all fields present
} catch {
    PulseLogger.error("Parse failed at line \(lineNum): \(error)", category: .parse)
    PulseMetrics.increment("parseErrors")
}
```

## Consequences
- **Easier**: Compiler catches bugs; clear error messages on failures
- **Harder**: Must define all structs upfront; more boilerplate
- **Tradeoff**: More code upfront vs. catch bugs at parse-time, not runtime

## Alternatives Considered
- Continue with dictionaries (status quo; fragile)
- JSON Schema validation (overkill; Codable is sufficient)
- Custom parser (too much code; Codable is standard)

## Related Decisions
- [[002-observability-first]]: Parse errors logged with context
- [[003-thread-safe-state-actor]]: State updates only after successful parse
