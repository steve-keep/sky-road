# US-M02: Zero-Login Start Screen & Home Hub Layout

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Godot UI  
**Size:** S  

**As a** casual rider,  
**I want** to launch directly into the Home Hub with zero login prompts and a clear path to start riding,  
**so that** I can pick a route and get moving in seconds.

### Acceptance Criteria
```gherkin
Feature: Zero-login Home Hub start screen

Scenario: Cold launch lands directly on Home Hub
  Given the app launches in airplane mode
  When boot completes
  Then the Home Hub displays the Trainer Status pill, Route Carousel, and Start Ride button
  And no login, signup, or network error dialog is shown

Scenario: Start Ride CTA reflects selection
  Given a route is highlighted in the carousel
  When I view the Start Ride button
  Then it is clearly labeled and reachable in one D-pad or tap action
```

### Notes
Avoid a persistent left streaming rail on the Home Hub; keep the layout focused like a game lobby (status pill, route showcase, primary Start Ride CTA).
