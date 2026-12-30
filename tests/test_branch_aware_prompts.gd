## Headless unit tests for link preservation, branch-aware AI prompts, and validators.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const StructuralValidatorCls = preload("res://scripts/data/structural_validator.gd")
const RepairPromptBuilderCls = preload("res://scripts/ai/repair_prompt_builder.gd")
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
	print("=== Branch-Aware Links, Prompts & Validators Test Suite ===")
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
	_test_collect_sequence_and_badge()
	_test_prompt_builder_beats_block()
	_test_draft_context_branching_and_linear_fallback()
	_test_screenplay_prompt_branch_context_and_capping()
	_test_structural_validator_branches()
	_test_dangling_link_validation()
	_test_localization_keys()


func _make_branching_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"branch_ai_test",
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
		"beat_ids": [1], "synopsis": "Bella enters the station.",
		"notes": "INT. PLATFORM - NIGHT\nBella checks the rusted panel.",
		"locked": false,
		"links": [
			{"target": "ch_1::b_3", "label": "Crawl through the vent", "condition": "has_key"}
		]
	}
	c1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Unrelated Patrol",
		"beat_ids": [12], "synopsis": "Guards sweep the upper concourse.",
		"notes": "INT. CONCOURSE - NIGHT\nGuards march past.", "locked": false
	}
	c1["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "0120", "custom_title": "Junction Valve",
		"beat_ids": [15], "synopsis": "Two escape routes diverge.",
		"notes": "INT. JUNCTION - NIGHT\nWater hisses from the valve.",
		"locked": false,
		"links": [
			{"target": "ch_1::b_4", "label": "Force the hatch", "condition": "has_crowbar"},
			{"target": "ch_2::b_5", "label": "Take the service shaft", "condition": "has_key"}
		]
	}
	c1["a1_r0_c0"] = {
		"beat_uid": "b_4", "seq_code": "0130", "custom_title": "Side Tunnel",
		"beat_ids": [31], "synopsis": "Narrow crawlspace behind the hatch.",
		"notes": "INT. SIDE TUNNEL - NIGHT\nBella pries the grate.", "locked": false
	}
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2["a0_r0_c0"] = {
		"beat_uid": "b_5", "seq_code": "0200", "custom_title": "Sluice Gate",
		"beat_ids": [7], "synopsis": "Water rises fast inside the shaft.",
		"notes": "INT. SLUICE GATE - NIGHT\nThe turbine roars.", "locked": false
	}
	return ProjectSchemaCls.normalize_project(proj)


func _resolve_prompt_builder() -> GDScript:
	var ai_node: Node = root.get_node_or_null("AIBackend")
	if ai_node == null:
		return null
	var ai_script_v: Variant = ai_node.get_script()
	if ai_script_v is GDScript:
		var pb_v: Variant = (ai_script_v as GDScript).get_script_constant_map().get("PromptBuilder")
		if pb_v is GDScript:
			return pb_v as GDScript
	return null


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
		and str((messy_links[1] as Dictionary).get("label", "")) == "Retry",
		"ProjectSchema normalizes target, label, and condition strings and drops empty targets"
	)


