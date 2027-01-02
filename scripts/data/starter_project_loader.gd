## OS locale detection and bilingual starter project builder for first-run onboarding.
class_name StarterProjectLoader
extends RefCounted

## Path to the bundled bilingual starter project JSON template.
const STARTER_DATA_PATH: String = "res://data/starter_project.json"

## Fallback project ID if `starter_id` is absent from the JSON template.
const DEFAULT_STARTER_ID: String = "starter_signal_tower"

## Resource prefix for bundled starter Ref Board PNG images.
const STARTER_REFS_PREFIX: String = "res://assets/starter_refs/"

## Default per-project media root under `user://`.
const DEFAULT_MEDIA_ROOT: String = "user://projects_media"

## Project schema helper preload for V2 normalization.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Cached parsed raw dictionary from `res://data/starter_project.json`.
static var _raw_template_loaded: bool = false
static var _raw_template_cache: Dictionary = {}

## Cached canonical starter project ID resolved from the template.
static var _starter_id_cache: String = ""

## Cached normalized V2 project dictionaries keyed by language (`"en"` / `"ru"`).
static var _normalized_variant_cache: Dictionary = {}

## Cached canonical JSON fingerprints keyed by language (`"en"` / `"ru"`).
static var _fingerprint_cache: Dictionary = {}

## Read-only diagnostic counters for template parses, normalizations, stringifies, and ID lookups.
static var _template_parse_count: int = 0
static var _normalize_count: int = 0
static var _fingerprint_stringify_count: int = 0
static var _starter_id_lookup_count: int = 0


## Clears all static caches and diagnostic counters (primarily for unit tests).
static func reset_cache() -> void:
	_raw_template_loaded = false
	_raw_template_cache = {}
	_starter_id_cache = ""
	_normalized_variant_cache = {}
	_fingerprint_cache = {}
	_template_parse_count = 0
	_normalize_count = 0
	_fingerprint_stringify_count = 0
	_starter_id_lookup_count = 0


## Returns the number of times `res://data/starter_project.json` has been read and parsed.
static func get_template_parse_count() -> int:
	return _template_parse_count


## Returns the number of `ProjectSchema.normalize_project()` passes run by this loader.
static func get_normalize_count() -> int:
	return _normalize_count


## Returns the number of canonical `JSON.stringify()` fingerprint serializations run by this loader.
static func get_fingerprint_stringify_count() -> int:
	return _fingerprint_stringify_count


## Returns the number of calls to `get_starter_project_id()`.
static func get_starter_id_lookup_count() -> int:
	return _starter_id_lookup_count


## Maps an OS locale string to `"ru"` (if starting with `ru`) or `"en"` otherwise.
static func detect_locale_language(locale_str: String) -> String:
	return "ru" if locale_str.strip_edges().to_lower().begins_with("ru") else "en"


## Returns the canonical starter project ID defined in `res://data/starter_project.json`.
static func get_starter_project_id() -> String:
	_starter_id_lookup_count += 1
	if not _starter_id_cache.is_empty():
		return _starter_id_cache
	var raw: Dictionary = _load_raw_template()
	var sid: String = str(raw.get("starter_id", DEFAULT_STARTER_ID)).strip_edges()
	_starter_id_cache = DEFAULT_STARTER_ID if sid.is_empty() else sid
	return _starter_id_cache


## Builds a normalized V2 starter project dictionary localized for `lang` (`"en"` or `"ru"`).
static func build_starter_project(lang: String = "en") -> Dictionary:
	var cached: Dictionary = _get_cached_normalized_variant(lang)
	if cached.is_empty():
		return {}
	var proj: Dictionary = cached.duplicate(true)
	var now_str: String = Time.get_datetime_string_from_system()
	proj["created_at"] = now_str
	proj["updated_at"] = now_str
	proj["updated_ts"] = Time.get_unix_time_from_system()
	return proj


