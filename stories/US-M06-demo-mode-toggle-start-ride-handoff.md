# US-M06: Demo Mode Toggle & Start Ride Loading Handoff

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Godot UI / `gdext`  
**Size:** S  

**As a** new visitor or trainer owner,  
**I want** pressing *Start Ride* to launch into a clean loading overlay and placeholder ride screen tagged with either the paired trainer or `DEMO` mode,  
**so that** the end-to-end menu-to-ride transition works reliably before the 3D world is built.

### Acceptance Criteria
```gherkin
Feature: Start Ride transition and loading overlay

Scenario: Starting a ride without a trainer enters Demo mode
  Given no trainer is connected and the user selects Demo Mode (or clicks Start Ride with no device)
  When the Start Ride action triggers
  Then "RideLoadingOverlay" displays the selected route silhouette
  And the placeholder ride scene loads showing the selected route name and a "DEMO" badge

Scenario: Back button closes modal or returns cleanly
  Given the Trainer Pairing drawer is open
  When I press Back on the TV remote or Android device
  Then the drawer closes and returns focus to the Trainer Status pill
```

### Notes
Placeholder ride screen is intentionally minimal in Sprint 2; 3D terrain, physics, and active HUD land in Sprint 3.
