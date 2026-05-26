import Foundation
import Combine

class AntigravityMonitor: ObservableObject, AgentMonitorProtocol {
    @Published var agents: [Agent] = []
    @Published var recentSessions: [RecentSession] = []
    
    private var fileOffsets: [String: UInt64] = [:]
    private var fileToAgentID: [String: String] = [:]
    private var agentMap: [String: Agent] = [:]
    private var pollTimer: Timer?
    private var monitoredRootURL: URL?
    private var projectRootURL: URL?
    private let monitorQueue = DispatchQueue(label: "com.agent.pulse.antigravity", qos: .userInitiated)
    
    weak var terminalResolver: TerminalResolver?
    private var observedAgentTabs: Set<String> = []
    private var cancellables = Set<AnyCancellable>()
    
    func startMonitoring(in rootURL: URL) {
        stopMonitoring()
        projectRootURL = rootURL
        
        // Resolve agy home path: ~/.gemini/antigravity-cli/brain
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let brainURL = homeDir.appendingPathComponent(".gemini/antigravity-cli/brain")
        monitoredRootURL = brainURL
        
        // Check if brain folder exists
        var isDir: ObjCBool = false
        if !FileManager.default.fileExists(atPath: brainURL.path, isDirectory: &isDir) || !isDir.boolValue {
            PulseLogger.warning("Antigravity brain directory does not exist: \(brainURL.path)", category: .antigravity)
            return
        }
        
        PulseLogger.info("Starting Antigravity monitor in: \(brainURL.path)", category: .antigravity)
        
        // Perform initial scan in background
        monitorQueue.async { [weak self] in
            self?.scanDirectory(initial: true)
        }
        
        // Setup polling timer (every 2s is enough and lightweight)
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.monitorQueue.async {
                self?.scanDirectory(initial: false)
            }
        }
    }
    
    func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        PulseLogger.info("Stopped Antigravity monitoring", category: .antigravity)
    }
    
    // MARK: - AgentMonitorProtocol Conformances
    
    func approveAgent(_ agentId: String) -> Bool {
        guard let agent = agentMap[agentId], agent.controlMode == .owned else { return false }
        if let launcher = terminalResolver?.resolveLauncher(for: agentId) {
            launcher.send(text: "y\n")
            PulseMetrics.increment("approvalsSent")
            PulseLogger.info("PTY approval sent: 'y\n' for Antigravity (\(agentId))", category: .antigravity)
            
            if var updatedAgent = self.agentMap[agentId] {
                updatedAgent.pendingApprovals.removeAll()
                updatedAgent.status = .active
                self.agentMap[agentId] = updatedAgent
                self.publishState()
            }
            return true
        }
        return false
    }
    
    func cancelApproval(for agentId: String) -> Bool {
        guard let agent = agentMap[agentId], agent.controlMode == .owned else { return false }
        if let launcher = terminalResolver?.resolveLauncher(for: agentId) {
            launcher.send(text: "n\n")
            PulseLogger.info("PTY approval cancelled: sent 'n\n' for Antigravity (\(agentId))", category: .antigravity)
            
            if var updatedAgent = self.agentMap[agentId] {
                updatedAgent.pendingApprovals.removeAll()
                if updatedAgent.status == .needsApproval {
                    updatedAgent.status = .active
                }
                self.agentMap[agentId] = updatedAgent
                self.publishState()
            }
            return true
        }
        return false
    }
    
    func sendApprovalOption(_ option: ApprovalOption, for agentId: String) -> Bool {
        return approveAgent(agentId)
    }
    
    func ensureOwnedBridge(for agentId: String, tabId: String, launcher: TerminalLauncher) -> Bool {
        guard var agent = agentMap[agentId] else { return false }
        agent.controlMode = .owned
        agentMap[agentId] = agent
        publishState()
        
        observeLiveState(for: agentId, tabId: tabId, launcher: launcher)
        return true
    }
    
    private func publishState() {
        let sortedAgents = Array(self.agentMap.values).sorted { $0.lastUpdate > $1.lastUpdate }
        DispatchQueue.main.async {
            self.agents = sortedAgents
        }
    }
    
    private func observeLiveState(for agentId: String, tabId: String, launcher: TerminalLauncher) {
        let key = "\(agentId):\(tabId)"
        guard !observedAgentTabs.contains(key) else { return }
        observedAgentTabs.insert(key)
        
        launcher.$liveState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self = self, var agent = self.agentMap[agentId],
                      agent.controlMode == .owned else { return }
                
                switch state {
                case .needsApproval(let prompt):
                    let approval = PendingApproval(
                        id: UUID().uuidString,
                        toolName: "Prompt",
                        description: prompt.questionLine,
                        rawInput: [:],
                        timestamp: Date(),
                        source: .ownedTerminal(prompt: prompt)
                    )
                    agent.pendingApprovals = [approval]
                    agent.status = .needsApproval
                    self.agentMap[agentId] = agent
                    self.publishState()
                    PulseLogger.info("Antigravity Buffer detector: needsApproval (\(prompt.options.count) options)", category: .antigravity)
                    
                case .startup, .streaming, .quiet:
                    let hadOwnedApproval: Bool
                    if let primary = agent.primaryApproval, case .ownedTerminal = primary.source {
                        hadOwnedApproval = true
                    } else {
                        hadOwnedApproval = false
                    }
                    
                    let isIdle = (state == .startup) || (state == .quiet && agent.activeToolIds.isEmpty)
                    let newStatus: AgentStatus = isIdle ? .idle : .active
                    let needsUpdate = hadOwnedApproval || agent.status != newStatus
                    
                    if needsUpdate {
                        if hadOwnedApproval {
                            agent.pendingApprovals.removeAll()
                        }
                        agent.status = newStatus
                        self.agentMap[agentId] = agent
                        self.publishState()
                    }
                }
            }
            .store(in: &cancellables)
            
        launcher.$isRunning
            .receive(on: DispatchQueue.main)
            .sink { [weak self] running in
                guard let self = self, var agent = self.agentMap[agentId],
                      agent.controlMode == .owned else { return }
                
                let changed = (agent.isTerminalRunning != running)
                agent.isTerminalRunning = running
                
                if !running && agent.status != .completed {
                    let previous = agent.status
                    agent.status = .completed
                    agent.pendingApprovals.removeAll()
                    PulseMetrics.increment("agentCompletedExited")
                    PulseLogger.info("Antigravity transition \(agentId): \(previous) → .completed (process exited)", category: .antigravity)
                }
                
                if changed || !running {
                    self.agentMap[agentId] = agent
                    self.publishState()
                }
            }
            .store(in: &cancellables)
    }
    
    private func scanDirectory(initial: Bool) {
        guard let rootURL = monitoredRootURL else { return }
        
        do {
            let entries = try FileManager.default.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey]
            )
            
            var localRecent: [RecentSession] = []
            
            for entry in entries {
                let resources = try entry.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
                guard resources.isDirectory == true else { continue }
                
                let uuid = entry.lastPathComponent
                let transcriptURL = entry.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                
                guard FileManager.default.fileExists(atPath: transcriptURL.path) else { continue }
                
                // Fetch direct modification date and file size of transcript.jsonl
                let fileAttrs = try? transcriptURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                let modDate = fileAttrs?.contentModificationDate ?? resources.contentModificationDate ?? Date()
                let fileSize = UInt64(fileAttrs?.fileSize ?? 0)
                
                // Resolve session real workspace cwd, validating and rejecting internal .gemini paths
                var resolvedCwd = entry
                if let resolved = resolveAntigravitySessionCwd(sessionURL: entry), isValidProjectURL(resolved) {
                    resolvedCwd = resolved
                } else if let parsed = parseCwdFromTranscript(transcriptURL: transcriptURL), isValidProjectURL(parsed) {
                    resolvedCwd = parsed
                }
                
                // Add to recent sessions
                let projName: String
                if !isValidProjectURL(resolvedCwd) {
                    projName = "agy-" + String(uuid.prefix(8))
                } else {
                    projName = resolvedCwd.lastPathComponent
                }
                
                let recent = RecentSession(
                    id: uuid,
                    projectName: projName,
                    directoryURL: resolvedCwd,
                    lastActivity: modDate,
                    source: .terminal,
                    provider: .antigravity,
                    sessionId: uuid
                )
                localRecent.append(recent)
                
                // Process transcript if the size has changed, or if it hasn't been read yet (and is active)
                let lastOffset = fileOffsets[transcriptURL.path] ?? 0
                if lastOffset == 0 {
                    // On initial discovery, set starting offset to current file size
                    fileOffsets[transcriptURL.path] = fileSize
                    // Only warm-start (parse) files modified recently (last 5 minutes) to avoid flooding active widget
                    if Date().timeIntervalSince(modDate) < 300.0 {
                        processTranscript(uuid: uuid, fileURL: transcriptURL, projectName: projName)
                    }
                } else if fileSize != lastOffset {
                    if fileSize < lastOffset {
                        fileOffsets[transcriptURL.path] = 0
                    }
                    processTranscript(uuid: uuid, fileURL: transcriptURL, projectName: projName)
                }
            }
            
            let sortedRecent = localRecent.sorted { $0.lastActivity > $1.lastActivity }
            let sortedAgents = Array(self.agentMap.values).sorted { $0.lastUpdate > $1.lastUpdate }
            
            DispatchQueue.main.async {
                self.recentSessions = sortedRecent
                self.agents = sortedAgents
            }
            
        } catch {
            PulseLogger.error("Failed to scan Antigravity directory: \(error)", category: .antigravity)
        }
    }
    
    private func processTranscript(uuid: String, fileURL: URL, projectName: String) {
        let filePath = fileURL.path
        let offset = fileOffsets[filePath] ?? 0
        
        guard let fileHandle = try? FileHandle(forReadingFrom: fileURL) else { return }
        defer { try? fileHandle.close() }
        
        do {
            try fileHandle.seek(toOffset: offset)
            let data = fileHandle.readDataToEndOfFile()
            let newOffset = try fileHandle.offset()
            fileOffsets[filePath] = newOffset
            
            guard !data.isEmpty else { return }
            
            guard let contentStr = String(data: data, encoding: .utf8) else { return }
            let lines = contentStr.components(separatedBy: .newlines)
            
            var agent = agentMap[uuid] ?? Agent(
                id: uuid,
                projectName: projectName,
                source: .terminal,
                provider: .antigravity,
                status: .idle,
                lastUpdate: Date()
            )
            agent.projectName = projectName
            
            var events: [TimelineEvent] = agent.timelineEvents
            let decoder = JSONDecoder()
            
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                
                guard let recordData = trimmed.data(using: .utf8),
                      let record = try? decoder.decode(AgyJSONLRecord.self, from: recordData) else {
                    PulseLogger.warning("Failed to decode line in transcript \(uuid)", category: .antigravity)
                    continue
                }
                
                agent.lastUpdate = Date()
                
                // Map timeline events
                var eventType: TimelineEventType = .system
                if record.type == "USER_INPUT" {
                    eventType = .system
                    agent.status = .idle
                    agent.activeToolIds.removeAll()
                    agent.pendingApprovals.removeAll()
                } else if record.type == "PLANNER_RESPONSE" {
                    eventType = .thinking
                    agent.status = .active
                    
                    if let calls = record.tool_calls, !calls.isEmpty {
                        for call in calls {
                            agent.activeToolIds.insert(call.name)
                            agent.activeToolDescriptions[call.name] = call.toolSummary ?? "Executing \(call.name)"
                        }
                    }
                } else if record.status == "DONE" || record.status == "ERROR" {
                    eventType = .result
                    // Remove matching tools
                    let lowerType = record.type.lowercased()
                    agent.activeToolIds.remove(lowerType)
                    if lowerType.contains("command") {
                        agent.activeToolIds.remove("run_command")
                    }
                    if agent.activeToolIds.isEmpty {
                        agent.status = .idle
                        agent.pendingApprovals.removeAll()
                    }
                }
                
                let title = record.type.replacingOccurrences(of: "_", with: " ").capitalized
                let event = TimelineEvent(
                    id: "\(record.step_index)",
                    type: eventType,
                    timestamp: Date(),
                    title: title,
                    detail: record.content ?? record.tool_calls?.first?.toolAction
                )
                
                if !events.contains(where: { $0.id == event.id }) {
                    events.append(event)
                }
            }
            
            agent.timelineEvents = events
            agentMap[uuid] = agent
            
            PulseLogger.debug("Antigravity agent updated: \(uuid) (\(agent.status.rawValue))", category: .antigravity)
            
        } catch {
            PulseLogger.error("Error tailing transcript \(uuid): \(error)", category: .antigravity)
        }
    }
    
    private func isValidProjectURL(_ url: URL) -> Bool {
        let path = url.path
        return !path.isEmpty && !path.contains(".gemini") && !path.contains("antigravity-cli")
    }
    
    private func resolveAntigravitySessionCwd(sessionURL: URL) -> URL? {
        let configDir = sessionURL.appendingPathComponent(".antigravitycli")
        guard let entries = try? FileManager.default.contentsOfDirectory(at: configDir, includingPropertiesForKeys: nil) else { return nil }
        
        for entry in entries {
            if entry.pathExtension == "json" {
                if let data = try? Data(contentsOf: entry),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let name = json["name"] as? String, !name.isEmpty {
                        let url = URL(fileURLWithPath: name)
                        if FileManager.default.fileExists(atPath: url.path) {
                            return url
                        }
                    }
                    if let projRes = json["projectResources"] as? [String: Any],
                       let resources = projRes["resources"] as? [[String: Any]],
                       let first = resources.first {
                        if let gitFolder = first["gitFolder"] as? [String: Any],
                           let folderUriStr = gitFolder["folderUri"] as? String {
                            let folderURL = folderUriStr.hasPrefix("file://") ? URL(string: folderUriStr) : URL(fileURLWithPath: folderUriStr)
                            if let url = folderURL, FileManager.default.fileExists(atPath: url.path) {
                                return url
                            }
                        } else if let folderUriStr = first["folderUri"] as? String {
                            let folderURL = folderUriStr.hasPrefix("file://") ? URL(string: folderUriStr) : URL(fileURLWithPath: folderUriStr)
                            if let url = folderURL, FileManager.default.fileExists(atPath: url.path) {
                                return url
                            }
                        }
                    }
                }
            }
        }
        return nil
    }
    
    private func parseCwdFromTranscript(transcriptURL: URL) -> URL? {
        guard let handle = try? FileHandle(forReadingFrom: transcriptURL) else { return nil }
        defer { try? handle.close() }
        
        let fileAttrs = try? transcriptURL.resourceValues(forKeys: [.fileSizeKey])
        let fileSize = UInt64(fileAttrs?.fileSize ?? 0)
        let readSize: UInt64 = 128 * 1024
        let offset = fileSize > readSize ? fileSize - readSize : 0
        
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readDataToEndOfFile(),
              let chunk = String(data: data, encoding: .utf8) else { return nil }
        
        // Process lines in reverse order (newest first) to find the most recent CWD
        let lines = chunk.split(separator: "\n").reversed()
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            
            if let lineData = trimmed.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
               let toolCalls = json["tool_calls"] as? [[String: Any]] {
                for call in toolCalls {
                    if let args = call["args"] as? [String: Any] {
                        if let cwd = args["Cwd"] as? String, !cwd.isEmpty {
                            let cleaned = cwd.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                            let url = URL(fileURLWithPath: cleaned)
                            if FileManager.default.fileExists(atPath: url.path) {
                                return url
                            }
                        }
                        if let dirPath = args["DirectoryPath"] as? String, !dirPath.isEmpty {
                            let cleaned = dirPath.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                            let url = URL(fileURLWithPath: cleaned)
                            if FileManager.default.fileExists(atPath: url.path) {
                                return url
                            }
                        }
                    }
                }
            }
        }
        return nil
    }
}

// MARK: - Agy JSONL Models

struct AgyToolCall: Codable {
    let name: String
    let args: [String: AnyCodable]
    let toolAction: String?
    let toolSummary: String?
}

struct AgyJSONLRecord: Codable {
    let step_index: Int
    let source: String
    let type: String
    let status: String
    let created_at: String
    let content: String?
    let tool_calls: [AgyToolCall]?
}
