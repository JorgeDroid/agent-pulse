import SwiftUI

struct ContentView: View {
    @EnvironmentObject var accessManager: FolderAccessManager
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var simulator: SimulatorManager
    @EnvironmentObject var floatingManager: FloatingWindowManager
    @State private var selectedApprovalAgent: Agent? = nil
    @State private var showActiveOnly: Bool = false
    @State private var selectedSourceFilter: AgentSource? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HeaderView(
                    canReset: accessManager.hasAccess,
                    isTesting: simulator.isTesting,
                    isPinned: floatingManager.isFloating,
                    onReset: resetAccess,
                    onToggleTestMode: toggleTestMode,
                    onTogglePin: togglePin,
                    showActiveOnly: $showActiveOnly,
                    playbackSpeed: simulator.playbackSpeed,
                    onToggleSpeed: { simulator.cycleSpeed() }
                )

                if accessManager.hasAccess {
                    HStack(spacing: 8) {
                        Text(selectedSourceFilter?.displayName ?? "All Sources")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        SourceFilterMenu(selectedSourceFilter: $selectedSourceFilter)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 4)
                    .background(Color(NSColor.controlBackgroundColor))
                }
            }

            if simulator.isTesting {
                Text("TEST MODE ACTIVE")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(Color.blue)
            }
            
            if !accessManager.hasAccess {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 30))
                        .foregroundColor(.secondary)
                    Text("~/.claude not found")
                        .foregroundColor(.secondary)
                        .font(.subheadline)
                    Spacer()
                }
            } else {
                let filtered = logMonitor.agents
                    .filter { !showActiveOnly || $0.status != .idle }
                    .filter { selectedSourceFilter == nil || $0.source == selectedSourceFilter }

                if filtered.isEmpty {
                    EmptyStateView()
                } else {
                    AgentListView(agents: filtered, onAgentTap: { agent in
                        if agent.status == .needsApproval {
                            selectedApprovalAgent = agent
                        }

                        // Open terminal for this agent
                        if let url = accessManager.monitoredFolderURL {
                            logMonitor.openTerminal(for: agent, in: url)
                        }
                    })
                }
                RecentSessionsView()
            }
            
            if !logMonitor.terminalTabs.isEmpty {
                Divider()
                TerminalTabBar(
                    tabs: logMonitor.terminalTabs,
                    agents: logMonitor.agents,
                    activeTabId: $logMonitor.activeTerminalTabId,
                    onCloseTab: { id in logMonitor.closeTerminal(for: id) },
                    onNewTab: { logMonitor.openNewTerminal() }
                )
                
                if let activeId = logMonitor.activeTerminalTabId,
                   let launcher = logMonitor.getLauncher(for: activeId) {
                    NativeTerminalView(launcher: launcher)
                        .frame(height: Constants.UI.terminalPanelHeight)
                        .background(Color.black)
                }
            }
        }
        .frame(width: Constants.UI.mainWindowWidth, height: logMonitor.terminalTabs.isEmpty ? Constants.UI.mainWindowHeightCollapsed : Constants.UI.mainWindowHeightExpanded)
        .onChange(of: accessManager.monitoredFolderURL) { _, newURL in
            if !simulator.isTesting, let url = newURL {
                logMonitor.startMonitoring(in: url)
            }
        }
        .onChange(of: simulator.testFolderURL) { _, newURL in
            if let testURL = newURL {
                logMonitor.startMonitoring(in: testURL)
            }
        }
        .onAppear {
            logMonitor.requestNotificationPermission()
            if let url = accessManager.monitoredFolderURL {
                logMonitor.startMonitoring(in: url)
            }
        }
        .sheet(item: $selectedApprovalAgent) { agent in
            ApprovalDetailView(
                agent: agent,
                onApprove: {
                    logMonitor.approveAgent(agent.id)
                    selectedApprovalAgent = nil
                },
                onSelectOption: { option in
                    logMonitor.sendApprovalOption(option, for: agent.id)
                    selectedApprovalAgent = nil
                },
                onDismiss: {
                    selectedApprovalAgent = nil
                }
            )
        }
        .onChange(of: logMonitor.agentNeedingApproval) { _, newVal in
            if let agentId = newVal,
               let agent = logMonitor.agents.first(where: { $0.id == agentId }) {
                selectedApprovalAgent = agent
            }
        }
    }
    
    // MARK: - Actions
    
    private func resetAccess() {
        accessManager.clearAccess()
        logMonitor.clear()
    }
    
    private func toggleTestMode() {
        logMonitor.clear()
        if simulator.isTesting {
            simulator.stopTestMode()
            if let url = accessManager.monitoredFolderURL {
                logMonitor.startMonitoring(in: url)
            }
        } else {
            simulator.startTestMode()
        }
    }
    
    private func togglePin() {
        floatingManager.toggle(
            accessManager: accessManager,
            logMonitor: logMonitor,
            simulator: simulator
        )
    }
}

struct HeaderView: View {
    let canReset: Bool
    let isTesting: Bool
    let isPinned: Bool
    let onReset: () -> Void
    let onToggleTestMode: () -> Void
    let onTogglePin: () -> Void
    @Binding var showActiveOnly: Bool
    let playbackSpeed: Double
    let onToggleSpeed: () -> Void
    @EnvironmentObject var simulator: SimulatorManager

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Agent Pulse")
                    .font(.system(size: 16, weight: .bold))
                
