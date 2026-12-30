## Portable `.kgb.zip` project bundle exporter/importer and project media directory helpers.
class_name ProjectBundle
extends RefCounted

## Format version written into `manifest.json` inside `.kgb.zip` bundles.
const BUNDLE_VERSION: int = 1

## Maximum allowed `.kgb.zip` archive file size on disk (250 MiB).
const MAX_ARCHIVE_BYTES: int = 250 * 1024 * 1024

## Maximum allowed number of entries inside a `.kgb.zip` archive.
const MAX_ARCHIVE_ENTRIES: int = 500

## Maximum allowed uncompressed size of `project.json` (10 MiB).
const MAX_PROJECT_JSON_BYTES: int = 10 * 1024 * 1024

## Maximum allowed uncompressed size of a single `media/*` or auxiliary entry (50 MiB).
const MAX_MEDIA_ENTRY_BYTES: int = 50 * 1024 * 1024

## Maximum allowed cumulative uncompressed bytes across all entries (250 MiB).
const MAX_TOTAL_UNCOMPRESSED_BYTES: int = 250 * 1024 * 1024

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

## Project schema helper preload for normalization and beat counting.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Centralized media path and extension allowlist validator.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Safe raster image extensions allowed inside `.kgb.zip` media entries (excludes SVG).
const SAFE_IMAGE_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp"]

## Counter tracking ZIP archive opens via `_open_and_validate_zip` for regression tests.
static var _zip_open_count: int = 0


## Returns the number of ZIP archive opens recorded since the last reset.
static func get_zip_open_count() -> int:
	return _zip_open_count


## Resets the ZIP archive open counter used by single-pass import tests.
static func reset_zip_open_count() -> void:
	_zip_open_count = 0


## Returns true if `entry_path` has a non-empty allowed raster image or audio/video extension.
static func is_allowed_media_entry(entry_path: String) -> bool:
	var raw: String = entry_path.strip_edges().replace("\\", "/")
	if raw.is_empty():
		return false
	var file_name: String = raw.get_file()
	var ext: String = file_name.get_extension().to_lower()
	if file_name.get_basename().is_empty() or ext.is_empty():
		return false
	return SAFE_IMAGE_EXTS.has(ext) or SafeLauncherCls.MEDIA_EXTS.has(ext)


## Returns true if `entry_path` has a lowercase extension allowed for Ref Board media.
static func is_allowed_media_path(entry_path: String) -> bool:
	return is_allowed_media_entry(entry_path)

## Returns true if an archive entry path is relative and free of path traversal segments.
static func is_safe_archive_path(entry_path: String) -> bool:
	var raw: String = entry_path.strip_edges()
	if raw.is_empty():
		return false
	if raw.begins_with("/") or raw.begins_with("\\") or raw.contains(":"):
		return false
	var normalized: String = raw.replace("\\", "/")
	for seg: String in normalized.split("/"):
		if seg.is_empty() or seg == "." or seg == "..":
			return false
	return true


## Recursively copies `media_root/<src_id>/` into `media_root/<dst_id>/`. Returns copied count.
static func copy_project_media_dir(src_id: String, dst_id: String, media_root: String) -> int:
	if src_id.is_empty() or dst_id.is_empty() or src_id == dst_id:
		return 0
	var abs_src: String = ProjectSettings.globalize_path("%s/%s" % [media_root, src_id])
	if not DirAccess.dir_exists_absolute(abs_src):
		return 0
	var abs_dst: String = ProjectSettings.globalize_path("%s/%s" % [media_root, dst_id])
	DirAccess.make_dir_recursive_absolute(abs_dst)
	return _copy_dir_recursive(abs_src, abs_dst)


## Recursively copies `media_root/<src_id>/` into `media_root/<dst_id>/` with error reporting.
static func copy_project_media_dir_checked(
	src_id: String, dst_id: String, media_root: String
) -> Dictionary:
	if src_id.is_empty() or dst_id.is_empty() or src_id == dst_id:
		return {"ok": false, "copied": 0, "error": "Invalid media directory IDs"}
	var abs_src: String = ProjectSettings.globalize_path("%s/%s" % [media_root, src_id])
	if not DirAccess.dir_exists_absolute(abs_src):
		return {"ok": true, "copied": 0, "error": ""}
	var abs_dst: String = ProjectSettings.globalize_path("%s/%s" % [media_root, dst_id])
	if DirAccess.make_dir_recursive_absolute(abs_dst) != OK:
		return {"ok": false, "copied": 0, "error": "Failed to create staging media directory"}
	var stats: Dictionary = {"ok": true, "copied": 0, "error": ""}
	_copy_dir_recursive_checked(abs_src, abs_dst, stats)
	return stats


## Rewrites Ref Board media paths in `project` from `src_id` media dir to `dst_id` media dir.
static func rewrite_project_media_paths(
	project: Dictionary,
	src_id: String,
	dst_id: String,
	media_root: String
) -> int:
	if src_id.is_empty() or dst_id.is_empty() or src_id == dst_id:
		return 0
	var src_virt: String = "%s/%s/" % [media_root, src_id]
	var dst_virt: String = "%s/%s/" % [media_root, dst_id]
	var src_abs: String = ProjectSettings.globalize_path(src_virt).replace("\\", "/")
	var count: int = 0
	for entry: Dictionary in _iter_ref_board_items(project):
		var item: Dictionary = entry["item"]
		var p: String = str(item.get("path", "")).strip_edges()
		if p.is_empty():
			continue
		var norm_p: String = p.replace("\\", "/")
		if norm_p.begins_with(src_virt):
			item["path"] = dst_virt + norm_p.substr(src_virt.length())
			count += 1
		elif norm_p.begins_with(src_abs):
			item["path"] = dst_virt + norm_p.substr(src_abs.length())
			count += 1
	return count


