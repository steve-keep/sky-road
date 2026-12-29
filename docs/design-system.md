# SolRide 10-Foot Design Language System (DLS v2)

Token-driven, component-level design system adapted from **Google TV / Android TV Material** guidelines for Godot 4.3+ (`godot_app/themes/solride_tv_10ft.tres`). Designed to double as the contract for the `hud_theme` plugin slot so future themes (e.g., Sci-Fi neon) swap tokens without changing layout, safe areas, or D-pad focus graphs.

---

## 1. Layout & Safe-Area Rules (Google TV 5% Overscan)
* **Base reference resolution:** `1920x1080` (16:9).
* **Safe-area margin (`AppShell`):** Minimum **5%** inset on all edges so critical UI is never clipped by TV overscan:
  * Horizontal: `96px` left/right (`MarginContainer` `margin_left` / `margin_right`).
  * Vertical: `54px` top/bottom (`MarginContainer` `margin_top` / `margin_bottom`).
* **Grid & spacing scale (`4px` base unit):**
  * `space_xs`: `4px` | `space_sm`: `8px` | `space_md`: `16px` | `space_lg`: `24px` | `space_xl`: `32px` | `space_2xl`: `48px`
* **Corner radius tokens:**
  * `radius_sm`: `8px` (badges, small tags)
  * `radius_md`: `16px` (cards, modals, list rows)
  * `radius_pill`: `999px` (buttons, status pills, chips)

---

## 2. Color Tokens (Semantic — Never Hardcode Hex in Scenes)
Adapted for OLED/LED TVs: near-black elevated surfaces (no pure `#000000`), luminance elevation instead of heavy drop shadows, and WCAG AA contrast (`>= 4.5:1` text, `>= 3:1` UI/focus rings).

| Token Name | Hex Value | Purpose / Contrast Rule |
| --- | --- | --- |
| `surface_canvas` | `#0F1419` | Root background behind immersive route preview |
| `surface_pill` | `#161E26E6` | Semi-opaque dark HUD/status pill (`90%` alpha) |
| `surface_card` | `#1E2933` | Unfocused route card / modal panel |
| `surface_card_focus` | `#273542` | Elevated luminance state for focused card |
| `surface_card_pressed` | `#141C23` | Pressed detent surface |
| `border_subtle` | `#2E3E4E` | Unfocused 1px card/divider border |
| `text_primary` | `#F4F7FA` | Primary headings, labels, and tabular metrics (`>= 12:1` on pill) |
| `text_muted` | `#A8B6C4` | Secondary units, OSM attribution, helper hints (`>= 6.5:1` on card) |
| `text_on_accent` | `#0B1418` | Dark text rendered on `accent_cta` or bright badges |
| `accent_focus` | `#FFD166` | High-contrast 3px D-pad focus ring & active highlight (`>= 10:1` on canvas) |
| `accent_cta` | `#2EC4B6` | Primary *Start Ride* button fill |
| `accent_cta_focus` | `#4CE0D2` | Focused primary button fill |
| `status_connected` | `#3DDC97` | Paired FTMS trainer indicator (always paired with text/signal bars) |
| `status_demo` | `#56CFE1` | `DEMO` / Virtual Cadence badge (always paired with `DEMO` label) |
| `status_warning` | `#FF9F1C` | Permission denied, empty scan, or reconnecting banner |
| `status_error` | `#FF5D5D` | Fatal error / invalid state (never sole indicator) |

### Power Zone Tokens (Always Paired with `Z1`–`Z5` Label)
* `zone_1`: `#6C7A89` (`Z1` Recovery)
* `zone_2`: `#4EA8DE` (`Z2` Endurance)
* `zone_3`: `#3DDC97` (`Z3` Tempo)
* `zone_4`: `#FF9F1C` (`Z4` Threshold)
* `zone_5`: `#FF5D5D` (`Z5` VO2 Max)

---

## 3. Typography Scale (No Thin Weights on TV)
Avoid font weights `100–300` (they bleed/shimmer with TV sharpness filters). All speed, power, cadence, distance, elevation, and time numbers **must** use **`tabular-nums`**.

