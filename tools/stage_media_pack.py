#!/usr/bin/env python3
"""Stage, verify, and document the optional KGB Agent video media pack in CI releases.

Subcommands:
  stage          Build KGB_Agent-media-pack-clips.zip from local assets/clips/*.mp4
                 using tools/package_media_pack.sh, OR fetch and SHA-256-verify a
                 pinned archive from MEDIA_PACK_URL + MEDIA_PACK_SHA256.
  release-notes  Render RELEASE_BODY.md for softprops/action-gh-release, including
                 the media-pack section ONLY when KGB_Agent-media-pack-clips.zip
                 exists in release-assets/ and is recorded in SHA256SUMS.txt.
"""

from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import urllib.parse
import urllib.request
import zipfile

REPO_ROOT = Path(__file__).resolve().parent.parent
ARCHIVE_NAME = "KGB_Agent-media-pack-clips.zip"
SHA256_HEX_RE = re.compile(r"^[0-9a-fA-F]{64}$")
SHA256_LINE_RE = re.compile(r"^([0-9a-fA-F]{64})\s+\*?(.+?)\s*$")


def sha256_file(path: Path) -> str:
    """Return lowercase SHA-256 hex digest of a file."""
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().lower()


def validate_https_url(url: str) -> str:
    """Ensure a configured remote media pack URL uses https:// with a valid host."""
    cleaned = url.strip()
    parsed = urllib.parse.urlsplit(cleaned)
    if parsed.scheme.lower() != "https" or not parsed.netloc:
        raise ValueError(f"MEDIA_PACK_URL must be an https:// URL (got: {cleaned!r})")
    if any(ch.isspace() or ord(ch) < 32 or ord(ch) == 127 for ch in cleaned):
        raise ValueError("MEDIA_PACK_URL must not contain whitespace or control characters")
    return cleaned


def validate_media_pack_zip(archive_path: Path) -> int:
    """Verify archive is a valid ZIP containing safe MP4 clip entries and return clip count."""
    if not archive_path.is_file():
        raise ValueError(f"Media pack archive not found: {archive_path}")
    mp4_count = 0
    with zipfile.ZipFile(archive_path, "r") as zf:
        for info in zf.infolist():
            name = info.filename
            if not name or "\\" in name or name.startswith("/") or ":" in name:
                raise ValueError(f"Unsafe ZIP entry path in media pack: {name!r}")
            parts = PurePosixPath(name).parts
            if ".." in parts:
                raise ValueError(f"Path traversal entry in media pack: {name!r}")
            if name.endswith("/"):
                continue
            if name.lower().endswith(".mp4"):
                if len(parts) == 1 or (len(parts) == 3 and parts[0] == "assets" and parts[1] == "clips"):
                    mp4_count += 1
    if mp4_count == 0:
        raise ValueError(f"Media pack archive contains no valid .mp4 clip entries: {archive_path}")
    return mp4_count


def _write_github_output(github_output: str | None, available: bool, archive_path: Path | None) -> None:
    if not github_output:
        return
    with Path(github_output).open("a", encoding="utf-8") as fh:
        fh.write(f"available={'true' if available else 'false'}\n")
        fh.write(f"archive_path={archive_path if (available and archive_path) else ''}\n")


def stage_media_pack(
    *,
    repo_root: Path,
    out_dir: Path,
    media_pack_url: str = "",
    media_pack_sha256: str = "",
    require: bool = False,
    github_output: str | None = None,
) -> tuple[bool, Path | None]:
    """Stage KGB_Agent-media-pack-clips.zip from local clips or a pinned remote URL."""
    clips_dir = repo_root / "assets" / "clips"
    local_mp4s = sorted(clips_dir.glob("*.mp4")) if clips_dir.is_dir() else []
    archive_path = out_dir / ARCHIVE_NAME

    if local_mp4s:
        package_script = repo_root / "tools" / "package_media_pack.sh"
        out_dir.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ["bash", str(package_script), str(out_dir)],
            cwd=str(repo_root),
            check=True,
        )
        clip_count = validate_media_pack_zip(archive_path)
        print(f"Staged local media pack ({clip_count} clips) -> {archive_path}")
        _write_github_output(github_output, True, archive_path)
        return True, archive_path

    url = media_pack_url.strip()
    expected_sha = media_pack_sha256.strip().lower()
    if url:
        valid_url = validate_https_url(url)
        if not SHA256_HEX_RE.match(expected_sha):
            raise ValueError(
                "MEDIA_PACK_SHA256 must be a 64-character hex SHA-256 digest when MEDIA_PACK_URL is set."
            )
        out_dir.mkdir(parents=True, exist_ok=True)
        tmp_path = out_dir / f"{ARCHIVE_NAME}.download.tmp"
        try:
            print(f"Fetching pinned media pack from {valid_url}...")
            with urllib.request.urlopen(valid_url, timeout=120) as resp, tmp_path.open("wb") as out_fh:
                while True:
                    chunk = resp.read(1024 * 1024)
                    if not chunk:
                        break
                    out_fh.write(chunk)
            actual_sha = sha256_file(tmp_path)
            if actual_sha != expected_sha:
                raise ValueError(
                    f"SHA-256 mismatch for {ARCHIVE_NAME}: expected {expected_sha}, got {actual_sha}"
                )
            clip_count = validate_media_pack_zip(tmp_path)
            tmp_path.replace(archive_path)
        finally:
            if tmp_path.exists():
                tmp_path.unlink()
        print(f"Verified remote media pack ({clip_count} clips, sha256={actual_sha}) -> {archive_path}")
        _write_github_output(github_output, True, archive_path)
        return True, archive_path

    if require:
        raise ValueError(
            "Media pack is required (REQUIRE_MEDIA_PACK=true), but neither local assets/clips/*.mp4 "
            "nor MEDIA_PACK_URL + MEDIA_PACK_SHA256 is configured."
        )

    print(
        "::warning::No local assets/clips/*.mp4 and no MEDIA_PACK_URL configured; "
        "skipping KGB_Agent-media-pack-clips.zip staging and omitting it from release notes."
    )
    _write_github_output(github_output, False, None)
    return False, None


