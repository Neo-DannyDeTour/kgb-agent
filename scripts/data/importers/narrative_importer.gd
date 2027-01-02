## Unified facade and format registry for pluggable game-engine narrative importers.
class_name NarrativeImporter
extends RefCounted

## Format identifiers mirroring `NarrativeExporter`.
const FMT_JSON: String = "json"
const FMT_INK: String = "ink"
const FMT_YARN: String = "yarn"
const FMT_TWEE: String = "twee"
const FMT_ARTICY: String = "articy"

## JSON dialect identifiers returned by `detect_json_dialect`.
const DIALECT_NATIVE: String = "native_project"
const DIALECT_CANONICAL: String = "kgb_narrative_v1"
const DIALECT_ARTICY: String = "articy"

## Preloaded format parser classes and helpers.
const JsonImporterCls = preload("res://scripts/data/importers/json_narrative_importer.gd")
const InkImporterCls = preload("res://scripts/data/importers/ink_narrative_importer.gd")
const YarnImporterCls = preload("res://scripts/data/importers/yarn_narrative_importer.gd")
const TweeImporterCls = preload("res://scripts/data/importers/twee_narrative_importer.gd")
const ArticyImporterCls = preload("res://scripts/data/importers/articy_narrative_importer.gd")
const ImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")


## Returns ordered format descriptors mirroring `NarrativeExporter.get_format_specs()`.
static func get_format_specs() -> Array[Dictionary]:
	return [
		{
			"id": FMT_JSON,
			"ext": "json",
			"label_en": "Canonical JSON (.json)",
			"label_ru": "Канонический JSON (.json)"
		},
		{
			"id": FMT_INK,
			"ext": "ink",
			"label_en": "Ink (.ink)",
			"label_ru": "Ink (.ink)"
		},
		{
			"id": FMT_YARN,
			"ext": "yarn",
			"label_en": "Yarn Spinner (.yarn)",
			"label_ru": "Yarn Spinner (.yarn)"
		},
		{
			"id": FMT_TWEE,
			"ext": "twee",
			"label_en": "Twine / Twee 3 (.twee)",
			"label_ru": "Twine / Twee 3 (.twee)"
		},
		{
			"id": FMT_ARTICY,
			"ext": "articy.json",
			"label_en": "articy:draft JSON (.articy.json)",
			"label_ru": "articy:draft JSON (.articy.json)"
		}
	]


## Returns true if `fmt_id` matches one of the five supported engine import formats.
static func is_supported_format(fmt_id: String) -> bool:
	for spec: Dictionary in get_format_specs():
		if str(spec.get("id", "")) == fmt_id:
			return true
	return false


## Detects the format ID from a file path extension, or `""` if not a narrative engine extension.
static func detect_format_from_path(file_path: String) -> String:
	var lower: String = file_path.strip_edges().to_lower()
	if lower.ends_with(".articy.json"):
		return FMT_ARTICY
	var ext: String = lower.get_extension()
	match ext:
		"ink":
			return FMT_INK
		"yarn":
			return FMT_YARN
		"twee":
			return FMT_TWEE
		"json":
			return FMT_JSON
		_:
			return ""


## Returns true if `file_path` has a narrative engine extension (`.ink`, `.yarn`, `.twee`, `.articy.json`, `.json`).
static func is_supported_path(file_path: String) -> bool:
	return not detect_format_from_path(file_path).is_empty()


## Auto-detects the JSON dialect of a decoded JSON dictionary.
## Returns `"native_project"`, `"kgb_narrative_v1"`, `"articy"`, or `""` if unrecognized.
static func detect_json_dialect(raw: Dictionary) -> String:
	if raw.is_empty():
		return ""
	if JsonImporterCls.is_canonical_narrative_dict(raw):
		return DIALECT_CANONICAL
	if ArticyImporterCls.is_articy_dict(raw):
		return DIALECT_ARTICY
	if ProjectSchemaCls.is_valid_project_dict(raw):
		return DIALECT_NATIVE
	return ""


## Reads a JSON file and auto-detects its dialect (`native_project`, `kgb_narrative_v1`, `articy`).
static func detect_file_json_dialect(file_path: String) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path(file_path.strip_edges())
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return {"ok": false, "dialect": "", "error": "File not found", "error_code": "file_not_found"}
	var text: String = FileAccess.get_file_as_string(abs_path)
	if text.strip_edges().is_empty():
		return {"ok": false, "dialect": "", "error": "Empty JSON file", "error_code": "narrative_empty_file"}
	var json: JSON = JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {"ok": false, "dialect": "", "error": "Invalid JSON syntax", "error_code": "narrative_invalid_json"}
	var dialect: String = detect_json_dialect(json.data as Dictionary)
	if dialect.is_empty():
		return {
			"ok": false,
			"dialect": "",
			"error": "Unrecognized JSON format",
			"error_code": "narrative_invalid_dialect"
		}
	return {"ok": true, "dialect": dialect, "error": "", "error_code": ""}


