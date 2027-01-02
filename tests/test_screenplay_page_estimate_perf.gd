## Regression tests and scaling benchmark for incremental screenplay page-estimate caching.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

const TEMP_PROJECT_ID: String = "__test_page_est_perf"

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Screenplay Incremental Page-Estimate Test & Benchmark Suite ===")
	_test_model_helpers_and_cache_builder()
	_test_synopsis_fallback_and_precedence()
	_test_tab_parity_live_commit_and_notes_fallback()
	_test_tab_scope_search_full_mode_and_ai_patch()
	_test_missing_and_duplicate_beat_uid()
	_bench_1_vs_60_beats_scaling()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


## Formats expected badge text identically to ScreenplayTab._refresh_page_estimate().
func _expected_badge(est: Dictionary) -> String:
	var loc_cls: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	var pages: int = int(est.get("pages", 0))
	var mins: int = int(est.get("minutes", 0))
	if pages == 1 and mins == 1:
		return str(loc_cls.call(&"t", "script_page_est_one"))
	return str(loc_cls.call(&"t", "script_page_est_fmt")) % [pages, mins]


## Verifies ScreenplayModel helper functions and build_project_page_cache() parity.
func _test_model_helpers_and_cache_builder() -> void:
	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var blank_lines: int = ScreenplayModelCls.estimate_beat_print_lines("   \n\t  ")
	var ast_after_blank: int = ScreenplayModelCls._parse_fountain_ast_calls
	_check(
		blank_lines == 0 and ast_after_blank == ast_before,
		"estimate_beat_print_lines returns 0 without parsing blank text"
	)

	var sample: String = "INT. LAB - NIGHT\n\nELENA\nCheck the lock.\n\nAction line."
	var beat_lines: int = ScreenplayModelCls.estimate_beat_print_lines(sample)
	var est_single: Dictionary = ScreenplayModelCls.estimate_fountain_pages(sample)
	var fmt_single: Dictionary = ScreenplayModelCls.format_page_estimate(beat_lines)
	_check(
		beat_lines > 0 and est_single == fmt_single and int(fmt_single["lines"]) == beat_lines,
		"format_page_estimate matches estimate_fountain_pages and beat print-line count"
	)

	var fmt_zero: Dictionary = ScreenplayModelCls.format_page_estimate(0)
	var fmt_neg: Dictionary = ScreenplayModelCls.format_page_estimate(-12)
	var fmt_55: Dictionary = ScreenplayModelCls.format_page_estimate(55)
	var fmt_56: Dictionary = ScreenplayModelCls.format_page_estimate(56)
	_check(
		int(fmt_zero["pages"]) == 0 and int(fmt_neg["pages"]) == 0
		and int(fmt_55["pages"]) == 1 and int(fmt_56["pages"]) == 2
		and int(fmt_56["minutes"]) == 2,
		"format_page_estimate handles 0, negative, exact 55-line, and 56-line boundaries"
	)

	var proj: Dictionary = _make_multi_chapter_fixture(2, 4, 20)
	var cache_all: Dictionary = ScreenplayModelCls.build_project_page_cache(proj, "")
	var est_all: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	var cache_ch1: Dictionary = ScreenplayModelCls.build_project_page_cache(proj, "ch_1")
	var est_ch1: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "ch_1")
	_check(
		int(cache_all["total_lines"]) == int(est_all["lines"])
		and (cache_all["beat_lines"] as Dictionary).size() == 8
		and int(cache_ch1["total_lines"]) == int(est_ch1["lines"])
		and (cache_ch1["beat_lines"] as Dictionary).size() == 4,
		"build_project_page_cache matches estimate_project_pages for all and chapter scopes"
	)


