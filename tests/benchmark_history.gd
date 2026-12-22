## Headless Godot benchmark comparing monolithic history vs per-snapshot HistoryManager.
extends SceneTree

## HistoryManager class preload.
const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")

## Number of push_snapshot operations benchmarked.
const PUSH_COUNT: int = 50

## Number of navigation (undo/redo/jump_to) operations benchmarked.
const NAV_COUNT: int = 50

## Maximum allowed bytes written per navigation operation (`O(1)` guardrail).
const MAX_NAV_BYTES_PER_OP: int = 10240

## Temporary project ID for optimized HistoryManager benchmark.
const OPT_PROJ_ID: String = "__bench_history_opt"

## Temporary file path for baseline monolithic history benchmark.
const BASE_HIST_PATH: String = "user://history/__bench_history_base.history.json"


## Runs baseline and optimized benchmarks immediately on startup and exits with status code.
func _initialize() -> void:
	var ok: bool = _run_benchmark()
	quit(0 if ok else 1)


## Executes baseline vs optimized history benchmarks on a ~200 KB synthetic project.
func _run_benchmark() -> bool:
	var project: Dictionary = _build_synthetic_project_200kb()
	var single_compact_bytes: int = JSON.stringify(project).to_utf8_buffer().size()
	print("=== HistoryManager Benchmark (project size: %d bytes) ===" % single_compact_bytes)

	var base_res: Dictionary = _run_baseline_monolithic(project)
	var opt_res: Dictionary = _run_optimized_per_snapshot(project)

	var base_push_ms: float = float(base_res.get("push_ms", 0.0))
	var base_nav_ms: float = float(base_res.get("nav_ms", 0.0))
	var base_push_bytes: int = int(base_res.get("push_bytes", 0))
	var base_nav_bytes: int = int(base_res.get("nav_bytes", 0))

	var opt_push_main_ms: float = float(opt_res.get("push_main_ms", 0.0))
	var opt_push_total_ms: float = float(opt_res.get("push_total_ms", 0.0))
	var opt_nav_ms: float = float(opt_res.get("nav_ms", 0.0))
	var opt_push_bytes: int = int(opt_res.get("push_bytes", 0))
	var opt_nav_bytes: int = int(opt_res.get("nav_bytes", 0))
	var nav_untouched: bool = bool(opt_res.get("nav_untouched", false))

	var opt_push_avg_bytes: int = opt_push_bytes / PUSH_COUNT
	var opt_nav_avg_bytes: int = opt_nav_bytes / NAV_COUNT
	var base_push_avg_bytes: int = base_push_bytes / PUSH_COUNT
	var base_nav_avg_bytes: int = base_nav_bytes / NAV_COUNT

	print("[Baseline Monolithic] 50 pushes: %.2f ms, total=%d B (avg %d B/op)" % [
		base_push_ms, base_push_bytes, base_push_avg_bytes
	])
	print("[Baseline Monolithic] 50 navs:   %.2f ms, total=%d B (avg %d B/op)" % [
		base_nav_ms, base_nav_bytes, base_nav_avg_bytes
	])
	print("[Optimized Split]     50 pushes: %.2f ms main (%.2f ms w/flush), %d B (%d B/op)" % [
		opt_push_main_ms, opt_push_total_ms, opt_push_bytes, opt_push_avg_bytes
	])
	print("[Optimized Split]     50 navs:   %.2f ms, total=%d B (avg %d B/op)" % [
		opt_nav_ms, opt_nav_bytes, opt_nav_avg_bytes
	])

	var checks_ok: bool = true
	checks_ok = _assert_check(
		single_compact_bytes >= 180000 and single_compact_bytes <= 260000,
		"Synthetic project size ~200 KB (got %d B)" % single_compact_bytes
	) and checks_ok
	checks_ok = _assert_check(
		opt_push_avg_bytes <= int(float(single_compact_bytes) * 1.15),
		"Optimized push avg bytes O(S) <= 1.15x snapshot (%d B <= %d B)" % [
			opt_push_avg_bytes, int(float(single_compact_bytes) * 1.15)
		]
	) and checks_ok
	checks_ok = _assert_check(
		opt_push_bytes * 10 < base_push_bytes,
		"Optimized 50-push bytes < 10%% of baseline (%d B vs %d B)" % [
			opt_push_bytes, base_push_bytes
		]
	) and checks_ok
	checks_ok = _assert_check(
		opt_nav_avg_bytes < MAX_NAV_BYTES_PER_OP,
		"Optimized nav avg bytes O(1) < 10 KB (%d B)" % opt_nav_avg_bytes
	) and checks_ok
	checks_ok = _assert_check(
		nav_untouched,
		"All snap_<seq>.json files remained untouched across 50 nav operations"
	) and checks_ok

	return checks_ok


