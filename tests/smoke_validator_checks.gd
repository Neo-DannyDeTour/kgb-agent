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
	_test_validator_think_sanitization(check_fn)
	_test_validator_scaling_and_edge_cases(check_fn)


## Verifies StructuralValidator detects and excludes leaked <think> blocks from all scoring checks.
static func _test_validator_think_sanitization(check_fn: Callable) -> void:
	var planned: Array[Dictionary] = [
		{"beat_ids": [1]},
		{"beat_ids": [15]}
	]
	var leaked_treatment: String = (
		"<think>Plan Beat #15 with BUT and THEREFORE and then a neon-lit corridor.</think>\n"
		+ "Beat #1 opens the dockyard patrol cleanly."
	)
	var rep_t: Dictionary = StructuralValidatorCls.validate_treatment(
		leaked_treatment, planned, "none", "en"
	)
	var m_t: Dictionary = rep_t.get("metrics", {})
	var missing_v: Variant = m_t.get("missing_beat_ids")
	var missing_t: Array = missing_v if missing_v is Array else []
	var cl_v: Variant = m_t.get("cliche_matches")
	var cl_t: Array = cl_v if cl_v is Array else []
	var has_leak_issue: bool = _has_issue_code(rep_t.get("issues"), "leaked_think_blocks")
	check_fn.call(
		not bool(rep_t.get("valid", true))
		and bool(rep_t.get("has_think_blocks", false))
		and has_leak_issue
		and int(m_t.get("covered_beats_count", 0)) == 1
		and missing_t.has(15)
		and int(m_t.get("but_count", 1)) == 0
		and int(m_t.get("therefore_count", 1)) == 0
		and int(m_t.get("and_then_count", 1)) == 0
		and cl_t.is_empty(),
		"StructuralValidator.validate_treatment flags <think> and excludes it from scoring"
	)

	var leaked_fountain: String = (
		"<think>INT. FAKE - DAY\n(unclosed\nA neon-lit tapestry.\n```</think>\n"
		+ "INT. SUBWAY LOCK - NIGHT\n\nBELLA\nHold steady.\n"
	)
	var rep_f: Dictionary = StructuralValidatorCls.validate_fountain(leaked_fountain)
	var f_unclosed_v: Variant = rep_f.get("unclosed_parenthetical_lines")
	var f_unclosed: Array = f_unclosed_v if f_unclosed_v is Array else []
	var f_cl_v: Variant = rep_f.get("cliche_matches")
	var f_cl: Array = f_cl_v if f_cl_v is Array else []
	check_fn.call(
		not bool(rep_f.get("valid", true))
		and bool(rep_f.get("has_think_blocks", false))
		and _has_issue_code(rep_f.get("issues"), "leaked_think_blocks")
		and bool(rep_f.get("has_scene_heading", false))
		and not bool(rep_f.get("has_code_fences", true))
		and f_unclosed.is_empty()
		and f_cl.is_empty(),
		"StructuralValidator.validate_fountain flags <think> and excludes it from Fountain lint"
	)

	var stripped: String = StructuralValidatorCls.strip_think_blocks(leaked_fountain)
	check_fn.call(
		not stripped.contains("<think>") and not stripped.contains("FAKE")
		and stripped.begins_with("INT. SUBWAY LOCK - NIGHT"),
		"StructuralValidator.strip_think_blocks removes reasoning block cleanly"
	)
	var clean_sample: String = "INT. HALL - DAY\n\nDoor opens."
	check_fn.call(
		StructuralValidatorCls.strip_think_blocks(clean_sample) == clean_sample,
		"StructuralValidator.strip_think_blocks is idempotent on clean text"
	)


## Returns true if `issues_var` contains an issue dictionary matching `target_code`.
static func _has_issue_code(issues_var: Variant, target_code: String) -> bool:
	if not (issues_var is Array):
		return false
	for item_var: Variant in (issues_var as Array):
		if item_var is Dictionary and str((item_var as Dictionary).get("code", "")) == target_code:
			return true
	return false


