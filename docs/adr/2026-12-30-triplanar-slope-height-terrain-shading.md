# ADR-003: Triplanar Slope/Height Terrain Shading over Hand-Painted Splat Maps

**Status:** Proposed
**Date:** 2026-12-30
**Context:** map-pipeline generates road splines and terrain meshes procedurally from DEM data. Hand-painting terrain splat maps for every kilometer of road does not scale.
**Decision:** Use a custom triplanar terrain shader in `godot-app` driven automatically by world-space surface normal (slope) and elevation (y height relative to sea level), using palette-clamped stylized materials.
**Consequences:**
- **Positive:** Zero manual terrain painting per sector; cliff walls auto show limestone rock, flat areas show grass/sand, and road corridors remain cleanly blended.
- **Negative:** Less per-pixel artistic control over tiny localized patches (solved instead by scattering decals/foliage props).

---
