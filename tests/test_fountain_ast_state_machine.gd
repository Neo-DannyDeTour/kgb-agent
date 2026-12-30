## Unit tests for the unified Fountain 1.1 AST state machine, multi-line notes,
## scene-number extraction, and dual-dialogue metadata propagation across formats.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const PaginatorCls = preload("res://scripts/data/screenplay_paginator.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Unified Fountain 1.1 AST State Machine Test Suite ===")
	_test_dialogue_guards()
	_test_blank_line_guards_and_russian_headings()
	_test_multiline_notes_all_formats()
	_test_scene_numbers_all_formats()
	_test_dual_dialogue_propagation()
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


func _make_project_with_script(script_text: String) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"ast_test", "AST Test", "Chapter 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Scene",
		"beat_ids": [1], "notes": ""
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_1"] = script_text
	return proj


func _test_dialogue_guards() -> void:
	var src: String = "\n".join([
		"INT. ARMORY - NIGHT",
		"",
		"DETECTIVE",
		"INT. is short for interior.",
		"EXT. means exterior.",
		"EST. 1984 on the crate.",
		".45 caliber rounds only.",
		"GO TO:",
		"",
		"PARTNER ^",
		".45 caliber is too loud.",
		"CUT TO:"
	])
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(src)
	var dlg_lines: Array[Dictionary] = []
	var headings: Array[Dictionary] = []
	var transitions: Array[Dictionary] = []
	for tok: Dictionary in tokens:
		var tt: String = str(tok.get("type", ""))
		if tt == "dialogue":
			dlg_lines.append(tok)
		elif tt == "scene_heading":
			headings.append(tok)
		elif tt == "transition":
			transitions.append(tok)

	_check(headings.size() == 1, "Only top INT. ARMORY - NIGHT is a scene_heading (got %d)" % headings.size())
	_check(transitions.is_empty(), "Uppercase TO: lines inside dialogue do not become transitions")
	_check(dlg_lines.size() == 7, "All 7 dialogue edge-case lines remain dialogue tokens (got %d)" % dlg_lines.size())
	if dlg_lines.size() == 7:
		_check(
			str(dlg_lines[0].get("text", "")) == "INT. is short for interior."
			and str(dlg_lines[1].get("text", "")) == "EXT. means exterior."
			and str(dlg_lines[2].get("text", "")) == "EST. 1984 on the crate."
			and str(dlg_lines[3].get("text", "")) == ".45 caliber rounds only."
			and str(dlg_lines[4].get("text", "")) == "GO TO:"
			and not bool(dlg_lines[4].get("dual", false)),
			"Active dialogue preserves INT., EXT., EST., .45 caliber, and GO TO: verbatim"
		)
		_check(
			str(dlg_lines[5].get("text", "")) == ".45 caliber is too loud."
			and bool(dlg_lines[5].get("dual", false))
			and str(dlg_lines[6].get("text", "")) == "CUT TO:"
			and bool(dlg_lines[6].get("dual", false)),
			"Active dual dialogue preserves .45 caliber and CUT TO: with dual=true"
		)


