import SwiftUI

// MARK: - PulseColor

/// All state accents share L≈0.78 / C≈0.14-0.16 so they read as peers, not
/// warring intensities. See decisions/010-ui-redesign-glass-tokens.
///
/// State accents are kept dark-mode-tuned in both schemes — they're saturated
/// signals that should pop on either background. Text + glass + hairlines flip
/// for light mode, since legibility there depends on inverted contrast.
enum PulseColor {
    // State accents — same in both modes (saturated signals pop on either bg)
    static let idle      = Color.oklch(0.62, 0.018, 260)
    static let quiet     = Color.oklch(0.74, 0.05,  220)
    static let streaming = Color.oklch(0.80, 0.16,  165)
    static let approval  = Color.oklch(0.82, 0.16,  75)
    static let completed = Color.oklch(0.78, 0.14,  240)
    static let error     = Color.oklch(0.72, 0.18,  25)

    static let idleSoft      = Color.oklch(0.62, 0.018, 260, alpha: 0.18)
    static let streamingSoft = Color.oklch(0.80, 0.16,  165, alpha: 0.22)
    static let approvalSoft  = Color.oklch(0.82, 0.16,  75,  alpha: 0.24)
    static let completedSoft = Color.oklch(0.78, 0.14,  240, alpha: 0.22)

    // Text tiers — adaptive
    static let text  = Color.adaptive(light: .oklch(0.20, 0.005, 80),  dark: .oklch(0.96, 0.005, 80))
    static let text2 = Color.adaptive(light: .oklch(0.40, 0.01,  260), dark: .oklch(0.78, 0.01,  260))
    static let text3 = Color.adaptive(light: .oklch(0.55, 0.012, 260), dark: .oklch(0.58, 0.012, 260))
    static let text4 = Color.adaptive(light: .oklch(0.68, 0.012, 260), dark: .oklch(0.42, 0.012, 260))

    // Glass layers — adaptive (light frosted in light mode, dark in dark mode)
    static let glass1  = Color.adaptive(
        light: .oklch(0.95, 0.005, 80,  alpha: 0.65),
        dark:  .oklch(0.22, 0.008, 260, alpha: 0.55)
    )
    static let glass2  = Color.adaptive(
        light: .oklch(0.92, 0.005, 80,  alpha: 0.55),
        dark:  .oklch(0.26, 0.008, 260, alpha: 0.42)
    )
    static let glass3  = Color.adaptive(
        light: .oklch(0.88, 0.008, 260, alpha: 0.40),
        dark:  .oklch(0.32, 0.01,  260, alpha: 0.30)
    )
    static let glassHi = Color.oklch(0.96, 0.005, 80,  alpha: 0.06)   // highlight reads in both
    static let glassLo = Color.oklch(0.08, 0.02,  260, alpha: 0.55)

    // Hairlines / dividers — adaptive (subtle dark lines on light bg, light on dark)
    static let hairline   = Color.adaptive(light: .black.opacity(0.10), dark: .white.opacity(0.08))
    static let hairlineHi = Color.adaptive(light: .black.opacity(0.16), dark: .white.opacity(0.14))
    static let divider    = Color.adaptive(light: .black.opacity(0.06), dark: .white.opacity(0.05))
}

// MARK: - PulseSpacing

enum PulseSpacing {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 24
    static let s6: CGFloat = 32
    static let s7: CGFloat = 48
}

// MARK: - PulseRadius

enum PulseRadius {
    static let sm: CGFloat = 6
    static let md: CGFloat = 10
    static let lg: CGFloat = 14
    static let xl: CGFloat = 20
    static let window: CGFloat = 12
    static let pill: CGFloat = 999
}

// MARK: - PulseFont

/// Custom font names fall back to the system font if Inter/JetBrains Mono
/// aren't yet registered (Phase 1 ships before the font assets land).
enum PulseFont {
    static let uiFamily   = "Inter"
    static let monoFamily = "JetBrains Mono"

    static let display = Font.custom(uiFamily,   size: 28).weight(.semibold)
    static let h1      = Font.custom(uiFamily,   size: 20).weight(.semibold)
    static let h2      = Font.custom(uiFamily,   size: 15).weight(.semibold)
    static let body    = Font.custom(uiFamily,   size: 13)
    static let small   = Font.custom(uiFamily,   size: 11).weight(.medium)
    static let meta    = Font.custom(monoFamily, size: 10.5).weight(.medium)
    static let code    = Font.custom(monoFamily, size: 12)
}

// MARK: - PulseMotion

enum PulseMotion {
    static let durFast: Double = 0.12
    static let dur:     Double = 0.22
    static let durSlow: Double = 0.42

    static let ease      = Animation.timingCurve(0.2,  0.7, 0.2, 1,   duration: dur)
    static let easeFast  = Animation.timingCurve(0.2,  0.7, 0.2, 1,   duration: durFast)
    static let easeSlow  = Animation.timingCurve(0.2,  0.7, 0.2, 1,   duration: durSlow)
    /// Slight overshoot (1.1) for inserts that should feel "snapped" into place.
    static let snap      = Animation.timingCurve(0.18, 0.9, 0.22, 1.1, duration: dur)

    /// The breathing pulse — connective tissue for streaming and idle states.
    static let pulseDuration: Double = 2.6
    static let breathe = Animation
        .easeInOut(duration: pulseDuration)
        .repeatForever(autoreverses: true)
}
