# High-Level Design: SolRide Mallorca (MVP)

**Status:** Draft v1.0  
**Related Doc:** `Solride Mallorca Mvp Prd.md`  
**Primary Target:** Android (Phone + Android TV, Tier-1 MVP)  
**Deferred / Gated Target:** iPadOS & Apple TV (tvOS, Phase 1b — gated on Week-1 spike)

---

## 1. Architecture Overview & Guiding Principles

SolRide Mallorca splits cleanly into a **thin presentation shell** (Godot 4.3+ Mobile renderer), a **platform-minimal BLE transport shim** (Kotlin AAR for Android/TV; Swift XCFramework later for iPadOS/tvOS), and a **self-contained Rust core** (`solride_core` via `gdext`) that owns all domain logic, state machines, simulation physics, virtual shifting, packet parsing, route loading, and local persistence.

### Core Principles
1. **Smooth frame pacing first:** Simulation, BLE decoding, and grade smoothing run on a dedicated Rust background worker/actor (50–60 Hz fixed tick) and publish immutable snapshots to Godot's render thread via a lock-free ring buffer. Neither BLE stalls nor JNI/GC jitter can hitch the camera.
2. **Maximum logic in `solride_core`:** Platform shims perform *only* OS permission checks, Bluetooth radio scanning/GATT transport, and per-link operation serialization. All FTMS protocol decoding, retry/backoff policy, physics, and persistence stay portable inside Rust.
3. **Offline-first & zero-login:** All four Mallorca routes ship inside the app package as preprocessed binary chunks. Zero backend calls are required to launch, pair, ride, and save results.
4. **Phase 2+ seams without premature infra:** Auth, multiplayer lobbies, clubs, and cosmetics are represented solely as stubbed Rust traits (`AuthClient`, `SocialClient`, `EconomyClient`).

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
        LOADER["Route Chunk Loader (.bin -> ENU arrays)"]
        STORE["Local Storage (SQLite / JSON)"]
        STUBS["Future Traits (Auth / Social / Economy)"]
    end

    subgraph GODOT["Godot 4.3+ Presentation Layer"]
        BRIDGE["Snapshot Consumer (_process)"]
        WORLD["3D World, 3-Chunk Window & Locked Chase Cam"]
        UI["10-Foot WCAG AA HUD & D-Pad Focus Graph"]
    end

    SCAN -->|Device descriptors| FFI
    GATT -->|Raw GATT byte notifications| FFI
    FFI -->|SIM writes <= 2 Hz| GATT
    FFI --> FTMS
    FTMS --> PHYS
    VS --> PHYS
    PHYS --> SMOOTH
    SMOOTH --> FFI
    LOADER --> PHYS
    LOADER -->|Prepared mesh/spline buffers| WORLD
    PHYS -->|Lock-free Snapshot Ring Buffer| BRIDGE
    BRIDGE --> WORLD
    BRIDGE --> UI
    UI -->|Shift +/-, Demo W, Difficulty, Pause| PHYS
    PHYS -->|On Ride End| STORE
```

---

## 3. Component Responsibilities & Boundaries

### 3.1 `solride_core` (Rust via `gdext`)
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
  * Supports `Demo / Virtual Cadence` mode (default 150 W, nudged via Up/Down) using the exact same physics pipeline.
* **`route_loader.rs` (Binary Chunk Reader):**
  * Reads preprocessed 1 km `.bin` route chunks into immutable Rust structs (ENU spline points, raw/smoothed grade, surface tags, heightmap strip, prop placements).
* **`storage.rs` (MVP Persistence):**
  * Persists `riderPrefs` (weight, difficulty %, units, last trainer UUID) and completed/ended `RideSession` records directly to SQLite (or JSON) on ride finish/exit. Append-only crash-recovery checkpoints are deferred to Phase 2+.
* **`traits_future.rs`:**
  * Stubs `SessionRepository`, `AuthClient`, `SocialClient`, and `EconomyClient` with no-op local implementations for MVP.

### 3.2 Native BLE Shims (`platform_shims/`)
* **Android / Android TV (`android_ble`, Kotlin AAR):**
  * Handles `BLUETOOTH_SCAN` / `BLUETOOTH_CONNECT` runtime permissions and OS Settings deep-links.
  * Exposes a **per-link serialized GATT operation queue** (`ArrayDeque` / single-consumer channel) ensuring CCCD descriptor writes finish before `0x2AD9` control-point writes, preventing race conditions on trainer firmware.
  * Tolerates rejection on non-critical optional characteristics without tearing down the link.
  * Hands raw byte payloads to `solride_core` over a typed JNI/FFI bridge; never mutates Godot scene nodes directly.
* **Apple (`apple_ble`, Swift XCFramework — Phase 1b):**
  * Deferred behind Android MVP. Will implement the identical CoreBluetooth contract limited to **1 concurrent FTMS peripheral** to respect tvOS Bluetooth limits alongside the Siri Remote.

### 3.3 Godot 4.3+ App (`godot_app/`)
* **Single Visual Tier (MVP):** One balanced stylized Mediterranean preset targeting **60 fps** on mid-tier Android phones, tablets, and Android TV. Automatically engages dynamic resolution / shadow reduction and a **30 fps floor** if sustained thermal throttling is reported.
* **Locked Chase Camera:** Single camera positioned behind the rider spline tangent with gentle pitch/banking interpolation and collision clearance against steep cliff walls. No free-cam or camera-switching ring in MVP.
* **10-Foot WCAG AA HUD & Focus Graph:**
  * Safe-area `AppShell` enforcing 5% TV overscan margins.
  * >= 4.5:1 text contrast on semi-opaque dark pills; >= 3:1 focus rings (3px outline + subtle 1.04 scale) across Home Hub, Trainer Drawer, Pause, and Ride Summary.
  * Non-color cues for grade arrows and power zone labels (`Z1`–`Z5`).
  * `Back` opens Pause mid-ride rather than exiting abruptly.

---

## 4. Threading & Data Flow Sequence

```mermaid
sequenceDiagram
    participant BLE as Kotlin BLE Shim (GATT Queue)
    participant Core as Rust Worker Actor (50–60 Hz)
    participant Ring as Lock-Free Snapshot Buffer
    participant Godot as Godot Main Thread (_process)

    BLE->>Core: Raw 0x2AD2 bytes (power, cadence, speed)
    Core->>Core: Parse FTMS, step physics + 24-gear ratio
    Core->>Core: EMA smooth grade (<= 2%/s)
    Core->>Ring: Publish immutable RideSnapshot
    Godot->>Ring: Read latest snapshot (zero lock)
    Godot->>Godot: Interpolate rider, locked chase cam, HUD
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
* **Contents per chunk:**
  * `RouteSample[]` array (ENU coordinates in local meters, cumulative distance, raw grade %, smoothed grade %, surface tag: asphalt / coastal / tunnel).
  * Corridor heightmap strip + road ribbon vertices (precomputed off-device so Android never synthesizes terrain geometry at runtime).
  * Lightweight static prop transform list (rocks, Mediterranean flora, guardrails).
