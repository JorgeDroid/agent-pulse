import SwiftUI

struct TerminalTabBar: View {
    let tabs: [TerminalTab]
    let agents: [Agent]
    let recentSessions: [RecentSession]
    @Binding var activeTabId: String?
    let onCloseTab: (String) -> Void
    let onNewTab: () -> Void
    let onOpenRecentSession: (RecentSession) -> Void

    private func liveAgent(for tab: TerminalTab) -> Agent? {
        if let agentId = tab.agentId {
            return agents.first(where: { $0.id == agentId })
        }
        let activeAgents = agents.filter { $0.status != .idle }
        return activeAgents.count == 1 ? activeAgents.first : nil
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: PulseSpacing.s2) {
                    ForEach(tabs) { tab in
                        TerminalTabButton(
                            tab: tab,
                            agent: liveAgent(for: tab),
                            isActive: activeTabId == tab.id.uuidString,
                            onTap: { activeTabId = tab.id.uuidString },
                            onClose: { onCloseTab(tab.id.uuidString) }
                        )
                    }
                }
                .padding(.horizontal, PulseSpacing.s3)
            }

            Divider()
                .frame(height: 20)
                .background(PulseColor.divider)
                .padding(.horizontal, PulseSpacing.s1)

            if !recentSessions.isEmpty {
                Menu {
                    ForEach(recentSessions) { session in
                        Button(action: { onOpenRecentSession(session) }) {
                            Text("\(session.provider.icon) \(session.projectName) (\(session.directoryURL.lastPathComponent))")
                        }
                    }
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PulseColor.text3)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: 28, height: 28)
                .help("Recent Sessions")
            }

            Button(action: onNewTab) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(PulseColor.text3)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New Terminal (⌘T)")
            .padding(.trailing, PulseSpacing.s2)
        }
        .frame(height: 38)
        .background(PulseColor.glass1)
    }
}

struct TerminalTabButton: View {
    let tab: TerminalTab
    let agent: Agent?
    let isActive: Bool
    let onTap: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    private var displayName: String {
        agent?.projectName ?? tab.agentName
    }

    private var dotColor: Color? {
        guard let agent else { return nil }
        switch agent.status {
        case .active:        return PulseColor.streaming
        case .idle:          return PulseColor.idle
        case .needsApproval: return PulseColor.approval
        case .completed:     return PulseColor.completed
        }
    }

    var body: some View {
        HStack(spacing: PulseSpacing.s2) {
            if let color = dotColor {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
                    .breathing(agent?.status != .idle)
            } else if tab.agentId != nil {
                Image(systemName: "cpu")
                    .font(.system(size: 9))
                    .foregroundStyle(isActive ? PulseColor.streaming : PulseColor.text3)
            } else {
                Image(systemName: "terminal")
                    .font(.system(size: 9))
                    .foregroundStyle(isActive ? PulseColor.streaming : PulseColor.text3)
            }

            Text(displayName)
                .font(PulseFont.meta)
                .fontWeight(isActive ? .semibold : .regular)
                .foregroundStyle(isActive ? PulseColor.text : PulseColor.text2)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(PulseColor.text3)
            }
            .buttonStyle(.plain)
            .opacity(isActive || isHovered ? 1 : 0.4)
        }
        .padding(.horizontal, PulseSpacing.s3)
        .padding(.vertical, PulseSpacing.s2)
        .background(
            RoundedRectangle(cornerRadius: PulseRadius.sm, style: .continuous)
                .fill(background)
        )
        .overlay(alignment: .bottom) {
            if isActive {
                Rectangle()
                    .fill(PulseColor.streaming)
                    .frame(height: 2)
                    .padding(.horizontal, PulseSpacing.s2)
            }
        }
        .onTapGesture(perform: onTap)
        .onHover { isHovered = $0 }
        .animation(PulseMotion.easeFast, value: isHovered)
        .animation(PulseMotion.ease, value: isActive)
    }

    private var background: Color {
        if isActive { return PulseColor.glass3 }
        if isHovered { return PulseColor.glass3.opacity(0.5) }
        return .clear
    }
}
