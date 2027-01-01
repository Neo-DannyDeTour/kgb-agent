## Headless regression test and benchmark for linear ProjectSchema normalization and beat counting.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all()
	print("=== Normalize & Beat Count Perf Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
		print("[FAIL] %s" % label)


func _run_all() -> void:
	_test_normalization_equivalence_and_idempotency()
	_test_standalone_ensure_chapter_seq_codes_compat()
	_test_count_total_beats_parity_and_zero_collects()
	_test_multi_chapter_linear_scaling_and_call_counts()


func _build_multi_chapter_project(chapter_count: int, cells_per_chapter: int) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"perf_norm_%d" % chapter_count, "Perf Norm %d" % chapter_count, "Chapter 1", 3, 5, 4
	)
	var chapters: Array = []
	var beat_scripts: Dictionary = {}
	var uid_num: int = 1
	for ch_i: int in range(chapter_count):
		var ch_id: String = "ch_%d" % (ch_i + 1)
		var ch: Dictionary = ProjectSchemaCls.create_chapter(
			ch_i + 1, "Chapter %d" % (ch_i + 1), 3, 5, 4, "", ch_id
		)
		var cells: Dictionary = (ch["matrix"] as Dictionary)["cells"]
		for c_i: int in range(cells_per_chapter):
			var act: int = c_i / 20
			var rem: int = c_i % 20
			var row: int = rem / 4
			var col: int = rem % 4
			var coord: String = "a%d_r%d_c%d" % [act, row, col]
			var buid: String = "b_%d" % uid_num if (c_i % 5 != 0) else ""
			var seq_code: String = (
				"%04d" % ((ch_i + 1) * 1000 + c_i * 10) if (c_i % 5 != 0) else ""
			)
			cells[coord] = {
				"beat_uid": buid,
				"seq_code": seq_code,
				"custom_title": "Beat %d-%d" % [ch_i + 1, c_i],
				"beat_ids": [(c_i % 10) + 1],
				"notes": "Notes for %d-%d" % [ch_i + 1, c_i]
			}
			if not buid.is_empty():
				beat_scripts["%s::%s" % [ch_id, buid]] = "INT. ROOM %d - DAY\nAction." % uid_num
			uid_num += 1
		chapters.append(ch)
	proj["chapters"] = chapters
	(proj["script"] as Dictionary)["beat_scripts"] = beat_scripts
	return proj


func _test_normalization_equivalence_and_idempotency() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"equiv_test", "Equivalence Test", "Chapter 1", 2, 3, 2
	)
	proj["beat_uid_seq"] = 1
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1000", "custom_title": "First",
		"beat_ids": [1], "notes": "Legacy note 1"
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "", "seq_code": "", "custom_title": "Missing IDs",
		"beat_ids": [2], "notes": "Legacy note 2"
	}
	cells1["a0_r1_c0"] = {
		"beat_uid": "", "seq_code": "", "custom_title": "", "beat_ids": [], "notes": ""
	}
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Chapter 2", 2, 3, 2, "", "ch_2")
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	# Deliberately claim seq_code 1010 in ch2 and duplicate beat_uid b_1
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1010", "custom_title": "Ch2 Collision",
		"beat_ids": [3], "notes": "Ch2 legacy note"
	}
	cells2["a0_r0_c1"] = {
		"beat_uid": "", "seq_code": "", "custom_title": "Ch2 Fresh",
		"beat_ids": [4], "notes": ""
	}
	(proj["chapters"] as Array).append(ch2)
	var beat_scripts: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	beat_scripts["ch_1::b_1"] = "Existing ch1 script"
	beat_scripts["ch_2::b_1"] = "Existing ch2 script"
	beat_scripts["ch_1::b_999"] = "Orphan script to prune"

	var norm1: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var norm_chs: Array = norm1["chapters"]
	var n_c1: Dictionary = ((norm_chs[0] as Dictionary)["matrix"] as Dictionary)["cells"]
	var n_c2: Dictionary = ((norm_chs[1] as Dictionary)["matrix"] as Dictionary)["cells"]
	var n_bs: Dictionary = (norm1["script"] as Dictionary)["beat_scripts"]

	var c1_missing: Dictionary = n_c1["a0_r0_c1"]
	var c1_empty: Dictionary = n_c1["a0_r1_c0"]
	var c2_col: Dictionary = n_c2["a0_r0_c0"]
	var c2_fresh: Dictionary = n_c2["a0_r0_c1"]

	_check(
		str(c1_missing.get("seq_code", "")) == "1020",
		"Chapter 1 skips seq_code 1010 already claimed by Chapter 2 (got %s)"
		% str(c1_missing.get("seq_code", ""))
	)
	_check(
		str(c2_col.get("beat_uid", "")) == "b_1000"
		and str(c1_missing.get("beat_uid", "")) == "b_1001"
		and str(c2_fresh.get("beat_uid", "")) == "b_1002",
		"UID dedup and allocation respect beat_scripts b_999 high-water mark"
	)
	_check(
		str(c1_empty.get("beat_uid", "")) == "" and str(c1_empty.get("seq_code", "")) == "",
		"Unfilled cell is not assigned beat_uid or seq_code"
	)
	_check(
		str(c1_missing.get("synopsis", "")) == "Legacy note 2"
		and str(n_bs.get("ch_1::b_1001", "")) == "Legacy note 2"
		and str(n_bs.get("ch_2::b_1000", "")) == "Existing ch2 script"
		and not n_bs.has("ch_1::b_999"),
		"Legacy notes migrate to synopsis/beat_scripts, dedup preserves scripts, orphans pruned"
	)

	var norm2: Dictionary = ProjectSchemaCls.normalize_project(norm1)
	_check(
		JSON.stringify(norm1) == JSON.stringify(norm2),
		"ProjectSchema.normalize_project is strictly idempotent across repeated calls"
	)


