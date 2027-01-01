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

## Maximum on-disk archive size (4 GiB - 1 byte) for standard non-ZIP64 media packs.
## ZIP64 archives are intentionally disallowed to prevent 64-bit zip-bomb evasion.
const MEDIA_PACK_MAX_ARCHIVE_BYTES: int = 4294967295

const _ZIP_SIG_EOCD: int = 0x06054b50
const _ZIP_SIG_ZIP64_LOCATOR: int = 0x07064b50
const _ZIP_SIG_CD_HEADER: int = 0x02014b50
const _ZIP_SIG_LOCAL_HEADER: int = 0x04034b50
const _ZIP_EOCD_MIN_BYTES: int = 22
const _ZIP_MAX_COMMENT_BYTES: int = 65535
const _ZIP_CD_HEADER_BYTES: int = 46
const _ZIP_LOCAL_HEADER_BYTES: int = 30
const _ZIP_FLAG_DATA_DESCRIPTOR: int = 0x0008
const _ZIP_U16_MAX: int = 0xFFFF
const _ZIP_U32_MAX: int = 0xFFFFFFFF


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
	max_total_bytes: int = MEDIA_PACK_MAX_TOTAL_BYTES,
	max_archive_bytes: int = MEDIA_PACK_MAX_ARCHIVE_BYTES
) -> Dictionary:
	var target_dir: String = (
		dest_dir_abs.strip_edges() if not dest_dir_abs.strip_edges().is_empty()
		else ProjectSettings.globalize_path(MEDIA_PACK_CLIPS_DIR)
	)
	var header_err: String = _validate_media_pack_zip_headers(
		zip_abs_path, max_entries, max_file_bytes, max_total_bytes, max_archive_bytes
	)
	if not header_err.is_empty():
		return _make_zip_result(false, header_err, 0, 0, 0)
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(zip_abs_path) != OK:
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


## Pre-validates archive size, EOCD, Central Directory, and Local File Headers before inflation.
## Standard non-ZIP64 archives under 4 GiB pass; ZIP64 and data-descriptor archives are rejected.
static func _validate_media_pack_zip_headers(
	zip_abs_path: String,
	max_entries: int,
	max_file_bytes: int,
	max_total_bytes: int,
	max_archive_bytes: int
) -> String:
	if zip_abs_path.strip_edges().is_empty():
		return "open_failed"
	var f: FileAccess = FileAccess.open(zip_abs_path, FileAccess.READ)
	if f == null:
		return "open_failed"
	var file_len: int = f.get_length()
	if file_len < _ZIP_EOCD_MIN_BYTES:
		f.close()
		return "open_failed"
	if file_len > max_archive_bytes:
		f.close()
		return "archive_too_large"
	var eocd: Dictionary = _parse_zip_eocd(f, file_len, max_entries)
	if not bool(eocd.get("ok", false)):
		f.close()
		return str(eocd.get("error_code", "open_failed"))
	var cd_err: String = _validate_zip_central_directory(
		f, eocd, max_file_bytes, max_total_bytes
	)
	f.close()
	return cd_err


## Locates and validates the ZIP End of Central Directory record (handling trailing comments).
static func _parse_zip_eocd(f: FileAccess, file_len: int, max_entries: int) -> Dictionary:
	var tail_size: int = mini(file_len, _ZIP_EOCD_MIN_BYTES + _ZIP_MAX_COMMENT_BYTES)
	var tail_start: int = file_len - tail_size
	f.seek(tail_start)
	var tail: PackedByteArray = f.get_buffer(tail_size)
	var eocd_rel: int = _find_eocd_offset(tail) if tail.size() == tail_size else -1
	if eocd_rel < 0:
		return {"ok": false, "error_code": "open_failed"}
	var eocd_abs: int = tail_start + eocd_rel
	if _has_zip64_locator(f, eocd_abs):
		return {"ok": false, "error_code": "open_failed"}
	return _decode_eocd_fields(tail, eocd_rel, eocd_abs, max_entries)


