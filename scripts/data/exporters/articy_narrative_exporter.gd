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
	var proj_tech: String = NarrativeExportModelCls.sanitize_identifier(
		proj_title, "kgb_project"
	)
	var guid: String = NarrativeExportModelCls.make_deterministic_uuid(
		"kgb-articy:%s:%s" % [proj_id, proj_title]
	)
	var ctx: Dictionary = _init_export_context(model, proj_premise)
	_emit_entities(model, ctx)
	_emit_chapters_and_beats(model, ctx)
	var hierarchy: Dictionary = _build_hierarchy_root(proj_tech, ctx)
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
			"TechnicalName": proj_tech,
			"Id": PROJECT_ROOT_ID
		},
		"GlobalVariables": [],
		"ObjectDefinitions": _build_object_definitions(),
		"Packages": [
			{
				"Name": "Main",
				"Description": proj_premise,
				"IsDefaultPackage": true,
				"Models": ctx["models"]
			}
		],
		"Hierarchy": hierarchy
	}
	return JSON.stringify(doc, "\t", true) + "\n"


## Initializes deterministic ID allocator, top-level folders, and Game Bible document.
static func _init_export_context(model: Dictionary, proj_premise: String) -> Dictionary:
	var id_counter: Array[int] = [0x0100]
	var flow_folder_id: String = _alloc_articy_id(id_counter)
	var entities_folder_id: String = _alloc_articy_id(id_counter)
	var bible_doc_id: String = _alloc_articy_id(id_counter)
	var models: Array[Dictionary] = []
	models.append(_build_user_folder(flow_folder_id, "Flow", "Flow"))
	models.append(_build_user_folder(entities_folder_id, "Entities", "Entities"))
	var bible_var: Variant = model.get("bible")
	var bible: Dictionary = bible_var if bible_var is Dictionary else {}
	models.append(_build_bible_document(bible_doc_id, proj_premise, bible))
	var flow_h: Dictionary = _make_hierarchy_node(flow_folder_id, "Flow", "UserFolder")
	var entities_h: Dictionary = _make_hierarchy_node(
		entities_folder_id, "Entities", "UserFolder"
	)
	var bible_h: Dictionary = _make_hierarchy_node(bible_doc_id, "KgbGameBible", "Document")
	return {
		"id_counter": id_counter,
		"flow_folder_id": flow_folder_id,
		"entities_folder_id": entities_folder_id,
		"bible_doc_id": bible_doc_id,
		"flow_h": flow_h,
		"entities_h": entities_h,
		"bible_h": bible_h,
		"models": models,
		"entity_map": {},
		"entity_articy_ids": {},
		"char_cue_map": {},
		"used_tech_names": {}
	}


## Builds the root `Hierarchy` tree for the exported project.
static func _build_hierarchy_root(proj_tech: String, ctx: Dictionary) -> Dictionary:
	var root_h: Dictionary = _make_hierarchy_node(PROJECT_ROOT_ID, proj_tech, "Project")
	var children: Array[Dictionary] = [
		ctx["flow_h"] as Dictionary,
		ctx["entities_h"] as Dictionary,
		ctx["bible_h"] as Dictionary
	]
	root_h["Children"] = children
	return root_h


## Builds a standard `Hierarchy` node dictionary.
static func _make_hierarchy_node(
	obj_id: String,
	tech_name: String,
	obj_type: String
) -> Dictionary:
	return {
		"Id": obj_id,
		"TechnicalName": tech_name,
		"Type": obj_type,
		"Children": [] as Array[Dictionary]
	}


## Builds a standard articy `UserFolder` object.
static func _build_user_folder(
	obj_id: String,
	tech_name: String,
	display_name: String
) -> Dictionary:
	return {
		"Type": "UserFolder",
		"Properties": {
			"TechnicalName": tech_name,
			"Id": obj_id,
			"Parent": PROJECT_ROOT_ID,
			"DisplayName": display_name,
			"Text": ""
		}
	}


