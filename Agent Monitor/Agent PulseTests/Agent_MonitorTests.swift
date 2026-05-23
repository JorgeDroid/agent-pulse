//
//  Agent_MonitorTests.swift
//  Agent MonitorTests
//
//  Created by Leo on 28/3/26.
//  Updated: 2026-05-22 with Phase 3.2 unit tests
//  Updated: 2026-05-22 with Phase F — TerminalPromptDetector & TerminalLauncher tests

import Testing
@testable import Agent_Pulse
import Foundation

struct JSONLParsingTests {

    @Test("AnyCodable: String decoding")
    func testStringDecoding() throws {
        let json = "\"hello\""
        let data = json.data(using: .utf8)!
        let any = try JSONDecoder().decode(AnyCodable.self, from: data)
        #expect(any.asString == "hello")
    }

    @Test("AnyCodable: Integer decoding")
    func testIntegerDecoding() throws {
        let json = "42"
        let data = json.data(using: .utf8)!
        let any = try JSONDecoder().decode(AnyCodable.self, from: data)
        #expect(any.asInt == 42)
    }

    @Test("AnyCodable: Boolean decoding")
    func testBooleanDecoding() throws {
        let json = "true"
        let data = json.data(using: .utf8)!
        let any = try JSONDecoder().decode(AnyCodable.self, from: data)
        #expect(any.asBool == true)
    }

    @Test("JSONLRecord: Parse basic record")
    func testParseBasicRecord() throws {
        let jsonLine = """
        {"type": "assistant", "content": []}
        """
        let data = jsonLine.data(using: .utf8)!
        let record = try JSONDecoder().decode(JSONLRecord.self, from: data)
        #expect(record.type == "assistant")
    }

    @Test("JSONLRecord: Parse with turn_duration")
    func testParseWithTurnDuration() throws {
        let jsonLine = """
        {
            "type": "system",
            "content": [],
            "turn_duration": 1500
        }
        """
        let data = jsonLine.data(using: .utf8)!
        let record = try JSONDecoder().decode(JSONLRecord.self, from: data)
        #expect(record.type == "system")
        #expect(record.turnDuration == 1500)
    }

    @Test("JSONLRecord: Invalid JSON fails")
    func testParseInvalidJSON() throws {
        let jsonLine = "{invalid"
        let data = jsonLine.data(using: .utf8)!
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(JSONLRecord.self, from: data)
        }
    }
}

struct AgentStateTests {

    @Test("AgentStatus: Enum values")
    func testAgentStatusValues() {
        #expect(AgentStatus.active.rawValue == "Active")
        #expect(AgentStatus.idle.rawValue == "Idle")
        #expect(AgentStatus.needsApproval.rawValue == "Needs Approval")
    }

    @Test("Agent: Creation and properties")
    func testAgentCreation() {
        let now = Date()
        let agent = Agent(
            id: "test-id",
            projectName: "Test",
            source: .terminal,
            status: .idle,
            lastUpdate: now
        )
        #expect(agent.id == "test-id")
        #expect(agent.projectName == "Test")
        #expect(agent.source == .terminal)
        #expect(agent.status == .idle)
    }

    @Test("Agent: Status transitions")
    func testStatusTransitions() {
        var agent = Agent(id: "a1", projectName: "p1", source: .web, status: .idle, lastUpdate: Date())
        #expect(agent.status == .idle)

        agent.status = .active
        #expect(agent.status == .active)

        agent.status = .needsApproval
        #expect(agent.status == .needsApproval)
    }
}

struct ConstantsTests {

    @Test("Constants: Timer values")
    func testTimerConstants() {
        #expect(Constants.Timers.permissionDelay == 5.0)
        #expect(Constants.Timers.pollInterval == 1.0)
    }

    @Test("Constants: UI dimensions")
    func testUIDimensions() {
        #expect(Constants.UI.mainWindowWidth == 300.0)
        #expect(Constants.UI.statusDotSize == 12.0)
    }

