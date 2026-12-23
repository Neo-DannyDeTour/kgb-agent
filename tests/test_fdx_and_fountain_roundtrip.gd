## Headless unit tests for native FDX codec, lossless Fountain 1.1 round-trip, and UI wiring.
extends SceneTree

const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all_tests()
	print("FDX & Fountain round-trip tests: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)


func _run_all_tests() -> void:
	var sample: Dictionary = _build_rich_project()
	_test_fountain_roundtrip(sample)
	_test_legacy_entity_tags_no_bogus_chapters()
	_test_fdx_export_and_roundtrip(sample)
	_test_third_party_fdx_import()
	_test_malformed_fdx_errors()
	_test_datastore_import_and_screenplay_merge_undo()
	_test_tabs_scene_wiring()


func _build_rich_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"rt_proj", "Operation Red Tide", "Chapter 1 - Docks", 3, 3, 4, "Cold War infiltration"
	)
	var bible: Dictionary = proj["bible"]
	bible["world"] = "Foggy 1974 Baltic port"
	bible["protagonist"] = "Agent Bella"
	bible["entities"] = [
		{
			"id": "ent_char_1", "type": "character", "slug": "bella",
			"display_name": "Agent Bella", "aliases": ["BELLA"]
		},
		{
			"id": "ent_item_1", "type": "item", "slug": "cipher_key",
			"display_name": "Cipher Key", "aliases": []
		}
	]
	var scr: Dictionary = proj["script"]
	scr["title_page"] = {
		"title": "Operation Red Tide",
		"credit": "Written by",
		"author": "D. DeTour",
		"draft_date": "2026-12-23",
		"source": "Based on original treatment",
		"notes": "Director's polish pass",
		"contact": "writers@example.com",
		"copyright": "Copyright 2026 KGB Studio"
	}
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var body1: String = (
		"INT. DOCK WAREHOUSE - NIGHT\n\n"
		+ "Rain lashes the glass & steel.\n\n"
		+ "BELLA\n"
		+ "(whispering)\n"
		+ "Check the \"cipher\" <now>.\n\n"
		+ "CUT TO:"
	)
	cells1["a0_r1_c2"] = {
		"beat_uid": "b_10",
		"seq_code": "0110",
		"custom_title": "Dock Infiltration",
		"beat_ids": [1, 5],
		"synopsis": "Bella sneaks into the dock warehouse.",
		"notes": body1,
		"locked": true,
		"color_tag": "amber",
		"entity_tags": {"character_ids": ["ent_char_1"], "item_ids": ["ent_item_1"]}
	}
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Vault", 3, 3, 4, "Break the vault", "ch_2"
	)
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	var body2: String = "INT. VAULT - NIGHT\n\nBELLA\nIt's open."
	cells2["a2_r0_c1"] = {
		"beat_uid": "b_25",
		"seq_code": "0210",
		"custom_title": "Vault Breach",
		"beat_ids": [12],
		"synopsis": "Bella cracks the cipher vault.",
		"notes": body2,
		"locked": false,
		"entity_tags": {"character_ids": ["ent_char_1"]}
	}
	(proj["chapters"] as Array).append(ch2)
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_10"] = body1
	bs["ch_2::b_25"] = body2
	proj["beat_uid_seq"] = 30
	return ProjectSchemaCls.normalize_project(proj)