## Verifies beat ID boundary rules, 55-beat aristotle parity, and warm-cache latency.
static func _test_validator_scaling_and_edge_cases(check_fn: Callable) -> void:
	var edge_planned: Array[Dictionary] = [
		{"beat_ids": [1]},
		{"beat_ids": [12]},
		{"beat_ids": [15]},
		{"beat_ids": [55]}
	]
	var edge_text: String = (
		"Beat #1 starts near #015 and #123 and 1#15, with beat 015 and upbeat 15 nearby. "
		+ "BUT the signal fails before beat 123 triggers. "
		+ "THEREFORE the crew escapes during Бит 55."
	)
	var edge_rep: Dictionary = StructuralValidatorCls.validate_treatment(
		edge_text, edge_planned, "none", "en"
	)
	var edge_m: Dictionary = edge_rep.get("metrics", {})
	var edge_missing_var: Variant = edge_m.get("missing_beat_ids")
	var edge_missing: Array = edge_missing_var if edge_missing_var is Array else []
	check_fn.call(
		int(edge_m.get("covered_beats_count", 0)) == 2
		and edge_missing.size() == 2
		and edge_missing.has(12)
		and edge_missing.has(15)
		and not edge_missing.has(1)
		and not edge_missing.has(55),
		"StructuralValidator preserves beat ID boundaries (#015, #123, 1#15, upbeat 15)"
	)

	var planned_55: Array[Dictionary] = []
	var paragraphs: PackedStringArray = PackedStringArray()
	for bid: int in range(1, 56):
		planned_55.append({"beat_ids": [bid]})
		if bid <= 54:
			var marker: String = "#%d" % bid
			if bid % 3 == 0:
				marker = "Beat %d" % bid
			elif bid % 3 == 2:
				marker = "Бит #%d" % bid
			paragraphs.append(
				"Scene segment for %s unfolds across the rain-slicked harbor district with " % marker
				+ "tight pacing and clear tactical stakes. BUT the patrol shifts its route, "
				+ "THEREFORE the protagonist adapts the plan around the lighthouse Mythos and Opsis."
			)
	var large_treatment: String = "\n\n".join(paragraphs)

	var rep_first: Dictionary = StructuralValidatorCls.validate_treatment(
		large_treatment, planned_55, "aristotle", "en"
	)
	var t_warm_start: int = Time.get_ticks_usec()
	var rep_second: Dictionary = StructuralValidatorCls.validate_treatment(
		large_treatment, planned_55, "aristotle", "en"
	)
	var warm_ms: float = float(Time.get_ticks_usec() - t_warm_start) / 1000.0

	var m_large: Dictionary = rep_first.get("metrics", {})
	var missing_large_var: Variant = m_large.get("missing_beat_ids")
	var missing_large: Array = missing_large_var if missing_large_var is Array else []
	var fw_large_var: Variant = m_large.get("missing_framework_terms")
	var fw_large: Array = fw_large_var if fw_large_var is Array else []
	check_fn.call(
		int(m_large.get("planned_beats_count", 0)) == 55
		and int(m_large.get("covered_beats_count", 0)) == 54
		and missing_large.size() == 1
		and int(missing_large[0]) == 55
		and int(m_large.get("but_count", 0)) == 54
		and int(m_large.get("therefore_count", 0)) == 54
		and fw_large.is_empty(),
		"StructuralValidator validates 55-beat multi-page aristotle treatment accurately"
	)
	check_fn.call(
		rep_first == rep_second,
		"StructuralValidator returns identical reports across repeated cached calls"
	)
	check_fn.call(
		warm_ms < 25.0,
		"StructuralValidator 55-beat warm-cache call runs in < 25 ms (took %.2f ms)" % warm_ms
	)

	_test_think_stripping(check_fn)
	_test_all_ten_frameworks_en_ru(check_fn)
	_test_non_kgb_decks(check_fn)
	_test_propp_craft_and_entities(check_fn)
	_test_propp_validation_scoping(check_fn)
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

	var propp_chapter: Dictionary = {
		"formula_string": "β A",
		"tokens": [
			{"raw": "β", "symbol": "β", "name": "Absentation"},
			{"raw": "A", "symbol": "A", "name": "Villainy"}
		]
	}
	var structured_arch: Dictionary = {
		"hero": {"entity_id": "ent_1", "label": "Stale Hero Label"},
		"villain": {"entity_id": "", "label": "Warden Vex"}
	}
	var scoped_beat: Dictionary = {
		"beat_ids": [1],
		"framework_meta": {
			"framework_id": "propp",
			"propp_symbol": "A",
			"propp_subtype": "A",
			"move_index": 0,
			"move_label": "Move 1"
		}
	}
	var f_scoped_ctx: Dictionary = {
		"beat": scoped_beat,
		"entities": ents,
		"propp": propp_chapter,
		"propp_archetypes": structured_arch
	}
	var f_missing_propp: String = "INT. VAULT - NIGHT\n\nThe guard checks the brass lock.\n"
	var rf_scoped_bad: Dictionary = StructuralValidatorCls.validate_fountain(
		f_missing_propp, f_scoped_ctx
	)
	var rf_moves: Array = rf_scoped_bad.get("missing_propp_moves", [])
	var rf_arch: Array = rf_scoped_bad.get("missing_propp_archetypes", [])
	check_fn.call(
		not bool(rf_scoped_bad.get("valid", true))
		and rf_moves.size() == 1 and rf_moves.has("A (Villainy)")
		and rf_arch.size() == 1 and rf_arch.has("Warden Vex (villain)"),
		"validate_fountain scopes Propp moves and sphere archetypes to beat framework_meta"
	)

	var f_ok_propp: String = (
		"INT. VAULT - NIGHT\n\nWarden Vex commits an act of Villainy and takes the ledger.\n"
	)
	var rf_scoped_ok: Dictionary = StructuralValidatorCls.validate_fountain(
		f_ok_propp, f_scoped_ctx
	)
	check_fn.call(
		bool(rf_scoped_ok.get("valid", false))
		and (rf_scoped_ok.get("missing_propp_moves", []) as Array).is_empty()
		and (rf_scoped_ok.get("missing_propp_archetypes", []) as Array).is_empty(),
		"validate_fountain clears scoped Propp warnings when beat symbol and sphere appear"
	)

	var f_unscoped_ctx: Dictionary = {
		"entities": ents,
		"propp": propp_chapter,
		"propp_archetypes": structured_arch
	}
	var rf_unscoped_bad: Dictionary = StructuralValidatorCls.validate_fountain(
		f_missing_propp, f_unscoped_ctx
	)
	var unscoped_arch: Array = rf_unscoped_bad.get("missing_propp_archetypes", [])
	check_fn.call(
		(rf_unscoped_bad.get("missing_propp_moves", []) as Array).size() == 2
		and unscoped_arch.has("Josephine K (hero)")
		and unscoped_arch.has("Warden Vex (villain)"),
		"validate_fountain falls back to full Propp context and resolves structured entity names"
	)


