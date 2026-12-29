# US-M07: Menu Flow BDD & Coverage Checks

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Quality / Testing  
**Size:** S  

**As a** maintainer,  
**I want** the new route catalog and trainer link state transitions covered by Rust unit tests and Gherkin BDD scenarios,  
**so that** CI keeps enforcing `>= 80%` line coverage and green BDD gates as we move out of scaffolding.

### Acceptance Criteria
```gherkin
Feature: Sprint 2 CI quality gates

Scenario: Route catalog and trainer FSM pass coverage and BDD
  Given the Sprint 2 Rust modules and feature files are committed
  When ".github/workflows/ci.yml" runs
  Then "cargo fmt --check", "clippy -D warnings", "cargo cov" (>= 80%), and "cargo test --test bdd" all pass
```

### Notes
Keep `rusqlite` gated behind `--features sqlite` so host CI BDD tests remain fast and independent of Android NDK sysroots.
