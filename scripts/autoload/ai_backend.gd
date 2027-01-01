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
	const PromptL10nCls = preload("res://scripts/ai/prompt_l10n.gd")
	const ChapterContinuityCls = preload("res://scripts/data/chapter_continuity.gd")
	const TreatmentWindowCls = preload("res://scripts/data/treatment_window.gd")
	const RepairPromptBuilderCls = preload("res://scripts/ai/repair_prompt_builder.gd")

	## Shared Stage 3 prompt section marker labels (English and Russian).
	const MARKER_SYSTEM_EN: String = "SYSTEM"
	const MARKER_USER_EN: String = "USER"
	const MARKER_SYSTEM_RU: String = "СИСТЕМА"
	const MARKER_USER_RU: String = "ПОЛЬЗОВАТЕЛЬ"

	## Builds a bounded single-pass AI repair prompt targeting ONLY failed diagnostic issues.
	static func build_repair_prompt(
		mode: String,
		current_draft: String,
		report: Dictionary,
		context: Dictionary = {},
		lang: String = "en"
	) -> Dictionary:
		return RepairPromptBuilderCls.build_repair_prompt(
			mode, current_draft, report, context, lang
		)

	## Bounds for multi-branch neighbor serialization to stay within local model context budgets.
	const MAX_BRANCH_NEIGHBORS: int = 4
	const MAX_BRANCH_SECTION_CHARS: int = 1400
	const MAX_BRANCH_LINKS_PER_BEAT: int = 8
	## Strict character cap for injected One-Page GDD pillars block in AI prompts.
	const MAX_GDD_PROMPT_CHARS: int = 1200

	## Returns language-matched anti-slop and craft guardrails with Shklovsky's Anti-Slop Principle.
	static func get_anti_slop_rules(lang: String = "en") -> String:
		return CraftLensHelperCls.get_anti_slop_rules(lang)

	## Returns available Formalist and Shklovsky craft lens entries (`id`, `label`) from DataStore.
	static func get_available_craft_lenses(lang: String = "en") -> Array[Dictionary]:
		return CraftLensHelperCls.get_available_craft_lenses(lang)

	## Resolves a Formalist or Shklovsky craft lens ID into 3-5 concise system prompt directives.
	static func resolve_craft_lens_block(lens_id: String, lang: String = "en") -> String:
		return CraftLensHelperCls.resolve_craft_lens_block(lens_id, lang)

	## Resolves canonical backtracking IDs (or legacy EN/RU strings) to target prompt language.
	static func _resolve_backtracking_mods(raw_mods: Variant, lang: String) -> Array[String]:
		return DataStore.resolve_backtracking_mods(raw_mods, lang)

	## Builds Stage 1 system and user prompts to pitch concrete ideas for each rolled beat.
	static func build_beat_pitch_prompt(
		beats: Array[Dictionary],
		context: String,
		framework_id: String = "",
		subtype: String = "",
		backtracking_mods: Array[String] = [],
		lang: String = "en",
		craft_lens_id: String = "",
		include_beat_examples: bool = false,
		lore: Dictionary = {}
	) -> Dictionary:
		var is_ru: bool = (lang == "ru")
		var sys_parts: Array[String] = [PromptL10nCls.pitch_system_role(lang)]
		_append_framework_system_rule(sys_parts, framework_id, subtype, lang)
		var arch_block: String = (
			_format_propp_archetypes_block(lore.get("propp_archetypes"), lang, lore.get("entities"))
			if not lore.is_empty() else ""
		)
		var propp_block: String = (
			_format_propp_formula_block(lore.get("propp"), lang)
			if not lore.is_empty() else ""
		)
		if (
			(not arch_block.is_empty() or not propp_block.is_empty())
			and framework_id.to_lower().strip_edges() != "propp"
		):
			_append_framework_system_rule(sys_parts, "propp", "", lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		lines.append("КОНТЕКСТ ИГРЫ / УРОВНЯ:" if is_ru else "GAME / LEVEL CONTEXT:")
		var default_ctx: String = (
			"Универсальный приключенческий экшен-уровень." if is_ru
			else "General action-adventure level."
		)
		lines.append(
			context.strip_edges() if not context.strip_edges().is_empty() else default_ctx
		)
		lines.append("")

		if not lore.is_empty():
			var protag_block: String = EntityRegistryCls.format_protagonists_for_prompt(lore, lang)
			if not protag_block.is_empty():
				_append_lore_section(
					lines, "ПРОТАГОНИСТ" if is_ru else "PROTAGONIST", protag_block
				)
			_append_lore_section(
				lines,
				"ЗАРЕГИСТРИРОВАННЫЕ СУЩНОСТИ" if is_ru else "REGISTERED ENTITIES",
				EntityRegistryCls.format_entities_for_prompt(
					lore, lang, not protag_block.is_empty()
				)
			)
			_append_lore_section(
				lines,
				"АРХЕТИПЫ ПЕРСОНАЖЕЙ ПРОППА" if is_ru else "PROPP CHARACTER ARCHETYPES",
				arch_block
			)
			_append_lore_section(
				lines,
				"ФОРМУЛА И ХОДЫ ПРОППА" if is_ru else "PROPP FORMULA & MOVE OUTLINE",
				propp_block
			)
			_append_lore_section(
				lines,
				"ОПОРЫ ONE-PAGE GDD" if is_ru else "ONE-PAGE GDD PILLARS",
				_format_one_page_gdd_block(lore.get("one_page_gdd"), lang)
			)

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_hdr: String = "МАКРОСТРУКТУРА" if is_ru else "MACRO FRAMEWORK"
			var fw_line: String = "%s: %s" % [fw_hdr, framework_id]
			if not subtype.is_empty():
				var sub_lbl: String = "Подтип/Архетип" if is_ru else "Subtype/Archetype"
				fw_line += " — %s: %s" % [sub_lbl, subtype]
			lines.append(fw_line)
			lines.append("")

		lines.append(
			"ВЫПАВШАЯ ПОСЛЕДОВАТЕЛЬНОСТЬ БИТОВ ДЛЯ ПИТЧА:" if is_ru
			else "ROLLED BEAT SEQUENCE TO PITCH:"
		)
		lines.append(_format_beats_block(beats, lang, include_beat_examples))

		var resolved_bt: Array[String] = _resolve_backtracking_mods(backtracking_mods, lang)
		if not resolved_bt.is_empty():
			lines.append("")
			lines.append(
				"МОДИФИКАТОРЫ БЭКТРЕКИНГА (Бит #31 активен — вплети их):" if is_ru
				else "BACKTRACKING MODIFIERS (Beat #31 active — weave these in):"
			)
			for mod_text: String in resolved_bt:
				lines.append("- " + mod_text)

		lines.append("")
		lines.append(PromptL10nCls.pitch_task(lang))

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
		var is_ru: bool = (lang == "ru")
		var sys_parts: Array[String] = [
			PromptL10nCls.story_system_role(lang),
			PromptL10nCls.story_causality_rule(lang)
		]
		var use_aristotle_fw: bool = use_aristotle or framework_id.to_lower() == "aristotle"
		if use_aristotle_fw:
			_append_framework_system_rule(sys_parts, "aristotle", subtype, lang)
		elif not framework_id.is_empty() and framework_id.to_lower() != "none":
			_append_framework_system_rule(sys_parts, framework_id, subtype, lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		lines.append("КОНТЕКСТ ИГРЫ / УРОВНЯ:" if is_ru else "GAME / LEVEL CONTEXT:")
		var default_ctx: String = (
			"Универсальный приключенческий экшен-уровень." if is_ru
			else "General action-adventure level."
		)
		lines.append(
			context.strip_edges() if not context.strip_edges().is_empty() else default_ctx
		)
		lines.append("")

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_hdr: String = "МАКРОСТРУКТУРА" if is_ru else "MACRO FRAMEWORK"
			var fw_line: String = "%s: %s" % [fw_hdr, framework_id]
			if not subtype.is_empty():
				fw_line += " (%s)" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append(
			"УТВЕРЖДЁННАЯ ПОСЛЕДОВАТЕЛЬНОСТЬ БИТОВ:" if is_ru else "APPROVED BEAT SEQUENCE:"
		)
		lines.append(_format_beats_block(beats, lang, include_beat_examples))

		var resolved_bt: Array[String] = _resolve_backtracking_mods(backtracking_mods, lang)
		if not resolved_bt.is_empty():
			lines.append("")
			lines.append(
				"ПРИМЕНЁННЫЕ ПРАВИЛА БЭКТРЕКИНГА (#31):" if is_ru
				else "BACKTRACKING RULES APPLIED (#31):"
			)
			for mod_text: String in resolved_bt:
				lines.append("- " + mod_text)

		if not pitch_notes.strip_edges().is_empty():
			lines.append("")
			lines.append(
				"ЗАМЕТКИ ПИТЧА ЭТАПА 1 (ОБЯЗАТЕЛЬНО УЧЕСТЬ):" if is_ru
				else "STAGE 1 PITCH NOTES TO HONOR:"
			)
			lines.append(pitch_notes.strip_edges())

		lines.append("")
		var story_out_fmt: String = PromptL10nCls.story_output_format(lang)
		if _beats_have_explicit_links(beats):
			story_out_fmt += (
				"\n4. Учитывай каждый явный исходящий переход, условие и целевой бит "
				+ "из списка связанных битов."
				if is_ru
				else (
					"\n4. Honor every explicit outgoing branch choice, condition, and target beat "
					+ "listed under linked beats."
				)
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
		var is_ru: bool = (lang == "ru")
		var strict_lore: bool = bool(lore.get("strict_user_lore", false))
		var sys_parts: Array[String] = [
			PromptL10nCls.story_system_role(lang),
			PromptL10nCls.story_causality_rule(lang)
		]
		_append_framework_system_rule(sys_parts, framework_id, subtype, lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)

		var arch_block: String = _format_propp_archetypes_block(
			lore.get("propp_archetypes"), lang, lore.get("entities")
		)
		var propp_block: String = _format_propp_formula_block(lore.get("propp"), lang)
		var prior_continuity: String = ChapterContinuityCls.cap_continuity_text(
			str(lore.get("prior_chapters_continuity", ""))
		)

		if not prior_continuity.is_empty():
			sys_parts.append(
				"CONTINUITY RULE: Continue directly from the prior chapters' outcomes and "
				+ "character states listed in PRIOR CHAPTERS CONTINUITY; do not reset the story "
				+ "or contradict established events."
			)
		if strict_lore:
			var strict_msg: String = PromptL10nCls.strict_lore_story_rule(
				lang, not arch_block.is_empty()
			)
			if not prior_continuity.is_empty():
				strict_msg += (
					" Учитывай все исходы предыдущих глав без противоречий."
					if is_ru
					else " Honor all prior chapter outcomes without contradicting them."
				)
			sys_parts.append(strict_msg)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		_append_lore_section(
			lines, "ГЛАВА" if is_ru else "CHAPTER", str(lore.get("chapter_title", ""))
		)
		_append_lore_section(
			lines, "МИР И СЕТТИНГ" if is_ru else "WORLD & SETTING", str(lore.get("world", ""))
		)
		if not EntityRegistryCls.has_entities_of_type(lore, "character"):
			_append_lore_section(
				lines, "ПЕРСОНАЖИ" if is_ru else "CHARACTERS", str(lore.get("characters", ""))
			)
		_append_lore_section(
			lines,
			"АРХЕТИПЫ ПЕРСОНАЖЕЙ ПРОППА" if is_ru else "PROPP CHARACTER ARCHETYPES",
			arch_block
		)
		if not EntityRegistryCls.has_entities_of_type(lore, "item"):
			_append_lore_section(
				lines,
				"ПРЕДМЕТЫ, ОРУЖИЕ И ГАДЖЕТЫ" if is_ru else "ITEMS, WEAPONS & GADGETS",
				str(lore.get("items", ""))
			)
		if not EntityRegistryCls.has_entities_of_type(lore, "enemy"):
			_append_lore_section(
				lines,
				"ВРАГИ И ФРАКЦИИ" if is_ru else "ENEMIES & FACTIONS",
				str(lore.get("enemies", ""))
			)
		var protag_block: String = EntityRegistryCls.format_protagonists_for_prompt(lore, lang)
		if not protag_block.is_empty():
			_append_lore_section(lines, "ПРОТАГОНИСТ" if is_ru else "PROTAGONIST", protag_block)
		else:
			_append_lore_section(
				lines,
				"ПРОТАГОНИСТ И МЕХАНИКИ" if is_ru else "PROTAGONIST & MECHANICS",
				str(lore.get("protagonist", ""))
			)
		_append_lore_section(
			lines,
			"ГЕЙМПЛЕЙНЫЕ МЕХАНИКИ" if is_ru else "GAMEPLAY MECHANICS",
			str(lore.get("gameplay_mechanics", ""))
		)
		_append_lore_section(
			lines,
			"КОНТЕКСТ ПРЕДЫДУЩИХ ГЛАВ" if is_ru else "PRIOR CHAPTERS CONTINUITY",
			prior_continuity
		)
		_append_lore_section(
			lines, "МИССИЯ ГЛАВЫ" if is_ru else "CHAPTER MISSION", str(lore.get("mission", ""))
		)
		_append_lore_section(
			lines,
			"ТЕКУЩИЙ ЧЕРНОВИК ИСТОРИИ / МИССИИ" if is_ru else "EXISTING STORY / MISSION DRAFT",
			str(lore.get("story_mission", ""))
		)
		_append_lore_section(
			lines,
			"ТОН И ОГРАНИЧЕНИЯ" if is_ru else "TONE & CONSTRAINTS",
			str(lore.get("tone_constraints", ""))
		)
		_append_lore_section(
			lines,
			"ЗАРЕГИСТРИРОВАННЫЕ СУЩНОСТИ" if is_ru else "REGISTERED ENTITIES",
			EntityRegistryCls.format_entities_for_prompt(
				lore, lang, not protag_block.is_empty()
			)
		)
		_append_lore_section(
			lines,
			"ФОРМУЛА И ХОДЫ ПРОППА" if is_ru else "PROPP FORMULA & MOVE OUTLINE",
			propp_block
		)
		_append_lore_section(
			lines,
			"ОПОРЫ ONE-PAGE GDD" if is_ru else "ONE-PAGE GDD PILLARS",
			_format_one_page_gdd_block(lore.get("one_page_gdd"), lang)
		)

		if not framework_id.is_empty() and framework_id.to_lower() != "none":
			var fw_hdr: String = "МАКРОСТРУКТУРА" if is_ru else "MACRO FRAMEWORK"
			var fw_line: String = "%s: %s" % [fw_hdr, framework_id]
			if not subtype.is_empty():
				fw_line += " — %s" % subtype
			lines.append(fw_line)
			lines.append("")

		lines.append(
			"УТВЕРЖДЁННАЯ ПОСЛЕДОВАТЕЛЬНОСТЬ БИТОВ:" if is_ru else "APPROVED BEAT SEQUENCE:"
		)
		lines.append(_format_beats_block(beats_rows, lang, include_beat_examples))

		var resolved_bt: Array[String] = _resolve_backtracking_mods(backtracking_mods, lang)
		if not resolved_bt.is_empty():
			lines.append("")
			lines.append(
				"ПРИМЕНЁННЫЕ ПРАВИЛА БЭКТРЕКИНГА (#31):" if is_ru
				else "BACKTRACKING RULES APPLIED (#31):"
			)
			for mod_text: String in resolved_bt:
				lines.append("- " + mod_text)

		lines.append("")
		var full_out_fmt: String = PromptL10nCls.story_output_format(lang)
		if _beats_have_explicit_links(beats_rows):
			full_out_fmt += (
				"\n4. Учитывай каждый явный исходящий переход, условие и целевой бит "
				+ "из списка связанных битов."
				if is_ru
				else (
					"\n4. Honor every explicit outgoing branch choice, condition, and target beat "
					+ "listed under linked beats."
				)
			)
		lines.append(full_out_fmt)

		var sys_str: String = "\n\n".join(sys_parts)
		var user_str: String = "\n".join(lines)
		var sys_marker: String = MARKER_SYSTEM_RU if is_ru else MARKER_SYSTEM_EN
		var user_marker: String = MARKER_USER_RU if is_ru else MARKER_USER_EN
		var combined: String = (
			"=== %s ===\n%s\n\n=== %s ===\n%s" % [sys_marker, sys_str, user_marker, user_str]
		)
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
		var is_ru: bool = (lang == "ru")
		var propp_src: Variant = chapter_propp if not chapter_propp.is_empty() else bible.get("propp")
		var arch_block: String = _format_propp_archetypes_block(
			bible.get("propp_archetypes"), lang, bible.get("entities")
		)
		var propp_block: String = _format_propp_formula_block(propp_src, lang)
		var prior_continuity: String = ChapterContinuityCls.cap_continuity_text(
			str(chapter_context.get("prior_chapters_continuity", ""))
		)
		var fw_id: String = str(chapter_context.get("framework_id", "")).strip_edges()
		var subtype: String = str(chapter_context.get("subtype", "")).strip_edges()
		var draft_mode: String = str(
			chapter_context.get("draft_mode", "replace")
		).to_lower().strip_edges()
		var sys_parts: Array[String] = [
			PromptL10nCls.screenplay_system_role(lang),
			PromptL10nCls.screenplay_format_rules(lang),
			PromptL10nCls.screenplay_causality_rule(lang)
		]
		if not fw_id.is_empty():
			_append_framework_system_rule(sys_parts, fw_id, subtype, lang)
		if (
			(not arch_block.is_empty() or not propp_block.is_empty())
			and fw_id.to_lower() != "propp"
		):
			_append_framework_system_rule(sys_parts, "propp", "", lang)
		_append_craft_lens_rule(sys_parts, craft_lens_id, lang)
		if not prior_continuity.is_empty():
			sys_parts.append(
				(
					"ПРАВИЛО СВЯЗНОСТИ: Строго соблюдай связность с исходами предыдущих глав "
					+ "из блока КОНТЕКСТ ПРЕДЫДУЩИХ ГЛАВ и плавно продолжай ПРЕДЫДУЩИЙ БИТ."
				)
				if is_ru
				else (
					"CONTINUITY RULE: Maintain strict continuity with prior chapters' outcomes "
					+ "in PRIOR CHAPTERS CONTINUITY and carry forward seamlessly from PREVIOUS BEAT."
				)
			)
		if bool(bible.get("strict_user_lore", false)):
			var strict_sc_msg: String = PromptL10nCls.strict_lore_screenplay_rule(
				lang, not arch_block.is_empty()
			)
			if not prior_continuity.is_empty():
				strict_sc_msg += (
					" Не противоречь исходам предыдущих глав."
					if is_ru
					else " Do not contradict prior chapter outcomes."
				)
			sys_parts.append(strict_sc_msg)
		sys_parts.append(get_anti_slop_rules(lang))

		var lines: Array[String] = []
		_append_lore_section(lines, "ГЛАВА" if is_ru else "CHAPTER", chapter_title)
		_append_lore_section(
			lines, "МИР И СЕТТИНГ" if is_ru else "WORLD & SETTING", str(bible.get("world", ""))
		)
		if not EntityRegistryCls.has_entities_of_type(bible, "character"):
			_append_lore_section(
				lines, "ПЕРСОНАЖИ" if is_ru else "CHARACTERS", str(bible.get("characters", ""))
			)
		_append_lore_section(
			lines,
			"АРХЕТИПЫ ПЕРСОНАЖЕЙ ПРОППА" if is_ru else "PROPP CHARACTER ARCHETYPES",
			arch_block
		)
		if not EntityRegistryCls.has_entities_of_type(bible, "item"):
			_append_lore_section(
				lines,
				"ПРЕДМЕТЫ, ОРУЖИЕ И ГАДЖЕТЫ" if is_ru else "ITEMS, WEAPONS & GADGETS",
				str(bible.get("items", ""))
			)
		if not EntityRegistryCls.has_entities_of_type(bible, "enemy"):
			_append_lore_section(
				lines,
				"ВРАГИ И ФРАКЦИИ" if is_ru else "ENEMIES & FACTIONS",
				str(bible.get("enemies", ""))
			)
		var protag_block: String = EntityRegistryCls.format_protagonists_for_prompt(bible, lang)
		if not protag_block.is_empty():
			_append_lore_section(lines, "ПРОТАГОНИСТ" if is_ru else "PROTAGONIST", protag_block)
		else:
			_append_lore_section(
				lines,
				"ПРОТАГОНИСТ И МЕХАНИКИ" if is_ru else "PROTAGONIST & MECHANICS",
				str(bible.get("protagonist", ""))
			)
		_append_lore_section(
			lines,
			"ГЕЙМПЛЕЙНЫЕ МЕХАНИКИ" if is_ru else "GAMEPLAY MECHANICS",
			str(bible.get("gameplay_mechanics", ""))
		)
		_append_lore_section(
			lines,
			"КОНТЕКСТ ПРЕДЫДУЩИХ ГЛАВ" if is_ru else "PRIOR CHAPTERS CONTINUITY",
			prior_continuity
		)
		_append_lore_section(
			lines,
			"МИССИЯ ГЛАВЫ" if is_ru else "CHAPTER MISSION",
			str(chapter_context.get("mission", ""))
		)
		_append_lore_section(
			lines,
			"ТОН И ОГРАНИЧЕНИЯ" if is_ru else "TONE & CONSTRAINTS",
			str(bible.get("tone_constraints", ""))
		)
		_append_lore_section(
			lines,
			"ЗАРЕГИСТРИРОВАННЫЕ СУЩНОСТИ" if is_ru else "REGISTERED ENTITIES",
			EntityRegistryCls.format_entities_for_prompt(
				bible, lang, not protag_block.is_empty()
			)
		)
		_append_lore_section(
			lines,
			"ФОРМУЛА И ХОДЫ ПРОППА" if is_ru else "PROPP FORMULA & MOVE OUTLINE",
			propp_block
		)
		var gdd_src: Variant = (
			chapter_context.get("one_page_gdd")
			if chapter_context.has("one_page_gdd")
			else bible.get("one_page_gdd")
		)
		_append_lore_section(
			lines,
			"ОПОРЫ ONE-PAGE GDD" if is_ru else "ONE-PAGE GDD PILLARS",
			_format_one_page_gdd_block(gdd_src, lang)
		)

		if not fw_id.is_empty() and fw_id.to_lower() != "none":
			var fw_hdr: String = "МАКРОСТРУКТУРА" if is_ru else "MACRO FRAMEWORK"
			var fw_line: String = "%s: %s" % [fw_hdr, fw_id]
			if not subtype.is_empty():
				fw_line += " — %s" % subtype
			lines.append(fw_line)
			lines.append("")

		var clean_mods: Array[String] = _resolve_backtracking_mods(
			chapter_context.get("backtracking_mods"), lang
		)
		if not clean_mods.is_empty():
			lines.append(
				"ПРИМЕНЁННЫЕ ПРАВИЛА БЭКТРЕКИНГА (#31):" if is_ru
				else "BACKTRACKING RULES APPLIED (#31):"
			)
			for mod_text: String in clean_mods:
				lines.append("- " + mod_text)
			lines.append("")

		var story_excerpt: String = TreatmentWindowCls.extract_beat_aligned_excerpt(
			str(chapter_context.get("story_text", "")),
			1800,
			float(chapter_context.get("beat_progress", -1.0)),
			int(beat.get("act", -1)),
			int(chapter_context.get("act_count", 3))
		)
		_append_lore_section(
			lines,
			"ФРАГМЕНТ ТРИТМЕНТА ГЛАВЫ (ЭТАП 3)" if is_ru else "CHAPTER TREATMENT EXCERPT (STAGE 3)",
			story_excerpt
		)

		var incoming_var: Variant = chapter_context.get("incoming_beats")
		if incoming_var is Array and not (incoming_var as Array).is_empty():
			var incoming_summary: String = _format_branch_neighbors(
				incoming_var as Array, lang, true
			)
			_append_lore_section(
				lines,
				"ВХОДЯЩИЕ ВЕТКИ (подводят к этой сцене)" if is_ru
				else "INCOMING BRANCH PREDECESSORS (lead into this scene)",
				incoming_summary
			)
		else:
			var prev_summary: String = _format_neighbor_beat(
				chapter_context.get("prev_beat"), lang
			)
			_append_lore_section(
				lines,
				"ПРЕДЫДУЩИЙ БИТ (подводит к этой сцене)" if is_ru
				else "PREVIOUS BEAT (leads into this scene)",
				prev_summary
			)

		lines.append("ЦЕЛЕВОЙ БИТ:" if is_ru else "TARGET BEAT:")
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
					"ИСХОДЯЩИЕ ВЕТКИ (эта сцена должна подготовить выборы)" if is_ru
					else "OUTGOING BRANCH TARGETS (this scene must set up choices for)",
					outgoing_summary
				)
		else:
			var next_summary: String = _format_neighbor_beat(
				chapter_context.get("next_beat"), lang
			)
			if not next_summary.is_empty():
				lines.append("")
				_append_lore_section(
					lines,
					"СЛЕДУЮЩИЙ БИТ (к которому должна подвести сцена)" if is_ru
					else "NEXT BEAT (this scene must set up)",
					next_summary
				)
		var clean_existing: String = existing_script.strip_edges()
		if not clean_existing.is_empty():
			lines.append("")
			if draft_mode == "append":
				lines.append(
					"НАЧАЛО ТЕКУЩЕГО ЧЕРНОВИКА ЭТОГО БИТА "
					+ "(продолжи с конца; НЕ повторяй строки выше):" if is_ru
					else "EXISTING DRAFT PREFIX FOR THIS BEAT "
					+ "(continue from the end; do NOT repeat lines above):"
				)
			else:
				lines.append(
					"ТЕКУЩИЙ ЧЕРНОВИК ЭТОГО БИТА "
					+ "(перепиши и отшлифуй в одну цельную сцену):" if is_ru
					else "EXISTING DRAFT FOR THIS BEAT "
					+ "(rewrite and polish into one complete scene):"
				)
			lines.append(clean_existing)
		var steering_note: String = str(chapter_context.get("steering_note", "")).strip_edges()
		if not steering_note.is_empty():
			lines.append("")
			_append_lore_section(
				lines, "WRITER STEERING NOTE (PRIORITY DIRECTION)", steering_note
			)
		lines.append("")
		lines.append(PromptL10nCls.screenplay_task(lang, not clean_existing.is_empty(), draft_mode))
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
		if bool(nb.get("cross_chapter", false)):
			var from_title: String = str(nb.get("from_chapter_title", "")).strip_edges()
			if not from_title.is_empty():
				var ch_tag: String = (
					"[Из главы «%s»] " if lang == "ru" else "[From %s] "
				) % from_title
				nb_line = ch_tag + nb_line
		var excerpt: String = _cap_prompt_text(str(nb.get("excerpt", "")), excerpt_budget)
		if not excerpt.is_empty():
			var exc_lbl: String = "Фрагмент сцены" if lang == "ru" else "Scene Excerpt"
			return "%s\n%s:\n%s" % [nb_line, exc_lbl, excerpt]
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
		var propp_dict: Dictionary = DataStore.propp_data
		if propp_dict.is_empty():
			propp_dict = DataStore._get_cached_json("propp_data", "propp_data.json")
		var compiled: String = FrameworkCompilerCls.compile_framework_rule(
			fw_dict,
			framework_id,
			subtype,
			lang,
			propp_dict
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

	## Formats bound Propp character archetypes enriched with entity details and catalog roles.
	static func _format_propp_archetypes_block(
		arch_var: Variant,
		lang: String,
		entities_var: Variant = null
	) -> String:
		if not (arch_var is Dictionary):
			return ""
		var arch: Dictionary = arch_var
		var is_ru: bool = (lang == "ru")
		var LinksCls: GDScript = preload("res://scripts/data/propp_archetype_links.gd")
		var entity_map: Dictionary = LinksCls.call(&"build_entity_map_from_array", entities_var)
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
			var raw_val: Variant = arch.get(key, "")
			var ent_var: Variant = LinksCls.call(&"resolve_entity", raw_val, entity_map)
			var ent: Dictionary = ent_var if ent_var is Dictionary else {}
			var bound: String = str(LinksCls.call(&"resolve_display_name", raw_val, entity_map))
			if bound.is_empty():
				continue
			if not ent.is_empty():
				var e_role: String = str(ent.get("role", "")).strip_edges()
				var e_sum: String = str(ent.get("summary", "")).strip_edges()
				if not e_role.is_empty():
					bound += " [%s]" % e_role
				if not e_sum.is_empty():
					bound += " — %s" % e_sum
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

	## Formats non-empty `one_page_gdd` design pillars into a bounded prompt block.
	static func _format_one_page_gdd_block(gdd_var: Variant, lang: String) -> String:
		if not (gdd_var is Dictionary):
			return ""
		var gdd: Dictionary = gdd_var
		var is_ru: bool = (lang == "ru")
		var meta_var: Variant = gdd.get("meta")
		var meta: Dictionary = meta_var if meta_var is Dictionary else {}
		var entries: Array[Array] = [
			[str(meta.get("tagline", "")), "Слоган", "Tagline"],
			[str(meta.get("genre", "")), "Жанр", "Genre"],
			[str(meta.get("art_style", "")), "Арт-стиль", "Art Style"],
			[str(gdd.get("executive_pitch", "")), "Краткий питч", "Executive Pitch"],
			[str(gdd.get("core_loop", "")), "Базовый цикл", "Core Loop"],
			[str(gdd.get("mechanics_tools", "")), "Механики и инструменты", "Mechanics & Tools"],
			[str(gdd.get("encounters_boss", "")), "Столкновения и боссы", "Encounters & Bosses"],
			[str(gdd.get("objectives_agency", "")), "Цели и свобода игрока", "Objectives & Agency"]
		]
		var out: Array[String] = []
		for item: Array in entries:
			var val: String = (
				str(item[0]).replace("\r\n", "\n").replace("\n", " ").strip_edges()
			)
			if val.is_empty():
				continue
			out.append("- %s: %s" % [str(item[1] if is_ru else item[2]), val])
		if out.is_empty():
			return ""
		var block: String = "\n".join(out)
		if block.length() > MAX_GDD_PROMPT_CHARS:
			block = block.substr(0, MAX_GDD_PROMPT_CHARS - 3).strip_edges() + "..."
		return block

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
		var is_ru: bool = (lang == "ru")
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
				var act_tpl: String = "АКТ %d:" if is_ru else "ACT %d:"
				lines.append(act_tpl % (current_act + 1))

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
				body_str = "(Пользовательский бит)" if is_ru else "(Custom Beat)"

			var seq_code: String = str(row.get("seq_code", "")).strip_edges()
			var seq_prefix: String = "[SEQ. %s] " % seq_code if not seq_code.is_empty() else ""
			var row_line: String = "%d. %s%s" % [idx + 1, seq_prefix, body_str]
			var notes: String = (
				str(row.get("synopsis", "")).strip_edges()
				if row.has("synopsis") else str(row.get("notes", "")).strip_edges()
			)
			if not notes.is_empty():
				var note_lbl: String = "Заметка дизайнера" if is_ru else "Designer Note"
				row_line += " | %s: %s" % [note_lbl, notes]
			var ent_lbl: String = "Сущности" if is_ru else "Entities"
			var ent_names_var: Variant = row.get("entity_names")
			if ent_names_var is Array and not (ent_names_var as Array).is_empty():
				var enames: Array[String] = []
				for n_var: Variant in (ent_names_var as Array):
					enames.append(str(n_var))
				row_line += " | %s: %s" % [ent_lbl, ", ".join(enames)]
			else:
				var ent_slugs_var: Variant = row.get("entity_slugs")
				if ent_slugs_var is Array and not (ent_slugs_var as Array).is_empty():
					var eslugs: Array[String] = []
					for s_var: Variant in (ent_slugs_var as Array):
						eslugs.append("#%s" % str(s_var))
					row_line += " | %s: %s" % [ent_lbl, ", ".join(eslugs)]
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
			var target_disp: String = _resolve_target_display(target_raw, cur_ch, target_labels)
			if target_disp.is_empty():
				continue
			total_valid += 1
			if rendered >= MAX_BRANCH_LINKS_PER_BEAT:
				continue
			rendered += 1
			var label: String = str(link.get("label", "")).strip_edges()
			var cond: String = str(link.get("condition", "")).strip_edges()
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
		return ""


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

## Last system prompt dispatched through [method generate_from_prompts] (for diagnostics/tests).
var last_system_prompt: String = ""

## Last user prompt dispatched through [method generate_from_prompts] (for diagnostics/tests).
var last_user_prompt: String = ""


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


## Returns active provider identifier (`offline`, `ollama`, `gemini`, `claude`, `openai`, `custom`).
func get_active_provider() -> String:
	return DataStore.provider


## Sets active provider (`offline`, `ollama`, `gemini`, `claude`, `openai`, `custom`) in [DataStore].
func set_active_provider(provider: String) -> void:
	DataStore.set_provider(provider)


## Returns active model name for the current provider.
func get_active_model() -> String:
	return DataStore.get_active_model()


## Updates the active model for the currently selected provider.
func set_active_model(model_name: String) -> void:
	var clean_name: String = model_name.strip_edges()
	match get_active_provider():
		"offline":
			return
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
	include_beat_examples: bool = false,
	lore: Dictionary = {}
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
		include_beat_examples,
		lore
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
	include_beat_examples: bool = false,
	lore: Dictionary = {}
) -> void:
	var prompts: Dictionary = build_beat_pitch_prompt(
		beats,
		context,
		framework_id,
		subtype,
		backtracking_mods,
		lang,
		craft_lens_id,
		include_beat_examples,
		lore
	)
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.7,
		"pitch"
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
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.75,
		"story"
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
	sys_rx.compile(
		"(?i)^=+\\s*(?:%s|%s)\\s*=+$"
		% [PromptBuilder.MARKER_SYSTEM_EN, PromptBuilder.MARKER_SYSTEM_RU]
	)
	user_rx.compile(
		"(?i)^=+\\s*(?:%s|%s)\\s*=+$"
		% [PromptBuilder.MARKER_USER_EN, PromptBuilder.MARKER_USER_RU]
	)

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
		else (
			"Stage 3 markers (=== %s === / === %s === or === %s === / === %s ===) missing; "
			% [
				PromptBuilder.MARKER_SYSTEM_EN,
				PromptBuilder.MARKER_USER_EN,
				PromptBuilder.MARKER_SYSTEM_RU,
				PromptBuilder.MARKER_USER_RU
			]
			+ "sending prompt without system rules."
		)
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

	generate_from_prompts(sys_prompt, user_prompt, temperature, "story")
	if not warn_msg.is_empty() and get_active_provider() != "offline":
		Events.prompt_warning.emit(warn_msg)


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
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.72,
		"screenplay"
	)


## Streams a concise AI continuity recap for `chapter` using the active AI provider.
func summarize_chapter_recap(
	chapter: Dictionary,
	bible: Dictionary,
	beats_rows: Array[Dictionary],
	lang: String = ""
) -> void:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	var prompts: Dictionary = PromptBuilder.ChapterContinuityCls.build_chapter_recap_prompt(
		chapter, bible, beats_rows, use_lang
	)
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.45,
		"recap"
	)