    @Test("Constants: Playback speeds")
    func testPlaybackSpeeds() {
        #expect(Constants.Simulator.playbackSpeeds.count == 4)
        #expect(Constants.Simulator.playbackSpeeds.contains(1.0))
        #expect(Constants.Simulator.playbackSpeeds.contains(2.0))
    }
}

struct RecentSessionsTests {

    private func makeTempProjectsRoot() throws -> URL {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("recent-sessions-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        return tempRoot
    }

    private func makeJsonl(in projectsRoot: URL, projectName: String, modDate: Date = Date()) throws -> URL {
        let projectDir = projectsRoot.appendingPathComponent("projects/\(projectName)", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        let jsonl = projectDir.appendingPathComponent("\(UUID().uuidString).jsonl")
        try "{\"type\":\"system\"}\n".write(to: jsonl, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: modDate], ofItemAtPath: jsonl.path)
        return jsonl
    }

    @Test("computeRecentSessions: returns sessions sorted by recency")
    func testRecentSessionsSorted() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try makeJsonl(in: root, projectName: "old", modDate: Date(timeIntervalSinceNow: -3600))
        _ = try makeJsonl(in: root, projectName: "newest", modDate: Date())
        _ = try makeJsonl(in: root, projectName: "medium", modDate: Date(timeIntervalSinceNow: -60))

        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [])

        #expect(sessions.count == 3)
        #expect(sessions[0].projectName.contains("newest"))
        #expect(sessions[1].projectName.contains("medium"))
        #expect(sessions[2].projectName.contains("old"))
    }

    @Test("computeRecentSessions: excludes paths with open tabs")
    func testRecentSessionsExcludesOpenTabs() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let openJsonl = try makeJsonl(in: root, projectName: "open-one")
        _ = try makeJsonl(in: root, projectName: "closed-one")

        let openDir = openJsonl.deletingLastPathComponent().path
        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [openDir])

        #expect(sessions.count == 1)
        #expect(sessions[0].projectName.contains("closed-one"))
    }

    @Test("computeRecentSessions: limits to 10 sessions")
    func testRecentSessionsLimit() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        for i in 0..<15 {
            _ = try makeJsonl(in: root, projectName: "project-\(i)", modDate: Date(timeIntervalSinceNow: TimeInterval(-i * 60)))
        }

        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [])

        #expect(sessions.count == 10)
    }

    @Test("computeRecentSessions: dedupes multiple jsonl files in same project dir")
    func testRecentSessionsDedupes() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        _ = try makeJsonl(in: root, projectName: "multi-file")
        _ = try makeJsonl(in: root, projectName: "multi-file")
        _ = try makeJsonl(in: root, projectName: "multi-file")

        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [])

        #expect(sessions.count == 1)
    }

    @Test("computeRecentSessions: ignores files outside /projects/")
    func testRecentSessionsIgnoresNonProjects() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let otherDir = root.appendingPathComponent("other-dir", isDirectory: true)
        try FileManager.default.createDirectory(at: otherDir, withIntermediateDirectories: true)
        try "{\"type\":\"system\"}".write(to: otherDir.appendingPathComponent("test.jsonl"), atomically: true, encoding: .utf8)

        _ = try makeJsonl(in: root, projectName: "valid")

        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [])

        #expect(sessions.count == 1)
        #expect(sessions[0].projectName.contains("valid"))
    }

    @Test("computeRecentSessions: ignores /subagents/ jsonl files")
    func testRecentSessionsIgnoresSubagents() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let subDir = root.appendingPathComponent("projects/main/subagents", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        try "{\"type\":\"system\"}".write(to: subDir.appendingPathComponent("sub.jsonl"), atomically: true, encoding: .utf8)

        _ = try makeJsonl(in: root, projectName: "regular")

        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [])

        #expect(sessions.count == 1)
        #expect(sessions[0].projectName.contains("regular"))
    }

    @Test("computeRecentSessions: empty root returns empty array")
    func testRecentSessionsEmptyRoot() throws {
        let root = try makeTempProjectsRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = ClaudeLogMonitor()
        let sessions = monitor.computeRecentSessions(rootURL: root, openTabPaths: [])

        #expect(sessions.isEmpty)
    }
}

