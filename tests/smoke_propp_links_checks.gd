## Automated checks for typed Propp entity links, morphology warnings, and card `framework_meta`.
extends RefCounted

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const ProppFormulaParserCls = preload("res://scripts/ui/propp_formula_parser.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


## Runs all Propp link, morphology validator, and immutable card metadata checks.
static func run_all(
	root: Node,
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	_test_legacy_and_structured_archetypes(ai_backend, check_fn)
	_test_entity_rename_delete_and_protagonist_default(root, ai_backend, check_fn)
	_test_morphology_validator_and_palette_warnings(root, data_store, check_fn)
	_test_formula_cards_sphere_tags_and_framework_meta(root, data_store, check_fn)
	_test_deck_cards_and_metadata_preservation(data_store, check_fn)


## Verifies legacy v2 plain-text archetypes load cleanly alongside structured entity bindings.
static func _test_legacy_and_structured_archetypes(
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var legacy_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"propp_legacy_v2", "Legacy Tale", "Ch 1"
	)
	var legacy_bible: Dictionary = legacy_proj["bible"]
	legacy_bible["propp_archetypes"] = {
		"hero": "  Ivan Tsarevich  ",
		"villain": "Koschei",
		"donor": "Baba Yaga",
		"helper": "Grey Wolf",
		"princess": "Vasilisa",
		"dispatcher": "Tsar",
		"false_hero": "Elder Brothers"
	}
	var norm_leg: Dictionary = ProjectSchemaCls.normalize_project(legacy_proj)
	var leg_arch: Dictionary = (norm_leg["bible"] as Dictionary).get("propp_archetypes", {})
	check_fn.call(
		str(leg_arch.get("hero", "")) == "Ivan Tsarevich"
		and str(leg_arch.get("false_hero", "")) == "Elder Brothers"
		and leg_arch.size() == 7,
		"Legacy v2 plain-text bible['propp_archetypes'] loads all 7 values cleanly"
	)

	var struct_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"propp_struct_v2", "Typed Tale", "Ch 1"
	)
	var hero_ent: Dictionary = EntityRegistryCls.create_entity(
		struct_proj, "character", "Gordon Freeman", "gordon_freeman",
		[], "MIT theoretical physicist", true, "Scientist"
	)
	var hero_id: String = str(hero_ent.get("id", ""))
	var s_bible: Dictionary = struct_proj["bible"]
	s_bible["propp_archetypes"] = {
		"hero": {"entity_id": hero_id, "label": "Gordon Freeman"},
		"villain": "Dr. Breen"
	}
	var norm_s: Dictionary = ProjectSchemaCls.normalize_project(struct_proj)
	var s_arch: Dictionary = (norm_s["bible"] as Dictionary).get("propp_archetypes", {})
	var hero_bind_var: Variant = s_arch.get("hero")
	var hero_bind: Dictionary = hero_bind_var if hero_bind_var is Dictionary else {}
	check_fn.call(
		str(hero_bind.get("entity_id", "")) == hero_id
		and str(hero_bind.get("label", "")) == "Gordon Freeman"
		and str(s_arch.get("villain", "")) == "Dr. Breen",
		"ProjectSchema.normalize_propp_archetypes preserves structured bindings and plain strings"
	)

	var beat_rows: Array[Dictionary] = [{"act": 0, "beat_ids": [11], "notes": "Escape"}]
	var empty_mods: Array[String] = []
	var pr_var: Variant = ai_backend.call(
		&"assemble_full_prompt", beat_rows, norm_s["bible"], "propp", "", empty_mods, "en"
	)
	var usr_txt: String = str((pr_var as Dictionary).get("user", "")) if pr_var is Dictionary else ""
	check_fn.call(
		usr_txt.contains("Gordon Freeman") and usr_txt.contains("Scientist")
		and usr_txt.contains("MIT theoretical physicist"),
		"AIBackend._format_propp_archetypes_block resolves entity_id to name, role, and summary"
	)


## Verifies rename refresh, delete fallback preservation, and defaulting empty hero to protagonist.
static func _test_entity_rename_delete_and_protagonist_default(
	root: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var helper_scr: GDScript = ResourceLoader.load("res://scripts/ui/propp_studio_helper.gd")
	var proj: Dictionary = ProjectSchemaCls.create_game_project("propp_sync", "Sync Ops", "Ch 1")
	var protag: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Alyx Vance", "alyx_vance",
		[], "Resistance engineer", true, "Scout"
	)
	var villain: Dictionary = EntityRegistryCls.create_entity(
		proj, "enemy", "Combine Advisor", "combine_advisor",
		[], "Psychic overlord", false, "Boss"
	)
	var pid: String = str(protag.get("id", ""))
	var vid: String = str(villain.get("id", ""))
	var bible: Dictionary = proj["bible"]

	var did_default: bool = bool(helper_scr.call(&"default_empty_hero_to_protagonist", bible))
	var hero_parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(
		(bible["propp_archetypes"] as Dictionary).get("hero")
	)
	check_fn.call(
		did_default and str(hero_parsed.get("entity_id", "")) == pid,
		"default_empty_hero_to_protagonist binds empty hero slot to active protagonist"
	)

	(bible["propp_archetypes"] as Dictionary)["villain"] = ProppArchetypeLinksCls.make_binding(
		vid, "Combine Advisor"
	)

	var form: VBoxContainer = VBoxContainer.new()
	var macro: VBoxContainer = VBoxContainer.new()
	root.add_child(form)
	root.add_child(macro)
	var refs: Dictionary = helper_scr.call(&"build_stage2_propp_ui", form, macro, Callable())
	helper_scr.call(&"apply_archetypes_to_ui", refs, bible)

	protag["display_name"] = "Commander Alyx"
	EntityRegistryCls.sync_propp_archetype_labels(proj)
	helper_scr.call(&"apply_archetypes_to_ui", refs, bible)
	var edits_d: Dictionary = refs.get("edits", {})
	var hero_edit: LineEdit = edits_d.get("hero") as LineEdit
	var beat_rows: Array[Dictionary] = [{"act": 0, "beat_ids": [11], "notes": "Raid"}]
	var empty_mods: Array[String] = []
	var pr_var: Variant = ai_backend.call(
		&"assemble_full_prompt", beat_rows, bible, "propp", "", empty_mods, "en"
	)
	var usr_txt: String = str((pr_var as Dictionary).get("user", "")) if pr_var is Dictionary else ""
	check_fn.call(
		hero_edit != null and hero_edit.text == "Commander Alyx"
		and usr_txt.contains("Commander Alyx"),
		"Renaming a bound entity updates Stage 2 Propp UI and AI prompt output automatically"
	)

	var cleared: int = EntityRegistryCls.clear_propp_archetype_entity_link(
		proj, vid, "Combine Advisor"
	)
	var v_parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(
		(bible["propp_archetypes"] as Dictionary).get("villain")
	)
	check_fn.call(
		cleared == 1 and str(v_parsed.get("entity_id", "")).is_empty()
		and str(v_parsed.get("label", "")) == "Combine Advisor",
		"Deleting an entity clears stale entity_id while keeping readable fallback label"
	)

	form.queue_free()
	macro.queue_free()


## Verifies EN/RU morphological warnings for missing pairs and inversions without blocking.
static func _test_morphology_validator_and_palette_warnings(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var propp_var: Variant = data_store.get(&"propp_data")
	var propp_d: Dictionary = propp_var if propp_var is Dictionary else {}
	var fb_var: Variant = data_store.get(&"PROPP_SYMBOL_FALLBACK")
	var fb_map: Dictionary = fb_var if fb_var is Dictionary else {}

	var bad_formula: String = "γ¹ ↓ A¹ H¹"
	var res_en: Dictionary = ProppFormulaParserCls.parse(bad_formula, fb_map, propp_d, "en")
	var res_ru: Dictionary = ProppFormulaParserCls.parse(bad_formula, fb_map, propp_d, "ru")
	var w_en: Array = res_en.get("warnings") if res_en.get("warnings") is Array else []
	var w_ru: Array = res_ru.get("warnings") if res_ru.get("warnings") is Array else []
	var joined_en: String = " | ".join(w_en)
	var joined_ru: String = " | ".join(w_ru)
	check_fn.call(
		bool(res_en.get("valid", false)) and w_en.size() >= 3
		and joined_en.contains("δ") and joined_en.contains("I")
		and joined_en.contains("#8") and joined_en.contains("#20"),
		"ProppFormulaParser flags γ without δ, H without I, and fn 20 before fn 8 (EN)"
	)
	check_fn.call(
		bool(res_ru.get("valid", false)) and w_ru.size() == w_en.size()
		and joined_ru.contains("Нарушен порядок") and joined_ru.contains("Незавершённая пара"),
		"ProppFormulaParser emits localized RU morphological warnings"
	)

	var clean_res: Dictionary = ProppFormulaParserCls.parse(
		"α β¹ γ¹ δ¹ A¹ B¹ C ↑ D¹ E¹ F¹ H¹ I¹ K¹ ↓ Pr¹ Rs¹ M¹ N¹ W⁰", fb_map, propp_d, "en"
	)
	var clean_w: Array = clean_res.get("warnings") if clean_res.get("warnings") is Array else []
	check_fn.call(
		bool(clean_res.get("valid", false)) and clean_w.is_empty(),
		"Canonical ordered Propp formula with complete pairs produces 0 morphological warnings"
	)

	var palette_scr: GDScript = ResourceLoader.load("res://scripts/ui/propp_palette_panel.gd")
	var panel: Control = palette_scr.new()
	root.add_child(panel)
	panel.call(&"_parse_and_render_formula", bad_formula)
	var send_btn: Button = panel.get(&"_send_btn") as Button
	var outline_rich: RichTextLabel = panel.get(&"_outline_rich") as RichTextLabel
	check_fn.call(
		send_btn != null and not send_btn.disabled
		and outline_rich != null and outline_rich.text.contains("⚠"),
		"ProppPalettePanel renders warnings while keeping Beat Studio handoff enabled"
	)
	panel.queue_free()


## Verifies append_formula_cards_to_bank populates framework_meta and sphere-of-action entity_tags.
static func _test_formula_cards_sphere_tags_and_framework_meta(
	_root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var helper_scr: GDScript = ResourceLoader.load("res://scripts/ui/propp_studio_helper.gd")
	var proj: Dictionary = ProjectSchemaCls.create_game_project("propp_bank", "Bank Tale", "Ch 1")
	var hero_ent: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Gordon", "gordon", [], "", true, "Hero"
	)
	var vil_ent: Dictionary = EntityRegistryCls.create_entity(
		proj, "enemy", "Dr. Breen", "dr_breen", [], "", false, "Villain"
	)
	var hero_id: String = str(hero_ent.get("id", ""))
	var vil_id: String = str(vil_ent.get("id", ""))
	var bible: Dictionary = proj["bible"]
	bible["propp_archetypes"] = {
		"hero": ProppArchetypeLinksCls.make_binding(hero_id, "Gordon"),
		"villain": ProppArchetypeLinksCls.make_binding(vil_id, "Dr. Breen")
	}

	var propp_var: Variant = data_store.get(&"propp_data")
	var propp_d: Dictionary = propp_var if propp_var is Dictionary else {}
	var fb_var: Variant = data_store.get(&"PROPP_SYMBOL_FALLBACK")
	var fb_map: Dictionary = fb_var if fb_var is Dictionary else {}
	var parsed: Dictionary = ProppFormulaParserCls.parse("Move 1: A⁹ x2 H¹", fb_map, propp_d, "en")

	var bank: Array = []
	var counter: Array[int] = [0]
	var next_uid: Callable = func() -> String:
		counter[0] += 1
		return "bank_%d" % counter[0]
	var beats_in: Array[int] = []
	helper_scr.call(&"append_formula_cards_to_bank", bank, beats_in, parsed, next_uid, bible)
	var card_a: Dictionary = bank[0] if bank.size() > 0 and bank[0] is Dictionary else {}
	var card_h: Dictionary = bank[1] if bank.size() > 1 and bank[1] is Dictionary else {}
	var fm_a: Dictionary = (
		card_a.get("framework_meta", {}) if card_a.get("framework_meta") is Dictionary else {}
	)
	var tags_a: Dictionary = (
		card_a.get("entity_tags", {}) if card_a.get("entity_tags") is Dictionary else {}
	)
	var tags_h: Dictionary = (
		card_h.get("entity_tags", {}) if card_h.get("entity_tags") is Dictionary else {}
	)
	var a_enemies: Array = tags_a.get("enemy_ids", []) if tags_a.get("enemy_ids") is Array else []
	var h_chars: Array = (
		tags_h.get("character_ids", []) if tags_h.get("character_ids") is Array else []
	)
	var h_enemies: Array = tags_h.get("enemy_ids", []) if tags_h.get("enemy_ids") is Array else []
	check_fn.call(
		str(fm_a.get("framework_id", "")) == "propp"
		and str(fm_a.get("propp_symbol", "")) == "A"
		and str(fm_a.get("propp_subtype", "")) == "A⁹"
		and str(fm_a.get("move_label", "")) == "Move 1"
		and int(fm_a.get("repeat", 0)) == 2
		and a_enemies.has(vil_id) and h_chars.has(hero_id) and h_enemies.has(vil_id),
		"append_formula_cards_to_bank populates framework_meta and sphere-of-action entity_tags"
	)


## Verifies Campbell/Propp framework_meta, KGB/custom untouched, and preservation through edits.
static func _test_deck_cards_and_metadata_preservation(
	_data_store: Node,
	check_fn: Callable
) -> void:
	var deck_scr: GDScript = ResourceLoader.load("res://scripts/ui/beat_deck_controller.gd")
	var dialog_scr: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var seq_n: Array[int] = [0]
	var uid_fn: Callable = func() -> String:
		seq_n[0] += 1
		return "u_%d" % seq_n[0]

	var camp_cards: Array = deck_scr.call(
		&"generate_bank_cards", "campbell", 2, 0.0, uid_fn, false, 0, "en"
	)
	var propp_cards: Array = deck_scr.call(
		&"generate_bank_cards", "propp", 2, 0.0, uid_fn, false, 0, "en"
	)
	var kgb_cards: Array = deck_scr.call(
		&"generate_bank_cards", "kgb", 2, 0.0, uid_fn, false, 0, "en"
	)
	var custom_cards: Array = deck_scr.call(
		&"generate_bank_cards", "custom", 2, 0.0, uid_fn, false, 0, "en"
	)
	var c0: Dictionary = camp_cards[0] if not camp_cards.is_empty() else {}
	var p0: Dictionary = propp_cards[0] if not propp_cards.is_empty() else {}
	var k0: Dictionary = kgb_cards[0] if not kgb_cards.is_empty() else {}
	var u0: Dictionary = custom_cards[0] if not custom_cards.is_empty() else {}
	var c0_fm: Dictionary = (
		c0.get("framework_meta", {}) if c0.get("framework_meta") is Dictionary else {}
	)
	var p0_fm: Dictionary = (
		p0.get("framework_meta", {}) if p0.get("framework_meta") is Dictionary else {}
	)
	check_fn.call(
		str(c0_fm.get("framework_id", "")) == "campbell"
		and str(c0_fm.get("stage_id", "")) == "campbell_1"
		and str(p0_fm.get("framework_id", "")) == "propp"
		and not str(p0_fm.get("propp_symbol", "")).is_empty()
		and not k0.has("framework_meta") and not u0.has("framework_meta"),
		"Campbell/Propp cards carry framework_meta while KGB and custom blank cards stay unchanged"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project("meta_keep", "Meta Test", "Ch 1")
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var bank: Array = [c0.duplicate(true)]
	dialog_scr.call(&"place_bank_card_on_cell", proj, ch0, cells, bank, 0, "a0_r0_c0", "disp_1")

	var placed: Dictionary = cells.get("a0_r0_c0", {})
	placed["custom_title"] = "Rewritten Opening"
	placed["synopsis"] = "New synopsis text"
	placed["notes"] = "INT. BUNKER - NIGHT\nGenerated screenplay draft."
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var n_ch0: Dictionary = (norm["chapters"] as Array)[0]
	var n_cells: Dictionary = (n_ch0["matrix"] as Dictionary)["cells"]
	var n_cell: Dictionary = n_cells.get("a0_r0_c0", {})
	var n_fm: Dictionary = (
		n_cell.get("framework_meta", {}) if n_cell.get("framework_meta") is Dictionary else {}
	)
	var returned_card: Dictionary = BeatMatrixOpsCls.build_bank_card_from_cell(n_cell, "ret_1")
	var ret_fm: Dictionary = (
		returned_card.get("framework_meta", {})
		if returned_card.get("framework_meta") is Dictionary else {}
	)
	var sp_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(norm)
	var sp_fm: Dictionary = (
		sp_beats[0].get("framework_meta", {})
		if not sp_beats.is_empty() and sp_beats[0].get("framework_meta") is Dictionary else {}
	)
	check_fn.call(
		str(n_fm.get("framework_id", "")) == "campbell"
		and str(n_fm.get("stage_id", "")) == "campbell_1"
		and str(ret_fm.get("stage_id", "")) == "campbell_1"
		and str(sp_fm.get("stage_id", "")) == "campbell_1",
		"framework_meta survives edits, Screenplay notes overwrite, normalize_project, bank return"
	)
