## Headless verification suite for Stage 1 SelectionActionBar and BankEmptyDropZone.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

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
	print("=== SelectionActionBar & BankEmptyDropZone Checks ===")
	var beat_studio_scene: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	)
	var beat_matrix_cell_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	)
	var data_store: Node = root.get_node_or_null("DataStore")
	var events: Node = root.get_node_or_null("Events")
	_check(beat_studio_scene != null, "beat_studio_tab.tscn loads cleanly")
	_check(beat_matrix_cell_cls != null, "beat_matrix_cell.gd loads cleanly")
	_check(data_store != null and events != null, "Autoloads DataStore and Events are present")
	if beat_studio_scene == null or beat_matrix_cell_cls == null or data_store == null:
		quit(1)
		return

	var prev_lang: String = str(data_store.get(&"language"))
	data_store.set(&"language", "en")

	var bs_tab: Control = beat_studio_scene.instantiate() as Control
	root.add_child(bs_tab)
	await process_frame
	await process_frame

	# Prepare a clean in-memory project with 3 filled matrix cells and an empty Beat Bank.
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "Test Selection & Drop", "Chapter 1"
	)
	var ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var mat: Dictionary = ch["matrix"] as Dictionary
	var cells: Dictionary = mat["cells"] as Dictionary
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "101", "custom_title": "Opening Hook",
		"beat_ids": [1], "synopsis": "Hero wakes up", "notes": "", "color_tag": "",
		"locked": false, "is_custom": true, "entity_tags": [], "links": []
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "102", "custom_title": "Inciting Call",
		"beat_ids": [2], "synopsis": "Phone rings", "notes": "", "color_tag": "",
		"locked": false, "is_custom": true, "entity_tags": [], "links": []
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "103", "custom_title": "First Threshold",
		"beat_ids": [3], "synopsis": "Steps outside", "notes": "", "color_tag": "",
		"locked": false, "is_custom": true, "entity_tags": [], "links": []
	}
	ch["beat_bank"] = []
	bs_tab.call(&"_load_project_into_ui", proj)
	await process_frame

	var secondary_row: Control = bs_tab.get_node(NodePath("%MatrixSecondaryRow")) as Control
	var tools_btn: Button = bs_tab.get_node(NodePath("%MatrixToolsToggleBtn")) as Button
	var sel_bar: Control = bs_tab.get_node(NodePath("%SelectionActionBar")) as Control
	var sel_count_lbl: Label = bs_tab.get_node(NodePath("%SelectionCountLabel")) as Label
	var bulk_bank_btn: Button = bs_tab.get_node(NodePath("%BulkBankBtn")) as Button
	var bulk_color_btn: MenuButton = bs_tab.get_node(NodePath("%BulkColorBtn")) as MenuButton
	var multi_hint_lbl: Label = bs_tab.get_node(NodePath("%MultiSelectHint")) as Label
	var drop_zone: PanelContainer = bs_tab.get_node(NodePath("%BankEmptyDropZone")) as PanelContainer
	var drop_lbl: Label = bs_tab.get_node(NodePath("%BankEmptyDropLabel")) as Label
	var bank_list: VBoxContainer = bs_tab.get_node(NodePath("%BankList")) as VBoxContainer

	# 1. Structure & default state checks
	_check(
		bulk_bank_btn.get_parent().get_parent() == sel_bar,
		"BulkBankBtn is inside SelectionActionBar (moved out of MatrixSecondaryRow)"
	)
	_check(
		bulk_color_btn.get_parent().get_parent() == sel_bar,
		"BulkColorBtn is inside SelectionActionBar (moved out of MatrixSecondaryRow)"
	)
	_check(
		multi_hint_lbl.get_parent().get_parent() == sel_bar,
		"MultiSelectHint is inside SelectionActionBar (moved out of MatrixSecondaryRow)"
	)
	_check(
		drop_zone.get_parent() != bank_list and drop_zone.get_parent().name == "BankVBox",
		"BankEmptyDropZone lives in BankVBox outside BankList"
	)
	_check(not sel_bar.visible, "SelectionActionBar is hidden when no cells are selected")
	_check(not secondary_row.visible, "MatrixSecondaryRow stays collapsed by default")
	_check(bulk_bank_btn.disabled and bulk_color_btn.disabled, "Bulk buttons disabled by default")
	_check(drop_zone.visible, "BankEmptyDropZone is visible when Beat Bank is empty")
	_check(
		drop_zone.focus_mode == Control.FOCUS_ALL,
		"BankEmptyDropZone is focusable (FOCUS_ALL) for keyboard Tab navigation"
	)
	var sample_coords: Array[String] = ["a0_r0_c0", "a0_r0_c1", "a0_r1_c0"]
	_check(
		int(bs_tab.call(&"_count_filled_selection", cells, sample_coords)) == 2,
		"_count_filled_selection counts only filled selected cells accurately"
	)

	# 2. Multi-selection reveals SelectionActionBar without expanding MatrixSecondaryRow
	bs_tab.call(&"_on_cell_clicked", "a0_r0_c0", false, true)
	bs_tab.call(&"_on_cell_clicked", "a0_r0_c1", false, true)
	_check(sel_bar.visible, "Selecting filled cells reveals SelectionActionBar")
	_check(not secondary_row.visible, "MatrixSecondaryRow stays collapsed during multi-selection")
	_check(
		not bulk_bank_btn.disabled and not bulk_color_btn.disabled,
		"BulkBankBtn and BulkColorBtn are enabled during active selection"
	)
	_check(sel_count_lbl.text == "2 selected", "SelectionCountLabel shows accurate EN count (2)")
	_check(
		multi_hint_lbl.text.contains("Esc"),
		"MultiSelectHint includes Escape clear hint"
	)

	# 3. Language switch EN -> RU updates both SelectionActionBar and BankEmptyDropZone
	data_store.set(&"language", "ru")
	bs_tab.call(&"_on_language_changed", "ru")
	_check(
		sel_count_lbl.text == "Выбрано: 2" and sel_count_lbl.text != "selection_count_fmt",
		"SelectionCountLabel updates cleanly to RU without raw key"
	)
	_check(
		not drop_lbl.text.is_empty() and drop_lbl.text != "bank_empty_drop_idle",
		"BankEmptyDropLabel updates cleanly to RU idle prompt without raw key"
	)
	data_store.set(&"language", "en")
	bs_tab.call(&"_on_language_changed", "en")
	_check(
		sel_count_lbl.text == "2 selected",
		"SelectionCountLabel restores cleanly to EN after language switch"
	)

	# 4. Clearing selection via Escape hides SelectionActionBar and keeps MatrixToolsToggleBtn state
	var prior_tools_pressed: bool = tools_btn.button_pressed
	var handled_esc: bool = bool(bs_tab.call(&"handle_shortcut_action", &"cancel_or_clear"))
	_check(handled_esc, "Escape shortcut clears active selection")
	_check(not sel_bar.visible, "SelectionActionBar hides after Escape clear")
	_check(
		tools_btn.button_pressed == prior_tools_pressed and not secondary_row.visible,
		"MatrixToolsToggleBtn and MatrixSecondaryRow preserve prior state after Escape"
	)

	# 5. Keyboard pick-up of a single matrix cell highlights BankEmptyDropZone and updates prompt
	var idle_text: String = drop_lbl.text
	var idle_box: StyleBoxFlat = drop_zone.get_theme_stylebox(&"panel") as StyleBoxFlat
	beat_matrix_cell_cls.call(
		&"set_kb_drag_payload", {"type": "kgb_matrix_cell", "from_coord": "a0_r0_c0"}
	)
	var active_text: String = drop_lbl.text
	var active_box: StyleBoxFlat = drop_zone.get_theme_stylebox(&"panel") as StyleBoxFlat
	_check(
		active_text != idle_text and active_text != "bank_empty_drop_active",
		"Picking up a matrix cell updates BankEmptyDropZone prompt text"
	)
	_check(
		idle_box != null and active_box != null and active_box.bg_color != idle_box.bg_color,
		"Picking up a matrix cell visually highlights BankEmptyDropZone"
	)

	# Verify RU active prompt too
	data_store.set(&"language", "ru")
	bs_tab.call(&"_on_language_changed", "ru")
	_check(
		drop_lbl.text != "bank_empty_drop_active" and drop_lbl.text != active_text,
		"Active empty-bank drop prompt localizes to RU without raw key"
	)
	data_store.set(&"language", "en")
	bs_tab.call(&"_on_language_changed", "en")

	# 6. Pressing M on focused BankEmptyDropZone moves single beat into bank & hides empty zone
	drop_zone.grab_focus()
	bs_tab.call(&"_on_bank_empty_drop_zone_gui_input", _make_key_event(KEY_M))
	var active_bank: Array = bs_tab.call(&"_get_active_bank") as Array
	_check(active_bank.size() == 1, "Pressing M on BankEmptyDropZone moves carried beat to bank")
	_check(
		not bool(beat_matrix_cell_cls.call(&"has_kb_drag_payload")),
		"Keyboard drag payload clears after dropping on BankEmptyDropZone"
	)
	_check(not drop_zone.visible, "BankEmptyDropZone hides once bank has cards")

	# 7. Removing the last bank card immediately shows BankEmptyDropZone again
	var only_uid: String = str((active_bank[0] as Dictionary).get("uid", ""))
	bs_tab.call(&"_on_bank_remove_requested", only_uid)
	_check(
		(bs_tab.call(&"_get_active_bank") as Array).is_empty() and drop_zone.visible,
		"Removing last Beat Bank card immediately makes BankEmptyDropZone visible again"
	)

	# 8. Pressing Space with a multi-select payload moves multiple beats into empty bank
	beat_matrix_cell_cls.call(
		&"set_kb_drag_payload",
		{"type": "kgb_matrix_multi", "from_coords": ["a0_r0_c1", "a0_r0_c2"]}
	)
	drop_zone.grab_focus()
	bs_tab.call(&"_on_bank_empty_drop_zone_gui_input", _make_key_event(KEY_SPACE))
	active_bank = bs_tab.call(&"_get_active_bank") as Array
	_check(
		active_bank.size() == 2,
		"Pressing Space on BankEmptyDropZone moves multi-selected beats to bank"
	)
	_check(
		not bool(beat_matrix_cell_cls.call(&"has_kb_drag_payload")),
		"Multi-select keyboard drag payload clears after drop"
	)
	_check(not drop_zone.visible, "BankEmptyDropZone hides after multi-select drop")

	# 9. Dropping last bank card back onto a matrix cell shows BankEmptyDropZone again
	# Remove first card so 1 remains, then drop that last card onto an empty cell.
	var uid_0: String = str((active_bank[0] as Dictionary).get("uid", ""))
	bs_tab.call(&"_on_bank_remove_requested", uid_0)
	_check(not drop_zone.visible, "BankEmptyDropZone stays hidden while 1 card remains")
	var uid_last: String = str((active_bank[0] as Dictionary).get("uid", ""))
	bs_tab.call(&"_on_bank_card_dropped_on_cell", uid_last, "a0_r0_c0")
	_check(
		(bs_tab.call(&"_get_active_bank") as Array).is_empty() and drop_zone.visible,
		"Dragging last bank card to empty matrix cell shows BankEmptyDropZone immediately"
	)

	# 10. Completing a bulk Send to Bank hides SelectionActionBar and hides BankEmptyDropZone
	bs_tab.call(&"_on_cell_clicked", "a0_r0_c0", false, true)
	_check(sel_bar.visible and sel_count_lbl.text == "1 selected", "Single selection shows bar")
	bs_tab.call(&"_on_bulk_send_to_bank_pressed")
	_check(not sel_bar.visible, "Bulk Send to Bank hides SelectionActionBar")
	_check(not drop_zone.visible, "Bulk Send to Bank hides BankEmptyDropZone when bank fills")

	# 11. Pressing Enter on BankEmptyDropZone also drops a carried beat
	bs_tab.call(&"_on_clear_bank_pressed")
	_check(drop_zone.visible, "Clear Bank makes BankEmptyDropZone visible")
	bs_tab.call(&"_on_custom_card_created", "Custom Beat", "Synopsis", "")
	_check(not drop_zone.visible, "Adding custom card hides BankEmptyDropZone")
	bs_tab.call(&"_on_clear_bank_pressed")
	# Place a beat in a0_r0_c1 so we can drop it via Enter
	var cur_cells: Dictionary = bs_tab.call(&"_get_active_cells") as Dictionary
	cur_cells["a0_r0_c1"] = {
		"beat_uid": "b_99", "seq_code": "102", "custom_title": "Enter Test",
		"beat_ids": [5], "synopsis": "Test enter drop", "notes": "", "color_tag": "",
		"locked": false, "is_custom": true, "entity_tags": [], "links": []
	}
	bs_tab.call(&"_rebuild_matrix_ui")
	beat_matrix_cell_cls.call(
		&"set_kb_drag_payload", {"type": "kgb_matrix_cell", "from_coord": "a0_r0_c1"}
	)
	drop_zone.grab_focus()
	bs_tab.call(&"_on_bank_empty_drop_zone_gui_input", _make_key_event(KEY_ENTER))
	_check(
		(bs_tab.call(&"_get_active_bank") as Array).size() == 1 and not drop_zone.visible,
		"Pressing Enter on BankEmptyDropZone drops carried beat and hides empty zone"
	)

	# Cleanup
	beat_matrix_cell_cls.call(&"clear_kb_drag_payload")
	data_store.set(&"language", prev_lang)
	bs_tab.queue_free()
	await process_frame
	await process_frame

	print(
		"=== SelectionActionBar & BankEmptyDropZone Summary: %d passed, %d failed ==="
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
