## Portable `.kgb.zip` project bundle exporter/importer and project media directory helpers.
class_name ProjectBundle
extends RefCounted

## Format version written into `manifest.json` inside `.kgb.zip` bundles.
const BUNDLE_VERSION: int = 1

## Project schema helper preload for normalization and beat counting.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Safe launcher preload for shared audio/video media extension allowlists.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Safe raster image extensions allowed inside `.kgb.zip` media entries (excludes SVG).
const SAFE_IMAGE_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp"]


## Returns true if `entry_path` has a non-empty allowed raster image or audio/video extension.
static func is_allowed_media_entry(entry_path: String) -> bool:
	var raw: String = entry_path.strip_edges().replace("\\", "/")
	if raw.is_empty():
		return false
	var file_name: String = raw.get_file()
	if file_name.get_basename().is_empty():
		return false
	var ext: String = file_name.get_extension().to_lower()
	if ext.is_empty():
		return false
	return SAFE_IMAGE_EXTS.has(ext) or SafeLauncherCls.MEDIA_EXTS.has(ext)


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
	for item: Dictionary in _iter_ref_board_items(project):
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
		return {"ok": false, "path": "", "media_count": 0, "error": "Invalid project or path"}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(project)
	var packed_map: Dictionary = {}
	var used_names: Dictionary = {}
	var media_entries: Array[Dictionary] = []
	for item: Dictionary in _iter_ref_board_items(norm):
		var raw_path: String = str(item.get("path", "")).strip_edges()
		if raw_path.is_empty():
			continue
		var abs_src: String = ProjectSettings.globalize_path(raw_path)
		if not FileAccess.file_exists(abs_src):
			continue
		if packed_map.has(abs_src):
			item["path"] = str(packed_map[abs_src])
			continue
		var rel_name: String = _make_unique_archive_name(abs_src.get_file(), used_names)
		var archive_rel: String = "media/%s" % rel_name
		packed_map[abs_src] = archive_rel
		media_entries.append({"src": abs_src, "archive_path": archive_rel})
		item["path"] = archive_rel
	var abs_out: String = ProjectSettings.globalize_path(output_zip_path)
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var packer: ZIPPacker = ZIPPacker.new()
	var open_err: Error = packer.open(abs_out)
	if open_err != OK:
		return {
			"ok": false, "path": "", "media_count": 0,
			"error": "Failed to open bundle for writing (err %d)" % int(open_err)
		}
	var manifest: Dictionary = {
		"bundle_version": BUNDLE_VERSION,
		"schema_version": ProjectSchemaCls.SCHEMA_VERSION,
		"app": "KGB Agent",
		"exported_at": Time.get_datetime_string_from_system(),
		"project_id": str(norm.get("id", "")),
		"project_title": str(norm.get("title", "Untitled Project")),
		"media_count": media_entries.size()
	}
	_write_zip_bytes(packer, "manifest.json", JSON.stringify(manifest, "\t").to_utf8_buffer())
	_write_zip_bytes(packer, "project.json", JSON.stringify(norm, "\t").to_utf8_buffer())
	for entry: Dictionary in media_entries:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(str(entry["src"]))
		_write_zip_bytes(packer, str(entry["archive_path"]), bytes)
	packer.close()
	return {
		"ok": true, "path": abs_out, "media_count": media_entries.size(), "error": ""
	}


