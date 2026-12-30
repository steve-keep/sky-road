//! Minimal pure-Rust OSM PBF reader filtering `highway` ways within a target bounding box.

use crate::projection::{stitch_way_segments, BBox, GeoPoint};
use flate2::read::ZlibDecoder;
use std::collections::HashMap;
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

fn is_cyclable_highway(value: &str) -> bool {
    CYCLABLE_HIGHWAYS.contains(&value)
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

fn decode_dense_nodes(
    data: &[u8],
    coords: &BlockCoords,
    bbox: BBox,
    nodes_out: &mut HashMap<u64, GeoPoint>,
) -> Result<(), String> {
    let mut reader = ProtoReader::new(data);
    let mut ids: Vec<i64> = Vec::new();
    let mut lats: Vec<i64> = Vec::new();
    let mut lons: Vec<i64> = Vec::new();

    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (1, 2) => ids = decode_packed_sint64(reader.read_bytes()?)?,
            (8, 2) => lats = decode_packed_sint64(reader.read_bytes()?)?,
            (9, 2) => lons = decode_packed_sint64(reader.read_bytes()?)?,
            _ => reader.skip_field(wire)?,
        }
    }

    let mut cur_id = 0i64;
    let mut cur_lat = 0i64;
    let mut cur_lon = 0i64;
    for ((di, dlat), dlon) in ids.into_iter().zip(lats).zip(lons) {
        cur_id += di;
        cur_lat += dlat;
        cur_lon += dlon;
        let geo = coords.to_geo(cur_lat, cur_lon);
        // Slightly pad bbox so boundary road segments stitch cleanly across edges.
        let padded = BBox {
            min_lat: bbox.min_lat - 0.005,
            max_lat: bbox.max_lat + 0.005,
            min_lon: bbox.min_lon - 0.005,
            max_lon: bbox.max_lon + 0.005,
        };
        if padded.contains(geo.lat, geo.lon) && cur_id >= 0 {
            nodes_out.insert(cur_id as u64, geo);
        }
    }
    Ok(())
}

fn decode_way(data: &[u8], strings: &[String]) -> Result<Option<Vec<u64>>, String> {
    let mut reader = ProtoReader::new(data);
    let mut keys = Vec::new();
    let mut vals = Vec::new();
    let mut refs_delta = Vec::new();

    while !reader.is_eof() {
        let (field, wire) = reader.read_tag()?;
        match (field, wire) {
            (2, 2) => keys = decode_packed_u32(reader.read_bytes()?)?,
            (3, 2) => vals = decode_packed_u32(reader.read_bytes()?)?,
            (8, 2) => refs_delta = decode_packed_sint64(reader.read_bytes()?)?,
            _ => reader.skip_field(wire)?,
        }
    }

    let mut is_highway = false;
    for (k_idx, v_idx) in keys.into_iter().zip(vals) {
        if let (Some(k), Some(v)) = (strings.get(k_idx as usize), strings.get(v_idx as usize)) {
            if k == "highway" && is_cyclable_highway(v) {
                is_highway = true;
                break;
            }
        }
    }
    if !is_highway || refs_delta.len() < 2 {
        return Ok(None);
    }

    let mut cur = 0i64;
    let mut refs = Vec::with_capacity(refs_delta.len());
    for d in refs_delta {
        cur += d;
        if cur >= 0 {
            refs.push(cur as u64);
        }
    }
    Ok(Some(refs))
}

fn decode_primitive_block(
    data: &[u8],
    bbox: BBox,
    nodes_out: &mut HashMap<u64, GeoPoint>,
    ways_out: &mut Vec<Vec<u64>>,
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
                (2, 2) => decode_dense_nodes(gr.read_bytes()?, &coords, bbox, nodes_out)?,
                (3, 2) => {
                    if let Some(way_refs) = decode_way(gr.read_bytes()?, &strings)? {
                        ways_out.push(way_refs);
                    }
                }
                _ => gr.skip_field(wire)?,
            }
        }
    }
    Ok(())
}

/// Extracts and stitches the longest continuous cyclable `highway` centerline inside `bbox`.
pub fn extract_sector_highway_centerline(
    pbf_bytes: &[u8],
    bbox: BBox,
) -> Result<Vec<GeoPoint>, String> {
    let mut pos = 0usize;
    let mut nodes: HashMap<u64, GeoPoint> = HashMap::new();
    let mut candidate_ways: Vec<Vec<u64>> = Vec::new();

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
            decode_primitive_block(&payload, bbox, &mut nodes, &mut candidate_ways)?;
        }
    }

    // Keep ways that have at least two resolved nodes inside the target sector bbox.
    let sector_ways: Vec<Vec<u64>> = candidate_ways
        .into_iter()
        .filter_map(|refs| {
            let kept: Vec<u64> = refs
                .into_iter()
                .filter(|id| nodes.get(id).is_some_and(|g| bbox.contains(g.lat, g.lon)))
                .collect();
            if kept.len() >= 2 {
                Some(kept)
            } else {
                None
            }
        })
        .collect();

    if sector_ways.is_empty() {
        return Err("No cyclable OSM highway ways found inside target sector bbox".to_string());
    }

    let stitched_ids = stitch_way_segments(&sector_ways);
    let points: Vec<GeoPoint> = stitched_ids
        .into_iter()
        .filter_map(|id| nodes.get(&id).copied())
        .collect();
    if points.len() < 2 {
        return Err("Stitched centerline contained fewer than 2 resolved nodes".to_string());
    }
    Ok(points)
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
        // StringTable: ["", "highway", "secondary"]
        let mut st = Vec::new();
        for s in ["", "highway", "secondary"] {
            write_bytes_field(&mut st, 1, s.as_bytes());
        }

        // DenseNodes: 3 nodes at (39.510, 2.730), (39.511, 2.735), (39.512, 2.740)
        // Default granularity = 100 -> raw = deg * 1e7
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

        // Way referencing nodes 10 -> 11 -> 12 with highway=secondary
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
}
