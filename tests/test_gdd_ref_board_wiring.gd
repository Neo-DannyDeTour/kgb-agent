## Headless tests for One-Page GDD persistence, Markdown export, AI prompts, and Ref Board parity.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

const TEMP_PROJECT_ID: String = "__test_gdd_partial_save_tmp"

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== One-Page GDD & Ref Board Wiring Test Suite ===")
	_run_all_tests()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("  [PASS] %s" % msg)
	else:
		_failures += 1
		printerr("  [FAIL] %s" % msg)


func _run_all_tests() -> void:
	_test_partial_save_one_page_gdd_roundtrip()
	_test_markdown_gdd_export_populated_en_and_ru()
	_test_markdown_gdd_export_empty_legacy_compat()
	_test_prompt_builder_gdd_injection_and_budget()
	_test_import_chapter_ref_board_parity()


func _make_populated_gdd() -> Dictionary:
	return {
		"orientation": "tall",
		"meta": {
			"game_name": "Signal Zero",
			"release_date": "Q4 2027",
			"genre": "Stealth Immersive Sim",
			"art_style": "Brutalist Retro-Sci-Fi",
			"platform": "PC / Steam Deck",
			"price_scope": "$19.99 / 6-hour slice",
			"tagline": "Hack the lighthouse before the tide rises."
		},
		"executive_pitch": "Infiltrate a flooded Soviet relay tower using acoustics and relays.",
		"usps": "Acoustic stealth, diegetic oscilloscope hacking, shifting flood levels.",
		"core_loop": "Scout sightlines -> Reroute power -> Extract cipher -> Evade sweep.",
		"mechanics_tools": "Signal Jammer, Fuse Wrench, Hydro-Flare.",
		"locations_flow": "Pier Arrival -> Turbine Core -> Spire Broadcast Dish.",
		"encounters_boss": "Patrol drones, armored divers, and the Relay Warden.",
		"story_beats": "Breach perimeter, uncover traitor log, choose broadcast frequency.",
		"objectives_agency": "Ghost stealth, sabotage power grid, or trigger floodgate ambush.",
		"presentation_scope": "High-contrast sodium lamps, diegetic HUD, 3 reusable tilesets.",
		"reference_art": [
			{"title": "Brutalist Tower", "path_or_url": "https://example.com/tower.png"},
			{"title": "Flooded Hallway", "path_or_url": "refs/hallway.jpg"}
		]
	}


func _resolve_prompt_builder() -> GDScript:
	var ai_node: Node = root.get_node_or_null("AIBackend")
	if ai_node == null:
		return null
	var ai_script_v: Variant = ai_node.get_script()
	if ai_script_v is GDScript:
		var pb_v: Variant = (ai_script_v as GDScript).get_script_constant_map().get("PromptBuilder")
		if pb_v is GDScript:
			return pb_v as GDScript
	return null


