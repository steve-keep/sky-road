//! Elevation smoothing (Savitzky-Golay / moving average), grade sanity check, and JSON export.

use crate::projection::Point2D;

/// Single waypoint serialized to `road_spline.json`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SplineWaypoint {
    pub index: usize,
    pub distance_m: f64,
    pub x: f64,
    pub y: f64,
    pub z: f64,
    pub grade_pct: f64,
}

/// Applies a symmetric moving-average filter to eliminate DEM step artifacts.
pub fn smooth_moving_average(values: &[f64], half_window: usize) -> Vec<f64> {
    if values.is_empty() || half_window == 0 {
        return values.to_vec();
    }
    let mut out = Vec::with_capacity(values.len());
    for i in 0..values.len() {
        let start = i.saturating_sub(half_window);
        let end = (i + half_window + 1).min(values.len());
        let sum: f64 = values[start..end].iter().sum();
        out.push(sum / (end - start) as f64);
    }
    out
}

/// Applies a 5-point quadratic Savitzky-Golay filter preserving climb shape.
pub fn smooth_savitzky_golay_5(values: &[f64]) -> Vec<f64> {
    if values.len() < 5 {
        return smooth_moving_average(values, 1);
    }
    let mut out = values.to_vec();
    for i in 2..(values.len() - 2) {
        out[i] =
            (-3.0 * values[i - 2] + 12.0 * values[i - 1] + 17.0 * values[i] + 12.0 * values[i + 1]
                - 3.0 * values[i + 2])
                / 35.0;
    }
    // Gently blend the 2 edge samples with a 3-point average.
    out[1] = (values[0] + values[1] + values[2]) / 3.0;
    let last = values.len() - 1;
    out[last - 1] = (values[last - 2] + values[last - 1] + values[last]) / 3.0;
    out
}

/// Applies an odd-reflected moving-average pass so linear climb endpoints never sag.
fn smooth_moving_average_reflected(values: &[f64], half_window: usize) -> Vec<f64> {
    let n = values.len();
    if n < 2 || half_window == 0 {
        return values.to_vec();
    }
    let last = n - 1;
    let width = (half_window * 2 + 1) as f64;
    let hw = half_window as isize;
    let mut out = Vec::with_capacity(n);
    for i in 0..n {
        let mut sum = 0.0;
        for d in -hw..=hw {
            let j = i as isize + d;
            let sample = if j < 0 {
                let idx = (-j as usize).min(last);
                2.0 * values[0] - values[idx]
            } else if j > last as isize {
                let idx = (j as usize - last).min(last);
                2.0 * values[last] - values[last - idx]
            } else {
                values[j as usize]
            };
            sum += sample;
        }
        out.push(sum / width);
    }
    out
}

/// Smooths DEM elevations to suppress ~30 m Copernicus DSM cliff/canopy quantization
/// while preserving sustained climbing grades and keeping short fixtures unchanged.
fn smooth_dem_elevation_profile(raw_elevations: &[f64]) -> Vec<f64> {
    let sg = smooth_savitzky_golay_5(raw_elevations);
    if raw_elevations.len() < 20 {
        return smooth_moving_average(&sg, 1);
    }
    // Two passes of half-window 4 (~40-45 m support at 5 m spacing) approximate a gentle
    // Gaussian low-pass matching GLO-30 pixel width without flattening real hairpins.
    let pass1 = smooth_moving_average_reflected(&sg, 4);
    smooth_moving_average_reflected(&pass1, 4)
}

/// Exact O(N) Pool-Adjacent-Violators (PAV) isotonic regression for non-decreasing values.
fn pav_non_decreasing(values: &[f64]) -> Vec<f64> {
    let mut blocks: Vec<(f64, usize)> = Vec::with_capacity(values.len());
    for &val in values {
        blocks.push((val, 1));
        while blocks.len() >= 2 {
            let n = blocks.len();
            let (sum_l, cnt_l) = blocks[n - 2];
            let (sum_r, cnt_r) = blocks[n - 1];
            if sum_l / cnt_l as f64 > sum_r / cnt_r as f64 {
                blocks[n - 2] = (sum_l + sum_r, cnt_l + cnt_r);
                blocks.pop();
            } else {
                break;
            }
        }
    }
    let mut out = Vec::with_capacity(values.len());
    for (sum, cnt) in blocks {
        let mean = sum / cnt as f64;
        out.resize(out.len() + cnt, mean);
    }
    out
}

