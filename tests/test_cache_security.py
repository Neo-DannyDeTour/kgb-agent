"""Regression tests for per-user private cache directories and symlink/ownership checks."""

from __future__ import annotations

import importlib
import os
import stat
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))


def _ensure_optional_tool_deps() -> None:
    """Provide minimal stubs if optional third-party deps for build_craft_and_books are absent."""
    if "requests" not in sys.modules:
        try:
            importlib.import_module("requests")
        except ModuleNotFoundError:
            req_mod = types.ModuleType("requests")
            req_mod.RequestException = Exception
            req_mod.Session = object
            sys.modules["requests"] = req_mod

    if "bs4" not in sys.modules:
        try:
            importlib.import_module("bs4")
        except ModuleNotFoundError:
            bs4_mod = types.ModuleType("bs4")
            bs4_mod.BeautifulSoup = object
            sys.modules["bs4"] = bs4_mod

    if "PIL" not in sys.modules:
        try:
            importlib.import_module("PIL")
        except ModuleNotFoundError:
            pil_mod = types.ModuleType("PIL")
            pil_mod.Image = object
            sys.modules["PIL"] = pil_mod


_ensure_optional_tool_deps()

import build_craft_and_books as bc  # noqa: E402
import extract_clips as ec  # noqa: E402


class TestDefaultCachePaths(unittest.TestCase):
    def test_defaults_are_outside_tmp(self) -> None:
        self.assertNotEqual(ec.YT_CACHE_DIR, Path("/tmp/yt_sources"))
        self.assertNotEqual(bc.DEFAULT_GDRIVE_CACHE, Path("/tmp/gdrive_book_boulevard.html"))
        self.assertFalse(str(ec.YT_CACHE_DIR).startswith("/tmp/"))
        self.assertFalse(str(bc.DEFAULT_GDRIVE_CACHE).startswith("/tmp/"))

    def test_xdg_cache_home_and_fallback(self) -> None:
        with mock.patch.dict(os.environ, {"XDG_CACHE_HOME": "/custom/xdg"}, clear=False):
            self.assertEqual(bc.get_default_cache_dir(), Path("/custom/xdg/kgb-agent"))
            self.assertEqual(ec.get_default_yt_cache_dir(), Path("/custom/xdg/kgb-agent/yt_sources"))

        with mock.patch.dict(os.environ, {"XDG_CACHE_HOME": ""}, clear=False):
            self.assertEqual(bc.get_default_cache_dir(), Path.home() / ".cache" / "kgb-agent")
            self.assertEqual(ec.get_default_yt_cache_dir(), Path.home() / ".cache" / "kgb-agent" / "yt_sources")

        env_without_xdg = {k: v for k, v in os.environ.items() if k != "XDG_CACHE_HOME"}
        with mock.patch.dict(os.environ, env_without_xdg, clear=True):
            self.assertEqual(bc.get_default_cache_dir(), Path.home() / ".cache" / "kgb-agent")
            self.assertEqual(ec.get_default_yt_cache_dir(), Path.home() / ".cache" / "kgb-agent" / "yt_sources")

    def test_ensure_private_cache_dir_sets_0700_and_rejects_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            new_dir = base / "nested" / "kgb-agent"
            bc.ensure_private_cache_dir(new_dir)
            self.assertEqual(stat.S_IMODE(os.lstat(new_dir).st_mode), 0o700)

            # Existing overly permissive directory should be tightened to 0700.
            existing = base / "yt_sources"
            existing.mkdir(mode=0o755)
            os.chmod(existing, 0o755)
            ec.ensure_private_cache_dir(existing)
            self.assertEqual(stat.S_IMODE(os.lstat(existing).st_mode), 0o700)

            # Symlink cache directory must be refused.
            target = base / "real_dir"
            target.mkdir()
            link_dir = base / "symlink_dir"
            link_dir.symlink_to(target)
            with self.assertRaises(ValueError):
                bc.ensure_private_cache_dir(link_dir)
            with self.assertRaises(ValueError):
                ec.ensure_private_cache_dir(link_dir)


