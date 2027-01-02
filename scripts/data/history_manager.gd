## Persistent per-project undo/redo snapshot history stored in `user://history/<project_id>/`.
class_name HistoryManager
extends RefCounted

## Maximum number of snapshots kept per project.
const MAX_ENTRIES: int = 50

## Separate storage directory so project listings never collide with history files.
const HISTORY_DIR: String = "user://history"

## Lightweight index filename inside each project's history directory.
const INDEX_FILENAME: String = "index.json"

## Shared registry of in-flight snapshot write tasks (`safe_id -> {file_name: task_id}`).
static var _pending_tasks_by_project: Dictionary = {}

## Mutex protecting `_index_write_states` across main and worker threads.
static var _index_write_mutex: Mutex = Mutex.new()

## Per-project coalescing state for async `index.json` writes (`safe_id -> state dict`).
static var _index_write_states: Dictionary = {}

## Cache of history project directories already ensured on disk (`safe_id -> true`).
static var _ensured_dirs: Dictionary = {}

## Active project ID whose history is loaded in memory.
var _project_id: String = ""

## Ordered list of entry dicts (`seq`, `file`, `label`, `time_str`, `ts`, optional `snapshot`).
var _entries: Array[Dictionary] = []

## Index of the active snapshot in `_entries` (`-1` when empty).
var _current_index: int = -1

## Monotonic sequence counter for naming immutable `snap_<seq>.json` files.
var _next_seq: int = 1


## Loads persisted history for `project_id`, migrating legacy files and seeding if empty.
func load_for_project(project_id: String, initial_project: Dictionary) -> void:
	if not _project_id.is_empty():
		_flush_project(_project_id)
	_project_id = _sanitize_id(project_id)
	_entries.clear()
	_current_index = -1
	_next_seq = 1
	if _project_id.is_empty():
		return
	_flush_project(_project_id)
	var index_path: String = _get_index_path(_project_id)
	var legacy_path: String = _get_legacy_history_path(_project_id)
	if FileAccess.file_exists(index_path):
		_load_index_from_disk(index_path)
		if not _entries.is_empty() and FileAccess.file_exists(legacy_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))
	elif FileAccess.file_exists(legacy_path):
		_migrate_legacy_history(legacy_path)
	if _entries.is_empty() and not initial_project.is_empty():
		push_snapshot("Initial State", initial_project)


## Appends a new snapshot, prunes redo branch and oldest entries, and writes asynchronously.
func push_snapshot(
	label: String, snapshot: Dictionary, assume_immutable: bool = false
) -> void:
	if _project_id.is_empty() or snapshot.is_empty():
		return
	var files_to_remove: Array[String] = []
	if _current_index >= 0 and _current_index < _entries.size() - 1:
		for i: int in range(_current_index + 1, _entries.size()):
			var pruned_file: String = str(_entries[i].get("file", ""))
			if not pruned_file.is_empty():
				files_to_remove.append(pruned_file)
		_entries.resize(_current_index + 1)

	var seq: int = _next_seq
	_next_seq += 1
	var file_name: String = "snap_%d.json" % seq
	var snap_copy: Dictionary = snapshot if assume_immutable else snapshot.duplicate(true)
	var clean_label: String = label.strip_edges()
	_entries.append({
		"seq": seq,
		"file": file_name,
		"label": clean_label if not clean_label.is_empty() else "Edit",
		"time_str": Time.get_time_string_from_system(),
		"ts": Time.get_unix_time_from_system(),
		"snapshot": snap_copy
	})
	while _entries.size() > MAX_ENTRIES:
		var evicted: Dictionary = _entries[0]
		var evicted_file: String = str(evicted.get("file", ""))
		if not evicted_file.is_empty():
			files_to_remove.append(evicted_file)
		_entries.remove_at(0)
	_current_index = _entries.size() - 1

	_ensure_project_dir(_project_id)
	_dispatch_snapshot_write(_project_id, file_name, snap_copy)
	_save_index_to_disk()
	for old_file: String in files_to_remove:
		_remove_snapshot_file(_project_id, old_file)


