## Bounded single-pass AI repair prompt builder for StructuralDiagnosticsPanel issues.
extends RefCounted

## Validator preload for stripping `<think>` blocks before embedding drafts in repair prompts.
const StructuralValidatorCls = preload("res://scripts/data/structural_validator.gd")

## Character budgets protecting local Ollama models with smaller context windows.
const MAX_DRAFT_CHARS: int = 4800
const MAX_CONSTRAINTS_CHARS: int = 1600
const MAX_ISSUES_COUNT: int = 10
const MAX_USER_CHARS: int = 7200


## Builds a bounded `{"system", "user"}` repair prompt targeting ONLY failed diagnostic issues.
static func build_repair_prompt(
	mode: String,
	current_draft: String,
	report: Dictionary,
	context: Dictionary = {},
	lang: String = "en"
) -> Dictionary:
	var is_fountain: bool = (mode == "fountain")
	var is_ru: bool = (lang == "ru")
	var target_lang: String = "Russian" if is_ru else "English"
	var clean_draft: String = StructuralValidatorCls.strip_think_blocks(current_draft).strip_edges()

	var sys_lines: Array[String] = []
	if is_fountain:
		sys_lines.append(
			"You are a precision Fountain screenplay editor working in %s." % target_lang
		)
		sys_lines.append(
			"TASK: Perform ONE targeted revision of the Fountain scene below to fix ONLY "
			+ "the reported diagnostic issues. Preserve all unaffected dialogue, staging, "
			+ "tone, and structure. Output ONLY clean Fountain text with NO markdown code "
			+ "fences and NO commentary."
		)
	else:
		sys_lines.append(
			"You are a precision game narrative editor working in %s." % target_lang
		)
		sys_lines.append(
			"TASK: Perform ONE targeted revision of the chapter treatment below to fix ONLY "
			+ "the reported diagnostic issues. Preserve all unaffected beats, voice, and "
			+ "structure. Output ONLY the revised treatment with NO commentary."
		)

	var issues: Array[Dictionary] = _collect_actionable_issues(report)
	var issue_lines: Array[String] = []
	var constraint_lines: Array[String] = []
	var seen_codes: Dictionary = {}

	for issue: Dictionary in issues:
		if issue_lines.size() >= MAX_ISSUES_COUNT:
			break
		var code: String = str(issue.get("code", "")).strip_edges()
		var sev: String = str(issue.get("severity", "warning")).to_upper()
		var params_var: Variant = issue.get("params")
		var p: Dictionary = params_var if params_var is Dictionary else {}
		issue_lines.append("- [%s] %s" % [sev, _describe_issue(code, p)])
		if not seen_codes.has(code):
			seen_codes[code] = true
			var c_line: String = _constraint_for_issue(code, p, context, is_ru)
			if not c_line.is_empty():
				constraint_lines.append("- " + c_line)

	var user_lines: Array[String] = []
	user_lines.append("FAILED DIAGNOSTIC ISSUES TO FIX:")
	if issue_lines.is_empty():
		user_lines.append("- Polish formatting and clarity without altering core content.")
	else:
		user_lines.append_array(issue_lines)

	if not constraint_lines.is_empty():
		user_lines.append("")
		user_lines.append("VIOLATED CONSTRAINTS:")
		var c_block: String = _cap_text("\n".join(constraint_lines), MAX_CONSTRAINTS_CHARS)
		user_lines.append(c_block)

	user_lines.append("")
	user_lines.append("CURRENT DRAFT TO REPAIR:")
	user_lines.append(_cap_text(clean_draft, MAX_DRAFT_CHARS))
	user_lines.append("")
	user_lines.append(
		"OUTPUT: Return ONLY the revised %s fixing the issues above."
		% ("Fountain scene" if is_fountain else "chapter treatment")
	)

	return {
		"system": "\n\n".join(sys_lines),
		"user": _cap_text("\n".join(user_lines), MAX_USER_CHARS)
	}


