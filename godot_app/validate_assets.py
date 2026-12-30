#!/usr/bin/env python3
"""Lightweight Godot project integrity check (no Godot binary or export templates required)."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent
RES_PATTERN = re.compile(
    r"res://([A-Za-z0-9_./-]+\.(?:png|jpg|jpeg|svg|gdshader|tres|tscn|gd|gdextension))"
)
CLASS_PATTERN = re.compile(r"^class_name\s+(\w+)", re.MULTILINE)


def main() -> int:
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

    if errors:
        for err in errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    print(f"OK: verified {len(classes)} unique class_name declarations and all res:// references.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
