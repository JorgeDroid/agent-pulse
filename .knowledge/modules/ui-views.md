---
module: ui-views
updated: 2026-05-23
files: ["Agent Monitor/Agent Pulse/**View.swift","Agent Monitor/Agent Pulse/ContentView.swift","Agent Monitor/Agent Pulse/Theme/**","Agent Monitor/Agent Pulse/Agent_PulseApp.swift"]
---

# UI Views & Components

> All visible surfaces shipped on the holistic redesign per [[010-ui-redesign-glass-tokens]] as of 2026-05-23. Token palette: `PulseColor` (mint streaming, amber approval, slate idle), `PulseFont` (Inter + JetBrains Mono variable), `PulseSpacing/Radius/Motion`. Glass panels via `.glassPanel(.primary|.nested|.hoverWash)`. Breathing pulse via `.breathing()`. See [[design-system]] for the token catalog.

## Scenes (Agent_PulseApp.swift)

The app exposes **three windows + one menu bar dropdown**, all sharing the same observable state objects (`accessManager`, `logMonitor`, `simulator`, `floatingManager`).

| Scene | ID | Default size | Shortcut | Content |
|---|---|---|---|---|
| Terminal Window | `terminal` | 800×500 | `⇧⌘T` | `TerminalWindowView` — tabbed embedded SwiftTerm |
| Dashboard | `dashboard` | 480×640 | `⌘D` | `ContentView` — full agent list + recent sessions |
| Floating widget | (NSPanel) | 280×auto | auto-shown on launch | `FloatingAgentView` — always-on-top HUD |
| Menu bar extra | — | dropdown | — | `MenuBarMenuView` |

`Agent_PulseApp.init()` calls `FontRegistrar.registerBundledFonts()` so Inter + JetBrains Mono resolve before the first view loads.

### Menu bar icon (dynamic)
- `exclamationmark.circle.fill` — any agent `.needsApproval`
- `waveform.path.ecg` — any agent `.active`
- `waveform.path` — idle / no agents

## Floating widget (FloatingWindowManager.swift)

Always-on-top compact HUD, 280pt wide. Top-right of main screen on launch. Visible across Spaces.

### Outer container
- `.glassPanel(.primary)` — material + glass-1 tint + 0.5px hairline + layered shadow.
- `.overlay(RoundedRectangle.strokeBorder(PulseColor.approval.opacity(0.5)))` when an approval card is showing; transparent otherwise (hairline shows through). Animated with `PulseMotion.ease`.
- `.animation(PulseMotion.snap, value: selectedApprovalAgentId)` on insertion.

### Header
- `waveform.path.ecg` icon — switches between `PulseColor.streaming` (any non-idle agent) and `PulseColor.text3` (all idle), with `.breathing()` on the mint state.
- Title in `PulseFont.h2`.
- Terminal-window button in `PulseColor.text3`.

### Content states (mutually exclusive)
1. **Approval selected** → `CompactApprovalCard` inline, replaces the list (see below).
2. **No access** → `OnboardingView`.
3. **No agents AND no recent sessions** → moon icon + "No Agents" in `PulseColor.text3`.
4. **Default** → `ScrollView` with `AgentOverlayRow` per agent + optional `RecentSessionsView` underneath.

### TEST MODE pill
Bottom of widget when `simulator.isTesting`. Rendered in `PulseColor.quiet.opacity(0.6)` (informational, not alarm). `PulseFont.meta` (JetBrains Mono).

### AgentOverlayRow
Per-agent line. Dot uses `PulseColor.streaming/idle/approval`, animated with `.breathing()` when non-idle. Name in `PulseFont.body`. Trailing detail:
- `controlMode == .watching` → "Watching" in `PulseFont.small`, `PulseColor.text4`, italic.
- `status == .needsApproval` → `exclamationmark.triangle.fill` in `PulseColor.approval`.
- `status == .active` with `currentActionText` → action text in `PulseFont.small` / `text3`.
- Else → status name in `PulseFont.small` / `text3`.

Hover wash: `PulseColor.glass3` background on hover, animated with `PulseMotion.easeFast`.

### CompactApprovalCard (inline in widget)
Renders when the user taps a `.needsApproval` agent or when `logMonitor.agentNeedingApproval` fires.

- Padding `PulseSpacing.s3`, spacing `PulseSpacing.s2` between rows.
- Header: amber dot with `.breathing()` + agent name in `PulseFont.h2` + dismiss `xmark`.
- Tool row: SF Symbol + tool name in `PulseColor.approval` + truncated description.
- Command preview (if available): `PulseFont.code` on `PulseColor.glass2`, max 54pt height.
- File path pill (alternate to command preview): `PulseColor.streaming` (mint) tint on 10% bg.
- **Option buttons**:
  - ≤2 options → `HStack` with `lineLimit(2)` + `minimumScaleFactor(0.85)`.
  - 3+ options → `VStack` with `lineLimit(3)`.
  - Default option (marked `❯` in the prompt) → `PulseButton(.primary)`.
  - Other options → `PulseButton(.secondary)`.
- **Keyboard nav** (focusable container):
  - `↑/↓` cycles focus through options (`@FocusState` bound to option id).
  - `Return` invokes the focused option (or `onApprove()` when no options).
  - `Escape` dismisses.
