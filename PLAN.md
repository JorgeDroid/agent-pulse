# Agent Pulse — Holistic UI Redesign

Implements the design system in [[010-ui-redesign-glass-tokens]] across all surfaces. Source artifact: `agent-pulse-design.html` (Claude design bundle).

**Direction**: Glassy macOS Tahoe, dark-first. OKLCH sibling state accents. Breathing pulse as connective visual language. Amber for approval, red only for errors.

**Layout-stable**: every existing surface keeps its structure and behavior. Only the visual layer changes.

---

## Status (2026-05-23)

Approval flow end-to-end is **shipped** (commit `6b37104`). The previous PLAN.md tracked that work; it's now complete.

The holistic UI redesign below is **shipped** as of 2026-05-23 — all six phases that affect visible surfaces.

| Phase | Status | Task # | Commit |
|---|---|---|---|
| 1 — Foundations (tokens + primitives) | ✅ Done | #13 | `031c000` + `dcb22ec` |
| 2 — Refactor shared components | ✅ Done | #14 | `bca5212` |
| 3 — Floating widget | ✅ Done | #15 | `682f288` |
| 4 — Approval card | ✅ Done | #16 | `4a79489` |
| 5a — Main window token migration | ✅ Done | #17 | `7f9881a` |
| 5b — 3-column NSSplitView + ActivityTimelineView | ⏳ Deferred | — | — |
| 6 — Polish (light mode, motion, a11y) | ✅ Done | #18 | `591736f` |

Phase 5b was split out as a separately-scoped rearchitecture — the original plan recommended a 3-column main window with an activity timeline, but that's additive (not load-bearing for the visual identity shift) and is better landed as its own body of work when requested.

---

## Observability (CLAUDE.md Gate 3)

Pure-visual changes — observability is light but explicit:

- **Logging**:
  - `PulseLogger.debug("theme.applied", category: .ui)` once per refactored view on first paint (Phase 2 only — strip after sign-off).
  - `PulseLogger.warning("theme.fallback", category: .ui)` if `accessibilityReduceTransparency` forces solid-fill fallback.
- **Metrics**:
  - `PulseMetrics.increment("ui.glassPanelRender")` — sanity-check the new components mount where expected.
  - `PulseMetrics.increment("ui.breathingPulseStart")` — confirms `.breathing()` modifier is applied.
  - `PulseMetrics.increment("ui.approvalCardKbdNav")` — count keyboard-nav uses (Phase 4 acceptance signal).
- **Tracing**: state machine (`liveState`, `agent.status`) is unchanged. Existing traces continue to fire; they just project to new tokens.

---

## Phase 1 — Foundations (tokens + primitives)

**Goal**: All design tokens available as Swift APIs. Reusable view modifiers for glass + breathing + ring. Zero visible UI changes.

### Files to create

```
Agent Monitor/Agent Pulse/Theme/
├── PulseTheme.swift          # enums: PulseColor, PulseSpacing, PulseRadius, PulseFont, PulseMotion
├── Color+OKLCH.swift          # OKLCH → sRGB conversion
├── GlassPanel.swift           # ViewModifier — .glassPanel(level: .primary | .nested | .hoverWash)
├── BreathingPulse.swift       # ViewModifier — .breathing() (2.6s, 0.55→1.0, 0.96→1.04)
├── PulseRing.swift            # Overlay view — expanding halo for needsApproval
└── PulseButton.swift          # ButtonStyle — .primary | .secondary | .ghost
```

### Tasks

1. **Register fonts**
   - Extract Inter (woff2) + JetBrains Mono (woff2) from the design bundle's font UUIDs.
   - Convert to `.ttf` or `.otf` (woff2 is not supported by macOS font registration).
   - Add to `Agent Monitor/Resources/Fonts/`.
   - Register in `Info.plist` under `ATSApplicationFontsPath` (point to `Fonts/` subdirectory) — preferred over per-file `UIAppFonts` for macOS.
2. **Implement `Color+OKLCH.swift`**
   - Static function `Color.oklch(l: Double, c: Double, h: Double, alpha: Double = 1.0) -> Color`
   - Reference: CSS Color Module Level 4 OKLCH → linear sRGB algorithm (oklab intermediate). Verify output by spot-checking against `oklch(0.62 0.018 260)` in Safari devtools.
3. **Implement `PulseTheme.swift`**
   - `enum PulseColor`: `.idle .quiet .streaming .approval .error` + `.text .text2 .text3 .text4 .hairline .divider` — each returns a `Color` from the OKLCH helper.
   - `enum PulseSpacing { case s1 (4) ... s7 (48) }`
   - `enum PulseRadius { case sm (6), md (10), lg (14), xl (20), window (12), pill (999) }`
   - `enum PulseFont`: `.display .h1 .h2 .body .small .meta .code` — each returns a `Font` with the right family + size + weight + leading.
   - `enum PulseMotion`: `.dur(fast/default/slow)`, `.ease(default/snap)` returning `Animation`.
