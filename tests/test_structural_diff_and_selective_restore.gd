## Standalone headless tests for Propp archetype diffing, expanded structural diffs,
## and selective Game Bible / One-Page GDD snapshot restore.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	print("[StructuralDiffTest] Passed: %d, Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + msg)
		print("FAIL: " + msg)


func _run_all() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_test_propp_archetype_binding_diffs()
	_test_beat_framework_meta_diffs()
	_test_chapter_pitch_continuity_deck_source_diffs()
	_test_premise_and_gdd_diffs_and_legacy_compat()
	_test_selective_bible_and_gdd_restore_pure()
	if ds != null:
		_test_history_tab_ui_and_datastore_selective_restore(ds)
	else:
		_check(false, "DataStore autoload available")


func _test_propp_archetype_binding_diffs() -> void:
	var base: Dictionary = ProjectSchemaCls.create_game_project("p_arch", "Arch Test")
	var b_bible: Dictionary = base["bible"]
	b_bible["entities"] = [
		{
			"id": "ent_1", "slug": "ivan", "type": "character",
			"display_name": "Ivan", "role": "Hero", "aliases": [],
			"summary": "Young hero", "is_protagonist": true
		},
		{
			"id": "ent_2", "slug": "baba_yaga", "type": "enemy",
			"display_name": "Baba Yaga [Witch]", "role": "Antagonist", "aliases": [],
			"summary": "Forest witch", "is_protagonist": false
		}
	]
	(b_bible["propp_archetypes"] as Dictionary)["hero"] = "Ivan"

	var same_target: Dictionary = base.duplicate(true)
	var st_bible: Dictionary = same_target["bible"]
	(st_bible["propp_archetypes"] as Dictionary)["hero"] = ProppArchetypeLinksCls.make_binding(
		"ent_1", "Ivan"
	)
	var no_noise: Dictionary = ScriptDiffCls.diff_projects(base, same_target)
	_check(
		not bool(no_noise.get("has_bible_changes", true))
		and int(no_noise.get("total_change_count", -1)) == 0,
		"Structured {entity_id, label} binding matching legacy string produces zero diff noise"
	)

	var changed_target: Dictionary = same_target.duplicate(true)
	var ct_bible: Dictionary = changed_target["bible"]
	(ct_bible["propp_archetypes"] as Dictionary)["hero"] = ProppArchetypeLinksCls.make_binding(
		"ent_2", "Baba Yaga [Witch]"
	)
	var changed_diff: Dictionary = ScriptDiffCls.diff_projects(same_target, changed_target)
	var bb_en: String = ScriptDiffCls.format_project_diff_bbcode(changed_diff, "en")
	var bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(changed_diff, "ru")
	_check(
		bool(changed_diff.get("has_bible_changes", false))
		and bb_en.contains("Propp: Hero")
		and bb_en.contains("Ivan")
		and bb_en.contains("Baba Yaga [lb]Witch]")
		and not bb_en.contains("entity_id")
		and not bb_en.contains("{")
		and bb_ru.contains("Пропп: Герой"),
		"Propp archetype binding change renders readable escaped names without raw dict literals"
	)

	var renamed_target: Dictionary = same_target.duplicate(true)
	var rt_ents: Array = (renamed_target["bible"] as Dictionary)["entities"]
	(rt_ents[0] as Dictionary)["display_name"] = "Ivan Tsarevich"
	var renamed_diff: Dictionary = ScriptDiffCls.diff_projects(same_target, renamed_target)
	var rn_fields: Array = (renamed_diff.get("bible_diff", {}) as Dictionary).get("fields", [])
	var found_arch_rename: bool = false
	for f_var: Variant in rn_fields:
		if f_var is Dictionary:
			var f: Dictionary = f_var
			if str(f.get("key", "")) == "propp_archetypes.hero":
				found_arch_rename = (
					str(f.get("old_value", "")) == "Ivan"
					and str(f.get("new_value", "")) == "Ivan Tsarevich"
				)
	_check(
		found_arch_rename,
		"Entity display_name rename resolves per-snapshot in Propp archetype diff"
	)


