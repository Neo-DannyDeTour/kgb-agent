## Headless regression suite for Beat Studio filtered selection and in-place cell refresh.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _data_store: Node = null
var _events: Node = null
var _started: bool = false


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run_suite_async()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


func _make_entity_tags(character_ids: Array = []) -> Dictionary:
	return {
		"character_ids": character_ids.duplicate(),
		"location_ids": [],
		"item_ids": [],
		"enemy_ids": []
	}


func _make_cell(
	uid: String,
	seq: String,
	title: String,
	color_tag: String = "",
	character_ids: Array = []
) -> Dictionary:
	return {
		"beat_uid": uid,
		"seq_code": seq,
		"custom_title": title,
		"beat_ids": [1],
		"synopsis": "Synopsis for %s" % title,
		"notes": "",
		"color_tag": color_tag,
		"locked": false,
		"entity_tags": _make_entity_tags(character_ids)
	}


func _seed_project(pid: String, proj: Dictionary) -> void:
	var bible: Dictionary = proj["bible"] as Dictionary
	bible["entities"] = [
		{
			"id": "ent_vera",
			"slug": "vera",
			"display_name": "Vera",
			"type": "character",
			"summary": "Radio operator",
			"aliases": []
		}
	]
	var chs: Array = proj["chapters"] as Array
	var ch0: Dictionary = chs[0] as Dictionary
	var mat: Dictionary = ch0["matrix"] as Dictionary
	mat["act_count"] = 2
	mat["cols_per_act"] = 3
	mat["rows"] = 2
	mat["act_slot_counts"] = [6, 3]
	var cells: Dictionary = mat["cells"] as Dictionary
	cells.clear()
	cells["a0_r0_c0"] = _make_cell("b_1", "0100", "Signal Alpha", "red", ["ent_vera"])
	cells["a0_r0_c1"] = _make_cell("b_2", "0110", "Quiet Patrol", "blue", [])
	cells["a0_r0_c2"] = _make_cell("b_3", "0120", "Signal Beta", "red", ["ent_vera"])
	cells["a0_r1_c1"] = _make_cell("b_4", "0130", "Signal Gamma", "red", [])
	cells["a1_r0_c0"] = _make_cell("b_5", "0140", "Act Two Intro", "amber", [])
	ch0["beat_bank"] = [
		{
			"uid": "bank_ent_1",
			"beat_uid": "b_bank_1",
			"seq_code": "",
			"custom_title": "Signal Relay",
			"beat_ids": [4],
			"synopsis": "Relay card from bank",
			"notes": "",
			"color_tag": "red",
			"locked": false,
			"entity_tags": _make_entity_tags(["ent_vera"])
		}
	]
	_data_store.call(&"save_project", pid, proj, "Seed matrix filter test", "test")
	_data_store.call(&"set_active_project", pid)


func _select_color_filter(studio_tab: Control, tag: String) -> void:
	var opt: OptionButton = studio_tab.get(&"_color_filter_option") as OptionButton
	var target_idx: int = 0
	for i: int in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == tag:
			target_idx = i
			break
	opt.select(target_idx)
	studio_tab.call(&"_on_color_filter_selected", target_idx)


func _set_search_filter(studio_tab: Control, query: String) -> void:
	var edit: LineEdit = studio_tab.get(&"_matrix_search_edit") as LineEdit
	edit.text = query
	studio_tab.call(&"_on_matrix_search_changed", query)


func _get_active_cells(studio_tab: Control) -> Dictionary:
	var res: Variant = studio_tab.call(&"_get_active_cells")
	return res as Dictionary if res is Dictionary else {}


func _get_selected(studio_tab: Control) -> Array:
	var res: Variant = studio_tab.get(&"_selected_coords")
	return res as Array if res is Array else []


func _get_selected_set(studio_tab: Control) -> Dictionary:
	var res: Variant = studio_tab.get(&"_selected_coord_set")
	return res as Dictionary if res is Dictionary else {}