func _test_partial_save_one_page_gdd_roundtrip() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload is available")
	if ds == null:
		return
	var base_proj: Dictionary = ProjectSchemaCls.create_game_project(
		TEMP_PROJECT_ID, "Signal Zero", "Chapter 1", 3, 3, 4, "Breach the relay."
	)
	var saved_path: String = str(ds.call(&"save_project", TEMP_PROJECT_ID, base_proj))
	_check(not saved_path.is_empty(), "Initial project save succeeded")

	var partial_payload: Dictionary = {
		"title": "Signal Zero",
		"one_page_gdd": _make_populated_gdd()
	}
	var partial_path: String = str(ds.call(&"save_project", TEMP_PROJECT_ID, partial_payload))
	_check(not partial_path.is_empty(), "Partial project save with one_page_gdd succeeded")

	var reloaded_v: Variant = ds.call(&"load_project", TEMP_PROJECT_ID)
	var reloaded: Dictionary = reloaded_v if reloaded_v is Dictionary else {}
	var gdd_v: Variant = reloaded.get("one_page_gdd")
	var gdd: Dictionary = gdd_v if gdd_v is Dictionary else {}
	var meta_v: Variant = gdd.get("meta")
	var meta: Dictionary = meta_v if meta_v is Dictionary else {}
	_check(str(gdd.get("orientation", "")) == "tall", "Partial save persists orientation")
	_check(str(meta.get("genre", "")) == "Stealth Immersive Sim", "Partial save persists meta.genre")
	_check(
		str(meta.get("tagline", "")) == "Hack the lighthouse before the tide rises.",
		"Partial save persists meta.tagline"
	)
	_check(
		str(gdd.get("core_loop", "")).contains("Reroute power"),
		"Partial save persists core_loop prose section"
	)
	_check(
		str(gdd.get("presentation_scope", "")).contains("sodium lamps"),
		"Partial save persists presentation_scope prose section"
	)
	var refs_v: Variant = gdd.get("reference_art")
	var refs: Array = refs_v if refs_v is Array else []
	_check(refs.size() == 2, "Partial save persists all reference_art entries")
	if refs.size() >= 1 and refs[0] is Dictionary:
		_check(
			str((refs[0] as Dictionary).get("title", "")) == "Brutalist Tower",
			"Partial save preserves reference_art entry title"
		)

	var sub_update: Dictionary = {
		"one_page_gdd": {
			"meta": {"platform": "PC / Linux / Steam Deck"}
		}
	}
	ds.call(&"save_project", TEMP_PROJECT_ID, sub_update)
	var reloaded2: Dictionary = ds.call(&"load_project", TEMP_PROJECT_ID) as Dictionary
	var gdd2: Dictionary = reloaded2.get("one_page_gdd", {}) as Dictionary
	var meta2: Dictionary = gdd2.get("meta", {}) as Dictionary
	_check(
		str(meta2.get("platform", "")) == "PC / Linux / Steam Deck",
		"Partial nested meta update persists updated platform"
	)
	_check(
		str(meta2.get("genre", "")) == "Stealth Immersive Sim"
		and str(gdd2.get("core_loop", "")).contains("Reroute power"),
		"Partial nested meta update preserves untouched one_page_gdd fields"
	)

	if ds.has_method(&"delete_project"):
		ds.call(&"delete_project", TEMP_PROJECT_ID)


func _test_markdown_gdd_export_populated_en_and_ru() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"md_gdd_pop", "Signal Zero", "Chapter 1", 3, 3, 4, "Breach the relay."
	)
	proj["one_page_gdd"] = _make_populated_gdd()

	var md_en: String = ProjectSchemaCls.format_one_page_gdd_markdown(proj, "en")
	_check(md_en.contains("## One-Page GDD Overview"), "EN Markdown includes GDD overview heading")
	_check(md_en.contains("- **Game Name**: Signal Zero"), "EN Markdown includes Game Name")
	_check(md_en.contains("- **Genre**: Stealth Immersive Sim"), "EN Markdown includes Genre")
	_check(md_en.contains("- **Art Style**: Brutalist Retro-Sci-Fi"), "EN Markdown includes Art Style")
	_check(md_en.contains("- **Platform**: PC / Steam Deck"), "EN Markdown includes Platform")
	_check(md_en.contains("- **Release Date**: Q4 2027"), "EN Markdown includes Release Date")
	_check(
		md_en.contains("- **Price / Scope**: $19.99 / 6-hour slice"),
		"EN Markdown includes Price / Scope"
	)
	_check(
		md_en.contains("- **Tagline**: Hack the lighthouse before the tide rises."),
		"EN Markdown includes Tagline"
	)
	for sec_heading: String in [
		"### Executive Pitch",
		"### Unique Selling Points (USPs)",
		"### Core Gameplay Loop",
		"### Mechanics & Tools",
		"### Locations & Spatial Flow",
		"### Encounters & Bosses",
		"### Story Beats",
		"### Objectives & Player Agency",
		"### Presentation & Scope",
		"### Reference Art"
	]:
		_check(md_en.contains(sec_heading), "EN Markdown includes %s" % sec_heading)
	_check(
		md_en.contains("- **Brutalist Tower**: https://example.com/tower.png"),
		"EN Markdown formats reference_art bullet with title and URL"
	)

	var md_ru: String = ProjectSchemaCls.format_one_page_gdd_markdown(proj, "ru")
	_check(md_ru.contains("## Обзор One-Page GDD"), "RU Markdown includes GDD overview heading")
	_check(md_ru.contains("- **Название игры**: Signal Zero"), "RU Markdown includes Название игры")
	_check(md_ru.contains("- **Жанр**: Stealth Immersive Sim"), "RU Markdown includes Жанр")
	_check(md_ru.contains("- **Арт-стиль**: Brutalist Retro-Sci-Fi"), "RU Markdown includes Арт-стиль")
	for sec_ru: String in [
		"### Краткий питч",
		"### Уникальные особенности (USP)",
		"### Базовый игровой цикл",
		"### Механики и инструменты",
		"### Локации и поток пространства",
		"### Столкновения и боссы",
		"### Сюжетные биты",
		"### Цели и свобода игрока",
		"### Подача и скоуп",
		"### Референс-арт"
	]:
		_check(md_ru.contains(sec_ru), "RU Markdown includes %s" % sec_ru)


