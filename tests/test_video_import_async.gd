## Headless regression and benchmark suite for WorkerThreadPool video import offloading.
extends SceneTree

const TEST_TMP_DIR: String = "user://__test_video_import_async_files"
const TEST_BD_A: String = "__test_video_import_bd_a"
const TEST_BD_B: String = "__test_video_import_bd_b"
const TEST_BEAT_A: int = 54
const TEST_BEAT_B: int = 55
const SYNTHETIC_MB: int = 64

var _passes: int = 0
var _failures: int = 0
var _started: bool = false
var _last_attached_beat: int = 0
var _last_attached_path: String = ""
var _loc_script: GDScript = null


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_async_suite()
	return false


func _run_async_suite() -> void:
	await _run_all_tests()
	_cleanup_temp_files()
	print("=== Video Import Async Suite: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload present")
	if ds == null:
		return
	var loc_res: Resource = ResourceLoader.load("res://scripts/ui/loc.gd")
	_loc_script = loc_res as GDScript
	_check(_loc_script != null, "Loaded loc.gd script")
	if _loc_script == null:
		return

	var abs_tmp: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	DirAccess.make_dir_recursive_absolute(abs_tmp)
	var big_mp4: String = _create_synthetic_file(abs_tmp, "synthetic_64mb.mp4", SYNTHETIC_MB)
	var small_mp4: String = _create_synthetic_file(abs_tmp, "small_sample.mp4", 1)
	var bad_txt: String = _create_synthetic_file(abs_tmp, "not_a_video.txt", 1)
	_check(
		not big_mp4.is_empty() and not small_mp4.is_empty() and not bad_txt.is_empty(),
		"Generated synthetic test files (%d MB MP4, 1 MB MP4, 1 MB TXT)" % SYNTHETIC_MB
	)
	if big_mp4.is_empty():
		return

	_test_localization_keys()
	_test_validation_and_tmp_cleanup(abs_tmp, small_mp4, bad_txt)
	_test_sync_baseline_benchmark(ds, big_mp4)
	await _test_breakdown_async_link_and_guards(ds, big_mp4, small_mp4, bad_txt)
	await _test_custom_clip_async_import_and_guards(ds, big_mp4, small_mp4, bad_txt)
	await _test_switch_breakdown_mid_copy(ds, big_mp4)
	await _test_switch_beat_mid_copy(ds, big_mp4)
	await _test_exit_tree_mid_copy(ds, big_mp4)


func _test_localization_keys() -> void:
	var keys: Array[String] = ["clip_copying", "clip_import_failed", "linking_video_copying"]
	for lang: String in ["en", "ru"]:
		for k: String in keys:
			var val: String = str(_loc_script.call(&"t", k, lang))
			_check(
				not val.is_empty() and val != k,
				"Loc.t('%s', '%s') -> '%s'" % [k, lang, val]
			)


