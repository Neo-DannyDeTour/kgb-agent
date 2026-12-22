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
