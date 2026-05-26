// Agent Pulse — vector mark for SwiftUI.
// Drop this file into the app; use `AgentPulseMark()` anywhere you'd use a Logo asset.
// The mark scales to fill its container; pass `.tint(.green)` to recolor.

import SwiftUI

public struct AgentPulseMark: View {
    public enum Variant {
        case full     // wave + echo + core dot
        case compact  // wave + core dot (use at <24 pt)
    }

    public var variant: Variant
    public var color: Color
    public var echoOpacity: Double

    public init(variant: Variant = .full,
                color: Color = Color(red: 0.122, green: 0.624, blue: 0.478),  // ≈ oklch(0.62 0.18 165)
                echoOpacity: Double = 0.32) {
        self.variant = variant
        self.color = color
        self.echoOpacity = echoOpacity
    }

    public var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width, geo.size.height) / 100.0
            ZStack {
                if variant == .full {
                    echoWave
                        .stroke(color.opacity(echoOpacity),
                                style: StrokeStyle(lineWidth: 3.4 * scale, lineCap: .round))
                }
                mainWave
                    .stroke(color,
                            style: StrokeStyle(lineWidth: (variant == .full ? 4.5 : 6.0) * scale,
                                               lineCap: .round))
                Circle()
                    .frame(width: (variant == .full ? 8 : 10) * scale,
                           height: (variant == .full ? 8 : 10) * scale)
                    .foregroundColor(color)
                    .offset(x: 0, y: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // Bezier paths reproduced from the canonical SVG (viewBox 0 0 100 100).
    private var mainWave: Path {
        Path { p in
            let s: (CGFloat) -> CGFloat = { $0 / 100 }
            let w = UIScreen.main.bounds.width  // not used — kept for clarity
            _ = w
            p.move(to: CGPoint(x: 12, y: 52))
            p.addCurve(to: CGPoint(x: 34, y: 52),
                       control1: CGPoint(x: 24, y: 52),
                       control2: CGPoint(x: 28, y: 52))
            p.addCurve(to: CGPoint(x: 50, y: 30),
                       control1: CGPoint(x: 38, y: 52),
                       control2: CGPoint(x: 40, y: 30))
            p.addCurve(to: CGPoint(x: 66, y: 52),
                       control1: CGPoint(x: 60, y: 30),
                       control2: CGPoint(x: 60, y: 70))
            p.addCurve(to: CGPoint(x: 88, y: 52),
                       control1: CGPoint(x: 72, y: 52),
                       control2: CGPoint(x: 78, y: 52))
        }
    }
    private var echoWave: Path {
        Path { p in
            p.move(to: CGPoint(x: 14, y: 56))
            p.addCurve(to: CGPoint(x: 36, y: 56),
                       control1: CGPoint(x: 26, y: 56),
                       control2: CGPoint(x: 30, y: 56))
            p.addCurve(to: CGPoint(x: 52, y: 34),
                       control1: CGPoint(x: 40, y: 56),
                       control2: CGPoint(x: 42, y: 34))
            p.addCurve(to: CGPoint(x: 68, y: 56),
                       control1: CGPoint(x: 62, y: 34),
                       control2: CGPoint(x: 62, y: 74))
            p.addCurve(to: CGPoint(x: 90, y: 56),
                       control1: CGPoint(x: 74, y: 56),
                       control2: CGPoint(x: 80, y: 56))
        }
    }
}

#Preview {
    VStack(spacing: 24) {
        AgentPulseMark(variant: .full).frame(width: 160, height: 160)
        AgentPulseMark(variant: .compact).frame(width: 32, height: 32)
    }.padding(40).background(Color.black)
}
