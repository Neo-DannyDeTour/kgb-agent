extends RefCounted
## Smoke checks for PR #37 InputMap ShortcutHelper and ShortcutHelpDialog.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const ShortcutHelpDialogCls = preload("res://scripts/ui/shortcut_help_dialog.gd")


static func _make_key_event(keycode: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	return ev


static func _count_visible_group_panels(dlg: AcceptDialog) -> int:
	var entries_var: Variant = dlg.get(&"_group_entries")
	if not (entries_var is Array):
		return -1
	var entries: Array = entries_var
	var count: int = 0
	for entry_var: Variant in entries:
		if entry_var is Dictionary:
			var entry: Dictionary = entry_var
			var panel: Control = entry.get("panel") as Control
			if panel != null and panel.visible:
				count += 1
	return count


static func _verify_shortcut_localization(check_fn: Callable) -> void:
	var ui_keys: Array[String] = [
		"shortcuts_dialog_title",
		"shortcuts_filter_placeholder",
		"shortcuts_no_matches"
	]
	var missing_loc: Array[String] = []
	for ui_key: String in ui_keys:
		for lang: String in ["en", "ru"]:
			var text: String = Loc.t(ui_key, lang)
			if text.is_empty() or text == ui_key:
				missing_loc.append("%s[%s]" % [ui_key, lang])
	var has_timeline_grp: bool = false
	for grp: Array in ShortcutHelpDialogCls.SHORTCUT_GROUPS:
		var grp_key: String = str(grp[0])
		if grp_key == "shortcuts_grp_beat_timeline":
			has_timeline_grp = true
		for lang: String in ["en", "ru"]:
			var hdr_text: String = Loc.t(grp_key, lang)
			if hdr_text.is_empty() or hdr_text == grp_key:
				missing_loc.append("%s[%s]" % [grp_key, lang])
		var rows_var: Variant = grp[1]
		if not (rows_var is Array):
			continue
		var rows: Array = rows_var
		for row_var: Variant in rows:
			if not (row_var is Array):
				continue
			var row: Array = row_var
			if row.size() < 2:
				continue
			var desc_key: String = str(row[1])
			for lang: String in ["en", "ru"]:
				var desc_text: String = Loc.t(desc_key, lang)
				if desc_text.is_empty() or desc_text == desc_key:
					missing_loc.append("%s[%s]" % [desc_key, lang])
	check_fn.call(
		has_timeline_grp and ShortcutHelpDialogCls.SHORTCUT_GROUPS.size() >= 5,
		"ShortcutHelpDialog.SHORTCUT_GROUPS includes Beat Timeline group"
	)
	check_fn.call(
		missing_loc.is_empty(),
		"All shortcut dialog keys resolve in EN and RU (missing: %s)" % ", ".join(missing_loc)
	)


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

	_verify_shortcut_localization(check_fn)

	var dlg: AcceptDialog = ShortcutHelpDialogCls.new()
	root.add_child(dlg)
	dlg.call(&"refresh_content")
	check_fn.call(
		not dlg.title.is_empty() and dlg.title != "shortcuts_dialog_title",
		"ShortcutHelpDialog instantiates with localized title"
	)
	var filter_edit: LineEdit = dlg.get(&"_filter_edit") as LineEdit
	var scroll: ScrollContainer = dlg.get(&"_scroll") as ScrollContainer
	var empty_lbl: Label = dlg.get(&"_empty_label") as Label
	check_fn.call(
		filter_edit != null
		and not filter_edit.placeholder_text.is_empty()
		and filter_edit.placeholder_text != "shortcuts_filter_placeholder",
		"ShortcutHelpDialog exposes localized filter LineEdit"
	)
	check_fn.call(
		scroll != null and scroll.focus_mode == Control.FOCUS_ALL,
		"ShortcutHelpDialog ScrollContainer uses FOCUS_ALL"
	)
	var total_groups: int = ShortcutHelpDialogCls.SHORTCUT_GROUPS.size()
	check_fn.call(
		_count_visible_group_panels(dlg) == total_groups
		and empty_lbl != null and not empty_lbl.visible,
		"ShortcutHelpDialog initially shows all %d groups" % total_groups
	)

	filter_edit.text = "ctrl+space"
	filter_edit.text_changed.emit(filter_edit.text)
	check_fn.call(
		_count_visible_group_panels(dlg) == 1 and not empty_lbl.visible,
		"ShortcutHelpDialog filter narrows rows case-insensitively and hides empty groups"
	)
	dlg.call(&"refresh_content")
	check_fn.call(
		filter_edit.text == "ctrl+space" and _count_visible_group_panels(dlg) == 1,
		"ShortcutHelpDialog.refresh_content preserves active filter query"
	)

	filter_edit.text = "__no_matching_shortcut__"
	filter_edit.text_changed.emit(filter_edit.text)
	check_fn.call(
		_count_visible_group_panels(dlg) == 0 and empty_lbl.visible,
		"ShortcutHelpDialog shows empty-state label when no shortcuts match"
	)

	dlg.call(&"_on_nav_gui_input", _make_key_event(KEY_ESCAPE), filter_edit)
	check_fn.call(
		filter_edit.text.is_empty()
		and _count_visible_group_panels(dlg) == total_groups
		and not empty_lbl.visible,
		"ShortcutHelpDialog Escape clears non-empty filter and restores groups"
	)

	scroll.scroll_vertical = 0
	dlg.call(&"_on_nav_gui_input", _make_key_event(KEY_DOWN), filter_edit)
	var after_down: int = scroll.scroll_vertical
	check_fn.call(
		after_down > 0,
		"ShortcutHelpDialog KEY_DOWN from filter LineEdit scrolls down"
	)
	dlg.call(&"_on_nav_gui_input", _make_key_event(KEY_UP), filter_edit)
	check_fn.call(
		scroll.scroll_vertical < after_down,
		"ShortcutHelpDialog KEY_UP from filter LineEdit scrolls up"
	)
	dlg.call(&"_on_nav_gui_input", _make_key_event(KEY_PAGEDOWN), scroll)
	var after_pgdn: int = scroll.scroll_vertical
	check_fn.call(
		after_pgdn > 0,
		"ShortcutHelpDialog KEY_PAGEDOWN from ScrollContainer scrolls down"
	)
	dlg.call(&"_on_nav_gui_input", _make_key_event(KEY_PAGEUP), scroll)
	check_fn.call(
		scroll.scroll_vertical == 0,
		"ShortcutHelpDialog KEY_PAGEUP from ScrollContainer scrolls back to top"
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
	var dup_cnt: int = (ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript).call(&"duplicate_coords", proj, ch, mat, ["a0_r0_c0"])
	check_fn.call(dup_cnt == 1 and cells.size() == 2, "BeatMatrixOps.duplicate_coords clones cell")
	var del_cnt: int = (ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript).call(&"clear_or_delete_coords", mat, ["a0_r0_c0"])
	check_fn.call(del_cnt == 1 and not cells.has("a0_r0_c0"), "BeatMatrixOps.clear_or_delete_coords")
