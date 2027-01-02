extends RefCounted
## Smoke checks for PR #37 InputMap ShortcutHelper and ShortcutHelpDialog.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")


static func _deref_meta_control(node: Node, meta_key: StringName) -> Control:
	if node == null or not node.has_meta(meta_key):
		return null
	var ref_var: Variant = node.get_meta(meta_key)
	if ref_var is WeakRef:
		return (ref_var as WeakRef).get_ref() as Control
	return null


static func _collect_labels(node: Node, out: Array[Label]) -> void:
	if node is Label:
		out.append(node as Label)
	for child: Node in node.get_children():
		_collect_labels(child, out)


static func _collect_keycap_pills(node: Node, out: Array[PanelContainer]) -> void:
	if node is HFlowContainer:
		for child: Node in node.get_children():
			if child is PanelContainer:
				out.append(child as PanelContainer)
		return
	for child: Node in node.get_children():
		_collect_keycap_pills(child, out)


static func _verify_shortcut_dialog_visual_tokens(
	dlg: AcceptDialog,
	dlg_cls: GDScript,
	filter_edit: LineEdit,
	check_fn: Callable
) -> void:
	var labels: Array[Label] = []
	_collect_labels(dlg, labels)
	var min_font: int = 999
	for lbl: Label in labels:
		var fs: int = lbl.get_theme_font_size(&"font_size")
		if fs < min_font:
			min_font = fs
	check_fn.call(
		not labels.is_empty() and min_font >= 12,
		"All %d ShortcutHelpDialog labels use font_size >= 12 (min=%d)" % [labels.size(), min_font]
	)

	var win_sb: StyleBoxFlat = dlg.get_theme_stylebox(&"panel") as StyleBoxFlat
	var filter_sb: StyleBoxFlat = (
		filter_edit.get_theme_stylebox(&"normal") as StyleBoxFlat if filter_edit != null else null
	)
	var win_ok: bool = (
		win_sb != null
		and win_sb.bg_color.is_equal_approx(ThemeBuilderCls.BG_BASE)
		and win_sb.border_color.is_equal_approx(ThemeBuilderCls.BORDER)
	)
	var filter_ok: bool = (
		filter_sb != null
		and filter_sb.bg_color.is_equal_approx(ThemeBuilderCls.BG_BASE)
		and filter_sb.border_color.is_equal_approx(ThemeBuilderCls.BORDER)
	)
	var groups_ok: bool = true
	var entries_var: Variant = dlg.get(&"_group_entries")
	if entries_var is Array:
		for entry_var: Variant in (entries_var as Array):
			if entry_var is Dictionary:
				var panel: Control = (entry_var as Dictionary).get("panel") as Control
				var sb: StyleBoxFlat = (
					panel.get_theme_stylebox(&"panel") as StyleBoxFlat if panel != null else null
				)
				if (
					sb == null
					or not sb.bg_color.is_equal_approx(ThemeBuilderCls.BG_PANEL)
					or not sb.border_color.is_equal_approx(ThemeBuilderCls.BORDER)
				):
					groups_ok = false
	var pills: Array[PanelContainer] = []
	_collect_keycap_pills(dlg, pills)
	var pills_ok: bool = not pills.is_empty()
	for pill: PanelContainer in pills:
		var psb: StyleBoxFlat = pill.get_theme_stylebox(&"panel") as StyleBoxFlat
		if (
			psb == null
			or not psb.bg_color.is_equal_approx(ThemeBuilderCls.BG_ELEVATED)
			or not psb.border_color.is_equal_approx(ThemeBuilderCls.BORDER)
		):
			pills_ok = false
	check_fn.call(
		win_ok and filter_ok and groups_ok and pills_ok,
		"ShortcutHelpDialog window, filter, groups, and %d keycaps use ThemeBuilder tokens"
		% pills.size()
	)

	var pref_var: Variant = dlg_cls.get(&"PREFERRED_SIZE")
	var pref_sz: Vector2i = pref_var if pref_var is Vector2i else Vector2i.ZERO
	var clamped_1440: Vector2i = UIFeedbackCls.compute_clamped_dialog_size(
		pref_sz, Vector2(960.0, 573.0)
	)
	var clamped_1280: Vector2i = UIFeedbackCls.compute_clamped_dialog_size(
		pref_sz, Vector2(853.0, 480.0)
	)
	check_fn.call(
		pref_sz == Vector2i(660, 580)
		and clamped_1440.y <= int(floorf(573.0 * 0.90))
		and clamped_1280.y <= int(floorf(480.0 * 0.90)),
		"ShortcutHelpDialog clamps PREFERRED_SIZE within 90%% at 150%% scale (960x573 & 853x480)"
	)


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