## Verifies synopsis-only beats, synopsis-over-notes precedence, and empty-script commit fallback.
func _test_synopsis_fallback_and_precedence() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		TEMP_PROJECT_ID, "Synopsis Fallback", "Ch 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var syn_only_text: String = _build_beat_script(10, 60)
	var syn_pref_text: String = _build_beat_script(11, 80)
	var notes_short_text: String = _build_beat_script(12, 20)
	var notes_only_text: String = _build_beat_script(13, 35)
	cells["a0_r0_c0"] = {
		"beat_uid": "syn_only", "seq_code": "0100", "custom_title": "Synopsis Only",
		"beat_ids": [1], "synopsis": syn_only_text, "notes": ""
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "syn_over_notes", "seq_code": "0110", "custom_title": "Synopsis Over Notes",
		"beat_ids": [2], "synopsis": syn_pref_text, "notes": notes_short_text
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "notes_only", "seq_code": "0120", "custom_title": "Notes Only",
		"beat_ids": [3], "synopsis": "", "notes": notes_only_text
	}

	var cache: Dictionary = ScreenplayModelCls.build_project_page_cache(proj, "")
	var est: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	var beat_lines: Dictionary = cache["beat_lines"] as Dictionary
	var expected_syn_only: int = ScreenplayModelCls.estimate_beat_print_lines(syn_only_text)
	var expected_syn_pref: int = ScreenplayModelCls.estimate_beat_print_lines(syn_pref_text)
	var expected_notes_only: int = ScreenplayModelCls.estimate_beat_print_lines(notes_only_text)
	_check(
		int(beat_lines.get("ch_1::syn_only", 0)) == expected_syn_only
		and expected_syn_only > 0,
		"build_project_page_cache counts synopsis-only beat lines"
	)
	_check(
		int(beat_lines.get("ch_1::syn_over_notes", 0)) == expected_syn_pref
		and int(beat_lines.get("ch_1::notes_only", 0)) == expected_notes_only
		and int(cache["total_lines"]) == int(est["lines"]),
		"build_project_page_cache follows script_body -> synopsis -> notes precedence"
	)

	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.call(&"save_project", TEMP_PROJECT_ID, proj, "Seed synopsis fallback test", "test")
		ds.set(&"active_project_id", TEMP_PROJECT_ID)

	var tab: Control = _instantiate_screenplay_tab(proj)
	var badge: Label = tab.get(&"_page_count_badge") as Label
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var beats: Array = tab.get(&"_filtered_beats") as Array

	# Initial badge reflects synopsis-only and synopsis-over-notes beats.
	_check(
		badge.text == _expected_badge(est),
		"ScreenplayTab initial badge matches estimate_project_pages for synopsis beats"
	)

	# Switch to syn_over_notes beat, commit a script, clear while dirty, then commit empty.
	tab.call(&"_load_beat_into_editor", beats[1])
	var custom_script: String = _build_beat_script(14, 150)
	sc_edit.text = custom_script
	tab.set(&"_dirty_script", true)
	tab.call(&"_commit_script_edit", "Commit script on synopsis beat")
	var est_with_script: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	_check(
		badge.text == _expected_badge(est_with_script),
		"Committing script overrides synopsis in ScreenplayTab page cache"
	)

	# Clearing script while dirty must show 0 lines for this beat until commit.
	sc_edit.text = ""
	tab.set(&"_dirty_script", true)
	tab.call(&"_refresh_page_estimate")
	var est_dirty_empty: Dictionary = ScreenplayModelCls.estimate_project_pages(
		proj, "", {"key": "ch_1::syn_over_notes", "body": ""}
	)
	_check(
		badge.text == _expected_badge(est_dirty_empty),
		"Clearing script while dirty counts 0 lines before commit on synopsis beat"
	)

	# Committing empty script restores synopsis (not shorter notes) without cache rebuild.
	var rebuilds_before: int = int(tab.get(&"_page_est_rebuild_calls"))
	tab.call(&"_commit_script_edit", "Commit empty script on synopsis beat")
	var est_restored: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	var cached_map: Dictionary = tab.get(&"_page_est_beat_lines") as Dictionary
	_check(
		badge.text == _expected_badge(est_restored)
		and int(cached_map.get("ch_1::syn_over_notes", 0)) == expected_syn_pref
		and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before,
		"Committing empty script restores synopsis over notes in cache without rebuild"
	)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.call(&"delete_project", TEMP_PROJECT_ID)
		ds.set(&"active_project_id", prev_active_id)


