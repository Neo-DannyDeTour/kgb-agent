## Headless EN/RU localization regression tests for review, diff, history, and import flows.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const PostGenReviewDialogCls = preload("res://scripts/ui/post_gen_review_dialog.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all_tests()
	print("=== Localization Review/Diff/Import Tests: %d passed, %d failed ===" % [
		_passes, _failures
	])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
		print("[FAIL] %s" % label)


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_lang: String = str(ds.get("language")) if ds != null else "en"
	_test_post_gen_review_dialog_ru(ds)
	_test_post_gen_review_dialog_clamp_wrap_and_relocalize(ds)
	_test_script_diff_bbcode_and_restore_labels()
	_test_history_tab_entry_and_section_labels(ds)
	_test_fdx_project_import_and_roundtrip()
	_test_screenplay_import_error_localization(ds)
	if ds != null:
		ds.set("language", prev_lang)


func _test_post_gen_review_dialog_ru(ds: Node) -> void:
	if ds != null:
		ds.set("language", "ru")
	var dlg: ConfirmationDialog = PostGenReviewDialogCls.new()
	root.add_child(dlg)
	var proposals: Dictionary = {
		"strict_user_lore": false,
		"new_characters": [],
		"new_locations": [],
		"beat_entity_tags": [
			{"seq_code": "0100", "display_name": "Волков", "entity_type": "character", "is_new": true},
			{"seq_code": "0100", "display_name": "Док", "entity_type": "location", "is_new": false},
			{"seq_code": "0100", "display_name": "Ключ", "entity_type": "item", "is_new": false},
			{"seq_code": "0100", "display_name": "Дрон", "entity_type": "enemy", "is_new": true},
			{"seq_code": "0100", "display_name": "Босс", "entity_type": "custom_boss", "is_new": true}
		],
		"beat_updates": [
			{
				"seq_code": "0100",
				"beat_title": "Пролог",
				"proposed_title": "Засада в доке",
				"proposed_notes": "Краткий синопсис сцены."
			}
		]
	}
	dlg.call(&"populate_proposals", proposals)
	var tag_rows: Array = dlg.get(&"_tag_rows") as Array
	var tag_texts: Array[String] = []
	for row_v: Variant in tag_rows:
		var cb: CheckBox = (row_v as Dictionary)["check"] as CheckBox
		tag_texts.append(cb.text)
	_check(
		tag_texts.size() == 5
		and tag_texts[0].contains("Персонаж") and not tag_texts[0].contains("character")
		and tag_texts[1].contains("Локация") and not tag_texts[1].contains("location")
		and tag_texts[2].contains("Предмет") and not tag_texts[2].contains("item")
		and tag_texts[3].contains("Враг") and not tag_texts[3].contains("enemy")
		and tag_texts[4].contains("custom_boss"),
		"PostGenReviewDialog localizes RU entity types and falls back for unknown types"
	)

	var sections_vbox: VBoxContainer = dlg.get(&"_sections_vbox") as VBoxContainer
	var found_preview_size: int = -1
	if sections_vbox != null:
		var stack: Array[Node] = [sections_vbox]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is Label and (node as Label).text.contains("Засада в доке"):
				found_preview_size = (node as Label).get_theme_font_size(&"font_size")
				break
			for child: Node in node.get_children():
				stack.append(child)
	_check(
		found_preview_size == 12,
		"PostGenReviewDialog beat update preview Label uses font_size 12 (got %d)" % found_preview_size
	)
	root.remove_child(dlg)
	dlg.free()