/// Projects `elevations` onto `|dy / dd| <= target_grade_pct / 100` using alternating O(N) PAV
/// isotonic/antitonic regression, preserving mean elevation, endpoints on localized anomalies,
/// and leaving gentler segments untouched.
fn project_max_grade_pav(
    elevations: &mut [f64],
    resampled: &[(f64, Point2D)],
    target_grade_pct: f64,
    max_iters: usize,
) {
    let n = elevations.len();
    if n < 2 || target_grade_pct <= 0.0 {
        return;
    }
    let m = target_grade_pct / 100.0;
    let mut u = vec![0.0; n];
    let mut v = vec![0.0; n];
    for _ in 0..max_iters {
        // Upper slope: e[i+1] - e[i] <= m*(s[i+1]-s[i]) <=> -(e - m*s) non-decreasing.
        for i in 0..n {
            u[i] = -(elevations[i] - m * resampled[i].0);
        }
        let u_proj = pav_non_decreasing(&u);
        for i in 0..n {
            elevations[i] = -u_proj[i] + m * resampled[i].0;
        }

        // Lower slope: e[i+1] - e[i] >= -m*(s[i+1]-s[i]) <=> (e + m*s) non-decreasing.
        for i in 0..n {
            v[i] = elevations[i] + m * resampled[i].0;
        }
        let v_proj = pav_non_decreasing(&v);
        for i in 0..n {
            elevations[i] = v_proj[i] - m * resampled[i].0;
        }

        let feasible = (0..(n - 1)).all(|i| {
            let dd = (resampled[i + 1].0 - resampled[i].0).max(1e-6);
            (elevations[i + 1] - elevations[i]).abs() <= m * dd + 1e-6
        });
        if feasible {
            break;
        }
    }
}

fn central_grade_pct(smoothed: &[f64], resampled: &[(f64, Point2D)], i: usize) -> f64 {
    if i == 0 {
        let dd = (resampled[1].0 - resampled[0].0).max(1e-6);
        ((smoothed[1] - smoothed[0]) / dd) * 100.0
    } else if i == resampled.len() - 1 {
        let dd = (resampled[i].0 - resampled[i - 1].0).max(1e-6);
        ((smoothed[i] - smoothed[i - 1]) / dd) * 100.0
    } else {
        let dd = (resampled[i + 1].0 - resampled[i - 1].0).max(1e-6);
        ((smoothed[i + 1] - smoothed[i - 1]) / dd) * 100.0
    }
}

/// Builds smoothed waypoints with central-difference grade % and enforces `max_grade_pct`.
pub fn build_road_spline(
    resampled: &[(f64, Point2D)],
    raw_elevations: &[f64],
    max_grade_pct: f64,
) -> Result<Vec<SplineWaypoint>, String> {
    if resampled.len() < 2 || resampled.len() != raw_elevations.len() {
        return Err("Resampled polyline and elevation array must match (>= 2 points)".to_string());
    }
    let mut smoothed = smooth_dem_elevation_profile(raw_elevations);

    // On full DEM splines (>= 20 waypoints), reject corrupt raw discontinuities (> 20x
    // max_grade_pct, i.e. +/-500% at 25% limit) while allowing real GLO-30 sea-cliff pixels
    // (<= 415% measured across Mallorca) to project smoothly onto rideable grades.
    if resampled.len() >= 20 {
        let raw_ceiling_pct = max_grade_pct * 20.0;
        for (i, &elev) in raw_elevations.iter().enumerate() {
            if !elev.is_finite() {
                return Err(format!("Non-finite raw elevation at waypoint {i}"));
            }
            if i + 1 < raw_elevations.len() {
                let dd = (resampled[i + 1].0 - resampled[i].0).max(1e-6);
                let raw_step_pct = ((raw_elevations[i + 1] - elev) / dd) * 100.0;
                if raw_step_pct.abs() > raw_ceiling_pct {
                    return Err(format!(
                        "Grade sanity check failed at index {i} ({:.1} m): raw step {raw_step_pct:.2}% exceeds hard ceiling +/-{raw_ceiling_pct:.1}%",
                        resampled[i].0
                    ));
                }
            }
        }
        let rideable_target_pct = max_grade_pct.min(18.0);
        project_max_grade_pav(&mut smoothed, resampled, rideable_target_pct, 16);
    }

    let mut waypoints = Vec::with_capacity(resampled.len());
    for i in 0..resampled.len() {
        let (dist, pt) = resampled[i];
        let grade_pct = central_grade_pct(&smoothed, resampled, i);

        if !grade_pct.is_finite() {
            return Err(format!("Non-finite grade at waypoint {i}"));
        }
        if grade_pct.abs() > max_grade_pct {
            return Err(format!(
                "Grade sanity check failed at index {i} ({dist:.1} m): {grade_pct:.2}% exceeds +/-{max_grade_pct:.1}%"
            ));
        }

        waypoints.push(SplineWaypoint {
            index: i,
            distance_m: dist,
            x: pt.x,
            y: smoothed[i],
            z: pt.z,
            grade_pct,
        });
    }

    Ok(waypoints)
}

