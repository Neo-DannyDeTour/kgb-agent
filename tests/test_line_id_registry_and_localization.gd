## Headless automated test suite for persistent LineIdRegistry and companion localization tables.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const LineIdRegistryCls = preload("res://scripts/data/line_id_registry.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const LocTableExporterCls = preload("res://scripts/data/exporters/localization_table_exporter.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("=== Persistent Line ID Registry & Localization Tables Test Suite ===")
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
	_test_insertion_preserves_downstream_ids()
	_test_single_word_edit_retains_line_id()
	_test_duplicate_and_cyrillic_beat_uids_zero_collisions()
	_test_legacy_schema_v2_without_registry()
	_test_articy_localization_and_twee_line_map()
	_test_screenplay_csv_matches_engine_line_ids()
	_test_companion_csv_and_po_tables_and_determinism()
	_test_non_regression_existing_exports()
	await _test_ui_dual_file_export_and_status()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _make_sample_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"loc_test_proj",
		"Signal Tower",
		"Chapter 1 - Relay",
		3, 3, 4,
		"Restore the coastal beacon."
	)
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Beacon Deck",
		"beat_ids": [1],
		"links": [
			{"target": "b_2", "label": "Climb the mast"},
			{"target": "b_2", "label": "Check the fusebox"}
		],
		"notes": "",
		"locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Switchgear",
		"beat_ids": [2],
		"notes": "",
		"locked": false
	}
	var scr: Dictionary = proj["script"]
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_1"] = (
		"INT. BEACON DECK - NIGHT\n\n"
		+ "Rain lashes the iron catwalk.\n\n"
		+ "BELLA\n(whispering)\nStay low. Listen for the rails.\n\n"
		+ "ORLOV\nValve room is ahead."
	)
	bs["ch_1::b_2"] = "ORLOV\nFlip the breaker now."
	return ProjectSchemaCls.normalize_project(proj)


