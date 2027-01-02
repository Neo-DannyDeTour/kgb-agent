## Headless automated test suite for NarrativeExportModel and all 5 game-engine exporters.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const InkExporterCls = preload("res://scripts/data/exporters/ink_narrative_exporter.gd")
const YarnExporterCls = preload("res://scripts/data/exporters/yarn_narrative_exporter.gd")
const TweeExporterCls = preload("res://scripts/data/exporters/twee_narrative_exporter.gd")
const ArticyExporterCls = preload("res://scripts/data/exporters/articy_narrative_exporter.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("=== Narrative Engine Exporters Test Suite ===")
	_run_all_tests()
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	_check(ProjectSchemaCls.SCHEMA_VERSION == 2, "ProjectSchema.SCHEMA_VERSION remains 2")
	var proj: Dictionary = _build_fixture_project()
	_test_canonical_model(proj)
	_test_json_exporter(proj)
	_test_ink_exporter(proj)
	_test_yarn_exporter(proj)
	_test_twee_exporter(proj)
	_test_articy_exporter(proj)
	_test_determinism_and_unicode(proj)
	_test_chapter_scope_filtering(proj)
	_test_empty_project_and_beats()
	_test_legacy_project_compatibility()
	_test_structured_entities_suite(proj)
	_test_propp_archetype_links_and_framework_meta()
	_test_twee_propp_symbol_tags()
	_test_synopsis_export_mapping()
	_test_exporter_syntax_hardening_and_cyrillic_tags()
	_test_conditions_cyclic_choices_and_edge_escaping()
	_test_existing_exports_regression(proj)
	_test_export_diagnostics_and_stubs()
	await _test_ui_integration(proj)
	await _test_async_diagnostics_and_validation_dialogs(proj)
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _build_fixture_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_export_proj",
		"Bella Tunnel Vision",
		"Chapter 1 - Metro",
		3, 3, 4,
		"Escape the flooded subterranean station."
	)
	var bible: Dictionary = proj["bible"]
	bible["characters"] = "Bella, Orlov"
	bible["world"] = "Submerged Soviet metro"
	bible["items"] = "Silver Revolver, Brass Key"
	bible["enemies"] = "Tunnel Stalkers"
	bible["protagonist"] = "Bella Bittersweet"
	bible["gameplay_mechanics"] = "Stealth oxygen gauge & flood-valve puzzles"
	bible["tone_constraints"] = "Noir industrial tension"
	bible["propp_archetypes"] = {
		"hero": "Bella Bittersweet",
		"villain": "Tunnel Stalker Alpha",
		"donor": "Orlov (Chief Engineer)",
		"helper": "Brass Master Key",
		"princess": "Surface Evacuation",
		"dispatcher": "Station Distress Beacon",
		"false_hero": "Inspector Voronov"
	}
	bible["entities"] = [
		{
			"id": "ent_1",
			"slug": "bella_bittersweet",
			"type": "character",
			"display_name": "Белла Bittersweet",
			"role": "Protagonist [Lead]",
			"aliases": ["BELLA", "Agent B"],
			"summary": "Diver navigating flooded tunnels // stealth #1",
			"is_protagonist": true
		},
		{
			"id": "ent_2",
			"slug": "metro_platform",
			"type": "location",
			"display_name": "Metro Platform #4",
			"role": "Hub",
			"aliases": ["Platform"],
			"summary": "Submerged station --- sodium lamps",
			"is_protagonist": false
		},
		{
			"id": "ent_3",
			"slug": "silver_revolver",
			"type": "item",
			"display_name": "Silver Revolver",
			"role": "Key Weapon",
			"aliases": ["Revolver"],
			"summary": "Six-shot relic :: engraved",
			"is_protagonist": false
		},
		{
			"id": "ent_4",
			"slug": "tunnel_stalker",
			"type": "enemy",
			"display_name": "Tunnel Stalker",
			"role": "Apex Predator",
			"aliases": ["Stalker"],
			"summary": "Hunts by vibration === silent footsteps",
			"is_protagonist": false
		}
	]
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Floodgate", 3, 3, 4, "Drain the lock", "ch_2"
	)
	var chs: Array = proj["chapters"]
	chs.append(ch2)
	var ch1: Dictionary = chs[0]
	ch1["craft_lens_id"] = "shklovsky_defamiliarization"
	ch1["story_text"] = (
		"Глава 1: Погружение в метро.\n"
		+ "Reserved tokens test: #tag // comment --- === :: [bracket]"
	)
	ch1["backtracking_mods"] = [
		"Raise water level #flood",
		"Add stalker patrol // night"
	]
	ch1["propp"] = {
		"formula_string": "α β^1 A^1 ↑ H^1-I^1",
		"moves": [
			{
				"index": 1,
				"label": "Move 1: Descent",
				"tokens": [
					{
						"raw": "A^1",
						"symbol": "A",
						"name": "Villainy",
						"subtype_desc": "Flood sabotage",
						"beats": [1, 4],
						"move_index": 1,
						"move_label": "Move 1: Descent",
						"repeat": 1
					}
				]
			}
		],
		"tokens": [
			{
				"raw": "A^1",
				"symbol": "A",
				"name": "Villainy",
				"subtype_desc": "Flood sabotage",
				"beats": [1, 4],
				"move_index": 1,
				"move_label": "Move 1: Descent",
				"repeat": 1
			}
		]
	}
	ch2["craft_lens_id"] = "campbell_threshold"
	ch2["story_text"] = "Second chapter treatment — floodgate breach."
	ch2["backtracking_mods"] = ["Seal north bulkhead"]
	ch2["propp"] = {
		"formula_string": "K^1 ↓ Pr^1-Rs^1",
		"moves": [],
		"tokens": [
			{
				"raw": "K^1",
				"symbol": "K",
				"name": "Liquidation",
				"subtype_desc": "Drain lock",
				"beats": [15],
				"move_index": 1,
				"move_label": "Move 1",
				"repeat": 1
			}
		]
	}
	var ch1_mat: Dictionary = ch1["matrix"]
	var ch1_cells: Dictionary = ch1_mat["cells"]
	ch1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Заголовок сцены",
		"beat_ids": [1, 4],
		"tags": ["stealth", "intro"],
		"entity_tags": {
			"character_ids": ["ent_1"],
			"location_ids": ["ent_2"],
			"item_ids": ["ent_3"],
			"enemy_ids": []
		},
		"notes": "",
		"locked": false
	}
	ch1_cells["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Заголовок сцены",
		"beat_ids": [12],
		"links": [
			{"target": "b_3", "label": "Force the hatch"},
			{"target": "ch_2::b_4", "label": "Take the service shaft"}
		],
		"notes": "",
		"locked": true
	}
	ch1_cells["a0_r0_c2"] = {
		"beat_uid": "b_3",
		"seq_code": "0120",
		"custom_title": "Empty Beat",
		"beat_ids": [7],
		"notes": "",
		"locked": false
	}
	var ch2_mat: Dictionary = ch2["matrix"]
	var ch2_cells: Dictionary = ch2_mat["cells"]
	ch2_cells["a0_r0_c0"] = {
		"beat_uid": "b_4",
		"seq_code": "0200",
		"custom_title": "Sluice Gate",
		"beat_ids": [15],
		"entity_tags": {
			"character_ids": [],
			"location_ids": [],
			"item_ids": [],
			"enemy_ids": ["ent_4"]
		},
		"notes": "Floodwater rises.",
		"locked": false
	}
	var scr: Dictionary = proj["script"]
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_1"] = (
		"INT. METRO PLATFORM - NIGHT\n\n"
		+ "Flickering sodium lamps hum overhead.\n\n"
		+ "BELLA\n(whispering)\nStay low. Listen for the rails.\n\n"
		+ "ORLOV\nValve room is ahead."
	)
	bs["ch_1::b_2"] = "A rusted hatch blocks the corridor."
	return ProjectSchemaCls.normalize_project(proj)


func _test_canonical_model(proj: Dictionary) -> void:
	var model: Dictionary = NarrativeExportModelCls.build(proj, "", "en")
	_check(int(model.get("schema_version", 0)) == 2, "Model preserves schema_version == 2")
	var chapters: Array = model.get("chapters", [])
	var beats: Array = model.get("beats", [])
	_check(chapters.size() == 2 and beats.size() == 4, "Model collects 2 chapters and 4 beats")
	var bible: Dictionary = model.get("bible", {})
	var bible_ents: Array = bible.get("entities", [])
	var bible_arch: Dictionary = bible.get("propp_archetypes", {})
	_check(
		str(bible.get("characters", "")).contains("Bella")
		and str(bible.get("items", "")).contains("Silver Revolver")
		and str(bible.get("gameplay_mechanics", "")).contains("Stealth oxygen")
		and bible_ents.size() == 4
		and str(bible_arch.get("hero", "")) == "Bella Bittersweet",
		"Model preserves Game Bible v2 fields (prose, gameplay_mechanics, entities, propp_archetypes)"
	)
	var ch0: Dictionary = chapters[0]
	var ch0_propp: Dictionary = ch0.get("propp", {})
	var ch0_mods: Array = ch0.get("backtracking_mods", [])
	_check(
		str(ch0.get("craft_lens_id", "")) == "shklovsky_defamiliarization"
		and str(ch0.get("story_text", "")).contains("Погружение в метро")
		and ch0_mods.size() == 2
		and str(ch0_propp.get("formula_string", "")) == "α β^1 A^1 ↑ H^1-I^1"
		and (ch0_propp.get("moves", []) as Array).size() == 1
		and (ch0_propp.get("tokens", []) as Array).size() == 1,
		"Model preserves chapter Propp, craft_lens_id, story_text, and backtracking_mods"
	)
	var b0: Dictionary = beats[0]
	var b1: Dictionary = beats[1]
	var b0_etags: Dictionary = b0.get("entity_tags", {})
	var b0_eslugs: Array = b0.get("entity_slugs", [])
	var b0_enames: Array = b0.get("entity_names", [])
	_check(
		(b0_etags.get("character_ids", []) as Array).has("ent_1")
		and b0_eslugs.has("bella_bittersweet")
		and b0_eslugs.has("metro_platform")
		and b0_enames.has("Белла Bittersweet")
		and str(b0.get("entity_tag_line", "")).contains("# character:bella_bittersweet"),
		"Model preserves resolved beat entity_tags, entity_slugs, entity_names, and entity_tag_line"
	)
	_check(
		str(b0.get("beat_uid", "")) == "b_1"
		and str(b0.get("seq_code", "")) == "0100"
		and str(b0.get("seq_label", "")) == "SEQ. 0100"
		and str(b0.get("node_id", "")) == "beat_b_1",
		"Model beat 0 has beat_uid, seq_code, SEQ. 0100, and deterministic node_id"
	)
	_check(
		str(b0.get("node_id", "")) != str(b1.get("node_id", "")),
		"Duplicate Cyrillic custom titles produce distinct ASCII node_ids"
	)
	var b0_blocks: Array = b0.get("blocks", [])
	var saw_dialogue: bool = false
	var saw_scene: bool = false
	for blk_var: Variant in b0_blocks:
		if blk_var is Dictionary:
			var blk: Dictionary = blk_var
			if str(blk.get("type", "")) == "scene_heading":
				saw_scene = true
			if str(blk.get("type", "")) == "dialogue" and str(blk.get("character", "")) == "BELLA":
				saw_dialogue = true
	_check(saw_scene and saw_dialogue, "Model parses Fountain scene_heading and dialogue blocks")
	var b0_links: Array = b0.get("links", [])
	var b1_links: Array = b1.get("links", [])
	_check(
		b0_links.size() == 1 and bool((b0_links[0] as Dictionary).get("is_implicit", false))
		and str((b0_links[0] as Dictionary).get("target_beat_uid", "")) == "b_2",
		"Beat without explicit links gets linear fall-through link to next beat"
	)
	_check(
		b1_links.size() == 2 and not bool((b1_links[0] as Dictionary).get("is_implicit", true))
		and str((b1_links[1] as Dictionary).get("target_beat_uid", "")) == "b_4",
		"Beat with explicit links honors branching targets and labels"
	)


func _test_json_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, proj, "", "en"
	)
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "JSON exporter produces valid parseable JSON")
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	var jbible: Dictionary = d.get("bible", {})
	var jchs: Array = d.get("chapters", [])
	var jbeats: Array = d.get("beats", [])
	var jch0: Dictionary = jchs[0] if not jchs.is_empty() else {}
	var jb0: Dictionary = jbeats[0] if not jbeats.is_empty() else {}
	_check(
		int(d.get("schema_version", 0)) == 2 and d.has("chapters") and d.has("beats")
		and d.has("bible"),
		"JSON export contains schema_version, chapters, beats, and bible"
	)
	_check(
		str(jbible.get("gameplay_mechanics", "")).contains("Stealth oxygen")
		and (jbible.get("entities", []) as Array).size() == 4
		and str((jbible.get("propp_archetypes", {}) as Dictionary).get("villain", ""))
			== "Tunnel Stalker Alpha"
		and str(jch0.get("craft_lens_id", "")) == "shklovsky_defamiliarization"
		and str((jch0.get("propp", {}) as Dictionary).get("formula_string", ""))
			== "α β^1 A^1 ↑ H^1-I^1"
		and (jb0.get("entity_slugs", []) as Array).has("bella_bittersweet"),
		"JSON export serializes all V2 structuralist Bible, chapter, and beat fields"
	)


func _test_ink_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, proj, "", "en"
	)
	_check(txt.contains("-> beat_b_1"), "Ink export starts with divert to first knot")
	_check(txt.contains("=== beat_b_1 ==="), "Ink export emits sanitized knot header")
	_check(
		txt.contains("# seq:0100") and txt.contains("# beat_uid:b_1")
		and txt.contains("# chapter:ch_1") and txt.contains("# beat:1:"),
		"Ink export preserves seq, beat_uid, chapter, and KGB beat tags"
	)
	_check(txt.contains("# tag:stealth"), "Ink export preserves custom cell tags")
	_check(
		txt.contains("// @kgb.bible.gameplay_mechanics: Stealth oxygen")
		and txt.contains("// @kgb.bible.propp_archetype.hero: Bella Bittersweet")
		and txt.contains("// @kgb.bible.entity: character:bella_bittersweet")
		and txt.contains("// @kgb.chapter.ch_1.story_text: Глава 1: Погружение в метро."),
		"Ink export emits structured header comments for Bible v2 and chapter treatments"
	)
	_check(
		txt.contains("# craft_lens:shklovsky_defamiliarization")
		and txt.contains("# propp_formula:α β^1 A^1 ↑ H^1-I^1")
		and txt.contains("# backtracking_mod:Raise water level flood")
		and txt.contains("# entity:bella_bittersweet")
		and txt.contains("# entity:silver_revolver"),
		"Ink export emits chapter craft_lens, propp_formula, backtracking_mod, and entity tags"
	)
	_check(
		not txt.contains("--- ===") and not txt.contains(":: [bracket]"),
		"Ink export sanitizes format-reserved tokens in treatments and metadata"
	)
	_check(
		txt.contains("BELLA: Stay low. Listen for the rails."),
		"Ink export formats Fountain dialogue line"
	)
	_check(
		txt.contains("+ [Force the hatch] -> beat_b_3")
		and txt.contains("+ [Take the service shaft] -> beat_b_4")
		and not txt.contains("* [Force the hatch]")
		and not txt.contains("* [Take the service shaft]"),
		"Ink export emits sticky branching choices for explicit links"
	)
	_check(txt.contains("-> END"), "Ink export terminates cleanly with -> END")