func _test_post_gen_review_dialog_clamp_wrap_and_relocalize(ds: Node) -> void:
	var prev_root_size: Vector2i = root.size
	if ds != null:
		ds.set("language", "en")

	var dlg: ConfirmationDialog = PostGenReviewDialogCls.new()
	root.add_child(dlg)

	# Calling apply_localization() before populate_proposals() must stay empty without errors.
	dlg.call(&"apply_localization")
	var summary_lbl: Label = dlg.get(&"_summary_label") as Label
	var sections_vbox: VBoxContainer = dlg.get(&"_sections_vbox") as VBoxContainer
	_check(
		summary_lbl != null and summary_lbl.text.is_empty()
		and sections_vbox != null and sections_vbox.get_child_count() == 0,
		"PostGenReviewDialog.apply_localization before populate_proposals keeps body empty"
	)

	var proposals: Dictionary = {
		"strict_user_lore": true,
		"new_characters": [
			{"display_name": "Agent Volkov", "slug": "agent_volkov"},
			{"display_name": "Courier M", "slug": "courier_m"}
		],
		"new_locations": [
			{"display_name": "Harbor Vault", "slug": "harbor_vault"}
		],
		"beat_entity_tags": [
			{
				"seq_code": "0100",
				"display_name": "Agent Volkov",
				"entity_type": "character",
				"is_new": true
			},
			{
				"seq_code": "0100",
				"display_name": "Harbor Vault",
				"entity_type": "location",
				"is_new": false
			}
		],
		"beat_updates": [
			{
				"seq_code": "0100",
				"beat_title": "Very Long Beat Title That Should Wrap Cleanly Inside Compact Modals",
				"proposed_title": "Dockside Ambush",
				"proposed_notes": "Synopsis update for testing live relocalization."
			}
		]
	}

	# Verify viewport clamping on an 853x480 logical viewport (1280x720 at 150% UI scale).
	root.size = Vector2i(853, 480)
	dlg.call(&"open_with_proposals", proposals)
	_check(
		dlg.size.x == 680 and dlg.size.y == 432
		and dlg.min_size.x <= dlg.size.x and dlg.min_size.y <= dlg.size.y,
		"PostGenReviewDialog clamps to 680x432 on 853x480 viewport (got %s, min %s)" % [
			str(dlg.size), str(dlg.min_size)
		]
	)

	# Verify min_size is also capped when viewport is smaller than DEFAULT_MIN_SIZE.
	root.size = Vector2i(400, 300)
	dlg.call(&"open_with_proposals", proposals)
	_check(
		dlg.size.x <= 360 and dlg.size.y <= 270
		and dlg.min_size.x <= dlg.size.x and dlg.min_size.y <= dlg.size.y,
		"PostGenReviewDialog caps min_size on tiny 400x300 viewport (got %s, min %s)" % [
			str(dlg.size), str(dlg.min_size)
		]
	)
	root.size = prev_root_size

	# Verify beat update row wrapping, container expand flags, and OptionButton clipping.
	var beat_rows: Array = dlg.get(&"_beat_rows") as Array
	var beat_row: Dictionary = beat_rows[0] as Dictionary if not beat_rows.is_empty() else {}
	var beat_cb: CheckBox = beat_row.get("check") as CheckBox
	var field_opt: OptionButton = beat_row.get("field_opt") as OptionButton
	var top_hbox: Node = beat_cb.get_parent() if beat_cb != null else null
	var row_vbox: Node = top_hbox.get_parent() if top_hbox != null else null
	_check(
		beat_cb != null and beat_cb.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and top_hbox is Control
		and ((top_hbox as Control).size_flags_horizontal & Control.SIZE_EXPAND_FILL) != 0
		and row_vbox is Control
		and ((row_vbox as Control).size_flags_horizontal & Control.SIZE_EXPAND_FILL) != 0
		and field_opt != null and field_opt.clip_text
		and not field_opt.fit_to_longest_item
		and field_opt.custom_minimum_size.x > 0.0,
		"PostGenReviewDialog wraps beat CheckBox and clips/bounds target-field OptionButton"
	)

	# Mutate user selections in EN before triggering live EN -> RU language switch.
	var en_summary: String = summary_lbl.text
	var char_rows_en: Array = dlg.get(&"_char_rows") as Array
	var tag_rows_en: Array = dlg.get(&"_tag_rows") as Array
	((char_rows_en[0] as Dictionary)["check"] as CheckBox).button_pressed = false
	((tag_rows_en[1] as Dictionary)["check"] as CheckBox).button_pressed = false
	field_opt.select(2)

	var events_bus: Node = root.get_node_or_null(^"Events")
	if ds != null:
		ds.set("language", "ru")
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		events_bus.emit_signal(&"language_changed", "ru")
	# Invoke apply_localization() again to verify idempotency when host tabs also call it.
	dlg.call(&"apply_localization")

	var char_rows_ru: Array = dlg.get(&"_char_rows") as Array
	var tag_rows_ru: Array = dlg.get(&"_tag_rows") as Array
	var beat_rows_ru: Array = dlg.get(&"_beat_rows") as Array
	var char0_cb: CheckBox = (char_rows_ru[0] as Dictionary)["check"] as CheckBox
	var char1_cb: CheckBox = (char_rows_ru[1] as Dictionary)["check"] as CheckBox
	var tag0_cb: CheckBox = (tag_rows_ru[0] as Dictionary)["check"] as CheckBox
	var tag1_cb: CheckBox = (tag_rows_ru[1] as Dictionary)["check"] as CheckBox
	var beat0_opt: OptionButton = (beat_rows_ru[0] as Dictionary)["field_opt"] as OptionButton
	var payload: Dictionary = dlg.call(&"get_selected_payload") as Dictionary
	var sel_chars: Array = payload.get("new_characters", []) as Array
	var sel_tags: Array = payload.get("beat_entity_tags", []) as Array
	var sel_beats: Array = payload.get("beat_updates", []) as Array

	_check(
		en_summary.contains("Found 6")
		and summary_lbl.text.contains("Найдено предложений: 6")
		and dlg.title == "Проверка извлечённых обновлений"
		and sections_vbox.get_child_count() == 4
		and char0_cb.text.contains("Новая / нет в Библии")
		and tag0_cb.text.contains("Персонаж")
		and beat0_opt.get_item_text(2) == "Заголовок + заметки",
		"PostGenReviewDialog relocalizes summary, chrome, and populated rows on live EN->RU switch"
	)
	_check(
		not char0_cb.button_pressed and char1_cb.button_pressed
		and tag0_cb.button_pressed and not tag1_cb.button_pressed
		and beat0_opt.selected == 2
		and sel_chars.size() == 1
		and str((sel_chars[0] as Dictionary).get("slug", "")) == "courier_m"
		and sel_tags.size() == 1
		and sel_beats.size() == 1
		and str((sel_beats[0] as Dictionary).get("target_field", "")) == "both",
		"PostGenReviewDialog preserves checkbox states and OptionButton selection across relocalize"
	)

	dlg.hide()
	root.remove_child(dlg)
	var disconnected: bool = true
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		disconnected = not events_bus.is_connected(
			&"language_changed", Callable(dlg, &"_on_language_changed")
		)
	_check(
		disconnected,
		"PostGenReviewDialog disconnects Events.language_changed on _exit_tree"
	)
	dlg.queue_free()