func _test_insertion_preserves_downstream_ids() -> void:
	var proj: Dictionary = _make_sample_project()
	var b1_before: Dictionary = NarrativeExporterCls.export_project_bundle(
		NarrativeExporterCls.FMT_YARN, proj, "", "en", "csv"
	)
	var yarn_before: String = str(b1_before.get("script_content", ""))
	var ink_before: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, proj, "", "en"
	)
	_check(
		yarn_before.contains("Rain lashes the iron catwalk. #line:b_1_1")
		and yarn_before.contains("BELLA: Stay low. Listen for the rails. #line:b_1_2")
		and yarn_before.contains("ORLOV: Valve room is ahead. #line:b_1_3")
		and yarn_before.contains("-> Climb the mast #line:b_1_4")
		and yarn_before.contains("-> Check the fusebox #line:b_1_5"),
		"Initial Yarn export assigns deterministic sequential line IDs"
	)
	_check(
		ink_before.contains("BELLA: Stay low. Listen for the rails. #id:b_1_2")
		and ink_before.contains("ORLOV: Valve room is ahead. #id:b_1_3")
		and ink_before.contains("+ [Climb the mast] -> beat_b_2 #id:b_1_4"),
		"Initial Ink export emits matching #id: tags on dialogue and choices"
	)

	# Insert a brand-new dialogue line at the very top of beat b_1.
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = (
		"INT. BEACON DECK - NIGHT\n\n"
		+ "BELLA\nHold on, the wind is picking up!\n\n"
		+ "Rain lashes the iron catwalk.\n\n"
		+ "BELLA\n(whispering)\nStay low. Listen for the rails.\n\n"
		+ "ORLOV\nValve room is ahead."
	)

	var yarn_after: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, proj, "", "en"
	)
	var ink_after: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, proj, "", "en"
	)
	var json_after: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, proj, "", "en"
	)
	var articy_after: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, proj, "", "en"
	)
	var csv_after: String = ScreenplayModelCls.export_project_csv(proj, "", "en")

	_check(
		yarn_after.contains("BELLA: Hold on, the wind is picking up! #line:b_1_6")
		and yarn_after.contains("Rain lashes the iron catwalk. #line:b_1_1")
		and yarn_after.contains("BELLA: Stay low. Listen for the rails. #line:b_1_2")
		and yarn_after.contains("ORLOV: Valve room is ahead. #line:b_1_3")
		and yarn_after.contains("-> Climb the mast #line:b_1_4")
		and yarn_after.contains("-> Check the fusebox #line:b_1_5"),
		"Inserting line at top of beat keeps all downstream Yarn #line: tags unchanged"
	)
	_check(
		ink_after.contains("BELLA: Hold on, the wind is picking up! #id:b_1_6")
		and ink_after.contains("Rain lashes the iron catwalk. #id:b_1_1")
		and ink_after.contains("BELLA: Stay low. Listen for the rails. #id:b_1_2")
		and ink_after.contains("ORLOV: Valve room is ahead. #id:b_1_3")
		and ink_after.contains("+ [Climb the mast] -> beat_b_2 #id:b_1_4"),
		"Inserting line at top of beat keeps all downstream Ink #id: tags unchanged"
	)
	_check(
		json_after.contains("\"line_id\": \"b_1_6\"")
		and json_after.contains("\"line_id\": \"b_1_1\"")
		and json_after.contains("\"line_id\": \"b_1_2\"")
		and json_after.contains("\"line_id\": \"b_1_3\""),
		"Canonical JSON retains all downstream line_id values after top insertion"
	)
	_check(
		articy_after.contains("\"LocaID\": \"b_1_6\"")
		and articy_after.contains("\"LocaID\": \"b_1_2\"")
		and articy_after.contains("\"LocaID\": \"b_1_3\""),
		"articy:draft retains all downstream LocaID values after top insertion"
	)
	_check(
		csv_after.contains("Hold on, the wind is picking up!\",,,b_1_6,en")
		and csv_after.contains("Stay low. Listen for the rails.,,,b_1_2,en")
		and csv_after.contains("Valve room is ahead.,,,b_1_3,en"),
		"Screenplay CSV retains all downstream line_id values after top insertion"
	)


func _test_single_word_edit_retains_line_id() -> void:
	var proj: Dictionary = _make_sample_project()
	NarrativeExporterCls.export_project(NarrativeExporterCls.FMT_YARN, proj, "", "en")
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = (
		"INT. BEACON DECK - NIGHT\n\n"
		+ "Rain lashes the iron catwalk.\n\n"
		+ "BELLA\n(whispering)\nStay low. Listen for the trains.\n\n"
		+ "ORLOV\nValve room is ahead."
	)
	var csv_bundle: Dictionary = NarrativeExporterCls.export_project_bundle(
		NarrativeExporterCls.FMT_YARN, proj, "", "en", "csv"
	)
	var po_bundle: Dictionary = NarrativeExporterCls.export_project_bundle(
		NarrativeExporterCls.FMT_INK, proj, "", "en", "po"
	)
	var yarn_txt: String = str(csv_bundle.get("script_content", ""))
	var csv_txt: String = str(csv_bundle.get("table_content", ""))
	var po_txt: String = str(po_bundle.get("table_content", ""))
	_check(
		yarn_txt.contains("BELLA: Stay low. Listen for the trains. #line:b_1_2"),
		"Single-word edit in dialogue retains original line_id in Yarn script"
	)
	var expected_csv_line: String = (
		"b_1_2,en,beat_b_1,0100,b_1,dialogue,BELLA,(whispering),"
		+ "Stay low. Listen for the trains."
	)
	_check(
		csv_txt.contains(expected_csv_line),
		"Single-word edit retains original line_id in companion CSV table"
	)
	_check(
		po_txt.contains("msgctxt \"b_1_2\"\nmsgid \"Stay low. Listen for the trains.\""),
		"Single-word edit retains original line_id in companion PO table"
	)