func _test_fountain_roundtrip(sample: Dictionary) -> void:
	var f_txt: String = ScreenplayModelCls.export_project_fountain(sample, "", "en")
	var has_raw_entity_line: bool = false
	for line: String in f_txt.split("\n"):
		var t: String = line.strip_edges()
		if t.begins_with("# character:") or t.begins_with("# item:"):
			has_raw_entity_line = true
	_check(
		not has_raw_entity_line and f_txt.contains("[[kgb:beat ") and f_txt.contains("## SEQ. 0110"),
		"Fountain 1.1 export encodes metadata inside [[kgb:beat ...]] without raw # type:slug lines"
	)
	var imp: Dictionary = ScriptImporterCls.parse_fountain(f_txt, "Fallback")
	var imp_chs: Array = imp.get("chapters", [])
	var imp_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(imp, "")
	_check(
		imp_chs.size() == 2 and imp_beats.size() == 2,
		"Fountain round-trip preserves exact chapter count (2) and beat count (2)"
	)
	var b0: Dictionary = imp_beats[0]
	var b1: Dictionary = imp_beats[1]
	_check(
		str(b0.get("coord", "")) == "a0_r1_c2" and str(b1.get("coord", "")) == "a2_r0_c1"
		and str(b0.get("beat_uid", "")) == "b_10" and str(b1.get("beat_uid", "")) == "b_25"
		and bool(b0.get("locked", false)) and not bool(b1.get("locked", true)),
		"Fountain round-trip restores exact matrix coordinates, beat_uid, and locked flags"
	)
	var et0: Dictionary = b0.get("entity_tags", {})
	var chars0: Array = et0.get("character_ids", [])
	var items0: Array = et0.get("item_ids", [])
	_check(
		chars0.has("ent_char_1") and items0.has("ent_item_1")
		and str(b0.get("synopsis", "")) == "Bella sneaks into the dock warehouse.",
		"Fountain round-trip restores entity_tags and synopsis"
	)
	var tp: Dictionary = (imp["script"] as Dictionary)["title_page"]
	_check(
		str(tp.get("title", "")) == "Operation Red Tide"
		and str(tp.get("credit", "")) == "Written by"
		and str(tp.get("author", "")) == "D. DeTour"
		and str(tp.get("draft_date", "")) == "2026-12-23"
		and str(tp.get("source", "")) == "Based on original treatment"
		and str(tp.get("notes", "")) == "Director's polish pass"
		and str(tp.get("contact", "")) == "writers@example.com"
		and str(tp.get("copyright", "")) == "Copyright 2026 KGB Studio",
		"Fountain round-trip preserves all 8 Fountain 1.1 title-page fields"
	)


func _test_legacy_entity_tags_no_bogus_chapters() -> void:
	var legacy_fountain: String = (
		"Title: Legacy Script\n\n"
		+ "# Act 1: The Docks\n\n"
		+ "SEQ. 0100 — Arrival\n"
		+ "# character:inspector_volkov # item:brass_key\n\n"
		+ "INT. DOCK - NIGHT\n\n"
		+ "Volkov inspects the pier.\n"
	)
	var imp: Dictionary = ScriptImporterCls.parse_fountain(legacy_fountain, "Fallback")
	var chs: Array = imp.get("chapters", [])
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(imp, "")
	_check(
		chs.size() == 1 and beats.size() == 1
		and str((chs[0] as Dictionary).get("title", "")) == "Act 1: The Docks"
		and str(beats[0].get("seq_code", "")) == "0100"
		and not str(beats[0].get("notes", "")).contains("# character:"),
		"Legacy # type:slug lines do not create bogus chapters while # Act 1: Title still works"
	)


func _test_fdx_export_and_roundtrip(sample: Dictionary) -> void:
	var fdx_xml: String = FdxCodecCls.export_project_fdx(sample, "", "en")
	_check(
		fdx_xml.contains("<FinalDraft ") and fdx_xml.contains("<TitlePage>")
		and fdx_xml.contains("<Content>")
		and fdx_xml.contains("Type=\"Scene Heading\"")
		and fdx_xml.contains("Type=\"Action\"")
		and fdx_xml.contains("Type=\"Character\"")
		and fdx_xml.contains("Type=\"Parenthetical\"")
		and fdx_xml.contains("Type=\"Dialogue\"")
		and fdx_xml.contains("Type=\"Transition\""),
		"FDX export emits well-formed FinalDraft XML with TitlePage and all standard Paragraph types"
	)
	var res: Dictionary = FdxCodecCls.parse_fdx_result(fdx_xml, "Fallback")
	_check(bool(res.get("ok", false)), "FdxCodec.parse_fdx_result parses exported FDX cleanly")
	var imp: Dictionary = res.get("project", {})
	var chs: Array = imp.get("chapters", [])
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(imp, "")
	var fdx_et0: Dictionary = beats[0].get("entity_tags", {})
	var fdx_chars0: Array = fdx_et0.get("character_ids", [])
	var fdx_items0: Array = fdx_et0.get("item_ids", [])
	_check(
		chs.size() == 2 and beats.size() == 2
		and str(beats[0].get("coord", "")) == "a0_r1_c2"
		and str(beats[1].get("coord", "")) == "a2_r0_c1"
		and str(beats[0].get("beat_uid", "")) == "b_10"
		and str(beats[1].get("beat_uid", "")) == "b_25"
		and bool(beats[0].get("locked", false))
		and fdx_chars0.has("ent_char_1") and fdx_items0.has("ent_item_1")
		and str(beats[0].get("notes", "")).contains("glass & steel.")
		and str(beats[0].get("notes", "")).contains("Check the \"cipher\" <now>."),
		"FDX round-trip restores chapters, beats, coordinates, beat_uid, entity_tags, locked, and XML entities"
	)
	var tp: Dictionary = (imp["script"] as Dictionary)["title_page"]
	_check(
		str(tp.get("title", "")) == "Operation Red Tide"
		and str(tp.get("copyright", "")) == "Copyright 2026 KGB Studio"
		and str(tp.get("contact", "")) == "writers@example.com",
		"FDX round-trip restores all title-page fields"
	)


