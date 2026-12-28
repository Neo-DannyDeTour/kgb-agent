extends RefCounted
## Smoke checks for FocusLifecycle helper, dialog Enter wiring, and picker focus restoration.

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")


static func _test_focus_lifecycle(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if main_res is PackedScene:
		var main_packed: PackedScene = main_res
		var main_inst: Node = main_packed.instantiate()
		root.add_child(main_inst)
		var nav_row: Node = main_inst.find_child("NavRow", true, false)
		var neighbors_ok: bool = nav_row != null and nav_row.get_child_count() == 9
		if neighbors_ok:
			for child: Node in nav_row.get_children():
				if child is Button:
					var btn: Button = child
					if btn.focus_neighbor_left.is_empty() or btn.focus_neighbor_right.is_empty():
						neighbors_ok = false
		check_fn.call(neighbors_ok, "NavRow wires focus_neighbor_left/right across all 9 buttons")
		root.remove_child(main_inst)
		main_inst.free()
	else:
		check_fn.call(false, "main.tscn failed to load for focus check")

	var box: VBoxContainer = VBoxContainer.new()
	root.add_child(box)
	var b1: Button = Button.new()
	var b2: Button = Button.new()
	FocusLifecycleCls.tag_list_control(b1, "item_1", "edit")
	FocusLifecycleCls.tag_list_control(b2, "item_2", "delete")
	box.add_child(b1)
	box.add_child(b2)
	b2.grab_focus()
	var state: Dictionary = FocusLifecycleCls.capture_list_focus(box)
	check_fn.call(
		bool(state.get("had_focus", false))
		and str(state.get("key", "")) == "item_2"
		and str(state.get("role", "")) == "delete"
		and int(state.get("index", -1)) == 1,
		"FocusLifecycle.capture_list_focus records key, role, and index"
	)
	check_fn.call(
		FocusLifecycleCls.find_first_focusable(box) == b1,
		"FocusLifecycle.find_first_focusable finds first visible enabled button"
	)

	var btn_none: Button = Button.new()
	btn_none.focus_mode = Control.FOCUS_NONE
	var btn_click: Button = Button.new()
	btn_click.focus_mode = Control.FOCUS_CLICK
	var btn_a11y: MenuButton = MenuButton.new()
	btn_a11y.focus_mode = Control.FOCUS_ACCESSIBILITY
	var btn_menu_all: MenuButton = MenuButton.new()
	btn_menu_all.focus_mode = Control.FOCUS_ALL
	var mode_box: VBoxContainer = VBoxContainer.new()
	root.add_child(mode_box)
	mode_box.add_child(btn_none)
	mode_box.add_child(btn_click)
	mode_box.add_child(btn_a11y)
	mode_box.add_child(btn_menu_all)
	check_fn.call(
		not FocusLifecycleCls.is_focusable(btn_none)
		and not FocusLifecycleCls.is_focusable(btn_click)
		and not FocusLifecycleCls.is_focusable(btn_a11y)
		and FocusLifecycleCls.is_focusable(btn_menu_all),
		"FocusLifecycle.is_focusable rejects FOCUS_NONE/FOCUS_CLICK/FOCUS_ACCESSIBILITY and accepts FOCUS_ALL"
	)
	check_fn.call(
		FocusLifecycleCls.find_first_focusable(mode_box) == btn_menu_all,
		"FocusLifecycle.find_first_focusable skips non-FOCUS_ALL controls and finds FOCUS_ALL MenuButton"
	)

	# Modal close restoration skips FOCUS_ACCESSIBILITY/FOCUS_CLICK triggers and falls back to FOCUS_ALL.
	var cur_owner: Control = mode_box.get_viewport().gui_get_focus_owner()
	if cur_owner != null:
		cur_owner.release_focus()
	FocusLifecycleCls._restore_modal_focus_deferred(
		weakref(btn_a11y), weakref(btn_menu_all), weakref(mode_box.get_viewport())
	)
	var restored_from_a11y: bool = mode_box.get_viewport().gui_get_focus_owner() == btn_menu_all
	btn_menu_all.release_focus()
	FocusLifecycleCls._restore_modal_focus_deferred(
		weakref(btn_click), weakref(btn_menu_all), weakref(mode_box.get_viewport())
	)
	var restored_from_click: bool = mode_box.get_viewport().gui_get_focus_owner() == btn_menu_all
	check_fn.call(
		restored_from_a11y and restored_from_click,
		"FocusLifecycle._restore_modal_focus_deferred skips FOCUS_ACCESSIBILITY/FOCUS_CLICK and falls back to FOCUS_ALL"
	)

	# List rebuild restoration skips tagged non-FOCUS_ALL controls and picks FOCUS_ALL control.
	FocusLifecycleCls.tag_list_control(btn_a11y, "row_1", "export")
	FocusLifecycleCls.tag_list_control(btn_click, "row_1", "click_only")
	FocusLifecycleCls.tag_list_control(btn_menu_all, "row_1", "more")
	btn_menu_all.release_focus()
	FocusLifecycleCls._restore_list_focus_deferred(
		weakref(mode_box),
		{"had_focus": true, "key": "row_1", "role": "export", "index": 0},
		weakref(b1)
	)
	check_fn.call(
		mode_box.get_viewport().gui_get_focus_owner() == btn_menu_all,
		"FocusLifecycle._restore_list_focus_deferred skips FOCUS_ACCESSIBILITY/FOCUS_CLICK tagged controls"
	)
	root.remove_child(mode_box)
	mode_box.free()
	root.remove_child(box)
	box.free()

	_test_register_dialog_line_edits(root, check_fn)
	_test_screenplay_steering_and_imports(root, check_fn)
	_test_projects_import_modals(root, check_fn)
	_test_projects_card_menubutton_focus(root, check_fn)
	_test_entity_tag_picker_keys_and_focus(root, check_fn)
	_test_beat_slot_dialog_picker_and_chips(root, check_fn)
	_test_entity_registry_panel_focus(root, check_fn)
	_test_beat_links_editor_focus_and_layout(root, check_fn)
	_test_sub_view_focus_handoff(root, check_fn)


static func _make_key_event(keycode: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	return ev


static func _has_dialog_enter_conn(le: LineEdit, dlg: AcceptDialog) -> bool:
	if le == null or dlg == null:
		return false
	for conn_var: Variant in le.text_submitted.get_connections():
		if conn_var is Dictionary:
			var cb_var: Variant = (conn_var as Dictionary).get("callable")
			if cb_var is Callable:
				var cb: Callable = cb_var
				if cb.get_object() == dlg and str(cb.get_method()).ends_with("_text_submitted"):
					return true
	return false


static func _all_registered(dlg: AcceptDialog, edits: Array) -> bool:
	if dlg == null or edits.is_empty():
		return false
	for item_var: Variant in edits:
		if not (item_var is LineEdit) or not _has_dialog_enter_conn(item_var as LineEdit, dlg):
			return false
	return true


static func _find_tagged_button(root: Node, item_key: String, role: String) -> Button:
	if root == null or not is_instance_valid(root) or root.is_queued_for_deletion():
		return null
	if root is Button:
		var btn: Button = root
		var key_ok: bool = str(btn.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == item_key
		var role_ok: bool = str(btn.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == role
		if key_ok and role_ok:
			return btn
	for child: Node in root.get_children():
		var found: Button = _find_tagged_button(child, item_key, role)
		if found != null:
			return found
	return null


static func _test_register_dialog_line_edits(root: Node, check_fn: Callable) -> void:
	var dlg: ConfirmationDialog = ConfirmationDialog.new()
	var le1: LineEdit = LineEdit.new()
	var le2: LineEdit = LineEdit.new()
	var btn: Button = Button.new()
	dlg.add_child(le1)
	dlg.add_child(le2)
	dlg.add_child(btn)
	root.add_child(dlg)
	FocusLifecycleCls.register_dialog_line_edits(null, [le1])
	FocusLifecycleCls.register_dialog_line_edits(dlg, [le1, null, btn, le2])
	check_fn.call(
		_all_registered(dlg, [le1, le2]),
		"FocusLifecycle.register_dialog_line_edits registers LineEdits and ignores invalid items"
	)
	root.remove_child(dlg)
	dlg.free()

	var bible_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/game_bible_cards_panel.gd") as GDScript
	)
	var bible_panel: Control = bible_cls.new()
	root.add_child(bible_panel)
	var bible_dlg: ConfirmationDialog = bible_panel.get(&"_edit_dialog") as ConfirmationDialog
	check_fn.call(
		_all_registered(bible_dlg, [
			bible_panel.get(&"_name_edit"),
			bible_panel.get(&"_role_edit"),
			bible_panel.get(&"_slug_edit"),
			bible_panel.get(&"_aliases_edit")
		]),
		"GameBibleCardsPanel registers all four _edit_dialog LineEdits for Enter"
	)
	root.remove_child(bible_panel)
	bible_panel.free()

	var sp_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sp_res is PackedScene:
		var sp_inst: Node = (sp_res as PackedScene).instantiate()
		root.add_child(sp_inst)
		var tp_dlg: ConfirmationDialog = sp_inst.get(&"_tp_dialog") as ConfirmationDialog
		check_fn.call(
			_all_registered(tp_dlg, [
				sp_inst.get(&"_tp_title_edit"),
				sp_inst.get(&"_tp_credit_edit"),
				sp_inst.get(&"_tp_author_edit"),
				sp_inst.get(&"_tp_source_edit"),
				sp_inst.get(&"_tp_date_edit"),
				sp_inst.get(&"_tp_contact_edit"),
				sp_inst.get(&"_tp_copyright_edit"),
				sp_inst.get(&"_tp_notes_edit")
			]),
			"ScreenplayTab TitlePageDialog registers all eight LineEdits for Enter"
		)
		root.remove_child(sp_inst)
		sp_inst.free()

	var tl_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if tl_res is PackedScene:
		var tl_inst: Node = (tl_res as PackedScene).instantiate()
		root.add_child(tl_inst)
		var new_dlg: ConfirmationDialog = tl_inst.get(&"_new_dialog") as ConfirmationDialog
		check_fn.call(
			_all_registered(new_dlg, [
				tl_inst.get(&"_dlg_id_edit"),
				tl_inst.get(&"_dlg_title_edit"),
				tl_inst.get(&"_dlg_author_edit"),
				tl_inst.get(&"_dlg_url_edit"),
				tl_inst.get(&"_dlg_local_edit")
			]),
			"BeatTimelineEditor NewBreakdownDialog registers all five LineEdits for Enter"
		)
		root.remove_child(tl_inst)
		tl_inst.free()


static func _deref_meta_control(node: Node, meta_key: StringName) -> Control:
	if node == null or not node.has_meta(meta_key):
		return null
	var ref_var: Variant = node.get_meta(meta_key, null)
	if ref_var is WeakRef:
		var obj_var: Variant = (ref_var as WeakRef).get_ref()
		if obj_var is Control and is_instance_valid(obj_var):
			return obj_var as Control
	return null


static func _test_screenplay_steering_and_imports(root: Node, check_fn: Callable) -> void:
	var sp_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if not (sp_res is PackedScene):
		check_fn.call(false, "screenplay_tab.tscn failed to load for steering/import check")
		return
	var sp_inst: Control = (sp_res as PackedScene).instantiate() as Control
	root.add_child(sp_inst)
	var steer_edit: LineEdit = sp_inst.get(&"_steering_note_edit") as LineEdit
	var steer_drawer: PanelContainer = sp_inst.get(&"_ai_steering_drawer") as PanelContainer
	var steer_btn: Button = sp_inst.get(&"_ai_steer_toggle_btn") as Button
	var import_btn: Button = sp_inst.get(&"_import_btn") as Button
	var import_dlg: FileDialog = sp_inst.get(&"_import_dialog") as FileDialog
	var search_edit: LineEdit = sp_inst.get(&"_search_edit") as LineEdit

	var submit_cb: Callable = Callable(sp_inst, &"_on_steering_note_submitted")
	check_fn.call(
		steer_edit != null and steer_edit.text_submitted.is_connected(submit_cb),
		"ScreenplayTab connects _steering_note_edit.text_submitted to _on_steering_note_submitted"
	)

	var sample_beat: Dictionary = {
		"chapter_id": "ch_1",
		"chapter_title": "Chapter 1",
		"coord": "0_0_0",
		"seq_code": "0010",
		"custom_title": "Opening",
		"beat_ids": [1]
	}
	var sample_proj: Dictionary = {
		"id": "focus_test_proj",
		"title": "Focus Test",
		"active_chapter_id": "ch_1",
		"bible": {},
		"chapters": [{"id": "ch_1", "title": "Chapter 1", "grid": {}}],
		"script": {"title_page": {}, "beats": {}}
	}
	sp_inst.set(&"_project", sample_proj)
	sp_inst.set(&"_current_beat", sample_beat)
	sp_inst.call(&"_set_editor_enabled", true)

	sp_inst.call(&"_on_ai_steer_toggled", true)
	check_fn.call(
		steer_drawer.visible and FocusLifecycleCls.is_focusable(steer_edit),
		"ScreenplayTab _on_ai_steer_toggled(true) reveals drawer with focusable SteeringNoteEdit"
	)
	steer_edit.grab_focus()
	sp_inst.set(&"_ai_draft_active", true)
	sp_inst.set(&"_ai_draft_key", "guard_sentinel")
	steer_edit.text_submitted.emit("Keep tension tight")
	check_fn.call(
		bool(sp_inst.get(&"_ai_draft_active"))
		and str(sp_inst.get(&"_ai_draft_key")) == "guard_sentinel",
		"ScreenplayTab SteeringNoteEdit Enter preserves _ai_draft_active guard"
	)
	sp_inst.set(&"_ai_draft_active", false)

	sp_inst.call(&"_on_ai_steer_toggled", false)
	check_fn.call(
		not steer_drawer.visible and FocusLifecycleCls.is_focusable(steer_btn),
		"ScreenplayTab _on_ai_steer_toggled(false) hides drawer with focusable toggle button"
	)

	import_btn.grab_focus()
	sp_inst.call(&"_on_import_pressed")
	var sp_fb: Control = _deref_meta_control(import_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var sp_trig: Control = _deref_meta_control(import_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	check_fn.call(
		bool(import_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
		and bool(import_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and sp_fb == import_btn and sp_trig == import_btn,
		"ScreenplayTab _on_import_pressed opens ImportFileDialog via FocusLifecycle.open_modal"
	)
	search_edit.grab_focus()
	import_dlg.canceled.emit()
	import_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(
		weakref(sp_trig), weakref(sp_fb), weakref(sp_inst.get_viewport())
	)
	check_fn.call(
		not bool(import_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and sp_inst.get_viewport().gui_get_focus_owner() == import_btn,
		"ScreenplayTab ImportFileDialog cancel restores focus to _import_btn"
	)

	var export_menu_btn: MenuButton = sp_inst.get(&"_export_menu_btn") as MenuButton
	var pdf_dlg: AcceptDialog = sp_inst.get(&"_pdf_export_dialog") as AcceptDialog
	check_fn.call(
		export_menu_btn != null
		and export_menu_btn.focus_mode == Control.FOCUS_ALL
		and FocusLifecycleCls.is_focusable(export_menu_btn),
		"ScreenplayTab ExportPdfBtn MenuButton uses FOCUS_ALL and is keyboard-focusable"
	)
	if export_menu_btn != null and pdf_dlg != null:
		export_menu_btn.grab_focus()
		sp_inst.call(&"_on_export_pdf_pressed")
		var pdf_fb: Control = _deref_meta_control(pdf_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
		var pdf_trig: Control = _deref_meta_control(pdf_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
		search_edit.grab_focus()
		pdf_dlg.canceled.emit()
		pdf_dlg.hide()
		FocusLifecycleCls._restore_modal_focus_deferred(
			weakref(pdf_trig), weakref(pdf_fb), weakref(sp_inst.get_viewport())
		)
		check_fn.call(
			not bool(pdf_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
			and pdf_fb == export_menu_btn
			and sp_inst.get_viewport().gui_get_focus_owner() == export_menu_btn,
			"ScreenplayTab PDF export dialog close restores keyboard focus to ExportPdfBtn"
		)

	root.remove_child(sp_inst)
	sp_inst.free()


static func _test_projects_import_modals(root: Node, check_fn: Callable) -> void:
	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (pt_res is PackedScene):
		check_fn.call(false, "projects_tab.tscn failed to load for import modal check")
		return
	var pt_inst: Control = (pt_res as PackedScene).instantiate() as Control
	root.add_child(pt_inst)
	var import_btn: Button = pt_inst.get(&"_import_btn") as Button
	var search_edit: LineEdit = pt_inst.get(&"_search_edit") as LineEdit
	var import_dlg: FileDialog = pt_inst.get(&"_import_dialog") as FileDialog
	var preview_dlg: ConfirmationDialog = pt_inst.get(&"_import_preview_dialog") as ConfirmationDialog
	var preview_txt: RichTextLabel = pt_inst.get(&"_import_preview_text") as RichTextLabel

	import_btn.grab_focus()
	pt_inst.call(&"_on_import_project_pressed")
	var pt_fb: Control = _deref_meta_control(import_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var pt_trig: Control = _deref_meta_control(import_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	check_fn.call(
		bool(import_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
		and bool(import_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and pt_fb == import_btn and pt_trig == import_btn,
		"ProjectsTab _on_import_project_pressed opens ImportProjectDialog via FocusLifecycle"
	)
	search_edit.grab_focus()
	import_dlg.canceled.emit()
	import_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(
		weakref(pt_trig), weakref(pt_fb), weakref(pt_inst.get_viewport())
	)
	check_fn.call(
		not bool(import_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and pt_inst.get_viewport().gui_get_focus_owner() == import_btn,
		"ProjectsTab ImportProjectDialog cancel restores focus to _import_btn"
	)

	var tmp_path: String = "user://_tmp_focus_preview_test.fountain"
	var abs_path: String = ProjectSettings.globalize_path(tmp_path)
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_string("Title: Focus Smoke\n\nINT. LAB - DAY\n\nA beat plays.\n")
		f.close()
	import_btn.grab_focus()
	pt_inst.call(&"_on_import_file_selected", abs_path)
	var pv_fb: Control = _deref_meta_control(preview_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var pv_trig: Control = _deref_meta_control(preview_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	FocusLifecycleCls._focus_modal_initial(
		weakref(preview_dlg), weakref(preview_dlg.get_ok_button())
	)
	check_fn.call(
		preview_dlg.visible
		and bool(preview_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
		and bool(preview_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and pv_fb == import_btn and pv_trig == import_btn
		and preview_dlg.gui_get_focus_owner() == preview_dlg.get_ok_button(),
		"ProjectsTab ImportPreviewDialog opens via FocusLifecycle with OK focused"
	)
	check_fn.call(
		preview_txt != null
		and preview_txt.focus_mode == Control.FOCUS_ALL
		and FocusLifecycleCls.is_focusable(preview_txt),
		"ProjectsTab ImportPreviewDialog/PreviewText remains Tab-focusable for keyboard scrolling"
	)
	search_edit.grab_focus()
	preview_dlg.canceled.emit()
	preview_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(
		weakref(pv_trig), weakref(pv_fb), weakref(pt_inst.get_viewport())
	)
	check_fn.call(
		not bool(preview_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and pt_inst.get_viewport().gui_get_focus_owner() == import_btn,
		"ProjectsTab ImportPreviewDialog cancel restores focus to _import_btn"
	)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)

	root.remove_child(pt_inst)
	pt_inst.free()


static func _test_projects_card_menubutton_focus(root: Node, check_fn: Callable) -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if ds == null or not (pt_res is PackedScene):
		check_fn.call(false, "ProjectsTab MenuButton focus check requires DataStore and projects_tab.tscn")
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	var created: Dictionary = ds.call(
		&"create_project", "__FocusMenuBtnProj", 3, 3, 4, "Focus menu test", "Chapter 1"
	) as Dictionary
	var pid: String = str(created.get("id", ""))
	var pt_inst: Control = (pt_res as PackedScene).instantiate() as Control
	root.add_child(pt_inst)
	pt_inst.call(&"_refresh_projects_list")
	var projects_list: VBoxContainer = pt_inst.get(&"_projects_list") as VBoxContainer
	var search_edit: LineEdit = pt_inst.get(&"_search_edit") as LineEdit
	var exp_btn: Button = _find_tagged_button(projects_list, pid, "export")
	var more_btn: Button = _find_tagged_button(projects_list, pid, "more")
	check_fn.call(
		exp_btn is MenuButton
		and exp_btn.focus_mode == Control.FOCUS_ALL
		and FocusLifecycleCls.is_focusable(exp_btn)
		and more_btn is MenuButton
		and more_btn.focus_mode == Control.FOCUS_ALL
		and FocusLifecycleCls.is_focusable(more_btn),
		"ProjectsTab card ExportMenuBtn and MoreActionsBtn use FOCUS_ALL and are keyboard-focusable"
	)
	if exp_btn != null and more_btn != null:
		exp_btn.grab_focus()
		var st_exp: Dictionary = FocusLifecycleCls.capture_list_focus(projects_list)
		pt_inst.call(&"_refresh_projects_list")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(projects_list), st_exp, weakref(search_edit)
		)
		var exp_rebuilt: Button = _find_tagged_button(projects_list, pid, "export")
		check_fn.call(
			exp_rebuilt != null and pt_inst.get_viewport().gui_get_focus_owner() == exp_rebuilt,
			"ProjectsTab card list rebuild restores keyboard focus to ExportMenuBtn role"
		)

		var more_before: Button = _find_tagged_button(projects_list, pid, "more")
		if more_before != null:
			more_before.grab_focus()
		var st_more: Dictionary = FocusLifecycleCls.capture_list_focus(projects_list)
		pt_inst.call(&"_refresh_projects_list")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(projects_list), st_more, weakref(search_edit)
		)
		var more_rebuilt: Button = _find_tagged_button(projects_list, pid, "more")
		check_fn.call(
			more_rebuilt != null and pt_inst.get_viewport().gui_get_focus_owner() == more_rebuilt,
			"ProjectsTab card list rebuild restores keyboard focus to MoreActionsBtn role"
		)
	root.remove_child(pt_inst)
	pt_inst.free()
	ds.call(&"delete_project", pid)
	ds.call(&"set_active_project", prev_active)


static func _test_entity_tag_picker_keys_and_focus(root: Node, check_fn: Callable) -> void:
	var picker_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/entity_tag_picker.gd") as GDScript
	)
	var picker: VBoxContainer = picker_cls.new()
	root.add_child(picker)
	var ents: Array = [
		{"id": "c1", "type": "character", "display_name": "Alice", "slug": "alice"},
		{"id": "c2", "type": "character", "display_name": "Bob", "slug": "bob"}
	]
	picker.call(&"setup", ents, {"character_ids": ["c1", "c2"]})
	var search_edit: LineEdit = picker.get(&"_search_edit") as LineEdit
	var entity_list: ItemList = picker.get(&"_entity_list") as ItemList
	var chips_flow: HFlowContainer = picker.get(&"_chips_flow") as HFlowContainer

	picker.call(&"_on_search_gui_input", _make_key_event(KEY_DOWN))
	var sel_0: PackedInt32Array = entity_list.get_selected_items()
	picker.call(&"_on_search_gui_input", _make_key_event(KEY_DOWN))
	var sel_1: PackedInt32Array = entity_list.get_selected_items()
	picker.call(&"_on_search_gui_input", _make_key_event(KEY_UP))
	var sel_back: PackedInt32Array = entity_list.get_selected_items()
	check_fn.call(
		entity_list.visible
		and sel_0.size() == 1 and sel_0[0] == 0
		and sel_1.size() == 1 and sel_1[0] == 1
		and sel_back.size() == 1 and sel_back[0] == 0,
		"EntityTagPicker _search_edit opens and navigates _entity_list with Down/Up"
	)

	picker.set(&"_list_expanded", true)
	picker.call(&"_on_search_gui_input", _make_key_event(KEY_ESCAPE))
	check_fn.call(
		not entity_list.visible and not bool(picker.get(&"_list_expanded")),
		"EntityTagPicker _search_edit collapses _entity_list on Escape"
	)

	var rm1: Button = _find_tagged_button(chips_flow, "character_ids:c1", "remove")
	var rm2: Button = _find_tagged_button(chips_flow, "character_ids:c2", "remove")
	check_fn.call(rm1 != null and rm2 != null, "EntityTagPicker tags chip remove buttons")
	if rm1 != null:
		rm1.grab_focus()
		var st1: Dictionary = FocusLifecycleCls.capture_list_focus(chips_flow)
		picker.call(&"_on_remove_chip", "character_ids", "c1")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(chips_flow), st1, weakref(search_edit)
		)
		var next_rm: Button = _find_tagged_button(chips_flow, "character_ids:c2", "remove")
		check_fn.call(
			next_rm != null and picker.get_viewport().gui_get_focus_owner() == next_rm,
			"EntityTagPicker chip removal restores focus to remaining chip remove button"
		)
		var st2: Dictionary = FocusLifecycleCls.capture_list_focus(chips_flow)
		picker.call(&"_on_remove_chip", "character_ids", "c2")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(chips_flow), st2, weakref(search_edit)
		)
		check_fn.call(
			picker.get_viewport().gui_get_focus_owner() == search_edit,
			"EntityTagPicker last chip removal falls back to _search_edit"
		)
	root.remove_child(picker)
	picker.free()


static func _test_beat_slot_dialog_picker_and_chips(root: Node, check_fn: Callable) -> void:
	var bsd_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var dlg: ConfirmationDialog = bsd_cls.new()
	root.add_child(dlg)
	var seq_edit: LineEdit = dlg.get(&"_seq_edit") as LineEdit
	var custom_edit: LineEdit = dlg.get(&"_custom_title_edit") as LineEdit
	var beat_input: LineEdit = dlg.get(&"_beat_input") as LineEdit
	var beat_list: ItemList = dlg.get(&"_beat_list") as ItemList
	var chips_flow: HFlowContainer = dlg.get(&"_chips_flow") as HFlowContainer
	var entity_picker: Node = dlg.get(&"_entity_picker") as Node
	var entity_search: LineEdit = (
		entity_picker.get(&"_search_edit") as LineEdit if entity_picker != null else null
	)
	check_fn.call(
		_all_registered(dlg, [seq_edit, custom_edit])
		and not _has_dialog_enter_conn(beat_input, dlg)
		and not _has_dialog_enter_conn(entity_search, dlg),
		"BeatSlotDialog registers _seq_edit/_custom_title_edit and excludes picker inputs"
	)

	dlg.call(&"_update_picker_list", "")
	dlg.set(&"_catalog_expanded", true)
	beat_list.visible = true
	dlg.call(&"_on_beat_input_gui_input", _make_key_event(KEY_ESCAPE))
	check_fn.call(
		not beat_list.visible and not bool(dlg.get(&"_catalog_expanded")),
		"BeatSlotDialog _beat_input collapses _beat_list on Escape"
	)

	var sel_ids: Array[int] = [1, 2]
	dlg.set(&"_selected_ids", sel_ids)
	dlg.call(&"_rebuild_chips")
	var rm1: Button = _find_tagged_button(chips_flow, "1", "remove")
	var rm2: Button = _find_tagged_button(chips_flow, "2", "remove")
	check_fn.call(rm1 != null and rm2 != null, "BeatSlotDialog tags chip remove buttons")
	if rm1 != null:
		dlg.popup_centered()
		rm1.grab_focus()
		var st1: Dictionary = FocusLifecycleCls.capture_list_focus(chips_flow)
		dlg.call(&"_on_remove_chip_pressed", 1)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(chips_flow), st1, weakref(beat_input)
		)
		var next_rm: Button = _find_tagged_button(chips_flow, "2", "remove")
		check_fn.call(
			next_rm != null and dlg.gui_get_focus_owner() == next_rm,
			"BeatSlotDialog chip removal restores focus to next chip remove button"
		)
		var st2: Dictionary = FocusLifecycleCls.capture_list_focus(chips_flow)
		dlg.call(&"_on_remove_chip_pressed", 2)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(chips_flow), st2, weakref(beat_input)
		)
		check_fn.call(
			dlg.gui_get_focus_owner() == beat_input,
			"BeatSlotDialog last chip removal falls back to _beat_input"
		)
		dlg.hide()
	root.remove_child(dlg)
	dlg.free()


static func _test_entity_registry_panel_focus(root: Node, check_fn: Callable) -> void:
	var reg_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/entity_registry_panel.gd") as GDScript
	)
	var panel: PanelContainer = reg_cls.new()
	root.add_child(panel)
	var edit_dlg: ConfirmationDialog = panel.get(&"_edit_dialog") as ConfirmationDialog
	check_fn.call(
		_all_registered(edit_dlg, [
			panel.get(&"_name_edit"),
			panel.get(&"_slug_edit"),
			panel.get(&"_aliases_edit"),
			panel.get(&"_summary_edit")
		]),
		"EntityRegistryPanel registers all four _edit_dialog LineEdits for Enter"
	)

	var entities: Array = [
		{"id": "e1", "type": "character", "display_name": "Hero", "slug": "hero"},
		{"id": "e2", "type": "location", "display_name": "Bunker", "slug": "bunker"}
	]
	var project: Dictionary = {"bible": {"entities": entities}}
	panel.call(&"set_project", project)
	var list_vbox: VBoxContainer = panel.get(&"_list_vbox") as VBoxContainer
	var search_edit: LineEdit = panel.get(&"_search_edit") as LineEdit
	var del1: Button = _find_tagged_button(list_vbox, "e1", "delete")
	var edit1: Button = _find_tagged_button(list_vbox, "e1", "edit")
	check_fn.call(del1 != null and edit1 != null, "EntityRegistryPanel tags row edit/delete buttons")
	if del1 != null:
		del1.grab_focus()
		var st_same: Dictionary = FocusLifecycleCls.capture_list_focus(list_vbox)
		panel.call(&"_refresh_list")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(list_vbox), st_same, weakref(search_edit)
		)
		var del1_new: Button = _find_tagged_button(list_vbox, "e1", "delete")
		check_fn.call(
			del1_new != null and panel.get_viewport().gui_get_focus_owner() == del1_new,
			"EntityRegistryPanel _refresh_list restores focus to same entity action"
		)
		var st_adj: Dictionary = FocusLifecycleCls.capture_list_focus(list_vbox)
		entities.remove_at(0)
		panel.call(&"_refresh_list")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(list_vbox), st_adj, weakref(search_edit)
		)
		var del2_new: Button = _find_tagged_button(list_vbox, "e2", "delete")
		check_fn.call(
			del2_new != null and panel.get_viewport().gui_get_focus_owner() == del2_new,
			"EntityRegistryPanel _refresh_list restores focus to adjacent row after deletion"
		)
		var st_empty: Dictionary = FocusLifecycleCls.capture_list_focus(list_vbox)
		entities.clear()
		panel.call(&"_refresh_list")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(list_vbox), st_empty, weakref(search_edit)
		)
		check_fn.call(
			panel.get_viewport().gui_get_focus_owner() == search_edit,
			"EntityRegistryPanel _refresh_list falls back to _search_edit when list is empty"
		)
	root.remove_child(panel)
	panel.free()


static func _test_beat_links_editor_focus_and_layout(root: Node, check_fn: Callable) -> void:
	var ble_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_links_editor.gd") as GDScript
	var editor: VBoxContainer = ble_cls.new()
	root.add_child(editor)

	var long_title: String = (
		"An Extraordinarily Long Beat Heading That Would Otherwise Expand OptionButton Past Dialog"
	)
	var proj: Dictionary = {
		"chapters": [{
			"id": "ch_1",
			"number": 1,
			"title": "Chapter 1",
			"matrix": {
				"acts": 1,
				"rows": 1,
				"cols": 2,
				"cells": {
					"a0_r0_c0": {
						"beat_uid": "b_1",
						"seq_code": "0100",
						"custom_title": long_title,
						"beat_ids": [1]
					},
					"a0_r0_c1": {
						"beat_uid": "b_2",
						"seq_code": "0110",
						"custom_title": "Short Target",
						"beat_ids": [2]
					}
				}
			}
		}]
	}
	var dup_links: Array = [
		{"target": "ch_1::b_1", "label": "First", "condition": ""},
		{"target": "ch_1::b_1", "label": "Second", "condition": ""}
	]
	editor.call(&"setup", proj, "ch_1", "b_0", dup_links)
	var rows_vbox: VBoxContainer = editor.get(&"_rows_vbox") as VBoxContainer
	var add_btn: Button = editor.get(&"_add_btn") as Button
	var filter_edit: LineEdit = editor.get(&"_filter_edit") as LineEdit
	var raw_links: Array = editor.get(&"_links") as Array
	var k0: String = str((raw_links[0] as Dictionary).get("_row_key", ""))
	var k1: String = str((raw_links[1] as Dictionary).get("_row_key", ""))
	check_fn.call(
		not k0.is_empty() and not k1.is_empty() and k0 != k1,
		"BeatLinksEditor assigns unique row keys even for duplicate target beats"
	)

	var opt0: OptionButton = _find_tagged_button(rows_vbox, k0, "target") as OptionButton
	var opt1: OptionButton = _find_tagged_button(rows_vbox, k1, "target") as OptionButton
	check_fn.call(
		opt0 != null and opt1 != null
		and not opt0.fit_to_longest_item and not opt1.fit_to_longest_item,
		"BeatLinksEditor sets target_opt.fit_to_longest_item = false to prevent overflow"
	)

	var up1: Button = _find_tagged_button(rows_vbox, k1, "move_up")
	check_fn.call(up1 != null and not up1.disabled, "BeatLinksEditor tags row 1 move_up button")
	if up1 != null:
		up1.grab_focus()
		var st_up: Dictionary = FocusLifecycleCls.capture_list_focus(rows_vbox)
		editor.call(&"move_link", 1, 0)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(rows_vbox), st_up, weakref(add_btn)
		)
		var focus_after_up: Control = editor.get_viewport().gui_get_focus_owner()
		check_fn.call(
			focus_after_up != null
			and rows_vbox.is_ancestor_of(focus_after_up)
			and str(focus_after_up.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == k1,
			"BeatLinksEditor move_link(1, 0) preserves focus inside moved row when up_btn disables"
		)

		var rm0: Button = _find_tagged_button(rows_vbox, k1, "remove")
		rm0.grab_focus()
		var st_rm1: Dictionary = FocusLifecycleCls.capture_list_focus(rows_vbox)
		editor.call(&"remove_link_at", 0)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(rows_vbox), st_rm1, weakref(add_btn)
		)
		var rem_rm: Button = _find_tagged_button(rows_vbox, k0, "remove")
		check_fn.call(
			rem_rm != null and editor.get_viewport().gui_get_focus_owner() == rem_rm,
			"BeatLinksEditor remove_link_at moves focus to adjacent row remove button"
		)

		var st_rm_last: Dictionary = FocusLifecycleCls.capture_list_focus(rows_vbox)
		editor.call(&"remove_link_at", 0)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(rows_vbox), st_rm_last, weakref(add_btn)
		)
		check_fn.call(
			editor.get_viewport().gui_get_focus_owner() == add_btn,
			"BeatLinksEditor removing last row falls back focus to _add_btn"
		)

	editor.call(&"add_link", "ch_1::b_1", "Back", "")
	filter_edit.grab_focus()
	editor.call(&"_on_filter_changed", "short")
	check_fn.call(
		editor.get_viewport().gui_get_focus_owner() == filter_edit,
		"BeatLinksEditor typing in _filter_edit keeps focus on _filter_edit"
	)

	root.remove_child(editor)
	editor.free()


static func _is_descendant_or_self(ancestor: Node, node: Node) -> bool:
	if ancestor == null or node == null:
		return false
	return node == ancestor or ancestor.is_ancestor_of(node)


static func _test_sub_view_focus_handoff(root: Node, check_fn: Callable) -> void:
	_test_propp_lab_sub_view_focus(root, check_fn)
	_test_beats_library_sub_view_focus(root, check_fn)
	_test_frameworks_sub_view_focus(root, check_fn)


static func _test_propp_lab_sub_view_focus(root: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/propp_lab_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "propp_lab_tab.tscn failed to load for sub-view focus check")
		return
	var external_btn: Button = Button.new()
	root.add_child(external_btn)
	var tab: Control = (res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var sub_tabs: TabContainer = tab.get(&"_sub_view_tabs") as TabContainer
	var clone_btn: Button = tab.get(&"_clone_formula_btn") as Button
	var vp: Viewport = tab.get_viewport()

	external_btn.grab_focus()
	tab.visible = false
	tab.call(&"_switch_sub_view", 1)
	check_fn.call(
		vp.gui_get_focus_owner() == external_btn,
		"ProppLabTab _switch_sub_view does not steal focus when parent tab is hidden"
	)

	tab.visible = true
	tab.call(&"_switch_sub_view", 1)
	clone_btn.grab_focus()
	tab.call(&"_on_clone_formula_pressed")
	var released_hidden: bool = vp.gui_get_focus_owner() != clone_btn
	var pane0: Control = sub_tabs.get_tab_control(0)
	FocusLifecycleCls._focus_view_deferred(weakref(pane0), null)
	var owner0: Control = vp.gui_get_focus_owner()
	check_fn.call(
		sub_tabs.current_tab == 0
		and released_hidden
		and FocusLifecycleCls.is_focusable(owner0)
		and _is_descendant_or_self(pane0, owner0),
		"ProppLabTab _on_clone_formula_pressed releases hidden focus and focuses PaletteView"
	)

	tab.call(&"_switch_sub_view", 2)
	var released_tab0: bool = vp.gui_get_focus_owner() != owner0
	var pane2: Control = sub_tabs.get_tab_control(2)
	FocusLifecycleCls._focus_view_deferred(weakref(pane2), null)
	var owner2: Control = vp.gui_get_focus_owner()
	check_fn.call(
		sub_tabs.current_tab == 2
		and released_tab0
		and FocusLifecycleCls.is_focusable(owner2)
		and _is_descendant_or_self(pane2, owner2),
		"ProppLabTab _switch_sub_view(2) releases hidden focus and focuses GuideView"
	)

	root.remove_child(tab)
	tab.free()
	root.remove_child(external_btn)
	external_btn.free()


static func _test_beats_library_sub_view_focus(root: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "beats_library_tab.tscn failed to load for sub-view focus check")
		return
	var tab: Control = (res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var sub_tabs: TabContainer = tab.get(&"_sub_view_tabs") as TabContainer
	var search_edit: LineEdit = tab.get(&"_search_edit") as LineEdit
	var vp: Viewport = tab.get_viewport()

	tab.call(&"_switch_sub_view", 1)
	var pane1: Control = sub_tabs.get_tab_control(1)
	var tl_ctrl: Control = FocusLifecycleCls.find_first_focusable(pane1)
	if tl_ctrl != null:
		tl_ctrl.grab_focus()
	tab.call(&"_on_open_beat_in_library", 1)
	var released_hidden: bool = tl_ctrl == null or vp.gui_get_focus_owner() != tl_ctrl
	var pane0: Control = sub_tabs.get_tab_control(0)
	FocusLifecycleCls._focus_view_deferred(weakref(pane0), null)
	var owner0: Control = vp.gui_get_focus_owner()
	check_fn.call(
		sub_tabs.current_tab == 0
		and released_hidden
		and FocusLifecycleCls.is_focusable(owner0)
		and _is_descendant_or_self(pane0, owner0),
		"BeatsLibraryTab _on_open_beat_in_library releases hidden focus and focuses CatalogView"
	)

	tab.call(&"_switch_sub_view", 2)
	var handled: bool = bool(tab.call(&"handle_shortcut_action", &"find"))
	check_fn.call(
		handled
		and sub_tabs.current_tab == 0
		and vp.gui_get_focus_owner() == search_edit,
		"BeatsLibraryTab handle_shortcut_action(find) switches to Catalog and focuses _search_edit"
	)

	root.remove_child(tab)
	tab.free()


static func _test_frameworks_sub_view_focus(root: Node, check_fn: Callable) -> void:
	var res: Resource = ResourceLoader.load("res://scenes/tabs/frameworks_lessons_tab.tscn")
	if not (res is PackedScene):
		check_fn.call(false, "frameworks_lessons_tab.tscn failed to load for sub-view focus check")
		return
	var tab: Control = (res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var sub_tabs: TabContainer = tab.get(&"_sub_view_tabs") as TabContainer
	var fw_search: LineEdit = tab.get(&"_framework_search_edit") as LineEdit
	var craft_btn: Button = tab.get(&"_craft_sub_btn") as Button
	var vp: Viewport = tab.get_viewport()

	fw_search.grab_focus()
	craft_btn.pressed.emit()
	var released_hidden: bool = vp.gui_get_focus_owner() != fw_search
	var pane1: Control = sub_tabs.get_tab_control(1)
	FocusLifecycleCls._focus_view_deferred(weakref(pane1), null)
	var owner1: Control = vp.gui_get_focus_owner()
	check_fn.call(
		sub_tabs.current_tab == 1
		and released_hidden
		and FocusLifecycleCls.is_focusable(owner1)
		and _is_descendant_or_self(pane1, owner1),
		"FrameworksLessonsTab sub-tab button releases hidden focus and focuses CraftView"
	)

	tab.call(&"_switch_sub_view", 3)
	var released_pane1: bool = vp.gui_get_focus_owner() != owner1
	var pane3: Control = sub_tabs.get_tab_control(3)
	FocusLifecycleCls._focus_view_deferred(weakref(pane3), null)
	var owner3: Control = vp.gui_get_focus_owner()
	check_fn.call(
		sub_tabs.current_tab == 3
		and released_pane1
		and FocusLifecycleCls.is_focusable(owner3)
		and _is_descendant_or_self(pane3, owner3),
		"FrameworksLessonsTab _switch_sub_view(3) releases hidden focus and focuses BooksView"
	)

	root.remove_child(tab)
	tab.free()

