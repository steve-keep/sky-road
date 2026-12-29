Feature: Trainer discovery and pairing FSM

  Scenario: Permission denied shows actionable recovery and allows Demo Mode
    Given Bluetooth scan permissions are denied
    When the trainer FSM attempts to scan
    Then the trainer state is "permission_denied" with an actionable Settings message
    And switching to Demo Mode succeeds with label "DEMO Mode"

  Scenario: Scan empty state offers Demo fallback
    Given a fresh trainer FSM is scanning
    When the 10 second scan window times out with no devices
    Then the trainer state returns to "disconnected" with a troubleshooting hint
    And the rider can still start a ride in Demo Mode

  Scenario: Selecting a discovered trainer updates status with signal bars
    Given a mock BLE transport discovers nearby FTMS trainers
    When the rider selects "ftms-kickr-01"
    Then the trainer state is "connected" with 3 signal bars
    And dropping the connection transitions to "reconnecting"
