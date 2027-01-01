## Single-pass AI repair prompt builder for StructuralDiagnosticsPanel issues.
extends RefCounted

## Validator preload for stripping `<think>` blocks before embedding drafts in repair prompts.
const StructuralValidatorCls = preload("res://scripts/data/structural_validator.gd")

## Diagnostic metadata budgets keeping issue/constraint sections compact without truncating drafts.
const MAX_CONSTRAINTS_CHARS: int = 1600
const MAX_ISSUES_COUNT: int = 10

## Provider-aware preflight draft character limits for single-pass repair.
const CLOUD_REPAIR_MAX_DRAFT_CHARS: int = 120000
const CUSTOM_REPAIR_MAX_DRAFT_CHARS: int = 64000
const OLLAMA_PROMPT_OVERHEAD_TOKENS: int = 1024
const OLLAMA_MIN_USABLE_TOKENS: int = 512
const OLLAMA_MIN_REPAIR_DRAFT_CHARS: int = 1500


## Computes the safe single-pass repair draft character limit for `provider` and `ollama_ctx`.
static func get_safe_draft_char_limit(provider: String, ollama_ctx: int) -> int:
	var limit: int = CLOUD_REPAIR_MAX_DRAFT_CHARS
	match provider:
		"gemini", "claude", "openai", "offline":
			limit = CLOUD_REPAIR_MAX_DRAFT_CHARS
		"custom":
			limit = CUSTOM_REPAIR_MAX_DRAFT_CHARS
		_:
			var usable_tokens: int = maxi(
				OLLAMA_MIN_USABLE_TOKENS, ollama_ctx - OLLAMA_PROMPT_OVERHEAD_TOKENS
			)
			limit = maxi(OLLAMA_MIN_REPAIR_DRAFT_CHARS, int(float(usable_tokens) * 1.5))
	return limit


## Builds a `{"system", "user"}` repair prompt targeting ONLY failed diagnostic issues.
static func build_repair_prompt(
	mode: String,
	current_draft: String,
	report: Dictionary,
	context: Dictionary = {},
	lang: String = "en"
) -> Dictionary:
	var is_fountain: bool = (mode == "fountain")
	var is_ru: bool = (lang == "ru")
	var clean_draft: String = StructuralValidatorCls.strip_think_blocks(current_draft).strip_edges()

	var sys_lines: Array[String] = _build_system_lines(is_fountain, is_ru)
	var issues: Array[Dictionary] = _collect_actionable_issues(report)
	var issue_lines: Array[String] = []
	var constraint_lines: Array[String] = []
	var seen_codes: Dictionary = {}

	for issue: Dictionary in issues:
		if issue_lines.size() >= MAX_ISSUES_COUNT:
			break
		var code: String = str(issue.get("code", "")).strip_edges()
		var sev: String = _format_severity(str(issue.get("severity", "warning")), is_ru)
		var params_var: Variant = issue.get("params")
		var p: Dictionary = params_var if params_var is Dictionary else {}
		issue_lines.append("- [%s] %s" % [sev, _describe_issue(code, p, is_ru)])
		if not seen_codes.has(code):
			seen_codes[code] = true
			var c_line: String = _constraint_for_issue(code, p, context, is_ru)
			if not c_line.is_empty():
				constraint_lines.append("- " + c_line)

	var user_lines: Array[String] = []
	user_lines.append(
		"ВЫЯВЛЕННЫЕ ДИАГНОСТИЧЕСКИЕ ЗАМЕЧАНИЯ ДЛЯ ИСПРАВЛЕНИЯ:" if is_ru
		else "FAILED DIAGNOSTIC ISSUES TO FIX:"
	)
	if issue_lines.is_empty():
		user_lines.append(
			"- Улучши форматирование и ясность без изменения основного содержания." if is_ru
			else "- Polish formatting and clarity without altering core content."
		)
	else:
		user_lines.append_array(issue_lines)

	if not constraint_lines.is_empty():
		user_lines.append("")
		user_lines.append("НАРУШЕННЫЕ ОГРАНИЧЕНИЯ:" if is_ru else "VIOLATED CONSTRAINTS:")
		var c_block: String = _cap_text("\n".join(constraint_lines), MAX_CONSTRAINTS_CHARS)
		user_lines.append(c_block)

	user_lines.append("")
	user_lines.append("ТЕКУЩИЙ ЧЕРНОВИК ДЛЯ ИСПРАВЛЕНИЯ:" if is_ru else "CURRENT DRAFT TO REPAIR:")
	user_lines.append(clean_draft)
	user_lines.append("")
	if is_ru:
		user_lines.append(
			"ВЫВОД: Верни ТОЛЬКО исправленный %s с учётом всех замечаний выше."
			% ("сценарий Fountain" if is_fountain else "тритмент главы")
		)
	else:
		user_lines.append(
			"OUTPUT: Return ONLY the revised %s fixing the issues above."
			% ("Fountain scene" if is_fountain else "chapter treatment")
		)

	return {
		"system": "\n\n".join(sys_lines),
		"user": "\n".join(user_lines)
	}


