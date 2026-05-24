# 010 — UI Redesign: Glass tokens, OKLCH state accents, breathing pulse

**Status**: ✅ Implemented (2026-05-23)
**Supersedes (cosmetic)**: 2026-05-22 refactor's Phase 2.1 component palette (StatusDotView red/blue/green)
**Source artifact**: `.knowledge/design/agent-pulse-redesign.html` (Claude design bundle, line 185 template / `<style>` block)

## Context

Pre-redesign Agent Pulse used a flat dark palette (`Color.black` floating window, hard `Color.red` / `Color.blue` / `Color.green` for status dots) with no shared token system. As surfaces multiplied (floating widget, approval card, terminal window, recent sessions, settings) the palette drifted, hardcoded values multiplied, and the urgency hierarchy collapsed — "needs approval" and "error" both rendered as red.

The redesign establishes a single token system inspired by macOS Tahoe glass materials, defines five sibling state accents in OKLCH so they read as peers (not warring intensities), and introduces a 2.6s breathing pulse as the connective visual language across every surface.

## Decision

Adopt the token system documented inline in the source artifact. Implement as Swift enums + ViewModifiers under `Agent Monitor/Agent Pulse/Theme/`. See [[design-system]] for the catalog of tokens and primitives that resulted.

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

### Surfaces, typography, motion

Captured in [[design-system]]. Three glass layers (`.glassPanel(.primary|.nested|.hoverWash)`), Inter + JetBrains Mono variable fonts, 2.6s breathing pulse, OKLCH-correct adaptive light mode.

## Rationale

1. **OKLCH siblings** — In RGB/HSL, putting amber next to mint next to red produces three competing primaries that all yell. OKLCH with constant L+C lets hue carry the *meaning* while perceived brightness stays uniform. The widget reads calm by default and only amber draws the eye.
2. **Glass over flat** — macOS Tahoe direction. Materials feel native, support layered hierarchy (panel → nested card → button) without competing fill colors, and let the desktop wallpaper bleed through enough to anchor the widget in the user's window stack.
3. **Amber for approval, red for error** — Pre-redesign, `Color.red` did double duty. Users could not visually distinguish "Claude wants permission for `rm`" from "the SwiftTerm process crashed." Splitting the semantics into two hues with the same L+C gives each its own meaning without escalating either.
4. **Breathing pulse as identity** — The product name is "Pulse." A single 2.6s breath animation that recurs on every live surface (dots, idle widget, loading shimmer) ties the brand to the interaction.
5. **Inter + JetBrains Mono** — Inter is the modern macOS-adjacent sans (close enough to SF Pro to feel native, distinct enough to feel like the app has identity). JetBrains Mono distinguishes terminal/code text from UI chrome at a glance, helping users parse paths and command previews.

## Implementation

Shipped in 7 commits on 2026-05-23, all on branch `feature/filter-terminal-sessions`:

| Phase | Scope | Commit |
|---|---|---|
| 1 | Foundations — `Theme/` directory (`Color+OKLCH`, `PulseTheme`, `GlassPanel`, `BreathingPulse`, `PulseRing`, `PulseButton`, `ThemePreviewView`). Zero visible changes. | `031c000` |
| 1 (fonts) | Inter v4.1 + JetBrains Mono v2.304 variable TTFs in `Resources/Fonts/` + `FontRegistrar` registers them at app launch. | `dcb22ec` |
| 2 | Shared components migrated — `StatusDotView`, `ToolIconView`, `CommandPreviewView`. Hand-rolled halo replaced with `.breathing()` + `PulseRing`. Tool palette switched to OKLCH siblings at L≈0.67. | `bca5212` |
| 3 | Floating widget — `.glassPanel(.primary)` + amber border overlay + breathing waveform icon. `AgentOverlayRow` hover wash. `VisualEffectBlur` deleted (`.ultraThinMaterial` in glassPanel covers it). | `682f288` |
| 4 | Approval cards — both `ApprovalDetailView` and `CompactApprovalCard` on tokens + nested glass + dynamic `PulseButton` option buttons + keyboard nav (↑/↓/Enter/Esc) + VoiceOver labels. | `4a79489` |
| 5a | Main window token migration — `ContentView` + sub-views, `TerminalTabBar` (mono tab text, mint underline on active), `TerminalWindowView` (empty state), `OnboardingView` (mint hero with `.breathing()`), `MenuBarMenuView`. | `7f9881a` |
| 6 | Polish — `Color.adaptive(light:dark:)` helper, light-mode flipping for text + glass + hairlines (accents stay dark-tuned, they should pop on either bg), VoiceOver labels on approval option buttons. | `591736f` |
| follow-up | Wire `ContentView` as a Dashboard `WindowGroup` (was dead code — only in its own `#Preview`). `⌘D` shortcut + menu bar item. Recovers Phase 5a work + revives `ApprovalDetailView` via `.sheet`. | `c33d138` |

