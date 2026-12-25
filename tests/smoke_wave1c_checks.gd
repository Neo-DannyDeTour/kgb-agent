## Wave 1C freeze and performance verification helpers preloaded from `tests/smoke_v2_checks.gd`.
extends RefCounted

## Project schema v2 helper preload.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")


## Executes all Wave 1C checks.
static func run_all(
	root: Node,
	data_store: Node,
	_ai_backend: Node,
	check_fn: Callable
) -> void:
	_test_project_cache_invalidation(data_store, check_fn)
	_test_beat_studio_widget_registries(root, check_fn)


## Verifies Beat Studio widget registries keep object IDs stable across minor edits & share styles.
static func _test_beat_studio_widget_registries(root: Node, check_fn: Callable) -> void:
	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if not (bs_res is PackedScene):
		check_fn.call(false, "beat_studio_tab.tscn loads for widget registry test")
		return
	var bs: Control = (bs_res as PackedScene).instantiate()
	root.add_child(bs)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "Registry Test", "Ch 1", 3, 2, 2, "Test"
	)
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var mat: Dictionary = ch0["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b1", "seq_code": "0100", "custom_title": "Start",
		"beat_ids": [1], "notes": "N1", "locked": false, "is_custom": true
	}
	ch0["beat_bank"] = [
		{"uid": "bk_1", "beat_ids": [2], "notes": "", "locked": false},
		{"uid": "bk_2", "beat_ids": [31], "notes": "", "locked": false}
	]
	bs.call(&"_load_project_into_ui", proj)
	var cells_map: Dictionary = bs.get(&"_cells_by_coord")
	var bank_map: Dictionary = bs.get(&"_bank_cards_by_uid")
	check_fn.call(
		cells_map.size() == 12 and bank_map.size() == 2,
		"BeatStudioTab populates _cells_by_coord (12) and _bank_cards_by_uid (2)"
	)
	var c0: Control = cells_map.get("a0_r0_c0")
	var c1: Control = cells_map.get("a0_r0_c1")
	var c2: Control = cells_map.get("a0_r1_c0")
	var b1: Control = bank_map.get("bk_1")
	var b2: Control = bank_map.get("bk_2")
	var c0_id: int = c0.get_instance_id()
	var c1_id: int = c1.get_instance_id()
	var b1_id: int = b1.get_instance_id()
	var b2_id: int = b2.get_instance_id()
	check_fn.call(
		c1.get_theme_stylebox(&"panel").get_instance_id()
		== c2.get_theme_stylebox(&"panel").get_instance_id(),
		"BeatMatrixCell reuses shared static StyleBoxFlat across empty cells"
	)
	bs.call(&"_on_cell_clicked", "a0_r0_c0", false, true)
	var esc: InputEventKey = InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	bs.call(&"_unhandled_input", esc)
	check_fn.call(
		(cells_map.get("a0_r0_c0") as Object).get_instance_id() == c0_id
		and (cells_map.get("a0_r0_c1") as Object).get_instance_id() == c1_id,
		"Selection toggle and Escape keep BeatMatrixCell object IDs unchanged"
	)
	var bt_panel: Control = bs.get_node(NodePath("%BacktrackingPanel"))
	var summary_lbl: Label = bs.get_node(NodePath("%StageSummaryLabel"))
	bs.call(&"_on_slot_dialog_saved", "a0_r0_c1", {
		"beat_uid": "b2", "seq_code": "0110", "custom_title": "Loop",
		"beat_ids": [31], "notes": "", "locked": false, "is_custom": true
	})
	check_fn.call(
		(cells_map.get("a0_r0_c1") as Object).get_instance_id() == c1_id
		and bt_panel.visible and summary_lbl.text.contains("2"),
		"Single-cell save keeps cell ID, updates summary (2), and shows BacktrackingPanel"
	)
	bs.call(&"_on_cell_moved_or_swapped", "a0_r0_c0", "a0_r0_c1")
	bs.call(&"_on_cell_clear_requested", "a0_r0_c0")
	check_fn.call(
		(cells_map.get("a0_r0_c0") as Object).get_instance_id() == c0_id
		and (cells_map.get("a0_r0_c1") as Object).get_instance_id() == c1_id
		and not bt_panel.visible and summary_lbl.text.contains("1"),
		"Cell swap and clear keep cell IDs, update summary (1), and hide BacktrackingPanel"
	)
	bs.call(&"_on_bank_lock_toggled", "bk_1", true)
	bs.call(&"_on_add_beat_to_studio", 10)
	bs.call(&"_on_bank_remove_requested", "bk_2")
	check_fn.call(
		(bank_map.get("bk_1") as Object).get_instance_id() == b1_id
		and not bank_map.has("bk_2") and b2_id > 0 and bank_map.size() == 2,
		"Bank lock, add, and remove keep sibling BeatBankCard object ID unchanged"
	)
	var b1_style_id: int = b1.get_theme_stylebox(&"panel").get_instance_id()
	var added_card: Control = null
	for bk_k: Variant in bank_map.keys():
		if str(bk_k) != "bk_1":
			added_card = bank_map[bk_k]
	check_fn.call(
		added_card != null
		and added_card.get_theme_stylebox(&"panel").get_instance_id() == b1_style_id,
		"BeatBankCard reuses shared static StyleBoxFlat across default cards"
	)
	bs.call(&"_on_bank_card_dropped_on_cell", "bk_1", "a0_r0_c0")
	bs.call(&"_on_matrix_cell_returned_to_bank", "a0_r0_c0")
	check_fn.call(
		(cells_map.get("a0_r0_c0") as Object).get_instance_id() == c0_id
		and added_card != null and is_instance_valid(added_card),
		"Bank drop onto cell and cell return to bank keep cell and sibling bank card IDs"
	)
	root.remove_child(bs)
	bs.free()


