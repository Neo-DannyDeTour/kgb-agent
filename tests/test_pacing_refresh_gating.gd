## Headless regression tests and benchmark for Beat Studio pacing refresh gating and analytics.
extends SceneTree

var _ran: bool = false
var _pass_count: int = 0
var _fail_count: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_pass_count += 1
	else:
		_fail_count += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _make_project(chapters_n: int, with_links: bool) -> Dictionary:
	var ps_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var proj: Dictionary = ps_cls.call(&"create_game_project", "pacing_gate_proj", "Pacing Test")
	var entities: Array = []
	for e_i: int in range(12):
		entities.append({
			"id": "ent_%d" % e_i,
			"slug": "entity_%d" % e_i,
			"name": "Entity %d" % e_i,
			"type": "character" if e_i % 2 == 0 else "location",
			"summary": "Lore %d" % e_i
		})
	var bible: Dictionary = proj.get("bible", {})
	bible["entities"] = entities
	proj["bible"] = bible

	var chapters: Array = []
	for ch_i: int in range(chapters_n):
		var ch_id: String = "ch_%d" % (ch_i + 1)
		var cells: Dictionary = {}
		var prev_uid: String = ""
		var beat_idx: int = 0
		for act: int in range(3):
			for row: int in range(2):
				for col: int in range(5):
					beat_idx += 1
					var uid: String = "%s_b_%d" % [ch_id, beat_idx]
					var coord: String = "a%d_r%d_c%d" % [act, row, col]
					var links: Array = []
					if with_links and not prev_uid.is_empty():
						links.append({"target": prev_uid, "label": "next", "condition": ""})
					cells[coord] = {
						"beat_uid": uid,
						"seq_code": "%04d" % ((ch_i + 1) * 1000 + beat_idx * 10),
						"beat_ids": [(beat_idx % 12) + 1],
						"custom_title": "Scene %d-%d" % [ch_i + 1, beat_idx],
						"synopsis": "Synopsis %d-%d" % [ch_i + 1, beat_idx],
						"notes": "Notes %d" % beat_idx if beat_idx % 2 == 0 else "",
						"color_tag": "blue" if beat_idx % 2 == 0 else "red",
						"entity_tags": {
							"character_ids": ["ent_0", "ent_2"],
							"location_ids": ["ent_1"],
							"item_ids": [],
							"enemy_ids": []
						},
						"links": links
					}
					prev_uid = uid
		chapters.append({
			"id": ch_id,
			"chapter_num": ch_i + 1,
			"title": "Chapter %d" % (ch_i + 1),
			"matrix": {
				"act_count": 3,
				"cols_per_act": 5,
				"rows": 2,
				"deck_source": "kgb",
				"cells": cells
			},
			"beat_bank": []
		})
	proj["chapters"] = chapters
	proj["active_chapter_id"] = "ch_1"
	return ps_cls.call(&"normalize_project", proj)


