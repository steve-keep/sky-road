# US-M12: Coral-to-Teal Gradient Start Ride CTA & Glass Demo Pill

**Status:** In Review  
**Epic:** Game Menu Visual Polish (Sprint 2b)  
**Area:** Godot UI  
**Size:** S  

**As a** rider ready to start,  
**I want** the primary *Start Ride* button rendered as a high-visibility coral-to-teal gradient pill paired with a subtle translucent *Demo Mode* pill on the left,  
**so that** the primary action anchors the bottom of the screen cleanly.

### Acceptance Criteria
```gherkin
Feature: Start Ride CTA and Demo Mode action bar

Scenario: Bottom action bar matches sunset glass styling
  Given a route is selected on the Home Hub
  When I view the bottom bar
  Then "Demo Mode" sits bottom-left as a frosted-glass pill
  And "Start Ride · <Route Name>" sits bottom-right as a coral-to-teal gradient pill with cyclist icon
  And both controls expose clear 3px focus rings and 1.04x scale when focused via D-pad
```

### Notes
`StartRideCTA`: `radius_pill`, height `64px`, padding `space_xl` (`32px`), fill `grad_primary_cta` (`#FF7A7A -> #2EC4B6`), label `Start Ride · <Route Name>` + cyclist icon. Focused: 3px white/coral outer ring + `1.04x` scale. Pressed: `0.98x` scale + 10% brightness drop. `DemoModeButton`: `radius_pill`, height `64px`, padding `space_lg` (`24px`), fill `glass_pill`, 1px `glass_border`. Focused: 3px `brand_mint` ring + `1.04x` scale.

Visual mock: `assets/mocks/sunset-glassmorphism-mock.jpg`

See `docs/design-system.md` v3 section 5.4.
