## Wave 1C screenplay debounce and zero-copy export override checks.
extends RefCounted

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


static func run_all(root: Node, check_fn: Callable) -> void:
	_test_screenplay_perf_v22(root, check_fn)


## Verifies ScreenplayTab debounce timers, hidden preview guard, beat_override, AI batching, sort.
static func _test_screenplay_perf_v22(root: Node, check_fn: Callable) -> void:
	var ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Sort Ch", 3, 5, 12)
	var cells: Dictionary = (ch["matrix"] as Dictionary)["cells"]
	for coord: String in ["a2_r1_c0", "a0_r10_c1", "a0_r2_c3", "a0_r2_c0", "a1_r0_c0"]:
		cells[coord] = {"beat_uid": coord, "seq_code": "0100", "custom_title": coord, "beat_ids": []}
	var sorted: Array[String] = ScreenplayModelCls.get_sorted_filled_coords(ch)
	check_fn.call(
		sorted == ["a0_r2_c0", "a0_r2_c3", "a0_r10_c1", "a1_r0_c0", "a2_r1_c0"],
		"get_sorted_filled_coords preserves act->row->col numeric order"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project("ov_mem", "Override Game", "Ch 1")
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var c0_cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	c0_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Original",
		"beat_ids": [1], "notes": "Old note"
	}
	c0_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "custom_title": "Second",
		"beat_ids": [2], "notes": "Keep untouched"
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = "Old script"
	bs["ch_1::b_2"] = "Second script"
	var ov: Dictionary = {
		"key": "ch_1::b_1", "seq_code": "0105",
		"custom_title": "Live Title", "body": "INT. LAB - NIGHT\n\nLive body [[note]]."
	}
	var copy_proj: Dictionary = proj.duplicate(true)
	((copy_proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_1"] = ov["body"]
	var copy_c0: Dictionary = (
		(((copy_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	copy_c0["seq_code"] = ov["seq_code"]
	copy_c0["custom_title"] = ov["custom_title"]
	copy_c0["notes"] = ov["body"]
	for lang: String in ["en", "ru"]:
		var got_ov: String = ScreenplayModelCls.export_project_fountain(proj, "", lang, ov)
		var want_ov: String = ScreenplayModelCls.export_project_fountain(copy_proj, "", lang)
		check_fn.call(
			got_ov == want_ov,
			"export_project_fountain beat_override matches deep-copy (%s)" % lang
		)
	check_fn.call(
		str((c0_cells["a0_r0_c0"] as Dictionary).get("custom_title", "")) == "Original"
		and str(bs.get("ch_1::b_1", "")) == "Old script",
		"export_project_fountain beat_override does not mutate project"
	)

	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if not (sc_res is PackedScene):
		return
	var tab: Control = (sc_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.set(&"_project", proj)
	tab.set(&"_scope_chapter_id", "")
	tab.call(&"_populate_scope_options")
	tab.call(&"_rebuild_beat_list", false)
	tab.call(&"_set_preview_mode", true)

	check_fn.call(
		not tab.is_processing() and not tab.is_physics_processing()
		and not tab.has_method(&"_build_live_preview_project_copy"),
		"ScreenplayTab keeps process disabled and removed deep-copy helper"
	)
	var pv_timer: Timer = tab.get(&"_preview_debounce_timer") as Timer
	var sr_timer: Timer = tab.get(&"_search_debounce_timer") as Timer
	var ai_timer: Timer = tab.get(&"_ai_flush_timer") as Timer
	var pv_rich: RichTextLabel = tab.get(&"_preview_rich") as RichTextLabel
	var sc_edit: TextEdit = tab.get(&"_script_edit") as TextEdit
	check_fn.call(
		pv_timer != null and sr_timer != null and ai_timer != null,
		"ScreenplayTab creates preview, search, and AI flush Timer nodes"
	)

	var before_pv: String = pv_rich.text
	sc_edit.text = "DEBOUNCE_MARKER_XYZ"
	tab.call(&"_mark_dirty", 3)
	check_fn.call(
		not pv_timer.is_stopped() and pv_rich.text == before_pv,
		"_mark_dirty(3) debounces preview instead of updating synchronously"
	)
	tab.call(&"_on_preview_debounce_timeout")
	check_fn.call(
		pv_rich.text.contains("DEBOUNCE_MARKER_XYZ"),
		"Preview updates when debounce timer fires"
	)

	tab.call(&"_on_preview_toggled", false)
	sc_edit.text = "HIDDEN_MARKER_ABC"
	tab.call(&"_mark_dirty", 3)
	check_fn.call(
		pv_timer.is_stopped() and bool(tab.get(&"_preview_stale"))
		and not pv_rich.text.contains("HIDDEN_MARKER_ABC"),
		"Hidden preview skips export/parse and sets _preview_stale"
	)
	tab.call(&"_on_preview_toggled", true)
	check_fn.call(
		not bool(tab.get(&"_preview_stale")) and pv_rich.text.contains("HIDDEN_MARKER_ABC"),
		"Showing stale preview refreshes _preview_rich immediately"
	)

	sc_edit.text = "PREFIX"
	var cur_b: Dictionary = tab.get(&"_current_beat")
	tab.set(&"_ai_draft_active", true)
	tab.set(&"_ai_draft_mode", "append")
	tab.set(&"_ai_draft_key", str(tab.call(&"_get_beat_key", cur_b)))
	tab.set(&"_ai_draft_seq", str(cur_b.get("seq_code", "")))
	tab.set(&"_ai_draft_beat", cur_b.duplicate(true))
	tab.set(&"_ai_draft_prefix", "PREFIX")
	tab.set(&"_ai_draft_buffer", "")
	tab.set(&"_ai_pending_tokens", "")
	tab.set(&"_ai_editor_initialized", false)
	tab.call(&"_on_token_received", "Hello ")
	tab.call(&"_on_token_received", "World")
	check_fn.call(
		not ai_timer.is_stopped() and sc_edit.text == "PREFIX",
		"_on_token_received batches tokens instead of updating _script_edit per token"
	)
	tab.call(&"_flush_pending_ai_tokens")
	tab.call(&"_on_token_received", "\nLine 2")
	tab.call(&"_flush_pending_ai_tokens")
	check_fn.call(
		sc_edit.text == "PREFIX\n\nHello World\nLine 2",
		"Batched AI token delta flush appends cleanly via insert_text"
	)
	tab.call(&"_on_generation_finished", "")
	check_fn.call(
		str(bs.get("ch_1::b_1", "")) == "PREFIX\n\nHello World\nLine 2",
		"_on_generation_finished saves exact streamed script text"
	)

	var sr_edit: LineEdit = tab.get(&"_search_edit") as LineEdit
	sc_edit.set_caret_line(2)
	sr_edit.text = "Original"
	tab.call(&"_on_search_changed", "Original")
	check_fn.call(
		not sr_timer.is_stopped(),
		"_on_search_changed restarts search debounce timer"
	)
	tab.call(&"_on_search_debounce_timeout")
	check_fn.call(
		sc_edit.get_caret_line() == 2 and (tab.get(&"_filtered_beats") as Array).size() == 1,
		"Search rebuild preserves active beat without reloading _script_edit"
	)

	root.remove_child(tab)
	tab.free()
