## Verification checks for editable Stage 3 treatment, rollback streaming, and steered drafting.
extends RefCounted

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const TreatmentWindowCls = preload("res://scripts/data/treatment_window.gd")


## Executes all treatment editing, rollback, steering drawer, and windowing checks.
static func run_all(
	root: Node,
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	_test_beat_aligned_windowing(ai_backend, check_fn)
	_test_stage3_edit_and_rollback(root, data_store, check_fn)
	_test_screenplay_steering_and_replace(root, data_store, ai_backend, check_fn)


## Verifies beat-aligned treatment windowing delivers final-third prose for Act 3 beats <= 1800.
static func _test_beat_aligned_windowing(ai_backend: Node, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"win_mem", "Window Test", "Ch 1", 3, 2, 4, "Test mission"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var act1_block: String = (
		"OPENING_ANCHOR_TAG: Station Alpha wakes under frozen pressure. "
		+ "Act 1 setup prose. ".repeat(95)
	)
	var act2_block: String = (
		"\nACT2_MIDPOINT_MARKER: The reactor bridge fractures mid-chapter. "
		+ "Act 2 escalation prose. ".repeat(85)
	)
	var act3_block: String = (
		"\nACT3_CLIMAX_MARKER: Final extraction through the collapsing spillway. "
		+ "Act 3 resolution prose. ".repeat(85)
	)
	var full_treatment: String = act1_block + act2_block + act3_block
	ch0["story_text"] = full_treatment
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_a1", "seq_code": "0100", "custom_title": "Cold Open",
		"beat_ids": [1], "notes": ""
	}
	cells["a1_r0_c0"] = {
		"beat_uid": "b_a2", "seq_code": "0200", "custom_title": "Bridge Break",
		"beat_ids": [25], "notes": ""
	}
	cells["a2_r0_c0"] = {
		"beat_uid": "b_a3", "seq_code": "0300", "custom_title": "Spillway Finale",
		"beat_ids": [50], "notes": ""
	}
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	check_fn.call(
		full_treatment.length() >= 6000 and beats.size() == 3,
		"Windowing fixture builds >= 6000-char treatment and 3 act beats"
	)
	if beats.size() < 3:
		return

	var ctx_a3: Dictionary = ScreenplayModelCls.build_chapter_draft_context(
		proj, beats[2], "replace"
	)
	var excerpt_a3: String = str(ctx_a3.get("story_text", ""))
	check_fn.call(
		excerpt_a3.length() <= ScreenplayModelCls.MAX_STORY_EXCERPT_CHARS
		and excerpt_a3.contains("OPENING_ANCHOR_TAG")
		and excerpt_a3.contains("ACT3_CLIMAX_MARKER"),
		"Act 3 build_chapter_draft_context receives opening anchor + final-third prose <= 1800"
	)

	var ctx_a2: Dictionary = ScreenplayModelCls.build_chapter_draft_context(
		proj, beats[1], "replace"
	)
	var excerpt_a2: String = str(ctx_a2.get("story_text", ""))
	check_fn.call(
		excerpt_a2.length() <= ScreenplayModelCls.MAX_STORY_EXCERPT_CHARS
		and excerpt_a2.contains("OPENING_ANCHOR_TAG")
		and excerpt_a2.contains("ACT2_MIDPOINT_MARKER"),
		"Act 2 build_chapter_draft_context receives opening anchor + middle-third prose <= 1800"
	)

	var direct_prompt: Dictionary = ai_backend.call(
		&"build_screenplay_beat_prompt",
		beats[2],
		"Ch 1",
		proj["bible"] as Dictionary,
		"",
		"en",
		{},
		"none",
		false,
		{
			"story_text": full_treatment,
			"act_count": 3,
			"steering_note": "Keep pacing taut and claustrophobic."
		}
	) as Dictionary
	var direct_usr: String = str(direct_prompt.get("user", ""))
	check_fn.call(
		direct_usr.contains("ACT3_CLIMAX_MARKER")
		and direct_usr.contains("WRITER STEERING NOTE")
		and direct_usr.contains("Keep pacing taut and claustrophobic."),
		"AIBackend.build_screenplay_beat_prompt windows raw Act 3 treatment and injects steering"
	)


## Verifies Stage 3 manual editing persistence, undo history, diagnostics, and stream rollback.
static func _test_stage3_edit_and_rollback(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var events: Node = root.get_node_or_null("Events")
	if events == null:
		check_fn.call(false, "Stage 3 test requires Events autoload")
		return
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var prev_prov: String = str(data_store.get(&"provider"))
	var created_v: Variant = data_store.call(
		&"create_project", "Stage3 Edit Rollback Smoke", 3, 3, 4, "Test treatment editing"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		check_fn.call(false, "Stage 3 temp project creation failed")
		return
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["story_text"] = "Initial treatment draft."
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_s3", "seq_code": "0100", "custom_title": "Dock Arrival",
		"beat_ids": [1], "notes": ""
	}
	data_store.call(&"save_project", proj_id, proj, "", "")
	data_store.call(&"set_active_project", proj_id)

	var bs_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if bs_packed == null:
		data_store.call(&"delete_project", proj_id)
		data_store.call(&"set_active_project", prev_active)
		check_fn.call(false, "beat_studio_tab.tscn failed to load")
		return
	var bs: Node = bs_packed.instantiate()
	root.add_child(bs)
	var story_out: TextEdit = bs.find_child("StoryOutput", true, false) as TextEdit
	var diag_panel: Node = bs.get(&"_diag_panel") as Node
	var hist_before: int = _history_count(data_store)
	var manual_text: String = (
		"Act 1: Dock Arrival.\n\nVolkov inspects the rusted lock and hears distant machinery."
	)
	if story_out != null:
		story_out.text = manual_text
		bs.call(&"_on_story_output_text_changed")
		bs.call(&"_commit_story_edit")
	var reloaded: Dictionary = data_store.call(&"load_project", proj_id) as Dictionary
	var r_ch0: Dictionary = ((reloaded.get("chapters", []) as Array)[0]) as Dictionary
	var diag_rep: Dictionary = (
		diag_panel.get(&"_last_report") as Dictionary if diag_panel != null else {}
	)
	check_fn.call(
		story_out != null and story_out.editable
		and str(bs.get(&"_story_text")) == manual_text
		and str(r_ch0.get("story_text", "")) == manual_text
		and _history_count(data_store) == hist_before + 1
		and not diag_rep.is_empty(),
		"Stage 3 manual StoryOutput edit persists, records undo history, and updates diagnostics"
	)

	# Verify One-Page GDD export includes the manually edited treatment with unchanged V2 schema.
	var tools_v: Variant = (data_store.get_script() as GDScript).get_script_constant_map().get("Tools")
	var gdd_md: String = (
		str((tools_v as GDScript).call(&"format_one_page_gdd_markdown", reloaded, "en"))
		if tools_v is GDScript else ""
	)
	check_fn.call(
		gdd_md.contains(manual_text),
		"One-Page GDD Markdown export includes manually edited Stage 3 story_text"
	)

	# Verify _on_start_writing_pressed snapshots, locks, and rolls back on immediate provider error.
	data_store.set(&"provider", "gemini")
	bs.call(&"_on_start_writing_pressed")
	check_fn.call(
		story_out.editable
		and story_out.text == manual_text
		and str(bs.get(&"_story_text")) == manual_text,
		"_on_start_writing_pressed rolls back exact pre-stream text on immediate provider error"
	)

	# Simulate Start Writing -> partial token -> Stop rollback.
	data_store.set(&"provider", "gemini")
	bs.set(&"_story_stream_snapshot", manual_text)
	bs.set(&"_has_stream_snapshot", true)
	story_out.editable = false
	bs.call(&"_set_story_output_text", "")
	events.emit_signal(&"generation_started", "story")
	events.emit_signal(&"token_received", "Half-streamed replacement...")
	var locked_during_stream: bool = not story_out.editable
	bs.call(&"_on_stop_pressed")
	var diag_after_stop: Dictionary = (
		diag_panel.get(&"_last_report") as Dictionary if diag_panel != null else {}
	)
	check_fn.call(
		locked_during_stream and story_out.editable
		and story_out.text == manual_text
		and str(bs.get(&"_story_text")) == manual_text
		and not diag_after_stop.is_empty(),
		"Stage 3 Stop unlocks StoryOutput and restores exact pre-stream text and diagnostics"
	)

	# Simulate stream error rollback.
	bs.set(&"_story_stream_snapshot", manual_text)
	bs.set(&"_has_stream_snapshot", true)
	story_out.editable = false
	bs.call(&"_set_story_output_text", "")
	events.emit_signal(&"generation_started", "story")
	events.emit_signal(&"token_received", "Broken partial...")
	events.emit_signal(&"generation_error", "Simulated provider timeout")
	var diag_after_err: Dictionary = (
		diag_panel.get(&"_last_report") as Dictionary if diag_panel != null else {}
	)
	check_fn.call(
		story_out.editable
		and story_out.text == manual_text
		and str(bs.get(&"_story_text")) == manual_text
		and not diag_after_err.is_empty(),
		"Stage 3 AI error unlocks StoryOutput and restores exact pre-stream text and diagnostics"
	)

	data_store.set(&"provider", prev_prov)
	root.remove_child(bs)
	bs.free()
	data_store.call(&"delete_project", proj_id)
	data_store.call(&"set_active_project", prev_active)


## Verifies Screenplay steering drawer, edited prompt dispatch, and clean Replace-mode streaming.
static func _test_screenplay_steering_and_replace(
	root: Node,
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var events: Node = root.get_node_or_null("Events")
	if events == null:
		check_fn.call(false, "Screenplay steering test requires Events autoload")
		return
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var prev_prov: String = str(data_store.get(&"provider"))
	var created_v: Variant = data_store.call(
		&"create_project", "Screenplay Steering Smoke", 3, 2, 4, "Steered scene"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		check_fn.call(false, "Screenplay steering temp project creation failed")
		return
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a2_r0_c0"] = {
		"beat_uid": "b_st1", "seq_code": "0300", "custom_title": "Finale Confrontation",
		"beat_ids": [50], "notes": "INT. VAULT - NIGHT\nExisting scene text."
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_st1"] = (
		"INT. VAULT - NIGHT\nExisting scene text."
	)
	data_store.call(&"save_project", proj_id, proj, "", "")
	data_store.call(&"set_active_project", proj_id)

	var sc_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_packed == null:
		data_store.call(&"delete_project", proj_id)
		data_store.call(&"set_active_project", prev_active)
		check_fn.call(false, "screenplay_tab.tscn failed to load")
		return
	var sc: Node = sc_packed.instantiate()
	root.add_child(sc)

	var drawer: Control = sc.find_child("AiSteeringDrawer", true, false) as Control
	var steer_btn: Button = sc.find_child("AiSteerToggleBtn", true, false) as Button
	var note_edit: LineEdit = sc.find_child("SteeringNoteEdit", true, false) as LineEdit
	var preview_edit: TextEdit = sc.find_child("PromptPreviewEdit", true, false) as TextEdit
	var script_edit: TextEdit = sc.find_child("ScriptEdit", true, false) as TextEdit
	check_fn.call(
		drawer != null and not drawer.visible
		and steer_btn != null and not steer_btn.button_pressed,
		"Screenplay steering drawer is collapsed by default"
	)

	# Open drawer and enter steering note.
	if steer_btn != null:
		steer_btn.button_pressed = true
		sc.call(&"_on_ai_steer_toggled", true)
	if note_edit != null:
		note_edit.text = "Use stark handheld framing and whisper-quiet tension."
		sc.call(&"_on_steering_note_changed", note_edit.text)
		sc.call(&"_on_steering_debounce_timeout")
	check_fn.call(
		drawer != null and drawer.visible
		and preview_edit != null
		and preview_edit.text.contains("=== SYSTEM ===")
		and preview_edit.text.contains("=== USER ===")
		and preview_edit.text.contains("Use stark handheld framing and whisper-quiet tension."),
		"Opening steering drawer displays assembled prompt including user steering note"
	)

	# Edit prompt preview and dispatch to AIBackend.generate_from_prompts.
	data_store.set(&"provider", "gemini")
	if preview_edit != null:
		preview_edit.text = (
			"=== SYSTEM ===\nCUSTOM_SYS_MARKER\n\n=== USER ===\nCUSTOM_USR_MARKER"
		)
		sc.call(&"_on_prompt_preview_changed")
		sc.call(&"_on_send_edited_prompt_pressed")
	check_fn.call(
		str(ai_backend.get(&"last_system_prompt")) == "CUSTOM_SYS_MARKER"
		and str(ai_backend.get(&"last_user_prompt")) == "CUSTOM_USR_MARKER",
		"Editing Screenplay prompt preview dispatches edited text to AIBackend.generate_from_prompts"
	)
	if bool(sc.get(&"_ai_draft_active")):
		sc.call(&"_on_ai_draft_pressed")

	# Verify Replace-mode streaming does NOT prepend _ai_draft_prefix, and cancel restores it.
	var orig_prefix: String = "INT. VAULT - NIGHT\nExisting scene text."
	var cur_beat: Dictionary = sc.get(&"_current_beat") as Dictionary
	script_edit.text = orig_prefix
	sc.set(&"_ai_draft_active", true)
	sc.set(&"_ai_draft_mode", "replace")
	sc.set(&"_ai_draft_key", "ch_1::b_st1")
	sc.set(&"_ai_draft_seq", "0300")
	sc.set(&"_ai_draft_beat", cur_beat.duplicate(true))
	sc.set(&"_ai_draft_prefix", orig_prefix)
	sc.set(&"_ai_draft_buffer", "")
	sc.set(&"_ai_pending_tokens", "")
	sc.set(&"_ai_editor_initialized", false)
	sc.call(&"_on_token_received", "INT. SPILLWAY - DAWN\n")
	sc.call(&"_flush_pending_ai_tokens")
	sc.call(&"_on_token_received", "Water surges through the grate.")
	sc.call(&"_flush_pending_ai_tokens")
	var mid_stream_text: String = script_edit.text
	sc.call(&"_on_ai_draft_pressed")
	check_fn.call(
		mid_stream_text == "INT. SPILLWAY - DAWN\nWater surges through the grate."
		and not mid_stream_text.contains("Existing scene text.")
		and script_edit.text == orig_prefix,
		"Replace-mode streaming omits _ai_draft_prefix mid-stream and cancel restores it"
	)

	data_store.set(&"provider", prev_prov)
	root.remove_child(sc)
	sc.free()
	data_store.call(&"delete_project", proj_id)
	data_store.call(&"set_active_project", prev_active)


## Returns current history entry count for the active project in `data_store`.
static func _history_count(data_store: Node) -> int:
	var hist_v: Variant = data_store.get(&"history")
	if hist_v != null and hist_v is Object:
		var meta_v: Variant = (hist_v as Object).call(&"get_entries_meta")
		if meta_v is Array:
			return (meta_v as Array).size()
	return 0
