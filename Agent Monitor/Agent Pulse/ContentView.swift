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
                    HStack(spacing: PulseSpacing.s2) {
                        Text(selectedSourceFilter?.displayName ?? "All Sources")
                            .font(PulseFont.small)
                            .foregroundStyle(PulseColor.text3)
                        SourceFilterMenu(selectedSourceFilter: $selectedSourceFilter)
                        Spacer()
                    }
                    .padding(.horizontal, PulseSpacing.s4)
                    .padding(.vertical, PulseSpacing.s1)
                    .background(PulseColor.glass3.opacity(0.5))
                }
            }

            if simulator.isTesting {
                Text("TEST MODE ACTIVE")
                    .font(PulseFont.small)
                    .fontWeight(.bold)
                    .foregroundStyle(PulseColor.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PulseSpacing.s1)
                    .background(PulseColor.quiet.opacity(0.6))
            }

            if !accessManager.hasAccess {
                VStack(spacing: PulseSpacing.s3) {
                    Spacer()
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 30))
                        .foregroundStyle(PulseColor.approval)
                    Text("~/.claude not found")
                        .foregroundStyle(PulseColor.text2)
                        .font(PulseFont.body)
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
                        if let url = accessManager.monitoredFolderURL {
                            logMonitor.openTerminal(for: agent, in: url)
                        }
                    })
                }
                RecentSessionsView()
            }

            if !logMonitor.terminalTabs.isEmpty {
                Divider().background(PulseColor.divider)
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
        .frame(minWidth: Constants.UI.mainWindowWidth, idealWidth: 480, maxWidth: .infinity,
               minHeight: Constants.UI.mainWindowHeightCollapsed, idealHeight: 640, maxHeight: .infinity)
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

// MARK: - Header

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
        VStack(spacing: 0) {
            HStack {
                Text("Agent Pulse")
                    .font(PulseFont.h1)
                    .foregroundStyle(PulseColor.text)

                Spacer()

                if isTesting { playbackSpeedMenu }

                Button(action: { showActiveOnly.toggle() }) {
                    Image(systemName: showActiveOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .foregroundStyle(showActiveOnly ? PulseColor.streaming : PulseColor.text3)
                }
                .buttonStyle(.plain)
                .help("Toggle Active Only Filter")

                Button(action: onToggleTestMode) {
                    Image(systemName: isTesting ? "stop.circle.fill" : "play.circle.fill")
                        .foregroundStyle(isTesting ? PulseColor.error : PulseColor.streaming)
                }
                .buttonStyle(.plain)
                .help(isTesting ? "Stop Test Mode" : "Start Test Mode")

                Button(action: onTogglePin) {
                    Image(systemName: isPinned ? "pin.slash.fill" : "pin.fill")
                        .foregroundStyle(isPinned ? PulseColor.approval : PulseColor.text3)
                }
                .buttonStyle(.plain)
                .help(isPinned ? "Unpin Floating Window" : "Pin Floating Window")

                Button(action: { NSApplication.shared.terminate(nil) }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(PulseColor.text3)
                }
                .buttonStyle(.plain)
            }
            .padding(PulseSpacing.s4)
        }
        .background(PulseColor.glass1)
        Divider().background(PulseColor.divider)
    }

    private var playbackSpeedMenu: some View {
        Menu {
            ForEach(Constants.Simulator.playbackSpeeds, id: \.self) { speed in
                Button(action: { simulator.setPlaybackSpeed(speed) }) {
                    HStack {
                        Text("\(String(format: "%.1fx", speed))")
                        if abs(playbackSpeed - speed) < 0.01 {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            Text("\(String(format: "%.1fx", playbackSpeed))")
                .font(PulseFont.meta)
                .padding(.horizontal, PulseSpacing.s2)
                .padding(.vertical, 2)
                .background(PulseColor.streaming.opacity(0.2))
                .cornerRadius(PulseRadius.sm)
        }
        .help("Playback Speed (⌃→ to cycle)")
    }
}

// MARK: - Empty / list views

struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: PulseSpacing.s3) {
            Spacer()
            Image(systemName: "moon.zzz")
                .font(.system(size: 30))
                .foregroundStyle(PulseColor.text3)
            Text("No Active Agents")
                .foregroundStyle(PulseColor.text2)
                .font(PulseFont.body)
            Spacer()
        }
    }
}

struct AgentListView: View {
    let agents: [Agent]
    var onAgentTap: ((Agent) -> Void)? = nil

    var body: some View {
        List(agents) { agent in
            HStack(spacing: PulseSpacing.s3) {
                StatusDotView(status: agent.status)

                VStack(alignment: .leading, spacing: 2) {
                    Text(agent.projectName)
                        .font(PulseFont.body)
                        .foregroundStyle(PulseColor.text)

                    if let actionDetail = agent.currentActionText, agent.status != .idle {
                        Text(actionDetail)
                            .font(PulseFont.small)
                            .foregroundStyle(PulseColor.text3)
                    } else {
                        Text(agent.status.rawValue)
                            .font(PulseFont.small)
                            .foregroundStyle(PulseColor.text3)
                    }
                }
                Spacer()

                Text(agent.source.icon)
                    .font(PulseFont.body)
                    .opacity(0.6)

                if agent.controlMode == .watching {
                    Text("Watching")
                        .font(PulseFont.small)
                        .foregroundStyle(PulseColor.text4)
                        .italic()
                }

                if agent.status == .needsApproval {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(PulseColor.approval)
                        .font(.system(size: 14))
                }
            }
            .padding(.vertical, PulseSpacing.s1)
            .contentShape(Rectangle())
            .onTapGesture { onAgentTap?(agent) }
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
                .font(PulseFont.body)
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
                Button(action: { withAnimation(PulseMotion.ease) { isExpanded.toggle() } }) {
                    HStack(spacing: PulseSpacing.s2) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(PulseColor.text3)
                        Text("Recientes (\(logMonitor.recentSessions.count))")
                            .font(PulseFont.small)
                            .foregroundStyle(PulseColor.text3)
                        Spacer()
                    }
                    .padding(.horizontal, PulseSpacing.s4)
                    .padding(.vertical, PulseSpacing.s2)
                    .background(PulseColor.glass3.opacity(0.5))
                }
                .buttonStyle(.plain)

                if isExpanded {
                    ForEach(logMonitor.recentSessions) { session in
                        RecentSessionRow(session: session)
                        Divider().background(PulseColor.divider).padding(.leading, PulseSpacing.s4)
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
        HStack(spacing: PulseSpacing.s2) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 11))
                .foregroundStyle(PulseColor.text3)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.projectName)
                    .font(PulseFont.body)
                    .foregroundStyle(PulseColor.text2)
                    .lineLimit(1)
                Text(session.lastActivity, style: .relative)
                    .font(PulseFont.small)
                    .foregroundStyle(PulseColor.text3)
            }
            Spacer()
            Text(session.source.icon)
                .font(PulseFont.small)
                .opacity(0.5)
            Button(action: { logMonitor.openTerminalForRecentSession(session) }) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(PulseColor.streaming)
            }
            .buttonStyle(.plain)
            .help("Open terminal in this project")
        }
        .padding(.horizontal, PulseSpacing.s4)
        .padding(.vertical, PulseSpacing.s2)
        .background(PulseColor.glass3.opacity(0.25))
    }
}

#Preview {
    ContentView()
}
