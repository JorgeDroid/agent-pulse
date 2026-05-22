---
module: development-guide
updated: 2026-05-22
files: ["Agent Monitor/Agent Pulse/**/*.swift", "CLAUDE.md"]
---

# Development Guide

## Project Setup

### Prerequisites
- macOS 12+ (Monterey or later)
- Xcode 14+ with Swift 5.7+
- CocoaPods (for SwiftTerm dependency)

### Dependencies
- **SwiftTerm**: Terminal emulation library
  - Pod-based integration (Swift Package Manager not yet used)
  - Provides LocalProcessTerminalView for shell integration

### Build & Run
```bash
cd "Agent Monitor"
open -a Xcode Agent\ Pulse.xcodeproj
# Or: xcodebuild -scheme "Agent Pulse" -configuration Debug build
```

## File Organization

```
Agent Monitor/
├── Agent Pulse/              # Main app source
│   ├── *.swift              # 15+ view/component files
│   ├── AgentState.swift     # Data models
│   ├── ClaudeLogMonitor.swift    # Core monitoring engine
│   ├── Agent_PulseApp.swift      # @main entry point
│   └── ...
├── Agent PulseTests/        # Unit tests
├── Agent PulseUITests/      # UI integration tests
└── Agent Pulse.xcodeproj    # Xcode project file
```

## Key Files & Responsibilities

| File | Purpose |
|------|---------|
| `Agent_PulseApp.swift` | App lifecycle, window setup, menu bar |
| `ContentView.swift` | Main UI layout, agent list + terminal |
| `ClaudeLogMonitor.swift` | JSONL parsing, state machine, timers |
| `AgentState.swift` | Data models (Agent, PendingApproval) |
| `FloatingWindowManager.swift` | Overlay HUD lifecycle |
| `TerminalLauncher.swift` | Shell process management |
| `FolderAccessManager.swift` | Folder permissions, UserDefaults |
| `SimulatorManager.swift` | Test mode file replay |
| `*View.swift` | UI components (HeaderView, AgentListView, etc.) |

## Development Workflow

### Adding a New Tool Type
1. **Recognize tool in parseRecord()**:
   ```swift
   if let toolName = block["name"] as? String {
       // Already captured in pendingApprovals
   }
   ```

2. **Add formatting in formatTool()**:
   ```swift
   case "MyNewTool":
       let input = input["myParam"] as? String ?? ""
       return "Doing something with \(input)"
   ```

3. **Add icon mapping in ApprovalDetailView**:
   ```swift
   func iconFor(_ toolName: String) -> String {
       case "MyNewTool": return "hammer"
       // ...
   }
   ```

4. **Determine if foreground (approval-blocking) tool**:
   - Edit formatTool() logic and/or
   - Update exemptTools list in parseRecord()

### Adding a UI Component
1. Create new file: `MyComponentView.swift`
2. Define `struct MyComponentView: View { var body: some View { ... } }`
3. Add @EnvironmentObject dependencies if needed
4. Reference in parent view
5. Use `#Preview { MyComponentView() }` for canvas preview

### Modifying State Flow
1. Update Agent model (AgentState.swift)
2. Update parseRecord() to track new field
3. Add computed properties for UI access
4. Update views to display new field
5. Test in test mode with tailored JSONL file

### Adding Terminal Features
1. Terminal display: modify NativeTerminalView/TerminalView.swift
2. Tab management: modify TerminalTabBar.swift
3. Launcher behavior: modify TerminalLauncher.swift
4. Menu/shortcuts: modify Agent_PulseApp.swift

### Testing New Features
1. **Unit tests**: Add to Agent PulseTests/
2. **UI tests**: Add to Agent PulseUITests/
3. **Manual test via Simulator**:
   - Start test mode
   - Load JSONL file with desired scenario
   - Adjust playback speed to debug
4. **Real agent test**:
   - Run Claude Code in another terminal
   - Watch Agent Pulse pick up activity

