# PRD: Mallorca Indoor Cycling Game (SolRide MVP)

Working-title Product Requirements Document for a stylized, community-first indoor cycling game built with Godot 4 and a shared Rust core, scoped to a zero-login MVP across mobile and TV.

| Target Platforms | MVP Login Gates | Bundled Mallorca Routes | Frame Rate Goal |
| --- | --- | --- | --- |
| 4 (Android, iPad, Android TV, Apple TV) | 0 | 4 | 60 fps (30 fps thermal fallback) |

## 1. Overview

**Feature / Project Name:** SolRide Mallorca (working title)

**Problem Statement:**
Existing indoor cycling apps chase dry, photo-real simulation with heavy onboarding, mandatory subscriptions, and cluttered telemetry HUDs that intimidate casual riders. Smart-trainer owners who want a fun, low-friction ride on a living-room TV or tablet face too many account walls before turning a pedal—and once they finish a ride, solo efforts rarely translate into ongoing motivation or community momentum.

**Proposed Solution:**
An online, stylized indoor cycling game set on real-world Mallorca—positioned as the "Fortnite of indoor cycling"—built around arcade-forward visuals, play-to-earn / pay-to-unlock progression, and social communities. MVP strips away accounts and lobbies so riders launch, pair a BLE smart trainer (or enter demo cadence mode), pick one of four predetermined Mallorca routes, and ride immediately. Underneath the hood, MVP adopts proven endurance-community mechanics locally—named **Climb Segments** with personal records, a **Consistency Crown** (rolling 90-day effort tracking), **Monthly Route Challenges** with progress rings, and effort-first **Ride Summary** cards—so Phase 2+ online feeds, Clubs, Group Events, and leaderboards drop straight onto a battle-tested core.

**AI Build Summary:**
> Build a Godot 4 3D indoor cycling game paired with a shared Rust GDExtension core (`solride_core`) targeting Android phones, iPads, Android TV, and Apple TV. MVP requires zero login, zero backend, and offline-first bundled Mallorca routes preprocessed from OpenStreetMap + Copernicus DEM GLO-30 into compact binary chunks. Implement BLE FTMS trainer discovery/control (plus simulated cadence fallback), fixed-timestep cycling physics with smoothed gradient resistance, four predetermined routes (Coastal Intro Loop, Coll de Sóller, Cap de Formentor, Sa Calobra) with embedded named segments, local PR & rolling 90-day consistency tracking, local monthly challenges, D-pad TV focus navigation, and WCAG AA 10-foot HUD readability. Stub auth, activity feeds (kudos/comments), multiplayer lobbies, clubs/events/RSVPs, fair-play flagging, and cosmetics interfaces cleanly for Phase 2+ without building server features now.

## 2. Goals & Success Metrics

**Primary Goal:** Validate that a casual rider can go from cold app launch to pedaling a stylized Mallorca climb with real-time trainer resistance in under 60 seconds, with zero account friction, and feel motivated to return via segment PRs and consistency goals.

**Success Metrics (MVP beta):**
- **Time to first pedal stroke:** Median < 60 seconds from launch to active ride (trainer paired or demo mode started).
- **BLE pairing completion:** >= 90% of FTMS smart-trainer pairing attempts succeed on first try without app restart.
- **Session completion & stability:** >= 80% of started rides complete cleanly without crash, OOM, or thermal shut-down on mid-tier Android phones, iPads, Android TV, and Apple TV.
- **Local retention hook (D7):** >= 40% of beta riders complete a second ride or chase a Segment PR / Monthly Challenge milestone within 7 days.

**Phase 2+ Community Success Targets (North Star):**
- **Social Activation (D7):** >= 60% of opted-in riders give/receive peer recognition (kudos), follow >= 3 riders, or join >= 1 Club within 7 days of their first online ride.
- **Sustained Habit (W4/W8):** Riders participating in >= 1 Club Event RSVP, Challenge, or Segment chase per month show >= 1.8x 90-day retention compared to solo-only riders.
- **Trust & Fair Play:** < 0.5% of published leaderboard efforts receive fair-play flags (anomalous power/cadence/trainer spikes).

**Anti-goals:**
- Not chasing photo-real simulation, pro-peloton drafting physics, or live turn-by-turn outdoor GPS navigation in MVP.
- Not building live multiplayer lobbies, authentication, cloud saves, 1:1 direct messaging, clubs, or monetization stores before core ride feel is proven.
- Not supporting free-roam arbitrary map routing, GPS/GPX user uploads, or ANT+ dongles in MVP.
- Not enabling passive proximity tracking or public profile exposure without explicit opt-in consent when social features launch in Phase 2+.

## 3. Scope & Constraints