## Recursively deletes `media_root/<project_id>/` if it exists. Returns true on success or absent.
static func delete_project_media_dir(project_id: String, media_root: String) -> bool:
	if project_id.is_empty():
		return false
	var abs_dir: String = ProjectSettings.globalize_path("%s/%s" % [media_root, project_id])
	if not DirAccess.dir_exists_absolute(abs_dir):
		return true
	return _delete_dir_recursive(abs_dir)


## Packs `project` into `<export_dir>/<safe_title>.kgb.zip` and returns the export result.
static func export_project_to_dir(project: Dictionary, export_dir: String) -> Dictionary:
	var stem: String = str(project.get("title", project.get("id", "project"))).strip_edges()
	for bad: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		stem = stem.replace(bad, "_")
	if stem.is_empty():
		stem = "project_%d" % int(Time.get_unix_time_from_system())
	var abs_dir: String = ProjectSettings.globalize_path(export_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	return export_bundle(project, abs_dir.path_join("%s.kgb.zip" % stem))


## Packs `project` and all referenced local Ref Board media into a `.kgb.zip` bundle file.
static func export_bundle(project: Dictionary, output_zip_path: String) -> Dictionary:
	if project.is_empty() or output_zip_path.strip_edges().is_empty():
		return _export_err("Invalid project or path")
	var norm: Dictionary = ProjectSchemaCls.normalize_project(project)
	var allowed_root: String = _resolve_export_media_root(str(norm.get("id", "")).strip_edges())
	var packed_map: Dictionary = {}
	var used_names: Dictionary = {}
	var media_entries: Array[Dictionary] = []
	var skipped_media_count: int = 0
	for entry: Dictionary in _iter_ref_board_items(norm):
		var section: String = str(entry["section"])
		var item: Dictionary = entry["item"]
		var raw_path: String = str(item.get("path", "")).strip_edges()
		if raw_path.is_empty():
			continue
		var skip_warn: String = ""
		var abs_src: String = ""
		var canon_src: String = ""
		if not bool(item.get("path_valid", false)):
			skip_warn = "ProjectBundle: skipping invalid ref_board.%s path: %s"
		else:
			var exts: Array[String] = (
				SafeLauncherCls.IMAGE_EXTS if section == "images" else SafeLauncherCls.MEDIA_EXTS
			)
			abs_src = SafeLauncherCls.validate_media_path(raw_path, exts, true, false)
			if abs_src.is_empty():
				if not SafeLauncherCls.is_valid_media_path(raw_path, exts, false, false):
					skip_warn = "ProjectBundle: skipping disallowed ref_board.%s path: %s"
			else:
				canon_src = _canonicalize_path(abs_src)
				if allowed_root.is_empty() or not canon_src.begins_with(allowed_root + "/"):
					skip_warn = "ProjectBundle: skipping out-of-project ref_board.%s path: %s"
					abs_src = ""
		if abs_src.is_empty():
			if not skip_warn.is_empty():
				push_warning(skip_warn % [section, raw_path])
			item["path"] = ""
			item["path_valid"] = false
			skipped_media_count += 1
			continue
		if packed_map.has(canon_src):
			var mapped_path: String = str(packed_map[canon_src])
			item["path"] = mapped_path
			if mapped_path.is_empty():
				item["path_valid"] = false
			continue
		var media_entry: Dictionary = _build_export_media_entry(
			section, abs_src, raw_path, used_names
		)
		if media_entry.is_empty():
			packed_map[canon_src] = ""
			item["path"] = ""
			item["path_valid"] = false
			skipped_media_count += 1
			continue
		var archive_rel: String = str(media_entry["archive_path"])
		packed_map[canon_src] = archive_rel
		media_entries.append(media_entry)
		item["path"] = archive_rel
	var abs_out: String = ProjectSettings.globalize_path(output_zip_path)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var packer: ZIPPacker = ZIPPacker.new()
	var open_err: Error = packer.open(abs_out)
	if open_err != OK:
		return _export_err("Failed to open bundle for writing (err %d)" % int(open_err))
	var manifest: Dictionary = {
		"bundle_version": BUNDLE_VERSION, "schema_version": ProjectSchemaCls.SCHEMA_VERSION,
		"app": "KGB Agent", "project_id": str(norm.get("id", "")),
		"exported_at": Time.get_datetime_string_from_system(),
		"project_title": str(norm.get("title", "Untitled Project")),
		"media_count": media_entries.size(), "skipped_media_count": skipped_media_count
	}
	_write_zip_bytes(packer, "manifest.json", JSON.stringify(manifest, "\t").to_utf8_buffer())
	_write_zip_bytes(packer, "project.json", JSON.stringify(norm, "\t").to_utf8_buffer())
	for entry: Dictionary in media_entries:
		var pre_bytes: Variant = entry.get("bytes")
		var bytes: PackedByteArray = (
			pre_bytes if pre_bytes is PackedByteArray
			else FileAccess.get_file_as_bytes(str(entry["src"]))
		)
		_write_zip_bytes(packer, str(entry["archive_path"]), bytes)
	packer.close()
	return {
		"ok": true, "path": abs_out, "media_count": media_entries.size(),
		"skipped_media_count": skipped_media_count, "error": ""
	}


static func _export_err(msg: String) -> Dictionary:
	return {"ok": false, "path": "", "media_count": 0, "skipped_media_count": 0, "error": msg}


## Validates and previews a `.kgb.zip` archive without writing any files to disk.
static func inspect_bundle(zip_path: String, limits: Dictionary = {}) -> Dictionary:
	var budget: Dictionary = _resolve_limits(limits)
	var read_res: Dictionary = _open_and_validate_zip(zip_path, budget)
	if not bool(read_res.get("ok", false)):
		return read_res
	var reader: ZIPReader = read_res["reader"]
	var files: PackedStringArray = read_res["files"]
	var proj_res: Dictionary = _read_bundle_project(reader, int(budget["max_project_json_bytes"]))
	reader.close()
	if not bool(proj_res.get("ok", false)):
		return {"ok": false, "error": str(proj_res.get("error", "Invalid project.json"))}
	var raw_proj: Dictionary = proj_res["project"]
	var referenced_media: Dictionary = _collect_referenced_media_entries(raw_proj)
	var media_check: Dictionary = _validate_bundle_media(files, referenced_media)
	if not bool(media_check.get("ok", false)):
		return {"ok": false, "error": str(media_check.get("error", "Invalid bundle media"))}
	var allowed_entries: Array[String] = media_check["entries"]
	var norm: Dictionary = ProjectSchemaCls.normalize_project(raw_proj)
	var summaries: Array[String] = _build_chapter_summaries(norm)
	return {
		"ok": true,
		"error": "",
		"format": "kgb.zip",
		"title": str(norm.get("title", "Untitled Project")),
		"chapters_count": summaries.size(),
		"beats_count": ProjectSchemaCls.count_total_beats(norm),
		"media_count": allowed_entries.size(),
		"chapter_summaries": summaries
	}


## Imports a `.kgb.zip` bundle into `media_root/<new_project_id>/` and returns normalized project.
static func import_bundle(
	zip_path: String, new_project_id: String, media_root: String, limits: Dictionary = {}
) -> Dictionary:
	if new_project_id.strip_edges().is_empty():
		return {"ok": false, "error": "Missing target project ID", "project": {}, "media_count": 0}
	var budget: Dictionary = _resolve_limits(limits)
	var read_res: Dictionary = _open_and_validate_zip(zip_path, budget)
	if not bool(read_res.get("ok", false)):
		return {
			"ok": false, "error": str(read_res.get("error", "Invalid bundle")),
			"project": {}, "media_count": 0
		}
	var reader: ZIPReader = read_res["reader"]
	var files: PackedStringArray = read_res["files"]
	var proj_res: Dictionary = _read_bundle_project(reader, int(budget["max_project_json_bytes"]))
	if not bool(proj_res.get("ok", false)):
		reader.close()
		return {
			"ok": false, "error": str(proj_res.get("error", "Invalid project.json")),
			"project": {}, "media_count": 0
		}
	return _import_open_bundle(
		reader, files, proj_res["project"], int(proj_res.get("bytes", 0)),
		new_project_id, media_root, budget
	)


## Unpacks media and finalizes project normalization from an already-validated open `ZIPReader`.
static func _import_open_bundle(
	reader: ZIPReader, files: PackedStringArray, raw_proj: Dictionary, project_json_bytes: int,
	new_project_id: String, media_root: String, budget: Dictionary
) -> Dictionary:
	if new_project_id.strip_edges().is_empty():
		reader.close()
		return {"ok": false, "error": "Missing target project ID", "project": {}, "media_count": 0}
	var old_id: String = str(raw_proj.get("id", "")).strip_edges()
	var referenced_media: Dictionary = _collect_referenced_media_entries(raw_proj, media_root)
	var unpack_res: Dictionary = _unpack_bundle_media(
		reader, files, new_project_id, media_root, budget, project_json_bytes, referenced_media
	)
	reader.close()
	if not bool(unpack_res.get("ok", false)):
		delete_project_media_dir(new_project_id, media_root)
		return {
			"ok": false, "error": str(unpack_res.get("error", "Media unpack failed")),
			"project": {}, "media_count": 0
		}
	var unpacked_map: Dictionary = unpack_res["unpacked_map"]
	_rewrite_imported_media_paths(raw_proj, unpacked_map, old_id, new_project_id, media_root)
	var norm: Dictionary = ProjectSchemaCls.normalize_project(raw_proj)
	var now_str: String = Time.get_datetime_string_from_system()
	norm["id"] = new_project_id
	if str(norm.get("created_at", "")).is_empty():
		norm["created_at"] = now_str
	norm["updated_at"] = now_str
	norm["updated_ts"] = Time.get_unix_time_from_system()
	return {
		"ok": true,
		"error": "",
		"project": norm,
		"media_count": unpacked_map.size()
	}


## Merges optional budget overrides with default `ProjectBundle` decompression limits.
static func _resolve_limits(overrides: Dictionary) -> Dictionary:
	return {
		"max_archive_bytes": int(overrides.get("max_archive_bytes", MAX_ARCHIVE_BYTES)),
		"max_archive_entries": int(overrides.get("max_archive_entries", MAX_ARCHIVE_ENTRIES)),
		"max_project_json_bytes": int(
			overrides.get("max_project_json_bytes", MAX_PROJECT_JSON_BYTES)
		),
		"max_media_entry_bytes": int(
			overrides.get("max_media_entry_bytes", MAX_MEDIA_ENTRY_BYTES)
		),
		"max_total_uncompressed_bytes": int(
			overrides.get("max_total_uncompressed_bytes", MAX_TOTAL_UNCOMPRESSED_BYTES)
		)
	}


## Validates ZIP headers before opening `zip_path` with `ZIPReader` and checks entry paths.
static func _open_and_validate_zip(zip_path: String, budget: Dictionary) -> Dictionary:
	var abs_zip: String = ProjectSettings.globalize_path(zip_path.strip_edges())
	if abs_zip.is_empty() or not FileAccess.file_exists(abs_zip):
		return {"ok": false, "error": "Bundle file not found"}
	var header_res: Dictionary = _validate_zip_headers(abs_zip, budget)
	if not bool(header_res.get("ok", false)):
		return header_res
	var reader: ZIPReader = ZIPReader.new()
	_zip_open_count += 1
	var open_err: Error = reader.open(abs_zip)
	if open_err != OK:
		return {"ok": false, "error": "Could not open ZIP archive (err %d)" % int(open_err)}
	var files: PackedStringArray = reader.get_files()
	var max_entries: int = int(budget["max_archive_entries"])
	if files.size() > max_entries:
		reader.close()
		return {
			"ok": false,
			"error": "Bundle exceeds maximum entry count (%d > %d)" % [files.size(), max_entries]
		}
	var path_err: String = _validate_archive_file_list(files)
	if not path_err.is_empty():
		reader.close()
		return {"ok": false, "error": path_err}
	return {"ok": true, "error": "", "reader": reader, "files": files}


## Validates every path in `files` against traversal and disallowed `media/*` extensions.
static func _validate_archive_file_list(files: PackedStringArray) -> String:
	for entry: String in files:
		if entry.ends_with("/"):
			if not is_safe_archive_path(entry.trim_suffix("/")):
				return "Unsafe archive path blocked: %s" % entry
			continue
		if not is_safe_archive_path(entry):
			return "Unsafe archive path blocked: %s" % entry
		if entry.begins_with("media/"):
			var rel_sub: String = entry.substr("media/".length())
			if not is_allowed_media_path(rel_sub):
				return "Disallowed media file extension: %s" % rel_sub
	return ""


## Pre-validates archive size, EOCD, and Central Directory headers before inflation.
static func _validate_zip_headers(abs_zip: String, budget: Dictionary) -> Dictionary:
	var f: FileAccess = FileAccess.open(abs_zip, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "Could not read bundle file"}
	var file_len: int = f.get_length()
	var max_archive: int = int(budget["max_archive_bytes"])
	if file_len < _ZIP_EOCD_MIN_BYTES:
		f.close()
		return {"ok": false, "error": "Malformed ZIP archive: file too small"}
	if file_len > max_archive:
		f.close()
		return {
			"ok": false,
			"error": "Bundle archive exceeds maximum allowed size (%d > %d)" % [
				file_len, max_archive
			]
		}
	var eocd: Dictionary = _parse_zip_eocd(f, file_len, int(budget["max_archive_entries"]))
	if not bool(eocd.get("ok", false)):
		f.close()
		return eocd
	var cd_res: Dictionary = _validate_zip_central_directory(f, eocd, budget)
	f.close()
	return cd_res


## Locates and validates the ZIP End of Central Directory record (handling trailing comments).
static func _parse_zip_eocd(f: FileAccess, file_len: int, max_entries: int) -> Dictionary:
	var tail_size: int = mini(file_len, _ZIP_EOCD_MIN_BYTES + _ZIP_MAX_COMMENT_BYTES)
	var tail_start: int = file_len - tail_size
	f.seek(tail_start)
	var tail: PackedByteArray = f.get_buffer(tail_size)
	var eocd_rel: int = _find_eocd_offset(tail)
	if eocd_rel < 0:
		return {"ok": false, "error": "Malformed ZIP archive: missing End of Central Directory"}
	var eocd_abs: int = tail_start + eocd_rel
	if _has_zip64_locator(f, eocd_abs):
		return {"ok": false, "error": "Unsupported ZIP64 archive"}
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
		return {"ok": false, "error": "Unsupported ZIP64 archive"}
	if disk_num != 0 or cd_disk != 0 or disk_entries != total_entries:
		return {"ok": false, "error": "Unsupported multi-disk ZIP archive"}
	if total_entries > max_entries:
		return {
			"ok": false,
			"error": "Bundle exceeds maximum entry count (%d > %d)" % [total_entries, max_entries]
		}
	if cd_offset + cd_size > eocd_abs or cd_size < total_entries * _ZIP_CD_HEADER_BYTES:
		return {"ok": false, "error": "Malformed ZIP archive: invalid Central Directory bounds"}
	return {
		"ok": true, "total_entries": total_entries, "cd_size": cd_size, "cd_offset": cd_offset
	}


## Walks all Central Directory entries to verify budgets, paths, extensions, and header integrity.
static func _validate_zip_central_directory(
	f: FileAccess,
	eocd: Dictionary,
	budget: Dictionary
) -> Dictionary:
	var total_entries: int = int(eocd["total_entries"])
	var cd_offset: int = int(eocd["cd_offset"])
	var cd_end: int = cd_offset + int(eocd["cd_size"])
	var max_total: int = int(budget["max_total_uncompressed_bytes"])
	var pos: int = cd_offset
	var total_uncompressed: int = 0
	for _idx: int in range(total_entries):
		var entry_res: Dictionary = _read_cd_entry(f, pos, cd_end)
		if not bool(entry_res.get("ok", false)):
			return entry_res
		pos = int(entry_res["next_pos"])
		var err: String = _validate_cd_entry_budget(f, entry_res, cd_offset, budget)
		if not err.is_empty():
			return {"ok": false, "error": err}
		total_uncompressed += int(entry_res["uncompressed_size"])
		if total_uncompressed > max_total:
			return {
				"ok": false,
				"error": "Bundle uncompressed size exceeds maximum allowed budget (%d > %d)" % [
					total_uncompressed, max_total
				]
			}
	return {"ok": true, "error": ""}


## Reads one Central Directory record at `pos` and rejects malformed or ZIP64 entries.
static func _read_cd_entry(f: FileAccess, pos: int, cd_end: int) -> Dictionary:
	if pos + _ZIP_CD_HEADER_BYTES > cd_end:
		return {"ok": false, "error": "Malformed ZIP archive: truncated Central Directory"}
	f.seek(pos)
	var hdr: PackedByteArray = f.get_buffer(_ZIP_CD_HEADER_BYTES)
	if hdr.size() != _ZIP_CD_HEADER_BYTES or hdr.decode_u32(0) != _ZIP_SIG_CD_HEADER:
		return {"ok": false, "error": "Malformed ZIP archive: invalid Central Directory signature"}
	var flags: int = hdr.decode_u16(8)
	var comp_size: int = hdr.decode_u32(20)
	var uncomp_size: int = hdr.decode_u32(24)
	var name_len: int = hdr.decode_u16(28)
	var extra_len: int = hdr.decode_u16(30)
	var comment_len: int = hdr.decode_u16(32)
	var local_offset: int = hdr.decode_u32(42)
	if comp_size == _ZIP_U32_MAX or uncomp_size == _ZIP_U32_MAX or local_offset == _ZIP_U32_MAX:
		return {"ok": false, "error": "Unsupported ZIP64 archive entry"}
	var next_pos: int = pos + _ZIP_CD_HEADER_BYTES + name_len + extra_len + comment_len
	if next_pos > cd_end:
		return {"ok": false, "error": "Malformed ZIP archive: Central Directory entry overflow"}
	var name_str: String = f.get_buffer(name_len).get_string_from_utf8()
	var extra_bytes: PackedByteArray = f.get_buffer(extra_len) if extra_len > 0 else PackedByteArray()
	if _has_zip64_extra_field(extra_bytes):
		return {"ok": false, "error": "Unsupported ZIP64 archive entry"}
	return {
		"ok": true,
		"name": name_str,
		"flags": flags,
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


## Validates a Central Directory entry's path, media extension, per-entry size, and local header.
static func _validate_cd_entry_budget(
	f: FileAccess,
	entry: Dictionary,
	cd_offset: int,
	budget: Dictionary
) -> String:
	var entry_name: String = str(entry["name"])
	var uncomp_size: int = int(entry["uncompressed_size"])
	if entry_name.ends_with("/"):
		return _validate_cd_dir_entry(f, entry, entry_name, uncomp_size, cd_offset)
	if not is_safe_archive_path(entry_name):
		return "Unsafe archive path blocked: %s" % entry_name
	if entry_name.begins_with("media/"):
		var rel_sub: String = entry_name.substr("media/".length())
		if not is_allowed_media_path(rel_sub):
			return "Disallowed media file extension: %s" % rel_sub
	var max_entry: int = (
		int(budget["max_project_json_bytes"]) if entry_name == "project.json"
		else int(budget["max_media_entry_bytes"])
	)
	if uncomp_size > max_entry:
		return "Archive entry exceeds maximum allowed size: %s (%d > %d)" % [
			entry_name, uncomp_size, max_entry
		]
	return _validate_local_header_consistency(f, entry, cd_offset)


## Validates a 0-byte directory entry ending with `/` inside the ZIP Central Directory.
static func _validate_cd_dir_entry(
	f: FileAccess,
	entry: Dictionary,
	entry_name: String,
	uncomp_size: int,
	cd_offset: int
) -> String:
	if not is_safe_archive_path(entry_name.trim_suffix("/")):
		return "Unsafe archive path blocked: %s" % entry_name
	if uncomp_size != 0:
		return "Malformed ZIP archive: non-empty directory entry %s" % entry_name
	return _validate_local_header_consistency(f, entry, cd_offset)


## Cross-checks the Local File Header uncompressed size against the Central Directory when present.
static func _validate_local_header_consistency(
	f: FileAccess,
	entry: Dictionary,
	cd_offset: int
) -> String:
	var local_offset: int = int(entry["local_offset"])
	if local_offset + _ZIP_LOCAL_HEADER_BYTES > cd_offset:
		return "Malformed ZIP archive: invalid Local File Header offset"
	f.seek(local_offset)
	var lfh: PackedByteArray = f.get_buffer(_ZIP_LOCAL_HEADER_BYTES)
	if lfh.size() != _ZIP_LOCAL_HEADER_BYTES or lfh.decode_u32(0) != _ZIP_SIG_LOCAL_HEADER:
		return "Malformed ZIP archive: invalid Local File Header signature"
	var lfh_flags: int = lfh.decode_u16(6)
	var cd_flags: int = int(entry["flags"])
	if (lfh_flags & _ZIP_FLAG_DATA_DESCRIPTOR) != 0 or (cd_flags & _ZIP_FLAG_DATA_DESCRIPTOR) != 0:
		return ""
	var lfh_uncomp: int = lfh.decode_u32(22)
	if lfh_uncomp == _ZIP_U32_MAX:
		return "Unsupported ZIP64 archive entry"
	if lfh_uncomp != int(entry["uncompressed_size"]):
		return "Malformed ZIP archive: header uncompressed size mismatch for %s" % str(entry["name"])
	return ""


## Reads and parses `project.json` from an open `ZIPReader` with post-inflation size enforcement.
static func _read_bundle_project(
	reader: ZIPReader,
	max_project_json_bytes: int = MAX_PROJECT_JSON_BYTES
) -> Dictionary:
	if not reader.file_exists("project.json"):
		return {"ok": false, "error": "Bundle is missing a valid project.json", "project": {}}
	var raw_bytes: PackedByteArray = reader.read_file("project.json")
	if raw_bytes.is_empty():
		return {"ok": false, "error": "Bundle is missing a valid project.json", "project": {}}
	if raw_bytes.size() > max_project_json_bytes:
		return {
			"ok": false,
			"error": "project.json exceeds maximum allowed size (%d > %d)" % [
				raw_bytes.size(), max_project_json_bytes
			],
			"project": {}
		}
	var parsed: Variant = JSON.parse_string(raw_bytes.get_string_from_utf8())
	if not (parsed is Dictionary):
		return {"ok": false, "error": "Bundle is missing a valid project.json", "project": {}}
	return {"ok": true, "error": "", "project": parsed as Dictionary, "bytes": raw_bytes.size()}


## Collects `media/*` archive keys referenced by Ref Board items in `project`.
static func _collect_referenced_media_entries(
	project: Dictionary, media_root: String = SafeLauncherCls.PROJECT_MEDIA_DIR
) -> Dictionary:
	var referenced: Dictionary = {}
	var old_id: String = str(project.get("id", "")).strip_edges()
	var old_virt: String = (
		"%s/%s/" % [media_root, old_id] if not old_id.is_empty() and not media_root.is_empty() else ""
	)
	for entry: Dictionary in _iter_ref_board_items(project):
		var item: Dictionary = entry["item"]
		var raw_p: String = str(item.get("path", "")).strip_edges().replace("\\", "/")
		if raw_p.begins_with("media/"):
			referenced[raw_p] = true
		elif not old_virt.is_empty() and raw_p.begins_with(old_virt):
			var sub: String = raw_p.substr(old_virt.length())
			if not sub.is_empty():
				referenced["media/%s" % sub] = true
	return referenced


## Validates `media/*` entries against the allowlist and filters to referenced ones.
static func _validate_bundle_media(files: PackedStringArray, referenced: Dictionary) -> Dictionary:
	var allowed: Array[String] = []
	var empty_list: Array[String] = []
	for entry: String in files:
		var norm: String = entry.replace("\\", "/")
		if not norm.begins_with("media/") or norm.ends_with("/"):
			continue
		if not is_safe_archive_path(norm.substr("media/".length())):
			return {"ok": false, "error": "Unsafe media path: %s" % entry, "entries": empty_list}
		if not is_allowed_media_entry(norm):
			return {
				"ok": false, "error": "Disallowed media file type in bundle: %s" % entry,
				"entries": empty_list
			}
		if referenced.has(norm):
			allowed.append(entry)
	return {"ok": true, "error": "", "entries": allowed}


## Extracts validated, referenced `media/*` entries within per-file and cumulative byte budgets.
static func _unpack_bundle_media(
	reader: ZIPReader, files: PackedStringArray, new_project_id: String, media_root: String,
	budget: Dictionary, initial_bytes: int = 0, referenced_media: Dictionary = {}
) -> Dictionary:
	var media_check: Dictionary = _validate_bundle_media(files, referenced_media)
	if not bool(media_check.get("ok", false)):
		var err: String = str(media_check.get("error", "Invalid bundle media"))
		return {"ok": false, "error": err, "unpacked_map": {}}
	var allowed_entries: Array[String] = media_check["entries"]
	var unpacked_map: Dictionary = {}
	var dest_virt_root: String = "%s/%s" % [media_root, new_project_id]
	var dest_abs_root: String = ProjectSettings.globalize_path(dest_virt_root).replace("\\", "/")
	var max_entry: int = int(budget["max_media_entry_bytes"])
	var max_total: int = int(budget["max_total_uncompressed_bytes"])
	var total_bytes: int = initial_bytes
	for entry: String in allowed_entries:
		var entry_res: Dictionary = _unpack_single_media_entry(
			reader, entry, dest_virt_root, dest_abs_root, max_entry, max_total, total_bytes
		)
		if not bool(entry_res.get("ok", false)):
			return {"ok": false, "error": str(entry_res.get("error", "")), "unpacked_map": {}}
		total_bytes = int(entry_res["total_bytes"])
		unpacked_map[entry.replace("\\", "/")] = str(entry_res["virt_path"])
	return {"ok": true, "error": "", "unpacked_map": unpacked_map}


## Validates and extracts one `media/*` entry while enforcing extension and post-inflation budgets.
static func _unpack_single_media_entry(
	reader: ZIPReader, entry: String, dest_virt_root: String, dest_abs_root: String,
	max_entry: int, max_total: int, total_bytes: int
) -> Dictionary:
	var rel_sub: String = entry.substr("media/".length())
	if not is_safe_archive_path(rel_sub):
		return {"ok": false, "error": "Unsafe media path: %s" % entry}
	if not is_allowed_media_path(rel_sub):
		return {"ok": false, "error": "Disallowed media file extension: %s" % rel_sub}
	var abs_target: String = dest_abs_root.path_join(rel_sub).replace("\\", "/")
	if not abs_target.begins_with(dest_abs_root + "/"):
		return {"ok": false, "error": "Media path escaped target directory"}
	var data: PackedByteArray = reader.read_file(entry)
	var size_err: String = _check_media_bytes_budget(
		rel_sub, data.size(), total_bytes, max_entry, max_total
	)
	if not size_err.is_empty():
		return {"ok": false, "error": size_err}
	DirAccess.make_dir_recursive_absolute(abs_target.get_base_dir())
	var out_f: FileAccess = FileAccess.open(abs_target, FileAccess.WRITE)
	if out_f == null:
		return {"ok": false, "error": "Failed to write unpacked media: %s" % rel_sub}
	out_f.store_buffer(data)
	out_f.close()
	return {
		"ok": true, "total_bytes": total_bytes + data.size(),
		"virt_path": "%s/%s" % [dest_virt_root, rel_sub]
	}


## Returns an error message if `entry_bytes` or cumulative uncompressed bytes exceed the budget.
static func _check_media_bytes_budget(
	rel_sub: String, entry_bytes: int, total_bytes: int, max_entry: int, max_total: int
) -> String:
	if entry_bytes > max_entry:
		return "Media entry exceeds maximum allowed size: %s (%d > %d)" % [
			rel_sub, entry_bytes, max_entry
		]
	if total_bytes + entry_bytes > max_total:
		return "Bundle uncompressed size exceeds maximum allowed budget (%d > %d)" % [
			total_bytes + entry_bytes, max_total
		]
	return ""


## Rewrites Ref Board image and media_ref paths using unpacked `media/` mappings.
static func _rewrite_imported_media_paths(
	project: Dictionary,
	unpacked_map: Dictionary,
	old_id: String,
	new_id: String,
	media_root: String
) -> void:
	var safe_old_id: bool = (
		not old_id.is_empty() and is_safe_archive_path(old_id) and not old_id.contains("/")
	)
	var old_virt: String = "%s/%s/" % [media_root, old_id] if safe_old_id else ""
	var new_virt: String = "%s/%s/" % [media_root, new_id]
	for entry: Dictionary in _iter_ref_board_items(project):
		var section: String = str(entry["section"])
		var item: Dictionary = entry["item"]
		var raw_p: String = str(item.get("path", "")).strip_edges().replace("\\", "/")
		if raw_p.is_empty():
			item["path"] = ""
			item["path_valid"] = false
			continue
		if unpacked_map.has(raw_p):
			item["path"] = str(unpacked_map[raw_p])
			continue
		if not old_virt.is_empty() and raw_p.begins_with(old_virt):
			var sub: String = raw_p.substr(old_virt.length())
			if is_safe_archive_path(sub):
				var archive_key: String = "media/%s" % sub
				item["path"] = (
					str(unpacked_map[archive_key]) if unpacked_map.has(archive_key)
					else new_virt + sub
				)
				continue
		if raw_p.begins_with(new_virt):
			var sub_new: String = raw_p.substr(new_virt.length())
			if is_safe_archive_path(sub_new):
				item["path"] = new_virt + sub_new
				continue
		push_warning(
			"ProjectBundle: cleared non-bundle ref_board.%s path on import: %s" % [section, raw_p]
		)
		item["path"] = ""
		item["path_valid"] = false


## Returns Ref Board items paired with their section (`"images"` or `"media_refs"`).
static func _iter_ref_board_items(project: Dictionary) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return items
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var rb_var: Variant = ch.get("ref_board")
		if not (rb_var is Dictionary):
			continue
		var rb: Dictionary = rb_var
		for list_key: String in ["images", "media_refs"]:
			var arr_var: Variant = rb.get(list_key)
			if arr_var is Array:
				var arr: Array = arr_var
				for elem: Variant in arr:
					if elem is Dictionary:
						items.append({"section": list_key, "item": elem})
	return items


## Normalizes separators and simplifies relative segments for prefix comparison.
static func _canonicalize_path(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/")


## Returns the canonical allowed export media root for `project_id`, or `""` if unsafe.
static func _resolve_export_media_root(project_id: String) -> String:
	var base_root: String = _canonicalize_path(
		ProjectSettings.globalize_path(SafeLauncherCls.PROJECT_MEDIA_DIR)
	)
	if base_root.is_empty():
		return ""
	if project_id.is_empty():
		return base_root
	if not is_safe_archive_path(project_id) or project_id.contains("/"):
		return ""
	return _canonicalize_path(
		ProjectSettings.globalize_path("%s/%s" % [SafeLauncherCls.PROJECT_MEDIA_DIR, project_id])
	)


## Builds concise human-readable chapter summary lines for import preview dialogs.
static func _build_chapter_summaries(project: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return out
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_title: String = str(ch.get("title", "Chapter"))
		var mat_var: Variant = ch.get("matrix")
		var mat: Dictionary = mat_var if mat_var is Dictionary else {}
		var cells_var: Variant = mat.get("cells")
		var cells: Dictionary = cells_var if cells_var is Dictionary else {}
		out.append("%s (%d)" % [ch_title, cells.size()])
	return out


## Dispatches `.kgb.zip`, `.fountain`, or `.md` import using `make_id_fn` for collision-safe IDs.
static func import_project_source(
	file_path: String,
	media_root: String,
	make_id_fn: Callable,
	script_importer_cls: GDScript
) -> Dictionary:
	var lower: String = file_path.strip_edges().to_lower()
	if lower.ends_with(".kgb.zip") or lower.ends_with(".zip"):
		return _import_bundle_source(file_path, media_root, make_id_fn, _resolve_limits({}))
	var parsed: Dictionary = script_importer_cls.call(&"parse_file", file_path)
	if not bool(parsed.get("ok", false)):
		return parsed
	var proj: Dictionary = parsed["project"]
	var new_id2: String = str(make_id_fn.call(str(proj.get("title", "Imported Project"))))
	proj["id"] = new_id2
	var proposals_var: Variant = parsed.get("extraction_proposals")
	var proposals: Dictionary = proposals_var if proposals_var is Dictionary else {}
	return {
		"ok": true,
		"error": "",
		"project_id": new_id2,
		"project": proj,
		"media_count": 0,
		"extraction_proposals": proposals
	}


## Validates and imports a `.kgb.zip` source in a single pass without duplicating JSON inflation.
static func _import_bundle_source(
	file_path: String,
	media_root: String,
	make_id_fn: Callable,
	budget: Dictionary
) -> Dictionary:
	var read_res: Dictionary = _open_and_validate_zip(file_path, budget)
	if not bool(read_res.get("ok", false)):
		return read_res
	var reader: ZIPReader = read_res["reader"]
	var files: PackedStringArray = read_res["files"]
	var proj_res: Dictionary = _read_bundle_project(reader, int(budget["max_project_json_bytes"]))
	if not bool(proj_res.get("ok", false)):
		reader.close()
		return {"ok": false, "error": str(proj_res.get("error", "Invalid project.json"))}
	var raw_proj: Dictionary = proj_res["project"]
	var title: String = str(raw_proj.get("title", "")).strip_edges()
	if title.is_empty():
		title = "Untitled Project"
	var new_id: String = str(make_id_fn.call(title))
	var imp: Dictionary = _import_open_bundle(
		reader, files, raw_proj, int(proj_res.get("bytes", 0)), new_id, media_root, budget
	)
	if bool(imp.get("ok", false)):
		imp["project_id"] = new_id
	return imp


## Builds a `media_entries` record for `abs_src`, rasterizing Ref Board SVGs to PNG bytes.
static func _build_export_media_entry(
	section: String,
	abs_src: String,
	raw_path: String,
	used_names: Dictionary
) -> Dictionary:
	if section == "images" and abs_src.get_extension().to_lower() == "svg":
		var png_bytes: PackedByteArray = _rasterize_svg_to_png_bytes(abs_src)
		if png_bytes.is_empty():
			push_warning(
				"ProjectBundle: failed to rasterize ref_board.images SVG: %s" % raw_path
			)
			return {}
		var png_name: String = _make_unique_archive_name(
			"%s.png" % abs_src.get_file().get_basename(), used_names
		)
		return {"src": abs_src, "archive_path": "media/%s" % png_name, "bytes": png_bytes}
	var rel_name: String = _make_unique_archive_name(abs_src.get_file(), used_names)
	return {"src": abs_src, "archive_path": "media/%s" % rel_name}


## Rasterizes an SVG file on the CPU and returns PNG-encoded bytes, or empty on failure.
static func _rasterize_svg_to_png_bytes(abs_src: String) -> PackedByteArray:
	var img: Image = Image.load_from_file(abs_src)
	if img == null or img.is_empty():
		return PackedByteArray()
	return img.save_png_to_buffer()


## Writes raw bytes as a single file entry inside an open `ZIPPacker`.
static func _write_zip_bytes(
	packer: ZIPPacker,
	archive_path: String,
	bytes: PackedByteArray
) -> void:
	packer.start_file(archive_path)
	packer.write_file(bytes)
	packer.close_file()


## Returns a sanitized, collision-free filename for packing inside `media/`.
static func _make_unique_archive_name(base_name: String, used_names: Dictionary) -> String:
	var clean: String = base_name.strip_edges()
	for bad: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		clean = clean.replace(bad, "_")
	var ext: String = clean.get_extension().to_lower()
	var stem: String = clean.get_basename().strip_edges()
	if stem.is_empty():
		stem = "media"
	var candidate: String = stem if ext.is_empty() else "%s.%s" % [stem, ext]
	var suffix: int = 2
	while used_names.has(candidate):
		candidate = "%s_%d" % [stem, suffix] if ext.is_empty() else "%s_%d.%s" % [stem, suffix, ext]
		suffix += 1
	used_names[candidate] = true
	return candidate


## Recursively copies files and subdirectories from `abs_src` into `abs_dst`.
static func _copy_dir_recursive(abs_src: String, abs_dst: String) -> int:
	var dir: DirAccess = DirAccess.open(abs_src)
	if dir == null:
		return 0
	var copied: int = 0
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var src_child: String = abs_src.path_join(name)
			var dst_child: String = abs_dst.path_join(name)
			if dir.current_is_dir():
				DirAccess.make_dir_recursive_absolute(dst_child)
				copied += _copy_dir_recursive(src_child, dst_child)
			elif DirAccess.copy_absolute(src_child, dst_child) == OK:
				copied += 1
		name = dir.get_next()
	dir.list_dir_end()
	return copied


## Recursively copies files and subdirectories from `abs_src` into `abs_dst`, failing on I/O error.
static func _copy_dir_recursive_checked(
	abs_src: String, abs_dst: String, stats: Dictionary
) -> void:
	var dir: DirAccess = DirAccess.open(abs_src)
	if dir == null:
		stats["ok"] = false
		stats["error"] = "Failed to open source media directory"
		return
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var src_child: String = abs_src.path_join(name)
			var dst_child: String = abs_dst.path_join(name)
			if dir.current_is_dir():
				if DirAccess.make_dir_recursive_absolute(dst_child) != OK:
					stats["ok"] = false
					stats["error"] = "Failed to create media subdirectory"
					dir.list_dir_end()
					return
				_copy_dir_recursive_checked(src_child, dst_child, stats)
				if not bool(stats.get("ok", false)):
					dir.list_dir_end()
					return
			elif DirAccess.copy_absolute(src_child, dst_child) == OK:
				stats["copied"] = int(stats.get("copied", 0)) + 1
			else:
				stats["ok"] = false
				stats["error"] = "Failed to copy media file: %s" % name
				dir.list_dir_end()
				return
		name = dir.get_next()
	dir.list_dir_end()


## Recursively removes all files and subdirectories under `abs_dir`, then removes `abs_dir`.
static func _delete_dir_recursive(abs_dir: String) -> bool:
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return false
	var ok: bool = true
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if name != "." and name != "..":
			var child_path: String = abs_dir.path_join(name)
			if dir.current_is_dir():
				ok = _delete_dir_recursive(child_path) and ok
			elif DirAccess.remove_absolute(child_path) != OK:
				ok = false
		name = dir.get_next()
	dir.list_dir_end()
	return DirAccess.remove_absolute(abs_dir) == OK and ok
