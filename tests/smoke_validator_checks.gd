extends RefCounted
## Smoke checks for PR #34 StructuralValidator and ProjectPacingBar.

const LocV2Cls = preload("res://scripts/ui/loc_v2.gd")

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const RepairPromptBuilderCls = preload("res://scripts/ai/repair_prompt_builder.gd")
const StructuralValidatorCls = preload("res://scripts/data/structural_validator.gd")


static func _test_structural_validator(check_fn: Callable) -> void:
	var planned: Array[Dictionary] = [
		{"beat_ids": [1]},
		{"beat_ids": [15]},
		{"beat_ids": [31]}
	]
	var t_start: int = Time.get_ticks_usec()
	var valid_en: String = (
		"Beat #1 opens the dockyard patrol (Mythos and Opsis). "
		+ "BUT the floodgate jams while guards sweep Beat #15. "
		+ "THEREFORE the player backtracks through Beat #31 using a wrench."
	)
	var rep_ok: Dictionary = StructuralValidatorCls.validate_treatment(
		valid_en, planned, "aristotle", "en"
	)
	var m_ok: Dictionary = rep_ok.get("metrics", {})
	check_fn.call(
		bool(rep_ok.get("valid", false))
		and int(m_ok.get("covered_beats_count", 0)) == 3
		and int(m_ok.get("but_count", 0)) >= 1
		and int(m_ok.get("therefore_count", 0)) >= 1,
		"StructuralValidator accepts valid EN treatment with full beat coverage and causality"
	)

	var invalid_en: String = (
		"In a neon-lit corridor, beat #1 begins and then a tapestry of dust falls. "
		+ "A stark reminder echoes through the hall."
	)
	var rep_bad: Dictionary = StructuralValidatorCls.validate_treatment(
		invalid_en, planned, "aristotle", "en"
	)
	var m_bad: Dictionary = rep_bad.get("metrics", {})
	var missing_var: Variant = m_bad.get("missing_beat_ids")
	var missing_ids: Array = missing_var if missing_var is Array else []
	var cl_en_var: Variant = m_bad.get("cliche_matches")
	var cl_en: Array = cl_en_var if cl_en_var is Array else []
	var fw_var: Variant = m_bad.get("missing_framework_terms")
	var missing_fw: Array = fw_var if fw_var is Array else []
	check_fn.call(
		not bool(rep_bad.get("valid", true))
		and missing_ids.has(15) and missing_ids.has(31)
		and int(m_bad.get("and_then_count", 0)) == 1
		and cl_en.has("neon-lit") and cl_en.has("tapestry") and cl_en.has("stark reminder")
		and not missing_fw.is_empty(),
		"StructuralValidator flags missing beats, 'and then', EN clichés, and framework terms"
	)

	var valid_ru: String = (
		"Бит #1 запускает обход шлюза. НО вентиль заклинило на #15. "
		+ "ПОЭТОМУ игрок возвращается через #31 за монтировкой."
	)
	var rep_ru_ok: Dictionary = StructuralValidatorCls.validate_treatment(
		valid_ru, planned, "none", "ru"
	)
	var m_ru_ok: Dictionary = rep_ru_ok.get("metrics", {})
	check_fn.call(
		bool(rep_ru_ok.get("valid", false))
		and int(m_ru_ok.get("but_count", 0)) == 1
		and int(m_ru_ok.get("therefore_count", 0)) == 1,
		"StructuralValidator accepts valid RU treatment with НО and ПОЭТОМУ"
	)

	var invalid_ru: String = (
		"Бит #1 начинается, а потом мурашки по спине бегут — симфония хаоса и неоновый свет."
	)
	var rep_ru_bad: Dictionary = StructuralValidatorCls.validate_treatment(
		invalid_ru, planned, "none", "ru"
	)
	var m_ru_bad: Dictionary = rep_ru_bad.get("metrics", {})
	var cl_ru_var: Variant = m_ru_bad.get("cliche_matches")
	var cl_ru: Array = cl_ru_var if cl_ru_var is Array else []
	check_fn.call(
		not bool(rep_ru_bad.get("valid", true))
		and int(m_ru_bad.get("and_then_count", 0)) == 1
		and cl_ru.has("мурашки по спине") and cl_ru.has("симфония хаоса")
		and cl_ru.has("неоновый свет"),
		"StructuralValidator flags RU clichés and weak Russian connectors"
	)

	var good_fountain: String = (
		"INT. SUBWAY LOCK - NIGHT\n\nBELLA\n(whispering)\nHold the lantern steady.\n"
	)
	var f_ok: Dictionary = StructuralValidatorCls.validate_fountain(good_fountain)
	check_fn.call(
		bool(f_ok.get("valid", false))
		and not bool(f_ok.get("has_code_fences", true))
		and bool(f_ok.get("has_scene_heading", false)),
		"StructuralValidator accepts clean Fountain scene"
	)

	var bad_fountain: String = (
		"```fountain\nBELLA\n(whispering\nA neon-lit symphony of chaos.\n```"
	)
	var f_bad: Dictionary = StructuralValidatorCls.validate_fountain(bad_fountain)
	var unclosed_var: Variant = f_bad.get("unclosed_parenthetical_lines")
	var unclosed: Array = unclosed_var if unclosed_var is Array else []
	var f_cl_var: Variant = f_bad.get("cliche_matches")
	var f_cl: Array = f_cl_var if f_cl_var is Array else []
	check_fn.call(
		not bool(f_bad.get("valid", true))
		and bool(f_bad.get("has_code_fences", false))
		and not bool(f_bad.get("has_scene_heading", true))
		and not unclosed.is_empty()
		and f_cl.has("neon-lit"),
		"StructuralValidator flags Fountain code fences, missing heading, unclosed paren, clichés"
	)

	var stripped: String = StructuralValidatorCls.strip_markdown_fences(bad_fountain)
	check_fn.call(
		not stripped.contains("```") and stripped.contains("BELLA"),
		"StructuralValidator.strip_markdown_fences removes fences and preserves scene text"
	)
	check_fn.call(
		StructuralValidatorCls.strip_markdown_fences(good_fountain) == good_fountain,
		"StructuralValidator.strip_markdown_fences is idempotent on clean text"
	)

	var elapsed_ms: float = float(Time.get_ticks_usec() - t_start) / 1000.0
	check_fn.call(
		elapsed_ms < 50.0,
		"StructuralValidator suite runs in < 50 ms (took %.2f ms)" % elapsed_ms
	)
	var tr_hdr: Dictionary = LocV2Cls.STRINGS_V2.get("val_treatment_hdr", {})
	var pc_hdr: Dictionary = LocV2Cls.STRINGS_V2.get("pacing_bar_title", {})
	check_fn.call(
		not str(tr_hdr.get("en", "")).is_empty() and not str(tr_hdr.get("ru", "")).is_empty()
		and str(tr_hdr.get("en", "")) != str(tr_hdr.get("ru", ""))
		and not str(pc_hdr.get("en", "")).is_empty() and not str(pc_hdr.get("ru", "")).is_empty()
		and str(pc_hdr.get("en", "")) != str(pc_hdr.get("ru", "")),
		"LocV2 provides distinct EN and RU strings for validator and pacing UI"
	)

	_test_think_stripping(check_fn)
	_test_all_ten_frameworks_en_ru(check_fn)
	_test_non_kgb_decks(check_fn)
	_test_propp_craft_and_entities(check_fn)
	_test_repair_prompt_and_loc_v2(check_fn)


