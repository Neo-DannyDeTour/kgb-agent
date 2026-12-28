## Headless verification suite for 11-field inline Title & Credits, live BBCode preview, and FDX round-trip.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")

const TEMP_PID: String = "__test_tp_live_preview_fdx"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false
var _data_store: Node = null


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
		print("[FAIL] %s" % label)


func _run_all() -> void:
	print("=== Title Page Inline Form, Live Preview & FDX Round-Trip Suite ===")
	_test_parse_fountain_to_bbcode_cover_and_body()
	_test_multiline_notes_three_space_indent()
	_test_fdx_11_field_export_and_roundtrip()
	_test_fdx_generic_import_backward_compat()
	if _data_store != null:
		await _test_screenplay_tab_inline_fields_localization_and_persistence()
		await _test_screenplay_tab_live_preview_both_modes()
	else:
		_check(false, "DataStore autoload present")
	print("=== Title Page Suite Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_parse_fountain_to_bbcode_cover_and_body() -> void:
	var cover_only: String = "\n".join([
		"Title: Signal Tower",
		"Credit: Written by",
		"Author: Alex Mercer",
		"Screenplay by: Elena Rostova",
		"Story by: Viktor Orlov",
		"Based on: The Coastal Dispatch",
		"Source: Original Radio Play",
		"Draft date: May 2026",
		"Contact: agency@example.com",
		"Copyright: 2026 Studio Nine",
		"Notes: First draft",
		"   Check Act 2 pacing",
		""
	])
	var bb_cover: String = ScreenplayModelCls.parse_fountain_to_bbcode(cover_only)
	_check(
		bb_cover.contains("[center][b]SIGNAL TOWER[/b][/center]")
		and bb_cover.contains("[center]Written by[/center]")
		and bb_cover.contains("[center]Alex Mercer[/center]")
		and bb_cover.contains("[center]Screenplay by[/center]")
		and bb_cover.contains("[center]Elena Rostova[/center]")
		and bb_cover.contains("[center]Story by[/center]")
		and bb_cover.contains("[center]Viktor Orlov[/center]")
		and bb_cover.contains("[center]Based on The Coastal Dispatch[/center]")
		and bb_cover.contains("[center]Original Radio Play[/center]")
		and bb_cover.contains("May 2026")
		and bb_cover.contains("agency@example.com")
		and bb_cover.contains("2026 Studio Nine")
		and bb_cover.contains("[i][color=#858E9D]First draft[/color][/i]")
		and bb_cover.contains("[i][color=#858E9D]Check Act 2 pacing[/color][/i]")
		and not bb_cover.contains("Title:")
		and not bb_cover.contains("Author:")
		and not bb_cover.contains("PAGE BREAK"),
		"parse_fountain_to_bbcode formats title-page-only Fountain as styled cover without page break"
	)

	var with_body: String = cover_only + "\n# Chapter 1\n\nINT. TOWER - NIGHT\n\nRain lashes glass."
	var bb_full: String = ScreenplayModelCls.parse_fountain_to_bbcode(with_body)
	var break_idx: int = bb_full.find("PAGE BREAK")
	var ch_idx: int = bb_full.find("Chapter 1")
	_check(
		bb_full.contains("[center][b]SIGNAL TOWER[/b][/center]")
		and break_idx > 0
		and ch_idx > break_idx
		and bb_full.contains("[b][color=#60A5FA]INT. TOWER - NIGHT[/color][/b]")
		and not bb_full.contains("Title:"),
		"parse_fountain_to_bbcode emits page-break divider before body lines"
	)

	# Guardrail: parse_fountain_ast remains body-focused and does not emit title-page tokens.
	var body_only_ast: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(
		"INT. TOWER - NIGHT\n\nRain lashes glass."
	)
	_check(
		body_only_ast.size() == 3
		and str(body_only_ast[0].get("type", "")) == "scene_heading"
		and ScreenplayModelCls.estimate_beat_print_lines("INT. TOWER - NIGHT\n\nRain.") > 0,
		"parse_fountain_ast and estimate_beat_print_lines remain focused on script body"
	)


func _test_multiline_notes_three_space_indent() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ml_notes", "Tower Slice", "Chapter 1"
	)
	var tp: Dictionary = (proj["script"] as Dictionary)["title_page"] as Dictionary
	tp["notes"] = "Line one\nLine two\nLine three"
	var ftn: String = ScreenplayModelCls.format_title_page_fountain(proj)
	var parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(
		ftn + "\nINT. LAB - DAY\n\nAction.", "Fallback"
	)
	var parsed_tp: Dictionary = parsed.get("title_page", {}) as Dictionary
	_check(
		ftn.contains("Notes: Line one\n   Line two\n   Line three")
		and str(parsed_tp.get("notes", "")) == "Line one\nLine two\nLine three",
		"_build_fountain_title_page indents multi-line notes with 3 spaces and round-trips cleanly"
	)


