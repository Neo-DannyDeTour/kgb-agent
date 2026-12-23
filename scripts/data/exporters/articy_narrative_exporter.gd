## articy:draft-compatible technical JSON (.articy.json) narrative exporter.
class_name ArticyNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

## Root project object ID in articy hexadecimal ID format.
const PROJECT_ROOT_ID: String = "0x0100000000000001"


## Exports a project (or single chapter) to deterministic articy:draft-compatible JSON.
static func export_project(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var model: Dictionary = NarrativeExportModelCls.build(project, chapter_filter_id, lang)
	return export_model(model)


## Emits deterministic articy:draft technical JSON from a canonical `NarrativeExportModel`.
static func export_model(model: Dictionary) -> String:
	var proj_var: Variant = model.get("project")
	var proj: Dictionary = proj_var if proj_var is Dictionary else {}
	var proj_id: String = str(proj.get("id", "kgb_project"))
	var proj_title: String = str(proj.get("title", "Untitled Project")).strip_edges()
	var proj_premise: String = str(proj.get("premise", "")).strip_edges()
	var guid: String = NarrativeExportModelCls.make_deterministic_uuid(
		"kgb-articy:%s:%s" % [proj_id, proj_title]
	)
	var id_counter: Array[int] = [0x0100]
	var chapter_ids: Dictionary = {}
	var beat_ids_map: Dictionary = {}
	var beat_in_pin_map: Dictionary = {}
	var beat_out_pin_map: Dictionary = {}
	var models: Array[Dictionary] = []
	var chapters_var: Variant = model.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var obj_id: String = _alloc_articy_id(id_counter)
		chapter_ids[ch_id] = obj_id
		models.append(_build_chapter_flow_fragment(ch, obj_id, id_counter))
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		var beat: Dictionary = beat_var
		var nid: String = str(beat.get("node_id", ""))
		beat_ids_map[nid] = _alloc_articy_id(id_counter)
		beat_in_pin_map[nid] = _alloc_articy_id(id_counter)
		beat_out_pin_map[nid] = _alloc_articy_id(id_counter)
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		var beat: Dictionary = beat_var
		models.append(_build_beat_dialogue_fragment(
			beat, chapter_ids, beat_ids_map, beat_in_pin_map, beat_out_pin_map
		))
	var doc: Dictionary = {
		"Settings": {
			"set_Localization": false,
			"set_TextFormatter": "None",
			"ExportVersion": "1.0",
			"SourceTool": "KGB Agent",
			"SourceSchemaVersion": int(model.get("schema_version", 2))
		},
		"Project": {
			"Name": proj_title,
			"DetailName": proj_premise,
			"Guid": guid,
			"TechnicalName": NarrativeExportModelCls.sanitize_identifier(
				proj_title, "kgb_project"
			),
			"Id": PROJECT_ROOT_ID,
			"Bible": model.get("bible", {})
		},
		"GlobalVariables": [],
		"ObjectDefinitions": [
			{"Type": "FlowFragment", "Class": "FlowFragment"},
			{"Type": "DialogueFragment", "Class": "DialogueFragment"}
		],
		"Packages": [
			{
				"Name": "Main",
				"Description": proj_premise,
				"IsDefaultPackage": true,
				"Models": models
			}
		]
	}
	return JSON.stringify(doc, "\t", true) + "\n"


## Builds an articy `FlowFragment` object representing one chapter.
static func _build_chapter_flow_fragment(
	ch: Dictionary,
	obj_id: String,
	id_counter: Array[int]
) -> Dictionary:
	var ch_id: String = str(ch.get("id", ""))
	var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
	var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
	var tech_name: String = "Ch_%d_%s" % [
		ch_num, NarrativeExportModelCls.sanitize_identifier(ch_id, "ch_%d" % ch_num)
	]
	var in_pin_id: String = _alloc_articy_id(id_counter)
	var out_pin_id: String = _alloc_articy_id(id_counter)
	var propp_var: Variant = ch.get("propp")
	var propp: Dictionary = propp_var if propp_var is Dictionary else {}
	return {
		"Type": "FlowFragment",
		"Properties": {
			"TechnicalName": tech_name,
			"Id": obj_id,
			"Parent": PROJECT_ROOT_ID,
			"DisplayName": ch_title,
			"Text": str(ch.get("mission", "")),
			"ExternalId": ch_id,
			"ChapterNum": ch_num,
			"FrameworkId": str(ch.get("framework_id", "none")),
			"Subtype": str(ch.get("subtype", "")),
			"CraftLensId": str(ch.get("craft_lens_id", "none")),
			"StoryText": str(ch.get("story_text", "")),
			"BacktrackingMods": ch.get("backtracking_mods", []),
			"Propp": propp,
			"ProppFormula": str(propp.get("formula_string", "")),
			"InputPins": [
				{"Id": in_pin_id, "Owner": obj_id, "Text": "", "Connections": []}
			],
			"OutputPins": [
				{"Id": out_pin_id, "Owner": obj_id, "Text": "", "Connections": []}
			]
		}
	}


## Builds an articy `DialogueFragment` object representing one beat and its outgoing connections.
static func _build_beat_dialogue_fragment(
	beat: Dictionary,
	chapter_ids: Dictionary,
	beat_ids_map: Dictionary,
	beat_in_pin_map: Dictionary,
	beat_out_pin_map: Dictionary
) -> Dictionary:
	var nid: String = str(beat.get("node_id", ""))
	var obj_id: String = str(beat_ids_map.get(nid, PROJECT_ROOT_ID))
	var in_pin_id: String = str(beat_in_pin_map.get(nid, obj_id))
	var out_pin_id: String = str(beat_out_pin_map.get(nid, obj_id))
	var ch_id: String = str(beat.get("chapter_id", ""))
	var parent_id: String = str(chapter_ids.get(ch_id, PROJECT_ROOT_ID))
	var connections: Array[Dictionary] = []
	var links_var: Variant = beat.get("links")
	if links_var is Array:
		for link_var: Variant in (links_var as Array):
			if not (link_var is Dictionary):
				continue
			var link: Dictionary = link_var
			var target_nid: String = str(link.get("target_node_id", ""))
			if not beat_ids_map.has(target_nid):
				continue
			connections.append({
				"Label": str(link.get("label", "")),
				"Target": str(beat_ids_map.get(target_nid, "")),
				"TargetPin": str(beat_in_pin_map.get(target_nid, ""))
			})
	return {
		"Type": "DialogueFragment",
		"Properties": {
			"TechnicalName": nid,
			"Id": obj_id,
			"Parent": parent_id,
			"DisplayName": str(beat.get("heading", nid)),
			"MenuText": str(beat.get("title", "")),
			"StageDirections": str(beat.get("notes", "")),
			"Text": str(beat.get("script_text", "")),
			"ExternalId": str(beat.get("beat_uid", "")),
			"SeqCode": str(beat.get("seq_code", "")),
			"SeqLabel": str(beat.get("seq_label", "")),
			"ChapterId": ch_id,
			"ChapterTitle": str(beat.get("chapter_title", "")),
			"KgbBeatIds": beat.get("beat_ids", []),
			"Tags": beat.get("tags", []),
			"EntityTags": beat.get("entity_tags", {}),
			"EntitySlugs": beat.get("entity_slugs", []),
			"EntityNames": beat.get("entity_names", []),
			"EntityTagLine": str(beat.get("entity_tag_line", "")),
			"InputPins": [
				{"Id": in_pin_id, "Owner": obj_id, "Text": "", "Connections": []}
			],
			"OutputPins": [
				{"Id": out_pin_id, "Owner": obj_id, "Text": "", "Connections": connections}
			]
		}
	}


## Allocates the next deterministic articy hexadecimal object ID string.
static func _alloc_articy_id(counter: Array[int]) -> String:
	var val: int = counter[0]
	counter[0] = val + 1
	return "0x010000000000%04X" % val
