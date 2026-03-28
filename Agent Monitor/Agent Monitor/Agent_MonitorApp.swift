import SwiftUI

@main
struct Agent_MonitorApp: App {
    @StateObject private var accessManager = FolderAccessManager()
    @StateObject private var logMonitor = ClaudeLogMonitor()
    @StateObject private var simulator = SimulatorManager()
    @StateObject private var floatingManager = FloatingWindowManager()
    
    var body: some Scene {
        MenuBarExtra("Agent Monitor", systemImage: "cpu") {
            ContentView()
                .environmentObject(accessManager)
                .environmentObject(logMonitor)
                .environmentObject(simulator)
                .environmentObject(floatingManager)
        }
        .menuBarExtraStyle(.window)
    }
}

