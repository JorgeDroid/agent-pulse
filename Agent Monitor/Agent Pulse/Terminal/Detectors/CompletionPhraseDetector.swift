import Foundation

struct CompletionPhraseDetector: TerminalSignalDetector {
    let name = "CompletionPhraseDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        return nil
    }

    func detectDone(rows: [String]) -> DoneHint? {
        let whitelist = ["session ended", "goodbye", "exited with code", "done."]
        
        for row in rows.suffix(5) {
            let lower = row.lowercased()
            for phrase in whitelist {
                if lower.contains(phrase) {
                    return DoneHint(
                        kind: .completionPhrase,
                        detectedBy: name,
                        rawSnippet: row
                    )
                }
            }
        }
        
        return nil
    }
}
