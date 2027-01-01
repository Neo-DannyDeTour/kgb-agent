## Headless test suite for canonical backtracking IDs, hidden-panel retention, and craft lens routing.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const BACKTRACKING_ID_META: StringName = &"backtracking_mod_id"

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("=== Backtracking Canonical IDs & Craft Lens Routing Test Suite ===")
	_run_all_tests()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	var ai: Node = root.get_node_or_null(^"AIBackend")
	var ev: Node = root.get_node_or_null(^"Events")
	_check(ds != null and ai != null and ev != null, "Autoloads DataStore, AIBackend, Events ready")
	if ds == null or ai == null or ev == null:
		return
	var saved_lang: String = str(ds.get(&"language"))
	var saved_split: bool = bool(ds.get(&"split_view_enabled"))
	_test_datastore_helpers(ds)
	_test_prompt_builders(ai)
	_test_narrative_export_resolution()
	_test_beat_studio_bilingual_and_hidden_panel(ds, ev)
	_test_main_lazy_mount_craft_lens(ds, ev)
	ds.set(&"language", saved_lang)
	ds.set(&"split_view_enabled", saved_split)


func _test_datastore_helpers(ds: Node) -> void:
	var en_opts: Array[String] = ds.call(&"get_backtracking_options", "en")
	var ru_opts: Array[String] = ds.call(&"get_backtracking_options", "ru")
	var ids: Array[String] = ds.call(&"get_backtracking_option_ids")
	_check(
		en_opts.size() == 14 and ru_opts.size() == 14 and ids.size() == 14,
		"DataStore exposes 14 EN options, 14 RU options, and 14 canonical IDs"
	)
	var entries_ru: Array[Dictionary] = ds.call(&"get_backtracking_option_entries", "ru")
	_check(
		entries_ru.size() == 14
		and str(entries_ru[0].get("id", "")) == ids[0]
		and str(entries_ru[0].get("label", "")) == ru_opts[0],
		"get_backtracking_option_entries('ru') maps canonical IDs 1:1 with Russian labels"
	)
	var mixed: Array[String] = [
		en_opts[0],
		ru_opts[3],
		ids[6],
		en_opts[0],
		"Raise water level #flood",
		"31A"
	]
	var norm: Array[String] = ds.call(&"normalize_backtracking_mods", mixed)
	_check(
		norm == [ids[0], ids[3], ids[6], "Raise water level #flood", "31A"],
		"normalize_backtracking_mods normalizes EN/RU/IDs, deduplicates, and preserves custom text"
	)
	var res_ru: Array[String] = ds.call(&"resolve_backtracking_mods", norm, "ru")
	_check(
		res_ru == [ru_opts[0], ru_opts[3], ru_opts[6], "Raise water level #flood", "31A"],
		"resolve_backtracking_mods resolves canonical IDs to RU and passes custom text through"
	)
	var res_en: Array[String] = ds.call(&"resolve_backtracking_mods", [ru_opts[0], ids[12]], "en")
	_check(
		res_en == [en_opts[0], en_opts[12]],
		"resolve_backtracking_mods resolves legacy RU string and canonical ID to EN"
	)


