# Sky Road — Visual Polish & Environment User Stories

**Goal:** Transition `godot-app` from the current grey-box `Coastal Intro Loop` prototype to the Fortnite-adjacent stylized Mediterranean coastal target across four shippable vertical slices, enforcing style parity rather than generic low-poly or photorealistic drift.

---

## Global Style-Parity Verification Gate (Applies to All Stories):
- **Given** a PR modifies rendering, shaders, lighting, foliage, hero props, or HUD in `godot-app`,
- **When** the `Coastal Intro Loop` start camera is captured at cruise FOV,
- **Then** the PR includes a side-by-side comparison against the approved target reference frame confirming color harmony, cool-tinted shadows, silhouette readability, and no regression in target frame rate.

---

## Epic 1: Environment, Lighting & Coastal Terrain (PR 1)

### US-1.1: Stylized Mediterranean Sky, Sun & Atmosphere
**As a** rider,  
**I want** a bright coastal sky with warm directional sunlight, cool sky-tinted shadows, and atmospheric distance fog,  
**So that** the route feels like an approachable, sunlit Mallorca ride instead of a flat void.

**Acceptance Criteria:**
- [ ] Replace flat background clear color in `WorldEnvironment` with a `ProceduralSkyMaterial` or stylized cloud skybox anchored to the look-dev reference palette (cerulean zenith, warm pale horizon).
- [ ] Configure `DirectionalLight3D` at a low coastal angle casting soft shadows (PSSM/PCF5) with warm sunlight and cool blue/teal sky-tinted shadow fill (no crushed blacks or flat neutral grey).
- [ ] Enable **ACES** or **AgX** tone mapping with subtle bloom/glow on sunlit limestone and water highlights, wired through a shared `.tres` look-dev preset rather than ad-hoc GDScript values.
- [ ] Enable distance fog tinted to match the horizon so distant cliffs and headlands fade smoothly with no hard clipping seam.
- [ ] **Look-dev proof:** Side-by-side start-camera capture shows sky/horizon gradient and cool shadow tint matching the reference.

### US-1.2: Elevation Terrain & Triplanar Coastal Shader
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

### US-1.3: Stylized Mediterranean Ocean Plane
**As a** rider,  
**I want** an animated turquoise-to-deep-blue ocean along the coastal side of the loop,  
**So that** the route delivers a vibrant, approachable coastal atmosphere.

**Acceptance Criteria:**
- [ ] Place a water plane at sea level (`y = 0`) extending to the atmospheric horizon with no unlit void visible at camera pitch.
- [ ] Implement a stylized Godot 4 water shader featuring a depth-based color ramp (shallow turquoise to deep blue), scrolling normal maps, and shoreline foam where terrain intersects `y = 0`.
- [ ] Maintain target frame rate (60 FPS desktop / mobile-friendly shader instructions) with look-dev preset parameters locked in a shared resource.

---

## Epic 2: Stylized Cyclist & Kinetic Feel (PR 2)

### US-2.1: Replace Placeholder Capsule with Stylized Cyclist
**As a** rider,  
**I want** to see a stylized cyclist and road bike on the road instead of a red capsule,  
**So that** I have a clear sense of scale, approachable character styling, and presence on the route.

