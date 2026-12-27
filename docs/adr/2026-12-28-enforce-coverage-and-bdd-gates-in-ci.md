# Enforce 80% Line Coverage and Rust BDD Gates in CI

## Context and Problem Statement

Because `solride_core` owns safety-critical parsing, physics, segment matching, and persistence, regressions in math or state transitions can silently break rides across targets. Manual test runs are easy to skip when moving quickly through scaffolding and early sprints.

## Decision

Require automated CI checks on every push and pull request to `main` covering formatting (`cargo fmt --check`), lints (`cargo clippy --workspace --all-targets -- -D warnings`), unit tests with a hard >= 80% line coverage gate (`cargo llvm-cov --workspace --fail-under-lines 80`), and executable Gherkin BDD scenarios (`cargo test --test bdd`), uploading coverage summaries as artifacts.

- **Scope:** Rust workspace quality gates in `.github/workflows/ci.yml` and feature specs under `core_rs/solride_core/tests/features/`.
- **Non-goals:** Blocking PRs on full GPU/device rendering tests during Sprint 1 scaffolding.

**Accepted tradeoff:** Stricter PR turnaround and occasional test-authoring overhead on small changes, in exchange for preventing untested regressions from entering `main`.

## Alternatives Considered

- **Advisory coverage reporting only:** Avoids CI friction, but allows coverage to drift downward unnoticed.
- **Unit tests only (no BDD runner):** Simpler harness, but weakens traceability between living Gherkin acceptance criteria and executable verification.

## More Information

- Related: Sprint 1 stories `US-F04`, `US-F05`, and `US-F07`.
- Revisit the 80% floor if generated FFI boilerplate skews metrics and cannot be cleanly excluded.
