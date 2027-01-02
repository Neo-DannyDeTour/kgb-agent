## Headless regression tests for hidden-tab dirty flags, single-flush equivalence,
## dirty-edit safety on project switch, and cross-tab routing flushes across all six tabs.
extends SceneTree

const TEST_PROJ_A: String = "__test_dirty_flags_proj_a"
const TEST_PROJ_B: String = "__test_dirty_flags_proj_b"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false
var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return true
	if not _started:
		_started = true
		_run_all()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)


func _run_all() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var events: Node = root.get_node_or_null("Events")
	_check(ds != null and events != null, "DataStore and Events autoloads present")
	if ds == null or events == null:
		_done = true
		quit(1)
		return

	var prev_active: String = str(ds.get(&"active_project_id"))
	var prev_lang: String = str(ds.get(&"language"))

	var proj_a: Dictionary = _build_project(TEST_PROJ_A, "Project Alpha", "Alpha")
	var proj_b: Dictionary = _build_project(TEST_PROJ_B, "Project Beta", "Beta")
	ds.call(&"delete_project", TEST_PROJ_A)
	ds.call(&"delete_project", TEST_PROJ_B)
	ds.call(&"save_project", TEST_PROJ_A, proj_a, "", "")
	ds.call(&"save_project", TEST_PROJ_B, proj_b, "", "")
	ds.call(&"set_language", "en")
	ds.call(&"set_active_project", TEST_PROJ_A)

	var tc: TabContainer = TabContainer.new()
	var neutral: Control = Control.new()
	neutral.name = "Neutral"
	tc.add_child(neutral)

	var ref_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn") as PackedScene
	).instantiate() as Control
	var studio_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	).instantiate() as Control
	var script_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	).instantiate() as Control
	var fw_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/frameworks_lessons_tab.tscn") as PackedScene
	).instantiate() as Control
	var propp_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/propp_lab_tab.tscn") as PackedScene
	).instantiate() as Control
	var ai_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn") as PackedScene
	).instantiate() as Control

	var all_tabs: Array[Control] = [ref_tab, studio_tab, script_tab, fw_tab, propp_tab, ai_tab]
	for t: Control in all_tabs:
		tc.add_child(t)
	root.add_child(tc)
	await process_frame

	# Visit each tab once so all are initialized.
	for idx: int in range(1, all_tabs.size() + 1):
		tc.current_tab = idx
		await process_frame

	# Populate sub-views on Frameworks and ProppLab, set non-zero stage/scope on Studio/Screenplay.
	for sv: int in range(5):
		fw_tab.call(&"_switch_sub_view", sv, false)
	for sv: int in range(3):
		propp_tab.call(&"_switch_sub_view", sv)
	studio_tab.call(&"_switch_stage", 2, false)
	script_tab.set(&"_scope_chapter_id", "ch_1")

	# Hide all 6 tabs by switching to Neutral.
	tc.current_tab = 0
	await process_frame

	# =========================================================================
	# 1. Combined hidden project + chapter + language switches -> ZERO rebuilds
	# =========================================================================
	var c_ref_r0: int = int(ref_tab.get(&"_refresh_count"))
	var c_ref_l0: int = int(ref_tab.get(&"_locale_refresh_count"))
	var c_st_p0: int = int(studio_tab.get(&"_project_load_ui_count"))
	var c_st_c0: int = int(studio_tab.get(&"_chapter_load_ui_count"))
	var c_st_l0: int = int(studio_tab.get(&"_locale_refresh_count"))
	var c_sc_r0: int = int(script_tab.get(&"_reload_count"))
	var c_sc_l0: int = int(script_tab.get(&"_locale_refresh_count"))
	var c_fw_l0: int = int(fw_tab.get(&"_locale_refresh_count"))
	var c_pr_l0: int = int(propp_tab.get(&"_locale_refresh_count"))
	var c_ai_l0: int = int(ai_tab.get(&"_locale_refresh_count"))
	var ds_loads0: int = int(ds.get(&"_project_load_count"))

	ds.call(&"set_active_project", TEST_PROJ_B)
	events.emit_signal(&"active_chapter_changed", TEST_PROJ_B, "ch_2")
	ds.call(&"set_language", "ru")
	await process_frame

	var hidden_ds_loads: int = int(ds.get(&"_project_load_count")) - ds_loads0 - 1
	_check(
		hidden_ds_loads == 0,
		"Zero hidden-tab DataStore.load_project calls (got %d)" % hidden_ds_loads
	)
	_check(
		int(ref_tab.get(&"_refresh_count")) == c_ref_r0
		and int(ref_tab.get(&"_locale_refresh_count")) == c_ref_l0
		and not ref_tab.is_processing(),
		"RefBoardTab executes zero rebuilds and stays idle while hidden"
	)
	_check(
		int(studio_tab.get(&"_project_load_ui_count")) == c_st_p0
		and int(studio_tab.get(&"_chapter_load_ui_count")) == c_st_c0
		and int(studio_tab.get(&"_locale_refresh_count")) == c_st_l0,
		"BeatStudioTab executes zero rebuilds while hidden"
	)
	_check(
		int(script_tab.get(&"_reload_count")) == c_sc_r0
		and int(script_tab.get(&"_locale_refresh_count")) == c_sc_l0,
		"ScreenplayTab executes zero rebuilds while hidden"
	)
	_check(
		int(fw_tab.get(&"_locale_refresh_count")) == c_fw_l0,
		"FrameworksLessonsTab executes zero locale rebuilds while hidden"
	)
	_check(
		int(propp_tab.get(&"_locale_refresh_count")) == c_pr_l0,
		"ProppLabTab executes zero locale rebuilds while hidden"
	)
	_check(
		int(ai_tab.get(&"_locale_refresh_count")) == c_ai_l0,
		"AISettingsTab executes zero locale rebuilds while hidden"
	)

	# =========================================================================
	# 2. Single-flush equivalence on show after combined changes
	# =========================================================================
	var loc: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript

	# RefBoardTab (index 1)
	tc.current_tab = 1
	await process_frame
	var ref_proj: Dictionary = ref_tab.get(&"_project") as Dictionary
	var ref_add_btn: Button = ref_tab.get(&"_add_images_btn") as Button
	_check(
		int(ref_tab.get(&"_refresh_count")) - c_ref_r0 == 1
		and int(ref_tab.get(&"_locale_refresh_count")) - c_ref_l0 == 1,
		"RefBoardTab runs exactly 1 refresh and 1 locale update on show"
	)
	_check(
		str(ref_proj.get("id", "")) == TEST_PROJ_B
		and str(ref_proj.get("active_chapter_id", "")) == "ch_2"
		and ref_add_btn.text == str(loc.call(&"t", "ref_add_images_btn")),
		"RefBoardTab shows latest project, chapter ch_2, and RU locale on show"
	)

	# BeatStudioTab (index 2)
	tc.current_tab = 2
	await process_frame
	var st_proj: Dictionary = studio_tab.get(&"_project") as Dictionary
	_check(
		int(studio_tab.get(&"_project_load_ui_count")) - c_st_p0 == 1
		and int(studio_tab.get(&"_chapter_load_ui_count")) - c_st_c0 == 1
		and int(studio_tab.get(&"_locale_refresh_count")) - c_st_l0 == 1,
		"BeatStudioTab runs exactly 1 project load, 1 chapter load, and 1 locale update on show"
	)
	_check(
		str(st_proj.get("id", "")) == TEST_PROJ_B
		and str(st_proj.get("active_chapter_id", "")) == "ch_2"
		and int(studio_tab.get(&"_active_stage")) == 0,
		"BeatStudioTab shows latest project, chapter ch_2, and resets stage to 0 on project switch"
	)

	# ScreenplayTab (index 3)
	tc.current_tab = 3
	await process_frame
	var sc_proj: Dictionary = script_tab.get(&"_project") as Dictionary
	var sc_renum_btn: Button = script_tab.get(&"_renumber_btn") as Button
	_check(
		int(script_tab.get(&"_reload_count")) - c_sc_r0 == 1
		and int(script_tab.get(&"_locale_refresh_count")) - c_sc_l0 == 1,
		"ScreenplayTab runs exactly 1 reload and 1 locale update on show"
	)
	_check(
		str(sc_proj.get("id", "")) == TEST_PROJ_B
		and str(script_tab.get(&"_scope_chapter_id")) == ""
		and sc_renum_btn.text == str(loc.call(&"t", "script_renumber_btn")),
		"ScreenplayTab shows latest project, resets scope to all chapters, and applies RU locale"
	)

	# FrameworksLessonsTab (index 4)
	tc.current_tab = 4
	await process_frame
	var fw_btn: Button = fw_tab.get(&"_frameworks_sub_btn") as Button
	_check(
		int(fw_tab.get(&"_locale_refresh_count")) - c_fw_l0 == 1
		and fw_btn.text == str(loc.call(&"t", "subtab_fw_list")),
		"FrameworksLessonsTab runs exactly 1 locale flush and renders RU text on show"
	)

	# ProppLabTab (index 5)
	tc.current_tab = 5
	await process_frame
	var pr_btn: Button = propp_tab.get(&"_palette_sub_btn") as Button
	_check(
		int(propp_tab.get(&"_locale_refresh_count")) - c_pr_l0 == 1
		and pr_btn.text == str(loc.call(&"t", "subtab_propp_palette")),
		"ProppLabTab runs exactly 1 locale flush and renders RU text on show"
	)

	# AISettingsTab (index 6)
	tc.current_tab = 6
	await process_frame
	var ai_hdr: Label = ai_tab.get(&"_provider_title_label") as Label
	_check(
		int(ai_tab.get(&"_locale_refresh_count")) - c_ai_l0 == 1
		and ai_hdr.text == str(loc.call(&"t", "active_provider_hdr")),
		"AISettingsTab runs exactly 1 locale flush and renders RU text on show"
	)

	# =========================================================================
	# 3. Dirty-edit safety on hidden project switch (RefBoard, BeatStudio, Screenplay)
	# =========================================================================
	tc.current_tab = 0
	await process_frame

	# 3a. RefBoardTab pending view + card save on TEST_PROJ_B before switching to TEST_PROJ_A
	var rb_proj_b: Dictionary = ref_tab.get(&"_project") as Dictionary
	var rb_ch2: Dictionary = (rb_proj_b["chapters"] as Array)[1] as Dictionary
	var rb_dict: Dictionary = rb_ch2["ref_board"] as Dictionary
	rb_dict["view_offset"] = [77.0, 88.0]
	rb_dict["zoom"] = 1.75
	ref_tab.set(&"_pending_card_save", true)
	ref_tab.set(&"_pending_card_project_id", TEST_PROJ_B)
	ref_tab.set(&"_pending_view_save", true)
	ref_tab.set(&"_pending_view_project_id", TEST_PROJ_B)

	ds.call(&"set_active_project", TEST_PROJ_A)
	await process_frame

	var saved_b_ref: Dictionary = ds.call(&"load_project", TEST_PROJ_B) as Dictionary
	var saved_b_ref_ch2: Dictionary = (saved_b_ref["chapters"] as Array)[1] as Dictionary
	var saved_b_rb: Dictionary = saved_b_ref_ch2["ref_board"] as Dictionary
	_check(
		is_equal_approx(float(saved_b_rb.get("zoom", 0.0)), 1.75)
		and not bool(ref_tab.get(&"_pending_card_save"))
		and not bool(ref_tab.get(&"_pending_view_save"))
		and bool(ref_tab.get(&"_project_dirty")),
		"RefBoardTab flushed pending card/view saves to previous project TEST_PROJ_B before deferring"
	)

	# Switch back to TEST_PROJ_B (visible on Studio/Screenplay so they load B, then hide)
	ds.call(&"set_active_project", TEST_PROJ_B)
	tc.current_tab = 2
	await process_frame
	tc.current_tab = 3
	await process_frame
	tc.current_tab = 0
	await process_frame

	# 3b. BeatStudioTab pending treatment edit + ScreenplayTab pending script edit on TEST_PROJ_B
	var st_proj_b: Dictionary = studio_tab.get(&"_project") as Dictionary
	var st_active_ch_id: String = str(st_proj_b.get("active_chapter_id", "ch_1"))
	var story_out: TextEdit = studio_tab.get(&"_story_output") as TextEdit
	story_out.text = "UNSAVED BETA TREATMENT FOR PROJ B"
	studio_tab.set(&"_story_text", "UNSAVED BETA TREATMENT FOR PROJ B")
	studio_tab.set(&"_story_dirty", true)

	var script_edit: CodeEdit = script_tab.get(&"_script_edit") as CodeEdit
	var cur_beat: Dictionary = script_tab.get(&"_current_beat") as Dictionary
	var cur_bkey: String = "%s::%s" % [
		str(cur_beat.get("chapter_id", "")), str(cur_beat.get("beat_uid", ""))
	]
	script_edit.text = "INT. BETA BUNKER - NIGHT\n\nUNSAVED SCRIPT FOR PROJ B."
	script_tab.set(&"_dirty_script", true)

	# Switch active project from TEST_PROJ_B -> TEST_PROJ_A while all tabs are hidden!
	ds.call(&"set_active_project", TEST_PROJ_A)
	await process_frame

	var saved_b: Dictionary = ds.call(&"load_project", TEST_PROJ_B) as Dictionary
	var saved_a: Dictionary = ds.call(&"load_project", TEST_PROJ_A) as Dictionary
	var saved_b_ch: Dictionary = {}
	for ch_v: Variant in (saved_b["chapters"] as Array):
		if ch_v is Dictionary and str((ch_v as Dictionary).get("id", "")) == st_active_ch_id:
			saved_b_ch = ch_v as Dictionary
			break
	var saved_b_bs: Dictionary = (saved_b["script"] as Dictionary)["beat_scripts"] as Dictionary
	var saved_a_bs: Dictionary = (saved_a["script"] as Dictionary)["beat_scripts"] as Dictionary

	_check(
		str(saved_b_ch.get("story_text", "")) == "UNSAVED BETA TREATMENT FOR PROJ B",
		"BeatStudioTab flushed pending treatment edit to previous project TEST_PROJ_B"
	)
	_check(
		str(saved_b_bs.get(cur_bkey, "")) == "INT. BETA BUNKER - NIGHT\n\nUNSAVED SCRIPT FOR PROJ B.",
		"ScreenplayTab flushed pending script edit to previous project TEST_PROJ_B"
	)
	var saved_a_ch1: Dictionary = (saved_a["chapters"] as Array)[0] as Dictionary
	_check(
		str(saved_a_ch1.get("story_text", "")) != "UNSAVED BETA TREATMENT FOR PROJ B"
		and not saved_a_bs.values().has("INT. BETA BUNKER - NIGHT\n\nUNSAVED SCRIPT FOR PROJ B."),
		"Flushing previous project edits did NOT clobber newly opened TEST_PROJ_A"
	)

	# =========================================================================
	# 4. Cross-tab routing handlers flush pending project/chapter dirty flags
	# =========================================================================
	# Right now active project is TEST_PROJ_A, while hidden BeatStudioTab & ScreenplayTab
	# still hold TEST_PROJ_B with _project_dirty == true!
	_check(
		bool(studio_tab.get(&"_project_dirty")) == true
		and bool(script_tab.get(&"_project_dirty")) == true,
		"BeatStudioTab and ScreenplayTab are project-dirty before cross-tab routing"
	)

	# Emit active_chapter_changed to ch_2 on TEST_PROJ_A while hidden, then route beat add.
	events.emit_signal(&"active_chapter_changed", TEST_PROJ_A, "ch_2")
	studio_tab.call(&"_on_add_beat_to_studio", 7)
	var routed_st_proj: Dictionary = studio_tab.get(&"_project") as Dictionary
	_check(
		str(routed_st_proj.get("id", "")) == TEST_PROJ_A
		and str(routed_st_proj.get("active_chapter_id", "")) == "ch_2"
		and not bool(studio_tab.get(&"_project_dirty"))
		and not bool(studio_tab.get(&"_chapter_dirty")),
		"BeatStudioTab._on_add_beat_to_studio flushed pending project and chapter before mutating"
	)

	# Route open_beat_in_script while ScreenplayTab is still project-dirty on TEST_PROJ_A.
	script_tab.call(&"_on_open_beat_in_script", TEST_PROJ_A, "ch_2", "a0_r0_c0", "b_2_0_0_0")
	var routed_sc_proj: Dictionary = script_tab.get(&"_project") as Dictionary
	var routed_sc_beat: Dictionary = script_tab.get(&"_current_beat") as Dictionary
	_check(
		str(routed_sc_proj.get("id", "")) == TEST_PROJ_A
		and str(routed_sc_beat.get("beat_uid", "")) == "b_2_0_0_0"
		and not bool(script_tab.get(&"_project_dirty")),
		"ScreenplayTab._on_open_beat_in_script flushed pending project and loaded target beat"
	)

	# Also verify BeatStudioTab._on_focus_beat_in_studio, _on_send_formula_to_studio,
	# _on_use_framework_in_studio, and _on_use_craft_lens_in_studio flush when project-dirty.
	ds.call(&"set_active_project", TEST_PROJ_B)
	_check(
		bool(studio_tab.get(&"_project_dirty")) == true,
		"BeatStudioTab marked dirty on switch to B"
	)
	studio_tab.call(&"_on_focus_beat_in_studio", TEST_PROJ_B, "ch_2", "a0_r0_c0")
	var focused_st_proj: Dictionary = studio_tab.get(&"_project") as Dictionary
	_check(
		str(focused_st_proj.get("id", "")) == TEST_PROJ_B
		and str(focused_st_proj.get("active_chapter_id", "")) == "ch_2"
		and not bool(studio_tab.get(&"_project_dirty")),
		"BeatStudioTab._on_focus_beat_in_studio flushed pending project and focused chapter ch_2"
	)

	ds.call(&"set_active_project", TEST_PROJ_A)
	var formula_beats: Array[int] = [1, 5]
	studio_tab.call(&"_on_send_formula_to_studio", formula_beats, "propp", "note", {})
	_check(
		str((studio_tab.get(&"_project") as Dictionary).get("id", "")) == TEST_PROJ_A
		and not bool(studio_tab.get(&"_project_dirty")),
		"BeatStudioTab._on_send_formula_to_studio flushed pending project before mutating"
	)

	ds.call(&"set_active_project", TEST_PROJ_B)
	studio_tab.call(&"_on_use_framework_in_studio", "campbell", "")
	_check(
		str((studio_tab.get(&"_project") as Dictionary).get("id", "")) == TEST_PROJ_B
		and not bool(studio_tab.get(&"_project_dirty")),
		"BeatStudioTab._on_use_framework_in_studio flushed pending project before mutating"
	)

	ds.call(&"set_active_project", TEST_PROJ_A)
	studio_tab.call(&"_on_use_craft_lens_in_studio", "ostranenie")
	_check(
		str((studio_tab.get(&"_project") as Dictionary).get("id", "")) == TEST_PROJ_A
		and not bool(studio_tab.get(&"_project_dirty")),
		"BeatStudioTab._on_use_craft_lens_in_studio flushed pending project before mutating"
	)

	# Cleanup.
	root.remove_child(tc)
	tc.free()
	ds.call(&"delete_project", TEST_PROJ_A)
	ds.call(&"delete_project", TEST_PROJ_B)
	ds.call(&"set_language", prev_lang)
	ds.call(&"set_active_project", prev_active)

	print("=== Hidden Tab Dirty Flags Summary: %d passed, %d failed ===" % [_passes, _failures])
	_done = true
	quit(0 if _failures == 0 else 1)


