## Headless benchmark comparing synchronous baseline vs async coalesced DataStore.save_project.
extends SceneTree

const AtomicJsonWriterCls = preload("res://scripts/data/atomic_json_writer.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

const SAVE_COUNT: int = 20

var _data_store: Node = null
var _ran: bool = false


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		var ok: bool = _run_benchmark()
		quit(0 if ok else 1)
	return false


func _run_benchmark() -> bool:
	if _data_store == null:
		push_error("[FAIL] DataStore autoload not found")
		return false

	var created: Dictionary = _data_store.call(&"create_project", "BenchSave200KB") as Dictionary
	var pid: String = str(created.get("id", ""))
	var file_path: String = str(_data_store.call(&"_get_project_path", pid))
	var project: Dictionary = _build_synthetic_project_200kb(pid)
	var compact_bytes: int = JSON.stringify(project).to_utf8_buffer().size()
	print("=== DataStore.save_project Benchmark (project size: %d bytes) ===" % compact_bytes)

	# Prime cache and flush initial seed
	_data_store.call(&"save_project", pid, project, "", "")
	_data_store.call(&"flush_project_writes", pid)
	_data_store.call(&"set_active_project", pid)
	var cached_proj: Dictionary = _data_store.call(&"load_project", pid) as Dictionary

	# 1. Baseline synchronous simulation: 3x deep copy + synchronous AtomicJsonWriter.write_json
	var base_path: String = "user://projects/__bench_sync_baseline.json"
	var t_base0: int = Time.get_ticks_usec()
	for i: int in range(SAVE_COUNT):
		var c1: Dictionary = cached_proj.duplicate(true)
		c1["title"] = "Sync Baseline %d" % i
		var copy_cache: Dictionary = c1.duplicate(true)
		var copy_hist: Dictionary = c1.duplicate(true)
		if copy_cache.is_empty() or copy_hist.is_empty():
			return false
		AtomicJsonWriterCls.write_json(base_path, c1, "\t")
	var t_base1: int = Time.get_ticks_usec()
	var base_total_ms: float = float(t_base1 - t_base0) / 1000.0
	var base_avg_ms: float = base_total_ms / float(SAVE_COUNT)
	if FileAccess.file_exists(base_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(base_path))

	# 2. Optimized async DataStore.save_project (20 rapid saves on 200 KB project)
	var passes_before: int = int(_data_store.get(&"_async_write_worker_passes"))
	var t_opt0: int = Time.get_ticks_usec()
	for i: int in range(SAVE_COUNT):
		_data_store.call(
			&"save_project",
			pid,
			{"title": "Async Optimized %d" % i, "premise": "Edit %d" % i},
			"",
			""
		)
	var t_opt_main: int = Time.get_ticks_usec()
	_data_store.call(&"flush_project_writes", pid)
	var t_opt_flush: int = Time.get_ticks_usec()
	var passes_delta: int = int(_data_store.get(&"_async_write_worker_passes")) - passes_before

	var opt_main_total_ms: float = float(t_opt_main - t_opt0) / 1000.0
	var opt_main_avg_ms: float = opt_main_total_ms / float(SAVE_COUNT)
	var opt_wall_total_ms: float = float(t_opt_flush - t_opt0) / 1000.0

	# 3. Also measure full-payload Beat Studio saves with history
	var passes_full_before: int = int(_data_store.get(&"_async_write_worker_passes"))
	var full_proj: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var t_full0: int = Time.get_ticks_usec()
	for i: int in range(SAVE_COUNT):
		full_proj["title"] = "Full Async %d" % i
		_data_store.call(&"save_project", pid, full_proj, "Edit %d" % i, "beat_studio")
	var t_full_main: int = Time.get_ticks_usec()
	_data_store.call(&"flush_project_writes", pid)
	var hist_obj: Object = _data_store.get(&"history")
	if hist_obj != null:
		hist_obj.call(&"flush")
	var t_full_flush: int = Time.get_ticks_usec()
	var passes_full_delta: int = (
		int(_data_store.get(&"_async_write_worker_passes")) - passes_full_before
	)
	var full_main_avg_ms: float = float(t_full_main - t_full0) / (1000.0 * float(SAVE_COUNT))
	var full_wall_ms: float = float(t_full_flush - t_full0) / 1000.0

	var disk_text: String = FileAccess.get_file_as_string(file_path)
	var parsed: Variant = JSON.parse_string(disk_text)
	var disk_dict: Dictionary = parsed if parsed is Dictionary else {}
	var has_tmp: bool = FileAccess.file_exists(file_path + ".tmp")

	print("[Baseline Sync]       %d saves: %.2f ms (avg %.3f ms/save, 3x copy + sync I/O)" % [
		SAVE_COUNT, base_total_ms, base_avg_ms
	])
	print("[Optimized Async]     %d saves: %.2f ms main (%.3f ms/op), %.2f ms w/flush, %d passes" % [
		SAVE_COUNT, opt_main_total_ms, opt_main_avg_ms, opt_wall_total_ms, passes_delta
	])
	print("[Optimized Full+Hist] %d saves: %.2f ms main (%.3f ms/op), %.2f ms w/flush, %d passes" % [
		SAVE_COUNT, float(t_full_main - t_full0) / 1000.0, full_main_avg_ms,
		full_wall_ms, passes_full_delta
	])

	var ok: bool = true
	ok = _assert_check(
		compact_bytes >= 180000 and compact_bytes <= 260000,
		"Synthetic project size ~200 KB (got %d B)" % compact_bytes
	) and ok
	ok = _assert_check(
		str(disk_dict.get("title", "")) == "Full Async 19" and not has_tmp,
		"Disk matches final 20th save exactly with no leftover .tmp"
	) and ok
	ok = _assert_check(
		passes_delta < SAVE_COUNT,
		"Rapid consecutive saves coalesced (%d worker passes < %d saves)" % [
			passes_delta, SAVE_COUNT
		]
	) and ok
	ok = _assert_check(
		opt_main_avg_ms < 2.0,
		"Optimized async main-thread save avg < 2.0 ms (got %.3f ms vs %.3f ms sync baseline)" % [
			opt_main_avg_ms, base_avg_ms
		]
	) and ok

	_data_store.call(&"delete_project", pid)
	return ok


func _build_synthetic_project_200kb(pid: String) -> Dictionary:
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
		"id": pid,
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


func _assert_check(condition: bool, label: String) -> bool:
	if condition:
		print("[PASS] %s" % label)
		return true
	push_error("[FAIL] %s" % label)
	return false
