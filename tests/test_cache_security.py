"""Regression tests for per-user private cache directories and symlink/ownership checks."""

from __future__ import annotations

import hashlib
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
import fetch_propp_tales as fpt  # noqa: E402


class TestDefaultCachePaths(unittest.TestCase):
    def test_defaults_are_outside_tmp(self) -> None:
        self.assertNotEqual(ec.YT_CACHE_DIR, Path("/tmp/yt_sources"))
        self.assertNotEqual(bc.DEFAULT_GDRIVE_CACHE, Path("/tmp/gdrive_book_boulevard.html"))
        self.assertNotEqual(fpt.DEFAULT_CACHE_DIR, Path("/tmp/propp_tales_cache"))
        self.assertFalse(str(ec.YT_CACHE_DIR).startswith("/tmp/"))
        self.assertFalse(str(bc.DEFAULT_GDRIVE_CACHE).startswith("/tmp/"))
        self.assertFalse(str(fpt.DEFAULT_CACHE_DIR).startswith("/tmp/"))

    def test_xdg_cache_home_and_fallback(self) -> None:
        with mock.patch.dict(os.environ, {"XDG_CACHE_HOME": "/custom/xdg"}, clear=False):
            self.assertEqual(bc.get_default_cache_dir(), Path("/custom/xdg/kgb-agent"))
            self.assertEqual(ec.get_default_yt_cache_dir(), Path("/custom/xdg/kgb-agent/yt_sources"))
            self.assertEqual(fpt.get_default_cache_dir(), Path("/custom/xdg/kgb-agent/propp_tales"))

        with mock.patch.dict(os.environ, {"XDG_CACHE_HOME": ""}, clear=False):
            self.assertEqual(bc.get_default_cache_dir(), Path.home() / ".cache" / "kgb-agent")
            self.assertEqual(ec.get_default_yt_cache_dir(), Path.home() / ".cache" / "kgb-agent" / "yt_sources")
            self.assertEqual(fpt.get_default_cache_dir(), Path.home() / ".cache" / "kgb-agent" / "propp_tales")

        env_without_xdg = {k: v for k, v in os.environ.items() if k != "XDG_CACHE_HOME"}
        with mock.patch.dict(os.environ, env_without_xdg, clear=True):
            self.assertEqual(bc.get_default_cache_dir(), Path.home() / ".cache" / "kgb-agent")
            self.assertEqual(ec.get_default_yt_cache_dir(), Path.home() / ".cache" / "kgb-agent" / "yt_sources")
            self.assertEqual(fpt.get_default_cache_dir(), Path.home() / ".cache" / "kgb-agent" / "propp_tales")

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
            with self.assertRaises(ValueError):
                fpt.ensure_private_cache_dir(link_dir)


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

    def test_default_temp_dir_avoids_shared_predictable_path(self) -> None:
        shared_path = Path(tempfile.gettempdir()) / "kgb_agent_sections"
        paths = ec.default_paths()
        self.assertNotEqual(paths.temp_dir, shared_path)
        self.assertTrue(paths.temp_dir.name.startswith("kgb_agent_sections_"))

    def test_main_rejects_symlink_temp_dir_via_cli_and_env(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            target_dir = base / "real_target"
            target_dir.mkdir()
            link_dir = base / "symlink_temp"
            link_dir.symlink_to(target_dir)
            clips_dir = base / "clips"
            cache_dir = base / "cache"

            with self.assertRaises(ValueError):
                ec.main([
                    "--clips-dir", str(clips_dir),
                    "--cache-dir", str(cache_dir),
                    "--temp-dir", str(link_dir),
                ])

            with mock.patch.dict(os.environ, {ec.ENV_TEMP_DIR: str(link_dir)}, clear=False):
                with self.assertRaises(ValueError):
                    ec.main([
                        "--clips-dir", str(clips_dir),
                        "--cache-dir", str(cache_dir),
                    ])

    def test_main_creates_and_cleans_up_per_run_temp_dir_when_unset(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            clips_dir = base / "clips"
            cache_dir = base / "cache"
            observed_temp_dirs: list[Path] = []

            def fake_build_plan(beats, video_sources, paths=None, yt_cache_dir=None):
                assert paths is not None
                observed_temp_dirs.append(paths.temp_dir)
                self.assertTrue(paths.temp_dir.is_dir())
                self.assertFalse(paths.temp_dir.is_symlink())
                self.assertEqual(stat.S_IMODE(os.lstat(paths.temp_dir).st_mode), 0o700)
                return {}

            env_without_temp = {k: v for k, v in os.environ.items() if k != ec.ENV_TEMP_DIR}
            with (
                mock.patch.dict(os.environ, env_without_temp, clear=True),
                mock.patch.object(ec, "TMP_SECTIONS_DIR", None),
                mock.patch.object(ec, "build_clip_plan", side_effect=fake_build_plan),
                mock.patch.object(ec, "check_required_tools", return_value=["missing ffmpeg"]),
            ):
                rc = ec.main(["--clips-dir", str(clips_dir), "--cache-dir", str(cache_dir)])

            self.assertEqual(rc, 1)
            self.assertEqual(len(observed_temp_dirs), 1)
            self.assertTrue(observed_temp_dirs[0].name.startswith("kgb_agent_sections_"))
            self.assertFalse(observed_temp_dirs[0].exists())

    def test_download_section_to_temp_refuses_symlink_parent_and_file_without_unlinking(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            target_dir = base / "target_dir"
            target_dir.mkdir(mode=0o700)
            canary = target_dir / "hJyGL1rCe3w_116_8_5.mp4"
            canary.write_bytes(b"precious canary")

            # Symlinked parent directory must be rejected without unlinking canary
            link_dir = base / "kgb_agent_sections"
            link_dir.symlink_to(target_dir)
            with mock.patch.object(ec.subprocess, "run") as mock_run:
                with self.assertRaises(ValueError):
                    ec.download_section_to_temp(
                        "https://www.youtube.com/watch?v=hJyGL1rCe3w",
                        116,
                        8,
                        link_dir / "hJyGL1rCe3w_116_8_5.mp4",
                    )
                mock_run.assert_not_called()
            self.assertTrue(canary.exists())
            self.assertEqual(canary.read_bytes(), b"precious canary")

            # Symlinked target file inside real directory must be rejected without unlinking target
            real_temp = base / "real_temp"
            real_temp.mkdir(mode=0o700)
            link_file = real_temp / "hJyGL1rCe3w_116_8_5.mp4"
            link_file.symlink_to(canary)
            with mock.patch.object(ec.subprocess, "run") as mock_run:
                with self.assertRaises(ValueError):
                    ec.download_section_to_temp(
                        "https://www.youtube.com/watch?v=hJyGL1rCe3w",
                        116,
                        8,
                        link_file,
                    )
                mock_run.assert_not_called()
            self.assertTrue(canary.exists())
            self.assertTrue(link_file.is_symlink())


class TestFetchProppTalesCacheSecurity(unittest.TestCase):
    @staticmethod
    def _make_fake_session(raw_bytes: bytes, text_value: str | None = None) -> mock.Mock:
        resp = mock.Mock()
        resp.content = raw_bytes
        resp.text = text_value if text_value is not None else raw_bytes.decode("utf-8", errors="replace")
        resp.raise_for_status = mock.Mock()
        session = mock.Mock()
        session.get.return_value = resp
        return session

    def test_fetch_ru_volume_rejects_symlink_dir_and_file_without_touching_canaries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            canary_read = base / "canary_read.txt"
            canary_read.write_text("TOP_SECRET_READ", encoding="utf-8")
            canary_write = base / "canary_write.txt"
            canary_write.write_text("DO_NOT_OVERWRITE", encoding="utf-8")

            # 1. Symlinked cache directory
            real_target = base / "propp_target"
            real_target.mkdir(mode=0o700)
            (real_target / "afanasyev_ru_vol1.html").symlink_to(canary_read)
            (real_target / "afanasyev_ru_vol2.html").symlink_to(canary_write)
            link_cache_dir = base / "propp_tales_cache"
            link_cache_dir.symlink_to(real_target)

            payload = "Народные русские сказки".encode("windows-1251")
            session = self._make_fake_session(payload)
            with mock.patch.dict(fpt.RU_VOL_SHA256, {1: hashlib.sha256(payload).hexdigest(), 2: hashlib.sha256(payload).hexdigest()}):
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(session, 1, link_cache_dir, use_cache=True)
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(session, 2, link_cache_dir, use_cache=False)

                # 2. Real cache directory containing symlinked cache files
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(session, 1, real_target, use_cache=True)
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(session, 2, real_target, use_cache=False)

                # 3. Dangling symlink cache file
                dangling_dir = base / "dangling_dir"
                dangling_dir.mkdir(mode=0o700)
                (dangling_dir / "afanasyev_ru_vol1.html").symlink_to(base / "nonexistent.html")
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(session, 1, dangling_dir, use_cache=False)

            session.get.assert_not_called()
            self.assertEqual(canary_read.read_text(encoding="utf-8"), "TOP_SECRET_READ")
            self.assertEqual(canary_write.read_text(encoding="utf-8"), "DO_NOT_OVERWRITE")

    def test_fetch_pg_book_rejects_symlink_dir_and_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            canary = base / "pg_canary.txt"
            canary.write_text("ORIGINAL_CANARY", encoding="utf-8")

            real_dir = base / "pg_cache"
            real_dir.mkdir(mode=0o700)
            gid, _ = fpt.PG_BOOKS["magnus_1916"]
            (real_dir / f"magnus_1916_pg{gid}.txt").symlink_to(canary)
            link_dir = base / "pg_link"
            link_dir.symlink_to(real_dir)

            session = self._make_fake_session(b"downloaded book", text_value="downloaded book")
            with self.assertRaises(ValueError):
                fpt._fetch_pg_book(session, "magnus_1916", link_dir, use_cache=True)
            with self.assertRaises(ValueError):
                fpt._fetch_pg_book(session, "magnus_1916", real_dir, use_cache=True)
            with self.assertRaises(ValueError):
                fpt._fetch_pg_book(session, "magnus_1916", real_dir, use_cache=False)

            session.get.assert_not_called()
            self.assertEqual(canary.read_text(encoding="utf-8"), "ORIGINAL_CANARY")

    def test_fetch_propp_tales_rejects_foreign_owned_dir_and_file(self) -> None:
        if not hasattr(os, "getuid"):
            self.skipTest("os.getuid unavailable on this platform")
        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "propp_cache"
            cache_dir.mkdir(mode=0o700)
            vol_file = cache_dir / "afanasyev_ru_vol1.html"
            vol_file.write_text("cached content", encoding="utf-8")

            fake_uid = os.getuid() + 1
            session = self._make_fake_session(b"unused")
            with mock.patch.object(fpt.os, "getuid", return_value=fake_uid):
                with self.assertRaises(PermissionError):
                    fpt._fetch_ru_volume(session, 1, cache_dir, use_cache=True)
                with self.assertRaises(PermissionError):
                    fpt.validate_cache_file(vol_file)

    def test_fetch_propp_tales_non_posix_without_getuid_still_rejects_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "propp_cache"
            cache_dir.mkdir(mode=0o700)
            real_file = cache_dir / "afanasyev_ru_vol1.html"
            real_file.write_text("valid cached text", encoding="utf-8")
            link_file = cache_dir / "afanasyev_ru_vol2.html"
            link_file.symlink_to(real_file)

            fake_os = types.SimpleNamespace(
                lstat=os.lstat,
                fstat=os.fstat,
                open=os.open,
                fdopen=os.fdopen,
                close=os.close,
                O_RDONLY=os.O_RDONLY,
                O_WRONLY=os.O_WRONLY,
                O_CREAT=os.O_CREAT,
                O_EXCL=os.O_EXCL,
                O_NOFOLLOW=getattr(os, "O_NOFOLLOW", 0),
                chmod=os.chmod,
                replace=os.replace,
                environ=os.environ,
            )
            session = self._make_fake_session(b"unused")
            with mock.patch.object(fpt, "os", fake_os):
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(session, 2, cache_dir, use_cache=True)
                self.assertEqual(
                    fpt._fetch_ru_volume(session, 1, cache_dir, use_cache=True),
                    "valid cached text",
                )

    def test_fetch_ru_volume_verifies_sha256_and_writes_privately(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache_dir = Path(tmp) / "private_propp_cache"
            payload = "Народные русские сказки — тест".encode("windows-1251")
            expected_hash = hashlib.sha256(payload).hexdigest()

            # Tampered payload must be rejected before writing to cache
            tampered_session = self._make_fake_session(b"tampered bytes")
            with mock.patch.dict(fpt.RU_VOL_SHA256, {1: expected_hash}):
                with self.assertRaises(ValueError):
                    fpt._fetch_ru_volume(tampered_session, 1, cache_dir, use_cache=False)
            self.assertFalse((cache_dir / "afanasyev_ru_vol1.html").exists())

            # Matching payload is accepted, written atomically with 0600 inside 0700 dir, and reused on cache hit
            good_session = self._make_fake_session(payload)
            with mock.patch.dict(fpt.RU_VOL_SHA256, {1: expected_hash}):
                text = fpt._fetch_ru_volume(good_session, 1, cache_dir, use_cache=False)
            self.assertEqual(text, "Народные русские сказки — тест")
            cache_file = cache_dir / "afanasyev_ru_vol1.html"
            self.assertTrue(cache_file.is_file())
            self.assertFalse(cache_file.is_symlink())
            self.assertEqual(stat.S_IMODE(os.lstat(cache_dir).st_mode), 0o700)
            self.assertEqual(stat.S_IMODE(os.lstat(cache_file).st_mode), 0o600)

            cached_text = fpt._fetch_ru_volume(tampered_session, 1, cache_dir, use_cache=True)
            self.assertEqual(cached_text, "Народные русские сказки — тест")


if __name__ == "__main__":
    unittest.main()