static func _test_propp_validation_scoping(check_fn: Callable) -> void:
	var ents: Array = [
		{
			"id": "ent_1", "slug": "mira_vance", "type": "character",
			"display_name": "Mira Vance", "aliases": ["Mira"]
		}
	]
	var full_arch: Dictionary = {
		"hero": {"entity_id": "ent_1", "label": "Mira Vance"},
		"villain": {"entity_id": "", "label": "Warden Vex"},
		"donor": {"entity_id": "", "label": "Brass Lantern"},
		"helper": {"entity_id": "", "label": "Radio Handset"},
		"princess": {"entity_id": "", "label": "Harbor Beacon"},
		"dispatcher": {"entity_id": "", "label": "Captain Orlov"},
		"false_hero": {"entity_id": "", "label": "Decoy Signal"}
	}
	var empty_norm_propp: Dictionary = ProjectSchemaCls.normalize_chapter_propp({})
	var non_propp_beats: Array[Dictionary] = [{"beat_ids": [1]}]
	var tr_text: String = (
		"Beat #1 opens at the pier. BUT the gate jams. THEREFORE the crew climbs the ladder."
	)
	var tr_ctx: Dictionary = {
		"subtype": "three_act",
		"propp": empty_norm_propp,
		"propp_archetypes": full_arch,
		"entities": ents
	}
	var rep_non_propp: Dictionary = StructuralValidatorCls.validate_treatment(
		tr_text, non_propp_beats, "act_structures", "en", tr_ctx
	)
	var m_np: Dictionary = rep_non_propp.get("metrics", {})
	check_fn.call(
		not empty_norm_propp.is_empty()
		and (m_np.get("missing_propp_moves", []) as Array).is_empty()
		and (m_np.get("missing_propp_archetypes", []) as Array).is_empty(),
		"validate_treatment skips Propp archetypes when normalized chapter propp has zero tokens"
	)

	var propp_chapter: Dictionary = {
		"formula_string": "β A",
		"tokens": [
			{"raw": "β", "symbol": "β", "name": "Absentation"},
			{"raw": "A", "symbol": "A", "name": "Villainy"}
		]
	}
	var plain_beat: Dictionary = {"beat_ids": [1]}
	var campbell_beat: Dictionary = {
		"beat_ids": [2],
		"framework_meta": {"framework_id": "campbell", "stage_id": "campbell_1"}
	}
	var scene_txt: String = (
		"INT. TOWER PIER - NIGHT\n\nRain hammers the steel walkway.\n\n"
		+ "WARDEN VEX\nHold the floodgate.\n"
	)
	var rf_plain: Dictionary = StructuralValidatorCls.validate_fountain(
		scene_txt,
		{
			"beat": plain_beat,
			"entities": ents,
			"strict_user_lore": true,
			"propp": propp_chapter,
			"propp_archetypes": full_arch
		}
	)
	var rf_campbell: Dictionary = StructuralValidatorCls.validate_fountain(
		scene_txt,
		{
			"beat": campbell_beat,
			"entities": ents,
			"strict_user_lore": true,
			"propp": propp_chapter,
			"propp_archetypes": full_arch
		}
	)
	check_fn.call(
		(rf_plain.get("missing_propp_moves", []) as Array).is_empty()
		and (rf_plain.get("missing_propp_archetypes", []) as Array).is_empty()
		and (rf_plain.get("unregistered_speakers", []) as Array).is_empty()
		and (rf_campbell.get("missing_propp_moves", []) as Array).is_empty()
		and (rf_campbell.get("missing_propp_archetypes", []) as Array).is_empty(),
		"validate_fountain skips Propp checks on non-Propp beats while keeping strict-lore cues"
	)

	var starter_file: FileAccess = FileAccess.open("res://data/starter_project.json", FileAccess.READ)
	var starter_ok: bool = false
	if starter_file != null:
		var parsed: Variant = JSON.parse_string(starter_file.get_as_text())
		if parsed is Dictionary:
			var raw_proj_var: Variant = (parsed as Dictionary).get("en")
			if raw_proj_var is Dictionary:
				var starter: Dictionary = ProjectSchemaCls.normalize_project(
					(raw_proj_var as Dictionary).duplicate(true)
				)
				var s_bible: Dictionary = starter.get("bible", {}) as Dictionary
				var s_ents: Array = s_bible.get("entities", []) as Array
				var s_arch: Dictionary = s_bible.get("propp_archetypes", {}) as Dictionary
				var scenes_checked: int = 0
				var propp_warns: int = 0
				for ch_var: Variant in (starter.get("chapters", []) as Array):
					if not (ch_var is Dictionary):
						continue
					var ch: Dictionary = ch_var
					var ch_propp: Dictionary = ProjectSchemaCls.normalize_chapter_propp(
						ch.get("propp")
					)
					var mat: Dictionary = ch.get("matrix", {}) as Dictionary
					var cells: Dictionary = mat.get("cells", {}) as Dictionary
					var ch_beats: Array[Dictionary] = []
					for cell_var: Variant in cells.values():
						if not (cell_var is Dictionary):
							continue
						var cell: Dictionary = cell_var
						ch_beats.append(cell)
						var notes: String = str(cell.get("notes", "")).strip_edges()
						if notes.is_empty():
							continue
						scenes_checked += 1
						var rep_s: Dictionary = StructuralValidatorCls.validate_fountain(
							notes,
							{
								"beat": cell,
								"entities": s_ents,
								"propp_archetypes": s_arch,
								"propp": ch_propp,
								"strict_user_lore": bool(s_bible.get("strict_user_lore", false))
							}
						)
						if not (rep_s.get("missing_propp_moves", []) as Array).is_empty():
							propp_warns += 1
						if not (rep_s.get("missing_propp_archetypes", []) as Array).is_empty():
							propp_warns += 1
					var rep_tr: Dictionary = StructuralValidatorCls.validate_treatment(
						str(ch.get("continuity_summary", "")),
						ch_beats,
						str(ch.get("framework_id", "none")),
						"en",
						{
							"subtype": str(ch.get("subtype", "")),
							"propp": ch_propp,
							"propp_archetypes": s_arch,
							"entities": s_ents
						}
					)
					var m_tr: Dictionary = rep_tr.get("metrics", {})
					if not (m_tr.get("missing_propp_moves", []) as Array).is_empty():
						propp_warns += 1
					if not (m_tr.get("missing_propp_archetypes", []) as Array).is_empty():
						propp_warns += 1
				starter_ok = scenes_checked >= 10 and propp_warns == 0
	check_fn.call(
		starter_ok,
		"starter_project.json non-Propp scenes and treatments emit zero Propp warnings"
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
			},
			{"severity": "warning", "code": "leaked_think_blocks", "params": {"count": 2}}
		]
	}
	var long_body: String = "A".repeat(9000)
	var huge_draft: String = "<think>secret</think>\n" + long_body
	var ctx: Dictionary = {"entities": [{"type": "character", "display_name": "Josephine K"}]}
	var prompt: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"fountain", huge_draft, report, ctx, "en"
	)
	var sys_en: String = str(prompt.get("system", ""))
	var user_s: String = str(prompt.get("user", ""))
	check_fn.call(
		not sys_en.is_empty()
		and user_s.contains(long_body)
		and user_s.contains("OUTPUT: Return ONLY")
		and not user_s.contains("secret")
		and user_s.contains("STRANGER")
		and user_s.contains("Josephine K")
		and user_s.contains("leaked <think> reasoning block(s)")
		and user_s.contains("Do NOT output <think> blocks"),
		"RepairPromptBuilder preserves full 9000-char draft, strips think, and guides leaked_think"
	)

	var ru_report: Dictionary = {
		"has_errors": true,
		"has_warnings": true,
		"issues": [
			{"severity": "error", "code": "missing_beats", "params": {"ids": [1, 4]}},
			{
				"severity": "warning",
				"code": "unregistered_character_cues",
				"params": {"speakers": ["STRANGER"], "count": 1}
			},
			{"severity": "warning", "code": "leaked_think_blocks", "params": {"count": 1}}
		]
	}
	var prompt_ru: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"treatment", huge_draft, ru_report, ctx, "ru"
	)
	var sys_ru: String = str(prompt_ru.get("system", ""))
	var user_ru: String = str(prompt_ru.get("user", ""))
	check_fn.call(
		sys_ru.contains("ЗАДАЧА:")
		and not sys_ru.contains("TASK:")
		and user_ru.contains("ВЫЯВЛЕННЫЕ ДИАГНОСТИЧЕСКИЕ ЗАМЕЧАНИЯ")
		and user_ru.contains("НАРУШЕННЫЕ ОГРАНИЧЕНИЯ:")
		and user_ru.contains("ТЕКУЩИЙ ЧЕРНОВИК ДЛЯ ИСПРАВЛЕНИЯ:")
		and user_ru.contains("ВЫВОД:")
		and not user_ru.contains("FAILED DIAGNOSTIC ISSUES")
		and not user_ru.contains("VIOLATED CONSTRAINTS")
		and not user_ru.contains("CURRENT DRAFT TO REPAIR")
		and not user_ru.contains("OUTPUT:")
		and user_ru.contains("Пропущены ссылки на запланированные KGB-биты")
		and user_ru.contains("Обнаружено фрагментов размышлений <think>: 1")
		and user_ru.contains("НЕ выводи блоки <think>")
		and user_ru.contains("СТРОГИЙ ЛОР:")
		and user_ru.contains(long_body)
		and not user_ru.contains("secret"),
		"RepairPromptBuilder localizes system, headers, descriptions, and constraints in Russian"
	)

	var small_ollama_lim: int = RepairPromptBuilderCls.get_safe_draft_char_limit("ollama", 2048)
	var def_ollama_lim: int = RepairPromptBuilderCls.get_safe_draft_char_limit("ollama", 8192)
	var cloud_lim: int = RepairPromptBuilderCls.get_safe_draft_char_limit("gemini", 2048)
	check_fn.call(
		small_ollama_lim >= 1500
		and small_ollama_lim < 4000
		and def_ollama_lim >= 9000
		and cloud_lim >= 100000,
		"RepairPromptBuilder computes provider-aware safe draft limits for Ollama and cloud"
	)

	var keys_ok: bool = true
	for k: String in [
		"val_fix_ai_btn", "val_fix_ai_tip", "val_repairing_status",
		"val_repair_too_long_fmt",
		"val_issue_missing_cards_fmt", "val_issue_missing_propp_moves_fmt",
		"val_issue_missing_propp_arch_fmt", "val_issue_craft_lens_fmt",
		"val_issue_craft_lens_visual_fmt", "val_issue_craft_lens_causality_fmt",
		"val_issue_craft_lens_obstacle_fmt", "val_issue_craft_lens_hooks_fmt",
		"stranger_things_all_lessons",
		"val_issue_missing_entities_fmt", "val_issue_unregistered_cues_fmt"
	]:
		var entry: Dictionary = LocV2Cls.STRINGS_V2.get(k, {})
		var en_v: String = str(entry.get("en", ""))
		var ru_v: String = str(entry.get("ru", ""))
		if en_v.is_empty() or ru_v.is_empty() or en_v == ru_v:
			keys_ok = false
	check_fn.call(keys_ok, "LocV2 has distinct EN and RU strings for all new validator/repair keys")
	_test_per_lens_validation_and_repair(check_fn)