## Builds localized system prompt lines for Fountain or treatment repair mode.
static func _build_system_lines(is_fountain: bool, is_ru: bool) -> Array[String]:
	var sys_lines: Array[String] = []
	if is_fountain:
		if is_ru:
			sys_lines.append(
				"Ты — точный редактор сценариев в формате Fountain, работающий на русском языке."
			)
			sys_lines.append(
				"ЗАДАЧА: Выполни ОДНУ точечную правку сцены Fountain ниже, исправив ТОЛЬКО "
				+ "указанные диагностические замечания. Сохрани все незатронутые диалоги, "
				+ "мизансцены, тон и структуру. Выведи ТОЛЬКО чистый текст Fountain БЕЗ "
				+ "markdown-ограждений ``` и БЕЗ комментариев."
			)
		else:
			sys_lines.append("You are a precision Fountain screenplay editor working in English.")
			sys_lines.append(
				"TASK: Perform ONE targeted revision of the Fountain scene below to fix ONLY "
				+ "the reported diagnostic issues. Preserve all unaffected dialogue, staging, "
				+ "tone, and structure. Output ONLY clean Fountain text with NO markdown code "
				+ "fences and NO commentary."
			)
	elif is_ru:
		sys_lines.append("Ты — точный редактор игрового нарратива, работающий на русском языке.")
		sys_lines.append(
			"ЗАДАЧА: Выполни ОДНУ точечную правку тритмента главы ниже, исправив ТОЛЬКО "
			+ "указанные диагностические замечания. Сохрани все незатронутые биты, стиль и "
			+ "структуру. Выведи ТОЛЬКО исправленный тритмент БЕЗ комментариев."
		)
	else:
		sys_lines.append("You are a precision game narrative editor working in English.")
		sys_lines.append(
			"TASK: Perform ONE targeted revision of the chapter treatment below to fix ONLY "
			+ "the reported diagnostic issues. Preserve all unaffected beats, voice, and "
			+ "structure. Output ONLY the revised treatment with NO commentary."
		)
	return sys_lines


## Formats an issue severity tag in English or Russian.
static func _format_severity(severity: String, is_ru: bool) -> String:
	var upper: String = severity.to_upper()
	if not is_ru:
		return upper
	var out: String = upper
	match severity.to_lower():
		"error":
			out = "ОШИБКА"
		"warning":
			out = "ПРЕДУПР."
		"info":
			out = "ИНФО"
	return out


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


