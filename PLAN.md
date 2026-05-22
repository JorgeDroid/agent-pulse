# Agent Pulse: Terminal Session Filter Feature

## Feature Overview

Add filtering capability to display only Claude sessions running from the terminal/CLI, distinguishing them from web and IDE-based sessions.

**Why**: Users need to focus on terminal-driven automation workflows without seeing unrelated IDE or web sessions cluttering the interface.

## Implementation Approach: Heuristic Detection (Opción 2)

### Detection Logic

Detect "terminal origin" by analyzing session folder paths for patterns:

**Terminal Patterns**:
- Contains `.claude/code-sessions/` (standard CLI output path)
- Contains `/tmp/` or temp directories created during CLI execution
- Timestamp format matches ISO8601 (YYYY-MM-DDTHH:MM:SS) typical of CLI session naming
- No desktop app identifier (com.anthropic.ClaudeDesktop, etc.)

**Non-Terminal Patterns**:
- Web sessions: browser cache paths, cloud storage refs
- IDE sessions: `.vscode/`, `.idea/`, plugin temp directories
- Desktop app: standard home folder structure with GUI markers

### Data Flow

```
JSONLRecord (folder path)
    ↓
AgentSource.detect(folderPath) → enum { terminal, web, ide, unknown }
    ↓
AgentState { source: AgentSource, ... }
    ↓
ContentView @State var filterSource: AgentSource? = nil
    ↓
Filtered agent list displayed
```

## Phase Breakdown

### Phase 1: Core Detection (1 task)

**Task 1.1**: Create `AgentSource` enum and detection logic
- File: `Models/AgentSource.swift`
- Implement enum: `case terminal, web, ide, unknown`
- Implement `static func detect(folderPath: String) -> AgentSource`
- Unit test with 5 path patterns (CLI, VS Code, web, IDE, unknown)

**Observability**:
```
"Agent source detected: \(agentId) source=\(source) from=\(folderPath)"
```

### Phase 2: State Integration (1 task)

**Task 2.1**: Add `source` field to AgentState
- Update `AgentState` struct: add `source: AgentSource`
- Update `parseRecord()` in `ClaudeLogMonitor` to extract folder path and call `AgentSource.detect()`
- Ensure state is thread-safe (use StateManager actor)

### Phase 3: UI Implementation (2 tasks)

**Task 3.1**: Add filter toggle to ContentView
- Add `@State var selectedSource: AgentSource? = nil` (nil = show all)
- Create `FilterSourceMenu` component
  - Menu options: "All", "Terminal Only", "Web", "IDE", "Unknown"
  - Show checkmark on selected
  - Update on selection
- Apply filter: `let filtered = agents.filter { selectedSource == nil || $0.source == selectedSource }`

**Task 3.2**: Display source indicator in UI
- Add small badge/icon next to agent name (optional)
  - Terminal: 💻 icon
  - Web: 🌐 icon
  - IDE: 🛠️ icon
  - Unknown: ❓ icon
- Update `AgentRowView` to include source indicator

### Phase 4: Testing & Verification (1 task)

**Task 4.1**: Integration test
- Create 3 mock agents with different sources
- Verify filter toggles work correctly
- Verify state persists across refresh
- No performance regression

## Success Criteria

- ✅ Terminal sessions correctly identified with >95% accuracy
- ✅ Filter menu works and persists state
- ✅ UI responsive with 100+ agents and active filter
- ✅ No new compiler warnings
- ✅ Unit tests pass (>80% coverage for detection logic)

## Files to Modify/Create

**Create**:
- `Models/AgentSource.swift` — enum + detection logic
- `Components/FilterSourceMenu.swift` — menu UI
- `Tests/AgentSourceTests.swift` — detection unit tests

**Modify**:
- `Models/AgentState.swift` — add `source` field
- `Views/ContentView.swift` — add filter state + menu
- `Views/AgentRowView.swift` — add source badge
- `Monitoring/ClaudeLogMonitor.swift` — call detection in `parseRecord()`

## Effort Estimate

- Detection logic: 30 min
- State integration: 20 min
- UI components: 40 min
- Testing: 30 min
- **Total: ~2 hours**

## Risk Assessment

| Risk | Mitigation |
|------|-----------|
| Path heuristics miss sessions | Add fallback to "unknown"; refine with real data post-PR |
| Performance on large agent lists | Filter applied client-side; already fast with <500 agents |
| False positives in detection | Unit tests with diverse path patterns; easy to adjust regex |

## Next Steps Post-PR

1. Collect real-world data on detection accuracy
2. Refine path patterns if needed
3. Consider adding source metadata to JSONL upstream (future Opción 1)
