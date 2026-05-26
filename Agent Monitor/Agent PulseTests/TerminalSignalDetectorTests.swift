import Testing
@testable import Agent_Pulse
import Foundation

struct TerminalSignalDetectorTests {

    @Test("ShellPromptDetector: matches standard shell prompts")
    func testShellPromptDetector() {
        let detector = ShellPromptDetector()

        // Positive fixtures
        let pos1 = ["", "user@macbook %"]
        let pos2 = ["leo@mbp $"]
        let pos3 = ["root@server #"]
        let pos4 = ["some output", "agy>"] // Wait, agy> is matched by Antigravity but let's test general shell prompts
        
        #expect(detector.detectWaiting(rows: pos1)?.kind == .shell)
        #expect(detector.detectWaiting(rows: pos2)?.kind == .shell)
        #expect(detector.detectWaiting(rows: pos3)?.kind == .shell)

        // Negative fixtures
        let neg1 = ["compiling code...", "output completed"]
        let neg2 = ["percentage is 100%"]
        let neg3 = ["price is $50"]
        let neg4 = ["this is a very long line that happens to end with a percent sign because of bad wrapping in the logs %"]

        #expect(detector.detectWaiting(rows: neg1) == nil)
        #expect(detector.detectWaiting(rows: neg2) == nil)
        #expect(detector.detectWaiting(rows: neg3) == nil)
        #expect(detector.detectWaiting(rows: neg4) == nil)
    }

    @Test("ClaudeAskUserQuestionDetector: matches Claude permission prompts")
    func testClaudeAskUserQuestionDetector() {
        let detector = ClaudeAskUserQuestionDetector()

        // Positive fixture
        let pos = [
            "Do you want to proceed?",
            "",
            "  1. Yes",
            "  2. No",
            "",
            "  Esc to cancel · Tab to amend"
        ]
        
        let hint = detector.detectWaiting(rows: pos)
        #expect(hint != nil)
        #expect(hint?.kind == .toolApproval)
        #expect(hint?.detectedBy == "ClaudeAskUserQuestionDetector")
        #expect(hint?.rawSnippet == "Do you want to proceed?")
        #expect(hint?.approvalOptions == ["Yes", "No"])

        // Negative fixtures
        let neg1 = ["Normal log output"]
        let neg2 = [
            "Do you want to proceed?",
            "Esc to cancel"
        ] // Missing numbered options
        let neg3 = [
            "  1. Yes",
            "  2. No",
            "Esc to cancel"
        ] // Missing question mark

        #expect(detector.detectWaiting(rows: neg1) == nil)
        #expect(detector.detectWaiting(rows: neg2) == nil)
        #expect(detector.detectWaiting(rows: neg3) == nil)
    }

    @Test("AntigravityPromptDetector: matches agy prompts")
    func testAntigravityPromptDetector() {
        let detector = AntigravityPromptDetector()

        // Positive approval prompts
        let posApp1 = ["Continue? [y/N]"]
        let posApp2 = ["Allow file access [Y/n]?"]
        let posShell = ["agy>"]

        let hint1 = detector.detectWaiting(rows: posApp1)
        #expect(hint1?.kind == .toolApproval)
        #expect(hint1?.approvalOptions == ["Yes (y)", "No (n)"])

        let hint2 = detector.detectWaiting(rows: posApp2)
        #expect(hint2?.kind == .toolApproval)

        let hint3 = detector.detectWaiting(rows: posShell)
        #expect(hint3?.kind == .shell)

        // Negative fixtures
        let neg = ["Normal text", "Continue scanning the project", "agy is starting up"]
        #expect(detector.detectWaiting(rows: neg) == nil)
    }

    @Test("OpenCodePromptDetector: matches opencode prompts")
    func testOpenCodePromptDetector() {
        let detector = OpenCodePromptDetector()

        // Positive approval prompts
        let posApp1 = ["OpenCode: Do you want to proceed? [y/n]"]
        let posApp2 = ["OPG: Approve this command?"]
        let posShell = ["opencode>"]

        let hint1 = detector.detectWaiting(rows: posApp1)
        #expect(hint1?.kind == .toolApproval)
        #expect(hint1?.approvalOptions == ["Approve (y)", "Reject (n)"])

        let hint2 = detector.detectWaiting(rows: posApp2)
        #expect(hint2?.kind == .toolApproval)

        let hint3 = detector.detectWaiting(rows: posShell)
        #expect(hint3?.kind == .shell)

        // Negative fixtures
        let neg = ["Normal output", "open code is a good idea", "opencode is starting"]
        #expect(detector.detectWaiting(rows: neg) == nil)
    }

    @Test("ClaudeTurnFooterDetector: matches turn footer")
    func testClaudeTurnFooterDetector() {
        let detector = ClaudeTurnFooterDetector()

        // Positive
        let pos = ["normal logs", "✻ 1500 tokens, 1.2s"]
        let hint = detector.detectDone(rows: pos)
        #expect(hint?.kind == .completionPhrase)
        #expect(hint?.detectedBy == "ClaudeTurnFooterDetector")
        #expect(hint?.rawSnippet == "✻ 1500 tokens, 1.2s")

        // Negative
        let neg = ["normal logs with star *", "tokens: 1500"]
        #expect(detector.detectDone(rows: neg) == nil)
    }

    @Test("CompletionPhraseDetector: matches completion keywords")
    func testCompletionPhraseDetector() {
        let detector = CompletionPhraseDetector()

        // Positive
        #expect(detector.detectDone(rows: ["Session ended"])?.kind == .completionPhrase)
        #expect(detector.detectDone(rows: ["Goodbye!"])?.kind == .completionPhrase)
        #expect(detector.detectDone(rows: ["done."])?.kind == .completionPhrase)
        #expect(detector.detectDone(rows: ["process exited with code 0"])?.kind == .completionPhrase)

        // Negative
        #expect(detector.detectDone(rows: ["starting a session"]) == nil)
        #expect(detector.detectDone(rows: ["good day"]) == nil)
        #expect(detector.detectDone(rows: ["not done yet"]) == nil)
    }
}
