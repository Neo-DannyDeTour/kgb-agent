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
	var proj: Dictionary = build_starter_project(lang)
	if proj.is_empty():
		return ""
	var sid: String = str(proj.get("id", DEFAULT_STARTER_ID)).strip_edges()
	var path: String = "%s/%s.json" % [projects_dir, sid]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(proj, "\t"))
	file.close()
	return sid


## Loads and parses `res://data/starter_project.json`, returning `{}` on failure.
static func _load_raw_template() -> Dictionary:
	if not FileAccess.file_exists(STARTER_DATA_PATH):
		return {}
	var text: String = FileAccess.get_file_as_string(STARTER_DATA_PATH)
	var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return parsed if parsed is Dictionary else {}
