## Regression tests and benchmark for ScreenplayTab beat draft context caching & steering debounce.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

const TEMP_PROJECT_ID: String = "__test_steering_cache_perf"

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Screenplay Steering Cache & Debounce Regression Suite ===")
	_run_all_tests()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _make_multi_chapter_project(chapters_count: int, beats_per_ch: int) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		TEMP_PROJECT_ID, "Steering Cache Perf Project", "Chapter 1"
	)
	var bible: Dictionary = proj["bible"] as Dictionary
	bible["world"] = "Coastal espionage relay archipelago under heavy winter storm."
	bible["characters"] = "ORLOV (veteran handler), NINA (signal analyst), VIKTOR (courier)."
	var chapters: Array = proj["chapters"] as Array
	chapters.clear()
	var beat_scripts: Dictionary = (proj["script"] as Dictionary)["beat_scripts"] as Dictionary
	var treatment_para: String = (
		"Rain hammers the relay glass as Orlov decodes the intercepted cipher burst. "
		+ "Nina checks the perimeter radar while Viktor prepares the coastal launch boat. "
	)
	var long_story: String = ""
	for _p: int in range(25):
		long_story += treatment_para + "\n\n"
	for c_idx: int in range(chapters_count):
		var ch_id: String = "ch_%d" % (c_idx + 1)
		var ch: Dictionary = ProjectSchemaCls.create_chapter(
			c_idx + 1,
			"Chapter %d: Sector %d" % [c_idx + 1, c_idx + 1],
			3, 5, 3,
			"Secure relay sector %d before dawn." % (c_idx + 1),
			ch_id
		)
		ch["story_text"] = long_story
		ch["craft_lens_id"] = "thriller"
		var mat: Dictionary = ch["matrix"] as Dictionary
		mat["act_count"] = 3
		mat["rows_per_act"] = 3
		mat["cols_per_act"] = 5
		var cells: Dictionary = {}
		for b_idx: int in range(beats_per_ch):
			var act: int = int(b_idx / 5) % 3
			var col: int = b_idx % 5
			var row: int = int(b_idx / 15) % 3
			var coord: String = "a%d_r%d_c%d" % [act, row, col]
			var buid: String = "ch%d_b%d" % [c_idx + 1, b_idx]
			var seq_code: String = "%04d" % ((c_idx * 100 + b_idx + 1) * 10)
			var cell: Dictionary = {
				"beat_uid": buid,
				"seq_code": seq_code,
				"custom_title": "Ch%d Beat %d" % [c_idx + 1, b_idx + 1],
				"beat_ids": [(b_idx % 10) + 1],
				"synopsis": "Operational beat %d in chapter %d." % [b_idx + 1, c_idx + 1],
				"notes": "INT. RELAY %d - NIGHT\nBeat %d setup." % [c_idx + 1, b_idx + 1]
			}
			if b_idx + 1 < beats_per_ch:
				cell["links"] = [{
					"target_chapter_id": ch_id,
					"target_beat_uid": "ch%d_b%d" % [c_idx + 1, b_idx + 1],
					"label": "Continue"
				}]
			cells[coord] = cell
			beat_scripts["%s::%s" % [ch_id, buid]] = (
				"INT. RELAY ROOM %d - NIGHT\n\n"
				+ "ORLOV\nSignal locked on beat %d.\n"
			) % [c_idx + 1, b_idx + 1]
		mat["cells"] = cells
		chapters.append(ch)
	proj["active_chapter_id"] = "ch_1"
	return proj