## Copies bundled starter Ref Board PNGs into `media_root/<project_id>/` and rewrites paths.
## Keeps original `res://` paths if copying fails. Returns the number of rewritten image entries.
static func materialize_starter_media(
	project: Dictionary,
	media_root: String = DEFAULT_MEDIA_ROOT
) -> int:
	if project.is_empty():
		return 0
	var sid: String = str(project.get("id", DEFAULT_STARTER_ID)).strip_edges()
	if not _is_safe_project_id(sid):
		return 0
	var clean_root: String = media_root.strip_edges().trim_suffix("/")
	if clean_root.is_empty():
		clean_root = DEFAULT_MEDIA_ROOT
	var target_virt_dir: String = "%s/%s" % [clean_root, sid]
	var target_abs_dir: String = ProjectSettings.globalize_path(target_virt_dir)
	var dir_ready: bool = false
	var rewritten: int = 0
	for item: Dictionary in _iter_ref_board_images(project):
		var raw_path: String = str(item.get("path", "")).strip_edges()
		if not raw_path.begins_with(STARTER_REFS_PREFIX):
			continue
		var filename: String = raw_path.substr(STARTER_REFS_PREFIX.length())
		if not _is_safe_starter_png_name(filename) or not FileAccess.file_exists(raw_path):
			continue
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(raw_path)
		if bytes.is_empty():
			continue
		if not dir_ready:
			DirAccess.make_dir_recursive_absolute(target_abs_dir)
			dir_ready = DirAccess.dir_exists_absolute(target_abs_dir)
			if not dir_ready:
				continue
		var dst_virt: String = "%s/%s" % [target_virt_dir, filename]
		var dst_abs: String = ProjectSettings.globalize_path(dst_virt)
		var out_file: FileAccess = FileAccess.open(dst_abs, FileAccess.WRITE)
		if out_file == null:
			continue
		out_file.store_buffer(bytes)
		var write_err: Error = out_file.get_error()
		out_file.close()
		if write_err != OK or not FileAccess.file_exists(dst_abs):
			continue
		item["path"] = dst_virt
		item["path_valid"] = true
		rewritten += 1
	return rewritten


## Ensures starter project exists in `projects_dir`, returning `{"id", "created", "migrated"}`.
static func ensure_starter_file(
	projects_dir: String,
	lang: String = "en",
	media_root: String = DEFAULT_MEDIA_ROOT
) -> Dictionary:
	var sid: String = get_starter_project_id()
	var path: String = "%s/%s.json" % [projects_dir, sid]
	if FileAccess.file_exists(path):
		var migrated: bool = _migrate_existing_starter_media_file(path, media_root)
		return {"id": sid, "created": false, "migrated": migrated}
	var written_id: String = write_starter_project(projects_dir, lang, media_root)
	return {"id": written_id, "created": not written_id.is_empty(), "migrated": false}


## Builds and writes the starter project JSON into `projects_dir`, returning its ID or `""`.
static func write_starter_project(
	projects_dir: String,
	lang: String = "en",
	media_root: String = DEFAULT_MEDIA_ROOT
) -> String:
	var res: Dictionary = reset_starter_project(projects_dir, lang, media_root)
	return str(res.get("id", ""))


## Overwrites `<projects_dir>/<starter_id>.json` in `lang`, returning `{"id", "project"}` or `{}`.
static func reset_starter_project(
	projects_dir: String,
	lang: String = "en",
	media_root: String = DEFAULT_MEDIA_ROOT
) -> Dictionary:
	var proj: Dictionary = build_starter_project(lang)
	if proj.is_empty():
		return {}
	materialize_starter_media(proj, media_root)
	var sid: String = str(proj.get("id", DEFAULT_STARTER_ID)).strip_edges()
	var path: String = "%s/%s.json" % [projects_dir, sid]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return {}
	file.store_string(JSON.stringify(proj, "\t"))
	file.close()
	return {"id": sid, "project": proj}


## Returns localized `[baseline_label, final_label]` snapshot labels for starter history seeding.
static func get_starter_history_labels(lang: String = "en") -> Array[String]:
	if _normalize_lang(lang) == "ru":
		return [
			"Стартовый черновик (Глава 1)",
			"V2-срез (Сущности, Глава 2 и референсы)"
		]
	return [
		"Starter Outline (Chapter 1)",
		"V2 Showcase Pass (Entities, Ch. 2 & Refs)"
	]


