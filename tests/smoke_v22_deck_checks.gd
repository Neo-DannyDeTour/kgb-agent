## Targeted smoke checks for Wave 2A: 70-scene deck controller and BeatSlotDialog chip order.
extends SceneTree

var _passes: int = 0
var _failures: int = 0


## Runs all Wave 2A checks after autoloads finish `_ready()`.
func _process(_delta: float) -> bool:
	print("=== Wave 2A Deck & BeatSlotDialog Checks ===")
	run_all(root, _check)
	print("=== Wave 2A Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


## Executes all Wave 2A assertions using the supplied `check_fn(cond, label)` callback.
static func run_all(tree_root: Window, check_fn: Callable) -> void:
	var deck_ctrl: GDScript = ResourceLoader.load("res://scripts/ui/beat_deck_controller.gd")
	var schema: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd")
	var slot_dlg: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var loc_cls: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd")
	if deck_ctrl == null or schema == null or slot_dlg == null or loc_cls == null:
		check_fn.call(false, "Wave 2A scripts loaded cleanly")
		return
	_check_preset_distribution(deck_ctrl, check_fn)
	_check_preset_preserves_filled_cells(deck_ctrl, check_fn)
	_check_custom_and_deck_cards(deck_ctrl, check_fn)
	_check_schema_normalization(schema, check_fn)
	_check_slot_dialog_chip_order(tree_root, slot_dlg, check_fn)
	_check_localization_keys(loc_cls, check_fn)
	_check_beat_studio_scene_nodes(tree_root, check_fn)


## Verifies 70-scene preset distributes evenly across 3, 4, and 5 Acts.
static func _check_preset_distribution(deck_ctrl: GDScript, check_fn: Callable) -> void:
	var expected: Dictionary = {
		3: [24, 23, 23],
		4: [18, 18, 17, 17],
		5: [14, 14, 14, 14, 14]
	}
	for act_count_var: Variant in expected.keys():
		var act_count: int = int(act_count_var)
		var mat: Dictionary = {
			"act_count": act_count, "cols_per_act": 3, "rows": 4, "cells": {}
		}
		var res_var: Variant = deck_ctrl.call(&"apply_scene_target_preset", mat, 70)
		var res: Dictionary = res_var if res_var is Dictionary else {}
		var counts_var: Variant = mat.get("act_slot_counts")
		var counts: Array = counts_var if counts_var is Array else []
		var exp_arr: Array = expected[act_count_var]
		var match_ok: bool = (counts.size() == act_count)
		var total: int = 0
		for i: int in range(mini(counts.size(), exp_arr.size())):
			var c_val: int = int(counts[i])
			total += c_val
			if c_val != int(exp_arr[i]):
				match_ok = false
		check_fn.call(
			match_ok and total == 70 and int(res.get("total_slots", 0)) == 70
			and int(mat.get("target_scene_count", 0)) == 70,
			"70-scene preset evenly distributes across %d Acts (%s)" % [act_count, str(counts)]
		)


## Verifies applying preset never deletes or overwrites already-filled cells.
static func _check_preset_preserves_filled_cells(deck_ctrl: GDScript, check_fn: Callable) -> void:
	var mat: Dictionary = {
		"act_count": 3,
		"cols_per_act": 3,
		"rows": 10,
		"cells": {
			"a0_r0_c0": {
				"custom_title": "Cold Open", "beat_ids": [], "synopsis": "Rain", "locked": false
			},
			"a0_r9_c0": {
				"custom_title": "Late Act 1 Card", "beat_ids": [12],
				"synopsis": "High slot kept", "locked": true
			},
			"a2_r1_c2": {
				"custom_title": "Climax Beat", "beat_ids": [], "synopsis": "Final", "locked": false
			}
		}
	}
	var res_var: Variant = deck_ctrl.call(&"apply_scene_target_preset", mat, 70)
	var res: Dictionary = res_var if res_var is Dictionary else {}
	var cells: Dictionary = mat.get("cells")
	var counts: Array = mat.get("act_slot_counts")
	var preserved: bool = (
		cells.size() == 3
		and str((cells["a0_r0_c0"] as Dictionary).get("custom_title", "")) == "Cold Open"
		and str((cells["a0_r9_c0"] as Dictionary).get("custom_title", "")) == "Late Act 1 Card"
		and str((cells["a2_r1_c2"] as Dictionary).get("custom_title", "")) == "Climax Beat"
	)
	check_fn.call(
		preserved and int(counts[0]) >= 28 and int(res.get("preserved_filled", 0)) == 3,
		"70-scene preset preserves all filled cells including high-index slot a0_r9_c0"
	)
	deck_ctrl.call(&"adjust_target_on_slot_delta", mat, 1)
	var after_add: int = int(mat.get("target_scene_count", 0))
	deck_ctrl.call(&"adjust_target_on_slot_delta", mat, -2)
	var after_sub: int = int(mat.get("target_scene_count", 0))
	check_fn.call(
		after_add == 71 and after_sub == 69,
		"adjust_target_on_slot_delta tracks +1/-2 slot edits (got %d / %d)" % [after_add, after_sub]
	)


## Verifies pure custom cards and Campbell/Propp deck generation emit empty beat_ids.
static func _check_custom_and_deck_cards(deck_ctrl: GDScript, check_fn: Callable) -> void:
	var uid_box: Array[int] = [0]
	var next_uid: Callable = func() -> String:
		uid_box[0] += 1
		return "u_%d" % uid_box[0]
	var c_var: Variant = deck_ctrl.call(
		&"create_custom_card", "c_1", "  Diner Scene  ", "  Confession  ", "AMBER"
	)
	var custom_card: Dictionary = c_var if c_var is Dictionary else {}
	var c_beats_var: Variant = custom_card.get("beat_ids")
	var c_beats: Array = c_beats_var if c_beats_var is Array else [1]
	check_fn.call(
		c_beats.is_empty()
		and bool(custom_card.get("is_custom", false))
		and str(custom_card.get("custom_title", "")) == "Diner Scene"
		and str(custom_card.get("synopsis", "")) == "Confession"
		and str(custom_card.get("color_tag", "")) == "amber",
		"create_custom_card keeps empty beat_ids and normalizes fields"
	)
	var camp_var: Variant = deck_ctrl.call(
		&"generate_bank_cards", "campbell", 12, 0.0, next_uid, true, 0, "en"
	)
	var campbell: Array = camp_var if camp_var is Array else []
	var campbell_ok: bool = (campbell.size() == 12)
	for card_var: Variant in campbell:
		var card_d: Dictionary = card_var if card_var is Dictionary else {}
		var bids_var: Variant = card_d.get("beat_ids")
		if not (bids_var is Array) or not (bids_var as Array).is_empty():
			campbell_ok = false
	check_fn.call(campbell_ok, "Campbell deck builds 12 cards with empty beat_ids")
	var propp_var: Variant = deck_ctrl.call(
		&"generate_bank_cards", "propp", 31, 0.0, next_uid, true, 0, "en"
	)
	var propp: Array = propp_var if propp_var is Array else []
	var propp_ok: bool = (propp.size() == 31)
	for card_var: Variant in propp:
		var card_d: Dictionary = card_var if card_var is Dictionary else {}
		var bids_var: Variant = card_d.get("beat_ids")
		if not (bids_var is Array) or not (bids_var as Array).is_empty():
			propp_ok = false
	check_fn.call(propp_ok, "Propp deck builds 31 cards with empty beat_ids")
	var custom_var: Variant = deck_ctrl.call(
		&"generate_bank_cards", "custom", 5, 0.0, next_uid, false, 0, "en"
	)
	var custom_gen: Array = custom_var if custom_var is Array else []
	var first_ok: bool = false
	if not custom_gen.is_empty() and custom_gen[0] is Dictionary:
		var first_d: Dictionary = custom_gen[0]
		var fb_var: Variant = first_d.get("beat_ids")
		first_ok = fb_var is Array and (fb_var as Array).is_empty()
	check_fn.call(
		custom_gen.size() == 5 and first_ok,
		"Custom deck generates numbered index cards with empty beat_ids"
	)
	var hint_kgb: String = str(deck_ctrl.call(&"get_deck_hint", "kgb"))
	check_fn.call(
		not hint_kgb.is_empty() and hint_kgb != "deck_hint_kgb",
		"Deck hint returns localized helper text"
	)


## Verifies ProjectSchema v2 defaults and normalizes deck_source and target_scene_count.
static func _check_schema_normalization(schema: GDScript, check_fn: Callable) -> void:
	var ver: int = int(schema.get(&"SCHEMA_VERSION"))
	check_fn.call(ver == 2, "ProjectSchema.SCHEMA_VERSION remains 2")
	var proj_var: Variant = schema.call(&"create_game_project", "p_1", "Deck Test")
	var proj: Dictionary = proj_var if proj_var is Dictionary else {}
	var ch_var: Variant = schema.call(&"get_active_chapter", proj)
	var ch: Dictionary = ch_var if ch_var is Dictionary else {}
	var mat: Dictionary = ch.get("matrix")
	check_fn.call(
		str(mat.get("deck_source", "")) == "kgb" and int(mat.get("target_scene_count", -1)) == 0,
		"New chapter matrix defaults deck_source='kgb' and target_scene_count=0"
	)
	mat["deck_source"] = "invalid_source"
	mat["target_scene_count"] = 999
	var norm_bad: Dictionary = schema.call(&"normalize_project", proj)
	var ch_bad: Dictionary = schema.call(&"get_active_chapter", norm_bad)
	var mat_bad: Dictionary = ch_bad.get("matrix")
	check_fn.call(
		str(mat_bad.get("deck_source", "")) == "kgb"
		and int(mat_bad.get("target_scene_count", 0)) == 200,
		"normalize_project resets invalid deck_source and clamps target_scene_count to 200"
	)
	mat["deck_source"] = "custom"
	mat["target_scene_count"] = 70
	var norm_ok: Dictionary = schema.call(&"normalize_project", proj)
	var ch_ok: Dictionary = schema.call(&"get_active_chapter", norm_ok)
	var mat_ok: Dictionary = ch_ok.get("matrix")
	check_fn.call(
		str(mat_ok.get("deck_source", "")) == "custom"
		and int(mat_ok.get("target_scene_count", 0)) == 70,
		"normalize_project preserves deck_source='custom' and target_scene_count=70"
	)


## Verifies BeatSlotDialog places `_chips_flow` below `_custom_title_edit` (no jump on add/remove).
static func _check_slot_dialog_chip_order(
	tree_root: Window,
	slot_dlg: GDScript,
	check_fn: Callable
) -> void:
	var dlg: ConfirmationDialog = slot_dlg.new()
	tree_root.add_child(dlg)
	var chips: Node = dlg.get(&"_chips_flow") as Node
	var title_edit: Node = dlg.get(&"_custom_title_edit") as Node
	var beat_input: Node = dlg.get(&"_beat_input") as Node
	var entity_picker: Node = dlg.get(&"_entity_picker") as Node
	var notes_label: Node = dlg.get(&"_notes_label") as Node
	var ok_nodes: bool = (
		chips != null and title_edit != null and beat_input != null
		and entity_picker != null and notes_label != null
	)
	if not ok_nodes:
		check_fn.call(false, "BeatSlotDialog expected child controls exist")
		dlg.queue_free()
		return
	var input_row_idx: int = beat_input.get_parent().get_index()
	var title_idx: int = title_edit.get_index()
	var chips_idx: int = chips.get_index()
	var entity_idx: int = entity_picker.get_index()
	var notes_idx: int = notes_label.get_index()
	check_fn.call(
		input_row_idx < title_idx and chips_idx == title_idx + 1
		and chips_idx < entity_idx and chips_idx < notes_idx,
		"BeatSlotDialog _chips_flow is directly after _custom_title_edit "
		+ "(input=%d, title=%d, chips=%d, entity=%d, notes=%d)" % [
			input_row_idx, title_idx, chips_idx, entity_idx, notes_idx
		]
	)
	dlg.queue_free()


## Verifies all new EN/RU localization keys resolve cleanly and differ by language.
static func _check_localization_keys(loc_cls: GDScript, check_fn: Callable) -> void:
	var keys: Array[String] = [
		"deck_kgb", "deck_custom", "deck_campbell", "deck_propp", "deck_tooltip",
		"scene_target_tip", "scene_badge_fmt", "custom_card_btn", "custom_card_dlg_title",
		"custom_card_title_lbl", "custom_card_title_ph", "custom_card_err_empty",
		"deck_hint_kgb", "deck_hint_custom", "deck_hint_campbell", "deck_hint_propp",
		"custom_scene_fmt", "roll_deck_btn", "status_deck_preset_fmt", "status_custom_card_added"
	]
	var all_ok: bool = true
	var missing: String = ""
	for k: String in keys:
		var en_v: String = str(loc_cls.call(&"t", k, "en"))
		var ru_v: String = str(loc_cls.call(&"t", k, "ru"))
		if en_v.is_empty() or en_v == k or ru_v.is_empty() or ru_v == k or en_v == ru_v:
			all_ok = false
			missing = k
			break
	check_fn.call(all_ok, "Wave 2A EN/RU localization keys verified (%s)" % missing)


## Verifies BeatStudioTab scene contains the new deck toolbar & Beat Bank controls.
static func _check_beat_studio_scene_nodes(tree_root: Window, check_fn: Callable) -> void:
	var packed_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if not (packed_res is PackedScene):
		check_fn.call(false, "beat_studio_tab.tscn loads")
		return
	var tab: Node = (packed_res as PackedScene).instantiate()
	tree_root.add_child(tab)
	var has_all: bool = true
	var missing: String = ""
	for node_name: String in [
		"%DeckOption", "%SceneTargetSpin", "%SceneCountBadge", "%CustomCardBtn", "%DeckHintLabel"
	]:
		if tab.get_node_or_null(NodePath(node_name)) == null:
			has_all = false
			missing = node_name
			break
	check_fn.call(has_all, "BeatStudioTab contains Wave 2A controls (%s)" % missing)
	tab.queue_free()


## Tracks standalone assertion results.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)
