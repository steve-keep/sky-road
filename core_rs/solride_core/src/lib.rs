// Generated closures inside `godot::godot_api` return `godot::meta::error::CallError` (>= 176 bytes).
#![allow(clippy::result_large_err)]

pub mod challenges;
pub mod ftms;
pub mod physics;
pub mod plugin_manifest;
pub mod route_loader;
pub mod segments;
pub mod shifting;
pub mod storage;
pub mod traits_future;

use godot::prelude::*;

#[derive(GodotClass)]
#[class(init, base = Node)]
struct SolRideCore {}

#[godot_api]
impl INode for SolRideCore {}

#[godot_api]
impl SolRideCore {
    #[func]
    fn hello_solride(&self) -> GString {
        hello_solride().into()
    }
}

#[derive(GodotClass)]
#[class(init)]
struct SolRideCoreInitializer {}

#[gdextension]
unsafe impl ExtensionLibrary for SolRideCoreInitializer {}

/// Pure Rust function proving the GDExtension bridge compiles and exposes symbols.
/// Called from Godot boot scene to render "Hello from SolRide Core" on screen.
pub fn hello_solride() -> String {
    "Hello from SolRide Core".to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hello_returns_correct_string() {
        assert_eq!(hello_solride(), "Hello from SolRide Core");
    }
}