func _test_markdown_gdd_export_empty_legacy_compat() -> void:
	var legacy_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"md_gdd_empty", "Legacy Project", "Chapter 1", 3, 3, 4, "Find the artifact."
	)
	var md_en: String = ProjectSchemaCls.format_one_page_gdd_markdown(legacy_proj, "en")
	var md_ru: String = ProjectSchemaCls.format_one_page_gdd_markdown(legacy_proj, "ru")
	_check(
		not md_en.contains("## One-Page GDD Overview")
		and not md_en.contains("### Executive Pitch")
		and not md_en.contains("### Reference Art"),
		"Empty one_page_gdd omits GDD sections in EN Markdown"
	)
	_check(
		not md_ru.contains("## Обзор One-Page GDD")
		and not md_ru.contains("### Краткий питч")
		and not md_ru.contains("### Референс-арт"),
		"Empty one_page_gdd omits GDD sections in RU Markdown"
	)
	_check(not md_en.contains("- **Game Name**:"), "Empty one_page_gdd emits no blank/default meta")


func _test_prompt_builder_gdd_injection_and_budget() -> void:
	var pb: GDScript = _resolve_prompt_builder()
	_check(pb != null, "AIBackend.PromptBuilder resolved")
	if pb == null:
		return
	var beats: Array[Dictionary] = [
		{"act": 0, "beat_ids": [1], "custom_title": "Pier Arrival", "synopsis": "Scout dock."}
	]
	var empty_mods: Array[String] = []
	var gdd: Dictionary = _make_populated_gdd()
	var lore_with_gdd: Dictionary = {"chapter_title": "Ch 1", "one_page_gdd": gdd}
	var lore_empty_gdd: Dictionary = {
		"chapter_title": "Ch 1",
		"one_page_gdd": ProjectSchemaCls.make_default_one_page_gdd("Signal Zero")
	}

	var pitch_en: Dictionary = pb.call(
		&"build_beat_pitch_prompt", beats, "Dockyard", "none", "", empty_mods, "en",
		"", false, lore_with_gdd
	)
	var pitch_user: String = str(pitch_en.get("user", ""))
	_check(
		pitch_user.contains("ONE-PAGE GDD PILLARS:")
		and pitch_user.contains("Stealth Immersive Sim")
		and pitch_user.contains("Reroute power"),
		"Stage 1 build_beat_pitch_prompt EN injects One-Page GDD pillars"
	)
	var pitch_empty: Dictionary = pb.call(
		&"build_beat_pitch_prompt", beats, "Dockyard", "none", "", empty_mods, "en",
		"", false, lore_empty_gdd
	)
	_check(
		not str(pitch_empty.get("user", "")).contains("ONE-PAGE GDD PILLARS:"),
		"Stage 1 build_beat_pitch_prompt omits GDD block when empty"
	)

	var s3_en: Dictionary = pb.call(
		&"assemble_full_prompt", beats, lore_with_gdd, "none", "", empty_mods, "en"
	)
	var s3_ru: Dictionary = pb.call(
		&"assemble_full_prompt", beats, lore_with_gdd, "none", "", empty_mods, "ru"
	)
	var s3_empty: Dictionary = pb.call(
		&"assemble_full_prompt", beats, lore_empty_gdd, "none", "", empty_mods, "en"
	)
	_check(
		str(s3_en.get("user", "")).contains("ONE-PAGE GDD PILLARS:")
		and str(s3_en.get("user", "")).contains("Signal Jammer"),
		"Stage 3 assemble_full_prompt EN injects One-Page GDD pillars"
	)
	_check(
		str(s3_ru.get("user", "")).contains("ОПОРЫ ONE-PAGE GDD:")
		and str(s3_ru.get("user", "")).contains("Базовый цикл:"),
		"Stage 3 assemble_full_prompt RU injects localized One-Page GDD pillars"
	)
	_check(
		not str(s3_empty.get("user", "")).contains("ONE-PAGE GDD PILLARS:"),
		"Stage 3 assemble_full_prompt omits GDD block when empty"
	)

	var sp_en: Dictionary = pb.call(
		&"build_screenplay_beat_prompt", beats[0], "Ch 1", {}, "", "en", {}, "", false,
		{"one_page_gdd": gdd}
	)
	var sp_empty: Dictionary = pb.call(
		&"build_screenplay_beat_prompt", beats[0], "Ch 1", {}, "", "en", {}, "", false,
		{"one_page_gdd": ProjectSchemaCls.make_default_one_page_gdd("Signal Zero")}
	)
	_check(
		str(sp_en.get("user", "")).contains("ONE-PAGE GDD PILLARS:")
		and str(sp_en.get("user", "")).contains("Relay Warden"),
		"Screenplay build_screenplay_beat_prompt injects One-Page GDD pillars"
	)
	_check(
		not str(sp_empty.get("user", "")).contains("ONE-PAGE GDD PILLARS:"),
		"Screenplay build_screenplay_beat_prompt omits GDD block when empty"
	)

	var huge_gdd: Dictionary = _make_populated_gdd()
	huge_gdd["core_loop"] = "X".repeat(2500)
	var formatted_huge: String = str(pb.call(&"_format_one_page_gdd_block", huge_gdd, "en"))
	_check(
		formatted_huge.length() <= 1200 and formatted_huge.ends_with("..."),
		"PromptBuilder._format_one_page_gdd_block caps oversized GDD to <= 1200 chars"
	)


func _test_import_chapter_ref_board_parity() -> void:
	var imported: Dictionary = ScreenplayModelCls._make_import_chapter(2, "Imported Chapter")
	var rb_v: Variant = imported.get("ref_board")
	_check(rb_v is Dictionary, "_make_import_chapter initializes ref_board dictionary")
	var rb: Dictionary = rb_v if rb_v is Dictionary else {}
	var default_rb: Dictionary = ProjectSchemaCls.make_default_ref_board()
	var rb_keys: Array = rb.keys()
	var default_keys: Array = default_rb.keys()
	rb_keys.sort()
	default_keys.sort()
	_check(
		rb_keys == default_keys,
		"_make_import_chapter ref_board keys exactly match ProjectSchema.make_default_ref_board"
	)
	_check(rb.get("links") is Array and (rb["links"] as Array).is_empty(), "ref_board.links is []")
	_check(rb.get("notes") is Array and (rb["notes"] as Array).is_empty(), "ref_board.notes is []")
