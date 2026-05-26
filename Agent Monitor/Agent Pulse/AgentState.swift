import Foundation
import os

enum AgentStatus: String, Codable {
    case active = "Active"
    case idle = "Idle"
    case needsApproval = "Needs Approval"
    /// Terminal process ended cleanly. Distinct from `.idle` (which means stale /
    /// no terminal attached). See decisions/013-completed-state.
    case completed = "Completed"
}

enum ControlMode: Equatable {
    case owned
    case watching
}

enum ApprovalSource: Equatable {
    case ownedTerminal(prompt: DetectedPrompt)
    case jsonl(rawInput: [String: AnyCodable])
}

struct PendingApproval: Identifiable {
    let id: String          // tool_use id
    let toolName: String    // e.g. "Bash", "Edit", "Write"
    let description: String // human-readable description
    let rawInput: [String: AnyCodable]
    let timestamp: Date
    let source: ApprovalSource

    var commandPreview: String? {
        if case .jsonl(let input) = source {
            return input["command"]?.asString
        }
        return rawInput["command"]?.asString
    }

    var filePath: String? {
        if case .jsonl(let input) = source {
            return input["file_path"]?.asString
        }
        return rawInput["file_path"]?.asString
    }

    var options: [ApprovalOption]? {
        if case .ownedTerminal(let prompt) = source {
            return prompt.options
        }
        return nil
    }
}

enum TimelineEventType: String, Codable {
    case thinking = "Thinking"
    case action = "Action"
    case result = "Result"
    case approval = "Approval"
    case system = "System"
}

struct TimelineEvent: Identifiable, Codable, Equatable {
    let id: String
    let type: TimelineEventType
    let timestamp: Date
    let title: String
    let detail: String?

    static func == (lhs: TimelineEvent, rhs: TimelineEvent) -> Bool {
        lhs.id == rhs.id && lhs.type == rhs.type
    }
}

enum AgentProvider: String, Codable {
    case claude = "Claude Code"
    case antigravity = "Antigravity CLI"
    case opencode = "OpenCode"
    
    var icon: String {
        switch self {
        case .claude: return "🤖"
        case .antigravity: return "🌌"
        case .opencode: return "🔓"
        }
    }
    
    func resumeCommand(sessionId: String?) -> String {
        switch self {
        case .claude:
            return sessionId.map { "claude --resume \($0)" } ?? "claude --continue"
        case .antigravity:
            return sessionId.map { "agy --conversation \($0)" } ?? "agy --continue"
        case .opencode:
            return sessionId.map { "opencode --session \($0)" } ?? "opencode --continue"
        }
    }
}

struct Agent: Identifiable {
    let id: String
    var projectName: String
    let source: AgentSource
    var provider: AgentProvider = .claude
    var status: AgentStatus
    var lastUpdate: Date
    var controlMode: ControlMode = .watching
    var isTerminalRunning: Bool = true

    // Track tools that are currently running to decide status
    var activeToolIds: Set<String> = []

    // Map tool ID to friendly descriptions
    var activeToolDescriptions: [String: String] = [:]

    // Pending approvals with full detail
    var pendingApprovals: [PendingApproval] = []

    // Background agents are not counted for blocking
    var backgroundAgentToolIds: Set<String> = []

    // Timeline event logs
    var timelineEvents: [TimelineEvent] = []

    var currentForegroundToolCount: Int {
        activeToolIds.subtracting(backgroundAgentToolIds).count
    }

    var currentActionText: String? {
        for id in activeToolIds {
            if let desc = activeToolDescriptions[id] {
                return desc
            }
        }
        return nil
    }

    var primaryApproval: PendingApproval? {
        pendingApprovals.first
    }
}

struct RecentSession: Identifiable {
    let id: String
    let projectName: String
    let directoryURL: URL
    let lastActivity: Date
    let source: AgentSource
    var provider: AgentProvider = .claude
    var sessionId: String?
}

struct TerminalTab: Identifiable, Equatable {
    let id: UUID = UUID()
    /// nil when this is a standalone shell tab (not tied to an agent)
    let agentId: String?
    let agentName: String
    let directory: URL

    static func == (lhs: TerminalTab, rhs: TerminalTab) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Thread-Safe State Manager (Actor pattern)

actor StateManager {
    private var agents: [String: Agent] = [:]
    private var fileOffsets: [String: Int64] = [:]
    private var permissionTimers: [String: Timer] = [:]
    private var waitingTimers: [String: Timer] = [:]

    // MARK: - Agent Access

    func updateAgent(_ agent: Agent) {
        agents[agent.id] = agent
        PulseLogger.debug("Agent updated: \(agent.id) → \(agent.status)", category: .state)
        PulseMetrics.increment("agentUpdates")
    }

    func getAgent(_ id: String) -> Agent? {
        agents[id]
    }

    func allAgents() -> [Agent] {
        Array(agents.values).sorted { $0.lastUpdate > $1.lastUpdate }
    }

    func removeAgent(_ id: String) {
        agents.removeValue(forKey: id)
        fileOffsets.removeValue(forKey: id)
        PulseLogger.info("Agent removed: \(id)", category: .state)
    }

    func agentCount() -> Int {
        agents.count
    }

    // MARK: - File Offset Tracking

    func getFileOffset(_ filePath: String) -> Int64 {
        fileOffsets[filePath] ?? 0
    }

    func setFileOffset(_ filePath: String, offset: Int64) {
        fileOffsets[filePath] = offset
    }

    // MARK: - Timer Management

    func setPermissionTimer(_ agentId: String, timer: Timer) {
        permissionTimers[agentId] = timer
        PulseLogger.debug("Permission timer started: \(agentId)", category: .state)
    }

    func cancelPermissionTimer(_ agentId: String) {
        if let timer = permissionTimers.removeValue(forKey: agentId) {
            timer.invalidate()
            PulseLogger.debug("Permission timer cancelled: \(agentId)", category: .state)
        }
    }

    func setWaitingTimer(_ agentId: String, timer: Timer) {
        waitingTimers[agentId] = timer
        PulseLogger.debug("Waiting timer started: \(agentId)", category: .state)
    }

    func cancelWaitingTimer(_ agentId: String) {
        if let timer = waitingTimers.removeValue(forKey: agentId) {
            timer.invalidate()
            PulseLogger.debug("Waiting timer cancelled: \(agentId)", category: .state)
        }
    }

    // MARK: - Cleanup

    func cleanup() {
        let agentCount = agents.count
        let permCount = permissionTimers.count
        let waitCount = waitingTimers.count
        PulseLogger.info("State cleanup: \(agentCount) agents, \(permCount) permission timers, \(waitCount) waiting timers", category: .state)

        permissionTimers.values.forEach { $0.invalidate() }
        permissionTimers.removeAll()

        waitingTimers.values.forEach { $0.invalidate() }
        waitingTimers.removeAll()

        agents.removeAll()
        fileOffsets.removeAll()

        PulseLogger.info("State cleanup complete", category: .state)
        PulseMetrics.increment("cleanups")
    }
}
