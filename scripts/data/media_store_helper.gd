## Static helpers for inline video capability detection, clip resolution, and video linking.
class_name MediaStoreHelper
extends RefCounted

## Supported local video file extensions for breakdown linking.
const VIDEO_EXTENSIONS: Array[String] = ["mp4", "webm", "ogv"]

## Target virtual directory for imported optional media-pack MP4 clips.
const MEDIA_PACK_CLIPS_DIR: String = "user://assets/clips"

## Maximum number of ZIP entries allowed in a media-pack archive (zip-bomb guard).
const MEDIA_PACK_MAX_ENTRIES: int = 512

## Maximum uncompressed size (256 MB) allowed for a single extracted MP4 clip.
const MEDIA_PACK_MAX_FILE_BYTES: int = 268435456

## Maximum cumulative uncompressed size (4 GB) allowed across a media-pack archive.
const MEDIA_PACK_MAX_TOTAL_BYTES: int = 4294967296

## Default release archive filename for optional offline media-pack clips.
const MEDIA_PACK_ASSET_NAME: String = "KGB_Agent-media-pack-clips.zip"

## Temporary download path for 1-click media-pack archive installation.
const MEDIA_PACK_TMP_ZIP_PATH: String = "user://media_pack_download.tmp.zip"

## GitHub Releases latest API endpoint for fetching the optional media pack URL.
const MEDIA_PACK_RELEASE_API_URL: String = (
	"https://api.github.com/repos/Neo-DannyDeTour/kgb-agent/releases/latest"
)

## Preloaded URL safety validator.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Allowed HTTPS host prefixes for media-pack archive downloads.
const MEDIA_PACK_ALLOWED_URL_PREFIXES: Array[String] = [
	"https://github.com/",
	"https://objects.githubusercontent.com/"
]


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


## Returns true if a ZIP entry path contains traversal, separators, drive prefixes, or controls.
static func is_unsafe_zip_entry_path(entry_name: String) -> bool:
	if entry_name.is_empty() or entry_name.strip_edges().is_empty():
		return true
	if entry_name.contains("\\") or entry_name.begins_with("/") or entry_name.contains(":"):
		return true
	for i: int in range(entry_name.length()):
		var code: int = entry_name.unicode_at(i)
		if code < 32 or code == 127:
			return true
	for seg: String in entry_name.split("/"):
		if seg == "..":
			return true
	return false


## Extracts target `<name>.mp4` filename if entry matches `assets/clips/<name>.mp4` or `<name>.mp4`.
static func extract_media_pack_target_name(entry_name: String) -> String:
	if is_unsafe_zip_entry_path(entry_name) or entry_name.ends_with("/"):
		return ""
	var candidate: String = entry_name
	if candidate.begins_with("assets/clips/"):
		candidate = candidate.trim_prefix("assets/clips/")
	if candidate.contains("/") or candidate.begins_with("."):
		return ""
	if candidate.get_extension().to_lower() != "mp4" or candidate.get_basename().is_empty():
		return ""
	return candidate


## Thread-safely writes `data` to `dest_abs` via a sibling `.tmp` file and atomic rename.
static func write_bytes_atomic(dest_abs: String, data: PackedByteArray) -> Error:
	if dest_abs.is_empty():
		return ERR_INVALID_PARAMETER
	var dest_dir: String = dest_abs.get_base_dir()
	if not dest_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(dest_dir)
	var tmp_abs: String = "%s.%d.%d.tmp" % [
		dest_abs, OS.get_thread_caller_id(), Time.get_ticks_usec()
	]
	var f: FileAccess = FileAccess.open(tmp_abs, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(data)
	var store_err: Error = f.get_error()
	f.close()
	if store_err != OK:
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)
		return store_err
	var rename_err: Error = DirAccess.rename_absolute(tmp_abs, dest_abs)
	if rename_err != OK:
		if FileAccess.file_exists(tmp_abs):
			DirAccess.remove_absolute(tmp_abs)
		return rename_err
	return OK


## Safely extracts valid `.mp4` clips from `zip_abs_path` into `dest_dir_abs` using `ZIPReader`.
static func extract_media_pack_zip(
	zip_abs_path: String,
	dest_dir_abs: String = "",
	progress_cb: Callable = Callable(),
	max_entries: int = MEDIA_PACK_MAX_ENTRIES,
	max_file_bytes: int = MEDIA_PACK_MAX_FILE_BYTES,
	max_total_bytes: int = MEDIA_PACK_MAX_TOTAL_BYTES
) -> Dictionary:
	var target_dir: String = (
		dest_dir_abs.strip_edges() if not dest_dir_abs.strip_edges().is_empty()
		else ProjectSettings.globalize_path(MEDIA_PACK_CLIPS_DIR)
	)
	var reader: ZIPReader = ZIPReader.new()
	if zip_abs_path.strip_edges().is_empty() or reader.open(zip_abs_path) != OK:
		return _make_zip_result(false, "open_failed", 0, 0, 0)
	var files: PackedStringArray = reader.get_files()
	var scan: Dictionary = _scan_media_pack_entries(files, max_entries)
	if not bool(scan.get("ok", false)):
		reader.close()
		return _make_zip_result(
			false, str(scan.get("error_code", "open_failed")), 0,
			int(scan.get("skipped_count", 0)), 0
		)
	var valid_entries: Array = scan.get("entries", [])
	var skipped_count: int = int(scan.get("skipped_count", 0))
	var res: Dictionary = _write_media_pack_entries(
		reader, valid_entries, target_dir, skipped_count,
		progress_cb, max_file_bytes, max_total_bytes
	)
	reader.close()
	return res


