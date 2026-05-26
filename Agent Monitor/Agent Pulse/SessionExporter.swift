import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class SessionExporter {
    
    static func exportSession(for agent: Agent, logMonitor: ClaudeLogMonitor, window: NSWindow? = nil) {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let dateStr = formatter.string(from: Date())
        let safeProjectName = agent.projectName
            .replacingOccurrences(of: " ", with: "_")
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .joined()
        let defaultName = "AgentPulse-Session-\(safeProjectName)-\(dateStr).zip"
        
        let savePanel = NSSavePanel()
        savePanel.title = "Export Agent Session"
        savePanel.allowedContentTypes = [.zip]
        savePanel.nameFieldStringValue = defaultName
        savePanel.prompt = "Export"
        
        NSApp.activate(ignoringOtherApps: true)
        
        let result: NSApplication.ModalResponse
        if let win = window {
            // If window is passed, run as sheet
            let group = DispatchGroup()
            group.enter()
            var modalRes: NSApplication.ModalResponse = .cancel
            savePanel.beginSheetModal(for: win) { res in
                modalRes = res
                group.leave()
            }
            group.wait()
            result = modalRes
        } else {
            result = savePanel.runModal()
        }
        
        guard result == .OK, let destinationURL = savePanel.url else {
            PulseLogger.info("Session export cancelled by user", category: .ui)
            return
        }
        
        PulseLogger.info("Exporting session to \(destinationURL.path)...", category: .ui)
        PulseTrace.start("session_export")
        
        // Execute file staging and zipping asynchronously
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let tempDir = fm.temporaryDirectory.appendingPathComponent("AgentPulse-Export-\(UUID().uuidString)")
            
            do {
                try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
                
                // 1. Write report.md
                let reportURL = tempDir.appendingPathComponent("session_report.md")
                let reportContent = generateMarkdownReport(for: agent)
                try reportContent.write(to: reportURL, atomically: true, encoding: .utf8)
                
                // 2. Write timeline_events.json
                let timelineURL = tempDir.appendingPathComponent("timeline_events.json")
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                let timelineData = try encoder.encode(agent.timelineEvents)
                try timelineData.write(to: timelineURL)
                
                // 3. Resolve and copy newest .jsonl log
                let jsonlFiles = logMonitor.jsonlFiles(forAgentId: agent.id)
                if let newestJsonl = jsonlFiles.first {
                    let logDestURL = tempDir.appendingPathComponent("session_log.jsonl")
                    try fm.copyItem(at: newestJsonl, to: logDestURL)
                } else {
                    PulseLogger.warning("No JSONL logs found for agent \(agent.id) during export", category: .ui)
                }
                
                // 4. Zip the folder using ditto
                if fm.fileExists(atPath: destinationURL.path) {
                    try fm.removeItem(at: destinationURL)
                }
                
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                process.arguments = ["-c", "-k", tempDir.path, destinationURL.path]
                
                try process.run()
                process.waitUntilExit()
                
                // Cleanup temp folder
                try? fm.removeItem(at: tempDir)
                
                // Metrics & completion trace
                PulseMetrics.increment("session_exports_total")
                PulseLogger.info("Session exported successfully to \(destinationURL.path)", category: .ui)
                
                DispatchQueue.main.async {
                    PulseTrace.end("session_export")
                    showSuccessAlert(projectName: agent.projectName, destination: destinationURL)
                }
                
            } catch {
                PulseLogger.error("Failed to export session", category: .error, error: error)
                // Cleanup temp folder in case of error
                try? fm.removeItem(at: tempDir)
                
                DispatchQueue.main.async {
                    PulseTrace.end("session_export")
                    showFailureAlert(error: error)
                }
            }
        }
    }
    
    private static func generateMarkdownReport(for agent: Agent) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        let stamp = formatter.string(from: Date())
        
        var md = """
        # Agent Pulse Session Report
        
        Generated on: \(stamp)
        
        ## Agent Information
        - **Project Name:** \(agent.projectName)
        - **Agent ID:** `\(agent.id)`
        - **Source:** \(agent.source.displayName) (\(agent.source.icon))
        - **Status:** \(agent.status.rawValue)
        - **Control Mode:** \(agent.controlMode == .owned ? "Owned (Interactive)" : "Watching (System)")
        - **Last Updated:** \(formatter.string(from: agent.lastUpdate))
        
        """
        
        if !agent.activeToolIds.isEmpty {
            md += "\n## Active Tools\n"
            for id in agent.activeToolIds {
                if let desc = agent.activeToolDescriptions[id] {
                    md += "- `\(id)`: \(desc)\n"
                } else {
                    md += "- `\(id)`\n"
                }
            }
        }
        
        md += "\n## Activity Timeline\n\n"
        if agent.timelineEvents.isEmpty {
            md += "*(No events logged in this session)*\n"
        } else {
            md += "| Time | Type | Event | Details |\n"
            md += "|---|---|---|---|\n"
            let timeFormatter = DateFormatter()
            timeFormatter.dateFormat = "HH:mm:ss"
            
            for event in agent.timelineEvents {
                let timeStr = timeFormatter.string(from: event.timestamp)
                let typeStr = event.type.rawValue
                let titleStr = event.title.replacingOccurrences(of: "|", with: "\\|")
                let detailStr = (event.detail ?? "")
                    .replacingOccurrences(of: "\n", with: "<br>")
                    .replacingOccurrences(of: "|", with: "\\|")
                md += "| \(timeStr) | **\(typeStr)** | \(titleStr) | \(detailStr) |\n"
            }
        }
        
        md += """
        
        ---
        *Echoed by Agent Pulse — Every Thought, Echoed.*
        """
        return md
    }
    
    private static func showSuccessAlert(projectName: String, destination: URL) {
        let alert = NSAlert()
        alert.messageText = "Session Exported Successfully"
        alert.informativeText = "The session for '\(projectName)' has been exported to:\n\(destination.lastPathComponent)\n\nWould you like to reveal it in Finder?"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Reveal in Finder")
        alert.addButton(withTitle: "Dismiss")
        
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.selectFile(destination.path, inFileViewerRootedAtPath: "")
        }
    }
    
    private static func showFailureAlert(error: Error) {
        let alert = NSAlert()
        alert.messageText = "Export Failed"
        alert.informativeText = "An error occurred while exporting the session:\n\(error.localizedDescription)"
        alert.alertStyle = .critical
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
