## Regression tests and scaling benchmark for incremental per-beat Full-Script BBCode preview cache.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

const TEMP_PROJECT_ID: String = "__test_preview_cache_perf"

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Screenplay Incremental Full-Script Preview Cache Test & Benchmark Suite ===")
	_test_model_boneyard_and_parity()
	_test_tab_live_edits_commits_and_switches()
	_test_tab_invalidation_hooks()
	_test_tab_ai_fences_and_cross_beat_boneyard()
	_bench_1_vs_60_beats_full_script_scaling()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _reference_full_bbcode(
	proj: Dictionary,
	scope_id: String = "",
	lang: String = "en",
	beat_override: Dictionary = {}
) -> String:
	var fountain: String = ScreenplayModelCls.export_project_fountain(
		proj, scope_id, lang, beat_override
	)
	return ScreenplayModelCls.parse_fountain_to_bbcode(fountain)


## Verifies unclosed boneyard detection and byte-for-byte cache parity across locales and scopes.
func _test_model_boneyard_and_parity() -> void:
	_check(
		not ScreenplayModelCls.has_unclosed_boneyard("INT. LAB - NIGHT\n\nAction.")
		and not ScreenplayModelCls.has_unclosed_boneyard("/* inline */ Action")
		and not ScreenplayModelCls.has_unclosed_boneyard("/* line 1\nline 2 */")
		and not ScreenplayModelCls.has_unclosed_boneyard("stray */ closing only")
		and ScreenplayModelCls.has_unclosed_boneyard("/* unclosed start")
		and ScreenplayModelCls.has_unclosed_boneyard("/* closed */ then /* open"),
		"has_unclosed_boneyard accurately distinguishes closed vs unclosed boneyard markers"
	)

	var proj: Dictionary = _make_multi_chapter_fixture(2, 3, 18)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells0: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	var c0: Dictionary = cells0["a0_r0_c0"]
	c0["synopsis"] = "Synopsis fallback text."
	c0["notes"] = "Notes fallback text."
	var c1: Dictionary = cells0["a0_r0_c1"]
	c1["synopsis"] = ""
	c1["notes"] = "INT. VAULT - DAY\n\nNotes-only fallback."
	var c2: Dictionary = cells0["a0_r0_c2"]
	c2["custom_title"] = ""
	c2["beat_ids"] = [1, 2]
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::ch1_b0"] = ""
	bs["ch_1::ch1_b1"] = ""

	# Add an entity tag to verify entity_tag_line parity.
	var bible: Dictionary = proj["bible"] as Dictionary
	var entities: Array = bible["entities"] as Array
	entities.append({
		"id": "ent_agent",
		"type": "character",
		"name": "Agent Orlov",
		"slug": "agent_orlov"
	})
	c0["entity_tags"] = {"characters": ["ent_agent"], "locations": [], "props": [], "factions": []}

	for lang: String in ["en", "ru"]:
		for scope_id: String in ["", "ch_1", "ch_2"]:
			var cache: Dictionary = ScreenplayModelCls.build_project_preview_cache(
				proj, scope_id, lang
			)
			var assembled: Dictionary = ScreenplayModelCls.assemble_project_preview_bbcode(cache)
			var expected: String = _reference_full_bbcode(proj, scope_id, lang)
			_check(
				bool(assembled.get("ok", false))
				and not bool(assembled.get("needs_fallback", true))
				and str(assembled.get("bbcode", "")) == expected,
				"build/assemble preview cache matches reference byte-for-byte (%s, scope='%s')"
				% [lang, scope_id]
			)

	# Empty chapter scope parity.
	var empty_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"empty_preview", "Empty Script", "Ch 1"
	)
	var empty_cache: Dictionary = ScreenplayModelCls.build_project_preview_cache(
		empty_proj, "", "en"
	)
	var empty_asm: Dictionary = ScreenplayModelCls.assemble_project_preview_bbcode(empty_cache)
	_check(
		bool(empty_asm.get("ok", false))
		and str(empty_asm.get("bbcode", "")) == _reference_full_bbcode(empty_proj, "", "en"),
		"Empty project preview cache matches reference byte-for-byte"
	)

	# Cross-beat boneyard detection triggers fallback cleanly.
	bs["ch_1::ch1_b0"] = "INT. LAB - NIGHT\n\n/* start boneyard across beat"
	bs["ch_1::ch1_b1"] = "end boneyard */\n\nVisible action."
	var by_cache: Dictionary = ScreenplayModelCls.build_project_preview_cache(proj, "", "en")
	var by_asm: Dictionary = ScreenplayModelCls.assemble_project_preview_bbcode(by_cache)
	_check(
		bool(by_asm.get("needs_fallback", false)),
		"Unclosed boneyard in a beat flags needs_fallback=true for exact cross-beat parity"
	)


