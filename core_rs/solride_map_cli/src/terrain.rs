//! Local terrain corridor generation, roadbed carving, and `terrain_height.bin` serialization.

use crate::dem::DemGrid;
use crate::projection::{LocalProjection, Point2D};
use crate::smoothing::SplineWaypoint;

/// Binary magic header for `terrain_height.bin` (`SRHT` v1 little-endian).
pub const TERRAIN_MAGIC: [u8; 4] = *b"SRHT";
pub const TERRAIN_VERSION: u32 = 1;
/// Slight recess under the road ribbon so carved terrain never z-fights or pokes through asphalt.
pub const ROAD_RECESS_M: f64 = 0.08;

/// Terrain corridor carving parameters matching Sprint 3 US-M16.
#[derive(Debug, Clone, Copy)]
pub struct TerrainConfig {
    /// Horizontal buffer on either side of the road spline bounding box (meters).
    pub buffer_m: f64,
    /// Grid vertex spacing (meters).
    pub cell_size_m: f64,
    /// Half-width of the flattened roadbed (`3.5 m` = `7.0 m` road width).
    pub road_half_width_m: f64,
    /// Smoothstep shoulder blend zone width outside the roadbed edge (`4.0 m`).
    pub shoulder_blend_m: f64,
}

impl Default for TerrainConfig {
    fn default() -> Self {
        Self {
            buffer_m: 150.0,
            cell_size_m: 10.0,
            road_half_width_m: 3.5,
            shoulder_blend_m: 4.0,
        }
    }
}

/// Carved heightmap grid exported to `godot_app` as `terrain_height.bin`.
#[derive(Debug, Clone, PartialEq)]
pub struct TerrainGrid {
    pub width: u32,
    pub height: u32,
    pub cell_size_m: f32,
    pub origin_x: f32,
    pub origin_z: f32,
    pub heights: Vec<f32>,
}

fn nearest_road_point(px: f64, pz: f64, spline: &[SplineWaypoint]) -> (f64, f64) {
    let mut best_dist_sq = f64::INFINITY;
    let mut best_y = spline[0].y;
    for pair in spline.windows(2) {
        let a = pair[0];
        let b = pair[1];
        let dx = b.x - a.x;
        let dz = b.z - a.z;
        let len_sq = dx * dx + dz * dz;
        let t = if len_sq > 1e-9 {
            (((px - a.x) * dx + (pz - a.z) * dz) / len_sq).clamp(0.0, 1.0)
        } else {
            0.0
        };
        let cx = a.x + dx * t;
        let cz = a.z + dz * t;
        let dist_sq = (px - cx) * (px - cx) + (pz - cz) * (pz - cz);
        if dist_sq < best_dist_sq {
            best_dist_sq = dist_sq;
            best_y = a.y + (b.y - a.y) * t;
        }
    }
    (best_dist_sq.sqrt(), best_y)
}

