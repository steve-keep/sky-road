#!/usr/bin/env python3
"""Verify that every link in every Markdown file in the repository resolves.

Checks:
  1. Inline links [text](url) and <url> autolinks.
  2. Relative links resolve to an existing file (relative to the source file).
  3. Fragment anchors (#section) match a heading in the target file.
  4. Absolute http(s) links return a non-4xx/5xx status (network errors are warnings).

Exit code 1 if any hard error; warnings are printed but do not fail.
"""

from __future__ import annotations

import argparse
import re
import socket
import sys
import urllib.request
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INLINE_RE = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
AUTOLINK_RE = re.compile(r"<(https?://[^>]+)>")
HEADING_RE = re.compile(r"^#{1,6}\s+(.+?)\s*$", re.MULTILINE)


def slugify(text: str) -> str:
    text = text.strip().lower()
    # GitHub-style slug: remove non-alphanumeric except space and hyphen, spaces -> hyphen
    import unicodedata

    text = unicodedata.normalize("NFKD", text)
    text = text.encode("ascii", "ignore").decode("ascii")
    text = re.sub(r"[^\w\s-]", "", text)
    text = re.sub(r"\s+", "-", text)
    text = re.sub(r"-{2,}", "-", text)
    return text.strip("-")


def collect_markdown(root: Path) -> list[Path]:
    return sorted(p for p in root.rglob("*.md") if ".git" not in p.parts)


def extract_links(text: str) -> list[str]:
    links = INLINE_RE.findall(text)
    links.extend(AUTOLINK_RE.findall(text))
    return links


def check_local(src: Path, target: str) -> tuple[bool, str]:
    # split fragment
    path_part, _, fragment = target.partition("#")
    if not path_part:
        # same-file anchor
        resolved = src
    else:
        # percent-decode? keep simple
        resolved = (src.parent / path_part).resolve()
    if not resolved.exists():
        return False, f"missing target: {target} (resolved {resolved})"
    if fragment:
        try:
            content = resolved.read_text(encoding="utf-8")
        except Exception as exc:  # noqa: BLE001
            return False, f"cannot read target for anchor check: {exc}"
        slugs = {slugify(h) for h in HEADING_RE.findall(content)}
        if fragment not in slugs and fragment.strip() not in slugs:
            # also allow raw slug variants
            if fragment not in slugs:
                return False, f"anchor #{fragment} not found in {resolved.relative_to(ROOT)}"
    return True, ""


def check_external(url: str, timeout: int) -> tuple[bool, str]:
    try:
        req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": "solride-link-check/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            code = resp.getcode()
            if 200 <= code < 400:
                return True, ""
            return False, f"HTTP {code} for {url}"
    except urllib.error.HTTPError as exc:
        if exc.code in (405, 501):
            # retry with GET
            try:
                req = urllib.request.Request(url, method="GET", headers={"User-Agent": "solride-link-check/1.0"})
                with urllib.request.urlopen(req, timeout=timeout) as resp:
                    code = resp.getcode()
                    if 200 <= code < 400:
                        return True, ""
                    return False, f"HTTP {code} for {url}"
            except Exception as exc2:  # noqa: BLE001
                return False, f"network error for {url}: {exc2}"
        return False, f"HTTP {exc.code} for {url}"
    except Exception as exc:  # noqa: BLE001
        return None, f"network warning for {url}: {exc}"  # type: ignore[return-value]


def main() -> int:
    parser = argparse.ArgumentParser(description="Check Markdown links.")
    parser.add_argument("--root", type=Path, default=ROOT)
    parser.add_argument("--timeout", type=int, default=10)
    args = parser.parse_args()

    errors: list[str] = []
    warnings: list[str] = []
    checked = 0

    for md in collect_markdown(args.root):
        text = md.read_text(encoding="utf-8")
        for link in extract_links(text):
            link = link.strip()
            if not link:
                continue
            if link.startswith("mailto:") or link.startswith("tel:"):
                continue
            checked += 1
            if link.startswith("http://") or link.startswith("https://"):
                ok, msg = check_external(link, args.timeout)
                if ok is None:
                    warnings.append(f"{md.relative_to(ROOT)}: {msg}")
                elif ok is False:
                    errors.append(f"{md.relative_to(ROOT)}: {msg}")
            else:
                ok, msg = check_local(md, link)
                if not ok:
                    errors.append(f"{md.relative_to(ROOT)}: {msg}")

    print(f"Checked {checked} links across {len(list(collect_markdown(args.root)))} markdown files.")
    if warnings:
        print(f"\n{len(warnings)} network warning(s):")
        for w in warnings:
            print(f"  WARN: {w}")
    if errors:
        print(f"\n{len(errors)} broken link(s):")
        for e in errors:
            print(f"  ERROR: {e}", file=sys.stderr)
        return 1
    print("OK: all resolvable links verified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
PYEOF