**In scope (MVP):**
- Zero-login launch directly into Trainer/Route hub.
- BLE FTMS smart-trainer pairing, auto-reconnect, ERG-off SIM resistance, & Demo/Virtual Cadence fallback.
- 4 bundled Mallorca routes built from OSM + open DEM (Coastal Intro Loop, Coll de Sóller, Cap de Formentor, Sa Calobra) with embedded **named Climb Segments**.
- Stylized 3D cyclist, dynamic time-of-day sky, distance/power/cadence/grade HUD with **Segment approach/live banners**.
- Effort-first local **Ride Summary** with PRs, rolling 90-day **Consistency Count** (local "Local Legend" foundation), and **Monthly Challenge** progress rings.
- Local ride history, personal bests, and **Trophy Case** (SQLite/JSON).
- D-pad/TV remote navigation & touch controls.
- Stubbed API/trait boundaries for Phase 2+ social feed (kudos/comments), clubs, events/RSVPs, fair-play moderation, and economy.

**Out of scope (Phase 2+):**
- User accounts, OAuth, SSO, cloud sync, and third-party fitness platform export.
- Online Activity Feed with kudos, threaded comments, group-ride auto-detection, and opt-in proximity replay.
- Real-time multiplayer lobbies, ghost pacers, voice/text chat (no 1:1 DMs planned; async comments & club announcements cover coordination).
- Community Clubs (pinned announcements, posts, roles), scheduled Group Events with RSVPs & `.ics` calendar export, and filtered Segment Leaderboards.
- Play-to-earn / pay-to-unlock cosmetic shop, season passes, avatar customization.
- Structured workout/ERG mode, power-meter-only fusion, heart-rate straps (nice-to-have later).

**Technical constraints:**
- **Platforms:** Android 10+ phones, iPadOS 16+, Android TV 11+, Apple TV (tvOS 16+).
- **Auth:** None in MVP (local UUID only).
- **Privacy & Safety Defaults (Phase 2+ Ready):** Even in MVP, data models separate private hardware/device telemetry from shareable ride summaries. Any future outdoor/location or proximity features must default strictly to opt-out (`no_one`).
- **Accessibility:** WCAG AA contrast (>= 4.5:1 text, >= 3:1 UI/focus rings) plus non-color cues for grade, power zones, RSVP/challenge states, and rank.
- **Offline:** 100% offline-first; routes, segments, and local challenges bundled in app package.
- **Performance:** 60 fps target (30 fps battery/thermal fallback floor); BLE resistance write rate capped at 1–2 Hz to avoid saturating trainer firmware.

## 4. Jobs to Be Done (JTBD)

| Priority | Job Statement |
| --- | --- |
| 1 | When I finish work and want a quick indoor spin, I want to launch the app and hit a fun Mallorca ride immediately, so I can start sweating without signing in or navigating menus. |
| 2 | When I pair my smart trainer on a phone, tablet, or TV, I want reliable resistance that matches the visible hills smoothly, so the ride feels physical and engaging rather than jarring. |
| 3 | When I don't have a trainer nearby (or I'm testing the app), I want to ride in a virtual cadence demo mode, so I can preview routes and visuals before setting up hardware. |
| 4 | When I ride the same Mallorca routes every week, I want to benchmark myself on named Climb Segments and earn recognition for sheer consistency (rolling 90-day efforts & monthly targets), so routine spins stay rewarding even when I'm not setting all-time speed records. |
| 5 | When I organize group rides or join an online community later (Phase 2+), I want shared Clubs, pinned announcements, Group Events with RSVPs, and fair-play-verified leaderboards built on the same core experience, so my friends and club stay engaged without chasing group chats. |

## 5. User Stories

| ID | Role | Action & Benefit | JTBD Ref |
| --- | --- | --- | --- |
| US1 | Casual rider | I want to launch directly into a home hub with no login, so that I can start a ride in seconds. | J1 |
| US2 | Trainer owner | I want to scan, pair, and auto-reconnect a BLE FTMS smart trainer with clear OS permission prompts, so that setup never stalls. | J2 |
| US3 | New visitor | I want to start any route in Demo / Virtual Cadence mode when no trainer is detected, so that I can explore immediately. | J3 |
| US4 | Casual rider | I want to pick from 4 iconic Mallorca routes showing distance, elevation, difficulty, and key Climb Segments, so that I can match my mood and time. | J1, J4 |
| US5 | TV rider | I want to navigate every screen and control demo cadence/camera using only a D-pad / TV remote with clear focus states, so that I don't need a mouse or phone. | J1, J2 |
| US6 | Trainer owner | I want to feel smooth, realistic-enough hill resistance and see high-contrast 10-foot HUD metrics + live Segment progress cues during the ride, so that climbs feel fair and readable across a room. | J2, J4 |
| US7 | Casual rider | I want to pause, handle mid-ride BLE disconnects gracefully, and view an effort-first Ride Summary (PRs, 90-day consistency count, Monthly Challenge ring, and future-ready social/club hooks), so that my effort isn't lost and feels rewarding. | J2, J4, J5 |
| US8 | Returning rider | I want to see my earned Monthly Challenge badges and rolling 90-day segment effort counts on the Home Hub, so that consistency is rewarded alongside raw wattage. | J4 |

