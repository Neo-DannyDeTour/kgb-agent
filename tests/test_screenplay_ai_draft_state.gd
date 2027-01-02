## Headless regression tests for ScreenplayTab AI draft rollback and dirty-flag isolation.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== ScreenplayTab AI Draft Rollback & Dirty Flag Regression Suite ===")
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
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available")
	if ds == null:
		return

	var sc: Node = (sc_res as PackedScene).instantiate()
	root.add_child(sc)

	var prev_pid: String = str(ds.get(&"active_project_id"))
	var tmp_pid: String = "test_screenplay_ai_draft_state"
	var proj: Dictionary = _build_fixture_project(tmp_pid)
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
	var beat2: Dictionary = {
		"chapter_id": "ch_1",
		"coord": "a0_r0_c1",
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Rusted Hatch",
		"notes": ""
	}

	sc.set(&"_project", proj)
	sc.set(&"_current_beat", beat1.duplicate(true))
	sc.set(&"_loading_ui", false)

	_test_append_cancel_rollback(sc, beat1)
	_test_append_error_rollback(sc, beat1)
	_test_replace_verbatim_rollback(sc, beat1)
	_test_early_abort_preserves_undo(sc, beat1)
	_test_switched_beat_abort_isolation(sc, beat1, beat2)
	_test_background_finish_preserves_dirty_and_diagnostics(sc, proj, beat1, beat2)
	_test_active_beat_finish_clears_dirty(sc, proj, beat1)

	root.remove_child(sc)
	sc.free()
	ds.call(&"delete_project", tmp_pid)
	ds.set(&"active_project_id", prev_pid)


func _build_fixture_project(pid: String) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		pid,
		"AI Draft State Regression Project",
		"Chapter 1 - Metro",
		3, 3, 4,
		"Verify AI draft rollback and dirty-flag isolation."
	)
	var chs: Array = proj["chapters"]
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
	return ProjectSchemaCls.normalize_project(proj)


func _begin_draft_state(
	sc: Node, mode: String, beat: Dictionary, orig_text: String
) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	sc.set(&"_current_beat", beat.duplicate(true))
	sc.set(&"_loading_ui", true)
	edit.text = orig_text
	sc.set(&"_loading_ui", false)
	sc.set(&"_dirty_script", false)
	sc.set(&"_ai_draft_active", true)
	sc.set(&"_ai_repair_active", false)
	sc.set(&"_ai_draft_mode", mode)
	sc.set(&"_ai_draft_key", str(sc.call(&"_get_beat_key", beat)))
	sc.set(&"_ai_draft_seq", str(beat.get("seq_code", "")))
	sc.set(&"_ai_draft_beat", beat.duplicate(true))
	sc.set(&"_ai_draft_original_text", orig_text)
	sc.set(&"_ai_draft_prefix", orig_text.strip_edges())
	sc.set(&"_ai_draft_buffer", "")
	sc.set(&"_ai_pending_tokens", "")
	sc.set(&"_ai_editor_initialized", false)


func _test_append_cancel_rollback(sc: Node, beat1: Dictionary) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var timer: Timer = sc.get(&"_ai_flush_timer") as Timer
	var orig: String = "  INT. METRO PLATFORM - NIGHT\n\nExisting opening.\n\n"
	_begin_draft_state(sc, "append", beat1, orig)

	sc.call(&"_on_token_received", "NORA\nKeep moving.")
	sc.call(&"_flush_pending_ai_tokens")
	var mid_text: String = edit.text
	var mid_dirty: bool = bool(sc.get(&"_dirty_script"))
	sc.call(&"_on_token_received", " Unflushed pending tail.")
	sc.call(&"_on_ai_draft_pressed")

	_check(
		mid_text.contains("NORA\nKeep moving.") and mid_dirty,
		"Append stream updates editor and marks _dirty_script mid-stream"
	)
	_check(
		edit.text == orig
		and not bool(sc.get(&"_dirty_script"))
		and not bool(sc.get(&"_ai_draft_active"))
		and not bool(sc.get(&"_ai_editor_initialized"))
		and str(sc.get(&"_ai_pending_tokens")).is_empty()
		and str(sc.get(&"_ai_draft_buffer")).is_empty()
		and (timer == null or timer.is_stopped()),
		"Append cancel restores exact original text, clears _dirty_script, and drops pending tokens"
	)


