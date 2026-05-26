import SwiftUI

/// Full macOS window containing the tabbed terminal emulator.
struct TerminalWindowView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var accessManager: FolderAccessManager
    var isStandalone: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            if logMonitor.terminalTabs.isEmpty {
                emptyState
            } else {
                TerminalTabBar(
                    tabs: logMonitor.terminalTabs,
                    agents: logMonitor.agents,
                    recentSessions: logMonitor.recentSessions,
                    activeTabId: $logMonitor.activeTerminalTabId,
                    onCloseTab: { id in logMonitor.closeTerminal(for: id) },
                    onNewTab: { logMonitor.openNewTerminal() },
                    onOpenRecentSession: { session in logMonitor.openTerminalForRecentSession(session) }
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
        if isStandalone && !logMonitor.recentSessions.isEmpty {
            HStack(spacing: 0) {
                mainEmptyStateView
                
                Divider()
                    .background(PulseColor.divider)
                
                standaloneRecentSessionsPanel
            }
            .background(Color(NSColor.textBackgroundColor).opacity(0.02))
        } else {
            mainEmptyStateView
                .background(Color(NSColor.textBackgroundColor).opacity(0.02))
        }
    }

    @ViewBuilder
    private var mainEmptyStateView: some View {
        VStack(spacing: PulseSpacing.s5) {
            Spacer()
            
            // Concentric breathing rings matching design.html MainEmpty layout
            ConcentricBreatheView()
                .frame(width: 120, height: 120)
                .padding(.bottom, PulseSpacing.s2)
            
            VStack(spacing: PulseSpacing.s3) {
                Text("Quiet on every channel.")
                    .font(PulseFont.display)
                    .foregroundStyle(PulseColor.text)
                    .multilineTextAlignment(.center)
                
                Text("Pulse will wake up automatically when you start a Claude Code session here, or you can spawn one now.")
                    .font(PulseFont.body)
                    .foregroundStyle(PulseColor.text2)
                    .multilineTextAlignment(.center)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 400)
            }
            
            // Action Buttons
            HStack(spacing: PulseSpacing.s3) {
                Button(action: { logMonitor.openNewTerminal() }) {
                    HStack(spacing: 8) {
                        Image(systemName: "terminal.fill")
                            .font(.system(size: 13))
                        Text("Start new session")
                            .font(PulseFont.small)
                    }
                }
                .buttonStyle(.pulse(.primary))
                .keyboardShortcut("t", modifiers: [.command])
                
                Button(action: {
                    logMonitor.openNewTerminal()
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "eye.fill")
                            .font(.system(size: 13))
                        Text("Watch existing")
                            .font(PulseFont.small)
                    }
                }
                .buttonStyle(.pulse(.secondary))
            }
            
            // Listening Badge
            HStack(spacing: 8) {
                Circle()
                    .fill(PulseColor.idle)
                    .frame(width: 6, height: 6)
                Text("Listening on ~/.claude/projects  ·  every 2s")
                    .font(PulseFont.meta)
                    .foregroundStyle(PulseColor.text3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(PulseColor.glass2)
            .cornerRadius(PulseRadius.pill)
            .overlay(
                RoundedRectangle(cornerRadius: PulseRadius.pill)
                    .stroke(PulseColor.hairline, lineWidth: 0.5)
            )
            .padding(.top, PulseSpacing.s2)
            
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var standaloneRecentSessionsPanel: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s3) {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundStyle(PulseColor.text3)
                Text("Recent Sessions")
                    .font(PulseFont.h2)
                    .foregroundStyle(PulseColor.text2)
                Spacer()
            }
            .padding(.horizontal, PulseSpacing.s4)
            .padding(.top, PulseSpacing.s4)
            
            ScrollView {
                VStack(spacing: PulseSpacing.s2) {
                    ForEach(logMonitor.recentSessions) { session in
                        RecentSessionRow(session: session)
                            .background(PulseColor.glass3.opacity(0.3))
                            .cornerRadius(PulseRadius.sm)
                    }
                }
                .padding(.horizontal, PulseSpacing.s4)
            }
        }
        .frame(width: 320)
        .background(PulseColor.glass1)
    }
}

// MARK: - Concentric Breathing Circles View

struct ConcentricBreatheView: View {
    @State private var animate = false

    var body: some View {
        ZStack {
            ForEach(1...3, id: \.self) { i in
                Circle()
                    .stroke(PulseColor.idle.opacity(0.5 - Double(i) * 0.12), lineWidth: 0.5)
                    .frame(width: CGFloat(36 + i * 24), height: CGFloat(36 + i * 24))
                    .scaleEffect(animate ? 1.04 : 0.96)
                    .opacity(animate ? 1.0 : 0.55)
                    .animation(
                        Animation.easeInOut(duration: 2.6 + Double(i) * 0.4)
                            .repeatForever(autoreverses: true)
                            .delay(Double(i) * 0.2),
                        value: animate
                    )
            }
            
            Circle()
                .fill(PulseColor.idle)
                .frame(width: 18, height: 18)
                .scaleEffect(animate ? 1.04 : 0.96)
                .opacity(animate ? 1.0 : 0.55)
                .animation(
                    Animation.easeInOut(duration: 2.6)
                        .repeatForever(autoreverses: true),
                    value: animate
                )
        }
        .onAppear {
            animate = true
        }
    }
}