func _test_yarn_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, proj, "", "en"
	)
	_check(txt.contains("title: beat_b_1"), "Yarn export emits sanitized node title")
	_check(
		txt.contains("seq: SEQ. 0100") and txt.contains("beat_uid: b_1")
		and txt.contains("chapter: ch_1") and txt.contains("kgb_1"),
		"Yarn export emits seq, beat_uid, chapter headers and KGB tags"
	)
	_check(
		txt.contains("#line:b_1_1") and txt.contains("#line:b_1_2"),
		"Yarn export attaches deterministic unique #line:<beat_uid>_<index> IDs"
	)
	_check(
		txt.contains("<<jump beat_b_2>>") and txt.contains("<<jump beat_b_4>>"),
		"Yarn export emits <<jump>> transitions for linear and branching links"
	)
	_check(
		txt.contains("// @kgb_metadata_start")
		and txt.contains("// @kgb.bible.gameplay_mechanics: Stealth oxygen")
		and txt.contains("// @kgb.bible.entity: character:bella_bittersweet")
		and txt.contains("// @kgb.chapter.ch_1.story_text: Глава 1: Погружение в метро.")
		and txt.contains("// @kgb_metadata_end"),
		"Yarn export emits non-playable metadata block for Bible v2 and chapter treatments"
	)
	_check(
		txt.contains("craft_lens: shklovsky_defamiliarization")
		and txt.contains("propp_formula: α β^1 A^1 ↑ H^1-I^1")
		and txt.contains("backtracking_mods: Raise water level flood; Add stalker patrol / night")
		and txt.contains("entities: character:bella_bittersweet location:metro_platform item:silver_revolver")
		and txt.contains("lens_shklovsky_defamiliarization")
		and txt.contains("entity_bella_bittersweet"),
		"Yarn export emits structuralist v2 headers and sanitized tags tokens"
	)
	_check(
		txt.count("---") == 4 and txt.count("===") == 4,
		"Yarn export has balanced --- and === node delimiters for 4 beats"
	)


func _test_twee_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, proj, "", "en"
	)
	_check(
		txt.contains(":: StoryTitle\nBella Tunnel Vision"),
		"Twee 3 export emits :: StoryTitle"
	)
	_check(txt.contains(":: StoryData"), "Twee 3 export emits :: StoryData")
	var sd_idx: int = txt.find(":: StoryData\n")
	var next_p: int = txt.find("\n:: ", sd_idx + 12)
	var sd_json_str: String = txt.substr(sd_idx + 13, next_p - (sd_idx + 13)).strip_edges()
	var sd_parsed: Variant = JSON.parse_string(sd_json_str)
	_check(
		sd_parsed is Dictionary
		and str((sd_parsed as Dictionary).get("start", "")) == "beat_b_1"
		and not str((sd_parsed as Dictionary).get("ifid", "")).is_empty(),
		"Twee 3 StoryData is valid JSON with IFID and start passage"
	)
	_check(
		txt.contains(":: KGBMetadata [metadata nonplayable]"),
		"Twee 3 export emits dedicated non-playable KGBMetadata passage"
	)
	var km_idx: int = txt.find(":: KGBMetadata [metadata nonplayable]")
	var km_body_start: int = txt.find("\n", km_idx) + 1
	var km_next: int = txt.find("\n:: ", km_body_start)
	var km_json_str: String = txt.substr(km_body_start, km_next - km_body_start).strip_edges()
	var km_parsed: Variant = JSON.parse_string(km_json_str)
	_check(
		km_parsed is Dictionary
		and ((km_parsed as Dictionary).get("bible", {}) as Dictionary).has("entities")
		and ((km_parsed as Dictionary).get("chapters", []) as Array).size() == 2,
		"Twee 3 KGBMetadata passage contains valid JSON for Bible v2 and chapters"
	)
	_check(
		txt.contains(":: beat_b_1 [") and txt.contains("\"beat_uid\":\"b_1\"")
		and txt.contains("\"seq_label\":\"SEQ. 0100\"")
		and txt.contains("\"craft_lens_id\":\"shklovsky_defamiliarization\"")
		and txt.contains("\"propp_formula\":\"α β^1 A^1 ↑ H^1-I^1\"")
		and txt.contains("\"entity_slugs\":[\"bella_bittersweet\"")
		and txt.contains("entity_bella_bittersweet")
		and txt.contains("lens_shklovsky_defamiliarization"),
		"Twee 3 passage header contains structuralist tags and valid JSON metadata"
	)
	_check(
		txt.contains("[[Force the hatch->beat_b_3]]")
		and txt.contains("[[Take the service shaft->beat_b_4]]"),
		"Twee 3 passage emits labeled links for explicit branches"
	)


func _articy_collect_hierarchy(
	node: Dictionary,
	expected_parent: String,
	ids_out: Dictionary,
	parents_out: Dictionary
) -> void:
	var nid: String = str(node.get("Id", ""))
	if not expected_parent.is_empty():
		ids_out[nid] = str(node.get("Type", ""))
		parents_out[nid] = expected_parent
	var children_var: Variant = node.get("Children")
	if children_var is Array:
		for ch_var: Variant in (children_var as Array):
			if ch_var is Dictionary:
				_articy_collect_hierarchy(ch_var as Dictionary, nid, ids_out, parents_out)


func _articy_verify_strict_schema(doc: Dictionary) -> Dictionary:
	var art_proj: Dictionary = doc.get("Project", {})
	var std_proj_keys: Array[String] = ["Name", "DetailName", "Guid", "TechnicalName", "Id"]
	var proj_keys_ok: bool = art_proj.size() == std_proj_keys.size() and not art_proj.has("Bible")
	for k: String in std_proj_keys:
		if not art_proj.has(k):
			proj_keys_ok = false

	# Index declared Template features and properties from ObjectDefinitions.
	var declared_props: Dictionary = {}
	for def_var: Variant in (doc.get("ObjectDefinitions", []) as Array):
		if not (def_var is Dictionary):
			continue
		var def_d: Dictionary = def_var
		var dtype: String = str(def_d.get("Type", ""))
		var feat_map: Dictionary = {}
		var tpl_var: Variant = def_d.get("Template")
		if tpl_var is Dictionary:
			for f_var: Variant in ((tpl_var as Dictionary).get("Features", []) as Array):
				if not (f_var is Dictionary):
					continue
				var f_d: Dictionary = f_var
				var fname: String = str(f_d.get("TechnicalName", ""))
				var prop_set: Dictionary = {}
				for p_var: Variant in (f_d.get("Properties", []) as Array):
					if p_var is Dictionary:
						prop_set[str((p_var as Dictionary).get("Property", ""))] = true
				feat_map[fname] = prop_set
		declared_props[dtype] = feat_map

	var pkgs: Array = doc.get("Packages", [])
	var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
	var model_by_id: Dictionary = {}
	var entity_ids: Dictionary = {}
	var all_pin_ids: Dictionary = {}
	for m_var: Variant in models:
		if not (m_var is Dictionary):
			continue
		var m: Dictionary = m_var
		var props: Dictionary = m.get("Properties", {})
		var mid: String = str(props.get("Id", ""))
		model_by_id[mid] = m
		if str(m.get("Type", "")) == "Entity":
			entity_ids[mid] = true
		for pin_key: String in ["InputPins", "OutputPins"]:
			for p_var: Variant in (props.get(pin_key, []) as Array):
				if p_var is Dictionary:
					all_pin_ids[str((p_var as Dictionary).get("Id", ""))] = mid

	var hierarchy_var: Variant = doc.get("Hierarchy")
	var hierarchy_ok: bool = false
	var parents_ok: bool = true
	if hierarchy_var is Dictionary:
		var h_root: Dictionary = hierarchy_var
		var h_ids: Dictionary = {}
		var h_parents: Dictionary = {}
		_articy_collect_hierarchy(h_root, "", h_ids, h_parents)
		hierarchy_ok = (
			str(h_root.get("Id", "")) == ArticyExporterCls.PROJECT_ROOT_ID
			and str(h_root.get("Type", "")) == "Project"
			and h_ids.size() == model_by_id.size()
		)
		for mid_var: Variant in model_by_id.keys():
			var mid: String = str(mid_var)
			if not h_ids.has(mid):
				hierarchy_ok = false
			var m: Dictionary = model_by_id[mid]
			var mprops: Dictionary = m.get("Properties", {})
			if str(mprops.get("Parent", "")) != str(h_parents.get(mid, "")):
				parents_ok = false

	var forbidden_custom_keys: Array[String] = [
		"EntityType", "Role", "Aliases", "IsProtagonist", "ChapterNum", "FrameworkId",
		"Subtype", "CraftLensId", "StoryText", "BacktrackingMods", "Propp", "ProppFormula",
		"Synopsis", "EntityRefs", "SeqCode", "SeqLabel", "ChapterId", "ChapterTitle",
		"KgbBeatIds", "Tags", "EntityTags", "EntitySlugs", "EntityNames", "EntityTagLine",
		"FrameworkMeta"
	]
	var templates_ok: bool = true
	var pins_ok: bool = true
	var dlg_frag_no_display_name: bool = true
	var speakers_ok: bool = true
	for m_var: Variant in models:
		if not (m_var is Dictionary):
			continue
		var m: Dictionary = m_var
		var mtype: String = str(m.get("Type", ""))
		var props: Dictionary = m.get("Properties", {})
		for fk: String in forbidden_custom_keys:
			if props.has(fk):
				templates_ok = false
		if mtype == "DialogueFragment":
			if props.has("DisplayName"):
				dlg_frag_no_display_name = false
			var spk: String = str(props.get("Speaker", ""))
			if spk != ArticyExporterCls.NULL_OBJECT_ID and not entity_ids.has(spk):
				speakers_ok = false
		var tpl_var: Variant = m.get("Template")
		if tpl_var is Dictionary:
			var feat_defs: Dictionary = declared_props.get(mtype, {})
			for fname_var: Variant in (tpl_var as Dictionary).keys():
				var fname: String = str(fname_var)
				if not feat_defs.has(fname):
					templates_ok = false
					continue
				var pdefs: Dictionary = feat_defs[fname]
				var fbag_var: Variant = (tpl_var as Dictionary)[fname_var]
				if fbag_var is Dictionary:
					for pk_var: Variant in (fbag_var as Dictionary).keys():
						if not pdefs.has(str(pk_var)):
							templates_ok = false
		for pin_key: String in ["InputPins", "OutputPins"]:
			for p_var: Variant in (props.get(pin_key, []) as Array):
				if not (p_var is Dictionary):
					continue
				for c_var: Variant in ((p_var as Dictionary).get("Connections", []) as Array):
					if not (c_var is Dictionary):
						continue
					var tgt: String = str((c_var as Dictionary).get("Target", ""))
					var tpin: String = str((c_var as Dictionary).get("TargetPin", ""))
					if not model_by_id.has(tgt) or not all_pin_ids.has(tpin):
						pins_ok = false

	return {
		"proj_keys_ok": proj_keys_ok,
		"hierarchy_ok": hierarchy_ok,
		"parents_ok": parents_ok,
		"templates_ok": templates_ok,
		"pins_ok": pins_ok,
		"dlg_frag_no_display_name": dlg_frag_no_display_name,
		"speakers_ok": speakers_ok,
		"declared_types": declared_props.keys()
	}


