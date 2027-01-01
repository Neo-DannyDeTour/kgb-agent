## Headless regression & benchmark suite for async project duplicate and delete I/O.
extends SceneTree

const PROJECT_MEDIA_DIR: String = "user://projects_media"
const HISTORY_DIR: String = "user://history"
const PROJECTS_DIR: String = "user://projects"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false
var _ds: Node = null
var _events: Node = null
var _temp_ids: Array[String] = []


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_suite()
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_suite() -> void:
	print("=== Async Project Lifecycle (Duplicate & Delete) Test & Benchmark Suite ===")
	await process_frame
	_ds = root.get_node_or_null("DataStore")
	_events = root.get_node_or_null("Events")
	_check(_ds != null and _events != null, "DataStore and Events autoloads present")
	if _ds == null or _events == null:
		quit(1)
		return

	await _test_async_duplicate_rewrites_media_and_emits_once()
	await _test_async_delete_detaches_history_and_cleans_disk()
	await _test_failure_cleanup_leaves_no_staging_orphans()
	await _test_race_condition_guards_and_projects_tab_feedback()
	await _test_benchmark_100mb_and_50_snapshots()

	_cleanup_temp_projects()
	print("=== Async Project Lifecycle Suite: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_async_duplicate_rewrites_media_and_emits_once() -> void:
	var created: Dictionary = _ds.call(
		&"create_project", "AsyncDupMedia", 3, 3, 4, "Media copy test", "Chapter 1"
	) as Dictionary
	var src_id: String = str(created.get("id", ""))
	_temp_ids.append(src_id)
	var src_media_dir: String = ProjectSettings.globalize_path(
		"%s/%s" % [PROJECT_MEDIA_DIR, src_id]
	)
	DirAccess.make_dir_recursive_absolute(src_media_dir.path_join("sub"))
	_write_bytes(src_media_dir.path_join("img_a.png"), PackedByteArray([137, 80, 78, 71, 1, 2, 3]))
	_write_bytes(src_media_dir.path_join("sub/clip_b.mp4"), PackedByteArray([9, 8, 7, 6, 5]))

	var proj: Dictionary = _ds.call(&"load_project", src_id) as Dictionary
	var chapters: Array = proj.get("chapters", []) as Array
	var ch0: Dictionary = chapters[0] as Dictionary
	var rb: Dictionary = ch0.get("ref_board", {}) as Dictionary
	rb["images"] = [{"id": "img_1", "path": "%s/%s/img_a.png" % [PROJECT_MEDIA_DIR, src_id]}]
	rb["media_refs"] = [
		{"id": "med_1", "path": "%s/%s/sub/clip_b.mp4" % [PROJECT_MEDIA_DIR, src_id]}
	]
	ch0["ref_board"] = rb
	chapters[0] = ch0
	proj["chapters"] = chapters
	_ds.call(&"save_project", src_id, proj)

	var created_signals: Array[String] = []
	var on_created: Callable = func(pid: String) -> void: created_signals.append(pid)
	_events.connect(&"project_created", on_created)

	var result_box: Array[Dictionary] = []
	var on_done: Callable = func(res: Dictionary) -> void: result_box.append(res)
	var task_id: int = int(_ds.call(&"duplicate_project_async", src_id, on_done))
	_check(task_id >= 0, "duplicate_project_async returns valid WorkerThreadPool task ID")
	_check(
		bool(_ds.call(&"is_project_lifecycle_busy", src_id)),
		"is_project_lifecycle_busy is true while duplicate is in flight"
	)

	_ds.call(&"wait_for_project_lifecycle_tasks")
	await process_frame
	_events.disconnect(&"project_created", on_created)

	_check(result_box.size() == 1, "duplicate_project_async invokes completion callback once")
	var res: Dictionary = result_box[0] if not result_box.is_empty() else {}
	var new_id: String = str(res.get("project_id", ""))
	if not new_id.is_empty():
		_temp_ids.append(new_id)
	_check(
		bool(res.get("ok", false)) and not new_id.is_empty() and new_id != src_id,
		"duplicate_project_async succeeds with distinct new project ID"
	)
	_check(
		not bool(_ds.call(&"is_project_lifecycle_busy", src_id)),
		"is_project_lifecycle_busy resets to false after duplicate finishes"
	)
	_check(
		created_signals.size() == 1 and created_signals[0] == new_id,
		"Events.project_created emitted exactly once for duplicated project"
	)
	_check(
		int(res.get("media_count", 0)) == 2,
		"duplicate_project_async copied both nested media files (got %d)"
		% int(res.get("media_count", 0))
	)
	var dup_loaded: Dictionary = _ds.call(&"load_project", new_id) as Dictionary
	var dup_ch0: Dictionary = (dup_loaded.get("chapters", []) as Array)[0] as Dictionary
	var dup_rb: Dictionary = dup_ch0.get("ref_board", {}) as Dictionary
	var dup_img0: Dictionary = (dup_rb.get("images", []) as Array)[0] as Dictionary
	var dup_med0: Dictionary = (dup_rb.get("media_refs", []) as Array)[0] as Dictionary
	var dup_img_path: String = str(dup_img0.get("path", ""))
	var dup_med_path: String = str(dup_med0.get("path", ""))
	_check(
		dup_img_path == "%s/%s/img_a.png" % [PROJECT_MEDIA_DIR, new_id]
		and dup_med_path == "%s/%s/sub/clip_b.mp4" % [PROJECT_MEDIA_DIR, new_id],
		"Duplicated project rewrote all Ref Board media paths to new project ID"
	)
	_check(
		FileAccess.file_exists(dup_img_path) and FileAccess.file_exists(dup_med_path),
		"Duplicated media files exist on disk at rewritten paths"
	)
	_check(
		_count_staging_dirs() == 0,
		"No __dup_staging_* directories remain after successful duplication"
	)


func _test_async_delete_detaches_history_and_cleans_disk() -> void:
	var created: Dictionary = _ds.call(
		&"create_project", "AsyncDelHistory", 3, 3, 4, "Delete test", "Chapter 1"
	) as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	_ds.call(&"set_active_project", pid)

	var media_dir: String = ProjectSettings.globalize_path("%s/%s" % [PROJECT_MEDIA_DIR, pid])
	DirAccess.make_dir_recursive_absolute(media_dir)
	_write_bytes(media_dir.path_join("ref_01.bin"), PackedByteArray([1, 2, 3, 4]))

	var legacy_hist: String = ProjectSettings.globalize_path(
		"%s/%s.history.json" % [HISTORY_DIR, pid]
	)
	_write_bytes(legacy_hist, "{\"entries\":[]}".to_utf8_buffer())

	var proj: Dictionary = _ds.call(&"load_project", pid) as Dictionary
	for i: int in range(50):
		proj["premise"] = "Revision %d" % i
		_ds.call(&"save_project", pid, proj, "Edit %d" % i)

	var deleted_signals: Array[String] = []
	var opened_signals: Array[String] = []
	var on_del: Callable = func(id_s: String) -> void: deleted_signals.append(id_s)
	var on_open: Callable = func(id_s: String) -> void: opened_signals.append(id_s)
	_events.connect(&"project_deleted", on_del)
	_events.connect(&"project_opened", on_open)

	var result_box: Array[Dictionary] = []
	var on_done: Callable = func(res: Dictionary) -> void: result_box.append(res)
	var task_id: int = int(_ds.call(&"delete_project_async", pid, on_done))

	_check(task_id >= 0, "delete_project_async returns valid WorkerThreadPool task ID")
	_check(
		not FileAccess.file_exists("%s/%s.json" % [PROJECTS_DIR, pid]),
		"Project JSON removed immediately on main thread"
	)
	_check(
		(_ds.call(&"get_project_summary", pid) as Dictionary).is_empty(),
		"Project metadata summary evicted immediately on main thread"
	)
	_check(
		str(_ds.get(&"active_project_id")).is_empty(),
		"active_project_id cleared immediately when deleting active project"
	)
	_check(
		deleted_signals.size() == 1 and deleted_signals[0] == pid
		and opened_signals.size() == 1 and opened_signals[0].is_empty(),
		"project_deleted and project_opened('') emitted immediately"
	)
	var hist_obj: Object = _ds.get(&"history") as Object
	_check(
		(hist_obj.call(&"get_entries_meta") as Array).is_empty(),
		"In-memory history detached immediately on main thread"
	)

	_ds.call(&"wait_for_project_lifecycle_tasks")
	await process_frame
	_events.disconnect(&"project_deleted", on_del)
	_events.disconnect(&"project_opened", on_open)
	_temp_ids.erase(pid)

	var res: Dictionary = result_box[0] if not result_box.is_empty() else {}
	_check(
		bool(res.get("ok", false)) and bool(res.get("history_ok", false))
		and bool(res.get("media_ok", false)),
		"delete_project_async worker completed cleanly"
	)
	var hist_dir: String = ProjectSettings.globalize_path("%s/%s" % [HISTORY_DIR, pid])
	_check(
		not DirAccess.dir_exists_absolute(hist_dir)
		and not FileAccess.file_exists(legacy_hist)
		and not DirAccess.dir_exists_absolute(media_dir),
		"History dir, legacy history file, and media dir all deleted off-thread"
	)


func _test_failure_cleanup_leaves_no_staging_orphans() -> void:
	# 1. Missing project ID
	var missing_box: Array[Dictionary] = []
	var missing_tid: int = int(_ds.call(
		&"duplicate_project_async", "__does_not_exist_xyz",
		func(r: Dictionary) -> void: missing_box.append(r)
	))
	await process_frame
	_check(
		missing_tid == -1 and missing_box.size() == 1
		and not bool(missing_box[0].get("ok", true)),
		"duplicate_project_async reports failure for non-existent project"
	)

	# 2. Media copy failure via unreadable source file (non-root sandbox)
	var created: Dictionary = _ds.call(
		&"create_project", "AsyncDupFailCase", 3, 3, 4, "Fail test", "Chapter 1"
	) as Dictionary
	var src_id: String = str(created.get("id", ""))
	_temp_ids.append(src_id)
	var src_media: String = ProjectSettings.globalize_path(
		"%s/%s" % [PROJECT_MEDIA_DIR, src_id]
	)
	DirAccess.make_dir_recursive_absolute(src_media)
	var locked_file: String = src_media.path_join("unreadable.bin")
	_write_bytes(locked_file, PackedByteArray([42, 43, 44]))
	var chmod_rc: int = OS.execute("chmod", PackedStringArray(["000", locked_file]))
	if chmod_rc == 0:
		var fail_box: Array[Dictionary] = []
		var count_before: int = (_ds.call(&"list_project_summaries") as Array).size()
		_ds.call(
			&"duplicate_project_async", src_id,
			func(r: Dictionary) -> void: fail_box.append(r)
		)
		_ds.call(&"wait_for_project_lifecycle_tasks")
		await process_frame
		OS.execute("chmod", PackedStringArray(["644", locked_file]))
		var count_after: int = (_ds.call(&"list_project_summaries") as Array).size()
		_check(
			fail_box.size() == 1 and not bool(fail_box[0].get("ok", true)),
			"duplicate_project_async reports failure when media copy fails"
		)
		_check(
			_count_staging_dirs() == 0 and count_after == count_before,
			"Failed duplication removes staging dir and leaves no partial project entry"
		)
		_check(
			not bool(_ds.call(&"is_project_lifecycle_busy", src_id)),
			"Failed duplication clears busy flag for source project"
		)
	else:
		OS.execute("chmod", PackedStringArray(["644", locked_file]))
		_check(true, "Skipped chmod failure injection (chmod unavailable)")


func _test_race_condition_guards_and_projects_tab_feedback() -> void:
	var created: Dictionary = _ds.call(
		&"create_project", "RaceGuardProj", 3, 3, 4, "Race test", "Chapter 1"
	) as Dictionary
	var src_id: String = str(created.get("id", ""))
	_temp_ids.append(src_id)
	var src_media: String = ProjectSettings.globalize_path(
		"%s/%s" % [PROJECT_MEDIA_DIR, src_id]
	)
	DirAccess.make_dir_recursive_absolute(src_media)
	_write_bytes(src_media.path_join("blob.bin"), _make_zero_bytes(4 * 1024 * 1024))

	var box1: Array[Dictionary] = []
	var box2: Array[Dictionary] = []
	var del_box: Array[Dictionary] = []
	var t1: int = int(_ds.call(
		&"duplicate_project_async", src_id, func(r: Dictionary) -> void: box1.append(r)
	))
	var t2: int = int(_ds.call(
		&"duplicate_project_async", src_id, func(r: Dictionary) -> void: box2.append(r)
	))
	var td: int = int(_ds.call(
		&"delete_project_async", src_id, func(r: Dictionary) -> void: del_box.append(r)
	))
	_ds.call(&"wait_for_project_lifecycle_tasks")
	await process_frame

	if not box1.is_empty():
		var dup_id: String = str(box1[0].get("project_id", ""))
		if not dup_id.is_empty():
			_temp_ids.append(dup_id)
	_check(
		t1 >= 0 and t2 == -1 and td == -1,
		"Concurrent duplicate and delete on same project rejected while duplicate in flight"
	)
	_check(
		box1.size() == 1 and bool(box1[0].get("ok", false))
		and box2.size() == 1 and bool(box2[0].get("busy", false))
		and del_box.size() == 1 and bool(del_box[0].get("busy", false)),
		"Busy callbacks report busy=true while first duplicate succeeds cleanly"
	)
	_check(
		FileAccess.file_exists("%s/%s.json" % [PROJECTS_DIR, src_id]),
		"Source project remained intact when conflicting delete was rejected"
	)

	# ProjectsTab UI feedback check
	var pt_packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/projects_tab.tscn"
	) as PackedScene
	var pt: Control = pt_packed.instantiate() as Control
	root.add_child(pt)
	await process_frame
	var status_lbl: Label = pt.get(&"_status_label") as Label
	pt.call(&"_on_duplicate_project_pressed", src_id)
	var dup_status_in_flight: String = status_lbl.text
	_ds.call(&"wait_for_project_lifecycle_tasks")
	await process_frame
	await process_frame
	var dup_status_done: String = status_lbl.text
	_check(
		not dup_status_in_flight.is_empty() and dup_status_done != dup_status_in_flight,
		"ProjectsTab displays duplicating status in flight and updated status on completion"
	)
	for s_var: Variant in (_ds.call(&"list_project_summaries") as Array):
		var sd: Dictionary = s_var as Dictionary
		if str(sd.get("title", "")).begins_with("RaceGuardProj (Copy)"):
			var did: String = str(sd.get("id", ""))
			if not _temp_ids.has(did):
				_temp_ids.append(did)
	root.remove_child(pt)
	pt.free()


