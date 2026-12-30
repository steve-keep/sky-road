# AGENTS.md

Instructions for AI agents working in this repository.

## Docs map

- `docs/prd.md` — Product Requirements Document: scope, goals, requirements, open questions.
- `docs/hld.md` — High-Level Design: components, data flow, interfaces, trade-offs.
- `docs/design-system.md` — SolRide 10-Foot Design Language System (DLS v3 — Sunset Glassmorphism): TV-safe color tokens, typography, spacing, focus graph, and component specs; implemented as `godot_app/themes/solride_tv_10ft.tres`, `godot_app/shaders/*.gdshader`, and `godot_app/scripts/design_tokens.gd`.
- `docs/adr/README.md` — index of Architecture Decision Records; decisions live in
  `docs/adr/YYYY-MM-DD-verb-phrase.md`.

## Working rules

- Read `docs/prd.md` and `docs/hld.md` before proposing changes that affect scope,
  architecture, or data flow.
- Record significant architectural decisions as new ADRs in `docs/adr/`, using the
  naming conventions in `docs/adr/README.md` (`YYYY-MM-DD-verb-phrase.md`), and update that index.
- Never rewrite an accepted ADR to change a decision; add a new ADR that supersedes it.
- Keep placeholders honest: mark unfinished sections as TODOs instead of inventing
  requirements or design details.
- When scope, architecture, or a durable decision changes, update the affected document
  in the same change.
- Do not commit or push unless the user asks for it.
- Prefer `moon run <project>:<task>` (e.g., `moon run :check`, `moon run core-rs:check`, `moon run android-ble:check`, `moon run godot-app:validate-assets`) when running checks instead of invoking nested `cargo`/`./gradlew` commands directly, unless `moon` is unavailable on the host.

## Current state

Project scaffold with README, PRD, HLD, AGENTS.md, `moon` workspace config (`.moon/` + per-project `moon.yml` using `system` toolchains), Sprint 1 (`US-F01`–`US-F08`), Sprint 2 (`US-M01`–`US-M07`), and Sprint 2b (`US-M08`–`US-M12`) user stories under `stories/`, the design system at `docs/design-system.md` (DLS v3), and 10 accepted Architecture Decision Records under `docs/adr/`.
