## Headless automated test suite for NarrativeExportModel and all 5 game-engine exporters.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Narrative Engine Exporters Test Suite ===")
	_run_all_tests()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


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
	_test_existing_exports_regression(proj)
	_test_ui_integration(proj)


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
		and str(b0.get("node_id", "")) == "seq_0100_b_1",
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
	_check(txt.contains("-> seq_0100_b_1"), "Ink export starts with divert to first knot")
	_check(txt.contains("=== seq_0100_b_1 ==="), "Ink export emits sanitized knot header")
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
		txt.contains("* [Force the hatch] -> seq_0120_b_3")
		and txt.contains("* [Take the service shaft] -> seq_0200_b_4"),
		"Ink export emits branching choices for explicit links"
	)
	_check(txt.contains("-> END"), "Ink export terminates cleanly with -> END")


func _test_yarn_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, proj, "", "en"
	)
	_check(txt.contains("title: seq_0100_b_1"), "Yarn export emits sanitized node title")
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
		txt.contains("<<jump seq_0110_b_2>>") and txt.contains("<<jump seq_0200_b_4>>"),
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
		and txt.contains("entities: bella_bittersweet metro_platform silver_revolver")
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
		and str((sd_parsed as Dictionary).get("start", "")) == "seq_0100_b_1"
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
		txt.contains(":: seq_0100_b_1 [") and txt.contains("\"beat_uid\":\"b_1\"")
		and txt.contains("\"seq_label\":\"SEQ. 0100\"")
		and txt.contains("\"craft_lens_id\":\"shklovsky_defamiliarization\"")
		and txt.contains("\"propp_formula\":\"α β^1 A^1 ↑ H^1-I^1\"")
		and txt.contains("\"entity_slugs\":[\"bella_bittersweet\"")
		and txt.contains("entity_bella_bittersweet")
		and txt.contains("lens_shklovsky_defamiliarization"),
		"Twee 3 passage header contains structuralist tags and valid JSON metadata"
	)
	_check(
		txt.contains("[[Force the hatch->seq_0120_b_3]]")
		and txt.contains("[[Take the service shaft->seq_0200_b_4]]"),
		"Twee 3 passage emits labeled links for explicit branches"
	)


