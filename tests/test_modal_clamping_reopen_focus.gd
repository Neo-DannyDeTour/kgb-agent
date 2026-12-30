## Headless regression tests for FocusLifecycle modal clamping, reopen, Escape, and localization.
extends SceneTree

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

var _beat_slot_dialog_cls: GDScript = null
var _entity_registry_panel_cls: GDScript = null
var _post_gen_review_dialog_cls: GDScript = null
var _started: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_async_suite()
	return false


func _run_async_suite() -> void:
	print("=== Modal Clamping, Reopen & Localization Tests ===")
	_beat_slot_dialog_cls = (
		ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	)
	_entity_registry_panel_cls = (
		ResourceLoader.load("res://scripts/ui/entity_registry_panel.gd") as GDScript
	)
	_post_gen_review_dialog_cls = (
		ResourceLoader.load("res://scripts/ui/post_gen_review_dialog.gd") as GDScript
	)
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_lang: String = str(ds.get("language")) if ds != null else "en"
	var prev_root_size: Vector2i = root.size

	_test_focus_lifecycle_min_size_clamping_and_metadata()
	await _test_beat_slot_dialog_reopen_on_invalid_seq_and_restore_focus()
	_test_compact_viewport_clamping_all_three_dialogs()
	_test_dropdown_escape_collapses_only_list_and_focuses_input()
	await _test_entity_registry_delete_dialog_scroll_and_focus_restore()
	_test_dialog_button_localization_en_and_ru(ds)
	await _test_post_gen_review_dialog_live_locale_focus_preservation(ds)

	root.size = prev_root_size
	if ds != null:
		ds.set("language", prev_lang)
	print(
		"=== Modal Clamping, Reopen & Localization Summary: %d passed, %d failed ==="
		% [_passes, _failures]
	)
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)


func _make_key_event(keycode: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	return ev


func _test_focus_lifecycle_min_size_clamping_and_metadata() -> void:
	var svp: SubViewport = SubViewport.new()
	svp.size = Vector2i(400, 300)
	root.add_child(svp)

	var dlg: ConfirmationDialog = ConfirmationDialog.new()
	dlg.min_size = Vector2i(520, 480)
	dlg.size = Vector2i(640, 680)
	svp.add_child(dlg)

	FocusLifecycleCls.open_modal(dlg)
	var saved_min: Variant = dlg.get_meta(FocusLifecycleCls.META_MODAL_ORIG_MIN_SIZE, Vector2i.ZERO)
	_check(
		dlg.size == Vector2i(360, 270)
		and dlg.min_size == Vector2i(360, 270)
		and saved_min == Vector2i(520, 480),
		"FocusLifecycle clamps both size and min_size on compact viewport and stores original min"
	)
	dlg.hide()

	svp.size = Vector2i(1280, 800)
	FocusLifecycleCls.open_modal(dlg)
	_check(
		dlg.size == Vector2i(640, 680) and dlg.min_size == Vector2i(520, 480),
		"FocusLifecycle restores original size and min_size metadata on larger viewport"
	)
	dlg.hide()

	root.remove_child(svp)
	svp.free()


func _test_beat_slot_dialog_reopen_on_invalid_seq_and_restore_focus() -> void:
	root.size = Vector2i(1280, 720)
	var trigger_btn: Button = Button.new()
	trigger_btn.text = "Cell A1"
	root.add_child(trigger_btn)
	trigger_btn.grab_focus()

	var dlg: ConfirmationDialog = _beat_slot_dialog_cls.new() as ConfirmationDialog
	root.add_child(dlg)

	var saved_coords: Array[String] = []
	var saved_seqs: Array[String] = []
	dlg.connect(&"slot_saved", func(coord: String, cell: Dictionary) -> void:
		saved_coords.append(coord)
		saved_seqs.append(str(cell.get("seq_code", "")))
	)

	var chapter: Dictionary = {
		"id": "ch_1",
		"matrix": {
			"cells": {
				"a0_r0_c1": {
					"beat_uid": "u_existing",
					"seq_code": "0100",
					"custom_title": "Existing Beat",
					"beat_ids": []
				}
			}
		}
	}
	dlg.call(&"open_for_cell", "a0_r0_c0", {}, "0200", [], chapter, {"chapters": [chapter]})
	await process_frame

	var seq_edit: LineEdit = dlg.get(&"_seq_edit") as LineEdit
	var custom_edit: LineEdit = dlg.get(&"_custom_title_edit") as LineEdit
	var seq_err: Label = dlg.get(&"_seq_error_label") as Label
	seq_edit.text = "0100"
	custom_edit.text = "Conflicting Beat"

	# Simulate AcceptDialog confirmation hiding then emitting confirmed.
	dlg.hide()
	dlg.confirmed.emit()
	await process_frame

	var trig_ref: Variant = dlg.get_meta(FocusLifecycleCls.META_MODAL_TRIGGER, null)
	var trig_obj: Variant = (trig_ref as WeakRef).get_ref() if trig_ref is WeakRef else null
	_check(
		dlg.visible
		and seq_err.visible
		and bool(dlg.get_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false))
		and trig_obj == trigger_btn
		and saved_coords.is_empty(),
		"BeatSlotDialog SEQ validation failure reopens modal and preserves META_MODAL_TRIGGER"
	)
	_check(
		dlg.gui_get_focus_owner() == seq_edit,
		"BeatSlotDialog keeps focus on _seq_edit after validation failure reopen"
	)

	# Fix SEQ code and confirm; focus must restore to the originating trigger control.
	seq_edit.text = "0200"
	dlg.hide()
	dlg.confirmed.emit()
	await process_frame

	_check(
		saved_coords == ["a0_r0_c0"] and saved_seqs == ["0200"]
		and root.gui_get_focus_owner() == trigger_btn,
		"BeatSlotDialog restores focus to originating control after subsequent valid save"
	)

	root.remove_child(dlg)
	dlg.free()
	root.remove_child(trigger_btn)
	trigger_btn.free()


