extends RefCounted
## Smoke checks for PR #40 Propp schema, character archetypes, and AI prompts.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ProppFormulaParserCls = preload("res://scripts/ui/propp_formula_parser.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


## Verifies Propp moves/repeats, localized parser/subtypes, schema roundtrip, AI prompts, and GDD.
static func _test_propp_schema_and_prompts_v22(
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var prev_lang: String = str(data_store.get(&"language"))
	var propp_var: Variant = data_store.get(&"propp_data")
	var propp_d: Dictionary = propp_var if propp_var is Dictionary else {}
	var multi_f: String = "Move 1: α A⁹ x3 B⁵ | Move 2: H¹ I¹ W*"
	var p_en: Dictionary = ProppFormulaParserCls.parse(multi_f, {}, propp_d, "en")
	var p_ru: Dictionary = ProppFormulaParserCls.parse(multi_f, {}, propp_d, "ru")
	var moves_en: Array = p_en.get("moves") if p_en.get("moves") is Array else []
	var toks_en: Array = p_en.get("tokens") if p_en.get("tokens") is Array else []
	var ord_en: Array = p_en.get("ordered_beats") if p_en.get("ordered_beats") is Array else []
	var tok1_en: Dictionary = toks_en[1] if toks_en.size() > 1 else {}
	var rep_a9: int = int(tok1_en.get("repeat", 0))
	var sub_en: String = str(tok1_en.get("subtype_desc", ""))
	var toks_ru: Array = p_ru.get("tokens") if p_ru.get("tokens") is Array else []
	var tok1_ru: Dictionary = toks_ru[1] if toks_ru.size() > 1 else {}
	var sub_ru: String = str(tok1_ru.get("subtype_desc", ""))
	check_fn.call(
		bool(p_en.get("valid", false)) and moves_en.size() == 2 and rep_a9 == 3
		and ord_en.size() == toks_en.size() and sub_en.contains("Expulsion")
		and sub_ru.contains("Изгнание"),
		"ProppFormulaParser preserves moves, x3 repeats, ordered_beats, and EN/RU subtypes"
	)

	var subs_en_v: Variant = data_store.call(&"get_framework_subtypes", "propp", "en")
	var subs_ru_v: Variant = data_store.call(&"get_framework_subtypes", "propp", "ru")
	var subs_en: Array = subs_en_v if subs_en_v is Array else []
	var subs_ru: Array = subs_ru_v if subs_ru_v is Array else []
	check_fn.call(
		subs_en.size() >= 6 and subs_ru.size() == subs_en.size(),
		"DataStore.get_framework_subtypes('propp') returns structured EN/RU modes"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project("propp_v22", "Folk Ops", "Ch 1")
	var bible: Dictionary = proj["bible"]
	bible["propp_archetypes"] = {
		"hero": "Gordon Freeman",
		"villain": "Dr. Breen",
		"donor": "Dr. Kleiner",
		"helper": "Alyx Vance",
		"princess": "Eli Vance",
		"dispatcher": "Barney Calhoun",
		"false_hero": "Mossman"
	}
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["framework_id"] = "propp"
	ch0["propp"] = {
		"formula_string": multi_f,
		"moves": p_en.get("moves", []),
		"tokens": p_en.get("tokens", [])
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var n_bible: Dictionary = norm["bible"]
	var n_arch: Dictionary = n_bible.get("propp_archetypes", {})
	var n_ch0: Dictionary = (norm["chapters"] as Array)[0]
	var n_propp: Dictionary = n_ch0.get("propp", {})
	check_fn.call(
		str(n_arch.get("hero", "")) == "Gordon Freeman"
		and str(n_arch.get("false_hero", "")) == "Mossman"
		and str(n_propp.get("formula_string", "")) == multi_f
		and (n_propp.get("moves", []) as Array).size() == 2,
		"ProjectSchema.normalize_project preserves propp_archetypes and chapter propp"
	)

	var merged_lore: Dictionary = n_bible.duplicate(true)
	merged_lore["propp"] = n_propp
	merged_lore["chapter_title"] = "Ch 1"
	var beat_rows: Array[Dictionary] = [{"act": 0, "beat_ids": [11], "notes": "Raid"}]
	var empty_mods: Array[String] = []
	var pr_en_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beat_rows, merged_lore, "propp", "Complication", empty_mods, "en"
	)
	var pr_ru_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beat_rows, merged_lore, "propp", "Завязка конфликта", empty_mods, "ru"
	)
	var pr_en: Dictionary = pr_en_v if pr_en_v is Dictionary else {}
	var pr_ru: Dictionary = pr_ru_v if pr_ru_v is Dictionary else {}
	var sys_en: String = str(pr_en.get("system", ""))
	var usr_en: String = str(pr_en.get("user", ""))
	var sys_ru: String = str(pr_ru.get("system", ""))
	var usr_ru: String = str(pr_ru.get("user", ""))
	check_fn.call(
		sys_en.contains("VLADIMIR PROPP") and not sys_en.contains("Apply 'propp'")
		and usr_en.contains("PROPP CHARACTER ARCHETYPES") and usr_en.contains("Gordon Freeman")
		and usr_en.contains("PROPP FORMULA & MOVE OUTLINE") and usr_en.contains("Move 2"),
		"assemble_full_prompt EN injects Propp rules, archetypes, and move outline"
	)
	check_fn.call(
		sys_ru.contains("МОРФОЛОГИЯ ВЛАДИМИРА ПРОППА")
		and usr_ru.contains("АРХЕТИПЫ ПЕРСОНАЖЕЙ ПРОППА")
		and usr_ru.contains("ФОРМУЛА И ХОДЫ ПРОППА"),
		"assemble_full_prompt RU injects localized Propp rules, archetypes, and move outline"
	)

	var gdd_en: String = ProjectSchemaCls.format_one_page_gdd_markdown(norm, "en")
	var gdd_ru: String = ProjectSchemaCls.format_one_page_gdd_markdown(norm, "ru")
	check_fn.call(
		gdd_en.contains("Propp Character Archetypes") and gdd_en.contains("Gordon Freeman")
		and gdd_en.contains("Propp Formula") and gdd_en.contains("Move 2"),
		"One-Page GDD EN exports Propp archetypes and chapter formula"
	)
	check_fn.call(
		gdd_ru.contains("Архетипы персонажей Проппа") and gdd_ru.contains("Формула Проппа"),
		"One-Page GDD RU exports localized Propp archetypes and chapter formula"
	)
	data_store.set(&"language", prev_lang)
