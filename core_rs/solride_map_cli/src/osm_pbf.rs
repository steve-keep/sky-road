//! Minimal pure-Rust OSM PBF reader extracting cyclable `highway` centerlines and semantic
//! sector world features (`buildings`, `landmarks`, `zones`, `barriers`) inside a bounding box.

use crate::dem::DemGrid;
use crate::projection::{stitch_way_segments, BBox, GeoPoint, LocalProjection, Point2D};
use crate::smoothing::SplineWaypoint;
use flate2::read::ZlibDecoder;
use std::collections::{HashMap, HashSet};
use std::fmt::Write as _;
use std::io::Read;

const CYCLABLE_HIGHWAYS: &[&str] = &[
    "cycleway",
    "path",
    "track",
    "residential",
    "unclassified",
    "tertiary",
    "secondary",
    "primary",
    "service",
    "living_street",
    "trunk",
    "tertiary_link",
    "secondary_link",
    "primary_link",
];

const BARRIER_CORRIDOR_MAX_M: f64 = 60.0;
const BBOX_PAD_DEG: f64 = 0.005;

fn is_cyclable_highway(value: &str) -> bool {
    CYCLABLE_HIGHWAYS.contains(&value)
}

fn is_supported_natural_zone(value: &str) -> bool {
    matches!(value, "scrub" | "wood" | "cliff" | "beach")
}

fn is_supported_landuse_zone(value: &str) -> bool {
    matches!(value, "farmland" | "residential" | "vineyard")
}

fn is_supported_barrier(value: &str) -> bool {
    matches!(value, "retaining_wall" | "wall")
}

fn is_tunnel_value(value: &str) -> bool {
    matches!(
        value,
        "yes" | "culvert" | "avalanche_protector" | "building_passage"
    )
}

fn edge_key(a: u64, b: u64) -> (u64, u64) {
    if a <= b {
        (a, b)
    } else {
        (b, a)
    }
}

/// Projected `building=*` footprint extruded in `godot_app`.
#[derive(Debug, Clone, PartialEq)]
pub struct WorldBuilding {
    pub polygon: Vec<Point2D>,
    pub height_m: f64,
}

/// Projected point landmark (`man_made=windmill|tower`, `historic=tower`) with DEM height.
#[derive(Debug, Clone, PartialEq)]
pub struct WorldLandmark {
    pub kind: String,
    pub x: f64,
    pub y: f64,
    pub z: f64,
}

/// Projected landcover or landuse zone polygon for deterministic scatter and ground typing.
#[derive(Debug, Clone, PartialEq)]
pub struct WorldZone {
    pub kind: String,
    pub polygon: Vec<Point2D>,
}

/// Projected retaining wall or dry-stone wall segment near the road corridor.
#[derive(Debug, Clone, PartialEq)]
pub struct WorldBarrier {
    pub kind: String,
    pub points: Vec<Point2D>,
}

/// Spline arc-length interval (`start_m..end_m`) marking an OSM `tunnel=*` section.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct WorldTunnel {
    pub start_m: f64,
    pub end_m: f64,
}

/// Complete deterministic semantic feature bundle emitted as `sector_world.json`.
#[derive(Debug, Clone, PartialEq)]
pub struct SectorWorld {
    pub sector_id: String,
    pub buildings: Vec<WorldBuilding>,
    pub landmarks: Vec<WorldLandmark>,
    pub zones: Vec<WorldZone>,
    pub barriers: Vec<WorldBarrier>,
    pub tunnels: Vec<WorldTunnel>,
}

struct ProtoReader<'a> {
    data: &'a [u8],
    pos: usize,
}

impl<'a> ProtoReader<'a> {
    fn new(data: &'a [u8]) -> Self {
        Self { data, pos: 0 }
    }

    fn is_eof(&self) -> bool {
        self.pos >= self.data.len()
    }

    fn read_varint(&mut self) -> Result<u64, String> {
        let mut result = 0u64;
        let mut shift = 0u32;
        loop {
            let byte = *self
                .data
                .get(self.pos)
                .ok_or_else(|| "Truncated protobuf varint".to_string())?;
            self.pos += 1;
            result |= ((byte & 0x7f) as u64) << shift;
            if byte & 0x80 == 0 {
                return Ok(result);
            }
            shift += 7;
            if shift >= 64 {
                return Err("Protobuf varint overflow".to_string());
            }
        }
    }

    fn read_sint64(&mut self) -> Result<i64, String> {
        let v = self.read_varint()?;
        Ok(((v >> 1) as i64) ^ -((v & 1) as i64))
    }

    fn read_tag(&mut self) -> Result<(u32, u8), String> {
        let key = self.read_varint()?;
        Ok(((key >> 3) as u32, (key & 0x07) as u8))
    }

    fn read_bytes(&mut self) -> Result<&'a [u8], String> {
        let len = self.read_varint()? as usize;
        let end = self
            .pos
            .checked_add(len)
            .ok_or_else(|| "Protobuf length overflow".to_string())?;
        let slice = self
            .data
            .get(self.pos..end)
            .ok_or_else(|| "Truncated protobuf bytes".to_string())?;
        self.pos = end;
        Ok(slice)
    }

    fn skip_field(&mut self, wire_type: u8) -> Result<(), String> {
        match wire_type {
            0 => {
                self.read_varint()?;
                Ok(())
            }
            1 => {
                self.pos = self
                    .pos
                    .checked_add(8)
                    .filter(|p| *p <= self.data.len())
                    .ok_or_else(|| "Truncated 64-bit protobuf field".to_string())?;
                Ok(())
            }
            2 => {
                self.read_bytes()?;
                Ok(())
            }
            5 => {
                self.pos = self
                    .pos
                    .checked_add(4)
                    .filter(|p| *p <= self.data.len())
                    .ok_or_else(|| "Truncated 32-bit protobuf field".to_string())?;
                Ok(())
            }
            other => Err(format!("Unsupported protobuf wire type {other}")),
        }
    }
}

fn decode_blob_header(data: &[u8]) -> Result<(String, usize), String> {
    let mut reader = ProtoReader::new(data);
    let mut blob_type = String::new();
    let mut datasize = 0usize;
    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 2) => blob_type = String::from_utf8_lossy(reader.read_bytes()?).to_string(),
            (3, 0) => datasize = reader.read_varint()? as usize,
            _ => reader.skip_field(wire)?,
        }
    }
    Ok((blob_type, datasize))
}