func _test_validation_and_tmp_cleanup(
	abs_tmp: String, small_mp4: String, bad_txt: String
) -> void:
	var invalid_bd: Dictionary = MediaStoreHelper.prepare_breakdown_video_copy(
		bad_txt, TEST_BD_A, "user://videos"
	)
	_check(invalid_bd.is_empty(), "prepare_breakdown_video_copy rejects .txt extension")

	var invalid_clip: Dictionary = MediaStoreHelper.prepare_custom_clip_copy(
		bad_txt, TEST_BEAT_A, "user://custom_clips"
	)
	_check(invalid_clip.is_empty(), "prepare_custom_clip_copy rejects .txt extension")

	var missing_clip: Dictionary = MediaStoreHelper.prepare_custom_clip_copy(
		abs_tmp.path_join("does_not_exist.mp4"), TEST_BEAT_A, "user://custom_clips"
	)
	_check(missing_clip.is_empty(), "prepare_custom_clip_copy rejects missing file")

	var res_plan: Dictionary = MediaStoreHelper.prepare_custom_clip_copy(
		"res://icon.png", TEST_BEAT_A, "user://custom_clips"
	)
	_check(
		str(res_plan.get("dest_path", "")) == "res://icon.png"
		and not bool(res_plan.get("needs_copy", true)),
		"prepare_custom_clip_copy preserves res:// pass-through with needs_copy=false"
	)

	var fail_dir: String = abs_tmp.path_join("atomic_fail_test")
	DirAccess.make_dir_recursive_absolute(fail_dir)
	var err_missing: Error = MediaStoreHelper.copy_file_atomic(
		abs_tmp.path_join("nonexistent_src.mp4"),
		fail_dir.path_join("dest_missing.mp4")
	)
	_check(err_missing != OK, "copy_file_atomic fails cleanly for missing source")
	_check(
		_count_tmp_files(fail_dir) == 0,
		"copy_file_atomic leaves 0 .tmp files after missing-source copy error"
	)

	var blocking_dir: String = fail_dir.path_join("dest_is_dir.mp4")
	DirAccess.make_dir_recursive_absolute(blocking_dir)
	var err_rename: Error = MediaStoreHelper.copy_file_atomic(small_mp4, blocking_dir)
	_check(err_rename != OK, "copy_file_atomic fails cleanly when rename target is a directory")
	_check(
		_count_tmp_files(fail_dir) == 0,
		"copy_file_atomic removes .tmp file when rename fails"
	)


func _test_sync_baseline_benchmark(ds: Node, big_mp4: String) -> void:
	var t0: int = Time.get_ticks_usec()
	var linked: String = str(ds.call(&"link_breakdown_video", big_mp4, TEST_BD_A))
	var sync_bd_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[BENCH] Sync link_breakdown_video (%d MB): %.2f ms" % [SYNTHETIC_MB, sync_bd_ms])
	_check(linked == "synthetic_64mb.mp4", "Sync link_breakdown_video still works for callers")

	var t1: int = Time.get_ticks_usec()
	var saved: String = str(ds.call(&"import_custom_clip", big_mp4, TEST_BEAT_A))
	var sync_clip_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	print("[BENCH] Sync import_custom_clip (%d MB): %.2f ms" % [SYNTHETIC_MB, sync_clip_ms])
	_check(
		saved == "user://custom_clips/beat_54_custom.mp4",
		"Sync import_custom_clip still works for callers"
	)
	ds.call(&"import_custom_clip", "", TEST_BEAT_A)


