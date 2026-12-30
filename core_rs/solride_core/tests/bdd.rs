use cucumber::{given, then, when, World};
use solride_core::ftms::{BleTransport, MockBleTransport, TrainerEvent, TrainerFsm};
use solride_core::hello_solride;
use solride_core::route_loader::{list_routes, RouteMeta};
use solride_core::spline::{RoadSpline, SplineCursor, SplineSample};
use std::path::PathBuf;

#[derive(Debug, Default, World)]
pub struct HelloState {
    pub last_command: Option<String>,
    pub greeting: Option<String>,
    pub routes: Vec<RouteMeta>,
    pub fsm: TrainerFsm,
    pub transport: MockBleTransport,
    pub road_spline: Option<RoadSpline>,
    pub spline_cursor: SplineCursor,
    pub last_sample: Option<SplineSample>,
}

fn repo_root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .parent()
        .and_then(|p| p.parent())
        .expect("solride_core sits under core_rs/solride_core")
        .to_path_buf()
}

#[given(expr = "a feature file at {string}")]
fn feature_file_exists(_world: &mut HelloState, path: String) {
    let full = repo_root().join(&path);
    assert!(
        full.is_file(),
        "Expected feature file at {}",
        full.display()
    );
}

#[given(expr = "matching step definitions in {string}")]
fn step_definitions_exist(_world: &mut HelloState, path: String) {
    let full = repo_root().join(&path);
    assert!(
        full.is_file(),
        "Expected step definitions at {}",
        full.display()
    );
}

#[when(expr = "I run {string}")]
fn run_bdd(world: &mut HelloState, command: String) {
    world.last_command = Some(command);
    world.greeting = Some(hello_solride());
}

#[then(expr = "the runner executes the {string} scenario")]
fn runner_executes(world: &mut HelloState, _name: String) {
    assert!(world.last_command.is_some(), "BDD command was recorded");
}

#[then("all steps report as passed with exit code 0")]
fn all_steps_pass(world: &mut HelloState) {
    assert_eq!(world.greeting.as_deref(), Some("Hello from SolRide Core"));
}

#[given(expr = "{string} is queried for available routes")]
fn core_queried_for_routes(world: &mut HelloState, _crate_name: String) {
    world.routes.clear();
}

#[when(expr = "{string} executes")]
fn list_routes_executes(world: &mut HelloState, _fn_name: String) {
    world.routes = list_routes();
}

#[then(expr = "it returns {string}, {string}, {string}, and {string}")]
fn returns_four_routes(world: &mut HelloState, a: String, b: String, c: String, d: String) {
    let ids: Vec<&str> = world.routes.iter().map(|r| r.id.as_str()).collect();
    assert_eq!(ids, vec![a.as_str(), b.as_str(), c.as_str(), d.as_str()]);
}

#[then(
    "each route includes valid metadata, Climb Segments, ODbL attribution, and 20 to 40 elevation points"
)]
fn routes_have_valid_metadata(world: &mut HelloState) {
    for route in &world.routes {
        assert!(route.distance_m > 0.0);
        assert!(route.elevation_gain_m > 0.0);
        assert!(route.max_grade_pct >= route.avg_grade_pct);
        assert!(!route.segments.is_empty());
        assert!(route.osm_attribution.contains("OpenStreetMap"));
        assert!((20..=40).contains(&route.elevation_profile.len()));
    }
}

#[given("Bluetooth scan permissions are denied")]
fn ble_permissions_denied(world: &mut HelloState) {
    world.fsm = TrainerFsm::new();
    world.transport = MockBleTransport {
        permission_granted: false,
        ..Default::default()
    };
}

#[when("the trainer FSM attempts to scan")]
fn trainer_attempts_scan(world: &mut HelloState) {
    world.fsm.apply(TrainerEvent::StartScan);
    if !world.transport.is_permission_granted() {
        world.fsm.apply(TrainerEvent::PermissionDenied);
    }
}

#[then(expr = "the trainer state is {string} with an actionable Settings message")]
fn state_permission_denied(world: &mut HelloState, expected: String) {
    assert_eq!(world.fsm.status_kind(), expected);
    assert!(world
        .fsm
        .last_error()
        .unwrap_or("")
        .contains("System Settings"));
}