## Verifies deterministic per-lens validation families and lens-specific EN/RU repair prompts.
static func _test_per_lens_validation_and_repair(check_fn: Callable) -> void:
	var t0: int = Time.get_ticks_usec()

	var dlg_only_fountain: String = (
		"INT. OFFICE - NIGHT\n\n"
		+ "ALEX\nWe should talk about the plan.\n\n"
		+ "MIRA\nWe already discussed it yesterday.\n\n"
		+ "ALEX\nNothing has changed since then.\n\n"
		+ "MIRA\nThen why are we still talking?\n\n"
		+ "ALEX\nBecause someone has to explain it.\n\n"
		+ "MIRA\nFine, keep explaining.\n"
	)
	var rep_vis_f: Dictionary = StructuralValidatorCls.validate_fountain(
		dlg_only_fountain, {"craft_lens_id": "shklovsky:visual_vs_dialogue"}
	)
	var iss_vis_f: Dictionary = _find_issue(rep_vis_f.get("issues"), "craft_lens_violation")
	var p_vis_f: Dictionary = iss_vis_f.get("params", {}) as Dictionary

	var dlg_heavy_tr: String = (
		"Alex says \"We should wait here.\" Mira asks \"Why wait?\" "
		+ "Alex replies \"Because it is quiet.\" Mira explains \"Nobody knows.\""
	)
	var rep_vis_t: Dictionary = StructuralValidatorCls.validate_treatment(
		dlg_heavy_tr, [], "none", "en", {"craft_lens_id": "shklovsky:visual_vs_dialogue"}
	)
	var iss_vis_t: Dictionary = _find_issue(rep_vis_t.get("issues"), "craft_lens_violation")
	var p_vis_t: Dictionary = iss_vis_t.get("params", {}) as Dictionary

	check_fn.call(
		str(p_vis_f.get("reason", "")) == "visual_vs_dialogue"
		and str(p_vis_f.get("rule_hint", "")) == "add_visual_action_beats"
		and str(p_vis_t.get("reason", "")) == "visual_vs_dialogue",
		"shklovsky:visual_vs_dialogue flags dialogue-heavy Fountain and treatments distinctly"
	)

	var weak_causal_tr: String = (
		"The courier walks to the pier and then boards the ferry to the southern dock."
	)
	var strong_causal_tr: String = (
		"The courier sprints to the pier, BUT the drawbridge jams, THEREFORE she climbs the crane."
	)
	var rep_caus_bad: Dictionary = StructuralValidatorCls.validate_treatment(
		weak_causal_tr, [], "none", "en", {"craft_lens_id": "stone_parker_but_therefore"}
	)
	var rep_caus_ok: Dictionary = StructuralValidatorCls.validate_treatment(
		strong_causal_tr, [], "none", "en", {"craft_lens_id": "stone_parker_but_therefore"}
	)
	var p_caus: Dictionary = _find_issue(
		rep_caus_bad.get("issues"), "craft_lens_violation"
	).get("params", {}) as Dictionary
	check_fn.call(
		str(p_caus.get("reason", "")) == "causality"
		and not _has_issue_code(rep_caus_ok.get("issues"), "craft_lens_violation"),
		"stone_parker_but_therefore flags weak causality and accepts BUT/THEREFORE"
	)

	var flat_scene: String = (
		"INT. HALLWAY - DAY\n\nThe courier walks down the corridor and picks up the parcel.\n"
	)
	var conflict_scene: String = (
		"INT. HALLWAY - DAY\n\nThe courier reaches for the parcel, BUT a locked grate blocks her.\n"
	)
	var rep_obs_bad: Dictionary = StructuralValidatorCls.validate_fountain(
		flat_scene, {"craft_lens_id": "sorkin_intention_obstacle"}
	)
	var rep_obs_ok: Dictionary = StructuralValidatorCls.validate_fountain(
		conflict_scene, {"craft_lens_id": "shklovsky:obstacle_gag"}
	)
	var p_obs: Dictionary = _find_issue(
		rep_obs_bad.get("issues"), "craft_lens_violation"
	).get("params", {}) as Dictionary
	check_fn.call(
		str(p_obs.get("reason", "")) == "obstacle_conflict"
		and not _has_issue_code(rep_obs_ok.get("issues"), "craft_lens_violation"),
		"sorkin_intention_obstacle & shklovsky:obstacle_gag enforce obstacle/conflict friction"
	)

	var flat_ending: String = (
		"The crew finishes the patrol, everything works out, and they walk back to camp."
	)
	var hooked_ending: String = (
		"The patrol is ambushed at the sluice, BUT who triggered the distress signal?"
	)
	var rep_hook_bad: Dictionary = StructuralValidatorCls.validate_treatment(
		flat_ending, [], "none", "en", {"craft_lens_id": "stranger_things"}
	)
	var rep_hook_ok: Dictionary = StructuralValidatorCls.validate_treatment(
		hooked_ending, [], "none", "en", {"craft_lens_id": "thesis_on_story_notes"}
	)
	var p_hook: Dictionary = _find_issue(
		rep_hook_bad.get("issues"), "craft_lens_violation"
	).get("params", {}) as Dictionary
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	check_fn.call(
		str(p_hook.get("reason", "")) == "hooks_and_tension"
		and not _has_issue_code(rep_hook_ok.get("issues"), "craft_lens_violation")
		and elapsed_ms < 50.0,
		"stranger_things & thesis_on_story_notes check tension/hooks in %.2f ms (< 50 ms)"
		% elapsed_ms
	)

	var rep_pr_en: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"treatment", flat_ending, rep_hook_bad, {}, "en"
	)
	var rep_pr_ru: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"treatment", flat_ending, rep_hook_bad, {}, "ru"
	)
	var vis_pr_en: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"fountain", dlg_only_fountain, rep_vis_f, {}, "en"
	)
	var vis_pr_ru: Dictionary = RepairPromptBuilderCls.build_repair_prompt(
		"fountain", dlg_only_fountain, rep_vis_f, {}, "ru"
	)
	var u_hook_en: String = str(rep_pr_en.get("user", ""))
	var u_hook_ru: String = str(rep_pr_ru.get("user", ""))
	var u_vis_en: String = str(vis_pr_en.get("user", ""))
	var u_vis_ru: String = str(vis_pr_ru.get("user", ""))
	check_fn.call(
		u_hook_en.contains("forward-facing hook")
		and not u_hook_en.contains("abstraction/telling")
		and u_hook_ru.contains("крючком")
		and not u_hook_ru.contains("абстрактный пересказ")
		and u_vis_en.contains("visual-vs-dialogue")
		and u_vis_ru.contains("зримые физические действия"),
		"RepairPromptBuilder emits reason-specific EN and RU craft lens repair directives"
	)