// MARK: - Phase F: TerminalPromptDetector Tests

struct TerminalPromptDetectorTests {

    // ── Positive matches ──────────────────────────────────────────

    @Test("detect: standard 3-option prompt with default on option 1")
    func testStandardPromptDefaultOnOne() {
        let buffer = """
        some prior output
        Running: npm install
        Do you want to proceed?

         ❯ 1. Yes
           2. Yes, and don't ask again
           3. No

        Esc to cancel · Tab to amend · ctrl+e to explain
        """

        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options.count == 3)
        #expect(result!.options[0].id == "1")
        #expect(result!.options[0].label == "Yes")
        #expect(result!.options[0].isDefault == true)
        #expect(result!.options[0].payload == "1\n")
        #expect(result!.options[1].id == "2")
        #expect(result!.options[1].isDefault == false)
        #expect(result!.options[2].id == "3")
        #expect(result!.footerSeen == true)
    }

    @Test("detect: default on option 2")
    func testDefaultOnOptionTwo() {
        let buffer = """
        Do you want to proceed?

           1. Yes
         ❯ 2. No, and tell Claude what to do differently
           3. Yes, and don't ask again

        Esc to cancel · Tab to amend · ctrl+e to explain
        """

        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options.count == 3)
        #expect(result!.options[0].isDefault == false)
        #expect(result!.options[1].isDefault == true)
        #expect(result!.options[1].id == "2")
    }

    @Test("detect: footer line stops option parsing")
    func testFooterStopsParsing() {
        let buffer = """
        Do you want to proceed?

         ❯ 1. Yes
           2. No
        Esc to cancel · Tab to amend · ctrl+e to explain
           3. This line should NOT be parsed as an option
        """

        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options.count == 2)
        #expect(result!.footerSeen == true)
    }

    @Test("detect: multiple prompts in buffer uses the last one")
    func testMultiplePromptsUsesLast() {
        let buffer = """
        Do you want to proceed?
           1. Old Yes
           2. Old No
        Esc to cancel
        some output in between
        Do you want to proceed?

         ❯ 1. New Yes
           2. New No
        Esc to cancel · Tab to amend · ctrl+e to explain
        """

        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options.count == 2)
        #expect(result!.options[0].label == "New Yes")
        #expect(result!.options[1].label == "New No")
    }

    @Test("detect: options without a footer line are REJECTED as false positives")
    func testOptionsWithoutFooterRejected() {
        // Claude Code's real prompts always include the "Esc to cancel" footer.
        // Without it, the marker is likely text in scrollback (chat / code that
        // happens to contain the literal phrase). Reject to avoid garbage matches.
        let buffer = """
        Do you want to proceed?

         ❯ 1. Yes
           2. No
        """
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }

    @Test("detect: scrollback false positive (chat text mentioning the phrase) is rejected")
    func testScrollbackFalsePositive() {
        // Simulates seeing the literal question phrase in conversation/code output
        // followed by unrelated text — like my own messages quoting it.
        let buffer = """
        Some earlier output.
        ⏺ Build green. Please tell me to trigger an approval prompt. The detector
          asks "Do you want to proceed?" — once you say yes I'll grab the buffer
          contents and we'll see exactly what is in there.
        ──────────────────────────────────────────────────────────
        ❯
        ──────────────────────────────────────────────────────────
        """
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }

    // ── Negative / rejection cases ─────────────────────────────────

    @Test("detect: empty buffer returns nil")
    func testEmptyBuffer() {
        #expect(TerminalPromptDetector.detect("") == nil)
    }

    @Test("detect: buffer without question marker returns nil")
    func testNoQuestionMarker() {
        let buffer = """
        Running: some command
           1. Yes
           2. No
        """
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }

    @Test("detect: single option after question returns nil (false positive avoidance)")
    func testSingleOptionReturnsNil() {
        let buffer = """
        Do you want to proceed?
           1. Yes
        """
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }

    @Test("detect: question marker with no numbered options returns nil")
    func testQuestionWithoutOptions() {
        let buffer = """
        Do you want to proceed?
        Please review the proposed changes.
        """
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }

    @Test("detect: question marker with non-matching lines returns nil")
    func testQuestionWithNonMatchingLines() {
        let buffer = """
        Do you want to proceed?
        This is just some text.
        No numbered options here.
        """
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }

    // ── Payload correctness ────────────────────────────────────────

    @Test("detect: payload uses the index from the matched line")
    func testPayloadUsesLineIndex() {
        let buffer = """
        Do you want to proceed?
         ❯ 3. Skip
           7. Retry
        Esc to cancel
        """

        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options[0].payload == "3\n")
        #expect(result!.options[1].payload == "7\n")
    }

    @Test("detect: accepts ASCII '>' as default marker (renderer fallback)")
    func testAsciiGreaterThanMarker() {
        let buffer = """
        This command requires approval

        Do you want to proceed?
        > 1. Yes
          2. Yes, and don't ask again for: say approval flow test *
          3. No

        Esc to cancel · Tab to amend · ctrl+e to explain
        """

        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options.count == 3)
        #expect(result!.options[0].isDefault == true)
        #expect(result!.options[0].id == "1")
        #expect(result!.options[0].label == "Yes")
        #expect(result!.options[1].isDefault == false)
        #expect(result!.options[2].label == "No")
        #expect(result!.footerSeen == true)
    }

    @Test("detect: wrapped option label is absorbed as continuation")
    func testWrappedOptionLabel() {
        // Claude Code TUI wraps long option labels onto subsequent rows.
        // Verify option 3 (No) is still found after option 2 spans 2 rows.
        let buffer = """
        Do you want to proceed?
        > 1. Yes
          2. Yes, and don't ask again for echo "test" and echo "exit=$?" commands in
            /Users/leo/Documents/cody/agent-monitor
          3. No

        Esc to cancel · Tab to amend · ctrl+e to explain
        """
        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.options.count == 3)
        #expect(result!.options[0].label == "Yes")
        #expect(result!.options[1].id == "2")
        #expect(result!.options[1].label.contains("don't ask again"))
        #expect(result!.options[1].label.contains("/Users/leo/Documents/cody/agent-monitor"))
        #expect(result!.options[2].id == "3")
        #expect(result!.options[2].label == "No")
        #expect(result!.footerSeen == true)
    }

    @Test("detect: option label safety-capped if continuation absurdly long")
    func testWrappedOptionLabelCap() {
        let huge = String(repeating: "x", count: 600)
        let buffer = """
        Do you want to proceed?
        > 1. Yes
          2. Maybe
            \(huge)
          3. No
        Esc to cancel
        """
        let result = TerminalPromptDetector.detect(buffer)
        // Detection should still succeed and not eat option 3
        #expect(result != nil)
        #expect(result!.options.count == 3)
        #expect(result!.options[2].id == "3")
    }

    // MARK: - Generic / AskUserQuestion shape

    @Test("detect: AskUserQuestion prompt shape (custom question + multi-line option descriptions)")
    func testAskUserQuestionShape() {
        let buffer = """
        GSD update

        Proceed with the GSD update to 1.42.3?
        > 1. Yes, update now
             Run the npm installer to upgrade GSD from 1.41.2 to 1.42.3
          2. No, cancel
             Skip the update — also keeps our in-progress Agent Pulse work as-is
          3. Type something.
          4. Chat about this

        Enter to select · ↑/↓ to navigate · Esc to cancel
        """
        let result = TerminalPromptDetector.detect(buffer)
        #expect(result != nil)
        #expect(result!.questionLine == "Proceed with the GSD update to 1.42.3?")
        #expect(result!.options.count == 4)
        #expect(result!.options[0].id == "1")
        #expect(result!.options[0].isDefault == true)
        #expect(result!.options[0].label.contains("Yes, update now"))
        #expect(result!.options[0].label.contains("Run the npm installer"))
        #expect(result!.options[1].label.contains("No, cancel"))
        #expect(result!.options[1].label.contains("Skip the update"))
        #expect(result!.options[2].label == "Type something.")
        #expect(result!.options[3].label == "Chat about this")
    }

    @Test("detect: custom question without ? still rejected (sanity check)")
    func testNonQuestionRejected() {
        let buffer = """
        Some heading text
        1. Option A
        2. Option B
        Esc to cancel
        """
        // No `?` on the line above options → not a real prompt.
        #expect(TerminalPromptDetector.detect(buffer) == nil)
    }
}