## Validates and previews a `.kgb.zip` archive without writing any files to disk.
static func inspect_bundle(zip_path: String) -> Dictionary:
	var read_res: Dictionary = _open_and_validate_zip(zip_path)
	if not bool(read_res.get("ok", false)):
		return read_res
	var reader: ZIPReader = read_res["reader"]
	var files: PackedStringArray = read_res["files"]
	var proj: Dictionary = _read_bundle_project(reader)
	reader.close()
	if proj.is_empty():
		return {"ok": false, "error": "Bundle is missing a valid project.json"}
	var referenced_media: Dictionary = _collect_referenced_media_entries(proj)
	var media_check: Dictionary = _validate_bundle_media(files, referenced_media)
	if not bool(media_check.get("ok", false)):
		return {"ok": false, "error": str(media_check.get("error", "Invalid bundle media"))}
	var allowed_entries: Array[String] = media_check["entries"]
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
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
	zip_path: String,
	new_project_id: String,
	media_root: String
) -> Dictionary:
	if new_project_id.strip_edges().is_empty():
		return {"ok": false, "error": "Missing target project ID", "project": {}, "media_count": 0}
	var read_res: Dictionary = _open_and_validate_zip(zip_path)
	if not bool(read_res.get("ok", false)):
		return {
			"ok": false, "error": str(read_res.get("error", "Invalid bundle")),
			"project": {}, "media_count": 0
		}
	var reader: ZIPReader = read_res["reader"]
	var files: PackedStringArray = read_res["files"]
	var raw_proj: Dictionary = _read_bundle_project(reader)
	if raw_proj.is_empty():
		reader.close()
		return {
			"ok": false, "error": "Bundle is missing a valid project.json",
			"project": {}, "media_count": 0
		}
	var old_id: String = str(raw_proj.get("id", "")).strip_edges()
	var referenced_media: Dictionary = _collect_referenced_media_entries(raw_proj, media_root)
	var unpack_res: Dictionary = _unpack_bundle_media(
		reader, files, new_project_id, media_root, referenced_media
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


## Opens `zip_path` with `ZIPReader` and validates every archive entry path against traversal.
static func _open_and_validate_zip(zip_path: String) -> Dictionary:
	var abs_zip: String = ProjectSettings.globalize_path(zip_path.strip_edges())
	if abs_zip.is_empty() or not FileAccess.file_exists(abs_zip):
		return {"ok": false, "error": "Bundle file not found"}
	var reader: ZIPReader = ZIPReader.new()
	var open_err: Error = reader.open(abs_zip)
	if open_err != OK:
		return {"ok": false, "error": "Could not open ZIP archive (err %d)" % int(open_err)}
	var files: PackedStringArray = reader.get_files()
	for entry: String in files:
		var norm_entry: String = entry.replace("\\", "/")
		var check_path: String = (
			norm_entry.trim_suffix("/") if norm_entry.ends_with("/") else norm_entry
		)
		if not is_safe_archive_path(check_path):
			reader.close()
			return {"ok": false, "error": "Unsafe archive path blocked: %s" % entry}
	return {"ok": true, "error": "", "reader": reader, "files": files}


## Reads and parses `project.json` from an open `ZIPReader`.
static func _read_bundle_project(reader: ZIPReader) -> Dictionary:
	if not reader.file_exists("project.json"):
		return {}
	var raw_bytes: PackedByteArray = reader.read_file("project.json")
	if raw_bytes.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw_bytes.get_string_from_utf8())
	return parsed if parsed is Dictionary else {}


## Collects the set of `media/*` archive keys referenced by Ref Board items in `project`.
static func _collect_referenced_media_entries(
	project: Dictionary,
	media_root: String = SafeLauncherCls.PROJECT_MEDIA_DIR
) -> Dictionary:
	var referenced: Dictionary = {}
	var old_id: String = str(project.get("id", "")).strip_edges()
	var old_virt: String = (
		"%s/%s/" % [media_root, old_id]
		if not old_id.is_empty() and not media_root.is_empty()
		else ""
	)
	for item: Dictionary in _iter_ref_board_items(project):
		var raw_p: String = str(item.get("path", "")).strip_edges().replace("\\", "/")
		if raw_p.is_empty():
			continue
		if raw_p.begins_with("media/"):
			referenced[raw_p] = true
		elif not old_virt.is_empty() and raw_p.begins_with(old_virt):
			var sub: String = raw_p.substr(old_virt.length())
			if not sub.is_empty():
				referenced["media/%s" % sub] = true
	return referenced


## Validates `media/*` entries against the extension allowlist and filters to referenced ones.
static func _validate_bundle_media(
	files: PackedStringArray,
	referenced_media: Dictionary
) -> Dictionary:
	var allowed_entries: Array[String] = []
	for entry: String in files:
		var norm_entry: String = entry.replace("\\", "/")
		if not norm_entry.begins_with("media/") or norm_entry.ends_with("/"):
			continue
		var rel_sub: String = norm_entry.substr("media/".length())
		if not is_safe_archive_path(rel_sub):
			return {
				"ok": false,
				"error": "Unsafe media path: %s" % entry,
				"entries": [] as Array[String]
			}
		if not is_allowed_media_entry(norm_entry):
			return {
				"ok": false,
				"error": "Disallowed media file type in bundle: %s" % entry,
				"entries": [] as Array[String]
			}
		if referenced_media.has(norm_entry):
			allowed_entries.append(entry)
	return {"ok": true, "error": "", "entries": allowed_entries}


