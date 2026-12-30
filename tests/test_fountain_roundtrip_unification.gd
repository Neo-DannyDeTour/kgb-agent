## Headless regression suite verifying unified Fountain 1.1 export and import parity.
extends SceneTree

const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all_tests()
	print("=== Fountain Round-Trip Unification Tests: %d passed, %d failed ===" % [_passes, _failures])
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
	_test_multiline_title_export_and_roundtrip()
	_test_unknown_title_keys_and_indented_continuations()
	_test_bare_transition_not_treated_as_title_key()
	_test_boneyard_stripping_in_both_importers()
	_test_entity_tag_lines_roundtrip_and_fdx_predicate()
	_test_multi_act_distribution_parity_15_scenes()
	_test_append_current_preserves_existing_and_spreads_acts()
	_test_notes_empty_beat_scripts_populated_and_cell_filled()
	_test_script_importer_parse_file_contract()


func _test_multiline_title_export_and_roundtrip() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ml_tp", "Harbor Noir", "Chapter 1 - Docks"
	)
	var scr: Dictionary = proj["script"]
	var tp: Dictionary = scr["title_page"]
	tp["title"] = "Harbor Noir"
	tp["author"] = "Ivan Petrov\nMaria Sokolova"
	tp["contact"] = "Noir Agency\n42 Nevsky Ave\nivan@example.com"
	tp["copyright"] = "2026 Noir Studio\nAll rights reserved"
	tp["notes"] = "Shooting draft\nWith director comments"
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Dock Arrival",
		"beat_ids": [],
		"notes": "",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags()
	}
	(scr["beat_scripts"] as Dictionary)["ch_1::b_1"] = "INT. DOCK - NIGHT\n\nFog rolls in."

	var exported: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	var has_three_space_author: bool = exported.contains("Author: Ivan Petrov\n   Maria Sokolova\n")
	var has_three_space_contact: bool = exported.contains(
		"Contact: Noir Agency\n   42 Nevsky Ave\n   ivan@example.com\n"
	)
	var has_three_space_copy: bool = exported.contains(
		"Copyright: 2026 Noir Studio\n   All rights reserved\n"
	)
	var has_three_space_notes: bool = exported.contains(
		"Notes: Shooting draft\n   With director comments\n"
	)
	_check(
		has_three_space_author and has_three_space_contact
		and has_three_space_copy and has_three_space_notes,
		"export_project_fountain formats multi-line title fields with three-space indentation"
	)

	var sm_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(exported, "Fallback")
	var sm_tp: Dictionary = sm_parsed.get("title_page", {})
	var si_proj: Dictionary = ScriptImporterCls.parse_fountain(exported, "Fallback")
	var si_tp: Dictionary = (si_proj["script"] as Dictionary)["title_page"]
	_check(
		bool(sm_parsed.get("ok", false))
		and str(sm_tp.get("author", "")) == "Ivan Petrov\nMaria Sokolova"
		and str(sm_tp.get("contact", "")) == "Noir Agency\n42 Nevsky Ave\nivan@example.com"
		and str(sm_tp.get("copyright", "")) == "2026 Noir Studio\nAll rights reserved"
		and str(sm_tp.get("notes", "")) == "Shooting draft\nWith director comments"
		and str(si_tp.get("author", "")) == str(sm_tp.get("author", ""))
		and str(si_tp.get("contact", "")) == str(sm_tp.get("contact", ""))
		and str(si_tp.get("copyright", "")) == str(sm_tp.get("copyright", ""))
		and str(si_tp.get("notes", "")) == str(sm_tp.get("notes", "")),
		"Multi-line title fields round-trip identically in ScreenplayModel and ScriptImporter"
	)


