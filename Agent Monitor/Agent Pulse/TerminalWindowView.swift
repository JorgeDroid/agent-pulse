import SwiftUI

/// Full macOS window containing the tabbed terminal emulator.
struct TerminalWindowView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var accessManager: FolderAccessManager

    var body: some View {
        VStack(spacing: 0) {
            if logMonitor.terminalTabs.isEmpty {
                emptyState
            } else {
                TerminalTabBar(
                    tabs: logMonitor.terminalTabs,
                    agents: logMonitor.agents,
                    activeTabId: $logMonitor.activeTerminalTabId,
                    onCloseTab: { id in logMonitor.closeTerminal(for: id) },
                    onNewTab: { logMonitor.openNewTerminal() }
                )

                Divider().background(PulseColor.divider)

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

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 0) {
            if !logMonitor.recentSessions.isEmpty {
                VStack(alignment: .leading, spacing: PulseSpacing.s2) {
                    HStack {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(PulseColor.text3)
                        Text("Recent Sessions")
                            .font(PulseFont.h2)
                            .foregroundStyle(PulseColor.text2)
                        Spacer()
                    }
                    .padding(.horizontal, PulseSpacing.s5)

                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(logMonitor.recentSessions) { session in
                                RecentSessionRow(session: session)
                                    .background(PulseColor.glass3.opacity(0.3))
                                    .cornerRadius(PulseRadius.sm)
                            }
                        }
                        .padding(.horizontal, PulseSpacing.s5)
                    }
                    .frame(maxHeight: 220)
                }
                .padding(.top, PulseSpacing.s5)
            }

            Spacer()

            VStack(spacing: PulseSpacing.s5) {
                Image(systemName: "terminal")
                    .font(.system(size: 52))
                    .foregroundStyle(PulseColor.text4)
                Text("No Terminal Sessions")
                    .font(PulseFont.display)
                    .foregroundStyle(PulseColor.text2)
                Text("Click an agent in the monitor overlay, or press the button below to open a shell.")
                    .font(PulseFont.body)
                    .foregroundStyle(PulseColor.text3)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                Button(action: { logMonitor.openNewTerminal() }) {
                    Label("New Terminal", systemImage: "plus")
                }
                .buttonStyle(.pulse(.primary))
                .keyboardShortcut("t", modifiers: [.command])
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(NSColor.textBackgroundColor).opacity(0.03))
    }
}