## Common Debugging Tasks

### JSONL Parsing Issues
1. Enable debug prints in parseRecord()
2. Load test JSONL file in simulator
3. Check log output for parse failures
4. Inspect rawInput in ApprovalDetailView

### Timer Not Firing
1. Check timer is created (permissionTimers[agentId])
2. Verify [weak self] closure captures correctly
3. Check DispatchQueue.main.async for state updates
4. Test with real agent or simulator on slow speed

### UI Not Updating
1. Verify @Published property is modified
2. Check @EnvironmentObject is injected
3. Ensure state change happens on main thread
4. Test with live agent activity or simulator

### Terminal Not Launching
1. Verify TerminalLauncher.startProcess() called
2. Check shell path (ProcessInfo.environment["SHELL"])
3. Verify working directory URL is valid
4. Check process delegate methods (sizeChanged, processTerminated)

### Floating Window Not Showing
1. Verify FloatingWindowManager.show() called
2. Check FloatingPanel is added to NSApp.windows
3. Verify content view (FloatingAgentView) renders
4. Check screen visibleFrame for position calculation

## Performance Tips

### Reduce Polling Frequency
```swift
// In ClaudeLogMonitor.startMonitoring()
pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, ...) // slower
```

### Optimize JSONL Parsing
- Skip files that haven't changed (track modification date)
- Use offset-based reading only
- Batch updates if many agents

### Memory Management
- Ensure timers are invalidated in stopMonitoring()
- Close FileHandles in try/finally
- Remove @StateObject references when done
- Monitor Debug → Gauges → Memory in Xcode

## Releases & Versioning

### Version Format
- Semantic: Major.Minor.Patch (e.g., 1.1.0)
- Beta builds: 1.1.0-beta.1
- Track in Info.plist: CFBundleShortVersionString

### Build Steps
1. Update version in Xcode project settings
2. Test on macOS 12+ (compatibility)
3. Create archive: Xcode → Product → Archive
4. Notarize or sign for distribution
5. Tag git commit with version

## Continuous Improvement

### Testing Coverage Goals
- Unit: parseRecord(), formatTool(), state transitions
- Integration: full monitoring loop (file → agent update → UI)
- UI: approval flow, terminal tabs, floating panel

### Code Review Checklist
- [ ] No force unwraps (!) unless guaranteed safe
- [ ] All timers have cancellation paths
- [ ] Main thread updates only on main queue
- [ ] Memory cycles avoided (weak self in closures)
- [ ] Strings extracted to constants (no magic text)
- [ ] Comments explain "why", not "what"

### Documentation
- Keep CLAUDE.md in sync with development status
- Update architecture decisions if behavior changes
- Document new tool type handling with examples
- Maintain README with feature list and setup instructions

## Troubleshooting

### App Crashes on Launch
- Check Info.plist keys (CFBundleIdentifier, etc.)
- Verify CocoaPods build phase in Xcode
- Check console output for missing file errors

### Permission Denied Errors
- Verify ~/.claude exists or user grants access
- Check CLAUDE.md for required macOS permissions
- Use `ls -la ~/.claude` to verify folder exists

### Test Mode Hangs
- Check FileHandle isn't deadlocked
- Verify temp directory cleanup on cancel
- Check simulator timer isn't blocking main thread

### UI Freezes During Large Log Loads
- Reduce JSONL file size for testing
- Implement batch processing of lines
- Consider async JSONL parsing on background queue

## Resources

### External Documentation
- SwiftUI: [developer.apple.com/tutorials/swiftui](https://developer.apple.com/tutorials/swiftui)
- Combine: [WWDC 2019 - Combine](https://developer.apple.com/videos/play/wwdc2019/722/)
- AppKit: [NSWindow, NSPanel docs](https://developer.apple.com/documentation/appkit/nswindow)

### Team Resources
- Architecture decisions: see architecture-decisions.md
- Code patterns: see patterns-conventions.md
- Component reference: see core-components.md
