## Headless unit tests for BeatSlotDialog outgoing links, normalization, bank, and validation.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const LocV2Cls = preload("res://scripts/ui/loc_v2.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Beat Outgoing Links Test Suite ===")
	_run_all_tests()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	_test_schema_link_normalization()
	_test_slot_dialog_and_exporters()
	_test_beat_bank_round_trip()
	_test_matrix_cell_branch_badge()
	_test_dangling_link_validation()
	_test_localization_keys()


func _make_two_chapter_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"links_test_proj",
		"Branching Metro",
		"Chapter 1 - Station",
		3, 3, 4,
		"Choose your escape route."
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Floodgate", 3, 3, 4, "Drain the lock", "ch_2"
	)
	(proj["chapters"] as Array).append(ch2)
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Platform Arrival",
		"beat_ids": [1], "synopsis": "Bella enters the station.", "notes": "", "locked": false
	}
	c1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Rusted Hatch",
		"beat_ids": [12], "synopsis": "Two paths diverge.", "notes": "", "locked": false
	}
	c1["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "0120", "custom_title": "Side Tunnel",
		"beat_ids": [7], "synopsis": "A narrow crawlspace.", "notes": "", "locked": false
	}
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2["a0_r0_c0"] = {
		"beat_uid": "b_4", "seq_code": "0200", "custom_title": "Sluice Gate",
		"beat_ids": [15], "synopsis": "Water rises fast.", "notes": "", "locked": false
	}
	return ProjectSchemaCls.normalize_project(proj)


