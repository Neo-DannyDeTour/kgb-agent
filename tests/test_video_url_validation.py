"""Unit tests for YouTube URL validation and safe yt-dlp command construction."""

from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import MagicMock, patch

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import extract_clips  # noqa: E402
import extract_xml_data  # noqa: E402


class TestValidateYouTubeUrl(unittest.TestCase):
    def test_accepts_valid_youtube_urls(self) -> None:
        valid_urls = [
            "https://www.youtube.com/watch?v=C5a_TYmiwHg",
            "https://youtube.com/watch?v=C5a_TYmiwHg&t=94s",
            "https://m.youtube.com/watch?v=MgitaUVTLO0",
            "https://youtu.be/C5a_TYmiwHg",
            "https://youtu.be/C5a_TYmiwHg?t=42",
            "https://WWW.YOUTUBE.COM/watch?v=C5a_TYmiwHg",
        ]
        for url in valid_urls:
            with self.subTest(url=url):
                self.assertEqual(extract_clips.validate_youtube_url(url), url)

    def test_accepts_all_video_sources_json_urls(self) -> None:
        sources_path = REPO_ROOT / "data" / "video_sources.json"
        data = json.loads(sources_path.read_text(encoding="utf-8"))
        videos = data.get("videos", [])
        self.assertGreater(len(videos), 0)
        for entry in videos:
            url = entry["url"]
            with self.subTest(video_id=entry.get("id"), url=url):
                self.assertEqual(extract_clips.validate_youtube_url(url), url)

    def test_rejects_option_like_values(self) -> None:
        for bad in (
            "--version",
            "-o",
            "--exec=id",
            "-https://www.youtube.com/watch?v=C5a_TYmiwHg",
        ):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    extract_clips.validate_youtube_url(bad)

    def test_rejects_non_https_schemes(self) -> None:
        for bad in (
            "http://www.youtube.com/watch?v=C5a_TYmiwHg",
            "file:///etc/passwd",
            "ftp://youtube.com/watch?v=C5a_TYmiwHg",
            "javascript:alert(1)",
            "www.youtube.com/watch?v=C5a_TYmiwHg",
        ):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    extract_clips.validate_youtube_url(bad)

    def test_rejects_non_youtube_hosts_and_userinfo(self) -> None:
        for bad in (
            "https://evil.com/watch?v=C5a_TYmiwHg",
            "https://youtube.com.evil.com/watch?v=C5a_TYmiwHg",
            "https://notyoutube.com/watch?v=C5a_TYmiwHg",
            "https://www.youtube.com@evil.com/watch?v=C5a_TYmiwHg",
            "https://user:pass@www.youtube.com/watch?v=C5a_TYmiwHg",
            "https://www.youtube.com:8080/watch?v=C5a_TYmiwHg",
        ):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    extract_clips.validate_youtube_url(bad)

    def test_rejects_whitespace_control_chars_and_empty(self) -> None:
        for bad in (
            "",
            "   ",
            " https://www.youtube.com/watch?v=C5a_TYmiwHg",
            "https://www.youtube.com/watch?v=C5a_TYmiwHg --version",
            "https://www.youtube.com/watch?v=C5a_TYmiwHg\n",
            "https://www.youtube.com/watch?v=C5a_TYmiwHg\r",
            "https://www.youtube.com/watch?v=C5a_TYmiwHg\x00",
            "https://www.youtube.com/watch?v=C5a_TYmiwHg\x7f",
        ):
            with self.subTest(bad=bad):
                with self.assertRaises(ValueError):
                    extract_clips.validate_youtube_url(bad)

        with self.assertRaises(ValueError):
            extract_clips.validate_youtube_url(None)  # type: ignore[arg-type]


