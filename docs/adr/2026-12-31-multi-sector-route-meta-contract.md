# Multi-Sector Generation & `route_meta.json` Contract

- **Date:** 2026-12-31
- **Status:** Accepted
- **Relates to:** `2026-12-29-stub-route-catalog-behind-core-contract.md`

## Context

`solride_map_cli` previously generated real geospatial artifacts only for `coastal_intro`, leaving
`coll_de_soller`, `cap_de_formentor`, and `sa_calobra` on fallback procedural geometry. At the same
time, `solride_core::route_loader` served static stub metrics and elevation curves (e.g.,
`coastal_intro` listed `14.2 km` / `145 m` gain in `HomeHub`, whereas the real extracted sector
measured `4.44 km` / `890` waypoints). Because Rust `std::fs` cannot read directly from Godot
`res://` paths inside an Android APK ZIP, the menu needed a clean APK-safe path to ingest real
per-route summaries without moving catalog ownership into GDScript.

## Decision

1. **All 4 sectors in `solride_map_cli`:** Define explicit bounding boxes and mobile-safe SRHT
   `cell_size_m` defaults in `BBox::for_sector` and `SectorBuildConfig::for_sector`:
   - `coastal_intro` (`lat 39.500..39.532, lon 2.725..2.765`, `cell_size_m = 6.0`)
   - `coll_de_soller` (`lat 39.705..39.756, lon 2.668..2.720`, `cell_size_m = 10.0`)
   - `cap_de_formentor` (`lat 39.922..39.962, lon 3.115..3.195`, `cell_size_m = 12.0`)
   - `sa_calobra` (`lat 39.814..39.855, lon 2.794..2.838`, `cell_size_m = 10.0`)
   Provide `--all` (with optional `--routes-dir`) in `solride_map_cli` and per-route Moon tasks
   plus `map-pipeline:build-all-sectors`.
2. **Compact `route_meta.json` (schema v1):** Emit `route_meta.json` alongside
   `road_spline.json`, `terrain_height.bin`, `terrain_mask.png`, and `sector_world.json` with
   `schema_version`, `id`, `data_source: "real"`, `waypoint_count`, `distance_m`,
   `elevation_gain_m`, `elevation_loss_m`, `min_elevation_m`, `max_elevation_m`, `avg_grade_pct`,
   `max_grade_pct`, and a deterministic 28-point downsampled `elevation_profile`.
3. **Pure-Rust contract in `solride_core`:** Add `data_source` (`"stub"` by default, `"real"`
   after override) to `RouteMeta`, a zero-dependency `apply_route_meta_json()` parser/validator
   (which clamps or prunes out-of-range stub segments), and
   `SolRideCore::register_route_meta(route_id, json_str)` on the `gdext` bridge.
   `RouteCatalogService` reads `res://routes/<id>/route_meta.json` (or `user://`) via Godot
   `FileAccess`, registers valid overrides in Rust, and returns `core.list_routes()`.
4. **Honest UI & packaging gates:** Display a compact `REAL` (mint) or `FALLBACK` (amber) chip in
   `ElevationProfileCard` and `RouteCarousel`. Extend `validate_assets.py --require-routes`,
   `godot-app:verify-routes`, and `.github/workflows/release-android.yml` to build and verify all
   4 route directories and all 5 artifacts (including `terrain_mask.png` raw or `.import` remap)
   inside the exported APK.

## Consequences

- `solride_core` remains the single source of truth for route metrics, profile parsing, and
  segment bounds with zero external crate or C++ dependencies.
- Both `HomeHub` and `ride_sector.gd` transparently report whether each route is backed by real
  geospatial artifacts or stub fallback data (`meta=` logged in `ride_sector.gd`).
- The Android APK will fail CI export if any of the 4 sectors fail to stitch or miss any required
  artifact.
- Actual generated lengths/gains for `coll_de_soller`, `cap_de_formentor`, and `sa_calobra` must
  be captured once `assets/maps/islas-baleares-261225.osm.pbf` (Git LFS) is present.