## Scans `tail` backwards for a valid EOCD signature matching its declared comment length.
static func _find_eocd_offset(tail: PackedByteArray) -> int:
	var tail_size: int = tail.size()
	for i: int in range(tail_size - _ZIP_EOCD_MIN_BYTES, -1, -1):
		if tail.decode_u32(i) == _ZIP_SIG_EOCD:
			var comment_len: int = tail.decode_u16(i + 20)
			if i + _ZIP_EOCD_MIN_BYTES + comment_len == tail_size:
				return i
	return -1


## Returns true if a ZIP64 EOCD Locator (`0x07064b50`) immediately precedes `eocd_abs`.
static func _has_zip64_locator(f: FileAccess, eocd_abs: int) -> bool:
	if eocd_abs < 20:
		return false
	f.seek(eocd_abs - 20)
	var loc_sig: PackedByteArray = f.get_buffer(4)
	return loc_sig.size() == 4 and loc_sig.decode_u32(0) == _ZIP_SIG_ZIP64_LOCATOR


## Decodes EOCD fields and rejects ZIP64 sentinels, multi-disk archives, and invalid bounds.
static func _decode_eocd_fields(
	tail: PackedByteArray,
	eocd_rel: int,
	eocd_abs: int,
	max_entries: int
) -> Dictionary:
	var disk_num: int = tail.decode_u16(eocd_rel + 4)
	var cd_disk: int = tail.decode_u16(eocd_rel + 6)
	var disk_entries: int = tail.decode_u16(eocd_rel + 8)
	var total_entries: int = tail.decode_u16(eocd_rel + 10)
	var cd_size: int = tail.decode_u32(eocd_rel + 12)
	var cd_offset: int = tail.decode_u32(eocd_rel + 16)
	if (
		disk_num == _ZIP_U16_MAX or cd_disk == _ZIP_U16_MAX
		or disk_entries == _ZIP_U16_MAX or total_entries == _ZIP_U16_MAX
		or cd_size == _ZIP_U32_MAX or cd_offset == _ZIP_U32_MAX
	):
		return {"ok": false, "error_code": "open_failed"}
	if disk_num != 0 or cd_disk != 0 or disk_entries != total_entries:
		return {"ok": false, "error_code": "open_failed"}
	if total_entries > max_entries:
		return {"ok": false, "error_code": "too_many_entries"}
	if cd_offset + cd_size > eocd_abs or cd_size < total_entries * _ZIP_CD_HEADER_BYTES:
		return {"ok": false, "error_code": "open_failed"}
	return {
		"ok": true, "total_entries": total_entries, "cd_size": cd_size, "cd_offset": cd_offset
	}


## Walks all Central Directory entries to verify declared sizes, LFH consistency, and caps.
static func _validate_zip_central_directory(
	f: FileAccess,
	eocd: Dictionary,
	max_file_bytes: int,
	max_total_bytes: int
) -> String:
	var total_entries: int = int(eocd.get("total_entries", 0))
	var cd_offset: int = int(eocd.get("cd_offset", 0))
	var cd_end: int = cd_offset + int(eocd.get("cd_size", 0))
	var pos: int = cd_offset
	var total_uncompressed: int = 0
	for _idx: int in range(total_entries):
		var entry: Dictionary = _read_cd_entry(f, pos, cd_end)
		if not bool(entry.get("ok", false)):
			return str(entry.get("error_code", "open_failed"))
		pos = int(entry.get("next_pos", 0))
		var lfh_err: String = _validate_local_header_consistency(f, entry, cd_offset)
		if not lfh_err.is_empty():
			return lfh_err
		var uncomp_size: int = int(entry.get("uncompressed_size", 0))
		if uncomp_size > max_file_bytes:
			return "file_too_large"
		total_uncompressed += uncomp_size
		if total_uncompressed > max_total_bytes:
			return "archive_too_large"
	return ""


