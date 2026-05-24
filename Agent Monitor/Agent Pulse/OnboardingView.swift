import SwiftUI

/// Compact onboarding shown inside the floating overlay when ~/.claude access hasn't been granted.
struct OnboardingView: View {
    @EnvironmentObject var accessManager: FolderAccessManager

    var body: some View {
        VStack(spacing: PulseSpacing.s4) {
            VStack(spacing: PulseSpacing.s2) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(PulseColor.streaming)
                    .breathing()

                Text("Agent Pulse")
                    .font(PulseFont.h1)
                    .foregroundStyle(PulseColor.text)

                Text("Monitor your Claude Code agents in real time.")
                    .font(PulseFont.small)
                    .foregroundStyle(PulseColor.text3)
                    .multilineTextAlignment(.center)
            }

            Divider().background(PulseColor.divider)

            VStack(alignment: .leading, spacing: PulseSpacing.s2) {
                OnboardingFeatureRow(icon: "eye",         label: "Live agent activity")
                OnboardingFeatureRow(icon: "bell.badge",  label: "Approval alerts")
                OnboardingFeatureRow(icon: "lock.shield", label: "All data stays local")
            }

            Divider().background(PulseColor.divider)

            VStack(spacing: PulseSpacing.s2) {
                VStack(spacing: PulseSpacing.s1) {
                    Text("Folder to monitor")
                        .font(PulseFont.small)
                        .foregroundStyle(PulseColor.text3)
                    Text("~/.claude")
                        .font(PulseFont.code)
                        .foregroundStyle(PulseColor.text)
                        .padding(.horizontal, PulseSpacing.s2)
                        .padding(.vertical, 3)
                        .background(PulseColor.glass2)
                        .cornerRadius(PulseRadius.sm)
                }

                if accessManager.claudeFolderMissing {
                    Label("~/.claude not found. Install Claude Code first.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(PulseFont.small)
                        .foregroundStyle(PulseColor.approval)
                        .multilineTextAlignment(.center)
                }

                Button(action: { accessManager.grantAccess() }) {
                    Label("Grant Access", systemImage: "checkmark.shield.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pulse(.primary))
                .disabled(accessManager.claudeFolderMissing)

                Button("Choose a different folder…") {
                    accessManager.promptForAccess()
                }
                .buttonStyle(.pulse(.ghost))
            }
        }
        .padding(PulseSpacing.s4)
        .frame(maxWidth: .infinity)
    }
}

private struct OnboardingFeatureRow: View {
    let icon: String
    let label: String

    var body: some View {
        HStack(spacing: PulseSpacing.s2) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(PulseColor.streaming)
                .frame(width: 16)
            Text(label)
                .font(PulseFont.body)
                .foregroundStyle(PulseColor.text)
        }
    }
}
