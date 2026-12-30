# US-M14: Single-Sector Road Extraction & Coordinate Projection

**Status:** In Review  
**Epic:** Mallorca Vertical Slice  
**Area:** Map Pipeline  
**Size:** L  

**As a** pipeline tool,  
**I want** to extract one Mallorca road route (starting with a ~2 km **Coastal Intro Loop** segment) from `assets/maps/islas-baleares-261225.osm.pbf` and project it into local meter coordinates,  
**So that** the simulation and Godot 4 operate in a clean metric coordinate frame with no floating-point precision drift.

### Acceptance Criteria
* Reads `assets/maps/islas-baleares-261225.osm.pbf` and filters OSM `way["highway"]` geometry for the target sector bounding box.
* Stitches connected road segments into a single ordered centerline polyline.
* Projects WGS84 (`lat`, `lon`) into local metric `(X, Z)` coordinates relative to a sector origin using standard mid-latitude scale factors.
* Resamples the centerline polyline at uniform **5-meter intervals** so curves and grade transitions remain smooth.

### Notes
This is the first extraction step; DEM elevation sampling happens in US-M15. Output feeds directly into US-M15 and US-M16.
