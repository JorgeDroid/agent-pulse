import SwiftUI

struct StatusDotView: View {
    let status: AgentStatus

    private var color: Color {
        switch status {
        case .active:        return PulseColor.streaming
        case .idle:          return PulseColor.idle
        case .needsApproval: return PulseColor.approval
        case .completed:     return PulseColor.completed
        }
    }

    var body: some View {
        ZStack {
            if status == .needsApproval {
                PulseRing(color: color)
                    .frame(width: Constants.UI.statusDotSize, height: Constants.UI.statusDotSize)
            }

            Circle()
                .fill(color)
                .frame(width: Constants.UI.statusDotSize, height: Constants.UI.statusDotSize)
                .shadow(color: color.opacity(status == .idle ? 0 : 0.6), radius: 4)
                .breathing(status != .idle)
        }
        .frame(width: Constants.UI.statusDotHaloSize, height: Constants.UI.statusDotHaloSize)
    }
}

#Preview {
    HStack(spacing: PulseSpacing.s5) {
        VStack(spacing: PulseSpacing.s2) {
            StatusDotView(status: .active)
            Text("active").font(PulseFont.small).foregroundStyle(PulseColor.text3)
        }
        VStack(spacing: PulseSpacing.s2) {
            StatusDotView(status: .idle)
            Text("idle").font(PulseFont.small).foregroundStyle(PulseColor.text3)
        }
        VStack(spacing: PulseSpacing.s2) {
            StatusDotView(status: .needsApproval)
            Text("approval").font(PulseFont.small).foregroundStyle(PulseColor.text3)
        }
    }
    .padding(PulseSpacing.s6)
    .background(Color.oklch(0.14, 0.02, 260))
}