## Extracts error, warning, and missing_framework_terms issues from `report`.
static func _collect_actionable_issues(report: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var issues_var: Variant = report.get("issues")
	if not (issues_var is Array):
		return out
	for item_var: Variant in (issues_var as Array):
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var sev: String = str(d.get("severity", ""))
		var code: String = str(d.get("code", ""))
		if sev == "error" or sev == "warning" or code == "missing_framework_terms":
			out.append(d)
	return out


## Formats a concise machine-clear English description of a diagnostic issue for the LLM.
static func _describe_issue(code: String, p: Dictionary) -> String:
	var out: String = code
	match code:
		"missing_beats":
			out = "Missing planned KGB beat references: %s" % _join_ints(p.get("ids"), "#")
		"missing_cards":
			out = "Missing planned deck cards: %s" % _join_strs(p.get("labels"))
		"low_causality":
			out = "Weak IF -> BUT -> THEREFORE causality (BUT: %d, THEREFORE: %d)." % [
				int(p.get("but_count", 0)), int(p.get("therefore_count", 0))
			]
		"and_then_connector":
			out = "Contains %d weak 'and then' connector(s)." % int(p.get("count", 0))
		"cliches_found":
			out = "Contains anti-slop clichés: %s" % _join_strs(p.get("matches"))
		"missing_framework_terms":
			out = "Missing %s framework terms: %s" % [
				str(p.get("framework_id", "")), _join_strs(p.get("terms"))
			]
		"missing_propp_moves":
			out = "Missing Propp formula functions: %s" % _join_strs(p.get("missing"))
		"missing_propp_archetypes":
			out = "Unmentioned bound Propp archetypes: %s" % _join_strs(p.get("missing"))
		"craft_lens_violation":
			out = "Craft lens (%s) abstraction/telling phrases: %s" % [
				str(p.get("lens_id", "")), _join_strs(p.get("matches"))
			]
		"missing_tagged_entities":
			out = "Missing tagged Game Bible entities: %s" % _join_strs(p.get("names"))
		"unregistered_character_cues":
			out = "Strict lore violation — unregistered character cues: %s" % _join_strs(
				p.get("speakers")
			)
		"unaddressed_branches":
			out = "Unaddressed outgoing branch choice labels: %s" % _join_strs(p.get("labels"))
		"markdown_code_fences":
			out = "Remove all markdown ``` code fences."
		"missing_scene_heading":
			out = "Missing valid Fountain INT./EXT. scene heading."
		"unclosed_parenthetical":
			out = "Close unclosed Fountain parenthetical(s) on line(s): %s" % _join_ints(
				p.get("lines"), ""
			)
	return out


## Returns the minimal targeted constraint rule corresponding to a violated issue `code`.
static func _constraint_for_issue(
	code: String,
	p: Dictionary,
	context: Dictionary,
	is_ru: bool
) -> String:
	var out: String = ""
	match code:
		"missing_beats":
			out = "Explicitly weave in and reference every missing KGB beat (%s)." % _join_ints(
				p.get("ids"), "#"
			)
		"missing_cards":
			out = "Cover every missing planned card label (%s)." % _join_strs(p.get("labels"))
		"low_causality", "and_then_connector":
			out = (
				"Замени слабые связки «а потом» на явные переходы НО и ПОЭТОМУ."
				if is_ru else
				"Replace 'and then' links with explicit BUT and THEREFORE causal transitions."
			)
		"cliches_found":
			out = "Replace every flagged cliché (%s) with concrete observable staging." % _join_strs(
				p.get("matches")
			)
		"missing_framework_terms":
			out = "Ground the narrative in %s structure (%s)." % [
				str(p.get("framework_id", "")), _join_strs(p.get("terms"))
			]
		"missing_propp_moves":
			out = "Honor the active Propp formula functions: %s." % _join_strs(p.get("missing"))
		"missing_propp_archetypes":
			out = "Use the bound Propp character archetypes: %s." % _join_strs(p.get("missing"))
		"craft_lens_violation":
			out = (
				"Apply craft lens (%s): replace abstract telling (%s) with concrete physical "
				+ "actions, sensory details, and playable interactions."
			) % [str(p.get("lens_id", "")), _join_strs(p.get("matches"))]
		"missing_tagged_entities":
			out = "Include all tagged entities in this scene/chapter: %s." % _join_strs(
				p.get("names")
			)
		"unregistered_character_cues":
			out = "STRICT USER LORE: Use ONLY registered characters (%s). Remove/rename: %s." % [
				_format_allowed_characters(context), _join_strs(p.get("speakers"))
			]
		"unaddressed_branches":
			var b_labels: String = _join_strs(p.get("labels"))
			out = (
				"Явно подведи сцену к каждому из пропущенных выборов ветвления (%s)." % b_labels
				if is_ru else
				"Explicitly set up every missing outgoing branch choice (%s)." % b_labels
			)
		"markdown_code_fences", "missing_scene_heading", "unclosed_parenthetical":
			out = "Use strict Fountain syntax: INT./EXT. heading, closed (parentheticals), no ```."
	return out


## Lists allowed registered character names from `context` for strict-lore repair guidance.
static func _format_allowed_characters(context: Dictionary) -> String:
	var names: Array[String] = []
	var ents_var: Variant = context.get("entities")
	if ents_var is Array:
		for item_var: Variant in (ents_var as Array):
			if item_var is Dictionary:
				var ent: Dictionary = item_var
				if str(ent.get("type", "")).to_lower() == "character":
					var dn: String = str(ent.get("display_name", "")).strip_edges()
					if not dn.is_empty() and not names.has(dn):
						names.append(dn)
	return ", ".join(names) if not names.is_empty() else "registered Game Bible characters"


## Joins an array of integers with an optional prefix.
static func _join_ints(arr_var: Variant, prefix: String) -> String:
	if not (arr_var is Array):
		return ""
	var parts: Array[String] = []
	for v: Variant in (arr_var as Array):
		parts.append("%s%d" % [prefix, int(v)])
	return ", ".join(parts)


## Joins an array of strings with comma separators.
static func _join_strs(arr_var: Variant) -> String:
	if not (arr_var is Array):
		return ""
	var parts: Array[String] = []
	for v: Variant in (arr_var as Array):
		var s: String = str(v).strip_edges()
		if not s.is_empty():
			parts.append(s)
	return ", ".join(parts)


## Caps text cleanly to `max_chars` to stay within local model context limits.
static func _cap_text(text: String, max_chars: int) -> String:
	var clean: String = text.strip_edges()
	if max_chars <= 0 or clean.length() <= max_chars:
		return clean
	var sliced: String = clean.substr(0, maxi(1, max_chars - 3)).strip_edges()
	var cut: int = sliced.rfind(" ")
	if cut > max_chars / 2:
		sliced = sliced.substr(0, cut)
	return sliced + "..."
