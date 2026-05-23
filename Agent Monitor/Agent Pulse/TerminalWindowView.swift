import SwiftUI

/// Full macOS window containing the tabbed terminal emulator.
struct TerminalWindowView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var accessManager: FolderAccessManager

    var body: some View {
        VStack(spacing: 0) {
            if logMonitor.terminalTabs.isEmpty {
                // Placeholder when no terminal is open yet
                VStack(spacing: 0) {
                    if !logMonitor.recentSessions.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundColor(.secondary)
                                Text("Recent Sessions")
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 24)

                            ScrollView {
                                VStack(spacing: 2) {
                                    ForEach(logMonitor.recentSessions) { session in
                                        RecentSessionRow(session: session)
                                            .background(Color(NSColor.controlBackgroundColor).opacity(0.3))
                                            .cornerRadius(6)
                                    }
                                }
                                .padding(.horizontal, 24)
                            }
                            .frame(maxHeight: 220)
                        }
                        .padding(.top, 20)
                    }

                    Spacer()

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

                    Spacer()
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

                // Terminal view filling the rest of the window.
                // `.id(activeId)` forces SwiftUI to create a fresh NSView (and run
                // makeNSView → launcher.setup) per tab; otherwise it recycles the
                // previous tab's terminal and the launcher never attaches.
                if let activeId = logMonitor.activeTerminalTabId,
                   let launcher = logMonitor.getLauncher(for: activeId) {
                    NativeTerminalView(launcher: launcher)
                        .id(activeId)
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