func _test_slot_dialog_and_exporters() -> void:
	var proj: Dictionary = _make_branching_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var cell_b3: Dictionary = c1["a0_r0_c2"]

	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var dlg: ConfirmationDialog = dlg_gd.new()
	root.add_child(dlg)
	var saved_box: Dictionary = {}
	dlg.connect(&"slot_saved", func(_ck: String, cd: Dictionary) -> void: saved_box["cell"] = cd)

	dlg.call(&"open_for_cell", "a0_r0_c2", cell_b3, "0120", [], ch1, proj)
	var editor: VBoxContainer = dlg.get(&"_links_editor") as VBoxContainer
	_check(editor != null, "BeatSlotDialog creates BeatLinksEditor widget")
	var loaded_links: Array = editor.call(&"get_links")
	_check(
		loaded_links.size() == 2
		and str((loaded_links[0] as Dictionary).get("target", "")) == "ch_1::b_4"
		and str((loaded_links[1] as Dictionary).get("target", "")) == "ch_2::b_5",
		"BeatSlotDialog loads existing outgoing links without data loss"
	)

	dlg.call(&"_on_confirmed")
	var saved_cell: Dictionary = saved_box.get("cell", {})
	var saved_links: Array = saved_cell.get("links", [])
	_check(
		saved_links.size() == 2
		and str((saved_links[0] as Dictionary).get("label", "")) == "Force the hatch"
		and str((saved_links[0] as Dictionary).get("condition", "")) == "has_crowbar"
		and str((saved_links[1] as Dictionary).get("label", "")) == "Take the service shaft"
		and str((saved_links[1] as Dictionary).get("condition", "")) == "has_key",
		"BeatSlotDialog._on_confirmed preserves all links on save"
	)

	c1["a0_r0_c2"] = saved_cell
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
	_check(
		ink_out.contains("* [Force the hatch] -> beat_b_4")
		and ink_out.contains("* [Take the service shaft] -> beat_b_5")
		and yarn_out.contains("-> Force the hatch")
		and twee_out.contains("[[Force the hatch->beat_b_4]]")
		and articy_out.contains("\"Label\": \"Take the service shaft\""),
		"Ink, Yarn, Twee, and articy exporters emit preserved branches after BeatSlotDialog save"
	)

	var articy_parsed: Variant = JSON.parse_string(articy_out)
	var cond_ok: bool = false
	if articy_parsed is Dictionary:
		var adoc: Dictionary = articy_parsed
		var pkgs: Array = adoc.get("Packages", [])
		var models: Array = (pkgs[0] as Dictionary).get("Models", []) if not pkgs.is_empty() else []
		var dlg_in_by_uid: Dictionary = {}
		var dlg_id_by_uid: Dictionary = {}
		var conds: Array[Dictionary] = []
		for m_var: Variant in models:
			if not (m_var is Dictionary):
				continue
			var m: Dictionary = m_var
			var mtype: String = str(m.get("Type", ""))
			var mprops: Dictionary = m.get("Properties", {})
			if mtype == "Dialogue":
				var ext_id: String = str(mprops.get("ExternalId", ""))
				dlg_id_by_uid[ext_id] = str(mprops.get("Id", ""))
				var in_pins: Array = mprops.get("InputPins", [])
				if not in_pins.is_empty() and in_pins[0] is Dictionary:
					dlg_in_by_uid[ext_id] = str((in_pins[0] as Dictionary).get("Id", ""))
			elif mtype == "Condition":
				conds.append(m)
		var saw_crowbar: bool = false
		var saw_key_b5: bool = false
		for c: Dictionary in conds:
			var cp: Dictionary = c.get("Properties", {})
			var expr: String = str(cp.get("Expression", ""))
			var out_pins: Array = cp.get("OutputPins", [])
			if out_pins.size() < 2 or not (out_pins[0] is Dictionary):
				continue
			var tconns: Array = (out_pins[0] as Dictionary).get("Connections", [])
			if tconns.size() != 1 or not (tconns[0] is Dictionary):
				continue
			var tc: Dictionary = tconns[0]
			var tgt: String = str(tc.get("Target", ""))
			var tpin: String = str(tc.get("TargetPin", ""))
			if expr == "has_crowbar" and tgt == str(dlg_id_by_uid.get("b_4", "")) \
					and tpin == str(dlg_in_by_uid.get("b_4", "")):
				saw_crowbar = true
			if expr == "has_key" and tgt == str(dlg_id_by_uid.get("b_5", "")) \
					and tpin == str(dlg_in_by_uid.get("b_5", "")):
				saw_key_b5 = true
		cond_ok = conds.size() == 3 and saw_crowbar and saw_key_b5
	_check(
		cond_ok,
		"articy exporter routes conditional links through Condition nodes with Expression and true pin"
	)

	root.remove_child(dlg)
	dlg.free()


