## Static helpers for inline video capability detection, clip resolution, and video linking.
class_name MediaStoreHelper
extends RefCounted

## Supported local video file extensions for breakdown linking.
const VIDEO_EXTENSIONS: Array[String] = ["mp4", "webm", "ogv"]


## Returns all available video clips for a beat (custom clip + manifest clips).
static func get_beat_clips(
	beat_id: int,
	custom_clips: Dictionary,
	manifest: Dictionary
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var custom_path: String = str(custom_clips.get(str(beat_id), ""))
	if not custom_path.is_empty() and FileAccess.file_exists(custom_path):
		result.append({
			"beat_id": beat_id, "clip_path": custom_path, "is_custom": true,
			"source_author": "Custom Clip", "source_title": "User Attached Clip",
			"caption": "Custom attached clip for Beat #%d" % beat_id
		})
	var clips_var: Variant = manifest.get("clips")
	if clips_var is Dictionary:
		var clips_d: Dictionary = clips_var
		var entry_var: Variant = clips_d.get(str(beat_id))
		if entry_var is Dictionary:
			var entry_d: Dictionary = entry_var
			var multi_var: Variant = entry_d.get("clips")
			if multi_var is Array:
				var multi_arr: Array = multi_var
				for item_var: Variant in multi_arr:
					if item_var is Dictionary:
						var item_d: Dictionary = item_var
						result.append(item_d.duplicate(true))
			elif not str(entry_d.get("clip_path", "")).is_empty():
				result.append(entry_d.duplicate(true))
	return result


## Returns true if the native FFmpegVideoStream GDExtension class is available.
static func is_inline_video_supported() -> bool:
	return ClassDB.class_exists(&"FFmpegVideoStream")


## Resolves `res://` or `user://` media paths to filesystem paths while blocking traversal.
static func resolve_media_path(raw_path: String) -> String:
	var trimmed: String = raw_path.strip_edges()
	if trimmed.is_empty():
		return ""
	if trimmed.begins_with("res://"):
		var res_resolved: String = _resolve_virtual_path(trimmed, "res://")
		if res_resolved.is_empty():
			return ""
		if FileAccess.file_exists(res_resolved):
			return res_resolved
		var rel_path: String = trimmed.trim_prefix("res://")
		var user_fallback: String = _resolve_virtual_path("user://" + rel_path, "user://")
		if not user_fallback.is_empty() and FileAccess.file_exists(user_fallback):
			return user_fallback
		return res_resolved
	if trimmed.begins_with("user://"):
		return _resolve_virtual_path(trimmed, "user://")
	return trimmed


## Resolves a virtual `res://` or `user://` path while blocking traversal segments.
static func _resolve_virtual_path(raw_path: String, scheme: String) -> String:
	var rel: String = raw_path.trim_prefix(scheme)
	if rel.is_empty() or rel.contains("\\"):
		return ""
	for seg: String in rel.split("/"):
		if seg == "..":
			return ""
	if scheme == "res://" and OS.has_feature("standalone"):
		var exe_dir: String = OS.get_executable_path().get_base_dir().simplify_path()
		var exe_rel: String = exe_dir.path_join(rel).simplify_path()
		var exe_prefix: String = exe_dir if exe_dir.ends_with("/") else exe_dir + "/"
		if exe_rel.begins_with(exe_prefix) and FileAccess.file_exists(exe_rel):
			return exe_rel
	var root_dir: String = ProjectSettings.globalize_path(scheme).simplify_path()
	var global_path: String = ProjectSettings.globalize_path(raw_path).simplify_path()
	var root_prefix: String = root_dir if root_dir.ends_with("/") else root_dir + "/"
	if not global_path.begins_with(root_prefix):
		return ""
	return global_path


## Returns true if `clip_path` exists on disk (supporting standalone `res://` and `user://`).
static func clip_file_exists(clip_path: String) -> bool:
	var trimmed: String = clip_path.strip_edges()
	if trimmed.is_empty():
		return false
	var resolved: String = resolve_media_path(trimmed)
	if resolved.is_empty():
		return false
	return FileAccess.file_exists(resolved) or FileAccess.file_exists(trimmed)


## Returns true if inline video playback is supported and `clip_path` exists on disk.
static func can_play_clip_locally(clip_path: String) -> bool:
	return is_inline_video_supported() and clip_file_exists(clip_path)


## Validates and prepares source/destination paths for copying a breakdown video.
static func prepare_breakdown_video_copy(
	source_path: String,
	video_id: String,
	videos_dir: String
) -> Dictionary:
	var trimmed: String = source_path.strip_edges()
	if trimmed.is_empty() or not FileAccess.file_exists(trimmed):
		return {}
	var ext: String = trimmed.get_extension().to_lower()
	if not VIDEO_EXTENSIONS.has(ext):
		return {}
	var src_abs: String = resolve_media_path(trimmed)
	if src_abs.is_empty():
		return {}

	var videos_abs: String = ProjectSettings.globalize_path(videos_dir)
	DirAccess.make_dir_recursive_absolute(videos_abs)

	var stem: String = _sanitize_stem(trimmed.get_file().get_basename())
	if stem.is_empty():
		stem = _sanitize_stem(video_id)
	if stem.is_empty():
		stem = "breakdown_video"
	var target_name: String = "%s.%s" % [stem, ext]
	var dest_abs: String = videos_abs.path_join(target_name)
	var needs_copy: bool = src_abs.simplify_path() != dest_abs.simplify_path()
	return {
		"target_name": target_name,
		"src_abs": src_abs,
		"dest_abs": dest_abs,
		"needs_copy": needs_copy
	}


## Validates and prepares source/destination paths for copying a custom beat clip.
static func prepare_custom_clip_copy(
	source_path: String,
	beat_id: int,
	custom_clips_dir: String
) -> Dictionary:
	var trimmed: String = source_path.strip_edges()
	if trimmed.begins_with("user://") or trimmed.begins_with("res://"):
		return {
			"dest_path": trimmed,
			"src_abs": "",
			"dest_abs": "",
			"needs_copy": false
		}
	if trimmed.is_empty() or not FileAccess.file_exists(trimmed):
		return {}
	var ext: String = trimmed.get_extension().to_lower()
	if not VIDEO_EXTENSIONS.has(ext):
		return {}
	var src_abs: String = resolve_media_path(trimmed)
	if src_abs.is_empty():
		return {}

	var clips_abs: String = ProjectSettings.globalize_path(custom_clips_dir)
	DirAccess.make_dir_recursive_absolute(clips_abs)

	var dest_path: String = "%s/beat_%02d_custom.%s" % [custom_clips_dir, beat_id, ext]
	var dest_abs: String = ProjectSettings.globalize_path(dest_path)
	var needs_copy: bool = src_abs.simplify_path() != dest_abs.simplify_path()
	return {
		"dest_path": dest_path,
		"src_abs": src_abs,
		"dest_abs": dest_abs,
		"needs_copy": needs_copy
	}


## Thread-safely copies `src_abs` to `dest_abs` via a sibling `.tmp` file and atomic rename.
static func copy_file_atomic(src_abs: String, dest_abs: String) -> Error:
	if src_abs.is_empty() or dest_abs.is_empty():
		return ERR_INVALID_PARAMETER
	if src_abs.simplify_path() == dest_abs.simplify_path():
		return OK
	var dest_dir: String = dest_abs.get_base_dir()
	if not dest_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dest_dir)
	var tmp_abs: String = "%s.%d.%d.tmp" % [
		dest_abs, OS.get_thread_caller_id(), Time.get_ticks_usec()
	]
	var copy_err: Error = DirAccess.copy_absolute(src_abs, tmp_abs)
	if copy_err != OK:
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)
		return copy_err
	var rename_err: Error = DirAccess.rename_absolute(tmp_abs, dest_abs)
	if rename_err != OK:
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)
		return rename_err
	return OK


