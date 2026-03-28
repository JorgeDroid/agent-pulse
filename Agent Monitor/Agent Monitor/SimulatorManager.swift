import AppKit
import Combine
import UniformTypeIdentifiers

class SimulatorManager: ObservableObject {
    @Published var isTesting: Bool = false
    @Published var testFolderURL: URL? = nil
    
    private var simulationTimer: Timer?
    private let simulatedLineDelay: TimeInterval = 0.5
    
    func startTestMode() {
        let openPanel = NSOpenPanel()
        openPanel.message = "Select a Claude '.jsonl' file to replay for Test Mode."
        openPanel.prompt = "Replay"
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = false
        openPanel.allowedContentTypes = [.json, .plainText, .data]
        openPanel.allowsOtherFileTypes = true
        
        NSApp.activate(ignoringOtherApps: true)
        
        if openPanel.runModal() == .OK, let selectedURL = openPanel.url {
            startSimulation(from: selectedURL)
        }
    }
    
    func stopTestMode() {
        simulationTimer?.invalidate()
        simulationTimer = nil
        isTesting = false
        if let url = testFolderURL {
            try? FileManager.default.removeItem(at: url)
        }
    }
    
    private func startSimulation(from sourceURL: URL) {
        stopTestMode()
        
        guard let fileData = try? String(contentsOf: sourceURL, encoding: .utf8) else {
            print("Failed to read test file")
            return
        }
        
        var lines = fileData.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !lines.isEmpty else { return }
        
        // Setup temporary directory structure to mimic ~/.claude/projects/TEST-AGENT/
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ClaudeSimulator-\(UUID().uuidString)")
        let projectDir = tempDir.appendingPathComponent("TestAgent")
        
        do {
            try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
            let outputURL = projectDir.appendingPathComponent("session.jsonl")
            FileManager.default.createFile(atPath: outputURL.path, contents: nil)
            
            self.testFolderURL = tempDir
            self.isTesting = true
            
            guard let fileHandle = try? FileHandle(forWritingTo: outputURL) else { return }
            
            simulationTimer = Timer.scheduledTimer(withTimeInterval: simulatedLineDelay, repeats: true) { [weak self] timer in
                guard self != nil else { timer.invalidate(); return }
                
                if lines.isEmpty {
                    timer.invalidate()
                    _ = try? fileHandle.close()
                    // End of simulated data
                    return
                }
                
                let line = lines.removeFirst()
                if let data = (line + "\n").data(using: .utf8) {
                    _ = try? fileHandle.seekToEnd()
                    fileHandle.write(data)
                }
            }
            
        } catch {
            print("Failed to prepare test simulation folder: \(error)")
        }
    }
}
