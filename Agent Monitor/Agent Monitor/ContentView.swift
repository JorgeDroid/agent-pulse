import SwiftUI

struct ContentView: View {
    @EnvironmentObject var accessManager: FolderAccessManager
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var simulator: SimulatorManager
    @EnvironmentObject var floatingManager: FloatingWindowManager
    @State private var selectedApprovalAgent: Agent? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            HeaderView(canReset: accessManager.hasAccess, isTesting: simulator.isTesting, isPinned: floatingManager.isFloating, onReset: {
                accessManager.clearAccess()
                logMonitor.clear()
            }, onToggleTestMode: {
                logMonitor.clear()
                if simulator.isTesting {
                    simulator.stopTestMode()
                    if let url = accessManager.monitoredFolderURL {
                        logMonitor.startMonitoring(in: url)
                    }
                } else {
                    simulator.startTestMode()
                }
            }, onTogglePin: {
                floatingManager.toggle(
                    accessManager: accessManager,
                    logMonitor: logMonitor,
                    simulator: simulator
                )
            })
            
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
                PermissionRequestView(onGrant: {
                    accessManager.promptForAccess()
                })
            } else if logMonitor.agents.isEmpty {
                EmptyStateView()
            } else {
                AgentListView(agents: logMonitor.agents, onAgentTap: { agent in
                    if agent.status == .needsApproval {
                        selectedApprovalAgent = agent
                    }
                })
            }
        }
        .frame(width: 300, height: 400)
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
}

struct HeaderView: View {
    let canReset: Bool
    let isTesting: Bool
    let isPinned: Bool
    let onReset: () -> Void
    let onToggleTestMode: () -> Void
    let onTogglePin: () -> Void
    
    var body: some View {
        HStack {
            Text("Agent Monitor")
                .font(.headline)
            Spacer()
            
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
            
            if canReset {
                Button(action: onReset) {
                    Image(systemName: "folder.badge.minus")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Reset Monitored Folder")
            }
            
            Button(action: {
                NSApplication.shared.terminate(nil)
            }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding()
        .background(Color(NSColor.windowBackgroundColor))
        Divider()
    }
}

struct PermissionRequestView: View {
    let onGrant: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "folder.badge.questionmark")
                .font(.system(size: 40))
                .foregroundColor(.secondary)
            
            Text("Sandbox Permission Required")
                .font(.headline)
            
            Text("To monitor your Claude sessions natively, we need read access to your `~/.claude` directory.")
                .multilineTextAlignment(.center)
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            Button("Grant Access") {
                onGrant()
            }
            .buttonStyle(.borderedProminent)
            
            Spacer()
        }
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
    
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 12, height: 12)
            .shadow(color: color.opacity(0.6), radius: (status == .active || status == .needsApproval) && isPulsing ? 4 : 0)
            .scaleEffect((status == .active || status == .needsApproval) && isPulsing ? 1.1 : 1.0)
            .animation(
                (status == .active || status == .needsApproval) ? Animation.easeInOut(duration: 0.8).repeatForever(autoreverses: true) : .default,
                value: isPulsing
            )
            .onAppear {
                isPulsing = true
            }
    }
}

#Preview {
    ContentView()
}
