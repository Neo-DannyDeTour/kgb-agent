extends SceneTree
## Headless unit tests for UpdateChecker asset resolution and UpdateInstaller safety/logic.

const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")
const UpdateInstallerCls = preload("res://scripts/data/update_installer.gd")

var _passed: int = 0
var _failed: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % msg)
	else:
		_failed += 1
		printerr("FAIL: %s" % msg)


func _initialize() -> void:
	_test_release_asset_resolution()
	_test_sha256_parsing_and_verification()
	_test_zip_safe_extraction_and_zipslip()
	_test_helper_scripts_and_install_dir()
	print("Auto-updater tests: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_release_asset_resolution() -> void:
	var base: String = "https://github.com/Neo-DannyDeTour/kgb-agent/releases/download/v1.4.0/"
	var payload: Dictionary = {
		"tag_name": "v1.4.0",
		"draft": false,
		"prerelease": false,
		"html_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.4.0",
		"assets": [
			{
				"name": "KGB_Agent-v1.4.0-linux-x86_64.zip",
				"browser_download_url": base + "KGB_Agent-v1.4.0-linux-x86_64.zip",
				"size": 84000000
			},
			{
				"name": "KGB_Agent-v1.4.0-windows-x86_64.zip",
				"browser_download_url": base + "KGB_Agent-v1.4.0-windows-x86_64.zip",
				"size": 85000000
			},
			{
				"name": "SHA256SUMS.txt",
				"browser_download_url": base + "SHA256SUMS.txt",
				"size": 512
			}
		]
	}
	var linux_res: Dictionary = UpdateCheckerCls.evaluate_release_payload(
		"1.3.0", payload, false, "Linux"
	)
	_check(
		str(linux_res.get("state", "")) == "update_available"
		and str(linux_res.get("asset_name", "")) == "KGB_Agent-v1.4.0-linux-x86_64.zip"
		and str(linux_res.get("checksums_url", "")) == base + "SHA256SUMS.txt"
		and int(linux_res.get("asset_size", 0)) == 84000000,
		"evaluate_release_payload resolves Linux ZIP + SHA256SUMS.txt"
	)

	var evil_payload: Dictionary = {
		"tag_name": "v1.4.0",
		"draft": false,
		"prerelease": false,
		"html_url": "https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.4.0",
		"assets": [
			{
				"name": "KGB_Agent-v1.4.0-linux-x86_64.zip",
				"browser_download_url": "https://evil.example/KGB_Agent-v1.4.0-linux-x86_64.zip",
				"size": 100
			},
			{
				"name": "SHA256SUMS.txt",
				"browser_download_url": "https://evil.example/SHA256SUMS.txt",
				"size": 100
			}
		]
	}
	var evil_res: Dictionary = UpdateCheckerCls.evaluate_release_payload(
		"1.3.0", evil_payload, false, "Linux"
	)
	_check(
		str(evil_res.get("asset_url", "")).is_empty()
		and str(evil_res.get("checksums_url", "")).is_empty(),
		"evaluate_release_payload rejects untrusted download domains"
	)


func _test_sha256_parsing_and_verification() -> void:
	var good_hash: String = "a".repeat(64)
	var manifest: String = (
		"# comment\n"
		+ "%s  KGB_Agent-v1.4.0-linux-x86_64.zip\n" % good_hash
		+ "%s *KGB_Agent-v1.4.0-windows-x86_64.zip\n" % "b".repeat(64)
		+ "not_a_hash  KGB_Agent-v1.4.0-macos-universal.zip\n"
	)
	_check(
		UpdateInstallerCls.parse_sha256sums(manifest, "KGB_Agent-v1.4.0-linux-x86_64.zip")
		== good_hash,
		"parse_sha256sums extracts matching Linux digest"
	)
	_check(
		UpdateInstallerCls.parse_sha256sums(manifest, "KGB_Agent-v1.4.0-windows-x86_64.zip")
		== "b".repeat(64),
		"parse_sha256sums handles leading '*' binary-mode filename"
	)
	_check(
		UpdateInstallerCls.parse_sha256sums(manifest, "KGB_Agent-v1.4.0-macos-universal.zip")
		.is_empty(),
		"parse_sha256sums rejects non-64-hex digests"
	)

	var tmp_dir: String = ProjectSettings.globalize_path("user://test_auto_updater_tmp")
	UpdateInstallerCls.remove_dir_recursive(tmp_dir)
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var sample_path: String = tmp_dir.path_join("sample.bin")
	var f: FileAccess = FileAccess.open(sample_path, FileAccess.WRITE)
	f.store_string("kgb-agent-update-test")
	f.close()
	var actual_hash: String = FileAccess.get_sha256(sample_path)
	_check(
		UpdateInstallerCls.verify_file_sha256(sample_path, actual_hash)
		and not UpdateInstallerCls.verify_file_sha256(sample_path, "0".repeat(64)),
		"verify_file_sha256 passes on match and fails on mismatch"
	)
	UpdateInstallerCls.remove_dir_recursive(tmp_dir)


func _test_zip_safe_extraction_and_zipslip() -> void:
	var tmp_dir: String = ProjectSettings.globalize_path("user://test_auto_updater_zip")
	UpdateInstallerCls.remove_dir_recursive(tmp_dir)
	DirAccess.make_dir_recursive_absolute(tmp_dir)

	var good_zip: String = tmp_dir.path_join("good.zip")
	var packer: ZIPPacker = ZIPPacker.new()
	packer.open(good_zip)
	packer.start_file("KGB_Agent-linux-x86_64/KGB_Agent.x86_64")
	packer.write_file("ELF".to_utf8_buffer())
	packer.close_file()
	packer.close()

	var out_good: String = tmp_dir.path_join("out_good")
	var res_good: Dictionary = UpdateInstallerCls.extract_zip_safe(good_zip, out_good)
	var payload_root: String = UpdateInstallerCls.find_payload_root(out_good, "Linux")
	_check(
		bool(res_good.get("ok", false))
		and int(res_good.get("file_count", 0)) == 1
		and payload_root == out_good.path_join("KGB_Agent-linux-x86_64"),
		"extract_zip_safe extracts valid archive and find_payload_root locates payload"
	)

	var evil_zip: String = tmp_dir.path_join("evil.zip")
	var evil_packer: ZIPPacker = ZIPPacker.new()
	evil_packer.open(evil_zip)
	evil_packer.start_file("../escape.txt")
	evil_packer.write_file("pwn".to_utf8_buffer())
	evil_packer.close_file()
	evil_packer.close()

	var res_evil: Dictionary = UpdateInstallerCls.extract_zip_safe(
		evil_zip, tmp_dir.path_join("out_evil")
	)
	_check(
		not bool(res_evil.get("ok", true))
		and str(res_evil.get("error", "")) == "unsafe_zip_path",
		"extract_zip_safe rejects ZipSlip traversal entries"
	)
	UpdateInstallerCls.remove_dir_recursive(tmp_dir)


func _test_helper_scripts_and_install_dir() -> void:
	var linux_sh: String = UpdateInstallerCls.build_linux_script()
	var mac_sh: String = UpdateInstallerCls.build_macos_script()
	var win_bat: String = UpdateInstallerCls.build_windows_script()
	_check(
		linux_sh.contains("chmod +x") and linux_sh.contains("cp -af"),
		"build_linux_script preserves executable bit and copies payload"
	)
	_check(
		mac_sh.contains(".kgb_backup") and mac_sh.contains("open -n"),
		"build_macos_script swaps .app atomically with backup rollback"
	)
	_check(
		win_bat.contains("robocopy") and win_bat.contains("/XD \"clips\""),
		"build_windows_script uses robocopy and preserves clips folder"
	)
	_check(
		UpdateInstallerCls.resolve_install_dir(
			"/Applications/KGB_Agent.app/Contents/MacOS/KGB_Agent", "macOS"
		) == "/Applications/KGB_Agent.app",
		"resolve_install_dir resolves macOS .app bundle root"
	)
	var preflight: Dictionary = UpdateInstallerCls.can_self_update()
	_check(
		not bool(preflight.get("ok", true)) and str(preflight.get("reason", "")) == "editor_mode",
		"can_self_update blocks self-update when running inside Godot Editor/headless"
	)
