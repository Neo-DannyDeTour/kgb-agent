## Headless regression suite for Scrivenings-style Continuous multi-beat mode in ScreenplayTab.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FountainHighlighterCls = preload("res://scripts/ui/fountain_syntax_highlighter.gd")
const FountainSmartFormatCls = preload("res://scripts/ui/fountain_smart_format.gd")
const FountainAutocompleteCls = preload("res://scripts/ui/fountain_autocomplete_provider.gd")

const TEMP_PROJECT_ID: String = "__test_screenplay_continuous_mode"

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Screenplay Continuous Multi-Beat Mode Regression Suite ===")
	_test_model_assemble_split_and_validation()
	_test_model_multi_beat_overrides_and_bbcode_anchors()
	_test_fountain_helpers_divider_isolation()
	_test_screenplay_tab_continuous_workflow()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _build_fixture_project(pid: String) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		pid,
		"Continuous Mode Test Script",
		"Chapter 1 - Docks",
		3, 3, 4,
		"Verify continuous multi-beat editing, round-trip safety, and preview navigation."
	)
	var bible: Dictionary = proj["bible"] as Dictionary
	bible["entities"] = [
		{"id": "ent_nora", "type": "character", "display_name": "Nora", "slug": "nora"}
	]
	var chs: Array = proj["chapters"] as Array
	var ch1: Dictionary = chs[0] as Dictionary
	var cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"] as Dictionary
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Storm Pier",
		"beat_ids": [1],
		"synopsis": "Nora arrives at the pier.",
		"notes": "Keep original beat 1 notes untouched.",
		"entity_tags": {"characters": ["ent_nora"], "locations": [], "props": [], "factions": []},
		"locked": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Switchgear Room",
		"beat_ids": [2],
		"synopsis": "Nora flips the breaker.",
		"notes": "Keep original beat 2 notes untouched.",
		"locked": false
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_3",
		"seq_code": "0120",
		"custom_title": "Beacon Deck",
		"beat_ids": [3],
		"synopsis": "The tower lights up.",
		"notes": "Keep original beat 3 notes untouched.",
		"locked": false
	}
	var scr: Dictionary = proj["script"] as Dictionary
	var bs: Dictionary = scr["beat_scripts"] as Dictionary
	bs["ch_1::b_1"] = "INT. STORM PIER - NIGHT\n\nNORA\nPower is out."
	bs["ch_1::b_2"] = ""
	bs["ch_1::b_3"] = "EXT. BEACON DECK - NIGHT\n\nThe lamp roars to life."
	return ProjectSchemaCls.normalize_project(proj)


func _test_model_assemble_split_and_validation() -> void:
	var proj: Dictionary = _build_fixture_project("model_rt")
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "")
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"] as Dictionary
	var assembled: Dictionary = ScreenplayModelCls.assemble_continuous_buffer(beats, bs, "en")
	var text: String = str(assembled.get("text", ""))
	_check(
		text.contains("[[=== BEAT: ch_1::b_1 | SEQ. 0100 — Storm Pier ===]]")
		and text.contains("[[=== BEAT: ch_1::b_2 | SEQ. 0110 — Switchgear Room ===]]")
		and text.contains("[[=== BEAT: ch_1::b_3 | SEQ. 0120 — Beacon Deck ===]]"),
		"assemble_continuous_buffer emits structured Fountain-safe dividers in outline order"
	)

	var split_res: Dictionary = ScreenplayModelCls.split_continuous_buffer(text, beats)
	var bodies: Dictionary = split_res.get("bodies", {}) as Dictionary
	_check(
		bool(split_res.get("ok", false))
		and str(bodies.get("ch_1::b_1", "")) == str(bs["ch_1::b_1"])
		and str(bodies.get("ch_1::b_2", "")) == ""
		and str(bodies.get("ch_1::b_3", "")) == str(bs["ch_1::b_3"]),
		"split_continuous_buffer round-trips all beats (including empty beat) byte-for-byte"
	)

	var missing_text: String = text.replace(
		"[[=== BEAT: ch_1::b_2 | SEQ. 0110 — Switchgear Room ===]]", ""
	)
	var missing_res: Dictionary = ScreenplayModelCls.split_continuous_buffer(missing_text, beats)
	_check(
		not bool(missing_res.get("ok", true))
		and str(missing_res.get("error_code", "")) == "missing_dividers"
		and (missing_res.get("missing_keys", []) as Array).has("ch_1::b_2"),
		"split_continuous_buffer detects missing/deleted divider and reports missing key"
	)

	var dup_text: String = text + "\n[[=== BEAT: ch_1::b_1 | SEQ. 0100 — Storm Pier ===]]\nExtra"
	var dup_res: Dictionary = ScreenplayModelCls.split_continuous_buffer(dup_text, beats)
	_check(
		not bool(dup_res.get("ok", true))
		and str(dup_res.get("error_code", "")) == "duplicate_dividers",
		"split_continuous_buffer rejects duplicate beat dividers"
	)

	var lead_text: String = "Orphaned text above first divider\n" + text
	var lead_res: Dictionary = ScreenplayModelCls.split_continuous_buffer(lead_text, beats)
	_check(
		not bool(lead_res.get("ok", true))
		and str(lead_res.get("error_code", "")) == "orphaned_leading_text",
		"split_continuous_buffer rejects orphaned text above the first divider"
	)

	var reordered_text: String = (
		"[[=== BEAT: ch_1::b_2 | SEQ. 0110 — Switchgear Room ===]]\nBody 2\n\n"
		+ "[[=== BEAT: ch_1::b_1 | SEQ. 0100 — Storm Pier ===]]\nBody 1\n\n"
		+ "[[=== BEAT: ch_1::b_3 | SEQ. 0120 — Beacon Deck ===]]\nBody 3"
	)
	var reorder_res: Dictionary = ScreenplayModelCls.split_continuous_buffer(reordered_text, beats)
	_check(
		not bool(reorder_res.get("ok", true))
		and str(reorder_res.get("error_code", "")) == "reordered_dividers",
		"split_continuous_buffer rejects reordered beat dividers"
	)


