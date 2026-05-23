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
    private static let questionMarker = "Do you want to proceed?"
    private static let optionPattern = try! NSRegularExpression(
        pattern: #"^\s*(❯\s*)?(\d+)\.\s+(.+?)\s*$"#,
        options: []
    )

    static func detect(_ buffer: String) -> DetectedPrompt? {
        guard let lastQuestionRange = buffer.ranges(of: questionMarker).last else {
            PulseLogger.info("detect: no question marker in buffer (\(buffer.count) chars) — first 100: '\(String(buffer.prefix(100)))'", category: .terminal)
            return nil
        }

        let afterQuestion = String(buffer[lastQuestionRange.upperBound...])
        let lines = afterQuestion.components(separatedBy: "\n")

        PulseLogger.info("detect: found question, \(lines.count) lines after", category: .terminal)

        var options: [ApprovalOption] = []
        var footerSeen = false

        for line in lines {
            let stripped = line.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))

            if stripped.contains("Esc to cancel") {
                footerSeen = true
                break
            }

            if let option = parseOptionLine(stripped) {
                options.append(option)
                continue
            }

            // Claude Code renders a blank line between the option list and the
            // footer. Don't terminate on blanks — only break when we see a
            // non-blank, non-option, non-footer line after options have started.
            let isBlank = stripped.trimmingCharacters(in: .whitespaces).isEmpty
            if !options.isEmpty && !isBlank {
                break
            }
        }

        PulseLogger.info("detect: \(options.count) options, footerSeen=\(footerSeen)", category: .terminal)

        guard options.count >= 2 else { return nil }

        return DetectedPrompt(
            questionLine: questionMarker,
            options: options,
            footerSeen: footerSeen
        )
    }

    private static func parseOptionLine(_ line: String) -> ApprovalOption? {
        let nsLine = line as NSString
        let range = NSRange(location: 0, length: nsLine.length)

        guard let match = optionPattern.firstMatch(in: line, options: [], range: range) else {
            return nil
        }

        // match range 1 is the ❯ group (optional), range 2 is the digit, range 3 is the label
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

private extension String {
    func ranges(of substring: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var start = startIndex
        while let range = self[start...].range(of: substring) {
            ranges.append(range)
            start = range.upperBound
        }
        return ranges
    }
}