## Verifies live edits, commits, and beat switches in Full-Script mode use O(L_beat) / 0 parses.
func _test_tab_live_edits_commits_and_switches() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	if ds != null:
		ds.set(&"language", "en")

	var proj: Dictionary = _make_multi_chapter_fixture(2, 4, 20)
	proj["id"] = TEMP_PROJECT_ID
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells0: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	(cells0["a0_r0_c0"] as Dictionary)["notes"] = "INT. BUNKER - NIGHT\n\nFallback note."
	if ds != null:
		ds.call(&"save_project", TEMP_PROJECT_ID, proj, "Seed preview cache test", "test")
		ds.set(&"active_project_id", TEMP_PROJECT_ID)

	var tab: Control = _instantiate_screenplay_tab(proj, true)
	var pv_rich: RichTextLabel = tab.get(&"_preview_rich") as RichTextLabel
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var seq_edit: LineEdit = tab.get(&"_seq_edit") as LineEdit
	var title_edit: LineEdit = tab.get(&"_title_edit") as LineEdit
	var beats: Array = tab.get(&"_filtered_beats") as Array

	_check(
		not tab.is_processing() and not tab.is_physics_processing(),
		"ScreenplayTab keeps process loops disabled with preview cache active"
	)
	_check(
		pv_rich.text == _reference_full_bbcode(proj, "", "en"),
		"Initial Full-Script preview matches reference byte-for-byte"
	)

	# 1. Live script body edit: 1 preview AST + 1 page-est AST, 0 export/collect/rebuilds.
	var live_body: String = "INT. ROOFTOP - RAIN\n\nELENA\nLive preview check."
	var bs_map: Dictionary = (proj["script"] as Dictionary)["beat_scripts"] as Dictionary
	var orig_saved_body: String = str(bs_map["ch_1::ch1_b0"])
	sc_edit.text = live_body
	tab.call(&"_mark_dirty", 3)
	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var exp_before: int = ScreenplayModelCls._export_project_fountain_calls
	var col_before: int = ScreenplayModelCls._collect_project_beats_calls
	var reb_before: int = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_preview_debounce_timeout")
	var ast_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before
	var exp_delta: int = ScreenplayModelCls._export_project_fountain_calls - exp_before
	var col_delta: int = ScreenplayModelCls._collect_project_beats_calls - col_before
	var reb_delta: int = int(tab.get(&"_full_preview_rebuild_calls")) - reb_before
	var expected_live: String = _reference_full_bbcode(
		proj, "", "en",
		{
			"key": "ch_1::ch1_b0",
			"body": live_body,
			"seq_code": seq_edit.text.strip_edges(),
			"custom_title": title_edit.text.strip_edges()
		}
	)
	_check(
		pv_rich.text == expected_live
		and ast_delta == 2 and exp_delta == 0 and col_delta == 0 and reb_delta == 0
		and str(bs_map["ch_1::ch1_b0"]) == orig_saved_body,
		"Live script edit parses only active beat (0 export/collect/rebuilds), no mutation"
	)

	# 2. Commit script edit -> patches cache in place without rebuild or redundant parse.
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	exp_before = ScreenplayModelCls._export_project_fountain_calls
	tab.call(&"_commit_script_edit", "Commit live script")
	col_before = ScreenplayModelCls._collect_project_beats_calls
	tab.call(&"_refresh_preview", false)
	var commit_reb_delta: int = int(tab.get(&"_full_preview_rebuild_calls")) - reb_before
	var commit_exp_delta: int = ScreenplayModelCls._export_project_fountain_calls - exp_before
	var commit_col_delta: int = ScreenplayModelCls._collect_project_beats_calls - col_before
	_check(
		pv_rich.text == _reference_full_bbcode(proj, "", "en")
		and commit_reb_delta == 0
		and commit_exp_delta == 0
		and commit_col_delta == 0,
		"Committing script edit patches cache in place with 0 rebuilds and exact parity"
	)

	# 3. Live SEQ & title edit + commit: 1 preview AST, 0 rebuilds, exact parity.
	seq_edit.text = "0105"
	tab.call(&"_mark_dirty", 0)
	title_edit.text = "Updated Live Title"
	tab.call(&"_mark_dirty", 1)
	ast_before = ScreenplayModelCls._parse_fountain_ast_calls
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_preview_debounce_timeout")
	ast_delta = ScreenplayModelCls._parse_fountain_ast_calls - ast_before
	var expected_meta_live: String = _reference_full_bbcode(
		proj, "", "en",
		{
			"key": "ch_1::ch1_b0",
			"body": sc_edit.text,
			"seq_code": "0105",
			"custom_title": "Updated Live Title"
		}
	)
	_check(
		pv_rich.text == expected_meta_live
		and ast_delta == 1
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before,
		"Live SEQ/title edit parses only active beat (1 AST, 0 rebuilds) with exact parity"
	)
	tab.call(&"_commit_seq_edit")
	tab.call(&"_commit_title_edit")
	_check(
		pv_rich.text == _reference_full_bbcode(proj, "", "en")
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before,
		"Committing SEQ and title edits patches cache with 0 rebuilds and exact parity"
	)

	# 4. Committing empty script restores notes fallback in Full-Script preview.
	sc_edit.text = ""
	tab.set(&"_dirty_script", true)
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_commit_script_edit", "Commit empty script")
	tab.call(&"_refresh_preview", false)
	_check(
		pv_rich.text == _reference_full_bbcode(proj, "", "en")
		and pv_rich.text.contains("Fallback note.")
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before,
		"Committing empty script restores notes fallback in Full-Script preview with 0 rebuilds"
	)

	# 5. Switching beats with clean fields: 0 AST parses, 0 rebuilds, 0 _preview_rich.text assigns!
	ast_before = ScreenplayModelCls._parse_fountain_ast_calls
	exp_before = ScreenplayModelCls._export_project_fountain_calls
	col_before = ScreenplayModelCls._collect_project_beats_calls
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	var assign_before: int = int(tab.get(&"_full_preview_text_assign_calls"))
	tab.call(&"_load_beat_into_editor", beats[1])
	tab.call(&"_load_beat_into_editor", beats[2])
	tab.call(&"_load_beat_into_editor", beats[3])
	_check(
		ScreenplayModelCls._parse_fountain_ast_calls == ast_before
		and ScreenplayModelCls._export_project_fountain_calls == exp_before
		and ScreenplayModelCls._collect_project_beats_calls == col_before
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before
		and int(tab.get(&"_full_preview_text_assign_calls")) == assign_before,
		"Clean beat switches in Full-Script mode: 0 AST, 0 rebuilds, 0 text assigns"
	)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.call(&"delete_project", TEMP_PROJECT_ID)
		ds.set(&"active_project_id", prev_active_id)
		ds.set(&"language", prev_lang)