## Blocks until all pending asynchronous snapshot and index writes complete.
func flush() -> void:
	if not _project_id.is_empty():
		_flush_project(_project_id)
		return
	var all_ids: Dictionary = {}
	for pid_var: Variant in _pending_tasks_by_project.keys():
		all_ids[str(pid_var)] = true
	_index_write_mutex.lock()
	for pid_var: Variant in _index_write_states.keys():
		all_ids[str(pid_var)] = true
	_index_write_mutex.unlock()
	for pid_var: Variant in all_ids.keys():
		_flush_project(str(pid_var))


## Returns true if an earlier snapshot exists to undo to.
func can_undo() -> bool:
	return _current_index > 0 and _current_index < _entries.size()


## Returns true if a later snapshot exists to redo to.
func can_redo() -> bool:
	return _current_index >= 0 and _current_index < _entries.size() - 1


## Moves back one snapshot, updates only `index.json`, and returns a deep copy (or `{}`).
func undo() -> Dictionary:
	if not can_undo():
		return {}
	_current_index -= 1
	_save_index_to_disk()
	return _extract_snapshot(_current_index)


## Moves forward one snapshot, updates only `index.json`, and returns a deep copy (or `{}`).
func redo() -> Dictionary:
	if not can_redo():
		return {}
	_current_index += 1
	_save_index_to_disk()
	return _extract_snapshot(_current_index)


## Jumps directly to `target_index`, updates only `index.json`, and returns a deep copy (or `{}`).
func jump_to(target_index: int) -> Dictionary:
	if target_index < 0 or target_index >= _entries.size():
		return {}
	_current_index = target_index
	_save_index_to_disk()
	return _extract_snapshot(_current_index)


## Clears all snapshots except the current project state (re-seeded at index 0).
func clear_keep_current(current_snapshot: Dictionary) -> void:
	if not _project_id.is_empty():
		_flush_project(_project_id)
		_remove_all_snapshot_files(_project_id)
	_entries.clear()
	_current_index = -1
	if not _project_id.is_empty() and not current_snapshot.is_empty():
		push_snapshot("Current State", current_snapshot)
	else:
		_save_index_to_disk()


## Replaces all history for `project_id` with ordered `{label, snapshot}` entries and flushes.
func seed_snapshots(project_id: String, entries: Array[Dictionary]) -> void:
	var safe_id: String = _sanitize_id(project_id)
	if safe_id.is_empty():
		return
	if not _project_id.is_empty() and _project_id != safe_id:
		_flush_project(_project_id)
	delete_for_project(safe_id)
	_project_id = safe_id
	_entries.clear()
	_current_index = -1
	_next_seq = 1
	for item: Dictionary in entries:
		var snap_var: Variant = item.get("snapshot")
		if not (snap_var is Dictionary):
			continue
		var snap: Dictionary = snap_var
		if snap.is_empty():
			continue
		var label: String = str(item.get("label", "Initial State")).strip_edges()
		push_snapshot(label if not label.is_empty() else "Initial State", snap)
	flush()


## Returns lightweight metadata dictionaries (`index`, `label`, `time_str`, `ts`) for all entries.
func get_entries_meta() -> Array[Dictionary]:
	var meta: Array[Dictionary] = []
	for i: int in range(_entries.size()):
		meta.append(get_entry_meta(i))
	return meta


## Non-destructively returns metadata for `index` without changing `_current_index`.
func get_entry_meta(index: int) -> Dictionary:
	if index < 0 or index >= _entries.size():
		return {}
	var entry: Dictionary = _entries[index]
	return {
		"index": index,
		"label": str(entry.get("label", "Edit")),
		"time_str": str(entry.get("time_str", "")),
		"ts": float(entry.get("ts", 0.0))
	}


## Non-destructively returns a deep copy of snapshot at `index` without mutating history state.
func get_snapshot_at(index: int) -> Dictionary:
	return _extract_snapshot(index)


## Returns the currently active snapshot index (`-1` if no entries exist).
func get_current_index() -> int:
	return _current_index


## Removes persisted history directory and any legacy file for `project_id`, clearing memory.
func delete_for_project(project_id: String) -> void:
	var safe_id: String = _sanitize_id(project_id)
	if safe_id.is_empty():
		return
	_flush_project(safe_id)
	_remove_project_dir(safe_id)
	var legacy_path: String = _get_legacy_history_path(safe_id)
	if FileAccess.file_exists(legacy_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))
	if _project_id == safe_id:
		_project_id = ""
		_entries.clear()
		_current_index = -1
		_next_seq = 1