## Builds a declared `Document` object carrying Game Bible lore in `Template.KgbBible`.
static func _build_bible_document(
	obj_id: String,
	proj_premise: String,
	bible: Dictionary
) -> Dictionary:
	var ents_var: Variant = bible.get("entities")
	var arch_var: Variant = bible.get("propp_archetypes")
	var links_var: Variant = bible.get("propp_archetype_links")
	return {
		"Type": "Document",
		"Properties": {
			"TechnicalName": "KgbGameBible",
			"Id": obj_id,
			"Parent": PROJECT_ROOT_ID,
			"DisplayName": "Game Bible",
			"Text": proj_premise
		},
		"Template": {
			"KgbBible": {
				"Characters": str(bible.get("characters", "")),
				"World": str(bible.get("world", "")),
				"Items": str(bible.get("items", "")),
				"Enemies": str(bible.get("enemies", "")),
				"Protagonist": str(bible.get("protagonist", "")),
				"GameplayMechanics": str(bible.get("gameplay_mechanics", "")),
				"ToneConstraints": str(bible.get("tone_constraints", "")),
				"StrictUserLore": bool(bible.get("strict_user_lore", true)),
				"Entities": ents_var if ents_var is Array else [],
				"ProppArchetypes": arch_var if arch_var is Dictionary else {},
				"ProppArchetypeLinks": links_var if links_var is Dictionary else {}
			}
		}
	}


## Emits all `Entity` models and registers speaker cue lookups and hierarchy entries.
static func _emit_entities(model: Dictionary, ctx: Dictionary) -> void:
	var id_counter: Array[int] = ctx["id_counter"]
	var entity_map: Dictionary = ctx["entity_map"]
	var entity_articy_ids: Dictionary = ctx["entity_articy_ids"]
	var char_cue_map: Dictionary = ctx["char_cue_map"]
	var used_tech_names: Dictionary = ctx["used_tech_names"]
	var models: Array[Dictionary] = ctx["models"]
	var entities_folder_id: String = str(ctx["entities_folder_id"])
	var entities_children: Array[Dictionary] = (ctx["entities_h"] as Dictionary)["Children"]
	var entities: Array[Dictionary] = NarrativeExportModelCls.get_model_entities(model)
	for ent: Dictionary in entities:
		var eid: String = str(ent.get("id", "")).strip_edges()
		var obj_id: String = _alloc_articy_id(id_counter)
		if not eid.is_empty():
			entity_map[eid] = ent
			entity_articy_ids[eid] = obj_id
		_register_character_cues(ent, obj_id, char_cue_map)
		var ent_obj: Dictionary = _build_entity_object(
			ent, obj_id, entities_folder_id, used_tech_names
		)
		models.append(ent_obj)
		var props: Dictionary = ent_obj["Properties"]
		entities_children.append(_make_hierarchy_node(
			obj_id, str(props["TechnicalName"]), "Entity"
		))