fn decode_blob_payload(data: &[u8]) -> Result<Vec<u8>, String> {
    let mut reader = ProtoReader::new(data);
    let mut raw: Option<Vec<u8>> = None;
    let mut zlib: Option<&[u8]> = None;
    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 2) => raw = Some(reader.read_bytes()?.to_vec()),
            (3, 2) => zlib = Some(reader.read_bytes()?),
            _ => reader.skip_field(wire)?,
        }
    }
    if let Some(bytes) = raw {
        return Ok(bytes);
    }
    if let Some(compressed) = zlib {
        let mut decoder = ZlibDecoder::new(compressed);
        let mut out = Vec::new();
        decoder
            .read_to_end(&mut out)
            .map_err(|e| format!("OSM PBF zlib error: {e}"))?;
        return Ok(out);
    }
    Err("OSM PBF blob contained neither raw nor zlib_data".to_string())
}

fn decode_string_table(data: &[u8]) -> Result<Vec<String>, String> {
    let mut reader = ProtoReader::new(data);
    let mut strings = Vec::new();
    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        if field == 1 && wire == 2 {
            strings.push(String::from_utf8_lossy(reader.read_bytes()?).to_string());
        } else {
            reader.skip_field(wire)?;
        }
    }
    Ok(strings)
}

fn decode_packed_sint64(data: &[u8]) -> Result<Vec<i64>, String> {
    let mut reader = ProtoReader::new(data);
    let mut out = Vec::new();
    while !reader.is_eof() {
        out.push(reader.read_sint64()?);
    }
    Ok(out)
}

fn decode_packed_u32(data: &[u8]) -> Result<Vec<u32>, String> {
    let mut reader = ProtoReader::new(data);
    let mut out = Vec::new();
    while !reader.is_eof() {
        out.push(reader.read_varint()? as u32);
    }
    Ok(out)
}

struct BlockCoords {
    granularity: i64,
    lat_offset: i64,
    lon_offset: i64,
}

impl BlockCoords {
    fn to_geo(&self, raw_lat: i64, raw_lon: i64) -> GeoPoint {
        let lat = (self.lat_offset + self.granularity * raw_lat) as f64 * 1e-9;
        let lon = (self.lon_offset + self.granularity * raw_lon) as f64 * 1e-9;
        GeoPoint { lat, lon }
    }
}

fn padded_bbox(bbox: BBox) -> BBox {
    BBox {
        min_lat: bbox.min_lat - BBOX_PAD_DEG,
        max_lat: bbox.max_lat + BBOX_PAD_DEG,
        min_lon: bbox.min_lon - BBOX_PAD_DEG,
        max_lon: bbox.max_lon + BBOX_PAD_DEG,
    }
}

fn landmark_kind_from_tags(tags: &[(String, String)]) -> Option<&'static str> {
    for (k, v) in tags {
        if k == "man_made" && v == "windmill" {
            return Some("windmill");
        }
        if k == "man_made" && v == "tower" {
            return Some("tower");
        }
        if k == "historic" && v == "tower" {
            return Some("tower");
        }
    }
    None
}

/// Parses a Mediterranean building height from OSM `height` or `building:levels` tags.
pub fn parse_building_height_m(tags: &[(String, String)]) -> f64 {
    let mut building_kind = "yes";
    let mut levels: Option<f64> = None;
    for (k, v) in tags {
        if k == "building" {
            building_kind = v.as_str();
        } else if k == "height" {
            let cleaned = v
                .trim()
                .trim_end_matches("meters")
                .trim_end_matches("m")
                .trim()
                .replace(',', ".");
            if let Ok(parsed) = cleaned.parse::<f64>() {
                if parsed.is_finite() && parsed > 0.0 {
                    return parsed.clamp(3.0, 40.0);
                }
            }
        } else if k == "building:levels" {
            if let Ok(parsed) = v.trim().parse::<f64>() {
                if parsed.is_finite() && parsed > 0.0 {
                    levels = Some((parsed * 3.2).clamp(3.5, 36.0));
                }
            }
        }
    }
    if let Some(h) = levels {
        return h;
    }
    match building_kind {
        "church" | "chapel" | "apartments" | "hotel" => 9.0,
        "shed" | "garage" | "garages" | "farm_auxiliary" | "hut" => 6.0,
        _ => 7.5,
    }
}

struct RawNodeLandmark {
    id: u64,
    kind: String,
    geo: GeoPoint,
}

enum RawWayFeature {
    Building {
        id: u64,
        refs: Vec<u64>,
        height_m: f64,
    },
    Landmark {
        id: u64,
        kind: String,
        refs: Vec<u64>,
    },
    Zone {
        id: u64,
        kind: String,
        refs: Vec<u64>,
    },
    Barrier {
        id: u64,
        kind: String,
        refs: Vec<u64>,
    },
}

struct ParsedPbf {
    nodes: HashMap<u64, GeoPoint>,
    highway_ways: Vec<Vec<u64>>,
    tunnel_edges: HashSet<(u64, u64)>,
    node_landmarks: Vec<RawNodeLandmark>,
    way_features: Vec<RawWayFeature>,
}