func _test_duplicate_and_cyrillic_beat_uids_zero_collisions() -> void:
	# Un-normalized raw project intentionally containing duplicate beat_uid and Cyrillic beat_uid.
	var raw: Dictionary = {
		"schema_version": 2,
		"id": "dup_cyr_proj",
		"title": "Duplicate & Cyrillic UIDs",
		"chapters": [
			{
				"id": "ch_1",
				"chapter_num": 1,
				"title": "Глава 1",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_1",
							"seq_code": "0100",
							"custom_title": "First",
							"beat_ids": [1],
							"notes": "First beat line."
						},
						"a0_r0_c1": {
							"beat_uid": "b_1",
							"seq_code": "0110",
							"custom_title": "Second",
							"beat_ids": [2],
							"notes": "Second beat line."
						},
						"a0_r0_c2": {
							"beat_uid": "сцена_1",
							"seq_code": "0120",
							"custom_title": "Кириллица 1",
							"beat_ids": [3],
							"notes": "Первая реплика."
						},
						"a0_r1_c0": {
							"beat_uid": "сцена_1",
							"seq_code": "0130",
							"custom_title": "Кириллица 2",
							"beat_ids": [4],
							"notes": "Вторая реплика."
						}
					}
				}
			}
		],
		"script": {"beat_scripts": {}}
	}
	var bundle: Dictionary = NarrativeExporterCls.export_project_bundle(
		NarrativeExporterCls.FMT_YARN, raw, "", "ru", "csv"
	)
	var yarn_txt: String = str(bundle.get("script_content", ""))
	var ink_txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, raw, "", "ru"
	)
	var model: Dictionary = NarrativeExportModelCls.build(raw, "", "ru")
	var rows: Array[Dictionary] = LocTableExporterCls.collect_rows(model)
	var seen_ids: Dictionary = {}
	var dup_count: int = 0
	for r: Dictionary in rows:
		var lid: String = str(r.get("line_id", ""))
		if lid.is_empty() or seen_ids.has(lid):
			dup_count += 1
		seen_ids[lid] = true
	var yarn_tags: Array[String] = _extract_prefixed_tags(yarn_txt, "#line:")
	var ink_tags: Array[String] = _extract_prefixed_tags(ink_txt, "#id:")
	_check(
		rows.size() == 4 and dup_count == 0,
		"Duplicate and Cyrillic beat_uid values produce 4 unique line_ids with zero duplicates"
	)
	_check(
		yarn_tags.size() == 4 and _all_unique(yarn_tags)
		and ink_tags.size() == 4 and _all_unique(ink_tags),
		"Zero duplicate #line: or #id: tags occur in Yarn and Ink scripts"
	)


func _test_legacy_schema_v2_without_registry() -> void:
	var legacy: Dictionary = {
		"schema_version": 2,
		"id": "legacy_no_reg",
		"title": "Legacy Project",
		"chapters": [
			{
				"id": "ch_1",
				"chapter_num": 1,
				"title": "Chapter 1",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_1",
							"seq_code": "0100",
							"custom_title": "Opening",
							"beat_ids": [1],
							"notes": "BELLA\nWe are live."
						}
					}
				}
			}
		],
		"script": {
			"title_page": {"title": "Legacy Project"},
			"beat_scripts": {"ch_1::b_1": "BELLA\nWe are live."}
		}
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(legacy)
	var scr: Dictionary = norm.get("script", {})
	_check(
		int(norm.get("schema_version", 0)) == 2
		and scr.has("line_registry")
		and (scr.get("line_registry") is Dictionary),
		"Legacy Schema v2 project without line_registry normalizes cleanly with SCHEMA_VERSION == 2"
	)
	var first_export: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, norm, "", "en"
	)
	var second_export: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, norm, "", "en"
	)
	var lr: Dictionary = (norm["script"] as Dictionary).get("line_registry", {})
	_check(
		first_export == second_export and lr.has("ch_1::b_1")
		and first_export.contains("#line:b_1_1"),
		"First export populates deterministic initial line_registry IDs idempotently"
	)
	var ds: Node = root.get_node_or_null("DataStore")
	if ds != null:
		var tmp_pid: String = "test_legacy_reg_save"
		ds.call(&"save_project", tmp_pid, legacy)
		var reloaded_var: Variant = ds.call(&"load_project", tmp_pid)
		var reloaded: Dictionary = reloaded_var if reloaded_var is Dictionary else {}
		var r_scr: Dictionary = reloaded.get("script", {})
		var r_lr: Dictionary = r_scr.get("line_registry", {})
		_check(
			r_lr.has("ch_1::b_1"),
			"DataStore.save_project reconciles and persists line_registry for legacy projects"
		)
		ds.call(&"delete_project", tmp_pid)