func _test_compact_viewport_clamping_all_three_dialogs() -> void:
	for vp_size: Vector2i in [Vector2i(853, 480), Vector2i(640, 360)]:
		var svp: SubViewport = SubViewport.new()
		svp.size = vp_size
		root.add_child(svp)
		var max_w: int = int(floorf(float(vp_size.x) * UIFeedbackCls.MAX_DIALOG_VIEWPORT_RATIO))
		var max_h: int = int(floorf(float(vp_size.y) * UIFeedbackCls.MAX_DIALOG_VIEWPORT_RATIO))

		var bsd: ConfirmationDialog = _beat_slot_dialog_cls.new() as ConfirmationDialog
		svp.add_child(bsd)
		bsd.call(&"open_for_cell", "a0_r0_c0", {}, "0100", [], {}, {})
		_check(
			bsd.size.x <= max_w and bsd.size.y <= max_h
			and bsd.min_size.x <= bsd.size.x and bsd.min_size.y <= bsd.size.y,
			"BeatSlotDialog clamps size and min_size to 90%% on %dx%d viewport" % [
				vp_size.x, vp_size.y
			]
		)
		bsd.hide()

		var reg: PanelContainer = _entity_registry_panel_cls.new() as PanelContainer
		svp.add_child(reg)
		var proj: Dictionary = {
			"bible": {
				"entities": [
					{"id": "e1", "type": "character", "display_name": "Agent", "slug": "agent"}
				]
			}
		}
		reg.call(&"set_project", proj)
		reg.call(&"_open_entity_dialog", "")
		var edit_dlg: ConfirmationDialog = reg.get(&"_edit_dialog") as ConfirmationDialog
		_check(
			edit_dlg.visible
			and edit_dlg.size.x <= max_w and edit_dlg.size.y <= max_h
			and edit_dlg.min_size.x <= edit_dlg.size.x
			and edit_dlg.min_size.y <= edit_dlg.size.y,
			"EntityRegistryPanel _edit_dialog clamps to 90%% on %dx%d viewport" % [
				vp_size.x, vp_size.y
			]
		)
		edit_dlg.hide()

		reg.call(&"_on_delete_requested", "e1")
		var del_dlg: ConfirmationDialog = reg.get(&"_del_dialog") as ConfirmationDialog
		_check(
			del_dlg.visible
			and del_dlg.size.x <= max_w and del_dlg.size.y <= max_h
			and del_dlg.min_size.x <= del_dlg.size.x
			and del_dlg.min_size.y <= del_dlg.size.y,
			"EntityRegistryPanel _del_dialog clamps to 90%% on %dx%d viewport" % [
				vp_size.x, vp_size.y
			]
		)
		del_dlg.hide()

		root.remove_child(svp)
		svp.free()


