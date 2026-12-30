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
	_test_beat_matrix_cell_shortcuts_and_inline_focus()
	await _test_stage1_matrix_and_act_header_focus_preservation()
	await _test_bank_card_button_tagging_and_delete_focus_recovery()
	await _test_beat_studio_delete_item_shortcut_parity()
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
	echo: bool = false,
	meta_held: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = pressed
	ev.shift_pressed = shift_held
	ev.ctrl_pressed = ctrl_held
	ev.alt_pressed = alt_held
	ev.meta_pressed = meta_held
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


func _test_beat_matrix_cell_shortcuts_and_inline_focus() -> void:
	root.size = Vector2i(1280, 720)
	var cell: PanelContainer = _beat_matrix_cell_cls.new() as PanelContainer
	root.add_child(cell)
	cell.call(&"setup", 2, 0, 1, {
		"beat_ids": [4],
		"custom_title": "Act 3 Beat",
		"synopsis": "Act 3 Synopsis",
		"locked": false
	}, false, true, {})

	var color_btn: Control = cell.get(&"_color_btn") as Control
	var lock_btn: Control = cell.get(&"_lock_btn") as Control
	_check(
		str(cell.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "a2_r0_c1"
		and str(cell.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "card",
		"BeatMatrixCell.setup tags root with coord_key and role 'card'"
	)
	_check(
		color_btn != null
		and str(color_btn.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "a2_r0_c1"
		and str(color_btn.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "color",
		"BeatMatrixCell.setup tags _color_btn with coord_key and role 'color'"
	)
	_check(
		lock_btn != null
		and str(lock_btn.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "a2_r0_c1"
		and str(lock_btn.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "lock",
		"BeatMatrixCell.setup tags _lock_btn with coord_key and role 'lock'"
	)

	var edited_events: Array[Dictionary] = []
	var clear_coords: Array[String] = []
	cell.connect(&"inline_edited", func(ck: String, title: String, syn: String) -> void:
		edited_events.append({"coord": ck, "title": title, "syn": syn})
	)
	cell.connect(&"clear_requested", func(ck: String) -> void:
		clear_coords.append(ck)
	)

	cell.grab_focus()
	_check(cell.has_focus(), "BeatMatrixCell accepts initial focus")

	# Modified F2/E/Delete should not trigger inline edit or clear
	cell.call(&"_gui_input", _make_key_event(KEY_F2, true, true, false))
	cell.call(&"_gui_input", _make_key_event(KEY_F2, true, false, true))
	cell.call(&"_gui_input", _make_key_event(KEY_E, true, true, false))
	cell.call(&"_gui_input", _make_key_event(KEY_E, true, false, true))
	cell.call(&"_gui_input", _make_key_event(KEY_E, true, false, false, true))
	cell.call(&"_gui_input", _make_key_event(KEY_E, true, false, false, false, false, true))
	cell.call(&"_gui_input", _make_key_event(KEY_DELETE, true, true, false))
	_check(
		not bool(cell.get(&"_editing_inline")) and clear_coords.is_empty(),
		"Modified F2/E/Delete do not trigger inline edit or clear on BeatMatrixCell"
	)

	# Unmodified F2 opens inline edit and Escape cancels + restores focus to cell
	cell.call(&"_gui_input", _make_key_event(KEY_F2))
	var title_edit: LineEdit = cell.get(&"_title_edit") as LineEdit
	_check(
		bool(cell.get(&"_editing_inline")) and title_edit != null and title_edit.visible,
		"Unmodified F2 opens BeatMatrixCell inline edit"
	)
	_check(title_edit.has_focus(), "F2 focuses _title_edit on BeatMatrixCell")
	title_edit.text = "Discarded Matrix Title"
	cell.call(&"_on_title_edit_gui_input", _make_key_event(KEY_ESCAPE))
	_check(
		not bool(cell.get(&"_editing_inline"))
		and not title_edit.visible
		and edited_events.is_empty()
		and cell.has_focus(),
		"Escape cancels BeatMatrixCell inline edit and restores focus to cell card"
	)

	# Unmodified E opens inline edit and no-op commit restores focus to cell
	cell.call(&"_gui_input", _make_key_event(KEY_E))
	_check(bool(cell.get(&"_editing_inline")), "Unmodified E opens BeatMatrixCell inline edit")
	cell.call(&"commit_inline_edit")
	_check(
		not bool(cell.get(&"_editing_inline"))
		and edited_events.is_empty()
		and cell.has_focus(),
		"No-op commit_inline_edit restores focus to BeatMatrixCell without emitting signal"
	)

	# Empty matrix cell ignores F2 and E
	cell.call(&"setup", 2, 0, 1, {}, false, true, {})
	cell.grab_focus()
	cell.call(&"_gui_input", _make_key_event(KEY_F2))
	cell.call(&"_gui_input", _make_key_event(KEY_E))
	_check(
		not bool(cell.get(&"_editing_inline")),
		"Empty BeatMatrixCell ignores F2 and E inline edit shortcuts"
	)

	root.remove_child(cell)
	cell.free()


func _test_stage1_matrix_and_act_header_focus_preservation() -> void:
	root.size = Vector2i(1440, 860)
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")

	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "MatrixFocusTest", "Ch 1", 3, 2, 1, ""
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var mat: Dictionary = ch0["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a2_r0_c1"] = {
		"beat_ids": [5],
		"custom_title": "Act 3 Climax",
		"synopsis": "Climax beat",
		"locked": false
	}
	tab.set(&"_project", proj)
	tab.call(&"_rebuild_matrix_ui")
	await process_frame

	# 1. Focus BeatMatrixCell root in Act 3 -> rebuild -> focus stays on Act 3 cell root
	var by_coord: Dictionary = tab.get(&"_cells_by_coord")
	var cell_a2: Control = by_coord.get("a2_r0_c1") as Control
	_check(cell_a2 != null, "BeatStudioTab built Act 3 cell a2_r0_c1")
	if cell_a2 != null:
		cell_a2.grab_focus()
		tab.call(&"_rebuild_matrix_ui")
		await process_frame
		var rebuilt_a2: Control = (tab.get(&"_cells_by_coord") as Dictionary).get(
			"a2_r0_c1"
		) as Control
		_check(
			rebuilt_a2 != null and rebuilt_a2 != cell_a2 and rebuilt_a2.has_focus(),
			"Rebuilding matrix preserves focus on Act 3 BeatMatrixCell root"
		)

		# 2. Focus _color_btn in Act 3 -> rebuild -> focus stays on rebuilt _color_btn
		var color_btn: Control = rebuilt_a2.get(&"_color_btn") as Control
		color_btn.grab_focus()
		tab.call(&"_rebuild_matrix_ui")
		await process_frame
		rebuilt_a2 = (tab.get(&"_cells_by_coord") as Dictionary).get("a2_r0_c1") as Control
		var rebuilt_color: Control = rebuilt_a2.get(&"_color_btn") as Control
		_check(
			rebuilt_color != null and rebuilt_color.has_focus(),
			"Rebuilding matrix preserves focus on Act 3 BeatMatrixCell _color_btn"
		)

		# 3. Focus _lock_btn in Act 3 -> rebuild -> focus stays on rebuilt _lock_btn
		var lock_btn: Control = rebuilt_a2.get(&"_lock_btn") as Control
		lock_btn.grab_focus()
		tab.call(&"_rebuild_matrix_ui")
		await process_frame
		rebuilt_a2 = (tab.get(&"_cells_by_coord") as Dictionary).get("a2_r0_c1") as Control
		var rebuilt_lock: Control = rebuilt_a2.get(&"_lock_btn") as Control
		_check(
			rebuilt_lock != null and rebuilt_lock.has_focus(),
			"Rebuilding matrix preserves focus on Act 3 BeatMatrixCell _lock_btn"
		)

	# 4. Focus Act 2 collapse header hdr_btn -> rebuild -> focus stays on Act 2 hdr_btn
	var act_headers: Dictionary = tab.get(&"_act_headers")
	var hdr_a1: Button = act_headers.get(1) as Button
	_check(
		hdr_a1 != null
		and str(hdr_a1.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "act_1_hdr"
		and str(hdr_a1.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "header",
		"Act 2 hdr_btn is tagged with FocusLifecycle key 'act_1_hdr' and role 'header'"
	)
	if hdr_a1 != null:
		hdr_a1.grab_focus()
		tab.call(&"_rebuild_matrix_ui")
		await process_frame
		var rebuilt_hdr_a1: Button = (tab.get(&"_act_headers") as Dictionary).get(1) as Button
		_check(
			rebuilt_hdr_a1 != null and rebuilt_hdr_a1 != hdr_a1 and rebuilt_hdr_a1.has_focus(),
			"Rebuilding matrix preserves focus on Act 2 hdr_btn instead of jumping to Act 1"
		)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.set(&"active_project_id", prev_active_id)


func _test_bank_card_button_tagging_and_delete_focus_recovery() -> void:
	root.size = Vector2i(1440, 860)
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")

	# Unit checks for BeatBankCard KEY_DELETE and modifier/inline guards
	var solo_card: PanelContainer = _beat_bank_card_cls.new() as PanelContainer
	root.add_child(solo_card)
	solo_card.call(&"setup", {
		"uid": "bank_solo",
		"beat_ids": [1],
		"custom_title": "Solo",
		"synopsis": "Syn",
		"locked": false
	})
	var removed_uids: Array[String] = []
	solo_card.connect(&"remove_requested", func(uid: String) -> void:
		removed_uids.append(uid)
	)
	solo_card.grab_focus()
	solo_card.call(&"_gui_input", _make_key_event(KEY_DELETE, true, true, false))
	solo_card.call(&"_gui_input", _make_key_event(KEY_DELETE, true, false, true))
	solo_card.call(&"_gui_input", _make_key_event(KEY_DELETE, true, false, false, true))
	solo_card.call(
		&"_gui_input", _make_key_event(KEY_DELETE, true, false, false, false, false, true)
	)
	_check(
		removed_uids.is_empty(),
		"Modified Delete does not emit remove_requested on BeatBankCard"
	)
	solo_card.call(&"begin_inline_edit", false)
	solo_card.call(&"_gui_input", _make_key_event(KEY_DELETE))
	_check(
		removed_uids.is_empty(),
		"Delete does not emit remove_requested while BeatBankCard inline edit is active"
	)
	solo_card.call(&"cancel_inline_edit")
	solo_card.call(&"_gui_input", _make_key_event(KEY_DELETE))
	_check(
		removed_uids == ["bank_solo"],
		"Unmodified Delete on focused BeatBankCard emits remove_requested"
	)
	root.remove_child(solo_card)
	solo_card.free()

	# Integration checks inside BeatStudioTab
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "BankDeleteFocusTest", "Ch 1", 1, 2, 1, ""
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["beat_bank"] = [
		{"uid": "bank_1", "beat_ids": [1], "custom_title": "Card 1", "locked": false},
		{"uid": "bank_2", "beat_ids": [2], "custom_title": "Card 2", "locked": false},
		{"uid": "bank_3", "beat_ids": [3], "custom_title": "Card 3", "locked": false}
	]
	tab.set(&"_project", proj)
	tab.call(&"_rebuild_matrix_ui")
	tab.call(&"_rebuild_bank_ui")
	await process_frame

	# Verify root + button tags and role preservation across _rebuild_bank_ui
	var bank_map: Dictionary = tab.get(&"_bank_cards_by_uid")
	var c2: Control = bank_map.get("bank_2") as Control
	var c2_lock: Button = c2.get(&"_lock_btn") as Button
	var c2_lib: Button = c2.get(&"_lib_btn") as Button
	var c2_rem: Button = c2.get(&"_remove_btn") as Button
	_check(
		str(c2.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "card"
		and str(c2_lock.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "bank_2"
		and str(c2_lock.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "lock"
		and str(c2_lib.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "bank_2"
		and str(c2_lib.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "lib"
		and str(c2_rem.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == "bank_2"
		and str(c2_rem.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "remove",
		"BeatBankCard.setup tags root, _lock_btn, _lib_btn, and _remove_btn with uid and roles"
	)

	# Rebuild bank while _lock_btn, _lib_btn, and _remove_btn are focused
	for role_pair: Array in [
		[&"_lock_btn", "lock"], [&"_lib_btn", "lib"], [&"_remove_btn", "remove"]
	]:
		var prop_name: StringName = role_pair[0]
		var role_lbl: String = str(role_pair[1])
		var cur_card: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get(
			"bank_2"
		) as Control
		var cur_btn: Button = cur_card.get(prop_name) as Button
		cur_btn.grab_focus()
		tab.call(&"_rebuild_bank_ui")
		await process_frame
		var rebuilt_card: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get(
			"bank_2"
		) as Control
		var rebuilt_btn: Button = rebuilt_card.get(prop_name) as Button
		_check(
			rebuilt_btn != null and rebuilt_btn.has_focus(),
			"Rebuilding bank restores focus to matching BeatBankCard %s button" % role_lbl
		)

	# Clicking _remove_btn on bank_2 moves focus to adjacent bank_3's _remove_btn
	var card2: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get("bank_2") as Control
	var rem2: Button = card2.get(&"_remove_btn") as Button
	rem2.grab_focus()
	rem2.pressed.emit()
	await process_frame
	var card3: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get("bank_3") as Control
	var rem3: Button = card3.get(&"_remove_btn") as Button
	_check(
		rem3 != null and rem3.has_focus(),
		"Clicking _remove_btn moves focus to adjacent BeatBankCard _remove_btn"
	)

	# Pressing KEY_DELETE on focused bank_3 moves focus to remaining bank_1 card
	card3.grab_focus()
	card3.call(&"_gui_input", _make_key_event(KEY_DELETE))
	await process_frame
	var card1: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get("bank_1") as Control
	_check(
		card1 != null and card1.has_focus(),
		"Pressing Delete on BeatBankCard moves focus to remaining adjacent card"
	)

	# Dropping the last bank card onto an empty matrix cell moves focus to fallback instead of null
	card1.grab_focus()
	tab.call(&"_on_bank_card_dropped_on_cell", "bank_1", "a0_r0_c0")
	await process_frame
	var focus_after_empty: Control = tab.get_viewport().gui_get_focus_owner()
	_check(
		focus_after_empty != null and focus_after_empty.is_inside_tree(),
		"Dropping last BeatBankCard onto matrix cell moves focus to valid fallback instead of null"
	)

	# Verify in-place drop update (displaced card) re-tags child buttons with displaced_uid
	ch0["beat_bank"] = [
		{"uid": "bank_swap_in", "beat_ids": [7], "custom_title": "Swap", "locked": false}
	]
	tab.call(&"_rebuild_bank_ui")
	await process_frame
	tab.call(&"_on_bank_card_dropped_on_cell", "bank_swap_in", "a0_r0_c0")
	await process_frame
	var updated_bank_map: Dictionary = tab.get(&"_bank_cards_by_uid")
	_check(updated_bank_map.size() == 1, "Displaced cell returned to Beat Bank in-place")
	if updated_bank_map.size() == 1:
		var new_uid: String = str(updated_bank_map.keys()[0])
		var swapped_card: Control = updated_bank_map.get(new_uid) as Control
		var swapped_lock: Control = swapped_card.get(&"_lock_btn") as Control
		_check(
			str(swapped_card.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == new_uid
			and str(swapped_lock.get_meta(FocusLifecycleCls.META_ITEM_KEY, "")) == new_uid
			and str(swapped_lock.get_meta(FocusLifecycleCls.META_ACTION_ROLE, "")) == "lock",
			"In-place update_bank_after_drop re-tags card and child buttons with displaced uid"
		)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.set(&"active_project_id", prev_active_id)


func _test_beat_studio_delete_item_shortcut_parity() -> void:
	root.size = Vector2i(1440, 860)
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")

	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "DeleteItemParityTest", "Ch 1", 1, 2, 1, ""
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_ids": [1],
		"custom_title": "Matrix Beat",
		"synopsis": "",
		"locked": false
	}
	ch0["beat_bank"] = [
		{"uid": "bank_x", "beat_ids": [2], "custom_title": "Bank X", "locked": false},
		{"uid": "bank_y", "beat_ids": [3], "custom_title": "Bank Y", "locked": false}
	]
	tab.set(&"_project", proj)
	tab.call(&"_rebuild_matrix_ui")
	tab.call(&"_rebuild_bank_ui")
	await process_frame

	# delete_item does not delete BeatBankCard while inline edit LineEdit has focus
	var bank_x: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get("bank_x") as Control
	bank_x.grab_focus()
	bank_x.call(&"begin_inline_edit", false)
	var ignored_inline: bool = bool(tab.call(&"handle_shortcut_action", &"delete_item"))
	_check(
		not ignored_inline and (ch0["beat_bank"] as Array).size() == 2,
		"handle_shortcut_action(delete_item) ignores BeatBankCard while inline edit is active"
	)
	bank_x.call(&"cancel_inline_edit")

	# delete_item deletes focused BeatBankCard when no matrix cell is selected/focused
	bank_x.grab_focus()
	var handled_bank: bool = bool(tab.call(&"handle_shortcut_action", &"delete_item"))
	await process_frame
	var bank_y: Control = (tab.get(&"_bank_cards_by_uid") as Dictionary).get("bank_y") as Control
	_check(
		handled_bank
		and (ch0["beat_bank"] as Array).size() == 1
		and bank_y != null
		and bank_y.has_focus(),
		"handle_shortcut_action(delete_item) deletes focused BeatBankCard and focuses adjacent card"
	)

	# delete_item preserves existing matrix cell deletion when a matrix cell is focused
	var mat_cell: Control = (tab.get(&"_cells_by_coord") as Dictionary).get("a0_r0_c0") as Control
	mat_cell.grab_focus()
	var handled_matrix: bool = bool(tab.call(&"handle_shortcut_action", &"delete_item"))
	await process_frame
	_check(
		handled_matrix
		and not cells.has("a0_r0_c0")
		and (ch0["beat_bank"] as Array).size() == 1,
		"handle_shortcut_action(delete_item) preserves matrix cell deletion without touching bank"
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