func _test_script_diff_bbcode_and_restore_labels() -> void:
	var empty_ops: Array[Dictionary] = []
	var en_empty: String = ScriptDiffCls.format_line_diff_bbcode(empty_ops)
	var ru_empty: String = ScriptDiffCls.format_line_diff_bbcode(empty_ops, 3, "ru")
	_check(
		en_empty.contains("(empty)") and ru_empty.contains("(пусто)"),
		"ScriptDiff.format_line_diff_bbcode localizes empty marker for EN and RU"
	)

	var beat_diff: Dictionary = {
		"chapter_num": 1,
		"seq_code": "0100",
		"custom_title": "Новый заголовок",
		"beat_ids": [1],
		"status": "modified",
		"base_seq": "0100",
		"target_seq": "0100",
		"base_title": "Старый",
		"target_title": "Новый заголовок",
		"base_text": "",
		"target_text": "",
		"structural_fields": [],
		"added_count": 1,
		"removed_count": 1,
		"line_ops": []
	}
	var ru_beat_bb: String = ScriptDiffCls.format_beat_diff_bbcode(beat_diff, "ru")
	var en_beat_bb: String = ScriptDiffCls.format_beat_diff_bbcode(beat_diff, "en")
	_check(
		ru_beat_bb.contains("Название:") and not ru_beat_bb.contains("Title:")
		and en_beat_bb.contains("Title:"),
		"ScriptDiff.format_beat_diff_bbcode localizes Title scalar transition"
	)

	var ch_diff: Dictionary = {
		"chapter_num": 2,
		"chapter_title": "",
		"status": "modified",
		"fields": [],
		"added_count": 0,
		"removed_count": 0
	}
	var ru_ch_bb: String = ScriptDiffCls.format_chapter_diff_bbcode(ch_diff, "ru")
	var en_ch_bb: String = ScriptDiffCls.format_chapter_diff_bbcode(ch_diff, "en")
	_check(
		ru_ch_bb.contains("Глава 2") and not ru_ch_bb.contains("Chapter 2")
		and en_ch_bb.contains("Chapter 2"),
		"ScriptDiff.format_chapter_diff_bbcode localizes empty chapter_title fallback"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"proj_diff_loc", "Diff Loc", "Chapter 1", 1, 2, 1, ""
	)
	var snap: Dictionary = proj.duplicate(true)
	var res_full_en: Dictionary = ScriptDiffCls.build_restore_result(proj, snap, 1, "full")
	var res_full_ru: Dictionary = ScriptDiffCls.build_restore_result(
		proj, snap, 1, "full", "", "", "ru"
	)
	var res_beat_ru: Dictionary = ScriptDiffCls.build_restore_result(
		proj, snap, 2, "beat", "ch_1", "b_1", "ru"
	)
	var res_ch_ru: Dictionary = ScriptDiffCls.build_restore_result(
		proj, snap, 3, "chapter", "ch_1", "", "ru"
	)
	var res_scr_ru: Dictionary = ScriptDiffCls.build_restore_result(
		proj, snap, 4, "script", "", "", "ru"
	)
	_check(
		str(res_full_en.get("label", "")) == "Restore full project (snapshot #2)"
		and str(res_full_ru.get("label", "")) == "Восстановление всего проекта (снимок #2)"
		and str(res_beat_ru.get("label", "")) == "Восстановление бита b_1 (снимок #3)"
		and str(res_ch_ru.get("label", "")) == "Восстановление главы ch_1 (снимок #4)"
		and str(res_scr_ru.get("label", "")) == "Восстановление сценария (снимок #5)",
		"ScriptDiff.build_restore_result outputs EN defaults and localized RU restore labels"
	)


