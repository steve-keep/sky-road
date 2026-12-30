use solride_map_cli::{build_sector_to_dir, cli_banner, SectorBuildConfig};
use std::env;
use std::path::PathBuf;
use std::process;

fn parse_arg(args: &[String], flag: &str) -> Option<String> {
    args.windows(2)
        .find(|pair| pair[0] == flag)
        .map(|pair| pair[1].clone())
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
    let out_dir = parse_arg(&args, "--out-dir")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("godot_app/routes/coastal_intro"));

    let mut config = SectorBuildConfig::default();
    if let Some(sector) = parse_arg(&args, "--sector") {
        config.sector_id = sector;
    }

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
