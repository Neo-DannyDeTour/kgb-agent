extends RefCounted
## Smoke checks for PR #34 StructuralValidator and ProjectPacingBar.

const LocV2Cls = preload("res://scripts/ui/loc_v2.gd")

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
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

	_test_validator_scaling_and_edge_cases(check_fn)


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