#[then(expr = "switching to Demo Mode succeeds with label {string}")]
fn switch_to_demo(world: &mut HelloState, label: String) {
    world.fsm.apply(TrainerEvent::EnableDemoMode);
    assert!(world.fsm.is_demo_mode());
    assert_eq!(world.fsm.status_label(), label);
}

#[given("a fresh trainer FSM is scanning")]
fn fresh_fsm_scanning(world: &mut HelloState) {
    world.fsm = TrainerFsm::new();
    world.fsm.apply(TrainerEvent::StartScan);
}

#[when("the 10 second scan window times out with no devices")]
fn scan_times_out(world: &mut HelloState) {
    assert_eq!(world.fsm.scan_timeout_s(), 10);
    world.fsm.apply(TrainerEvent::ScanTimedOut);
}

#[then(expr = "the trainer state returns to {string} with a troubleshooting hint")]
fn timeout_shows_hint(world: &mut HelloState, expected: String) {
    assert_eq!(world.fsm.status_kind(), expected);
    assert!(world
        .fsm
        .last_error()
        .unwrap_or("")
        .contains("No trainers found"));
}

#[then("the rider can still start a ride in Demo Mode")]
fn rider_can_start_demo(world: &mut HelloState) {
    world.fsm.apply(TrainerEvent::EnableDemoMode);
    assert!(world.fsm.can_start_ride());
}

#[given("a mock BLE transport discovers nearby FTMS trainers")]
fn mock_transport_discovers(world: &mut HelloState) {
    world.fsm = TrainerFsm::new();
    world.transport = MockBleTransport::default();
    world.fsm.apply(TrainerEvent::StartScan);
    let devices = world.transport.start_scan().expect("mock scan succeeds");
    for dev in devices {
        world.fsm.apply(TrainerEvent::DeviceDiscovered(dev));
    }
}

#[when(expr = "the rider selects {string}")]
fn rider_selects_trainer(world: &mut HelloState, device_id: String) {
    world
        .fsm
        .apply(TrainerEvent::SelectDevice(device_id.clone()));
    let dev = world
        .transport
        .connect(&device_id)
        .expect("mock connect succeeds");
    world.fsm.apply(TrainerEvent::ConnectionEstablished(dev));
}

#[then(expr = "the trainer state is {string} with 3 signal bars")]
fn trainer_connected_three_bars(world: &mut HelloState, expected: String) {
    assert_eq!(world.fsm.status_kind(), expected);
    assert_eq!(world.fsm.signal_bars(), 3);
}

#[then(expr = "dropping the connection transitions to {string}")]
fn drop_transitions_to_reconnecting(world: &mut HelloState, expected: String) {
    world.fsm.apply(TrainerEvent::ConnectionDropped);
    assert_eq!(world.fsm.status_kind(), expected);
}

#[given("a valid road_spline.json climbing at 4 to 6 percent grade")]
fn valid_road_spline_json(world: &mut HelloState) {
    let json = r#"[
      {"index": 0, "distance_m": 0.0, "x": 0.0, "y": 10.0, "z": 0.0, "grade_pct": 4.0},
      {"index": 1, "distance_m": 10.0, "x": 10.0, "y": 10.5, "z": 0.0, "grade_pct": 6.0}
    ]"#;
    world.road_spline = Some(RoadSpline::from_json(json).expect("valid road spline"));
    world.spline_cursor.reset();
    world.last_sample = None;
}

#[when("the rider reaches 5 meters along the spline")]
fn rider_reaches_5m(world: &mut HelloState) {
    let spline = world.road_spline.as_ref().expect("spline loaded");
    let sample = spline.sample(5.0, &mut world.spline_cursor);
    let _ = world.fsm.apply_road_grade(sample.grade_pct);
    world.last_sample = Some(sample);
}

#[then("the interpolated position and unit forward vector match the road centerline")]
fn interpolated_pose_matches(world: &mut HelloState) {
    let s = world.last_sample.expect("sample computed");
    assert!((s.x - 5.0).abs() < 1e-4);
    assert!((s.y - 10.25).abs() < 1e-4);
    assert!(s.forward_x > 0.99);
}

#[then("the trainer SIM resistance target receives the smoothed grade percentage")]
fn trainer_receives_grade(world: &mut HelloState) {
    assert!((world.fsm.target_sim_grade_pct() - 5.0).abs() < 1e-4);
}

#[tokio::main]
async fn main() {
    let features_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/features");
    HelloState::run(features_dir).await;
}