## Returns the first issue dictionary matching `target_code`, or an empty dictionary.
static func _find_issue(issues_var: Variant, target_code: String) -> Dictionary:
	if not (issues_var is Array):
		return {}
	for item_var: Variant in (issues_var as Array):
		if item_var is Dictionary and str((item_var as Dictionary).get("code", "")) == target_code:
			return item_var as Dictionary
	return {}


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
	var kgb_br: Dictionary = stats.get("branching", {})
	check_fn.call(
		str(stats.get("framework_mix", "")) == "kgb"
		and int(stats.get("unique_beats_max", 0)) == 55
		and not bool(kgb_br.get("has_branching", true))
		and int(kgb_br.get("total_links", -1)) == 0,
		"Pure KGB linear project reports framework_mix='kgb', max=55, and no branching"
	)
	_test_multi_framework_and_branching_pacing(check_fn)


## Verifies Propp, Campbell, Custom, Mixed, and branching pacing stats + ProjectPacingBar UI.
static func _test_multi_framework_and_branching_pacing(check_fn: Callable) -> void:
	var propp_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_propp", "Propp Pacing", "Chapter 1", 3, 3, 4
	)
	var propp_ch: Dictionary = (propp_proj["chapters"] as Array)[0]
	(propp_ch["matrix"] as Dictionary)["deck_source"] = "propp"
	var p_cells: Dictionary = (propp_ch["matrix"] as Dictionary)["cells"]
	p_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [],
		"custom_title": "β Absentation",
		"framework_meta": {
			"framework_id": "propp", "stage_id": "propp_1", "propp_symbol": "β"
		}
	}
	p_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [],
		"custom_title": "A Villainy",
		"framework_meta": {
			"framework_id": "propp", "stage_id": "propp_8", "propp_symbol": "A"
		}
	}
	p_cells["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "0120", "beat_ids": [],
		"custom_title": "A Villainy",
		"framework_meta": {
			"framework_id": "propp", "stage_id": "propp_8", "propp_symbol": "A"
		}
	}
	p_cells["a1_r0_c0"] = {
		"beat_uid": "b_4", "seq_code": "0130", "beat_ids": [],
		"custom_title": "β Absentation",
		"framework_meta": {
			"framework_id": "propp", "stage_id": "propp_1", "propp_symbol": "β"
		}
	}
	p_cells["a1_r0_c1"] = {
		"beat_uid": "b_5", "seq_code": "0140", "beat_ids": [],
		"custom_title": "↑ Departure",
		"framework_meta": {
			"framework_id": "propp", "stage_id": "propp_11", "propp_symbol": "↑"
		}
	}
	var p_stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(propp_proj)
	var p_entries: Array = p_stats.get("frequency_entries", [])
	check_fn.call(
		int(p_stats.get("total_beats", 0)) == 5
		and int(p_stats.get("unique_beats_count", 0)) == 3
		and int(p_stats.get("unique_beats_max", 0)) == 31
		and str(p_stats.get("framework_mix", "")) == "propp"
		and p_entries.size() == 3
		and str((p_entries[0] as Dictionary).get("label", "")) == "β"
		and not str((p_entries[0] as Dictionary).get("tooltip", "")).is_empty(),
		"Propp project reports 5 beats, 3/31 unique, and 3 labeled frequency entries"
	)

	var camp_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_camp", "Campbell Pacing", "Chapter 1", 3, 3, 4
	)
	var camp_ch: Dictionary = (camp_proj["chapters"] as Array)[0]
	(camp_ch["matrix"] as Dictionary)["deck_source"] = "campbell"
	var c_cells: Dictionary = (camp_ch["matrix"] as Dictionary)["cells"]
	c_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [],
		"custom_title": "1. Ordinary World",
		"framework_meta": {"framework_id": "campbell", "stage_id": "campbell_1"}
	}
	c_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [],
		"custom_title": "2. Call to Adventure",
		"framework_meta": {"framework_id": "campbell", "stage_id": "campbell_2"}
	}
	var c_stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(camp_proj)
	check_fn.call(
		int(c_stats.get("total_beats", 0)) == 2
		and int(c_stats.get("unique_beats_count", 0)) == 2
		and int(c_stats.get("unique_beats_max", 0)) == 12
		and str(c_stats.get("framework_mix", "")) == "campbell",
		"Campbell project reports 2 beats, 2/12 unique, and framework_mix='campbell'"
	)

	var cust_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_cust", "Custom Pacing", "Chapter 1", 3, 3, 4
	)
	var cust_ch: Dictionary = (cust_proj["chapters"] as Array)[0]
	(cust_ch["matrix"] as Dictionary)["deck_source"] = "custom"
	var u_cells: Dictionary = (cust_ch["matrix"] as Dictionary)["cells"]
	u_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [], "custom_title": "Bridge Ambush"
	}
	u_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [], "custom_title": "  bridge ambush  "
	}
	u_cells["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "0120", "beat_ids": [], "custom_title": "Vault Escape"
	}
	var u_stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(cust_proj)
	check_fn.call(
		int(u_stats.get("total_beats", 0)) == 3
		and int(u_stats.get("unique_beats_count", 0)) == 2
		and int(u_stats.get("unique_beats_max", -1)) == 0
		and str(u_stats.get("framework_mix", "")) == "custom",
		"Custom project deduplicates normalized titles and omits fixed denominator (max=0)"
	)

	var mix_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_mix", "Mixed Pacing", "Chapter 1", 3, 3, 4
	)
	var mix_ch: Dictionary = (mix_proj["chapters"] as Array)[0]
	var m_cells: Dictionary = (mix_ch["matrix"] as Dictionary)["cells"]
	m_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [1], "custom_title": ""
	}
	m_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [],
		"custom_title": "A Villainy",
		"framework_meta": {
			"framework_id": "propp", "stage_id": "propp_8", "propp_symbol": "A"
		}
	}
	var m_stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(mix_proj)
	check_fn.call(
		int(m_stats.get("total_beats", 0)) == 2
		and int(m_stats.get("unique_beats_count", 0)) == 2
		and int(m_stats.get("unique_beats_max", -1)) == 0
		and str(m_stats.get("framework_mix", "")) == "mixed",
		"Mixed-deck project reports framework_mix='mixed' and no fixed denominator (max=0)"
	)

	var br_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_branch", "Branching Pacing", "Chapter 1", 3, 3, 4
	)
	var br_ch: Dictionary = (br_proj["chapters"] as Array)[0]
	var b_cells: Dictionary = (br_ch["matrix"] as Dictionary)["cells"]
	b_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "beat_ids": [1],
		"links": [
			{"target": "b_2", "label": "Left"},
			{"target": "b_3", "label": "Right"},
			{"target": "missing_999", "label": "Broken"}
		]
	}
	b_cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0110", "beat_ids": [4],
		"links": [{"target": "b_4", "label": "Continue"}]
	}
	b_cells["a1_r0_c0"] = {
		"beat_uid": "b_3", "seq_code": "0120", "beat_ids": [7], "links": []
	}
	b_cells["a1_r0_c1"] = {
		"beat_uid": "b_4", "seq_code": "0130", "beat_ids": [12],
		"links": [{"target": "b_2", "label": "Loop"}]
	}
	b_cells["a2_r0_c0"] = {
		"beat_uid": "b_5", "seq_code": "0140", "beat_ids": [15], "links": []
	}
	var br_stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(br_proj)
	var br: Dictionary = br_stats.get("branching", {})
	check_fn.call(
		bool(br.get("has_branching", false))
		and int(br.get("total_links", 0)) == 5
		and int(br.get("branching_beats_count", 0)) == 1
		and int(br.get("max_fan_out", 0)) == 3
		and int(br.get("dangling_links_count", 0)) == 1
		and int(br.get("unreachable_beats_count", 0)) == 1
		and int(br.get("dead_end_beats_count", 0)) == 0,
		"Branching health computes links, fan-out, dangling, bypassed unreachable, and fallthrough"
	)

	var partial_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_partial_br", "Partial Branching", "Chapter 1", 3, 3, 4
	)
	var partial_ch: Dictionary = (partial_proj["chapters"] as Array)[0]
	var part_cells: Dictionary = (partial_ch["matrix"] as Dictionary)["cells"]
	part_cells["a0_r0_c0"] = {
		"beat_uid": "p_1", "seq_code": "0100", "beat_ids": [1],
		"links": [
			{"target": "p_2", "label": "Path A"},
			{"target": "p_3", "label": "Path B"}
		]
	}
	part_cells["a0_r0_c1"] = {"beat_uid": "p_2", "seq_code": "0110", "beat_ids": [2], "links": []}
	part_cells["a0_r0_c2"] = {"beat_uid": "p_3", "seq_code": "0120", "beat_ids": [3], "links": []}
	part_cells["a1_r0_c0"] = {"beat_uid": "p_4", "seq_code": "0130", "beat_ids": [4], "links": []}
	part_cells["a1_r0_c1"] = {"beat_uid": "p_5", "seq_code": "0140", "beat_ids": [5], "links": []}
	var part_br: Dictionary = (
		ProjectSchemaCls.compute_project_pacing_stats(partial_proj).get("branching", {})
	)
	check_fn.call(
		bool(part_br.get("has_branching", false))
		and int(part_br.get("total_links", 0)) == 2
		and int(part_br.get("branching_beats_count", 0)) == 1
		and int(part_br.get("max_fan_out", 0)) == 2
		and int(part_br.get("dangling_links_count", -1)) == 0
		and int(part_br.get("unreachable_beats_count", -1)) == 0
		and int(part_br.get("dead_end_beats_count", -1)) == 0,
		"Partially branched 5-beat linear chapter reports 0 unreachable and 0 dead ends"
	)

	var dead_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_broken_dead", "Broken Link Dead End", "Chapter 1", 3, 3, 4
	)
	var dead_ch: Dictionary = (dead_proj["chapters"] as Array)[0]
	var dead_cells: Dictionary = (dead_ch["matrix"] as Dictionary)["cells"]
	dead_cells["a0_r0_c0"] = {
		"beat_uid": "d_1", "seq_code": "0100", "beat_ids": [1],
		"links": [{"target": "missing_beat_xyz", "label": "Broken"}]
	}
	dead_cells["a0_r0_c1"] = {"beat_uid": "d_2", "seq_code": "0110", "beat_ids": [2], "links": []}
	var dead_br: Dictionary = (
		ProjectSchemaCls.compute_project_pacing_stats(dead_proj).get("branching", {})
	)
	check_fn.call(
		int(dead_br.get("dangling_links_count", 0)) == 1
		and int(dead_br.get("dead_end_beats_count", 0)) == 1
		and int(dead_br.get("unreachable_beats_count", 0)) == 1,
		"Non-final beat with only a broken explicit link reports 1 dangling and 1 dead end"
	)

	var jump_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"pacing_jump_bypass", "Jump Bypass", "Chapter 1", 3, 3, 4
	)
	var jump_ch: Dictionary = (jump_proj["chapters"] as Array)[0]
	var jump_cells: Dictionary = (jump_ch["matrix"] as Dictionary)["cells"]
	jump_cells["a0_r0_c0"] = {
		"beat_uid": "j_1", "seq_code": "0100", "beat_ids": [1],
		"links": [{"target": "j_3", "label": "Skip"}]
	}
	jump_cells["a0_r0_c1"] = {"beat_uid": "j_2", "seq_code": "0110", "beat_ids": [2], "links": []}
	jump_cells["a0_r0_c2"] = {"beat_uid": "j_3", "seq_code": "0120", "beat_ids": [3], "links": []}
	jump_cells["a1_r0_c0"] = {"beat_uid": "j_4", "seq_code": "0130", "beat_ids": [4], "links": []}
	var jump_br: Dictionary = (
		ProjectSchemaCls.compute_project_pacing_stats(jump_proj).get("branching", {})
	)
	check_fn.call(
		int(jump_br.get("unreachable_beats_count", 0)) == 1
		and int(jump_br.get("dead_end_beats_count", -1)) == 0,
		"Explicit jump over a later beat still reports bypassed beat as unreachable"
	)

	var expected_denoms: Dictionary = {
		"campbell": 12,
		"propp": 31,
		"harmon": 8,
		"borges": 4,
		"booker": 7,
		"vonnegut": 8,
		"polti": 36,
		"aristotle": 6,
		"save_the_cat": 15,
		"act_structures": 3
	}
	var all_fw_denoms_ok: bool = true
	var fw_projects: Dictionary = {}
	for fw_id_var: Variant in expected_denoms.keys():
		var fw_id: String = str(fw_id_var)
		var exp_max: int = int(expected_denoms[fw_id])
		var fw_proj: Dictionary = ProjectSchemaCls.create_game_project(
			"pacing_fw_%s" % fw_id, "Framework %s" % fw_id, "Chapter 1", 3, 3, 4
		)
		var fw_ch: Dictionary = (fw_proj["chapters"] as Array)[0]
		(fw_ch["matrix"] as Dictionary)["deck_source"] = fw_id
		var fw_cells: Dictionary = (fw_ch["matrix"] as Dictionary)["cells"]
		fw_cells["a0_r0_c0"] = {
			"beat_uid": "fw_1", "seq_code": "0100", "beat_ids": [],
			"custom_title": "Stage 1",
			"framework_meta": {"framework_id": fw_id, "stage_id": "%s_1" % fw_id}
		}
		var fw_stats: Dictionary = ProjectSchemaCls.compute_project_pacing_stats(fw_proj)
		if (
			str(fw_stats.get("framework_mix", "")) != fw_id
			or int(fw_stats.get("unique_beats_max", -1)) != exp_max
		):
			all_fw_denoms_ok = false
		fw_projects[fw_id] = fw_proj
	check_fn.call(
		all_fw_denoms_ok,
		"All 10 frameworks resolve expected non-zero unique_beats_max denominators"
	)

	var loc_ok: bool = true
	for lk: String in [
		"pacing_unique_beats_ratio_fmt", "pacing_unique_beats_plain_fmt",
		"pacing_deck_kgb", "pacing_deck_propp", "pacing_deck_campbell",
		"pacing_deck_harmon", "pacing_deck_borges", "pacing_deck_booker",
		"pacing_deck_vonnegut", "pacing_deck_polti", "pacing_deck_aristotle",
		"pacing_deck_save_the_cat", "pacing_deck_act_structures",
		"pacing_deck_custom", "pacing_deck_mixed", "pacing_branching_title",
		"pacing_branch_links_fmt", "pacing_branch_beats_fmt",
		"pacing_branch_max_fanout_fmt", "pacing_branch_dangling_fmt",
		"pacing_branch_unreachable_fmt", "pacing_branch_dead_ends_fmt"
	]:
		var entry: Dictionary = LocV2Cls.STRINGS_V2.get(lk, {})
		var en_s: String = str(entry.get("en", ""))
		var ru_s: String = str(entry.get("ru", ""))
		if en_s.is_empty() or ru_s.is_empty() or en_s == ru_s:
			loc_ok = false
	check_fn.call(loc_ok, "LocV2 has distinct EN and RU strings for all pacing & branching keys")

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		_test_pacing_bar_ui_states(
			(main_loop as SceneTree).root,
			propp_proj, camp_proj, cust_proj, br_proj, partial_proj,
			fw_projects, expected_denoms, check_fn
		)


