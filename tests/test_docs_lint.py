"""Unit tests for tools/lint_docs.py and repository documentation drift checks."""

from __future__ import annotations

from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import lint_docs  # noqa: E402


class TestDocsLint(unittest.TestCase):
    def test_repo_docs_pass_lint(self) -> None:
        result = lint_docs.lint_docs(
            readme_path=REPO_ROOT / "README.md",
            docs_html_path=REPO_ROOT / "docs" / "index.html",
            media_dir=REPO_ROOT / "docs" / "media",
            exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
            data_dir=REPO_ROOT / "data",
            secret_store_gd=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
        )
        self.assertTrue(result.ok, msg="\n".join(result.errors))
        self.assertEqual(len(result.exporters), 5)
        self.assertEqual(len(result.breakdowns), 8)
        self.assertEqual(len(result.env_vars), 4)
        self.assertGreater(result.media_checked, 0)

    def test_cli_exits_zero_on_repo(self) -> None:
        proc = subprocess.run(
            [sys.executable, str(TOOLS_DIR / "lint_docs.py")],
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(proc.returncode, 0, msg=proc.stderr)
        self.assertIn("Documentation lint passed", proc.stdout)

    def test_fails_on_hardcoded_release_badge(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_readme = Path(tmp) / "README.md"
            original = (REPO_ROOT / "README.md").read_text(encoding="utf-8")
            tmp_readme.write_text(
                "[![Release](https://img.shields.io/badge/release-v1.2.0-4D8BFF?style=flat-square)]\n"
                + original,
                encoding="utf-8",
            )
            result = lint_docs.lint_docs(
                readme_path=tmp_readme,
                docs_html_path=REPO_ROOT / "docs" / "index.html",
                media_dir=REPO_ROOT / "docs" / "media",
                exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
                data_dir=REPO_ROOT / "data",
                secret_store_gd=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
            )
            self.assertFalse(result.ok)
            self.assertTrue(any("hardcoded release version badge" in e for e in result.errors))

    def test_fails_on_disabled_url_and_unpublished_channel(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_readme = Path(tmp) / "README.md"
            tmp_html = Path(tmp) / "index.html"
            tmp_readme.write_text(
                (REPO_ROOT / "README.md").read_text(encoding="utf-8")
                + "\nhttps://neo-dannydetour.github.io/kgb-agent/\n",
                encoding="utf-8",
            )
            tmp_html.write_text(
                (REPO_ROOT / "docs" / "index.html").read_text(encoding="utf-8")
                + '\n<a href="https://github.com/Neo-DannyDeTour/kgb-agent/discussions">Discussions</a>\n'
                + "<pre>brew install --cask kgb-agent</pre>\n",
                encoding="utf-8",
            )
            result = lint_docs.lint_docs(
                readme_path=tmp_readme,
                docs_html_path=tmp_html,
                media_dir=REPO_ROOT / "docs" / "media",
                exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
                data_dir=REPO_ROOT / "data",
                secret_store_gd=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
            )
            self.assertFalse(result.ok)
            self.assertTrue(any("neo-dannydetour.github.io" in e for e in result.errors))
            self.assertTrue(any("discussions" in e for e in result.errors))
            self.assertTrue(any("brew install --cask kgb-agent" in e for e in result.errors))

    def test_fails_on_missing_media_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_readme = Path(tmp) / "README.md"
            tmp_readme.write_text(
                (REPO_ROOT / "README.md").read_text(encoding="utf-8")
                + "\n![Missing](docs/media/does-not-exist.png)\n",
                encoding="utf-8",
            )
            result = lint_docs.lint_docs(
                readme_path=tmp_readme,
                docs_html_path=REPO_ROOT / "docs" / "index.html",
                media_dir=REPO_ROOT / "docs" / "media",
                exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
                data_dir=REPO_ROOT / "data",
                secret_store_gd=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
            )
            self.assertFalse(result.ok)
            self.assertTrue(any("does-not-exist.png" in e for e in result.errors))

    def test_fails_on_missing_exporter_name(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_readme = Path(tmp) / "README.md"
            original = (REPO_ROOT / "README.md").read_text(encoding="utf-8")
            stripped = original.replace("Yarn Spinner", "Other").replace(".yarn", ".other")
            tmp_readme.write_text(stripped, encoding="utf-8")
            result = lint_docs.lint_docs(
                readme_path=tmp_readme,
                docs_html_path=REPO_ROOT / "docs" / "index.html",
                media_dir=REPO_ROOT / "docs" / "media",
                exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
                data_dir=REPO_ROOT / "data",
                secret_store_gd=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
            )
            self.assertFalse(result.ok)
            self.assertTrue(any(".yarn" in e for e in result.errors))
            self.assertTrue(any("Yarn Spinner" in e for e in result.errors))

    def test_fails_on_undocumented_new_breakdown_and_env_var(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_dir = Path(tmp)
            tmp_data = tmp_dir / "data"
            tmp_data.mkdir()
            for bd in (REPO_ROOT / "data").glob("*_breakdown.json"):
                shutil.copy2(bd, tmp_data / bd.name)
            (tmp_data / "portal_breakdown.json").write_text(
                '{"video_id": "portal", "title": "Portal — Full Breakdown", "entries": []}\n',
                encoding="utf-8",
            )
            tmp_secret = tmp_dir / "secret_store.gd"
            tmp_secret.write_text(
                (REPO_ROOT / "scripts" / "data" / "secret_store.gd")
                .read_text(encoding="utf-8")
                .replace(
                    '"custom": "CUSTOM_AI_API_KEY"',
                    '"custom": "CUSTOM_AI_API_KEY",\n\t"mistral": "MISTRAL_API_KEY"',
                ),
                encoding="utf-8",
            )
            result = lint_docs.lint_docs(
                readme_path=REPO_ROOT / "README.md",
                docs_html_path=REPO_ROOT / "docs" / "index.html",
                media_dir=REPO_ROOT / "docs" / "media",
                exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
                data_dir=tmp_data,
                secret_store_gd=tmp_secret,
            )
            self.assertFalse(result.ok)
            self.assertTrue(any("Portal" in e for e in result.errors))
            self.assertTrue(any("MISTRAL_API_KEY" in e for e in result.errors))

    def test_fails_on_banned_urls_in_scripts_templates_and_manifest_generator(self) -> None:
        cases = [
            (
                Path("scripts") / "ui" / "about_dialog.gd",
                'const DOCS_URL: String = "https://neo-dannydetour.github.io/kgb-agent/"\n',
                "neo-dannydetour.github.io",
            ),
            (
                Path(".github") / "ISSUE_TEMPLATE" / "config.yml",
                "contact_links:\n  - url: https://github.com/Neo-DannyDeTour/kgb-agent/discussions\n",
                "discussions",
            ),
            (
                Path("tools") / "generate_package_manifests.py",
                'homepage = "https://neo-dannydetour.github.io/kgb-agent/"\n',
                "neo-dannydetour.github.io",
            ),
        ]
        for rel_path, bad_content, expected_token in cases:
            with self.subTest(target=rel_path.as_posix()):
                with tempfile.TemporaryDirectory() as tmp:
                    tmp_root = Path(tmp)
                    (tmp_root / "scripts" / "ui").mkdir(parents=True)
                    (tmp_root / ".github" / "ISSUE_TEMPLATE").mkdir(parents=True)
                    (tmp_root / "tools").mkdir(parents=True)
                    (tmp_root / "scripts" / "ui" / "about_dialog.gd").write_text(
                        'const DOCS_URL: String = "https://github.com/Neo-DannyDeTour/kgb-agent#readme"\n',
                        encoding="utf-8",
                    )
                    (tmp_root / ".github" / "ISSUE_TEMPLATE" / "config.yml").write_text(
                        "blank_issues_enabled: false\n",
                        encoding="utf-8",
                    )
                    (tmp_root / "tools" / "generate_package_manifests.py").write_text(
                        'homepage = "https://github.com/Neo-DannyDeTour/kgb-agent"\n',
                        encoding="utf-8",
                    )
                    (tmp_root / rel_path).write_text(bad_content, encoding="utf-8")

                    result = lint_docs.lint_docs(
                        readme_path=REPO_ROOT / "README.md",
                        docs_html_path=REPO_ROOT / "docs" / "index.html",
                        media_dir=REPO_ROOT / "docs" / "media",
                        exporters_gd=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
                        data_dir=REPO_ROOT / "data",
                        secret_store_gd=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
                        repo_root=tmp_root,
                    )
                    self.assertFalse(result.ok)
                    self.assertTrue(
                        any(rel_path.as_posix() in e and expected_token in e for e in result.errors),
                        msg=f"Expected error for {rel_path.as_posix()} containing {expected_token!r}, got: {result.errors}",
                    )

    def test_excludes_linter_and_linter_tests_from_banned_scan(self) -> None:
        files_checked, errors = lint_docs.scan_banned_patterns(
            [
                REPO_ROOT / "tools" / "lint_docs.py",
                REPO_ROOT / "tests" / "test_docs_lint.py",
            ],
            REPO_ROOT,
        )
        self.assertEqual(files_checked, 0)
        self.assertEqual(errors, [])


if __name__ == "__main__":
    unittest.main()
