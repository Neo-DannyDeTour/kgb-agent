## Smoke checks for Wave 2B: Game Bible per-entity card lists, protagonist flag, and migration.
extends SceneTree

## Preloaded schema helper.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Preloaded entity registry helper.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Counters used when executed standalone via `--script`.
var _passes: int = 0
var _failures: int = 0


## Entry point for standalone headless execution.
func _init() -> void:
	call_deferred("_run_standalone")


## Runs all Wave 2B checks and quits with status 0/1.
func _run_standalone() -> void:
	var ai_node: Node = root.get_node_or_null("AIBackend")
	run_all(root, ai_node, _record_check)
	print("Wave 2B Bible Checks: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


## Runs all Wave 2B Game Bible checks using the caller's assertion callback.
static func run_all(root_node: Node, ai_backend: Node, check_fn: Callable) -> void:
	_test_protagonist_persistence_and_sorting(root_node, check_fn)
	_test_auto_migration_from_legacy_prose(check_fn)
	_test_gameplay_mechanics_roundtrip(check_fn)
	_test_ai_and_gdd_serialization(ai_backend, check_fn)
	_test_beat_studio_mount_and_visibility(root_node, check_fn)


## Verifies `is_protagonist` persists across normalization and pins cards to the top.
static func _test_protagonist_persistence_and_sorting(
	root_node: Node,
	check_fn: Callable
) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("v22_p1", "Bible Test")
	var npca: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Mechanic Orlov", "mechanic_orlov", ["Orlov"], "Fixes pumps", false,
		"Mentor"
	)
	var hero: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Bella Bittersweet", "bella_bittersweet", ["Bella"], "Noir detective",
		true, "Protagonist Detective"
	)
	var item_ent: Dictionary = EntityRegistryCls.create_entity(
		proj, "item", "Brass Key", "brass_key", [], "Opens floodgate", true
	)
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var norm_chars: Array[Dictionary] = EntityRegistryCls.get_entities_of_type(norm, "character")
	check_fn.call(
		norm_chars.size() == 2
		and str(norm_chars[0].get("id", "")) == str(hero.get("id", ""))
		and bool(norm_chars[0].get("is_protagonist", false))
		and str(norm_chars[0].get("role", "")) == "Protagonist Detective"
		and str(norm_chars[1].get("id", "")) == str(npca.get("id", ""))
		and not bool(norm_chars[1].get("is_protagonist", false)),
		"EntityRegistry persists is_protagonist & role and pins protagonist first"
	)
	var norm_items: Array[Dictionary] = EntityRegistryCls.get_entities_of_type(norm, "item")
	check_fn.call(
		norm_items.size() == 1 and not bool(norm_items[0].get("is_protagonist", false))
		and str(item_ent.get("type", "")) == "item",
		"Non-character entities ignore is_protagonist flag"
	)

	var panel_res: Resource = ResourceLoader.load("res://scripts/ui/game_bible_cards_panel.gd")
	var panel_gd: GDScript = panel_res as GDScript
	var panel: VBoxContainer = panel_gd.new()
	root_node.add_child(panel)
	panel.call(&"set_project", norm)
	var emitted: Array[String] = []
	panel.connect(
		&"bible_entities_changed",
		func(label: String, _msg: String) -> void: emitted.append(label)
	)
	var ord_before: Array = panel.call(&"get_ordered_entities", "character")
	var first_before: String = str((ord_before[0] as Dictionary).get("display_name", ""))
	var promoted: bool = bool(panel.call(&"toggle_protagonist", str(npca.get("id", ""))))
	var ord_after: Array = panel.call(&"get_ordered_entities", "character")
	var demoted: bool = not bool(panel.call(&"toggle_protagonist", str(hero.get("id", ""))))
	var ord_final: Array = panel.call(&"get_ordered_entities", "character")
	check_fn.call(
		first_before == "Bella Bittersweet"
		and promoted and demoted and emitted.size() == 2
		and str((ord_final[0] as Dictionary).get("display_name", "")) == "Mechanic Orlov"
		and ord_after.size() == 2,
		"GameBibleCardsPanel pins protagonists first and toggles is_protagonist cleanly"
	)
	root_node.remove_child(panel)
	panel.free()