func _test_prompt_builders(ai: Node) -> void:
	var ai_script_v: Variant = ai.get_script()
	var pb_script: GDScript = null
	if ai_script_v is GDScript:
		var pb_v: Variant = (ai_script_v as GDScript).get_script_constant_map().get("PromptBuilder")
		if pb_v is GDScript:
			pb_script = pb_v
	_check(pb_script != null, "AIBackend.PromptBuilder resolved")
	if pb_script == null:
		return
	var beats_rows: Array[Dictionary] = [
		{"act": 0, "seq_code": "0100", "beat_ids": [31], "notes": "Return through flooded wing"}
	]
	var lore: Dictionary = {"chapter_title": "Ch 1", "world": "Flooded depot"}
	var bt_input: Array[String] = ["new_enemies", "Add new obstacles and puzzles.", "Custom flood"]

	var p_pitch_ru: Dictionary = pb_script.call(
		&"build_beat_pitch_prompt", beats_rows, "Depot", "", "", bt_input, "ru"
	)
	var pitch_u: String = str(p_pitch_ru.get("user", ""))
	_check(
		pitch_u.contains("Добавить новых врагов.")
		and pitch_u.contains("Добавить новые препятствия и головоломки.")
		and pitch_u.contains("Custom flood")
		and not pitch_u.contains("new_enemies")
		and not pitch_u.contains("Add new obstacles"),
		"build_beat_pitch_prompt resolves canonical IDs and legacy EN strings into RU"
	)

	var p_story_ru: Dictionary = pb_script.call(
		&"build_story_prompt", beats_rows, "Depot", "", "", false, bt_input, "", "ru"
	)
	var story_u: String = str(p_story_ru.get("user", ""))
	_check(
		story_u.contains("Добавить новых врагов.")
		and story_u.contains("Custom flood")
		and not story_u.contains("new_enemies"),
		"build_story_prompt resolves canonical IDs into RU"
	)

	var bt_en: Array[String] = ["new_enemies", "teleports"]
	var p_full_en: Dictionary = pb_script.call(
		&"assemble_full_prompt", beats_rows, lore, "none", "", bt_en, "en"
	)
	var full_u: String = str(p_full_en.get("user", ""))
	_check(
		full_u.contains("Add new enemies.")
		and full_u.contains("Teleports:")
		and not full_u.contains("new_enemies")
		and not full_u.contains("- teleports"),
		"assemble_full_prompt resolves canonical IDs into EN"
	)

	var single_beat: Dictionary = {"seq_code": "0100", "beat_ids": [31], "notes": "Return"}
	var ch_ctx: Dictionary = {
		"backtracking_mods": ["new_enemies", "Custom flood"],
		"framework_id": "none"
	}
	var p_sp_ru: Dictionary = pb_script.call(
		&"build_screenplay_beat_prompt",
		single_beat, "Ch 1", lore, "", "ru", {}, "none", false, ch_ctx
	)
	var sp_u: String = str(p_sp_ru.get("user", ""))
	_check(
		sp_u.contains("Добавить новых врагов.")
		and sp_u.contains("Custom flood")
		and not sp_u.contains("new_enemies"),
		"build_screenplay_beat_prompt resolves chapter_context backtracking_mods into RU"
	)


func _test_narrative_export_resolution() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("p_bt_exp", "BT Export Test")
	var ch0: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	ch0["backtracking_mods"] = ["new_enemies", "Custom bulkhead"]
	var model_ru: Dictionary = NarrativeExportModelCls.build(proj, "", "ru")
	var model_en: Dictionary = NarrativeExportModelCls.build(proj, "", "en")
	var ch_ru: Dictionary = (model_ru.get("chapters", []) as Array)[0]
	var ch_en: Dictionary = (model_en.get("chapters", []) as Array)[0]
	var mods_ru: Array = ch_ru.get("backtracking_mods", [])
	var mods_en: Array = ch_en.get("backtracking_mods", [])
	_check(
		mods_ru == ["Добавить новых врагов.", "Custom bulkhead"]
		and mods_en == ["Add new enemies.", "Custom bulkhead"],
		"NarrativeExportModel resolves canonical backtracking IDs per language and keeps custom text"
	)


