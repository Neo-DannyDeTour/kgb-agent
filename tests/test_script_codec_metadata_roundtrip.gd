## Headless regression suite for versioned (v1) structuralist metadata across script codecs.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const ScriptCodecMetadataCls = preload("res://scripts/data/script_codec_metadata.gd")

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all_tests()
	print("=== Script Codec Metadata Round-Trip Tests: %d passed, %d failed ===" % [
		_passes, _failures
	])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		push_error("[FAIL] %s" % msg)
		print("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	_test_fdx_full_roundtrip()
	_test_fountain_full_roundtrip_and_visible_rendering()
	_test_markdown_and_gdd_full_roundtrip()
	_test_append_workflows_fountain_and_fdx()
	_test_fdx_stripped_metadata_and_no_synopsis_duplication()
	_test_fountain_and_markdown_stripped_fallback()
	_test_unknown_future_version_and_malformed_metadata()


func _make_rich_structuralist_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"rich_meta", "Operation Clockwork", "Chapter 1 - Leningrad", 3, 3, 4,
		"A disgraced cryptographer uncovers a treasonous broadcast."
	)
	var tp: Dictionary = (proj["script"] as Dictionary)["title_page"]
	tp["author"] = "Elena Orlova"
	tp["draft_date"] = "2026-11-02"
	var bible: Dictionary = proj["bible"]
	bible["world"] = "Snowbound 1974 Baltic port."
	var ent_hero: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Elena Orlova", "elena_orlova", ["Elena"], "Cryptographer", true, "Hero"
	)
	var ent_loc: Dictionary = EntityRegistryCls.create_entity(
		proj, "location", "Radio Tower", "radio_tower", [], "Listening post"
	)
	var ent_item: Dictionary = EntityRegistryCls.create_entity(
		proj, "item", "Cipher Wheel", "cipher_wheel", [], "Brass decoder"
	)
	var hid: String = str(ent_hero["id"])
	var lid: String = str(ent_loc["id"])
	var iid: String = str(ent_item["id"])
	(bible["propp_archetypes"] as Dictionary)["hero"] = {
		"entity_id": hid,
		"label": "Elena Orlova"
	}

	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	ch1["framework_id"] = "propp"
	ch1["subtype"] = "espionage_quest"
	ch1["craft_lens_id"] = "hitchcock_suspense"
	ch1["mission"] = "Intercept the midnight numbers station"
	ch1["backtracking_mods"] = ["locked_door", "keycard_loop"]
	ch1["propp"] = {
		"formula_string": "A B C ↑",
		"moves": [
			{
				"index": 1,
				"label": "Move 1",
				"tokens": [
					{
						"raw": "A", "symbol": "A", "name": "Villainy",
						"subtype_desc": "Theft of cipher", "beats": [3],
						"move_index": 1, "move_label": "Move 1", "repeat": 1
					}
				]
			}
		],
		"tokens": [
			{
				"raw": "A", "symbol": "A", "name": "Villainy",
				"subtype_desc": "Theft of cipher", "beats": [3],
				"move_index": 1, "move_label": "Move 1", "repeat": 1
			}
		]
	}
	var c1_cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "1000",
		"custom_title": "Midnight Broadcast",
		"beat_ids": [1, 3],
		"synopsis": "Elena decodes the first distress signal.",
		"notes": "Keep lighting stark.",
		"color_tag": "amber",
		"locked": true,
		"is_custom": false,
		"tags": ["stealth", "cipher"],
		"entity_tags": {
			"character_ids": [hid],
			"location_ids": [lid],
			"item_ids": [iid],
			"enemy_ids": []
		},
		"framework_meta": {
			"framework_id": "propp",
			"stage_id": "act1_villainy",
			"propp_symbol": "A",
			"propp_subtype": "A1",
			"move_index": 1,
			"move_label": "Move 1",
			"archetype_spheres": ["villain", "hero"]
		},
		"links": [
			{"target": "ch_1::b_2", "label": "Trace signal", "condition": "has_cipher"}
		],
		"choices": [
			{"id": "c1", "text": "Jam frequency", "target": "ch_1::b_2"}
		]
	}
	c1_cells["a2_r1_c2"] = {
		"beat_uid": "b_2",
		"seq_code": "1020",
		"custom_title": "Tower Confrontation",
		"beat_ids": [16],
		"synopsis": "Elena confronts the mole atop the antenna.",
		"notes": "",
		"locked": false,
		"is_custom": false,
		"entity_tags": {
			"character_ids": [hid],
			"location_ids": [lid],
			"item_ids": [],
			"enemy_ids": []
		},
		"links": []
	}

	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Icebreaker", 3, 3, 4, "Escape across the frozen harbor", "ch_2"
	)
	ch2["framework_id"] = "campbell"
	ch2["subtype"] = "reluctant_hero"
	ch2["craft_lens_id"] = "noir_dread"
	var c2_cells: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2_cells["a1_r0_c1"] = {
		"beat_uid": "b_3",
		"seq_code": "2000",
		"custom_title": "Harbor Crossing",
		"beat_ids": [9],
		"synopsis": "Elena boards the icebreaker under searchlights.",
		"notes": "",
		"locked": false,
		"is_custom": false,
		"entity_tags": {
			"character_ids": [hid],
			"location_ids": [],
			"item_ids": [iid],
			"enemy_ids": []
		}
	}
	(proj["chapters"] as Array).append(ch2)

	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = "INT. RADIO TOWER - NIGHT\n\nELENA ORLOVA\nThe cipher matches."
	bs["ch_1::b_2"] = "EXT. RADIO TOWER ROOF - NIGHT\n\nWind howls over steel."
	bs["ch_2::b_3"] = "EXT. FROZEN HARBOR - DAWN\n\nSearchlights sweep the ice."
	proj["beat_uid_seq"] = 4
	return ProjectSchemaCls.normalize_project(proj)


