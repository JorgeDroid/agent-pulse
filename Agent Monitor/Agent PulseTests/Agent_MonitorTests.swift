//
//  Agent_MonitorTests.swift
//  Agent MonitorTests
//
//  Created by Leo on 28/3/26.
//  Updated: 2026-05-22 with Phase 3.2 unit tests
//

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
        #expect(AgentStatus.active.rawValue == "active")
        #expect(AgentStatus.idle.rawValue == "idle")
        #expect(AgentStatus.needsApproval.rawValue == "needsApproval")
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
