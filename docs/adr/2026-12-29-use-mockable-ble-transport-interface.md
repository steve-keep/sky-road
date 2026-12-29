# ADR 3: Use a Mockable BLE Transport Interface for Menu & CI Testing

**Suggested filename:** `docs/adr/2026-12-29-use-mockable-ble-transport-interface.md`

## Context and Problem Statement

Sprint 2 delivers the FTMS Device Connection drawer, permission-denied recovery UI, empty scan state, and Demo Mode fallback. Physical Bluetooth smart trainers are unavailable in headless GitHub Actions CI runners and often unavailable during rapid desktop Godot UI iteration. Coupling the pairing UI or `solride_core::ftms` directly to Android's concrete Bluetooth radio APIs blocks automated testing and threatens the enforced `>= 80%` coverage and BDD gates.

## Decision

Define a minimal, mockable transport interface inside `platform_shims/android_ble/` (alongside a pure-Rust logical trainer FSM in `solride_core::ftms`) so real BLE scanning and simulated/fake device discovery flow through the exact same state boundary.

- **Scope:** Injectable fake scanner/connection provider for unit tests, desktop dev, and CI BDD verification covering `Disconnected`, `Scanning`, `Connecting`, `Ready`, `Reconnecting`, `Demo`, and permission-denied flows.
- **Non-goals:** Full `0x2AD2`/`0x2AD9` resistance control-loop streaming or ERG mode during Sprint 2 (deferred to Sprint 3).

**Accepted tradeoff:** One extra thin interface seam in the Kotlin shim and Rust FSM, traded for deterministic UI testing, hardware-free CI verification, and clean Demo Mode fallback.

## Alternatives Considered

- **Manual hardware-only testing for Trainer Pairing:** Leaves CI blind to regressions in permission-denied, timeout, and reconnect state transitions.
- **Separate hardcoded UI mock path inside GDScript:** Diverges from production state transitions and hides integration bugs until real trainer testing.

## More Information

- Related: Sprint 2 stories `US-M05`, `US-M06`, `US-M07`; `docs/adr/2026-12-28-use-native-ble-shims.md`.
- Revisit when Sprint 3 introduces real FTMS Indoor Bike Data (`0x2AD2`) notification streaming and `0x2AD9` control-point writes.