func _test_fdx_full_roundtrip() -> void:
	var src: Dictionary = _make_rich_structuralist_project()
	var fdx_xml: String = FdxCodecCls.export_project_fdx(src, "", "en")
	var path: String = ProjectSettings.globalize_path("user://exports/test_codec_meta_rt.fdx")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var wf: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	wf.store_string(fdx_xml)
	wf.close()

	var parsed: Dictionary = ScriptImporterCls.parse_file(path)
	DirAccess.remove_absolute(path)
	_check(bool(parsed.get("ok", false)), "FDX round-trip parse_file succeeds")
	var imp: Dictionary = parsed.get("project", {})
	var chs: Array = imp.get("chapters", [])
	_check(chs.size() == 2, "FDX round-trip preserves 2 chapters")
	var ch1: Dictionary = chs[0] as Dictionary if chs.size() >= 1 else {}
	var ch2: Dictionary = chs[1] as Dictionary if chs.size() >= 2 else {}
	var c1_cells: Dictionary = (ch1.get("matrix", {}) as Dictionary).get("cells", {})
	var c2_cells: Dictionary = (ch2.get("matrix", {}) as Dictionary).get("cells", {})
	var b1: Dictionary = c1_cells.get("a0_r0_c0", {}) as Dictionary
	var b2: Dictionary = c1_cells.get("a2_r1_c2", {}) as Dictionary
	var b3: Dictionary = c2_cells.get("a1_r0_c1", {}) as Dictionary
	var imp_bs: Dictionary = (imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var b1_script: String = str(imp_bs.get("ch_1::b_1", ""))
	var imp_ents: Array = EntityRegistryCls.get_entities(imp)

	_check(
		str(ch1.get("framework_id", "")) == "propp"
		and str(ch1.get("subtype", "")) == "espionage_quest"
		and str(ch1.get("craft_lens_id", "")) == "hitchcock_suspense"
		and str(ch1.get("mission", "")) == "Intercept the midnight numbers station"
		and (ch1.get("backtracking_mods", []) as Array) == ["locked_door", "keycard_loop"]
		and str((ch1.get("propp", {}) as Dictionary).get("formula_string", "")) == "A B C ↑"
		and str(ch2.get("framework_id", "")) == "campbell"
		and str(ch2.get("craft_lens_id", "")) == "noir_dread",
		"FDX round-trip preserves chapter frameworks, subtypes, craft lenses, Propp, mods, missions"
	)
	_check(
		not b1.is_empty() and not b2.is_empty() and not b3.is_empty()
		and ScreenplayModelCls.extract_beat_ids(b1) == [1, 3]
		and ScreenplayModelCls.extract_beat_ids(b2) == [16]
		and ScreenplayModelCls.extract_beat_ids(b3) == [9]
		and str(b1.get("synopsis", "")) == "Elena decodes the first distress signal."
		and b1_script.contains("The cipher matches.")
		and not str(b1.get("synopsis", "")).contains("INT. RADIO TOWER")
		and str((b1.get("framework_meta", {}) as Dictionary).get("propp_symbol", "")) == "A"
		and (b1.get("links", []) as Array).size() == 1
		and (b1.get("choices", []) as Array).size() == 1
		and imp_ents.size() == 3
		and ((b1.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1
		and ((b1.get("entity_tags", {}) as Dictionary).get("location_ids", []) as Array).size() == 1
		and ((b1.get("entity_tags", {}) as Dictionary).get("item_ids", []) as Array).size() == 1,
		"FDX round-trip preserves act coords, beat IDs, distinct synopses, links, choices, entity_tags"
	)


func _test_fountain_full_roundtrip_and_visible_rendering() -> void:
	var src: Dictionary = _make_rich_structuralist_project()
	var ftn: String = ScreenplayModelCls.export_project_fountain(src, "", "en")
	var ast: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(ftn)
	var has_meta_in_visible_tokens: bool = false
	for tok: Dictionary in ast:
		var ttype: String = str(tok.get("type", ""))
		if ttype != "boneyard" and str(tok.get("text", "")).contains("KGB-META"):
			has_meta_in_visible_tokens = true
	_check(
		ftn.contains("/* KGB-META v1 ") and not has_meta_in_visible_tokens,
		"Fountain export embeds v1 boneyard blocks ignored by visible Fountain AST rendering"
	)

	var imp: Dictionary = ScriptImporterCls.parse_fountain(ftn, "Fallback")
	var chs: Array = imp.get("chapters", [])
	var ch1: Dictionary = chs[0] as Dictionary if chs.size() >= 1 else {}
	var ch2: Dictionary = chs[1] as Dictionary if chs.size() >= 2 else {}
	var c1_cells: Dictionary = (ch1.get("matrix", {}) as Dictionary).get("cells", {})
	var c2_cells: Dictionary = (ch2.get("matrix", {}) as Dictionary).get("cells", {})
	var b1: Dictionary = c1_cells.get("a0_r0_c0", {}) as Dictionary
	var b2: Dictionary = c1_cells.get("a2_r1_c2", {}) as Dictionary
	var b3: Dictionary = c2_cells.get("a1_r0_c1", {}) as Dictionary
	var imp_bs: Dictionary = (imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	_check(
		chs.size() == 2
		and str(ch1.get("framework_id", "")) == "propp"
		and str(ch1.get("craft_lens_id", "")) == "hitchcock_suspense"
		and str((ch1.get("propp", {}) as Dictionary).get("formula_string", "")) == "A B C ↑"
		and str(ch2.get("framework_id", "")) == "campbell"
		and not b1.is_empty() and not b2.is_empty() and not b3.is_empty()
		and ScreenplayModelCls.extract_beat_ids(b1) == [1, 3]
		and str(b1.get("synopsis", "")) == "Elena decodes the first distress signal."
		and str(imp_bs.get("ch_1::b_1", "")).contains("The cipher matches.")
		and str((b1.get("framework_meta", {}) as Dictionary).get("stage_id", "")) == "act1_villainy"
		and (b1.get("links", []) as Array).size() == 1
		and (b1.get("choices", []) as Array).size() == 1
		and EntityRegistryCls.get_entities(imp).size() == 3
		and ((b1.get("entity_tags", {}) as Dictionary).get("item_ids", []) as Array).size() == 1,
		"Fountain round-trip preserves all structuralist chapter, beat, and Game Bible metadata"
	)


func _test_markdown_and_gdd_full_roundtrip() -> void:
	var src: Dictionary = _make_rich_structuralist_project()
	var md_script: String = ScreenplayModelCls.export_project_markdown(src, "", "en")
	var md_imp: Dictionary = ScriptImporterCls.parse_markdown(md_script, "Fallback")
	var md_ch1: Dictionary = (md_imp.get("chapters", []) as Array)[0] as Dictionary
	var md_c1: Dictionary = (md_ch1.get("matrix", {}) as Dictionary).get("cells", {})
	var md_b1: Dictionary = md_c1.get("a0_r0_c0", {}) as Dictionary
	var md_b2: Dictionary = md_c1.get("a2_r1_c2", {}) as Dictionary
	_check(
		md_script.contains("<!-- KGB-META v1 ")
		and EntityRegistryCls.get_entities(md_imp).size() == 3
		and str(md_ch1.get("framework_id", "")) == "propp"
		and str((md_ch1.get("propp", {}) as Dictionary).get("formula_string", "")) == "A B C ↑"
		and not md_b1.is_empty() and not md_b2.is_empty()
		and ScreenplayModelCls.extract_beat_ids(md_b1) == [1, 3]
		and ((md_b1.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1
		and str(md_b1.get("synopsis", "")) == "Elena decodes the first distress signal.",
		"Markdown screenplay export/import restores Game Bible, frameworks, Propp, tags, beat IDs"
	)

	var gdd_md: String = ProjectSchemaCls.format_one_page_gdd_markdown(src, "en")
	var gdd_imp: Dictionary = ScriptImporterCls.parse_markdown(gdd_md, "Fallback")
	var gdd_ch1: Dictionary = (gdd_imp.get("chapters", []) as Array)[0] as Dictionary
	var gdd_c1: Dictionary = (gdd_ch1.get("matrix", {}) as Dictionary).get("cells", {})
	var gdd_b1: Dictionary = gdd_c1.get("a0_r0_c0", {}) as Dictionary
	var gdd_b2: Dictionary = gdd_c1.get("a2_r1_c2", {}) as Dictionary
	_check(
		gdd_md.contains("<!-- KGB-META v1 ")
		and EntityRegistryCls.get_entities(gdd_imp).size() == 3
		and str(gdd_ch1.get("framework_id", "")) == "propp"
		and str(gdd_ch1.get("craft_lens_id", "")) == "hitchcock_suspense"
		and str((gdd_ch1.get("propp", {}) as Dictionary).get("formula_string", "")) == "A B C ↑"
		and not gdd_b1.is_empty() and not gdd_b2.is_empty()
		and ScreenplayModelCls.extract_beat_ids(gdd_b1) == [1, 3]
		and ((gdd_b1.get("entity_tags", {}) as Dictionary).get("location_ids", []) as Array).size() == 1
		and (gdd_b1.get("links", []) as Array).size() == 1
		and (gdd_b1.get("choices", []) as Array).size() == 1,
		"One-Page GDD Markdown export/import restores full structuralist and Game Bible metadata"
	)


func _test_append_workflows_fountain_and_fdx() -> void:
	var src: Dictionary = _make_rich_structuralist_project()
	var ftn_ch1: String = ScreenplayModelCls.export_project_fountain(src, "ch_1", "en")
	var fdx_ch1: String = FdxCodecCls.export_project_fdx(src, "ch_1", "en")

	var dst_ftn: Dictionary = ProjectSchemaCls.create_game_project("dst_ftn", "Target", "Existing")
	var parsed_ftn: Dictionary = ScreenplayModelCls.parse_fountain_import(ftn_ch1, "Ch1")
	var app_res: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		dst_ftn, parsed_ftn, "append_current", "ch_1"
	)
	var dst_ftn_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(dst_ftn, "ch_1")
	var ab0: Dictionary = dst_ftn_beats[0] if not dst_ftn_beats.is_empty() else {}
	_check(
		bool(app_res.get("ok", false))
		and dst_ftn_beats.size() == 2
		and ScreenplayModelCls.extract_beat_ids(ab0) == [1, 3]
		and str(ab0.get("synopsis", "")) == "Elena decodes the first distress signal."
		and ((ab0.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1
		and str((ab0.get("framework_meta", {}) as Dictionary).get("propp_symbol", "")) == "A"
		and (ab0.get("links", []) as Array).size() == 1
		and (ab0.get("choices", []) as Array).size() == 1,
		"Appending Fountain beats retains beat_ids, synopsis, entity_tags, framework_meta, links"
	)

	var dst_fdx: Dictionary = ProjectSchemaCls.create_game_project("dst_fdx", "Target", "Existing")
	var parsed_fdx: Dictionary = FdxCodecCls.parse_fdx(fdx_ch1, "Ch1")
	var new_ch_res: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		dst_fdx, parsed_fdx, "new_chapter", "ch_1"
	)
	var new_ch_id: String = str(new_ch_res.get("chapter_id", ""))
	var new_ch_idx: int = ProjectSchemaCls.find_chapter_index(dst_fdx, new_ch_id)
	var new_ch: Dictionary = (
		(dst_fdx["chapters"] as Array)[new_ch_idx] as Dictionary if new_ch_idx >= 0 else {}
	)
	var fdx_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(dst_fdx, new_ch_id)
	var fb0: Dictionary = fdx_beats[0] if not fdx_beats.is_empty() else {}
	_check(
		bool(new_ch_res.get("ok", false))
		and str(new_ch.get("framework_id", "")) == "propp"
		and str(new_ch.get("craft_lens_id", "")) == "hitchcock_suspense"
		and ScreenplayModelCls.extract_beat_ids(fb0) == [1, 3]
		and str(fb0.get("synopsis", "")) == "Elena decodes the first distress signal."
		and ((fb0.get("entity_tags", {}) as Dictionary).get("location_ids", []) as Array).size() == 1
		and str((fb0.get("framework_meta", {}) as Dictionary).get("propp_symbol", "")) == "A"
		and (fb0.get("links", []) as Array).size() == 1,
		"Appending FDX chapter retains chapter metadata plus beat_ids, synopsis, tags, fw_meta, links"
	)


func _test_fdx_stripped_metadata_and_no_synopsis_duplication() -> void:
	var plain_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"General\" KgbField=\"chapter_heading\">"
		+ "<Text>Chapter 1</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"seq_heading\">"
		+ "<Text>SEQ. 0100 — #4 Harbor Watch</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"entity_tags\">"
		+ "<Text># character:elena # location:dock</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"synopsis\">"
		+ "<Text>Short card synopsis only.</Text></Paragraph>",
		"    <Paragraph Type=\"Scene Heading\"><Text>INT. DOCK - NIGHT</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Rain drums on steel crates.</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"seq_heading\">"
		+ "<Text>SEQ. 0200 — Unsummarized Scene</Text></Paragraph>",
		"    <Paragraph Type=\"Scene Heading\"><Text>EXT. PIER - DAWN</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>A tugboat sounds its horn.</Text></Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var parsed: Dictionary = FdxCodecCls.parse_fdx(plain_fdx, "Plain FDX")
	var proj: Dictionary = ScriptImporterCls._build_project_from_fdx(parsed, "Plain FDX")
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "")
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	var b0: Dictionary = beats[0] if beats.size() >= 1 else {}
	var b1: Dictionary = beats[1] if beats.size() >= 2 else {}
	var k0: String = ProjectSchemaCls.make_script_key(
		str(b0.get("chapter_id", "")), str(b0.get("beat_uid", ""))
	)
	var k1: String = ProjectSchemaCls.make_script_key(
		str(b1.get("chapter_id", "")), str(b1.get("beat_uid", ""))
	)
	_check(
		beats.size() == 2
		and str(b0.get("synopsis", "")) == "Short card synopsis only."
		and str(bs.get(k0, "")).contains("INT. DOCK - NIGHT")
		and not str(bs.get(k0, "")).contains("Short card synopsis only.")
		and ScreenplayModelCls.extract_beat_ids(b0) == [4]
		and ((b0.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1
		and ((b0.get("entity_tags", {}) as Dictionary).get("location_ids", []) as Array).size() == 1
		and (b0.get("entity_slugs", []) as Array).has("elena")
		and (b0.get("entity_slugs", []) as Array).has("dock")
		and str(b1.get("synopsis", "")).is_empty()
		and str(bs.get(k1, "")).contains("A tugboat sounds its horn."),
		"FDX without KGB v1 metadata separates KgbField=synopsis and never duplicates body into synopsis"
	)


func _test_fountain_and_markdown_stripped_fallback() -> void:
	var stripped_ftn: String = "\n".join([
		"Title: Stripped Fountain",
		"",
		"# Chapter 1",
		"",
		"SEQ. 0100 — #7 Ambush at Pier",
		"# character:ivan # location:pier",
		"",
		"= Ivan walks into a trap.",
		"",
		"EXT. PIER - NIGHT",
		"",
		"Shadows close in."
	])
	var f_proj: Dictionary = ScriptImporterCls.parse_fountain(stripped_ftn, "Fallback")
	var f_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(f_proj, "")
	var fb0: Dictionary = f_beats[0] if not f_beats.is_empty() else {}
	_check(
		f_beats.size() == 1
		and ScreenplayModelCls.extract_beat_ids(fb0) == [7]
		and str(fb0.get("synopsis", "")) == "Ivan walks into a trap."
		and ((fb0.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1
		and ((fb0.get("entity_tags", {}) as Dictionary).get("location_ids", []) as Array).size() == 1
		and (fb0.get("entity_slugs", []) as Array).has("ivan")
		and (fb0.get("entity_slugs", []) as Array).has("pier"),
		"Fountain without v1 metadata recovers visible entity tags, synopsis, and beat IDs"
	)

	var src: Dictionary = _make_rich_structuralist_project()
	var gdd: String = ProjectSchemaCls.format_one_page_gdd_markdown(src, "en")
	var stripped_lines: Array[String] = []
	for ln: String in gdd.split("\n"):
		if not ln.strip_edges().begins_with("<!-- KGB-META"):
			stripped_lines.append(ln)
	var stripped_gdd: String = "\n".join(stripped_lines)
	var g_proj: Dictionary = ScriptImporterCls.parse_markdown(stripped_gdd, "Fallback")
	var g_ch1: Dictionary = (g_proj.get("chapters", []) as Array)[0] as Dictionary
	var g_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(g_proj, "")
	var gb0: Dictionary = g_beats[0] if not g_beats.is_empty() else {}
	_check(
		EntityRegistryCls.get_entities(g_proj).size() == 3
		and str(g_ch1.get("framework_id", "")) == "propp"
		and str(g_ch1.get("subtype", "")) == "espionage_quest"
		and str((g_ch1.get("propp", {}) as Dictionary).get("formula_string", "")) == "A B C ↑"
		and ScreenplayModelCls.extract_beat_ids(gb0) == [1, 3]
		and ((gb0.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1,
		"Stripped One-Page GDD Markdown recovers Game Bible entities, framework, Propp, tags, beat IDs"
	)


func _test_unknown_future_version_and_malformed_metadata() -> void:
	var future_ftn: String = "\n".join([
		"Title: Future Draft",
		"",
		"/* KGB-META v99 e30= */",
		"/* KGB-META v1 !!!NOT_BASE64!!! */",
		"# Chapter 1",
		"/* KGB-META v2 e30= */",
		"",
		"SEQ. 0100 — #5 Future Beat",
		"/* KGB-META v99 eyJ2Ijo5OX0= */",
		"# character:agent_x",
		"",
		"INT. LAB - DAY",
		"",
		"Monitors flicker."
	])
	var f_proj: Dictionary = ScriptImporterCls.parse_fountain(future_ftn, "Fallback")
	var f_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(f_proj, "")
	var fb0: Dictionary = f_beats[0] if not f_beats.is_empty() else {}

	var future_md: String = "\n".join([
		"# Future Markdown",
		"<!-- KGB-META v99 e30= -->",
		"",
		"## Chapter 1",
		"<!-- KGB-META v1 NOT_JSON -->",
		"",
		"### SEQ. 0100 — #8 Resilient Beat",
		"<!-- KGB-META v42 e30= -->",
		"# location:vault",
		"",
		"```fountain",
		"INT. VAULT - NIGHT",
		"```"
	])
	var m_proj: Dictionary = ScriptImporterCls.parse_markdown(future_md, "Fallback")
	var m_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(m_proj, "")
	var mb0: Dictionary = m_beats[0] if not m_beats.is_empty() else {}

	var future_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"General\" KgbField=\"chapter_heading\" "
		+ "KgbMetaVersion=\"99\" KgbMeta=\"e30=\"><Text>Ch 1</Text></Paragraph>",
		"    <Paragraph Type=\"General\" KgbField=\"seq_heading\" "
		+ "KgbMetaVersion=\"1\" KgbMeta=\"!!!bad!!!\">"
		+ "<Text>SEQ. 0100 — #2 Safe Scene</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Door clicks shut.</Text></Paragraph>",
		"  </Content>",
		"  <TitlePage KgbMetaVersion=\"99\" KgbMeta=\"e30=\"><Content></Content></TitlePage>",
		"</FinalDraft>"
	])
	var x_parsed: Dictionary = FdxCodecCls.parse_fdx(future_fdx, "Future FDX")
	var x_proj: Dictionary = ScriptImporterCls._build_project_from_fdx(x_parsed, "Future FDX")
	var x_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(x_proj, "")
	var xb0: Dictionary = x_beats[0] if not x_beats.is_empty() else {}

	_check(
		ScriptCodecMetadataCls.decode_payload("v99", "e30=").is_empty()
		and ScriptCodecMetadataCls.decode_payload("v1", "!!!").is_empty()
		and f_beats.size() == 1 and ScreenplayModelCls.extract_beat_ids(fb0) == [5]
		and ((fb0.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array).size() == 1
		and (fb0.get("entity_slugs", []) as Array).has("agent_x")
		and m_beats.size() == 1 and ScreenplayModelCls.extract_beat_ids(mb0) == [8]
		and ((mb0.get("entity_tags", {}) as Dictionary).get("location_ids", []) as Array).size() == 1
		and (mb0.get("entity_slugs", []) as Array).has("vault")
		and bool(x_parsed.get("ok", false))
		and x_beats.size() == 1 and ScreenplayModelCls.extract_beat_ids(xb0) == [2],
		"Unknown future metadata versions and malformed payloads are ignored safely across all codecs"
	)