## Emits chapter `FlowFragment`s, beat `Dialogue`s, per-turn `DialogueFragment`s, and `Condition`s.
static func _emit_chapters_and_beats(model: Dictionary, ctx: Dictionary) -> void:
	var id_counter: Array[int] = ctx["id_counter"]
	var models: Array[Dictionary] = ctx["models"]
	var flow_folder_id: String = str(ctx["flow_folder_id"])
	var flow_children: Array[Dictionary] = (ctx["flow_h"] as Dictionary)["Children"]
	var chapters_var: Variant = model.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []

	var ch_info_by_id: Dictionary = {}
	var ch_order: Array[Dictionary] = []
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var obj_id: String = _alloc_articy_id(id_counter)
		var in_pin: String = _alloc_articy_id(id_counter)
		var out_pin: String = _alloc_articy_id(id_counter)
		var ch_obj: Dictionary = _build_chapter_flow_fragment(
			ch, obj_id, flow_folder_id, in_pin, out_pin
		)
		var props: Dictionary = ch_obj["Properties"]
		var ch_h: Dictionary = _make_hierarchy_node(
			obj_id, str(props["TechnicalName"]), "FlowFragment"
		)
		var info: Dictionary = {
			"chapter_id": ch_id,
			"obj_id": obj_id,
			"in_pin": in_pin,
			"out_pin": out_pin,
			"model": ch_obj,
			"hierarchy": ch_h,
			"first_beat_nid": ""
		}
		ch_info_by_id[ch_id] = info
		ch_order.append(info)
		models.append(ch_obj)
		flow_children.append(ch_h)

	var beat_ids_map: Dictionary = {}
	var beat_in_pin_map: Dictionary = {}
	var beat_out_pin_map: Dictionary = {}
	var beat_ch_map: Dictionary = {}
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		var beat: Dictionary = beat_var
		var nid: String = str(beat.get("node_id", ""))
		var ch_id: String = str(beat.get("chapter_id", ""))
		beat_ids_map[nid] = _alloc_articy_id(id_counter)
		beat_in_pin_map[nid] = _alloc_articy_id(id_counter)
		beat_out_pin_map[nid] = _alloc_articy_id(id_counter)
		beat_ch_map[nid] = ch_id
		if ch_info_by_id.has(ch_id):
			var cinfo: Dictionary = ch_info_by_id[ch_id]
			if str(cinfo["first_beat_nid"]).is_empty():
				cinfo["first_beat_nid"] = nid

	# Wire chapter entry pins (InputPins[0] -> first beat or chapter OutputPins[0])
	# and chapter-to-chapter exit pins (OutputPins[0] -> next chapter InputPins[0]).
	for idx: int in range(ch_order.size()):
		var cinfo: Dictionary = ch_order[idx]
		var ch_model: Dictionary = cinfo["model"]
		var ch_props: Dictionary = ch_model["Properties"]
		var in_pins: Array = ch_props["InputPins"]
		var out_pins: Array = ch_props["OutputPins"]
		var first_nid: String = str(cinfo["first_beat_nid"])
		if not first_nid.is_empty() and beat_ids_map.has(first_nid):
			((in_pins[0] as Dictionary)["Connections"] as Array).append({
				"Label": "",
				"Target": str(beat_ids_map[first_nid]),
				"TargetPin": str(beat_in_pin_map[first_nid])
			})
		else:
			((in_pins[0] as Dictionary)["Connections"] as Array).append({
				"Label": "",
				"Target": str(cinfo["obj_id"]),
				"TargetPin": str(cinfo["out_pin"])
			})
		if idx + 1 < ch_order.size():
			var next_info: Dictionary = ch_order[idx + 1]
			((out_pins[0] as Dictionary)["Connections"] as Array).append({
				"Label": "",
				"Target": str(next_info["obj_id"]),
				"TargetPin": str(next_info["in_pin"])
			})

	var flow_maps: Dictionary = {
		"ch_info_by_id": ch_info_by_id,
		"beat_ids_map": beat_ids_map,
		"beat_in_pin_map": beat_in_pin_map,
		"beat_out_pin_map": beat_out_pin_map,
		"beat_ch_map": beat_ch_map
	}
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		_emit_beat_dialogue_and_turns(beat_var as Dictionary, ctx, flow_maps)


## Emits a beat `Dialogue` container, its per-turn `DialogueFragment` chain, and `Condition` nodes.
static func _emit_beat_dialogue_and_turns(
	beat: Dictionary,
	ctx: Dictionary,
	flow_maps: Dictionary
) -> void:
	var id_counter: Array[int] = ctx["id_counter"]
	var models: Array[Dictionary] = ctx["models"]
	var ch_info_by_id: Dictionary = flow_maps["ch_info_by_id"]
	var nid: String = str(beat.get("node_id", ""))
	var dlg_id: String = str((flow_maps["beat_ids_map"] as Dictionary).get(nid, ""))
	var dlg_in_pin: String = str((flow_maps["beat_in_pin_map"] as Dictionary).get(nid, ""))
	var dlg_out_pin: String = str((flow_maps["beat_out_pin_map"] as Dictionary).get(nid, ""))
	var ch_id: String = str(beat.get("chapter_id", ""))
	var has_ch: bool = ch_info_by_id.has(ch_id)
	var parent_id: String = (
		str((ch_info_by_id[ch_id] as Dictionary)["obj_id"])
		if has_ch else str(ctx["flow_folder_id"])
	)
	var parent_children: Array[Dictionary] = (
		((ch_info_by_id[ch_id] as Dictionary)["hierarchy"] as Dictionary)["Children"]
		if has_ch else (ctx["flow_h"] as Dictionary)["Children"]
	)

	var entity_refs: Array[String] = _resolve_beat_entity_refs(
		beat, ctx["entity_map"] as Dictionary, ctx["entity_articy_ids"] as Dictionary
	)
	var turns: Array[Dictionary] = _extract_dialogue_turns(beat)
	var turn_ids: Array[String] = []
	var turn_in_pins: Array[String] = []
	var turn_out_pins: Array[String] = []
	for _t: Dictionary in turns:
		turn_ids.append(_alloc_articy_id(id_counter))
		turn_in_pins.append(_alloc_articy_id(id_counter))
		turn_out_pins.append(_alloc_articy_id(id_counter))

	var dlg_in_conns: Array[Dictionary] = []
	if not turn_ids.is_empty():
		dlg_in_conns.append({
			"Label": "",
			"Target": turn_ids[0],
			"TargetPin": turn_in_pins[0]
		})

	var cond_models: Array[Dictionary] = []
	var cond_hierarchies: Array[Dictionary] = []
	var dlg_out_conns: Array[Dictionary] = _wire_beat_outgoing_links(
		beat, parent_id, ctx, flow_maps, cond_models, cond_hierarchies
	)

	var dlg_obj: Dictionary = _build_beat_dialogue_object(
		beat, dlg_id, parent_id, dlg_in_pin, dlg_out_pin,
		dlg_in_conns, dlg_out_conns, entity_refs
	)
	var dlg_h: Dictionary = _make_hierarchy_node(dlg_id, nid, "Dialogue")
	var dlg_children: Array[Dictionary] = dlg_h["Children"]
	models.append(dlg_obj)
	parent_children.append(dlg_h)

	for t_idx: int in range(turns.size()):
		var turn: Dictionary = turns[t_idx]
		var wiring: Dictionary = {
			"frag_id": turn_ids[t_idx],
			"parent_dlg_id": dlg_id,
			"in_pin_id": turn_in_pins[t_idx],
			"out_pin_id": turn_out_pins[t_idx],
			"next_target_id": turn_ids[t_idx + 1] if t_idx + 1 < turns.size() else dlg_id,
			"next_target_pin": (
				turn_in_pins[t_idx + 1] if t_idx + 1 < turns.size() else dlg_out_pin
			)
		}
		var frag_obj: Dictionary = _build_turn_dialogue_fragment(
			beat, turn, t_idx, wiring, entity_refs, ctx
		)
		var fprops: Dictionary = frag_obj["Properties"]
		models.append(frag_obj)
		dlg_children.append(_make_hierarchy_node(
			turn_ids[t_idx], str(fprops["TechnicalName"]), "DialogueFragment"
		))

	for c_idx: int in range(cond_models.size()):
		models.append(cond_models[c_idx])
		parent_children.append(cond_hierarchies[c_idx])