## 6. Proposed Experience

**Design Direction:**
Sun-drenched, stylized Mediterranean aesthetic—bold cel/painterly cliffs, turquoise coves, terracotta rooftops, and crisp silhouette readability—prioritizing arcade clarity over simulation clutter. Ride Summary and Home Hub cards borrow an **Effort Ledger** mentality: put the *human + route + tabular key numbers (`tabular-nums`)* first, keeping social/reward chrome clean and scannable. Every UI surface works at both arm's length (phone/iPad) and 10 feet (TV couch/bike trainer).

**Key Screens / States:**
- **Boot / Home Hub:** Auto-lands straight on Route Carousel + compact Trainer Status pill (no login screen). Subtle secondary strip displays active **Monthly Challenge progress ring** and recent **Trophy Case** count. Primary CTA: *Start Ride*.
- **Trainer Pairing Drawer:** Live FTMS device list with signal-strength bars, last-paired shortcut, and *Continue in Demo Mode* escape hatch.
- **Empty State (no trainer):** Explains Bluetooth requirements plainly, shows a 1-tap/OK *Start Demo Ride* button, and links to troubleshooting hints (wake trainer by pedaling, disable competing app).
- **Error States:** OS permission denied (Android `BLUETOOTH_SCAN`/`CONNECT` or iOS/tvOS Bluetooth) with deep-link to system Settings; mid-ride BLE drop triggers non-blocking banner, holds cyclist rolling at decaying speed, and auto-retries with exponential backoff.
- **Loading State:** Progressive route chunk reveal with Mallorca elevation-profile silhouette, named Climb Segment highlights, and route facts while 3D terrain instantiates (< 3s target).
- **Active Ride HUD (10-foot):** Bottom-center compact elevation mini-profile (showing next Segment pin); top-left Speed/Distance/Time; top-right Watts/Cadence/Power Zone badge; bottom-right Grade % pill with directional arrow + trainer icon. When inside a named Segment, a clean non-blocking top-center pill shows Segment Name, elapsed time, and delta vs. local PR. High-contrast semi-opaque dark pills (>= 4.5:1) kept inside 5% TV overscan safe area.
- **Ride Summary (Effort Ledger):** Tabular distance, elapsed time, avg/max watts, elevation gained, matched **Climb Segments** list with PR / 90-day Consistency badge, **Monthly Challenge** progress ring increment, and subtle future preview slot for Phase 2+ Kudos / Club share / XP (no dark patterns).

**Interaction Model:**
- **Primary flow:** Launch -> Trainer pill auto-connects (or Demo) -> D-pad/tap route -> Ride (hit named Segments) -> Effort Ledger Summary -> Ride again.
- **TV Remote / D-pad:** Spatial focus rings (3px high-contrast accent + subtle scale 1.04) on every interactive control; `Back` pauses or closes drawer (never exits mid-ride without confirmation). In Demo mode, Up/Down nudges virtual wattage.

**Accessibility Notes:**
- **Color contrast & scale:** WCAG AA contrast (>= 4.5:1 text, >= 3:1 UI/focus rings). Minimum 13px mobile / 28px+ at 1080p TV equivalent for critical metrics. All speed, power, time, and elevation numbers use tabular numerals (`tabular-nums`).
- **Non-color signaling:** Never rely on color alone for power zones, grade, PR/consistency badges, or challenge completion (pair with text labels Z1–Z5, arrow glyphs, crown/laurel icons, and optional subtle audio/caption cues).
- **Keyboard / D-pad navigation:** Complete focus graph with no dead ends across Home, Pairing Drawer, Pause, and Summary.

**Figma / Design Link:** `[Add link when visual exploration starts]`

## 7. Component Inventory