static func _verify_shortcut_localization(_root: Node, dlg_cls: GDScript, check_fn: Callable) -> void:
	var loc_cls: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	var ui_keys: Array[String] = [
		"shortcuts_dialog_title",
		"shortcuts_filter_placeholder",
		"shortcuts_no_matches"
	]
	var missing_loc: Array[String] = []
	for ui_key: String in ui_keys:
		for lang: String in ["en", "ru"]:
			var text: String = str(loc_cls.call(&"t", ui_key, lang)) if loc_cls != null else ""
			if text.is_empty() or text == ui_key:
				missing_loc.append("%s[%s]" % [ui_key, lang])
	var has_timeline_grp: bool = false
	var has_in_text_undo: bool = false
	var has_in_text_redo: bool = false
	var has_global_zoom: bool = false
	var groups_var: Variant = dlg_cls.get(&"SHORTCUT_GROUPS")
	var groups: Array = groups_var if groups_var is Array else []
	for grp: Array in groups:
		var grp_key: String = str(grp[0])
		if grp_key == "shortcuts_grp_beat_timeline":
			has_timeline_grp = true
		for lang: String in ["en", "ru"]:
			var hdr_text: String = str(loc_cls.call(&"t", grp_key, lang)) if loc_cls != null else ""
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
			var combo_tmpl: String = str(row[0])
			var desc_key: String = str(row[1])
			if grp_key == "shortcuts_grp_global":
				if combo_tmpl == "{mod}+Alt+Z" and desc_key == "sc_undo_in_text":
					has_in_text_undo = true
				elif combo_tmpl == "{mod}+Alt+Y" and desc_key == "sc_redo_in_text":
					has_in_text_redo = true
				elif combo_tmpl == "{mod}+= / {mod}+- / {mod}+0" and desc_key == "sc_global_zoom":
					has_global_zoom = true
			for lang: String in ["en", "ru"]:
				var desc_text: String = str(loc_cls.call(&"t", desc_key, lang)) if loc_cls != null else ""
				if desc_text.is_empty() or desc_text == desc_key:
					missing_loc.append("%s[%s]" % [desc_key, lang])
	check_fn.call(
		has_timeline_grp and groups.size() >= 5,
		"ShortcutHelpDialog.SHORTCUT_GROUPS includes Beat Timeline group"
	)
	check_fn.call(
		has_in_text_undo and has_in_text_redo,
		"ShortcutHelpDialog Global group documents {mod}+Alt+Z and {mod}+Alt+Y in-text undo/redo"
	)
	check_fn.call(
		has_global_zoom,
		"ShortcutHelpDialog Global group documents {mod}+= / {mod}+- / {mod}+0 global UI zoom"
	)
	check_fn.call(
		missing_loc.is_empty(),
		"All shortcut dialog keys resolve in EN and RU (missing: %s)" % ", ".join(missing_loc)
	)


