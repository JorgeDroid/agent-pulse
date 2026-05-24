# 010 — UI Redesign: Glass tokens, OKLCH state accents, breathing pulse

**Status**: Accepted (2026-05-23)
**Supersedes (cosmetic)**: 2026-05-22 refactor's Phase 2.1 component palette (StatusDotView red/blue/green)
**Source artifact**: `agent-pulse-design.html` (Claude design bundle, line 185 template / `<style>` block)

## Context

Pre-redesign Agent Pulse used a flat dark palette (`Color.black` floating window, hard `Color.red` / `Color.blue` / `Color.green` for status dots) with no shared token system. As surfaces multiplied (floating widget, approval card, terminal window, recent sessions, settings) the palette drifted, hardcoded values multiplied, and the urgency hierarchy collapsed — "needs approval" and "error" both rendered as red.

The redesign establishes a single token system inspired by macOS Tahoe glass materials, defines five sibling state accents in OKLCH so they read as peers (not warring intensities), and introduces a 2.6s breathing pulse as the connective visual language across every surface.

## Decision

Adopt the token system documented inline in `agent-pulse-design.html`. Implement as Swift enums + ViewModifiers under `Agent Monitor/Agent Pulse/Theme/`.

### State accents (OKLCH siblings)

All accents share L≈0.78, C≈0.14–0.16 so they read as peers at glance.

| Token | OKLCH | Use |
|---|---|---|
| `--ap-idle` | `0.62 0.018 260` | Dormant slate — agent registered but not running |
| `--ap-quiet` | `0.74 0.05 220` | Soft blue-grey — agent waiting for user input, no work in flight |
| `--ap-streaming` | `0.80 0.16 165` | **Live mint** — agent producing output |
| `--ap-approval` | `0.82 0.16 75` | **Warm amber** — agent needs a decision |
| `--ap-error` | `0.72 0.18 25` | Sparingly used — actual failures only |

**Key shift**: `needsApproval` moves from `Color.red` → amber. Red reserves for error states. Approval feels urgent but warm.

### Surfaces

Three glass layers + hairlines, dark-mode first:
- `--ap-glass-1` (0.55 α) primary panels — floating widget, sidebar
- `--ap-glass-2` (0.42 α) nested — approval card inside widget
- `--ap-glass-3` (0.30 α) hover wash
- `--ap-hairline` (1/0/0 8% α) 0.5px borders
- Layered shadow: 1px inset highlight + 0.5px hairline + 18px drop + 4px tight

### Typography

- **Inter** for UI + display (400/450/500/590/600/700)
- **JetBrains Mono** for code + meta (400/450/500/600)
- Scale: Display 28/600 · H1 20/600 · H2 15/590 · Body 13/450 · Small 11/500 · Meta 10.5/500 mono · Code 12/450 mono

### Motion

- Durations: 120ms (fast) · 220ms (default) · 420ms (slow)
- Easing: `cubic-bezier(.2,.7,.2,1)` default · `cubic-bezier(.18,.9,.22,1.1)` snap
- **Breathing pulse**: 2.6s, opacity 0.55→1.0, scale 0.96→1.04 — used on streaming dots, idle widget, loading bars. Connective tissue.
- Pulse ring: 0.6→2.4 scale + opacity fade — used for `needsApproval` halo

### Spacing & radii

- Spacing: 4 / 8 / 12 / 16 / 24 / 32 / 48
- Radii: 6 / 10 / 12 (window) / 14 / 20 / pill

## Rationale

1. **OKLCH siblings** — In RGB/HSL, putting amber next to mint next to red produces three competing primaries that all yell. OKLCH with constant L+C lets hue carry the *meaning* while perceived brightness stays uniform. The widget reads calm by default and only amber draws the eye.
2. **Glass over flat** — macOS Tahoe direction. Materials feel native, support layered hierarchy (panel → nested card → button) without competing fill colors, and let the desktop wallpaper bleed through enough to anchor the widget in the user's window stack.
3. **Amber for approval, red for error** — Pre-redesign, `Color.red` did double duty. Users could not visually distinguish "Claude wants permission for `rm`" from "the SwiftTerm process crashed." Splitting the semantics into two hues with the same L+C gives each its own meaning without escalating either.
4. **Breathing pulse as identity** — The product name is "Pulse." A single 2.6s breath animation that recurs on every live surface (dots, idle widget, loading shimmer) ties the brand to the interaction.
5. **Inter + JetBrains Mono** — Inter is the modern macOS-adjacent sans (close enough to SF Pro to feel native, distinct enough to feel like the app has identity). JetBrains Mono distinguishes terminal/code text from UI chrome at a glance, helping users parse paths and command previews.

## Consequences

### Required infrastructure
- `Theme/PulseTheme.swift` — enums for `PulseColor`, `PulseSpacing`, `PulseRadius`, `PulseFont`, `PulseMotion`
- `Theme/Color+OKLCH.swift` — OKLCH → sRGB conversion (Swift's `Color` is RGB; OKLCH must be transformed at build of static palette)
- `Theme/GlassPanel.swift` — ViewModifier composing `.ultraThinMaterial` + hairline overlay + layered shadow
- `Theme/BreathingPulse.swift` — ViewModifier with the 2.6s breath
- `Theme/PulseRing.swift` — expanding ring overlay for approval dots
- Fonts: register Inter + JetBrains Mono in Info.plist `UIAppFonts` (already shipped in design bundle — extract `.woff2` → `.ttf` or `.otf`)

### Migration surface
All views currently using `Color.red/blue/green/orange/.black` for status semantics must migrate to `PulseColor.idle/quiet/streaming/approval/error`. Specifically:
- `FloatingWindowManager.swift` — border color, panel background
- `ContentView.swift` — header tint, status dots
- `StatusDotView.swift` — `colorMapping`, pulse durations
- `ApprovalDetailView.swift` — red dot → amber dot, button colors
- `MenuBarMenuView.swift` — dynamic icon tint
- `OnboardingView.swift` — accent color
- Menu bar icon (`Agent_PulseApp.swift`) — color logic

### What this is NOT
- Not a logic refactor. State machine, prompt detection, JSONL ingestion, terminal lifecycle remain identical.
- Not a feature addition. No new surfaces beyond what exists (sidebar/activity column in Phase 5 is layout-only).
- Not light-mode first. Dark wins by design; light mode is an adaptation in Phase 6.

## Observability (CLAUDE.md Gate 3)

Pure-visual changes are observable through:
- **Logging**: `PulseLogger.debug("theme: applied \(token) to \(view)", category: .ui)` for first-paint of each refactored component during Phase 2.
- **Metrics**: `PulseMetrics.increment("approvalCardRender")`, `"breathingPulseStart"` — sanity-check the new components actually render where expected.
- **Tracing**: Existing `liveState` transitions are unchanged; their visual representation just maps to new tokens.

## See also

- [[2026-05-22-refactoring-decisions]] — Phase 2.1 introduced `StatusDotView` with the old palette being replaced here.
- [[007-approval-flow-incomplete]] — the approval flow now works (commit `6b37104`); this ADR redesigns its presentation.
