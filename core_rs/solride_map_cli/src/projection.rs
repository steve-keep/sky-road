//! WGS84-to-local-metric projection, OSM way stitching, and uniform polyline resampling.

/// Geographic coordinate in WGS84 decimal degrees.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct GeoPoint {
    pub lat: f64,
    pub lon: f64,
}

/// Local horizontal coordinate in meters (+X east, -Z north to match Godot Y-up).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Point2D {
    pub x: f64,
    pub z: f64,
}

/// Geographic bounding box in WGS84 decimal degrees.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct BBox {
    pub min_lat: f64,
    pub max_lat: f64,
    pub min_lon: f64,
    pub max_lon: f64,
}

/// Canonical identifiers for the four bundled Mallorca sectors built by `solride_map_cli`.
pub const ALL_SECTOR_IDS: &[&str] = &[
    "coastal_intro",
    "coll_de_soller",
    "cap_de_formentor",
    "sa_calobra",
];

impl BBox {
    /// Default ~4.4 km Coastal Intro Loop target window along Palma Bay, Mallorca.
    pub fn coastal_intro_sector() -> Self {
        Self {
            min_lat: 39.500,
            max_lat: 39.532,
            min_lon: 2.725,
            max_lon: 2.765,
        }
    }

    /// Coll de Sóller (Ma-11A) switchback pass between Bunyola and Sóller in Serra de Tramuntana.
    pub fn coll_de_soller_sector() -> Self {
        Self {
            min_lat: 39.705,
            max_lat: 39.756,
            min_lon: 2.668,
            max_lon: 2.720,
        }
    }

    /// Cap de Formentor (Ma-2210) cliffside peninsula sector from Mirador d'Es Colomer toward the cape.
    pub fn cap_de_formentor_sector() -> Self {
        Self {
            min_lat: 39.922,
            max_lat: 39.962,
            min_lon: 3.115,
            max_lon: 3.195,
        }
    }

    /// Sa Calobra (Ma-2141) hairpin descent/climb sector spanning Port de Sa Calobra to Coll dels Reis.
    pub fn sa_calobra_sector() -> Self {
        Self {
            min_lat: 39.814,
            max_lat: 39.855,
            min_lon: 2.794,
            max_lon: 2.838,
        }
    }

    /// Resolves a sector bounding box by canonical route ID.
    pub fn for_sector(sector_id: &str) -> Option<Self> {
        match sector_id {
            "coastal_intro" => Some(Self::coastal_intro_sector()),
            "coll_de_soller" => Some(Self::coll_de_soller_sector()),
            "cap_de_formentor" => Some(Self::cap_de_formentor_sector()),
            "sa_calobra" => Some(Self::sa_calobra_sector()),
            _ => None,
        }
    }

    pub fn contains(&self, lat: f64, lon: f64) -> bool {
        lat >= self.min_lat && lat <= self.max_lat && lon >= self.min_lon && lon <= self.max_lon
    }
}

/// Tangent-plane equirectangular projection using standard WGS84 mid-latitude scale factors.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct LocalProjection {
    pub origin_lat: f64,
    pub origin_lon: f64,
    pub meters_per_deg_lat: f64,
    pub meters_per_deg_lon: f64,
}

impl LocalProjection {
    pub fn from_origin(origin: GeoPoint) -> Self {
        let phi = origin.lat.to_radians();
        let meters_per_deg_lat =
            111_132.92 - 559.82 * (2.0 * phi).cos() + 1.175 * (4.0 * phi).cos();
        let meters_per_deg_lon = 111_412.84 * phi.cos() - 93.5 * (3.0 * phi).cos();
        Self {
            origin_lat: origin.lat,
            origin_lon: origin.lon,
            meters_per_deg_lat,
            meters_per_deg_lon,
        }
    }

