# US-F06: Android BLE Shim Scaffolding (Kotlin AAR)

**Status:** ToDo

**Epic:** Project Setup & Foundation Scaffolding (Sprint 1)

**As a** developer,
**I want** a minimal Kotlin Android library module under `platform_shims/android_ble/`,
**so that** the native BLE transport boundary is ready for Sprint 2 without blocking Android APK builds now.

**Area:** Android Native
**Size:** S

## Acceptance Criteria

Feature: Android BLE shim placeholder module

Scenario: Kotlin library module builds a placeholder AAR
- Given the Gradle project in "platform_shims/android_ble/"
- When I run "./gradlew assembleRelease"
- Then a valid placeholder ".aar" artifact is produced
- And it exposes a stub class "SolRideBleShim" with a "hello()" method returning "BLE Shim Ready"

## Notes

None yet.
