//! Pure-Rust GeoTIFF DEM reader (EPSG:4326) with bilinear elevation sampling.

use flate2::read::ZlibDecoder;
use std::collections::HashMap;
use std::io::Read;

/// Loaded digital elevation model grid in EPSG:4326 coordinates.
#[derive(Debug, Clone)]
pub struct DemGrid {
    pub width: usize,
    pub height: usize,
    pub lon_min: f64,
    pub lat_max: f64,
    pub scale_lon: f64,
    pub scale_lat: f64,
    pub nodata: Option<f32>,
    pub elevations: Vec<f32>,
}

#[derive(Clone, Copy)]
enum Endian {
    Little,
    Big,
}

impl Endian {
    fn read_u16(self, buf: &[u8], off: usize) -> Result<u16, String> {
        let slice = buf
            .get(off..off + 2)
            .ok_or_else(|| "Truncated TIFF u16".to_string())?;
        let arr = [slice[0], slice[1]];
        Ok(match self {
            Endian::Little => u16::from_le_bytes(arr),
            Endian::Big => u16::from_be_bytes(arr),
        })
    }

    fn read_u32(self, buf: &[u8], off: usize) -> Result<u32, String> {
        let slice = buf
            .get(off..off + 4)
            .ok_or_else(|| "Truncated TIFF u32".to_string())?;
        let arr = [slice[0], slice[1], slice[2], slice[3]];
        Ok(match self {
            Endian::Little => u32::from_le_bytes(arr),
            Endian::Big => u32::from_be_bytes(arr),
        })
    }

    fn read_i16(self, buf: &[u8], off: usize) -> Result<i16, String> {
        let slice = buf
            .get(off..off + 2)
            .ok_or_else(|| "Truncated TIFF i16".to_string())?;
        let arr = [slice[0], slice[1]];
        Ok(match self {
            Endian::Little => i16::from_le_bytes(arr),
            Endian::Big => i16::from_be_bytes(arr),
        })
    }

    fn read_i32(self, buf: &[u8], off: usize) -> Result<i32, String> {
        let slice = buf
            .get(off..off + 4)
            .ok_or_else(|| "Truncated TIFF i32".to_string())?;
        let arr = [slice[0], slice[1], slice[2], slice[3]];
        Ok(match self {
            Endian::Little => i32::from_le_bytes(arr),
            Endian::Big => i32::from_be_bytes(arr),
        })
    }

    fn read_f32(self, buf: &[u8], off: usize) -> Result<f32, String> {
        Ok(f32::from_bits(self.read_u32(buf, off)?))
    }

    fn read_f64(self, buf: &[u8], off: usize) -> Result<f64, String> {
        let slice = buf
            .get(off..off + 8)
            .ok_or_else(|| "Truncated TIFF f64".to_string())?;
        let arr = [
            slice[0], slice[1], slice[2], slice[3], slice[4], slice[5], slice[6], slice[7],
        ];
        Ok(match self {
            Endian::Little => f64::from_le_bytes(arr),
            Endian::Big => f64::from_be_bytes(arr),
        })
    }
}

struct TagEntry {
    tag_type: u16,
    count: usize,
    raw_value: [u8; 4],
}

