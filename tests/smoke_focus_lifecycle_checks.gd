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
	_test_entity_tag_picker_keys_and_focus(root, check_fn)
	_test_beat_slot_dialog_picker_and_chips(root, check_fn)
	_test_entity_registry_panel_focus(root, check_fn)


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
				sp_inst.get(&"_tp_date_edit")
			]),
			"ScreenplayTab TitlePageDialog registers all four LineEdits for Enter"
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

