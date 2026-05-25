import SwiftUI

/// Horizontal EQ-bars indicator used beside streaming agents in the Pulse Bar widget.
/// Mirrors the design's `Sparkline` primitive: 5 bars with staggered breathing
/// animation, opacity bouncing 0.7 → 1.0. Falls quiet under reduceMotion.
struct Sparkline: View {
    var color: Color = PulseColor.streaming
    var bars: Int = 5
    var width: CGFloat = 28
    var height: CGFloat = 12

    private let heights: [CGFloat] = [0.4, 0.7, 0.95, 0.6, 0.85, 0.5, 0.75]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            ForEach(0..<bars, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(color)
                    .opacity(reduceMotion ? 0.7 : (animate ? 0.9 : 0.6))
                    .frame(maxWidth: .infinity)
                    .frame(height: height * heights[i % heights.count])
                    .animation(
                        reduceMotion ? nil :
                            .easeInOut(duration: 0.8 + Double(i) * 0.11)
                                .repeatForever(autoreverses: true)
                                .delay(Double(i) * 0.06),
                        value: animate
                    )
            }
        }
        .frame(width: width, height: height)
        .onAppear { animate = true }
    }
}
