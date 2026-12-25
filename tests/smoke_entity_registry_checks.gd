extends RefCounted
## Smoke checks for PR #23 EntityRegistry v2 schema, beat tags, validation, exports, and prompts.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


## Verifies EntityRegistry schema v2 compatibility, beat tags, validation, exports, and prompts.
static func test_entity_registry_and_beat_tags(
	root: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var legacy_v2: Dictionary = {
		"schema_version": 2,
		"id": "legacy_v2_ent",
		"title": "Legacy V2",
		"active_chapter_id": "ch_1",
		"bible": {
			"characters": "Josephine K - detective\nMechanic Orlov",
			"world": "Flooded Dock",
			"items": "Silver Revolver",
			"enemies": "Bio Diver",
			"protagonist": "Bella",
			"tone_constraints": "Gritty noir",
			"strict_user_lore": true
		},
		"chapters": [{
			"id": "ch_1", "chapter_num": 1, "title": "Ch 1",
			"matrix": {
				"act_count": 1, "cols_per_act": 2, "rows": 1,
				"cells": {
					"a0_r0_c0": {
						"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Dock Arrival",
						"beat_ids": [1], "notes": ""
					}
				}
			}
		}]
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(legacy_v2)
	var norm_bible: Dictionary = norm["bible"]
	check_fn.call(
		int(norm.get("schema_version", 0)) == 2
		and str(norm_bible.get("characters", "")).contains("Josephine K")
		and str(norm_bible.get("tone_constraints", "")) == "Gritty noir"
		and norm_bible.get("entities") is Array,
		"V2 normalize_project preserves 6 prose fields and initializes bible.entities"
	)
	var seeded: int = EntityRegistryCls.seed_entities_from_prose(norm)
	var seeded_again: int = EntityRegistryCls.seed_entities_from_prose(norm)
	check_fn.call(
		seeded >= 5 and seeded_again == 0,
		"EntityRegistry.seed_entities_from_prose seeds once idempotently (%d, %d)" % [
			seeded, seeded_again
		]
	)
	var ent_char: Dictionary = EntityRegistryCls.create_entity(
		norm, "character", "Inspector Volkov", "inspector_volkov", ["Volkov"], "Lead investigator"
	)
	var ent_item: Dictionary = EntityRegistryCls.create_entity(
		norm, "item", "Brass Key", "brass_key", [], "Opens floodgate"
	)
	var cid: String = str(ent_char.get("id", ""))
	var iid: String = str(ent_item.get("id", ""))
	check_fn.call(
		cid.begins_with("ent_") and iid.begins_with("ent_") and cid != iid,
		"EntityRegistry assigns immutable unique ent_<n> IDs (%s, %s)" % [cid, iid]
	)
	var ch0: Dictionary = (norm["chapters"] as Array)[0]
	var cell0: Dictionary = ((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	var dlg_res: Resource = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var dlg_gd: GDScript = dlg_res as GDScript
	var dlg: ConfirmationDialog = dlg_gd.new()
	root.add_child(dlg)
	var saved_box: Dictionary = {}
	dlg.connect(&"slot_saved", func(_ck: String, cd: Dictionary) -> void: saved_box["cell"] = cd)
	var seeded_cell: Dictionary = cell0.duplicate(true)
	seeded_cell["entity_tags"] = {
		"character_ids": [cid], "location_ids": [], "item_ids": [iid], "enemy_ids": []
	}
	dlg.call(&"open_for_cell", "a0_r0_c0", seeded_cell, "0100", EntityRegistryCls.get_entities(norm))
	dlg.call(&"_on_confirmed")
	root.remove_child(dlg)
	dlg.free()
	var saved_cell: Dictionary = saved_box.get("cell", {})
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = saved_cell
	var beats_a: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(norm)
	var slugs_a: Array = beats_a[0].get("entity_slugs", [])
	var names_a: Array = beats_a[0].get("entity_names", [])
	check_fn.call(
		slugs_a.has("inspector_volkov") and slugs_a.has("brass_key")
		and names_a.has("Inspector Volkov"),
		"BeatSlotDialog saves entity_tags and ScreenplayModel resolves slugs and names"
	)
	ent_char["display_name"] = "Captain Volkov"
	var beats_b: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(norm)
	check_fn.call(
		(beats_b[0].get("entity_names", []) as Array).has("Captain Volkov"),
		"Renaming entity display_name propagates via immutable ent_<n> ID"
	)
	var bs: Dictionary = (norm["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = (
		"INT. DOCK - NIGHT\n\nVOLKOV (V.O.)\nCheck the lock.\n\nMYSTERY VOICE\nTurn back."
	)
	var val_ok: Dictionary = ScreenplayModelCls.validate_project_screenplay(norm)
	var unk: Array = val_ok.get("unknown_speakers", [])
	check_fn.call(
		not bool(val_ok.get("valid", true)) and unk.size() == 1
		and str((unk[0] as Dictionary).get("speaker", "")) == "MYSTERY VOICE",
		"Screenplay validation accepts alias/V.O. and flags unknown speaker cue"
	)
	(norm_bible["entities"] as Array).append({
		"id": "ent_999", "slug": "brass_key", "type": "item",
		"display_name": "Duplicate Key", "aliases": [], "summary": ""
	})
	var refs_before: Array[Dictionary] = EntityRegistryCls.find_referencing_beats(norm, iid)
	check_fn.call(refs_before.size() == 1, "find_referencing_beats locates tagged beat")
	(norm_bible["entities"] as Array).erase(ent_item)
	var val_bad: Dictionary = ScreenplayModelCls.validate_project_screenplay(norm)
	check_fn.call(
		not (val_bad.get("missing_entity_ids", []) as Array).is_empty(),
		"Screenplay validation flags dangling entity ID after deletion"
	)
	(norm_bible["entities"] as Array).append(ent_item)
	var val_dup: Dictionary = ScreenplayModelCls.validate_project_screenplay(norm)
	check_fn.call(
		not (val_dup.get("duplicate_slugs", []) as Array).is_empty(),
		"Screenplay validation flags duplicate entity slugs"
	)
	var f_out: String = ScreenplayModelCls.export_project_fountain(norm, "", "en")
	var gdd_out: String = ProjectSchemaCls.format_one_page_gdd_markdown(norm, "en")
	check_fn.call(
		f_out.contains("# character:inspector_volkov") and f_out.contains("# item:brass_key"),
		"Fountain export emits # type:slug metadata tag lines"
	)
	check_fn.call(
		gdd_out.contains("### Entity Registry") and gdd_out.contains("# character:inspector_volkov"),
		"One-Page GDD export includes Entity Registry and per-beat # tags"
	)
	var empty_mods: Array[String] = []
	var prompt_res_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats_b, norm_bible, "harmon", "", empty_mods, "en"
	)
	var prompt_res: Dictionary = prompt_res_v if prompt_res_v is Dictionary else {}
	var usr_prompt: String = str(prompt_res.get("user", ""))
	check_fn.call(
		usr_prompt.contains("REGISTERED ENTITIES:") and usr_prompt.contains("Captain Volkov")
		and usr_prompt.contains("Entities: Captain Volkov"),
		"AIBackend prompt includes registered entities alongside prose lore"
	)

	_test_cyrillic_transliteration_and_ru_prompts(check_fn)


## Verifies Cyrillic slug transliteration, prose seeding/migration, and Russian prompt badges.
static func _test_cyrillic_transliteration_and_ru_prompts(check_fn: Callable) -> void:
	var slug_a: String = EntityRegistryCls.sanitize_slug("Капитан Волков")
	var slug_b: String = EntityRegistryCls.sanitize_slug("Ёжик в тумане")
	var slug_c: String = EntityRegistryCls.sanitize_slug("Объект Щит-7")
	check_fn.call(
		slug_a == "kapitan_volkov" and slug_b == "yozhik_v_tumane" and slug_c == "obekt_shchit_7"
		and EntityRegistryCls.is_valid_slug(slug_a)
		and EntityRegistryCls.is_valid_slug(slug_b)
		and EntityRegistryCls.is_valid_slug(slug_c),
		"EntityRegistry.sanitize_slug transliterates Cyrillic to valid ASCII slugs (%s, %s, %s)"
		% [slug_a, slug_b, slug_c]
	)

	var ru_seed_proj: Dictionary = ProjectSchemaCls.create_game_project("ru_seed_test", "Русский тест")
	var seed_bible: Dictionary = ru_seed_proj["bible"]
	seed_bible["protagonist"] = "Инспектор Орлов — следователь"
	seed_bible["characters"] = "Механик Щукин — инженер дока"
	seed_bible["world"] = "Затопленный Док — старый порт"
	seed_bible["items"] = "Латунный Ключ — открывает шлюз"
	seed_bible["enemies"] = "Глубоководный Дайвер — враг в броне"
	var seeded_ru: int = EntityRegistryCls.seed_entities_from_prose(ru_seed_proj)
	var ru_ents: Array = EntityRegistryCls.get_entities(ru_seed_proj)
	var all_valid_slugs: bool = (seeded_ru == 5 and ru_ents.size() == 5)
	for ent_v: Variant in ru_ents:
		if ent_v is Dictionary:
			var sl: String = str((ent_v as Dictionary).get("slug", ""))
			if not EntityRegistryCls.is_valid_slug(sl) or sl.begins_with("entity"):
				all_valid_slugs = false
	check_fn.call(
		all_valid_slugs,
		"Cyrillic seed_entities_from_prose creates all 5 entities with readable ASCII slugs (%d)"
		% seeded_ru
	)

	var ru_mig_proj: Dictionary = ProjectSchemaCls.create_game_project("ru_mig_test", "Миграция")
	var mig_bible: Dictionary = ru_mig_proj["bible"]
	mig_bible["protagonist"] = "Капитан Белла — командир\nМеханики: Крюк-кошка и фонарь"
	mig_bible["characters"] = "Доктор Ежов — учёный"
	mig_bible["items"] = "Серебряный Револьвер — табельное оружие"
	mig_bible["enemies"] = "Теневой Страж — патрульный"
	var mig_cnt: int = EntityRegistryCls.auto_migrate_bible_prose(ru_mig_proj)
	check_fn.call(
		mig_cnt == 4 and str(mig_bible.get("gameplay_mechanics", "")).contains("Крюк-кошка"),
		"Cyrillic auto_migrate_bible_prose migrates all 4 entities and keeps RU mechanics (%d)"
		% mig_cnt
	)

	var manual_ru: Dictionary = EntityRegistryCls.create_entity(
		ru_mig_proj, "character", "Следователь Громов", "", ["Громов"], "Сыщик", true
	)
	var man_slug: String = str(manual_ru.get("slug", ""))
	check_fn.call(
		man_slug == "sledovatel_gromov",
		"Manual create_entity on Cyrillic name produces transliterated slug (%s)" % man_slug
	)

	var ru_protag_txt: String = EntityRegistryCls.format_protagonists_for_prompt(mig_bible, "ru")
	var ru_ents_txt: String = EntityRegistryCls.format_entities_for_prompt(mig_bible, "ru")
	check_fn.call(
		ru_protag_txt.contains("Псевдонимы: Громов")
		and not ru_protag_txt.contains("Aliases:")
		and ru_ents_txt.contains("[ПЕРСОНАЖ ★ ПРОТАГОНИСТ]")
		and ru_ents_txt.contains("[ПРЕДМЕТ]")
		and ru_ents_txt.contains("[ВРАГ]")
		and not ru_ents_txt.contains("CHARACTER ★ PROTAGONIST"),
		"EntityRegistry RU prompt formatters emit Russian type badges and alias labels"
	)
