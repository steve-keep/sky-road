# Use Thin Native BLE Shims with Serialized GATT Queues

## Context and Problem Statement

Bluetooth Low Energy FTMS (`0x1826`) trainers vary in firmware tolerances, and OS permission flows, background scanning, and GATT write ordering behave differently across Android phones, Android TV, and future Apple platforms. Letting BLE race conditions or OS quirks leak into the physics loop causes dropped resistance updates and frame hitches.

## Decision

Keep OS permission prompts, radio scanning, and GATT transport inside thin native shims under `platform_shims/` (`android_ble` Kotlin AAR for MVP; `apple_ble` Swift XCFramework later), passing raw byte payloads across a typed boundary to `solride_core`.

- **Scope:** `BLUETOOTH_SCAN`/`CONNECT` permission handling and Settings deep-links, per-link serialized GATT operation queues (so CCCD writes finish before `0x2AD9` control-point writes), tolerant handling of optional characteristics, and a 1-2 Hz write throttle owned by Rust.
- **Non-goals:** ANT+ dongle support in MVP, mutating Godot scene nodes from native BLE code, or concurrent multi-trainer FTMS links on tvOS (capped at 1 peripheral).

**Accepted tradeoff:** Maintaining small platform-specific transport shims alongside Rust, in exchange for reliable trainer firmware behavior and portable FTMS decoding/backoff logic.

## Alternatives Considered

- **Cross-platform BLE plugin inside Godot/Rust:** Reduces per-OS code, but historically struggles with Android TV quirks, permission edge cases, and strict GATT serialization.
- **Direct FTMS state machine in Kotlin/Swift:** Duplicates protocol parsing and retry policy across Android and Apple targets.

## More Information

- Related: Sprint 1 story `US-F06`; HLD sections 3.2, 3.3, and 4.
- Revisit if a companion phone-bridge architecture replaces direct TV BLE connections in Phase 2+.
