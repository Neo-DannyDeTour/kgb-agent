## Unit tests and regression benchmark for FountainAutocompleteProvider base/delta split.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const FountainAutocompleteCls = preload("res://scripts/ui/fountain_autocomplete_provider.gd")
const FountainSmartFormatCls = preload("res://scripts/ui/fountain_smart_format.gd")
const FountainHighlighterCls = preload("res://scripts/ui/fountain_syntax_highlighter.gd")
const SmokeCodeEditChecksCls = preload("res://tests/smoke_codeedit_checks.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Autocomplete Base/Delta & Local-Block Test Suite ===")
	SmokeCodeEditChecksCls._test_script_code_edit_v22(_check)
	_test_provider_base_delta_split()
	_test_provider_incremental_beat_switch()
	_test_populate_code_edit_local_block()
	_test_screenplay_tab_lifecycle_and_typing()
	_test_open_beat_in_script_direct_load()
	_bench_typing_scaling_1_vs_50_beats()
	_bench_beat_switches_and_cross_chapter_jumps()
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


## Verifies base/delta separation, active-beat exclusion, and zero base rescans on delta refresh.
func _test_provider_base_delta_split() -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	var proj: Dictionary = {
		"bible": {
			"protagonist": "Elena Vance - investigator",
			"characters": "Dr. Morozov"
		},
		"script": {
			"beat_scripts": {
				"ch_1::b_1": (
					"INT. ACTIVE LAB - STORM\n\nTEMP GUARD\nHands up.\n\nWIPE TO:"
				),
				"ch_1::b_2": (
					"EXT. HARBOR DOCK - FOG\n\nCAPTAIN REED\nCast off.\n\nIRIS OUT TO:"
				)
			}
		}
	}
	var active_init: String = str((proj["script"] as Dictionary)["beat_scripts"]["ch_1::b_1"])
	prov.call(&"rebuild_base_index", proj, "ch_1::b_1", active_init)

	var chars0: Array[String] = prov.call(&"get_characters")
	var locs0: Array[String] = prov.call(&"get_locations")
	var times0: Array[String] = prov.call(&"get_times")
	var trans0: Array[String] = prov.call(&"get_transitions")
	_check(
		chars0.has("ELENA VANCE") and chars0.has("DR. MOROZOV")
		and chars0.has("CAPTAIN REED") and chars0.has("TEMP GUARD")
		and locs0.has("ACTIVE LAB") and locs0.has("HARBOR DOCK")
		and times0.has("STORM") and times0.has("FOG")
		and trans0.has("WIPE TO:") and trans0.has("IRIS OUT TO:"),
		"rebuild_base_index indexes Bible, non-active beats, and active beat delta"
	)

	var bible_before: int = int(prov.get(&"_bible_index_calls"))
	var scripts_before: int = int(prov.get(&"_beat_scripts_index_calls"))
	var updated_active: String = (
		"EXT. SUBWAY VAULT - ECLIPSE\n\nNEW INSPECTOR\nStay back.\n\nFLASH CUT TO:"
	)
	prov.call(&"update_active_beat_delta", updated_active)

	var bible_after: int = int(prov.get(&"_bible_index_calls"))
	var scripts_after: int = int(prov.get(&"_beat_scripts_index_calls"))
	_check(
		bible_after == bible_before and scripts_after == scripts_before,
		"update_active_beat_delta triggers zero _index_bible or _index_beat_scripts calls"
	)

	var chars1: Array[String] = prov.call(&"get_characters")
	var locs1: Array[String] = prov.call(&"get_locations")
	var times1: Array[String] = prov.call(&"get_times")
	var trans1: Array[String] = prov.call(&"get_transitions")
	_check(
		chars1.has("NEW INSPECTOR") and not chars1.has("TEMP GUARD")
		and locs1.has("SUBWAY VAULT") and not locs1.has("ACTIVE LAB")
		and times1.has("ECLIPSE") and not times1.has("STORM")
		and trans1.has("FLASH CUT TO:") and not trans1.has("WIPE TO:"),
		"Active beat delta adds new symbols and removes stale deleted symbols"
	)
	_check(
		chars1.has("ELENA VANCE") and chars1.has("CAPTAIN REED")
		and locs1.has("HARBOR DOCK") and times1.has("FOG")
		and trans1.has("IRIS OUT TO:"),
		"Active beat delta refresh preserves Game Bible and non-active beat symbols"
	)


