extends RefCounted
## Smoke checks for FocusLifecycle helper, dialog Enter wiring, and picker focus restoration.

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")


static func _test_focus_lifecycle(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if main_res is PackedScene:
		var main_packed: PackedScene = main_res
		var main_inst: Node = main_packed.instantiate()
		root.add_child(main_inst)
		var nav_row: Node = main_inst.find_child("NavRow", true, false)
		var neighbors_ok: bool = nav_row != null and nav_row.get_child_count() == 10
		if neighbors_ok:
			for child: Node in nav_row.get_children():
				if child is Button:
					var btn: Button = child
					if btn.focus_neighbor_left.is_empty() or btn.focus_neighbor_right.is_empty():
						neighbors_ok = false
		check_fn.call(neighbors_ok, "NavRow wires focus_neighbor_left/right across all 10 buttons")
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
	_test_disabled_button_handoff(root, check_fn)
	_test_frameworks_books_focus(root, check_fn)
	_test_ref_board_media_list_focus(root, check_fn)
	_test_beats_library_focus(root, check_fn)
	_test_propp_lab_focus(root, check_fn)
	_test_modal_clamping_and_metadata(root, check_fn)
	_test_update_banner_dismiss_focus(root, check_fn)
	_test_projects_modal_wrapping_and_quickstart(root, check_fn)
	_test_async_busy_focus_helper(root, check_fn)
	_test_screenplay_and_diagnostics_async_focus(root, check_fn)
	_test_ai_settings_async_focus(root, check_fn)
	_test_updater_focus_locale_and_about_scroll(root, check_fn)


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


static func _find_tagged_control(root: Node, item_key: String, role: String) -> Control:
	if root == null or not is_instance_valid(root) or root.is_queued_for_deletion():
		return null
	if root is Control:
		var ctrl: Control = root
		var key_ok: bool = str(ctrl.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == item_key
		var role_ok: bool = str(ctrl.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == role
		if key_ok and role_ok:
			return ctrl
	for child: Node in root.get_children():
		var found: Control = _find_tagged_control(child, item_key, role)
		if found != null:
			return found
	return null


static func _find_tagged_button(root: Node, item_key: String, role: String) -> Button:
	var ctrl: Control = _find_tagged_control(root, item_key, role)
	return ctrl as Button if ctrl is Button else null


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
	var export_dlg: FileDialog = sp_inst.get(&"_export_dialog") as FileDialog
	var pdf_dlg: ConfirmationDialog = sp_inst.get(&"_pdf_export_dialog") as ConfirmationDialog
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

	var export_btn: Button = export_menu_btn
	var uif_cls: GDScript = ResourceLoader.load("res://scripts/ui/ui_feedback.gd") as GDScript
	export_btn.grab_focus()
	sp_inst.call(&"_export_script", "fountain")
	var exp_fb: Control = _deref_meta_control(export_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	var exp_trig: Control = _deref_meta_control(export_dlg, FocusLifecycleCls.META_MODAL_TRIGGER)
	var vp_sz: Vector2 = sp_inst.get_viewport().get_visible_rect().size
	var max_clamped: Vector2i = uif_cls.call(
		&"compute_clamped_dialog_size", Vector2i(720, 480), vp_sz
	)
	var min_dlg: Vector2i = Vector2i(export_dlg.get_contents_minimum_size())
	var expected_max: Vector2i = Vector2i(
		maxi(max_clamped.x, min_dlg.x), maxi(max_clamped.y, min_dlg.y)
	)
	check_fn.call(
		bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
		and bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and exp_fb == export_btn and exp_trig == export_btn
		and export_dlg.size.x <= expected_max.x and export_dlg.size.y <= expected_max.y,
		"ScreenplayTab _export_script opens ExportFileDialog via FocusLifecycle with clamped size"
	)
	search_edit.grab_focus()
	export_dlg.canceled.emit()
	export_dlg.hide()
	FocusLifecycleCls._restore_modal_focus_deferred(
		weakref(exp_trig), weakref(exp_fb), weakref(sp_inst.get_viewport())
	)
	check_fn.call(
		not bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and sp_inst.get_viewport().gui_get_focus_owner() == export_btn,
		"ScreenplayTab ExportFileDialog cancel restores focus to _export_menu_btn"
	)

	export_btn.grab_focus()
	sp_inst.call(&"_on_export_pdf_pressed")
	sp_inst.call(&"_on_pdf_export_confirmed")
	var pdf_exp_fb: Control = _deref_meta_control(export_dlg, FocusLifecycleCls.META_MODAL_FALLBACK)
	check_fn.call(
		not bool(pdf_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and pdf_exp_fb == export_btn,
		"ScreenplayTab chained PDF confirm clears PdfExportDialog state and opens ExportFileDialog"
	)
	export_dlg.hide()
	pdf_dlg.hide()

	export_btn.release_focus()
	FocusLifecycleCls.set_button_async_busy(
		export_btn, true, [import_btn, search_edit], true, false, true
	)
	sp_inst.set(&"_pdf_export_busy", true)
	sp_inst.call(&"_on_pdf_export_completed", {"ok": true, "path": "/tmp/mock.pdf"})
	FocusLifecycleCls._restore_async_busy_focus(weakref(export_btn), weakref(import_btn))
	check_fn.call(
		not export_btn.disabled
		and sp_inst.get_viewport().gui_get_focus_owner() == export_btn,
		"ScreenplayTab _on_pdf_export_completed re-enables and restores focus when on fallback"
	)

	export_btn.grab_focus()
	FocusLifecycleCls.set_button_async_busy(
		export_btn, true, [import_btn, search_edit], true, false, true
	)
	search_edit.grab_focus()
	sp_inst.set(&"_pdf_export_busy", true)
	sp_inst.call(&"_on_pdf_export_completed", {"ok": true, "path": "/tmp/mock.pdf"})
	FocusLifecycleCls._restore_async_busy_focus(weakref(export_btn), weakref(import_btn))
	check_fn.call(
		not export_btn.disabled
		and sp_inst.get_viewport().gui_get_focus_owner() == search_edit,
		"ScreenplayTab _on_pdf_export_completed does not steal focus from another focused control"
	)

	var ds: Node = root.get_node_or_null(^"DataStore")
	if ds != null:
		var prev_lang: String = str(ds.get(&"language"))
		ds.set(&"language", "ru")
		sp_inst.call(&"_on_pdf_export_confirmed")
		var ru_pdf_flt: String = export_dlg.filters[0] if export_dlg.filters.size() > 0 else ""
		export_dlg.hide()
		sp_inst.call(&"_export_script", "html")
		var ru_html_flt: String = export_dlg.filters[0] if export_dlg.filters.size() > 0 else ""
		export_dlg.hide()
		ds.set(&"language", "en")
		sp_inst.call(&"_on_pdf_export_confirmed")
		var en_pdf_flt: String = export_dlg.filters[0] if export_dlg.filters.size() > 0 else ""
		export_dlg.hide()
		ds.set(&"language", prev_lang)
		check_fn.call(
			ru_pdf_flt == "*.pdf ; Сценарий PDF"
			and ru_html_flt == "*.html ; HTML для печати"
			and en_pdf_flt == "*.pdf ; PDF Screenplay",
			"ScreenplayTab export filters localize cleanly between EN and RU"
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
	var ds_focus: Node = root.get_node_or_null(^"DataStore")
	if ds_focus != null:
		ds_focus.call(&"wait_for_script_preview_tasks")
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


static func _test_disabled_button_handoff(root: Node, check_fn: Callable) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	var primary: Button = Button.new()
	var disabled_fb: Button = Button.new()
	disabled_fb.disabled = true
	var container_fb: VBoxContainer = VBoxContainer.new()
	var nested_btn: Button = Button.new()
	container_fb.add_child(nested_btn)
	var search_fb: LineEdit = LineEdit.new()
	var unrelated: Button = Button.new()
	for ctrl: Control in [primary, disabled_fb, container_fb, search_fb, unrelated]:
		box.add_child(ctrl)
	root.add_child(box)

	primary.grab_focus()
	var moved_nested: bool = FocusLifecycleCls.set_button_disabled(
		primary, true, [disabled_fb, container_fb, search_fb], false
	)
	check_fn.call(
		moved_nested and primary.disabled and box.get_viewport().gui_get_focus_owner() == nested_btn,
		"FocusLifecycle.set_button_disabled skips disabled fallback and focuses container child"
	)

	primary.disabled = false
	nested_btn.disabled = true
	primary.grab_focus()
	FocusLifecycleCls.set_button_disabled(
		primary, true, [disabled_fb, container_fb, search_fb], false
	)
	check_fn.call(
		box.get_viewport().gui_get_focus_owner() == search_fb,
		"FocusLifecycle.set_button_disabled falls back to trailing LineEdit when container empty"
	)

	primary.disabled = false
	unrelated.grab_focus()
	var stole_focus: bool = FocusLifecycleCls.set_button_disabled(
		primary, true, [search_fb], false
	)
	check_fn.call(
		not stole_focus and primary.disabled
		and box.get_viewport().gui_get_focus_owner() == unrelated,
		"FocusLifecycle.set_button_disabled does not steal focus when button was unfocused"
	)

	var reenabled: bool = FocusLifecycleCls.set_button_disabled(primary, false, [search_fb], false)
	check_fn.call(
		not reenabled and not primary.disabled
		and box.get_viewport().gui_get_focus_owner() == unrelated,
		"FocusLifecycle.set_button_disabled re-enables button without moving focus"
	)

	root.remove_child(box)
	box.free()


static func _test_frameworks_books_focus(root: Node, check_fn: Callable) -> void:
	var fl_res: Resource = ResourceLoader.load("res://scenes/tabs/frameworks_lessons_tab.tscn")
	if not (fl_res is PackedScene):
		check_fn.call(false, "frameworks_lessons_tab.tscn failed to load for focus check")
		return
	var tab: Control = (fl_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.call(&"_switch_sub_view", 3)
	var books_grid: GridContainer = tab.get(&"_books_grid") as GridContainer
	var prev_btn: Button = tab.get(&"_prev_page_btn") as Button
	var next_btn: Button = tab.get(&"_next_page_btn") as Button
	var search_edit: LineEdit = tab.get(&"_book_search_edit") as LineEdit

	var books: Array[Dictionary] = []
	for i: int in range(38):
		books.append({
			"id": "book_%d" % i,
			"title": "Book %d" % i,
			"author": "Author %d" % i,
			"section": "Design",
			"url": "https://example.com/book/%d" % i,
			"link_status": "verified"
		})
	tab.set(&"_filtered_books", books)
	tab.set(&"_book_page_idx", 0)
	tab.call(&"_render_books_page")

	var open0: Button = _find_tagged_button(books_grid, "book_0", "open")
	var open1: Button = _find_tagged_button(books_grid, "book_1", "open")
	check_fn.call(open0 != null and open1 != null, "FrameworksLessonsTab tags Book Boulevard Open")

	next_btn.grab_focus()
	tab.call(&"_on_page_step", 1)
	FocusLifecycleCls._apply_fallback_focus(
		weakref(next_btn), [weakref(prev_btn), weakref(books_grid), weakref(search_edit)]
	)
	check_fn.call(
		next_btn.disabled and not prev_btn.disabled
		and tab.get_viewport().gui_get_focus_owner() == prev_btn,
		"FrameworksLessonsTab last-page step hands focus from disabled _next_page_btn to _prev"
	)

	prev_btn.grab_focus()
	tab.call(&"_on_page_step", -1)
	FocusLifecycleCls._apply_fallback_focus(
		weakref(prev_btn), [weakref(next_btn), weakref(books_grid), weakref(search_edit)]
	)
	check_fn.call(
		prev_btn.disabled and not next_btn.disabled
		and tab.get_viewport().gui_get_focus_owner() == next_btn,
		"FrameworksLessonsTab first-page step hands focus from disabled _prev_page_btn to _next"
	)

	var two_books: Array[Dictionary] = [books[0], books[1]]
	tab.set(&"_filtered_books", two_books)
	next_btn.grab_focus()
	tab.call(&"_render_books_page")
	FocusLifecycleCls._apply_fallback_focus(
		weakref(next_btn), [weakref(prev_btn), weakref(books_grid), weakref(search_edit)]
	)
	var first_card_btn: Button = _find_tagged_button(books_grid, "book_0", "open")
	check_fn.call(
		prev_btn.disabled and next_btn.disabled and first_card_btn != null
		and tab.get_viewport().gui_get_focus_owner() == first_card_btn,
		"FrameworksLessonsTab single-page boundary hands focus to first card Open button"
	)

	var second_card_btn: Button = _find_tagged_button(books_grid, "book_1", "open")
	if second_card_btn != null:
		second_card_btn.grab_focus()
		var st_book: Dictionary = FocusLifecycleCls.capture_list_focus(books_grid)
		tab.call(&"_render_books_page")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(books_grid), st_book, weakref(search_edit)
		)
		var rebuilt_btn: Button = _find_tagged_button(books_grid, "book_1", "open")
		check_fn.call(
			rebuilt_btn != null and tab.get_viewport().gui_get_focus_owner() == rebuilt_btn,
			"FrameworksLessonsTab _render_books_page restores focus to matching book Open button"
		)

	var empty_books: Array[Dictionary] = []
	tab.set(&"_filtered_books", empty_books)
	next_btn.disabled = false
	next_btn.grab_focus()
	tab.call(&"_render_books_page")
	FocusLifecycleCls._apply_fallback_focus(
		weakref(next_btn), [weakref(prev_btn), weakref(books_grid), weakref(search_edit)]
	)
	check_fn.call(
		tab.get_viewport().gui_get_focus_owner() == search_edit,
		"FrameworksLessonsTab empty page falls back to _book_search_edit"
	)

	root.remove_child(tab)
	tab.free()


static func _test_ref_board_media_list_focus(root: Node, check_fn: Callable) -> void:
	var rb_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	if not (rb_res is PackedScene):
		check_fn.call(false, "ref_board_tab.tscn failed to load for focus check")
		return
	var tab: Control = (rb_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var media_list: VBoxContainer = tab.get(&"_media_list") as VBoxContainer
	var add_btn: Button = tab.get(&"_add_media_btn") as Button
	add_btn.disabled = false
	var project: Dictionary = {
		"id": "",
		"active_chapter_id": "ch_1",
		"chapters": [{
			"id": "ch_1",
			"chapter_num": 1,
			"ref_board": {
				"media_refs": [
					{"id": "m_1", "kind": "video", "title": "Clip A", "path": "", "note": "Note A"},
					{"id": "m_2", "kind": "audio", "title": "Clip B", "path": "", "note": "Note B"}
				]
			}
		}]
	}
	tab.set(&"_project", project)
	tab.call(&"_rebuild_media_list")

	var open1: Button = _find_tagged_button(media_list, "ch_1:m_1", "open")
	var del1: Button = _find_tagged_button(media_list, "ch_1:m_1", "delete")
	var note1: Control = _find_tagged_control(media_list, "ch_1:m_1", "note")
	check_fn.call(
		open1 != null and del1 != null and note1 is LineEdit,
		"RefBoardTab _build_media_row tags title_btn, del_btn, and note_edit with ch_id:m_id"
	)

	if note1 != null:
		note1.grab_focus()
		var st_note: Dictionary = FocusLifecycleCls.capture_list_focus(media_list)
		tab.call(&"_rebuild_media_list")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(media_list), st_note, weakref(add_btn)
		)
		var note1_new: Control = _find_tagged_control(media_list, "ch_1:m_1", "note")
		check_fn.call(
			note1_new != null and tab.get_viewport().gui_get_focus_owner() == note1_new,
			"RefBoardTab _rebuild_media_list restores focus to matching note_edit"
		)

	var ds: Node = root.get_node_or_null("DataStore")
	var prev_pid: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")

	var del1_cur: Button = _find_tagged_button(media_list, "ch_1:m_1", "delete")
	if del1_cur != null:
		del1_cur.grab_focus()
		var st_del1: Dictionary = FocusLifecycleCls.capture_list_focus(media_list)
		tab.call(&"_on_media_deleted", "ch_1", "m_1")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(media_list), st_del1, weakref(add_btn)
		)
		var del2_new: Button = _find_tagged_button(media_list, "ch_1:m_2", "delete")
		check_fn.call(
			del2_new != null and tab.get_viewport().gui_get_focus_owner() == del2_new,
			"RefBoardTab deleting media row moves focus to adjacent row delete button"
		)
		var st_del2: Dictionary = FocusLifecycleCls.capture_list_focus(media_list)
		tab.call(&"_on_media_deleted", "ch_1", "m_2")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(media_list), st_del2, weakref(add_btn)
		)
		check_fn.call(
			tab.get_viewport().gui_get_focus_owner() == add_btn,
			"RefBoardTab deleting final media row falls back to _add_media_btn"
		)

	if ds != null:
		ds.set(&"active_project_id", prev_pid)

	root.remove_child(tab)
	tab.free()


static func _test_beats_library_focus(root: Node, check_fn: Callable) -> void:
	var bl_res: Resource = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	if not (bl_res is PackedScene):
		check_fn.call(false, "beats_library_tab.tscn failed to load for focus check")
		return
	var tab: Control = (bl_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var beats_list: ItemList = tab.get(&"_beats_list") as ItemList
	var game_refs_list: VBoxContainer = tab.get(&"_game_refs_list") as VBoxContainer
	var clip_row: Container = tab.get(&"_clip_selector_row") as Container
	var refs_row: Container = tab.get(&"_refs_row") as Container
	var sources_vbox: VBoxContainer = tab.get(&"_sources_vbox") as VBoxContainer
	var sources_btn: Button = tab.get(&"_sources_sub_btn") as Button

	var beat_d: Dictionary = {
		"game_references": [
			{"game": "HL2", "timestamp": "1:00", "note_en": "A", "url": "https://youtu.be/aaa"},
			{"game": "Portal", "timestamp": "2:00", "note_en": "B", "url": "https://youtu.be/bbb"}
		],
		"video_refs": ["https://youtu.be/v1", "https://youtu.be/v2"]
	}
	tab.call(&"_rebuild_game_references", beat_d, false)
	var gref_btn: Button = _find_tagged_button(game_refs_list, "1:https://youtu.be/bbb", "open")
	if gref_btn != null:
		gref_btn.grab_focus()
		var st_gr: Dictionary = FocusLifecycleCls.capture_list_focus(game_refs_list)
		tab.call(&"_rebuild_game_references", beat_d, true)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(game_refs_list), st_gr, weakref(beats_list)
		)
		var gref_new: Button = _find_tagged_button(game_refs_list, "1:https://youtu.be/bbb", "open")
		check_fn.call(
			gref_new != null and tab.get_viewport().gui_get_focus_owner() == gref_new,
			"BeatsLibraryTab _rebuild_game_references restores focus to matching ref button"
		)
		var st_gr_empty: Dictionary = FocusLifecycleCls.capture_list_focus(game_refs_list)
		tab.call(&"_rebuild_game_references", {"game_references": []}, false)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(game_refs_list), st_gr_empty, weakref(beats_list)
		)
		check_fn.call(
			tab.get_viewport().gui_get_focus_owner() == beats_list,
			"BeatsLibraryTab empty _rebuild_game_references falls back to _beats_list"
		)
	else:
		check_fn.call(false, "BeatsLibraryTab _rebuild_game_references tags open buttons")

	var clips_init: Array[Dictionary] = [
		{"clip_path": "res://assets/clips/a.mp4", "source_game": "HL2"},
		{"clip_path": "res://assets/clips/b.mp4", "source_game": "Portal"}
	]
	tab.call(&"_rebuild_clip_selector", clips_init)
	var clip_b: Button = _find_tagged_button(clip_row, "res://assets/clips/b.mp4", "select")
	if clip_b != null:
		clip_b.grab_focus()
		var st_clip: Dictionary = FocusLifecycleCls.capture_list_focus(clip_row)
		var clips_custom: Array[Dictionary] = [
			{"clip_path": "/tmp/custom.mp4", "is_custom": true},
			clips_init[0],
			clips_init[1]
		]
		tab.call(&"_rebuild_clip_selector", clips_custom)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(clip_row), st_clip, weakref(beats_list)
		)
		var clip_b_new: Button = _find_tagged_button(clip_row, "res://assets/clips/b.mp4", "select")
		check_fn.call(
			clip_b_new != null and tab.get_viewport().gui_get_focus_owner() == clip_b_new,
			"BeatsLibraryTab _rebuild_clip_selector preserves focus on matching clip after attach"
		)
		var st_clip_rm: Dictionary = FocusLifecycleCls.capture_list_focus(clip_row)
		var clips_after_rm: Array[Dictionary] = [clips_custom[0], clips_init[0]]
		tab.call(&"_rebuild_clip_selector", clips_after_rm)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(clip_row), st_clip_rm, weakref(beats_list)
		)
		var clip_a_new: Button = _find_tagged_button(clip_row, "res://assets/clips/a.mp4", "select")
		check_fn.call(
			clip_a_new != null and tab.get_viewport().gui_get_focus_owner() == clip_a_new,
			"BeatsLibraryTab _rebuild_clip_selector moves focus to adjacent clip when removed"
		)
	else:
		check_fn.call(false, "BeatsLibraryTab _rebuild_clip_selector tags clip buttons")

	tab.call(&"_rebuild_video_ref_buttons", beat_d)
	var vref_btn: Button = _find_tagged_button(refs_row, "https://youtu.be/v2", "open")
	if vref_btn != null:
		vref_btn.grab_focus()
		var st_vr: Dictionary = FocusLifecycleCls.capture_list_focus(refs_row)
		tab.call(&"_rebuild_video_ref_buttons", beat_d)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(refs_row), st_vr, weakref(beats_list)
		)
		var vref_new: Button = _find_tagged_button(refs_row, "https://youtu.be/v2", "open")
		check_fn.call(
			vref_new != null and tab.get_viewport().gui_get_focus_owner() == vref_new,
			"BeatsLibraryTab _rebuild_video_ref_buttons restores focus to matching button"
		)
	else:
		check_fn.call(false, "BeatsLibraryTab _rebuild_video_ref_buttons tags ref buttons")

	tab.call(&"_switch_sub_view", 2)
	var first_src: Control = FocusLifecycleCls.find_first_focusable(sources_vbox)
	if first_src != null:
		var src_key: String = str(first_src.get_meta(FocusLifecycleCls.META_ITEM_KEY, ""))
		first_src.grab_focus()
		var st_src: Dictionary = FocusLifecycleCls.capture_list_focus(sources_vbox)
		tab.call(&"_populate_video_sources")
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(sources_vbox), st_src, weakref(sources_btn)
		)
		var src_new: Button = _find_tagged_button(sources_vbox, src_key, "open")
		check_fn.call(
			not src_key.is_empty() and src_new != null
			and tab.get_viewport().gui_get_focus_owner() == src_new,
			"BeatsLibraryTab _populate_video_sources restores focus to matching source button"
		)
	else:
		check_fn.call(false, "BeatsLibraryTab _populate_video_sources creates focusable source btn")

	root.remove_child(tab)
	tab.free()


