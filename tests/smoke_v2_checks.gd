## Phase 3 V2 verification helpers preloaded from `tests/smoke_test.gd`.
extends RefCounted

## Project schema v2 helper preload.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Screenplay model helper preload.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Canonical narrative export model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

## Final Draft FDX codec preload.
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")

## Script importer preload for `.fountain`, `.fdx`, and `.md` project import checks.
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")

## Entity registry preload for beat entity_tags verification.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Persistent history manager preload.
const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")

## Encrypted secret store helper preload.
const SecretStoreCls = preload("res://scripts/data/secret_store.gd")

## Beat matrix operations helper preload.
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Propp formula parser preload.
const ProppFormulaParserCls = preload("res://scripts/ui/propp_formula_parser.gd")

## Wave 1A security verification helpers preload.
const SmokeSecurityChecksCls = preload("res://tests/smoke_security_checks.gd")

## SafeLauncher unit tests preload.
const SafeLauncherTestsCls = preload("res://tests/test_safe_launcher.gd")

## Wave 1B verification helpers preload.
const SmokeWave1bChecksCls = preload("res://tests/smoke_wave1b_checks.gd")

## Wave 1C verification helpers preload.
const SmokeWave1cChecksCls = preload("res://tests/smoke_wave1c_checks.gd")
const SmokeEntityRegChecksCls = preload("res://tests/smoke_entity_registry_checks.gd")
const SmokeProppSchemaChecksCls = preload("res://tests/smoke_propp_schema_checks.gd")
const SmokeProppLinksChecksCls = preload("res://tests/smoke_propp_links_checks.gd")
const SmokeIntegrityChecksCls = preload("res://tests/smoke_integrity_checks.gd")
const SmokeAiClientsChecksCls = preload("res://tests/smoke_ai_clients_checks.gd")
const SmokeAiRoutingChecksCls = preload("res://tests/smoke_ai_routing_checks.gd")
const SmokeFwPromptChecksCls = preload("res://tests/smoke_framework_prompt_checks.gd")
const SmokeValidatorChecksCls = preload("res://tests/smoke_validator_checks.gd")
const SmokeCodeEditChecksCls = preload("res://tests/smoke_codeedit_checks.gd")
const SmokeFocusLifecycleChecksCls = preload("res://tests/smoke_focus_lifecycle_checks.gd")
const SmokeAboutUpdateChecksCls = preload("res://tests/smoke_about_update_checks.gd")
const SmokeShortcutsChecksCls = preload("res://tests/smoke_shortcuts_checks.gd")
const SmokeWidgetFocusChecksCls = preload("res://tests/smoke_widget_focus_checks.gd")
const SmokeFormSubmitChecksCls = preload("res://tests/smoke_form_submit_checks.gd")
const SmokeExportersChecksCls = preload("res://tests/smoke_exporters_checks.gd")
const SmokeBundleChecksCls = preload("res://tests/smoke_bundle_checks.gd")
const SmokeCraftLensChecksCls = preload("res://tests/smoke_craft_lens_checks.gd")
const SmokeDiffLockChecksCls = preload("res://tests/smoke_diff_lock_checks.gd")
const SmokeTreatmentSteeringChecksCls = preload("res://tests/smoke_treatment_steering_checks.gd")

## Wave 1C reliability checks preload.
const SmokeReliabilityChecksCls = preload("res://tests/smoke_reliability_checks.gd")

## Wave 1C screenplay perf checks preload.
const SmokeScreenplayPerfChecksCls = preload("res://tests/smoke_screenplay_perf_checks.gd")

## Wave 1C video visibility and timeline playhead checks preload.
const SmokeVideoPerfChecksCls = preload("res://tests/smoke_video_perf_checks.gd")

## Wave 1C async hardware probe checks preload.
const SmokeHwProbeChecksCls = preload("res://tests/smoke_hw_probe_checks.gd")

## Bilingual EN/RU localization parity smoke checks preload.
const SmokeLocalizationChecksCls = preload("res://tests/smoke_localization_checks.gd")

## ThemeBuilder preload for focus ring token verification.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Expected built-in video breakdown IDs in v2.1.
const EXPECTED_BREAKDOWNS: Array[String] = [
	"hl2_ep2", "hl2_ep1", "hl2", "hl2_lost_coast",
	"hl2_downfall", "hl1", "black_mesa", "journey"
]

## Temporary project ID used solely for isolated HistoryManager tests.
const TEMP_HIST_ID: String = "__smoke_v2_history_tmp"

## All 9 tab scenes plus the root shell scene expected in KGB Agent v2.
const SCENE_PATHS: Array[String] = [
	"res://scenes/tabs/projects_tab.tscn",
	"res://scenes/tabs/beat_studio_tab.tscn",
	"res://scenes/tabs/screenplay_tab.tscn",
	"res://scenes/tabs/ref_board_tab.tscn",
	"res://scenes/tabs/history_tab.tscn",
	"res://scenes/tabs/beats_library_tab.tscn",
	"res://scenes/tabs/propp_lab_tab.tscn",
	"res://scenes/tabs/frameworks_lessons_tab.tscn",
	"res://scenes/tabs/ai_settings_tab.tscn",
	"res://scenes/main.tscn"
]

## Provider settings property names round-tripped and restored during testing.
const PROVIDER_PROPS: Array[String] = [
	"provider", "ollama_model", "gemini_model", "gemini_api_key",
	"claude_model", "claude_api_key", "openai_model", "openai_api_key",
	"custom_base_url", "custom_api_key", "custom_model", "custom_preset_name"
]