func _test_breakdown_async_link_and_guards(
	ds: Node, big_mp4: String, small_mp4: String, bad_txt: String
) -> void:
	_create_test_breakdown(ds, TEST_BD_A, "Test Breakdown A")
	var editor: Control = _instantiate_timeline_editor()
	_check(editor != null, "Instantiated BeatTimelineEditor scene")
	if editor == null:
		return
	editor.call(&"_load_breakdown_by_id", TEST_BD_A)

	editor.call(&"_on_link_video_selected", bad_txt)
	var status_lbl: Label = editor.get(&"_status_label") as Label
	_check(
		status_lbl.text == str(_loc_script.call(&"t", "link_video_failed"))
		and int(editor.get(&"_link_video_task_id")) == -1,
		"BeatTimelineEditor rejects invalid extension without spawning worker task"
	)

	var dest_video_abs: String = ProjectSettings.globalize_path("user://videos/synthetic_64mb.mp4")
	if FileAccess.file_exists(dest_video_abs):
		DirAccess.remove_absolute(dest_video_abs)

	var t0: int = Time.get_ticks_usec()
	editor.call(&"_on_link_video_selected", big_mp4)
	var dispatch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[BENCH] Async BeatTimelineEditor._on_link_video_selected (%d MB): %.2f ms" % [
		SYNTHETIC_MB, dispatch_ms
	])
	_check(
		dispatch_ms < 10.0,
		"BeatTimelineEditor async link dispatched in %.2f ms (< 10 ms)" % dispatch_ms
	)

	var link_btn: Button = editor.get(&"_link_video_btn") as Button
	var active_tid: int = int(editor.get(&"_link_video_task_id"))
	_check(
		bool(editor.get(&"_is_linking_video")) and link_btn.disabled and active_tid >= 0,
		"BeatTimelineEditor sets busy state and disables _link_video_btn during copy"
	)
	editor.call(&"_on_link_video_selected", small_mp4)
	_check(
		int(editor.get(&"_link_video_task_id")) == active_tid,
		"BeatTimelineEditor busy guard ignores concurrent link request"
	)

	var completed: bool = await _wait_until(
		func() -> bool: return not bool(editor.get(&"_is_linking_video")),
		15000
	)
	_check(completed, "BeatTimelineEditor async copy completed within timeout")
	_check(
		int(editor.get(&"_link_video_task_id")) == -1 and not link_btn.disabled,
		"BeatTimelineEditor reaped task ID (0 leaked tasks) and re-enabled _link_video_btn"
	)
	_check(
		FileAccess.file_exists(dest_video_abs)
		and _get_file_size(dest_video_abs) == SYNTHETIC_MB * 1024 * 1024,
		"Linked breakdown video copied intact (%d MB)" % SYNTHETIC_MB
	)
	var saved_bd: Dictionary = ds.call(&"load_breakdown", TEST_BD_A)
	_check(
		str(saved_bd.get("local_filename", "")) == "synthetic_64mb.mp4",
		"Breakdown local_filename saved after async copy"
	)

	editor.call(&"_on_link_video_selected", dest_video_abs)
	_check(
		not bool(editor.get(&"_is_linking_video"))
		and int(editor.get(&"_link_video_task_id")) == -1,
		"Source == destination skips worker copy and finalizes immediately on main thread"
	)

	root.remove_child(editor)
	editor.free()


func _test_custom_clip_async_import_and_guards(
	ds: Node, big_mp4: String, small_mp4: String, bad_txt: String
) -> void:
	var player: Control = _instantiate_video_player()
	_check(player != null, "Instantiated VideoClipPlayer scene")
	if player == null:
		return
	player.set(&"active_beat_id", TEST_BEAT_A)
	_last_attached_beat = 0
	_last_attached_path = ""
	player.connect(&"clip_attached", _on_test_clip_attached)

	player.call(&"_handle_custom_clip_file", bad_txt)
	var tasks_after_txt: Array = player.get(&"_active_task_ids")
	_check(
		not bool(player.get(&"_is_converting")) and tasks_after_txt.is_empty(),
		"VideoClipPlayer ignores invalid extension without spawning worker task"
	)

	var dest_clip_abs: String = ProjectSettings.globalize_path(
		"user://custom_clips/beat_54_custom.mp4"
	)
	if FileAccess.file_exists(dest_clip_abs):
		DirAccess.remove_absolute(dest_clip_abs)

	var t0: int = Time.get_ticks_usec()
	player.call(&"_handle_custom_clip_file", big_mp4)
	var dispatch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[BENCH] Async VideoClipPlayer._handle_custom_clip_file (%d MB): %.2f ms" % [
		SYNTHETIC_MB, dispatch_ms
	])
	_check(
		dispatch_ms < 10.0,
		"VideoClipPlayer async custom clip dispatched in %.2f ms (< 10 ms)" % dispatch_ms
	)

	var tasks_during: Array = player.get(&"_active_task_ids")
	_check(
		bool(player.get(&"_is_converting")) and tasks_during.size() == 1,
		"VideoClipPlayer sets _is_converting and tracks active worker task ID"
	)
	player.call(&"_handle_custom_clip_file", small_mp4)
	var tasks_after_second: Array = player.get(&"_active_task_ids")
	_check(
		tasks_after_second.size() == 1,
		"VideoClipPlayer busy guard ignores concurrent custom clip request"
	)

	var completed: bool = await _wait_until(
		func() -> bool: return not bool(player.get(&"_is_converting")),
		15000
	)
	_check(completed, "VideoClipPlayer async copy completed within timeout")
	var tasks_after: Array = player.get(&"_active_task_ids")
	_check(
		tasks_after.is_empty(),
		"VideoClipPlayer reaped all worker task IDs (0 leaked tasks)"
	)
	_check(
		_last_attached_beat == TEST_BEAT_A
		and _last_attached_path == "user://custom_clips/beat_54_custom.mp4"
		and _get_file_size(dest_clip_abs) == SYNTHETIC_MB * 1024 * 1024,
		"VideoClipPlayer emitted clip_attached and wrote intact %d MB clip" % SYNTHETIC_MB
	)

	_last_attached_beat = 0
	player.call(&"_handle_custom_clip_file", dest_clip_abs)
	var tasks_same: Array = player.get(&"_active_task_ids")
	_check(
		not bool(player.get(&"_is_converting")) and tasks_same.is_empty()
		and _last_attached_beat == TEST_BEAT_A,
		"VideoClipPlayer source == destination skips worker copy and finalizes immediately"
	)

	ds.call(&"import_custom_clip", "", TEST_BEAT_A)
	root.remove_child(player)
	player.free()


