extends RefCounted
## Smoke checks for PR #37 InputMap ShortcutHelper and ShortcutHelpDialog.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")


const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")


static func _test_shortcuts_v22(root: Node, check_fn: Callable) -> void:
	var required_actions: Array[StringName] = [
		&"save", &"find", &"undo", &"redo", &"new_item", &"export",
		&"duplicate_item", &"delete_item", &"zoom_in", &"zoom_out", &"zoom_reset",
		&"tab_1", &"tab_2", &"tab_3", &"tab_4", &"tab_5",
		&"tab_6", &"tab_7", &"tab_8", &"tab_9",
		&"tab_next", &"tab_prev", &"cancel_or_clear", &"shortcut_help",
		&"fmt_scene", &"fmt_action", &"fmt_character", &"fmt_paren",
		&"fmt_dialogue", &"fmt_transition", &"fmt_note",
		&"beat_prev", &"beat_next", &"toggle_preview"
	]
	var missing: Array[String] = []
	for act: StringName in required_actions:
		if not InputMap.has_action(act) or InputMap.action_get_events(act).is_empty():
			missing.append(String(act))
	check_fn.call(
		missing.is_empty(),
		"All %d centralized InputMap actions registered (missing: %s)" % [
			required_actions.size(), ", ".join(missing)
		]
	)
	var save_evts: Array[InputEvent] = InputMap.action_get_events(&"save")
	var save_autoremap: bool = (
		not save_evts.is_empty()
		and save_evts[0] is InputEventKey
		and (save_evts[0] as InputEventKey).command_or_control_autoremap
	)
	check_fn.call(save_autoremap, "InputMap 'save' uses command_or_control_autoremap=true")

	var mod_lbl: String = ShortcutHelperCls.primary_mod_label()
	check_fn.call(
		mod_lbl == "Cmd" or mod_lbl == "Ctrl",
		"ShortcutHelper.primary_mod_label() == '%s'" % mod_lbl
	)
	check_fn.call(
		ShortcutHelperCls.format_shortcut("{mod}+S") == "%s+S" % mod_lbl,
		"ShortcutHelper.format_shortcut replaces {mod} token"
	)

	var dlg: AcceptDialog = (ResourceLoader.load("res://scripts/ui/shortcut_help_dialog.gd") as GDScript).new()
	root.add_child(dlg)
	dlg.call(&"refresh_content")
	check_fn.call(
		not dlg.title.is_empty() and dlg.title != "shortcuts_dialog_title",
		"ShortcutHelpDialog instantiates with localized title"
	)
	root.remove_child(dlg)
	dlg.free()

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"sc_tmp", "SC", "Ch1", 2, 3, 2, ""
	)
	var ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_sc1", "seq_code": "0100", "custom_title": "Hero",
		"beat_ids": [1], "notes": "Note", "locked": false
	}
	var ops_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript
	var coords: Array[String] = ["a0_r0_c0"]
	var dup_cnt: int = int(ops_cls.call(&"duplicate_coords", proj, ch, mat, coords))
	check_fn.call(dup_cnt == 1 and cells.size() == 2, "BeatMatrixOps.duplicate_coords clones cell")
	var del_cnt: int = int(ops_cls.call(&"clear_or_delete_coords", mat, coords))
	check_fn.call(del_cnt == 1 and not cells.has("a0_r0_c0"), "BeatMatrixOps.clear_or_delete_coords")
	_test_main_shortcut_dispatch(root, check_fn)


static func _make_key_event(
	kc: Key, primary_mod: bool = false, shift: bool = false, alt: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.pressed = true
	ev.shift_pressed = shift
	ev.alt_pressed = alt
	if primary_mod:
		if ShortcutHelperCls.is_macos():
			ev.meta_pressed = true
		else:
			ev.ctrl_pressed = true
	return ev


static func _test_main_shortcut_dispatch(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for shortcut dispatch checks")
		return
	var main_ctrl: Control = (main_res as PackedScene).instantiate() as Control
	root.add_child(main_ctrl)
	var tabs: TabContainer = main_ctrl.find_child("TabContainer", true, false) as TabContainer
	var ds: Node = root.get_node_or_null("DataStore")
	var default_scale: float = float(ds.get(&"UI_SCALE_DEFAULT"))
	var prev_scale: float = float(ds.get(&"ui_scale"))
	var prev_proj_id: String = str(ds.get(&"active_project_id"))
	ds.call(&"set_ui_scale", default_scale)

	main_ctrl.call(&"select_tab", 2)
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_1))
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_TAB))
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL))
	check_fn.call(
		tabs.current_tab == 2
		and is_equal_approx(float(ds.get(&"ui_scale")), default_scale),
		"Bare 1, Tab, and = keys do not switch tabs or change UI scale"
	)

	main_ctrl.call(&"select_tab", 0)
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, true))
	var zoomed_in: bool = float(ds.get(&"ui_scale")) > default_scale
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_0, true))
	check_fn.call(
		zoomed_in and is_equal_approx(float(ds.get(&"ui_scale")), default_scale),
		"Ctrl+= and Ctrl+0 fall back to global UI scale when tab ignores zoom"
	)

	main_ctrl.call(&"select_tab", 2)
	var script_tab: Control = tabs.get_current_tab_control()
	var script_edit: CodeEdit = script_tab.find_child("ScriptEdit", true, false) as CodeEdit
	var script_status: Label = script_tab.find_child("StatusLabel", true, false) as Label
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, true))
	check_fn.call(
		is_equal_approx(float(ds.get(&"ui_scale")), default_scale),
		"ScreenplayTab handles Ctrl+= locally without changing global UI scale"
	)
	script_status.text = ""
	script_edit.grab_focus()
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_S, true))
	check_fn.call(
		script_edit.has_focus() and not script_status.text.is_empty(),
		"Ctrl+S dispatches to ScreenplayTab while CodeEdit owns focus"
	)

	main_ctrl.call(&"select_tab", 0)
	var proj_tab: Control = tabs.get_current_tab_control()
	var search_edit: LineEdit = proj_tab.find_child("SearchEdit", true, false) as LineEdit
	search_edit.text = "filter"
	search_edit.grab_focus()
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_ESCAPE))
	check_fn.call(
		search_edit.text.is_empty() and not search_edit.has_focus(),
		"Escape dispatches cancel_or_clear while LineEdit owns focus"
	)

	ds.set(&"active_project_id", "sc_tmp_guard")
	search_edit.grab_focus()
	var del_blocked: bool = not bool(
		main_ctrl.call(&"_handle_global_shortcut", _make_key_event(KEY_DELETE))
	)
	var undo_blocked: bool = not bool(
		main_ctrl.call(&"_handle_global_shortcut", _make_key_event(KEY_Z, true))
	)
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_DELETE))
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_Z, true))
	check_fn.call(
		del_blocked and undo_blocked and search_edit.has_focus(),
		"Delete and Ctrl+Z stay blocked from MainController while text input has focus"
	)
	search_edit.release_focus()

	var modal: AcceptDialog = AcceptDialog.new()
	main_ctrl.add_child(modal)
	modal.visible = true
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_2, true))
	main_ctrl.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, true))
	check_fn.call(
		tabs.current_tab == 0
		and is_equal_approx(float(ds.get(&"ui_scale")), default_scale),
		"Modal AcceptDialog blocks global tab-switch and zoom shortcuts"
	)
	modal.visible = false
	main_ctrl.remove_child(modal)
	modal.free()

	ds.set(&"active_project_id", prev_proj_id)
	ds.call(&"set_ui_scale", prev_scale)
	root.remove_child(main_ctrl)
	main_ctrl.free()
