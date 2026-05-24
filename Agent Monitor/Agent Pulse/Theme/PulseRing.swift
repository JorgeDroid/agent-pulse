import SwiftUI

/// Expanding halo overlay used under a status dot when an agent needs
/// approval. Animates a stroked circle from 60% → 240% scale, fading out.
struct PulseRing: View {
    var color: Color = PulseColor.approval
    var maxScale: CGFloat = 2.4
    var lineWidth: CGFloat = 1.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        Circle()
            .stroke(color, lineWidth: lineWidth)
            .scaleEffect(animate ? maxScale : 0.6)
            .opacity(animate ? 0 : 0.55)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: PulseMotion.pulseDuration).repeatForever(autoreverses: false)) {
                    animate = true
                }
            }
    }
}