static func _test_shortcuts_v22(root: Node, check_fn: Callable) -> void:
	var required_actions: Array[StringName] = [
		&"save", &"find", &"undo", &"redo",
		&"project_undo_in_text", &"project_redo_in_text",
		&"new_item", &"export",
		&"duplicate_item", &"delete_item", &"zoom_in", &"zoom_out", &"zoom_reset",
		&"tab_1", &"tab_2", &"tab_3", &"tab_4", &"tab_5",
		&"tab_6", &"tab_7", &"tab_8", &"tab_9", &"tab_10",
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
	_verify_in_text_undo_redo_input_map(check_fn)

	var mod_lbl: String = ShortcutHelperCls.primary_mod_label()
	check_fn.call(
		mod_lbl == "Cmd" or mod_lbl == "Ctrl",
		"ShortcutHelper.primary_mod_label() == '%s'" % mod_lbl
	)
	check_fn.call(
		ShortcutHelperCls.format_shortcut("{mod}+S") == "%s+S" % mod_lbl,
		"ShortcutHelper.format_shortcut replaces {mod} token"
	)

	var dlg_res: Resource = ResourceLoader.load("res://scripts/ui/shortcut_help_dialog.gd")
	var dlg_cls: GDScript = dlg_res as GDScript
	if dlg_cls == null:
		check_fn.call(false, "ShortcutHelpDialog loaded")
		return
	_verify_shortcut_localization(root, dlg_cls, check_fn)

	var dlg: AcceptDialog = dlg_cls.new() as AcceptDialog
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
	_verify_shortcut_dialog_visual_tokens(dlg, dlg_cls, filter_edit, check_fn)
	var groups_var: Variant = dlg_cls.get(&"SHORTCUT_GROUPS")
	var total_groups: int = (groups_var as Array).size() if groups_var is Array else 0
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

	dlg.popup_centered()
	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	if vbar != null and vbar.max_value <= 0.0:
		vbar.max_value = 1000.0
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
	dlg.hide()

	root.remove_child(dlg)
	dlg.free()

	_test_beat_matrix_shortcut_ops(root, check_fn)
	_test_main_unhandled_key_dispatch(root, check_fn)


static func _test_beat_matrix_shortcut_ops(root: Node, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"sc_tmp", "SC", "Ch1", 2, 3, 2, ""
	)
	var ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var ch_id: String = str(ch.get("id", "ch_1"))
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	var beat_scripts: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_sc1", "seq_code": "0100", "custom_title": "Hero",
		"beat_ids": [1], "notes": "Note", "locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_sc2", "seq_code": "0110", "custom_title": "Locked Boss",
		"beat_ids": [2], "notes": "Boss note", "locked": true
	}
	var src_key_1: String = ProjectSchemaCls.make_script_key(ch_id, "b_sc1")
	var src_key_2: String = ProjectSchemaCls.make_script_key(ch_id, "b_sc2")
	beat_scripts[src_key_1] = "INT. LAB - DAY\n\nHero enters."
	beat_scripts[src_key_2] = {
		"fountain": "EXT. ROOF - NIGHT\n\nRain falls.",
		"meta": {"rev": 1}
	}

	var dup_coords: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	var dup_cnt: int = BeatMatrixOpsCls.duplicate_coords(proj, ch, mat, dup_coords)
	var clone_1: Dictionary = cells.get("a0_r0_c2", {}) as Dictionary
	var clone_2: Dictionary = cells.get("a0_r1_c0", {}) as Dictionary
	var c1_uid: String = str(clone_1.get("beat_uid", ""))
	var c2_uid: String = str(clone_2.get("beat_uid", ""))
	var c1_key: String = ProjectSchemaCls.make_script_key(ch_id, c1_uid)
	var c2_key: String = ProjectSchemaCls.make_script_key(ch_id, c2_uid)
	var c1_resolved: Dictionary = ScreenplayModelCls.resolve_beat_content(
		{"chapter_id": ch_id, "beat_uid": c1_uid, "notes": "Note"},
		beat_scripts
	)
	var dict_deep_copied: bool = false
	if beat_scripts.get(c2_key) is Dictionary:
		var c2_entry: Dictionary = beat_scripts[c2_key] as Dictionary
		(c2_entry["meta"] as Dictionary)["rev"] = 99
		var orig_entry: Dictionary = beat_scripts[src_key_2] as Dictionary
		dict_deep_copied = (
			str(c2_entry.get("fountain", "")) == "EXT. ROOF - NIGHT\n\nRain falls."
			and int((orig_entry["meta"] as Dictionary).get("rev", 0)) == 1
		)
	check_fn.call(
		dup_cnt == 2 and cells.size() == 4
		and not c1_uid.is_empty() and c1_uid != "b_sc1"
		and beat_scripts.get(c1_key) == "INT. LAB - DAY\n\nHero enters."
		and str(c1_resolved.get("script_body", "")) == "INT. LAB - DAY\n\nHero enters.",
		"BeatMatrixOps.duplicate_coords copies String beat_scripts for ScreenplayModel"
	)
	check_fn.call(
		dict_deep_copied
		and not bool(clone_2.get("locked", true))
		and bool((cells["a0_r0_c1"] as Dictionary).get("locked", false)),
		"BeatMatrixOps.duplicate_coords deep-copies Dict beat_scripts and resets locked=false"
	)

	var no_script_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"sc_noscript", "NS", "Ch1", 1, 3, 1, ""
	)
	no_script_proj.erase("script")
	var ns_ch: Dictionary = ProjectSchemaCls.get_active_chapter(no_script_proj)
	var ns_mat: Dictionary = ns_ch["matrix"]
	var ns_cells: Dictionary = ns_mat["cells"]
	ns_cells["a0_r0_c0"] = {
		"beat_uid": "b_ns1", "seq_code": "0100", "custom_title": "Solo",
		"beat_ids": [1], "locked": true
	}
	var ns_coords: Array[String] = ["a0_r0_c0"]
	var ns_dup: int = BeatMatrixOpsCls.duplicate_coords(
		no_script_proj, ns_ch, ns_mat, ns_coords
	)
	check_fn.call(
		ns_dup == 1 and ns_cells.size() == 2
		and not bool((ns_cells.get("a0_r0_c1", {}) as Dictionary).get("locked", true)),
		"BeatMatrixOps.duplicate_coords handles missing project['script'] without error"
	)

	var slots_before_lock: int = BeatMatrixOpsCls.get_act_slot_count(mat, 0)
	var locked_mix_coords: Array[String] = ["a0_r0_c1", "a0_r1_c2"]
	var locked_mix_res: Dictionary = BeatMatrixOpsCls.clear_or_delete_coords_detailed(
		mat, locked_mix_coords
	)
	check_fn.call(
		int(locked_mix_res.get("cleared", -1)) == 0
		and int(locked_mix_res.get("deleted_slots", -1)) == 0
		and cells.has("a0_r0_c1")
		and BeatMatrixOpsCls.get_act_slot_count(mat, 0) == slots_before_lock,
		"clear_or_delete_coords_detailed preserves locked cell without deleting empty slots"
	)

	var mixed_fill_coords: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	var del_cnt: int = BeatMatrixOpsCls.clear_or_delete_coords(mat, mixed_fill_coords)
	check_fn.call(
		del_cnt == 1 and not cells.has("a0_r0_c0") and cells.has("a0_r0_c1"),
		"BeatMatrixOps.clear_or_delete_coords clears unlocked cell and preserves locked cell"
	)

	var multi_mat: Dictionary = {
		"act_count": 2,
		"cols_per_act": 3,
		"rows": 2,
		"act_slot_counts": [5, 3],
		"cells": {
			"a0_r0_c1": {
				"beat_uid": "b_k1", "seq_code": "0100", "custom_title": "KeepA",
				"beat_ids": [1], "locked": false
			},
			"a0_r1_c0": {
				"beat_uid": "b_k2", "seq_code": "0110", "custom_title": "KeepB",
				"beat_ids": [2], "locked": false
			}
		}
	}
	var multi_empty_coords: Array[String] = ["a0_r0_c0", "a0_r1_c1", "a0_r0_c2", "a0_r0_c0"]
	var empty_del: Dictionary = BeatMatrixOpsCls.clear_or_delete_coords_detailed(
		multi_mat, multi_empty_coords
	)
	var multi_cells: Dictionary = multi_mat["cells"]
	check_fn.call(
		int(empty_del.get("cleared", -1)) == 0
		and int(empty_del.get("deleted_slots", -1)) == 3
		and BeatMatrixOpsCls.get_act_slot_count(multi_mat, 0) == 2
		and str((multi_cells.get("a0_r0_c0", {}) as Dictionary).get("custom_title", "")) == "KeepA"
		and str((multi_cells.get("a0_r0_c1", {}) as Dictionary).get("custom_title", "")) == "KeepB",
		"clear_or_delete_coords_detailed deduplicates and sorts multi-slot empty deletions"
	)

	_test_beat_studio_tab_shortcut_ops(root, check_fn)