| Component | Type | Description | Linked Stories |
| --- | --- | --- | --- |
| `AppShell` | Layout | Safe-area aware container (5% TV overscan margins, portrait/landscape tablet support) and focus manager. | US1, US5 |
| `TrainerStatusPill` | Display / Action | Shows Connected (name + signal), Searching, Demo Mode, or Disconnected state; opens pairing drawer. | US2, US3 |
| `TrainerPairingModal` | Modal | Scans FTMS peripherals, handles OS permission error copy, and offers Demo fallback. | US2, US3 |
| `RouteCarousel` | Navigation | Horizontal D-pad/swipeable cards for 4 Mallorca routes with thumbnail, distance, climb, max grade, and key segments. | US4, US5 |
| `ChallengeRingStrip` | Display | Compact Home Hub strip showing active Monthly Challenge progress ring and local Trophy Case badge count. | US8 |
| `ElevationProfileCard` | Display | Mini-chart showing route climb curve, rider dot, named Segment pins, and next steep pitch callout. | US4, US6 |
| `SegmentLiveBanner` | Display | Top-center active climb pill showing segment name, elapsed timer, and live delta vs. personal record. | US6 |
| `RideLoadingOverlay` | Display | Progressive loading screen with route silhouette and tips while 3D chunks stream. | US4 |
| `RideHud` | Display | 10-foot high-contrast overlay: speed, distance, time, watts, cadence, zone label, grade arrow pill. | US6 |
| `DisconnectBanner` | Display | Non-blocking toast during mid-ride BLE drop showing auto-reconnect attempts & manual retry. | US7 |
| `PauseMenuModal` | Modal | Resume, Camera Toggle, Resistance Difficulty slider (50%–100%), End Ride. | US5, US7 |
| `RideSummaryCard` | Display | Effort-first post-ride totals, matched Segment list with PR & 90-day consistency count, Challenge ring update, and Phase 2+ social hook slot. | US7, US8 |
| `FocusRingDecorator` | Navigation | Consistent WCAG AA focus outline & D-pad neighbor wiring for Godot Control nodes. | US5 |

## 8. Data Models

Owned by `solride_core` in Rust and serialized via compact binary (route chunks) or JSON/SQLite (local ride history, segments, challenges & future Phase 2+ API parity). Equivalent TypeScript interfaces are provided alongside for web/AI-prototyping tooling.

### Rust Core Structs

```rust
pub struct RouteMeta {
    pub id: String,                // e.g. "sa_calobra_v1"
    pub name: String,              // Display title
    pub distance_m: f32,           // Total length in meters
    pub elevation_gain_m: f32,     // Cumulative climb (m)
    pub avg_grade_pct: f32,
    pub max_grade_pct: f32,
    pub difficulty: Difficulty,    // Easy | Moderate | Hard | Epic
    pub asset_bundle_path: String, // res://routes/sa_calobra.bin
    pub osm_attribution: String,   // Required ODbL notice
}

pub struct RouteSegment {
    pub id: String,                // e.g. "sa_calobra_knot_climb"
    pub route_id: String,
    pub name: String,              // Display name
    pub start_dist_m: f32,         // Start offset along route spline
    pub end_dist_m: f32,           // End offset along route spline
    pub elevation_gain_m: f32,
    pub avg_grade_pct: f32,
}

pub struct RouteSample {
    pub dist_m: f32,               // Cumulative distance along spline
    pub x: f32, pub y: f32, pub z: f32, // Local meters (ENU origin)
    pub raw_grade_pct: f32,        // DEM slope before smoothing
    pub smoothed_grade_pct: f32,   // Clamped & EMA-smoothed for FTMS
    pub surface_tag: u8,           // 0=asphalt, 1=coastal, 2=tunnel
}

pub struct TrainerDevice {
    pub id: String,                // Platform BLE UUID/address
    pub name: String,
    pub rssi_dbm: i16,
    pub supports_ftms: bool,
    pub supports_sim_grade: bool,
    pub last_connected_iso: Option<String>,
}

pub struct TelemetrySample {
    pub ts_ms: u64,                // Monotonic ride clock
    pub power_w: u16,
    pub cadence_rpm: f32,
    pub speed_mps: f32,
    pub target_grade_pct: f32,
    pub source: TelemetrySource,   // FtmsTrainer | VirtualDemo
}

pub struct SegmentEffort {
    pub id: String,                // UUIDv4
    pub segment_id: String,
    pub session_id: String,
    pub elapsed_s: u32,
    pub avg_power_w: u16,
    pub recorded_at_iso: String,
    pub is_personal_record: bool,
    pub flagged_status: FlagStatus, // Clean | Flagged | Cleared (fair-play ready)
}

pub struct ChallengeProgress {
    pub challenge_id: String,      // e.g. "mallorca_monthly_100km"
    pub title: String,
    pub metric_type: ChallengeMetric, // DistanceM | MovingS | ElevationM | RideCount
    pub target_value: f32,
    pub current_value: f32,
    pub is_completed: bool,
    pub completed_at_iso: Option<String>,
}

pub struct RideSession {
    pub id: String,                // UUIDv4 (local in MVP)
    pub route_id: String,
    pub started_at_iso: String,
    pub duration_s: u32,
    pub distance_m: f32,
    pub elevation_gain_m: f32,
    pub avg_power_w: u16,
    pub max_power_w: u16,
    pub completed: bool,
    // Phase 2+ community & privacy hooks (nullable/defaulted in MVP)
    pub account_id: Option<String>,
    pub visibility: VisibilityLevel, // Everyone | Followers | OnlyMe (local default OnlyMe)
    pub club_event_id: Option<String>,
    pub kudos_count: Option<u32>,
    pub xp_awarded: Option<u32>,
}
```

