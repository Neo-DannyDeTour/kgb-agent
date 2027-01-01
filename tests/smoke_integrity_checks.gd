extends RefCounted
## Smoke checks for PR #47 beat UID preservation, orphan pruning, and SEQ reconciliation.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


## Verifies beat_uid preservation, orphan script pruning, SEQ validation, and reconciliation.
static func _test_seq_lifecycle_v22(root: Node, check_fn: Callable) -> void:
	var dlg_res: Resource = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var loc_res: Resource = ResourceLoader.load("res://scripts/ui/loc.gd")
	var dlg_cls: GDScript = dlg_res as GDScript
	var loc_cls: GDScript = loc_res as GDScript
	check_fn.call(dlg_cls != null and loc_cls != null, "BeatSlotDialog and Loc scripts load")
	if dlg_cls == null or loc_cls == null:
		return
	_test_seq_reconcile_moves_and_chapters(dlg_cls, check_fn)
	_test_bank_roundtrip_and_orphan_pruning(dlg_cls, check_fn)
	_test_seq_validation_drift_and_loc(root, dlg_cls, loc_cls, check_fn)
	_test_orphaned_link_pruning(root, dlg_cls, check_fn)


## Verifies single swap/move, multi-cell insert, and chapter reorder preserve existing SEQ codes.
static func _test_seq_reconcile_moves_and_chapters(dlg_cls: GDScript, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("seq_mv", "SeqMove", "Ch 1", 2, 2, 2)
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var mat1: Dictionary = ch1["matrix"]
	var cells1: Dictionary = mat1["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "First", "beat_ids": [1], "notes": ""
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Second", "beat_ids": [2], "notes": ""
	}
	cells1["a1_r0_c0"] = {
		"beat_uid": "b_3", "seq_code": "0120", "custom_title": "Third", "beat_ids": [3], "notes": ""
	}
	var swapped: bool = bool(
		dlg_cls.call(&"swap_or_move_cells", cells1, "a1_r0_c0", "a0_r0_c0", ch1)
	)
	var beats_after_swap: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	check_fn.call(
		swapped and beats_after_swap.size() == 3
		and str(beats_after_swap[0].get("beat_uid", "")) == "b_3"
		and str(beats_after_swap[0].get("seq_code", "")) == "0120"
		and str(beats_after_swap[1].get("seq_code", "")) == "0110"
		and str(beats_after_swap[2].get("seq_code", "")) == "0100"
		and ScreenplayModelCls.detect_seq_drift(ch1),
		"swap_or_move_cells preserves existing SEQ codes and surfaces drift warning"
	)
	var sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	var ops_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript
	var ins_ok: bool = bool(ops_cls.call(&"move_selected_cells_insert", mat1, sel, "a1_r0_c0", ch1))
	var beats_after_ins: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	check_fn.call(
		ins_ok and beats_after_ins.size() == 3
		and str(beats_after_ins[0].get("seq_code", "")) == "0120"
		and str(beats_after_ins[1].get("seq_code", "")) == "0110"
		and str(beats_after_ins[2].get("seq_code", "")) == "0100",
		"move_selected_cells_insert preserves existing SEQ codes without auto-renumbering"
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2", 2, 2, 2, "", "ch_2")
	var mat2: Dictionary = ch2["matrix"]
	var cells2: Dictionary = mat2["cells"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_4", "seq_code": "0200", "custom_title": "Ch2Beat", "beat_ids": [4], "notes": ""
	}
	chs.append(ch2)
	proj["active_chapter_id"] = "ch_2"
	var moved_ch: bool = bool(dlg_cls.call(&"move_chapter_in_project", proj, -1))
	var all_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "")
	check_fn.call(
		moved_ch and all_beats.size() == 4
		and str(all_beats[0].get("chapter_id", "")) == "ch_2"
		and str(all_beats[0].get("seq_code", "")) == "0200"
		and str(all_beats[1].get("chapter_id", "")) == "ch_1"
		and str(all_beats[1].get("seq_code", "")) == "0120",
		"move_chapter_in_project preserves existing SEQ codes on moved chapters"
	)


## Verifies beat_uid preservation across Beat Bank round-trips and orphan beat_scripts pruning.
static func _test_bank_roundtrip_and_orphan_pruning(dlg_cls: GDScript, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("uid_rt", "UidRT", "Ch 1", 2, 2, 2)
	proj["beat_uid_seq"] = 10
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var mat1: Dictionary = ch1["matrix"]
	var cells1: Dictionary = mat1["cells"]
	var bank1: Array = ch1["beat_bank"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Original",
		"beat_ids": [5], "synopsis": "Vault breach", "notes": "Keep this script",
		"color_tag": "teal", "locked": true,
		"entity_tags": {
			"character_ids": ["ent_1", "ent_1"], "location_ids": ["ent_9"],
			"item_ids": ["ent_5"], "enemy_ids": []
		}
	}
	var scr: Dictionary = proj["script"]
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_1"] = "INT. VAULT - NIGHT\nKeep this script."
	bs["ch_1::b_orphan"] = "Orphaned text to prune."
	bank1.append({"uid": "bk_new", "custom_title": "Fresh", "beat_ids": [6], "notes": ""})
	var displaced_ok: bool = bool(dlg_cls.call(
		&"place_bank_card_on_cell", proj, ch1, cells1, bank1, 0, "a0_r0_c0", "bk_disp"
	))
	var placed_new: Dictionary = cells1["a0_r0_c0"]
	var parked_card: Dictionary = bank1[0]
	var pk_tags: Dictionary = (
		parked_card.get("entity_tags", {}) if parked_card.get("entity_tags") is Dictionary else {}
	)
	check_fn.call(
		displaced_ok and str(placed_new.get("beat_uid", "")) == "b_10"
		and str(parked_card.get("beat_uid", "")) == "b_1"
		and str(parked_card.get("seq_code", "")) == "0100"
		and str(parked_card.get("synopsis", "")) == "Vault breach"
		and str(parked_card.get("color_tag", "")) == "teal"
		and bool(parked_card.get("locked", false))
		and pk_tags.get("character_ids", []) == ["ent_1"]
		and pk_tags.get("location_ids", []) == ["ent_9"]
		and pk_tags.get("item_ids", []) == ["ent_5"],
		"place_bank_card_on_cell mints UID for fresh card and preserves displaced metadata"
	)
	var pruned_1: int = ProjectSchemaCls.prune_orphaned_beat_scripts(proj)
	check_fn.call(
		pruned_1 == 1 and not bs.has("ch_1::b_orphan") and bs.has("ch_1::b_1"),
		"prune_orphaned_beat_scripts prunes orphan while keeping parked bank card script"
	)
	var restored_ok: bool = bool(dlg_cls.call(
		&"place_bank_card_on_cell", proj, ch1, cells1, bank1, 0, "a0_r0_c1", "bk_disp2"
	))
	var restored_cell: Dictionary = cells1["a0_r0_c1"]
	var rs_tags: Dictionary = (
		restored_cell.get("entity_tags", {})
		if restored_cell.get("entity_tags") is Dictionary else {}
	)
	check_fn.call(
		restored_ok and str(restored_cell.get("beat_uid", "")) == "b_1"
		and str(restored_cell.get("seq_code", "")) == "0100"
		and str(restored_cell.get("synopsis", "")) == "Vault breach"
		and str(restored_cell.get("color_tag", "")) == "teal"
		and bool(restored_cell.get("locked", false))
		and rs_tags.get("character_ids", []) == ["ent_1"]
		and rs_tags.get("location_ids", []) == ["ent_9"]
		and rs_tags.get("item_ids", []) == ["ent_5"]
		and bs.has("ch_1::b_1"),
		"Re-placing parked bank card reuses original beat_uid, metadata, entity_tags, and script"
	)
	var ret_ok: bool = bool(
		dlg_cls.call(&"return_cell_to_bank", cells1, bank1, "a0_r0_c1", "bk_ret")
	)
	var ret_card: Dictionary = bank1[bank1.size() - 1]
	var rt_tags: Dictionary = (
		ret_card.get("entity_tags", {}) if ret_card.get("entity_tags") is Dictionary else {}
	)
	check_fn.call(
		ret_ok and str(ret_card.get("beat_uid", "")) == "b_1"
		and str(ret_card.get("seq_code", "")) == "0100"
		and str(ret_card.get("synopsis", "")) == "Vault breach"
		and str(ret_card.get("color_tag", "")) == "teal"
		and bool(ret_card.get("locked", false))
		and rt_tags.get("character_ids", []) == ["ent_1"]
		and rt_tags.get("location_ids", []) == ["ent_9"]
		and rt_tags.get("item_ids", []) == ["ent_5"]
		and ProjectSchemaCls.prune_orphaned_beat_scripts(proj) == 0 and bs.has("ch_1::b_1"),
		"return_cell_to_bank preserves beat_uid, metadata, entity_tags, and protects script"
	)
	bank1.append({
		"uid": "bk_raw", "beat_uid": "b_raw", "custom_title": "RawBank",
		"entity_tags": {"character_ids": ["ent_2", "ent_2", ""]}
	})
	var norm_proj: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var norm_bank: Array = ((norm_proj["chapters"] as Array)[0] as Dictionary)["beat_bank"]
	var norm_raw: Dictionary = norm_bank[norm_bank.size() - 1]
	var nr_tags: Dictionary = (
		norm_raw.get("entity_tags", {}) if norm_raw.get("entity_tags") is Dictionary else {}
	)
	check_fn.call(
		nr_tags.get("character_ids", []) == ["ent_2"]
		and nr_tags.has("location_ids") and nr_tags.has("item_ids") and nr_tags.has("enemy_ids"),
		"ProjectSchema.normalize_project normalizes entity_tags on parked beat_bank cards"
	)
	bank1.clear()
	var pruned_after_bank: int = ProjectSchemaCls.prune_orphaned_beat_scripts(proj)
	check_fn.call(
		pruned_after_bank == 1 and not bs.has("ch_1::b_1"),
		"Clearing Beat Bank and pruning removes unreferenced beat_scripts key"
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2", 2, 2, 2, "", "ch_2")
	var mat2: Dictionary = ch2["matrix"]
	var cells2: Dictionary = mat2["cells"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_20", "seq_code": "0200", "custom_title": "Doomed", "beat_ids": [7], "notes": ""
	}
	chs.append(ch2)
	bs["ch_2::b_20"] = "Chapter 2 script"
	proj["active_chapter_id"] = "ch_2"
	var del_v: Variant = dlg_cls.call(&"delete_active_chapter", proj)
	var del_res: Dictionary = del_v if del_v is Dictionary else {}
	check_fn.call(
		bool(del_res.get("ok", false)) and not bs.has("ch_2::b_20"),
		"delete_active_chapter prunes deleted chapter's beat_scripts entries"
	)


## Verifies validate_seq_code, detect_seq_drift, renumber_project_seqs, dialog check, and EN/RU loc.
static func _test_seq_validation_drift_and_loc(
	root: Node,
	dlg_cls: GDScript,
	loc_cls: GDScript,
	check_fn: Callable
) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("seq_val", "SeqVal", "Ch 1", 2, 2, 2)
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var mat1: Dictionary = ch1["matrix"]
	var cells1: Dictionary = mat1["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "A", "beat_ids": [1], "notes": ""
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "B", "beat_ids": [2], "notes": ""
	}
	var v_empty: Dictionary = ScreenplayModelCls.validate_seq_code("   ", ch1, "a0_r0_c1")
	var v_bad: Dictionary = ScreenplayModelCls.validate_seq_code("ABC", ch1, "a0_r0_c1")
	var v_bad_suf: Dictionary = ScreenplayModelCls.validate_seq_code("0100AB", ch1, "a0_r0_c1")
	var v_dup: Dictionary = ScreenplayModelCls.validate_seq_code("0100", ch1, "a0_r0_c1")
	var v_ok_suf: Dictionary = ScreenplayModelCls.validate_seq_code("0100A", ch1, "a0_r0_c1")
	var v_ok_self: Dictionary = ScreenplayModelCls.validate_seq_code("0110", ch1, "a0_r0_c1")
	check_fn.call(
		not bool(v_empty.get("valid", true)) and str(v_empty.get("error_key", "")) == "seq_err_empty"
		and not bool(v_bad.get("valid", true)) and str(v_bad.get("error_key", "")) == "seq_err_format"
		and not bool(v_bad_suf.get("valid", true))
		and not bool(v_dup.get("valid", true))
		and str(v_dup.get("error_key", "")) == "seq_err_duplicate"
		and bool(v_ok_suf.get("valid", false)) and bool(v_ok_self.get("valid", false)),
		"validate_seq_code rejects empty/format/duplicate and accepts valid + own code"
	)
	var c1: Dictionary = cells1["a0_r0_c0"]
	c1["seq_code"] = "0150"
	check_fn.call(
		ScreenplayModelCls.detect_seq_drift(ch1),
		"detect_seq_drift flags out-of-order manual SEQ edit"
	)
	ScreenplayModelCls.renumber_project_seqs(proj)
	check_fn.call(
		not ScreenplayModelCls.detect_seq_drift(ch1) and str(c1.get("seq_code", "")) == "1000",
		"renumber_project_seqs restores monotonic chapter SEQ codes"
	)
	var dlg: ConfirmationDialog = dlg_cls.new() as ConfirmationDialog
	root.add_child(dlg)
	var emitted: Array[bool] = [false]
	dlg.connect(&"slot_saved", func(_k: String, _d: Dictionary) -> void: emitted[0] = true)
	dlg.call(&"open_for_cell", "a0_r0_c1", cells1["a0_r0_c1"], "1010", [], ch1)
	var seq_edit: LineEdit = dlg.get(&"_seq_edit") as LineEdit
	seq_edit.text = "1000"
	dlg.call(&"_on_confirmed")
	var err_lbl: Label = dlg.get(&"_seq_error_label") as Label
	check_fn.call(
		not emitted[0] and err_lbl.visible and not err_lbl.text.is_empty(),
		"BeatSlotDialog._on_confirmed rejects duplicate SEQ and shows inline error"
	)
	root.remove_child(dlg)
	dlg.free()
	var loc_ok: bool = true
	for key: String in [
		"seq_err_empty", "seq_err_format", "seq_err_duplicate", "seq_drift_notice",
		"script_renumber_chapter_btn", "script_renumber_all_btn",
		"script_renumbered_chapter", "script_renumbered_all"
	]:
		var en_s: String = str(loc_cls.call(&"t", key, "en"))
		var ru_s: String = str(loc_cls.call(&"t", key, "ru"))
		if en_s.is_empty() or en_s == key or ru_s.is_empty() or ru_s == en_s:
			loc_ok = false
	check_fn.call(loc_ok, "All new SEQ validation, drift, and renumber EN/RU loc keys verified")


## Verifies orphan link pruning on normalization, deletion paths, Undo, and downstream guards.
static func _test_orphaned_link_pruning(
	root: Node,
	dlg_cls: GDScript,
	check_fn: Callable
) -> void:
	_test_normalize_and_chapter_link_pruning(dlg_cls, check_fn)
	_test_beat_studio_deletion_paths_and_undo(root, check_fn)
	_test_downstream_unresolved_link_guards(root, check_fn)


## Verifies ProjectSchema.normalize_project, Beat Bank preservation, and chapter deletion pruning.
static func _test_normalize_and_chapter_link_pruning(
	dlg_cls: GDScript,
	check_fn: Callable
) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"link_norm", "LinkNorm", "Ch 1", 2, 2, 2
	)
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var b1: Array = ch1["beat_bank"]
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2", 2, 2, 2, "", "ch_2")
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	(proj["chapters"] as Array).append(ch2)
	c1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Start", "beat_ids": [1],
		"links": [
			{"target": "ch_1::b_2", "label": "Canonical", "condition": ""},
			{"target": "b_2", "label": "Shorthand", "condition": ""},
			{"target": "0110", "label": "SeqCode", "condition": ""},
			{"target": "seq_0110_b_2", "label": "Legacy", "condition": ""},
			{"target": "ch_2::b_5", "label": "CrossCh", "condition": ""},
			{"target": "ch_1::b_bank", "label": "ParkedBank", "condition": ""},
			{"target": "ch_1::b_dead", "label": "DeadCanon", "condition": ""},
			{"target": "b_missing", "label": "DeadShort", "condition": ""},
			{"target": "9999", "label": "DeadSeq", "condition": ""},
			{"target": "seq_9999_b_dead", "label": "DeadLegacy", "condition": ""}
		]
	}
	c1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Mid", "beat_ids": [2]
	}
	b1.append({
		"uid": "bk_1", "beat_uid": "b_bank", "seq_code": "0120",
		"custom_title": "Parked", "beat_ids": [3], "locked": true
	})
	c2["a0_r0_c0"] = {
		"beat_uid": "b_5", "seq_code": "0200", "custom_title": "Ch2Beat", "beat_ids": [4]
	}
	var norm1: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var norm2: Dictionary = ProjectSchemaCls.normalize_project(norm1)
	var norm_c1: Dictionary = (
		((norm1["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
	)["cells"]
	var kept_links: Array = (norm_c1["a0_r0_c0"] as Dictionary).get("links", [])
	var kept_targets: Array[String] = []
	for lk_v: Variant in kept_links:
		if lk_v is Dictionary:
			kept_targets.append(str((lk_v as Dictionary).get("target", "")))
	check_fn.call(
		kept_targets.size() == 6
		and kept_targets.has("ch_1::b_2") and kept_targets.has("b_2")
		and kept_targets.has("0110") and kept_targets.has("seq_0110_b_2")
		and kept_targets.has("ch_2::b_5") and kept_targets.has("ch_1::b_bank")
		and not kept_targets.has("ch_1::b_dead") and not kept_targets.has("b_missing")
		and not kept_targets.has("9999") and not kept_targets.has("seq_9999_b_dead")
		and JSON.stringify(norm1) == JSON.stringify(norm2),
		"normalize_project prunes dangling targets, keeps valid/bank links, and is idempotent"
	)
	norm1["active_chapter_id"] = "ch_2"
	var del_v: Variant = dlg_cls.call(&"delete_active_chapter", norm1)
	var del_res: Dictionary = del_v if del_v is Dictionary else {}
	var after_ch_del: Array = (norm_c1["a0_r0_c0"] as Dictionary).get("links", [])
	var has_ch2_link: bool = false
	for lk_v: Variant in after_ch_del:
		if lk_v is Dictionary and str((lk_v as Dictionary).get("target", "")) == "ch_2::b_5":
			has_ch2_link = true
	check_fn.call(
		bool(del_res.get("ok", false)) and not has_ch2_link and after_ch_del.size() == 5,
		"delete_active_chapter prunes cross-chapter links targeting deleted chapter"
	)


## Builds a compact 1-chapter BeatStudioTab fixture with linked matrix cells and bank cards.
static func _make_studio_link_fixture() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"studio_link_prune", "StudioLinkPrune", "Ch 1", 2, 2, 2
	)
	proj["beat_uid_seq"] = 20
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Hub", "beat_ids": [1],
		"locked": true,
		"links": [
			{"target": "ch_1::b_2", "label": "ToClear", "condition": ""},
			{"target": "ch_1::b_3", "label": "ToInline", "condition": ""},
			{"target": "ch_1::b_4", "label": "ToShortcut", "condition": ""},
			{"target": "ch_1::b_5", "label": "ToDialog", "condition": ""},
			{"target": "ch_1::b_bk_unlock", "label": "ToBankUnlock", "condition": ""},
			{"target": "ch_1::b_bk_lock", "label": "ToBankLock", "condition": ""}
		]
	}
	c1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "ClearTarget", "beat_ids": [2]
	}
	c1["a0_r1_c0"] = {
		"beat_uid": "b_3", "seq_code": "0120", "custom_title": "InlineTarget", "beat_ids": []
	}
	c1["a0_r1_c1"] = {
		"beat_uid": "b_4", "seq_code": "0130", "custom_title": "ShortcutTarget", "beat_ids": [4]
	}
	c1["a1_r0_c0"] = {
		"beat_uid": "b_5", "seq_code": "0140", "custom_title": "DialogTarget", "beat_ids": [5]
	}
	var bank: Array = ch1["beat_bank"]
	bank.append({
		"uid": "bk_u", "beat_uid": "b_bk_unlock", "seq_code": "0150",
		"custom_title": "BankUnlock", "beat_ids": [6], "locked": false
	})
	bank.append({
		"uid": "bk_l", "beat_uid": "b_bk_lock", "seq_code": "0160",
		"custom_title": "BankLock", "beat_ids": [7], "locked": true
	})
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_2"] = "Script 2"
	bs["ch_1::b_3"] = "Script 3"
	bs["ch_1::b_4"] = "Script 4"
	bs["ch_1::b_5"] = "Script 5"
	return ProjectSchemaCls.normalize_project(proj)