## Wires a beat's outgoing links, emitting `Condition` nodes for conditional branches.
static func _wire_beat_outgoing_links(
	beat: Dictionary,
	parent_id: String,
	ctx: Dictionary,
	flow_maps: Dictionary,
	cond_models: Array[Dictionary],
	cond_hierarchies: Array[Dictionary]
) -> Array[Dictionary]:
	var id_counter: Array[int] = ctx["id_counter"]
	var ch_info_by_id: Dictionary = flow_maps["ch_info_by_id"]
	var beat_ids_map: Dictionary = flow_maps["beat_ids_map"]
	var beat_in_pin_map: Dictionary = flow_maps["beat_in_pin_map"]
	var beat_ch_map: Dictionary = flow_maps["beat_ch_map"]
	var nid: String = str(beat.get("node_id", ""))
	var beat_uid: String = str(beat.get("beat_uid", ""))
	var src_ch_id: String = str(beat.get("chapter_id", ""))
	var connections: Array[Dictionary] = []
	var links_var: Variant = beat.get("links")
	var cond_idx: int = 0
	if links_var is Array:
		for link_var: Variant in (links_var as Array):
			if not (link_var is Dictionary):
				continue
			var link: Dictionary = link_var
			var target_nid: String = str(link.get("target_node_id", ""))
			if not beat_ids_map.has(target_nid):
				continue
			var is_implicit: bool = bool(link.get("is_implicit", false))
			var target_ch_id: String = str(beat_ch_map.get(target_nid, ""))
			if is_implicit and target_ch_id != src_ch_id:
				continue
			var label: String = str(link.get("label", ""))
			var condition: String = str(link.get("condition", "")).strip_edges()
			var link_lid: String = str(link.get("line_id", "")).strip_edges()
			var target_id: String = str(beat_ids_map[target_nid])
			var target_pin: String = str(beat_in_pin_map[target_nid])
			if condition.is_empty():
				var conn_entry: Dictionary = {
					"Label": label,
					"Target": target_id,
					"TargetPin": target_pin
				}
				if not link_lid.is_empty():
					conn_entry["LocaID"] = link_lid
				connections.append(conn_entry)
			else:
				cond_idx += 1
				var cond_id: String = _alloc_articy_id(id_counter)
				var cond_in: String = _alloc_articy_id(id_counter)
				var cond_true: String = _alloc_articy_id(id_counter)
				var cond_false: String = _alloc_articy_id(id_counter)
				var cond_tech: String = "cond_%s_%d" % [nid, cond_idx]
				var cond_obj: Dictionary = {
					"Type": "Condition",
					"Properties": {
						"TechnicalName": cond_tech,
						"Id": cond_id,
						"Parent": parent_id,
						"Expression": condition,
						"InputPins": [
							{"Id": cond_in, "Owner": cond_id, "Text": "", "Connections": []}
						],
						"OutputPins": [
							{
								"Id": cond_true,
								"Owner": cond_id,
								"Text": "",
								"Connections": [
									{
										"Label": "",
										"Target": target_id,
										"TargetPin": target_pin
									}
								]
							},
							{
								"Id": cond_false,
								"Owner": cond_id,
								"Text": "",
								"Connections": []
							}
						]
					},
					"Template": {
						"KgbCondition": {
							"SourceBeatUid": beat_uid,
							"TargetBeatUid": str(link.get("target_beat_uid", "")),
							"LinkLabel": label
						}
					}
				}
				cond_models.append(cond_obj)
				cond_hierarchies.append(_make_hierarchy_node(cond_id, cond_tech, "Condition"))
				var cond_conn: Dictionary = {
					"Label": label,
					"Target": cond_id,
					"TargetPin": cond_in
				}
				if not link_lid.is_empty():
					cond_conn["LocaID"] = link_lid
				connections.append(cond_conn)
	if connections.is_empty() and ch_info_by_id.has(src_ch_id):
		var cinfo: Dictionary = ch_info_by_id[src_ch_id]
		connections.append({
			"Label": "",
			"Target": str(cinfo["obj_id"]),
			"TargetPin": str(cinfo["out_pin"])
		})
	return connections