/// Default number of downsampled elevation profile points emitted into `route_meta.json`.
pub const DEFAULT_META_PROFILE_POINTS: usize = 28;
pub const ROUTE_META_SCHEMA_VERSION: u32 = 1;

/// Single downsampled elevation chart point in `route_meta.json`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct RouteProfilePoint {
    pub dist_m: f64,
    pub elevation_m: f64,
    pub grade_pct: f64,
}

/// Compact summary bundle serialized to `route_meta.json` alongside each built sector.
#[derive(Debug, Clone, PartialEq)]
pub struct RouteSummaryMeta {
    pub id: String,
    pub waypoint_count: usize,
    pub distance_m: f64,
    pub elevation_gain_m: f64,
    pub elevation_loss_m: f64,
    pub min_elevation_m: f64,
    pub max_elevation_m: f64,
    pub avg_grade_pct: f64,
    pub max_grade_pct: f64,
    pub elevation_profile: Vec<RouteProfilePoint>,
}

/// Computes route summary stats and a deterministic downsampled elevation profile from `waypoints`.
pub fn build_route_summary_meta(
    sector_id: &str,
    waypoints: &[SplineWaypoint],
    max_profile_points: usize,
) -> Result<RouteSummaryMeta, String> {
    if waypoints.len() < 2 {
        return Err("Cannot build route_meta.json from fewer than 2 waypoints".to_string());
    }
    let distance_m = waypoints
        .last()
        .map(|w| w.distance_m)
        .unwrap_or(0.0)
        .max(0.0);
    if distance_m <= 0.0 {
        return Err("Cannot build route_meta.json with zero total distance".to_string());
    }

    let mut gain_m = 0.0;
    let mut loss_m = 0.0;
    let mut min_elev = f64::INFINITY;
    let mut max_elev = f64::NEG_INFINITY;
    let mut max_grade_pct = 0.0f64;

    for (i, wp) in waypoints.iter().enumerate() {
        min_elev = min_elev.min(wp.y);
        max_elev = max_elev.max(wp.y);
        max_grade_pct = max_grade_pct.max(wp.grade_pct.abs());
        if i > 0 {
            let dy = wp.y - waypoints[i - 1].y;
            if dy > 0.0 {
                gain_m += dy;
            } else {
                loss_m += -dy;
            }
        }
    }

    let avg_grade_pct = ((gain_m / distance_m) * 100.0).min(max_grade_pct);
    let target_pts = max_profile_points.clamp(2, waypoints.len());
    let mut profile = Vec::with_capacity(target_pts);
    let last_idx = waypoints.len() - 1;
    let denom = (target_pts - 1) as f64;
    for s in 0..target_pts {
        let idx = ((s as f64 / denom) * last_idx as f64).round() as usize;
        let wp = waypoints[idx.min(last_idx)];
        profile.push(RouteProfilePoint {
            dist_m: wp.distance_m,
            elevation_m: wp.y,
            grade_pct: wp.grade_pct,
        });
    }

    Ok(RouteSummaryMeta {
        id: sector_id.to_string(),
        waypoint_count: waypoints.len(),
        distance_m,
        elevation_gain_m: gain_m,
        elevation_loss_m: loss_m,
        min_elevation_m: min_elev,
        max_elevation_m: max_elev,
        avg_grade_pct,
        max_grade_pct,
        elevation_profile: profile,
    })
}

