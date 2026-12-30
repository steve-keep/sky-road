# ADR-004: GPU-Instanced Procedural Scatter (`MultiMeshInstance3D`)

**Status:** Proposed
**Date:** 2026-12-30
**Context:** Placing thousands of olive trees, grass tufts, poppies, and rocks as individual Node3D scenes will exceed draw-call and CPU culling budgets on mobile/Apple TV devices.
**Decision:** All repetitive roadside foliage, rocks, and props must be spawned via deterministic, sector-seeded `MultiMeshInstance3D` batches generated at sector load time using terrain slope/elevation/road-clearance masks. Only unique hero landmarks may be individual scenes.
**Consequences:**
- **Positive:** Massive visual density at minimal draw-call overhead; deterministic seeds ensure consistent layouts across runs and platforms.
- **Negative:** Requires a small scatter placement utility in `godot-app` that queries the road spline and terrain heightfield.

---
