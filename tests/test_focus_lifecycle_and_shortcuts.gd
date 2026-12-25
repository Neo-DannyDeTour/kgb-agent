## Headless verification suite for BeatBankCard, BeatTimelineEditor, and TextEditFocusHelper.
extends SceneTree

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

var _beat_bank_card_cls: GDScript = null
var _beat_matrix_cell_cls: GDScript = null
var _beat_slot_dialog_cls: GDScript = null
var _loc_cls: GDScript = null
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
	print("=== Focus Lifecycle & Shortcut Contract Checks ===")
	_beat_bank_card_cls = ResourceLoader.load("res://scripts/ui/beat_bank_card.gd") as GDScript
	_beat_matrix_cell_cls = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	_beat_slot_dialog_cls = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	_loc_cls = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	_test_beat_bank_card_inline_edit_and_pickup()
	_test_append_bank_card_wiring()
	await _test_beat_studio_rebuild_focus_preservation()
	_test_timeline_editor_keyboard_delete()
	_test_text_edit_focus_helper_ctrl_tab_escape()
	_test_screenplay_tab_ctrl_tab_escape()
	_test_inline_edit_tooltip_copy()
	print(
		"=== Focus Lifecycle & Shortcuts Summary: %d passed, %d failed ==="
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


func _make_key_event(
	keycode: Key,
	pressed: bool = true,
	shift_held: bool = false,
	ctrl_held: bool = false,
	alt_held: bool = false,
	echo: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = pressed
	ev.shift_pressed = shift_held
	ev.ctrl_pressed = ctrl_held
	ev.alt_pressed = alt_held
	ev.echo = echo
	return ev


func _make_mouse_click(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	return ev


func _test_beat_bank_card_inline_edit_and_pickup() -> void:
	root.size = Vector2i(1280, 720)
	_beat_matrix_cell_cls.call(&"clear_kb_drag_payload")
	var card: PanelContainer = _beat_bank_card_cls.new() as PanelContainer
	root.add_child(card)
	card.call(&"setup", {
		"uid": "bank_1",
		"beat_ids": [1],
		"custom_title": "Original Title",
		"synopsis": "Original Synopsis",
		"locked": false
	})

	var edited_events: Array[Dictionary] = []
	card.connect(&"inline_edited", func(uid: String, title: String, syn: String) -> void:
		edited_events.append({"uid": uid, "title": title, "syn": syn})
	)

	card.grab_focus()
	_check(card.has_focus(), "BeatBankCard accepts initial focus")

	# Modified E should not open inline edit
	card.call(&"_gui_input", _make_key_event(KEY_E, true, true, false))
	_check(not bool(card.get(&"_editing_inline")), "Shift+E does not open inline edit")
	card.call(&"_gui_input", _make_key_event(KEY_E, true, false, true))
	_check(not bool(card.get(&"_editing_inline")), "Ctrl+E does not open inline edit")

	# F2 opens inline edit and Escape cancels + restores focus without emitting inline_edited
	card.call(&"_gui_input", _make_key_event(KEY_F2))
	var title_edit: LineEdit = card.get(&"_title_edit") as LineEdit
	_check(
		bool(card.get(&"_editing_inline")) and title_edit != null and title_edit.visible,
		"F2 opens BeatBankCard inline edit"
	)
	_check(title_edit.has_focus(), "F2 focuses _title_edit on BeatBankCard")
	title_edit.text = "Unsaved Change"
	card.call(&"_on_title_edit_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not bool(card.get(&"_editing_inline"))
		and not title_edit.visible
		and edited_events.is_empty()
		and card.has_focus(),
		"Escape cancels inline edit without emitting inline_edited and restores card focus"
	)

	# E opens inline edit; no-op commit restores focus without emitting inline_edited
	card.call(&"_gui_input", _make_key_event(KEY_E))
	_check(bool(card.get(&"_editing_inline")), "Unmodified E opens BeatBankCard inline edit")
	card.call(&"commit_inline_edit")
	_check(
		not bool(card.get(&"_editing_inline"))
		and edited_events.is_empty()
		and card.has_focus(),
		"No-op commit_inline_edit restores focus to BeatBankCard without emitting signal"
	)

	# Click-vs-drag: drag movement (>= 8px) does not open inline edit; plain click does
	card.call(&"_gui_input", _make_mouse_click(Vector2(10.0, 10.0), true))
	_check(
		bool(card.get(&"_press_pending")),
		"Left mouse press arms _press_pending on BeatBankCard without opening inline edit"
	)
	card.call(&"_gui_input", _make_mouse_click(Vector2(28.0, 10.0), false))
	_check(
		not bool(card.get(&"_editing_inline")) and not bool(card.get(&"_press_pending")),
		"Mouse drag movement >= 8px does not trigger BeatBankCard inline edit"
	)
	card.call(&"_gui_input", _make_mouse_click(Vector2(10.0, 10.0), true))
	card.call(&"_gui_input", _make_mouse_click(Vector2(12.0, 11.0), false))
	_check(
		bool(card.get(&"_editing_inline")),
		"Plain left-click on BeatBankCard opens inline edit"
	)
	card.call(&"cancel_inline_edit")

	# Preserved keyboard pickup / cancel via M and Escape
	card.grab_focus()
	card.call(&"_gui_input", _make_key_event(KEY_M))
	var kb_payload: Dictionary = _beat_matrix_cell_cls.call(&"get_kb_drag_payload")
	_check(
		bool(_beat_matrix_cell_cls.call(&"has_kb_drag_payload"))
		and str(kb_payload.get("uid", "")) == "bank_1",
		"M key still picks up BeatBankCard into keyboard drag payload"
	)
	card.call(&"_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not bool(_beat_matrix_cell_cls.call(&"has_kb_drag_payload")),
		"Escape still clears BeatBankCard keyboard drag payload"
	)

	root.remove_child(card)
	card.free()


func _test_append_bank_card_wiring() -> void:
	var bank_list: VBoxContainer = VBoxContainer.new()
	root.add_child(bank_list)
	var by_uid: Dictionary = {}
	var probe: _BankHandlerProbe = _BankHandlerProbe.new()
	var card_data: Dictionary = {
		"uid": "bank_appended",
		"beat_ids": [2],
		"custom_title": "Appended",
		"synopsis": "Initial",
		"locked": false
	}
	_beat_slot_dialog_cls.call(
		&"append_bank_card", bank_list, by_uid, card_data, _beat_bank_card_cls, probe
	)
	var card: Control = by_uid.get("bank_appended") as Control
	_check(card != null, "append_bank_card registers card in bank_cards_by_uid")
	_check(
		card != null
		and str(card.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "bank_appended",
		"append_bank_card tags card with FocusLifecycle item key matching card_uid"
	)
	if card != null:
		card.call(&"begin_inline_edit", false)
		var title_edit: LineEdit = card.get(&"_title_edit") as LineEdit
		title_edit.text = "Renamed Appended"
		card.call(&"commit_inline_edit")
		card.call(&"_drop_data", Vector2.ZERO, {
			"type": "kgb_matrix_multi",
			"from_coords": ["a0_r0_c0", "a0_r0_c1"]
		})
	_check(
		probe.edited_uid == "bank_appended" and probe.edited_title == "Renamed Appended",
		"append_bank_card wires inline_edited signal to handler"
	)
	_check(
		probe.multi_dropped == ["a0_r0_c0", "a0_r0_c1"],
		"append_bank_card wires multi_cells_dropped signal to handler"
	)
	root.remove_child(bank_list)
	bank_list.free()


func _test_beat_studio_rebuild_focus_preservation() -> void:
	root.size = Vector2i(1440, 860)
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")

	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "BankFocusTest", "Ch 1", 1, 2, 2, ""
	)
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	ch0["beat_bank"] = [
		{
			"uid": "bank_a",
			"beat_ids": [1],
			"custom_title": "Card A",
			"synopsis": "Syn A",
			"locked": false
		},
		{
			"uid": "bank_b",
			"beat_ids": [2],
			"custom_title": "Card B",
			"synopsis": "Syn B",
			"locked": false
		}
	]
	tab.set(&"_project", proj)
	tab.call(&"_rebuild_bank_ui")
	await process_frame

	var cards_by_uid: Dictionary = tab.get(&"_bank_cards_by_uid")
	var old_card_b: Control = cards_by_uid.get("bank_b") as Control
	_check(old_card_b != null, "BeatStudioTab built BeatBankCard for bank_b")
	if old_card_b != null:
		old_card_b.grab_focus()
		old_card_b.call(&"_gui_input", _make_key_event(KEY_F2))
		var title_edit: LineEdit = old_card_b.get(&"_title_edit") as LineEdit
		var syn_edit: TextEdit = old_card_b.get(&"_synopsis_edit") as TextEdit
		title_edit.text = "Card B Updated"
		syn_edit.text = "Updated Synopsis"
		old_card_b.call(&"commit_inline_edit")
		await process_frame

		var updated_map: Dictionary = tab.get(&"_bank_cards_by_uid")
		var rebuilt_card_b: Control = updated_map.get("bank_b") as Control
		var bank_arr: Array = ch0["beat_bank"]
		var bank_b_data: Dictionary = bank_arr[1]
		_check(
			str(bank_b_data.get("custom_title", "")) == "Card B Updated"
			and str(bank_b_data.get("synopsis", "")) == "Updated Synopsis",
			"BeatBankCard keyboard commit persists title and synopsis in BeatStudioTab"
		)
		_check(
			rebuilt_card_b != null
			and rebuilt_card_b != old_card_b
			and rebuilt_card_b.has_focus(),
			"BeatStudioTab._rebuild_bank_ui restores focus to rebuilt BeatBankCard matching uid"
		)

		# Also verify append_bank_card inside BeatStudioTab emits inline_edited and restores focus
		var bank_list: VBoxContainer = tab.get(&"_bank_list") as VBoxContainer
		var new_card_d: Dictionary = {
			"uid": "bank_c",
			"beat_ids": [3],
			"custom_title": "Card C",
			"synopsis": "Syn C",
			"locked": false
		}
		bank_arr.append(new_card_d)
		_beat_slot_dialog_cls.call(
			&"append_bank_card", bank_list, updated_map, new_card_d, _beat_bank_card_cls, tab
		)
		var card_c: Control = updated_map.get("bank_c") as Control
		_check(card_c != null, "BeatSlotDialog.append_bank_card added bank_c in BeatStudioTab")
		if card_c != null:
			card_c.grab_focus()
			card_c.call(&"_gui_input", _make_key_event(KEY_E))
			var c_title: LineEdit = card_c.get(&"_title_edit") as LineEdit
			c_title.text = "Card C Edited"
			card_c.call(&"commit_inline_edit")
			await process_frame
			var rebuilt_c: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get(
				"bank_c"
			) as Control
			var c_data: Dictionary = bank_arr[2]
			_check(
				str(c_data.get("custom_title", "")) == "Card C Edited"
				and rebuilt_c != null
				and rebuilt_c.has_focus(),
				"Appended card inline edit saves via BeatStudioTab and keeps focus on bank_c"
			)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.set(&"active_project_id", prev_active_id)


func _test_timeline_editor_keyboard_delete() -> void:
	root.size = Vector2i(1440, 860)
	var scene_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	var editor: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(editor)

	editor.set(&"_breakdown", {
		"id": "test_tl",
		"title": {"en": "Test Timeline", "ru": "Тест"},
		"duration_sec": 300,
		"entries": [
			{"time_sec": 10, "end_sec": 20, "time_str": "00:10", "label": {"en": "M1"}, "beat_ids": [1]},
			{"time_sec": 50, "end_sec": 60, "time_str": "00:50", "label": {"en": "M2"}, "beat_ids": [2]},
			{"time_sec": 100, "end_sec": 110, "time_str": "01:40", "label": {"en": "M3"}, "beat_ids": [3]}
		]
	})
	editor.set(&"_selected_idx", -1)
	editor.call(&"_recompute_timeline_duration")
	editor.call(&"_refresh_entries_list")
	editor.call(&"_sync_inspector_from_selected")

	var canvas: Control = editor.get(&"_timeline_canvas") as Control
	var entries_list: ItemList = editor.get(&"_entries_list") as ItemList
	var label_edit: LineEdit = editor.get(&"_entry_label_edit") as LineEdit

	# Returns false when no marker is selected
	_check(
		not bool(editor.call(&"handle_shortcut_action", &"delete_item")),
		"BeatTimelineEditor.handle_shortcut_action(&\"delete_item\") returns false when unselected"
	)
	canvas.grab_focus()
	editor.call(&"_handle_timeline_key_input", _make_key_event(KEY_DELETE), 600.0, 300.0)
	var entries: Array = editor.call(&"_get_entries")
	_check(
		entries.size() == 3,
		"KEY_DELETE on _timeline_canvas does nothing when no marker is selected"
	)

	# Select marker 1 and delete via handle_shortcut_action(&"delete_item") from _entries_list
	editor.set(&"_selected_idx", 1)
	editor.call(&"_refresh_entries_list")
	entries_list.grab_focus()
	var handled: bool = bool(editor.call(&"handle_shortcut_action", &"delete_item"))
	entries = editor.call(&"_get_entries")
	_check(
		handled
		and entries.size() == 2
		and int(editor.get(&"_selected_idx")) == 1
		and entries_list.item_count == 2
		and entries_list.has_focus(),
		"handle_shortcut_action(&\"delete_item\") deletes marker, clamps index, keeps list focus"
	)

	# Unfocused _timeline_canvas ignores KEY_DELETE while _entry_label_edit has focus
	label_edit.grab_focus()
	editor.call(&"_handle_timeline_key_input", _make_key_event(KEY_DELETE), 600.0, 300.0)
	entries = editor.call(&"_get_entries")
	_check(
		entries.size() == 2 and label_edit.has_focus(),
		"KEY_DELETE does not delete timeline marker while _entry_label_edit has focus"
	)

	# Focused _timeline_canvas deletes via KEY_DELETE and keeps focus
	canvas.grab_focus()
	editor.call(&"_handle_timeline_key_input", _make_key_event(KEY_DELETE), 600.0, 300.0)
	entries = editor.call(&"_get_entries")
	_check(
		entries.size() == 1
		and int(editor.get(&"_selected_idx")) == 0
		and entries_list.item_count == 1
		and canvas.has_focus(),
		"KEY_DELETE on focused _timeline_canvas deletes marker, clamps index, keeps canvas focus"
	)

	# Focused _timeline_canvas deletes final marker via KEY_BACKSPACE -> _selected_idx == -1
	editor.call(&"_handle_timeline_key_input", _make_key_event(KEY_BACKSPACE), 600.0, 300.0)
	entries = editor.call(&"_get_entries")
	_check(
		entries.is_empty()
		and int(editor.get(&"_selected_idx")) == -1
		and entries_list.item_count == 0
		and canvas.has_focus(),
		"KEY_BACKSPACE on focused _timeline_canvas deletes last marker and sets _selected_idx = -1"
	)

	root.remove_child(editor)
	editor.free()


func _test_text_edit_focus_helper_ctrl_tab_escape() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	root.add_child(box)
	var prev_btn: Button = Button.new()
	prev_btn.text = "Prev"
	var edit: CodeEdit = CodeEdit.new()
	var next_btn: Button = Button.new()
	next_btn.text = "Next"
	box.add_child(prev_btn)
	box.add_child(edit)
	box.add_child(next_btn)

	# Plain Tab / Shift+Tab are ignored by handle_ctrl_tab_escape
	edit.grab_focus()
	_check(
		not TextEditFocusHelperCls.handle_ctrl_tab_escape(_make_key_event(KEY_TAB), edit)
		and edit.has_focus(),
		"handle_ctrl_tab_escape ignores plain Tab and leaves focus on CodeEdit"
	)
	_check(
		not TextEditFocusHelperCls.handle_ctrl_tab_escape(
			_make_key_event(KEY_TAB, true, true, false), edit
		)
		and edit.has_focus(),
		"handle_ctrl_tab_escape ignores plain Shift+Tab and leaves focus on CodeEdit"
	)

	# Ctrl+Tab moves focus forward
	var fwd_ok: bool = TextEditFocusHelperCls.handle_ctrl_tab_escape(
		_make_key_event(KEY_TAB, true, false, true), edit
	)
	_check(
		fwd_ok and next_btn.has_focus(),
		"handle_ctrl_tab_escape moves focus forward on Ctrl+Tab"
	)

	# Ctrl+Shift+Tab moves focus backward
	edit.grab_focus()
	var bwd_ok: bool = TextEditFocusHelperCls.handle_ctrl_tab_escape(
		_make_key_event(KEY_TAB, true, true, true), edit
	)
	_check(
		bwd_ok and prev_btn.has_focus(),
		"handle_ctrl_tab_escape moves focus backward on Ctrl+Shift+Tab"
	)

	root.remove_child(box)
	box.free()


func _test_screenplay_tab_ctrl_tab_escape() -> void:
	root.size = Vector2i(1440, 860)
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)

	var script_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	_check(script_edit != null, "ScreenplayTab exposes _script_edit")
	if script_edit != null:
		var expected_prev: Control = script_edit.find_prev_valid_focus()
		var expected_next: Control = script_edit.find_next_valid_focus()
		_check(
			expected_prev != null and expected_next != null and expected_prev != expected_next,
			"ScreenplayTab _script_edit has distinct previous and next focus neighbors"
		)

		script_edit.grab_focus()
		tab.call(&"_on_script_gui_input", _make_key_event(KEY_TAB, true, true, true))
		_check(
			expected_prev != null and expected_prev.has_focus(),
			"ScreenplayTab Ctrl+Shift+Tab moves focus backward from _script_edit"
		)

		script_edit.grab_focus()
		tab.call(&"_on_script_gui_input", _make_key_event(KEY_TAB, true, false, true))
		_check(
			expected_next != null and expected_next.has_focus(),
			"ScreenplayTab Ctrl+Tab moves focus forward from _script_edit"
		)

		script_edit.grab_focus()
		tab.call(&"_on_script_gui_input", _make_key_event(KEY_ESCAPE))
		_check(
			expected_next != null and expected_next.has_focus(),
			"ScreenplayTab Escape continues to move focus forward from _script_edit"
		)

	root.remove_child(tab)
	tab.free()


func _test_inline_edit_tooltip_copy() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	if ds != null:
		ds.set(&"language", "en")
	var en_tip: String = str(_loc_cls.call(&"t", "inline_edit_tip"))
	_check(
		en_tip.contains("F2") and en_tip.contains("E") and en_tip.to_lower().contains("click"),
		"EN inline_edit_tip mentions click, F2, and E"
	)
	if ds != null:
		ds.set(&"language", "ru")
	var ru_tip: String = str(_loc_cls.call(&"t", "inline_edit_tip"))
	_check(
		ru_tip.contains("F2") and ru_tip.contains("E"),
		"RU inline_edit_tip mentions F2 and E"
	)
	if ds != null:
		ds.set(&"language", prev_lang)


class _BankHandlerProbe:
	extends RefCounted
	var edited_uid: String = ""
	var edited_title: String = ""
	var edited_syn: String = ""
	var multi_dropped: Array[String] = []

	func _on_bank_lock_toggled(_uid: String, _locked: bool) -> void:
		pass

	func _on_bank_remove_requested(_uid: String) -> void:
		pass

	func _on_inspect_beat_requested(_beat_id: int) -> void:
		pass

	func _on_matrix_cell_returned_to_bank(_from_coord: String) -> void:
		pass

	func _on_multi_cells_returned_to_bank(from_coords: Array[String]) -> void:
		multi_dropped = from_coords.duplicate()

	func _on_bank_card_inline_edited(uid: String, title: String, syn: String) -> void:
		edited_uid = uid
		edited_title = title
		edited_syn = syn