class TestResolveVideoUrl(unittest.TestCase):
    def test_returns_valid_url_from_video_sources(self) -> None:
        sources = {"C5a_TYmiwHg": {"url": "https://youtu.be/C5a_TYmiwHg"}}
        self.assertEqual(
            extract_clips.resolve_video_url("C5a_TYmiwHg", sources),
            "https://youtu.be/C5a_TYmiwHg",
        )

    def test_falls_back_when_url_omitted_and_vid_valid(self) -> None:
        self.assertEqual(
            extract_clips.resolve_video_url("C5a_TYmiwHg", {}),
            "https://www.youtube.com/watch?v=C5a_TYmiwHg",
        )
        self.assertEqual(
            extract_clips.resolve_video_url("C5a_TYmiwHg", {"C5a_TYmiwHg": {"url": ""}}),
            "https://www.youtube.com/watch?v=C5a_TYmiwHg",
        )

    def test_raises_when_url_omitted_and_vid_invalid(self) -> None:
        for bad_vid in ("--version", "short", "C5a_TYmiwHg!", "../etc/passwd"):
            with self.subTest(bad_vid=bad_vid):
                with self.assertRaises(ValueError):
                    extract_clips.resolve_video_url(bad_vid, {})

    def test_raises_when_url_in_video_sources_is_malformed(self) -> None:
        sources = {"C5a_TYmiwHg": {"url": "--version"}}
        with self.assertRaises(ValueError):
            extract_clips.resolve_video_url("C5a_TYmiwHg", sources)


class TestDownloadSectionToTemp(unittest.TestCase):
    @patch("extract_clips.subprocess.run")
    def test_builds_command_with_delimiter_and_no_remote_components_by_default(
        self, mock_run: MagicMock
    ) -> None:
        def which_yt_dlp(name: str) -> str | None:
            return {"yt-dlp": "/usr/local/bin/yt-dlp", "node": None}.get(name)

        with (
            patch("extract_clips.shutil.which", side_effect=which_yt_dlp),
            tempfile.TemporaryDirectory() as tmpdir,
        ):
            tmp_path = Path(tmpdir) / "clip.mp4"
            for url in (
                "https://www.youtube.com/watch?v=C5a_TYmiwHg",
                "https://youtu.be/C5a_TYmiwHg",
            ):
                mock_run.reset_mock()
                extract_clips.download_section_to_temp(url, 10, 8, tmp_path)
                mock_run.assert_called_once()
                cmd = mock_run.call_args.args[0]
                self.assertEqual(cmd[:1], ["/usr/local/bin/yt-dlp"])
                self.assertEqual(cmd[-2:], ["--", url])
                self.assertNotIn("--js-runtimes", cmd)
                self.assertNotIn("--remote-components", cmd)
                self.assertNotIn("ejs:github", cmd)

    @patch("extract_clips.subprocess.run")
    def test_includes_remote_components_only_when_opted_in(self, mock_run: MagicMock) -> None:
        def which_yt_dlp(name: str) -> str | None:
            return {"yt-dlp": "/usr/local/bin/yt-dlp", "node": None}.get(name)

        with (
            patch("extract_clips.shutil.which", side_effect=which_yt_dlp),
            tempfile.TemporaryDirectory() as tmpdir,
        ):
            tmp_path = Path(tmpdir) / "clip.mp4"
            url = "https://www.youtube.com/watch?v=C5a_TYmiwHg"
            extract_clips.download_section_to_temp(
                url, 10, 8, tmp_path, allow_remote_components=True
            )
            mock_run.assert_called_once()
            cmd = mock_run.call_args.args[0]
            self.assertEqual(cmd[:1], ["/usr/local/bin/yt-dlp"])
            self.assertNotIn("--js-runtimes", cmd)
            idx = cmd.index("--remote-components")
            self.assertEqual(cmd[idx + 1], "ejs:github")
            self.assertEqual(cmd[-2:], ["--", url])

    @patch("extract_clips.subprocess.run")
    def test_rejects_invalid_url_without_invoking_subprocess(self, mock_run: MagicMock) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp_path = Path(tmpdir) / "clip.mp4"
            for bad_url in (
                "--version",
                "http://www.youtube.com/watch?v=C5a_TYmiwHg",
                "https://evil.com/watch?v=C5a_TYmiwHg",
            ):
                with self.subTest(bad_url=bad_url):
                    with self.assertRaises(ValueError):
                        extract_clips.download_section_to_temp(bad_url, 10, 8, tmp_path)
            mock_run.assert_not_called()


