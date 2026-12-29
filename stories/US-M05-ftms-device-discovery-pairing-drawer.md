# US-M05: FTMS Device Discovery & Pairing Drawer

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Android Native / Rust Core / Godot UI  
**Size:** L  

**As a** smart-trainer owner,  
**I want** to open the Trainer Status pill, grant Bluetooth permissions cleanly, scan for nearby FTMS trainers, and see connection status,  
**so that** I can pair my trainer before starting a ride without setup stalling.

### Acceptance Criteria
```gherkin
Feature: Trainer discovery and pairing drawer

Scenario: Permission denied shows actionable recovery
  Given Bluetooth scan/connect permissions are denied on Android 12+
  When I open the Trainer Pairing drawer and tap Scan
  Then an actionable error message explains how to enable permissions in Settings
  And the "Continue in Demo Mode" option remains selectable

Scenario: Scan empty state offers Demo fallback
  Given no FTMS trainer is discovered within 10 seconds
  When the scan window times out
  Then the drawer displays an empty state with troubleshooting hints
  And a 1-action "Start Demo Ride" button is focused and enabled

Scenario: Selecting a discovered trainer updates status pill
  Given the Android BLE shim reports a trainer device (real or mocked in CI)
  When I select the device in the drawer
  Then the Trainer Status pill updates to show Connected (name + signal bars)
```

### Notes
Components: `TrainerStatusPill` + `TrainerPairingModal` + mockable transport interface in `platform_shims/android_ble/` per `docs/adr/2026-12-29-use-mockable-ble-transport-interface.md`.
