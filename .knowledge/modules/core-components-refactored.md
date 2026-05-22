---
module: core-components
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**/*.swift"]
---

# Core Components (Refactored v1.2)

## Reusable UI Components

### StatusDotView (NEW - Phase 2.1)
Animated status indicator with pulsing halo effect:
- `status`: AgentStatus enum (active, idle, needsApproval)
- Color mapping: green (active), blue (idle), red (approval)
- Pulse animation: 1.0s (active), 0.6s (approval), none (idle)
- Uses Constants.UI for sizing (statusDotSize=12, haloSize=24)
- Replaces inline StatusDot code duplication

### ToolIconView (NEW - Phase 2.1)
Single source of truth for tool icon + color mapping:
- Supports 10+ tools: Bash, Edit, Write, Read, Glob, Grep, WebFetch, WebSearch, Task, Agent, AskUserQuestion, NotebookEdit, Explore
- Returns (iconName, iconColor) tuple
- Color-coded by tool category: terminal (blue), file (orange), read (green), search (purple), web (red), etc.
- 20×20 frame with cornerRadius=4

### CommandPreviewView (NEW - Phase 2.1)
Improved command preview with copy-to-clipboard:
- Horizontal ScrollView for long commands
- Monospace font, green text on dark background
- Copy button → NSPasteboard
- Max height configurable (120pt default)

### ApprovalDetailView (UPDATED - Phase 2.2)
Enhanced with command expand/collapse:
- `@State private var isCommandExpanded`: toggle state
- Dynamic maxHeight: collapsed 120pt, expanded 300pt
- "Show More" / "Hide" button with chevron
- Copy button for command preview
- Uses CommandPreviewView for improved UX

---

## State & Parsing (Refactored Phase 1)

### JSONLModels.swift (NEW)
Type-safe Codable structs replacing dictionary force-casting:

**JSONLRecord**
- type: String ("assistant", "user", "system")
- content: [AnyCodable] (flexible JSON array)
- turn_duration: Int (milliseconds)

**ToolUse**
- id: String (unique tool_use ID)
- name: String (tool name)
- input: AnyCodable (tool parameters)

**ToolResult**
- tool_use_id: String (matching tool_use.id)
- content: AnyCodable (tool output)

**AnyCodable** (enum)
- Recursive JSON handling: null, bool, int, double, string, array, dictionary
- Properties: asString, asDictionary, asArray for safe unwrapping
- Replaces [String: Any] force-casting

### StateManager (NEW - Phase 1.1)
Swift Concurrency actor protecting shared state:
- Thread-safe dictionary access: agentMap, fileOffsets
- Timer management methods (create, cancel, cleanup)
- Methods marked async (enforces correct call patterns)
- Prevents race conditions at compile time

### Constants.swift (NEW - Phase 3.1)
Centralized configuration:
- Timers: permissionDelay=5s, textIdleDelay=5s, pollInterval=1s
- FileIO: tailReadSize=8KB, staleThreshold=5min
- UI: window dimensions (300×400/600), animation durations (1.0s/0.6s)
- Paths: ~/.claude/projects, /tmp/claude-agent-monitor
- Logging: subsystem, debug flags
- Simulator: speeds [0.5x, 1.0x, 2.0x, 4.0x], baseDelay=0.5s

---

## Observability (NEW - Phase 1.4)

### Observability.swift
Structured logging infrastructure:

**PulseLogger**
- Static methods: debug(), info(), warning(), error()
- Categories: monitoring, parse, state, terminal, ui, error
- Wraps os.Logger (system Console.app)
- debug() wrapped in #if DEBUG

**PulseMetrics**
- Counters: increment("key", by:)
- Timers: recordTimer("key", duration:)
- Gauges: setGauge("key", value:)
- Thread-safe with NSLock
- snapshot() → [String: Any]

**PulseTrace**
- Span tracking: startSpan(), endSpan()
- Latency measurement
- Future: CloudKit integration

---

## Logging & Cleanup (Phase 3.4-3.5)

### Debug Logging (Phase 3.4)
- Replaced all print() with PulseLogger
- Debug-level logs wrapped in #if DEBUG
- Error logs visible in Release builds
- SimulatorManager, TerminalView updated

### Hook Cleanup (Phase 2.5)
- approveAgent() writes JSON flag with ISO8601 timestamp
- cleanupOldFlagFiles() removes >60s old flags
- Runs on startup + every 5 minutes (cleanup timer)
- Prevents orphaned flags from stale sessions

---

## Enhanced Monitoring

### Folder Parsing (Phase 3.3)
- Replaced string split("-") with URL.pathComponents
- Works with project names containing dashes
- Robust to path variations
- Example: "/Users/leo/cody/my-project-name" → "my-project-name"

### Playback Speed UI (Phase 2.3)
- Menu selector: [0.5x, 1.0x, 2.0x, 4.0x]
- Checkmark indicator of current speed
- setPlaybackSpeed() method in SimulatorManager
- Visible only during test mode
