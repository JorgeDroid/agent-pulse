import Foundation

struct ShellPromptDetector: TerminalSignalDetector {
    let name = "ShellPromptDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        // Look at the last non-empty rows
        let trimmedRows = rows.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let lastNonEmptyIdx = trimmedRows.lastIndex(where: { !$0.isEmpty }) else {
            return nil
        }
        
        let lastLine = trimmedRows[lastNonEmptyIdx]
        
        // Typical shell prompts: end with %, $, #
        let promptSuffixes = ["%", "$", "#", ">"]
        
        for suffix in promptSuffixes {
            if lastLine.hasSuffix(suffix) {
                // If it's a shell prompt, usually there is a blank line or a system output line preceding it.
                // We want to avoid matching command lines that happen to end with these characters.
                // A safe heuristic is that the line is short or matches typical prompt patterns.
                let isLikelyPrompt = lastLine.count < 30
                if isLikelyPrompt {
                    return WaitingHint(
                        kind: .shell,
                        detectedBy: name,
                        rawSnippet: lastLine
                    )
                }
            }
        }
        
        return nil
    }

    func detectDone(rows: [String]) -> DoneHint? {
        return nil
    }
}
