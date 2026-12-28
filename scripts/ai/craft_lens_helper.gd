## Formalist & Shklovsky craft lens resolver, bilingual anti-slop rules, and rich beat context.
class_name CraftLensHelper
extends RefCounted

## Maximum lens directives injected into a system prompt to protect local Ollama context limits.
const MAX_LENS_DIRECTIVES: int = 5

## Maximum localized beat examples appended per beat when rich beat context is enabled.
const MAX_BEAT_EXAMPLES: int = 2

## Maximum character length for individual beat examples or game reference snippets.
const MAX_EXAMPLE_CHARS: int = 115


## Returns language-matched anti-slop and craft guardrails with Shklovsky's Anti-Slop Principle.
static func get_anti_slop_rules(lang: String = "en") -> String:
	var anti_slop_principle: String = _find_shklovsky_anti_slop_principle(lang)
	if lang == "ru":
		var ru_rules: Array[String] = [
			"ПРАВИЛА АНТИ-СЛОПА И РЕМЕСЛА:",
			"- Используй конкретные, наблюдаемые действия, глаголы, механики и детали пространства.",
			"- Избегай заезженных ИИ-клише («неоновый», «мурашки по коже», «гобелен», "
			+ "«свидетельство», «погрузиться», «симфония хаоса», «неведомо», "
			+ "«суровое напоминание», «мрачная атмосфера», «самотек»).",
			"- Заземляй каждый бит в играбельном взаимодействии, визуальной мизансцене "
			+ "или тактильном последствии."
		]
		if not anti_slop_principle.is_empty():
			if anti_slop_principle.to_lower().begins_with("принцип анти-слопа"):
				ru_rules.append("- %s" % anti_slop_principle)
			else:
				ru_rules.append(
					"- Принцип анти-слопа (Шкловский / Остранение): %s" % anti_slop_principle
				)
		return "\n".join(ru_rules)
	var en_rules: Array[String] = [
		"ANTI-SLOP & CRAFT RULES:",
		"- Use concrete, observable actions, verbs, mechanics, and spatial details.",
		"- Avoid vague clichés ('neon-lit', 'shivers down spine', 'tapestry', 'testament', "
		+ "'delve', 'symphony of chaos', 'unbeknownst', 'a stark reminder').",
		"- Ground every beat in playable interaction, visual staging, or tactile consequence."
	]
	if not anti_slop_principle.is_empty():
		en_rules.append("- %s" % anti_slop_principle)
	return "\n".join(en_rules)


## Returns available craft lens entries (`id`, `label`) across all 5 built-in craft corpora.
static func get_available_craft_lenses(lang: String = "en") -> Array[Dictionary]:
	var is_ru: bool = (lang == "ru")
	var out: Array[Dictionary] = [
		{
			"id": "none",
			"label": "Нет (без линзы)" if is_ru else "None (No Craft Lens)"
		}
	]
	var fe: Dictionary = DataStore.formalism_extract
	for key: String in ["gogol_overcoat", "formal_method"]:
		var item_var: Variant = fe.get(key)
		if item_var is Dictionary:
			var d: Dictionary = item_var
			var title: String = _loc_str(d, "title", lang, key)
			out.append({"id": key, "label": trim_text(title, 64)})
	var shk_var: Variant = DataStore.craft_lessons.get("shklovsky_screenwriting")
	if shk_var is Dictionary:
		var shk: Dictionary = shk_var
		var shk_fb: String = "Шкловский: сценаристика" if is_ru else "Shklovsky Screenwriting"
		var shk_title: String = _loc_str(shk, "title", lang, shk_fb)
		var shk_pref: String = "Шкловский" if is_ru else "Shklovsky"
		out.append({
			"id": "shklovsky_screenwriting",
			"label": "%s: %s" % [shk_pref, trim_text(shk_title, 54)]
		})
		var rules_var: Variant = shk.get("rules")
		if rules_var is Array:
			for r_var: Variant in rules_var:
				if r_var is Dictionary:
					var r: Dictionary = r_var
					var r_id: String = str(r.get("id", "")).strip_edges()
					if not r_id.is_empty():
						var r_title: String = _loc_str(r, "title", lang, r_id)
						out.append({
							"id": "shklovsky:%s" % r_id,
							"label": "%s — %s" % [shk_pref, trim_text(r_title, 52)]
						})
	_append_stranger_things_lenses(out, lang)
	_append_thesis_lens(out, lang)
	_append_literature_site_lenses(out, lang)
	return out