## Builds a normalized earlier baseline outline snapshot so History Diff Inspector has a rich diff.
static func build_starter_baseline_project(
	lang: String = "en",
	final_project: Dictionary = {}
) -> Dictionary:
	var base: Dictionary = (
		final_project.duplicate(true)
		if not final_project.is_empty() else build_starter_project(lang)
	)
	if base.is_empty():
		return {}
	var bible_var: Variant = base.get("bible")
	if bible_var is Dictionary:
		var bible: Dictionary = bible_var
		bible["gameplay_mechanics"] = ""
		bible["propp_archetypes"] = ProjectSchemaCls.make_default_propp_archetypes()
		var kept_ents: Array = []
		var ents_var: Variant = bible.get("entities")
		if ents_var is Array:
			for ent_var: Variant in ents_var as Array:
				if (
					ent_var is Dictionary
					and str((ent_var as Dictionary).get("type", "")) == "character"
				):
					kept_ents.append(ent_var)
		bible["entities"] = kept_ents
	var chs_var: Variant = base.get("chapters")
	if chs_var is Array and not (chs_var as Array).is_empty():
		var ch1: Dictionary = ((chs_var as Array)[0] as Dictionary).duplicate(true)
		ch1["continuity_summary"] = ""
		var mat_var: Variant = ch1.get("matrix")
		if mat_var is Dictionary:
			var mat: Dictionary = mat_var
			var cells_var: Variant = mat.get("cells")
			if cells_var is Dictionary:
				var kept_cells: Dictionary = {}
				for ck: String in ["a0_r0_c0", "a0_r0_c1", "a1_r0_c0"]:
					if (cells_var as Dictionary).has(ck):
						var cell: Dictionary = (
							(cells_var as Dictionary)[ck] as Dictionary
						).duplicate(true)
						cell["links"] = []
						kept_cells[ck] = cell
				mat["cells"] = kept_cells
		var rb_var: Variant = ch1.get("ref_board")
		if rb_var is Dictionary:
			(rb_var as Dictionary)["images"] = []
			(rb_var as Dictionary)["groups"] = []
		base["chapters"] = [ch1]
	var scr_var: Variant = base.get("script")
	if scr_var is Dictionary:
		var bs_var: Variant = (scr_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			var kept_bs: Dictionary = {}
			for bk: String in ["ch_1::b_1", "ch_1::b_2", "ch_1::b_3"]:
				if (bs_var as Dictionary).has(bk):
					kept_bs[bk] = (bs_var as Dictionary)[bk]
			(scr_var as Dictionary)["beat_scripts"] = kept_bs
	base["active_chapter_id"] = "ch_1"
	return _normalize_project_tracked(base)


## Builds the two ordered `{label, snapshot}` history entries for a clean or reset starter project.
static func build_starter_history_entries(
	lang: String = "en",
	final_project: Dictionary = {}
) -> Array[Dictionary]:
	var final_snap: Dictionary = (
		final_project.duplicate(true)
		if not final_project.is_empty() else build_starter_project(lang)
	)
	if final_snap.is_empty():
		return []
	var baseline_snap: Dictionary = build_starter_baseline_project(lang, final_snap)
	var labels: Array[String] = get_starter_history_labels(lang)
	var out: Array[Dictionary] = []
	if not baseline_snap.is_empty():
		out.append({"label": labels[0], "snapshot": baseline_snap})
	out.append({"label": labels[1], "snapshot": final_snap})
	return out


## Fingerprints `project` once and returns `"en"`, `"ru"`, or `""` if modified.
static func match_starter_language(project: Dictionary) -> String:
	if project.is_empty():
		return ""
	var fp: String = _canonical_starter_fingerprint(project)
	if fp.is_empty():
		return ""
	for lang: String in ["en", "ru"]:
		var cached_fp: String = _get_cached_fingerprint(lang)
		if not cached_fp.is_empty() and fp == cached_fp:
			return lang
	return ""


## Returns true if `project` matches an unmodified bundled EN or RU starter template.
static func is_unmodified_starter(project: Dictionary) -> bool:
	return not match_starter_language(project).is_empty()


## Returns true if `project` already matches the unmodified bundled starter template for `lang`.
static func matches_starter_language(project: Dictionary, lang: String) -> bool:
	var use_lang: String = _normalize_lang(lang)
	return match_starter_language(project) == use_lang


## Normalizes a language code to `"ru"` or `"en"`.
static func _normalize_lang(lang: String) -> String:
	return "ru" if lang.strip_edges().to_lower() == "ru" else "en"


## Runs `ProjectSchema.normalize_project()` while incrementing `_normalize_count`.
static func _normalize_project_tracked(project: Dictionary) -> Dictionary:
	_normalize_count += 1
	return ProjectSchemaCls.normalize_project(project)


## Serializes a normalized dictionary into a deterministic sorted JSON fingerprint.
static func _stringify_canonical(project: Dictionary) -> String:
	_fingerprint_stringify_count += 1
	return JSON.stringify(project, "", true)


## Returns the cached normalized V2 project dictionary for `lang`, building it on first access.
static func _get_cached_normalized_variant(lang: String) -> Dictionary:
	var use_lang: String = _normalize_lang(lang)
	if _normalized_variant_cache.has(use_lang):
		return _normalized_variant_cache[use_lang] as Dictionary
	var raw: Dictionary = _load_raw_template()
	if raw.is_empty():
		return {}
	var variant_var: Variant = raw.get(use_lang, raw.get("en"))
	if not (variant_var is Dictionary):
		return {}
	var proj: Dictionary = (variant_var as Dictionary).duplicate(false)
	var sid: String = str(proj.get("id", raw.get("starter_id", DEFAULT_STARTER_ID))).strip_edges()
	if sid.is_empty():
		sid = DEFAULT_STARTER_ID
	proj["id"] = sid
	var norm: Dictionary = _normalize_project_tracked(proj)
	if norm.is_empty():
		return {}
	_normalized_variant_cache[use_lang] = norm
	return norm


## Returns the cached canonical JSON fingerprint for `lang`, computing it once from cached norm.
static func _get_cached_fingerprint(lang: String) -> String:
	var use_lang: String = _normalize_lang(lang)
	if _fingerprint_cache.has(use_lang):
		return str(_fingerprint_cache[use_lang])
	var norm: Dictionary = _get_cached_normalized_variant(use_lang)
	if norm.is_empty():
		return ""
	var fp_dict: Dictionary = norm.duplicate(false)
	fp_dict.erase("created_at")
	fp_dict.erase("updated_at")
	fp_dict.erase("updated_ts")
	var fp: String = _stringify_canonical(fp_dict)
	_fingerprint_cache[use_lang] = fp
	return fp


## Computes a deterministic JSON fingerprint ignoring volatile timestamps and materialized media.
static func _canonical_starter_fingerprint(project: Dictionary) -> String:
	if project.is_empty():
		return ""
	var norm: Dictionary = _normalize_project_tracked(project)
	if norm.is_empty():
		return ""
	_canonicalize_starter_media_paths(norm)
	norm.erase("created_at")
	norm.erase("updated_at")
	norm.erase("updated_ts")
	return _stringify_canonical(norm)


## Maps materialized `user://projects_media/<sid>/<png>` paths back to `res://assets/starter_refs/`.
static func _canonicalize_starter_media_paths(project: Dictionary) -> void:
	var sid: String = str(project.get("id", DEFAULT_STARTER_ID)).strip_edges()
	if sid.is_empty():
		sid = DEFAULT_STARTER_ID
	var materialized_prefix: String = "%s/%s/" % [DEFAULT_MEDIA_ROOT, sid]
	for item: Dictionary in _iter_ref_board_images(project):
		var raw_path: String = str(item.get("path", "")).strip_edges()
		if not raw_path.begins_with(materialized_prefix):
			continue
		var filename: String = raw_path.substr(materialized_prefix.length())
		if not _is_safe_starter_png_name(filename):
			continue
		var res_path: String = STARTER_REFS_PREFIX + filename
		if FileAccess.file_exists(res_path):
			item["path"] = res_path


## Migrates an existing on-disk starter JSON if it still references `res://assets/starter_refs/`.
static func _migrate_existing_starter_media_file(path: String, media_root: String) -> bool:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty() or not text.contains(STARTER_REFS_PREFIX):
		return false
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var proj: Dictionary = parsed
	if materialize_starter_media(proj, media_root) <= 0:
		return false
	var out_file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if out_file == null:
		return false
	out_file.store_string(JSON.stringify(proj, "\t"))
	out_file.close()
	return true


## Collects all dictionary entries in `chapters[*].ref_board.images`.
static func _iter_ref_board_images(project: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return out
	for ch_var: Variant in chapters_var as Array:
		if not (ch_var is Dictionary):
			continue
		var rb_var: Variant = (ch_var as Dictionary).get("ref_board")
		if not (rb_var is Dictionary):
			continue
		var imgs_var: Variant = (rb_var as Dictionary).get("images")
		if not (imgs_var is Array):
			continue
		for item_var: Variant in imgs_var as Array:
			if item_var is Dictionary:
				out.append(item_var as Dictionary)
	return out


## Returns true if `project_id` is a safe single path segment.
static func _is_safe_project_id(project_id: String) -> bool:
	var clean: String = project_id.strip_edges()
	if clean.is_empty() or clean == "." or clean == "..":
		return false
	return not (clean.contains("/") or clean.contains("\\") or clean.contains(":"))


## Returns true if `filename` is a safe bare `.png` filename without path traversal.
static func _is_safe_starter_png_name(filename: String) -> bool:
	if filename.is_empty() or not filename.to_lower().ends_with(".png"):
		return false
	return not (
		filename.contains("/")
		or filename.contains("\\")
		or filename.contains("..")
		or filename.contains(":")
	)


## Loads and parses `res://data/starter_project.json` once per session, returning `{}` on failure.
static func _load_raw_template() -> Dictionary:
	if _raw_template_loaded:
		return _raw_template_cache
	_raw_template_loaded = true
	if not FileAccess.file_exists(STARTER_DATA_PATH):
		_raw_template_cache = {}
		return _raw_template_cache
	_template_parse_count += 1
	var text: String = FileAccess.get_file_as_string(STARTER_DATA_PATH)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	_raw_template_cache = parsed if parsed is Dictionary else {}
	return _raw_template_cache
