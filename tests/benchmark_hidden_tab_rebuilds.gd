## Headless benchmark for hidden-tab rebuild gating across all six workspace tabs.
extends SceneTree

## Number of project, chapter, and language switch cycles to measure while all six tabs are hidden.
const SWITCH_CYCLES: int = 12

## Temporary project IDs used by this benchmark.
const BENCH_PROJ_A: String = "__bench_hidden_tabs_a"
const BENCH_PROJ_B: String = "__bench_hidden_tabs_b"

var _started: bool = false
var _done: bool = false


## Waits for autoloads to initialize, then runs the async benchmark coroutine once.
func _process(_delta: float) -> bool:
	if _done:
		return true
	if not _started:
		_started = true
		_run_all()
	return false


## Mounts all six tabs alongside a neutral tab, visits each once, then benchmarks hidden switches.
func _run_all() -> void:
	var data_store: Node = root.get_node_or_null("DataStore")
	var events: Node = root.get_node_or_null("Events")
	if data_store == null or events == null:
		push_error("[FAIL] DataStore or Events autoload missing")
		_done = true
		quit(1)
		return

	var prev_active: String = str(data_store.get(&"active_project_id"))
	var prev_lang: String = str(data_store.get(&"language"))
	var all_ok: bool = true

	var proj_a: Dictionary = _build_project(BENCH_PROJ_A, "Hidden Tabs Bench A")
	var proj_b: Dictionary = _build_project(BENCH_PROJ_B, "Hidden Tabs Bench B")
	data_store.call(&"delete_project", BENCH_PROJ_A)
	data_store.call(&"delete_project", BENCH_PROJ_B)
	data_store.call(&"save_project", BENCH_PROJ_A, proj_a, "", "")
	data_store.call(&"save_project", BENCH_PROJ_B, proj_b, "", "")
	data_store.call(&"set_language", "en")
	data_store.call(&"set_active_project", BENCH_PROJ_A)

	var tab_container: TabContainer = TabContainer.new()
	var neutral_tab: Control = Control.new()
	neutral_tab.name = "Neutral"
	tab_container.add_child(neutral_tab)

	var scene_specs: Array[Dictionary] = [
		{"name": "RefBoard", "path": "res://scenes/tabs/ref_board_tab.tscn"},
		{"name": "BeatStudio", "path": "res://scenes/tabs/beat_studio_tab.tscn"},
		{"name": "Screenplay", "path": "res://scenes/tabs/screenplay_tab.tscn"},
		{"name": "Frameworks", "path": "res://scenes/tabs/frameworks_lessons_tab.tscn"},
		{"name": "ProppLab", "path": "res://scenes/tabs/propp_lab_tab.tscn"},
		{"name": "AISettings", "path": "res://scenes/tabs/ai_settings_tab.tscn"}
	]
	var tabs: Dictionary = {}
	for spec: Dictionary in scene_specs:
		var packed: PackedScene = ResourceLoader.load(str(spec["path"])) as PackedScene
		var tab: Control = packed.instantiate() as Control
		tab.name = str(spec["name"])
		tab_container.add_child(tab)
		tabs[str(spec["name"])] = tab

	root.add_child(tab_container)
	await process_frame

	# Visit each of the six tabs once (populating sub-views on Frameworks/Propp), then switch away.
	for i: int in range(1, scene_specs.size() + 1):
		tab_container.current_tab = i
		await process_frame
	var fw_tab: Control = tabs["Frameworks"] as Control
	for sv: int in range(5):
		fw_tab.call(&"_switch_sub_view", sv, false)
	var propp_tab: Control = tabs["ProppLab"] as Control
	for sv: int in range(3):
		propp_tab.call(&"_switch_sub_view", sv)
	var script_tab: Control = tabs["Screenplay"] as Control
	script_tab.set(&"_scope_chapter_id", "ch_1")

	# Switch to the neutral tab so all six tabs are mounted and hidden.
	tab_container.current_tab = 0
	await process_frame

	var before_counts: Dictionary = _snapshot_counts(tabs)
	var ds_loads_before: int = int(data_store.get(&"_project_load_count"))

	var t_proj0: int = Time.get_ticks_usec()
	for i: int in range(SWITCH_CYCLES):
		var target_pid: String = BENCH_PROJ_B if (i % 2 == 0) else BENCH_PROJ_A
		data_store.call(&"set_active_project", target_pid)
	var t_proj1: int = Time.get_ticks_usec()

	var t_ch0: int = Time.get_ticks_usec()
	var active_pid: String = str(data_store.get(&"active_project_id"))
	for i: int in range(SWITCH_CYCLES):
		var target_ch: String = "ch_%d" % ((i % 4) + 1)
		events.emit_signal(&"active_chapter_changed", active_pid, target_ch)
	var t_ch1: int = Time.get_ticks_usec()

	var t_lang0: int = Time.get_ticks_usec()
	for i: int in range(SWITCH_CYCLES):
		var target_lang: String = "ru" if (i % 2 == 0) else "en"
		data_store.call(&"set_language", target_lang)
	var t_lang1: int = Time.get_ticks_usec()

	await process_frame
	var after_counts: Dictionary = _snapshot_counts(tabs)
	var ds_loads_after: int = int(data_store.get(&"_project_load_count"))

	var proj_ms: float = float(t_proj1 - t_proj0) / 1000.0
	var ch_ms: float = float(t_ch1 - t_ch0) / 1000.0
	var lang_ms: float = float(t_lang1 - t_lang0) / 1000.0
	var total_ms: float = proj_ms + ch_ms + lang_ms
	# Note: DataStore.set_active_project calls load_project once per switch for HistoryManager.
	var hidden_tab_ds_loads: int = (ds_loads_after - ds_loads_before) - SWITCH_CYCLES

	print("=== Hidden 6-Tab Switch Benchmark (%d cycles each) ===" % SWITCH_CYCLES)
	print("Project switches : %.2f ms (avg %.2f ms/switch)" % [
		proj_ms, proj_ms / float(SWITCH_CYCLES)
	])
	print("Chapter switches : %.2f ms (avg %.2f ms/switch)" % [
		ch_ms, ch_ms / float(SWITCH_CYCLES)
	])
	print("Language switches: %.2f ms (avg %.2f ms/switch)" % [
		lang_ms, lang_ms / float(SWITCH_CYCLES)
	])
	print("Total hidden time: %.2f ms" % total_ms)
	print("Hidden-tab DataStore.load_project() calls: %d" % hidden_tab_ds_loads)

	all_ok = _check(
		hidden_tab_ds_loads == 0,
		"Zero hidden-tab DataStore.load_project() calls (got %d)" % hidden_tab_ds_loads
	) and all_ok

	for key: String in after_counts.keys():
		var delta: int = int(after_counts[key]) - int(before_counts.get(key, 0))
		print("  counter %-30s delta=%d" % [key, delta])
		all_ok = _check(
			delta == 0,
			"Zero off-screen rebuilds for %s (got %d)" % [key, delta]
		) and all_ok

	var ref_tab: Control = tabs["RefBoard"] as Control
	all_ok = _check(
		not ref_tab.is_processing(),
		"RefBoardTab._process() stays disabled while hidden"
	) and all_ok

	# Now visit each tab once and measure single-flush show time.
	var t_show0: int = Time.get_ticks_usec()
	for i: int in range(1, scene_specs.size() + 1):
		tab_container.current_tab = i
	var t_show1: int = Time.get_ticks_usec()
	await process_frame
	print("Single-flush show time (all 6 tabs): %.2f ms" % (float(t_show1 - t_show0) / 1000.0))

	# Cleanup.
	root.remove_child(tab_container)
	tab_container.free()
	data_store.call(&"delete_project", BENCH_PROJ_A)
	data_store.call(&"delete_project", BENCH_PROJ_B)
	data_store.call(&"set_language", prev_lang)
	data_store.call(&"set_active_project", prev_active)

	_done = true
	quit(0 if all_ok else 1)


