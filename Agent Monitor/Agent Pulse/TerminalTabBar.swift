import SwiftUI

struct TerminalTabBar: View {
    let tabs: [TerminalTab]
    let agents: [Agent]
    @Binding var activeTabId: String?
    let onCloseTab: (String) -> Void
    let onNewTab: () -> Void

    private func liveAgent(for tab: TerminalTab) -> Agent? {
        if let agentId = tab.agentId {
            return agents.first(where: { $0.id == agentId })
        }
        // For standalone tabs: mirror the only active agent when unambiguous
        let activeAgents = agents.filter { $0.status != .idle }
        return activeAgents.count == 1 ? activeAgents.first : nil
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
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
                .padding(.horizontal, 10)
            }

            Divider()
                .frame(height: 20)
                .padding(.horizontal, 4)

            // New terminal "+" button
            Button(action: onNewTab) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("New Terminal (⌘T)")
            .padding(.trailing, 8)
        }
        .frame(height: 38)
        .background(.ultraThinMaterial)
    }
}

struct TerminalTabButton: View {
    let tab: TerminalTab
    let agent: Agent?
    let isActive: Bool
    let onTap: () -> Void
    let onClose: () -> Void

    var displayName: String {
        agent?.projectName ?? tab.agentName
    }

    var dotColor: Color? {
        guard let agent else { return nil }
        switch agent.status {
        case .active: return .green
        case .idle: return Color.blue.opacity(0.6)
        case .needsApproval: return .red
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            if let color = dotColor {
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
            } else if tab.agentId != nil {
                Image(systemName: "cpu")
                    .font(.system(size: 9))
                    .foregroundColor(isActive ? .blue : .secondary)
            } else {
                Image(systemName: "terminal")
                    .font(.system(size: 9))
                    .foregroundColor(isActive ? .green : .secondary)
            }

            Text(displayName)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular))

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.plain)
            .opacity(isActive ? 1 : 0.5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isActive ? Color.blue.opacity(0.15) : Color.white.opacity(0.05))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isActive ? Color.blue.opacity(0.3) : Color.clear, lineWidth: 1)
        )
        .onTapGesture(perform: onTap)
    }
}
