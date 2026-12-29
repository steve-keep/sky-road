# Architecture Decision Records

| Date | Title | Summary |
| --- | --- | --- |
| 2026-12-28 | [Use Architecture Decision Records](2026-12-28-use-adrs-for-architecture-decisions.md) | Capture significant decisions as concise, self-contained Markdown files. |
| 2026-12-28 | [Use a Monorepo Layout](2026-12-28-use-monorepo-for-solride.md) | Co-locate `core_rs/`, `map_pipeline/`, `platform_shims/`, and `godot_app/` in one repo. |
| 2026-12-28 | [Use Godot 4.3+ with a Rust Core via gdext](2026-12-28-use-godot-and-rust-gdext-core.md) | Pair Godot Mobile rendering with a portable Rust `gdext` core and tvOS spike gate. |
| 2026-12-28 | [Enforce a Plugin Architecture for World and Presentation Assets](2026-12-28-use-plugin-architecture-for-world-assets.md) | Keep `.bin` chunks semantic and bind assets through manifests with `mallorca_base` fallback. |
| 2026-12-28 | [Use Thin Native BLE Shims with Serialized GATT Queues](2026-12-28-use-native-ble-shims.md) | Isolate OS permissions and serialized GATT writes in native shims outside Rust. |
| 2026-12-28 | [Enforce 80% Line Coverage and Rust BDD Gates in CI](2026-12-28-enforce-coverage-and-bdd-gates-in-ci.md) | Block PRs on `fmt`, `clippy -D warnings`, >= 80% line coverage, and `cargo test --test bdd`. |
| 2026-12-28 | [Automate Headless Android APK Releases via GitHub Actions](2026-12-28-automate-android-apk-releases.md) | Cross-compile `aarch64-linux-android` and publish `solride-mallorca-scaffold.apk` to Releases. |
| 2026-12-29 | [Stub the Route Catalog Behind the `solride_core` Contract for Sprint 2](2026-12-29-stub-route-catalog-behind-core-contract.md) | Expose the 4 Mallorca MVP routes via stubbed `RouteMeta`/`RouteSegment` catalog in `solride_core`, bridging through `gdext` for Sprint 2. |
| 2026-12-29 | [Adopt a 10-Foot TV-First Design System (`solride_tv_10ft.tres`)](2026-12-29-adopt-10-foot-tv-first-design-system.md) | Standardize Sprint 2+ UI on a token-driven design system with 5% TV overscan safe areas, WCAG AA contrast, and explicit D-pad focus graphs. |
| 2026-12-29 | [Use a Mockable BLE Transport Interface for Menu & CI Testing](2026-12-29-use-mockable-ble-transport-interface.md) | Define a mockable transport interface in `platform_shims/android_ble/` alongside a Rust trainer FSM for hardware-free CI and deterministic UI testing. |
