---
module: design-system
updated: 2026-05-23
files: ["Agent Monitor/Agent Pulse/Theme/**","Agent Monitor/Agent Pulse/Resources/Fonts/**"]
---

# Design System (Theme/)

Single source of truth for color, type, spacing, motion, and reusable visual primitives. Established by the holistic redesign on 2026-05-23 per [[010-ui-redesign-glass-tokens]].

**Direction**: glassy macOS Tahoe, dark-first, OKLCH sibling state accents, breathing pulse as connective tissue, amber for approval (red reserved for errors).

## File layout

```
Agent Monitor/Agent Pulse/Theme/
├── Color+OKLCH.swift       # Color.oklch(L,C,H,alpha:) + Color.adaptive(light:dark:)
├── PulseTheme.swift         # PulseColor / PulseSpacing / PulseRadius / PulseFont / PulseMotion enums
├── GlassPanel.swift         # .glassPanel(.primary | .nested | .hoverWash) ViewModifier
├── BreathingPulse.swift     # .breathing() ViewModifier — 2.6s autoreversing breath
├── PulseRing.swift          # Expanding-halo overlay used under needsApproval status dots
├── PulseButton.swift        # ButtonStyle with .primary / .secondary / .ghost variants
├── FontRegistrar.swift      # Bundle font registration via CTFontManagerRegisterFontsForURL
└── ThemePreviewView.swift   # DEBUG-only #Preview catalog of every token
```

## Color helpers (Color+OKLCH.swift)

```swift
Color.oklch(0.80, 0.16, 165)                       // → mint
Color.oklch(0.82, 0.16, 75, alpha: 0.24)           // → translucent amber
Color.adaptive(light: .oklch(0.20, 0.005, 80),
               dark:  .oklch(0.96, 0.005, 80))     // → flips on colorScheme
```

OKLCH conversion follows CSS Color Module Level 4 (OKLab intermediate → linear sRGB matrix → sRGB gamma). Out-of-gamut values are clamped — fine for the design palette which stays inside displayable sRGB.

`Color.adaptive` wraps two colors in a single dynamic `Color` resolved through `NSColor(name:dynamicProvider:)`. SwiftUI re-evaluates per render with the current effective appearance, including `.accessibilityHighContrastDarkAqua` etc.

## PulseColor

All state accents share L≈0.78 / C≈0.14–0.16 — they read as peers, not warring intensities.

| Token | OKLCH (dark + light) | Use |
|---|---|---|
| `.idle` | `0.62 0.018 260` | Dormant slate — registered but not running |
| `.quiet` | `0.74 0.05 220` | Soft blue-grey — info, TEST MODE pill |
| `.streaming` | `0.80 0.16 165` mint | Active agent / primary button / streaming dot |
| `.approval` | `0.82 0.16 75` amber | Needs decision — replaces pre-redesign red |
| `.error` | `0.72 0.18 25` | Sparingly — actual failures only |
| `.idleSoft`, `.streamingSoft`, `.approvalSoft` | same H, lowered alpha 0.18–0.24 | Soft tints for backgrounds |
| `.text` / `.text2` / `.text3` / `.text4` | adaptive: dark mode `L=0.96/0.78/0.58/0.42`, light mode `L=0.20/0.40/0.55/0.68` | Text tier hierarchy |
| `.glass1` / `.glass2` / `.glass3` | adaptive | Layered translucent panel fills |
| `.glassHi` | `0.96 0.005 80 α0.06` | Top-edge highlight band (same both modes) |
| `.glassLo` | `0.08 0.02 260 α0.55` | Dropdown shadow tint (rare) |
| `.hairline` / `.hairlineHi` / `.divider` | adaptive — white-on-dark / black-on-light | 0.5px borders, dividers |

**State accents are NOT adaptive** — they're saturated signals that should pop on either background. Only the chromatic neutrals (text, glass, hairlines) flip for light mode.

## PulseSpacing / PulseRadius

```swift
PulseSpacing.s1 ... s7   = 4 / 8 / 12 / 16 / 24 / 32 / 48
PulseRadius.sm / md / lg / xl / window / pill
                          = 6 / 10 / 14 / 20 / 12 / 999
```

## PulseFont

Resolves via `Font.custom(name, size:)` with system fallback if the font hasn't loaded yet.

