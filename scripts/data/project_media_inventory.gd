## Shared media inventory, path classifier, and JSON portability sanitizer for projects.
class_name ProjectMediaInventory
extends RefCounted

## Centralized URL and local media path validator preload (acyclic, autoload-free).
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Path classification constant for empty or whitespace-only values.
const KIND_EMPTY: String = "empty"

## Path classification constant for valid `http://` or `https://` web URLs.
const KIND_WEB_URL: String = "web_url"

## Path classification constant for local media inside the project's `user://projects_media/` dir.
const KIND_IN_PROJECT_MEDIA: String = "in_project_media"

## Path classification constant for valid local media outside the target project's media dir.
const KIND_EXTERNAL_HOST_PATH: String = "external_host_path"

## Path classification constant for malformed, disallowed, or traversal media paths.
const KIND_INVALID: String = "invalid"


## Enumerates all media-bearing entries across `ref_board` and `one_page_gdd.reference_art`.
static func iter_media_entries(project: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if chapters_var is Array:
		var chapters: Array = chapters_var
		for ch_var: Variant in chapters:
			if not (ch_var is Dictionary):
				continue
			var ch: Dictionary = ch_var
			var rb_var: Variant = ch.get("ref_board")
			if not (rb_var is Dictionary):
				continue
			var rb: Dictionary = rb_var
			_append_list_entries(
				entries, rb.get("images"), "images", "ref_board.images",
				"path", "path_valid", false, SafeLauncherCls.IMAGE_EXTS, true
			)
			_append_list_entries(
				entries, rb.get("media_refs"), "media_refs", "ref_board.media_refs",
				"path", "path_valid", false, SafeLauncherCls.MEDIA_EXTS, false
			)
	var gdd_var: Variant = project.get("one_page_gdd")
	if gdd_var is Dictionary:
		var gdd: Dictionary = gdd_var
		_append_list_entries(
			entries, gdd.get("reference_art"), "reference_art", "one_page_gdd.reference_art",
			"path_or_url", "path_valid", true, SafeLauncherCls.IMAGE_EXTS, true
		)
	return entries


## Normalizes path separators and simplifies relative segments for prefix comparison.
static func canonicalize_path(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/")


## Returns true if `project_id` is a single safe path segment without separators or traversal.
static func is_safe_project_id(project_id: String) -> bool:
	var clean: String = project_id.strip_edges()
	if clean.is_empty() or clean == "." or clean == "..":
		return false
	return not (clean.contains("/") or clean.contains("\\") or clean.contains(":"))


## Resolves the canonical OS media root for `project_id` (or base `media_root` if empty).
static func resolve_project_media_root(
	project_id: String,
	media_root: String = SafeLauncherCls.PROJECT_MEDIA_DIR
) -> String:
	var base_root: String = canonicalize_path(ProjectSettings.globalize_path(media_root))
	if base_root.is_empty():
		return ""
	var clean_id: String = project_id.strip_edges()
	if clean_id.is_empty():
		return base_root
	if not is_safe_project_id(clean_id):
		return ""
	return canonicalize_path(
		ProjectSettings.globalize_path("%s/%s" % [media_root, clean_id])
	)


## Classifies `raw_path` into empty, web URL, in-project media, external host path, or invalid.
static func classify_media_path(
	raw_path: String,
	allowed_exts: Array[String],
	allow_web_url: bool = false,
	project_id: String = "",
	require_exists: bool = false,
	media_root: String = SafeLauncherCls.PROJECT_MEDIA_DIR
) -> Dictionary:
	var trimmed: String = raw_path.strip_edges()
	if trimmed.is_empty():
		return _make_classification(KIND_EMPTY, false, "", "", "")
	if SafeLauncherCls.is_valid_web_url(trimmed):
		var url_kind: String = KIND_WEB_URL if allow_web_url else KIND_INVALID
		return _make_classification(url_kind, allow_web_url, trimmed, "", "")
	if not SafeLauncherCls.is_valid_media_path(trimmed, allowed_exts, require_exists, true):
		return _make_classification(KIND_INVALID, false, trimmed, "", "")
	var abs_path: String = SafeLauncherCls.validate_media_path(
		trimmed, allowed_exts, require_exists, true
	)
	if abs_path.is_empty():
		return _make_classification(KIND_INVALID, false, trimmed, "", "")
	var canon: String = canonicalize_path(abs_path)
	var allowed_root: String = resolve_project_media_root(project_id, media_root)
	var is_in_project: bool = (
		not allowed_root.is_empty()
		and canon.begins_with(allowed_root + "/")
		and SafeLauncherCls.is_valid_media_path(trimmed, allowed_exts, require_exists, false)
	)
	var kind: String = KIND_IN_PROJECT_MEDIA if is_in_project else KIND_EXTERNAL_HOST_PATH
	return _make_classification(kind, true, trimmed, abs_path, canon)


## Classifies an entry descriptor returned by `iter_media_entries`.
static func classify_entry(
	entry: Dictionary,
	project_id: String = "",
	require_exists: bool = false,
	media_root: String = SafeLauncherCls.PROJECT_MEDIA_DIR
) -> Dictionary:
	var item: Dictionary = entry["item"]
	var path_key: String = str(entry.get("path_key", "path"))
	var raw_path: String = str(item.get(path_key, "")).strip_edges()
	var exts_var: Variant = entry.get("allowed_exts")
	var allowed_exts: Array[String] = (
		exts_var if exts_var is Array else SafeLauncherCls.IMAGE_EXTS
	)
	var allow_web_url: bool = bool(entry.get("allow_web_url", false))
	return classify_media_path(
		raw_path, allowed_exts, allow_web_url, project_id, require_exists, media_root
	)


## Clears all local/host/cross-project media paths in `project` while preserving valid web URLs.
static func sanitize_project_media_for_json(project: Dictionary) -> int:
	var cleared_count: int = 0
	for entry: Dictionary in iter_media_entries(project):
		var item: Dictionary = entry["item"]
		var path_key: String = str(entry.get("path_key", "path"))
		var valid_key: String = str(entry.get("valid_key", "path_valid"))
		var allow_web_url: bool = bool(entry.get("allow_web_url", false))
		var raw_path: String = str(item.get(path_key, "")).strip_edges()
		if raw_path.is_empty():
			item[path_key] = ""
			item[valid_key] = false
			continue
		var cls: Dictionary = classify_entry(entry, "", false)
		if allow_web_url and str(cls.get("kind", "")) == KIND_WEB_URL:
			item[path_key] = str(cls.get("path", raw_path))
			item[valid_key] = true
			continue
		item[path_key] = ""
		item[valid_key] = false
		cleared_count += 1
	return cleared_count


## Appends normalized entry descriptors from `arr_var` into `entries`.
static func _append_list_entries(
	entries: Array[Dictionary],
	arr_var: Variant,
	section: String,
	section_label: String,
	path_key: String,
	valid_key: String,
	allow_web_url: bool,
	allowed_exts: Array[String],
	rasterize_svg: bool
) -> void:
	if not (arr_var is Array):
		return
	var arr: Array = arr_var
	for elem: Variant in arr:
		if elem is Dictionary:
			entries.append({
				"section": section,
				"section_label": section_label,
				"path_key": path_key,
				"valid_key": valid_key,
				"allow_web_url": allow_web_url,
				"allowed_exts": allowed_exts,
				"rasterize_svg": rasterize_svg,
				"item": elem
			})


## Builds a standardized path classification result dictionary.
static func _make_classification(
	kind: String,
	valid: bool,
	path: String,
	abs_path: String,
	canon_path: String
) -> Dictionary:
	return {
		"kind": kind,
		"valid": valid,
		"path": path,
		"abs_path": abs_path,
		"canon_path": canon_path
	}