## Verifies reference-counted switch_active_beat parity, shared retention, deletion, and AI cache.
func _test_provider_incremental_beat_switch() -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	var ref_prov: RefCounted = FountainAutocompleteCls.new()
	var b1_txt: String = (
		"INT. SHARED HUB - STORM\n\nELENA VANCE\nCheck.\n\nSHARED HERO\nReady.\n\n"
		+ "UNIQUE ONE\nSolo.\n\nWIPE TO:"
	)
	var b2_txt: String = (
		"INT. SHARED HUB - FOG\n\nSHARED HERO\nHere.\n\nUNIQUE TWO\nCopy.\n\nIRIS OUT TO:"
	)
	var b3_txt: String = (
		"EXT. WATCHTOWER - DAWN\n\nLOOKOUT\nAll clear.\n\nSMASH CUT TO:"
	)
	var proj: Dictionary = {
		"bible": {
			"protagonist": "Elena Vance - investigator",
			"world": "Shared Hub"
		},
		"script": {
			"beat_scripts": {
				"ch_1::b_1": b1_txt,
				"ch_1::b_2": b2_txt,
				"ch_1::b_3": b3_txt
			}
		}
	}
	# First switch_active_beat on uninitialized provider falls back to rebuild_base_index once.
	prov.call(&"switch_active_beat", proj, "ch_1::b_1", b1_txt)
	var bible_init: int = int(prov.get(&"_bible_index_calls"))
	var scripts_init: int = int(prov.get(&"_beat_scripts_index_calls"))
	_check(
		bible_init == 1 and scripts_init == 1,
		"Uninitialized switch_active_beat falls back to rebuild_base_index once"
	)

	# Switch b_1 -> b_2 -> b_3 -> b_1 with zero full rescans and exact parity vs rebuild_base_index.
	var seq: Array[Array] = [
		["ch_1::b_2", b2_txt],
		["ch_1::b_3", b3_txt],
		["ch_1::b_1", b1_txt]
	]
	var parity_ok: bool = true
	for step: Array in seq:
		var k: String = str(step[0])
		var txt: String = str(step[1])
		prov.call(&"switch_active_beat", proj, k, txt)
		ref_prov.call(&"rebuild_base_index", proj, k, txt)
		if (
			prov.call(&"get_characters") != ref_prov.call(&"get_characters")
			or prov.call(&"get_locations") != ref_prov.call(&"get_locations")
			or prov.call(&"get_times") != ref_prov.call(&"get_times")
			or prov.call(&"get_transitions") != ref_prov.call(&"get_transitions")
		):
			parity_ok = false
	_check(
		int(prov.get(&"_bible_index_calls")) == bible_init
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_init,
		"switch_active_beat performs zero _index_bible and zero _index_beat_scripts calls"
	)
	_check(
		parity_ok,
		"switch_active_beat matches full rebuild_base_index symbol lists across all switches"
	)

	# Delete symbols in active beat b_1: shared symbols (ELENA VANCE, SHARED HERO, SHARED HUB)
	# must remain from Bible / b_2, while unique symbols (UNIQUE ONE, STORM, WIPE TO:) vanish.
	prov.call(&"update_active_beat_delta", "INT. EMPTY ROOM - DAY\n\nSOLO VOICE\nHi.\n")
	var chars_del: Array[String] = prov.call(&"get_characters")
	var locs_del: Array[String] = prov.call(&"get_locations")
	var times_del: Array[String] = prov.call(&"get_times")
	var trans_del: Array[String] = prov.call(&"get_transitions")
	_check(
		chars_del.has("ELENA VANCE") and chars_del.has("SHARED HERO")
		and locs_del.has("SHARED HUB") and chars_del.has("SOLO VOICE")
		and not chars_del.has("UNIQUE ONE") and not times_del.has("STORM")
		and not trans_del.has("WIPE TO:"),
		"Deleting active-beat symbols retains shared Bible/beat symbols and drops unique ones"
	)

	# Non-active beat update (e.g. AI finished drafting on another beat) updates base without rescan.
	var ai_text: String = "EXT. SECRET PIER - ECLIPSE\n\nAI SPY\nDone.\n\nFLASH CUT TO:"
	prov.call(&"update_cached_beat", proj, "ch_1::b_3", ai_text)
	var chars_ai: Array[String] = prov.call(&"get_characters")
	var locs_ai: Array[String] = prov.call(&"get_locations")
	_check(
		chars_ai.has("AI SPY") and not chars_ai.has("LOOKOUT")
		and locs_ai.has("SECRET PIER") and not locs_ai.has("WATCHTOWER")
		and int(prov.get(&"_bible_index_calls")) == bible_init
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_init,
		"update_cached_beat updates a non-active beat in place with zero full rescans"
	)


