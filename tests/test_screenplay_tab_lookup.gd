## Headless regression tests for ScreenplayTab chapter/cell lookup and commit flows.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== ScreenplayTab Lookup & Commit Regression Suite ===")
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
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	_check(sc_res is PackedScene, "screenplay_tab.tscn loads as PackedScene")
	if not (sc_res is PackedScene):
		return
	var sc: Node = (sc_res as PackedScene).instantiate()
	root.add_child(sc)
	var proj: Dictionary = _build_fixture_project()
	_test_get_chapter_for_beat(sc, proj)
	_test_get_cell_in_project(sc, proj)
	_test_seq_validation_and_drift(sc, proj)
	_test_in_place_cell_mutations(sc, proj)
	_test_commit_flows_with_datastore(sc, proj)
	root.remove_child(sc)
	sc.free()


func _build_fixture_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_screenplay_lookup",
		"Lookup Regression Project",
		"Chapter 1 - Metro",
		3, 3, 4,
		"Verify chapter and cell lookup helpers."
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Floodgate", 3, 3, 4, "Drain the lock", "ch_2"
	)
	var chs: Array = proj["chapters"]
	chs.append(ch2)
	var ch1: Dictionary = chs[0]
	var ch1_mat: Dictionary = ch1["matrix"]
	var ch1_cells: Dictionary = ch1_mat["cells"]
	ch1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Opening Platform",
		"beat_ids": [1],
		"notes": "",
		"locked": false
	}
	ch1_cells["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Rusted Hatch",
		"beat_ids": [2],
		"notes": "",
		"locked": false
	}
	ch1_cells["a0_r0_c2"] = {
		"beat_uid": "b_3",
		"seq_code": "0120",
		"custom_title": "Valve Room",
		"beat_ids": [3],
		"notes": "",
		"locked": false
	}
	var ch2_mat: Dictionary = ch2["matrix"]
	var ch2_cells: Dictionary = ch2_mat["cells"]
	ch2_cells["a0_r0_c0"] = {
		"beat_uid": "b_4",
		"seq_code": "0200",
		"custom_title": "Sluice Gate",
		"beat_ids": [4],
		"notes": "",
		"locked": false
	}
	return ProjectSchemaCls.normalize_project(proj)


func _test_get_chapter_for_beat(sc: Node, proj: Dictionary) -> void:
	var beat1: Dictionary = {"chapter_id": "ch_1", "coord": "a0_r0_c0", "beat_uid": "b_1"}
	var ch1_var: Variant = sc.call(&"_get_chapter_for_beat", proj, beat1)
	_check(ch1_var is Dictionary, "_get_chapter_for_beat returns a Dictionary")
	var ch1: Dictionary = ch1_var if ch1_var is Dictionary else {}
	_check(
		str(ch1.get("id", "")) == "ch_1" and ch1.get("matrix") is Dictionary
		and not ch1.has("beat_uid"),
		"_get_chapter_for_beat returns ch_1 chapter dictionary with matrix, not a cell"
	)

	var beat2: Dictionary = {"chapter_id": "ch_2", "coord": "a0_r0_c0", "beat_uid": "b_4"}
	var ch2_var: Variant = sc.call(&"_get_chapter_for_beat", proj, beat2)
	var ch2: Dictionary = ch2_var if ch2_var is Dictionary else {}
	_check(
		str(ch2.get("id", "")) == "ch_2" and ch2.get("matrix") is Dictionary,
		"_get_chapter_for_beat resolves second chapter ch_2"
	)

	var missing_id: Dictionary = sc.call(&"_get_chapter_for_beat", proj, {"coord": "a0_r0_c0"})
	_check(missing_id.is_empty(), "_get_chapter_for_beat returns {} when chapter_id is missing")

	var unknown_id: Dictionary = sc.call(
		&"_get_chapter_for_beat", proj, {"chapter_id": "ch_999", "coord": "a0_r0_c0"}
	)
	_check(unknown_id.is_empty(), "_get_chapter_for_beat returns {} when chapter_id is unknown")

	var bad_chapters_proj: Dictionary = {"chapters": "not_an_array"}
	var bad_chapters: Dictionary = sc.call(&"_get_chapter_for_beat", bad_chapters_proj, beat1)
	_check(
		bad_chapters.is_empty(),
		"_get_chapter_for_beat returns {} when chapters is not an Array"
	)

	var non_dict_proj: Dictionary = {"chapters": ["not_a_dict"]}
	var non_dict: Dictionary = sc.call(&"_get_chapter_for_beat", non_dict_proj, beat1)
	_check(
		non_dict.is_empty(),
		"_get_chapter_for_beat returns {} when chapter entry is not a Dictionary"
	)