## Verifies DataStore.load_project() uses _project_cache and invalidates on save/delete/undo.
static func _test_project_cache_invalidation(data_store: Node, check_fn: Callable) -> void:
	var proj: Dictionary = data_store.call(
		&"create_project", "CacheTestProj", 2, 2, 2, "Cache test"
	) as Dictionary
	var pid: String = str(proj.get("id", ""))
	if pid.is_empty():
		check_fn.call(false, "DataStore._project_cache test created temp project")
		return
	var p1: Dictionary = data_store.call(&"load_project", pid) as Dictionary
	var cache: Dictionary = data_store.get(&"_project_cache") as Dictionary
	p1["title"] = "MutatedCallerCopy"
	var p2: Dictionary = data_store.call(&"load_project", pid) as Dictionary
	var cache_isolated: bool = (
		cache.has(pid) and str(p2.get("title", "")) == "CacheTestProj"
	)
	p2["title"] = "SavedTitle"
	data_store.call(&"save_project", pid, p2, "Update title")
	var p3: Dictionary = data_store.call(&"load_project", pid) as Dictionary
	var save_updated: bool = (str(p3.get("title", "")) == "SavedTitle")
	var sum_v: Variant = data_store.call(&"get_project_summary", pid)
	var sum_d: Dictionary = sum_v if sum_v is Dictionary else {}
	var summary_ok: bool = (
		str(sum_d.get("id", "")) == pid and str(sum_d.get("title", "")) == "SavedTitle"
	)
	data_store.call(&"delete_project", pid)
	var cache_after_del: Dictionary = data_store.get(&"_project_cache") as Dictionary
	var sum_after_del: Dictionary = data_store.call(&"get_project_summary", pid) as Dictionary
	check_fn.call(
		cache_isolated and save_updated and summary_ok
		and not cache_after_del.has(pid) and sum_after_del.is_empty(),
		"DataStore cache & metadata index hit, isolate mutations, update on save, clear on delete"
	)
