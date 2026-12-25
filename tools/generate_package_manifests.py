#!/usr/bin/env python3
"""Generate versioned Homebrew Cask, Winget, and Flatpak manifests from SHA256SUMS.txt.

Reads release archive SHA-256 hashes from SHA256SUMS.txt and writes ready-to-submit
package manager manifests:
- homebrew/kgb-agent.rb
- winget/NeoDannyDeTour.KGBAgent.yaml
- winget/NeoDannyDeTour.KGBAgent.installer.yaml
- winget/NeoDannyDeTour.KGBAgent.locale.en-US.yaml
- flatpak/io.github.NeoDannyDeTour.KGBAgent.yml
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

SEMVER_RE = re.compile(r"^v?(\d+\.\d+\.\d+)(?:[-+][0-9A-Za-z.-]+)?$")
SHA256_LINE_RE = re.compile(r"^([0-9a-fA-F]{64})\s+\*?(.+?)\s*$")


def normalize_tag_and_version(raw_version: str) -> tuple[str, str]:
    """Return (tag_with_v, semver_without_v) for a release tag."""
    cleaned = raw_version.strip()
    match = SEMVER_RE.match(cleaned)
    if not match:
        raise ValueError(
            f"Invalid semantic version '{raw_version}'. Expected format like 'v1.2.0' or '1.2.0'."
        )
    semver = match.group(1)
    tag = cleaned if cleaned.startswith("v") else f"v{cleaned}"
    return tag, semver


def parse_sha256sums(checksums_path: Path) -> dict[str, str]:
    """Parse a standard sha256sum output file into {filename: lowercase_sha256}."""
    hashes: dict[str, str] = {}
    for line_num, raw_line in enumerate(
        checksums_path.read_text(encoding="utf-8").splitlines(), start=1
    ):
        line = raw_line.strip()
        if not line:
            continue
        match = SHA256_LINE_RE.match(line)
        if not match:
            raise ValueError(f"Malformed SHA256SUMS line {line_num}: {raw_line!r}")
        digest, filename = match.groups()
        hashes[Path(filename).name] = digest.lower()
    return hashes


def render_homebrew_cask(tag: str, semver: str, repo: str, macos_sha256: str) -> str:
    """Render a Homebrew Cask formula for macOS universal builds."""
    url = (
        f"https://github.com/{repo}/releases/download/{tag}/"
        f"KGB_Agent-{tag}-macos-universal.zip"
    )
    return (
        'cask "kgb-agent" do\n'
        f'  version "{semver}"\n'
        f'  sha256 "{macos_sha256}"\n\n'
        f'  url "{url}"\n'
        '  name "KGB Agent"\n'
        '  desc "Kinematic Gameplay Base narrative and game-design workstation"\n'
        f'  homepage "https://neo-dannydetour.github.io/kgb-agent/"\n\n'
        '  app "KGB_Agent.app"\n\n'
        "  zap trash: [\n"
        '    "~/Library/Application Support/Godot/app_userdata/KGB_Agent",\n'
        "  ]\n"
        "end\n"
    )


def render_winget_manifests(
    tag: str, semver: str, repo: str, windows_sha256: str
) -> dict[str, str]:
    """Render Winget 1.6 multi-file manifests (version, installer, defaultLocale)."""
    pkg_id = "NeoDannyDeTour.KGBAgent"
    url = (
        f"https://github.com/{repo}/releases/download/{tag}/"
        f"KGB_Agent-{tag}-windows-x86_64.zip"
    )
    upper_sha = windows_sha256.upper()

    version_yaml = (
        "# yaml-language-server: $schema=https://aka.ms/winget-manifest.version.1.6.0.schema.json\n"
        f"PackageIdentifier: {pkg_id}\n"
        f"PackageVersion: {semver}\n"
        "DefaultLocale: en-US\n"
        "ManifestType: version\n"
        "ManifestVersion: 1.6.0\n"
    )

    installer_yaml = (
        "# yaml-language-server: $schema=https://aka.ms/winget-manifest.installer.1.6.0.schema.json\n"
        f"PackageIdentifier: {pkg_id}\n"
        f"PackageVersion: {semver}\n"
        "InstallerType: zip\n"
        "NestedInstallerType: portable\n"
        "NestedInstallerFiles:\n"
        "  - RelativeFilePath: KGB_Agent-windows-x86_64\\KGB_Agent.exe\n"
        "    PortableCommandAlias: kgb-agent\n"
        "Installers:\n"
        "  - Architecture: x64\n"
        f"    InstallerUrl: {url}\n"
        f"    InstallerSha256: {upper_sha}\n"
        "ManifestType: installer\n"
        "ManifestVersion: 1.6.0\n"
    )

    locale_yaml = (
        "# yaml-language-server: $schema=https://aka.ms/winget-manifest.defaultLocale.1.6.0.schema.json\n"
        f"PackageIdentifier: {pkg_id}\n"
        f"PackageVersion: {semver}\n"
        "PackageLocale: en-US\n"
        "Publisher: Neo-DannyDeTour\n"
        f"PublisherUrl: https://github.com/{repo}\n"
        f"PublisherSupportUrl: https://github.com/{repo}/issues\n"
        "PackageName: KGB Agent\n"
        "PackageUrl: https://neo-dannydetour.github.io/kgb-agent/\n"
        "License: MIT\n"
        "ShortDescription: Narrative and game-design workstation for gameplay pacing, Fountain screenwriting, and Propp Lab.\n"
        f"ReleaseNotesUrl: https://github.com/{repo}/releases/tag/{tag}\n"
        "Tags:\n"
        "  - gamedev\n"
        "  - narrative\n"
        "  - screenwriting\n"
        "  - fountain\n"
        "  - godot\n"
        "ManifestType: defaultLocale\n"
        "ManifestVersion: 1.6.0\n"
    )

    return {
        f"{pkg_id}.yaml": version_yaml,
        f"{pkg_id}.installer.yaml": installer_yaml,
        f"{pkg_id}.locale.en-US.yaml": locale_yaml,
    }


def render_flatpak_manifest(tag: str, semver: str, repo: str, linux_sha256: str) -> str:
    """Render a Flatpak manifest for Linux x86_64 core release archives."""
    app_id = "io.github.NeoDannyDeTour.KGBAgent"
    url = (
        f"https://github.com/{repo}/releases/download/{tag}/"
        f"KGB_Agent-{tag}-linux-x86_64.zip"
    )
    return (
        f"id: {app_id}\n"
        'runtime: org.freedesktop.Platform\n'
        'runtime-version: "24.08"\n'
        'sdk: org.freedesktop.Sdk\n'
        "command: kgb-agent\n"
        "finish-args:\n"
        "  - --share=ipc\n"
        "  - --socket=x11\n"
        "  - --socket=wayland\n"
        "  - --device=dri\n"
        "  - --socket=pulseaudio\n"
        "  - --share=network\n"
        "  - --filesystem=xdg-download\n"
        "modules:\n"
        "  - name: kgb-agent\n"
        "    buildsystem: simple\n"
        "    build-commands:\n"
        "      - mkdir -p /app/lib/kgb-agent /app/bin /app/share/applications /app/share/icons/hicolor/256x256/apps\n"
        "      - cp -r KGB_Agent-linux-x86_64/* /app/lib/kgb-agent/\n"
        "      - chmod +x /app/lib/kgb-agent/KGB_Agent.x86_64\n"
        '      - printf \'#!/usr/bin/env sh\\nexec /app/lib/kgb-agent/KGB_Agent.x86_64 "$@"\\n\' > /app/bin/kgb-agent\n'
        "      - chmod +x /app/bin/kgb-agent\n"
        f"      - install -Dm644 KGB_Agent-linux-x86_64/icon.png /app/share/icons/hicolor/256x256/apps/{app_id}.png\n"
        f'      - printf \'[Desktop Entry]\\nType=Application\\nName=KGB Agent\\nComment=Narrative & Game-Design Workstation (v{semver})\\nExec=kgb-agent\\nIcon={app_id}\\nCategories=Development;Game;\\nTerminal=false\\n\' > /app/share/applications/{app_id}.desktop\n'
        "    sources:\n"
        "      - type: archive\n"
        f"        url: {url}\n"
        f"        sha256: {linux_sha256}\n"
        "        strip-components: 0\n"
    )


def generate_manifests(
    raw_version: str,
    checksums_path: Path,
    output_dir: Path,
    repo: str = "Neo-DannyDeTour/kgb-agent",
) -> list[Path]:
    """Generate and verify Homebrew, Winget, and Flatpak manifests against SHA256SUMS."""
    tag, semver = normalize_tag_and_version(raw_version)
    hashes = parse_sha256sums(checksums_path)

    linux_name = f"KGB_Agent-{tag}-linux-x86_64.zip"
    windows_name = f"KGB_Agent-{tag}-windows-x86_64.zip"
    macos_name = f"KGB_Agent-{tag}-macos-universal.zip"

    missing = [name for name in (linux_name, windows_name, macos_name) if name not in hashes]
    if missing:
        raise RuntimeError(
            f"Missing expected archive checksums in {checksums_path}: {', '.join(missing)}"
        )

    linux_sha = hashes[linux_name]
    windows_sha = hashes[windows_name]
    macos_sha = hashes[macos_name]

    written: list[Path] = []

    hb_dir = output_dir / "homebrew"
    hb_dir.mkdir(parents=True, exist_ok=True)
    hb_path = hb_dir / "kgb-agent.rb"
    hb_text = render_homebrew_cask(tag, semver, repo, macos_sha)
    hb_path.write_text(hb_text, encoding="utf-8")
    written.append(hb_path)

    wg_dir = output_dir / "winget"
    wg_dir.mkdir(parents=True, exist_ok=True)
    for fname, content in render_winget_manifests(tag, semver, repo, windows_sha).items():
        wg_path = wg_dir / fname
        wg_path.write_text(content, encoding="utf-8")
        written.append(wg_path)

    fp_dir = output_dir / "flatpak"
    fp_dir.mkdir(parents=True, exist_ok=True)
    fp_path = fp_dir / "io.github.NeoDannyDeTour.KGBAgent.yml"
    fp_text = render_flatpak_manifest(tag, semver, repo, linux_sha)
    fp_path.write_text(fp_text, encoding="utf-8")
    written.append(fp_path)

    # Cross-verify written manifests match SHA256SUMS.txt exactly
    if macos_sha not in hb_path.read_text(encoding="utf-8"):
        raise RuntimeError("Homebrew Cask SHA-256 verification failed.")
    wg_installer = wg_dir / "NeoDannyDeTour.KGBAgent.installer.yaml"
    if windows_sha.upper() not in wg_installer.read_text(encoding="utf-8"):
        raise RuntimeError("Winget installer SHA-256 verification failed.")
    if linux_sha not in fp_path.read_text(encoding="utf-8"):
        raise RuntimeError("Flatpak manifest SHA-256 verification failed.")

    return written


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Generate Homebrew, Winget, and Flatpak manifests from SHA256SUMS.txt."
    )
    parser.add_argument("--version", required=True, help="Release tag (e.g. v1.2.0)")
    parser.add_argument("--checksums", required=True, help="Path to SHA256SUMS.txt")
    parser.add_argument(
        "--output-dir",
        default="release-assets/manifests",
        help="Destination directory for generated manifests",
    )
    parser.add_argument(
        "--repo",
        default="Neo-DannyDeTour/kgb-agent",
        help="GitHub repository in owner/repo format",
    )
    args = parser.parse_args(argv)

    checksums_path = Path(args.checksums)
    if not checksums_path.is_file():
        print(f"Error: checksums file '{checksums_path}' not found.", file=sys.stderr)
        return 1

    try:
        written = generate_manifests(
            args.version, checksums_path, Path(args.output_dir), args.repo
        )
    except (ValueError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1

    print(f"Generated and verified {len(written)} package manifests in {args.output_dir}:")
    for path in written:
        print(f"  - {path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