| Token | Size / weight | Family |
|---|---|---|
| `.display` | 28 semibold | Inter |
| `.h1` | 20 semibold | Inter |
| `.h2` | 15 semibold | Inter |
| `.body` | 13 regular | Inter |
| `.small` | 11 medium | Inter |
| `.meta` | 10.5 medium | JetBrains Mono |
| `.code` | 12 regular | JetBrains Mono |

`Font.Weight` only offers stops at 100 spacing (regular = 400, medium = 500, semibold = 600). The design's 450/590 weights round to the nearest stop — Inter Variable still produces good intermediates because we feed weight modifiers to the variable font's `wght` axis.

## PulseMotion

```swift
PulseMotion.dur          = 0.22       // default
PulseMotion.durFast      = 0.12
PulseMotion.durSlow      = 0.42
PulseMotion.ease         = cubic-bezier(0.2, 0.7, 0.2, 1)    // default
PulseMotion.snap         = cubic-bezier(0.18, 0.9, 0.22, 1.1) // slight overshoot, for inserts
PulseMotion.pulseDuration = 2.6
PulseMotion.breathe       = easeInOut(2.6s).repeatForever(autoreverses: true)
```

## ViewModifiers

### `.glassPanel(.primary | .nested | .hoverWash, cornerRadius: PulseRadius.window)`

```swift
SomeView()
    .glassPanel(.primary)
```

Composes:
- `.background(.ultraThinMaterial)` + tinted fill (`PulseColor.glass1` / `glass2` / `glass3`).
- Top-highlight gradient (`PulseColor.glassHi` → clear).
- 0.5px `PulseColor.hairline` strokeBorder.
- Continuous-corner clip.
- Layered shadow (18/12 drop + 4/2 tight) — only for `.primary`.

Respects `accessibilityReduceTransparency` → solid `Color(NSColor.windowBackgroundColor)` fallback.

### `.breathing(_ active: Bool = true)`

2.6s opacity (0.55 → 1.0) + scale (0.96 → 1.04). Used on streaming/approval dots, the widget header icon, the onboarding hero icon. No-op when `accessibilityReduceMotion` is on or when `active == false`.

### `PulseRing(color: PulseColor.approval, maxScale: 2.4, lineWidth: 1.5)`

Standalone view (not a modifier) that animates a stroked circle from 0.6× to 2.4× scale while fading opacity 0.55 → 0. Used under `StatusDotView` when `.needsApproval`.

### `.buttonStyle(.pulse(.primary | .secondary | .ghost))`

```swift
Button("OK", action: ...).buttonStyle(.pulse(.primary))
```

- `.primary` — filled with `PulseColor.streaming` (mint), `PulseColor.text` label.
- `.secondary` — `PulseColor.glass3` fill, `PulseColor.text` label, `PulseColor.hairline` border.
- `.ghost` — transparent until hover wash, `PulseColor.text2` label.

All variants: `PulseRadius.md` corners, `PulseSpacing.s3` horizontal / `s2` vertical padding, `PulseFont.body`. Hover and press states animated with `PulseMotion.easeFast`.

## Fonts

Bundled variable fonts under `Agent Monitor/Agent Pulse/Resources/Fonts/`:
- `InterVariable.ttf` — rsms/inter v4.1 (OFL)
- `JetBrainsMono-Variable.ttf` — JetBrains/JetBrainsMono v2.304 (OFL)

`FontRegistrar.registerBundledFonts()` is called from `Agent_PulseApp.init()` — enumerates `Bundle.main.resourceURL` for `.ttf`/`.otf`, registers each via `CTFontManagerRegisterFontsForURL(_, .process, _)`. Recurses into subdirectories so future font drops are auto-picked up. Logs `Registered N bundled font file(s)` to `PulseLogger.info(category: .ui)` — searchable in Console.app filtering "Pulse".

## Accessibility

Out of the box:
- `.glassPanel` honors `accessibilityReduceTransparency`.
- `.breathing()` and `PulseRing` honor `accessibilityReduceMotion`.
- Approval option buttons carry `.accessibilityLabel("Option N: <label>. Default selection.")` + `.accessibilityHint("Press Enter to send this choice to the terminal")` + `.accessibilityAddTraits(.isButton)`.

Not yet wired:
- `accessibilityIncreaseContrast` (would collapse text tiers to `.text` only).

## DEBUG visual reference

`ThemePreviewView` (DEBUG-only, see `ThemePreviewView.swift`) catalogs every token next to mocked-up controls. Use the SwiftUI Canvas preview to eyeball-match against `.knowledge/design/agent-pulse-redesign.html` opened in a browser.