## Verifies ProjectPacingBar rendering across all frameworks, partial branching, and EN/RU toggle.
static func _test_pacing_bar_ui_states(
	root: Node,
	propp_proj: Dictionary,
	camp_proj: Dictionary,
	cust_proj: Dictionary,
	br_proj: Dictionary,
	partial_proj: Dictionary,
	fw_projects: Dictionary,
	expected_denoms: Dictionary,
	check_fn: Callable
) -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	if ds != null:
		ds.set(&"language", "en")
	var pacing_bar_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/project_pacing_bar.gd") as GDScript
	)
	var bar: PanelContainer = pacing_bar_cls.new()
	root.add_child(bar)

	bar.call(&"refresh_from_project", propp_proj)
	var total_lbl: Label = bar.get(&"_total_lbl") as Label
	var unique_lbl: Label = bar.get(&"_unique_lbl") as Label
	var hist_row: HBoxContainer = bar.get(&"_histogram_row") as HBoxContainer
	var br_row: HFlowContainer = bar.get(&"_branching_row") as HFlowContainer
	check_fn.call(
		total_lbl.text == "Beats: 5"
		and unique_lbl.text == "Unique: 3 / 31"
		and not br_row.visible,
		"ProjectPacingBar renders Propp 'Beats: 5', 'Unique: 3 / 31', and hides branching row"
	)

	bar.call(&"refresh_from_project", camp_proj)
	check_fn.call(
		unique_lbl.text == "Unique: 2 / 12",
		"ProjectPacingBar renders Campbell 'Unique: 2 / 12'"
	)

	bar.call(&"refresh_from_project", cust_proj)
	check_fn.call(
		unique_lbl.text == "Unique: 2" and not unique_lbl.text.contains("/ 55"),
		"ProjectPacingBar renders Custom 'Unique: 2' without / 55 denominator"
	)

	var fw_ui_ok: bool = true
	for fw_id_var: Variant in expected_denoms.keys():
		var fw_id: String = str(fw_id_var)
		var exp_max: int = int(expected_denoms[fw_id])
		var loc_key: String = "pacing_deck_%s" % fw_id
		var loc_entry: Dictionary = LocV2Cls.STRINGS_V2.get(loc_key, {})
		if ds != null:
			ds.set(&"language", "en")
		bar.call(&"refresh_from_project", fw_projects[fw_id] as Dictionary)
		if (
			unique_lbl.text != "Unique: 1 / %d" % exp_max
			or unique_lbl.tooltip_text != str(loc_entry.get("en", ""))
		):
			fw_ui_ok = false
		if ds != null:
			ds.set(&"language", "ru")
			bar.call(&"apply_localization")
			if (
				unique_lbl.text != "Уникальных: 1 / %d" % exp_max
				or unique_lbl.tooltip_text != str(loc_entry.get("ru", ""))
			):
				fw_ui_ok = false
	if ds != null:
		ds.set(&"language", "en")
	check_fn.call(
		fw_ui_ok,
		"ProjectPacingBar renders non-zero ratios and EN/RU deck tooltips for all 10 frameworks"
	)

	bar.call(&"refresh_from_project", partial_proj)
	var muted_color: Color = Color(0.61, 0.64, 0.69, 1.0)
	var part_badges: Array[Label] = []
	for br_child: Node in br_row.get_children():
		if not br_child.is_queued_for_deletion() and br_child is Label:
			part_badges.append(br_child as Label)
	check_fn.call(
		br_row.visible
		and part_badges.size() == 7
		and part_badges[5].text == "Unreachable: 0"
		and part_badges[5].get_theme_color(&"font_color").is_equal_approx(muted_color)
		and part_badges[6].text == "Dead ends: 0"
		and part_badges[6].get_theme_color(&"font_color").is_equal_approx(muted_color),
		"ProjectPacingBar shows muted 0 unreachable and 0 dead ends for partial linear branching"
	)

	bar.call(&"refresh_from_project", br_proj)
	var live_badges: int = 0
	for br_child: Node in br_row.get_children():
		if not br_child.is_queued_for_deletion():
			live_badges += 1
	check_fn.call(
		br_row.visible and live_badges == 7,
		"ProjectPacingBar shows branching health row with 7 badges when links exist"
	)

	bar.call(&"_on_toggle_pressed")
	check_fn.call(
		not hist_row.visible and not br_row.visible,
		"ProjectPacingBar toggle collapses both histogram and branching rows"
	)
	bar.call(&"_on_toggle_pressed")
	check_fn.call(
		hist_row.visible and br_row.visible,
		"ProjectPacingBar toggle expands both histogram and branching rows"
	)

	if ds != null:
		ds.set(&"language", "ru")
	bar.call(&"apply_localization")
	check_fn.call(
		total_lbl.text.begins_with("Битов:") and unique_lbl.text.begins_with("Уникальных:"),
		"ProjectPacingBar apply_localization re-renders RU labels without recomputing stats"
	)

	if ds != null:
		ds.set(&"language", prev_lang)
	root.remove_child(bar)
	bar.free()
