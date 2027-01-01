//! Offline Mallorca route preprocessing library (`solride_map_cli`).

pub mod dem;
pub mod osm_pbf;
pub mod projection;
pub mod smoothing;
pub mod terrain;

use dem::DemGrid;
use osm_pbf::{
    extract_sector_highway_centerline_with_tunnels, extract_sector_world, CenterlineStats,
    WorldTunnel,
};
use projection::{resample_polyline, BBox, LocalProjection, Point2D};
use smoothing::{
    build_road_spline, build_route_summary_meta, serialize_road_spline_json,
    serialize_route_meta_json, RouteSummaryMeta, DEFAULT_META_PROFILE_POINTS,
};
use std::fs;
use std::path::Path;
use terrain::{
    build_carved_terrain, build_terrain_mask, diagnose_terrain, TerrainConfig, TerrainDiagnostics,
    WATER_PLANE_Y_M,
};

pub const DEFAULT_RESAMPLE_INTERVAL_M: f64 = 5.0;
pub const DEFAULT_MAX_GRADE_PCT: f64 = 25.0;

/// Configuration for building a single Mallorca vertical-slice sector.
#[derive(Debug, Clone)]
pub struct SectorBuildConfig {
    pub sector_id: String,
    pub bbox: BBox,
    pub resample_interval_m: f64,
    pub max_grade_pct: f64,
    pub terrain: TerrainConfig,
}

impl Default for SectorBuildConfig {
    fn default() -> Self {
        Self {
            sector_id: "coastal_intro".to_string(),
            bbox: BBox::coastal_intro_sector(),
            resample_interval_m: DEFAULT_RESAMPLE_INTERVAL_M,
            max_grade_pct: DEFAULT_MAX_GRADE_PCT,
            terrain: TerrainConfig::default(),
        }
    }
}

impl SectorBuildConfig {
    /// Builds a config with sector-specific bounding box and mobile-safe terrain resolution.
    pub fn for_sector(sector_id: &str) -> Option<Self> {
        let bbox = BBox::for_sector(sector_id)?;
        let cell_size_m = match sector_id {
            "coastal_intro" => 6.0,
            "coll_de_soller" | "sa_calobra" => 10.0,
            "cap_de_formentor" => 12.0,
            _ => return None,
        };
        Some(Self {
            sector_id: sector_id.to_string(),
            bbox,
            resample_interval_m: DEFAULT_RESAMPLE_INTERVAL_M,
            max_grade_pct: DEFAULT_MAX_GRADE_PCT,
            terrain: TerrainConfig {
                cell_size_m,
                ..TerrainConfig::default()
            },
        })
    }
}

/// Complete offline output bundle emitted for a single sector.
#[derive(Debug, Clone)]
pub struct SectorArtifacts {
    pub road_spline_json: String,
    pub terrain_height_bin: Vec<u8>,
    pub terrain_mask_png: Vec<u8>,
    pub sector_world_json: String,
    pub route_meta_json: String,
    pub route_meta: RouteSummaryMeta,
    pub waypoint_count: usize,
    pub tunnel_count: usize,
    pub tunnel_points: usize,
    pub centerline_stats: CenterlineStats,
    pub diagnostics: TerrainDiagnostics,
}

