import AppKit
import Foundation
import Combine
import UserNotifications

class ClaudeLogMonitor: ObservableObject {
    @Published var agents: [Agent] = []
    @Published var agentNeedingApproval: String? = nil
    @Published var recentSessions: [RecentSession] = []

    // Terminal Management
    @Published var terminalTabs: [TerminalTab] = []
    @Published var activeTerminalTabId: String? = nil
    private var terminalLaunchers: [String: TerminalLauncher] = [:]
    
    private var notifiedApprovals: Set<String> = []
    private var isInitializing: Bool = false
    
    func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            PulseLogger.info("Notification permission: \(granted)", category: .ui)
        }
    }
    
    // File path to Agent ID mapping
    private var fileToAgentID: [String: String] = [:]
    private var agentMap: [String: Agent] = [:]

    // Tracking sizes
    private var fileOffsets: [String: UInt64] = [:]

    // Root URL for recent sessions scanning
    private var monitoredRootURL: URL?
    
    // Timers
    private var pollTimer: Timer?
    private var permissionTimers: [String: Timer] = [:]
    private var waitingTimers: [String: Timer] = [:]
    private var cleanupTimer: Timer?
    private var recentSessionsTimer: Timer?
    
    let permissionDelay: TimeInterval = 5.0
    let textIdleDelay: TimeInterval = 5.0
    
    func startMonitoring(in rootURL: URL) {
        stopMonitoring()

        monitoredRootURL = rootURL

        // Initial scan to save offsets and not trigger past states
        isInitializing = true
        scanDirectory(at: rootURL, initial: true)
        isInitializing = false

        // Load recent sessions immediately so the UI has data on launch
        loadRecentSessions()

        // Clean up stale flag files on startup
        cleanupOldFlagFiles()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.scanDirectory(at: rootURL, initial: false)
        }

        // Refresh recent sessions every 5 seconds (cheaper than scanDirectory's file reads)
        recentSessionsTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.loadRecentSessions()
        }

        // Cleanup stale flag files every 5 minutes
        cleanupTimer = Timer.scheduledTimer(withTimeInterval: 300.0, repeats: true) { [weak self] _ in
            self?.cleanupOldFlagFiles()
        }
    }
    
    func stopMonitoring() {
        defer {
            PulseLogger.info("Monitoring stopped - cleanup complete", category: .monitoring)
        }

        PulseLogger.info("Stopping monitoring: \(agentMap.count) agents, \(permissionTimers.count) permission timers, \(waitingTimers.count) waiting timers", category: .monitoring)

        // Invalidate and clear poll timer
        if pollTimer != nil {
            pollTimer?.invalidate()
            pollTimer = nil
            PulseLogger.debug("Poll timer invalidated", category: .monitoring)
        }

        // Invalidate and clear cleanup timer
        if cleanupTimer != nil {
            cleanupTimer?.invalidate()
            cleanupTimer = nil
            PulseLogger.debug("Cleanup timer invalidated", category: .monitoring)
        }

        // Invalidate and clear recent sessions timer
        if recentSessionsTimer != nil {
            recentSessionsTimer?.invalidate()
            recentSessionsTimer = nil
            PulseLogger.debug("Recent sessions timer invalidated", category: .monitoring)
        }

        // Invalidate all permission timers
        for (agentId, timer) in permissionTimers {
            timer.invalidate()
            PulseLogger.debug("Permission timer invalidated: \(agentId)", category: .monitoring)
        }
        permissionTimers.removeAll()

        // Invalidate all waiting timers
        for (agentId, timer) in waitingTimers {
            timer.invalidate()
            PulseLogger.debug("Waiting timer invalidated: \(agentId)", category: .monitoring)
        }
        waitingTimers.removeAll()

        // Log metrics
        PulseMetrics.increment("stoppedMonitoring")
    }

    deinit {
        stopMonitoring()
        PulseLogger.debug("ClaudeLogMonitor deallocated", category: .monitoring)
    }
    
    func clear() {
        stopMonitoring()
        agents.removeAll()
        agentMap.removeAll()
        fileToAgentID.removeAll()
        fileOffsets.removeAll()
        monitoredRootURL = nil
        recentSessions.removeAll()
        publishState()
    }
    
    private let tailReadSize: UInt64 = 8192 // ~8KB tail for warm start
    private let staleThreshold: TimeInterval = 300 // 5 minutes
    
    private func scanDirectory(at url: URL, initial: Bool) {
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey], options: [.skipsPackageDescendants]) else { return }
        
        for case let fileURL as URL in enumerator {
            if fileURL.pathExtension == "jsonl" && !fileURL.path.contains("/subagents/") && fileURL.path.contains("/projects/") {
                do {
                    let attrs = try fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
                    let fileSize = UInt64(attrs.fileSize ?? 0)
                    let path = fileURL.path
                    
                    if initial && fileOffsets[path] == nil {
                        // Only warm-start files modified recently (active sessions)
                        if let modDate = attrs.contentModificationDate,
                           Date().timeIntervalSince(modDate) < staleThreshold {
                            let tailOffset = fileSize > tailReadSize ? fileSize - tailReadSize : 0
                            readNewLines(from: fileURL, offset: tailOffset, newSize: fileSize)
                        }
                        fileOffsets[path] = fileSize
                    } else {
                        let currentOffset = fileOffsets[path] ?? 0
                        if fileSize > currentOffset {
                            readNewLines(from: fileURL, offset: currentOffset, newSize: fileSize)
                            fileOffsets[path] = fileSize
                        }
                    }
                } catch {
                    PulseLogger.error("Error reading file attribute for \(fileURL.lastPathComponent): \(error)", category: .monitoring)
                    PulseMetrics.increment("fileAttributeErrors")
                }
            }
        }
    }
    
    private func deriveProjectName(from folderURL: URL) -> String {
        var folderName = folderURL.lastPathComponent
        let components = folderURL.pathComponents
        if components.count > 3 && components[0] == "/" && components[1] == "Users" {
            if components.count > 4 {
                folderName = components.dropFirst(3).joined(separator: "/").replacingOccurrences(of: "/", with: "-")
            } else {
                folderName = components.last ?? folderName
            }
        }
        return folderName
    }

    private func generateAgent(for fileURL: URL) -> String {
        // Key by directory so multiple .jsonl files in the same project map to one agent
        let dirPath = fileURL.deletingLastPathComponent().path
        if let id = fileToAgentID[dirPath] {
            return id
        }

        let id = UUID().uuidString
        fileToAgentID[dirPath] = id

        let folderURL = fileURL.deletingLastPathComponent()
        let folderName = deriveProjectName(from: folderURL)

        let source = AgentSource.detect(folderPath: dirPath)
        let newAgent = Agent(id: id, projectName: folderName, source: source, status: .idle, lastUpdate: Date())
        agentMap[id] = newAgent

        PulseLogger.info("Agent created: \(id) source=\(source.displayName)", category: .monitoring)
        publishState()
        return id
    }
    
    // MARK: - Terminal Methods
    
    func openTerminal(for agent: Agent, in directory: URL) {
        DispatchQueue.main.async {
            // Avoid duplicate tabs for the same agent
            if !self.terminalTabs.contains(where: { $0.agentId == agent.id }) {
                let newTab = TerminalTab(agentId: agent.id, agentName: agent.projectName, directory: directory)
                self.terminalTabs.append(newTab)
                let launcher = TerminalLauncher(directory: directory)
                self.terminalLaunchers[newTab.id.uuidString] = launcher
            }
            // Set active tab to this agent's tab
            if let tab = self.terminalTabs.first(where: { $0.agentId == agent.id }) {
                self.activeTerminalTabId = tab.id.uuidString
            }
        }
    }
    
    /// Opens a standalone terminal tab not tied to any agent.
    func openNewTerminal() {
        DispatchQueue.main.async {
            let homeDir = URL(fileURLWithPath: NSHomeDirectory())
            let tabNumber = self.terminalTabs.count + 1
            let newTab = TerminalTab(agentId: nil, agentName: "Shell \(tabNumber)", directory: homeDir)
            self.terminalTabs.append(newTab)
            let launcher = TerminalLauncher(directory: homeDir)
            self.terminalLaunchers[newTab.id.uuidString] = launcher
            self.activeTerminalTabId = newTab.id.uuidString
        }
    }

    /// Opens a terminal for a recent session.
    func openTerminalForRecentSession(_ session: RecentSession) {
        DispatchQueue.main.async {
            // If this session became active between scans, find its tab
            if let agentId = self.fileToAgentID[session.id],
               let tab = self.terminalTabs.first(where: { $0.agentId == agentId }) {
                self.activeTerminalTabId = tab.id.uuidString
                return
            }
            let newTab = TerminalTab(agentId: nil, agentName: session.projectName, directory: session.directoryURL)
            self.terminalTabs.append(newTab)
            let launcher = TerminalLauncher(directory: session.directoryURL)
            self.terminalLaunchers[newTab.id.uuidString] = launcher
            self.activeTerminalTabId = newTab.id.uuidString
        }
    }
    
    func closeTerminal(for tabIdString: String) {
        DispatchQueue.main.async {
            self.terminalLaunchers[tabIdString]?.terminate()
            self.terminalLaunchers.removeValue(forKey: tabIdString)
            self.terminalTabs.removeAll { $0.id.uuidString == tabIdString }
            if self.activeTerminalTabId == tabIdString {
                self.activeTerminalTabId = self.terminalTabs.last?.id.uuidString
            }
        }
    }
    
    func getLauncher(for tabIdString: String) -> TerminalLauncher? {
        terminalLaunchers[tabIdString]
    }
    
    private func readNewLines(from fileURL: URL, offset: UInt64, newSize: UInt64) {
        let id = generateAgent(for: fileURL)

        guard let fileHandle = try? FileHandle(forReadingFrom: fileURL) else {
            PulseLogger.error("Failed to open file: \(fileURL.path)", category: .parse)
            PulseMetrics.increment("fileReadErrors")
            return
        }
        defer { try? fileHandle.close() }

        do {
            try fileHandle.seek(toOffset: offset)
            guard let data = try fileHandle.readToEnd() else {
                PulseLogger.debug("No new data in \(fileURL.lastPathComponent)", category: .parse)
                return
            }
            guard let string = String(data: data, encoding: .utf8) else {
                PulseLogger.error("Failed to decode UTF-8 from \(fileURL.path)", category: .parse)
                PulseMetrics.increment("parseErrors")
                return
            }

            let lines = string.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

            PulseLogger.debug("Read \(lines.count) lines from \(fileURL.lastPathComponent)", category: .parse)
            PulseMetrics.recordTimer("readNewLines", duration: Double(lines.count) * 0.001)

            for (index, line) in lines.enumerated() {
                parseRecord(agentId: id, line: line, lineNumber: index + 1, fileName: fileURL.lastPathComponent)
            }

        } catch {
            PulseLogger.error("Failed to read lines from \(fileURL.path): \(error)", category: .parse)
            PulseMetrics.increment("fileReadErrors")
        }
    }

    func loadRecentSessions() {
        guard let rootURL = monitoredRootURL else {
            PulseLogger.debug("loadRecentSessions: no monitoredRootURL", category: .monitoring)
            return
        }

        let computed = computeRecentSessions(rootURL: rootURL, openTabPaths: Set(terminalTabs.compactMap { $0.directory.path }))

        PulseLogger.info("loadRecentSessions: found \(computed.count) sessions in \(rootURL.path)", category: .monitoring)

        DispatchQueue.main.async {
            self.recentSessions = computed
        }
    }

    /// Pure function: scan a root URL and compute recent sessions list.
    /// Exposed for testability.
    func computeRecentSessions(rootURL: URL, openTabPaths: Set<String>) -> [RecentSession] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: rootURL,
                                            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                            options: [.skipsPackageDescendants]) else { return [] }

        var dirActivity: [String: (URL, Date)] = [:]

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl",
                  !fileURL.path.contains("/subagents/"),
                  fileURL.path.contains("/projects/") else { continue }

            let dirURL = fileURL.deletingLastPathComponent()
            let dirPath = dirURL.path

            let modDate = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.distantPast

            if let existing = dirActivity[dirPath] {
                if modDate > existing.1 { dirActivity[dirPath] = (dirURL, modDate) }
            } else {
                dirActivity[dirPath] = (dirURL, modDate)
            }
        }

        // Normalize open tab paths (resolve symlinks like /tmp → /private/tmp)
        let normalizedOpenPaths = Set(openTabPaths.map {
            URL(fileURLWithPath: $0).resolvingSymlinksInPath().path
        })

        let sessions = dirActivity.map { (dirPath, pair) -> RecentSession in
            let (dirURL, date) = pair
            let projectName = deriveProjectName(from: dirURL)
            let source = AgentSource.detect(folderPath: dirPath)
            return RecentSession(id: dirPath, projectName: projectName, directoryURL: dirURL, lastActivity: date, source: source)
        }
        .filter { !normalizedOpenPaths.contains($0.directoryURL.resolvingSymlinksInPath().path) }
        .sorted { $0.lastActivity > $1.lastActivity }
        .prefix(10)

        return Array(sessions)
    }
    
    private func formatTool(name: String, input: [String: Any]) -> String {
        switch name {
        case "Read":
            let path = (input["file_path"] as? String ?? "").components(separatedBy: "/").last ?? ""
            return "Reading \(path)"
        case "Edit":
            let path = (input["file_path"] as? String ?? "").components(separatedBy: "/").last ?? ""
            return "Editing \(path)"
        case "Write":
            let path = (input["file_path"] as? String ?? "").components(separatedBy: "/").last ?? ""
            return "Writing \(path)"
        case "Bash":
            let cmd = (input["command"] as? String ?? "")
            let snippet = cmd.count > 25 ? String(cmd.prefix(25)) + "..." : cmd
            return "Running: \(snippet)"
        case "Glob", "Grep":
            return "Searching codebase"
        case "WebFetch", "WebSearch":
            return "Searching the web"
        case "Task", "Agent", "Explore":
            let desc = (input["description"] as? String ?? "")
            let snippet = desc.count > 30 ? String(desc.prefix(30)) + "..." : desc
            return snippet.isEmpty ? "Exploring..." : snippet
        case "AskUserQuestion":
            return "Waiting for user input"
        case "NotebookEdit":
            return "Editing notebook"
        default:
            return "Using \(name)"
        }
    }
    
    private func parseRecord(agentId: String, line: String, lineNumber: Int = 0, fileName: String = "unknown") {
        let trimmedLine = line.trimmingCharacters(in: .whitespaces)
        guard !trimmedLine.isEmpty else { return }

        guard var agent = agentMap[agentId] else {
            PulseLogger.warning("Agent not found: \(agentId)", category: .parse)
            return
        }

        guard let data = trimmedLine.data(using: .utf8) else {
            PulseLogger.error("Failed to encode line to UTF-8 [\(fileName):\(lineNumber)]", category: .parse)
            PulseMetrics.increment("parseErrors")
            return
        }

        let json: [String: Any]
        do {
            guard let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                PulseLogger.debug("JSON is not a dictionary [\(fileName):\(lineNumber)]", category: .parse)
                PulseMetrics.increment("parseErrors")
                return
            }
            json = parsed
        } catch {
            PulseLogger.debug("Skipped invalid JSON line [\(fileName):\(lineNumber)]", category: .parse)
            PulseMetrics.increment("parseErrors")
            return
        }

        guard let type = json["type"] as? String else {
            PulseLogger.warning("Missing 'type' field [\(fileName):\(lineNumber)]", category: .parse)
            PulseMetrics.increment("parseErrors")
            return
        }
        
        agent.lastUpdate = Date()
        var updated = false

        if type == "assistant" {
            var hasToolUse = false
            var hasNonExemptTool = false

            if let contentArray = json["content"] as? [[String: Any]] ?? (json["message"] as? [String: Any])?["content"] as? [[String: Any]] {
                for block in contentArray {
                    if block["type"] as? String == "tool_use" {
                        guard let toolId = block["id"] as? String else {
                            PulseLogger.warning("tool_use missing 'id' field [\(fileName):\(lineNumber)]", category: .parse)
                            continue
                        }

                        hasToolUse = true
                        agent.activeToolIds.insert(toolId)
                        updated = true

                        let toolName = (block["name"] as? String) ?? Constants.Parsing.unknownToolPlaceholder
                        let input = (block["input"] as? [String: Any]) ?? [:]
                        let description = formatTool(name: toolName, input: input)
                        agent.activeToolDescriptions[toolId] = description

                        // Convert [String: Any] to [String: AnyCodable] for type safety
                        let codableInput = convertToAnyCodable(input)

                        // Store pending approval detail
                        let approval = PendingApproval(
                            id: toolId,
                            toolName: toolName,
                            description: description,
                            rawInput: codableInput,
                            timestamp: Date()
                        )
                        agent.pendingApprovals.append(approval)

                        PulseLogger.debug("Tool use recorded: \(toolName) [\(toolId)] for agent \(agent.projectName)", category: .parse)
                        PulseMetrics.increment("toolsProcessed")

                        let exemptTools = ["Task", "Agent", "AskUserQuestion", "Explore", "NotebookEdit"]
                        if !exemptTools.contains(toolName) {
                            hasNonExemptTool = true
                        }
                    }
                }
            }
            
            if hasToolUse {
                if agent.status != .needsApproval {
                    agent.status = .active
                }
                cancelWaitingTimer(for: agentId)
                if hasNonExemptTool {
                    // Only start if not already running a permission countdown
                    if permissionTimers[agentId] == nil && agent.status != .needsApproval {
                        startPermissionTimer(for: agentId)
                    }
                }
            } else {
                startWaitingTimer(for: agentId)
            }
            
        } else if type == "user" {
            if let contentArray = json["content"] as? [[String: Any]] ?? (json["message"] as? [String: Any])?["content"] as? [[String: Any]] {

                var hasToolResult = false
                for block in contentArray {
                    if block["type"] as? String == "tool_result" {
                        guard let toolId = block["tool_use_id"] as? String else {
                            PulseLogger.warning("tool_result missing 'tool_use_id' field [\(fileName):\(lineNumber)]", category: .parse)
                            continue
                        }

                        hasToolResult = true
                        if agent.activeToolIds.contains(toolId) {
                            agent.activeToolIds.remove(toolId)
                            agent.activeToolDescriptions.removeValue(forKey: toolId)
                            agent.pendingApprovals.removeAll { $0.id == toolId }
                            updated = true
                            PulseLogger.debug("Tool result received: \(toolId) for agent \(agent.projectName)", category: .parse)
                            PulseMetrics.increment("toolResultsReceived")
                        } else {
                            PulseLogger.warning("Received tool_result for unknown/inactive tool: \(toolId) [\(fileName):\(lineNumber)]", category: .parse)
                        }
                    }
                }

                if !hasToolResult {
                    // Raw user message = reset
                    let activeCount = agent.activeToolIds.count
                    if activeCount > 0 {
                        PulseLogger.debug("User message without tool_result; resetting \(activeCount) active tools for agent \(agent.projectName)", category: .parse)
                    }
                    agent.activeToolIds.removeAll()
                    agent.activeToolDescriptions.removeAll()
                    agent.pendingApprovals.removeAll()
                    agent.backgroundAgentToolIds.removeAll()
                    cancelPermissionTimer(for: agentId)
                    cancelWaitingTimer(for: agentId)
                    notifiedApprovals.remove(agentId)
                    updated = true
                }
            } else if let contentString = (json["content"] as? String) ?? (json["message"] as? [String: Any])?["content"] as? String, !contentString.isEmpty {
                // reset
                PulseLogger.debug("String user message; resetting agent state for \(agent.projectName)", category: .parse)
                agent.activeToolIds.removeAll()
                agent.activeToolDescriptions.removeAll()
                agent.pendingApprovals.removeAll()
                agent.backgroundAgentToolIds.removeAll()
                cancelPermissionTimer(for: agentId)
                cancelWaitingTimer(for: agentId)
                notifiedApprovals.remove(agentId)
                updated = true
            }
            
        } else if type == "system" {
            if (json["subtype"] as? String) == "turn_duration" {
                let wasActive = agent.status == .active || agent.status == .needsApproval
                let duration = (json["turn_duration"] as? TimeInterval) ?? 0
                agent.status = .idle
                agent.activeToolIds.removeAll()
                agent.activeToolDescriptions.removeAll()
                agent.pendingApprovals.removeAll()
                cancelPermissionTimer(for: agentId)
                cancelWaitingTimer(for: agentId)
                notifiedApprovals.remove(agentId)
                updated = true
                PulseLogger.info("Turn completed for agent \(agent.projectName) (duration: \(String(format: "%.2f", duration))s)", category: .state)
                PulseMetrics.recordTimer("turnDuration", duration: duration)
                if wasActive && !isInitializing {
                    playSuccessSound()
                }
            }
        } else if type == "progress" {
            // Progress records don't reset the permission timer anymore.
            // This prevents "Active" status from being stuck due to frequent heartbeats.
            PulseLogger.debug("Progress record: \(agent.projectName)", category: .parse)
        }
        
        agentMap[agentId] = agent
        
        if updated {
            publishState()
        }
    }
    
    // MARK: - Timers
    
    private func startPermissionTimer(for agentId: String) {
        permissionTimers[agentId]?.invalidate()
        permissionTimers[agentId] = Timer.scheduledTimer(withTimeInterval: permissionDelay, repeats: false) { [weak self] _ in
            guard let self = self, var agent = self.agentMap[agentId] else { return }
            if !agent.activeToolIds.isEmpty {
                agent.status = .needsApproval
                self.agentMap[agentId] = agent
                self.publishState()
                
                // Fire notification if not already notified for this cycle
                if !self.notifiedApprovals.contains(agentId) {
                    self.notifiedApprovals.insert(agentId)
                    self.fireApprovalNotification(agent: agent)
                    DispatchQueue.main.async {
                        self.agentNeedingApproval = agentId
                    }
                }
            }
            self.permissionTimers.removeValue(forKey: agentId)
        }
    }
    
    private func playSuccessSound() {
        DispatchQueue.main.async {
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
    }

    private func fireApprovalNotification(agent: Agent) {
        let content = UNMutableNotificationContent()
        content.title = "🔴 Approval Needed"
        content.subtitle = agent.projectName
        if let approval = agent.primaryApproval {
            content.body = "\(approval.toolName): \(approval.description)"
        } else {
            content.body = "A tool is waiting for permission."
        }
        content.sound = .default
        
        // Critical/TimeSensitive so it breaks through Focus modes
        if #available(macOS 12.0, *) {
            content.interruptionLevel = .timeSensitive
        }
        
        let request = UNNotificationRequest(
            identifier: "approval-\(agent.id)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
    
    // MARK: - Remote Approval
    
    func approveAgent(_ agentId: String) {
        let flagDir = "/tmp/claude-agent-monitor"
        let flagFile = "\(flagDir)/approve.flag"

        try? FileManager.default.createDirectory(atPath: flagDir, withIntermediateDirectories: true)

        let iso8601Formatter = ISO8601DateFormatter()
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = iso8601Formatter.string(from: Date())

        let flagContent = """
        {"timestamp": "\(timestamp)", "agentId": "\(agentId)"}
        """
        FileManager.default.createFile(atPath: flagFile, contents: Data(flagContent.utf8))

        PulseLogger.info("Approval flag written with timestamp", category: .state)

        // Reset approval UI state
        DispatchQueue.main.async {
            self.agentNeedingApproval = nil
        }
    }
    
    private func cancelPermissionTimer(for agentId: String) {
        permissionTimers[agentId]?.invalidate()
        permissionTimers.removeValue(forKey: agentId)
    }
    
    private func startWaitingTimer(for agentId: String) {
        waitingTimers[agentId]?.invalidate()
        waitingTimers[agentId] = Timer.scheduledTimer(withTimeInterval: textIdleDelay, repeats: false) { [weak self] _ in
            guard let self = self, var agent = self.agentMap[agentId] else { return }
            agent.status = .idle
            self.agentMap[agentId] = agent
            self.publishState()
            self.waitingTimers.removeValue(forKey: agentId)
        }
    }

    private func cleanupOldFlagFiles() {
        let flagDir = "/tmp/claude-agent-monitor"
        let fileManager = FileManager.default

        guard let files = try? fileManager.contentsOfDirectory(atPath: flagDir) else {
            PulseLogger.debug("No flag files to clean up", category: .state)
            return
        }

        let now = Date()
        let iso8601Formatter = ISO8601DateFormatter()
        iso8601Formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let staleThreshold: TimeInterval = 60

        for file in files {
            let filePath = "\(flagDir)/\(file)"
            guard let fileData = try? Data(contentsOf: URL(fileURLWithPath: filePath)),
                  let jsonString = String(data: fileData, encoding: .utf8) else {
                continue
            }

            if let data = jsonString.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let timestampStr = json["timestamp"] as? String,
               let timestamp = iso8601Formatter.date(from: timestampStr) {
                let age = now.timeIntervalSince(timestamp)
                if age > staleThreshold {
                    try? fileManager.removeItem(atPath: filePath)
                    PulseLogger.info("Cleaned up stale flag file: \(file) (age: \(String(format: "%.0f", age))s)", category: .state)
                }
            }
        }
    }
    
    private func cancelWaitingTimer(for agentId: String) {
        waitingTimers[agentId]?.invalidate()
        waitingTimers.removeValue(forKey: agentId)
    }

    private func publishState() {
        DispatchQueue.main.async {
            self.agents = Array(self.agentMap.values).sorted(by: { $0.lastUpdate > $1.lastUpdate })
            self.loadRecentSessions()
        }
    }

    // MARK: - Helpers

    private func convertToAnyCodable(_ dict: [String: Any]) -> [String: AnyCodable] {
        var result: [String: AnyCodable] = [:]
        for (key, value) in dict {
            result[key] = valueToAnyCodable(value)
        }
        return result
    }

    private func valueToAnyCodable(_ value: Any) -> AnyCodable {
        if let str = value as? String {
            return .string(str)
        } else if let num = value as? Int {
            return .int(num)
        } else if let num = value as? Double {
            return .double(num)
        } else if let bool = value as? Bool {
            return .bool(bool)
        } else if let dict = value as? [String: Any] {
            let codable = dict.mapValues { valueToAnyCodable($0) }
            return .dictionary(codable)
        } else if let arr = value as? [Any] {
            let codable = arr.map { valueToAnyCodable($0) }
            return .array(codable)
        } else {
            return .null
        }
    }
}
