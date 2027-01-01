## Headless unit tests for PostGenExtractor, PostGenReviewDialog, Stage 1 Pitch UI, and Undo.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all_tests()
	print("=== PostGenExtractor Tests: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
		print("[FAIL] %s" % label)


func _run_all_tests() -> void:
	_test_en_ru_fountain_extraction()
	_test_entity_deduplication_and_tags()
	_test_pitch_and_treatment_segmentation_en_ru()
	_test_heading_tier_and_parenthetical_segmentation()
	_test_decoupled_synopsis_sync_preserves_beat_scripts()
	_test_strict_user_lore_review_dialog()
	_test_script_importer_extraction_hook()
	_test_single_step_undo_and_ui_sync()


func _make_test_project(strict_lore: bool = true) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"proj_postgen_test", "Extractor Test", "Chapter 1", 1, 3, 2, "Noir dock mystery"
	)
	var bible: Dictionary = proj["bible"]
	bible["strict_user_lore"] = strict_lore
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Dock Arrival",
		"beat_ids": [12], "notes": "Original dock notes",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"locked": false, "is_custom": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0200", "custom_title": "Warehouse Clue",
		"beat_ids": [25], "notes": "Original warehouse notes",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"locked": false, "is_custom": false
	}
	return ProjectSchemaCls.normalize_project(proj)


func _test_en_ru_fountain_extraction() -> void:
	var proj: Dictionary = _make_test_project(false)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj)
	var en_script: String = (
		"INT. FLOODED DOCK - NIGHT\n\n"
		+ "Rain hammers the pier.\n\n"
		+ "DETECTIVE VOLKOV (V.O.)\nCheck the floodgate.\n\n"
		+ "MECHANIC ORLOV\nIt is jammed from inside.\n"
	)
	var en_props: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(
		proj, beats[0], en_script
	)
	var en_chars: Array = en_props["new_characters"]
	var en_locs: Array = en_props["new_locations"]
	_check(
		en_chars.size() == 2 and en_locs.size() == 1
		and str((en_locs[0] as Dictionary)["display_name"]) == "Flooded Dock",
		"EN Fountain extraction detects 2 speakers and 1 scene location"
	)

	var ru_script: String = (
		"ИНТ. ЗАТОПЛЕННЫЙ ДОК - НОЧЬ\n\n"
		+ "НАТ. СТАРЫЙ МАЯК — РАССВЕТ\n\n"
		+ "ДЕТЕКТИВ ОРЛОВ (ЗА КАДРОМ)\nПроверь шлюз.\n\n"
		+ "КАПИТАН БЕЛЛА\nЗамок сломан.\n"
	)
	var ru_props: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(
		proj, beats[0], ru_script
	)
	var ru_chars: Array = ru_props["new_characters"]
	var ru_locs: Array = ru_props["new_locations"]
	var ru_slug_ok: bool = (
		not ru_chars.is_empty()
		and EntityRegistryCls.is_valid_slug(str((ru_chars[0] as Dictionary).get("slug", "")))
	)
	_check(
		ru_chars.size() == 2 and ru_locs.size() == 2 and ru_slug_ok,
		"RU Fountain extraction detects ИНТ./НАТ. headings, RU speakers, and valid slugs"
	)


