extends SceneTree
## Headless unit tests for UpdateChecker asset resolution and UpdateInstaller safety/logic.

const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")
const UpdateInstallerCls = preload("res://scripts/data/update_installer.gd")

var _passed: int = 0
var _failed: int = 0
var _async_started: bool = false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("PASS: %s" % msg)
	else:
		_failed += 1
		printerr("FAIL: %s" % msg)


func _initialize() -> void:
	_test_release_asset_resolution()
	_test_url_validation_hardening()
	_test_asset_name_validation_hardening()
	_test_sha256_parsing_and_verification()
	_test_manifest_signature_verification()
	_test_zip_safe_extraction_and_zipslip()
	_test_zip_extraction_bounds()
	_test_os_payload_signature_guards()
	_test_helper_scripts_and_install_dir()


func _process(_delta: float) -> bool:
	if not _async_started:
		_async_started = true
		_run_async_tests()
	return false


func _run_async_tests() -> void:
	await _test_async_verify_extract_order_and_latency()
	await _test_async_checksum_mismatch()
	await _test_async_zipslip_failure()
	await _test_async_cancel_safety_and_unique_staging()
	await _test_exit_tree_reaps_active_tasks()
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
			},
			{
				"name": "SHA256SUMS.txt.sig",
				"browser_download_url": base + "SHA256SUMS.txt.sig",
				"size": 256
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
		and str(linux_res.get("checksums_sig_url", "")) == base + "SHA256SUMS.txt.sig"
		and int(linux_res.get("asset_size", 0)) == 84000000,
		"evaluate_release_payload resolves Linux ZIP + SHA256SUMS.txt + SHA256SUMS.txt.sig"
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
			},
			{
				"name": "SHA256SUMS.txt.sig",
				"browser_download_url": "https://evil.example/SHA256SUMS.txt.sig",
				"size": 256
			}
		]
	}
	var evil_res: Dictionary = UpdateCheckerCls.evaluate_release_payload(
		"1.3.0", evil_payload, false, "Linux"
	)
	_check(
		str(evil_res.get("asset_url", "")).is_empty()
		and str(evil_res.get("checksums_url", "")).is_empty()
		and str(evil_res.get("checksums_sig_url", "")).is_empty(),
		"evaluate_release_payload rejects untrusted download domains"
	)


func _test_url_validation_hardening() -> void:
	var dl_base: String = "https://github.com/Neo-DannyDeTour/kgb-agent/releases/download/"
	var rel_base: String = "https://github.com/Neo-DannyDeTour/kgb-agent/releases"
	_check(
		UpdateCheckerCls.is_valid_download_url(
			dl_base + "v1.4.0/KGB_Agent-v1.4.0-linux-x86_64.zip"
		)
		and UpdateCheckerCls.is_valid_download_url(
			dl_base + "v1.4.0+build.1/KGB_Agent-v1.4.0-linux-x86_64.zip"
		),
		"is_valid_download_url accepts official release download URLs including semver metadata"
	)
	var bad_download_urls: Array[String] = [
		dl_base,
		dl_base + "v1.4.0/../evil/KGB_Agent-v1.4.0-linux-x86_64.zip",
		dl_base + "v1.4.0/./KGB_Agent-v1.4.0-linux-x86_64.zip",
		dl_base + "v1.4.0/%2e%2e/evil.zip",
		dl_base + "v1.4.0/%2E%2E/evil.zip",
		dl_base + "v1.4.0/%2f/evil.zip",
		dl_base + "v1.4.0/%5c/evil.zip",
		dl_base + "v1.4.0\\evil.zip",
		dl_base + "v1.4.0/KGB_Agent-v1.4.0-linux-x86_64.zip?redirect=https://evil.example",
		dl_base + "v1.4.0/KGB_Agent-v1.4.0-linux-x86_64.zip#frag",
		dl_base + "/v1.4.0/KGB_Agent-v1.4.0-linux-x86_64.zip"
	]
	for bad_url: String in bad_download_urls:
		_check(
			not UpdateCheckerCls.is_valid_download_url(bad_url),
			"is_valid_download_url rejects unsafe download URL: %s" % bad_url
		)

	_check(
		UpdateCheckerCls.is_valid_release_url(rel_base)
		and UpdateCheckerCls.is_valid_release_url(rel_base + "/latest")
		and UpdateCheckerCls.is_valid_release_url(rel_base + "/tag/v1.4.0")
		and UpdateCheckerCls.is_valid_release_url(rel_base + "/tag/v1.4.0+build_1"),
		"is_valid_release_url accepts official GitHub release page URLs"
	)
	var bad_release_urls: Array[String] = [
		rel_base + "-evil/tag/v1.4.0",
		rel_base + "/",
		rel_base + "?redirect=https://evil.example",
		rel_base + "/tag/../evil",
		rel_base + "/tag/./v1.4.0",
		rel_base + "/tag/%2e%2e/evil",
		rel_base + "/tag/%2Fevil",
		rel_base + "/tag/%5Cevil",
		rel_base + "/tag/v1.4.0\\evil",
		rel_base + "/tag/v1.4.0?next=evil",
		rel_base + "/tag/v1.4.0#frag"
	]
	for bad_rel: String in bad_release_urls:
		var res: Dictionary = UpdateCheckerCls.evaluate_release_payload(
			"1.3.0",
			{
				"tag_name": "v1.4.0",
				"draft": false,
				"prerelease": false,
				"html_url": bad_rel,
				"assets": []
			},
			false,
			"Linux"
		)
		_check(
			not UpdateCheckerCls.is_valid_release_url(bad_rel)
			and str(res.get("release_url", "")) == UpdateCheckerCls.RELEASES_FALLBACK_URL,
			"evaluate_release_payload falls back for unsafe html_url: %s" % bad_rel
		)


