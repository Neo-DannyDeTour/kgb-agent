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
	dlg.call(&"refresh_localization")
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
	var dup_cnt: int = (ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript).call(&"duplicate_coords", proj, ch, mat, ["a0_r0_c0"])
	check_fn.call(dup_cnt == 1 and cells.size() == 2, "BeatMatrixOps.duplicate_coords clones cell")
	var del_cnt: int = (ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript).call(&"clear_or_delete_coords", mat, ["a0_r0_c0"])
	check_fn.call(del_cnt == 1 and not cells.has("a0_r0_c0"), "BeatMatrixOps.clear_or_delete_coords")
