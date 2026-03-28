import SwiftUI

struct ApprovalDetailView: View {
    let agent: Agent
    let onApprove: () -> Void
    let onDismiss: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Circle()
                    .fill(Color.red)
                    .frame(width: 10, height: 10)
                
                Text(agent.projectName)
                    .font(.system(size: 14, weight: .bold))
                
                Spacer()
                
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            Text("Approval Required")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.red)
            
            Divider()
            
            // Tool details
            if let approval = agent.primaryApproval {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: iconFor(approval.toolName))
                            .foregroundColor(.orange)
                            .frame(width: 16)
                        
                        Text(approval.toolName)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    
                    Text(approval.description)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    
                    // Show command or file path details
                    if let command = approval.commandPreview {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Command:")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.secondary)
                            
                            Text(command)
                                .font(.system(size: 10, design: .monospaced))
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.black.opacity(0.3))
                                .cornerRadius(6)
                                .lineLimit(5)
                        }
                    }
                    
                    if let filePath = approval.filePath {
                        HStack(spacing: 4) {
                            Text("File:")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(.secondary)
                            Text(filePath)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
            } else {
                Text("A tool is waiting for permission but details are unavailable.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            
            Divider()
            
            // Action buttons
            HStack(spacing: 8) {
                Button(action: onApprove) {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                        Text("Approve")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                
                Button(action: onDismiss) {
                    Text("Dismiss")
                        .font(.system(size: 12))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
            }
            
            Text("Approve writes a flag file that Claude Code Hooks can read.")
                .font(.system(size: 9))
                .foregroundColor(.secondary)
                .italic()
        }
        .padding(16)
        .frame(width: 300)
        .background(
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
        )
        .cornerRadius(12)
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
}
