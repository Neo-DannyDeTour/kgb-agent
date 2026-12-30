## Headless regression tests for ScreenplayTab in-editor find bar, focus handoff, Escape, & undo.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const FountainSmartFormatCls = preload("res://scripts/ui/fountain_smart_format.gd")
const EditorFindHelperCls = preload("res://scripts/ui/editor_find_helper.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== ScreenplayTab Find Bar, Focus Handoff, Escape & Undo Regression Suite ===")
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


func _make_key_event(
	keycode: Key,
	shift_held: bool = false,
	ctrl_held: bool = false,
	alt_held: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	ev.echo = false
	ev.shift_pressed = shift_held
	ev.ctrl_pressed = ctrl_held
	ev.alt_pressed = alt_held
	return ev


func _run_all_tests() -> void:
	root.size = Vector2i(1440, 860)
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	_check(sc_res is PackedScene, "screenplay_tab.tscn loads as PackedScene")
	if not (sc_res is PackedScene):
		return
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available")
	if ds == null:
		return

	var prev_pid: String = str(ds.get(&"active_project_id"))
	var tmp_pid: String = "test_screenplay_find_bar_and_undo"
	var proj: Dictionary = _build_fixture_project(tmp_pid)
	ds.call(&"save_project", tmp_pid, proj)
	ds.set(&"active_project_id", tmp_pid)

	var sc: Control = (sc_res as PackedScene).instantiate() as Control
	root.add_child(sc)

	_test_find_bar_collapsed_outline_and_stepping(sc)
	_test_navigator_enter_focus_handoff(sc)
	_test_format_toolbar_focus_return(sc)
	_test_layered_escape_priority(sc)
	_test_code_edit_undo_format_and_auto_uppercase(sc)
	_test_code_edit_undo_find_replace_and_replace_all(sc)

	root.remove_child(sc)
	sc.free()
	ds.call(&"delete_project", tmp_pid)
	ds.set(&"active_project_id", prev_pid)


func _build_fixture_project(pid: String) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		pid,
		"Find Bar & Undo Regression Project",
		"Chapter 1 - Station",
		3, 3, 4,
		"Verify in-editor find bar, keyboard focus handoff, Escape priority, and undo."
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
	proj["script"] = {
		"beat_scripts": {
			"ch_1::b_1": "INT. PLATFORM - NIGHT\n\nNora checks the signal lamp.\nSignal fades.",
			"ch_1::b_2": "EXT. HATCH - NIGHT\n\nRust groans under Nora's hand."
		}
	}
	return ProjectSchemaCls.normalize_project(proj)


func _test_find_bar_collapsed_outline_and_stepping(sc: Control) -> void:
	var outline_btn: Button = sc.get(&"_outline_toggle_btn") as Button
	var outline_panel: PanelContainer = sc.get(&"_outline_panel") as PanelContainer
	var find_bar: PanelContainer = sc.get(&"_editor_find_bar") as PanelContainer
	var query_edit: LineEdit = sc.get(&"_find_query_edit") as LineEdit
	var count_lbl: Label = sc.get(&"_find_match_count_lbl") as Label
	var case_btn: Button = sc.get(&"_find_case_btn") as Button
	var search_edit: LineEdit = sc.get(&"_search_edit") as LineEdit
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit

	outline_btn.button_pressed = false
	_check(not outline_panel.visible, "OutlinePanel collapses for distraction-free editing")

	edit.grab_focus()
	edit.select(2, 16, 2, 22)
	var opened: bool = bool(sc.call(&"handle_shortcut_action", &"find"))
	_check(
		opened and find_bar.visible and not outline_panel.visible and query_edit.has_focus(),
		"Ctrl+F with collapsed OutlinePanel opens & focuses EditorFindBar without reopening outline"
	)
	_check(
		query_edit.text == "signal" and count_lbl.text == "1 / 2",
		"Ctrl+F pre-fills selected text and counts case-insensitive matches (1 / 2)"
	)
	_check(
		edit.get_selected_text().to_lower() == "signal" and edit.get_caret_line() == 2,
		"EditorFindBar selects first match in ScriptEdit"
	)
	var direct_matches: Array[Dictionary] = EditorFindHelperCls.find_all_matches(
		edit, "signal", false
	)
	_check(
		direct_matches.size() == 2
		and EditorFindHelperCls.find_nearest_match_index(direct_matches, 2, 0) == 0,
		"EditorFindHelper.find_all_matches and find_nearest_match_index locate both matches"
	)

	sc.call(&"_on_find_query_gui_input", _make_key_event(KEY_ENTER))
	_check(
		count_lbl.text == "2 / 2" and edit.get_caret_line() == 3,
		"Enter in FindQueryEdit steps forward to second match"
	)

	sc.call(&"_on_find_query_gui_input", _make_key_event(KEY_ENTER, true))
	_check(
		count_lbl.text == "1 / 2" and edit.get_caret_line() == 2,
		"Shift+Enter in FindQueryEdit steps backward to first match"
	)

	case_btn.button_pressed = true
	_check(
		count_lbl.text == "1 / 1",
		"Match case toggle narrows matches to exact case (1 / 1)"
	)
	case_btn.button_pressed = false

	sc.call(&"_on_find_query_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not find_bar.visible and edit.has_focus() and edit.get_caret_line() == 2,
		"Escape closes EditorFindBar and returns focus to ScriptEdit at current match"
	)

	var nav_focused: bool = bool(sc.call(&"handle_shortcut_action", &"find_navigator"))
	_check(
		nav_focused and outline_panel.visible and search_edit.has_focus(),
		"Secondary find_navigator shortcut expands OutlinePanel and focuses SearchEdit"
	)

	var beat_list: ItemList = sc.get(&"_beat_list") as ItemList
	beat_list.grab_focus()
	var outline_find: bool = bool(sc.call(&"handle_shortcut_action", &"find"))
	_check(
		outline_find and search_edit.has_focus() and not find_bar.visible,
		"Ctrl+F while focus is inside OutlinePanel focuses navigator SearchEdit"
	)


func _test_navigator_enter_focus_handoff(sc: Control) -> void:
	var search_edit: LineEdit = sc.get(&"_search_edit") as LineEdit
	var search_timer: Timer = sc.get(&"_search_debounce_timer") as Timer
	var beat_list: ItemList = sc.get(&"_beat_list") as ItemList
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var tp_title_edit: LineEdit = sc.get(&"_inline_tp_title_edit") as LineEdit

	search_edit.grab_focus()
	search_edit.text = "Hatch"
	search_edit.text_changed.emit("Hatch")
	_check(not search_timer.is_stopped(), "Typing in SearchEdit arms debounce timer")
	search_edit.text_submitted.emit("Hatch")
	var cur_beat: Dictionary = sc.get(&"_current_beat")
	_check(
		search_timer.is_stopped()
		and str(cur_beat.get("custom_title", "")) == "Rusted Hatch"
		and edit.has_focus(),
		"Enter in SearchEdit flushes debounce, selects first matching beat, and focuses ScriptEdit"
	)

	search_edit.text = ""
	search_edit.text_changed.emit("")
	search_edit.text_submitted.emit("")

	beat_list.grab_focus()
	beat_list.item_activated.emit(0)
	_check(
		bool(sc.get(&"_title_page_selected")) and tp_title_edit.has_focus(),
		"Enter on Title & Credits row in BeatList focuses inline title field"
	)

	beat_list.grab_focus()
	beat_list.item_activated.emit(1)
	_check(
		not bool(sc.get(&"_title_page_selected")) and edit.has_focus(),
		"Enter on a beat row in BeatList focuses ScriptEdit"
	)


func _test_format_toolbar_focus_return(sc: Control) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var btns: Array[Button] = [
		sc.get(&"_fmt_scene_btn") as Button,
		sc.get(&"_fmt_action_btn") as Button,
		sc.get(&"_fmt_char_btn") as Button,
		sc.get(&"_fmt_paren_btn") as Button,
		sc.get(&"_fmt_dialogue_btn") as Button,
		sc.get(&"_fmt_trans_btn") as Button,
		sc.get(&"_fmt_note_btn") as Button
	]
	edit.text = "hallway"
	var all_returned: bool = true
	for btn: Button in btns:
		edit.set_caret_line(0)
		edit.set_caret_column(edit.get_line(0).length())
		btn.grab_focus()
		btn.pressed.emit()
		if not edit.has_focus() or edit.get_caret_line() != 0:
			all_returned = false
	_check(
		all_returned,
		"Every FountainToolbar format button returns focus to ScriptEdit preserving caret line"
	)


func _test_layered_escape_priority(sc: Control) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var find_bar: PanelContainer = sc.get(&"_editor_find_bar") as PanelContainer

	edit.grab_focus()
	sc.call(&"handle_shortcut_action", &"find")
	sc.set(&"_ai_draft_active", true)
	edit.grab_focus()

	sc.call(&"_on_script_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not bool(sc.get(&"_ai_draft_active")) and find_bar.visible and edit.has_focus(),
		"Escape Layer 2: stops active AI draft first while keeping find bar open and ScriptEdit focused"
	)

	sc.call(&"_on_script_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not find_bar.visible and edit.has_focus(),
		"Escape Layer 3: closes open EditorFindBar and keeps focus in ScriptEdit"
	)

	sc.call(&"_on_script_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not edit.has_focus(),
		"Escape Layer 4: idle Escape exits ScriptEdit focus via TextEditFocusHelper"
	)


func _test_code_edit_undo_format_and_auto_uppercase(sc: Control) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	sc.set(&"_loading_ui", true)
	edit.text = ""
	edit.clear_undo_history()
	sc.set(&"_loading_ui", false)
	sc.set(&"_last_script_text", "")

	edit.grab_focus()
	edit.insert_text_at_caret("hello")
	sc.call(&"_on_script_text_changed")
	edit.insert_text_at_caret(" world")
	sc.call(&"_on_script_text_changed")

	sc.call(&"_apply_line_format", FountainSmartFormatCls.FMT_CHARACTER)
	var after_fmt: String = edit.text
	edit.undo()
	var after_fmt_undo: String = edit.text
	edit.undo()
	var after_prev_undo: String = edit.text
	_check(
		after_fmt == "HELLO WORLD" and after_fmt_undo == "hello world" and after_prev_undo == "hello",
		"Ctrl+Z after Fountain format reverts line in one step and preserves prior typing history"
	)

	sc.set(&"_loading_ui", true)
	edit.text = ""
	edit.clear_undo_history()
	sc.set(&"_loading_ui", false)
	sc.set(&"_last_script_text", "")
	edit.insert_text_at_caret("alley")
	sc.call(&"_on_script_text_changed")
	sc.call(&"_on_script_gui_input", _make_key_event(KEY_TAB))
	var after_tab: String = edit.text
	edit.undo()
	_check(
		after_tab != "alley" and edit.text == "alley",
		"Ctrl+Z after Tab format cycle restores pre-cycle text in one step"
	)

	sc.set(&"_loading_ui", true)
	edit.text = ""
	edit.clear_undo_history()
	sc.set(&"_loading_ui", false)
	sc.set(&"_last_script_text", "")
	edit.insert_text_at_caret("int")
	sc.call(&"_on_script_text_changed")
	edit.insert_text_at_caret(".")
	sc.call(&"_on_script_text_changed")
	var after_auto_up: String = edit.text
	edit.undo()
	sc.call(&"_on_script_text_changed")
	var after_up_undo: String = edit.text
	edit.undo()
	sc.call(&"_on_script_text_changed")
	var after_dot_undo: String = edit.text
	_check(
		after_auto_up == "INT." and after_up_undo == "int." and after_dot_undo == "int",
		"Ctrl+Z after live int. auto-uppercase reverts to int. without re-uppercasing and keeps history"
	)


func _test_code_edit_undo_find_replace_and_replace_all(sc: Control) -> void:
	var edit: CodeEdit = sc.get(&"_script_edit") as CodeEdit
	var query_edit: LineEdit = sc.get(&"_find_query_edit") as LineEdit
	var replace_edit: LineEdit = sc.get(&"_find_replace_edit") as LineEdit

	sc.set(&"_loading_ui", true)
	edit.text = ""
	edit.clear_undo_history()
	sc.set(&"_loading_ui", false)
	sc.set(&"_last_script_text", "")

	edit.insert_text_at_caret("lamp one\nlamp two\nlamp three")
	sc.call(&"_on_script_text_changed")
	sc.call(&"handle_shortcut_action", &"find")
	query_edit.text = "lamp"
	query_edit.text_changed.emit("lamp")
	replace_edit.text = "lantern"

	sc.call(&"_replace_current_editor_match")
	var after_single: String = edit.text
	edit.undo()
	var after_single_undo: String = edit.text
	_check(
		after_single == "lantern one\nlamp two\nlamp three"
		and after_single_undo == "lamp one\nlamp two\nlamp three",
		"Ctrl+Z after find-bar single Replace restores previous text in one step"
	)

	query_edit.text_changed.emit("lamp")
	sc.call(&"_replace_all_editor_matches")
	var after_all: String = edit.text
	edit.undo()
	var after_all_undo: String = edit.text
	_check(
		after_all == "lantern one\nlantern two\nlantern three"
		and after_all_undo == "lamp one\nlamp two\nlamp three",
		"Ctrl+Z after find-bar Replace All reverts all occurrences in a single undo step"
	)

	sc.call(&"_close_editor_find_bar", true)
