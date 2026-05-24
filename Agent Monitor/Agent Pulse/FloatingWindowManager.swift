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

    private var hasActiveAgents: Bool {
        logMonitor.agents.contains { $0.status != .idle }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().background(PulseColor.divider)
            content
            if simulator.isTesting { testModePill }
        }
        .frame(width: Constants.UI.floatingPanelWidth)
        .fixedSize(horizontal: true, vertical: true)
        .glassPanel(.primary)
        .overlay(borderOverlay)
        .animation(PulseMotion.snap, value: selectedApprovalAgentId)
        .onChange(of: logMonitor.agentNeedingApproval) { _, newVal in
            if let agentId = newVal {
                selectedApprovalAgentId = agentId
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: PulseSpacing.s2) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hasActiveAgents ? PulseColor.streaming : PulseColor.text3)
                .breathing(hasActiveAgents)
            Text("Agent Pulse")
                .font(PulseFont.h2)
                .foregroundStyle(PulseColor.text)
            Spacer()
            Button(action: openTerminalWindow) {
                Image(systemName: "terminal")
                    .font(.system(size: 11))
                    .foregroundStyle(PulseColor.text3)
            }
            .buttonStyle(.plain)
            .help("Open Terminal Window")
        }
        .padding(.horizontal, PulseSpacing.s3)
        .padding(.vertical, PulseSpacing.s2)
    }

    @ViewBuilder
    private var content: some View {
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
            VStack(spacing: PulseSpacing.s2) {
                Image(systemName: "moon.zzz")
                    .font(.system(size: 20))
                    .foregroundStyle(PulseColor.text3)
                Text("No Agents")
                    .font(PulseFont.small)
                    .foregroundStyle(PulseColor.text3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, PulseSpacing.s4)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    if !logMonitor.agents.isEmpty {
                        VStack(spacing: PulseSpacing.s1) {
                            ForEach(logMonitor.agents) { agent in
                                AgentOverlayRow(agent: agent)
                                    .contentShape(Rectangle())
                                    .onTapGesture { handleAgentTap(agent) }
                            }
                        }
                        .padding(.vertical, PulseSpacing.s2)
                    }

                    if !logMonitor.recentSessions.isEmpty {
                        RecentSessionsView()
                    }
                }
            }
        }
    }

    private var testModePill: some View {
        Text("TEST MODE")
            .font(PulseFont.meta)
            .foregroundStyle(PulseColor.text)
            .padding(.horizontal, PulseSpacing.s2)
            .padding(.vertical, 3)
            .background(PulseColor.quiet.opacity(0.6))
            .cornerRadius(PulseRadius.sm)
            .padding(.bottom, PulseSpacing.s2)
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

    /// Amber border surfaces when an approval card is showing; otherwise
    /// transparent so the glass-panel hairline shows through unchanged.
    private var borderOverlay: some View {
        RoundedRectangle(cornerRadius: PulseRadius.window, style: .continuous)
            .strokeBorder(
                selectedApprovalAgentId != nil ? PulseColor.approval.opacity(0.5) : .clear,
                lineWidth: 1.5
            )
            .animation(PulseMotion.ease, value: selectedApprovalAgentId)
    }
}

// MARK: - Compact Approval Card (inline, fits inside the 280pt HUD)

struct CompactApprovalCard: View {
    let agent: Agent
    let onApprove: () -> Void
    let onSelectOption: ((ApprovalOption) -> Void)?
    let onDismiss: () -> Void

    @FocusState private var focusedOptionId: String?