func _test_blank_line_guards_and_russian_headings() -> void:
	var src: String = "\n".join([
		"SEQ. 0100 — Opening",
		"",
		"# character:elena # location:bunker",
		"",
		"ИНТ. БУНКЕР - НОЧЬ #1#",
		"",
		"Action line before unspaced heading.",
		"INT. NOT A HEADING WITHOUT BLANK LINE",
		".NOT FORCED WITHOUT BLANK LINE",
		"",
		"НАТ. КРЫША - ДЕНЬ",
		"",
		"ИНТ./НАТ. МАШИНА - ВЕЧЕР",
		"",
		"ИНТ/НАТ КОРИДОР - УТРО",
		"",
		"CUT TO:",
		"Following line prevents unforced transition.",
		"",
		"DISSOLVE TO:",
		"",
		"> FORCED FADE OUT."
	])
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(src)
	var headings: Array[Dictionary] = []
	var transitions: Array[Dictionary] = []
	var seqs: Array[Dictionary] = []
	var sections: Array[Dictionary] = []
	for tok: Dictionary in tokens:
		var tt: String = str(tok.get("type", ""))
		if tt == "scene_heading":
			headings.append(tok)
		elif tt == "transition":
			transitions.append(tok)
		elif tt == "seq_heading":
			seqs.append(tok)
		elif tt == "section":
			sections.append(tok)

	_check(seqs.size() == 1, "SEQ. sequence header is preserved")
	_check(
		sections.size() == 1 and ScreenplayModelCls.is_entity_tag_line(str(sections[0].get("raw", ""))),
		"# <type>:<slug> entity tag line is preserved as section"
	)
	_check(
		headings.size() == 4
		and str(headings[0].get("text", "")) == "ИНТ. БУНКЕР - НОЧЬ"
		and str(headings[0].get("scene_number", "")) == "1"
		and str(headings[1].get("text", "")) == "НАТ. КРЫША - ДЕНЬ"
		and str(headings[2].get("text", "")) == "ИНТ./НАТ. МАШИНА - ВЕЧЕР"
		and str(headings[3].get("text", "")) == "ИНТ/НАТ КОРИДОР - УТРО",
		"Russian scene headings parse cleanly and headings without preceding blank line stay action"
	)
	_check(
		transitions.size() == 2
		and str(transitions[0].get("text", "")) == "DISSOLVE TO:"
		and not bool(transitions[0].get("forced", false))
		and str(transitions[1].get("text", "")) == "FORCED FADE OUT."
		and bool(transitions[1].get("forced", false)),
		"Unforced TO: transition requires surrounding blank lines while forced > transition works"
	)


func _test_multiline_notes_all_formats() -> void:
	var src: String = "\n".join([
		"INT. LAB - NIGHT",
		"",
		"[[",
		"Standalone multiline note line 1",
		"Standalone multiline note line 2",
		"]]",
		"",
		"Elena checks the console. [[Inline note",
		"spanning two lines]] She nods.",
		"",
		"ELENA",
		"[[Note inside",
		"dialogue block]]",
		"We are clear."
	])
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(src)
	var note_tokens: Array[Dictionary] = []
	var dlg_tokens: Array[Dictionary] = []
	for tok: Dictionary in tokens:
		var tt: String = str(tok.get("type", ""))
		if tt == "note":
			note_tokens.append(tok)
		elif tt == "dialogue":
			dlg_tokens.append(tok)

	_check(
		note_tokens.size() == 2
		and str(note_tokens[0].get("text", "")).contains("Standalone multiline note line 1")
		and str(note_tokens[0].get("text", "")).contains("Standalone multiline note line 2")
		and str(note_tokens[1].get("text", "")).contains("Note inside"),
		"AST emits note tokens for standalone multi-line [[...]] notes"
	)
	_check(
		dlg_tokens.size() == 1 and str(dlg_tokens[0].get("text", "")) == "We are clear.",
		"Multi-line note inside dialogue block keeps following line as dialogue"
	)

	var bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(src)
	_check(
		bb.contains("[color=#6EE7B7][lb][lb]Standalone multiline note line 1")
		and bb.contains("[color=#6EE7B7][lb][lb]Inline note spanning two lines]]")
		and not bb.contains("[[Inline note"),
		"BBCode preview renders multi-line standalone and inline notes without leaking raw brackets"
	)

	var proj: Dictionary = _make_project_with_script(src)
	var html: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	_check(
		not html.contains("Standalone multiline note")
		and not html.contains("Inline note")
		and not html.contains("Note inside")
		and not html.contains("[[")
		and not html.contains("]]")
		and html.contains("Elena checks the console.")
		and html.contains("She nods.")
		and html.contains("We are clear."),
		"Printable HTML omits multi-line standalone and inline notes without leaking brackets"
	)

	var pdf_els: Array[Dictionary] = PaginatorCls.parse_fountain_elements(src, {"include_notes": false})
	var pdf_joined: String = JSON.stringify(pdf_els)
	_check(
		not pdf_joined.contains("Standalone multiline note")
		and not pdf_joined.contains("Inline note")
		and not pdf_joined.contains("Note inside")
		and pdf_joined.contains("We are clear."),
		"PDF paginator omits multi-line notes when include_notes=false"
	)

	var fdx: String = FdxCodecCls.export_fountain_to_fdx(src, {"title": "Notes"})
	_check(
		fdx.contains("<ScriptNote>")
		and fdx.contains("Standalone multiline note line 1")
		and not fdx.contains("Type=\"Action\"><Text>Standalone multiline note"),
		"FDX emits standalone multi-line notes as ScriptNote rather than leaking into Action"
	)

	var json_d: Dictionary = ScreenplayModelCls.export_project_json_dict(proj, "", "en")
	var beats: Array = json_d.get("beats", [])
	var beat0: Dictionary = beats[0]
	var dlg_arr: Array = beat0.get("dialogue", [])
	var blocks_arr: Array = beat0.get("blocks", [])
	var leaked_action: bool = false
	for blk: Dictionary in blocks_arr:
		if str(blk.get("type", "")) == "action" and str(blk.get("text", "")).contains("Standalone multiline"):
			leaked_action = true
	_check(
		not leaked_action
		and dlg_arr.size() == 1
		and str((dlg_arr[0] as Dictionary).get("line", "")) == "We are clear.",
		"JSON export keeps multi-line notes out of action and dialogue body text"
	)


