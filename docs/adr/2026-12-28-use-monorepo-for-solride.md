# Use a Monorepo Layout for SolRide Mallorca

## Context and Problem Statement

SolRide Mallorca requires tight coordination across four distinct areas: the shared Rust core (`solride_core` and `solride_map_cli`), the offline map preprocessing pipeline, native platform BLE shims (Kotlin AAR and later Swift XCFramework), and the Godot 4.3+ application (`godot_app/`). Splitting these into separate repositories on day one adds versioning overhead before the interfaces have stabilized.

## Decision

Organize the project as a single monorepo with HLD-aligned top-level directories:

- `core_rs/` — Rust workspace (`solride_core` as `cdylib` + `rlib`, `solride_map_cli` as `bin`)
- `map_pipeline/` — GeoJSON clips and DEM fetch scripts
- `platform_shims/` — native BLE libraries (`android_ble/`, later `apple_ble/`)
- `godot_app/` — Godot 4.3+ project, addons, scenes, themes, and `plugins/mallorca_base/`

**Non-goals:** Using a heavy polyglot build orchestrator (e.g., Bazel or Buck) in Sprint 1. Standard native tools (`cargo`, `./gradlew`, Godot headless export) are invoked directly and coordinated via GitHub Actions.

**Accepted tradeoff:** Contributors clone all assets and tooling configs together, and `.gitignore` must cleanly exclude Rust, Godot (`.godot/`), and Android build artifacts.

## Alternatives Considered

- **Polyrepo (separate repos for Rust core, Godot app, Android shim, and map pipeline):** Cleaner per-component permissions and CI isolation, but forces premature package publishing, version pinning, and cross-repo PRs during rapid MVP iteration.
- **Nesting Rust and shims inside `godot_app/`:** Keeps Godot as the root, but mixes non-Godot CLI tooling and Gradle/Cargo workspaces into the engine's resource scan tree.

## More Information

- Related: Sprint 1 story `US-F01` (Monorepo Directory Structure & Baseline Config).
- Revisit if the community plugin ecosystem or map pipeline grows large enough to warrant Git LFS or separate repositories.