func _test_schema_link_normalization() -> void:
	var raw: Dictionary = ProjectSchemaCls.create_game_project("norm_links", "Norm Links", "Ch 1")
	var ch0: Dictionary = (raw["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Legacy Linear",
		"beat_ids": [1], "notes": ""
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Messy Links",
		"beat_ids": [4], "notes": "",
		"links": [
			{"target": "  ch_1::b_1  ", "label": "  Go back  ", "condition": "  has_key  "},
			{"to": " b_1 ", "text": " Retry "},
			{"target": "   ", "label": "Dropped empty target"},
			"  ch_1::b_1  "
		]
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(raw)
	var n_ch0: Dictionary = (norm["chapters"] as Array)[0]
	var n_cells: Dictionary = (n_ch0["matrix"] as Dictionary)["cells"]
	var legacy_links: Variant = (n_cells["a0_r0_c0"] as Dictionary).get("links")
	_check(
		legacy_links is Array and (legacy_links as Array).is_empty(),
		"ProjectSchema initializes empty links array on legacy cells without links"
	)
	var messy_links: Array = (n_cells["a0_r0_c1"] as Dictionary).get("links", [])
	_check(
		messy_links.size() == 3
		and str((messy_links[0] as Dictionary).get("target", "")) == "ch_1::b_1"
		and str((messy_links[0] as Dictionary).get("label", "")) == "Go back"
		and str((messy_links[0] as Dictionary).get("condition", "")) == "has_key"
		and str((messy_links[1] as Dictionary).get("target", "")) == "b_1"
		and str((messy_links[1] as Dictionary).get("label", "")) == "Retry"
		and str((messy_links[1] as Dictionary).get("condition", "")) == ""
		and str((messy_links[2] as Dictionary).get("target", "")) == "ch_1::b_1",
		"ProjectSchema normalizes target, label, and condition strings and drops empty targets"
	)


func _test_slot_dialog_and_exporters() -> void:
	var proj: Dictionary = _make_two_chapter_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var cell_b2: Dictionary = c1["a0_r0_c1"]
	cell_b2["links"] = [
		{"target": "b_3", "label": "Hand-edited local", "condition": "stamina > 0"}
	]

	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var dlg: ConfirmationDialog = dlg_gd.new()
	root.add_child(dlg)
	var saved_box: Dictionary = {}
	dlg.connect(&"slot_saved", func(_ck: String, cd: Dictionary) -> void: saved_box["cell"] = cd)

	dlg.call(&"open_for_cell", "a0_r0_c1", cell_b2, "0110", [], ch1, proj)
	var editor: VBoxContainer = dlg.get(&"_links_editor") as VBoxContainer
	_check(editor != null, "BeatSlotDialog creates BeatLinksEditor widget")
	var opts: Array = editor.call(&"get_target_options")
	var has_ch2_target: bool = false
	for opt_var: Variant in opts:
		if opt_var is Dictionary:
			var opt: Dictionary = opt_var
			if str(opt.get("target", "")) == "ch_2::b_4" \
					and str(opt.get("label", "")).contains("Ch 2") \
					and str(opt.get("label", "")).contains("0200") \
					and str(opt.get("label", "")).contains("Sluice Gate"):
				has_ch2_target = true
	_check(
		opts.size() == 4 and has_ch2_target,
		"BeatLinksEditor populates cross-chapter targets with Ch#, SEQ, title, and chapter_id::beat_uid"
	)

	var loaded_links: Array = editor.call(&"get_links")
	_check(
		loaded_links.size() == 1
		and str((loaded_links[0] as Dictionary).get("target", "")) == "ch_1::b_3"
		and str((loaded_links[0] as Dictionary).get("label", "")) == "Hand-edited local"
		and str((loaded_links[0] as Dictionary).get("condition", "")) == "stamina > 0",
		"BeatSlotDialog displays hand-edited links and canonicalizes target to chapter_id::beat_uid"
	)

	editor.call(&"update_link_at", 0, "ch_1::b_3", "Force the hatch", "has_crowbar")
	editor.call(&"add_link", "ch_2::b_4", "Take the service shaft", "has_key")
	editor.call(&"move_link", 1, 0)
	var reordered: Array = editor.call(&"get_links")
	_check(
		reordered.size() == 2
		and str((reordered[0] as Dictionary).get("target", "")) == "ch_2::b_4"
		and str((reordered[1] as Dictionary).get("target", "")) == "ch_1::b_3",
		"BeatLinksEditor supports adding, editing, and reordering link rows"
	)
	editor.call(&"move_link", 1, 0)
	dlg.call(&"_on_confirmed")
	var saved_cell: Dictionary = saved_box.get("cell", {})
	var saved_links: Array = saved_cell.get("links", [])
	_check(
		saved_links.size() == 2
		and str((saved_links[0] as Dictionary).get("target", "")) == "ch_1::b_3"
		and str((saved_links[0] as Dictionary).get("condition", "")) == "has_crowbar"
		and str((saved_links[1] as Dictionary).get("target", "")) == "ch_2::b_4"
		and str((saved_links[1] as Dictionary).get("condition", "")) == "has_key",
		"BeatSlotDialog._on_confirmed saves authored links with labels and conditions"
	)
	c1["a0_r0_c1"] = saved_cell

	# Renumbering SEQ codes must not break chapter_id::beat_uid links.
	(c1["a0_r0_c2"] as Dictionary)["seq_code"] = "0199"
	ScreenplayModelCls.renumber_project_seqs(proj)

	var ink_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_INK, proj, "", "en"
	)
	var yarn_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_YARN, proj, "", "en"
	)
	var twee_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_TWEE, proj, "", "en"
	)
	var articy_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_ARTICY, proj, "", "en"
	)
	var json_out: String = NarrativeExporterCls.export_project(
		NarrativeExporterCls.FMT_JSON, proj, "", "en"
	)
	_check(
		ink_out.contains("* [Force the hatch] -> seq_0120_b_3")
		and ink_out.contains("* [Take the service shaft] -> seq_0200_b_4"),
		"Ink exporter emits authored branching choices after BeatSlotDialog save & SEQ renumber"
	)
	_check(
		yarn_out.contains("-> Force the hatch")
		and yarn_out.contains("<<jump seq_0120_b_3>>")
		and yarn_out.contains("-> Take the service shaft")
		and yarn_out.contains("<<jump seq_0200_b_4>>"),
		"Yarn Spinner exporter emits authored branching options and jumps"
	)
	_check(
		twee_out.contains("[[Force the hatch->seq_0120_b_3]]")
		and twee_out.contains("[[Take the service shaft->seq_0200_b_4]]"),
		"Twine Twee 3 exporter emits authored passage links"
	)
	_check(
		articy_out.contains("\"Label\": \"Force the hatch\"")
		and articy_out.contains("\"Label\": \"Take the service shaft\""),
		"articy:draft exporter emits output pin connections for authored branches"
	)
	var parsed_json: Variant = JSON.parse_string(json_out)
	var json_ok: bool = false
	if parsed_json is Dictionary:
		var j_beats: Array = (parsed_json as Dictionary).get("beats", [])
		if j_beats.size() >= 2:
			var b0_links: Array = (j_beats[0] as Dictionary).get("links", [])
			var b1_links: Array = (j_beats[1] as Dictionary).get("links", [])
			json_ok = (
				b0_links.size() == 1 and bool((b0_links[0] as Dictionary).get("is_implicit", false))
				and b1_links.size() == 2
				and str((b1_links[0] as Dictionary).get("condition", "")) == "has_crowbar"
				and str((b1_links[1] as Dictionary).get("condition", "")) == "has_key"
			)
	_check(
		json_ok,
		"Canonical JSON preserves linear fallback on unlinked beat and conditions on linked beat"
	)

	# Verify removing a link works cleanly.
	dlg.call(&"open_for_cell", "a0_r0_c1", saved_cell, "0110", [], ch1, proj)
	editor.call(&"remove_link_at", 0)
	dlg.call(&"_on_confirmed")
	var after_rm: Array = (saved_box.get("cell", {}) as Dictionary).get("links", [])
	_check(
		after_rm.size() == 1
		and str((after_rm[0] as Dictionary).get("target", "")) == "ch_2::b_4",
		"BeatLinksEditor remove_link_at deletes selected link row and preserves remaining links"
	)

	# Verify dangling target is preserved on open/save without silent data loss.
	var dangling_cell: Dictionary = saved_cell.duplicate(true)
	dangling_cell["links"] = [
		{"target": "ch_9::b_999", "label": "Broken jump", "condition": "is_lost"}
	]
	dlg.call(&"open_for_cell", "a0_r0_c1", dangling_cell, "0110", [], ch1, proj)
	dlg.call(&"_on_confirmed")
	var after_dang: Array = (saved_box.get("cell", {}) as Dictionary).get("links", [])
	_check(
		after_dang.size() == 1
		and str((after_dang[0] as Dictionary).get("target", "")) == "ch_9::b_999"
		and str((after_dang[0] as Dictionary).get("label", "")) == "Broken jump",
		"BeatSlotDialog preserves dangling link targets on open and save"
	)

	root.remove_child(dlg)
	dlg.free()


