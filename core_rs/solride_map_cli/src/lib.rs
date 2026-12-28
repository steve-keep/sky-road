//! Pure library helpers for the offline Mallorca route preprocessing CLI.

pub fn cli_banner() -> String {
    format!(
        "solride_map_cli scaffold ({})",
        solride_core::hello_solride()
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn banner_includes_core_greeting() {
        assert_eq!(
            cli_banner(),
            "solride_map_cli scaffold (Hello from SolRide Core)"
        );
    }
}
