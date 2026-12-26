## OS locale detection and bilingual starter project builder for first-run onboarding.
class_name StarterProjectLoader
extends RefCounted

## Path to the bundled bilingual starter project JSON template.
const STARTER_DATA_PATH: String = "res://data/starter_project.json"

## Fallback project ID if `starter_id` is absent from the JSON template.
const DEFAULT_STARTER_ID: String = "starter_signal_tower"

## Project schema helper preload for V2 normalization.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")


## Maps an OS locale string to `"ru"` (if starting with `ru`) or `"en"` otherwise.
static func detect_locale_language(locale_str: String) -> String:
	return "ru" if locale_str.strip_edges().to_lower().begins_with("ru") else "en"


## Returns the canonical starter project ID defined in `res://data/starter_project.json`.
static func get_starter_project_id() -> String:
	var raw: Dictionary = _load_raw_template()
	var sid: String = str(raw.get("starter_id", DEFAULT_STARTER_ID)).strip_edges()
	return DEFAULT_STARTER_ID if sid.is_empty() else sid


## Builds a normalized V2 starter project dictionary localized for `lang` (`"en"` or `"ru"`).
static func build_starter_project(lang: String = "en") -> Dictionary:
	var raw: Dictionary = _load_raw_template()
	if raw.is_empty():
		return {}
	var use_lang: String = "ru" if lang.strip_edges().to_lower() == "ru" else "en"
	var variant_var: Variant = raw.get(use_lang, raw.get("en"))
	if not (variant_var is Dictionary):
		return {}
	var proj: Dictionary = (variant_var as Dictionary).duplicate(true)
	var sid: String = str(proj.get("id", raw.get("starter_id", DEFAULT_STARTER_ID))).strip_edges()
	if sid.is_empty():
		sid = DEFAULT_STARTER_ID
	proj["id"] = sid
	var now_str: String = Time.get_datetime_string_from_system()
	proj["created_at"] = now_str
	proj["updated_at"] = now_str
	proj["updated_ts"] = Time.get_unix_time_from_system()
	return ProjectSchemaCls.normalize_project(proj)


## Ensures starter project exists in `projects_dir`, returning `{"id": String, "created": bool}`.
static func ensure_starter_file(projects_dir: String, lang: String = "en") -> Dictionary:
	var sid: String = get_starter_project_id()
	if FileAccess.file_exists("%s/%s.json" % [projects_dir, sid]):
		return {"id": sid, "created": false}
	var written_id: String = write_starter_project(projects_dir, lang)
	return {"id": written_id, "created": not written_id.is_empty()}


## Builds and writes the starter project JSON into `projects_dir`, returning its ID or `""`.
static func write_starter_project(projects_dir: String, lang: String = "en") -> String:
	var res: Dictionary = reset_starter_project(projects_dir, lang)
	return str(res.get("id", ""))


## Overwrites `<projects_dir>/<starter_id>.json` in `lang`, returning `{"id", "project"}` or `{}`.
static func reset_starter_project(projects_dir: String, lang: String = "en") -> Dictionary:
	var proj: Dictionary = build_starter_project(lang)
	if proj.is_empty():
		return {}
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
	if lang.strip_edges().to_lower() == "ru":
		return [
			"Стартовый черновик (Глава 1)",
			"V2-срез (Сущности, Глава 2 и референсы)"
		]
	return [
		"Starter Outline (Chapter 1)",
		"V2 Showcase Pass (Entities, Ch. 2 & Refs)"
	]


## Builds a normalized earlier baseline outline snapshot so History Diff Inspector has a rich diff.
static func build_starter_baseline_project(lang: String = "en") -> Dictionary:
	var base: Dictionary = build_starter_project(lang)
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
				if ent_var is Dictionary and str((ent_var as Dictionary).get("type", "")) == "character":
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
						var cell: Dictionary = ((cells_var as Dictionary)[ck] as Dictionary).duplicate(true)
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
	return ProjectSchemaCls.normalize_project(base)


## Builds the two ordered `{label, snapshot}` history entries for a clean or reset starter project.
static func build_starter_history_entries(
	lang: String = "en",
	final_project: Dictionary = {}
) -> Array[Dictionary]:
	var final_snap: Dictionary = (
		final_project.duplicate(true) if not final_project.is_empty() else build_starter_project(lang)
	)
	if final_snap.is_empty():
		return []
	var baseline_snap: Dictionary = build_starter_baseline_project(lang)
	var labels: Array[String] = get_starter_history_labels(lang)
	var out: Array[Dictionary] = []
	if not baseline_snap.is_empty():
		out.append({"label": labels[0], "snapshot": baseline_snap})
	out.append({"label": labels[1], "snapshot": final_snap})
	return out


## Returns true if `project` matches an unmodified bundled EN or RU starter template.
static func is_unmodified_starter(project: Dictionary) -> bool:
	if project.is_empty():
		return false
	var fp: String = _canonical_starter_fingerprint(project)
	if fp.is_empty():
		return false
	return (
		fp == _canonical_starter_fingerprint(build_starter_project("en"))
		or fp == _canonical_starter_fingerprint(build_starter_project("ru"))
	)


## Returns true if `project` already matches the unmodified bundled starter template for `lang`.
static func matches_starter_language(project: Dictionary, lang: String) -> bool:
	if project.is_empty():
		return false
	var fp: String = _canonical_starter_fingerprint(project)
	if fp.is_empty():
		return false
	return fp == _canonical_starter_fingerprint(build_starter_project(lang))


## Computes a deterministic JSON fingerprint ignoring volatile timestamps.
static func _canonical_starter_fingerprint(project: Dictionary) -> String:
	if project.is_empty():
		return ""
	var norm: Dictionary = ProjectSchemaCls.normalize_project(project.duplicate(true))
	norm.erase("created_at")
	norm.erase("updated_at")
	norm.erase("updated_ts")
	return JSON.stringify(norm, "", true)


## Loads and parses `res://data/starter_project.json`, returning `{}` on failure.
static func _load_raw_template() -> Dictionary:
	if not FileAccess.file_exists(STARTER_DATA_PATH):
		return {}
	var text: String = FileAccess.get_file_as_string(STARTER_DATA_PATH)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return parsed if parsed is Dictionary else {}
