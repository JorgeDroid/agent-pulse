import Foundation

enum AgentStatus: String {
    case active = "Active"
    case idle = "Idle"
    case needsApproval = "Needs Approval"
}

struct PendingApproval: Identifiable {
    let id: String          // tool_use id
    let toolName: String    // e.g. "Bash", "Edit", "Write"
    let description: String // human-readable description
    let rawInput: [String: Any] // full input for detail display
    let timestamp: Date
    
    var commandPreview: String? {
        rawInput["command"] as? String
    }
    
    var filePath: String? {
        rawInput["file_path"] as? String
    }
}

struct Agent: Identifiable {
    let id: String
    let projectName: String
    var status: AgentStatus
    var lastUpdate: Date
    
    // Track tools that are currently running to decide status
    var activeToolIds: Set<String> = []
    
    // Map tool ID to friendly descriptions
    var activeToolDescriptions: [String: String] = [:]
    
    // Pending approvals with full detail
    var pendingApprovals: [PendingApproval] = []
    
    // Background agents are not counted for blocking
    var backgroundAgentToolIds: Set<String> = []
    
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
