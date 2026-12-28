## Headless unit & integration tests for MediaStoreHelper ZIP importer, SafeLauncher folder opener,
## and VideoClipPlayer media-pack fallback UI & WorkerThreadPool extraction.
extends SceneTree

const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const TEST_TMP_DIR: String = "user://__test_media_pack_import"
const TEST_CLIPS_DEST: String = "user://__test_media_pack_dest"
const TEST_REAL_CLIP_NAME: String = "__test_media_pack_beat_clip.mp4"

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
	print("=== Media Pack Import Suite: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	var abs_tmp: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	var abs_dest: String = ProjectSettings.globalize_path(TEST_CLIPS_DEST)
	DirAccess.make_dir_recursive_absolute(abs_tmp)
	DirAccess.make_dir_recursive_absolute(abs_dest)

	_test_entry_path_validation()
	_test_safe_launcher_user_dir_validation()
	_test_zip_traversal_and_non_mp4_filtering(abs_tmp, abs_dest)
	_test_zip_limits_and_valid_extraction(abs_tmp, abs_dest)
	await _test_video_clip_player_media_pack_flow(abs_tmp)


func _test_entry_path_validation() -> void:
	var unsafe_entries: Array[String] = [
		"",
		"   ",
		"../evil.mp4",
		"assets/clips/../../evil.mp4",
		"assets\\clips\\beat_01.mp4",
		"/etc/passwd.mp4",
		"C:/clips/beat_01.mp4",
		"beat_01\n.mp4"
	]
	for bad: String in unsafe_entries:
		_check(
			MediaStoreHelper.is_unsafe_zip_entry_path(bad),
			"is_unsafe_zip_entry_path rejects: %s" % bad.c_escape()
		)
		_check(
			MediaStoreHelper.extract_media_pack_target_name(bad).is_empty(),
			"extract_media_pack_target_name rejects unsafe: %s" % bad.c_escape()
		)

	var rejected_non_mp4: Array[String] = [
		"readme.txt",
		"assets/clips/payload.sh",
		"assets/clips/sub/nested.mp4",
		"other/dir/clip.mp4",
		"assets/clips/",
		"assets/clips/.mp4",
		".hidden.mp4"
	]
	for non_mp4: String in rejected_non_mp4:
		_check(
			MediaStoreHelper.extract_media_pack_target_name(non_mp4).is_empty(),
			"extract_media_pack_target_name rejects non-MP4/nested: %s" % non_mp4
		)

	_check(
		MediaStoreHelper.extract_media_pack_target_name("assets/clips/beat_01.mp4") == "beat_01.mp4",
		"extract_media_pack_target_name accepts assets/clips/<name>.mp4"
	)
	_check(
		MediaStoreHelper.extract_media_pack_target_name("beat_02.MP4") == "beat_02.MP4",
		"extract_media_pack_target_name accepts flat <name>.mp4"
	)


func _test_safe_launcher_user_dir_validation() -> void:
	_check(
		not SafeLauncherCls.validate_user_directory("user://").is_empty(),
		"SafeLauncher.validate_user_directory accepts user://"
	)
	_check(
		not SafeLauncherCls.validate_user_directory(SafeLauncherCls.USER_CLIPS_DIR).is_empty(),
		"SafeLauncher.validate_user_directory accepts user://assets/clips"
	)
	var rejected_dirs: Array[String] = [
		"",
		"res://",
		"/tmp",
		"file:///etc",
		"user://../outside",
		"user://assets\\clips",
		"user://assets\nclips"
	]
	for bad_dir: String in rejected_dirs:
		_check(
			SafeLauncherCls.validate_user_directory(bad_dir).is_empty(),
			"SafeLauncher.validate_user_directory rejects: %s" % bad_dir.c_escape()
		)


func _test_zip_traversal_and_non_mp4_filtering(abs_tmp: String, abs_dest: String) -> void:
	var sentinel_abs: String = abs_dest.path_join("existing_clip.mp4")
	var sentinel_bytes: PackedByteArray = "EXISTING_CLIP_DATA".to_utf8_buffer()
	_check(
		MediaStoreHelper.write_bytes_atomic(sentinel_abs, sentinel_bytes) == OK,
		"write_bytes_atomic writes sentinel clip"
	)

	var traversal_zip: String = abs_tmp.path_join("traversal.zip")
	_write_zip(traversal_zip, {
		"assets/clips/good.mp4": "GOOD".to_utf8_buffer(),
		"../escape.mp4": "BAD".to_utf8_buffer()
	})
	var trav_res: Dictionary = MediaStoreHelper.extract_media_pack_zip(traversal_zip, abs_dest)
	_check(
		not bool(trav_res.get("ok", true))
		and str(trav_res.get("error_code", "")) == "unsafe_entry"
		and not FileAccess.file_exists(abs_dest.path_join("good.mp4"))
		and FileAccess.file_exists(sentinel_abs),
		"Traversal ZIP rejected before extraction and leaves existing clips intact"
	)

	var only_txt_zip: String = abs_tmp.path_join("only_txt.zip")
	_write_zip(only_txt_zip, {
		"readme.txt": "hello".to_utf8_buffer(),
		"assets/clips/script.sh": "echo hi".to_utf8_buffer()
	})
	var txt_res: Dictionary = MediaStoreHelper.extract_media_pack_zip(only_txt_zip, abs_dest)
	_check(
		not bool(txt_res.get("ok", true))
		and str(txt_res.get("error_code", "")) == "no_clips"
		and int(txt_res.get("skipped_count", 0)) == 2,
		"Non-MP4-only ZIP fails with no_clips and writes nothing"
	)

	var corrupt_zip: String = abs_tmp.path_join("corrupt.zip")
	var cf: FileAccess = FileAccess.open(corrupt_zip, FileAccess.WRITE)
	cf.store_string("not a valid zip file")
	cf.close()
	var corrupt_res: Dictionary = MediaStoreHelper.extract_media_pack_zip(corrupt_zip, abs_dest)
	_check(
		not bool(corrupt_res.get("ok", true))
		and str(corrupt_res.get("error_code", "")) == "open_failed",
		"Corrupted ZIP fails cleanly with open_failed"
	)


func _test_zip_limits_and_valid_extraction(abs_tmp: String, abs_dest: String) -> void:
	var mixed_zip: String = abs_tmp.path_join("mixed_valid.zip")
	_write_zip(mixed_zip, {
		"assets/clips/beat_01_valid.mp4": "MP4_ONE".to_utf8_buffer(),
		"beat_02_flat.mp4": "MP4_TWO".to_utf8_buffer(),
		"notes.txt": "ignore me".to_utf8_buffer(),
		"assets/clips/sub/nested.mp4": "ignore nested".to_utf8_buffer()
	})

	var too_many: Dictionary = MediaStoreHelper.extract_media_pack_zip(
		mixed_zip, abs_dest, Callable(), 2
	)
	_check(
		not bool(too_many.get("ok", true))
		and str(too_many.get("error_code", "")) == "too_many_entries",
		"extract_media_pack_zip enforces max_entries cap"
	)

	var too_big: Dictionary = MediaStoreHelper.extract_media_pack_zip(
		mixed_zip, abs_dest, Callable(), 100, 4
	)
	_check(
		not bool(too_big.get("ok", true))
		and str(too_big.get("error_code", "")) == "file_too_large",
		"extract_media_pack_zip enforces max_file_bytes cap"
	)

	var progress_calls: Array[String] = []
	var valid_res: Dictionary = MediaStoreHelper.extract_media_pack_zip(
		mixed_zip,
		abs_dest,
		func(done: int, total: int) -> void: progress_calls.append("%d/%d" % [done, total])
	)
	_check(
		bool(valid_res.get("ok", false))
		and int(valid_res.get("extracted_count", 0)) == 2
		and int(valid_res.get("skipped_count", 0)) >= 2
		and progress_calls.size() == 2,
		"Valid mixed ZIP extracts 2 MP4 clips, filters non-MP4/nested entries, reports progress"
	)
	_check(
		FileAccess.file_exists(abs_dest.path_join("beat_01_valid.mp4"))
		and FileAccess.file_exists(abs_dest.path_join("beat_02_flat.mp4"))
		and not FileAccess.file_exists(abs_dest.path_join("notes.txt"))
		and not FileAccess.file_exists(abs_dest.path_join("nested.mp4")),
		"Extracted only allowed MP4 files into destination directory"
	)


func _test_video_clip_player_media_pack_flow(abs_tmp: String) -> void:
	var user_clip_abs: String = ProjectSettings.globalize_path(
		"user://assets/clips/" + TEST_REAL_CLIP_NAME
	)
	if FileAccess.file_exists(user_clip_abs):
		DirAccess.remove_absolute(user_clip_abs)

	var packed: Resource = ResourceLoader.load("res://scenes/ui/video_clip_player.tscn")
	_check(packed is PackedScene, "video_clip_player.tscn loads with media-pack UI")
	if not (packed is PackedScene):
		return
	var player: Control = (packed as PackedScene).instantiate() as Control
	root.add_child(player)

	var actions_row: Control = player.get_node_or_null(
		"MainVBox/VideoFrame/FallbackOverlay/MediaPackActionsRow"
	) as Control
	var get_btn: Button = player.get_node_or_null(
		"MainVBox/VideoFrame/FallbackOverlay/MediaPackActionsRow/GetMediaPackBtn"
	) as Button
	var import_btn: Button = player.get_node_or_null(
		"MainVBox/VideoFrame/FallbackOverlay/MediaPackActionsRow/ImportMediaPackBtn"
	) as Button
	var folder_btn: Button = player.get_node_or_null(
		"MainVBox/VideoFrame/FallbackOverlay/MediaPackActionsRow/OpenMediaFolderBtn"
	) as Button
	var yt_btn: Button = player.get_node_or_null(
		"MainVBox/VideoFrame/FallbackOverlay/FallbackActionBtn"
	) as Button
	var dlg: FileDialog = player.get_node_or_null("MediaPackFileDialog") as FileDialog
	_check(
		actions_row != null and get_btn != null and import_btn != null
		and folder_btn != null and yt_btn != null and dlg != null,
		"VideoClipPlayer exposes MediaPackActionsRow, 3 media-pack buttons, YouTube btn, and dialog"
	)

	var res_clip_path: String = "res://assets/clips/" + TEST_REAL_CLIP_NAME
	player.call(&"load_clip", res_clip_path, {
		"beat_id": 1,
		"source_url": "https://www.youtube.com/watch?v=test"
	})
	var ds: Node = root.get_node_or_null("DataStore")
	var expected_pack_visible: bool = (
		bool(ds.call(&"is_inline_video_supported")) if ds != null
		else MediaStoreHelper.is_inline_video_supported()
	)
	_check(
		actions_row.visible == expected_pack_visible and yt_btn.visible,
		"Missing media-pack state matches inline-video support (pack_row=%s, yt=%s)" % [
			str(actions_row.visible), str(yt_btn.visible)
		]
	)

	var loc_script: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	var keys: Array[String] = [
		"get_media_pack_btn", "import_media_pack_btn", "open_media_folder_btn",
		"media_pack_dialog_title", "media_pack_importing", "media_pack_import_unsafe",
		"media_pack_import_no_clips", "media_pack_import_limits", "media_pack_import_failed"
	]
	for lang: String in ["en", "ru"]:
		for k: String in keys:
			var text_val: String = str(loc_script.call(&"t", k, lang))
			_check(not text_val.is_empty() and text_val != k, "Loc.t('%s', '%s') valid" % [k, lang])

	var pack_zip: String = abs_tmp.path_join("real_pack.zip")
	_write_zip(pack_zip, {
		"assets/clips/" + TEST_REAL_CLIP_NAME: "MP4_PAYLOAD".to_utf8_buffer()
	})
	player.call(&"_start_media_pack_import", pack_zip)
	var done: bool = await _wait_until(
		func() -> bool: return not bool(player.get(&"_is_converting")),
		10000
	)
	_check(done, "VideoClipPlayer async media-pack ZIP import completed on WorkerThreadPool")
	var active_tasks: Array = player.get(&"_active_task_ids")
	_check(active_tasks.is_empty(), "VideoClipPlayer reaped all media-pack worker task IDs")
	var resolved_after: String = MediaStoreHelper.resolve_media_path(res_clip_path)
	_check(
		FileAccess.file_exists(user_clip_abs)
		and resolved_after.simplify_path() == user_clip_abs.simplify_path(),
		"Extracted clip in user://assets/clips/ resolves via MediaStoreHelper.resolve_media_path"
	)

	var bad_zip: String = abs_tmp.path_join("bad_ui.zip")
	_write_zip(bad_zip, {"../bad.mp4": "EVIL".to_utf8_buffer()})
	player.call(&"_start_media_pack_import", bad_zip)
	var bad_done: bool = await _wait_until(
		func() -> bool: return not bool(player.get(&"_is_converting")),
		10000
	)
	_check(
		bad_done
		and str(player.get(&"_fallback_loc_key")) == "media_pack_import_unsafe"
		and actions_row.visible == expected_pack_visible
		and yt_btn.visible,
		"Unsafe ZIP sets media_pack_import_unsafe and keeps fallback buttons available"
	)

	root.remove_child(player)
	player.free()


func _write_zip(zip_abs: String, entries: Dictionary) -> void:
	var packer: ZIPPacker = ZIPPacker.new()
	var err: Error = packer.open(zip_abs)
	if err != OK:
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
	_rm_dir_recursive(ProjectSettings.globalize_path(TEST_TMP_DIR))
	_rm_dir_recursive(ProjectSettings.globalize_path(TEST_CLIPS_DEST))
	var user_clip_abs: String = ProjectSettings.globalize_path(
		"user://assets/clips/" + TEST_REAL_CLIP_NAME
	)
	if FileAccess.file_exists(user_clip_abs):
		DirAccess.remove_absolute(user_clip_abs)


func _rm_dir_recursive(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d: DirAccess = DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var full: String = abs_dir.path_join(fname)
			if d.current_is_dir():
				_rm_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fname = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)
