import SwiftUI

extension View {
    /// 2.6s breathing pulse — opacity 0.55 → 1.0, scale 0.96 → 1.04.
    /// Connective visual tissue for streaming and idle states.
    /// No-op when `accessibilityReduceMotion` is on.
    func breathing(_ active: Bool = true) -> some View {
        modifier(BreathingPulseModifier(active: active))
    }
}

private struct BreathingPulseModifier: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear { startIfNeeded() }
            .onChange(of: active) { _, _ in startIfNeeded() }
    }

    private func startIfNeeded() {
        guard active, !reduceMotion else {
            phase = false
            return
        }
        withAnimation(PulseMotion.breathe) { phase = true }
    }

    private var scale: CGFloat {
        guard active, !reduceMotion else { return 1.0 }
        return phase ? 1.04 : 0.96
    }

    private var opacity: Double {
        guard active, !reduceMotion else { return 1.0 }
        return phase ? 1.0 : 0.55
    }
}
