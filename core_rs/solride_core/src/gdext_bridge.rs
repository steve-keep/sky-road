//! GDExtension registration and class bindings bridging `solride_core` to Godot 4.3+.
// Generated closures inside `godot::godot_api` return `godot::meta::error::CallError` (>= 176 bytes).
#![allow(clippy::result_large_err)]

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
        crate::hello_solride().into()
    }
}

#[derive(GodotClass)]
#[class(init)]
struct SolRideCoreInitializer {}

#[gdextension]
unsafe impl ExtensionLibrary for SolRideCoreInitializer {}