static func _test_beat_studio_tab_shortcut_ops(root: Node, check_fn: Callable) -> void:
	var ds: Node = root.get_node_or_null("/root/DataStore")
	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if ds == null or not (bs_res is PackedScene):
		check_fn.call(false, "DataStore and beat_studio_tab.tscn ready for shortcut op test")
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	var created: Dictionary = ds.call(&"create_project", "SC Matrix Ops", 2, 3, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "Temporary project created for BeatStudioTab shortcut op test")
		return
	var proj: Dictionary = ds.call(&"load_project", pid)
	var ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var ch_id: String = str(ch.get("id", "ch_1"))
	var mat: Dictionary = ch["matrix"]
	mat["act_slot_counts"] = [5, 3]
	mat["target_scene_count"] = 8
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_tab1", "seq_code": "0100", "custom_title": "Deletable",
		"beat_ids": [1], "locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_tab2", "seq_code": "0110", "custom_title": "Pinned",
		"beat_ids": [2], "locked": true
	}
	var bs_dict: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	var k1: String = ProjectSchemaCls.make_script_key(ch_id, "b_tab1")
	var k2: String = ProjectSchemaCls.make_script_key(ch_id, "b_tab2")
	bs_dict[k1] = "INT. HALL - DAY\n\nGone soon."
	bs_dict[k2] = "INT. VAULT - NIGHT\n\nLocked tight."
	ds.call(&"save_project", pid, proj, "", "")
	ds.call(&"set_active_project", pid)

	var bs_tab: Control = (bs_res as PackedScene).instantiate() as Control
	root.add_child(bs_tab)

	var del_beats_sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	bs_tab.set(&"_selected_coords", del_beats_sel)
	var del_handled: bool = bool(bs_tab.call(&"handle_shortcut_action", &"delete_item"))
	var tab_proj: Dictionary = bs_tab.get(&"_project") as Dictionary
	var tab_bs: Dictionary = (tab_proj["script"] as Dictionary)["beat_scripts"]
	var tab_ch: Dictionary = ProjectSchemaCls.get_active_chapter(tab_proj)
	var tab_cells: Dictionary = (tab_ch["matrix"] as Dictionary)["cells"]
	check_fn.call(
		del_handled and not tab_cells.has("a0_r0_c0") and tab_cells.has("a0_r0_c1")
		and not tab_bs.has(k1) and tab_bs.has(k2),
		"BeatStudioTab Delete shortcut prunes orphaned beat_scripts and keeps locked beat"
	)

	var empty_sel: Array[String] = ["a0_r0_c0", "a0_r1_c1", "a0_r0_c2"]
	bs_tab.set(&"_selected_coords", empty_sel)
	var slot_del_handled: bool = bool(bs_tab.call(&"handle_shortcut_action", &"delete_item"))
	var tab_mat: Dictionary = tab_ch["matrix"]
	var target_after: int = int(tab_mat.get("target_scene_count", -1))
	check_fn.call(
		slot_del_handled
		and BeatMatrixOpsCls.get_act_slot_count(tab_mat, 0) == 2
		and target_after == 5,
		"BeatStudioTab Delete shortcut adjusts target_scene_count on multi-slot empty deletion"
	)

	root.remove_child(bs_tab)
	bs_tab.free()
	ds.call(&"delete_project", pid)
	ds.call(&"set_active_project", prev_active)


