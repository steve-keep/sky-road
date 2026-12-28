Feature: Hello World

  Scenario: Sample feature file executes through the Rust BDD runner
    Given a feature file at "core_rs/solride_core/tests/features/hello_world.feature"
    And matching step definitions in "core_rs/solride_core/tests/bdd.rs"
    When I run "cargo test --test bdd"
    Then the runner executes the "Hello World" scenario
    And all steps report as passed with exit code 0