## Verifies populate_code_edit reads only the local block and matches full-split suggestions.
func _test_populate_code_edit_local_block() -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	var proj: Dictionary = {
		"bible": {"protagonist": "Bella Bittersweet", "characters": "Josephine K, Warden"},
		"script": {
			"beat_scripts": {
				"ch_1::b_1": "EXT. ROOFTOP - RAIN\n\nWARDEN\nHold!\n\nSMASH CUT TO:"
			}
		}
	}
	prov.call(&"rebuild_index", proj)

	var edit: CodeEdit = CodeEdit.new()
	FountainSmartFormatCls.configure_code_edit(edit, FountainHighlighterCls.new())
	root.add_child(edit)

	var filler_lines: Array[String] = []
	for i: int in range(120):
		filler_lines.append("Action line %d describing rain on the street." % i)
		filler_lines.append("")
	filler_lines.append("BELLA BITTERSWEET")
	filler_lines.append("Keep your head down.")
	filler_lines.append("(wh")
	filler_lines.append("")
	filler_lines.append("EXT. RO")
	filler_lines.append("")
	filler_lines.append("EXT. ROOFTOP - R")
	filler_lines.append("")
	filler_lines.append("BELLA (V")
	filler_lines.append("")
	filler_lines.append(">SM")
	filler_lines.append("")
	filler_lines.append("jo")
	var full_text: String = "\n".join(filler_lines)
	edit.text = full_text
	var full_lines: PackedStringArray = full_text.split("\n")

	var test_cases: Array[Array] = [
		[242, 3, "(whispering)", 3],
		[244, 7, "ROOFTOP", 1],
		[246, 16, "RAIN", 1],
		[248, 8, "(V.O.)", 1],
		[250, 3, "SMASH CUT TO:", 1],
		[252, 2, "JOSEPHINE K", 1]
	]
	var all_match: bool = true
	var block_bounded: bool = true
	for tc: Array in test_cases:
		var l_idx: int = int(tc[0])
		var col: int = int(tc[1])
		var expected_disp: String = str(tc[2])
		var expected_block_sz: int = int(tc[3])
		var local_blk: PackedStringArray = prov.call(&"_extract_local_block", edit, l_idx)
		if local_blk.size() != expected_block_sz:
			block_bounded = false
		edit.set_caret_line(l_idx)
		edit.set_caret_column(col)
		var count: int = int(prov.call(&"populate_code_edit", edit, false))
		var expected_sugs: Array[Dictionary] = prov.call(&"get_suggestions", full_lines, l_idx, col)
		if count != expected_sugs.size() or not _has_display(expected_sugs, expected_disp):
			all_match = false
		var opts: Array[Dictionary] = edit.get_code_completion_options()
		if opts.size() != expected_sugs.size():
			all_match = false

	_check(block_bounded, "_extract_local_block returns only current non-blank block lines")
	_check(
		all_match,
		"populate_code_edit matches full-text get_suggestions across all Fountain contexts"
	)

	root.remove_child(edit)
	edit.free()


