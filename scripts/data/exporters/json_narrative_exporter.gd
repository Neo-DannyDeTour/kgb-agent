## Canonical structured JSON exporter for custom game-engine narrative loaders.
class_name JsonNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")


## Exports a project (or single chapter) to deterministic canonical JSON text.
static func export_project(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var model: Dictionary = NarrativeExportModelCls.build(project, chapter_filter_id, lang)
	return export_model(model)


## Serializes an already-built canonical model dictionary to deterministic formatted JSON.
static func export_model(model: Dictionary) -> String:
	return JSON.stringify(model, "\t", true) + "\n"
