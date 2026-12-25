"""Unit tests for tools/lint_localization.py and repository EN/RU localization integrity."""

from __future__ import annotations

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import lint_localization  # noqa: E402


class TestLocalizationLint(unittest.TestCase):
    def test_repo_localization_tables_pass_lint(self) -> None:
        loc_path = REPO_ROOT / "scripts" / "ui" / "loc.gd"
        loc_v2_path = REPO_ROOT / "scripts" / "ui" / "loc_v2.gd"

        result = lint_localization.lint_localization_files(loc_path, loc_v2_path)
        self.assertTrue(result.ok, msg="\n".join(result.errors))
        self.assertGreater(len(result.loc_table.entries), 100)
        self.assertGreater(len(result.loc_v2_table.entries), 100)

        # Verify custom_title_lbl is no longer shadowed in Loc.STRINGS.
        self.assertNotIn("custom_title_lbl", result.loc_table.entries)
        self.assertIn("custom_title_lbl", result.loc_v2_table.entries)

        # Verify newly extracted EN/RU keys exist with non-empty values.
        expected_new_keys = [
            "script_credit_ph",
            "script_custom_title_ph",
            "script_tp_title_lbl",
            "script_tp_date_lbl",
            "script_stop_ai_btn",
            "script_chapter_fmt",
            "script_coord_badge_fmt",
            "script_outline_hdr",
            "ref_image_dialog_title",
            "ref_image_dialog_ok",
            "ref_media_dialog_title",
            "ref_media_dialog_ok",
            "ref_all_chapters_tip",
            "ref_media_empty",
            "ref_badge_aud",
            "ref_badge_vid",
            "ref_media_note_ph",
            "ref_loading",
            "import_dialog_title",
        ]
        for key in expected_new_keys:
            with self.subTest(key=key):
                self.assertIn(key, result.loc_v2_table.entries)
                entry = result.loc_v2_table.entries[key]
                self.assertTrue(entry["en"].strip())
                self.assertTrue(entry["ru"].strip())

    def test_cli_exits_zero_on_repo(self) -> None:
        proc = subprocess.run(
            [sys.executable, str(TOOLS_DIR / "lint_localization.py")],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, msg=proc.stderr)
        self.assertIn("Localization lint passed", proc.stdout)

    def test_fails_on_cross_table_duplicate_key(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            loc_gd = tmp_dir / "loc.gd"
            loc_v2_gd = tmp_dir / "loc_v2.gd"
            loc_gd.write_text(
                'const STRINGS: Dictionary = {\n'
                '\t"shared_key": {"en": "Hello", "ru": "Привет"},\n'
                '}\n',
                encoding="utf-8",
            )
            loc_v2_gd.write_text(
                'const STRINGS_V2: Dictionary = {\n'
                '\t"shared_key": {"en": "Hi", "ru": "Здравствуй"},\n'
                '}\n',
                encoding="utf-8",
            )
            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "lint_localization.py"),
                    "--loc",
                    str(loc_gd),
                    "--loc-v2",
                    str(loc_v2_gd),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("shared_key", proc.stderr)

    def test_fails_on_intra_table_duplicate_key(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            loc_gd = tmp_dir / "loc.gd"
            loc_v2_gd = tmp_dir / "loc_v2.gd"
            loc_gd.write_text(
                'const STRINGS: Dictionary = {\n'
                '\t"dup_key": {"en": "One", "ru": "Один"},\n'
                '\t"dup_key": {"en": "Two", "ru": "Два"},\n'
                '}\n',
                encoding="utf-8",
            )
            loc_v2_gd.write_text(
                'const STRINGS_V2: Dictionary = {\n'
                '\t"other_key": {"en": "Ok", "ru": "Ок"},\n'
                '}\n',
                encoding="utf-8",
            )
            result = lint_localization.lint_localization_files(loc_gd, loc_v2_gd)
            self.assertFalse(result.ok)
            self.assertTrue(any("dup_key" in e for e in result.errors))

    def test_fails_on_missing_or_empty_ru_or_en(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            loc_gd = tmp_dir / "loc.gd"
            loc_v2_gd = tmp_dir / "loc_v2.gd"
            loc_gd.write_text(
                'const STRINGS: Dictionary = {\n'
                '\t"missing_ru": {"en": "Only English"},\n'
                '\t"empty_en": {"en": "   ", "ru": "Только русский"},\n'
                '}\n',
                encoding="utf-8",
            )
            loc_v2_gd.write_text(
                'const STRINGS_V2: Dictionary = {\n'
                '\t"empty_ru": {"en": "Valid", "ru": ""},\n'
                '}\n',
                encoding="utf-8",
            )
            proc = subprocess.run(
                [
                    sys.executable,
                    str(TOOLS_DIR / "lint_localization.py"),
                    "--loc",
                    str(loc_gd),
                    "--loc-v2",
                    str(loc_v2_gd),
                ],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn("missing_ru", proc.stderr)
            self.assertIn("empty_en", proc.stderr)
            self.assertIn("empty_ru", proc.stderr)

    def test_parses_multiline_concatenated_strings(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            loc_gd = tmp_dir / "loc.gd"
            loc_v2_gd = tmp_dir / "loc_v2.gd"
            loc_gd.write_text(
                'const STRINGS: Dictionary = {\n'
                '\t"paren_concat": {\n'
                '\t\t"en": (\n'
                '\t\t\t"Line 1\\n"\n'
                '\t\t\t+ "Line 2"\n'
                '\t\t),\n'
                '\t\t"ru": "Строка 1\\n"\n'
                '\t\t+ "Строка 2",\n'
                '\t},\n'
                '}\n',
                encoding="utf-8",
            )
            loc_v2_gd.write_text(
                'const STRINGS_V2: Dictionary = {}\n',
                encoding="utf-8",
            )
            result = lint_localization.lint_localization_files(loc_gd, loc_v2_gd)
            self.assertTrue(result.ok, msg="\n".join(result.errors))
            self.assertEqual(
                result.loc_table.entries["paren_concat"]["en"], "Line 1\nLine 2"
            )
            self.assertEqual(
                result.loc_table.entries["paren_concat"]["ru"], "Строка 1\nСтрока 2"
            )


if __name__ == "__main__":
    unittest.main()