func _test_articy_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, proj, "", "en"
	)
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "articy:draft exporter produces valid JSON")
	if not (parsed is Dictionary):
		return
	var doc: Dictionary = parsed
	var check_res: Dictionary = _articy_verify_strict_schema(doc)
	_check(
		bool(check_res["proj_keys_ok"]),
		"articy JSON Project contains only standard keys without undeclared Project.Bible"
	)
	var decl_types: Array = check_res["declared_types"]
	_check(
		decl_types.has("UserFolder") and decl_types.has("Document")
		and decl_types.has("Entity") and decl_types.has("FlowFragment")
		and decl_types.has("Dialogue") and decl_types.has("DialogueFragment")
		and decl_types.has("Condition"),
		"articy ObjectDefinitions declares schemas for all object and template types"
	)
	_check(
		bool(check_res["hierarchy_ok"]) and bool(check_res["parents_ok"]),
		"articy top-level Hierarchy covers every Model ID with matching Parent pointers"
	)
	_check(
		bool(check_res["templates_ok"]) and bool(check_res["dlg_frag_no_display_name"])
		and bool(check_res["pins_ok"]) and bool(check_res["speakers_ok"]),
		"articy moves all custom KGB fields into declared Templates and omits DialogueFragment DisplayName"
	)

	var pkgs: Array = doc.get("Packages", [])
	_check(pkgs.size() == 1, "articy JSON contains Main package")
	var models: Array = (pkgs[0] as Dictionary).get("Models", [])
	var flow_by_ext: Dictionary = {}
	var dlg_by_ext: Dictionary = {}
	var frags_by_parent: Dictionary = {}
	var bible_tpl: Dictionary = {}
	var pins_by_id: Dictionary = {}
	for m_var: Variant in models:
		if not (m_var is Dictionary):
			continue
		var m: Dictionary = m_var
		var m_type: String = str(m.get("Type", ""))
		var props: Dictionary = m.get("Properties", {})
		var tpl: Dictionary = m.get("Template", {})
		for pin_key: String in ["InputPins", "OutputPins"]:
			for p_var: Variant in (props.get(pin_key, []) as Array):
				if p_var is Dictionary:
					pins_by_id[str((p_var as Dictionary).get("Id", ""))] = p_var
		if m_type == "Document" and str(props.get("TechnicalName", "")) == "KgbGameBible":
			bible_tpl = tpl.get("KgbBible", {})
		elif m_type == "FlowFragment":
			flow_by_ext[str(props.get("ExternalId", ""))] = m
		elif m_type == "Dialogue":
			dlg_by_ext[str(props.get("ExternalId", ""))] = m
		elif m_type == "DialogueFragment":
			var pid: String = str(props.get("Parent", ""))
			var list_var: Variant = frags_by_parent.get(pid)
			var list: Array = list_var if list_var is Array else []
			list.append(m)
			frags_by_parent[pid] = list

	_check(
		str(bible_tpl.get("GameplayMechanics", "")).contains("Stealth oxygen")
		and (bible_tpl.get("Entities", []) as Array).size() == 4
		and str((bible_tpl.get("ProppArchetypes", {}) as Dictionary).get("hero", ""))
			== "Bella Bittersweet",
		"articy KgbGameBible Document Template preserves full V2 Bible fields"
	)

	var ch1_m: Dictionary = flow_by_ext.get("ch_1", {})
	var ch2_m: Dictionary = flow_by_ext.get("ch_2", {})
	var ch1_tpl: Dictionary = (ch1_m.get("Template", {}) as Dictionary).get("KgbChapter", {})
	var b1_m: Dictionary = dlg_by_ext.get("b_1", {})
	var b1_props: Dictionary = b1_m.get("Properties", {})
	var b1_tpl: Dictionary = (b1_m.get("Template", {}) as Dictionary).get("KgbBeat", {})
	_check(
		flow_by_ext.size() == 2 and dlg_by_ext.size() == 4
		and str(b1_props.get("TechnicalName", "")) == "beat_b_1"
		and str(b1_tpl.get("SeqLabel", "")) == "SEQ. 0100",
		"articy JSON maps 2 chapters->FlowFragment and 4 beats->Dialogue containers"
	)
	_check(
		str(ch1_tpl.get("CraftLensId", "")) == "shklovsky_defamiliarization"
		and str(ch1_tpl.get("ProppFormula", "")) == "α β^1 A^1 ↑ H^1-I^1"
		and str(ch1_tpl.get("StoryText", "")).contains("Погружение в метро")
		and (ch1_tpl.get("BacktrackingMods", []) as Array).size() == 2
		and (b1_tpl.get("EntitySlugs", []) as Array).has("bella_bittersweet")
		and (b1_tpl.get("EntityNames", []) as Array).has("Белла Bittersweet")
		and str(b1_tpl.get("EntityTagLine", "")).contains("# character:bella_bittersweet"),
		"articy JSON stores chapter structuralist metadata and beat entity bindings in Templates"
	)

	# Verify multi-speaker beat b_1 splits into 2 chained DialogueFragments (BELLA -> ORLOV).
	var b1_id: String = str(b1_props.get("Id", ""))
	var b1_frags: Array = frags_by_parent.get(b1_id, [])
	var b1_split_ok: bool = false
	if b1_frags.size() == 2:
		var t0_p: Dictionary = (b1_frags[0] as Dictionary).get("Properties", {})
		var t1_p: Dictionary = (b1_frags[1] as Dictionary).get("Properties", {})
		var t0_conns: Array = ((t0_p.get("OutputPins", []) as Array)[0] as Dictionary).get(
			"Connections", []
		)
		b1_split_ok = (
			not t0_p.has("DisplayName") and not t1_p.has("DisplayName")
			and str(t0_p.get("Text", "")) == "Stay low. Listen for the rails."
			and str(t0_p.get("StageDirections", "")).contains("(whispering)")
			and str(t1_p.get("Text", "")) == "Valve room is ahead."
			and t0_conns.size() == 1
			and str((t0_conns[0] as Dictionary).get("Target", "")) == str(t1_p.get("Id", ""))
		)
	_check(
		b1_split_ok,
		"articy splits multi-speaker beat b_1 into 2 chained DialogueFragments with StageDirections"
	)

	# Traverse Connections from Chapter 1 InputPins[0] and verify full reachability to Chapter 2.
	var ch1_in_id: String = str(
		(((ch1_m.get("Properties", {}) as Dictionary).get("InputPins", []) as Array)[0] as Dictionary)
		.get("Id", "")
	)
	var ch1_out_id: String = str(
		(((ch1_m.get("Properties", {}) as Dictionary).get("OutputPins", []) as Array)[0] as Dictionary)
		.get("Id", "")
	)
	var ch2_in_id: String = str(
		(((ch2_m.get("Properties", {}) as Dictionary).get("InputPins", []) as Array)[0] as Dictionary)
		.get("Id", "")
	)
	var visited_pins: Dictionary = {}
	var visited_nodes: Dictionary = {}
	var model_by_id: Dictionary = {}
	for m_var: Variant in models:
		if m_var is Dictionary:
			var mp: Dictionary = (m_var as Dictionary).get("Properties", {})
			model_by_id[str(mp.get("Id", ""))] = m_var
	var queue: Array[String] = [ch1_in_id]
	while not queue.is_empty():
		var cur_pin_id: String = queue.pop_front()
		if visited_pins.has(cur_pin_id) or not pins_by_id.has(cur_pin_id):
			continue
		visited_pins[cur_pin_id] = true
		var pin_d: Dictionary = pins_by_id[cur_pin_id]
		var owner_id: String = str(pin_d.get("Owner", ""))
		visited_nodes[owner_id] = true
		var conns: Array = pin_d.get("Connections", [])
		for c_var: Variant in conns:
			if c_var is Dictionary:
				var next_pin: String = str((c_var as Dictionary).get("TargetPin", ""))
				if not next_pin.is_empty() and not visited_pins.has(next_pin):
					queue.append(next_pin)
		if conns.is_empty() and model_by_id.has(owner_id):
			var owner_m: Dictionary = model_by_id[owner_id]
			var owner_type: String = str(owner_m.get("Type", ""))
			if owner_type == "DialogueFragment" or owner_type == "Condition":
				var opins: Array = (owner_m.get("Properties", {}) as Dictionary).get(
					"OutputPins", []
				)
				for op_var: Variant in opins:
					if op_var is Dictionary:
						var op_id: String = str((op_var as Dictionary).get("Id", ""))
						if not op_id.is_empty() and not visited_pins.has(op_id):
							queue.append(op_id)
	var all_beats_and_turns_reached: bool = (
		visited_pins.has(ch1_out_id) and visited_pins.has(ch2_in_id)
	)
	for ext_k: Variant in dlg_by_ext.keys():
		var did: String = str(((dlg_by_ext[ext_k] as Dictionary).get("Properties", {}) as Dictionary).get("Id", ""))
		if not visited_nodes.has(did):
			all_beats_and_turns_reached = false
		for f_var: Variant in (frags_by_parent.get(did, []) as Array):
			var fid: String = str(((f_var as Dictionary).get("Properties", {}) as Dictionary).get("Id", ""))
			if not visited_nodes.has(fid):
				all_beats_and_turns_reached = false
	_check(
		all_beats_and_turns_reached,
		"articy flow traversal from Ch1 InputPins[0] reaches all Dialogues, turns, Ch1 exit, and Ch2"
	)


func _test_determinism_and_unicode(proj: Dictionary) -> void:
	var all_det: bool = true
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var a: String = NarrativeExporterCls.export_project(fid, proj, "", "en")
		var b: String = NarrativeExporterCls.export_project(fid, proj, "", "en")
		if a != b or a.is_empty():
			all_det = false
	_check(all_det, "All 5 exporters produce byte-for-byte deterministic output")


func _test_chapter_scope_filtering(proj: Dictionary) -> void:
	var all_ok: bool = true
	var struct_scope_ok: bool = true
	var stubs_ok: bool = true
	var ch1_diag: Dictionary = NarrativeExporterCls.validate_project_for_export(proj, "ch_1", "en")
	var ch1_ext_links: Array = ch1_diag.get("external_chapter_links", [])
	_check(
		ch1_ext_links.size() == 1
		and str((ch1_ext_links[0] as Dictionary).get("target_beat_uid", "")) == "b_4"
		and str((ch1_ext_links[0] as Dictionary).get("target_chapter_id", "")) == "ch_2",
		"Single-chapter validation records severed cross-chapter link ch_2::b_4 in external_chapter_links"
	)
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var ch1_out: String = NarrativeExporterCls.export_project(fid, proj, "ch_1", "en")
		var ch2_out: String = NarrativeExporterCls.export_project(fid, proj, "ch_2", "en")
		if not ch1_out.contains("beat_b_1"):
			all_ok = false
		if not ch2_out.contains("beat_b_4") or ch2_out.contains("beat_b_1"):
			all_ok = false
		match fid:
			NarrativeExporterCls.FMT_INK:
				if ch1_out.contains("=== beat_b_4 ==="):
					all_ok = false
				if not ch1_out.contains("// EXTERNAL LINK: Take the service shaft -> ch_2 / b_4 (beat_b_4)"):
					stubs_ok = false
			NarrativeExporterCls.FMT_YARN:
				if ch1_out.contains("title: beat_b_4"):
					all_ok = false
				if not ch1_out.contains("// EXTERNAL LINK: Take the service shaft -> ch_2 / b_4 (beat_b_4)"):
					stubs_ok = false
			NarrativeExporterCls.FMT_TWEE:
				if ch1_out.contains(":: beat_b_4 "):
					all_ok = false
				if not ch1_out.contains("<!-- EXTERNAL LINK: Take the service shaft -> ch_2 / b_4 (beat_b_4) -->"):
					stubs_ok = false
			NarrativeExporterCls.FMT_JSON:
				var jparsed: Variant = JSON.parse_string(ch1_out)
				if not (jparsed is Dictionary):
					all_ok = false
					stubs_ok = false
				else:
					var jd: Dictionary = jparsed
					var jbeats: Array = jd.get("beats", [])
					var found_b4_node: bool = false
					var found_b2_ext: bool = false
					for jb_var: Variant in jbeats:
						if jb_var is Dictionary:
							var jb: Dictionary = jb_var
							if str(jb.get("node_id", "")) == "beat_b_4":
								found_b4_node = true
							if str(jb.get("node_id", "")) == "beat_b_2":
								var ext_arr: Array = jb.get("external_links", [])
								if ext_arr.size() == 1 and str((ext_arr[0] as Dictionary).get("target_beat_uid", "")) == "b_4":
									found_b2_ext = true
					if found_b4_node:
						all_ok = false
					if not found_b2_ext:
						stubs_ok = false
			NarrativeExporterCls.FMT_ARTICY:
				var aparsed: Variant = JSON.parse_string(ch1_out)
				if not (aparsed is Dictionary):
					all_ok = false
					stubs_ok = false
				else:
					var adoc: Dictionary = aparsed
					var pkgs: Array = adoc.get("Packages", [])
					var models: Array = (
						(pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
					)
					var found_b4_frag: bool = false
					var found_b2_ext_conn: bool = false
					for m_var: Variant in models:
						if m_var is Dictionary and str((m_var as Dictionary).get("Type", "")) == "Dialogue":
							var props: Dictionary = (m_var as Dictionary).get("Properties", {})
							var tpl: Dictionary = (m_var as Dictionary).get("Template", {})
							var kb: Dictionary = tpl.get("KgbBeat", {})
							if str(props.get("TechnicalName", "")) == "beat_b_4":
								found_b4_frag = true
							if str(props.get("TechnicalName", "")) == "beat_b_2":
								var ext_conns: Array = kb.get("ExternalConnections", [])
								if ext_conns.size() == 1 and str((ext_conns[0] as Dictionary).get("TargetBeatUid", "")) == "b_4":
									found_b2_ext_conn = true
					if found_b4_frag:
						all_ok = false
					if not found_b2_ext_conn:
						stubs_ok = false
		if not ch1_out.contains("shklovsky_defamiliarization") \
				or ch1_out.contains("campbell_threshold"):
			struct_scope_ok = false
		if not ch2_out.contains("campbell_threshold") \
				or ch2_out.contains("shklovsky_defamiliarization"):
			struct_scope_ok = false
	_check(all_ok, "Chapter scope filtering restricts all 5 formats to the selected chapter")
	_check(
		stubs_ok,
		"Single-chapter export preserves severed cross-chapter links as external stubs across all 5 formats"
	)
	_check(
		struct_scope_ok,
		"Chapter scope filtering scopes chapter structuralist metadata across all 5 formats"
	)


func _test_empty_project_and_beats() -> void:
	var empty_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"empty_proj", "Empty Project", "Ch 1"
	)
	var all_ok: bool = true
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var out: String = NarrativeExporterCls.export_project(fid, empty_proj, "", "en")
		if out.strip_edges().is_empty():
			all_ok = false
		if fid == NarrativeExporterCls.FMT_JSON or fid == NarrativeExporterCls.FMT_ARTICY:
			if not (JSON.parse_string(out) is Dictionary):
				all_ok = false
	_check(all_ok, "All 5 exporters handle empty projects cleanly with valid syntax")


func _test_legacy_project_compatibility() -> void:
	var legacy: Dictionary = {
		"schema_version": 2,
		"id": "legacy_proj",
		"title": "Legacy Noir",
		"premise": "Old prose-only project",
		"bible": {
			"characters": "Detective",
			"world": "Rainy city",
			"items": "Fedora",
			"enemies": "Syndicate",
			"protagonist": "Detective",
			"tone_constraints": "Classic noir",
			"strict_user_lore": true
		},
		"chapters": [
			{
				"id": "ch_1",
				"chapter_num": 1,
				"title": "Chapter 1",
				"mission": "Find the clue",
				"framework_id": "none",
				"subtype": "",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_1",
							"seq_code": "0100",
							"custom_title": "Opening",
							"beat_ids": [1],
							"notes": "Rain falls on cobblestones."
						}
					}
				}
			}
		],
		"script": {"title_page": {"title": "Legacy Noir"}, "beat_scripts": {}}
	}
	var ink_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, legacy, "", "en"
	)
	var yarn_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, legacy, "", "en"
	)
	var twee_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, legacy, "", "en"
	)
	var json_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, legacy, "", "en"
	)
	var articy_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, legacy, "", "en"
	)
	_check(
		not ink_out.contains("# craft_lens:") and not ink_out.contains("# entity:")
		and not yarn_out.contains("@kgb_metadata_start") and not yarn_out.contains("craft_lens:")
		and twee_out.contains(":: beat_b_1")
		and JSON.parse_string(json_out) is Dictionary
		and JSON.parse_string(articy_out) is Dictionary,
		"Legacy prose-only projects export cleanly with omitted optional structuralist metadata"
	)


func _test_structured_entities_suite(legacy_proj: Dictionary) -> void:
	var ent_proj: Dictionary = _build_entity_fixture_project()
	var empty_ent_proj: Dictionary = legacy_proj.duplicate(true)
	if empty_ent_proj.get("bible") is Dictionary:
		(empty_ent_proj["bible"] as Dictionary)["entities"] = []
	_test_entity_canonical_model(ent_proj)
	_test_entity_json_exporter(ent_proj)
	_test_entity_ink_exporter(ent_proj, empty_ent_proj)
	_test_entity_yarn_exporter(ent_proj)
	_test_entity_twee_exporter(ent_proj, empty_ent_proj)
	_test_entity_articy_exporter(ent_proj)
	_test_entity_determinism_and_chapter_scope(ent_proj)