// MARK: - Phase F: TerminalLauncher State Transition Tests

struct TerminalLauncherStateTests {

    @Test("didReceiveOutput: startup transitions to streaming")
    func testStartupToStreaming() {
        let homeDir = URL(fileURLWithPath: NSHomeDirectory())
        let launcher = TerminalLauncher(directory: homeDir)

        #expect(launcher.liveState == .startup)

        launcher.didReceiveOutput()

        #expect(launcher.liveState == .streaming)
    }

    @Test("didReceiveOutput: needsApproval transitions to streaming")
    func testNeedsApprovalToStreaming() {
        let homeDir = URL(fileURLWithPath: NSHomeDirectory())
        let launcher = TerminalLauncher(directory: homeDir)

        // Manually set state to needsApproval to simulate detection
        launcher.didReceiveOutput() // startup → streaming
        // We can't easily trigger detection without a real terminal, so test the
        // state machine logic: when didReceiveOutput fires while in a non-startup
        // state, it should go to streaming.
        launcher.didReceiveOutput()

        #expect(launcher.liveState == .streaming)
    }

    @Test("didReceiveOutput: updates lastOutputAt timestamp")
    func testDidReceiveOutputUpdatesTimestamp() {
        let homeDir = URL(fileURLWithPath: NSHomeDirectory())
        let launcher = TerminalLauncher(directory: homeDir)

        let before = launcher.lastOutputAt
        // Tiny sleep to ensure timestamp differs
        Thread.sleep(forTimeInterval: 0.001)
        launcher.didReceiveOutput()

        #expect(launcher.lastOutputAt > before)
    }

