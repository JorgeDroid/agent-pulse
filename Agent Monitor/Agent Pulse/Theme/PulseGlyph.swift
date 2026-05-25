import SwiftUI

/// The app's mark — three concentric circles, the inner one optionally breathing.
/// Proportions from the design's SVG (24px viewbox: r=3 / r=6.5 / r=10).
/// Used in the widget header, onboarding hero, and anywhere we want the brand
/// identity to read as a "pulse" instead of a generic icon.
struct PulseGlyph: View {
    var size: CGFloat = 14
    var color: Color = PulseColor.streaming
    var animated: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.25), lineWidth: 1)
                .frame(width: size * (20.0 / 24.0), height: size * (20.0 / 24.0))
            Circle()
                .stroke(color.opacity(0.55), lineWidth: 1)
                .frame(width: size * (13.0 / 24.0), height: size * (13.0 / 24.0))
            Circle()
                .fill(color)
                .frame(width: size * (6.0 / 24.0), height: size * (6.0 / 24.0))
                .breathing(animated)
        }
        .frame(width: size, height: size)
    }
}