## Verifies cache invalidation across reload, scope, title, lang, sync, renumber, and import.
func _test_tab_invalidation_hooks() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	if ds != null:
		ds.set(&"language", "en")

	var proj: Dictionary = _make_multi_chapter_fixture(2, 3, 15)
	proj["id"] = TEMP_PROJECT_ID
	if ds != null:
		ds.call(&"save_project", TEMP_PROJECT_ID, proj, "Seed invalidation test", "test")
		ds.set(&"active_project_id", TEMP_PROJECT_ID)

	var tab: Control = _instantiate_screenplay_tab(proj, true)
	var pv_rich: RichTextLabel = tab.get(&"_preview_rich") as RichTextLabel

	# 1. _on_scope_selected -> Ch 1, then All Chapters.
	var reb_before: int = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_scope_selected", 1)
	_check(
		int(tab.get(&"_full_preview_rebuild_calls")) == reb_before + 1
		and pv_rich.text == _reference_full_bbcode(proj, "ch_1", "en"),
		"_on_scope_selected invalidates cache and renders Chapter 1 parity"
	)
	tab.call(&"_on_scope_selected", 0)
	_check(
		pv_rich.text == _reference_full_bbcode(proj, "", "en"),
		"_on_scope_selected back to All Chapters renders full parity"
	)

	# 2. _commit_inline_title_page -> updates title page metadata.
	var tp_title: LineEdit = tab.get(&"_inline_tp_title_edit") as LineEdit
	var tp_author: LineEdit = tab.get(&"_inline_tp_author_edit") as LineEdit
	tp_title.text = "Renamed Screenplay"
	tp_author.text = "Jane Writer"
	tab.set(&"_dirty_title_page", true)
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_commit_inline_title_page")
	var cur_proj: Dictionary = tab.get(&"_project") as Dictionary
	_check(
		int(tab.get(&"_full_preview_rebuild_calls")) == reb_before + 1
		and pv_rich.text.contains("Renamed Screenplay")
		and pv_rich.text.contains("Jane Writer")
		and pv_rich.text == _reference_full_bbcode(cur_proj, "", "en"),
		"_commit_inline_title_page invalidates cache and matches reference"
	)

	# 3. _on_language_changed -> switches to Russian and back to English.
	if ds != null:
		ds.set(&"language", "ru")
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_language_changed", "ru")
	cur_proj = tab.get(&"_project") as Dictionary
	_check(
		int(tab.get(&"_full_preview_rebuild_calls")) >= reb_before + 1
		and pv_rich.text == _reference_full_bbcode(cur_proj, "", "ru"),
		"_on_language_changed invalidates cache and matches Russian reference"
	)
	if ds != null:
		ds.set(&"language", "en")
	tab.call(&"_on_language_changed", "en")

	# 4. _reload_project -> picks up externally saved changes.
	if ds != null:
		var reloaded: Dictionary = ds.call(&"load_project", TEMP_PROJECT_ID) as Dictionary
		((reloaded["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_2::ch2_b0"] = (
			"EXT. HARBOR - DAWN\n\nReloaded marker line."
		)
		ds.call(&"save_project", TEMP_PROJECT_ID, reloaded, "External edit", "screenplay")
		reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
		tab.call(&"_reload_project", TEMP_PROJECT_ID, false)
		cur_proj = tab.get(&"_project") as Dictionary
		_check(
			int(tab.get(&"_full_preview_rebuild_calls")) >= reb_before + 1
			and pv_rich.text.contains("Reloaded marker line.")
			and pv_rich.text == _reference_full_bbcode(cur_proj, "", "en"),
			"_reload_project invalidates cache and displays fresh reloaded screenplay"
		)

	# 5. _on_review_sync_confirmed -> adds extracted entity tags and rebuilds preview.
	cur_proj = tab.get(&"_project") as Dictionary
	var ch0_ref: Dictionary = (cur_proj["chapters"] as Array)[0]
	var sync_ch_id: String = str(ch0_ref.get("id", "ch_1"))
	var sync_approved: Dictionary = {
		"new_characters": [{
			"type": "character",
			"display_name": "DIRECTOR VANCE",
			"slug": "director_vance",
			"candidate_key": "character::director vance"
		}],
		"new_locations": [],
		"beat_entity_tags": [{
			"candidate_key": "character::director vance",
			"type": "character",
			"chapter_id": sync_ch_id,
			"coord": "a0_r0_c0"
		}]
	}
	tab.set(&"_pending_proposals", sync_approved)
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_review_sync_confirmed", sync_approved)
	cur_proj = tab.get(&"_project") as Dictionary
	_check(
		int(tab.get(&"_full_preview_rebuild_calls")) >= reb_before + 1
		and pv_rich.text.contains("director_vance")
		and pv_rich.text == _reference_full_bbcode(cur_proj, "", "en"),
		"_on_review_sync_confirmed invalidates cache and renders updated entity tags"
	)

	# 6. SEQ renumbering invalidates cache and renders new SEQ codes.
	cur_proj = tab.get(&"_project") as Dictionary
	var ch0_mat: Dictionary = ((cur_proj["chapters"] as Array)[0] as Dictionary)["matrix"]
	var c0_cell: Dictionary = (ch0_mat["cells"] as Dictionary)["a0_r0_c0"]
	c0_cell["seq_code"] = "0003"
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_renumber_confirmed")
	cur_proj = tab.get(&"_project") as Dictionary
	_check(
		int(tab.get(&"_full_preview_rebuild_calls")) >= reb_before + 1
		and pv_rich.text == _reference_full_bbcode(cur_proj, "", "en"),
		"_on_renumber_confirmed invalidates cache and matches renumbered reference"
	)

	# 7. Screenplay import invalidates cache and includes imported beats.
	var imp_parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(
		"# Imported Act\n\nSEQ. 0100 — Imported Scene\n\nINT. DOCK - NIGHT\n\nImported line.",
		"Imported"
	)
	tab.set(&"_pending_import_data", imp_parsed)
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_apply_pending_import", "new_chapter")
	cur_proj = tab.get(&"_project") as Dictionary
	var active_scope: String = str(tab.get(&"_scope_chapter_id"))
	_check(
		int(tab.get(&"_full_preview_rebuild_calls")) >= reb_before + 1
		and pv_rich.text.contains("Imported line.")
		and pv_rich.text == _reference_full_bbcode(cur_proj, active_scope, "en"),
		"_apply_pending_import invalidates cache and matches imported reference"
	)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.call(&"delete_project", TEMP_PROJECT_ID)
		ds.set(&"active_project_id", prev_active_id)
		ds.set(&"language", prev_lang)


## Verifies AI streaming flush, fence stripping, AI finish, and live cross-beat boneyard fallback.
func _test_tab_ai_fences_and_cross_beat_boneyard() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	var prev_lang: String = str(ds.get(&"language")) if ds != null else "en"
	if ds != null:
		ds.set(&"language", "en")

	var proj: Dictionary = _make_multi_chapter_fixture(2, 3, 18)
	proj["id"] = TEMP_PROJECT_ID
	if ds != null:
		ds.call(&"save_project", TEMP_PROJECT_ID, proj, "Seed AI preview test", "test")
		ds.set(&"active_project_id", TEMP_PROJECT_ID)

	var tab: Control = _instantiate_screenplay_tab(proj, true)
	var pv_rich: RichTextLabel = tab.get(&"_preview_rich") as RichTextLabel
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var cur_beat: Dictionary = tab.get(&"_current_beat") as Dictionary
	var cur_key: String = str(tab.call(&"_get_beat_key", cur_beat))

	# 1. AI token flush + preview debounce updates Full-Script incrementally with 0 rebuilds.
	var reb_before: int = int(tab.get(&"_full_preview_rebuild_calls"))
	var exp_before: int = ScreenplayModelCls._export_project_fountain_calls
	tab.set(&"_ai_draft_active", true)
	tab.set(&"_ai_draft_mode", "replace")
	tab.set(&"_ai_draft_key", cur_key)
	tab.set(&"_ai_draft_seq", str(cur_beat.get("seq_code", "")))
	tab.set(&"_ai_draft_beat", cur_beat.duplicate(true))
	tab.set(&"_ai_draft_prefix", "")
	tab.set(&"_ai_draft_buffer", "")
	tab.set(&"_ai_pending_tokens", "")
	tab.set(&"_ai_editor_initialized", false)
	tab.call(&"_on_token_received", "INT. TRAIN - NIGHT\n\nSTREAM_TOKEN_1")
	tab.call(&"_flush_pending_ai_tokens")
	tab.call(&"_on_preview_debounce_timeout")
	_check(
		pv_rich.text.contains("STREAM_TOKEN_1")
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before
		and ScreenplayModelCls._export_project_fountain_calls == exp_before,
		"AI token flush updates Full-Script preview incrementally with 0 rebuilds/exports"
	)

	# 2. _on_generation_finished while hidden defers preview parse until shown (0 rebuilds).
	tab.call(&"_on_preview_toggled", false)
	var assign_before_hidden: int = int(tab.get(&"_full_preview_text_assign_calls"))
	tab.call(&"_on_token_received", "\nFINAL_AI_LINE")
	tab.call(&"_on_generation_finished", "")
	var hidden_skipped_preview: bool = (
		bool(tab.get(&"_preview_stale"))
		and int(tab.get(&"_full_preview_text_assign_calls")) == assign_before_hidden
		and not pv_rich.text.contains("FINAL_AI_LINE")
	)
	var ast_before_show: int = ScreenplayModelCls._parse_fountain_ast_calls
	tab.call(&"_on_preview_toggled", true)
	var ast_show_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before_show
	var cur_proj: Dictionary = tab.get(&"_project") as Dictionary
	_check(
		hidden_skipped_preview
		and ast_show_delta == 1
		and pv_rich.text.contains("FINAL_AI_LINE")
		and pv_rich.text == _reference_full_bbcode(cur_proj, "", "en")
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before,
		"_on_generation_finished skips preview while hidden and parses 1 dirty beat when shown"
	)

	# 3. Fence stripping patches Full-Script preview with 0 rebuilds.
	sc_edit.text = "```fountain\nINT. CELLAR - NIGHT\n\nCLEAN_AFTER_FENCE\n```"
	tab.set(&"_dirty_script", true)
	reb_before = int(tab.get(&"_full_preview_rebuild_calls"))
	tab.call(&"_on_strip_fences_pressed")
	cur_proj = tab.get(&"_project") as Dictionary
	_check(
		pv_rich.text.contains("CLEAN_AFTER_FENCE")
		and not pv_rich.text.contains("```fountain")
		and pv_rich.text == _reference_full_bbcode(cur_proj, "", "en")
		and int(tab.get(&"_full_preview_rebuild_calls")) == reb_before,
		"_on_strip_fences_pressed patches Full-Script preview with 0 rebuilds and exact parity"
	)

	# 4. Live cross-beat boneyard falls back cleanly to full export+parse for exact parity.
	((cur_proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::ch1_b1"] = (
		"Hidden by cross-beat boneyard */\n\nAFTER_BONEYARD_VISIBLE"
	)
	tab.call(&"_invalidate_full_preview_cache")
	tab.call(&"_refresh_preview", false)
	sc_edit.text = "INT. CELLAR - NIGHT\n\n/* cross-beat boneyard opened here"
	tab.call(&"_mark_dirty", 3)
	exp_before = ScreenplayModelCls._export_project_fountain_calls
	tab.call(&"_on_preview_debounce_timeout")
	var exp_by_delta: int = ScreenplayModelCls._export_project_fountain_calls - exp_before
	var expected_by: String = _reference_full_bbcode(
		cur_proj, "", "en",
		{
			"key": cur_key,
			"body": sc_edit.text,
			"seq_code": (tab.get(&"_seq_edit") as LineEdit).text.strip_edges(),
			"custom_title": (tab.get(&"_title_edit") as LineEdit).text.strip_edges()
		}
	)
	_check(
		exp_by_delta == 1
		and pv_rich.text == expected_by
		and not pv_rich.text.contains("Hidden by cross-beat boneyard")
		and pv_rich.text.contains("AFTER_BONEYARD_VISIBLE"),
		"Live unclosed /* boneyard falls back to full export+parse with exact cross-beat parity"
	)

	root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.call(&"delete_project", TEMP_PROJECT_ID)
		ds.set(&"active_project_id", prev_active_id)
		ds.set(&"language", prev_lang)


## Benchmarks 1-beat vs 60-beat Full-Script typing and beat switches against full export+parse.
func _bench_1_vs_60_beats_full_script_scaling() -> void:
	var proj_1: Dictionary = _make_multi_chapter_fixture(1, 1, 40)
	var proj_60: Dictionary = _make_multi_chapter_fixture(3, 20, 40)
	var typing_ticks: int = 30
	var switch_count: int = 20

	var m1_full: Dictionary = _measure_full_typing_ticks(proj_1, typing_ticks)
	var m60_full: Dictionary = _measure_full_typing_ticks(proj_60, typing_ticks)
	var m60_sw: Dictionary = _measure_full_beat_switches(proj_60, switch_count)

	# Uncached baseline: export_project_fountain + parse_fountain_to_bbcode 30 times on 60 beats.
	var base_ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var t_base0: int = Time.get_ticks_usec()
	for i: int in range(typing_ticks):
		var src: String = ScreenplayModelCls.export_project_fountain(
			proj_60, "", "en", {"key": "ch_1::ch1_b0", "body": _build_beat_script(i, 40)}
		)
		ScreenplayModelCls.parse_fountain_to_bbcode(src)
	var base_us: int = Time.get_ticks_usec() - t_base0
	var base_ast: int = ScreenplayModelCls._parse_fountain_ast_calls - base_ast_before

	var speedup: float = float(base_us) / maxf(1.0, float(m60_full["us"]))
	print(
		"[BENCH] Full-Script %d ticks: 1-beat=%dus (%d AST) | "
		% [typing_ticks, int(m1_full["us"]), int(m1_full["ast_calls"])]
		+ "60-beat=%dus (%d AST, %d exp, %d col, %d reb)"
		% [
			int(m60_full["us"]), int(m60_full["ast_calls"]),
			int(m60_full["exports"]), int(m60_full["collects"]), int(m60_full["rebuilds"])
		]
	)
	print(
		"[BENCH] Full-Script switches %dx (60-beat): %dus (%d AST, %d reb, %d text_assigns)"
		% [
			switch_count, int(m60_sw["us"]), int(m60_sw["ast_calls"]),
			int(m60_sw["rebuilds"]), int(m60_sw["text_assigns"])
		]
	)
	print(
		"[BENCH] Uncached full export+parse %d ticks (60-beat): %dus (%d AST) | speedup=%.1fx"
		% [typing_ticks, base_us, base_ast, speedup]
	)

	# Constant AST parses per edit: 2 per tick (1 preview beat + 1 page-est beat), identical 1 vs 60.
	_check(
		int(m1_full["ast_calls"]) == typing_ticks * 2
		and int(m60_full["ast_calls"]) == typing_ticks * 2
		and int(m60_full["exports"]) == 0
		and int(m60_full["collects"]) == 0
		and int(m60_full["rebuilds"]) == 0,
		"60-beat Full-Script typing matches 1-beat AST count (%d AST / %d ticks, 0 exports/rebuilds)"
		% [int(m60_full["ast_calls"]), typing_ticks]
	)
	_check(
		int(m60_sw["ast_calls"]) == 0
		and int(m60_sw["rebuilds"]) == 0
		and int(m60_sw["text_assigns"]) == 0,
		"60-beat Full-Script beat switches perform 0 AST parses, 0 rebuilds, 0 text reassignments"
	)
	_check(
		speedup > 4.0,
		"60-beat Full-Script cached typing achieves >4x speedup over full export+parse (%.1fx)"
		% speedup
	)


func _measure_full_typing_ticks(proj: Dictionary, ticks: int) -> Dictionary:
	var tab: Control = _instantiate_screenplay_tab(proj, true)
	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var body_a: String = _build_beat_script(200, 40)
	var body_b: String = _build_beat_script(201, 40)
	sc_edit.text = body_a
	tab.call(&"_mark_dirty", 3)
	tab.call(&"_on_preview_debounce_timeout")

	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var exp_before: int = ScreenplayModelCls._export_project_fountain_calls
	var col_before: int = ScreenplayModelCls._collect_project_beats_calls
	var reb_before: int = int(tab.get(&"_full_preview_rebuild_calls"))
	var t0: int = Time.get_ticks_usec()
	for i: int in range(ticks):
		sc_edit.text = body_a if (i % 2 == 0) else body_b
		tab.set(&"_dirty_script", true)
		tab.call(&"_on_preview_debounce_timeout")
	var elapsed_us: int = Time.get_ticks_usec() - t0
	var result: Dictionary = {
		"us": elapsed_us,
		"ast_calls": ScreenplayModelCls._parse_fountain_ast_calls - ast_before,
		"exports": ScreenplayModelCls._export_project_fountain_calls - exp_before,
		"collects": ScreenplayModelCls._collect_project_beats_calls - col_before,
		"rebuilds": int(tab.get(&"_full_preview_rebuild_calls")) - reb_before
	}
	root.remove_child(tab)
	tab.free()
	return result


func _measure_full_beat_switches(proj: Dictionary, switch_count: int) -> Dictionary:
	var tab: Control = _instantiate_screenplay_tab(proj, true)
	var beats: Array = tab.get(&"_filtered_beats") as Array

	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var reb_before: int = int(tab.get(&"_full_preview_rebuild_calls"))
	var assign_before: int = int(tab.get(&"_full_preview_text_assign_calls"))
	var t0: int = Time.get_ticks_usec()
	for i: int in range(switch_count):
		var target_beat: Dictionary = beats[(i + 1) % beats.size()]
		tab.call(&"_load_beat_into_editor", target_beat)
	var elapsed_us: int = Time.get_ticks_usec() - t0
	var result: Dictionary = {
		"us": elapsed_us,
		"ast_calls": ScreenplayModelCls._parse_fountain_ast_calls - ast_before,
		"rebuilds": int(tab.get(&"_full_preview_rebuild_calls")) - reb_before,
		"text_assigns": int(tab.get(&"_full_preview_text_assign_calls")) - assign_before
	}
	root.remove_child(tab)
	tab.free()
	return result


func _instantiate_screenplay_tab(proj: Dictionary, full_mode_visible: bool) -> Control:
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var tab: Control = (sc_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.set(&"_project", proj)
	tab.set(&"_scope_chapter_id", "")
	tab.call(&"_populate_scope_options")
	tab.call(&"_rebuild_beat_list", false)
	if full_mode_visible:
		tab.call(&"_on_preview_toggled", true)
		tab.call(&"_set_preview_mode", true)
	return tab


func _make_multi_chapter_fixture(
	chapter_count: int, beats_per_chapter: int, lines_per_beat: int
) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"preview_bench_%d_%d" % [chapter_count, beats_per_chapter], "Preview Bench", "Ch 1"
	)
	var chapters: Array = proj["chapters"]
	while chapters.size() < chapter_count:
		var ch_num: int = chapters.size() + 1
		var extra_ch: Dictionary = ProjectSchemaCls.create_chapter(ch_num, "Ch %d" % ch_num)
		extra_ch["id"] = "ch_%d" % ch_num
		chapters.append(extra_ch)
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	for c_idx: int in range(chapter_count):
		var ch: Dictionary = chapters[c_idx]
		var ch_id: String = str(ch.get("id", "ch_%d" % (c_idx + 1)))
		var cells: Dictionary = (ch["matrix"] as Dictionary)["cells"]
		for b_idx: int in range(beats_per_chapter):
			var uid: String = "ch%d_b%d" % [c_idx + 1, b_idx]
			var coord: String = "a0_r%d_c%d" % [b_idx / 12, b_idx % 12]
			cells[coord] = {
				"beat_uid": uid,
				"seq_code": "%04d" % ((b_idx + 1) * 10),
				"custom_title": "Ch%d Beat %d" % [c_idx + 1, b_idx],
				"beat_ids": [1]
			}
			bs["%s::%s" % [ch_id, uid]] = _build_beat_script(c_idx * 100 + b_idx, lines_per_beat)
	return proj


func _build_beat_script(beat_idx: int, target_lines: int) -> String:
	var lines: Array[String] = [
		"INT. STATION_%02d - NIGHT" % (beat_idx % 10),
		"",
		"AGENT_%02d" % (beat_idx % 6),
		"Opening line for beat %d." % beat_idx,
		""
	]
	var step: int = 0
	while lines.size() < target_lines:
		lines.append("Action description %d inside beat %d." % [step, beat_idx])
		lines.append("")
		lines.append("AGENT_%02d" % (beat_idx % 6))
		lines.append("Dialogue turn %d with pacing details." % step)
		lines.append("")
		step += 1
	lines.append("CUT TO:")
	lines.append("")
	return "\n".join(lines)
