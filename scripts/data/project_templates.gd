## Bilingual project template catalog loader and V2 project scaffolder.
class_name ProjectTemplates
extends RefCounted

## Bundled JSON path for the bilingual project template catalog.
const TEMPLATES_DATA_PATH: String = "res://data/project_templates.json"

## Canonical template ID representing an empty V2 project.
const BLANK_TEMPLATE_ID: String = "blank"

## Process-local cache of parsed template dictionaries from `TEMPLATES_DATA_PATH`.
static var _cached_templates: Array[Dictionary] = []
static var _cache_loaded: bool = false


## Clears the in-memory template cache (used by tests when reloading data).
static func clear_cache() -> void:
	_cached_templates.clear()
	_cache_loaded = false


## Returns localized template summaries (`id`, `title`, `description`, `acts`, `cols`, `rows`, etc.).
static func get_templates(lang: String = "en") -> Array[Dictionary]:
	_ensure_loaded()
	var use_lang: String = _norm_lang(lang)
	var out: Array[Dictionary] = []
	for raw: Dictionary in _cached_templates:
		var loc: Dictionary = _get_locale_block(raw, use_lang)
		out.append({
			"id": str(raw.get("id", "")),
			"title": str(loc.get("title", raw.get("id", ""))),
			"description": str(loc.get("description", "")),
			"acts": int(raw.get("acts", 0)),
			"cols": int(raw.get("cols", 0)),
			"rows": int(raw.get("rows", 0)),
			"framework_id": str(raw.get("framework_id", "none")),
			"subtype": str(raw.get("subtype", ""))
		})
	return out


## Returns the raw template dictionary for `template_id`, or `{}` if not found.
static func get_template(template_id: String) -> Dictionary:
	_ensure_loaded()
	var clean_id: String = template_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return {}
	for raw: Dictionary in _cached_templates:
		if str(raw.get("id", "")).to_lower() == clean_id:
			return raw.duplicate(true)
	return {}


## Applies a non-blank genre template in `lang` onto a freshly created V2 `project` dictionary.
static func apply_template_to_project(
	project: Dictionary,
	template_id: String,
	lang: String = "en",
	user_premise: String = "",
	user_first_chapter: String = ""
) -> void:
	var clean_id: String = template_id.strip_edges().to_lower()
	if clean_id.is_empty() or clean_id == BLANK_TEMPLATE_ID:
		return
	var tpl: Dictionary = get_template(clean_id)
	if tpl.is_empty():
		return
	var loc: Dictionary = _get_locale_block(tpl, _norm_lang(lang))
	if loc.is_empty():
		return

	var clean_user_premise: String = user_premise.strip_edges()
	var tpl_premise: String = str(loc.get("premise", "")).strip_edges()
	if clean_user_premise.is_empty() and not tpl_premise.is_empty():
		project["premise"] = tpl_premise

	_apply_bible(project, loc.get("bible"))

	var chs_var: Variant = project.get("chapters")
	if not (chs_var is Array) or (chs_var as Array).is_empty():
		return
	var ch1_var: Variant = (chs_var as Array)[0]
	if not (ch1_var is Dictionary):
		return
	var ch1: Dictionary = ch1_var

	var clean_user_ch: String = user_first_chapter.strip_edges()
	var tpl_ch_title: String = str(loc.get("first_chapter_title", "")).strip_edges()
	if (
		(clean_user_ch.is_empty() or clean_user_ch == "Chapter 1")
		and not tpl_ch_title.is_empty()
	):
		ch1["title"] = tpl_ch_title

	var tpl_mission: String = str(loc.get("mission", "")).strip_edges()
	if clean_user_premise.is_empty() and not tpl_mission.is_empty():
		ch1["mission"] = tpl_mission
	elif not clean_user_premise.is_empty():
		ch1["mission"] = clean_user_premise

	var fw_id: String = str(tpl.get("framework_id", "none")).strip_edges()
	if not fw_id.is_empty():
		ch1["framework_id"] = fw_id
	ch1["subtype"] = str(tpl.get("subtype", "")).strip_edges()

	_apply_cells(project, ch1, loc.get("cells"))
	_apply_groups(ch1, loc.get("groups"))


## Populates Game Bible text prompts and sample entities from the template locale block.
static func _apply_bible(project: Dictionary, bible_src_var: Variant) -> void:
	if not (bible_src_var is Dictionary):
		return
	var bible_src: Dictionary = bible_src_var
	var bible_dst_var: Variant = project.get("bible")
	if not (bible_dst_var is Dictionary):
		return
	var bible_dst: Dictionary = bible_dst_var
	for field: String in [
		"characters", "world", "items", "enemies",
		"protagonist", "gameplay_mechanics", "tone_constraints"
	]:
		var val: String = str(bible_src.get(field, "")).strip_edges()
		if not val.is_empty():
			bible_dst[field] = val
	var ents_var: Variant = bible_src.get("entities")
	if ents_var is Array:
		var ents_copy: Array = []
		for item_var: Variant in (ents_var as Array):
			if item_var is Dictionary:
				ents_copy.append((item_var as Dictionary).duplicate(true))
		bible_dst["entities"] = ents_copy
		project["entity_uid_seq"] = maxi(1, ents_copy.size() + 1)


