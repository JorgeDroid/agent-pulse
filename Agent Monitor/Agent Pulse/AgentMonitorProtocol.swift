import Foundation
import Combine

protocol AgentMonitorProtocol: AnyObject {
    var agents: [Agent] { get }
    var recentSessions: [RecentSession] { get }
    
    func startMonitoring(in rootURL: URL)
    func stopMonitoring()
    
    // Interaction Adapters
    func approveAgent(_ agentId: String) -> Bool
    func cancelApproval(for agentId: String) -> Bool
    func sendApprovalOption(_ option: ApprovalOption, for agentId: String) -> Bool
    
    // Terminal Bridging Adapter
    func ensureOwnedBridge(for agentId: String, tabId: String, launcher: TerminalLauncher) -> Bool
}

// MARK: - Terminal Resolver Protocol (Delegate pattern for sub-monitors to resolve launchers)
protocol TerminalResolver: AnyObject {
    func resolveLauncher(for agentId: String) -> TerminalLauncher?
}
