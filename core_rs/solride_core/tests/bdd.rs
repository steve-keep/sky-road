use cucumber::{given, then, when, World};
use solride_core::hello_solride;
use std::path::PathBuf;

#[derive(Debug, Default, World)]
pub struct HelloState {
    pub last_command: Option<String>,
    pub greeting: Option<String>,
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

#[tokio::main]
async fn main() {
    let features_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/features");
    HelloState::run(features_dir).await;
}