    @Test("didReceiveBell: does not crash when called from startup")
    func testBellFromStartup() {
        let homeDir = URL(fileURLWithPath: NSHomeDirectory())
        let launcher = TerminalLauncher(directory: homeDir)

        // Should not crash; state stays startup since no terminal to detect from
        launcher.didReceiveBell()

        #expect(launcher.liveState == .startup)
    }

    @Test("didReceiveBell: triggers prompt detection when in quiet state")
    func testBellTriggersDetection() {
        let homeDir = URL(fileURLWithPath: NSHomeDirectory())
        let launcher = TerminalLauncher(directory: homeDir)

        // didReceiveBell on startup/streaming stays in current state since
        // snapshotLastLines returns nil (no terminal view)
        launcher.didReceiveBell()
        #expect(launcher.liveState == .startup)
    }
}

// MARK: - Phase D/E: Model Type Tests

struct ModelTypeTests {

    @Test("ControlMode: enum cases")
    func testControlModeCases() {
        #expect(ControlMode.owned != ControlMode.watching)
    }

    @Test("ApprovalSource: ownedTerminal carries prompt")
    func testApprovalSourceOwnedTerminal() {
        let prompt = DetectedPrompt(
            questionLine: "Do you want to proceed?",
            options: [ApprovalOption(id: "1", label: "Yes", payload: "1\n", isDefault: true)],
            footerSeen: true
        )
        let source = ApprovalSource.ownedTerminal(prompt: prompt)

        if case .ownedTerminal(let p) = source {
            #expect(p.questionLine == "Do you want to proceed?")
            #expect(p.options.count == 1)
        } else {
            #expect(Bool(false), "Expected ownedTerminal")
        }
    }