4. **Implement `GlassPanel.swift`**
   - `extension View { func glassPanel(level: GlassLevel = .primary) -> some View }`
   - `enum GlassLevel { case primary, nested, hoverWash }`
   - Implementation: `.background(.ultraThinMaterial)` + `.overlay(RoundedRectangle.stroke(PulseColor.hairline, lineWidth: 0.5))` + layered shadow matching `--ap-shadow-panel`.
   - Fallback: if `accessibilityReduceTransparency` → solid `Color(.windowBackgroundColor)` opaque.
5. **Implement `BreathingPulse.swift`**
   - `extension View { func breathing(active: Bool = true) -> some View }`
   - `.scaleEffect` + `.opacity` animated `.easeInOut(duration: 2.6).repeatForever(autoreverses: true)`.
   - When `accessibilityReduceMotion` is on, no-op.
6. **Implement `PulseRing.swift`**
   - Expanding ring overlay (0.6→2.4 scale, 0.55→0 opacity, 2.6s).
   - For use under a status dot when `needsApproval`.
7. **Implement `PulseButton.swift`**
   - SwiftUI `ButtonStyle` with three variants.
   - `.primary`: filled with `PulseColor.streaming` tint, white text.
   - `.secondary`: glass-3 fill, primary text.
   - `.ghost`: transparent, hover wash on hover.
   - All variants: PulseRadius.md, PulseSpacing.s3 padding, PulseFont.body, focused-state ring in `PulseColor.streaming`.

### Verification
- Swift build clean.
- Create a `ThemePreviewView` (DEBUG-only) showing every color/font/spacing/button variant. Eyeball-match against the design HTML opened in a browser side-by-side.
- All existing views still build and look identical (no migration yet).

### Commits
- `theme: add OKLCH helper + PulseTheme tokens`
- `theme: add GlassPanel, BreathingPulse, PulseRing, PulseButton modifiers`
- `theme: register Inter + JetBrains Mono fonts`

---

## Phase 2 — Refactor shared components

**Goal**: All shared components consume `PulseTheme`. Add `PulseButton` to the design system. No new behavior.

### Files touched

- `StatusDotView.swift` — color map: `.idle → .idle`, `.active → .streaming`, `.needsApproval → .approval`. Replace hand-rolled pulse with `.breathing()`. Add `PulseRing` overlay when `.needsApproval`.
- `ToolIconView.swift` — keep per-tool color logic but map to PulseColor where possible (paths use `.streaming` mint, code uses `.text`, etc.).
- `CommandPreviewView.swift` — replace hardcoded green/black with `PulseColor.text` + `PulseColor` neutrals; use `PulseFont.code` for command text.
- New: `Agent Monitor/Agent Pulse/Components/PulseButton.swift` — already created in Phase 1; this phase wires it to its first consumers (none yet, but a `ButtonPreview` test).

### Verification
- Existing snapshot/unit tests still pass.
- Manual: open the app, status dots animate correctly, approval card preview reads cleanly.
- `liveState` transitions still fire (verify NSLog tail).

### Commits
- `theme: migrate StatusDotView to PulseTheme + breathing`
- `theme: migrate ToolIconView color palette`
- `theme: migrate CommandPreviewView typography`

---

## Phase 3 — Floating widget redesign

**Goal**: Floating widget reads as the canonical example of the new design system. Glass panel, amber-for-approval, breathing idle.

### Files touched