## Verifies ScreenplayTab keystrokes debounce delta, Ctrl+Space flushes delta, lifecycle rebuilds.
func _test_screenplay_tab_lifecycle_and_typing() -> void:
	var proj: Dictionary = _make_project_fixture(10, 20)
	var tab: Control = _instantiate_screenplay_tab(proj)
	var prov: RefCounted = tab.get(&"_autocomplete") as RefCounted
	var ac_timer: Timer = tab.get(&"_autocomplete_debounce_timer") as Timer
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit

	_check(
		ac_timer != null and ac_timer.one_shot and ac_timer.wait_time > 0.0,
		"ScreenplayTab configures one-shot _autocomplete_debounce_timer"
	)

	var bible_before: int = int(prov.get(&"_bible_index_calls"))
	var scripts_before: int = int(prov.get(&"_beat_scripts_index_calls"))
	sc_edit.text = "INT. SECRET BUNKER - MIDNIGHT\n\nAGENT ZERO\nMove in.\n\nBURN TO:"
	sc_edit.set_caret_line(2)
	sc_edit.set_caret_column(10)
	tab.call(&"_on_script_text_changed")

	_check(
		int(prov.get(&"_bible_index_calls")) == bible_before
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_before,
		"Typing in _script_edit triggers zero _index_bible or _index_beat_scripts calls"
	)
	_check(
		bool(tab.get(&"_autocomplete_delta_dirty")) and not ac_timer.is_stopped(),
		"_on_script_text_changed marks delta dirty and starts debounce timer"
	)

	tab.call(&"_on_autocomplete_debounce_timeout")
	var chars_after_db: Array[String] = prov.call(&"get_characters")
	var locs_after_db: Array[String] = prov.call(&"get_locations")
	var times_after_db: Array[String] = prov.call(&"get_times")
	var trans_after_db: Array[String] = prov.call(&"get_transitions")
	_check(
		chars_after_db.has("AGENT ZERO") and locs_after_db.has("SECRET BUNKER")
		and times_after_db.has("MIDNIGHT") and trans_after_db.has("BURN TO:")
		and int(prov.get(&"_bible_index_calls")) == bible_before
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_before,
		"Debounce timeout indexes active-beat char/loc/time/trans with zero base rescans"
	)

	sc_edit.text = "EXT. CLOCKTOWER - TWILIGHT\n\nRENAMED SPY\nGo.\n\n"
	sc_edit.set_caret_line(4)
	sc_edit.set_caret_column(0)
	tab.call(&"_on_script_text_changed")
	var ctrl_space: InputEventKey = InputEventKey.new()
	ctrl_space.pressed = true
	ctrl_space.ctrl_pressed = true
	ctrl_space.keycode = KEY_SPACE
	tab.call(&"_on_script_gui_input", ctrl_space)

	var chars_after_cs: Array[String] = prov.call(&"get_characters")
	var locs_after_cs: Array[String] = prov.call(&"get_locations")
	_check(
		not bool(tab.get(&"_autocomplete_delta_dirty")) and ac_timer.is_stopped()
		and chars_after_cs.has("RENAMED SPY") and not chars_after_cs.has("AGENT ZERO")
		and locs_after_cs.has("CLOCKTOWER") and not locs_after_cs.has("SECRET BUNKER")
		and int(prov.get(&"_bible_index_calls")) == bible_before
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_before,
		"Ctrl+Space flushes active-beat delta immediately and drops deleted entries"
	)

	sc_edit.text = "INT. TIMER CHECK - DAY\n"
	tab.call(&"_on_script_text_changed")
	tab.call(&"_stop_all_timers")
	_check(ac_timer.is_stopped(), "_stop_all_timers stops _autocomplete_debounce_timer")

	var filtered: Array = tab.get(&"_filtered_beats") as Array
	if filtered.size() > 1:
		# Reset beat 0 text back to stored script before switching so parity matches project dict.
		var b0_key: String = str(tab.call(&"_get_beat_key", filtered[0]))
		var b0_txt: String = str((proj["script"] as Dictionary)["beat_scripts"][b0_key])
		prov.call(&"update_active_beat_delta", b0_txt)
		var b_pre: int = int(prov.get(&"_bible_index_calls"))
		var s_pre: int = int(prov.get(&"_beat_scripts_index_calls"))
		tab.call(&"_load_beat_into_editor", filtered[1])
		var ref_p: RefCounted = FountainAutocompleteCls.new()
		var b1_key: String = str(tab.call(&"_get_beat_key", filtered[1]))
		var b1_txt: String = str((proj["script"] as Dictionary)["beat_scripts"][b1_key])
		ref_p.call(&"rebuild_base_index", proj, b1_key, b1_txt)
		_check(
			int(prov.get(&"_bible_index_calls")) == b_pre
			and int(prov.get(&"_beat_scripts_index_calls")) == s_pre,
			"Beat switch triggers zero _index_bible and zero _index_beat_scripts calls"
		)
		_check(
			prov.call(&"get_characters") == ref_p.call(&"get_characters")
			and prov.call(&"get_locations") == ref_p.call(&"get_locations")
			and prov.call(&"get_times") == ref_p.call(&"get_times")
			and prov.call(&"get_transitions") == ref_p.call(&"get_transitions"),
			"ScreenplayTab incremental beat switch preserves exact symbol parity"
		)

	root.remove_child(tab)
	tab.free()


