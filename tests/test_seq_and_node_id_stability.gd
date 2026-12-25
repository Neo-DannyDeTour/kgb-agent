## Headless test suite verifying immutable exported node_ids, collision-free SEQ allocation,
## chapter-local link resolution, validation diagnostics, and beat_uid_seq normalization.
extends SceneTree

var _passed: int = 0
var _failed: int = 0
var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return false
	_done = true
	_run_all()
	print("=== Result: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % msg)
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _run_all() -> void:
	print("=== SEQ Allocation & Exported Node ID Stability Suite ===")
	_test_node_id_stability_across_all_ops()
	_test_long_chapter_seq_allocation_no_duplicates()
	_test_chapter_local_and_legacy_link_resolution()
	_test_validation_reports_duplicate_seq_and_ambiguous_links()
	_test_normalize_project_scans_and_deduplicates_beat_uids()


func _collect_exported_node_ids(
	proj: Dictionary,
	export_model_cls: GDScript,
	exporter_cls: GDScript
) -> Dictionary:
	var model: Dictionary = export_model_cls.call(&"build", proj, "", "en")
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	var uid_to_nid: Dictionary = {}
	for b_var: Variant in beats:
		if b_var is Dictionary:
			var b: Dictionary = b_var
			uid_to_nid[str(b.get("beat_uid", ""))] = str(b.get("node_id", ""))
	var ink_txt: String = str(exporter_cls.call(&"export_project", "ink", proj, "", "en"))
	var yarn_txt: String = str(exporter_cls.call(&"export_project", "yarn", proj, "", "en"))
	var twee_txt: String = str(exporter_cls.call(&"export_project", "twee", proj, "", "en"))
	var json_txt: String = str(exporter_cls.call(&"export_project", "json", proj, "", "en"))
	var articy_txt: String = str(exporter_cls.call(&"export_project", "articy", proj, "", "en"))
	return {
		"map": uid_to_nid,
		"ink": ink_txt,
		"yarn": yarn_txt,
		"twee": twee_txt,
		"json": json_txt,
		"articy": articy_txt
	}


func _exports_contain_all_node_ids(snap: Dictionary, uids: Array[String]) -> bool:
	var uid_map: Dictionary = snap.get("map", {})
	var ink_txt: String = str(snap.get("ink", ""))
	var yarn_txt: String = str(snap.get("yarn", ""))
	var twee_txt: String = str(snap.get("twee", ""))
	var json_txt: String = str(snap.get("json", ""))
	var articy_txt: String = str(snap.get("articy", ""))
	for uid: String in uids:
		var nid: String = str(uid_map.get(uid, ""))
		if nid != "beat_%s" % uid:
			return false
		if not ink_txt.contains("=== %s ===" % nid):
			return false
		if not yarn_txt.contains("title: %s" % nid):
			return false
		if not twee_txt.contains(":: %s [" % nid):
			return false
		if not json_txt.contains("\"node_id\": \"%s\"" % nid):
			return false
		if not articy_txt.contains("\"TechnicalName\": \"%s\"" % nid):
			return false
	return true


func _test_node_id_stability_across_all_ops() -> void:
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var sp_cls: GDScript = ResourceLoader.load("res://scripts/data/screenplay_model.gd") as GDScript
	var dlg_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var ops_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_ops.gd") as GDScript
	var em_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_export_model.gd"
	) as GDScript
	var exp_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_exporter.gd"
	) as GDScript

	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "stab_1", "Stability Test", "Chapter 1", 2, 3, 2
	)
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1000", "custom_title": "Opening", "beat_ids": [1],
		"notes": "Start.", "links": [{"target": "b_4", "label": "Jump Ch2", "condition": ""}]
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "1010", "custom_title": "Middle", "beat_ids": [2],
		"notes": "Mid."
	}
	cells1["a1_r0_c0"] = {
		"beat_uid": "b_3", "seq_code": "1020", "custom_title": "Climax", "beat_ids": [3],
		"notes": "End."
	}
	var ch2: Dictionary = schema_cls.call(&"create_chapter", 2, "Chapter 2", 2, 3, 2, "", "ch_2")
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_4", "seq_code": "2000", "custom_title": "Ch2 Start", "beat_ids": [4],
		"notes": "Ch2."
	}
	var ch3: Dictionary = schema_cls.call(&"create_chapter", 3, "Chapter 3", 2, 3, 2, "", "ch_3")
	var cells3: Dictionary = (ch3["matrix"] as Dictionary)["cells"]
	cells3["a0_r0_c0"] = {
		"beat_uid": "b_5", "seq_code": "3000", "custom_title": "Ch3 Temp", "beat_ids": [5],
		"notes": "Ch3."
	}
	chs.append(ch2)
	chs.append(ch3)
	proj = schema_cls.call(&"normalize_project", proj)
	chs = proj["chapters"]
	ch1 = chs[0]
	ch2 = chs[1]
	cells1 = (ch1["matrix"] as Dictionary)["cells"]

	var all_uids: Array[String] = ["b_1", "b_2", "b_3", "b_4", "b_5"]
	var surviving_uids: Array[String] = ["b_1", "b_2", "b_3", "b_4"]
	var base_snap: Dictionary = _collect_exported_node_ids(proj, em_cls, exp_cls)
	_check(
		_exports_contain_all_node_ids(base_snap, all_uids),
		"All 5 exporters emit immutable beat_<uid> node_ids before mutations"
	)

	# 1. Swap beats in Chapter 1
	dlg_cls.call(&"swap_or_move_cells", cells1, "a1_r0_c0", "a0_r0_c0", ch1)
	var after_swap: Dictionary = _collect_exported_node_ids(proj, em_cls, exp_cls)
	_check(
		_exports_contain_all_node_ids(after_swap, all_uids)
		and str((cells1["a0_r0_c0"] as Dictionary).get("seq_code", "")) == "1020"
		and str((cells1["a1_r0_c0"] as Dictionary).get("seq_code", "")) == "1000",
		"Swapping beats preserves seq_code values and leaves all 5 exporters' node_ids unchanged"
	)

	# 2. Multi-cell insert in Chapter 1
	var sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	ops_cls.call(&"move_selected_cells_insert", ch1["matrix"], sel, "a1_r0_c0", ch1)
	var after_ins: Dictionary = _collect_exported_node_ids(proj, em_cls, exp_cls)
	_check(
		_exports_contain_all_node_ids(after_ins, all_uids),
		"Multi-cell insert leaves all 5 exporters' node_ids unchanged"
	)

	# 3. Reorder chapters (move ch_2 up)
	proj["active_chapter_id"] = "ch_2"
	dlg_cls.call(&"move_chapter_in_project", proj, -1)
	var after_ch_move: Dictionary = _collect_exported_node_ids(proj, em_cls, exp_cls)
	_check(
		_exports_contain_all_node_ids(after_ch_move, all_uids)
		and str((((ch2["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary)
			.get("seq_code", "")) == "2000",
		"Moving chapters preserves existing seq_codes and leaves all 5 exporters' node_ids unchanged"
	)

	# 4. Delete chapter 3
	proj["active_chapter_id"] = "ch_3"
	dlg_cls.call(&"delete_active_chapter", proj)
	var after_ch_del: Dictionary = _collect_exported_node_ids(proj, em_cls, exp_cls)
	_check(
		_exports_contain_all_node_ids(after_ch_del, surviving_uids),
		"Deleting a chapter leaves surviving beats' exported node_ids unchanged across all 5 exporters"
	)

	# 5. Explicit project-wide renumbering
	sp_cls.call(&"renumber_project_seqs", proj)
	var after_renum: Dictionary = _collect_exported_node_ids(proj, em_cls, exp_cls)
	_check(
		_exports_contain_all_node_ids(after_renum, surviving_uids),
		"Explicit renumber_project_seqs leaves every exported node_id unchanged across all 5 exporters"
	)


func _test_long_chapter_seq_allocation_no_duplicates() -> void:
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var sp_cls: GDScript = ResourceLoader.load("res://scripts/data/screenplay_model.gd") as GDScript
	var em_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_export_model.gd"
	) as GDScript

	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "long_ch", "Long Chapter", "Chapter 1", 3, 3, 6
	)
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	for i: int in range(15):
		var act_i: int = i / 6
		var rem: int = i % 6
		var coord: String = "a%d_r%d_c%d" % [act_i, rem / 3, rem % 3]
		cells1[coord] = {
			"beat_uid": "", "seq_code": "", "custom_title": "Ch1 Beat %d" % (i + 1),
			"beat_ids": [1], "notes": "Beat %d" % (i + 1)
		}
	var ch2: Dictionary = schema_cls.call(&"create_chapter", 2, "Chapter 2", 3, 3, 4, "", "ch_2")
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	for j: int in range(5):
		var coord2: String = "a0_r%d_c%d" % [j / 3, j % 3]
		cells2[coord2] = {
			"beat_uid": "", "seq_code": "", "custom_title": "Ch2 Beat %d" % (j + 1),
			"beat_ids": [2], "notes": "Ch2 Beat %d" % (j + 1)
		}
	chs.append(ch2)

	var norm: Dictionary = schema_cls.call(&"normalize_project", proj)
	var all_beats: Array[Dictionary] = sp_cls.call(&"collect_project_beats", norm, "")
	var seen_seqs: Dictionary = {}
	var dup_count: int = 0
	var ch1_max_seq: int = -1
	var ch2_min_seq: int = 999999
	for b: Dictionary in all_beats:
		var seq: String = str(b.get("seq_code", ""))
		if seen_seqs.has(seq):
			dup_count += 1
		seen_seqs[seq] = true
		var num: int = int(sp_cls.call(&"parse_seq_num", seq))
		if str(b.get("chapter_id", "")) == "ch_1":
			ch1_max_seq = maxi(ch1_max_seq, num)
		elif str(b.get("chapter_id", "")) == "ch_2":
			ch2_min_seq = mini(ch2_min_seq, num)
	_check(
		all_beats.size() == 20 and dup_count == 0 and ch1_max_seq < ch2_min_seq
		and ch1_max_seq == 1140 and ch2_min_seq == 2000,
		"15 beats in Ch1 (1000..1140) + 5 beats in Ch2 (2000..2040) allocate zero duplicate seq_codes"
	)

	# Add explicit link from Ch1 beat 15 to Ch2 beat 1 by seq_code "2000"
	var norm_chs: Array = norm["chapters"]
	var norm_ch1_cells: Dictionary = ((norm_chs[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var norm_ch2_cells: Dictionary = ((norm_chs[1] as Dictionary)["matrix"] as Dictionary)["cells"]
	var ch2_first_uid: String = str((norm_ch2_cells["a0_r0_c0"] as Dictionary).get("beat_uid", ""))
	(norm_ch1_cells["a2_r0_c2"] as Dictionary)["links"] = [
		{"target": "2000", "label": "Proceed to Ch2", "condition": ""}
	]
	var model: Dictionary = em_cls.call(&"build", norm, "", "en")
	var model_beats: Array = model.get("beats", [])
	var b15: Dictionary = model_beats[14] as Dictionary
	var b15_links: Array = b15.get("links", [])
	_check(
		b15_links.size() == 1
		and str((b15_links[0] as Dictionary).get("target_beat_uid", "")) == ch2_first_uid
		and str((b15_links[0] as Dictionary).get("target_node_id", "")) == "beat_%s" % ch2_first_uid,
		"Explicit link from Ch1 beat 15 to Ch2 seq_code 2000 resolves to exact Ch2 beat 1"
	)


func _test_chapter_local_and_legacy_link_resolution() -> void:
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var sp_cls: GDScript = ResourceLoader.load("res://scripts/data/screenplay_model.gd") as GDScript
	var em_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_export_model.gd"
	) as GDScript

	# Simulate a legacy project where Ch1 overflowed into "0200" colliding with Ch2's "0200".
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "legacy_col", "Legacy Collision", "Chapter 1", 2, 3, 2
	)
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0200", "custom_title": "Ch1 Overflow", "beat_ids": [1],
		"notes": "Ch1 overflow beat."
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0210", "custom_title": "Ch1 Legacy Linker", "beat_ids": [2],
		"notes": "Links via legacy alias.",
		"links": [{"target": "seq_0200_b_3", "label": "Legacy alias to Ch2", "condition": ""}]
	}
	var ch2: Dictionary = schema_cls.call(&"create_chapter", 2, "Chapter 2", 2, 3, 2, "", "ch_2")
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_3", "seq_code": "0200", "custom_title": "Ch2 Target", "beat_ids": [3],
		"notes": "Intended Ch2 beat."
	}
	cells2["a0_r0_c1"] = {
		"beat_uid": "b_4", "seq_code": "0215", "custom_title": "Ch2 Local Linker", "beat_ids": [4],
		"notes": "Links to local 0200.",
		"links": [{"target": "0200", "label": "Back to Ch2 start", "condition": ""}]
	}
	chs.append(ch2)

	# Verify NarrativeExportModel resolves Ch2's "0200" to b_3 (NOT b_1) and legacy alias to b_3
	var model: Dictionary = em_cls.call(&"build", proj, "", "en")
	var m_beats: Array = model.get("beats", [])
	var b2_links: Array = (m_beats[1] as Dictionary).get("links", [])
	var b4_links: Array = (m_beats[3] as Dictionary).get("links", [])
	_check(
		b4_links.size() == 1
		and str((b4_links[0] as Dictionary).get("target_beat_uid", "")) == "b_3",
		"NarrativeExportModel resolves chapter-local seq_code '0200' to Ch2 b_3, not Ch1 b_1"
	)
	_check(
		b2_links.size() == 1
		and str((b2_links[0] as Dictionary).get("target_beat_uid", "")) == "b_3",
		"NarrativeExportModel accepts legacy 'seq_0200_b_3' alias for existing cell links"
	)

	# Verify ScreenplayModel lookup matches the exact same chapter-local and legacy semantics
	var all_beats: Array[Dictionary] = sp_cls.call(&"collect_project_beats", proj, "")
	var lookup: Dictionary = sp_cls.call(&"_build_beat_link_target_lookup", all_beats)
	var ch2_resolved: Dictionary = sp_cls.call(
		&"_lookup_beat_by_link_target", "0200", "ch_2", lookup
	)
	var legacy_resolved: Dictionary = sp_cls.call(
		&"_lookup_beat_by_link_target", "seq_0200_b_3", "ch_1", lookup
	)
	_check(
		str(ch2_resolved.get("beat_uid", "")) == "b_3"
		and str(legacy_resolved.get("beat_uid", "")) == "b_3",
		"ScreenplayModel link lookup resolves chapter-local seq_code and legacy node alias to b_3"
	)


func _test_validation_reports_duplicate_seq_and_ambiguous_links() -> void:
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var sp_cls: GDScript = ResourceLoader.load("res://scripts/data/screenplay_model.gd") as GDScript

	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "val_amb", "Ambiguous Test", "Chapter 1", 2, 3, 2
	)
	var chs: Array = proj["chapters"]
	var cells1: Dictionary = ((chs[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0200", "custom_title": "Ch1", "beat_ids": [1], "notes": ""
	}
	var ch2: Dictionary = schema_cls.call(&"create_chapter", 2, "Chapter 2", 2, 3, 2, "", "ch_2")
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_2", "seq_code": "0200", "custom_title": "Ch2", "beat_ids": [2], "notes": ""
	}
	var ch3: Dictionary = schema_cls.call(&"create_chapter", 3, "Chapter 3", 2, 3, 2, "", "ch_3")
	var cells3: Dictionary = (ch3["matrix"] as Dictionary)["cells"]
	cells3["a0_r0_c0"] = {
		"beat_uid": "b_3", "seq_code": "3000", "custom_title": "Ch3", "beat_ids": [3], "notes": "",
		"links": [{"target": "0200", "label": "Ambiguous jump", "condition": ""}]
	}
	chs.append(ch2)
	chs.append(ch3)

	var rep: Dictionary = sp_cls.call(&"validate_project_screenplay", proj)
	var dup_seqs: Array = rep.get("duplicate_seq_codes", [])
	var amb_links: Array = rep.get("ambiguous_links", [])
	_check(
		not bool(rep.get("valid", true))
		and dup_seqs.size() == 1
		and str((dup_seqs[0] as Dictionary).get("code", "")) == "duplicate_seq_code",
		"validate_project_screenplay reports duplicate cross-chapter seq_code collisions"
	)
	_check(
		amb_links.size() == 1
		and str((amb_links[0] as Dictionary).get("code", "")) == "ambiguous_seq_link"
		and str((amb_links[0] as Dictionary).get("target", "")) == "0200",
		"validate_project_screenplay reports ambiguous seq_code link targets instead of silent routing"
	)


func _test_normalize_project_scans_and_deduplicates_beat_uids() -> void:
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "uid_scan", "UID Scan Test", "Chapter 1", 3, 4, 4
	)
	proj["beat_uid_seq"] = 1
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var beat_scripts: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	for i: int in range(1, 11):
		var coord: String = "a0_r%d_c%d" % [(i - 1) / 4, (i - 1) % 4]
		var buid: String = "b_%d" % i
		cells1[coord] = {
			"beat_uid": buid, "seq_code": "%04d" % (1000 + (i - 1) * 10),
			"custom_title": "Beat %d" % i, "beat_ids": [1], "notes": "Body %d" % i
		}
		beat_scripts["ch_1::%s" % buid] = "Original script %d" % i
	# Add a duplicate beat_uid collision in beat_bank and a higher b_25 in beat_bank
	var bank1: Array = ch1["beat_bank"]
	bank1.append({
		"uid": "bk_1", "beat_uid": "b_1", "seq_code": "1500",
		"custom_title": "Colliding Bank Card", "beat_ids": [2], "notes": ""
	})
	bank1.append({
		"uid": "bk_2", "beat_uid": "b_25", "seq_code": "1510",
		"custom_title": "High UID Bank Card", "beat_ids": [3], "notes": ""
	})
	# Add an unnumbered/no-UID cell to verify newly allocated UID is >= 26
	cells1["a1_r0_c0"] = {
		"beat_uid": "", "seq_code": "", "custom_title": "New Beat", "beat_ids": [4],
		"notes": "Fresh beat."
	}

	var norm: Dictionary = schema_cls.call(&"normalize_project", proj)
	var norm_seq: int = int(norm.get("beat_uid_seq", 0))
	var norm_ch1: Dictionary = (norm["chapters"] as Array)[0]
	var norm_cells: Dictionary = (norm_ch1["matrix"] as Dictionary)["cells"]
	var norm_bank: Array = norm_ch1["beat_bank"]
	var norm_scripts: Dictionary = (norm["script"] as Dictionary)["beat_scripts"]
	var dedup_bank_uid: String = str((norm_bank[0] as Dictionary).get("beat_uid", ""))
	var new_cell_uid: String = str((norm_cells["a1_r0_c0"] as Dictionary).get("beat_uid", ""))
	var all_scripts_intact: bool = true
	for i: int in range(1, 11):
		if str(norm_scripts.get("ch_1::b_%d" % i, "")) != "Original script %d" % i:
			all_scripts_intact = false
	_check(
		norm_seq >= 28 and dedup_bank_uid == "b_26" and new_cell_uid == "b_27",
		"normalize_project scans cells/bank/scripts, deduplicates b_1->b_26, allocs b_27 (seq=%d)"
		% norm_seq
	)
	_check(
		all_scripts_intact,
		"normalize_project never overwrites existing script.beat_scripts entries"
	)

	# Also verify next_beat_uid after normalization with b_1..b_10 and stale beat_uid_seq=1
	var proj2: Dictionary = schema_cls.call(
		&"create_game_project", "uid_scan_2", "UID Scan 2", "Chapter 1", 3, 4, 4
	)
	proj2["beat_uid_seq"] = 1
	var ch2_0: Dictionary = (proj2["chapters"] as Array)[0]
	var c2: Dictionary = (ch2_0["matrix"] as Dictionary)["cells"]
	var bs2: Dictionary = (proj2["script"] as Dictionary)["beat_scripts"]
	for i: int in range(1, 11):
		var coord2: String = "a0_r%d_c%d" % [(i - 1) / 4, (i - 1) % 4]
		c2[coord2] = {
			"beat_uid": "b_%d" % i, "seq_code": "%04d" % (1000 + (i - 1) * 10),
			"custom_title": "B%d" % i, "beat_ids": [1], "notes": ""
		}
		bs2["ch_1::b_%d" % i] = "Script %d" % i
	var norm2: Dictionary = schema_cls.call(&"normalize_project", proj2)
	var allocated: String = str(schema_cls.call(&"next_beat_uid", norm2))
	_check(
		int(norm2.get("beat_uid_seq", 0)) >= 12 and allocated == "b_11",
		"Normalizing b_1..b_10 with beat_uid_seq=1 sets beat_uid_seq >= 11 and allocates b_11"
	)

	_test_dedup_migrates_scripts_and_links(schema_cls)


