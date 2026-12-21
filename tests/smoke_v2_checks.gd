## Phase 3 V2 verification helpers preloaded from `tests/smoke_test.gd`.
extends RefCounted

## Project schema v2 helper preload.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Screenplay model helper preload.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Persistent history manager preload.
const HistoryManagerCls = preload("res://scripts/data/history_manager.gd")

## Beat matrix operations helper preload.
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Propp formula parser preload.
const ProppFormulaParserCls = preload("res://scripts/ui/propp_formula_parser.gd")

## Video clip player preload for media path resolution checks.
const VideoClipPlayerCls = preload("res://scripts/ui/video_clip_player.gd")

## SafeLauncher unit tests preload.
const SafeLauncherTestsCls = preload("res://tests/test_safe_launcher.gd")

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
	_test_history_manager(check_fn)
	_test_five_provider_settings_roundtrip(data_store, check_fn)
	_test_all_scenes_instantiate(root, ai_backend, check_fn)
	_test_auto_export_rule(check_fn)
	_test_beat_matrix_ops_v21(check_fn)
	_test_notes_script_unify_v21(check_fn)
	_test_propp_v21(data_store, check_fn)
	_test_all_breakdowns_v21(data_store, check_fn)
	_test_video_filename_validation(data_store, check_fn)
	_test_gemini_and_tabs_v21(check_fn)
	_test_scene_invariants_v21(root, check_fn)
	_test_openai_url_and_redirects(ai_backend, check_fn)
	SafeLauncherTestsCls.run_checks(root, check_fn)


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
		["a0_r0_c0", "0100"], ["a0_r0_c1", "0110"],
		["a2_r7_c1", "0120"], ["a2_r7_c2", "0130"]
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
	var bs: Dictionary = scr["beat_scripts"]
	bs["ch_1::b_1"] = sample_fountain
	var f_out: String = ScreenplayModelCls.export_project_fountain(proj, "", "en")
	var m_out: String = ScreenplayModelCls.export_project_markdown(proj, "", "en")
	var h_out: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	check_fn.call(
		f_out.contains("Title: Docks Game") and f_out.contains("SEQ. 0110 — First"),
		"export_project_fountain writes title page and SEQ heading"
	)
	check_fn.call(
		m_out.contains("# Docks Game") and m_out.contains("```fountain"),
		"export_project_markdown writes header and fountain block"
	)
	check_fn.call(
		h_out.contains("Courier New") and h_out.contains("seq-heading"),
		"export_project_printable_html writes Courier New printable HTML"
	)


## Verifies HistoryManager push, undo, redo, jump_to, cap-at-50, persistence, and cleanup.
static func _test_history_manager(check_fn: Callable) -> void:
	var hm: HistoryManagerCls = HistoryManagerCls.new()
	hm.delete_for_project(TEMP_HIST_ID)
	hm.load_for_project(TEMP_HIST_ID, {"step": 0})
	check_fn.call(hm.get_entries_meta().size() == 1, "HistoryManager seeds Initial State")
	for i: int in range(1, 60):
		hm.push_snapshot("Step %d" % i, {"step": i})
	var meta_capped: Array[Dictionary] = hm.get_entries_meta()
	check_fn.call(meta_capped.size() == 50, "HistoryManager caps entries at 50")
	var u_snap: Dictionary = hm.undo()
	check_fn.call(int(u_snap.get("step", -1)) == 58 and hm.can_redo(), "HistoryManager undo OK")
	var r_snap: Dictionary = hm.redo()
	check_fn.call(int(r_snap.get("step", -1)) == 59 and not hm.can_redo(), "HistoryManager redo OK")
	var j_snap: Dictionary = hm.jump_to(0)
	check_fn.call(int(j_snap.get("step", -1)) == 10, "HistoryManager jump_to(0) hits capped step 10")
	var hm2: HistoryManagerCls = HistoryManagerCls.new()
	hm2.load_for_project(TEMP_HIST_ID, {})
	check_fn.call(
		hm2.get_entries_meta().size() == 50 and hm2.get_current_index() == 0,
		"HistoryManager persists entries and current_index across reload"
	)
	hm2.delete_for_project(TEMP_HIST_ID)
	var hist_path: String = "user://history/%s.history.json" % TEMP_HIST_ID
	check_fn.call(not FileAccess.file_exists(hist_path), "HistoryManager delete_for_project cleans up")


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


