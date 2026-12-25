extends RefCounted
## Smoke checks for PR #48 Formalist craft lenses, anti-slop, and beat examples.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")


static func _test_formalist_lenses_and_antislop(
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var craft_lens_cls: GDScript = (
		ResourceLoader.load("res://scripts/ai/craft_lens_helper.gd") as GDScript
	)
	var beats_rows: Array[Dictionary] = [
		{"act": 0, "seq_code": "0100", "beat_ids": [1, 3], "notes": "Safe intro + friction"}
	]
	var single_beat: Dictionary = {"seq_code": "0100", "beat_ids": [1], "notes": "Tutorial beat"}
	var lore: Dictionary = {
		"chapter_title": "Chapter 1", "world": "Flooded depot", "strict_user_lore": true
	}
	var empty_mods: Array[String] = []

	var p1: Dictionary = ai_backend.call(
		&"build_beat_pitch_prompt", beats_rows, "Depot", "", "", empty_mods, "ru",
		"gogol_overcoat", true
	)
	var p2: Dictionary = ai_backend.call(
		&"build_story_prompt", beats_rows, "Depot", "", "", false, empty_mods, "", "ru",
		"formal_method", true
	)
	var p3: Dictionary = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "harmon", "", empty_mods, "ru",
		"shklovsky_screenwriting", true
	)
	var p4: Dictionary = ai_backend.call(
		&"build_screenplay_beat_prompt", single_beat, "Chapter 1", lore, "", "ru", {},
		"shklovsky:ostranenie", true
	)

	var all_ru_ok: bool = true
	for p: Dictionary in [p1, p2, p3, p4]:
		var sys_s: String = str(p.get("system", ""))
		if not sys_s.contains("ПРАВИЛА АНТИ-СЛОПА") or sys_s.contains("neon-lit"):
			all_ru_ok = false
		if not sys_s.contains("ЛИНЗА РЕМЕСЛА") or sys_s.contains("CRAFT LENS"):
			all_ru_ok = false
		if sys_s.contains("Anti-Slop Principle:") or sys_s.contains("STRICT CAUSALITY RULE"):
			all_ru_ok = false
	check_fn.call(
		all_ru_ok,
		"All 4 PromptBuilder methods emit RU anti-slop, RU craft lens, and RU system directives"
	)

	var ru_lenses: Array = craft_lens_cls.call(&"get_available_craft_lenses", "ru")
	var lenses_ru_ok: bool = (ru_lenses.size() >= 9)
	for entry_v: Variant in ru_lenses:
		if entry_v is Dictionary:
			var lbl: String = str((entry_v as Dictionary).get("label", ""))
			if lbl.contains("Shklovsky") or lbl.contains("The Structure of Gogol"):
				lenses_ru_ok = false
	check_fn.call(
		lenses_ru_ok,
		"CraftLensHelper.get_available_craft_lenses('ru') returns localized Russian labels"
	)

	var p1_u: String = str(p1.get("user", ""))
	var p2_u: String = str(p2.get("user", ""))
	var p3_u: String = str(p3.get("user", ""))
	var p4_u: String = str(p4.get("user", ""))
	var p2_s: String = str(p2.get("system", ""))
	var p3_s: String = str(p3.get("system", ""))
	var p4_s: String = str(p4.get("system", ""))
	check_fn.call(
		p1_u.contains("КОНТЕКСТ ИГРЫ / УРОВНЯ:") and not p1_u.contains("GAME / LEVEL CONTEXT:")
		and p2_s.contains("ЕСЛИ -> НО -> ПОЭТОМУ") and p2_u.contains("ФОРМАТ ВЫВОДА:")
		and p3_s.contains("СТРОГОЕ ОГРАНИЧЕНИЕ ЛОРА") and p3_u.contains("МИР И СЕТТИНГ:")
		and p4_s.contains("ПРАВИЛА ФОРМАТА:") and p4_u.contains("ЦЕЛЕВОЙ БИТ:")
		and not p4_u.contains("TARGET BEAT:"),
		"All 4 PromptBuilder methods emit Russian causality rules and section headers in RU mode"
	)

	var prev_lang: String = str(data_store.get(&"language"))
	data_store.set(&"language", "ru")
	var ru_bt: Array = data_store.call(&"get_backtracking_options")
	data_store.set(&"language", prev_lang)
	check_fn.call(
		ru_bt.size() == 14 and str(ru_bt[0]).contains("Добавить новых врагов")
		and not str(ru_bt[0]).contains("Add new enemies"),
		"DataStore.get_backtracking_options() returns 14 Russian options in RU mode"
	)

	var usr3: String = str(p3.get("user", ""))
	check_fn.call(
		usr3.contains("Атом: Tutorial") and usr3.contains("Примеры:") and usr3.contains("Реф:"),
		"Rich beat examples append canonical_atom, RU examples, and game_references"
	)

	var p3_en_plain: Dictionary = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "harmon", "", empty_mods, "en", "none", false
	)
	check_fn.call(
		not str(p3_en_plain.get("user", "")).contains("Atom:")
		and not str(p3_en_plain.get("system", "")).contains("CRAFT LENS"),
		"Default/disabled craft lens and rich beat examples stay omitted"
	)

	var saved_fe: Dictionary = data_store.get(&"formalism_extract") as Dictionary
	var saved_cl: Dictionary = data_store.get(&"craft_lessons") as Dictionary
	data_store.set(&"formalism_extract", {})
	data_store.set(&"craft_lessons", {})
	var degraded: Dictionary = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "none", "", empty_mods, "ru",
		"gogol_overcoat", false
	)
	data_store.set(&"formalism_extract", saved_fe)
	data_store.set(&"craft_lessons", saved_cl)
	check_fn.call(
		str(degraded.get("system", "")).contains("ПРАВИЛА АНТИ-СЛОПА")
		and not str(degraded.get("system", "")).contains("ЛИНЗА РЕМЕСЛА")
		and not str(degraded.get("system", "")).contains("CRAFT LENS"),
		"PromptBuilder degrades cleanly when formalism_extract and craft_lessons are empty"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project("p_lens", "Lens Test")
	var ch0: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	ch0["craft_lens_id"] = "shklovsky:ostranenie"
	ch0["include_beat_examples"] = true
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var norm_ch: Dictionary = ProjectSchemaCls.get_active_chapter(norm)
	check_fn.call(
		str(norm_ch.get("craft_lens_id", "")) == "shklovsky:ostranenie"
		and bool(norm_ch.get("include_beat_examples", false)),
		"ProjectSchema persists craft_lens_id and include_beat_examples per chapter"
	)