class _SpyShortcutTab extends Control:
	var received: Array[StringName] = []
	var code_edit: CodeEdit = null
	var text_edit: TextEdit = null
	var line_edit: LineEdit = null
	var action_btn: Button = null

	func _init() -> void:
		code_edit = CodeEdit.new()
		text_edit = TextEdit.new()
		line_edit = LineEdit.new()
		action_btn = Button.new()
		add_child(code_edit)
		add_child(text_edit)
		add_child(line_edit)
		add_child(action_btn)

	func handle_shortcut_action(action_name: StringName) -> bool:
		received.append(action_name)
		return true


static func _verify_in_text_undo_redo_input_map(check_fn: Callable) -> void:
	var undo_evts: Array[InputEvent] = InputMap.action_get_events(&"project_undo_in_text")
	var undo_ok: bool = (
		undo_evts.size() == 1
		and undo_evts[0] is InputEventKey
		and (undo_evts[0] as InputEventKey).alt_pressed
		and not (undo_evts[0] as InputEventKey).shift_pressed
		and (undo_evts[0] as InputEventKey).command_or_control_autoremap
		and (undo_evts[0] as InputEventKey).physical_keycode == KEY_Z
	)
	check_fn.call(
		undo_ok,
		"InputMap 'project_undo_in_text' uses Alt+Primary+physical KEY_Z with autoremap"
	)
	var redo_evts: Array[InputEvent] = InputMap.action_get_events(&"project_redo_in_text")
	var has_alt_y: bool = false
	var has_alt_shift_z: bool = false
	for ev: InputEvent in redo_evts:
		if not (ev is InputEventKey):
			continue
		var kev: InputEventKey = ev
		if not (kev.alt_pressed and kev.command_or_control_autoremap):
			continue
		if kev.physical_keycode == KEY_Y and not kev.shift_pressed:
			has_alt_y = true
		elif kev.physical_keycode == KEY_Z and kev.shift_pressed:
			has_alt_shift_z = true
	check_fn.call(
		has_alt_y and has_alt_shift_z,
		"InputMap 'project_redo_in_text' binds Alt+Primary+Y and Alt+Shift+Primary+Z with autoremap"
	)


static func _world_val(ds: Node, pid: String) -> String:
	var proj: Dictionary = ds.call(&"load_project", pid)
	var bible: Dictionary = proj.get("bible", {})
	return str(bible.get("world", ""))


