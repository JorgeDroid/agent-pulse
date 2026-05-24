import SwiftUI

enum GlassLevel {
    case primary    // outer panels — floating widget, sidebar
    case nested     // cards inside panels — approval card
    case hoverWash  // hover wash on rows / buttons
}

extension View {
    func glassPanel(_ level: GlassLevel = .primary, cornerRadius: CGFloat = PulseRadius.window) -> some View {
        modifier(GlassPanelModifier(level: level, cornerRadius: cornerRadius))
    }
}

private struct GlassPanelModifier: ViewModifier {
    let level: GlassLevel
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background(background(shape: shape))
            .overlay(shape.strokeBorder(PulseColor.hairline, lineWidth: 0.5))
            .clipShape(shape)
            .compositingGroup()
            .shadow(color: .black.opacity(level == .primary ? 0.55 : 0.0),
                    radius: level == .primary ? 18 : 0, x: 0, y: level == .primary ? 12 : 0)
            .shadow(color: .black.opacity(level == .primary ? 0.35 : 0.0),
                    radius: level == .primary ? 4 : 0, x: 0, y: level == .primary ? 2 : 0)
    }

    @ViewBuilder
    private func background(shape: RoundedRectangle) -> some View {
        if reduceTransparency {
            shape.fill(Color(nsColor: .windowBackgroundColor))
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(tint)
                // Top highlight band — 1px inset highlight in the design CSS.
                LinearGradient(colors: [PulseColor.glassHi, .clear],
                               startPoint: .top, endPoint: .center)
                    .clipShape(shape)
                    .allowsHitTesting(false)
            }
        }
    }

    private var tint: Color {
        switch level {
        case .primary:   return PulseColor.glass1
        case .nested:    return PulseColor.glass2
        case .hoverWash: return PulseColor.glass3
        }
    }
}