impl TagEntry {
    fn slice<'a>(
        &self,
        bytes: &'a [u8],
        endian: Endian,
        unit_size: usize,
    ) -> Result<&'a [u8], String> {
        let total = self
            .count
            .checked_mul(unit_size)
            .ok_or_else(|| "TIFF tag size overflow".to_string())?;
        if total <= 4 {
            // Return inline bytes via slice helper handled separately.
            return Err("inline".to_string());
        }
        let off = endian.read_u32(bytes_of(&self.raw_value), 0)? as usize;
        bytes
            .get(off..off + total)
            .ok_or_else(|| "TIFF tag offset out of bounds".to_string())
    }

    fn read_u32_vec(&self, bytes: &[u8], endian: Endian) -> Result<Vec<u32>, String> {
        let unit_size = match self.tag_type {
            3 => 2,
            4 => 4,
            _ => {
                return Err(format!(
                    "Expected SHORT/LONG TIFF tag, got {}",
                    self.tag_type
                ))
            }
        };
        let total = self.count * unit_size;
        let data = if total <= 4 {
            &self.raw_value[..total]
        } else {
            self.slice(bytes, endian, unit_size)?
        };
        let mut out = Vec::with_capacity(self.count);
        for i in 0..self.count {
            let v = if unit_size == 2 {
                endian.read_u16(data, i * 2)? as u32
            } else {
                endian.read_u32(data, i * 4)?
            };
            out.push(v);
        }
        Ok(out)
    }

    fn read_f64_vec(&self, bytes: &[u8], endian: Endian) -> Result<Vec<f64>, String> {
        if self.tag_type != 12 {
            return Err(format!("Expected DOUBLE TIFF tag, got {}", self.tag_type));
        }
        let data = self.slice(bytes, endian, 8)?;
        let mut out = Vec::with_capacity(self.count);
        for i in 0..self.count {
            out.push(endian.read_f64(data, i * 8)?);
        }
        Ok(out)
    }

    fn read_ascii(&self, bytes: &[u8], endian: Endian) -> Result<String, String> {
        let data = if self.count <= 4 {
            &self.raw_value[..self.count]
        } else {
            self.slice(bytes, endian, 1)?
        };
        Ok(String::from_utf8_lossy(data)
            .trim_end_matches('\0')
            .to_string())
    }
}

fn bytes_of(arr: &[u8; 4]) -> &[u8] {
    arr.as_slice()
}

fn extract_epsg(geo_keys: &[u32]) -> Option<u32> {
    if geo_keys.len() < 4 {
        return None;
    }
    let num_keys = geo_keys[3] as usize;
    for i in 0..num_keys {
        let base = 4 + i * 4;
        if base + 3 >= geo_keys.len() {
            break;
        }
        if geo_keys[base] == 2048 && geo_keys[base + 1] == 0 {
            return Some(geo_keys[base + 3]);
        }
    }
    None
}

