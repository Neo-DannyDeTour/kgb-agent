## Headless verification suite for bounded chapter recaps and cross-chapter boundary carryover.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all()
	print("RESULT: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s" % label)
	else:
		_failures += 1
		push_error("  [FAIL] %s" % label)


func _run_all() -> void:
	print("=== Chapter Continuity & Boundary Carryover Tests ===")
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd")
	var cont_cls: GDScript = ResourceLoader.load("res://scripts/data/chapter_continuity.gd")
	var sp_cls: GDScript = ResourceLoader.load("res://scripts/data/screenplay_model.gd")
	var ai_node: Node = root.get_node_or_null("AIBackend")
	var ds_node: Node = root.get_node_or_null("DataStore")
	_check(schema_cls != null and cont_cls != null and sp_cls != null, "Data scripts loaded")
	_check(ai_node != null and ds_node != null, "Autoloads AIBackend & DataStore present")
	if schema_cls == null or cont_cls == null or sp_cls == null or ai_node == null:
		return

	_test_v2_backward_compat(schema_cls)
	_test_fallback_and_ordering(schema_cls, cont_cls)
	_test_twelve_chapter_budget(schema_cls, cont_cls)
	_test_stage3_prompt_injection(schema_cls, cont_cls, ai_node)
	_test_screenplay_boundary_carryover(schema_cls, sp_cls, ai_node)
	_test_recap_prompt_and_localization(schema_cls, cont_cls)
	_test_beat_studio_ui_visibility(schema_cls)


func _test_v2_backward_compat(schema_cls: GDScript) -> void:
	var legacy_proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_legacy", "Legacy V2", "Chapter 1", 3, 3, 4, "Find the relic"
	)
	var chs: Array = legacy_proj.get("chapters", [])
	(chs[0] as Dictionary).erase("continuity_summary")
	_check(not (chs[0] as Dictionary).has("continuity_summary"), "Legacy fixture lacks field")
	var norm: Dictionary = schema_cls.call(&"normalize_project", legacy_proj)
	var norm_chs: Array = norm.get("chapters", [])
	var ch0: Dictionary = norm_chs[0]
	_check(ch0.has("continuity_summary"), "Normalized V2 chapter has continuity_summary key")
	_check(str(ch0.get("continuity_summary", "x")) == "", "Missing continuity_summary defaults ''")
	_check(str(ch0.get("mission", "")) == "Find the relic", "Existing mission field preserved")


func _test_fallback_and_ordering(schema_cls: GDScript, cont_cls: GDScript) -> void:
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_multi", "Multi", "Arrival", 3, 3, 4, "Land on the island"
	)
	var chs: Array = proj["chapters"]
	(chs[0] as Dictionary)["continuity_summary"] = ""
	(chs[0] as Dictionary)["story_text"] = "Elena breached the lighthouse and stole the cipher."
	var ch2: Dictionary = schema_cls.call(
		&"create_chapter", 2, "The Vault", 3, 3, 4, "Open the flooded vault", "ch_2"
	)
	ch2["continuity_summary"] = ""
	ch2["story_text"] = ""
	var ch3: Dictionary = schema_cls.call(
		&"create_chapter", 3, "Escape", 3, 3, 4, "Flee the harbor", "ch_3"
	)
	chs.append(ch2)
	chs.append(ch3)

	var r_ch1: String = str(cont_cls.call(&"build_prior_chapters_recap", proj, "ch_1", "en"))
	_check(r_ch1.is_empty(), "Chapter 1 has empty prior continuity")

	var r_ch3: String = str(cont_cls.call(&"build_prior_chapters_recap", proj, "ch_3", "en"))
	_check(r_ch3.contains("breached the lighthouse"), "Fallback uses story_text when summary blank")
	_check(r_ch3.contains("Open the flooded vault"), "Fallback uses mission when story_text blank")
	_check(
		r_ch3.find("Arrival") < r_ch3.find("The Vault"),
		"Prior chapters appear in project['chapters'] array order"
	)

	# Reorder chapters: move ch_2 before ch_1 and verify order immediately updates.
	chs[0] = ch2
	chs[1] = proj["chapters"][0]
	var tmp: Dictionary = chs[0]
	var orig_ch1: Dictionary = schema_cls.call(
		&"create_chapter", 1, "Arrival", 3, 3, 4, "Land", "ch_1"
	)
	orig_ch1["continuity_summary"] = "Cipher stolen at lighthouse."
	ch2["continuity_summary"] = "Vault flooded after ambush."
	proj["chapters"] = [ch2, orig_ch1, ch3]
	var r_reordered: String = str(cont_cls.call(&"build_prior_chapters_recap", proj, "ch_3", "en"))
	_check(
		r_reordered.find("Vault flooded") < r_reordered.find("Cipher stolen"),
		"Reordering project['chapters'] immediately updates prior chapter order"
	)
	var r_now_first: String = str(cont_cls.call(&"build_prior_chapters_recap", proj, "ch_2", "en"))
	_check(r_now_first.is_empty() and not tmp.is_empty(), "Reordered first chapter has no prior")


