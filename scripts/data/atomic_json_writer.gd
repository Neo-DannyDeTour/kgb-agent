## Crash-safe atomic JSON file writer using sibling temporary file + flush + rename.
class_name AtomicJsonWriter
extends RefCounted


## Serializes `data` to formatted JSON and atomically replaces `path` via a sibling `.tmp` file.
static func write_json(path: String, data: Dictionary, indent: String = "\t") -> Error:
	var json_text: String = JSON.stringify(data, indent)
	var tmp_path: String = path + ".tmp"
	var abs_target: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)

	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		var open_err: Error = FileAccess.get_open_error()
		return open_err if open_err != OK else ERR_CANT_OPEN

	file.store_string(json_text)
	var write_err: Error = file.get_error()
	file.flush()
	if write_err == OK:
		write_err = file.get_error()
	file.close()

	if write_err != OK:
		_remove_if_exists(abs_tmp)
		return write_err

	var rename_err: Error = _replace_file_safely(abs_tmp, abs_target)
	if rename_err != OK:
		_remove_if_exists(abs_tmp)
		return rename_err
	return OK


## Renames `abs_tmp` over `abs_target`, handling platforms where rename fails if target exists.
static func _replace_file_safely(abs_tmp: String, abs_target: String) -> Error:
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err == OK:
		return OK

	if not FileAccess.file_exists(abs_target):
		return rename_err

	var abs_bak: String = abs_target + ".bak"
	_remove_if_exists(abs_bak)
	var bak_err: Error = DirAccess.rename_absolute(abs_target, abs_bak)
	if bak_err != OK:
		return rename_err

	rename_err = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err == OK:
		_remove_if_exists(abs_bak)
		return OK

	DirAccess.rename_absolute(abs_bak, abs_target)
	return rename_err


## Removes an absolute file path if it exists on disk.
static func _remove_if_exists(abs_path: String) -> void:
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