## Verifies lossless idempotent notes/beat_scripts unification and Markdown de-duplication.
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
		and str(c2.get("notes", "")) == "Script only body."
		and str(c3.get("notes", "")).contains("Alpha note.")
		and str(c3.get("notes", "")).contains("Beta script.")
		and str(c1.get("notes", "")) == str(n1_bs.get("ch_1::u1", "")),
		"ProjectSchema.normalize_project unifies notes & beat_scripts losslessly"
	)
	check_fn.call(
		str(n1_bs.get("ch_1::u3", "")) == str(n2_bs.get("ch_1::u3", "")),
		"ProjectSchema.normalize_project notes/script unification is idempotent"
	)
	var md_out: String = ScreenplayModelCls.export_project_markdown(n1, "", "en")
	var note_hits: int = md_out.count("Note only body.")
	check_fn.call(
		note_hits == 1 and not md_out.contains("> INT. HALL - DAY"),
		"ScreenplayModel Markdown export avoids duplicate > notes quote (hits=%d)" % note_hits
	)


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


## Verifies bare video filename validation and traversal blocking in VideoClipPlayer.
static func _test_video_filename_validation(data_store: Node, check_fn: Callable) -> void:
	var invalid_names: Array[String] = [
		"", "../settings.cfg", "sub/video.mp4", "..\\secret.txt",
		"..\\video.mp4", "../video.mp4", "C:video.mp4",
		"%2e%2e%2fvideo.mp4", "video.mp4.", ".mp4", "notes.txt"
	]
	for bad_name: String in invalid_names:
		var is_valid: bool = bool(data_store.call(&"is_valid_video_filename", bad_name))
		var sanitized: String = str(data_store.call(&"sanitize_video_filename", bad_name))
		check_fn.call(
			not is_valid and sanitized.is_empty(),
			"Invalid video filename rejected: '%s'" % bad_name
		)
	var valid_names: Array[String] = [
		"hl2_ep1_full.mp4", "black_mesa_full.mp4", "clip.WEBM", "clip.ogv", "clip.mkv"
	]
	for good_name: String in valid_names:
		var is_valid: bool = bool(data_store.call(&"is_valid_video_filename", good_name))
		var sanitized: String = str(data_store.call(&"sanitize_video_filename", good_name))
		check_fn.call(
			is_valid and sanitized == good_name,
			"Valid bare video filename accepted: '%s'" % good_name
		)
	var vcp: Node = VideoClipPlayerCls.new()
	check_fn.call(
		str(vcp.call(&"_resolve_media_path", "user://videos/../settings.cfg")).is_empty(),
		"VideoClipPlayer._resolve_media_path blocks user:// '..' traversal"
	)
	check_fn.call(
		str(vcp.call(&"_resolve_media_path", "user://videos/..\\settings.cfg")).is_empty(),
		"VideoClipPlayer._resolve_media_path blocks user:// backslash traversal"
	)
	check_fn.call(
		str(vcp.call(&"_resolve_media_path", "res://data/../project.godot")).is_empty(),
		"VideoClipPlayer._resolve_media_path blocks res:// '..' traversal"
	)
	var ok_resolved: String = str(
		vcp.call(&"_resolve_media_path", "user://videos/hl2_ep1_full.mp4")
	)
	check_fn.call(
		ok_resolved.ends_with("videos/hl2_ep1_full.mp4"),
		"VideoClipPlayer._resolve_media_path resolves valid user://videos/ path"
	)
	vcp.free()