func _test_history_tab_entry_and_section_labels(ds: Node) -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	var htab: Node = packed.instantiate()
	root.add_child(htab)

	if ds != null:
		ds.set("language", "ru")
	var l_full: String = str(htab.call(
		&"_format_entry_label", {"label": "Restore full project (snapshot #2)"}, "ru"
	))
	var l_beat: String = str(htab.call(
		&"_format_entry_label", {"label": "Restore beat b_9 (snapshot #3)"}, "ru"
	))
	var l_ch: String = str(htab.call(
		&"_format_entry_label", {"label": "Restore chapter ch_2 (snapshot #4)"}, "ru"
	))
	var l_scr: String = str(htab.call(
		&"_format_entry_label", {"label": "Restore screenplay (snapshot #5)"}, "ru"
	))
	var l_imp: String = str(htab.call(
		&"_format_entry_label", {"label": "Import screenplay (4 beats)"}, "ru"
	))
	_check(
		l_full == "Восстановление всего проекта (снимок #2)"
		and l_beat == "Восстановление бита b_9 (снимок #3)"
		and l_ch == "Восстановление главы ch_2 (снимок #4)"
		and l_scr == "Восстановление сценария (снимок #5)"
		and l_imp == "Импорт сценария (битов: 4)",
		"HistoryTab._format_entry_label translates legacy EN restore and import labels into RU"
	)

	var l_back_en: String = str(htab.call(
		&"_format_entry_label", {"label": "Импорт сценария (битов: 7)"}, "en"
	))
	var l_custom: String = str(htab.call(&"_format_entry_label", {"label": "Custom Note"}, "ru"))
	_check(
		l_back_en == "Import screenplay (7 beats)" and l_custom == "Custom Note",
		"HistoryTab._format_entry_label translates RU labels back to EN and keeps custom labels"
	)

	var ch_sec: Dictionary = {
		"kind": "chapter",
		"chapter_id": "ch_3",
		"data": {"chapter_num": 3, "chapter_title": "", "added_count": 2, "removed_count": 1}
	}
	var ru_sec_lbl: String = str(htab.call(&"_format_section_list_label", ch_sec))
	if ds != null:
		ds.set("language", "en")
	var en_sec_lbl: String = str(htab.call(&"_format_section_list_label", ch_sec))
	_check(
		ru_sec_lbl.contains("Глава 3") and en_sec_lbl.contains("Chapter 3"),
		"HistoryTab._format_section_list_label localizes missing chapter_title fallback"
	)

	root.remove_child(htab)
	htab.free()


