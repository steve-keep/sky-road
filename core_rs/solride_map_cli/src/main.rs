use solride_map_cli::projection::ALL_SECTOR_IDS;
use solride_map_cli::{build_sector_to_dir, cli_banner, SectorBuildConfig};
use std::env;
use std::path::PathBuf;
use std::process;

fn parse_arg(args: &[String], flag: &str) -> Option<String> {
    args.windows(2)
        .find(|pair| pair[0] == flag)
        .map(|pair| pair[1].clone())
}

fn has_flag(args: &[String], flag: &str) -> bool {
    args.iter().any(|arg| arg == flag)
}

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() {
        println!("{}", cli_banner());
        return;
    }

    let osm = parse_arg(&args, "--osm")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("assets/maps/islas-baleares-261225.osm.pbf"));
    let dem = parse_arg(&args, "--dem")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("assets/maps/output_hh.tif"));

    if has_flag(&args, "--all") {
        let routes_dir = parse_arg(&args, "--routes-dir")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from("godot_app/routes"));
        let mut failures: Vec<(String, String)> = Vec::new();
        for sector_id in ALL_SECTOR_IDS {
            let Some(config) = SectorBuildConfig::for_sector(sector_id) else {
                failures.push((
                    (*sector_id).to_string(),
                    "Missing sector configuration".to_string(),
                ));
                continue;
            };
            let out_dir = routes_dir.join(sector_id);
            match build_sector_to_dir(&osm, &dem, &out_dir, &config) {
                Ok(waypoints) => {
                    println!(
                        "Built sector '{}' ({} waypoints) -> {}",
                        config.sector_id,
                        waypoints,
                        out_dir.display()
                    );
                }
                Err(err) => {
                    eprintln!("ERROR [{}]: {err}", config.sector_id);
                    failures.push(((*sector_id).to_string(), err));
                }
            }
        }
        if !failures.is_empty() {
            eprintln!(
                "ERROR: {}/{} sectors failed to build.",
                failures.len(),
                ALL_SECTOR_IDS.len()
            );
            process::exit(1);
        }
        return;
    }

    let sector_id = parse_arg(&args, "--sector").unwrap_or_else(|| "coastal_intro".to_string());
    let Some(config) = SectorBuildConfig::for_sector(&sector_id) else {
        eprintln!(
            "ERROR: Unknown sector '{sector_id}'. Expected one of: {}",
            ALL_SECTOR_IDS.join(", ")
        );
        process::exit(1);
    };
    let out_dir = parse_arg(&args, "--out-dir")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(format!("godot_app/routes/{sector_id}")));

    match build_sector_to_dir(&osm, &dem, &out_dir, &config) {
        Ok(waypoints) => {
            println!(
                "Built sector '{}' ({} waypoints) -> {}",
                config.sector_id,
                waypoints,
                out_dir.display()
            );
        }
        Err(err) => {
            eprintln!("ERROR: {err}");
            process::exit(1);
        }
    }
}
