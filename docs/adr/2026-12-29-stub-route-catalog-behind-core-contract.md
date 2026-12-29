# ADR 1: Stub the Route Catalog Behind the `solride_core` Contract for Sprint 2

**Suggested filename:** `docs/adr/2026-12-29-stub-route-catalog-behind-core-contract.md`

## Context and Problem Statement

Sprint 2 focuses on delivering a playable, 10-foot Game Menu flow (Start Screen, Device Connection, Track View carousel, and Start Ride handoff). Building the full offline `solride_map_cli` OSM + Copernicus DEM preprocessing pipeline and 1 km `.bin` chunk format upfront would block UI and menu integration before the 3D world or physics engine even consumes terrain geometry. At the same time, hardcoding route metadata directly in GDScript creates throwaway code and violates the architecture boundary where `solride_core` owns route contracts.

## Decision

Expose the 4 Mallorca MVP routes (`coastal_intro`, `coll_de_soller`, `cap_de_formentor`, `sa_calobra`) via `solride_core::route_loader::list_routes()` using deterministic stubbed `RouteMeta`, `RouteSegment`, and downsampled elevation profiles (~20–40 points per route) for Sprint 2.

- **Scope:** Static in-core catalog metadata (distance, elevation gain, avg/max grade, difficulty, key Climb Segments, ODbL attribution, and downsampled elevation points) bridged through `gdext`.
- **Non-goals:** Generating real ENU splines, heightmaps, prop sockets, or binary `.bin` chunks during Sprint 2.

**Accepted tradeoff:** Approximate elevation previews in the Sprint 2 Track View, in exchange for unblocking the menu flow immediately and locking the Rust-to-Godot contract so Sprint 3 can swap in real `.bin` chunks purely inside `route_loader.rs`.

## Alternatives Considered

- **Build `solride_map_cli` and `.bin` chunks in Sprint 2:** Produces real DEM data early, but delays the menu vertical slice and risks reworking the chunk format before the 3D renderer needs it.
- **Hardcode route arrays inside GDScript scenes:** Fast for one afternoon, but drifts from `solride_core` data models and forces a UI rewrite when binary loading lands.

## More Information

- Related: Sprint 2 story `US-M03`; HLD sections 3.2 and 5.
- Revisit in Sprint 3 when `solride_map_cli` begins emitting real 1 km `.bin` route chunks.
