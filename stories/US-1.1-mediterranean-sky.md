# US-1.1: Stylized Mediterranean Sky, Sun & Atmosphere

**As a** rider,
**I want** a bright coastal sky with warm directional sunlight, cool sky-tinted shadows, and atmospheric distance fog,
**So that** the route feels like an approachable, sunlit Mallorca ride instead of a flat void.

**Acceptance Criteria:**
- [ ] Replace flat background clear color in `WorldEnvironment` with a `ProceduralSkyMaterial` or stylized cloud skybox anchored to the look-dev reference palette (cerulean zenith, warm pale horizon).
- [ ] Configure `DirectionalLight3D` at a low coastal angle casting soft shadows (PSSM/PCF5) with warm sunlight and cool blue/teal sky-tinted shadow fill (no crushed blacks or flat neutral grey).
- [ ] Enable **ACES** or **AgX** tone mapping with subtle bloom/glow on sunlit limestone and water highlights, wired through a shared `.tres` look-dev preset rather than ad-hoc GDScript values.
- [ ] Enable distance fog tinted to match the horizon so distant cliffs and headlands fade smoothly with no hard clipping seam.
- [ ] **Look-dev proof:** Side-by-side start-camera capture shows sky/horizon gradient and cool shadow tint matching the reference.

---

## US-1.2: Elevation Terrain & Triplanar Coastal Shader

**As a** rider,
**I want** asymmetrical coastal terrain with limestone cliffs on the inland side and gentle slopes descending toward the sea,
**So that** the road sits naturally inside a stylized landscape.

**Acceptance Criteria:**
- [ ] Replace the flat olive ground plane with the `map-pipeline:build-sector` DEM terrain mesh.
- [ ] Apply a custom triplanar terrain shader driven by world-space slope and elevation using palette-clamped stylized materials (no raw photorealistic scans or noisy micro-relief):
  - Low elevation / flat → warm sandy beach & dry coastal grass.
  - Steep slope → stylized pale limestone cliff rock with beveled/stepped tonal breaks.
- [ ] Ensure road shoulder skirts blend into the terrain via height/slope masks without hard floating edges or z-fighting.
- [ ] **Look-dev proof:** Left-side cliff silhouette and right-side coastal drop-off are immediately legible in the side-by-side capture.

---

## US-1.3: Stylized Mediterranean Ocean Plane

**As a** rider,
**I want** an animated turquoise-to-deep-blue ocean along the coastal side of the loop,
**So that** the route delivers a vibrant, approachable coastal atmosphere.

**Acceptance Criteria:**
- [ ] Place a water plane at sea level (`y = 0`) extending to the atmospheric horizon with no unlit void visible at camera pitch.
- [ ] Implement a stylized Godot 4 water shader featuring a depth-based color ramp (shallow turquoise to deep blue), scrolling normal maps, and shoreline foam where terrain intersects `y = 0`.
- [ ] Maintain target frame rate (60 FPS desktop / mobile-friendly shader instructions) with look-dev preset parameters locked in a shared resource.

---