* **Runtime Streaming Window:**
  * Maximum **3 chunks resident** in memory (previous, current, next) — target budget **30–60 MB RAM** on mid-tier Android.
  * Chunks are decoded on a background thread and handed to Godot as prepared vertex/index buffers before attaching to the SceneTree, keeping route load time **< 3 seconds** and avoiding main-thread hitches during switchbacks.

---

## 6. Local Persistence Schema (MVP)

Simple write-on-save/end-of-ride persistence via SQLite (`rusqlite`) or JSON in app-private storage:

* **`rider_prefs`:** `rider_weight_kg`, `resistance_difficulty_pct`, `unit_system` (`km` | `mi`), `last_trainer_id`, `last_trainer_name`.
* **`ride_sessions`:** `id` (UUIDv4), `route_id`, `started_at_iso`, `duration_s`, `distance_m`, `elevation_gain_m`, `avg_power_w`, `max_power_w`, `completed`, plus nullable Phase 2+ columns (`account_id`, `club_event_id`, `xp_awarded`).

---

## 7. Non-Functional Requirements & Guardrails

| Concern | Target / Strategy |
| --- | --- |
| **Cold Launch to Home Hub** | <= 4 s (zero network calls, airplane-mode safe). |
| **Route Load Time** | <= 3 s (progressive chunk 0 + elevation silhouette). |
| **Frame Rate & Thermals** | 60 fps target; single stylized tier with dynamic resolution + 30 fps thermal floor. |
| **BLE Write Rate** | Strictly capped at **1–2 Hz**; serialized per-link GATT queue. |
| **Memory Budget** | 3-chunk sliding window (~30–60 MB route geometry ceiling). |
| **Accessibility** | WCAG AA (>= 4.5:1 text, >= 3:1 focus rings), 5% TV overscan, non-color grade/zone cues. |
| **Asset Hygiene** | Manifest-tracked route/art provenance (ODbL + DEM notices) stripped of editor/debug artifacts. |

---

## 8. Platform Rollout & Key Risks

1. **Tier-1 (MVP):** Android phones & Android TV 11+ (Kotlin AAR + Godot 4.3+ Mobile renderer + `solride_core`).
2. **Tier-2 (Phase 1b Gate):** iPadOS 16+ & Apple TV (tvOS 16+). Requires a dedicated Week-1 CI spike proving Rust nightly `build-std` + `gdext` + CoreBluetooth 1-peripheral FTMS on Apple TV hardware; fall back to `godot-cpp` only if tvOS toolchain friction blocks CI.
3. **Key Technical Risks:**
   * **Trainer firmware quirks:** Mitigated by serialized GATT op queues, 1–2 Hz write caps, and tolerant optional-characteristic handling.
   * **Thermal throttling on long indoor rides:** Mitigated by single low-overdraw stylized shader tier, baked route geometry, and automatic 30 fps fallback.
   * **Switchback grade spikes (Sa Calobra):** Mitigated by offline DEM smoothing in `solride_map_cli` *plus* runtime EMA clamping (<= 2% / s).