fn decode_dense_nodes(
    data: &[u8],
    coords: &BlockCoords,
    strings: &[String],
    bbox: BBox,
    nodes_out: &mut HashMap<u64, GeoPoint>,
    node_landmarks_out: &mut Vec<RawNodeLandmark>,
) -> Result<(), String> {
    let mut reader = ProtoReader::new(data);
    let mut ids: Vec<i64> = Vec::new();
    let mut lats: Vec<i64> = Vec::new();
    let mut lons: Vec<i64> = Vec::new();
    let mut keys_vals: Vec<u32> = Vec::new();

    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 2) => ids = decode_packed_sint64(reader.read_bytes()?)?,
            (8, 2) => lats = decode_packed_sint64(reader.read_bytes()?)?,
            (9, 2) => lons = decode_packed_sint64(reader.read_bytes()?)?,
            (10, 2) => keys_vals = decode_packed_u32(reader.read_bytes()?)?,
            _ => reader.skip_field(wire)?,
        }
    }

    let padded = padded_bbox(bbox);
    let mut cur_id = 0i64;
    let mut cur_lat = 0i64;
    let mut cur_lon = 0i64;
    let mut kv_idx = 0usize;

    for ((di, dlat), dlon) in ids.into_iter().zip(lats).zip(lons) {
        cur_id += di;
        cur_lat += dlat;
        cur_lon += dlon;
        let geo = coords.to_geo(cur_lat, cur_lon);
        let in_pad = padded.contains(geo.lat, geo.lon);
        let in_bbox = bbox.contains(geo.lat, geo.lon);

        if in_pad && cur_id >= 0 {
            nodes_out.insert(cur_id as u64, geo);
        }

        if !keys_vals.is_empty() {
            let mut tags: Vec<(String, String)> = Vec::new();
            while kv_idx < keys_vals.len() {
                let k_i = keys_vals[kv_idx] as usize;
                kv_idx += 1;
                if k_i == 0 {
                    break;
                }
                if kv_idx >= keys_vals.len() {
                    break;
                }
                let v_i = keys_vals[kv_idx] as usize;
                kv_idx += 1;
                if in_bbox {
                    if let (Some(k), Some(v)) = (strings.get(k_i), strings.get(v_i)) {
                        if k == "man_made" || k == "historic" {
                            tags.push((k.clone(), v.clone()));
                        }
                    }
                }
            }
            if in_bbox && cur_id >= 0 {
                if let Some(kind) = landmark_kind_from_tags(&tags) {
                    node_landmarks_out.push(RawNodeLandmark {
                        id: cur_id as u64,
                        kind: kind.to_string(),
                        geo,
                    });
                }
            }
        }
    }
    Ok(())
}

fn decode_single_node(
    data: &[u8],
    coords: &BlockCoords,
    strings: &[String],
    bbox: BBox,
    nodes_out: &mut HashMap<u64, GeoPoint>,
    node_landmarks_out: &mut Vec<RawNodeLandmark>,
) -> Result<(), String> {
    let mut reader = ProtoReader::new(data);
    let mut id = 0i64;
    let mut raw_lat = 0i64;
    let mut raw_lon = 0i64;
    let mut keys: Vec<u32> = Vec::new();
    let mut vals: Vec<u32> = Vec::new();

    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 0) => id = reader.read_sint64()?,
            (2, 2) => keys = decode_packed_u32(reader.read_bytes()?)?,
            (3, 2) => vals = decode_packed_u32(reader.read_bytes()?)?,
            (8, 0) => raw_lat = reader.read_sint64()?,
            (9, 0) => raw_lon = reader.read_sint64()?,
            _ => reader.skip_field(wire)?,
        }
    }

    if id < 0 {
        return Ok(());
    }
    let geo = coords.to_geo(raw_lat, raw_lon);
    if padded_bbox(bbox).contains(geo.lat, geo.lon) {
        nodes_out.insert(id as u64, geo);
    }
    if bbox.contains(geo.lat, geo.lon) {
        let tags: Vec<(String, String)> = keys
            .into_iter()
            .zip(vals)
            .filter_map(|(ki, vi)| {
                let k = strings.get(ki as usize)?;
                let v = strings.get(vi as usize)?;
                Some((k.clone(), v.clone()))
            })
            .collect();
        if let Some(kind) = landmark_kind_from_tags(&tags) {
            node_landmarks_out.push(RawNodeLandmark {
                id: id as u64,
                kind: kind.to_string(),
                geo,
            });
        }
    }
    Ok(())
}

fn decode_way(
    data: &[u8],
    strings: &[String],
    fallback_id: u64,
    collect_world: bool,
    highway_out: &mut Vec<Vec<u64>>,
    tunnel_edges_out: &mut HashSet<(u64, u64)>,
    features_out: &mut Vec<RawWayFeature>,
) -> Result<(), String> {
    let mut reader = ProtoReader::new(data);
    let mut way_id = fallback_id;
    let mut keys = Vec::new();
    let mut vals = Vec::new();
    let mut refs_delta = Vec::new();

    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 0) => way_id = reader.read_varint()?,
            (2, 2) => keys = decode_packed_u32(reader.read_bytes()?)?,
            (3, 2) => vals = decode_packed_u32(reader.read_bytes()?)?,
            (8, 2) => refs_delta = decode_packed_sint64(reader.read_bytes()?)?,
            _ => reader.skip_field(wire)?,
        }
    }

    if refs_delta.len() < 2 {
        return Ok(());
    }

    let mut is_highway = false;
    let mut is_tunnel = false;
    let mut is_building = false;
    let mut zone_kind: Option<String> = None;
    let mut barrier_kind: Option<String> = None;
    let mut tags: Vec<(String, String)> = Vec::new();

    for (k_idx, v_idx) in keys.into_iter().zip(vals) {
        if let (Some(k), Some(v)) = (strings.get(k_idx as usize), strings.get(v_idx as usize)) {
            if k == "highway" && is_cyclable_highway(v) {
                is_highway = true;
            } else if k == "tunnel" && is_tunnel_value(v) {
                is_tunnel = true;
            }
            if collect_world {
                if k == "building" {
                    is_building = true;
                } else if (k == "natural" && is_supported_natural_zone(v))
                    || (k == "landuse" && is_supported_landuse_zone(v) && zone_kind.is_none())
                {
                    zone_kind = Some(v.clone());
                } else if k == "barrier" && is_supported_barrier(v) {
                    barrier_kind = Some(v.clone());
                }
                if matches!(
                    k.as_str(),
                    "building" | "height" | "building:levels" | "man_made" | "historic"
                ) {
                    tags.push((k.clone(), v.clone()));
                }
            }
        }
    }

    let landmark_kind = if collect_world {
        landmark_kind_from_tags(&tags)
    } else {
        None
    };

    if !is_highway
        && !is_building
        && zone_kind.is_none()
        && barrier_kind.is_none()
        && landmark_kind.is_none()
    {
        return Ok(());
    }

    let mut cur = 0i64;
    let mut refs = Vec::with_capacity(refs_delta.len());
    for d in refs_delta {
        cur += d;
        if cur >= 0 {
            refs.push(cur as u64);
        }
    }
    if refs.len() < 2 {
        return Ok(());
    }

    if is_highway {
        if is_tunnel {
            for pair in refs.windows(2) {
                tunnel_edges_out.insert(edge_key(pair[0], pair[1]));
            }
        }
        highway_out.push(refs.clone());
    }
    if collect_world {
        if is_building && refs.len() >= 3 {
            features_out.push(RawWayFeature::Building {
                id: way_id,
                refs: refs.clone(),
                height_m: parse_building_height_m(&tags),
            });
        }
        if let Some(kind) = landmark_kind {
            features_out.push(RawWayFeature::Landmark {
                id: way_id,
                kind: kind.to_string(),
                refs: refs.clone(),
            });
        }
        if let Some(kind) = zone_kind {
            if refs.len() >= 3 {
                features_out.push(RawWayFeature::Zone {
                    id: way_id,
                    kind,
                    refs: refs.clone(),
                });
            }
        }
        if let Some(kind) = barrier_kind {
            features_out.push(RawWayFeature::Barrier {
                id: way_id,
                kind,
                refs,
            });
        }
    }
    Ok(())
}