### TypeScript / JSON Equivalent

```typescript
type Difficulty = 'Easy' | 'Moderate' | 'Hard' | 'Epic';
type TelemetrySource = 'FtmsTrainer' | 'VirtualDemo';
type FlagStatus = 'Clean' | 'Flagged' | 'Cleared';
type VisibilityLevel = 'everyone' | 'followers' | 'only_me';
type ChallengeMetric = 'distance_m' | 'moving_s' | 'elevation_m' | 'ride_count';

interface RouteMeta {
  id: string;
  name: string;
  distance_m: number;
  elevation_gain_m: number;
  avg_grade_pct: number;
  max_grade_pct: number;
  difficulty: Difficulty;
  asset_bundle_path: string;
  osm_attribution: string;
}

interface RouteSegment {
  id: string;
  route_id: string;
  name: string;
  start_dist_m: number;
  end_dist_m: number;
  elevation_gain_m: number;
  avg_grade_pct: number;
}

interface SegmentEffort {
  id: string;
  segment_id: string;
  session_id: string;
  elapsed_s: number;
  avg_power_w: number;
  recorded_at_iso: string;
  is_personal_record: boolean;
  flagged_status: FlagStatus;
}

interface ChallengeProgress {
  challenge_id: string;
  title: string;
  metric_type: ChallengeMetric;
  target_value: number;
  current_value: number;
  is_completed: boolean;
  completed_at_iso: string | null;
}

interface RideSession {
  id: string;
  route_id: string;
  started_at_iso: string;
  duration_s: number;
  distance_m: number;
  elevation_gain_m: number;
  avg_power_w: number;
  max_power_w: number;
  completed: boolean;
  account_id: string | null;
  visibility: VisibilityLevel;
  club_event_id: string | null;
  kudos_count: number | null;
  xp_awarded: number | null;
}
```

## 9. API & Integration Surface

MVP is 100% local/offline; the Rust core defines trait boundaries (`SessionRepository`, `SocialClient`, `ModerationClient`) so Phase 2+ REST/WebSocket backends drop in without touching physics or Godot scenes.

| Phase | Operation / Endpoint | Purpose | Auth Required |
| --- | --- | --- | --- |
| MVP | `local://routes.list()` | Load 4 bundled route manifests, metadata & embedded `RouteSegment[]`. | No |
| MVP | `local://sessions.save(s)` | Persist completed/partial `RideSession` & `SegmentEffort[]` to SQLite/JSON. | No |
| MVP | `local://challenges.list()` | Load monthly local challenges, progress rings & Trophy Case. | No |
| MVP | `local://settings.get/set()` | Store rider weight (kg), resistance scale, unit preference, last trainer ID. | No |
| P2+ | `POST /v1/auth/session` | Optional account sign-in & token refresh. | No |
| P2+ | `GET /v1/feed` & `POST /v1/activities/:id/kudos` | Following/Club activity feed with optimistic kudos & comments. | Yes |
| P2+ | `GET /v1/segments/:id/leaderboard` | Filtered segment leaderboards (Overall, Following, Club, Age/Gender) & 90-day Consistency Crown. | Yes |
| P2+ | `GET /v1/lobbies` & `WS /v1/ride` | Multiplayer lobby join & quantized rider state stream. | Yes |
| P2+ | `GET/POST /v1/clubs` & `/events` | Community clubs, pinned announcements, group rides, RSVPs & `.ics` export. | Yes |
| P2+ | `POST /v1/moderation/reports` | Fair-play flagging (anomalous power/cadence) & content/club moderation queue. | Yes |
| P2+ | `POST /v1/rewards/claim` | Play-to-earn XP & pay-to-unlock cosmetic inventory. | Yes |

**External integrations (MVP):**
- **Bluetooth LE FTMS (`0x1826`):** Indoor Bike Data (`0x2AD2`) read/notify + Fitness Machine Control Point (`0x2AD9`) Set Indoor Bike Simulation Parameters (grade, wind, rolling resistance). Bridged via minimal Kotlin (Android) and Swift (iPadOS/tvOS) CoreBluetooth shims into Rust.
- **Open Map Data (offline build-time):** OpenStreetMap road centerlines + Copernicus DEM GLO-30 (or SRTM fallback) processed offline into Godot-ready splines/terrain chunks with ODbL attribution baked into route metadata.