func _build_entity_fixture_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_ent_proj",
		"Submerged Signals",
		"Chapter 1 - Station",
		3, 3, 4,
		"Broadcast the distress beacon from the flooded bunker."
	)
	var orlov: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Inspector Orlov", "orlov",
		["Comrade Orlov", "Орлов"], "Radio officer --- old guard", false, "Ally"
	)
	var bella: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Bella Bittersweet", "bella",
		["Bella", "Agent B"], "Ex-metro engineer\nLine two # safe", true, "Hero"
	)
	var metro: Dictionary = EntityRegistryCls.create_entity(
		proj, "location", "Metro Platform", "metro_platform",
		["Platform 4"], "Flooded Soviet station ===", false, "Hub"
	)
	var revolver: Dictionary = EntityRegistryCls.create_entity(
		proj, "item", "Silver Revolver", "silver_revolver",
		[], "Six-shot sidearm", false, "Weapon"
	)
	var stalker: Dictionary = EntityRegistryCls.create_entity(
		proj, "enemy", "Tunnel Stalkers", "tunnel_stalkers",
		[], "Blind subterranean hunters", false, "Boss"
	)
	var orlov_id: String = str(orlov.get("id", ""))
	var bella_id: String = str(bella.get("id", ""))
	var metro_id: String = str(metro.get("id", ""))
	var rev_id: String = str(revolver.get("id", ""))
	var stalker_id: String = str(stalker.get("id", ""))
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Control Room", 3, 3, 4, "Power the transmitter", "ch_2"
	)
	var chs: Array = proj["chapters"]
	chs.append(ch2)
	var ch1: Dictionary = chs[0]
	var ch1_cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	ch1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Platform Ambush",
		"beat_ids": [1, 4],
		"synopsis": "Bella spots stalkers on the platform.",
		"notes": "Old note fallback",
		"tags": ["stealth"],
		"entity_tags": {
			"character_ids": [bella_id, orlov_id],
			"location_ids": [metro_id],
			"item_ids": [rev_id],
			"enemy_ids": [stalker_id]
		}
	}
	ch1_cells["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Radio Warning",
		"beat_ids": [12],
		"synopsis": "Orlov calls over radio.",
		"notes": "Ignored when script exists",
		"entity_tags": {
			"character_ids": [orlov_id, "ent_dangling"],
			"location_ids": [metro_id],
			"item_ids": [],
			"enemy_ids": []
		}
	}
	ch1_cells["a0_r0_c2"] = {
		"beat_uid": "b_3",
		"seq_code": "0120",
		"custom_title": "Solo Reconnaissance",
		"beat_ids": [7],
		"synopsis": "Orlov checks the flooded valve alone.",
		"notes": "Notes should lose to synopsis",
		"entity_tags": {
			"character_ids": [orlov_id],
			"location_ids": [],
			"item_ids": [],
			"enemy_ids": []
		}
	}
	var ch2_cells: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	ch2_cells["a0_r0_c0"] = {
		"beat_uid": "b_4",
		"seq_code": "0200",
		"custom_title": "Dual Stand",
		"beat_ids": [15],
		"synopsis": "",
		"notes": "Notes fallback when synopsis and script are empty.",
		"entity_tags": {
			"character_ids": [bella_id, orlov_id],
			"location_ids": [],
			"item_ids": [rev_id],
			"enemy_ids": []
		}
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = (
		"INT. METRO PLATFORM - NIGHT\n\n"
		+ "BELLA\nKeep your light down.\n\n"
		+ "ORLOV\nCopy that."
	)
	bs["ch_1::b_2"] = "COMRADE ORLOV (V.O.)\nWater level is rising fast."
	return ProjectSchemaCls.normalize_project(proj)


func _test_entity_canonical_model(ent_proj: Dictionary) -> void:
	var model: Dictionary = NarrativeExportModelCls.build(ent_proj, "", "en")
	var bible: Dictionary = model.get("bible", {})
	var ents: Array = bible.get("entities", [])
	_check(ents.size() == 5, "Canonical model bible.entities includes all 5 structured entities")
	if ents.size() >= 2:
		var first_ent: Dictionary = ents[0]
		var second_ent: Dictionary = ents[1]
		_check(
			str(first_ent.get("slug", "")) == "bella"
			and bool(first_ent.get("is_protagonist", false))
			and str(second_ent.get("slug", "")) == "orlov",
			"Canonical model sorts protagonist character first while preserving relative order"
		)
	var beats: Array = model.get("beats", [])
	_check(beats.size() == 4, "Entity fixture model contains 4 beats")
	if beats.size() < 4:
		return
	var b0: Dictionary = beats[0]
	var b2: Dictionary = beats[2]
	var b3: Dictionary = beats[3]
	var b0_slugs: Array = b0.get("entity_slugs", [])
	var b0_names: Array = b0.get("entity_names", [])
	_check(
		str(b0.get("synopsis", "")) == "Bella spots stalkers on the platform."
		and b0_slugs.has("bella") and b0_slugs.has("metro_platform")
		and b0_slugs.has("silver_revolver") and b0_slugs.has("tunnel_stalkers")
		and b0_names.has("Bella Bittersweet")
		and str(b0.get("entity_tag_line", "")).contains("# character:bella"),
		"Canonical model beat preserves synopsis, entity_tags, slugs, names, and entity_tag_line"
	)
	_check(
		str(b2.get("script_text", "")) == "Orlov checks the flooded valve alone.",
		"Canonical model falls back from empty script_body to synopsis before notes"
	)
	_check(
		str(b3.get("script_text", "")) == "Notes fallback when synopsis and script are empty.",
		"Canonical model falls back to notes when both script_body and synopsis are empty"
	)


func _test_entity_json_exporter(ent_proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, ent_proj, "", "en"
	)
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "JSON export with entities is valid JSON")
	if not (parsed is Dictionary):
		return
	var doc: Dictionary = parsed
	var bible: Dictionary = doc.get("bible", {})
	var ents: Array = bible.get("entities", [])
	var beats: Array = doc.get("beats", [])
	var b0: Dictionary = beats[0] if not beats.is_empty() else {}
	_check(
		ents.size() == 5 and str((ents[0] as Dictionary).get("slug", "")) == "bella"
		and b0.has("entity_tags") and b0.has("entity_slugs")
		and b0.has("entity_names") and b0.has("entity_tag_line") and b0.has("synopsis"),
		"JSON export serializes bible.entities and all per-beat entity and synopsis fields"
	)


func _test_entity_ink_exporter(ent_proj: Dictionary, legacy_proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, ent_proj, "", "en"
	)
	_check(
		txt.contains("// Game Bible Entities:")
		and txt.contains("Bella Bittersweet (character:bella) [protagonist]"),
		"Ink export emits Game Bible entity summary comment block at top of file"
	)
	_check(
		txt.contains("# character:bella") and txt.contains("# location:metro_platform")
		and txt.contains("# item:silver_revolver") and txt.contains("# enemy:tunnel_stalkers"),
		"Ink export emits typed # character/location/item/enemy:<slug> tags on beat knots"
	)
	var legacy_txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, legacy_proj, "", "en"
	)
	_check(
		not legacy_txt.contains("// Game Bible Entities:"),
		"Ink export omits Game Bible entity comment block when bible.entities is empty"
	)


func _test_entity_yarn_exporter(ent_proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, ent_proj, "", "en"
	)
	_check(
		txt.contains("character_bella") and txt.contains("location_metro_platform")
		and txt.contains("item_silver_revolver") and txt.contains("enemy_tunnel_stalkers"),
		"Yarn export appends typed <type>_<slug> tokens to node tags header"
	)
	_check(
		txt.contains("entities: character:bella character:orlov location:metro_platform "
		+ "item:silver_revolver enemy:tunnel_stalkers"),
		"Yarn export emits entities: header with resolved <type>:<slug> pairs"
	)
	_check(
		txt.count("---") == 4 and txt.count("===") == 4,
		"Yarn export preserves balanced --- and === delimiters with entity metadata"
	)


func _test_entity_twee_exporter(ent_proj: Dictionary, legacy_proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, ent_proj, "", "en"
	)
	_check(
		txt.contains("character_bella") and txt.contains("location_metro_platform")
		and txt.contains("item_silver_revolver") and txt.contains("enemy_tunnel_stalkers"),
		"Twee 3 export adds <type>_<slug> tokens to passage [tags]"
	)
	_check(
		txt.contains("\"entity_tags\":") and txt.contains("\"entity_slugs\":")
		and txt.contains("\"synopsis\":\"Bella spots stalkers on the platform.\""),
		"Twee 3 passage header JSON includes entity_tags, entity_slugs, and synopsis"
	)
	var gbe_hdr: String = ":: GameBibleEntities [kgb_bible]\n"
	var gbe_idx: int = txt.find(gbe_hdr)
	var gbe_valid: bool = false
	if gbe_idx >= 0:
		var gbe_body: String = txt.substr(gbe_idx + gbe_hdr.length()).strip_edges()
		var gbe_parsed: Variant = JSON.parse_string(gbe_body)
		if gbe_parsed is Dictionary:
			var gbe_ents: Variant = (gbe_parsed as Dictionary).get("entities")
			gbe_valid = gbe_ents is Array and (gbe_ents as Array).size() == 5
	_check(
		gbe_valid,
		"Twee 3 export emits parseable :: GameBibleEntities [kgb_bible] JSON passage"
	)
	var legacy_txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, legacy_proj, "", "en"
	)
	_check(
		not legacy_txt.contains(":: GameBibleEntities"),
		"Twee 3 export omits :: GameBibleEntities when bible.entities is empty"
	)


func _test_entity_articy_exporter(ent_proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, ent_proj, "", "en"
	)
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "articy export with entities produces valid JSON")
	if not (parsed is Dictionary):
		return
	var doc: Dictionary = parsed
	var defs: Array = doc.get("ObjectDefinitions", [])
	var has_entity_def: bool = false
	for d_var: Variant in defs:
		if d_var is Dictionary and str((d_var as Dictionary).get("Type", "")) == "Entity":
			has_entity_def = true
	_check(has_entity_def, "articy ObjectDefinitions declares Entity type")
	var pkgs: Array = doc.get("Packages", [])
	var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
	var ent_ids_by_ext: Dictionary = {}
	var dlg_by_ext: Dictionary = {}
	var frags_by_parent: Dictionary = {}
	var bella_props: Dictionary = {}
	var bella_tpl: Dictionary = {}
	for m_var: Variant in models:
		if not (m_var is Dictionary):
			continue
		var m: Dictionary = m_var
		var m_type: String = str(m.get("Type", ""))
		var props: Dictionary = m.get("Properties", {})
		var tpl: Dictionary = m.get("Template", {})
		if m_type == "Entity":
			var ext_id: String = str(props.get("ExternalId", ""))
			ent_ids_by_ext[ext_id] = str(props.get("Id", ""))
			if str(props.get("DisplayName", "")) == "Bella Bittersweet":
				bella_props = props
				bella_tpl = tpl.get("KgbEntity", {})
		elif m_type == "Dialogue":
			dlg_by_ext[str(props.get("ExternalId", ""))] = m
		elif m_type == "DialogueFragment":
			var pid: String = str(props.get("Parent", ""))
			var list_var: Variant = frags_by_parent.get(pid)
			var list: Array = list_var if list_var is Array else []
			list.append(m)
			frags_by_parent[pid] = list
	_check(
		ent_ids_by_ext.size() == 5 and bool(bella_tpl.get("IsProtagonist", false))
		and str(bella_tpl.get("EntityType", "")) == "character"
		and str(bella_tpl.get("Role", "")) == "Hero"
		and not bella_props.has("EntityType")
		and str(bella_props.get("Id", "")).begins_with("0x01"),
		"articy Models emits 5 Entity objects with deterministic hex IDs and Template.KgbEntity"
	)
	var bella_aid: String = str(bella_props.get("Id", ""))
	var orlov_aid: String = str(ent_ids_by_ext.get("ent_1", ""))
	var b1_m: Dictionary = dlg_by_ext.get("b_1", {})
	var b2_m: Dictionary = dlg_by_ext.get("b_2", {})
	var b3_m: Dictionary = dlg_by_ext.get("b_3", {})
	var b4_m: Dictionary = dlg_by_ext.get("b_4", {})
	var b1_id: String = str((b1_m.get("Properties", {}) as Dictionary).get("Id", ""))
	var b2_id: String = str((b2_m.get("Properties", {}) as Dictionary).get("Id", ""))
	var b3_id: String = str((b3_m.get("Properties", {}) as Dictionary).get("Id", ""))
	var b4_id: String = str((b4_m.get("Properties", {}) as Dictionary).get("Id", ""))
	var b1_frags: Array = frags_by_parent.get(b1_id, [])
	var b2_frags: Array = frags_by_parent.get(b2_id, [])
	var b3_frags: Array = frags_by_parent.get(b3_id, [])
	var b4_frags: Array = frags_by_parent.get(b4_id, [])
	var b1_refs: Array = (
		(b1_m.get("Template", {}) as Dictionary).get("KgbBeat", {}) as Dictionary
	).get("EntityRefs", [])
	var b1_t0: Dictionary = (b1_frags[0] as Dictionary).get("Properties", {}) if b1_frags.size() >= 1 else {}
	var b1_t1: Dictionary = (b1_frags[1] as Dictionary).get("Properties", {}) if b1_frags.size() >= 2 else {}
	var b2_t0: Dictionary = (b2_frags[0] as Dictionary).get("Properties", {}) if b2_frags.size() >= 1 else {}
	var b3_t0: Dictionary = (b3_frags[0] as Dictionary).get("Properties", {}) if b3_frags.size() >= 1 else {}
	var b4_t0: Dictionary = (b4_frags[0] as Dictionary).get("Properties", {}) if b4_frags.size() >= 1 else {}
	_check(
		b1_frags.size() == 2
		and str(b1_t0.get("Speaker", "")) == bella_aid
		and str(b1_t1.get("Speaker", "")) == orlov_aid
		and not b1_t0.has("DisplayName") and not b1_t1.has("DisplayName")
		and b1_refs.size() == 5 and b1_refs.has(bella_aid) and b1_refs.has(orlov_aid),
		"articy splits multi-speaker beat b_1 into BELLA and ORLOV DialogueFragments and links EntityRefs"
	)
	_check(
		str(b2_t0.get("Speaker", "")) == orlov_aid,
		"articy resolves DialogueFragment Speaker from alias cue with Fountain (V.O.) extension"
	)
	_check(
		str(b3_t0.get("Speaker", "")) == orlov_aid,
		"articy falls back to sole tagged character entity when beat has no dialogue cue"
	)
	_check(
		str(b4_t0.get("Speaker", "")) == "0x0000000000000000",
		"articy leaves Speaker null when no dialogue cue matches and multiple characters are tagged"
	)


func _test_entity_determinism_and_chapter_scope(ent_proj: Dictionary) -> void:
	var all_det: bool = true
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var a: String = NarrativeExporterCls.export_project(fid, ent_proj, "", "en")
		var b: String = NarrativeExporterCls.export_project(fid, ent_proj, "", "en")
		if a != b or a.is_empty():
			all_det = false
	_check(all_det, "All 5 exporters remain byte-for-byte deterministic with structured entities")
	var ch2_articy: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, ent_proj, "ch_2", "en"
	)
	var parsed: Variant = JSON.parse_string(ch2_articy)
	var ch2_refs_valid: bool = false
	if parsed is Dictionary:
		var ch2_check: Dictionary = _articy_verify_strict_schema(parsed as Dictionary)
		var pkgs: Array = (parsed as Dictionary).get("Packages", [])
		var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
		var ent_ids: Dictionary = {}
		var dlg_count: int = 0
		var frag_count: int = 0
		var all_refs_found: bool = true
		for m_var: Variant in models:
			if not (m_var is Dictionary):
				continue
			var m: Dictionary = m_var
			var props: Dictionary = m.get("Properties", {})
			var tpl: Dictionary = m.get("Template", {})
			if str(m.get("Type", "")) == "Entity":
				ent_ids[str(props.get("Id", ""))] = true
			elif str(m.get("Type", "")) == "Dialogue":
				dlg_count += 1
				var refs: Array = (tpl.get("KgbBeat", {}) as Dictionary).get("EntityRefs", [])
				for ref_var: Variant in refs:
					if not ent_ids.has(str(ref_var)):
						all_refs_found = false
			elif str(m.get("Type", "")) == "DialogueFragment":
				frag_count += 1
		ch2_refs_valid = (
			ent_ids.size() == 5 and dlg_count == 1 and frag_count == 1 and all_refs_found
			and bool(ch2_check["hierarchy_ok"]) and bool(ch2_check["parents_ok"])
			and bool(ch2_check["pins_ok"]) and bool(ch2_check["speakers_ok"])
		)
	_check(
		ch2_refs_valid,
		"Chapter-scoped articy export preserves Entity catalog with zero dangling IDs"
	)