func _test_asset_name_validation_hardening() -> void:
	var dl_base: String = "https://github.com/Neo-DannyDeTour/kgb-agent/releases/download/v1.4.0/"
	_check(
		UpdateCheckerCls.is_safe_asset_name("KGB_Agent-v1.4.0-linux-x86_64.zip")
		and UpdateCheckerCls.is_safe_asset_name("SHA256SUMS.txt"),
		"is_safe_asset_name accepts normal release asset filenames"
	)
	var bad_names: Array[String] = [
		"",
		".",
		"..",
		"KGB_Agent-../../escape-linux-x86_64.zip",
		"KGB_Agent-..\\escape-linux-x86_64.zip",
		"KGB_Agent-sub/dir-linux-x86_64.zip",
		"KGB_Agent-sub\\dir-linux-x86_64.zip",
		"KGB_Agent-C:drive-linux-x86_64.zip",
		"KGB_Agent-v1.4.0..evil-linux-x86_64.zip",
		"KGB_Agent-v1.4.0\n-linux-x86_64.zip"
	]
	var staging_dir: String = ProjectSettings.globalize_path("user://updates").path_join("1.4.0")
	for bad_name: String in bad_names:
		_check(
			not UpdateCheckerCls.is_safe_asset_name(bad_name),
			"is_safe_asset_name rejects unsafe asset name: %s" % bad_name
		)
		var assets: Array = [
			{
				"name": bad_name,
				"browser_download_url": dl_base + "KGB_Agent-v1.4.0-linux-x86_64.zip",
				"size": 100
			}
		]
		var resolved: Dictionary = UpdateCheckerCls.resolve_release_assets(assets, "Linux")
		_check(
			str(resolved.get("asset_name", "")).is_empty()
			and str(resolved.get("asset_url", "")).is_empty(),
			"resolve_release_assets ignores unsafe asset name: %s" % bad_name
		)
		var status: Dictionary = {
			"latest_version": "1.4.0",
			"asset_name": bad_name,
			"asset_url": dl_base + "KGB_Agent-v1.4.0-linux-x86_64.zip",
			"checksums_url": dl_base + "SHA256SUMS.txt"
		}
		_check(
			not UpdateInstallerCls.is_valid_update_status(status)
			and UpdateInstallerCls.resolve_staging_zip_path(staging_dir, bad_name).is_empty(),
			"UpdateInstaller rejects unsafe asset name: %s" % bad_name
		)

	var valid_status: Dictionary = {
		"latest_version": "1.4.0",
		"asset_name": "KGB_Agent-v1.4.0-linux-x86_64.zip",
		"asset_url": dl_base + "KGB_Agent-v1.4.0-linux-x86_64.zip",
		"checksums_url": dl_base + "SHA256SUMS.txt"
	}
	var valid_zip: String = UpdateInstallerCls.resolve_staging_zip_path(
		staging_dir, "KGB_Agent-v1.4.0-linux-x86_64.zip"
	)
	_check(
		UpdateInstallerCls.is_valid_update_status(valid_status)
		and valid_zip == staging_dir.path_join("KGB_Agent-v1.4.0-linux-x86_64.zip"),
		"UpdateInstaller accepts safe asset name and staging zip path"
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


func _test_manifest_signature_verification() -> void:
	var crypto: Crypto = Crypto.new()
	var active_key: CryptoKey = crypto.generate_rsa(2048)
	var other_key: CryptoKey = crypto.generate_rsa(2048)
	var active_pub: String = active_key.save_to_string(true)
	var other_pub: String = other_key.save_to_string(true)
	var manifest_bytes: PackedByteArray = (
		"%s  KGB_Agent-v1.4.0-linux-x86_64.zip\n" % "a".repeat(64)
	).to_utf8_buffer()
	var hash_ctx: HashingContext = HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(manifest_bytes)
	var digest: PackedByteArray = hash_ctx.finish()
	var valid_sig: PackedByteArray = crypto.sign(
		HashingContext.HASH_SHA256, digest, active_key
	)

	var pinned_single: Array[String] = [active_pub]
	_check(
		UpdateInstallerCls.verify_manifest_signature(manifest_bytes, valid_sig, pinned_single),
		"verify_manifest_signature accepts valid RSA-SHA256 signature"
	)
	var pinned_rotated: Array[String] = [other_pub, active_pub]
	_check(
		UpdateInstallerCls.verify_manifest_signature(manifest_bytes, valid_sig, pinned_rotated),
		"verify_manifest_signature supports pinned key rotation list"
	)
	var tampered_bytes: PackedByteArray = (
		"%s  KGB_Agent-v1.4.0-linux-x86_64.zip\n" % "b".repeat(64)
	).to_utf8_buffer()
	_check(
		not UpdateInstallerCls.verify_manifest_signature(tampered_bytes, valid_sig, pinned_single),
		"verify_manifest_signature rejects tampered manifest bytes"
	)
	_check(
		not UpdateInstallerCls.verify_manifest_signature(
			manifest_bytes, PackedByteArray(), pinned_single
		),
		"verify_manifest_signature rejects missing/empty signature"
	)
	var wrong_keys: Array[String] = [other_pub]
	_check(
		not UpdateInstallerCls.verify_manifest_signature(manifest_bytes, valid_sig, wrong_keys),
		"verify_manifest_signature rejects signature from unpinned key"
	)
	var empty_keys: Array[String] = []
	_check(
		not UpdateInstallerCls.verify_manifest_signature(manifest_bytes, valid_sig, empty_keys),
		"verify_manifest_signature fails closed when pinned key list is empty"
	)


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


func _test_zip_extraction_bounds() -> void:
	var tmp_dir: String = ProjectSettings.globalize_path("user://test_auto_updater_zip_bounds")
	UpdateInstallerCls.remove_dir_recursive(tmp_dir)
	DirAccess.make_dir_recursive_absolute(tmp_dir)

	var many_zip: String = tmp_dir.path_join("many.zip")
	var many_packer: ZIPPacker = ZIPPacker.new()
	many_packer.open(many_zip)
	for i: int in range(5):
		many_packer.start_file("pkg/file_%d.txt" % i)
		many_packer.write_file("ok".to_utf8_buffer())
		many_packer.close_file()
	many_packer.close()

	var res_entries: Dictionary = UpdateInstallerCls.extract_zip_safe(
		many_zip, tmp_dir.path_join("out_entries"), {"max_entries": 3}
	)
	_check(
		not bool(res_entries.get("ok", true))
		and str(res_entries.get("error", "")) == "zip_entry_limit",
		"extract_zip_safe rejects ZIP exceeding max_entries cap"
	)

	var big_entry_zip: String = tmp_dir.path_join("big_entry.zip")
	var big_packer: ZIPPacker = ZIPPacker.new()
	big_packer.open(big_entry_zip)
	big_packer.start_file("pkg/large.bin")
	big_packer.write_file("x".repeat(256).to_utf8_buffer())
	big_packer.close_file()
	big_packer.close()

	var res_entry_size: Dictionary = UpdateInstallerCls.extract_zip_safe(
		big_entry_zip, tmp_dir.path_join("out_entry_size"), {"max_entry_bytes": 64}
	)
	_check(
		not bool(res_entry_size.get("ok", true))
		and str(res_entry_size.get("error", "")) == "zip_entry_too_large",
		"extract_zip_safe rejects ZIP entry exceeding per-entry byte cap"
	)

	var multi_zip: String = tmp_dir.path_join("multi.zip")
	var multi_packer: ZIPPacker = ZIPPacker.new()
	multi_packer.open(multi_zip)
	multi_packer.start_file("pkg/part1.bin")
	multi_packer.write_file("a".repeat(60).to_utf8_buffer())
	multi_packer.close_file()
	multi_packer.start_file("pkg/part2.bin")
	multi_packer.write_file("b".repeat(60).to_utf8_buffer())
	multi_packer.close_file()
	multi_packer.close()

	var res_total_size: Dictionary = UpdateInstallerCls.extract_zip_safe(
		multi_zip,
		tmp_dir.path_join("out_total_size"),
		{"max_entry_bytes": 80, "max_total_bytes": 100}
	)
	_check(
		not bool(res_total_size.get("ok", true))
		and str(res_total_size.get("error", "")) == "zip_total_too_large",
		"extract_zip_safe rejects ZIP exceeding cumulative uncompressed byte cap"
	)

	var res_archive_size: Dictionary = UpdateInstallerCls.extract_zip_safe(
		multi_zip, tmp_dir.path_join("out_archive_size"), {"max_archive_bytes": 64}
	)
	_check(
		not bool(res_archive_size.get("ok", true))
		and str(res_archive_size.get("error", "")) == "zip_archive_too_large",
		"extract_zip_safe rejects ZIP exceeding max_archive_bytes cap"
	)
	UpdateInstallerCls.remove_dir_recursive(tmp_dir)


func _test_os_payload_signature_guards() -> void:
	var empty_res: Dictionary = UpdateInstallerCls.verify_extracted_payload_signature("", "Linux")
	_check(
		not bool(empty_res.get("ok", true))
		and str(empty_res.get("error", "")) == "empty_payload_root",
		"verify_extracted_payload_signature rejects empty payload root"
	)
	var unsup_res: Dictionary = UpdateInstallerCls.verify_extracted_payload_signature(
		"/tmp", "Android"
	)
	_check(
		not bool(unsup_res.get("ok", true))
		and str(unsup_res.get("error", "")) == "unsupported_os",
		"verify_extracted_payload_signature rejects unsupported OS"
	)
	var mac_missing: Dictionary = UpdateInstallerCls.verify_extracted_payload_signature(
		"/tmp/nonexistent_kgb_agent.app", "macOS"
	)
	_check(
		not bool(mac_missing.get("ok", true))
		and str(mac_missing.get("error", "")) == "missing_macos_bundle",
		"verify_extracted_payload_signature rejects missing macOS .app bundle"
	)
	var win_missing: Dictionary = UpdateInstallerCls.verify_extracted_payload_signature(
		"/tmp/nonexistent_kgb_agent_win", "Windows"
	)
	_check(
		not bool(win_missing.get("ok", true))
		and str(win_missing.get("error", "")) == "missing_windows_exe",
		"verify_extracted_payload_signature rejects missing Windows .exe"
	)


func _test_helper_scripts_and_install_dir() -> void:
	var linux_sh: String = UpdateInstallerCls.build_linux_script()
	var mac_sh: String = UpdateInstallerCls.build_macos_script()
	var win_ps1: String = UpdateInstallerCls.build_windows_script()
	_check(
		linux_sh.contains("chmod +x") and linux_sh.contains("cp -af"),
		"build_linux_script preserves executable bit and copies payload"
	)
	_check(
		mac_sh.contains(".kgb_backup") and mac_sh.contains("open -n"),
		"build_macos_script swaps .app atomically with backup rollback"
	)
	_check(
		win_ps1.contains("param(")
		and win_ps1.contains("[int]$PidToWait")
		and win_ps1.contains("[string]$PayloadDir")
		and win_ps1.contains("[string]$InstallDir")
		and win_ps1.contains("[string]$ExecPath")
		and win_ps1.contains("[string]$StagingDir"),
		"build_windows_script defines typed PowerShell param() arguments"
	)
	_check(
		win_ps1.contains(
			"Wait-Process -Id $PidToWait -Timeout 30 -ErrorAction SilentlyContinue"
		)
		and win_ps1.contains(
			"& robocopy $PayloadDir $InstallDir /E /IS /IT /R:5 /W:1 /XD \"clips\" | Out-Null"
		)
		and win_ps1.contains(
			"Start-Process -FilePath $ExecPath -WorkingDirectory $InstallDir"
		)
		and win_ps1.contains(
			"Remove-Item -LiteralPath $StagingDir -Recurse -Force -ErrorAction SilentlyContinue"
		)
		and win_ps1.contains(
			"Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue"
		)
		and not win_ps1.contains("@echo off")
		and not win_ps1.contains("rmdir /S /Q"),
		"build_windows_script uses PowerShell wait, robocopy, relaunch, and safe cleanup"
	)
	_test_windows_path_normalization_and_args()
	_test_windows_install_dir_and_payload_root()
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


func _test_windows_path_normalization_and_args() -> void:
	_check(
		UpdateInstallerCls.normalize_windows_path("") == "",
		"normalize_windows_path returns empty string for empty input"
	)
	_check(
		UpdateInstallerCls.normalize_windows_path("C:/Games/KGB_Agent/")
		== "C:\\Games\\KGB_Agent",
		"normalize_windows_path converts slashes and strips trailing backslash"
	)
	_check(
		UpdateInstallerCls.normalize_windows_path("C:/Users//Alice///AppData\\\\KGB Agent///")
		== "C:\\Users\\Alice\\AppData\\KGB Agent",
		"normalize_windows_path collapses duplicate internal separators"
	)
	_check(
		UpdateInstallerCls.normalize_windows_path("C:/") == "C:\\"
		and UpdateInstallerCls.normalize_windows_path("C:\\") == "C:\\"
		and UpdateInstallerCls.normalize_windows_path("C:///") == "C:\\",
		"normalize_windows_path preserves Windows drive root trailing backslash"
	)
	_check(
		UpdateInstallerCls.normalize_windows_path("//fileserver//share///KGB Agent//")
		== "\\\\fileserver\\share\\KGB Agent"
		and UpdateInstallerCls.normalize_windows_path("\\\\fileserver\\\\share\\dir\\")
		== "\\\\fileserver\\share\\dir",
		"normalize_windows_path preserves UNC prefix while collapsing duplicates"
	)

	var unspaced_args: PackedStringArray = UpdateInstallerCls.build_windows_launch_args(
		"C:/Users/Dev/AppData/Roaming/KGB/updates/apply_update_42.ps1",
		"42",
		"C:/Users/Dev/AppData/Roaming/KGB/updates/v1.4/extracted/KGB_Agent/",
		"C:/Games/KGB_Agent/",
		"C:/Games/KGB_Agent/KGB_Agent.exe",
		"C:/Users/Dev/AppData/Roaming/KGB/updates/v1.4/"
	)
	var exp_script: String = "C:\\Users\\Dev\\AppData\\Roaming\\KGB\\updates\\apply_update_42.ps1"
	var exp_payload: String = (
		"C:\\Users\\Dev\\AppData\\Roaming\\KGB\\updates\\v1.4\\extracted\\KGB_Agent"
	)
	_check(
		unspaced_args.size() == 13
		and unspaced_args[0] == "-NoProfile"
		and unspaced_args[1] == "-NonInteractive"
		and unspaced_args[2] == "-WindowStyle"
		and unspaced_args[3] == "Hidden"
		and unspaced_args[4] == "-ExecutionPolicy"
		and unspaced_args[5] == "Bypass"
		and unspaced_args[6] == "-File"
		and unspaced_args[7] == exp_script
		and unspaced_args[8] == "42"
		and unspaced_args[9] == exp_payload
		and unspaced_args[10] == "C:\\Games\\KGB_Agent"
		and unspaced_args[11] == "C:\\Games\\KGB_Agent\\KGB_Agent.exe"
		and unspaced_args[12] == "C:\\Users\\Dev\\AppData\\Roaming\\KGB\\updates\\v1.4",
		"build_windows_launch_args formats PowerShell flags and unspaced paths"
	)

	var spaced_meta_args: PackedStringArray = UpdateInstallerCls.build_windows_launch_args(
		"C:/Users/Alice & Bob/%TEMP%/^test!/apply_update_99.ps1",
		"99",
		"C:/Users/Alice & Bob/%TEMP%/^test!/stage (1)/payload/",
		"C:/Program Files (x86)/KGB & Agent/!v1^/",
		"C:/Program Files (x86)/KGB & Agent/!v1^/KGB_Agent.exe",
		"C:/Users/Alice & Bob/%TEMP%/^test!/stage (1)//"
	)
	_check(
		spaced_meta_args[7] == "C:\\Users\\Alice & Bob\\%TEMP%\\^test!\\apply_update_99.ps1"
		and spaced_meta_args[9] == "C:\\Users\\Alice & Bob\\%TEMP%\\^test!\\stage (1)\\payload"
		and spaced_meta_args[10] == "C:\\Program Files (x86)\\KGB & Agent\\!v1^"
		and spaced_meta_args[11] == "C:\\Program Files (x86)\\KGB & Agent\\!v1^\\KGB_Agent.exe"
		and spaced_meta_args[12] == "C:\\Users\\Alice & Bob\\%TEMP%\\^test!\\stage (1)"
		and not spaced_meta_args[9].ends_with("\\")
		and not spaced_meta_args[10].ends_with("\\")
		and not spaced_meta_args[12].ends_with("\\"),
		"build_windows_launch_args preserves spaces and batch metacharacters without trailing slash"
	)

	var unicode_args: PackedStringArray = UpdateInstallerCls.build_windows_launch_args(
		"C:/Users/Иван/AppData/KGB/apply_update_12.ps1",
		"12",
		"C:/Users/Иван/AppData/KGB/stage/payload/",
		"C:/Users/Иван/Apps/KGB Agent/",
		"C:/Users/Иван/Apps/KGB Agent/KGB_Agent.exe",
		"C:/Users/Иван/AppData/KGB/stage/"
	)
	_check(
		unicode_args[7] == "C:\\Users\\Иван\\AppData\\KGB\\apply_update_12.ps1"
		and unicode_args[10] == "C:\\Users\\Иван\\Apps\\KGB Agent"
		and unicode_args[11] == "C:\\Users\\Иван\\Apps\\KGB Agent\\KGB_Agent.exe",
		"build_windows_launch_args preserves non-ASCII Unicode paths"
	)

	var root_args: PackedStringArray = UpdateInstallerCls.build_windows_launch_args(
		"C:/updates/apply_update_7.ps1",
		"7",
		"D:/",
		"C:/",
		"C:/KGB_Agent.exe",
		"C:/updates/stage/"
	)
	_check(
		root_args[9] == "D:\\"
		and root_args[10] == "C:\\"
		and root_args[12] == "C:\\updates\\stage",
		"build_windows_launch_args preserves drive root backslashes for robocopy safety"
	)


func _test_windows_install_dir_and_payload_root() -> void:
	var win_exec: String = "C:/Program Files/KGB Agent/KGB_Agent.exe"
	var win_install: String = UpdateInstallerCls.resolve_install_dir(win_exec, "Windows")
	_check(
		win_install == "C:/Program Files/KGB Agent"
		and UpdateInstallerCls.normalize_windows_path(win_install)
		== "C:\\Program Files\\KGB Agent",
		"resolve_install_dir resolves Windows install directory from executable path"
	)

	var tmp_root: String = ProjectSettings.globalize_path("user://test_auto_updater_win_payload")
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
	var direct_dir: String = tmp_root.path_join("direct")
	var nested_dir: String = tmp_root.path_join("nested")
	var nested_sub: String = nested_dir.path_join("KGB_Agent-windows-x86_64")
	DirAccess.make_dir_recursive_absolute(direct_dir)
	DirAccess.make_dir_recursive_absolute(nested_sub)

	var direct_exe_path: String = direct_dir.path_join("KGB_Agent.exe")
	var direct_exe: FileAccess = FileAccess.open(direct_exe_path, FileAccess.WRITE)
	direct_exe.store_string("MZ")
	direct_exe.close()
	var nested_exe_path: String = nested_sub.path_join("KGB_Agent.exe")
	var nested_exe: FileAccess = FileAccess.open(nested_exe_path, FileAccess.WRITE)
	nested_exe.store_string("MZ")
	nested_exe.close()

	_check(
		UpdateInstallerCls.find_payload_root(direct_dir, "Windows") == direct_dir,
		"find_payload_root locates direct Windows KGB_Agent.exe payload"
	)
	_check(
		UpdateInstallerCls.find_payload_root(nested_dir, "Windows") == nested_sub,
		"find_payload_root locates nested Windows KGB_Agent.exe payload"
	)
	UpdateInstallerCls.remove_dir_recursive(tmp_root)


func _wait_until(predicate: Callable, max_frames: int = 600) -> bool:
	for _i: int in range(max_frames):
		if bool(predicate.call()):
			return true
		await process_frame
	return bool(predicate.call())


func _make_multi_mb_zip(zip_path: String, megabytes: int) -> void:
	var chunk: PackedByteArray = PackedByteArray()
	chunk.resize(65536)
	var state: int = 1337
	for i: int in range(chunk.size()):
		state = (state * 1103515245 + 12345) & 0x7fffffff
		chunk[i] = (state >> 16) & 0xff
	var packer: ZIPPacker = ZIPPacker.new()
	packer.open(zip_path)
	var blocks_per_mb: int = 16
	for mb: int in range(megabytes):
		packer.start_file("payload/blob_%02d.bin" % mb)
		for b: int in range(blocks_per_mb):
			chunk[0] = (mb * 17 + b) & 0xff
			packer.write_file(chunk)
		packer.close_file()
	packer.close()


func _make_installer() -> UpdateInstaller:
	var installer: UpdateInstaller = UpdateInstallerCls.new()
	root.add_child(installer)
	return installer


func _free_installer(installer: UpdateInstaller) -> void:
	if installer.get_parent() != null:
		installer.get_parent().remove_child(installer)
	installer.free()


func _test_async_verify_extract_order_and_latency() -> void:
	var tmp_root: String = ProjectSettings.globalize_path("user://test_auto_updater_async_mb")
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
	var staging_dir: String = tmp_root.path_join("stage_1")
	DirAccess.make_dir_recursive_absolute(staging_dir)
	var zip_path: String = staging_dir.path_join("KGB_Agent-v1.4.0-linux-x86_64.zip")
	_make_multi_mb_zip(zip_path, 4)
	var expected_sha: String = FileAccess.get_sha256(zip_path)

	var installer: UpdateInstaller = _make_installer()
	var stages: Array[String] = []
	var fail_info: Dictionary = {"code": "", "detail": ""}
	installer.progress_changed.connect(func(stage: String, _pct: float) -> void:
		stages.append(stage)
	)
	installer.update_failed.connect(func(code: String, detail: String) -> void:
		fail_info["code"] = code
		fail_info["detail"] = detail
	)

	installer._stage = UpdateInstallerCls.Stage.DOWNLOADING_ARCHIVE
	installer._staging_dir = staging_dir
	installer._zip_path = zip_path
	installer._expected_sha256 = expected_sha
	installer._asset_name = "KGB_Agent-v1.4.0-linux-x86_64.zip"

	var t0: int = Time.get_ticks_usec()
	installer._handle_archive_completed(HTTPRequest.RESULT_SUCCESS, 200)
	var dispatch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	_check(
		dispatch_ms < 50.0,
		"_handle_archive_completed returns non-blockingly (%.2f ms)" % dispatch_ms
	)
	_check(
		stages.size() == 1 and stages[0] == "verifying",
		"verifying stage emitted before worker extraction begins"
	)

	var finished: bool = await _wait_until(func() -> bool:
		return not str(fail_info.get("code", "")).is_empty()
	)
	_check(finished, "async verify+extract completes within timeout")
	_check(
		stages.size() == 2 and stages[0] == "verifying" and stages[1] == "extracting",
		"progress_changed emits verifying then extracting in order"
	)
	_check(
		str(fail_info.get("code", "")) == "invalid_archive",
		"missing OS payload marker emits invalid_archive error code"
	)

	var cleaned: bool = await _wait_until(func() -> bool:
		return (
			not DirAccess.dir_exists_absolute(staging_dir)
			and installer._active_task_ids.is_empty()
		)
	)
	_check(cleaned, "failed install cleans staging dir in background and reaps worker tasks")
	_free_installer(installer)
	UpdateInstallerCls.remove_dir_recursive(tmp_root)


func _test_async_checksum_mismatch() -> void:
	var tmp_root: String = ProjectSettings.globalize_path("user://test_auto_updater_async_sha")
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
	var staging_dir: String = tmp_root.path_join("stage_sha")
	DirAccess.make_dir_recursive_absolute(staging_dir)
	var zip_path: String = staging_dir.path_join("bad_hash.zip")
	var f: FileAccess = FileAccess.open(zip_path, FileAccess.WRITE)
	f.store_string("corrupted-release-archive")
	f.close()

	var installer: UpdateInstaller = _make_installer()
	var stages: Array[String] = []
	var fail_info: Dictionary = {"code": "", "detail": ""}
	installer.progress_changed.connect(func(stage: String, _pct: float) -> void:
		stages.append(stage)
	)
	installer.update_failed.connect(func(code: String, detail: String) -> void:
		fail_info["code"] = code
		fail_info["detail"] = detail
	)

	installer._stage = UpdateInstallerCls.Stage.DOWNLOADING_ARCHIVE
	installer._staging_dir = staging_dir
	installer._zip_path = zip_path
	installer._expected_sha256 = "0".repeat(64)
	installer._asset_name = "bad_hash.zip"
	installer._handle_archive_completed(HTTPRequest.RESULT_SUCCESS, 200)

	var finished: bool = await _wait_until(func() -> bool:
		return not str(fail_info.get("code", "")).is_empty()
	)
	_check(
		finished
		and str(fail_info.get("code", "")) == "checksum_mismatch"
		and str(fail_info.get("detail", "")) == "bad_hash.zip"
		and stages.size() == 1
		and stages[0] == "verifying",
		"async checksum mismatch emits checksum_mismatch without entering extracting"
	)
	var cleaned: bool = await _wait_until(func() -> bool:
		return not DirAccess.dir_exists_absolute(staging_dir)
	)
	_check(cleaned, "checksum mismatch cleans staging directory in background")
	_free_installer(installer)
	UpdateInstallerCls.remove_dir_recursive(tmp_root)


func _test_async_zipslip_failure() -> void:
	var tmp_root: String = ProjectSettings.globalize_path("user://test_auto_updater_async_slip")
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
	var staging_dir: String = tmp_root.path_join("stage_slip")
	DirAccess.make_dir_recursive_absolute(staging_dir)
	var zip_path: String = staging_dir.path_join("evil.zip")
	var packer: ZIPPacker = ZIPPacker.new()
	packer.open(zip_path)
	packer.start_file("../escape.txt")
	packer.write_file("pwn".to_utf8_buffer())
	packer.close_file()
	packer.close()

	var installer: UpdateInstaller = _make_installer()
	var stages: Array[String] = []
	var fail_info: Dictionary = {"code": "", "detail": ""}
	installer.progress_changed.connect(func(stage: String, _pct: float) -> void:
		stages.append(stage)
	)
	installer.update_failed.connect(func(code: String, detail: String) -> void:
		fail_info["code"] = code
		fail_info["detail"] = detail
	)

	installer._stage = UpdateInstallerCls.Stage.DOWNLOADING_ARCHIVE
	installer._staging_dir = staging_dir
	installer._zip_path = zip_path
	installer._expected_sha256 = FileAccess.get_sha256(zip_path)
	installer._asset_name = "evil.zip"
	installer._handle_archive_completed(HTTPRequest.RESULT_SUCCESS, 200)

	var finished: bool = await _wait_until(func() -> bool:
		return not str(fail_info.get("code", "")).is_empty()
	)
	_check(
		finished
		and str(fail_info.get("code", "")) == "extract_failed"
		and str(fail_info.get("detail", "")) == "unsafe_zip_path"
		and stages.size() == 2
		and stages[0] == "verifying"
		and stages[1] == "extracting",
		"async ZipSlip archive emits extract_failed with unsafe_zip_path detail"
	)
	var cleaned: bool = await _wait_until(func() -> bool:
		return not DirAccess.dir_exists_absolute(staging_dir)
	)
	_check(cleaned, "ZipSlip failure cleans staging directory in background")
	_free_installer(installer)
	UpdateInstallerCls.remove_dir_recursive(tmp_root)


func _test_async_cancel_safety_and_unique_staging() -> void:
	var installer: UpdateInstaller = _make_installer()
	var dir_a: String = installer._prepare_unique_staging_dir("1.4.0")
	var dir_b: String = installer._prepare_unique_staging_dir("1.4.0")
	_check(
		dir_a != dir_b and not dir_a.is_empty() and not dir_b.is_empty(),
		"start_update staging paths are unique across attempts"
	)

	var tmp_root: String = ProjectSettings.globalize_path("user://test_auto_updater_async_cancel")
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
	var staging_dir: String = tmp_root.path_join("stage_cancel")
	DirAccess.make_dir_recursive_absolute(staging_dir)
	var zip_path: String = staging_dir.path_join("cancel.zip")
	_make_multi_mb_zip(zip_path, 4)

	var stages: Array[String] = []
	var fail_count: Array[int] = [0]
	installer.progress_changed.connect(func(stage: String, _pct: float) -> void:
		stages.append(stage)
	)
	installer.update_failed.connect(func(_code: String, _detail: String) -> void:
		fail_count[0] += 1
	)

	installer._stage = UpdateInstallerCls.Stage.DOWNLOADING_ARCHIVE
	installer._staging_dir = staging_dir
	installer._zip_path = zip_path
	installer._expected_sha256 = FileAccess.get_sha256(zip_path)
	installer._asset_name = "cancel.zip"
	installer._handle_archive_completed(HTTPRequest.RESULT_SUCCESS, 200)

	var t0: int = Time.get_ticks_usec()
	installer.cancel()
	var cancel_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_check(
		cancel_ms < 50.0 and not installer.is_busy(),
		"cancel() returns non-blockingly (%.2f ms) and resets busy state" % cancel_ms
	)

	var settled: bool = await _wait_until(func() -> bool:
		return (
			not DirAccess.dir_exists_absolute(staging_dir)
			and installer._active_task_ids.is_empty()
		)
	)
	_check(
		settled and stages.size() == 1 and stages[0] == "verifying" and fail_count[0] == 0,
		"cancel suppresses stale extracting/failure callbacks and cleans staging dir"
	)
	_free_installer(installer)
	UpdateInstallerCls.remove_dir_recursive(tmp_root)


func _test_exit_tree_reaps_active_tasks() -> void:
	var tmp_root: String = ProjectSettings.globalize_path("user://test_auto_updater_async_exit")
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
	var staging_dir: String = tmp_root.path_join("stage_exit")
	DirAccess.make_dir_recursive_absolute(staging_dir)
	var zip_path: String = staging_dir.path_join("exit.zip")
	_make_multi_mb_zip(zip_path, 2)

	var installer: UpdateInstaller = _make_installer()
	installer._stage = UpdateInstallerCls.Stage.DOWNLOADING_ARCHIVE
	installer._staging_dir = staging_dir
	installer._zip_path = zip_path
	installer._expected_sha256 = FileAccess.get_sha256(zip_path)
	installer._asset_name = "exit.zip"
	installer._handle_archive_completed(HTTPRequest.RESULT_SUCCESS, 200)

	root.remove_child(installer)
	_check(
		installer._active_task_ids.is_empty(),
		"_exit_tree reaps all active WorkerThreadPool tasks on teardown"
	)
	installer.free()
	await process_frame
	UpdateInstallerCls.remove_dir_recursive(tmp_root)