static func _test_propp_lab_focus(root: Node, check_fn: Callable) -> void:
	var pl_res: Resource = ResourceLoader.load("res://scenes/tabs/propp_lab_tab.tscn")
	if not (pl_res is PackedScene):
		check_fn.call(false, "propp_lab_tab.tscn failed to load for focus check")
		return
	var tab: Control = (pl_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.call(&"_switch_sub_view", 1)
	var story_vbox: VBoxContainer = tab.get(&"_story_segments_vbox") as VBoxContainer
	var formula_vbox: VBoxContainer = tab.get(&"_formula_segments_vbox") as VBoxContainer
	var ex_opt: OptionButton = tab.get(&"_example_option") as OptionButton

	var story1: Button = _find_tagged_button(story_vbox, "1", "story")
	var formula1: Button = _find_tagged_button(formula_vbox, "1", "formula")
	check_fn.call(
		story1 != null and formula1 != null,
		"ProppLabTab _add_segment_row tags story and formula buttons by index and role"
	)

	if story1 != null:
		story1.grab_focus()
		var st_story: Dictionary = FocusLifecycleCls.capture_list_focus(story_vbox)
		tab.call(&"_load_worked_example", 0)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(story_vbox), st_story, weakref(ex_opt)
		)
		var story1_new: Button = _find_tagged_button(story_vbox, "1", "story")
		check_fn.call(
			story1_new != null and tab.get_viewport().gui_get_focus_owner() == story1_new,
			"ProppLabTab _load_worked_example restores focus to matching story segment button"
		)

	var formula1_cur: Button = _find_tagged_button(formula_vbox, "1", "formula")
	if formula1_cur != null:
		formula1_cur.grab_focus()
		var st_form: Dictionary = FocusLifecycleCls.capture_list_focus(formula_vbox)
		tab.call(&"_load_worked_example", 0)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(formula_vbox), st_form, weakref(ex_opt)
		)
		var formula1_new: Button = _find_tagged_button(formula_vbox, "1", "formula")
		check_fn.call(
			formula1_new != null and tab.get_viewport().gui_get_focus_owner() == formula1_new,
			"ProppLabTab _load_worked_example restores focus to matching formula segment button"
		)

	var story0: Button = _find_tagged_button(story_vbox, "0", "story")
	if story0 != null:
		story0.grab_focus()
		var st_empty: Dictionary = FocusLifecycleCls.capture_list_focus(story_vbox)
		tab.call(&"_load_worked_example", -1)
		FocusLifecycleCls._restore_list_focus_deferred(
			weakref(story_vbox), st_empty, weakref(ex_opt)
		)
		check_fn.call(
			tab.get_viewport().gui_get_focus_owner() == ex_opt,
			"ProppLabTab empty worked example falls back to _example_option"
		)

	root.remove_child(tab)
	tab.free()


