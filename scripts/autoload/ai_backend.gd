# gdlint: ignore = max-public-methods
## Unified AI backend facade managing Ollama, Gemini, Claude, OpenAI, and Custom API clients.
extends Node

## Static prompt builder for Stage 1 beat pitching and Stage 2 causal story generation.
class PromptBuilder:
	## Entity registry helper preload for formatting structured entities in prompts.
	const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
	## Preloaded Formalist/Shklovsky craft lens and bilingual anti-slop helper.
	const CraftLensHelperCls = preload("res://scripts/ai/craft_lens_helper.gd")
	const FrameworkCompilerCls = preload("res://scripts/ai/framework_prompt_compiler.gd")

	## Bounds for multi-branch neighbor serialization to stay within local model context budgets.
	const MAX_BRANCH_NEIGHBORS: int = 4
	const MAX_BRANCH_SECTION_CHARS: int = 1400
	const MAX_BRANCH_LINKS_PER_BEAT: int = 8

	## Returns language-matched anti-slop and craft guardrails with Shklovsky's Anti-Slop Principle.
	static func get_anti_slop_rules(lang: String = "en") -> String:
		return CraftLensHelperCls.get_anti_slop_rules(lang)

	## Returns available Formalist and Shklovsky craft lens entries (`id`, `label`) from DataStore.
	static func get_available_craft_lenses(lang: String = "en") -> Array[Dictionary]:
		return CraftLensHelperCls.get_available_craft_lenses(lang)

	## Resolves a Formalist or Shklovsky craft lens ID into 3-5 concise system prompt directives.
	static func resolve_craft_lens_block(lens_id: String, lang: String = "en") -> String:
		return CraftLensHelperCls.resolve_craft_lens_block(lens_id, lang)

	## Builds Stage 1 system and user prompts to pitch concrete ideas for each rolled beat.
	static func build_beat_pitch_prompt(
		beats: Array[Dictionary],
		context: String,
		framework_id: String = "",
		subtype: String = "",
		backtracking_mods: Array[String] = [],
		lang: String = "en",
		craft_lens_id: String = "",
		include_beat_examples: bool = false
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var sys_parts: Array[String] = [
			"You are a senior narrative & level designer using the Cinematic Gameplay Base "
			+ "(KGB 55 Beats). Write concise, actionable gameplay beat pitches in %s." % target_lang
		]
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		lines.append("GAME / LEVEL CONTEXT:")
		var default_ctx: String = "General action-adventure level."
		lines.append(
			context.strip_edges() if not context.strip_edges().is_empty() else default_ctx
		)
		lines.append("")

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % framework_id
			if not subtype.is_empty():
				fw_line += " — Subtype/Archetype: %s" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("ROLLED BEAT SEQUENCE TO PITCH:")
		lines.append(_format_beats_block(beats, lang, include_beat_examples))

		if not backtracking_mods.is_empty():
			lines.append("")
			lines.append("BACKTRACKING MODIFIERS (Beat #31 active — weave these in):")
			for mod_text: String in backtracking_mods:
				lines.append("- " + mod_text)

		lines.append("")
		lines.append(
			"TASK: For each numbered beat above, pitch 2 concrete, playable options showing "
			+ "what the player sees, does, and what breaks or shifts. Keep each beat crisp."
		)

		return {
			"system": "\n\n".join(sys_parts),
			"user": "\n".join(lines)
		}

	## Builds Stage 2 prompts enforcing strict IF -> BUT -> THEREFORE causality across beats.
	static func build_story_prompt(
		beats: Array[Dictionary],
		context: String,
		framework_id: String = "",
		subtype: String = "",
		use_aristotle: bool = false,
		backtracking_mods: Array[String] = [],
		pitch_notes: String = "",
		lang: String = "en",
		craft_lens_id: String = "",
		include_beat_examples: bool = false
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var sys_parts: Array[String] = []
		sys_parts.append(
			"You are a master game narrative designer and screenwriter writing in %s." % target_lang
		)
		sys_parts.append(
			"STRICT CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
			+ "Every beat MUST connect to the next via explicit IF -> BUT -> THEREFORE causality:\n"
			+ "- IF [current beat goal/action succeeds or begins],\n"
			+ "- BUT [friction, complication, reversal, or obstacle intervenes],\n"
			+ "- THEREFORE [player/protagonist is forced into the next beat]."
		)
		var use_aristotle_fw: bool = use_aristotle or framework_id.to_lower() == "aristotle"
		if use_aristotle_fw:
			_append_framework_system_rule(sys_parts, "aristotle", subtype, lang)
		elif not framework_id.is_empty() and framework_id.to_lower() != "none":
			_append_framework_system_rule(sys_parts, framework_id, subtype, lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		lines.append("GAME / LEVEL CONTEXT:")
		var default_ctx: String = "General action-adventure level."
		lines.append(
			context.strip_edges() if not context.strip_edges().is_empty() else default_ctx
		)
		lines.append("")

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % framework_id
			if not subtype.is_empty():
				fw_line += " (%s)" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("APPROVED BEAT SEQUENCE:")
		lines.append(_format_beats_block(beats, lang, include_beat_examples))

		if not backtracking_mods.is_empty():
			lines.append("")
			lines.append("BACKTRACKING RULES APPLIED (#31):")
			for mod_text: String in backtracking_mods:
				lines.append("- " + mod_text)

		if not pitch_notes.strip_edges().is_empty():
			lines.append("")
			lines.append("STAGE 1 PITCH NOTES TO HONOR:")
			lines.append(pitch_notes.strip_edges())

		lines.append("")
		var story_out_fmt: String = (
			"OUTPUT FORMAT:\n"
			+ "1. Write a connected playable level/story treatment covering every beat in order.\n"
			+ "2. Explicitly mark transitions with **BUT** and **THEREFORE** between beats.\n"
			+ "3. End with a concise pacing & player-agency summary."
		)
		if _beats_have_explicit_links(beats):
			story_out_fmt += (
				"\n4. Honor every explicit outgoing branch choice, condition, and target beat "
				+ "listed under linked beats."
			)
		lines.append(story_out_fmt)

		return {
			"system": "\n\n".join(sys_parts),
			"user": "\n".join(lines)
		}

	## Assembles full V2 Stage 3 prompt with structured lore, strict-lore flag, and macro framework.
	static func assemble_full_prompt(
		beats_rows: Array[Dictionary],
		lore: Dictionary,
		framework_id: String,
		subtype: String,
		backtracking_mods: Array[String],
		lang: String,
		craft_lens_id: String = "",
		include_beat_examples: bool = false
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var strict_lore: bool = bool(lore.get("strict_user_lore", false))
		var sys_parts: Array[String] = []
		sys_parts.append(
			"You are a master game narrative designer and screenwriter writing in %s." % target_lang
		)
		sys_parts.append(
			"STRICT CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
			+ "Every beat MUST connect to the next via explicit IF -> BUT -> THEREFORE causality:\n"
			+ "- IF [current beat goal/action succeeds or begins],\n"
			+ "- BUT [friction, complication, reversal, or obstacle intervenes],\n"
			+ "- THEREFORE [player/protagonist is forced into the next beat]."
		)
		_append_framework_system_rule(sys_parts, framework_id, subtype, lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)

		var arch_block: String = _format_propp_archetypes_block(
			lore.get("propp_archetypes"), lang
		)
		var propp_block: String = _format_propp_formula_block(lore.get("propp"), lang)

		if strict_lore:
			var strict_msg: String = (
				"STRICT USER LORE CONSTRAINT: Preserve and iterate strictly on the user's "
				+ "stated World, Enemies, Protagonist, Mission Draft, and Constraints below. "
				+ "Do NOT invent new factions, characters, or worldbuilding unless asked."
			)
			if not arch_block.is_empty():
				strict_msg += (
					" Use ONLY the bound Propp character archetypes and stated Bible characters; "
					+ "do NOT invent extra characters to fill unassigned Propp roles."
				)
			sys_parts.append(strict_msg)
		sys_parts.append(get_anti_slop_rules(lang))

		var is_ru: bool = (lang == "ru")
		var lines: Array[String] = []
		_append_lore_section(lines, "CHAPTER", str(lore.get("chapter_title", "")))
		_append_lore_section(lines, "WORLD & SETTING", str(lore.get("world", "")))
		_append_lore_section(lines, "CHARACTERS", str(lore.get("characters", "")))
		_append_lore_section(
			lines,
			"АРХЕТИПЫ ПЕРСОНАЖЕЙ ПРОППА" if is_ru else "PROPP CHARACTER ARCHETYPES",
			arch_block
		)
		_append_lore_section(lines, "ITEMS, WEAPONS & GADGETS", str(lore.get("items", "")))
		_append_lore_section(lines, "ENEMIES & FACTIONS", str(lore.get("enemies", "")))
		var protag_block: String = EntityRegistryCls.format_protagonists_for_prompt(lore)
		if not protag_block.is_empty():
			_append_lore_section(lines, "PROTAGONIST", protag_block)
		else:
			_append_lore_section(
				lines, "PROTAGONIST & MECHANICS", str(lore.get("protagonist", ""))
			)
		_append_lore_section(
			lines, "GAMEPLAY MECHANICS", str(lore.get("gameplay_mechanics", ""))
		)
		_append_lore_section(lines, "CHAPTER MISSION", str(lore.get("mission", "")))
		_append_lore_section(
			lines,
			"EXISTING STORY / MISSION DRAFT",
			str(lore.get("story_mission", ""))
		)
		_append_lore_section(lines, "TONE & CONSTRAINTS", str(lore.get("tone_constraints", "")))
		_append_lore_section(
			lines,
			"REGISTERED ENTITIES",
			EntityRegistryCls.format_entities_for_prompt(lore)
		)
		_append_lore_section(
			lines,
			"ФОРМУЛА И ХОДЫ ПРОППА" if is_ru else "PROPP FORMULA & MOVE OUTLINE",
			propp_block
		)

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % framework_id
			if not subtype.is_empty():
				fw_line += " — %s" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("APPROVED BEAT SEQUENCE:")
		lines.append(_format_beats_block(beats_rows, lang, include_beat_examples))

		if not backtracking_mods.is_empty():
			lines.append("")
			lines.append("BACKTRACKING RULES APPLIED (#31):")
			for mod_text: String in backtracking_mods:
				lines.append("- " + mod_text)

		lines.append("")
		var full_out_fmt: String = (
			"OUTPUT FORMAT:\n"
			+ "1. Write a connected playable level/story treatment covering every beat in order.\n"
			+ "2. Explicitly mark transitions with **BUT** and **THEREFORE** between beats.\n"
			+ "3. End with a concise pacing & player-agency summary."
		)
		if _beats_have_explicit_links(beats_rows):
			full_out_fmt += (
				"\n4. Honor every explicit outgoing branch choice, condition, and target beat "
				+ "listed under linked beats."
			)
		lines.append(full_out_fmt)

		var sys_str: String = "\n\n".join(sys_parts)
		var user_str: String = "\n".join(lines)
		var combined: String = "=== SYSTEM ===\n%s\n\n=== USER ===\n%s" % [sys_str, user_str]
		return {
			"system": sys_str,
			"user": user_str,
			"combined_preview": combined
		}

	## Builds a Fountain-formatted screenplay drafting prompt for a single chapter beat.
	static func build_screenplay_beat_prompt(
		beat: Dictionary,
		chapter_title: String,
		bible: Dictionary,
		existing_script: String,
		lang: String = "en",
		chapter_propp: Dictionary = {},
		craft_lens_id: String = "",
		include_beat_examples: bool = false,
		chapter_context: Dictionary = {}
	) -> Dictionary:
		var target_lang: String = "Russian" if lang == "ru" else "English"
		var is_ru: bool = (lang == "ru")
		var propp_src: Variant = chapter_propp if not chapter_propp.is_empty() else bible.get("propp")
		var arch_block: String = _format_propp_archetypes_block(
			bible.get("propp_archetypes"), lang
		)
		var propp_block: String = _format_propp_formula_block(propp_src, lang)
		var fw_id: String = str(chapter_context.get("framework_id", "")).strip_edges()
		var subtype: String = str(chapter_context.get("subtype", "")).strip_edges()
		var draft_mode: String = str(
			chapter_context.get("draft_mode", "replace")
		).to_lower().strip_edges()
		var sys_parts: Array[String] = [
			"You are a senior game screenwriter writing Fountain screenplay scenes in %s."
			% target_lang,
			"FORMAT RULES:\n"
			+ "- Output clean Fountain format (INT./EXT. scene headings, crisp action lines, "
			+ "UPPERCASE character cues, concise playable dialogue).\n"
			+ "- Do not wrap output in markdown code fences.\n"
			+ "- Keep action visual, playable, and tightly focused on this single beat.",
			"CAUSALITY RULE (Stone & Parker): NEVER connect scenes with 'and then'. "
			+ "Link the previous beat, this target beat, and the next beat via explicit "
			+ "IF -> BUT -> THEREFORE causality:\n"
			+ "- IF [carryover action or state from the previous beat],\n"
			+ "- BUT [friction, complication, reversal, or obstacle in this target beat],\n"
			+ "- THEREFORE [consequence that propels the player into the next beat]."
		]
		if not fw_id.is_empty():
			_append_framework_system_rule(sys_parts, fw_id, subtype, lang)
		if not arch_block.is_empty() or not propp_block.is_empty():
			_append_framework_system_rule(sys_parts, "propp", "", lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)
		sys_parts.append(get_anti_slop_rules(lang))
		if bool(bible.get("strict_user_lore", false)):
			var strict_msg: String = (
				"STRICT USER LORE CONSTRAINT: Honor the Game Bible facts below. "
				+ "Do not invent new factions or lore unless needed for staging."
			)
			if not arch_block.is_empty():
				strict_msg += (
					" Cast ONLY the bound Propp character archetypes and Game Bible characters; "
					+ "do NOT invent extra characters."
				)
			sys_parts.append(strict_msg)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		_append_lore_section(lines, "CHAPTER", chapter_title)
		_append_lore_section(lines, "WORLD & SETTING", str(bible.get("world", "")))
		_append_lore_section(lines, "CHARACTERS", str(bible.get("characters", "")))
		_append_lore_section(
			lines,
			"АРХЕТИПЫ ПЕРСОНАЖЕЙ ПРОППА" if is_ru else "PROPP CHARACTER ARCHETYPES",
			arch_block
		)
		_append_lore_section(lines, "ITEMS, WEAPONS & GADGETS", str(bible.get("items", "")))
		_append_lore_section(lines, "ENEMIES & FACTIONS", str(bible.get("enemies", "")))
		var protag_block: String = EntityRegistryCls.format_protagonists_for_prompt(bible)
		if not protag_block.is_empty():
			_append_lore_section(lines, "PROTAGONIST", protag_block)
		else:
			_append_lore_section(
				lines, "PROTAGONIST & MECHANICS", str(bible.get("protagonist", ""))
			)
		_append_lore_section(
			lines, "GAMEPLAY MECHANICS", str(bible.get("gameplay_mechanics", ""))
		)
		_append_lore_section(lines, "CHAPTER MISSION", str(chapter_context.get("mission", "")))
		_append_lore_section(lines, "TONE & CONSTRAINTS", str(bible.get("tone_constraints", "")))
		_append_lore_section(
			lines,
			"REGISTERED ENTITIES",
			EntityRegistryCls.format_entities_for_prompt(bible)
		)
		_append_lore_section(
			lines,
			"ФОРМУЛА И ХОДЫ ПРОППА" if is_ru else "PROPP FORMULA & MOVE OUTLINE",
			propp_block
		)

		if not fw_id.is_empty() and fw_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % fw_id
			if not subtype.is_empty():
				fw_line += " — %s" % subtype
			lines.append(fw_line)
			lines.append("")

		var bt_mods_var: Variant = chapter_context.get("backtracking_mods")
		if bt_mods_var is Array:
			var bt_mods: Array = bt_mods_var
			var clean_mods: Array[String] = []
			for m_var: Variant in bt_mods:
				var m_str: String = str(m_var).strip_edges()
				if not m_str.is_empty():
					clean_mods.append(m_str)
			if not clean_mods.is_empty():
				lines.append("BACKTRACKING RULES APPLIED (#31):")
				for mod_text: String in clean_mods:
					lines.append("- " + mod_text)
				lines.append("")

		var story_excerpt: String = _cap_prompt_text(
			str(chapter_context.get("story_text", "")), 1800
		)
		_append_lore_section(lines, "CHAPTER TREATMENT EXCERPT (STAGE 3)", story_excerpt)

		var incoming_var: Variant = chapter_context.get("incoming_beats")
		if incoming_var is Array and not (incoming_var as Array).is_empty():
			var incoming_summary: String = _format_branch_neighbors(
				incoming_var as Array, lang, true
			)
			_append_lore_section(
				lines, "INCOMING BRANCH PREDECESSORS (lead into this scene)", incoming_summary
			)
		else:
			var prev_summary: String = _format_neighbor_beat(
				chapter_context.get("prev_beat"), lang
			)
			_append_lore_section(lines, "PREVIOUS BEAT (leads into this scene)", prev_summary)

		if not fw_id.is_empty() and fw_id.to_lower() != "none":
			var fw_line: String = "MACRO FRAMEWORK: %s" % fw_id
			if not subtype.is_empty():
				fw_line += " — %s" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append("TARGET BEAT:")
		lines.append(_format_beats_block([beat], lang, include_beat_examples))

		var outgoing_var: Variant = chapter_context.get("outgoing_beats")
		if outgoing_var is Array and not (outgoing_var as Array).is_empty():
			var outgoing_summary: String = _format_branch_neighbors(
				outgoing_var as Array, lang, false
			)
			if not outgoing_summary.is_empty():
				lines.append("")
				_append_lore_section(
					lines,
					"OUTGOING BRANCH TARGETS (this scene must set up choices for)",
					outgoing_summary
				)
		else:
			var next_summary: String = _format_neighbor_beat(
				chapter_context.get("next_beat"), lang
			)
			if not next_summary.is_empty():
				lines.append("")
				_append_lore_section(lines, "NEXT BEAT (this scene must set up)", next_summary)
		var clean_existing: String = existing_script.strip_edges()
		if not clean_existing.is_empty():
			lines.append("")
			if draft_mode == "append":
				lines.append(
					"EXISTING DRAFT PREFIX FOR THIS BEAT "
					+ "(continue from the end; do NOT repeat lines above):"
				)
			else:
				lines.append(
					"EXISTING DRAFT FOR THIS BEAT "
					+ "(rewrite and polish into one complete scene):"
				)
			lines.append(clean_existing)
		lines.append("")
		if not clean_existing.is_empty() and draft_mode == "append":
			lines.append(
				"TASK: Continue the Fountain screenplay scene from where the existing draft ends. "
				+ "Output ONLY the new continuation lines without repeating the existing prefix."
			)
		elif not clean_existing.is_empty():
			lines.append(
				"TASK: Write a complete, polished Fountain screenplay scene for this beat "
				+ "replacing the draft above. Do not duplicate scenes. Include concrete staging, "
				+ "environmental storytelling, and player-facing interaction."
			)
		else:
			lines.append(
				"TASK: Write the Fountain screenplay scene for this beat only. "
				+ "Include concrete staging, environmental storytelling, "
				+ "and player-facing interaction."
			)
		return {
			"system": "\n\n".join(sys_parts),
			"user": "\n".join(lines)
		}

	## Truncates prompt excerpt text to `max_chars` to stay within local model context budgets.
	static func _cap_prompt_text(text: String, max_chars: int) -> String:
		var clean: String = text.strip_edges()
		if max_chars <= 0 or clean.length() <= max_chars:
			return clean
		return clean.substr(0, maxi(1, max_chars - 3)).strip_edges() + "..."

	## Formats a neighboring beat dict or string into a bounded prompt summary line.
	static func _format_neighbor_beat(
		neighbor_var: Variant,
		lang: String,
		excerpt_budget: int = 600
	) -> String:
		if neighbor_var is String:
			return _cap_prompt_text(str(neighbor_var), excerpt_budget)
		if not (neighbor_var is Dictionary):
			return ""
		var nb: Dictionary = neighbor_var
		if nb.is_empty():
			return ""
		var nb_line: String = _format_beats_block([nb], lang)
		var excerpt: String = _cap_prompt_text(str(nb.get("excerpt", "")), excerpt_budget)
		if not excerpt.is_empty():
			return "%s\nScene Excerpt:\n%s" % [nb_line, excerpt]
		return nb_line

	## Formats bounded incoming or outgoing branch neighbor entries for screenplay prompts.
	static func _format_branch_neighbors(
		neighbors: Array,
		lang: String,
		is_incoming: bool
	) -> String:
		if neighbors.is_empty():
			return ""
		var shown_count: int = mini(neighbors.size(), MAX_BRANCH_NEIGHBORS)
		var per_excerpt: int = maxi(160, int(600 / maxi(1, shown_count)))
		var blocks: Array[String] = []
		for idx: int in range(shown_count):
			var nb_var: Variant = neighbors[idx]
			if not (nb_var is Dictionary):
				continue
			var nb: Dictionary = nb_var
			var label: String = str(nb.get("link_label", "")).strip_edges()
			var cond: String = str(nb.get("link_condition", "")).strip_edges()
			var edge_parts: Array[String] = []
			if not label.is_empty():
				edge_parts.append("\"%s\"" % label)
			if not cond.is_empty():
				edge_parts.append("[if %s]" % cond)
			var prefix: String = "From Branch" if is_incoming else "Choice Branch"
			var header: String = (
				"- %s %s:" % [prefix, " ".join(edge_parts)]
				if not edge_parts.is_empty() else "- %s:" % prefix
			)
			var body: String = _format_neighbor_beat(nb, lang, per_excerpt)
			if not body.is_empty():
				blocks.append("%s\n  %s" % [header, body.replace("\n", "\n  ")])
		if neighbors.size() > shown_count:
			blocks.append("... (+%d more branch neighbor(s) omitted)" % (neighbors.size() - shown_count))
		return _cap_prompt_text("\n".join(blocks), MAX_BRANCH_SECTION_CHARS)

	## Returns true when any beat dictionary in `beats` carries at least one explicit outgoing link.
	static func _beats_have_explicit_links(beats: Array[Dictionary]) -> bool:
		for row: Dictionary in beats:
			var links_var: Variant = row.get("links")
			if links_var is Array:
				for item_var: Variant in (links_var as Array):
					if item_var is Dictionary:
						var t_str: String = str((item_var as Dictionary).get("target", "")).strip_edges()
						if not t_str.is_empty():
							return true
		return false

	## Appends framework-specific narrative structure instructions to `sys_parts`.
	static func _append_framework_system_rule(
		sys_parts: Array[String],
		framework_id: String,
		subtype: String,
		lang: String = "en"
	) -> void:
		var fw_dict: Dictionary = DataStore.frameworks_data
		if fw_dict.is_empty():
			fw_dict = DataStore._get_cached_json("frameworks_data", "frameworks.json")
		var compiled: String = FrameworkCompilerCls.compile_framework_rule(
			fw_dict,
			framework_id,
			subtype,
			lang
		)
		if not compiled.is_empty():
			sys_parts.append(compiled)

	## Builds localized Vladimir Propp structuralist rules grounded in `DataStore.propp_data`.
	static func _build_propp_system_rule(subtype: String, lang: String) -> String:
		var is_ru: bool = (lang == "ru")
		var rule: String = ""
		if is_ru:
			rule = (
				"МАКРОСТРУКТУРА — МОРФОЛОГИЯ ВЛАДИМИРА ПРОППА (31 ФУНКЦИЯ И 7 АРХЕТИПОВ): "
				+ "Трактуй каждую функцию Проппа как инвариантное сюжетное действие. "
				+ "Сохраняй причинно-следственные пары (γδ Запрет→Нарушение, ηθ Подвох→Пособничество, "
				+ "D-E-F Испытание дарителя→Реакция→Волшебное средство, H-I Борьба→Победа, "
				+ "Pr-Rs Погоня→Спасение, M-N Трудная задача→Решение). "
				+ "Соблюдай границы ходов (Move), повторы/утроение (×N), точные подтипы функций "
				+ "и распределяй действия строго по сферам 7 архетипов персонажей."
			)
			if not subtype.is_empty():
				rule += " Фокус структурной фазы: %s." % subtype
		else:
			rule = (
				"MACRO FRAMEWORK — VLADIMIR PROPP'S MORPHOLOGY (31 FUNCTIONS & 7 ARCHETYPES): "
				+ "Treat every Propp function as an invariant narrative action. "
				+ "Preserve paired cause-effect chains (γδ Interdiction→Violation, "
				+ "ηθ Trickery→Complicity, D-E-F Donor Test→Reaction→Magical Agent, "
				+ "H-I Struggle→Victory, Pr-Rs Pursuit→Rescue, M-N Task→Solution). "
				+ "Honor move boundaries, trebling/repetition counts (×N), exact function "
				+ "subtypes, and assign actions strictly to the 7 character archetype spheres."
			)
			if not subtype.is_empty():
				rule += " Structural Phase Focus: %s." % subtype
		return rule

	## Formats bound Propp character archetypes enriched with localized catalog role summaries.
	static func _format_propp_archetypes_block(arch_var: Variant, lang: String) -> String:
		if not (arch_var is Dictionary):
			return ""
		var arch: Dictionary = arch_var
		var is_ru: bool = (lang == "ru")
		var catalog: Dictionary = _index_propp_archetypes(DataStore.propp_data)
		var fallbacks: Dictionary = {
			"hero": ["Герой", "Hero"],
			"villain": ["Вредитель", "Villain"],
			"donor": ["Даритель", "Donor"],
			"helper": ["Помощник", "Helper"],
			"princess": ["Царевна и её отец", "Princess & Father"],
			"dispatcher": ["Отправитель", "Dispatcher"],
			"false_hero": ["Ложный герой", "False Hero"]
		}
		var out: Array[String] = []
		for key: String in [
			"hero", "villain", "donor", "helper", "princess", "dispatcher", "false_hero"
		]:
			var bound: String = str(arch.get(key, "")).strip_edges()
			if bound.is_empty():
				continue
			var meta_var: Variant = catalog.get(key)
			var meta: Dictionary = meta_var if meta_var is Dictionary else {}
			var fb_pair: Array = fallbacks.get(key, [key, key])
			var role_lbl: String = str(
				meta.get("name_ru" if is_ru else "name", fb_pair[0 if is_ru else 1])
			).strip_edges()
			var role_desc: String = str(meta.get("role_ru" if is_ru else "role", "")).strip_edges()
			if not role_desc.is_empty():
				out.append("- %s: %s (%s)" % [role_lbl, bound, role_desc])
			else:
				out.append("- %s: %s" % [role_lbl, bound])
		return "\n".join(out)

	## Indexes `propp_data["archetypes"]` by archetype ID.
	static func _index_propp_archetypes(propp_data: Dictionary) -> Dictionary:
		var idx: Dictionary = {}
		var arr_var: Variant = propp_data.get("archetypes")
		if arr_var is Array:
			for item_var: Variant in arr_var:
				if item_var is Dictionary:
					var d: Dictionary = item_var
					var aid: String = str(d.get("id", "")).strip_edges()
					if not aid.is_empty():
						idx[aid] = d
		return idx

	## Formats a chapter's structured Propp formula and move-by-move function outline.
	static func _format_propp_formula_block(propp_var: Variant, lang: String) -> String:
		if not (propp_var is Dictionary):
			return ""
		var propp: Dictionary = propp_var
		var is_ru: bool = (lang == "ru")
		var formula_str: String = str(propp.get("formula_string", "")).strip_edges()
		var moves_var: Variant = propp.get("moves")
		var moves: Array = moves_var if moves_var is Array else []
		var toks_var: Variant = propp.get("tokens")
		var toks: Array = toks_var if toks_var is Array else []
		if formula_str.is_empty() and moves.is_empty() and toks.is_empty():
			return ""
		var lines: Array[String] = []
		if not formula_str.is_empty():
			lines.append("%s: %s" % ["Формула" if is_ru else "Formula", formula_str])
		if not moves.is_empty():
			for mv_var: Variant in moves:
				if not (mv_var is Dictionary):
					continue
				var mv: Dictionary = mv_var
				lines.append("%s:" % str(mv.get("label", "Move")).strip_edges())
				var m_toks_var: Variant = mv.get("tokens")
				if m_toks_var is Array:
					for t_var: Variant in m_toks_var:
						if t_var is Dictionary:
							lines.append("  - %s" % _format_propp_token_prompt_line(t_var))
		elif not toks.is_empty():
			for t_var: Variant in toks:
				if t_var is Dictionary:
					lines.append("- %s" % _format_propp_token_prompt_line(t_var))
		return "\n".join(lines)

	## Formats one Propp token line (`raw (×N) — name: subtype_desc`) for AI prompt injection.
	static func _format_propp_token_prompt_line(tok: Dictionary) -> String:
		var raw_s: String = str(tok.get("raw", "")).strip_edges()
		var name_s: String = str(tok.get("name", "")).strip_edges()
		var sub_s: String = str(tok.get("subtype_desc", "")).strip_edges()
		var rep: int = int(tok.get("repeat", 1))
		var rep_tag: String = " (×%d)" % rep if rep > 1 else ""
		if not sub_s.is_empty():
			return "%s%s — %s: %s" % [raw_s, rep_tag, name_s, sub_s]
		return "%s%s — %s" % [raw_s, rep_tag, name_s]

	## Appends a labeled lore block to `lines` when non-empty.
	static func _append_lore_section(lines: Array[String], header: String, body: String) -> void:
		var clean: String = body.strip_edges()
		if clean.is_empty():
			return
		lines.append("%s:" % header)
		lines.append(clean)
		lines.append("")

	## Appends resolved Formalist/Shklovsky craft lens directives to `sys_parts` when active.
	static func _append_craft_lens_rule(
		sys_parts: Array[String],
		craft_lens_id: String,
		lang: String
	) -> void:
		var block: String = resolve_craft_lens_block(craft_lens_id, lang)
		if not block.is_empty():
			sys_parts.append(block)

	## Formats rolled or matrix beat dictionaries into numbered lines grouped by Act if present.
	static func _format_beats_block(
		beats: Array[Dictionary],
		lang: String,
		include_examples: bool = false
	) -> String:
		var lines: Array[String] = []
		var target_labels: Dictionary = _build_beat_target_labels(beats, lang)
		var current_act: int = -1
		for idx: int in range(beats.size()):
			var row: Dictionary = beats[idx]
			var act_idx: int = int(row.get("act", -1))
			if act_idx >= 0 and act_idx != current_act:
				current_act = act_idx
				if not lines.is_empty():
					lines.append("")
				lines.append("ACT %d:" % (current_act + 1))

			var custom_title: String = str(row.get("custom_title", "")).strip_edges()
			var beat_ids_var: Variant = row.get("beat_ids")
			var labels: Array[String] = []
			var rich_lines: Array[String] = []
			if beat_ids_var is Array:
				var beat_ids_arr: Array = beat_ids_var
				for b_var: Variant in beat_ids_arr:
					var b_id: int = int(b_var)
					if b_id <= 0:
						continue
					var beat_meta: Dictionary = DataStore.get_beat(b_id)
					var title: String = DataStore.get_beat_title(b_id, lang)
					var summary: String = str(
						beat_meta.get("summary_ru" if lang == "ru" else "summary_en", "")
					)
					if summary.is_empty():
						labels.append("#%d %s" % [b_id, title])
					else:
						labels.append("#%d %s (%s)" % [b_id, title, summary])
					if include_examples:
						var rich_ctx: String = CraftLensHelperCls.format_beat_rich_context(
							beat_meta, lang
						)
						if not rich_ctx.is_empty():
							rich_lines.append("   - #%d: %s" % [b_id, rich_ctx])

			var body_str: String = ""
			if not custom_title.is_empty() and not labels.is_empty():
				body_str = "%s [%s]" % [custom_title, " + ".join(labels)]
			elif not custom_title.is_empty():
				body_str = custom_title
			elif not labels.is_empty():
				body_str = " + ".join(labels)
			else:
				body_str = "(Custom Beat)"

			var seq_code: String = str(row.get("seq_code", "")).strip_edges()
			var seq_prefix: String = "[SEQ. %s] " % seq_code if not seq_code.is_empty() else ""
			var row_line: String = "%d. %s%s" % [idx + 1, seq_prefix, body_str]
			var notes: String = (
				str(row.get("synopsis", "")).strip_edges()
				if row.has("synopsis") else str(row.get("notes", "")).strip_edges()
			)
			if not notes.is_empty():
				row_line += " | Designer Note: %s" % notes
			var ent_names_var: Variant = row.get("entity_names")
			if ent_names_var is Array and not (ent_names_var as Array).is_empty():
				var enames: Array[String] = []
				for n_var: Variant in (ent_names_var as Array):
					enames.append(str(n_var))
				row_line += " | Entities: %s" % ", ".join(enames)
			else:
				var ent_slugs_var: Variant = row.get("entity_slugs")
				if ent_slugs_var is Array and not (ent_slugs_var as Array).is_empty():
					var eslugs: Array[String] = []
					for s_var: Variant in (ent_slugs_var as Array):
						eslugs.append("#%s" % str(s_var))
					row_line += " | Entities: %s" % ", ".join(eslugs)
			lines.append(row_line)
			if not rich_lines.is_empty():
				lines.append_array(rich_lines)
			var branch_lines: Array[String] = _format_beat_links_lines(row, target_labels)
			if not branch_lines.is_empty():
				lines.append_array(branch_lines)
		return "\n".join(lines)

	## Builds a lookup from beat link keys (`ch::uid`, `uid`, `seq`, `node_id`) to display labels.
	static func _build_beat_target_labels(beats: Array[Dictionary], lang: String) -> Dictionary:
		var labels: Dictionary = {}
		for row: Dictionary in beats:
			var ch_id: String = str(row.get("chapter_id", "")).strip_edges()
			var uid: String = str(row.get("beat_uid", "")).strip_edges()
			var seq: String = str(row.get("seq_code", "")).strip_edges()
			var title: String = str(row.get("custom_title", "")).strip_edges()
			if title.is_empty():
				var bids_var: Variant = row.get("beat_ids")
				if bids_var is Array and not (bids_var as Array).is_empty():
					var first_id: int = int((bids_var as Array)[0])
					if first_id > 0:
						title = DataStore.get_beat_title(first_id, lang)
			var display: String = ""
			if not seq.is_empty() and not title.is_empty():
				display = "SEQ. %s (%s)" % [seq, title]
			elif not seq.is_empty():
				display = "SEQ. %s" % seq
			elif not title.is_empty():
				display = title
			else:
				display = uid
			if display.is_empty():
				continue
			if not ch_id.is_empty() and not uid.is_empty():
				labels["%s::%s" % [ch_id, uid]] = display
			if not uid.is_empty() and not labels.has(uid):
				labels[uid] = display
			if not seq.is_empty() and not labels.has(seq):
				labels[seq] = display
			if not seq.is_empty() and not uid.is_empty():
				labels["seq_%s_%s" % [seq.to_lower(), uid.to_lower()]] = display
		return labels

	## Formats explicit outgoing branch links under a single beat line.
	static func _format_beat_links_lines(
		row: Dictionary,
		target_labels: Dictionary
	) -> Array[String]:
		var out: Array[String] = []
		var links_var: Variant = row.get("links")
		if not (links_var is Array):
			return out
		var links_arr: Array = links_var
		var cur_ch: String = str(row.get("chapter_id", "")).strip_edges()
		var rendered: int = 0
		var total_valid: int = 0
		for item_var: Variant in links_arr:
			if not (item_var is Dictionary):
				continue
			var link: Dictionary = item_var
			var target_raw: String = str(link.get("target", "")).strip_edges()
			if target_raw.is_empty():
				continue
			total_valid += 1
			if rendered >= MAX_BRANCH_LINKS_PER_BEAT:
				continue
			rendered += 1
			var label: String = str(link.get("label", "")).strip_edges()
			var cond: String = str(link.get("condition", "")).strip_edges()
			var target_disp: String = _resolve_target_display(target_raw, cur_ch, target_labels)
			var parts: Array[String] = ["   -> Branch"]
			if not label.is_empty():
				parts.append(": \"%s\"" % label)
			if not cond.is_empty():
				parts.append(" [if %s]" % cond)
			parts.append(" => %s" % target_disp)
			out.append("".join(parts))
		if total_valid > rendered:
			out.append("   -> ... (+%d more branch(es))" % (total_valid - rendered))
		return out

	## Resolves a link target key into a human-readable SEQ/title string using `target_labels`.
	static func _resolve_target_display(
		target_raw: String,
		cur_ch: String,
		target_labels: Dictionary
	) -> String:
		if target_labels.has(target_raw):
			return str(target_labels.get(target_raw))
		if not cur_ch.is_empty():
			var local_key: String = "%s::%s" % [cur_ch, target_raw]
			if target_labels.has(local_key):
				return str(target_labels.get(local_key))
		if target_raw.contains("::"):
			var sep_idx: int = target_raw.rfind("::")
			var uid_part: String = target_raw.substr(sep_idx + 2).strip_edges()
			if target_labels.has(uid_part):
				return str(target_labels.get(uid_part))
		var lower_key: String = target_raw.to_lower()
		if target_labels.has(lower_key):
			return str(target_labels.get(lower_key))
		return target_raw


## Preloaded Anthropic Claude REST client script.
const ClaudeClientCls = preload("res://scripts/ai/claude_client.gd")

## Preloaded OpenAI and OpenAI-compatible REST client script.
const OpenAIClientCls = preload("res://scripts/ai/openai_client.gd")

## Child client handling local Ollama communication.
var ollama: OllamaClient = OllamaClient.new()

## Child client handling Google AI Studio Gemini REST communication.
var gemini: GeminiClient = GeminiClient.new()

## Child client handling Anthropic Claude REST communication.
var claude: ClaudeClientCls = ClaudeClientCls.new()

## Child client handling OpenAI Chat Completions REST communication.
var openai: OpenAIClientCls = OpenAIClientCls.new()

## Child client handling Custom OpenAI-compatible REST communication.
var custom_openai: OpenAIClientCls = OpenAIClientCls.new()


## Attaches all AI provider child clients and disables idle frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	ollama.name = "OllamaClient"
	gemini.name = "GeminiClient"
	claude.name = "ClaudeClient"
	openai.name = "OpenAIClient"
	custom_openai.name = "CustomOpenAIClient"
	add_child(ollama)
	add_child(gemini)
	add_child(claude)
	add_child(openai)
	add_child(custom_openai)


## Returns active provider identifier (`ollama`, `gemini`, `claude`, `openai`, `custom`).
func get_active_provider() -> String:
	return DataStore.provider


## Sets active provider (`ollama`, `gemini`, `claude`, `openai`, `custom`) in [DataStore].
func set_active_provider(provider: String) -> void:
	DataStore.set_provider(provider)


## Returns active model name for the current provider.
func get_active_model() -> String:
	return DataStore.get_active_model()


## Updates the active model for the currently selected provider.
func set_active_model(model_name: String) -> void:
	var clean_name: String = model_name.strip_edges()
	match get_active_provider():
		"gemini":
			DataStore.gemini_model = clean_name
		"claude":
			DataStore.claude_model = clean_name
		"openai":
			DataStore.openai_model = clean_name
		"custom":
			DataStore.custom_model = clean_name
		_:
			DataStore.ollama_model = clean_name
	DataStore.save_settings()
	Events.provider_changed.emit(DataStore.provider, DataStore.get_active_model())


## Returns true if any AI provider client currently has an active generation stream.
func is_streaming() -> bool:
	return (
		ollama.is_streaming()
		or gemini.is_streaming()
		or claude.is_streaming()
		or openai.is_streaming()
		or custom_openai.is_streaming()
	)


## Builds Stage 1 beat pitch prompts via [PromptBuilder].
func build_beat_pitch_prompt(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	backtracking_mods: Array[String] = [],
	lang: String = "",
	craft_lens_id: String = "",
	include_beat_examples: bool = false
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.build_beat_pitch_prompt(
		beats,
		context,
		framework_id,
		subtype,
		backtracking_mods,
		use_lang,
		craft_lens_id,
		include_beat_examples
	)


## Builds Stage 2 IF -> BUT -> THEREFORE story prompts via [PromptBuilder].
func build_story_prompt(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	use_aristotle: bool = false,
	backtracking_mods: Array[String] = [],
	pitch_notes: String = "",
	lang: String = "",
	craft_lens_id: String = "",
	include_beat_examples: bool = false
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.build_story_prompt(
		beats,
		context,
		framework_id,
		subtype,
		use_aristotle,
		backtracking_mods,
		pitch_notes,
		use_lang,
		craft_lens_id,
		include_beat_examples
	)


## Streams Stage 1 beat pitch generation using the active AI provider.
func pitch_beats(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	backtracking_mods: Array[String] = [],
	lang: String = "",
	craft_lens_id: String = "",
	include_beat_examples: bool = false
) -> void:
	var prompts: Dictionary = build_beat_pitch_prompt(
		beats,
		context,
		framework_id,
		subtype,
		backtracking_mods,
		lang,
		craft_lens_id,
		include_beat_examples
	)
	Events.generation_started.emit("pitch")
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.7
	)


## Streams Stage 2 causal story generation using the active AI provider.
func generate_story(
	beats: Array[Dictionary],
	context: String,
	framework_id: String = "",
	subtype: String = "",
	use_aristotle: bool = false,
	backtracking_mods: Array[String] = [],
	pitch_notes: String = "",
	lang: String = "",
	craft_lens_id: String = "",
	include_beat_examples: bool = false
) -> void:
	var prompts: Dictionary = build_story_prompt(
		beats,
		context,
		framework_id,
		subtype,
		use_aristotle,
		backtracking_mods,
		pitch_notes,
		lang,
		craft_lens_id,
		include_beat_examples
	)
	Events.generation_started.emit("story")
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.75
	)


## Assembles full Stage 3 editable prompt via [PromptBuilder].
func assemble_full_prompt(
	beats_rows: Array[Dictionary],
	lore: Dictionary,
	framework_id: String = "",
	subtype: String = "",
	backtracking_mods: Array[String] = [],
	lang: String = "",
	craft_lens_id: String = "",
	include_beat_examples: bool = false
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.assemble_full_prompt(
		beats_rows,
		lore,
		framework_id,
		subtype,
		backtracking_mods,
		use_lang,
		craft_lens_id,
		include_beat_examples
	)


## Parses Stage 3 edited prompt text into system/user sections with resilient marker matching.
static func parse_stage3_prompt(full_prompt_text: String) -> Dictionary:
	var normalized: String = full_prompt_text.replace("\r\n", "\n").replace("\r", "\n")
	var lines: PackedStringArray = normalized.split("\n")
	var sys_rx: RegEx = RegEx.new()
	var user_rx: RegEx = RegEx.new()
	sys_rx.compile("^=+\\s*SYSTEM\\s*=+$")
	user_rx.compile("^=+\\s*USER\\s*=+$")

	var sys_line_idx: int = -1
	var user_line_idx: int = -1
	for i: int in range(lines.size()):
		var upper_line: String = lines[i].strip_edges().to_upper()
		if sys_line_idx < 0 and sys_rx.search(upper_line) != null:
			sys_line_idx = i
		elif user_line_idx < 0 and user_rx.search(upper_line) != null:
			user_line_idx = i

	if sys_line_idx >= 0 and user_line_idx > sys_line_idx:
		var sys_slice: PackedStringArray = lines.slice(sys_line_idx + 1, user_line_idx)
		var user_slice: PackedStringArray = lines.slice(user_line_idx + 1, lines.size())
		return {
			"system": "\n".join(sys_slice).strip_edges(),
			"user": "\n".join(user_slice).strip_edges(),
			"warning": "",
			"has_markers": true
		}

	var warn_msg: String = (
		"Stage 3 markers out of order (USER before SYSTEM); sending prompt without system rules."
		if (sys_line_idx >= 0 and user_line_idx >= 0 and user_line_idx < sys_line_idx)
		else "Stage 3 markers (=== SYSTEM === / === USER ===) missing; "
		+ "sending prompt without system rules."
	)
	return {
		"system": "",
		"user": normalized.strip_edges(),
		"warning": warn_msg,
		"has_markers": false
	}


## Dispatches a user-edited Stage 3 prompt (parsing `=== SYSTEM ===` / `=== USER ===` markers).
func generate_from_edited_prompt(
	full_prompt_text: String,
	temperature: float = 0.75
) -> void:
	var parsed: Dictionary = parse_stage3_prompt(full_prompt_text)
	var sys_prompt: String = str(parsed.get("system", ""))
	var user_prompt: String = str(parsed.get("user", ""))
	var warn_msg: String = str(parsed.get("warning", ""))

	Events.generation_started.emit("story")
	if not warn_msg.is_empty():
		Events.prompt_warning.emit(warn_msg)
	generate_from_prompts(sys_prompt, user_prompt, temperature)


## Builds Fountain screenplay drafting prompt for a single beat via [PromptBuilder].
func build_screenplay_beat_prompt(
	beat: Dictionary,
	chapter_title: String,
	bible: Dictionary,
	existing_script: String,
	lang: String = "",
	chapter_propp: Dictionary = {},
	craft_lens_id: String = "",
	include_beat_examples: bool = false,
	chapter_context: Dictionary = {}
) -> Dictionary:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	return PromptBuilder.build_screenplay_beat_prompt(
		beat,
		chapter_title,
		bible,
		existing_script,
		use_lang,
		chapter_propp,
		craft_lens_id,
		include_beat_examples,
		chapter_context
	)


## Streams Fountain screenplay drafting for a single beat via the active AI provider.
func draft_screenplay_beat(
	beat: Dictionary,
	chapter_title: String,
	bible: Dictionary,
	existing_script: String,
	lang: String = "",
	chapter_propp: Dictionary = {},
	craft_lens_id: String = "",
	include_beat_examples: bool = false,
	chapter_context: Dictionary = {}
) -> void:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	var prompts: Dictionary = build_screenplay_beat_prompt(
		beat,
		chapter_title,
		bible,
		existing_script,
		use_lang,
		chapter_propp,
		craft_lens_id,
		include_beat_examples,
		chapter_context
	)
	Events.generation_started.emit("screenplay")
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.72
	)


## Dispatches raw system and user prompts to the currently active AI provider.
func generate_from_prompts(
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7
) -> void:
	stop_generation()
	var provider: String = get_active_provider()
	match provider:
		"gemini":
			gemini.start_chat_stream(
				DataStore.get_effective_api_key("gemini"),
				DataStore.gemini_model,
				system_prompt,
				user_prompt,
				temperature
			)
		"claude":
			claude.start_chat_stream(
				DataStore.get_effective_api_key("claude"),
				DataStore.claude_model,
				system_prompt,
				user_prompt,
				temperature,
				DataStore.claude_max_tokens
			)
		"openai":
			openai.start_chat_stream(
				"openai",
				OpenAIClientCls.OPENAI_BASE_URL,
				DataStore.get_effective_api_key("openai"),
				DataStore.openai_model,
				system_prompt,
				user_prompt,
				temperature
			)
		"custom":
			custom_openai.start_chat_stream(
				"custom",
				DataStore.custom_base_url,
				DataStore.get_effective_api_key("custom"),
				DataStore.custom_model,
				system_prompt,
				user_prompt,
				temperature
			)
		_:
			var messages: Array[Dictionary] = []
			if not system_prompt.strip_edges().is_empty():
				messages.append({"role": "system", "content": system_prompt})
			messages.append({"role": "user", "content": user_prompt})
			ollama.start_chat_stream(
				DataStore.ollama_model,
				messages,
				8192,
				temperature
			)


## Stops any active generation stream across all AI provider clients.
func stop_generation() -> void:
	if ollama.is_streaming():
		ollama.stop_stream()
	if gemini.is_streaming():
		gemini.stop_stream()
	if claude.is_streaming():
		claude.stop_stream()
	if openai.is_streaming():
		openai.stop_stream()
	if custom_openai.is_streaming():
		custom_openai.stop_stream()


## Probes local Ollama daemon connectivity and refreshes installed models.
func check_ollama_connection() -> void:
	ollama.check_connection_and_fetch_models()


## Starts streaming `POST /api/pull` for an Ollama model tag.
func pull_ollama_model(model_tag: String) -> void:
	ollama.pull_model(model_tag)


## Cancels an active Ollama model pull stream.
func cancel_ollama_pull() -> void:
	ollama.cancel_pull()


## Requests immediate Ollama VRAM eviction (`keep_alive: 0`).
func evict_ollama_vram() -> void:
	ollama.evict_active_model_from_vram()


## Tests the configured or supplied Google AI Studio API key and model.
func test_gemini_connection(api_key: String = "", model_name: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("gemini") if api_key.is_empty() else api_key
	)
	var use_model: String = DataStore.gemini_model if model_name.is_empty() else model_name
	gemini.test_connection(use_key, use_model)


## Fetches available Gemini models from Google AI Studio using configured or supplied key.
func fetch_gemini_models(api_key: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("gemini") if api_key.is_empty() else api_key
	)
	gemini.fetch_models(use_key)


## Tests the configured or supplied Anthropic Claude API key and model.
func test_claude_connection(api_key: String = "", model_name: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("claude") if api_key.is_empty() else api_key
	)
	var use_model: String = DataStore.claude_model if model_name.is_empty() else model_name
	claude.test_connection(use_key, use_model)


## Tests the configured or supplied OpenAI API key and model.
func test_openai_connection(api_key: String = "", model_name: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("openai") if api_key.is_empty() else api_key
	)
	var use_model: String = DataStore.openai_model if model_name.is_empty() else model_name
	openai.test_connection("openai", OpenAIClientCls.OPENAI_BASE_URL, use_key, use_model)


## Tests the configured or supplied Custom OpenAI-compatible endpoint and model.
func test_custom_connection(
	base_url: String = "",
	api_key: String = "",
	model_name: String = ""
) -> void:
	var use_url: String = DataStore.custom_base_url if base_url.is_empty() else base_url
	var use_key: String = (
		DataStore.get_effective_api_key("custom") if api_key.is_empty() else api_key
	)
	var use_model: String = DataStore.custom_model if model_name.is_empty() else model_name
	custom_openai.test_connection("custom", use_url, use_key, use_model)
