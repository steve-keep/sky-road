# US-M11: Upgraded Route Cards with Sparklines & Glowing Focus Ring

**Status:** In Review  
**Epic:** Game Menu Visual Polish (Sprint 2b)  
**Area:** Godot UI / Accessibility  
**Size:** M  

**As a** TV rider navigating with a D-pad,  
**I want** sleek frosted route cards with difficulty pills, mini elevation sparklines, a `Selected` chip, and a glowing gradient focus ring,  
**so that** the active route stands out unmistakably from across the room.

### Acceptance Criteria
```gherkin
Feature: Glassmorphic route carousel cards

Scenario: Active route card shows Selected chip and gradient focus ring
  Given the 4 route cards render in a single horizontal row
  When "Coastal Intro Loop" is focused or selected
  Then it displays a 3px teal-to-coral gradient border and a white "Selected" chip in the top-right corner
  And unfocused cards display their total distance in the top-right corner and a mini difficulty-colored sparkline along the bottom
```

### Notes
Route cards use `glass_card` (`#1A222BCC`, 80% alpha) by default, `glass_card_focus` (`#222E3AE6`, 90% alpha) when focused/selected, `radius_md` (`16px`), height `132px`, `space_md` (`16px`) gap. Focus ring uses `grad_focus_ring` (`#2EC4B6 -> #FF8A8A`, 3px). Pressed state uses 3px `brand_coral` border + `0.98x` scale.

Visual mock: `assets/mocks/sunset-glassmorphism-mock.jpg`

See `docs/design-system.md` v3 section 5.3.