## Resolves any built-in craft lens ID into 3-5 concise localized system prompt directives.
static func resolve_craft_lens_block(lens_id: String, lang: String = "en") -> String:
	var clean: String = lens_id.strip_edges().to_lower()
	if clean.is_empty() or clean == "none":
		return ""
	var out: String = ""
	if clean == "gogol_overcoat" or clean == "formal_method":
		out = _resolve_formalism_treatise_lens(clean, lang)
	elif clean == "shklovsky_screenwriting":
		out = _resolve_shklovsky_manual_lens(lang)
	elif clean.begins_with("shklovsky:") or clean.begins_with("shklovsky_screenwriting:"):
		var sep_idx: int = clean.find(":")
		var rule_id: String = clean.substr(sep_idx + 1).strip_edges()
		out = _resolve_shklovsky_rule_lens(rule_id, lang)
	elif clean == "stranger_things":
		out = _resolve_stranger_things_corpus_lens(lang)
	elif clean.begins_with("stranger_things:"):
		var lesson_key: String = clean.substr(clean.find(":") + 1).strip_edges()
		out = _resolve_stranger_things_lesson_lens(lesson_key, lang)
	elif clean == "thesis_on_story_notes":
		out = _resolve_thesis_lens(lang)
	else:
		var site_id: String = clean
		if site_id.begins_with("literature_sites:"):
			site_id = site_id.substr(site_id.find(":") + 1).strip_edges()
		out = _resolve_literature_site_lens(site_id, lang)
	return out


## Formats a beat's canonical atom, up to 2 localized examples, and 1 concise game reference.
static func format_beat_rich_context(beat_meta: Dictionary, lang: String) -> String:
	if beat_meta.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var parts: Array[String] = []
	var atom: String = str(beat_meta.get("canonical_atom", "")).strip_edges()
	if not atom.is_empty():
		parts.append("%s: %s" % ["Атом" if is_ru else "Atom", atom])
	var ex_key: String = "examples_ru" if is_ru else "examples_en"
	var ex_var: Variant = beat_meta.get(ex_key)
	if not (ex_var is Array) or (ex_var as Array).is_empty():
		ex_var = beat_meta.get("examples_en")
	if ex_var is Array:
		var picked: Array[String] = []
		for item_var: Variant in ex_var:
			if picked.size() >= MAX_BEAT_EXAMPLES:
				break
			var s: String = trim_text(str(item_var), MAX_EXAMPLE_CHARS)
			if not s.is_empty():
				picked.append(s)
		if not picked.is_empty():
			parts.append("%s: %s" % ["Примеры" if is_ru else "Examples", "; ".join(picked)])
	var refs_var: Variant = beat_meta.get("game_references")
	if refs_var is Array and not (refs_var as Array).is_empty():
		var first_ref_var: Variant = (refs_var as Array)[0]
		if first_ref_var is Dictionary:
			var ref_d: Dictionary = first_ref_var
			var game_name: String = str(ref_d.get("game", "")).strip_edges()
			var ts: String = str(ref_d.get("timestamp", "")).strip_edges()
			var note: String = str(
				ref_d.get("note_ru" if is_ru else "note_en", "")
			).strip_edges()
			if note.is_empty():
				note = str(ref_d.get("note_en", "")).strip_edges()
			var ref_head: String = (
				"%s (%s)" % [game_name, ts] if not ts.is_empty() else game_name
			)
			var ref_body: String = trim_text(note, MAX_EXAMPLE_CHARS)
			if not ref_head.is_empty() and not ref_body.is_empty():
				parts.append("%s: %s — %s" % ["Реф" if is_ru else "Ref", ref_head, ref_body])
			elif not ref_head.is_empty():
				parts.append("%s: %s" % ["Реф" if is_ru else "Ref", ref_head])
	return " | ".join(parts)


## Truncates long directive or example strings cleanly to keep local LLM token budgets bounded.
static func trim_text(text: String, max_chars: int) -> String:
	var clean: String = text.strip_edges()
	if clean.length() <= max_chars or max_chars < 4:
		return clean
	return clean.substr(0, max_chars - 3).strip_edges() + "..."