## Parses raw text in `fmt_id` into a canonical `NarrativeExportModel` result dictionary.
static func parse_text(
	fmt_id: String,
	text: String,
	fallback_title: String = "Imported Project"
) -> Dictionary:
	match fmt_id:
		FMT_JSON:
			var json: JSON = JSON.new()
			if json.parse(text.strip_edges()) == OK and json.data is Dictionary:
				var dialect: String = detect_json_dialect(json.data as Dictionary)
				if dialect == DIALECT_ARTICY:
					return ArticyImporterCls.parse_dict(json.data as Dictionary, fallback_title)
				if dialect == DIALECT_CANONICAL:
					return JsonImporterCls.parse_dict(json.data as Dictionary, fallback_title)
			return JsonImporterCls.parse_text(text, fallback_title)
		FMT_INK:
			return InkImporterCls.parse_text(text, fallback_title)
		FMT_YARN:
			return YarnImporterCls.parse_text(text, fallback_title)
		FMT_TWEE:
			return TweeImporterCls.parse_text(text, fallback_title)
		FMT_ARTICY:
			return ArticyImporterCls.parse_text(text, fallback_title)
		_:
			return {
				"ok": false,
				"error": "Unsupported narrative format: %s" % fmt_id,
				"error_code": "unsupported_ext",
				"format": fmt_id,
				"model": {},
				"warnings": [] as Array[String],
				"preserved_lines_count": 0
			}


## Parses a narrative file into a canonical model, materialized V2 project, and preview metadata.
## Safe to invoke on `WorkerThreadPool` threads.
static func parse_file(file_path: String) -> Dictionary:
	var parsed: Dictionary = _parse_file_to_model(file_path)
	if not bool(parsed.get("ok", false)):
		return parsed
	var model: Dictionary = parsed["model"]
	var fmt_id: String = str(parsed.get("format", ""))
	var fallback_title: String = str(parsed.get("fallback_title", "Imported Project"))
	var project: Dictionary = ImportModelCls.materialize_project(model, fallback_title)
	var summaries: Array[String] = ImportModelCls.build_chapter_summaries(project)
	var entities_count: int = ImportModelCls.count_model_entities(model)
	var links_count: int = ImportModelCls.count_model_links(model)
	var proposals: Dictionary = (
		PostGenExtractorCls.extract_from_imported_project(project)
		if entities_count == 0
		else {}
	)
	return {
		"ok": true,
		"error": "",
		"error_code": "",
		"format": fmt_id,
		"title": str(project.get("title", fallback_title)),
		"chapters_count": summaries.size(),
		"beats_count": ProjectSchemaCls.count_total_beats(project),
		"links_count": links_count,
		"entities_count": entities_count,
		"media_count": 0,
		"chapter_summaries": summaries,
		"warnings": parsed.get("warnings", []),
		"preserved_lines_count": int(parsed.get("preserved_lines_count", 0)),
		"extraction_proposals": proposals,
		"model": model,
		"project": project
	}


## Parses a narrative file into a `ScreenplayTab`-compatible import payload.
## Safe to invoke on `WorkerThreadPool` threads.
static func parse_for_screenplay(file_path: String) -> Dictionary:
	var parsed: Dictionary = _parse_file_to_model(file_path)
	if not bool(parsed.get("ok", false)):
		return parsed
	var warnings_arr: Array[String] = []
	var w_var: Variant = parsed.get("warnings")
	if w_var is Array:
		for item: Variant in (w_var as Array):
			warnings_arr.append(str(item))
	return ImportModelCls.to_screenplay_import_payload(
		parsed["model"] as Dictionary,
		str(parsed.get("format", "")),
		warnings_arr,
		int(parsed.get("preserved_lines_count", 0))
	)


## Reads `file_path`, resolves format/JSON dialect, and parses into a canonical model result.
static func _parse_file_to_model(file_path: String) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path(file_path.strip_edges())
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return {"ok": false, "error": "File not found", "error_code": "file_not_found"}
	var fmt_id: String = detect_format_from_path(abs_path)
	if fmt_id.is_empty():
		var ext: String = abs_path.get_extension().to_lower()
		return {
			"ok": false,
			"error": "Unsupported narrative format: .%s" % ext,
			"error_code": "unsupported_ext",
			"ext": ext
		}
	var text: String = FileAccess.get_file_as_string(abs_path)
	var fallback_title: String = _fallback_title_from_path(abs_path)
	if fmt_id == FMT_JSON:
		var json: JSON = JSON.new()
		if json.parse(text.strip_edges()) != OK or not (json.data is Dictionary):
			return {
				"ok": false,
				"error": "Invalid JSON syntax",
				"error_code": "narrative_invalid_json"
			}
		var parsed_dict: Dictionary = json.data as Dictionary
		var dialect: String = detect_json_dialect(parsed_dict)
		if dialect == DIALECT_ARTICY:
			var a_res: Dictionary = ArticyImporterCls.parse_dict(parsed_dict, fallback_title)
			a_res["fallback_title"] = fallback_title
			return a_res
		if dialect == DIALECT_CANONICAL:
			var j_res: Dictionary = JsonImporterCls.parse_dict(parsed_dict, fallback_title)
			j_res["fallback_title"] = fallback_title
			return j_res
		return {
			"ok": false,
			"error": "JSON file is not a canonical narrative or articy:draft export",
			"error_code": "narrative_invalid_dialect"
		}
	var res: Dictionary = parse_text(fmt_id, text, fallback_title)
	res["fallback_title"] = fallback_title
	return res


static func _fallback_title_from_path(abs_path: String) -> String:
	var fname: String = abs_path.get_file()
	if fname.to_lower().ends_with(".articy.json"):
		fname = fname.substr(0, fname.length() - ".articy.json".length())
	else:
		fname = fname.get_basename()
	var clean: String = fname.replace("_", " ").strip_edges()
	return clean if not clean.is_empty() else "Imported Project"
