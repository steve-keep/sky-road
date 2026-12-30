# US-M17: core-rs Spline Loading & Live Distance/Grade Telemetry

**Status:** In Review  
**Epic:** Mallorca Vertical Slice  
**Area:** Rust Core / core-rs  
**Size:** M  

**As a** core simulation engine,  
**I want** to load `road_spline.json` and compute exact 3D position, heading, and instantaneous grade percentage from total ridden distance,  
**So that** both the visual scene and the smart-trainer resistance loop share a single source of truth.

### Acceptance Criteria
* `core-rs` parses `road_spline.json` without runtime allocations on the hot tick loop.
* Given `distance_m`, returns interpolated `(x, y, z)`, tangent forward vector, and `grade_pct`.
* Exposes `grade_pct` cleanly to the BLE/trainer resistance layer.

### Notes
Depends on US-M15 output (`road_spline.json`). This is the bridge between map-pipeline data and the Godot/BLE layers.