static func _test_project_undo_redo_shortcuts(
	main_inst: Control,
	spy_tab: _SpyShortcutTab,
	ds: Node,
	check_fn: Callable
) -> void:
	if ds == null:
		check_fn.call(false, "DataStore autoload available for undo/redo shortcut checks")
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	var created: Dictionary = ds.call(&"create_project", "Undo Shortcut Proj", 2, 2, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "Temporary project created for undo/redo shortcut checks")
		return
	var p1: Dictionary = ds.call(&"load_project", pid)
	(p1["bible"] as Dictionary)["world"] = "Undo V1"
	ds.call(&"save_project", pid, p1, "", "")
	ds.call(&"set_active_project", pid)

	var p2: Dictionary = ds.call(&"load_project", pid)
	(p2["bible"] as Dictionary)["world"] = "Undo V2"
	ds.call(&"save_project", pid, p2, "Update world", "test")

	spy_tab.action_btn.grab_focus()
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true))
	var non_text_undo: bool = _world_val(ds, pid) == "Undo V1"
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Y, KEY_Y, true))
	var non_text_redo_y: bool = _world_val(ds, pid) == "Undo V2"
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true, false, false, true))
	var non_text_redo_sz: bool = _world_val(ds, pid) == "Undo V2"
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_NONE, KEY_Z, true))
	var non_text_phys_undo: bool = _world_val(ds, pid) == "Undo V1"
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_NONE, KEY_Y, true))
	var non_text_phys_redo: bool = _world_val(ds, pid) == "Undo V2"
	check_fn.call(
		non_text_undo and non_text_redo_y and non_text_redo_sz
		and non_text_phys_undo and non_text_phys_redo,
		"Non-text focus dispatches Primary+Z, Primary+Y, Primary+Shift+Z, and physical-key undo/redo"
	)

	var text_ctrls: Array[Control] = [spy_tab.line_edit, spy_tab.text_edit, spy_tab.code_edit]
	var plain_blocked_all: bool = true
	var alt_chords_ok_all: bool = true
	for ctrl: Control in text_ctrls:
		ctrl.grab_focus()
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true))
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Y, KEY_Y, true))
		main_inst.call(
			&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true, false, false, true)
		)
		if _world_val(ds, pid) != "Undo V2":
			plain_blocked_all = false

		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true, false, true))
		var u1: bool = _world_val(ds, pid) == "Undo V1"
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Y, KEY_Y, true, false, true))
		var r1: bool = _world_val(ds, pid) == "Undo V2"
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true, false, true))
		main_inst.call(
			&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true, false, true, true)
		)
		var r2: bool = _world_val(ds, pid) == "Undo V2"
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_NONE, KEY_Z, true, false, true))
		var u_phys: bool = _world_val(ds, pid) == "Undo V1"
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_NONE, KEY_Y, true, false, true))
		var r_phys: bool = _world_val(ds, pid) == "Undo V2"
		if not (u1 and r1 and r2 and u_phys and r_phys):
			alt_chords_ok_all = false
	check_fn.call(
		plain_blocked_all,
		"Plain Primary+Z/Y/Shift+Z in LineEdit, TextEdit, and CodeEdit do not trigger project undo"
	)
	check_fn.call(
		alt_chords_ok_all,
		"Primary+Alt+Z/Y/Shift+Z and physical-key chords trigger project undo/redo in all text controls"
	)

	spy_tab.code_edit.grab_focus()
	var modal_dlg: AcceptDialog = AcceptDialog.new()
	main_inst.add_child(modal_dlg)
	modal_dlg.visible = true
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_Z, KEY_Z, true, false, true))
	var modal_blocked: bool = _world_val(ds, pid) == "Undo V2"
	modal_dlg.visible = false
	main_inst.remove_child(modal_dlg)
	modal_dlg.free()
	check_fn.call(modal_blocked, "Open modal dialog blocks in-text Primary+Alt+Z project undo")

	var mod_ev: InputEventKey = _make_key_event(KEY_Z, KEY_Z, true, false, true)
	check_fn.call(
		ShortcutHelperCls.is_primary_mod_event(mod_ev) == mod_ev.is_command_or_control_pressed(),
		"ShortcutHelper.is_primary_mod_event matches Godot cross-platform command/control parity"
	)

	ds.call(&"set_active_project", "")
	var empty_non_text: bool = bool(
		main_inst.call(&"_handle_undo_redo_shortcut", _make_key_event(KEY_Z, KEY_Z, true), false)
	)
	var empty_in_text: bool = bool(
		main_inst.call(
			&"_handle_undo_redo_shortcut", _make_key_event(KEY_Z, KEY_Z, true, false, true), true
		)
	)
	check_fn.call(
		not empty_non_text and not empty_in_text,
		"_handle_undo_redo_shortcut returns false when DataStore.active_project_id is empty"
	)

	ds.call(&"delete_project", pid)
	ds.call(&"set_active_project", prev_active)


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
	var orig_split: bool = bool(ds.get(&"split_view_enabled")) if ds != null else false
	if ds != null:
		ds.call(&"set_ui_scale", 1.0)
		ds.call(&"set_split_view_enabled", false)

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
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_3, KEY_3, true))
	check_fn.call(
		tab_container.current_tab == 2,
		"Primary+3 switches to tab index 2 (BeatStudioTab) via InputMap"
	)
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_TAB, KEY_NONE, false, true))
	check_fn.call(
		tab_container.current_tab == 3,
		"Ctrl+Tab advances to tab index 3 (ScreenplayTab)"
	)

	var modal_dlg: AcceptDialog = AcceptDialog.new()
	main_inst.add_child(modal_dlg)
	modal_dlg.visible = true
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_1, KEY_1, true))
	check_fn.call(
		tab_container.current_tab == 3,
		"Open modal dialog blocks global shortcuts in _unhandled_key_input"
	)
	modal_dlg.visible = false
	main_inst.remove_child(modal_dlg)
	modal_dlg.free()

	var screenplay_tab: Control = tab_container.get_tab_control(3)
	var script_edit: CodeEdit = screenplay_tab.get(&"_script_edit") as CodeEdit
	var search_edit: LineEdit = screenplay_tab.get(&"_search_edit") as LineEdit
	if script_edit != null and ds != null:
		var font_before: int = int(ds.get(&"editor_font_size"))
		script_edit.grab_focus()
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_EQUAL, KEY_EQUAL, true))
		var font_after: int = int(ds.get(&"editor_font_size"))
		var ui_scale_after: float = float(ds.get(&"ui_scale"))
		check_fn.call(
			font_after > font_before and is_equal_approx(ui_scale_after, 1.0),
			"ScreenplayTab local zoom_in fires during CodeEdit focus without scaling global UI"
		)
		ds.call(&"set_editor_font_size", font_before)
	if search_edit != null:
		search_edit.text = "needle"
		search_edit.grab_focus()
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_ESCAPE, KEY_NONE))
		check_fn.call(
			search_edit.text.is_empty() and not search_edit.has_focus(),
			"Escape 'cancel_or_clear' clears and blurs focused LineEdit search field"
		)
	_test_screenplay_find_and_new_item_shortcuts(main_inst, screenplay_tab, ds, check_fn)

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

	_test_project_undo_redo_shortcuts(main_inst, spy_tab, ds, check_fn)
	_test_shortcut_help_dialog_lifecycle(main_inst, tab_container, non_text_btn, ds, check_fn)

	tab_container.remove_child(spy_tab)
	spy_tab.free()
	main_inst.remove_child(non_text_btn)
	non_text_btn.free()
	root.remove_child(main_inst)
	main_inst.free()
	if ds != null:
		ds.call(&"set_ui_scale", orig_scale)
		ds.call(&"set_split_view_enabled", orig_split)