## Simulates legacy monolithic history (tab-indented full rewrite on every push and nav).
func _run_baseline_monolithic(base_project: Dictionary) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://history"))
	var entries: Array[Dictionary] = []
	var current_index: int = -1
	var push_bytes: int = 0
	var nav_bytes: int = 0

	var t0: int = Time.get_ticks_usec()
	for i: int in range(PUSH_COUNT):
		var snap: Dictionary = base_project.duplicate(true)
		snap["revision"] = i
		entries.append({
			"label": "Edit %d" % i,
			"time_str": "12:00:00",
			"ts": float(i),
			"snapshot": snap
		})
		while entries.size() > HistoryManagerCls.MAX_ENTRIES:
			entries.remove_at(0)
		current_index = entries.size() - 1
		push_bytes += _write_monolithic_file(BASE_HIST_PATH, current_index, entries)
	var t1: int = Time.get_ticks_usec()

	var t2: int = Time.get_ticks_usec()
	for i: int in range(NAV_COUNT):
		if i % 3 == 0 and current_index > 0:
			current_index -= 1
		elif i % 3 == 1 and current_index < entries.size() - 1:
			current_index += 1
		else:
			current_index = (i * 7) % entries.size()
		nav_bytes += _write_monolithic_file(BASE_HIST_PATH, current_index, entries)
	var t3: int = Time.get_ticks_usec()

	if FileAccess.file_exists(BASE_HIST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BASE_HIST_PATH))

	return {
		"push_ms": float(t1 - t0) / 1000.0,
		"nav_ms": float(t3 - t2) / 1000.0,
		"push_bytes": push_bytes,
		"nav_bytes": nav_bytes
	}


## Benchmarks the optimized per-snapshot HistoryManager for 50 pushes + 50 nav operations.
func _run_optimized_per_snapshot(base_project: Dictionary) -> Dictionary:
	var hm: HistoryManagerCls = HistoryManagerCls.new()
	hm.delete_for_project(OPT_PROJ_ID)
	hm.load_for_project(OPT_PROJ_ID, {})

	var hist_dir: String = "user://history/%s" % OPT_PROJ_ID
	var index_path: String = "%s/index.json" % hist_dir
	var push_bytes: int = 0
	var nav_bytes: int = 0

	var t0: int = Time.get_ticks_usec()
	for i: int in range(PUSH_COUNT):
		var snap: Dictionary = base_project.duplicate(true)
		snap["revision"] = i
		hm.push_snapshot("Edit %d" % i, snap)
		push_bytes += _get_file_size(index_path)
	var t_main: int = Time.get_ticks_usec()
	hm.flush()
	var t1: int = Time.get_ticks_usec()

	var snap_files: Array[String] = _list_snap_files(hist_dir)
	for f: String in snap_files:
		push_bytes += _get_file_size("%s/%s" % [hist_dir, f])

	var mtimes_before: Dictionary = {}
	for f: String in snap_files:
		mtimes_before[f] = FileAccess.get_modified_time("%s/%s" % [hist_dir, f])

	var t2: int = Time.get_ticks_usec()
	for i: int in range(NAV_COUNT):
		if i % 3 == 0 and hm.can_undo():
			hm.undo()
		elif i % 3 == 1 and hm.can_redo():
			hm.redo()
		else:
			hm.jump_to((i * 7) % PUSH_COUNT)
		nav_bytes += _get_file_size(index_path)
	var t3: int = Time.get_ticks_usec()

	var snap_files_after: Array[String] = _list_snap_files(hist_dir)
	var mtimes_after: Dictionary = {}
	for f: String in snap_files_after:
		mtimes_after[f] = FileAccess.get_modified_time("%s/%s" % [hist_dir, f])
	var nav_untouched: bool = (
		snap_files_after == snap_files
		and mtimes_after == mtimes_before
		and not HistoryManagerCls._pending_tasks_by_project.has(OPT_PROJ_ID)
	)

	hm.delete_for_project(OPT_PROJ_ID)
	return {
		"push_main_ms": float(t_main - t0) / 1000.0,
		"push_total_ms": float(t1 - t0) / 1000.0,
		"nav_ms": float(t3 - t2) / 1000.0,
		"push_bytes": push_bytes,
		"nav_bytes": nav_bytes,
		"nav_untouched": nav_untouched
	}


