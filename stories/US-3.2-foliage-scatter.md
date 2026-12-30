# US-3.2: GPU-Instanced Foliage Scatter (`MultiMeshInstance3D`)

**As a** rider,
**I want** Mediterranean olive trees, pines, palms, dry grass tufts, and red poppy patches populating the roadside,
**So that** the world feels lush, vibrant, and stylized without tanking performance.

**Acceptance Criteria:**
- [ ] Implement deterministic, sector-seeded scatter using `MultiMeshInstance3D` keyed to terrain slope, elevation, and road-clearance masks, with subtle wind sway and palette-matched foliage clusters.
- [ ] Guarantee zero foliage spawning inside the asphalt corridor or clipping through road walls.
- [ ] Confirm GPU instancing keeps draw calls low across the entire `Coastal Intro Loop`.

---