static func _test_modal_clamping_and_metadata(root: Node, check_fn: Callable) -> void:
	var svp: SubViewport = SubViewport.new()
	svp.size = Vector2i(640, 400)
	root.add_child(svp)
	var dlg: AcceptDialog = AcceptDialog.new()
	dlg.size = Vector2i(600, 560)
	svp.add_child(dlg)

	FocusLifecycleCls.open_modal(dlg)
	var saved_orig: Variant = dlg.get_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE, Vector2i.ZERO)
	check_fn.call(
		dlg.visible
		and dlg.size == Vector2i(576, 360)
		and saved_orig == Vector2i(600, 560),
		"FocusLifecycle.open_modal clamps to 90% of compact viewport and stores original size"
	)
	dlg.hide()

	svp.size = Vector2i(1280, 800)
	FocusLifecycleCls.open_modal(dlg)
	check_fn.call(
		dlg.visible and dlg.size == Vector2i(600, 560),
		"FocusLifecycle.open_modal restores original preferred size metadata on larger viewport"
	)
	dlg.hide()

	svp.size = Vector2i(500, 320)
	FocusLifecycleCls.open_modal(dlg, null, null, Vector2i(600, 560))
	check_fn.call(
		dlg.visible and dlg.size == Vector2i(450, 288),
		"FocusLifecycle.open_modal clamps explicit popup_size to 90% of compact viewport"
	)
	dlg.hide()

	root.remove_child(svp)
	svp.free()


