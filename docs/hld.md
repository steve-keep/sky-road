# High-Level Design: SolRide Mallorca (MVP)

**Status:** Draft v1.1  
**Related Doc:** `Solride Mallorca Mvp Prd (1).md`  
**Primary Target:** Android (Phone + Android TV, Tier-1 MVP)  
**Deferred / Gated Target:** iPadOS & Apple TV (tvOS, Phase 1b — gated on Week-1 spike)

---

## 1. Architecture Overview & Guiding Principles

SolRide Mallorca splits cleanly into a **thin presentation shell** (Godot 4.3+ Mobile renderer), a **platform-minimal BLE transport shim** (Kotlin AAR for Android/TV; Swift XCFramework later for iPadOS/tvOS), a **self-contained Rust core** (`solride_core` via `gdext`), and a **universal Plugin System** that makes every visual, mechanical, and environmental layer of the world swappable.

### Core Principles
1. **Everything is a Plugin (Endless Customisation):** Terrain biomes, bikes/avatars, skyboxes/lighting, props/foliage, audio, HUD themes, and even gameplay modifiers are loaded through strict plugin contracts against a stable geometry and physics spine. Swapping real-world Mallorca into a Sci-Fi neon planet or replacing every road bike with penny-farthings requires *only* registering and activating a plugin—zero changes to `solride_core`, route splines, or FTMS logic.
2. **Smooth frame pacing first:** Simulation, BLE decoding, segment tracking, and grade smoothing run on a dedicated Rust background worker/actor (50–60 Hz fixed tick) and publish immutable snapshots to Godot's render thread via a lock-free ring buffer. Neither BLE stalls nor JNI/GC jitter can hitch the camera.
3. **Maximum logic in `solride_core`:** Platform shims perform *only* OS permission checks, Bluetooth radio scanning/GATT transport, and per-link operation serialization. All FTMS protocol decoding, retry/backoff policy, physics, segment matching, challenge progress, and persistence stay portable inside Rust.
4. **Offline-first & zero-login:** All four Mallorca routes, default plugins, and local challenges ship inside the app package. Zero backend calls are required to launch, pair, ride, and save results.
5. **Privacy, Fair-Play & Phase 2+ seams:** Data models separate private hardware/device telemetry from shareable ride summaries (defaulting visibility to `only_me`), tag `VirtualDemo` efforts distinctly for future leaderboards, and stub `AuthClient`, `SocialClient`, `ModerationClient`, and `EconomyClient` traits cleanly without premature backend infrastructure.

---

## 2. System Context & Runtime Topology

```mermaid
flowchart TB
    subgraph OS["Native Platform Layer (Kotlin AAR — Android/TV)"]
        PERM["BLE Permissions & Settings Deep-Link"]
        SCAN["BluetoothLeScanner / Auto-Reconnect Trigger"]
        GATT["BluetoothGatt + Serialized Op Queue"]
    end

    subgraph CORE["Rust Shared Core (solride_core / gdext)"]
        FFI["Typed FFI / Bounded Channel"]
        FTMS["FTMS 0x1826 Parser & Control Point Encoder"]
        VS["Virtual Shifting Engine (24 Gears)"]
        SMOOTH["Grade EMA Smoother & 1–2 Hz Rate Limiter"]
        PHYS["Fixed-Step Physics Actor (50–60 Hz)"]
        SEG["Segment Tracker (PRs & 90-Day Consistency)"]
        CHAL["Monthly Challenge Evaluator"]
        LOADER["Route Chunk Loader (.bin -> ENU arrays)"]
        STORE["Local Storage (SQLite / JSON)"]
        STUBS["Future Traits (Auth / Social / Moderation / Economy)"]
    end

    subgraph PLUG["Plugin Layer (Hot-Swappable Registries)"]
        PMGR["Plugin Manager & Manifest Resolver"]
        P_TERR["Terrain & Biome Plugins (e.g. Mallorca / Sci-Fi)"]
        P_BIKE["Vehicle & Rider Plugins (e.g. Road Bike / Penny-Farthing)"]
        P_ATMOS["Sky, Lighting & Weather Plugins"]
        P_PROP["Props, Audio & HUD Skin Plugins"]
    end

    subgraph GODOT["Godot 4.3+ Presentation Layer"]
        BRIDGE["Snapshot Consumer (_process)"]
        WORLD["3D World, 3-Chunk Window & Locked Chase Cam"]
        UI["10-Foot WCAG AA HUD, Segment Banner & Effort Ledger"]
    end

    SCAN -->|Device descriptors| FFI
    GATT -->|Raw GATT byte notifications| FFI
    FFI -->|SIM writes <= 2 Hz| GATT
    FFI --> FTMS
    FTMS --> PHYS
    VS --> PHYS
    PHYS --> SMOOTH
    PHYS --> SEG
    SMOOTH --> FFI
    LOADER --> PHYS
    LOADER -->|Abstract spline, grade & surface tags| WORLD
    PMGR --> P_TERR & P_BIKE & P_ATMOS & P_PROP
    P_TERR & P_BIKE & P_ATMOS & P_PROP -->|Resolved scenes, materials & rigs| WORLD
    PHYS -->|Lock-free Snapshot Ring Buffer| BRIDGE
    SEG --> BRIDGE
    BRIDGE --> WORLD
    BRIDGE --> UI
    UI -->|Shift +/-, Demo W, Difficulty, Pause| PHYS
    PHYS -->|On Ride End| SEG
    SEG --> CHAL
    CHAL -->|Persist Session, Efforts & Trophy Case| STORE
```

