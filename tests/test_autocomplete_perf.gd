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
	_test_populate_code_edit_local_block()
	_test_screenplay_tab_lifecycle_and_typing()
	_bench_typing_scaling_1_vs_50_beats()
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
		var b_pre: int = int(prov.get(&"_bible_index_calls"))
		tab.call(&"_load_beat_into_editor", filtered[1])
		_check(
			int(prov.get(&"_bible_index_calls")) == b_pre + 1,
			"Beat switch rebuilds project base index once"
		)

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
