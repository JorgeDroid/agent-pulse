import Foundation

struct ProcessGoneDetector: TerminalSignalDetector {
    let name = "ProcessGoneDetector"

    func detectWaiting(rows: [String]) -> WaitingHint? {
        return nil
    }

    func detectDone(rows: [String]) -> DoneHint? {
        return nil
    }
}