func _test_scene_numbers_all_formats() -> void:
	var src: String = "\n".join([
		"INT. BUNKER - NIGHT #1A#",
		"",
		"Rain hammers the door.",
		"",
		".FLASHBACK - ROOFTOP #2B#",
		"",
		"Thunder rolls."
	])
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(src)
	var headings: Array[Dictionary] = []
	for tok: Dictionary in tokens:
		if str(tok.get("type", "")) == "scene_heading":
			headings.append(tok)
	_check(
		headings.size() == 2
		and str(headings[0].get("text", "")) == "INT. BUNKER - NIGHT"
		and str(headings[0].get("scene_number", "")) == "1A"
		and str(headings[1].get("text", "")) == "FLASHBACK - ROOFTOP"
		and str(headings[1].get("scene_number", "")) == "2B",
		"AST scene_heading tokens expose clean text and extracted scene_number"
	)

	_check(
		not FdxCodecCls.new().has_method(&"_split_fountain_scene_number")
		and not PaginatorCls.new().has_method(&"_parse_scene_heading"),
		"Duplicated scene-number parsers are removed from FdxCodec and ScreenplayPaginator"
	)

	var bb: String = ScreenplayModelCls.parse_fountain_to_bbcode(src)
	_check(
		bb.contains("[b][color=#60A5FA]INT. BUNKER - NIGHT[/color][/b]")
		and not bb.contains("#1A#")
		and not bb.contains("#2B#"),
		"BBCode preview renders clean scene headings without raw #1A# markers"
	)

	var proj: Dictionary = _make_project_with_script(src)
	var html: String = ScreenplayModelCls.export_project_printable_html(proj, "", "en")
	_check(
		html.contains("<p class=\"scene-heading\">INT. BUNKER - NIGHT</p>")
		and not html.contains("#1A#")
		and not html.contains("#2B#"),
		"Printable HTML renders clean scene headings without raw #1A# markers"
	)

	var fdx: String = FdxCodecCls.export_fountain_to_fdx(src, {"title": "Scenes"})
	_check(
		fdx.contains("<Paragraph Type=\"Scene Heading\" Number=\"1A\"><Text>INT. BUNKER - NIGHT</Text></Paragraph>")
		and fdx.contains("<Paragraph Type=\"Scene Heading\" Number=\"2B\"><Text>FLASHBACK - ROOFTOP</Text></Paragraph>"),
		"FDX emits Number attributes from AST scene_number with clean heading text"
	)

	var pdf_els: Array[Dictionary] = PaginatorCls.parse_fountain_elements(src, {})
	_check(
		str(pdf_els[0].get("text", "")) == "INT. BUNKER - NIGHT"
		and str(pdf_els[0].get("scene_number", "")) == "1A"
		and str(pdf_els[2].get("text", "")) == "FLASHBACK - ROOFTOP"
		and str(pdf_els[2].get("scene_number", "")) == "2B",
		"ScreenplayPaginator reads clean heading text and scene_number from AST"
	)

	var blocks: Array[Dictionary] = ScreenplayModelCls.parse_fountain_blocks(src)
	_check(
		str(blocks[0].get("text", "")) == "INT. BUNKER - NIGHT"
		and str(blocks[0].get("scene_number", "")) == "1A",
		"ScreenplayModel.parse_fountain_blocks exposes clean heading text and scene_number"
	)

	var csv: String = ScreenplayModelCls.export_project_csv(proj, "", "en")
	_check(
		csv.contains("scene_heading,,,INT. BUNKER - NIGHT,")
		and not csv.contains("#1A#")
		and csv.contains(",false,1A\r\n"),
		"CSV export emits clean heading text and preserves scene_number column"
	)

	var nem_blocks: Array[Dictionary] = NarrativeExportModelCls.parse_fountain_blocks(src)
	_check(
		str(nem_blocks[0].get("text", "")) == "INT. BUNKER - NIGHT"
		and str(nem_blocks[0].get("scene_number", "")) == "1A",
		"NarrativeExportModel.parse_fountain_blocks exposes clean heading text and scene_number"
	)