## Detaches in-memory history and pending write task IDs for `project_id` without blocking I/O.
func detach_for_project(project_id: String) -> Dictionary:
	var safe_id: String = _sanitize_id(project_id)
	if safe_id.is_empty():
		return {
			"project_id": "",
			"task_ids": [] as Array[int],
			"history_dir_global": "",
			"legacy_path_global": ""
		}
	var task_ids: Array[int] = []
	var tasks_var: Variant = _pending_tasks_by_project.get(safe_id)
	if tasks_var is Dictionary:
		var tasks: Dictionary = tasks_var
		for file_key: Variant in tasks.keys():
			task_ids.append(int(tasks[file_key]))
		tasks.clear()
		_pending_tasks_by_project.erase(safe_id)
	if _project_id == safe_id:
		_project_id = ""
		_entries.clear()
		_current_index = -1
		_next_seq = 1
	return {
		"project_id": safe_id,
		"task_ids": task_ids,
		"history_dir_global": ProjectSettings.globalize_path(_get_project_dir(safe_id)),
		"legacy_path_global": ProjectSettings.globalize_path(_get_legacy_history_path(safe_id))
	}


## Worker-safe cleanup: waits for detached write tasks and deletes history directory/legacy file.
static func cleanup_detached_project_files(detached: Dictionary) -> bool:
	var task_ids_var: Variant = detached.get("task_ids")
	if task_ids_var is Array:
		for tid_var: Variant in (task_ids_var as Array):
			var tid: int = int(tid_var)
			if tid >= 0:
				WorkerThreadPool.wait_for_task_completion(tid)
	var ok: bool = true
	var history_dir_global: String = str(detached.get("history_dir_global", ""))
	if not history_dir_global.is_empty():
		ok = _remove_dir_global(history_dir_global) and ok
	var legacy_path_global: String = str(detached.get("legacy_path_global", ""))
	if not legacy_path_global.is_empty() and FileAccess.file_exists(legacy_path_global):
		if DirAccess.remove_absolute(legacy_path_global) != OK:
			ok = false
	return ok