func _build_propp_links_and_meta_fixture() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_propp_links_proj",
		"Structuralist Export Verification",
		"Chapter 1 - Morphology",
		3, 3, 4,
		"Verify resolved Propp archetypes, structured links, and beat framework_meta."
	)
	var hero_ent: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Commander Bella", "commander_bella",
		["Bella"], "Renamed protagonist", true, "Hero"
	)
	var villain_ent: Dictionary = EntityRegistryCls.create_entity(
		proj, "enemy", "Abyssal Stalker", "abyssal_stalker",
		["Stalker"], "Flooded tunnel predator", false, "Antagonist"
	)
	var hero_id: String = str(hero_ent.get("id", ""))
	var villain_id: String = str(villain_ent.get("id", ""))
	var bible: Dictionary = proj["bible"]
	bible["propp_archetypes"] = {
		"hero": ProppArchetypeLinksCls.make_binding(hero_id, "Old Bella Name"),
		"villain": ProppArchetypeLinksCls.make_binding(villain_id, "Abyssal Stalker"),
		"donor": "Chief Engineer Orlov",
		"helper": ProppArchetypeLinksCls.make_binding("ent_deleted_99", "Ghost Key"),
		"princess": "",
		"dispatcher": "",
		"false_hero": ""
	}
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_propp_a",
		"seq_code": "0100",
		"custom_title": "Sabotage",
		"beat_ids": [1],
		"synopsis": "The stalker floods the lower bulkhead.",
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "propp_8",
			"propp_symbol": "A",
			"propp_subtype": "A⁹",
			"move_index": 1,
			"move_label": "Move 1: Descent",
			"repeat": 3
		}
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_propp_dep",
		"seq_code": "0110",
		"custom_title": "Departure",
		"beat_ids": [4],
		"synopsis": "Commander Bella dives into the tunnel.",
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "propp_11",
			"propp_symbol": "↑",
			"propp_subtype": "",
			"move_index": 2,
			"move_label": "Move 2 // #test --- ===",
			"repeat": 1
		}
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_campbell",
		"seq_code": "0120",
		"custom_title": "Ordinary World",
		"beat_ids": [2],
		"synopsis": "Quiet watch before the sirens.",
		"framework_meta": {
			"framework_id": "campbell",
			"stage_id": "campbell_1",
			"propp_symbol": "",
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
	}
	cells["a0_r0_c3"] = {
		"beat_uid": "b_plain",
		"seq_code": "0130",
		"custom_title": "Unbound Interlude",
		"beat_ids": [7],
		"synopsis": "A plain beat without framework metadata."
	}
	return ProjectSchemaCls.normalize_project(proj)


func _test_propp_archetype_links_and_framework_meta() -> void:
	var proj: Dictionary = _build_propp_links_and_meta_fixture()
	var model: Dictionary = NarrativeExportModelCls.build(proj, "", "en")
	var bible: Dictionary = model.get("bible", {})
	var arch: Dictionary = bible.get("propp_archetypes", {})
	var arch_links: Dictionary = bible.get("propp_archetype_links", {})
	var hero_link: Dictionary = arch_links.get("hero", {})
	var donor_link: Dictionary = arch_links.get("donor", {})
	var helper_link: Dictionary = arch_links.get("helper", {})
	var no_raw_dict: bool = true
	for k: String in NarrativeExportModelCls.PROPP_ARCHETYPE_KEYS:
		var v: String = str(arch.get(k, ""))
		if v.contains("{") or v.contains("entity_id"):
			no_raw_dict = false
	_check(
		no_raw_dict
		and str(arch.get("hero", "")) == "Commander Bella"
		and str(arch.get("villain", "")) == "Abyssal Stalker"
		and str(arch.get("donor", "")) == "Chief Engineer Orlov"
		and str(arch.get("helper", "")) == "Ghost Key",
		"Model resolves live entity display_name, legacy plain strings, and deleted-entity fallback"
	)
	_check(
		str(hero_link.get("entity_id", "")) == "ent_1"
		and str(hero_link.get("entity_slug", "")) == "commander_bella"
		and str(hero_link.get("display_name", "")) == "Commander Bella"
		and str(hero_link.get("label", "")) == "Old Bella Name"
		and str(donor_link.get("entity_id", "")) == ""
		and str(donor_link.get("display_name", "")) == "Chief Engineer Orlov"
		and str(helper_link.get("entity_id", "")) == "ent_deleted_99"
		and str(helper_link.get("entity_slug", "")) == "",
		"Model populates bible.propp_archetype_links with entity_id, entity_slug, display_name, label"
	)
	var beats: Array = model.get("beats", [])
	var b0_fm: Dictionary = (beats[0] as Dictionary).get("framework_meta", {})
	var b2_fm: Dictionary = (beats[2] as Dictionary).get("framework_meta", {})
	var b3: Dictionary = beats[3] as Dictionary
	_check(
		str(b0_fm.get("framework_id", "")) == "propp"
		and str(b0_fm.get("stage_id", "")) == "propp_8"
		and str(b0_fm.get("propp_symbol", "")) == "A"
		and str(b0_fm.get("propp_subtype", "")) == "A⁹"
		and int(b0_fm.get("move_index", 0)) == 1
		and str(b0_fm.get("move_label", "")) == "Move 1: Descent"
		and int(b0_fm.get("repeat", 0)) == 3
		and str(b2_fm.get("framework_id", "")) == "campbell"
		and str(b2_fm.get("stage_id", "")) == "campbell_1"
		and not b3.has("framework_meta"),
		"Model preserves all 7 framework_meta fields on Propp/Campbell beats and omits on plain beats"
	)

	var json_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, proj, "", "en"
	)
	var jparsed: Variant = JSON.parse_string(json_out)
	_check(
		jparsed is Dictionary,
		"JSON export with entity-bound archetypes and framework_meta is valid"
	)
	if jparsed is Dictionary:
		var jd: Dictionary = jparsed
		var jbible: Dictionary = jd.get("bible", {})
		var jarch: Dictionary = jbible.get("propp_archetypes", {})
		var jlinks: Dictionary = jbible.get("propp_archetype_links", {})
		var jbeats: Array = jd.get("beats", [])
		var jb0_fm: Dictionary = (jbeats[0] as Dictionary).get("framework_meta", {})
		_check(
			str(jarch.get("hero", "")) == "Commander Bella"
			and not str(jarch.get("hero", "")).contains("entity_id")
			and str((jlinks.get("hero", {}) as Dictionary).get("entity_slug", ""))
				== "commander_bella"
			and str(jb0_fm.get("propp_subtype", "")) == "A⁹"
			and not (jbeats[3] as Dictionary).has("framework_meta"),
			"JSON export emits resolved archetypes, propp_archetype_links, and beat framework_meta"
		)

	var ink_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, proj, "", "en"
	)
	_check(
		ink_out.contains("// @kgb.bible.propp_archetype.hero: Commander Bella")
		and not ink_out.contains("// @kgb.bible.propp_archetype.hero: {")
		and ink_out.contains(
			"// @kgb.bible.propp_archetype_link.hero: entity_id=ent_1 | "
			+ "entity_slug=commander_bella | display_name=Commander Bella"
		)
		and not ink_out.contains("// @kgb.bible.propp_archetype_link.donor:")
		and ink_out.contains("# framework:propp")
		and ink_out.contains("# framework_stage:propp_8")
		and ink_out.contains("# propp_symbol:A")
		and ink_out.contains("# propp_subtype:A⁹")
		and ink_out.contains("# propp_move:Move 1: Descent")
		and ink_out.contains("# propp_repeat:3")
		and ink_out.contains("# framework:campbell")
		and ink_out.contains("# framework_stage:campbell_1")
		and not ink_out.contains("--- ==="),
		"Ink export emits resolved archetypes, bound archetype links, and sanitized framework_meta tags"
	)

	var yarn_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, proj, "", "en"
	)
	_check(
		yarn_out.contains("// @kgb.bible.propp_archetype.hero: Commander Bella")
		and not yarn_out.contains("// @kgb.bible.propp_archetype.hero: {")
		and yarn_out.contains(
			"// @kgb.bible.propp_archetype_link.hero: entity_id=ent_1 | "
			+ "entity_slug=commander_bella | display_name=Commander Bella"
		)
		and not yarn_out.contains("// @kgb.bible.propp_archetype_link.donor:")
		and yarn_out.contains("framework_id: propp")
		and yarn_out.contains("framework_stage: propp_8")
		and yarn_out.contains("propp_symbol: A")
		and yarn_out.contains("propp_subtype: A⁹")
		and yarn_out.contains("propp_move: Move 1: Descent")
		and yarn_out.contains("propp_repeat: 3")
		and yarn_out.contains("framework_id: campbell")
		and yarn_out.contains("framework_stage: campbell_1")
		and yarn_out.count("---") == 4 and yarn_out.count("===") == 4,
		"Yarn export emits resolved archetypes, bound links, framework headers, and balanced delimiters"
	)

	var twee_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, proj, "", "en"
	)
	var km_idx: int = twee_out.find(":: KGBMetadata [metadata nonplayable]")
	var km_start: int = twee_out.find("\n", km_idx) + 1
	var km_next: int = twee_out.find("\n:: ", km_start)
	var km_parsed: Variant = JSON.parse_string(
		twee_out.substr(km_start, km_next - km_start).strip_edges()
	)
	var twee_meta_ok: bool = false
	if km_parsed is Dictionary:
		var tbible: Dictionary = (km_parsed as Dictionary).get("bible", {})
		var tarch: Dictionary = tbible.get("propp_archetypes", {})
		var tlinks: Dictionary = tbible.get("propp_archetype_links", {})
		twee_meta_ok = (
			str(tarch.get("hero", "")) == "Commander Bella"
			and str((tlinks.get("hero", {}) as Dictionary).get("entity_slug", "")) == "commander_bella"
		)
	_check(
		twee_meta_ok
		and twee_out.contains("framework_propp")
		and twee_out.contains("stage_propp_8")
		and twee_out.contains("propp_a")
		and twee_out.contains("propp_fn_11")
		and twee_out.contains("move_1")
		and twee_out.contains("framework_campbell")
		and twee_out.contains("stage_campbell_1")
		and twee_out.contains("\"framework_meta\":")
		and twee_out.contains("\"propp_subtype\":\"A⁹\""),
		"Twee 3 export emits propp_archetype_links in KGBMetadata and framework_meta in tags/JSON"
	)

	var articy_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, proj, "", "en"
	)
	var aparsed: Variant = JSON.parse_string(articy_out)
	var articy_ok: bool = false
	if aparsed is Dictionary:
		var adoc: Dictionary = aparsed
		var pkgs: Array = adoc.get("Packages", [])
		var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
		var abible: Dictionary = {}
		var dlg_tpl_by_uid: Dictionary = {}
		for m_var: Variant in models:
			if not (m_var is Dictionary):
				continue
			var m: Dictionary = m_var
			var mtype: String = str(m.get("Type", ""))
			var mprops: Dictionary = m.get("Properties", {})
			var mtpl: Dictionary = m.get("Template", {})
			if mtype == "Document" and str(mprops.get("TechnicalName", "")) == "KgbGameBible":
				abible = mtpl.get("KgbBible", {})
			elif mtype == "Dialogue":
				dlg_tpl_by_uid[str(mprops.get("ExternalId", ""))] = mtpl.get("KgbBeat", {})
		var aarch: Dictionary = abible.get("ProppArchetypes", {})
		var alinks: Dictionary = abible.get("ProppArchetypeLinks", {})
		var pa: Dictionary = dlg_tpl_by_uid.get("b_propp_a", {})
		var pc: Dictionary = dlg_tpl_by_uid.get("b_campbell", {})
		var pp: Dictionary = dlg_tpl_by_uid.get("b_plain", {})
		var pa_fm: Dictionary = pa.get("FrameworkMeta", {})
		var pc_fm: Dictionary = pc.get("FrameworkMeta", {})
		articy_ok = (
			str(aarch.get("hero", "")) == "Commander Bella"
			and str((alinks.get("hero", {}) as Dictionary).get("entity_id", "")) == "ent_1"
			and str(pa_fm.get("propp_subtype", "")) == "A⁹"
			and int(pa_fm.get("repeat", 0)) == 3
			and str(pc_fm.get("framework_id", "")) == "campbell"
			and not pp.has("FrameworkMeta")
		)
	_check(
		articy_ok,
		"articy:draft export emits KgbGameBible archetype links and Dialogue Template FrameworkMeta"
	)

	# Verify live entity rename propagates to all 5 formats even with stale binding label.
	var ents_arr: Array = (proj["bible"] as Dictionary)["entities"]
	for e_var: Variant in ents_arr:
		if e_var is Dictionary and str((e_var as Dictionary).get("id", "")) == "ent_1":
			(e_var as Dictionary)["display_name"] = "Admiral Bella"
	var rename_ok: bool = true
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var out: String = NarrativeExporterCls.export_project(fid, proj, "", "en")
		if not out.contains("Admiral Bella") or out.contains("propp_archetype.hero: {"):
			rename_ok = false
	_check(
		rename_ok,
		"Renaming a linked entity propagates live display_name across all 5 export formats"
	)


func _test_twee_propp_symbol_tags() -> void:
	var sym_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_twee_propp_syms", "Twee Propp Symbols", "Chapter 1"
	)
	var chs: Array = sym_proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var non_ascii_cases: Array = [
		["α", "propp_fn_0"],
		["β", "propp_fn_1"],
		["γ", "propp_fn_2"],
		["δ", "propp_fn_3"],
		["ε", "propp_fn_4"],
		["ζ", "propp_fn_5"],
		["η", "propp_fn_6"],
		["θ", "propp_fn_7"],
		["↑", "propp_fn_11"],
		["↓", "propp_fn_20"]
	]
	for idx: int in range(non_ascii_cases.size()):
		var pair: Array = non_ascii_cases[idx]
		cells["a0_r0_c%d" % idx] = {
			"beat_uid": "b_na_%d" % idx,
			"seq_code": "%04d" % ((idx + 1) * 10),
			"custom_title": "Non-ASCII %d" % idx,
			"beat_ids": [1],
			"framework_meta": {
				"framework_id": "propp",
				"stage_id": "propp_%d" % idx,
				"propp_symbol": str(pair[0]),
				"propp_subtype": "",
				"move_index": 0,
				"move_label": "",
				"repeat": 1
			}
		}
	cells["a0_r1_c0"] = {
		"beat_uid": "b_ascii_a",
		"seq_code": "0200",
		"custom_title": "ASCII Villainy",
		"beat_ids": [1],
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "propp_8",
			"propp_symbol": "A",
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
	}
	cells["a0_r1_c1"] = {
		"beat_uid": "b_unknown_uni",
		"seq_code": "0210",
		"custom_title": "Unknown Unicode",
		"beat_ids": [1],
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "propp_custom",
			"propp_symbol": "★",
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
	}
	cells["a0_r1_c2"] = {
		"beat_uid": "b_punct_only",
		"seq_code": "0220",
		"custom_title": "Punctuation Only",
		"beat_ids": [1],
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "propp_punct",
			"propp_symbol": "---",
			"propp_subtype": "",
			"move_index": 0,
			"move_label": "",
			"repeat": 1
		}
	}
	var twee_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, ProjectSchemaCls.normalize_project(sym_proj), "", "en"
	)
	var all_non_ascii_ok: bool = true
	for pair_var: Variant in non_ascii_cases:
		var pair: Array = pair_var
		if not twee_out.contains(str(pair[1])):
			all_non_ascii_ok = false
	_check(
		all_non_ascii_ok,
		"Twee 3 emits semantic propp_fn_<N> tags for all 10 non-ASCII Propp symbols (α..θ, ↑, ↓)"
	)
	var ascii_idx: int = twee_out.find(":: beat_b_ascii_a ")
	var ascii_end: int = twee_out.find("\n", ascii_idx)
	var ascii_hdr: String = twee_out.substr(ascii_idx, ascii_end - ascii_idx)
	_check(
		ascii_hdr.contains("propp_a") and not ascii_hdr.contains("propp_fn_8"),
		"Twee 3 keeps ASCII Propp symbol 'A' mapped to propp_a instead of propp_fn_8"
	)
	var expected_unk: String = "propp_%s" % NarrativeExportModelCls.sanitize_identifier("★", "")
	var unk_idx: int = twee_out.find(":: beat_b_unknown_uni ")
	var unk_end: int = twee_out.find("\n", unk_idx)
	var unk_hdr: String = twee_out.substr(unk_idx, unk_end - unk_idx)
	_check(
		expected_unk.begins_with("propp_u_") and unk_hdr.contains(expected_unk),
		"Twee 3 falls back to deterministic propp_u_<hash> for unknown non-ASCII symbols"
	)
	var punct_idx: int = twee_out.find(":: beat_b_punct_only ")
	var punct_end: int = twee_out.find("\n", punct_idx)
	var punct_hdr: String = twee_out.substr(punct_idx, punct_end - punct_idx)
	var punct_lb: int = punct_hdr.find("[")
	var punct_rb: int = punct_hdr.find("]", punct_lb)
	var punct_tags: String = (
		punct_hdr.substr(punct_lb + 1, punct_rb - punct_lb - 1)
		if punct_lb >= 0 and punct_rb > punct_lb else ""
	)
	var has_propp_tag: bool = false
	for tok: String in punct_tags.split(" ", false):
		if tok.begins_with("propp_"):
			has_propp_tag = true
	_check(
		not punct_tags.is_empty() and not has_propp_tag,
		"Twee 3 skips empty propp_ tag for ASCII punctuation-only propp_symbol"
	)


