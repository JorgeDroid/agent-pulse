# Agent Monitor

A lightweight, native macOS Menu Bar app that monitors your [Claude Code](https://docs.anthropic.com/en/docs/claude-code) agent sessions in real-time — so you always know what your AI agents are doing without switching windows.

![macOS](https://img.shields.io/badge/macOS-14.0+-blue?logo=apple)
![Swift](https://img.shields.io/badge/Swift-5.9+-orange?logo=swift)
![SwiftUI](https://img.shields.io/badge/SwiftUI-✓-purple)

---

## ✨ Features

### 🔵 Real-Time Agent Status
- **🟢 Active** (pulsing) — Agent is running tools (editing files, executing commands, etc.)
- **🔵 Idle** — Agent finished its turn and is waiting for your next prompt
- **🔴 Needs Approval** (pulsing) — A tool is waiting for your permission

### 📋 Dynamic Sub-Statuses
Instead of just showing "Active", the monitor displays exactly what Claude is doing:
- `Reading main.py`
- `Editing voice_service.py`
- `Running: npm install`
- `Searching codebase`
- `Searching the web`

### 📌 Always-On-Top Floating Window
Pin a minimalist, borderless, translucent widget that floats above all windows. Drag it anywhere — it remembers its position across restarts.

### 🔔 Approval Notifications
When an agent needs permission:
- **macOS system notification** with tool details and sound
- **In-app detail popup** showing the exact command/file
- **⚠️ Warning triangle** icon for quick visual identification

### ✅ Remote Approval (via Claude Code Hooks)
Approve tool usage directly from the Agent Monitor without switching to the terminal. Uses Claude Code's official Hooks system.

### 🎮 Test Mode / Playback
Replay any `.jsonl` log file to test the UI without running Claude. Great for development and demos.

### 🔐 Sandboxed & Secure
Uses macOS Security-Scoped Bookmarks to access only `~/.claude` — no broad home directory permissions required.

---

## 🚀 Getting Started

### Prerequisites
- macOS 14.0+ (Sonoma or later)
- Xcode 15+
- [Claude Code](https://docs.anthropic.com/en/docs/claude-code) installed and configured

### Installation

1. Clone this repository:
   ```bash
   git clone https://github.com/your-username/agent-monitor.git
   cd agent-monitor
   ```

2. Open the Xcode project:
   ```bash
   open "Agent Monitor/Agent Monitor.xcodeproj"
   ```

3. Build and Run (`⌘R`)

4. **First Launch**: Click the `cpu` icon in your menu bar → Click **Grant Access** → Select your `~/.claude` folder (press `⌘⇧G` and paste `~/.claude` if it's hidden)

---

## 🖥️ Usage

### Menu Bar
Click the **CPU icon** in your macOS menu bar to see all active agents. The dropdown shows:
- Agent project names
- Current status with colored dots
- Live tool descriptions

### Floating Window
Click the **📌 Pin** button in the header to spawn a minimalist always-on-top widget. Click it again (📌❌) to dismiss.

### Approval Workflow
When you see a 🔴 red dot with ⚠️:
1. **Click the agent** to see what tool needs approval
2. Review the command/file details
3. Click **Approve** to allow (requires Hook setup) or **Dismiss** to close

### Test Mode
1. Click the **▶️ Play** button in the header
2. Select any `.jsonl` file from a previous Claude session
3. Watch it replay at 0.5s per line with a blue **TEST MODE ACTIVE** banner
4. Click **⏹️ Stop** to return to live monitoring

---

## 🔧 Setting Up Remote Approval

To enable the **Approve** button to actually approve tools in Claude Code:

### Step 1: Copy the hook script
```bash
cp "Agent Monitor/Agent Monitor/Resources/approve_hook.sh" ~/.claude/approve_hook.sh
chmod +x ~/.claude/approve_hook.sh
```

### Step 2: Edit Claude Code settings
Add this to `~/.claude/settings.json`:
```json
{
  "hooks": {
    "preToolUse": [{
      "matcher": "",
      "hooks": [{
        "type": "command",
        "command": "~/.claude/approve_hook.sh"
      }]
    }]
  }
}
```

### How It Works
1. Agent Monitor detects a tool waiting for approval (7s timeout)
2. You click **Approve** in the popup
3. The app writes a flag file to `/tmp/claude-agent-monitor/approve.flag`
4. Claude Code's hook script reads the flag and approves the tool
5. The flag is deleted after use

> ⚠️ **Note**: The hook-based approval is experimental. Always review tool details before approving.

---

## 📁 Project Structure

```
Agent Monitor/
├── Agent_MonitorApp.swift       # App entry point, state ownership
├── ContentView.swift            # Menu bar UI (header, agent list, status dots)
├── ClaudeLogMonitor.swift       # Core engine: JSONL parsing, file watching, timers
├── AgentState.swift             # Data models (Agent, AgentStatus, PendingApproval)
├── FolderAccessManager.swift    # Sandbox security-scoped bookmark management
├── FloatingPanel.swift          # Custom NSPanel (borderless, always-on-top)
├── FloatingWindowManager.swift  # Floating window lifecycle + compact view
├── ApprovalDetailView.swift     # Approval popup with tool details
├── SimulatorManager.swift       # Test mode: JSONL playback simulator
└── Resources/
    └── approve_hook.sh          # Claude Code Hook script for remote approval
```

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────┐
│           Agent_MonitorApp                  │
│  @StateObject: accessManager, logMonitor,   │
│                simulator, floatingManager   │
│                                             │
│  ┌──────────────┐   ┌───────────────────┐   │
│  │  MenuBarExtra │   │  FloatingPanel    │   │
│  │  (ContentView)│   │  (FloatingAgent)  │   │
│  │              │   │                   │   │
│  │ @Environment │   │ @Environment      │   │
│  │   Objects    │   │   Objects         │   │
│  └──────────────┘   └───────────────────┘   │
│                                             │
│         ┌──────────────────────┐            │
│         │  ClaudeLogMonitor    │            │
│         │  - File polling (1s) │            │
│         │  - JSONL parsing     │            │
│         │  - Permission timers │            │
│         │  - Notifications     │            │
│         └──────────────────────┘            │
└─────────────────────────────────────────────┘
```

**State is owned at the App level** and injected via `@EnvironmentObject`. Both the Menu Bar and Floating Window share the same `ClaudeLogMonitor` — no duplicate timers or file access.

---

## ⚙️ How Detection Works

| Event | Detection Method |
|-------|-----------------|
| **Active** | `assistant` record with `tool_use` blocks in JSONL |
| **Idle** | `system` record with `subtype: turn_duration`, or 5s text idle timer |
| **Needs Approval** | Tool running for 7+ seconds without a `tool_result` response |
| **Tool Name** | Extracted from `tool_use.name` field (Bash, Edit, Read, Write, etc.) |
| **Command/File** | Extracted from `tool_use.input` field |

### Warm Start
On launch, the app reads the **last ~8KB** of each recently-modified (< 5 min) JSONL file to catch up on current agent state. This means if Claude is already waiting for approval when you start the app, it'll show up immediately.

---

## 📝 License

MIT

---

