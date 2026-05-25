import AppKit
import Foundation

/// On-demand snapshot of app state for diagnosing terminal↔widget inconsistencies.
/// See .knowledge/modules/bug-capture.md and .knowledge/decisions/012-bug-capture-snapshots.md.
enum BugReporter {
    struct CaptureResult {
        let folderURL: URL?
        let durationMs: Int
    }

    @discardableResult
    static func capture(
        focal: Agent?,
        logMonitor: ClaudeLogMonitor,
        floatingManager: FloatingWindowManager,
        simulator: SimulatorManager
    ) -> CaptureResult {
        let start = Date()
        PulseLogger.info("BugReporter capture started", category: .ui)
        PulseMetrics.increment("bug_captures_total")

        guard let folder = makeCaptureFolder() else {
            PulseLogger.error("BugReporter could not create capture folder", category: .error)
            return CaptureResult(folderURL: nil, durationMs: 0)
        }

        let focalAgent = focal
            ?? logMonitor.agents.first(where: { $0.status == .needsApproval })
            ?? logMonitor.agents.first

        writeReport(folder: folder, focal: focalAgent, agents: logMonitor.agents, simulator: simulator, floatingManager: floatingManager)
        writeAgentState(folder: folder, agents: logMonitor.agents)
        writeWidgetState(folder: folder, floatingManager: floatingManager, agents: logMonitor.agents, focal: focalAgent)
        writeMetrics(folder: folder)
        writeAppInfo(folder: folder, simulator: simulator)
        writeJsonlTail(folder: folder, focal: focalAgent, logMonitor: logMonitor)
        writeTerminalTailStub(folder: folder, focal: focalAgent)

        let durationMs = Int(Date().timeIntervalSince(start) * 1000)
        PulseMetrics.recordTimer("bug_capture_duration_ms", duration: Double(durationMs) / 1000)
        PulseLogger.info("BugReporter capture completed in \(durationMs)ms → \(folder.lastPathComponent)", category: .ui)

        NSWorkspace.shared.activateFileViewerSelecting([folder])
        return CaptureResult(folderURL: folder, durationMs: durationMs)
    }

    // MARK: - Folder

    private static func makeCaptureFolder() -> URL? {
        let fm = FileManager.default
        guard let base = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        let bugs = base.appendingPathComponent("AgentPulse", isDirectory: true)
            .appendingPathComponent("bugs", isDirectory: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let stamp = formatter.string(from: Date())
        let short = UUID().uuidString.split(separator: "-").first.map(String.init) ?? "xxxxxxxx"
        let folder = bugs.appendingPathComponent("\(stamp)-\(short)", isDirectory: true)
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder
        } catch {
            PulseLogger.error("BugReporter folder create failed", category: .error, error: error)
            return nil
        }
    }

    // MARK: - report.md

