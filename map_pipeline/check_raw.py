#!/usr/bin/env python3
"""Verify raw Mallorca OSM PBF and Copernicus DEM GeoTIFF inputs (stdlib only).

Checks:
  1. Both raw files exist and are non-empty binary payloads (not Git LFS pointers).
  2. output_hh.tif is a valid GeoTIFF with EPSG:4326 CRS, Mallorca bbox overlap,
     and plausible elevations (approx -50 m .. 1600 m, peak up to ~1445 m).
"""

from __future__ import annotations

import argparse
import math
import pathlib
import struct
import sys
import zlib
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
DEFAULT_OSM = REPO_ROOT / "assets" / "maps" / "islas-baleares-261225.osm.pbf"
DEFAULT_DEM = REPO_ROOT / "assets" / "maps" / "output_hh.tif"

LFS_POINTER_PREFIX = b"version https://git-lfs.github.com/spec/v1"

# Mallorca bounding box (WGS84 degrees)
MALLORCA_LON_MIN = 2.2
MALLORCA_LON_MAX = 3.6
MALLORCA_LAT_MIN = 39.1
MALLORCA_LAT_MAX = 40.1

# TIFF field types: (byte_size, struct_code)
TIFF_TYPES: dict[int, tuple[int, str]] = {
    1: (1, "B"),   # BYTE
    2: (1, "s"),   # ASCII
    3: (2, "H"),   # SHORT
    4: (4, "I"),   # LONG
    5: (8, "II"),  # RATIONAL
    11: (4, "f"),  # FLOAT
    12: (8, "d"),  # DOUBLE
    16: (8, "Q"),  # LONG8 (BigTIFF)
}


def is_lfs_pointer(path: pathlib.Path) -> bool:
    with path.open("rb") as f:
        head = f.read(64)
    return head.startswith(LFS_POINTER_PREFIX)


def _read_tag_values(
    f: Any,
    endian: str,
    tag_type: int,
    count: int,
    val_bytes: bytes,
    bigtiff: bool,
) -> list[Any]:
    if tag_type not in TIFF_TYPES:
        return []
    unit_size, fmt_char = TIFF_TYPES[tag_type]
    total_size = unit_size * count
    inline_limit = 8 if bigtiff else 4
    if total_size <= inline_limit:
        raw = val_bytes[:total_size]
    else:
        offset_fmt = f"{endian}Q" if bigtiff else f"{endian}I"
        offset = struct.unpack(offset_fmt, val_bytes[:inline_limit])[0]
        pos = f.tell()
        f.seek(offset)
        raw = f.read(total_size)
        f.seek(pos)
    if tag_type == 2:
        return [raw.decode("ascii", errors="ignore").rstrip("\x00")]
    if tag_type == 5:
        vals = struct.unpack(f"{endian}{count * 2}I", raw[: count * 8])
        return [vals[i] / vals[i + 1] if vals[i + 1] else 0.0 for i in range(0, len(vals), 2)]
    return list(struct.unpack(f"{endian}{count}{fmt_char}", raw[:total_size]))


def parse_geotiff_ifd(path: pathlib.Path) -> dict[int, list[Any]]:
    with path.open("rb") as f:
        header = f.read(8)
        if len(header) < 8:
            raise ValueError("File too short to be a valid TIFF/GeoTIFF")
        byte_order = header[:2]
        if byte_order == b"II":
            endian = "<"
        elif byte_order == b"MM":
            endian = ">"
        else:
            raise ValueError(f"Invalid TIFF byte-order mark: {byte_order!r}")

        magic = struct.unpack(f"{endian}H", header[2:4])[0]
        if magic == 42:
            bigtiff = False
            ifd_offset = struct.unpack(f"{endian}I", header[4:8])[0]
        elif magic == 43:
            bigtiff = True
            rest = f.read(8)
            if len(rest) < 8:
                raise ValueError("Truncated BigTIFF header")
            ifd_offset = struct.unpack(f"{endian}Q", rest)[0]
        else:
            raise ValueError(f"Invalid TIFF magic number: {magic} (expected 42 or 43)")

        f.seek(ifd_offset)
        if bigtiff:
            num_entries = struct.unpack(f"{endian}Q", f.read(8))[0]
        else:
            num_entries = struct.unpack(f"{endian}H", f.read(2))[0]

        tags: dict[int, list[Any]] = {}
        entry_size = 20 if bigtiff else 12
        for _ in range(num_entries):
            entry = f.read(entry_size)
            if len(entry) < entry_size:
                break
            if bigtiff:
                tag_id, tag_type, count = struct.unpack(f"{endian}HHQ", entry[:12])
                val_bytes = entry[12:20]
            else:
                tag_id, tag_type, count = struct.unpack(f"{endian}HHI", entry[:8])
                val_bytes = entry[8:12]
            tags[tag_id] = _read_tag_values(f, endian, tag_type, count, val_bytes, bigtiff)

        tags[-1] = [endian]  # Internal metadata: endianness
        return tags