func _test_model_multi_beat_overrides_and_bbcode_anchors() -> void:
	var proj: Dictionary = _build_fixture_project("model_ov")
	var multi_ov: Dictionary = {
		"ch_1::b_1": {"body": "INT. STORM PIER - NIGHT\n\nUnsaved pier edit."},
		"ch_1::b_3": {"body": "EXT. BEACON DECK - NIGHT\n\nUnsaved beacon edit."}
	}
	var exported: String = ScreenplayModelCls.export_project_fountain(proj, "", "en", multi_ov)
	_check(
		exported.contains("Unsaved pier edit.") and exported.contains("Unsaved beacon edit."),
		"export_project_fountain applies multi-beat dirty overrides"
	)

	var long_block: PackedStringArray = PackedStringArray()
	for i: int in range(30):
		long_block.append("Action line %d." % i)
	var long_body: String = "INT. HALL - DAY\n\n" + "\n\n".join(long_block)
	var base_est: Dictionary = ScreenplayModelCls.estimate_project_pages(proj, "")
	var multi_est: Dictionary = ScreenplayModelCls.estimate_project_pages(
		proj, "",
		{
			"ch_1::b_1": {"body": long_body},
			"ch_1::b_2": {"body": long_body}
		}
	)
	_check(
		int(multi_est.get("pages", 0)) > int(base_est.get("pages", 0)),
		"estimate_project_pages reflects multi-beat dirty overrides"
	)

	var bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(exported)
	_check(
		bb.contains("[url=seq:0100]") and bb.contains("[url=seq:0110]") and bb.contains("[url=seq:0120]"),
		"parse_fountain_to_bbcode emits clickable [url=seq:...] anchors on seq_heading lines"
	)


func _test_fountain_helpers_divider_isolation() -> void:
	var hl: RefCounted = FountainHighlighterCls.new()
	var div_line: String = "[[=== BEAT: ch_1::b_2 | SEQ. 0110 — Switchgear Room ===]]"
	var hl_map: Dictionary = hl.call(&"highlight_line_with_context", div_line, false, true) as Dictionary
	var col_entry: Dictionary = hl_map.get(0, {}) as Dictionary
	_check(
		col_entry.get("color", Color.BLACK) == FountainHighlighterCls.COLOR_SEQ,
		"FountainSyntaxHighlighter highlights beat divider lines in COLOR_SEQ amber"
	)

	var lines: PackedStringArray = PackedStringArray(["NORA", div_line, "Action after divider."])
	var ctx: Dictionary = FountainSmartFormatCls.compute_line_context(lines, 2)
	_check(
		bool(ctx.get("prev_blank", false)) and not bool(ctx.get("in_dialogue", true)),
		"FountainSmartFormat treats beat divider lines as block-resetting boundaries"
	)

	var ac: RefCounted = FountainAutocompleteCls.new()
	var sugg: Array = ac.call(&"get_suggestions", lines, 1, div_line.length(), true) as Array
	_check(
		sugg.is_empty(),
		"FountainAutocompleteProvider suppresses completion popups on beat divider lines"
	)