## Pre-flight validates all ZIP entries before writing anything to disk.
static func _scan_media_pack_entries(
	files: PackedStringArray,
	max_entries: int
) -> Dictionary:
	if files.size() > max_entries:
		return {"ok": false, "error_code": "too_many_entries", "skipped_count": 0}
	var valid_entries: Array = []
	var skipped_count: int = 0
	for entry_name: String in files:
		if is_unsafe_zip_entry_path(entry_name):
			return {"ok": false, "error_code": "unsafe_entry", "skipped_count": skipped_count}
		if entry_name == "assets/" or entry_name == "assets/clips/":
			continue
		var target_name: String = extract_media_pack_target_name(entry_name)
		if target_name.is_empty():
			skipped_count += 1
			continue
		valid_entries.append({"entry": entry_name, "target": target_name})
	if valid_entries.is_empty():
		return {"ok": false, "error_code": "no_clips", "skipped_count": skipped_count}
	return {"ok": true, "entries": valid_entries, "skipped_count": skipped_count}


## Extracts validated `.mp4` entries into `target_dir` while enforcing uncompressed size caps.
static func _write_media_pack_entries(
	reader: ZIPReader,
	valid_entries: Array,
	target_dir: String,
	skipped_count: int,
	progress_cb: Callable,
	max_file_bytes: int,
	max_total_bytes: int
) -> Dictionary:
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(target_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(target_dir):
		return _make_zip_result(false, "write_failed", 0, skipped_count, 0)
	var extracted: int = 0
	var total_bytes: int = 0
	var total_count: int = valid_entries.size()
	for item_var: Variant in valid_entries:
		var item: Dictionary = item_var
		var entry_name: String = str(item.get("entry", ""))
		var target_name: String = str(item.get("target", ""))
		var bytes: PackedByteArray = reader.read_file(entry_name)
		if bytes.size() > max_file_bytes:
			return _make_zip_result(false, "file_too_large", extracted, skipped_count, total_bytes)
		total_bytes += bytes.size()
		if total_bytes > max_total_bytes:
			return _make_zip_result(
				false, "archive_too_large", extracted, skipped_count, total_bytes
			)
		var dest_abs: String = target_dir.path_join(target_name)
		if write_bytes_atomic(dest_abs, bytes) != OK:
			return _make_zip_result(false, "write_failed", extracted, skipped_count, total_bytes)
		extracted += 1
		if progress_cb.is_valid():
			progress_cb.call(extracted, total_count)
	return _make_zip_result(true, "", extracted, skipped_count, total_bytes)


## Builds a standardized result dictionary for `extract_media_pack_zip`.
static func _make_zip_result(
	ok: bool,
	error_code: String,
	extracted_count: int,
	skipped_count: int,
	total_bytes: int
) -> Dictionary:
	return {
		"ok": ok,
		"error_code": error_code,
		"extracted_count": extracted_count,
		"skipped_count": skipped_count,
		"total_bytes": total_bytes
	}


## Extracts and validates a media-pack release asset URL from GitHub release JSON.
static func parse_media_pack_release_asset(
	release_json: Dictionary,
	asset_name: String = MEDIA_PACK_ASSET_NAME
) -> Dictionary:
	var assets_var: Variant = release_json.get("assets")
	if not (assets_var is Array):
		return {"ok": false, "url": "", "size": 0, "error": "missing_asset"}
	var target: String = asset_name.strip_edges()
	for entry_var: Variant in (assets_var as Array):
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		if str(entry.get("name", "")).strip_edges() != target:
			continue
		var dl_url: String = str(entry.get("browser_download_url", "")).strip_edges()
		if not is_valid_media_pack_url(dl_url):
			return {"ok": false, "url": "", "size": 0, "error": "untrusted_url"}
		return {
			"ok": true,
			"url": dl_url,
			"size": maxi(0, int(entry.get("size", 0))),
			"error": ""
		}
	return {"ok": false, "url": "", "size": 0, "error": "missing_asset"}


## Returns true if `url` is a valid HTTPS URL hosted on GitHub release domains.
static func is_valid_media_pack_url(url: String) -> bool:
	var trimmed: String = url.strip_edges()
	if not SafeLauncherCls.is_valid_web_url(trimmed):
		return false
	var lower: String = trimmed.to_lower()
	for prefix: String in MEDIA_PACK_ALLOWED_URL_PREFIXES:
		if lower.begins_with(prefix):
			return true
	return false


## Deletes the temporary media-pack download archive if present.
static func cleanup_media_pack_tmp(tmp_path: String = MEDIA_PACK_TMP_ZIP_PATH) -> void:
	var abs_path: String = ProjectSettings.globalize_path(tmp_path)
	if not abs_path.is_empty() and FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


## Formats byte progress as human-readable megabytes (e.g. `12.4 / 45.0 MB`).
static func format_download_progress(downloaded_bytes: int, total_bytes: int) -> String:
	var dl_mb: float = float(maxi(0, downloaded_bytes)) / 1048576.0
	if total_bytes > 0:
		var tot_mb: float = float(total_bytes) / 1048576.0
		return "%.1f / %.1f MB" % [dl_mb, tot_mb]
	return "%.1f MB" % dl_mb