func _test_fdx_project_import_and_roundtrip() -> void:
	# 1. Nested <ScriptNote> with untyped and typed <Paragraph> nodes preserves outer <Text>.
	var note_fdx: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\" Number=\"42\"><Text>INT. ARCHIVE - NIGHT</Text></Paragraph>",
		"    <Paragraph Type=\"Action\">",
		"      <Text>Before note. </Text>",
		"      <ScriptNote>",
		"        <Paragraph><Text>Untyped note body</Text></Paragraph>",
		"        <Paragraph Type=\"Action\"><Text>Typed note body</Text></Paragraph>",
		"      </ScriptNote>",
		"      <Text>After note.</Text>",
		"    </Paragraph>",
		"    <Paragraph Type=\"Dialogue\">",
		"      <Text>Say</Text>",
		"      <Text Style=\"Bold+Underline\"> now </Text>",
		"      <Text>and</Text>",
		"      <Text Style=\"Bold+Italic+Underline\">  loud! </Text>",
		"    </Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var parsed_note: Dictionary = FdxCodecCls.parse_fdx(note_fdx, "Note Test")
	var note_fountain: String = str(parsed_note.get("fountain", ""))
	_check(
		bool(parsed_note.get("ok", false))
		and note_fountain.contains("INT. ARCHIVE - NIGHT #42#")
		and note_fountain.contains("Before note. After note.")
		and note_fountain.contains("[[Untyped note body]]")
		and note_fountain.contains("[[Typed note body]]")
		and note_fountain.contains("Say _**now**_ and  _***loud!***_"),
		"FdxCodec.parse_fdx preserves outer runs across ScriptNote, scene Number, and combined styles"
	)

	# 2. Multi-chapter round-trip + ScriptImporter.parse_file end-to-end .fdx import.
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"fdx_imp_rt", "Two Chapter Film", "Act I: Arrival", 1, 2, 2, ""
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Act II: Escape", 1, 2, 2, "", "ch_2")
	(proj["chapters"] as Array).append(ch2)
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	var c1_cells: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	c1_cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "1000", "custom_title": "Bunker Infiltration",
		"beat_ids": [], "notes": "", "locked": false,
		"entity_tags": {"character_ids": ["ent_hero"], "location_ids": [], "item_ids": [], "enemy_ids": []}
	}
	(proj["bible"] as Dictionary)["entities"] = [
		{"id": "ent_hero", "type": "character", "slug": "hero", "display_name": "Hero"}
	]
	var c2_cells: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	c2_cells["a0_r0_c0"] = {
		"beat_uid": "b_2", "seq_code": "2000", "custom_title": "Tunnel Escape",
		"beat_ids": [], "notes": "", "locked": false
	}
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = "\n".join([
		"= Hero infiltrates the bunker.",
		"[[Check lighting continuity]]",
		"## Rooftop Turn",
		"",
		"INT. BUNKER - NIGHT #42#",
		"",
		"Hero checks _**vital**_ and _***classified***_ files.",
		"",
		"EXT. ROOFTOP - DAWN #42A#",
		"",
		"Signal flare rises."
	])
	bs["ch_2::b_2"] = "INT. TUNNEL - NIGHT\n\nHero runs."
	var exported_xml: String = FdxCodecCls.export_project_fdx(proj, "", "en")
	var tmp_fdx: String = ProjectSettings.globalize_path("user://tmp_test_project_import.fdx")
	var wf: FileAccess = FileAccess.open(tmp_fdx, FileAccess.WRITE)
	if wf != null:
		wf.store_string(exported_xml)
		wf.close()
	var imp_res: Dictionary = ScriptImporterCls.parse_file(tmp_fdx)
	DirAccess.remove_absolute(tmp_fdx)

	var imp_proj: Dictionary = imp_res.get("project", {}) as Dictionary
	var imp_chs: Array = imp_proj.get("chapters", []) as Array
	var imp_bs: Dictionary = (imp_proj.get("script", {}) as Dictionary).get("beat_scripts", {}) as Dictionary
	var first_body: String = str(imp_bs.get("ch_1::b_1", ""))
	var first_ch_cells: Dictionary = (
		((imp_chs[0] as Dictionary).get("matrix", {}) as Dictionary).get("cells", {})
		if not imp_chs.is_empty() else {}
	)
	var first_cell: Dictionary = (
		first_ch_cells.values()[0] as Dictionary if not first_ch_cells.is_empty() else {}
	)
	_check(
		bool(imp_res.get("ok", false))
		and str(imp_res.get("format", "")) == "fdx"
		and int(imp_res.get("chapters_count", 0)) == 2
		and int(imp_res.get("beats_count", 0)) == 2
		and imp_chs.size() == 2
		and str((imp_chs[0] as Dictionary).get("title", "")) == "Act I: Arrival"
		and str((imp_chs[1] as Dictionary).get("title", "")) == "Act II: Escape"
		and first_body.contains("INT. BUNKER - NIGHT #42#")
		and first_body.contains("EXT. ROOFTOP - DAWN #42A#")
		and first_body.contains("[[Check lighting continuity]]")
		and str(first_cell.get("synopsis", "")).contains("Hero infiltrates the bunker.")
		and not first_body.contains("= Hero infiltrates the bunker.")
		and first_body.contains("## Rooftop Turn"),
		"ScriptImporter.parse_file imports multi-chapter .fdx with multi-scene beats and metadata"
	)

	var empty_fdx: String = ProjectSettings.globalize_path("user://tmp_test_empty.fdx")
	var ef: FileAccess = FileAccess.open(empty_fdx, FileAccess.WRITE)
	if ef != null:
		ef.store_string("   ")
		ef.close()
	var empty_res: Dictionary = ScriptImporterCls.parse_file(empty_fdx)
	DirAccess.remove_absolute(empty_fdx)
	_check(
		not bool(empty_res.get("ok", true))
		and str(empty_res.get("error_code", "")) == "empty_fdx",
		"ScriptImporter.parse_file propagates FdxCodec error_code on empty .fdx"
	)


