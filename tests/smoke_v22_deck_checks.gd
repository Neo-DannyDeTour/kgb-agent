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
	_check_all_framework_decks(deck_ctrl, check_fn)
	_check_schema_normalization(schema, check_fn)
	_check_framework_badges(check_fn)
	_check_slot_dialog_chip_order(tree_root, slot_dlg, check_fn)
	_check_localization_keys(loc_cls, check_fn)
	_check_beat_studio_scene_nodes(tree_root, check_fn)
	_check_beat_studio_framework_handoff(tree_root, deck_ctrl, check_fn)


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


## Verifies all 8 data-driven framework decks generate expected counts, EN/RU text, and meta.
static func _check_all_framework_decks(deck_ctrl: GDScript, check_fn: Callable) -> void:
	var uid_box: Array[int] = [0]
	var next_uid: Callable = func() -> String:
		uid_box[0] += 1
		return "fw_%d" % uid_box[0]
	var expected_counts: Dictionary = {
		"harmon": 8,
		"save_the_cat": 15,
		"act_structures": 3,
		"booker": 7,
		"vonnegut": 8,
		"polti": 36,
		"aristotle": 6,
		"borges": 4
	}
	var valid_colors: Array[String] = ["blue", "teal", "amber", "red", "purple", "green"]
	for fw_id_var: Variant in expected_counts.keys():
		var fw_id: String = str(fw_id_var)
		var exp_cnt: int = int(expected_counts[fw_id_var])
		var en_var: Variant = deck_ctrl.call(
			&"generate_bank_cards", fw_id, 4, 0.0, next_uid, true, 0, "en"
		)
		var ru_var: Variant = deck_ctrl.call(
			&"generate_bank_cards", fw_id, 4, 0.0, next_uid, true, 0, "ru"
		)
		var en_cards: Array = en_var if en_var is Array else []
		var ru_cards: Array = ru_var if ru_var is Array else []
		var deck_ok: bool = (en_cards.size() == exp_cnt and ru_cards.size() == exp_cnt)
		var diff_lang: bool = false
		for i: int in range(mini(en_cards.size(), ru_cards.size())):
			var ce: Dictionary = en_cards[i] if en_cards[i] is Dictionary else {}
			var cr: Dictionary = ru_cards[i] if ru_cards[i] is Dictionary else {}
			var bids_var: Variant = ce.get("beat_ids")
			var fm_var: Variant = ce.get("framework_meta")
			var fm: Dictionary = fm_var if fm_var is Dictionary else {}
			var en_t: String = str(ce.get("custom_title", "")).strip_edges()
			var ru_t: String = str(cr.get("custom_title", "")).strip_edges()
			var en_s: String = str(ce.get("synopsis", "")).strip_edges()
			var ru_s: String = str(cr.get("synopsis", "")).strip_edges()
			var col: String = str(ce.get("color_tag", ""))
			if not (bids_var is Array) or not (bids_var as Array).is_empty():
				deck_ok = false
			if en_t.is_empty() or ru_t.is_empty() or en_s.is_empty() or ru_s.is_empty():
				deck_ok = false
			if not valid_colors.has(col):
				deck_ok = false
			if str(fm.get("framework_id", "")) != fw_id or str(fm.get("stage_id", "")).is_empty():
				deck_ok = false
			if en_t != ru_t and en_s != ru_s:
				diff_lang = true
		check_fn.call(
			deck_ok and diff_lang,
			"Framework deck '%s' builds %d localized EN/RU cards with valid meta" % [fw_id, exp_cnt]
		)
	var fallback_item: Dictionary = {"title": "English Only", "summary": "EN synopsis only"}
	var fb_title: String = str(
		deck_ctrl.call(&"_extract_framework_item_title", fallback_item, 1, true)
	)
	var fb_syn: String = str(
		deck_ctrl.call(&"_extract_framework_item_synopsis", fallback_item, true)
	)
	check_fn.call(
		fb_title == "1. English Only" and fb_syn == "EN synopsis only",
		"Data-driven generator falls back to English when Russian fields are missing"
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
	var all_sources: Array[String] = [
		"kgb", "custom", "campbell", "propp",
		"harmon", "save_the_cat", "act_structures", "booker",
		"vonnegut", "polti", "aristotle", "borges"
	]
	var all_preserved: bool = true
	var failed_src: String = ""
	for src: String in all_sources:
		mat["deck_source"] = src
		ch["beat_bank"] = [{
			"uid": "b_test_%s" % src,
			"beat_ids": [],
			"custom_title": "Card %s" % src,
			"synopsis": "Synopsis",
			"framework_meta": {"framework_id": src, "stage_id": "%s_1" % src}
		}]
		var norm_p: Dictionary = schema.call(&"normalize_project", proj)
		var norm_ch: Dictionary = schema.call(&"get_active_chapter", norm_p)
		var norm_m: Dictionary = norm_ch.get("matrix")
		var norm_b: Array = norm_ch.get("beat_bank")
		var card_fm: Dictionary = (norm_b[0] as Dictionary).get("framework_meta", {})
		if (
			str(norm_m.get("deck_source", "")) != src
			or str(card_fm.get("framework_id", "")) != src
			or str(card_fm.get("stage_id", "")) != "%s_1" % src
		):
			all_preserved = false
			failed_src = src
			break
	check_fn.call(
		all_preserved,
		"normalize_project preserves all 12 deck_source values and card framework_meta (%s)"
		% failed_src
	)


## Verifies ProppArchetypeLinks.format_framework_badge formats localized EN/RU badges for all 10.
static func _check_framework_badges(check_fn: Callable) -> void:
	var links: GDScript = ResourceLoader.load("res://scripts/data/propp_archetype_links.gd")
	if links == null:
		check_fn.call(false, "propp_archetype_links.gd loaded")
		return
	var fw_ids: Array[String] = [
		"campbell", "propp", "harmon", "save_the_cat", "act_structures",
		"booker", "vonnegut", "polti", "aristotle", "borges"
	]
	var all_ok: bool = true
	var failed_fw: String = ""
	for fw_id: String in fw_ids:
		var meta: Dictionary = {
			"framework_id": fw_id,
			"stage_id": "%s_1" % fw_id,
			"propp_symbol": "β" if fw_id == "propp" else ""
		}
		var en_b: String = str(links.call(&"format_framework_badge", meta, "en"))
		var ru_b: String = str(links.call(&"format_framework_badge", meta, "ru"))
		if en_b.is_empty() or ru_b.is_empty() or en_b == ru_b or en_b.contains("%s_1" % fw_id):
			all_ok = false
			failed_fw = "%s (%s / %s)" % [fw_id, en_b, ru_b]
			break
	check_fn.call(
		all_ok,
		"format_framework_badge returns distinct localized EN/RU badges for all 10 (%s)"
		% failed_fw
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
		"deck_kgb", "deck_custom", "deck_campbell", "deck_propp",
		"deck_harmon", "deck_save_the_cat", "deck_act_structures", "deck_booker",
		"deck_vonnegut", "deck_polti", "deck_aristotle", "deck_borges",
		"deck_tooltip", "scene_target_tip", "scene_badge_fmt",
		"custom_card_btn", "custom_card_dlg_title",
		"custom_card_title_lbl", "custom_card_title_ph", "custom_card_err_empty",
		"deck_hint_kgb", "deck_hint_custom", "deck_hint_campbell", "deck_hint_propp",
		"deck_hint_harmon", "deck_hint_save_the_cat", "deck_hint_act_structures",
		"deck_hint_booker", "deck_hint_vonnegut", "deck_hint_polti",
		"deck_hint_aristotle", "deck_hint_borges",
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


## Verifies Use in Studio syncs Stage 1 deck_source without erasing bank cards, and rolls full deck.
static func _check_beat_studio_framework_handoff(
	tree_root: Window,
	deck_ctrl: GDScript,
	check_fn: Callable
) -> void:
	var packed_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if not (packed_res is PackedScene):
		check_fn.call(false, "beat_studio_tab.tscn loads for handoff test")
		return
	var tab: Control = (packed_res as PackedScene).instantiate() as Control
	tree_root.add_child(tab)
	var deck_opt: OptionButton = tab.get_node_or_null(NodePath("%DeckOption")) as OptionButton
	var fw_opt: OptionButton = tab.get(&"_framework_option") as OptionButton
	check_fn.call(
		deck_opt != null and deck_opt.item_count == 12,
		"Stage 1 DeckOption lists all 12 deck sources (got %d)"
		% (deck_opt.item_count if deck_opt != null else -1)
	)
	var bank: Array = tab.call(&"_get_active_bank")
	bank.append(deck_ctrl.call(&"create_custom_card", "keep_me_1", "Existing Card", "Keep me", ""))
	var pre_count: int = bank.size()
	tab.call(&"_on_use_framework_in_studio", "save_the_cat", "")
	var mat: Dictionary = tab.call(&"_get_active_matrix")
	var post_bank: Array = tab.call(&"_get_active_bank")
	var fw_sel: String = (
		str(fw_opt.get_item_metadata(fw_opt.selected))
		if fw_opt != null and fw_opt.selected >= 0 else ""
	)
	var deck_sel: String = (
		str(deck_opt.get_item_metadata(deck_opt.selected))
		if deck_opt != null and deck_opt.selected >= 0 else ""
	)
	check_fn.call(
		fw_sel == "save_the_cat"
		and str(mat.get("deck_source", "")) == "save_the_cat"
		and deck_sel == "save_the_cat"
		and post_bank.size() == pre_count,
		"Use in Studio syncs Stage 2 & Stage 1 deck_source='save_the_cat' without erasing bank"
	)
	tab.call(&"_append_rolled_to_bank", 4, true)
	var rolled_bank: Array = tab.call(&"_get_active_bank")
	check_fn.call(
		rolled_bank.size() == 15,
		"Rolling save_the_cat deck with clear_unlocked generates full 15-card deck (got %d)"
		% rolled_bank.size()
	)
	tab.queue_free()


## Tracks standalone assertion results.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)