func _test_switch_breakdown_mid_copy(ds: Node, big_mp4: String) -> void:
	_create_test_breakdown(ds, TEST_BD_A, "Test Breakdown A")
	_create_test_breakdown(ds, TEST_BD_B, "Test Breakdown B")
	var editor: Control = _instantiate_timeline_editor()
	if editor == null:
		return
	editor.call(&"_load_breakdown_by_id", TEST_BD_A)
	editor.call(&"_on_link_video_selected", big_mp4)
	editor.call(&"_load_breakdown_by_id", TEST_BD_B)

	var completed: bool = await _wait_until(
		func() -> bool: return not bool(editor.get(&"_is_linking_video")),
		15000
	)
	_check(completed, "Breakdown switch mid-copy completed cleanly")
	var bd_a: Dictionary = ds.call(&"load_breakdown", TEST_BD_A)
	var bd_b: Dictionary = ds.call(&"load_breakdown", TEST_BD_B)
	_check(
		str(editor.get(&"_current_video_id")) == TEST_BD_B
		and str(bd_a.get("local_filename", "")) == "synthetic_64mb.mp4"
		and str(bd_b.get("local_filename", "")) == "",
		"Switching breakdowns mid-copy saves to target A without overwriting active B"
	)
	root.remove_child(editor)
	editor.free()


func _test_switch_beat_mid_copy(ds: Node, big_mp4: String) -> void:
	ds.call(&"import_custom_clip", "", TEST_BEAT_A)
	ds.call(&"import_custom_clip", "", TEST_BEAT_B)
	var player: Control = _instantiate_video_player()
	if player == null:
		return
	player.set(&"active_beat_id", TEST_BEAT_A)
	_last_attached_beat = 0
	_last_attached_path = ""
	player.connect(&"clip_attached", _on_test_clip_attached)

	player.call(&"_handle_custom_clip_file", big_mp4)
	player.set(&"active_beat_id", TEST_BEAT_B)

	var completed: bool = await _wait_until(
		func() -> bool: return not bool(player.get(&"_is_converting")),
		15000
	)
	_check(completed, "Beat switch mid-copy completed cleanly")
	var clip_a: Dictionary = ds.call(&"get_clip_info", TEST_BEAT_A)
	_check(
		int(player.get(&"active_beat_id")) == TEST_BEAT_B
		and _last_attached_beat == TEST_BEAT_A
		and str(clip_a.get("clip_path", "")) == "user://custom_clips/beat_54_custom.mp4",
		"Switching beats mid-copy registers target beat without clobbering active_beat_id"
	)
	ds.call(&"import_custom_clip", "", TEST_BEAT_A)
	root.remove_child(player)
	player.free()