func _test_beat_bank_round_trip() -> void:
	var proj: Dictionary = _make_branching_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var mat: Dictionary = ch1["matrix"]
	var cells: Dictionary = mat["cells"]
	var bank: Array = ch1["beat_bank"]

	var moved: int = BeatMatrixOpsCls.move_cells_to_bank(
		mat, bank, ["a0_r0_c2"] as Array[String], func() -> String: return "bk_1"
	)
	_check(
		moved == 1 and bank.size() == 1
		and ((bank[0] as Dictionary).get("links", []) as Array).size() == 2,
		"BeatMatrixOps.build_bank_card_from_cell preserves links when moving to Beat Bank"
	)

	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var placed: bool = bool(dlg_gd.call(
		&"place_bank_card_on_cell", proj, ch1, cells, bank, 0, "a1_r0_c1", "bk_disp"
	))
	var restored_links: Array = (cells.get("a1_r0_c1", {}) as Dictionary).get("links", [])
	_check(
		placed and restored_links.size() == 2
		and str((restored_links[0] as Dictionary).get("target", "")) == "ch_1::b_4"
		and str((restored_links[1] as Dictionary).get("condition", "")) == "has_key",
		"BeatSlotDialog.place_bank_card_on_cell restores links intact onto matrix slot"
	)

	var ret_ok: bool = bool(dlg_gd.call(
		&"return_cell_to_bank", cells, bank, "a1_r0_c1", "bk_ret"
	))
	var ret_card: Dictionary = bank[bank.size() - 1] if not bank.is_empty() else {}
	var ret_links: Array = ret_card.get("links", [])
	_check(
		ret_ok and ret_links.size() == 2
		and str((ret_links[1] as Dictionary).get("target", "")) == "ch_2::b_5",
		"BeatSlotDialog.return_cell_to_bank preserves links on returned bank card"
	)


func _test_collect_sequence_and_badge() -> void:
	var proj: Dictionary = _make_branching_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var mat: Dictionary = ch1["matrix"]
	var cell_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	var seq_var: Variant = cell_gd.call(&"collect_sequence", mat)
	var seq: Array = seq_var if seq_var is Array else []
	_check(seq.size() == 4, "BeatMatrixCell.collect_sequence collects all 4 filled beats")
	var b3_links: Array = (seq[2] as Dictionary).get("links", []) if seq.size() >= 3 else []
	var b2_links: Array = (seq[1] as Dictionary).get("links", []) if seq.size() >= 2 else []
	_check(
		b3_links.size() == 2
		and str((b3_links[0] as Dictionary).get("label", "")) == "Force the hatch"
		and str((b3_links[1] as Dictionary).get("target", "")) == "ch_2::b_5"
		and b2_links.is_empty(),
		"BeatMatrixCell.collect_sequence copies normalized links onto every returned beat dict"
	)

	var cell_w: PanelContainer = cell_gd.new()
	root.add_child(cell_w)
	cell_w.call(&"setup", 0, 0, 2, (mat["cells"] as Dictionary)["a0_r0_c2"])
	var badge: Label = cell_w.get(&"_links_badge_label") as Label
	_check(
		badge != null and badge.visible and badge.text == "↗ 2",
		"BeatMatrixCell displays '↗ 2' badge on linked beat cell"
	)
	cell_w.call(&"setup", 0, 0, 1, (mat["cells"] as Dictionary)["a0_r0_c1"])
	_check(
		not badge.visible,
		"BeatMatrixCell hides branching badge on linear beat cell"
	)
	root.remove_child(cell_w)
	cell_w.free()


func _test_prompt_builder_beats_block() -> void:
	var pb_script: GDScript = _resolve_prompt_builder()
	_check(pb_script != null, "AIBackend.PromptBuilder resolved for branch prompt checks")
	if pb_script == null:
		return

	var proj: Dictionary = _make_branching_project()
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var cell_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	var seq_v: Variant = cell_gd.call(&"collect_sequence", ch1["matrix"])
	var seq_typed: Array[Dictionary] = []
	for item_v: Variant in (seq_v as Array):
		if item_v is Dictionary:
			seq_typed.append(item_v as Dictionary)

	var block: String = str(pb_script.call(&"_format_beats_block", seq_typed, "en", false))
	var expected_b1: String = (
		"-> Branch: \"Crawl through the vent\" [if has_key] => SEQ. 0120 (Junction Valve)"
	)
	_check(
		block.contains("-> Branch: \"Force the hatch\" [if has_crowbar] => SEQ. 0130 (Side Tunnel)")
		and block.contains("-> Branch: \"Take the service shaft\" [if has_key] => ch_2::b_5")
		and block.contains(expected_b1),
		"PromptBuilder._format_beats_block renders outgoing branch labels, conditions, and targets"
	)

	var empty_mods: Array[String] = []
	var full_p: Dictionary = pb_script.call(
		&"assemble_full_prompt", seq_typed, {"chapter_title": "Ch 1"}, "none", "", empty_mods, "en"
	) as Dictionary
	var full_user: String = str(full_p.get("user", ""))
	_check(
		full_user.contains("Honor every explicit outgoing branch choice")
		and full_user.contains("Force the hatch"),
		"PromptBuilder.assemble_full_prompt includes branch directive and edges for branching"
	)

	var linear_beats: Array[Dictionary] = [
		{"act": 0, "beat_uid": "l1", "seq_code": "0100", "custom_title": "Open", "beat_ids": [1]},
		{"act": 0, "beat_uid": "l2", "seq_code": "0110", "custom_title": "Close", "beat_ids": [15]}
	]
	var lin_p: Dictionary = pb_script.call(
		&"assemble_full_prompt",
		linear_beats, {"chapter_title": "Ch 1"}, "none", "", empty_mods, "en"
	) as Dictionary
	var lin_user: String = str(lin_p.get("user", ""))
	_check(
		not lin_user.contains("-> Branch")
		and not lin_user.contains("Honor every explicit outgoing branch choice"),
		"PromptBuilder leaves linear chapter prompts unchanged when no explicit links exist"
	)


