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
