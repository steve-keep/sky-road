//! Zero-allocation runtime road spline loading and live distance/grade interpolation (US-M17).

use crate::route_loader::ElevationPoint;

/// Pre-parsed waypoint loaded from `road_spline.json`.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SplinePoint {
    pub index: usize,
    pub distance_m: f32,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub grade_pct: f32,
}

/// Interpolated pose and grade returned on the hot tick loop with zero heap allocations.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SplineSample {
    pub distance_m: f32,
    pub x: f32,
    pub y: f32,
    pub z: f32,
    pub forward_x: f32,
    pub forward_y: f32,
    pub forward_z: f32,
    pub grade_pct: f32,
}

/// Cached segment cursor enabling amortized O(1) lookups as distance advances monotonically.
#[derive(Debug, Clone, Copy, Default)]
pub struct SplineCursor {
    cached_index: usize,
}

impl SplineCursor {
    pub fn reset(&mut self) {
        self.cached_index = 0;
    }
}

/// Immutable road centerline spline parsed once before riding.
#[derive(Debug, Clone)]
pub struct RoadSpline {
    points: Vec<SplinePoint>,
    total_length_m: f32,
}

impl RoadSpline {
    /// Parses a `road_spline.json` array of `{ index, distance_m, x, y, z, grade_pct }` objects
    /// without introducing external JSON crate dependencies.
    pub fn from_json(json: &str) -> Result<Self, &'static str> {
        let trimmed = json.trim();
        let inner = trimmed
            .strip_prefix('[')
            .and_then(|s| s.strip_suffix(']'))
            .ok_or("road_spline.json must be a JSON array")?;

        let mut points: Vec<SplinePoint> = Vec::new();
        let mut search = inner;
        while let Some(open) = search.find('{') {
            let after_open = &search[open + 1..];
            let close = after_open
                .find('}')
                .ok_or("Unterminated object in road_spline.json")?;
            let obj = &after_open[..close];
            let point = parse_waypoint_object(obj, points.len())?;
            if let Some(prev) = points.last() {
                if point.distance_m <= prev.distance_m {
                    return Err("road_spline.json distance_m values must strictly increase");
                }
            }
            points.push(point);
            search = &after_open[close + 1..];
        }

