import AppKit
import Combine
import SwiftUI

/// Manages the lifecycle of the always-on-top agent monitor overlay panel.
class FloatingWindowManager: ObservableObject {
    @Published var isFloating: Bool = false

    private var panel: FloatingPanel?
    private var hostingController: NSHostingController<AnyView>?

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
            existing.orderFrontRegardless()
            DispatchQueue.main.async {
                existing.anchorTopRight()
            }
            isFloating = true
            return
        }

        let overlayView = FloatingAgentView(openTerminalWindow: openTerminalWindow)
            .environmentObject(accessManager)
            .environmentObject(logMonitor)
            .environmentObject(simulator)

        // NSHostingController with .preferredContentSize → controller's
        // preferredContentSize tracks SwiftUI intrinsic size, and the panel
        // resizes its content area to match. Lets the Pulse Bar grow/shrink
        // as agent count changes without manual frame math.
        let controller = NSHostingController(rootView: AnyView(overlayView))
        controller.sizingOptions = .preferredContentSize
        controller.view.wantsLayer = true
        controller.view.layer?.backgroundColor = NSColor.clear.cgColor
        self.hostingController = controller

        let initialSize = NSSize(width: 240, height: 60)
        let panel = FloatingPanel(contentRect: NSRect(origin: .zero, size: initialSize))
        panel.contentViewController = controller
        panel.orderFrontRegardless()
        
        DispatchQueue.main.async {
            panel.anchorTopRight()
        }
        
        self.panel = panel
        isFloating = true
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        hostingController = nil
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

// MARK: - Pulse Bar Floating Widget (Variant B per design)

