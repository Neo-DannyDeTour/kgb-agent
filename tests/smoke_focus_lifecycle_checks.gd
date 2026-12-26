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
	root.remove_child(box)
	box.free()

	_test_register_dialog_line_edits(root, check_fn)
	_test_screenplay_steering_and_imports(root, check_fn)
	_test_projects_import_modals(root, check_fn)
	_test_entity_tag_picker_keys_and_focus(root, check_fn)
	_test_beat_slot_dialog_picker_and_chips(root, check_fn)
	_test_entity_registry_panel_focus(root, check_fn)
	_test_projects_modal_wrapping_and_quickstart(root, check_fn)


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


static func _test_projects_modal_wrapping_and_quickstart(
	root: Node,
	check_fn: Callable
) -> void:
	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (pt_res is PackedScene):
		check_fn.call(false, "projects_tab.tscn failed to load for modal/quickstart check")
		return
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	var orig_lang: String = str(ds.get(&"language")) if ds != null else "en"
	var orig_dismissed: bool = bool(ds.get(&"quick_start_dismissed")) if ds != null else false
	var root_win: Window = root.get_viewport() as Window
	var orig_root_size: Vector2i = root_win.size if root_win != null else Vector2i(1280, 720)
	var theme_res: Theme = ResourceLoader.load("res://resources/dark_pro_theme.tres") as Theme
	var holder: Control = Control.new()
	if theme_res != null:
		holder.theme = theme_res
	root.add_child(holder)
	var pt: Control = (pt_res as PackedScene).instantiate() as Control
	holder.add_child(pt)

	_check_modal_autowrap_and_clamping(root_win, pt, ds, check_fn)
	_check_freed_trigger_modal_recovery(pt, check_fn)
	_check_quickstart_dismiss_and_min_width(pt, ds, check_fn)

	if root_win != null:
		root_win.size = orig_root_size
	if ds != null:
		ds.call(&"set_language", orig_lang)
		ds.call(&"set_quick_start_dismissed", orig_dismissed)
	holder.remove_child(pt)
	pt.free()
	root.remove_child(holder)
	holder.free()


static func _check_modal_autowrap_and_clamping(
	root_win: Window,
	pt: Control,
	ds: Node,
	check_fn: Callable
) -> void:
	var reset_dlg: ConfirmationDialog = pt.get(&"_reset_starter_dialog") as ConfirmationDialog
	var preview_dlg: ConfirmationDialog = pt.get(&"_import_preview_dialog") as ConfirmationDialog
	var search_edit: LineEdit = pt.get(&"_search_edit") as LineEdit
	check_fn.call(
		reset_dlg != null and reset_dlg.dialog_autowrap,
		"ResetStarterConfirmDialog enables dialog_autowrap in projects_tab.tscn"
	)

	if root_win != null:
		root_win.size = Vector2i(400, 300)
	var max_w: int = int(floorf(400.0 * 0.90))
	var max_h: int = int(floorf(300.0 * 0.90))
	for lang: String in ["en", "ru"]:
		if ds != null:
			ds.call(&"set_language", lang)
		pt.call(&"_apply_localization")
		FocusLifecycleCls.open_modal(reset_dlg, reset_dlg.get_ok_button(), search_edit)
		check_fn.call(
			reset_dlg.dialog_autowrap
			and reset_dlg.size.x <= mini(440, max_w)
			and reset_dlg.size.y <= max_h,
			"ResetStarterConfirmDialog wraps and clamps to <=90%% viewport in %s" % lang.to_upper()
		)
		reset_dlg.hide()

	var dyn_dlg: ConfirmationDialog = ConfirmationDialog.new()
	dyn_dlg.size = Vector2i(520, 360)
	dyn_dlg.dialog_autowrap = false
	dyn_dlg.dialog_text = "A long confirmation body that should automatically wrap in open_modal."
	pt.add_child(dyn_dlg)
	FocusLifecycleCls.open_modal(dyn_dlg, dyn_dlg.get_ok_button(), search_edit)
	check_fn.call(
		dyn_dlg.dialog_autowrap and dyn_dlg.size.x <= max_w and dyn_dlg.size.y <= max_h,
		"FocusLifecycle.open_modal enables dialog_autowrap and clamps text ConfirmationDialog"
	)
	dyn_dlg.hide()
	pt.remove_child(dyn_dlg)
	dyn_dlg.free()

	preview_dlg.dialog_autowrap = false
	preview_dlg.dialog_text = ""
	FocusLifecycleCls.open_modal(
		preview_dlg, preview_dlg.get_ok_button(), search_edit, Vector2i(480, 280)
	)
	check_fn.call(
		not preview_dlg.dialog_autowrap
		and preview_dlg.size.x <= max_w
		and preview_dlg.size.y <= max_h,
		"FocusLifecycle.open_modal preserves dialog_autowrap=false on custom-child dialogs"
	)
	preview_dlg.hide()


