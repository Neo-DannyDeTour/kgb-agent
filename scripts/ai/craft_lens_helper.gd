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
	var anti_slop_principle: String = _find_shklovsky_anti_slop_principle()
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


## Returns available Formalist and Shklovsky craft lens entries (`id`, `label`) from DataStore.
static func get_available_craft_lenses(lang: String = "en") -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{
			"id": "none",
			"label": "Нет (без линзы)" if lang == "ru" else "None (No Craft Lens)"
		}
	]
	var fe: Dictionary = DataStore.formalism_extract
	for key: String in ["gogol_overcoat", "formal_method"]:
		var item_var: Variant = fe.get(key)
		if item_var is Dictionary:
			var d: Dictionary = item_var
			var title: String = str(d.get("title", key)).strip_edges()
			out.append({"id": key, "label": trim_text(title, 64)})
	var shk_var: Variant = DataStore.craft_lessons.get("shklovsky_screenwriting")
	if shk_var is Dictionary:
		var shk: Dictionary = shk_var
		var shk_title: String = str(shk.get("title", "Shklovsky Screenwriting")).strip_edges()
		out.append({
			"id": "shklovsky_screenwriting",
			"label": "Shklovsky: %s" % trim_text(shk_title, 54)
		})
		var rules_var: Variant = shk.get("rules")
		if rules_var is Array:
			for r_var: Variant in rules_var:
				if r_var is Dictionary:
					var r: Dictionary = r_var
					var r_id: String = str(r.get("id", "")).strip_edges()
					if not r_id.is_empty():
						var r_title: String = str(r.get("title", r_id)).strip_edges()
						out.append({
							"id": "shklovsky:%s" % r_id,
							"label": "Shklovsky — %s" % trim_text(r_title, 52)
						})
	return out


## Resolves a Formalist or Shklovsky craft lens ID into 3-5 concise system prompt directives.
static func resolve_craft_lens_block(lens_id: String, lang: String = "en") -> String:
	var clean: String = lens_id.strip_edges().to_lower()
	if clean.is_empty() or clean == "none":
		return ""
	if clean == "gogol_overcoat" or clean == "formal_method":
		return _resolve_formalism_treatise_lens(clean)
	if clean == "shklovsky_screenwriting":
		return _resolve_shklovsky_manual_lens()
	if clean.begins_with("shklovsky:") or clean.begins_with("shklovsky_screenwriting:"):
		var sep_idx: int = clean.find(":")
		var rule_id: String = clean.substr(sep_idx + 1).strip_edges()
		return _resolve_shklovsky_rule_lens(rule_id, lang)
	return ""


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
static func _find_shklovsky_anti_slop_principle() -> String:
	var fm_var: Variant = DataStore.formalism_extract.get("formal_method")
	if not (fm_var is Dictionary):
		return ""
	var fm: Dictionary = fm_var
	var takeaways_var: Variant = fm.get("game_design_takeaways")
	if not (takeaways_var is Array):
		return ""
	for item_var: Variant in takeaways_var:
		var text: String = str(item_var).strip_edges()
		if text.to_lower().contains("anti-slop"):
			return text
	return ""


## Resolves an Eikhenbaum treatise (`gogol_overcoat` or `formal_method`) into 3-5 bullets.
static func _resolve_formalism_treatise_lens(treatise_key: String) -> String:
	var t_var: Variant = DataStore.formalism_extract.get(treatise_key)
	if not (t_var is Dictionary):
		return ""
	var treatise: Dictionary = t_var
	var bullets: Array[String] = []
	_collect_capped_bullets(bullets, treatise.get("core_principles"), 2, 175)
	_collect_capped_bullets(
		bullets, treatise.get("game_design_takeaways"), MAX_LENS_DIRECTIVES - bullets.size(), 175
	)
	if bullets.size() < MAX_LENS_DIRECTIVES:
		_collect_capped_bullets(
			bullets, treatise.get("key_techniques"), MAX_LENS_DIRECTIVES - bullets.size(), 175
		)
	if bullets.is_empty():
		return ""
	var title: String = str(treatise.get("title", treatise_key)).strip_edges()
	var author: String = str(treatise.get("author", "")).strip_edges()
	var header: String = (
		"CRAFT LENS — %s (%s):" % [title, author] if not author.is_empty()
		else "CRAFT LENS — %s:" % title
	)
	var out: Array[String] = [header]
	out.append_array(bullets)
	return "\n".join(out)


## Resolves Shklovsky's 1931 screenwriting manual into up to 5 concise rule directives.
static func _resolve_shklovsky_manual_lens() -> String:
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
		var r_title: String = trim_text(str(r.get("title", "")).strip_edges(), 52)
		var takeaway: String = str(r.get("game_design_takeaway", "")).strip_edges()
		if takeaway.is_empty():
			takeaway = str(r.get("principle", "")).strip_edges()
		if not takeaway.is_empty():
			bullets.append("- %s: %s" % [r_title, trim_text(takeaway, 145)])
	if bullets.is_empty():
		return ""
	var title: String = str(shk.get("title", "How to Write Screenplays")).strip_edges()
	var author: String = str(shk.get("author", "Viktor Shklovsky")).strip_edges()
	var out: Array[String] = ["CRAFT LENS — %s (%s):" % [title, author]]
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
	var principle: String = str(target_rule.get("principle", "")).strip_edges()
	if not principle.is_empty():
		bullets.append(
			"- %s: %s" % ["Принцип" if is_ru else "Principle", trim_text(principle, 165)]
		)
	_collect_capped_bullets(bullets, target_rule.get("details"), 2, 165)
	var takeaway: String = str(target_rule.get("game_design_takeaway", "")).strip_edges()
	if not takeaway.is_empty() and bullets.size() < MAX_LENS_DIRECTIVES:
		bullets.append(
			"- %s: %s" % [
				"Применение в игре" if is_ru else "Game Takeaway", trim_text(takeaway, 165)
			]
		)
	if bullets.is_empty():
		return ""
	var r_title: String = str(target_rule.get("title", rule_id)).strip_edges()
	var out: Array[String] = ["CRAFT LENS — Shklovsky: %s:" % r_title]
	out.append_array(bullets)
	return "\n".join(out)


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
