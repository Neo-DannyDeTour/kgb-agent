extends RefCounted
const ALL_TEN_FRAMEWORKS: Array[String] = [
	"campbell", "harmon", "propp", "borges", "booker",
	"vonnegut", "polti", "aristotle", "save_the_cat", "act_structures"
]
## Smoke checks for PR #35 FrameworkPromptCompiler.


static func _test_framework_compiler_all_ten(ai_backend: Node, check_fn: Callable) -> void:
	var beats_rows: Array[Dictionary] = [
		{"act": 0, "row": 0, "col": 0, "beat_ids": [1], "notes": "Harbor ambush"}
	]
	var lore: Dictionary = {"chapter_title": "Ch 1", "world": "Flooded dockyard"}
	var empty_mods: Array[String] = []
	var all_ok: bool = true
	for fw_id: String in ALL_TEN_FRAMEWORKS:
		var stub: String = "Apply '%s' across the beat escalation." % fw_id
		var s1_v: Variant = ai_backend.call(
			&"build_beat_pitch_prompt", beats_rows, "Dockyard", fw_id, "", empty_mods, "en"
		)
		var s2_v: Variant = ai_backend.call(
			&"build_story_prompt", beats_rows, "Dockyard", fw_id, "", false, empty_mods, "", "en"
		)
		var s3_v: Variant = ai_backend.call(
			&"assemble_full_prompt", beats_rows, lore, fw_id, "", empty_mods, "en"
		)
		var s1_d: Dictionary = s1_v if s1_v is Dictionary else {}
		var s2_d: Dictionary = s2_v if s2_v is Dictionary else {}
		var s3_d: Dictionary = s3_v if s3_v is Dictionary else {}
		var s1_sys: String = str(s1_d.get("system", ""))
		var s2_sys: String = str(s2_d.get("system", ""))
		var s3_sys: String = str(s3_d.get("system", ""))
		var ok: bool = (
			s1_sys.contains("MACRO FRAMEWORK —") and not s1_sys.contains(stub)
			and s2_sys.contains("MACRO FRAMEWORK —") and not s2_sys.contains(stub)
			and s3_sys.contains("MACRO FRAMEWORK —") and not s3_sys.contains(stub)
		)
		if not ok:
			all_ok = false
			check_fn.call(false, "Framework '%s' failed grounded prompt compilation" % fw_id)
	check_fn.call(all_ok, "All 10 frameworks compile grounded rules in Stage 1, 2, and 3 prompts")

	var stc_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "save_the_cat", "Midpoint", empty_mods, "en"
	)
	var stc_d: Dictionary = stc_v if stc_v is Dictionary else {}
	var stc_sys: String = str(stc_d.get("system", ""))
	check_fn.call(
		stc_sys.contains("1. Opening Image") and stc_sys.contains("15. Final Image")
		and stc_sys.contains("Snyder Rules (8):")
		and stc_sys.contains("Save the Cat Moment")
		and stc_sys.contains("Laying Pipe"),
		"save_the_cat prompt includes all 15 beats and all 8 Snyder rules"
	)

	var polti_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "polti", "Supplication", empty_mods, "en"
	)
	var polti_d: Dictionary = polti_v if polti_v is Dictionary else {}
	var polti_sys: String = str(polti_d.get("system", ""))
	check_fn.call(
		polti_sys.contains("Focus Subtype: #1 Supplication")
		and polti_sys.contains("Persecutor threatens Suppliant")
		and not polti_sys.contains("#36 Loss of Loved Ones"),
		"polti subtype injects focused situation without dumping all 36"
	)

	var ru_camp_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "campbell",
		"The Call to Adventure", empty_mods, "ru"
	)
	var ru_camp_d: Dictionary = ru_camp_v if ru_camp_v is Dictionary else {}
	var ru_camp_sys: String = str(ru_camp_d.get("system", ""))
	check_fn.call(
		ru_camp_sys.contains("МАКРОСТРУКТУРА — МОНОМИФ КЭМПБЕЛЛА")
		and ru_camp_sys.contains("Фокусный подтип: Этап 1: Зов к приключению")
		and ru_camp_sys.contains("Фаза: Исход")
		and ru_camp_sys.contains("Игровой пример: HL2: G-Man")
		and not ru_camp_sys.contains("MACRO FRAMEWORK —"),
		"Russian campbell subtype uses RU headers, labels, phase, and preserves game example"
	)

	var all_ru_fw_ok: bool = true
	for fw_id: String in ALL_TEN_FRAMEWORKS:
		var ru_v: Variant = ai_backend.call(
			&"assemble_full_prompt", beats_rows, lore, fw_id, "", empty_mods, "ru"
		)
		var ru_d: Dictionary = ru_v if ru_v is Dictionary else {}
		var ru_sys: String = str(ru_d.get("system", ""))
		var ok_ru: bool = (
			ru_sys.contains("МАКРОСТРУКТУРА —")
			and not ru_sys.contains("MACRO FRAMEWORK —")
			and not ru_sys.contains("Snyder Rules")
			and not ru_sys.contains("17 Monomyth Stages:")
			and not ru_sys.contains("36 Dramatic Situations")
		)
		if not ok_ru:
			all_ru_fw_ok = false
			check_fn.call(false, "Russian framework '%s' leaked English headers/labels" % fw_id)
	check_fn.call(
		all_ru_fw_ok,
		"All 10 frameworks emit Russian headers and localized rule bodies in RU mode"
	)

	var ru_polti_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats_rows, lore, "polti", "Supplication", empty_mods, "ru"
	)
	var ru_polti_sys: String = str(
		(ru_polti_v as Dictionary).get("system", "") if ru_polti_v is Dictionary else ""
	)
	check_fn.call(
		ru_polti_sys.contains("Фокусный подтип: #1 Мольба")
		and ru_polti_sys.contains("Динамика:")
		and ru_polti_sys.contains("Роли:")
		and ru_polti_sys.contains("Игровой пример:")
		and not ru_polti_sys.contains("Dynamic:"),
		"Russian polti subtype localizes dynamic, roles, and game_example"
	)

	var sp_plain_v: Variant = ai_backend.call(
		&"build_screenplay_beat_prompt", beats_rows[0], "Ch 1", lore, "", "en"
	)
	var sp_fw_ctx: Dictionary = {"framework_id": "vonnegut", "subtype": "man_in_hole"}
	var sp_fw_v: Variant = ai_backend.call(
		&"build_screenplay_beat_prompt", beats_rows[0], "Ch 1", lore, "", "en", {},
		"none", false, sp_fw_ctx
	)
	var sp_plain: Dictionary = sp_plain_v if sp_plain_v is Dictionary else {}
	var sp_fw: Dictionary = sp_fw_v if sp_fw_v is Dictionary else {}
	check_fn.call(
		not str(sp_plain.get("system", "")).contains("MACRO FRAMEWORK —")
		and str(sp_fw.get("system", "")).contains("KURT VONNEGUT")
		and str(sp_fw.get("system", "")).contains("Man in Hole"),
		"build_screenplay_beat_prompt appends framework rule only when framework_id is provided"
	)