**Acceptance Criteria:**
- [ ] Replace the red capsule mesh with a rigged low/mid-poly cyclist `.glb` (coral/teal jersey aesthetic matching the target reference's rounded proportions and palette).
- [ ] Ground the tires accurately on the road surface with a crisp contact/directional shadow directly beneath the bike.
- [ ] Verify triangle count, rounded silhouette readability, and material draw calls remain within mobile/Apple TV budgets.

### US-2.2: Telemetry-Driven Animation & Chase Camera Juice
**As a** rider,  
**I want** my avatar's pedaling, bike lean, and camera response to react to live speed, cadence, and gradient,  
**So that** the ride feels alive and responsive to my effort.

**Acceptance Criteria:**
- [ ] Hook up an `AnimationTree` driven by `core-rs` telemetry snapshots:
  - Pedaling playback speed scales with RPM / speed.
  - Bike leans subtly proportional to road spline curvature.
  - Out-of-the-saddle climbing animation blends in when grade exceeds `6%`.
- [ ] Add subtle speed-based FOV scaling and lateral damping to the chase camera while keeping the rider clearly framed.

---

## Epic 3: Procedural Roadside Dressing & Landmarks (PR 3)

### US-3.1: Spline-Following Stone Walls, Guardrails & Bollards
**As a** rider,  
**I want** chunky dry-stone retaining walls on cliff faces, parapets/guardrails on coastal drop-offs, and stylized chevron bollards along the road,  
**So that** the road feels handcrafted with cohesive silhouettes and clear corner cues.

**Acceptance Criteria:**
- [ ] Generate modular road-edge props along the road spline using offset rules derived from terrain slope:
  - Positive inland slope → beveled dry-stone retaining walls.
  - Negative coastal drop-off → low stone parapets and timber guardrails.
- [ ] Replace plain orange marker sticks with stylized chevron/distance marker bollards at consistent intervals and sharp turns.

### US-3.2: GPU-Instanced Foliage Scatter (`MultiMeshInstance3D`)
**As a** rider,  
**I want** Mediterranean olive trees, pines, palms, dry grass tufts, and red poppy patches populating the roadside,  
**So that** the world feels lush, vibrant, and stylized without tanking performance.

**Acceptance Criteria:**
- [ ] Implement deterministic, sector-seeded scatter using `MultiMeshInstance3D` keyed to terrain slope, elevation, and road-clearance masks, with subtle wind sway and palette-matched foliage clusters.
- [ ] Guarantee zero foliage spawning inside the asphalt corridor or clipping through road walls.
- [ ] Confirm GPU instancing keeps draw calls low across the entire `Coastal Intro Loop`.

### US-3.3: Sector Hero Landmarks
**As a** rider,  
**I want** recognizable landmarks like a stone windmill on the left hill and a distant coastal village silhouette,  
**So that** sectors feel memorable and give me visual milestones to ride toward.

**Acceptance Criteria:**
- [ ] Support optional hand-placed or manifest-anchored hero landmark nodes per sector.
- [ ] Place 2–3 stylized hero landmarks in `Coastal Intro Loop` (windmill, hillside villa/ruin, distant village cliff silhouette) with clean silhouette readability at cruise FOV.
- [ ] Ensure landmarks respect distance fog and LOD thresholds.

---

## Epic 4: HUD Glassmorphism & Telemetry Polish (PR 4)

### US-4.1: Elevation Profile Sparkline & Glassmorphic Route Card
**As a** rider,  
**I want** a translucent glass route card in the top-left showing my route name and a live elevation sparkline,  
**So that** I can anticipate upcoming climbs at a glance without cluttering the vista.

**Acceptance Criteria:**
- [ ] Restyle the top-left route card with translucent glassmorphism (`StyleBoxFlat` with subtle border highlight) matching the target aesthetic.
- [ ] Render a live elevation profile sparkline generated from the active sector spline, with a progress indicator matching current distance.

### US-4.2: Action Buttons & Bottom Telemetry Pill Refinement
**As a** rider,  
**I want** clean, legible, jitter-free telemetry and clear visual hierarchy on the ride controls,  
**So that** I can read my stats effortlessly while riding.

**Acceptance Criteria:**
- [ ] Restyle **End Ride** with the warm coral accent (`#F07B68` range) and **Logs** with matching translucent dark glass.
- [ ] Fix the overlapping/clipping helper text (`Up/Down: Speed | Back: Home Hub`) beneath the bottom telemetry pill at 1080p and 4K.
- [ ] Use tabular/monospaced numerals for speed, distance, grade, and elevation so values do not jitter horizontally during updates.

---

## Epic 1.0: Global Style-Parity Verification Gate (Applies to All Stories)
*(Already covered above under Epic 1)*

---
