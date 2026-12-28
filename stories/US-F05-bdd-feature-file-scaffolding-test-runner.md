# US-F05: BDD Feature File Scaffolding & Test Runner

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer / QA engineer,
**I want** Gherkin `.feature` files wired to an executable BDD runner (e.g., `cucumber` in Rust),
**so that** future MVP acceptance criteria can be written and executed as living specifications.

**Area:** Quality / Testing
**Size:** S

## Acceptance Criteria

Feature: BDD test harness scaffolding

Scenario: Sample feature file executes through the Rust BDD runner
- Given a feature file at "core_rs/solride_core/tests/features/hello_world.feature"
- And matching step definitions in "core_rs/solride_core/tests/bdd.rs"
- When I run "cargo test --test bdd"
- Then the runner executes the "Hello World" scenario
- And all steps report as passed with exit code 0

## Notes

Fixed two root causes:
- Gated `rusqlite` (`bundled`) behind optional Cargo feature `sqlite` (`default = []`) so `cargo test --test bdd` does not fail compiling `sqlite3.c` on hosts lacking an Android NDK C sysroot.
- Updated `core_rs/solride_core/tests/bdd.rs` to locate `tests/features` via `env!("CARGO_MANIFEST_DIR")` (works from both `core_rs/` and `core_rs/solride_core/`) and added real file-existence and `hello_solride()` assertions.
- Note: on `noexec` mounts, still set `CARGO_TARGET_DIR` to exec-capable scratch storage. Rust toolchain is not installed in this container; `.github/workflows/ci.yml` executes `cargo test -p solride_core --test bdd` automatically (confirmed passing in CI: 1 feature, 1 scenario, 5 steps).
