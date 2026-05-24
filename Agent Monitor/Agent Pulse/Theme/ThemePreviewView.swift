#if DEBUG
import SwiftUI

/// DEBUG-only visual reference for every PulseTheme token. Use the SwiftUI
/// preview at the bottom of this file to eyeball-match against the design HTML.
struct ThemePreviewView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PulseSpacing.s6) {
                colorsSection
                typographySection
                buttonsSection
                glassSection
                motionSection
            }
            .padding(PulseSpacing.s6)
        }
        .frame(width: 720, height: 900)
        .background(desktopBackground)
    }

    // MARK: - Sections

    private var colorsSection: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s3) {
            Text("State accents").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            HStack(spacing: PulseSpacing.s4) {
                swatch("idle",      PulseColor.idle)
                swatch("quiet",     PulseColor.quiet)
                swatch("streaming", PulseColor.streaming)
                swatch("approval",  PulseColor.approval)
                swatch("error",     PulseColor.error)
            }
            Text("Text tiers").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            HStack(spacing: PulseSpacing.s4) {
                swatch("text",  PulseColor.text)
                swatch("text2", PulseColor.text2)
                swatch("text3", PulseColor.text3)
                swatch("text4", PulseColor.text4)
            }
        }
    }

    private var typographySection: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s2) {
            Text("Typography").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            Text("Display 28/600").font(PulseFont.display).foregroundStyle(PulseColor.text)
            Text("H1 20/600").font(PulseFont.h1).foregroundStyle(PulseColor.text)
            Text("H2 15/semibold").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            Text("Body 13/regular — the quick brown fox jumps over the lazy dog")
                .font(PulseFont.body).foregroundStyle(PulseColor.text2)
            Text("Small 11/medium — secondary captions").font(PulseFont.small).foregroundStyle(PulseColor.text3)
            Text("META 10.5 MONO").font(PulseFont.meta).foregroundStyle(PulseColor.text3)
            Text("code 12 mono — `~/Documents/cody/agent-monitor`")
                .font(PulseFont.code).foregroundStyle(PulseColor.text2)
        }
    }

    private var buttonsSection: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s3) {
            Text("Buttons").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            HStack(spacing: PulseSpacing.s3) {
                Button("Primary")   {}.buttonStyle(.pulse(.primary))
                Button("Secondary") {}.buttonStyle(.pulse(.secondary))
                Button("Ghost")     {}.buttonStyle(.pulse(.ghost))
                Button("Disabled")  {}.buttonStyle(.pulse(.primary)).disabled(true)
            }
        }
    }

    private var glassSection: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s3) {
            Text("Glass layers").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            VStack(alignment: .leading, spacing: PulseSpacing.s3) {
                Text("Primary panel — outer container")
                    .font(PulseFont.body).foregroundStyle(PulseColor.text)
                    .padding(PulseSpacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassPanel(.primary)
                Text("Nested — card inside a panel")
                    .font(PulseFont.body).foregroundStyle(PulseColor.text)
                    .padding(PulseSpacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassPanel(.nested)
                Text("Hover wash")
                    .font(PulseFont.body).foregroundStyle(PulseColor.text)
                    .padding(PulseSpacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassPanel(.hoverWash)
            }
        }
    }

    private var motionSection: some View {
        VStack(alignment: .leading, spacing: PulseSpacing.s3) {
            Text("Motion").font(PulseFont.h2).foregroundStyle(PulseColor.text)
            HStack(spacing: PulseSpacing.s5) {
                VStack(spacing: PulseSpacing.s2) {
                    ZStack {
                        PulseRing(color: PulseColor.approval)
                            .frame(width: 12, height: 12)
                        Circle().fill(PulseColor.approval).frame(width: 12, height: 12)
                    }
                    .frame(width: 32, height: 32)
                    Text("PulseRing").font(PulseFont.small).foregroundStyle(PulseColor.text3)
                }
                VStack(spacing: PulseSpacing.s2) {
                    Circle()
                        .fill(PulseColor.streaming)
                        .frame(width: 12, height: 12)
                        .breathing()
                        .frame(width: 32, height: 32)
                    Text(".breathing()").font(PulseFont.small).foregroundStyle(PulseColor.text3)
                }
            }
        }
    }

    // MARK: - Helpers

    private func swatch(_ name: String, _ color: Color) -> some View {
        VStack(spacing: PulseSpacing.s1) {
            RoundedRectangle(cornerRadius: PulseRadius.sm, style: .continuous)
                .fill(color)
                .frame(width: 80, height: 56)
                .overlay(
                    RoundedRectangle(cornerRadius: PulseRadius.sm, style: .continuous)
                        .strokeBorder(PulseColor.hairline, lineWidth: 0.5)
                )
            Text(name).font(PulseFont.small).foregroundStyle(PulseColor.text3)
        }
    }

    private var desktopBackground: some View {
        ZStack {
            Color.oklch(0.14, 0.02, 260).ignoresSafeArea()
            RadialGradient(colors: [Color.oklch(0.32, 0.06, 250, alpha: 0.9), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 480)
                .ignoresSafeArea()
            RadialGradient(colors: [Color.oklch(0.30, 0.08, 30,  alpha: 0.85), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 420)
                .ignoresSafeArea()
        }
    }
}

#Preview {
    ThemePreviewView()
}
#endif
