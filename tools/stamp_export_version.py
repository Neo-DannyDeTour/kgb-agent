#!/usr/bin/env python3
"""Stamp a semantic release tag into Godot project.godot and export_presets.cfg.

Updates:
- project.godot ([application]):
  - config/version="X.Y.Z"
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
    """Return (semver_version, windows_version) from a semantic tag."""
    tag = raw_tag.strip()
    match = SEMVER_RE.match(tag)
    if not match:
        raise ValueError(
            f"Invalid semantic version tag '{raw_tag}'. Expected format like 'v1.2.0' or '1.2.0'."
        )
    major, minor, patch = match.groups()
    semver = f"{major}.{minor}.{patch}"
    win_ver = f"{major}.{minor}.{patch}.0"
    return semver, win_ver


def stamp_project_godot(project_path: Path, raw_tag: str) -> str:
    """Update or insert config/version under [application] in project.godot."""
    semver, _ = parse_version(raw_tag)
    original_text = project_path.read_text(encoding="utf-8")
    lines = original_text.splitlines(keepends=True)

    current_section = ""
    found_application = False
    updated_version = False
    insert_index: int | None = None
    out_lines: list[str] = []

    for line in lines:
        sec_match = SECTION_RE.match(line.strip())
        if sec_match:
            if current_section == "application" and not updated_version:
                if insert_index is not None:
                    out_lines.insert(insert_index, f'config/version="{semver}"\n')
                else:
                    out_lines.append(f'config/version="{semver}"\n')
                updated_version = True
            current_section = sec_match.group(1)
            if current_section == "application":
                found_application = True
                insert_index = None
            out_lines.append(line)
            continue

        if current_section == "application":
            if line.startswith("config/version="):
                out_lines.append(f'config/version="{semver}"\n')
                updated_version = True
                continue
            out_lines.append(line)
            if line.startswith("config/name="):
                insert_index = len(out_lines)
            continue

        out_lines.append(line)

    if not found_application:
        raise RuntimeError(f"Missing [application] section in {project_path}")

    if not updated_version:
        if insert_index is not None:
            out_lines.insert(insert_index, f'config/version="{semver}"\n')
        else:
            if out_lines and not out_lines[-1].endswith("\n"):
                out_lines[-1] += "\n"
            out_lines.append(f'config/version="{semver}"\n')

    project_path.write_text("".join(out_lines), encoding="utf-8")
    return semver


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
        description="Stamp semantic tag version into Godot project.godot and export_presets.cfg."
    )
    parser.add_argument("version", help="Release tag or semantic version (e.g. v1.2.0)")
    parser.add_argument(
        "--config",
        default="export_presets.cfg",
        help="Path to export_presets.cfg (default: export_presets.cfg)",
    )
    parser.add_argument(
        "--project",
        default=None,
        help="Path to project.godot (default: project.godot next to --config)",
    )
    args = parser.parse_args(argv)

    cfg_path = Path(args.config)
    if not cfg_path.is_file():
        print(f"Error: {cfg_path} not found.", file=sys.stderr)
        return 1

    project_path = Path(args.project) if args.project is not None else cfg_path.parent / "project.godot"
    if not project_path.is_file():
        print(f"Error: {project_path} not found.", file=sys.stderr)
        return 1

    try:
        app_ver = stamp_project_godot(project_path, args.version)
        macos_ver, win_ver = stamp_export_presets(cfg_path, args.version)
    except (ValueError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    print(
        f"Stamped {project_path} (config/version={app_ver}) and "
        f"{cfg_path} (macOS={macos_ver}, Windows={win_ver})"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