func _build_synopsis_fixture_project() -> Dictionary:
	var syn_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_synopsis_proj", "Synopsis Parity Test", "Chapter 1 - Outline"
	)
	var chs: Array = syn_proj["chapters"]
	var ch1: Dictionary = chs[0]
	var mat: Dictionary = ch1["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_syn",
		"seq_code": "0100",
		"custom_title": "Synopsis Only",
		"beat_ids": [1],
		"synopsis": "Scout the flooded platform for a dry switch.",
		"notes": "",
		"locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_supersede",
		"seq_code": "0110",
		"custom_title": "Updated Synopsis",
		"beat_ids": [2],
		"synopsis": "Bypass the turbine room via the ceiling vent.",
		"notes": "Stale legacy turbine note.",
		"locked": false
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_drafted",
		"seq_code": "0120",
		"custom_title": "Drafted Plus Synopsis",
		"beat_ids": [3],
		"synopsis": "Orlov reveals the flooded lock override.",
		"notes": "Old draft note.",
		"locked": false
	}
	cells["a0_r0_c3"] = {
		"beat_uid": "b_legacy",
		"seq_code": "0130",
		"custom_title": "Legacy Notes Only",
		"beat_ids": [4],
		"synopsis": "",
		"notes": "Legacy floodwater rises along the rails.",
		"locked": false
	}
	var scr: Dictionary = syn_proj["script"]
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_drafted"] = (
		"INT. VALVE ROOM - NIGHT\n\n"
		+ "ORLOV\nPull the red breaker."
	)
	return ProjectSchemaCls.normalize_project(syn_proj)


func _test_synopsis_export_mapping() -> void:
	_check(
		NarrativeExportModelCls.EXPORT_SCHEMA_VERSION == 1,
		"NarrativeExportModel.EXPORT_SCHEMA_VERSION remains 1"
	)
	var syn_proj: Dictionary = _build_synopsis_fixture_project()
	var syn_txt: String = "Scout the flooded platform for a dry switch."
	var upd_txt: String = "Bypass the turbine room via the ceiling vent."
	var stale_txt: String = "Stale legacy turbine note."
	var draft_syn: String = "Orlov reveals the flooded lock override."
	var draft_line: String = "Pull the red breaker."
	var legacy_txt: String = "Legacy floodwater rises along the rails."

	var json_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, syn_proj, "", "en"
	)
	var json_parsed: Variant = JSON.parse_string(json_out)
	_check(json_parsed is Dictionary, "Synopsis fixture produces valid Canonical JSON")
	if json_parsed is Dictionary:
		var beats_by_uid: Dictionary = {}
		for b_var: Variant in (json_parsed as Dictionary).get("beats", []):
			if b_var is Dictionary:
				var b: Dictionary = b_var
				beats_by_uid[str(b.get("beat_uid", ""))] = b
		var b_syn: Dictionary = beats_by_uid.get("b_syn", {})
		var b_sup: Dictionary = beats_by_uid.get("b_supersede", {})
		var b_drf: Dictionary = beats_by_uid.get("b_drafted", {})
		var b_leg: Dictionary = beats_by_uid.get("b_legacy", {})
		_check(
			str(b_syn.get("synopsis", "")) == syn_txt
			and str(b_syn.get("notes", "")) == ""
			and str(b_syn.get("script_text", "")) == syn_txt
			and not (b_syn.get("blocks", []) as Array).is_empty(),
			"Canonical JSON emits synopsis-only beat in synopsis, script_text, and blocks"
		)
		_check(
			str(b_sup.get("synopsis", "")) == upd_txt
			and str(b_sup.get("notes", "")) == stale_txt
			and str(b_sup.get("script_text", "")) == upd_txt
			and not str(b_sup.get("script_text", "")).contains(stale_txt),
			"Canonical JSON prefers updated synopsis over stale notes while retaining notes"
		)
		_check(
			str(b_drf.get("synopsis", "")) == draft_syn
			and str(b_drf.get("script_text", "")).contains(draft_line)
			and str(b_drf.get("notes", "")) == "Old draft note.",
			"Canonical JSON keeps script_body in script_text and preserves synopsis"
		)
		_check(
			str(b_leg.get("synopsis", "")) == legacy_txt
			and str(b_leg.get("notes", "")) == legacy_txt
			and str(b_leg.get("script_text", "")) == legacy_txt
			and not (b_leg.get("blocks", []) as Array).is_empty(),
			"Canonical JSON falls back to legacy notes when synopsis is empty"
		)

	var ink_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, syn_proj, "", "en"
	)
	_check(
		ink_out.contains(syn_txt) and ink_out.contains(upd_txt)
		and ink_out.contains("ORLOV: " + draft_line) and ink_out.contains(legacy_txt)
		and not ink_out.contains("// (Empty beat)") and not ink_out.contains(stale_txt),
		"Ink exporter renders synopsis-only, updated synopsis, drafted, and legacy notes beats"
	)

	var yarn_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, syn_proj, "", "en"
	)
	_check(
		yarn_out.contains(syn_txt) and yarn_out.contains(upd_txt)
		and yarn_out.contains("ORLOV: " + draft_line) and yarn_out.contains(legacy_txt)
		and not yarn_out.contains("// (Empty beat)") and not yarn_out.contains(stale_txt),
		"Yarn exporter renders synopsis-only, updated synopsis, drafted, and legacy notes beats"
	)

	var twee_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, syn_proj, "", "en"
	)
	_check(
		twee_out.contains(syn_txt) and twee_out.contains(upd_txt)
		and twee_out.contains("ORLOV: " + draft_line) and twee_out.contains(legacy_txt)
		and not twee_out.contains(stale_txt),
		"Twee 3 exporter renders synopsis-only, updated synopsis, drafted, and legacy notes beats"
	)

	var articy_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, syn_proj, "", "en"
	)
	var articy_parsed: Variant = JSON.parse_string(articy_out)
	_check(articy_parsed is Dictionary, "Synopsis fixture produces valid articy:draft JSON")
	if articy_parsed is Dictionary:
		var pkgs: Array = (articy_parsed as Dictionary).get("Packages", [])
		var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
		var dlg_tpl_by_uid: Dictionary = {}
		var frag_by_uid: Dictionary = {}
		for m_var: Variant in models:
			if not (m_var is Dictionary):
				continue
			var m: Dictionary = m_var
			var mtype: String = str(m.get("Type", ""))
			var props: Dictionary = m.get("Properties", {})
			var tpl: Dictionary = m.get("Template", {})
			if mtype == "Dialogue":
				dlg_tpl_by_uid[str(props.get("ExternalId", ""))] = tpl.get("KgbBeat", {})
			elif mtype == "DialogueFragment":
				var buid: String = str(
					(tpl.get("KgbDialogueTurn", {}) as Dictionary).get("BeatUid", "")
				)
				if not frag_by_uid.has(buid):
					frag_by_uid[buid] = props
		var p_syn: Dictionary = frag_by_uid.get("b_syn", {})
		var p_sup: Dictionary = frag_by_uid.get("b_supersede", {})
		var p_drf: Dictionary = frag_by_uid.get("b_drafted", {})
		var d_drf: Dictionary = dlg_tpl_by_uid.get("b_drafted", {})
		var p_leg: Dictionary = frag_by_uid.get("b_legacy", {})
		_check(
			str(p_syn.get("Text", "")) == syn_txt
			and str(p_syn.get("StageDirections", "")) == syn_txt,
			"articy:draft maps synopsis-only beat to Text and StageDirections"
		)
		_check(
			str(p_sup.get("Text", "")) == upd_txt
			and str(p_sup.get("StageDirections", "")) == upd_txt,
			"articy:draft prefers updated synopsis over stale notes in Text and StageDirections"
		)
		_check(
			str(p_drf.get("Text", "")).contains(draft_line)
			and str(p_drf.get("StageDirections", "")).contains("INT. VALVE ROOM - NIGHT")
			and str(d_drf.get("Synopsis", "")) == draft_syn,
			"articy:draft emits turn Text/StageDirections and preserves beat Synopsis in Dialogue Template"
		)
		_check(
			str(p_leg.get("Text", "")) == legacy_txt
			and str(p_leg.get("StageDirections", "")) == legacy_txt,
			"articy:draft falls back to legacy notes in Text and StageDirections"
		)

	var fallback_model: Dictionary = {
		"schema_version": 2,
		"project": {"id": "direct_fb", "title": "Direct Fallback", "premise": ""},
		"bible": {},
		"chapters": [{"id": "ch_1", "chapter_num": 1, "title": "Ch 1", "mission": ""}],
		"beats": [{
			"node_id": "beat_b_fb",
			"beat_uid": "b_fb",
			"seq_code": "0100",
			"seq_label": "SEQ. 0100",
			"heading": "SEQ. 0100",
			"title": "Fallback",
			"chapter_id": "ch_1",
			"chapter_title": "Ch 1",
			"synopsis": "",
			"notes": "Direct legacy stage note.",
			"script_text": "Direct script text.",
			"beat_ids": [],
			"tags": [],
			"links": []
		}]
	}
	var direct_articy: Variant = JSON.parse_string(ArticyExporterCls.export_model(fallback_model))
	var direct_ok: bool = false
	if direct_articy is Dictionary:
		var d_pkgs: Array = (direct_articy as Dictionary).get("Packages", [])
		var d_models: Array = (
			(d_pkgs[0] as Dictionary).get("Models", []) if not d_pkgs.is_empty() else []
		)
		for m_var: Variant in d_models:
			if m_var is Dictionary and str((m_var as Dictionary).get("Type", "")) == "DialogueFragment":
				var props: Dictionary = (m_var as Dictionary).get("Properties", {})
				direct_ok = (
					str(props.get("StageDirections", "")) == "Direct legacy stage note."
					and str(props.get("Text", "")) == "Direct script text."
				)
	_check(
		direct_ok,
		"ArticyNarrativeExporter.export_model falls back from empty synopsis to notes"
	)


func _test_exporter_syntax_hardening_and_cyrillic_tags() -> void:
	_check(
		NarrativeExportModelCls.sanitize_identifier("stealth", "") == "stealth"
		and NarrativeExportModelCls.sanitize_identifier("b_1", "") == "b_1"
		and NarrativeExportModelCls.sanitize_identifier("", "") == ""
		and NarrativeExportModelCls.sanitize_identifier("   ", "fb") == "fb",
		"sanitize_identifier preserves existing ASCII and empty fallback behavior"
	)
	_check(
		NarrativeExportModelCls.sanitize_identifier("стелс", "") == "stels"
		and NarrativeExportModelCls.sanitize_identifier("диалог", "") == "dialog"
		and NarrativeExportModelCls.sanitize_identifier("Стелс 01", "") == "stels_01",
		"sanitize_identifier transliterates Russian Cyrillic tags to deterministic ASCII"
	)
	var jp_a: String = NarrativeExportModelCls.sanitize_identifier("日本語", "")
	var jp_b: String = NarrativeExportModelCls.sanitize_identifier("日本語", "")
	_check(
		jp_a == jp_b and jp_a.begins_with("u_") and jp_a.length() == 10,
		"sanitize_identifier produces deterministic short hash fallback for non-Cyrillic Unicode"
	)

	var edge_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_hardening_proj", "Syntax Hardening", "Chapter 1 - Edge Cases"
	)
	var chs: Array = edge_proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_edge_1",
		"seq_code": "0100",
		"custom_title": "Edge Beat 1",
		"beat_ids": [1],
		"tags": ["stealth", "стелс", "диалог", "intro"],
		"locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_edge_2",
		"seq_code": "0110",
		"custom_title": "Edge Beat 2",
		"beat_ids": [2],
		"tags": ["日本語"],
		"locked": false
	}
	var bs: Dictionary = (edge_proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_edge_1"] = (
		"*italic*\n\n"
		+ "**bold**\n\n"
		+ "- dash\n\n"
		+ "+ plus\n\n"
		+ "!~5 minutes\n\n"
		+ "Wait<>here\n\n"
		+ "-> next\n\n"
		+ "---\n\n"
		+ "!=== divider\n\n"
		+ "[[Draft note]]\n\n"
		+ "She checks the valve [[Inline note]] quietly."
	)
	bs["ch_1::b_edge_2"] = "Quiet corridor."
	edge_proj = ProjectSchemaCls.normalize_project(edge_proj)

	var ink_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, edge_proj, "", "en"
	)
	_check(
		ink_out.contains("\n\\*italic* #id:b_edge_1_")
		and ink_out.contains("\n\\**bold** #id:b_edge_1_")
		and ink_out.contains("\n\\- dash #id:b_edge_1_")
		and ink_out.contains("\n\\+ plus #id:b_edge_1_")
		and ink_out.contains("\n\\~5 minutes #id:b_edge_1_")
		and ink_out.contains("Wait<\\>here #id:b_edge_1_")
		and not ink_out.contains("Wait<>here"),
		"Ink exporter escapes leading *, +, -, ~ tokens and inline <> glue"
	)

	var direct_model: Dictionary = {
		"schema_version": 2,
		"project": {"id": "direct_esc", "title": "Direct Escape", "premise": ""},
		"bible": {},
		"chapters": [{"id": "ch_1", "chapter_num": 1, "title": "Ch 1", "mission": ""}],
		"beats": [{
			"node_id": "beat_b_esc",
			"beat_uid": "b_esc",
			"seq_code": "0100",
			"seq_label": "SEQ. 0100",
			"heading": "SEQ. 0100",
			"title": "Direct",
			"chapter_id": "ch_1",
			"chapter_title": "Ch 1",
			"synopsis": "",
			"notes": "",
			"script_text": "",
			"beat_ids": [],
			"tags": ["stealth", "стелс", "диалог", "intro"],
			"blocks": [
				{"type": "action", "text": "*italic*"},
				{"type": "action", "text": "**bold**"},
				{"type": "action", "text": "- dash"},
				{"type": "action", "text": "+ plus"},
				{"type": "action", "text": "~5 minutes"},
				{"type": "action", "text": "Wait<>here"},
				{"type": "action", "text": "-> next"},
				{"type": "action", "text": "---"},
				{"type": "action", "text": "==="},
				{"type": "note", "text": "[[Draft note]]"},
				{"type": "action", "text": "Inline [[Draft note]] text"}
			],
			"links": []
		}]
	}

	var direct_ink: String = InkExporterCls.export_model(direct_model)
	_check(
		direct_ink.contains("\n\\*italic*\n")
		and direct_ink.contains("\n\\**bold**\n")
		and direct_ink.contains("\n\\- dash\n")
		and direct_ink.contains("\n\\+ plus\n")
		and direct_ink.contains("\n\\~5 minutes\n")
		and direct_ink.contains("\n\\===\n")
		and direct_ink.contains("Wait<\\>here"),
		"InkNarrativeExporter.export_model escapes all control tokens cleanly"
	)

	var yarn_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, edge_proj, "", "en"
	)
	var direct_yarn: String = YarnExporterCls.export_model(direct_model)
	_check(
		yarn_out.contains("\\-> next #line:b_edge_1_")
		and yarn_out.contains("\\-\\-\\- #line:b_edge_1_")
		and yarn_out.contains("\\=\\=\\= divider #line:b_edge_1_")
		and yarn_out.count("---") == 2 and yarn_out.count("===") == 2
		and direct_yarn.contains("\\-> next #line:b_esc_")
		and direct_yarn.contains("\\-\\-\\- #line:b_esc_")
		and direct_yarn.contains("\\=\\=\\= #line:b_esc_")
		and direct_yarn.count("---") == 1 and direct_yarn.count("===") == 1,
		"Yarn exporter escapes leading ->, ---, === and keeps balanced node delimiters"
	)
	_check(
		yarn_out.contains("stealth") and yarn_out.contains("stels")
		and yarn_out.contains("dialog") and yarn_out.contains("intro")
		and yarn_out.contains(jp_a),
		"Yarn exporter retains Cyrillic and non-ASCII beat tags as deterministic ASCII tokens"
	)

	var twee_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, edge_proj, "", "en"
	)
	var direct_twee: String = TweeExporterCls.export_model(direct_model)
	_check(
		not twee_out.contains("[[Draft note]]")
		and not twee_out.contains("[[Inline note]]")
		and twee_out.contains("<!-- Draft note -->")
		and twee_out.contains("She checks the valve &#91;&#91;Inline note&#93;&#93; quietly.")
		and twee_out.contains("[[Next->beat_b_edge_2]]")
		and not direct_twee.contains("[[Draft note]]")
		and direct_twee.contains("<!-- Draft note -->")
		and direct_twee.contains("Inline &#91;&#91;Draft note&#93;&#93; text"),
		"Twee 3 exporter emits notes as HTML comments, escapes inline [[...]], and preserves links"
	)
	_check(
		twee_out.contains("stealth") and twee_out.contains("stels")
		and twee_out.contains("dialog") and twee_out.contains("intro")
		and twee_out.contains(jp_a),
		"Twee 3 exporter retains Cyrillic and non-ASCII beat tags as deterministic ASCII tokens"
	)
	var yarn_out_2: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, edge_proj, "", "en"
	)
	var twee_out_2: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, edge_proj, "", "en"
	)
	_check(
		yarn_out == yarn_out_2 and twee_out == twee_out_2,
		"Hardened Yarn and Twee 3 exports remain byte-for-byte deterministic with Cyrillic tags"
	)


