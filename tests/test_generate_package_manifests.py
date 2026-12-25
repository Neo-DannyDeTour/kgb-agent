"""Unit tests for tools/generate_package_manifests.py (stdlib only)."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

import generate_package_manifests as gpm  # noqa: E402


class TestGeneratePackageManifests(unittest.TestCase):
    LINUX_SHA = "a" * 64
    WINDOWS_SHA = "b" * 64
    MACOS_SHA = "c" * 64

    def _write_sample_checksums(self, directory: Path, tag: str = "v1.3.0") -> Path:
        path = directory / "SHA256SUMS.txt"
        path.write_text(
            f"{self.LINUX_SHA}  KGB_Agent-{tag}-linux-x86_64.zip\n"
            f"{self.WINDOWS_SHA}  KGB_Agent-{tag}-windows-x86_64.zip\n"
            f"{self.MACOS_SHA}  KGB_Agent-{tag}-macos-universal.zip\n",
            encoding="utf-8",
        )
        return path

    def test_generates_and_verifies_all_manifests(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            checksums = self._write_sample_checksums(tmp_dir, "v1.3.0")
            out_dir = tmp_dir / "manifests"

            rc = gpm.main(
                [
                    "--version",
                    "v1.3.0",
                    "--checksums",
                    str(checksums),
                    "--output-dir",
                    str(out_dir),
                ]
            )
            self.assertEqual(rc, 0)

            hb_text = (out_dir / "homebrew" / "kgb-agent.rb").read_text(encoding="utf-8")
            self.assertIn('version "1.3.0"', hb_text)
            self.assertIn(f'sha256 "{self.MACOS_SHA}"', hb_text)
            self.assertIn("KGB_Agent-v1.3.0-macos-universal.zip", hb_text)
            self.assertIn('app "KGB_Agent.app"', hb_text)
            self.assertIn('homepage "https://github.com/Neo-DannyDeTour/kgb-agent"', hb_text)

            wg_ver = (out_dir / "winget" / "NeoDannyDeTour.KGBAgent.yaml").read_text(
                encoding="utf-8"
            )
            self.assertIn("PackageVersion: 1.3.0", wg_ver)
            self.assertIn("ManifestType: version", wg_ver)

            wg_inst = (
                out_dir / "winget" / "NeoDannyDeTour.KGBAgent.installer.yaml"
            ).read_text(encoding="utf-8")
            self.assertIn(f"InstallerSha256: {self.WINDOWS_SHA.upper()}", wg_inst)
            self.assertIn("KGB_Agent-v1.3.0-windows-x86_64.zip", wg_inst)
            self.assertIn("InstallerType: zip", wg_inst)

            wg_loc = (
                out_dir / "winget" / "NeoDannyDeTour.KGBAgent.locale.en-US.yaml"
            ).read_text(encoding="utf-8")
            self.assertIn("PackageName: KGB Agent", wg_loc)
            self.assertIn("PackageUrl: https://github.com/Neo-DannyDeTour/kgb-agent", wg_loc)

            fp = (out_dir / "flatpak" / "io.github.NeoDannyDeTour.KGBAgent.yml").read_text(
                encoding="utf-8"
            )
            self.assertIn("id: io.github.NeoDannyDeTour.KGBAgent", fp)
            self.assertIn(f"sha256: {self.LINUX_SHA}", fp)
            self.assertIn("KGB_Agent-v1.3.0-linux-x86_64.zip", fp)

    def test_missing_archive_checksum_fails(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            checksums = tmp_dir / "SHA256SUMS.txt"
            checksums.write_text(
                f"{self.LINUX_SHA}  KGB_Agent-v1.3.0-linux-x86_64.zip\n",
                encoding="utf-8",
            )
            with self.assertRaises(RuntimeError):
                gpm.generate_manifests("v1.3.0", checksums, tmp_dir / "out")

    def test_invalid_version_rejected(self) -> None:
        with self.assertRaises(ValueError):
            gpm.normalize_tag_and_version("not-a-semver")


if __name__ == "__main__":
    unittest.main()