/// Serializes `RouteSummaryMeta` as compact, deterministic JSON (`route_meta.json`).
pub fn serialize_route_meta_json(meta: &RouteSummaryMeta) -> String {
    let mut out = String::from("{\n");
    out.push_str(&format!(
        "  \"schema_version\": {ROUTE_META_SCHEMA_VERSION},\n"
    ));
    out.push_str(&format!("  \"id\": \"{}\",\n", meta.id));
    out.push_str("  \"data_source\": \"real\",\n");
    out.push_str(&format!("  \"waypoint_count\": {},\n", meta.waypoint_count));
    out.push_str(&format!("  \"distance_m\": {:.1},\n", meta.distance_m));
    out.push_str(&format!(
        "  \"elevation_gain_m\": {:.1},\n",
        meta.elevation_gain_m
    ));
    out.push_str(&format!(
        "  \"elevation_loss_m\": {:.1},\n",
        meta.elevation_loss_m
    ));
    out.push_str(&format!(
        "  \"min_elevation_m\": {:.1},\n",
        meta.min_elevation_m
    ));
    out.push_str(&format!(
        "  \"max_elevation_m\": {:.1},\n",
        meta.max_elevation_m
    ));
    out.push_str(&format!(
        "  \"avg_grade_pct\": {:.2},\n",
        meta.avg_grade_pct
    ));
    out.push_str(&format!(
        "  \"max_grade_pct\": {:.2},\n",
        meta.max_grade_pct
    ));
    out.push_str("  \"elevation_profile\": [\n");
    for (i, pt) in meta.elevation_profile.iter().enumerate() {
        let comma = if i + 1 < meta.elevation_profile.len() {
            ","
        } else {
            ""
        };
        out.push_str(&format!(
            "    {{\"dist_m\": {:.1}, \"elevation_m\": {:.1}, \"grade_pct\": {:.2}}}{comma}\n",
            pt.dist_m, pt.elevation_m, pt.grade_pct
        ));
    }
    out.push_str("  ]\n}\n");
    out
}

