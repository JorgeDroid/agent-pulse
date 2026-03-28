import AppKit
import Combine
import SwiftUI

/// Manages the lifecycle of the floating agent monitor panel.
class FloatingWindowManager: ObservableObject {
    @Published var isFloating: Bool = false
    
    private var panel: FloatingPanel?
    
    func toggle(
        accessManager: FolderAccessManager,
        logMonitor: ClaudeLogMonitor,
        simulator: SimulatorManager
    ) {
        if isFloating {
            hide()
        } else {
            show(accessManager: accessManager, logMonitor: logMonitor, simulator: simulator)
        }
    }
    
    func show(
        accessManager: FolderAccessManager,
        logMonitor: ClaudeLogMonitor,
        simulator: SimulatorManager
    ) {
        if panel != nil {
            panel?.orderFront(nil)
            isFloating = true
            return
        }
        
        let floatingView = FloatingAgentView()
            .environmentObject(accessManager)
            .environmentObject(logMonitor)
            .environmentObject(simulator)
        
        let hostingView = NSHostingView(rootView: floatingView)
        hostingView.frame = NSRect(x: 0, y: 0, width: 260, height: 200)
        
        let panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 260, height: 200))
        panel.contentView = hostingView
        panel.delegate = nil
        
        // Position in top-right if no saved position
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.maxX - 280
            let y = screenFrame.maxY - 220
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        
        panel.orderFront(nil)
        self.panel = panel
        isFloating = true
    }
    
    func hide() {
        panel?.orderOut(nil)
        panel = nil
        isFloating = false
    }
}

// MARK: - Compact Floating View

struct FloatingAgentView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var simulator: SimulatorManager
    @State private var selectedApprovalAgent: Agent? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            // Compact agent list
            if logMonitor.agents.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 20))
                        .foregroundColor(.secondary)
                    Text("No Agents")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(logMonitor.agents) { agent in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(colorFor(agent.status))
                                    .frame(width: 8, height: 8)
                                
                                Text(agent.projectName)
                                    .font(.system(size: 12, weight: .medium))
                                    .lineLimit(1)
                                
                                Spacer()
                                
                                if agent.status == .needsApproval {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(.orange)
                                        .font(.system(size: 10))
                                } else if let action = agent.currentActionText, agent.status != .idle {
                                    Text(action)
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(maxWidth: 100, alignment: .trailing)
                                } else {
                                    Text(agent.status.rawValue)
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if agent.status == .needsApproval {
                                    selectedApprovalAgent = agent
                                }
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            
            if simulator.isTesting {
                Text("TEST")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue)
                    .cornerRadius(4)
                    .padding(.bottom, 6)
            }
        }
        .frame(width: 260, height: 200)
        .background(
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
        )
        .cornerRadius(12)
        .overlay {
            if let agent = selectedApprovalAgent {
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
                .shadow(color: .black.opacity(0.3), radius: 20)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.3), value: selectedApprovalAgent != nil)
        .onChange(of: logMonitor.agentNeedingApproval) { _, newVal in
            if let agentId = newVal,
               let agent = logMonitor.agents.first(where: { $0.id == agentId }) {
                selectedApprovalAgent = agent
            }
        }
    }
    
    func colorFor(_ status: AgentStatus) -> Color {
        switch status {
        case .active: return .green
        case .idle: return .blue
        case .needsApproval: return .red
        }
    }
}

// MARK: - macOS Vibrancy Background

struct VisualEffectBlur: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }
    
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