static func _test_think_stripping(check_fn: Callable) -> void:
	var planned: Array[Dictionary] = [{"beat_ids": [1]}, {"beat_ids": [2]}]
	var tr_with_think: String = (
		"<think>neon-lit tapestry and then Beat #2</think>\n"
		+ "Beat #1 starts at the rusted gate. BUT the lever snaps. "
		+ "THEREFORE the scout climbs the pipe."
	)
	var rep: Dictionary = StructuralValidatorCls.validate_treatment(tr_with_think, planned)
	var m: Dictionary = rep.get("metrics", {})
	var missing_ids: Array = m.get("missing_beat_ids", [])
	var cliches: Array = m.get("cliche_matches", [])
	check_fn.call(
		bool(m.get("think_stripped", false))
		and cliches.is_empty()
		and int(m.get("and_then_count", 0)) == 0
		and missing_ids.has(2),
		"StructuralValidator strips <think> blocks (no false positives or false negatives)"
	)
	var f_with_think: String = "<think>INT. HIDDEN LAB - DAY</think>\nALEX\nWe move now.\n"
	var f_rep: Dictionary = StructuralValidatorCls.validate_fountain(f_with_think)
	check_fn.call(
		bool(f_rep.get("think_stripped", false))
		and not bool(f_rep.get("has_scene_heading", true)),
		"StructuralValidator.validate_fountain strips <think> before checking scene headings"
	)