/// Serializes waypoints as a clean JSON array matching the Sprint 3 `road_spline.json` schema.
pub fn serialize_road_spline_json(waypoints: &[SplineWaypoint]) -> String {
    let mut out = String::from("[\n");
    for (i, wp) in waypoints.iter().enumerate() {
        let comma = if i + 1 < waypoints.len() { "," } else { "" };
        out.push_str(&format!(
            "  {{\"index\": {}, \"distance_m\": {:.3}, \"x\": {:.3}, \"y\": {:.3}, \"z\": {:.3}, \"grade_pct\": {:.3}}}{comma}\n",
            wp.index, wp.distance_m, wp.x, wp.y, wp.z, wp.grade_pct
        ));
    }
    out.push(']');
    out.push('\n');
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn savitzky_golay_damps_single_meter_dem_spike() {
        let raw = vec![10.0, 10.5, 11.0, 12.5, 12.0, 12.5, 13.0, 13.5];
        let smoothed = smooth_savitzky_golay_5(&raw);
        let spike_err = (smoothed[3] - 11.5).abs();
        assert!(spike_err < (raw[3] - 11.5).abs());
    }

    #[test]
    fn build_road_spline_computes_grade_and_serializes_json() {
        let resampled: Vec<(f64, Point2D)> = (0..10)
            .map(|i| {
                let d = i as f64 * 5.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();
        // Constant 4% climb (0.2 m rise per 5 m step).
        let raw_elev: Vec<f64> = (0..10).map(|i| 10.0 + i as f64 * 0.2).collect();
        let spline = build_road_spline(&resampled, &raw_elev, 25.0).expect("valid spline");
        assert_eq!(spline.len(), 10);
        assert!((spline[4].grade_pct - 4.0).abs() < 0.2);

        let json = serialize_road_spline_json(&spline);
        assert!(json.contains("\"index\": 0"));
        assert!(json.contains("\"distance_m\": 0.000"));
        assert!(json.contains("\"grade_pct\":"));
    }

    #[test]
    fn grade_sanity_check_rejects_cliff_spike() {
        let resampled: Vec<(f64, Point2D)> = (0..6)
            .map(|i| {
                let d = i as f64 * 5.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();
        let bad_elev = vec![0.0, 0.0, 0.0, 20.0, 20.0, 20.0];
        assert!(build_road_spline(&resampled, &bad_elev, 25.0).is_err());
    }

    #[test]
    fn route_summary_meta_computes_gain_loss_and_downsamples_profile() {
        let resampled: Vec<(f64, Point2D)> = (0..60)
            .map(|i| {
                let d = i as f64 * 10.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();
        let raw_elev: Vec<f64> = (0..60)
            .map(|i| 10.0 + (i as f64 * 0.4) + if i > 40 { -0.6 * (i - 40) as f64 } else { 0.0 })
            .collect();
        let spline = build_road_spline(&resampled, &raw_elev, 25.0).expect("valid spline");
        let meta = build_route_summary_meta("coastal_intro", &spline, DEFAULT_META_PROFILE_POINTS)
            .expect("meta built");
        assert_eq!(meta.id, "coastal_intro");
        assert_eq!(meta.waypoint_count, 60);
        assert!((meta.distance_m - 590.0).abs() < 1e-6);
        assert!(meta.elevation_gain_m > 10.0);
        assert!(meta.elevation_loss_m > 1.0);
        assert!(meta.max_grade_pct >= meta.avg_grade_pct);
        assert_eq!(meta.elevation_profile.len(), DEFAULT_META_PROFILE_POINTS);
        assert_eq!(meta.elevation_profile[0].dist_m, 0.0);
        assert!((meta.elevation_profile.last().unwrap().dist_m - 590.0).abs() < 1e-6);

        let json = serialize_route_meta_json(&meta);
        assert!(json.contains("\"schema_version\": 1"));
        assert!(json.contains("\"data_source\": \"real\""));
        assert!(json.contains("\"elevation_profile\": ["));
    }

    #[test]
    fn dsm_step_edge_is_smoothed_while_large_cliff_still_fails() {
        let resampled: Vec<(f64, Point2D)> = (0..80)
            .map(|i| {
                let d = i as f64 * 5.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();

        // Simulate a ~4.6 m GLO-30 pixel step (~29% before smoothing) on a mountain pass.
        let dsm_step: Vec<f64> = (0..80)
            .map(|i| if i < 40 { 400.0 } else { 395.4 })
            .collect();
        let smoothed_step = build_road_spline(&resampled, &dsm_step, 25.0).expect("smoothed pass");
        let max_g = smoothed_step
            .iter()
            .map(|w| w.grade_pct.abs())
            .fold(0.0f64, f64::max);
        assert!(
            max_g < 15.0,
            "expected smoothed step < 15%, got {max_g:.2}%"
        );

        // Sustained 12% climb preserves exact start/end heights under odd reflection.
        let climb_resampled: Vec<(f64, Point2D)> = (0..100)
            .map(|i| {
                let d = i as f64 * 5.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();
        let climb_elev: Vec<f64> = (0..100).map(|i| i as f64 * 0.6).collect();
        let climb = build_road_spline(&climb_resampled, &climb_elev, 25.0).expect("valid climb");
        assert!((climb[0].y - 0.0).abs() < 1e-6);
        assert!((climb[99].y - 59.4).abs() < 1e-6);
        assert!((climb[50].grade_pct - 12.0).abs() < 0.01);

        // Localized ~27% tunnel/cliff ramp projects cleanly to <= 18.0% while preserving baseline.
        let ramp_elev: Vec<f64> = (0..80)
            .map(|i| {
                if i < 30 {
                    100.0
                } else if i < 50 {
                    100.0 + (i - 30) as f64 * 1.35
                } else {
                    127.0
                }
            })
            .collect();
        let relaxed = build_road_spline(&resampled, &ramp_elev, 25.0).expect("relaxed ramp");
        let relaxed_max = relaxed
            .iter()
            .map(|w| w.grade_pct.abs())
            .fold(0.0f64, f64::max);
        assert!(
            relaxed_max <= 18.01,
            "expected relaxed ramp <= 18.01%, got {relaxed_max:.2}%"
        );
        assert!((relaxed[0].y - 100.0).abs() < 1e-6);
        assert!((relaxed[79].y - 127.0).abs() < 1e-6);

        // Simulated ~180% raw / ~-120% smoothed coastal sea-cliff drop projects cleanly to <= 18.0%.
        let cliff_resampled: Vec<(f64, Point2D)> = (0..140)
            .map(|i| {
                let d = i as f64 * 5.0;
                (d, Point2D { x: d, z: 0.0 })
            })
            .collect();
        let cliff_elev: Vec<f64> = (0..140)
            .map(|i| {
                if i < 65 {
                    90.0
                } else if i < 75 {
                    90.0 - (i - 65) as f64 * 9.0
                } else {
                    0.0
                }
            })
            .collect();
        let cliff =
            build_road_spline(&cliff_resampled, &cliff_elev, 25.0).expect("projected sea cliff");
        let cliff_max = cliff
            .iter()
            .map(|w| w.grade_pct.abs())
            .fold(0.0f64, f64::max);
        assert!(
            cliff_max <= 18.01,
            "expected projected cliff <= 18.01%, got {cliff_max:.2}%"
        );
        assert!((cliff[0].y - 90.0).abs() < 1e-6);
        assert!((cliff[139].y - 0.0).abs() < 1e-6);

        // Truly corrupt 40 m vertical jump in 5 m (800% raw) still exceeds raw ceiling (+/-500%).
        let bad_cliff: Vec<f64> = (0..80).map(|i| if i < 40 { 0.0 } else { 40.0 }).collect();
        assert!(build_road_spline(&resampled, &bad_cliff, 25.0).is_err());
    }
}