func _test_draft_context_branching_and_linear_fallback() -> void:
	var proj: Dictionary = _make_branching_project()
	var ch1_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	_check(ch1_beats.size() == 4, "Collected 4 beats in branching Chapter 1")
	if ch1_beats.size() < 4:
		return

	# Beat b_3 (index 2, SEQ 0120): linear predecessor would be b_2 (0110),
	# but explicit incoming link comes from b_1 (0100) with label/condition,
	# and explicit outgoing links go to b_4 (0130) and cross-chapter ch_2::b_5 (0200).
	var ctx_b3: Dictionary = ScreenplayModelCls.build_chapter_draft_context(proj, ch1_beats[2])
	var inc_b3: Array = ctx_b3.get("incoming_beats", [])
	var out_b3: Array = ctx_b3.get("outgoing_beats", [])
	var prev_b3: Dictionary = ctx_b3.get("prev_beat", {})
	var next_b3: Dictionary = ctx_b3.get("next_beat", {})
	_check(
		inc_b3.size() == 1
		and str((inc_b3[0] as Dictionary).get("seq_code", "")) == "0100"
		and str((inc_b3[0] as Dictionary).get("link_label", "")) == "Crawl through the vent"
		and str((inc_b3[0] as Dictionary).get("link_condition", "")) == "has_key"
		and str(prev_b3.get("seq_code", "")) == "0100",
		"build_chapter_draft_context resolves explicit incoming predecessor instead of linear neighbor"
	)
	_check(
		out_b3.size() == 2
		and str((out_b3[0] as Dictionary).get("seq_code", "")) == "0130"
		and str((out_b3[0] as Dictionary).get("link_label", "")) == "Force the hatch"
		and str((out_b3[1] as Dictionary).get("seq_code", "")) == "0200"
		and str((out_b3[1] as Dictionary).get("chapter_id", "")) == "ch_2"
		and str(next_b3.get("seq_code", "")) == "0130",
		"build_chapter_draft_context resolves local and cross-chapter outgoing branch targets"
	)

	# Cross-chapter incoming link: ch_2::b_5 should see ch_1::b_3 as incoming predecessor.
	var ch2_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_2")
	var ctx_b5: Dictionary = ScreenplayModelCls.build_chapter_draft_context(proj, ch2_beats[0])
	var inc_b5: Array = ctx_b5.get("incoming_beats", [])
	_check(
		inc_b5.size() == 1
		and str((inc_b5[0] as Dictionary).get("chapter_id", "")) == "ch_1"
		and str((inc_b5[0] as Dictionary).get("seq_code", "")) == "0120"
		and str((inc_b5[0] as Dictionary).get("link_label", "")) == "Take the service shaft",
		"build_chapter_draft_context resolves cross-chapter incoming branch predecessor"
	)

	# Linear beat b_2 (SEQ 0110) has no explicit incoming or outgoing links -> linear fallback.
	var ctx_b2: Dictionary = ScreenplayModelCls.build_chapter_draft_context(proj, ch1_beats[1])
	_check(
		(ctx_b2.get("incoming_beats", []) as Array).is_empty()
		and (ctx_b2.get("outgoing_beats", []) as Array).is_empty()
		and str((ctx_b2.get("prev_beat", {}) as Dictionary).get("seq_code", "")) == "0100"
		and str((ctx_b2.get("next_beat", {}) as Dictionary).get("seq_code", "")) == "0120",
		"build_chapter_draft_context falls back to linear prev/next neighbors when no links exist"
	)