func _test_fdx_11_field_export_and_roundtrip() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"fdx_11", "Coastal Signal", "Chapter 1"
	)
	var scr: Dictionary = proj["script"] as Dictionary
	var tp: Dictionary = scr["title_page"] as Dictionary
	var expected_vals: Dictionary = {
		"title": "Coastal Signal",
		"credit": "Written by",
		"author": "Alex Mercer",
		"screenplay_by": "Elena Rostova",
		"story_by": "Viktor Orlov",
		"based_on": "The Coastal Dispatch",
		"source": "Radio Archive 1984",
		"draft_date": "May 2026",
		"contact": "contact@kgb.example",
		"copyright": "2026 Signal Works",
		"notes": "Production draft"
	}
	for k: String in ScreenplayModelCls.TITLE_PAGE_KEYS:
		tp[k] = expected_vals[k]
	var ch0: Dictionary = (proj["chapters"] as Array)[0] as Dictionary
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "synopsis": "", "notes": "", "locked": false
	}
	(scr["beat_scripts"] as Dictionary)["ch_1::b_1"] = "INT. TOWER - NIGHT\n\nA relay clicks."

	var xml: String = FdxCodecCls.export_project_fdx(proj, "", "en")
	_check(
		xml.contains("Alignment=\"Center\" KgbField=\"screenplay_by\"><Text>Elena Rostova</Text>")
		and xml.contains("Alignment=\"Center\" KgbField=\"story_by\"><Text>Viktor Orlov</Text>")
		and xml.contains("Alignment=\"Center\" KgbField=\"based_on\"><Text>The Coastal Dispatch</Text>")
		and xml.contains("Alignment=\"Center\" KgbField=\"source\"><Text>Radio Archive 1984</Text>")
		and xml.contains("Alignment=\"Left\" KgbField=\"copyright\"><Text>2026 Signal Works</Text>"),
		"FdxCodec.export_project_fdx emits Center/Left aligned KgbField paragraphs for all 11 fields"
	)

	var imported: Dictionary = FdxCodecCls.parse_fdx(xml, "Fallback")
	var imp_tp: Dictionary = imported.get("title_page", {}) as Dictionary
	var all_match: bool = bool(imported.get("ok", false))
	for k: String in ScreenplayModelCls.TITLE_PAGE_KEYS:
		if str(imp_tp.get(k, "")) != str(expected_vals[k]):
			all_match = false
	_check(
		all_match,
		"FdxCodec.parse_fdx round-trips all 11 title_page fields losslessly"
	)


func _test_fdx_generic_import_backward_compat() -> void:
	var generic_xml: String = "\n".join([
		"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\" ?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"5\">",
		"  <TitlePage>",
		"    <Content>",
		"      <Paragraph Alignment=\"Center\"><Text>GENERIC FILM</Text></Paragraph>",
		"      <Paragraph Alignment=\"Center\"><Text>Written by</Text></Paragraph>",
		"      <Paragraph Alignment=\"Center\"><Text>Jane Smith</Text></Paragraph>",
		"    </Content>",
		"  </TitlePage>",
		"  <Content>",
		"    <Paragraph Type=\"Scene Heading\"><Text>INT. CAFE - DAY</Text></Paragraph>",
		"    <Paragraph Type=\"Action\"><Text>Steam rises from a mug.</Text></Paragraph>",
		"  </Content>",
		"</FinalDraft>"
	])
	var imported: Dictionary = FdxCodecCls.parse_fdx(generic_xml, "Fallback")
	var imp_tp: Dictionary = imported.get("title_page", {}) as Dictionary
	_check(
		bool(imported.get("ok", false))
		and str(imp_tp.get("title", "")) == "GENERIC FILM"
		and str(imp_tp.get("credit", "")) == "Written by"
		and str(imp_tp.get("author", "")) == "Jane Smith",
		"FdxCodec._populate_title_page_from_fdx stays backward compatible with generic FDX files"
	)


