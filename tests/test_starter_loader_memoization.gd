## Headless regression tests and benchmark for StarterProjectLoader memoization and matching.
extends SceneTree

const StarterProjectLoaderCls = preload("res://scripts/data/starter_project_loader.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== StarterProjectLoader Memoization & Single-Pass Matching Suite ===")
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
	_test_cold_cache_single_disk_read_and_warm_builds()
	_test_deep_copy_isolation()
	_test_single_pass_language_matching()
	_test_baseline_and_history_reuse()
	_test_datastore_language_toggle_counts_and_benchmark()
	_test_projects_tab_hoisted_starter_id_and_benchmark()


func _test_cold_cache_single_disk_read_and_warm_builds() -> void:
	StarterProjectLoaderCls.reset_cache()
	_check(
		StarterProjectLoaderCls.get_template_parse_count() == 0
		and StarterProjectLoaderCls.get_normalize_count() == 0
		and StarterProjectLoaderCls.get_fingerprint_stringify_count() == 0
		and StarterProjectLoaderCls.get_starter_id_lookup_count() == 0,
		"reset_cache() clears all diagnostic counters"
	)

	var sid1: String = StarterProjectLoaderCls.get_starter_project_id()
	var sid2: String = StarterProjectLoaderCls.get_starter_project_id()
	_check(
		not sid1.is_empty() and sid1 == sid2
		and StarterProjectLoaderCls.get_template_parse_count() == 1,
		"get_starter_project_id() parses template once and caches starter_id"
	)

	var en1: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var en2: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var ru1: Dictionary = StarterProjectLoaderCls.build_starter_project("ru")
	var ru2: Dictionary = StarterProjectLoaderCls.build_starter_project("ru")
	_check(
		not en1.is_empty() and not en2.is_empty() and not ru1.is_empty() and not ru2.is_empty(),
		"build_starter_project() returns non-empty EN and RU variants"
	)
	_check(
		StarterProjectLoaderCls.get_template_parse_count() == 1,
		"Building EN and RU variants twice still uses 1 total template disk read"
	)
	_check(
		StarterProjectLoaderCls.get_normalize_count() == 2,
		"Normalizing EN and RU variants caches each once (2 total normalizations)"
	)
	_check(
		not str(en1.get("created_at", "")).is_empty()
		and not str(en1.get("updated_at", "")).is_empty()
		and float(en1.get("updated_ts", 0.0)) > 0.0,
		"build_starter_project() stamps fresh created_at, updated_at, and updated_ts"
	)


