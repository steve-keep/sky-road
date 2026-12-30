# ADR-002: Reference-Anchored Look-Dev & PR Parity Gate

**Status:** Proposed
**Date:** 2026-12-30
**Context:** Shaders, lighting presets, and WorldEnvironment edits can silently regress the coastal aesthetic across PRs without breaking compilation or unit tests.
**Decision:** Maintain a repository `lookdev/` reference pack (approved target screenshot, palette swatches, and shared WorldEnvironment/shader `.tres` presets) and require a Style Parity / Drift Check (side-by-side Coastal Intro Loop start-camera capture + FPS check) on PRs that modify rendering, foliage, props, or HUD.
**Consequences:**
- **Positive:** Catches value/palette drift early and keeps tuning centralized in reusable resources instead of GDScript magic numbers.
- **Negative:** Adds a brief screenshot capture step to visual PR reviews.

---