class TestProcessOneClipValidation(unittest.TestCase):
    @patch("extract_clips.subprocess.run")
    def test_rejects_malformed_source_url_in_standard_branch(self, mock_run: MagicMock) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp_root = Path(tmpdir)
            job = {
                "beat_id": 1,
                "filename": "beat_01.mp4",
                "vid": "hJyGL1rCe3w",
                "game": "Test Game",
                "ts": 10,
                "dur": 6,
                "caption": "Test",
                "splice": None,
            }
            video_sources = {"hJyGL1rCe3w": {"url": "--version"}}
            with (
                patch.object(extract_clips, "CLIPS_DIR", tmp_root / "clips"),
                patch.object(extract_clips, "TMP_SECTIONS_DIR", tmp_root / "tmp"),
                patch.object(extract_clips, "YT_CACHE_DIR", tmp_root / "cache"),
            ):
                with self.assertRaises(ValueError):
                    extract_clips.process_one_clip(job, video_sources, force=True)
            mock_run.assert_not_called()

    @patch("extract_clips.subprocess.run")
    def test_rejects_malformed_source_url_in_splice_branch(self, mock_run: MagicMock) -> None:
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp_root = Path(tmpdir)
            job = {
                "beat_id": 18,
                "filename": "beat_18.mp4",
                "vid": "vEUk2KnAtik",
                "game": "Test Game",
                "ts": 10,
                "dur": 8,
                "caption": "Test",
                "splice": [("vEUk2KnAtik", 10, 4)],
            }
            video_sources = {"vEUk2KnAtik": {"url": "http://evil.com/x"}}
            with (
                patch.object(extract_clips, "CLIPS_DIR", tmp_root / "clips"),
                patch.object(extract_clips, "TMP_SECTIONS_DIR", tmp_root / "tmp"),
            ):
                with self.assertRaises(ValueError):
                    extract_clips.process_one_clip(job, video_sources, force=True)
            mock_run.assert_not_called()


class TestFetchYtMetadata(unittest.TestCase):
    @patch("extract_xml_data.subprocess.run")
    def test_valid_vid_inserts_delimiter_before_url(self, mock_run: MagicMock) -> None:
        mock_run.return_value = subprocess.CompletedProcess(
            args=[],
            returncode=0,
            stdout=json.dumps({"title": "Demo", "channel": "Chan", "duration": 120}) + "\n",
            stderr="",
        )
        res = extract_xml_data.fetch_yt_metadata("C5a_TYmiwHg")
        mock_run.assert_called_once()
        cmd = mock_run.call_args.args[0]
        self.assertEqual(
            cmd,
            [
                "yt-dlp",
                "--dump-json",
                "--no-download",
                "--no-playlist",
                "--",
                "https://www.youtube.com/watch?v=C5a_TYmiwHg",
            ],
        )
        self.assertEqual(res["status"], "available")
        self.assertEqual(res["id"], "C5a_TYmiwHg")

    @patch("extract_xml_data.subprocess.run")
    def test_invalid_vid_raises_without_invoking_subprocess(self, mock_run: MagicMock) -> None:
        for bad_vid in (
            "--version",
            "short",
            "C5a_TYmiwHg --exec id",
            "C5a_TYmiwHg\n",
            "../etc/pass",
            "",
        ):
            with self.subTest(bad_vid=bad_vid):
                with self.assertRaises(ValueError):
                    extract_xml_data.fetch_yt_metadata(bad_vid)
        mock_run.assert_not_called()


if __name__ == "__main__":
    unittest.main()
