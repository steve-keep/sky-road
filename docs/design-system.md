# SolRide 10-Foot Design Language System (DLS v3 — Sunset Glassmorphism)

Token-driven, component-level design system for Godot 4.3+ (`godot_app/themes/solride_tv_10ft.tres`), evolved from v2 to match the **Mediterranean Sunset** target mockup: full-bleed scenic route backdrops, translucent frosted-glass cards, warm **Coral -> Amber -> Mint/Teal** brand gradients, and clean 10-foot D-pad focus choreography.

---

## 1. Visual Direction & Asset Map
* **Aesthetic:** Warm, sunlit, arcade-forward glassmorphism over full-bleed Mallorca landscape artwork—never flat dark grey slabs.
* **Bundled Art Assets:**
  * Brand mark & wordmark: `SolRide` coral-amber-teal logo (`34744.png`)
  * Default rider avatar: Circular illustrated cyclist badge (`34745.png`)
  * Full-bleed route backgrounds & preview thumbnails:
    * `coastal_intro` — Sunset windmill & coastline (`34741.jpg` / `34739.jpg`)
    * `coll_de_soller` — Olive-grove switchbacks (`34740.jpg`)
    * `cap_de_formentor` — Coastal cliff & lighthouse (`34742.jpg`)
    * `sa_calobra` — Gorge hairpin ascent (`34743.jpg`)
  * Target UI mockup: `assets/mocks/sunset-glassmorphism-mock.jpg`

---

## 2. Layout & Safe-Area Rules (`1920x1080` TV Reference)
* **Safe-area margin (`AppShell`):** `5%` TV overscan inset (`96px` left/right, `54px` top/bottom). Full-bleed background artwork ignores overscan and fills `100%` viewport.
* **Spacing scale (`4px` base unit):**
  * `space_xs`: `4px` | `space_sm`: `8px` | `space_md`: `16px` | `space_lg`: `24px` | `space_xl`: `32px`
* **Corner radius tokens:**
  * `radius_sm`: `8px` (difficulty pills, `Selected` chip)
  * `radius_md`: `16px` (bottom `RouteCard` items, preview pills)
  * `radius_lg`: `24px` (split hero `ElevationPreviewCard`)
  * `radius_pill`: `999px` (top-bar pills, `Demo Mode`, `Start Ride` CTA)

---

## 3. Color Tokens (Semantic — Never Hardcode Hex in Scenes)

### Surfaces & Glass
| Token | Value | Usage |
| --- | --- | --- |
| `glass_hero` | `#1A222BA8` (`66%` alpha + blur shader) | Left half of split hero card over background |
| `glass_card` | `#1A222BCC` (`80%` alpha + blur shader) | Unfocused bottom `RouteCard` |
| `glass_card_focus` | `#222E3AE6` (`90%` alpha) | Selected/focused `RouteCard` |
| `glass_pill` | `#1F2833B3` (`70%` alpha) | Top-bar profile/icon pills, `Demo Mode` pill, map tags |
| `glass_border` | `#FFFFFF2E` (`18%` alpha white) | `1px` crisp rim on every glass panel |
| `scrim_backdrop` | `#0F141940` (`25%` alpha) | Soft tint keeping foreground typography `>= 4.5:1` over sky |

### Brand, Accent & Gradient Tokens
| Token | Hex / Stop | Usage |
| --- | --- | --- |
| `brand_coral` | `#FF6B6B` | Focus border start, `HARD` badge, climb chart highlight |
| `brand_amber` | `#FFAD5B` | Logo transition stop, `MODERATE` curve accent |
| `brand_mint` | `#2EC4B6` | Primary `EASY` badge, chart flat/green stop, CTA end stop |
| `brand_teal` | `#1EB9B0` | Logo/wordmark end stop |
| `brand_purple` | `#7B61FF` | `EPIC` difficulty badge & curve accent |
| `grad_primary_cta` | `#FF7A7A` -> `#2EC4B6` | Left-to-right fill on **Start Ride** pill CTA |
| `grad_focus_ring` | `#2EC4B6` -> `#FF8A8A` | `3px` glowing border on focused/selected `RouteCard` |
| `grad_chart_easy` | `#2EC4B6` -> `#FF7A7A` -> `#2EC4B6` | Slope-colored elevation line on hero chart |

