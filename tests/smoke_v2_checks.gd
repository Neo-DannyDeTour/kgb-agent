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
	_test_gemini_and_tabs_v21(check_fn)
	_test_scene_invariants_v21(root, check_fn)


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


## Round-trips all 5 AI providers' settings and restores every original field cleanly.
static func _test_five_provider_settings_roundtrip(data_store: Node, check_fn: Callable) -> void:
	var backup: Dictionary = {}
	for prop: String in PROVIDER_PROPS:
		backup[prop] = str(data_store.get(StringName(prop)))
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
	for prop: String in PROVIDER_PROPS:
		data_store.set(StringName(prop), str(backup[prop]))
	data_store.call(&"save_settings")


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


## Minimal VideoStreamPlayback stub for deterministic headless playback tests without MP4 files.
class _StubPlayback extends VideoStreamPlayback:
	var _playing: bool = false
	var _paused: bool = false
	var _pos: float = 0.0
	var _tex: ImageTexture = null

	func _play() -> void:
		_playing = true

	func _stop() -> void:
		_playing = false
		_pos = 0.0

	func _is_playing() -> bool:
		return _playing

	func _set_paused(p: bool) -> void:
		_paused = p

	func _is_paused() -> bool:
		return _paused

	func _get_length() -> float:
		return 60.0

	func _get_playback_position() -> float:
		return _pos

	func _seek(time: float) -> void:
		_pos = time

	func _update(delta: float) -> void:
		if _playing and not _paused:
			_pos += delta

	func _get_texture() -> Texture2D:
		if _tex == null:
			var img: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
			_tex = ImageTexture.create_from_image(img)
		return _tex

	func _get_channels() -> int:
		return 0

	func _get_mix_rate() -> int:
		return 44100


## Minimal VideoStream stub instantiating `_StubPlayback`.
class _StubStream extends VideoStream:
	func _instantiate_playback() -> VideoStreamPlayback:
		return _StubPlayback.new()


## Verifies MainController idle startup, VideoClipPlayer visibility gating, and duration cache.
static func run_visibility_and_timeline_checks(root: Node, check_fn: Callable) -> void:
	_test_main_visibility_gating(root, check_fn)
	_test_timeline_overlay_and_cache(root, check_fn)


