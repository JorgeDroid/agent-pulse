# Agent Pulse Refactoring Plan v1.2

## Phase Overview

This plan refactors Agent Pulse to improve reliability, maintainability, and UX across three phases, following the hard gates in CLAUDE.md:
1. **Foundation**: Fix threading, parsing robustness, and observability
2. **UX Polish**: Extract duplicated UI, fix truncation, improve feedback
3. **Quality**: Tests, constants, documentation

## Phase 1: Foundation (Core Reliability)

### Goal
Eliminate concurrency bugs, parsing failures, and memory leaks. Enable safe future scaling.

### 1.1 Introduce Thread-Safe State Management

**Scope**: ClaudeLogMonitor.swift

**What**: Replace `agentMap` and `permissionTimers` with actor-based sync or `DispatchQueue.serial` protection.

**Why**: Current dictionary access from timer callbacks and file scan thread is unsafe. Can cause race conditions if agent state is read/written simultaneously.

**Implementation Order**:
1. Create `AgentStateActor` (Swift Concurrency actor) or `SerialStateManager` (queue-based)
2. Wrap all `agentMap` reads/writes in async calls
3. Wrap all timer operations (create, invalidate, remove) with sync
4. Update `parseRecord()` to await state changes
5. Test with simulator at 4.0x playback speed (stress test)

**Observability**: Log state transitions via `os.Logger`
```
"Agent state changed: \(agentId) \(oldStatus) → \(newStatus)"
"Timer started: \(timerId) for \(agentId)"
"Timer expired: \(timerId) — state update queued"
```

---

### 1.2 Strengthen JSONL Parsing with Codable

**Scope**: AgentState.swift, ClaudeLogMonitor.swift

**What**: Define `Codable` structs for JSONL records instead of dictionary force-unwrapping.

**Why**: Silent failures in `as?` type casts hide malformed JSONL. Codable gives clear errors and type safety.

**Implementation Order**:
1. Create structs:
   - `JSONLRecord`: top-level (type, content, etc.)
   - `ToolUse`: tool_use block (id, name, input)
   - `ToolResult`: tool_result block
   - `SystemRecord`: turn_duration, etc.
2. Update `parseRecord()` to decode rather than cast
3. Add error logging for failed records (not silent ignore)
4. Validate tool_use IDs match tool_results

**Observability**:
```
"JSONL decode failed: \(line) — \(error)"
"Tool mismatch: tool_use=\(id1) but result=\(id2)"
"Unknown tool type: \(toolName) — may need handler update"
```

---

### 1.3 Fix Timer Leak Prevention

**Scope**: ClaudeLogMonitor.swift, SimulatorManager.swift

**What**: Ensure all timers are invalidated on cleanup. Use `defer` and `deinit`.

**Why**: If scanner crashes mid-loop, timers stay alive holding agent references.

**Implementation Order**:
1. In `stopMonitoring()`: explicitly invalidate all timers before clearing dict
2. In `scanDirectory()`: wrap with `defer { cleanup() }` to guarantee run
3. In `SimulatorManager.deinit`: invalidate playback timer + remove temp dir
4. Add guard in permission timer closure: `if !self.isMonitoring { timer.invalidate() }`

**Observability**:
```
"Cleanup started: \(timerCount) timers to invalidate"
"Timer invalidated: \(timerId)"
"Cleanup complete: \(resourcesFreed) resources released"
```

---

### 1.4 Add Observability Infrastructure

**Scope**: New file: `Observability.swift`

**What**: Centralize logging, metrics, and trace events.

**Why**: Currently debug prints are scattered. Need structured observability for production debugging.

**Implementation Order**:
1. Create `PulseLogger` wrapper around `os.Logger`:
   - `.debug()`, `.info()`, `.warning()`, `.error()`
   - Tag by subsystem: "Monitoring", "Parse", "UI", "Terminal"
2. Create `PulseMetrics` for counters:
   - `agentsDetected`, `toolsProcessed`, `approvalsGranted`
   - `parseErrors`, `timerLeaks`
3. Create `PulseTrace` for performance:
   - `scanDuration`, `parseTime`, `uiUpdateLatency`
4. Update Constants.swift with configurable log levels

**Observability**: Unified structured logs to system Console.app
```
"[Monitoring] Scan started for: \(folderPath)"
"[Parse] Tool processed: \(toolName) duration=\(ms)ms"
"[Terminal] Process spawned: \(pid) in \(dir)"
"[Error] Parse failed: \(filePath) line=\(lineNum) error=\(code)"
```

---

## Phase 2: UX Polish & Feature Completeness

### Goal
Fix UI duplication, improve approval visibility, complete test mode features.

### 2.1 Extract Duplicated UI Components

**Scope**: ContentView.swift, FloatingWindowManager.swift, ApprovalDetailView.swift

**What**: Create shared `StatusDotView`, `ToolIconView`, `CommandPreview`.

**Why**: StatusDot animation duplicated; tool icon mapping lives in 2 places.

**Implementation Order**:
1. Create `Components/StatusDotView.swift`:
   - `@State var status: AgentStatus`
   - Renders animated dot with color + pulse
   - Used in both main list and floating panel