func _test_standalone_ensure_chapter_seq_codes_compat() -> void:
	var proj: Dictionary = _build_multi_chapter_project(4, 10)
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var ch0: Dictionary = (norm["chapters"] as Array)[0]
	var cells0: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells0["a2_r4_c3"] = {
		"beat_uid": "", "seq_code": "", "custom_title": "Standalone Beat",
		"beat_ids": [7], "notes": ""
	}
	var sorts_before: int = ScreenplayModelCls._get_sorted_filled_coords_calls
	ScreenplayModelCls.ensure_chapter_seq_codes(ch0, norm)
	var sorts_delta: int = ScreenplayModelCls._get_sorted_filled_coords_calls - sorts_before
	var added: Dictionary = cells0["a2_r4_c3"]
	_check(
		not str(added.get("beat_uid", "")).is_empty()
		and not str(added.get("seq_code", "")).is_empty(),
		"Standalone 2-arg ensure_chapter_seq_codes assigns beat_uid and seq_code"
	)
	_check(
		sorts_delta == 1,
		"Standalone ensure_chapter_seq_codes sorts only target chapter (sorts=%d, expected 1)"
		% sorts_delta
	)


func _test_count_total_beats_parity_and_zero_collects() -> void:
	var col_before: int = ScreenplayModelCls._collect_project_beats_calls
	var empty_count: int = ProjectSchemaCls.count_total_beats({})
	_check(empty_count == 0, "count_total_beats({}) returns 0")

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"count_parity", "Count Parity", "Chapter 1", 2, 3, 2
	)
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1["a0_r0_c0"] = {"custom_title": "Title Only", "beat_ids": [], "notes": ""}
	c1["a0_r0_c1"] = {"custom_title": "", "beat_ids": [5], "notes": ""}
	c1["a0_r1_c0"] = {"custom_title": "", "beat_ids": [], "synopsis": "Syn Only", "notes": ""}
	c1["a0_r1_c1"] = {"custom_title": "", "beat_ids": [], "notes": "Notes Only"}
	c1["a0_r2_c0"] = {"custom_title": "   ", "beat_ids": [0, -1], "synopsis": "", "notes": "  "}
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Chapter 2", 2, 3, 2, "", "ch_2")
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2["a0_r0_c0"] = {"custom_title": "Ch2 Beat", "beat_ids": [], "notes": ""}
	(proj["chapters"] as Array).append(ch2)

	var direct_count: int = ProjectSchemaCls.count_total_beats(proj)
	var col_after_direct: int = ScreenplayModelCls._collect_project_beats_calls
	var expected_count: int = ProjectSchemaCls.collect_all_beats_with_chapters(proj).size()
	_check(
		direct_count == expected_count and direct_count == 5,
		"count_total_beats (%d) matches collect_all_beats_with_chapters().size() (%d)"
		% [direct_count, expected_count]
	)
	_check(
		col_after_direct == col_before,
		"count_total_beats triggers zero collect_project_beats calls (delta=%d)"
		% (col_after_direct - col_before)
	)