def has_verified_media_pack_asset(assets_dir: Path, checksums_path: Path) -> bool:
    """Return True iff KGB_Agent-media-pack-clips.zip exists in assets_dir and in SHA256SUMS.txt."""
    archive_path = assets_dir / ARCHIVE_NAME
    if not archive_path.is_file() or not checksums_path.is_file():
        return False
    expected_digest = sha256_file(archive_path)
    for raw_line in checksums_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line:
            continue
        match = SHA256_LINE_RE.match(line)
        if not match:
            continue
        digest, fname = match.groups()
        if Path(fname).name == ARCHIVE_NAME and digest.lower() == expected_digest:
            return True
    return False


def render_release_body(tag: str, include_media_pack: bool) -> str:
    """Render GitHub Release Markdown body, guarding the media-pack section."""
    lines = [
        "## Lightweight Core Builds (~80 MB each)",
        f"- **Linux (`x86_64`)**: `KGB_Agent-{tag}-linux-x86_64.zip`",
        f"- **Windows (`x86_64`)**: `KGB_Agent-{tag}-windows-x86_64.zip` *(Authenticode-signed)*",
        f"- **macOS (`universal`)**: `KGB_Agent-{tag}-macos-universal.zip` *(Developer ID signed & Apple notarized)*",
        f"- **Package Manifests (Homebrew Cask, Winget, Flatpak)**: `KGB_Agent-{tag}-package-manifests.zip`",
        "- **Checksums**: `SHA256SUMS.txt`",
    ]
    if include_media_pack:
        lines.extend([
            "",
            f"## Optional Video Media Pack (`{ARCHIVE_NAME}`)",
            f"The 165 curated 1080p60 MP4 reference clips (~1.1 GB) are distributed separately as `{ARCHIVE_NAME}` so you only download them once across core app updates.",
            f"Download `{ARCHIVE_NAME}` below, then click **Import Media Pack (.zip)** inside KGB Agent's Theory Library video player (or extract it into your `user://` data directory so it persists across upgrades).",
        ])
    return "\n".join(lines) + "\n"


def _parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Stage media pack and generate guarded release notes.")
    sub = parser.add_subparsers(dest="command", required=True)

    stage_p = sub.add_parser("stage", help="Stage KGB_Agent-media-pack-clips.zip for release upload.")
    stage_p.add_argument("--repo-root", type=Path, default=REPO_ROOT)
    stage_p.add_argument("--out-dir", type=Path, required=True)
    stage_p.add_argument("--url", default=os.environ.get("MEDIA_PACK_URL", ""))
    stage_p.add_argument("--sha256", default=os.environ.get("MEDIA_PACK_SHA256", ""))
    stage_p.add_argument(
        "--require",
        action="store_true",
        default=os.environ.get("REQUIRE_MEDIA_PACK", "").strip().lower() == "true",
    )
    stage_p.add_argument("--github-output", default=os.environ.get("GITHUB_OUTPUT", ""))

    notes_p = sub.add_parser("release-notes", help="Render guarded GitHub Release body Markdown.")
    notes_p.add_argument("--tag", required=True)
    notes_p.add_argument("--assets-dir", type=Path, required=True)
    notes_p.add_argument("--checksums", type=Path, required=True)
    notes_p.add_argument("--output", type=Path, required=True)

    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = _parse_args(argv)
    if args.command == "stage":
        stage_media_pack(
            repo_root=args.repo_root,
            out_dir=args.out_dir,
            media_pack_url=args.url,
            media_pack_sha256=args.sha256,
            require=args.require,
            github_output=args.github_output or None,
        )
        return 0

    include_media_pack = has_verified_media_pack_asset(args.assets_dir, args.checksums)
    body = render_release_body(args.tag, include_media_pack=include_media_pack)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(body, encoding="utf-8")
    print(
        f"Generated release notes -> {args.output} "
        f"(include_media_pack={include_media_pack})"
    )
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:  # noqa: BLE001
        print(f"Error: {exc}", file=sys.stderr)
        raise SystemExit(1) from exc