## Verifies _on_open_beat_in_script loads target beat once without loading beat 0 first.
func _test_open_beat_in_script_direct_load() -> void:
	var proj: Dictionary = _make_multi_chapter_fixture(20, 15)
	var pid: String = str(proj["id"])
	var ds: Node = root.get_node_or_null("DataStore")
	var ds_cache: Dictionary = ds.get(&"_project_cache") as Dictionary
	ds_cache[pid] = proj.duplicate(true)

	var tab: Control = _instantiate_screenplay_tab(proj)
	var prov: RefCounted = tab.get(&"_autocomplete") as RefCounted
	var filtered: Array = tab.get(&"_filtered_beats") as Array
	var b0_key: String = str(tab.call(&"_get_beat_key", filtered[0]))
	var same_ch_target: Dictionary = filtered[5] as Dictionary
	var same_ch_key: String = str(tab.call(&"_get_beat_key", same_ch_target))
	var other_ch_target: Dictionary = filtered[15] as Dictionary
	var other_ch_key: String = str(tab.call(&"_get_beat_key", other_ch_target))

	# 1. Same-chapter jump: loads target beat once, beat 0 zero times, zero base rescans.
	var loads_pre: int = int(tab.get(&"_beat_load_calls"))
	var bible_pre: int = int(prov.get(&"_bible_index_calls"))
	var scripts_pre: int = int(prov.get(&"_beat_scripts_index_calls"))
	tab.call(
		&"_on_open_beat_in_script",
		pid,
		str(same_ch_target.get("chapter_id", "")),
		str(same_ch_target.get("coord", "")),
		str(same_ch_target.get("beat_uid", ""))
	)
	_check(
		int(tab.get(&"_beat_load_calls")) == loads_pre + 1
		and str(tab.get(&"_last_loaded_beat_key")) == same_ch_key
		and str(tab.get(&"_last_loaded_beat_key")) != b0_key
		and int(prov.get(&"_bible_index_calls")) == bible_pre
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_pre,
		"Same-chapter _on_open_beat_in_script loads target once, skips beat 0, zero base rescans"
	)

	# 2. Cross-chapter jump (scoped to ch_1, jumping to ch_2 without chapter_id forces reset).
	tab.set(&"_scope_chapter_id", "ch_1")
	tab.call(&"_populate_scope_options")
	tab.call(&"_rebuild_beat_list", false)
	var loads_cross: int = int(tab.get(&"_beat_load_calls"))
	var bible_cross: int = int(prov.get(&"_bible_index_calls"))
	var scripts_cross: int = int(prov.get(&"_beat_scripts_index_calls"))
	tab.call(
		&"_on_open_beat_in_script",
		pid,
		"",
		"",
		str(other_ch_target.get("beat_uid", ""))
	)
	_check(
		int(tab.get(&"_beat_load_calls")) == loads_cross + 1
		and str(tab.get(&"_last_loaded_beat_key")) == other_ch_key
		and str(tab.get(&"_scope_chapter_id")).is_empty()
		and int(prov.get(&"_bible_index_calls")) == bible_cross
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_cross,
		"Cross-chapter _on_open_beat_in_script with scope reset loads target once, skips beat 0"
	)

	# 3. External edit invalidation: updated project in DataStore triggers single base rebuild.
	var edited_proj: Dictionary = proj.duplicate(true)
	edited_proj["updated_ts"] = float(proj.get("updated_ts", 0.0)) + 5.0
	(edited_proj["bible"] as Dictionary)["characters"] = "External Added Hero"
	ds_cache[pid] = edited_proj
	var bible_ext: int = int(prov.get(&"_bible_index_calls"))
	var scripts_ext: int = int(prov.get(&"_beat_scripts_index_calls"))
	tab.call(
		&"_on_open_beat_in_script",
		pid,
		str(same_ch_target.get("chapter_id", "")),
		str(same_ch_target.get("coord", "")),
		str(same_ch_target.get("beat_uid", ""))
	)
	var chars_ext: Array[String] = prov.call(&"get_characters")
	_check(
		chars_ext.has("EXTERNAL ADDED HERO")
		and int(prov.get(&"_bible_index_calls")) == bible_ext + 1
		and int(prov.get(&"_beat_scripts_index_calls")) == scripts_ext + 1,
		"External project update invalidates cached base counts on _on_open_beat_in_script"
	)

	ds_cache.erase(pid)
	root.remove_child(tab)
	tab.free()


