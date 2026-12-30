# US-M09: Split Frosted-Glass Hero Card & Live Route Preview Pane

**Status:** In Review  
**Epic:** Game Menu Visual Polish (Sprint 2b)  
**Area:** Godot UI / Shaders  
**Size:** M  

**As a** rider selecting a route,  
**I want** a translucent glass hero card pairing inline route metrics and a slope-colored elevation chart with a scenic route photo pane,  
**so that** I can immediately see both how hard the climb is and what the island looks like.

### Acceptance Criteria
```gherkin
Feature: Split frosted-glass hero card

Scenario: Hero card displays inline metrics and scenic photo tags
  Given "Coastal Intro Loop" is selected
  When the HeroRouteCard renders
  Then the left frosted-glass pane shows the route title, "EASY" pill, and inline tabular metrics (distance, elevation gain, est. time, avg grade)
  And the right pane displays the route artwork with bottom-left location tag and bottom-right "3D Route Preview" pill

Scenario: Glassmorphism respects mobile/TV frame pacing
  Given the app runs on a mid-tier Android device
  When the frosted-glass blur shader is active
  Then the menu maintains smooth 60 fps scrolling between route cards
```

### Notes
Hero card uses `glass_hero` token (`#1A222BA8`, 66% alpha + blur shader) with `radius_lg` (`24px`) and 58% / 42% horizontal split.

Visual mock: `assets/mocks/sunset-glassmorphism-mock.jpg` Right pane is full-bleed scenic photo matching the selected route. See `docs/design-system.md` v3 section 5.2.