static func _check_freed_trigger_modal_recovery(pt: Control, check_fn: Callable) -> void:
	var reset_dlg: ConfirmationDialog = pt.get(&"_reset_starter_dialog") as ConfirmationDialog
	var search_edit: LineEdit = pt.get(&"_search_edit") as LineEdit
	var card_btn: Button = pt.find_child("ResetStarterCardBtn", true, false) as Button
	check_fn.call(card_btn != null, "ProjectsTab exposes ResetStarterCardBtn for focus recovery")
	if card_btn != null:
		card_btn.grab_focus()
		card_btn.pressed.emit()
		var fb_ctrl: Control = _deref_meta_control(
			reset_dlg, FocusLifecycleCls.META_MODAL_FALLBACK
		)
		var trig_key: String = str(
			reset_dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER_KEY, "")
		)
		var trig_role: String = str(
			reset_dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER_ROLE, "")
		)
		check_fn.call(
			fb_ctrl == search_edit
			and not trig_key.is_empty()
			and trig_role == "reset_starter",
			"ResetStarterCardBtn captures item key/role and passes persistent _search_edit fallback"
		)
		pt.call(&"_refresh_projects_list")
		reset_dlg.hide()
		FocusLifecycleCls._restore_modal_focus_deferred(
			weakref(card_btn),
			weakref(search_edit),
			weakref(pt.get_viewport()),
			weakref(pt),
			trig_key,
			trig_role
		)
		var rebuilt_btn: Button = _find_tagged_button(pt, trig_key, "reset_starter")
		var owner: Control = pt.get_viewport().gui_get_focus_owner()
		check_fn.call(
			not FocusLifecycleCls.is_focusable(card_btn)
			and rebuilt_btn != null
			and rebuilt_btn != card_btn
			and owner == rebuilt_btn,
			"Freed ResetStarterCardBtn modal restores focus to rebuilt ResetStarterCardBtn"
		)

		var temp_btn: Button = Button.new()
		pt.add_child(temp_btn)
		temp_btn.queue_free()
		if owner != null:
			owner.release_focus()
		FocusLifecycleCls._restore_modal_focus_deferred(
			weakref(temp_btn),
			weakref(search_edit),
			weakref(pt.get_viewport()),
			weakref(pt),
			"missing_item_key",
			"reset_starter"
		)
		check_fn.call(
			pt.get_viewport().gui_get_focus_owner() == search_edit,
			"Freed trigger without rebuilt match falls back to explicit live fallback control"
		)

		search_edit.release_focus()
		FocusLifecycleCls._restore_modal_focus_deferred(
			weakref(temp_btn),
			weakref(temp_btn),
			weakref(pt.get_viewport()),
			weakref(pt),
			"missing_item_key",
			"reset_starter"
		)
		var host_owner: Control = pt.get_viewport().gui_get_focus_owner()
		check_fn.call(
			FocusLifecycleCls.is_focusable(host_owner) and pt.is_ancestor_of(host_owner),
			"Freed trigger and fallback resolve focus to a live control in host view"
		)


static func _check_quickstart_dismiss_and_min_width(
	pt: Control,
	ds: Node,
	check_fn: Callable
) -> void:
	var qs_panel: PanelContainer = pt.get(&"_quick_start_panel") as PanelContainer
	var qs_title: Label = pt.get(&"_quick_start_title") as Label
	var dismiss_btn: Button = pt.get(&"_dismiss_quick_start_btn") as Button
	var title_edit: LineEdit = pt.get(&"_title_edit") as LineEdit
	var actions_flow: Node = pt.find_child("QuickStartActionsFlow", true, false)
	var main_split: Control = pt.get_node_or_null(^"RootVBox/MainSplit") as Control

	qs_panel.visible = true
	check_fn.call(
		qs_title != null
		and qs_title.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and actions_flow is HFlowContainer,
		"QuickStartPanel wraps QuickStartTitle and uses HFlowContainer for actions"
	)

	for lang: String in ["en", "ru"]:
		if ds != null:
			ds.call(&"set_language", lang)
		pt.call(&"_apply_localization")
		var qs_min_w: float = qs_panel.get_combined_minimum_size().x
		var split_min_w: float = main_split.get_combined_minimum_size().x if main_split != null else 640.0
		check_fn.call(
			qs_min_w <= 640.0 and qs_min_w <= split_min_w,
			"QuickStartPanel min width %.1fpx fits <=640px and MainSplit (%.1fpx) in %s" % [
				qs_min_w, split_min_w, lang.to_upper()
			]
		)

	dismiss_btn.grab_focus()
	pt.call(&"_on_dismiss_quick_start_pressed")
	FocusLifecycleCls._focus_view_deferred(weakref(pt), weakref(title_edit))
	check_fn.call(
		not qs_panel.visible and pt.get_viewport().gui_get_focus_owner() == title_edit,
		"DismissQuickStartBtn hides QuickStartPanel and moves focus to _title_edit"
	)