def extract_epsg(geo_keys: list[Any]) -> int | None:
    if len(geo_keys) < 4:
        return None
    num_keys = int(geo_keys[3])
    for i in range(num_keys):
        base = 4 + i * 4
        if base + 3 >= len(geo_keys):
            break
        key_id = int(geo_keys[base])
        tiff_tag_location = int(geo_keys[base + 1])
        value_or_offset = int(geo_keys[base + 3])
        # GeographicTypeGeoKey (2048) or ProjectedCSTypeGeoKey (3072)
        if key_id == 2048 and tiff_tag_location == 0:
            return value_or_offset
    return None


def decode_lzw_tiff(data: bytes) -> bytes:
    """Decode TIFF 6.0 MSB-first LZW (compression=5, 9..12-bit early-change codes)."""
    if not data:
        return b""
    clear_code = 256
    eoi_code = 257
    total_bits = len(data) * 8
    bit_pos = 0

    def read_code(nbits: int) -> int:
        nonlocal bit_pos
        if bit_pos + nbits > total_bits:
            return eoi_code
        val = 0
        rem = nbits
        while rem > 0:
            byte_i = bit_pos >> 3
            bit_in_byte = bit_pos & 7
            avail = 8 - bit_in_byte
            take = rem if rem < avail else avail
            shift = avail - take
            mask = ((1 << take) - 1) << shift
            val = (val << take) | ((data[byte_i] & mask) >> shift)
            bit_pos += take
            rem -= take
        return val

    table = [bytes([i]) for i in range(256)] + [b"", b""]
    code_size = 9
    out = bytearray()
    prev: bytes | None = None

    while True:
        code = read_code(code_size)
        if code == eoi_code:
            break
        if code == clear_code:
            table = [bytes([i]) for i in range(256)] + [b"", b""]
            code_size = 9
            code = read_code(code_size)
            if code == eoi_code:
                break
            if code >= len(table):
                raise ValueError(f"Bad LZW code {code} after clear")
            entry = table[code]
            out.extend(entry)
            prev = entry
            continue
        if code < len(table):
            entry = table[code]
        elif code == len(table) and prev is not None:
            entry = prev + prev[:1]
        else:
            raise ValueError(f"Bad LZW code {code} (table len {len(table)})")
        out.extend(entry)
        if prev is not None and len(table) < 4096:
            table.append(prev + entry[:1])
            n = len(table)
            if n == 511:
                code_size = 10
            elif n == 1023:
                code_size = 11
            elif n == 2047:
                code_size = 12
        prev = entry
    return bytes(out)