func _test_beat_framework_meta_diffs() -> void:
	var base: Dictionary = ProjectSchemaCls.create_game_project("p_fm", "FM Test")
	var ch: Dictionary = (base["chapters"] as Array)[0]
	((ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Villainy",
		"beat_ids": [1], "synopsis": "Same", "notes": "Same"
	}
	(base["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "Same"}

	# Legacy snapshot without framework_meta vs itself -> no diff.
	var legacy_copy: Dictionary = base.duplicate(true)
	var leg_diff: Dictionary = ScriptDiffCls.diff_projects(base, legacy_copy)
	_check(
		int(leg_diff.get("changed_beat_count", -1)) == 0,
		"Legacy snapshots lacking framework_meta produce zero beat diff"
	)

	# Propp badge addition & edit.
	var target: Dictionary = base.duplicate(true)
	var t_cell: Dictionary = (
		(((target["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	t_cell["framework_meta"] = {
		"framework_id": "propp",
		"stage_id": "propp_8",
		"propp_symbol": "A",
		"propp_subtype": "A⁹",
		"move_index": 1,
		"move_label": "Move 1",
		"repeat": 1
	}
	var add_diff: Dictionary = ScriptDiffCls.diff_projects(base, target)
	var add_bb_en: String = ScriptDiffCls.format_project_diff_bbcode(add_diff, "en")
	var add_bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(add_diff, "ru")
	_check(
		int(add_diff.get("changed_beat_count", 0)) == 1
		and add_bb_en.contains("Framework Badge")
		and add_bb_en.contains("Propp • Move 1 • A⁹")
		and add_bb_ru.contains("Структурная метка"),
		"Adding Propp framework_meta renders readable badge in EN/RU beat diff"
	)

	# Campbell stage transition.
	var target2: Dictionary = target.duplicate(true)
	var t2_cell: Dictionary = (
		(((target2["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	t2_cell["framework_meta"] = {
		"framework_id": "campbell",
		"stage_id": "campbell_2"
	}
	var camp_diff: Dictionary = ScriptDiffCls.diff_projects(target, target2)
	var camp_bb: String = ScriptDiffCls.format_project_diff_bbcode(camp_diff, "en")
	_check(
		int(camp_diff.get("changed_beat_count", 0)) == 1
		and camp_bb.contains("Propp • Move 1 • A⁹")
		and camp_bb.contains("Campbell • Stage 2"),
		"Transitioning framework_meta from Propp to Campbell renders readable transition"
	)

	# Canonical fallback when badge strings collide (e.g. only move_index changes with empty move_label).
	var c_base: Dictionary = base.duplicate(true)
	var c_targ: Dictionary = base.duplicate(true)
	var cb_cell: Dictionary = (
		(((c_base["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var ct_cell: Dictionary = (
		(((c_targ["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	cb_cell["framework_meta"] = {"framework_id": "custom", "stage_id": "", "move_index": 0}
	ct_cell["framework_meta"] = {"framework_id": "custom", "stage_id": "", "move_index": 2}
	var canon_diff: Dictionary = ScriptDiffCls.diff_projects(c_base, c_targ)
	var canon_bb: String = ScriptDiffCls.format_project_diff_bbcode(canon_diff, "en")
	_check(
		int(canon_diff.get("changed_beat_count", 0)) == 1
		and canon_bb.contains("move_index=2"),
		"Colliding framework_meta badges fall back to deterministic canonical field format"
	)


func _test_chapter_pitch_continuity_deck_source_diffs() -> void:
	var legacy: Dictionary = ProjectSchemaCls.create_game_project("p_ch_leg", "Ch Leg")
	var l_ch: Dictionary = (legacy["chapters"] as Array)[0]
	l_ch.erase("pitch_text")
	l_ch.erase("continuity_summary")
	(l_ch["matrix"] as Dictionary).erase("deck_source")

	var v2_default: Dictionary = ProjectSchemaCls.create_game_project("p_ch_leg", "Ch Leg")
	var no_diff: Dictionary = ScriptDiffCls.diff_projects(legacy, v2_default)
	_check(
		int(no_diff.get("changed_chapter_count", -1)) == 0,
		"Legacy chapter lacking pitch_text/continuity_summary/deck_source matches default v2"
	)

	var edited: Dictionary = v2_default.duplicate(true)
	var e_ch: Dictionary = (edited["chapters"] as Array)[0]
	e_ch["pitch_text"] = "Act 1 hook [v2]"
	e_ch["continuity_summary"] = "Hero escaped the tower."
	(e_ch["matrix"] as Dictionary)["deck_source"] = "propp"

	var ch_diff: Dictionary = ScriptDiffCls.diff_projects(v2_default, edited)
	var bb_en: String = ScriptDiffCls.format_project_diff_bbcode(ch_diff, "en")
	var bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(ch_diff, "ru")
	_check(
		int(ch_diff.get("changed_chapter_count", 0)) == 1
		and bb_en.contains("Chapter Pitch") and bb_en.contains("+ Act 1 hook [lb]v2]")
		and bb_en.contains("Continuity Summary") and bb_en.contains("+ Hero escaped the tower.")
		and bb_en.contains("Beat Deck Source") and bb_en.contains("kgb") and bb_en.contains("propp")
		and bb_ru.contains("Питч главы") and bb_ru.contains("Сводка преемственности")
		and bb_ru.contains("Колода битов"),
		"ScriptDiff detects and formats chapter pitch_text, continuity_summary, and deck_source"
	)


func _test_premise_and_gdd_diffs_and_legacy_compat() -> void:
	var legacy: Dictionary = ProjectSchemaCls.create_game_project("p_gdd_leg", "Legacy Game")
	legacy.erase("premise")
	legacy.erase("one_page_gdd")

	var v2_default: Dictionary = ProjectSchemaCls.create_game_project("p_gdd_leg", "Legacy Game")
	var no_diff: Dictionary = ScriptDiffCls.diff_projects(legacy, v2_default)
	_check(
		not bool(no_diff.get("has_premise_changes", true))
		and not bool(no_diff.get("has_gdd_changes", true))
		and int(no_diff.get("total_change_count", -1)) == 0,
		"Legacy snapshot lacking premise and one_page_gdd matches default v2 without diff noise"
	)

	var target: Dictionary = v2_default.duplicate(true)
	target["premise"] = "A clockwork courier races against [eclipse]."
	var gdd: Dictionary = target["one_page_gdd"]
	gdd["orientation"] = "tall"
	(gdd["meta"] as Dictionary)["genre"] = "Stealth Metroidvania"
	(gdd["meta"] as Dictionary)["tagline"] = "Every tick counts [demo]"
	gdd["executive_pitch"] = "High-stakes stealth adventure."
	gdd["core_loop"] = "Scout -> Infiltrate -> Escape"
	gdd["reference_art"] = [{"title": "Clocktower [Ref]", "path_or_url": "user://media/ct.png"}]

	var res: Dictionary = ScriptDiffCls.diff_projects(v2_default, target)
	var bb_en: String = ScriptDiffCls.format_project_diff_bbcode(res, "en")
	var bb_ru: String = ScriptDiffCls.format_project_diff_bbcode(res, "ru")
	_check(
		bool(res.get("has_premise_changes", false))
		and bool(res.get("has_gdd_changes", false))
		and int(res.get("total_change_count", 0)) == 2
		and (res.get("chapters_affected", []) as Array).is_empty()
		and bb_en.contains("Project Premise")
		and bb_en.contains("[lb]eclipse]")
		and bb_en.contains("One-Page GDD")
		and bb_en.contains("GDD Orientation") and bb_en.contains("tall")
		and bb_en.contains("GDD Genre") and bb_en.contains("Stealth Metroidvania")
		and bb_en.contains("[lb]demo]")
		and bb_en.contains("Executive Pitch")
		and bb_en.contains("Core Loop")
		and bb_en.contains("Reference Art") and bb_en.contains("Clocktower [lb]Ref]")
		and bb_ru.contains("Завязка проекта")
		and bb_ru.contains("Одностраничный GDD")
		and bb_ru.contains("Ориентация GDD")
		and bb_ru.contains("Базовый игровой цикл")
		and bb_ru.contains("Референс-арт"),
		"ScriptDiff detects and formats premise and one_page_gdd edits in EN/RU with escaping"
	)


func _test_selective_bible_and_gdd_restore_pure() -> void:
	var snap: Dictionary = ProjectSchemaCls.create_game_project("p_sel", "Sel Proj")
	var s_bible: Dictionary = snap["bible"]
	s_bible["world"] = "Ancient Tundra"
	(s_bible["propp_archetypes"] as Dictionary)["hero"] = ProppArchetypeLinksCls.make_binding(
		"ent_1", "Ivan"
	)
	var s_gdd: Dictionary = snap["one_page_gdd"]
	s_gdd["orientation"] = "tall"
	(s_gdd["meta"] as Dictionary)["genre"] = "Folk RPG"
	s_gdd["executive_pitch"] = "Old GDD Pitch"
	var s_ch: Dictionary = (snap["chapters"] as Array)[0]
	((s_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Old Beat",
		"beat_ids": [1], "synopsis": "Old Syn", "notes": "Old Script"
	}
	(snap["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "Old Script"}

	var active: Dictionary = snap.duplicate(true)
	(active["bible"] as Dictionary)["world"] = "Cyber Metropolis"
	((active["bible"] as Dictionary)["propp_archetypes"] as Dictionary)["hero"] = "Neon"
	(active["one_page_gdd"] as Dictionary)["orientation"] = "wide"
	((active["one_page_gdd"] as Dictionary)["meta"] as Dictionary)["genre"] = "Sci-Fi Noir"
	(active["one_page_gdd"] as Dictionary)["executive_pitch"] = "New GDD Pitch"
	var a_ch: Dictionary = (active["chapters"] as Array)[0]
	(((a_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary)["synopsis"] = "New Syn"
	(active["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "New Script"}

	# Selective Bible restore via build_restore_result.
	var bible_res_en: Dictionary = ScriptDiffCls.build_restore_result(
		active, snap, 0, "bible", "", "", "en"
	)
	var bible_res_ru: Dictionary = ScriptDiffCls.build_restore_result(
		active, snap, 0, "bible", "", "", "ru"
	)
	var b_proj: Dictionary = bible_res_en.get("project", {})
	var b_cell: Dictionary = (
		(((b_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	_check(
		str(bible_res_en.get("label", "")) == "Restore Game Bible (snapshot #1)"
		and str(bible_res_ru.get("label", "")) == "Восстановление Библии игры (снимок #1)"
		and str((b_proj["bible"] as Dictionary).get("world", "")) == "Ancient Tundra"
		and str(((b_proj["one_page_gdd"] as Dictionary)["meta"] as Dictionary).get("genre", "")) == "Sci-Fi Noir"
		and str(b_cell.get("synopsis", "")) == "New Syn"
		and str(((b_proj["script"] as Dictionary)["beat_scripts"] as Dictionary).get("ch_1::b_1", "")) == "New Script",
		"build_restore_result('bible') restores only Bible and preserves GDD, beats, and screenplay"
	)

	# Selective GDD restore via build_restore_result.
	var gdd_res_en: Dictionary = ScriptDiffCls.build_restore_result(
		active, snap, 2, "gdd", "", "", "en"
	)
	var gdd_res_ru: Dictionary = ScriptDiffCls.build_restore_result(
		active, snap, 2, "gdd", "", "", "ru"
	)
	var g_proj: Dictionary = gdd_res_en.get("project", {})
	var g_cell: Dictionary = (
		(((g_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	_check(
		str(gdd_res_en.get("label", "")) == "Restore One-Page GDD (snapshot #3)"
		and str(gdd_res_ru.get("label", "")) == "Восстановление 1-стр. GDD (снимок #3)"
		and str((g_proj["one_page_gdd"] as Dictionary).get("orientation", "")) == "tall"
		and str((g_proj["one_page_gdd"] as Dictionary).get("executive_pitch", "")) == "Old GDD Pitch"
		and str((g_proj["bible"] as Dictionary).get("world", "")) == "Cyber Metropolis"
		and str(g_cell.get("synopsis", "")) == "New Syn"
		and str(((g_proj["script"] as Dictionary)["beat_scripts"] as Dictionary).get("ch_1::b_1", "")) == "New Script",
		"build_restore_result('gdd') restores only GDD and preserves Bible, beats, and screenplay"
	)

	# Legacy snapshot lacking bible/one_page_gdd normalizes safely on restore.
	var leg_snap: Dictionary = {"id": "p_sel", "title": "Sel Proj"}
	var leg_bible_out: Dictionary = ScriptDiffCls.apply_bible_restore(active, leg_snap)
	var leg_gdd_out: Dictionary = ScriptDiffCls.apply_gdd_restore(active, leg_snap)
	_check(
		(leg_bible_out["bible"] as Dictionary).has("propp_archetypes")
		and (leg_gdd_out["one_page_gdd"] as Dictionary).has("meta")
		and str(((leg_gdd_out["one_page_gdd"] as Dictionary)["meta"] as Dictionary).get("game_name", "")) == "Sel Proj",
		"apply_bible_restore and apply_gdd_restore normalize missing fields from legacy snapshots"
	)


func _test_history_tab_ui_and_datastore_selective_restore(ds: Node) -> void:
	var prev_active: String = str(ds.get(&"active_project_id"))
	var prev_lang: String = str(ds.get(&"language"))
	ds.set(&"language", "en")

	var created: Dictionary = ds.call(&"create_project", "Hist Selective Proj", 1, 2, 1)
	var pid: String = str(created.get("id", ""))
	if pid.is_empty():
		_check(false, "Created temp project for HistoryTab selective restore test")
		return

	var p1: Dictionary = ds.call(&"load_project", pid)
	p1["premise"] = "Premise V1"
	(p1["bible"] as Dictionary)["world"] = "Bible World V1"
	(p1["one_page_gdd"] as Dictionary)["executive_pitch"] = "GDD Pitch V1"
	var ch1: Dictionary = (p1["chapters"] as Array)[0]
	((ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Scene 1",
		"beat_ids": [1], "synopsis": "Beat Syn V1", "notes": "Beat Script V1"
	}
	(p1["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "Beat Script V1"}
	ds.call(&"save_project", pid, p1, "", "")
	ds.call(&"set_active_project", pid)

	var p2: Dictionary = ds.call(&"load_project", pid)
	p2["premise"] = "Premise V2"
	(p2["bible"] as Dictionary)["world"] = "Bible World V2"
	(p2["one_page_gdd"] as Dictionary)["executive_pitch"] = "GDD Pitch V2"
	var ch2: Dictionary = (p2["chapters"] as Array)[0]
	(((ch2["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary)["synopsis"] = "Beat Syn V2"
	(p2["script"] as Dictionary)["beat_scripts"] = {"ch_1::b_1": "Beat Script V2"}
	ds.call(&"save_project", pid, p2, "Update all sections", "test")

	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Node = packed.instantiate()
	root.add_child(htab)

	var bible_btn: Button = htab.find_child("RestoreBibleBtn", true, false) as Button
	var gdd_btn: Button = htab.find_child("RestoreGddBtn", true, false) as Button
	var ch_btn: Button = htab.find_child("RestoreChapterBtn", true, false) as Button
	var list: ItemList = htab.find_child("ChangedBeatsList", true, false) as ItemList
	var rich: RichTextLabel = htab.find_child("DiffRichText", true, false) as RichTextLabel

	htab.call(&"select_snapshot_for_preview", 0)
	var labels: Array[String] = []
	if list != null:
		for i: int in range(list.item_count):
			labels.append(list.get_item_text(i))
	var has_prem_item: bool = false
	var has_bible_item: bool = false
	var has_gdd_item: bool = false
	var gdd_item_idx: int = -1
	for i: int in range(labels.size()):
		if labels[i].contains("Project Premise"):
			has_prem_item = true
		if labels[i].contains("Game Bible"):
			has_bible_item = true
		if labels[i].contains("One-Page GDD"):
			has_gdd_item = true
			gdd_item_idx = i

	_check(
		has_prem_item and has_bible_item and has_gdd_item
		and bible_btn != null and not bible_btn.disabled
		and gdd_btn != null and not gdd_btn.disabled,
		"HistoryTab lists Project Premise, Game Bible, One-Page GDD and enables Restore Bible/GDD"
	)

	if gdd_item_idx >= 0:
		htab.call(&"_on_changed_beat_selected", gdd_item_idx)
	_check(
		rich != null and rich.text.contains("GDD Pitch V2")
		and ch_btn != null and ch_btn.disabled
		and gdd_btn != null and not gdd_btn.disabled,
		"Selecting One-Page GDD section renders GDD diff, disables Restore Chapter, keeps Restore GDD"
	)

	# Click Restore Bible button -> restores only Bible and pushes undo entry.
	htab.call(&"_on_restore_bible_pressed")
	var after_bible: Dictionary = ds.call(&"load_project", pid)
	_check(
		str((after_bible["bible"] as Dictionary).get("world", "")) == "Bible World V1"
		and str((after_bible["one_page_gdd"] as Dictionary).get("executive_pitch", "")) == "GDD Pitch V2"
		and str(((after_bible["script"] as Dictionary)["beat_scripts"] as Dictionary).get("ch_1::b_1", "")) == "Beat Script V2",
		"HistoryTab Restore Bible restores only Bible and keeps GDD & screenplay intact"
	)
	var undo_bible_ok: bool = bool(ds.call(&"undo_project"))
	var after_undo_bible: Dictionary = ds.call(&"load_project", pid)
	_check(
		undo_bible_ok
		and str((after_undo_bible["bible"] as Dictionary).get("world", "")) == "Bible World V2",
		"Restore Bible records a reversible undo entry"
	)

	# Click Restore GDD button -> restores only GDD and pushes undo entry.
	htab.call(&"select_snapshot_for_preview", 0)
	htab.call(&"_on_restore_gdd_pressed")
	var after_gdd: Dictionary = ds.call(&"load_project", pid)
	_check(
		str((after_gdd["one_page_gdd"] as Dictionary).get("executive_pitch", "")) == "GDD Pitch V1"
		and str((after_gdd["bible"] as Dictionary).get("world", "")) == "Bible World V2"
		and str(((after_gdd["script"] as Dictionary)["beat_scripts"] as Dictionary).get("ch_1::b_1", "")) == "Beat Script V2",
		"HistoryTab Restore GDD restores only GDD and keeps Bible & screenplay intact"
	)
	var undo_gdd_ok: bool = bool(ds.call(&"undo_project"))
	var after_undo_gdd: Dictionary = ds.call(&"load_project", pid)
	_check(
		undo_gdd_ok
		and str((after_undo_gdd["one_page_gdd"] as Dictionary).get("executive_pitch", "")) == "GDD Pitch V2",
		"Restore GDD records a reversible undo entry"
	)

	# Verify EN <-> RU dynamic history label translation for Bible and GDD restores.
	var ru_bible_lbl: String = str(htab.call(
		&"_format_entry_label", {"label": "Restore Game Bible (snapshot #2)"}, "ru"
	))
	var en_bible_lbl: String = str(htab.call(
		&"_format_entry_label", {"label": "Восстановление Библии игры (снимок #2)"}, "en"
	))
	var ru_gdd_lbl: String = str(htab.call(
		&"_format_entry_label", {"label": "Restore One-Page GDD (snapshot #4)"}, "ru"
	))
	var en_gdd_lbl: String = str(htab.call(
		&"_format_entry_label", {"label": "Восстановление 1-стр. GDD (снимок #4)"}, "en"
	))
	_check(
		ru_bible_lbl == "Восстановление Библии игры (снимок #2)"
		and en_bible_lbl == "Restore Game Bible (snapshot #2)"
		and ru_gdd_lbl == "Восстановление 1-стр. GDD (снимок #4)"
		and en_gdd_lbl == "Restore One-Page GDD (snapshot #4)",
		"HistoryTab._format_entry_label translates Bible and GDD restore labels between EN and RU"
	)

	root.remove_child(htab)
	htab.free()
	ds.set(&"language", prev_lang)
	ds.call(&"delete_project", pid)
	ds.call(&"set_active_project", prev_active)
