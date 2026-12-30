# ADR-005: Spline-Driven Modular Road Edge Kit

**Status:** Proposed
**Date:** 2026-12-30
**Context:** Coastal roads require guardrails, stone retaining walls, and chevron bollards that hug curved splines accurately without floating or clipping into tarmac.
**Decision:** Generate all continuous roadside structures (`walls`, `parapets`, `guardrails`, `bollards`) procedurally along the `core-rs` / `map-pipeline` road spline using terrain-slope rules (inland positive slope vs. coastal drop-off).
**Consequences:**
- **Positive:** Works automatically on any future Mallorca sector or imported GPX/DEM route.
- **Negative:** Corner miter joints and steep grade transitions need basic mesh/segment testing in the sector builder.

---