func _test_screenplay_prompt_branch_context_and_capping() -> void:
	var pb_script: GDScript = _resolve_prompt_builder()
	if pb_script == null:
		return
	var proj: Dictionary = _make_branching_project()
	var ch1_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	var ctx_b3: Dictionary = ScreenplayModelCls.build_chapter_draft_context(proj, ch1_beats[2])
	var prompt_b3: Dictionary = pb_script.call(
		&"build_screenplay_beat_prompt",
		ch1_beats[2], "Chapter 1 - Station", proj["bible"], "", "en", {}, "none", false, ctx_b3
	) as Dictionary
	var usr_b3: String = str(prompt_b3.get("user", ""))
	_check(
		usr_b3.contains("INCOMING BRANCH PREDECESSORS")
		and usr_b3.contains("Crawl through the vent")
		and usr_b3.contains("Platform Arrival")
		and not usr_b3.contains("Unrelated Patrol")
		and usr_b3.contains("OUTGOING BRANCH TARGETS")
		and usr_b3.contains("Force the hatch")
		and usr_b3.contains("Side Tunnel")
		and usr_b3.contains("Take the service shaft")
		and usr_b3.contains("Sluice Gate"),
		"build_screenplay_beat_prompt uses explicit branches and excludes linear decoy"
	)

	# Verify capping when many outgoing branches have long excerpts.
	var big_out: Array[Dictionary] = []
	for i: int in range(6):
		big_out.append({
			"seq_code": "030%d" % i,
			"custom_title": "Branch Target %d" % i,
			"beat_ids": [1],
			"link_label": "Option %d" % i,
			"link_condition": "flag_%d" % i,
			"excerpt": "Z".repeat(900)
		})
	var capped_text: String = str(pb_script.call(&"_format_branch_neighbors", big_out, "en", false))
	_check(
		capped_text.length() <= 1400
		and capped_text.contains("Branch Target 0")
		and not capped_text.contains("Branch Target 5")
		and not capped_text.contains("Z".repeat(400)),
		"PromptBuilder._format_branch_neighbors caps neighbor count and excerpt size for Ollama budget"
	)


