import SwiftUI
import AppKit

@main
struct Agent_PulseApp: App {
    @StateObject private var accessManager = FolderAccessManager()
    @StateObject private var logMonitor = ClaudeLogMonitor()
    @StateObject private var simulator = SimulatorManager()
    @StateObject private var floatingManager = FloatingWindowManager()

    init() {
        FontRegistrar.registerBundledFonts()
    }

    var menuBarIcon: String {
        if logMonitor.agents.contains(where: { $0.status == .needsApproval }) {
            return "exclamationmark.circle.fill"
        } else if logMonitor.agents.contains(where: { $0.status == .active }) {
            return "waveform.path.ecg"
        } else {
            return "waveform.path"
        }
    }

    var body: some Scene {
        // MARK: - Main Terminal Window
        WindowGroup("Agent Pulse Terminal", id: "terminal") {
            TerminalWindowView()
                .environmentObject(accessManager)
                .environmentObject(logMonitor)
                .environmentObject(simulator)
                .environmentObject(floatingManager)
                .onAppear {
                    logMonitor.requestNotificationPermission()
                    if let url = accessManager.monitoredFolderURL {
                        logMonitor.startMonitoring(in: url)
                    }
                    // Auto-show the floating agent monitor overlay
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        floatingManager.showOnLaunch(
                            accessManager: accessManager,
                            logMonitor: logMonitor,
                            simulator: simulator,
                            openTerminalWindow: { openTerminalWindow() }
                        )
                    }
                }
                .onChange(of: accessManager.monitoredFolderURL) { _, newURL in
                    if !simulator.isTesting, let url = newURL {
                        logMonitor.startMonitoring(in: url)
                    }
                }
                .onChange(of: simulator.testFolderURL) { _, newURL in
                    if let testURL = newURL {
                        logMonitor.startMonitoring(in: testURL)
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 800, height: 500)
        .commands {
            CommandGroup(after: .newItem) {
                Button("New Terminal") {
                    logMonitor.openNewTerminal()
                    openTerminalWindow()
                }
                .keyboardShortcut("t", modifiers: [.command])

                Button("Open Terminal Window") {
                    openTerminalWindow()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])

                Button("Open Dashboard") {
                    openDashboardWindow()
                }
                .keyboardShortcut("d", modifiers: [.command])
            }
        }

        // MARK: - Dashboard Window (full agent list view)
        WindowGroup("Agent Pulse Dashboard", id: "dashboard") {
            ContentView()
                .environmentObject(accessManager)
                .environmentObject(logMonitor)
                .environmentObject(simulator)
                .environmentObject(floatingManager)
        }
        .windowStyle(.titleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 480, height: 640)

        // MARK: - Menu Bar Status Icon
        MenuBarExtra("Agent Pulse", systemImage: menuBarIcon) {
            MenuBarMenuView()
                .environmentObject(accessManager)
                .environmentObject(logMonitor)
                .environmentObject(simulator)
                .environmentObject(floatingManager)
        }
        .menuBarExtraStyle(.menu)
    }

    /// Brings the Dashboard window forward, opening it if needed.
    private func openDashboardWindow() {
        if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "dashboard" }) {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Opens (or focuses) the terminal WindowGroup.
    private func openTerminalWindow() {
        if let window = NSApp.windows.first(where: { $0.title.contains("Terminal") || $0.identifier?.rawValue == "terminal" }) {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            // Fallback: open via environment
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

// MARK: - Minimal Menu Bar Menu

struct MenuBarMenuView: View {
    @EnvironmentObject var logMonitor: ClaudeLogMonitor
    @EnvironmentObject var simulator: SimulatorManager
    @EnvironmentObject var floatingManager: FloatingWindowManager
    @EnvironmentObject var accessManager: FolderAccessManager

    var activeCount: Int { logMonitor.agents.filter { $0.status == .active }.count }
    var approvalCount: Int { logMonitor.agents.filter { $0.status == .needsApproval }.count }

    var body: some View {
        Group {
            // Summary
            if logMonitor.agents.isEmpty {
                Text("No active agents")
                    .foregroundStyle(PulseColor.text3)
            } else {
                if activeCount > 0 {
                    Label("\(activeCount) agent\(activeCount == 1 ? "" : "s") running", systemImage: "waveform.path.ecg")
                }
                if approvalCount > 0 {
                    Label("\(approvalCount) need\(approvalCount == 1 ? "s" : "") approval", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(PulseColor.approval)
                }
            }

            Divider()

            Button("Open Dashboard") {
                NSApp.activate(ignoringOtherApps: true)
                if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "dashboard" }) {
                    window.makeKeyAndOrderFront(nil)
                }
            }
            .keyboardShortcut("d", modifiers: [.command])

            Button("Open Terminal Window") {
                NSApp.activate(ignoringOtherApps: true)
                if let window = NSApp.windows.first(where: { $0.title.contains("Terminal") }) {
                    window.makeKeyAndOrderFront(nil)
                }
            }

            Button(floatingManager.isFloating ? "Hide Monitor Overlay" : "Show Monitor Overlay") {
                if floatingManager.isFloating {
                    floatingManager.hide()
                } else {
                    floatingManager.showOnLaunch(
                        accessManager: accessManager,
                        logMonitor: logMonitor,
                        simulator: simulator,
                        openTerminalWindow: {
                            if let window = NSApp.windows.first(where: { $0.title.contains("Terminal") }) {
                                window.makeKeyAndOrderFront(nil)
                            }
                        }
                    )
                }
            }

            Divider()

            Button("Quit Agent Pulse") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
