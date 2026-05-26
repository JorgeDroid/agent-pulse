import Foundation

struct ClaudeTurnFooterDetector: TerminalSignalDetector {
    let name = "ClaudeTurnFooterDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        return nil
    }

    func detectDone(rows: [String]) -> DoneHint? {
        for row in rows.suffix(5) {
            let trimmed = row.trimmingCharacters(in: .whitespacesAndNewlines)
            // Match Claude's turn completion footer: "✻ [N] tokens, [M]s" or similar
            if trimmed.contains("✻") && trimmed.contains("tokens") {
                return DoneHint(
                    kind: .completionPhrase,
                    detectedBy: name,
                    rawSnippet: trimmed
                )
            }
        }
        return nil
    }
}