## Formats a concise machine-clear description of a diagnostic issue in English or Russian.
static func _describe_issue(code: String, p: Dictionary, is_ru: bool = false) -> String:
	var out: String = code
	match code:
		"missing_beats":
			var ids: String = _join_ints(p.get("ids"), "#")
			out = (
				"Пропущены ссылки на запланированные KGB-биты: %s" % ids if is_ru
				else "Missing planned KGB beat references: %s" % ids
			)
		"missing_cards":
			var cards: String = _join_strs(p.get("labels"))
			out = (
				"Не упомянуты запланированные карточки колоды: %s" % cards if is_ru
				else "Missing planned deck cards: %s" % cards
			)
		"low_causality":
			var b_cnt: int = int(p.get("but_count", 0))
			var t_cnt: int = int(p.get("therefore_count", 0))
			out = (
				"Слабая причинность ЕСЛИ -> НО -> ПОЭТОМУ (НО: %d, ПОЭТОМУ: %d)." % [b_cnt, t_cnt]
				if is_ru else
				"Weak IF -> BUT -> THEREFORE causality (BUT: %d, THEREFORE: %d)." % [b_cnt, t_cnt]
			)
		"and_then_connector":
			var at_cnt: int = int(p.get("count", 0))
			out = (
				"Найдено %d слабых связок «а потом»." % at_cnt if is_ru
				else "Contains %d weak 'and then' connector(s)." % at_cnt
			)
		"cliches_found":
			var cliches: String = _join_strs(p.get("matches"))
			out = (
				"Обнаружены клише (анти-слоп): %s" % cliches if is_ru
				else "Contains anti-slop clichés: %s" % cliches
			)
		"missing_framework_terms":
			var fw_id: String = str(p.get("framework_id", ""))
			var fw_terms: String = _join_strs(p.get("terms"))
			out = (
				"Пропущены термины структуры %s: %s" % [fw_id, fw_terms] if is_ru
				else "Missing %s framework terms: %s" % [fw_id, fw_terms]
			)
		"missing_propp_moves":
			var moves: String = _join_strs(p.get("missing"))
			out = (
				"Пропущены функции формулы Проппа: %s" % moves if is_ru
				else "Missing Propp formula functions: %s" % moves
			)
		"missing_propp_archetypes":
			var archs: String = _join_strs(p.get("missing"))
			out = (
				"Не упомянуты привязанные архетипы Проппа: %s" % archs if is_ru
				else "Unmentioned bound Propp archetypes: %s" % archs
			)
		"craft_lens_violation":
			out = _describe_craft_lens_issue(p, is_ru)
		"missing_tagged_entities":
			var ent_names: String = _join_strs(p.get("names"))
			out = (
				"Пропущены отмеченные сущности Библии игры: %s" % ent_names if is_ru
				else "Missing tagged Game Bible entities: %s" % ent_names
			)
		"unregistered_character_cues":
			var speakers: String = _join_strs(p.get("speakers"))
			out = (
				"Нарушение строгого лора — незарегистрированные реплики персонажей: %s" % speakers
				if is_ru else
				"Strict lore violation — unregistered character cues: %s" % speakers
			)
		"unaddressed_branches":
			var b_labels: String = _join_strs(p.get("labels"))
			out = (
				"Неотработанные метки исходящих выборов ветвления: %s" % b_labels if is_ru
				else "Unaddressed outgoing branch choice labels: %s" % b_labels
			)
		"markdown_code_fences":
			out = (
				"Удали все markdown-ограждения ```." if is_ru
				else "Remove all markdown ``` code fences."
			)
		"missing_scene_heading":
			out = (
				"Отсутствует корректный заголовок сцены Fountain (INT./EXT.)." if is_ru
				else "Missing valid Fountain INT./EXT. scene heading."
			)
		"unclosed_parenthetical":
			var p_lines: String = _join_ints(p.get("lines"), "")
			out = (
				"Закрой незакрытые ремарки Fountain в строках: %s" % p_lines if is_ru
				else "Close unclosed Fountain parenthetical(s) on line(s): %s" % p_lines
			)
		"leaked_think_blocks":
			var t_blocks: int = int(p.get("count", 1))
			out = (
				"Обнаружено фрагментов размышлений <think>: %d." % t_blocks if is_ru
				else "Contains %d leaked <think> reasoning block(s)." % t_blocks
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
			var ids: String = _join_ints(p.get("ids"), "#")
			out = (
				"Явно вплети и укажи каждый пропущенный KGB-бит (%s)." % ids if is_ru
				else "Explicitly weave in and reference every missing KGB beat (%s)." % ids
			)
		"missing_cards":
			var cards: String = _join_strs(p.get("labels"))
			out = (
				"Отрази каждую пропущенную запланированную карточку (%s)." % cards if is_ru
				else "Cover every missing planned card label (%s)." % cards
			)
		"low_causality", "and_then_connector":
			out = (
				"Замени слабые связки «а потом» на явные переходы НО и ПОЭТОМУ."
				if is_ru else
				"Replace 'and then' links with explicit BUT and THEREFORE causal transitions."
			)
		"cliches_found":
			var cliches: String = _join_strs(p.get("matches"))
			out = (
				"Замени каждое отмеченное клише (%s) на конкретную наблюдаемую сцену и действие."
				% cliches if is_ru else
				"Replace every flagged cliché (%s) with concrete observable staging." % cliches
			)
		"missing_framework_terms":
			var fw_id: String = str(p.get("framework_id", ""))
			var fw_terms: String = _join_strs(p.get("terms"))
			out = (
				"Опирайся в повествовании на структуру %s (%s)." % [fw_id, fw_terms] if is_ru
				else "Ground the narrative in %s structure (%s)." % [fw_id, fw_terms]
			)
		"missing_propp_moves":
			var moves: String = _join_strs(p.get("missing"))
			out = (
				"Отрази активные функции формулы Проппа: %s." % moves if is_ru
				else "Honor the active Propp formula functions: %s." % moves
			)
		"missing_propp_archetypes":
			var archs: String = _join_strs(p.get("missing"))
			out = (
				"Задействуй привязанные архетипы персонажей Проппа: %s." % archs if is_ru
				else "Use the bound Propp character archetypes: %s." % archs
			)
		"craft_lens_violation":
			out = _constraint_for_craft_lens(p, is_ru)
		"missing_tagged_entities":
			var ent_names: String = _join_strs(p.get("names"))
			out = (
				"Включи все отмеченные сущности в эту сцену/главу: %s." % ent_names if is_ru
				else "Include all tagged entities in this scene/chapter: %s." % ent_names
			)
		"unregistered_character_cues":
			var allowed: String = _format_allowed_characters(context, is_ru)
			var speakers: String = _join_strs(p.get("speakers"))
			out = (
				"СТРОГИЙ ЛОР: Используй ТОЛЬКО зарегистрированных персонажей (%s). "
				+ "Удали/переименуй: %s."
			) % [allowed, speakers] if is_ru else (
				"STRICT USER LORE: Use ONLY registered characters (%s). Remove/rename: %s."
			) % [allowed, speakers]
		"unaddressed_branches":
			var b_labels: String = _join_strs(p.get("labels"))
			out = (
				"Явно подведи сцену к каждому из пропущенных выборов ветвления (%s)." % b_labels
				if is_ru else
				"Explicitly set up every missing outgoing branch choice (%s)." % b_labels
			)
		"markdown_code_fences", "missing_scene_heading", "unclosed_parenthetical":
			out = (
				"Используй строгий синтаксис Fountain: заголовок INT./EXT., закрытые (ремарки), "
				+ "без ```." if is_ru else
				"Use strict Fountain syntax: INT./EXT. heading, closed (parentheticals), no ```."
			)
		"leaked_think_blocks":
			out = (
				"НЕ выводи блоки <think>, черновые заметки или ход рассуждений; "
				+ "верни только итоговый текст." if is_ru else
				"Do NOT output <think> blocks, scratchpad notes, or chain-of-thought reasoning; "
				+ "return only the final draft."
			)
	return out


## Formats a lens-specific craft violation description in English or Russian.
static func _describe_craft_lens_issue(p: Dictionary, is_ru: bool) -> String:
	var lens_id: String = str(p.get("lens_id", ""))
	var matches: String = _join_strs(p.get("matches"))
	var reason: String = str(p.get("reason", "abstraction")).strip_edges().to_lower()
	var out: String = ""
	match reason:
		"visual_vs_dialogue":
			out = (
				"Линза ремесла (%s) — перекос в диалоги без зримого действия: %s"
				% [lens_id, matches] if is_ru else
				"Craft lens (%s) visual-vs-dialogue imbalance: %s" % [lens_id, matches]
			)
		"causality":
			out = (
				"Линза ремесла (%s) — слабая причинно-следственная связка: %s"
				% [lens_id, matches] if is_ru else
				"Craft lens (%s) weak causal transitions: %s" % [lens_id, matches]
			)
		"obstacle_conflict":
			out = (
				"Линза ремесла (%s) — нехватка препятствия или конфликтного трения: %s"
				% [lens_id, matches] if is_ru else
				"Craft lens (%s) missing obstacle or dramatic friction: %s" % [lens_id, matches]
			)
		"hooks_and_tension":
			out = (
				"Линза ремесла (%s) — слабое напряжение, осложнение или крючок: %s"
				% [lens_id, matches] if is_ru else
				"Craft lens (%s) low tension or missing forward-facing hook: %s"
				% [lens_id, matches]
			)
		_:
			out = (
				"Линза ремесла (%s) — абстрактные формулировки вместо показа: %s"
				% [lens_id, matches] if is_ru else
				"Craft lens (%s) abstraction/telling phrases: %s" % [lens_id, matches]
			)
	return out


## Formats a lens-specific repair constraint directive in English or Russian.
static func _constraint_for_craft_lens(p: Dictionary, is_ru: bool) -> String:
	var lens_id: String = str(p.get("lens_id", ""))
	var matches: String = _join_strs(p.get("matches"))
	var reason: String = str(p.get("reason", "abstraction")).strip_edges().to_lower()
	var out: String = ""
	match reason:
		"visual_vs_dialogue":
			out = (
				"Примени линзу ремесла (%s): сократи чисто диалоговые отрезки (%s) и раскрой "
				+ "подтекст через зримые физические действия, мизансцену и детали кадра."
			) % [lens_id, matches] if is_ru else (
				"Apply craft lens (%s): trim dialogue-only stretches (%s) and show subtext "
				+ "through observable physical actions, blocking, and visual staging."
			) % [lens_id, matches]
		"causality":
			out = (
				"Примени линзу ремесла (%s): исправь слабые переходы (%s), связав биты "
				+ "явными переломами НО и следствиями ПОЭТОМУ."
			) % [lens_id, matches] if is_ru else (
				"Apply craft lens (%s): fix weak links (%s) by connecting beats with explicit "
				+ "BUT reversals and THEREFORE consequences."
			) % [lens_id, matches]
		"obstacle_conflict":
			out = (
				"Примени линзу ремесла (%s): устрани (%s), добавив ясное намерение героя, "
				+ "сталкивающееся с конкретным препятствием, переломом или острым трением."
			) % [lens_id, matches] if is_ru else (
				"Apply craft lens (%s): address (%s) by introducing a clear character intention "
				+ "met with a concrete obstacle, reversal, or high-stakes friction."
			) % [lens_id, matches]
		"hooks_and_tension":
			out = (
				"Примени линзу ремесла (%s): устрани (%s) — оттяни лёгкую развязку, обостри "
				+ "макро-/микроконфликт и заверши сцену убедительным крючком или открытым вопросом."
			) % [lens_id, matches] if is_ru else (
				"Apply craft lens (%s): address (%s) by delaying easy resolution, escalating a "
				+ "macro/micro conflict or complication, and ending with a forward-facing hook."
			) % [lens_id, matches]
		_:
			out = (
				"Примени линзу ремесла (%s): замени абстрактный пересказ (%s) на конкретные "
				+ "физические действия, сенсорные детали и игровые взаимодействия."
			) % [lens_id, matches] if is_ru else (
				"Apply craft lens (%s): replace abstract telling (%s) with concrete physical "
				+ "actions, sensory details, and playable interactions."
			) % [lens_id, matches]
	return out


## Lists allowed registered character names from `context` for strict-lore repair guidance.
static func _format_allowed_characters(context: Dictionary, is_ru: bool = false) -> String:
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
	var fallback: String = (
		"зарегистрированные персонажи Библии игры" if is_ru
		else "registered Game Bible characters"
	)
	return ", ".join(names) if not names.is_empty() else fallback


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