func _test_deep_copy_isolation() -> void:
	StarterProjectLoaderCls.reset_cache()
	var en_proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var orig_title: String = str(en_proj.get("title", ""))
	var orig_world: String = str((en_proj.get("bible", {}) as Dictionary).get("world", ""))

	# Mutate top-level and deeply nested fields on returned build_starter_project() dictionary.
	en_proj["title"] = "MUTATED TITLE"
	(en_proj["bible"] as Dictionary)["world"] = "MUTATED WORLD"
	((en_proj["chapters"] as Array)[0] as Dictionary)["title"] = "MUTATED CHAPTER"
	((en_proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_1"] = "MUTATED"

	var en_fresh: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	_check(
		str(en_fresh.get("title", "")) == orig_title
		and str((en_fresh.get("bible", {}) as Dictionary).get("world", "")) == orig_world
		and StarterProjectLoaderCls.matches_starter_language(en_fresh, "en")
		and not StarterProjectLoaderCls.is_unmodified_starter(en_proj),
		"Mutating build_starter_project() output does not corrupt static cache or fingerprints"
	)

	var base1: Dictionary = StarterProjectLoaderCls.build_starter_baseline_project("en", en_fresh)
	var base_orig_title: String = str(base1.get("title", ""))
	base1["title"] = "MUTATED BASELINE"
	var base2: Dictionary = StarterProjectLoaderCls.build_starter_baseline_project("en", en_fresh)
	_check(
		str(en_fresh.get("title", "")) == orig_title
		and str(base2.get("title", "")) == base_orig_title
		and StarterProjectLoaderCls.matches_starter_language(en_fresh, "en"),
		"Mutating build_starter_baseline_project() output does not affect source or next calls"
	)


func _test_single_pass_language_matching() -> void:
	StarterProjectLoaderCls.reset_cache()
	var en_proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var ru_proj: Dictionary = StarterProjectLoaderCls.build_starter_project("ru")
	# Warm both cached fingerprints.
	var warm_en: String = StarterProjectLoaderCls.match_starter_language(en_proj)
	var warm_ru: String = StarterProjectLoaderCls.match_starter_language(ru_proj)
	_check(
		warm_en == "en" and warm_ru == "ru",
		"match_starter_language() identifies unmodified EN and RU starter projects"
	)

	var p0: int = StarterProjectLoaderCls.get_template_parse_count()
	var n0: int = StarterProjectLoaderCls.get_normalize_count()
	var s0: int = StarterProjectLoaderCls.get_fingerprint_stringify_count()
	var matched_ru: String = StarterProjectLoaderCls.match_starter_language(ru_proj)
	_check(
		matched_ru == "ru"
		and StarterProjectLoaderCls.get_template_parse_count() - p0 == 0
		and StarterProjectLoaderCls.get_normalize_count() - n0 == 1
		and StarterProjectLoaderCls.get_fingerprint_stringify_count() - s0 == 1,
		"Warm match_starter_language(ru) runs 0 parses, 1 normalize, and 1 canonical stringify"
	)

	var modified: Dictionary = en_proj.duplicate(true)
	modified["title"] = "User Edited Title"
	var before_ts: String = str(modified.get("updated_at", ""))
	_check(
		StarterProjectLoaderCls.match_starter_language(modified) == ""
		and not StarterProjectLoaderCls.is_unmodified_starter(modified)
		and not StarterProjectLoaderCls.matches_starter_language(modified, "en")
		and str(modified.get("updated_at", "")) == before_ts,
		"Modified project returns '' and input dictionary timestamps are not mutated"
	)
	_check(
		StarterProjectLoaderCls.match_starter_language({}) == ""
		and not StarterProjectLoaderCls.is_unmodified_starter({})
		and not StarterProjectLoaderCls.matches_starter_language({}, "en"),
		"Empty dictionary returns '' / false without errors"
	)


func _test_baseline_and_history_reuse() -> void:
	StarterProjectLoaderCls.reset_cache()
	var en_proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var p0: int = StarterProjectLoaderCls.get_template_parse_count()
	var n0: int = StarterProjectLoaderCls.get_normalize_count()
	var entries: Array[Dictionary] = StarterProjectLoaderCls.build_starter_history_entries(
		"en", en_proj
	)
	_check(
		entries.size() == 2
		and StarterProjectLoaderCls.get_template_parse_count() - p0 == 0
		and StarterProjectLoaderCls.get_normalize_count() - n0 == 1,
		"build_starter_history_entries() reuses final_project (0 parses, 1 baseline normalize)"
	)
	var base_snap: Dictionary = entries[0].get("snapshot", {}) as Dictionary
	var final_snap: Dictionary = entries[1].get("snapshot", {}) as Dictionary
	_check(
		(base_snap.get("chapters", []) as Array).size() == 1
		and (final_snap.get("chapters", []) as Array).size() == 2,
		"History entries contain 1-chapter baseline and 2-chapter final showcase"
	)


func _test_datastore_language_toggle_counts_and_benchmark() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	_check(ds != null, "DataStore autoload is available for language toggle tests")
	if ds == null:
		return

	var orig_lang: String = str(ds.get(&"language"))
	var orig_active: String = str(ds.get(&"active_project_id"))

	# Reset cache, seed clean EN starter, and warm both EN and RU fingerprints.
	StarterProjectLoaderCls.reset_cache()
	ds.call(&"set_language", "en")
	var sid: String = str(ds.call(&"reset_starter_project", true))
	var _warm_en: String = StarterProjectLoaderCls.match_starter_language(
		StarterProjectLoaderCls.build_starter_project("en")
	)
	var _warm_ru: String = StarterProjectLoaderCls.match_starter_language(
		StarterProjectLoaderCls.build_starter_project("ru")
	)
	_check(
		StarterProjectLoaderCls.get_template_parse_count() == 1,
		"Session template parse count is exactly 1 after full EN/RU warm-up"
	)

	# 1. Unmodified EN -> RU toggle after warm-up.
	var p0: int = StarterProjectLoaderCls.get_template_parse_count()
	var n0: int = StarterProjectLoaderCls.get_normalize_count()
	var s0: int = StarterProjectLoaderCls.get_fingerprint_stringify_count()
	ds.call(&"set_language", "ru")
	var en_to_ru_parses: int = StarterProjectLoaderCls.get_template_parse_count() - p0
	var en_to_ru_norms: int = StarterProjectLoaderCls.get_normalize_count() - n0
	var en_to_ru_str: int = StarterProjectLoaderCls.get_fingerprint_stringify_count() - s0
	var ru_proj: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		en_to_ru_parses == 0 and en_to_ru_norms <= 2 and en_to_ru_str == 1
		and str(ru_proj.get("title", "")).contains("Сигнальная башня"),
		"Warm EN->RU unmodified toggle: %d parses, %d normalizes, %d stringifies" % [
			en_to_ru_parses, en_to_ru_norms, en_to_ru_str
		]
	)

	# 2. Unmodified RU -> EN toggle after warm-up.
	p0 = StarterProjectLoaderCls.get_template_parse_count()
	n0 = StarterProjectLoaderCls.get_normalize_count()
	s0 = StarterProjectLoaderCls.get_fingerprint_stringify_count()
	ds.call(&"set_language", "en")
	var ru_to_en_parses: int = StarterProjectLoaderCls.get_template_parse_count() - p0
	var ru_to_en_norms: int = StarterProjectLoaderCls.get_normalize_count() - n0
	var ru_to_en_str: int = StarterProjectLoaderCls.get_fingerprint_stringify_count() - s0
	var en_proj: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		ru_to_en_parses == 0 and ru_to_en_norms <= 2 and ru_to_en_str == 1
		and str(en_proj.get("title", "")).contains("Signal Tower 09"),
		"Warm RU->EN unmodified toggle: %d parses, %d normalizes, %d stringifies" % [
			ru_to_en_parses, ru_to_en_norms, ru_to_en_str
		]
	)

	# 3. Repeatable headless benchmark: 10 unmodified language toggles.
	p0 = StarterProjectLoaderCls.get_template_parse_count()
	n0 = StarterProjectLoaderCls.get_normalize_count()
	s0 = StarterProjectLoaderCls.get_fingerprint_stringify_count()
	var t0_usec: int = Time.get_ticks_usec()
	for i: int in range(10):
		ds.call(&"set_language", "ru" if (i % 2 == 0) else "en")
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	var bench_parses: int = StarterProjectLoaderCls.get_template_parse_count() - p0
	var bench_norms: int = StarterProjectLoaderCls.get_normalize_count() - n0
	var bench_str: int = StarterProjectLoaderCls.get_fingerprint_stringify_count() - s0
	print(
		"[BENCH] 10 warm unmodified language toggles: %.2f ms (%.2f ms/toggle), "
		% [elapsed_ms, elapsed_ms / 10.0]
		+ "parses=%d, normalizes=%d, stringifies=%d" % [bench_parses, bench_norms, bench_str]
	)
	_check(
		bench_parses == 0 and bench_norms == 20 and bench_str == 10,
		"10 warm unmodified toggles trigger 0 parses, 20 normalizes (2/toggle), 10 stringifies"
	)

	# 4. User-modified starter toggle after warm-up.
	var edited: Dictionary = ds.call(&"load_project", sid) as Dictionary
	edited["title"] = "Custom User Edited Starter"
	ds.call(&"save_project", sid, edited, "User Edit", "test")
	p0 = StarterProjectLoaderCls.get_template_parse_count()
	n0 = StarterProjectLoaderCls.get_normalize_count()
	s0 = StarterProjectLoaderCls.get_fingerprint_stringify_count()
	ds.call(&"set_language", "ru")
	var mod_parses: int = StarterProjectLoaderCls.get_template_parse_count() - p0
	var mod_norms: int = StarterProjectLoaderCls.get_normalize_count() - n0
	var mod_str: int = StarterProjectLoaderCls.get_fingerprint_stringify_count() - s0
	var after_mod: Dictionary = ds.call(&"load_project", sid) as Dictionary
	_check(
		mod_parses == 0 and mod_norms == 1 and mod_str == 1
		and str(after_mod.get("title", "")) == "Custom User Edited Starter",
		"Warm modified toggle: %d parses, %d normalizes, %d stringifies, edits preserved" % [
			mod_parses, mod_norms, mod_str
		]
	)

	# Restore clean starter & original language.
	ds.call(&"set_language", orig_lang)
	ds.call(&"reset_starter_project", false)
	if not orig_active.is_empty():
		ds.call(&"set_active_project", orig_active)