func _test_unknown_title_keys_and_indented_continuations() -> void:
	var fountain_txt: String = "\n".join([
		"Title: Cold Harbor",
		"Revision: Blue Draft",
		"   Revised May 2026",
		"\tApproved by Producer",
		"Author: Jane Doe",
		"   John Smith",
		"Custom Metadata:",
		"   Line A",
		"   Line B",
		"Contact:",
		"   Agent Name",
		"   agent@example.com",
		"",
		"# Chapter 1",
		"",
		"INT. PIER - NIGHT",
		"",
		"A lone lantern swings."
	])
	var sm_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(fountain_txt, "Fallback")
	var sm_tp: Dictionary = sm_parsed.get("title_page", {})
	var sm_chs: Array = sm_parsed.get("chapters", [])
	var sm_beats: Array = (sm_chs[0] as Dictionary).get("beats", []) if not sm_chs.is_empty() else []
	var sm_body: String = str((sm_beats[0] as Dictionary).get("body", "")) if not sm_beats.is_empty() else ""

	var si_proj: Dictionary = ScriptImporterCls.parse_fountain(fountain_txt, "Fallback")
	var si_tp: Dictionary = (si_proj["script"] as Dictionary)["title_page"]
	var si_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(si_proj, "")
	var si_scripts: Dictionary = (si_proj["script"] as Dictionary)["beat_scripts"]
	var si_res: Dictionary = (
		ScreenplayModelCls.resolve_beat_content(si_beats[0], si_scripts)
		if not si_beats.is_empty() else {}
	)
	var si_body: String = str(si_res.get("script_body", ""))

	_check(
		str(sm_tp.get("title", "")) == "Cold Harbor"
		and str(sm_tp.get("author", "")) == "Jane Doe\nJohn Smith"
		and str(sm_tp.get("contact", "")) == "Agent Name\nagent@example.com"
		and str(si_tp.get("title", "")) == "Cold Harbor"
		and str(si_tp.get("author", "")) == "Jane Doe\nJohn Smith"
		and str(si_tp.get("contact", "")) == "Agent Name\nagent@example.com"
		and sm_beats.size() == 1 and si_beats.size() == 1
		and sm_body.begins_with("INT. PIER - NIGHT")
		and si_body.begins_with("INT. PIER - NIGHT")
		and not sm_body.contains("Blue Draft")
		and not sm_body.contains("Line A"),
		"Unknown title keys and indented continuations are skipped cleanly in both importers"
	)


func _test_bare_transition_not_treated_as_title_key() -> void:
	var script_txt: String = "FADE IN:\n\nINT. OFFICE - DAY\n\nPhone rings.\n"
	var parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(script_txt, "Fallback")
	var chs: Array = parsed.get("chapters", [])
	var beats: Array = (chs[0] as Dictionary).get("beats", []) if not chs.is_empty() else []
	_check(
		bool(parsed.get("ok", false))
		and beats.size() == 2
		and str((beats[0] as Dictionary).get("body", "")).contains("FADE IN:")
		and str((beats[1] as Dictionary).get("body", "")).begins_with("INT. OFFICE - DAY"),
		"Bare transition FADE IN: at top of title-less script is preserved in body"
	)


func _test_boneyard_stripping_in_both_importers() -> void:
	var fountain_txt: String = "\n".join([
		"Title: Boneyard Test",
		"",
		"/* SEQ. 999 - Cut */",
		"/*",
		"# Fake Cut Chapter",
		"SEQ. 998 — Deleted Scene",
		"INT. CUT ROOM - NIGHT",
		"*/",
		"# Real Chapter",
		"",
		"INT. VAULT - NIGHT /* inline comment */",
		"",
		"Elena opens /* hidden */ the safe.",
		"",
		"EXT. ROOFTOP - DAWN",
		"",
		"Sirens wail."
	])
	var sm_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(fountain_txt, "Fallback")
	var sm_chs: Array = sm_parsed.get("chapters", [])
	var sm_beats: Array = (sm_chs[0] as Dictionary).get("beats", []) if not sm_chs.is_empty() else []
	var sm_b0: String = str((sm_beats[0] as Dictionary).get("body", "")) if sm_beats.size() > 0 else ""

	var si_proj: Dictionary = ScriptImporterCls.parse_fountain(fountain_txt, "Fallback")
	var si_chs: Array = si_proj.get("chapters", [])
	var si_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(si_proj, "")
	var si_scripts: Dictionary = (si_proj["script"] as Dictionary)["beat_scripts"]
	var si_b0: String = (
		str(ScreenplayModelCls.resolve_beat_content(si_beats[0], si_scripts).get("script_body", ""))
		if not si_beats.is_empty() else ""
	)

	_check(
		sm_chs.size() == 1
		and str((sm_chs[0] as Dictionary).get("title", "")) == "Real Chapter"
		and sm_beats.size() == 2
		and si_chs.size() == 1
		and si_beats.size() == 2
		and not sm_b0.contains("/*") and not sm_b0.contains("*/")
		and not sm_b0.contains("inline comment") and not sm_b0.contains("hidden")
		and not si_b0.contains("/*") and not si_b0.contains("*/")
		and sm_b0 == si_b0,
		"Boneyards (single-line, multi-line, inline) are stripped before SEQ/chapter scan"
	)