    private var options: [ApprovalOption] { agent.primaryApproval?.options ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s3) {
            header

            if let approval = agent.primaryApproval {
                toolRow(approval)
                if let command = approval.commandPreview {
                    commandPreview(command)
                } else if let path = approval.filePath {
                    filePathPill(path)
                }
            }

            actionRow
        }
        .padding(PulseSpacing.s3)
        .frame(maxWidth: .infinity)
        .focusable(true)
        .onAppear {
            focusedOptionId = options.first(where: { $0.isDefault })?.id ?? options.first?.id
        }
        .onKeyPress(.upArrow) { cycleFocus(by: -1) }
        .onKeyPress(.downArrow) { cycleFocus(by: 1) }
        .onKeyPress(.return) { invokeFocused() }
        .onKeyPress(.escape) { onDismiss(); return .handled }
    }

    // MARK: - Rows

    private var header: some View {
        HStack(spacing: PulseSpacing.s2) {
            Circle()
                .fill(PulseColor.approval)
                .frame(width: 6, height: 6)
                .breathing()
            Text(agent.projectName)
                .font(PulseFont.h2)
                .foregroundStyle(PulseColor.text)
                .lineLimit(1)
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(PulseColor.text3)
            }
            .buttonStyle(.plain)
        }
    }

    private func toolRow(_ approval: PendingApproval) -> some View {
        HStack(spacing: PulseSpacing.s1) {
            Image(systemName: toolIcon(approval.toolName))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PulseColor.approval)
            Text(approval.toolName)
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.approval)
            Text("·")
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text3)
            Text(approval.description)
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text2)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private func commandPreview(_ command: String) -> some View {
        ScrollView(.vertical) {
            Text(command)
                .font(PulseFont.code)
                .foregroundStyle(PulseColor.text)
                .padding(PulseSpacing.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 54)
        .background(PulseColor.glass2)
        .cornerRadius(PulseRadius.sm)
    }

    private func filePathPill(_ path: String) -> some View {
        HStack(spacing: PulseSpacing.s1) {
            Image(systemName: "doc.text")
                .font(.system(size: 9))
                .foregroundStyle(PulseColor.streaming)
            Text(path)
                .font(PulseFont.code)
                .foregroundStyle(PulseColor.streaming)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, PulseSpacing.s2)
        .padding(.vertical, PulseSpacing.s1)
        .background(PulseColor.streaming.opacity(0.1))
        .cornerRadius(PulseRadius.sm)
    }

    @ViewBuilder
    private var actionRow: some View {
        if !options.isEmpty {
            optionButtons
        } else {
            HStack(spacing: PulseSpacing.s2) {
                Button(action: onApprove) {
                    Label("Approve", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pulse(.primary))

                Button("Dismiss", action: onDismiss)
                    .buttonStyle(.pulse(.ghost))
            }
        }
    }

    @ViewBuilder
    private var optionButtons: some View {
        if options.count <= 2 {
            HStack(spacing: PulseSpacing.s2) {
                ForEach(options) { option in
                    optionButton(option, compact: true)
                }
            }
        } else {
            VStack(spacing: PulseSpacing.s2) {
                ForEach(options) { option in
                    optionButton(option, compact: false)
                }
            }
        }
    }

    private func optionButton(_ option: ApprovalOption, compact: Bool) -> some View {
        Button {
            onSelectOption?(option)
        } label: {
            HStack(alignment: .top, spacing: PulseSpacing.s1) {
                Text("\(option.id).")
                    .font(PulseFont.small)
                    .fontWeight(option.isDefault ? .semibold : .regular)
                Text(option.label)
                    .font(PulseFont.small)
                    .fontWeight(option.isDefault ? .semibold : .regular)
                    .multilineTextAlignment(.leading)
                    .lineLimit(compact ? 2 : 3)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.pulse(option.isDefault ? .primary : .secondary))
        .focused($focusedOptionId, equals: option.id)
        .accessibilityLabel("Option \(option.id): \(option.label)\(option.isDefault ? ". Default selection." : "")")
        .accessibilityHint("Press Enter to send this choice to the terminal")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Keyboard handlers

    private func cycleFocus(by delta: Int) -> KeyPress.Result {
        guard !options.isEmpty else { return .ignored }
        let ids = options.map(\.id)
        let cur = focusedOptionId.flatMap { ids.firstIndex(of: $0) } ?? 0
        focusedOptionId = ids[(cur + delta + ids.count) % ids.count]
        return .handled
    }

    private func invokeFocused() -> KeyPress.Result {
        if let id = focusedOptionId, let option = options.first(where: { $0.id == id }) {
            onSelectOption?(option)
            return .handled
        }
        if options.isEmpty {
            onApprove()
            return .handled
        }
        return .ignored
    }

    private func toolIcon(_ name: String) -> String {
        switch name {
        case "Bash":                  return "terminal"
        case "Edit":                  return "pencil"
        case "Write":                 return "doc.badge.plus"
        case "Read":                  return "doc.text"
        case "Glob", "Grep":          return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        default:                      return "wrench"
        }
    }
}

// MARK: - Individual Agent Row in Overlay

struct AgentOverlayRow: View {
    let agent: Agent
    @State private var isHovered = false

    private var dotColor: Color {
        switch agent.status {
        case .active:        return PulseColor.streaming
        case .idle:          return PulseColor.idle
        case .needsApproval: return PulseColor.approval
        }
    }

    var body: some View {
        HStack(spacing: PulseSpacing.s2) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .breathing(agent.status != .idle)

            Text(agent.projectName)
                .font(PulseFont.body)
                .lineLimit(1)
                .foregroundStyle(PulseColor.text)

            Spacer()

            trailingDetail
        }
        .padding(.horizontal, PulseSpacing.s3)
        .padding(.vertical, PulseSpacing.s1)
        .background(
            RoundedRectangle(cornerRadius: PulseRadius.sm, style: .continuous)
                .fill(isHovered ? PulseColor.glass3 : .clear)
                .padding(.horizontal, PulseSpacing.s1)
        )
        .onHover { isHovered = $0 }
        .animation(PulseMotion.easeFast, value: isHovered)
    }

    @ViewBuilder
    private var trailingDetail: some View {
        if agent.controlMode == .watching {
            Text("Watching")
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text4)
                .italic()
        } else if agent.status == .needsApproval {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(PulseColor.approval)
                .font(.system(size: 10))
        } else if let action = agent.currentActionText, agent.status == .active {
            Text(action)
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text3)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 110, alignment: .trailing)
        } else {
            Text(agent.status.rawValue)
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text3)
        }
    }
}

