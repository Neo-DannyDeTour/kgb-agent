## Persistent per-project undo/redo snapshot history stored in `user://history/`.
class_name HistoryManager
extends RefCounted

## Maximum number of snapshots kept per project.
const MAX_ENTRIES: int = 50

## Separate storage directory so project listings never collide with history files.
const HISTORY_DIR: String = "user://history"

## Active project ID whose history is loaded in memory.
var _project_id: String = ""

## Ordered list of snapshot entries (`{"label", "time_str", "ts", "snapshot"}`).
var _entries: Array[Dictionary] = []

## Index of the active snapshot in `_entries` (`-1` when empty).
var _current_index: int = -1


## Loads persisted history for `project_id`, seeding with `initial_project` if empty.
func load_for_project(project_id: String, initial_project: Dictionary) -> void:
	_project_id = _sanitize_id(project_id)
	_entries.clear()
	_current_index = -1
	if _project_id.is_empty():
		return
	var path: String = _get_history_path(_project_id)
	if FileAccess.file_exists(path):
		var text: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		if parsed is Dictionary:
			var data: Dictionary = parsed
			var arr_var: Variant = data.get("entries")
			if arr_var is Array:
				var arr: Array = arr_var
				for item_var: Variant in arr:
					if item_var is Dictionary:
						_entries.append(item_var)
			_current_index = clampi(
				int(data.get("current_index", _entries.size() - 1)), -1, _entries.size() - 1
			)
	if _entries.is_empty() and not initial_project.is_empty():
		push_snapshot("Initial State", initial_project)


## Appends a new snapshot, drops any redo branch after `_current_index`, and trims to MAX_ENTRIES.
func push_snapshot(label: String, snapshot: Dictionary) -> void:
	if _project_id.is_empty() or snapshot.is_empty():
		return
	if _current_index >= 0 and _current_index < _entries.size() - 1:
		_entries.resize(_current_index + 1)
	_entries.append({
		"label": label.strip_edges() if not label.strip_edges().is_empty() else "Edit",
		"time_str": Time.get_time_string_from_system(),
		"ts": Time.get_unix_time_from_system(),
		"snapshot": snapshot.duplicate(true)
	})
	while _entries.size() > MAX_ENTRIES:
		_entries.remove_at(0)
	_current_index = _entries.size() - 1
	_save_to_disk()


## Returns true if an earlier snapshot exists to undo to.
func can_undo() -> bool:
	return _current_index > 0 and _current_index < _entries.size()


## Returns true if a later snapshot exists to redo to.
func can_redo() -> bool:
	return _current_index >= 0 and _current_index < _entries.size() - 1


## Moves back one snapshot and returns a deep copy of its project dict (or `{}`).
func undo() -> Dictionary:
	if not can_undo():
		return {}
	_current_index -= 1
	_save_to_disk()
	return _extract_snapshot(_current_index)


## Moves forward one snapshot and returns a deep copy of its project dict (or `{}`).
func redo() -> Dictionary:
	if not can_redo():
		return {}
	_current_index += 1
	_save_to_disk()
	return _extract_snapshot(_current_index)


## Jumps directly to `target_index` and returns a deep copy of its project dict (or `{}`).
func jump_to(target_index: int) -> Dictionary:
	if target_index < 0 or target_index >= _entries.size():
		return {}
	_current_index = target_index
	_save_to_disk()
	return _extract_snapshot(_current_index)


## Clears all snapshots except the current project state (re-seeded at index 0).
func clear_keep_current(current_snapshot: Dictionary) -> void:
	_entries.clear()
	_current_index = -1
	if not _project_id.is_empty() and not current_snapshot.is_empty():
		push_snapshot("Current State", current_snapshot)
	else:
		_save_to_disk()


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


## Removes the persisted history file for `project_id` and clears memory if currently loaded.
func delete_for_project(project_id: String) -> void:
	var safe_id: String = _sanitize_id(project_id)
	if safe_id.is_empty():
		return
	var path: String = _get_history_path(safe_id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if _project_id == safe_id:
		_project_id = ""
		_entries.clear()
		_current_index = -1


## Returns a deep copy of the snapshot dict at `index`, or `{}` if missing.
func _extract_snapshot(index: int) -> Dictionary:
	if index < 0 or index >= _entries.size():
		return {}
	var snap_var: Variant = _entries[index].get("snapshot")
	if snap_var is Dictionary:
		return (snap_var as Dictionary).duplicate(true)
	return {}


## Writes current history buffer to `user://history/<project_id>.history.json`.
func _save_to_disk() -> void:
	if _project_id.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HISTORY_DIR))
	var path: String = _get_history_path(_project_id)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	var payload: Dictionary = {
		"project_id": _project_id,
		"current_index": _current_index,
		"entries": _entries
	}
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()


## Returns the `user://history/<id>.history.json` path.
func _get_history_path(safe_id: String) -> String:
	return "%s/%s.history.json" % [HISTORY_DIR, safe_id]


## Sanitizes a project ID to safe filename characters.
func _sanitize_id(raw_id: String) -> String:
	var out: String = raw_id.strip_edges()
	for bad_char: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		out = out.replace(bad_char, "_")
	return out