## Writes a legacy tab-indented monolithic history payload and returns bytes written.
func _write_monolithic_file(
	path: String, current_index: int, entries: Array[Dictionary]
) -> int:
	var payload: Dictionary = {
		"project_id": "__bench_history_base",
		"current_index": current_index,
		"entries": entries
	}
	var text: String = JSON.stringify(payload, "\t")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return 0
	file.store_string(text)
	file.close()
	return text.to_utf8_buffer().size()


## Builds a deterministic ~200 KB multi-chapter project dictionary.
func _build_synthetic_project_200kb() -> Dictionary:
	var chapters: Array[Dictionary] = []
	var beat_scripts: Dictionary = {}
	var filler: String = (
		"INT. SUBTERRANEAN HYDRO STATION - NIGHT\n"
		+ "Water pours down rusted turbine shafts as the pressure gauge redlines.\n"
		+ "VOLKOV\nHold the bulkhead valve steady until the auxiliary pump catches.\n"
	)
	for ch_idx: int in range(1, 8):
		var cells: Dictionary = {}
		for act: int in range(3):
			for row: int in range(4):
				for col: int in range(3):
					var coord: String = "a%d_r%d_c%d" % [act, row, col]
					var uid: String = "b_%d_%d_%d_%d" % [ch_idx, act, row, col]
					var notes_body: String = "%sBeat %s pacing note for chapter %d." % [
						filler, uid, ch_idx
					]
					cells[coord] = {
						"beat_uid": uid,
						"seq_code": "%02d%02d" % [ch_idx, act * 12 + row * 3 + col],
						"custom_title": "Sequence %s" % uid,
						"beat_ids": [(act + row + col) % 55 + 1],
						"notes": notes_body,
						"locked": false
					}
					beat_scripts["ch_%d::%s" % [ch_idx, uid]] = notes_body + "\n" + filler
		chapters.append({
			"id": "ch_%d" % ch_idx,
			"title": "Chapter %d - Sector %d" % [ch_idx, ch_idx],
			"mission": "Stabilize reactor sector %d before floodgate failure." % ch_idx,
			"matrix": {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": cells}
		})
	return {
		"id": OPT_PROJ_ID,
		"schema_version": 2,
		"title": "Benchmark Multi-Chapter Project",
		"revision": 0,
		"bible": {
			"world": "Flooded industrial megastructure.",
			"characters": "Volkov, Josephine K, Orlov",
			"items": "Brass Valve Key, Signal Flare, Harpoon"
		},
		"chapters": chapters,
		"script": {"beat_scripts": beat_scripts}
	}


## Lists sorted `snap_*.json` filenames inside `dir_path`.
func _list_snap_files(dir_path: String) -> Array[String]:
	var files: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return files
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.begins_with("snap_") and entry.ends_with(".json"):
			files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


## Returns file size in bytes, or 0 if file does not exist.
func _get_file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var sz: int = file.get_length()
	file.close()
	return sz


## Prints a pass/fail line and returns `condition`.
func _assert_check(condition: bool, label: String) -> bool:
	if condition:
		print("[PASS] %s" % label)
		return true
	push_error("[FAIL] %s" % label)
	return false