func _test_get_cell_in_project(sc: Node, proj: Dictionary) -> void:
	var beat1: Dictionary = {"chapter_id": "ch_1", "coord": "a0_r0_c0", "beat_uid": "b_1"}
	var cell1: Dictionary = sc.call(&"_get_cell_in_project", proj, beat1)
	_check(
		not cell1.is_empty() and str(cell1.get("beat_uid", "")) == "b_1"
		and str(cell1.get("seq_code", "")) == "0100",
		"_get_cell_in_project resolves mutable cell for ch_1 a0_r0_c0"
	)

	var beat2: Dictionary = {"chapter_id": "ch_2", "coord": "a0_r0_c0", "beat_uid": "b_4"}
	var cell2: Dictionary = sc.call(&"_get_cell_in_project", proj, beat2)
	_check(
		not cell2.is_empty() and str(cell2.get("beat_uid", "")) == "b_4"
		and str(cell2.get("seq_code", "")) == "0200",
		"_get_cell_in_project resolves mutable cell for ch_2 a0_r0_c0"
	)

	var missing_coord: Dictionary = sc.call(
		&"_get_cell_in_project", proj, {"chapter_id": "ch_1", "coord": "a9_r9_c9"}
	)
	_check(missing_coord.is_empty(), "_get_cell_in_project returns {} for absent coord")

	var no_matrix_proj: Dictionary = {"chapters": [{"id": "ch_1"}]}
	var no_matrix: Dictionary = sc.call(&"_get_cell_in_project", no_matrix_proj, beat1)
	_check(no_matrix.is_empty(), "_get_cell_in_project returns {} when matrix is absent")

	var no_cells_proj: Dictionary = {"chapters": [{"id": "ch_1", "matrix": {}}]}
	var no_cells: Dictionary = sc.call(&"_get_cell_in_project", no_cells_proj, beat1)
	_check(no_cells.is_empty(), "_get_cell_in_project returns {} when cells is absent")


func _test_seq_validation_and_drift(sc: Node, proj: Dictionary) -> void:
	var beat1: Dictionary = {"chapter_id": "ch_1", "coord": "a0_r0_c0", "beat_uid": "b_1"}
	var ch1: Dictionary = sc.call(&"_get_chapter_for_beat", proj, beat1)

	var dup_res: Dictionary = ScreenplayModelCls.validate_seq_code("0110", ch1, "a0_r0_c0")
	_check(
		not bool(dup_res.get("valid", true))
		and str(dup_res.get("error_key", "")) == "seq_err_duplicate",
		"validate_seq_code rejects duplicate SEQ from sibling beat in chapter"
	)

	var self_res: Dictionary = ScreenplayModelCls.validate_seq_code("0100", ch1, "a0_r0_c0")
	_check(
		bool(self_res.get("valid", false)) and str(self_res.get("normalized", "")) == "0100",
		"validate_seq_code allows beat's own SEQ code when exclude_coord matches"
	)

	var unique_res: Dictionary = ScreenplayModelCls.validate_seq_code("0105", ch1, "a0_r0_c0")
	_check(
		bool(unique_res.get("valid", false)) and str(unique_res.get("normalized", "")) == "0105",
		"validate_seq_code accepts unique valid SEQ code"
	)

	_check(
		not ScreenplayModelCls.detect_seq_drift(ch1),
		"detect_seq_drift returns false for ordered chapter SEQ codes"
	)

	var cell1: Dictionary = sc.call(&"_get_cell_in_project", proj, beat1)
	cell1["seq_code"] = "0150"
	_check(
		ScreenplayModelCls.detect_seq_drift(ch1),
		"detect_seq_drift returns true after out-of-order cell seq_code mutation"
	)
	cell1["seq_code"] = "0100"
	_check(
		not ScreenplayModelCls.detect_seq_drift(ch1),
		"detect_seq_drift returns false after restoring ordered seq_code"
	)


