# SolRide Mallorca — Look-Dev Palette & Parity Gate (ADR-001 / ADR-002)

Target style: **Fortnite-adjacent, approachable Mediterranean coast** — bright cerulean sky, warm Mallorca limestone, cool sky-tinted shadows, vibrant turquoise shallows, chunky stylized silhouettes, and translucent glassmorphic HUD with coral primary accents.

## Core Palette Swatches

| Token | Hex | Usage |
| --- | --- | --- |
| Sky Zenith | `#2C7ED6` | `mediterranean_coast_env.tres` top sky |
| Sky Horizon | `#F5DFC2` | Horizon glow & distance fog match |
| Shadow Ambient | `#7FB0E0` | Cool sky-tinted shadow fill (no crushed blacks) |
| Sun Key | `#FFF2D8` | Warm low-angle coastal `DirectionalLight3D` |
| Ocean Shallow | `#24C1C9` | Coastal turquoise ramp |
| Ocean Mid | `#1477AE` | Mid-depth cerulean |
| Ocean Deep | `#0B4578` | Deep Mediterranean horizon |
| Foam Cream | `#F4FAFC` | Shoreline crest & ripple foam |
| Coastal Sand | `#E4CEA0` | Low elevation flats near sea level |
| Coastal Grass | `#8EA660` | Flat/gentle inland slopes |
| Dry Straw | `#C0B174` | Sun-warmed grassy shoulders & breakup |
| Limestone Light | `#DED5C2` | Steep cliff faces & retaining wall caps |
| Limestone Shadow | `#B2A894` | Lower strata & dry-stone masonry |
| Asphalt Stylized | `#464E59` | Clean cool-slate road ribbon (no gritty noise) |
| Road Edge Stripe | `#ECF1F6` | Crisp lane shoulder markers |
| Center Dash | `#F6CE70` | Warm directional speed cue |
| Coral CTA / End Ride | `#F07B68` | Primary ride exit & cyclist jersey hero accent |
| Teal Accent | `#1EB9B0` | Cyclist trim, progress sparkline, focus ring |
| Olive Canopy | `#6E875E` | Mediterranean olive trees |
| Pine Canopy | `#4E7246` | Stone pine umbrella crowns |
| Palm Frond | `#5B8A4A` | Coastal palm crowns |
| Terracotta Roof | `#C86A4B` | Windmill cap, villa, distant village roofs |
| Poppy Accent | `#E44A3C` | Roadside red poppy clusters |

## Audited Lighting / Environment Changes (Exposure & Wash Fix)

| Setting | Before | After | Reason |
| --- | --- | --- | --- |
| `tonemap_mode` | `3` (ACES) | `3` (ACES) | `AgX` is Godot 4.4-only; project pins Godot 4.3 |
| `tonemap_exposure` | `1.02` | `0.78` | Stop sunlit limestone cliffs clipping to white |
| `ambient_light_energy` | `0.88` | `0.34` | Restore shadow contrast & cool blue shadow tint |
| `sky_energy_multiplier` | `1.05` | `0.78` | Prevent sky bounce over-lighting pale walls |
| `glow_bloom` | `0.08` | `0.0` | Eliminate full-screen haze/wash below HDR threshold |
| `glow_hdr_threshold` / `scale` | `1.15` / default `2.0` | `1.45` / `0.65` | Bloom only true bright highlights |
| `fog_mode` | `0` (Exponential) | `1` (Depth) | Keep foreground cliffs, palms & road crisp |
| `fog_depth_begin` / `end` | n/a (`density = 0.00105`) | `110 m` / `900 m` | Push aerial perspective past active corridor |
| `fog_light_color` | `#EDE0CA` (cream) | `#7FB0DB` (mid sky blue) | Stop cream fog washing out sea and horizon |
| `volumetric_fog_enabled` | default `false` | `false` | Explicitly disabled for Mobile Vulkan |
| `DirectionalLight3D.light_energy` | `1.32` | `0.92` | Balanced key light without blown midtones |
| `DirectionalLight3D.light_indirect_energy` | `1.0` | `0.50` | Prevent indirect bounce wash on cliff wall |
| Vertex color space | raw sRGB in shaders | `srgb_to_linear` / `vertex_color_is_srgb = true` | Fix washed-out pastel trees, road & walls |

## Parity Gate Checklist (TODO — Requires Godot 4.3 Screenshot Capture)

Because Godot 4.3 is not installed in the headless build container, side-by-side visual sign-off must be completed after exporting an APK / opening `godot_app/` in Godot 4.3:

- [ ] Capture `Coastal Intro Loop` start camera at cruise FOV (`62 deg`).
- [ ] Verify sky/horizon gradient matches `#2C7ED6 -> #F5DFC2` with smooth fog blend.
- [ ] Verify cool sky-tinted shadows on left cliff wall and beneath cyclist tires (no black voids).
- [ ] Verify turquoise ocean plane fills right coastal horizon with zero clipping seams.
- [ ] Verify road-edge stone walls/parapets/bollards hug curves cleanly and foliage never spawns on asphalt.
- [ ] Verify HUD glass card, sparkline progress dot, coral `End Ride`, tabular numerals, and non-overlapping hint row at 1080p & 4K.
- [ ] Confirm target frame rate on target Android / Apple TV hardware.