func _test_multi_chapter_linear_scaling_and_call_counts() -> void:
	var small_chapters: int = 10
	var large_chapters: int = 40
	var cells_per_chapter: int = 60

	var proj_small: Dictionary = _build_multi_chapter_project(small_chapters, cells_per_chapter)
	var proj_large: Dictionary = _build_multi_chapter_project(large_chapters, cells_per_chapter)

	var sorts_b1: int = ScreenplayModelCls._get_sorted_filled_coords_calls
	var seq_b1: int = ScreenplayModelCls._collect_used_seq_codes_calls
	var uid_b1: int = ScreenplayModelCls._scan_used_beat_uids_calls
	var t0: int = Time.get_ticks_usec()
	var norm_small: Dictionary = ProjectSchemaCls.normalize_project(proj_small)
	var small_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var sorts_d1: int = ScreenplayModelCls._get_sorted_filled_coords_calls - sorts_b1
	var seq_d1: int = ScreenplayModelCls._collect_used_seq_codes_calls - seq_b1
	var uid_d1: int = ScreenplayModelCls._scan_used_beat_uids_calls - uid_b1

	var sorts_b2: int = ScreenplayModelCls._get_sorted_filled_coords_calls
	var seq_b2: int = ScreenplayModelCls._collect_used_seq_codes_calls
	var uid_b2: int = ScreenplayModelCls._scan_used_beat_uids_calls
	var t1: int = Time.get_ticks_usec()
	var norm_large: Dictionary = ProjectSchemaCls.normalize_project(proj_large)
	var large_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	var sorts_d2: int = ScreenplayModelCls._get_sorted_filled_coords_calls - sorts_b2
	var seq_d2: int = ScreenplayModelCls._collect_used_seq_codes_calls - seq_b2
	var uid_d2: int = ScreenplayModelCls._scan_used_beat_uids_calls - uid_b2

	var col_before: int = ScreenplayModelCls._collect_project_beats_calls
	var t2: int = Time.get_ticks_usec()
	var small_total: int = ProjectSchemaCls.count_total_beats(norm_small)
	var large_total: int = ProjectSchemaCls.count_total_beats(norm_large)
	var count_ms: float = float(Time.get_ticks_usec() - t2) / 1000.0
	var col_delta: int = ScreenplayModelCls._collect_project_beats_calls - col_before

	var scale_ratio: float = large_ms / maxf(0.1, small_ms)
	print(
		"[BENCH] normalize ch=%d: %.2fms (sorts=%d) | ch=%d: %.2fms (sorts=%d) | ratio=%.2fx"
		% [small_chapters, small_ms, sorts_d1, large_chapters, large_ms, sorts_d2, scale_ratio]
	)
	print(
		"[BENCH] count_total_beats small=%d large=%d in %.2fms (collect_calls=%d)"
		% [small_total, large_total, count_ms, col_delta]
	)

	_check(
		sorts_d1 == small_chapters and sorts_d2 == large_chapters,
		"normalize_project sorts each chapter at most once (10ch->%d, 40ch->%d)"
		% [sorts_d1, sorts_d2]
	)
	_check(
		seq_d1 == 0 and seq_d2 == 0 and uid_d1 == 0 and uid_d2 == 0,
		"normalize_project performs zero per-chapter project rescans (seq=%d/%d, uid=%d/%d)"
		% [seq_d1, seq_d2, uid_d1, uid_d2]
	)
	_check(
		small_total == small_chapters * cells_per_chapter
		and large_total == large_chapters * cells_per_chapter
		and col_delta == 0,
		"count_total_beats returns exact totals (%d, %d) with zero collect_project_beats calls"
		% [small_total, large_total]
	)
	_check(
		scale_ratio < 7.0,
		"4x chapter count scales linearly in normalize_project (ratio=%.2fx, limit < 7.0x)"
		% scale_ratio
	)
