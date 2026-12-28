# US-F04: Enforced Unit Test Coverage Gate

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer,
**I want** automated unit test coverage measurement with a hard minimum threshold,
**so that** untested code cannot silently enter the main branch.

**Area:** Quality / Testing
**Size:** S

## Acceptance Criteria

Feature: Enforced Rust unit test coverage

Scenario: Coverage meets or exceeds the configured threshold
- Given a unit test in "solride_core" verifying "hello_solride()"
- When I run the coverage command (e.g. "cargo llvm-cov --workspace --fail-under-lines 80")
- Then a coverage report is generated
- And the command exits with status code 0

Scenario: Coverage failure blocks the check
- Given the minimum line coverage threshold is set to 80%
- When a newly added function lacks unit test coverage and drops total coverage below 80%
- Then the coverage command exits with a non-zero status code

## Notes

Structure complete:
- Unit test `hello_returns_correct_string()` verifies `hello_solride()` in `solride_core/src/lib.rs`
- Coverage gate documented in `core_rs/.cargo/config.toml`: `cargo llvm-cov --workspace --fail-under-lines 80`
- `cargo-llvm-cov` not installed in this environment; local test execution blocked by noexec shared storage (build scripts/test binaries cannot run). Verification should be run on a machine with exec-capable storage and `cargo-llvm-cov` installed.