impl DemGrid {
    /// Parses a classic strip-based GeoTIFF (`EPSG:4326`) with uncompressed or Deflate strips.
    pub fn from_geotiff_bytes(bytes: &[u8]) -> Result<Self, String> {
        if bytes.len() < 8 {
            return Err("File too short to be a GeoTIFF".to_string());
        }
        let endian = match &bytes[0..2] {
            b"II" => Endian::Little,
            b"MM" => Endian::Big,
            _ => return Err("Invalid TIFF byte-order mark".to_string()),
        };
        let magic = endian.read_u16(bytes, 2)?;
        if magic != 42 {
            return Err(format!("Unsupported TIFF magic {magic} (expected 42)"));
        }
        let ifd_offset = endian.read_u32(bytes, 4)? as usize;
        let num_entries = endian.read_u16(bytes, ifd_offset)? as usize;

        let mut tags: HashMap<u16, TagEntry> = HashMap::with_capacity(num_entries);
        for i in 0..num_entries {
            let off = ifd_offset + 2 + i * 12;
            let tag_id = endian.read_u16(bytes, off)?;
            let tag_type = endian.read_u16(bytes, off + 2)?;
            let count = endian.read_u32(bytes, off + 4)? as usize;
            let raw_slice = bytes
                .get(off + 8..off + 12)
                .ok_or_else(|| "Truncated TIFF IFD entry".to_string())?;
            let raw_value = [raw_slice[0], raw_slice[1], raw_slice[2], raw_slice[3]];
            tags.insert(
                tag_id,
                TagEntry {
                    tag_type,
                    count,
                    raw_value,
                },
            );
        }

        let width = *tags
            .get(&256)
            .ok_or("Missing ImageWidth tag")?
            .read_u32_vec(bytes, endian)?
            .first()
            .ok_or("Empty ImageWidth")? as usize;
        let height = *tags
            .get(&257)
            .ok_or("Missing ImageLength tag")?
            .read_u32_vec(bytes, endian)?
            .first()
            .ok_or("Empty ImageLength")? as usize;
        let bits = *tags
            .get(&258)
            .ok_or("Missing BitsPerSample tag")?
            .read_u32_vec(bytes, endian)?
            .first()
            .ok_or("Empty BitsPerSample")?;
        let compression = tags
            .get(&259)
            .and_then(|t| t.read_u32_vec(bytes, endian).ok())
            .and_then(|v| v.first().copied())
            .unwrap_or(1);
        let sample_format = tags
            .get(&339)
            .and_then(|t| t.read_u32_vec(bytes, endian).ok())
            .and_then(|v| v.first().copied())
            .unwrap_or(1);

        if let Some(geo_tag) = tags.get(&34735) {
            let keys = geo_tag.read_u32_vec(bytes, endian)?;
            if let Some(epsg) = extract_epsg(&keys) {
                if epsg != 4326 {
                    return Err(format!("Expected EPSG:4326 GeoTIFF, found EPSG:{epsg}"));
                }
            }
        }

        let tie = tags
            .get(&33922)
            .ok_or("Missing ModelTiepointTag (33922)")?
            .read_f64_vec(bytes, endian)?;
        let scale = tags
            .get(&33550)
            .ok_or("Missing ModelPixelScaleTag (33550)")?
            .read_f64_vec(bytes, endian)?;
        if tie.len() < 6 || scale.len() < 2 {
            return Err("Invalid GeoTIFF tiepoint or pixel scale".to_string());
        }
        let lon_min = tie[3];
        let lat_max = tie[4];
        let scale_lon = scale[0];
        let scale_lat = scale[1];

        let nodata = tags
            .get(&42113)
            .and_then(|t| t.read_ascii(bytes, endian).ok())
            .and_then(|s| s.trim().parse::<f32>().ok());

        let strip_offsets = tags
            .get(&273)
            .ok_or("Missing StripOffsets tag")?
            .read_u32_vec(bytes, endian)?;
        let strip_counts = tags
            .get(&279)
            .ok_or("Missing StripByteCounts tag")?
            .read_u32_vec(bytes, endian)?;

        let mut elevations = Vec::with_capacity(width * height);
        for (offset, count) in strip_offsets.iter().zip(strip_counts.iter()) {
            let start = *offset as usize;
            let end = start + *count as usize;
            let raw_strip = bytes
                .get(start..end)
                .ok_or_else(|| "TIFF strip out of bounds".to_string())?;
            let decoded: Vec<u8> = match compression {
                1 => raw_strip.to_vec(),
                8 | 32946 => {
                    let mut dec = ZlibDecoder::new(raw_strip);
                    let mut buf = Vec::new();
                    dec.read_to_end(&mut buf)
                        .map_err(|e| format!("TIFF zlib decode error: {e}"))?;
                    buf
                }
                other => {
                    return Err(format!("Unsupported TIFF compression {other}"));
                }
            };
            decode_samples(
                &decoded,
                endian,
                bits,
                sample_format,
                &mut elevations,
                width * height,
            )?;
        }

        if elevations.len() < width * height {
            return Err(format!(
                "Incomplete GeoTIFF raster: got {} samples, expected {}",
                elevations.len(),
                width * height
            ));
        }
        elevations.truncate(width * height);

        Ok(Self {
            width,
            height,
            lon_min,
            lat_max,
            scale_lon,
            scale_lat,
            nodata,
            elevations,
        })
    }

    fn valid_value(&self, x: usize, y: usize) -> Option<f32> {
        let v = *self.elevations.get(y * self.width + x)?;
        if !v.is_finite() {
            return None;
        }
        if let Some(nd) = self.nodata {
            if (v - nd).abs() < 1e-3 {
                return None;
            }
        }
        Some(v)
    }