func _test_dropdown_escape_collapses_only_list_and_focuses_input() -> void:
	root.size = Vector2i(1280, 720)
	var dlg: ConfirmationDialog = _beat_slot_dialog_cls.new() as ConfirmationDialog
	root.add_child(dlg)
	var ents: Array = [
		{"id": "c1", "type": "character", "display_name": "Alice", "slug": "alice"},
		{"id": "c2", "type": "location", "display_name": "Dock", "slug": "dock"}
	]
	dlg.call(&"open_for_cell", "a0_r0_c0", {}, "0100", ents, {}, {})

	var beat_input: LineEdit = dlg.get(&"_beat_input") as LineEdit
	var beat_list: ItemList = dlg.get(&"_beat_list") as ItemList
	dlg.set(&"_catalog_expanded", true)
	dlg.call(&"_update_picker_list", "")
	beat_list.grab_focus()
	beat_list.gui_input.emit(_make_key_event(KEY_ESCAPE))
	_check(
		not beat_list.visible
		and not bool(dlg.get(&"_catalog_expanded"))
		and dlg.visible
		and dlg.gui_get_focus_owner() == beat_input,
		"Escape inside _beat_list collapses only the list and focuses _beat_input"
	)

	var picker: VBoxContainer = dlg.get(&"_entity_picker") as VBoxContainer
	var search_edit: LineEdit = picker.get(&"_search_edit") as LineEdit
	var entity_list: ItemList = picker.get(&"_entity_list") as ItemList
	picker.set(&"_list_expanded", true)
	picker.call(&"_update_picker_list", "")
	entity_list.grab_focus()
	entity_list.gui_input.emit(_make_key_event(KEY_ESCAPE))
	_check(
		not entity_list.visible
		and not bool(picker.get(&"_list_expanded"))
		and dlg.visible
		and dlg.gui_get_focus_owner() == search_edit,
		"Escape inside _entity_list collapses only the list and focuses _search_edit"
	)

	dlg.hide()
	root.remove_child(dlg)
	dlg.free()


func _test_entity_registry_delete_dialog_scroll_and_focus_restore() -> void:
	root.size = Vector2i(1280, 720)
	var panel: PanelContainer = _entity_registry_panel_cls.new() as PanelContainer
	root.add_child(panel)

	var cells: Dictionary = {}
	for i: int in range(10):
		cells["a0_r%d_c0" % i] = {
			"beat_uid": "u_%d" % i,
			"seq_code": "%02d00" % (i + 1),
			"custom_title": "Scene %d" % (i + 1),
			"entity_tags": {"character_ids": ["e1"]}
		}
	var proj: Dictionary = {
		"bible": {
			"entities": [
				{"id": "e1", "type": "character", "display_name": "Agent", "slug": "agent"}
			]
		},
		"chapters": [{"id": "ch_1", "title": "Ch 1", "matrix": {"cells": cells}}]
	}
	panel.call(&"set_project", proj)

	var list_vbox: VBoxContainer = panel.get(&"_list_vbox") as VBoxContainer
	var del_btn: Button = _find_tagged_button(list_vbox, "e1", "delete")
	_check(del_btn != null, "EntityRegistryPanel exposes tagged delete button for e1")
	if del_btn != null:
		del_btn.grab_focus()
	panel.call(&"_on_delete_requested", "e1")

	var del_dlg: ConfirmationDialog = panel.get(&"_del_dialog") as ConfirmationDialog
	var del_msg: Label = panel.get(&"_del_msg_lbl") as Label
	var del_chk: CheckBox = panel.get(&"_del_cleanup_chk") as CheckBox
	var msg_parent: Node = del_msg.get_parent()
	var scroll_above_chk: bool = (
		msg_parent is ScrollContainer
		and (msg_parent as ScrollContainer).horizontal_scroll_mode
		== ScrollContainer.SCROLL_MODE_DISABLED
		and msg_parent.get_parent() == del_chk.get_parent()
		and msg_parent.get_index() < del_chk.get_index()
	)
	_check(
		scroll_above_chk and del_chk.visible and del_msg.text.contains("... (+2)"),
		"EntityRegistryPanel _del_dialog wraps _del_msg_lbl in ScrollContainer above cleanup chk"
	)

	del_dlg.hide()
	del_dlg.canceled.emit()
	await process_frame
	_check(
		del_btn != null and root.gui_get_focus_owner() == del_btn,
		"EntityRegistryPanel _del_dialog restores focus to triggering delete button on close"
	)

	root.remove_child(panel)
	panel.free()


