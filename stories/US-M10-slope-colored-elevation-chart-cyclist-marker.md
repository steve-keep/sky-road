# US-M10: Slope-Colored Elevation Chart & Cyclist Marker

**Status:** In Review  
**Epic:** Game Menu Visual Polish (Sprint 2b)  
**Area:** Godot UI  
**Size:** S  

**As a** rider evaluating climb difficulty,  
**I want** the elevation profile curve color-coded by steepness with clear axis ticks and a cyclist marker,  
**so that** I can spot steep pitches at a glance from 10 feet away.

### Acceptance Criteria
```gherkin
Feature: Slope-colored elevation profile chart

Scenario: Elevation curve renders gradient bands and labeled axes
  Given route elevation points are loaded from "solride_core::route_loader"
  When the hero elevation chart draws
  Then Y-axis meter ticks and X-axis km ticks render over subtle dotted gridlines
  And the curve transitions between mint/teal (flat/easy), amber (moderate), and coral (steep) with a translucent area fill
  And the cyclist marker icon sits cleanly on the curve
```

### Notes
Chart uses `grad_chart_easy` gradient (`#2EC4B6 -> #FF7A7A -> #2EC4B6`) for slope-colored elevation line.

Visual mock: `assets/mocks/sunset-glassmorphism-mock.jpg` Axis ticks use `text_muted` (`#CBD5E1`). Dotted gridlines at 10% white. Elevation points sourced from `solride_core::route_loader` (stubbed ~20–40 points per route). See `docs/design-system.md` v3 sections 3 and 5.2.
