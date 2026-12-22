extends RefCounted
## Smoke checks for PR #36 AI stream routing and beat draft enrichment.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


static func _test_beat_studio_stream_isolation(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var events: Node = root.get_node_or_null("Events")
	if events == null:
		check_fn.call(false, "Stream isolation test requires Events autoload")
		return
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created_v: Variant = data_store.call(
		&"create_project", "Stream Isolation Smoke", 3, 3, 4, "Protect treatment"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		check_fn.call(false, "Stream isolation temp project creation failed")
		return
	var orig_story: String = "Original Stage 3 treatment must stay intact."
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["story_text"] = orig_story
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_iso1", "seq_code": "0100", "custom_title": "Archive Door",
		"beat_ids": [1], "notes": "Initial beat note.", "locked": false
	}
	data_store.call(&"save_project", proj_id, proj, "", "")
	data_store.call(&"set_active_project", proj_id)

	var bs_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if bs_packed == null:
		data_store.call(&"delete_project", proj_id)
		data_store.call(&"set_active_project", prev_active)
		check_fn.call(false, "beat_studio_tab.tscn failed to load for isolation test")
		return
	var bs: Node = bs_packed.instantiate()
	root.add_child(bs)
	var hist_before: int = _history_count(data_store)
	events.emit_signal(&"generation_started", "screenplay")
	events.emit_signal(&"token_received", "INT. CORRIDOR - NIGHT\nLeaked screenplay token.")
	events.emit_signal(&"stream_metrics_updated", 42.0, 12)
	events.emit_signal(&"generation_finished", "INT. CORRIDOR - NIGHT\nLeaked screenplay token.")

	var story_out: RichTextLabel = bs.find_child("StoryOutput", true, false) as RichTextLabel
	var reloaded: Dictionary = data_store.call(&"load_project", proj_id) as Dictionary
	var r_chs: Array = reloaded.get("chapters", []) as Array
	var r_ch0: Dictionary = r_chs[0] if not r_chs.is_empty() and r_chs[0] is Dictionary else {}
	check_fn.call(
		str(bs.get(&"_story_text")) == orig_story
		and story_out != null and story_out.text == orig_story
		and str(r_ch0.get("story_text", "")) == orig_story
		and not bool(bs.get(&"_owns_ai_stream")),
		"BeatStudioTab ignores 'screenplay' stream and preserves story_text in UI and on disk"
	)
	check_fn.call(
		_history_count(data_store) == hist_before,
		"BeatStudioTab saves zero spurious history snapshots during 'screenplay' stream"
	)
	events.emit_signal(&"generation_started", "story")
	events.emit_signal(&"token_received", " [Story OK]")
	events.emit_signal(&"generation_finished", " [Story OK]")
	check_fn.call(
		str(bs.get(&"_story_text")).contains("[Story OK]")
		and not bool(bs.get(&"_owns_ai_stream")),
		"BeatStudioTab still accepts 'story' stream and resets ownership on finish"
	)
	root.remove_child(bs)
	bs.free()
	data_store.call(&"delete_project", proj_id)
	data_store.call(&"set_active_project", prev_active)


## Verifies ScreenplayModel chapter context extraction and PromptBuilder screenplay enrichment.
static func _test_screenplay_prompt_enrichment(ai_backend: Node, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"sp_prompt_mem", "Hydro Ops", "Chapter 1 - Sluice", 3, 3, 4, "Flooded hydro station"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["framework_id"] = "save_the_cat"
	ch0["subtype"] = "Midpoint"
	ch0["mission"] = "Restore turbine pressure before the lock collapses"
	ch0["backtracking_mods"] = ["Add new enemies.", "Raise water level."]
	ch0["story_text"] = "Stage 3 treatment opening. " + "X".repeat(2400)
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_p1", "seq_code": "0100", "custom_title": "Airlock Breach",
		"beat_ids": [1], "notes": "INT. AIRLOCK - NIGHT\nValve jams.", "locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_p2", "seq_code": "0110", "custom_title": "Turbine Ambush",
		"beat_ids": [25], "notes": "INT. TURBINE - NIGHT\nOld draft.", "locked": false
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_p3", "seq_code": "0120", "custom_title": "Control Escape",
		"beat_ids": [15], "notes": "INT. CONTROL - NIGHT\nAlarm blares.", "locked": false
	}
	var bible: Dictionary = proj["bible"]
	bible["world"] = "Submerged Soviet hydro-plant"
	bible["characters"] = "Engineer Volkov"
	bible["strict_user_lore"] = true

	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	check_fn.call(beats.size() == 3, "Enrichment test collected 3 ordered chapter beats")
	if beats.size() < 3:
		return
	var ctx_rep: Dictionary = ScreenplayModelCls.build_chapter_draft_context(
		proj, beats[1], "replace"
	)
	var prev_nb: Dictionary = ctx_rep.get("prev_beat", {}) as Dictionary
	var next_nb: Dictionary = ctx_rep.get("next_beat", {}) as Dictionary
	check_fn.call(
		str(ctx_rep.get("framework_id", "")) == "save_the_cat"
		and str(ctx_rep.get("story_text", "")).length() <= ScreenplayModelCls.MAX_STORY_EXCERPT_CHARS
		and str(prev_nb.get("seq_code", "")) == "0100"
		and str(next_nb.get("seq_code", "")) == "0120",
		"ScreenplayModel.build_chapter_draft_context extracts bounded context and neighbors"
	)

	var ai_script_v: Variant = ai_backend.get_script()
	var pb_script: GDScript = null
	if ai_script_v is GDScript:
		var pb_v: Variant = (ai_script_v as GDScript).get_script_constant_map().get("PromptBuilder")
		if pb_v is GDScript:
			pb_script = pb_v
	check_fn.call(pb_script != null, "AIBackend.PromptBuilder resolved for screenplay checks")
	if pb_script == null:
		return

	var rep: Dictionary = pb_script.call(
		&"build_screenplay_beat_prompt",
		beats[1], "Chapter 1 - Sluice", bible, "INT. TURBINE - NIGHT\nOld draft.", "en", {}, "none", false, ctx_rep
	) as Dictionary
	var rep_sys: String = str(rep.get("system", ""))
	var rep_usr: String = str(rep.get("user", ""))
	check_fn.call(
		rep_sys.contains("SAVE THE CAT") and rep_sys.contains("IF -> BUT -> THEREFORE")
		and rep_sys.contains("STRICT USER LORE"),
		"Screenplay prompt system includes macro framework, causality rule, and strict lore"
	)
	check_fn.call(
		rep_usr.contains("CHAPTER MISSION") and rep_usr.contains("Restore turbine pressure")
		and rep_usr.contains("BACKTRACKING RULES APPLIED") and rep_usr.contains("Add new enemies.")
		and rep_usr.contains("CHAPTER TREATMENT EXCERPT")
		and rep_usr.contains("PREVIOUS BEAT") and rep_usr.contains("Airlock Breach")
		and rep_usr.contains("NEXT BEAT") and rep_usr.contains("Control Escape")
		and rep_usr.contains("replacing the draft above")
		and not rep_usr.contains("X".repeat(2000)),
		"Screenplay prompt user includes mission, backtracking, capped treatment, neighbors, Replace"
	)

	var ctx_app: Dictionary = ScreenplayModelCls.build_chapter_draft_context(
		proj, beats[1], "append"
	)
	var app: Dictionary = pb_script.call(
		&"build_screenplay_beat_prompt",
		beats[1], "Chapter 1 - Sluice", bible, "INT. TURBINE - NIGHT\nOld draft.", "en", {}, "none", false, ctx_app
	) as Dictionary
	check_fn.call(
		str(app.get("user", "")).contains("Output ONLY the new continuation lines"),
		"Screenplay prompt in Append mode requests continuation lines only"
	)
	var legacy: Dictionary = pb_script.call(
		&"build_screenplay_beat_prompt", beats[1], "Chapter 1 - Sluice", bible, "", "en"
	) as Dictionary
	check_fn.call(
		not str(legacy.get("system", "")).is_empty() and not str(legacy.get("user", "")).is_empty(),
		"build_screenplay_beat_prompt remains compatible with 5-arg legacy callers"
	)


## Verifies ScreenplayTab Replace commit, cancel restore, Append commit, and single snapshot save.
static func _test_screenplay_draft_modes(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var events: Node = root.get_node_or_null("Events")
	if events == null:
		check_fn.call(false, "Draft modes test requires Events autoload")
		return
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created_v: Variant = data_store.call(
		&"create_project", "Draft Modes Smoke", 3, 3, 4, "Test Replace vs Append"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		check_fn.call(false, "Draft modes temp project creation failed")
		return
	var orig_story: String = "Keep this Stage 3 treatment safe."
	var orig_scene: String = "INT. DOCK - NIGHT\nOriginal draft line."
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["story_text"] = orig_story
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_m1", "seq_code": "0100", "custom_title": "Dock Arrival",
		"beat_ids": [1], "notes": orig_scene, "locked": false
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_m1"] = orig_scene
	data_store.call(&"save_project", proj_id, proj, "", "")
	data_store.call(&"set_active_project", proj_id)

	var bs_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var sc_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if bs_packed == null or sc_packed == null:
		data_store.call(&"delete_project", proj_id)
		data_store.call(&"set_active_project", prev_active)
		check_fn.call(false, "Failed to load BeatStudioTab/ScreenplayTab scenes")
		return
	var bs: Node = bs_packed.instantiate()
	var sc: Node = sc_packed.instantiate()
	root.add_child(bs)
	root.add_child(sc)

	var mode_opt: OptionButton = sc.find_child("AiDraftModeOption", true, false) as OptionButton
	var script_edit: TextEdit = sc.find_child("ScriptEdit", true, false) as TextEdit
	check_fn.call(
		mode_opt != null and mode_opt.item_count == 2 and mode_opt.selected == 0,
		"ScreenplayTab defaults AiDraftModeOption to Replace (index 0) for non-empty beat"
	)
	var hist_before: int = _history_count(data_store)
	var cur_beat: Dictionary = sc.get(&"_current_beat") as Dictionary
	var polished: String = "INT. DOCK - NIGHT\nPolished replacement scene."
	_begin_fake_draft(sc, "replace", cur_beat, orig_scene)
	events.emit_signal(&"generation_started", "screenplay")
	events.emit_signal(&"token_received", polished)
	events.emit_signal(&"generation_finished", polished)

	var disk1: Dictionary = data_store.call(&"load_project", proj_id) as Dictionary
	var d1_bs: Dictionary = (disk1.get("script", {}) as Dictionary).get("beat_scripts", {})
	var d1_ch0: Dictionary = (disk1.get("chapters", []) as Array)[0]
	check_fn.call(
		script_edit != null and script_edit.text == polished
		and str(d1_bs.get("ch_1::b_m1", "")) == polished
		and not str(d1_bs.get("ch_1::b_m1", "")).contains("Original draft line.")
		and str(d1_ch0.get("story_text", "")) == orig_story
		and _history_count(data_store) == hist_before + 1,
		"Replace mode commits once without duplicating prior text and preserves story_text"
	)

	_begin_fake_draft(sc, "replace", cur_beat, polished)
	events.emit_signal(&"generation_started", "screenplay")
	events.emit_signal(&"token_received", "INT. DOCK - NIGHT\nHalf-streamed...")
	sc.call(&"_on_ai_draft_pressed")
	check_fn.call(
		script_edit != null and script_edit.text == polished
		and not bool(sc.get(&"_ai_draft_active")),
		"Cancelling mid-stream in Replace mode restores _ai_draft_prefix"
	)

	if mode_opt != null:
		mode_opt.select(1)
	var cont_text: String = "BELLA\nWe move now."
	_begin_fake_draft(sc, "append", cur_beat, polished)
	events.emit_signal(&"generation_started", "screenplay")
	events.emit_signal(&"token_received", cont_text)
	events.emit_signal(&"generation_finished", cont_text)
	var want_append: String = polished + "\n\n" + cont_text
	var disk2: Dictionary = data_store.call(&"load_project", proj_id) as Dictionary
	var d2_bs: Dictionary = (disk2.get("script", {}) as Dictionary).get("beat_scripts", {})
	check_fn.call(
		script_edit != null and script_edit.text == want_append
		and str(d2_bs.get("ch_1::b_m1", "")) == want_append,
		"Append mode concatenates continuation cleanly after existing script"
	)

	root.remove_child(sc)
	root.remove_child(bs)
	sc.free()
	bs.free()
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




## Configures `ScreenplayTab` draft state to simulate an active AI stream without network I/O.
static func _begin_fake_draft(
	sc: Node, mode: String, beat: Dictionary, prefix: String
) -> void:
	sc.set(&"_ai_draft_active", true)
	sc.set(&"_ai_draft_mode", mode)
	sc.set(&"_ai_draft_key", "ch_1::b_m1")
	sc.set(&"_ai_draft_seq", "0100")
	sc.set(&"_ai_draft_beat", beat.duplicate(true))
	sc.set(&"_ai_draft_prefix", prefix)
	sc.set(&"_ai_draft_buffer", "")