func _test_benchmark_100mb_and_50_snapshots() -> void:
	var created: Dictionary = _ds.call(
		&"create_project", "Bench100MB", 3, 3, 4, "Benchmark project", "Chapter 1"
	) as Dictionary
	var src_id: String = str(created.get("id", ""))
	_temp_ids.append(src_id)

	# Create 100 MB of media (10 x 10 MB files)
	var src_media: String = ProjectSettings.globalize_path(
		"%s/%s" % [PROJECT_MEDIA_DIR, src_id]
	)
	DirAccess.make_dir_recursive_absolute(src_media)
	var chunk_10mb: PackedByteArray = _make_zero_bytes(10 * 1024 * 1024)
	for i: int in range(10):
		_write_bytes(src_media.path_join("asset_%02d.bin" % i), chunk_10mb)

	# Seed 50 history snapshots on source project
	_ds.call(&"set_active_project", src_id)
	var proj: Dictionary = _ds.call(&"load_project", src_id) as Dictionary
	for i: int in range(50):
		proj["premise"] = "Bench snap %d" % i
		_ds.call(&"save_project", src_id, proj, "Bench %d" % i)
	(_ds.get(&"history") as Object).call(&"flush")

	# Baseline: synchronous duplicate
	var t0: int = Time.get_ticks_usec()
	var sync_dup: Dictionary = _ds.call(&"duplicate_project", src_id) as Dictionary
	var sync_dup_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var sync_dup_id: String = str(sync_dup.get("id", ""))
	_temp_ids.append(sync_dup_id)

	# Seed 50 history snapshots on sync_dup_id so sync delete has 50 snapshots + 100 MB media
	_ds.call(&"set_active_project", sync_dup_id)
	for i: int in range(50):
		sync_dup["premise"] = "Sync del snap %d" % i
		_ds.call(&"save_project", sync_dup_id, sync_dup, "SyncDel %d" % i)

	# Baseline: synchronous delete
	var t1: int = Time.get_ticks_usec()
	_ds.call(&"delete_project", sync_dup_id)
	var sync_del_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	_temp_ids.erase(sync_dup_id)

	# Async duplicate main-thread dispatch time
	var dup_box: Array[Dictionary] = []
	var t2: int = Time.get_ticks_usec()
	_ds.call(
		&"duplicate_project_async", src_id, func(r: Dictionary) -> void: dup_box.append(r)
	)
	var async_dup_ms: float = float(Time.get_ticks_usec() - t2) / 1000.0
	_ds.call(&"wait_for_project_lifecycle_tasks")
	await process_frame

	var async_dup_id: String = (
		str(dup_box[0].get("project_id", "")) if not dup_box.is_empty() else ""
	)
	if not async_dup_id.is_empty():
		_temp_ids.append(async_dup_id)

	# Seed 50 history snapshots on async_dup_id (leaving last writes pending!)
	_ds.call(&"set_active_project", async_dup_id)
	var async_dup_proj: Dictionary = _ds.call(&"load_project", async_dup_id) as Dictionary
	for i: int in range(50):
		async_dup_proj["premise"] = "Async del snap %d" % i
		_ds.call(&"save_project", async_dup_id, async_dup_proj, "AsyncDel %d" % i)

	# Async delete main-thread dispatch time
	var del_box: Array[Dictionary] = []
	var t3: int = Time.get_ticks_usec()
	_ds.call(
		&"delete_project_async", async_dup_id, func(r: Dictionary) -> void: del_box.append(r)
	)
	var async_del_ms: float = float(Time.get_ticks_usec() - t3) / 1000.0
	_ds.call(&"wait_for_project_lifecycle_tasks")
	await process_frame
	_temp_ids.erase(async_dup_id)

	print(
		"[BENCH] 100MB media + 50 snapshots | sync_dup=%.2f ms -> async_dup=%.2f ms | "
		% [sync_dup_ms, async_dup_ms]
		+ "sync_del=%.2f ms -> async_del=%.2f ms" % [sync_del_ms, async_del_ms]
	)
	_check(
		async_dup_ms < 16.0,
		"Async duplicate main-thread dispatch < 16 ms on 100MB project (got %.2f ms)" % async_dup_ms
	)
	_check(
		async_del_ms < 16.0,
		"Async delete main-thread dispatch < 16 ms on 100MB + 50-snap project (got %.2f ms)"
		% async_del_ms
	)
	_check(
		not del_box.is_empty() and bool(del_box[0].get("ok", false))
		and not DirAccess.dir_exists_absolute(
			ProjectSettings.globalize_path("%s/%s" % [PROJECT_MEDIA_DIR, async_dup_id])
		),
		"Async delete removed all 100MB media files off-thread"
	)


func _count_staging_dirs() -> int:
	var root_abs: String = ProjectSettings.globalize_path(PROJECT_MEDIA_DIR)
	var dir: DirAccess = DirAccess.open(root_abs)
	if dir == null:
		return 0
	var count: int = 0
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if dir.current_is_dir() and name.begins_with("__dup_staging_"):
			count += 1
		name = dir.get_next()
	dir.list_dir_end()
	return count


func _write_bytes(abs_path: String, bytes: PackedByteArray) -> void:
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(bytes)
		f.close()


func _make_zero_bytes(size_bytes: int) -> PackedByteArray:
	var arr: PackedByteArray = PackedByteArray()
	arr.resize(size_bytes)
	return arr


func _cleanup_temp_projects() -> void:
	for pid: String in _temp_ids:
		_ds.call(&"delete_project", pid)
	_temp_ids.clear()
	_ds.call(&"wait_for_project_lifecycle_tasks")
