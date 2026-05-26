import Foundation

struct AntigravityPromptDetector: TerminalSignalDetector {
    let name = "AntigravityPromptDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        let trimmedRows = rows.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let lastNonEmptyIdx = trimmedRows.lastIndex(where: { !$0.isEmpty }) else {
            return nil
        }
        
        let lastLine = trimmedRows[lastNonEmptyIdx]
        
        // Check for interactive approval prompts (Continue? [y/N])
        for row in trimmedRows.suffix(5) {
            let lower = row.lowercased()
            if lower.contains("continue?") || lower.contains("[y/n]") || lower.contains("[y/n]?") {
                return WaitingHint(
                    kind: .toolApproval,
                    detectedBy: name,
                    rawSnippet: row,
                    approvalOptions: ["Yes (y)", "No (n)"]
                )
            }
        }
        
        // Check for shell prompt "agy>"
        if lastLine.contains("agy>") || lastLine.hasSuffix("agy>") {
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
