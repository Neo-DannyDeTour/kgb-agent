## Headless unit & integration tests for 1-click media pack GitHub release downloader.
extends SceneTree

const TEST_TMP_DIR: String = "user://__test_media_pack_1click"
const TEST_CLIP_NAME: String = "__test_1click_beat_clip.mp4"
const TEST_TMP_ZIP: String = "user://__test_1click_dl.tmp.zip"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_suite()
	return false


func _run_suite() -> void:
	await _run_all_tests()
	_cleanup_temp_files()
	print("=== Media Pack 1-Click Suite: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	_test_parse_release_asset_valid()
	_test_parse_release_asset_rejected()
	_test_progress_and_cleanup_helpers()
	_test_pending_loc_json()
	await _test_video_clip_player_1click_ui_and_flows()


func _test_parse_release_asset_valid() -> void:
	var gh_url: String = (
		"https://github.com/Neo-DannyDeTour/kgb-agent/releases/download/"
		+ "v1.4.0/KGB_Agent-media-pack-clips.zip"
	)
	var gh_json: Dictionary = {
		"assets": [
			{
				"name": "SHA256SUMS.txt",
				"browser_download_url": "https://github.com/foo/bar/SHA256SUMS.txt",
				"size": 128
			},
			{
				"name": "KGB_Agent-media-pack-clips.zip",
				"browser_download_url": gh_url,
				"size": 52428800
			}
		]
	}
	var res: Dictionary = MediaStoreHelper.parse_media_pack_release_asset(gh_json)
	_check(
		bool(res.get("ok", false))
		and str(res.get("url", "")) == gh_url
		and int(res.get("size", 0)) == 52428800
		and str(res.get("error", "")).is_empty(),
		"parse_media_pack_release_asset accepts valid github.com HTTPS asset"
	)

	var obj_url: String = (
		"https://objects.githubusercontent.com/github-production-release-asset-123/pack.zip"
	)
	var obj_json: Dictionary = {
		"assets": [
			{
				"name": "custom_pack.zip",
				"browser_download_url": obj_url,
				"size": 1024
			}
		]
	}
	var obj_res: Dictionary = MediaStoreHelper.parse_media_pack_release_asset(
		obj_json, "custom_pack.zip"
	)
	_check(
		bool(obj_res.get("ok", false))
		and str(obj_res.get("url", "")) == obj_url
		and int(obj_res.get("size", 0)) == 1024,
		"parse_media_pack_release_asset accepts objects.githubusercontent.com HTTPS asset"
	)


func _test_parse_release_asset_rejected() -> void:
	var no_assets: Dictionary = MediaStoreHelper.parse_media_pack_release_asset({})
	_check(
		not bool(no_assets.get("ok", true))
		and str(no_assets.get("error", "")) == "missing_asset",
		"parse_media_pack_release_asset returns missing_asset when assets key absent"
	)

	var wrong_name: Dictionary = MediaStoreHelper.parse_media_pack_release_asset({
		"assets": [{
			"name": "other.zip",
			"browser_download_url": "https://github.com/Neo-DannyDeTour/kgb-agent/other.zip",
			"size": 10
		}]
	})
	_check(
		not bool(wrong_name.get("ok", true))
		and str(wrong_name.get("error", "")) == "missing_asset",
		"parse_media_pack_release_asset returns missing_asset when filename mismatches"
	)

	var bad_urls: Array[String] = [
		"https://evil.example.com/KGB_Agent-media-pack-clips.zip",
		"https://github.com.evil.com/KGB_Agent-media-pack-clips.zip",
		"http://github.com/Neo-DannyDeTour/kgb-agent/pack.zip",
		"http://objects.githubusercontent.com/pack.zip",
		"javascript:alert(1)",
		"https://github.com/bad url/pack.zip",
		""
	]
	for bad_url: String in bad_urls:
		var bad_res: Dictionary = MediaStoreHelper.parse_media_pack_release_asset({
			"assets": [{
				"name": "KGB_Agent-media-pack-clips.zip",
				"browser_download_url": bad_url,
				"size": 10
			}]
		})
		_check(
			not bool(bad_res.get("ok", true))
			and str(bad_res.get("error", "")) == "untrusted_url",
			"parse_media_pack_release_asset rejects untrusted/non-TLS URL: %s" % bad_url
		)


func _test_progress_and_cleanup_helpers() -> void:
	_check(
		MediaStoreHelper.format_download_progress(0, 0) == "0.0 MB",
		"format_download_progress handles unknown total"
	)
	_check(
		MediaStoreHelper.format_download_progress(5242880, 10485760) == "5.0 / 10.0 MB",
		"format_download_progress formats MB ratio"
	)

	var tmp_abs: String = ProjectSettings.globalize_path(TEST_TMP_ZIP)
	var f: FileAccess = FileAccess.open(tmp_abs, FileAccess.WRITE)
	f.store_string("partial")
	f.close()
	_check(FileAccess.file_exists(tmp_abs), "Created temp download archive")
	MediaStoreHelper.cleanup_media_pack_tmp(TEST_TMP_ZIP)
	_check(not FileAccess.file_exists(tmp_abs), "cleanup_media_pack_tmp deletes archive")
	MediaStoreHelper.cleanup_media_pack_tmp(TEST_TMP_ZIP)
	_check(true, "cleanup_media_pack_tmp is idempotent when file missing")


func _test_pending_loc_json() -> void:
	var path: String = "res://tools/loc_pending_media_pack.json"
	_check(FileAccess.file_exists(path), "tools/loc_pending_media_pack.json exists")
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	_check(parsed is Dictionary, "loc_pending_media_pack.json parses as Dictionary")
	if not (parsed is Dictionary):
		return
	var dict: Dictionary = parsed as Dictionary
	var expected_keys: Array[String] = [
		"install_media_pack_btn", "cancel_media_pack_btn",
		"media_pack_checking_release", "media_pack_downloading_fmt",
		"media_pack_download_cancelled", "media_pack_asset_missing",
		"media_pack_download_failed", "media_pack_untrusted_url",
		"media_pack_rate_limited"
	]
	for k: String in expected_keys:
		var entry_var: Variant = dict.get(k)
		var ok: bool = false
		if entry_var is Dictionary:
			var entry: Dictionary = entry_var as Dictionary
			ok = (
				not str(entry.get("en", "")).strip_edges().is_empty()
				and not str(entry.get("ru", "")).strip_edges().is_empty()
			)
		_check(ok, "loc_pending_media_pack.json has valid EN/RU for '%s'" % k)


func _test_video_clip_player_1click_ui_and_flows() -> void:
	var packed: Resource = ResourceLoader.load("res://scenes/ui/video_clip_player.tscn")
	_check(packed is PackedScene, "video_clip_player.tscn loads")
	if not (packed is PackedScene):
		return
	var player: Control = (packed as PackedScene).instantiate() as Control
	root.add_child(player)

	var ov: Node = player.get_node("MainVBox/VideoFrame/FallbackOverlay")
	var install_btn: Button = ov.get_node_or_null(
		"MediaPackActionsRow/InstallMediaPackBtn"
	) as Button
	var progress_row: Control = ov.get_node_or_null("MediaPackProgressRow") as Control
	var progress_bar: ProgressBar = ov.get_node_or_null(
		"MediaPackProgressRow/MediaPackProgress"
	) as ProgressBar
	var cancel_btn: Button = ov.get_node_or_null(
		"MediaPackProgressRow/CancelMediaPackBtn"
	) as Button
	var http: HTTPRequest = player.get_node_or_null("MediaPackHTTPRequest") as HTTPRequest
	var timer: Timer = player.get_node_or_null("MediaPackPollTimer") as Timer
	_check(
		install_btn != null and progress_row != null and progress_bar != null
		and cancel_btn != null and http != null and timer != null,
		"VideoClipPlayer exposes 1-click install, progress bar, cancel, HTTPRequest, and Timer"
	)
	_check(
		http.use_threads and http.accept_gzip,
		"MediaPackHTTPRequest enables use_threads and accept_gzip"
	)

	var default_tmp_abs: String = ProjectSettings.globalize_path(
		MediaStoreHelper.MEDIA_PACK_TMP_ZIP_PATH
	)
	var tf: FileAccess = FileAccess.open(default_tmp_abs, FileAccess.WRITE)
	tf.store_string("partial zip")
	tf.close()
	player.set(&"_pack_dl_phase", 2)
	player.call(&"_on_cancel_media_pack_pressed")
	_check(
		not FileAccess.file_exists(default_tmp_abs)
		and not progress_row.visible
		and not install_btn.disabled
		and str(player.get(&"_fallback_loc_key")) == "media_pack_download_cancelled",
		"Cancel deletes .tmp.zip, hides progress row, re-enables buttons, sets cancelled state"
	)

	var missing_body: PackedByteArray = JSON.stringify({"assets": []}).to_utf8_buffer()
	player.set(&"_pack_dl_phase", 1)
	player.call(&"_handle_media_pack_metadata_response", HTTPRequest.RESULT_SUCCESS, 200, missing_body)
	_check(
		str(player.get(&"_fallback_loc_key")) == "media_pack_asset_missing"
		and not install_btn.disabled,
		"Missing asset on latest release shows media_pack_asset_missing and re-enables buttons"
	)

	var evil_body: PackedByteArray = JSON.stringify({
		"assets": [{
			"name": "KGB_Agent-media-pack-clips.zip",
			"browser_download_url": "https://evil.example/pack.zip",
			"size": 99
		}]
	}).to_utf8_buffer()
	player.set(&"_pack_dl_phase", 1)
	player.call(&"_handle_media_pack_metadata_response", HTTPRequest.RESULT_SUCCESS, 200, evil_body)
	_check(
		str(player.get(&"_fallback_loc_key")) == "media_pack_untrusted_url",
		"Untrusted download URL sets media_pack_untrusted_url"
	)

	player.set(&"_pack_dl_phase", 1)
	player.call(
		&"_handle_media_pack_metadata_response",
		HTTPRequest.RESULT_SUCCESS,
		429,
		PackedByteArray()
	)
	_check(
		str(player.get(&"_fallback_loc_key")) == "media_pack_rate_limited",
		"HTTP 429 sets media_pack_rate_limited"
	)

	var abs_tmp: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	DirAccess.make_dir_recursive_absolute(abs_tmp)
	_write_zip(default_tmp_abs, {
		"assets/clips/" + TEST_CLIP_NAME: "MP4_1CLICK_DATA".to_utf8_buffer()
	})
	player.set(&"_delete_tmp_after_import", true)
	player.call(&"_start_media_pack_import", MediaStoreHelper.MEDIA_PACK_TMP_ZIP_PATH)
	var done: bool = await _wait_until(
		func() -> bool: return not bool(player.get(&"_is_converting")),
		10000
	)
	var extracted_abs: String = ProjectSettings.globalize_path(
		"user://assets/clips/" + TEST_CLIP_NAME
	)
	_check(
		done
		and FileAccess.file_exists(extracted_abs)
		and not FileAccess.file_exists(default_tmp_abs),
		"Post-download extraction installs clip into user://assets/clips/ and deletes .tmp.zip"
	)

	var res_clip: String = "res://assets/clips/" + TEST_CLIP_NAME
	_check(
		MediaStoreHelper.resolve_media_path(res_clip).simplify_path()
		== extracted_abs.simplify_path(),
		"Extracted 1-click clip resolves via MediaStoreHelper.resolve_media_path"
	)

	root.remove_child(player)
	player.free()


func _write_zip(zip_abs: String, entries: Dictionary) -> void:
	var packer: ZIPPacker = ZIPPacker.new()
	if packer.open(zip_abs) != OK:
		return
	for entry_name: Variant in entries.keys():
		packer.start_file(str(entry_name))
		packer.write_file(entries[entry_name] as PackedByteArray)
		packer.close_file()
	packer.close()


func _wait_until(predicate: Callable, timeout_ms: int) -> bool:
	var start_ms: int = Time.get_ticks_msec()
	while not bool(predicate.call()):
		if Time.get_ticks_msec() - start_ms > timeout_ms:
			return false
		await process_frame
	return true


func _cleanup_temp_files() -> void:
	MediaStoreHelper.cleanup_media_pack_tmp(TEST_TMP_ZIP)
	MediaStoreHelper.cleanup_media_pack_tmp(MediaStoreHelper.MEDIA_PACK_TMP_ZIP_PATH)
	var extracted_abs: String = ProjectSettings.globalize_path(
		"user://assets/clips/" + TEST_CLIP_NAME
	)
	if FileAccess.file_exists(extracted_abs):
		DirAccess.remove_absolute(extracted_abs)
	var abs_tmp: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	if DirAccess.dir_exists_absolute(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)
