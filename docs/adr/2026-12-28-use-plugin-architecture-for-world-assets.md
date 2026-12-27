# Enforce a Plugin Architecture for World and Presentation Assets

## Context and Problem Statement

SolRide Mallorca aims to support endless visual and thematic customization—such as swapping Mediterranean Mallorca for a sci-fi biome or replacing road bikes with penny-farthings—without rewriting physics, route splines, or FTMS logic. Hardcoding materials, rigs, and audio inside route chunks or core scenes couples gameplay to specific art packs.

## Decision

Keep route `.bin` chunks limited to semantic geometry and metadata (ENU splines, grades, `surface_tag`, and prop sockets) and resolve all visual, audio, and UI assets through a plugin manifest and fallback loader.

- **Scope:** Plugin slots (`terrain`, `vehicle`, `atmosphere`, `props`, `audio`, `hud_theme`, and opt-in `physics_mod`), manifest metadata (`id`, `version`, `slot`, `priority`, `requires`, `sandbox_tier`), and deterministic fallback to `godot_app/plugins/mallorca_base/`.
- **Non-goals:** Runtime downloads, marketplace/storefront infrastructure, or arbitrary native code execution inside cosmetic `.pck` packs during MVP.
- **Fair-play boundary:** Runs using `physics_mod` or `VirtualDemo` telemetry are tagged separately so they cannot enter future competitive online leaderboards.

**Accepted tradeoff:** Upfront contract design and socket discipline across route chunks and scenes, traded for zero-core-change theming and clean Phase 2+ cosmetic/community expansion.

## Alternatives Considered

- **Bundled monolithic scenes per route:** Simpler initial wiring, but forces duplicating route data and engine code for every theme or vehicle variant.
- **Ad-hoc scene overrides without slot contracts:** Fast for one-off experiments, but causes missing-asset crashes and inconsistent shader/audio behavior across devices.

## More Information

- Related: Sprint 1 story `US-F01` (`godot_app/plugins/mallorca_base/`); HLD sections 1, 3.1, 5, and 7.
- Revisit if plugin shader/draw-call budgets repeatedly breach the 60 fps mobile thermal ceiling.
