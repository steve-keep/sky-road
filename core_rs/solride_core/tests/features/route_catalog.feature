Feature: Bundled Mallorca route catalog (stubbed behind core contract)

  Scenario: Core returns all 4 MVP routes with metadata
    Given "solride_core" is queried for available routes
    When "list_routes()" executes
    Then it returns "coastal_intro", "coll_de_soller", "cap_de_formentor", and "sa_calobra"
    And each route includes valid metadata, Climb Segments, ODbL attribution, and 20 to 40 elevation points