func _test_conditions_cyclic_choices_and_edge_escaping() -> void:
	# 1. Flag condition parser checks
	var f_pos: Dictionary = NarrativeExportModelCls.parse_flag_condition("has_key")
	var f_bang: Dictionary = NarrativeExportModelCls.parse_flag_condition("!has_key")
	var f_not: Dictionary = NarrativeExportModelCls.parse_flag_condition("not has_key")
	var f_prose: Dictionary = NarrativeExportModelCls.parse_flag_condition(
		"if player spared the informant"
	)
	var f_kw: Dictionary = NarrativeExportModelCls.parse_flag_condition("true")
	_check(
		bool(f_pos.get("is_flag", false)) and str(f_pos.get("flag", "")) == "has_key"
		and not bool(f_pos.get("negated", true))
		and bool(f_bang.get("is_flag", false)) and str(f_bang.get("flag", "")) == "has_key"
		and bool(f_bang.get("negated", false))
		and bool(f_not.get("is_flag", false)) and str(f_not.get("flag", "")) == "has_key"
		and bool(f_not.get("negated", false))
		and not bool(f_prose.get("is_flag", true))
		and not bool(f_prose.get("is_empty", true))
		and not bool(f_kw.get("is_flag", true)),
		"NarrativeExportModel.parse_flag_condition handles flags, negations, prose, and keywords"
	)

	# 2. Cyclic two-beat graph with flag conditions, negated flag, prose condition, and edge text
	var model: Dictionary = {
		"schema_version": 2,
		"project": {"id": "cond_edge", "title": "Conditions & Escapes", "premise": ""},
		"bible": {},
		"chapters": [{"id": "ch_1", "chapter_num": 1, "title": "Ch 1", "mission": ""}],
		"beats": [
			{
				"node_id": "beat_b_hub",
				"beat_uid": "b_hub",
				"seq_code": "0100",
				"seq_label": "SEQ. 0100",
				"heading": "SEQ. 0100",
				"title": "Hub",
				"chapter_id": "ch_1",
				"chapter_title": "Ch 1",
				"synopsis": "",
				"notes": "",
				"script_text": "",
				"beat_ids": [],
				"tags": [],
				"blocks": [
					{"type": "action", "text": "= stitch"},
					{"type": "action", "text": "==="},
					{"type": "action", "text": "<- thread"},
					{"type": "action", "text": "08:30: Station bell rings."},
					{"type": "dialogue", "character": "ALEX", "text": "Hello."},
					{"type": "dialogue", "character": "AGENT:01", "text": "Time is 08:30."},
					{"type": "parenthetical", "character": "ALEX", "text": "(to: Alex)"},
					{"type": "action", "text": "Ticket costs $50 for _contact (set: $x to 1)."}
				],
				"links": [
					{
						"target_beat_uid": "b_vault",
						"target_node_id": "beat_b_vault",
						"label": "Unlock vault <- left | right",
						"condition": "has_key",
						"is_implicit": false
					},
					{
						"target_beat_uid": "b_vault",
						"target_node_id": "beat_b_vault",
						"label": "Pick lock",
						"condition": "!has_key",
						"is_implicit": false
					},
					{
						"target_beat_uid": "b_vault",
						"target_node_id": "beat_b_vault",
						"label": "Call informant",
						"condition": "if player spared the informant",
						"is_implicit": false
					}
				]
			},
			{
				"node_id": "beat_b_vault",
				"beat_uid": "b_vault",
				"seq_code": "0110",
				"seq_label": "SEQ. 0110",
				"heading": "SEQ. 0110",
				"title": "Vault",
				"chapter_id": "ch_1",
				"chapter_title": "Ch 1",
				"synopsis": "",
				"notes": "",
				"script_text": "",
				"beat_ids": [],
				"tags": [],
				"blocks": [
					{"type": "action", "text": "Inside the vault."}
				],
				"links": [
					{
						"target_beat_uid": "b_hub",
						"target_node_id": "beat_b_hub",
						"label": "Return to hub",
						"condition": "not alarm_tripped",
						"is_implicit": false
					}
				]
			}
		]
	}

	# Ink assertions
	var ink_out: String = InkExporterCls.export_model(model)
	_check(
		ink_out.contains("VAR has_key = false")
		and ink_out.contains("VAR alarm_tripped = false")
		and ink_out.contains("+ {has_key} [Unlock vault <- left \\| right] -> beat_b_vault")
		and ink_out.contains("+ {not has_key} [Pick lock] -> beat_b_vault")
		and ink_out.contains("+ {not alarm_tripped} [Return to hub] -> beat_b_hub")
		and ink_out.contains("// @condition: if player spared the informant")
		and ink_out.contains("+ [Call informant] -> beat_b_vault")
		and not ink_out.contains("* ["),
		"Ink exporter emits VAR defaults, native guards, prose comments, and sticky + choices"
	)
	_check(
		ink_out.contains("\n\\= stitch\n")
		and ink_out.contains("\n\\===\n")
		and ink_out.contains("\n\\<- thread\n"),
		"Ink exporter escapes leading = stitch, ===, and <- thread with backslashes"
	)

	# Yarn assertions
	var yarn_out: String = YarnExporterCls.export_model(model)
	_check(
		yarn_out.contains("<<declare $has_key = false>>")
		and yarn_out.contains("<<declare $alarm_tripped = false>>")
		and yarn_out.contains("-> Unlock vault <- left | right <<if $has_key>> #line:b_hub_")
		and yarn_out.contains("-> Pick lock <<if not $has_key>> #line:b_hub_")
		and yarn_out.contains("-> Return to hub <<if not $alarm_tripped>> #line:b_vault_")
		and yarn_out.contains("// @condition: if player spared the informant")
		and yarn_out.contains("-> Call informant #line:b_hub_")
		and yarn_out.count("---") == 2 and yarn_out.count("===") == 2,
		"Yarn exporter emits <<declare>>, <<if>> guards, prose comments, and balanced delimiters"
	)
	_check(
		yarn_out.contains("08\\:30\\: Station bell rings. #line:b_hub_")
		and yarn_out.contains("ALEX: Hello. #line:b_hub_")
		and yarn_out.contains("AGENT\\:01: Time is 08:30. #line:b_hub_"),
		"Yarn exporter escapes narration and speaker colons while preserving dialogue delimiter"
	)

	# Twee 3 / Harlowe assertions
	var twee_out: String = TweeExporterCls.export_model(model)
	_check(
		twee_out.contains(":: KGBInit [startup]")
		and twee_out.contains("(set: $has_key to false)")
		and twee_out.contains("(set: $alarm_tripped to false)")
		and twee_out.contains("(if: $has_key)[ [[Unlock vault  -  left / right->beat_b_vault]] ]")
		and twee_out.contains("(if: not $has_key)[ [[Pick lock->beat_b_vault]] ]")
		and twee_out.contains("(if: not $alarm_tripped)[ [[Return to hub->beat_b_hub]] ]")
		and twee_out.contains("<!-- @condition: if player spared the informant -->")
		and twee_out.contains("[[Call informant->beat_b_vault]]"),
		"Twee 3 exporter emits startup defaults, Harlowe (if:) guards, comments, and safe labels"
	)
	_check(
		not twee_out.contains("<- left")
		and not twee_out.contains("left | right")
		and twee_out.contains("ALEX &#40;to: Alex)")
		and not twee_out.contains("(to: Alex)")
		and twee_out.contains("Ticket costs &#36;50 for &#95;contact &#40;set: &#36;x to 1).")
		and not twee_out.contains("$50")
		and not twee_out.contains(" _contact"),
		"Twee 3 exporter sanitizes <-/| link separators and escapes Harlowe macros and sigils"
	)

	# 3. Single unlabeled conditional link across all three exporters
	var single_cond_model: Dictionary = {
		"schema_version": 2,
		"project": {"id": "single_cond", "title": "Single Cond", "premise": ""},
		"bible": {},
		"chapters": [{"id": "ch_1", "chapter_num": 1, "title": "Ch 1", "mission": ""}],
		"beats": [
			{
				"node_id": "beat_b_1",
				"beat_uid": "b_1",
				"seq_code": "0100",
				"seq_label": "SEQ. 0100",
				"heading": "SEQ. 0100",
				"title": "Start",
				"chapter_id": "ch_1",
				"chapter_title": "Ch 1",
				"synopsis": "",
				"notes": "",
				"script_text": "",
				"beat_ids": [],
				"tags": [],
				"blocks": [{"type": "action", "text": "Gate ahead."}],
				"links": [{
					"target_beat_uid": "b_2",
					"target_node_id": "beat_b_2",
					"label": "",
					"condition": "has_pass",
					"is_implicit": false
				}]
			},
			{
				"node_id": "beat_b_2",
				"beat_uid": "b_2",
				"seq_code": "0110",
				"seq_label": "SEQ. 0110",
				"heading": "SEQ. 0110",
				"title": "End",
				"chapter_id": "ch_1",
				"chapter_title": "Ch 1",
				"synopsis": "",
				"notes": "",
				"script_text": "",
				"beat_ids": [],
				"tags": [],
				"blocks": [{"type": "action", "text": "Through the gate."}],
				"links": []
			}
		]
	}
	var s_ink: String = InkExporterCls.export_model(single_cond_model)
	var s_yarn: String = YarnExporterCls.export_model(single_cond_model)
	var s_twee: String = TweeExporterCls.export_model(single_cond_model)
	_check(
		s_ink.contains("VAR has_pass = false")
		and s_ink.contains("{has_pass:\n    -> beat_b_2\n}")
		and s_yarn.contains("<<declare $has_pass = false>>")
		and s_yarn.contains("<<if $has_pass>>\n    <<jump beat_b_2>>\n<<endif>>")
		and s_twee.contains("(set: $has_pass to false)")
		and s_twee.contains("(if: $has_pass)[ [[Next->beat_b_2]] ]"),
		"Single unlabeled conditional link emits native guard across Ink, Yarn, and Twee 3"
	)


func _test_existing_exports_regression(proj: Dictionary) -> void:
	var f_out: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	var m_out: String = ScreenplayModelCls.export_project_markdown(proj, "", "en")
	var h_out: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	var gdd_out: String = ProjectSchemaCls.format_one_page_gdd_markdown(proj, "en")
	_check(
		f_out.contains("Title: Bella Tunnel Vision") and m_out.contains("```fountain")
		and h_out.contains("Courier New") and gdd_out.contains("One-Page GDD"),
		"Existing Fountain, Markdown, HTML, and One-Page GDD exports remain intact"
	)