        if points.len() < 2 {
            return Err("road_spline.json must contain at least 2 waypoints");
        }
        let total_length_m = points[points.len() - 1].distance_m;
        Ok(Self {
            points,
            total_length_m,
        })
    }

    /// Converts a bundled `RouteMeta` elevation profile into a gentle S-curve preview spline
    /// when preprocessed `road_spline.json` files are not yet built from raw OSM/DEM data.
    pub fn from_elevation_profile(profile: &[ElevationPoint]) -> Result<Self, &'static str> {
        if profile.len() < 2 {
            return Err("Elevation profile must contain at least 2 points");
        }
        let mut points = Vec::with_capacity(profile.len());
        let mut x = 0.0f32;
        let mut z = 0.0f32;
        for (i, pt) in profile.iter().enumerate() {
            if i > 0 {
                let ds = (pt.dist_m - profile[i - 1].dist_m).max(1.0);
                let heading = (pt.dist_m * 0.0011).sin() * 0.42;
                x += heading.sin() * ds;
                z -= heading.cos() * ds;
            }
            points.push(SplinePoint {
                index: i,
                distance_m: pt.dist_m,
                x,
                y: pt.elevation_m,
                z,
                grade_pct: pt.grade_pct,
            });
        }
        let total_length_m = points[points.len() - 1].distance_m;
        Ok(Self {
            points,
            total_length_m,
        })
    }

    pub fn points(&self) -> &[SplinePoint] {
        &self.points
    }

    pub fn total_length_m(&self) -> f32 {
        self.total_length_m
    }

    /// Samples C1-continuous cubic Hermite position, unit forward tangent, and grade %
    /// with zero heap allocations.
    pub fn sample(&self, distance_m: f32, cursor: &mut SplineCursor) -> SplineSample {
        let clamped_d = if distance_m.is_finite() {
            distance_m.clamp(0.0, self.total_length_m)
        } else {
            0.0
        };

        let last_seg = self.points.len() - 2;
        let mut seg = cursor.cached_index.min(last_seg);

        if clamped_d < self.points[seg].distance_m || clamped_d > self.points[seg + 1].distance_m {
            // Fast forward step for typical monotonic ticks, binary search on large jumps/seeks.
            if seg < last_seg
                && clamped_d >= self.points[seg + 1].distance_m
                && clamped_d <= self.points[seg + 2].distance_m
            {
                seg += 1;
            } else {
                seg = self.find_segment_binary(clamped_d);
            }
        }
        cursor.cached_index = seg;

        let p1 = self.points[seg];
        let p2 = self.points[seg + 1];
        let h = (p2.distance_m - p1.distance_m).max(1e-6);
        let u = ((clamped_d - p1.distance_m) / h).clamp(0.0, 1.0);
        let u2 = u * u;
        let u3 = u2 * u;

        let t1 = self.tangent_at(seg);
        let t2 = self.tangent_at(seg + 1);
        let m1x = t1.0 * h;
        let m1y = t1.1 * h;
        let m1z = t1.2 * h;
        let m2x = t2.0 * h;
        let m2y = t2.1 * h;
        let m2z = t2.2 * h;

        let h00 = 2.0 * u3 - 3.0 * u2 + 1.0;
        let h10 = u3 - 2.0 * u2 + u;
        let h01 = -2.0 * u3 + 3.0 * u2;
        let h11 = u3 - u2;

        let x = h00 * p1.x + h10 * m1x + h01 * p2.x + h11 * m2x;
        let y = h00 * p1.y + h10 * m1y + h01 * p2.y + h11 * m2y;
        let z = h00 * p1.z + h10 * m1z + h01 * p2.z + h11 * m2z;

        // Exact analytic derivative d(pos)/du guarantees C1 continuous heading across boundaries.
        let dh00 = 6.0 * u2 - 6.0 * u;
        let dh10 = 3.0 * u2 - 4.0 * u + 1.0;
        let dh01 = -6.0 * u2 + 6.0 * u;
        let dh11 = 3.0 * u2 - 2.0 * u;

        let mut dx = dh00 * p1.x + dh10 * m1x + dh01 * p2.x + dh11 * m2x;
        let mut dy = dh00 * p1.y + dh10 * m1y + dh01 * p2.y + dh11 * m2y;
        let mut dz = dh00 * p1.z + dh10 * m1z + dh01 * p2.z + dh11 * m2z;
        let mut len_sq = dx * dx + dy * dy + dz * dz;
        if len_sq < 1e-8 {
            dx = p2.x - p1.x;
            dy = p2.y - p1.y;
            dz = p2.z - p1.z;
            len_sq = dx * dx + dy * dy + dz * dz;
        }
        let inv_len = 1.0 / len_sq.sqrt().max(1e-6);

        SplineSample {
            distance_m: clamped_d,
            x,
            y,
            z,
            forward_x: dx * inv_len,
            forward_y: dy * inv_len,
            forward_z: dz * inv_len,
            grade_pct: p1.grade_pct + (p2.grade_pct - p1.grade_pct) * u,
        }
    }

    /// Finite-difference tangent per unit arc distance for C1 Catmull-Rom / Hermite continuity.
    fn tangent_at(&self, idx: usize) -> (f32, f32, f32) {
        let last = self.points.len() - 1;
        let (a, b) = if idx == 0 {
            (self.points[0], self.points[1])
        } else if idx >= last {
            (self.points[last - 1], self.points[last])
        } else {
            (self.points[idx - 1], self.points[idx + 1])
        };
        let span = (b.distance_m - a.distance_m).max(1e-6);
        (
            (b.x - a.x) / span,
            (b.y - a.y) / span,
            (b.z - a.z) / span,
        )
    }

    fn find_segment_binary(&self, dist: f32) -> usize {
        let mut lo = 0usize;
        let mut hi = self.points.len() - 2;
        while lo < hi {
            let mid = lo + (hi - lo) / 2;
            if self.points[mid + 1].distance_m < dist {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        lo
    }
}

fn parse_waypoint_object(obj: &str, fallback_index: usize) -> Result<SplinePoint, &'static str> {
    let mut index = fallback_index;
    let mut distance_m: Option<f32> = None;
    let mut x: Option<f32> = None;
    let mut y: Option<f32> = None;
    let mut z: Option<f32> = None;
    let mut grade_pct: Option<f32> = None;

    for pair in obj.split(',') {
        let Some((raw_key, raw_val)) = pair.split_once(':') else {
            continue;
        };
        let key = raw_key.trim().trim_matches('"');
        let val_str = raw_val.trim();
        match key {
            "index" => {
                index = val_str
                    .parse::<usize>()
                    .map_err(|_| "Invalid index in road_spline.json")?;
            }
            "distance_m" => distance_m = Some(parse_finite_f32(val_str)?),
            "x" => x = Some(parse_finite_f32(val_str)?),
            "y" => y = Some(parse_finite_f32(val_str)?),
            "z" => z = Some(parse_finite_f32(val_str)?),
            "grade_pct" => grade_pct = Some(parse_finite_f32(val_str)?),
            _ => {}
        }
    }

    Ok(SplinePoint {
        index,
        distance_m: distance_m.ok_or("Missing distance_m in road_spline.json")?,
        x: x.ok_or("Missing x in road_spline.json")?,
        y: y.ok_or("Missing y in road_spline.json")?,
        z: z.ok_or("Missing z in road_spline.json")?,
        grade_pct: grade_pct.ok_or("Missing grade_pct in road_spline.json")?,
    })
}