2. Create `Components/ToolIconView.swift`:
   - `@State var toolName: String`
   - Returns icon name + color
   - Single source of truth for tool display
3. Create `Components/CommandPreviewView.swift`:
   - `@State var command: String`
   - Handles syntax highlighting + scrolling
   - Max height configurable
4. Remove old duplicates, import new components

**Testing**: SwiftUI previews for each component

---

### 2.2 Fix Approval Command Truncation

**Scope**: ApprovalDetailView.swift, CommandPreviewView.swift (new)

**What**: Add "Show More / Hide" toggle and copy-to-clipboard for long commands.

**Why**: 120pt height cuts off bash pipelines; user can't see full command before approving.

**Implementation Order**:
1. Add `@State var isExpanded` to ApprovalDetailView
2. Compute max height based on toggle: `isExpanded ? .infinity : 120`
3. Add Copy button (clipboard icon) → copies command to UIPasteboard
4. Add Dismiss hint: "(Click to copy or approve below)"

**Testing**: Test with long bash commands (>300 chars)

---

### 2.3 Add Playback Speed UI Controls

**Scope**: HeaderView.swift, ContentView.swift

**What**: Add visible speed buttons + indicator during test mode.

**Why**: Speed change logic exists but no UI to change it; user must restart simulator.

**Implementation Order**:
1. In HeaderView: add Menu showing speeds [0.5x, 1.0x, 2.0x, 4.0x]
2. Show current speed as badge (blue) when `simulator.isTesting`
3. Menu item "Next Speed" keyboard shortcut (⌃→ or similar)
4. Current speed indicator always visible during test mode (blue label)

**Testing**: Test all 4 speeds, verify UI updates dynamically

---

### 2.4 Critical Notifications Entitlement

**Scope**: Info.plist, Agent_PulseApp.swift

**What**: Add entitlement `com.apple.developer.usernotifications.time-sensitive` so approval alerts bypass DND.

**Why**: Currently set `.timeSensitive` but without entitlement, Focus modes still suppress.

**Implementation Order**:
1. Add to Info.plist:
   ```xml
   <key>com.apple.developer.usernotifications.time-sensitive</key>
   <true/>
   ```
2. Resign and re-notarize for distribution
3. Test: Enable Focus mode, trigger approval → verify alert still fires

---

### 2.5 Hook Auto-Cleanup with Timestamp

**Scope**: approve_hook.sh (or CLAUDE.md docs), new: `HookManager.swift`

**What**: Write timestamp into flag file; hook checks age and cleans up after 60s.

**Why**: If Claude Code never reads flag (crash/hung process), flag orphaned forever.

**Implementation Order**:
1. Update approve flag file format: JSON with timestamp
   ```json
   {"timestamp": "2026-05-22T10:30:00Z", "agentId": "..."}
   ```
2. In `approveAgent()`: write with timestamp
3. In `HookManager.cleanup()`: scan `/tmp/` for old flag files, remove if >60s old
4. Call cleanup on monitoring start and periodically (every 5 min)

**Testing**: Simulate orphaned flag files, verify cleanup works

---

## Phase 3: Code Quality & Testing

### Goal
Increase test coverage, extract magic numbers, improve documentation.

### 3.1 Extract Magic Numbers to Constants.swift

**Scope**: All source files

**What**: Move all hardcoded values to single `Constants.swift` file.

**Why**: Makes tuning easier (permissionDelay, tailReadSize, etc.) without recompiling.

**Implementation Order**:
1. Create `Constants.swift` with sections:
   - `Timers`: permissionDelay, textIdleDelay, pollInterval, etc.
   - `FileIO`: tailReadSize, staleThreshold, paths
   - `UI`: statusDotSize, animationDuration, panelSize
   - `Paths`: monitoredRoot, flagFilePath, tempDir
2. Replace all magic numbers with `Constants.X`
3. Make tunable via SettingsView in future (for now: build-time const)

**Testing**: Verify all original values preserved

---

### 3.2 Add Comprehensive Unit Tests

**Scope**: Agent_PulseTests/

**What**: Test parseRecord(), state transitions, timer expiry, JSONL decode.

**Why**: Currently empty test suite; can't validate refactoring doesn't break behavior.

**Implementation Order**:
1. **Test Fixtures** (MockData.swift):
   - Sample JSONL strings for each record type
   - Sample agent configurations
   
2. **Parse Tests** (ParseTests.swift):
   - ✓ Decode valid JSONL record
   - ✓ Detect tool_use + extract fields
   - ✓ Match tool_use → tool_result
   - ✓ Handle malformed JSON gracefully
   - ✓ Skip unknown record types

3. **State Tests** (AgentStateTests.swift):
   - ✓ State transition: Idle → Active → NeedsApproval
   - ✓ Timer cancellation on agent removal
   - ✓ Pending approvals added/cleared correctly

4. **Monitoring Tests** (ClaudeLogMonitorTests.swift):
   - ✓ Directory scan detects new JSONL files
   - ✓ File offset tracking (no re-parsing)
   - ✓ Agent grouping by parent directory
   - ✓ Cleanup invalidates all timers