func _test_entity_tag_lines_roundtrip_and_fdx_predicate() -> void:
	_check(
		ScreenplayModelCls.is_entity_tag_line("# character:ivan # location:docks")
		and FdxCodecCls._is_entity_tag_line("# character:ivan # location:docks")
		and ScreenplayModelCls.is_entity_tag_line("# item:cipher_key # enemy:guard")
		and not ScreenplayModelCls.is_entity_tag_line("# Chapter 1 - Docks")
		and not FdxCodecCls._is_entity_tag_line("# Chapter 1 - Docks"),
		"Shared entity-tag line predicate matches between ScreenplayModel and FdxCodec"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"tag_rt", "Tagged Noir", "Chapter 1 - Harbor"
	)
	var ent_c: Dictionary = EntityRegistryCls.create_entity(proj, "character", "Ivan", "ivan")
	var ent_l: Dictionary = EntityRegistryCls.create_entity(proj, "location", "Docks", "docks")
	var cid: String = str(ent_c.get("id", ""))
	var lid: String = str(ent_l.get("id", ""))
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var tags: Dictionary = EntityRegistryCls.make_empty_entity_tags()
	(tags["character_ids"] as Array).append(cid)
	(tags["location_ids"] as Array).append(lid)
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Pier Meeting",
		"beat_ids": [],
		"notes": "",
		"entity_tags": tags
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Warehouse Escape",
		"beat_ids": [],
		"notes": "",
		"entity_tags": tags.duplicate(true)
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = "INT. DOCK - NIGHT\n\nIvan checks his watch."
	bs["ch_1::b_2"] = "EXT. WAREHOUSE - NIGHT\n\nFootsteps echo."

	var exported: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	_check(
		exported.contains("# character:ivan # location:docks"),
		"export_project_fountain emits # character:<slug> # location:<slug> tag line"
	)

	var sm_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(exported, "Fallback")
	var sm_chs: Array = sm_parsed.get("chapters", [])
	var sm_beats: Array = (sm_chs[0] as Dictionary).get("beats", []) if not sm_chs.is_empty() else []
	var si_proj: Dictionary = ScriptImporterCls.parse_fountain(exported, "Fallback")
	var si_chs: Array = si_proj.get("chapters", [])
	var si_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(si_proj, "")
	var si_scripts: Dictionary = (si_proj["script"] as Dictionary)["beat_scripts"]
	var si_b0: String = (
		str(ScreenplayModelCls.resolve_beat_content(si_beats[0], si_scripts).get("script_body", ""))
		if si_beats.size() >= 1 else ""
	)
	var si_b1: String = (
		str(ScreenplayModelCls.resolve_beat_content(si_beats[1], si_scripts).get("script_body", ""))
		if si_beats.size() >= 2 else ""
	)

	_check(
		sm_chs.size() == 1 and sm_beats.size() == 2
		and si_chs.size() == 1 and si_beats.size() == 2
		and str((sm_beats[0] as Dictionary).get("body", "")).contains("Ivan checks his watch.")
		and str((sm_beats[1] as Dictionary).get("body", "")).contains("Footsteps echo.")
		and si_b0.contains("Ivan checks his watch.")
		and si_b1.contains("Footsteps echo.")
		and not si_b0.contains("# character:")
		and not si_b1.contains("# character:"),
		"Entity tag lines never create bogus chapters and preserve all SEQ. beat bodies"
	)