fn parse_finite_f32(s: &str) -> Result<f32, &'static str> {
    let val = s
        .parse::<f32>()
        .map_err(|_| "Invalid numeric value in road_spline.json")?;
    if !val.is_finite() {
        return Err("Non-finite numeric value in road_spline.json");
    }
    Ok(val)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::route_loader::list_routes;

    const SAMPLE_JSON: &str = r#"[
      {"index": 0, "distance_m": 0.0, "x": 0.0, "y": 10.0, "z": 0.0, "grade_pct": 2.0},
      {"index": 1, "distance_m": 10.0, "x": 10.0, "y": 10.2, "z": 0.0, "grade_pct": 4.0},
      {"index": 2, "distance_m": 20.0, "x": 20.0, "y": 10.6, "z": 0.0, "grade_pct": 6.0}
    ]"#;

    #[test]
    fn parses_json_and_interpolates_with_cached_cursor() {
        let spline = RoadSpline::from_json(SAMPLE_JSON).expect("valid json");
        assert_eq!(spline.points().len(), 3);
        assert!((spline.total_length_m() - 20.0).abs() < 1e-5);

        let mut cursor = SplineCursor::default();
        let mid = spline.sample(5.0, &mut cursor);
        assert!((mid.x - 5.0).abs() < 1e-5);
        assert!((mid.y - 10.0875).abs() < 1e-4);
        assert!((mid.grade_pct - 3.0).abs() < 1e-5);
        assert!(mid.forward_x > 0.99);

        // Advance smoothly into second segment and then seek back to 0.
        let s2 = spline.sample(15.0, &mut cursor);
        assert!((s2.x - 15.0).abs() < 1e-5);
        assert!((s2.grade_pct - 5.0).abs() < 1e-5);

        let s0 = spline.sample(-5.0, &mut cursor);
        assert!((s0.distance_m - 0.0).abs() < 1e-5);
        assert!((s0.grade_pct - 2.0).abs() < 1e-5);

        let send = spline.sample(999.0, &mut cursor);
        assert!((send.distance_m - 20.0).abs() < 1e-5);

        cursor.reset();
        let nan_sample = spline.sample(f32::NAN, &mut cursor);
        assert!((nan_sample.distance_m - 0.0).abs() < 1e-5);
    }

    #[test]
    fn rejects_invalid_spline_json() {
        assert!(RoadSpline::from_json("{}").is_err());
        assert!(RoadSpline::from_json("[{\"index\": 0}]").is_err());
        let non_mono = r#"[
          {"index": 0, "distance_m": 10.0, "x": 0.0, "y": 0.0, "z": 0.0, "grade_pct": 0.0},
          {"index": 1, "distance_m": 10.0, "x": 5.0, "y": 0.0, "z": 0.0, "grade_pct": 0.0}
        ]"#;
        assert!(RoadSpline::from_json(non_mono).is_err());
    }

    #[test]
    fn builds_fallback_spline_from_bundled_route_profile() {
        let routes = list_routes();
        let spline =
            RoadSpline::from_elevation_profile(&routes[0].elevation_profile).expect("profile ok");
        assert!(spline.total_length_m() > 1000.0);
        let mut cursor = SplineCursor::default();
        let sample = spline.sample(spline.total_length_m() * 0.5, &mut cursor);
        let norm = (sample.forward_x * sample.forward_x
            + sample.forward_y * sample.forward_y
            + sample.forward_z * sample.forward_z)
            .sqrt();
        assert!((norm - 1.0).abs() < 1e-4);
    }

    #[test]
    fn hermite_sample_is_c1_continuous_across_corner_boundary() {
        let corner_json = r#"[
          {"index": 0, "distance_m": 0.0, "x": 0.0, "y": 100.0, "z": 0.0, "grade_pct": 8.0},
          {"index": 1, "distance_m": 10.0, "x": 0.0, "y": 101.0, "z": -10.0, "grade_pct": 10.0},
          {"index": 2, "distance_m": 20.0, "x": 10.0, "y": 102.5, "z": -10.0, "grade_pct": 15.0},
          {"index": 3, "distance_m": 30.0, "x": 10.0, "y": 104.0, "z": 0.0, "grade_pct": 15.0}
        ]"#;
        let spline = RoadSpline::from_json(corner_json).expect("corner spline");
        let mut cursor = SplineCursor::default();
        let before = spline.sample(9.995, &mut cursor);
        let after = spline.sample(10.005, &mut cursor);
        let pos_gap = ((after.x - before.x).powi(2)
            + (after.y - before.y).powi(2)
            + (after.z - before.z).powi(2))
        .sqrt();
        let dot = before.forward_x * after.forward_x
            + before.forward_y * after.forward_y
            + before.forward_z * after.forward_z;
        assert!(pos_gap < 0.05, "position jump across corner: {pos_gap}");
        assert!(dot > 0.9999, "heading snapped across corner: dot={dot}");
    }
}
