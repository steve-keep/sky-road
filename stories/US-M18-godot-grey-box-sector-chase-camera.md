# US-M18: Godot 4 Playable Grey-Box Sector & Chase Camera

**Status:** In Review  
**Epic:** Mallorca Vertical Slice  
**Area:** Godot App  
**Size:** L  

**As a** player selecting a track from the menu,  
**I want** to load into the real Mallorca sector with a generated road ribbon, grey-box terrain, and a placeholder rider/capsule tracked by a chase camera,  
**So that** I can actually ride the elevation profile from start to finish and verify scale, speed feel, and camera framing.

### Acceptance Criteria
* Clicking **Start Ride** on the menu loads the sector scene inside `godot-app`.
* Procedurally generates a flat road ribbon mesh along the `road_spline.json` waypoints with simple shoulder markers/posts every 50 m for speed perception.
* Placeholder rider capsule moves smoothly along the road spline driven by `core-rs` speed/distance state.
* Chase camera follows smoothly behind the rider, pitching subtly with road grade without clipping into terrain.

### Notes
Depends on US-M16 (terrain mesh export) and US-M17 (core-rs spline loading). This is the first playable vertical slice of the Mallorca road sector.
