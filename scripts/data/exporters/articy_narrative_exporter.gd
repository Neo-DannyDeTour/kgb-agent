## articy:draft-compatible technical JSON (.articy.json) narrative exporter.
class_name ArticyNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

## Root project object ID in articy hexadecimal ID format.
const PROJECT_ROOT_ID: String = "0x0100000000000001"

## Null object reference ID in articy hexadecimal ID format.
const NULL_OBJECT_ID: String = "0x0000000000000000"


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
	var entity_map: Dictionary = {}
	var entity_articy_ids: Dictionary = {}
	var char_cue_map: Dictionary = {}
	var used_tech_names: Dictionary = {}
	var chapter_ids: Dictionary = {}
	var beat_ids_map: Dictionary = {}
	var beat_in_pin_map: Dictionary = {}
	var beat_out_pin_map: Dictionary = {}
	var models: Array[Dictionary] = []
	var entities: Array[Dictionary] = NarrativeExportModelCls.get_model_entities(model)
	var chapters_var: Variant = model.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	for ent: Dictionary in entities:
		var eid: String = str(ent.get("id", "")).strip_edges()
		var obj_id: String = _alloc_articy_id(id_counter)
		if not eid.is_empty():
			entity_map[eid] = ent
			entity_articy_ids[eid] = obj_id
		_register_character_cues(ent, obj_id, char_cue_map)
		models.append(_build_entity_object(ent, obj_id, used_tech_names))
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
			beat, chapter_ids, beat_ids_map, beat_in_pin_map, beat_out_pin_map,
			entity_map, entity_articy_ids, char_cue_map
		))
	var doc: Dictionary = {
		"Settings": {
			"set_Localization": true,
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
			{"Type": "Entity", "Class": "Entity"},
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


## Builds an articy `Entity` object representing one Game Bible entity.
static func _build_entity_object(
	ent: Dictionary,
	obj_id: String,
	used_tech_names: Dictionary
) -> Dictionary:
	var eid: String = str(ent.get("id", "")).strip_edges()
	var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
	var slug: String = str(ent.get("slug", "")).strip_edges()
	var base_tech: String = "Ent_%s_%s" % [
		NarrativeExportModelCls.sanitize_identifier(etype, "entity"),
		NarrativeExportModelCls.sanitize_identifier(slug, eid if not eid.is_empty() else "ent")
	]
	var tech_name: String = base_tech
	var suffix: int = 2
	while used_tech_names.has(tech_name):
		tech_name = "%s_%d" % [base_tech, suffix]
		suffix += 1
	used_tech_names[tech_name] = true
	var aliases_out: Array[String] = []
	var aliases_var: Variant = ent.get("aliases")
	if aliases_var is Array:
		for al_var: Variant in (aliases_var as Array):
			var al: String = str(al_var).strip_edges()
			if not al.is_empty():
				aliases_out.append(al)
	return {
		"Type": "Entity",
		"Properties": {
			"TechnicalName": tech_name,
			"Id": obj_id,
			"Parent": PROJECT_ROOT_ID,
			"DisplayName": str(ent.get("display_name", slug)),
			"ExternalId": eid,
			"EntityType": etype,
			"Role": str(ent.get("role", "")),
			"Aliases": aliases_out,
			"IsProtagonist": bool(ent.get("is_protagonist", false)),
			"Text": str(ent.get("summary", ""))
		}
	}


## Registers case-insensitive speaker cue keys (display name, slug, aliases) for character entities.
static func _register_character_cues(
	ent: Dictionary,
	obj_id: String,
	char_cue_map: Dictionary
) -> void:
	if str(ent.get("type", "")).strip_edges().to_lower() != "character":
		return
	var keys: Array[String] = [
		str(ent.get("display_name", "")).strip_edges().to_lower(),
		str(ent.get("slug", "")).strip_edges().to_lower()
	]
	var aliases_var: Variant = ent.get("aliases")
	if aliases_var is Array:
		for al_var: Variant in (aliases_var as Array):
			keys.append(str(al_var).strip_edges().to_lower())
	for key: String in keys:
		if not key.is_empty() and not char_cue_map.has(key):
			char_cue_map[key] = obj_id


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
	beat_out_pin_map: Dictionary,
	entity_map: Dictionary = {},
	entity_articy_ids: Dictionary = {},
	char_cue_map: Dictionary = {}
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
			var conn: Dictionary = {
				"Label": str(link.get("label", "")),
				"Target": str(beat_ids_map.get(target_nid, "")),
				"TargetPin": str(beat_in_pin_map.get(target_nid, ""))
			}
			var link_lid: String = str(link.get("line_id", "")).strip_edges()
			if not link_lid.is_empty():
				conn["LocaID"] = link_lid
			connections.append(conn)
	var entity_refs: Array[String] = _resolve_beat_entity_refs(
		beat, entity_map, entity_articy_ids
	)
	var speaker_id: String = _resolve_beat_speaker(
		beat, entity_map, entity_articy_ids, char_cue_map
	)
	var stage_directions: String = str(beat.get("synopsis", "")).strip_edges()
	if stage_directions.is_empty():
		stage_directions = str(beat.get("notes", "")).strip_edges()
	var loca_lines: Array[Dictionary] = _collect_beat_loca_lines(beat)
	var primary_loca_id: String = _resolve_primary_loca_id(loca_lines, beat)
	var props: Dictionary = {
		"TechnicalName": nid,
		"Id": obj_id,
		"Parent": parent_id,
		"LocaID": primary_loca_id,
		"Lines": loca_lines,
		"DisplayName": str(beat.get("heading", nid)),
		"MenuText": str(beat.get("title", "")),
		"StageDirections": stage_directions,
		"Synopsis": str(beat.get("synopsis", "")),
		"Text": str(beat.get("script_text", "")),
		"Speaker": speaker_id,
		"EntityRefs": entity_refs,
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
	var fmeta_var: Variant = beat.get("framework_meta")
	if fmeta_var is Dictionary and not (fmeta_var as Dictionary).is_empty():
		props["FrameworkMeta"] = fmeta_var
	return {
		"Type": "DialogueFragment",
		"Properties": props
	}


## Resolves tagged entities on `beat` into deduplicated articy hexadecimal IDs.
static func _resolve_beat_entity_refs(
	beat: Dictionary,
	entity_map: Dictionary,
	entity_articy_ids: Dictionary
) -> Array[String]:
	var refs: Array[String] = []
	for ent: Dictionary in NarrativeExportModelCls.resolve_beat_entities(beat, entity_map):
		var eid: String = str(ent.get("id", "")).strip_edges()
		if entity_articy_ids.has(eid):
			var aid: String = str(entity_articy_ids.get(eid, ""))
			if not aid.is_empty() and not refs.has(aid):
				refs.append(aid)
	return refs


## Resolves `Speaker` from the first dialogue block cue, or sole tagged character entity fallback.
static func _resolve_beat_speaker(
	beat: Dictionary,
	entity_map: Dictionary,
	entity_articy_ids: Dictionary,
	char_cue_map: Dictionary
) -> String:
	var blocks_var: Variant = beat.get("blocks")
	if blocks_var is Array:
		for blk_var: Variant in (blocks_var as Array):
			if not (blk_var is Dictionary):
				continue
			var blk: Dictionary = blk_var
			if str(blk.get("type", "")) != "dialogue":
				continue
			var cue: String = str(blk.get("character", "")).strip_edges().to_lower()
			var matched: String = _lookup_speaker_cue(cue, char_cue_map)
			if not matched.is_empty():
				return matched
			break
	var tagged_chars: Array[String] = []
	for ent: Dictionary in NarrativeExportModelCls.resolve_beat_entities(beat, entity_map):
		if str(ent.get("type", "")).strip_edges().to_lower() != "character":
			continue
		var eid: String = str(ent.get("id", "")).strip_edges()
		if entity_articy_ids.has(eid):
			var aid: String = str(entity_articy_ids.get(eid, ""))
			if not aid.is_empty() and not tagged_chars.has(aid):
				tagged_chars.append(aid)
	if tagged_chars.size() == 1:
		return tagged_chars[0]
	return NULL_OBJECT_ID


## Looks up a lowercased Fountain speaker cue (exact or without trailing `(V.O.)` extension).
static func _lookup_speaker_cue(cue: String, char_cue_map: Dictionary) -> String:
	if cue.is_empty():
		return ""
	if char_cue_map.has(cue):
		return str(char_cue_map.get(cue, ""))
	var paren_idx: int = cue.find("(")
	if paren_idx > 0 and cue.ends_with(")"):
		var base_cue: String = cue.substr(0, paren_idx).strip_edges()
		if char_cue_map.has(base_cue):
			return str(char_cue_map.get(base_cue, ""))
	return ""


## Collects per-line localization records for a beat's localizable blocks.
static func _collect_beat_loca_lines(beat: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var blocks_var: Variant = beat.get("blocks")
	if not (blocks_var is Array):
		return out
	for blk_var: Variant in (blocks_var as Array):
		if not (blk_var is Dictionary):
			continue
		var blk: Dictionary = blk_var
		var lid: String = str(blk.get("line_id", "")).strip_edges()
		if lid.is_empty():
			continue
		out.append({
			"LocaID": lid,
			"BlockType": str(blk.get("type", "action")),
			"Character": str(blk.get("character", "")).strip_edges(),
			"Parenthetical": str(blk.get("parenthetical", "")).strip_edges(),
			"Text": str(blk.get("text", "")).strip_edges()
		})
	return out


## Resolves the primary non-empty LocaID for a DialogueFragment from its blocks or links.
static func _resolve_primary_loca_id(
	loca_lines: Array[Dictionary],
	beat: Dictionary
) -> String:
	if not loca_lines.is_empty():
		return str(loca_lines[0].get("LocaID", ""))
	var links_var: Variant = beat.get("links")
	if links_var is Array:
		for link_var: Variant in (links_var as Array):
			if link_var is Dictionary:
				var lid: String = str((link_var as Dictionary).get("line_id", "")).strip_edges()
				if not lid.is_empty():
					return lid
	return ""


## Allocates the next deterministic articy hexadecimal object ID string.
static func _alloc_articy_id(counter: Array[int]) -> String:
	var val: int = counter[0]
	counter[0] = val + 1
	return "0x010000000000%04X" % val