## Reads optional telemetry counters from each mounted tab.
func _snapshot_counts(tabs: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var specs: Array[Array] = [
		["RefBoard", &"_refresh_count"],
		["RefBoard", &"_locale_refresh_count"],
		["BeatStudio", &"_project_load_ui_count"],
		["BeatStudio", &"_chapter_load_ui_count"],
		["BeatStudio", &"_locale_refresh_count"],
		["Screenplay", &"_reload_count"],
		["Screenplay", &"_locale_refresh_count"],
		["Frameworks", &"_locale_refresh_count"],
		["ProppLab", &"_locale_refresh_count"],
		["AISettings", &"_locale_refresh_count"]
	]
	for pair: Array in specs:
		var tab_name: String = str(pair[0])
		var prop: StringName = pair[1] as StringName
		var tab: Control = tabs[tab_name] as Control
		var val: Variant = tab.get(prop)
		if val is int:
			out["%s.%s" % [tab_name, String(prop)]] = int(val)
	return out


## Builds a deterministic multi-chapter project with populated beats, scripts, and ref board items.
func _build_project(pid: String, title: String) -> Dictionary:
	var chapters: Array[Dictionary] = []
	var beat_scripts: Dictionary = {}
	var lines: PackedStringArray = PackedStringArray()
	for ln: int in range(10):
		lines.append("LINE %02d: INT. BUNKER CORRIDOR - NIGHT -- Agents inspect the console." % ln)
	var base_body: String = "\n".join(lines)

	for ch_idx: int in range(1, 5):
		var cells: Dictionary = {}
		for act: int in range(2):
			for row: int in range(3):
				for col: int in range(2):
					var coord: String = "a%d_r%d_c%d" % [act, row, col]
					var uid: String = "b_%d_%d_%d_%d" % [ch_idx, act, row, col]
					cells[coord] = {
						"beat_uid": uid,
						"seq_code": "%02d%02d" % [ch_idx, act * 6 + row * 2 + col],
						"custom_title": "Beat %s" % uid,
						"beat_ids": [(act + row + col) % 55 + 1],
						"notes": base_body,
						"locked": false
					}
					beat_scripts["ch_%d::%s" % [ch_idx, uid]] = base_body
		chapters.append({
			"id": "ch_%d" % ch_idx,
			"title": "Chapter %d" % ch_idx,
			"mission": "Objective %d" % ch_idx,
			"matrix": {"act_count": 2, "cols_per_act": 2, "rows": 3, "cells": cells},
			"ref_board": {
				"view_offset": [10.0 * ch_idx, 20.0 * ch_idx],
				"zoom": 1.0,
				"cards": [],
				"groups": [],
				"media_refs": []
			}
		})
	return {
		"id": pid,
		"schema_version": 2,
		"title": title,
		"active_chapter_id": "ch_1",
		"bible": {"world": "Cold War facility", "characters": "Volkov", "items": "Keycard"},
		"chapters": chapters,
		"script": {"beat_scripts": beat_scripts}
	}


## Prints a pass/fail line and returns `condition`.
func _check(condition: bool, label: String) -> bool:
	if condition:
		print("[PASS] %s" % label)
		return true
	push_error("[FAIL] %s" % label)
	return false
