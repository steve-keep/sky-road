# ADR 2: Adopt a 10-Foot TV-First Design System (`solride_tv_10ft.tres`)

**Suggested filename:** `docs/adr/2026-12-29-adopt-10-foot-tv-first-design-system.md`

## Context and Problem Statement

SolRide Mallorca targets both mobile/tablet touchscreens and living-room TVs navigated strictly via D-pad or TV remote. Without a shared token set and safe-area standard before building the Game Menu screens, individual scenes drift into inconsistent padding, low-contrast text, thin fonts that shimmer on TVs, and broken focus graphs. Additionally, the plugin architecture requires a stable `hud_theme` contract.

## Decision

Standardize all Sprint 2+ UI scenes on a lightweight Design Language System documented in `docs/design-system.md` and implemented as a single Godot theme (`godot_app/themes/solride_tv_10ft.tres`), adapting Google TV / Android TV Material guidelines:

- **Scope:** 5% TV overscan safe-area margins (`AppShell`), semantic near-black OLED-safe color tokens, WCAG AA contrast (`>= 4.5:1` text, `>= 3:1` focus rings), `tabular-nums` for all numeric stats, no thin (`100–300`) font weights, non-color signaling pairings, and explicit D-pad focus graphs with `3px` focus rings + subtle `1.04x` scale.
- **Non-goals:** Maintaining a heavy enterprise Figma component library or adopting a media-streaming persistent left navigation rail on the zero-login Home Hub.

**Accepted tradeoff:** Slightly more upfront theme and focus-graph setup during Sprint 2, in exchange for cohesive TV readability, accessibility compliance, and a clean `hud_theme` plugin boundary for future themes.

## Alternatives Considered

- **Ad-hoc per-scene Godot style overrides:** Faster for a single prototype scene, but produces inconsistent focus behavior and contrast regressions across `TrainerPairingModal`, `PauseMenuModal`, and `RideSummaryCard`.
- **Direct port of Jetpack Compose for TV:** Not applicable inside Godot's Control-node UI system.

## More Information

- Related: Sprint 2 stories `US-M01`, `US-M02`, `US-M04`; `docs/design-system.md`.
- Revisit if a future community `hud_theme` plugin requires additional semantic token slots.
