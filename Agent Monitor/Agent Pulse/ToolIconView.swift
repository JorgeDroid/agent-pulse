import SwiftUI

struct ToolIconView: View {
    let toolName: String

    var iconName: String { toolIcon(toolName) }
    var iconColor: Color { toolColor(toolName) }

    var body: some View {
        Image(systemName: iconName)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(PulseColor.text)
            .frame(width: 20, height: 20)
            .background(iconColor)
            .cornerRadius(PulseRadius.sm)
    }

    // MARK: - Tool Icon Mapping

    private func toolIcon(_ toolName: String) -> String {
        switch toolName {
        case "Bash":                          return "terminal.fill"
        case "Edit", "Write":                 return "doc.text.fill"
        case "Read":                          return "book.fill"
        case "Glob", "Grep":                  return "magnifyingglass"
        case "WebFetch", "WebSearch":         return "globe"
        case "Task":                          return "checkmark.circle.fill"
        case "Agent":                         return "cube.fill"
        case "AskUserQuestion":               return "person.fill"
        case "NotebookEdit":                  return "square.and.pencil"
        case "Explore":                       return "compass.drawing"
        default:                              return "wrench.and.screwdriver.fill"
        }
    }

    /// All tool tints share L≈0.67 and C≈0.13 so they read as a coherent
    /// palette beside the state accents (which sit at L≈0.78), not louder.
    private func toolColor(_ toolName: String) -> Color {
        switch toolName {
        case "Bash":                  return Color.oklch(0.65, 0.13, 250)  // blue
        case "Edit", "Write":         return Color.oklch(0.70, 0.14, 60)   // orange
        case "Read":                  return Color.oklch(0.70, 0.14, 155)  // green-mint
        case "Glob", "Grep":          return Color.oklch(0.62, 0.15, 295)  // purple
        case "WebFetch", "WebSearch": return Color.oklch(0.65, 0.16, 25)   // warm red
        case "Task":                  return Color.oklch(0.72, 0.13, 175)  // teal
        case "Agent":                 return Color.oklch(0.62, 0.16, 320)  // magenta
        case "AskUserQuestion":       return Color.oklch(0.78, 0.14, 85)   // yellow-amber
        case "NotebookEdit":          return Color.oklch(0.70, 0.13, 230)  // light blue
        case "Explore":               return Color.oklch(0.65, 0.07, 65)   // brown
        default:                      return PulseColor.text3
        }
    }
}

#Preview {
    VStack(spacing: PulseSpacing.s3) {
        HStack(spacing: PulseSpacing.s3) {
            ToolIconView(toolName: "Bash")
            ToolIconView(toolName: "Edit")
            ToolIconView(toolName: "Read")
            ToolIconView(toolName: "Glob")
            ToolIconView(toolName: "WebSearch")
        }
        HStack(spacing: PulseSpacing.s3) {
            ToolIconView(toolName: "Task")
            ToolIconView(toolName: "Agent")
            ToolIconView(toolName: "AskUserQuestion")
            ToolIconView(toolName: "NotebookEdit")
            ToolIconView(toolName: "Explore")
        }
    }
    .padding(PulseSpacing.s6)
    .background(Color.oklch(0.14, 0.02, 260))
}