func _run_filter_pruning_checks(studio_tab: Control) -> void:
	studio_tab.call(&"_on_cell_clicked", "a0_r0_c1", false, true)
	studio_tab.call(&"_on_cell_clicked", "a0_r0_c0", false, true)
	studio_tab.call(&"_on_cell_clicked", "a0_r0_c2", false, true)
	studio_tab.set(&"_selection_anchor", "a0_r0_c1")

	_set_search_filter(studio_tab, "Signal")
	var sel_after_search: Array = _get_selected(studio_tab)
	var set_after_search: Dictionary = _get_selected_set(studio_tab)
	_check(
		sel_after_search.size() == 2 and not sel_after_search.has("a0_r0_c1"),
		"Search filter prunes hidden coord from _selected_coords"
	)
	_check(
		set_after_search.size() == 2 and not set_after_search.has("a0_r0_c1"),
		"Search filter prunes hidden coord from _selected_coord_set"
	)
	_check(
		str(studio_tab.get(&"_selection_anchor")).is_empty(),
		"Search filter clears _selection_anchor when anchor becomes hidden"
	)

	var bulk_bank_btn: Button = studio_tab.get(&"_bulk_bank_btn") as Button
	var bulk_color_btn: MenuButton = studio_tab.get(&"_bulk_color_btn") as MenuButton
	_check(
		not bulk_bank_btn.disabled and not bulk_color_btn.disabled,
		"Bulk buttons stay enabled when visible filled cards remain selected"
	)

	_select_color_filter(studio_tab, "amber")
	_check(
		_get_selected(studio_tab).is_empty() and _get_selected_set(studio_tab).is_empty(),
		"Color filter prunes all newly hidden coords from selection"
	)
	_check(
		bulk_bank_btn.disabled and bulk_color_btn.disabled,
		"Bulk buttons disable when no visible filled card stays selected"
	)

	_set_search_filter(studio_tab, "")
	_select_color_filter(studio_tab, "")


func _run_range_selection_checks(studio_tab: Control, ops_script: GDScript) -> void:
	var mat: Dictionary = studio_tab.call(&"_get_active_matrix") as Dictionary
	var full_rng: Variant = ops_script.call(&"get_range_coords", mat, "a0_r0_c0", "a0_r0_c2")
	_check(
		full_rng is Array and (full_rng as Array).size() == 3,
		"Unfiltered 3-arg BeatMatrixOps.get_range_coords remains backwards-compatible"
	)

	_select_color_filter(studio_tab, "red")
	studio_tab.call(&"_clear_selection")
	studio_tab.call(&"_on_cell_clicked", "a0_r0_c0", false, true)
	studio_tab.call(&"_on_cell_clicked", "a0_r1_c1", true, false)
	var sel: Array = _get_selected(studio_tab)
	_check(
		sel == ["a0_r0_c0", "a0_r0_c2", "a0_r1_c1"],
		"Filtered Shift+Click selects only visible matching cards between endpoints"
	)
	_select_color_filter(studio_tab, "")
	studio_tab.call(&"_clear_selection")


func _run_bulk_safety_checks(studio_tab: Control, colors_script: GDScript) -> void:
	_select_color_filter(studio_tab, "red")
	var raw_sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	studio_tab.set(&"_selected_coords", raw_sel)
	studio_tab.set(&"_selected_coord_set", {"a0_r0_c0": true, "a0_r0_c1": true})

	var drag_sel_v: Variant = studio_tab.call(&"_get_selected_coords")
	_check(
		drag_sel_v is Array and (drag_sel_v as Array) == ["a0_r0_c0"],
		"_get_selected_coords prunes hidden cards for multi-card drags"
	)

	var teal_id: int = (colors_script.get(&"COLOR_ORDER") as Array).find("teal")
	studio_tab.call(&"_on_bulk_color_selected", teal_id)
	var cells: Dictionary = _get_active_cells(studio_tab)
	_check(
		str((cells["a0_r0_c0"] as Dictionary).get("color_tag", "")) == "teal"
		and str((cells["a0_r0_c1"] as Dictionary).get("color_tag", "")) == "blue",
		"Bulk color under active filter mutates only visible card and leaves hidden card intact"
	)
	_check(
		_get_selected(studio_tab).is_empty(),
		"Bulk color prunes cards that become hidden after recoloring under color filter"
	)

	(cells["a0_r0_c0"] as Dictionary)["color_tag"] = "red"
	studio_tab.call(&"_rebuild_matrix_ui")

	var dup_sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	studio_tab.set(&"_selected_coords", dup_sel)
	studio_tab.set(&"_selected_coord_set", {"a0_r0_c0": true, "a0_r0_c1": true})
	var before_count: int = _get_active_cells(studio_tab).size()
	var dup_ok: bool = bool(studio_tab.call(&"handle_shortcut_action", &"duplicate_item"))
	var after_dup_cells: Dictionary = _get_active_cells(studio_tab)
	_check(
		dup_ok and after_dup_cells.size() == before_count + 1,
		"Keyboard duplicate under filter duplicates only the 1 visible selected card"
	)

	var hidden_coord: String = ""
	for k_var: Variant in after_dup_cells.keys():
		var c_var: Variant = after_dup_cells.get(k_var)
		if c_var is Dictionary and str((c_var as Dictionary).get("custom_title", "")) == "Quiet Patrol":
			hidden_coord = str(k_var)
	_check(not hidden_coord.is_empty(), "Hidden card remains untouched after filtered duplicate")

	var del_sel: Array[String] = [hidden_coord, "a0_r0_c1"]
	studio_tab.set(&"_selected_coords", del_sel)
	studio_tab.set(&"_selected_coord_set", {hidden_coord: true, "a0_r0_c1": true})
	var del_ok: bool = bool(studio_tab.call(&"handle_shortcut_action", &"delete_item"))
	var after_del_cells: Dictionary = _get_active_cells(studio_tab)
	_check(
		del_ok and after_del_cells.has(hidden_coord) and not after_del_cells.has("a0_r0_c1"),
		"Keyboard delete under filter deletes visible card and leaves hidden card untouched"
	)

	var bank_before: int = (studio_tab.call(&"_get_active_bank") as Array).size()
	var bank_sel: Array[String] = ["a0_r0_c0", hidden_coord]
	studio_tab.set(&"_selected_coords", bank_sel)
	studio_tab.set(&"_selected_coord_set", {"a0_r0_c0": true, hidden_coord: true})
	studio_tab.call(&"_on_bulk_send_to_bank_pressed")
	var bank_after: int = (studio_tab.call(&"_get_active_bank") as Array).size()
	var after_bank_cells: Dictionary = _get_active_cells(studio_tab)
	_check(
		bank_after == bank_before + 1 and not after_bank_cells.has("a0_r0_c0"),
		"Bulk Send to Bank moves only visible selected card"
	)
	_check(
		after_bank_cells.has(hidden_coord),
		"Bulk Send to Bank leaves hidden card in matrix"
	)

	var drag_hidden_only: Array[String] = [hidden_coord]
	studio_tab.call(&"_on_multi_cells_dropped", drag_hidden_only, "a1_r0_c1")
	_check(
		_get_active_cells(studio_tab).has(hidden_coord)
		and not _get_active_cells(studio_tab).has("a1_r0_c1"),
		"Multi-card drop ignores hidden coordinates under active filter"
	)
	_select_color_filter(studio_tab, "")