func _test_ui_integration(proj: Dictionary) -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available for UI integration checks")
	if ds == null:
		return
	var saved_dir: String = str(ds.get(&"md_export_dir"))
	var tmp_dir: String = "/tmp/kgb_exporter_test_out"
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	ds.set(&"md_export_dir", tmp_dir)
	var created_paths: Array[String] = []
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var ext: String = str(spec.get("ext", ""))
		var content: String = NarrativeExporterCls.export_project(fid, proj, "", "en")
		var path: String = str(ds.call(&"export_text_file", "Bella_Test", ext, content))
		var exists: bool = not path.is_empty() and FileAccess.file_exists(path)
		_check(
			exists and path.ends_with("." + ext),
			"DataStore.export_text_file writes .%s cleanly" % ext
		)
		if exists:
			created_paths.append(path)
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_res is PackedScene:
		var sc: Node = (sc_res as PackedScene).instantiate()
		root.add_child(sc)
		var exp_btn: MenuButton = sc.find_child("ExportPdfBtn", true, false) as MenuButton
		var exp_popup: PopupMenu = exp_btn.get_popup() if exp_btn != null else null
		var eng_count: int = 0
		if exp_popup != null:
			for idx: int in range(exp_popup.item_count):
				if exp_popup.get_item_id(idx) >= 100:
					eng_count += 1
		_check(
			exp_btn != null and eng_count == 5,
			"ScreenplayTab consolidated Export menu has 5 Game Engine format entries"
		)
		sc.set(&"_project", proj)
		sc.set(&"_scope_chapter_id", "ch_2")
		sc.call(&"_on_export_menu_selected", 100)
		var sc_target: String = tmp_dir.path_join("screenplay_ch2_test.ink")
		sc.call(&"_on_export_file_selected", sc_target)
		var sc_deadline: int = Time.get_ticks_msec() + 15000
		while bool(sc.get(&"_export_busy")) and Time.get_ticks_msec() < sc_deadline:
			await process_frame
		var sc_status: Label = sc.find_child("StatusLabel", true, false) as Label
		var sc_msg: String = sc_status.text if sc_status != null else ""
		var sc_txt: String = (
			FileAccess.get_file_as_string(sc_target) if FileAccess.file_exists(sc_target) else ""
		)
		_check(
			sc_msg.begins_with("Exported:") and FileAccess.file_exists(sc_target)
			and sc_txt.contains("beat_b_4") and not sc_txt.contains("beat_b_1"),
			"ScreenplayTab Export Engine honors chapter filter and reports saved path in status bar"
		)
		if FileAccess.file_exists(sc_target):
			created_paths.append(sc_target)
		root.remove_child(sc)
		sc.free()
	var pr_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pr_res is PackedScene:
		var pr: Node = (pr_res as PackedScene).instantiate()
		root.add_child(pr)
		var card: PanelContainer = pr.call(&"_build_project_card", proj)
		var card_menu: MenuButton = card.find_child("ExportMenuBtn", true, false) as MenuButton
		var eng_sub: PopupMenu = (
			card_menu.get_popup().get_node_or_null("ExportEngineSubmenu") as PopupMenu
			if card_menu != null else null
		)
		_check(
			card_menu != null and eng_sub != null and eng_sub.item_count == 5,
			"ProjectsTab project card has ExportMenuBtn with 5-item ExportEngineSubmenu"
		)
		card.free()
		var tmp_pid: String = "test_proj_tab_exp"
		ds.call(&"save_project", tmp_pid, proj)
		pr.call(&"_on_export_engine_selected", 4, tmp_pid)
		var pr_status: Label = pr.find_child("StatusLabel", true, false) as Label
		var pr_msg: String = pr_status.text if pr_status != null else ""
		var pr_path: String = pr_msg.trim_prefix("Exported: ").split(" + ")[0].strip_edges()
		_check(
			pr_msg.begins_with("Exported:") and pr_path.ends_with(".articy.json")
			and FileAccess.file_exists(pr_path),
			"ProjectsTab Export Engine Data writes .articy.json and reports saved path"
		)
		if FileAccess.file_exists(pr_path):
			created_paths.append(pr_path)
		ds.call(&"delete_project", tmp_pid)
		root.remove_child(pr)
		pr.free()
	for p: String in created_paths:
		DirAccess.remove_absolute(p)
	ds.set(&"md_export_dir", saved_dir)


func _build_diagnostics_fixture_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_diag_proj",
		"Diagnostics Test Project",
		"Chapter 1",
		3, 3, 4,
		"Test all six export diagnostic categories."
	)
	var bible: Dictionary = proj["bible"]
	bible["entities"] = [
		{
			"id": "ent_hero",
			"slug": "hero_agent",
			"type": "character",
			"display_name": "Agent Zero",
			"role": "Lead",
			"aliases": ["ZERO"],
			"summary": "Field operative",
			"is_protagonist": true
		}
	]
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2", 3, 3, 4, "Next mission", "ch_2"
	)
	var chs: Array = proj["chapters"]
	chs.append(ch2)
	var ch1: Dictionary = chs[0]
	var ch1_cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	ch1_cells["a0_r0_c0"] = {
		"beat_uid": "d_1",
		"seq_code": "0100",
		"custom_title": "Broken And External",
		"beat_ids": [1],
		"entity_tags": {
			"character_ids": ["ent_hero", "ent_missing_ghost"],
			"location_ids": [],
			"item_ids": [],
			"enemy_ids": []
		},
		"links": [
			{"target": "nonexistent_target", "label": "Broken door"},
			{"target": "ch_2::d_ext", "label": "Cross to chapter 2"}
		],
		"notes": "",
		"locked": false
	}
	ch1_cells["a0_r0_c1"] = {
		"beat_uid": "d_2",
		"seq_code": "0150",
		"custom_title": "Ambiguous Branch",
		"beat_ids": [4],
		"links": [
			{"target": "0150", "label": "Loop ambiguous seq"}
		],
		"notes": "",
		"locked": false
	}
	ch1_cells["a0_r0_c2"] = {
		"beat_uid": "d_3",
		"seq_code": "0150",
		"custom_title": "Duplicate Seq And Unmatched Speaker",
		"beat_ids": [7],
		"notes": "",
		"locked": false
	}
	var ch2_cells: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	ch2_cells["a0_r0_c0"] = {
		"beat_uid": "d_ext",
		"seq_code": "0200",
		"custom_title": "Chapter 2 Entry",
		"beat_ids": [15],
		"notes": "Arrival.",
		"locked": false
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::d_3"] = "MYSTERY_VOICE\nYou should not have come here."
	var normalized: Dictionary = ProjectSchemaCls.normalize_project(proj)
	# Inject broken link post-normalize so NarrativeExportModel.build tests dropped_links diagnostics.
	var n_ch1: Dictionary = (normalized["chapters"] as Array)[0]
	var n_cell0: Dictionary = ((n_ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	(n_cell0["links"] as Array).insert(0, {"target": "nonexistent_target", "label": "Broken door"})
	return normalized


func _test_export_diagnostics_and_stubs() -> void:
	var diag_proj: Dictionary = _build_diagnostics_fixture_project()
	var model_ch1: Dictionary = NarrativeExportModelCls.build(diag_proj, "ch_1", "en")
	var diag: Dictionary = model_ch1.get("diagnostics", {})
	var summary: Dictionary = diag.get("summary", {})
	_check(
		bool(diag.get("has_warnings", false))
		and int(summary.get("dropped_links_count", 0)) == 1
		and int(summary.get("external_chapter_links_count", 0)) == 1
		and int(summary.get("ambiguous_links_count", 0)) == 1
		and int(summary.get("dangling_entity_ids_count", 0)) == 1
		and int(summary.get("unresolved_speakers_count", 0)) == 1
		and int(summary.get("dead_end_beats_count", 0)) == 2
		and int(summary.get("total_warnings", 0)) == 7,
		"NarrativeExportModel.build reports all 6 diagnostic categories and exact summary totals"
	)
	var dropped: Array = diag.get("dropped_links", [])
	var ext_links: Array = diag.get("external_chapter_links", [])
	var ambig: Array = diag.get("ambiguous_links", [])
	var dangling: Array = diag.get("dangling_entity_ids", [])
	var speakers: Array = diag.get("unresolved_speakers", [])
	var dead_ends: Array = diag.get("dead_end_beats", [])
	_check(
		not dropped.is_empty()
		and str((dropped[0] as Dictionary).get("target", "")) == "nonexistent_target"
		and not ext_links.is_empty()
		and str((ext_links[0] as Dictionary).get("target_beat_uid", "")) == "d_ext"
		and not ambig.is_empty()
		and str((ambig[0] as Dictionary).get("target", "")) == "0150"
		and not dangling.is_empty()
		and str((dangling[0] as Dictionary).get("entity_id", "")) == "ent_missing_ghost"
		and not speakers.is_empty()
		and str((speakers[0] as Dictionary).get("speaker_cue", "")) == "MYSTERY_VOICE"
		and dead_ends.size() == 2,
		"Diagnostics entries preserve beat metadata, target keys, dangling entity ID, and speaker cue"
	)

	var fallback_model: Dictionary = NarrativeExportModelCls.build(diag_proj, "ch_1", "en", true)
	var fb_diag: Dictionary = fallback_model.get("diagnostics", {})
	var fb_beats: Array = fallback_model.get("beats", [])
	var fb_b0_links: Array = (fb_beats[0] as Dictionary).get("links", []) if not fb_beats.is_empty() else []
	_check(
		int((fb_diag.get("summary", {}) as Dictionary).get("dead_end_beats_count", -1)) == 0
		and fb_b0_links.size() == 1
		and bool((fb_b0_links[0] as Dictionary).get("is_fallback", false))
		and str((fb_b0_links[0] as Dictionary).get("target_beat_uid", "")) == "d_2",
		"Optional linear_fallback_on_broken_links falls back to next beat and clears dead_end_beats"
	)

	var val_report: Dictionary = NarrativeExporterCls.validate_project_for_export(diag_proj, "ch_1", "en")
	var bh: Dictionary = val_report.get("branching_health", {})
	_check(
		bool(bh.get("has_branching", false))
		and int(bh.get("dangling_links_count", 0)) >= 1
		and int(bh.get("ambiguous_links_count", 0)) == 1,
		"NarrativeExporter.validate_project_for_export aligns with PacingAnalytics branching health"
	)

	var all_det_valid: bool = true
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var res_a: Dictionary = NarrativeExporterCls.export_project_with_diagnostics(
			fid, diag_proj, "ch_1", "en"
		)
		var res_b: Dictionary = NarrativeExporterCls.export_project_with_diagnostics(
			fid, diag_proj, "ch_1", "en"
		)
		var txt_a: String = str(res_a.get("content", ""))
		var txt_b: String = str(res_b.get("content", ""))
		var plain: String = NarrativeExporterCls.export_project(fid, diag_proj, "ch_1", "en")
		if txt_a != txt_b or txt_a != plain or txt_a.is_empty():
			all_det_valid = false
		if JSON.stringify(res_a.get("diagnostics", {}), "", true) != JSON.stringify(
			res_b.get("diagnostics", {}), "", true
		):
			all_det_valid = false
		if fid == NarrativeExporterCls.FMT_JSON or fid == NarrativeExporterCls.FMT_ARTICY:
			if not (JSON.parse_string(txt_a) is Dictionary):
				all_det_valid = false
		elif fid == NarrativeExporterCls.FMT_YARN:
			if txt_a.count("---") != txt_a.count("==="):
				all_det_valid = false
	_check(
		all_det_valid,
		"export_project_with_diagnostics is deterministic, syntactically valid, and matches export_project across all 5 formats"
	)


func _test_async_diagnostics_and_validation_dialogs(proj: Dictionary) -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	if ds == null:
		return
	var saved_dir: String = str(ds.get(&"md_export_dir"))
	var saved_lang: String = str(ds.get(&"language"))
	var tmp_dir: String = "/tmp/kgb_diag_ui_test_out"
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	ds.set(&"md_export_dir", tmp_dir)
	var created_paths: Array[String] = []

	var async_res_box: Array[Dictionary] = [{}]
	var async_done: Array[bool] = [false]
	var async_target: String = tmp_dir.path_join("async_ch1_diag.ink")
	ds.call(
		&"export_screenplay_text_async",
		proj, "ink", "ink", true, "ch_1", "en", async_target,
		func(res: Dictionary) -> void:
			async_res_box[0] = res
			async_done[0] = true,
		true
	)
	var deadline: int = Time.get_ticks_msec() + 15000
	while not async_done[0] and Time.get_ticks_msec() < deadline:
		await process_frame
	var async_result: Dictionary = async_res_box[0]
	var async_diag: Dictionary = async_result.get("diagnostics", {})
	var async_summary: Dictionary = async_diag.get("summary", {})
	_check(
		bool(async_result.get("ok", false))
		and async_result.has("diagnostics")
		and bool(async_diag.get("has_warnings", false))
		and int(async_summary.get("external_chapter_links_count", 0)) == 1,
		"DataStore.export_screenplay_text_async includes diagnostics payload for engine formats"
	)
	if FileAccess.file_exists(async_target):
		created_paths.append(async_target)

	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_res is PackedScene:
		var sc: Node = (sc_res as PackedScene).instantiate()
		root.add_child(sc)
		await process_frame
		sc.set(&"_project", proj)
		var val_dlg: ConfirmationDialog = sc.get(&"_export_validation_dialog") as ConfirmationDialog
		var file_dlg: FileDialog = sc.get(&"_export_dialog") as FileDialog
		sc.set(&"_scope_chapter_id", "ch_2")
		sc.call(&"_export_script", "ink", true)
		_check(
			val_dlg != null and not val_dlg.visible and file_dlg != null and file_dlg.visible,
			"ScreenplayTab skips pre-export validation dialog when export has zero warnings"
		)
		if file_dlg != null and file_dlg.visible:
			file_dlg.hide()
		sc.set(&"_scope_chapter_id", "ch_1")
		sc.call(&"_export_script", "ink", true)
		var dlg_details: String = str(val_dlg.call(&"get_details_text")) if val_dlg != null else ""
		_check(
			val_dlg != null and val_dlg.visible
			and dlg_details.contains("0110") and dlg_details.contains("ch_2::b_4"),
			"ScreenplayTab opens pre-export validation dialog listing affected beat codes when warnings exist"
		)
		ds.set(&"language", "ru")
		val_dlg.call(&"apply_localization")
		var ru_title: String = val_dlg.title
		var ru_details: String = str(val_dlg.call(&"get_details_text"))
		_check(
			ru_title.contains("Предупреждения") and ru_details.contains("Межглавные"),
			"Pre-export validation dialog supports Russian localization"
		)
		ds.set(&"language", "en")
		val_dlg.call(&"apply_localization")
		sc.call(&"_on_export_validation_confirmed")
		_check(
			file_dlg != null and file_dlg.visible,
			"Confirming ScreenplayTab validation dialog proceeds to native save dialog"
		)
		if file_dlg != null and file_dlg.visible:
			file_dlg.hide()
		root.remove_child(sc)
		sc.queue_free()
		await process_frame

	var pr_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pr_res is PackedScene:
		var pr: Node = (pr_res as PackedScene).instantiate()
		root.add_child(pr)
		await process_frame
		var diag_proj: Dictionary = _build_diagnostics_fixture_project()
		var tmp_pid: String = "test_proj_tab_diag_warn"
		ds.call(&"save_project", tmp_pid, diag_proj)
		var pr_val_dlg: ConfirmationDialog = pr.get(&"_export_validation_dialog") as ConfirmationDialog
		var pr_status: Label = pr.find_child("StatusLabel", true, false) as Label
		pr_status.text = ""
		pr.call(&"_on_export_engine_selected", 1, tmp_pid)
		_check(
			pr_val_dlg != null and pr_val_dlg.visible and pr_status.text.is_empty(),
			"ProjectsTab opens pre-export validation dialog instead of writing when project has warnings"
		)
		pr.call(&"_on_engine_export_validation_canceled")
		if pr_val_dlg != null and pr_val_dlg.visible:
			pr_val_dlg.hide()
		_check(
			pr_status.text.is_empty(),
			"Canceling ProjectsTab validation dialog aborts export without writing"
		)
		pr.call(&"_on_export_engine_selected", 1, tmp_pid)
		pr.call(&"_on_engine_export_validation_confirmed")
		var saved_msg: String = pr_status.text
		var saved_path: String = (
			saved_msg.trim_prefix("Exported engine data: ").trim_prefix("Exported: ").split(" + ")[0].strip_edges()
		)
		_check(
			saved_path.ends_with(".ink") and FileAccess.file_exists(saved_path),
			"Confirming ProjectsTab validation dialog completes engine export"
		)
		if FileAccess.file_exists(saved_path):
			created_paths.append(saved_path)
		ds.call(&"delete_project", tmp_pid)
		root.remove_child(pr)
		pr.queue_free()
		await process_frame

	for p: String in created_paths:
		DirAccess.remove_absolute(p)
	ds.set(&"language", saved_lang)
	ds.set(&"md_export_dir", saved_dir)
