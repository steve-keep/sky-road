//! Local terrain corridor generation, roadbed carving, `terrain_height.bin` & `terrain_mask.png`.

use crate::dem::DemGrid;
use crate::projection::{LocalProjection, Point2D};
use crate::smoothing::SplineWaypoint;
use flate2::write::ZlibEncoder;
use flate2::Compression;
use std::io::Write;

/// Binary magic header for `terrain_height.bin` (`SRHT` v1 little-endian).
pub const TERRAIN_MAGIC: [u8; 4] = *b"SRHT";
pub const TERRAIN_VERSION: u32 = 1;
/// Recess under the road ribbon so carved terrain never z-fights or pokes through asphalt.
pub const ROAD_RECESS_M: f64 = 0.35;
/// Nominal sea-level water datum used by SRHT intersection diagnostics (meters).
pub const WATER_PLANE_Y_M: f64 = 0.0;
/// Minimum elevation floor for carved inland roadbed/shoulder vertices when road_y >= 0.45 m.
pub const INLAND_MIN_CLEARANCE_M: f64 = 0.25;
/// Gradient threshold (`|dY/dX|` or `|dY/dZ|`, 1.0 = 45 deg) flagged as an extreme cliff step.
pub const EXTREME_SLOPE_DYDX: f64 = 1.0;
/// Distance outside the roadbed edge where the red biome-mask channel reaches `1.0`.
pub const MASK_ROAD_OUTER_M: f64 = 12.0;
/// Surface-normal slope (`1.0 - normal.y`) where the green mask channel reaches `1.0`.
pub const MASK_SLOPE_CLIFF: f64 = 0.48;
/// Coastal elevation ceiling (meters) where the blue water/beach proximity mask begins fading.
pub const MASK_COAST_MAX_HEIGHT_M: f64 = 4.5;
/// Height threshold (meters) treated as shoreline/water proximity (`B = 255`).
pub const MASK_WATER_LEVEL_M: f64 = 0.5;

/// Terrain corridor carving parameters matching Sprint 3 US-M16.
#[derive(Debug, Clone, Copy)]
pub struct TerrainConfig {
    /// Horizontal buffer on either side of the road spline bounding box (meters).
    pub buffer_m: f64,
    /// Grid vertex spacing (meters).
    pub cell_size_m: f64,
    /// Half-width of the flattened roadbed (`6.5 m` fits `10.0 m` tarmac + shoulders + barriers).
    pub road_half_width_m: f64,
    /// Smoothstep shoulder blend zone width outside the carved bench edge (`5.0 m`).
    pub shoulder_blend_m: f64,
}

impl Default for TerrainConfig {
    fn default() -> Self {
        Self {
            buffer_m: 150.0,
            // 5.0 m resolves steep mountain switchbacks cleanly while staying Mobile-safe.
            cell_size_m: 5.0,
            road_half_width_m: 6.5,
            shoulder_blend_m: 5.0,
        }
    }
}

/// Diagnostic summary emitted during sector builds to catch water intersections & cliff jumps.
#[derive(Debug, Clone, PartialEq)]
pub struct TerrainDiagnostics {
    pub width: u32,
    pub height: u32,
    pub cell_size_m: f32,
    pub min_height_m: f32,
    pub max_height_m: f32,
    pub water_level_m: f32,
    /// Number of SRHT vertices inside the inland corridor (<= 0 m side or roadbed) with `y <= water_level_m`.
    pub inland_water_intersections: usize,
    /// Number of grid edges exceeding `EXTREME_SLOPE_DYDX` (`|dY/dX|` or `|dY/dZ|`).
    pub steep_step_count: usize,
    /// Maximum observed adjacent-cell slope ratio (`max(|dY/dX|, |dY/dZ|)`).
    pub max_dydx: f32,
    /// Average terrain-minus-road height delta at -12 m (left/inland) across sampled spline stations.
    pub left_corridor_delta_m: f32,
    /// Average terrain-minus-road height delta at +12 m (right/coastal) across sampled spline stations.
    pub right_corridor_delta_m: f32,
}

