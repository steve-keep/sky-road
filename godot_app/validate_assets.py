#!/usr/bin/env python3
"""Lightweight Godot project integrity check (no Godot binary or export templates required)."""

import argparse
import json
import pathlib
import re
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parent
RES_PATTERN = re.compile(
    r"res://([A-Za-z0-9_./-]+\.(?:png|jpg|jpeg|svg|gdshader|tres|tscn|gd|gdextension))"
)
CLASS_PATTERN = re.compile(r"^class_name\s+(\w+)", re.MULTILINE)
ALL_ROUTES = (
    "coastal_intro",
    "coll_de_soller",
    "cap_de_formentor",
    "sa_calobra",
)
REQUIRED_ROUTE_FILES = (
    "road_spline.json",
    "terrain_height.bin",
    "terrain_mask.png",
    "sector_world.json",
    "route_meta.json",
)
SKY_PANORAMA_REL = "assets/sky/mallorca_sunset_panorama.png"
MIN_SKY_PANORAMA_WIDTH = 1024


def check_sky_panorama() -> tuple[list[str], str]:
    path = ROOT / SKY_PANORAMA_REL
    if not path.exists():
        return [f"Missing {SKY_PANORAMA_REL} (run: python3 godot_app/assets/sky/generate_sunset_panorama.py)"], ""
    size_bytes = path.stat().st_size
    if size_bytes <= 0:
        return [f"Empty sky panorama file: {SKY_PANORAMA_REL}"], ""
    header = path.read_bytes()[:24]
    if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
        return [f"Invalid PNG header in {SKY_PANORAMA_REL}"], ""
    width, height = struct.unpack(">II", header[16:24])
    if width < MIN_SKY_PANORAMA_WIDTH or width != 2 * height:
        return [
            f"Invalid equirectangular dimensions in {SKY_PANORAMA_REL}: {width}x{height} "
            f"(expected 2:1 with width >= {MIN_SKY_PANORAMA_WIDTH})"
        ], ""
    return [], f"{SKY_PANORAMA_REL} ({width}x{height}, {size_bytes / 1024:.1f} KiB)"


def validate_route_meta(route_id: str, path: pathlib.Path) -> list[str]:
    errs: list[str] = []
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return [f"Invalid JSON in routes/{route_id}/route_meta.json: {exc}"]
    if not isinstance(data, dict):
        return [f"routes/{route_id}/route_meta.json must be a JSON object"]
    if data.get("id") != route_id:
        errs.append(f"routes/{route_id}/route_meta.json id mismatch: {data.get('id')!r}")
    if data.get("data_source") != "real":
        errs.append(
            f"routes/{route_id}/route_meta.json data_source must be 'real', got {data.get('data_source')!r}"
        )
    if float(data.get("distance_m", 0.0)) <= 0.0:
        errs.append(f"routes/{route_id}/route_meta.json distance_m must be > 0")
    profile = data.get("elevation_profile")
    if not isinstance(profile, list) or len(profile) < 2:
        errs.append(f"routes/{route_id}/route_meta.json elevation_profile must have >= 2 points")
    return errs


def check_routes(require_routes: bool) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    summary: list[str] = []
    for route_id in ALL_ROUTES:
        route_dir = ROOT / "routes" / route_id
        missing: list[str] = []
        for fname in REQUIRED_ROUTE_FILES:
            fpath = route_dir / fname
            if not fpath.exists() or fpath.stat().st_size == 0:
                missing.append(fname)
        if missing:
            msg = f"routes/{route_id}: missing {', '.join(missing)}"
            summary.append(msg)
            if require_routes:
                errors.append(msg + " (run: moon run map-pipeline:build-all-sectors)")
            continue
        meta_errs = validate_route_meta(route_id, route_dir / "route_meta.json")
        if meta_errs:
            if require_routes:
                errors.extend(meta_errs)
            summary.append(f"routes/{route_id}: invalid route_meta.json")
        else:
            summary.append(f"routes/{route_id}: ok ({len(REQUIRED_ROUTE_FILES)}/{len(REQUIRED_ROUTE_FILES)})")
    return errors, summary


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate Godot project assets and route bundles.")
    parser.add_argument(
        "--require-routes",
        action="store_true",
        help="Fail if any of the 4 Mallorca route artifact directories or route_meta.json files are missing/invalid.",
    )
    args = parser.parse_args()

    errors: list[str] = []
    classes: dict[str, str] = {}

    for path in sorted(ROOT.rglob("*.gd")):
        text = path.read_text(encoding="utf-8")
        rel = path.relative_to(ROOT)
        for match in CLASS_PATTERN.finditer(text):
            name = match.group(1)
            if name in classes:
                errors.append(f"Duplicate class_name '{name}' in {classes[name]} and {rel}")
            else:
                classes[name] = str(rel)
        for match in RES_PATTERN.finditer(text):
            target = ROOT / match.group(1)
            if not target.exists():
                errors.append(f"Missing res://{match.group(1)} referenced in {rel}")

    project_file = ROOT / "project.godot"
    if not project_file.exists():
        errors.append("Missing project.godot")
    else:
        for match in RES_PATTERN.finditer(project_file.read_text(encoding="utf-8")):
            target = ROOT / match.group(1)
            if not target.exists():
                errors.append(f"Missing res://{match.group(1)} referenced in project.godot")

    sky_errors, sky_summary = check_sky_panorama()
    errors.extend(sky_errors)

    route_errors, route_summary = check_routes(args.require_routes)
    errors.extend(route_errors)

    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    print(
        f"OK: verified {len(classes)} unique class_name declarations and all res:// references."
    )
    print(f"OK: verified sky panorama: {sky_summary}")
    if args.require_routes:
        print("OK: verified all 4 Mallorca route bundles: " + "; ".join(route_summary))
    else:
        print("INFO: route bundles (non-blocking): " + "; ".join(route_summary))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