## Places template anchor beats inside the chapter's current matrix dimensions safely.
static func _apply_cells(project: Dictionary, ch1: Dictionary, cells_var: Variant) -> void:
	if not (cells_var is Dictionary):
		return
	var mat_var: Variant = ch1.get("matrix")
	if not (mat_var is Dictionary):
		return
	var mat: Dictionary = mat_var
	var act_count: int = maxi(1, int(mat.get("act_count", 3)))
	var cols_per_act: int = maxi(1, int(mat.get("cols_per_act", 3)))
	var rows: int = maxi(1, int(mat.get("rows", 4)))
	var cells_src: Dictionary = cells_var
	var cells_out: Dictionary = {}
	var placed_uids: Dictionary = {}
	var max_uid: int = 0
	for key_var: Variant in cells_src.keys():
		var key: String = str(key_var)
		var cell_var: Variant = cells_src[key_var]
		if not (cell_var is Dictionary):
			continue
		var coords: Vector3i = _parse_cell_key(key)
		if coords.x < 0 or coords.y < 0 or coords.z < 0:
			continue
		if coords.x >= act_count or coords.y >= rows or coords.z >= cols_per_act:
			continue
		var cell_copy: Dictionary = (cell_var as Dictionary).duplicate(true)
		var buid: String = str(cell_copy.get("beat_uid", "")).strip_edges()
		if not buid.is_empty():
			placed_uids["ch_1::" + buid] = true
			if buid.begins_with("b_") and buid.substr(2).is_valid_int():
				max_uid = maxi(max_uid, int(buid.substr(2)))
		cells_out[key] = cell_copy
	for cell_val: Variant in cells_out.values():
		if cell_val is Dictionary:
			var links_var: Variant = (cell_val as Dictionary).get("links")
			if links_var is Array:
				var kept_links: Array = []
				for lv: Variant in (links_var as Array):
					if lv is Dictionary:
						var tgt: String = str((lv as Dictionary).get("target", ""))
						if placed_uids.has(tgt):
							kept_links.append(lv)
				(cell_val as Dictionary)["links"] = kept_links
	mat["cells"] = cells_out
	project["beat_uid_seq"] = maxi(1, max_uid + 1)


## Populates named Ref Board comment group boxes from the template locale block.
static func _apply_groups(ch1: Dictionary, groups_var: Variant) -> void:
	if not (groups_var is Array):
		return
	var rb_var: Variant = ch1.get("ref_board")
	if not (rb_var is Dictionary):
		return
	var groups_out: Array = []
	for item_var: Variant in (groups_var as Array):
		if item_var is Dictionary:
			groups_out.append((item_var as Dictionary).duplicate(true))
	(rb_var as Dictionary)["groups"] = groups_out


## Parses a canonical matrix key `"a<act>_r<row>_c<col>"` into `Vector3i(act, row, col)`.
static func _parse_cell_key(key: String) -> Vector3i:
	var parts: PackedStringArray = key.split("_")
	if parts.size() != 3:
		return Vector3i(-1, -1, -1)
	if (
		not parts[0].begins_with("a")
		or not parts[1].begins_with("r")
		or not parts[2].begins_with("c")
	):
		return Vector3i(-1, -1, -1)
	var a_str: String = parts[0].substr(1)
	var r_str: String = parts[1].substr(1)
	var c_str: String = parts[2].substr(1)
	if not a_str.is_valid_int() or not r_str.is_valid_int() or not c_str.is_valid_int():
		return Vector3i(-1, -1, -1)
	return Vector3i(int(a_str), int(r_str), int(c_str))


## Normalizes language string to `"ru"` or `"en"`.
static func _norm_lang(lang: String) -> String:
	return "ru" if lang.strip_edges().to_lower() == "ru" else "en"


## Returns the localized sub-dictionary (`"ru"` or `"en"`) from a template entry.
static func _get_locale_block(raw: Dictionary, use_lang: String) -> Dictionary:
	var loc_var: Variant = raw.get(use_lang, raw.get("en"))
	return loc_var as Dictionary if loc_var is Dictionary else {}


## Loads and parses `TEMPLATES_DATA_PATH` once into `_cached_templates`.
static func _ensure_loaded() -> void:
	if _cache_loaded:
		return
	_cache_loaded = true
	_cached_templates.clear()
	if not FileAccess.file_exists(TEMPLATES_DATA_PATH):
		return
	var file: FileAccess = FileAccess.open(TEMPLATES_DATA_PATH, FileAccess.READ)
	if file == null:
		return
	var raw_text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	if parser.parse(raw_text) != OK:
		return
	var root_var: Variant = parser.data
	if not (root_var is Dictionary):
		return
	var arr_var: Variant = (root_var as Dictionary).get("templates")
	if not (arr_var is Array):
		return
	for item_var: Variant in (arr_var as Array):
		if item_var is Dictionary:
			_cached_templates.append(item_var as Dictionary)