func _test_beat_studio_bilingual_and_hidden_panel(ds: Node, ev: Node) -> void:
	ds.set(&"language", "ru")
	var beat_studio_scene: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	)
	var studio: Control = beat_studio_scene.instantiate() as Control
	root.add_child(studio)

	var proj: Dictionary = ProjectSchemaCls.create_game_project("p_bt_ui", "BT UI Test")
	var ch0: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_bt_1", "seq_code": "0100", "custom_title": "Return Corridor",
		"beat_ids": [31], "notes": "Backtrack through flooded hall", "locked": false
	}
	ch0["backtracking_mods"] = [
		"Add new enemies.",
		"New plot details and cutscenes.",
		"Custom hallway flood"
	]

	studio.call(&"_load_project_into_ui", proj)
	var checks: Array[CheckBox] = studio.get(&"_backtracking_checks") as Array[CheckBox]
	var ru_opts: Array[String] = ds.call(&"get_backtracking_options", "ru")
	var en_opts: Array[String] = ds.call(&"get_backtracking_options", "en")
	var checked_ru_ids: Array[String] = []
	var all_have_meta: bool = (checks.size() == 14)
	for cb: CheckBox in checks:
		if not cb.has_meta(BACKTRACKING_ID_META):
			all_have_meta = false
		if cb.button_pressed:
			checked_ru_ids.append(str(cb.get_meta(BACKTRACKING_ID_META)))
	_check(
		all_have_meta
		and checks[0].text == ru_opts[0]
		and checked_ru_ids == ["new_enemies", "new_plot_cutscenes"],
		"Opening EN-saved project in RU mode checks matching RU checkboxes with ID metadata"
	)

	studio.call(&"_sync_text_fields_to_project")
	var active_ch: Dictionary = studio.call(&"_get_active_chapter")
	var saved_after_sync: Array = active_ch.get("backtracking_mods", [])
	_check(
		saved_after_sync == ["new_enemies", "new_plot_cutscenes", "Custom hallway flood"],
		"Saving normalizes legacy EN strings to canonical IDs while preserving custom strings"
	)

	# Switch RU -> EN and verify labels update immediately while checked IDs stay identical.
	ds.set(&"language", "en")
	(ev.get(&"language_changed") as Signal).emit("en")
	var checks_en: Array[CheckBox] = studio.get(&"_backtracking_checks") as Array[CheckBox]
	var bt_list: VBoxContainer = studio.get(&"_backtracking_list") as VBoxContainer
	var checked_en_ids: Array[String] = []
	for cb: CheckBox in checks_en:
		if cb.button_pressed:
			checked_en_ids.append(str(cb.get_meta(BACKTRACKING_ID_META)))
	_check(
		bt_list.get_child_count() == 14
		and checks_en.size() == 14
		and checks_en[0].text == en_opts[0]
		and checked_en_ids == ["new_enemies", "new_plot_cutscenes"],
		"Switching RU -> EN rebuilds 14 EN checkboxes immediately and keeps exact checked IDs"
	)

	# Switch EN -> RU and verify Russian labels + prompt text.
	ds.set(&"language", "ru")
	(ev.get(&"language_changed") as Signal).emit("ru")
	var checks_ru2: Array[CheckBox] = studio.get(&"_backtracking_checks") as Array[CheckBox]
	var checked_ru2_ids: Array[String] = []
	for cb: CheckBox in checks_ru2:
		if cb.button_pressed:
			checked_ru2_ids.append(str(cb.get_meta(BACKTRACKING_ID_META)))
	studio.call(&"_assemble_and_fill_prompt", false)
	var prompt_ru: String = (studio.get(&"_prompt_edit") as TextEdit).text
	_check(
		checks_ru2.size() == 14
		and checks_ru2[0].text == ru_opts[0]
		and checked_ru2_ids == ["new_enemies", "new_plot_cutscenes"]
		and prompt_ru.contains(ru_opts[0])
		and prompt_ru.contains(ru_opts[6])
		and not prompt_ru.contains("new_enemies"),
		"Switching EN -> RU preserves checked IDs and injects localized Russian text into prompt"
	)

	# Move Beat #31 out of the matrix into Beat Bank -> panel hides, prompt omits, chapter retains.
	var active_cells: Dictionary = studio.call(&"_get_active_cells")
	var removed_cell: Dictionary = active_cells["a0_r0_c0"]
	active_cells.erase("a0_r0_c0")
	(studio.call(&"_get_active_bank") as Array).append(removed_cell)
	studio.call(&"_rebuild_matrix_ui")
	(studio.get(&"_story_mission_edit") as TextEdit).text = "Edited mission while #31 in bank"
	studio.call(&"_sync_text_fields_to_project")
	studio.call(&"_assemble_and_fill_prompt", false)
	var bt_panel: Control = studio.get(&"_backtracking_panel") as Control
	var prompt_hidden: String = (studio.get(&"_prompt_edit") as TextEdit).text
	var persisted_while_hidden: Array = (
		studio.call(&"_get_active_chapter") as Dictionary
	).get("backtracking_mods", [])
	var active_mods_hidden: Array = studio.call(&"_get_selected_backtracking_mods")
	_check(
		not bt_panel.visible
		and active_mods_hidden.is_empty()
		and not prompt_hidden.contains(ru_opts[0])
		and persisted_while_hidden == ["new_enemies", "new_plot_cutscenes", "Custom hallway flood"],
		"Hiding Beat #31 panel omits prompt injection while retaining stored canonical IDs on save"
	)

	# Return Beat #31 to the matrix -> panel reappears with same modifiers restored.
	active_cells["a0_r0_c0"] = removed_cell
	studio.call(&"_rebuild_matrix_ui")
	studio.call(&"_assemble_and_fill_prompt", false)
	var prompt_restored: String = (studio.get(&"_prompt_edit") as TextEdit).text
	var checked_restored: Array[String] = studio.call(&"_get_checked_backtracking_mod_ids")
	_check(
		bt_panel.visible
		and checked_restored == ["new_enemies", "new_plot_cutscenes"]
		and prompt_restored.contains(ru_opts[0])
		and prompt_restored.contains(ru_opts[6]),
		"Returning Beat #31 to the matrix restores checked modifiers and prompt injection"
	)

	root.remove_child(studio)
	studio.free()