## Verifies startup idle players, tab/sub-view auto-pause/resume, and manual pause preservation.
static func _test_main_visibility_gating(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for visibility gating test")
		return
	var main_packed: PackedScene = main_res
	var main_ctrl: Control = main_packed.instantiate() as Control
	root.add_child(main_ctrl)
	var tab_c: TabContainer = (
		main_ctrl.get_node("RootVBox/ContentMargin/TabContainer") as TabContainer
	)
	var lib_tab: Control = tab_c.get_child(4) as Control
	var cat_player: Control = lib_tab.get_node(
		"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/VideoClipPlayer"
	) as Control
	var tl_player: Control = lib_tab.get_node(
		"MainVBox/SubViewTabs/TimelineView/MainSplit/LeftVideoPane/VideoClipPlayer"
	) as Control
	var cat_vsp: VideoStreamPlayer = cat_player.get_node(
		"MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer"
	) as VideoStreamPlayer
	var tl_vsp: VideoStreamPlayer = tl_player.get_node(
		"MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer"
	) as VideoStreamPlayer

	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing()
		and cat_vsp.stream == null and bool(lib_tab.get(&"_pending_clip_load")),
		"Startup on TAB_PROJECTS keeps Catalog VideoClipPlayer idle with deferred Beat 1 load"
	)
	check_fn.call(
		not bool(tl_player.call(&"is_playing")) and not tl_player.is_processing()
		and tl_vsp.stream == null,
		"Startup on TAB_PROJECTS keeps Timeline VideoClipPlayer idle with no stream"
	)

	# Hidden play() defers autoplay without starting _process().
	cat_vsp.stream = _StubStream.new()
	cat_player.call(&"play")
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing()
		and bool(cat_player.get(&"_pending_autoplay")),
		"Hidden VideoClipPlayer.play() defers playback and disables _process()"
	)

	# Forcing _process() while hidden pauses and disables processing.
	cat_player.set_process(true)
	cat_player.call(&"_process", 0.016)
	check_fn.call(
		not cat_player.is_processing(),
		"Hidden VideoClipPlayer._process() immediately disables processing"
	)

	# Switching to TAB_55_BEATS flushes deferred Beat 1 load and triggers visibility.
	main_ctrl.call(&"select_tab", 4)
	check_fn.call(
		not bool(lib_tab.get(&"_pending_clip_load")),
		"Opening TAB_55_BEATS flushes deferred Beat 1 clip load"
	)

	# Attach stub stream while visible and verify play -> hide sub-view -> show sub-view.
	cat_vsp.stream = _StubStream.new()
	cat_player.call(&"play")
	check_fn.call(
		bool(cat_player.call(&"is_playing")) and cat_player.is_processing(),
		"Visible VideoClipPlayer.play() starts playback and _process()"
	)
	lib_tab.call(&"_switch_sub_view", 1)
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing()
		and bool(cat_player.get(&"_paused_by_visibility")),
		"Switching to Timeline sub-view pauses Catalog player on same frame"
	)
	lib_tab.call(&"_switch_sub_view", 0)
	check_fn.call(
		bool(cat_player.call(&"is_playing")) and cat_player.is_processing(),
		"Returning to Catalog sub-view auto-resumes visibility-paused player"
	)

	# Switching away from TAB_55_BEATS pauses and returning resumes.
	main_ctrl.call(&"select_tab", 0)
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing(),
		"Switching from TAB_55_BEATS to TAB_PROJECTS pauses player on same frame"
	)
	main_ctrl.call(&"select_tab", 4)
	check_fn.call(
		bool(cat_player.call(&"is_playing")) and cat_player.is_processing(),
		"Returning to TAB_55_BEATS auto-resumes visibility-paused player"
	)

	# Manual pause via Play/Pause button is preserved across hide -> show.
	cat_player.call(&"_on_play_pause_pressed")
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing(),
		"Manual pause via _on_play_pause_pressed() stops playback and _process()"
	)
	main_ctrl.call(&"select_tab", 0)
	main_ctrl.call(&"select_tab", 4)
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing(),
		"Returning to manually paused VideoClipPlayer keeps it paused"
	)

	root.remove_child(main_ctrl)
	main_ctrl.free()


## Verifies PlayheadOverlay setup, duration caching/invalidation, and pixel-step gating.
static func _test_timeline_overlay_and_cache(root: Node, check_fn: Callable) -> void:
	var ed_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if not (ed_res is PackedScene):
		check_fn.call(false, "beat_timeline_editor.tscn failed to load")
		return
	var ed_packed: PackedScene = ed_res
	var ed: Control = ed_packed.instantiate() as Control
	root.add_child(ed)
	ed.call(&"_load_breakdown_by_id", "hl2")
	var canvas: Control = ed.get_node(
		"MainSplit/LeftVideoPane/TimelinePanel/TimelineCanvas"
	) as Control
	var overlay: Control = canvas.get_node_or_null("PlayheadOverlay") as Control
	check_fn.call(
		overlay != null and overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"BeatTimelineEditor has PlayheadOverlay with MOUSE_FILTER_IGNORE"
	)

	var dur_1: float = float(ed.call(&"_get_timeline_duration_sec"))
	var cached_1: float = float(ed.get(&"_cached_duration_sec"))
	check_fn.call(
		dur_1 > 60.0 and is_equal_approx(dur_1, cached_1),
		"BeatTimelineEditor caches _cached_duration_sec for hl2 (%.1fs)" % dur_1
	)
	ed.call(&"_on_end_sec_changed", dur_1 + 500.0)
	check_fn.call(
		float(ed.get(&"_cached_duration_sec")) < 0.0,
		"BeatTimelineEditor invalidates _cached_duration_sec on end_sec edit"
	)
	var dur_2: float = float(ed.call(&"_get_timeline_duration_sec"))
	check_fn.call(
		dur_2 >= dur_1 + 499.0,
		"BeatTimelineEditor recomputes duration after cache invalidation"
	)

	# Hidden early return in _on_video_position_changed().
	ed.visible = false
	ed.set(&"_last_playhead_px", -1)
	ed.call(&"_on_video_position_changed", 120.0)
	check_fn.call(
		int(ed.get(&"_last_playhead_px")) == -1,
		"Hidden BeatTimelineEditor._on_video_position_changed() returns early"
	)

	root.remove_child(ed)
	ed.free()