## Copies or links a local MP4/WebM/OGV file into `videos_dir` and returns its filename.
static func link_breakdown_video(
	source_path: String,
	video_id: String,
	videos_dir: String
) -> String:
	var plan: Dictionary = prepare_breakdown_video_copy(source_path, video_id, videos_dir)
	if plan.is_empty():
		return ""
	var target_name: String = str(plan.get("target_name", ""))
	if not bool(plan.get("needs_copy", true)):
		return target_name
	var copy_err: Error = copy_file_atomic(
		str(plan.get("src_abs", "")),
		str(plan.get("dest_abs", ""))
	)
	return target_name if copy_err == OK else ""


## Copies a custom clip into `custom_clips_dir` and returns the saved `user://` path.
static func import_custom_clip_file(
	source_path: String,
	beat_id: int,
	custom_clips_dir: String
) -> String:
	var plan: Dictionary = prepare_custom_clip_copy(source_path, beat_id, custom_clips_dir)
	if plan.is_empty():
		return ""
	var dest_path: String = str(plan.get("dest_path", ""))
	if not bool(plan.get("needs_copy", true)):
		return dest_path
	var copy_err: Error = copy_file_atomic(
		str(plan.get("src_abs", "")),
		str(plan.get("dest_abs", ""))
	)
	return dest_path if copy_err == OK else ""


## Sanitizes a filename stem to safe cross-platform filesystem characters.
static func _sanitize_stem(raw_name: String) -> String:
	var out: String = raw_name.strip_edges()
	for bad_char: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		out = out.replace(bad_char, "_")
	return out