| Token | 1080p TV Size | Mobile Min | Weight | Usage |
| --- | --- | --- | --- | --- |
| `type_display` | `56px` | `28px` | Bold (700) | Route title / Start Ride hero |
| `type_heading` | `36px` | `20px` | SemiBold (600) | Modal headers, section titles |
| `type_metric_lg` | `44px` | `24px` | Bold (700) | Key route stats, live watts/speed (`tabular-nums`) |
| `type_body` | `24px` | `15px` | Regular/Medium (400–500) | Descriptions, button labels, drawer items |
| `type_caption` | `18px` | `13px` | Medium (500) | Attribution, units, helper hints |

---

## 4. Global Focus & Motion Rules (`FocusRingDecorator`)
* **Zero hover dependency:** Every interactive Control node participates in an explicit Left/Right/Up/Down focus graph with no dead ends.
* **Focus ring:** `3px` solid `accent_focus` (`#FFD166`), `2px` outer offset so the ring never clips button text.
* **Focus scale:** Tween scale from `1.00` to `1.04` over `120ms` (`EASE_OUT`, `TRANS_CUBIC`).
* **Pressed detent:** Scale to `0.98` over `60ms` while held.
* **Back key:** Closes top-most modal (`TrainerPairingModal`) and returns focus to its triggering control (`TrainerStatusPill`).

---

## 5. Component Specifications & State Matrices

### 5.1 Button (`Button` — Primary, Secondary, Destructive)
* **Anatomy:** Pill container (`radius_pill`), optional leading icon (`24px`), centered label (`type_body`, SemiBold 600).
* **Sizing:**
  * Primary (*Start Ride*): min height `72px` (TV) / `48px` (mobile), horizontal padding `space_xl` (`32px`), min width `260px`.
  * Secondary (*Demo Mode*, *Scan Again*, *Cancel*): min height `60px` (TV) / `44px` (mobile), horizontal padding `space_lg` (`24px`).

| State | Fill | Border | Text / Icon | Scale | Notes |
| --- | --- | --- | --- | --- | --- |
| **Default (Primary)** | `accent_cta` | None | `text_on_accent` | `1.00` | Main call to action |
| **Default (Secondary)** | `surface_card` | `1px` `border_subtle` | `text_primary` | `1.00` | Non-primary actions |
| **Focused** | `accent_cta_focus` (Pri) / `surface_card_focus` (Sec) | `3px` `accent_focus` | `text_on_accent` (Pri) / `text_primary` (Sec) | `1.04` | Instant D-pad cue |
| **Pressed** | `surface_card_pressed` | `3px` `accent_focus` | `text_primary` | `0.98` | Active press feedback |
| **Disabled** | `#161E2680` (`50%` alpha) | `1px` `#2E3E4E66` | `text_muted` (`50%` alpha) | `1.00` | Skipped by D-pad focus graph |

---

### 5.2 TrainerStatusPill (`Button` Variant)
* **Placement:** Top-right inside `AppShell` safe area.
* **Anatomy:** Pill (`radius_pill`), min height `56px`, horizontal padding `space_md` (`16px`), leading status dot/icon (`16px`), label (`type_body`), trailing signal-strength bars (`20px`) when connected.

| Connection State | Dot / Icon Color | Label Copy | Trailing Element |
| --- | --- | --- | --- |
| **Disconnected** | `text_muted` | `Connect Trainer` | Chevron `›` |
| **Scanning** | `accent_focus` (pulse) | `Searching...` | Spinner glyph |
| **Connected** | `status_connected` | `<Device Name>` (truncated `18` chars) | 3-bar signal icon |
| **Demo Mode** | `status_demo` | `DEMO Mode` | `DEMO` pill badge |
| **Permission Denied** | `status_warning` | `Bluetooth Off` | Warning icon `▲!` |

* **Interactive states:** Uses **Secondary Button** focus/pressed rules (`3px` `accent_focus` ring, `1.04x` scale).

---

### 5.3 Badge / Chip (`PanelContainer` + `Label`)
Non-interactive status indicator (`radius_sm`, padding `4px 10px`, `type_caption` Bold uppercase). **Never** communicates meaning by color alone.