## Creates a 3-frame probe verifying zero marker-canvas redraws on hl2_breakdown.json playback.
static func start_timeline_draw_probe(
	root: Node,
	check_fn: Callable,
	on_done: Callable
) -> void:
	var ed_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if not (ed_res is PackedScene):
		check_fn.call(false, "Timeline draw probe could not load beat_timeline_editor.tscn")
		on_done.call()
		return
	var ed_packed: PackedScene = ed_res
	var ed: Control = ed_packed.instantiate() as Control
	root.add_child(ed)
	ed.call(&"_load_breakdown_by_id", "hl2")
	var canvas: Control = ed.get_node(
		"MainSplit/LeftVideoPane/TimelinePanel/TimelineCanvas"
	) as Control
	var overlay: Control = canvas.get_node("PlayheadOverlay") as Control
	var state: Dictionary = {
		"frame": 0, "canvas_draws": 0, "overlay_draws": 0, "pixel_steps": 0
	}
	var probe: Node = Node.new()
	probe.set_script(_make_probe_script())
	probe.set(&"editor", ed)
	probe.set(&"canvas", canvas)
	probe.set(&"overlay", overlay)
	probe.set(&"state", state)
	probe.set(&"check_fn", check_fn)
	probe.set(&"on_done", on_done)
	root.add_child(probe)


## Builds a tiny Node script that steps 3 frames to measure real CanvasItem.draw callbacks.
static func _make_probe_script() -> GDScript:
	var scr: GDScript = GDScript.new()
	scr.source_code = (
		"extends Node\n"
		+ "var editor: Control\n"
		+ "var canvas: Control\n"
		+ "var overlay: Control\n"
		+ "var state: Dictionary\n"
		+ "var check_fn: Callable\n"
		+ "var on_done: Callable\n"
		+ "func _process(_delta: float) -> void:\n"
		+ "\tvar f: int = int(state['frame']) + 1\n"
		+ "\tstate['frame'] = f\n"
		+ "\tif f == 2:\n"
		+ "\t\tcanvas.draw.connect(func() -> void: state['canvas_draws'] += 1)\n"
		+ "\t\toverlay.draw.connect(func() -> void: state['overlay_draws'] += 1)\n"
		+ "\t\tvar dur: float = float(editor.call(&'_get_timeline_duration_sec'))\n"
		+ "\t\tvar prev_px: int = int(editor.get(&'_last_playhead_px'))\n"
		+ "\t\tfor i: int in range(300):\n"
		+ "\t\t\teditor.call(&'_on_video_position_changed', float(i) * (dur * 0.05 / 300.0))\n"
		+ "\t\t\tvar cur_px: int = int(editor.get(&'_last_playhead_px'))\n"
		+ "\t\t\tif cur_px != prev_px:\n"
		+ "\t\t\t\tstate['pixel_steps'] += 1\n"
		+ "\t\t\t\tprev_px = cur_px\n"
		+ "\telif f >= 4:\n"
		+ "\t\tvar c_draws: int = int(state['canvas_draws'])\n"
		+ "\t\tvar o_draws: int = int(state['overlay_draws'])\n"
		+ "\t\tvar steps: int = int(state['pixel_steps'])\n"
		+ "\t\tcheck_fn.call(c_draws == 0, 'Playback triggers 0 marker-canvas redraws')\n"
		+ "\t\tcheck_fn.call(o_draws > 0 and o_draws <= steps, 'PlayheadOverlay draws <= steps')\n"
		+ "\t\teditor.queue_free()\n"
		+ "\t\tqueue_free()\n"
		+ "\t\ton_done.call()\n"
	)
	scr.reload()
	return scr
