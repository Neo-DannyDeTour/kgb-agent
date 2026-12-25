"""Unit tests for portable clip extraction and cross-platform export scripts."""

from __future__ import annotations

import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

import extract_clips  # noqa: E402


class TestExtractClipsPortability(unittest.TestCase):
    """Verify dynamic path resolution, CLI/env overrides, and tool detection."""

    def test_repo_root_is_resolved_dynamically(self) -> None:
        self.assertEqual(extract_clips.REPO_ROOT, REPO_ROOT)
        src = (REPO_ROOT / "tools" / "extract_clips.py").read_text(encoding="utf-8")
        self.assertNotIn("/home/dkd", src)
        self.assertTrue((extract_clips.REPO_ROOT / "project.godot").exists())

    def test_default_paths_use_tempfile_gettempdir(self) -> None:
        with mock.patch("extract_clips.tempfile.gettempdir", return_value="/custom/tmp/root"):
            paths = extract_clips.default_paths()
        self.assertEqual(paths.clips_dir, REPO_ROOT / "assets" / "clips")
        self.assertEqual(paths.cache_dir, extract_clips.get_default_yt_cache_dir())
        self.assertEqual(paths.temp_dir.parent, Path("/custom/tmp/root"))
        self.assertTrue(paths.temp_dir.name.startswith("kgb_agent_sections_"))
        self.assertNotEqual(paths.temp_dir, Path("/custom/tmp/root/kgb_agent_sections"))

    def test_env_and_cli_path_overrides(self) -> None:
        env = {
            "KGB_CLIPS_DIR": "/env/clips",
            "KGB_VIDEOS_DIR": "/env/videos",
            "KGB_CACHE_DIR": "/env/cache",
            "KGB_TEMP_DIR": "/env/temp",
        }
        env_paths = extract_clips.resolve_paths(env=env)
        self.assertEqual(env_paths.clips_dir, Path("/env/clips"))
        self.assertEqual(env_paths.videos_dir, Path("/env/videos"))
        self.assertEqual(env_paths.cache_dir, Path("/env/cache"))
        self.assertEqual(env_paths.temp_dir, Path("/env/temp"))
        self.assertEqual(env_paths.hl2_ep2_local, Path("/env/videos/hl2_ep2_full.mp4"))
        self.assertEqual(env_paths.hl2_ep1_local, Path("/env/videos/hl2_ep1_full.mp4"))

        # CLI arguments take precedence over environment variables
        parser = extract_clips.build_arg_parser()
        args = parser.parse_args(
            [
                "--clips-dir", "/cli/clips",
                "--videos-dir", "/cli/videos",
                "--cache-dir", "/cli/cache",
                "--temp-dir", "/cli/temp",
            ]
        )
        cli_paths = extract_clips.resolve_paths(
            clips_dir=args.clips_dir,
            videos_dir=args.videos_dir,
            cache_dir=args.cache_dir,
            temp_dir=args.temp_dir,
            env=env,
        )
        self.assertEqual(cli_paths.clips_dir, Path("/cli/clips"))
        self.assertEqual(cli_paths.videos_dir, Path("/cli/videos"))
        self.assertEqual(cli_paths.cache_dir, Path("/cli/cache"))
        self.assertEqual(cli_paths.temp_dir, Path("/cli/temp"))

    def test_resolve_yt_dlp_prefers_direct_binary_then_uvx(self) -> None:
        def which_direct(name: str) -> str | None:
            return {"yt-dlp": "/usr/local/bin/yt-dlp", "uvx": "/usr/local/bin/uvx"}.get(name)

        with mock.patch("extract_clips.shutil.which", side_effect=which_direct):
            self.assertEqual(extract_clips.resolve_yt_dlp_cmd(), ["/usr/local/bin/yt-dlp"])

        def which_uvx_only(name: str) -> str | None:
            return {"uvx": "/opt/bin/uvx"}.get(name)

        with mock.patch("extract_clips.shutil.which", side_effect=which_uvx_only):
            self.assertEqual(extract_clips.resolve_yt_dlp_cmd(), ["/opt/bin/uvx", "yt-dlp"])

        with mock.patch("extract_clips.shutil.which", return_value=None):
            self.assertIsNone(extract_clips.resolve_yt_dlp_cmd())

    def test_check_required_tools_missing_binaries_report_install_hints(self) -> None:
        with mock.patch("extract_clips.shutil.which", return_value=None):
            errors = extract_clips.check_required_tools(need_remote=True)
        self.assertEqual(len(errors), 3)
        joined = "\n".join(errors)
        self.assertIn("ffmpeg", joined)
        self.assertIn("ffprobe", joined)
        self.assertIn("yt-dlp", joined)
        self.assertIn("uvx", joined)
        self.assertIn("Install", joined)

        # When remote is not needed, yt-dlp/uvx should not be required
        with mock.patch("extract_clips.shutil.which", return_value=None):
            local_errors = extract_clips.check_required_tools(need_remote=False)
        self.assertEqual(len(local_errors), 2)
        self.assertNotIn("yt-dlp", "\n".join(local_errors))

    def test_build_yt_dlp_command_detects_node_and_omits_when_missing(self) -> None:
        tmp_path = Path("/tmp/sample.mp4")

        def which_with_node(name: str) -> str | None:
            return {"yt-dlp": "/opt/bin/yt-dlp", "node": "/custom/nvm/node"}.get(name)

        with mock.patch("extract_clips.shutil.which", side_effect=which_with_node):
            cmd = extract_clips.build_yt_dlp_command(
                "https://www.youtube.com/watch?v=abcdefghijk", 10, 8, tmp_path
            )
        self.assertEqual(cmd[0], "/opt/bin/yt-dlp")
        self.assertIn("--js-runtimes", cmd)
        self.assertIn("node:/custom/nvm/node", cmd)
        self.assertNotIn("node:/usr/bin/node", cmd)

        def which_without_node(name: str) -> str | None:
            return {"uvx": "/opt/bin/uvx"}.get(name)

        with mock.patch("extract_clips.shutil.which", side_effect=which_without_node):
            cmd_no_node = extract_clips.build_yt_dlp_command(
                "https://www.youtube.com/watch?v=abcdefghijk", 10, 8, tmp_path
            )
        self.assertEqual(cmd_no_node[:2], ["/opt/bin/uvx", "yt-dlp"])
        self.assertNotIn("--js-runtimes", cmd_no_node)

    def test_process_one_clip_falls_back_to_remote_without_local_hl2_files(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            base = Path(td)
            paths = extract_clips.ExtractPaths(
                clips_dir=base / "clips",
                videos_dir=base / "videos",
                cache_dir=base / "cache",
                temp_dir=base / "temp",
            )
            paths.clips_dir.mkdir(parents=True)
            paths.temp_dir.mkdir(parents=True)

            job = {
                "beat_id": 1,
                "filename": "beat_01.mp4",
                "vid": "C5a_TYmiwHg",
                "game": "Half-Life 2: Episode 2",
                "ts": 94,
                "dur": 6,
                "caption": "Test caption",
                "splice": None,
            }
            sources = {
                "C5a_TYmiwHg": {
                    "url": "https://www.youtube.com/watch?v=C5a_TYmiwHg",
                    "author": "Author",
                    "title": "HL2 EP2",
                }
            }

            with (
                mock.patch("extract_clips.download_section_to_temp") as mock_dl,
                mock.patch("extract_clips.encode_clip") as mock_enc,
                mock.patch(
                    "extract_clips.probe_clip",
                    return_value={
                        "width": 1920,
                        "height": 1080,
                        "fps": 60.0,
                        "codec": "h264",
                        "has_audio": True,
                        "duration": 6.0,
                    },
                ),
            ):
                bid, entry = extract_clips.process_one_clip(job, sources, force=True, paths=paths)

            self.assertEqual(bid, 1)
            self.assertEqual(entry["clip_path"], "res://assets/clips/beat_01.mp4")
            mock_dl.assert_called_once()
            mock_enc.assert_called_once()
            # Ensure temp file path is inside our custom temp_dir
            dl_tmp_arg = mock_dl.call_args[0][3]
            self.assertEqual(dl_tmp_arg.parent, paths.temp_dir)


class TestExportScript(unittest.TestCase):
    """Validate export.sh syntax, CLI flags, zero-MP4 warning, and desktop gating."""

    def test_bash_syntax_is_valid(self) -> None:
        res = subprocess.run(
            ["bash", "-n", str(REPO_ROOT / "export.sh")],
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, msg=res.stderr)

    def test_help_flag_documents_portable_options(self) -> None:
        res = subprocess.run(
            ["bash", str(REPO_ROOT / "export.sh"), "--help"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(res.returncode, 0, msg=res.stderr)
        self.assertIn("--target", res.stdout)
        self.assertIn("--out-dir", res.stdout)
        self.assertIn("--install-desktop", res.stdout)

    def test_export_targets_out_dir_warning_and_desktop_gating(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            tmp = Path(td)
            fake_home = tmp / "home"
            fake_home.mkdir()
            mock_godot = tmp / "mock_godot.sh"
            mock_godot.write_text(
                "#!/usr/bin/env bash\n"
                "set -euo pipefail\n"
                "# Args: --headless --export-release <preset> <out_path>\n"
                "out_path=\"$4\"\n"
                "mkdir -p \"$(dirname \"$out_path\")\"\n"
                "echo \"$3\" > \"$out_path\"\n",
                encoding="utf-8",
            )
            mock_godot.chmod(mock_godot.stat().st_mode | stat.S_IXUSR)

            env = dict(os.environ)
            env["HOME"] = str(fake_home)
            env["GODOT_BIN"] = str(mock_godot)

            # 1. Linux export without --install-desktop writes to --out-dir and does NOT touch Desktop
            linux_out = tmp / "out_linux"
            res_linux = subprocess.run(
                ["bash", str(REPO_ROOT / "export.sh"), "--target", "linux", "--out-dir", str(linux_out)],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(res_linux.returncode, 0, msg=res_linux.stderr)
            self.assertTrue((linux_out / "KGB_Agent.x86_64").exists())
            self.assertEqual((linux_out / "KGB_Agent.x86_64").read_text(encoding="utf-8").strip(), "Linux")
            clips_dir = REPO_ROOT / "assets" / "clips"
            has_local_mp4 = clips_dir.is_dir() and any(clips_dir.glob("*.mp4"))
            if not has_local_mp4:
                self.assertIn("0 .mp4 files", res_linux.stderr)
            self.assertFalse((fake_home / "Desktop" / "KGB_Agent.desktop").exists())

            # 2. Windows export writes KGB_Agent.exe with "Windows Desktop" preset
            win_out = tmp / "out_win"
            res_win = subprocess.run(
                ["bash", str(REPO_ROOT / "export.sh"), "--target", "windows", "--out-dir", str(win_out)],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(res_win.returncode, 0, msg=res_win.stderr)
            self.assertTrue((win_out / "KGB_Agent.exe").exists())
            self.assertEqual(
                (win_out / "KGB_Agent.exe").read_text(encoding="utf-8").strip(),
                "Windows Desktop",
            )

            # 3. macOS export writes KGB_Agent.zip with "macOS" preset
            mac_out = tmp / "out_mac"
            res_mac = subprocess.run(
                ["bash", str(REPO_ROOT / "export.sh"), "--target", "macos", "--out-dir", str(mac_out)],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(res_mac.returncode, 0, msg=res_mac.stderr)
            self.assertTrue((mac_out / "KGB_Agent.zip").exists())
            self.assertEqual((mac_out / "KGB_Agent.zip").read_text(encoding="utf-8").strip(), "macOS")

            # 4. Linux export WITH --install-desktop writes .desktop launchers
            res_desktop = subprocess.run(
                [
                    "bash",
                    str(REPO_ROOT / "export.sh"),
                    "--target",
                    "linux",
                    "--out-dir",
                    str(linux_out),
                    "--install-desktop",
                ],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertEqual(res_desktop.returncode, 0, msg=res_desktop.stderr)
            desktop_file = fake_home / "Desktop" / "KGB_Agent.desktop"
            self.assertTrue(desktop_file.exists())
            self.assertIn(str(linux_out / "KGB_Agent.x86_64"), desktop_file.read_text(encoding="utf-8"))

            # 5. Invalid target fails cleanly
            res_bad = subprocess.run(
                ["bash", str(REPO_ROOT / "export.sh"), "--target", "solaris"],
                capture_output=True,
                text=True,
                env=env,
            )
            self.assertNotEqual(res_bad.returncode, 0)
            self.assertIn("Unsupported target", res_bad.stderr)


if __name__ == "__main__":
    unittest.main()