func _test_articy_localization_and_twee_line_map() -> void:
	var proj: Dictionary = _make_sample_project()
	var art_bundle: Dictionary = NarrativeExporterCls.export_project_bundle(
		NarrativeExporterCls.FMT_ARTICY, proj, "", "en", "csv"
	)
	var art_parsed: Variant = JSON.parse_string(str(art_bundle.get("script_content", "")))
	_check(art_parsed is Dictionary, "articy:draft bundle script is valid JSON")
	if art_parsed is Dictionary:
		var doc: Dictionary = art_parsed
		var settings: Dictionary = doc.get("Settings", {})
		var pkgs: Array = doc.get("Packages", [])
		var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
		var found_b1_loca: bool = false
		var found_conn_loca: bool = false
		for m_var: Variant in models:
			if not (m_var is Dictionary):
				continue
			var m: Dictionary = m_var
			if str(m.get("Type", "")) != "Dialogue":
				continue
			var props: Dictionary = m.get("Properties", {})
			var tpl: Dictionary = m.get("Template", {})
			var kb: Dictionary = tpl.get("KgbBeat", {})
			if str(props.get("TechnicalName", "")) == "beat_b_1":
				var lid: String = str(kb.get("LocaID", ""))
				var lines_arr: Array = kb.get("Lines", [])
				found_b1_loca = (lid == "b_1_1" and lines_arr.size() == 3)
				var out_pins: Array = props.get("OutputPins", [])
				if not out_pins.is_empty() and out_pins[0] is Dictionary:
					var conns: Array = (out_pins[0] as Dictionary).get("Connections", [])
					if conns.size() == 2 and str((conns[0] as Dictionary).get("LocaID", "")) == "b_1_4":
						found_conn_loca = true
		var csv_txt: String = str(art_bundle.get("table_content", ""))
		_check(
			bool(settings.get("set_Localization", false)) == true
			and found_b1_loca and found_conn_loca
			and csv_txt.contains("b_1_1,") and csv_txt.contains("b_1_4,"),
			"articy:draft sets set_Localization=true and attaches LocaID matching companion CSV"
		)
	var twee_txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, proj, "", "en"
	)
	_check(
		twee_txt.contains("\"line_map\":{")
		and twee_txt.contains("\"b_1_2\":\"Stay low. Listen for the rails.\""),
		"Twee 3 passage header JSON includes deterministic passage line_map"
	)


func _test_screenplay_csv_matches_engine_line_ids() -> void:
	var proj: Dictionary = _make_sample_project()
	var yarn_txt: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, proj, "", "ru"
	)
	var sp_csv: String = ScreenplayModelCls.export_project_csv(proj, "", "ru")
	_check(
		sp_csv.begins_with(
			"seq_code,beat_uid,chapter,chapter_num,act,beat_ids,"
			+ "block_type,character,parenthetical,text,synopsis,entity_tags,line_id,locale,dual,scene_number\r\n"
		)
		and sp_csv.contains("b_1_1,ru,false,\r\n")
		and sp_csv.contains("b_1_2,ru,false,\r\n")
		and sp_csv.contains("b_1_3,ru,false,\r\n")
		and sp_csv.contains("b_2_1,ru,false,\r\n")
		and yarn_txt.contains("#line:b_1_2") and yarn_txt.contains("#line:b_2_1"),
		"ScreenplayModel.export_project_csv includes line_id and locale matching engine exporters"
	)


