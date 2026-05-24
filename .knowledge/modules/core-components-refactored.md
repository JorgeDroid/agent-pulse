---
module: core-components-v1.2-historical
updated: 2026-05-23
files: []
---

# Core Components — v1.2 Refactor Snapshot (HISTORICAL)

> **This module is a historical snapshot of the 2026-05-22 v1.2 component refactor.** The UI palette and component descriptions here are pre-redesign and no longer match the codebase. Two of the three components named here (`StatusDotView`, `ToolIconView`, `CommandPreviewView`) were re-touched by the 2026-05-23 holistic redesign and migrated to the design token system.
>
> For current state see:
> - [[core-components]] — data layer, state managers, terminal lifecycle, prompt detector
> - [[ui-views]] — surface-by-surface UI documentation in shipped form
> - [[design-system]] — token catalog (`PulseColor` / `PulseFont` / `PulseSpacing` / etc.) and primitive APIs
> - [[010-ui-redesign-glass-tokens]] — ADR for the redesign with full commit list

## What was in v1.2 (frozen snapshot)

### StatusDotView (Phase 2.1 of the 2026-05-22 refactor)
- Animated status indicator with green / blue / red palette
- 1.0s pulse for active, 0.6s urgent pulse for approval
- Hand-rolled ZStack of expanding halo + middle glow + core dot

→ Replaced 2026-05-23 by token-based mint / slate / amber with `.breathing()` + `PulseRing` overlay (see commit `bca5212`).

### ToolIconView (Phase 2.1)
- Per-tool RGB color literals (Bash blue, Edit orange, Read green, etc.)
- 20×20 chip with cornerRadius=4

→ Replaced 2026-05-23 by OKLCH-sibling tints at L≈0.67 (see commit `bca5212`).

### CommandPreviewView (Phase 2.1)
- Black background + green monospace text + blue copy button

→ Replaced 2026-05-23 by `PulseColor.glass2` + `PulseFont.code` + tokens (see commit `bca5212`).

### Other items in v1.2
- `JSONLModels.swift` (AnyCodable) — unchanged, still current
- `StateManager` actor — unchanged, still current
- `Constants.swift` — partially superseded by `PulseSpacing`/`PulseRadius` tokens but UI dimensions still in use
- Observability infra (`PulseLogger`/`PulseMetrics`/`PulseTrace`) — unchanged, still current

See [[core-components]] for the canonical post-redesign state of all of the above.