impl TerrainDiagnostics {
    pub fn format_summary(&self) -> String {
        format!(
            "SRHT {}x{} (cell={:.1}m) y=[{:.2}, {:.2}]m inland_y<={:.2}m={} steep_steps(>1.0)={} max_dydx={:.2} left_d12={:+.2}m right_d12={:+.2}m",
            self.width,
            self.height,
            self.cell_size_m,
            self.min_height_m,
            self.max_height_m,
            self.water_level_m,
            self.inland_water_intersections,
            self.steep_step_count,
            self.max_dydx,
            self.left_corridor_delta_m,
            self.right_corridor_delta_m,
        )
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

/// Companion packed RGB8 biome mask matching `TerrainGrid` dimensions (`width * height * 3` bytes).
/// - `R`: normalized distance from road edge (`0` = shoulder gravel, `255` = outer grass/scrub)
/// - `G`: slope steepness from surface normal (`0` = flat grass, `255` = steep limestone cliff)
/// - `B`: coastal/water proximity mask (`255` where height <= `0.5m` or adjacent to coastline)
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerrainMask {
    pub width: u32,
    pub height: u32,
    pub rgb: Vec<u8>,
}

fn nearest_road_point_signed(px: f64, pz: f64, spline: &[SplineWaypoint]) -> (f64, f64, f64) {
    let mut best_dist_sq = f64::INFINITY;
    let mut best_y = spline[0].y;
    let mut best_signed_lat = 0.0;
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
        let ox = px - cx;
        let oz = pz - cz;
        let dist_sq = ox * ox + oz * oz;
        if dist_sq < best_dist_sq {
            best_dist_sq = dist_sq;
            best_y = a.y + (b.y - a.y) * t;
            if len_sq > 1e-9 {
                let inv_len = 1.0 / len_sq.sqrt();
                // Right vector matching Godot Y-up `fwd.cross(Vector3.UP)` = `(-fz, 0, fx)`.
                let rx = -dz * inv_len;
                let rz = dx * inv_len;
                best_signed_lat = ox * rx + oz * rz;
            } else {
                best_signed_lat = 0.0;
            }
        }
    }
    (best_dist_sq.sqrt(), best_y, best_signed_lat)
}

fn nearest_road_point(px: f64, pz: f64, spline: &[SplineWaypoint]) -> (f64, f64) {
    let (dist, y, _) = nearest_road_point_signed(px, pz, spline);
    (dist, y)
}

fn smoothstep(t: f64) -> f64 {
    let x = t.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

fn to_u8(val: f64) -> u8 {
    (val.clamp(0.0, 1.0) * 255.0).round() as u8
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
    // Widen uphill flat bench past half a grid cell so coarse SRHT triangle diagonals
    // on steep switchbacks blend naturally outside the roadbed.
    let uphill_bench_w = config.road_half_width_m + (config.cell_size_m * 0.65).max(2.0);
    let downhill_bench_w = config.road_half_width_m + 1.0;
    let uphill_outer = uphill_bench_w + config.shoulder_blend_m;
    let downhill_outer = downhill_bench_w + config.shoulder_blend_m;

    for row in 0..height {
        let gz = origin_z + row as f64 * config.cell_size_m;
        for col in 0..width {
            let gx = origin_x + col as f64 * config.cell_size_m;
            let (dist_to_road, road_y, signed_lat) = nearest_road_point_signed(gx, gz, spline);
            let geo = proj.unproject(Point2D { x: gx, z: gz });
            let raw_y = dem
                .sample_bilinear(geo.lat, geo.lon)
                .map(|v| v as f64)
                .unwrap_or(road_y);

            let carved_target = road_y - ROAD_RECESS_M;
            let (bench_w, outer_edge) = if raw_y > carved_target {
                (uphill_bench_w, uphill_outer)
            } else {
                (downhill_bench_w, downhill_outer)
            };
            let mut final_y = if dist_to_road <= bench_w {
                carved_target
            } else if dist_to_road <= outer_edge {
                let blend = smoothstep((dist_to_road - bench_w) / config.shoulder_blend_m.max(0.1));
                carved_target + (raw_y - carved_target) * blend
            } else {
                raw_y
            };
            // Keep inland roadbed & shoulder corridor strictly above water datum so ocean planes
            // never bleed through hillside depressions while leaving the coastal sea side untouched.
            if road_y >= 0.45
                && (dist_to_road <= config.road_half_width_m
                    || (signed_lat <= 0.0 && dist_to_road <= uphill_outer + config.cell_size_m))
            {
                let floor_y = INLAND_MIN_CLEARANCE_M.min(carved_target);
                final_y = final_y.max(floor_y);
            }
            heights.push(final_y as f32);
        }
    }

    // Exact cell-corner clearance pass: guarantee all 4 vertices of every SRHT cell touching
    // [-road_half_width_m .. +road_half_width_m] stay <= road_y - ROAD_RECESS_M so bilinear
    // terrain triangles can never poke through either lane even on 70-degree cliffs.
    let cell = config.cell_size_m.max(1e-4);
    let hw = config.road_half_width_m;
    let lat_samples = [-hw, -hw * 0.5, 0.0, hw * 0.5, hw];
    for pair in spline.windows(2) {
        let a = pair[0];
        let b = pair[1];
        let dx = b.x - a.x;
        let dz = b.z - a.z;
        let seg_len = (dx * dx + dz * dz).sqrt();
        if seg_len < 1e-6 {
            continue;
        }
        let rx = -dz / seg_len;
        let rz = dx / seg_len;
        let steps = ((seg_len / (cell * 0.25)).ceil() as usize).max(2);
        for si in 0..=steps {
            let t = si as f64 / steps as f64;
            let cx = a.x + dx * t;
            let cy = a.y + (b.y - a.y) * t;
            let cz = a.z + dz * t;
            let target_ceil = (cy - ROAD_RECESS_M) as f32;
            for &lat in &lat_samples {
                let sx = cx + rx * lat;
                let sz = cz + rz * lat;
                let fx = (sx - origin_x) / cell;
                let fz = (sz - origin_z) / cell;
                if fx < 0.0 || fz < 0.0 || fx > (width - 1) as f64 || fz > (height - 1) as f64 {
                    continue;
                }
                let c0 = (fx.floor() as usize).min(width - 2);
                let r0 = (fz.floor() as usize).min(height - 2);
                for rr in r0..=r0 + 1 {
                    let row_off = rr * width;
                    for cc in c0..=c0 + 1 {
                        let idx = row_off + cc;
                        if heights[idx] > target_ceil {
                            heights[idx] = target_ceil;
                        }
                    }
                }
            }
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

fn sample_grid_bilinear(grid: &TerrainGrid, wx: f64, wz: f64) -> Option<f64> {
    let w = grid.width as usize;
    let h = grid.height as usize;
    if w < 2 || h < 2 {
        return None;
    }
    let cell = (grid.cell_size_m as f64).max(1e-4);
    let fx = (wx - grid.origin_x as f64) / cell;
    let fz = (wz - grid.origin_z as f64) / cell;
    if fx < 0.0 || fz < 0.0 || fx > (w - 1) as f64 || fz > (h - 1) as f64 {
        return None;
    }
    let c0 = (fx.floor() as usize).min(w - 2);
    let r0 = (fz.floor() as usize).min(h - 2);
    let tx = fx - c0 as f64;
    let tz = fz - r0 as f64;
    let h00 = grid.heights[r0 * w + c0] as f64;
    let h10 = grid.heights[r0 * w + c0 + 1] as f64;
    let h01 = grid.heights[(r0 + 1) * w + c0] as f64;
    let h11 = grid.heights[(r0 + 1) * w + c0 + 1] as f64;
    let top = h00 + (h10 - h00) * tx;
    let bot = h01 + (h11 - h01) * tx;
    Some(top + (bot - top) * tz)
}

/// Audits an `SRHT` grid for inland water-plane intersections, extreme `dY/dX` steps, and corridor deltas.
pub fn diagnose_terrain(
    grid: &TerrainGrid,
    spline: &[SplineWaypoint],
    config: &TerrainConfig,
    water_level_m: f64,
) -> TerrainDiagnostics {
    let w = grid.width as usize;
    let h = grid.height as usize;
    let cell = (grid.cell_size_m as f64).max(1e-4);
    let outer_corridor = config.road_half_width_m + config.shoulder_blend_m + cell;

    let mut min_h = f64::INFINITY;
    let mut max_h = f64::NEG_INFINITY;
    let mut inland_water_intersections = 0usize;
    let mut steep_step_count = 0usize;
    let mut max_dydx = 0.0f64;

    for row in 0..h {
        let gz = grid.origin_z as f64 + row as f64 * cell;
        for col in 0..w {
            let idx = row * w + col;
            let y = grid.heights[idx] as f64;
            min_h = min_h.min(y);
            max_h = max_h.max(y);

            if spline.len() >= 2 && y <= water_level_m {
                let gx = grid.origin_x as f64 + col as f64 * cell;
                let (dist, _, signed_lat) = nearest_road_point_signed(gx, gz, spline);
                if dist <= outer_corridor && (dist <= config.road_half_width_m || signed_lat <= 0.0)
                {
                    inland_water_intersections += 1;
                }
            }

            if col + 1 < w {
                let dx_slope = ((grid.heights[idx + 1] as f64) - y).abs() / cell;
                if dx_slope > max_dydx {
                    max_dydx = dx_slope;
                }
                if dx_slope > EXTREME_SLOPE_DYDX {
                    steep_step_count += 1;
                }
            }
            if row + 1 < h {
                let dz_slope = ((grid.heights[(row + 1) * w + col] as f64) - y).abs() / cell;
                if dz_slope > max_dydx {
                    max_dydx = dz_slope;
                }
                if dz_slope > EXTREME_SLOPE_DYDX {
                    steep_step_count += 1;
                }
            }
        }
    }

    let mut left_sum = 0.0f64;
    let mut left_n = 0usize;
    let mut right_sum = 0.0f64;
    let mut right_n = 0usize;
    if spline.len() >= 2 {
        let step = (spline.len() / 16).max(1);
        for i in (0..(spline.len() - 1)).step_by(step) {
            let a = spline[i];
            let b = spline[i + 1];
            let dx = b.x - a.x;
            let dz = b.z - a.z;
            let len = (dx * dx + dz * dz).sqrt();
            if len < 1e-6 {
                continue;
            }
            let rx = -dz / len;
            let rz = dx / len;
            if let Some(lh) = sample_grid_bilinear(grid, a.x - rx * 12.0, a.z - rz * 12.0) {
                left_sum += lh - a.y;
                left_n += 1;
            }
            if let Some(rh) = sample_grid_bilinear(grid, a.x + rx * 12.0, a.z + rz * 12.0) {
                right_sum += rh - a.y;
                right_n += 1;
            }
        }
    }

    TerrainDiagnostics {
        width: grid.width,
        height: grid.height,
        cell_size_m: grid.cell_size_m,
        min_height_m: if min_h.is_finite() { min_h as f32 } else { 0.0 },
        max_height_m: if max_h.is_finite() { max_h as f32 } else { 0.0 },
        water_level_m: water_level_m as f32,
        inland_water_intersections,
        steep_step_count,
        max_dydx: max_dydx as f32,
        left_corridor_delta_m: if left_n > 0 {
            (left_sum / left_n as f64) as f32
        } else {
            0.0
        },
        right_corridor_delta_m: if right_n > 0 {
            (right_sum / right_n as f64) as f32
        } else {
            0.0
        },
    }
}

/// Computes the deterministic per-vertex RGB biome mask matching `grid` (`terrain_mask.png`).
pub fn build_terrain_mask(
    grid: &TerrainGrid,
    spline: &[SplineWaypoint],
    config: &TerrainConfig,
) -> Result<TerrainMask, String> {
    if spline.len() < 2 {
        return Err("Spline must contain at least 2 waypoints to build terrain mask".to_string());
    }
    let w = grid.width as usize;
    let h = grid.height as usize;
    if w < 2 || h < 2 || grid.heights.len() != w * h {
        return Err("TerrainGrid dimensions do not match height buffer".to_string());
    }

    let cell = (grid.cell_size_m as f64).max(1e-4);
    let mut rgb = Vec::with_capacity(w * h * 3);

    for row in 0..h {
        let r_up = row.saturating_sub(1);
        let r_dn = (row + 1).min(h - 1);
        let dz_span = ((r_dn - r_up).max(1)) as f64 * cell;
        let gz = grid.origin_z as f64 + row as f64 * cell;

        for col in 0..w {
            let c_l = col.saturating_sub(1);
            let c_r = (col + 1).min(w - 1);
            let dx_span = ((c_r - c_l).max(1)) as f64 * cell;
            let gx = grid.origin_x as f64 + col as f64 * cell;

            let (dist_to_road, _) = nearest_road_point(gx, gz, spline);
            let road_dist_norm =
                smoothstep((dist_to_road - config.road_half_width_m) / MASK_ROAD_OUTER_M);

            let h_l = grid.heights[row * w + c_l] as f64;
            let h_r = grid.heights[row * w + c_r] as f64;
            let h_u = grid.heights[r_up * w + col] as f64;
            let h_d = grid.heights[r_dn * w + col] as f64;
            let nx = -(h_r - h_l) / dx_span;
            let nz = -(h_d - h_u) / dz_span;
            let ny = 1.0_f64;
            let inv_len = 1.0 / (nx * nx + ny * ny + nz * nz).sqrt();
            let slope = 1.0 - (ny * inv_len).clamp(0.0, 1.0);
            let slope_norm = smoothstep(slope / MASK_SLOPE_CLIFF);

            let elev = grid.heights[row * w + col] as f64;
            let mut near_water = elev <= MASK_WATER_LEVEL_M;
            if !near_water {
                let n_r0 = row.saturating_sub(2);
                let n_r1 = (row + 2).min(h - 1);
                let n_c0 = col.saturating_sub(2);
                let n_c1 = (col + 2).min(w - 1);
                'coast: for nr in n_r0..=n_r1 {
                    for nc in n_c0..=n_c1 {
                        if (grid.heights[nr * w + nc] as f64) <= MASK_WATER_LEVEL_M {
                            near_water = true;
                            break 'coast;
                        }
                    }
                }
            }
            let coast_norm = if elev <= MASK_WATER_LEVEL_M {
                1.0
            } else if near_water {
                let height_fade = 1.0
                    - smoothstep(
                        (elev - MASK_WATER_LEVEL_M)
                            / (MASK_COAST_MAX_HEIGHT_M - MASK_WATER_LEVEL_M),
                    );
                height_fade.max(0.55)
            } else if elev < MASK_COAST_MAX_HEIGHT_M {
                1.0 - smoothstep(
                    (elev - MASK_WATER_LEVEL_M) / (MASK_COAST_MAX_HEIGHT_M - MASK_WATER_LEVEL_M),
                )
            } else {
                0.0
            };

            rgb.push(to_u8(road_dist_norm));
            rgb.push(to_u8(slope_norm));
            rgb.push(to_u8(coast_norm));
        }
    }

    Ok(TerrainMask {
        width: grid.width,
        height: grid.height,
        rgb,
    })
}

fn crc32(bytes: &[u8]) -> u32 {
    let mut crc = 0xffff_ffff_u32;
    for &byte in bytes {
        crc ^= byte as u32;
        for _ in 0..8 {
            let mask = (crc & 1).wrapping_neg() & 0xedb8_8320;
            crc = (crc >> 1) ^ mask;
        }
    }
    !crc
}

fn write_png_chunk(out: &mut Vec<u8>, chunk_type: &[u8; 4], data: &[u8]) {
    out.extend_from_slice(&(data.len() as u32).to_be_bytes());
    let crc_start = out.len();
    out.extend_from_slice(chunk_type);
    out.extend_from_slice(data);
    let checksum = crc32(&out[crc_start..]);
    out.extend_from_slice(&checksum.to_be_bytes());
}

impl TerrainMask {
    /// Encodes the RGB8 biome mask as a deterministic standard PNG using `flate2` zlib compression.
    pub fn to_png_bytes(&self) -> Result<Vec<u8>, String> {
        let w = self.width as usize;
        let h = self.height as usize;
        if self.rgb.len() != w * h * 3 {
            return Err("TerrainMask RGB buffer size does not match dimensions".to_string());
        }

        let row_bytes = w * 3;
        let mut raw_scanlines = Vec::with_capacity((row_bytes + 1) * h);
        for row in 0..h {
            raw_scanlines.push(0u8); // Filter type 0 (None)
            let start = row * row_bytes;
            raw_scanlines.extend_from_slice(&self.rgb[start..start + row_bytes]);
        }

        let mut encoder = ZlibEncoder::new(Vec::new(), Compression::default());
        encoder
            .write_all(&raw_scanlines)
            .map_err(|e| format!("PNG zlib encode failed: {e}"))?;
        let idat = encoder
            .finish()
            .map_err(|e| format!("PNG zlib finish failed: {e}"))?;

        let mut ihdr = Vec::with_capacity(13);
        ihdr.extend_from_slice(&self.width.to_be_bytes());
        ihdr.extend_from_slice(&self.height.to_be_bytes());
        ihdr.push(8); // bit depth
        ihdr.push(2); // color type: RGB
        ihdr.push(0); // compression
        ihdr.push(0); // filter
        ihdr.push(0); // interlace

        let mut png = Vec::with_capacity(8 + 25 + idat.len() + 24);
        png.extend_from_slice(&[0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a]);
        write_png_chunk(&mut png, b"IHDR", &ihdr);
        write_png_chunk(&mut png, b"IDAT", &idat);
        write_png_chunk(&mut png, b"IEND", &[]);
        Ok(png)
    }
}

impl TerrainGrid {
    /// Encodes the grid into the compact `SRHT` v1 little-endian binary format.
    pub fn to_bytes(&self) -> Vec<u8> {
        let mut out = Vec::with_capacity(28 + self.heights.len() * 4);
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
            road_half_width_m: 6.5,
            shoulder_blend_m: 5.0,
        };
        let grid = build_carved_terrain(&spline, &proj, &dem, &cfg).expect("terrain built");
        assert!(grid.width >= 10 && grid.height >= 8);

        // Vertex on the road centerline (x=0, z=0 -> col=4, row=4) must be carved to 12.0 - 0.35.
        let center_h = grid.heights[4 * grid.width as usize + 4];
        assert!((center_h - (12.0 - ROAD_RECESS_M as f32)).abs() < 0.02);

        // Far corner (outside buffer) stays at DEM height (25.0 m).
        assert!((grid.heights[0] - 25.0).abs() < 0.02);

        let bytes = grid.to_bytes();
        let decoded = TerrainGrid::from_bytes(&bytes).expect("round-trip decode");
        assert_eq!(decoded, grid);
        assert!(TerrainGrid::from_bytes(b"BAD").is_err());
    }

    #[test]
    fn computes_deterministic_biome_mask_and_valid_png() {
        let cfg = TerrainConfig {
            buffer_m: 20.0,
            cell_size_m: 10.0,
            road_half_width_m: 5.0,
            shoulder_blend_m: 5.0,
        };
        // 5x5 grid: row 0 = sea level (0m), row 2 = road flat (10m), row 4 = steep cliff (35m).
        let mut heights = Vec::with_capacity(25);
        for row in 0..5 {
            let y = match row {
                0 => 0.0_f32,
                1 => 2.5,
                2 => 10.0,
                3 => 20.0,
                _ => 35.0,
            };
            for _col in 0..5 {
                heights.push(y);
            }
        }
        let grid = TerrainGrid {
            width: 5,
            height: 5,
            cell_size_m: 10.0,
            origin_x: -20.0,
            origin_z: -20.0,
            heights,
        };
        let spline = vec![
            SplineWaypoint {
                index: 0,
                distance_m: 0.0,
                x: -10.0,
                y: 10.0,
                z: 0.0,
                grade_pct: 0.0,
            },
            SplineWaypoint {
                index: 1,
                distance_m: 20.0,
                x: 10.0,
                y: 10.0,
                z: 0.0,
                grade_pct: 0.0,
            },
        ];

        let mask_a = build_terrain_mask(&grid, &spline, &cfg).expect("mask A");
        let mask_b = build_terrain_mask(&grid, &spline, &cfg).expect("mask B");
        assert_eq!(mask_a, mask_b);

        // Road center (col=2, row=2) -> R must be 0.
        let road_idx = (2 * 5 + 2) * 3;
        assert_eq!(mask_a.rgb[road_idx], 0);
        // Far inland cliff vertex (col=2, row=4) -> R high, G high (steep slope), B = 0.
        let cliff_idx = (4 * 5 + 2) * 3;
        assert!(mask_a.rgb[cliff_idx] > 220);
        assert!(mask_a.rgb[cliff_idx + 1] > 180);
        assert_eq!(mask_a.rgb[cliff_idx + 2], 0);
        // Sea-level coastal vertex (col=2, row=0) -> B must be 255.
        let sea_idx = 2 * 3;
        assert_eq!(mask_a.rgb[sea_idx + 2], 255);

        // Validate deterministic PNG encoding and CRC32 chunk integrity.
        let png_a = mask_a.to_png_bytes().expect("png A");
        let png_b = mask_b.to_png_bytes().expect("png B");
        assert_eq!(png_a, png_b);
        assert_eq!(
            &png_a[0..8],
            &[0x89, b'P', b'N', b'G', 0x0d, 0x0a, 0x1a, 0x0a]
        );
        assert_eq!(&png_a[12..16], b"IHDR");
        let w = u32::from_be_bytes([png_a[16], png_a[17], png_a[18], png_a[19]]);
        let h = u32::from_be_bytes([png_a[20], png_a[21], png_a[22], png_a[23]]);
        assert_eq!((w, h), (5, 5));
        assert!(png_a.windows(4).any(|w4| w4 == b"IDAT"));
        assert_eq!(&png_a[png_a.len() - 8..png_a.len() - 4], b"IEND");
        let ihdr_crc = crc32(&png_a[12..29]);
        let stored_crc = u32::from_be_bytes([png_a[29], png_a[30], png_a[31], png_a[32]]);
        assert_eq!(ihdr_crc, stored_crc);
    }

    #[test]
    fn diagnoses_inland_water_intersection_and_steep_steps() {
        let cfg = TerrainConfig {
            buffer_m: 20.0,
            cell_size_m: 10.0,
            road_half_width_m: 6.5,
            shoulder_blend_m: 5.0,
        };
        // Spline runs north along -Z so -X is inland (left) and +X is coastal (right).
        let spline = vec![
            SplineWaypoint {
                index: 0,
                distance_m: 0.0,
                x: 0.0,
                y: 8.0,
                z: 0.0,
                grade_pct: 0.0,
            },
            SplineWaypoint {
                index: 1,
                distance_m: 20.0,
                x: 0.0,
                y: 8.0,
                z: -20.0,
                grade_pct: 0.0,
            },
        ];
        // 5x3 grid: x = -20, -10, 0, +10, +20; z = -20, -10, 0.
        // Put a steep cliff jump (+25m across 10m -> dY/dX=2.5) and one inland depression (y=-0.5).
        let mut heights = Vec::with_capacity(15);
        for _row in 0..3 {
            heights.push(30.0); // x=-20
            heights.push(5.0); // x=-10
            heights.push(7.84); // x=0
            heights.push(2.0); // x=+10
            heights.push(0.0); // x=+20 (coastal sea side, outside inland corridor)
        }
        heights[6] = -0.5; // row=1, col=1: inland hollow inside corridor
        let grid = TerrainGrid {
            width: 5,
            height: 3,
            cell_size_m: 10.0,
            origin_x: -20.0,
            origin_z: -20.0,
            heights,
        };
        let diag = diagnose_terrain(&grid, &spline, &cfg, WATER_PLANE_Y_M);
        assert_eq!(diag.inland_water_intersections, 1);
        assert!(diag.steep_step_count > 0);
        assert!(diag.max_dydx >= 2.5);
        assert!(diag.format_summary().contains("inland_y<=0.00m=1"));
        assert!(diag.right_corridor_delta_m < 0.0);
    }

    #[test]
    fn steep_sidehill_switchback_never_protrudes_above_road_corridor() {
        let proj = LocalProjection::from_origin(GeoPoint {
            lat: 39.749,
            lon: 2.688,
        });
        // Steep ~45-deg cross-slope DEM rising left-to-right across the switchback.
        let dem = DemGrid {
            width: 2,
            height: 2,
            lon_min: 2.680,
            lat_max: 39.760,
            scale_lon: 0.020,
            scale_lat: 0.020,
            nodata: None,
            elevations: vec![100.0, 900.0, 100.0, 900.0],
        };
        let spline: Vec<SplineWaypoint> = (0..=16)
            .map(|i| {
                let t = i as f64 / 16.0;
                let angle = t * std::f64::consts::PI;
                let x = angle.sin() * 28.0;
                let z = -t * 90.0;
                let y = 480.0 + t * 14.0;
                SplineWaypoint {
                    index: i,
                    distance_m: t * 110.0,
                    x,
                    y,
                    z,
                    grade_pct: 12.0,
                }
            })
            .collect();
        let cfg = TerrainConfig {
            buffer_m: 40.0,
            cell_size_m: 5.0,
            road_half_width_m: 6.5,
            shoulder_blend_m: 5.0,
        };
        let grid = build_carved_terrain(&spline, &proj, &dem, &cfg).expect("switchback grid");
        let w = grid.width as usize;
        let h = grid.height as usize;
        let cell = grid.cell_size_m as f64;
        // Every SRHT vertex inside road_half_width_m must stay strictly below road_y.
        for row in 0..h {
            let gz = grid.origin_z as f64 + row as f64 * cell;
            for col in 0..w {
                let gx = grid.origin_x as f64 + col as f64 * cell;
                let (dist, road_y) = nearest_road_point(gx, gz, &spline);
                if dist <= cfg.road_half_width_m {
                    let vy = grid.heights[row * w + col] as f64;
                    assert!(
                        vy <= road_y - ROAD_RECESS_M + 0.01,
                        "vertex ({gx:.1},{gz:.1}) y={vy:.2} protrudes above road_y={road_y:.2}"
                    );
                }
            }
        }
        // Bilinearly sampled terrain across every lane + shoulder offset [-6.5m .. +6.5m].
        for pair in spline.windows(2) {
            let a = pair[0];
            let b = pair[1];
            let dx = b.x - a.x;
            let dz = b.z - a.z;
            let len = (dx * dx + dz * dz).sqrt().max(1e-6);
            let rx = -dz / len;
            let rz = dx / len;
            for frac in [0.0, 0.5, 1.0] {
                let cx = a.x + dx * frac;
                let cy = a.y + (b.y - a.y) * frac;
                let cz = a.z + dz * frac;
                for lat in [-6.5, -3.25, 0.0, 3.25, 6.5] {
                    let sx = cx + rx * lat;
                    let sz = cz + rz * lat;
                    if let Some(ty) = sample_grid_bilinear(&grid, sx, sz) {
                        assert!(
                            ty <= cy - 0.05,
                            "sampled terrain y={ty:.2} clips road lane at lat={lat} road_y={cy:.2}"
                        );
                    }
                }
            }
        }
    }
}