## Verifies badge parity across live edits, empty-live vs committed notes fallback, and commits.
func _test_tab_parity_live_commit_and_notes_fallback() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var proj: Dictionary = _make_multi_chapter_fixture(2, 3, 25)
	proj["id"] = TEMP_PROJECT_ID
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells0: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var c0: Dictionary = cells0["a0_r0_c0"]
	c0["notes"] = _build_beat_script(99, 60)
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::ch1_b0"] = ""

	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.call(&"save_project", TEMP_PROJECT_ID, proj, "Seed page est test", "test")
		ds.set(&"active_project_id", TEMP_PROJECT_ID)

	var tab: Control = _instantiate_screenplay_tab(proj)
	var badge: Label = tab.get(&"_page_count_badge") as Label
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit

	# 1. Initial load: beat 0 has empty script so it falls back to notes.
	var est_init: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	_check(
		badge.text == _expected_badge(est_init),
		"Initial badge matches estimate_project_pages with empty-script notes fallback"
	)

	# 2. Live edit with non-empty text (dirty_script = true).
	var live_long: String = _build_beat_script(101, 140)
	sc_edit.text = live_long
	tab.call(&"_mark_dirty", 3)
	var rebuilds_before: int = int(tab.get(&"_page_est_rebuild_calls"))
	tab.call(&"_on_preview_debounce_timeout")
	var est_live_long: Dictionary = ScreenplayModelCls.estimate_project_pages(
		proj, "", {"key": "ch_1::ch1_b0", "body": live_long}
	)
	_check(
		badge.text == _expected_badge(est_live_long)
		and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before,
		"Live dirty edit matches estimate_project_pages without cache rebuild"
	)

	# 3. Live edit cleared to empty while dirty: must NOT fall back to notes.
	sc_edit.text = ""
	tab.set(&"_dirty_script", true)
	tab.call(&"_refresh_page_estimate")
	var est_live_empty: Dictionary = ScreenplayModelCls.estimate_project_pages(
		proj, "", {"key": "ch_1::ch1_b0", "body": ""}
	)
	_check(
		badge.text == _expected_badge(est_live_empty)
		and int(est_live_empty["lines"]) < int(est_init["lines"]),
		"Empty live edit uses 0 lines instead of notes fallback while dirty"
	)

	# 4. Commit non-empty edit -> patches cache in place without rebuild.
	var committed_text: String = _build_beat_script(102, 120)
	sc_edit.text = committed_text
	tab.set(&"_dirty_script", true)
	rebuilds_before = int(tab.get(&"_page_est_rebuild_calls"))
	var ast_before_commit: int = ScreenplayModelCls._parse_fountain_ast_calls
	tab.call(&"_commit_script_edit", "Test commit non-empty")
	var ast_commit_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before_commit
	var est_committed: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	_check(
		badge.text == _expected_badge(est_committed)
		and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before
		and ast_commit_delta == 1,
		"Commit patches single beat in cache (1 AST parse, 0 rebuilds) with exact parity"
	)

	# 5. Commit empty edit -> must fall back to cell["notes"] and match estimate_project_pages.
	sc_edit.text = ""
	tab.set(&"_dirty_script", true)
	rebuilds_before = int(tab.get(&"_page_est_rebuild_calls"))
	tab.call(&"_commit_script_edit", "Test commit empty")
	var est_after_empty_commit: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	_check(
		badge.text == _expected_badge(est_after_empty_commit)
		and int(est_after_empty_commit["lines"]) == int(est_init["lines"])
		and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before,
		"Committing empty script restores notes fallback in cached total without rebuild"
	)

	# 6. Beat switches perform 0 page-estimate parses and 0 cache rebuilds.
	var beats: Array = tab.get(&"_filtered_beats") as Array
	rebuilds_before = int(tab.get(&"_page_est_rebuild_calls"))
	tab.call(&"_on_preview_toggled", false)
	var ast_before_switch: int = ScreenplayModelCls._parse_fountain_ast_calls
	tab.call(&"_load_beat_into_editor", beats[1])
	tab.call(&"_load_beat_into_editor", beats[2])
	var ast_switch_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before_switch
	_check(
		ast_switch_delta == 0 and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before
		and badge.text == _expected_badge(est_after_empty_commit),
		"Beat switches with hidden preview perform 0 AST parses and 0 cache rebuilds"
	)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.call(&"delete_project", TEMP_PROJECT_ID)
		ds.set(&"active_project_id", prev_active_id)