func _test_beat_bank_round_trip() -> void:
	var proj: Dictionary = _make_two_chapter_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var mat: Dictionary = ch1["matrix"]
	var cells: Dictionary = mat["cells"]
	var bank: Array = ch1["beat_bank"]
	var sample_links: Array[Dictionary] = [
		{"target": "ch_1::b_3", "label": "Left", "condition": "flag_a"},
		{"target": "ch_2::b_4", "label": "Right", "condition": "flag_b"}
	]
	(cells["a0_r0_c1"] as Dictionary)["links"] = sample_links.duplicate(true)

	# Path 1: BeatMatrixOps.move_cells_to_bank -> BeatSlotDialog.place_bank_card_on_cell.
	var moved: int = BeatMatrixOpsCls.move_cells_to_bank(
		mat, bank, ["a0_r0_c1"] as Array[String], func() -> String: return "bk_1"
	)
	_check(
		moved == 1 and bank.size() == 1
		and ((bank[0] as Dictionary).get("links", []) as Array).size() == 2,
		"BeatMatrixOps.build_bank_card_from_cell preserves links when moving to Beat Bank"
	)
	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var placed: bool = bool(dlg_gd.call(
		&"place_bank_card_on_cell", proj, ch1, cells, bank, 0, "a1_r0_c0", "bk_disp"
	))
	var restored_links: Array = (cells.get("a1_r0_c0", {}) as Dictionary).get("links", [])
	_check(
		placed and restored_links.size() == 2
		and str((restored_links[0] as Dictionary).get("target", "")) == "ch_1::b_3"
		and str((restored_links[1] as Dictionary).get("condition", "")) == "flag_b",
		"BeatSlotDialog.place_bank_card_on_cell restores links intact onto matrix slot"
	)

	# Path 2: BeatSlotDialog.return_cell_to_bank preserves links.
	var ret_ok: bool = bool(dlg_gd.call(
		&"return_cell_to_bank", cells, bank, "a1_r0_c0", "bk_ret"
	))
	var ret_card: Dictionary = bank[bank.size() - 1] if not bank.is_empty() else {}
	var ret_links: Array = ret_card.get("links", [])
	_check(
		ret_ok and ret_links.size() == 2
		and str((ret_links[1] as Dictionary).get("target", "")) == "ch_2::b_4",
		"BeatSlotDialog.return_cell_to_bank preserves links on returned bank card"
	)