## Returns a deep copy of the snapshot dict at `index`, lazily reading from disk if uncached.
func _extract_snapshot(index: int) -> Dictionary:
	if index < 0 or index >= _entries.size():
		return {}
	var entry: Dictionary = _entries[index]
	var snap_var: Variant = entry.get("snapshot")
	if snap_var is Dictionary:
		return (snap_var as Dictionary).duplicate(true)
	var file_name: String = str(entry.get("file", ""))
	if _project_id.is_empty() or file_name.is_empty():
		return {}
	_wait_for_file_task(_project_id, file_name)
	var snap_path: String = _get_snapshot_path(_project_id, file_name)
	if not FileAccess.file_exists(snap_path):
		return {}
	var text: String = FileAccess.get_file_as_string(snap_path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if parsed is Dictionary:
		var snap_dict: Dictionary = parsed
		entry["snapshot"] = snap_dict
		return snap_dict.duplicate(true)
	return {}


## Parses `index.json` metadata entries into `_entries` without eagerly loading snapshot files.
func _load_index_from_disk(index_path: String) -> void:
	var text: String = FileAccess.get_file_as_string(index_path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var max_seq: int = 0
	var arr_var: Variant = data.get("entries")
	if arr_var is Array:
		var arr: Array = arr_var
		for item_var: Variant in arr:
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var
			var seq: int = int(item.get("seq", 0))
			var file_name: String = str(item.get("file", ""))
			if seq <= 0 or file_name.is_empty():
				continue
			max_seq = maxi(max_seq, seq)
			_entries.append({
				"seq": seq,
				"file": file_name,
				"label": str(item.get("label", "Edit")),
				"time_str": str(item.get("time_str", "")),
				"ts": float(item.get("ts", 0.0))
			})
	_current_index = clampi(
		int(data.get("current_index", _entries.size() - 1)), -1, _entries.size() - 1
	)
	_next_seq = maxi(int(data.get("next_seq", max_seq + 1)), max_seq + 1)


## Migrates a legacy monolithic `<project_id>.history.json` file into per-snapshot storage.
func _migrate_legacy_history(legacy_path: String) -> void:
	var text: String = FileAccess.get_file_as_string(legacy_path)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var raw_entries: Array[Dictionary] = []
	var arr_var: Variant = data.get("entries")
	if arr_var is Array:
		var arr: Array = arr_var
		for item_var: Variant in arr:
			if item_var is Dictionary:
				raw_entries.append(item_var)
	var raw_current: int = int(data.get("current_index", raw_entries.size() - 1))
	if raw_entries.size() > MAX_ENTRIES:
		var drop_count: int = raw_entries.size() - MAX_ENTRIES
		raw_entries = raw_entries.slice(drop_count)
		raw_current -= drop_count

	_ensure_project_dir(_project_id)
	var all_ok: bool = true
	for item: Dictionary in raw_entries:
		var snap_var: Variant = item.get("snapshot")
		if not (snap_var is Dictionary):
			continue
		var seq: int = _next_seq
		_next_seq += 1
		var file_name: String = "snap_%d.json" % seq
		var snap_global: String = ProjectSettings.globalize_path(
			_get_snapshot_path(_project_id, file_name)
		)
		if not _write_compact_json_atomic(snap_global, snap_var as Dictionary):
			all_ok = false
			break
		_entries.append({
			"seq": seq,
			"file": file_name,
			"label": str(item.get("label", "Edit")),
			"time_str": str(item.get("time_str", "")),
			"ts": float(item.get("ts", 0.0))
		})
	_current_index = clampi(raw_current, -1, _entries.size() - 1)
	if all_ok and _save_index_to_disk(true):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(legacy_path))


## Atomically writes lightweight `index.json` asynchronously (coalesced) or synchronously.
func _save_index_to_disk(sync_write: bool = false) -> bool:
	if _project_id.is_empty():
		return false
	var meta_entries: Array[Dictionary] = []
	for entry: Dictionary in _entries:
		meta_entries.append({
			"seq": int(entry.get("seq", 0)),
			"file": str(entry.get("file", "")),
			"label": str(entry.get("label", "Edit")),
			"time_str": str(entry.get("time_str", "")),
			"ts": float(entry.get("ts", 0.0))
		})
	var payload: Dictionary = {
		"project_id": _project_id,
		"current_index": _current_index,
		"next_seq": _next_seq,
		"entries": meta_entries
	}
	var index_global: String = ProjectSettings.globalize_path(_get_index_path(_project_id))
	if sync_write:
		_ensure_project_dir(_project_id)
		return _write_compact_json_atomic(index_global, payload)
	_enqueue_index_write(_project_id, index_global, payload)
	return true


## Enqueues a per-project coalesced async `index.json` write on `WorkerThreadPool`.
static func _enqueue_index_write(
	safe_id: String, index_global: String, payload: Dictionary
) -> void:
	var old_tid: int = -1
	_index_write_mutex.lock()
	var state_var: Variant = _index_write_states.get(safe_id)
	var state: Dictionary = state_var if state_var is Dictionary else {
		"in_flight": false,
		"task_id": -1,
		"pending": false,
		"pending_path": "",
		"pending_payload": {}
	}
	_index_write_states[safe_id] = state
	if bool(state.get("in_flight", false)):
		state["pending"] = true
		state["pending_path"] = index_global
		state["pending_payload"] = payload
		_index_write_mutex.unlock()
		return
	old_tid = int(state.get("task_id", -1))
	state["in_flight"] = true
	state["pending"] = false
	state["pending_path"] = ""
	state["pending_payload"] = {}
	var tid: int = WorkerThreadPool.add_task(
		_worker_write_index.bind(safe_id, index_global, payload),
		false,
		"HistoryIndexSave"
	)
	state["task_id"] = tid
	_index_write_mutex.unlock()
	if old_tid != -1:
		WorkerThreadPool.wait_for_task_completion(old_tid)


## Worker task that writes `index.json` atomically and drains any coalesced latest payload.
static func _worker_write_index(
	safe_id: String, index_global: String, payload: Dictionary
) -> void:
	var cur_path: String = index_global
	var cur_payload: Dictionary = payload
	while true:
		var parent_dir: String = cur_path.get_base_dir()
		if not DirAccess.dir_exists_absolute(parent_dir):
			DirAccess.make_dir_recursive_absolute(parent_dir)
		_write_compact_json_atomic(cur_path, cur_payload)
		_index_write_mutex.lock()
		var state_var: Variant = _index_write_states.get(safe_id)
		if state_var is Dictionary:
			var state: Dictionary = state_var
			if bool(state.get("pending", false)):
				cur_path = str(state.get("pending_path", ""))
				cur_payload = state.get("pending_payload", {}) as Dictionary
				state["pending"] = false
				state["pending_path"] = ""
				state["pending_payload"] = {}
				_index_write_mutex.unlock()
				continue
			state["in_flight"] = false
		_index_write_mutex.unlock()
		return


## Waits for any pending coalesced `index.json` write task for `safe_id` to complete.
static func _flush_index_write(safe_id: String) -> void:
	while true:
		_index_write_mutex.lock()
		var state_var: Variant = _index_write_states.get(safe_id)
		if not (state_var is Dictionary):
			_index_write_mutex.unlock()
			return
		var state: Dictionary = state_var
		var tid: int = int(state.get("task_id", -1))
		var in_flight: bool = bool(state.get("in_flight", false))
		var has_pending: bool = bool(state.get("pending", false))
		if tid == -1 and not in_flight and not has_pending:
			_index_write_states.erase(safe_id)
			_index_write_mutex.unlock()
			return
		_index_write_mutex.unlock()
		if tid != -1:
			WorkerThreadPool.wait_for_task_completion(tid)
			_index_write_mutex.lock()
			var post_var: Variant = _index_write_states.get(safe_id)
			if post_var is Dictionary:
				var post: Dictionary = post_var
				if int(post.get("task_id", -1)) == tid:
					post["task_id"] = -1
				if not bool(post.get("in_flight", false)) and not bool(post.get("pending", false)):
					_index_write_states.erase(safe_id)
					_index_write_mutex.unlock()
					return
			_index_write_mutex.unlock()
		else:
			OS.delay_usec(100)


## Dispatches an asynchronous `WorkerThreadPool` task to serialize and write `snap_<seq>.json`.
func _dispatch_snapshot_write(safe_id: String, file_name: String, snap_copy: Dictionary) -> void:
	_prune_completed_tasks(safe_id)
	var snap_global: String = ProjectSettings.globalize_path(_get_snapshot_path(safe_id, file_name))
	var task_id: int = WorkerThreadPool.add_task(
		_write_snapshot_file_task.bind(snap_global, snap_copy)
	)
	var tasks: Dictionary = _get_project_tasks(safe_id)
	tasks[file_name] = task_id


## Worker task that serializes a single snapshot compactly and writes it atomically to disk.
static func _write_snapshot_file_task(snap_global: String, snap_data: Dictionary) -> void:
	_write_compact_json_atomic(snap_global, snap_data)


## Writes `payload` as compact JSON to `<target_global>.tmp` and renames atomically over target.
static func _write_compact_json_atomic(target_global: String, payload: Dictionary) -> bool:
	var tmp_global: String = target_global + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_global, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload))
	file.close()
	var err: Error = DirAccess.rename_absolute(tmp_global, target_global)
	if err != OK:
		DirAccess.remove_absolute(tmp_global)
		return false
	return true