- `FloatingWindowManager.swift` — `FloatingAgentView`: outer `.glassPanel(.primary)`, border modulates between `PulseColor.hairline` (idle) and `PulseColor.approval` (when approval selected — replaces existing red).
- `AgentOverlayRow` (in same file) — row hover uses `.glassPanel(.hoverWash)`.
- `FloatingPanel.swift` — NSPanel configuration: `.titleBarStyle = .none`, transparent background (so SwiftUI's glass shows through), `.isMovableByWindowBackground = true`.

### Density tuning
- 1–5 agents: existing vertical stack.
- 6+ agents: switch to 2-column auto-fit grid (widget grows to ~440pt wide). Constant: `Constants.UI.floatingWidgetWideAgentThreshold = 6`.
- 8+ agents: list becomes scrollable inside fixed panel height. Constant: `Constants.UI.floatingWidgetMaxAgentsBeforeScroll = 8`.

### Verification
- Open the widget with 1, 3, 6, 12 simulated agents (use `SimulatorManager` test mode).
- Trigger an approval, confirm border turns amber (not red).
- Idle widget — confirm subtle breathing on the title accent dot (not full widget — that'd be distracting).
- Drag widget around the screen — glass should track the desktop content beneath it.

### Commits
- `floating: glass panel + amber-for-approval`
- `floating: 2-column grid for 6+ agents, scrollable for 8+`

---

## Phase 4 — Approval card redesign

**Goal**: Approval is the highest-stakes interaction. Card reads cleanly, options are unambiguous, keyboard works.

### Files touched

- `ApprovalDetailView.swift` (full-window modal) — nested `.glassPanel(.nested)`. Question in `PulseFont.h1`. Tool badge uses `PulseColor.approval` (replaces orange).
- `CompactApprovalCard` (inside `FloatingAgentView`) — same treatment, smaller spacing.
- Both — option buttons:
  - Default option (the one with `❯` marker in the prompt): `PulseButton(.primary)`.
  - Other options: `PulseButton(.secondary)`.
  - Option labels in `PulseFont.body`, descriptions (when present, e.g. "Yes, and don't ask again for: …") below in `PulseFont.small` + secondary text color.
  - Keyboard: `.focusable()` chain, `.onKeyPress(.upArrow)` / `.onKeyPress(.downArrow)` to cycle, `.onKeyPress(.return)` to submit, `.onKeyPress(.escape)` to dismiss.

### Acceptance
- Variants render correctly: 2 options (no description), 3+ options (with descriptions), 4+ options (multi-line descriptions wrap properly).
- Esc/Enter/Arrow keys work without mouse.
- Sending an option via button click and via Enter both call `logMonitor.sendApprovalOption` identically.

### Verification
- Manually trigger each prompt shape (Bash approval, Edit approval, AskUserQuestion with custom options).
- Confirm `ui.approvalCardKbdNav` metric increments on keyboard use.

### Commits
- `approval: nested glass + amber tint + typography pass`
- `approval: keyboard navigation (arrows + enter + esc)`

---

## Phase 5 — Main app window redesign

**Goal**: Main window matches widget visual language. 3-column layout matches the design's full-screen frame.

### Files touched

- `ContentView.swift` — convert to NSSplitView (3 panes): sessions sidebar, terminal center, activity timeline right. Default split: 240 / flex / 280.
- `TerminalTabBar.swift` — tab text → `PulseFont.meta` (mono). Active tab underline → `PulseColor.streaming`.
- `TerminalWindowView.swift` — sidebar uses `.glassPanel(.primary)`. Terminal area keeps `Color.black` background (terminal needs to be opaque).
- New: `ActivityTimelineView.swift` — right column showing event stream: tool calls, file edits, approvals. Read-only.

### Empty / setup states
- `EmptyStateView.swift` — adopt the OnboardingView visual treatment (already glass-friendly).
- Add: `NoPermissionView.swift`, `SetupView.swift` — share the same hero icon / glass card pattern.

### Verification
- Resize main window → sidebar/terminal/activity all reflow.
- Test mode banner integrates with glass header (no awkward overlap).
- Activity timeline updates live as the terminal produces output (subscribes to `liveState`).

### Commits
- `main: 3-column NSSplitView (sessions / terminal / activity)`
- `main: ActivityTimelineView`
- `main: empty / no-permission / setup states unified visual`

---

## Phase 6 — Polish (light mode, motion, a11y)

**Goal**: Adapt for light mode, respect accessibility settings, polish state-transition motion.

### Light mode
- Add `PulseColor.adaptiveBackground` etc. that branch on `colorScheme`.
- Light mode OKLCH accents: L=0.45, same C and H. Verify perceptual parity dark↔light.
- Glass panels in light mode: lighter base, same alpha layering.

### Motion polish
- Transitions between `liveState` values (.startup → .streaming → .quiet → .needsApproval) should animate dot color/scale changes with `PulseMotion.ease(.default)` over 220ms.
- Approval card insert: `.transition(.scale.combined(with: .opacity))` with `PulseMotion.ease(.snap)`.

### Accessibility
- `accessibilityReduceMotion` → disable `.breathing()`, `PulseRing`, all state transitions. Use instantaneous color change.
- `accessibilityReduceTransparency` → glass panels become opaque `Color(.windowBackgroundColor)`.
- `accessibilityIncreaseContrast` → text colors shift to `.text` (highest contrast tier only).
- VoiceOver: approval options each get a meaningful `.accessibilityLabel("Option \(n): \(label). \(description)")` and `.accessibilityAddTraits(.isButton)`.

### Commits
- `theme: light mode adaptation`
- `polish: state-transition motion`
- `a11y: reduceMotion / reduceTransparency / VoiceOver labels`

---

## Files touched (full inventory)

```
NEW
  Agent Monitor/Agent Pulse/Theme/PulseTheme.swift
  Agent Monitor/Agent Pulse/Theme/Color+OKLCH.swift
  Agent Monitor/Agent Pulse/Theme/GlassPanel.swift
  Agent Monitor/Agent Pulse/Theme/BreathingPulse.swift
  Agent Monitor/Agent Pulse/Theme/PulseRing.swift
  Agent Monitor/Agent Pulse/Theme/PulseButton.swift
  Agent Monitor/Agent Pulse/Theme/ThemePreviewView.swift   (DEBUG only)
  Agent Monitor/Agent Pulse/ActivityTimelineView.swift     (Phase 5)
  Agent Monitor/Agent Pulse/Resources/Fonts/Inter*.ttf
  Agent Monitor/Agent Pulse/Resources/Fonts/JetBrainsMono*.ttf

MODIFIED
  Agent Monitor/Agent Pulse/StatusDotView.swift
  Agent Monitor/Agent Pulse/ToolIconView.swift
  Agent Monitor/Agent Pulse/CommandPreviewView.swift
  Agent Monitor/Agent Pulse/FloatingWindowManager.swift
  Agent Monitor/Agent Pulse/FloatingPanel.swift
  Agent Monitor/Agent Pulse/ApprovalDetailView.swift
  Agent Monitor/Agent Pulse/ContentView.swift
  Agent Monitor/Agent Pulse/TerminalTabBar.swift
  Agent Monitor/Agent Pulse/TerminalWindowView.swift
  Agent Monitor/Agent Pulse/MenuBarMenuView.swift
  Agent Monitor/Agent Pulse/Agent_PulseApp.swift           (menu bar icon tint)
  Agent Monitor/Agent Pulse/OnboardingView.swift
  Agent Monitor/Agent Pulse/EmptyStateView.swift
  Agent Monitor/Agent Pulse/Constants.swift                (UI thresholds)
  Info.plist                                                (font registration)

UNCHANGED (logic untouched)
  Agent Monitor/Agent Pulse/ClaudeLogMonitor.swift
  Agent Monitor/Agent Pulse/TerminalLauncher.swift
  Agent Monitor/Agent Pulse/PulseProcessTerminalView.swift
  Agent Monitor/Agent Pulse/TerminalPromptDetector.swift
  All Hooks/state machine/parser code
```

---

## Risks & mitigations

| Risk | Mitigation |
|---|---|
| OKLCH→sRGB conversion off by a perceivable amount | Spot-check 5 sample colors against Safari devtools rendering of the same OKLCH values. Use the Color CSS Module Level 4 reference algorithm verbatim — no shortcuts. |
| Glass panels feel "samey" / hard to distinguish hierarchy | Two layers of glass (primary / nested) + hairline borders. If still flat, increase nested panel alpha by 10%. |
| Breathing pulse becomes annoying / distracting | Apply sparingly — only to streaming status dots and idle widget accent. NEVER to large surfaces, text, or the approval card itself. Respect reduceMotion in Phase 6. |
| Amber for approval is too subtle vs. red | If user testing shows misses, add a brighter `PulseColor.approvalStrong` (higher C) and use it on the border + dot when an approval has been pending > 30 seconds. Defer to post-launch. |
| Font loading races first paint | Use `.onAppear { _ = Font(...) }` warm-up on root view, or accept brief Inter fallback to system. macOS handles this gracefully. |
| Light mode looks like a half-baked dark adaptation | Defer light mode entirely until Phase 6, with explicit re-mocking. Don't ship partial light support before then. |
| `ultraThinMaterial` looks different on Tahoe vs older macOS | Min macOS already 14+. Test on the user's actual machine (Tahoe 25.5). If older targets matter later, add fallback. |

---

## Order of execution

1. Land Phase 1 fully (no UI changes — safe to merge to main).
2. Land Phase 2 (shared components migrate — visible but minor change).
3. Phases 3, 4, 5 can land independently or in parallel. Recommended order: 4 (approval card — highest-stakes) → 3 (widget — most-seen surface) → 5 (main window — biggest layout change).
4. Phase 6 last — light mode + a11y polish after all surfaces are stable.

Each phase ends with a build-green verification + manual smoke test of the affected surfaces before committing.

---

## Acceptance criteria (overall)

- All status semantics across the app use `PulseColor` tokens — zero `Color.red/blue/green/orange` literals remain except in tests.
- All padding/spacing/radius values use `PulseSpacing` / `PulseRadius` — zero ad-hoc integers in views.
- Floating widget reads as glass on top of desktop content (verifiable by dragging it over a colored window).
- Approval card supports keyboard nav and renders correctly for 2, 3, 4+ option shapes.
- `accessibilityReduceMotion` and `accessibilityReduceTransparency` are honored.
- Build clean, unit tests pass, manual smoke test of approval flow still works end-to-end (regression check on commit `6b37104`'s functionality).