func _test_multi_act_distribution_parity_15_scenes() -> void:
	var lines: Array[String] = ["Title: Fifteen Scenes", "", "# Chapter 1 - Full Arc", ""]
	for i: int in range(1, 16):
		lines.append("INT. ROOM %d - DAY" % i)
		lines.append("")
		lines.append("Action for scene %d." % i)
		lines.append("")
	var fountain_txt: String = "\n".join(lines)

	var sm_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(fountain_txt, "Fallback")
	var sm_proj: Dictionary = ProjectSchemaCls.create_game_project("sm_15", "Base", "Empty")
	var apply_res: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		sm_proj, sm_parsed, "new_chapter", "ch_1"
	)
	var sm_ch: Dictionary = (sm_proj["chapters"] as Array)[1]
	var sm_act_counts: Array[int] = _count_beats_per_act(sm_ch)

	var si_proj: Dictionary = ScriptImporterCls.parse_fountain(fountain_txt, "Fallback")
	var si_ch: Dictionary = (si_proj["chapters"] as Array)[0]
	var si_act_counts: Array[int] = _count_beats_per_act(si_ch)

	_check(
		bool(apply_res.get("ok", false))
		and sm_act_counts == [5, 5, 5]
		and si_act_counts == [5, 5, 5],
		"15 scenes distribute identically across Acts 1, 2, 3 ([5, 5, 5]) in both importers"
	)


