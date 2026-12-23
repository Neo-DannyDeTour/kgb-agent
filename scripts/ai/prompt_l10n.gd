## Localized English and Russian prompt directives and section headers for `PromptBuilder`.
extends RefCounted


## Returns the localized Stage 1 beat pitch system role directive.
static func pitch_system_role(lang: String) -> String:
	if lang == "ru":
		return (
			"Ты — ведущий нарративный и левел-дизайнер, работающий с Базой кинематографичного "
			+ "геймплея (КГБ 55 битов). Пиши краткие, конкретные и играбельные питчи битов "
			+ "на русском языке."
		)
	return (
		"You are a senior narrative & level designer using the Cinematic Gameplay Base "
		+ "(KGB 55 Beats). Write concise, actionable gameplay beat pitches in English."
	)


## Returns the localized Stage 2/3 story treatment system role directive.
static func story_system_role(lang: String) -> String:
	if lang == "ru":
		return "Ты — ведущий игровой нарративный дизайнер и сценарист, пишущий на русском языке."
	return "You are a master game narrative designer and screenwriter writing in English."


## Returns the localized Fountain screenplay system role directive.
static func screenplay_system_role(lang: String) -> String:
	if lang == "ru":
		return (
			"Ты — ведущий игровой сценарист, пишущий сцены киносценария в формате Fountain "
			+ "на русском языке."
		)
	return "You are a senior game screenwriter writing Fountain screenplay scenes in English."


## Returns the localized Stone & Parker causality rule for beat sequences.
static func story_causality_rule(lang: String) -> String:
	if lang == "ru":
		return (
			"ЖЁСТКОЕ ПРАВИЛО ПРИЧИННОСТИ (Стоун и Паркер): НИКОГДА не связывай сцены через "
			+ "«а потом». Каждый бит ОБЯЗАН переходить в следующий через явную причинность "
			+ "ЕСЛИ -> НО -> ПОЭТОМУ:\n"
			+ "- ЕСЛИ [цель или действие текущего бита начинается или удаётся],\n"
			+ "- НО [вмешивается трение, осложнение, перелом или препятствие],\n"
			+ "- ПОЭТОМУ [игрок/протагонист вынужден перейти к следующему биту]."
		)
	return (
		"STRICT CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
		+ "Every beat MUST connect to the next via explicit IF -> BUT -> THEREFORE causality:\n"
		+ "- IF [current beat goal/action succeeds or begins],\n"
		+ "- BUT [friction, complication, reversal, or obstacle intervenes],\n"
		+ "- THEREFORE [player/protagonist is forced into the next beat]."
	)


## Returns the localized Fountain format rules block for screenplay drafting.
static func screenplay_format_rules(lang: String) -> String:
	if lang == "ru":
		return (
			"ПРАВИЛА ФОРМАТА:\n"
			+ "- Выводи чистый формат Fountain (заголовки сцен INT./EXT., чёткие строки "
			+ "действия, имена говорящих ЗАГЛАВНЫМИ, лаконичные играбельные реплики).\n"
			+ "- Не оборачивай вывод в блоки кода Markdown.\n"
			+ "- Держи действие зримым, играбельным и сфокусированным строго на этом одном бите."
		)
	return (
		"FORMAT RULES:\n"
		+ "- Output clean Fountain format (INT./EXT. scene headings, crisp action lines, "
		+ "UPPERCASE character cues, concise playable dialogue).\n"
		+ "- Do not wrap output in markdown code fences.\n"
		+ "- Keep action visual, playable, and tightly focused on this single beat."
	)


## Returns the localized Stone & Parker causality rule for single-beat screenplay scenes.
static func screenplay_causality_rule(lang: String) -> String:
	if lang == "ru":
		return (
			"ПРАВИЛО ПРИЧИННОСТИ (Стоун и Паркер): НИКОГДА не связывай сцены через «а потом». "
			+ "Свяжи предыдущий бит, текущий целевой бит и следующий бит через явную причинность "
			+ "ЕСЛИ -> НО -> ПОЭТОМУ:\n"
			+ "- ЕСЛИ [переходящее действие или состояние из предыдущего бита],\n"
			+ "- НО [трение, осложнение, перелом или препятствие в этом целевом бите],\n"
			+ "- ПОЭТОМУ [последствие, толкающее игрока в следующий бит]."
		)
	return (
		"CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
		+ "Link the previous beat, this target beat, and the next beat via explicit "
		+ "IF -> BUT -> THEREFORE causality:\n"
		+ "- IF [carryover action or state from the previous beat],\n"
		+ "- BUT [friction, complication, reversal, or obstacle in this target beat],\n"
		+ "- THEREFORE [consequence that propels the player into the next beat]."
	)