func _test_companion_csv_and_po_tables_and_determinism() -> void:
	var proj: Dictionary = _make_sample_project()
	var csv_a: String = NarrativeExporterCls.export_localization_table(proj, "csv", "", "en")
	var csv_b: String = NarrativeExporterCls.export_localization_table(proj, "csv", "", "en")
	var po_a: String = NarrativeExporterCls.export_localization_table(proj, "po", "", "en")
	var po_b: String = NarrativeExporterCls.export_localization_table(proj, "po", "", "en")
	var expected_row: String = (
		"b_1_2,en,beat_b_1,0100,b_1,dialogue,BELLA,(whispering),"
		+ "Stay low. Listen for the rails."
	)
	_check(
		csv_a == csv_b and csv_a.begins_with(LocTableExporterCls.CSV_HEADER + "\r\n")
		and csv_a.contains(expected_row)
		and csv_a.contains("b_1_4,en,beat_b_1,0100,b_1,choice,,,Climb the mast"),
		"Companion CSV table emits all 9 RFC 4180 columns deterministically"
	)
	_check(
		po_a == po_b
		and po_a.contains("\"Content-Type: text/plain; charset=UTF-8\\n\"")
		and po_a.contains("#. character: BELLA")
		and po_a.contains("#. parenthetical: (whispering)")
		and po_a.contains("#: beat_b_1:b_1_2")
		and po_a.contains("msgctxt \"b_1_2\"\nmsgid \"Stay low. Listen for the rails.\"\nmsgstr \"\""),
		"Companion GNU gettext PO table emits valid metadata comments and msgctxt/msgid pairs"
	)
	var all_det: bool = true
	for spec: Dictionary in NarrativeExporterCls.get_format_specs():
		var fid: String = str(spec.get("id", ""))
		var ba: Dictionary = NarrativeExporterCls.export_project_bundle(fid, proj, "", "en", "csv")
		var bb: Dictionary = NarrativeExporterCls.export_project_bundle(fid, proj, "", "en", "csv")
		if str(ba.get("script_content", "")) != str(bb.get("script_content", "")) \
				or str(ba.get("table_content", "")) != str(bb.get("table_content", "")):
			all_det = false
	_check(all_det, "All 5 engine bundle exports are byte-for-byte deterministic")


func _test_non_regression_existing_exports() -> void:
	var proj: Dictionary = _make_sample_project()
	var f_out: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	var m_out: String = ScreenplayModelCls.export_project_markdown(proj, "", "en")
	var h_out: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	var gdd_out: String = ProjectSchemaCls.format_one_page_gdd_markdown(proj, "en")
	_check(
		f_out.contains("Title: Signal Tower") and m_out.contains("```fountain")
		and h_out.contains("Courier New") and gdd_out.contains("One-Page GDD"),
		"Fountain, Markdown, printable HTML, and One-Page GDD exports remain intact"
	)