static func _test_update_banner_dismiss_focus(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for UpdateBanner focus check")
		return
	var main_inst: Control = (main_res as PackedScene).instantiate() as Control
	root.add_child(main_inst)
	var banner: PanelContainer = main_inst.get(&"_update_banner") as PanelContainer
	var dismiss_btn: Button = main_inst.get(&"_update_banner_dismiss_btn") as Button
	var tab_container: TabContainer = main_inst.get(&"_tab_container") as TabContainer
	var vp: Viewport = main_inst.get_viewport()

	banner.visible = true
	dismiss_btn.grab_focus()
	main_inst.call(&"_on_update_banner_dismiss_pressed")
	var active_tab: Control = tab_container.get_current_tab_control()
	var released_hidden: bool = vp.gui_get_focus_owner() != dismiss_btn
	FocusLifecycleCls._focus_view_deferred(weakref(active_tab), null)
	var new_owner: Control = vp.gui_get_focus_owner()
	var focused_tab: bool = (
		new_owner != null
		and active_tab != null
		and (new_owner == active_tab or active_tab.is_ancestor_of(new_owner))
	)
	check_fn.call(
		not banner.visible and released_hidden and focused_tab,
		"MainController._on_update_banner_dismiss_pressed hides banner and focuses active tab"
	)

	main_inst.call(&"set_split_mode", true, false)
	main_inst.set(&"_split_script_focused", true)
	var docked_script: Control = main_inst.get(&"_docked_script_tab") as Control
	banner.visible = true
	dismiss_btn.grab_focus()
	main_inst.call(&"_on_update_banner_dismiss_pressed")
	var split_released: bool = vp.gui_get_focus_owner() != dismiss_btn
	var split_view: Control = main_inst.call(&"_get_active_workspace_view") as Control
	FocusLifecycleCls._focus_view_deferred(weakref(split_view), null)
	var split_owner: Control = vp.gui_get_focus_owner()
	var focused_split: bool = (
		docked_script != null
		and split_view == docked_script
		and split_owner != null
		and (split_owner == docked_script or docked_script.is_ancestor_of(split_owner))
	)
	check_fn.call(
		not banner.visible and split_released and focused_split,
		"UpdateBanner dismiss hands off focus to docked Script pane when split view is focused"
	)

	root.remove_child(main_inst)
	main_inst.free()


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
	_check_preset_summary_and_card_actions(pt, ds, check_fn)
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


static func _check_preset_summary_and_card_actions(
	pt: Control,
	ds: Node,
	check_fn: Callable
) -> void:
	var preset_opt: OptionButton = pt.get(&"_preset_option") as OptionButton
	var preset_badge: Button = pt.get(&"_preset_info_badge") as Button
	var preset_panel: PanelContainer = pt.get(&"_preset_info_panel") as PanelContainer
	var preset_rich: RichTextLabel = pt.get(&"_preset_info_rich") as RichTextLabel
	var create_btn: Button = pt.get(&"_create_open_btn") as Button
	var open_starter_btn: Button = pt.get(&"_open_starter_btn") as Button
	var search_edit: LineEdit = pt.get(&"_search_edit") as LineEdit
	var projects_list: VBoxContainer = pt.get(&"_projects_list") as VBoxContainer
	var rename_dlg: ConfirmationDialog = pt.get(&"_rename_dialog") as ConfirmationDialog
	var export_dlg: FileDialog = pt.get(&"_export_dialog") as FileDialog

	# 1. Click-only PresetInfoPanel visibility and zero hover shift.
	var initial_create_y: float = create_btn.position.y
	check_fn.call(
		not preset_panel.visible and not preset_badge.button_pressed and not preset_rich.text.is_empty(),
		"PresetInfoPanel starts hidden (click-only) with populated text"
	)
	preset_opt.mouse_entered.emit()
	preset_opt.mouse_exited.emit()
	preset_badge.mouse_entered.emit()
	preset_badge.mouse_exited.emit()
	check_fn.call(
		not preset_panel.visible and is_equal_approx(create_btn.position.y, initial_create_y),
		"Hovering StructurePresetOption or PresetInfoBadge keeps PresetInfoPanel hidden without shift"
	)

	# 2. Keyboard focus and popup navigation update PresetInfoRich without toggling visibility.
	preset_rich.text = ""
	preset_opt.grab_focus()
	preset_opt.focus_entered.emit()
	var selected_text: String = preset_rich.text
	var popup: PopupMenu = preset_opt.get_popup()
	popup.id_focused.emit(3)
	var focused_text: String = preset_rich.text
	popup.popup_hide.emit()
	var restored_text: String = preset_rich.text
	check_fn.call(
		not selected_text.is_empty()
		and focused_text != selected_text
		and restored_text == selected_text
		and not preset_panel.visible,
		"StructurePresetOption focus_entered, id_focused, and popup_hide update PresetInfoRich in place"
	)

	# 3. PresetInfoBadge toggles expand/collapse only on explicit activation, never on hover.
	preset_badge.button_pressed = true
	var opened_on_click: bool = preset_panel.visible
	preset_badge.button_pressed = false
	preset_opt.mouse_entered.emit()
	preset_badge.mouse_entered.emit()
	var stayed_hidden_on_hover: bool = not preset_panel.visible
	check_fn.call(
		opened_on_click and stayed_hidden_on_hover,
		"PresetInfoBadge toggles PresetInfoPanel on explicit activation and ignores hover"
	)

	# 4. OpenStarterBtn focus stylebox matches CreateOpenBtn StyleBoxFlat_green_focus.
	var starter_focus: StyleBox = open_starter_btn.get_theme_stylebox(&"focus")
	var create_focus: StyleBox = create_btn.get_theme_stylebox(&"focus")
	check_fn.call(
		open_starter_btn.has_theme_stylebox_override(&"focus")
		and starter_focus == create_focus
		and starter_focus is StyleBoxFlat
		and not (starter_focus as StyleBoxFlat).draw_center,
		"OpenStarterBtn defines theme_override_styles/focus matching CreateOpenBtn"
	)

	# 5. RenameProjectDialog fallback, export modal FocusLifecycle tracking, and flat card rows.
	var prev_active: String = str(ds.get(&"active_project_id")) if ds != null else ""
	var created: Dictionary = (
		ds.call(&"create_project", "__FlatCardFocusProj", 3, 3, 4, "Card test", "Chapter 1")
		as Dictionary
	) if ds != null else {}
	var pid: String = str(created.get("id", ""))
	if not pid.is_empty():
		search_edit.text = ""
		pt.call(&"_refresh_projects_list")

		# 5a. Card btn_row has no SIZE_EXPAND_FILL spacer in EN and RU, preserving focus tags.
		var spacer_free_ok: bool = true
		var tags_ok: bool = true
		for lang: String in ["en", "ru"]:
			if ds != null:
				ds.call(&"set_language", lang)
			pt.call(&"_apply_localization")
			pt.call(&"_refresh_projects_list")
			var card_rename: Button = _find_tagged_button(projects_list, pid, "rename")
			var card_open: Button = _find_tagged_button(projects_list, pid, "open")
			var card_exp: Button = _find_tagged_button(projects_list, pid, "export")
			var card_more: Button = _find_tagged_button(projects_list, pid, "more")
			if card_open == null or card_rename == null or card_exp == null or card_more == null:
				tags_ok = false
			if card_rename != null and card_rename.get_parent() is HFlowContainer:
				var btn_row: HFlowContainer = card_rename.get_parent() as HFlowContainer
				for ch: Node in btn_row.get_children():
					if ch is Control:
						var ctrl: Control = ch as Control
						if (ctrl.size_flags_horizontal & Control.SIZE_EXPAND) != 0:
							spacer_free_ok = false
		if ds != null:
			ds.call(&"set_language", "en")
		pt.call(&"_apply_localization")
		pt.call(&"_refresh_projects_list")
		check_fn.call(
			spacer_free_ok and tags_ok,
			"Project card btn_row omits SIZE_EXPAND_FILL spacer and keeps focus tags in EN and RU"
		)

		# 5b. RenameProjectBtn passes persistent _search_edit fallback when card is filtered out.
		var rename_btn: Button = _find_tagged_button(projects_list, pid, "rename")
		check_fn.call(rename_btn != null, "ProjectsTab card exposes RenameProjectBtn")
		if rename_btn != null:
			rename_btn.grab_focus()
			rename_btn.pressed.emit()
			var ren_fb: Control = _deref_meta_control(
				rename_dlg, FocusLifecycleCls.META_MODAL_FALLBACK
			)
			var ren_key: String = str(
				rename_dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER_KEY, "")
			)
			var ren_role: String = str(
				rename_dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER_ROLE, "")
			)
			search_edit.text = "__no_matching_project_filter__"
			pt.call(&"_refresh_projects_list")
			rename_dlg.hide()
			FocusLifecycleCls._restore_modal_focus_deferred(
				weakref(rename_btn),
				weakref(ren_fb),
				weakref(pt.get_viewport()),
				weakref(pt),
				ren_key,
				ren_role
			)
			check_fn.call(
				ren_fb == search_edit
				and ren_key == pid
				and ren_role == "rename"
				and pt.get_viewport().gui_get_focus_owner() == search_edit,
				"RenameProjectDialog uses _search_edit fallback and restores focus when filtered out"
			)

		# 5c. JSON, GDD, and bundle export dialogs route through FocusLifecycle.open_modal().
		search_edit.text = ""
		pt.call(&"_refresh_projects_list")
		var exp_btn: Button = _find_tagged_button(projects_list, pid, "export")
		var exports_ok: bool = exp_btn != null
		if exp_btn != null:
			for method_name: StringName in [
				&"_on_export_json_pressed",
				&"_on_export_gdd_pressed",
				&"_on_export_bundle_pressed"
			]:
				exp_btn.grab_focus()
				pt.call(method_name, pid)
				var exp_fb: Control = _deref_meta_control(
					export_dlg, FocusLifecycleCls.META_MODAL_FALLBACK
				)
				var exp_trig: Control = _deref_meta_control(
					export_dlg, FocusLifecycleCls.META_MODAL_TRIGGER
				)
				var exp_key: String = str(
					export_dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER_KEY, "")
				)
				var exp_role: String = str(
					export_dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER_ROLE, "")
				)
				var opened_ok: bool = (
					bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_WIRED, false))
					and bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
					and exp_fb == search_edit
					and exp_trig == exp_btn
					and exp_key == pid
					and exp_role == "export"
				)
				search_edit.grab_focus()
				export_dlg.canceled.emit()
				export_dlg.hide()
				FocusLifecycleCls._restore_modal_focus_deferred(
					weakref(exp_trig),
					weakref(exp_fb),
					weakref(pt.get_viewport()),
					weakref(pt),
					exp_key,
					exp_role
				)
				var restored_ok: bool = (
					not bool(export_dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
					and pt.get_viewport().gui_get_focus_owner() == exp_btn
				)
				if not opened_ok or not restored_ok:
					exports_ok = false
		check_fn.call(
			exports_ok,
			"JSON, GDD, and bundle export dialogs open via FocusLifecycle and restore ExportMenuBtn"
		)

		search_edit.text = ""
		ds.call(&"delete_project", pid)
		ds.call(&"set_active_project", prev_active)
		pt.call(&"_refresh_projects_list")


static func _test_async_busy_focus_helper(root: Node, check_fn: Callable) -> void:
	var box: VBoxContainer = VBoxContainer.new()
	var primary: Button = Button.new()
	var fb1: Button = Button.new()
	var other: Button = Button.new()
	for ctrl: Control in [primary, fb1, other]:
		box.add_child(ctrl)
	root.add_child(box)
	var vp: Viewport = box.get_viewport()

	primary.grab_focus()
	var handed: bool = FocusLifecycleCls.set_button_async_busy(
		primary, true, [fb1, other], true, false
	)
	check_fn.call(
		handed and primary.disabled and vp.gui_get_focus_owner() == fb1
		and bool(primary.get_meta(FocusLifecycleCls.META_ASYNC_RESTORE, false)),
		"FocusLifecycle.set_button_async_busy hands focus to fallback and stores restore metadata"
	)

	# Repeated busy calls while already disabled must preserve restore metadata.
	FocusLifecycleCls.set_button_async_busy(primary, true, [fb1, other], true, false)
	var restored: bool = FocusLifecycleCls.set_button_async_busy(primary, false, [], true, false)
	check_fn.call(
		restored and not primary.disabled and vp.gui_get_focus_owner() == primary
		and not primary.has_meta(FocusLifecycleCls.META_ASYNC_RESTORE),
		"FocusLifecycle.set_button_async_busy restores focus on enable after repeated busy ticks"
	)

	# Non-stealing: moving focus away from fallback prevents restore from stealing focus.
	primary.grab_focus()
	FocusLifecycleCls.set_button_async_busy(primary, true, [fb1], true, false)
	other.grab_focus()
	var stole: bool = FocusLifecycleCls.set_button_async_busy(primary, false, [], true, false)
	check_fn.call(
		not stole and not primary.disabled and vp.gui_get_focus_owner() == other,
		"FocusLifecycle.set_button_async_busy does not steal focus when user moved elsewhere"
	)

	# WeakRef safety when button or fallback is freed before deferred callbacks run.
	var temp_btn: Button = Button.new()
	var temp_fb: Button = Button.new()
	box.add_child(temp_btn)
	box.add_child(temp_fb)
	var btn_ref: WeakRef = weakref(temp_btn)
	var fb_ref: WeakRef = weakref(temp_fb)
	box.remove_child(temp_btn)
	box.remove_child(temp_fb)
	temp_btn.free()
	temp_fb.free()
	FocusLifecycleCls._apply_async_busy_fallback(btn_ref, [fb_ref])
	FocusLifecycleCls._restore_async_busy_focus(btn_ref, fb_ref)
	check_fn.call(true, "FocusLifecycle async busy deferred workers safely ignore freed WeakRefs")

	root.remove_child(box)
	box.free()


static func _test_screenplay_and_diagnostics_async_focus(root: Node, check_fn: Callable) -> void:
	var sp_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if not (sp_res is PackedScene):
		check_fn.call(false, "screenplay_tab.tscn failed to load for async focus check")
		return
	var sp: Control = (sp_res as PackedScene).instantiate() as Control
	root.add_child(sp)
	var vp: Viewport = sp.get_viewport()
	var export_btn: MenuButton = sp.get(&"_export_menu_btn") as MenuButton
	var import_btn: Button = sp.get(&"_import_btn") as Button
	var ai_draft_btn: Button = sp.get(&"_ai_draft_btn") as Button
	var send_btn: Button = sp.get(&"_send_edited_prompt_btn") as Button
	var search_edit: LineEdit = sp.get(&"_search_edit") as LineEdit
	var script_edit: TextEdit = sp.get(&"_script_edit") as TextEdit
	var steer_drawer: PanelContainer = sp.get(&"_ai_steering_drawer") as PanelContainer

	var sample_beat: Dictionary = {
		"chapter_id": "ch_1",
		"chapter_title": "Chapter 1",
		"coord": "0_0_0",
		"seq_code": "0010",
		"custom_title": "Opening",
		"beat_ids": [1]
	}
	var sample_proj: Dictionary = {
		"id": "async_focus_proj",
		"title": "Async Focus",
		"active_chapter_id": "ch_1",
		"bible": {},
		"chapters": [{"id": "ch_1", "title": "Chapter 1", "grid": {}}],
		"script": {"title_page": {}, "beats": {}}
	}
	sp.set(&"_project", sample_proj)
	sp.set(&"_current_beat", sample_beat)
	sp.call(&"_set_editor_enabled", true)

	# Non-PDF export completion restores focus when on fallback.
	export_btn.grab_focus()
	FocusLifecycleCls.set_button_async_busy(
		export_btn, true, [import_btn, ai_draft_btn, script_edit, search_edit], true, false, true
	)
	var exp_fb_ok: bool = vp.gui_get_focus_owner() == import_btn
	sp.set(&"_export_busy", true)
	sp.call(
		&"_on_text_export_completed",
		{"ok": true, "path": "/tmp/mock.fountain", "ext": "fountain"}
	)
	FocusLifecycleCls._restore_async_busy_focus(weakref(export_btn), weakref(import_btn))
	check_fn.call(
		exp_fb_ok and not export_btn.disabled and vp.gui_get_focus_owner() == export_btn,
		"ScreenplayTab non-PDF export hands focus to fallback and restores _export_menu_btn"
	)

	# Import parse error restores focus to _import_btn.
	import_btn.grab_focus()
	FocusLifecycleCls.set_button_async_busy(
		import_btn, true, [export_btn, ai_draft_btn, script_edit, search_edit], true, false, true
	)
	var imp_fb_ok: bool = vp.gui_get_focus_owner() == export_btn
	sp.set(&"_import_busy", true)
	sp.call(&"_on_import_completed", {"ok": false, "error_code": "parse_failed"})
	FocusLifecycleCls._restore_async_busy_focus(weakref(import_btn), weakref(export_btn))
	check_fn.call(
		imp_fb_ok and not import_btn.disabled and vp.gui_get_focus_owner() == import_btn,
		"ScreenplayTab import parse failure hands focus to fallback and restores _import_btn"
	)

	# SendEditedPromptBtn hands focus to AiDraftBtn and restores on generation error.
	var ev_bus: Node = root.get_node_or_null(^"/root/Events")
	var gen_err_cb: Callable = Callable(sp, &"_on_generation_error")
	if ev_bus != null and ev_bus.is_connected(&"generation_error", gen_err_cb):
		ev_bus.disconnect(&"generation_error", gen_err_cb)
	steer_drawer.visible = true
	send_btn.disabled = false
	send_btn.grab_focus()
	sp.call(&"_start_ai_draft", false)
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(send_btn), [weakref(ai_draft_btn), weakref(script_edit)]
	)
	var send_fb_ok: bool = send_btn.disabled and vp.gui_get_focus_owner() == ai_draft_btn
	if ev_bus != null and not ev_bus.is_connected(&"generation_error", gen_err_cb):
		ev_bus.connect(&"generation_error", gen_err_cb)
	sp.call(&"_on_generation_error", "mock error")
	FocusLifecycleCls._restore_async_busy_focus(weakref(send_btn), weakref(ai_draft_btn))
	check_fn.call(
		send_fb_ok and not send_btn.disabled and vp.gui_get_focus_owner() == send_btn,
		"ScreenplayTab SendEditedPromptBtn hands focus to AiDraftBtn and restores on finish/error"
	)

	# StructuralDiagnosticsPanel.set_ai_busy hands focus from _fix_ai_btn and restores.
	var diag_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/structural_diagnostics_panel.gd") as GDScript
	)
	var diag_panel: PanelContainer = diag_cls.new() as PanelContainer
	root.add_child(diag_panel)
	diag_panel.call(&"set_report", {
		"has_errors": true,
		"has_warnings": false,
		"has_code_fences": false,
		"has_think_blocks": false,
		"issues": [{"severity": "error", "code": "empty_fountain", "params": {}}]
	})
	var fix_btn: Button = diag_panel.get(&"_fix_ai_btn") as Button
	var toggle_btn: Button = diag_panel.get(&"_toggle_btn") as Button
	var issues_rich: RichTextLabel = diag_panel.get(&"_issues_rich") as RichTextLabel
	fix_btn.grab_focus()
	diag_panel.call(&"set_ai_busy", true)
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(fix_btn), [weakref(toggle_btn), weakref(issues_rich)]
	)
	var diag_fb_ok: bool = fix_btn.disabled and vp.gui_get_focus_owner() == toggle_btn
	diag_panel.call(&"set_ai_busy", false)
	FocusLifecycleCls._restore_async_busy_focus(weakref(fix_btn), weakref(toggle_btn))
	check_fn.call(
		diag_fb_ok and not fix_btn.disabled and vp.gui_get_focus_owner() == fix_btn,
		"StructuralDiagnosticsPanel.set_ai_busy hands focus to _toggle_btn and restores"
	)
	root.remove_child(diag_panel)
	diag_panel.free()

	root.remove_child(sp)
	sp.free()


