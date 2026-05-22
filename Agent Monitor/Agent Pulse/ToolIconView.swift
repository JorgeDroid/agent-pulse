import SwiftUI

struct ToolIconView: View {
    let toolName: String

    var iconName: String {
        toolIcon(toolName)
    }

    var iconColor: Color {
        toolColor(toolName)
    }

    var body: some View {
        Image(systemName: iconName)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: 20, height: 20)
            .background(iconColor)
            .cornerRadius(4)
    }

    // MARK: - Tool Icon Mapping

    private func toolIcon(_ toolName: String) -> String {
        switch toolName {
        case "Bash":
            return "terminal.fill"
        case "Edit", "Write":
            return "doc.text.fill"
        case "Read":
            return "book.fill"
        case "Glob", "Grep":
            return "magnifyingglass"
        case "WebFetch", "WebSearch":
            return "globe"
        case "Task":
            return "checkmark.circle.fill"
        case "Agent":
            return "cube.fill"
        case "AskUserQuestion":
            return "person.fill"
        case "NotebookEdit":
            return "square.and.pencil"
        case "Explore":
            return "compass.drawing"
        default:
            return "wrench.and.screwdriver.fill"
        }
    }

    private func toolColor(_ toolName: String) -> Color {
        switch toolName {
        case "Bash":
            return Color(red: 0.2, green: 0.5, blue: 0.9) // Blue
        case "Edit", "Write":
            return Color(red: 0.8, green: 0.5, blue: 0.2) // Orange
        case "Read":
            return Color(red: 0.3, green: 0.7, blue: 0.3) // Green
        case "Glob", "Grep":
            return Color(red: 0.6, green: 0.3, blue: 0.8) // Purple
        case "WebFetch", "WebSearch":
            return Color(red: 0.9, green: 0.4, blue: 0.4) // Red
        case "Task":
            return Color(red: 0.3, green: 0.8, blue: 0.5) // Teal
        case "Agent":
            return Color(red: 0.7, green: 0.3, blue: 0.7) // Magenta
        case "AskUserQuestion":
            return Color(red: 0.9, green: 0.7, blue: 0.2) // Yellow
        case "NotebookEdit":
            return Color(red: 0.4, green: 0.6, blue: 0.9) // Light Blue
        case "Explore":
            return Color(red: 0.8, green: 0.6, blue: 0.4) // Brown
        default:
            return Color.gray
        }
    }
}

#Preview {
    VStack(spacing: 10) {
        HStack(spacing: 10) {
            ToolIconView(toolName: "Bash")
            ToolIconView(toolName: "Edit")
            ToolIconView(toolName: "Read")
            ToolIconView(toolName: "Glob")
            ToolIconView(toolName: "WebSearch")
        }
        HStack(spacing: 10) {
            ToolIconView(toolName: "Task")
            ToolIconView(toolName: "Agent")
            ToolIconView(toolName: "AskUserQuestion")
            ToolIconView(toolName: "NotebookEdit")
        }
    }
    .padding()
}
