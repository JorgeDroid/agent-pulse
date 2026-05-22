import SwiftUI

struct ContentView: View {
    @EnvironmentObject var accessManager: FolderAccessManager
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var simulator: SimulatorManager
    @EnvironmentObject var floatingManager: FloatingWindowManager
    @State private var selectedApprovalAgent: Agent? = nil
    @State private var showActiveOnly: Bool = false
    
    var body: some View {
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
                let displayedAgents = showActiveOnly ? logMonitor.agents.filter { $0.status != .idle } : logMonitor.agents
                if displayedAgents.isEmpty {
                    EmptyStateView()
                } else {
                    AgentListView(agents: displayedAgents, onAgentTap: { agent in
                        if agent.status == .needsApproval {
                            selectedApprovalAgent = agent
                        }
                        
                        // Open terminal for this agent
                        if let url = accessManager.monitoredFolderURL {
                            logMonitor.openTerminal(for: agent, in: url)
                        }
                    })
                }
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
                        .frame(height: 200)
                        .background(Color.black)
                }
            }
        }
        .frame(width: 300, height: logMonitor.terminalTabs.isEmpty ? 400 : 600)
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
    
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Agent Pulse")
                    .font(.system(size: 16, weight: .bold))
                
                Spacer()
                
                if isTesting {
                    Button(action: onToggleSpeed) {
                        Text("\(String(format: "%.1fx", playbackSpeed))")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.2))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("Cycle Playback Speed")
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
                StatusDot(status: agent.status)
                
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

struct StatusDot: View {
    let status: AgentStatus
    @State private var isPulsing = false
    
    var color: Color {
        switch status {
        case .active: return .green
        case .idle: return .blue
        case .needsApproval: return .red
        }
    }
    
    var shouldPulse: Bool {
        status == .active || status == .needsApproval
    }
    
    var pulseSpeed: Double {
        status == .needsApproval ? 0.6 : 1.0
    }
    
    var body: some View {
        ZStack {
            // Outer halo ring (fades out)
            if shouldPulse {
                Circle()
                    .stroke(color.opacity(0.3), lineWidth: 2)
                    .frame(width: 20, height: 20)
                    .scaleEffect(isPulsing ? 1.4 : 0.8)
                    .opacity(isPulsing ? 0 : 0.8)
                
                // Middle glow
                Circle()
                    .fill(color.opacity(0.2))
                    .frame(width: 18, height: 18)
                    .scaleEffect(isPulsing ? 1.2 : 0.9)
                    .opacity(isPulsing ? 0.1 : 0.4)
            }
            
            // Core dot
            Circle()
                .fill(color)
                .frame(width: 12, height: 12)
                .shadow(color: color.opacity(shouldPulse ? 0.8 : 0.3), radius: shouldPulse && isPulsing ? 6 : 2)
                .scaleEffect(shouldPulse && isPulsing ? 1.15 : 1.0)
        }
        .frame(width: 24, height: 24)
        .animation(
            shouldPulse
                ? .easeInOut(duration: pulseSpeed).repeatForever(autoreverses: true)
                : .default,
            value: isPulsing
        )
        .onAppear { isPulsing = true }
        .onChange(of: status) { _, _ in
            isPulsing = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                isPulsing = true
            }
        }
    }
}

#Preview {
    ContentView()
}