    /// Projects WGS84 `(lat, lon)` to local metric `(x, z)` (+X east, -Z north).
    pub fn project(&self, point: GeoPoint) -> Point2D {
        let x = (point.lon - self.origin_lon) * self.meters_per_deg_lon;
        let z = -(point.lat - self.origin_lat) * self.meters_per_deg_lat;
        Point2D { x, z }
    }

    /// Unprojects local metric `(x, z)` back to WGS84 `(lat, lon)`.
    pub fn unproject(&self, local: Point2D) -> GeoPoint {
        let lon = self.origin_lon + local.x / self.meters_per_deg_lon;
        let lat = self.origin_lat - local.z / self.meters_per_deg_lat;
        GeoPoint { lat, lon }
    }
}

/// Greedily stitches connected OSM way node-ID chains into the longest continuous centerline.
pub fn stitch_way_segments(ways: &[Vec<u64>]) -> Vec<u64> {
    let mut best: Vec<u64> = Vec::new();
    let valid: Vec<&Vec<u64>> = ways.iter().filter(|w| w.len() >= 2).collect();
    if valid.is_empty() {
        return best;
    }

    for start_idx in 0..valid.len() {
        let mut used = vec![false; valid.len()];
        used[start_idx] = true;
        let mut chain = valid[start_idx].clone();

        loop {
            let mut extended = false;
            let chain_end = *chain.last().unwrap_or(&0);
            let chain_start = *chain.first().unwrap_or(&0);

            for (idx, seg) in valid.iter().enumerate() {
                if used[idx] {
                    continue;
                }
                let seg_start = seg[0];
                let seg_end = seg[seg.len() - 1];
                if seg_start == chain_end {
                    chain.extend_from_slice(&seg[1..]);
                    used[idx] = true;
                    extended = true;
                    break;
                }
                if seg_end == chain_end {
                    chain.extend(seg.iter().rev().skip(1).copied());
                    used[idx] = true;
                    extended = true;
                    break;
                }
                if seg_end == chain_start {
                    let mut prefix = seg[..seg.len() - 1].to_vec();
                    prefix.extend_from_slice(&chain);
                    chain = prefix;
                    used[idx] = true;
                    extended = true;
                    break;
                }
                if seg_start == chain_start {
                    let mut prefix: Vec<u64> =
                        seg.iter().rev().take(seg.len() - 1).copied().collect();
                    prefix.extend_from_slice(&chain);
                    chain = prefix;
                    used[idx] = true;
                    extended = true;
                    break;
                }
            }

            if !extended {
                break;
            }
        }

        if chain.len() > best.len() {
            best = chain;
        }
    }

    best
}