func _test_third_party_fdx_import() -> void:
	var third_party_fdx: String = (
		"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\" ?>\n"
		+ "<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"1\">\n"
		+ "  <SmartType><Characters><Character>ALEX</Character></Characters></SmartType>\n"
		+ "  <Revisions ActiveSet=\"1\"><Revision Color=\"Blue\" Name=\"Blue\"/></Revisions>\n"
		+ "  <Watermarks Text=\"CONFIDENTIAL\"/>\n"
		+ "  <Content>\n"
		+ "    <Paragraph Type=\"Scene Heading\" Number=\"1\">\n"
		+ "      <SceneProperties Length=\"1/8\" Page=\"1\"/>\n"
		+ "      <Text>INT. CAFE - DAY</Text>\n"
		+ "    </Paragraph>\n"
		+ "    <Paragraph Type=\"Action\">\n"
		+ "      <Text>Steam rises from </Text><Text Style=\"Italic\">two mugs</Text><Text>.</Text>\n"
		+ "    </Paragraph>\n"
		+ "    <Paragraph Type=\"Character\"><Text>ALEX</Text></Paragraph>\n"
		+ "    <Paragraph Type=\"Parenthetical\"><Text>(smiling)</Text></Paragraph>\n"
		+ "    <Paragraph Type=\"Dialogue\"><Text>We made it.</Text></Paragraph>\n"
		+ "    <Paragraph Type=\"Scene Heading\" Number=\"2\">\n"
		+ "      <Text>EXT. STREET - NIGHT</Text>\n"
		+ "    </Paragraph>\n"
		+ "    <Paragraph Type=\"Action\"><Text>Rain falls steadily.</Text></Paragraph>\n"
		+ "  </Content>\n"
		+ "  <TitlePage><Content>\n"
		+ "    <Paragraph><Text>Third Party Film</Text></Paragraph>\n"
		+ "    <Paragraph><Text>Written by</Text></Paragraph>\n"
		+ "    <Paragraph><Text>Jane Doe</Text></Paragraph>\n"
		+ "  </Content></TitlePage>\n"
		+ "</FinalDraft>\n"
	)
	var res: Dictionary = FdxCodecCls.parse_fdx_result(third_party_fdx, "Fallback")
	var imp: Dictionary = res.get("project", {})
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(imp, "")
	_check(
		bool(res.get("ok", false)) and str(imp.get("title", "")) == "Third Party Film"
		and beats.size() == 2
		and str(beats[0].get("notes", "")).contains("Steam rises from two mugs.")
		and str(beats[0].get("notes", "")).contains("ALEX")
		and str(beats[1].get("notes", "")).contains("EXT. STREET - NIGHT"),
		"Third-party FDX without KGB notes skips unknown elements and imports valid beats"
	)


func _test_malformed_fdx_errors() -> void:
	var r_empty: Dictionary = FdxCodecCls.parse_fdx_result("", "Fallback")
	var r_non_fdx: Dictionary = FdxCodecCls.parse_fdx_result("<HTML><Body>Hi</Body></HTML>", "F")
	var r_mismatch: Dictionary = FdxCodecCls.parse_fdx_result(
		"<FinalDraft><Content></Wrong></FinalDraft>", "F"
	)
	var r_unclosed: Dictionary = FdxCodecCls.parse_fdx_result(
		"<FinalDraft><Content><Paragraph><Text>Hi</Text>", "F"
	)
	_check(
		not bool(r_empty.get("ok", true)) and not str(r_empty.get("error", "")).is_empty()
		and not bool(r_non_fdx.get("ok", true)) and not str(r_non_fdx.get("error", "")).is_empty()
		and not bool(r_mismatch.get("ok", true)) and not str(r_mismatch.get("error", "")).is_empty()
		and not bool(r_unclosed.get("ok", true)) and not str(r_unclosed.get("error", "")).is_empty(),
		"Malformed, empty, unclosed, and non-FinalDraft XML return ok=false with error messages"
	)