fn decode_primitive_block(
    data: &[u8],
    bbox: BBox,
    collect_world: bool,
    parsed: &mut ParsedPbf,
    way_seq: &mut u64,
) -> Result<(), String> {
    let mut reader = ProtoReader::new(data);
    let mut strings: Vec<String> = Vec::new();
    let mut groups: Vec<&[u8]> = Vec::new();
    let mut coords = BlockCoords {
        granularity: 100,
        lat_offset: 0,
        lon_offset: 0,
    };

    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 2) => strings = decode_string_table(reader.read_bytes()?)?,
            (2, 2) => groups.push(reader.read_bytes()?),
            (17, 0) => coords.granularity = reader.read_varint()? as i64,
            (19, 0) => coords.lat_offset = reader.read_varint()? as i64,
            (20, 0) => coords.lon_offset = reader.read_varint()? as i64,
            _ => reader.skip_field(wire)?,
        }
    }

    for group_bytes in groups {
        let mut gr = ProtoReader::new(group_bytes);
        while !gr.is_eof() {
            let (field, wire) = gr.read_tag()?;
            match (field, wire) {
                (1, 2) => decode_single_node(
                    gr.read_bytes()?,
                    &coords,
                    &strings,
                    bbox,
                    &mut parsed.nodes,
                    &mut parsed.node_landmarks,
                )?,
                (2, 2) => decode_dense_nodes(
                    gr.read_bytes()?,
                    &coords,
                    &strings,
                    bbox,
                    &mut parsed.nodes,
                    &mut parsed.node_landmarks,
                )?,
                (3, 2) => {
                    *way_seq += 1;
                    decode_way(
                        gr.read_bytes()?,
                        &strings,
                        *way_seq,
                        collect_world,
                        &mut parsed.highway_ways,
                        &mut parsed.tunnel_edges,
                        &mut parsed.way_features,
                    )?;
                }
                _ => gr.skip_field(wire)?,
            }
        }
    }
    Ok(())
}

fn parse_pbf(pbf_bytes: &[u8], bbox: BBox, collect_world: bool) -> Result<ParsedPbf, String> {
    let mut pos = 0usize;
    let mut way_seq = 0u64;
    let mut parsed = ParsedPbf {
        nodes: HashMap::new(),
        highway_ways: Vec::new(),
        tunnel_edges: HashSet::new(),
        node_landmarks: Vec::new(),
        way_features: Vec::new(),
    };

    while pos + 4 <= pbf_bytes.len() {
        let header_len = u32::from_be_bytes([
            pbf_bytes[pos],
            pbf_bytes[pos + 1],
            pbf_bytes[pos + 2],
            pbf_bytes[pos + 3],
        ]) as usize;
        pos += 4;
        let header_end = pos
            .checked_add(header_len)
            .ok_or_else(|| "OSM PBF header length overflow".to_string())?;
        let header_bytes = pbf_bytes
            .get(pos..header_end)
            .ok_or_else(|| "Truncated OSM PBF BlobHeader".to_string())?;
        pos = header_end;

        let (blob_type, datasize) = decode_blob_header(header_bytes)?;
        let blob_end = pos
            .checked_add(datasize)
            .ok_or_else(|| "OSM PBF blob length overflow".to_string())?;
        let blob_bytes = pbf_bytes
            .get(pos..blob_end)
            .ok_or_else(|| "Truncated OSM PBF Blob".to_string())?;
        pos = blob_end;

        if blob_type == "OSMData" {
            let payload = decode_blob_payload(blob_bytes)?;
            decode_primitive_block(&payload, bbox, collect_world, &mut parsed, &mut way_seq)?;
        }
    }

    Ok(parsed)
}

/// Diagnostics reported when stitching a sector's cyclable OSM centerline.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CenterlineStats {
    pub ways_in_bbox: usize,
    pub stitched_nodes: usize,
    pub resolved_nodes: usize,
}

/// Extracts and stitches the longest continuous cyclable `highway` centerline inside `bbox`,
/// returning ordered coordinates, per-segment tunnel flags (`points.len() - 1`), and diagnostics.
pub fn extract_sector_highway_centerline_with_tunnels(
    pbf_bytes: &[u8],
    bbox: BBox,
) -> Result<(Vec<GeoPoint>, Vec<bool>, CenterlineStats), String> {
    let parsed = parse_pbf(pbf_bytes, bbox, false)?;
    let sector_ways: Vec<Vec<u64>> = parsed
        .highway_ways
        .into_iter()
        .filter_map(|refs| {
            let kept: Vec<u64> = refs
                .into_iter()
                .filter(|id| {
                    parsed
                        .nodes
                        .get(id)
                        .is_some_and(|g| bbox.contains(g.lat, g.lon))
                })
                .collect();
            if kept.len() >= 2 {
                Some(kept)
            } else {
                None
            }
        })
        .collect();

    let ways_in_bbox = sector_ways.len();
    if ways_in_bbox == 0 {
        return Err(format!(
            "No cyclable OSM highway ways found inside bbox lat[{:.4}..{:.4}] lon[{:.4}..{:.4}]",
            bbox.min_lat, bbox.max_lat, bbox.min_lon, bbox.max_lon
        ));
    }

    let stitched_ids = stitch_way_segments(&sector_ways);
    let stitched_nodes = stitched_ids.len();
    let resolved: Vec<(u64, GeoPoint)> = stitched_ids
        .into_iter()
        .filter_map(|id| parsed.nodes.get(&id).copied().map(|geo| (id, geo)))
        .collect();
    let resolved_nodes = resolved.len();
    if resolved_nodes < 2 {
        return Err(format!(
            "Stitched centerline contained fewer than 2 resolved nodes (ways_in_bbox={ways_in_bbox}, stitched_nodes={stitched_nodes}, resolved_nodes={resolved_nodes})"
        ));
    }
    let tunnel_edge_flags: Vec<bool> = resolved
        .windows(2)
        .map(|pair| {
            parsed
                .tunnel_edges
                .contains(&edge_key(pair[0].0, pair[1].0))
        })
        .collect();
    let points: Vec<GeoPoint> = resolved.into_iter().map(|(_, geo)| geo).collect();
    Ok((
        points,
        tunnel_edge_flags,
        CenterlineStats {
            ways_in_bbox,
            stitched_nodes,
            resolved_nodes,
        },
    ))
}

