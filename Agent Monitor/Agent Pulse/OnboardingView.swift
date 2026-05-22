import SwiftUI

/// Compact onboarding shown inside the floating overlay when ~/.claude access hasn't been granted.
struct OnboardingView: View {
    @EnvironmentObject var accessManager: FolderAccessManager

    var body: some View {
        VStack(spacing: 14) {
            // Icon + title
            VStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 30, weight: .light))
                    .foregroundColor(.blue)

                Text("Agent Pulse")
                    .font(.system(size: 14, weight: .bold))

                Text("Monitor your Claude Code agents in real time.")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }

            Divider()

            // Feature list
            VStack(alignment: .leading, spacing: 8) {
                OnboardingFeatureRow(icon: "eye", label: "Live agent activity")
                OnboardingFeatureRow(icon: "bell.badge", label: "Approval alerts")
                OnboardingFeatureRow(icon: "lock.shield", label: "All data stays local")
            }

            Divider()

            // Access request
            VStack(spacing: 8) {
                VStack(spacing: 3) {
                    Text("Folder to monitor")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    Text("~/.claude")
                        .font(.system(size: 12, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(NSColor.controlBackgroundColor).opacity(0.7))
                        .cornerRadius(4)
                }

                if accessManager.claudeFolderMissing {
                    Label("~/.claude not found. Install Claude Code first.", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.orange)
                        .multilineTextAlignment(.center)
                }

                Button(action: { accessManager.grantAccess() }) {
                    Label("Grant Access", systemImage: "checkmark.shield.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(accessManager.claudeFolderMissing)

                Button("Choose a different folder…") {
                    accessManager.promptForAccess()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
    }
}

private struct OnboardingFeatureRow: View {
    let icon: String
    let label: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(.blue)
                .frame(width: 16)
            Text(label)
                .font(.system(size: 11))
                .foregroundColor(.primary)
        }
    }
}