func _test_projects_tab_hoisted_starter_id_and_benchmark() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	if ds == null:
		return

	var created_ids: Array[String] = []
	for i: int in range(11):
		var created: Dictionary = ds.call(
			&"create_project",
			"__memo_test_proj_%02d" % i,
			3,
			3,
			4,
			"Temporary project for ProjectsTab hoist benchmark"
		) as Dictionary
		var pid: String = str(created.get("id", ""))
		if not pid.is_empty():
			created_ids.append(pid)

	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	_check(pt_res is PackedScene, "projects_tab.tscn loads for hoisted lookup test")
	if pt_res is PackedScene:
		var pt: Control = (pt_res as PackedScene).instantiate() as Control
		root.add_child(pt)

		# Measure single _refresh_projects_list() with >= 12 visible projects.
		var p0: int = StarterProjectLoaderCls.get_template_parse_count()
		var id0: int = StarterProjectLoaderCls.get_starter_id_lookup_count()
		pt.call(&"_refresh_projects_list")
		var parses_delta: int = StarterProjectLoaderCls.get_template_parse_count() - p0
		var id_lookups: int = StarterProjectLoaderCls.get_starter_id_lookup_count() - id0
		var list_node: Node = pt.get(&"_projects_list") as Node
		var card_count: int = 0
		if list_node != null:
			for c: Node in list_node.get_children():
				if not c.is_queued_for_deletion():
					card_count += 1
		var reset_btn: Node = pt.find_child("ResetStarterCardBtn", true, false)
		_check(
			card_count >= 12 and parses_delta == 0 and id_lookups == 1 and reset_btn is Button,
			"ProjectsTab refresh (%d cards): %d ID lookup, %d template parses, reset btn ok" % [
				card_count, id_lookups, parses_delta
			]
		)

		# Benchmark 10 consecutive ProjectsTab refreshes.
		p0 = StarterProjectLoaderCls.get_template_parse_count()
		id0 = StarterProjectLoaderCls.get_starter_id_lookup_count()
		var t0_usec: int = Time.get_ticks_usec()
		for _i: int in range(10):
			pt.call(&"_refresh_projects_list")
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
		var bench_parses: int = StarterProjectLoaderCls.get_template_parse_count() - p0
		var bench_id_lookups: int = StarterProjectLoaderCls.get_starter_id_lookup_count() - id0
		print(
			"[BENCH] 10 ProjectsTab refreshes (%d cards): %.2f ms (%.2f ms/refresh), "
			% [card_count, elapsed_ms, elapsed_ms / 10.0]
			+ "id_lookups=%d, parses=%d" % [bench_id_lookups, bench_parses]
		)
		_check(
			bench_parses == 0 and bench_id_lookups == 10,
			"10 ProjectsTab refreshes trigger 10 ID lookups (1/refresh) and 0 template parses"
		)

		root.remove_child(pt)
		pt.free()

	for pid: String in created_ids:
		ds.call(&"delete_project", pid)