func _test_append_error_rollback(sc: Node, beat1: Dictionary) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var timer: Timer = sc.get(&"_ai_flush_timer") as Timer
	var orig: String = "INT. METRO PLATFORM - NIGHT\n\nExisting opening.  \n"
	_begin_draft_state(sc, "append", beat1, orig)

	sc.call(&"_on_token_received", "Partial error stream.")
	sc.call(&"_flush_pending_ai_tokens")
	sc.call(&"_on_token_received", " Unflushed error tail.")
	sc.call(&"_on_generation_error", "timeout")

	_check(
		edit.text == orig
		and not bool(sc.get(&"_dirty_script"))
		and not bool(sc.get(&"_ai_draft_active"))
		and not bool(sc.get(&"_ai_editor_initialized"))
		and str(sc.get(&"_ai_pending_tokens")).is_empty()
		and str(sc.get(&"_ai_draft_buffer")).is_empty()
		and (timer == null or timer.is_stopped()),
		"Append error restores exact original text, clears _dirty_script, and drops pending tokens"
	)


func _test_replace_verbatim_rollback(sc: Node, beat1: Dictionary) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var orig: String = "\n  INT. METRO PLATFORM - NIGHT\n\nPreserve whitespace.  \n\n"
	_begin_draft_state(sc, "replace", beat1, orig)

	sc.call(&"_on_token_received", "INT. SPILLWAY - DAWN\n")
	sc.call(&"_flush_pending_ai_tokens")
	sc.call(&"_on_token_received", "Pending tail.")
	sc.call(&"_on_ai_draft_pressed")
	_check(
		edit.text == orig and not bool(sc.get(&"_dirty_script")),
		"Replace cancel restores verbatim original text including surrounding whitespace"
	)

	_begin_draft_state(sc, "replace", beat1, orig)
	sc.call(&"_on_token_received", "INT. SPILLWAY - DAWN\n")
	sc.call(&"_flush_pending_ai_tokens")
	sc.call(&"_on_generation_error", "provider error")
	_check(
		edit.text == orig and not bool(sc.get(&"_dirty_script")),
		"Replace error restores verbatim original text including surrounding whitespace"
	)


func _test_early_abort_preserves_undo(sc: Node, beat1: Dictionary) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	sc.set(&"_current_beat", beat1.duplicate(true))
	sc.set(&"_loading_ui", true)
	edit.text = "INT. METRO PLATFORM - NIGHT\n"
	edit.clear_undo_history()
	edit.set_caret_line(1)
	edit.set_caret_column(0)
	edit.insert_text_at_caret("Typed line.")
	sc.set(&"_loading_ui", false)
	var before_text: String = edit.text
	var had_undo: bool = edit.has_undo()

	sc.set(&"_ai_draft_active", true)
	sc.set(&"_ai_draft_mode", "append")
	sc.set(&"_ai_draft_key", "ch_1::b_1")
	sc.set(&"_ai_draft_beat", beat1.duplicate(true))
	sc.set(&"_ai_draft_original_text", before_text)
	sc.set(&"_ai_draft_prefix", before_text.strip_edges())
	sc.set(&"_ai_draft_buffer", "")
	sc.set(&"_ai_pending_tokens", "")
	sc.set(&"_ai_editor_initialized", false)
	sc.call(&"_on_token_received", "Buffered but unflushed token.")
	sc.call(&"_on_ai_draft_pressed")

	_check(
		had_undo and edit.has_undo() and edit.text == before_text
		and str(sc.get(&"_ai_pending_tokens")).is_empty(),
		"Cancelling before tokens touch editor skips text overwrite and preserves undo history"
	)

	sc.set(&"_ai_draft_active", true)
	sc.set(&"_ai_draft_mode", "replace")
	sc.set(&"_ai_draft_key", "ch_1::b_1")
	sc.set(&"_ai_draft_beat", beat1.duplicate(true))
	sc.set(&"_ai_draft_original_text", before_text)
	sc.set(&"_ai_draft_prefix", before_text.strip_edges())
	sc.set(&"_ai_draft_buffer", "")
	sc.set(&"_ai_pending_tokens", "")
	sc.set(&"_ai_editor_initialized", false)
	sc.call(&"_on_token_received", "Buffered error token.")
	sc.call(&"_on_generation_error", "early failure")

	_check(
		edit.has_undo() and edit.text == before_text
		and str(sc.get(&"_ai_pending_tokens")).is_empty(),
		"Error before tokens touch editor skips text overwrite and preserves undo history"
	)