## Waits for all pending snapshot and index worker tasks belonging to `safe_id`.
func _flush_project(safe_id: String) -> void:
	var tasks_var: Variant = _pending_tasks_by_project.get(safe_id)
	if tasks_var is Dictionary:
		var tasks: Dictionary = tasks_var
		for file_key: Variant in tasks.keys():
			var tid: int = int(tasks[file_key])
			WorkerThreadPool.wait_for_task_completion(tid)
		tasks.clear()
		_pending_tasks_by_project.erase(safe_id)
	_flush_index_write(safe_id)


## Waits for a specific snapshot file's pending worker task if still in-flight.
func _wait_for_file_task(safe_id: String, file_name: String) -> void:
	var tasks_var: Variant = _pending_tasks_by_project.get(safe_id)
	if not (tasks_var is Dictionary):
		return
	var tasks: Dictionary = tasks_var
	if not tasks.has(file_name):
		return
	var tid: int = int(tasks[file_name])
	WorkerThreadPool.wait_for_task_completion(tid)
	tasks.erase(file_name)
	if tasks.is_empty():
		_pending_tasks_by_project.erase(safe_id)


## Removes already-completed task IDs from `_pending_tasks_by_project[safe_id]`.
func _prune_completed_tasks(safe_id: String) -> void:
	var tasks_var: Variant = _pending_tasks_by_project.get(safe_id)
	if not (tasks_var is Dictionary):
		return
	var tasks: Dictionary = tasks_var
	var done_keys: Array[String] = []
	for file_key: Variant in tasks.keys():
		var tid: int = int(tasks[file_key])
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			done_keys.append(str(file_key))
	for k: String in done_keys:
		tasks.erase(k)
	if tasks.is_empty():
		_pending_tasks_by_project.erase(safe_id)