func _test_screenplay_import_error_localization(ds: Node) -> void:
	var fdx_empty: Dictionary = FdxCodecCls.parse_fdx("")
	var fdx_no_para: Dictionary = FdxCodecCls.parse_fdx(
		"<?xml version=\"1.0\"?><FinalDraft><Content></Content></FinalDraft>"
	)
	var ftn_empty: Dictionary = ScreenplayModelCls.parse_fountain_import("")
	var app_invalid: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		{}, {"ok": false}
	)
	var app_no_beats: Dictionary = ScreenplayModelCls.apply_imported_script_to_project(
		{"title": "T"}, {"ok": true, "chapters": []}
	)
	_check(
		str(fdx_empty.get("error", "")) == "Empty FDX file"
		and str(fdx_empty.get("error_code", "")) == "empty_fdx"
		and str(fdx_no_para.get("error_code", "")) == "fdx_no_paragraphs"
		and str(ftn_empty.get("error_code", "")) == "no_scenes_or_beats"
		and str(app_invalid.get("error_code", "")) == "invalid_import_data"
		and str(app_no_beats.get("error_code", "")) == "no_beats_in_script",
		"FdxCodec and ScreenplayModel return machine-readable error_code alongside EN error"
	)

	var screenplay_tab_cls: GDScript = load("res://scripts/tabs/screenplay_tab.gd") as GDScript
	var ru_empty_msg: String = str(screenplay_tab_cls.call(
		&"_format_import_error", fdx_empty, "script_import_err_parse", "ru"
	))
	var ru_xml_msg: String = str(screenplay_tab_cls.call(
		&"_format_import_error",
		{"ok": false, "error_code": "fdx_xml_open_error", "error_args": [7]},
		"script_import_err_parse",
		"ru"
	))
	var ru_fallback_msg: String = str(screenplay_tab_cls.call(
		&"_format_import_error", {"ok": false}, "script_import_err_failed", "ru"
	))
	_check(
		ru_empty_msg == "Пустой файл FDX"
		and ru_xml_msg == "Не удалось открыть FDX XML (ошибка 7)"
		and ru_fallback_msg == "Не удалось выполнить импорт",
		"ScreenplayTab._format_import_error formats localized RU messages from error_code"
	)

	if ds != null:
		ds.set("language", "ru")
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var stab: Node = packed.instantiate()
	root.add_child(stab)
	stab.call(&"_on_import_file_selected", "/nonexistent/path/missing_script.fountain")
	var status_lbl: Label = stab.find_child("StatusLabel", true, false) as Label
	var missing_txt: String = status_lbl.text if status_lbl != null else ""

	var tmp_txt_path: String = ProjectSettings.globalize_path("user://tmp_unsupported_import.txt")
	var f: FileAccess = FileAccess.open(tmp_txt_path, FileAccess.WRITE)
	if f != null:
		f.store_string("hello")
		f.close()
	stab.call(&"_on_import_file_selected", tmp_txt_path)
	var unsup_txt: String = status_lbl.text if status_lbl != null else ""
	DirAccess.remove_absolute(tmp_txt_path)

	_check(
		missing_txt == "Ошибка импорта: Файл не найден"
		and unsup_txt == "Ошибка импорта: Неподдерживаемый формат .txt",
		"ScreenplayTab._on_import_file_selected displays localized RU status errors"
	)
	root.remove_child(stab)
	stab.free()
