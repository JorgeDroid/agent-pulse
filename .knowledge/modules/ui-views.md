---
module: ui-views
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**View.swift", "Agent Monitor/Agent Pulse/ContentView.swift"]
---

# UI Views & Components

## Main Application (Agent_PulseApp.swift)

Entry point defining two Scenes:

### Terminal Window
- **ID**: "terminal"
- **Default size**: 800×500
- **Content**: TerminalWindowView
- **Environment**: accessManager, logMonitor, simulator, floatingManager injected
- **Keyboard shortcuts**:
  - ⌘T: New Terminal
  - ⇧⌘T: Open Terminal Window
- **Lifecycle**:
  - onAppear: Request notification permission, start monitoring
  - onChange(monitoredFolderURL): Restart monitoring if changed
  - onChange(testFolderURL): Restart monitoring in test mode

### Menu Bar Extra
- **Icon**: Dynamic based on agent status
  - Red (exclamation.circle.fill): Needs approval
  - Green (waveform.path.ecg): Active agents
  - Blue (waveform.path): Idle/no agents
- **Content**: MenuBarMenuView

## Main Content (ContentView.swift)

Central UI combining agent list + terminal:

### Layout
- HeaderView (top controls)
- TEST MODE banner (if simulator.isTesting)
- Main content area:
  - If no access: empty state prompting for permission
  - If agents empty: EmptyStateView
  - Else: AgentListView
- TerminalTabBar (if tabs exist)
- NativeTerminalView (if tabs exist)

### HeaderView Controls
- Title: "Agent Pulse"
- Filter button: Toggle "showActiveOnly" (only non-idle agents)
- Playback speed display: "1.0x", "2.0x" (test mode only)
- Test mode toggle: Blue play → Red stop
- Pin button: Show/hide floating overlay
- Exit button: Quit app

### Agent List (AgentListView)
- List of agents sorted by lastUpdate
- Each row shows:
  - StatusDot (animated pulse)
  - Agent name + current action text
  - Orange exclamation if needs approval
- Tap opens terminal + shows detail view if approval needed

### Status Dot Animation
- **.active**: Green, 1.0s pulse
- **.idle**: Blue faded, no pulse
- **.needsApproval**: Red, 0.6s urgent pulse
- Halo + glow effect when active/approval

### Empty State
- Moon icon + "No Active Agents" text

## Terminal Window (TerminalWindowView.swift)

Full terminal window layout:

### No Sessions
- Placeholder: "No Terminal Sessions"
- Button: New Terminal (⌘T)

### With Sessions
- TerminalTabBar (top)
- Divider
- NativeTerminalView (black background, fills rest)

## Terminal UI (TerminalTabBar.swift, TerminalView.swift)

### Tab Bar
- Horizontal scroll of TerminalTabButton(s)
- "+" button for new terminal
- Height: 38pt
- Material: ultraThin

### Tab Button
- Agent/shell icon (dot if has status, terminal icon if standalone)
- Display name
- X close button
- Active tab: blue highlight + border
- Inactive: faded

### Native Terminal (NativeTerminalView)
- NSViewRepresentable wrapping SwiftTerm's LocalProcessTerminalView
- Coordinator implements TerminalViewDelegate and LocalProcessTerminalViewDelegate
- Handles resize, clipboard, process termination
- Black background (Color.black)
- **Does not create the NSView itself** — calls `launcher.makeOrReuseView(processDelegate:)` so the `TerminalLauncher` owns the view across SwiftUI rebuilds. See [[006-terminallauncher-owns-nsview]] for the lifecycle rationale.
- Rendered with `.id(activeTerminalTabId)` in `TerminalWindowView` so each tab gets the right NSView reattached on switch.

### Terminal launch cwd resolution
`openTerminal(for:in:)` and `openTerminalForRecentSession(_:)` both launch in the project's **real cwd** (e.g. `/Users/leo/Documents/cody/agent-monitor`), not the `~/.claude/projects/<encoded>` storage dir. The cwd is read from the JSONL transcript via `readSessionCwd(from:)`. Required so `claude --resume <id>` works in the launched terminal — see [[005-claude-resume-real-cwd]].

## Floating Overlay (FloatingWindowManager.swift, FloatingAgentView.swift)

Always-on-top compact HUD (280pt wide):

### Header
- Icon: waveform.path.ecg
- Title: "Agent Pulse"
- Terminal button: Open main window

### Content Areas (with transitions)

**No Access**: OnboardingView (detailed below)

**Empty**: "No Agents" + moon icon

**Approval Active**: CompactApprovalCard (inline, replaces list)
- Agent name + red dot
- Tool badge (Bash, Edit, etc.) + one-liner description
- Code preview (if Bash) or file pill (if Edit/Write/Read)
- Approve + Dismiss buttons

**Normal**: Scrollable agent list
- AgentOverlayRow per agent
- Tappable (opens terminal or shows approval)

**Test Mode**: Blue "TEST MODE" indicator

### Visual
- Vibrancy effect (underWindowBackground material)
- Rounded corners (12pt)
- Shadow (12pt blur)
- 280×240 nominal (auto-size with content)
- Top-right corner of main screen

## Overlay Rows (AgentOverlayRow)

Compact single-line display:
- Pulsing status dot (7pt)
- Agent name (truncated)
- Status/action text (right-aligned)
  - If approval: orange exclamation
  - If active: action text (truncated)
  - Else: status name

## Approval Details (ApprovalDetailView.swift)

Full-screen modal sheet showing:

### Header
- Red dot + agent name
- X dismiss button

### Tool Details
- Tool icon + name badge (orange)
- Description (3 lines max)

### Preview
**For Bash/commands**:
- "Command Preview" label
- Code in monospace (8pt), green highlight
- Max height: 120pt

**For Edit/Write/Read**:
- File path pill (green background)
- Monospaced font, truncate middle

### Buttons
- Approve (green, checkmark icon)
- Dismiss (secondary)

### Footer
- Helper text: "Approve writes a flag file that Claude Code Hooks can read."

## Compact Approval Card (FloatingPanel context)

Inline version fitting 280pt width:

### Row 1
- Red dot + agent name (12pt bold)
- X dismiss button

### Row 2
- Tool badge (orange, 11pt) + description (one-liner, truncated)

### Row 3
- Code preview (10pt monospace, max 54pt) OR
- File path pill (10pt, green)

### Row 4
- Approve button (green, small)
- Dismiss button (small)

## Onboarding (OnboardingView.swift)

Shown in floating overlay when no access granted:

### Content
- Icon: waveform.path.ecg (large, blue)
- Title: "Agent Pulse"
- Subtitle: "Monitor your Claude Code agents in real time."
- Feature list:
  - 👁 "Live agent activity"
  - 🔔 "Approval alerts"
  - 🔒 "All data stays local"
- Target folder display: `~/.claude` (monospaced pill)
- Error (if missing): Orange warning "~/.claude not found. Install Claude Code first."
- Button: "Grant Access" (green, disabled if missing)
- Secondary: "Choose a different folder…" (plain text)

## Menu Bar Menu (MenuBarMenuView)

Dropdown from menu bar icon:

### Content
- Active agents count (if > 0)
- Approval count in orange (if > 0)
- Divider
- "Open Terminal Window" button
- "Show/Hide Monitor Overlay" toggle
- Divider
- "Quit Agent Pulse" button

### Colors
- Orange if approvals needed
- Blue if agents active
- Secondary text if empty