## Benchmarks per-keystroke typing latency on 1-beat vs 50-beat projects.
func _bench_typing_scaling_1_vs_50_beats() -> void:
	var proj_1: Dictionary = _make_project_fixture(1, 60)
	var proj_50: Dictionary = _make_project_fixture(50, 60)

	var res_1: Dictionary = _measure_keystrokes(proj_1, 100)
	var res_50: Dictionary = _measure_keystrokes(proj_50, 100)

	var full_prov: RefCounted = FountainAutocompleteCls.new()
	var active_txt: String = str((proj_50["script"] as Dictionary)["beat_scripts"]["ch_1::b_0"])
	var t_full0: int = Time.get_ticks_usec()
	for _i: int in range(100):
		full_prov.call(&"rebuild_index", proj_50, active_txt)
	var full_50_ms: float = float(Time.get_ticks_usec() - t_full0) / 1000.0

	var ms_1: float = float(res_1["ms"])
	var ms_50: float = float(res_50["ms"])
	var ratio: float = ms_50 / maxf(ms_1, 0.5)
	var speedup: float = full_50_ms / maxf(ms_50, 0.1)

	print(
		"[BENCH] Keystroke x100 (1 beat): %.2f ms | (50 beats): %.2f ms | ratio: %.2fx"
		% [ms_1, ms_50, ratio]
	)
	print(
		"[BENCH] Full rebuild_index x100 (50 beats): %.2f ms | speedup: %.1fx"
		% [full_50_ms, speedup]
	)

	_check(
		int(res_1["base_calls"]) == 0 and int(res_50["base_calls"]) == 0,
		"Zero full-project base index rebuilds during 100 keystrokes (1 and 50 beats)"
	)
	_check(
		ratio < 3.0,
		"Per-keystroke latency stays near-constant from 1 beat to 50 beats (ratio=%.2fx)" % ratio
	)
	_check(
		speedup > 5.0,
		"Debounced delta + local block is >5x faster than full rebuild_index (%.1fx)" % speedup
	)


