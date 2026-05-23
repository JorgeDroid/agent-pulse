import SwiftUI
import Foundation

struct ApprovalDetailView: View {
    let agent: Agent
    let onApprove: () -> Void
    let onSelectOption: ((ApprovalOption) -> Void)?
    let onDismiss: () -> Void

    @State private var isCommandExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                        
                        Text(agent.projectName)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(1)
                    }
                    
                    Text("Approval Required")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.red)
                }
                
                Spacer()
                
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.secondary.opacity(0.5))
                }
                .buttonStyle(.plain)
            }
            
            Divider().opacity(0.3)
            
            // Tool details
            if let approval = agent.primaryApproval {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: iconFor(approval.toolName))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.orange)
                        
                        Text(approval.toolName)
                            .font(.system(size: 14, weight: .bold))
                    }
                    
                    Text(approval.description)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(3)
                    
                    // Show command or file path details
                    if let command = approval.commandPreview {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Command Preview")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.secondary.opacity(0.7))
                                    .textCase(.uppercase)

                                Spacer()

                                Button(action: { isCommandExpanded.toggle() }) {
                                    HStack(spacing: 4) {
                                        Image(systemName: isCommandExpanded ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 10, weight: .semibold))
                                        Text(isCommandExpanded ? "Hide" : "Show More")
                                            .font(.system(size: 9))
                                    }
                                    .foregroundColor(.blue)
                                }
                                .buttonStyle(.plain)

                                Button(action: copyCommand) {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10))
                                        .foregroundColor(.blue)
                                }
                                .buttonStyle(.plain)
                                .help("Copy command")
                            }

                            ScrollView(.vertical) {
                                Text(highlighted(command))
                                    .font(.system(size: 10, design: .monospaced))
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: isCommandExpanded ? Constants.UI.commandPreviewHeightExpanded : Constants.UI.commandPreviewHeightCollapsed)
                            .background(Color.black.opacity(0.3))
                            .cornerRadius(8)
                        }
                    }
                    
                    if let filePath = approval.filePath {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.green)
                            
                            Text(filePath)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.green)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.1))
                        .cornerRadius(6)
                    }
                }
            } else {
                Text("A tool is waiting for permission but details are unavailable.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            
            Spacer(minLength: 4)
            
            Divider().opacity(0.3)
            
            // Action buttons
            if let options = agent.primaryApproval?.options, !options.isEmpty {
                VStack(spacing: 8) {
                    ForEach(options) { option in
                        if option.isDefault {
                            Button {
                                PulseLogger.info("Approval option tapped: \(option.id) (\(option.label))", category: .ui)
                                onSelectOption?(option)
                            } label: {
                                HStack {
                                    Image(systemName: "return")
                                        .font(.system(size: 10))
                                    Text("\(option.id). \(option.label)")
                                        .font(.system(size: 12, weight: .bold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        } else {
                            Button {
                                PulseLogger.info("Approval option tapped: \(option.id) (\(option.label))", category: .ui)
                                onSelectOption?(option)
                            } label: {
                                Text("\(option.id). \(option.label)")
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    Button(action: onDismiss) {
                        Text("Dismiss")
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                }

                Text("Sends your choice directly to the terminal.")
                    .font(.system(size: 8))
                    .foregroundColor(.secondary.opacity(0.6))
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                HStack(spacing: 12) {
                    Button(action: onApprove) {
                        Label("Approve", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)

                    Button(action: onDismiss) {
                        Text("Dismiss")
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                }

                Text("Approve writes a flag file that Claude Code Hooks can read.")
                    .font(.system(size: 8))
                    .foregroundColor(.secondary.opacity(0.6))
                    .italic()
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
    }
    
    func highlighted(_ text: String) -> AttributedString {
        var attr = AttributedString(text)
        
        let bashCommands = ["npm", "node", "git", "python", "rm", "ls", "grep", "cat", "mkdir", "sh", "bash"]
        
        // Simple word-based highlighting
        let words = text.components(separatedBy: .whitespacesAndNewlines)
        for word in words {
            if word.isEmpty { continue }
            
            if let range = attr.range(of: word) {
                if word.hasPrefix("/") || word.contains(".") || word.contains("/") {
                    attr[range].foregroundColor = .green
                } else if bashCommands.contains(word.lowercased()) {
                    attr[range].foregroundColor = .orange
                    attr[range].inlinePresentationIntent = .stronglyEmphasized
                }
            }
        }
        
        return attr
    }
    
    func iconFor(_ toolName: String) -> String {
        switch toolName {
        case "Bash": return "terminal"
        case "Edit": return "pencil"
        case "Write": return "doc.badge.plus"
        case "Read": return "doc.text"
        case "Glob", "Grep": return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        default: return "wrench"
        }
    }

    private func copyCommand() {
        if let command = agent.primaryApproval?.commandPreview {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            PulseLogger.info("Command copied to clipboard", category: .ui)
        }
    }
}
