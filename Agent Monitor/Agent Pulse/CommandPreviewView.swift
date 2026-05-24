import SwiftUI

struct CommandPreviewView: View {
    let command: String

    var body: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s2) {
            HStack {
                Label("Command", systemImage: "terminal.fill")
                    .font(PulseFont.small)
                    .foregroundStyle(PulseColor.text3)

                Spacer()

                Button(action: copyCommand) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11))
                        .foregroundStyle(PulseColor.text2)
                }
                .buttonStyle(.plain)
                .help("Copy command")
            }

            ScrollView(.horizontal) {
                Text(command)
                    .font(PulseFont.code)
                    .foregroundStyle(PulseColor.text)
                    .lineLimit(1)
                    .padding(PulseSpacing.s2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 40)
            .background(PulseColor.glass2)
            .cornerRadius(PulseRadius.sm)
        }
        .padding(PulseSpacing.s2)
        .background(PulseColor.glass3.opacity(0.5))
        .cornerRadius(PulseRadius.md)
    }

    private func copyCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
    }
}

#Preview {
    VStack(spacing: PulseSpacing.s4) {
        CommandPreviewView(command: "ls -la /Users/leo/Documents")
        CommandPreviewView(command: "find . -name '*.swift' -type f | xargs grep 'TODO' | head -20")
    }
    .padding(PulseSpacing.s5)
    .background(Color.oklch(0.14, 0.02, 260))
}