static func _test_all_ten_frameworks_en_ru(check_fn: Callable) -> void:
	var t0: int = Time.get_ticks_usec()
	var samples: Dictionary = {
		"campbell": [
			"Call to Adventure begins, crossing the First Threshold.",
			"Зов к приключению и Пересечение первого порога."
		],
		"harmon": [
			"YOU start in comfort, then NEED drives the SEARCH.",
			"ТЫ в зоне комфорта, ПОТРЕБНОСТЬ толкает на ПОИСК."
		],
		"propp": [
			"Propp functions drive the villainy and hero moves.",
			"Функции Проппа задают вредительство и ходы героя."
		],
		"borges": [
			"The Besieged City defends while the Return Home looms.",
			"Осажденный город держится, пока Возвращение домой близко."
		],
		"booker": [
			"Overcoming the Monster pairs with Voyage and Return.",
			"Победа над чудовищем и Путешествие и возвращение."
		],
		"vonnegut": [
			"Man in Hole rises toward Cinderella triumph.",
			"Человек в яме выходит к сюжету Золушка."
		],
		"polti": [
			"Supplication escalates into Deliverance at dawn.",
			"Мольба переходит в Спасение на рассвете."
		],
		"aristotle": [
			"Mythos and Opsis anchor the chapter.",
			"Сюжет и Зрелищность держат главу."
		],
		"save_the_cat": [
			"Opening Image leads into the Catalyst and Midpoint.",
			"Открывающий образ и Катализатор задают темп."
		],
		"act_structures": [
			"Act I setup shifts into Act II confrontation.",
			"Акт I завязка переходит в Акт II конфронтация."
		]
	}
	var generic_text: String = "The courier crosses the bridge and unlocks the valve."
	var all_flagged: bool = true
	var all_en_ok: bool = true
	var all_ru_ok: bool = true
	for fw_id_var: Variant in samples.keys():
		var fw_id: String = str(fw_id_var)
		var pair: Array = samples[fw_id_var]
		var r_miss: Dictionary = StructuralValidatorCls.validate_treatment(
			generic_text, [], fw_id, "en"
		)
		var r_en: Dictionary = StructuralValidatorCls.validate_treatment(
			str(pair[0]), [], fw_id, "en"
		)
		var r_ru: Dictionary = StructuralValidatorCls.validate_treatment(
			str(pair[1]), [], fw_id, "ru"
		)
		if (r_miss["metrics"]["missing_framework_terms"] as Array).is_empty():
			all_flagged = false
		if not (r_en["metrics"]["missing_framework_terms"] as Array).is_empty():
			all_en_ok = false
		if not (r_ru["metrics"]["missing_framework_terms"] as Array).is_empty():
			all_ru_ok = false
	var sub_miss: Dictionary = StructuralValidatorCls.validate_treatment(
		"The Return Home ends quietly.", [], "borges", "en", {"subtype": "besieged_city"}
	)
	var sub_hit: Dictionary = StructuralValidatorCls.validate_treatment(
		"The Besieged City holds the eastern wall.", [], "borges", "en",
		{"subtype": "besieged_city"}
	)
	var fw_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	check_fn.call(
		all_flagged and all_en_ok and all_ru_ok
		and not (sub_miss["metrics"]["missing_framework_terms"] as Array).is_empty()
		and (sub_hit["metrics"]["missing_framework_terms"] as Array).is_empty()
		and fw_ms < 50.0,
		"StructuralValidator validates all 10 frameworks in EN/RU + subtype in %.2f ms" % fw_ms
	)