func _test_structural_validator_branches() -> void:
	var planned: Array[Dictionary] = [
		{
			"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [1],
			"links": [
				{"target": "ch_1::b_2", "label": "Force the hatch", "condition": "has_crowbar"},
				{"target": "ch_1::b_3", "label": "Take the service shaft", "condition": "has_key"}
			]
		},
		{"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [15], "links": []},
		{"beat_uid": "b_3", "seq_code": "0120", "beat_ids": [31], "links": []}
	]

	var missing_branch_text: String = (
		"Beat #1 opens at the valve. BUT the lock jams so the player tries to Force the hatch "
		+ "into Beat #15. THEREFORE they backtrack through Beat #31."
	)
	var rep_gap: Dictionary = StructuralValidatorCls.validate_treatment(
		missing_branch_text, planned, "none", "en"
	)
	var m_gap: Dictionary = rep_gap.get("metrics", {})
	var unaddr: Array = m_gap.get("unaddressed_branch_labels", [])
	var addr: Array = m_gap.get("addressed_branch_labels", [])
	var has_unaddr_issue: bool = false
	for iss_v: Variant in (rep_gap.get("issues", []) as Array):
		if iss_v is Dictionary:
			if str((iss_v as Dictionary).get("code", "")) == "unaddressed_branches":
				has_unaddr_issue = true
	_check(
		not bool(rep_gap.get("valid", true))
		and has_unaddr_issue
		and int(m_gap.get("explicit_branch_count", 0)) == 2
		and int(m_gap.get("expected_transitions", 0)) == 3
		and addr.size() == 1 and addr.has("Force the hatch")
		and unaddr.size() == 1 and unaddr.has("Take the service shaft"),
		"StructuralValidator flags unaddressed branch choice labels and counts explicit transitions"
	)

	var complete_branch_text: String = (
		"Beat #1 opens at the valve. BUT the lock jams: the player can Force the hatch "
		+ "into Beat #15 or Take the service shaft. THEREFORE either route converges at Beat #31."
	)
	var rep_ok: Dictionary = StructuralValidatorCls.validate_treatment(
		complete_branch_text, planned, "none", "en"
	)
	var m_ok: Dictionary = rep_ok.get("metrics", {})
	_check(
		bool(rep_ok.get("valid", false))
		and (m_ok.get("unaddressed_branch_labels", []) as Array).is_empty()
		and (m_ok.get("addressed_branch_labels", []) as Array).size() == 2,
		"StructuralValidator passes when all authored branch choice labels are addressed"
	)

	var fountain_gap: String = (
		"INT. VALVE ROOM - NIGHT\n\n"
		+ "The iron lock jams. Mara grips the crowbar to Force the hatch.\n"
	)
	var rep_f_gap: Dictionary = StructuralValidatorCls.validate_fountain(
		fountain_gap, {"beat": planned[0]}
	)
	var f_unaddr: Array = rep_f_gap.get("unaddressed_branch_labels", [])
	var f_addr: Array = rep_f_gap.get("addressed_branch_labels", [])
	var has_f_unaddr_issue: bool = false
	for iss_v: Variant in (rep_f_gap.get("issues", []) as Array):
		if iss_v is Dictionary:
			if str((iss_v as Dictionary).get("code", "")) == "unaddressed_branches":
				has_f_unaddr_issue = true
	_check(
		not bool(rep_f_gap.get("valid", true))
		and has_f_unaddr_issue
		and int(rep_f_gap.get("explicit_branch_count", 0)) == 2
		and f_addr.size() == 1 and f_addr.has("Force the hatch")
		and f_unaddr.size() == 1 and f_unaddr.has("Take the service shaft"),
		"StructuralValidator.validate_fountain flags unaddressed outgoing branch labels"
	)

	var repair_p: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"fountain", fountain_gap, rep_f_gap, {"beat": planned[0]}, "en"
	)
	var repair_user: String = str(repair_p.get("user", ""))
	_check(
		repair_user.contains("Take the service shaft")
		and repair_user.contains("outgoing branch"),
		"RepairPromptBuilder includes missing branch choice labels for unaddressed_branches"
	)

	var fountain_ok: String = (
		"INT. VALVE ROOM - NIGHT\n\n"
		+ "Mara weighs her options: Force the hatch or take the service shaft.\n"
	)
	var rep_f_ok: Dictionary = StructuralValidatorCls.validate_fountain(
		fountain_ok, {"beat": planned[0]}
	)
	_check(
		bool(rep_f_ok.get("valid", false))
		and (rep_f_ok.get("unaddressed_branch_labels", []) as Array).is_empty()
		and (rep_f_ok.get("addressed_branch_labels", []) as Array).size() == 2,
		"StructuralValidator.validate_fountain passes when all outgoing choice labels appear"
	)


func _test_dangling_link_validation() -> void:
	var proj: Dictionary = _make_branching_project()
	var rep_clean: Dictionary = ScreenplayModelCls.validate_project_screenplay(proj)
	_check(
		(rep_clean.get("dangling_links", []) as Array).is_empty(),
		"validate_project_screenplay reports 0 dangling links when all targets exist"
	)

	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	(c1["a0_r0_c2"] as Dictionary)["links"] = [
		{"target": "ch_1::b_4", "label": "Valid", "condition": ""},
		{"target": "ch_9::b_missing", "label": "Broken", "condition": ""}
	]
	var rep_bad: Dictionary = ScreenplayModelCls.validate_project_screenplay(proj)
	var dang: Array = rep_bad.get("dangling_links", [])
	_check(
		not bool(rep_bad.get("valid", true))
		and dang.size() == 1
		and str((dang[0] as Dictionary).get("code", "")) == "dangling_link"
		and str((dang[0] as Dictionary).get("target", "")) == "ch_9::b_missing",
		"validate_project_screenplay reports dangling link target with code 'dangling_link'"
	)


