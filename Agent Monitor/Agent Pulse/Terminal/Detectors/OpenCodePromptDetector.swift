import Foundation

struct OpenCodePromptDetector: TerminalSignalDetector {
    let name = "OpenCodePromptDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        let trimmedRows = rows.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let lastNonEmptyIdx = trimmedRows.lastIndex(where: { !$0.isEmpty }) else {
            return nil
        }
        
        let lastLine = trimmedRows[lastNonEmptyIdx]
        
        // Check for OpenCode specific prompt glyphs/headers
        for row in trimmedRows.suffix(5) {
            let lower = row.lowercased()
            if lower.contains("opencode") && (lower.contains("approve") || lower.contains("allow") || lower.contains("proceed") || lower.contains("[y/n]")) {
                return WaitingHint(
                    kind: .toolApproval,
                    detectedBy: name,
                    rawSnippet: row,
                    approvalOptions: ["Approve (y)", "Reject (n)"]
                )
            }
        }
        
        // Simple shell-style prompt "opencode>"
        if lastLine.contains("opencode>") || lastLine.hasSuffix("opencode>") {
            return WaitingHint(
                kind: .shell,
                detectedBy: name,
                rawSnippet: lastLine
            )
        }
        
        return nil
    }

    func detectDone(rows: [String]) -> DoneHint? {
        return nil
    }
}