func _test_main_lazy_mount_craft_lens(ds: Node, ev: Node) -> void:
	ds.set(&"language", "en")
	ds.set(&"split_view_enabled", false)
	var main_scene: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ctrl: Control = main_scene.instantiate() as Control
	root.add_child(main_ctrl)
	var tab_studio_idx: int = int(main_ctrl.get(&"TAB_BEAT_STUDIO"))
	var mounted_before: bool = bool(main_ctrl.call(&"is_tab_mounted", tab_studio_idx))
	_check(not mounted_before, "Fresh MainController launch leaves Beat Studio unmounted")

	(ev.get(&"use_craft_lens_in_studio") as Signal).emit("shklovsky:ostranenie")
	var mounted_after: bool = bool(main_ctrl.call(&"is_tab_mounted", tab_studio_idx))
	var tc: TabContainer = main_ctrl.get(&"_tab_container") as TabContainer
	var studio: Control = tc.get_tab_control(tab_studio_idx) as Control
	var selected_lens: String = str(studio.call(&"_get_selected_craft_lens_id"))
	var ch_lens: String = str((studio.call(&"_get_active_chapter") as Dictionary).get(
		"craft_lens_id", ""
	))
	var prompt_txt: String = (studio.get(&"_prompt_edit") as TextEdit).text
	var active_stage: int = int(studio.get(&"_active_stage"))
	_check(
		mounted_after
		and tc.current_tab == tab_studio_idx
		and selected_lens == "shklovsky:ostranenie"
		and ch_lens == "shklovsky:ostranenie"
		and prompt_txt.contains("CRAFT LENS")
		and active_stage == 2,
		"Lazy-mount craft lens routing selects lens, updates chapter, builds prompt, opens Stage 3"
	)

	# Second emission when already mounted should update lens via signal without double-handling.
	(ev.get(&"use_craft_lens_in_studio") as Signal).emit("gogol_overcoat")
	var selected_lens2: String = str(studio.call(&"_get_selected_craft_lens_id"))
	var ch_lens2: String = str((studio.call(&"_get_active_chapter") as Dictionary).get(
		"craft_lens_id", ""
	))
	_check(
		selected_lens2 == "gogol_overcoat" and ch_lens2 == "gogol_overcoat",
		"Subsequent craft lens emission on mounted Beat Studio updates lens cleanly"
	)

	root.remove_child(main_ctrl)
	main_ctrl.free()
