# SolRide Mallorca

Indoor cycling game built with Godot 4 and a shared Rust core. MVP is a zero-login, offline-first experience across Android phones, iPads, Android TV, and Apple TV.

[![DeepWiki](https://img.shields.io/badge/DeepWiki-sky--road-blue)](https://deepwiki.com/steve-keep/sky-road)

| Target Platforms | MVP Login Gates | Bundled Mallorca Routes | Frame Rate Goal |
| --- | --- | --- | --- |
| 4 (Android, iPad, Android TV, Apple TV) | 0 | 4 | 60 fps (30 fps thermal fallback) |

## Overview

SolRide Mallorca (working title) is an arcade-forward indoor cycling game set on real-world Mallorca — positioned as the "Fortnite of indoor cycling." Instead of photo-real simulation, mandatory subscriptions, and cluttered telemetry HUDs, SolRide strips away accounts and lobbies so riders launch, pair a BLE smart trainer (or enter demo cadence mode), pick one of four predetermined Mallorca routes, and ride immediately.

## Features (MVP)

- Zero-login launch directly into the Home Hub
- BLE FTMS smart-trainer pairing, auto-reconnect, SIM resistance, and Demo/Virtual Cadence fallback
- 4 bundled Mallorca routes (Coastal Intro Loop, Coll de Sóller, Cap de Formentor, Sa Calobra)
- Stylized 3D cyclist with dynamic time-of-day sky
- High-contrast 10-foot HUD: speed, distance, time, watts, cadence, power zone, grade %
- Local ride history and personal bests (SQLite/JSON)
- D-pad / TV remote navigation and touch controls
- Stubbed trait boundaries for Phase 2+ social and economy features

## Goals

- Median time to first pedal stroke < 60 seconds from cold launch
- >= 90% BLE FTMS pairing success on first try without restart
- >= 80% of started rides complete cleanly without crash, OOM, or thermal shutdown

## Project Structure

See `docs/prd.md#12-suggested-file-structure` for the full layout. In brief:

```
solride/
├── docs/                 # PRD, HLD, and ADRs
├── core_rs/              # Shared Rust GDExtension workspace (physics, FTMS, storage)
├── platform_shims/       # Kotlin + Swift BLE bridges
└── godot_app/            # Godot 4 scenes, UI, themes
```

## Docs

- `docs/prd.md` — Product Requirements Document
- `docs/hld.md` — High-Level Design (Draft v1.1)
- `docs/adr/README.md` — Architecture Decision Records index
- `AGENTS.md` — Instructions for AI agents working in this repo

## Getting Started

### Prerequisites

| Tool | Version |
| --- | --- |
| Rust (rustc + cargo) | 1.75+ (stable) |
| Godot | 4.3+ (Mobile renderer) |
| Android SDK | API 30+ (Android 11+) |
| Android NDK | r26+ |
| JDK | 17+ (for Gradle/Android builds) |

### Build & Test

Run all project checks via [moon](https://moonrepo.dev) (uses host `system` toolchains—no auto-installed runtimes):

```bash
moon run :check                 # run aggregate check across all projects
moon run core-rs:check          # Rust fmt, clippy, cov, bdd, check-sqlite
moon run android-ble:check      # Kotlin BLE shim assembleRelease + testDebugUnitTest
moon run godot-app:check        # lightweight res:// asset & class_name validation
moon run map-pipeline:check-raw # verify assets/maps/ OSM PBF & EPSG:4326 GeoTIFF
moon run map-pipeline:build-sector # extract coastal_intro road_spline.json & terrain_height.bin
moon ci                         # run affected CI tasks only
```

Or run the raw commands directly from the repo root:

```bash
(cd core_rs && cargo fmt --check && cargo clippy --workspace --all-targets -- -D warnings && cargo llvm-cov --workspace --ignore-filename-regex '(gdext_bridge\.rs|main\.rs)$' --fail-under-lines 80 && cargo test -p solride_core --test bdd && cargo check -p solride_core --features sqlite) && (cd platform_shims/android_ble && ./gradlew assembleRelease testDebugUnitTest)
```

Or run each step individually:

```bash
# Rust core: format, lint, coverage gate (>= 80% pure Rust lines), BDD, and sqlite feature check
cd core_rs
cargo fmt --check
cargo clippy --workspace --all-targets -- -D warnings
cargo cov
cargo test -p solride_core --test bdd
cargo check -p solride_core --features sqlite

# Android BLE shim (Kotlin AAR)
cd ../platform_shims/android_ble && ./gradlew assembleRelease testDebugUnitTest

# Godot asset & class_name check (no Godot binary or export templates required)
cd ../../godot_app && python3 validate_assets.py
```

The MVP builds on Godot 4.3+ with Rust via GDExtension. See `docs/prd.md#11-tech-stack-recommendation` for the full stack, and `docs/prd.md#15-rollout--next-steps` for the Week 1 technical spike plan.

No accounts, no backend, no cloud sync — everything runs offline from the app package.