---

## 3. Component Responsibilities & Boundaries

### 3.1 Universal Plugin Architecture (`plugin_system/`)
To make the world endlessly customisable, `solride_core` and the Godot presentation layer never hardcode concrete art, vehicles, or environment assets. Every route `.bin` chunk emits **semantic data only** (road spline, heightmap, `surface_tag`, prop socket transforms), and active plugins bind concrete 3D/audio/UI implementations to those contracts at load time.

* **Plugin Categories (Slots):**
  * **`terrain`:** Replaces terrain shaders, road ribbon materials, cliff meshes, and ground textures bound to `surface_tag` values (`0=asphalt`, `1=coastal`, `2=tunnel`). *(e.g., Default `mallorca_mediterranean` vs. `scifi_neon_canyon`)*
  * **`vehicle`:** Replaces rider/bike 3D rig, wheel-spin animations, cadence IK targets, shadow blob, and optional visual offsets (seat height, pedal radius) without altering physics rules. *(e.g., `road_bike_default` vs. `penny_farthing`)*
  * **`atmosphere`:** Controls skybox, sun/time-of-day curve, fog, post-processing tint, and particle weather.
  * **`props`:** Maps semantic prop sockets (`tree_slot`, `rock_slot`, `guardrail_slot`) emitted by the route chunk to plugin-supplied MultiMesh instances.
  * **`audio`:** Ambient wind/sea beds, tyre hum by `surface_tag`, shift clicks, and segment entry/PR chimes.
  * **`hud_theme`:** Font, palette, and pill styling tokens implementing the WCAG AA 10-foot contract.
  * **`physics_mod` (Future/Opt-in):** Optional arcade modifiers (low gravity, wind gusts) explicitly isolated from fair-play leaderboard runs.
* **Plugin Manifest (`plugin.toml` / `plugin.json`):**
  * Each plugin ships as a self-contained Godot resource pack (`.pck`) + manifest declaring `id`, `version`, `slot`, `priority` (load order override), `requires` (dependencies), `entry_scene` or `resource_map`, and `sandbox_tier` (`core_asset` | `community_cosmetic`).
* **Resolution & Fallback Rule:**
  * A **Plugin Manager** resolves the active stack (`default_mallorca` base layer -> user-enabled overrides -> route-specific overrides). If a plugin is missing a `surface_tag` or prop socket mapping, it falls back deterministically to the base plugin so a partial theme never crashes a ride.
* **MVP Scope vs. Phase 2+ Readiness:**
  * In **MVP**, all bundled Mallorca art lives inside the default plugin pack (`plugins/mallorca_base.pck`), proving the architecture end-to-end with zero runtime downloads.
  * In **Phase 2+**, the exact same `.pck` + manifest loader powers the cosmetics store, seasonal themes, community mods, and custom bikes/environments without rewriting the engine.

### 3.2 `solride_core` (Rust via `gdext`)
Owns all portable application logic so adding iPadOS/tvOS later requires only a new Swift BLE shim and export template.