## Returns the safe maximum draft length (in characters) for single-pass AI repair.
func get_repair_max_draft_chars() -> int:
	return PromptBuilder.RepairPromptBuilderCls.get_safe_draft_char_limit(
		get_active_provider(), DataStore.get_effective_ollama_num_ctx()
	)


## Streams a single targeted AI repair pass for failed structural diagnostics.
func repair_draft(
	mode: String,
	current_draft: String,
	report: Dictionary,
	context: Dictionary = {},
	lang: String = ""
) -> void:
	var use_lang: String = DataStore.language if lang.is_empty() else lang
	var prompts: Dictionary = PromptBuilder.build_repair_prompt(
		mode, current_draft, report, context, use_lang
	)
	var stream_mode: String = "repair_screenplay" if mode == "fountain" else "repair_treatment"
	generate_from_prompts(
		str(prompts.get("system", "")),
		str(prompts.get("user", "")),
		0.45,
		stream_mode
	)


## Dispatches raw system and user prompts to the currently active AI provider.
func generate_from_prompts(
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	stream_mode: String = ""
) -> void:
	last_system_prompt = system_prompt
	last_user_prompt = user_prompt
	stop_generation()
	if not stream_mode.is_empty():
		Events.generation_started.emit(stream_mode)
	var provider: String = get_active_provider()
	var eff_temp: float = DataStore.get_effective_temperature(temperature)
	var max_out: int = DataStore.get_effective_max_output_tokens()
	match provider:
		"offline":
			Events.generation_error.emit(Loc.t("ai_offline_mode_error"))
			return
		"gemini":
			gemini.start_chat_stream(
				DataStore.get_effective_api_key("gemini"),
				DataStore.gemini_model,
				system_prompt,
				user_prompt,
				eff_temp,
				max_out
			)
		"claude":
			claude.start_chat_stream(
				DataStore.get_effective_api_key("claude"),
				DataStore.claude_model,
				system_prompt,
				user_prompt,
				eff_temp,
				max_out
			)
		"openai":
			openai.start_chat_stream(
				"openai",
				OpenAIClientCls.OPENAI_BASE_URL,
				DataStore.get_effective_api_key("openai"),
				DataStore.openai_model,
				system_prompt,
				user_prompt,
				eff_temp,
				max_out
			)
		"custom":
			custom_openai.start_chat_stream(
				"custom",
				DataStore.custom_base_url,
				DataStore.get_effective_api_key("custom"),
				DataStore.custom_model,
				system_prompt,
				user_prompt,
				eff_temp,
				max_out
			)
		_:
			var messages: Array[Dictionary] = []
			if not system_prompt.strip_edges().is_empty():
				messages.append({"role": "system", "content": system_prompt})
			messages.append({"role": "user", "content": user_prompt})
			var empty_stops: Array[String] = []
			ollama.start_chat_stream(
				DataStore.ollama_model,
				messages,
				DataStore.get_effective_ollama_num_ctx(),
				eff_temp,
				0.9,
				empty_stops,
				DataStore.ollama_think,
				max_out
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


## Fetches available Claude models from Anthropic using configured or supplied key.
func fetch_claude_models(api_key: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("claude") if api_key.is_empty() else api_key
	)
	claude.fetch_models(use_key)


## Tests the configured or supplied OpenAI API key and model.
func test_openai_connection(api_key: String = "", model_name: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("openai") if api_key.is_empty() else api_key
	)
	var use_model: String = DataStore.openai_model if model_name.is_empty() else model_name
	openai.test_connection("openai", OpenAIClientCls.OPENAI_BASE_URL, use_key, use_model)


## Fetches available OpenAI models using configured or supplied key.
func fetch_openai_models(api_key: String = "") -> void:
	var use_key: String = (
		DataStore.get_effective_api_key("openai") if api_key.is_empty() else api_key
	)
	openai.fetch_models("openai", OpenAIClientCls.OPENAI_BASE_URL, use_key)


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


## Fetches available models from a Custom OpenAI-compatible endpoint.
func fetch_custom_models(base_url: String = "", api_key: String = "") -> void:
	var use_url: String = DataStore.custom_base_url if base_url.is_empty() else base_url
	var use_key: String = (
		DataStore.get_effective_api_key("custom") if api_key.is_empty() else api_key
	)
	custom_openai.fetch_models("custom", use_url, use_key)
