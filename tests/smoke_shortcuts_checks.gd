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
	var coords: Array[String] = ["a0_r0_c0"]
	var dup_cnt: int = (ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript).call(&"duplicate_coords", proj, ch, mat, coords)
	check_fn.call(dup_cnt == 1 and cells.size() == 2, "BeatMatrixOps.duplicate_coords clones cell")
	var del_cnt: int = (ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript).call(&"clear_or_delete_coords", mat, coords)
	check_fn.call(del_cnt == 1 and not cells.has("a0_r0_c0"), "BeatMatrixOps.clear_or_delete_coords")

	_test_main_unhandled_key_dispatch(root, check_fn)


class _SpyShortcutTab extends Control:
	var received: Array[StringName] = []
	var code_edit: CodeEdit = null
	var line_edit: LineEdit = null
	var action_btn: Button = null

	func _init() -> void:
		code_edit = CodeEdit.new()
		line_edit = LineEdit.new()
		action_btn = Button.new()
		add_child(code_edit)
		add_child(line_edit)
		add_child(action_btn)

	func handle_shortcut_action(action_name: StringName) -> bool:
		received.append(action_name)
		return true


static func _make_key_event(
	kc: Key,
	phys_kc: Key = KEY_NONE,
	primary_mod: bool = false,
	ctrl: bool = false,
	alt: bool = false,
	shift: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = kc
	ev.physical_keycode = phys_kc if phys_kc != KEY_NONE else kc
	ev.alt_pressed = alt
	ev.shift_pressed = shift
	if primary_mod:
		if ShortcutHelperCls.is_macos():
			ev.meta_pressed = true
		else:
			ev.ctrl_pressed = true
	if ctrl:
		ev.ctrl_pressed = true
	return ev


static func _test_main_unhandled_key_dispatch(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for shortcut dispatch checks")
		return
	var ds: Node = root.get_node_or_null("/root/DataStore")
	var orig_scale: float = float(ds.get(&"ui_scale")) if ds != null else 1.0
	if ds != null:
		ds.call(&"set_ui_scale", 1.0)

	var main_inst: Control = (main_res as PackedScene).instantiate() as Control
	root.add_child(main_inst)
	var tab_container: TabContainer = main_inst.find_child("TabContainer", true, false) as TabContainer
	main_inst.call(&"select_tab", 1)

	var non_text_btn: Button = Button.new()
	main_inst.add_child(non_text_btn)
	non_text_btn.grab_focus()

	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_1, KEY_1))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_TAB, KEY_NONE))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, KEY_EQUAL))
	var scale_after_bare: float = float(ds.get(&"ui_scale")) if ds != null else 1.0
	check_fn.call(
		tab_container.current_tab == 1 and is_equal_approx(scale_after_bare, 1.0),
		"Bare '1', 'Tab', and '=' do not switch tabs or change DataStore.ui_scale"
	)

	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, KEY_EQUAL, true))
	var scale_after_zoom_in: float = float(ds.get(&"ui_scale")) if ds != null else 1.0
	check_fn.call(
		scale_after_zoom_in > 1.0,
		"Primary+='zoom_in' falls back to DataStore.ui_scale on tabs without local zoom"
	)
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_0, KEY_0, true))
	var scale_after_zoom_reset: float = float(ds.get(&"ui_scale")) if ds != null else 1.0
	check_fn.call(
		is_equal_approx(scale_after_zoom_reset, 1.0),
		"Primary+0 'zoom_reset' restores DataStore.ui_scale on tabs without local zoom"
	)

	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_1, KEY_1, true))
	check_fn.call(
		tab_container.current_tab == 0,
		"Primary+1 switches to tab index 0 via InputMap"
	)
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_2, KEY_2, true))
	check_fn.call(
		tab_container.current_tab == 1,
		"Primary+2 switches to tab index 1 via InputMap"
	)
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_TAB, KEY_NONE, false, true))
	check_fn.call(
		tab_container.current_tab == 2,
		"Ctrl+Tab advances to tab index 2 (ScreenplayTab)"
	)

	var modal_dlg: AcceptDialog = AcceptDialog.new()
	main_inst.add_child(modal_dlg)
	modal_dlg.visible = true
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_1, KEY_1, true))
	check_fn.call(
		tab_container.current_tab == 2,
		"Open modal dialog blocks global shortcuts in _unhandled_key_input"
	)
	modal_dlg.visible = false
	main_inst.remove_child(modal_dlg)
	modal_dlg.free()

	var screenplay_tab: Control = tab_container.get_tab_control(2)
	var script_edit: CodeEdit = screenplay_tab.get(&"_script_edit") as CodeEdit
	var search_edit: LineEdit = screenplay_tab.get(&"_search_edit") as LineEdit
	if script_edit != null:
		var font_before: int = int(screenplay_tab.get(&"_editor_font_size"))
		script_edit.grab_focus()
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, KEY_EQUAL, true))
		var font_after: int = int(screenplay_tab.get(&"_editor_font_size"))
		var ui_scale_after: float = float(ds.get(&"ui_scale")) if ds != null else 1.0
		check_fn.call(
			font_after > font_before and is_equal_approx(ui_scale_after, 1.0),
			"ScreenplayTab local zoom_in fires during CodeEdit focus without scaling global UI"
		)
	if search_edit != null:
		search_edit.text = "needle"
		search_edit.grab_focus()
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_ESCAPE, KEY_NONE))
		check_fn.call(
			search_edit.text.is_empty() and not search_edit.has_focus(),
			"Escape 'cancel_or_clear' clears and blurs focused LineEdit search field"
		)

	var spy_tab: _SpyShortcutTab = _SpyShortcutTab.new()
	tab_container.add_child(spy_tab)
	tab_container.current_tab = tab_container.get_tab_count() - 1

	spy_tab.code_edit.grab_focus()
	spy_tab.received.clear()
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_1, KEY_1, true, false, true))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_DELETE, KEY_NONE))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_D, KEY_D, true))
	check_fn.call(
		spy_tab.received.has(&"fmt_scene")
		and not spy_tab.received.has(&"delete_item")
		and not spy_tab.received.has(&"duplicate_item"),
		"CodeEdit focus dispatches TAB_DISPATCH_ACTIONS and blocks NON_TEXT_TAB_ACTIONS"
	)

	spy_tab.line_edit.grab_focus()
	spy_tab.received.clear()
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_S, KEY_S, true))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_DELETE, KEY_NONE))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_D, KEY_D, true))
	check_fn.call(
		spy_tab.received.has(&"save")
		and not spy_tab.received.has(&"delete_item")
		and not spy_tab.received.has(&"duplicate_item"),
		"LineEdit focus dispatches TAB_DISPATCH_ACTIONS and blocks NON_TEXT_TAB_ACTIONS"
	)

	spy_tab.action_btn.grab_focus()
	spy_tab.received.clear()
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_DELETE, KEY_NONE))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_D, KEY_D, true))
	check_fn.call(
		spy_tab.received.has(&"delete_item") and spy_tab.received.has(&"duplicate_item"),
		"Non-text focus dispatches NON_TEXT_TAB_ACTIONS"
	)

	tab_container.remove_child(spy_tab)
	spy_tab.free()
	main_inst.remove_child(non_text_btn)
	non_text_btn.free()
	root.remove_child(main_inst)
	main_inst.free()
	if ds != null:
		ds.call(&"set_ui_scale", orig_scale)