## 10. State Management Map

| State | Location | Persistence | Notes |
| --- | --- | --- | --- |
| `trainerLinkState` | Rust core actor | Session | Single source of truth for BLE state machine, retries, and 1–2 Hz write throttling. |
| `physicsState` | Rust fixed-step loop | Session | Deterministic speed, momentum, virtual gearing, and grade smoothing decoupled from frame rate. |
| `segmentTrackerState` | Rust core actor | Session | Detects segment entry/exit along spline, tracks elapsed time, delta vs. local PR. |
| `activeRouteChunk` | Godot 4 SceneTree | Session | Streams 3D meshes, shaders, foliage, and camera rails for current spline position. |
| `uiFocus & modals` | Godot Control layer | None | Ephemeral D-pad focus target, drawer open/close, pause state. |
| `riderPrefs & lastTrainer` | Local JSON / SQLite | Persistent | Weight, resistance %, unit preference (km/mi), last-paired device UUID. |
| `rideHistory[] & segmentEfforts[]` | Local SQLite | Persistent | Offline ride summaries, local PRs, rolling 90-day counts & challenge progress; syncs upward in Phase 2+. |
| `social / moderation / economyState` | Future server cache | None (MVP) | Deferred behind `SocialClient` & `ModerationClient` traits with offline retry queue support. |

## 11. Tech Stack Recommendation

### Head-to-Head: Shared Core Language

| Criterion | Rust via GDExtension (`godot-rust` / `gdext`) — **Recommended** | C++20 via GDExtension (`godot-cpp` + CMake) — Fallback |
| --- | --- | --- |
| Memory safety & BLE parsing | **Winner:** No UB / buffer bugs on untrusted GATT packets | Manual discipline & sanitizers needed |
| Shared map pipeline | **Winner:** Exact same crate builds CLI & runtime loader | Works, but heavier CMake/dependency setup |
| Apple TV (tvOS) maturity | Tier 3 target (needs nightly `build-std` pin) | **Winner:** First-class Xcode / Apple toolchain |
| Networking / Phase 2+ | **Winner:** Clean async/`serde`/WebSocket ecosystem | More boilerplate for serialization |

**Decision rationale:** Use **Rust via `gdext`** paired with tiny native Kotlin (Android/TV) and Swift (iPadOS/tvOS) BLE bridges. Pin the Rust nightly/`build-std` config in Week 1 to prove tvOS compilation early; only switch to C++20 if tvOS toolchain friction blocks CI.

### Full Stack Summary

| Layer | Choice | Rationale |
| --- | --- | --- |
| 3D Engine | Godot 4.3+ (Mobile renderer) | Open source, lightweight 3D, clean Android/iOS exports, great stylized shaders. |
| Shared Core | Rust via GDExtension (`gdext`) | Safe physics, FTMS packet decoding, segment matching, route binary loading, future networking. |
| BLE Shims | Kotlin + Swift CoreBluetooth | Avoids OS permission & background quirks across Android TV & Apple TV. |
| Map Pipeline | Rust CLI + GDAL/Python helper | Deterministic OSM + Copernicus DEM GLO-30 preprocessing into packed chunks. |
| Local Storage | SQLite (`rusqlite`) + JSON | Offline-first ride history, segment efforts, challenges & prefs with simple migration path. |

## 12. Suggested File Structure

```text
solride/
├── core_rs/                         # Shared Rust workspace
│   ├── Cargo.toml
│   ├── solride_core/                # GDExtension crate
│   │   ├── src/
│   │   │   ├── lib.rs               # Godot entry point
│   │   │   ├── ftms/                # 0x1826 parser, smoother, retry FSM
│   │   │   ├── physics.rs           # Fixed-step speed/grade/inertia
│   │   │   ├── segments.rs          # Segment entry/exit, PR & 90-day counter
│   │   │   ├── challenges.rs        # Local Monthly Challenge progress rules
│   │   │   ├── route_loader.rs      # Binary chunk reader
│   │   │   ├── storage.rs           # SQLite sessions, efforts & prefs
│   │   │   └── traits_future.rs     # Stubbed Auth/Social/Clubs/Moderation traits
│   └── solride_map_cli/             # Offline OSM + DEM preprocessor
│       └── src/main.rs
├── map_pipeline/
│   ├── routes/                      # Target GeoJSON clips (4 routes)
│   │   ├── coastal_intro.geojson
│   │   ├── coll_de_soller.geojson
│   │   ├── cap_de_formentor.geojson
│   │   └── sa_calobra.geojson
│   └── scripts/fetch_dem.sh         # Pull Copernicus GLO-30 tiles
├── platform_shims/
│   ├── android_ble/                 # Kotlin AAR plugin (Phone + Android TV)
│   └── apple_ble/                   # Swift XCFramework (iPadOS + tvOS)
└── godot_app/
    ├── project.godot
    ├── addons/solride_core.gdextension
    ├── routes/                      # Bundled .bin chunks + thumbnails
    ├── scenes/
    │   ├── home_hub.tscn            # Boot screen (zero login)
    │   ├── ride_world.tscn          # 3D terrain + stylized rider + camera
    │   └── ui/                      # TrainerDrawer, RideHud, SegmentBanner, SummaryCard
    └── themes/
        └── solride_tv_10ft.tres     # WCAG AA tokens & D-pad focus styles
```