func _test_dialog_button_localization_en_and_ru(ds: Node) -> void:
	var events_bus: Node = root.get_node_or_null(^"Events")
	if ds != null:
		ds.set("language", "en")

	var bsd: ConfirmationDialog = _beat_slot_dialog_cls.new() as ConfirmationDialog
	var reg: PanelContainer = _entity_registry_panel_cls.new() as PanelContainer
	root.add_child(bsd)
	root.add_child(reg)
	bsd.call(&"_apply_localization")
	reg.call(&"apply_localization")

	var edit_dlg: ConfirmationDialog = reg.get(&"_edit_dialog") as ConfirmationDialog
	var del_dlg: ConfirmationDialog = reg.get(&"_del_dialog") as ConfirmationDialog
	_check(
		bsd.ok_button_text == "Save" and bsd.cancel_button_text == "Cancel"
		and edit_dlg.ok_button_text == "Save" and edit_dlg.cancel_button_text == "Cancel"
		and del_dlg.ok_button_text == "Delete" and del_dlg.cancel_button_text == "Cancel",
		"BeatSlotDialog and EntityRegistryPanel dialogs localize EN OK/Cancel buttons"
	)

	if ds != null:
		ds.set("language", "ru")
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		events_bus.emit_signal(&"language_changed", "ru")
	else:
		bsd.call(&"_apply_localization")
		reg.call(&"apply_localization")

	_check(
		bsd.ok_button_text == "Сохранить" and bsd.cancel_button_text == "Отмена"
		and edit_dlg.ok_button_text == "Сохранить" and edit_dlg.cancel_button_text == "Отмена"
		and del_dlg.ok_button_text == "Удалить" and del_dlg.cancel_button_text == "Отмена",
		"BeatSlotDialog and EntityRegistryPanel dialogs localize RU OK/Cancel buttons"
	)

	root.remove_child(bsd)
	bsd.free()
	root.remove_child(reg)
	reg.free()


func _test_post_gen_review_dialog_live_locale_focus_preservation(ds: Node) -> void:
	var events_bus: Node = root.get_node_or_null(^"Events")
	if ds != null:
		ds.set("language", "en")

	var dlg: ConfirmationDialog = _post_gen_review_dialog_cls.new() as ConfirmationDialog
	root.add_child(dlg)
	var proposals: Dictionary = {
		"strict_user_lore": false,
		"new_characters": [
			{"display_name": "Agent Volkov", "slug": "agent_volkov"},
			{"display_name": "Courier M", "slug": "courier_m"}
		],
		"new_locations": [
			{"display_name": "Harbor Vault", "slug": "harbor_vault"}
		],
		"beat_entity_tags": [
			{
				"seq_code": "0100",
				"display_name": "Agent Volkov",
				"entity_type": "character",
				"is_new": true
			}
		],
		"beat_updates": [
			{
				"seq_code": "0100",
				"beat_title": "Prologue",
				"proposed_title": "Dockside Ambush",
				"proposed_notes": "Synopsis update."
			}
		]
	}
	dlg.call(&"open_with_proposals", proposals)
	await process_frame

	# Focus second character checkbox, switch EN -> RU, verify focus stays on rebuilt control.
	var char_rows_en: Array = dlg.get(&"_char_rows") as Array
	var cb_en: CheckBox = (char_rows_en[1] as Dictionary)["check"] as CheckBox
	cb_en.grab_focus()
	if ds != null:
		ds.set("language", "ru")
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		events_bus.emit_signal(&"language_changed", "ru")
	else:
		dlg.call(&"apply_localization")
	await process_frame

	var char_rows_ru: Array = dlg.get(&"_char_rows") as Array
	var cb_ru: CheckBox = (char_rows_ru[1] as Dictionary)["check"] as CheckBox
	_check(
		cb_ru != null and dlg.gui_get_focus_owner() == cb_ru,
		"PostGenReviewDialog preserves proposal CheckBox focus across live EN->RU switch"
	)

	# Focus beat target-field OptionButton, switch RU -> EN, verify focus stays on rebuilt picker.
	var beat_rows_ru: Array = dlg.get(&"_beat_rows") as Array
	var opt_ru: OptionButton = (beat_rows_ru[0] as Dictionary)["field_opt"] as OptionButton
	opt_ru.grab_focus()
	if ds != null:
		ds.set("language", "en")
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		events_bus.emit_signal(&"language_changed", "en")
	else:
		dlg.call(&"apply_localization")
	await process_frame

	var beat_rows_en: Array = dlg.get(&"_beat_rows") as Array
	var opt_en: OptionButton = (beat_rows_en[0] as Dictionary)["field_opt"] as OptionButton
	_check(
		opt_en != null and dlg.gui_get_focus_owner() == opt_en,
		"PostGenReviewDialog preserves beat target-field OptionButton focus across live RU->EN"
	)

	dlg.hide()
	root.remove_child(dlg)
	dlg.free()


func _find_tagged_button(node: Node, item_key: String, role: String) -> Button:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return null
	if node is Button:
		var btn: Button = node
		if (
			str(btn.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == item_key
			and str(btn.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == role
		):
			return btn
	for child: Node in node.get_children():
		var found: Button = _find_tagged_button(child, item_key, role)
		if found != null:
			return found
	return null