    private static func writeReport(folder: URL, focal: Agent?, agents: [Agent], simulator: SimulatorManager, floatingManager: FloatingWindowManager) {
        let stamp = isoStamp()
        let focalLines: String = {
            guard let a = focal else { return "_(no active agent at moment of capture)_" }
            return """
            - **ID:** `\(a.id)`
            - **Project:** `\(a.projectName)`
            - **Source:** `\(a.source.displayName)`
            - **Status:** `\(a.status.rawValue)`
            - **Control mode:** `\(a.controlMode == .owned ? "owned" : "watching")`
            - **Active tools:** \(a.currentForegroundToolCount)
            - **Pending approvals:** \(a.pendingApprovals.count)
            """
        }()

        let widgetLines: String = {
            let count = agents.count
            let variant = widgetVariant(for: count)
            let cardVisible = agents.contains { $0.status == .needsApproval }
            let options = focal?.primaryApproval?.options?.map(\.label) ?? (cardVisible ? ["Approve", "Dismiss"] : [])
            let optionsStr = options.isEmpty ? "_(none)_" : options.map { "`\($0)`" }.joined(separator: ", ")
            return """
            - **isFloating:** \(floatingManager.isFloating)
            - **Agent count:** \(count)
            - **Rendered variant:** `\(variant)`
            - **Approval card visible:** \(cardVisible)
            - **Options shown in card:** \(optionsStr)
            """
        }()

        let body = """
        # [BUG-\(isoDate())] <fill in: what's broken in plain English>

        **Mismatch type:** `OPTIONS_DRIFT` | `STALE_WIDGET` | `STALE_TERMINAL` | `WRONG_OPTION_SENT` | `NO_OPTION_SENT` | `OTHER` *(circle one)*
        **Severity:** blocker | high | medium | low
        **Captured by:** BugReporter v1 (auto)
        **Status:** open
        **Captured at:** \(stamp)
        **Test mode:** \(simulator.isTesting)

        ---

        ## TL;DR
        _<one paragraph — what happened, what should have happened>_

        ## Repro
        1. _<step>_
        2. _<step>_
        3. _<step>_

        **Reliability:** always | intermittent (<N>%) | once

        ## Expected
        _<one sentence>_

        ## Actual
        _<one sentence>_

        ---

        ## State at moment of capture
        *(pre-filled by BugReporter)*

        ### Active agent
        \(focalLines)

        ### Widget snapshot
        \(widgetLines)

        ### Terminal snapshot
        - **Options Claude actually printed:** `[…fill in…]`
            *(BugReporter cannot read the TUI permission prompt — see decisions/007. Paste here.)*
        - **Visible terminal lines:** see `terminal-tail.txt` (stub in v1).

        ### Action taken
        - **Button clicked:** _<label>_ (index _<n>_)
        - **Payload sent to PTY:** _<bytes — e.g. "1\\n">_
        - **Timestamp:** _<ISO8601>_

        ### Response observed
        - **Next JSONL message:** see `jsonl-tail.txt`
        - **Visible TUI change:** yes — _<what>_ | no
        - **AgentState transition:** _<old>_ → _<new>_ (or "none")

        ---

        ## Files in this folder
        - `report.md` (this file)
        - `agent-state.json` — all agents at moment of capture
        - `widget-state.json` — what the floating widget would render right now
        - `metrics.json` — PulseMetrics snapshot
        - `app-info.txt` — version + environment
        - `jsonl-tail.txt` — last 200 lines of the focal agent's most-recent JSONL
        - `terminal-tail.txt` — placeholder (paste TUI output here)

        ## Hypothesis
        _<your best guess at root cause>_

        Related:
        - [[decisions/007-approval-flow-incomplete]]
        - [[decisions/012-bug-capture-snapshots]]

        ## Resolution
        _<empty until fixed>_
        """

        write(body, to: folder.appendingPathComponent("report.md"))
    }

    // MARK: - agent-state.json

    private static func writeAgentState(folder: URL, agents: [Agent]) {
        let payload: [[String: Any]] = agents.map { a in
            var dict: [String: Any] = [
                "id": a.id,
                "projectName": a.projectName,
                "source": a.source.displayName,
                "status": a.status.rawValue,
                "lastUpdate": isoStamp(a.lastUpdate),
                "controlMode": a.controlMode == .owned ? "owned" : "watching",
                "activeToolCount": a.activeToolIds.count,
                "foregroundToolCount": a.currentForegroundToolCount,
                "currentAction": a.currentActionText as Any
            ]
            dict["pendingApprovals"] = a.pendingApprovals.map { p -> [String: Any] in
                [
                    "toolUseId": p.id,
                    "toolName": p.toolName,
                    "description": p.description,
                    "timestamp": isoStamp(p.timestamp),
                    "commandPreview": p.commandPreview as Any,
                    "filePath": p.filePath as Any,
                    "options": p.options?.map { ["label": $0.label, "payload": $0.payload] } as Any
                ]
            }
            return dict
        }
        writeJSON(payload, to: folder.appendingPathComponent("agent-state.json"))
    }

    // MARK: - widget-state.json

    private static func writeWidgetState(folder: URL, floatingManager: FloatingWindowManager, agents: [Agent], focal: Agent?) {
        let cardVisible = agents.contains { $0.status == .needsApproval }
        let options = focal?.primaryApproval?.options?.map(\.label) ?? (cardVisible ? ["Approve", "Dismiss"] : [])
        let payload: [String: Any] = [
            "isFloating": floatingManager.isFloating,
            "agentCount": agents.count,
            "renderedVariant": widgetVariant(for: agents.count),
            "approvalCardVisible": cardVisible,
            "approvalCardOptions": options,
            "focalAgentId": focal?.id as Any
        ]
        writeJSON(payload, to: folder.appendingPathComponent("widget-state.json"))
    }