* **`ftms/` (Protocol & Link Policy):**
  * Parses Indoor Bike Data (`0x2AD2`) into raw power (W), cadence (RPM), and speed (m/s).
  * Encodes Fitness Machine Control Point (`0x2AD9`) requests (`Request Control`, `Set Indoor Bike Simulation Parameters`).
  * Owns the logical trainer FSM (`Disconnected`, `Scanning`, `Connecting`, `Ready`, `Reconnecting`, `Demo`), exponential backoff timings, and a **1–2 Hz write throttle** to avoid saturating trainer firmware.
* **`shifting.rs` (24-Gear Virtual Shifting):**
  * Maintains `gear_index` (`1..=24`) mapped to a monotonic ratio curve.
  * Translates shift up/down inputs (D-pad Left/Right, gamepad shoulders, or on-screen `-`/`+` buttons) into a resistance/cadence multiplier applied to both physics and trainer SIM grade output.
  * Defines a `ShiftInputSource` trait so BLE shifting controllers can plug in later without altering physics.
* **`physics.rs` (Fixed-Step Simulation Actor):**
  * Runs on a dedicated worker thread at a fixed timestep (50–60 Hz, decoupled from render fps).
  * Computes velocity, momentum, aero drag (CdA), rolling resistance, rider mass, smoothed road grade, and virtual gear offset.
  * Applies **grade EMA smoothing & rate clamping (<= 2% / s)** before sending target grade to `ftms/`.
  * In mid-ride BLE drop scenarios, smoothly decays cyclist speed while the reconnect banner stays non-blocking.
  * Supports `Demo / Virtual Cadence` mode (default 150 W, nudged via Up/Down) using the exact same physics pipeline, tagging all resulting samples as `VirtualDemo`.
* **`segments.rs` (Climb Segments & Consistency Engine):**
  * Detects rider entry/exit across embedded `RouteSegment[]` start/end spline distances.
  * Tracks live elapsed time and real-time delta vs. local personal record (PR).
  * Computes rolling **90-day effort counts** per segment (foundation for Phase 2+ "Local Legend" / Consistency Crown).
* **`challenges.rs` (Local Monthly Challenges & Trophy Case):**
  * Evaluates `RideSession` totals against active `ChallengeProgress` rules (`distance_m`, `moving_s`, `elevation_m`, `ride_count`).
  * Marks challenges complete and unlocks Trophy Case badges locally.
* **`route_loader.rs` (Binary Chunk Reader):**
  * Reads preprocessed 1 km `.bin` route chunks into immutable Rust structs (ENU spline points, raw/smoothed grade, semantic `surface_tag`, heightmap strip, prop socket transforms).
* **`storage.rs` (MVP Persistence):**
  * Persists `rider_prefs`, `active_plugins`, `ride_sessions`, `segment_efforts`, and `challenge_progress` to SQLite (`rusqlite`) or JSON in app-private storage.
* **`traits_future.rs`:**
  * Stubs `SessionRepository`, `AuthClient`, `SocialClient`, `ModerationClient`, and `EconomyClient` with no-op local implementations for MVP.

### 3.3 Native BLE Shims (`platform_shims/`)
* **Android / Android TV (`android_ble`, Kotlin AAR):**
  * Handles `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT` runtime permissions and OS Settings deep-links.
  * Exposes a **per-link serialized GATT operation queue** (`ArrayDeque` / single-consumer channel) ensuring CCCD descriptor writes finish before `0x2AD9` control-point writes, preventing race conditions on trainer firmware.
  * Tolerates rejection on non-critical optional characteristics without tearing down the link.
  * Hands raw byte payloads to `solride_core` over a typed JNI/FFI bridge; never mutates Godot scene nodes directly.
* **Apple (`apple_ble`, Swift XCFramework — Phase 1b):**
  * Deferred behind Android MVP. Will implement the identical CoreBluetooth contract limited to **1 concurrent FTMS peripheral** to respect tvOS Bluetooth limits alongside the Siri Remote.