static func _test_screenplay_find_and_new_item_shortcuts(
	main_inst: Control, screenplay_tab: Control, ds: Node, check_fn: Callable
) -> void:
	var outline_panel: Control = screenplay_tab.get(&"_outline_panel") as Control
	var outline_btn: Button = screenplay_tab.get(&"_outline_toggle_btn") as Button
	var search_edit: LineEdit = screenplay_tab.get(&"_search_edit") as LineEdit
	var script_edit: CodeEdit = screenplay_tab.get(&"_script_edit") as CodeEdit
	if outline_panel != null and outline_btn != null and search_edit != null:
		outline_btn.button_pressed = false
		var collapsed_before: bool = not outline_panel.visible
		if script_edit != null:
			script_edit.grab_focus()
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_F, KEY_F, true, false, false, true))
		check_fn.call(
			collapsed_before and outline_panel.visible and outline_btn.button_pressed
			and search_edit.has_focus(),
			"Primary+Shift+F 'find_navigator' reopens collapsed Navigator, syncs toggle button, and focuses search"
		)

		if script_edit != null:
			script_edit.grab_focus()
		outline_btn.button_pressed = true
		outline_panel.visible = false
		main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_F, KEY_F, true, false, false, true))
		check_fn.call(
			outline_panel.visible and search_edit.has_focus(),
			"Primary+Shift+F 'find_navigator' reveals hidden Navigator even when toggle button is already pressed"
		)

		screenplay_tab.visible = false
		outline_panel.visible = false
		var hidden_find: bool = bool(screenplay_tab.call(&"handle_shortcut_action", &"find"))
		screenplay_tab.visible = true
		check_fn.call(
			not hidden_find,
			"ScreenplayTab 'find' returns false when ScreenplayTab is not visible in scene tree"
		)

	if ds == null:
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	ds.call(&"set_active_project", "")
	var no_proj_new: bool = bool(screenplay_tab.call(&"handle_shortcut_action", &"new_item"))
	check_fn.call(
		not no_proj_new,
		"ScreenplayTab 'new_item' returns false when no active project is loaded"
	)

	var created: Dictionary = ds.call(&"create_project", "Screenplay Shortcut Proj", 2, 2, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "Temporary project created for ScreenplayTab new_item checks")
		ds.call(&"set_active_project", prev_active)
		return
	ds.call(&"set_active_project", pid)
	var saved_proj: Dictionary = screenplay_tab.get(&"_project") as Dictionary
	screenplay_tab.set(&"_project", {"id": pid, "chapters": []})
	var no_ch_new: bool = bool(screenplay_tab.call(&"handle_shortcut_action", &"new_item"))
	screenplay_tab.set(&"_project", saved_proj)
	check_fn.call(
		not no_ch_new,
		"ScreenplayTab 'new_item' returns false when active project has no valid chapter dictionary"
	)
	var beats_before_var: Variant = screenplay_tab.get(&"_filtered_beats")
	var beats_before: int = (beats_before_var as Array).size() if beats_before_var is Array else -1
	if script_edit != null:
		script_edit.grab_focus()
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_N, KEY_N, true))
	var beats_after_var: Variant = screenplay_tab.get(&"_filtered_beats")
	var beats_after: int = (beats_after_var as Array).size() if beats_after_var is Array else -1
	check_fn.call(
		beats_before >= 0 and beats_after == beats_before + 1,
		"Primary+N 'new_item' inserts a beat in ScreenplayTab when a project with a chapter is active"
	)

	ds.call(&"delete_project", pid)
	ds.call(&"set_active_project", prev_active)