## Verifies Russian Campbell 17-stage handoff parity from FrameworksLessonsTab to BeatSlotDialog.
static func _test_ru_campbell_handoff_parity(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_lang: String = str(data_store.get("language"))
	data_store.set("language", "ru")
	var dlg_res: Resource = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var fw_res: Resource = ResourceLoader.load("res://scenes/tabs/frameworks_lessons_tab.tscn")
	if not (fw_res is PackedScene) or not (dlg_res is GDScript):
		data_store.set("language", prev_lang)
		check_fn.call(false, "frameworks_lessons_tab.tscn or beat_slot_dialog.gd failed to load")
		return
	var dlg_cls: GDScript = dlg_res
	var fw_packed: PackedScene = fw_res
	var fw_tab: Node = fw_packed.instantiate()
	root.add_child(fw_tab)
	var src_node: Node = fw_tab.find_child("FrameworkSubtypeOption", true, false)
	var src_opt: OptionButton = src_node as OptionButton
	var dst_opt: OptionButton = OptionButton.new()
	root.add_child(dst_opt)

	var all_17_match: bool = (src_opt != null and src_opt.item_count == 18)
	if all_17_match:
		for stage_idx: int in range(1, 18):
			var emitted_id: String = str(src_opt.get_item_metadata(stage_idx))
			dlg_cls.call(&"populate_subtypes_for_framework", dst_opt, "campbell", emitted_id)
			if dst_opt.selected != stage_idx + 1:
				all_17_match = false
				break
	check_fn.call(
		all_17_match,
		"RU Campbell handoff preserves exact stage for all 17 stages without resetting to index 0"
	)

	dlg_cls.call(
		&"populate_subtypes_for_framework", dst_opt, "campbell", "Стадия 1: Зов к приключению"
	)
	check_fn.call(
		dst_opt.selected == 2,
		"BeatSlotDialog still resolves legacy Russian 'Стадия' display labels"
	)

	root.remove_child(dst_opt)
	dst_opt.free()
	root.remove_child(fw_tab)
	fw_tab.free()
	data_store.set("language", prev_lang)

