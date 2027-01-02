## Headless regression suite for centralized edit flushes on close, switch, duplicate, and export.
extends SceneTree

var _started: bool = false
var _passes: int = 0
var _failures: int = 0
var _created_pids: Array[String] = []
var _temp_files: Array[String] = []


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_async_suite()
	return false


func _run_async_suite() -> void:
	print("=== Centralized Edit Flush Lifecycle Checks ===")
	var ds: Node = root.get_node_or_null("DataStore")
	var ev: Node = root.get_node_or_null("Events")
	if ds == null or ev == null:
		_check(false, "DataStore and Events autoloads are available")
		quit(1)
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	var prev_export_dir: String = str(ds.get(&"md_export_dir"))
	var tmp_export_dir: String = ProjectSettings.globalize_path("user://_test_flush_exports")
	DirAccess.make_dir_recursive_absolute(tmp_export_dir)
	ds.set(&"md_export_dir", tmp_export_dir)

	await _test_screenplay_close_exit_reparent_and_idempotency(ds, ev)
	await _test_beat_studio_unified_flush_and_guards(ds, ev)
	await _test_split_view_project_switch_flushes_both_tabs(ds, ev)
	await _test_duplicate_and_export_flushes_and_non_active_guard(ds, ev, tmp_export_dir)
	await _test_projects_tab_gdd_and_structured_export_flushes(ds, ev, tmp_export_dir)

	ds.set(&"md_export_dir", prev_export_dir)
	for pid: String in _created_pids:
		ds.call(&"delete_project", pid)
	_created_pids.clear()
	for fpath: String in _temp_files:
		if FileAccess.file_exists(fpath):
			DirAccess.remove_absolute(fpath)
	_temp_files.clear()
	ds.call(&"set_active_project", prev_active)

	print("=== Edit Flush Lifecycle Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)


func _make_test_project(ds: Node, title: String) -> String:
	var created: Dictionary = ds.call(&"create_project", title, 1, 2, 2)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		return ""
	_created_pids.append(pid)
	var proj: Dictionary = ds.call(&"load_project", pid)
	var chs: Array = proj["chapters"] as Array
	var ch1: Dictionary = chs[0] as Dictionary
	((ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Opening Scene",
		"beat_ids": [1],
		"notes": "Initial notes",
		"locked": false
	}
	var ch2: Dictionary = {
		"id": "ch_2",
		"title": "Chapter 2",
		"mission": "",
		"continuity_summary": "",
		"matrix": {"act_count": 1, "cols_per_act": 2, "rows": 2, "cells": {}},
		"beat_bank": []
	}
	chs.append(ch2)
	ds.call(&"save_project", pid, proj, "", "")
	return pid


func _test_screenplay_close_exit_reparent_and_idempotency(ds: Node, ev: Node) -> void:
	var pid: String = _make_test_project(ds, "Flush Screenplay Test")
	ds.call(&"set_active_project", pid)
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var stab: Node = packed.instantiate()
	root.add_child(stab)
	await process_frame

	var script_edit: TextEdit = stab.get(&"_script_edit") as TextEdit
	var seq_edit: LineEdit = stab.get(&"_seq_edit") as LineEdit
	var title_edit: LineEdit = stab.get(&"_title_edit") as LineEdit
	var tp_title_edit: LineEdit = stab.get(&"_inline_tp_title_edit") as LineEdit
	_check(
		script_edit != null and seq_edit != null and title_edit != null and tp_title_edit != null,
		"ScreenplayTab exposes script, seq, title, and inline title-page editors"
	)

	# 1) WM_CLOSE_REQUEST via DataStore flushes all dirty ScreenplayTab fields & history.
	var hist: RefCounted = ds.get(&"history") as RefCounted
	var hist_before: int = (hist.call(&"get_entries_meta") as Array).size() if hist != null else 0
	var save_count: Array[int] = [0]
	var on_saved: Callable = func(_p: String) -> void: save_count[0] += 1
	ev.connect(&"project_saved", on_saved)

	script_edit.text = "INT. BUNKER - NIGHT\n\nClose-request screenplay edit."
	stab.set(&"_dirty_script", true)
	seq_edit.text = "0150"
	stab.set(&"_dirty_seq", true)
	title_edit.text = "Updated Opening"
	stab.set(&"_dirty_title", true)
	tp_title_edit.text = "THE FLUSHED DRAFT"
	stab.set(&"_dirty_title_page", true)

	ds.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)

	var reloaded: Dictionary = ds.call(&"load_project", pid)
	var bs: Dictionary = (reloaded["script"] as Dictionary)["beat_scripts"] as Dictionary
	var tp: Dictionary = (reloaded["script"] as Dictionary)["title_page"] as Dictionary
	var cell: Dictionary = (
		(((reloaded["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"] as Dictionary
	var hist_after_first: int = (
		(hist.call(&"get_entries_meta") as Array).size() if hist != null else 0
	)
	_check(
		str(bs.get("ch_1::b_1", "")) == "INT. BUNKER - NIGHT\n\nClose-request screenplay edit.",
		"DataStore WM_CLOSE_REQUEST flushes dirty ScreenplayTab _script_edit to disk"
	)
	_check(
		str(cell.get("seq_code", "")) == "0150"
		and str(cell.get("custom_title", "")) == "Updated Opening",
		"DataStore WM_CLOSE_REQUEST flushes dirty ScreenplayTab _seq_edit and _title_edit"
	)
	_check(
		str(tp.get("title", "")) == "THE FLUSHED DRAFT",
		"DataStore WM_CLOSE_REQUEST flushes dirty ScreenplayTab inline title page"
	)
	_check(
		hist_after_first > hist_before,
		"DataStore WM_CLOSE_REQUEST records ScreenplayTab edits in undo history"
	)

	# 2) Repeated close notifications and flush signals are idempotent (0 extra saves/history).
	var saves_after_first: int = save_count[0]
	ds.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	stab.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ev.emit_signal(&"flush_pending_edits_requested")
	var hist_after_repeat: int = (
		(hist.call(&"get_entries_meta") as Array).size() if hist != null else 0
	)
	_check(
		save_count[0] == saves_after_first and hist_after_repeat == hist_after_first,
		"Repeated ScreenplayTab close flushes are idempotent (no duplicate saves or history)"
	)

	# 3) _reparenting guard prevents _exit_tree() from flushing during Split View reparenting.
	save_count[0] = 0
	script_edit.text = "INT. SPLIT DOCK - DAY\n\nReparenting draft."
	stab.set(&"_dirty_script", true)
	stab.call(&"set_reparenting", true)
	root.remove_child(stab)
	var during_reparent: Dictionary = ds.call(&"load_project", pid)
	var bs_reparent: Dictionary = (during_reparent["script"] as Dictionary)["beat_scripts"]
	_check(
		save_count[0] == 0
		and bool(stab.get(&"_dirty_script"))
		and str(bs_reparent.get("ch_1::b_1", "")) != "INT. SPLIT DOCK - DAY\n\nReparenting draft.",
		"ScreenplayTab._exit_tree() skips flush while _reparenting is true"
	)

	# 4) Re-attaching and exiting with _reparenting=false flushes dirty edits.
	root.add_child(stab)
	stab.call(&"set_reparenting", false)
	root.remove_child(stab)
	var after_exit: Dictionary = ds.call(&"load_project", pid)
	var bs_exit: Dictionary = (after_exit["script"] as Dictionary)["beat_scripts"]
	_check(
		save_count[0] == 1
		and str(bs_exit.get("ch_1::b_1", "")) == "INT. SPLIT DOCK - DAY\n\nReparenting draft.",
		"ScreenplayTab._exit_tree() flushes dirty edits when _reparenting is false"
	)

	ev.disconnect(&"project_saved", on_saved)
	stab.free()


func _test_beat_studio_unified_flush_and_guards(ds: Node, ev: Node) -> void:
	var pid: String = _make_test_project(ds, "Flush BeatStudio Test")
	ds.call(&"set_active_project", pid)
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var btab: Control = packed.instantiate() as Control
	root.add_child(btab)
	await process_frame

	var save_count: Array[int] = [0]
	var on_saved: Callable = func(_p: String) -> void: save_count[0] += 1
	ev.connect(&"project_saved", on_saved)

	# 1) Edit story_output + all 7 Bible fields + mission + Propp archetype + Continuity Recap.
	var story_edit: TextEdit = btab.get(&"_story_output") as TextEdit
	story_edit.text = "Flushed story treatment text."
	btab.call(&"_on_story_output_text_changed")
	(btab.get(&"_characters_edit") as TextEdit).text = "Heroine Maya"
	(btab.get(&"_world_edit") as TextEdit).text = "Sunken Observatory"
	(btab.get(&"_items_edit") as TextEdit).text = "Brass Astrolabe"
	(btab.get(&"_enemies_edit") as TextEdit).text = "Clockwork Warden"
	(btab.get(&"_protagonist_edit") as TextEdit).text = "Maya the Cartographer"
	(btab.get(&"_mechanics_edit") as TextEdit).text = "Tide-timed stealth"
	(btab.get(&"_tone_edit") as TextEdit).text = "Melancholic wonder"
	(btab.get(&"_story_mission_edit") as TextEdit).text = "Map the flooded vault"
	var propp_ui: Dictionary = btab.get(&"_propp_ui") as Dictionary
	var propp_edits: Dictionary = propp_ui.get("edits", {}) as Dictionary
	var hero_edit: LineEdit = propp_edits.get("hero") as LineEdit
	if hero_edit != null:
		hero_edit.text = "Maya"
	var cont_ui: Dictionary = btab.get(&"_continuity_ui") as Dictionary
	var recap_edit: TextEdit = cont_ui.get("recap_edit") as TextEdit
	if recap_edit != null:
		recap_edit.text = "Maya survived the breach."

	var hist: RefCounted = ds.get(&"history") as RefCounted
	var hist_before: int = (hist.call(&"get_entries_meta") as Array).size() if hist != null else 0

	ds.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)

	var reloaded: Dictionary = ds.call(&"load_project", pid)
	var bible: Dictionary = reloaded["bible"] as Dictionary
	var ch1: Dictionary = (reloaded["chapters"] as Array)[0] as Dictionary
	var propp_arch: Dictionary = bible.get("propp_archetypes", {}) as Dictionary
	var hist_after: int = (hist.call(&"get_entries_meta") as Array).size() if hist != null else 0

	_check(
		str(ch1.get("story_text", "")) == "Flushed story treatment text.",
		"BeatStudioTab WM_CLOSE_REQUEST flushes dirty story_output"
	)
	_check(
		str(bible.get("characters", "")) == "Heroine Maya"
		and str(bible.get("world", "")) == "Sunken Observatory"
		and str(bible.get("items", "")) == "Brass Astrolabe"
		and str(bible.get("enemies", "")) == "Clockwork Warden"
		and str(bible.get("protagonist", "")) == "Maya the Cartographer"
		and str(bible.get("gameplay_mechanics", "")) == "Tide-timed stealth"
		and str(bible.get("tone_constraints", "")) == "Melancholic wonder",
		"BeatStudioTab WM_CLOSE_REQUEST flushes all 7 Game Bible fields"
	)
	_check(
		str(ch1.get("mission", "")) == "Map the flooded vault"
		and str(propp_arch.get("hero", "")) == "Maya"
		and str(ch1.get("continuity_summary", "")) == "Maya survived the breach.",
		"BeatStudioTab WM_CLOSE_REQUEST flushes mission, Propp archetype, and continuity recap"
	)

	# 2) Idempotency: repeated close/flush produces 0 extra saves and 0 extra history entries.
	var saves_after_first: int = save_count[0]
	ds.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	btab.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ev.emit_signal(&"flush_pending_edits_requested")
	var hist_after_repeat: int = (
		(hist.call(&"get_entries_meta") as Array).size() if hist != null else 0
	)
	_check(
		save_count[0] == saves_after_first and hist_after_repeat == hist_after and hist_after > hist_before,
		"Repeated BeatStudioTab flushes are idempotent with no duplicate history snapshots"
	)

	# 3) Visibility hide flushes pitch_text and Game Bible edits.
	btab.set(&"_showing_pitch_output", true)
	story_edit.text = "Hidden-tab pitch draft."
	btab.call(&"_on_story_output_text_changed")
	(btab.get(&"_world_edit") as TextEdit).text = "Sunken Observatory v2"
	btab.visible = false
	var after_hide: Dictionary = ds.call(&"load_project", pid)
	var ch_hide: Dictionary = (after_hide["chapters"] as Array)[0] as Dictionary
	_check(
		str(ch_hide.get("pitch_text", "")) == "Hidden-tab pitch draft."
		and str((after_hide["bible"] as Dictionary).get("world", "")) == "Sunken Observatory v2",
		"Hiding BeatStudioTab flushes pending pitch and Game Bible edits"
	)
	btab.visible = true

	# 4) _owns_ai_stream guard prevents partial AI tokens from saving as manual story edits.
	btab.set(&"_showing_pitch_output", false)
	btab.set(&"_owns_ai_stream", true)
	story_edit.text = "PARTIAL AI STREAM TOKEN..."
	btab.set(&"_story_dirty", true)
	(btab.get(&"_tone_edit") as TextEdit).text = "Tense noir"
	ev.emit_signal(&"flush_pending_edits_requested")
	var after_stream_flush: Dictionary = ds.call(&"load_project", pid)
	var ch_stream: Dictionary = (after_stream_flush["chapters"] as Array)[0] as Dictionary
	_check(
		str(ch_stream.get("story_text", "")) == "Flushed story treatment text."
		and str((after_stream_flush["bible"] as Dictionary).get("tone_constraints", "")) == "Tense noir",
		"BeatStudioTab skips story commit while _owns_ai_stream is true without dropping Bible edits"
	)
	btab.set(&"_owns_ai_stream", false)
	btab.set(&"_story_dirty", false)

	# 5) _exit_tree() flushes uncommitted edits.
	(btab.get(&"_characters_edit") as TextEdit).text = "Heroine Maya (Exit Flush)"
	root.remove_child(btab)
	var after_exit: Dictionary = ds.call(&"load_project", pid)
	_check(
		str((after_exit["bible"] as Dictionary).get("characters", "")) == "Heroine Maya (Exit Flush)",
		"BeatStudioTab._exit_tree() flushes uncommitted Game Bible edits"
	)

	ev.disconnect(&"project_saved", on_saved)
	btab.free()


func _test_split_view_project_switch_flushes_both_tabs(ds: Node, _ev: Node) -> void:
	var pid_a: String = _make_test_project(ds, "Switch Outgoing A")
	var pid_b: String = _make_test_project(ds, "Switch Incoming B")
	ds.call(&"set_active_project", pid_a)

	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn")
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	await process_frame

	main_ui.call(&"set_split_mode", true, false)
	await process_frame

	var btab: Node = main_ui.call(&"get_workspace_tab", 2) as Node
	var stab: Node = main_ui.call(&"get_workspace_tab", 3) as Node
	_check(btab != null and stab != null, "MainController Split View provides BeatStudioTab and ScreenplayTab")

	# Make uncommitted edits in both panes while in Split View.
	(btab.get(&"_story_mission_edit") as TextEdit).text = "Preserve across split switch"
	var script_edit: TextEdit = stab.get(&"_script_edit") as TextEdit
	script_edit.text = "EXT. ROOFTOP - DAWN\n\nSaved before project switch."
	stab.set(&"_dirty_script", true)

	# Switch active project from A to B.
	ds.call(&"set_active_project", pid_b)
	await process_frame

	var proj_a_after: Dictionary = ds.call(&"load_project", pid_a)
	var ch_a: Dictionary = (proj_a_after["chapters"] as Array)[0] as Dictionary
	var bs_a: Dictionary = (proj_a_after["script"] as Dictionary)["beat_scripts"] as Dictionary
	_check(
		str(ch_a.get("mission", "")) == "Preserve across split switch"
		and str(bs_a.get("ch_1::b_1", "")) == "EXT. ROOFTOP - DAWN\n\nSaved before project switch.",
		"DataStore.set_active_project() flushes both BeatStudioTab and ScreenplayTab in Split View"
	)

	# Also verify MainController WM_CLOSE_REQUEST emits flush_pending_edits_requested.
	(btab.get(&"_world_edit") as TextEdit).text = "Main close world edit"
	main_ui.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var proj_b_after: Dictionary = ds.call(&"load_project", pid_b)
	_check(
		str((proj_b_after["bible"] as Dictionary).get("world", "")) == "Main close world edit",
		"MainController WM_CLOSE_REQUEST flushes active writing tab edits"
	)

	root.remove_child(main_ui)
	main_ui.free()
	await process_frame


func _test_duplicate_and_export_flushes_and_non_active_guard(
	ds: Node, ev: Node, tmp_export_dir: String
) -> void:
	var pid_a: String = _make_test_project(ds, "Export Active A")
	var pid_b: String = _make_test_project(ds, "Export Inactive B")
	ds.call(&"set_active_project", pid_a)

	var btab: Control = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	).instantiate() as Control
	var stab: Control = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	).instantiate() as Control
	var rtab: Control = (
		ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn") as PackedScene
	).instantiate() as Control
	root.add_child(btab)
	root.add_child(stab)
	root.add_child(rtab)
	await process_frame

	# 1) Guard: duplicating or exporting a NON-active project must NOT emit flush.
	var flush_count: Array[int] = [0]
	var on_flush: Callable = func() -> void: flush_count[0] += 1
	ev.connect(&"flush_pending_edits_requested", on_flush)

	(btab.get(&"_world_edit") as TextEdit).text = "Still uncommitted on A"
	var dup_b: Dictionary = ds.call(&"duplicate_project", pid_b)
	var dup_b_id: String = str(dup_b.get("id", ""))
	if not dup_b_id.is_empty():
		_created_pids.append(dup_b_id)
	var json_b_path: String = tmp_export_dir.path_join("inactive_b.json")
	_temp_files.append(json_b_path)
	ds.call(&"export_project_json", pid_b, json_b_path)
	_check(
		flush_count[0] == 0,
		"DataStore duplicate/export skips flush when target project_id != active_project_id"
	)

	# 2) Duplicate active project captures BeatStudioTab and ScreenplayTab pending edits.
	var script_edit: TextEdit = stab.get(&"_script_edit") as TextEdit
	script_edit.text = "INT. LAB - DAY\n\nDuplicate captures this."
	stab.set(&"_dirty_script", true)

	var dup_a: Dictionary = ds.call(&"duplicate_project", pid_a)
	var dup_a_id: String = str(dup_a.get("id", ""))
	if not dup_a_id.is_empty():
		_created_pids.append(dup_a_id)
	var dup_bs: Dictionary = (dup_a["script"] as Dictionary)["beat_scripts"] as Dictionary
	_check(
		flush_count[0] == 1
		and str((dup_a["bible"] as Dictionary).get("world", "")) == "Still uncommitted on A"
		and str(dup_bs.get("ch_1::b_1", "")) == "INT. LAB - DAY\n\nDuplicate captures this.",
		"DataStore.duplicate_project() flushes BeatStudioTab and ScreenplayTab edits"
	)

	# 2b) RefBoardTab pending view save is flushed on duplicate_project().
	var rproj: Dictionary = rtab.get(&"_project") as Dictionary
	var rchs: Array = rproj["chapters"] as Array
	var rch1: Dictionary = rchs[0] as Dictionary
	var rb_dict: Dictionary = rch1.get("ref_board", {}) as Dictionary
	rb_dict["view_offset"] = [321.0, 654.0]
	rb_dict["zoom"] = 1.5
	rch1["ref_board"] = rb_dict
	rtab.set(&"_pending_view_save", true)
	rtab.set(&"_pending_view_project_id", pid_a)
	var dup_ref: Dictionary = ds.call(&"duplicate_project", pid_a)
	var dup_ref_id: String = str(dup_ref.get("id", ""))
	if not dup_ref_id.is_empty():
		_created_pids.append(dup_ref_id)
	var dup_ref_ch1: Dictionary = (dup_ref["chapters"] as Array)[0] as Dictionary
	var dup_ref_rb: Dictionary = dup_ref_ch1.get("ref_board", {}) as Dictionary
	var dup_ref_off: Array = dup_ref_rb.get("view_offset", [0.0, 0.0]) as Array
	_check(
		not bool(rtab.get(&"_pending_view_save"))
		and dup_ref_off.size() >= 2
		and is_equal_approx(float(dup_ref_off[0]), 321.0)
		and is_equal_approx(float(dup_ref_rb.get("zoom", 0.0)), 1.5),
		"DataStore.duplicate_project() flushes RefBoardTab pending view saves"
	)

	# 3) export_project_json() captures pending edits.
	(btab.get(&"_items_edit") as TextEdit).text = "Export JSON Relic"
	var json_a_path: String = tmp_export_dir.path_join("active_a.json")
	_temp_files.append(json_a_path)
	var exported_json_path: String = str(ds.call(&"export_project_json", pid_a, json_a_path))
	var json_txt: String = FileAccess.get_file_as_string(exported_json_path)
	_check(
		not exported_json_path.is_empty() and json_txt.contains("Export JSON Relic"),
		"DataStore.export_project_json() flushes and includes pending BeatStudioTab edits"
	)

	# 4) export_project_bundle() captures pending edits.
	script_edit.text = "EXT. DOCK - NIGHT\n\nSync bundle edit."
	stab.set(&"_dirty_script", true)
	var sync_res: Dictionary = ds.call(&"export_project_bundle", pid_a)
	var sync_zip: String = str(sync_res.get("path", ""))
	if not sync_zip.is_empty():
		_temp_files.append(sync_zip)
	var sync_proj_txt: String = _read_project_json_from_zip(sync_zip)
	_check(
		bool(sync_res.get("ok", false)) and sync_proj_txt.contains("Sync bundle edit."),
		"DataStore.export_project_bundle() flushes and includes pending ScreenplayTab edits"
	)

	# 5) export_project_bundle_async() captures pending edits.
	(btab.get(&"_enemies_edit") as TextEdit).text = "Async Bundle Boss"
	var async_zip_target: String = tmp_export_dir.path_join("active_a_async.kgb.zip")
	_temp_files.append(async_zip_target)
	var async_done: Array = [false, {}]
	var on_async: Callable = func(res: Dictionary) -> void:
		async_done[0] = true
		async_done[1] = res
	ds.call(&"export_project_bundle_async", pid_a, on_async, async_zip_target)
	ds.call(&"wait_for_bundle_tasks")
	await process_frame
	await process_frame
	var async_res: Dictionary = async_done[1] as Dictionary
	var async_proj_txt: String = _read_project_json_from_zip(str(async_res.get("path", "")))
	_check(
		bool(async_done[0])
		and bool(async_res.get("ok", false))
		and async_proj_txt.contains("Async Bundle Boss"),
		"DataStore.export_project_bundle_async() flushes and includes pending BeatStudioTab edits"
	)

	ev.disconnect(&"flush_pending_edits_requested", on_flush)
	root.remove_child(rtab)
	root.remove_child(stab)
	root.remove_child(btab)
	rtab.free()
	stab.free()
	btab.free()


func _test_projects_tab_gdd_and_structured_export_flushes(
	ds: Node, _ev: Node, tmp_export_dir: String
) -> void:
	var pid: String = _make_test_project(ds, "ProjectsTab Export Flush")
	ds.call(&"set_active_project", pid)

	var btab: Control = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	).instantiate() as Control
	var stab: Control = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	).instantiate() as Control
	var ptab: Control = (
		ResourceLoader.load("res://scenes/tabs/projects_tab.tscn") as PackedScene
	).instantiate() as Control
	root.add_child(btab)
	root.add_child(stab)
	root.add_child(ptab)
	await process_frame

	# 1) ProjectsTab._on_export_gdd_pressed() flushes BeatStudioTab before formatting GDD.
	(btab.get(&"_story_mission_edit") as TextEdit).text = "GDD Flush Mission Goal"
	ptab.call(&"_on_export_gdd_pressed", pid)
	var gdd_content: String = str(ptab.get(&"_pending_export_content"))
	var exp_dlg: FileDialog = ptab.get(&"_export_dialog") as FileDialog
	if exp_dlg != null:
		exp_dlg.hide()
	_check(
		gdd_content.contains("GDD Flush Mission Goal"),
		"ProjectsTab._on_export_gdd_pressed() flushes and includes uncommitted BeatStudioTab edits"
	)

	# 2) ProjectsTab._on_export_structured_pressed() flushes ScreenplayTab before exporting.
	var script_edit: TextEdit = stab.get(&"_script_edit") as TextEdit
	script_edit.text = "INT. ARCHIVE - DAY\n\nStructured export flush line."
	stab.set(&"_dirty_script", true)
	ptab.call(&"_on_export_structured_pressed", pid, "json")
	var expected_structured: String = tmp_export_dir.path_join("ProjectsTab_Export_Flush.json")
	var found_content: String = ""
	var d: DirAccess = DirAccess.open(tmp_export_dir)
	if d != null:
		d.list_dir_begin()
		var fname: String = d.get_next()
		while not fname.is_empty():
			if fname.ends_with(".json") and fname.to_lower().contains("projectstab"):
				var full_p: String = tmp_export_dir.path_join(fname)
				_temp_files.append(full_p)
				found_content = FileAccess.get_file_as_string(full_p)
			fname = d.get_next()
		d.list_dir_end()
	if found_content.is_empty() and FileAccess.file_exists(expected_structured):
		_temp_files.append(expected_structured)
		found_content = FileAccess.get_file_as_string(expected_structured)
	_check(
		found_content.contains("Structured export flush line."),
		"ProjectsTab._on_export_structured_pressed() flushes and includes uncommitted ScreenplayTab edits"
	)

	root.remove_child(ptab)
	root.remove_child(stab)
	root.remove_child(btab)
	ptab.free()
	stab.free()
	btab.free()


func _read_project_json_from_zip(zip_path: String) -> String:
	if zip_path.is_empty() or not FileAccess.file_exists(zip_path):
		return ""
	var zr: ZIPReader = ZIPReader.new()
	if zr.open(zip_path) != OK:
		return ""
	var data: PackedByteArray = zr.read_file("project.json")
	zr.close()
	return data.get_string_from_utf8()
