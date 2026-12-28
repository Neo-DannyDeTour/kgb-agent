## Headless test suite for v1.4 breakdown naming, indie pacing analytics, and PacingAnalyticsView.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures += 1
		push_error("FAIL: %s" % label)


func _run_all() -> void:
	var pa_script: GDScript = load("res://scripts/data/pacing_analytics.gd") as GDScript
	_check(pa_script != null, "pacing_analytics.gd loads cleanly")
	_test_breakdown_display_names()
	_test_journey_indie_analysis(pa_script)
	_test_project_indie_analysis(pa_script)
	await _test_pacing_view_and_tabs()

	print("test_pacing_v14 complete: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_breakdown_display_names() -> void:
	var bte_script: GDScript = load("res://scripts/ui/beat_timeline_editor.gd") as GDScript
	_check(bte_script != null, "beat_timeline_editor.gd loads cleanly")
	if bte_script == null:
		return
	var expected: Dictionary = {
		"hl1": "Half-Life 1",
		"hl2": "Half-Life 2",
		"hl2_downfall": "Half-Life 2: Downfall",
		"hl2_ep1": "Half-Life 2: Episode 1",
		"hl2_ep2": "Half-Life 2: Episode 2",
		"hl2_lost_coast": "Half-Life 2: Lost Coast",
		"black_mesa": "Black Mesa",
		"journey": "Journey"
	}
	for vid_id: String in expected.keys():
		var actual: String = str(bte_script.call(
			"format_breakdown_display_name",
			vid_id,
			{"title": "noisy %s - Full Walkthrough" % vid_id}
		))
		_check(
			actual == str(expected[vid_id]),
			"Display name %s => %s (got %s)" % [vid_id, expected[vid_id], actual]
		)
		_check(
			not actual.contains(vid_id) or vid_id == "journey",
			"No raw vid_id substring in %s" % actual
		)

	var ep2_name: String = str(bte_script.call(
		"format_breakdown_display_name",
		"hl2_ep2",
		{"title": "hl2_ep2 (HALF-LIFE 2: EPISODE 2 - Full Walkthrough)"}
	))
	_check(not ep2_name.contains("hl2_ep2"), "hl2_ep2 name strips raw id")

	var custom_name: String = str(bte_script.call(
		"format_breakdown_display_name",
		"my_custom",
		{"title": "my_custom (My Custom Game - Full Walkthrough 【NO Commentary】)"}
	))
	_check(
		custom_name == "My Custom Game",
		"Custom breakdown cleaned (got '%s')" % custom_name
	)


func _test_journey_indie_analysis(pa_script: GDScript) -> void:
	if pa_script == null:
		return
	var raw_text: String = FileAccess.get_file_as_string("res://data/journey_breakdown.json")
	var parsed: Variant = JSON.parse_string(raw_text)
	_check(parsed is Dictionary, "journey_breakdown.json parses as Dictionary")
	if not (parsed is Dictionary):
		return
	var bd: Dictionary = parsed
	_check(
		str(bd.get("pacing_framework", "")) == "indie_chapter_set",
		"journey_breakdown.json tagged indie_chapter_set"
	)

	var analysis: Dictionary = pa_script.call("compute_indie_chapter_analysis", bd)
	_check(
		str(analysis.get("source_type", "")) == "breakdown",
		"journey analysis source_type is breakdown"
	)
	_check(
		int(analysis.get("chapter_count", 0)) == 8,
		"journey analysis finds 8 chapters (got %d)" % int(analysis.get("chapter_count", 0))
	)
	_check(
		int(analysis.get("unique_beats_count", 0)) > 0,
		"journey analysis finds unique beats"
	)
	var chapters: Array = analysis.get("chapters", [])
	if not chapters.is_empty():
		var ch1: Dictionary = chapters[0]
		var ch1_new: Array = ch1.get("new_beats", [])
		var ch1_evolved: Array = ch1.get("evolved_beats", [])
		var ch1_core: Array = ch1.get("core_beats", [])
		_check(ch1_new.size() > 0, "Chapter 1 introduces new beats")
		_check(ch1_evolved.is_empty(), "Chapter 1 has 0 evolved beats")
		_check(ch1_core.size() >= 3 and ch1_core.size() <= 5, "Chapter 1 core set is 3-5 beats")
	if chapters.size() >= 2:
		var ch2: Dictionary = chapters[1]
		var ch2_evolved: Array = ch2.get("evolved_beats", [])
		_check(ch2_evolved.size() > 0, "Chapter 2 evolves beats from Chapter 1")
	var lineage: Array = analysis.get("beat_lineage", [])
	_check(lineage.size() == int(analysis.get("unique_beats_count", -1)), "Lineage covers all beats")


func _test_project_indie_analysis(pa_script: GDScript) -> void:
	if pa_script == null:
		return
	var fake_proj: Dictionary = {
		"id": "test_indie_proj",
		"chapters": [
			{
				"id": "ch1",
				"title": "Level 1",
				"grid": {
					"0_0": {"beat_ids": [1, 4]},
					"0_1": {"beat_ids": [4, 9]}
				}
			},
			{
				"id": "ch2",
				"title": "Level 2",
				"grid": {
					"0_0": {"beat_ids": [4, 9, 15]}
				}
			}
		]
	}
	var analysis: Dictionary = pa_script.call("compute_indie_chapter_analysis", fake_proj)
	_check(str(analysis.get("source_type", "")) == "project", "Project source_type is project")
	_check(int(analysis.get("chapter_count", 0)) == 2, "Project finds 2 chapters")
	var chapters: Array = analysis.get("chapters", [])
	if chapters.size() == 2:
		var ch2: Dictionary = chapters[1]
		_check((ch2.get("new_beats", []) as Array).has(15), "Project ch2 marks #15 as new")
		_check((ch2.get("evolved_beats", []) as Array).has(4), "Project ch2 marks #4 as evolved")


func _test_pacing_view_and_tabs() -> void:
	var pv_scene: PackedScene = load("res://scenes/ui/pacing_analytics_view.tscn") as PackedScene
	var lib_scene: PackedScene = load("res://scenes/tabs/beats_library_tab.tscn") as PackedScene
	var pv: Control = pv_scene.instantiate() as Control if pv_scene != null else null
	_check(pv != null, "PacingAnalyticsView instantiates")
	if pv == null:
		return
	root.add_child(pv)
	await process_frame

	pv.call("ensure_initialized")
	pv.call("select_source", "journey")
	await process_frame
	_check(
		str(pv.call("get_framework_mode")) == "indie",
		"Journey auto-selects Indie mode"
	)

	pv.call("set_framework_mode", "valve")
	await process_frame
	_check(
		str(pv.call("get_framework_mode")) == "valve",
		"Manual switch to Valve mode works"
	)

	pv.call("select_source", "hl2_ep2")
	await process_frame
	_check(
		str(pv.call("get_framework_mode")) == "valve",
		"hl2_ep2 auto-selects Valve mode"
	)
	pv.queue_free()
	await process_frame

	var lib_tab: Control = lib_scene.instantiate() as Control if lib_scene != null else null
	_check(lib_tab != null, "BeatsLibraryTab instantiates")
	if lib_tab == null:
		return
	root.add_child(lib_tab)
	await process_frame
	var sub_tabs: TabContainer = lib_tab.get_node("MainVBox/SubViewTabs") as TabContainer
	_check(sub_tabs != null and sub_tabs.get_tab_count() == 4, "BeatsLibraryTab has 4 sub-views")
	var pacing_btn: Button = lib_tab.get_node_or_null("MainVBox/SubNavRow/PacingSubBtn") as Button
	_check(pacing_btn != null, "PacingSubBtn exists")
	var timeline_panel: Node = lib_tab.get_node_or_null(
		"MainVBox/SubViewTabs/TimelineView/AnalyticsPanel"
	)
	_check(timeline_panel == null, "Cramped AnalyticsPanel removed from BeatTimelineEditor")
	lib_tab.queue_free()
	await process_frame
