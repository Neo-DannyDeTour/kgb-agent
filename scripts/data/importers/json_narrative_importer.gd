## Canonical `kgb_narrative_v1` JSON narrative importer.
class_name JsonNarrativeImporter
extends RefCounted

const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")


## Parses `kgb_narrative_v1` JSON text into a canonical `NarrativeExportModel` result dictionary.
static func parse_text(text: String, fallback_title: String = "Imported Project") -> Dictionary:
	var clean: String = text.strip_edges()
	if clean.is_empty():
		return _err("Empty JSON file", "narrative_empty_file")
	var json: JSON = JSON.new()
	if json.parse(clean) != OK or not (json.data is Dictionary):
		return _err("Invalid JSON syntax", "narrative_invalid_json")
	return parse_dict(json.data as Dictionary, fallback_title)


## Parses an already-decoded `kgb_narrative_v1` JSON dictionary into a canonical model result.
static func parse_dict(raw: Dictionary, fallback_title: String = "Imported Project") -> Dictionary:
	if not is_canonical_narrative_dict(raw):
		return _err("Unrecognized canonical narrative JSON format", "narrative_invalid_dialect")
	var model: Dictionary = NarrativeImportModelCls.make_empty_model(
		fallback_title, str(raw.get("language", "en"))
	)
	model["schema_version"] = int(raw.get("schema_version", 2))
	model["export_schema_version"] = int(
		raw.get("export_schema_version", NarrativeExportModelCls.EXPORT_SCHEMA_VERSION)
	)
	model["scope_chapter_id"] = str(raw.get("scope_chapter_id", "")).strip_edges()
	var proj_var: Variant = raw.get("project")
	if proj_var is Dictionary:
		var proj_src: Dictionary = proj_var
		var proj_dst: Dictionary = model["project"]
		for k: String in ["id", "title", "premise", "created_at", "updated_at"]:
			var v: String = str(proj_src.get(k, "")).strip_edges()
			if not v.is_empty():
				proj_dst[k] = v
		var tp_var: Variant = proj_src.get("title_page")
		if tp_var is Dictionary:
			proj_dst["title_page"] = (tp_var as Dictionary).duplicate(true)
	var bible_var: Variant = raw.get("bible")
	if bible_var is Dictionary:
		model["bible"] = (bible_var as Dictionary).duplicate(true)
	var chs_out: Array[Dictionary] = []
	var chs_var: Variant = raw.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				chs_out.append((ch_var as Dictionary).duplicate(true))
	model["chapters"] = chs_out
	var beats_out: Array[Dictionary] = []
	var beats_var: Variant = raw.get("beats")
	if beats_var is Array:
		for b_var: Variant in (beats_var as Array):
			if not (b_var is Dictionary):
				continue
			var b: Dictionary = (b_var as Dictionary).duplicate(true)
			var st: String = str(b.get("script_text", "")).strip_edges()
			var blks_var: Variant = b.get("blocks")
			if st.is_empty() and blks_var is Array and not (blks_var as Array).is_empty():
				b["script_text"] = NarrativeImportModelCls.blocks_to_fountain(blks_var as Array)
			elif not st.is_empty() and (not (blks_var is Array) or (blks_var as Array).is_empty()):
				b["blocks"] = NarrativeExportModelCls.parse_fountain_blocks(st)
			beats_out.append(b)
	model["beats"] = beats_out
	if beats_out.is_empty():
		return _err("No beats found in canonical JSON", "no_beats_in_import")
	return {
		"ok": true,
		"error": "",
		"error_code": "",
		"format": "json",
		"model": model,
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}


## Returns true if `raw` matches the `kgb_narrative_v1` canonical export schema.
static func is_canonical_narrative_dict(raw: Dictionary) -> bool:
	if raw.is_empty():
		return false
	if str(raw.get("format", "")).strip_edges() == "kgb_narrative_v1":
		return raw.get("beats") is Array
	return raw.has("export_schema_version") and raw.get("beats") is Array


static func _err(msg: String, code: String) -> Dictionary:
	return {
		"ok": false,
		"error": msg,
		"error_code": code,
		"format": "json",
		"model": {},
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}