/// Replaces raw DSM roof elevations inside OSM `tunnel=*` spans with linear portal-to-portal
/// interpolation, returning `(tunnel_spans, interpolated_waypoint_count)`.
fn interpolate_tunnel_elevations(
    resampled: &[(f64, Point2D)],
    projected: &[Point2D],
    tunnel_edge_flags: &[bool],
    raw_elevations: &mut [f64],
) -> (Vec<WorldTunnel>, usize) {
    if projected.len() < 2
        || tunnel_edge_flags.len() + 1 != projected.len()
        || !tunnel_edge_flags.iter().any(|&f| f)
    {
        return (Vec::new(), 0);
    }

    let mut cum_dist = Vec::with_capacity(projected.len());
    cum_dist.push(0.0);
    for i in 1..projected.len() {
        let dx = projected[i].x - projected[i - 1].x;
        let dz = projected[i].z - projected[i - 1].z;
        cum_dist.push(cum_dist[i - 1] + (dx * dx + dz * dz).sqrt());
    }

    let mut spans: Vec<(f64, f64)> = Vec::new();
    let mut i = 0;
    while i < tunnel_edge_flags.len() {
        if tunnel_edge_flags[i] {
            let start_d = cum_dist[i];
            while i < tunnel_edge_flags.len() && tunnel_edge_flags[i] {
                i += 1;
            }
            let end_d = cum_dist[i];
            if end_d > start_d {
                spans.push((start_d, end_d));
            }
        } else {
            i += 1;
        }
    }

    let mut tunnel_spans: Vec<WorldTunnel> = Vec::with_capacity(spans.len());
    let mut interpolated = 0usize;
    for (start_d, end_d) in spans {
        tunnel_spans.push(WorldTunnel {
            start_m: start_d,
            end_m: end_d,
        });
        let left_idx = resampled.iter().rposition(|(d, _)| *d <= start_d);
        let right_idx = resampled.iter().position(|(d, _)| *d >= end_d);
        let (start_i, end_i) = match (left_idx, right_idx) {
            (Some(l), Some(r)) if r > l => (l, r),
            _ => continue,
        };
        let d0 = resampled[start_i].0;
        let d1 = resampled[end_i].0;
        let span = (d1 - d0).max(1e-6);
        let y0 = raw_elevations[start_i];
        let y1 = raw_elevations[end_i];
        for (idx, elev) in raw_elevations
            .iter_mut()
            .enumerate()
            .take(end_i)
            .skip(start_i + 1)
        {
            let t = ((resampled[idx].0 - d0) / span).clamp(0.0, 1.0);
            *elev = y0 + (y1 - y0) * t;
            interpolated += 1;
        }
    }
    (tunnel_spans, interpolated)
}

pub fn cli_banner() -> String {
    format!(
        "solride_map_cli scaffold ({})",
        solride_core::hello_solride()
    )
}

/// Runs the full pipeline emitting spline, SRHT heightfield, biome mask PNG, world JSON, and route_meta.json.
pub fn build_sector_bundle(
    osm_pbf_bytes: &[u8],
    dem_geotiff_bytes: &[u8],
    config: &SectorBuildConfig,
) -> Result<SectorArtifacts, String> {
    let dem = DemGrid::from_geotiff_bytes(dem_geotiff_bytes)?;
    let (centerline_geo, tunnel_edge_flags, centerline_stats) =
        extract_sector_highway_centerline_with_tunnels(osm_pbf_bytes, config.bbox)?;
    let origin = centerline_geo[0];
    let proj = LocalProjection::from_origin(origin);
    let projected: Vec<_> = centerline_geo.iter().map(|g| proj.project(*g)).collect();
    let resampled = resample_polyline(&projected, config.resample_interval_m);
    if resampled.len() < 2 {
        return Err("Resampled centerline contained fewer than 2 waypoints".to_string());
    }

    let mut raw_elevations = Vec::with_capacity(resampled.len());
    for (_, pt) in &resampled {
        let geo = proj.unproject(*pt);
        raw_elevations.push(dem.sample_bilinear(geo.lat, geo.lon)? as f64);
    }
    let (tunnels, tunnel_points) = interpolate_tunnel_elevations(
        &resampled,
        &projected,
        &tunnel_edge_flags,
        &mut raw_elevations,
    );
    let tunnel_count = tunnels.len();

    let spline = build_road_spline(&resampled, &raw_elevations, config.max_grade_pct)?;
    let road_spline_json = serialize_road_spline_json(&spline);
    let route_meta =
        build_route_summary_meta(&config.sector_id, &spline, DEFAULT_META_PROFILE_POINTS)?;
    let route_meta_json = serialize_route_meta_json(&route_meta);
    let terrain = build_carved_terrain(&spline, &proj, &dem, &config.terrain)?;
    let diagnostics = diagnose_terrain(&terrain, &spline, &config.terrain, WATER_PLANE_Y_M);
    let terrain_mask = build_terrain_mask(&terrain, &spline, &config.terrain)?;
    let terrain_mask_png = terrain_mask.to_png_bytes()?;
    let mut sector_world = extract_sector_world(
        osm_pbf_bytes,
        config.bbox,
        &proj,
        &dem,
        &spline,
        &config.sector_id,
    )?;
    sector_world.tunnels = tunnels;

    Ok(SectorArtifacts {
        road_spline_json,
        terrain_height_bin: terrain.to_bytes(),
        terrain_mask_png,
        sector_world_json: sector_world.to_json(),
        route_meta_json,
        route_meta,
        waypoint_count: spline.len(),
        tunnel_count,
        tunnel_points,
        centerline_stats,
        diagnostics,
    })
}

