pub mod challenges;
pub mod ftms;
pub mod gdext_bridge;
pub mod physics;
pub mod plugin_manifest;
pub mod route_loader;
pub mod segments;
pub mod shifting;
pub mod spline;
pub mod storage;
pub mod traits_future;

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