## Returns or initializes the pending task map for `safe_id`.
func _get_project_tasks(safe_id: String) -> Dictionary:
	var tasks_var: Variant = _pending_tasks_by_project.get(safe_id)
	if tasks_var is Dictionary:
		return tasks_var
	var fresh: Dictionary = {}
	_pending_tasks_by_project[safe_id] = fresh
	return fresh


## Deletes a single snapshot file after ensuring its async write task has finished.
func _remove_snapshot_file(safe_id: String, file_name: String) -> void:
	_wait_for_file_task(safe_id, file_name)
	var snap_path: String = _get_snapshot_path(safe_id, file_name)
	if FileAccess.file_exists(snap_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(snap_path))


## Deletes all `snap_*.json` and temporary files inside `user://history/<safe_id>/`.
func _remove_all_snapshot_files(safe_id: String) -> void:
	var dir_path: String = _get_project_dir(safe_id)
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.include_hidden = true
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	var to_delete: Array[String] = []
	while not entry.is_empty():
		if not dir.current_is_dir() and entry != INDEX_FILENAME:
			to_delete.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	for file_name: String in to_delete:
		var full_path: String = ProjectSettings.globalize_path("%s/%s" % [dir_path, file_name])
		DirAccess.remove_absolute(full_path)


## Deletes all files inside `user://history/<safe_id>/` and removes the directory itself.
func _remove_project_dir(safe_id: String) -> void:
	_ensured_dirs.erase(safe_id)
	var dir_global: String = ProjectSettings.globalize_path(_get_project_dir(safe_id))
	_remove_dir_global(dir_global)


## Deletes all files inside `dir_global` and removes the directory itself (worker-safe).
static func _remove_dir_global(dir_global: String) -> bool:
	if dir_global.is_empty() or not DirAccess.dir_exists_absolute(dir_global):
		return true
	var ok: bool = true
	var dir: DirAccess = DirAccess.open(dir_global)
	if dir != null:
		dir.include_hidden = true
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		var to_delete: Array[String] = []
		while not entry.is_empty():
			if not dir.current_is_dir():
				to_delete.append(entry)
			entry = dir.get_next()
		dir.list_dir_end()
		for file_name: String in to_delete:
			if DirAccess.remove_absolute(dir_global.path_join(file_name)) != OK:
				ok = false
	if DirAccess.remove_absolute(dir_global) != OK:
		ok = false
	return ok


## Ensures `user://history/<safe_id>/` exists on disk.
func _ensure_project_dir(safe_id: String) -> void:
	if _ensured_dirs.has(safe_id):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_get_project_dir(safe_id)))
	_ensured_dirs[safe_id] = true


## Returns the `user://history/<safe_id>` directory path.
func _get_project_dir(safe_id: String) -> String:
	return "%s/%s" % [HISTORY_DIR, safe_id]


## Returns the `user://history/<safe_id>/index.json` path.
func _get_index_path(safe_id: String) -> String:
	return "%s/%s/%s" % [HISTORY_DIR, safe_id, INDEX_FILENAME]


## Returns the `user://history/<safe_id>/<file_name>` path.
func _get_snapshot_path(safe_id: String, file_name: String) -> String:
	return "%s/%s/%s" % [HISTORY_DIR, safe_id, file_name]


## Returns the legacy `user://history/<safe_id>.history.json` path.
func _get_legacy_history_path(safe_id: String) -> String:
	return "%s/%s.history.json" % [HISTORY_DIR, safe_id]


## Sanitizes a project ID to safe filename characters.
func _sanitize_id(raw_id: String) -> String:
	var out: String = raw_id.strip_edges()
	for bad_char: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		out = out.replace(bad_char, "_")
	return out
