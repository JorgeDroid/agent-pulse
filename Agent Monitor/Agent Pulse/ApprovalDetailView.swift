import SwiftUI
import Foundation

struct ApprovalDetailView: View {
    let agent: Agent
    let onApprove: () -> Void
    let onSelectOption: ((ApprovalOption) -> Void)?
    let onDismiss: () -> Void

    @State private var isCommandExpanded = false
    @FocusState private var focusedOptionId: String?

    private var options: [ApprovalOption] { agent.primaryApproval?.options ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s4) {
            header
            Divider().background(PulseColor.divider)
            toolBody
            Spacer(minLength: PulseSpacing.s1)
            Divider().background(PulseColor.divider)
            actions
        }
        .padding(PulseSpacing.s4)
        .frame(maxWidth: .infinity)
        .glassPanel(.nested)
        .focusable(true)
        .onAppear {
            focusedOptionId = options.first(where: { $0.isDefault })?.id ?? options.first?.id
        }
        .onKeyPress(.upArrow) { cycleFocus(by: -1) }
        .onKeyPress(.downArrow) { cycleFocus(by: 1) }
        .onKeyPress(.return) { invokeFocused() }
        .onKeyPress(.escape) { onDismiss(); return .handled }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: PulseSpacing.s1) {
                HStack(spacing: PulseSpacing.s2) {
                    Circle()
                        .fill(PulseColor.approval)
                        .frame(width: 8, height: 8)
                        .breathing()
                    Text(agent.projectName)
                        .font(PulseFont.h1)
                        .foregroundStyle(PulseColor.text)
                        .lineLimit(1)
                }
                Text("Approval Required")
                    .font(PulseFont.small)
                    .foregroundStyle(PulseColor.approval)
            }
            Spacer()
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(PulseColor.text4)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var toolBody: some View {
        if let approval = agent.primaryApproval {
            VStack(alignment: .leading, spacing: PulseSpacing.s3) {
                HStack(spacing: PulseSpacing.s2) {
                    Image(systemName: iconFor(approval.toolName))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PulseColor.approval)
                    Text(approval.toolName)
                        .font(PulseFont.h2)
                        .foregroundStyle(PulseColor.text)
                }

                Text(approval.description)
                    .font(PulseFont.body)
                    .foregroundStyle(PulseColor.text2)
                    .lineLimit(3)

                if let command = approval.commandPreview {
                    commandPreviewBlock(command)
                }

                if let filePath = approval.filePath {
                    filePathPill(filePath)
                }
            }
        } else {
            Text("A tool is waiting for permission but details are unavailable.")
                .font(PulseFont.body)
                .foregroundStyle(PulseColor.text3)
        }
    }

    private func commandPreviewBlock(_ command: String) -> some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s2) {
            HStack {
                Text("Command Preview")
                    .font(PulseFont.meta)
                    .foregroundStyle(PulseColor.text3)
                    .textCase(.uppercase)

                Spacer()

                Button(action: { isCommandExpanded.toggle() }) {
                    HStack(spacing: PulseSpacing.s1) {
                        Image(systemName: isCommandExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                        Text(isCommandExpanded ? "Hide" : "Show More")
                            .font(PulseFont.small)
                    }
                    .foregroundStyle(PulseColor.text2)
                }
                .buttonStyle(.plain)

                Button(action: copyCommand) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10))
                        .foregroundStyle(PulseColor.text2)
                }
                .buttonStyle(.plain)
                .help("Copy command")
            }

            ScrollView(.vertical) {
                Text(highlighted(command))
                    .font(PulseFont.code)
                    .padding(PulseSpacing.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: isCommandExpanded
                   ? Constants.UI.commandPreviewHeightExpanded
                   : Constants.UI.commandPreviewHeightCollapsed)
            .background(PulseColor.glass2)
            .cornerRadius(PulseRadius.sm)
        }
    }

    private func filePathPill(_ path: String) -> some View {
        HStack(spacing: PulseSpacing.s2) {
            Image(systemName: "doc.text.fill")
                .font(.system(size: 10))
                .foregroundStyle(PulseColor.streaming)
            Text(path)
                .font(PulseFont.code)
                .foregroundStyle(PulseColor.streaming)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, PulseSpacing.s2)
        .padding(.vertical, PulseSpacing.s1)
        .background(PulseColor.streaming.opacity(0.1))
        .cornerRadius(PulseRadius.sm)
    }

    @ViewBuilder
    private var actions: some View {
        if !options.isEmpty {
            VStack(spacing: PulseSpacing.s2) {
                ForEach(options) { option in
                    optionButton(option)
                }
                Button("Dismiss", action: onDismiss)
                    .buttonStyle(.pulse(.ghost))
                    .frame(maxWidth: .infinity)
            }

            Text("Sends your choice directly to the terminal. ↑/↓ to focus, Enter to send, Esc to dismiss.")
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text4)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: PulseSpacing.s3) {
                Button(action: onApprove) {
                    Label("Approve", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pulse(.primary))

                Button("Dismiss", action: onDismiss)
                    .buttonStyle(.pulse(.secondary))
                    .frame(maxWidth: .infinity)
            }

            Text("Approve writes a flag file that Claude Code Hooks can read.")
                .font(PulseFont.small)
                .foregroundStyle(PulseColor.text4)
                .italic()
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func optionButton(_ option: ApprovalOption) -> some View {
        Button {
            PulseLogger.info("Approval option tapped: \(option.id) (\(option.label))", category: .ui)
            onSelectOption?(option)
        } label: {
            HStack(alignment: .top, spacing: PulseSpacing.s2) {
                Text("\(option.id).")
                    .font(PulseFont.body)
                    .fontWeight(option.isDefault ? .semibold : .regular)
                Text(option.label)
                    .font(PulseFont.body)
                    .fontWeight(option.isDefault ? .semibold : .regular)
                    .multilineTextAlignment(.leading)
                    .lineLimit(4)
                if option.isDefault {
                    Spacer(minLength: PulseSpacing.s2)
                    Image(systemName: "return")
                        .font(.system(size: 10))
                        .foregroundStyle(PulseColor.text2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.pulse(option.isDefault ? .primary : .secondary))
        .focused($focusedOptionId, equals: option.id)
        .accessibilityLabel("Option \(option.id): \(option.label)\(option.isDefault ? ". Default selection." : "")")
        .accessibilityHint("Press Enter to send this choice to the terminal")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Keyboard handlers

    private func cycleFocus(by delta: Int) -> KeyPress.Result {
        guard !options.isEmpty else { return .ignored }
        let ids = options.map(\.id)
        let cur = focusedOptionId.flatMap { ids.firstIndex(of: $0) } ?? 0
        focusedOptionId = ids[(cur + delta + ids.count) % ids.count]
        return .handled
    }

    private func invokeFocused() -> KeyPress.Result {
        if let id = focusedOptionId, let option = options.first(where: { $0.id == id }) {
            onSelectOption?(option)
            return .handled
        }
        if options.isEmpty {
            onApprove()
            return .handled
        }
        return .ignored
    }

    // MARK: - Helpers

    func highlighted(_ text: String) -> AttributedString {
        var attr = AttributedString(text)
        let bashCommands = ["npm", "node", "git", "python", "rm", "ls", "grep", "cat", "mkdir", "sh", "bash"]
        attr.foregroundColor = PulseColor.text

        let bashAccent = Color.oklch(0.70, 0.14, 60)  // matches tool palette orange
        let pathAccent = PulseColor.streaming

        let words = text.components(separatedBy: .whitespacesAndNewlines)
        for word in words {
            if word.isEmpty { continue }
            if let range = attr.range(of: word) {
                if word.hasPrefix("/") || word.contains(".") || word.contains("/") {
                    attr[range].foregroundColor = pathAccent
                } else if bashCommands.contains(word.lowercased()) {
                    attr[range].foregroundColor = bashAccent
                    attr[range].inlinePresentationIntent = .stronglyEmphasized
                }
            }
        }
        return attr
    }

    func iconFor(_ toolName: String) -> String {
        switch toolName {
        case "Bash":                  return "terminal"
        case "Edit":                  return "pencil"
        case "Write":                 return "doc.badge.plus"
        case "Read":                  return "doc.text"
        case "Glob", "Grep":          return "magnifyingglass"
        case "WebFetch", "WebSearch": return "globe"
        default:                      return "wrench"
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