## Executes all V2 schema, prompt, screenplay, history, provider, scene, and rule checks.
static func run_all(
	root: Node,
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	_test_bella_v1_migration(check_fn)
	_test_multichapter_bible_prompt(ai_backend, check_fn)
	_test_screenplay_model(check_fn)
	_test_fountain_1_1_and_fdx_roundtrip(root, check_fn)
	_test_history_manager(check_fn)
	_test_five_provider_settings_roundtrip(data_store, check_fn)
	_test_ctrl_s_api_key_save(root, data_store, check_fn)
	_test_all_scenes_instantiate(root, ai_backend, check_fn)
	_test_auto_export_rule(check_fn)
	_test_beat_matrix_ops_v21(check_fn)
	_test_notes_script_unify_v21(check_fn)
	_test_beat_studio_matrix_upgrades(root, data_store, check_fn)
	_test_propp_v21(data_store, check_fn)
	_test_all_breakdowns_v21(data_store, check_fn)
	SmokeSecurityChecksCls.test_video_filename_validation(data_store, check_fn)
	_test_gemini_and_tabs_v21(check_fn)
	_test_project_json_and_export_safety(data_store, check_fn)
	_test_scene_invariants_v21(root, check_fn)
	SmokeSecurityChecksCls.test_openai_url_and_redirects(ai_backend, check_fn)
	SafeLauncherTestsCls.run_checks(root, check_fn)
	SmokeWave1bChecksCls.run_all(root, data_store, check_fn)
	SmokeWave1cChecksCls.run_all(root, data_store, ai_backend, check_fn)
	SmokeReliabilityChecksCls.run_all(root, data_store, check_fn)
	SmokeScreenplayPerfChecksCls.run_all(root, check_fn)
	SmokeProppLinksChecksCls.run_all(root, data_store, ai_backend, check_fn)
	SmokeEntityRegChecksCls.test_entity_registry_and_beat_tags(root, ai_backend, check_fn)
	SmokeDiffLockChecksCls.run_all(root, data_store, check_fn)
	SmokeCraftLensChecksCls._test_formalist_lenses_and_antislop(data_store, ai_backend, check_fn)
	SmokeProppSchemaChecksCls._test_propp_schema_and_prompts_v22(data_store, ai_backend, check_fn)
	SmokeIntegrityChecksCls._test_seq_lifecycle_v22(root, check_fn)
	SmokeBundleChecksCls._test_bundles_import_and_structured_exports(data_store, check_fn)
	SmokeExportersChecksCls._test_narrative_exporters_v22(check_fn)
	SmokeWidgetFocusChecksCls._test_keyboard_focus_controls(root, check_fn)
	SmokeFormSubmitChecksCls.run_all(root, data_store, check_fn)
	SmokeShortcutsChecksCls._test_shortcuts_v22(root, check_fn)
	SmokeFocusLifecycleChecksCls._test_focus_lifecycle(root, check_fn)
	SmokeAboutUpdateChecksCls.test_about_and_updates(root, data_store, check_fn)
	SmokeCodeEditChecksCls._test_script_code_edit_v22(check_fn)
	SmokeValidatorChecksCls._test_structural_validator(check_fn)
	SmokeFwPromptChecksCls._test_framework_compiler_all_ten(ai_backend, check_fn)
	SmokeAiRoutingChecksCls._test_beat_studio_stream_isolation(root, data_store, check_fn)
	SmokeAiRoutingChecksCls._test_cancel_preemption_and_chapter_binding(
		root, data_store, ai_backend, check_fn
	)
	SmokeAiClientsChecksCls._test_gemini_migration_and_headers(data_store, check_fn)
	SmokeAiClientsChecksCls._test_ollama_probe_guard_and_pull_refresh(root, ai_backend, check_fn)
	SmokeAiClientsChecksCls._test_reasoning_isolation_and_ollama_think(root, data_store, check_fn)
	SmokeLocalizationChecksCls.run_all(root, data_store, check_fn)
	SmokeTreatmentSteeringChecksCls.run_all(root, data_store, ai_backend, check_fn)
	SmokeAiClientsChecksCls._test_cloud_model_verification_and_fetch(root, check_fn)
	SmokeAiClientsChecksCls._test_custom_save_key_and_fetch_ui(root, data_store, check_fn)
	SmokeAiClientsChecksCls._test_custom_url_persistence_presets_and_ollama_host(
		root, data_store, ai_backend, check_fn
	)


## Verifies V1->V2 migration of an in-memory Bella Tunnel Vision project dict.
static func _test_bella_v1_migration(check_fn: Callable) -> void:
	var v1_bella: Dictionary = {
		"id": "bella_tunnel_vision_mem",
		"title": "Bella Tunnel Vision - Chapter 1 - Josephine K",
		"premise": "",
		"framework_id": "none",
		"subtype": "",
		"backtracking_mods": [],
		"beat_bank": [],
		"lore": {
			"world": "", "enemies": "", "protagonist": "",
			"story_mission": "", "tone_constraints": "", "strict_user_lore": true
		},
		"matrix": {
			"act_count": 3, "cols_per_act": 3, "rows": 8,
			"cells": {
				"a0_r0_c0": {
					"beat_ids": [4], "custom_title": "", "is_custom": false,
					"locked": false, "notes": "Dark Screen\n\nTITLE\nBELLA BITTERSWEET"
				},
				"a0_r0_c1": {
					"beat_ids": [1], "custom_title": "", "is_custom": false,
					"locked": false, "notes": "We learn how to move."
				},
				"a2_r7_c1": {
					"beat_ids": [7, 4], "custom_title": "", "is_custom": false,
					"locked": false, "notes": "Return back to the elevator"
				},
				"a2_r7_c2": {
					"beat_ids": [15, 1], "custom_title": "", "is_custom": false,
					"locked": false, "notes": "We finally get the revolver."
				}
			}
		}
	}
	var mig: Dictionary = ProjectSchemaCls.normalize_project(v1_bella)
	check_fn.call(int(mig.get("schema_version", 0)) == 2, "V2 Bella schema_version == 2")
	check_fn.call(
		str(mig.get("title", "")) == "Bella Tunnel Vision",
		"V2 Bella title split == 'Bella Tunnel Vision'"
	)
	var chs_v: Variant = mig.get("chapters")
	var chs: Array = chs_v if chs_v is Array else []
	check_fn.call(chs.size() == 1, "V2 Bella chapters.size() == 1")
	if chs.is_empty() or not (chs[0] is Dictionary):
		return
	var ch0: Dictionary = chs[0]
	check_fn.call(
		str(ch0.get("title", "")) == "Chapter 1 - Josephine K",
		"V2 Bella ch[0].title == 'Chapter 1 - Josephine K'"
	)
	var mat_v: Variant = ch0.get("matrix")
	var mat: Dictionary = mat_v if mat_v is Dictionary else {}
	var cells_v: Variant = mat.get("cells")
	var cells: Dictionary = cells_v if cells_v is Dictionary else {}
	var expected: Array[Array] = [
		["a0_r0_c0", "1000"], ["a0_r0_c1", "1010"],
		["a2_r7_c1", "1020"], ["a2_r7_c2", "1030"]
	]
	for pair: Array in expected:
		var coord: String = str(pair[0])
		var want_seq: String = str(pair[1])
		var c_v: Variant = cells.get(coord)
		var c_d: Dictionary = c_v if c_v is Dictionary else {}
		var got_seq: String = str(c_d.get("seq_code", ""))
		check_fn.call(
			cells.has(coord) and got_seq == want_seq,
			"V2 Bella %s preserved with SEQ %s (got %s)" % [coord, want_seq, got_seq]
		)
	var mig2: Dictionary = ProjectSchemaCls.normalize_project(mig)
	var chs2_v: Variant = mig2.get("chapters")
	var chs2: Array = chs2_v if chs2_v is Array else []
	check_fn.call(
		chs2.size() == 1 and str(mig2.get("title", "")) == "Bella Tunnel Vision",
		"V2 ProjectSchema.normalize_project is idempotent"
	)


## Verifies multi-chapter project + shared bible injection into Stage 3 prompt for Chapter 2.
static func _test_multichapter_bible_prompt(ai_backend: Node, check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"multi_mem", "Tunnel Ops", "Chapter 1 - Entry", 3, 3, 4, "Breach the metro"
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(
		2, "Chapter 2 - Floodgate", 3, 3, 4, "Drain the lock"
	)
	var chs: Array = proj["chapters"]
	chs.append(ch2)
	var ch2_mat: Dictionary = ch2["matrix"]
	var ch2_cells: Dictionary = ch2_mat["cells"]
	ch2_cells["a0_r0_c0"] = {
		"beat_uid": "b_10", "seq_code": "0200", "custom_title": "Sluice Gate",
		"beat_ids": [3], "notes": "Jam wheel with crowbar", "locked": false
	}
	var bible: Dictionary = proj["bible"]
	bible["characters"] = "Josephine K, Mechanic Orlov"
	bible["items"] = "Silver Revolver, Brass Valve Key"
	bible["world"] = "Flooded subterranean rail hub"
	var merged_lore: Dictionary = bible.duplicate(true)
	merged_lore["chapter_title"] = str(ch2.get("title", ""))
	merged_lore["mission"] = str(ch2.get("mission", ""))
	var beats_rows: Array[Dictionary] = [
		{
			"act": 0, "row": 0, "col": 0, "seq_code": "0200",
			"custom_title": "Sluice Gate", "beat_ids": [3], "notes": "Jam wheel with crowbar"
		}
	]
	var empty_mods: Array[String] = []
	var res_v: Variant = ai_backend.call(
		&"assemble_full_prompt", beats_rows, merged_lore, "harmon", "", empty_mods, "en"
	)
	var res: Dictionary = res_v if res_v is Dictionary else {}
	var usr_txt: String = str(res.get("user", ""))
	check_fn.call(
		usr_txt.contains("CHAPTER:") and usr_txt.contains("Chapter 2 - Floodgate"),
		"V2 prompt includes CHAPTER header for Chapter 2"
	)
	check_fn.call(
		usr_txt.contains("CHARACTERS:") and usr_txt.contains("Josephine K"),
		"V2 prompt includes shared bible CHARACTERS"
	)
	check_fn.call(
		usr_txt.contains("ITEMS") and usr_txt.contains("Silver Revolver"),
		"V2 prompt includes shared bible ITEMS"
	)
	check_fn.call(
		usr_txt.contains("[SEQ. 0200]"),
		"V2 prompt prefixes beat line with [SEQ. 0200]"
	)


## Verifies ScreenplayModel SEQ allocation, Fountain BBCode escaping, and all 3 exporters.
static func _test_screenplay_model(check_fn: Callable) -> void:
	var ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Chapter 1 - Docks", 3, 3, 4)
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0110", "custom_title": "First", "beat_ids": [], "notes": ""
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_2", "seq_code": "0120", "custom_title": "Second", "beat_ids": [], "notes": ""
	}
	var mid_code: String = ScreenplayModelCls.allocate_seq_code_for_coord(ch, "a0_r0_c1")
	check_fn.call(mid_code == "0115", "SEQ alloc between 0110 and 0120 == 0115 (got %s)" % mid_code)
	var c0: Dictionary = cells["a0_r0_c0"]
	var c2: Dictionary = cells["a0_r0_c2"]
	check_fn.call(
		str(c0.get("seq_code", "")) == "0110" and str(c2.get("seq_code", "")) == "0120",
		"SEQ alloc leaves existing codes untouched"
	)
	cells["a0_r0_c1"] = {
		"beat_uid": "b_3", "seq_code": "0111", "custom_title": "Tight", "beat_ids": [], "notes": ""
	}
	var tight_code: String = ScreenplayModelCls.allocate_seq_code_for_coord(ch, "a0_r1_c0")
	cells["a0_r1_c0"] = {
		"beat_uid": "b_4", "seq_code": "0112", "custom_title": "Next", "beat_ids": [], "notes": ""
	}
	var suf_code: String = ScreenplayModelCls.allocate_seq_code_for_coord(ch, "a0_r0_c1")
	check_fn.call(
		tight_code == "0120" or tight_code == "0130",
		"SEQ alloc after end increments cleanly (got %s)" % tight_code
	)
	var gap_ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Tight Gap", 1, 3, 2)
	var g_mat: Dictionary = gap_ch["matrix"]
	var g_cells: Dictionary = g_mat["cells"]
	g_cells["a0_r0_c0"] = {
		"beat_uid": "b_a", "seq_code": "0100", "custom_title": "A", "beat_ids": [], "notes": ""
	}
	g_cells["a0_r0_c2"] = {
		"beat_uid": "b_b", "seq_code": "0101", "custom_title": "B", "beat_ids": [], "notes": ""
	}
	var g_suf: String = ScreenplayModelCls.allocate_seq_code_for_coord(gap_ch, "a0_r0_c1")
	check_fn.call(g_suf == "0100A", "SEQ tight gap 0100..0101 -> 0100A (got %s)" % g_suf)
	check_fn.call(not suf_code.is_empty(), "SEQ mid query returned non-empty code")

	var sample_fountain: String = (
		"SEQ. 0110 — First\n\nINT. DOCK - NIGHT\n\n"
		+ "BELLA\n(quietly)\nKeep moving [[note [x]]].\n\n> CUT TO:"
	)
	var bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(sample_fountain)
	check_fn.call(
		bb.contains("[lb][lb]") and bb.contains("[color=#60A5FA]") and bb.contains("BELLA"),
		"parse_fountain_to_bbcode escapes brackets and styles headings/cues"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project("scr_mem", "Docks Game", "Ch 1")
	var p_chs: Array = proj["chapters"]
	p_chs[0] = ch
	var scr: Dictionary = proj["script"]
	var tp: Dictionary = scr["title_page"]
	tp["credit"] = "Written by"
	tp["author"] = "A. Writer"
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_1"] = sample_fountain
	var f_out: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	var m_out: String = ScreenplayModelCls.export_project_markdown(proj, "", "en")
	var h_out: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	check_fn.call(
		f_out.contains("Title: Docks Game") and f_out.contains("Credit: Written by")
		and f_out.contains("Author: A. Writer") and f_out.contains("# Chapter 1 - Docks")
		and f_out.contains("SEQ. 0110 — First") and f_out.contains("INT. DOCK - NIGHT")
		and f_out.contains("BELLA") and f_out.contains("(quietly)")
		and f_out.contains("Keep moving [[note [x]]].") and f_out.contains("> CUT TO:"),
		"export_project_fountain writes title page, chapter, SEQ, scene, dialogue, and transition"
	)
	check_fn.call(
		m_out.contains("# Docks Game") and m_out.contains("_Written by A. Writer_")
		and m_out.contains("## Chapter 1 - Docks") and m_out.contains("### SEQ. 0110 — First")
		and m_out.contains("```fountain") and m_out.contains("INT. DOCK - NIGHT")
		and m_out.contains("BELLA") and m_out.contains("```\n"),
		"export_project_markdown writes title, author, chapter, SEQ heading, and fountain fence"
	)
	check_fn.call(
		h_out.contains("<!DOCTYPE html>") and h_out.contains("@page { size: letter;")
		and h_out.contains("Courier New") and h_out.contains("class=\"title-page\"")
		and h_out.contains("<h2 class=\"chapter\">Chapter 1 - Docks</h2>")
		and h_out.contains("seq-heading") and h_out.contains("scene-heading")
		and h_out.contains("class=\"character\"") and h_out.contains("class=\"parenthetical\"")
		and h_out.contains("class=\"dialogue\"") and h_out.contains("class=\"transition\""),
		"export_project_printable_html writes printable US Letter Courier HTML with scene classes"
	)

	# Outline-only Beat Studio regression: synopsis with empty notes & empty beat_scripts + entity_tags.
	var outline_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"outline_mem", "Outline Noir", "Chapter 1 - Harbor"
	)
	var o_bible: Dictionary = outline_proj["bible"]
	o_bible["entities"] = [
		{
			"id": "ent_char_bella",
			"type": "character",
			"slug": "bella",
			"display_name": "Bella",
			"aliases": ["BELLA"]
		},
		{
			"id": "ent_loc_docks",
			"type": "location",
			"slug": "docks",
			"display_name": "Misty Docks"
		}
	]
	var o_ch: Dictionary = (outline_proj["chapters"] as Array)[0]
	o_ch["id"] = "ch_o1"
	var o_cells: Dictionary = (o_ch["matrix"] as Dictionary)["cells"]
	o_cells["a0_r0_c0"] = {
		"beat_uid": "b_o1",
		"seq_code": "0100",
		"custom_title": "Dock Arrival",
		"beat_ids": [1],
		"synopsis": "INT. DOCKS - NIGHT\n\nBella steps off the boat in heavy rain.\n\nMYSTERY_VOICE\nStay back.",
		"notes": "",
		"tags": ["stealth", "intro"],
		"links": [{"target_beat_uid": "b_o2", "label": "Next"}],
		"entity_tags": {
			"character_ids": ["ent_char_bella"],
			"location_ids": ["ent_loc_docks"],
			"item_ids": [],
			"enemy_ids": []
		}
	}
	o_cells["a0_r0_c1"] = {
		"beat_uid": "b_o2",
		"seq_code": "0200",
		"custom_title": "Legacy Notes Beat",
		"beat_ids": [2],
		"notes": "Legacy notes fallback line."
	}
	o_cells["a0_r0_c2"] = {
		"beat_uid": "b_o3",
		"seq_code": "0300",
		"custom_title": "Drafted Beat",
		"beat_ids": [3],
		"synopsis": "Outline synopsis overridden by draft.",
		"notes": "Legacy notes overridden by draft."
	}
	var o_bs: Dictionary = (outline_proj["script"] as Dictionary)["beat_scripts"]
	o_bs["ch_o1::b_o3"] = "Drafted scene body wins over synopsis."

	var of_out: String = ScreenplayModelCls.export_project_fountain(outline_proj, "", "en")
	var oh_out: String = ScreenplayModelCls.export_project_printable_html(outline_proj, "", "en")
	var om_out: String = ScreenplayModelCls.export_project_markdown(outline_proj, "", "en")
	var o_pages: Dictionary = ScreenplayModelCls.estimate_project_pages(outline_proj, "")
	var o_val: Dictionary = ScreenplayModelCls.validate_project_screenplay(outline_proj, "")
	var o_unknown: Array = o_val.get("unknown_speakers", [])
	var o_has_mystery: bool = false
	for u_var: Variant in o_unknown:
		if u_var is Dictionary and str((u_var as Dictionary).get("speaker", "")) == "MYSTERY_VOICE":
			o_has_mystery = true
	check_fn.call(
		of_out.contains("Bella steps off the boat in heavy rain.")
		and of_out.contains("# character:bella # location:docks")
		and of_out.contains("Legacy notes fallback line.")
		and of_out.contains("Drafted scene body wins over synopsis.")
		and of_out.contains("= Outline synopsis overridden by draft."),
		"export_project_fountain resolves script_body -> synopsis -> notes and entity tags"
	)
	check_fn.call(
		oh_out.contains("Bella steps off the boat in heavy rain.")
		and oh_out.contains("# character:bella # location:docks")
		and oh_out.contains("Legacy notes fallback line.")
		and oh_out.contains("Drafted scene body wins over synopsis.")
		and not oh_out.contains("Outline synopsis overridden by draft."),
		"export_project_printable_html resolves script_body -> synopsis -> notes and entity tags"
	)
	check_fn.call(
		om_out.contains("Bella steps off the boat in heavy rain.")
		and om_out.contains("# character:bella # location:docks")
		and om_out.contains("Legacy notes fallback line.")
		and om_out.contains("Drafted scene body wins over synopsis."),
		"export_project_markdown resolves script_body -> synopsis -> notes and entity tags"
	)
	check_fn.call(
		int(o_pages.get("lines", 0)) >= 4 and int(o_pages.get("pages", 0)) >= 1
		and o_has_mystery,
		"estimate_project_pages and validate_project_screenplay read outline-only synopses"
	)

	var o_fdx: String = FdxCodecCls.export_project_fdx(outline_proj, "", "en")
	var o_fdx_imp: Dictionary = FdxCodecCls.parse_fdx(o_fdx, "Fallback")
	var o_fdx_chs: Array = o_fdx_imp.get("chapters", [])
	var o_fdx_beats: Array = (
		(o_fdx_chs[0] as Dictionary).get("beats", []) if not o_fdx_chs.is_empty() else []
	)
	var o_fdx_fountain: String = str(o_fdx_imp.get("fountain", ""))
	var o_b0: Dictionary = o_fdx_beats[0] as Dictionary if o_fdx_beats.size() >= 1 else {}
	var o_b1: Dictionary = o_fdx_beats[1] as Dictionary if o_fdx_beats.size() >= 2 else {}
	var o_b2: Dictionary = o_fdx_beats[2] as Dictionary if o_fdx_beats.size() >= 3 else {}
	var o_fdx_content: String = o_fdx.substr(
		o_fdx.find("<Content>"), o_fdx.find("</Content>") - o_fdx.find("<Content>")
	)
	check_fn.call(
		o_fdx.contains("<SceneProperties ")
		and o_fdx.contains("SEQ. 0100")
		and o_fdx.contains("<TagData>")
		and o_fdx.contains("<TagCategories>")
		and o_fdx.contains("<TagDefinitions>")
		and o_fdx.contains("<Tags>")
		and o_fdx.contains("Slug=\"bella\"")
		and o_fdx.contains("Slug=\"docks\"")
		and o_fdx.contains("<SmartType>")
		and not o_fdx_content.contains("KgbField=")
		and o_fdx.contains("Bella steps off the boat in heavy rain.")
		and o_fdx.contains("Legacy notes fallback line.")
		and o_fdx.contains("Drafted scene body wins over synopsis.")
		and not o_fdx.contains("Outline synopsis overridden by draft."),
		"FdxCodec.export_project_fdx emits standard SceneProperties, TagData, SmartType without KgbField in Content"
	)
	check_fn.call(
		bool(o_fdx_imp.get("ok", false))
		and o_fdx_beats.size() == 3
		and str(o_b0.get("seq_code", "")) == "0100"
		and str(o_b0.get("entity_tag_line", "")) == "# character:bella # location:docks"
		and str(o_b0.get("body", "")).contains("Bella steps off the boat in heavy rain.")
		and not str(o_b0.get("body", "")).contains("SEQ. 0100")
		and not str(o_b0.get("body", "")).contains("# character:bella")
		and str(o_b1.get("seq_code", "")) == "0200"
		and str(o_b1.get("body", "")).contains("Legacy notes fallback line.")
		and str(o_b2.get("seq_code", "")) == "0300"
		and str(o_b2.get("body", "")).contains("Drafted scene body wins over synopsis.")
		and not o_fdx_fountain.contains("SEQ. 0100")
		and not o_fdx_fountain.contains("# character:bella"),
		"FdxCodec.parse_fdx round-trips outline beats, seq_code, and entity_tag_line cleanly"
	)


## Verifies all 10 Fountain 1.1 elements, print CSS, page estimator, FDX/Fountain round-trip, & UI.
static func _test_fountain_1_1_and_fdx_roundtrip(root: Node, check_fn: Callable) -> void:
	# 1. All 10 audited Fountain 1.1 syntax elements in AST, BBCode, and printable HTML.
	var audit_script: String = "\n".join([
		"# Act One Section",
		"",
		"EST. CITADEL - DAWN",
		"",
		".FLASHBACK - ROOFTOP",
		"",
		"BOOM!",
		"",
		"!INT. NOT A HEADING",
		"",
		"@McCLANE",
		"(whispering)",
		"We move *now*, **fast**, ***urgent***, and _quietly_ with beat_uid intact.",
		"",
		"ALICE",
		"Cover the door!",
		"",
		"BOB ^",
		"Already on it!",
		"",
		"> THE END <",
		"",
		"~Wishing you were somehow here again",
		"",
		"/*",
		"Multiline boneyard comment",
		"should never appear in output",
		"*/",
		"",
		"===",
		"",
		"> FADE TO BLACK."
	])
	var ast: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(audit_script)
	var by_type: Dictionary = {}
	for tok: Dictionary in ast:
		var tt: String = str(tok.get("type", ""))
		if not by_type.has(tt):
			by_type[tt] = []
		(by_type[tt] as Array).append(tok)

	var headings: Array = by_type.get("scene_heading", [])
	check_fn.call(
		headings.size() == 2
		and str((headings[0] as Dictionary).get("text", "")) == "EST. CITADEL - DAWN"
		and str((headings[1] as Dictionary).get("text", "")) == "FLASHBACK - ROOFTOP",
		"Fountain 1.1 AST parses EST. and forced . scene headings with sigil stripped"
	)

	var actions: Array = by_type.get("action", [])
	var action_texts: Array[String] = []
	for a_tok: Variant in actions:
		action_texts.append(str((a_tok as Dictionary).get("text", "")))
	check_fn.call(
		action_texts.has("BOOM!") and action_texts.has("INT. NOT A HEADING"),
		"Fountain 1.1 AST parses standalone BOOM! and forced ! action with sigil stripped"
	)

	var chars: Array = by_type.get("character", [])
	check_fn.call(
		chars.size() == 3
		and str((chars[0] as Dictionary).get("text", "")) == "McCLANE"
		and not bool((chars[0] as Dictionary).get("dual", false))
		and str((chars[1] as Dictionary).get("text", "")) == "ALICE"
		and str((chars[2] as Dictionary).get("text", "")) == "BOB"
		and bool((chars[2] as Dictionary).get("dual", false)),
		"Fountain 1.1 AST parses @McCLANE mixed-case and BOB ^ dual cues with sigils stripped"
	)
	check_fn.call(
		(by_type.get("centered", []) as Array).size() == 1
		and str(((by_type["centered"] as Array)[0] as Dictionary).get("text", "")) == "THE END"
		and (by_type.get("lyric", []) as Array).size() == 1
		and str(((by_type["lyric"] as Array)[0] as Dictionary).get("text", ""))
			== "Wishing you were somehow here again"
		and (by_type.get("page_break", []) as Array).size() == 1
		and (by_type.get("section", []) as Array).size() == 1
		and (by_type.get("boneyard", []) as Array).size() >= 3
		and (by_type.get("transition", []) as Array).size() == 1
		and str(((by_type["transition"] as Array)[0] as Dictionary).get("text", ""))
			== "FADE TO BLACK.",
		"Fountain 1.1 AST parses centered, lyric, page_break, section, boneyard, and forced transition"
	)

	# 2. BBCode preview conformance (no raw sigil leaks, inline emphasis, boneyard omitted).
	var bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(audit_script)
	var expected_dual_bb: String = (
		"[table=2]"
		+ "[cell expand=true][center][b]ALICE[/b][/center]\n[indent]Cover the door![/indent][/cell]"
		+ "[cell expand=true][center][b]BOB[/b][/center]\n[indent]Already on it![/indent][/cell]"
		+ "[/table]"
	)
	check_fn.call(
		bb.contains("[b][color=#60A5FA]FLASHBACK - ROOFTOP[/color][/b]")
		and bb.contains("[center][b]McCLANE[/b][/center]")
		and not bb.contains("@McCLANE") and not bb.contains("!INT.")
		and not bb.contains(".FLASHBACK") and not bb.contains("BOB ^")
		and not bb.contains("(DUAL)")
		and not bb.contains("~Wishing") and not bb.contains("Multiline boneyard")
		and bb.contains("[i]now[/i]") and bb.contains("[b]fast[/b]")
		and bb.contains("[b][i]urgent[/i][/b]") and bb.contains("[u]quietly[/u]")
		and bb.contains("beat_uid") and bb.contains("[center]THE END[/center]")
		and bb.contains("PAGE BREAK") and bb.contains("[right][b]FADE TO BLACK.[/b][/right]")
		and bb.contains("[table=2]") and bb.contains("[cell expand=true]")
		and bb.contains(expected_dual_bb),
		"Fountain 1.1 BBCode preview renders all 10 elements and two-column dual dialogue cleanly"
	)

	# 2b. Dual dialogue BBCode edge cases: orphan dual cue, emphasis/parentheticals, & notes.
	var orphan_dual_src: String = "INT. VAULT - NIGHT\n\nBOB ^\n(whispering)\nSolo dual line."
	var orphan_dual_bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(orphan_dual_src)
	check_fn.call(
		not orphan_dual_bb.contains("[table=2]")
		and not orphan_dual_bb.contains("[cell")
		and not orphan_dual_bb.contains("[/table]")
		and not orphan_dual_bb.contains("BOB ^")
		and orphan_dual_bb.contains("[center][b]BOB[/b][/center]")
		and orphan_dual_bb.contains("[indent]Solo dual line.[/indent]"),
		"Orphan dual cue renders cleanly as single-column dialogue without table tags"
	)

	var styled_dual_src: String = "\n".join([
		"ALICE",
		"(urgently)",
		"Grab the *blue* **wire**!",
		"",
		"[[Keep overlap tight]]",
		"",
		"BOB ^",
		"(grinning)",
		"Already cut the _red_ one."
	])
	var styled_dual_bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(styled_dual_src)
	check_fn.call(
		styled_dual_bb.contains("[table=2]")
		and styled_dual_bb.contains("[/table]")
		and styled_dual_bb.contains("[center][i][color=#9CA3AF](urgently)[/color][/i][/center]")
		and styled_dual_bb.contains("Grab the [i]blue[/i] [b]wire[/b]!")
		and styled_dual_bb.contains("[center][i][color=#9CA3AF](grinning)[/color][/i][/center]")
		and styled_dual_bb.contains("Already cut the [u]red[/u] one.")
		and styled_dual_bb.contains("[lb][lb]Keep overlap tight]]"),
		"Dual dialogue BBCode preserves inline emphasis, parentheticals, and intervening notes"
	)

	# 3. Printable HTML conformance, pagination CSS, dual dialogue, and omitted boneyards/sections.
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"f11_mem", "Confluence", "Chapter 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells0: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells0["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Audit Scene",
		"beat_ids": [], "notes": audit_script
	}
	var scr: Dictionary = proj["script"]
	var tp: Dictionary = scr["title_page"]
	tp["author"] = "Elena Vance"
	tp["source"] = "Based on the novel"
	tp["contact"] = "agent@example.com"
	tp["copyright"] = "2026 Studio"
	tp["notes"] = "Draft 2"
	(scr["beat_scripts"] as Dictionary)["ch_1::b_1"] = audit_script

	var f11_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "")
	var f11_beat_res: Dictionary = ScreenplayModelCls.render_beat_preview_bbcode(
		f11_beats[0], scr["beat_scripts"] as Dictionary, "en"
	)
	var f11_beat_bb: String = str(f11_beat_res.get("bbcode", ""))
	var f11_cache: Dictionary = ScreenplayModelCls.build_project_preview_cache(proj, "", "en")
	var f11_assembled: Dictionary = ScreenplayModelCls.assemble_project_preview_bbcode(f11_cache)
	var f11_cached_full_bb: String = str(f11_assembled.get("bbcode", ""))
	var f11_fallback_full_bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(
		ScreenplayModelCls.export_project_fountain(proj, "", "en")
	)
	check_fn.call(
		f11_beat_bb.contains(expected_dual_bb)
		and f11_cached_full_bb.contains(expected_dual_bb)
		and f11_fallback_full_bb.contains(expected_dual_bb),
		"Single-beat, cached full-script, and fallback full-script BBCode previews match on dual dialogue"
	)

	var html: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	check_fn.call(
		html.contains(".scene-heading {") and html.contains("break-after: avoid;")
		and html.contains("page-break-after: avoid;") and html.contains(".dual-dialogue {")
		and html.contains(".centered {") and html.contains(".page-break {"),
		"Printable HTML CSS includes break-after: avoid, dual-dialogue, centered, and page-break"
	)
	check_fn.call(
		html.contains("<div class=\"page-break\"></div>")
		and not html.contains("<p class=\"note\">===</p>")
		and not html.contains("Multiline boneyard")
		and not html.contains("Act One Section")
		and html.contains("<div class=\"dual-dialogue\">")
		and html.contains("<p class=\"centered\">THE END</p>")
		and html.contains("<p class=\"lyric\">Wishing you were somehow here again</p>")
		and html.contains("<em>now</em>") and html.contains("<strong>fast</strong>")
		and html.contains("<strong><em>urgent</em></strong>")
		and html.contains("<u>quietly</u>")
		and html.contains("Based on the novel") and html.contains("agent@example.com")
		and not html.contains("@McCLANE") and not html.contains("!INT."),
		"Printable HTML renders all 10 Fountain 1.1 elements, omits boneyards/# sections, & shows extended TP"
	)

	# 4. Extended title_page backward compatibility normalization on legacy schema v2 dict.
	var legacy_v2: Dictionary = {
		"schema_version": 2, "id": "legacy_tp", "title": "Legacy",
		"chapters": [ProjectSchemaCls.create_chapter(1, "Ch 1")],
		"script": {
			"title_page": {"title": "Legacy", "credit": "By", "author": "Old", "draft_date": "2025"},
			"beat_scripts": {}
		}
	}
	var norm_legacy: Dictionary = ProjectSchemaCls.normalize_project(legacy_v2)
	var norm_tp: Dictionary = (norm_legacy["script"] as Dictionary)["title_page"]
	check_fn.call(
		norm_tp.has("source") and str(norm_tp["source"]) == ""
		and norm_tp.has("contact") and str(norm_tp["contact"]) == ""
		and norm_tp.has("copyright") and str(norm_tp["copyright"]) == ""
		and norm_tp.has("notes") and str(norm_tp["notes"]) == "",
		"ProjectSchema.normalize_project defaults missing extended title_page keys to empty strings"
	)

	# 5. Live page-count and 1-minute-per-page runtime estimator.
	var est_empty: Dictionary = ScreenplayModelCls.estimate_fountain_pages("")
	var est_audit: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	var long_lines: Array[String] = []
	for li: int in range(60):
		long_lines.append("Line %d of action text occupying one full screenplay row." % li)
	var est_long: Dictionary = ScreenplayModelCls.estimate_fountain_pages("\n\n".join(long_lines))
	check_fn.call(
		int(est_empty.get("pages", -1)) == 0
		and int(est_audit.get("pages", 0)) >= 2
		and int(est_audit.get("minutes", 0)) == int(est_audit.get("pages", -1))
		and int(est_long.get("pages", 0)) >= 2,
		"ScreenplayModel page/runtime estimator computes 55-line US Letter pages and 1-min/page runtime"
	)

	# 6. Pure-GDScript FDX round-trip (incl. Cyrillic UTF-8, dual dialogue, parenthetical, transition).
	var fdx_script: String = "\n".join([
		"INT. BUNKER - NIGHT",
		"",
		"Алексей проверяет замок & дверь.",
		"",
		"@McCLANE",
		"(тихо)",
		"Мы **уходим** сейчас.",
		"",
		"ALICE",
		"Left column line.",
		"",
		"BOB ^",
		"Right column line.",
		"",
		"CUT TO:",
		"",
		"EXT. ROOFTOP - DAWN",
		"",
		"> THE END <"
	])
	(scr["beat_scripts"] as Dictionary)["ch_1::b_1"] = fdx_script
	var fdx_xml: String = FdxCodecCls.export_project_fdx(proj, "", "en")
	check_fn.call(
		fdx_xml.contains("<FinalDraft ") and fdx_xml.contains("<DualDialogue>")
		and fdx_xml.contains("Type=\"Scene Heading\"") and fdx_xml.contains("Type=\"Character\"")
		and fdx_xml.contains("Type=\"Parenthetical\"") and fdx_xml.contains("Type=\"Dialogue\"")
		and fdx_xml.contains("Type=\"Transition\"") and fdx_xml.contains("Алексей")
		and fdx_xml.contains("&amp;"),
		"FdxCodec.export_project_fdx emits valid Final Draft XML with DualDialogue and UTF-8 escaping"
	)
	var fdx_imp: Dictionary = FdxCodecCls.parse_fdx(fdx_xml, "Fallback")
	var fdx_tp: Dictionary = fdx_imp.get("title_page", {})
	var fdx_fountain: String = str(fdx_imp.get("fountain", ""))
	var fdx_ast: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(fdx_fountain)
	var fdx_has_dual: bool = false
	var fdx_has_mcclane: bool = false
	var fdx_has_paren: bool = false
	var fdx_has_trans: bool = false
	for ftok: Dictionary in fdx_ast:
		var ft: String = str(ftok.get("type", ""))
		var fx: String = str(ftok.get("text", ""))
		if ft == "character" and bool(ftok.get("dual", false)) and fx == "BOB":
			fdx_has_dual = true
		if ft == "character" and fx == "McCLANE":
			fdx_has_mcclane = true
		if ft == "parenthetical" and fx.contains("тихо"):
			fdx_has_paren = true
		if ft == "transition" and fx == "CUT TO:":
			fdx_has_trans = true
	check_fn.call(
		bool(fdx_imp.get("ok", false))
		and str(fdx_tp.get("title", "")) == "Confluence"
		and str(fdx_tp.get("author", "")) == "Elena Vance"
		and str(fdx_tp.get("source", "")) == "Based on the novel"
		and fdx_fountain.contains("INT. BUNKER - NIGHT")
		and fdx_fountain.contains("EXT. ROOFTOP - DAWN")
		and fdx_fountain.contains("Алексей проверяет замок & дверь.")
		and fdx_has_dual and fdx_has_mcclane and fdx_has_paren and fdx_has_trans,
		"FdxCodec.parse_fdx round-trips title page, scenes, Cyrillic, @McCLANE, parens, dual, transitions"
	)

	_test_fdx_full_roundtrip_and_project_import(root, check_fn)

	# 7. .fountain import into project (non-destructive new_chapter & append_current + SEQ/UID).
	var fountain_file_txt: String = "\n".join([
		"Title: Imported Noir",
		"Credit: Written by",
		"Author: Ivan Petrov",
		"Source: Original story",
		"Contact: ivan@example.com",
		"Copyright: 2026 Noir",
		"Notes: Shooting draft",
		"",
		"# Chapter Two - Rain",
		"",
		"INT. ALLEY - NIGHT",
		"",
		"Rain pours down.",
		"",
		"EXT. PIER - DAWN",
		"",
		"Fog lifts."
	])
	var f_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(fountain_file_txt, "Fallback")
	var imp_proj: Dictionary = ProjectSchemaCls.create_game_project("imp_mem", "Base", "Chapter 1")
	var base_ch: Dictionary = (imp_proj["chapters"] as Array)[0]
	((base_ch["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Existing Beat",
		"beat_ids": [], "notes": "Do not overwrite"
	}
	var add_ch_res: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		imp_proj, f_parsed, "new_chapter", "ch_1"
	)
	var imp_beats_after: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(imp_proj, "")
	var imp_tp: Dictionary = (imp_proj["script"] as Dictionary)["title_page"]
	var all_have_uid_seq: bool = true
	for ib: Dictionary in imp_beats_after:
		if str(ib.get("beat_uid", "")).is_empty() or str(ib.get("seq_code", "")).is_empty():
			all_have_uid_seq = false
	check_fn.call(
		bool(add_ch_res.get("ok", false))
		and (imp_proj["chapters"] as Array).size() == 2
		and imp_beats_after.size() == 3
		and str(imp_beats_after[0].get("custom_title", "")) == "Existing Beat"
		and str(imp_tp.get("source", "")) == "Original story"
		and str(imp_tp.get("contact", "")) == "ivan@example.com"
		and all_have_uid_seq,
		"Fountain import populates extended title page, preserves existing beats, assigns beat_uid/seq_code"
	)

	# 8. ScreenplayTab toolbar & live page count badge check.
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_res is PackedScene:
		var tab: Control = (sc_res as PackedScene).instantiate() as Control
		root.add_child(tab)
		var exp_menu_btn: MenuButton = tab.get(&"_export_menu_btn") as MenuButton
		var exp_popup: PopupMenu = exp_menu_btn.get_popup() if exp_menu_btn != null else null
		var has_html_item: bool = false
		var has_fdx_item: bool = false
		if exp_popup != null:
			for idx: int in range(exp_popup.item_count):
				var item_txt: String = exp_popup.get_item_text(idx)
				if item_txt.contains(".html"):
					has_html_item = true
				elif item_txt.contains(".fdx"):
					has_fdx_item = true
		var imp_btn: Button = tab.get(&"_import_btn") as Button
		var pg_badge: Label = tab.get(&"_page_count_badge") as Label
		tab.set(&"_project", proj)
		tab.set(&"_scope_chapter_id", "")
		tab.call(&"_populate_scope_options")
		tab.call(&"_rebuild_beat_list", false)
		tab.call(&"_refresh_page_estimate")
		check_fn.call(
			exp_menu_btn != null and has_html_item and has_fdx_item
			and imp_btn != null and imp_btn.text == "Import"
			and pg_badge != null and pg_badge.text.contains("min"),
			"ScreenplayTab shows Export menu (.html/.fdx), Import, and live page/runtime badge"
		)
		tab.queue_free()


## Verifies nested ScriptNote parsing, multi-chapter/multi-scene FDX round-trip, emphasis, and import.
static func _test_fdx_full_roundtrip_and_project_import(root: Node, check_fn: Callable) -> void:
	# 1. Nested <ScriptNote> with untyped and typed <Paragraph> nodes preserves outer <Text>.
	var nested_note_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\" Number=\"42\"><Text>INT. VAULT - NIGHT</Text></Paragraph>",
		"    <Paragraph Type=\"Action\">",
		"      <Text>Outer start. </Text>",
		"      <ScriptNote>",
		"        <Paragraph><Text>Untyped note paragraph</Text></Paragraph>",
		"        <Paragraph Type=\"Action\"><Text>Typed note paragraph</Text></Paragraph>",
		"      </ScriptNote>",
		"      <Text>Outer trailing run.</Text>",
		"    </Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var note_imp: Dictionary = FdxCodecCls.parse_fdx(nested_note_fdx, "Note Script")
	var note_fountain: String = str(note_imp.get("fountain", ""))
	var note_ast: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(note_fountain)
	var note_tok_count: int = 0
	for ntok: Dictionary in note_ast:
		if str(ntok.get("type", "")) == "note":
			note_tok_count += 1
	check_fn.call(
		bool(note_imp.get("ok", false))
		and note_fountain.contains("INT. VAULT - NIGHT #42#")
		and note_fountain.contains("Outer start. Outer trailing run.")
		and note_fountain.contains("[[Untyped note paragraph]]")
		and note_fountain.contains("[[Typed note paragraph]]")
		and note_tok_count == 2,
		"FdxCodec.parse_fdx preserves outer runs across nested ScriptNote paragraphs and emits [[note]]"
	)

	# 2. Combined inline emphasis with surrounding spaces round-trips cleanly.
	var style_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Action\">",
		"      <Text>Keep</Text>",
		"      <Text Style=\"Bold+Underline\"> sharp </Text>",
		"      <Text>and</Text>",
		"      <Text Style=\"Bold+Italic+Underline\">  alert! </Text>",
		"      <Text>plus</Text>",
		"      <Text Style=\"Italic+Underline\"> calm </Text>",
		"    </Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var style_imp: Dictionary = FdxCodecCls.parse_fdx(style_fdx, "Style Script")
	var style_fountain: String = str(style_imp.get("fountain", ""))
	var style_reexport: String = FdxCodecCls.export_fountain_to_fdx(style_fountain, {"title": "S"})
	check_fn.call(
		bool(style_imp.get("ok", false))
		and style_fountain.contains("Keep _**sharp**_ and  _***alert!***_ plus _*calm*_")
		and style_reexport.contains("Style=\"Bold+Underline\"")
		and style_reexport.contains("Style=\"Bold+Italic+Underline\"")
		and style_reexport.contains("Style=\"Italic+Underline\""),
		"FdxCodec round-trips Bold+Underline and Bold+Italic+Underline with spaces outside markers"
	)

	# 3. 2-chapter project with 2-scene beat, locked scene numbers 42/42A, note, synopsis, section, tags.
	var mc_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"fdx_mc_rt", "Multi-Chapter Test", "Act I: Arrival", 1, 2, 2, ""
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Act II: Escape", 1, 2, 2, "", "ch_2")
	(mc_proj["chapters"] as Array).append(ch2)
	var ch1: Dictionary = (mc_proj["chapters"] as Array)[0]
	var c1_cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1000", "custom_title": "Bunker Breach",
		"beat_ids": [], "notes": "", "locked": false,
		"entity_tags": {"character_ids": ["ent_hero"], "location_ids": [], "item_ids": [], "enemy_ids": []}
	}
	(mc_proj["bible"] as Dictionary)["entities"] = [
		{"id": "ent_hero", "type": "character", "slug": "hero", "display_name": "Hero"}
	]
	var c2_cells: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2_cells["a0_r0_c0"] = {
		"beat_uid": "b_2", "seq_code": "2000", "custom_title": "Sewer Escape",
		"beat_ids": [], "notes": "", "locked": false
	}
	var mc_bs: Dictionary = (mc_proj["script"] as Dictionary)["beat_scripts"]
	mc_bs["ch_1::b_1"] = "\n".join([
		"= Hero infiltrates the bunker.",
		"[[Check lighting continuity]]",
		"## Rooftop Turn",
		"",
		"INT. BUNKER - NIGHT #42#",
		"",
		"Hero opens the hatch.",
		"",
		"EXT. ROOFTOP - DAWN #42A#",
		"",
		"Flare illuminates the skyline."
	])
	mc_bs["ch_2::b_2"] = "INT. TUNNEL - NIGHT\n\nWater rushes past."
	var mc_xml: String = FdxCodecCls.export_project_fdx(mc_proj, "", "en")
	var mc_imp: Dictionary = FdxCodecCls.parse_fdx(mc_xml, "Fallback")
	var mc_chs: Array = mc_imp.get("chapters", []) as Array
	var mc_ch1: Dictionary = mc_chs[0] as Dictionary if mc_chs.size() >= 1 else {}
	var mc_ch2: Dictionary = mc_chs[1] as Dictionary if mc_chs.size() >= 2 else {}
	var mc_ch1_beats: Array = mc_ch1.get("beats", []) as Array
	var mc_ch2_beats: Array = mc_ch2.get("beats", []) as Array
	var mc_b0: Dictionary = mc_ch1_beats[0] as Dictionary if mc_ch1_beats.size() >= 1 else {}
	var mc_b1: Dictionary = mc_ch2_beats[0] as Dictionary if mc_ch2_beats.size() >= 1 else {}
	var b0_body: String = str(mc_b0.get("body", ""))
	var mc_content: String = mc_xml.substr(
		mc_xml.find("<Content>"), mc_xml.find("</Content>") - mc_xml.find("<Content>")
	)
	check_fn.call(
		mc_xml.contains("Version=\"4\"")
		and mc_xml.contains("<SceneProperties ")
		and mc_xml.contains("<Summary>")
		and mc_xml.contains("<TagData>")
		and mc_xml.contains("<SmartType>")
		and not mc_content.contains("KgbField=")
		and mc_xml.contains("Number=\"42\"")
		and mc_xml.contains("Number=\"42A\"")
		and mc_xml.contains("<ScriptNote>")
		and bool(mc_imp.get("ok", false))
		and mc_chs.size() == 2
		and str(mc_ch1.get("title", "")) == "Act I: Arrival"
		and str(mc_ch2.get("title", "")) == "Act II: Escape"
		and mc_ch1_beats.size() == 1
		and mc_ch2_beats.size() == 1
		and str(mc_b0.get("seq_code", "")) == "1000"
		and str(mc_b0.get("entity_tag_line", "")).contains("# character:hero")
		and b0_body.contains("INT. BUNKER - NIGHT #42#")
		and b0_body.contains("EXT. ROOFTOP - DAWN #42A#")
		and b0_body.contains("[[Check lighting continuity]]")
		and str(mc_b0.get("synopsis", "")).contains("Hero infiltrates the bunker.")
		and not b0_body.contains("= Hero infiltrates the bunker.")
		and b0_body.contains("## Rooftop Turn")
		and str(mc_b1.get("seq_code", "")) == "2000",
		"FdxCodec round-trips 2 chapters, multi-scene beat, seq_code, entity tags, scene numbers, notes, synopses"
	)

	# 4. External FDX without KgbField metadata still groups into 1 chapter split by Scene Heading.
	var ext_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\"><Text>INT. CAFE - DAY</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Steam rises.</Text></Paragraph>",
		"    <Paragraph Type=\"Scene Heading\"><Text>EXT. STREET - DAY</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Traffic honks.</Text></Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var ext_imp: Dictionary = FdxCodecCls.parse_fdx(ext_fdx, "External Script")
	var ext_chs: Array = ext_imp.get("chapters", []) as Array
	var ext_beats: Array = (
		(ext_chs[0] as Dictionary).get("beats", []) as Array if ext_chs.size() == 1 else []
	)
	check_fn.call(
		bool(ext_imp.get("ok", false)) and ext_chs.size() == 1 and ext_beats.size() == 2,
		"External FDX without KgbField groups into 1 chapter with beats split by Scene Heading"
	)

	# 5. Numeric XML entities (decimal/hex in parse_fdx + double-escaped/invalid in _unescape_xml).
	var num_ent_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\" Number=\"&#52;2\">",
		"      <Text>INT. ARCHIVE &#x2014; NIGHT</Text>",
		"    </Paragraph>",
		"    <Paragraph Type=\"Action\">",
		"      <Text>Don&#8217;t move&#X2026; line&#10;break.</Text>",
		"    </Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var num_imp: Dictionary = FdxCodecCls.parse_fdx(num_ent_fdx, "Entity Script")
	var num_fountain: String = str(num_imp.get("fountain", ""))
	var raw_unesc: String = FdxCodecCls._unescape_xml(
		"Don&#8217;t &#x2014; &#X2026; &amp;#8217; &#0; &#xD800; &#xDFFF; &#x110000;"
	)
	check_fn.call(
		bool(num_imp.get("ok", false))
		and num_fountain.contains("INT. ARCHIVE — NIGHT #42#")
		and num_fountain.contains("Don’t move… line\nbreak.")
		and raw_unesc == "Don’t — … &#8217; &#0; &#xD800; &#xDFFF; &#x110000;",
		"FdxCodec._unescape_xml decodes decimal/hex entities, keeps double-escaped and invalid raw"
	)

	# 6. DualDialogue StartsNewPage round-trip and empty wrapper non-leak check.
	var dual_pb_fountain: String = "\n".join([
		"INT. LAB - NIGHT",
		"",
		"Monitors hum.",
		"",
		"===",
		"",
		"ALICE",
		"Left column after break.",
		"",
		"BOB ^",
		"Right column after break."
	])
	var dual_pb_xml: String = FdxCodecCls.export_fountain_to_fdx(
		dual_pb_fountain,
		{
			"title": "Dual Break Test",
			"credit": "Written by",
			"author": "A. Writer",
			"screenplay_by": "S. Adapter",
			"story_by": "B. Originator",
			"based_on": "The Novella"
		}
	)
	var dual_pb_imp: Dictionary = FdxCodecCls.parse_fdx(dual_pb_xml, "Fallback")
	var dual_pb_tp: Dictionary = dual_pb_imp.get("title_page", {}) as Dictionary
	var dual_pb_rt_fountain: String = str(dual_pb_imp.get("fountain", ""))
	var dual_pb_reexport: String = FdxCodecCls.export_fountain_to_fdx(
		dual_pb_rt_fountain, dual_pb_tp
	)
	var empty_wrap_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph StartsNewPage=\"Yes\"></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>No leaked page break.</Text></Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var empty_wrap_imp: Dictionary = FdxCodecCls.parse_fdx(empty_wrap_fdx, "Empty Wrap")
	var empty_wrap_fountain: String = str(empty_wrap_imp.get("fountain", ""))
	check_fn.call(
		dual_pb_xml.contains("<Paragraph StartsNewPage=\"Yes\">\n      <DualDialogue>")
		and bool(dual_pb_imp.get("ok", false))
		and dual_pb_rt_fountain.contains("===\n\nALICE\nLeft column after break.")
		and dual_pb_rt_fountain.contains("BOB ^\nRight column after break.")
		and dual_pb_reexport.contains("<Paragraph StartsNewPage=\"Yes\">\n      <DualDialogue>")
		and bool(empty_wrap_imp.get("ok", false))
		and not empty_wrap_fountain.contains("===")
		and empty_wrap_fountain.contains("No leaked page break."),
		"FdxCodec round-trips DualDialogue StartsNewPage and ignores empty wrapper breaks"
	)
	check_fn.call(
		dual_pb_xml.contains("KgbField=\"screenplay_by\"")
		and dual_pb_xml.contains("KgbField=\"story_by\"")
		and dual_pb_xml.contains("KgbField=\"based_on\"")
		and str(dual_pb_tp.get("screenplay_by", "")) == "S. Adapter"
		and str(dual_pb_tp.get("story_by", "")) == "B. Originator"
		and str(dual_pb_tp.get("based_on", "")) == "The Novella",
		"FdxCodec round-trips screenplay_by, story_by, and based_on title-page credit fields"
	)

	# 7. End-to-end ScriptImporter.parse_file on .fdx file + ProjectsTab *.fdx filter.
	var tmp_fdx: String = ProjectSettings.globalize_path("user://tmp_smoke_v2_import.fdx")
	var wf: FileAccess = FileAccess.open(tmp_fdx, FileAccess.WRITE)
	if wf != null:
		wf.store_string(mc_xml)
		wf.close()
	var parsed_proj: Dictionary = ScriptImporterCls.parse_file(tmp_fdx)
	DirAccess.remove_absolute(tmp_fdx)
	check_fn.call(
		bool(parsed_proj.get("ok", false))
		and str(parsed_proj.get("format", "")) == "fdx"
		and int(parsed_proj.get("chapters_count", 0)) == 2
		and int(parsed_proj.get("beats_count", 0)) == 2,
		"ScriptImporter.parse_file imports .fdx into normalized ProjectSchema v2 project"
	)

	_test_beat_import_metadata_and_entity_tags(parsed_proj, mc_imp, check_fn)

	if root != null:
		var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
		if pt_res is PackedScene:
			var ptab: Control = (pt_res as PackedScene).instantiate() as Control
			root.add_child(ptab)
			var dlg: FileDialog = ptab.get(&"_import_dialog") as FileDialog
			var has_fdx_filter: bool = false
			if dlg != null:
				for flt: String in dlg.filters:
					if flt.contains("*.fdx"):
						has_fdx_filter = true
						break
			check_fn.call(has_fdx_filter, "ProjectsTab import dialog filters include *.fdx")
			ptab.queue_free()


