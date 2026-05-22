import AppKit
import Combine
import UniformTypeIdentifiers

class SimulatorManager: ObservableObject {
    @Published var isTesting: Bool = false
    @Published var testFolderURL: URL? = nil
    @Published var playbackSpeed: Double = 1.0
    @Published var linesProcessed: Int = 0
    @Published var totalLines: Int = 0
    
    private var simulationTimer: Timer?
    private var pendingLines: [String] = []
    private var fileHandle: FileHandle?
    
    let speedOptions: [Double] = [0.5, 1.0, 2.0, 4.0]
    
    var baseDelay: TimeInterval { 0.5 }
    var currentDelay: TimeInterval { baseDelay / playbackSpeed }
    
    func cycleSpeed() {
        guard let idx = speedOptions.firstIndex(of: playbackSpeed) else {
            playbackSpeed = 1.0
            restartTimer()
            return
        }
        let nextIdx = (idx + 1) % speedOptions.count
        playbackSpeed = speedOptions[nextIdx]
        restartTimer()
    }

    func setPlaybackSpeed(_ speed: Double) {
        guard speedOptions.contains(where: { abs($0 - speed) < 0.01 }) else {
            return
        }
        playbackSpeed = speed
        restartTimer()
        PulseLogger.info("Playback speed set to \(String(format: "%.1f", speed))x", category: .ui)
    }
    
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
        if let fh = fileHandle {
            _ = try? fh.close()
            fileHandle = nil
        }
        isTesting = false
        linesProcessed = 0
        totalLines = 0
        pendingLines = []
        if let url = testFolderURL {
            try? FileManager.default.removeItem(at: url)
        }
    }
    
    private func restartTimer() {
        simulationTimer?.invalidate()
        guard isTesting, !pendingLines.isEmpty else { return }
        
        simulationTimer = Timer.scheduledTimer(withTimeInterval: currentDelay, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            self.feedNextLine()
        }
    }
    
    private func feedNextLine() {
        guard !pendingLines.isEmpty, let fh = fileHandle else {
            simulationTimer?.invalidate()
            if let fh = fileHandle { _ = try? fh.close() }
            return
        }
        
        let line = pendingLines.removeFirst()
        linesProcessed += 1
        if let data = (line + "\n").data(using: .utf8) {
            _ = try? fh.seekToEnd()
            fh.write(data)
        }
    }
    
    private func startSimulation(from sourceURL: URL) {
        stopTestMode()
        
        guard let fileData = try? String(contentsOf: sourceURL, encoding: .utf8) else {
            PulseLogger.error("Failed to read test file from \(sourceURL.path)", category: .error)
            return
        }
        
        pendingLines = fileData.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !pendingLines.isEmpty else { return }
        totalLines = pendingLines.count
        
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ClaudeSimulator-\(UUID().uuidString)")
        let projectDir = tempDir.appendingPathComponent("projects").appendingPathComponent("TestAgent")
        
        do {
            try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
            let outputURL = projectDir.appendingPathComponent("session.jsonl")
            FileManager.default.createFile(atPath: outputURL.path, contents: nil)
            
            self.testFolderURL = tempDir
            self.isTesting = true
            
            guard let fh = try? FileHandle(forWritingTo: outputURL) else { return }
            self.fileHandle = fh
            
            restartTimer()
            
        } catch {
            PulseLogger.error("Failed to prepare test simulation folder", category: .error, error: error)
        }
    }
}