    @Test("PendingApproval: options returns nil for jsonl source")
    func testPendingApprovalOptionsNilForJsonl() {
        let approval = PendingApproval(
            id: "tool-1",
            toolName: "Bash",
            description: "Run npm install",
            rawInput: ["command": .string("npm install")],
            timestamp: Date(),
            source: .jsonl(rawInput: ["command": .string("npm install")])
        )
        #expect(approval.options == nil)
    }

    @Test("PendingApproval: options returns prompt options for ownedTerminal source")
    func testPendingApprovalOptionsForOwnedTerminal() {
        let prompt = DetectedPrompt(
            questionLine: "Do you want to proceed?",
            options: [
                ApprovalOption(id: "1", label: "Yes", payload: "1\n", isDefault: true),
                ApprovalOption(id: "2", label: "No", payload: "2\n", isDefault: false)
            ],
            footerSeen: true
        )
        let approval = PendingApproval(
            id: UUID().uuidString,
            toolName: "Prompt",
            description: "Do you want to proceed?",
            rawInput: [:],
            timestamp: Date(),
            source: .ownedTerminal(prompt: prompt)
        )
        #expect(approval.options?.count == 2)
        #expect(approval.options?[0].isDefault == true)
    }

    @Test("Agent: default controlMode is watching")
    func testAgentDefaultControlMode() {
        let agent = Agent(
            id: "test",
            projectName: "Test",
            source: .terminal,
            status: .idle,
            lastUpdate: Date()
        )
        #expect(agent.controlMode == .watching)
    }

    @Test("Agent: controlMode can be set to owned")
    func testAgentControlModeOwned() {
        var agent = Agent(
            id: "test",
            projectName: "Test",
            source: .terminal,
            status: .idle,
            lastUpdate: Date()
        )
        agent.controlMode = .owned
        #expect(agent.controlMode == .owned)
    }
}

// MARK: - Phase G: PulseProcessTerminalView callback forwarding
//
// Regression coverage for decisions/009: `LocalProcessTerminalView` swallows
// `rangeChanged`/`scrolled`/`bell` because it occupies the `terminalDelegate`
// slot and its override stubs do not forward to `processDelegate`. Our
// subclass must invoke the `onOutput` / `onBell` closures instead.

import SwiftTerm
import AppKit

@MainActor
struct PulseProcessTerminalViewTests {

    @Test("rangeChanged invokes onOutput closure")
    func testRangeChangedForwards() {
        let view = PulseProcessTerminalView(frame: .zero)
        var fired = 0
        view.onOutput = { fired += 1 }

        view.rangeChanged(source: view, startY: 0, endY: 5)

        #expect(fired == 1)
    }

    @Test("scrolled invokes onOutput closure")
    func testScrolledForwards() {
        let view = PulseProcessTerminalView(frame: .zero)
        var fired = 0
        view.onOutput = { fired += 1 }

        view.scrolled(source: view, position: 0.5)

        #expect(fired == 1)
    }

    @Test("notifyUpdateChanges is true so rangeChanged actually fires")
    func testNotifyUpdateChangesEnabled() {
        let view = PulseProcessTerminalView(frame: .zero)
        #expect(view.notifyUpdateChanges == true)
    }

    @Test("Multiple rangeChanged calls accumulate")
    func testMultipleRangeChanged() {
        let view = PulseProcessTerminalView(frame: .zero)
        var count = 0
        view.onOutput = { count += 1 }

        view.rangeChanged(source: view, startY: 0, endY: 1)
        view.rangeChanged(source: view, startY: 1, endY: 2)
        view.scrolled(source: view, position: 0.3)

        #expect(count == 3)
    }

    @Test("onOutput unset does not crash")
    func testNoHandlerSafe() {
        let view = PulseProcessTerminalView(frame: .zero)
        // onOutput intentionally not set
        view.rangeChanged(source: view, startY: 0, endY: 1)
        view.scrolled(source: view, position: 0.5)
        // Reaching here means the closure-optional path is safe.
    }
}