func _run_in_place_refresh_checks(studio_tab: Control, pid: String) -> void:
	var proj: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_seed_project(pid, proj)
	studio_tab.call(&"_load_project_into_ui", _data_store.call(&"load_project", pid))
	_set_search_filter(studio_tab, "Signal")

	var cells_map: Dictionary = studio_tab.get(&"_cells_by_coord") as Dictionary
	var act_headers: Dictionary = studio_tab.get(&"_act_headers") as Dictionary
	var hdr0: Button = act_headers[0] as Button
	var cell_a0: Control = cells_map["a0_r0_c0"] as Control

	# 1. Dialog save: preserve entity badges, keep cell instance, update visibility & selection
	studio_tab.call(&"_on_cell_clicked", "a0_r0_c0", false, true)
	var updated_card: Dictionary = _make_cell(
		"b_1", "0100", "Signal Alpha Edited", "red", ["ent_vera"]
	)
	studio_tab.call(&"_on_slot_dialog_saved", "a0_r0_c0", updated_card)
	var ent_lbl: Label = cell_a0.get(&"_entity_tags_label") as Label
	_check(
		(studio_tab.get(&"_cells_by_coord") as Dictionary).get("a0_r0_c0") == cell_a0,
		"Dialog save refreshes cell in-place without rebuilding grid"
	)
	_check(
		ent_lbl.visible and ent_lbl.text.contains("Vera"),
		"Dialog save in-place refresh preserves Game Bible entity badges"
	)
	_check(
		cell_a0.visible and _get_selected_set(studio_tab).has("a0_r0_c0"),
		"Dialog save keeps matching card visible and selected"
	)

	var hidden_edit: Dictionary = _make_cell("b_1", "0100", "Stealth Detour", "red", ["ent_vera"])
	studio_tab.call(&"_on_slot_dialog_saved", "a0_r0_c0", hidden_edit)
	_check(
		not cell_a0.visible and not _get_selected_set(studio_tab).has("a0_r0_c0"),
		"Dialog save hides non-matching card and prunes it from selection"
	)
	_check(
		ent_lbl.visible and ent_lbl.text.contains("Vera"),
		"Hidden card still preserves resolved entity badge on widget"
	)

	# 2. Cell clear: hides cleared slot under filter, prunes selection, updates Act header count
	studio_tab.call(&"_on_cell_clicked", "a0_r0_c2", false, true)
	studio_tab.call(&"_on_cell_clear_requested", "a0_r0_c2")
	var cell_c2: Control = (studio_tab.get(&"_cells_by_coord") as Dictionary)["a0_r0_c2"] as Control
	_check(
		not cell_c2.visible and not _get_selected_set(studio_tab).has("a0_r0_c2"),
		"Cell clear hides cleared slot under active filter and prunes selection"
	)
	_check(
		hdr0.text.contains("3"),
		"Cell clear updates Act 1 header beat count from 4 to 3 (got: %s)" % hdr0.text
	)

	# 3. Beat Bank drop: preserves entity badge, enforces visibility, updates Act header count
	studio_tab.call(&"_on_bank_card_dropped_on_cell", "bank_ent_1", "a0_r1_c0")
	var cell_r1c0: Control = (studio_tab.get(&"_cells_by_coord") as Dictionary)["a0_r1_c0"] as Control
	var bank_ent_lbl: Label = cell_r1c0.get(&"_entity_tags_label") as Label
	_check(
		bank_ent_lbl.visible and bank_ent_lbl.text.contains("Vera"),
		"Beat Bank drop in-place refresh displays resolved entity badges"
	)
	_check(
		cell_r1c0.visible and hdr0.text.contains("4"),
		"Beat Bank drop shows matching card and increments Act 1 header count to 4"
	)

	# 4. Act collapse preserves 0ms toggle without rebuild, and refresh preserves collapsed indicator
	studio_tab.call(&"_on_act_collapse_toggled", 0)
	_check(
		hdr0.text.begins_with("▸")
		and (studio_tab.get(&"_cells_by_coord") as Dictionary).get("a0_r1_c0") == cell_r1c0,
		"Act accordion collapse toggles in-place without rebuilding matrix cells"
	)

	# 5. Incremental screenplay sync: preserves entity badge, updates visibility, prunes selection
	studio_tab.call(&"_on_cell_clicked", "a0_r1_c0", false, true)
	var incoming: Dictionary = (_data_store.call(&"load_project", pid) as Dictionary).duplicate(true)
	var inc_chs: Array = incoming["chapters"] as Array
	var inc_mat: Dictionary = (inc_chs[0] as Dictionary)["matrix"] as Dictionary
	var inc_cells: Dictionary = inc_mat["cells"] as Dictionary
	(inc_cells["a0_r1_c0"] as Dictionary)["custom_title"] = "Quiet Outro"
	var sync_ok: bool = bool(
		studio_tab.call(&"_try_apply_incremental_screenplay_sync", incoming)
	)
	_check(sync_ok, "Incremental screenplay sync succeeded in-place")
	_check(
		not cell_r1c0.visible and not _get_selected_set(studio_tab).has("a0_r1_c0"),
		"Incremental sync hides non-matching card and prunes selection"
	)
	_check(
		bank_ent_lbl.visible and bank_ent_lbl.text.contains("Vera"),
		"Incremental sync preserves Game Bible entity badges"
	)
	_check(
		hdr0.text.begins_with("▸") and hdr0.text.contains("4"),
		"Incremental sync updates Act header count while preserving collapsed state"
	)