## 13. Acceptance Criteria

**US1 – Zero-login home hub**
- [ ] Cold app launch displays the Home Hub with all 4 routes and no login, signup, or email prompt.
- [ ] Cold launch to interactive Home Hub completes in <= 4 seconds on target mid-tier Android phone and Apple TV.
- [ ] Airplane mode launch works identically with zero blocking network error dialogs.

**US2 – BLE FTMS pairing & OS permissions**
- [ ] App requests only required Bluetooth permissions at first scan (Android 12+ `BLUETOOTH_SCAN`/`CONNECT`; iOS/tvOS Bluetooth usage description).
- [ ] Denying permission shows an actionable error state with OS Settings guidance and leaves Demo Mode playable.
- [ ] Pairing an FTMS trainer displays live watts and cadence within 2 seconds and sends SIM grade writes capped at <= 2 Hz.
- [ ] Previously paired trainer auto-reconnects silently when in range on next launch.

**US3 – Empty state & Demo / Virtual Cadence mode**
- [ ] If no FTMS device is found within 10 seconds, UI shows the empty state with a 1-action *Start Demo Ride* option.
- [ ] Demo mode drives the cyclist at selectable virtual wattage/cadence (default 150 W) and clearly tags the HUD with `DEMO`.

**US4 – Predetermined Mallorca routes & Segments**
- [ ] All 4 bundled routes (Coastal Intro Loop, Coll de Sóller, Cap de Formentor, Sa Calobra) display distance, elevation gain, difficulty, key Climb Segments, and OSM attribution.
- [ ] Selecting a route loads its terrain mesh and starts the rider at km 0.0 within <= 3 seconds.

**US5 – TV remote / D-pad navigation**
- [ ] Every interactive control on Home, Pairing Drawer, Pause, and Summary is reachable via D-pad Left/Right/Up/Down + OK/Select with zero dead ends.
- [ ] Focused control shows a >= 3:1 contrast focus ring visible from 10 feet (3 m).
- [ ] Pressing `Back` during a ride opens the Pause modal rather than exiting the app abruptly.

**US6 – Ride HUD, physics, gradient smoothing & Live Segment cues**
- [ ] Grade changes sent to the trainer are smoothed (EMA/rate-limited <= 2% per second) so Sa Calobra switchbacks never trigger sudden resistance spikes.
- [ ] Entering a named Segment displays `SegmentLiveBanner` with elapsed time and delta vs. local PR without obscuring the rider.
- [ ] HUD pills stay inside the 5% TV overscan safe zone and maintain >= 4.5:1 WCAG AA text contrast over bright sky/coastal frames.
- [ ] Power zone, grade, PR, and challenge indicators pair color with text/arrow glyphs (no color-only signaling).

**US7 – Disconnect recovery & Effort Ledger Ride Summary**
- [ ] Simulating a mid-ride BLE drop displays the non-blocking reconnect banner, decays cyclist speed smoothly, and auto-retries without pausing or losing ride progress.
- [ ] Ending or finishing a ride writes a local `RideSession` and matched `SegmentEffort[]` records that persist across app restarts and display on the Effort Ledger Ride Summary card.

**US8 – Rolling 90-day Consistency & Monthly Challenges**
- [ ] Completing a named Segment increments the local rolling 90-day effort count for that segment and displays a PR/consistency badge on the summary.
- [ ] Qualifying ride distance/elevation increments active local Monthly Challenge progress rings and unlocks the corresponding badge in the Trophy Case once `current_value >= target_value`.

## 14. Open Questions & Risks