func _test_analytics_skip_unused_work(
	pa_cls: GDScript,
	sp_cls: GDScript,
	er_cls: GDScript,
	lin_proj: Dictionary,
	br_proj: Dictionary
) -> void:
	var em_before: int = int(er_cls.get(&"_build_entity_map_calls"))
	var rt_before: int = int(er_cls.get(&"_resolve_entity_tags_calls"))
	var lk_before: int = int(sp_cls.get(&"_build_beat_link_target_lookup_calls"))
	var lin_stats: Dictionary = pa_cls.call(&"compute_project_pacing_stats", lin_proj)
	var em_delta: int = int(er_cls.get(&"_build_entity_map_calls")) - em_before
	var rt_delta: int = int(er_cls.get(&"_resolve_entity_tags_calls")) - rt_before
	var lk_delta: int = int(sp_cls.get(&"_build_beat_link_target_lookup_calls")) - lk_before
	_check(
		em_delta == 0 and rt_delta == 0,
		"PacingAnalytics skips build_entity_map (%d) and resolve_entity_tags (%d)" % [
			em_delta, rt_delta
		]
	)
	var lin_br: Dictionary = lin_stats.get("branching", {})
	_check(
		lk_delta == 0 and not bool(lin_br.get("has_branching", true)),
		"PacingAnalytics skips _build_beat_link_target_lookup on linear projects (calls=%d)" % lk_delta
	)
	_check(
		int(lin_stats.get("total_beats", 0)) == 120
		and int(lin_stats.get("unique_beats_count", 0)) == 12,
		"Linear project pacing stats preserve exact total_beats and unique_beats_count"
	)

	em_before = int(er_cls.get(&"_build_entity_map_calls"))
	rt_before = int(er_cls.get(&"_resolve_entity_tags_calls"))
	lk_before = int(sp_cls.get(&"_build_beat_link_target_lookup_calls"))
	var br_stats: Dictionary = pa_cls.call(&"compute_project_pacing_stats", br_proj)
	em_delta = int(er_cls.get(&"_build_entity_map_calls")) - em_before
	rt_delta = int(er_cls.get(&"_resolve_entity_tags_calls")) - rt_before
	lk_delta = int(sp_cls.get(&"_build_beat_link_target_lookup_calls")) - lk_before
	var br_info: Dictionary = br_stats.get("branching", {})
	_check(
		em_delta == 0 and rt_delta == 0 and lk_delta == 1
		and bool(br_info.get("has_branching", false))
		and int(br_info.get("total_links", 0)) > 0,
		"Branching project skips entity tags, builds lookup once (calls=%d), reports links" % lk_delta
	)


func _test_pacing_bar_collapse_and_reuse(
	pa_cls: GDScript,
	lin_proj: Dictionary,
	br_proj: Dictionary
) -> void:
	var bar_cls: GDScript = ResourceLoader.load("res://scripts/ui/project_pacing_bar.gd") as GDScript
	var bar: PanelContainer = bar_cls.new()
	root.add_child(bar)

	# Collapse before any project refresh.
	bar.call(&"_on_toggle_pressed")
	var pool_arr: Array = bar.get(&"_histogram_pool") as Array
	var badges_arr: Array = bar.get(&"_branching_badges") as Array
	_check(
		pool_arr.is_empty() and badges_arr.is_empty(),
		"Collapsed bar starts with zero allocated histogram or branching widgets"
	)

	# Refresh while collapsed: KPI header updates, zero histogram/branching allocations.
	bar.call(&"refresh_from_project", br_proj)
	var total_lbl: Label = bar.get(&"_total_lbl") as Label
	pool_arr = bar.get(&"_histogram_pool") as Array
	badges_arr = bar.get(&"_branching_badges") as Array
	_check(
		total_lbl.text == "Beats: 120" and pool_arr.is_empty() and badges_arr.is_empty(),
		"Refreshing while collapsed updates KPI header with zero histogram/branching allocations"
	)

	# Expand: renders histogram and 7 branching badges.
	bar.call(&"_on_toggle_pressed")
	var hist_row: HBoxContainer = bar.get(&"_histogram_row") as HBoxContainer
	var br_row: HFlowContainer = bar.get(&"_branching_row") as HFlowContainer
	_check(
		hist_row.visible and hist_row.get_child_count() == 7
		and br_row.visible and br_row.get_child_count() == 7,
		"Expanding collapsed bar renders 7 histogram bars and 7 branching badges"
	)

	# Capture instance IDs before repeated refresh.
	var hist_ids_before: Array[int] = []
	for child: Node in hist_row.get_children():
		hist_ids_before.append(child.get_instance_id())
	var br_ids_before: Array[int] = []
	for child: Node in br_row.get_children():
		br_ids_before.append(child.get_instance_id())

	bar.call(&"refresh_from_project", br_proj)
	var hist_reused: bool = hist_row.get_child_count() == hist_ids_before.size()
	if hist_reused:
		for i: int in range(hist_ids_before.size()):
			var c: Node = hist_row.get_child(i)
			if c.get_instance_id() != hist_ids_before[i] or c.is_queued_for_deletion():
				hist_reused = false
	var br_reused: bool = br_row.get_child_count() == br_ids_before.size()
	if br_reused:
		for i: int in range(br_ids_before.size()):
			var c: Node = br_row.get_child(i)
			if c.get_instance_id() != br_ids_before[i] or c.is_queued_for_deletion():
				br_reused = false
	_check(
		hist_reused and br_reused,
		"Repeated expanded refreshes reuse exact histogram and branching widget nodes"
	)

	# Shrink bar count to 2, then verify pool reuse + tooltips.
	bar.set(&"_last_stats", {
		"total_beats": 3,
		"unique_beats_count": 2,
		"total_cells": 2,
		"scripted_beats_count": 1,
		"scripted_coverage_pct": 50.0,
		"per_act_counts": [3],
		"beat_frequency": {1: 2, 2: 1}
	})
	bar.call(&"_render_stats")
	var shrunk_ok: bool = (
		hist_row.get_child_count() == 2
		and hist_row.get_child(0).get_instance_id() == hist_ids_before[0]
		and hist_row.get_child(1).get_instance_id() == hist_ids_before[1]
	)
	var lbl0: Label = hist_row.get_child(0).get_child(0) as Label
	_check(
		shrunk_ok
		and lbl0.mouse_filter == Control.MOUSE_FILTER_PASS
		and not lbl0.tooltip_text.is_empty(),
		"Shrinking histogram detaches extra pooled bars and preserves PASS filter and tooltip"
	)

	# Localization switch does not recompute analytics.
	var calls_before: int = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	bar.call(&"apply_localization")
	_check(
		int(pa_cls.get(&"_compute_project_pacing_stats_calls")) == calls_before,
		"ProjectPacingBar.apply_localization skips compute_project_pacing_stats"
	)

	# Linear project hides branching row.
	bar.call(&"refresh_from_project", lin_proj)
	_check(not br_row.visible, "Linear project hides branching row")

	root.remove_child(bar)
	bar.free()