### 3.4 Godot 4.3+ App (`godot_app/`)
* **Plugin Host & Scene Builder:** Loads active `.pck` plugins via `ProjectSettings.load_resource_pack()`, resolves slot bindings via the Plugin Manager, and instantiates the active `vehicle`, `terrain`, `atmosphere`, `props`, and `hud_theme` nodes.
* **Single Visual Tier (MVP):** One balanced stylized preset targeting **60 fps** on mid-tier Android phones, tablets, and Android TV. Automatically engages dynamic resolution / shadow reduction and a **30 fps floor** if sustained thermal throttling is reported.
* **Locked Chase Camera:** Single camera positioned behind the rider spline tangent with gentle pitch/banking interpolation and collision clearance against steep cliff walls.
* **10-Foot WCAG AA HUD & Focus Graph:**
  * Safe-area `AppShell` enforcing 5% TV overscan margins.
  * >= 4.5:1 text contrast on semi-opaque dark pills; >= 3:1 focus rings (3px outline + subtle 1.04 scale) across Home Hub, Trainer Drawer, Pause, and Ride Summary.
  * `tabular-nums` on all speed, power, time, and elevation metrics; non-color cues (`Z1`–`Z5` labels, arrows, crown/laurel glyphs).
  * Includes **ChallengeRingStrip** on Home Hub, **SegmentLiveBanner** (top-center elapsed + PR delta) during active climbs, and the **Effort Ledger** `RideSummaryCard` (PRs, 90-day consistency count, Monthly Challenge progress ring, and subtle Phase 2+ social hook slot).

---

## 4. Threading & Data Flow Sequence

```mermaid
sequenceDiagram
    participant BLE as Kotlin BLE Shim (GATT Queue)
    participant Core as Rust Worker Actor (50–60 Hz)
    participant Ring as Lock-Free Snapshot Buffer
    participant Godot as Godot Main Thread (_process)
    participant Plug as Active Plugins (Bike/Terrain/Audio)

    BLE->>Core: Raw 0x2AD2 bytes (power, cadence, speed)
    Core->>Core: Parse FTMS, step physics + 24-gear ratio
    Core->>Core: Update Segment tracker & EMA smooth grade (<= 2%/s)
    Core->>Ring: Publish immutable RideSnapshot
    Godot->>Ring: Read latest snapshot (zero lock)
    Godot->>Plug: Drive bike cadence/wheel spin, surface audio & HUD
    opt Every 500–1000 ms (1–2 Hz cap)
        Core->>BLE: Enqueue 0x2AD9 SIM grade write
    end
```

---

## 5. Offline Route Pipeline & Chunk Format

Four bundled Mallorca routes are preprocessed at build time by `solride_map_cli` (Rust) using OpenStreetMap centerlines and Copernicus DEM GLO-30 (with SRTM fallback), preserving required ODbL attribution inside `RouteMeta`:
1. `coastal_intro` — Coastal Intro Loop
2. `coll_de_soller` — Coll de Sóller
3. `cap_de_formentor` — Cap de Formentor
4. `sa_calobra` — Sa Calobra

### Chunking Strategy (MVP Default)
* **Chunk length:** **1 km** per compressed `.bin` chunk (`res://routes/<route_id>/chunk_XX.bin`).
* **Contents per chunk (Plugin-Agnostic):**
  * `RouteSample[]` array (ENU coordinates in local meters, cumulative distance, raw grade %, smoothed grade %, semantic `surface_tag`).
  * Embedded `RouteSegment[]` start/end boundary markers for Climb Segments.
  * Corridor heightmap strip + road ribbon geometry (vertex positions, normals, UVs — *no* hardcoded textures or materials).
  * Semantic **prop socket transforms** (`socket_type`, position, yaw, scale) so any `props` plugin can populate trees, alien monoliths, or sci-fi beacons without touching route data.
* **Runtime Streaming Window:**
  * Maximum **3 chunks resident** in memory (previous, current, next) — target budget **30–60 MB RAM** on mid-tier Android.
  * Chunks are decoded on a background thread and bound to active plugin materials/MultiMeshes before attaching to the SceneTree, keeping route load time **< 3 seconds**.

---

## 6. Local Persistence Schema (MVP)

Write-on-save/end-of-ride persistence via SQLite (`rusqlite`) or JSON in app-private storage:

