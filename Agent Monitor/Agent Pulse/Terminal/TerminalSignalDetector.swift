import Foundation

enum WaitingKind: String, Codable, Equatable {
    case shell
    case toolApproval
    case freeText
    case unknown
}

enum DoneKind: String, Codable, Equatable {
    case processExited
    case completionPhrase
    case shellPromptIdle
}

struct WaitingHint: Equatable, Codable {
    var kind: WaitingKind
    var detectedBy: String
    var rawSnippet: String?
    var approvalOptions: [String]? // present when kind == .toolApproval

    init(kind: WaitingKind, detectedBy: String, rawSnippet: String? = nil, approvalOptions: [String]? = nil) {
        self.kind = kind
        self.detectedBy = detectedBy
        self.rawSnippet = rawSnippet
        self.approvalOptions = approvalOptions
    }
}

struct DoneHint: Equatable, Codable {
    var kind: DoneKind
    var detectedBy: String
    var rawSnippet: String?
    var exitCode: Int32?

    init(kind: DoneKind, detectedBy: String, rawSnippet: String? = nil, exitCode: Int32? = nil) {
        self.kind = kind
        self.detectedBy = detectedBy
        self.rawSnippet = rawSnippet
        self.exitCode = exitCode
    }
}

enum TerminalObservedState: Equatable {
    case working
    case waiting(WaitingHint)
    case done(DoneHint)
}

protocol TerminalSignalDetector {
    var name: String { get }
    func detectWaiting(rows: [String]) -> WaitingHint?
    func detectDone(rows: [String]) -> DoneHint?
}