## Returns the localized strict user lore constraint for Stage 3 treatment prompts.
static func strict_lore_story_rule(lang: String, has_arch: bool) -> String:
	if lang == "ru":
		var msg: String = (
			"СТРОГОЕ ОГРАНИЧЕНИЕ ЛОРА ПОЛЬЗОВАТЕЛЯ: Строго сохраняй и развивай заданные ниже "
			+ "Мир, Врагов, Протагониста, Черновик миссии и Ограничения. НЕ выдумывай новые "
			+ "фракции, персонажей или элементы мира, если об этом не просили."
		)
		if has_arch:
			msg += (
				" Используй ТОЛЬКО привязанных архетипов персонажей Проппа и заявленных "
				+ "персонажей Библии; НЕ выдумывай лишних персонажей ради незанятых ролей Проппа."
			)
		return msg
	var en_msg: String = (
		"STRICT USER LORE CONSTRAINT: Preserve and iterate strictly on the user's "
		+ "stated World, Enemies, Protagonist, Mission Draft, and Constraints below. "
		+ "Do NOT invent new factions, characters, or worldbuilding unless asked."
	)
	if has_arch:
		en_msg += (
			" Use ONLY the bound Propp character archetypes and stated Bible characters; "
			+ "do NOT invent extra characters to fill unassigned Propp roles."
		)
	return en_msg


## Returns the localized strict user lore constraint for screenplay prompts.
static func strict_lore_screenplay_rule(lang: String, has_arch: bool) -> String:
	if lang == "ru":
		var msg: String = (
			"СТРОГОЕ ОГРАНИЧЕНИЕ ЛОРА ПОЛЬЗОВАТЕЛЯ: Соблюдай факты Библии игры ниже. "
			+ "Не выдумывай новые фракции или лор, если это не требуется для постановки."
		)
		if has_arch:
			msg += (
				" Задействуй ТОЛЬКО привязанных архетипов персонажей Проппа и персонажей "
				+ "Библии игры; НЕ выдумывай лишних персонажей."
			)
		return msg
	var en_msg: String = (
		"STRICT USER LORE CONSTRAINT: Honor the Game Bible facts below. "
		+ "Do not invent new factions or lore unless needed for staging."
	)
	if has_arch:
		en_msg += (
			" Cast ONLY the bound Propp character archetypes and Game Bible characters; "
			+ "do NOT invent extra characters."
		)
	return en_msg


## Returns the localized Stage 1 beat pitch task instruction.
static func pitch_task(lang: String) -> String:
	if lang == "ru":
		return (
			"ЗАДАЧА: Для каждого пронумерованного бита выше предложи 2 конкретных играбельных "
			+ "варианта: что игрок видит, что делает и что ломается или меняется. "
			+ "Держи каждый бит кратким."
		)
	return (
		"TASK: For each numbered beat above, pitch 2 concrete, playable options showing "
		+ "what the player sees, does, and what breaks or shifts. Keep each beat crisp."
	)


## Returns the localized Stage 2/3 story treatment output format instruction.
static func story_output_format(lang: String) -> String:
	if lang == "ru":
		return (
			"ФОРМАТ ВЫВОДА:\n"
			+ "1. Напиши связный играбельный тритмент уровня/истории, охватывающий каждый бит "
			+ "по порядку.\n"
			+ "2. Явно выделяй переходы между битами маркерами **НО** и **ПОЭТОМУ**.\n"
			+ "3. Заверши кратким итогом по темпу и агентности игрока."
		)
	return (
		"OUTPUT FORMAT:\n"
		+ "1. Write a connected playable level/story treatment covering every beat in order.\n"
		+ "2. Explicitly mark transitions with **BUT** and **THEREFORE** between beats.\n"
		+ "3. End with a concise pacing & player-agency summary."
	)


## Returns the localized screenplay task instruction based on draft state and mode.
static func screenplay_task(lang: String, has_existing: bool, draft_mode: String) -> String:
	if has_existing and draft_mode == "append":
		if lang == "ru":
			return (
				"ЗАДАЧА: Продолжи сцену киносценария в формате Fountain с того места, где "
				+ "заканчивается текущий черновик. Выведи ТОЛЬКО новые строки продолжения, "
				+ "не повторяя уже написанный фрагмент."
			)
		return (
			"TASK: Continue the Fountain screenplay scene from where the existing draft ends. "
			+ "Output ONLY the new continuation lines without repeating the existing prefix."
		)
	if has_existing:
		if lang == "ru":
			return (
				"ЗАДАЧА: Напиши цельную, отшлифованную сцену киносценария в формате Fountain "
				+ "для этого бита взамен черновика выше. Не дублируй сцены. Включи конкретную "
				+ "мизансцену, повествование через окружение и взаимодействие игрока."
			)
		return (
			"TASK: Write a complete, polished Fountain screenplay scene for this beat "
			+ "replacing the draft above. Do not duplicate scenes. Include concrete staging, "
			+ "environmental storytelling, and player-facing interaction."
		)
	if lang == "ru":
		return (
			"ЗАДАЧА: Напиши сцену киносценария в формате Fountain только для этого бита. "
			+ "Включи конкретную мизансцену, повествование через окружение "
			+ "и взаимодействие игрока."
		)
	return (
		"TASK: Write the Fountain screenplay scene for this beat only. "
		+ "Include concrete staging, environmental storytelling, "
		+ "and player-facing interaction."
	)
