import SwiftUI
import AppKit

@main
struct Agent_PulseApp: App {
    @StateObject private var accessManager = FolderAccessManager()
    @StateObject private var logMonitor = ClaudeLogMonitor()
    @StateObject private var simulator = SimulatorManager()
    @StateObject private var floatingManager = FloatingWindowManager()
    @StateObject private var anomalyDetector = AnomalyDetector()

    init() {
        FontRegistrar.registerBundledFonts()
    }

    var menuBarIconName: String {
        if logMonitor.agents.contains(where: { $0.status == .needsApproval }) {
            return "MenuBarIconWithEcho"
        } else {
            return "MenuBarIcon"
        }
    }

    var body: some Scene {
        // MARK: - Main Terminal Window
        WindowGroup("Agent Pulse Terminal", id: "terminal") {
            TerminalWindowView(isStandalone: true)
                .environmentObject(accessManager)
                .environmentObject(logMonitor)
                .environmentObject(simulator)
                .environmentObject(floatingManager)
                .onAppear {
                    logMonitor.requestNotificationPermission()
                    if let url = accessManager.monitoredFolderURL {
                        logMonitor.startMonitoring(in: url)
                    }
                    anomalyDetector.start(
                        logMonitor: logMonitor,
                        floatingManager: floatingManager,
                        simulator: simulator
                    )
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
            PulseCommands(
                logMonitor: logMonitor,
                floatingManager: floatingManager,
                simulator: simulator
            )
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
        .defaultSize(width: 1160, height: 700)

        // MARK: - Menu Bar Status Icon
        MenuBarExtra("Agent Pulse", image: menuBarIconName) {
            MenuBarMenuView()
                .environmentObject(accessManager)
                .environmentObject(logMonitor)
                .environmentObject(simulator)
                .environmentObject(floatingManager)
        }
        .menuBarExtraStyle(.menu)
    }

    /// Focuses or opens the terminal WindowGroup.
    private func openTerminalWindow() {
        if let window = NSApp.windows.first(where: { $0.title.contains("Terminal") || $0.identifier?.rawValue == "terminal" }) {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

// MARK: - App Commands Struct

struct PulseCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var logMonitor: ClaudeLogMonitor
    @ObservedObject var floatingManager: FloatingWindowManager
    @ObservedObject var simulator: SimulatorManager

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Terminal") {
                logMonitor.openNewTerminal()
                openWindow(id: "terminal")
            }
            .keyboardShortcut("t", modifiers: [.command])

            Button("Open Terminal Window") {
                openWindow(id: "terminal")
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])

            Button("Open Dashboard") {
                openWindow(id: "dashboard")
            }
            .keyboardShortcut("d", modifiers: [.command])

            Divider()

            Button("Report Bug…") {
                BugReporter.capture(
                    focal: nil,
                    logMonitor: logMonitor,
                    floatingManager: floatingManager,
                    simulator: simulator
                )
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
        }
    }
}

// MARK: - Minimal Menu Bar Menu

struct MenuBarMenuView: View {
    @Environment(\.openWindow) private var openWindow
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
                openWindow(id: "dashboard")
            }
            .keyboardShortcut("d", modifiers: [.command])

            Button("Open Terminal Window") {
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "terminal")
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
                            openWindow(id: "terminal")
                        }
                    )
                }
            }

            Divider()

            Button("Report Bug…") {
                BugReporter.capture(
                    focal: nil,
                    logMonitor: logMonitor,
                    floatingManager: floatingManager,
                    simulator: simulator
                )
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])

            Button("Quit Agent Pulse") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