5. **Simulator Tests** (SimulatorTests.swift):
   - ✓ Playback speed: lines fed at correct rate
   - ✓ Cleanup removes temp directory

**Coverage Goal**: >75% for parsing, state machine, monitoring core

**Testing**: Run via Xcode: ⌘U

---

### 3.3 Fix JSONL Folder Parsing Fragility

**Scope**: ClaudeLogMonitor.swift:116

**What**: Replace string split logic with `URL.pathComponents`.

**Why**: Current `-` split breaks for folder names containing dashes.

**Implementation Order**:
1. Current: `let parts = folderPath.split(separator: "-")`
2. New: `let components = URL(fileURLWithPath: folderPath).pathComponents`
3. Extract project name as `components.last` (last path component)
4. Handle edge cases (empty path, root, etc.)

**Testing**: Test with paths containing dashes, dots, underscores

---

### 3.4 Debug Logging with #if DEBUG

**Scope**: All source files

**What**: Wrap all `print()` with `#if DEBUG` or use `os.Logger` levels.

**Why**: Debug output visible in logs even when not needed; OS logging respects log level.

**Implementation Order**:
1. Replace all `print(...)` with either:
   - `PulseLogger.debug(...)` (wrapped in #if DEBUG internally)
   - Or: `#if DEBUG print(...) #endif`
2. Use `os.Logger` categories: "Monitoring", "Parse", "Terminal", "UI"
3. Build Release → verify no debug noise in system logs

**Testing**: Build Release, check Console.app is clean

---

### 3.5 Update Documentation

**Scope**: .knowledge/ files, README.md, code comments

**What**: Keep architecture modules in sync with refactoring; add "WHY" comments for non-obvious code.

**Why**: Knowledge base is source of truth; outdated docs mislead future developers.

**Implementation Order**:
1. Update `architecture-decisions.md` to add new decisions:
   - "Actor-based state management for thread safety"
   - "Codable structs for type-safe JSONL parsing"
   - "Centralized observability with PulseLogger"
2. Update `core-components.md` for new components: StatusDotView, CommandPreviewView, etc.
3. Update `development-guide.md`: add "Running Tests" section
4. Add comments in code where WHY is non-obvious (e.g., why specific timer delay, why defer is needed)

**Testing**: Verify no stale references in .knowledge/

---

## Implementation Order

### Week 1 (Foundation)
- 1.1: Thread-safe state (highest impact)
- 1.2: Codable parsing (catches bugs early)
- 1.4: Observability (enables debugging)

### Week 2 (Robustness)
- 1.3: Timer cleanup (prevents leaks)
- 3.1: Extract constants (quick win, enables future tuning)
- 3.3: Fix folder parsing (low risk, high impact fix)

### Week 3 (UX)
- 2.1: Shared UI components (foundation for polish)
- 2.2: Command truncation fix
- 2.3: Playback speed UI

### Week 4 (Quality)
- 3.2: Unit tests (validates 1.1–3.3)
- 3.4: Debug logging cleanup
- 3.5: Documentation sync

### Follow-up (Lower Priority)
- 2.4: Critical notifications entitlement
- 2.5: Hook auto-cleanup
- SettingsView for constant tuning (future)

---

## Success Criteria

✅ All timers properly invalidated (no leaks)
✅ JSONL parsing errors logged (not silent)
✅ Thread-safe state mutations (no races)
✅ Unit test suite >75% coverage on core logic
✅ No magic numbers in source code
✅ Structured logging to system logger
✅ UI components shared (no duplication)
✅ Long commands visible in approval UI
✅ Documentation in sync with implementation
✅ All tests pass (CI/CD ready)

---

## Risk Mitigation

| Risk | Mitigation |
|------|-----------|
| Refactoring breaks existing features | Comprehensive unit tests + manual testing with real agent |
| Thread-safety changes introduce deadlocks | Test at 4.0x simulator speed; monitor with Instruments (Thread Sanitizer) |
| JSONL parsing more strict, rejects valid logs | Codable errors logged; test with variety of JSONL files |
| Timer changes lose approval requests | Test approval flow with delays; verify flag files written |

---

## Rollback Plan

Each phase is independently reversible:
- **Phase 1**: Git stash, merge before Phase 2 starts
- **Phase 2**: Revert UI changes, keep Phase 1 code
- **Phase 3**: Tests + docs don't affect runtime; safe to keep even if Phase 1/2 reverted

All commits atomic with clear messages referencing this plan.

---

## Notes for User

This plan is backed by:
- 15 enhancements identified in prior review (memory dated 2026-03-31)
- 20 architectural decisions already documented
- Hard gates from CLAUDE.md (plan before code, observability, knowledge tools)

Start with Phase 1 **Foundation** — it removes technical debt blocking future improvements. Phases 2–3 can be done in parallel or in any order once foundation is stable.

Questions? Ask before Phase 1 Week 2. Implementation will follow this plan exactly, with atomic commits per task.
