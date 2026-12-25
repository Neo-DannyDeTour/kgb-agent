## Headless benchmark and coalescing check for hidden vs visible HistoryTab refreshes.
extends SceneTree

## Number of saved edits to benchmark while HistoryTab is mounted and hidden.
const EDIT_COUNT: int = 30

## Temporary project IDs used by this benchmark.
const BENCH_PROJ_A: String = "__bench_hist_tab_a"
const BENCH_PROJ_B: String = "__bench_hist_tab_b"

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


## Runs the hidden-edit latency benchmark and visible-tab signal coalescing check.
func _run_all() -> void:
	var data_store: Node = root.get_node_or_null("DataStore")
	if data_store == null:
		push_error("[FAIL] DataStore autoload missing")
		_done = true
		quit(1)
		return

	var prev_active: String = str(data_store.get(&"active_project_id"))
	var prev_lang: String = str(data_store.get(&"language"))
	var all_ok: bool = true

	var proj_a: Dictionary = _build_project(BENCH_PROJ_A, "History Tab Bench A")
	var proj_b: Dictionary = _build_project(BENCH_PROJ_B, "History Tab Bench B")
	data_store.call(&"delete_project", BENCH_PROJ_A)
	data_store.call(&"delete_project", BENCH_PROJ_B)
	data_store.call(&"save_project", BENCH_PROJ_A, proj_a, "", "")
	data_store.call(&"save_project", BENCH_PROJ_B, proj_b, "", "")
	data_store.call(&"set_active_project", BENCH_PROJ_A)

	var tab_container: TabContainer = TabContainer.new()
	var editor_tab: Control = Control.new()
	editor_tab.name = "BeatStudio"
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Control = packed.instantiate() as Control
	htab.name = "History"
	tab_container.add_child(editor_tab)
	tab_container.add_child(htab)
	root.add_child(tab_container)

	# Visit History tab once (so it initializes and pins a selected snapshot), then switch away.
	tab_container.current_tab = 1
	await process_frame
	htab.call(&"select_snapshot_for_preview", 0)
	tab_container.current_tab = 0
	await process_frame

	var rc_before_hidden: Variant = htab.get(&"_refresh_count")
	var t0: int = Time.get_ticks_usec()
	for i: int in range(1, EDIT_COUNT + 1):
		_mutate_project_beats(proj_a, i)
		data_store.call(&"save_project", BENCH_PROJ_A, proj_a, "Edit %d" % i, "beat_studio")
	var t1: int = Time.get_ticks_usec()
	await process_frame
	var rc_after_hidden: Variant = htab.get(&"_refresh_count")

	var total_ms: float = float(t1 - t0) / 1000.0
	var avg_ms: float = total_ms / float(EDIT_COUNT)
	print("=== Hidden HistoryTab Edit Benchmark (%d saved edits) ===" % EDIT_COUNT)
	print("Total main-thread edit time: %.2f ms (avg %.2f ms/edit)" % [total_ms, avg_ms])

	if rc_before_hidden is int and rc_after_hidden is int:
		var hidden_refreshes: int = int(rc_after_hidden) - int(rc_before_hidden)
		print("Hidden _refresh_timeline() calls: %d" % hidden_refreshes)
		all_ok = _check(
			hidden_refreshes == 0,
			"Zero HistoryTab refreshes during %d hidden edits (got %d)" % [
				EDIT_COUNT, hidden_refreshes
			]
		) and all_ok

	# Switch back to HistoryTab and verify it flushes once with latest diff.
	var t_show0: int = Time.get_ticks_usec()
	tab_container.current_tab = 1
	var t_show1: int = Time.get_ticks_usec()
	var show_ms: float = float(t_show1 - t_show0) / 1000.0
	print("Show HistoryTab flush time: %.2f ms" % show_ms)

	var rich: RichTextLabel = htab.find_child("DiffRichText", true, false) as RichTextLabel
	all_ok = _check(
		rich != null and rich.text.contains("EDIT_REV_%d" % EDIT_COUNT),
		"Returning to HistoryTab renders latest diff on first visible frame"
	) and all_ok

	if rc_after_hidden is int:
		var rc_after_show: int = int(htab.get(&"_refresh_count"))
		var show_refreshes: int = rc_after_show - int(rc_after_hidden)
		all_ok = _check(
			show_refreshes == 1,
			"Showing dirty HistoryTab runs exactly 1 refresh (got %d)" % show_refreshes
		) and all_ok

		# Verify visible project switch coalesces project_opened + history_changed into 1 refresh.
		data_store.call(&"set_active_project", BENCH_PROJ_B)
		await process_frame
		var rc_after_switch: int = int(htab.get(&"_refresh_count"))
		var switch_refreshes: int = rc_after_switch - rc_after_show
		all_ok = _check(
			switch_refreshes == 1,
			"Visible set_active_project coalesces to 1 refresh (got %d)" % switch_refreshes
		) and all_ok

	# Cleanup.
	root.remove_child(tab_container)
	tab_container.free()
	data_store.call(&"delete_project", BENCH_PROJ_A)
	data_store.call(&"delete_project", BENCH_PROJ_B)
	data_store.call(&"set_active_project", prev_active)
	data_store.set(&"language", prev_lang)

	_done = true
	quit(0 if all_ok else 1)


## Builds a deterministic multi-chapter project with substantial screenplay text per beat.
func _build_project(pid: String, title: String) -> Dictionary:
	var chapters: Array[Dictionary] = []
	var beat_scripts: Dictionary = {}
	var lines: PackedStringArray = PackedStringArray()
	for ln: int in range(18):
		lines.append("LINE %02d: INT. BUNKER CORRIDOR - NIGHT — Agents inspect the console." % ln)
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
			"matrix": {"act_count": 2, "cols_per_act": 2, "rows": 3, "cells": cells}
		})
	return {
		"id": pid,
		"schema_version": 2,
		"title": title,
		"bible": {"world": "Cold War facility", "characters": "Volkov", "items": "Keycard"},
		"chapters": chapters,
		"script": {"beat_scripts": beat_scripts}
	}


## Mutates several beats in `proj` to simulate realistic screenplay/beat edits on revision `rev`.
func _mutate_project_beats(proj: Dictionary, rev: int) -> void:
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	var keys: Array = bs.keys()
	var count: int = mini(6, keys.size())
	for k_idx: int in range(count):
		var key: String = str(keys[(rev + k_idx) % keys.size()])
		var prev_text: String = str(bs.get(key, ""))
		bs[key] = "%s\nEDIT_REV_%d beat update %d." % [prev_text, rev, k_idx]


## Prints a pass/fail line and returns `condition`.
func _check(condition: bool, label: String) -> bool:
	if condition:
		print("[PASS] %s" % label)
		return true
	push_error("[FAIL] %s" % label)
	return false