func _test_dedup_migrates_scripts_and_links(schema_cls: GDScript) -> void:
	var export_model_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_export_model.gd"
	) as GDScript
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "dedup_mig", "Dedup Migration Test", "Chapter 1", 2, 3, 2
	)
	proj["beat_uid_seq"] = 1
	var chs: Array = proj["chapters"]
	var ch1: Dictionary = chs[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	var bank1: Array = ch1["beat_bank"]
	var beat_scripts: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]

	# Ch1 keeps b_1 (seq 1000), b_2 (seq 1010), b_3 (seq 1020), b_4 (seq 1030)
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1000", "custom_title": "Ch1 Opening",
		"beat_ids": [1], "notes": "Ch1 note 1",
		"links": [
			{"target": "ch_2::b_1", "label": "Canonical cross-ch", "condition": ""},
			{"target": "seq_2000_b_1", "label": "Legacy unambiguous", "condition": ""},
			{"target": "seq_1000_b_3", "label": "Legacy shared seq", "condition": ""},
			{"target": "b_1", "label": "Ch1 local kept", "condition": ""},
			{"target": "ch_1::b_1", "label": "Ch1 canonical kept", "condition": ""},
			{"target": "ch_2::b_4", "label": "Multi-dup canonical", "condition": ""}
		]
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "1010", "custom_title": "Ch1 Second",
		"beat_ids": [2], "notes": "Ch1 note 2"
	}
	cells1["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "1020", "custom_title": "Ch1 Third",
		"beat_ids": [3], "notes": "Ch1 note 3"
	}
	cells1["a0_r1_c0"] = {
		"beat_uid": "b_4", "seq_code": "1030", "custom_title": "Ch1 Fourth",
		"beat_ids": [4], "notes": "Ch1 note 4"
	}
	# Same-chapter bank collision in ch_1 on b_1 (must NOT move/erase ch_1::b_1)
	bank1.append({
		"uid": "bk_same", "beat_uid": "b_1", "seq_code": "1500",
		"custom_title": "Ch1 Colliding Bank", "beat_ids": [5], "notes": "",
		"links": [{"target": "ch_2::b_1", "label": "Bank canonical", "condition": ""}]
	})
	beat_scripts["ch_1::b_1"] = "Ch1 original script 1"
	beat_scripts["ch_1::b_2"] = "Ch1 original script 2"
	beat_scripts["ch_1::b_3"] = "Ch1 original script 3"
	beat_scripts["ch_1::b_4"] = "Ch1 original script 4"

	# Ch2 has cross-chapter collisions on b_1, b_3 (shared seq 1000), double b_4, and bank b_2
	var ch2: Dictionary = schema_cls.call(
		&"create_chapter", 2, "Chapter 2", 2, 3, 2, "", "ch_2"
	)
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	var bank2: Array = ch2["beat_bank"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "2000", "custom_title": "Ch2 Colliding Beat 1",
		"beat_ids": [1], "notes": "Short note", "synopsis": "Short note"
	}
	cells2["a0_r0_c1"] = {
		"beat_uid": "b_10", "seq_code": "2010", "custom_title": "Ch2 Hub",
		"beat_ids": [2], "notes": "",
		"links": [
			{"target": "b_1", "label": "Same-ch bare", "condition": ""},
			{"target": "ch_2::b_1", "label": "Same-ch canonical", "condition": ""},
			{"target": "b_4", "label": "Same-ch multi-dup bare", "condition": ""}
		]
	}
	cells2["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "1000", "custom_title": "Ch2 Shared Seq Beat",
		"beat_ids": [3], "notes": ""
	}
	cells2["a0_r1_c0"] = {
		"beat_uid": "b_4", "seq_code": "2030", "custom_title": "Ch2 First Dup B4",
		"beat_ids": [4], "notes": ""
	}
	cells2["a0_r1_c1"] = {
		"beat_uid": "b_4", "seq_code": "2040", "custom_title": "Ch2 Second Dup B4",
		"beat_ids": [5], "notes": ""
	}
	bank2.append({
		"uid": "bk_ch2", "beat_uid": "b_2", "seq_code": "2050",
		"custom_title": "Ch2 Colliding Bank Card", "beat_ids": [6], "notes": ""
	})
	beat_scripts["ch_2::b_1"] = "INT. CH2 ROOM - NIGHT\nMigrated Ch2 script."
	beat_scripts["ch_2::b_2"] = "INT. CH2 BANK - DAY\nMigrated Ch2 bank script."
	beat_scripts["ch_2::b_3"] = "INT. CH2 SHARED SEQ - DAY\nMigrated Ch2 b_3 script."
	beat_scripts["ch_2::b_4"] = "INT. CH2 FIRST B4 - DAY\nMigrated to first dup."
	beat_scripts["ch_2::b_10"] = "INT. CH2 HUB - DAY\nHub script."
	chs.append(ch2)

	var norm: Dictionary = schema_cls.call(&"normalize_project", proj)
	var n_chs: Array = norm["chapters"]
	var n_ch1: Dictionary = n_chs[0]
	var n_ch2: Dictionary = n_chs[1]
	var n_cells1: Dictionary = (n_ch1["matrix"] as Dictionary)["cells"]
	var n_bank1: Array = n_ch1["beat_bank"]
	var n_cells2: Dictionary = (n_ch2["matrix"] as Dictionary)["cells"]
	var n_bank2: Array = n_ch2["beat_bank"]
	var n_scripts: Dictionary = (norm["script"] as Dictionary)["beat_scripts"]

	var ch1_bank_uid: String = str((n_bank1[0] as Dictionary).get("beat_uid", ""))
	var ch2_b1_new: String = str((n_cells2["a0_r0_c0"] as Dictionary).get("beat_uid", ""))
	var ch2_b3_new: String = str((n_cells2["a0_r0_c2"] as Dictionary).get("beat_uid", ""))
	var ch2_b4_first: String = str((n_cells2["a0_r1_c0"] as Dictionary).get("beat_uid", ""))
	var ch2_b4_second: String = str((n_cells2["a0_r1_c1"] as Dictionary).get("beat_uid", ""))
	var ch2_bank_new: String = str((n_bank2[0] as Dictionary).get("beat_uid", ""))

	_check(
		ch1_bank_uid != "b_1"
		and str(n_scripts.get("ch_1::b_1", "")) == "Ch1 original script 1"
		and not n_scripts.has("ch_1::%s" % ch1_bank_uid),
		"Same-chapter bank collision preserves ch_1::b_1 script without moving or erasing it"
	)
	_check(
		ch2_b1_new != "b_1"
		and str(n_scripts.get("ch_2::%s" % ch2_b1_new, ""))
		== "INT. CH2 ROOM - NIGHT\nMigrated Ch2 script."
		and not n_scripts.has("ch_2::b_1"),
		"Cross-chapter matrix collision migrates script.beat_scripts[ch_2::b_1] to new UID"
	)
	_check(
		ch2_bank_new != "b_2"
		and str(n_scripts.get("ch_2::%s" % ch2_bank_new, ""))
		== "INT. CH2 BANK - DAY\nMigrated Ch2 bank script."
		and not n_scripts.has("ch_2::b_2"),
		"Cross-chapter beat_bank collision migrates script.beat_scripts[ch_2::b_2] to new UID"
	)
	_check(
		ch2_b4_first != "b_4" and ch2_b4_second != "b_4" and ch2_b4_first != ch2_b4_second
		and str(n_scripts.get("ch_2::%s" % ch2_b4_first, ""))
		== "INT. CH2 FIRST B4 - DAY\nMigrated to first dup."
		and not n_scripts.has("ch_2::%s" % ch2_b4_second)
		and not n_scripts.has("ch_2::b_4"),
		"Multiple collisions in one chapter migrate script deterministically to first remapped beat"
	)
	_check(
		ch2_b3_new != "b_3"
		and str(n_scripts.get("ch_2::%s" % ch2_b3_new, ""))
		== "INT. CH2 SHARED SEQ - DAY\nMigrated Ch2 b_3 script.",
		"Cross-chapter collision with shared seq_code still migrates its beat_scripts entry"
	)

	var ch1_links: Array = (n_cells1["a0_r0_c0"] as Dictionary).get("links", [])
	var ch1_bank_links: Array = (n_bank1[0] as Dictionary).get("links", [])
	var ch2_hub_links: Array = (n_cells2["a0_r0_c1"] as Dictionary).get("links", [])
	var expected_ch2_b1: String = "ch_2::%s" % ch2_b1_new
	var expected_ch2_b4: String = "ch_2::%s" % ch2_b4_first
	_check(
		str((ch1_links[0] as Dictionary).get("target", "")) == expected_ch2_b1
		and str((ch1_bank_links[0] as Dictionary).get("target", "")) == expected_ch2_b1
		and str((ch2_hub_links[1] as Dictionary).get("target", "")) == expected_ch2_b1,
		"Canonical ch_2::b_1 links on matrix cells and bank cards rewrite to remapped UID"
	)
	_check(
		str((ch2_hub_links[0] as Dictionary).get("target", "")) == expected_ch2_b1
		and str((ch2_hub_links[2] as Dictionary).get("target", "")) == expected_ch2_b4
		and str((ch1_links[3] as Dictionary).get("target", "")) == "b_1"
		and str((ch1_links[4] as Dictionary).get("target", "")) == "ch_1::b_1",
		"Same-chapter bare links rewrite only for remapped chapters while kept ch_1 links stay intact"
	)
	_check(
		str((ch1_links[1] as Dictionary).get("target", "")) == expected_ch2_b1
		and str((ch1_links[2] as Dictionary).get("target", "")) == "seq_1000_b_3"
		and str((ch1_links[5] as Dictionary).get("target", "")) == expected_ch2_b4,
		"Unambiguous legacy seq_<seq>_<uid> rewrites while shared-seq legacy link stays untouched"
	)

	# Verify NarrativeExportModel resolves rewritten links and preserves migrated script text
	var model: Dictionary = export_model_cls.call(&"build", norm, "", "en")
	var beats: Array = model.get("beats", [])
	var ch1_open_targets: Array[String] = []
	var ch2_hub_targets: Array[String] = []
	var ch2_b1_script_out: String = ""
	for b_var: Variant in beats:
		if not (b_var is Dictionary):
			continue
		var b: Dictionary = b_var
		var b_ch: String = str(b.get("chapter_id", ""))
		var b_uid: String = str(b.get("beat_uid", ""))
		if b_ch == "ch_1" and b_uid == "b_1":
			for l_var: Variant in (b.get("links", []) as Array):
				if l_var is Dictionary:
					ch1_open_targets.append(str((l_var as Dictionary).get("target_beat_uid", "")))
		elif b_ch == "ch_2" and b_uid == "b_10":
			for l_var: Variant in (b.get("links", []) as Array):
				if l_var is Dictionary:
					ch2_hub_targets.append(str((l_var as Dictionary).get("target_beat_uid", "")))
		elif b_ch == "ch_2" and b_uid == ch2_b1_new:
			ch2_b1_script_out = str(b.get("script_text", ""))
	_check(
		ch2_b1_script_out == "INT. CH2 ROOM - NIGHT\nMigrated Ch2 script."
		and ch1_open_targets.has(ch2_b1_new)
		and ch1_open_targets.has(ch2_b4_first)
		and ch2_hub_targets.size() == 3
		and ch2_hub_targets[0] == ch2_b1_new
		and ch2_hub_targets[1] == ch2_b1_new
		and ch2_hub_targets[2] == ch2_b4_first,
		"NarrativeExportModel preserves migrated script_text and resolves all rewritten branch links"
	)

