# US-2.2: Telemetry-Driven Animation & Chase Camera Juice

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