/// Resamples a metric polyline at uniform `interval_m` arc-length spacing (default 5.0 m).
pub fn resample_polyline(points: &[Point2D], interval_m: f64) -> Vec<(f64, Point2D)> {
    if points.len() < 2 || interval_m <= 0.0 || !interval_m.is_finite() {
        return Vec::new();
    }

    let mut cumulative = Vec::with_capacity(points.len());
    cumulative.push(0.0);
    for i in 1..points.len() {
        let dx = points[i].x - points[i - 1].x;
        let dz = points[i].z - points[i - 1].z;
        let step = (dx * dx + dz * dz).sqrt();
        cumulative.push(cumulative[i - 1] + step);
    }

    let total_len = *cumulative.last().unwrap_or(&0.0);
    if total_len <= 0.0 {
        return Vec::new();
    }

    let mut out = Vec::new();
    let mut dist = 0.0;
    let mut seg_idx = 0usize;

    while dist <= total_len {
        while seg_idx + 1 < cumulative.len() - 1 && cumulative[seg_idx + 1] < dist {
            seg_idx += 1;
        }
        let d0 = cumulative[seg_idx];
        let d1 = cumulative[seg_idx + 1];
        let span = d1 - d0;
        let t = if span > 1e-9 {
            ((dist - d0) / span).clamp(0.0, 1.0)
        } else {
            0.0
        };
        let p0 = points[seg_idx];
        let p1 = points[seg_idx + 1];
        out.push((
            dist,
            Point2D {
                x: p0.x + (p1.x - p0.x) * t,
                z: p0.z + (p1.z - p0.z) * t,
            },
        ));
        dist += interval_m;
    }

    // Ensure the final endpoint is included when not landing directly on a multiple.
    if let Some((last_d, _)) = out.last() {
        if (total_len - *last_d) > 0.25 {
            out.push((total_len, points[points.len() - 1]));
        }
    }

    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn projection_round_trip_matches_mallorca_scale() {
        let origin = GeoPoint {
            lat: 39.515,
            lon: 2.745,
        };
        let proj = LocalProjection::from_origin(origin);
        assert!((110_800.0..111_300.0).contains(&proj.meters_per_deg_lat));
        assert!((85_000.0..86_500.0).contains(&proj.meters_per_deg_lon));

        let target = GeoPoint {
            lat: 39.524,
            lon: 2.757,
        };
        let local = proj.project(target);
        assert!(local.x > 900.0 && local.x < 1_150.0);
        assert!(local.z < -900.0 && local.z > -1_100.0);

        let back = proj.unproject(local);
        assert!((back.lat - target.lat).abs() < 1e-8);
        assert!((back.lon - target.lon).abs() < 1e-8);
    }

    #[test]
    fn stitch_joins_forward_and_reversed_segments() {
        let ways = vec![
            vec![3, 2, 1],
            vec![3, 4, 5],
            vec![6, 5],
            vec![99, 100], // disconnected shorter island
        ];
        let stitched = stitch_way_segments(&ways);
        assert!(stitched == vec![1, 2, 3, 4, 5, 6] || stitched == vec![6, 5, 4, 3, 2, 1]);
        assert!(stitch_way_segments(&[]).is_empty());
    }

    #[test]
    fn resample_produces_uniform_5m_intervals() {
        let line = vec![
            Point2D { x: 0.0, z: 0.0 },
            Point2D { x: 10.0, z: 0.0 },
            Point2D { x: 10.0, z: -12.0 },
        ];
        let resampled = resample_polyline(&line, 5.0);
        assert_eq!(resampled.len(), 6); // 0, 5, 10, 15, 20, 22
        assert!((resampled[0].0 - 0.0).abs() < 1e-6);
        assert!((resampled[2].1.x - 10.0).abs() < 1e-6);
        assert!((resampled[3].1.z - -5.0).abs() < 1e-6);
        assert!((resampled[5].0 - 22.0).abs() < 1e-6);
        assert!(resample_polyline(&line[..1], 5.0).is_empty());
        assert!(resample_polyline(&line, 0.0).is_empty());
    }

    #[test]
    fn bbox_contains_expected_coastal_coords() {
        let bbox = BBox::coastal_intro_sector();
        assert!(bbox.contains(39.515, 2.745));
        assert!(!bbox.contains(39.80, 2.745));
    }

    #[test]
    fn all_four_sector_bboxes_lie_inside_mallorca_dem() {
        // Verified Copernicus DEM bounds: lat [39.2400, 39.9800], lon [2.2800, 3.5000].
        for id in ALL_SECTOR_IDS {
            let bbox = BBox::for_sector(id).unwrap_or_else(|| panic!("missing bbox for {id}"));
            assert!(bbox.min_lat < bbox.max_lat, "lat ordering for {id}");
            assert!(bbox.min_lon < bbox.max_lon, "lon ordering for {id}");
            assert!(
                bbox.min_lat >= 39.24 && bbox.max_lat <= 39.98,
                "lat out of DEM bounds for {id}: {:?}",
                bbox
            );
            assert!(
                bbox.min_lon >= 2.28 && bbox.max_lon <= 3.50,
                "lon out of DEM bounds for {id}: {:?}",
                bbox
            );
        }
        assert!(BBox::for_sector("unknown_sector").is_none());
    }
}