func _test_twelve_chapter_budget(schema_cls: GDScript, cont_cls: GDScript) -> void:
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_12", "Epic Campaign", "Ch 1", 3, 3, 4, ""
	)
	var chs: Array = []
	var filler: String = "The protagonist crossed the frozen border and uncovered a betrayal. "
	var long_body: String = filler.repeat(12)
	for i: int in range(1, 13):
		var ch: Dictionary = schema_cls.call(
			&"create_chapter", i, "Chapter %d" % i, 3, 3, 4, "", "ch_%d" % i
		)
		ch["continuity_summary"] = "MARKER_%02d: %s" % [i, long_body]
		chs.append(ch)
	proj["chapters"] = chs

	var max_budget: int = int(cont_cls.get(&"MAX_PRIOR_CONTINUITY_CHARS"))
	var recap: String = str(cont_cls.call(&"build_prior_chapters_recap", proj, "ch_12", "en"))
	_check(not recap.is_empty(), "12-chapter campaign produces non-empty recap for Chapter 12")
	_check(
		recap.length() <= max_budget,
		"12-chapter recap (%d chars) stays within budget (%d)" % [recap.length(), max_budget]
	)
	var lines: PackedStringArray = recap.split("\n")
	_check(lines.size() == 11, "All 11 prior chapters represented in 12-chapter campaign")
	if lines.size() == 11:
		_check(
			lines[10].length() > lines[0].length(),
			"Most recent chapter (%d chars) keeps fuller detail than oldest (%d chars)"
			% [lines[10].length(), lines[0].length()]
		)


func _test_stage3_prompt_injection(
	schema_cls: GDScript,
	cont_cls: GDScript,
	ai_node: Node
) -> void:
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_s3", "Spy Game", "Prologue", 3, 3, 4, "Infiltrate station"
	)
	var ch1: Dictionary = proj["chapters"][0]
	ch1["continuity_summary"] = "Agent stole the station keycard and alarmed the guards."
	var ch2: Dictionary = schema_cls.call(
		&"create_chapter", 2, "Train Escape", 3, 3, 4, "Board the midnight train", "ch_2"
	)
	(proj["chapters"] as Array).append(ch2)

	var beats: Array[Dictionary] = [{"beat_ids": [1], "custom_title": "Opening", "act": 0}]
	var lore_ch1: Dictionary = {
		"chapter_title": "Prologue",
		"strict_user_lore": true,
		"prior_chapters_continuity": str(
			cont_cls.call(&"build_prior_chapters_recap", proj, "ch_1", "en")
		)
	}
	var p1: Dictionary = ai_node.call(
		&"assemble_full_prompt", beats, lore_ch1, "none", "", [] as Array[String], "en"
	)
	_check(
		not str(p1.get("user", "")).contains("PRIOR CHAPTERS CONTINUITY"),
		"Stage 3 prompt for Chapter 1 omits PRIOR CHAPTERS CONTINUITY"
	)

	var lore_ch2: Dictionary = {
		"chapter_title": "Train Escape",
		"strict_user_lore": true,
		"prior_chapters_continuity": str(
			cont_cls.call(&"build_prior_chapters_recap", proj, "ch_2", "en")
		)
	}
	var p2: Dictionary = ai_node.call(
		&"assemble_full_prompt", beats, lore_ch2, "none", "", [] as Array[String], "en"
	)
	var u2: String = str(p2.get("user", ""))
	_check(
		u2.contains("PRIOR CHAPTERS CONTINUITY") and u2.contains("stole the station keycard"),
		"Stage 3 prompt for Chapter 2 includes PRIOR CHAPTERS CONTINUITY"
	)
	_check(
		str(p2.get("system", "")).contains("Honor all prior chapter outcomes"),
		"Stage 3 strict_user_lore reinforces prior chapter continuity"
	)

	var lore_ch2_ru: Dictionary = {
		"chapter_title": "Побег на поезде",
		"strict_user_lore": true,
		"prior_chapters_continuity": str(
			cont_cls.call(&"build_prior_chapters_recap", proj, "ch_2", "ru")
		)
	}
	var p2_ru: Dictionary = ai_node.call(
		&"assemble_full_prompt", beats, lore_ch2_ru, "none", "", [] as Array[String], "ru"
	)
	_check(
		str(p2_ru.get("user", "")).contains("КОНТЕКСТ ПРЕДЫДУЩИХ ГЛАВ"),
		"Stage 3 Russian prompt uses localized heading"
	)