/// Extracts and stitches the longest continuous cyclable `highway` centerline inside `bbox`,
/// returning both ordered coordinates and stitching diagnostics.
pub fn extract_sector_highway_centerline_with_stats(
    pbf_bytes: &[u8],
    bbox: BBox,
) -> Result<(Vec<GeoPoint>, CenterlineStats), String> {
    let (points, _, stats) = extract_sector_highway_centerline_with_tunnels(pbf_bytes, bbox)?;
    Ok((points, stats))
}

/// Extracts and stitches the longest continuous cyclable `highway` centerline inside `bbox`.
pub fn extract_sector_highway_centerline(
    pbf_bytes: &[u8],
    bbox: BBox,
) -> Result<Vec<GeoPoint>, String> {
    let (points, _, _) = extract_sector_highway_centerline_with_tunnels(pbf_bytes, bbox)?;
    Ok(points)
}

fn min_dist_to_spline(pt: Point2D, spline: &[SplineWaypoint]) -> f64 {
    let mut best_sq = f64::INFINITY;
    for pair in spline.windows(2) {
        let a = pair[0];
        let b = pair[1];
        let dx = b.x - a.x;
        let dz = b.z - a.z;
        let len_sq = dx * dx + dz * dz;
        let t = if len_sq > 1e-9 {
            (((pt.x - a.x) * dx + (pt.z - a.z) * dz) / len_sq).clamp(0.0, 1.0)
        } else {
            0.0
        };
        let cx = a.x + dx * t;
        let cz = a.z + dz * t;
        let d_sq = (pt.x - cx) * (pt.x - cx) + (pt.z - cz) * (pt.z - cz);
        if d_sq < best_sq {
            best_sq = d_sq;
        }
    }
    best_sq.sqrt()
}

fn resolve_ring_points(
    refs: &[u64],
    nodes: &HashMap<u64, GeoPoint>,
    bbox: BBox,
    proj: &LocalProjection,
) -> Option<Vec<Point2D>> {
    let mut any_in_bbox = false;
    let mut geo_pts: Vec<GeoPoint> = Vec::with_capacity(refs.len());
    for id in refs {
        if let Some(geo) = nodes.get(id) {
            if bbox.contains(geo.lat, geo.lon) {
                any_in_bbox = true;
            }
            geo_pts.push(*geo);
        }
    }
    if !any_in_bbox || geo_pts.len() < 3 {
        return None;
    }
    if refs.first() == refs.last() && geo_pts.len() > 3 {
        geo_pts.pop();
    }
    Some(geo_pts.into_iter().map(|g| proj.project(g)).collect())
}

/// Extracts projected semantic world features (`buildings`, `landmarks`, `zones`, `barriers`).
pub fn extract_sector_world(
    pbf_bytes: &[u8],
    bbox: BBox,
    proj: &LocalProjection,
    dem: &DemGrid,
    spline: &[SplineWaypoint],
    sector_id: &str,
) -> Result<SectorWorld, String> {
    let parsed = parse_pbf(pbf_bytes, bbox, true)?;
    let mut buildings: Vec<(u64, WorldBuilding)> = Vec::new();
    let mut landmarks: Vec<(u64, WorldLandmark)> = Vec::new();
    let mut zones: Vec<(u64, WorldZone)> = Vec::new();
    let mut barriers: Vec<(u64, WorldBarrier)> = Vec::new();

    for nl in parsed.node_landmarks {
        let local = proj.project(nl.geo);
        let y = dem
            .sample_bilinear(nl.geo.lat, nl.geo.lon)
            .map(|v| v as f64)
            .unwrap_or(0.0);
        landmarks.push((
            nl.id,
            WorldLandmark {
                kind: nl.kind,
                x: local.x,
                y,
                z: local.z,
            },
        ));
    }

    for feat in parsed.way_features {
        match feat {
            RawWayFeature::Building { id, refs, height_m } => {
                if let Some(polygon) = resolve_ring_points(&refs, &parsed.nodes, bbox, proj) {
                    buildings.push((id, WorldBuilding { polygon, height_m }));
                }
            }
            RawWayFeature::Landmark { id, kind, refs } => {
                let mut sum_lat = 0.0;
                let mut sum_lon = 0.0;
                let mut count = 0usize;
                for nid in refs {
                    if let Some(g) = parsed.nodes.get(&nid) {
                        sum_lat += g.lat;
                        sum_lon += g.lon;
                        count += 1;
                    }
                }
                if count > 0 {
                    let centroid = GeoPoint {
                        lat: sum_lat / count as f64,
                        lon: sum_lon / count as f64,
                    };
                    if bbox.contains(centroid.lat, centroid.lon) {
                        let local = proj.project(centroid);
                        let y = dem
                            .sample_bilinear(centroid.lat, centroid.lon)
                            .map(|v| v as f64)
                            .unwrap_or(0.0);
                        landmarks.push((
                            id,
                            WorldLandmark {
                                kind,
                                x: local.x,
                                y,
                                z: local.z,
                            },
                        ));
                    }
                }
            }
            RawWayFeature::Zone { id, kind, refs } => {
                if let Some(polygon) = resolve_ring_points(&refs, &parsed.nodes, bbox, proj) {
                    zones.push((id, WorldZone { kind, polygon }));
                }
            }
            RawWayFeature::Barrier { id, kind, refs } => {
                let points: Vec<Point2D> = refs
                    .iter()
                    .filter_map(|nid| parsed.nodes.get(nid).map(|g| proj.project(*g)))
                    .collect();
                if points.len() >= 2
                    && (spline.len() < 2
                        || points
                            .iter()
                            .any(|pt| min_dist_to_spline(*pt, spline) <= BARRIER_CORRIDOR_MAX_M))
                {
                    barriers.push((id, WorldBarrier { kind, points }));
                }
            }
        }
    }

    buildings.sort_by_key(|(id, _)| *id);
    landmarks.sort_by_key(|(id, _)| *id);
    zones.sort_by_key(|(id, _)| *id);
    barriers.sort_by_key(|(id, _)| *id);

    Ok(SectorWorld {
        sector_id: sector_id.to_string(),
        buildings: buildings.into_iter().map(|(_, b)| b).collect(),
        landmarks: landmarks.into_iter().map(|(_, l)| l).collect(),
        zones: zones.into_iter().map(|(_, z)| z).collect(),
        barriers: barriers.into_iter().map(|(_, b)| b).collect(),
        tunnels: Vec::new(),
    })
}

