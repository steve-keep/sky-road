use gdext::prelude::*;

#[derive(GodotClass)]
#[class(base = Node)]
struct SolRideCore {}

#[godot_api]
impl INode for SolRideCore {}

#[godot_api]
impl SolRideCore {
    #[func]
    fn hello_solride(&self) -> GString {
        "Hello from SolRide Core".into()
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
