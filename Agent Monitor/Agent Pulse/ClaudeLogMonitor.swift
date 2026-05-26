import AppKit
import Foundation
import Combine
import UserNotifications

class ClaudeLogMonitor: ObservableObject, AgentMonitorProtocol, TerminalResolver {
    @Published var agents: [Agent] = []
    @Published var agentNeedingApproval: String? = nil
    @Published var recentSessions: [RecentSession] = []

    @Published private var claudeAgents: [Agent] = []
    @Published private var claudeRecentSessions: [RecentSession] = []
    
    private let antigravityMonitor = AntigravityMonitor()
    private let openCodeMonitor = OpenCodeMonitor()
    
    init() {
        antigravityMonitor.terminalResolver = self
        openCodeMonitor.terminalResolver = self
        setupMultiAgentBindings()
    }
    
    private func setupMultiAgentBindings() {
        Publishers.CombineLatest3(
            $claudeAgents,
            antigravityMonitor.$agents,
            openCodeMonitor.$agents
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] claude, agy, opencode in
            guard let self = self else { return }
            let all = (claude + agy + opencode).sorted { $0.lastUpdate > $1.lastUpdate }
            self.trackAgentTransitions(newAgents: all)
            self.agents = all
        }
        .store(in: &cancellables)
        
        Publishers.CombineLatest3(
            $claudeRecentSessions,
            antigravityMonitor.$recentSessions,
            openCodeMonitor.$recentSessions
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] claude, agy, opencode in
            self?.recentSessions = (claude + agy + opencode).sorted { $0.lastActivity > $1.lastActivity }
        }
        .store(in: &cancellables)
    }

    // Terminal Management
    @Published var terminalTabs: [TerminalTab] = []
    @Published var activeTerminalTabId: String? = nil
    private var terminalLaunchers: [String: TerminalLauncher] = [:]
    
    private var notifiedApprovals: Set<String> = []
    private var isInitializing: Bool = false
    private var cancellables = Set<AnyCancellable>()
    private var observedAgentTabs: Set<String> = []
    private var lastAgentStatus: [String: AgentStatus] = [:]
    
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
        
        antigravityMonitor.startMonitoring(in: rootURL)
        openCodeMonitor.startMonitoring(in: rootURL)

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

        // Wire any open terminal tabs to their agents — handles terminals opened
        // from recent sessions before the agent was created, and re-wires after
        // app restart (terminals don't persist, but agents re-created by scanner
        // need the bridge re-established when the user opens a terminal again).
        // 2-second cadence keeps user-visible "stays blue" latency small while
        // staying cheap (resolveAgentCwd reads at most 64KB of JSONL header).
        Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.autoWireTerminalBridges()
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

        antigravityMonitor.stopMonitoring()
        openCodeMonitor.stopMonitoring()

        // Clean up legacy flag files when monitoring stops
        let flagFile = "/tmp/claude-agent-monitor/approve.flag"
        try? FileManager.default.removeItem(atPath: flagFile)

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
        let folderName = folderURL.lastPathComponent
        return cleanProjectName(from: folderName)
    }

    private func cleanProjectName(from name: String) -> String {
        let prefix = ".claude-projects--"
        var clean = name
        if clean.hasPrefix(prefix) {
            clean = String(clean.dropFirst(prefix.count))
        } else if clean.hasPrefix(".claude-projects-") {
            clean = String(clean.dropFirst(".claude-projects-".count))
        }
        
        let docsPrefix = "Users-leo-Documents-"
        let usersPrefix = "Users-leo-"
        if clean.hasPrefix(docsPrefix) {
            clean = String(clean.dropFirst(docsPrefix.count))
        } else if clean.hasPrefix(usersPrefix) {
            clean = String(clean.dropFirst(usersPrefix.count))
        }
        
        // Re-extract last component if it has single hyphens representing directories
        let parts = clean.components(separatedBy: "-")
        if parts.count >= 2 {
            if parts.last == "monitor" && parts.dropLast().last == "agent" {
                return "agent-monitor"
            }
            if parts.last == "pulse" && parts.dropLast().last == "agent" {
                return "agent-pulse"
            }
            return parts.last ?? clean
        }
        return clean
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
        // Eagerly try to bridge any tab opened before this agent was created.
        // The periodic autoWire timer is the safety net; this closes the race
        // when the user opens a Recent Session and a prompt arrives before
        // the 5-second tick.
        DispatchQueue.main.async { [weak self] in self?.autoWireTerminalBridges() }
        return id
    }

    // MARK: - Bug Capture Support
    /// Returns all .jsonl files belonging to the given agent, sorted newest first.
    /// Used by `BugReporter` to tail the most recent JSONL for diagnostics.
    func jsonlFiles(forAgentId id: String) -> [URL] {
        let dirs = fileToAgentID.compactMap { (path, agentId) -> URL? in
            agentId == id ? URL(fileURLWithPath: path) : nil
        }
        var files: [URL] = []
        for dir in dirs {
            if let contents = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey]
            ) {
                files.append(contentsOf: contents.filter { $0.pathExtension == "jsonl" })
            }
        }
        return files.sorted { lhs, rhs in
            let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return l > r
        }
    }

    // MARK: - Terminal Methods
    
    func openTerminal(for agent: Agent, in directory: URL) {
        // Prefer the agent's real project cwd (read from its JSONL) so the launched
        // terminal can `claude --resume`. Fall back to the caller-supplied directory.
        let resolvedDirectory = resolveAgentCwd(agentId: agent.id) ?? directory
        let resolvedPath = resolvedDirectory.resolvingSymlinksInPath().path
        
        let resumeCmd: String
        let wasExpectedResume: Bool
        
        switch agent.provider {
        case .claude:
            let sessionId = resolveAgentSessionId(agentId: agent.id)
            resumeCmd = agent.provider.resumeCommand(sessionId: sessionId)
            wasExpectedResume = (sessionId != nil)
        case .antigravity, .opencode:
            resumeCmd = agent.provider.resumeCommand(sessionId: agent.id)
            wasExpectedResume = true
        }
        
        DispatchQueue.main.async {
            if let existing = self.terminalTabs.first(where: {
                $0.agentId == agent.id ||
                $0.directory.resolvingSymlinksInPath().path == resolvedPath
            }) {
                self.activeTerminalTabId = existing.id.uuidString
                if let launcher = self.terminalLaunchers[existing.id.uuidString] {
                    self.ensureOwnedBridge(for: agent.id, tabId: existing.id.uuidString, launcher: launcher)
                }
                // Existing tab → not spawning resume here. Anomaly rule will see this.
                WidgetActionBus.shared.publish(.openIdleAgent(agentId: agent.id, expectedResume: false, reason: "reused existing tab"))
                return
            }
            let newTab = TerminalTab(agentId: agent.id, agentName: agent.projectName, directory: resolvedDirectory)
            self.terminalTabs.append(newTab)
            let launcher = TerminalLauncher(directory: resolvedDirectory, startupCommand: resumeCmd)
            self.terminalLaunchers[newTab.id.uuidString] = launcher
            self.activeTerminalTabId = newTab.id.uuidString

            self.ensureOwnedBridge(for: agent.id, tabId: newTab.id.uuidString, launcher: launcher)
            WidgetActionBus.shared.publish(.openIdleAgent(agentId: agent.id, expectedResume: wasExpectedResume, reason: "spawned with \(resumeCmd)"))
        }
    }

    /// Returns the session id (JSONL filename minus extension) of the most-recent
    /// session for the agent. Used to construct `claude --resume <sessionId>`.
    private func resolveAgentSessionId(agentId: String) -> String? {
        guard let storageDirPath = fileToAgentID.first(where: { $0.value == agentId })?.key else { return nil }
        let storageDir = URL(fileURLWithPath: storageDirPath)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: storageDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return nil }
        let mostRecent = entries
            .filter { $0.pathExtension == "jsonl" }
            .compactMap { url -> (URL, Date)? in
                guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return nil }
                return (url, date)
            }
            .max(by: { $0.1 < $1.1 })?.0
        return mostRecent?.deletingPathExtension().lastPathComponent
    }

    @discardableResult
    func ensureOwnedBridge(for agentId: String, tabId: String, launcher: TerminalLauncher) -> Bool {
        if ensureOwnedBridgeLocal(for: agentId, tabId: tabId, launcher: launcher) {
            return true
        }
        if antigravityMonitor.ensureOwnedBridge(for: agentId, tabId: tabId, launcher: launcher) {
            return true
        }
        if openCodeMonitor.ensureOwnedBridge(for: agentId, tabId: tabId, launcher: launcher) {
            return true
        }
        return false
    }

    private func ensureOwnedBridgeLocal(for agentId: String, tabId: String, launcher: TerminalLauncher) -> Bool {
        guard var agent = self.agentMap[agentId] else { return false }
        agent.controlMode = .owned
        self.agentMap[agentId] = agent
        self.publishState()

        observeLiveState(for: agentId, tabId: tabId, launcher: launcher)
        return true
    }

    /// Locate the storage directory tracked for this agent and read the most-recent
    /// JSONL's `cwd` field to find the real project path. Returns nil if the agent
    /// isn't mapped, the dir has no JSONL files, or no cwd is recorded yet.
    private func resolveAgentCwd(agentId: String) -> URL? {
        guard let storageDirPath = fileToAgentID.first(where: { $0.value == agentId })?.key else { return nil }
        let storageDir = URL(fileURLWithPath: storageDirPath)
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: storageDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return nil }

        let mostRecentJsonl = entries
            .filter { $0.pathExtension == "jsonl" }
            .compactMap { url -> (URL, Date)? in
                guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return nil }
                return (url, date)
            }
            .max(by: { $0.1 < $1.1 })?.0

        guard let jsonlURL = mostRecentJsonl else { return nil }
        return readSessionCwd(from: jsonlURL)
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
        let resolvedPath = session.directoryURL.resolvingSymlinksInPath().path
        DispatchQueue.main.async {
            // If this session became active between scans, find its tab
            if let agentId = self.fileToAgentID[session.id],
               let tab = self.terminalTabs.first(where: { $0.agentId == agentId }) {
                self.activeTerminalTabId = tab.id.uuidString
                return
            }
            // Match by directory — covers re-clicks on the same recent session before the
            // list refreshes, and the case where the list still shows a session that is
            // already open as a tab.
            if let existing = self.terminalTabs.first(where: {
                $0.directory.resolvingSymlinksInPath().path == resolvedPath
            }) {
                self.activeTerminalTabId = existing.id.uuidString
                return
            }
            let resumeCmd: String
            switch session.provider {
            case .claude:
                resumeCmd = session.provider.resumeCommand(sessionId: session.sessionId)
            case .antigravity, .opencode:
                resumeCmd = session.provider.resumeCommand(sessionId: session.id)
            }
            let newTab = TerminalTab(agentId: nil, agentName: session.projectName, directory: session.directoryURL)
            self.terminalTabs.append(newTab)
            let launcher = TerminalLauncher(directory: session.directoryURL, startupCommand: resumeCmd)
            self.terminalLaunchers[newTab.id.uuidString] = launcher
            self.activeTerminalTabId = newTab.id.uuidString
        }
    }
    
    func closeTerminal(for tabIdString: String) {
        DispatchQueue.main.async {
            self.terminalLaunchers[tabIdString]?.terminate()
            self.terminalLaunchers.removeValue(forKey: tabIdString)
            // Remove observed state for this tab so reopening re-wires
            if let tab = self.terminalTabs.first(where: { $0.id.uuidString == tabIdString }),
               let agentId = tab.agentId {
                self.observedAgentTabs.remove("\(agentId):\(tabIdString)")
            }
            self.terminalTabs.removeAll { $0.id.uuidString == tabIdString }
            if self.activeTerminalTabId == tabIdString {
                self.activeTerminalTabId = self.terminalTabs.last?.id.uuidString
            }
        }
    }
    
    func getLauncher(for tabIdString: String) -> TerminalLauncher? {
        terminalLaunchers[tabIdString]
    }

    /// Observe the launcher's buffer-driven liveState and bridge it into the agent
    /// model so SwiftUI views show "Needs Approval" with real option labels.
    /// No-op if this agent+tab pair is already being observed.
    private func observeLiveState(for agentId: String, tabId: String, launcher: TerminalLauncher) {
        let key = "\(agentId):\(tabId)"
        guard !observedAgentTabs.contains(key) else { return }
        observedAgentTabs.insert(key)

        launcher.$liveState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                NSLog("[Pulse] observeLiveState sink fired for \(agentId): state=\(state)")
                guard let self = self, var agent = self.agentMap[agentId],
                      agent.controlMode == .owned else {
                    NSLog("[Pulse] observeLiveState: guard failed (controlMode != .owned or agent missing)")
                    return
                }

                switch state {
                case .needsApproval(let prompt):
                    NSLog("[Pulse] observeLiveState: setting agent.status = .needsApproval (\(prompt.options.count) options)")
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



                    PulseLogger.info("Buffer detector: needsApproval for \(agent.projectName) (\(prompt.options.count) options)", category: .terminal)

                case .startup, .streaming, .quiet:
                    // If we had an owned approval, clear it now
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
                            self.notifiedApprovals.remove(agentId)
                            PulseLogger.info("Buffer detector: cleared approval for \(agent.projectName)", category: .terminal)
                        }
                        agent.status = newStatus
                        self.agentMap[agentId] = agent
                        self.publishState()
                        if self.agentNeedingApproval == agentId {
                            self.agentNeedingApproval = nil
                        }
                    }
                }
            }
            .store(in: &cancellables)

        // Bridge isRunning: when the subprocess exits (user typed `exit`, claude finished,
        // or process killed), transition the owned agent to .completed. See decisions/013.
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
                    PulseLogger.info("Agent transition \(agentId): \(previous) → .completed (process exited)", category: .state)
                }
                
                if changed || !running {
                    self.agentMap[agentId] = agent
                    self.publishState()
                }
            }
            .store(in: &cancellables)
    }

    /// Periodic check: for every open terminal tab, ensure its agent is .owned
    /// and the liveState bridge is wired. Handles terminals opened from recent
    /// sessions (before the agent was created) and app-restart scenarios.
    ///
    /// Matches by, in priority order:
    ///   1. `tab.agentId` when present
    ///   2. agent's real project cwd (read from JSONL) == tab.directory
    ///   3. projectName fallback (last resort — names can collide across projects)
    ///
    /// Prior to 2026-05-23 this matched `storageDir == tabPath`, which always
    /// failed because storageDir is `~/.claude/projects/-Users-…` while the
    /// tab path is the real project cwd. See decisions/009 for context.
    private func resolveAnyAgentCwd(agent: Agent) -> URL? {
        switch agent.provider {
        case .claude:
            return resolveAgentCwd(agentId: agent.id)
        case .antigravity, .opencode:
            if let session = recentSessions.first(where: { $0.id == agent.id }) {
                return session.directoryURL
            }
            return nil
        }
    }

    private func autoWireTerminalBridges() {
        for tab in terminalTabs {
            guard let launcher = terminalLaunchers[tab.id.uuidString] else { continue }

            if let agentId = tab.agentId, self.agents.contains(where: { $0.id == agentId }) {
                ensureOwnedBridge(for: agentId, tabId: tab.id.uuidString, launcher: launcher)
                continue
            }

            let tabPath = tab.directory.resolvingSymlinksInPath().path
            var matched = false
            for agent in self.agents {
                let agentCwd = resolveAnyAgentCwd(agent: agent)?.resolvingSymlinksInPath().path
                if agentCwd == tabPath {
                    PulseLogger.info("autoWire: cwd match tab=\(tab.agentName) → agent=\(agent.projectName)", category: .monitoring)
                    ensureOwnedBridge(for: agent.id, tabId: tab.id.uuidString, launcher: launcher)
                    matched = true
                    break
                }
            }
            if matched { continue }

            for agent in self.agents {
                if agent.projectName == tab.agentName {
                    PulseLogger.info("autoWire: name match tab=\(tab.agentName) → agent=\(agent.projectName)", category: .monitoring)
                    ensureOwnedBridge(for: agent.id, tabId: tab.id.uuidString, launcher: launcher)
                    break
                }
            }
        }
    }

    /// Resolves the launcher associated with an agent. Tabs opened from Recent
    /// Sessions have `agentId: nil`, so fall back to cwd / projectName matching —
    /// the same logic `autoWireTerminalBridges` uses to wire the liveState bridge.
    func resolveLauncher(for agentId: String) -> TerminalLauncher? {
        if let tab = terminalTabs.first(where: { $0.agentId == agentId }),
           let launcher = terminalLaunchers[tab.id.uuidString] {
            return launcher
        }

        guard let agent = self.agents.first(where: { $0.id == agentId }) else { return nil }
        let agentCwd = resolveAnyAgentCwd(agent: agent)?.resolvingSymlinksInPath().path

        for tab in terminalTabs {
            let tabPath = tab.directory.resolvingSymlinksInPath().path
            let cwdMatch = (agentCwd != nil) && (agentCwd == tabPath)
            let nameMatch = tab.agentName == agent.projectName
            if cwdMatch || nameMatch {
                if let launcher = terminalLaunchers[tab.id.uuidString] {
                    NSLog("[Pulse] resolveLauncher: \(cwdMatch ? "cwd" : "name") match for agent=\(agent.projectName) → tab=\(tab.agentName)")
                    return launcher
                }
            }
        }
        return nil
    }

    @discardableResult
    func sendApprovalOption(_ option: ApprovalOption, for agentId: String) -> Bool {
        if sendApprovalOptionLocal(option, for: agentId) {
            return true
        }
        if antigravityMonitor.sendApprovalOption(option, for: agentId) {
            return true
        }
        if openCodeMonitor.sendApprovalOption(option, for: agentId) {
            return true
        }
        return false
    }

    private func sendApprovalOptionLocal(_ option: ApprovalOption, for agentId: String) -> Bool {
        guard let _ = agentMap[agentId] else { return false }
        guard let launcher = resolveLauncher(for: agentId) else {
            PulseLogger.warning("sendApprovalOptionLocal: no launcher for agent \(agentId)", category: .state)
            PulseMetrics.increment("approvalsFailed")
            return false
        }

        launcher.send(text: option.payload)
        PulseMetrics.increment("approvalsSent")
        PulseLogger.info("Approval sent: option \(option.id) (\(option.label)) for agent \(agentId)", category: .state)

        DispatchQueue.main.async {
            if var agent = self.agentMap[agentId] {
                agent.pendingApprovals.removeAll()
                agent.status = .active
                self.agentMap[agentId] = agent
                self.publishState()
            }
            if self.agentNeedingApproval == agentId {
                self.agentNeedingApproval = nil
            }
            self.notifiedApprovals.remove(agentId)
        }
        return true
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
            self.claudeRecentSessions = computed
        }
    }

    /// Pure function: scan a root URL and compute recent sessions list.
    /// Exposed for testability.
    func computeRecentSessions(rootURL: URL, openTabPaths: Set<String>) -> [RecentSession] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: rootURL,
                                            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
                                            options: [.skipsPackageDescendants]) else { return [] }

        // Per project-storage-dir: (storageDirURL, modDate, sessionId, jsonlURL of most-recent session)
        var dirActivity: [String: (URL, Date, String, URL)] = [:]

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl",
                  !fileURL.path.contains("/subagents/"),
                  fileURL.path.contains("/projects/") else { continue }

            let dirURL = fileURL.deletingLastPathComponent()
            let dirPath = dirURL.path
            let sessionId = fileURL.deletingPathExtension().lastPathComponent

            let modDate = (try? fileURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date.distantPast

            if let existing = dirActivity[dirPath] {
                if modDate > existing.1 { dirActivity[dirPath] = (dirURL, modDate, sessionId, fileURL) }
            } else {
                dirActivity[dirPath] = (dirURL, modDate, sessionId, fileURL)
            }
        }

        // Normalize open tab paths (resolve symlinks like /tmp → /private/tmp)
        let normalizedOpenPaths = Set(openTabPaths.map {
            URL(fileURLWithPath: $0).resolvingSymlinksInPath().path
        })

        let sessions = dirActivity.map { (dirPath, pair) -> RecentSession in
            let (storageDirURL, date, sessionId, jsonlURL) = pair
            let projectName = deriveProjectName(from: storageDirURL)
            let source = AgentSource.detect(folderPath: dirPath)
            // claude --resume resolves the project by cwd, so the terminal must launch in
            // the real project directory — not the ~/.claude/projects/<encoded> storage dir.
            // The cwd is recorded on user/assistant messages inside the JSONL.
            let realCwd = readSessionCwd(from: jsonlURL) ?? storageDirURL
            return RecentSession(id: dirPath, projectName: projectName, directoryURL: realCwd, lastActivity: date, source: source, sessionId: sessionId)
        }
        .filter { !normalizedOpenPaths.contains($0.directoryURL.resolvingSymlinksInPath().path) }
        .sorted { $0.lastActivity > $1.lastActivity }
        .prefix(10)

        return Array(sessions)
    }

    /// Read the real working directory recorded in a Claude Code session JSONL.
    /// The cwd is set on user/assistant message lines; earlier lines (permission-mode,
    /// snapshot, ai-title) don't have it. Returns nil if no usable cwd is found or
    /// the path no longer exists on disk.
    func readSessionCwd(from jsonlURL: URL) -> URL? {
        guard let handle = try? FileHandle(forReadingFrom: jsonlURL) else { return nil }
        defer { try? handle.close() }

        // 64 KB is enough to cover the first dozens of JSONL lines without slurping huge files.
        guard let data = try? handle.read(upToCount: 64 * 1024),
              let chunk = String(data: data, encoding: .utf8) else { return nil }

        for line in chunk.split(separator: "\n") {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let cwd = json["cwd"] as? String,
                  !cwd.isEmpty else { continue }
            let url = URL(fileURLWithPath: cwd)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return url
        }
        return nil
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
                for (index, block) in contentArray.enumerated() {
                    if block["type"] as? String == "text", let text = block["text"] as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let thinkingId = "thinking-\(lineNumber)-\(index)"
                        let thinkingEvent = TimelineEvent(
                            id: thinkingId,
                            type: .thinking,
                            timestamp: Date(),
                            title: "Thinking",
                            detail: text
                        )
                        if !agent.timelineEvents.contains(where: { $0.id == thinkingId }) {
                            agent.timelineEvents.append(thinkingEvent)
                            updated = true
                        }
                    }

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

                        // Store pending approval detail — only for .watching agents;
                        // .owned agents get their approvals from the buffer detector.
                        let approval = PendingApproval(
                            id: toolId,
                            toolName: toolName,
                            description: description,
                            rawInput: codableInput,
                            timestamp: Date(),
                            source: .jsonl(rawInput: codableInput)
                        )
                        if agent.controlMode != .owned {
                            agent.pendingApprovals.append(approval)
                        }

                        // Add action event
                        let actionEvent = TimelineEvent(
                            id: toolId,
                            type: .action,
                            timestamp: Date(),
                            title: "Action: \(toolName)",
                            detail: description
                        )
                        if !agent.timelineEvents.contains(where: { $0.id == toolId }) {
                            agent.timelineEvents.append(actionEvent)
                            updated = true
                        }

                        let exemptTools = ["Task", "Agent", "AskUserQuestion", "Explore", "NotebookEdit"]
                        if !exemptTools.contains(toolName) {
                            hasNonExemptTool = true

                            // Add approval event
                            let approvalEvent = TimelineEvent(
                                id: "\(toolId)-approval",
                                type: .approval,
                                timestamp: Date(),
                                title: "Awaiting Approval",
                                detail: "Awaiting permission to execute tool: \(toolName)"
                            )
                            if !agent.timelineEvents.contains(where: { $0.id == approvalEvent.id }) {
                                agent.timelineEvents.append(approvalEvent)
                                updated = true
                            }
                        }

                        PulseLogger.debug("Tool use recorded: \(toolName) [\(toolId)] for agent \(agent.projectName)", category: .parse)
                        PulseMetrics.increment("toolsProcessed")
                    }
                }
            }
            
            if hasToolUse {
                if agent.controlMode != .owned, agent.status != .needsApproval {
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
                if agent.controlMode != .owned {
                    startWaitingTimer(for: agentId)
                }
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

                        // Add result event
                        var resultString = block["content"] as? String ?? (block["output"] as? String) ?? "Success"
                        if resultString.count > 500 {
                            resultString = String(resultString.prefix(500)) + "..."
                        }
                        let isError = block["is_error"] as? Bool ?? false
                        let resultEvent = TimelineEvent(
                            id: "\(toolId)-result",
                            type: isError ? .system : .result,
                            timestamp: Date(),
                            title: isError ? "Tool Failed" : "Tool Succeeded",
                            detail: resultString
                        )
                        if !agent.timelineEvents.contains(where: { $0.id == resultEvent.id }) {
                            agent.timelineEvents.append(resultEvent)
                            updated = true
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
                    agent.backgroundAgentToolIds.removeAll()
                    if agent.controlMode != .owned {
                        agent.pendingApprovals.removeAll()
                        notifiedApprovals.remove(agentId)
                    }
                    cancelPermissionTimer(for: agentId)
                    cancelWaitingTimer(for: agentId)
                    updated = true

                    // Timeline user prompt event
                    if let userText = contentArray.first?["text"] as? String, !userText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        var promptStr = userText
                        if promptStr.count > 300 {
                            promptStr = String(promptStr.prefix(300)) + "..."
                        }
                        let userEvent = TimelineEvent(
                            id: "user-prompt-\(lineNumber)",
                            type: .system,
                            timestamp: Date(),
                            title: "User Prompt",
                            detail: promptStr
                        )
                        if !agent.timelineEvents.contains(where: { $0.id == userEvent.id }) {
                            agent.timelineEvents.append(userEvent)
                        }
                    }
                }
            } else if let contentString = (json["content"] as? String) ?? (json["message"] as? [String: Any])?["content"] as? String, !contentString.isEmpty {
                // reset
                PulseLogger.debug("String user message; resetting agent state for \(agent.projectName)", category: .parse)
                agent.activeToolIds.removeAll()
                agent.activeToolDescriptions.removeAll()
                agent.backgroundAgentToolIds.removeAll()
                if agent.controlMode != .owned {
                    agent.pendingApprovals.removeAll()
                    notifiedApprovals.remove(agentId)
                }
                cancelPermissionTimer(for: agentId)
                cancelWaitingTimer(for: agentId)
                updated = true

                // Timeline user prompt event
                var promptStr = contentString
                if promptStr.count > 300 {
                    promptStr = String(promptStr.prefix(300)) + "..."
                }
                let userEvent = TimelineEvent(
                    id: "user-prompt-str-\(lineNumber)",
                    type: .system,
                    timestamp: Date(),
                    title: "User Prompt",
                    detail: promptStr
                )
                if !agent.timelineEvents.contains(where: { $0.id == userEvent.id }) {
                    agent.timelineEvents.append(userEvent)
                }
            }
            
        } else if type == "system" {
            if (json["subtype"] as? String) == "turn_duration" {
                let wasActive = agent.status == .active || agent.status == .needsApproval
                let duration = (json["turn_duration"] as? TimeInterval) ?? 0
                
                // Auto-cleanup flag file on session turn completion
                let flagFile = "/tmp/claude-agent-monitor/approve.flag"
                try? FileManager.default.removeItem(atPath: flagFile)
                
                // For .owned agents, the buffer-driven detector owns status/pendingApprovals.
                // Only reset tool tracking; leave status alone.
                agent.status = .idle
                agent.pendingApprovals.removeAll()
                notifiedApprovals.remove(agentId)
                agent.activeToolIds.removeAll()
                agent.activeToolDescriptions.removeAll()
                cancelPermissionTimer(for: agentId)
                cancelWaitingTimer(for: agentId)
                updated = true
                PulseLogger.info("Turn completed for agent \(agent.projectName) (duration: \(String(format: "%.2f", duration))s)", category: .state)
                PulseMetrics.recordTimer("turnDuration", duration: duration)


                // Add timeline event for turn completed
                let turnEvent = TimelineEvent(
                    id: "turn-completed-\(lineNumber)",
                    type: .system,
                    timestamp: Date(),
                    title: "Turn Completed",
                    detail: "Duration: \(String(format: "%.2f", duration))s"
                )
                if !agent.timelineEvents.contains(where: { $0.id == turnEvent.id }) {
                    agent.timelineEvents.append(turnEvent)
                }
            }
        } else if type == "progress" {
            // Progress records don't reset the permission timer anymore.
            // This prevents "Active" status from being stuck due to frequent heartbeats.
            PulseLogger.debug("Progress record: \(agent.projectName)", category: .parse)
        }
        
        // Write back: for .owned agents, only merge tool tracking fields to avoid
        // overwriting buffer-driven status/pendingApprovals set on the main thread.
        if agent.controlMode == .owned, var current = agentMap[agentId] {
            current.activeToolIds = agent.activeToolIds
            current.activeToolDescriptions = agent.activeToolDescriptions
            current.backgroundAgentToolIds = agent.backgroundAgentToolIds
            current.timelineEvents = agent.timelineEvents
            current.lastUpdate = agent.lastUpdate
            agentMap[agentId] = current
        } else {
            agentMap[agentId] = agent
        }
        
        if updated {
            publishState()
        }
    }
    
    // MARK: - Timers
    
    private func startPermissionTimer(for agentId: String) {
        // Buffer-driven detection handles .owned agents; the JSONL timer is only
        // authoritative for .watching agents where we have no PTY access.
        guard agentMap[agentId]?.controlMode == .watching else { return }

        permissionTimers[agentId]?.invalidate()
        permissionTimers[agentId] = Timer.scheduledTimer(withTimeInterval: permissionDelay, repeats: false) { [weak self] _ in
            guard let self = self, var agent = self.agentMap[agentId] else { return }
            if !agent.activeToolIds.isEmpty {
                agent.status = .needsApproval
                self.agentMap[agentId] = agent
                self.publishState()


            }
            self.permissionTimers.removeValue(forKey: agentId)
        }
    }
    
    private func trackAgentTransitions(newAgents: [Agent]) {
        let skipTrigger = isInitializing
        
        for agent in newAgents {
            let prevStatus = lastAgentStatus[agent.id]
            
            if prevStatus != agent.status {
                if let prev = prevStatus {
                    NSLog("[Pulse] Agent transition \(agent.id) (\(agent.projectName)): \(prev) → \(agent.status)")
                    
                    if agent.status == .needsApproval && prev != .needsApproval {
                        if !self.notifiedApprovals.contains(agent.id) {
                            self.notifiedApprovals.insert(agent.id)
                            if !skipTrigger {
                                self.fireApprovalNotification(agent: agent)
                                self.playApprovalSound()
                                PulseMetrics.increment("approvalNotificationsFired")
                            }
                            DispatchQueue.main.async {
                                self.agentNeedingApproval = agent.id
                            }
                        }
                    } else if (agent.status == .idle || agent.status == .completed) && prev == .active {
                        if !skipTrigger {
                            self.playSuccessSound()
                            PulseMetrics.increment("successSoundsPlayed")
                        }
                        if self.agentNeedingApproval == agent.id {
                            DispatchQueue.main.async {
                                self.agentNeedingApproval = nil
                            }
                        }
                    }
                }
                lastAgentStatus[agent.id] = agent.status
            }
        }
        
        // Clean up removed agents
        let currentIds = Set(newAgents.map(\.id))
        let removedIds = Set(lastAgentStatus.keys).subtracting(currentIds)
        for id in removedIds {
            lastAgentStatus.removeValue(forKey: id)
            notifiedApprovals.remove(id)
            if agentNeedingApproval == id {
                agentNeedingApproval = nil
            }
        }
    }

    private func playSuccessSound() {
        DispatchQueue.main.async {
            NSSound(named: NSSound.Name("Glass"))?.play()
        }
    }

    private func playApprovalSound() {
        DispatchQueue.main.async {
            NSSound(named: NSSound.Name("Basso"))?.play()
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
        
        // Critical interruption level and sound to bypass Focus / Do Not Disturb
        if #available(macOS 12.0, *) {
            content.interruptionLevel = .critical
            content.sound = .defaultCritical
        } else {
            content.sound = .default
        }
        
        let request = UNNotificationRequest(
            identifier: "approval-\(agent.id)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
    
    // MARK: - Remote Approval
    
    @discardableResult
    func approveAgent(_ agentId: String) -> Bool {
        if approveAgentLocal(agentId) {
            return true
        }
        if antigravityMonitor.approveAgent(agentId) {
            return true
        }
        if openCodeMonitor.approveAgent(agentId) {
            return true
        }
        return false
    }

    private func approveAgentLocal(_ agentId: String) -> Bool {
        guard let agent = agentMap[agentId] else { return false }
        
        if agent.controlMode == .owned,
           let approval = agent.primaryApproval,
           let options = approval.options {
            let selected = options.first(where: { $0.isDefault }) ?? options.first!
            sendApprovalOption(selected, for: agentId)
            return true
        }

        // Legacy flag-file path: kept until decisions/008 lands the PTY-driven
        // dispatch. See decisions/007 for the constraints — this only helps users
        // who installed approve_hook.sh as a Claude Code preToolUse hook.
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
        return true
    }

    @discardableResult
    func cancelApproval(for agentId: String) -> Bool {
        if cancelApprovalLocal(for: agentId) {
            return true
        }
        if antigravityMonitor.cancelApproval(for: agentId) {
            return true
        }
        if openCodeMonitor.cancelApproval(for: agentId) {
            return true
        }
        return false
    }

    private func cancelApprovalLocal(for agentId: String) -> Bool {
        guard let _ = agentMap[agentId] else { return false }

        let flagFile = "/tmp/claude-agent-monitor/approve.flag"
        try? FileManager.default.removeItem(atPath: flagFile)
        
        PulseLogger.info("Cancelled approval: removed flag file for agent \(agentId)", category: .state)

        // Reset approval UI state and agent status back to active
        DispatchQueue.main.async {
            if var agent = self.agentMap[agentId] {
                agent.pendingApprovals.removeAll()
                if agent.status == .needsApproval {
                    agent.status = .active
                }
                self.agentMap[agentId] = agent
                self.publishState()
            }
            if self.agentNeedingApproval == agentId {
                self.agentNeedingApproval = nil
            }
            self.notifiedApprovals.remove(agentId)
        }
        return true
    }
    
    private func cancelPermissionTimer(for agentId: String) {
        permissionTimers[agentId]?.invalidate()
        permissionTimers.removeValue(forKey: agentId)
    }
    
    private func startWaitingTimer(for agentId: String) {
        waitingTimers[agentId]?.invalidate()
        waitingTimers[agentId] = Timer.scheduledTimer(withTimeInterval: textIdleDelay, repeats: false) { [weak self] _ in
            guard let self = self, var agent = self.agentMap[agentId],
                  agent.controlMode != .owned else { return }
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
            self.claudeAgents = Array(self.agentMap.values).sorted(by: { $0.lastUpdate > $1.lastUpdate })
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
