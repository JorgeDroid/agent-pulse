import SwiftUI

struct StatusDotView: View {
    let status: AgentStatus
    @State private var isPulsing = false

    var color: Color {
        switch status {
        case .active:
            return .green
        case .idle:
            return .blue
        case .needsApproval:
            return .red
        }
    }

    var shouldPulse: Bool {
        status == .active || status == .needsApproval
    }

    var pulseSpeed: Double {
        status == .needsApproval ? Constants.UI.animationDurationUrgent : Constants.UI.animationDurationActive
    }

    var body: some View {
        ZStack {
            // Outer halo ring (fades out)
            if shouldPulse {
                Circle()
                    .stroke(color.opacity(0.3), lineWidth: 2)
                    .frame(width: 20, height: 20)
                    .scaleEffect(isPulsing ? 1.4 : 0.8)
                    .opacity(isPulsing ? 0 : 0.8)

                // Middle glow
                Circle()
                    .fill(color.opacity(0.2))
                    .frame(width: 18, height: 18)
                    .scaleEffect(isPulsing ? 1.2 : 0.9)
                    .opacity(isPulsing ? 0.1 : 0.4)
            }

            // Core dot
            Circle()
                .fill(color)
                .frame(width: Constants.UI.statusDotSize, height: Constants.UI.statusDotSize)
                .shadow(color: color.opacity(shouldPulse ? 0.8 : 0.3), radius: shouldPulse && isPulsing ? 6 : 2)
                .scaleEffect(shouldPulse && isPulsing ? 1.15 : 1.0)
        }
        .frame(width: Constants.UI.statusDotHaloSize, height: Constants.UI.statusDotHaloSize)
        .animation(
            shouldPulse
                ? .easeInOut(duration: pulseSpeed).repeatForever(autoreverses: true)
                : .default,
            value: isPulsing
        )
        .onAppear {
            isPulsing = true
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        HStack(spacing: 20) {
            StatusDotView(status: .active)
            StatusDotView(status: .idle)
            StatusDotView(status: .needsApproval)
        }
    }
    .padding()
}
