# US-M15: DEM Elevation Sampling & Grade Smoothing

**Status:** In Review  
**Epic:** Mallorca Vertical Slice  
**Area:** Map Pipeline  
**Size:** M  

**As a** rider on a smart trainer,  
**I want** real Mallorca elevation values sampled along the road spline from `assets/maps/output_hh.tif` and mathematically smoothed,  
**So that** virtual gradients feel authentic without sudden 1-meter DEM noise spikes jolting trainer resistance.

### Acceptance Criteria
* Samples `assets/maps/output_hh.tif` elevation (`Y`, meters above sea level) at every 5 m resampled waypoint using bilinear interpolation.
* Applies a moving-average or Savitzky–Golay smoothing filter to eliminate step artifacts while preserving true climb character (including a sanity check on max grade %).
* Outputs `road_spline.json` containing `{ index, distance_m, x, y, z, grade_pct }` for every waypoint.
* Runs via a `moon` task (`map-pipeline:build-sector`).

### Notes
Depends on US-M14 output (resampled centerline polyline). Output feeds US-M16 (terrain carving) and US-M17 (core-rs loading).