func _test_articy_exporter(proj: Dictionary) -> void:
	var txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, proj, "", "en"
	)
	var parsed: Variant = JSON.parse_string(txt)
	_check(parsed is Dictionary, "articy:draft exporter produces valid JSON")
	if not (parsed is Dictionary):
		return
	var doc: Dictionary = parsed
	var art_proj: Dictionary = doc.get("Project", {})
	var art_bible: Dictionary = art_proj.get("Bible", {})
	_check(
		str(art_bible.get("gameplay_mechanics", "")).contains("Stealth oxygen")
		and (art_bible.get("entities", []) as Array).size() == 4
		and str((art_bible.get("propp_archetypes", {}) as Dictionary).get("hero", ""))
			== "Bella Bittersweet",
		"articy JSON Project.Bible preserves full V2 Bible fields"
	)
	var pkgs: Array = doc.get("Packages", [])
	_check(pkgs.size() == 1, "articy JSON contains Main package")
	var models: Array = (pkgs[0] as Dictionary).get("Models", [])
	var flow_count: int = 0
	var dlg_count: int = 0
	var conn_count: int = 0
	var found_b1: bool = false
	var found_ch1_struct: bool = false
	var found_b1_entities: bool = false
	for m_var: Variant in models:
		if not (m_var is Dictionary):
			continue
		var m: Dictionary = m_var
		var m_type: String = str(m.get("Type", ""))
		var props: Dictionary = m.get("Properties", {})
		if m_type == "FlowFragment":
			flow_count += 1
			if str(props.get("ExternalId", "")) == "ch_1" \
					and str(props.get("CraftLensId", "")) == "shklovsky_defamiliarization" \
					and str(props.get("ProppFormula", "")) == "α β^1 A^1 ↑ H^1-I^1" \
					and str(props.get("StoryText", "")).contains("Погружение в метро") \
					and (props.get("BacktrackingMods", []) as Array).size() == 2:
				found_ch1_struct = true
		elif m_type == "DialogueFragment":
			dlg_count += 1
			if str(props.get("TechnicalName", "")) == "seq_0100_b_1" \
					and str(props.get("ExternalId", "")) == "b_1" \
					and str(props.get("SeqLabel", "")) == "SEQ. 0100":
				found_b1 = true
				if (props.get("EntitySlugs", []) as Array).has("bella_bittersweet") \
						and (props.get("EntityNames", []) as Array).has("Белла Bittersweet") \
						and str(props.get("EntityTagLine", "")).contains(
							"# character:bella_bittersweet"
						):
					found_b1_entities = true
			var out_pins: Array = props.get("OutputPins", [])
			if not out_pins.is_empty() and out_pins[0] is Dictionary:
				var conns: Array = (out_pins[0] as Dictionary).get("Connections", [])
				conn_count += conns.size()
	_check(
		flow_count == 2 and dlg_count == 4 and found_b1 and conn_count >= 3,
		"articy JSON maps 2 chapters->FlowFragment, 4 beats->DialogueFragment, and Connections"
	)
	_check(
		found_ch1_struct and found_b1_entities,
		"articy JSON writes chapter structuralist properties and beat entity bindings"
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
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var ch1_out: String = NarrativeExporterCls.export_project(fid, proj, "ch_1", "en")
		var ch2_out: String = NarrativeExporterCls.export_project(fid, proj, "ch_2", "en")
		if not ch1_out.contains("seq_0100_b_1") or ch1_out.contains("seq_0200_b_4"):
			all_ok = false
		if not ch2_out.contains("seq_0200_b_4") or ch2_out.contains("seq_0100_b_1"):
			all_ok = false
		if not ch1_out.contains("shklovsky_defamiliarization") \
				or ch1_out.contains("campbell_threshold"):
			struct_scope_ok = false
		if not ch2_out.contains("campbell_threshold") \
				or ch2_out.contains("shklovsky_defamiliarization"):
			struct_scope_ok = false
	_check(all_ok, "Chapter scope filtering restricts all 5 formats to the selected chapter")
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
		and twee_out.contains(":: seq_0100_b_1")
		and JSON.parse_string(json_out) is Dictionary
		and JSON.parse_string(articy_out) is Dictionary,
		"Legacy prose-only projects export cleanly with omitted optional structuralist metadata"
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
		var eng_btn: MenuButton = sc.find_child("ExportEngineBtn", true, false) as MenuButton
		_check(
			eng_btn != null and eng_btn.get_popup().item_count == 5,
			"ScreenplayTab has ExportEngineBtn with 5 format entries"
		)
		sc.set(&"_project", proj)
		sc.set(&"_scope_chapter_id", "ch_2")
		sc.call(&"_on_export_engine_selected", 1)
		var sc_status: Label = sc.find_child("StatusLabel", true, false) as Label
		var sc_msg: String = sc_status.text if sc_status != null else ""
		var sc_path: String = sc_msg.trim_prefix("Exported: ").strip_edges()
		var sc_txt: String = (
			FileAccess.get_file_as_string(sc_path) if FileAccess.file_exists(sc_path) else ""
		)
		_check(
			sc_msg.begins_with("Exported:") and sc_path.ends_with(".ink")
			and sc_txt.contains("seq_0200_b_4") and not sc_txt.contains("seq_0100_b_1"),
			"ScreenplayTab Export Engine honors chapter filter and reports saved path in status bar"
		)
		if FileAccess.file_exists(sc_path):
			created_paths.append(sc_path)
		root.remove_child(sc)
		sc.free()
	var pr_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pr_res is PackedScene:
		var pr: Node = (pr_res as PackedScene).instantiate()
		root.add_child(pr)
		var card: PanelContainer = pr.call(&"_build_project_card", proj)
		var card_btn: MenuButton = card.find_child("ExportEngineBtn", true, false) as MenuButton
		_check(
			card_btn != null and card_btn.get_popup().item_count == 5,
			"ProjectsTab project card has ExportEngineBtn with 5 format entries"
		)
		card.free()
		var tmp_pid: String = "test_proj_tab_exp"
		ds.call(&"save_project", tmp_pid, proj)
		pr.call(&"_on_export_engine_selected", 4, tmp_pid)
		var pr_status: Label = pr.find_child("StatusLabel", true, false) as Label
		var pr_msg: String = pr_status.text if pr_status != null else ""
		var pr_path: String = pr_msg.trim_prefix("Exported: ").strip_edges()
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