static func _test_shortcut_help_dialog_lifecycle(
	main_inst: Control,
	tab_container: TabContainer,
	trigger_btn: Button,
	ds: Node,
	check_fn: Callable
) -> void:
	var vp: Viewport = main_inst.get_viewport()
	var sc_dlg: AcceptDialog = main_inst.get(&"_shortcut_dialog") as AcceptDialog
	var shortcuts_btn: Button = main_inst.get(&"_shortcuts_btn") as Button
	if sc_dlg == null or shortcuts_btn == null:
		check_fn.call(false, "MainController exposes _shortcut_dialog and _shortcuts_btn")
		return
	var filter_edit: LineEdit = sc_dlg.get(&"_filter_edit") as LineEdit
	var scroll: ScrollContainer = sc_dlg.get(&"_scroll") as ScrollContainer
	var vbar: VScrollBar = scroll.get_v_scroll_bar() if scroll != null else null
	if vbar != null and vbar.max_value <= 0.0:
		vbar.max_value = 1000.0

	main_inst.call(&"select_tab", 2)
	trigger_btn.grab_focus()
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_F1))
	var trig_1: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	var fb_1: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var orig_sz: Variant = sc_dlg.get_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE, Vector2i.ZERO)
	FocusLifecycleCls._focus_modal_initial(weakref(sc_dlg), weakref(filter_edit))
	check_fn.call(
		sc_dlg.visible
		and bool(sc_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
		and bool(sc_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and trig_1 == trigger_btn
		and fb_1 == shortcuts_btn
		and orig_sz == Vector2i(660, 580)
		and sc_dlg.gui_get_focus_owner() == filter_edit,
		"ShortcutHelpDialog opens via FocusLifecycle with filter focus and 660x580 metadata"
	)

	filter_edit.text = "zoom"
	scroll.scroll_vertical = 48
	var split_before: bool = bool(ds.get(&"split_view_enabled")) if ds != null else false
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_1, KEY_1, true))
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_BACKSLASH, KEY_BACKSLASH, true))
	var split_after: bool = bool(ds.get(&"split_view_enabled")) if ds != null else false
	check_fn.call(
		sc_dlg.visible and tab_container.current_tab == 2 and split_after == split_before,
		"Open ShortcutHelpDialog blocks non-toggle global shortcuts (tab switch and split toggle)"
	)

	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_F1))
	FocusLifecycleCls._restore_modal_focus_deferred(weakref(trig_1), weakref(fb_1), weakref(vp))
	check_fn.call(
		not sc_dlg.visible
		and filter_edit.text == "zoom"
		and scroll.scroll_vertical == 48
		and vp.gui_get_focus_owner() == trigger_btn,
		"Pressing F1 while open closes ShortcutHelpDialog without reset and restores focus"
	)

	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_SLASH, KEY_SLASH, true))
	var trig_2: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	var fb_2: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var opened_by_slash: bool = sc_dlg.visible and filter_edit.text.is_empty()
	filter_edit.text = "save"
	scroll.scroll_vertical = 32
	main_inst.call(&"_unhandled_key_input", _make_key_event(KEY_SLASH, KEY_SLASH, true))
	FocusLifecycleCls._restore_modal_focus_deferred(weakref(trig_2), weakref(fb_2), weakref(vp))
	check_fn.call(
		opened_by_slash
		and not sc_dlg.visible
		and filter_edit.text == "save"
		and scroll.scroll_vertical == 32
		and vp.gui_get_focus_owner() == trigger_btn,
		"Ctrl+/ toggles ShortcutHelpDialog open and closed without resetting filter or scroll"
	)

	var cur_owner: Control = vp.gui_get_focus_owner()
	if cur_owner != null:
		cur_owner.release_focus()
	main_inst.call(&"_open_shortcut_help")
	var fb_3: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	sc_dlg.confirmed.emit()
	sc_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(null, weakref(fb_3), weakref(vp))
	check_fn.call(
		not sc_dlg.visible and vp.gui_get_focus_owner() == shortcuts_btn,
		"Closing ShortcutHelpDialog via OK with no trigger falls back to _shortcuts_btn"
	)

	shortcuts_btn.grab_focus()
	main_inst.call(&"_open_shortcut_help")
	var trig_4: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	var fb_4: Control = _deref_meta_control(sc_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	sc_dlg.canceled.emit()
	sc_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(weakref(trig_4), weakref(fb_4), weakref(vp))
	check_fn.call(
		not sc_dlg.visible and vp.gui_get_focus_owner() == shortcuts_btn,
		"Closing ShortcutHelpDialog via Escape restores focus to _shortcuts_btn"
	)
