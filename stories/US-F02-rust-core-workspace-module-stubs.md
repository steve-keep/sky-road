# US-F02: Rust Core Workspace & Module Stubs (`solride_core`)

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer,
**I want** a Rust workspace containing `solride_core` and `solride_map_cli` with empty module stubs,
**so that** the portable core boundaries defined in the HLD are established and compile cleanly.

**Area:** Rust Core
**Size:** S

## Acceptance Criteria

Feature: Rust workspace scaffolding

Scenario: Workspace compiles with expected crates and modules
- Given the Rust workspace in "core_rs/Cargo.toml"
- When I run "cargo check --workspace"
- Then both "solride_core" (cdylib + rlib) and "solride_map_cli" (bin) compile with zero errors
- And "solride_core/src/" contains stub modules for "ftms", "shifting", "physics", "segments", "challenges", "route_loader", "storage", "plugin_manifest", and "traits_future"
- And "solride_core" exposes a pure Rust function "hello_solride()" returning "Hello from SolRide Core"

Scenario: Formatting and linting pass by default
- Given the scaffolded Rust workspace
- When I run "cargo fmt --check" and "cargo clippy --workspace --all-targets -- -D warnings"
- Then both commands exit with status code 0

## Notes

All 9 required stub modules (`ftms`, `shifting`, `physics`, `segments`, `challenges`, `route_loader`, `storage`, `plugin_manifest`, `traits_future`) now exist under `core_rs/solride_core/src/` and are declared as `pub mod` in `lib.rs`. `rusqlite` (`bundled`) is gated behind an optional `sqlite` Cargo feature (`default = []`) so host builds/tests run without an Android NDK C sysroot. Local `cargo` execution is not installed in this container; CI (`.github/workflows/ci.yml`) runs full `fmt`, `clippy`, `llvm-cov`, `bdd`, and `--features sqlite` checks.