                Spacer()
                
                if isTesting {
                    Menu {
                        Button(action: { setPlaybackSpeed(0.5) }) {
                            HStack {
                                Text("0.5x")
                                if abs(playbackSpeed - 0.5) < 0.01 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        Button(action: { setPlaybackSpeed(1.0) }) {
                            HStack {
                                Text("1.0x")
                                if abs(playbackSpeed - 1.0) < 0.01 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        Button(action: { setPlaybackSpeed(2.0) }) {
                            HStack {
                                Text("2.0x")
                                if abs(playbackSpeed - 2.0) < 0.01 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                        Button(action: { setPlaybackSpeed(4.0) }) {
                            HStack {
                                Text("4.0x")
                                if abs(playbackSpeed - 4.0) < 0.01 {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    } label: {
                        Text("\(String(format: "%.1fx", playbackSpeed))")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.2))
                            .cornerRadius(4)
                    }
                    .help("Playback Speed (⌃→ to cycle)")
                }
                
                Button(action: { showActiveOnly.toggle() }) {
                    Image(systemName: showActiveOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .foregroundColor(showActiveOnly ? .blue : .secondary)
                }
                .buttonStyle(.plain)
                .help("Toggle Active Only Filter")

                Button(action: onToggleTestMode) {
                    Image(systemName: isTesting ? "stop.circle.fill" : "play.circle.fill")
                        .foregroundColor(isTesting ? .red : .blue)
                }
                .buttonStyle(.plain)
                .help(isTesting ? "Stop Test Mode" : "Start Test Mode")
                
                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.slash.fill" : "pin.fill")
                        .foregroundColor(isPinned ? .orange : .secondary)
                }
                .buttonStyle(.plain)
                .help(isPinned ? "Unpin Floating Window" : "Pin Floating Window")
                
                Button(action: {
                    NSApplication.shared.terminate(nil)
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .background(Color(NSColor.windowBackgroundColor))
        Divider()
    }

    private func setPlaybackSpeed(_ speed: Double) {
        simulator.setPlaybackSpeed(speed)
    }
}


struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "moon.zzz")
                .font(.system(size: 30))
                .foregroundColor(.secondary)
            Text("No Active Agents")
                .foregroundColor(.secondary)
                .font(.subheadline)
            Spacer()
        }
    }
}

struct AgentListView: View {
    let agents: [Agent]
    var onAgentTap: ((Agent) -> Void)? = nil

    var body: some View {
        List(agents) { agent in
            HStack(spacing: 12) {
                StatusDotView(status: agent.status)

                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.projectName)
                        .font(.system(size: 14, weight: .medium))

                    if let actionDetail = agent.currentActionText, agent.status != .idle {
                        Text(actionDetail)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    } else {
                        Text(agent.status.rawValue)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()

                Text(agent.source.icon)
                    .font(.system(size: 12))
                    .opacity(0.6)

                if agent.controlMode == .watching {
                    Text("Watching")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary.opacity(0.6))
                        .italic()
                }

                if agent.status == .needsApproval {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                        .font(.system(size: 14))
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .onTapGesture {
                onAgentTap?(agent)
            }
        }
        .listStyle(.plain)
    }
}

// MARK: - Source Filter Menu

struct SourceFilterMenu: View {
    @Binding var selectedSourceFilter: AgentSource?

    var body: some View {
        Menu {
            Button("All") { selectedSourceFilter = nil }
            Divider()
            Button("Terminal 💻") { selectedSourceFilter = .terminal }
            Button("Web 🌐") { selectedSourceFilter = .web }
            Button("IDE 🛠️") { selectedSourceFilter = .ide }
            Button("Unknown ❓") { selectedSourceFilter = .unknown }
        } label: {
            Text(selectedSourceFilter?.icon ?? "🌐")
                .font(.system(size: 12))
        }
        .buttonStyle(.plain)
        .help("Filter by Agent Source")
    }
}

// MARK: - Recent Sessions Section

struct RecentSessionsView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @State private var isExpanded: Bool = true

    var body: some View {
        if !logMonitor.recentSessions.isEmpty {
            VStack(spacing: 0) {
                Button(action: { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }) {
                    HStack(spacing: 6) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary)
                        Text("Recientes (\(logMonitor.recentSessions.count))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Color(NSColor.controlBackgroundColor))
                }
                .buttonStyle(.plain)

                if isExpanded {
                    ForEach(logMonitor.recentSessions) { session in
                        RecentSessionRow(session: session)
                        Divider().padding(.leading, 16)
                    }
                }
            }
        }
    }
}

struct RecentSessionRow: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    let session: RecentSession

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.projectName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.primary.opacity(0.7))
                    .lineLimit(1)
                Text(session.lastActivity, style: .relative)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(session.source.icon)
                .font(.system(size: 11))
                .opacity(0.5)
            Button(action: { logMonitor.openTerminalForRecentSession(session) }) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.blue.opacity(0.8))
            }
            .buttonStyle(.plain)
            .help("Open terminal in this project")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.5))
    }
}

#Preview {
    ContentView()
}