### Typography & Difficulty Badges
| Token | Value | Usage |
| --- | --- | --- |
| `text_primary` | `#F8FAFC` | Headings, active route title, stats (`>= 10:1` on glass) |
| `text_muted` | `#CBD5E1` | Axis ticks, breadcrumbs, secondary metadata |
| `text_on_light` | `#0F172A` | Dark label on white `Selected` chip |
| `diff_easy` | `#2EC4B6` | `EASY` pill fill |
| `diff_moderate` | `#F59E0B` | `MODERATE` pill fill |
| `diff_hard` | `#EF4444` | `HARD` pill fill |
| `diff_epic` | `#7C3AED` | `EPIC` pill fill |

---

## 4. Typography Scale (No Thin Weights on TV)
Use a clean geometric sans (e.g., Inter / Plus Jakarta Sans) with **`tabular-nums`** on every numeric stat (`km`, `m`, `min`, `%`).

| Token | 1080p TV Size | Weight | Usage |
| --- | --- | --- | --- |
| `type_display` | `44px` | Bold (700) | Hero route title (`Coastal Intro Loop`) |
| `type_heading` | `26px` | SemiBold (600) | Card titles, breadcrumb (`Rides › Route Selection`) |
| `type_body` | `20px` | Medium (500) | Inline hero stats, pill labels, `Start Ride` CTA |
| `type_caption` | `15px` | Medium (500) | Elevation axis ticks, corner tags, `Trainer Connected` chip |

---

## 5. Component Specifications & State Matrices

### 5.1 Top Header Bar (`HeaderBar`)
* **Left:** `SolRide` wordmark + icon (`34744.png`), vertical `1px` divider (`glass_border`), breadcrumb (`Rides › Route Selection`).
* **Right:** Cluster of `glass_pill` controls (`height 48px`):
  * Profile chip: Circular rider avatar (`34745.png`, `36px`) + `Hi, Rider!`
  * Circular utility icon buttons (`48x48`): Battery, Bluetooth, Wi-Fi.
  * Compact status pill anchored beneath Bluetooth: `● Trainer Connected` (or `Disconnected` / `DEMO Mode`).

### 5.2 Split Hero Card (`HeroRouteCard`)
* **Container:** `radius_lg` (`24px`), `1px` `glass_border`, horizontal 58% / 42% split.
* **Left pane (`glass_hero`):**
  * Title row: Route name (`type_display`) + Difficulty pill (`EASY`/`MODERATE`/`HARD`/`EPIC`).
  * Inline stats row (`tabular-nums`): Icon + `14.2 km` · Icon + `145 m` · Icon + `~35 min` · Icon + `1.8% Avg Grade`.
  * Interactive slope-colored elevation chart (`y`: `0m–200m`, `x`: `0km–14km`) with dotted gridlines (`10%` white), soft vertical area fill, and highlighted cyclist marker dot/icon.
* **Right pane (Full-bleed scenic photo):**
  * Edge-to-edge route artwork matching the selected route.
  * Bottom-left glass tag: `📍 Scenic Coastline • Mallorca`.
  * Bottom-right glass tag: `▷ 3D Route Preview`.

### 5.3 Bottom Route Card (`RouteCard` inside `RouteCarousel`)
* **Layout:** 4-column horizontal row, equal width, `radius_md` (`16px`), height `132px`, `space_md` (`16px`) gap.
* **Content:** Route name (top-left), total distance (top-right, `tabular-nums`), Difficulty pill + `km · m` summary line, mini slope-colored sparkline curve anchored along the bottom edge.

| State | Surface | Border | Top-Right Chip | Scale |
| --- | --- | --- | --- | --- |
| **Default** | `glass_card` | `1px` `glass_border` | Distance (`21.4 km`) | `1.00` |
| **Focused / Selected** | `glass_card_focus` | `3px` `grad_focus_ring` | White `Selected` pill | `1.03` |
| **Pressed** | `glass_card` | `3px` `brand_coral` | White `Selected` pill | `0.98` |

### 5.4 Primary Gradient Button (`StartRideCTA`) & Secondary Glass Pill (`DemoModeButton`)
* **`StartRideCTA`:** `radius_pill`, height `64px`, horizontal padding `space_xl` (`32px`), fill `grad_primary_cta` (`#FF7A7A -> #2EC4B6`), label `Start Ride · <Route Name>` + cyclist icon.
  * *Focused:* `3px` white/coral outer ring + `1.04x` scale.
  * *Pressed:* `0.98x` scale + `10%` brightness drop.
* **`DemoModeButton`:** `radius_pill`, height `64px`, horizontal padding `space_lg` (`24px`), fill `glass_pill`, `1px` `glass_border`, label `Demo Mode`.
  * *Focused:* `3px` `brand_mint` ring + `1.04x` scale.
