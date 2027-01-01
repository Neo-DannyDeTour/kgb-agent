"""Unit tests for tools/stage_media_pack.py and release.yml media-pack guards."""

from __future__ import annotations

import hashlib
import http.server
from pathlib import Path
import shutil
import sys
import tempfile
import threading
import unittest
import zipfile

REPO_ROOT = Path(__file__).resolve().parent.parent
TOOLS_DIR = REPO_ROOT / "tools"
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import generate_package_manifests  # noqa: E402
import stage_media_pack  # noqa: E402


def _make_zip(path: Path, entries: dict[str, bytes]) -> str:
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_STORED) as zf:
        for name, data in entries.items():
            zf.writestr(name, data)
    return hashlib.sha256(path.read_bytes()).hexdigest()


class _QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format: str, *args: object) -> None:  # noqa: A002
        return


class TestStageMediaPack(unittest.TestCase):
    def test_stage_packages_local_clips_with_package_script(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_root = Path(tmp) / "repo"
            (tmp_root / "assets" / "clips").mkdir(parents=True)
            (tmp_root / "tools").mkdir(parents=True)
            shutil.copy2(
                REPO_ROOT / "tools" / "package_media_pack.sh",
                tmp_root / "tools" / "package_media_pack.sh",
            )
            (tmp_root / "assets" / "clips" / "beat_01_sample.mp4").write_bytes(b"ftypmp42data1")
            (tmp_root / "assets" / "clips" / "beat_02_sample.mp4").write_bytes(b"ftypmp42data2")
            out_dir = Path(tmp) / "out"
            gh_out = Path(tmp) / "gh_output.txt"

            available, archive = stage_media_pack.stage_media_pack(
                repo_root=tmp_root,
                out_dir=out_dir,
                github_output=str(gh_out),
            )
            self.assertTrue(available)
            self.assertIsNotNone(archive)
            assert archive is not None
            self.assertTrue(archive.is_file())
            self.assertEqual(archive.name, stage_media_pack.ARCHIVE_NAME)
            self.assertEqual(stage_media_pack.validate_media_pack_zip(archive), 2)
            gh_text = gh_out.read_text(encoding="utf-8")
            self.assertIn("available=true", gh_text)

    def test_stage_without_source_omits_by_default_and_fails_when_required(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_root = Path(tmp) / "empty_repo"
            tmp_root.mkdir()
            out_dir = Path(tmp) / "out"
            gh_out = Path(tmp) / "gh_output.txt"

            available, archive = stage_media_pack.stage_media_pack(
                repo_root=tmp_root,
                out_dir=out_dir,
                require=False,
                github_output=str(gh_out),
            )
            self.assertFalse(available)
            self.assertIsNone(archive)
            self.assertIn("available=false", gh_out.read_text(encoding="utf-8"))

            with self.assertRaises(ValueError):
                stage_media_pack.stage_media_pack(
                    repo_root=tmp_root,
                    out_dir=out_dir,
                    require=True,
                )

    def test_stage_rejects_non_https_and_missing_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_root = Path(tmp) / "empty_repo"
            tmp_root.mkdir()
            out_dir = Path(tmp) / "out"

            with self.assertRaises(ValueError):
                stage_media_pack.stage_media_pack(
                    repo_root=tmp_root,
                    out_dir=out_dir,
                    media_pack_url="http://example.com/KGB_Agent-media-pack-clips.zip",
                    media_pack_sha256="a" * 64,
                )

            with self.assertRaises(ValueError):
                stage_media_pack.stage_media_pack(
                    repo_root=tmp_root,
                    out_dir=out_dir,
                    media_pack_url="https://example.com/KGB_Agent-media-pack-clips.zip",
                    media_pack_sha256="not-a-valid-sha256",
                )

    def test_stage_remote_verifies_sha256_and_rejects_mismatch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            serve_dir = Path(tmp) / "serve"
            serve_dir.mkdir()
            src_zip = serve_dir / stage_media_pack.ARCHIVE_NAME
            digest = _make_zip(src_zip, {"assets/clips/beat_01.mp4": b"mp4payload"})

            handler = lambda *args, **kwargs: _QuietHandler(  # noqa: E731
                *args, directory=str(serve_dir), **kwargs
            )
            server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
            port = server.server_address[1]
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            orig_validate = stage_media_pack.validate_https_url
            try:
                stage_media_pack.validate_https_url = lambda u: u.strip()
                url = f"http://127.0.0.1:{port}/{stage_media_pack.ARCHIVE_NAME}"
                tmp_root = Path(tmp) / "repo"
                tmp_root.mkdir()
                out_dir = Path(tmp) / "out"

                available, archive = stage_media_pack.stage_media_pack(
                    repo_root=tmp_root,
                    out_dir=out_dir,
                    media_pack_url=url,
                    media_pack_sha256=digest,
                )
                self.assertTrue(available)
                self.assertIsNotNone(archive)
                assert archive is not None
                self.assertEqual(stage_media_pack.sha256_file(archive), digest)

                bad_out = Path(tmp) / "bad_out"
                with self.assertRaises(ValueError):
                    stage_media_pack.stage_media_pack(
                        repo_root=tmp_root,
                        out_dir=bad_out,
                        media_pack_url=url,
                        media_pack_sha256="0" * 64,
                    )
                self.assertFalse((bad_out / stage_media_pack.ARCHIVE_NAME).exists())
            finally:
                stage_media_pack.validate_https_url = orig_validate
                server.shutdown()
                server.server_close()

    def test_validate_media_pack_zip_rejects_traversal_and_empty(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            bad_zip = Path(tmp) / "traversal.zip"
            _make_zip(bad_zip, {"../evil.mp4": b"bad"})
            with self.assertRaises(ValueError):
                stage_media_pack.validate_media_pack_zip(bad_zip)

            no_mp4_zip = Path(tmp) / "nomp4.zip"
            _make_zip(no_mp4_zip, {"readme.txt": b"hello"})
            with self.assertRaises(ValueError):
                stage_media_pack.validate_media_pack_zip(no_mp4_zip)

    def test_release_notes_guard_and_package_manifests_compatibility(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            assets_dir = Path(tmp) / "release-assets"
            assets_dir.mkdir()
            tag = "v1.3.0"
            core_names = [
                f"KGB_Agent-{tag}-linux-x86_64.zip",
                f"KGB_Agent-{tag}-windows-x86_64.zip",
                f"KGB_Agent-{tag}-macos-universal.zip",
            ]
            sum_lines: list[str] = []
            for cname in core_names:
                cpath = assets_dir / cname
                cpath.write_bytes(f"core-{cname}".encode("utf-8"))
                sum_lines.append(f"{stage_media_pack.sha256_file(cpath)}  {cname}")

            checksums = assets_dir / "SHA256SUMS.txt"
            checksums.write_text("\n".join(sum_lines) + "\n", encoding="utf-8")

            # Without media pack: release notes must NOT advertise it.
            self.assertFalse(stage_media_pack.has_verified_media_pack_asset(assets_dir, checksums))
            body_without = stage_media_pack.render_release_body(tag, include_media_pack=False)
            self.assertNotIn(stage_media_pack.ARCHIVE_NAME, body_without)

            # With media pack present AND checksummed: release notes advertise it and manifests still build.
            pack_path = assets_dir / stage_media_pack.ARCHIVE_NAME
            pack_digest = _make_zip(pack_path, {"assets/clips/beat_01.mp4": b"mp4"})
            sum_lines.append(f"{pack_digest}  {stage_media_pack.ARCHIVE_NAME}")
            checksums.write_text("\n".join(sum_lines) + "\n", encoding="utf-8")

            self.assertTrue(stage_media_pack.has_verified_media_pack_asset(assets_dir, checksums))
            body_with = stage_media_pack.render_release_body(tag, include_media_pack=True)
            self.assertIn(stage_media_pack.ARCHIVE_NAME, body_with)
            self.assertIn("Import Media Pack (.zip)", body_with)

            # Verify generate_package_manifests still succeeds with media pack in SHA256SUMS.txt.
            manifests_dir = Path(tmp) / "manifests"
            written = generate_package_manifests.generate_manifests(
                raw_version=tag,
                checksums_path=checksums,
                output_dir=manifests_dir,
                repo="Neo-DannyDeTour/kgb-agent",
            )
            self.assertEqual(len(written), 5)

    def test_release_workflow_wires_stage_media_pack_and_body_path(self) -> None:
        wf_text = (REPO_ROOT / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")
        self.assertIn("stage-media-pack:", wf_text)
        self.assertIn("tools/stage_media_pack.py stage", wf_text)
        self.assertIn("tools/stage_media_pack.py release-notes", wf_text)
        self.assertIn("body_path: release-assets/RELEASE_BODY.md", wf_text)
        self.assertIn('MAX_CORE_ARCHIVE_BYTES: "104857600"', wf_text)

    def test_release_workflow_signs_and_publishes_checksums_signature(self) -> None:
        wf_text = (REPO_ROOT / ".github" / "workflows" / "release.yml").read_text(encoding="utf-8")
        self.assertIn("RELEASE_SIGNING_KEY_PEM", wf_text)
        self.assertIn("openssl dgst -sha256 -sign", wf_text)
        self.assertIn("openssl dgst -sha256 -verify", wf_text)
        self.assertIn("release-assets/SHA256SUMS.txt.sig", wf_text)


if __name__ == "__main__":
    unittest.main()