## Verifies scope changes, search non-invalidation, Full Script mode, and AI cache patching.
func _test_tab_scope_search_full_mode_and_ai_patch() -> void:
	var proj: Dictionary = _make_multi_chapter_fixture(2, 4, 30)
	var tab: Control = _instantiate_screenplay_tab(proj)
	var badge: Label = tab.get(&"_page_count_badge") as Label
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var search_edit: LineEdit = tab.get(&"_search_edit") as LineEdit

	# Navigator search must NOT invalidate the page-estimate cache.
	var rebuilds_before_search: int = int(tab.get(&"_page_est_rebuild_calls"))
	search_edit.text = "Ch1 Beat 0"
	tab.call(&"_on_search_debounce_timeout")
	var est_all: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	_check(
		int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before_search
		and badge.text == _expected_badge(est_all),
		"Navigator search does not invalidate page-estimate cache or alter project total"
	)
	search_edit.text = ""
	tab.call(&"_on_search_debounce_timeout")

	# Chapter scope switch rebuilds once for new scope and matches estimate_project_pages.
	var rebuilds_before_scope: int = int(tab.get(&"_page_est_rebuild_calls"))
	tab.call(&"_on_scope_selected", 1)
	var est_ch1: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "ch_1")
	_check(
		int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before_scope + 1
		and badge.text == _expected_badge(est_ch1),
		"Switching to Chapter 1 rebuilds cache once and matches chapter estimate"
	)

	tab.call(&"_on_scope_selected", 2)
	var est_ch2: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "ch_2")
	_check(
		badge.text == _expected_badge(est_ch2),
		"Switching to Chapter 2 matches Chapter 2 estimate"
	)

	tab.call(&"_on_scope_selected", 0)
	_check(
		badge.text == _expected_badge(est_all),
		"Switching back to All Chapters matches full project estimate"
	)

	# Full Script preview mode live edit parity with 0 cache rebuilds.
	tab.call(&"_set_preview_mode", true)
	var rebuilds_before_full: int = int(tab.get(&"_page_est_rebuild_calls"))
	var live_full_edit: String = _build_beat_script(55, 160)
	var cur_beat: Dictionary = tab.get(&"_current_beat")
	var cur_key: String = str(tab.call(&"_get_beat_key", cur_beat))
	sc_edit.text = live_full_edit
	tab.call(&"_mark_dirty", 3)
	tab.call(&"_on_preview_debounce_timeout")
	var est_full_live: Dictionary = ScreenplayModelCls.estimate_project_pages(
		proj, "", {"key": cur_key, "body": live_full_edit}
	)
	_check(
		badge.text == _expected_badge(est_full_live)
		and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before_full,
		"Full Script preview live edit matches estimate_project_pages with 0 cache rebuilds"
	)

	# AI generation finish patches cache without full rebuild even when preview is hidden.
	tab.call(&"_on_preview_toggled", false)
	var rebuilds_before_ai: int = int(tab.get(&"_page_est_rebuild_calls"))
	var ai_text: String = _build_beat_script(77, 180)
	tab.set(&"_ai_draft_active", true)
	tab.set(&"_ai_draft_mode", "replace")
	tab.set(&"_ai_draft_key", cur_key)
	tab.set(&"_ai_draft_seq", str(cur_beat.get("seq_code", "")))
	tab.set(&"_ai_draft_beat", cur_beat.duplicate(true))
	tab.set(&"_ai_draft_prefix", "")
	tab.set(&"_ai_draft_buffer", ai_text)
	tab.set(&"_ai_pending_tokens", "")
	tab.call(&"_on_generation_finished", ai_text)
	var est_after_ai: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	_check(
		badge.text == _expected_badge(est_after_ai)
		and int(tab.get(&"_page_est_rebuild_calls")) == rebuilds_before_ai,
		"_on_generation_finished patches cache and updates badge with 0 cache rebuilds"
	)

	root.remove_child(tab)
	tab.free()


## Verifies missing or duplicate beat_uid falls back cleanly to chapter_id::coord keys.
func _test_missing_and_duplicate_beat_uid() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("uid_edge", "UID Edge", "Ch 1")
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "", "seq_code": "0100", "custom_title": "No UID A",
		"beat_ids": [1], "notes": _build_beat_script(1, 40)
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "", "seq_code": "0110", "custom_title": "No UID B",
		"beat_ids": [2], "notes": _build_beat_script(2, 40)
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "dup_id", "seq_code": "0120", "custom_title": "Dup A",
		"beat_ids": [3], "notes": _build_beat_script(3, 30)
	}
	cells["a0_r0_c3"] = {
		"beat_uid": "dup_id", "seq_code": "0130", "custom_title": "Dup B",
		"beat_ids": [4], "notes": _build_beat_script(4, 30)
	}
	var cache: Dictionary = ScreenplayModelCls.build_project_page_cache(proj, "")
	var est: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	var beat_lines: Dictionary = cache["beat_lines"]
	_check(
		beat_lines.size() == 4
		and beat_lines.has("ch_1::a0_r0_c0")
		and beat_lines.has("ch_1::a0_r0_c1")
		and int(cache["total_lines"]) == int(est["lines"]),
		"Missing and duplicate beat_uid entries do not overwrite each other in page cache"
	)


