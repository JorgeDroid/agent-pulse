import Foundation
import Combine
import SQLite3

class OpenCodeMonitor: ObservableObject, AgentMonitorProtocol {
    @Published var agents: [Agent] = []
    @Published var recentSessions: [RecentSession] = []
    
    private var pollTimer: Timer?
    private var monitoredDBPath: String?
    private var agentMap: [String: Agent] = [:]
    private let monitorQueue = DispatchQueue(label: "com.agent.pulse.opencode", qos: .userInitiated)
    
    weak var terminalResolver: TerminalResolver?
    private var observedAgentTabs: Set<String> = []
    private var cancellables = Set<AnyCancellable>()
    
    func startMonitoring(in rootURL: URL) {
        stopMonitoring()
        
        let homeDir = FileManager.default.homeDirectoryForCurrentUser
        let dbPath = homeDir.appendingPathComponent(".local/share/opencode/opencode.db").path
        monitoredDBPath = dbPath
        
        if !FileManager.default.fileExists(atPath: dbPath) {
            PulseLogger.warning("OpenCode SQLite database not found at: \(dbPath)", category: .opencode)
            return
        }
        
        PulseLogger.info("Starting OpenCode monitor for database: \(dbPath)", category: .opencode)
        
        // Scan immediately in background
        monitorQueue.async { [weak self] in
            self?.scanDatabase()
        }
        
        // Poll every 2 seconds in background
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.monitorQueue.async {
                self?.scanDatabase()
            }
        }
    }
    
    func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        PulseLogger.info("Stopped OpenCode monitoring", category: .opencode)
    }
    
    // MARK: - AgentMonitorProtocol Conformances
    
    func approveAgent(_ agentId: String) -> Bool {
        guard let agent = agentMap[agentId], agent.controlMode == .owned else { return false }
        if let launcher = terminalResolver?.resolveLauncher(for: agentId) {
            launcher.send(text: "y\n")
            PulseMetrics.increment("approvalsSent")
            PulseLogger.info("PTY approval sent: 'y\n' for OpenCode (\(agentId))", category: .opencode)
            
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
            PulseLogger.info("PTY approval cancelled: sent 'n\n' for OpenCode (\(agentId))", category: .opencode)
            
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
                    PulseLogger.info("OpenCode Buffer detector: needsApproval (\(prompt.options.count) options)", category: .opencode)
                    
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
                    PulseLogger.info("OpenCode transition \(agentId): \(previous) → .completed (process exited)", category: .opencode)
                }
                
                if changed || !running {
                    self.agentMap[agentId] = agent
                    self.publishState()
                }
            }
            .store(in: &cancellables)
    }
    
    private func scanDatabase() {
        guard let dbPath = monitoredDBPath else { return }
        
        var db: OpaquePointer?
        guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            PulseLogger.error("Failed to open OpenCode database", category: .opencode)
            if let db = db { sqlite3_close(db) }
            return
        }
        defer { sqlite3_close(db) }
        
        // 1. Fetch sessions
        let sessionsQuery = """
        SELECT id, title, directory, time_updated, model
        FROM session
        ORDER BY time_updated DESC
        LIMIT 20;
        """
        
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sessionsQuery, -1, &stmt, nil) == SQLITE_OK else {
            PulseLogger.error("Failed to prepare sessions query", category: .opencode)
            return
        }
        defer { sqlite3_finalize(stmt) }
        
        var localRecent: [RecentSession] = []
        var activeSessionIds: [String] = []
        
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let idCol = sqlite3_column_text(stmt, 0),
                  let titleCol = sqlite3_column_text(stmt, 1),
                  let dirCol = sqlite3_column_text(stmt, 2) else { continue }
            
            let id = String(cString: idCol)
            let title = String(cString: titleCol)
            let dir = String(cString: dirCol)
            let timeUpdated = Double(sqlite3_column_int64(stmt, 3)) / 1000.0 // Convert ms to s
            let modelCol = sqlite3_column_text(stmt, 4)
            let model = modelCol != nil ? String(cString: modelCol!) : "Unknown"
            
            let lastActivityDate = Date(timeIntervalSince1970: timeUpdated)
            let dirURL = URL(fileURLWithPath: dir)
            
            let recent = RecentSession(
                id: id,
                projectName: title,
                directoryURL: dirURL,
                lastActivity: lastActivityDate,
                source: .terminal,
                provider: .opencode,
                sessionId: id
            )
            localRecent.append(recent)
            
            // If updated in the last 60 seconds, treat as active/monitored
            if lastActivityDate.timeIntervalSinceNow > -60.0 {
                activeSessionIds.append(id)
            }
        }
        
        // 2. Fetch active parts for each active session
        for sessionId in activeSessionIds {
            processSessionParts(db: db, sessionId: sessionId)
        }
        
        let sortedRecent = localRecent.sorted { $0.lastActivity > $1.lastActivity }
        let sortedAgents = Array(self.agentMap.values).sorted { $0.lastUpdate > $1.lastUpdate }
        
        DispatchQueue.main.async {
            self.recentSessions = sortedRecent
            self.agents = sortedAgents
        }
    }
    
    private func processSessionParts(db: OpaquePointer?, sessionId: String) {
        let partsQuery = """
        SELECT data, time_created
        FROM part
        WHERE session_id = ?
        ORDER BY time_created ASC;
        """
        
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, partsQuery, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        
        sqlite3_bind_text(stmt, 1, sessionId, -1, nil)
        
        var agent = agentMap[sessionId] ?? Agent(
            id: sessionId,
            projectName: "opencode-\(sessionId.prefix(6))",
            source: .terminal,
            provider: .opencode,
            status: .idle,
            lastUpdate: Date()
        )
        
        var events: [TimelineEvent] = []
        let decoder = JSONDecoder()
        
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let dataCol = sqlite3_column_text(stmt, 0) else { continue }
            let dataStr = String(cString: dataCol)
            let timeCreated = Double(sqlite3_column_int64(stmt, 1)) / 1000.0
            let date = Date(timeIntervalSince1970: timeCreated)
            
            guard let partData = dataStr.data(using: .utf8),
                  let partJson = try? JSONSerialization.jsonObject(with: partData) as? [String: Any] else { continue }
            
            let type = partJson["type"] as? String ?? ""
            
            agent.lastUpdate = date
            
            var eventType: TimelineEventType = .system
            var title = type.capitalized
            var detail: String? = nil
            
            if type == "text" {
                eventType = .system
                detail = partJson["text"] as? String
                title = "Message"
            } else if type == "reasoning" {
                eventType = .thinking
                detail = partJson["text"] as? String
                title = "Thinking"
                agent.status = .active
            } else if type == "tool" {
                eventType = .action
                let toolName = partJson["tool"] as? String ?? "unknown"
                let callID = partJson["callID"] as? String ?? ""
                let stateDict = partJson["state"] as? [String: Any] ?? [:]
                let status = stateDict["status"] as? String ?? ""
                
                title = "Tool \(toolName.capitalized)"
                
                if status == "running" {
                    agent.activeToolIds.insert(callID)
                    agent.activeToolDescriptions[callID] = "Running \(toolName)"
                    agent.status = .active
                } else {
                    agent.activeToolIds.remove(callID)
                    eventType = .result
                    if agent.activeToolIds.isEmpty {
                        agent.status = .idle
                    }
                }
                
                if let input = stateDict["input"] as? [String: Any] {
                    detail = input.description
                }
            }
            
            let event = TimelineEvent(
                id: "\(timeCreated)",
                type: eventType,
                timestamp: date,
                title: title,
                detail: detail
            )
            events.append(event)
        }
        
        agent.timelineEvents = events
        agentMap[sessionId] = agent
    }
}