func _test_append_current_preserves_existing_and_spreads_acts() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("app_cur", "Base", "Chapter 1")
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Existing Opening",
		"beat_ids": [],
		"notes": "Keep me"
	}
	proj["beat_uid_seq"] = 2

	var lines: Array[String] = ["Title: Appended", ""]
	for i: int in range(1, 10):
		lines.append("EXT. STREET %d - NIGHT" % i)
		lines.append("")
		lines.append("Beat %d." % i)
		lines.append("")
	var parsed: Dictionary = ScreenplayModelCls.parse_fountain_import("\n".join(lines), "Fallback")
	var res: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		proj, parsed, "append_current", "ch_1"
	)
	var act_counts: Array[int] = _count_beats_per_act(ch0)
	var first_cell: Dictionary = ((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	_check(
		bool(res.get("ok", false))
		and int(res.get("beats_added", 0)) == 9
		and str(first_cell.get("custom_title", "")) == "Existing Opening"
		and act_counts[0] == 4 and act_counts[1] == 3 and act_counts[2] == 3,
		"append_current preserves existing beat and spreads appended beats across Acts 1..3"
	)


func _test_notes_empty_beat_scripts_populated_and_cell_filled() -> void:
	var fountain_txt: String = "\n".join([
		"Title: Notes Check",
		"",
		"# Chapter 1",
		"",
		"SEQ. 0100",
		"",
		"INT. ARCHIVE - NIGHT",
		"",
		"Dust motes drift."
	])
	var sm_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(fountain_txt, "Fallback")
	var sm_proj: Dictionary = ProjectSchemaCls.create_game_project("n_sm", "Base", "Orig")
	ScreenplayModelCls.apply_imported_script_to_project(sm_proj, sm_parsed, "new_chapter", "ch_1")
	var sm_ch: Dictionary = (sm_proj["chapters"] as Array)[1]
	var sm_cells: Dictionary = (sm_ch["matrix"] as Dictionary)["cells"]
	var sm_cell: Dictionary = sm_cells.values()[0] as Dictionary
	var sm_bs: Dictionary = (sm_proj["script"] as Dictionary)["beat_scripts"]
	var sm_key: String = "%s::%s" % [str(sm_ch.get("id", "")), str(sm_cell.get("beat_uid", ""))]

	var si_proj: Dictionary = ScriptImporterCls.parse_fountain(fountain_txt, "Fallback")
	var si_ch: Dictionary = (si_proj["chapters"] as Array)[0]
	var si_cells: Dictionary = (si_ch["matrix"] as Dictionary)["cells"]
	var si_cell: Dictionary = si_cells.values()[0] as Dictionary
	var si_bs: Dictionary = (si_proj["script"] as Dictionary)["beat_scripts"]
	var si_key: String = "%s::%s" % [str(si_ch.get("id", "")), str(si_cell.get("beat_uid", ""))]

	_check(
		str(sm_cell.get("notes", "")).is_empty()
		and ScreenplayModelCls.is_cell_filled(sm_cell)
		and str(sm_bs.get(sm_key, "")).contains("Dust motes drift.")
		and str(si_cell.get("notes", "")).is_empty()
		and ScreenplayModelCls.is_cell_filled(si_cell)
		and str(si_bs.get(si_key, "")).contains("Dust motes drift."),
		"Both importers keep cell notes empty, satisfy is_cell_filled, and store body in beat_scripts"
	)


func _test_script_importer_parse_file_contract() -> void:
	var path: String = ProjectSettings.globalize_path("user://exports/test_unify_parse_file.fountain")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join([
		"Title: File Contract",
		"Revision: Draft 4",
		"   Internal note",
		"Author: Alice",
		"   Bob",
		"",
		"/* SEQ. 999 - Cut */",
		"# Chapter 1",
		"",
		"SEQ. 0100 — Pier",
		"# character:detective_k # location:pier_office",
		"",
		"INT. PIER OFFICE - NIGHT",
		"",
		"DETECTIVE K",
		"Where is the ledger?",
		"",
		"EXT. BACK ALLEY - NIGHT",
		"",
		"INFORMANT",
		"Check the locker."
	]))
	f.close()
	var parsed: Dictionary = ScriptImporterCls.parse_file(path)
	DirAccess.remove_absolute(path)
	var props: Dictionary = parsed.get("extraction_proposals", {})
	var imp_proj: Dictionary = parsed.get("project", {}) as Dictionary
	var imp_ch: Dictionary = (imp_proj.get("chapters", []) as Array)[0] as Dictionary
	var imp_cell: Dictionary = (
		((imp_ch.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary).get(
			"a0_r0_c0", {}
		) as Dictionary
	)
	var imp_tags: Dictionary = imp_cell.get("entity_tags", {}) as Dictionary
	_check(
		bool(parsed.get("ok", false))
		and str(parsed.get("format", "")) == "fountain"
		and str(parsed.get("title", "")) == "File Contract"
		and int(parsed.get("chapters_count", 0)) == 1
		and int(parsed.get("beats_count", 0)) == 1
		and (parsed.get("chapter_summaries", []) as Array).size() == 1
		and (imp_tags.get("character_ids", []) as Array).size() == 1
		and (imp_tags.get("location_ids", []) as Array).size() == 1
		and (props.get("new_characters", []) as Array).size() == 1
		and (props.get("new_locations", []) as Array).size() == 1,
		"ScriptImporter.parse_file preserves preview contract, hydrates entity_tags, and proposes untagged entities"
	)


func _count_beats_per_act(chapter: Dictionary) -> Array[int]:
	var mat: Dictionary = chapter.get("matrix", {})
	var act_count: int = int(mat.get("act_count", 3))
	var counts: Array[int] = []
	for _a: int in range(act_count):
		counts.append(0)
	var cells: Dictionary = mat.get("cells", {})
	for coord_var: Variant in cells.keys():
		var cell_var: Variant = cells[coord_var]
		if not (cell_var is Dictionary) or not ScreenplayModelCls.is_cell_filled(cell_var as Dictionary):
			continue
		var pos: Vector3i = ScreenplayModelCls.parse_coord(str(coord_var))
		if pos.x >= 0 and pos.x < act_count:
			counts[pos.x] += 1
	return counts