## Verifies one-time auto-migration from legacy prose fields and mechanics line splitting.
static func _test_auto_migration_from_legacy_prose(check_fn: Callable) -> void:
	var legacy: Dictionary = {
		"schema_version": 2,
		"id": "v22_mig",
		"title": "Legacy Mig",
		"active_chapter_id": "ch_1",
		"bible": {
			"protagonist": "Bella - Trenchcoat detective\nMechanics: Grapple, stealth takedown",
			"characters": "Bella - Duplicate name\nChief Kowalski - Harbor boss",
			"world": "Flooded Dock",
			"items": "Silver Revolver - Six-shot relic",
			"enemies": "Bio Diver - Armored threat",
			"tone_constraints": "Noir",
			"strict_user_lore": true
		},
		"chapters": [{"id": "ch_1", "chapter_num": 1, "title": "Ch 1"}]
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(legacy)
	var added_first: int = EntityRegistryCls.auto_migrate_bible_prose(norm)
	var added_second: int = EntityRegistryCls.auto_migrate_bible_prose(norm)
	var bible: Dictionary = norm["bible"]
	var protags: Array[Dictionary] = EntityRegistryCls.get_protagonists(bible)
	var chars: Array[Dictionary] = EntityRegistryCls.get_entities_of_type(norm, "character")
	var items: Array[Dictionary] = EntityRegistryCls.get_entities_of_type(norm, "item")
	var enemies: Array[Dictionary] = EntityRegistryCls.get_entities_of_type(norm, "enemy")
	var locs: Array[Dictionary] = EntityRegistryCls.get_entities_of_type(norm, "location")
	check_fn.call(
		added_first == 4 and added_second == 0
		and protags.size() == 1 and str(protags[0].get("display_name", "")) == "Bella"
		and chars.size() == 2 and str(chars[0].get("display_name", "")) == "Bella"
		and items.size() == 1 and enemies.size() == 1 and locs.is_empty()
		and str(bible.get("gameplay_mechanics", "")).contains("Grapple, stealth takedown")
		and str(bible.get("world", "")) == "Flooded Dock",
		"auto_migrate_bible_prose migrates legacy prose once and splits mechanics cleanly"
	)


## Verifies `gameplay_mechanics` defaults, persists, and normalizes with SCHEMA_VERSION = 2.
static func _test_gameplay_mechanics_roundtrip(check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("v22_mech", "Mech Test")
	var bible: Dictionary = proj["bible"]
	var had_default: bool = bible.has("gameplay_mechanics")
	bible["gameplay_mechanics"] = "Grapple hook, lantern recharge, sanity meter"
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var norm_bible: Dictionary = norm["bible"]
	check_fn.call(
		ProjectSchemaCls.SCHEMA_VERSION == 2
		and int(norm.get("schema_version", 0)) == 2
		and had_default
		and str(norm_bible.get("gameplay_mechanics", ""))
		== "Grapple hook, lantern recharge, sanity meter",
		"SCHEMA_VERSION stays 2 and gameplay_mechanics round-trips through normalize_project"
	)


## Verifies AI prompts and One-Page GDD highlight protagonist entities and gameplay_mechanics.
static func _test_ai_and_gdd_serialization(ai_backend: Node, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("v22_ser", "Ser Test")
	var bible: Dictionary = proj["bible"]
	bible["gameplay_mechanics"] = "Parry window, grapple tether"
	bible["protagonist"] = "LegacyFallbackHero"
	EntityRegistryCls.create_entity(
		proj, "character", "Kira Vance", "kira_vance", ["Kira"], "Lead diver", true, "Hero"
	)
	EntityRegistryCls.create_entity(
		proj, "character", "Old Scribe", "old_scribe", [], "Archive keeper", false, "Mentor"
	)
	var gdd_en: String = ProjectSchemaCls.format_one_page_gdd_markdown(proj, "en")
	var gdd_ru: String = ProjectSchemaCls.format_one_page_gdd_markdown(proj, "ru")
	var idx_kira_gdd: int = gdd_en.find("Kira Vance")
	var idx_scribe_gdd: int = gdd_en.find("Old Scribe")
	check_fn.call(
		gdd_en.contains("★ Kira Vance")
		and gdd_en.contains("Gameplay Mechanics")
		and gdd_en.contains("Parry window, grapple tether")
		and gdd_en.contains("★ PROTAGONIST")
		and not gdd_en.contains("LegacyFallbackHero")
		and idx_kira_gdd >= 0 and idx_scribe_gdd > idx_kira_gdd
		and gdd_ru.contains("Геймплейные механики")
		and gdd_ru.contains("★ ПРОТАГОНИСТ"),
		"One-Page GDD EN/RU highlights protagonist first and includes gameplay_mechanics"
	)

	if ai_backend == null:
		check_fn.call(false, "AIBackend available for Wave 2B prompt serialization test")
		return
	var beats: Array[Dictionary] = [{"beat_ids": [1], "custom_title": "Dock", "notes": ""}]
	var empty_mods: Array[String] = []
	var res_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats, bible, "none", "", empty_mods, "en"
	)
	var res: Dictionary = res_v if res_v is Dictionary else {}
	var usr_txt: String = str(res.get("user", ""))
	var scr_v: Variant = ai_backend.call(
		&"build_screenplay_beat_prompt", beats[0], "Ch 1", bible, "", "en"
	)
	var scr_res: Dictionary = scr_v if scr_v is Dictionary else {}
	var scr_usr: String = str(scr_res.get("user", ""))
	var pos_kira_p: int = usr_txt.find("★ Kira Vance")
	var pos_scribe_p: int = usr_txt.find("Old Scribe")
	check_fn.call(
		usr_txt.contains("PROTAGONIST:")
		and usr_txt.contains("★ Kira Vance")
		and not usr_txt.contains("CHARACTER ★ PROTAGONIST] Kira Vance")
		and usr_txt.contains("GAMEPLAY MECHANICS:")
		and usr_txt.contains("Parry window, grapple tether")
		and not usr_txt.contains("LegacyFallbackHero")
		and pos_kira_p >= 0 and pos_scribe_p > pos_kira_p
		and scr_usr.contains("PROTAGONIST:")
		and scr_usr.contains("★ Kira Vance")
		and not scr_usr.contains("CHARACTER ★ PROTAGONIST] Kira Vance")
		and scr_usr.contains("GAMEPLAY MECHANICS:"),
		"AI prompts serialize protagonist entity prominently and include GAMEPLAY MECHANICS"
	)


## Verifies BeatStudioTab hides legacy prose boxes and mounts GameBibleCardsPanel & MechanicsEdit.
static func _test_beat_studio_mount_and_visibility(root_node: Node, check_fn: Callable) -> void:
	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if not (bs_res is PackedScene):
		check_fn.call(false, "BeatStudioTab scene loads for Wave 2B test")
		return
	var bs: Node = (bs_res as PackedScene).instantiate()
	root_node.add_child(bs)
	var cards_panel: Node = bs.find_child("GameBibleCardsPanel", true, false)
	var mech_edit: Control = bs.find_child("MechanicsEdit", true, false) as Control
	var world_box: Control = bs.find_child("WorldBox", true, false) as Control
	var tone_box: Control = bs.find_child("ToneBox", true, false) as Control
	var chars_box: Control = bs.find_child("CharactersBox", true, false) as Control
	var items_box: Control = bs.find_child("ItemsBox", true, false) as Control
	var enemies_box: Control = bs.find_child("EnemiesBox", true, false) as Control
	var protag_box: Control = bs.find_child("ProtagonistBox", true, false) as Control
	check_fn.call(
		cards_panel != null
		and mech_edit != null and mech_edit.visible
		and world_box != null and world_box.visible
		and tone_box != null and tone_box.visible
		and chars_box != null and not chars_box.visible
		and items_box != null and not items_box.visible
		and enemies_box != null and not enemies_box.visible
		and protag_box != null and not protag_box.visible,
		"BeatStudioTab mounts GameBibleCardsPanel, shows Mechanics/World/Tone, hides 4 legacy boxes"
	)
	root_node.remove_child(bs)
	bs.free()


## Standalone pass/fail recorder.
func _record_check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)