func _test_dual_dialogue_propagation() -> void:
	var src: String = "\n".join([
		"INT. CONTROL ROOM - NIGHT #5#",
		"",
		"ALICE",
		"(urgently)",
		"Cut the power!",
		"",
		"BOB ^",
		"(shouting)",
		"Wait for my signal!"
	])
	var blocks: Array[Dictionary] = ScreenplayModelCls.parse_fountain_blocks(src)
	var dlg_blocks: Array[Dictionary] = []
	for b: Dictionary in blocks:
		if str(b.get("type", "")) == "dialogue":
			dlg_blocks.append(b)
	_check(
		dlg_blocks.size() == 2
		and str(dlg_blocks[0].get("character", "")) == "ALICE"
		and not bool(dlg_blocks[0].get("dual", false))
		and str(dlg_blocks[1].get("character", "")) == "BOB"
		and bool(dlg_blocks[1].get("dual", false)),
		"parse_fountain_blocks preserves dual flag on dialogue blocks"
	)

	var proj: Dictionary = _make_project_with_script(src)
	var json_d: Dictionary = ScreenplayModelCls.export_project_json_dict(proj, "", "en")
	var beat0: Dictionary = (json_d.get("beats", []) as Array)[0]
	var dlg_arr: Array = beat0.get("dialogue", [])
	_check(
		dlg_arr.size() == 2
		and not bool((dlg_arr[0] as Dictionary).get("dual", false))
		and bool((dlg_arr[1] as Dictionary).get("dual", false)),
		"export_project_json_dict preserves dual flag in dialogue array"
	)

	var csv: String = ScreenplayModelCls.export_project_csv(proj, "", "en")
	_check(
		csv.contains("dialogue,ALICE,(urgently),Cut the power!,")
		and csv.contains(",false,\r\n")
		and csv.contains("dialogue,BOB,(shouting),Wait for my signal!,")
		and csv.contains(",true,\r\n"),
		"export_project_csv preserves dual flag column for dual dialogue rows"
	)

	var nem_blocks: Array[Dictionary] = NarrativeExportModelCls.parse_fountain_blocks(src)
	var bob_char_dual: bool = false
	var bob_paren_dual: bool = false
	var bob_dlg_dual: bool = false
	var alice_dlg_dual: bool = true
	for nb: Dictionary in nem_blocks:
		var bt: String = str(nb.get("type", ""))
		var bch: String = str(nb.get("character", ""))
		var btxt: String = str(nb.get("text", ""))
		if bt == "character" and btxt == "BOB":
			bob_char_dual = bool(nb.get("dual", false))
		elif bt == "parenthetical" and bch == "BOB":
			bob_paren_dual = bool(nb.get("dual", false))
		elif bt == "dialogue" and bch == "BOB":
			bob_dlg_dual = bool(nb.get("dual", false))
		elif bt == "dialogue" and bch == "ALICE":
			alice_dlg_dual = bool(nb.get("dual", false))
	_check(
		bob_char_dual and bob_paren_dual and bob_dlg_dual and not alice_dlg_dual,
		"NarrativeExportModel.parse_fountain_blocks preserves dual flag on character, parenthetical, and dialogue"
	)