func _test_screenplay_tab_inline_fields_localization_and_persistence() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_lang: String = str(_data_store.get(&"language"))
	_data_store.set(&"language", "en")

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		TEMP_PID, "Inline TP Test", "Chapter 1"
	)
	_data_store.call(&"save_project", TEMP_PID, proj, "Seed inline tp test", "test")
	_data_store.call(&"set_active_project", TEMP_PID)

	var scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	var tab: Control = scene.instantiate() as Control
	root.add_child(tab)
	await process_frame

	_check(
		tab.get_node_or_null("TitlePageDialog") == null,
		"Orphaned TitlePageDialog node is removed from screenplay_tab.tscn"
	)

	var line_edits: Array = tab.call(&"_get_inline_title_line_edits") as Array
	var notes_edit: TextEdit = tab.get(&"_inline_tp_notes_edit") as TextEdit
	var source_lbl: Label = tab.get(&"_inline_tp_source_lbl") as Label
	var copyright_lbl: Label = tab.get(&"_inline_tp_copyright_lbl") as Label
	var hint_lbl: Label = tab.get(&"_title_credits_hint") as Label
	_check(
		line_edits.size() == 10 and notes_edit != null
		and source_lbl.text == "Source:"
		and copyright_lbl.text == "Copyright:"
		and hint_lbl.text.contains("Final Draft"),
		"Inline Title & Credits form exposes all 11 inputs with EN labels and Final Draft hint"
	)

	_data_store.set(&"language", "ru")
	tab.call(&"_apply_localization")
	_check(
		source_lbl.text == "Первоисточник:"
		and copyright_lbl.text == "Копирайт:"
		and hint_lbl.text.contains("Final Draft"),
		"Inline Title & Credits form localizes Source, Copyright, and hint in Russian"
	)
	_data_store.set(&"language", "en")
	tab.call(&"_apply_localization")

	# Edit source and copyright and commit -> verify persistence on reload.
	var source_edit: LineEdit = tab.get(&"_inline_tp_source_edit") as LineEdit
	var copyright_edit: LineEdit = tab.get(&"_inline_tp_copyright_edit") as LineEdit
	source_edit.text = "Novel by K. Vance"
	tab.call(&"_mark_title_page_dirty")
	copyright_edit.text = "2026 Vance Estate"
	tab.call(&"_mark_title_page_dirty")
	var committed: bool = bool(tab.call(&"_commit_inline_title_page"))
	var reloaded: Dictionary = _data_store.call(&"load_project", TEMP_PID) as Dictionary
	var rel_tp: Dictionary = (reloaded.get("script", {}) as Dictionary).get("title_page", {}) as Dictionary
	_check(
		committed
		and str(rel_tp.get("source", "")) == "Novel by K. Vance"
		and str(rel_tp.get("copyright", "")) == "2026 Vance Estate",
		"Editing source and copyright persists to project script.title_page and survives reload"
	)

	root.remove_child(tab)
	tab.free()
	_data_store.call(&"delete_project", TEMP_PID)
	_data_store.set(&"language", prev_lang)
	_data_store.call(&"set_active_project", prev_active)


func _test_screenplay_tab_live_preview_both_modes() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_lang: String = str(_data_store.get(&"language"))
	_data_store.set(&"language", "en")

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		TEMP_PID, "Original Title", "Chapter 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0] as Dictionary
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Intro",
		"beat_ids": [1], "synopsis": "", "notes": "", "locked": false
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_1"] = (
		"INT. BUNKER - NIGHT\n\nAlarms echo."
	)
	_data_store.call(&"save_project", TEMP_PID, proj, "Seed live preview test", "test")
	_data_store.call(&"set_active_project", TEMP_PID)

	var scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	var tab: Control = scene.instantiate() as Control
	root.add_child(tab)
	await process_frame

	# Enable preview panel and select Title & Credits (item 0) in Current Beat mode.
	tab.call(&"_on_preview_toggled", true)
	tab.call(&"_on_beat_selected", 0)
	tab.call(&"_set_preview_mode", false)
	var title_edit: LineEdit = tab.get(&"_inline_tp_title_edit") as LineEdit
	var source_edit: LineEdit = tab.get(&"_inline_tp_source_edit") as LineEdit
	var pv_rich: RichTextLabel = tab.get(&"_preview_rich") as RichTextLabel

	title_edit.text = "Unsaved Live Title"
	tab.call(&"_mark_title_page_dirty")
	source_edit.text = "Unsaved Live Source"
	tab.call(&"_mark_title_page_dirty")
	tab.call(&"_on_preview_debounce_timeout")

	var cur_proj: Dictionary = tab.get(&"_project") as Dictionary
	var saved_tp: Dictionary = (cur_proj["script"] as Dictionary)["title_page"] as Dictionary
	_check(
		pv_rich.text.contains("[center][b]UNSAVED LIVE TITLE[/b][/center]")
		and pv_rich.text.contains("[center]Unsaved Live Source[/center]")
		and not pv_rich.text.contains("Title:")
		and str(saved_tp.get("title", "")) == "Original Title",
		"Current Beat preview updates live with formatted BBCode without mutating _project"
	)

	# Switch to Full Script mode while edits remain uncommitted.
	tab.call(&"_set_preview_mode", true)
	tab.call(&"_on_preview_debounce_timeout")
	_check(
		pv_rich.text.contains("[center][b]UNSAVED LIVE TITLE[/b][/center]")
		and pv_rich.text.contains("[center]Unsaved Live Source[/center]")
		and pv_rich.text.contains("PAGE BREAK")
		and pv_rich.text.contains("INT. BUNKER - NIGHT")
		and str(saved_tp.get("title", "")) == "Original Title",
		"Full Script preview updates live with unsaved cover above Chapter 1 without committing"
	)

	root.remove_child(tab)
	tab.free()
	_data_store.call(&"delete_project", TEMP_PID)
	_data_store.set(&"language", prev_lang)
	_data_store.call(&"set_active_project", prev_active)