    /// Samples elevation (meters) at `(lat, lon)` via bilinear interpolation.
    pub fn sample_bilinear(&self, lat: f64, lon: f64) -> Result<f32, String> {
        if self.width == 0 || self.height == 0 {
            return Err("DEM grid is empty".to_string());
        }
        let fx = (lon - self.lon_min) / self.scale_lon;
        let fy = (self.lat_max - lat) / self.scale_lat;
        if fx < -0.5
            || fy < -0.5
            || fx > (self.width as f64 - 0.5)
            || fy > (self.height as f64 - 0.5)
        {
            return Err(format!(
                "Coordinate ({lat:.5}, {lon:.5}) falls outside DEM coverage"
            ));
        }

        let max_x = (self.width - 1) as f64;
        let max_y = (self.height - 1) as f64;
        let cx = fx.clamp(0.0, max_x);
        let cy = fy.clamp(0.0, max_y);

        let x0 = cx.floor() as usize;
        let y0 = cy.floor() as usize;
        let x1 = (x0 + 1).min(self.width - 1);
        let y1 = (y0 + 1).min(self.height - 1);
        let tx = (cx - x0 as f64) as f32;
        let ty = (cy - y0 as f64) as f32;

        let corners = [
            (self.valid_value(x0, y0), (1.0 - tx) * (1.0 - ty)),
            (self.valid_value(x1, y0), tx * (1.0 - ty)),
            (self.valid_value(x0, y1), (1.0 - tx) * ty),
            (self.valid_value(x1, y1), tx * ty),
        ];

        let mut weighted_sum = 0.0f32;
        let mut weight_total = 0.0f32;
        for (val, w) in corners {
            if let Some(v) = val {
                weighted_sum += v * w;
                weight_total += w;
            }
        }
        if weight_total <= 1e-6 {
            return Err(format!("DEM nodata at ({lat:.5}, {lon:.5})"));
        }
        Ok(weighted_sum / weight_total)
    }
}

