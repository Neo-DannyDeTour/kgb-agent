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
	_test_expanded_craft_corpora(craft_lens_cls, check_fn)


## Verifies all 5 built-in craft corpora enumerate, resolve (<=5 bullets EN/RU), and wire UI.
static func _test_expanded_craft_corpora(
	craft_lens_cls: GDScript,
	check_fn: Callable
) -> void:
	var en_lenses: Array = craft_lens_cls.call(&"get_available_craft_lenses", "en")
	var ru_lenses: Array = craft_lens_cls.call(&"get_available_craft_lenses", "ru")
	var en_ids: Array[String] = []
	var ru_ids: Array[String] = []
	for item_v: Variant in en_lenses:
		if item_v is Dictionary:
			en_ids.append(str((item_v as Dictionary).get("id", "")))
	for item_v: Variant in ru_lenses:
		if item_v is Dictionary:
			ru_ids.append(str((item_v as Dictionary).get("id", "")))

	var required_ids: Array[String] = [
		"none", "gogol_overcoat", "formal_method", "shklovsky_screenwriting",
		"shklovsky:visual_vs_dialogue", "shklovsky:fabula_vs_syuzhet",
		"shklovsky:ostranenie", "shklovsky:montage_collision",
		"shklovsky:obstacle_gag", "shklovsky:tempo_contrast",
		"stranger_things", "stranger_things:1", "stranger_things:2",
		"stranger_things:3", "stranger_things:4",
		"thesis_on_story_notes",
		"lithub_bradbury", "lithub_13_writers", "gaiman_ideas",
		"verducci_11_steps", "pixar_22_rules", "stone_parker_but_therefore",
		"mckee_story", "sorkin_intention_obstacle", "studiobinder_craft"
	]
	var all_listed: bool = (en_ids.size() == ru_ids.size())
	for req_id: String in required_ids:
		if not en_ids.has(req_id) or not ru_ids.has(req_id):
			all_listed = false
	check_fn.call(
		all_listed,
		"CraftLensHelper enumerates all 5 corpora (Formalism, Shklovsky, Stranger Things, "
		+ "Thesis, 9 literature_sites) in EN and RU"
	)

	var all_resolved_ok: bool = true
	for lid: String in required_ids:
		if lid == "none":
			continue
		var blk_en: String = str(craft_lens_cls.call(&"resolve_craft_lens_block", lid, "en"))
		var blk_ru: String = str(craft_lens_cls.call(&"resolve_craft_lens_block", lid, "ru"))
		var cnt_en: int = _count_bullets(blk_en)
		var cnt_ru: int = _count_bullets(blk_ru)
		if not blk_en.begins_with("CRAFT LENS") or not blk_ru.begins_with("ЛИНЗА РЕМЕСЛА"):
			all_resolved_ok = false
		if cnt_en < 3 or cnt_en > 5 or cnt_ru < 3 or cnt_ru > 5 or blk_en == blk_ru:
			all_resolved_ok = false
	var empty_none: String = str(craft_lens_cls.call(&"resolve_craft_lens_block", "none", "en"))
	var empty_unk: String = str(
		craft_lens_cls.call(&"resolve_craft_lens_block", "unknown_lens_xyz", "ru")
	)
	check_fn.call(
		all_resolved_ok and empty_none.is_empty() and empty_unk.is_empty(),
		"CraftLensHelper resolves every lens to 3-5 localized EN/RU directives (<=5) and "
		+ "returns '' for none/unknown"
	)

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		_test_craft_lessons_apply_lens_ui((main_loop as SceneTree).root, check_fn)


## Counts markdown bullet lines (`- `) in a resolved craft lens block.
static func _count_bullets(block: String) -> int:
	var count: int = 0
	for line: String in block.split("\n"):
		if line.begins_with("- "):
			count += 1
	return count


## Verifies FrameworksLessonsTab Craft Lessons Apply-as-Lens button and dropdown selection.
static func _test_craft_lessons_apply_lens_ui(
	root: Node,
	check_fn: Callable
) -> void:
	var events_node: Node = root.get_node_or_null(^"Events")
	if events_node == null:
		return
	var tab_scene: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/frameworks_lessons_tab.tscn") as PackedScene
	)
	if tab_scene == null:
		return
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	tab.call(&"_switch_sub_view", 1, false)

	var emitted_ids: Array[String] = []
	var on_emit: Callable = func(lid: String) -> void:
		emitted_ids.append(lid)
	events_node.connect(&"use_craft_lens_in_studio", on_emit)

	var apply_btn: Button = tab.get(&"_craft_apply_lens_btn") as Button
	var lesson_opt: OptionButton = tab.get(&"_craft_lesson_option") as OptionButton
	var topic_list: ItemList = tab.get(&"_craft_topic_list") as ItemList

	var st_ok: bool = (
		apply_btn != null and not apply_btn.disabled
		and lesson_opt != null and lesson_opt.visible and lesson_opt.item_count >= 5
	)
	tab.call(&"_on_craft_apply_lens_pressed")
	lesson_opt.select(2)
	tab.call(&"_on_craft_apply_lens_pressed")

	tab.call(&"_display_craft_topic", 1)
	var thesis_ok: bool = not apply_btn.disabled and not lesson_opt.visible
	tab.call(&"_on_craft_apply_lens_pressed")

	var site_idx: int = mini(2, topic_list.item_count - 1)
	tab.call(&"_display_craft_topic", site_idx)
	tab.call(&"_on_craft_apply_lens_pressed")

	events_node.disconnect(&"use_craft_lens_in_studio", on_emit)

	var bsd_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd") as GDScript
	var opt: OptionButton = OptionButton.new()
	root.add_child(opt)
	bsd_cls.call(&"populate_craft_lens_dropdown", opt, "stranger_things:2")
	bsd_cls.call(&"select_craft_lens_by_id", opt, "stranger_things:2")
	var picked_st2: String = str(opt.get_item_metadata(opt.selected))
	bsd_cls.call(&"select_craft_lens_by_id", opt, "stone_parker_but_therefore")
	var picked_sp: String = str(opt.get_item_metadata(opt.selected))
	root.remove_child(opt)
	opt.free()

	root.remove_child(tab)
	tab.free()

	check_fn.call(
		st_ok and thesis_ok
		and emitted_ids.size() == 4
		and emitted_ids[0] == "stranger_things"
		and emitted_ids[1] == "stranger_things:2"
		and emitted_ids[2] == "thesis_on_story_notes"
		and emitted_ids[3] == "lithub_bradbury"
		and picked_st2 == "stranger_things:2"
		and picked_sp == "stone_parker_but_therefore",
		"FrameworksLessonsTab Craft Lessons Apply Lens emits lens IDs and Beat Studio selects them"
	)