static func _test_ai_settings_async_focus(root: Node, check_fn: Callable) -> void:
	var ai_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if not (ai_res is PackedScene):
		check_fn.call(false, "ai_settings_tab.tscn failed to load for async focus check")
		return
	var tab: Control = (ai_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var vp: Viewport = tab.get_viewport()
	var cancel_btn: Button = tab.get(&"_cancel_pull_btn") as Button
	var custom_pull_btn: Button = tab.get(&"_custom_pull_btn") as Button
	var custom_pull_edit: LineEdit = tab.get(&"_custom_pull_edit") as LineEdit
	var refresh_btn: Button = tab.get(&"_refresh_btn") as Button
	var installed_opt: OptionButton = tab.get(&"_installed_option") as OptionButton
	var use_installed_btn: Button = tab.get(&"_use_installed_btn") as Button
	var fetch_btn: Button = tab.get(&"_fetch_models_btn") as Button
	var preset_opt: OptionButton = tab.get(&"_preset_option") as OptionButton
	var api_key_edit: LineEdit = tab.get(&"_api_key_edit") as LineEdit
	var cloud_tabs: TabContainer = tab.get(&"_cloud_tabs") as TabContainer

	# CancelPullBtn handoff on press.
	cancel_btn.disabled = false
	custom_pull_btn.disabled = false
	cancel_btn.grab_focus()
	tab.call(&"_on_cancel_pull_pressed")
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(cancel_btn),
		[weakref(custom_pull_btn), weakref(custom_pull_edit), weakref(refresh_btn)]
	)
	check_fn.call(
		cancel_btn.disabled and FocusLifecycleCls.is_focusable(vp.gui_get_focus_owner())
		and vp.gui_get_focus_owner() != cancel_btn,
		"AISettingsTab _on_cancel_pull_pressed hands focus to an enabled pull fallback"
	)

	# InstalledOption and UseInstalledBtn handoff when refreshed empty.
	installed_opt.disabled = false
	use_installed_btn.disabled = false
	use_installed_btn.grab_focus()
	var empty_models: Array[String] = []
	tab.set(&"_installed_models", empty_models)
	tab.call(&"_refresh_installed_dropdown")
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(use_installed_btn), [weakref(refresh_btn), weakref(custom_pull_edit)]
	)
	check_fn.call(
		installed_opt.disabled and use_installed_btn.disabled
		and FocusLifecycleCls.is_focusable(vp.gui_get_focus_owner())
		and vp.gui_get_focus_owner() == refresh_btn,
		"AISettingsTab _refresh_installed_dropdown hands focus from disabled _use_installed_btn"
	)

	# Gemini FetchModelsBtn handoff and conditional restore.
	var ev_bus: Node = root.get_node_or_null(^"/root/Events")
	var gem_cb: Callable = Callable(tab, &"_on_gemini_models_fetched")
	var prov_cb: Callable = Callable(tab, &"_on_provider_models_fetched")
	if ev_bus != null and ev_bus.is_connected(&"gemini_models_fetched", gem_cb):
		ev_bus.disconnect(&"gemini_models_fetched", gem_cb)
	cloud_tabs.current_tab = 0
	fetch_btn.disabled = false
	fetch_btn.grab_focus()
	tab.call(&"_on_fetch_models_pressed")
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(fetch_btn), [weakref(preset_opt), weakref(api_key_edit)]
	)
	var gem_fb_ok: bool = fetch_btn.disabled and vp.gui_get_focus_owner() == preset_opt
	if ev_bus != null and not ev_bus.is_connected(&"gemini_models_fetched", gem_cb):
		ev_bus.connect(&"gemini_models_fetched", gem_cb)
	var fetched_models: Array[String] = ["gemini-2.5-flash"]
	tab.call(&"_on_gemini_models_fetched", true, fetched_models, "OK")
	FocusLifecycleCls._restore_async_busy_focus(weakref(fetch_btn), weakref(preset_opt))
	check_fn.call(
		gem_fb_ok and not fetch_btn.disabled and vp.gui_get_focus_owner() == fetch_btn,
		"AISettingsTab Gemini FetchModelsBtn hands focus to _preset_option and restores on finish"
	)

	# Cloud fetch_btn handoff and restore (Claude tab).
	cloud_tabs.current_tab = 1
	var cloud_ui: Dictionary = tab.get(&"_cloud_ui") as Dictionary
	var claude_refs: Dictionary = cloud_ui.get("claude", {}) as Dictionary
	var claude_fetch: Button = claude_refs.get("fetch_btn") as Button
	var claude_opt: OptionButton = claude_refs.get("preset_opt") as OptionButton
	var claude_model: LineEdit = claude_refs.get("model_edit") as LineEdit
	if claude_fetch != null:
		if ev_bus != null and ev_bus.is_connected(&"provider_models_fetched", prov_cb):
			ev_bus.disconnect(&"provider_models_fetched", prov_cb)
		claude_fetch.disabled = false
		claude_fetch.grab_focus()
		tab.call(&"_on_cloud_fetch_models_pressed", "claude")
		FocusLifecycleCls._apply_async_busy_fallback(
			weakref(claude_fetch), [weakref(claude_opt), weakref(claude_model)]
		)
		var claude_fb: Control = vp.gui_get_focus_owner()
		var claude_fb_ok: bool = (
			claude_fetch.disabled and FocusLifecycleCls.is_focusable(claude_fb)
			and claude_fb != claude_fetch
		)
		if ev_bus != null and not ev_bus.is_connected(&"provider_models_fetched", prov_cb):
			ev_bus.connect(&"provider_models_fetched", prov_cb)
		var claude_models: Array[String] = ["claude-sonnet-4-5"]
		tab.call(&"_on_provider_models_fetched", "claude", true, claude_models, "OK")
		FocusLifecycleCls._restore_async_busy_focus(weakref(claude_fetch), weakref(claude_fb))
		check_fn.call(
			claude_fb_ok and not claude_fetch.disabled and vp.gui_get_focus_owner() == claude_fetch,
			"AISettingsTab cloud fetch_btn hands focus to fallback and restores on completion"
		)
	else:
		check_fn.call(false, "AISettingsTab exposes Claude fetch_btn for async focus check")

	root.remove_child(tab)
	tab.free()


