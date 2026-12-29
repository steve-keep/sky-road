# US-M04: Track View Carousel & Elevation Preview

**Status:** In Review  
**Epic:** Game Menu & Pre-Ride Flow (Sprint 2)  
**Area:** Godot UI  
**Size:** M  

**As a** casual rider,  
**I want** to browse the 4 Mallorca routes with their distance, elevation gain, difficulty, key Climb Segments, and an elevation profile preview,  
**so that** I can pick a ride that matches my mood and time.

### Acceptance Criteria
```gherkin
Feature: Track View route carousel and preview

Scenario: Selecting a route updates the Track View preview
  Given the Home Hub displays the 4 Mallorca routes from `solride_core`
  When I swipe or D-pad to "Sa Calobra"
  Then "ElevationProfileCard" updates with distance, elevation gain, difficulty, OSM attribution, and Climb Segment pins
  And all numeric stats render with tabular numerals
```

### Notes
Components: `RouteCarousel` + `ElevationProfileCard`. Consumes `list_routes()` from `US-M03`.