func _build_reference_prompt(
	ai_backend: Node,
	proj: Dictionary,
	beat: Dictionary,
	script_text: String,
	mode: String,
	lang: String,
	steering_note: String
) -> String:
	var bible: Dictionary = proj.get("bible", {}) as Dictionary
	var ch_title: String = str(beat.get("chapter_title", "Chapter"))
	var ch_propp: Dictionary = {}
	var craft_lens_id: String = "none"
	var include_examples: bool = false
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(proj, str(beat.get("chapter_id", "")))
	var chs: Array = proj.get("chapters", []) as Array
	if ch_idx >= 0 and ch_idx < chs.size():
		var ch_d: Dictionary = chs[ch_idx] as Dictionary
		if ch_d.get("propp") is Dictionary:
			ch_propp = ch_d["propp"] as Dictionary
		craft_lens_id = str(ch_d.get("craft_lens_id", "none"))
		include_examples = bool(ch_d.get("include_beat_examples", false))
	var ch_ctx: Dictionary = ScreenplayModelCls.build_chapter_draft_context(proj, beat, mode, lang)
	var clean_note: String = steering_note.strip_edges()
	if not clean_note.is_empty():
		ch_ctx["steering_note"] = clean_note
	var prompts: Dictionary = ai_backend.call(
		&"build_screenplay_beat_prompt",
		beat, ch_title, bible, script_text.strip_edges(),
		lang, ch_propp, craft_lens_id, include_examples, ch_ctx
	) as Dictionary
	return "=== SYSTEM ===\n%s\n\n=== USER ===\n%s" % [
		str(prompts.get("system", "")),
		str(prompts.get("user", ""))
	]


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var ai: Node = root.get_node_or_null("AIBackend")
	if ds == null or ai == null:
		_check(false, "DataStore and AIBackend autoloads available")
		return
	var prev_active: String = str(ds.get(&"active_project_id"))
	var prev_lang: String = str(ds.get(&"language"))
	var prev_prov: String = str(ds.get(&"provider"))

	var proj: Dictionary = _make_multi_chapter_project(4, 15)
	ds.set(&"language", "en")
	ds.call(&"save_project", TEMP_PROJECT_ID, proj, "", "")
	ds.call(&"set_active_project", TEMP_PROJECT_ID)

	var sc_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var sc: Node = sc_packed.instantiate()
	root.add_child(sc)

	var steer_btn: Button = sc.find_child("AiSteerToggleBtn", true, false) as Button
	var note_edit: LineEdit = sc.find_child("SteeringNoteEdit", true, false) as LineEdit
	var preview_edit: TextEdit = sc.find_child("PromptPreviewEdit", true, false) as TextEdit
	var script_edit: TextEdit = sc.find_child("ScriptEdit", true, false) as TextEdit
	var mode_opt: OptionButton = sc.find_child("AiDraftModeOption", true, false) as OptionButton
	var debounce_timer: Timer = sc.get(&"_steering_debounce_timer") as Timer

	_check(
		debounce_timer != null and debounce_timer.one_shot
		and is_equal_approx(debounce_timer.wait_time, 0.15),
		"Steering debounce timer is configured as one-shot 0.15s timer in _setup_timers"
	)

	# 1. Open drawer -> populates cache with 1 build_chapter_draft_context call.
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.set(&"_steering_preview_assign_calls", 0)
	steer_btn.button_pressed = true
	var open_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var open_assigns: int = int(sc.get(&"_steering_preview_assign_calls"))
	_check(
		open_ctx_calls == 1 and open_assigns == 1,
		"Opening steering drawer builds beat draft context once (ctx=%d, assigns=%d)"
		% [open_ctx_calls, open_assigns]
	)

	# 2. Type 50 consecutive characters into _steering_note_edit.
	var burst_text: String = "Keep framing claustrophobic with low whispers now!"
	_check(burst_text.length() == 50, "Test burst string is exactly 50 characters")
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.set(&"_steering_preview_assign_calls", 0)
	for i: int in range(1, burst_text.length() + 1):
		var prefix: String = burst_text.substr(0, i)
		note_edit.text = prefix
		sc.call(&"_on_steering_note_changed", prefix)
	var burst_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var burst_assigns_before: int = int(sc.get(&"_steering_preview_assign_calls"))
	var timer_running: bool = debounce_timer != null and not debounce_timer.is_stopped()
	_check(
		burst_ctx_calls == 0 and burst_assigns_before == 0 and timer_running,
		"50-char burst makes 0 context rebuilds, 0 preview assigns, and arms debounce timer"
	)

	# Fire debounce timeout -> 0 context rebuilds, 1 preview assign, byte-for-byte parity.
	sc.call(&"_on_steering_debounce_timeout")
	var after_debounce_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var after_debounce_assigns: int = int(sc.get(&"_steering_preview_assign_calls"))
	var cur_beat: Dictionary = sc.get(&"_current_beat") as Dictionary
	var expected_replace: String = _build_reference_prompt(
		ai, sc.get(&"_project") as Dictionary, cur_beat,
		script_edit.text, "replace", "en", burst_text
	)
	_check(
		after_debounce_ctx_calls == 0 and after_debounce_assigns == 1
		and preview_edit.text == expected_replace,
		"Debounce timeout reuses cache (0 ctx calls), assigns preview once, matches baseline"
	)

	# 3. Verify cache was NOT mutated in place when attaching steering_note, and clearing works.
	var cached_payload: Dictionary = sc.get(&"_beat_draft_payload_cache") as Dictionary
	var cached_ctx: Dictionary = cached_payload.get("chapter_context", {}) as Dictionary
	_check(
		not cached_ctx.has("steering_note"),
		"Cached base chapter_context does not store steering_note in place"
	)
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	note_edit.text = ""
	sc.call(&"_on_steering_note_changed", "")
	sc.call(&"_on_steering_debounce_timeout")
	var cleared_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var expected_cleared: String = _build_reference_prompt(
		ai, sc.get(&"_project") as Dictionary, cur_beat,
		script_edit.text, "replace", "en", ""
	)
	_check(
		cleared_ctx_calls == 0
		and not preview_edit.text.contains("WRITER STEERING NOTE")
		and preview_edit.text == expected_cleared,
		"Clearing steering note reuses cache without stale note and matches baseline byte-for-byte"
	)

	# 4. Append mode invalidation + cached steering parity.
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	mode_opt.select(1)
	sc.call(&"_on_ai_draft_mode_selected", 1)
	var mode_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	note_edit.text = "Escalate tension through subtext only."
	sc.call(&"_on_steering_note_changed", note_edit.text)
	sc.call(&"_on_steering_debounce_timeout")
	var append_note_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var expected_append: String = _build_reference_prompt(
		ai, sc.get(&"_project") as Dictionary, cur_beat,
		script_edit.text, "append", "en", note_edit.text
	)
	_check(
		mode_ctx_calls == 1 and append_note_ctx_calls == 0
		and preview_edit.text == expected_append,
		"Draft mode switch invalidates cache once; subsequent steering edit matches Append baseline"
	)
	mode_opt.select(0)
	sc.call(&"_on_ai_draft_mode_selected", 0)

	# 5. Manual edit lock preserved across steering note edits.
	var custom_prompt: String = "=== SYSTEM ===\nLOCKED_SYS\n\n=== USER ===\nLOCKED_USR"
	preview_edit.text = custom_prompt
	sc.call(&"_on_prompt_preview_changed")
	sc.set(&"_steering_preview_assign_calls", 0)
	note_edit.text = "Should not overwrite locked prompt"
	sc.call(&"_on_steering_note_changed", note_edit.text)
	sc.call(&"_on_steering_debounce_timeout")
	_check(
		preview_edit.text == custom_prompt
		and int(sc.get(&"_steering_preview_assign_calls")) == 0
		and debounce_timer.is_stopped(),
		"Manual edit lock prevents steering note edits from overwriting prompt preview"
	)

	# 6. Manual Refresh button invalidates cache and refreshes fresh project data.
	var active_proj: Dictionary = sc.get(&"_project") as Dictionary
	var ch0: Dictionary = (active_proj["chapters"] as Array)[0] as Dictionary
	ch0["mission"] = "UPDATED_MISSION_MARKER_777"
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.call(&"_on_refresh_prompt_pressed")
	_check(
		ScreenplayModelCls._build_chapter_draft_context_calls == 1
		and preview_edit.text.contains("UPDATED_MISSION_MARKER_777")
		and not bool(sc.get(&"_steering_prompt_edited")),
		"Manual Refresh invalidates cache and rebuilds fresh project mission into preview"
	)

	# 7. Beat switch invalidates cache and stops pending debounce timer.
	note_edit.text = "Pending before beat switch"
	sc.call(&"_on_steering_note_changed", note_edit.text)
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.call(&"_on_beat_selected", 2)
	_check(
		ScreenplayModelCls._build_chapter_draft_context_calls == 1
		and debounce_timer.is_stopped(),
		"Switching beats invalidates cache, stops pending debounce timer, and rebuilds once"
	)

	# 8. Script edit + commit invalidates cache and reflects updated script.
	script_edit.text = "INT. BUNKER - DAWN\n\nUPDATED_SCRIPT_LINE_888"
	sc.call(&"_on_script_text_changed")
	_check(
		not bool(sc.get(&"_beat_draft_payload_cache_valid")),
		"Live script edit invalidates beat draft payload cache"
	)
	sc.call(&"_commit_script_edit")
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.call(&"_refresh_steering_prompt_preview")
	_check(
		ScreenplayModelCls._build_chapter_draft_context_calls == 1
		and preview_edit.text.contains("UPDATED_SCRIPT_LINE_888"),
		"Committed script edit rebuilds fresh context and appears in prompt preview"
	)

	# 9. Language change invalidates cache and rebuilds localized prompt.
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	ds.set(&"language", "ru")
	sc.call(&"_on_language_changed", "ru")
	var lang_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var expected_ru: String = _build_reference_prompt(
		ai, sc.get(&"_project") as Dictionary, sc.get(&"_current_beat") as Dictionary,
		script_edit.text, "replace", "ru", note_edit.text
	)
	_check(
		lang_ctx_calls == 1
		and preview_edit.text == expected_ru,
		"Language change invalidates cache and matches Russian baseline byte-for-byte"
	)
	ds.set(&"language", "en")
	sc.call(&"_on_language_changed", "en")

	# 10. Project reload invalidates cache and loads updated structure.
	var reloaded_proj: Dictionary = ds.call(&"load_project", TEMP_PROJECT_ID) as Dictionary
	((reloaded_proj["chapters"] as Array)[0] as Dictionary)["mission"] = "RELOADED_MISSION_999"
	ds.call(&"save_project", TEMP_PROJECT_ID, reloaded_proj, "", "")
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.call(&"_reload_project", TEMP_PROJECT_ID, false)
	_check(
		ScreenplayModelCls._build_chapter_draft_context_calls == 1
		and preview_edit.text.contains("RELOADED_MISSION_999"),
		"Project reload invalidates cache and reflects updated chapter structure"
	)

	# 11. Pressing Enter before debounce timeout stops timer and dispatches latest note.
	ds.set(&"provider", "gemini")
	var urgent_note: String = "URGENT_ENTER_SUBMIT_NOTE_42"
	note_edit.text = urgent_note
	sc.call(&"_on_steering_note_changed", urgent_note)
	var armed_before_enter: bool = not debounce_timer.is_stopped()
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	sc.call(&"_on_steering_note_submitted", urgent_note)
	var dispatched_user: String = str(ai.get(&"last_user_prompt"))
	_check(
		armed_before_enter
		and debounce_timer.is_stopped()
		and ScreenplayModelCls._build_chapter_draft_context_calls == 0
		and dispatched_user.contains(urgent_note),
		"Pressing Enter before debounce stops timer, reuses cache, and dispatches latest note"
	)
	if bool(sc.get(&"_ai_draft_active")):
		sc.call(&"_on_ai_draft_pressed")

	# 12. Benchmark: 50-keystroke burst uncached baseline vs cached+debounced.
	sc.call(&"_on_refresh_prompt_pressed")
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	var t0_uncached: int = Time.get_ticks_usec()
	for i: int in range(1, burst_text.length() + 1):
		var prefix: String = burst_text.substr(0, i)
		note_edit.text = prefix
		sc.call(&"_invalidate_beat_draft_payload_cache")
		sc.call(&"_on_steering_note_changed", prefix)
		sc.call(&"_refresh_steering_prompt_preview")
	var uncached_us: int = Time.get_ticks_usec() - t0_uncached
	var uncached_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls

	sc.call(&"_on_refresh_prompt_pressed")
	ScreenplayModelCls._build_chapter_draft_context_calls = 0
	var t0_cached: int = Time.get_ticks_usec()
	for i: int in range(1, burst_text.length() + 1):
		var prefix: String = burst_text.substr(0, i)
		note_edit.text = prefix
		sc.call(&"_on_steering_note_changed", prefix)
	sc.call(&"_on_steering_debounce_timeout")
	var cached_us: int = Time.get_ticks_usec() - t0_cached
	var cached_ctx_calls: int = ScreenplayModelCls._build_chapter_draft_context_calls
	var speedup: float = float(uncached_us) / float(maxi(1, cached_us))
	print(
		"[BENCH] 50-keystroke burst (4ch x 15 beats): uncached=%dus (%d ctx calls) | "
		% [uncached_us, uncached_ctx_calls]
		+ "cached+debounced=%dus (%d ctx calls) | speedup=%.1fx"
		% [cached_us, cached_ctx_calls, speedup]
	)
	_check(
		uncached_ctx_calls == 50 and cached_ctx_calls == 0 and cached_us < uncached_us,
		"Benchmark shows 0 ctx calls (vs 50) and faster main-thread burst (%.1fx)" % speedup
	)

	# Cleanup.
	ds.set(&"provider", prev_prov)
	ds.set(&"language", prev_lang)
	root.remove_child(sc)
	sc.free()
	ds.call(&"delete_project", TEMP_PROJECT_ID)
	ds.call(&"set_active_project", prev_active)