fn decode_samples(
    buf: &[u8],
    endian: Endian,
    bits: u32,
    sample_format: u32,
    out: &mut Vec<f32>,
    limit: usize,
) -> Result<(), String> {
    let step = match (sample_format, bits) {
        (3, 32) => 4,
        (3, 64) => 8,
        (2, 16) => 2,
        (2, 32) => 4,
        (1, 16) => 2,
        _ => {
            return Err(format!(
                "Unsupported DEM sample format={sample_format}, bits={bits}"
            ));
        }
    };
    let mut off = 0usize;
    while off + step <= buf.len() && out.len() < limit {
        let v = match (sample_format, bits) {
            (3, 32) => endian.read_f32(buf, off)?,
            (3, 64) => endian.read_f64(buf, off)? as f32,
            (2, 16) => endian.read_i16(buf, off)? as f32,
            (2, 32) => endian.read_i32(buf, off)? as f32,
            (1, 16) => endian.read_u16(buf, off)? as f32,
            _ => unreachable!(),
        };
        out.push(v);
        off += step;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use flate2::write::ZlibEncoder;
    use flate2::Compression;
    use std::io::Write;

    fn build_test_geotiff(deflate: bool, epsg: u16) -> Vec<u8> {
        // Build a minimal 2x2 Float32 little-endian GeoTIFF.
        let pixels: [f32; 4] = [10.0, 20.0, 30.0, 40.0];
        let mut raw_strip = Vec::new();
        for p in pixels {
            raw_strip.extend_from_slice(&p.to_le_bytes());
        }
        let strip_data = if deflate {
            let mut enc = ZlibEncoder::new(Vec::new(), Compression::default());
            enc.write_all(&raw_strip).expect("zlib write");
            enc.finish().expect("zlib finish")
        } else {
            raw_strip
        };

        let mut buf = Vec::new();
        buf.extend_from_slice(b"II");
        buf.extend_from_slice(&42u16.to_le_bytes());
        buf.extend_from_slice(&8u32.to_le_bytes()); // IFD offset

        let num_entries: u16 = 11;
        buf.extend_from_slice(&num_entries.to_le_bytes());
        let ifd_data_start = 8 + 2 + (num_entries as usize) * 12;

        // Reserve space for extra tag payloads after the IFD.
        let tie_off = ifd_data_start as u32;
        let scale_off = tie_off + 6 * 8;
        let geokey_off = scale_off + 3 * 8;
        let strip_off = geokey_off + 8 * 2;

        let push_entry = |b: &mut Vec<u8>, tag: u16, ty: u16, count: u32, val: [u8; 4]| {
            b.extend_from_slice(&tag.to_le_bytes());
            b.extend_from_slice(&ty.to_le_bytes());
            b.extend_from_slice(&count.to_le_bytes());
            b.extend_from_slice(&val);
        };

        push_entry(&mut buf, 256, 4, 1, 2u32.to_le_bytes()); // ImageWidth = 2
        push_entry(&mut buf, 257, 4, 1, 2u32.to_le_bytes()); // ImageLength = 2
        push_entry(&mut buf, 258, 3, 1, [32, 0, 0, 0]); // BitsPerSample = 32
        let comp: u16 = if deflate { 8 } else { 1 };
        push_entry(&mut buf, 259, 3, 1, [comp as u8, 0, 0, 0]); // Compression
        push_entry(&mut buf, 273, 4, 1, strip_off.to_le_bytes()); // StripOffsets
        push_entry(&mut buf, 279, 4, 1, (strip_data.len() as u32).to_le_bytes()); // StripByteCounts
        push_entry(&mut buf, 339, 3, 1, [3, 0, 0, 0]); // SampleFormat = IEEE float
        push_entry(&mut buf, 33550, 12, 3, scale_off.to_le_bytes()); // ModelPixelScaleTag
        push_entry(&mut buf, 33922, 12, 6, tie_off.to_le_bytes()); // ModelTiepointTag
        push_entry(&mut buf, 34735, 3, 8, geokey_off.to_le_bytes()); // GeoKeyDirectoryTag
        push_entry(&mut buf, 42113, 2, 4, *b"-99\0"); // GDAL_NODATA

        // ModelTiepoint: (0,0,0) -> (lon=2.70, lat=39.55, z=0)
        for v in [0.0f64, 0.0, 0.0, 2.70, 39.55, 0.0] {
            buf.extend_from_slice(&v.to_le_bytes());
        }
        // ModelPixelScale: (0.01, 0.01, 0.0)
        for v in [0.01f64, 0.01, 0.0] {
            buf.extend_from_slice(&v.to_le_bytes());
        }
        // GeoKeyDirectory: header + GeographicTypeGeoKey(2048) = epsg
        for k in [1u16, 1, 0, 1, 2048, 0, 1, epsg] {
            buf.extend_from_slice(&k.to_le_bytes());
        }
        buf.extend_from_slice(&strip_data);
        buf
    }

    #[test]
    fn parses_uncompressed_and_deflate_geotiff_and_bilinear_samples() {
        for deflate in [false, true] {
            let bytes = build_test_geotiff(deflate, 4326);
            let dem = DemGrid::from_geotiff_bytes(&bytes).expect("valid geotiff");
            assert_eq!(dem.width, 2);
            assert_eq!(dem.height, 2);
            // Center of 2x2 grid (10, 20 / 30, 40) -> 25.0 m
            let center = dem.sample_bilinear(39.545, 2.705).expect("center sample");
            assert!((center - 25.0).abs() < 1e-4);
            assert!(dem.sample_bilinear(41.0, 2.705).is_err());
        }
    }

    #[test]
    fn rejects_wrong_epsg_and_corrupt_header() {
        let wrong_epsg = build_test_geotiff(false, 3857);
        assert!(DemGrid::from_geotiff_bytes(&wrong_epsg).is_err());
        assert!(DemGrid::from_geotiff_bytes(b"NOPE1234").is_err());
    }
}