func _test_switched_beat_abort_isolation(
	sc: Node, beat1: Dictionary, beat2: Dictionary
) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var beat2_text: String = "INT. RUSTED HATCH - NIGHT\n\nManual unsaved edit on beat 2."

	_begin_draft_state(sc, "append", beat1, "INT. METRO PLATFORM - NIGHT\n\nOriginal beat 1.")
	sc.call(&"_on_token_received", "Streamed on beat 1.")
	sc.call(&"_flush_pending_ai_tokens")
	sc.set(&"_current_beat", beat2.duplicate(true))
	sc.set(&"_loading_ui", true)
	edit.text = beat2_text
	sc.set(&"_loading_ui", false)
	sc.set(&"_dirty_script", true)
	sc.call(&"_on_ai_draft_pressed")

	_check(
		edit.text == beat2_text and bool(sc.get(&"_dirty_script")),
		"Cancelling after switching beats leaves new beat text and _dirty_script untouched"
	)

	_begin_draft_state(sc, "replace", beat1, "INT. METRO PLATFORM - NIGHT\n\nOriginal beat 1.")
	sc.call(&"_on_token_received", "Streamed on beat 1.")
	sc.call(&"_flush_pending_ai_tokens")
	sc.set(&"_current_beat", beat2.duplicate(true))
	sc.set(&"_loading_ui", true)
	edit.text = beat2_text
	sc.set(&"_loading_ui", false)
	sc.set(&"_dirty_script", true)
	sc.call(&"_on_generation_error", "background failure")

	_check(
		edit.text == beat2_text and bool(sc.get(&"_dirty_script")),
		"Error after switching beats leaves new beat text and _dirty_script untouched"
	)


func _test_background_finish_preserves_dirty_and_diagnostics(
	sc: Node, proj: Dictionary, beat1: Dictionary, beat2: Dictionary
) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var diag: Node = sc.get(&"_diag_panel") as Node
	var beat2_text: String = "INT. RUSTED HATCH - NIGHT\n\nNora pries the lock open."

	sc.set(&"_current_beat", beat2.duplicate(true))
	sc.set(&"_loading_ui", true)
	edit.text = beat2_text
	sc.set(&"_loading_ui", false)
	sc.set(&"_dirty_script", true)
	sc.call(&"_run_fountain_diagnostics", beat2_text)
	var before_report: Dictionary = (diag.call(&"get_last_report") as Dictionary).duplicate(true)

	sc.set(&"_ai_draft_active", true)
	sc.set(&"_ai_repair_active", false)
	sc.set(&"_ai_draft_mode", "replace")
	sc.set(&"_ai_draft_key", "ch_1::b_1")
	sc.set(&"_ai_draft_seq", "0100")
	sc.set(&"_ai_draft_beat", beat1.duplicate(true))
	sc.set(&"_ai_draft_original_text", "")
	sc.set(&"_ai_draft_prefix", "")
	sc.set(&"_ai_draft_buffer", "")
	sc.set(&"_ai_pending_tokens", "")
	sc.set(&"_ai_editor_initialized", false)

	var bg_draft: String = "```fountain\nmissing slugline line\n```"
	sc.call(&"_on_generation_finished", bg_draft)

	var after_report: Dictionary = diag.call(&"get_last_report") as Dictionary
	var cell1: Dictionary = sc.call(&"_get_cell_in_project", proj, beat1)
	var beat_scripts: Dictionary = sc.call(&"_get_beat_scripts_dict")

	_check(
		bool(sc.get(&"_dirty_script")) and edit.text == beat2_text,
		"Background draft completion preserves _dirty_script and unsaved text on active beat"
	)
	_check(
		str(cell1.get("notes", "")).is_empty()
		and str(beat_scripts.get("ch_1::b_1", "")) == bg_draft,
		"Background draft completion persists finished draft to beat_scripts without altering cell notes"
	)
	_check(
		bool(after_report.get("has_errors", false)) == bool(before_report.get("has_errors", false))
		and bool(after_report.get("has_warnings", false))
		== bool(before_report.get("has_warnings", false)),
		"Background draft completion does not overwrite Fountain diagnostics for active beat"
	)


func _test_active_beat_finish_clears_dirty(
	sc: Node, proj: Dictionary, beat1: Dictionary
) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var orig: String = "INT. METRO PLATFORM - NIGHT\n\nWater drips."
	_begin_draft_state(sc, "append", beat1, orig)
	sc.call(&"_on_token_received", "NORA\nWe leave now.")
	sc.call(&"_flush_pending_ai_tokens")
	sc.call(&"_on_generation_finished", "NORA\nWe leave now.")

	var want: String = orig + "\n\nNORA\nWe leave now."
	var cell1: Dictionary = sc.call(&"_get_cell_in_project", proj, beat1)
	var beat_scripts: Dictionary = sc.call(&"_get_beat_scripts_dict")
	_check(
		edit.text == want
		and not bool(sc.get(&"_dirty_script"))
		and str(beat_scripts.get("ch_1::b_1", "")) == want
		and str(cell1.get("notes", "")).is_empty(),
		"Active beat Append completion updates editor, clears _dirty_script, and saves to beat_scripts without altering cell notes"
	)
