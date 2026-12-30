## Headless test suite for Beat Studio unified edit flushes and persisted legacy session loads.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _data_store: Node = null
var _events: Node = null
var _started: bool = false


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run_suite_async()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


func _history_count() -> int:
	var hist: Object = _data_store.get(&"history") as Object
	if hist == null:
		return 0
	var entries_v: Variant = hist.call(&"get_entries_meta")
	return (entries_v as Array).size() if entries_v is Array else 0


func _make_in_text_undo_event(is_redo: bool) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.pressed = true
	ev.ctrl_pressed = true
	ev.alt_pressed = true
	ev.shift_pressed = is_redo
	ev.keycode = KEY_Z
	ev.physical_keycode = KEY_Z
	return ev


func _run_suite_async() -> void:
	print("=== Beat Studio Unified Flush & Legacy Session Load Suite ===")
	_check(_events != null and _data_store != null, "Autoloads Events and DataStore present")
	if _events == null or _data_store == null:
		quit(1)
		return

	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_split: bool = bool(_data_store.get(&"split_view_enabled"))
	var prev_lang: String = str(_data_store.get(&"language"))
	_data_store.call(&"set_split_view_enabled", false)

	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	await process_frame

	main_ui.call(&"select_tab", 1)
	await process_frame

	var studio_tab: Control = main_ui.call(&"get_workspace_tab", 1) as Control
	_check(studio_tab != null, "BeatStudioTab mounted")

	# --- Case 1: Flushing with no active project & no edits must not create a draft project ---
	_data_store.call(&"set_active_project", "")
	await process_frame
	var projects_before_v: Variant = _data_store.call(&"list_projects")
	var projects_before: int = (projects_before_v as Array).size() if projects_before_v is Array else 0
	_events.emit_signal(&"flush_pending_edits_requested")
	await process_frame
	var projects_after_v: Variant = _data_store.call(&"list_projects")
	var projects_after: int = (projects_after_v as Array).size() if projects_after_v is Array else 0
	_check(
		str(_data_store.get(&"active_project_id")).is_empty() and projects_after == projects_before,
		"Flush with no active project and no edits does not auto-create draft"
	)

	# --- Seed a 2-chapter test project (so Chapter Continuity panel is active) ---
	var created_v: Variant = _data_store.call(
		&"create_project", "_FlushLegacyTestProj", 3, 3, 4, "Initial premise"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	_check(not pid.is_empty(), "Created temporary test project")
	var chs: Array = proj.get("chapters", []) as Array
	var ch1: Dictionary = chs[0] as Dictionary
	var ch1_id: String = str(ch1.get("id", "ch_1"))
	ch1["mission"] = "Original mission"
	ch1["continuity_summary"] = "Original recap"
	ch1["prompt_text"] = "Original prompt"
	ch1["story_text"] = "Original treatment"
	var mat1: Dictionary = ch1["matrix"] as Dictionary
	var cells1: Dictionary = mat1["cells"] as Dictionary
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_old_1", "seq_code": "0100", "custom_title": "Old Opening",
		"beat_ids": [1], "synopsis": "Old intro", "notes": "Old note", "locked": false
	}
	var ch2: Dictionary = ch1.duplicate(true)
	ch2["id"] = "ch_2"
	ch2["title"] = "Chapter 2"
	ch2["matrix"] = {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}
	chs.append(ch2)
	var scr: Dictionary = proj["script"] as Dictionary
	var bs: Dictionary = scr["beat_scripts"] as Dictionary
	bs["%s::b_old_1" % ch1_id] = "INT. OLD ROOM - DAY\n\nOld script line."
	var bible: Dictionary = proj["bible"] as Dictionary
	bible["characters"] = "Initial cast"
	bible["world"] = "Initial world"
	bible["propp_archetypes"] = {"hero": "Initial Hero"}
	_data_store.call(&"save_project", pid, proj, "Seed project", "test")
	_data_store.call(&"set_active_project", pid)
	await process_frame
	await process_frame

	# --- Case 2: No-op flush produces zero saves and zero history entries ---
	var hist_before_noop: int = _history_count()
	var saved_signal_count: Array[int] = [0]
	var on_saved: Callable = func(_p: String) -> void:
		saved_signal_count[0] += 1
	_events.connect(&"project_saved", on_saved)
	_events.emit_signal(&"flush_pending_edits_requested")
	await process_frame
	_check(
		saved_signal_count[0] == 0 and _history_count() == hist_before_noop,
		"No-op flush performs zero disk writes and pushes zero history entries"
	)

	# --- Case 3: Each Stage 2/3 field flushes before project_undo_in_text & restores on redo ---
	var chars_edit: TextEdit = studio_tab.get(&"_characters_edit") as TextEdit
	var mission_edit: TextEdit = studio_tab.get(&"_story_mission_edit") as TextEdit
	var prompt_edit: TextEdit = studio_tab.get(&"_prompt_edit") as TextEdit
	var story_output: TextEdit = studio_tab.get(&"_story_output") as TextEdit
	var propp_ui: Dictionary = studio_tab.get(&"_propp_ui") as Dictionary
	var propp_edits: Dictionary = propp_ui.get("edits", {}) as Dictionary
	var hero_edit: LineEdit = propp_edits.get("hero") as LineEdit
	var cont_ui: Dictionary = studio_tab.get(&"_continuity_ui") as Dictionary
	var recap_edit: TextEdit = cont_ui.get("recap_edit") as TextEdit

	# 3a: Game Bible field + project_undo_in_text / project_redo_in_text
	chars_edit.text = "Edited cast in focus"
	main_ui.call(&"_handle_undo_redo_shortcut", _make_in_text_undo_event(false), true)
	await process_frame
	var loaded_after_undo: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		str((loaded_after_undo["bible"] as Dictionary).get("characters", "")) == "Initial cast",
		"Undo after unflushed Game Bible edit restores prior snapshot"
	)
	main_ui.call(&"_handle_undo_redo_shortcut", _make_in_text_undo_event(true), true)
	await process_frame
	var loaded_after_redo: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		str((loaded_after_redo["bible"] as Dictionary).get("characters", ""))
		== "Edited cast in focus",
		"Redo restores flushed Game Bible edit"
	)

	# 3b: Mission edit + undo/redo
	mission_edit.text = "Edited mission in focus"
	_data_store.call(&"undo_project")
	await process_frame
	_data_store.call(&"redo_project")
	await process_frame
	var p_mission: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_mission: Dictionary = (p_mission["chapters"] as Array)[0] as Dictionary
	_check(
		str(ch_mission.get("mission", "")) == "Edited mission in focus",
		"Mission edit flushed before undo and restored on redo"
	)

	# 3c: Propp archetype edit + undo/redo
	hero_edit.text = "Edited Hero Name"
	_data_store.call(&"undo_project")
	await process_frame
	_data_store.call(&"redo_project")
	await process_frame
	var p_propp: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var arch_d: Dictionary = (p_propp["bible"] as Dictionary).get("propp_archetypes", {}) as Dictionary
	_check(
		str(arch_d.get("hero", "")) == "Edited Hero Name",
		"Propp archetype edit flushed before undo and restored on redo"
	)

	# 3d: Chapter continuity recap edit + undo/redo
	recap_edit.text = "Edited continuity recap"
	_data_store.call(&"undo_project")
	await process_frame
	_data_store.call(&"redo_project")
	await process_frame
	var p_recap: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_recap: Dictionary = (p_recap["chapters"] as Array)[0] as Dictionary
	_check(
		str(ch_recap.get("continuity_summary", "")) == "Edited continuity recap",
		"Continuity recap edit flushed before undo and restored on redo"
	)

	# 3e: Stage 3 prompt edit + focus_exited commit + undo/redo
	var hist_before_prompt_blur: int = _history_count()
	prompt_edit.text = "Manual prompt on focus exit"
	prompt_edit.emit_signal(&"focus_exited")
	await process_frame
	var p_prompt_blur: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_prompt_blur: Dictionary = (p_prompt_blur["chapters"] as Array)[0] as Dictionary
	_check(
		str(ch_prompt_blur.get("prompt_text", "")) == "Manual prompt on focus exit"
		and _history_count() == hist_before_prompt_blur + 1,
		"_prompt_edit.focus_exited commits prompt edit and pushes one undo snapshot"
	)
	prompt_edit.text = "Manual prompt before undo"
	_data_store.call(&"undo_project")
	await process_frame
	_data_store.call(&"redo_project")
	await process_frame
	var p_prompt_redo: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_prompt_redo: Dictionary = (p_prompt_redo["chapters"] as Array)[0] as Dictionary
	_check(
		str(ch_prompt_redo.get("prompt_text", "")) == "Manual prompt before undo",
		"Stage 3 prompt edit flushed before undo and restored on redo"
	)

	# --- Case 4: Coalescing multiple dirty fields into one save / one history entry ---
	var hist_before_coalesce: int = _history_count()
	saved_signal_count[0] = 0
	chars_edit.text = "Coalesced cast"
	mission_edit.text = "Coalesced mission"
	prompt_edit.text = "Coalesced prompt"
	story_output.text = "Coalesced treatment"
	studio_tab.set(&"_story_dirty", true)
	_events.emit_signal(&"flush_pending_edits_requested")
	await process_frame
	_check(
		saved_signal_count[0] == 1 and _history_count() == hist_before_coalesce + 1,
		"Multiple dirty Beat Studio fields coalesce into exactly one save and one history entry"
	)

	# --- Case 5: AI streaming guard protects story_text & continuity_summary ---
	var hist_before_stream: int = _history_count()
	saved_signal_count[0] = 0
	studio_tab.set(&"_owns_ai_stream", true)
	studio_tab.set(&"_ai_stream_mode", "story")
	story_output.text = "PARTIAL STREAMED TOKENS..."
	recap_edit.text = "PARTIAL STREAMED RECAP..."
	_events.emit_signal(&"flush_pending_edits_requested")
	await process_frame
	var p_stream: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_stream: Dictionary = (p_stream["chapters"] as Array)[0] as Dictionary
	_check(
		saved_signal_count[0] == 0
		and _history_count() == hist_before_stream
		and str(ch_stream.get("story_text", "")) == "Coalesced treatment"
		and str(ch_stream.get("continuity_summary", "")) == "Edited continuity recap",
		"Active AI stream guards story_text and continuity_summary from premature flush"
	)
	# Even if another field (Bible) flushes during AI streaming, story & recap stay untouched
	chars_edit.text = "Cast edited during AI stream"
	_events.emit_signal(&"flush_pending_edits_requested")
	await process_frame
	var p_stream2: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_stream2: Dictionary = (p_stream2["chapters"] as Array)[0] as Dictionary
	_check(
		str((p_stream2["bible"] as Dictionary).get("characters", ""))
		== "Cast edited during AI stream"
		and str(ch_stream2.get("story_text", "")) == "Coalesced treatment"
		and str(ch_stream2.get("continuity_summary", "")) == "Edited continuity recap",
		"Flushing Bible during AI stream preserves saved story_text and continuity_summary"
	)
	studio_tab.set(&"_owns_ai_stream", false)
	studio_tab.set(&"_ai_stream_mode", "")
	story_output.text = "Coalesced treatment"
	recap_edit.text = "Edited continuity recap"

	# --- Case 6: Switching from BeatStudioTab to HistoryTab includes live edit in diff ---
	var hist_idx_before_live: int = _history_count() - 1
	var world_edit: TextEdit = studio_tab.get(&"_world_edit") as TextEdit
	world_edit.text = "Brand new live world setting for History diff"
	main_ui.call(&"select_tab", 7)
	await process_frame
	var history_tab: Control = main_ui.call(&"get_workspace_tab", 7) as Control
	history_tab.set(&"_selected_index", hist_idx_before_live)
	history_tab.set(&"_compare_index", -1)
	history_tab.call(&"_refresh_inspector")
	await process_frame
	var diff_d: Dictionary = history_tab.get(&"_current_diff") as Dictionary
	var total_changes: int = int(diff_d.get("total_change_count", 0))
	var p_after_hist: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		total_changes > 0
		and str((p_after_hist["bible"] as Dictionary).get("world", ""))
		== "Brand new live world setting for History diff",
		"Switching to HistoryTab flushes live Beat Studio edit and includes it in diff"
	)

	# --- Case 7: Legacy session load flushes, normalizes beat_uid, prunes, saves, syncs Script ---
	main_ui.call(&"set_split_mode", true, true)
	await process_frame
	var script_tab: Control = main_ui.call(&"get_workspace_tab", 2) as Control
	_check(script_tab != null, "ScreenplayTab mounted in split mode")

	var session_stem: String = "_test_legacy_session_flush"
	var saved_sess_path: String = str(_data_store.call(&"save_session", session_stem, {
		"framework_id": "campbell",
		"subtype": "",
		"lore": {
			"characters": "Legacy Cast",
			"world": "Legacy World",
			"story_mission": "Legacy Mission"
		},
		"sequence": [
			{"beat_ids": [3], "custom_title": "Legacy Beat A", "notes": "Note A", "locked": false},
			{"beat_ids": [7], "custom_title": "Legacy Beat B", "notes": "Note B", "locked": false}
		],
		"prompt_text": "Legacy Prompt",
		"story_text": "Legacy Story Treatment"
	}))
	_check(not saved_sess_path.is_empty(), "Saved legacy session JSON without beat_uid fields")

	# Add a pending edit right before clicking Load to verify pre-load flush
	chars_edit.text = "Pre-load unsaved cast edit"
	studio_tab.call(&"_refresh_session_dropdown")
	var sess_opt: OptionButton = studio_tab.get(&"_load_session_option") as OptionButton
	var target_idx: int = -1
	for i: int in range(sess_opt.item_count):
		if sess_opt.get_item_text(i).begins_with(session_stem):
			target_idx = i
			break
	_check(target_idx >= 0, "Legacy session appears in Beat Studio dropdown")
	sess_opt.select(target_idx)

	var hist_before_load: int = _history_count()
	var struct_events: Array[String] = []
	var on_struct: Callable = func(p_id: String, src: String) -> void:
		if p_id == pid:
			struct_events.append(src)
	_events.connect(&"project_structure_changed", on_struct)

	studio_tab.call(&"_on_load_session_pressed")
	await process_frame
	await process_frame

	var p_loaded: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch_loaded: Dictionary = (p_loaded["chapters"] as Array)[0] as Dictionary
	var cells_loaded: Dictionary = (ch_loaded["matrix"] as Dictionary)["cells"] as Dictionary
	var all_have_uids: bool = cells_loaded.size() == 2
	for c_var: Variant in cells_loaded.values():
		var c_d: Dictionary = c_var as Dictionary
		if str(c_d.get("beat_uid", "")).strip_edges().is_empty():
			all_have_uids = false
	var bs_loaded: Dictionary = (p_loaded["script"] as Dictionary)["beat_scripts"] as Dictionary
	var orphan_pruned: bool = not bs_loaded.has("%s::b_old_1" % ch1_id)
	var script_beats_v: Variant = script_tab.get(&"_filtered_beats")
	var script_beats: Array = script_beats_v as Array if script_beats_v is Array else []
	var has_legacy_in_script: bool = false
	for b_var: Variant in script_beats:
		if b_var is Dictionary and str((b_var as Dictionary).get("custom_title", "")) == "Legacy Beat A":
			has_legacy_in_script = true

	_check(all_have_uids, "Legacy session load assigns valid beat_uid to all loaded matrix cells")
	_check(orphan_pruned, "Legacy session load prunes orphaned beat_scripts entries")
	_check(
		str((p_loaded["bible"] as Dictionary).get("characters", "")) == "Legacy Cast"
		and str(ch_loaded.get("story_text", "")) == "Legacy Story Treatment",
		"Legacy session load persists updated bible and chapter fields to disk"
	)
	_check(
		_history_count() == hist_before_load + 2,
		"Legacy session load flushes pre-load edit (+1) and pushes one load snapshot (+1)"
	)
	_check(
		struct_events.has("beat_studio") and has_legacy_in_script,
		"Legacy session load broadcasts project_structure_changed and updates ScreenplayTab"
	)

	# Undo after legacy session load restores the pre-load flushed edit
	_data_store.call(&"undo_project")
	await process_frame
	var p_undone_load: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		str((p_undone_load["bible"] as Dictionary).get("characters", ""))
		== "Pre-load unsaved cast edit",
		"Undo after legacy session load restores pre-load flushed state"
	)

	# Cleanup
	_events.disconnect(&"project_saved", on_saved)
	_events.disconnect(&"project_structure_changed", on_struct)
	if FileAccess.file_exists(saved_sess_path):
		DirAccess.remove_absolute(saved_sess_path)
	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_split_view_enabled", prev_split)
	_data_store.call(&"set_language", prev_lang)
	_data_store.call(&"set_active_project", prev_active)
	main_ui.queue_free()
	await process_frame

	print("Result: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