## Reads one Central Directory record at `pos` and rejects malformed, ZIP64, or bit-3 entries.
static func _read_cd_entry(f: FileAccess, pos: int, cd_end: int) -> Dictionary:
	if pos + _ZIP_CD_HEADER_BYTES > cd_end:
		return {"ok": false, "error_code": "open_failed"}
	f.seek(pos)
	var hdr: PackedByteArray = f.get_buffer(_ZIP_CD_HEADER_BYTES)
	if hdr.size() != _ZIP_CD_HEADER_BYTES or hdr.decode_u32(0) != _ZIP_SIG_CD_HEADER:
		return {"ok": false, "error_code": "open_failed"}
	var flags: int = hdr.decode_u16(8)
	var comp_size: int = hdr.decode_u32(20)
	var uncomp_size: int = hdr.decode_u32(24)
	var name_len: int = hdr.decode_u16(28)
	var extra_len: int = hdr.decode_u16(30)
	var comment_len: int = hdr.decode_u16(32)
	var local_offset: int = hdr.decode_u32(42)
	if (
		(flags & _ZIP_FLAG_DATA_DESCRIPTOR) != 0
		or comp_size == _ZIP_U32_MAX or uncomp_size == _ZIP_U32_MAX
		or local_offset == _ZIP_U32_MAX
	):
		return {"ok": false, "error_code": "open_failed"}
	var next_pos: int = pos + _ZIP_CD_HEADER_BYTES + name_len + extra_len + comment_len
	if next_pos > cd_end:
		return {"ok": false, "error_code": "open_failed"}
	var name_str: String = f.get_buffer(name_len).get_string_from_utf8()
	var extra_bytes: PackedByteArray = (
		f.get_buffer(extra_len) if extra_len > 0 else PackedByteArray()
	)
	if _has_zip64_extra_field(extra_bytes) or (name_str.ends_with("/") and uncomp_size != 0):
		return {"ok": false, "error_code": "open_failed"}
	return {
		"ok": true,
		"compressed_size": comp_size,
		"uncompressed_size": uncomp_size,
		"local_offset": local_offset,
		"next_pos": next_pos
	}


## Returns true if a ZIP extra field buffer contains a ZIP64 extended info header (`0x0001`).
static func _has_zip64_extra_field(extra: PackedByteArray) -> bool:
	var offset: int = 0
	var length: int = extra.size()
	while offset + 4 <= length:
		var header_id: int = extra.decode_u16(offset)
		var data_size: int = extra.decode_u16(offset + 2)
		if header_id == 0x0001:
			return true
		offset += 4 + data_size
	return false


## Cross-checks Local File Header sizes against Central Directory and rejects bit-3 descriptors.
static func _validate_local_header_consistency(
	f: FileAccess,
	entry: Dictionary,
	cd_offset: int
) -> String:
	var local_offset: int = int(entry.get("local_offset", 0))
	if local_offset + _ZIP_LOCAL_HEADER_BYTES > cd_offset:
		return "open_failed"
	f.seek(local_offset)
	var lfh: PackedByteArray = f.get_buffer(_ZIP_LOCAL_HEADER_BYTES)
	if lfh.size() != _ZIP_LOCAL_HEADER_BYTES or lfh.decode_u32(0) != _ZIP_SIG_LOCAL_HEADER:
		return "open_failed"
	var lfh_flags: int = lfh.decode_u16(6)
	var lfh_comp: int = lfh.decode_u32(18)
	var lfh_uncomp: int = lfh.decode_u32(22)
	var lfh_name_len: int = lfh.decode_u16(26)
	var lfh_extra_len: int = lfh.decode_u16(28)
	if (
		(lfh_flags & _ZIP_FLAG_DATA_DESCRIPTOR) != 0
		or lfh_comp == _ZIP_U32_MAX or lfh_uncomp == _ZIP_U32_MAX
	):
		return "open_failed"
	var lfh_data_start: int = local_offset + _ZIP_LOCAL_HEADER_BYTES + lfh_name_len + lfh_extra_len
	var has_lfh_zip64_extra: bool = false
	if lfh_extra_len > 0 and lfh_data_start <= cd_offset:
		f.seek(local_offset + _ZIP_LOCAL_HEADER_BYTES + lfh_name_len)
		has_lfh_zip64_extra = _has_zip64_extra_field(f.get_buffer(lfh_extra_len))
	if (
		lfh_data_start + lfh_comp > cd_offset
		or has_lfh_zip64_extra
		or lfh_uncomp != int(entry.get("uncompressed_size", -1))
		or lfh_comp != int(entry.get("compressed_size", -1))
	):
		return "open_failed"
	return ""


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