func _test_screenplay_boundary_carryover(
	schema_cls: GDScript,
	sp_cls: GDScript,
	ai_node: Node
) -> void:
	var proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_sp", "Noir", "Chapter 1", 3, 3, 4, "Find the witness"
	)
	var ch1: Dictionary = proj["chapters"][0]
	ch1["continuity_summary"] = "Detective cornered the informant on the pier."
	ch1["matrix"]["cells"] = {
		"0_0_0": {
			"beat_uid": "b_1", "seq_code": "100", "beat_ids": [1],
			"custom_title": "Pier Arrival", "notes": "Rainy dock."
		},
		"0_0_1": {
			"beat_uid": "b_2", "seq_code": "110", "beat_ids": [2],
			"custom_title": "Pier Cliffhanger", "notes": "Informant drops a bloodied key."
		}
	}
	var ch2: Dictionary = schema_cls.call(
		&"create_chapter", 2, "Chapter 2", 3, 3, 4, "Track the key owner", "ch_2"
	)
	ch2["matrix"]["cells"] = {
		"0_0_0": {
			"beat_uid": "b_3", "seq_code": "100", "beat_ids": [3],
			"custom_title": "Locksmith Shop", "notes": "Detective inspects the bloodied key."
		}
	}
	(proj["chapters"] as Array).append(ch2)
	proj["script"]["beat_scripts"] = {
		"ch_1::b_2": "EXT. PIER - NIGHT\nThe informant leaps into the dark water, dropping a key."
	}

	var ch2_beats: Array[Dictionary] = sp_cls.call(&"collect_project_beats", proj, "ch_2")
	var ch1_beats: Array[Dictionary] = sp_cls.call(&"collect_project_beats", proj, "ch_1")
	_check(ch1_beats.size() == 2 and ch2_beats.size() == 1, "Screenplay test beats collected")
	if ch1_beats.size() < 2 or ch2_beats.is_empty():
		return

	var ctx_ch2_b1: Dictionary = sp_cls.call(
		&"build_chapter_draft_context", proj, ch2_beats[0], "replace", "en"
	)
	var prev_b: Dictionary = ctx_ch2_b1.get("prev_beat", {})
	_check(
		str(prev_b.get("custom_title", "")) == "Pier Cliffhanger",
		"Beat 1 of Chapter 2 pulls final beat of Chapter 1 into prev_beat"
	)
	_check(
		bool(prev_b.get("cross_chapter", false))
		and str(prev_b.get("excerpt", "")).contains("dropping a key"),
		"Cross-chapter prev_beat preserves script excerpt and cross_chapter flag"
	)
	_check(
		str(ctx_ch2_b1.get("prior_chapters_continuity", "")).contains("cornered the informant"),
		"Beat 1 of Chapter 2 populates prior_chapters_continuity"
	)

	var ctx_ch1_last: Dictionary = sp_cls.call(
		&"build_chapter_draft_context", proj, ch1_beats[1], "replace", "en"
	)
	var next_b: Dictionary = ctx_ch1_last.get("next_beat", {})
	_check(
		str(next_b.get("custom_title", "")) == "Locksmith Shop"
		and bool(next_b.get("cross_chapter", false)),
		"Final beat of Chapter 1 pulls Beat 1 of Chapter 2 into next_beat"
	)

	var sp_prompt: Dictionary = ai_node.call(
		&"build_screenplay_beat_prompt",
		ch2_beats[0], "Chapter 2", proj["bible"], "", "en", {}, "", false, ctx_ch2_b1
	)
	var sp_user: String = str(sp_prompt.get("user", ""))
	_check(
		sp_user.contains("PRIOR CHAPTERS CONTINUITY")
		and sp_user.contains("[From Chapter 1]")
		and sp_user.contains("dropping a key"),
		"Screenplay prompt injects PRIOR CHAPTERS CONTINUITY and cross-chapter PREVIOUS BEAT"
	)