- **Risk (Platform) — Apple TV BLE peripheral limits:** tvOS enforces strict concurrent Bluetooth peripheral limits (historically tight alongside Siri Remote + audio). *Mitigation:* Limit MVP to 1 BLE FTMS connection; defer heart-rate strap & secondary sensors or route via phone companion bridge in Phase 2+.
- **Risk (Build) — Rust on tvOS (Tier 3) & Godot export:** Unofficial Godot tvOS export templates + Rust nightly `build-std` add CI friction. *Mitigation:* Run a Week 1 vertical-slice spike compiling a stub `gdext` library on Apple TV hardware; fall back to C++20 `godot-cpp` if blocked.
- **Risk (Hardware) — Mobile thermal throttling:** Sustained 3D rendering on phones/iPads inside warm indoor rooms degrades fps over 30–60 min rides. *Mitigation:* Dynamic resolution scaling, baked/stylized low-overdraw shaders, and an automatic 30 fps Eco mode when thermal state escalates.
- **Risk (Fair Play — Phase 2+ Leaderboards):** Anomalous power spikes, miscalibrated trainers, or virtual demo rides can pollute community segment leaderboards and erode trust. *Mitigation:* Tag `VirtualDemo` efforts distinctly so they never enter online leaderboards; add server-side sanity checks and peer flagging (`flagged_status`) in Phase 2+.
- **Risk (Notification Fatigue — Phase 2+ Social):** High-volume kudos, comment replies, and club digests can drive churn. *Mitigation:* Batch social kudos into grouped summaries and cap club announcements to configurable digests.
- **Q:** Should default resistance difficulty be 50% (casual-friendly default) or 75% for the "Fortnite of indoor cycling" feel? — *Owner: Design / PM*
- **Q:** Confirm final route start/end bounding coordinates & licensing wording for OSM ODbL + Copernicus DEM credits screen. — *Owner: Eng / Legal*
- **Q:** What is the target working brand name once visual direction is locked? — *Owner: PM*

## 15. Rollout & Next Steps

**MVP scope:**
- **Includes:** 4 bundled Mallorca routes with named Climb Segments, BLE FTMS + Demo mode, stylized Godot 4 world, 10-foot TV HUD, Effort Ledger Ride Summary, local 90-day consistency counts, and local Monthly Challenges.
- **Excludes:** Accounts, cloud sync, online activity feeds/kudos, multiplayer lobbies, clubs/events/RSVPs, cosmetics store.

**Phase 2+ roadmap:**
- Optional sign-in, cloud ride history, opt-in privacy controls & third-party activity export.
- Online **Activity Feed** with optimistic kudos, threaded comments, and group-ride auto-detection.
- Filtered **Segment Leaderboards** (Overall, Following, Club, Age/Gender), global **90-day Consistency Crown**, and fair-play flagging.
- **Community Clubs** with pinned announcements, posts, roles, and **Group Events** with RSVPs & `.ics` calendar export.
- Real-time multiplayer lobbies, ghost pacers, and seasonal Mallorca **Brand Challenges**.
- Play-to-earn / pay-to-unlock bikes, kits & island cosmetics.

**Sign-off needed from:**
- [ ] PM
- [ ] Engineering lead
- [ ] Design
- [ ] Legal (OSM ODbL & Copernicus DEM attribution)

**Next steps:**
1. **Week 1 technical spike:** Prove Godot 4 + Rust `gdext` builds on Android TV and Apple TV hardware with a 1-characteristic BLE FTMS read. — *Owner: Eng*
2. **Map pipeline v0:** Pull OSM + Copernicus DEM GLO-30 for Sa Calobra & Coastal Intro Loop, emit smoothed `.bin` chunks with embedded named segments, validate spline slope transitions. — *Owner: Eng*
3. **10-foot UI greybox:** Build Home Hub (with Challenge ring strip), Pairing Drawer, Ride HUD (with Segment pill), and Effort Ledger Summary scenes with D-pad focus & Demo Mode for couch testing. — *Owner: Design / Eng*
4. **Sign-off gate:** Confirm MVP scope & TV performance budget before stylized art production. — *Owner: PM, Eng Lead, Design*

## Sources & Standards

1. Bluetooth SIG — Fitness Machine Service (FTMS) 1.0 specification (`0x1826`, Indoor Bike Data `0x2AD2`, Control Point `0x2AD9`).
2. [OpenStreetMap Copyright & ODbL Attribution](https://www.google.com/search?q=https%3A%2F%2Fwww.openstreetmap.org%2Fcopyright) — road geometry source for Mallorca route preprocessing.
3. Copernicus DEM GLO-30 / SRTM open elevation datasets — terrain heightmap & slope computation input.
4. [W3C WCAG 2.2 AA Quick Reference](https://www.google.com/search?q=https%3A%2F%2Fwww.w3.org%2FWAI%2FWCAG22%2Fquickref%2F) — contrast & focus indicator targets.
