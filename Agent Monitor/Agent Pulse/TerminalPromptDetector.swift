import Foundation

struct ApprovalOption: Identifiable, Equatable {
    let id: String
    let label: String
    let payload: String
    let isDefault: Bool
}

struct DetectedPrompt: Equatable {
    let questionLine: String
    let options: [ApprovalOption]
    let footerSeen: Bool
}

enum TerminalPromptDetector {
    // Accepts any single non-whitespace character as the default-option marker —
    // Claude Code uses `❯` but some terminal renderings or older builds show
    // `>` instead. Group 1 captures the marker glyph when present (isDefault),
    // group 2 the option index, group 3 the label.
    private static let optionPattern = try! NSRegularExpression(
        pattern: #"^\s*(?:(\S)\s+)?(\d+)\.\s+(.+?)\s*$"#,
        options: []
    )
    // Vertical box-drawing characters used by TUI dialog borders (Claude Code
    // draws permission prompts inside a bordered box). Must NOT include ❯ or >
    // which serve as default-option markers.
    private static let framingSet = CharacterSet(charactersIn: "│┃┆┇┊┋╎╏║")

    /// Strip terminal box-drawing border characters from the edges of a line.
    /// Does not affect option markers (❯, >), only vertical-border glyphs.
    private static func stripFraming(_ line: String) -> String {
        var result = line
        while let first = result.unicodeScalars.first, framingSet.contains(first) {
            result.removeFirst()
        }
        while let last = result.unicodeScalars.last, framingSet.contains(last) {
            result.removeLast()
        }
        return result
    }

    /// Detect any interactive numbered-option prompt at the bottom of the buffer.
    ///
    /// Works for both:
    ///   - Claude Code permission prompts ("Do you want to proceed?" / `Esc to cancel · Tab to amend · ctrl+e to explain`)
    ///   - `AskUserQuestion` prompts (custom question / `Enter to select · ↑/↓ to navigate · Esc to cancel`)
    ///
    /// Strategy:
    ///   1. Find the LAST line containing `Esc to cancel` — this is the prompt's footer.
    ///   2. Scan upward from the footer to find the topmost numbered option line.
    ///      Skip blank lines and indented description / continuation lines.
    ///   3. Scan downward from the topmost option to the footer to parse all options,
    ///      absorbing wrapped / indented description lines into the most recent option.
    ///   4. The first non-blank line above the topmost option becomes the question line.
    ///   5. Validate: must have ≥2 options AND the question line should end with `?`
    ///      (defense against scrollback that quotes the footer text).
    static func detect(_ buffer: String) -> DetectedPrompt? {
        let rawLines = buffer.components(separatedBy: "\n")
        let lines = rawLines.map { stripFraming($0.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))) }

        // 1. Find the LATEST footer line. "Esc to cancel" appears in both
        //    Claude Code permission prompts and AskUserQuestion footers.
        var footerIdx: Int? = nil
        for i in stride(from: lines.count - 1, through: 0, by: -1) {
            if lines[i].contains("Esc to cancel") {
                footerIdx = i
                break
            }
        }
        guard let footerIdx = footerIdx else {
            PulseLogger.info("detect: no 'Esc to cancel' footer in buffer (\(buffer.count) chars)", category: .terminal)
            return nil
        }

        // 2. Scan upward to find the topmost option line of the block.
        //    A "topmost" option is followed (going down) only by other options,
        //    blank lines, or indented continuations — no question text or junk.
        var topmostOptionIdx: Int? = nil
        var topmostOptionIndent: Int = .max
        var i = footerIdx - 1
        while i >= 0 {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i -= 1
                continue
            }

            if parseOptionLine(line) != nil {
                topmostOptionIdx = i
                topmostOptionIndent = leadingWhitespace(line)
                i -= 1
                continue
            }

            // Non-blank, non-option line. Is it an indented continuation of an
            // option lower down (description line), or the question above?
            let thisIndent = leadingWhitespace(line)
            if let _ = topmostOptionIdx, thisIndent > topmostOptionIndent {
                // Indented more than the topmost option — treat as continuation,
                // keep scanning upward.
                i -= 1
                continue
            }
            // Less or equal indent → this is the question line (or pre-prompt text).
            break
        }

        guard let topmostOptionIdx = topmostOptionIdx else {
            PulseLogger.info("detect: footer found at line \(footerIdx) but no numbered options above it", category: .terminal)
            return nil
        }

        // 3. Forward-parse options + continuations between the topmost option
        //    and the footer.
        var options: [ApprovalOption] = []
        for idx in topmostOptionIdx..<footerIdx {
            let line = lines[idx]
            if let option = parseOptionLine(line) {
                options.append(option)
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if let last = options.last {
                if last.label.count + trimmed.count + 1 < 500 {
                    options[options.count - 1] = ApprovalOption(
                        id: last.id,
                        label: last.label + " " + trimmed,
                        payload: last.payload,
                        isDefault: last.isDefault
                    )
                }
            }
        }

        // 4. Question line = first non-blank line above the topmost option,
        //    searched within a small window (5 lines) to avoid grabbing unrelated text.
        var questionLine = ""
        if topmostOptionIdx > 0 {
            let lowerBound = max(0, topmostOptionIdx - 5)
            for j in stride(from: topmostOptionIdx - 1, through: lowerBound, by: -1) {
                let trimmed = lines[j].trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty { continue }
                questionLine = trimmed
                break
            }
        }

        // 5. Validate. Require enough options AND a plausible question line
        //    (ends with `?`). Code/log lines that happen to contain "Esc to
        //    cancel" + numbered comments would fail this check.
        guard options.count >= 2 else {
            PulseLogger.info("detect: only \(options.count) options found above footer; rejecting", category: .terminal)
            return nil
        }
        guard questionLine.hasSuffix("?") else {
            PulseLogger.info("detect: question line '\(questionLine)' does not end with '?' — rejecting as false positive", category: .terminal)
            return nil
        }

        PulseLogger.info("detect: matched '\(questionLine)' with \(options.count) options", category: .terminal)
        return DetectedPrompt(
            questionLine: questionLine,
            options: options,
            footerSeen: true
        )
    }

    private static func leadingWhitespace(_ line: String) -> Int {
        var count = 0
        for char in line {
            if char == " " || char == "\t" {
                count += 1
            } else {
                break
            }
        }
        return count
    }

    private static func parseOptionLine(_ line: String) -> ApprovalOption? {
        let nsLine = line as NSString
        let range = NSRange(location: 0, length: nsLine.length)

        guard let match = optionPattern.firstMatch(in: line, options: [], range: range) else {
            return nil
        }

        // match range 1 is the optional marker glyph (❯, >, etc.), range 2 is the digit, range 3 is the label
        let hasDefault = match.range(at: 1).location != NSNotFound
        let indexStr = nsLine.substring(with: match.range(at: 2))
        let label = nsLine.substring(with: match.range(at: 3)).trimmingCharacters(in: .whitespaces)

        return ApprovalOption(
            id: indexStr,
            label: label,
            payload: "\(indexStr)\n",
            isDefault: hasDefault
        )
    }
}