func _test_exit_tree_mid_copy(ds: Node, big_mp4: String) -> void:
	_create_test_breakdown(ds, TEST_BD_A, "Test Breakdown A")
	var editor: Control = _instantiate_timeline_editor()
	if editor != null:
		editor.call(&"_load_breakdown_by_id", TEST_BD_A)
		editor.call(&"_on_link_video_selected", big_mp4)
		root.remove_child(editor)
		_check(
			int(editor.get(&"_link_video_task_id")) == -1
			and not bool(editor.get(&"_is_linking_video")),
			"BeatTimelineEditor._exit_tree reaps in-flight worker task mid-copy"
		)
		editor.free()
		await process_frame

	var player: Control = _instantiate_video_player()
	if player != null:
		player.set(&"active_beat_id", TEST_BEAT_A)
		player.call(&"_handle_custom_clip_file", big_mp4)
		root.remove_child(player)
		var remaining_tasks: Array = player.get(&"_active_task_ids")
		_check(
			remaining_tasks.is_empty() and not bool(player.get(&"_is_converting")),
			"VideoClipPlayer._exit_tree reaps in-flight worker task mid-copy"
		)
		player.free()
		await process_frame
	ds.call(&"import_custom_clip", "", TEST_BEAT_A)


func _on_test_clip_attached(beat_id: int, saved_path: String) -> void:
	_last_attached_beat = beat_id
	_last_attached_path = saved_path


func _instantiate_timeline_editor() -> Control:
	var packed: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if not (packed is PackedScene):
		return null
	var ps: PackedScene = packed
	var node: Control = ps.instantiate() as Control
	if node != null:
		root.add_child(node)
	return node


func _instantiate_video_player() -> Control:
	var packed: Resource = ResourceLoader.load("res://scenes/ui/video_clip_player.tscn")
	if not (packed is PackedScene):
		return null
	var ps: PackedScene = packed
	var node: Control = ps.instantiate() as Control
	if node != null:
		root.add_child(node)
	return node


func _create_test_breakdown(ds: Node, video_id: String, title: String) -> void:
	var bd: Dictionary = {
		"video_id": video_id,
		"title": title,
		"author": "Test",
		"url": "",
		"local_filename": "",
		"duration_sec": 60,
		"entries": []
	}
	ds.call(&"save_breakdown", video_id, bd)


func _wait_until(predicate: Callable, timeout_ms: int) -> bool:
	var start_ms: int = Time.get_ticks_msec()
	while not bool(predicate.call()):
		if Time.get_ticks_msec() - start_ms > timeout_ms:
			return false
		await process_frame
	return true


func _create_synthetic_file(abs_dir: String, filename: String, size_mb: int) -> String:
	var path: String = abs_dir.path_join(filename)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	var chunk: PackedByteArray = PackedByteArray()
	chunk.resize(1024 * 1024)
	chunk.fill(66)
	for _i: int in range(size_mb):
		f.store_buffer(chunk)
	f.close()
	return path


func _get_file_size(abs_path: String) -> int:
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return -1
	var sz: int = f.get_length()
	f.close()
	return sz


func _count_tmp_files(abs_dir: String) -> int:
	var count: int = 0
	var d: DirAccess = DirAccess.open(abs_dir)
	if d == null:
		return 0
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if fname.ends_with(".tmp"):
			count += 1
		fname = d.get_next()
	d.list_dir_end()
	return count


func _cleanup_temp_files() -> void:
	_rm_dir_recursive(ProjectSettings.globalize_path(TEST_TMP_DIR))
	var files_to_remove: Array[String] = [
		ProjectSettings.globalize_path("user://videos/synthetic_64mb.mp4"),
		ProjectSettings.globalize_path("user://videos/small_sample.mp4"),
		ProjectSettings.globalize_path("user://custom_clips/beat_54_custom.mp4"),
		ProjectSettings.globalize_path("user://custom_clips/beat_55_custom.mp4"),
		ProjectSettings.globalize_path("user://breakdowns/%s.json" % TEST_BD_A),
		ProjectSettings.globalize_path("user://breakdowns/%s.json" % TEST_BD_B)
	]
	for path: String in files_to_remove:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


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