## Verifies all BeatStudioTab deletion paths prune scripts+links, update badges, and support Undo.
static func _test_beat_studio_deletion_paths_and_undo(root: Node, check_fn: Callable) -> void:
	var bs_packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	check_fn.call(bs_packed != null, "beat_studio_tab.tscn loads for link-pruning checks")
	if bs_packed == null:
		return
	var ds: Node = root.get_node_or_null("/root/DataStore")
	var prev_pid: String = str(ds.get(&"active_project_id")) if ds != null else ""
	var tab: Control = bs_packed.instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = _make_studio_link_fixture()
	var pid: String = str(proj.get("id", "studio_link_prune"))
	if ds != null:
		ds.call(&"save_project", pid, proj, "", "test")
		ds.set(&"active_project_id", pid)
		var hist: Object = ds.get(&"history") as Object
		if hist != null:
			hist.call(&"load_for_project", pid, proj)
	tab.call(&"_load_project_into_ui", proj)

	# 1. Single-cell clear updates source badge and Undo restores beat + link in one step.
	tab.call(&"_on_cell_clear_requested", "a0_r0_c1")
	var cur_proj: Dictionary = tab.get(&"_project") as Dictionary
	var ch1: Dictionary = (cur_proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var hub_links_1: Array = (cells["a0_r0_c0"] as Dictionary).get("links", [])
	var cells_ui: Dictionary = tab.get(&"_cells_by_coord") as Dictionary
	var hub_cell: Control = cells_ui.get("a0_r0_c0") as Control
	var badge_lbl: Label = hub_cell.get(&"_links_badge_label") as Label if hub_cell != null else null
	check_fn.call(
		hub_links_1.size() == 5 and badge_lbl != null and badge_lbl.text == "↗ 5",
		"_on_cell_clear_requested prunes incoming link and updates source matrix card badge"
	)
	var undo_ok: bool = false
	if ds != null:
		var hist: Object = ds.get(&"history") as Object
		if hist != null and bool(hist.call(&"can_undo")):
			var restored_v: Variant = hist.call(&"undo")
			if restored_v is Dictionary and not (restored_v as Dictionary).is_empty():
				var rest_p: Dictionary = restored_v as Dictionary
				var r_cells: Dictionary = (
					((rest_p["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary
				)["cells"]
				var r_links: Array = (r_cells["a0_r0_c0"] as Dictionary).get("links", [])
				undo_ok = r_cells.has("a0_r0_c1") and r_links.size() == 6
	check_fn.call(undo_ok, "Undo restores both deleted beat and pruned incoming link in one step")

	# 2. Inline empty edit erases beat, prunes orphaned script, and prunes incoming link.
	tab.call(&"_on_cell_inline_edited", "a0_r1_c0", "", "")
	cur_proj = tab.get(&"_project") as Dictionary
	var bs: Dictionary = (cur_proj["script"] as Dictionary)["beat_scripts"]
	cells = (((cur_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var hub_links_2: Array = (cells["a0_r0_c0"] as Dictionary).get("links", [])
	check_fn.call(
		not cells.has("a0_r1_c0") and not bs.has("ch_1::b_3") and hub_links_2.size() == 4,
		"_on_cell_inline_edited empty clear prunes orphaned script and incoming link"
	)

	# 3. Keyboard shortcut delete prunes orphaned script and incoming link.
	tab.set(&"_active_stage", 0)
	var sel_arr: Array[String] = ["a0_r1_c1"]
	tab.set(&"_selected_coords", sel_arr)
	var sc_ok: bool = bool(tab.call(&"_handle_matrix_shortcut_op", false))
	cur_proj = tab.get(&"_project") as Dictionary
	bs = (cur_proj["script"] as Dictionary)["beat_scripts"]
	cells = (((cur_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var hub_links_3: Array = (cells["a0_r0_c0"] as Dictionary).get("links", [])
	check_fn.call(
		sc_ok and not cells.has("a0_r1_c1") and not bs.has("ch_1::b_4") and hub_links_3.size() == 3,
		"_handle_matrix_shortcut_op delete prunes orphaned script and incoming link"
	)

	# 4. Slot dialog clear prunes script + link and updates badge.
	tab.call(&"_on_slot_dialog_saved", "a1_r0_c0", {})
	cur_proj = tab.get(&"_project") as Dictionary
	bs = (cur_proj["script"] as Dictionary)["beat_scripts"]
	cells = (((cur_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var hub_links_4: Array = (cells["a0_r0_c0"] as Dictionary).get("links", [])
	check_fn.call(
		not cells.has("a1_r0_c0") and not bs.has("ch_1::b_5") and hub_links_4.size() == 2,
		"_on_slot_dialog_saved clear prunes orphaned script and incoming link"
	)

	# 5. Clear bank prunes link to unlocked card while preserving link to locked card.
	tab.call(&"_on_clear_bank_pressed")
	cur_proj = tab.get(&"_project") as Dictionary
	cells = (((cur_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var hub_links_5: Array = (cells["a0_r0_c0"] as Dictionary).get("links", [])
	var only_locked_left: bool = (
		hub_links_5.size() == 1
		and str((hub_links_5[0] as Dictionary).get("target", "")) == "ch_1::b_bk_lock"
	)
	check_fn.call(
		only_locked_left,
		"_on_clear_bank_pressed prunes unlocked bank link and keeps locked bank card link"
	)

	# 6. Removing remaining bank card prunes its incoming link and hides badge.
	tab.call(&"_on_bank_remove_requested", "bk_l")
	cur_proj = tab.get(&"_project") as Dictionary
	cells = (((cur_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var hub_links_6: Array = (cells["a0_r0_c0"] as Dictionary).get("links", [])
	cells_ui = tab.get(&"_cells_by_coord") as Dictionary
	hub_cell = cells_ui.get("a0_r0_c0") as Control
	badge_lbl = hub_cell.get(&"_links_badge_label") as Label if hub_cell != null else null
	check_fn.call(
		hub_links_6.is_empty() and badge_lbl != null and not badge_lbl.visible,
		"_on_bank_remove_requested prunes bank link and clears matrix card badge"
	)

	root.remove_child(tab)
	tab.queue_free()
	if ds != null:
		ds.call(&"delete_project", pid)
		ds.set(&"active_project_id", prev_pid)


## Verifies NarrativeExportModel, PromptBuilder, and StructuralValidator guard unresolved targets.
static func _test_downstream_unresolved_link_guards(root: Node, check_fn: Callable) -> void:
	var exp_model_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_export_model.gd"
	) as GDScript
	var exporter_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_exporter.gd"
	) as GDScript
	var val_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/structural_validator.gd"
	) as GDScript
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"down_guard", "DownGuard", "Ch 1", 2, 2, 2
	)
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Alpha", "beat_ids": [1],
		"links": [{"target": "ch_1::b_deleted", "label": "Ghost path", "condition": ""}]
	}
	c1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Beta", "beat_ids": [2],
		"links": []
	}
	var model: Dictionary = exp_model_cls.call(&"build", proj, "", "en")
	var beats: Array = model.get("beats", [])
	var b0_links: Array = (beats[0] as Dictionary).get("links", []) if not beats.is_empty() else []
	var fallback_ok: bool = (
		b0_links.size() == 1
		and bool((b0_links[0] as Dictionary).get("is_implicit", false))
		and str((b0_links[0] as Dictionary).get("target_beat_uid", "")) == "b_2"
	)
	var ink_out: String = str(exporter_cls.call(&"export_project", "ink", proj, "", "en"))
	var twee_out: String = str(exporter_cls.call(&"export_project", "twee", proj, "", "en"))
	var yarn_out: String = str(exporter_cls.call(&"export_project", "yarn", proj, "", "en"))
	var articy_out: String = str(exporter_cls.call(&"export_project", "articy", proj, "", "en"))
	var godot_out: String = str(exporter_cls.call(&"export_project", "json", proj, "", "en"))
	var all_exports_ok: bool = (
		fallback_ok
		and ink_out.contains("-> beat_b_2") and not ink_out.contains("b_deleted")
		and twee_out.contains("beat_b_2") and not twee_out.contains("b_deleted")
		and yarn_out.contains("<<jump beat_b_2>>") and not yarn_out.contains("b_deleted")
		and articy_out.contains("beat_b_2") and not articy_out.contains("b_deleted")
		and godot_out.contains("beat_b_2") and not godot_out.contains("b_deleted")
	)
	check_fn.call(
		all_exports_ok,
		"NarrativeExportModel and all 5 exporters fall back to linear next beat on dead links"
	)

	var ai_node: Node = root.get_node_or_null("AIBackend")
	var pb_cls: GDScript = null
	if ai_node != null and ai_node.get_script() is GDScript:
		var pb_v: Variant = (ai_node.get_script() as GDScript).get_script_constant_map().get(
			"PromptBuilder"
		)
		if pb_v is GDScript:
			pb_cls = pb_v as GDScript
	var prompt_ok: bool = false
	if pb_cls != null:
		var labels: Dictionary = {"ch_1::b_2": "SEQ. 0110 (Beta)", "b_2": "SEQ. 0110 (Beta)"}
		var row: Dictionary = {
			"chapter_id": "ch_1",
			"links": [
				{"target": "ch_1::b_deleted", "label": "Ghost", "condition": ""},
				{"target": "ch_1::b_2", "label": "Live", "condition": ""}
			]
		}
		var formatted: Array = pb_cls.call(&"_format_beat_links_lines", row, labels)
		var joined: String = "\n".join(formatted)
		prompt_ok = (
			formatted.size() == 1
			and joined.contains("SEQ. 0110 (Beta)")
			and not joined.contains("b_deleted")
		)
	check_fn.call(
		prompt_ok,
		"AIBackend.PromptBuilder._format_beat_links_lines omits unresolved targets"
	)

	var planned: Array[Dictionary] = [
		{
			"chapter_id": "ch_1", "beat_uid": "b_1", "seq_code": "0100", "beat_ids": [1],
			"links": [{"target": "ch_1::b_deleted", "label": "Ghost choice", "condition": ""}]
		},
		{"chapter_id": "ch_1", "beat_uid": "b_2", "seq_code": "0110", "beat_ids": [2], "links": []}
	]
	var tr_text: String = "Beat #1 starts. BUT trouble strikes. THEREFORE Beat #2 resolves it."
	var rep: Dictionary = val_cls.call(&"validate_treatment", tr_text, planned, "none", "en")
	var metrics: Dictionary = rep.get("metrics", {})
	var has_unaddr: bool = false
	for iss_v: Variant in (rep.get("issues", []) as Array):
		if iss_v is Dictionary and str((iss_v as Dictionary).get("code", "")) == "unaddressed_branches":
			has_unaddr = true
	check_fn.call(
		not has_unaddr
		and int(metrics.get("explicit_branch_count", -1)) == 0
		and (metrics.get("unaddressed_branch_labels", []) as Array).is_empty(),
		"StructuralValidator raises zero false unaddressed_branches warnings for deleted targets"
	)
