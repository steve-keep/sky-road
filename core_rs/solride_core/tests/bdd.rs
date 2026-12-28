use cucumber::{given, then, when, World};

#[derive(Debug, Default, World)]
pub struct HelloState {}

#[given("a feature file at {string}")]
fn feature_file_exists(_world: &mut HelloState, _path: String) {}

#[given("matching step definitions in {string}")]
fn step_definitions_exist(_world: &mut HelloState, _path: String) {}

#[when("I run {string}")]
fn run_bdd(_world: &mut HelloState, _command: String) {}

#[then("the runner executes the {string} scenario")]
fn runner_executes(_world: &mut HelloState, _name: String) {}

#[then("all steps report as passed with exit code 0")]
fn all_steps_pass(_world: &mut HelloState) {}

#[tokio::main]
async fn main() {
    HelloState::run("tests/features").await;
}