## Extracts Shklovsky's Anti-Slop Principle from `DataStore.formalism_extract` when available.
static func _find_shklovsky_anti_slop_principle(lang: String = "en") -> String:
	var fm_var: Variant = DataStore.formalism_extract.get("formal_method")
	if not (fm_var is Dictionary):
		return ""
	var fm: Dictionary = fm_var
	var takeaways_var: Variant = _loc_array(fm, "game_design_takeaways", lang)
	if not (takeaways_var is Array):
		return ""
	for item_var: Variant in takeaways_var:
		var text: String = str(item_var).strip_edges()
		var low: String = text.to_lower()
		if low.contains("anti-slop") or low.contains("анти-слоп"):
			return text
	return ""


## Resolves an Eikhenbaum treatise (`gogol_overcoat` or `formal_method`) into 3-5 bullets.
static func _resolve_formalism_treatise_lens(treatise_key: String, lang: String = "en") -> String:
	var t_var: Variant = DataStore.formalism_extract.get(treatise_key)
	if not (t_var is Dictionary):
		return ""
	var treatise: Dictionary = t_var
	var bullets: Array[String] = []
	_collect_capped_bullets(bullets, _loc_array(treatise, "core_principles", lang), 2, 175)
	_collect_capped_bullets(
		bullets,
		_loc_array(treatise, "game_design_takeaways", lang),
		MAX_LENS_DIRECTIVES - bullets.size(),
		175
	)
	if bullets.size() < MAX_LENS_DIRECTIVES:
		_collect_capped_bullets(
			bullets,
			_loc_array(treatise, "key_techniques", lang),
			MAX_LENS_DIRECTIVES - bullets.size(),
			175
		)
	if bullets.is_empty():
		return ""
	var title: String = _loc_str(treatise, "title", lang, treatise_key)
	var author: String = _loc_str(treatise, "author", lang, "")
	var prefix: String = "ЛИНЗА РЕМЕСЛА" if lang == "ru" else "CRAFT LENS"
	var header: String = (
		"%s — %s (%s):" % [prefix, title, author] if not author.is_empty()
		else "%s — %s:" % [prefix, title]
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Resolves Shklovsky's 1931 screenwriting manual into up to 5 concise rule directives.
static func _resolve_shklovsky_manual_lens(lang: String = "en") -> String:
	var shk_var: Variant = DataStore.craft_lessons.get("shklovsky_screenwriting")
	if not (shk_var is Dictionary):
		return ""
	var shk: Dictionary = shk_var
	var rules_var: Variant = shk.get("rules")
	if not (rules_var is Array):
		return ""
	var bullets: Array[String] = []
	for r_var: Variant in rules_var:
		if bullets.size() >= MAX_LENS_DIRECTIVES:
			break
		if not (r_var is Dictionary):
			continue
		var r: Dictionary = r_var
		var r_title: String = trim_text(_loc_str(r, "title", lang, ""), 52)
		var takeaway: String = _loc_str(r, "game_design_takeaway", lang, "")
		if takeaway.is_empty():
			takeaway = _loc_str(r, "principle", lang, "")
		if not takeaway.is_empty():
			bullets.append("- %s: %s" % [r_title, trim_text(takeaway, 145)])
	if bullets.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var title: String = _loc_str(
		shk, "title", lang, "Как писать сценарии" if is_ru else "How to Write Screenplays"
	)
	var author: String = _loc_str(
		shk, "author", lang, "Виктор Шкловский" if is_ru else "Viktor Shklovsky"
	)
	var prefix: String = "ЛИНЗА РЕМЕСЛА" if is_ru else "CRAFT LENS"
	var out: Array[String] = ["%s — %s (%s):" % [prefix, title, author]]
	out.append_array(bullets)
	return "\n".join(out)


## Resolves a single Shklovsky screenwriting rule by `rule_id` into 3-4 concise directives.
static func _resolve_shklovsky_rule_lens(rule_id: String, lang: String) -> String:
	var shk_var: Variant = DataStore.craft_lessons.get("shklovsky_screenwriting")
	if not (shk_var is Dictionary) or rule_id.is_empty():
		return ""
	var shk: Dictionary = shk_var
	var rules_var: Variant = shk.get("rules")
	if not (rules_var is Array):
		return ""
	var target_rule: Dictionary = {}
	for r_var: Variant in rules_var:
		if r_var is Dictionary:
			var r: Dictionary = r_var
			if str(r.get("id", "")).strip_edges().to_lower() == rule_id:
				target_rule = r
				break
	if target_rule.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var bullets: Array[String] = []
	var principle: String = _loc_str(target_rule, "principle", lang, "")
	if not principle.is_empty():
		bullets.append(
			"- %s: %s" % ["Принцип" if is_ru else "Principle", trim_text(principle, 165)]
		)
	_collect_capped_bullets(bullets, _loc_array(target_rule, "details", lang), 2, 165)
	var takeaway: String = _loc_str(target_rule, "game_design_takeaway", lang, "")
	if not takeaway.is_empty() and bullets.size() < MAX_LENS_DIRECTIVES:
		bullets.append(
			"- %s: %s" % [
				"Применение в игре" if is_ru else "Game Takeaway", trim_text(takeaway, 165)
			]
		)
	if bullets.is_empty():
		return ""
	var r_title: String = _loc_str(target_rule, "title", lang, rule_id)
	var header: String = (
		"ЛИНЗА РЕМЕСЛА — Шкловский: %s:" % r_title if is_ru
		else "CRAFT LENS — Shklovsky: %s:" % r_title
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Appends `stranger_things` corpus and its numbered lessons to `out`.
static func _append_stranger_things_lenses(out: Array[Dictionary], lang: String) -> void:
	var st_var: Variant = DataStore.craft_lessons.get("stranger_things")
	if not (st_var is Dictionary):
		return
	var st: Dictionary = st_var
	var is_ru: bool = (lang == "ru")
	var pref: String = "Очень странные дела" if is_ru else "Stranger Things"
	var st_title: String = _loc_str(st, "title", lang, pref)
	out.append({"id": "stranger_things", "label": "%s: %s" % [pref, trim_text(st_title, 46)]})
	var lessons_var: Variant = st.get("lessons")
	if not (lessons_var is Array):
		return
	for l_var: Variant in lessons_var:
		if not (l_var is Dictionary):
			continue
		var l: Dictionary = l_var
		var num: int = int(l.get("number", 0))
		if num <= 0:
			continue
		var l_title: String = _loc_str(l, "title", lang, "#%d" % num)
		out.append({
			"id": "stranger_things:%d" % num,
			"label": "%s #%d — %s" % [pref, num, trim_text(l_title, 44)]
		})


## Appends `thesis_on_story_notes` corpus lens entry to `out`.
static func _append_thesis_lens(out: Array[Dictionary], lang: String) -> void:
	var th_var: Variant = DataStore.craft_lessons.get("thesis_on_story_notes")
	if not (th_var is Dictionary):
		return
	var is_ru: bool = (lang == "ru")
	var label: String = (
		"Тезисы о сюжете: рабочий процесс и рутина" if is_ru
		else "Thesis on Story: Core Workflow & Routine"
	)
	out.append({"id": "thesis_on_story_notes", "label": trim_text(label, 64)})


## Appends all `literature_sites` article craft lenses to `out`.
static func _append_literature_site_lenses(out: Array[Dictionary], lang: String) -> void:
	var sites_var: Variant = DataStore.craft_lessons.get("literature_sites")
	if not (sites_var is Array):
		return
	for item_var: Variant in sites_var:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var sid: String = str(d.get("id", "")).strip_edges()
		if sid.is_empty():
			continue
		var title: String = _loc_str(d, "title", lang, sid)
		out.append({"id": sid, "label": trim_text(title, 64)})


## Resolves the whole `stranger_things` corpus into up to 5 localized directives.
static func _resolve_stranger_things_corpus_lens(lang: String) -> String:
	var st_var: Variant = DataStore.craft_lessons.get("stranger_things")
	if not (st_var is Dictionary):
		return ""
	var st: Dictionary = st_var
	var bullets: Array[String] = []
	var lessons_var: Variant = st.get("lessons")
	if lessons_var is Array:
		for l_var: Variant in lessons_var:
			if bullets.size() >= MAX_LENS_DIRECTIVES - 1:
				break
			if not (l_var is Dictionary):
				continue
			var l: Dictionary = l_var
			var l_title: String = trim_text(_loc_str(l, "title", lang, ""), 48)
			var body: String = _loc_str(l, "game_design_takeaway", lang, "")
			if body.is_empty():
				var goals_var: Variant = _loc_array(l, "editing_goals", lang)
				if goals_var is Array and not (goals_var as Array).is_empty():
					body = str((goals_var as Array)[0]).strip_edges()
			if not body.is_empty():
				bullets.append("- %s: %s" % [l_title, trim_text(body, 145)])
	var lithub_var: Variant = st.get("lithub_complement")
	if bullets.size() < MAX_LENS_DIRECTIVES and lithub_var is Dictionary:
		var lh: Dictionary = lithub_var
		var arch_var: Variant = _loc_array(lh, "multi_strand_architecture", lang)
		if arch_var is Array and not (arch_var as Array).is_empty():
			var arch: Array = arch_var
			var payoff: String = str(arch[arch.size() - 1]).strip_edges()
			if not payoff.is_empty():
				bullets.append("- %s" % trim_text(payoff, 165))
		else:
			var note: String = _loc_str(lh, "note", lang, "")
			if not note.is_empty():
				bullets.append("- %s" % trim_text(note, 165))
	if bullets.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var title: String = _loc_str(
		st, "title", lang, "Уроки «Очень странных дел»" if is_ru else "Stranger Things Craft"
	)
	var author: String = _loc_str(st, "author", lang, "")
	var prefix: String = "ЛИНЗА РЕМЕСЛА" if is_ru else "CRAFT LENS"
	var header: String = (
		"%s — %s (%s):" % [prefix, title, author] if not author.is_empty()
		else "%s — %s:" % [prefix, title]
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Resolves a single numbered `stranger_things` lesson into 3-5 concise localized directives.
static func _resolve_stranger_things_lesson_lens(lesson_key: String, lang: String) -> String:
	var st_var: Variant = DataStore.craft_lessons.get("stranger_things")
	if not (st_var is Dictionary):
		return ""
	var st: Dictionary = st_var
	var num_str: String = lesson_key.trim_prefix("lesson_").strip_edges()
	if not num_str.is_valid_int():
		return ""
	var target_num: int = int(num_str)
	var target: Dictionary = {}
	var lessons_var: Variant = st.get("lessons")
	if lessons_var is Array:
		for l_var: Variant in lessons_var:
			if l_var is Dictionary and int((l_var as Dictionary).get("number", 0)) == target_num:
				target = l_var as Dictionary
				break
	if target.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var bullets: Array[String] = []
	_collect_capped_bullets(bullets, _loc_array(target, "editing_goals", lang), 2, 165)
	var takeaway: String = _loc_str(target, "game_design_takeaway", lang, "")
	if not takeaway.is_empty() and bullets.size() < MAX_LENS_DIRECTIVES:
		bullets.append(
			"- %s: %s" % [
				"Применение в игре" if is_ru else "Game Takeaway", trim_text(takeaway, 165)
			]
		)
	var summary: String = _loc_str(target, "summary", lang, "")
	if not summary.is_empty() and bullets.size() < 3:
		bullets.append(
			"- %s: %s" % ["Принцип" if is_ru else "Principle", trim_text(summary, 165)]
		)
	if bullets.size() < 3:
		var lithub_var: Variant = st.get("lithub_complement")
		if lithub_var is Dictionary:
			var arch_var: Variant = _loc_array(
				lithub_var as Dictionary, "multi_strand_architecture", lang
			)
			if arch_var is Array and not (arch_var as Array).is_empty():
				var arch: Array = arch_var
				var payoff: String = str(arch[arch.size() - 1]).strip_edges()
				if not payoff.is_empty():
					bullets.append("- %s" % trim_text(payoff, 165))
	if bullets.is_empty():
		return ""
	var l_title: String = _loc_str(target, "title", lang, "#%d" % target_num)
	var header: String = (
		"ЛИНЗА РЕМЕСЛА — Очень странные дела #%d: %s:" % [target_num, l_title] if is_ru
		else "CRAFT LENS — Stranger Things #%d: %s:" % [target_num, l_title]
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Resolves `thesis_on_story_notes` workflow and 3-pass routine into up to 5 directives.
static func _resolve_thesis_lens(lang: String) -> String:
	var th_var: Variant = DataStore.craft_lessons.get("thesis_on_story_notes")
	if not (th_var is Dictionary):
		return ""
	var th: Dictionary = th_var
	var is_ru: bool = (lang == "ru")
	var wf_lines: Array[String] = _parse_numbered_lines(_loc_str(th, "core_workflow", lang, ""))
	var rt_lines: Array[String] = _parse_numbered_lines(_loc_str(th, "writing_routine", lang, ""))
	var bullets: Array[String] = []
	var wf_picks: Array[int] = [3, 6, 8, 10]
	for idx: int in wf_picks:
		if bullets.size() >= 3:
			break
		if idx < wf_lines.size():
			bullets.append("- %s" % trim_text(wf_lines[idx], 165))
	if bullets.is_empty():
		_collect_capped_bullets(bullets, wf_lines, 3, 165)
	_collect_capped_bullets(bullets, rt_lines, MAX_LENS_DIRECTIVES - bullets.size(), 165)
	if bullets.is_empty():
		return ""
	var header: String = (
		"ЛИНЗА РЕМЕСЛА — Тезисы о сюжете (Рабочий процесс):" if is_ru
		else "CRAFT LENS — Thesis on Story (Core Workflow):"
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Resolves a `literature_sites` article by `site_id` into 3-5 concise localized directives.
static func _resolve_literature_site_lens(site_id: String, lang: String) -> String:
	var sites_var: Variant = DataStore.craft_lessons.get("literature_sites")
	if not (sites_var is Array) or site_id.is_empty():
		return ""
	var target: Dictionary = {}
	for item_var: Variant in sites_var:
		if item_var is Dictionary:
			var d: Dictionary = item_var
			if str(d.get("id", "")).strip_edges().to_lower() == site_id:
				target = d
				break
	if target.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var bullets: Array[String] = []
	var core_idea: String = _loc_str(target, "core_idea", lang, "")
	if not core_idea.is_empty():
		bullets.append(
			"- %s: %s" % ["Главная идея" if is_ru else "Core Idea", trim_text(core_idea, 165)]
		)
	var lessons_var: Variant = _loc_array(target, "key_lessons", lang)
	if lessons_var is Array:
		for kl_var: Variant in lessons_var:
			if bullets.size() >= MAX_LENS_DIRECTIVES:
				break
			if kl_var is Dictionary:
				var kl: Dictionary = kl_var
				var nm: String = trim_text(_loc_str(kl, "name", lang, ""), 52)
				var det: String = _loc_str(kl, "detail", lang, "")
				if not nm.is_empty() and not det.is_empty():
					bullets.append("- %s: %s" % [nm, trim_text(det, 145)])
				elif not det.is_empty():
					bullets.append("- %s" % trim_text(det, 165))
			elif kl_var is String:
				var s: String = str(kl_var).strip_edges()
				if not s.is_empty():
					bullets.append("- %s" % trim_text(s, 165))
	if bullets.is_empty():
		return ""
	var title: String = _loc_str(target, "title", lang, site_id)
	var author: String = _loc_str(target, "author", lang, "")
	var prefix: String = "ЛИНЗА РЕМЕСЛА" if is_ru else "CRAFT LENS"
	var header: String = (
		"%s — %s (%s):" % [prefix, title, author] if not author.is_empty()
		else "%s — %s:" % [prefix, title]
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Splits multiline numbered workflow/routine text into clean non-empty lines.
static func _parse_numbered_lines(raw: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in raw.replace("\r\n", "\n").split("\n"):
		var clean: String = line.strip_edges()
		if not clean.is_empty():
			out.append(clean)
	return out


## Returns `<key>_ru` when `lang == "ru"` and non-empty, else `<key>`, else `fallback`.
static func _loc_str(d: Dictionary, key: String, lang: String, fallback: String = "") -> String:
	if lang == "ru":
		var ru_val: String = str(d.get(key + "_ru", "")).strip_edges()
		if not ru_val.is_empty():
			return ru_val
	var en_val: String = str(d.get(key, "")).strip_edges()
	return en_val if not en_val.is_empty() else fallback


## Returns `<key>_ru` array when `lang == "ru"` and non-empty, else `<key>` array.
static func _loc_array(d: Dictionary, key: String, lang: String) -> Variant:
	if lang == "ru":
		var ru_var: Variant = d.get(key + "_ru")
		if ru_var is Array and not (ru_var as Array).is_empty():
			return ru_var
	return d.get(key)


## Appends up to `limit` trimmed bullet lines from a Variant string array.
static func _collect_capped_bullets(
	dest: Array[String],
	arr_var: Variant,
	limit: int,
	max_chars: int
) -> void:
	if limit <= 0 or not (arr_var is Array):
		return
	var added: int = 0
	for item_var: Variant in arr_var:
		if added >= limit:
			break
		var txt: String = str(item_var).strip_edges()
		if not txt.is_empty():
			dest.append("- %s" % trim_text(txt, max_chars))
			added += 1
