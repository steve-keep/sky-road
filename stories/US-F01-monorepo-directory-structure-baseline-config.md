# US-F01: Monorepo Directory Structure & Baseline Config

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer,
**I want** the repository scaffolded to match the HLD directory layout with baseline tooling configs,
**so that** all contributors work in a consistent, predictable structure from day one.

**Area:** Repo / DevEx
**Size:** S

## Acceptance Criteria

Feature: Monorepo directory scaffolding

Scenario: Repository contains HLD-aligned top-level folders
- Given a fresh clone of the repository
- When I inspect the project root
- Then the directories "core_rs/", "map_pipeline/", "platform_shims/", and "godot_app/" exist
- And "godot_app/plugins/mallorca_base/" exists as an empty placeholder directory
- And a ".gitignore" excludes Rust build artifacts, Godot ".godot/" cache, and Android build outputs

Scenario: Baseline repository documentation and license notice exist
- Given a fresh clone of the repository
- When I open "README.md"
- Then it documents the required toolchain versions (Rust, Godot 4.3+, Android SDK/NDK)
- And it provides single-command instructions to run tests locally

## Notes

None yet.