## Benchmarks 50 beat switches and 20 cross-chapter jumps on a 50-beat, 60-line/beat project.
func _bench_beat_switches_and_cross_chapter_jumps() -> void:
	var proj_50: Dictionary = _make_project_fixture(50, 60)
	var tab_sw: Control = _instantiate_screenplay_tab(proj_50)
	var prov_sw: RefCounted = tab_sw.get(&"_autocomplete") as RefCounted
	var filtered_sw: Array = tab_sw.get(&"_filtered_beats") as Array

	var b0: int = int(prov_sw.get(&"_bible_index_calls"))
	var s0: int = int(prov_sw.get(&"_beat_scripts_index_calls"))
	var t0: int = Time.get_ticks_usec()
	for i: int in range(50):
		var target_beat: Dictionary = filtered_sw[(i + 1) % filtered_sw.size()] as Dictionary
		tab_sw.call(&"_load_beat_into_editor", target_beat)
	var sw_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var b_sw: int = int(prov_sw.get(&"_bible_index_calls")) - b0
	var s_sw: int = int(prov_sw.get(&"_beat_scripts_index_calls")) - s0
	root.remove_child(tab_sw)
	tab_sw.free()

	var proj_2ch: Dictionary = _make_multi_chapter_fixture(50, 60)
	var pid: String = str(proj_2ch["id"])
	var ds: Node = root.get_node_or_null("DataStore")
	var ds_cache: Dictionary = ds.get(&"_project_cache") as Dictionary
	ds_cache[pid] = proj_2ch.duplicate(true)

	var tab_jmp: Control = _instantiate_screenplay_tab(proj_2ch)
	var prov_jmp: RefCounted = tab_jmp.get(&"_autocomplete") as RefCounted
	var filtered_jmp: Array = tab_jmp.get(&"_filtered_beats") as Array
	var ch1_beat: Dictionary = filtered_jmp[5] as Dictionary
	var ch2_beat: Dictionary = filtered_jmp[30] as Dictionary
	tab_jmp.set(&"_scope_chapter_id", "ch_1")
	tab_jmp.call(&"_populate_scope_options")
	tab_jmp.call(&"_rebuild_beat_list", false)

	var b1: int = int(prov_jmp.get(&"_bible_index_calls"))
	var s1: int = int(prov_jmp.get(&"_beat_scripts_index_calls"))
	var loads1: int = int(tab_jmp.get(&"_beat_load_calls"))
	var t1: int = Time.get_ticks_usec()
	for j: int in range(20):
		var dest: Dictionary = ch2_beat if (j % 2 == 0) else ch1_beat
		tab_jmp.call(
			&"_on_open_beat_in_script",
			pid,
			str(dest.get("chapter_id", "")),
			str(dest.get("coord", "")),
			str(dest.get("beat_uid", ""))
		)
	var jmp_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	var b_jmp: int = int(prov_jmp.get(&"_bible_index_calls")) - b1
	var s_jmp: int = int(prov_jmp.get(&"_beat_scripts_index_calls")) - s1
	var loads_jmp: int = int(tab_jmp.get(&"_beat_load_calls")) - loads1

	ds_cache.erase(pid)
	root.remove_child(tab_jmp)
	tab_jmp.free()

	print(
		"[BENCH] 50 beat switches (50 beats x 60 lines): %.2f ms | bible=%d | beat_scripts=%d"
		% [sw_ms, b_sw, s_sw]
	)
	print(
		"[BENCH] 20 cross-chapter jumps (50x60): %.2f ms | loads=%d | bible=%d | beat_scripts=%d"
		% [jmp_ms, loads_jmp, b_jmp, s_jmp]
	)
	_check(
		b_sw == 0 and s_sw == 0,
		"50 beat switches trigger zero _index_bible and zero _index_beat_scripts calls"
	)
	_check(
		loads_jmp == 20 and b_jmp == 0 and s_jmp == 0,
		"20 cross-chapter jumps load exactly 20 beats with zero base index rescans"
	)