## Verifies Gemini 4 preset model list and MainController History/Settings tab indices.
static func _test_gemini_and_tabs_v21(check_fn: Callable) -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var gem_ok: bool = false
	if gem_res is GDScript:
		var gem_gd: GDScript = gem_res
		var gem_consts: Dictionary = gem_gd.get_script_constant_map()
		var presets_var: Variant = gem_consts.get("PRESET_MODELS")
		var presets: Array = presets_var if presets_var is Array else []
		var has_old: bool = false
		for m_var: Variant in presets:
			if str(m_var).begins_with("gemini-2.5-"):
				has_old = true
		gem_ok = presets.has("gemini-4-carbon") and presets.has("gemini-4-neon") and not has_old
	check_fn.call(gem_ok, "GeminiClient.PRESET_MODELS has carbon/neon and no gemini-2.5-*")

	var main_res: Resource = ResourceLoader.load("res://scripts/main.gd")
	var tabs_ok: bool = false
	if main_res is GDScript:
		var main_gd: GDScript = main_res
		var main_consts: Dictionary = main_gd.get_script_constant_map()
		tabs_ok = (
			int(main_consts.get("TAB_HISTORY", -1)) == 7
			and int(main_consts.get("TAB_SETTINGS", -1)) == 8
		)
	check_fn.call(tabs_ok, "MainController.TAB_HISTORY == 7 and TAB_SETTINGS == 8")


## Verifies v2.1 scene node invariants for Ref Board, Beat Studio, and Screenplay tabs.
static func _test_scene_invariants_v21(root: Node, check_fn: Callable) -> void:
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
		var story_out: RichTextLabel = bs.find_child("StoryOutput", true, false) as RichTextLabel
		check_fn.call(
			story_out != null and not story_out.bbcode_enabled,
			"beat_studio_tab.tscn StoryOutput has bbcode_enabled=false"
		)
		var bb_payload: String = "[color=red][b]test[/b][/color]"
		var parsed_txt: String = ""
		if story_out != null:
			story_out.clear()
			bs.call(&"_on_token_received", bb_payload)
			parsed_txt = story_out.get_parsed_text()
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
		check_fn.call(
			sc.find_child("NotesEdit", true, false) == null
			and sc.find_child("CreditEdit", true, false) != null
			and sc.find_child("AuthorEdit", true, false) != null,
			"screenplay_tab.tscn has no NotesEdit and has CreditEdit/AuthorEdit"
		)
		root.remove_child(sc)
		sc.free()
	else:
		check_fn.call(false, "screenplay_tab.tscn failed to load")