## Extracts validated, referenced `media/*` entries into `media_root/<new_project_id>/`.
static func _unpack_bundle_media(
	reader: ZIPReader,
	files: PackedStringArray,
	new_project_id: String,
	media_root: String,
	referenced_media: Dictionary = {}
) -> Dictionary:
	var media_check: Dictionary = _validate_bundle_media(files, referenced_media)
	if not bool(media_check.get("ok", false)):
		return {
			"ok": false,
			"error": str(media_check.get("error", "Invalid bundle media")),
			"unpacked_map": {}
		}
	var allowed_entries: Array[String] = media_check["entries"]
	var unpacked_map: Dictionary = {}
	var dest_virt_root: String = "%s/%s" % [media_root, new_project_id]
	var dest_abs_root: String = ProjectSettings.globalize_path(dest_virt_root).replace("\\", "/")
	for entry: String in allowed_entries:
		var norm_entry: String = entry.replace("\\", "/")
		var rel_sub: String = norm_entry.substr("media/".length())
		var abs_target: String = dest_abs_root.path_join(rel_sub).replace("\\", "/")
		if not abs_target.begins_with(dest_abs_root + "/"):
			return {
				"ok": false,
				"error": "Media path escaped target directory",
				"unpacked_map": {}
			}
		DirAccess.make_dir_recursive_absolute(abs_target.get_base_dir())
		var data: PackedByteArray = reader.read_file(entry)
		var out_f: FileAccess = FileAccess.open(abs_target, FileAccess.WRITE)
		if out_f == null:
			return {
				"ok": false,
				"error": "Failed to write unpacked media: %s" % rel_sub,
				"unpacked_map": {}
			}
		out_f.store_buffer(data)
		out_f.close()
		unpacked_map[norm_entry] = "%s/%s" % [dest_virt_root, rel_sub]
	return {"ok": true, "error": "", "unpacked_map": unpacked_map}


## Rewrites Ref Board image and media_ref paths using unpacked `media/` mappings.
static func _rewrite_imported_media_paths(
	project: Dictionary,
	unpacked_map: Dictionary,
	old_id: String,
	new_id: String,
	media_root: String
) -> void:
	var old_virt: String = "%s/%s/" % [media_root, old_id] if not old_id.is_empty() else ""
	var new_virt: String = "%s/%s/" % [media_root, new_id]
	for item: Dictionary in _iter_ref_board_items(project):
		var raw_p: String = str(item.get("path", "")).strip_edges().replace("\\", "/")
		if raw_p.is_empty():
			continue
		if unpacked_map.has(raw_p):
			item["path"] = str(unpacked_map[raw_p])
		elif not old_virt.is_empty() and raw_p.begins_with(old_virt):
			var sub: String = raw_p.substr(old_virt.length())
			var archive_key: String = "media/%s" % sub
			item["path"] = (
				str(unpacked_map[archive_key]) if unpacked_map.has(archive_key)
				else new_virt + sub
			)


## Returns all Ref Board `images` and `media_refs` dictionaries across all chapters.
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
						items.append(elem)
	return items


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
		var preview: Dictionary = inspect_bundle(file_path)
		if not bool(preview.get("ok", false)):
			return preview
		var new_id: String = str(make_id_fn.call(str(preview.get("title", "Imported Project"))))
		var imp: Dictionary = import_bundle(file_path, new_id, media_root)
		if bool(imp.get("ok", false)):
			imp["project_id"] = new_id
		return imp
	var parsed: Dictionary = script_importer_cls.call(&"parse_file", file_path)
	if not bool(parsed.get("ok", false)):
		return parsed
	var proj: Dictionary = parsed["project"]
	var new_id2: String = str(make_id_fn.call(str(proj.get("title", "Imported Project"))))
	proj["id"] = new_id2
	return {"ok": true, "error": "", "project_id": new_id2, "project": proj, "media_count": 0}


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