class TestBuildCraftGdriveCacheSecurity(unittest.TestCase):
    def test_load_gdrive_html_refuses_live_and_dangling_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            secret = base / "secret.html"
            secret.write_text("SECRET" * 500, encoding="utf-8")

            live_link = base / "gdrive_cache.html"
            live_link.symlink_to(secret)
            with mock.patch.object(bc.subprocess, "run") as mock_run:
                with self.assertRaises(ValueError):
                    bc.load_gdrive_html("doc123", live_link)
                mock_run.assert_not_called()

            dangling_link = base / "dangling_cache.html"
            dangling_link.symlink_to(base / "does_not_exist.html")
            with mock.patch.object(bc.subprocess, "run") as mock_run:
                with self.assertRaises(ValueError):
                    bc.load_gdrive_html("doc123", dangling_link)
                mock_run.assert_not_called()

    def test_load_gdrive_html_refuses_foreign_owned_file(self) -> None:
        if not hasattr(os, "getuid"):
            self.skipTest("os.getuid unavailable on this platform")
        with tempfile.TemporaryDirectory() as tmp:
            cache_file = Path(tmp) / "cache.html"
            cache_file.write_text("<html>" + ("a" * 1500) + "</html>", encoding="utf-8")
            fake_uid = os.getuid() + 1
            with mock.patch.object(bc.os, "getuid", return_value=fake_uid):
                with self.assertRaises(PermissionError):
                    bc.load_gdrive_html("doc123", cache_file)

    def test_load_gdrive_html_reads_valid_cached_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache_file = Path(tmp) / "cache.html"
            expected = "<html>" + ("x" * 1200) + "</html>"
            cache_file.write_text(expected, encoding="utf-8")
            with mock.patch.object(bc.subprocess, "run") as mock_run:
                content = bc.load_gdrive_html("doc123", cache_file)
                self.assertEqual(content, expected)
                mock_run.assert_not_called()

    def test_load_gdrive_html_exports_atomically_via_private_temp_dir(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "private_cache"
            cache_file = cache_dir / "gdrive_book_boulevard.html"
            exported_html = "<html><body>exported content</body></html>"
            recorded_paths: list[Path] = []

            def fake_run(cmd: list[str], **_kwargs: object) -> mock.Mock:
                export_target = Path(cmd[4])
                recorded_paths.append(export_target)
                export_target.write_text(exported_html, encoding="utf-8")
                res = mock.Mock()
                res.returncode = 0
                res.stderr = ""
                return res

            with mock.patch.object(bc.subprocess, "run", side_effect=fake_run):
                content = bc.load_gdrive_html("doc123", cache_file)

            self.assertEqual(content, exported_html)
            self.assertEqual(len(recorded_paths), 1)
            self.assertNotEqual(recorded_paths[0], cache_file)
            self.assertEqual(recorded_paths[0].parent.parent, cache_dir)
            self.assertTrue(cache_file.is_file())
            self.assertFalse(cache_file.is_symlink())
            self.assertEqual(stat.S_IMODE(os.lstat(cache_dir).st_mode), 0o700)

    def test_load_gdrive_html_non_posix_without_getuid_still_rejects_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            real_file = base / "real.html"
            expected = "<html>" + ("z" * 1200) + "</html>"
            real_file.write_text(expected, encoding="utf-8")
            link_file = base / "link.html"
            link_file.symlink_to(real_file)

            fake_os = types.SimpleNamespace(
                lstat=os.lstat,
                fstat=os.fstat,
                open=os.open,
                fdopen=os.fdopen,
                close=os.close,
                O_RDONLY=os.O_RDONLY,
                O_NOFOLLOW=getattr(os, "O_NOFOLLOW", 0),
                chmod=os.chmod,
                replace=os.replace,
                environ=os.environ,
            )
            with mock.patch.object(bc, "os", fake_os):
                with self.assertRaises(ValueError):
                    bc.load_gdrive_html("doc123", link_file)
                self.assertEqual(bc.load_gdrive_html("doc123", real_file), expected)


class TestExtractClipsCacheSecurity(unittest.TestCase):
    def test_get_cached_video_rejects_symlinks_dirs_and_foreign_owners(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "yt_sources"
            cache_dir.mkdir(mode=0o700)
            outside = Path(tmp) / "outside.mp4"
            outside.write_bytes(b"fake video data")

            # Live symlink rejected
            symlink_vid = cache_dir / "hJyGL1rCe3w.mp4"
            symlink_vid.symlink_to(outside)
            self.assertIsNone(ec.get_cached_video("hJyGL1rCe3w", cache_dir))

            # Dangling symlink rejected
            dangling_vid = cache_dir / "dangling123.mp4"
            dangling_vid.symlink_to(Path(tmp) / "missing.mp4")
            self.assertIsNone(ec.get_cached_video("dangling123", cache_dir))

            # Directory with .mp4 name rejected
            dir_vid = cache_dir / "dirvideo123.mp4"
            dir_vid.mkdir()
            self.assertIsNone(ec.get_cached_video("dirvideo123", cache_dir))

            # Regular user-owned file accepted
            valid_vid = cache_dir / "validvid123.mp4"
            valid_vid.write_bytes(b"valid mp4 bytes")
            self.assertEqual(ec.get_cached_video("validvid123", cache_dir), valid_vid)

            # Foreign-owned file rejected
            if hasattr(os, "getuid"):
                fake_uid = os.getuid() + 1
                with mock.patch.object(ec.os, "getuid", return_value=fake_uid):
                    self.assertIsNone(ec.get_cached_video("validvid123", cache_dir))

            # Symlinked cache directory itself rejected
            link_cache_dir = Path(tmp) / "link_yt_sources"
            link_cache_dir.symlink_to(cache_dir)
            self.assertIsNone(ec.get_cached_video("validvid123", link_cache_dir))

    def test_get_cached_video_non_posix_without_getuid_still_rejects_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "yt_sources"
            cache_dir.mkdir(mode=0o700)
            real_vid = cache_dir / "real1234567.mp4"
            real_vid.write_bytes(b"mp4")
            link_vid = cache_dir / "link1234567.mp4"
            link_vid.symlink_to(real_vid)

            fake_os = types.SimpleNamespace(lstat=os.lstat, environ=os.environ)
            with mock.patch.object(ec, "os", fake_os):
                self.assertIsNone(ec.get_cached_video("link1234567", cache_dir))
                self.assertEqual(ec.get_cached_video("real1234567", cache_dir), real_vid)

    def test_build_clip_plan_and_process_one_clip_ignore_symlink_cache_entries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            cache_dir = base / "yt_sources"
            cache_dir.mkdir(mode=0o700)
            clips_dir = base / "clips"
            clips_dir.mkdir(mode=0o700)
            tmp_sec_dir = base / "tmp_sections"
            tmp_sec_dir.mkdir(mode=0o700)

            outside = base / "planted.mp4"
            outside.write_bytes(b"planted")
            symlink_vid = cache_dir / "hJyGL1rCe3w.mp4"
            symlink_vid.symlink_to(outside)

            # build_clip_plan should not treat symlinked video as priority-2 cached
            beats = [
                {
                    "id": 99,
                    "title_en": "Test Beat",
                    "game_references": [
                        {"game": "Game Symlink", "url": "https://www.youtube.com/watch?v=hJyGL1rCe3w", "time_sec": 10},
                        {"game": "Game Curated", "url": "https://www.youtube.com/watch?v=ZX-03yBcm3k", "time_sec": 20},
                    ],
                }
            ]
            plan = ec.build_clip_plan(beats, {}, yt_cache_dir=cache_dir)
            # ZX-03yBcm3k has priority 3, whereas symlinked hJyGL1rCe3w must fall back to priority 4
            self.assertEqual(plan[99][0]["vid"], "ZX-03yBcm3k")

            # process_one_clip must NOT pass the symlinked file to encode_clip
            job = {
                "beat_id": 5,
                "filename": "beat_05.mp4",
                "vid": "hJyGL1rCe3w",
                "game": "The Last of Us Part II",
                "ts": 116,
                "dur": 8,
                "caption": "test",
                "splice": None,
            }
            fake_probe = {"width": 1920, "height": 1080, "fps": 30.0, "has_audio": True, "duration": 8.0}
            with (
                mock.patch.object(ec, "CLIPS_DIR", clips_dir),
                mock.patch.object(ec, "TMP_SECTIONS_DIR", tmp_sec_dir),
                mock.patch.object(ec, "download_section_to_temp") as mock_dl,
                mock.patch.object(ec, "encode_clip") as mock_encode,
                mock.patch.object(ec, "probe_clip", return_value=fake_probe),
            ):
                ec.process_one_clip(job, {}, force=True, yt_cache_dir=cache_dir)
                mock_dl.assert_called_once()
                mock_encode.assert_called_once()
                encoded_src = mock_encode.call_args.args[0]
                self.assertNotEqual(encoded_src, symlink_vid)


if __name__ == "__main__":
    unittest.main()