def sample_elevation_minmax(
    path: pathlib.Path, tags: dict[int, list[Any]]
) -> tuple[float, float, int] | None:
    endian = str(tags.get(-1, ["<"])[0])
    width = int(tags.get(256, [0])[0])
    height = int(tags.get(257, [0])[0])
    bits = int(tags.get(258, [0])[0])
    compression = int(tags.get(259, [1])[0])
    predictor = int(tags.get(317, [1])[0])
    sample_format = int(tags.get(339, [1])[0])
    chunk_offsets = tags.get(273, []) or tags.get(324, [])
    chunk_counts = tags.get(279, []) or tags.get(325, [])
    if not width or not height or not chunk_offsets or not chunk_counts:
        return None
    if compression not in (1, 5, 8, 32946):
        return None
    if compression == 5 and predictor != 1:
        return None

    if sample_format == 3 and bits == 32:
        fmt_char, item_bytes = "f", 4
    elif sample_format == 3 and bits == 64:
        fmt_char, item_bytes = "d", 8
    elif sample_format == 2 and bits == 16:
        fmt_char, item_bytes = "h", 2
    elif sample_format == 2 and bits == 32:
        fmt_char, item_bytes = "i", 4
    elif sample_format == 1 and bits == 16:
        fmt_char, item_bytes = "H", 2
    else:
        return None

    nodata_raw = tags.get(42113, [])
    nodata: float | None = None
    if nodata_raw:
        try:
            nodata = float(str(nodata_raw[0]).strip())
        except ValueError:
            nodata = None

    min_val = math.inf
    max_val = -math.inf
    count_valid = 0
    # Sample evenly across strips/tiles so verification stays fast even on large rasters.
    step = max(1, len(chunk_offsets) // 64)
    with path.open("rb") as f:
        for idx in range(0, len(chunk_offsets), step):
            offset = int(chunk_offsets[idx])
            byte_count = int(chunk_counts[idx])
            f.seek(offset)
            chunk = f.read(byte_count)
            if compression == 5:
                chunk = decode_lzw_tiff(chunk)
            elif compression in (8, 32946):
                chunk = zlib.decompress(chunk)
            n_items = len(chunk) // item_bytes
            if n_items <= 0:
                continue
            stride = max(1, n_items // 512)
            values = struct.unpack(f"{endian}{n_items}{fmt_char}", chunk[: n_items * item_bytes])
            for v in values[::stride]:
                fv = float(v)
                if not math.isfinite(fv):
                    continue
                if nodata is not None and abs(fv - nodata) < 1e-3:
                    continue
                if fv < -500.0 or fv > 9000.0:
                    continue
                if fv < min_val:
                    min_val = fv
                if fv > max_val:
                    max_val = fv
                count_valid += 1
    if count_valid == 0:
        return None
    return (min_val, max_val, count_valid)


def verify_geotiff(path: pathlib.Path) -> list[str]:
    errors: list[str] = []
    tags = parse_geotiff_ifd(path)
    width = int(tags.get(256, [0])[0])
    height = int(tags.get(257, [0])[0])
    if width <= 0 or height <= 0:
        return [f"Invalid GeoTIFF dimensions: {width}x{height}"]

    geo_keys = tags.get(34735, [])
    epsg = extract_epsg(geo_keys)
    if epsg != 4326:
        errors.append(f"Expected EPSG:4326 in GeoKeyDirectoryTag, found: {epsg!r}")

    tie = tags.get(33922, [])
    scale = tags.get(33550, [])
    if len(tie) >= 6 and len(scale) >= 2:
        lon_min = float(tie[3])
        lat_max = float(tie[4])
        lon_max = lon_min + float(scale[0]) * width
        lat_min = lat_max - float(scale[1]) * height
        overlaps = (
            lon_min <= MALLORCA_LON_MAX
            and lon_max >= MALLORCA_LON_MIN
            and lat_min <= MALLORCA_LAT_MAX
            and lat_max >= MALLORCA_LAT_MIN
        )
        print(
            f"DEM bbox (EPSG:{epsg}): lon [{lon_min:.4f}, {lon_max:.4f}], "
            f"lat [{lat_min:.4f}, {lat_max:.4f}], size {width}x{height}"
        )
        if not overlaps:
            errors.append("GeoTIFF bounding box does not overlap Mallorca (2.2..3.6E, 39.1..40.1N)")
    else:
        errors.append("GeoTIFF is missing ModelTiepointTag (33922) or ModelPixelScaleTag (33550)")

    minmax = sample_elevation_minmax(path, tags)
    if minmax is not None:
        z_min, z_max, n_samples = minmax
        print(f"DEM elevation sample ({n_samples} pts): min={z_min:.1f} m, max={z_max:.1f} m")
        if z_min < -50.0 or z_max > 1600.0 or z_max <= 0.0:
            errors.append(
                f"Implausible Mallorca DEM elevation range: [{z_min:.1f} m, {z_max:.1f} m]"
            )
    else:
        compression = int(tags.get(259, [1])[0])
        print(f"NOTE: skipped pixel value sampling (TIFF compression={compression}).")

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate raw Mallorca OSM PBF and DEM GeoTIFF.")
    parser.add_argument("--osm", type=pathlib.Path, default=DEFAULT_OSM)
    parser.add_argument("--dem", type=pathlib.Path, default=DEFAULT_DEM)
    args = parser.parse_args()

    errors: list[str] = []

    for label, path in [("OSM PBF", args.osm), ("DEM GeoTIFF", args.dem)]:
        if not path.exists():
            errors.append(f"Missing raw {label} file: {path}")
            continue
        size = path.stat().st_size
        if size == 0:
            errors.append(f"Raw {label} file is empty: {path}")
            continue
        if is_lfs_pointer(path):
            errors.append(
                f"Raw {label} file is a Git LFS pointer, not binary data ({size} bytes): {path}. "
                "Run `git lfs pull` first."
            )
            continue
        print(f"OK: {label} present ({size / (1024 * 1024):.1f} MB): {path}")

    if args.dem.exists() and args.dem.stat().st_size > 0 and not is_lfs_pointer(args.dem):
        try:
            errors.extend(verify_geotiff(args.dem))
        except Exception as exc:  # noqa: BLE001
            errors.append(f"Failed to parse DEM GeoTIFF ({args.dem}): {exc}")

    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    print("OK: raw Mallorca map inputs verified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