## Verifies FDX/Fountain/Markdown synopsis isolation and entity_tags hydration across import paths.
static func _test_beat_import_metadata_and_entity_tags(
	parsed_fdx_res: Dictionary,
	mc_fdx_imp: Dictionary,
	check_fn: Callable
) -> void:
	# A. ScriptImporter.parse_file on FDX isolates synopsis from beat_scripts and hydrates entity_tags.
	var imp_proj: Dictionary = parsed_fdx_res.get("project", {}) as Dictionary
	var imp_chs: Array = imp_proj.get("chapters", []) as Array
	var imp_bs: Dictionary = (imp_proj.get("script", {}) as Dictionary).get("beat_scripts", {}) as Dictionary
	var imp_c1_cells: Dictionary = (
		((imp_chs[0] as Dictionary).get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
		if imp_chs.size() >= 1 else {}
	)
	var imp_c2_cells: Dictionary = (
		((imp_chs[1] as Dictionary).get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
		if imp_chs.size() >= 2 else {}
	)
	var imp_cell1: Dictionary = imp_c1_cells.get("a0_r0_c0", {}) as Dictionary
	var imp_cell2: Dictionary = imp_c2_cells.get("a0_r0_c0", {}) as Dictionary
	var imp_uid1: String = str(imp_cell1.get("beat_uid", ""))
	var imp_uid2: String = str(imp_cell2.get("beat_uid", ""))
	var imp_script1: String = str(imp_bs.get("ch_1::%s" % imp_uid1, ""))
	var imp_script2: String = str(imp_bs.get("ch_2::%s" % imp_uid2, ""))
	var imp_tags1: Dictionary = imp_cell1.get("entity_tags", {}) as Dictionary
	var imp_char_ids1: Array = imp_tags1.get("character_ids", []) as Array
	var imp_ent_map: Dictionary = EntityRegistryCls.build_entity_map(imp_proj)
	var imp_hero_ent: Dictionary = (
		imp_ent_map.get(str(imp_char_ids1[0]), {}) as Dictionary
		if not imp_char_ids1.is_empty() else {}
	)
	check_fn.call(
		str(imp_cell1.get("synopsis", "")) == "Hero infiltrates the bunker."
		and not str(imp_cell1.get("synopsis", "")).contains("INT. BUNKER")
		and imp_script1.contains("INT. BUNKER - NIGHT #42#")
		and str(imp_cell2.get("synopsis", "")) == ""
		and imp_script2.contains("INT. TUNNEL - NIGHT")
		and imp_char_ids1.size() == 1
		and str(imp_hero_ent.get("type", "")) == "character"
		and str(imp_hero_ent.get("slug", "")) == "hero",
		"ScriptImporter.parse_file FDX isolates beat synopsis from script body and hydrates entity_tags"
	)

	# B. ScreenplayModel.apply_imported_script_to_project preserves synopsis & links existing entities.
	var existing_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"in_proj_imp", "Existing Project", "Original Ch 1"
	)
	(existing_proj["bible"] as Dictionary)["entities"] = [
		{
			"id": "ent_existing_hero",
			"type": "character",
			"slug": "hero",
			"display_name": "Existing Hero"
		}
	]
	var fdx_apply: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		existing_proj, mc_fdx_imp, "new_chapter", "ch_1"
	)
	var ex_chs: Array = existing_proj.get("chapters", []) as Array
	var fdx_new_ch: Dictionary = ex_chs[1] as Dictionary if ex_chs.size() >= 2 else {}
	var fdx_new_cell: Dictionary = (
		((fdx_new_ch.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary).get(
			"a0_r0_c0", {}
		) as Dictionary
	)
	var fdx_new_cids: Array = (
		(fdx_new_cell.get("entity_tags", {}) as Dictionary).get("character_ids", []) as Array
	)
	var hero_count_after_fdx: int = 0
	for e_var: Variant in EntityRegistryCls.get_entities(existing_proj):
		if e_var is Dictionary and str((e_var as Dictionary).get("slug", "")) == "hero":
			hero_count_after_fdx += 1
	check_fn.call(
		bool(fdx_apply.get("ok", false))
		and str(fdx_new_cell.get("synopsis", "")) == "Hero infiltrates the bunker."
		and fdx_new_cids == ["ent_existing_hero"]
		and hero_count_after_fdx == 1,
		"apply_imported_script_to_project (FDX) preserves synopsis and links existing entities without duplication"
	)

	var ftn_with_tags: String = "\n".join([
		"Title: Tagged Fountain",
		"",
		"# Chapter X - Pier",
		"",
		"SEQ. 0100 — Pier Watch",
		"# character:hero # location:secret_pier",
		"",
		"= Quiet arrival at the pier.",
		"",
		"EXT. SECRET PIER - NIGHT",
		"",
		"Fog rolls across the water."
	])
	var ftn_imp: Dictionary = ScreenplayModelCls.parse_fountain_import(ftn_with_tags, "Fallback")
	var ftn_apply: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		existing_proj, ftn_imp, "new_chapter", "ch_1"
	)
	var ftn_chs: Array = existing_proj.get("chapters", []) as Array
	var ftn_new_ch: Dictionary = (
		ftn_chs[ftn_chs.size() - 1] as Dictionary if not ftn_chs.is_empty() else {}
	)
	var ftn_new_cell: Dictionary = (
		((ftn_new_ch.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary).get(
			"a0_r0_c0", {}
		) as Dictionary
	)
	var ftn_tags: Dictionary = ftn_new_cell.get("entity_tags", {}) as Dictionary
	var ftn_cids: Array = ftn_tags.get("character_ids", []) as Array
	var ftn_lids: Array = ftn_tags.get("location_ids", []) as Array
	var ex_map: Dictionary = EntityRegistryCls.build_entity_map(existing_proj)
	var pier_ent: Dictionary = (
		ex_map.get(str(ftn_lids[0]), {}) as Dictionary if not ftn_lids.is_empty() else {}
	)
	var hero_count_after_ftn: int = 0
	for e_var2: Variant in EntityRegistryCls.get_entities(existing_proj):
		if e_var2 is Dictionary and str((e_var2 as Dictionary).get("slug", "")) == "hero":
			hero_count_after_ftn += 1
	check_fn.call(
		bool(ftn_apply.get("ok", false))
		and str(ftn_new_cell.get("synopsis", "")) == "Quiet arrival at the pier."
		and ftn_cids == ["ent_existing_hero"]
		and hero_count_after_ftn == 1
		and ftn_lids.size() == 1
		and str(pier_ent.get("type", "")) == "location"
		and str(pier_ent.get("slug", "")) == "secret_pier",
		"apply_imported_script_to_project (Fountain) preserves synopsis, reuses existing hero, and registers missing location"
	)

	# C. ScriptImporter hydrates entity_tags consistently for Fountain and Markdown files.
	var ftn_si_proj: Dictionary = ScriptImporterCls.parse_fountain(ftn_with_tags, "Fallback")
	var ftn_si_cell: Dictionary = (
		(((ftn_si_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	).get("a0_r0_c0", {}) as Dictionary
	var ftn_si_tags: Dictionary = ftn_si_cell.get("entity_tags", {}) as Dictionary
	var md_with_tags: String = "\n".join([
		"# Tagged Outline",
		"",
		"## Chapter 1 - Harbor",
		"",
		"### SEQ. 0100 — Dock Arrival",
		"# character:bella # location:docks # item:cipher_key",
		"",
		"> Bella arrives with the cipher key.",
		"",
		"```fountain",
		"INT. DOCKS - NIGHT",
		"",
		"Bella steps ashore.",
		"```"
	])
	var md_si_proj: Dictionary = ScriptImporterCls.parse_markdown(md_with_tags, "Fallback")
	var md_si_cell: Dictionary = (
		(((md_si_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		as Dictionary
	).get("a0_r0_c0", {}) as Dictionary
	var md_si_tags: Dictionary = md_si_cell.get("entity_tags", {}) as Dictionary
	var md_resolved: Dictionary = EntityRegistryCls.resolve_entity_tags(
		EntityRegistryCls.build_entity_map(md_si_proj), md_si_tags
	)
	check_fn.call(
		(ftn_si_tags.get("character_ids", []) as Array).size() == 1
		and (ftn_si_tags.get("location_ids", []) as Array).size() == 1
		and str(ftn_si_cell.get("synopsis", "")) == "Quiet arrival at the pier."
		and (md_si_tags.get("character_ids", []) as Array).size() == 1
		and (md_si_tags.get("location_ids", []) as Array).size() == 1
		and (md_si_tags.get("item_ids", []) as Array).size() == 1
		and str(md_resolved.get("tag_line", "")) == "# character:bella # location:docks # item:cipher_key"
		and str(md_si_cell.get("synopsis", "")) == "Bella arrives with the cipher key.",
		"ScriptImporter hydrates entity_tags consistently for Fountain and Markdown imports"
	)


## Verifies HistoryManager per-snapshot storage, undo/redo/jump, migration, and directory cleanup.
static func _test_history_manager(check_fn: Callable) -> void:
	var hm: HistoryManagerCls = HistoryManagerCls.new()
	hm.delete_for_project(TEMP_HIST_ID)
	hm.load_for_project(TEMP_HIST_ID, {"step": 0})
	check_fn.call(hm.get_entries_meta().size() == 1, "HistoryManager seeds Initial State")
	for i: int in range(1, 60):
		hm.push_snapshot("Step %d" % i, {"step": i})
	hm.flush()
	var meta_capped: Array[Dictionary] = hm.get_entries_meta()
	check_fn.call(meta_capped.size() == 50, "HistoryManager caps entries at 50")

	var hist_dir: String = "user://history/%s" % TEMP_HIST_ID
	var index_path: String = "%s/index.json" % hist_dir
	var snap_files_before: Array[String] = _list_snapshot_files(hist_dir)
	check_fn.call(
		FileAccess.file_exists(index_path) and snap_files_before.size() == 50
		and not FileAccess.file_exists("%s/snap_1.json" % hist_dir),
		"HistoryManager writes index.json and caps snap_<seq>.json files at 50"
	)

	var mtimes_before: Dictionary = _collect_file_mtimes(hist_dir, snap_files_before)
	var u_snap: Dictionary = hm.undo()
	check_fn.call(int(u_snap.get("step", -1)) == 58 and hm.can_redo(), "HistoryManager undo OK")
	var r_snap: Dictionary = hm.redo()
	check_fn.call(int(r_snap.get("step", -1)) == 59 and not hm.can_redo(), "HistoryManager redo OK")
	var j_snap: Dictionary = hm.jump_to(0)
	check_fn.call(int(j_snap.get("step", -1)) == 10, "HistoryManager jump_to(0) hits capped step 10")

	var snap_files_after: Array[String] = _list_snapshot_files(hist_dir)
	var mtimes_after: Dictionary = _collect_file_mtimes(hist_dir, snap_files_after)
	check_fn.call(
		snap_files_after == snap_files_before and mtimes_after == mtimes_before
		and not HistoryManagerCls._pending_tasks_by_project.has(TEMP_HIST_ID),
		"HistoryManager undo/redo/jump_to leaves all snap_<seq>.json files untouched"
	)

	var hm2: HistoryManagerCls = HistoryManagerCls.new()
	hm2.load_for_project(TEMP_HIST_ID, {})
	var lazy_snap: Dictionary = hm2.jump_to(0)
	check_fn.call(
		hm2.get_entries_meta().size() == 50 and hm2.get_current_index() == 0
		and int(lazy_snap.get("step", -1)) == 10,
		"HistoryManager persists entries, current_index, and lazy-loads snapshots across reload"
	)

	hm2.jump_to(47)
	hm2.push_snapshot("Branch Edit", {"step": 999})
	hm2.flush()
	check_fn.call(
		hm2.get_entries_meta().size() == 49 and _list_snapshot_files(hist_dir).size() == 49,
		"HistoryManager prunes redo-branch snap_<seq>.json files on push_snapshot"
	)

	hm2.clear_keep_current({"step": 1000})
	hm2.flush()
	check_fn.call(
		hm2.get_entries_meta().size() == 1 and _list_snapshot_files(hist_dir).size() == 1,
		"HistoryManager clear_keep_current removes older snap_<seq>.json files"
	)

	hm2.delete_for_project(TEMP_HIST_ID)
	var legacy_path: String = "user://history/%s.history.json" % TEMP_HIST_ID
	var dir_global: String = ProjectSettings.globalize_path(hist_dir)
	check_fn.call(
		not DirAccess.dir_exists_absolute(dir_global) and not FileAccess.file_exists(legacy_path),
		"HistoryManager delete_for_project cleans up directory and legacy file"
	)

	_test_history_legacy_migration(check_fn)


## Verifies automatic migration from legacy `<project_id>.history.json` into per-snapshot storage.
static func _test_history_legacy_migration(check_fn: Callable) -> void:
	var legacy_id: String = TEMP_HIST_ID + "_legacy"
	var hm: HistoryManagerCls = HistoryManagerCls.new()
	hm.delete_for_project(legacy_id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://history"))
	var legacy_path: String = "user://history/%s.history.json" % legacy_id
	var legacy_file: FileAccess = FileAccess.open(legacy_path, FileAccess.WRITE)
	if legacy_file != null:
		legacy_file.store_string(JSON.stringify({
			"project_id": legacy_id,
			"current_index": 1,
			"entries": [
				{"label": "Initial State", "time_str": "10:00:00", "ts": 100.0, "snapshot": {"s": 1}},
				{"label": "Second", "time_str": "10:01:00", "ts": 101.0, "snapshot": {"s": 2}},
				{"label": "Third", "time_str": "10:02:00", "ts": 102.0, "snapshot": {"s": 3}}
			]
		}, "\t"))
		legacy_file.close()
	hm.load_for_project(legacy_id, {})
	var hist_dir: String = "user://history/%s" % legacy_id
	var mig_ok: bool = (
		hm.get_entries_meta().size() == 3 and hm.get_current_index() == 1
		and FileAccess.file_exists("%s/index.json" % hist_dir)
		and _list_snapshot_files(hist_dir).size() == 3
		and not FileAccess.file_exists(legacy_path)
	)
	var u_mig: Dictionary = hm.undo()
	var r_mig: Dictionary = hm.redo()
	check_fn.call(
		mig_ok and int(u_mig.get("s", -1)) == 1 and int(r_mig.get("s", -1)) == 2,
		"HistoryManager migrates legacy .history.json and deletes legacy file"
	)
	hm.delete_for_project(legacy_id)


## Lists sorted `snap_*.json` filenames inside `dir_path`.
static func _list_snapshot_files(dir_path: String) -> Array[String]:
	var files: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return files
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.begins_with("snap_") and entry.ends_with(".json"):
			files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files


## Maps each filename in `files` under `dir_path` to its OS modification timestamp.
static func _collect_file_mtimes(dir_path: String, files: Array[String]) -> Dictionary:
	var mtimes: Dictionary = {}
	for f: String in files:
		mtimes[f] = FileAccess.get_modified_time("%s/%s" % [dir_path, f])
	return mtimes


## Round-trips all 5 AI providers' settings, verifies 0600 permissions, and checks env-var keys.
static func _test_five_provider_settings_roundtrip(data_store: Node, check_fn: Callable) -> void:
	var backup: Dictionary = {}
	for prop: String in PROVIDER_PROPS:
		backup[prop] = str(data_store.get(StringName(prop)))
	var env_vars: Array[String] = [
		"GEMINI_API_KEY", "ANTHROPIC_API_KEY", "OPENAI_API_KEY", "CUSTOM_AI_API_KEY"
	]
	var env_backup: Dictionary = {}
	for env_name: String in env_vars:
		if OS.has_environment(env_name):
			env_backup[env_name] = OS.get_environment(env_name)
		OS.unset_environment(env_name)
	data_store.call(&"_load_settings")
	var test_vals: Dictionary = {
		"ollama_model": "smoke_ollama:1b",
		"gemini_model": "gemini-smoke",
		"gemini_api_key": "gk_smoke_123",
		"claude_model": "claude-smoke",
		"claude_api_key": "ck_smoke_456",
		"openai_model": "gpt-smoke",
		"openai_api_key": "ok_smoke_789",
		"custom_base_url": "https://example.invalid/v1",
		"custom_api_key": "cust_smoke_000",
		"custom_model": "custom-smoke-m",
		"custom_preset_name": "SmokePreset"
	}
	for k_var: Variant in test_vals.keys():
		data_store.set(StringName(str(k_var)), str(test_vals[k_var]))
	for p_name: String in ["ollama", "gemini", "claude", "openai", "custom"]:
		data_store.call(&"set_provider", p_name)
		data_store.call(&"_load_settings")
		check_fn.call(
			str(data_store.get(&"provider")) == p_name,
			"Settings round-trip provider == '%s'" % p_name
		)
	var all_fields_ok: bool = true
	for k_var: Variant in test_vals.keys():
		var prop_name: String = str(k_var)
		if str(data_store.get(StringName(prop_name))) != str(test_vals[k_var]):
			all_fields_ok = false
	check_fn.call(all_fields_ok, "Settings round-trip preserves all 5 providers' models and keys")
	if OS.has_feature("linux") or OS.has_feature("macos"):
		var cfg_global: String = ProjectSettings.globalize_path("user://settings.cfg")
		var perms: int = FileAccess.get_unix_permissions(cfg_global)
		var expected_perms: int = FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER
		check_fn.call(
			perms == expected_perms,
			"settings.cfg has 0600 POSIX permissions (got %o)" % perms
		)
	var env_secret: String = "gk_env_smoke_secret"
	OS.set_environment("GEMINI_API_KEY", env_secret)
	data_store.call(&"_load_settings")
	check_fn.call(
		str(data_store.get(&"gemini_api_key")) == env_secret
		and bool(data_store.call(&"is_api_key_from_env", "gemini_api_key")),
		"DataStore loads GEMINI_API_KEY from environment"
	)
	data_store.call(&"save_settings")
	var disk_cfg: ConfigFile = ConfigFile.new()
	var cfg_load_err: Error = disk_cfg.load("user://settings.cfg")
	var disk_key: String = str(disk_cfg.get_value("ai", "gemini_api_key", ""))
	var raw_cfg: String = FileAccess.get_file_as_string("user://settings.cfg")
	check_fn.call(
		cfg_load_err == OK and disk_key.is_empty() and not raw_cfg.contains(env_secret),
		"Environment-sourced API key is not written to user://settings.cfg"
	)
	for env_name: String in env_vars:
		if env_backup.has(env_name):
			OS.set_environment(env_name, str(env_backup[env_name]))
		else:
			OS.unset_environment(env_name)
	for prop: String in PROVIDER_PROPS:
		data_store.set(StringName(prop), str(backup[prop]))
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")


## Verifies Ctrl+S preserves env-sourced keys, persists local overrides, and updates key-source UI.
static func _test_ctrl_s_api_key_save(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var backup: Dictionary = {}
	for prop: String in PROVIDER_PROPS:
		backup[prop] = str(data_store.get(StringName(prop)))
	var env_vars: Array[String] = [
		"GEMINI_API_KEY", "ANTHROPIC_API_KEY", "OPENAI_API_KEY", "CUSTOM_AI_API_KEY"
	]
	var env_backup: Dictionary = {}
	for env_name: String in env_vars:
		if OS.has_environment(env_name):
			env_backup[env_name] = OS.get_environment(env_name)
		OS.unset_environment(env_name)
	OS.set_environment("GEMINI_API_KEY", "gk_env_ctrl_s")
	OS.set_environment("CUSTOM_AI_API_KEY", "cust_env_ctrl_s")
	data_store.call(&"_load_settings")

	var tab_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	var tab: Node = (tab_res as PackedScene).instantiate() if tab_res is PackedScene else null
	check_fn.call(tab != null, "AISettingsTab instantiates for Ctrl+S API key save checks")
	if tab != null:
		root.add_child(tab)
		var gem_edit: LineEdit = tab.get(&"_api_key_edit") as LineEdit
		var gem_lbl: Label = tab.get(&"_api_key_label") as Label
		var cloud_ui: Dictionary = tab.get(&"_cloud_ui") as Dictionary
		var cust_refs: Dictionary = cloud_ui.get("custom", {}) as Dictionary
		var cust_edit: LineEdit = cust_refs.get("key_edit") as LineEdit
		var cust_lbl: Label = cust_refs.get("key_lbl") as Label
		check_fn.call(
			gem_edit != null and cust_edit != null
			and gem_edit.text.is_empty() and cust_edit.text.is_empty(),
			"AISettingsTab leaves env-sourced API key inputs empty on load"
		)

		var handled_env: bool = bool(tab.call(&"handle_shortcut_action", &"save"))
		var disk_after_env: Dictionary = SecretStoreCls.load_secrets()
		check_fn.call(
			handled_env
			and str(data_store.get(&"gemini_api_key")) == "gk_env_ctrl_s"
			and str(data_store.get(&"custom_api_key")) == "cust_env_ctrl_s"
			and bool(data_store.call(&"is_api_key_from_env", "gemini_api_key"))
			and bool(data_store.call(&"is_api_key_from_env", "custom_api_key")),
			"Ctrl+S preserves env-sourced Gemini and Custom API keys in memory"
		)
		check_fn.call(
			str(disk_after_env.get("gemini", "")).is_empty()
			and str(disk_after_env.get("custom", "")).is_empty(),
			"Ctrl+S does not write env-sourced API keys to user://secrets.cfg"
		)

		gem_edit.text = "gk_local_ctrl_s_override"
		cust_edit.text = "cust_local_ctrl_s_override"
		var handled_override: bool = bool(tab.call(&"handle_shortcut_action", &"save"))
		var disk_after_override: Dictionary = SecretStoreCls.load_secrets()
		check_fn.call(
			handled_override
			and str(data_store.get(&"gemini_api_key")) == "gk_local_ctrl_s_override"
			and str(data_store.get(&"custom_api_key")) == "cust_local_ctrl_s_override"
			and not bool(data_store.call(&"is_api_key_from_env", "gemini_api_key"))
			and not bool(data_store.call(&"is_api_key_from_env", "custom_api_key")),
			"Ctrl+S applies typed local API key overrides and clears env-source tracking"
		)
		check_fn.call(
			str(disk_after_override.get("gemini", "")) == "gk_local_ctrl_s_override"
			and str(disk_after_override.get("custom", "")) == "cust_local_ctrl_s_override",
			"Ctrl+S persists typed local API key overrides to user://secrets.cfg"
		)
		check_fn.call(
			gem_lbl != null and cust_lbl != null
			and not gem_lbl.text.contains("GEMINI_API_KEY")
			and not cust_lbl.text.contains("CUSTOM_AI_API_KEY"),
			"Ctrl+S refreshes key-source UI labels after saving local overrides"
		)
		root.remove_child(tab)
		tab.free()

	data_store.set(&"custom_api_key", "")
	check_fn.call(
		str(data_store.call(&"get_effective_api_key", "custom")) == "cust_env_ctrl_s",
		"DataStore.get_effective_api_key('custom') falls back to CUSTOM_AI_API_KEY"
	)

	for env_name: String in env_vars:
		if env_backup.has(env_name):
			OS.set_environment(env_name, str(env_backup[env_name]))
		else:
			OS.unset_environment(env_name)
	for prop: String in PROVIDER_PROPS:
		data_store.set(StringName(prop), str(backup[prop]))
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")


## Instantiates all 9 tabs plus main.tscn and frees them immediately to verify tree wiring.
static func _test_all_scenes_instantiate(
	root: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	for scene_path: String in SCENE_PATHS:
		var res: Resource = ResourceLoader.load(scene_path)
		var short_name: String = scene_path.get_file()
		if not (res is PackedScene):
			check_fn.call(false, "Scene loads as PackedScene: %s" % short_name)
			continue
		var packed: PackedScene = res
		var inst: Node = packed.instantiate()
		check_fn.call(inst != null, "Scene instantiates: %s" % short_name)
		if inst != null:
			root.add_child(inst)
			check_fn.call(inst.get_script() != null, "Scene script attached: %s" % short_name)
			root.remove_child(inst)
			inst.free()
	var ollama_var: Variant = ai_backend.get(&"ollama")
	if ollama_var is Node:
		var ollama_node: Node = ollama_var
		var tags_var: Variant = ollama_node.get(&"_tags_http")
		if tags_var is HTTPRequest:
			var tags_http: HTTPRequest = tags_var
			tags_http.cancel_request()


## Verifies the auto-export rule file exists and is non-empty.
static func _test_auto_export_rule(check_fn: Callable) -> void:
	var rule_path: String = "res://.agents/rules/auto-export-desktop.md"
	var exists: bool = FileAccess.file_exists(rule_path)
	var content: String = FileAccess.get_file_as_string(rule_path) if exists else ""
	check_fn.call(
		exists and content.contains("./export.sh"),
		".agents/rules/auto-export-desktop.md exists and mandates ./export.sh"
	)


## Verifies v2.1 BeatMatrixOps add/delete/shift, row >= 8, range select, and insert-move.
static func _test_beat_matrix_ops_v21(check_fn: Callable) -> void:
	var ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Ops Test", 3, 2, 8)
	var mat: Dictionary = ch["matrix"]
	var new_coord: String = BeatMatrixOpsCls.add_slot_to_act(mat, 0)
	check_fn.call(
		new_coord == "a0_r8_c0" and BeatMatrixOpsCls.get_act_slot_count(mat, 0) == 17,
		"BeatMatrixOps add_slot_to_act adds row>=8 slot (got %s)" % new_coord
	)
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b1", "seq_code": "0100", "custom_title": "One", "beat_ids": [1], "notes": "N1"
	}
	cells["a0_r1_c0"] = {
		"beat_uid": "b2", "seq_code": "0110", "custom_title": "Two", "beat_ids": [2], "notes": "N2"
	}
	cells["a0_r8_c0"] = {
		"beat_uid": "b3", "seq_code": "0120", "custom_title": "Far", "beat_ids": [3], "notes": "N3"
	}
	var del_ok: bool = BeatMatrixOpsCls.delete_empty_slot(mat, "a0_r0_c1")
	var shifted_cells: Dictionary = mat["cells"]
	var shifted_b2: Dictionary = shifted_cells.get("a0_r0_c1", {})
	var shifted_b3: Dictionary = shifted_cells.get("a0_r7_c1", {})
	check_fn.call(
		del_ok and str(shifted_b2.get("beat_uid", "")) == "b2"
		and str(shifted_b3.get("beat_uid", "")) == "b3"
		and BeatMatrixOpsCls.get_act_slot_count(mat, 0) == 16,
		"BeatMatrixOps delete_empty_slot shifts later slots including row>=8 down by -1"
	)
	var rng: Array[String] = BeatMatrixOpsCls.get_range_coords(mat, "a0_r0_c0", "a0_r1_c0")
	check_fn.call(
		rng.size() == 3 and rng[0] == "a0_r0_c0" and rng[2] == "a0_r1_c0",
		"BeatMatrixOps get_range_coords returns inclusive reading-order coords"
	)
	var move_ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Move Test", 2, 2, 2)
	var m_mat: Dictionary = move_ch["matrix"]
	var m_cells: Dictionary = m_mat["cells"]
	m_cells["a0_r0_c0"] = {
		"beat_uid": "s1", "seq_code": "0100", "custom_title": "S1", "beat_ids": [1], "notes": ""
	}
	m_cells["a0_r0_c1"] = {
		"beat_uid": "s2", "seq_code": "0110", "custom_title": "S2", "beat_ids": [2], "notes": ""
	}
	m_cells["a1_r0_c0"] = {
		"beat_uid": "t1", "seq_code": "0120", "custom_title": "T1", "beat_ids": [3], "notes": ""
	}
	m_cells["a1_r0_c1"] = {
		"beat_uid": "t2", "seq_code": "0130", "custom_title": "T2", "beat_ids": [4], "notes": ""
	}
	var sel: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
	var mv_ok: bool = BeatMatrixOpsCls.move_selected_cells_insert(m_mat, sel, "a1_r0_c0")
	var after_cells: Dictionary = m_mat["cells"]
	var uids_seen: Array[String] = []
	for k_var: Variant in after_cells.keys():
		var c_var: Variant = after_cells.get(k_var)
		if c_var is Dictionary:
			var c_dict: Dictionary = c_var
			uids_seen.append(str(c_dict.get("beat_uid", "")))
	var all_kept: bool = (
		uids_seen.has("s1") and uids_seen.has("s2")
		and uids_seen.has("t1") and uids_seen.has("t2")
	)
	check_fn.call(
		mv_ok and all_kept and after_cells.size() == 4
		and BeatMatrixOpsCls.get_act_slot_count(m_mat, 1) >= 4,
		"BeatMatrixOps move_selected_cells_insert shifts without overwriting beats"
	)


## Verifies lossless legacy notes->synopsis migration and decoupled beat_scripts independence.
static func _test_notes_script_unify_v21(check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("unify_v21", "Unify", "Ch 1")
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var mat: Dictionary = ch0["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "u1", "seq_code": "0100", "custom_title": "OnlyNote",
		"beat_ids": [1], "notes": "INT. HALL - DAY\nNote only body."
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "u2", "seq_code": "0110", "custom_title": "OnlyScript",
		"beat_ids": [2], "notes": ""
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "u3", "seq_code": "0120", "custom_title": "BothDiff",
		"beat_ids": [3], "notes": "Alpha note."
	}
	var scr: Dictionary = proj["script"]
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::u2"] = "Script only body."
	bs["ch_1::u3"] = "Beta script."
	var n1: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var n2: Dictionary = ProjectSchemaCls.normalize_project(n1)
	var n1_scr: Dictionary = n1["script"]
	var n1_bs: Dictionary = n1_scr["beat_scripts"]
	var n2_scr: Dictionary = n2["script"]
	var n2_bs: Dictionary = n2_scr["beat_scripts"]
	var n1_chs: Array = n1["chapters"]
	var n1_ch0: Dictionary = n1_chs[0]
	var n1_mat: Dictionary = n1_ch0["matrix"]
	var n1_cells: Dictionary = n1_mat["cells"]
	var c1: Dictionary = n1_cells["a0_r0_c0"]
	var c2: Dictionary = n1_cells["a0_r0_c1"]
	var c3: Dictionary = n1_cells["a0_r0_c2"]
	check_fn.call(
		str(n1_bs.get("ch_1::u1", "")) == "INT. HALL - DAY\nNote only body."
		and str(c1.get("synopsis", "")) == "INT. HALL - DAY\nNote only body."
		and str(c2.get("synopsis", "")) == ""
		and str(n1_bs.get("ch_1::u2", "")) == "Script only body."
		and str(c3.get("synopsis", "")) == "Alpha note."
		and str(n1_bs.get("ch_1::u3", "")) == "Beta script.",
		"ProjectSchema.normalize_project migrates legacy notes and keeps synopsis decoupled"
	)
	c3["synopsis"] = "Edited card summary"
	n1_bs["ch_1::u3"] = "INT. VAULT - NIGHT\nUpdated Fountain."
	var n3: Dictionary = ProjectSchemaCls.normalize_project(n1)
	var n3_bs: Dictionary = (n3["script"] as Dictionary)["beat_scripts"]
	var n3_c3: Dictionary = (((n3["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)[
		"cells"
	]["a0_r0_c2"]
	check_fn.call(
		str(n3_c3.get("synopsis", "")) == "Edited card summary"
		and str(n3_bs.get("ch_1::u3", "")) == "INT. VAULT - NIGHT\nUpdated Fountain."
		and str(n1_bs.get("ch_1::u2", "")) == str(n2_bs.get("ch_1::u2", "")),
		"Post-migration synopsis & beat_scripts edits stay independent and idempotent"
	)
	var md_out: String = ScreenplayModelCls.export_project_markdown(n2, "", "en")
	var note_hits: int = md_out.count("Note only body.")
	check_fn.call(
		note_hits == 1 and not md_out.contains("> INT. HALL - DAY"),
		"ScreenplayModel Markdown export avoids duplicate > synopsis quote (hits=%d)" % note_hits
	)


## Verifies Beat Studio insert drag, hover cues, bank UID round-trips, inline edit, & shrink guard.
static func _test_beat_studio_matrix_upgrades(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	_check_single_insert_and_hover(root, check_fn)
	_check_bank_roundtrip_and_multi_drop(check_fn)
	_check_inline_edit_and_undo(root, data_store, check_fn)
	_check_grid_shrink_and_org_controls(root, check_fn)


## Verifies single-card insert-and-shift drag and BeatMatrixCell drag-hover indicator lifecycle.
static func _check_single_insert_and_hover(root: Node, check_fn: Callable) -> void:
	var ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Insert Test", 1, 3, 2)
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	cells["a0_r0_c0"] = {"beat_uid": "b1", "seq_code": "0100", "custom_title": "A", "beat_ids": [1]}
	cells["a0_r0_c1"] = {"beat_uid": "b2", "seq_code": "0110", "custom_title": "B", "beat_ids": [2]}
	cells["a0_r0_c2"] = {"beat_uid": "b3", "seq_code": "0120", "custom_title": "C", "beat_ids": [3]}
	var single: Array[String] = ["a0_r0_c2"]
	var ok: bool = BeatMatrixOpsCls.move_selected_cells_insert(mat, single, "a0_r0_c0")
	var after: Dictionary = mat["cells"]
	check_fn.call(
		ok and str((after.get("a0_r0_c0", {}) as Dictionary).get("beat_uid", "")) == "b3"
		and str((after.get("a0_r0_c1", {}) as Dictionary).get("beat_uid", "")) == "b1"
		and str((after.get("a0_r0_c2", {}) as Dictionary).get("beat_uid", "")) == "b2",
		"Single-card move_selected_cells_insert inserts C before A and shifts A, B right"
	)
	var cell_script: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd")
	var cell_w: Control = cell_script.new() as Control
	root.add_child(cell_w)
	cell_w.call(&"setup", 0, 0, 1, cells["a0_r0_c1"])
	var can_drop: bool = bool(cell_w.call(
		&"_can_drop_data", Vector2.ZERO, {"type": "kgb_matrix_cell", "from_coord": "a0_r0_c0"}
	))
	var hovered_on: bool = bool(cell_w.get(&"is_drag_hovered"))
	cell_w.notification(Control.NOTIFICATION_DRAG_END)
	var hovered_off: bool = bool(cell_w.get(&"is_drag_hovered"))
	check_fn.call(
		can_drop and hovered_on and not hovered_off,
		"BeatMatrixCell shows drop-target hover indicator and clears on drag end"
	)
	root.remove_child(cell_w)
	cell_w.free()


## Verifies beat_uid/seq_code/synopsis/color_tag survive Beat Bank round-trips and multi-drops.
static func _check_bank_roundtrip_and_multi_drop(check_fn: Callable) -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project("rt_mem", "RT", "Ch 1", 2, 2, 2)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var mat: Dictionary = ch0["matrix"]
	var cells: Dictionary = mat["cells"]
	var bank: Array = ch0["beat_bank"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_42", "seq_code": "0110", "custom_title": "Bridge",
		"beat_ids": [5], "synopsis": "Cross broken span", "color_tag": "amber", "locked": true,
		"entity_tags": {
			"character_ids": ["ent_1", "ent_1"], "location_ids": ["ent_2"],
			"item_ids": [], "enemy_ids": []
		}
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_43", "seq_code": "0120", "custom_title": "Ambush",
		"beat_ids": [7], "synopsis": "Roof snipers", "color_tag": "red", "locked": false
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_42"] = "EXT. BRIDGE - NIGHT\nWind howls."
	var uid_counter: Array[int] = [0]
	var uid_fn: Callable = func() -> String:
		uid_counter[0] += 1
		return "bk_%d" % uid_counter[0]
	var colors_script: GDScript = ResourceLoader.load("res://scripts/ui/beat_card_colors.gd")
	var dialog_script: GDScript = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	var drop_coords: Array[String] = colors_script.call(
		&"extract_bank_drop_coords",
		{"type": "kgb_matrix_multi", "from_coords": ["a0_r0_c0", "a0_r0_c1"]}
	)
	var moved: int = BeatMatrixOpsCls.move_cells_to_bank(mat, bank, drop_coords, uid_fn)
	var b0: Dictionary = bank[0] if bank.size() > 0 and bank[0] is Dictionary else {}
	var b0_tags: Dictionary = b0.get("entity_tags", {}) if b0.get("entity_tags") is Dictionary else {}
	check_fn.call(
		moved == 2 and bank.size() == 2 and cells.is_empty()
		and str(b0.get("beat_uid", "")) == "b_42"
		and str(b0.get("seq_code", "")) == "0110"
		and str(b0.get("synopsis", "")) == "Cross broken span"
		and str(b0.get("color_tag", "")) == "amber"
		and bool(b0.get("locked", false))
		and b0_tags.get("character_ids", []) == ["ent_1"]
		and b0_tags.get("location_ids", []) == ["ent_2"],
		"Multi-cell return to Beat Bank preserves metadata and normalized entity_tags"
	)
	var placed_ok: bool = bool(dialog_script.call(
		&"place_bank_card_on_cell", proj, ch0, cells, bank, 0, "a1_r0_c0", "bk_disp"
	))
	var restored: Dictionary = cells.get("a1_r0_c0", {})
	var r_tags: Dictionary = (
		restored.get("entity_tags", {}) if restored.get("entity_tags") is Dictionary else {}
	)
	var f_out: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	check_fn.call(
		placed_ok and str(restored.get("beat_uid", "")) == "b_42"
		and str(restored.get("seq_code", "")) == "0110"
		and str(restored.get("synopsis", "")) == "Cross broken span"
		and str(restored.get("color_tag", "")) == "amber"
		and bool(restored.get("locked", false))
		and r_tags.get("character_ids", []) == ["ent_1"]
		and r_tags.get("location_ids", []) == ["ent_2"]
		and f_out.contains("Wind howls."),
		"Beat Bank round-trip retains beat_uid, metadata, entity_tags, and screenplay text"
	)


## Verifies inline editing on BeatMatrixCell & BeatBankCard plus Undo/Redo via DataStore.
static func _check_inline_edit_and_undo(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var cell_script: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd")
	var cell_w: Control = cell_script.new() as Control
	root.add_child(cell_w)
	cell_w.call(&"setup", 0, 0, 0, {"beat_uid": "b1", "custom_title": "Old", "synopsis": "Old syn"})
	var got_cell: Array[String] = ["", ""]
	cell_w.connect(&"inline_edited", func(_c: String, t: String, s: String) -> void:
		got_cell[0] = t
		got_cell[1] = s
	)
	cell_w.call(&"begin_inline_edit", false)
	(cell_w.get(&"_title_edit") as LineEdit).text = "New Title"
	(cell_w.get(&"_synopsis_edit") as TextEdit).text = "New Synopsis"
	cell_w.call(&"commit_inline_edit")
	check_fn.call(
		got_cell[0] == "New Title" and got_cell[1] == "New Synopsis",
		"BeatMatrixCell inline edit emits updated title and synopsis"
	)
	root.remove_child(cell_w)
	cell_w.free()

	var bank_script: GDScript = ResourceLoader.load("res://scripts/ui/beat_bank_card.gd")
	var bank_w: Control = bank_script.new() as Control
	root.add_child(bank_w)
	bank_w.call(&"setup", {"uid": "bk1", "custom_title": "Bank Old", "synopsis": "Bank syn"})
	var got_bank: Array[String] = ["", ""]
	bank_w.connect(&"inline_edited", func(_u: String, t: String, s: String) -> void:
		got_bank[0] = t
		got_bank[1] = s
	)
	bank_w.call(&"begin_inline_edit", false)
	(bank_w.get(&"_title_edit") as LineEdit).text = "Bank New"
	(bank_w.get(&"_synopsis_edit") as TextEdit).text = "Bank New Syn"
	bank_w.call(&"commit_inline_edit")
	check_fn.call(
		got_bank[0] == "Bank New" and got_bank[1] == "Bank New Syn",
		"BeatBankCard inline edit emits updated title and synopsis"
	)
	root.remove_child(bank_w)
	bank_w.free()

	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created: Dictionary = data_store.call(&"create_project", "Inline Undo Test", 2, 2, 2)
	var pid: String = str(created.get("id", ""))
	if not pid.is_empty():
		created["beat_uid_seq"] = 2
		var ch0: Dictionary = (created["chapters"] as Array)[0]
		((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
			"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Start",
			"beat_ids": [1], "synopsis": "Initial syn"
		}
		((created["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_1"] = "INT. A"
		data_store.call(&"save_project", pid, created, "", "")
		data_store.call(&"set_active_project", pid)
		var bs_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
		var bs_tab: Node = bs_packed.instantiate()
		root.add_child(bs_tab)
		bs_tab.call(&"_on_cell_inline_edited", "a0_r0_c0", "Renamed", "Updated syn")
		var after_edit: Dictionary = data_store.call(&"load_project", pid)
		var ae_cell: Dictionary = (((after_edit["chapters"] as Array)[0] as Dictionary)[
			"matrix"
		] as Dictionary)["cells"]["a0_r0_c0"]
		var ae_bs: Dictionary = (after_edit["script"] as Dictionary)["beat_scripts"]
		var undo_ok: bool = bool(data_store.call(&"undo_project"))
		var after_undo: Dictionary = data_store.call(&"load_project", pid)
		var au_cell: Dictionary = (((after_undo["chapters"] as Array)[0] as Dictionary)[
			"matrix"
		] as Dictionary)["cells"]["a0_r0_c0"]
		check_fn.call(
			str(ae_cell.get("synopsis", "")) == "Updated syn"
			and str(ae_bs.get("ch_1::b_1", "")) == "INT. A"
			and undo_ok and str(au_cell.get("synopsis", "")) == "Initial syn",
			"Inline edit commits undoably via DataStore.save_project without altering beat_scripts"
		)
		var slot_dlg: Node = bs_tab.get(&"_slot_dialog") as Node
		bs_tab.call(&"_on_cell_edit_requested", "a0_r0_c0")
		(slot_dlg.get(&"_custom_title_edit") as LineEdit).text = "Dialog Renamed"
		(slot_dlg.get(&"_notes_edit") as TextEdit).text = "Dialog Updated syn"
		slot_dlg.call(&"_on_confirmed")
		var after_dlg: Dictionary = data_store.call(&"load_project", pid)
		var ad_cells: Dictionary = (((after_dlg["chapters"] as Array)[0] as Dictionary)[
			"matrix"
		] as Dictionary)["cells"]
		var ad_cell: Dictionary = ad_cells["a0_r0_c0"]
		var ad_bs: Dictionary = (after_dlg["script"] as Dictionary)["beat_scripts"]
		check_fn.call(
			str(ad_cell.get("custom_title", "")) == "Dialog Renamed"
			and str(ad_cell.get("synopsis", "")) == "Dialog Updated syn"
			and str(ad_bs.get("ch_1::b_1", "")) == "INT. A",
			"BeatSlotDialog save updates metadata without overwriting beat_scripts"
		)
		bs_tab.call(&"_on_cell_edit_requested", "a0_r0_c1")
		(slot_dlg.get(&"_custom_title_edit") as LineEdit).text = "Fresh Beat"
		(slot_dlg.get(&"_notes_edit") as TextEdit).text = "Fresh syn"
		slot_dlg.call(&"_on_confirmed")
		var after_new: Dictionary = data_store.call(&"load_project", pid)
		var an_cells: Dictionary = (((after_new["chapters"] as Array)[0] as Dictionary)[
			"matrix"
		] as Dictionary)["cells"]
		var an_cell: Dictionary = an_cells.get("a0_r0_c1", {})
		var an_uid: String = str(an_cell.get("beat_uid", "")).strip_edges()
		var an_seq: String = str(an_cell.get("seq_code", "")).strip_edges()
		var an_bs: Dictionary = (after_new["script"] as Dictionary)["beat_scripts"]
		check_fn.call(
			not an_uid.is_empty() and not an_seq.is_empty()
			and not an_bs.has("ch_1::%s" % an_uid)
			and str(an_bs.get("ch_1::b_1", "")) == "INT. A",
			"New beat via BeatSlotDialog assigns beat_uid/seq_code without legacy script overwrite"
		)
		root.remove_child(bs_tab)
		bs_tab.free()
		data_store.call(&"delete_project", pid)
		data_store.call(&"set_active_project", prev_active)


## Verifies grid-shrink overflow guard, color/search filtering, and collapsible Act headers.
static func _check_grid_shrink_and_org_controls(root: Node, check_fn: Callable) -> void:
	var ch: Dictionary = ProjectSchemaCls.create_chapter(1, "Shrink Test", 3, 3, 2)
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	var bank: Array = ch["beat_bank"]
	cells["a0_r0_c0"] = {
		"beat_uid": "k1", "seq_code": "0100", "custom_title": "Keep",
		"beat_ids": [1], "synopsis": "Intro", "color_tag": "blue"
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "o1", "seq_code": "0110", "custom_title": "ColOverflow",
		"beat_ids": [2], "synopsis": "Out col", "color_tag": "red", "locked": true,
		"entity_tags": {
			"character_ids": ["ent_c1"], "location_ids": ["ent_l1"],
			"item_ids": [], "enemy_ids": []
		}
	}
	cells["a2_r0_c0"] = {
		"beat_uid": "o2", "seq_code": "0120", "custom_title": "ActOverflow",
		"beat_ids": [3], "synopsis": "Out act", "color_tag": "green"
	}
	var oob: Array[String] = BeatMatrixOpsCls.find_out_of_bounds_filled_coords(mat, 2, 2)
	var moved: int = BeatMatrixOpsCls.shrink_matrix_moving_overflow(
		mat, bank, 2, 2, func() -> String: return "bk_s"
	)
	var exported_coords: Array[String] = ScreenplayModelCls.get_sorted_filled_coords(ch)
	var ov0: Dictionary = bank[0] if bank.size() > 0 and bank[0] is Dictionary else {}
	var ov0_tags: Dictionary = (
		ov0.get("entity_tags", {}) if ov0.get("entity_tags") is Dictionary else {}
	)
	check_fn.call(
		oob.size() == 2 and moved == 2 and bank.size() == 2
		and exported_coords.size() == 1 and exported_coords[0] == "a0_r0_c0"
		and str(ov0.get("beat_uid", "")) == "o1"
		and str(ov0.get("seq_code", "")) == "0110"
		and str(ov0.get("synopsis", "")) == "Out col"
		and str(ov0.get("color_tag", "")) == "red"
		and bool(ov0.get("locked", false))
		and ov0_tags.get("character_ids", []) == ["ent_c1"]
		and ov0_tags.get("location_ids", []) == ["ent_l1"],
		"Grid shrink moves overflow beats to Beat Bank preserving entity_tags and metadata"
	)
	var colors_script: GDScript = ResourceLoader.load("res://scripts/ui/beat_card_colors.gd")
	var match_hit: bool = bool(
		colors_script.call(&"cell_matches_filter", cells["a0_r0_c0"], "intro", "blue")
	)
	var match_miss: bool = bool(
		colors_script.call(&"cell_matches_filter", cells["a0_r0_c0"], "intro", "red")
	)
	check_fn.call(
		match_hit and not match_miss,
		"BeatCardColors.cell_matches_filter filters by synopsis text and color_tag"
	)
	var bs_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var bs_tab: Node = bs_packed.instantiate()
	root.add_child(bs_tab)
	var toolbar_ok: bool = (
		bs_tab.find_child("MatrixSearchEdit", true, false) != null
		and bs_tab.find_child("ColorFilterOption", true, false) != null
		and bs_tab.find_child("BulkBankBtn", true, false) != null
		and bs_tab.find_child("BulkColorBtn", true, false) != null
	)
	bs_tab.call(&"_on_act_collapse_toggled", 0)
	var acts_vbox: VBoxContainer = bs_tab.find_child("ActsVBox", true, false) as VBoxContainer
	var act_bodies: Dictionary = bs_tab.get(&"_act_bodies") as Dictionary
	var act0_body: Control = act_bodies.get(0) as Control
	check_fn.call(
		toolbar_ok and acts_vbox != null and act0_body != null and not act0_body.visible,
		"BeatStudioTab toolbar controls present and collapsible Act 0 header hides its body"
	)
	root.remove_child(bs_tab)
	bs_tab.free()


## Verifies v2.1 Propp formula decoding (EN/RU) and complete subtype metadata in propp_data.json.
static func _test_propp_v21(data_store: Node, check_fn: Callable) -> void:
	var propp_var: Variant = data_store.get(&"propp_data")
	var propp_d: Dictionary = propp_var if propp_var is Dictionary else {}
	var qs_var: Variant = propp_d.get("quick_start")
	var qs_ok: bool = false
	if qs_var is Dictionary:
		var qs_d: Dictionary = qs_var
		qs_ok = not qs_d.is_empty()
	check_fn.call(qs_ok, "propp_data.json contains non-empty quick_start")
	var a_subs: int = 0
	var lack_subs: int = 0
	var b_subs: int = 0
	var ru_ok: bool = true
	var fns_var: Variant = propp_d.get("functions")
	var fns: Array = fns_var if fns_var is Array else []
	for fn_var: Variant in fns:
		if not (fn_var is Dictionary):
			continue
		var fn_d: Dictionary = fn_var
		if str(fn_d.get("name_ru", "")).strip_edges().is_empty():
			ru_ok = false
		var sym: String = str(fn_d.get("symbol", ""))
		if sym == "A":
			var sd: Variant = fn_d.get("subtype_details")
			if sd is Array:
				var sd_arr: Array = sd
				a_subs = sd_arr.size()
			var ld: Variant = fn_d.get("lack_subtype_details")
			if ld is Array:
				var ld_arr: Array = ld
				lack_subs = ld_arr.size()
		elif sym == "B":
			var bsd: Variant = fn_d.get("subtype_details")
			if bsd is Array:
				var bsd_arr: Array = bsd
				b_subs = bsd_arr.size()
	check_fn.call(a_subs == 19, "propp_data.json A has 19 subtypes (got %d)" % a_subs)
	check_fn.call(lack_subs == 6, "propp_data.json a has 6 lack subtypes (got %d)" % lack_subs)
	check_fn.call(b_subs == 7, "propp_data.json B has 7 subtypes (got %d)" % b_subs)
	check_fn.call(ru_ok, "propp_data.json functions all have name_ru")

	var empty_map: Dictionary = {}
	var en_res: Dictionary = ProppFormulaParserCls.parse("A⁹ B⁵", empty_map, propp_d, "en")
	var ru_res: Dictionary = ProppFormulaParserCls.parse("A⁹ B⁵", empty_map, propp_d, "ru")
	var en_lines_var: Variant = en_res.get("outline_lines")
	var en_lines: Array = en_lines_var if en_lines_var is Array else []
	var ru_lines_var: Variant = ru_res.get("outline_lines")
	var ru_lines: Array = ru_lines_var if ru_lines_var is Array else []
	var en_out: String = "\n".join(PackedStringArray(en_lines))
	var ru_out: String = "\n".join(PackedStringArray(ru_lines))
	check_fn.call(
		bool(en_res.get("valid", false)) and en_out.contains("Expulsion")
		and en_out.contains("B⁵"),
		"ProppFormulaParser EN decodes A⁹ -> Expulsion and B⁵"
	)
	check_fn.call(
		bool(ru_res.get("valid", false)) and ru_out.contains("Изгнание")
		and ru_out.contains("B⁵"),
		"ProppFormulaParser RU decodes A⁹ -> Изгнание and B⁵"
	)


## Verifies all 8 built-in breakdowns exist with non-empty entries and beat IDs in 1..55.
static func _test_all_breakdowns_v21(data_store: Node, check_fn: Callable) -> void:
	var list_var: Variant = data_store.call(&"list_breakdowns")
	var list_arr: Array = list_var if list_var is Array else []
	for bd_id: String in EXPECTED_BREAKDOWNS:
		check_fn.call(list_arr.has(bd_id), "DataStore.list_breakdowns() contains '%s'" % bd_id)
		var bd_var: Variant = data_store.call(&"load_breakdown", bd_id)
		var bd: Dictionary = bd_var if bd_var is Dictionary else {}
		var entries_var: Variant = bd.get("entries")
		var entries: Array = entries_var if entries_var is Array else []
		var ids_ok: bool = not entries.is_empty()
		for e_var: Variant in entries:
			if not (e_var is Dictionary):
				ids_ok = false
				break
			var e_d: Dictionary = e_var
			var bids_var: Variant = e_d.get("beat_ids")
			var bids: Array = bids_var if bids_var is Array else []
			for b_var: Variant in bids:
				var bid: int = int(b_var)
				if bid < 1 or bid > 55:
					ids_ok = false
					break
			if not ids_ok:
				break
		check_fn.call(
			not entries.is_empty() and ids_ok,
			"Breakdown '%s' has %d entries with valid 1..55 beat IDs" % [bd_id, entries.size()]
		)
		var local_name: String = str(bd.get("local_filename", "")).strip_edges()
		check_fn.call(
			local_name.is_empty() or bool(data_store.call(&"is_valid_video_filename", local_name)),
			"Breakdown '%s' local_filename '%s' is empty or valid bare video" % [bd_id, local_name]
		)


## Verifies valid Gemini preset list, legacy migration, and MainController tab indices.
static func _test_gemini_and_tabs_v21(check_fn: Callable) -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var gem_ok: bool = false
	if gem_res is GDScript:
		var gem_gd: GDScript = gem_res
		var gem_consts: Dictionary = gem_gd.get_script_constant_map()
		var presets_var: Variant = gem_consts.get("PRESET_MODELS")
		var presets: Array = presets_var if presets_var is Array else []
		var def_model: String = str(gem_consts.get("DEFAULT_MODEL", ""))
		var has_fictional: bool = false
		for m_var: Variant in presets:
			var m_id: String = str(m_var)
			if m_id.begins_with("gemini-4-") or m_id == "gemini-helium" or m_id == "gemini-3.8-flash":
				has_fictional = true
		gem_ok = (
			presets.has("gemini-2.5-pro")
			and presets.has("gemini-2.5-flash")
			and not has_fictional
			and str(gem_gd.call(&"migrate_legacy_model", "gemini-4-neon")) == def_model
			and str(gem_gd.call(&"migrate_legacy_model", "gemini-4-carbon")) == def_model
			and str(gem_gd.call(&"migrate_legacy_model", "gemini-2.5-pro")) == "gemini-2.5-pro"
		)
	check_fn.call(gem_ok, "GeminiClient.PRESET_MODELS has valid 2.5 models and migrates gemini-4-*")

	var main_res: Resource = ResourceLoader.load("res://scripts/main.gd")
	var tabs_ok: bool = false
	if main_res is GDScript:
		var main_gd: GDScript = main_res
		var main_consts: Dictionary = main_gd.get_script_constant_map()
		tabs_ok = (
			int(main_consts.get("TAB_HISTORY", -1)) == 8
			and int(main_consts.get("TAB_SETTINGS", -1)) == 9
		)
	check_fn.call(tabs_ok, "MainController.TAB_HISTORY == 8 and TAB_SETTINGS == 9")


## Verifies portable project JSON export/re-import, malformed JSON rejection, and overwrite safety.
static func _test_project_json_and_export_safety(data_store: Node, check_fn: Callable) -> void:
	var created_v: Variant = data_store.call(
		&"create_project", "Portable Slice", 3, 3, 4, "Escape the harbor", "Chapter 1 - Pier"
	)
	var created: Dictionary = created_v if created_v is Dictionary else {}
	var orig_id: String = str(created.get("id", ""))
	if not orig_id.is_empty():
		var bible: Dictionary = created["bible"]
		bible["protagonist"] = "Inspector Volkov"
		var chs: Array = created["chapters"]
		var ch0: Dictionary = chs[0]
		var mat: Dictionary = ch0["matrix"]
		var cells: Dictionary = mat["cells"]
		cells["a0_r0_c0"] = {
			"beat_uid": "b_port_1", "seq_code": "0100", "custom_title": "Fog Horn",
			"beat_ids": [4], "notes": "INT. PIER - NIGHT\nFog rolls in.", "locked": false
		}
		data_store.call(&"save_project", orig_id, created)

	var exp_path: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_portable_roundtrip.json"
	)
	var written_path: String = str(data_store.call(&"export_project_json", orig_id, exp_path))
	check_fn.call(
		written_path == exp_path and FileAccess.file_exists(exp_path),
		"DataStore.export_project_json writes formatted JSON to explicit path"
	)
	var imp_v: Variant = data_store.call(&"import_project_json", exp_path)
	var imp: Dictionary = imp_v if imp_v is Dictionary else {}
	var imp_id: String = str(imp.get("id", ""))
	var imp_bible_v: Variant = imp.get("bible")
	var imp_bible: Dictionary = imp_bible_v if imp_bible_v is Dictionary else {}
	var imp_scr_v: Variant = imp.get("script")
	var imp_scr: Dictionary = imp_scr_v if imp_scr_v is Dictionary else {}
	var imp_bs_v: Variant = imp_scr.get("beat_scripts")
	var imp_bs: Dictionary = imp_bs_v if imp_bs_v is Dictionary else {}
	check_fn.call(
		not imp_id.is_empty() and imp_id != orig_id
		and str(imp.get("title", "")) == "Portable Slice"
		and int(imp.get("schema_version", 0)) == 2
		and str(imp_bible.get("protagonist", "")) == "Inspector Volkov"
		and str(imp_bs.get("ch_1::b_port_1", "")).contains("Fog rolls in."),
		"DataStore.import_project_json round-trips V2 project with fresh ID and preserved data"
	)
	if not orig_id.is_empty():
		data_store.call(&"delete_project", orig_id)
	if not imp_id.is_empty():
		data_store.call(&"delete_project", imp_id)
	if FileAccess.file_exists(exp_path):
		DirAccess.remove_absolute(exp_path)

	var v1_path: String = ProjectSettings.globalize_path("user://exports/__smoke_v1_import.json")
	var v1_file: FileAccess = FileAccess.open(v1_path, FileAccess.WRITE)
	if v1_file != null:
		v1_file.store_string(JSON.stringify({
			"id": "legacy_v1_id", "title": "Legacy V1 Harbor", "premise": "Old schema",
			"matrix": {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}},
			"lore": {"world": "Coastal town", "story_mission": "Find beacon"}
		}))
		v1_file.close()
	var imp_v1_v: Variant = data_store.call(&"import_project_json", v1_path)
	var imp_v1: Dictionary = imp_v1_v if imp_v1_v is Dictionary else {}
	var imp_v1_id: String = str(imp_v1.get("id", ""))
	check_fn.call(
		not imp_v1_id.is_empty() and imp_v1_id != "legacy_v1_id"
		and int(imp_v1.get("schema_version", 0)) == 2
		and str(imp_v1.get("title", "")) == "Legacy V1 Harbor",
		"DataStore.import_project_json normalizes V1 project JSON to V2 with fresh ID"
	)
	if not imp_v1_id.is_empty():
		data_store.call(&"delete_project", imp_v1_id)
	if FileAccess.file_exists(v1_path):
		DirAccess.remove_absolute(v1_path)

	var before_list_v: Variant = data_store.call(&"list_projects")
	var before_count: int = (before_list_v as Array).size() if before_list_v is Array else 0
	var export_sample: Dictionary = ProjectSchemaCls.create_game_project(
		"export_guard_sample", "Export Guard Sample", "Chapter 1"
	)
	var sample_ch0: Dictionary = (export_sample["chapters"] as Array)[0]
	var sample_cells: Dictionary = (sample_ch0["matrix"] as Dictionary)["cells"]
	sample_cells["a0_r0_c0"] = {
		"beat_uid": "b_exp_1", "seq_code": "0100", "custom_title": "Dock Watch",
		"beat_ids": [1], "notes": "INT. DOCK - NIGHT\nRain falls."
	}
	var narrative_export: Dictionary = NarrativeExportModelCls.build(export_sample, "", "en")
	var screenplay_export: Dictionary = ScreenplayModelCls.export_project_json_dict(
		export_sample, "", "en"
	)
	var missing_matrix_proj: Dictionary = {
		"title": "Missing Matrix", "bible": {}, "chapters": [{"id": "ch_1", "title": "Ch 1"}]
	}
	check_fn.call(
		not ProjectSchemaCls.is_valid_project_dict(narrative_export)
		and not ProjectSchemaCls.is_valid_project_dict(screenplay_export)
		and not ProjectSchemaCls.is_valid_project_dict(missing_matrix_proj),
		"ProjectSchema.is_valid_project_dict rejects narrative/screenplay exports and missing matrix"
	)
	var bad_cases: Array[Array] = [
		["__smoke_bad_syntax.json", "{not valid json"],
		["__smoke_bad_obj.json", "{\"foo\": \"bar\"}"],
		["__smoke_bad_arr.json", "[1, 2, 3]"],
		["__smoke_bad_chs.json", "{\"title\": \"Bad\", \"chapters\": \"oops\"}"],
		["__smoke_bad_narrative_export.json", JSON.stringify(narrative_export)],
		["__smoke_bad_screenplay_export.json", JSON.stringify(screenplay_export)],
		["__smoke_bad_missing_matrix.json", JSON.stringify(missing_matrix_proj)]
	]
	var all_rejected: bool = true
	for pair: Array in bad_cases:
		var bp: String = ProjectSettings.globalize_path("user://exports/" + str(pair[0]))
		var bf: FileAccess = FileAccess.open(bp, FileAccess.WRITE)
		if bf != null:
			bf.store_string(str(pair[1]))
			bf.close()
		var bad_res_v: Variant = data_store.call(&"import_project_json", bp)
		var bad_res: Dictionary = bad_res_v if bad_res_v is Dictionary else {}
		if not bad_res.is_empty():
			all_rejected = false
		if FileAccess.file_exists(bp):
			DirAccess.remove_absolute(bp)
	var missing_v: Variant = data_store.call(
		&"import_project_json", ProjectSettings.globalize_path("user://exports/__nonexistent.json")
	)
	if missing_v is Dictionary and not (missing_v as Dictionary).is_empty():
		all_rejected = false
	var after_list_v: Variant = data_store.call(&"list_projects")
	var after_count: int = (after_list_v as Array).size() if after_list_v is Array else 0
	check_fn.call(
		all_rejected and before_count == after_count,
		"DataStore.import_project_json rejects malformed/non-project JSON without side effects"
	)

	var p1: String = str(data_store.call(&"export_text_file", "__smoke_overwrite_guard", "md", "v1"))
	var p2: String = str(data_store.call(&"export_text_file", "__smoke_overwrite_guard", "md", "v2"))
	var p1_txt: String = FileAccess.get_file_as_string(p1) if FileAccess.file_exists(p1) else ""
	var p2_txt: String = FileAccess.get_file_as_string(p2) if FileAccess.file_exists(p2) else ""
	check_fn.call(
		not p1.is_empty() and not p2.is_empty() and p1 != p2
		and p2.ends_with("_2.md") and p1_txt == "v1" and p2_txt == "v2",
		"DataStore.export_text_file appends _2 suffix on stem collision without overwriting"
	)
	var p1_over: String = str(
		data_store.call(&"export_text_file", p1, "md", "v1_explicit", true)
	)
	check_fn.call(
		p1_over == p1 and FileAccess.get_file_as_string(p1) == "v1_explicit",
		"DataStore.export_text_file writes directly to explicit target path when opted in"
	)
	var exp_ext_dir: String = "/tmp/__kgb_smoke_explicit_export"
	var exp_ext_target: String = exp_ext_dir.path_join("nested/explicit_note")
	var exp_ext_out: String = str(
		data_store.call(&"export_text_file", exp_ext_target, "md", "explicit_body", true)
	)
	check_fn.call(
		exp_ext_out == exp_ext_target + ".md"
		and FileAccess.file_exists(exp_ext_out)
		and FileAccess.get_file_as_string(exp_ext_out) == "explicit_body",
		"DataStore.export_text_file creates parent dirs and ensures extension for explicit paths"
	)
	if not exp_ext_out.is_empty() and FileAccess.file_exists(exp_ext_out):
		DirAccess.remove_absolute(exp_ext_out)
	if DirAccess.dir_exists_absolute(exp_ext_dir.path_join("nested")):
		DirAccess.remove_absolute(exp_ext_dir.path_join("nested"))
	if DirAccess.dir_exists_absolute(exp_ext_dir):
		DirAccess.remove_absolute(exp_ext_dir)
	var bad_explicit_res: String = str(
		data_store.call(&"export_text_file", "res://__smoke_forbidden.md", "md", "nope", true)
	)
	var bad_explicit_trav: String = str(
		data_store.call(&"export_text_file", "/tmp/__kgb_bad/../escape.md", "md", "nope", true)
	)
	var bad_explicit_empty: String = str(
		data_store.call(&"export_text_file", "/tmp/__kgb_dir/", "md", "nope", true)
	)
	check_fn.call(
		bad_explicit_res.is_empty()
		and bad_explicit_trav.is_empty()
		and bad_explicit_empty.is_empty(),
		"DataStore.export_text_file rejects res://, '..' segments, and empty basenames in explicit mode"
	)
	check_fn.call(
		bool(data_store.call(&"_is_explicit_path", "C:\\Exports\\test.md"))
		and bool(data_store.call(&"_is_explicit_path", "D:/Exports/test.md"))
		and bool(data_store.call(&"_is_explicit_path", "/tmp/test.md"))
		and bool(data_store.call(&"_is_explicit_path", "user://exports/test.md"))
		and not bool(data_store.call(&"_is_explicit_path", "plain_stem.md")),
		"DataStore._is_explicit_path recognizes Windows, Unix, and user:// paths"
	)
	for tmp_p: String in [p1, p2]:
		if not tmp_p.is_empty() and FileAccess.file_exists(tmp_p):
			DirAccess.remove_absolute(tmp_p)


## Verifies v2.1 scene node invariants for Projects, Ref Board, Beat Studio, and Screenplay tabs.
static func _test_scene_invariants_v21(root: Node, check_fn: Callable) -> void:
	var pr_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pr_res is PackedScene:
		var pr_packed: PackedScene = pr_res
		var pr: Node = pr_packed.instantiate()
		root.add_child(pr)
		var imp_dlg: FileDialog = pr.find_child("ImportProjectDialog", true, false) as FileDialog
		var dup_imp_dlg: Node = pr.find_child("ImportFileDialog", true, false)
		var exp_dlg: FileDialog = pr.find_child("ExportFileDialog", true, false) as FileDialog
		var imp_btn: Button = pr.find_child("ImportProjectBtn", true, false) as Button
		var prev_dlg: ConfirmationDialog = (
			pr.find_child("ImportPreviewDialog", true, false) as ConfirmationDialog
		)
		var prev_text: RichTextLabel = (
			pr.find_child("PreviewText", true, false) as RichTextLabel
		)
		check_fn.call(
			imp_btn != null and imp_dlg != null and dup_imp_dlg == null and exp_dlg != null
			and prev_dlg != null and prev_text != null
			and imp_dlg.use_native_dialog and exp_dlg.use_native_dialog
			and imp_dlg.file_mode == FileDialog.FILE_MODE_OPEN_FILE
			and imp_dlg.ok_button_text == "Import"
			and imp_dlg.access == FileDialog.ACCESS_FILESYSTEM
			and exp_dlg.access == FileDialog.ACCESS_FILESYSTEM,
			"projects_tab.tscn has single native open-file ImportProjectDialog and ExportFileDialog"
		)
		var filter_blob: String = " | ".join(imp_dlg.filters) if imp_dlg != null else ""
		check_fn.call(
			filter_blob.contains("*.kgb.zip") and filter_blob.contains("*.zip")
			and filter_blob.contains("*.fountain") and filter_blob.contains("*.md")
			and filter_blob.contains("*.json"),
			"ImportProjectDialog filters include .kgb.zip, .zip, .fountain, .md, and .json"
		)
		check_fn.call(
			imp_btn != null and imp_btn.pressed.get_connections().size() == 1
			and imp_dlg != null and imp_dlg.file_selected.get_connections().size() == 1
			and prev_dlg != null and prev_dlg.confirmed.get_connections().size() == 1
			and prev_dlg.canceled.get_connections().size() == 1,
			"ProjectsTab connects import button, file dialog, and preview signals once"
		)
		if prev_dlg != null and prev_text != null:
			var tmp_dir: String = ProjectSettings.globalize_path("user://exports")
			DirAccess.make_dir_recursive_absolute(tmp_dir)
			var tmp_fountain: String = tmp_dir.path_join("smoke_import_preview.fountain")
			var ff: FileAccess = FileAccess.open(tmp_fountain, FileAccess.WRITE)
			if ff != null:
				ff.store_string("Title: Harbor Echo\n\n# Chapter 1\n\nINT. DOCK - NIGHT\n\nRain falls.\n")
				ff.close()
			var ds_node: Node = root.get_node_or_null(^"DataStore")
			pr.call(&"_on_import_file_selected", tmp_fountain)
			if ds_node != null:
				ds_node.call(&"wait_for_script_preview_tasks")
			var f_preview_ok: bool = (
				str(pr.get(&"_pending_import_path")) == tmp_fountain
				and prev_text.text.contains("Harbor Echo")
				and prev_text.text.contains("fountain")
				and prev_dlg.visible
			)
			prev_dlg.hide()
			prev_dlg.canceled.emit()
			var cancel_cleared: bool = (
				str(pr.get(&"_pending_import_path")).is_empty()
				and (pr.get(&"_pending_preview_project") as Dictionary).is_empty()
			)
			check_fn.call(
				f_preview_ok and cancel_cleared,
				"ProjectsTab previews .fountain import and clears pending path on cancel"
			)

			var tmp_bundle: String = tmp_dir.path_join("smoke_import_preview.kgb.zip")
			var sample_proj: Dictionary = ProjectSchemaCls.create_game_project(
				"smoke_prev_bundle", "Bundle Preview", "Chapter 1 - Docks", 3, 3, 4, "Premise"
			)
			var exp_res: Dictionary = SmokeBundleChecksCls.ProjectBundleCls.export_bundle(
				sample_proj, tmp_bundle
			)
			pr.call(&"_on_import_file_selected", tmp_bundle)
			var b_preview_ok: bool = (
				bool(exp_res.get("ok", false))
				and str(pr.get(&"_pending_import_path")) == tmp_bundle
				and prev_text.text.contains("Bundle Preview")
				and prev_text.text.contains("kgb.zip")
				and prev_dlg.visible
			)
			prev_dlg.hide()
			pr.call(&"_on_import_file_selected", tmp_dir.path_join("does_not_exist.fountain"))
			if ds_node != null:
				ds_node.call(&"wait_for_script_preview_tasks")
			var fail_closed: bool = (
				str(pr.get(&"_pending_import_path")).is_empty() and not prev_dlg.visible
			)
			check_fn.call(
				b_preview_ok and fail_closed,
				"ProjectsTab previews .kgb.zip bundle and keeps preview closed on error"
			)
			for tmp_path: String in [tmp_fountain, tmp_bundle]:
				if FileAccess.file_exists(tmp_path):
					DirAccess.remove_absolute(tmp_path)
		root.remove_child(pr)
		pr.free()
	else:
		check_fn.call(false, "projects_tab.tscn failed to load")

	var rb_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	if rb_res is PackedScene:
		var rb_packed: PackedScene = rb_res
		var rb: Node = rb_packed.instantiate()
		root.add_child(rb)
		var img_dlg: FileDialog = rb.find_child("ImageFileDialog", true, false) as FileDialog
		var med_dlg: FileDialog = rb.find_child("MediaFileDialog", true, false) as FileDialog
		check_fn.call(
			img_dlg != null and img_dlg.use_native_dialog
			and med_dlg != null and med_dlg.use_native_dialog,
			"ref_board_tab.tscn has use_native_dialog=true on both file dialogs"
		)
		root.remove_child(rb)
		rb.free()
	else:
		check_fn.call(false, "ref_board_tab.tscn failed to load")

	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if bs_res is PackedScene:
		var bs_packed: PackedScene = bs_res
		var bs: Node = bs_packed.instantiate()
		root.add_child(bs)
		check_fn.call(
			bs.find_child("RowsSpin", true, false) == null,
			"beat_studio_tab.tscn has no RowsSpin"
		)
		var story_out: TextEdit = bs.find_child("StoryOutput", true, false) as TextEdit
		check_fn.call(
			story_out != null and story_out.editable,
			"beat_studio_tab.tscn StoryOutput is an editable TextEdit"
		)
		var bb_payload: String = "[color=red][b]test[/b][/color]"
		var parsed_txt: String = ""
		if story_out != null:
			story_out.text = ""
			bs.set(&"_owns_ai_stream", true)
			bs.set(&"_story_text", "")
			bs.call(&"_on_token_received", bb_payload)
			bs.call(&"_flush_pending_ai_tokens")
			bs.set(&"_owns_ai_stream", false)
			parsed_txt = story_out.text
		check_fn.call(
			parsed_txt == bb_payload,
			"StoryOutput preserves literal BBCode brackets via _on_token_received"
		)
		root.remove_child(bs)
		bs.free()
	else:
		check_fn.call(false, "beat_studio_tab.tscn failed to load")

	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_res is PackedScene:
		var sc_packed: PackedScene = sc_res
		var sc: Node = sc_packed.instantiate()
		root.add_child(sc)
		var sc_exp_dlg: FileDialog = sc.find_child("ExportFileDialog", true, false) as FileDialog
		check_fn.call(
			sc.find_child("NotesEdit", true, false) == null
			and sc.find_child("InlineTpCreditEdit", true, false) != null
			and sc.find_child("InlineTpAuthorEdit", true, false) != null
			and sc_exp_dlg != null and sc_exp_dlg.use_native_dialog
			and sc_exp_dlg.access == FileDialog.ACCESS_FILESYSTEM
			and sc_exp_dlg.file_selected.is_connected(Callable(sc, &"_on_export_file_selected"))
			and sc_exp_dlg.canceled.is_connected(Callable(sc, &"_on_export_dialog_canceled")),
			"screenplay_tab.tscn has inline Title & Credits, no NotesEdit, and wired native ExportFileDialog"
		)
		if sc_exp_dlg != null:
			var sc_out_path: String = "/tmp/__kgb_smoke_screenplay_export.fountain"
			if FileAccess.file_exists(sc_out_path):
				DirAccess.remove_absolute(sc_out_path)
			sc.set(&"_pending_export_ext", "fountain")
			sc.set(&"_pending_export_content", "INT. BUNKER - NIGHT\nSignal connected.\n")
			sc_exp_dlg.file_selected.emit(sc_out_path)
			var sc_written: String = (
				FileAccess.get_file_as_string(sc_out_path)
				if FileAccess.file_exists(sc_out_path) else ""
			)
			check_fn.call(
				FileAccess.file_exists(sc_out_path)
				and sc_written == "INT. BUNKER - NIGHT\nSignal connected.\n"
				and str(sc.get(&"_pending_export_ext")).is_empty()
				and str(sc.get(&"_pending_export_content")).is_empty(),
				"ScreenplayTab ExportFileDialog file_selected writes to explicit path and clears buffer"
			)
			if FileAccess.file_exists(sc_out_path):
				DirAccess.remove_absolute(sc_out_path)
			sc.set(&"_pending_export_ext", "md")
			sc.set(&"_pending_export_content", "# Stale export")
			sc_exp_dlg.canceled.emit()
			check_fn.call(
				str(sc.get(&"_pending_export_ext")).is_empty()
				and str(sc.get(&"_pending_export_content")).is_empty(),
				"ScreenplayTab ExportFileDialog canceled clears pending export buffers"
			)
		root.remove_child(sc)
		sc.free()
	else:
		check_fn.call(false, "screenplay_tab.tscn failed to load")


## Verifies DataStore filename sanitization and directory containment against traversal inputs.
static func run_datastore_sanitization_checks(
	data_store: Node,
	check_fn: Callable,
	remove_fn: Callable
) -> void:
	SmokeSecurityChecksCls.run_datastore_sanitization_checks(data_store, check_fn, remove_fn)


## Runs visibility-gated video playback and timeline playhead overlay checks.
static func run_visibility_and_timeline_checks(root: Node, check_fn: Callable) -> void:
	SmokeVideoPerfChecksCls.run_visibility_and_timeline_checks(root, check_fn)


## Runs multi-frame timeline draw-count probe before async Ollama checks.
static func start_timeline_draw_probe(
	root: Node,
	check_fn: Callable,
	on_done: Callable
) -> void:
	SmokeVideoPerfChecksCls.start_timeline_draw_probe(root, check_fn, on_done)


## Delegates hidden AISettingsTab startup hardware probe check.
static func test_ai_settings_hidden_startup(
	root: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	SmokeHwProbeChecksCls.test_ai_settings_hidden_startup(root, ai_backend, check_fn)
	SmokeHwProbeChecksCls.test_non_blocking_hardware_probe_regressions(root, check_fn)


## Delegates visible AISettingsTab async hardware probe start.
static func start_hardware_probe_tab(
	root: Node,
	ai_backend: Node,
	on_ready_cb: Callable
) -> Control:
	return SmokeHwProbeChecksCls.start_hardware_probe_tab(root, ai_backend, on_ready_cb)


## Delegates async hardware probe snapshot verification.
static func verify_hardware_probe_ready(
	root: Node,
	ai_backend: Node,
	tab: Control,
	snapshot: Dictionary,
	main_thread_id: int,
	check_fn: Callable
) -> void:
	SmokeHwProbeChecksCls.verify_hardware_probe_ready(
		root, ai_backend, tab, snapshot, main_thread_id, check_fn
	)


## Delegates hardware probe test tab cleanup.
static func cleanup_hardware_probe_tab(
	ai_backend: Node,
	tab: Control,
	on_ready_cb: Callable
) -> void:
	SmokeHwProbeChecksCls.cleanup_hardware_probe_tab(ai_backend, tab, on_ready_cb)


## Verifies dark_pro_theme.tres defines distinct high-contrast focus styles on all 12 classes.
static func check_theme_focus_styles(check_fn: Callable) -> void:
	var theme_res: Resource = ResourceLoader.load("res://resources/dark_pro_theme.tres")
	check_fn.call(theme_res is Theme, "dark_pro_theme.tres loads as Theme")
	if not (theme_res is Theme):
		return
	var theme: Theme = theme_res
	var ring_col: Color = ThemeBuilderCls.FOCUS_RING

	for cls_name: StringName in [
		&"Button", &"OptionButton", &"MenuButton",
		&"LineEdit", &"TextEdit", &"RichTextLabel"
	]:
		var has_f: bool = theme.has_stylebox(&"focus", cls_name)
		var f_box: StyleBox = theme.get_stylebox(&"focus", cls_name) if has_f else null
		var n_box: StyleBox = theme.get_stylebox(&"normal", cls_name)
		check_fn.call(
			has_f and f_box != n_box and _is_focus_ring_box(f_box, ring_col),
			"Theme %s has distinct high-contrast focus StyleBox" % String(cls_name)
		)

	for check_cls: StringName in [&"CheckBox", &"CheckButton"]:
		var has_cf: bool = theme.has_stylebox(&"focus", check_cls)
		var cf_box: StyleBox = theme.get_stylebox(&"focus", check_cls) if has_cf else null
		check_fn.call(
			has_cf and _is_focus_ring_box(cf_box, ring_col),
			"Theme %s has high-contrast focus StyleBox" % String(check_cls)
		)

	for list_cls: StringName in [&"ItemList", &"Tree"]:
		var has_lf: bool = theme.has_stylebox(&"focus", list_cls)
		var lf_box: StyleBox = theme.get_stylebox(&"focus", list_cls) if has_lf else null
		var lp_box: StyleBox = theme.get_stylebox(&"panel", list_cls)
		var sel_box: StyleBox = theme.get_stylebox(&"selected", list_cls)
		var sel_f_box: StyleBox = theme.get_stylebox(&"selected_focus", list_cls)
		check_fn.call(
			has_lf and lf_box != lp_box and _is_focus_ring_box(lf_box, ring_col),
			"Theme %s has distinct high-contrast focus StyleBox" % String(list_cls)
		)
		check_fn.call(
			theme.has_stylebox(&"selected_focus", list_cls) and sel_f_box != sel_box,
			"Theme %s selected_focus differs from selected" % String(list_cls)
		)

	for tab_cls: StringName in [&"TabBar", &"TabContainer"]:
		var has_tf: bool = theme.has_stylebox(&"tab_focus", tab_cls)
		var tf_box: StyleBox = theme.get_stylebox(&"tab_focus", tab_cls) if has_tf else null
		var ts_box: StyleBox = theme.get_stylebox(&"tab_selected", tab_cls)
		var tu_box: StyleBox = theme.get_stylebox(&"tab_unselected", tab_cls)
		check_fn.call(
			has_tf and tf_box != ts_box and tf_box != tu_box
			and _is_focus_ring_box(tf_box, ring_col),
			"Theme %s has distinct high-contrast tab_focus StyleBox" % String(tab_cls)
		)

	var ga_box: StyleBox = theme.get_stylebox(&"grabber_area", &"HSlider")
	var gah_box: StyleBox = theme.get_stylebox(&"grabber_area_highlight", &"HSlider")
	check_fn.call(
		theme.has_stylebox(&"grabber_area_highlight", &"HSlider") and gah_box != ga_box,
		"Theme HSlider grabber_area_highlight differs from grabber_area"
	)
	var g_icon: Texture2D = theme.get_icon(&"grabber", &"HSlider")
	var gh_icon: Texture2D = theme.get_icon(&"grabber_highlight", &"HSlider")
	check_fn.call(
		theme.has_icon(&"grabber_highlight", &"HSlider")
		and gh_icon != null and gh_icon != g_icon,
		"Theme HSlider grabber_highlight icon differs from grabber"
	)


## Returns true if `sb` is a transparent-center 2px StyleBoxFlat matching `ring_col`.
static func _is_focus_ring_box(sb: StyleBox, ring_col: Color) -> bool:
	if not (sb is StyleBoxFlat):
		return false
	var flat: StyleBoxFlat = sb
	return (
		not flat.draw_center
		and flat.border_width_left >= 2
		and flat.border_width_top >= 2
		and flat.border_width_right >= 2
		and flat.border_width_bottom >= 2
		and flat.border_color.is_equal_approx(ring_col)
	)
