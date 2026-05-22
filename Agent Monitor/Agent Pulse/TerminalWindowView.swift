import SwiftUI

/// Full macOS window containing the tabbed terminal emulator.
struct TerminalWindowView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var accessManager: FolderAccessManager

    var body: some View {
        VStack(spacing: 0) {
            if logMonitor.terminalTabs.isEmpty {
                // Placeholder when no terminal is open yet
                VStack(spacing: 20) {
                    Image(systemName: "terminal")
                        .font(.system(size: 52))
                        .foregroundColor(.secondary.opacity(0.4))
                    Text("No Terminal Sessions")
                        .font(.title2)
                        .foregroundColor(.secondary)
                    Text("Click an agent in the monitor overlay, or press the button below to open a shell.")
                        .font(.callout)
                        .foregroundColor(.secondary.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)
                    Button(action: { logMonitor.openNewTerminal() }) {
                        Label("New Terminal", systemImage: "plus")
                            .font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("t", modifiers: [.command])
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.textBackgroundColor).opacity(0.03))
            } else {
                // Tab bar across the top
                TerminalTabBar(
                    tabs: logMonitor.terminalTabs,
                    agents: logMonitor.agents,
                    activeTabId: $logMonitor.activeTerminalTabId,
                    onCloseTab: { id in logMonitor.closeTerminal(for: id) },
                    onNewTab: { logMonitor.openNewTerminal() }
                )

                Divider()

                // Terminal view filling the rest of the window
                if let activeId = logMonitor.activeTerminalTabId,
                   let launcher = logMonitor.getLauncher(for: activeId) {
                    NativeTerminalView(launcher: launcher)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                } else {
                    Color.black
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .frame(minWidth: Constants.UI.terminalWindowMinWidth, minHeight: Constants.UI.terminalWindowMinHeight)
        .background(Color(NSColor.windowBackgroundColor))
    }
}