struct FloatingAgentView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var accessManager: FolderAccessManager
    @EnvironmentObject var simulator: SimulatorManager

    /// We bind to the agent's *id* (not the struct) so the card always re-reads
    /// the latest snapshot from logMonitor.agents — see commit `4a79489`.
    @State private var selectedApprovalAgentId: String? = nil

    let openTerminalWindow: () -> Void

    private var selectedApprovalAgent: Agent? {
        guard let id = selectedApprovalAgentId else { return nil }
        return logMonitor.agents.first { $0.id == id }
    }

    private var agents: [Agent] { logMonitor.agents }
    private var hasActiveAgents: Bool { agents.contains { $0.status != .idle } }
    private var streamingCount: Int { agents.filter { $0.status == .active }.count }
    private var approvalCount: Int { agents.filter { $0.status == .needsApproval }.count }

    var body: some View {
        VStack(spacing: PulseSpacing.s1) {
            mainBar
            if let agent = selectedApprovalAgent {
                CompactApprovalCard(
                    agent: agent,
                    onApprove: {
                        WidgetActionBus.shared.publish(.approvalOption(agentId: agent.id, label: "Approve (default)", payload: "<default>"))
                        logMonitor.approveAgent(agent.id)
                        selectedApprovalAgentId = nil
                    },
                    onSelectOption: { option in
                        WidgetActionBus.shared.publish(.approvalOption(agentId: agent.id, label: option.label, payload: option.payload))
                        logMonitor.sendApprovalOption(option, for: agent.id)
                        selectedApprovalAgentId = nil
                    },
                    onDismiss: {
                        logMonitor.cancelApproval(for: agent.id)
                        selectedApprovalAgentId = nil
                    }
                )
                .frame(width: 360)
                .glassPanel(.nested)
                .id(agent.id)
                .transition(.asymmetric(
                    insertion: .move(edge: .top).combined(with: .opacity),
                    removal: .move(edge: .top).combined(with: .opacity)
                ))
            }
            if simulator.isTesting { testModePill }
        }
        .padding(PulseSpacing.s1)
        .fixedSize()
        .animation(PulseMotion.snap, value: selectedApprovalAgentId)
        .animation(PulseMotion.ease, value: agents.count)
        .onChange(of: logMonitor.agentNeedingApproval) { _, newVal in
            if let agentId = newVal {
                selectedApprovalAgentId = agentId
            }
        }
    }

    // MARK: - Main bar (Pulse Bar variants by agent count)

    @ViewBuilder
    private var mainBar: some View {
        if !accessManager.hasAccess {
            onboardingPanel
        } else if agents.isEmpty {
            emptyBar
        } else if agents.count == 1 {
            singleBar(agents[0])
        } else if agents.count <= 5 {
            multiBar
        } else {
            wideMultiBar
        }
    }

    private var onboardingPanel: some View {
        OnboardingView()
            .environmentObject(accessManager)
            .frame(width: 280)
            .glassPanel(.primary)
    }

    private var emptyBar: some View {
        HStack(spacing: PulseSpacing.s3) {
            PulseGlyph(size: 14, color: PulseColor.text3)
            Text("Agent Pulse")
                .font(PulseFont.h2)
                .foregroundStyle(PulseColor.text2)
            Text("· no agents")
                .font(PulseFont.meta)
                .foregroundStyle(PulseColor.text3)
            Spacer(minLength: PulseSpacing.s2)
            terminalButton
        }
        .padding(.horizontal, PulseSpacing.s4)
        .padding(.vertical, PulseSpacing.s2)
        .frame(width: 240)
        .glassPanel(.primary, cornerRadius: PulseRadius.pill)
    }

    private func singleBar(_ agent: Agent) -> some View {
        let glyphColor = approvalCount > 0 ? PulseColor.approval : (hasActiveAgents ? PulseColor.streaming : PulseColor.text3)
        return HStack(spacing: PulseSpacing.s3) {
            PulseGlyph(size: 14, color: glyphColor, animated: hasActiveAgents)
            Circle()
                .fill(dotColor(agent.status))
                .frame(width: 9, height: 9)
                .breathing(agent.status != .idle)
            Text(agent.projectName)
                .font(PulseFont.h2)
                .foregroundStyle(PulseColor.text)
                .lineLimit(1)
            Text("· \(agent.status.rawValue.lowercased())")
                .font(PulseFont.meta)
                .foregroundStyle(agent.status == .needsApproval ? PulseColor.approval : PulseColor.text3)
            if agent.status == .active {
                Sparkline()
            }
            if agent.status == .needsApproval {
                Button("Answer") { selectedApprovalAgentId = agent.id }
                    .buttonStyle(.pulse(.secondary))
                    .controlSize(.small)
            }
            Spacer(minLength: PulseSpacing.s2)
            terminalButton
        }
        .padding(.horizontal, PulseSpacing.s4)
        .padding(.vertical, PulseSpacing.s2)
        .frame(width: 320)
        .glassPanel(.primary, cornerRadius: PulseRadius.pill)
        .contentShape(Capsule())
        .onTapGesture { handleAgentTap(agent) }
    }

    private var multiBar: some View {
        let glyphColor = approvalCount > 0 ? PulseColor.approval : PulseColor.streaming
        let needsApprovalAgent = agents.first(where: { $0.status == .needsApproval })
        return HStack(spacing: PulseSpacing.s3) {
            PulseGlyph(size: 14, color: glyphColor, animated: hasActiveAgents)
            Text("\(agents.count) agents")
                .font(PulseFont.h2)
                .foregroundStyle(PulseColor.text)
            Rectangle()
                .fill(PulseColor.divider)
                .frame(width: 1, height: 14)
            HStack(spacing: PulseSpacing.s2) {
                ForEach(agents) { agent in
                    agentChip(agent, useShortName: true)
                        .onTapGesture { handleAgentTap(agent) }
                }
            }
            if let needs = needsApprovalAgent {
                Button("Answer") { selectedApprovalAgentId = needs.id }
                    .buttonStyle(.pulse(.secondary))
                    .controlSize(.small)
            }
            Spacer(minLength: PulseSpacing.s2)
            terminalButton
        }
        .padding(.horizontal, PulseSpacing.s3)
        .padding(.vertical, PulseSpacing.s2)
        .glassPanel(.primary, cornerRadius: PulseRadius.pill)
    }

    private var wideMultiBar: some View {
        let glyphColor = approvalCount > 0 ? PulseColor.approval : PulseColor.streaming
        return VStack(alignment: .leading, spacing: PulseSpacing.s2) {
            HStack(spacing: PulseSpacing.s2) {
                PulseGlyph(size: 14, color: glyphColor, animated: hasActiveAgents)
                Text("\(agents.count) agents")
                    .font(PulseFont.h2)
                    .foregroundStyle(PulseColor.text)
                Text(summaryLine)
                    .font(PulseFont.meta)
                    .foregroundStyle(approvalCount > 0 ? PulseColor.approval : PulseColor.text3)
                Spacer()
                terminalButton
            }
            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: PulseSpacing.s1) {
                ForEach(agents) { agent in
                    agentChip(agent, useShortName: false)
                        .onTapGesture { handleAgentTap(agent) }
                }
            }
        }
        .padding(PulseSpacing.s3)
        .frame(width: 400)
        .glassPanel(.primary, cornerRadius: PulseRadius.lg)
    }

    private var summaryLine: String {
        var parts: [String] = []
        if streamingCount > 0 { parts.append("\(streamingCount) streaming") }
        if approvalCount > 0 { parts.append("\(approvalCount) needs you") }
        return parts.isEmpty ? "· all idle" : "· " + parts.joined(separator: " · ")
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 80), spacing: PulseSpacing.s1), count: 3)
    }

    // MARK: - Agent chip

    private func agentChip(_ agent: Agent, useShortName: Bool) -> some View {
        let isApproval = agent.status == .needsApproval
        let fill: Color = isApproval ? PulseColor.approvalSoft : (useShortName ? .clear : PulseColor.glass2)
        let border: Color = isApproval ? PulseColor.approval.opacity(0.5) : (useShortName ? .clear : PulseColor.hairline)
        return HStack(spacing: PulseSpacing.s1) {
            Circle()
                .fill(dotColor(agent.status))
                .frame(width: 8, height: 8)
                .breathing(agent.status != .idle)
            Text(useShortName ? shortName(agent.projectName) : agent.projectName)
                .font(PulseFont.meta)
                .foregroundStyle(isApproval ? PulseColor.approval : PulseColor.text2)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, PulseSpacing.s2)
        .padding(.vertical, 4)
        .background(Capsule(style: .continuous).fill(fill))
        .overlay(Capsule(style: .continuous).strokeBorder(border, lineWidth: 0.5))
    }

    // MARK: - Pieces

    private var terminalButton: some View {
        Button(action: openTerminalWindow) {
            Image(systemName: "terminal")
                .font(.system(size: 11))
                .foregroundStyle(PulseColor.text3)
        }
        .buttonStyle(.plain)
        .help("Open Terminal Window")
    }

    private var testModePill: some View {
        Button(action: { simulator.cycleSpeed() }) {
            Text("TEST MODE · \(String(format: "%.1fx", simulator.playbackSpeed))")
                .font(PulseFont.meta)
                .foregroundStyle(PulseColor.text)
                .padding(.horizontal, PulseSpacing.s2)
                .padding(.vertical, 3)
                .background(PulseColor.quiet.opacity(0.6))
                .cornerRadius(PulseRadius.sm)
        }
        .buttonStyle(.plain)
        .help("Test Mode Playback Speed (Click to cycle)")
    }

    // MARK: - Helpers

    private func dotColor(_ status: AgentStatus) -> Color {
        switch status {
        case .active:        return PulseColor.streaming
        case .idle:          return PulseColor.idle
        case .needsApproval: return PulseColor.approval
        case .completed:     return PulseColor.completed
        }
    }

    private func shortName(_ name: String) -> String {
        String(name.split(separator: "-").first ?? Substring(name))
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
}

// MARK: - Compact Approval Card (inline below the Pulse Bar when an approval is selected)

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