fn smoothstep(t: f64) -> f64 {
    let x = t.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

/// Generates a local carved terrain grid around `spline`, flattening roadbed + shoulder blend.
pub fn build_carved_terrain(
    spline: &[SplineWaypoint],
    proj: &LocalProjection,
    dem: &DemGrid,
    config: &TerrainConfig,
) -> Result<TerrainGrid, String> {
    if spline.len() < 2 {
        return Err("Spline must contain at least 2 waypoints to build terrain".to_string());
    }
    let mut min_x = f64::INFINITY;
    let mut max_x = f64::NEG_INFINITY;
    let mut min_z = f64::INFINITY;
    let mut max_z = f64::NEG_INFINITY;
    for wp in spline {
        min_x = min_x.min(wp.x);
        max_x = max_x.max(wp.x);
        min_z = min_z.min(wp.z);
        max_z = max_z.max(wp.z);
    }

    let origin_x = min_x - config.buffer_m;
    let origin_z = min_z - config.buffer_m;
    let span_x = (max_x + config.buffer_m) - origin_x;
    let span_z = (max_z + config.buffer_m) - origin_z;
    let width = ((span_x / config.cell_size_m).ceil() as usize + 1).max(2);
    let height = ((span_z / config.cell_size_m).ceil() as usize + 1).max(2);

    let mut heights = Vec::with_capacity(width * height);
    let outer_edge = config.road_half_width_m + config.shoulder_blend_m;

    for row in 0..height {
        let gz = origin_z + row as f64 * config.cell_size_m;
        for col in 0..width {
            let gx = origin_x + col as f64 * config.cell_size_m;
            let (dist_to_road, road_y) = nearest_road_point(gx, gz, spline);
            let geo = proj.unproject(Point2D { x: gx, z: gz });
            let raw_y = dem
                .sample_bilinear(geo.lat, geo.lon)
                .map(|v| v as f64)
                .unwrap_or(road_y);

            let carved_target = road_y - ROAD_RECESS_M;
            let final_y = if dist_to_road <= config.road_half_width_m {
                carved_target
            } else if dist_to_road <= outer_edge {
                let blend =
                    smoothstep((dist_to_road - config.road_half_width_m) / config.shoulder_blend_m);
                carved_target + (raw_y - carved_target) * blend
            } else {
                raw_y
            };
            heights.push(final_y as f32);
        }
    }

    Ok(TerrainGrid {
        width: width as u32,
        height: height as u32,
        cell_size_m: config.cell_size_m as f32,
        origin_x: origin_x as f32,
        origin_z: origin_z as f32,
        heights,
    })
}

impl TerrainGrid {
    /// Encodes the grid into the compact `SRHT` v1 little-endian binary format.
    pub fn to_bytes(&self) -> Vec<u8> {
        let mut out = Vec::with_capacity(24 + self.heights.len() * 4);
        out.extend_from_slice(&TERRAIN_MAGIC);
        out.extend_from_slice(&TERRAIN_VERSION.to_le_bytes());
        out.extend_from_slice(&self.width.to_le_bytes());
        out.extend_from_slice(&self.height.to_le_bytes());
        out.extend_from_slice(&self.cell_size_m.to_le_bytes());
        out.extend_from_slice(&self.origin_x.to_le_bytes());
        out.extend_from_slice(&self.origin_z.to_le_bytes());
        for h in &self.heights {
            out.extend_from_slice(&h.to_le_bytes());
        }
        out
    }

    /// Decodes a `SRHT` v1 little-endian binary payload.
    pub fn from_bytes(bytes: &[u8]) -> Result<Self, String> {
        if bytes.len() < 28 {
            return Err("terrain_height.bin too short for SRHT header".to_string());
        }
        if bytes[0..4] != TERRAIN_MAGIC {
            return Err("Invalid terrain_height.bin magic (expected SRHT)".to_string());
        }
        let version = u32::from_le_bytes([bytes[4], bytes[5], bytes[6], bytes[7]]);
        if version != TERRAIN_VERSION {
            return Err(format!("Unsupported SRHT version {version}"));
        }
        let width = u32::from_le_bytes([bytes[8], bytes[9], bytes[10], bytes[11]]);
        let height = u32::from_le_bytes([bytes[12], bytes[13], bytes[14], bytes[15]]);
        let cell_size_m = f32::from_le_bytes([bytes[16], bytes[17], bytes[18], bytes[19]]);
        let origin_x = f32::from_le_bytes([bytes[20], bytes[21], bytes[22], bytes[23]]);
        let origin_z = f32::from_le_bytes([bytes[24], bytes[25], bytes[26], bytes[27]]);

        let count = (width as usize)
            .checked_mul(height as usize)
            .ok_or_else(|| "SRHT grid dimension overflow".to_string())?;
        let expected_len = 28 + count * 4;
        if bytes.len() < expected_len {
            return Err(format!(
                "Truncated SRHT height payload: got {} bytes, expected {expected_len}",
                bytes.len()
            ));
        }

        let mut heights = Vec::with_capacity(count);
        for i in 0..count {
            let off = 28 + i * 4;
            heights.push(f32::from_le_bytes([
                bytes[off],
                bytes[off + 1],
                bytes[off + 2],
                bytes[off + 3],
            ]));
        }

        Ok(Self {
            width,
            height,
            cell_size_m,
            origin_x,
            origin_z,
            heights,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::projection::GeoPoint;

    #[test]
    fn carves_roadbed_and_round_trips_srht_binary() {
        let proj = LocalProjection::from_origin(GeoPoint {
            lat: 39.515,
            lon: 2.745,
        });
        let dem = DemGrid {
            width: 2,
            height: 2,
            lon_min: 2.70,
            lat_max: 39.55,
            scale_lon: 0.10,
            scale_lat: 0.10,
            nodata: None,
            // Flat 25 m hillside across entire area while road sits at 12 m.
            elevations: vec![25.0, 25.0, 25.0, 25.0],
        };
        let spline = vec![
            SplineWaypoint {
                index: 0,
                distance_m: 0.0,
                x: 0.0,
                y: 12.0,
                z: 0.0,
                grade_pct: 0.0,
            },
            SplineWaypoint {
                index: 1,
                distance_m: 20.0,
                x: 20.0,
                y: 12.0,
                z: 0.0,
                grade_pct: 0.0,
            },
        ];
        let cfg = TerrainConfig {
            buffer_m: 20.0,
            cell_size_m: 5.0,
            road_half_width_m: 3.5,
            shoulder_blend_m: 4.0,
        };
        let grid = build_carved_terrain(&spline, &proj, &dem, &cfg).expect("terrain built");
        assert!(grid.width >= 10 && grid.height >= 8);

        // Vertex on the road centerline (x=0, z=0 -> col=4, row=4) must be carved to 12.0 - 0.08.
        let center_h = grid.heights[4 * grid.width as usize + 4];
        assert!((center_h - (12.0 - ROAD_RECESS_M as f32)).abs() < 0.02);

        // Far corner (outside buffer) stays at DEM height (25.0 m).
        assert!((grid.heights[0] - 25.0).abs() < 0.02);

        let bytes = grid.to_bytes();
        let decoded = TerrainGrid::from_bytes(&bytes).expect("round-trip decode");
        assert_eq!(decoded, grid);
        assert!(TerrainGrid::from_bytes(b"BAD").is_err());
    }
}
