import SwiftUI

enum PulseButtonVariant {
    case primary    // filled with streaming tint — default option in approval card
    case secondary  // glass-3 fill — non-default options
    case ghost      // transparent until hover — dismiss, links
}

struct PulseButtonStyle: ButtonStyle {
    var variant: PulseButtonVariant = .primary

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: PulseRadius.md, style: .continuous)
        return configuration.label
            .font(PulseFont.body)
            .foregroundStyle(foreground)
            .padding(.horizontal, PulseSpacing.s3)
            .padding(.vertical, PulseSpacing.s2)
            .background(shape.fill(fill(pressed: configuration.isPressed)))
            .overlay(shape.strokeBorder(border, lineWidth: 0.5))
            .opacity(isEnabled ? 1.0 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(PulseMotion.easeFast, value: configuration.isPressed)
            .onHover { isHovered = $0 }
    }

    private var foreground: Color {
        switch variant {
        case .primary:   return PulseColor.text
        case .secondary: return PulseColor.text
        case .ghost:     return PulseColor.text2
        }
    }

    private func fill(pressed: Bool) -> Color {
        switch variant {
        case .primary:
            let base = PulseColor.streaming
            return pressed ? base.opacity(0.75) : (isHovered ? base : base.opacity(0.9))
        case .secondary:
            return isHovered ? PulseColor.glass3 : PulseColor.glass3.opacity(0.6)
        case .ghost:
            return isHovered ? PulseColor.glass3 : .clear
        }
    }

    private var border: Color {
        switch variant {
        case .primary:   return .clear
        case .secondary: return PulseColor.hairline
        case .ghost:     return .clear
        }
    }
}

extension ButtonStyle where Self == PulseButtonStyle {
    static func pulse(_ variant: PulseButtonVariant = .primary) -> PulseButtonStyle {
        PulseButtonStyle(variant: variant)
    }
}
