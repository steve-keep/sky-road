# US-M01: 10-Foot AppShell, Theme Tokens & D-Pad Focus Graph

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Godot UI / Accessibility  
**Size:** M  

**As a** TV or mobile rider,  
**I want** a safe-area `AppShell` with WCAG AA styling and complete D-pad/remote focus navigation,  
**so that** every menu screen is readable from 10 feet away and navigable without a mouse or phone.

### Acceptance Criteria
```gherkin
Feature: 10-foot AppShell and focus navigation

Scenario: Home Hub respects TV overscan and contrast rules
  Given the Godot project runs at 1080p
  When "home_hub.tscn" renders inside "AppShell"
  Then interactive controls stay inside the 5% safe-area margin
  And text pills use the shared "solride_tv_10ft.tres" theme with >= 4.5:1 contrast

Scenario: D-pad navigation has no dead ends
  Given focus is on the first interactive control on the Home Hub
  When I navigate with Left/Right/Up/Down inputs
  Then every interactive control receives a visible >= 3:1 focus ring
  And focus never escapes to an invisible or null node
```

### Notes
Follow tokens and focus rules defined in `docs/design-system.md` (Google TV Material adaptation: `3px` `#FFD166` focus ring + `1.04x` subtle scale, no thin `100–300` font weights).
