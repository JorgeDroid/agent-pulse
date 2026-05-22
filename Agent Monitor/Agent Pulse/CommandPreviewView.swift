import SwiftUI

struct CommandPreviewView: View {
    let command: String
    @State private var isCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Command", systemImage: "terminal.fill")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(.secondary)

                Spacer()

                Button(action: copyCommand) {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
                .help("Copy command")
            }

            ScrollView(.horizontal) {
                Text(command)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.green)
                    .lineLimit(1)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 40)
            .background(Color.black.opacity(0.3))
            .cornerRadius(4)
        }
        .padding(8)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(6)
    }

    private func copyCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)

        isCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            isCopied = false
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        CommandPreviewView(command: "ls -la /Users/leo/Documents")
        CommandPreviewView(command: "find . -name '*.swift' -type f | xargs grep 'TODO' | head -20")
    }
    .padding()
}