* **`rider_prefs`:** `rider_weight_kg`, `resistance_difficulty_pct`, `unit_system` (`km` | `mi`), `last_trainer_id`, `last_trainer_name`.
* **`active_plugins`:** Ordered list of enabled plugin manifests (`slot`, `plugin_id`, `priority`).
* **`ride_sessions`:** `id` (UUIDv4), `route_id`, `started_at_iso`, `duration_s`, `distance_m`, `elevation_gain_m`, `avg_power_w`, `max_power_w`, `completed`, `visibility` (default `only_me`), plus nullable Phase 2+ columns (`account_id`, `club_event_id`, `kudos_count`, `xp_awarded`).
* **`segment_efforts`:** `id` (UUIDv4), `segment_id`, `session_id`, `elapsed_s`, `avg_power_w`, `recorded_at_iso`, `is_personal_record`, `flagged_status` (`clean` | `flagged` | `cleared`), `telemetry_source` (`ftms_trainer` | `virtual_demo`).
* **`challenge_progress`:** `challenge_id`, `title`, `metric_type`, `target_value`, `current_value`, `is_completed`, `completed_at_iso`.

---

## 7. Non-Functional Requirements & Guardrails

| Concern | Target / Strategy |
| --- | --- |
| **Cold Launch to Home Hub** | <= 4 s (zero network calls, airplane-mode safe). |
| **Route Load Time** | <= 3 s (progressive chunk 0 + elevation silhouette + active plugin bind). |
| **Frame Rate & Thermals** | 60 fps target; single stylized tier with dynamic resolution + 30 fps thermal floor. |
| **Plugin Safety & Fallback** | Missing/incomplete plugin slots fall back cleanly to `mallorca_base`; no arbitrary native code in cosmetic `.pck` plugins. |
| **BLE Write Rate** | Strictly capped at **1–2 Hz**; serialized per-link GATT queue. |
| **Memory Budget** | 3-chunk sliding window (~30–60 MB route geometry ceiling). |
| **Accessibility** | WCAG AA (>= 4.5:1 text, >= 3:1 focus rings), 5% TV overscan, `tabular-nums`, non-color grade/zone/PR cues. |
| **Privacy & Fair Play** | Private hardware telemetry separated from shareable summaries; `visibility` defaults to `only_me`; `VirtualDemo` efforts excluded from future online leaderboards. |
| **Asset Hygiene** | Manifest-tracked route/art provenance (ODbL + DEM notices) stripped of editor/debug artifacts. |

---

## 8. Suggested Directory Structure Additions

```text
solride/
├── core_rs/solride_core/src/
│   ├── segments.rs          # Segment entry/exit, PR & 90-day counter
│   ├── challenges.rs        # Monthly Challenge progress rules
│   ├── plugin_manifest.rs   # Manifest parser, dependency & fallback resolver
│   └── traits_future.rs     # Auth, Social, Moderation & Economy stubs
└── godot_app/
    ├── plugins/
    │   ├── mallorca_base/   # Default terrain, road_bike, atmosphere, props, audio, hud_theme
    │   └── _examples/       # Smoke-test plugins (e.g. scifi_terrain, penny_farthing)
    └── scripts/
        └── plugin_manager.gd
```

---

## 9. Platform Rollout & Key Risks

1. **Tier-1 (MVP):** Android phones & Android TV 11+ (Kotlin AAR + Godot 4.3+ Mobile renderer + `solride_core` + `mallorca_base` plugin pack).
2. **Tier-2 (Phase 1b Gate):** iPadOS 16+ & Apple TV (tvOS 16+). Requires a dedicated Week-1 CI spike proving Rust nightly `build-std` + `gdext` + CoreBluetooth 1-peripheral FTMS on Apple TV hardware; fall back to `godot-cpp` only if tvOS toolchain friction blocks CI.
3. **Key Technical Risks:**
   * **Plugin shader / draw-call bloat:** Community or seasonal plugins (e.g., dense Sci-Fi emissives) could break the 60 fps mobile thermal budget. *Mitigation:* Enforce material/triangle budget validation in the plugin packager and keep the automatic 30 fps thermal fallback active.
   * **Trainer firmware quirks:** Mitigated by serialized GATT op queues, 1–2 Hz write caps, and tolerant optional-characteristic handling.
   * **Switchback grade spikes (Sa Calobra):** Mitigated by offline DEM smoothing in `solride_map_cli` *plus* runtime EMA clamping (<= 2% / s).
   * **Fair play on custom physics plugins:** Mitigated by tagging any run with an active `physics_mod` plugin or `VirtualDemo` source so it cannot enter competitive online leaderboards in Phase 2+.
