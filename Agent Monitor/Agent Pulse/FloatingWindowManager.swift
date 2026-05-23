import AppKit
import Combine
import SwiftUI

/// Manages the lifecycle of the always-on-top agent monitor overlay panel.
class FloatingWindowManager: ObservableObject {
    @Published var isFloating: Bool = false

    private var panel: FloatingPanel?

    /// Auto-show on launch — called from Agent_PulseApp
    func showOnLaunch(
        accessManager: FolderAccessManager,
        logMonitor: ClaudeLogMonitor,
        simulator: SimulatorManager,
        openTerminalWindow: @escaping () -> Void
    ) {
        guard panel == nil else { return }
        show(accessManager: accessManager, logMonitor: logMonitor, simulator: simulator, openTerminalWindow: openTerminalWindow)
    }

    func show(
        accessManager: FolderAccessManager,
        logMonitor: ClaudeLogMonitor,
        simulator: SimulatorManager,
        openTerminalWindow: @escaping () -> Void
    ) {
        if let existing = panel {
            existing.orderFront(nil)
            isFloating = true
            return
        }

        let overlayView = FloatingAgentView(openTerminalWindow: openTerminalWindow)
            .environmentObject(accessManager)
            .environmentObject(logMonitor)
            .environmentObject(simulator)

        let hostingView = NSHostingView(rootView: overlayView)
        hostingView.frame = NSRect(x: 0, y: 0, width: 280, height: 240)

        let panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 280, height: 240))
        panel.contentView = hostingView

        // Position top-right corner
        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.maxX - 300
            let y = screenFrame.maxY - 260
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

    /// Legacy toggle kept for the pin button in ContentView (now maps to hide only)
    func toggle(
        accessManager: FolderAccessManager,
        logMonitor: ClaudeLogMonitor,
        simulator: SimulatorManager
    ) {
        if isFloating { hide() }
    }
}

// MARK: - Compact Floating HUD Agent View

struct FloatingAgentView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var accessManager: FolderAccessManager
    @EnvironmentObject var simulator: SimulatorManager
    /// We bind to the agent's *id*, not the struct, so the card always re-reads
    /// the latest snapshot from `logMonitor.agents`. Storing the `Agent` struct
    /// captured a stale value — when the buffer-driven detector later replaced
    /// the JSONL approval with the .ownedTerminal one (which has the actual
    /// option list), the card kept rendering with the old empty-options
    /// snapshot until the user dismissed and reselected.
    @State private var selectedApprovalAgentId: String? = nil

    private var selectedApprovalAgent: Agent? {
        guard let id = selectedApprovalAgentId else { return nil }
        return logMonitor.agents.first { $0.id == id }
    }

    /// Callback to bring the terminal window to front
    let openTerminalWindow: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Text("Agent Pulse")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.primary)
                Spacer()
                Button(action: openTerminalWindow) {
                    Image(systemName: "terminal")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Open Terminal Window")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            // Content: approval card slides in inline, replacing the agent list
            if let agent = selectedApprovalAgent {
                CompactApprovalCard(
                    agent: agent,
                    onApprove: {
                        logMonitor.approveAgent(agent.id)
                        selectedApprovalAgentId = nil
                    },
                    onSelectOption: { option in
                        logMonitor.sendApprovalOption(option, for: agent.id)
                        selectedApprovalAgentId = nil
                    },
                    onDismiss: { selectedApprovalAgentId = nil }
                )
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .move(edge: .bottom).combined(with: .opacity)
                ))
                .id(agent.id)
            } else if !accessManager.hasAccess {
                OnboardingView()
                    .environmentObject(accessManager)
            } else if logMonitor.agents.isEmpty && logMonitor.recentSessions.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "moon.zzz")
                        .font(.system(size: 20))
                        .foregroundColor(.secondary)
                    Text("No Agents")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 16)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        if !logMonitor.agents.isEmpty {
                            VStack(spacing: 4) {
                                ForEach(logMonitor.agents) { agent in
                                    AgentOverlayRow(agent: agent)
                                        .contentShape(Rectangle())
                                        .onTapGesture { handleAgentTap(agent) }
                                }
                            }
                            .padding(.vertical, 8)
                        }

                        if !logMonitor.recentSessions.isEmpty {
                            RecentSessionsView()
                        }
                    }
                }
            }

            if simulator.isTesting {
                Text("TEST MODE")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.blue)
                    .cornerRadius(4)
                    .padding(.bottom, 6)
            }
        }
        .frame(width: 280)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            VisualEffectBlur(material: .underWindowBackground, blendingMode: .behindWindow)
        )
        .overlay(border)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.25), radius: 12, x: 0, y: 4)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selectedApprovalAgentId)
        .onChange(of: logMonitor.agentNeedingApproval) { _, newVal in
            if let agentId = newVal {
                selectedApprovalAgentId = agentId
            }
        }
    }

    private func handleAgentTap(_ agent: Agent) {
        if agent.status == .needsApproval {
            selectedApprovalAgentId = agent.id
        } else {
            if let url = accessManager.monitoredFolderURL {
                logMonitor.openTerminal(for: agent, in: url)
            }
            openTerminalWindow()
        }
    }

    @ViewBuilder
    private var border: some View {
        RoundedRectangle(cornerRadius: 12)
            .stroke(
                selectedApprovalAgentId != nil ? Color.red.opacity(0.5) : Color.white.opacity(0.12),
                lineWidth: 1.5
            )
    }
}