fn escape_json(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for ch in s.chars() {
        match ch {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c => out.push(c),
        }
    }
    out
}

fn push_point2d_array(out: &mut String, pts: &[Point2D]) {
    out.push('[');
    for (i, pt) in pts.iter().enumerate() {
        if i > 0 {
            out.push(',');
        }
        let _ = write!(out, "[{:.2},{:.2}]", pt.x, pt.z);
    }
    out.push(']');
}

impl SectorWorld {
    /// Serializes `SectorWorld` into compact, deterministic `sector_world.json`.
    pub fn to_json(&self) -> String {
        let mut out = String::new();
        out.push('{');
        let _ = write!(
            out,
            "\"sector_id\":\"{}\",\"buildings\":[",
            escape_json(&self.sector_id)
        );
        for (i, b) in self.buildings.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            out.push_str("{\"polygon\":");
            push_point2d_array(&mut out, &b.polygon);
            let _ = write!(out, ",\"height_m\":{:.2}}}", b.height_m);
        }
        out.push_str("],\"landmarks\":[");
        for (i, l) in self.landmarks.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            let _ = write!(
                out,
                "{{\"kind\":\"{}\",\"position\":[{:.2},{:.2},{:.2}]}}",
                escape_json(&l.kind),
                l.x,
                l.y,
                l.z
            );
        }
        out.push_str("],\"zones\":[");
        for (i, z) in self.zones.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            let _ = write!(out, "{{\"kind\":\"{}\",\"polygon\":", escape_json(&z.kind));
            push_point2d_array(&mut out, &z.polygon);
            out.push('}');
        }
        out.push_str("],\"barriers\":[");
        for (i, bar) in self.barriers.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            let _ = write!(out, "{{\"kind\":\"{}\",\"points\":", escape_json(&bar.kind));
            push_point2d_array(&mut out, &bar.points);
            out.push('}');
        }
        out.push_str("],\"tunnels\":[");
        for (i, tun) in self.tunnels.iter().enumerate() {
            if i > 0 {
                out.push(',');
            }
            let _ = write!(
                out,
                "{{\"start_m\":{:.2},\"end_m\":{:.2}}}",
                tun.start_m, tun.end_m
            );
        }
        out.push_str("]}\n");
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use flate2::write::ZlibEncoder;
    use flate2::Compression;
    use std::io::Write;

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
        let zz = ((val << 1) ^ (val >> 63)) as u64;
        write_varint(out, zz);
    }

    fn write_bytes_field(out: &mut Vec<u8>, field: u32, bytes: &[u8]) {
        write_varint(out, ((field as u64) << 3) | 2);
        write_varint(out, bytes.len() as u64);
        out.extend_from_slice(bytes);
    }

    fn build_minimal_osm_pbf() -> Vec<u8> {
        let mut st = Vec::new();
        for s in ["", "highway", "secondary"] {
            write_bytes_field(&mut st, 1, s.as_bytes());
        }

        let mut ids = Vec::new();
        let mut lats = Vec::new();
        let mut lons = Vec::new();
        let mut prev = (0i64, 0i64, 0i64);
        for (id, lat, lon) in [
            (10i64, 395_100_000i64, 27_300_000i64),
            (11, 395_110_000, 27_350_000),
            (12, 395_120_000, 27_400_000),
        ] {
            write_sint64(&mut ids, id - prev.0);
            write_sint64(&mut lats, lat - prev.1);
            write_sint64(&mut lons, lon - prev.2);
            prev = (id, lat, lon);
        }
        let mut dense = Vec::new();
        write_bytes_field(&mut dense, 1, &ids);
        write_bytes_field(&mut dense, 8, &lats);
        write_bytes_field(&mut dense, 9, &lons);

        let mut keys = Vec::new();
        write_varint(&mut keys, 1);
        let mut vals = Vec::new();
        write_varint(&mut vals, 2);
        let mut refs = Vec::new();
        write_sint64(&mut refs, 10);
        write_sint64(&mut refs, 1);
        write_sint64(&mut refs, 1);
        let mut way = Vec::new();
        write_bytes_field(&mut way, 2, &keys);
        write_bytes_field(&mut way, 3, &vals);
        write_bytes_field(&mut way, 8, &refs);

        let mut group = Vec::new();
        write_bytes_field(&mut group, 2, &dense);
        write_bytes_field(&mut group, 3, &way);

        let mut prim = Vec::new();
        write_bytes_field(&mut prim, 1, &st);
        write_bytes_field(&mut prim, 2, &group);

        let mut enc = ZlibEncoder::new(Vec::new(), Compression::default());
        enc.write_all(&prim).expect("zlib write");
        let compressed = enc.finish().expect("zlib finish");

        let mut blob = Vec::new();
        write_bytes_field(&mut blob, 3, &compressed);

        let mut header = Vec::new();
        write_bytes_field(&mut header, 1, b"OSMData");
        write_varint(&mut header, 3 << 3);
        write_varint(&mut header, blob.len() as u64);

        let mut pbf = Vec::new();
        pbf.extend_from_slice(&(header.len() as u32).to_be_bytes());
        pbf.extend_from_slice(&header);
        pbf.extend_from_slice(&blob);
        pbf
    }

    fn build_rich_world_pbf() -> Vec<u8> {
        let strings = [
            "",
            "highway",
            "secondary",
            "building",
            "house",
            "building:levels",
            "2",
            "man_made",
            "windmill",
            "natural",
            "scrub",
            "barrier",
            "retaining_wall",
            "historic",
            "tower",
        ];
        let mut st = Vec::new();
        for s in strings {
            write_bytes_field(&mut st, 1, s.as_bytes());
        }

        // DenseNodes: 10,11,12 (road), 20 (windmill node), 21..24 (building/zone/wall square).
        let node_list: [(i64, i64, i64); 8] = [
            (10, 395_100_000, 27_300_000),
            (11, 395_102_000, 27_305_000),
            (12, 395_104_000, 27_310_000),
            (20, 395_101_000, 27_302_000),
            (21, 395_100_500, 27_301_000),
            (22, 395_100_500, 27_302_000),
            (23, 395_101_500, 27_302_000),
            (24, 395_101_500, 27_301_000),
        ];
        let mut ids = Vec::new();
        let mut lats = Vec::new();
        let mut lons = Vec::new();
        let mut kvs = Vec::new();
        let mut prev = (0i64, 0i64, 0i64);
        for (id, lat, lon) in node_list {
            write_sint64(&mut ids, id - prev.0);
            write_sint64(&mut lats, lat - prev.1);
            write_sint64(&mut lons, lon - prev.2);
            prev = (id, lat, lon);
            if id == 20 {
                write_varint(&mut kvs, 7); // man_made
                write_varint(&mut kvs, 8); // windmill
            }
            write_varint(&mut kvs, 0);
        }
        let mut dense = Vec::new();
        write_bytes_field(&mut dense, 1, &ids);
        write_bytes_field(&mut dense, 8, &lats);
        write_bytes_field(&mut dense, 9, &lons);
        write_bytes_field(&mut dense, 10, &kvs);

        let build_way = |id: u64, tag_pairs: &[(u32, u32)], ref_ids: &[i64]| -> Vec<u8> {
            let mut ks = Vec::new();
            let mut vs = Vec::new();
            for &(k, v) in tag_pairs {
                write_varint(&mut ks, k as u64);
                write_varint(&mut vs, v as u64);
            }
            let mut rs = Vec::new();
            let mut p = 0i64;
            for &r in ref_ids {
                write_sint64(&mut rs, r - p);
                p = r;
            }
            let mut w = Vec::new();
            write_varint(&mut w, 1 << 3);
            write_varint(&mut w, id);
            write_bytes_field(&mut w, 2, &ks);
            write_bytes_field(&mut w, 3, &vs);
            write_bytes_field(&mut w, 8, &rs);
            w
        };

        let mut group = Vec::new();
        write_bytes_field(&mut group, 2, &dense);
        write_bytes_field(&mut group, 3, &build_way(100, &[(1, 2)], &[10, 11, 12]));
        write_bytes_field(
            &mut group,
            3,
            &build_way(200, &[(3, 4), (5, 6)], &[21, 22, 23, 24, 21]),
        );
        write_bytes_field(
            &mut group,
            3,
            &build_way(300, &[(9, 10)], &[21, 22, 23, 24]),
        );
        write_bytes_field(&mut group, 3, &build_way(400, &[(11, 12)], &[10, 11]));
        write_bytes_field(&mut group, 3, &build_way(500, &[(13, 14)], &[21, 22, 23]));

        let mut prim = Vec::new();
        write_bytes_field(&mut prim, 1, &st);
        write_bytes_field(&mut prim, 2, &group);

        let mut enc = ZlibEncoder::new(Vec::new(), Compression::default());
        enc.write_all(&prim).expect("zlib write");
        let compressed = enc.finish().expect("zlib finish");

        let mut blob = Vec::new();
        write_bytes_field(&mut blob, 3, &compressed);

        let mut header = Vec::new();
        write_bytes_field(&mut header, 1, b"OSMData");
        write_varint(&mut header, 3 << 3);
        write_varint(&mut header, blob.len() as u64);

        let mut pbf = Vec::new();
        pbf.extend_from_slice(&(header.len() as u32).to_be_bytes());
        pbf.extend_from_slice(&header);
        pbf.extend_from_slice(&blob);
        pbf
    }

    #[test]
    fn extracts_highway_centerline_from_zlib_osm_pbf() {
        let pbf = build_minimal_osm_pbf();
        let line = extract_sector_highway_centerline(&pbf, BBox::coastal_intro_sector())
            .expect("extracts highway");
        assert_eq!(line.len(), 3);
        assert!((line[0].lat - 39.510).abs() < 1e-6);
        assert!((line[2].lon - 2.740).abs() < 1e-6);
    }

    #[test]
    fn rejects_bbox_with_no_highways() {
        let pbf = build_minimal_osm_pbf();
        let empty_bbox = BBox {
            min_lat: 40.5,
            max_lat: 40.6,
            min_lon: 4.0,
            max_lon: 4.1,
        };
        assert!(extract_sector_highway_centerline(&pbf, empty_bbox).is_err());
    }

    #[test]
    fn parses_building_heights_with_mediterranean_defaults() {
        assert!(
            (parse_building_height_m(&[("height".to_string(), "12.5 m".to_string())]) - 12.5).abs()
                < 1e-6
        );
        assert!(
            (parse_building_height_m(&[("building:levels".to_string(), "3".to_string())]) - 9.6)
                .abs()
                < 1e-6
        );
        assert!(
            (parse_building_height_m(&[("building".to_string(), "church".to_string())]) - 9.0)
                .abs()
                < 1e-6
        );
        assert!(
            (parse_building_height_m(&[("building".to_string(), "shed".to_string())]) - 6.0).abs()
                < 1e-6
        );
        assert!(
            (parse_building_height_m(&[("building".to_string(), "yes".to_string())]) - 7.5).abs()
                < 1e-6
        );
    }

    #[test]
    fn extracts_and_serializes_deterministic_sector_world() {
        let pbf = build_rich_world_pbf();
        let proj = LocalProjection::from_origin(GeoPoint {
            lat: 39.510,
            lon: 2.730,
        });
        let dem = DemGrid {
            width: 2,
            height: 2,
            lon_min: 2.70,
            lat_max: 39.55,
            scale_lon: 0.10,
            scale_lat: 0.10,
            nodata: None,
            elevations: vec![14.0, 14.0, 14.0, 14.0],
        };
        let spline = vec![
            SplineWaypoint {
                index: 0,
                distance_m: 0.0,
                x: 0.0,
                y: 14.0,
                z: 0.0,
                grade_pct: 0.0,
            },
            SplineWaypoint {
                index: 1,
                distance_m: 100.0,
                x: 100.0,
                y: 14.0,
                z: -40.0,
                grade_pct: 0.0,
            },
        ];

        let world_a = extract_sector_world(
            &pbf,
            BBox::coastal_intro_sector(),
            &proj,
            &dem,
            &spline,
            "coastal_intro",
        )
        .expect("world extracted");
        let world_b = extract_sector_world(
            &pbf,
            BBox::coastal_intro_sector(),
            &proj,
            &dem,
            &spline,
            "coastal_intro",
        )
        .expect("world extracted again");

        assert_eq!(world_a, world_b);
        assert_eq!(world_a.buildings.len(), 1);
        assert_eq!(world_a.buildings[0].polygon.len(), 4);
        assert!((world_a.buildings[0].height_m - 6.4).abs() < 1e-6);
        assert_eq!(world_a.landmarks.len(), 2);
        assert!(world_a.landmarks.iter().any(|l| l.kind == "windmill"));
        assert!(world_a.landmarks.iter().any(|l| l.kind == "tower"));
        assert!(world_a.landmarks.iter().all(|l| (l.y - 14.0).abs() < 1e-4));
        assert_eq!(world_a.zones.len(), 1);
        assert_eq!(world_a.zones[0].kind, "scrub");
        assert_eq!(world_a.barriers.len(), 1);
        assert_eq!(world_a.barriers[0].kind, "retaining_wall");

        let json_a = world_a.to_json();
        let json_b = world_b.to_json();
        assert_eq!(json_a, json_b);
        assert!(json_a.contains("\"sector_id\":\"coastal_intro\""));
        assert!(json_a.contains("\"windmill\""));
        assert!(json_a.contains("\"retaining_wall\""));
        assert!(json_a.contains("\"tunnels\":[]"));
    }

    #[test]
    fn marks_tunnel_edges_without_polluting_surface_ways() {
        let strings = ["", "highway", "secondary", "tunnel", "yes"];
        let mut st = Vec::new();
        for s in strings {
            write_bytes_field(&mut st, 1, s.as_bytes());
        }
        let mut ids = Vec::new();
        let mut lats = Vec::new();
        let mut lons = Vec::new();
        let mut prev = (0i64, 0i64, 0i64);
        for (id, lat, lon) in [
            (1i64, 395_100_000i64, 27_300_000i64),
            (2, 395_105_000, 27_320_000),
            (3, 395_110_000, 27_340_000),
            (4, 395_115_000, 27_360_000),
        ] {
            write_sint64(&mut ids, id - prev.0);
            write_sint64(&mut lats, lat - prev.1);
            write_sint64(&mut lons, lon - prev.2);
            prev = (id, lat, lon);
        }
        let mut dense = Vec::new();
        write_bytes_field(&mut dense, 1, &ids);
        write_bytes_field(&mut dense, 8, &lats);
        write_bytes_field(&mut dense, 9, &lons);

        let build_way = |id: u64, tag_pairs: &[(u32, u32)], ref_ids: &[i64]| -> Vec<u8> {
            let mut ks = Vec::new();
            let mut vs = Vec::new();
            for &(k, v) in tag_pairs {
                write_varint(&mut ks, k as u64);
                write_varint(&mut vs, v as u64);
            }
            let mut rs = Vec::new();
            let mut p = 0i64;
            for &r in ref_ids {
                write_sint64(&mut rs, r - p);
                p = r;
            }
            let mut w = Vec::new();
            write_varint(&mut w, 1 << 3);
            write_varint(&mut w, id);
            write_bytes_field(&mut w, 2, &ks);
            write_bytes_field(&mut w, 3, &vs);
            write_bytes_field(&mut w, 8, &rs);
            w
        };

        let mut group = Vec::new();
        write_bytes_field(&mut group, 2, &dense);
        // Surface way 1->2, tunnel way 2->3 (tunnel tag before highway tag), surface way 3->4.
        write_bytes_field(&mut group, 3, &build_way(1, &[(1, 2)], &[1, 2]));
        write_bytes_field(&mut group, 3, &build_way(2, &[(3, 4), (1, 2)], &[2, 3]));
        write_bytes_field(&mut group, 3, &build_way(3, &[(1, 2)], &[3, 4]));

        let mut prim = Vec::new();
        write_bytes_field(&mut prim, 1, &st);
        write_bytes_field(&mut prim, 2, &group);
        let mut enc = ZlibEncoder::new(Vec::new(), Compression::default());
        enc.write_all(&prim).expect("zlib write");
        let compressed = enc.finish().expect("zlib finish");
        let mut blob = Vec::new();
        write_bytes_field(&mut blob, 3, &compressed);
        let mut header = Vec::new();
        write_bytes_field(&mut header, 1, b"OSMData");
        write_varint(&mut header, 3 << 3);
        write_varint(&mut header, blob.len() as u64);
        let mut pbf = Vec::new();
        pbf.extend_from_slice(&(header.len() as u32).to_be_bytes());
        pbf.extend_from_slice(&header);
        pbf.extend_from_slice(&blob);

        let (pts, tunnels, _) =
            extract_sector_highway_centerline_with_tunnels(&pbf, BBox::coastal_intro_sector())
                .expect("extracts highway with tunnels");
        assert_eq!(pts.len(), 4);
        assert_eq!(tunnels, vec![false, true, false]);
    }
}
