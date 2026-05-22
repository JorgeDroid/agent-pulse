import Testing
@testable import Agent_Pulse
import Foundation

struct AgentSourceTests {

    @Test("Terminal: .claude/code-sessions path")
    func testTerminalSessionPath() {
        let path = "/Users/leo/.claude/code-sessions/2026-05-22T10:30:00"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .terminal)
    }

    @Test("Terminal: claude-code directory pattern")
    func testTerminalClaudeCodePattern() {
        let path = "/tmp/claude-code-abc123/session"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .terminal)
    }

    @Test("Terminal: ISO8601 timestamp in path")
    func testTerminalISO8601Timestamp() {
        let path = "/var/log/2026-05-22T14:45:30_agent_run"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .terminal)
    }

    @Test("IDE: VS Code pattern")
    func testIDEVSCodePattern() {
        let path = "/Users/leo/projects/.vscode/extensions/claude-001"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .ide)
    }

    @Test("IDE: JetBrains .idea pattern")
    func testIDEJetBrainsPattern() {
        let path = "/home/user/project/.idea/shelf/mybranch.patch"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .ide)
    }

    @Test("IDE: IntelliJ pattern")
    func testIDEIntelliJPattern() {
        let path = "/Users/dev/code/intellij/scratch.txt"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .ide)
    }

    @Test("Web: Chrome browser cache")
    func testWebChromeCachePattern() {
        let path = "/Users/leo/Library/Application Support/Google/Chrome/Cache"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .web)
    }

    @Test("Web: Dropbox storage")
    func testWebDropboxPattern() {
        let path = "/Users/leo/Dropbox/claude-sessions/backup"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .web)
    }

    @Test("Web: Google Drive cache")
    func testWebGoogleDrivePattern() {
        let path = "/home/user/.cache/google/backup"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .web)
    }

    @Test("Unknown: Generic path")
    func testUnknownGenericPath() {
        let path = "/Users/leo/Documents/project/src"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .unknown)
    }

    @Test("Unknown: Home directory")
    func testUnknownHomeDirectory() {
        let path = "/Users/leo/projects/my-app"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .unknown)
    }

    @Test("AgentSource: Display names")
    func testDisplayNames() {
        #expect(AgentSource.terminal.displayName == "Terminal")
        #expect(AgentSource.web.displayName == "Web")
        #expect(AgentSource.ide.displayName == "IDE")
        #expect(AgentSource.unknown.displayName == "Unknown")
    }

    @Test("AgentSource: Icons")
    func testIcons() {
        #expect(AgentSource.terminal.icon == "💻")
        #expect(AgentSource.web.icon == "🌐")
        #expect(AgentSource.ide.icon == "🛠️")
        #expect(AgentSource.unknown.icon == "❓")
    }

    @Test("AgentSource: Codable encoding")
    func testCodableEncoding() throws {
        let source = AgentSource.terminal
        let encoded = try JSONEncoder().encode(source)
        let decoded = try JSONDecoder().decode(AgentSource.self, from: encoded)
        #expect(decoded == source)
    }

    @Test("AgentSource: Case-insensitive path detection")
    func testCaseInsensitiveDetection() {
        let path = "/Users/leo/.CLAUDE/CODE-SESSIONS/session"
        let source = AgentSource.detect(folderPath: path)
        #expect(source == .terminal)
    }
}