## Builds an articy `Entity` object with KGB fields in `Template.KgbEntity`.
static func _build_entity_object(
	ent: Dictionary,
	obj_id: String,
	parent_id: String,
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
			"Parent": parent_id,
			"DisplayName": str(ent.get("display_name", slug)),
			"ExternalId": eid,
			"Text": str(ent.get("summary", ""))
		},
		"Template": {
			"KgbEntity": {
				"EntityType": etype,
				"Role": str(ent.get("role", "")),
				"Aliases": aliases_out,
				"IsProtagonist": bool(ent.get("is_protagonist", false))
			}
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


## Builds an articy `FlowFragment` object representing one chapter with `Template.KgbChapter`.
static func _build_chapter_flow_fragment(
	ch: Dictionary,
	obj_id: String,
	parent_id: String,
	in_pin_id: String,
	out_pin_id: String
) -> Dictionary:
	var ch_id: String = str(ch.get("id", ""))
	var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
	var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
	var tech_name: String = "Ch_%d_%s" % [
		ch_num, NarrativeExportModelCls.sanitize_identifier(ch_id, "ch_%d" % ch_num)
	]
	var propp_var: Variant = ch.get("propp")
	var propp: Dictionary = propp_var if propp_var is Dictionary else {}
	var mods_var: Variant = ch.get("backtracking_mods")
	return {
		"Type": "FlowFragment",
		"Properties": {
			"TechnicalName": tech_name,
			"Id": obj_id,
			"Parent": parent_id,
			"DisplayName": ch_title,
			"Text": str(ch.get("mission", "")),
			"ExternalId": ch_id,
			"InputPins": [
				{"Id": in_pin_id, "Owner": obj_id, "Text": "", "Connections": []}
			],
			"OutputPins": [
				{"Id": out_pin_id, "Owner": obj_id, "Text": "", "Connections": []}
			]
		},
		"Template": {
			"KgbChapter": {
				"ChapterNum": ch_num,
				"FrameworkId": str(ch.get("framework_id", "none")),
				"Subtype": str(ch.get("subtype", "")),
				"CraftLensId": str(ch.get("craft_lens_id", "none")),
				"StoryText": str(ch.get("story_text", "")),
				"BacktrackingMods": mods_var if mods_var is Array else [],
				"Propp": propp,
				"ProppFormula": str(propp.get("formula_string", ""))
			}
		}
	}


## Builds an articy `Dialogue` container representing one beat with `Template.KgbBeat`.
static func _build_beat_dialogue_object(
	beat: Dictionary,
	obj_id: String,
	parent_id: String,
	in_pin_id: String,
	out_pin_id: String,
	in_conns: Array[Dictionary],
	out_conns: Array[Dictionary],
	entity_refs: Array[String]
) -> Dictionary:
	var nid: String = str(beat.get("node_id", ""))
	var synopsis: String = str(beat.get("synopsis", "")).strip_edges()
	var summary_text: String = (
		synopsis if not synopsis.is_empty() else str(beat.get("notes", "")).strip_edges()
	)
	var loca_lines: Array[Dictionary] = _collect_beat_loca_lines(beat)
	var primary_loca_id: String = _resolve_primary_loca_id(loca_lines, beat)
	var kgb_beat: Dictionary = {
		"LocaID": primary_loca_id,
		"Lines": loca_lines,
		"Synopsis": str(beat.get("synopsis", "")),
		"EntityRefs": entity_refs,
		"SeqCode": str(beat.get("seq_code", "")),
		"SeqLabel": str(beat.get("seq_label", "")),
		"ChapterId": str(beat.get("chapter_id", "")),
		"ChapterTitle": str(beat.get("chapter_title", "")),
		"KgbBeatIds": beat.get("beat_ids", []),
		"Tags": beat.get("tags", []),
		"EntityTags": beat.get("entity_tags", {}),
		"EntitySlugs": beat.get("entity_slugs", []),
		"EntityNames": beat.get("entity_names", []),
		"EntityTagLine": str(beat.get("entity_tag_line", ""))
	}
	var fmeta_var: Variant = beat.get("framework_meta")
	if fmeta_var is Dictionary and not (fmeta_var as Dictionary).is_empty():
		kgb_beat["FrameworkMeta"] = fmeta_var
	var ext_conns: Array[Dictionary] = _build_external_connections(beat)
	if not ext_conns.is_empty():
		kgb_beat["ExternalConnections"] = ext_conns
	var dlg_props: Dictionary = {
		"TechnicalName": nid,
		"Id": obj_id,
		"Parent": parent_id,
		"DisplayName": str(beat.get("heading", nid)),
		"Text": summary_text,
		"ExternalId": str(beat.get("beat_uid", "")),
		"InputPins": [
			{"Id": in_pin_id, "Owner": obj_id, "Text": "", "Connections": in_conns}
		],
		"OutputPins": [
			{"Id": out_pin_id, "Owner": obj_id, "Text": "", "Connections": out_conns}
		]
	}
	return {
		"Type": "Dialogue",
		"Properties": dlg_props,
		"Template": {
			"KgbBeat": kgb_beat
		}
	}


## Splits `beat["blocks"]` into per-turn dialogue entries or a single fallback entry.
static func _extract_dialogue_turns(beat: Dictionary) -> Array[Dictionary]:
	var turns: Array[Dictionary] = []
	var blocks_var: Variant = beat.get("blocks")
	if blocks_var is Array:
		var pending_stage: Array[String] = []
		var current_cue: String = ""
		var saw_char_cue: bool = false
		for blk_var: Variant in (blocks_var as Array):
			if not (blk_var is Dictionary):
				continue
			var blk: Dictionary = blk_var
			var btype: String = str(blk.get("type", ""))
			var btext: String = str(blk.get("text", "")).strip_edges()
			if btype == "character":
				current_cue = btext
				saw_char_cue = true
			elif btype == "dialogue":
				var cue: String = str(blk.get("character", "")).strip_edges()
				if cue.is_empty():
					cue = current_cue
				var stage_str: String = "\n".join(pending_stage)
				var can_merge: bool = (
					not turns.is_empty()
					and not saw_char_cue
					and pending_stage.is_empty()
					and str((turns[turns.size() - 1] as Dictionary)["speaker_cue"]) == cue
				)
				if can_merge:
					var prev: Dictionary = turns[turns.size() - 1]
					prev["text"] = "%s\n%s" % [str(prev["text"]), btext]
				else:
					turns.append({
						"speaker_cue": cue,
						"stage_directions": stage_str,
						"text": btext,
						"is_fallback": false
					})
				pending_stage.clear()
				saw_char_cue = false
			elif not btext.is_empty():
				pending_stage.append(btext)
		if not turns.is_empty() and not pending_stage.is_empty():
			var last_turn: Dictionary = turns[turns.size() - 1]
			var existing: String = str(last_turn["stage_directions"])
			var trailing: String = "\n".join(pending_stage)
			last_turn["stage_directions"] = (
				"%s\n%s" % [existing, trailing] if not existing.is_empty() else trailing
			)
	if turns.is_empty():
		var stage_fb: String = str(beat.get("synopsis", "")).strip_edges()
		if stage_fb.is_empty():
			stage_fb = str(beat.get("notes", "")).strip_edges()
		turns.append({
			"speaker_cue": "",
			"stage_directions": stage_fb,
			"text": str(beat.get("script_text", "")),
			"is_fallback": true
		})
	return turns


## Builds one schema-compliant `DialogueFragment` (no `DisplayName`) inside a `Dialogue`.
static func _build_turn_dialogue_fragment(
	beat: Dictionary,
	turn: Dictionary,
	turn_idx: int,
	wiring: Dictionary,
	entity_refs: Array[String],
	ctx: Dictionary
) -> Dictionary:
	var frag_id: String = str(wiring["frag_id"])
	var parent_dlg_id: String = str(wiring["parent_dlg_id"])
	var in_pin_id: String = str(wiring["in_pin_id"])
	var out_pin_id: String = str(wiring["out_pin_id"])
	var next_target_id: String = str(wiring["next_target_id"])
	var next_target_pin: String = str(wiring["next_target_pin"])
	var nid: String = str(beat.get("node_id", ""))
	var beat_uid: String = str(beat.get("beat_uid", ""))
	var cue: String = str(turn.get("speaker_cue", ""))
	var is_fallback: bool = bool(turn.get("is_fallback", false))
	var speaker_id: String = _resolve_turn_speaker(
		beat, cue, is_fallback,
		ctx["entity_map"] as Dictionary,
		ctx["entity_articy_ids"] as Dictionary,
		ctx["char_cue_map"] as Dictionary
	)
	var tech_name: String = "%s_turn_%d" % [nid, turn_idx + 1]
	var ext_id: String = "%s_turn_%d" % [beat_uid, turn_idx + 1]
	var menu_text: String = str(beat.get("title", "")) if turn_idx == 0 else ""
	return {
		"Type": "DialogueFragment",
		"Properties": {
			"TechnicalName": tech_name,
			"Id": frag_id,
			"Parent": parent_dlg_id,
			"MenuText": menu_text,
			"StageDirections": str(turn.get("stage_directions", "")),
			"Text": str(turn.get("text", "")),
			"Speaker": speaker_id,
			"ExternalId": ext_id,
			"InputPins": [
				{"Id": in_pin_id, "Owner": frag_id, "Text": "", "Connections": []}
			],
			"OutputPins": [
				{
					"Id": out_pin_id,
					"Owner": frag_id,
					"Text": "",
					"Connections": [
						{
							"Label": "",
							"Target": next_target_id,
							"TargetPin": next_target_pin
						}
					]
				}
			]
		},
		"Template": {
			"KgbDialogueTurn": {
				"BeatUid": beat_uid,
				"TurnIndex": turn_idx + 1,
				"SpeakerCue": cue,
				"EntityRefs": entity_refs
			}
		}
	}


## Resolves `Speaker` for a turn cue, or sole tagged character entity on non-dialogue fallbacks.
static func _resolve_turn_speaker(
	beat: Dictionary,
	speaker_cue: String,
	is_fallback: bool,
	entity_map: Dictionary,
	entity_articy_ids: Dictionary,
	char_cue_map: Dictionary
) -> String:
	var clean_cue: String = speaker_cue.strip_edges().to_lower()
	if not clean_cue.is_empty():
		var matched: String = _lookup_speaker_cue(clean_cue, char_cue_map)
		return matched if not matched.is_empty() else NULL_OBJECT_ID
	if not is_fallback:
		return NULL_OBJECT_ID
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


## Builds structured external-connection stub records for cross-chapter links outside scope.
static func _build_external_connections(beat: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ext_var: Variant = beat.get("external_links")
	if not (ext_var is Array):
		return out
	for item_var: Variant in (ext_var as Array):
		if not (item_var is Dictionary):
			continue
		var ext_link: Dictionary = item_var
		out.append({
			"Label": str(ext_link.get("label", "")),
			"Target": str(ext_link.get("target", "")),
			"TargetBeatUid": str(ext_link.get("target_beat_uid", "")),
			"TargetNodeId": str(ext_link.get("target_node_id", "")),
			"TargetChapterId": str(ext_link.get("target_chapter_id", ""))
		})
	return out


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


## Looks up a lowercased Fountain speaker cue (exact or without trailing `(V.O.)` extension).
static func _lookup_speaker_cue(cue: String, char_cue_map: Dictionary) -> String:
	return NarrativeExportModelCls.lookup_speaker_cue(cue, char_cue_map)


## Builds `ObjectDefinitions` with declared `Template` and `Feature` property schemas.
static func _build_object_definitions() -> Array[Dictionary]:
	return [
		{"Type": "UserFolder", "Class": "UserFolder"},
		_make_template_def("Document", "KgbBibleTemplate", "KGB Game Bible", "KgbBible", [
			{"Property": "Characters", "Type": "string"},
			{"Property": "World", "Type": "string"},
			{"Property": "Items", "Type": "string"},
			{"Property": "Enemies", "Type": "string"},
			{"Property": "Protagonist", "Type": "string"},
			{"Property": "GameplayMechanics", "Type": "string"},
			{"Property": "ToneConstraints", "Type": "string"},
			{"Property": "StrictUserLore", "Type": "boolean"},
			{"Property": "Entities", "Type": "array"},
			{"Property": "ProppArchetypes", "Type": "object"},
			{"Property": "ProppArchetypeLinks", "Type": "object"}
		]),
		_make_template_def("Entity", "KgbEntityTemplate", "KGB Entity", "KgbEntity", [
			{"Property": "EntityType", "Type": "string"},
			{"Property": "Role", "Type": "string"},
			{"Property": "Aliases", "Type": "array"},
			{"Property": "IsProtagonist", "Type": "boolean"}
		]),
		_make_template_def("FlowFragment", "KgbChapterTemplate", "KGB Chapter", "KgbChapter", [
			{"Property": "ChapterNum", "Type": "integer"},
			{"Property": "FrameworkId", "Type": "string"},
			{"Property": "Subtype", "Type": "string"},
			{"Property": "CraftLensId", "Type": "string"},
			{"Property": "StoryText", "Type": "string"},
			{"Property": "BacktrackingMods", "Type": "array"},
			{"Property": "Propp", "Type": "object"},
			{"Property": "ProppFormula", "Type": "string"}
		]),
		_make_template_def("Dialogue", "KgbBeatTemplate", "KGB Beat", "KgbBeat", [
			{"Property": "LocaID", "Type": "string"},
			{"Property": "Lines", "Type": "array"},
			{"Property": "Synopsis", "Type": "string"},
			{"Property": "EntityRefs", "Type": "array"},
			{"Property": "SeqCode", "Type": "string"},
			{"Property": "SeqLabel", "Type": "string"},
			{"Property": "ChapterId", "Type": "string"},
			{"Property": "ChapterTitle", "Type": "string"},
			{"Property": "KgbBeatIds", "Type": "array"},
			{"Property": "Tags", "Type": "array"},
			{"Property": "EntityTags", "Type": "object"},
			{"Property": "EntitySlugs", "Type": "array"},
			{"Property": "EntityNames", "Type": "array"},
			{"Property": "EntityTagLine", "Type": "string"},
			{"Property": "FrameworkMeta", "Type": "object"},
			{"Property": "ExternalConnections", "Type": "array"}
		]),
		_make_template_def(
			"DialogueFragment", "KgbDialogueTurnTemplate", "KGB Dialogue Turn",
			"KgbDialogueTurn", [
				{"Property": "BeatUid", "Type": "string"},
				{"Property": "TurnIndex", "Type": "integer"},
				{"Property": "SpeakerCue", "Type": "string"},
				{"Property": "EntityRefs", "Type": "array"}
			]
		),
		_make_template_def("Condition", "KgbConditionTemplate", "KGB Condition", "KgbCondition", [
			{"Property": "SourceBeatUid", "Type": "string"},
			{"Property": "TargetBeatUid", "Type": "string"},
			{"Property": "LinkLabel", "Type": "string"}
		])
	]


## Helper to construct an `ObjectDefinitions` entry with a single declared `Template` feature.
static func _make_template_def(
	base_class: String,
	tpl_tech: String,
	tpl_display: String,
	feat_tech: String,
	props: Array[Dictionary]
) -> Dictionary:
	return {
		"Type": base_class,
		"Class": base_class,
		"Template": {
			"TechnicalName": tpl_tech,
			"DisplayName": tpl_display,
			"Features": [
				{
					"TechnicalName": feat_tech,
					"DisplayName": tpl_display,
					"Properties": props
				}
			]
		}
	}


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
