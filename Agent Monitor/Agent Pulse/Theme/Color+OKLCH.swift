import SwiftUI
import AppKit

extension Color {
    /// Wraps two colors into a single dynamic Color that follows the system
    /// appearance — used for tokens that flip between light/dark themes.
    /// Resolved through NSColor's dynamic provider so SwiftUI re-evaluates
    /// per render with the current effective appearance.
    static func adaptive(light: Color, dark: Color) -> Color {
        Color(NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastVibrantDark]) != nil
            return NSColor(isDark ? dark : light)
        })
    }

    /// OKLCH → sRGB per CSS Color Module Level 4. L: 0..1, C: 0..~0.4, H: 0..360°.
    /// Out-of-gamut values are clamped — adequate for the design palette which
    /// stays inside displayable sRGB.
    static func oklch(_ l: Double, _ c: Double, _ h: Double, alpha: Double = 1.0) -> Color {
        let hRad = h * .pi / 180
        let a = c * cos(hRad)
        let b = c * sin(hRad)

        let lPrime = l + 0.3963377774 * a + 0.2158037573 * b
        let mPrime = l - 0.1055613458 * a - 0.0638541728 * b
        let sPrime = l - 0.0894841775 * a - 1.2914855480 * b

        let L = lPrime * lPrime * lPrime
        let M = mPrime * mPrime * mPrime
        let S = sPrime * sPrime * sPrime

        let rLin =  4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S
        let gLin = -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S
        let bLin = -0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S

        return Color(.sRGB,
                     red: linearToSRGB(rLin),
                     green: linearToSRGB(gLin),
                     blue: linearToSRGB(bLin),
                     opacity: alpha)
    }
}

private func linearToSRGB(_ v: Double) -> Double {
    let c = max(0, min(1, v))
    return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055
}
