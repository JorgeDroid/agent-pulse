import Foundation

enum AgentSource: String, Codable {
    case terminal = "Terminal"
    case web = "Web"
    case ide = "IDE"
    case unknown = "Unknown"

    static func detect(folderPath: String) -> AgentSource {
        let path = folderPath.lowercased()

        // Terminal: CLI session directories with .claude/code-sessions or ISO8601 timestamps
        if path.contains(".claude/code-sessions") ||
           path.contains(".claude/projects") ||
           path.contains("claude-code") ||
           isISO8601Path(folderPath) {
            return .terminal
        }

        // IDE: VS Code, JetBrains, Xcode, and other common IDE patterns
        if path.contains(".vscode") ||
           path.contains(".idea") ||
           path.contains(".xcode") ||
           path.contains("intellij") ||
           path.contains("pycharm") ||
           path.contains("webstorm") ||
           path.contains("goland") ||
           path.contains("rubymine") {
            return .ide
        }

        // Web: Browser cache, cloud storage, web app patterns
        if path.contains("browser_cache") ||
           path.contains("chrome") ||
           path.contains("firefox") ||
           path.contains("safari") ||
           path.contains("dropbox") ||
           path.contains("googledrive") ||
           path.contains("onedrive") ||
           path.contains("icloud") ||
           path.contains(".cache/google") ||
           path.contains("www-data") {
            return .web
        }

        // Unknown by default
        return .unknown
    }

    // Check if path contains ISO8601 timestamp pattern (YYYY-MM-DDTHH:MM:SS or similar)
    private static func isISO8601Path(_ path: String) -> Bool {
        let isoPattern = #"(\d{4})-(\d{2})-(\d{2})[T_](\d{2}):(\d{2}):(\d{2})"#
        guard let regex = try? NSRegularExpression(pattern: isoPattern) else { return false }
        let range = NSRange(path.startIndex..<path.endIndex, in: path)
        return regex.firstMatch(in: path, range: range) != nil
    }

    var displayName: String {
        switch self {
        case .terminal:
            return "Terminal"
        case .web:
            return "Web"
        case .ide:
            return "IDE"
        case .unknown:
            return "Unknown"
        }
    }

    var icon: String {
        switch self {
        case .terminal:
            return "💻"
        case .web:
            return "🌐"
        case .ide:
            return "🛠️"
        case .unknown:
            return "❓"
        }
    }
}