static func _test_updater_focus_locale_and_about_scroll(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for updater focus/locale check")
		return
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	var orig_lang: String = str(ds.get(&"language")) if ds != null else "en"
	var main_inst: Control = (main_res as PackedScene).instantiate() as Control
	root.add_child(main_inst)
	var vp: Viewport = main_inst.get_viewport()
	var banner: PanelContainer = main_inst.get(&"_update_banner") as PanelContainer
	var banner_lbl: Label = main_inst.get(&"_update_banner_label") as Label
	var banner_install_btn: Button = main_inst.get(&"_update_banner_install_btn") as Button
	var banner_open_btn: Button = main_inst.get(&"_update_banner_open_btn") as Button
	var about_dlg: AcceptDialog = main_inst.get(&"_about_dialog") as AcceptDialog
	var about_chk_btn: Button = about_dlg.get(&"_check_updates_btn") as Button
	var about_install_btn: Button = about_dlg.get(&"_install_update_btn") as Button
	var about_status_lbl: Label = about_dlg.get(&"_update_status_lbl") as Label
	var about_auto_chk: CheckBox = about_dlg.get(&"_auto_check_box") as CheckBox
	var about_scroll: ScrollContainer = about_dlg.get(&"_scroll") as ScrollContainer

	# 1. UpdateBannerInstallBtn focus handoff when transitioning to verifying.
	banner.visible = true
	banner_install_btn.visible = true
	banner_install_btn.disabled = false
	main_inst.set(&"_banner_latest_version", "2.0.0")
	main_inst.set(&"_banner_current_version", "1.2.0")
	about_dlg.set(&"_update_status", {"latest_version": "2.0.0", "current_version": "1.2.0"})
	banner_install_btn.grab_focus()
	main_inst.call(&"_on_update_install_progress", "verifying", 100.0)
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(banner_install_btn), [weakref(banner_open_btn)]
	)
	check_fn.call(
		banner_install_btn.disabled and vp.gui_get_focus_owner() == banner_open_btn,
		"MainController hands focus away from disabled UpdateBannerInstallBtn"
	)

	# 2. EN/RU locale switch preserves live install progress across all 4 stages.
	var stages_ok: bool = true
	for stage_pair: Array in [
		["checksums", 0.0, false],
		["downloading", 42.0, false],
		["verifying", 100.0, true],
		["extracting", 100.0, true]
	]:
		var stage_name: String = str(stage_pair[0])
		var stage_pct: float = float(stage_pair[1])
		var expect_disabled: bool = bool(stage_pair[2])
		main_inst.call(&"_on_update_install_progress", stage_name, stage_pct)
		for lang: String in ["ru", "en"]:
			if ds != null:
				ds.set(&"language", lang)
			main_inst.call(&"_apply_localized_header")
			var expected_msg: String = str(
				main_inst.call(&"_format_install_stage", stage_name, stage_pct)
			)
			if banner_lbl.text != expected_msg or about_status_lbl.text != expected_msg:
				stages_ok = false
			if banner_install_btn.disabled != expect_disabled:
				stages_ok = false
			if about_install_btn.disabled != expect_disabled or not about_chk_btn.disabled:
				stages_ok = false
	check_fn.call(
		stages_ok,
		"EN/RU switch preserves checksums/downloading/verifying/extracting progress"
	)

	# 3. AboutDialog _check_updates_btn and _install_update_btn focus handoff.
	about_dlg.call(&"open_centered")
	about_dlg.call(&"apply_update_status", {
		"state": "up_to_date", "current_version": "1.2.0", "latest_version": "1.2.0"
	})
	about_chk_btn.grab_focus()
	about_dlg.call(&"set_checking_state")
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(about_chk_btn), [weakref(about_auto_chk), weakref(about_dlg.get_ok_button())]
	)
	var chk_handoff_ok: bool = (
		about_chk_btn.disabled and about_dlg.gui_get_focus_owner() == about_auto_chk
	)
	about_dlg.call(&"apply_update_status", {
		"state": "up_to_date", "current_version": "1.2.0", "latest_version": "1.2.0"
	})
	FocusLifecycleCls._restore_async_busy_focus(weakref(about_chk_btn), weakref(about_auto_chk))
	check_fn.call(
		chk_handoff_ok and not about_chk_btn.disabled
		and about_dlg.gui_get_focus_owner() == about_chk_btn,
		"AboutDialog _check_updates_btn hands focus while checking and restores on finish"
	)

	about_install_btn.visible = true
	about_install_btn.disabled = false
	about_install_btn.grab_focus()
	about_dlg.call(&"apply_install_progress", "extracting", 100.0)
	FocusLifecycleCls._apply_async_busy_fallback(
		weakref(about_install_btn), [weakref(about_auto_chk), weakref(about_dlg.get_ok_button())]
	)
	check_fn.call(
		about_install_btn.disabled
		and FocusLifecycleCls.is_focusable(about_dlg.gui_get_focus_owner())
		and about_dlg.gui_get_focus_owner() != about_install_btn,
		"AboutDialog _install_update_btn hands focus to enabled sibling during extracting"
	)

	# 4. AboutDialog ScrollContainer keyboard focus and Up/Down/PageUp/PageDown scrolling.
	about_dlg.size = Vector2i(600, 220)
	about_scroll.size = Vector2(580, 140)
	var about_vbar: VScrollBar = about_scroll.get_v_scroll_bar()
	if about_vbar != null and about_vbar.max_value <= 0.0:
		about_vbar.max_value = 1000.0
	about_scroll.scroll_vertical = 0
	var focusable_scroll: bool = (
		about_scroll != null
		and about_scroll.focus_mode == Control.FOCUS_ALL
		and FocusLifecycleCls.is_focusable(about_scroll)
	)
	about_scroll.grab_focus()
	about_dlg.call(&"_on_scroll_gui_input", _make_key_event(KEY_DOWN))
	var after_down: int = about_scroll.scroll_vertical
	about_dlg.call(&"_on_scroll_gui_input", _make_key_event(KEY_PAGEDOWN))
	var after_pgdn: int = about_scroll.scroll_vertical
	about_dlg.call(&"_on_scroll_gui_input", _make_key_event(KEY_UP))
	var after_up: int = about_scroll.scroll_vertical
	about_dlg.call(&"_on_scroll_gui_input", _make_key_event(KEY_PAGEUP))
	var after_pgup: int = about_scroll.scroll_vertical
	check_fn.call(
		focusable_scroll
		and about_dlg.gui_get_focus_owner() == about_scroll
		and after_down > 0
		and after_pgdn > after_down
		and after_up < after_pgdn
		and after_pgup < after_up,
		"AboutDialog ScrollContainer accepts focus and scrolls with Up/Down/PageUp/PageDown"
	)
	about_dlg.hide()

	if ds != null:
		ds.set(&"language", orig_lang)
	root.remove_child(main_inst)
	main_inst.free()