func _test_beat_studio_tab_gating(
	pa_cls: GDScript,
	lin_proj: Dictionary
) -> void:
	var tab_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)

	var pacing_bar: Control = tab.get(&"_pacing_bar") as Control
	var pacing_btn: Button = tab.get(&"_pacing_toggle_btn") as Button

	# Initial load with pacing bar hidden: 0 analytics calls, dirty flag set.
	var calls_before: int = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	tab.set(&"_project", lin_proj.duplicate(true))
	tab.call(&"_load_active_chapter_into_ui")
	_check(
		not pacing_bar.visible
		and int(pa_cls.get(&"_compute_project_pacing_stats_calls")) == calls_before
		and bool(tab.get(&"_pacing_dirty")),
		"Loading project with hidden pacing bar skips analytics and marks pacing dirty"
	)

	# Editing cells while hidden: 0 analytics calls.
	calls_before = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	for i: int in range(5):
		tab.call(&"_refresh_matrix_cell", "a0_r0_c%d" % i)
	_check(
		int(pa_cls.get(&"_compute_project_pacing_stats_calls")) == calls_before,
		"Editing cells while pacing bar is hidden skips compute_project_pacing_stats"
	)

	# Showing pacing bar via toggle flushes pending refresh once and matches fresh stats.
	calls_before = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	pacing_btn.button_pressed = true
	var calls_after_show: int = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	var shown_lbl: Label = pacing_bar.get(&"_total_lbl") as Label
	_check(
		pacing_bar.visible
		and calls_after_show - calls_before == 1
		and not bool(tab.get(&"_pacing_dirty"))
		and shown_lbl.text == "Beats: 120",
		"Showing pacing bar flushes pending refresh once with accurate stats"
	)

	# Toggling off and back on with no edits triggers 0 analytics calls.
	calls_before = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	pacing_btn.button_pressed = false
	pacing_btn.button_pressed = true
	_check(
		int(pa_cls.get(&"_compute_project_pacing_stats_calls")) == calls_before,
		"Toggling pacing bar off and on without edits triggers 0 analytics calls"
	)

	# Search typing & color filter while pacing bar is visible: 0 analytics calls.
	calls_before = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	var t_search: int = Time.get_ticks_usec()
	for q: String in ["Scene", "Scene 1", "Scene 1-5", ""]:
		tab.call(&"_on_matrix_search_changed", q)
	var search_ms: float = float(Time.get_ticks_usec() - t_search) / 1000.0
	var search_calls: int = int(pa_cls.get(&"_compute_project_pacing_stats_calls")) - calls_before
	_check(
		search_calls == 0,
		"Search typing triggers 0 compute_project_pacing_stats calls (got %d)" % search_calls
	)

	calls_before = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	var t_filter: int = Time.get_ticks_usec()
	tab.call(&"_on_color_filter_selected", 1)
	tab.call(&"_on_color_filter_selected", 0)
	var filter_ms: float = float(Time.get_ticks_usec() - t_filter) / 1000.0
	var filter_calls: int = int(pa_cls.get(&"_compute_project_pacing_stats_calls")) - calls_before
	_check(
		filter_calls == 0,
		"Color filter changes trigger 0 compute_project_pacing_stats calls (got %d)" % filter_calls
	)

	# Incremental multi-cell sync (10 changed cells) while visible: at most 1 analytics call.
	var sync_proj: Dictionary = (tab.get(&"_project") as Dictionary).duplicate(true)
	var chs: Array = sync_proj["chapters"]
	var cells0: Dictionary = (chs[0] as Dictionary)["matrix"]["cells"]
	for k: int in range(10):
		var coord: String = "a%d_r%d_c%d" % [k / 5, (k / 5) % 2, k % 5]
		if cells0.has(coord):
			var c: Dictionary = cells0[coord]
			c["custom_title"] = "Synced %d" % k
	calls_before = int(pa_cls.get(&"_compute_project_pacing_stats_calls"))
	var t_sync: int = Time.get_ticks_usec()
	var synced: bool = bool(tab.call(&"_try_apply_incremental_screenplay_sync", sync_proj))
	var sync_ms: float = float(Time.get_ticks_usec() - t_sync) / 1000.0
	var sync_calls: int = int(pa_cls.get(&"_compute_project_pacing_stats_calls")) - calls_before
	_check(
		synced and sync_calls == 1,
		"Incremental 10-cell sync triggers exactly 1 pacing refresh (got %d)" % sync_calls
	)

	var bench_fmt: String = (
		"BENCH_REGRESSION search_4x=%.2fms(calls=%d) filter_2x=%.2fms(calls=%d) "
		+ "sync_10cells=%.2fms(calls=%d)"
	)
	print(bench_fmt % [search_ms, search_calls, filter_ms, filter_calls, sync_ms, sync_calls])

	root.remove_child(tab)
	tab.free()


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true

	var pa_cls: GDScript = ResourceLoader.load("res://scripts/data/pacing_analytics.gd") as GDScript
	var sp_cls: GDScript = ResourceLoader.load("res://scripts/data/screenplay_model.gd") as GDScript
	var er_cls: GDScript = ResourceLoader.load("res://scripts/data/entity_registry.gd") as GDScript
	var lin_proj: Dictionary = _make_project(4, false)
	var br_proj: Dictionary = _make_project(4, true)

	_test_analytics_skip_unused_work(pa_cls, sp_cls, er_cls, lin_proj, br_proj)
	_test_pacing_bar_collapse_and_reuse(pa_cls, lin_proj, br_proj)
	_test_beat_studio_tab_gating(pa_cls, lin_proj)

	print("PACING_REFRESH_GATING_TEST pass=%d fail=%d" % [_pass_count, _fail_count])
	quit(0 if _fail_count == 0 else 1)
	return false