## Benchmarks 1-beat vs 60-beat multi-chapter projects across typing, Full Script, and switches.
func _bench_1_vs_60_beats_scaling() -> void:
	var proj_1: Dictionary = _make_multi_chapter_fixture(1, 1, 40)
	var proj_60: Dictionary = _make_multi_chapter_fixture(3, 20, 40)
	var typing_ticks: int = 30
	var switch_count: int = 20

	var m1_cur: Dictionary = _measure_typing_ticks(proj_1, false, typing_ticks)
	var m60_cur: Dictionary = _measure_typing_ticks(proj_60, false, typing_ticks)
	var m60_full: Dictionary = _measure_typing_ticks(proj_60, true, typing_ticks)
	var m60_sw: Dictionary = _measure_beat_switches(proj_60, switch_count)

	# Baseline comparison: calling ScreenplayModel.estimate_project_pages() 30 times on 60 beats.
	var base_ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var t_base0: int = Time.get_ticks_usec()
	for i: int in range(typing_ticks):
		ScreenplayModelCls.estimate_project_pages(
			proj_60, "", {"key": "ch_1::ch1_b0", "body": _build_beat_script(i, 40)}
		)
	var base_us: int = Time.get_ticks_usec() - t_base0
	var base_ast_calls: int = ScreenplayModelCls._parse_fountain_ast_calls - base_ast_before

	var cur_ratio: float = float(m60_cur["us"]) / maxf(1.0, float(m1_cur["us"]))
	var speedup: float = float(base_us) / maxf(1.0, float(m60_cur["us"]))
	print(
		"[BENCH] Current Beat %d ticks: 1-beat=%dus (%d AST) | 60-beat=%dus (%d AST, %d rebuilds) | %.2fx"
		% [
			typing_ticks, int(m1_cur["us"]), int(m1_cur["ast_calls"]),
			int(m60_cur["us"]), int(m60_cur["ast_calls"]), int(m60_cur["rebuilds"]), cur_ratio
		]
	)
	print(
		"[BENCH] Full Script %d ticks (60-beat): %dus (%d AST, %d rebuilds)"
		% [typing_ticks, int(m60_full["us"]), int(m60_full["ast_calls"]), int(m60_full["rebuilds"])]
	)
	print(
		"[BENCH] Beat switches %dx (60-beat): %dus (%d AST for preview only, %d rebuilds)"
		% [switch_count, int(m60_sw["us"]), int(m60_sw["ast_calls"]), int(m60_sw["rebuilds"])]
	)
	print(
		"[BENCH] Full-scan baseline %d calls (60-beat): %dus (%d AST) | speedup=%.1fx"
		% [typing_ticks, base_us, base_ast_calls, speedup]
	)

	# Current Beat typing: 2 AST calls per tick (1 preview BBCode + 1 active-beat page estimate).
	_check(
		int(m60_cur["ast_calls"]) == typing_ticks * 2
		and int(m60_cur["rebuilds"]) == 0,
		"60-beat Current Beat typing parses only active beat (%d AST calls / %d ticks)"
		% [int(m60_cur["ast_calls"]), typing_ticks]
	)
	# Beat switches: 1 AST call per switch (Current Beat preview only), 0 page-estimate parses.
	_check(
		int(m60_sw["ast_calls"]) == switch_count
		and int(m60_sw["rebuilds"]) == 0,
		"60-beat switches perform 0 page-estimate AST parses (%d preview-only AST / %d switches)"
		% [int(m60_sw["ast_calls"]), switch_count]
	)
	# Full Script preview: 2 AST calls per tick (1 full BBCode + 1 active-beat delta), not 61.
	_check(
		int(m60_full["ast_calls"]) == typing_ticks * 2
		and int(m60_full["rebuilds"]) == 0,
		"60-beat Full Script preview eliminates second 60-beat parse pass (%d AST / %d ticks)"
		% [int(m60_full["ast_calls"]), typing_ticks]
	)
	# Wall-clock scaling check: 60-beat Current Beat typing stays near-constant vs 1-beat.
	_check(
		cur_ratio < 3.0 and speedup > 5.0,
		"60-beat typing latency scales O(1) vs 1-beat (ratio=%.2fx, speedup=%.1fx)"
		% [cur_ratio, speedup]
	)


