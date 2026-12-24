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


## Verifies single swap/move, multi-cell insert, and chapter reorder produce monotonic SEQ codes.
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
		and str(beats_after_swap[0].get("seq_code", "")) == "0100"
		and str(beats_after_swap[1].get("seq_code", "")) == "0110"
		and str(beats_after_swap[2].get("seq_code", "")) == "0120"
		and not ScreenplayModelCls.detect_seq_drift(ch1),
		"swap_or_move_cells reconciles SEQ codes monotonically in reading order"
	)
	var sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	var ops_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript
	var ins_ok: bool = bool(ops_cls.call(&"move_selected_cells_insert", mat1, sel, "a1_r0_c0", ch1))
	var beats_after_ins: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	check_fn.call(
		ins_ok and beats_after_ins.size() == 3
		and str(beats_after_ins[0].get("seq_code", "")) == "0100"
		and str(beats_after_ins[1].get("seq_code", "")) == "0110"
		and str(beats_after_ins[2].get("seq_code", "")) == "0120"
		and not ScreenplayModelCls.detect_seq_drift(ch1),
		"move_selected_cells_insert reconciles SEQ codes without drift or suffixes"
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
		and str(all_beats[0].get("seq_code", "")) == "0100"
		and str(all_beats[1].get("chapter_id", "")) == "ch_1"
		and str(all_beats[1].get("seq_code", "")) == "0200",
		"move_chapter_in_project updates chapter-prefixed SEQ codes for moved chapters"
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
		not ScreenplayModelCls.detect_seq_drift(ch1) and str(c1.get("seq_code", "")) == "0100",
		"renumber_project_seqs restores monotonic chapter SEQ codes"
	)
	var dlg: ConfirmationDialog = dlg_cls.new() as ConfirmationDialog
	root.add_child(dlg)
	var emitted: Array[bool] = [false]
	dlg.connect(&"slot_saved", func(_k: String, _d: Dictionary) -> void: emitted[0] = true)
	dlg.call(&"open_for_cell", "a0_r0_c1", cells1["a0_r0_c1"], "0110", [], ch1)
	var seq_edit: LineEdit = dlg.get(&"_seq_edit") as LineEdit
	seq_edit.text = "0100"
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