func _test_screenplay_tab_continuous_workflow() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available")
	if ds == null:
		return
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	_check(sc_res is PackedScene, "screenplay_tab.tscn loads as PackedScene")
	if not (sc_res is PackedScene):
		return

	var prev_pid: String = str(ds.get(&"active_project_id"))
	var prev_lang: String = str(ds.get(&"language"))
	ds.set(&"language", "en")

	var proj: Dictionary = _build_fixture_project(TEMP_PROJECT_ID)
	ds.call(&"save_project", TEMP_PROJECT_ID, proj, "", "test")
	ds.set(&"active_project_id", TEMP_PROJECT_ID)
	var hist_init: RefCounted = ds.get(&"history") as RefCounted
	if hist_init != null:
		hist_init.call(&"load_for_project", TEMP_PROJECT_ID, proj)

	var tab: Control = (sc_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	tab.call(&"_reload_project", TEMP_PROJECT_ID, true)

	var sc_edit: CodeEdit = tab.get(&"_script_edit") as CodeEdit
	var seq_edit: LineEdit = tab.get(&"_seq_edit") as LineEdit
	var title_edit: LineEdit = tab.get(&"_title_edit") as LineEdit
	var tags_badge: Label = tab.get(&"_tags_badge") as Label
	var beat_list: ItemList = tab.get(&"_beat_list") as ItemList
	var preview_panel: PanelContainer = tab.get(&"_preview_panel") as PanelContainer
	var preview_rich: RichTextLabel = tab.get(&"_preview_rich") as RichTextLabel
	var page_badge: Label = tab.get(&"_page_count_badge") as Label
	var recover_btn: Button = tab.get(&"_recover_dividers_btn") as Button

	# 1. Switch to Continuous mode.
	tab.call(&"_set_editor_mode", true)
	_check(
		bool(tab.get(&"_continuous_mode"))
		and sc_edit.text.contains("[[=== BEAT: ch_1::b_1 |")
		and sc_edit.text.contains("[[=== BEAT: ch_1::b_2 |")
		and sc_edit.text.contains("[[=== BEAT: ch_1::b_3 |"),
		"Switching to Continuous mode loads all beats in outline order with visible dividers"
	)

	# 2. Moving caret across a beat divider updates header, tags, and navigator selection.
	var b2_rng: Dictionary = tab.call(&"_find_beat_range_in_continuous_editor", "ch_1::b_2") as Dictionary
	var b2_body_ln: int = int(b2_rng.get("body_start_line", 0))
	sc_edit.set_caret_line(b2_body_ln)
	tab.call(&"_sync_active_beat_from_caret")
	var sel_items: PackedInt32Array = beat_list.get_selected_items()
	_check(
		seq_edit.text == "0110"
		and title_edit.text == "Switchgear Room"
		and sel_items.size() == 1 and sel_items[0] == 2
		and not tags_badge.text.contains("Nora"),
		"Moving caret into beat 2 updates _beat_hdr_row, _tags_badge, and _beat_list selection"
	)

	# 3. Formatting guard on divider line vs body line.
	var b2_div_ln: int = int(b2_rng.get("divider_line", 0))
	var orig_div_line: String = sc_edit.get_line(b2_div_ln)
	sc_edit.set_caret_line(b2_div_ln)
	tab.call(&"_apply_line_format", 5)
	_check(
		sc_edit.get_line(b2_div_ln) == orig_div_line,
		"_apply_line_format refuses to corrupt a beat divider line"
	)

	# 4. Edit two beats (beat 1 and beat 2), leave beat 3 untouched; verify live preview & page count BEFORE save.
	preview_panel.visible = true
	tab.call(&"_set_preview_mode", true)
	var before_badge: String = page_badge.text
	var extra_lines: PackedStringArray = PackedStringArray()
	for k: int in range(35):
		extra_lines.append("Nora checks relay %d." % k)
	var b1_new: String = "INT. STORM PIER - NIGHT\n\nNORA\nRevised pier dialogue.\n\n" + "\n\n".join(extra_lines)
	var b2_new: String = "INT. SWITCHGEAR ROOM - NIGHT\n\nSparks fly from the main breaker."
	tab.call(&"_replace_beat_body_in_continuous_editor", "ch_1::b_1", b1_new)
	tab.call(&"_replace_beat_body_in_continuous_editor", "ch_1::b_2", b2_new)
	tab.call(&"_mark_dirty", 3)
	tab.call(&"_on_preview_debounce_timeout")
	_check(
		preview_rich.text.contains("Revised pier dialogue.")
		and preview_rich.text.contains("Sparks fly from the main breaker.")
		and page_badge.text != before_badge,
		"Live Full Script preview and page-count badge reflect unsaved multi-beat edits before saving"
	)

	# 5. Save persists both modified beats in one undoable history entry without touching cell["notes"] or beat 3.
	var hist: RefCounted = ds.get(&"history") as RefCounted
	var undo_before: int = (hist.call(&"get_entries_meta") as Array).size() if hist != null else 0
	var saved_ok: bool = bool(tab.call(&"_commit_script_edit"))
	var undo_after: int = (hist.call(&"get_entries_meta") as Array).size() if hist != null else 0
	var reloaded: Dictionary = ds.call(&"load_project", TEMP_PROJECT_ID) as Dictionary
	var saved_bs: Dictionary = (reloaded["script"] as Dictionary)["beat_scripts"] as Dictionary
	var ch1_cells: Dictionary = (((reloaded["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"] as Dictionary
	_check(
		saved_ok
		and undo_after == undo_before + 1
		and str(saved_bs.get("ch_1::b_1", "")) == b1_new
		and str(saved_bs.get("ch_1::b_2", "")) == b2_new
		and str(saved_bs.get("ch_1::b_3", "")) == "EXT. BEACON DECK - NIGHT\n\nThe lamp roars to life."
		and str((ch1_cells["a0_r0_c0"] as Dictionary).get("notes", "")) == "Keep original beat 1 notes untouched."
		and str((ch1_cells["a0_r0_c1"] as Dictionary).get("notes", "")) == "Keep original beat 2 notes untouched.",
		"Multi-beat save persists changed beats in 1 history snapshot, preserves untouched beat and cell notes"
	)

	# 6. Deleting a divider blocks save & mode switch and allows clean recovery.
	var valid_snapshot: String = sc_edit.text
	var broken_text: String = valid_snapshot.replace(
		"[[=== BEAT: ch_1::b_2 | SEQ. 0110 — Switchgear Room ===]]", "DELETED DIVIDER"
	)
	sc_edit.text = broken_text
	tab.call(&"_mark_dirty", 3)
	var blocked_save: bool = bool(tab.call(&"_commit_script_edit"))
	tab.call(&"_set_editor_mode", false)
	_check(
		not blocked_save
		and bool(tab.get(&"_continuous_divider_error"))
		and recover_btn.visible
		and bool(tab.get(&"_continuous_mode")),
		"Deleting a beat divider blocks save and mode exit and displays recovery action"
	)
	tab.call(&"_on_recover_dividers_pressed")
	_check(
		not bool(tab.get(&"_continuous_divider_error"))
		and not recover_btn.visible
		and sc_edit.text.contains("[[=== BEAT: ch_1::b_2 |"),
		"Recover Dividers restores valid beat dividers cleanly without losing saved edits"
	)

	# 7. AI draft streaming in Continuous mode updates only the targeted beat and preserves neighbors.
	tab.set(&"_ai_draft_active", true)
	tab.set(&"_ai_repair_active", false)
	tab.set(&"_ai_draft_mode", "replace")
	tab.set(&"_ai_draft_key", "ch_1::b_2")
	tab.set(&"_ai_draft_seq", "0110")
	tab.set(&"_ai_draft_beat", (tab.get(&"_filtered_beats") as Array)[1])
	tab.set(&"_ai_draft_original_text", b2_new)
	tab.set(&"_ai_draft_prefix", b2_new.strip_edges())
	tab.set(&"_ai_draft_buffer", "")
	tab.set(&"_ai_pending_tokens", "")
	tab.set(&"_ai_editor_initialized", false)
	tab.call(&"_on_token_received", "INT. SWITCHGEAR ROOM - NIGHT\n\nAI drafted line.")
	tab.call(&"_flush_pending_ai_tokens")
	_check(
		sc_edit.text.contains("AI drafted line.")
		and sc_edit.text.contains("Revised pier dialogue.")
		and sc_edit.text.contains("The lamp roars to life."),
		"AI draft streaming in Continuous mode scopes edits to target beat and preserves neighbors"
	)
	tab.call(&"_on_ai_draft_pressed")
	_check(
		sc_edit.text.contains("Sparks fly from the main breaker.")
		and not sc_edit.text.contains("AI drafted line.")
		and sc_edit.text.contains("The lamp roars to life."),
		"Cancelling AI draft in Continuous mode restores only the targeted beat"
	)

	# 8. Clicking a beat heading in Full Script PreviewRich jumps in Continuous & Single Beat modes.
	tab.call(&"_on_preview_meta_clicked", "seq:0120")
	_check(
		seq_edit.text == "0120" and title_edit.text == "Beacon Deck",
		"Clicking seq:0120 in PreviewRich jumps editor caret to beat 3 in Continuous mode"
	)
	tab.call(&"_set_editor_mode", false)
	tab.call(&"_on_preview_meta_clicked", "seq:0100")
	_check(
		not bool(tab.get(&"_continuous_mode"))
		and seq_edit.text == "0100"
		and sc_edit.text.contains("Revised pier dialogue."),
		"Clicking seq:0100 in PreviewRich loads beat 1 in Single Beat mode"
	)

	root.remove_child(tab)
	tab.free()
	ds.call(&"delete_project", TEMP_PROJECT_ID)
	ds.set(&"active_project_id", prev_pid)
	ds.set(&"language", prev_lang)
