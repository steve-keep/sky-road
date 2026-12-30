# ADR-006: Strict Telemetry-to-Animation & Look-Dev Decoupling

**Status:** Proposed
**Date:** 2026-12-30
**Context:** core-rs owns physics, grade calculation, sensor telemetry; map-pipeline extracts DEM/spline geometry. Mixing visual animation state machines or look-dev parameters into those layers breaks separation of concerns.
**Decision:** core-rs emits pure immutable ride-state snapshots (`speed_mps`, `cadence_rpm`, `grade_pct`, `curvature`, `distance_m`). godot-app owns all look-dev presets, HUD styling, and AnimationTree blends/lean/FOV mapping.
**Consequences:**
- **Positive:** Clean testability of simulation and map crates; animation/look-dev tuning entirely inside Godot.
- **Negative:** Requires maintaining a clear telemetry contract between core-rs and godot-app.

---
