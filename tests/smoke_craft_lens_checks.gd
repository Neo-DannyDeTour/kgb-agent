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
		if not sys_s.contains("CRAFT LENS"):
			all_ru_ok = false
	check_fn.call(all_ru_ok, "All 4 PromptBuilder methods emit RU anti-slop (no EN clichés) + lens")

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