## Verifies OpenAIClient._parse_base_url HTTPS/loopback rules and disabled HTTP redirects.
static func _test_openai_url_and_redirects(ai_backend: Node, check_fn: Callable) -> void:
	var openai_var: Variant = ai_backend.get(&"openai")
	var openai_node: Node = openai_var if openai_var is Node else null
	check_fn.call(openai_node != null, "AIBackend.openai node present")
	if openai_node == null:
		return

	var https_v: Variant = openai_node.call(&"_parse_base_url", "https://example.invalid/v1")
	var https_d: Dictionary = https_v if https_v is Dictionary else {}
	check_fn.call(
		bool(https_d.get("use_tls", false))
		and str(https_d.get("host", "")) == "example.invalid"
		and int(https_d.get("port", 0)) == 443
		and str(https_d.get("base_path", "")) == "/v1"
		and str(https_d.get("normalized_url", "")) == "https://example.invalid/v1",
		"_parse_base_url accepts https://example.invalid/v1"
	)

	var lh_v: Variant = openai_node.call(&"_parse_base_url", "http://localhost:1234/v1")
	var lh_d: Dictionary = lh_v if lh_v is Dictionary else {}
	check_fn.call(
		not bool(lh_d.get("use_tls", true))
		and str(lh_d.get("host", "")) == "localhost"
		and int(lh_d.get("port", 0)) == 1234
		and str(lh_d.get("base_path", "")) == "/v1",
		"_parse_base_url accepts http://localhost:1234/v1"
	)

	var v4_v: Variant = openai_node.call(&"_parse_base_url", "http://127.0.0.1:8000/v1")
	var v4_d: Dictionary = v4_v if v4_v is Dictionary else {}
	check_fn.call(
		not bool(v4_d.get("use_tls", true))
		and str(v4_d.get("host", "")) == "127.0.0.1"
		and int(v4_d.get("port", 0)) == 8000
		and str(v4_d.get("base_path", "")) == "/v1",
		"_parse_base_url accepts http://127.0.0.1:8000/v1"
	)

	var v6_v: Variant = openai_node.call(&"_parse_base_url", "http://[::1]:8080/v1")
	var v6_d: Dictionary = v6_v if v6_v is Dictionary else {}
	check_fn.call(
		not bool(v6_d.get("use_tls", true))
		and str(v6_d.get("host", "")) == "::1"
		and int(v6_d.get("port", 0)) == 8080
		and str(v6_d.get("base_path", "")) == "/v1"
		and str(v6_d.get("normalized_url", "")) == "http://[::1]:8080/v1",
		"_parse_base_url accepts http://[::1]:8080/v1"
	)

	var v6_def_v: Variant = openai_node.call(&"_parse_base_url", "http://[::1]/v1")
	var v6_def_d: Dictionary = v6_def_v if v6_def_v is Dictionary else {}
	check_fn.call(
		not bool(v6_def_d.get("use_tls", true))
		and str(v6_def_d.get("host", "")) == "::1"
		and int(v6_def_d.get("port", 0)) == 80
		and str(v6_def_d.get("normalized_url", "")) == "http://[::1]/v1",
		"_parse_base_url accepts http://[::1]/v1"
	)

	var bad_http_v: Variant = openai_node.call(&"_parse_base_url", "http://example.invalid/v1")
	var bad_http_d: Dictionary = bad_http_v if bad_http_v is Dictionary else {}
	check_fn.call(
		str(bad_http_d.get("host", "")).is_empty()
		and not str(bad_http_d.get("error", "")).is_empty(),
		"_parse_base_url rejects remote http://example.invalid/v1"
	)

	var bad_ftp_v: Variant = openai_node.call(&"_parse_base_url", "ftp://example.invalid/v1")
	var bad_ftp_d: Dictionary = bad_ftp_v if bad_ftp_v is Dictionary else {}
	check_fn.call(
		str(bad_ftp_d.get("host", "")).is_empty()
		and not str(bad_ftp_d.get("error", "")).is_empty(),
		"_parse_base_url rejects unsupported ftp://example.invalid/v1"
	)

	var bare_v: Variant = openai_node.call(&"_parse_base_url", "example.invalid/v1")
	var bare_d: Dictionary = bare_v if bare_v is Dictionary else {}
	check_fn.call(
		str(bare_d.get("host", "")).is_empty()
		and not str(bare_d.get("error", "")).is_empty(),
		"_parse_base_url rejects schemeless example.invalid/v1"
	)

	var oai_http: HTTPRequest = openai_node.get(&"_test_http") as HTTPRequest
	check_fn.call(
		oai_http != null and oai_http.max_redirects == 0,
		"OpenAIClient._test_http.max_redirects == 0"
	)

	var claude_node: Node = ai_backend.get(&"claude") as Node
	var claude_http: HTTPRequest = (
		claude_node.get(&"_test_http") as HTTPRequest if claude_node != null else null
	)
	check_fn.call(
		claude_http != null and claude_http.max_redirects == 0,
		"ClaudeClient._test_http.max_redirects == 0"
	)

	var gemini_node: Node = ai_backend.get(&"gemini") as Node
	var gem_fb: HTTPRequest = (
		gemini_node.get(&"_fallback_http") as HTTPRequest if gemini_node != null else null
	)
	var gem_test: HTTPRequest = (
		gemini_node.get(&"_test_http") as HTTPRequest if gemini_node != null else null
	)
	var gem_models: HTTPRequest = (
		gemini_node.get(&"_models_http") as HTTPRequest if gemini_node != null else null
	)
	check_fn.call(
		gem_fb != null and gem_fb.max_redirects == 0
		and gem_test != null and gem_test.max_redirects == 0
		and gem_models != null and gem_models.max_redirects == 0,
		"GeminiClient HTTPRequest nodes all have max_redirects == 0"
	)


