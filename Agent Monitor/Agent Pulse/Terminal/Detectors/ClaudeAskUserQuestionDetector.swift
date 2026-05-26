import Foundation

struct ClaudeAskUserQuestionDetector: TerminalSignalDetector {
    let name = "ClaudeAskUserQuestionDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        let buffer = rows.joined(separator: "\n")
        guard let prompt = TerminalPromptDetector.detect(buffer) else {
            return nil
        }
        
        return WaitingHint(
            kind: .toolApproval,
            detectedBy: name,
            rawSnippet: prompt.questionLine,
            approvalOptions: prompt.options.map { $0.label }
        )
    }

    func detectDone(rows: [String]) -> DoneHint? {
        return nil
    }
}