### Deferred (not shipped in this batch)

- **Phase 5b** — 3-column NSSplitView for `TerminalWindowView` (sessions sidebar / terminal / activity timeline). Requires adding an event log to `ClaudeLogMonitor` (no chronological event stream today). Substantial rearchitecture; better as its own body of work when requested.
- Floating widget density tuning (6+ agents → 2-column grid, 8+ → scrollable).
- Idle widget breathing border (only the header icon breathes today).
- Explicit `.transition()` on state-machine changes (`liveState` reactivity carries the visual change via `.animation()` but no bespoke transitions).
- `accessibilityIncreaseContrast` support.
- Light-mode accent tuning (accents kept at L≈0.78 in both modes; may need L≈0.55 variants if light mode becomes the primary usage).

### Verification status

- Build clean on macOS arm64 (Tahoe 25.5.0) for every commit.
- Visual + interaction verification by the user is pending — the redesign has not yet been validated in the running app at the time of this status update.

## Consequences

### Required infrastructure (done)
- `Theme/PulseTheme.swift` — enums for `PulseColor`, `PulseSpacing`, `PulseRadius`, `PulseFont`, `PulseMotion`.
- `Theme/Color+OKLCH.swift` — OKLCH → sRGB conversion + `Color.adaptive(light:dark:)` helper.
- `Theme/GlassPanel.swift` — ViewModifier composing `.ultraThinMaterial` + tint + top highlight + hairline + layered shadow.
- `Theme/BreathingPulse.swift` — `.breathing()` modifier (2.6s).
- `Theme/PulseRing.swift` — expanding-halo overlay for approval dots.
- `Theme/PulseButton.swift` — ButtonStyle with .primary / .secondary / .ghost variants.
- `Theme/FontRegistrar.swift` — Bundle font registration.
- Inter + JetBrains Mono variable TTFs in `Resources/Fonts/`.

### Migration surface (done)
Every view that previously used `Color.red/blue/green/orange/.black` for status semantics has migrated to `PulseColor.idle/quiet/streaming/approval/error`. See the commits above for the per-file scope.

### What this is NOT
- Not a logic refactor. State machine, prompt detection, JSONL ingestion, terminal lifecycle remain identical.
- Not a feature addition. The Dashboard window in commit `c33d138` re-wires existing-but-dead code, doesn't add new functionality.
- Not light-mode first. Dark wins by design; light mode is an adaptation that may need accent tuning.

## Observability (CLAUDE.md Gate 3)

Pure-visual changes are observable through:
- **Logging**: `FontRegistrar.registerBundledFonts()` emits `Registered N bundled font file(s)` at `info` level (category: `.ui`) — searchable in Console.app filtering "Pulse" to confirm Inter + JetBrains Mono actually loaded.
- **Existing tracing**: `liveState` transitions are unchanged; their visual representation just maps to new tokens. No additional metrics added for the visual layer.

## See also

- [[design-system]] — token catalog and primitive APIs (the doc you reach for when wiring a new view).
- [[ui-views]] — surface-by-surface description in shipped form.
- [[2026-05-22-refactoring-decisions]] — Phase 2.1 introduced `StatusDotView` with the old palette being replaced here.
- [[007-approval-flow-incomplete]] — the approval flow now works (commit `6b37104`); this ADR redesigns its presentation.