/// Backward-compatible helper returning `(road_spline.json, terrain_height.bin, waypoint_count)`.
pub fn build_sector_artifacts(
    osm_pbf_bytes: &[u8],
    dem_geotiff_bytes: &[u8],
    config: &SectorBuildConfig,
) -> Result<(String, Vec<u8>, usize), String> {
    let bundle = build_sector_bundle(osm_pbf_bytes, dem_geotiff_bytes, config)?;
    Ok((
        bundle.road_spline_json,
        bundle.terrain_height_bin,
        bundle.waypoint_count,
    ))
}

/// Reads raw files from disk and writes all 5 deterministic sector artifacts to `out_dir`.
pub fn build_sector_to_dir(
    osm_path: &Path,
    dem_path: &Path,
    out_dir: &Path,
    config: &SectorBuildConfig,
) -> Result<usize, String> {
    let osm_bytes =
        fs::read(osm_path).map_err(|e| format!("Failed reading {}: {e}", osm_path.display()))?;
    let dem_bytes =
        fs::read(dem_path).map_err(|e| format!("Failed reading {}: {e}", dem_path.display()))?;
    let bundle = build_sector_bundle(&osm_bytes, &dem_bytes, config)?;
    fs::create_dir_all(out_dir)
        .map_err(|e| format!("Failed creating {}: {e}", out_dir.display()))?;
    fs::write(out_dir.join("road_spline.json"), bundle.road_spline_json)
        .map_err(|e| format!("Failed writing road_spline.json: {e}"))?;
    fs::write(
        out_dir.join("terrain_height.bin"),
        bundle.terrain_height_bin,
    )
    .map_err(|e| format!("Failed writing terrain_height.bin: {e}"))?;
    fs::write(out_dir.join("terrain_mask.png"), bundle.terrain_mask_png)
        .map_err(|e| format!("Failed writing terrain_mask.png: {e}"))?;
    fs::write(out_dir.join("sector_world.json"), bundle.sector_world_json)
        .map_err(|e| format!("Failed writing sector_world.json: {e}"))?;
    fs::write(out_dir.join("route_meta.json"), bundle.route_meta_json)
        .map_err(|e| format!("Failed writing route_meta.json: {e}"))?;
    println!(
        "[STITCH] sector={} ways_in_bbox={} stitched_nodes={} resolved_nodes={} tunnels={} tunnel_pts={}",
        config.sector_id,
        bundle.centerline_stats.ways_in_bbox,
        bundle.centerline_stats.stitched_nodes,
        bundle.centerline_stats.resolved_nodes,
        bundle.tunnel_count,
        bundle.tunnel_points
    );
    println!(
        "[META] sector={} dist_m={:.1} gain_m={:.1} loss_m={:.1} avg_grade={:.2}% max_grade={:.2}% profile_pts={}",
        bundle.route_meta.id,
        bundle.route_meta.distance_m,
        bundle.route_meta.elevation_gain_m,
        bundle.route_meta.elevation_loss_m,
        bundle.route_meta.avg_grade_pct,
        bundle.route_meta.max_grade_pct,
        bundle.route_meta.elevation_profile.len()
    );
    println!("[DIAG] {}", bundle.diagnostics.format_summary());
    Ok(bundle.waypoint_count)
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

    #[test]
    fn default_config_targets_coastal_intro_at_5m() {
        let cfg = SectorBuildConfig::default();
        assert_eq!(cfg.sector_id, "coastal_intro");
        assert!((cfg.resample_interval_m - 5.0).abs() < 1e-6);
        assert!((cfg.terrain.buffer_m - 150.0).abs() < 1e-6);
    }

    #[test]
    fn for_sector_resolves_all_four_mallorca_routes() {
        let coastal = SectorBuildConfig::for_sector("coastal_intro").expect("coastal");
        assert!((coastal.terrain.cell_size_m - 6.0).abs() < 1e-6);
        let soller = SectorBuildConfig::for_sector("coll_de_soller").expect("soller");
        assert!((soller.terrain.cell_size_m - 10.0).abs() < 1e-6);
        let formentor = SectorBuildConfig::for_sector("cap_de_formentor").expect("formentor");
        assert!((formentor.terrain.cell_size_m - 12.0).abs() < 1e-6);
        let calobra = SectorBuildConfig::for_sector("sa_calobra").expect("calobra");
        assert!((calobra.terrain.cell_size_m - 10.0).abs() < 1e-6);
        assert!(SectorBuildConfig::for_sector("unknown_sector").is_none());
    }

    #[test]
    fn build_sector_artifacts_and_bundle_produce_valid_outputs() {
        use flate2::write::ZlibEncoder;
        use flate2::Compression;
        use std::io::Write;
        use terrain::TerrainGrid;

        fn write_varint(out: &mut Vec<u8>, mut val: u64) {
            loop {
                let mut b = (val & 0x7f) as u8;
                val >>= 7;
                if val != 0 {
                    b |= 0x80;
                }
                out.push(b);
                if val == 0 {
                    break;
                }
            }
        }
        fn write_sint64(out: &mut Vec<u8>, val: i64) {
            write_varint(out, ((val << 1) ^ (val >> 63)) as u64);
        }
        fn write_bytes(out: &mut Vec<u8>, field: u32, bytes: &[u8]) {
            write_varint(out, ((field as u64) << 3) | 2);
            write_varint(out, bytes.len() as u64);
            out.extend_from_slice(bytes);
        }

        let mut st = Vec::new();
        for s in ["", "highway", "residential"] {
            write_bytes(&mut st, 1, s.as_bytes());
        }
        let mut ids = Vec::new();
        let mut lats = Vec::new();
        let mut lons = Vec::new();
        let mut prev = (0i64, 0i64, 0i64);
        for (id, lat, lon) in [
            (1i64, 395_100_000i64, 27_300_000i64),
            (2, 395_104_000, 27_305_000),
            (3, 395_108_000, 27_310_000),
        ] {
            write_sint64(&mut ids, id - prev.0);
            write_sint64(&mut lats, lat - prev.1);
            write_sint64(&mut lons, lon - prev.2);
            prev = (id, lat, lon);
        }
        let mut dense = Vec::new();
        write_bytes(&mut dense, 1, &ids);
        write_bytes(&mut dense, 8, &lats);
        write_bytes(&mut dense, 9, &lons);
        let mut keys = Vec::new();
        write_varint(&mut keys, 1);
        let mut vals = Vec::new();
        write_varint(&mut vals, 2);
        let mut refs = Vec::new();
        write_sint64(&mut refs, 1);
        write_sint64(&mut refs, 1);
        write_sint64(&mut refs, 1);
        let mut way = Vec::new();
        write_bytes(&mut way, 2, &keys);
        write_bytes(&mut way, 3, &vals);
        write_bytes(&mut way, 8, &refs);
        let mut group = Vec::new();
        write_bytes(&mut group, 2, &dense);
        write_bytes(&mut group, 3, &way);
        let mut prim = Vec::new();
        write_bytes(&mut prim, 1, &st);
        write_bytes(&mut prim, 2, &group);
        let mut enc = ZlibEncoder::new(Vec::new(), Compression::default());
        enc.write_all(&prim).expect("zlib write");
        let comp = enc.finish().expect("zlib finish");
        let mut blob = Vec::new();
        write_bytes(&mut blob, 3, &comp);
        let mut header = Vec::new();
        write_bytes(&mut header, 1, b"OSMData");
        write_varint(&mut header, 3 << 3);
        write_varint(&mut header, blob.len() as u64);
        let mut pbf = Vec::new();
        pbf.extend_from_slice(&(header.len() as u32).to_be_bytes());
        pbf.extend_from_slice(&header);
        pbf.extend_from_slice(&blob);

        let mut strip = Vec::new();
        for h in [10.0f32, 12.0, 14.0, 16.0] {
            strip.extend_from_slice(&h.to_le_bytes());
        }
        let mut tif = Vec::new();
        tif.extend_from_slice(b"II");
        tif.extend_from_slice(&42u16.to_le_bytes());
        tif.extend_from_slice(&8u32.to_le_bytes());
        tif.extend_from_slice(&10u16.to_le_bytes());
        let tie_off = (8 + 2 + 10 * 12) as u32;
        let scale_off = tie_off + 6 * 8;
        let key_off = scale_off + 3 * 8;
        let strip_off = key_off + 8 * 2;
        let entry = |b: &mut Vec<u8>, tag: u16, ty: u16, cnt: u32, val: [u8; 4]| {
            b.extend_from_slice(&tag.to_le_bytes());
            b.extend_from_slice(&ty.to_le_bytes());
            b.extend_from_slice(&cnt.to_le_bytes());
            b.extend_from_slice(&val);
        };
        entry(&mut tif, 256, 4, 1, 2u32.to_le_bytes());
        entry(&mut tif, 257, 4, 1, 2u32.to_le_bytes());
        entry(&mut tif, 258, 3, 1, [32, 0, 0, 0]);
        entry(&mut tif, 259, 3, 1, [1, 0, 0, 0]);
        entry(&mut tif, 273, 4, 1, strip_off.to_le_bytes());
        entry(&mut tif, 279, 4, 1, (strip.len() as u32).to_le_bytes());
        entry(&mut tif, 339, 3, 1, [3, 0, 0, 0]);
        entry(&mut tif, 33550, 12, 3, scale_off.to_le_bytes());
        entry(&mut tif, 33922, 12, 6, tie_off.to_le_bytes());
        entry(&mut tif, 34735, 3, 8, key_off.to_le_bytes());
        for v in [0.0f64, 0.0, 0.0, 2.70, 39.55, 0.0] {
            tif.extend_from_slice(&v.to_le_bytes());
        }
        for v in [0.10f64, 0.10, 0.0] {
            tif.extend_from_slice(&v.to_le_bytes());
        }
        for k in [1u16, 1, 0, 1, 2048, 0, 1, 4326] {
            tif.extend_from_slice(&k.to_le_bytes());
        }
        tif.extend_from_slice(&strip);

        let cfg = SectorBuildConfig {
            terrain: TerrainConfig {
                buffer_m: 30.0,
                cell_size_m: 15.0,
                ..TerrainConfig::default()
            },
            ..SectorBuildConfig::default()
        };
        let bundle = build_sector_bundle(&pbf, &tif, &cfg).expect("bundle built");
        assert!(bundle.waypoint_count >= 5);
        assert!(bundle.centerline_stats.ways_in_bbox >= 1);
        assert!(bundle.centerline_stats.resolved_nodes >= 2);
        assert!(bundle.road_spline_json.contains("\"distance_m\""));
        assert!(bundle.route_meta_json.contains("\"schema_version\": 1"));
        assert!(bundle.route_meta_json.contains("\"id\": \"coastal_intro\""));
        assert!(bundle.route_meta_json.contains("\"data_source\": \"real\""));
        assert!(bundle.route_meta_json.contains("\"elevation_profile\": ["));
        assert_eq!(
            &bundle.terrain_mask_png[0..8],
            &[0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a]
        );
        assert!(bundle
            .sector_world_json
            .contains("\"sector_id\":\"coastal_intro\""));
        let grid = TerrainGrid::from_bytes(&bundle.terrain_height_bin).expect("valid SRHT output");
        assert!(grid.width >= 2 && grid.height >= 2);
        let loaded = solride_core::spline::RoadSpline::from_json(&bundle.road_spline_json)
            .expect("core parses json");
        assert_eq!(loaded.points().len(), bundle.waypoint_count);

        let mut core_route =
            solride_core::route_loader::find_route("coastal_intro").expect("core route exists");
        solride_core::route_loader::apply_route_meta_json(&mut core_route, &bundle.route_meta_json)
            .expect("core parses emitted route_meta.json");
        assert_eq!(
            core_route.data_source,
            solride_core::route_loader::DATA_SOURCE_REAL
        );

        let (json, bin, count) =
            build_sector_artifacts(&pbf, &tif, &cfg).expect("legacy wrapper ok");
        assert_eq!(count, bundle.waypoint_count);
        assert_eq!(json, bundle.road_spline_json);
        assert_eq!(bin, bundle.terrain_height_bin);
    }

    #[test]
    fn interpolates_tunnel_roof_between_portals() {
        let projected = vec![
            Point2D { x: 0.0, z: 0.0 },
            Point2D { x: 10.0, z: 0.0 },
            Point2D { x: 30.0, z: 0.0 },
            Point2D { x: 40.0, z: 0.0 },
        ];
        let resampled: Vec<(f64, Point2D)> = (0..=8)
            .map(|i| {
                let d = i as f64 * 5.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();
        // Fake +120 m rock roof over tunnel segment [10.0 m .. 30.0 m].
        let mut elev = vec![50.0, 50.0, 52.0, 170.0, 172.0, 170.0, 56.0, 56.0, 56.0];
        let (spans, count) =
            interpolate_tunnel_elevations(&resampled, &projected, &[false, true, false], &mut elev);
        assert_eq!(spans.len(), 1);
        assert!((spans[0].start_m - 10.0).abs() < 1e-6);
        assert!((spans[0].end_m - 30.0).abs() < 1e-6);
        assert_eq!(count, 3);
        assert!((elev[2] - 52.0).abs() < 1e-6);
        assert!((elev[3] - 53.0).abs() < 1e-6);
        assert!((elev[4] - 54.0).abs() < 1e-6);
        assert!((elev[5] - 55.0).abs() < 1e-6);
        assert!((elev[6] - 56.0).abs() < 1e-6);
    }
}
