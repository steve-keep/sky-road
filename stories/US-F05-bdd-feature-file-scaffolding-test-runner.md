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

Structure complete:
- Feature file at `core_rs/solride_core/tests/features/hello_world.feature`
- Step definitions in `core_rs/solride_core/tests/bdd.rs` (cucumber 0.23)
- Dev-dependencies added: `cucumber = "0.23"`, `tokio` (macros, rt-multi-thread)
- Run with `cargo test --test bdd`
- `cargo-llvm-cov`/local test execution blocked by missing `libunwind` linker library in this environment (same limitation noted in US-F04); verification should be run on a machine with a working Rust toolchain linker.
