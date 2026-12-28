## Headless test suite for deferred dirty-safe split tab sync and split-aware Ctrl+Tab cycling.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _data_store: Node = null
var _events: Node = null
var _started: bool = false


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run_suite_async()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


func _make_ctrl_tab_event(shift_pressed: bool) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.pressed = true
	ev.ctrl_pressed = true
	ev.shift_pressed = shift_pressed
	ev.keycode = KEY_TAB
	ev.physical_keycode = KEY_TAB
	return ev


func _run_suite_async() -> void:
	print("=== Deferred Tab Sync & Split Cycling Test Suite ===")
	_check(_events != null and _data_store != null, "Autoloads Events and DataStore present")
	if _events == null or _data_store == null:
		quit(1)
		return

	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_split: bool = bool(_data_store.get(&"split_view_enabled"))
	var prev_ratio: float = float(_data_store.get(&"split_view_ratio"))
	var prev_lang: String = str(_data_store.get(&"language"))

	_data_store.call(&"set_split_view_enabled", false)
	_data_store.call(&"set_split_view_ratio", 0.52)

	var created_v: Variant = _data_store.call(
		&"create_project", "_DeferredSyncTestProj", 3, 3, 4, "Premise"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	_check(not pid.is_empty(), "Created temporary test project")

	var chs: Array = proj.get("chapters", []) as Array
	var ch1: Dictionary = chs[0] as Dictionary
	var ch1_id: String = str(ch1.get("id", "ch_1"))
	ch1["story_text"] = "Initial saved treatment."
	ch1["beat_bank"] = [
		{"uid": "bank_test_1", "beat_ids": [5], "synopsis": "Bank card 1", "notes": "", "locked": false}
	]
	var mat1: Dictionary = ch1["matrix"] as Dictionary
	var cells1: Dictionary = mat1["cells"] as Dictionary
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_sync_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "synopsis": "Intro", "notes": "N1", "locked": false
	}
	cells1["a1_r0_c0"] = {
		"beat_uid": "b_sync_2", "seq_code": "0110", "custom_title": "Midpoint",
		"beat_ids": [15], "synopsis": "Turn", "notes": "N2", "locked": false
	}
	var scr: Dictionary = proj["script"] as Dictionary
	var bs: Dictionary = scr["beat_scripts"] as Dictionary
	bs["%s::b_sync_1" % ch1_id] = "INT. HALL - DAY\n\nOpening line."
	bs["%s::b_sync_2" % ch1_id] = "INT. VAULT - NIGHT\n\nMidpoint line."
	_data_store.call(&"save_project", pid, proj, "Seed deferred sync test", "test")
	_data_store.call(&"set_active_project", pid)

	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	await process_frame

	main_ui.call(&"set_split_mode", true, true)
	await process_frame

	var tc: TabContainer = main_ui.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	var studio_tab: Control = main_ui.call(&"get_workspace_tab", 2) as Control
	var script_tab: Control = main_ui.call(&"get_workspace_tab", 3) as Control
	var script_edit: CodeEdit = script_tab.get(&"_script_edit") as CodeEdit
	var seq_edit: LineEdit = script_tab.get(&"_seq_edit") as LineEdit
	var title_edit: LineEdit = script_tab.get(&"_title_edit") as LineEdit
	var story_output: TextEdit = studio_tab.get(&"_story_output") as TextEdit

	# --- AC 1 & 2: Deferred/incremental reload preserves controls, _collapsed_acts, _story_dirty ---
	var cells_map: Dictionary = studio_tab.get(&"_cells_by_coord") as Dictionary
	var bank_map: Dictionary = studio_tab.get(&"_bank_cards_by_uid") as Dictionary
	var cell_before: Control = cells_map.get("a0_r0_c0") as Control
	var bank_before: Control = bank_map.get("bank_test_1") as Control
	_check(cell_before != null and bank_before != null, "Matrix cell and bank card exist in BeatStudioTab")

	# Collapse Act 2 (index 2) and add unsaved Stage 3 treatment text in BeatStudioTab
	var collapsed: Dictionary = studio_tab.get(&"_collapsed_acts") as Dictionary
	collapsed[2] = true
	story_output.text = "UNSAVED STAGE 3 TREATMENT EDIT"
	studio_tab.set(&"_story_text", "UNSAVED STAGE 3 TREATMENT EDIT")
	studio_tab.set(&"_story_dirty", true)

	# Simulate dirty ScreenplayTab edit committing on focus_exited while clicking a BeatStudioTab cell
	script_edit.text = "INT. HALL - DAY\n\nUpdated dialogue on focus exit."
	script_tab.set(&"_dirty_script", true)
	script_edit.focus_exited.emit()

	# Synchronously mid-click: matrix cell and bank card must NOT be freed or queued for deletion!
	_check(
		is_instance_valid(cell_before) and not cell_before.is_queued_for_deletion(),
		"Matrix cell is NOT freed synchronously on ScreenplayTab focus_exited"
	)
	_check(
		is_instance_valid(bank_before) and not bank_before.is_queued_for_deletion(),
		"Bank card is NOT freed synchronously on ScreenplayTab focus_exited"
	)
	# Clicking the matrix cell's Open in Script button immediately on the first click succeeds
	var open_btn: Button = cell_before.get(&"_script_btn") as Button
	_check(open_btn != null and is_instance_valid(open_btn), "Clicked control remains valid mid-click")
	if open_btn != null:
		open_btn.pressed.emit()
		_check(
			seq_edit.text == "0100",
			"First click on BeatStudioTab control succeeds after ScreenplayTab focus_exited"
		)

	# Let deferred reload flush on idle
	await process_frame
	var cells_after_script: Dictionary = studio_tab.get(&"_cells_by_coord") as Dictionary
	var bank_after_script: Dictionary = studio_tab.get(&"_bank_cards_by_uid") as Dictionary
	_check(
		cells_after_script.get("a0_r0_c0") == cell_before,
		"Script-only save skips matrix rebuild (exact same BeatMatrixCell instance)"
	)
	_check(
		bank_after_script.get("bank_test_1") == bank_before,
		"Script-only save skips bank rebuild (exact same BeatBankCard instance)"
	)
	_check(
		bool((studio_tab.get(&"_collapsed_acts") as Dictionary).get(2, false)) == true,
		"_collapsed_acts preserved after ScreenplayTab script save"
	)
	_check(
		bool(studio_tab.get(&"_story_dirty")) == true
		and story_output.text == "UNSAVED STAGE 3 TREATMENT EDIT",
		"Unsaved Stage 3 treatment text preserved after ScreenplayTab script save"
	)

	# Now save a seq_code and custom_title from ScreenplayTab and verify in-place cell refresh
	seq_edit.text = "0105"
	script_tab.set(&"_dirty_seq", true)
	seq_edit.focus_exited.emit()
	title_edit.text = "Opening Renamed"
	script_tab.set(&"_dirty_title", true)
	title_edit.focus_exited.emit()
	await process_frame

	var cells_after_meta: Dictionary = studio_tab.get(&"_cells_by_coord") as Dictionary
	var bank_after_meta: Dictionary = studio_tab.get(&"_bank_cards_by_uid") as Dictionary
	_check(
		cells_after_meta.get("a0_r0_c0") == cell_before,
		"ScreenplayTab SEQ/title save updates cell in-place via _refresh_matrix_cell (no grid rebuild)"
	)
	_check(
		bank_after_meta.get("bank_test_1") == bank_before,
		"ScreenplayTab SEQ/title save does not rebuild bank cards"
	)
	var studio_proj: Dictionary = studio_tab.get(&"_project") as Dictionary
	var studio_ch1: Dictionary = (studio_proj["chapters"] as Array)[0] as Dictionary
	var studio_cell: Dictionary = ((studio_ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary
	_check(
		str(studio_cell.get("seq_code", "")) == "0105"
		and str(studio_cell.get("custom_title", "")) == "Opening Renamed",
		"BeatStudioTab synced updated SEQ '0105' and title 'Opening Renamed'"
	)
	_check(
		bool((studio_tab.get(&"_collapsed_acts") as Dictionary).get(2, false)) == true
		and bool(studio_tab.get(&"_story_dirty")) == true
		and story_output.text == "UNSAVED STAGE 3 TREATMENT EDIT",
		"_collapsed_acts and unsaved Stage 3 treatment text survive ScreenplayTab SEQ/title saves"
	)

	# --- AC 3: ScreenplayTab preserves dirty fields, caret position, and local undo state ---
	script_edit.text = "LINE 0\nLINE 1\nLINE 2"
	script_edit.clear_undo_history()
	script_edit.set_caret_line(2)
	script_edit.set_caret_column(6)
	script_edit.insert_text_at_caret(" UNSAVED")
	script_tab.set(&"_dirty_script", true)
	var caret_line_before: int = script_edit.get_caret_line()
	var caret_col_before: int = script_edit.get_caret_column()

	seq_edit.text = "0199"
	script_tab.set(&"_dirty_seq", true)
	title_edit.text = "Unsaved Script Title"
	script_tab.set(&"_dirty_title", true)

	# Edit and save a beat in BeatStudioTab
	studio_tab.call(&"_on_cell_inline_edited", "a1_r0_c0", "Midpoint Revised", "New turn")
	await process_frame

	_check(
		script_edit.text == "LINE 0\nLINE 1\nLINE 2 UNSAVED"
		and bool(script_tab.get(&"_dirty_script")) == true,
		"ScreenplayTab preserves dirty _script_edit text across BeatStudioTab save"
	)
	_check(
		seq_edit.text == "0199" and bool(script_tab.get(&"_dirty_seq")) == true,
		"ScreenplayTab preserves dirty _seq_edit text across BeatStudioTab save"
	)
	_check(
		title_edit.text == "Unsaved Script Title" and bool(script_tab.get(&"_dirty_title")) == true,
		"ScreenplayTab preserves dirty _title_edit text across BeatStudioTab save"
	)
	_check(
		script_edit.get_caret_line() == caret_line_before
		and script_edit.get_caret_column() == caret_col_before,
		"ScreenplayTab preserves _script_edit caret position (%d:%d)" % [caret_line_before, caret_col_before]
	)
	script_edit.undo()
	_check(
		script_edit.text == "LINE 0\nLINE 1\nLINE 2",
		"ScreenplayTab preserves CodeEdit local undo stack across BeatStudioTab save"
	)

	# --- Req 5: DataStore.save_project pane-owned merge prevents lost updates ---
	# 1) Save newer beat_scripts from screenplay, then save stale _project from beat_studio
	var fresh_for_script: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var stale_for_studio: Dictionary = fresh_for_script.duplicate(true)
	((fresh_for_script["script"] as Dictionary)["beat_scripts"] as Dictionary)["%s::b_sync_1" % ch1_id] = "NEWER SCRIPT BODY"
	_data_store.call(&"save_project", pid, {"script": fresh_for_script["script"]}, "Script save", "screenplay")

	((stale_for_studio["chapters"] as Array)[0] as Dictionary)["story_text"] = "NEWER TREATMENT TEXT"
	_data_store.call(&"save_project", pid, stale_for_studio, "Studio save", "beat_studio")

	var after_studio_save: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var saved_bs: Dictionary = (after_studio_save["script"] as Dictionary)["beat_scripts"] as Dictionary
	var saved_ch1: Dictionary = (after_studio_save["chapters"] as Array)[0] as Dictionary
	_check(
		str(saved_bs.get("%s::b_sync_1" % ch1_id, "")) == "NEWER SCRIPT BODY",
		"BeatStudioTab save does not overwrite newer beat_scripts"
	)
	_check(
		str(saved_ch1.get("story_text", "")) == "NEWER TREATMENT TEXT",
		"BeatStudioTab save persists its own story_text"
	)

	# 2) Save full payload from screenplay with stale story_text; newer story_text must survive
	((fresh_for_script["chapters"] as Array)[0] as Dictionary)["story_text"] = "STALE TREATMENT TEXT"
	_data_store.call(&"save_project", pid, fresh_for_script, "Screenplay full save", "screenplay")
	var after_script_full: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var saved_ch1_after: Dictionary = (after_script_full["chapters"] as Array)[0] as Dictionary
	_check(
		str(saved_ch1_after.get("story_text", "")) == "NEWER TREATMENT TEXT",
		"ScreenplayTab full save does not overwrite newer BeatStudioTab story_text"
	)

	# --- AC 4 & 5: Split-mode Ctrl+Tab and Ctrl+Shift+Tab cycling across all 10 tabs ---
	main_ui.call(&"select_tab", 2) # Start at TAB_BEAT_STUDIO (2)
	var forward_visited: Array[int] = []
	for _i: int in range(10):
		main_ui.call(&"_unhandled_key_input", _make_ctrl_tab_event(false))
		var is_script_focused: bool = bool(main_ui.get(&"_split_script_focused"))
		forward_visited.append(3 if is_script_focused else tc.current_tab)
	_check(
		forward_visited == [3, 4, 5, 6, 7, 8, 9, 0, 1, 2],
		"Ctrl+Tab in split mode visits all tabs [3,4,5,6,7,8,9,0,1,2] (got %s)" % str(forward_visited)
	)

	main_ui.call(&"select_tab", 4) # Start at TAB_REF_BOARD (4)
	var backward_visited: Array[int] = []
	for _i: int in range(10):
		main_ui.call(&"_unhandled_key_input", _make_ctrl_tab_event(true))
		var is_script_focused: bool = bool(main_ui.get(&"_split_script_focused"))
		backward_visited.append(3 if is_script_focused else tc.current_tab)
	_check(
		backward_visited == [3, 2, 1, 0, 9, 8, 7, 6, 5, 4],
		"Ctrl+Shift+Tab in split mode visits all tabs [3,2,1,0,9,8,7,6,5,4] (got %s)" % str(backward_visited)
	)

	# Non-split mode Ctrl+Tab / Ctrl+Shift+Tab regression check
	main_ui.call(&"set_split_mode", false, true)
	main_ui.call(&"select_tab", 2)
	main_ui.call(&"_unhandled_key_input", _make_ctrl_tab_event(false))
	_check(tc.current_tab == 3, "Non-split Ctrl+Tab advances from tab 2 to tab 3")
	main_ui.call(&"_unhandled_key_input", _make_ctrl_tab_event(true))
	_check(tc.current_tab == 2, "Non-split Ctrl+Shift+Tab returns from tab 3 to tab 2")

	# Cleanup
	root.remove_child(main_ui)
	main_ui.queue_free()
	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_language", prev_lang)
	_data_store.call(&"set_split_view_enabled", prev_split)
	_data_store.call(&"set_split_view_ratio", prev_ratio)
	_data_store.call(&"set_active_project", prev_active)

	print("=== Deferred Tab Sync Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
