# US-M16: Local Terrain Mesh Carving

**Status:** In Review  
**Epic:** Mallorca Vertical Slice  
**Area:** Map Pipeline / Godot  
**Size:** L  

**As a** player,  
**I want** a low-poly terrain corridor exported around the road spline that is carved cleanly beneath the road surface,  
**So that** the road never floats above valleys or clips through hillsides.

### Acceptance Criteria
* Generates a local terrain height grid (e.g., 150 m buffer on either side of the road centerline) sampled from `assets/maps/output_hh.tif`.
* Carves/flattens terrain vertices within the road width (~6–8 m) plus a 4 m shoulder blend zone to match the smoothed road spline elevation.
* Exports a lightweight terrain heightmap/mesh (`terrain_height.bin` or equivalent) consumed directly by `godot-app`.

### Notes
Depends on US-M15 output (`road_spline.json`). Exported mesh is consumed by US-M18 in `godot-app`.
