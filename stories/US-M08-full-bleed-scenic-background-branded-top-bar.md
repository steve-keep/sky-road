# US-M08: Full-Bleed Scenic Background & Branded Top Bar

**Status:** In Review  
**Epic:** Game Menu Visual Polish (Sprint 2b)  
**Area:** Godot UI / Art Integration  
**Size:** M  

**As a** rider opening SolRide on a TV or tablet,  
**I want** a sunlit full-bleed Mallorca backdrop matching the active route and a clean branded top bar with my rider profile and status icons,  
**so that** the start screen feels vibrant and inviting instead of a flat dark dashboard.

### Acceptance Criteria
```gherkin
Feature: Full-bleed scenic backdrop and branded header

Scenario: Changing routes crossfades the scenic backdrop
  Given the Home Hub displays the 4 Mallorca routes
  When I focus "Coll de Sóller", "Cap de Formentor", or "Sa Calobra"
  Then the full-bleed background crossfades smoothly (<= 300ms) to that route's artwork
  And all foreground text maintains >= 4.5:1 contrast via the soft scrim overlay

Scenario: Header bar renders brand, breadcrumb, avatar, and status pills
  Given the Home Hub loads at 1080p
  When I inspect the top bar inside the 5% safe-area margin
  Then it shows the "SolRide" logo/wordmark, "Rides › Route Selection" breadcrumb, circular rider avatar with "Hi, Rider!", and Bluetooth/Battery/Wi-Fi icon pills
  And the compact "Trainer Connected" / "DEMO Mode" / "Disconnected" status pill sits directly beneath the Bluetooth button
```

### Notes
Full-bleed background artwork ignores overscan and fills 100% viewport.

Visual mock: `assets/mocks/sunset-glassmorphism-mock.jpg` Foreground contrast maintained via `scrim_backdrop` token (`#0F141940`, 25% alpha). Crossfade duration <= 300ms. See `docs/design-system.md` v3 sections 1, 2, and 5.1.