func _run_suite_async() -> void:
	print("=== Matrix Selection & In-Place Cell Refresh Regression Suite ===")
	_check(_events != null and _data_store != null, "Autoloads Events and DataStore present")
	if _events == null or _data_store == null:
		quit(1)
		return

	var ops_script: GDScript = ResourceLoader.load(
		"res://scripts/ui/beat_matrix_ops.gd"
	) as GDScript
	var colors_script: GDScript = ResourceLoader.load(
		"res://scripts/ui/beat_card_colors.gd"
	) as GDScript

	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_lang: String = str(_data_store.get(&"language"))
	_data_store.call(&"set_language", "en")

	var created_v: Variant = _data_store.call(
		&"create_project", "_MatrixSelectionRefreshTest", 2, 3, 2, "Premise"
	)
	var proj: Dictionary = created_v as Dictionary if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	_check(not pid.is_empty(), "Created temporary test project")
	_seed_project(pid, proj)

	var studio_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var studio_tab: Control = studio_scene.instantiate() as Control
	root.add_child(studio_tab)
	await process_frame
	await process_frame

	_run_filter_pruning_checks(studio_tab)
	_run_range_selection_checks(studio_tab, ops_script)
	_run_bulk_safety_checks(studio_tab, colors_script)
	_run_in_place_refresh_checks(studio_tab, pid)

	studio_tab.queue_free()
	await process_frame
	await process_frame

	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_active_project", prev_active)
	_data_store.call(&"set_language", prev_lang)

	print("=== SUMMARY: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