func _test_matrix_cell_branch_badge() -> void:
	var cell_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	var cell_w: PanelContainer = cell_gd.new()
	root.add_child(cell_w)
	cell_w.call(&"setup", 0, 0, 0, {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Branch Point",
		"beat_ids": [12], "synopsis": "Choose wisely.",
		"links": [
			{"target": "ch_1::b_3", "label": "A", "condition": ""},
			{"target": "ch_2::b_4", "label": "B", "condition": ""}
		]
	})
	var badge: Label = cell_w.get(&"_links_badge_label") as Label
	_check(
		badge != null and badge.visible and badge.text == "↗ 2",
		"BeatMatrixCell displays visible branch badge '↗ 2' when cell has 2 explicit links"
	)

	cell_w.call(&"setup", 0, 0, 1, {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Linear Beat",
		"beat_ids": [1], "synopsis": "No explicit links.", "links": []
	})
	_check(
		badge != null and not badge.visible,
		"BeatMatrixCell hides branch badge on linear cells with no explicit links"
	)

	cell_w.call(&"setup", 0, 0, 2, {})
	_check(
		badge != null and not badge.visible,
		"BeatMatrixCell hides branch badge on empty cells"
	)

	root.remove_child(cell_w)
	cell_w.free()


func _test_dangling_link_validation() -> void:
	var proj: Dictionary = _make_two_chapter_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var ch2: Dictionary = (proj["chapters"] as Array)[1]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	(c1["a0_r0_c1"] as Dictionary)["links"] = [
		{"target": "ch_1::b_3", "label": "Local", "condition": ""},
		{"target": "ch_2::b_4", "label": "Cross-chapter", "condition": ""}
	]

	var res_ok: Dictionary = ScreenplayModelCls.validate_project_screenplay(proj, "ch_1")
	_check(
		bool(res_ok.get("valid", false))
		and (res_ok.get("dangling_links", []) as Array).is_empty(),
		"validate_project_screenplay accepts valid local and cross-chapter links under chapter filter"
	)

	# Delete the cross-chapter target beat and re-validate.
	c2.erase("a0_r0_c0")
	var res_bad: Dictionary = ScreenplayModelCls.validate_project_screenplay(proj)
	var dangling: Array = res_bad.get("dangling_links", [])
	_check(
		not bool(res_bad.get("valid", true))
		and dangling.size() == 1
		and str((dangling[0] as Dictionary).get("code", "")) == "dangling_link"
		and str((dangling[0] as Dictionary).get("target", "")) == "ch_2::b_4"
		and str((dangling[0] as Dictionary).get("beat_uid", "")) == "b_2",
		"validate_project_screenplay flags dangling_link when target beat is deleted"
	)


func _test_localization_keys() -> void:
	var keys: Array[String] = [
		"outgoing_links_hdr_fmt", "outgoing_links_add_btn", "outgoing_links_filter_ph",
		"outgoing_links_label_ph", "outgoing_links_cond_ph", "outgoing_links_empty_hint",
		"outgoing_links_missing_fmt", "outgoing_links_badge_tip_fmt"
	]
	var all_ok: bool = true
	for k: String in keys:
		var entry: Dictionary = LocV2Cls.STRINGS_V2.get(k, {})
		var en_s: String = str(entry.get("en", ""))
		var ru_s: String = str(entry.get("ru", ""))
		if en_s.is_empty() or ru_s.is_empty() or en_s == ru_s:
			all_ok = false
	_check(all_ok, "LocV2 provides distinct EN and RU strings for all outgoing links UI keys")
