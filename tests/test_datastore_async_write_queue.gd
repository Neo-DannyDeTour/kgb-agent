## Regression suite for DataStore coalescing async write queue & HistoryManager async index.
extends SceneTree

const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")

var _data_store: Node = null
var _events: Node = null
var _ran: bool = false
var _passes: int = 0
var _failures: int = 0
var _temp_ids: Array[String] = []
var _temp_files: Array[String] = []


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")
	_events = root.get_node_or_null("Events")


func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run_all_async()
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		push_error("[FAIL] %s" % msg)


func _run_all_async() -> void:
	print("=== DataStore Async Write Queue Regression Suite ===")
	if _data_store == null or _events == null:
		_check(false, "Required autoloads DataStore and Events present")
		quit(1)
		return

	var prev_active: String = str(_data_store.get(&"active_project_id"))

	_test_rapid_20_saves_200kb_coalescing()
	_test_multi_project_latest_wins_isolation()
	await _test_flush_before_delete_no_resurrection()
	_test_flush_before_load_after_cache_invalidation()
	_test_flush_before_export_duplicate_and_switch()
	_test_shutdown_notification_flushes_pending_writes()
	await _test_worker_write_failure_preserves_valid_json()
	_test_caller_payload_mutation_isolation()
	_test_history_manager_async_index_and_flush()

	_cleanup()
	if not prev_active.is_empty():
		_data_store.call(&"set_active_project", prev_active)
	else:
		_data_store.call(&"set_active_project", "")

	print("=== Async Write Queue Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _cleanup() -> void:
	_data_store.call(&"flush_project_writes")
	for pid: String in _temp_ids:
		_data_store.call(&"delete_project", pid)
	_temp_ids.clear()
	for fpath: String in _temp_files:
		var abs_p: String = ProjectSettings.globalize_path(fpath)
		if DirAccess.dir_exists_absolute(abs_p):
			DirAccess.remove_absolute(abs_p)
		elif FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
	_temp_files.clear()


func _build_synthetic_200kb(pid: String) -> Dictionary:
	var chapters: Array[Dictionary] = []
	var beat_scripts: Dictionary = {}
	var filler: String = (
		"INT. SUBTERRANEAN HYDRO STATION - NIGHT\n"
		+ "Water pours down rusted turbine shafts as the pressure gauge redlines.\n"
		+ "VOLKOV\nHold the bulkhead valve steady until the auxiliary pump catches.\n"
	)
	for ch_idx: int in range(1, 8):
		var cells: Dictionary = {}
		for act: int in range(3):
			for row: int in range(4):
				for col: int in range(3):
					var coord: String = "a%d_r%d_c%d" % [act, row, col]
					var uid: String = "b_%d_%d_%d_%d" % [ch_idx, act, row, col]
					var notes_body: String = "%sBeat %s pacing note for chapter %d." % [
						filler, uid, ch_idx
					]
					cells[coord] = {
						"beat_uid": uid,
						"seq_code": "%02d%02d" % [ch_idx, act * 12 + row * 3 + col],
						"custom_title": "Sequence %s" % uid,
						"beat_ids": [(act + row + col) % 55 + 1],
						"notes": notes_body,
						"synopsis": notes_body,
						"locked": false
					}
					beat_scripts["ch_%d::%s" % [ch_idx, uid]] = notes_body + "\n" + filler
		chapters.append({
			"id": "ch_%d" % ch_idx,
			"title": "Chapter %d - Sector %d" % [ch_idx, ch_idx],
			"mission": "Stabilize reactor sector %d before floodgate failure." % ch_idx,
			"matrix": {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": cells}
		})
	return {
		"id": pid,
		"schema_version": 2,
		"title": "Async Queue 200KB Project",
		"revision": 0,
		"bible": {"world": "Flooded industrial megastructure."},
		"chapters": chapters,
		"script": {"beat_scripts": beat_scripts}
	}


func _read_raw_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return parsed if parsed is Dictionary else {}


func _test_rapid_20_saves_200kb_coalescing() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "Async200KB") as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	var file_path: String = str(_data_store.call(&"_get_project_path", pid))
	var seed_proj: Dictionary = _build_synthetic_200kb(pid)
	_data_store.call(&"save_project", pid, seed_proj, "", "")
	_data_store.call(&"flush_project_writes", pid)
	_data_store.call(&"set_active_project", pid)

	var saved_signals: Array[String] = []
	var on_saved: Callable = func(saved_id: String) -> void:
		if saved_id == pid:
			saved_signals.append(saved_id)
	_events.connect(&"project_saved", on_saved)

	var enqueued_before: int = int(_data_store.get(&"_async_write_enqueued_count"))
	var passes_before: int = int(_data_store.get(&"_async_write_worker_passes"))

	var last_ret: String = ""
	for i: int in range(20):
		last_ret = str(_data_store.call(
			&"save_project",
			pid,
			{"title": "Rapid Save %d" % i, "premise": "Rev %d" % i},
			"",
			""
		))

	var enqueued_delta: int = int(_data_store.get(&"_async_write_enqueued_count")) - enqueued_before
	var pending_right_after: bool = bool(_data_store.call(&"_has_pending_project_write", pid))
	var summary_immediate: Dictionary = _data_store.call(&"get_project_summary", pid) as Dictionary

	_data_store.call(&"flush_project_writes", pid)
	var passes_delta: int = int(_data_store.get(&"_async_write_worker_passes")) - passes_before
	_events.disconnect(&"project_saved", on_saved)

	var raw_text: String = FileAccess.get_file_as_string(file_path)
	var disk_dict: Dictionary = _read_raw_json_dict(file_path)
	_check(
		last_ret == file_path and saved_signals.size() == 20
		and str(summary_immediate.get("title", "")) == "Rapid Save 19",
		"20 rapid saves update summary and emit project_saved synchronously on main thread"
	)
	_check(
		enqueued_delta == 20 and pending_right_after and passes_delta < 20 and passes_delta >= 1,
		"20 rapid saves coalesce worker passes (%d passes for 20 saves)" % passes_delta
	)
	_check(
		str(disk_dict.get("title", "")) == "Rapid Save 19"
		and str(disk_dict.get("premise", "")) == "Rev 19"
		and raw_text.contains("\n\t\"")
		and not FileAccess.file_exists(file_path + ".tmp"),
		"After flush_project_writes, disk matches 20th save with tab-indented JSON and no .tmp"
	)


func _test_multi_project_latest_wins_isolation() -> void:
	var pa: Dictionary = _data_store.call(&"create_project", "IsoA") as Dictionary
	var pb: Dictionary = _data_store.call(&"create_project", "IsoB") as Dictionary
	var pid_a: String = str(pa.get("id", ""))
	var pid_b: String = str(pb.get("id", ""))
	_temp_ids.append(pid_a)
	_temp_ids.append(pid_b)
	var path_a: String = str(_data_store.call(&"_get_project_path", pid_a))
	var path_b: String = str(_data_store.call(&"_get_project_path", pid_b))

	for i: int in range(15):
		_data_store.call(&"save_project", pid_a, {"title": "Alpha_%d" % i}, "", "")
		_data_store.call(&"save_project", pid_b, {"title": "Beta_%d" % i}, "", "")
	_data_store.call(&"flush_project_writes")

	var disk_a: Dictionary = _read_raw_json_dict(path_a)
	var disk_b: Dictionary = _read_raw_json_dict(path_b)
	_check(
		str(disk_a.get("title", "")) == "Alpha_14"
		and str(disk_b.get("title", "")) == "Beta_14"
		and not FileAccess.file_exists(path_a + ".tmp")
		and not FileAccess.file_exists(path_b + ".tmp"),
		"Concurrent multi-project rapid saves preserve latest-wins isolation with no leftover .tmp"
	)


func _test_flush_before_delete_no_resurrection() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "DeleteRace") as Dictionary
	var pid: String = str(created.get("id", ""))
	var file_path: String = str(_data_store.call(&"_get_project_path", pid))
	var seed_proj: Dictionary = _build_synthetic_200kb(pid)
	_data_store.call(&"save_project", pid, seed_proj, "", "")
	for i: int in range(10):
		_data_store.call(&"save_project", pid, {"title": "Doomed_%d" % i}, "", "")
	var deleted: bool = bool(_data_store.call(&"delete_project", pid))
	OS.delay_msec(40)
	await process_frame
	await process_frame
	_check(
		deleted
		and not FileAccess.file_exists(file_path)
		and not FileAccess.file_exists(file_path + ".tmp"),
		"delete_project flushes pending writes before deletion and leaves no resurrected file"
	)