static func _test_non_kgb_decks(check_fn: Callable) -> void:
	var deck_rows: Array[Dictionary] = [
		{"beat_ids": [], "custom_title": "Scene 1: Dockyard Entry", "seq_code": "0100"},
		{"beat_ids": [], "custom_title": "2. Call to Adventure", "seq_code": "0110"},
		{"beat_ids": [], "custom_title": "β Absentation", "seq_code": "0120"}
	]
	var partial_text: String = (
		"In SEQ. 0100 the team enters the dockyard. BUT the Call to Adventure "
		+ "forces a detour. THEREFORE the pier collapses."
	)
	var rep_part: Dictionary = StructuralValidatorCls.validate_treatment(partial_text, deck_rows)
	var m_p: Dictionary = rep_part.get("metrics", {})
	var miss_cards: Array = m_p.get("missing_card_labels", [])
	check_fn.call(
		int(m_p.get("planned_beats_count", 0)) == 3
		and int(m_p.get("covered_beats_count", 0)) == 2
		and miss_cards.size() == 1 and str(miss_cards[0]).contains("Absentation"),
		"StructuralValidator tracks non-KGB custom/Campbell/Propp/seq_code beat coverage"
	)
	var full_text: String = partial_text + " Meanwhile Absentation leaves the post unguarded."
	var rep_full: Dictionary = StructuralValidatorCls.validate_treatment(full_text, deck_rows)
	check_fn.call(
		int(rep_full["metrics"]["covered_beats_count"]) == 3
		and (rep_full["metrics"]["missing_card_labels"] as Array).is_empty(),
		"StructuralValidator marks non-KGB deck cards covered when titles/symbols appear"
	)


static func _test_propp_craft_and_entities(check_fn: Callable) -> void:
	var ents: Array = [
		{
			"id": "ent_1", "slug": "josephine_k", "type": "character",
			"display_name": "Josephine K", "aliases": ["Jo"]
		},
		{
			"id": "ent_2", "slug": "brass_key", "type": "item",
			"display_name": "Brass Key", "aliases": []
		}
	]
	var beats: Array[Dictionary] = [
		{
			"beat_ids": [1],
			"entity_tags": {"character_ids": ["ent_1"], "item_ids": ["ent_2"]}
		}
	]
	var ctx: Dictionary = {
		"propp": {
			"formula_string": "β A",
			"tokens": [
				{"raw": "β", "symbol": "β", "name": "Absentation"},
				{"raw": "A", "symbol": "A", "name": "Villainy"}
			]
		},
		"propp_archetypes": {"hero": "Josephine K", "villain": "Warden Vex"},
		"craft_lens_id": "shklovsky:ostranenie",
		"entities": ents,
		"strict_user_lore": true
	}
	var bad_tr: String = (
		"Beat #1 begins and feels like a sense of inner turmoil as someone waits."
	)
	var r_bad: Dictionary = StructuralValidatorCls.validate_treatment(bad_tr, beats, "none", "en", ctx)
	var mb: Dictionary = r_bad.get("metrics", {})
	check_fn.call(
		not (mb.get("missing_propp_moves", []) as Array).is_empty()
		and not (mb.get("missing_propp_archetypes", []) as Array).is_empty()
		and not (mb.get("craft_lens_violations", []) as Array).is_empty()
		and (mb.get("missing_entities", []) as Array).has("Brass Key"),
		"StructuralValidator flags Propp moves, archetypes, craft lens, and missing entities"
	)

	var bad_f: String = (
		"INT. SUBWAY - NIGHT\n\n"
		+ "Jo feels like the tunnel has emotional weight.\n\n"
		+ "STRANGER\nWho goes there?\n"
	)
	var f_ctx: Dictionary = {
		"beat": beats[0], "entities": ents, "strict_user_lore": true,
		"craft_lens_id": "shklovsky:visual_vs_dialogue"
	}
	var rf: Dictionary = StructuralValidatorCls.validate_fountain(bad_f, f_ctx)
	check_fn.call(
		(rf.get("missing_entities", []) as Array).has("Brass Key")
		and (rf.get("unregistered_speakers", []) as Array).has("STRANGER")
		and not (rf.get("craft_lens_violations", []) as Array).is_empty(),
		"StructuralValidator.validate_fountain flags strict_user_lore cues, entities, craft lens"
	)