func _measure_typing_ticks(proj: Dictionary, full_mode: bool, ticks: int) -> Dictionary:
	var tab: Control = _instantiate_screenplay_tab(proj)
	tab.call(&"_set_preview_mode", full_mode)
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var body_a: String = _build_beat_script(200, 40)
	var body_b: String = _build_beat_script(201, 40)
	# Warm up once so cache is populated before timing.
	sc_edit.text = body_a
	tab.call(&"_mark_dirty", 3)
	tab.call(&"_on_preview_debounce_timeout")

	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var rebuilds_before: int = int(tab.get(&"_page_est_rebuild_calls"))
	var t0: int = Time.get_ticks_usec()
	for i: int in range(ticks):
		sc_edit.text = body_a if (i % 2 == 0) else body_b
		tab.set(&"_dirty_script", true)
		tab.call(&"_on_preview_debounce_timeout")
	var elapsed_us: int = Time.get_ticks_usec() - t0
	var ast_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before
	var rebuild_delta: int = int(tab.get(&"_page_est_rebuild_calls")) - rebuilds_before

	root.remove_child(tab)
	tab.free()
	return {"us": elapsed_us, "ast_calls": ast_delta, "rebuilds": rebuild_delta}


func _measure_beat_switches(proj: Dictionary, switch_count: int) -> Dictionary:
	var tab: Control = _instantiate_screenplay_tab(proj)
	tab.call(&"_set_preview_mode", false)
	var beats: Array = tab.get(&"_filtered_beats") as Array

	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var rebuilds_before: int = int(tab.get(&"_page_est_rebuild_calls"))
	var t0: int = Time.get_ticks_usec()
	for i: int in range(switch_count):
		var target_beat: Dictionary = beats[(i + 1) % beats.size()]
		tab.call(&"_load_beat_into_editor", target_beat)
	var elapsed_us: int = Time.get_ticks_usec() - t0
	var ast_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before
	var rebuild_delta: int = int(tab.get(&"_page_est_rebuild_calls")) - rebuilds_before

	root.remove_child(tab)
	tab.free()
	return {"us": elapsed_us, "ast_calls": ast_delta, "rebuilds": rebuild_delta}


func _instantiate_screenplay_tab(proj: Dictionary) -> Control:
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var tab: Control = (sc_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.set(&"_project", proj)
	tab.set(&"_scope_chapter_id", "")
	tab.call(&"_populate_scope_options")
	tab.call(&"_rebuild_beat_list", false)
	tab.call(&"_on_preview_toggled", true)
	return tab


func _make_multi_chapter_fixture(
	chapter_count: int, beats_per_chapter: int, lines_per_beat: int
) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"page_bench_%d_%d" % [chapter_count, beats_per_chapter], "Page Bench", "Ch 1"
	)
	var chapters: Array = proj["chapters"]
	while chapters.size() < chapter_count:
		var ch_num: int = chapters.size() + 1
		var extra_ch: Dictionary = ProjectSchemaCls.create_chapter(ch_num, "Ch %d" % ch_num)
		extra_ch["id"] = "ch_%d" % ch_num
		chapters.append(extra_ch)
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	for c_idx: int in range(chapter_count):
		var ch: Dictionary = chapters[c_idx]
		var ch_id: String = str(ch.get("id", "ch_%d" % (c_idx + 1)))
		var cells: Dictionary = (ch["matrix"] as Dictionary)["cells"]
		for b_idx: int in range(beats_per_chapter):
			var uid: String = "ch%d_b%d" % [c_idx + 1, b_idx]
			var coord: String = "a0_r%d_c%d" % [b_idx / 12, b_idx % 12]
			cells[coord] = {
				"beat_uid": uid,
				"seq_code": "%04d" % ((b_idx + 1) * 10),
				"custom_title": "Ch%d Beat %d" % [c_idx + 1, b_idx],
				"beat_ids": [1]
			}
			bs["%s::%s" % [ch_id, uid]] = _build_beat_script(c_idx * 100 + b_idx, lines_per_beat)
	return proj


func _build_beat_script(beat_idx: int, target_lines: int) -> String:
	var lines: Array[String] = [
		"INT. STATION_%02d - NIGHT" % (beat_idx % 10),
		"",
		"AGENT_%02d" % (beat_idx % 6),
		"Opening line for beat %d." % beat_idx,
		""
	]
	var step: int = 0
	while lines.size() < target_lines:
		lines.append("Action description %d inside beat %d." % [step, beat_idx])
		lines.append("")
		lines.append("AGENT_%02d" % (beat_idx % 6))
		lines.append("Dialogue turn %d with pacing details." % step)
		lines.append("")
		step += 1
	lines.append("CUT TO:")
	lines.append("")
	return "\n".join(lines)