## Verifies DataStore filename sanitization and directory containment against traversal inputs.
static func run_datastore_sanitization_checks(
	data_store: Node,
	check_fn: Callable,
	remove_fn: Callable
) -> void:
	var md_dir: String = str(data_store.get(&"md_export_dir")).strip_edges()
	var res_dir: String = ProjectSettings.globalize_path(md_dir).simplify_path().trim_suffix("/")
	var probe_abs: String = "/tmp/probe.txt"
	var probe_existed: bool = FileAccess.file_exists(probe_abs)
	var p1: String = str(data_store.call(&"export_text_file", probe_abs, "fountain", "test"))
	var g1: String = ProjectSettings.globalize_path(p1).simplify_path()
	check_fn.call(
		not p1.is_empty() and g1.get_base_dir().trim_suffix("/") == res_dir
		and p1.ends_with(".fountain") and FileAccess.file_exists(p1)
		and (probe_existed or not FileAccess.file_exists(probe_abs)),
		"export_text_file confines leading '/' input inside md_export_dir with .fountain"
	)
	remove_fn.call(p1)

	var cfg_before: String = FileAccess.get_file_as_string("user://settings.cfg")
	var p2: String = str(data_store.call(&"export_text_file", "user://settings.cfg", "md", "test"))
	var g2: String = ProjectSettings.globalize_path(p2).simplify_path()
	var cfg_after: String = FileAccess.get_file_as_string("user://settings.cfg")
	check_fn.call(
		not p2.is_empty() and g2.get_base_dir().trim_suffix("/") == res_dir
		and p2.ends_with(".md") and FileAccess.file_exists(p2) and cfg_before == cfg_after,
		"export_text_file confines 'user://' input inside md_export_dir without touching settings"
	)
	remove_fn.call(p2)

	var probe_md: String = "/tmp/probe"
	var probe_md_existed: bool = FileAccess.file_exists(probe_md)
	var p3: String = str(data_store.call(&"export_markdown", probe_md, "test"))
	var g3: String = ProjectSettings.globalize_path(p3).simplify_path()
	check_fn.call(
		not p3.is_empty() and g3.get_base_dir().trim_suffix("/") == res_dir
		and p3.ends_with(".md") and FileAccess.file_exists(p3)
		and (probe_md_existed or not FileAccess.file_exists(probe_md)),
		"export_markdown confines leading '/' input inside md_export_dir with .md"
	)
	remove_fn.call(p3)

	var p4: String = str(data_store.call(&"export_text_file", "../../outside", "md", "test"))
	var g4: String = ProjectSettings.globalize_path(p4).simplify_path()
	check_fn.call(
		not p4.is_empty() and g4.get_base_dir().trim_suffix("/") == res_dir
		and not g4.get_file().contains("..") and FileAccess.file_exists(p4),
		"export_text_file neutralizes '..' traversal inside md_export_dir"
	)
	remove_fn.call(p4)

	for dot_name: String in [".", "..", ".\n."]:
		var pd: String = str(data_store.call(&"export_markdown", dot_name, "dot_test"))
		var gd: String = ProjectSettings.globalize_path(pd).simplify_path()
		check_fn.call(
			not pd.is_empty() and gd.get_base_dir().trim_suffix("/") == res_dir
			and gd.get_file().begins_with("export_") and pd.ends_with(".md")
			and FileAccess.file_exists(pd),
			"export_markdown replaces dot-only/control stem with safe export_*.md"
		)
		remove_fn.call(pd)

	var ploc: String = str(data_store.call(&"export_markdown", "Проект 1\t\nТест", "loc_test"))
	var gloc: String = ProjectSettings.globalize_path(ploc).simplify_path()
	check_fn.call(
		not ploc.is_empty() and gloc.get_base_dir().trim_suffix("/") == res_dir
		and gloc.get_file() == "Проект 1Тест.md" and FileAccess.file_exists(ploc),
		"export_markdown preserves spaces and non-ASCII while stripping control chars"
	)
	remove_fn.call(ploc)

	var leak_user: String = "user://exports/__smoke_leak_probe.json"
	var leak_abs: String = ProjectSettings.globalize_path(leak_user)
	var lf: FileAccess = FileAccess.open(leak_user, FileAccess.WRITE)
	if lf != null:
		lf.store_string("{\"title\":\"leaked\",\"context\":\"leaked\"}")
		lf.close()
	for bad_id: String in [
		"/etc/passwd", "user://settings.cfg", "../settings", ".", "..", leak_user, leak_abs
	]:
		var lp_var: Variant = data_store.call(&"load_project", bad_id)
		var lp: Dictionary = lp_var if lp_var is Dictionary else {}
		check_fn.call(lp.is_empty(), "load_project rejects traversal/dot-only id: %s" % bad_id)
		var ls_var: Variant = data_store.call(&"load_session", bad_id)
		var ls: Dictionary = ls_var if ls_var is Dictionary else {}
		check_fn.call(ls.is_empty(), "load_session rejects traversal/dot-only name: %s" % bad_id)
	remove_fn.call(leak_user)
