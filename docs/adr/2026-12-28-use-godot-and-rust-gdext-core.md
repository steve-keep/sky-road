# Use Godot 4.3+ with a Rust Core via gdext

## Context and Problem Statement

SolRide Mallorca needs a 3D renderer capable of 60 fps stylized visuals on Android phones and Android TV 11+ (with a deferred Phase 1b gate for iPadOS/tvOS), alongside a memory-safe core for FTMS protocol decoding, fixed-step physics (50-60 Hz), segment tracking, challenge evaluation, and route chunk loading. Untrusted GATT notifications and shared CLI/runtime route logic raise the cost of memory-safety bugs and duplicated code.

## Decision

Build the client with Godot 4.3+ (Mobile renderer) and implement portable simulation, storage, and route-loading logic in Rust (`solride_core` and `solride_map_cli`) bridged to Godot via `gdext`.

- **Scope:** Core simulation actor, FTMS parsing and control-point encoding, 24-gear virtual shifting, binary route chunk reading, local SQLite/JSON persistence, and future trait stubs (`AuthClient`, `SocialClient`, `ModerationClient`, `EconomyClient`).
- **Non-goals:** Implementing rendering, scene graph management, or OS Bluetooth radio calls inside Rust.
- **Gate & fallback:** Android (phone and TV) is the Tier-1 MVP target. Apple TV (tvOS) remains gated on a Week-1 CI spike validating Rust `build-std` + `gdext` + CoreBluetooth; fall back to `godot-cpp` only if tvOS toolchain friction blocks CI.

**Accepted tradeoff:** Extra FFI/snapshot plumbing and cross-compilation setup compared to pure GDScript, in exchange for deterministic physics, zero-lock snapshot reads on the render thread, and shared Rust code between the CLI map pipeline and runtime.

## Alternatives Considered

- **Pure GDScript / Godot C#:** Faster initial UI iteration, but weaker guarantees for untrusted binary/BLE parsing, heavier GC/runtime overhead for fixed-step simulation, and no direct crate reuse with `solride_map_cli`.
- **C++20 via `godot-cpp`:** Stronger Apple/tvOS toolchain maturity, but higher risk of memory-safety issues on packet parsing and more serialization boilerplate for future networking.

## More Information

- Related: Sprint 1 stories `US-F02` and `US-F03`; HLD sections 1, 2, 3.2, and 9.
- Revisit if the tvOS Week-1 spike fails or `gdext` compatibility lags a required Godot minor release.