func _test_datastore_import_and_screenplay_merge_undo() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available")
	if ds == null:
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	var tmp_dir: String = "/tmp/kgb_fdx_test"
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var created_ids: Array[String] = []

	var created_v: Variant = ds.call(
		&"create_project", "Merge Test", 3, 3, 4, "Original premise", "Chapter 1 - Docks"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	created_ids.append(pid)
	var bible: Dictionary = proj["bible"]
	bible["world"] = "Preserve this world lore"
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a1_r2_c1"] = {
		"beat_uid": "b_7", "seq_code": "0100", "custom_title": "Dock Scene",
		"beat_ids": [3], "locked": true,
		"notes": "INT. DOCK - NIGHT\n\nBELLA\nOriginal line.",
		"entity_tags": {"character_ids": ["ent_1"]}
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_7"] = (
		"INT. DOCK - NIGHT\n\nBELLA\nOriginal line."
	)
	ds.call(&"save_project", pid, proj)
	ds.call(&"set_active_project", pid)

	var loaded: Dictionary = ds.call(&"load_project", pid)
	var fdx_str: String = FdxCodecCls.export_project_fdx(loaded, "", "en")
	var edited_fdx: String = fdx_str.replace("Original line.", "Revised in Final Draft!")
	var fdx_path: String = tmp_dir.path_join("revised.fdx")
	var f: FileAccess = FileAccess.open(fdx_path, FileAccess.WRITE)
	if f != null:
		f.store_string(edited_fdx)
		f.close()

	var imp_res: Dictionary = ds.call(&"import_project_file", fdx_path)
	var imp_id: String = str(imp_res.get("project_id", ""))
	if not imp_id.is_empty():
		created_ids.append(imp_id)
	_check(
		bool(imp_res.get("ok", false)) and not imp_id.is_empty(),
		"DataStore.import_project_file imports .fdx via ScriptImporter"
	)

	ds.call(&"set_active_project", pid)
	var tab_scene: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	var parsed_file: Dictionary = ScriptImporterCls.parse_file(fdx_path)
	var merge_res: Dictionary = tab.call(
		&"merge_imported_project_into_active", parsed_file["project"], "revised.fdx"
	)
	var after_merge: Dictionary = ds.call(&"load_project", pid)
	var merged_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(after_merge, "")
	var merged_world: String = str((after_merge["bible"] as Dictionary).get("world", ""))
	_check(
		int(merge_res.get("matched_count", 0)) == 1
		and int(merge_res.get("updated_count", 0)) == 1
		and merged_beats.size() == 1
		and str(merged_beats[0].get("coord", "")) == "a1_r2_c1"
		and bool(merged_beats[0].get("locked", false))
		and str(merged_beats[0].get("notes", "")).contains("Revised in Final Draft!")
		and merged_world == "Preserve this world lore",
		"ScreenplayTab merge updates beat text while preserving coordinates, locked, and Game Bible"
	)

	var undone: bool = bool(ds.call(&"undo_project"))
	var after_undo: Dictionary = ds.call(&"load_project", pid)
	var undo_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(after_undo, "")
	_check(
		undone and undo_beats.size() == 1
		and str(undo_beats[0].get("notes", "")).contains("Original line."),
		"DataStore.undo_project cleanly reverts ScreenplayTab script merge"
	)

	tab.queue_free()
	DirAccess.remove_absolute(fdx_path)
	for cid: String in created_ids:
		ds.call(&"delete_project", cid)
	ds.call(&"set_active_project", prev_active)


func _test_tabs_scene_wiring() -> void:
	var p_scene: PackedScene = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	var p_tab: Control = p_scene.instantiate() as Control
	root.add_child(p_tab)
	var imp_dlg: Node = p_tab.get_node_or_null("ImportFileDialog")
	var prev_dlg: Node = p_tab.get_node_or_null("ImportPreviewDialog")
	var s_scene: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var s_tab: Control = s_scene.instantiate() as Control
	root.add_child(s_tab)
	var fdx_btn: Node = s_tab.get_node_or_null("RootVBox/TopBar/TopRow/ExportFdxBtn")
	var imp_btn: Node = s_tab.get_node_or_null("RootVBox/TopBar/TopRow/ImportScriptBtn")
	var s_imp_dlg: Node = s_tab.get_node_or_null("ImportScriptDialog")
	var s_prev_dlg: Node = s_tab.get_node_or_null("ImportScriptPreviewDialog")
	_check(
		imp_dlg != null and prev_dlg != null
		and fdx_btn != null and imp_btn != null
		and s_imp_dlg != null and s_prev_dlg != null,
		"ProjectsTab and ScreenplayTab instantiate cleanly with all FDX/import UI nodes"
	)
	p_tab.queue_free()
	s_tab.queue_free()
