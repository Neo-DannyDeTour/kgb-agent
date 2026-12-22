#!/usr/bin/env python3
"""Stamp a semantic release tag into Godot export_presets.cfg.

Updates:
- Windows Desktop ([preset.1.options]):
  - application/file_version="X.Y.Z.0"
  - application/product_version="X.Y.Z.0"
- macOS ([preset.2.options]):
  - application/short_version="X.Y.Z"
  - application/version="X.Y.Z"

Also verifies that assets/clips/* remains excluded in all desktop presets.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

SEMVER_RE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)(?:[-+][0-9A-Za-z.-]+)?$")
SECTION_RE = re.compile(r"^\[([^\]]+)\]\s*$")


def parse_version(raw_tag: str) -> tuple[str, str]:
    """Return (macos_version, windows_version) from a semantic tag."""
    tag = raw_tag.strip()
    match = SEMVER_RE.match(tag)
    if not match:
        raise ValueError(
            f"Invalid semantic version tag '{raw_tag}'. Expected format like 'v1.2.0' or '1.2.0'."
        )
    major, minor, patch = match.groups()
    macos_ver = f"{major}.{minor}.{patch}"
    win_ver = f"{major}.{minor}.{patch}.0"
    return macos_ver, win_ver


def stamp_export_presets(cfg_path: Path, raw_tag: str) -> tuple[str, str]:
    """Update version metadata in export_presets.cfg and validate clip exclusions."""
    macos_ver, win_ver = parse_version(raw_tag)
    original_text = cfg_path.read_text(encoding="utf-8")
    lines = original_text.splitlines(keepends=True)

    current_section = ""
    updated_keys: set[tuple[str, str]] = set()
    excluded_presets: set[str] = set()
    out_lines: list[str] = []

    for line in lines:
        sec_match = SECTION_RE.match(line.strip())
        if sec_match:
            current_section = sec_match.group(1)
            out_lines.append(line)
            continue

        if current_section in {"preset.0", "preset.1", "preset.2"}:
            if line.startswith("exclude_filter=") and "assets/clips/*" in line:
                excluded_presets.add(current_section)

        if current_section == "preset.1.options":
            if line.startswith("application/file_version="):
                out_lines.append(f'application/file_version="{win_ver}"\n')
                updated_keys.add((current_section, "application/file_version"))
                continue
            if line.startswith("application/product_version="):
                out_lines.append(f'application/product_version="{win_ver}"\n')
                updated_keys.add((current_section, "application/product_version"))
                continue
        elif current_section == "preset.2.options":
            if line.startswith("application/short_version="):
                out_lines.append(f'application/short_version="{macos_ver}"\n')
                updated_keys.add((current_section, "application/short_version"))
                continue
            if line.startswith("application/version="):
                out_lines.append(f'application/version="{macos_ver}"\n')
                updated_keys.add((current_section, "application/version"))
                continue

        out_lines.append(line)

    expected_keys = {
        ("preset.1.options", "application/file_version"),
        ("preset.1.options", "application/product_version"),
        ("preset.2.options", "application/short_version"),
        ("preset.2.options", "application/version"),
    }
    missing_keys = expected_keys - updated_keys
    if missing_keys:
        raise RuntimeError(f"Missing expected version fields in {cfg_path}: {sorted(missing_keys)}")

    expected_presets = {"preset.0", "preset.1", "preset.2"}
    missing_exclusions = expected_presets - excluded_presets
    if missing_exclusions:
        raise RuntimeError(
            f"Expected 'assets/clips/*' in exclude_filter for presets {sorted(missing_exclusions)}"
        )

    cfg_path.write_text("".join(out_lines), encoding="utf-8")
    return macos_ver, win_ver


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Stamp semantic tag version into Godot export_presets.cfg."
    )
    parser.add_argument("version", help="Release tag or semantic version (e.g. v1.2.0)")
    parser.add_argument(
        "--config",
        default="export_presets.cfg",
        help="Path to export_presets.cfg (default: export_presets.cfg)",
    )
    args = parser.parse_args(argv)

    cfg_path = Path(args.config)
    if not cfg_path.is_file():
        print(f"Error: {cfg_path} not found.", file=sys.stderr)
        return 1

    try:
        macos_ver, win_ver = stamp_export_presets(cfg_path, args.version)
    except (ValueError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    print(f"Stamped {cfg_path}: macOS={macos_ver}, Windows={win_ver}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
