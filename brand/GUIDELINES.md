# Agent Pulse — Brand kit

> A small, opinionated kit. The mark is the source of truth; everything else
> is derived. If anything looks off in production, regenerate from the canonical
> mark SVGs in `brand/mark/`.

## The mark

A bezier-smoothed pulse wave with a faint **echo** trailing below it and a
solid **core** at the centre. The echo signals inference — the half-formed
thought behind every answered prompt. The core is the agent itself, breathing.

* Canonical viewBox: `0 0 100 100`.
* Stroke widths (in viewBox units): main wave `4.5`, echo wave `3.4`,
  core circle radius `4`.
* Echo opacity: `0.32` on light, `0.42` on dark.

### Variants
| File | When to use |
|---|---|
| `mark/agent-pulse-mark-light.svg` | Primary mark on white / paper backgrounds. |
| `mark/agent-pulse-mark-dark.svg` | Primary mark on dark surfaces. |
| `mark/agent-pulse-mark-ink.svg` | One-colour ink (print, embossing, monochrome merch). |
| `mark/agent-pulse-mark-paper.svg` | One-colour reversed (light mark on dark). |
| `mark/agent-pulse-mark-compact.svg` | Below 24 px — echo is dropped to preserve legibility. |

## Color

| Token | Value | Use |
|---|---|---|
| `brand/mint` (light bg) | `oklch(0.62 0.18 165)` · `#1F9F7A` | Mark on light surfaces, all "streaming" states in the app |
| `brand/mint` (dark bg) | `oklch(0.78 0.16 165)` · `#5FE0B5` | Mark on dark surfaces, all "streaming" states |
| `brand/ink` | `#14161C` | Primary text, monochrome mark |
| `brand/paper` | `#F5F3EE` | Reversed mark, primary text on dark |
| `brand/desk-bg` | radial `#2C3654 → #070A12` | App icon background |

Approval / urgent state stays **amber** (`oklch(0.82 0.16 75)`) as documented in
the app token sheet. Never tint the mark with amber — amber is exclusively a
state colour.

## Typography

* **Inter** — UI, wordmark, marketing.
  Weights: 400, 500, 600, 700, 800.
* **JetBrains Mono** — taglines, terminal, monospaced labels.
  Weight: 500.

The wordmark uses **Inter 700 / -0.8 letter-spacing** at all sizes.
The official tagline is **EVERY THOUGHT, ECHOED**, set in JetBrains Mono 500
with letter-spacing 2–3 (proportional to weight).

## Clear space

Reserve a margin of **`0.25 × mark height`** around the mark on every side.
Never crop below the outer extents of the echo wave.

## Don'ts

1. Don't recolour the core dot. The core is always the brand mint — its
   colour shift would conflict with the app's "approval" amber.
2. Don't outline the wave. It's a stroke, not a filled shape.
3. Don't stack a second echo. One echo. That's the point.
4. Don't rotate the mark. The pulse runs left-to-right; rotated, it
   loses its read.
5. Don't put the mark on a busy photo without the squircle backplate.

## App icon

* macOS Tahoe squircle, 1024 × 1024.
* 20% interior padding (the mark lives within `0.6 × 0.6` of the icon area).
* Background is a top-lit radial from indigo to near-black; do not flatten.
* The dark variant (`agent-pulse-app-icon-1024.svg`) is the default.
  The light variant is provided for marketing only — macOS dock never uses it.

## Menu-bar template

`agent-pulse-menu-bar-Template.svg` is a true macOS **template image**
(pure black with alpha). macOS will recolour it for light / dark mode
automatically. Drop it into Xcode's Asset Catalog with the suffix
`Template` and tick the "Template Image" option.

When the app is in **approval** state, swap in
`agent-pulse-menu-bar-with-echo-Template.svg` — the echo is the cue that
the agent is reasoning about something.

## Motion

The mark may animate. Two canonical motions:

* **Breathing** — the core scales 0.96 → 1.04, opacity 0.55 → 1.0, over
  2.6 s with `cubic-bezier(.2,.7,.2,1)`. Idle / streaming.
* **Echo** — when responding to a prompt, the echo wave is redrawn 60–80 ms
  behind the main wave. One pass per response. Never loops.

Approval state is the only context allowed to pulse below 1.5 s.

## File reference

| Path | Format | Notes |
|---|---|---|
| `mark/*.svg` | SVG | Source of truth. All other assets derive from these. |
| `app-icon/agent-pulse-app-icon-1024.svg` | SVG | Default macOS icon. Export PNG at 16/32/64/128/256/512/1024 + @2x for Asset Catalog. |
| `app-icon/agent-pulse-app-icon-1024-light.svg` | SVG | Light variant. Marketing only. |
| `menu-bar/agent-pulse-menu-bar-Template.svg` | SVG | macOS menu-bar at 1×. |
| `menu-bar/agent-pulse-menu-bar-Template@2x.svg` | SVG | macOS menu-bar at 2×. |
| `menu-bar/agent-pulse-menu-bar-with-echo-Template.svg` | SVG | Approval-state variant. |
| `web/favicon-32.svg` / `favicon-16.svg` | SVG | Site favicons. |
| `web/og-image.svg` | SVG | OpenGraph 1200×630. Rasterise to PNG for upload. |
| `social/avatar-1024.svg` | SVG | Square social avatar. |
| `social/avatar-circle-1024.svg` | SVG | Pre-cropped circle (for platforms that mask square). |
| `wordmark/*-horizontal-*.svg` | SVG | Wordmark, mark on the left. Light + dark. |
| `wordmark/*-stacked-*.svg` | SVG | Wordmark, mark on top. Light + dark. |
| `code/AgentPulseMark.swift` | Swift | Drop-in SwiftUI view; vector path baked in. |
| `code/agent-pulse-mark.html` | HTML | Inline SVG snippet for the website. |

## Rasterising for Asset Catalog

```bash
# from the project root
for size in 16 32 64 128 256 512 1024; do
  rsvg-convert -w $size -h $size brand/app-icon/agent-pulse-app-icon-1024.svg \
    -o icon-$size.png
  rsvg-convert -w $((size*2)) -h $((size*2)) brand/app-icon/agent-pulse-app-icon-1024.svg \
    -o icon-$size@2x.png
done
```

Or use `magick`:

```bash
magick brand/app-icon/agent-pulse-app-icon-1024.svg -resize 256x256 icon-256.png
```

The menu-bar template should remain SVG — Xcode 15+ supports vector
templates natively.

— v3 · D2 Echo · 2026-05-24