func _test_entity_deduplication_and_tags() -> void:
	var proj: Dictionary = _make_test_project(false)
	var ent_v: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Inspector Volkov", "inspector_volkov", ["Volkov"], ""
	)
	var ent_d: Dictionary = EntityRegistryCls.create_entity(
		proj, "location", "Flooded Dock", "flooded_dock", ["Old Dock"], ""
	)
	var vid: String = str(ent_v["id"])
	var did: String = str(ent_d["id"])
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cell0: Dictionary = ((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	cell0["entity_tags"] = {
		"character_ids": [vid], "location_ids": [], "item_ids": [], "enemy_ids": []
	}
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj)
	var script: String = (
		"INT. OLD DOCK - NIGHT\n\n"
		+ "EXT. RADIO TOWER - DAWN\n\n"
		+ "VOLKOV (V.O.)\nKeep moving.\n\n"
		+ "NEW WITNESS\nWho is there?\n"
	)
	var props: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(proj, beats[0], script)
	var new_chars: Array = props["new_characters"]
	var new_locs: Array = props["new_locations"]
	var btags: Array = props["beat_entity_tags"]
	var has_existing_dock_tag: bool = false
	var has_dup_volkov_tag: bool = false
	for t_var: Variant in btags:
		var td: Dictionary = t_var
		if str(td.get("entity_id", "")) == did:
			has_existing_dock_tag = true
		if str(td.get("entity_id", "")) == vid:
			has_dup_volkov_tag = true
	_check(
		new_chars.size() == 1 and str((new_chars[0] as Dictionary)["display_name"]) == "New Witness"
		and new_locs.size() == 1
		and str((new_locs[0] as Dictionary)["display_name"]) == "Radio Tower"
		and has_existing_dock_tag and not has_dup_volkov_tag,
		"Entity deduplication matches existing names/aliases and avoids duplicate beat tags"
	)


func _test_pitch_and_treatment_segmentation_en_ru() -> void:
	var proj: Dictionary = _make_test_project(false)
	var en_pitch: String = (
		"1. Pier Ambush: Option A — crane drops cargo. Option B — searchlight sweeps.\n"
		+ "2. Hidden Ledger: Option A — pry locker. Option B — interrogate watchman.\n"
	)
	var pitch_props: Dictionary = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", en_pitch, "pitch", "en"
	)
	var p_upds: Array = pitch_props["beat_updates"]
	_check(
		p_upds.size() == 2
		and str((p_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((p_upds[0] as Dictionary)["proposed_title"]) == "Pier Ambush"
		and str((p_upds[1] as Dictionary)["coord"]) == "a0_r0_c1",
		"Stage 1 EN beat pitch output segments into per-beat title and notes candidates"
	)

	var ru_treatment: String = (
		"### Бит #12 — Прибытие в док\nГерой осматривает шлюз, но находит сломанный замок.\n\n"
		+ "### SEQ. 0200 — Складская улика\nПоэтому он пробирается в склад и находит журнал.\n"
	)
	var treat_props: Dictionary = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", ru_treatment, "story", "ru"
	)
	var t_upds: Array = treat_props["beat_updates"]
	_check(
		t_upds.size() == 2
		and str((t_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((t_upds[0] as Dictionary)["proposed_notes"]).contains("сломанный замок")
		and str((t_upds[1] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((t_upds[1] as Dictionary)["proposed_notes"]).contains("журнал"),
		"Stage 3 RU treatment segments by Бит #N and SEQ. code to matching matrix cards"
	)


func _test_heading_tier_and_parenthetical_segmentation() -> void:
	var proj: Dictionary = _make_test_project(false)

	# 1. EN Stage 1 pitch with explicit Beat headers and numbered options 1./2.
	var en_multi_pitch: String = (
		"### Beat 1: Dock Arrival\n"
		+ "1. Option A — climb the crane and drop a crate.\n"
		+ "2. Option B — cut the floodlight cable.\n\n"
		+ "### Beat 2: Warehouse Clue\n"
		+ "1. Option A — pry open the locker.\n"
		+ "2. Option B — interrogate the watchman.\n"
	)
	var en_upds: Array = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", en_multi_pitch, "pitch", "en"
	)["beat_updates"]
	_check(
		en_upds.size() == 2
		and str((en_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((en_upds[0] as Dictionary)["proposed_title"]) == "Dock Arrival"
		and str((en_upds[0] as Dictionary)["proposed_notes"]).contains("1. Option A")
		and str((en_upds[0] as Dictionary)["proposed_notes"]).contains("2. Option B")
		and not str((en_upds[0] as Dictionary)["proposed_notes"]).contains("pry open")
		and str((en_upds[1] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((en_upds[1] as Dictionary)["proposed_title"]) == "Warehouse Clue"
		and str((en_upds[1] as Dictionary)["proposed_notes"]).contains("1. Option A")
		and str((en_upds[1] as Dictionary)["proposed_notes"]).contains("2. Option B"),
		"Stage 1 EN pitch keeps numbered options inside explicit Beat sections"
	)

	# 2. RU Stage 1 pitch with explicit Бит headers and numbered options 1./2.
	var ru_multi_pitch: String = (
		"### Бит 1: Прибытие в док\n"
		+ "1. Вариант А — сбросить ящик с крана.\n"
		+ "2. Вариант Б — перерезать кабель прожектора.\n\n"
		+ "### Бит 2: Складская улика\n"
		+ "1. Вариант А — взломать шкафчик.\n"
		+ "2. Вариант Б — допросить сторожа.\n"
	)
	var ru_upds: Array = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", ru_multi_pitch, "pitch", "ru"
	)["beat_updates"]
	_check(
		ru_upds.size() == 2
		and str((ru_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((ru_upds[0] as Dictionary)["proposed_title"]) == "Прибытие в док"
		and str((ru_upds[0] as Dictionary)["proposed_notes"]).contains("1. Вариант А")
		and str((ru_upds[0] as Dictionary)["proposed_notes"]).contains("2. Вариант Б")
		and str((ru_upds[1] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((ru_upds[1] as Dictionary)["proposed_title"]) == "Складская улика"
		and str((ru_upds[1] as Dictionary)["proposed_notes"]).contains("1. Вариант А")
		and str((ru_upds[1] as Dictionary)["proposed_notes"]).contains("2. Вариант Б"),
		"Stage 1 RU pitch keeps numbered options inside explicit Бит sections"
	)

	# 3. Parenthetical headers in EN and RU with parenthesized titles and KGB #id resolution.
	var paren_titles: String = (
		"### Beat 1 (Stormy Pier)\n1. Check the floodgate.\n2. Inspect the mooring.\n\n"
		+ "### Бит 2 (Складская улика)\n1. Взломать замок.\n2. Забрать журнал.\n"
	)
	var pt_upds: Array = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", paren_titles, "story", "en"
	)["beat_updates"]
	_check(
		pt_upds.size() == 2
		and str((pt_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((pt_upds[0] as Dictionary)["proposed_title"]) == "Stormy Pier"
		and str((pt_upds[0] as Dictionary)["proposed_notes"]).contains("1. Check")
		and str((pt_upds[0] as Dictionary)["proposed_notes"]).contains("2. Inspect")
		and str((pt_upds[1] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((pt_upds[1] as Dictionary)["proposed_title"]) == "Складская улика"
		and str((pt_upds[1] as Dictionary)["proposed_notes"]).contains("1. Взломать")
		and str((pt_upds[1] as Dictionary)["proposed_notes"]).contains("2. Забрать"),
		"Parenthetical EN/RU beat headers unwrap titles and preserve numbered steps"
	)

	var paren_ids: String = (
		"Beat 1 (#25)\nWarehouse inspection notes.\n\n"
		+ "Бит 2 (#12) — Прибытие\nDock inspection notes.\n"
	)
	var pi_upds: Array = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", paren_ids, "story", "ru"
	)["beat_updates"]
	_check(
		pi_upds.size() == 2
		and str((pi_upds[0] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((pi_upds[0] as Dictionary)["proposed_title"]) == ""
		and str((pi_upds[0] as Dictionary)["proposed_notes"]) == "Warehouse inspection notes."
		and str((pi_upds[1] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((pi_upds[1] as Dictionary)["proposed_title"]) == "Прибытие"
		and str((pi_upds[1] as Dictionary)["proposed_notes"]) == "Dock inspection notes.",
		"Parenthetical (#id) headers resolve KGB beat IDs and strip ID-only titles"
	)

	# 4. Stage 3 treatment with SEQ. and Бит #N headers containing numbered gameplay steps.
	var step_treatment: String = (
		"### SEQ. 0100 — Pier Entry\n"
		+ "The detective crosses the dock:\n"
		+ "1. Disable the alarm box.\n"
		+ "2. Cross the catwalk.\n\n"
		+ "### Бит #25 — Склад\n"
		+ "Герой действует по плану:\n"
		+ "1. Находит ключ.\n"
		+ "2. Открывает сейф.\n"
	)
	var st_upds: Array = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", step_treatment, "story", "en"
	)["beat_updates"]
	_check(
		st_upds.size() == 2
		and str((st_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((st_upds[0] as Dictionary)["proposed_notes"]).contains("1. Disable")
		and str((st_upds[0] as Dictionary)["proposed_notes"]).contains("2. Cross")
		and str((st_upds[1] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((st_upds[1] as Dictionary)["proposed_notes"]).contains("1. Находит")
		and str((st_upds[1] as Dictionary)["proposed_notes"]).contains("2. Открывает"),
		"Stage 3 treatment keeps numbered gameplay steps inside SEQ. and Бит #N sections"
	)

	# 5. Flat numbered fallback ignores indented sub-items when no Tier 1 headers exist.
	var flat_nested: String = (
		"1. Pier Ambush\n"
		+ "  1. Option A — crane drops cargo.\n"
		+ "  2. Option B — searchlight sweeps.\n"
		+ "2. Hidden Ledger\n"
		+ "\t1. Option A — pry locker.\n"
		+ "\t2. Option B — interrogate watchman.\n"
	)
	var fn_upds: Array = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", flat_nested, "pitch", "en"
	)["beat_updates"]
	_check(
		fn_upds.size() == 2
		and str((fn_upds[0] as Dictionary)["coord"]) == "a0_r0_c0"
		and str((fn_upds[0] as Dictionary)["proposed_title"]) == "Pier Ambush"
		and str((fn_upds[0] as Dictionary)["proposed_notes"]).contains("1. Option A")
		and str((fn_upds[0] as Dictionary)["proposed_notes"]).contains("2. Option B")
		and str((fn_upds[1] as Dictionary)["coord"]) == "a0_r0_c1"
		and str((fn_upds[1] as Dictionary)["proposed_title"]) == "Hidden Ledger"
		and str((fn_upds[1] as Dictionary)["proposed_notes"]).contains("1. Option A")
		and str((fn_upds[1] as Dictionary)["proposed_notes"]).contains("2. Option B"),
		"Flat numbered fallback preserves indented nested sub-items inside parent beats"
	)


func _test_decoupled_synopsis_sync_preserves_beat_scripts() -> void:
	var proj: Dictionary = _make_test_project(false)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var cell0: Dictionary = cells["a0_r0_c0"]
	cell0["synopsis"] = "Current card synopsis"
	cell0["notes"] = "Stale legacy notes"
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	var existing_fountain: String = "INT. DOCK - NIGHT\n\nDETECTIVE\nKeep this scene intact.\n"
	bs["ch_1::b_1"] = existing_fountain

	# Proposal matching current synopsis is skipped even though legacy notes differ.
	var noop_props: Dictionary = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", "### SEQ. 0100 — Dock Arrival\nCurrent card synopsis\n", "story", "en"
	)
	_check(
		(noop_props["beat_updates"] as Array).is_empty(),
		"extract_from_narrative_output compares against BeatCardColors.get_cell_synopsis"
	)

	# New narrative output emits target_field == "synopsis" and preserves beat_scripts on apply.
	var pitch_props: Dictionary = PostGenExtractorCls.extract_from_narrative_output(
		proj, "ch_1", "1. Dock Ambush: Smugglers cut the pier lights.\n", "pitch", "en"
	)
	var p_upds: Array = pitch_props["beat_updates"]
	_check(
		p_upds.size() == 1
		and str((p_upds[0] as Dictionary).get("target_field", "")) == "synopsis"
		and str((p_upds[0] as Dictionary).get("current_notes", "")) == "Current card synopsis",
		"extract_from_narrative_output emits target_field 'synopsis' with current synopsis"
	)

	# Review dialog binds "synopsis" metadata as the primary beat target.
	var dlg_gd: GDScript = ResourceLoader.load("res://scripts/ui/post_gen_review_dialog.gd")
	var dlg: ConfirmationDialog = dlg_gd.new()
	root.add_child(dlg)
	dlg.call(&"populate_proposals", pitch_props)
	var dlg_sel: Dictionary = dlg.call(&"get_selected_payload")
	var dlg_upds: Array = dlg_sel.get("beat_updates", [])
	_check(
		dlg_upds.size() == 1
		and str((dlg_upds[0] as Dictionary).get("target_field", "")) == "synopsis",
		"PostGenReviewDialog binds 'synopsis' as primary beat text target"
	)
	root.remove_child(dlg)
	dlg.free()

	var colors_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_card_colors.gd")
	var stats: Dictionary = PostGenExtractorCls.apply_approved_sync(proj, pitch_props, dlg_sel)
	_check(
		bool(stats.get("changed", false))
		and str(cell0.get("synopsis", "")) == "Smugglers cut the pier lights."
		and str(colors_gd.call(&"get_cell_synopsis", cell0)) == "Smugglers cut the pier lights."
		and str(bs.get("ch_1::b_1", "")) == existing_fountain,
		"apply_approved_sync updates cell['synopsis'] and leaves beat_scripts untouched"
	)

	# Legacy target_field == "notes" alias still writes to cell["synopsis"] without touching script.
	var legacy_approved: Dictionary = {
		"new_characters": [], "new_locations": [], "beat_entity_tags": [],
		"beat_updates": [{
			"chapter_id": "ch_1", "coord": "a0_r0_c0",
			"target_field": "notes", "proposed_notes": "Legacy alias synopsis update"
		}]
	}
	var leg_stats: Dictionary = PostGenExtractorCls.apply_approved_sync(
		proj, legacy_approved, legacy_approved
	)
	_check(
		bool(leg_stats.get("changed", false))
		and str(cell0.get("synopsis", "")) == "Legacy alias synopsis update"
		and str(cell0.get("notes", "")) == "Stale legacy notes"
		and str(bs.get("ch_1::b_1", "")) == existing_fountain,
		"Legacy target_field 'notes' maps to cell['synopsis'] without altering notes or script"
	)


func _test_strict_user_lore_review_dialog() -> void:
	var proj_strict: Dictionary = _make_test_project(true)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj_strict)
	var props: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(
		proj_strict, beats[0], "INT. BUNKER - NIGHT\n\nSTRANGER\nStay back.\n"
	)
	var dlg_res: Resource = ResourceLoader.load("res://scripts/ui/post_gen_review_dialog.gd")
	var dlg_gd: GDScript = dlg_res as GDScript
	var dlg: ConfirmationDialog = dlg_gd.new()
	root.add_child(dlg)
	dlg.call(&"populate_proposals", props)
	_check(
		bool(props.get("strict_user_lore", false))
		and bool(dlg.call(&"is_strict_lore_warning_visible")),
		"PostGenReviewDialog highlights unregistered entities when strict_user_lore is enabled"
	)
	var captured: Dictionary = {}
	dlg.connect(&"sync_confirmed", func(sel: Dictionary) -> void: captured["sel"] = sel)
	dlg.call(&"confirm_for_test")
	var sel_d: Dictionary = captured.get("sel", {})
	_check(
		(sel_d.get("new_characters", []) as Array).size() == 1
		and (sel_d.get("new_locations", []) as Array).size() == 1
		and (sel_d.get("beat_entity_tags", []) as Array).size() == 2,
		"PostGenReviewDialog emits selected characters, locations, and beat_entity_tags"
	)
	root.remove_child(dlg)
	dlg.free()


func _test_script_importer_extraction_hook() -> void:
	var fountain_path: String = ProjectSettings.globalize_path(
		"user://exports/test_import_ext.fountain"
	)
	DirAccess.make_dir_recursive_absolute(fountain_path.get_base_dir())
	var f: FileAccess = FileAccess.open(fountain_path, FileAccess.WRITE)
	f.store_string(
		"Title: Harbor Noir\n\n# Chapter 1\n\nSEQ. 0100 — Pier\n\n"
		+ "INT. PIER OFFICE - NIGHT\n\nINSPECTOR K\nWhere is the manifest?\n"
	)
	f.close()
	var parsed: Dictionary = ScriptImporterCls.parse_file(fountain_path)
	DirAccess.remove_absolute(fountain_path)
	var imp_proj: Dictionary = parsed.get("project", {})
	var imp_props: Dictionary = parsed.get("extraction_proposals", {})
	_check(
		bool(parsed.get("ok", false))
		and EntityRegistryCls.get_entities(imp_proj).is_empty()
		and (imp_props.get("new_characters", []) as Array).size() == 1
		and (imp_props.get("new_locations", []) as Array).size() == 1
		and (imp_props.get("beat_entity_tags", []) as Array).size() == 2,
		"ScriptImporter offers extracted characters, locations, and entity_tags without auto-creating"
	)
	var stats: Dictionary = PostGenExtractorCls.apply_approved_sync(imp_proj, imp_props, imp_props)
	_check(
		bool(stats.get("changed", false))
		and EntityRegistryCls.get_entities(imp_proj).size() == 2
		and int(stats.get("tags_added", 0)) == 2,
		"Applying ScriptImporter proposals registers entities and populates beat entity_tags"
	)


func _test_single_step_undo_and_ui_sync() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var ev: Node = root.get_node_or_null("Events")
	_check(ds != null and ev != null, "DataStore and Events autoloads present")
	if ds == null or ev == null:
		return
	var created: Dictionary = ds.call(
		&"create_project", "PostGen Undo Test", 1, 2, 1, "Premise", "Chapter 1"
	)
	var pid: String = str(created.get("id", ""))
	var ch0: Dictionary = (created["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "synopsis": "Pre-sync synopsis", "notes": "Pre-sync notes",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"locked": false, "is_custom": false
	}
	(created["script"] as Dictionary)["beat_scripts"] = {
		"ch_1::b_1": "INT. HARBOR - NIGHT\n\nFog rolls in.\n"
	}
	ds.call(&"save_project", pid, created, "", "")
	ds.call(&"set_active_project", pid)

	var studio_scene: PackedScene = load("res://scenes/tabs/beat_studio_tab.tscn")
	var script_scene: PackedScene = load("res://scenes/tabs/screenplay_tab.tscn")
	var studio_tab: Control = studio_scene.instantiate()
	var script_tab: Control = script_scene.instantiate()
	root.add_child(studio_tab)
	root.add_child(script_tab)

	var pitch_btn: Node = studio_tab.get_node_or_null(^"%PitchBeatsBtn")
	_check(pitch_btn is Button, "BeatStudioTab Stage 1 PitchBeatsBtn exists")

	# Simulate Stage 1 pitch stream completion and review confirmation.
	ev.emit_signal(&"generation_started", "pitch")
	ev.emit_signal(&"token_received", "1. Dock Stakeout: ")
	ev.emit_signal(&"token_received", "Watch the smuggler boat dock.\n")
	ev.emit_signal(&"generation_finished", "")
	var studio_dlg: ConfirmationDialog = studio_tab.get(&"_review_dialog")
	var studio_sel: Dictionary = (
		studio_dlg.call(&"get_selected_payload") if studio_dlg != null else {}
	)
	_check(
		studio_dlg != null
		and (studio_sel.get("beat_updates", []) as Array).size() == 1,
		"Stage 1 pitch finish populates BeatStudioTab review dialog with beat update"
	)
	studio_dlg.call(&"confirm_for_test")
	var after_pitch: Dictionary = ds.call(&"load_project", pid)
	var p_cell: Dictionary = (
		(((after_pitch["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var colors_gd: GDScript = ResourceLoader.load("res://scripts/ui/beat_card_colors.gd")
	var p_bs: Dictionary = (after_pitch["script"] as Dictionary)["beat_scripts"]
	_check(
		str(colors_gd.call(&"get_cell_synopsis", p_cell)).contains("smuggler boat")
		and str(p_bs.get("ch_1::b_1", "")).contains("INT. HARBOR - NIGHT"),
		"Confirming BeatStudioTab pitch sync updates cell synopsis without altering beat_scripts"
	)

	# Undo once should restore pre-sync synopsis.
	var undid_pitch: bool = bool(ds.call(&"undo_project"))
	var reverted_pitch: Dictionary = ds.call(&"load_project", pid)
	var rev_p_cell: Dictionary = (
		(((reverted_pitch["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	_check(
		undid_pitch and str(rev_p_cell.get("synopsis", "")) == "Pre-sync synopsis",
		"Single Undo restores exact pre-sync beat synopsis after Stage 1 pitch sync"
	)

	# Simulate ScreenplayTab AI draft finish with unregistered speaker + scene heading.
	var draft_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(reverted_pitch)
	script_tab.set(&"_ai_draft_active", true)
	script_tab.set(&"_ai_draft_mode", "replace")
	script_tab.set(&"_ai_draft_key", "ch_1::b_1")
	script_tab.set(&"_ai_draft_seq", "0100")
	script_tab.set(&"_ai_draft_beat", draft_beats[0])
	script_tab.set(&"_ai_draft_prefix", "")
	script_tab.set(
		&"_ai_draft_buffer",
		"INT. SUBWAY TUNNEL - NIGHT\n\nAGENT VERA\nThe signal is dead.\n"
	)
	script_tab.call(&"_on_generation_finished", "")
	var after_ai_draft: Dictionary = ds.call(&"load_project", pid)
	var ad_cell: Dictionary = (
		(((after_ai_draft["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var ad_bs: Dictionary = (after_ai_draft["script"] as Dictionary)["beat_scripts"]
	_check(
		str(ad_bs.get("ch_1::b_1", "")).contains("INT. SUBWAY TUNNEL - NIGHT")
		and str(ad_cell.get("synopsis", "")) == "Pre-sync synopsis"
		and str(ad_cell.get("notes", "")) == "Pre-sync notes",
		"ScreenplayTab AI draft updates beat_scripts without altering cell synopsis or notes"
	)
	var scr_dlg: ConfirmationDialog = script_tab.get(&"_review_dialog")
	var scr_sel: Dictionary = scr_dlg.call(&"get_selected_payload") if scr_dlg != null else {}
	_check(
		scr_dlg != null
		and (scr_sel.get("new_characters", []) as Array).size() == 1
		and (scr_sel.get("new_locations", []) as Array).size() == 1,
		"ScreenplayTab draft finish populates review dialog with speaker and location"
	)
	scr_dlg.call(&"confirm_for_test")
	var after_scr: Dictionary = ds.call(&"load_project", pid)
	var ents_after: Array = EntityRegistryCls.get_entities(after_scr)
	var s_cell: Dictionary = (
		(((after_scr["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var s_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(s_cell.get("entity_tags"))
	_check(
		ents_after.size() == 2
		and (s_tags["character_ids"] as Array).size() == 1
		and (s_tags["location_ids"] as Array).size() == 1,
		"Confirming ScreenplayTab review dialog registers entities and tags beat in one save"
	)

	# Single Undo must revert both newly registered entities and beat entity_tags.
	var ac_provider: Variant = script_tab.get(&"_autocomplete")
	var ac_ok: bool = ac_provider != null
	_check(ac_ok, "ScreenplayTab refreshes autocomplete index after entity sync")
	var undid_scr: bool = bool(ds.call(&"undo_project"))
	var reverted_scr: Dictionary = ds.call(&"load_project", pid)
	var rev_s_cell: Dictionary = (
		(((reverted_scr["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var rev_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(rev_s_cell.get("entity_tags"))
	_check(
		undid_scr and EntityRegistryCls.get_entities(reverted_scr).is_empty()
		and (rev_tags["character_ids"] as Array).is_empty()
		and (rev_tags["location_ids"] as Array).is_empty(),
		"Single Undo reverts all extracted entities and beat entity_tags atomically"
	)

	# Simulate ScreenplayTab AI structural repair and verify synopsis/notes remain untouched.
	script_tab.set(&"_ai_draft_active", true)
	script_tab.set(&"_ai_repair_active", true)
	script_tab.set(&"_ai_draft_mode", "replace")
	script_tab.set(&"_ai_draft_key", "ch_1::b_1")
	script_tab.set(&"_ai_draft_seq", "0100")
	script_tab.set(&"_ai_draft_beat", draft_beats[0])
	script_tab.set(&"_ai_draft_prefix", "")
	script_tab.set(
		&"_ai_draft_buffer",
		"EXT. SUBWAY EXIT - NIGHT\n\nAGENT VERA\nWe climb out.\n"
	)
	script_tab.call(&"_on_generation_finished", "")
	var after_repair: Dictionary = ds.call(&"load_project", pid)
	var ar_cell: Dictionary = (
		(((after_repair["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var ar_bs: Dictionary = (after_repair["script"] as Dictionary)["beat_scripts"]
	_check(
		str(ar_bs.get("ch_1::b_1", "")).contains("EXT. SUBWAY EXIT - NIGHT")
		and str(ar_cell.get("synopsis", "")) == "Pre-sync synopsis"
		and str(ar_cell.get("notes", "")) == "Pre-sync notes",
		"ScreenplayTab AI repair updates beat_scripts without altering cell synopsis or notes"
	)

	# Simulate Stage 3 treatment finish in BeatStudioTab and verify synopsis sync + Undo.
	ev.emit_signal(&"generation_started", "story")
	ev.emit_signal(&"token_received", "### SEQ. 0100 — Stormy Harbor\n")
	ev.emit_signal(&"token_received", "Hero inspects the pier, but finds a sabotaged valve.\n")
	ev.emit_signal(&"generation_finished", "")
	var treat_sel: Dictionary = (
		studio_dlg.call(&"get_selected_payload") if studio_dlg != null else {}
	)
	_check(
		(treat_sel.get("beat_updates", []) as Array).size() == 1,
		"Stage 3 treatment finish populates BeatStudioTab review dialog with beat synopsis"
	)
	studio_dlg.call(&"confirm_for_test")
	var after_treat: Dictionary = ds.call(&"load_project", pid)
	var t_cell: Dictionary = (
		(((after_treat["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	var t_bs: Dictionary = (after_treat["script"] as Dictionary)["beat_scripts"]
	_check(
		str(colors_gd.call(&"get_cell_synopsis", t_cell)).contains("sabotaged valve")
		and str(t_bs.get("ch_1::b_1", "")).contains("EXT. SUBWAY EXIT - NIGHT"),
		"Confirming Stage 3 treatment sync updates cell synopsis without altering beat_scripts"
	)
	var undid_treat: bool = bool(ds.call(&"undo_project"))
	var rev_treat: Dictionary = ds.call(&"load_project", pid)
	var rev_t_cell: Dictionary = (
		(((rev_treat["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	)["a0_r0_c0"]
	_check(
		undid_treat and not str(rev_t_cell.get("synopsis", "")).contains("sabotaged valve"),
		"Single Undo restores pre-sync beat synopsis after Stage 3 treatment sync"
	)

	root.remove_child(studio_tab)
	root.remove_child(script_tab)
	studio_tab.free()
	script_tab.free()
	ds.call(&"delete_project", pid)