    // MARK: - metrics.json

    private static func writeMetrics(folder: URL) {
        writeJSON(PulseMetrics.snapshot(), to: folder.appendingPathComponent("metrics.json"))
    }

    // MARK: - app-info.txt

    private static func writeAppInfo(folder: URL, simulator: SimulatorManager) {
        let bundle = Bundle.main
        let info = bundle.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        let commit = info["GitCommitSHA"] as? String ?? "unknown"
        let macOS = ProcessInfo.processInfo.operatingSystemVersionString
        let locale = Locale.current.identifier
        let body = """
        version:  \(version)
        build:    \(build)
        commit:   \(commit)
        captured: \(isoStamp())
        macOS:    \(macOS)
        locale:   \(locale)
        testMode: \(simulator.isTesting)
        """
        write(body, to: folder.appendingPathComponent("app-info.txt"))
    }

    // MARK: - jsonl-tail.txt

    private static func writeJsonlTail(folder: URL, focal: Agent?, logMonitor: ClaudeLogMonitor) {
        let target = folder.appendingPathComponent("jsonl-tail.txt")
        guard let agent = focal else {
            write("<no focal agent — capture had zero agents>", to: target)
            return
        }
        let files = logMonitor.jsonlFiles(forAgentId: agent.id)
        guard let mostRecent = files.first else {
            write("<no .jsonl files found for agent \(agent.id) (\(agent.projectName))>", to: target)
            return
        }
        guard let contents = try? String(contentsOf: mostRecent, encoding: .utf8) else {
            write("<failed to read \(mostRecent.path)>", to: target)
            return
        }
        let lines = contents.split(separator: "\n", omittingEmptySubsequences: false)
        let tail = lines.suffix(200).joined(separator: "\n")
        let header = "# Tail of \(mostRecent.lastPathComponent) (last \(min(lines.count, 200)) of \(lines.count) lines)\n# Source: \(mostRecent.path)\n\n"
        write(header + tail, to: target)
    }

    // MARK: - terminal-tail.txt (v1 stub)

    private static func writeTerminalTailStub(folder: URL, focal: Agent?) {
        let msg = """
        <terminal buffer snapshot not implemented in v1>

        Why this is a stub: SwiftTerm does not currently expose a public "give me the
        last N visible rows as plain text" API for our PulseProcessTerminalView wrapper.
        Adding one is its own change; see PLAN.md ("Spike") and modules/bug-capture.md.

        For now, please paste the relevant ~20 lines of terminal output here, focused on:
          - The permission prompt Claude Code printed (with all numbered options)
          - Any output after you clicked the widget button
        """
        write(msg, to: folder.appendingPathComponent("terminal-tail.txt"))
        _ = focal
    }

    // MARK: - helpers

    private static func widgetVariant(for count: Int) -> String {
        switch count {
        case 0: return "empty"
        case 1: return "singleBar"
        case 2...5: return "multiBar"
        default: return "wideMultiBar"
        }
    }

    private static func isoStamp(_ date: Date = Date()) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: date)
    }

    private static func isoDate(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private static func write(_ contents: String, to url: URL) {
        do {
            try contents.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            PulseLogger.error("BugReporter write \(url.lastPathComponent) failed", category: .error, error: error)
        }
    }

    private static func writeJSON(_ value: Any, to url: URL) {
        let sanitized = sanitizeForJSON(value)
        do {
            let data = try JSONSerialization.data(withJSONObject: sanitized, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url, options: .atomic)
        } catch {
            PulseLogger.error("BugReporter writeJSON \(url.lastPathComponent) failed", category: .error, error: error)
        }
    }

    private static func sanitizeForJSON(_ value: Any) -> Any {
        switch value {
        case let dict as [String: Any]:
            return dict.mapValues { sanitizeForJSON($0) }
        case let array as [Any]:
            return array.map { sanitizeForJSON($0) }
        case is NSNull:
            return NSNull()
        case Optional<Any>.none:
            return NSNull()
        case let s as String: return s
        case let n as NSNumber: return n
        case let b as Bool: return b
        case let i as Int: return i
        case let d as Double: return d
        default:
            return String(describing: value)
        }
    }
}
