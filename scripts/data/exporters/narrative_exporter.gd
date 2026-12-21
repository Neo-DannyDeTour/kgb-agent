## Unified facade and format registry for pluggable game-engine narrative exporters.
class_name NarrativeExporter
extends RefCounted

## Format identifiers supported by the engine export menu.
const FMT_JSON: String = "json"
const FMT_INK: String = "ink"
const FMT_YARN: String = "yarn"
const FMT_TWEE: String = "twee"
const FMT_ARTICY: String = "articy"

## Preloaded format emitter classes.
const JsonExporterCls = preload("res://scripts/data/exporters/json_narrative_exporter.gd")
const InkExporterCls = preload("res://scripts/data/exporters/ink_narrative_exporter.gd")
const YarnExporterCls = preload("res://scripts/data/exporters/yarn_narrative_exporter.gd")
const TweeExporterCls = preload("res://scripts/data/exporters/twee_narrative_exporter.gd")
const ArticyExporterCls = preload("res://scripts/data/exporters/articy_narrative_exporter.gd")


## Returns ordered format descriptors for populating Engine Export menus.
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


## Returns the file extension (without leading dot) for a given format ID.
static func get_format_extension(fmt_id: String) -> String:
	for spec: Dictionary in get_format_specs():
		if str(spec.get("id", "")) == fmt_id:
			return str(spec.get("ext", "txt"))
	return "txt"


## Returns true if `fmt_id` matches one of the five engine export formats.
static func is_supported_format(fmt_id: String) -> bool:
	for spec: Dictionary in get_format_specs():
		if str(spec.get("id", "")) == fmt_id:
			return true
	return false


## Returns the format ID at menu `index`, or empty string if out of range.
static func get_format_id_by_index(index: int) -> String:
	var specs: Array[Dictionary] = get_format_specs()
	if index < 0 or index >= specs.size():
		return ""
	return str(specs[index].get("id", ""))


## Populates a `PopupMenu` with localized engine export format entries.
static func populate_export_popup(popup: PopupMenu, lang: String = "en") -> void:
	popup.clear()
	var is_ru: bool = (lang == "ru")
	var specs: Array[Dictionary] = get_format_specs()
	for idx: int in range(specs.size()):
		var spec: Dictionary = specs[idx]
		var lbl: String = str(spec.get("label_ru" if is_ru else "label_en", ""))
		popup.add_item(lbl, idx)


## Dispatches export of `project` (optionally filtered to one chapter) to the requested format.
static func export_project(
	fmt_id: String,
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	match fmt_id:
		FMT_JSON:
			return JsonExporterCls.export_project(project, chapter_filter_id, lang)
		FMT_INK:
			return InkExporterCls.export_project(project, chapter_filter_id, lang)
		FMT_YARN:
			return YarnExporterCls.export_project(project, chapter_filter_id, lang)
		FMT_TWEE:
			return TweeExporterCls.export_project(project, chapter_filter_id, lang)
		FMT_ARTICY:
			return ArticyExporterCls.export_project(project, chapter_filter_id, lang)
		_:
			return ""