func _build_project(pid: String, title: String, prefix: String) -> Dictionary:
	var chapters: Array[Dictionary] = []
	var beat_scripts: Dictionary = {}
	for ch_idx: int in range(1, 3):
		var cells: Dictionary = {}
		var uid: String = "b_%d_0_0_0" % ch_idx
		cells["a0_r0_c0"] = {
			"beat_uid": uid,
			"seq_code": "%02d00" % ch_idx,
			"custom_title": "%s Beat Ch%d" % [prefix, ch_idx],
			"beat_ids": [1],
			"notes": "%s notes ch%d" % [prefix, ch_idx],
			"locked": false
		}
		beat_scripts["ch_%d::%s" % [ch_idx, uid]] = "INT. %s CH%d - DAY\n\nBody." % [prefix, ch_idx]
		chapters.append({
			"id": "ch_%d" % ch_idx,
			"title": "%s Chapter %d" % [prefix, ch_idx],
			"mission": "%s Objective %d" % [prefix, ch_idx],
			"story_text": "%s saved treatment ch%d" % [prefix, ch_idx],
			"matrix": {"act_count": 2, "cols_per_act": 2, "rows": 2, "cells": cells},
			"ref_board": {
				"view_offset": [0.0, 0.0],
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
		"bible": {"world": prefix, "characters": prefix, "items": prefix},
		"chapters": chapters,
		"script": {"beat_scripts": beat_scripts}
	}