func _test_recap_prompt_and_localization(schema_cls: GDScript, cont_cls: GDScript) -> void:
	var ch: Dictionary = schema_cls.call(
		&"create_chapter", 1, "Prologue", 3, 3, 4, "Survive the crash", "ch_1"
	)
	ch["story_text"] = "The ship went down over the tundra."
	var bible: Dictionary = {"strict_user_lore": true}
	var rp_en: Dictionary = cont_cls.call(
		&"build_chapter_recap_prompt", ch, bible, [] as Array[Dictionary], "en"
	)
	var rp_ru: Dictionary = cont_cls.call(
		&"build_chapter_recap_prompt", ch, bible, [] as Array[Dictionary], "ru"
	)
	_check(
		str(rp_en.get("system", "")).contains("STRICT USER LORE")
		and str(rp_en.get("user", "")).contains("Survive the crash"),
		"AI recap prompt honors strict_user_lore and chapter content (EN)"
	)
	_check(
		str(rp_ru.get("user", "")).contains("ЗАДАЧА:")
		and str(rp_ru.get("user", "")).contains("МИССИЯ ГЛАВЫ:"),
		"AI recap prompt localizes headings in Russian (RU)"
	)


func _test_beat_studio_ui_visibility(schema_cls: GDScript) -> void:
	var tab_scene: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	_check(tab_scene != null, "BeatStudioTab scene loaded")
	if tab_scene == null:
		return
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	var single_proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_single", "Solo", "Chapter 1", 3, 3, 4, "Solo mission"
	)
	tab.call(&"_load_project_into_ui", single_proj)
	var cont_panel: Control = tab.find_child("ChapterContinuityPanel", true, false) as Control
	var prior_box: Control = tab.find_child("PriorContinuityBox", true, false) as Control
	_check(cont_panel != null and not cont_panel.visible, "Single-chapter project hides panel")

	var multi_proj: Dictionary = schema_cls.call(
		&"create_game_project", "p_two", "Duo", "Chapter 1", 3, 3, 4, "First mission"
	)
	multi_proj["chapters"][0]["continuity_summary"] = "Chapter 1 ended on a cliffhanger."
	var ch2: Dictionary = schema_cls.call(
		&"create_chapter", 2, "Chapter 2", 3, 3, 4, "Second mission", "ch_2"
	)
	(multi_proj["chapters"] as Array).append(ch2)
	tab.call(&"_load_project_into_ui", multi_proj)
	_check(
		cont_panel != null and cont_panel.visible and prior_box != null and not prior_box.visible,
		"Multi-chapter Chapter 1 shows recap editor and hides prior continuity preview"
	)

	multi_proj["active_chapter_id"] = "ch_2"
	tab.call(&"_load_project_into_ui", multi_proj)
	_check(
		cont_panel != null and cont_panel.visible and prior_box != null and prior_box.visible,
		"Multi-chapter Chapter 2 shows both prior continuity preview and recap editor"
	)
	tab.queue_free()