func _test_flush_before_load_after_cache_invalidation() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "InvCache") as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	for i: int in range(8):
		_data_store.call(&"save_project", pid, {"title": "Inv_%d" % i}, "", "")
	_data_store.call(&"invalidate_project_cache", pid)
	var reloaded: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		str(reloaded.get("title", "")) == "Inv_7",
		"invalidate_project_cache + load_project flushes pending writes and reloads latest state"
	)


func _test_flush_before_export_duplicate_and_switch() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "ExportDup") as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	for i: int in range(5):
		_data_store.call(&"save_project", pid, {"title": "ExpFinal_%d" % i}, "", "")
	var export_target: String = "user://exports/__async_queue_export_test.json"
	_temp_files.append(export_target)
	var exported_path: String = str(_data_store.call(&"export_project_json", pid, export_target))
	var exported_dict: Dictionary = _read_raw_json_dict(exported_path)
	var dup: Dictionary = _data_store.call(&"duplicate_project", pid) as Dictionary
	var dup_id: String = str(dup.get("id", ""))
	if not dup_id.is_empty():
		_temp_ids.append(dup_id)
	var dup_path: String = str(_data_store.call(&"_get_project_path", dup_id))
	_data_store.call(&"set_active_project", pid)
	_check(
		str(exported_dict.get("title", "")) == "ExpFinal_4"
		and not dup_id.is_empty()
		and FileAccess.file_exists(dup_path)
		and str(dup.get("title", "")).begins_with("ExpFinal_4"),
		"export_project_json and duplicate_project flush pending writes and write immediately"
	)