| Variant | Fill | Text / Icon | Example Copy |
| --- | --- | --- | --- |
| **DEMO** | `status_demo` | `text_on_accent` | `DEMO` |
| **Difficulty** | `surface_pill` + `1px` `border_subtle` | `text_primary` | `Easy` / `Moderate` / `Hard` / `Epic` |
| **Grade** | `surface_pill` | `text_primary` | `▲ 7.2%` / `▼ -4.1%` / `▶ 0.0%` |
| **Power Zone** | `zone_1`–`zone_5` | `text_on_accent` / `text_primary` | `Z1` – `Z5` |
| **PR / Laurel** | `accent_focus` | `text_on_accent` | `PR` + crown icon |

---

### 5.4 RouteCard (Inside `RouteCarousel`)
* **Anatomy:** Rounded card (`radius_md`), width `380px`, height `230px` (1080p TV). Top visual thumbnail / elevation silhouette (`130px`), bottom info strip (`100px`) with route title (`type_body` Bold), difficulty chip, and `tabular-nums` distance + climb (`28.4 km · 980 m`).

| State | Surface | Border | Scale | Behavior |
| --- | --- | --- | --- | --- |
| **Default** | `surface_card` | `1px` `border_subtle` | `1.00` | Resting state in carousel |
| **Selected (Unfocused)** | `surface_card_focus` | `2px` `accent_cta` | `1.00` | Active route preview while focus is on *Start Ride* or *TrainerStatusPill* |
| **Focused** | `surface_card_focus` | `3px` `accent_focus` | `1.05` | Updates `ElevationProfileCard` immediately on focus |
| **Pressed** | `surface_card_pressed` | `3px` `accent_focus` | `0.98` | Confirms route and moves focus to *Start Ride* |

---

### 5.5 ElevationProfileCard (Non-Interactive Display)
* **Anatomy:** `PanelContainer` (`surface_pill`, `radius_md`, padding `space_lg`).
  * Header row: Route title (`type_display`) + Difficulty chip + OSM attribution (`type_caption`, `text_muted`).
  * Stats row: `Distance`, `Elevation Gain`, `Avg Grade`, `Max Grade` (`type_metric_lg`, `tabular-nums`).
  * Chart canvas: Downsampled elevation curve (`2px` `accent_cta` stroke with subtle vertical fill), vertical pins marking embedded Climb Segments with segment names.

---

### 5.6 TrainerPairingModal (`PanelContainer` Overlay)
* **Scrim:** Full-screen `#0B0F14CC` (`80%` alpha) dimming background; traps D-pad focus inside modal while open.
* **Card:** Centered `PanelContainer` (`surface_card`, `radius_md`, width `760px`, padding `space_xl`).
* **Header:** Title (`type_heading`: `Pair Smart Trainer`) + close button (also mapped to `Back` key).
* **States:**
  * **Scanning:** Animated spinner + `Looking for FTMS trainers...` + secondary `Continue in Demo Mode` button.
  * **Device List:** Scrollable vertical list of `TrainerListRow` items (`height 72px`, `radius_sm`, same focus/pressed tokens as Secondary Button), showing device name + signal bars + `Connect` cue.
  * **Empty State (10s timeout):** `No trainers found` + concise troubleshooting checklist (wake trainer by pedaling, close competing apps) + focused primary `Start Demo Ride` button + secondary `Scan Again` button.
  * **Permission Denied:** `status_warning` banner + actionable copy (`Allow Bluetooth permissions in System Settings to scan for trainers`) + `Continue in Demo Mode` button.

---

### 5.7 RideLoadingOverlay (Full-Screen Transition)
* **Anatomy:** Full-screen `surface_canvas` (`#0F1419`) displaying the selected route name (`type_display`), simplified elevation silhouette, active connection badge (`DEMO` or connected trainer name), and a non-blocking progress bar (`accent_cta` fill on `surface_card` track).
* **Overscan:** All text and badges remain inside `AppShell` `5%` safe-area margins.
