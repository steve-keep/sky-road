# US-F07: GitHub Actions CI — Lint, Tests, Coverage & BDD

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer,
**I want** a GitHub Actions workflow that runs on every push and pull request to execute linting, unit tests, coverage checks, and BDD tests,
**so that** regressions are caught automatically before merging.

**Area:** CI/CD
**Size:** M

## Acceptance Criteria

Feature: Continuous Integration workflow

Scenario: CI pipeline runs all quality gates on Pull Request
- Given a pull request is opened targeting "main"
- When GitHub Actions triggers ".github/workflows/ci.yml"
- Then the workflow executes "cargo fmt --check"
- And the workflow executes "cargo clippy --workspace --all-targets -- -D warnings"
- And the workflow executes unit tests with enforced line coverage >= 80%
- And the workflow executes the BDD test suite ("cargo test --test bdd")
- And the coverage summary is uploaded as a workflow artifact

Scenario: CI fails fast on any test or coverage regression
- Given a commit breaks a unit test, BDD scenario, or drops coverage below 80%
- When GitHub Actions runs ".github/workflows/ci.yml"
- Then the workflow fails and reports a non-green status check on the pull request

## Notes

Added `.github/workflows/ci.yml` running `cargo fmt --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo llvm-cov --workspace --fail-under-lines 80`, coverage artifact upload, `cargo test --test bdd`, `cargo check -p solride_core --features sqlite`, and the `platform_shims/android_ble` Gradle build/test job on every push/PR to `main`.
