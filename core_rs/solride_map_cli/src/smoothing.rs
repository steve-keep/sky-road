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

/// Builds smoothed waypoints with central-difference grade % and enforces `max_grade_pct`.
pub fn build_road_spline(
    resampled: &[(f64, Point2D)],
    raw_elevations: &[f64],
    max_grade_pct: f64,
) -> Result<Vec<SplineWaypoint>, String> {
    if resampled.len() < 2 || resampled.len() != raw_elevations.len() {
        return Err("Resampled polyline and elevation array must match (>= 2 points)".to_string());
    }
    // Two passes: Savitzky-Golay preserves crest curvature, followed by a light 3-pt pass.
    let sg = smooth_savitzky_golay_5(raw_elevations);
    let smoothed = smooth_moving_average(&sg, 1);

    let mut waypoints = Vec::with_capacity(resampled.len());
    for i in 0..resampled.len() {
        let (dist, pt) = resampled[i];
        let grade_pct = if i == 0 {
            let dd = (resampled[1].0 - dist).max(1e-6);
            ((smoothed[1] - smoothed[0]) / dd) * 100.0
        } else if i == resampled.len() - 1 {
            let dd = (dist - resampled[i - 1].0).max(1e-6);
            ((smoothed[i] - smoothed[i - 1]) / dd) * 100.0
        } else {
            let dd = (resampled[i + 1].0 - resampled[i - 1].0).max(1e-6);
            ((smoothed[i + 1] - smoothed[i - 1]) / dd) * 100.0
        };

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
}