// MARK: - Compact Approval Card (inline, fits inside the 280pt HUD)

struct CompactApprovalCard: View {
    let agent: Agent
    let onApprove: () -> Void
    let onSelectOption: ((ApprovalOption) -> Void)?
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {

            // Row 1: agent name + dismiss
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 6, height: 6)
                Text(agent.projectName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .foregroundColor(.primary)
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }

            if let approval = agent.primaryApproval {
                // Row 2: tool badge + one-line description
                HStack(spacing: 5) {
                    Image(systemName: toolIcon(approval.toolName))
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                    Text(approval.toolName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.orange)
                    Text("·")
                        .foregroundColor(.secondary)
                        .font(.system(size: 11))
                    Text(approval.description)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }

                // Row 3: compact code preview (only for Bash / commands)
                if let command = approval.commandPreview {
                    ScrollView(.vertical) {
                        Text(command)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.green.opacity(0.9))
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 54)
                    .background(Color.black.opacity(0.35))
                    .cornerRadius(6)
                } else if let path = approval.filePath {
                    // File path pill for Edit/Write/Read
                    HStack(spacing: 5) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 9))
                            .foregroundColor(.green)
                        Text(path)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.green)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.08))
                    .cornerRadius(5)
                }
            }

            // Row 4: action buttons
            if let options = agent.primaryApproval?.options, !options.isEmpty {
                if options.count <= 2 {
                    HStack(spacing: 6) {
                        ForEach(options) { option in
                            if option.isDefault {
                                Button {
                                    onSelectOption?(option)
                                } label: {
                                    Text("\(option.id). \(option.label)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                .controlSize(.small)
                            } else {
                                Button {
                                    onSelectOption?(option)
                                } label: {
                                    Text("\(option.id). \(option.label)")
                                        .font(.system(size: 11, weight: .regular))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                } else {
                    VStack(spacing: 6) {
                        ForEach(options) { option in
                            if option.isDefault {
                                Button {
                                    onSelectOption?(option)
                                } label: {
                                    Text("\(option.id). \(option.label)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                .controlSize(.small)
                            } else {
                                Button {
                                    onSelectOption?(option)
                                } label: {
                                    Text("\(option.id). \(option.label)")
                                        .font(.system(size: 11, weight: .regular))
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Button(action: onApprove) {
                        Label("Approve", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.small)

                    Button("Dismiss", action: onDismiss)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
    }

    private func toolIcon(_ name: String) -> String {
        switch name {
        case "Bash":   return "terminal"
        case "Edit":   return "pencil"
        case "Write":  return "doc.badge.plus"
        case "Read":   return "doc.text"
        case "Glob", "Grep": return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        default:       return "wrench"
        }
    }
}

// MARK: - Individual Agent Row in Overlay

struct AgentOverlayRow: View {
    let agent: Agent
    @State private var isPulsing = false

    var dotColor: Color {
        switch agent.status {
        case .active: return .green
        case .idle: return .blue.opacity(0.6)
        case .needsApproval: return .red
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .scaleEffect(isPulsing && agent.status != .idle ? 1.3 : 1.0)
                .animation(
                    agent.status != .idle
                        ? .easeInOut(duration: agent.status == .needsApproval ? 0.6 : 1.0).repeatForever(autoreverses: true)
                        : .default,
                    value: isPulsing
                )
                .onAppear { isPulsing = true }

            Text(agent.projectName)
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundColor(.primary)

            Spacer()

            if agent.controlMode == .watching {
                Text("Watching")
                    .font(.system(size: 9))
                    .foregroundColor(.secondary.opacity(0.6))
                    .italic()
            } else if agent.status == .needsApproval {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                    .font(.system(size: 10))
            } else if let action = agent.currentActionText, agent.status == .active {
                Text(action)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 110, alignment: .trailing)
            } else {
                Text(agent.status.rawValue)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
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