func _test_ui_dual_file_export_and_status() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	if ds == null:
		_check(false, "DataStore autoload available for UI dual-file export checks")
		return
	var proj: Dictionary = _make_sample_project()
	var saved_dir: String = str(ds.get(&"md_export_dir"))
	var tmp_dir: String = "/tmp/kgb_loc_ui_test_out"
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	ds.set(&"md_export_dir", tmp_dir)
	var created: Array[String] = []

	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_res is PackedScene:
		var sc: Node = (sc_res as PackedScene).instantiate()
		root.add_child(sc)
		sc.set(&"_project", proj)
		sc.set(&"_scope_chapter_id", "")
		sc.call(&"_on_export_menu_selected", 101) # Yarn
		var sc_val_dlg: ConfirmationDialog = sc.get(&"_export_validation_dialog") as ConfirmationDialog
		if sc_val_dlg != null and sc_val_dlg.visible:
			sc.call(&"_on_export_validation_confirmed")
		var sc_target: String = tmp_dir.path_join("ui_screenplay_test.yarn")
		var sc_table: String = tmp_dir.path_join("ui_screenplay_test.strings.csv")
		sc.call(&"_on_export_file_selected", sc_target)
		var deadline: int = Time.get_ticks_msec() + 15000
		while bool(sc.get(&"_export_busy")) and Time.get_ticks_msec() < deadline:
			await process_frame
		var sc_status: Label = sc.find_child("StatusLabel", true, false) as Label
		var sc_msg: String = sc_status.text if sc_status != null else ""
		_check(
			FileAccess.file_exists(sc_target) and FileAccess.file_exists(sc_table)
			and sc_msg.contains(sc_target) and sc_msg.contains(sc_table),
			"ScreenplayTab writes both engine script and companion .strings.csv and reports both paths"
		)
		if FileAccess.file_exists(sc_target):
			created.append(sc_target)
		if FileAccess.file_exists(sc_table):
			created.append(sc_table)
		root.remove_child(sc)
		sc.free()

	var pr_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pr_res is PackedScene:
		var pr: Node = (pr_res as PackedScene).instantiate()
		root.add_child(pr)
		var tmp_pid: String = "test_proj_tab_loc_bundle"
		ds.call(&"save_project", tmp_pid, proj)
		pr.call(&"_on_export_engine_selected", 2, tmp_pid) # Yarn
		var pr_val_dlg: ConfirmationDialog = pr.get(&"_export_validation_dialog") as ConfirmationDialog
		if pr_val_dlg != null and pr_val_dlg.visible:
			pr.call(&"_on_engine_export_validation_confirmed")
		var pr_status: Label = pr.find_child("StatusLabel", true, false) as Label
		var pr_msg: String = pr_status.text if pr_status != null else ""
		var parts: PackedStringArray = pr_msg.trim_prefix("Exported: ").split(" + ")
		var p_script: String = parts[0].strip_edges() if parts.size() >= 1 else ""
		var p_table: String = parts[1].strip_edges() if parts.size() >= 2 else ""
		_check(
			parts.size() == 2
			and p_script.ends_with(".yarn") and FileAccess.file_exists(p_script)
			and p_table.ends_with(".strings.csv") and FileAccess.file_exists(p_table),
			"ProjectsTab writes both engine script and companion .strings.csv and reports both paths"
		)
		if FileAccess.file_exists(p_script):
			created.append(p_script)
		if FileAccess.file_exists(p_table):
			created.append(p_table)
		ds.call(&"delete_project", tmp_pid)
		root.remove_child(pr)
		pr.free()

	for p: String in created:
		DirAccess.remove_absolute(p)
	ds.set(&"md_export_dir", saved_dir)


func _extract_prefixed_tags(text: String, prefix: String) -> Array[String]:
	var out: Array[String] = []
	var pos: int = 0
	while true:
		var idx: int = text.find(prefix, pos)
		if idx < 0:
			break
		var start: int = idx + prefix.length()
		var end: int = start
		while end < text.length():
			var ch: String = text.substr(end, 1)
			if ch == " " or ch == "\n" or ch == "\r" or ch == "\t":
				break
			end += 1
		out.append(text.substr(start, end - start))
		pos = end
	return out


func _all_unique(arr: Array[String]) -> bool:
	var seen: Dictionary = {}
	for s: String in arr:
		if s.is_empty() or seen.has(s):
			return false
		seen[s] = true
	return true