func _test_shutdown_notification_flushes_pending_writes() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "ShutdownFlush") as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	var file_path: String = str(_data_store.call(&"_get_project_path", pid))
	for i: int in range(6):
		_data_store.call(&"save_project", pid, {"title": "Shutdown_%d" % i}, "", "")
	_data_store.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var disk_dict: Dictionary = _read_raw_json_dict(file_path)
	var still_pending: bool = bool(_data_store.call(&"_has_pending_project_write", pid))
	_check(
		str(disk_dict.get("title", "")) == "Shutdown_5" and not still_pending,
		"NOTIFICATION_WM_CLOSE_REQUEST flushes all pending project writes cleanly"
	)


func _test_worker_write_failure_preserves_valid_json() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "WriteFail") as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	var file_path: String = str(_data_store.call(&"_get_project_path", pid))
	_data_store.call(&"save_project", pid, {"title": "ValidV1"}, "", "")
	_data_store.call(&"flush_project_writes", pid)

	var blocker_tmp: String = file_path + ".tmp"
	_temp_files.append(blocker_tmp)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(blocker_tmp))
	var errs_before: int = int(_data_store.get(&"_async_write_error_count"))
	_data_store.call(&"save_project", pid, {"title": "FailedV2"}, "", "")
	_data_store.call(&"flush_project_writes", pid)
	await process_frame
	await process_frame
	var errs_after: int = int(_data_store.get(&"_async_write_error_count"))
	var disk_after: Dictionary = _read_raw_json_dict(file_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocker_tmp))
	_check(
		errs_after > errs_before and str(disk_after.get("title", "")) == "ValidV1",
		"Background write failure routes error via call_deferred and preserves prior valid JSON"
	)


func _test_caller_payload_mutation_isolation() -> void:
	var created: Dictionary = _data_store.call(&"create_project", "MutationIso") as Dictionary
	var pid: String = str(created.get("id", ""))
	_temp_ids.append(pid)
	var file_path: String = str(_data_store.call(&"_get_project_path", pid))
	var payload: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	payload["title"] = "SavedTitle"
	_data_store.call(&"save_project", pid, payload, "", "beat_studio")
	payload["title"] = "MutatedAfterSave"
	_data_store.call(&"flush_project_writes", pid)
	var disk_dict: Dictionary = _read_raw_json_dict(file_path)
	var cached: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		str(disk_dict.get("title", "")) == "SavedTitle"
		and str(cached.get("title", "")) == "SavedTitle",
		"Mutating caller payload after save_project does not corrupt cache or async disk write"
	)


func _test_history_manager_async_index_and_flush() -> void:
	var hist_id: String = "__async_hist_test"
	var hm: HistoryManagerCls = HistoryManagerCls.new()
	hm.delete_for_project(hist_id)
	hm.load_for_project(hist_id, {"step": 0})
	for i: int in range(1, 12):
		hm.push_snapshot("Step %d" % i, {"step": i}, true)
	hm.flush()

	var u_snap: Dictionary = hm.undo()
	var r_snap: Dictionary = hm.redo()
	var j_snap: Dictionary = hm.jump_to(3)
	var snap_tasks_empty_after_nav: bool = not HistoryManagerCls._pending_tasks_by_project.has(hist_id)
	hm.flush()

	var hm2: HistoryManagerCls = HistoryManagerCls.new()
	hm2.load_for_project(hist_id, {})
	var reloaded_snap: Dictionary = hm2.get_snapshot_at(hm2.get_current_index())
	var index_tmp: String = "user://history/%s/index.json.tmp" % hist_id
	_check(
		int(u_snap.get("step", -1)) == 10
		and int(r_snap.get("step", -1)) == 11
		and int(j_snap.get("step", -1)) == 3
		and snap_tasks_empty_after_nav
		and hm2.get_current_index() == 3
		and int(reloaded_snap.get("step", -1)) == 3
		and not FileAccess.file_exists(index_tmp),
		"HistoryManager offloads index.json writes and flushes cleanly across undo/redo/jump_to"
	)
	hm2.delete_for_project(hist_id)