func _test_in_place_cell_mutations(sc: Node, proj: Dictionary) -> void:
	var beat1: Dictionary = {"chapter_id": "ch_1", "coord": "a0_r0_c0", "beat_uid": "b_1"}
	var cell: Dictionary = sc.call(&"_get_cell_in_project", proj, beat1)
	cell["seq_code"] = "0102"
	cell["custom_title"] = "Mutated Platform"
	cell["notes"] = "Mutated note body"

	var chapters: Array = proj["chapters"]
	var ch1: Dictionary = chapters[0]
	var mat: Dictionary = ch1["matrix"]
	var cells: Dictionary = mat["cells"]
	var stored: Dictionary = cells["a0_r0_c0"]
	_check(
		str(stored.get("seq_code", "")) == "0102"
		and str(stored.get("custom_title", "")) == "Mutated Platform"
		and str(stored.get("notes", "")) == "Mutated note body",
		"Mutating cell from _get_cell_in_project updates seq_code, custom_title, and notes in place"
	)
	stored["seq_code"] = "0100"
	stored["custom_title"] = "Opening Platform"
	stored["notes"] = ""


func _test_commit_flows_with_datastore(sc: Node, proj: Dictionary) -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available for ScreenplayTab commit flow checks")
	if ds == null:
		return
	var prev_pid: String = str(ds.get(&"active_project_id"))
	var tmp_pid: String = "test_screenplay_lookup_commit"
	ds.call(&"save_project", tmp_pid, proj)
	ds.set(&"active_project_id", tmp_pid)

	var beat1: Dictionary = {
		"chapter_id": "ch_1",
		"coord": "a0_r0_c0",
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Opening Platform",
		"notes": ""
	}
	sc.set(&"_project", proj)
	sc.set(&"_current_beat", beat1)
	sc.set(&"_loading_ui", false)

	var seq_edit: LineEdit = sc.get(&"_seq_edit") as LineEdit
	var title_edit: LineEdit = sc.get(&"_title_edit") as LineEdit
	_check(seq_edit != null and title_edit != null, "ScreenplayTab _seq_edit and _title_edit exist")
	if seq_edit != null and title_edit != null:
		seq_edit.text = "0110"
		sc.set(&"_dirty_seq", true)
		var dup_saved: bool = bool(sc.call(&"_commit_seq_edit"))
		_check(
			not dup_saved and seq_edit.text == "0100",
			"_commit_seq_edit rejects duplicate SEQ 0110 and restores 0100"
		)

		seq_edit.text = "0150"
		sc.set(&"_dirty_seq", true)
		var drift_saved: bool = bool(sc.call(&"_commit_seq_edit"))
		var ch1: Dictionary = sc.call(&"_get_chapter_for_beat", proj, beat1)
		var cell1: Dictionary = sc.call(&"_get_cell_in_project", proj, beat1)
		_check(
			drift_saved and str(cell1.get("seq_code", "")) == "0150"
			and ScreenplayModelCls.detect_seq_drift(ch1),
			"_commit_seq_edit persists seq_code in _project and detects SEQ drift"
		)

		title_edit.text = "Flooded Platform"
		sc.set(&"_dirty_title", true)
		var title_saved: bool = bool(sc.call(&"_commit_title_edit"))
		_check(
			title_saved and str(cell1.get("custom_title", "")) == "Flooded Platform",
			"_commit_title_edit persists custom_title in _project"
		)

		sc.set(&"_ai_draft_active", true)
		sc.set(&"_ai_draft_mode", "replace")
		sc.set(&"_ai_draft_key", "ch_1::b_1")
		sc.set(&"_ai_draft_seq", "0150")
		sc.set(&"_ai_draft_beat", beat1)
		sc.set(&"_ai_draft_prefix", "")
		sc.set(&"_ai_draft_buffer", "")
		var draft_text: String = "INT. METRO PLATFORM - NIGHT\n\nWater rises along the rails."
		sc.call(&"_on_generation_finished", draft_text)
		var bs_after: Dictionary = sc.call(&"_get_beat_scripts_dict")
		_check(
			str(bs_after.get("ch_1::b_1", "")) == draft_text
			and str(cell1.get("notes", "")).is_empty(),
			"_on_generation_finished persists AI draft text to beat_scripts without altering draft_cell['notes']"
		)

	ds.call(&"delete_project", tmp_pid)
	ds.set(&"active_project_id", prev_pid)