func _test_localization_keys() -> void:
	var keys: Array[String] = [
		"outgoing_links_hdr_fmt",
		"outgoing_links_add_btn",
		"outgoing_links_filter_ph",
		"outgoing_links_label_ph",
		"outgoing_links_cond_ph",
		"outgoing_links_empty_hint",
		"outgoing_links_missing_fmt",
		"outgoing_links_no_targets",
		"outgoing_links_target_fmt",
		"outgoing_links_badge_tip_fmt",
		"val_issue_unaddressed_branches_fmt"
	]
	var all_ok: bool = true
	for k: String in keys:
		var entry: Dictionary = LocV2Cls.STRINGS_V2.get(k, {})
		var en_s: String = str(entry.get("en", "")).strip_edges()
		var ru_s: String = str(entry.get("ru", "")).strip_edges()
		if en_s.is_empty() or ru_s.is_empty() or en_s == ru_s:
			all_ok = false
	_check(all_ok, "LocV2 provides distinct EN and RU strings for all new link & validator keys")

	var ds: Node = root.get_node_or_null("/root/DataStore")
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	var ble_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_links_editor.gd") as GDScript
	var editor: VBoxContainer = ble_gd.new()
	root.add_child(editor)
	var proj: Dictionary = _make_branching_project()
	if ds != null:
		ds.set(&"language", "en")
	editor.call(
		&"setup", proj, "ch_1", "b_3",
		[{"target": "ch_1::b_4", "label": "Force the hatch", "condition": "has_crowbar"}]
	)
	var rows_vbox: VBoxContainer = editor.get(&"_rows_vbox") as VBoxContainer
	var en_opts: Array = editor.call(&"get_target_options")
	var en_lbl: String = (
		str((en_opts[0] as Dictionary).get("label", "")) if not en_opts.is_empty() else ""
	)
	var en_tips_ok: bool = _check_row_tooltips(
		rows_vbox,
		str((LocV2Cls.STRINGS_V2["outgoing_links_up_tip"] as Dictionary)["en"]),
		str((LocV2Cls.STRINGS_V2["outgoing_links_down_tip"] as Dictionary)["en"]),
		str((LocV2Cls.STRINGS_V2["outgoing_links_remove_tip"] as Dictionary)["en"])
	)
	_check(
		en_lbl.begins_with("Ch 1 · ") and en_tips_ok,
		"BeatLinksEditor formats EN target labels with 'Ch %d' and EN row tooltips"
	)

	if ds != null:
		ds.set(&"language", "ru")
	editor.call(&"apply_localization")
	var ru_opts: Array = editor.call(&"get_target_options")
	var ru_lbl: String = (
		str((ru_opts[0] as Dictionary).get("label", "")) if not ru_opts.is_empty() else ""
	)
	var ru_search: String = (
		str((ru_opts[0] as Dictionary).get("search_text", "")) if not ru_opts.is_empty() else ""
	)
	var ru_tips_ok: bool = _check_row_tooltips(
		rows_vbox,
		str((LocV2Cls.STRINGS_V2["outgoing_links_up_tip"] as Dictionary)["ru"]),
		str((LocV2Cls.STRINGS_V2["outgoing_links_down_tip"] as Dictionary)["ru"]),
		str((LocV2Cls.STRINGS_V2["outgoing_links_remove_tip"] as Dictionary)["ru"])
	)
	var serialized: Array = editor.call(&"get_links")
	var clean_keys: bool = (
		serialized.size() == 1
		and not (serialized[0] as Dictionary).has("_row_key")
		and (serialized[0] as Dictionary).size() == 3
	)
	_check(
		ru_lbl.begins_with("Гл. 1 · ") and ru_search.contains("гл. 1") and ru_tips_ok and clean_keys,
		"BeatLinksEditor updates RU target labels, search_text, and tooltips on apply_localization()"
	)

	if ds != null:
		ds.set(&"language", prev_lang)
	root.remove_child(editor)
	editor.free()


func _check_row_tooltips(
	rows_vbox: VBoxContainer, up_tip: String, down_tip: String, rm_tip: String
) -> bool:
	if rows_vbox == null or rows_vbox.get_child_count() == 0:
		return false
	var found_up: bool = false
	var found_down: bool = false
	var found_rm: bool = false
	var stack: Array[Node] = [rows_vbox]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Button:
			var btn: Button = cur
			if btn.text == "↑" and btn.tooltip_text == up_tip:
				found_up = true
			elif btn.text == "↓" and btn.tooltip_text == down_tip:
				found_down = true
			elif btn.text == "✕" and btn.tooltip_text == rm_tip:
				found_rm = true
		for child: Node in cur.get_children():
			stack.append(child)
	return found_up and found_down and found_rm