- VoiceOver: each option button has `accessibilityLabel("Option N: <label>. Default selection." if isDefault)` + `accessibilityHint` + `.isButton` trait.

## Dashboard window (ContentView.swift)

`⌘D` from anywhere in the app. 480×640 default, resizable (`minWidth: 300, maxWidth: .infinity`).

### Layout (top to bottom)
- `HeaderView`: title `PulseFont.h1` + filter / test-mode / pin / quit buttons in `PulseColor` tints (streaming, error, approval, text3 respectively).
- Source-filter strip: glass-3 background, `SourceFilterMenu` chip.
- TEST MODE ACTIVE banner: `PulseColor.quiet` info color.
- Content:
  - No access → triangle in `PulseColor.approval` + "~/.claude not found".
  - Empty → `EmptyStateView` (moon icon + "No Active Agents").
  - Else → `AgentListView` + `RecentSessionsView`.
- Terminal tab bar + embedded terminal at bottom (when tabs exist).

### AgentListView row
- `StatusDotView` + project name (`PulseFont.body`) + status/action sub-line + source icon + Watching tag + approval triangle.
- Tap → opens terminal for agent; if `.needsApproval`, also opens `ApprovalDetailView` as `.sheet`.

### ApprovalDetailView (sheet)
Full-window modal opened from the Dashboard's agent list. Wraps content in `.glassPanel(.nested)`. Same keyboard nav + VoiceOver labels as `CompactApprovalCard`.
- Header in `PulseFont.h1` + amber dot with `.breathing()` + "Approval Required" sub-label in `PulseColor.approval`.
- Command preview block with bash-syntax highlighter (`highlighted()`) using tool-palette orange for bash keywords and `PulseColor.streaming` for paths.
- File path pill in `PulseColor.streaming`.
- Action buttons: default `.pulse(.primary)`, others `.pulse(.secondary)`, dismiss `.pulse(.ghost)`.
- Hint line: "Sends your choice directly to the terminal. ↑/↓ to focus, Enter to send, Esc to dismiss."

### RecentSessionsView / RecentSessionRow
Collapsible "Recientes (N)" section. Glass-3 row backgrounds. Mint `play.circle.fill` to reopen terminal in that project.

## Terminal Window (TerminalWindowView.swift)

`⇧⌘T`. 800×500 default, resizable.

### No tabs (empty state)
- Optional recent-sessions list at top (glass-3 row backgrounds, max 220pt).
- Center: 52pt `terminal` SF Symbol in `PulseColor.text4`, `"No Terminal Sessions"` in `PulseFont.display`, subtitle in `PulseFont.body`.
- "New Terminal" `PulseButton(.primary)` with `⌘T` shortcut.

### With tabs
- `TerminalTabBar` across the top — tab text in `PulseFont.meta` (JetBrains Mono). Active tab: `PulseColor.glass3` fill + 2px `PulseColor.streaming` underline. Hover wash on inactive. Status dot per tab using `StatusDotView` palette. `+` button on the right.
- `NativeTerminalView(launcher:)` filling the rest with `.id(activeId)` so SwiftUI creates a fresh NSView per tab (see [[006-terminallauncher-owns-nsview]]).

### NativeTerminalView
`NSViewRepresentable` wrapping `PulseProcessTerminalView` (subclass of `LocalProcessTerminalView` — see [[009-pulse-process-terminal-view]]). Black background — keep opaque, the terminal needs contrast for code.

## Onboarding (OnboardingView.swift)

Shown inside the floating widget when `~/.claude` access hasn't been granted.

- Hero `waveform.path.ecg` icon in `PulseColor.streaming`, `.breathing()`.
- Title `PulseFont.h1`. Subtitle `PulseFont.small` / `text3`.
- Three feature rows (eye, bell.badge, lock.shield) with mint icons.
- Folder pill: `PulseFont.code` on `PulseColor.glass2`.
- "~/.claude not found" warning in `PulseColor.approval` (warm urgency).
- "Grant Access" → `PulseButton(.primary)`. "Choose a different folder…" → `PulseButton(.ghost)`.

## Menu Bar Menu (MenuBarMenuView in Agent_PulseApp.swift)

Dropdown from the menu bar icon. macOS Menu API — limited custom styling.

- Summary line (active count, approval count). Approval label in `PulseColor.approval`.
- `Divider`.
- "Open Dashboard" (`⌘D`).
- "Open Terminal Window".
- "Show / Hide Monitor Overlay" toggle.
- "Quit Agent Pulse".

## Theme infrastructure

See [[design-system]] for the token catalog, `Color.adaptive(light:dark:)`, `Color.oklch(...)` helper, and the four custom ViewModifiers + one ButtonStyle that compose every visible surface.

## Decisions referenced
- [[005-claude-resume-real-cwd]] — terminal launch cwd resolution
- [[006-terminallauncher-owns-nsview]] — TerminalLauncher owns the NSView for its lifetime
- [[007-approval-flow-incomplete]] — now resolved (commit `6b37104`)
- [[008-buffer-driven-status]] — live-state machine driving status changes
- [[009-pulse-process-terminal-view]] — SwiftTerm callback subclass
- [[010-ui-redesign-glass-tokens]] — design system (implemented, see commits)
