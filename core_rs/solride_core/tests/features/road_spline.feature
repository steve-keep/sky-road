Feature: Road spline loading and live grade telemetry
  In order to synchronize the 3D rider and smart trainer resistance
  SolRide Core must parse road_spline.json and interpolate pose and grade with zero allocations

  Scenario: Sampling a loaded road spline updates trainer SIM grade
    Given a valid road_spline.json climbing at 4 to 6 percent grade
    When the rider reaches 5 meters along the spline
    Then the interpolated position and unit forward vector match the road centerline
    And the trainer SIM resistance target receives the smoothed grade percentage