static func _test_repair_prompt_and_loc_v2(check_fn: Callable) -> void:
	var report: Dictionary = {
		"has_errors": true,
		"has_warnings": true,
		"issues": [
			{"severity": "error", "code": "markdown_code_fences", "params": {"count": 2}},
			{
				"severity": "warning",
				"code": "unregistered_character_cues",
				"params": {"speakers": ["STRANGER"], "count": 1}
			}
		]
	}
	var huge_draft: String = "<think>secret</think>\n" + "A".repeat(9000)
	var prompt: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"fountain", huge_draft, report,
		{"entities": [{"type": "character", "display_name": "Josephine K"}]}, "en"
	)
	var user_s: String = str(prompt.get("user", ""))
	check_fn.call(
		not str(prompt.get("system", "")).is_empty()
		and user_s.length() <= RepairPromptBuilderCls.MAX_USER_CHARS
		and not user_s.contains("secret")
		and user_s.contains("STRANGER")
		and user_s.contains("Josephine K"),
		"RepairPromptBuilder builds bounded repair prompt with think stripped and failed constraints"
	)

	var keys_ok: bool = true
	for k: String in [
		"val_fix_ai_btn", "val_fix_ai_tip", "val_repairing_status",
		"val_issue_missing_cards_fmt", "val_issue_missing_propp_moves_fmt",
		"val_issue_missing_propp_arch_fmt", "val_issue_craft_lens_fmt",
		"val_issue_missing_entities_fmt", "val_issue_unregistered_cues_fmt"
	]:
		var entry: Dictionary = LocV2Cls.STRINGS_V2.get(k, {})
		var en_v: String = str(entry.get("en", ""))
		var ru_v: String = str(entry.get("ru", ""))
		if en_v.is_empty() or ru_v.is_empty() or en_v == ru_v:
			keys_ok = false
	check_fn.call(keys_ok, "LocV2 has distinct EN and RU strings for all new validator/repair keys")


## Verifies ProjectSchema.compute_project_pacing_stats across a multi-chapter V2 project.
static func _test_project_pacing_stats(check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_mem", "Pacing Test", "Chapter 1", 3, 3, 4
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Chapter 2", 3, 3, 4)
	var chs: Array = proj["chapters"]
	chs.append(ch2)

	var ch1: Dictionary = chs[0]
	var c1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [1, 4], "notes": "INT. HALL - DAY"
	}
	c1["a1_r0_c0"] = {
		"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [4], "notes": ""
	}
	var c2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2["a2_r0_c0"] = {
		"beat_uid": "b_3", "seq_code": "0200", "beat_ids": [15], "notes": ""
	}
	var scr: Dictionary = proj["script"]
	var bs: Dictionary = scr["beat_scripts"]
	bs["%s::b_3" % str(ch2.get("id", ""))] = "EXT. ROOF - NIGHT\n\nWind howls."

	var stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(proj)
	var per_act_var: Variant = stats.get("per_act_counts")
	var per_act: Array = per_act_var if per_act_var is Array else []
	var freq_var: Variant = stats.get("beat_frequency")
	var freq: Dictionary = freq_var if freq_var is Dictionary else {}
	check_fn.call(
		int(stats.get("chapter_count", 0)) == 2
		and int(stats.get("total_cells", 0)) == 3
		and int(stats.get("total_beats", 0)) == 4
		and int(stats.get("unique_beats_count", 0)) == 3,
		"Project pacing counts chapters (2), cells (3), total beats (4), unique beats (3)"
	)
	check_fn.call(
		per_act.size() == 3
		and int(per_act[0]) == 1 and int(per_act[1]) == 1 and int(per_act[2]) == 1,
		"Project pacing aggregates per-Act counts accurately"
	)
	check_fn.call(
		int(freq.get(4, 0)) == 2 and int(freq.get(1, 0)) == 1 and int(freq.get(15, 0)) == 1,
		"Project pacing aggregates beat frequency map accurately"
	)
	check_fn.call(
		int(stats.get("scripted_beats_count", 0)) == 2
		and absf(float(stats.get("scripted_coverage_pct", 0.0)) - 66.6667) < 0.1,
		"Project pacing computes scripted beat coverage (2/3 = 66.7%)"
	)
