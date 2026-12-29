# US-M03: Stubbed Route Catalog & Metadata in `solride_core`

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Rust Core / `gdext`  
**Size:** S  

**As a** developer,  
**I want** the 4 Mallorca route manifests, Climb Segments, and downsampled elevation profiles served from `solride_core::route_loader`,  
**so that** the Track View never hardcodes route metadata in GDScript and Sprint 3 can swap in real `.bin` chunks transparently.

### Acceptance Criteria
```gherkin
Feature: Bundled Mallorca route catalog (stubbed behind core contract)

Scenario: Core returns all 4 MVP routes with metadata
  Given "solride_core" is queried for available routes
  When "list_routes()" executes
  Then it returns "coastal_intro", "coll_de_soller", "cap_de_formentor", and "sa_calobra"
  And each route includes distance, elevation gain, avg/max grade, difficulty, key Climb Segments, ODbL attribution, and a downsampled elevation profile (~20–40 points)
```

### Notes
Do not build `solride_map_cli` OSM/DEM preprocessing or `.bin` chunk generation in this story. Stub cleanly behind `route_loader.rs` per `docs/adr/2026-12-29-stub-route-catalog-behind-core-contract.md`.
