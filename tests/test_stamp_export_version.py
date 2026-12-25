"""Unit tests for tools/stamp_export_version.py."""

from __future__ import annotations

import shutil
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

import stamp_export_version as sev  # noqa: E402


class TestStampExportVersion(unittest.TestCase):
    def test_parse_version_variants(self) -> None:
        self.assertEqual(sev.parse_version("v1.2.3"), ("1.2.3", "1.2.3.0"))
        self.assertEqual(sev.parse_version("2.10.0"), ("2.10.0", "2.10.0.0"))
        self.assertEqual(sev.parse_version("v1.3.0-rc.1"), ("1.3.0", "1.3.0.0"))
        with self.assertRaises(ValueError):
            sev.parse_version("release-1.2")

    def test_stamp_project_godot_updates_existing_key(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proj = Path(tmp) / "project.godot"
            proj.write_text(
                '[application]\n\nconfig/name="KGB_Agent"\nconfig/version="1.0.0"\n'
                'run/main_scene="res://scenes/main.tscn"\n\n[autoload]\n',
                encoding="utf-8",
            )
            ver = sev.stamp_project_godot(proj, "v1.4.2")
            self.assertEqual(ver, "1.4.2")
            text = proj.read_text(encoding="utf-8")
            self.assertIn('config/version="1.4.2"\n', text)
            self.assertNotIn('config/version="1.0.0"', text)

    def test_stamp_project_godot_inserts_missing_key(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proj = Path(tmp) / "project.godot"
            proj.write_text(
                '[application]\n\nconfig/name="KGB_Agent"\n'
                'run/main_scene="res://scenes/main.tscn"\n\n[autoload]\n',
                encoding="utf-8",
            )
            ver = sev.stamp_project_godot(proj, "v1.2.0")
            self.assertEqual(ver, "1.2.0")
            lines = proj.read_text(encoding="utf-8").splitlines()
            name_idx = lines.index('config/name="KGB_Agent"')
            self.assertEqual(lines[name_idx + 1], 'config/version="1.2.0"')

    def test_stamp_project_godot_missing_application_section_raises(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            proj = Path(tmp) / "project.godot"
            proj.write_text("[autoload]\nEvents=\"*res://events.gd\"\n", encoding="utf-8")
            with self.assertRaises(RuntimeError):
                sev.stamp_project_godot(proj, "v1.2.0")

    def test_cli_stamps_both_project_and_export_presets(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            proj_copy = tmp_dir / "project.godot"
            cfg_copy = tmp_dir / "export_presets.cfg"
            shutil.copyfile(REPO_ROOT / "project.godot", proj_copy)
            shutil.copyfile(REPO_ROOT / "export_presets.cfg", cfg_copy)

            rc = sev.main(["v2.5.1", "--config", str(cfg_copy)])
            self.assertEqual(rc, 0)

            proj_text = proj_copy.read_text(encoding="utf-8")
            cfg_text = cfg_copy.read_text(encoding="utf-8")
            self.assertIn('config/version="2.5.1"', proj_text)
            self.assertIn('application/file_version="2.5.1.0"', cfg_text)
            self.assertIn('application/product_version="2.5.1.0"', cfg_text)
            self.assertIn('application/short_version="2.5.1"', cfg_text)
            self.assertIn('application/version="2.5.1"', cfg_text)


if __name__ == "__main__":
    unittest.main()