func _measure_keystrokes(proj: Dictionary, iterations: int) -> Dictionary:
	var tab: Control = _instantiate_screenplay_tab(proj)
	var prov: RefCounted = tab.get(&"_autocomplete") as RefCounted
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var last_line: int = maxi(0, sc_edit.get_line_count() - 1)
	sc_edit.set_caret_line(last_line)
	sc_edit.set_caret_column(sc_edit.get_line(last_line).length())

	# Warm up once before timing.
	tab.call(&"_on_script_text_changed")
	var base_before: int = int(prov.get(&"_bible_index_calls")) + int(
		prov.get(&"_beat_scripts_index_calls")
	)

	var t0: int = Time.get_ticks_usec()
	for i: int in range(iterations):
		var probe: String = "EL" if (i % 2 == 0) else "EXT. LOC"
		sc_edit.set_line(last_line, probe)
		sc_edit.set_caret_line(last_line)
		sc_edit.set_caret_column(probe.length())
		tab.call(&"_on_script_text_changed")
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var base_after: int = int(prov.get(&"_bible_index_calls")) + int(
		prov.get(&"_beat_scripts_index_calls")
	)

	root.remove_child(tab)
	tab.free()
	return {"ms": elapsed_ms, "base_calls": base_after - base_before}


func _instantiate_screenplay_tab(proj: Dictionary) -> Control:
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var tab: Control = (sc_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.set(&"_project", proj)
	tab.set(&"_scope_chapter_id", "")
	tab.call(&"_populate_scope_options")
	tab.call(&"_rebuild_beat_list", false)
	return tab


func _make_project_fixture(beat_count: int, lines_per_beat: int) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ac_bench_%d" % beat_count, "Autocomplete Bench", "Ch 1"
	)
	proj["bible"] = {
		"protagonist": "Elena Vance - detective",
		"characters": "Josephine K, Mechanic Orlov, Warden, Inspector Hale"
	}
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	for i: int in range(beat_count):
		var uid: String = "b_%d" % i
		var coord: String = "a0_r%d_c%d" % [i / 12, i % 12]
		cells[coord] = {
			"beat_uid": uid,
			"seq_code": "%04d" % ((i + 1) * 10),
			"custom_title": "Beat %d" % i,
			"beat_ids": [1]
		}
		bs["ch_1::" + uid] = _build_beat_script(i, lines_per_beat)
	return proj


func _make_multi_chapter_fixture(beat_count: int, lines_per_beat: int) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ac_bench_2ch_%d" % beat_count, "Autocomplete Bench 2Ch", "Ch 1"
	)
	proj["bible"] = {
		"protagonist": "Elena Vance - detective",
		"characters": "Josephine K, Mechanic Orlov, Warden, Inspector Hale"
	}
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2", 3, 5, 12)
	(proj["chapters"] as Array).append(ch2)
	var ch1: Dictionary = (proj["chapters"] as Array)[0] as Dictionary
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"] as Dictionary
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"] as Dictionary
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"] as Dictionary
	var half: int = beat_count / 2
	for i: int in range(beat_count):
		var in_ch2: bool = i >= half
		var local_i: int = (i - half) if in_ch2 else i
		var ch_id: String = "ch_2" if in_ch2 else "ch_1"
		var uid: String = "b_%d" % i
		var coord: String = "a0_r%d_c%d" % [local_i / 12, local_i % 12]
		var target_cells: Dictionary = cells2 if in_ch2 else cells1
		target_cells[coord] = {
			"beat_uid": uid,
			"seq_code": "%04d" % ((local_i + 1) * 10),
			"custom_title": "Beat %d" % i,
			"beat_ids": [1]
		}
		bs[ch_id + "::" + uid] = _build_beat_script(i, lines_per_beat)
	return proj


func _build_beat_script(beat_idx: int, target_lines: int) -> String:
	var loc_slot: int = beat_idx % 8
	var char_slot: int = beat_idx % 8
	var lines: Array[String] = [
		"INT. LOCATION_%02d - NIGHT" % loc_slot,
		"",
		"CHARACTER_%02d" % char_slot,
		"Opening line for beat %d." % beat_idx,
		""
	]
	var step: int = 0
	while lines.size() < target_lines:
		lines.append("Action description %d inside beat %d." % [step, beat_idx])
		lines.append("")
		lines.append("CHARACTER_%02d" % char_slot)
		lines.append("Dialogue turn %d with pacing details." % step)
		lines.append("")
		step += 1
	lines.append("CUT TO:")
	lines.append("")
	return "\n".join(lines)


func _has_display(items: Array[Dictionary], expected: String) -> bool:
	for item: Dictionary in items:
		if str(item.get("display", "")) == expected:
			return true
	return false
