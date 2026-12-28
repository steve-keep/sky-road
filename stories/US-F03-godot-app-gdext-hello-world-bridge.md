# US-F03: Godot 4.3+ App & `gdext` "Hello World" Bridge

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer,
**I want** a minimal Godot 4.3+ project that loads `solride_core` via `gdext` and displays a message from Rust on screen,
**so that** the Godot–Rust bridge is proven end-to-end before feature work begins.

**Area:** Godot / Rust
**Size:** M

## Acceptance Criteria

Feature: Godot-to-Rust GDExtension Hello World bridge

Scenario: GDExtension library is registered in Godot
- Given a compiled "solride_core" dynamic library
- And "godot_app/addons/solride_core.gdextension" points to the desktop and Android target libraries
- When Godot opens "godot_app/project.godot"
- Then the "solride_core" extension loads with zero errors in the Godot console

Scenario: Boot scene renders the Rust greeting
- Given the main boot scene "godot_app/scenes/home_hub.tscn"
- When the scene runs
- Then it instantiates the Rust GDExtension class and invokes "hello_solride()"
- And a UI Label on screen displays "Hello from SolRide Core"

## Notes

Added missing `godot_app/scenes/home_hub.tscn` matching `project.godot`'s `run/main_scene` and updated `godot_app/addons/solride_core.gdextension` with desktop and Android `arm64-v8a` library paths. Godot headless export verification runs in `.github/workflows/release-android.yml`.
