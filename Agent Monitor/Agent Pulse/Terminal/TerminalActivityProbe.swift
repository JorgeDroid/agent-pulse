import Foundation
import Combine

final class TerminalActivityProbe: ObservableObject {
    @Published private(set) var observedState: TerminalObservedState = .working

    var agentId: String? = nil
    var provider: String? = nil

    private let detectors: [TerminalSignalDetector]
    private let snapshotRows: () -> [String]

    private var quietTimer: Timer?
    private var staleTimer: Timer?
    private var tuiRescanTimer: Timer?

    private let queue = DispatchQueue.main // NSView / AppKit objects must be accessed on Main Thread

    init(detectors: [TerminalSignalDetector], snapshotRows: @escaping () -> [String]) {
        self.detectors = detectors
        self.snapshotRows = snapshotRows
    }

    func notifyBytes() {
        queue.async { [weak self] in
            guard let self = self else { return }

            if self.observedState != .working {
                self.transition(to: .working)
            }

            self.resetQuietTimer()
            self.cancelStaleTimer()
            self.cancelTuiRescanTimer()
        }
    }

    func notifyBell() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let id = self.agentId ?? "unknown"
            PulseLogger.debug("Probe bell rerun for \(id)", category: .terminalProbe)
            self.evaluateDetectors()
        }
    }

    func notifyProcessTerminated() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let id = self.agentId ?? "unknown"
            PulseLogger.info("TerminalActivityProbe notifyProcessTerminated on \(id): transitioning to .done(.processExited)", category: .terminalProbe)
            self.transition(to: .done(DoneHint(kind: .processExited, detectedBy: "ProcessGoneDetector")))
            self.shutdown()
        }
    }

    func shutdown() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.quietTimer?.invalidate()
            self.quietTimer = nil
            self.staleTimer?.invalidate()
            self.staleTimer = nil
            self.tuiRescanTimer?.invalidate()
            self.tuiRescanTimer = nil
        }
    }

    private func resetQuietTimer() {
        quietTimer?.invalidate()
        quietTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
            self?.quietTimerFired()
        }
    }

    private func quietTimerFired() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.evaluateDetectors()
        }
    }

    private func cancelStaleTimer() {
        staleTimer?.invalidate()
        staleTimer = nil
    }

    private func cancelTuiRescanTimer() {
        tuiRescanTimer?.invalidate()
        tuiRescanTimer = nil
    }

    private func evaluateDetectors() {
        let rows = snapshotRows()
        let id = agentId ?? "unknown"

        let startTime = DispatchTime.now()

        var matchedWaiting: WaitingHint?
        var matchedDone: DoneHint?

        for detector in detectors {
            let detStart = DispatchTime.now()
            if let hint = detector.detectWaiting(rows: rows) {
                matchedWaiting = hint
                let detElapsed = Double(DispatchTime.now().uptimeNanoseconds - detStart.uptimeNanoseconds) / 1_000_000.0
                PulseMetrics.recordTimer("terminal_probe_detect_ms", duration: detElapsed / 1000.0)

                let snippet = hint.rawSnippet ?? ""
                let truncated = snippet.count > 60 ? String(snippet.prefix(60)) + "..." : snippet
                PulseLogger.debug("Probe detector match: \(detector.name) on \(id): \(truncated)", category: .terminalProbe)
                PulseMetrics.increment("terminal_probe_detector_matches_total")
                break
            } else if let hint = detector.detectDone(rows: rows) {
                matchedDone = hint
                let detElapsed = Double(DispatchTime.now().uptimeNanoseconds - detStart.uptimeNanoseconds) / 1_000_000.0
                PulseMetrics.recordTimer("terminal_probe_detect_ms", duration: detElapsed / 1000.0)

                let snippet = hint.rawSnippet ?? ""
                let truncated = snippet.count > 60 ? String(snippet.prefix(60)) + "..." : snippet
                PulseLogger.debug("Probe detector match: \(detector.name) on \(id): \(truncated)", category: .terminalProbe)
                PulseMetrics.increment("terminal_probe_detector_matches_total")
                break
            } else {
                PulseMetrics.increment("terminal_probe_detector_no_match_total")
            }
        }

        if let waiting = matchedWaiting {
            transition(to: .waiting(waiting), detectorName: matchedWaiting?.detectedBy)
            armTuiRescanTimer()
            cancelStaleTimer()
        } else if let done = matchedDone {
            transition(to: .done(done), detectorName: matchedDone?.detectedBy)
            cancelTuiRescanTimer()
            cancelStaleTimer()
        } else {
            armStaleTimer()
            cancelTuiRescanTimer()
        }
    }

    private func armStaleTimer() {
        guard staleTimer == nil else { return }
        staleTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
            self?.staleTimerFired()
        }
    }

    private func staleTimerFired() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let rows = self.snapshotRows()
            let shellDetector = ShellPromptDetector()
            if let hint = shellDetector.detectWaiting(rows: rows) {
                self.transition(to: .done(DoneHint(kind: .shellPromptIdle, detectedBy: "ShellPromptDetector", rawSnippet: hint.rawSnippet)), detectorName: "ShellPromptDetector")
            } else {
                self.transition(to: .waiting(WaitingHint(kind: .unknown, detectedBy: "staleTimer")), detectorName: "staleTimer")
            }
        }
    }

    private func armTuiRescanTimer() {
        guard tuiRescanTimer == nil else { return }
        tuiRescanTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tuiRescanTimerFired()
        }
    }

    private func tuiRescanTimerFired() {
        queue.async { [weak self] in
            guard let self = self else { return }
            if case .waiting = self.observedState {
                self.evaluateDetectors()
            } else {
                self.cancelTuiRescanTimer()
            }
        }
    }

    private func transition(to newState: TerminalObservedState, detectorName: String? = nil) {
        let oldState = observedState
        guard oldState != newState else { return }

        observedState = newState

        let id = agentId ?? "unknown"
        let oldStr = String(describing: oldState)
        let newStr = String(describing: newState)
        let detector = detectorName ?? "None"
        PulseLogger.info("Probe \(id): \(oldStr) -> \(newStr) via \(detector)", category: .terminalProbe)

        PulseMetrics.increment("terminal_probe_transitions_total")
    }
}
