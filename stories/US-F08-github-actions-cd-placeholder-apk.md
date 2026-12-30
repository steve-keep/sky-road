# US-F08: GitHub Actions CD — Placeholder Android APK to Releases

**Status:** Done

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer / stakeholder,
**I want** a GitHub Actions workflow that cross-compiles `solride_core` for Android, exports a placeholder Godot APK, and publishes it to GitHub Releases,
**so that** our mobile deployment pipeline is validated early in the project.

**Area:** CI/CD
**Size:** M

## Acceptance Criteria

Feature: Placeholder Android APK build and release pipeline

Scenario: Release workflow builds and publishes an Android APK
- Given a push to "main", a version tag (e.g., "v0.0.1-scaffold"), OR a manual "workflow_dispatch" trigger
- When GitHub Actions runs ".github/workflows/release-android.yml"
- Then it cross-compiles "solride_core" for "aarch64-linux-android"
- And it exports the Godot 4.3+ project as a debug/placeholder Android APK using Godot headless export
- And it publishes a GitHub Release containing the downloadable "solride-mallorca-scaffold.apk" asset

Scenario: Placeholder APK launches on Android
- Given "solride-mallorca-scaffold.apk" is downloaded from GitHub Releases
- When the APK is installed and launched on an Android 10+ device or emulator
- Then the app opens without crashing
- And it displays "Hello from SolRide Core" on screen

## Notes

Added `.github/workflows/release-android.yml` triggered by pushes to `main` (publishes under `main-<run_number>-<short_sha>` so the tag never collides with the `main` branch ref), `v*` tags, or `workflow_dispatch`. Cross-compiles `solride_core` for `aarch64-linux-android` via `cargo-ndk`, builds `platform_shims/android_ble`, installs Godot 4.3 headless + Android export templates, resolves a persistent debug signing keystore (`ANDROID_DEBUG_KEYSTORE_BASE64` secret first, falling back to checkout `debug.keystore` / `debug.keystore.base64` so APKs update in place without uninstalling), sets monotonic `version/code=${{ github.run_number }}` and `version/name` in `export_presets.cfg`, prints the APK SHA-256 certificate fingerprint via `apksigner`, exports `solride-mallorca-scaffold.apk`, and publishes it as the **Latest** GitHub Release via `softprops/action-gh-release@v2` (`prerelease: false`, `make_latest: "true"`, `fail_on_unmatched_files: true`).
