fn cli_banner() -> String {
    format!(
        "solride_map_cli scaffold ({})",
        solride_core::hello_solride()
    )
}

fn main() {
    println!("{}", cli_banner());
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
