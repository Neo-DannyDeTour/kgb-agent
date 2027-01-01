## Standalone test suite for ScreenplayPaginator, PdfWriter, DataStore.export_binary_file, and UI.
extends SceneTree

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all_tests()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)


func _run_all_tests() -> void:
	var paginator_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/screenplay_paginator.gd"
	) as GDScript
	var pdf_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/pdf_writer.gd"
	) as GDScript
	var model_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/screenplay_model.gd"
	) as GDScript
	_check(paginator_cls != null and pdf_cls != null and model_cls != null, "Load PDF modules")
	if paginator_cls != null and pdf_cls != null and model_cls != null:
		_test_fountain_parsing(paginator_cls)
		_test_geometry_and_numbering(paginator_cls)
		_test_orphan_protection(paginator_cls)
		_test_dialogue_splitting(paginator_cls)
		_test_special_fountain_elements(paginator_cls)
		_test_note_and_synopsis_toggles(paginator_cls)
		_test_paginator_no_redundant_copies(paginator_cls)
		_test_ast_emphasis_boneyard_and_pdf_runs(model_cls, paginator_cls, pdf_cls)
		_test_lowercase_cue_extensions_unified(paginator_cls)
		_test_title_page_all_eight_fields(paginator_cls)
		_test_inline_note_stripping_all_elements(paginator_cls)
		_test_long_contd_cue_wrapping(paginator_cls)
		_test_multipage_dual_dialogue(paginator_cls)
		_test_tall_title_page_reflow_and_overflow(paginator_cls)
		_test_outline_only_synopsis_pdf(model_cls)
		_test_pdf_binary_en_and_ru(model_cls)
		_test_datastore_binary_export(model_cls)
		_test_performance_120_pages(paginator_cls, pdf_cls)
		await _test_async_pdf_export(model_cls, pdf_cls)
		await _test_concurrent_worker_pdf_and_ast_stress(model_cls, paginator_cls, pdf_cls)
		await _test_screenplay_tab_ui()
	print("SCREENPLAY PDF TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_fountain_parsing(paginator_cls: GDScript) -> void:
	var sample: String = "\n".join([
		"INT. BUNKER - NIGHT #1A#",
		"",
		"Rain hammers the steel door. [[Check lighting]]",
		"",
		"= Elena inspects the cipher machine.",
		"",
		"ELENA",
		"(whispering)",
		"Did anyone follow you?",
		"",
		"ALEX ^",
		"Not a soul.",
		"",
		">THE END<",
		"",
		"CUT TO:",
		"",
		"==="
	])
	var els_off: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", sample, {"include_notes": false}
	)
	var types_off: Array[String] = []
	for el: Dictionary in els_off:
		types_off.append(str(el.get("type", "")))
	_check(types_off.has("scene_heading"), "Parses scene_heading")
	_check(str(els_off[0].get("scene_number", "")) == "1A", "Extracts explicit #1A# scene number")
	_check(
		str(els_off[0].get("text", "")) == "INT. BUNKER - NIGHT",
		"Strips #1A# from scene heading text"
	)
	_check(types_off.has("dual_dialogue"), "Merges ^ character cue into dual_dialogue")
	_check(types_off.has("centered"), "Parses >text< centered line")
	_check(types_off.has("transition"), "Parses CUT TO: transition")
	_check(types_off.has("page_break"), "Parses === page break")
	_check(not types_off.has("synopsis"), "Strips = synopsis when notes off")
	_check(
		not str(els_off[1].get("text", "")).contains("[["),
		"Strips inline [[notes]] when notes off"
	)


func _test_geometry_and_numbering(paginator_cls: GDScript) -> void:
	var script_txt: String = "\n".join([
		"INT. OFFICE - DAY #1A#",
		"",
		"A quiet desk with a glowing terminal.",
		"",
		"DETECTIVE",
		"(sighing)",
		"We need the dossier before midnight.",
		"",
		"CUT TO:",
		"",
		"===",
		"",
		"EXT. ROOFTOP - NIGHT",
		"",
		"Wind howls across the city skyline."
	])
	var els: Array[Dictionary] = paginator_cls.call(&"parse_fountain_elements", script_txt, {})
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els,
		{"title": "Cold Signal", "credit": "Written by", "author": "A. Writer", "draft_date": "2026"},
		{"include_title_page": true, "include_scene_numbers": true}
	)
	_check(pages.size() == 3, "Title page + 2 script pages created (got %d)" % pages.size())
	_check(bool(pages[0].get("is_title_page", false)), "Page 0 is title page")
	_check(not bool(pages[0].get("show_page_number", true)), "Title page has no page number")
	_check(not bool(pages[1].get("show_page_number", true)), "Script page 1 suppresses page number")
	_check(bool(pages[2].get("show_page_number", false)), "Script page 2 shows page number")

	var p1_items: Array[Dictionary] = pages[1].get("items", [])
	var found_kinds: Dictionary = {}
	for item: Dictionary in p1_items:
		found_kinds[str(item.get("kind", ""))] = item
	_check(not found_kinds.has("page_number"), "Page 1 has no page_number item")
	_check(
		is_equal_approx(float((found_kinds.get("action", {}) as Dictionary).get("x", 0.0)), 108.0),
		"Action starts at 1.5in (108pt)"
	)
	_check(
		is_equal_approx(float((found_kinds.get("character", {}) as Dictionary).get("x", 0.0)), 266.4),
		"Character cue starts at 3.7in (266.4pt)"
	)
	_check(
		is_equal_approx(
			float((found_kinds.get("parenthetical", {}) as Dictionary).get("x", 0.0)), 223.2
		),
		"Parenthetical starts at 3.1in (223.2pt)"
	)
	_check(
		is_equal_approx(float((found_kinds.get("dialogue", {}) as Dictionary).get("x", 0.0)), 180.0),
		"Dialogue starts at 2.5in (180pt)"
	)
	_check(
		is_equal_approx(
			float((found_kinds.get("scene_number_left", {}) as Dictionary).get("x", 0.0)), 54.0
		) and str((found_kinds.get("scene_number_left", {}) as Dictionary).get("text", "")) == "1A",
		"Left margin scene number 1A at 0.75in (54pt)"
	)
	_check(
		is_equal_approx(
			float((found_kinds.get("scene_number_right", {}) as Dictionary).get("x", 0.0)), 558.0
		) and str((found_kinds.get("scene_number_right", {}) as Dictionary).get("text", "")) == "1A",
		"Right margin scene number 1A at 7.75in (558pt)"
	)
	var tr_item: Dictionary = found_kinds.get("transition", {})
	var tr_len: float = float(str(tr_item.get("text", "")).length())
	var tr_right: float = float(tr_item.get("x", 0.0)) + tr_len * 7.2
	_check(is_equal_approx(tr_right, 540.0), "Transition right-aligned to 7.5in (540pt)")

	var p2_items: Array[Dictionary] = pages[2].get("items", [])
	var p2_num: String = ""
	var p2_scene_left: String = ""
	for item: Dictionary in p2_items:
		if str(item.get("kind", "")) == "page_number":
			p2_num = str(item.get("text", ""))
		if str(item.get("kind", "")) == "scene_number_left":
			p2_scene_left = str(item.get("text", ""))
	_check(p2_num == "2.", "Page 2 prints '2.' top-right header")
	_check(p2_scene_left == "1", "Auto-numbered scene gets sequential scene number '1'")


func _test_orphan_protection(paginator_cls: GDScript) -> void:
	var lines: Array[String] = []
	for i: int in range(26):
		lines.append("Action beat number %d fills the first page steadily." % i)
		lines.append("")
	lines.append("INT. VAULT - NIGHT")
	lines.append("")
	lines.append("The vault door groans open.")
	var els: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", "\n".join(lines), {}
	)
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els, {}, {"include_title_page": false}
	)
	_check(pages.size() >= 2, "Orphan test spans 2 pages")
	var p1_items: Array[Dictionary] = pages[0].get("items", [])
	var last_p1_kind: String = str(p1_items[p1_items.size() - 1].get("kind", ""))
	_check(last_p1_kind != "scene_heading", "Scene heading does not orphan at bottom of page 1")

	var p2_items: Array[Dictionary] = pages[1].get("items", [])
	var first_p2_kind: String = str(p2_items[0].get("kind", ""))
	_check(first_p2_kind == "scene_heading", "Protected scene heading starts top of page 2")


func _test_dialogue_splitting(paginator_cls: GDScript) -> void:
	var lines: Array[String] = []
	for i: int in range(22):
		lines.append("Setup action paragraph %d." % i)
		lines.append("")
	lines.append("MONOLOGUER")
	lines.append("(calmly)")
	var long_speech: Array[String] = []
	for j: int in range(24):
		long_speech.append(
			"Sentence %d explains the entire conspiracy in measured detail across the room." % j
		)
	lines.append(" ".join(long_speech))
	var els: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", "\n".join(lines), {}
	)
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els, {}, {"include_title_page": false}
	)
	_check(pages.size() >= 2, "Long dialogue splits across pages")
	var p1_has_more: bool = false
	for item: Dictionary in (pages[0].get("items", []) as Array[Dictionary]):
		if str(item.get("kind", "")) == "more" and str(item.get("text", "")) == "(MORE)":
			p1_has_more = true
	var p2_first_char: String = ""
	for item: Dictionary in (pages[1].get("items", []) as Array[Dictionary]):
		if str(item.get("kind", "")) == "character":
			p2_first_char = str(item.get("text", ""))
			break
	_check(p1_has_more, "Split dialogue emits (MORE) at bottom of first page")
	_check(
		p2_first_char == "MONOLOGUER (CONT'D)",
		"Split dialogue emits CHARACTER (CONT'D) at top of next page (got '%s')" % p2_first_char
	)


func _test_special_fountain_elements(paginator_cls: GDScript) -> void:
	var script_txt: String = "\n".join([
		">CENTERED TITLE CARD<",
		"",
		"ALICE",
		"We leave at dawn.",
		"",
		"BOB ^",
		"No, we leave now!",
		"",
		"===",
		"",
		"After page break."
	])
	var els: Array[Dictionary] = paginator_cls.call(&"parse_fountain_elements", script_txt, {})
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els, {}, {"include_title_page": false}
	)
	_check(pages.size() == 2, "=== page break forces second page")
	var p1_items: Array[Dictionary] = pages[0].get("items", [])
	var centered_x: float = 0.0
	var left_char_y: float = -1.0
	var right_char_y: float = -1.0
	var left_char_x: float = 0.0
	var right_char_x: float = 0.0
	for item: Dictionary in p1_items:
		var k: String = str(item.get("kind", ""))
		if k == "centered":
			centered_x = float(item.get("x", 0.0))
		elif k == "dual_character":
			if left_char_y < 0.0:
				left_char_y = float(item.get("y", 0.0))
				left_char_x = float(item.get("x", 0.0))
			else:
				right_char_y = float(item.get("y", 0.0))
				right_char_x = float(item.get("x", 0.0))
	_check(centered_x > 108.0 and centered_x < 400.0, ">text< centered horizontally")
	_check(
		is_equal_approx(left_char_y, right_char_y) and right_char_x > left_char_x + 150.0,
		"^ dual dialogue renders side by side on the same baseline"
	)


func _test_note_and_synopsis_toggles(paginator_cls: GDScript) -> void:
	var script_txt: String = "\n".join([
		"INT. LAB - DAY",
		"",
		"= Synopsis of the lab discovery.",
		"",
		"[[Standalone draft note]]",
		"",
		"Elena opens the drawer. [[Inline note here]]"
	])
	var els_off: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", script_txt, {"include_notes": false}
	)
	var pages_off: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_off, {}, {"include_title_page": false}
	)
	var all_off_txt: String = _collect_page_text(pages_off)
	_check(
		not all_off_txt.contains("Synopsis") and not all_off_txt.contains("draft note")
		and not all_off_txt.contains("Inline note"),
		"Notes OFF strips all [[notes]] and = synopses"
	)

	var els_on: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", script_txt, {"include_notes": true}
	)
	var pages_on: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_on, {}, {"include_title_page": false}
	)
	var all_on_txt: String = _collect_page_text(pages_on)
	_check(
		all_on_txt.contains("Synopsis of the lab discovery.")
		and all_on_txt.contains("Standalone draft note")
		and all_on_txt.contains("Inline note here"),
		"Notes ON includes [[notes]] and = synopses"
	)


func _test_ast_emphasis_boneyard_and_pdf_runs(
	model_cls: GDScript,
	paginator_cls: GDScript,
	pdf_cls: GDScript
) -> void:
	var script_txt: String = "\n".join([
		"/* Hidden multi-line",
		"boneyard comment */",
		"",
		"# Act One Section Heading",
		"",
		"INT. ARCHIVE - NIGHT",
		"",
		"!FORCED ACTION WITH ***bold italic***, **bold**, *italic*, _underline_, and \\*literal\\*.",
		"",
		"~A haunting melody echoes /* inline boneyard */ down the hall.",
		"",
		"ЕЛЕНА",
		"Это ***жирный курсив*** и _подчёркнутый текст_ с \\_символом\\_."
	])
	var els: Array[Dictionary] = paginator_cls.call(&"parse_fountain_elements", script_txt, {})
	var el_types: Array[String] = []
	for el: Dictionary in els:
		el_types.append(str(el.get("type", "")))
	_check(el_types.has("scene_heading"), "AST adapter parses scene_heading")
	_check(el_types.has("action"), "AST adapter parses !Forced action as action")
	_check(el_types.has("lyric"), "AST adapter parses ~Lyric as lyric")
	_check(not el_types.has("section"), "AST adapter strips # Section heading")
	_check(not el_types.has("boneyard"), "AST adapter strips /* boneyard */")

	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els, {}, {"include_title_page": false}
	)
	var all_text: String = _collect_page_text(pages)
	var flat_text: String = all_text.replace("\n", " ")
	_check(not all_text.contains("boneyard"), "No boneyard text leaks into paginated pages")
	_check(not all_text.contains("Act One Section"), "No # Section text leaks into paginated pages")
	_check(not all_text.contains("!FORCED"), "Leading ! stripped from forced action")
	_check(not all_text.contains("~A haunting"), "Leading ~ stripped from lyric")
	_check(
		flat_text.contains("FORCED ACTION WITH bold italic, bold, italic, underline, and *literal*."),
		"Inline emphasis delimiters stripped and \\*literal\\* preserved"
	)
	_check(
		flat_text.contains("жирный курсив") and flat_text.contains("подчёркнутый текст")
		and flat_text.contains("_символом_"),
		"Russian Cyrillic inline emphasis and escaped \\_ preserved"
	)

	var saw_bold_italic: bool = false
	var saw_bold: bool = false
	var saw_italic: bool = false
	var saw_underline: bool = false
	var saw_lyric_italic: bool = false
	for item: Dictionary in (pages[0].get("items", []) as Array[Dictionary]):
		if str(item.get("kind", "")) == "lyric" and str(item.get("font", "")) == "italic":
			saw_lyric_italic = true
		var runs_var: Variant = item.get("runs")
		if runs_var is Array:
			for r_var: Variant in (runs_var as Array):
				var r: Dictionary = r_var
				var rf: String = str(r.get("font", ""))
				if rf == "bold_italic":
					saw_bold_italic = true
				elif rf == "bold":
					saw_bold = true
				elif rf == "italic":
					saw_italic = true
				if bool(r.get("underline", false)):
					saw_underline = true
	_check(
		saw_bold_italic and saw_bold and saw_italic,
		"Paginated runs include bold_italic, bold, italic"
	)
	_check(saw_underline, "Paginated runs preserve underline flag")
	_check(saw_lyric_italic, "Lyric element renders in italic")

	var runs_test: Array[Dictionary] = model_cls.call(
		&"parse_inline_emphasis_runs", "**word1** _underlined phrase here_ *word2*"
	)
	var wrapped_runs: Array[Array] = paginator_cls.call(&"wrap_styled_runs", runs_test, 18)
	_check(wrapped_runs.size() >= 2, "wrap_styled_runs wraps by visible character count")
	var max_vis: int = 0
	for wline: Array in wrapped_runs:
		var vis_len: int = 0
		for wr: Dictionary in wline:
			vis_len += str(wr.get("text", "")).length()
		max_vis = maxi(max_vis, vis_len)
	_check(max_vis <= 18, "wrap_styled_runs respects max_chars visible width (%d <= 18)" % max_vis)

	var styled_pdf: PackedByteArray = pdf_cls.call(&"build_pdf", pages, {"title": "Styled"})
	_verify_pdf_bytes(styled_pdf, "Styled Emphasis PDF")
	_check(
		_bytes_contain_ascii(styled_pdf, "LiberationMono-BoldItalic"),
		"Styled PDF embeds LiberationMono-BoldItalic when bold_italic run is present"
	)

	var plain_els: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", "INT. ROOM - DAY\n\nPlain action only.", {}
	)
	var plain_pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", plain_els, {}, {"include_title_page": false}
	)
	var plain_pdf: PackedByteArray = pdf_cls.call(&"build_pdf", plain_pages, {"title": "Plain"})
	_check(
		not _bytes_contain_ascii(plain_pdf, "LiberationMono-BoldItalic"),
		"Plain PDF omits LiberationMono-BoldItalic when unused (zero overhead)"
	)

	var font_records: Dictionary = {
		"regular": pdf_cls.call(&"_load_font_data", "regular"),
		"bold": pdf_cls.call(&"_load_font_data", "bold"),
		"italic": pdf_cls.call(&"_load_font_data", "italic"),
		"bold_italic": pdf_cls.call(&"_load_font_data", "bold_italic")
	}
	var font_aliases: Dictionary = {
		"regular": "F1", "bold": "F2", "italic": "F3", "bold_italic": "F4"
	}
	var used_gids: Dictionary = {"regular": {}, "bold": {}, "italic": {}, "bold_italic": {}}
	var raw_stream: PackedByteArray = pdf_cls.call(
		&"_build_page_content_stream", pages[0], font_records, font_aliases, used_gids
	)
	var stream_txt: String = raw_stream.get_string_from_utf8()
	_check(
		stream_txt.contains("0.75 w") and stream_txt.contains(" l S Q"),
		"PDF content stream emits underline stroke operators for underlined runs"
	)
	var styled_file: FileAccess = FileAccess.open(
		"/tmp/sample_styled_screenplay.pdf", FileAccess.WRITE
	)
	if styled_file != null:
		styled_file.store_buffer(styled_pdf)
		styled_file.close()


func _test_lowercase_cue_extensions_unified(paginator_cls: GDScript) -> void:
	var script_txt: String = "\n".join([
		"/* Boneyard note should disappear */",
		"",
		"INT. OFFICE - NIGHT",
		"",
		"IVAN (cont'd)",
		"We already checked the cipher.",
		"",
		"ELENA (v.o.)",
		"Check it again."
	])
	var els: Array[Dictionary] = paginator_cls.call(&"parse_fountain_elements", script_txt, {})
	var dlg_chars: Array[String] = []
	for el: Dictionary in els:
		if str(el.get("type", "")) == "dialogue_group":
			dlg_chars.append(str(el.get("character", "")))
	_check(
		dlg_chars.has("IVAN (cont'd)") and dlg_chars.has("ELENA (v.o.)"),
		"ScreenplayPaginator classifies lowercase cue extensions as dialogue_group"
	)

	var nem_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_export_model.gd"
	) as GDScript
	_check(nem_cls != null, "Load NarrativeExportModel")
	if nem_cls != null:
		var blocks: Array[Dictionary] = nem_cls.call(&"parse_fountain_blocks", script_txt)
		var dlg_speakers: Array[String] = []
		var leaked_boneyard: bool = false
		for blk: Dictionary in blocks:
			if str(blk.get("text", "")).contains("Boneyard"):
				leaked_boneyard = true
			if str(blk.get("type", "")) == "dialogue":
				dlg_speakers.append(str(blk.get("character", "")))
		_check(
			dlg_speakers.has("IVAN (cont'd)") and dlg_speakers.has("ELENA (v.o.)"),
			"NarrativeExportModel classifies lowercase cue extensions as dialogue with speaker"
		)
		_check(not leaked_boneyard, "NarrativeExportModel strips /* boneyard */ comments")


func _test_title_page_all_eight_fields(paginator_cls: GDScript) -> void:
	var tp: Dictionary = {
		"title": "COLD SIGNAL",
		"credit": "Written by",
		"author": "Jane Doe",
		"source": "Based on the Cold War archives",
		"draft_date": "December 25, 2026",
		"contact": "agent@example.com\n+1-555-0100",
		"copyright": "Copyright 2026 KGB Agent Studio",
		"notes": "Production draft with full metadata"
	}
	var empty_els: Array[Dictionary] = []
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", empty_els, tp, {"include_title_page": true}
	)
	_check(pages.size() >= 1 and bool(pages[0].get("is_title_page", false)), "Title page generated")
	var tp_items: Array[Dictionary] = pages[0].get("items", [])
	var tp_text: String = _collect_page_text([pages[0]])
	for expected: String in [
		"COLD SIGNAL", "Written by", "Jane Doe", "Based on the Cold War archives",
		"December 25, 2026", "agent@example.com", "Copyright 2026 KGB Agent Studio",
		"Production draft with full metadata"
	]:
		_check(tp_text.contains(expected), "Title page contains '%s'" % expected)
	var ys: Array[float] = []
	for item: Dictionary in tp_items:
		ys.append(float(item.get("y", 0.0)))
	ys.sort()
	var overlaps: bool = false
	for i: int in range(1, ys.size()):
		if ys[i] - ys[i - 1] < 11.9:
			overlaps = true
			break
	_check(not overlaps, "All 8 title page fields render with non-overlapping Y baselines")


func _test_inline_note_stripping_all_elements(paginator_cls: GDScript) -> void:
	var sample: String = "\n".join([
		"INT. BUNKER - NIGHT [[check lighting]] #1A#",
		"",
		"EXT. HARBOR - DAWN #2B# [[drone shot]]",
		"",
		".[[only a note heading]]",
		"",
		"ELENA [[CAST NOTE]]",
		"(whispering [[check mic]])",
		"([[only note paren]])",
		"Keep your voice down.",
		"",
		">CUT TO: [[editor note]]",
		"",
		">[[only note transition]]"
	])
	var els_off: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", sample, {"include_notes": false}
	)
	var sh_list: Array[Dictionary] = []
	var tr_list: Array[Dictionary] = []
	var dlg_list: Array[Dictionary] = []
	for el: Dictionary in els_off:
		var t: String = str(el.get("type", ""))
		if t == "scene_heading":
			sh_list.append(el)
		elif t == "transition":
			tr_list.append(el)
		elif t == "dialogue_group":
			dlg_list.append(el)
	_check(
		sh_list.size() == 2
		and str(sh_list[0].get("text", "")) == "INT. BUNKER - NIGHT"
		and str(sh_list[0].get("scene_number", "")) == "1A"
		and str(sh_list[1].get("text", "")) == "EXT. HARBOR - DAWN"
		and str(sh_list[1].get("scene_number", "")) == "2B",
		"Scene headings strip inline [[notes]], preserve #scene_number#, and omit empty headings"
	)
	_check(
		tr_list.size() == 1 and str(tr_list[0].get("text", "")) == "CUT TO:",
		"Transitions strip inline [[notes]] and omit empty transitions"
	)
	var char_ok: bool = dlg_list.size() == 1 and str(dlg_list[0].get("character", "")) == "ELENA"
	var paren_texts: Array[String] = []
	if dlg_list.size() == 1:
		var parts: Array = dlg_list[0].get("parts", [])
		for p_var: Variant in parts:
			var p: Dictionary = p_var
			if str(p.get("kind", "")) == "parenthetical":
				paren_texts.append(str(p.get("text", "")))
	_check(char_ok, "Character cues strip inline [[notes]] when include_notes is false")
	_check(
		paren_texts.size() == 1 and paren_texts[0] == "(whispering)",
		"In-dialogue parentheticals strip inline [[notes]] and omit empty parentheticals"
	)
	var pages_off: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_off, {}, {"include_title_page": false}
	)
	var full_txt: String = _collect_page_text(pages_off)
	_check(
		not full_txt.contains("[[") and not full_txt.contains("check lighting")
		and not full_txt.contains("drone shot") and not full_txt.contains("CAST NOTE")
		and not full_txt.contains("check mic") and not full_txt.contains("editor note"),
		"Paginated production script leaks zero inline [[notes]] across all element types"
	)
	var els_on: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", sample, {"include_notes": true}
	)
	var pages_on: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_on, {}, {"include_title_page": false}
	)
	var full_on_txt: String = _collect_page_text(pages_on).replace("\n", " ")
	_check(
		full_on_txt.contains("[[CHECK LIGHTING]]") and full_on_txt.contains("[[CAST NOTE]]")
		and full_on_txt.contains("[[check mic]]") and full_on_txt.contains("[[EDITOR NOTE]]"),
		"Setting include_notes=true preserves inline [[notes]] across all element types"
	)


func _test_long_contd_cue_wrapping(paginator_cls: GDScript) -> void:
	var long_char: String = "SENIOR COUNTERINTELLIGENCE OFFICER (V.O.)"
	var lines: Array[String] = []
	for i: int in range(22):
		lines.append("Setup action paragraph %d." % i)
		lines.append("")
	lines.append(long_char)
	var speech: Array[String] = []
	for j: int in range(24):
		speech.append("Detailed briefing line %d covering all frequencies and cipher keys." % j)
	lines.append(" ".join(speech))
	var els: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", "\n".join(lines), {}
	)
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els, {}, {"include_title_page": false}
	)
	_check(pages.size() >= 2, "Long-cue dialogue splits across pages")
	var content_right: float = float(paginator_cls.get(&"CONTENT_RIGHT_PT"))
	var char_w: float = float(paginator_cls.get(&"CHAR_WIDTH_PT"))
	var max_right_seen: float = 0.0
	var p2_char_lines: Array[String] = []
	for p_i: int in range(pages.size()):
		for item: Dictionary in (pages[p_i].get("items", []) as Array[Dictionary]):
			var kind: String = str(item.get("kind", ""))
			if kind == "scene_number_left" or kind == "scene_number_right":
				continue
			var right_edge: float = float(item.get("x", 0.0)) + float(
				str(item.get("text", "")).length()
			) * char_w
			max_right_seen = maxf(max_right_seen, right_edge)
			if p_i == 1 and kind == "character":
				p2_char_lines.append(str(item.get("text", "")))
	_check(
		max_right_seen <= content_right + 0.01,
		"Wrapped (CONT'D) cue stays within CONTENT_RIGHT_PT (%.1f <= %.1f)"
		% [max_right_seen, content_right]
	)
	var joined_p2_char: String = " ".join(p2_char_lines)
	_check(
		p2_char_lines.size() >= 2 and joined_p2_char.contains("(CONT'D)"),
		"Long (CONT'D) cue wraps across multiple character lines (got %d lines)" % p2_char_lines.size()
	)


func _test_multipage_dual_dialogue(paginator_cls: GDScript) -> void:
	var content_right: float = float(paginator_cls.get(&"CONTENT_RIGHT_PT"))
	var char_w: float = float(paginator_cls.get(&"CHAR_WIDTH_PT"))
	var dual_char_max: int = int(paginator_cls.get(&"DUAL_CHAR_CHARS"))

	# 1. Both columns taller than 54 lines, with long character names and mid-speech parenthetical.
	var left_lines: Array[String] = []
	var right_lines: Array[String] = []
	for i: int in range(36):
		left_lines.append("Left column statement number %d continues across the dual block." % i)
		right_lines.append("Right column rebuttal number %d overlaps in real time." % i)
	var both_tall_script: String = "\n".join([
		"COMMANDER VALENTINA",
		" ".join(left_lines),
		"",
		"OPERATIVE ALEXANDER ^",
		" ".join(right_lines)
	])
	var els_both: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", both_tall_script, {}
	)
	var pages_both: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_both, {}, {"include_title_page": false}
	)
	_check(
		pages_both.size() >= 2,
		"Tall dual-dialogue block paginates across multiple pages (got %d)" % pages_both.size()
	)
	var p1_more_xs: Array[float] = []
	var p2_contd_texts: Array[String] = []
	var all_within_right: bool = true
	var dual_char_within_limit: bool = true
	for p_i: int in range(pages_both.size()):
		for item: Dictionary in (pages_both[p_i].get("items", []) as Array[Dictionary]):
			var kind: String = str(item.get("kind", ""))
			var txt: String = str(item.get("text", ""))
			var x_pt: float = float(item.get("x", 0.0))
			if x_pt + float(txt.length()) * char_w > content_right + 0.01:
				all_within_right = false
			if p_i == 0 and kind == "dual_more" and txt == "(MORE)":
				p1_more_xs.append(x_pt)
			if p_i == 1 and kind == "dual_character":
				p2_contd_texts.append(txt)
				if txt.length() > dual_char_max:
					dual_char_within_limit = false
	var p2_char_joined: String = " ".join(p2_contd_texts)
	_check(
		p1_more_xs.size() == 2,
		"Both continuing dual columns emit (MORE) on page 1 (got %d)" % p1_more_xs.size()
	)
	_check(
		p2_char_joined.contains("VALENTINA") and p2_char_joined.contains("ALEXANDER")
		and p2_char_joined.contains("(CONT'D)") and dual_char_within_limit,
		"Both continuing dual columns repeat wrapped (CONT'D) cues within DUAL_CHAR_CHARS"
	)
	_check(all_within_right, "All multi-page dual-dialogue items stay within CONTENT_RIGHT_PT")

	# 2. Asymmetric tall dual dialogue: left finishes on page 1, right continues onto page 2.
	var asym_script: String = "\n".join([
		"ALICE",
		"Short reply on the left.",
		"",
		"BOB ^",
		" ".join(right_lines)
	])
	var els_asym: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", asym_script, {}
	)
	var pages_asym: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_asym, {}, {"include_title_page": false}
	)
	var asym_p1_mores: Array[float] = []
	var asym_p2_chars: Array[String] = []
	for item: Dictionary in (pages_asym[0].get("items", []) as Array[Dictionary]):
		if str(item.get("kind", "")) == "dual_more":
			asym_p1_mores.append(float(item.get("x", 0.0)))
	for item: Dictionary in (pages_asym[1].get("items", []) as Array[Dictionary]):
		if str(item.get("kind", "")) == "dual_character":
			asym_p2_chars.append(str(item.get("text", "")))
	_check(
		asym_p1_mores.size() == 1 and is_equal_approx(asym_p1_mores[0], 396.0),
		"Asymmetric dual dialogue emits (MORE) only on the continuing right column"
	)
	_check(
		" ".join(asym_p2_chars).contains("BOB (CONT'D)")
		and not " ".join(asym_p2_chars).contains("ALICE"),
		"Asymmetric dual dialogue repeats (CONT'D) only on the continuing column"
	)

	# 3. Parenthetical at bottom of a dual column is never orphaned before (MORE).
	var filler_lines: Array[String] = []
	for i: int in range(25):
		filler_lines.append("Line %d fills the page before a parenthetical arrives." % i)
	var paren_dual_script: String = "\n".join([
		"ALICE",
		" ".join(filler_lines),
		"(catching her breath)",
		"Final thought that must stay with its parenthetical across the page break.",
		"",
		"BOB ^",
		" ".join(right_lines)
	])
	var els_paren: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements", paren_dual_script, {}
	)
	var pages_paren: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els_paren, {}, {"include_title_page": false}
	)
	var orphan_found: bool = false
	for p_i: int in range(pages_paren.size() - 1):
		var last_left_kind: String = ""
		var last_right_kind: String = ""
		for item: Dictionary in (pages_paren[p_i].get("items", []) as Array[Dictionary]):
			var k: String = str(item.get("kind", ""))
			if k == "dual_more" or k == "page_number":
				continue
			if float(item.get("x", 0.0)) < 330.0:
				last_left_kind = k
			else:
				last_right_kind = k
		if last_left_kind == "dual_parenthetical" or last_left_kind == "dual_character":
			orphan_found = true
		if last_right_kind == "dual_parenthetical" or last_right_kind == "dual_character":
			orphan_found = true
	_check(not orphan_found, "Multi-page dual dialogue never orphans cue or parenthetical at break")


func _test_tall_title_page_reflow_and_overflow(paginator_cls: GDScript) -> void:
	var min_y_margin: float = float(paginator_cls.get(&"MARGIN_BOTTOM_PT"))
	var max_y_margin: float = (
		float(paginator_cls.get(&"PAGE_HEIGHT_PT")) - float(paginator_cls.get(&"MARGIN_TOP_PT"))
	)
	var script_els: Array[Dictionary] = paginator_cls.call(
		&"parse_fountain_elements",
		"INT. OFFICE - DAY\n\nPage one action.\n\n===\n\nEXT. STREET - NIGHT\n\nPage two action.",
		{}
	)

	# 1. Tall 11-field title page reflows upward onto 1 title page without clipping below 72pt.
	var tall_single_tp: Dictionary = {
		"title": "THE LONGEST COLD WAR ESPIONAGE SCREENPLAY TITLE IN ARCHIVE",
		"credit": "Written by",
		"author": "Elena Petrova & Alexei Morozov",
		"screenplay_by": "Elena Petrova",
		"story_by": "Alexei Morozov",
		"based_on": "the declassified 1962 Berlin station dossiers",
		"source": "Archive Series IV, Box 19",
		"draft_date": "December 30, 2026 - Shooting Draft",
		"contact": "KGB Agent Studio\n123 Cipher Lane\nSuite 400\nagent@example.com\n+1-555-0100",
		"copyright": "Copyright 2026 KGB Agent Studio. All rights reserved.",
		"notes": "Production draft line 1.\nProduction draft line 2.\nProduction draft line 3."
	}
	var pages_reflow: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", script_els, tall_single_tp, {"include_title_page": true}
	)
	var reflow_bounds_ok: bool = true
	for item: Dictionary in (pages_reflow[0].get("items", []) as Array[Dictionary]):
		var y_pt: float = float(item.get("y", 0.0))
		if y_pt < min_y_margin - 0.01 or y_pt > max_y_margin + 0.01:
			reflow_bounds_ok = false
	_check(
		bool(pages_reflow[0].get("is_title_page", false)) and reflow_bounds_ok,
		"Tall 11-field title page reflows within [MARGIN_BOTTOM_PT, PAGE_HEIGHT_PT - MARGIN_TOP_PT]"
	)

	# 2. Very tall title metadata overflows onto an unnumbered continuation title page.
	var many_notes: Array[String] = []
	for i: int in range(45):
		many_notes.append("Production clearance note %02d: verify archive stamp and date." % (i + 1))
	var overflow_tp: Dictionary = tall_single_tp.duplicate(true)
	overflow_tp["notes"] = "\n".join(many_notes)
	var pages_ov: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", script_els, overflow_tp, {"include_title_page": true}
	)
	var title_pages: Array[Dictionary] = []
	var body_pages: Array[Dictionary] = []
	for p: Dictionary in pages_ov:
		if bool(p.get("is_title_page", false)):
			title_pages.append(p)
		else:
			body_pages.append(p)
	var ov_bounds_ok: bool = true
	var ov_unnumbered_ok: bool = true
	for tp_p: Dictionary in title_pages:
		if bool(tp_p.get("show_page_number", true)):
			ov_unnumbered_ok = false
		for item: Dictionary in (tp_p.get("items", []) as Array[Dictionary]):
			var y_pt: float = float(item.get("y", 0.0))
			if y_pt < min_y_margin - 0.01 or y_pt > max_y_margin + 0.01:
				ov_bounds_ok = false
	var ov_tp_txt: String = _collect_page_text(title_pages)
	_check(
		title_pages.size() >= 2 and ov_unnumbered_ok,
		"Overflowing title metadata emits unnumbered continuation title page(s) (got %d)"
		% title_pages.size()
	)
	_check(
		ov_bounds_ok,
		"Every item on all title pages stays within [MARGIN_BOTTOM_PT, PAGE_HEIGHT_PT - MARGIN_TOP_PT]"
	)
	_check(
		ov_tp_txt.contains("Production clearance note 01")
		and ov_tp_txt.contains("Production clearance note 45"),
		"Overflowing title metadata preserves all rows without dropping text"
	)
	_check(
		body_pages.size() == 2
		and int(body_pages[0].get("page_number", 0)) == 1
		and not bool(body_pages[0].get("show_page_number", true))
		and int(body_pages[1].get("page_number", 0)) == 2
		and bool(body_pages[1].get("show_page_number", false)),
		"Body page numbering still starts at unnumbered page 1 and prints page 2 after title pages"
	)


func _test_outline_only_synopsis_pdf(model_cls: GDScript) -> void:
	var proj: Dictionary = {
		"id": "pdf_outline_only",
		"title": "OUTLINE PDF",
		"bible": {
			"entities": [
				{
					"id": "ent_c1",
					"type": "character",
					"slug": "bella",
					"display_name": "Bella"
				},
				{
					"id": "ent_l1",
					"type": "location",
					"slug": "docks",
					"display_name": "Docks"
				}
			]
		},
		"chapters": [
			{
				"id": "ch_1",
				"chapter_num": 1,
				"title": "Chapter 1",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_1",
							"seq_code": "0100",
							"custom_title": "Dock Arrival",
							"beat_ids": [1],
							"synopsis": "Bella slips past the harbor searchlight.",
							"notes": "",
							"entity_tags": {
								"character_ids": ["ent_c1"],
								"location_ids": ["ent_l1"],
								"item_ids": [],
								"enemy_ids": []
							}
						},
						"a0_r0_c1": {
							"beat_uid": "b_2",
							"seq_code": "0200",
							"custom_title": "Legacy Notes",
							"beat_ids": [2],
							"notes": "Legacy notes fallback rendered in PDF."
						},
						"a0_r0_c2": {
							"beat_uid": "b_3",
							"seq_code": "0300",
							"custom_title": "Drafted Scene",
							"beat_ids": [3],
							"synopsis": "Synopsis hidden when drafted.",
							"notes": ""
						}
					}
				}
			}
		],
		"script": {
			"title_page": {"title": "OUTLINE PDF", "credit": "Written by", "author": "Tester"},
			"beat_scripts": {
				"ch_1::b_3": "Drafted beat script wins in PDF."
			}
		}
	}
	var pages_v: Variant = model_cls.call(
		&"paginate_project_screenplay", proj, "", "en",
		{"include_title_page": false, "include_notes": true}
	)
	var pages: Array[Dictionary] = pages_v
	var page_txt: String = _collect_page_text(pages)
	_check(
		page_txt.contains("Bella slips past the harbor searchlight.")
		and page_txt.contains("# character:bella # location:docks")
		and page_txt.contains("Legacy notes fallback rendered in PDF.")
		and page_txt.contains("Drafted beat script wins in PDF.")
		and not page_txt.contains("Synopsis hidden when drafted."),
		"paginate_project_screenplay resolves script_body -> synopsis -> notes and entity tags"
	)
	var pdf_bytes: PackedByteArray = model_cls.call(
		&"export_project_pdf", proj, "", "en",
		{"include_title_page": true, "include_notes": true}
	)
	_verify_pdf_bytes(pdf_bytes, "Outline-only PDF")


func _test_pdf_binary_en_and_ru(model_cls: GDScript) -> void:
	var en_proj: Dictionary = _make_sample_project(
		"COLD SIGNAL", "Jane Doe",
		"\n".join([
			"INT. BUNKER - NIGHT #1#",
			"",
			"Rain hammers the steel door. [[Draft note hidden]]",
			"",
			"ELENA",
			"(quietly)",
			"We only have one shot at this. " + "Every corridor is watched by cameras. ".repeat(12),
			"",
			"ALEX ^",
			"Then we move now.",
			"",
			">ACT ONE<",
			"",
			"CUT TO:",
			"",
			"===",
			"",
			"EXT. ROOFTOP - DAWN",
			"",
			"The city wakes beneath grey clouds."
		])
	)
	var en_pdf: PackedByteArray = model_cls.call(
		&"export_project_pdf", en_proj, "", "en",
		{"include_title_page": true, "include_scene_numbers": true, "include_notes": false}
	)
	_verify_pdf_bytes(en_pdf, "English PDF")
	var en_file: FileAccess = FileAccess.open("/tmp/sample_en_screenplay.pdf", FileAccess.WRITE)
	if en_file != null:
		en_file.store_buffer(en_pdf)
		en_file.close()

	var ru_proj: Dictionary = _make_sample_project(
		"ХОЛОДНЫЙ СИГНАЛ", "Иван Петров",
		"\n".join([
			"ИНТ. БУНКЕР - НОЧЬ #1#",
			"",
			"= Синопсис сцены: расшифровка радиограммы.",
			"",
			"[[Черновая заметка: усилить напряжение]]",
			"",
			"Дождь стучит по стальной двери.",
			"",
			"ЕЛЕНА",
			"(шёпотом)",
			"Передача началась ровно в полночь. Нужно успеть до рассвета.",
			"",
			"АЛЕКСЕЙ ^",
			"Я прикрою выход!",
			"",
			">КОНЕЦ СЦЕНЫ<"
		])
	)
	var ru_pdf: PackedByteArray = model_cls.call(
		&"export_project_pdf", ru_proj, "", "ru",
		{"include_title_page": true, "include_scene_numbers": true, "include_notes": true}
	)
	_verify_pdf_bytes(ru_pdf, "Russian Cyrillic PDF")
	var ru_file: FileAccess = FileAccess.open("/tmp/sample_ru_screenplay.pdf", FileAccess.WRITE)
	if ru_file != null:
		ru_file.store_buffer(ru_pdf)
		ru_file.close()


func _verify_pdf_bytes(pdf: PackedByteArray, label: String) -> void:
	_check(pdf.size() > 10000, "%s non-empty binary (%d bytes)" % [label, pdf.size()])
	var head_str: String = pdf.slice(0, mini(10, pdf.size())).get_string_from_ascii()
	var tail_str: String = pdf.slice(maxi(0, pdf.size() - 64)).get_string_from_ascii()
	_check(head_str.begins_with("%PDF-1.4\n"), "%s starts with %%PDF-1.4" % label)
	_check(tail_str.contains("%%EOF"), "%s ends with %%EOF" % label)
	_check(_bytes_contain_ascii(pdf, "/CIDFontType2"), "%s embeds CIDFontType2" % label)
	_check(_bytes_contain_ascii(pdf, "/Identity-H"), "%s uses Identity-H encoding" % label)
	_check(_bytes_contain_ascii(pdf, "/ToUnicode"), "%s includes ToUnicode CMap" % label)
	_check(_bytes_contain_ascii(pdf, "/FontFile2"), "%s embeds TrueType FontFile2 stream" % label)


func _bytes_contain_ascii(buf: PackedByteArray, needle: String) -> bool:
	var nbytes: PackedByteArray = needle.to_ascii_buffer()
	var nlen: int = nbytes.size()
	var blen: int = buf.size()
	if nlen == 0 or nlen > blen:
		return false
	var first: int = nbytes[0]
	var limit: int = blen - nlen
	for i: int in range(limit + 1):
		if buf[i] != first:
			continue
		var matched: bool = true
		for j: int in range(1, nlen):
			if buf[i + j] != nbytes[j]:
				matched = false
				break
		if matched:
			return true
	return false


func _test_datastore_binary_export(model_cls: GDScript) -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	_check(ds != null and ds.has_method(&"export_binary_file"), "DataStore exposes export_binary_file")
	if ds == null or not ds.has_method(&"export_binary_file"):
		return
	var proj: Dictionary = _make_sample_project("Binary Test", "Tester", "INT. ROOM - DAY\n\nHello.")
	var pdf: PackedByteArray = model_cls.call(&"export_project_pdf", proj, "", "en", {})
	var saved_path: String = str(ds.call(&"export_binary_file", "__test_pdf_export", "pdf", pdf))
	_check(
		not saved_path.is_empty() and saved_path.ends_with(".pdf")
		and FileAccess.file_exists(saved_path),
		"DataStore.export_binary_file writes .pdf file"
	)
	var read_back: PackedByteArray = FileAccess.get_file_as_bytes(saved_path)
	_check(read_back == pdf, "Written PDF bytes match generated PackedByteArray exactly")
	if not saved_path.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_path))

	var escape_path: String = str(ds.call(&"export_binary_file", "../../outside_evil", "pdf", pdf))
	var md_dir: String = ProjectSettings.globalize_path(
		str(ds.get(&"md_export_dir")).strip_edges()
	).simplify_path().trim_suffix("/")
	var glob_escape: String = ProjectSettings.globalize_path(escape_path).simplify_path()
	_check(
		not escape_path.is_empty() and glob_escape.get_base_dir().trim_suffix("/") == md_dir,
		"DataStore.export_binary_file confines path traversal inside md_export_dir"
	)
	if not escape_path.is_empty():
		DirAccess.remove_absolute(glob_escape)

	var explicit_target: String = "/tmp/__test_explicit_pdf_export.pdf"
	if FileAccess.file_exists(explicit_target):
		DirAccess.remove_absolute(explicit_target)
	var explicit_saved: String = str(
		ds.call(&"export_binary_file", explicit_target, "pdf", pdf, true)
	)
	_check(
		explicit_saved == explicit_target and FileAccess.file_exists(explicit_target),
		"DataStore.export_binary_file writes to explicit path when allow_explicit_path=true"
	)
	var explicit_read: PackedByteArray = FileAccess.get_file_as_bytes(explicit_target)
	_check(explicit_read == pdf, "Explicit binary export bytes match generated PDF exactly")
	if FileAccess.file_exists(explicit_target):
		DirAccess.remove_absolute(explicit_target)


func _build_feature_script_120_pages() -> String:
	var lines: Array[String] = []
	for s: int in range(260):
		lines.append("INT. LOCATION %d - DAY" % (s + 1))
		lines.append("")
		for p: int in range(6):
			lines.append(
				"Action line %d in scene %d describes character movement and tension." % [p, s]
			)
			lines.append("")
		lines.append("PROTAGONIST")
		lines.append("We keep pushing forward until the final page of the feature script.")
		lines.append("")
	return "\n".join(lines)


func _test_paginator_no_redundant_copies(paginator_cls: GDScript) -> void:
	var script_txt: String = "\n".join([
		"INT. OFFICE - DAY",
		"",
		"DETECTIVE",
		"(quietly)",
		"We check the heading chain into dialogue without re-wrapping."
	])
	var els: Array[Dictionary] = paginator_cls.call(&"parse_fountain_elements", script_txt, {})
	var numbered: Array[Dictionary] = paginator_cls.call(&"_assign_scene_numbers", els, true)
	_check(
		numbered.size() == els.size() and not is_same(numbered[0], els[0]),
		"_assign_scene_numbers copies scene_heading element"
	)
	_check(
		not els[0].has("display_scene_number")
		and str(numbered[0].get("display_scene_number", "")) == "1",
		"_assign_scene_numbers does not mutate caller scene_heading"
	)
	_check(
		is_same(numbered[1], els[1]),
		"_assign_scene_numbers avoids copying non-scene-heading elements"
	)
	var unnumbered: Array[Dictionary] = paginator_cls.call(&"_assign_scene_numbers", els, false)
	_check(
		is_same(unnumbered[0], els[0]),
		"_assign_scene_numbers returns elements without copying when disabled"
	)


func _test_performance_120_pages(paginator_cls: GDScript, pdf_cls: GDScript) -> void:
	var big_script: String = _build_feature_script_120_pages()
	var t0: int = Time.get_ticks_msec()
	var els: Array[Dictionary] = paginator_cls.call(&"parse_fountain_elements", big_script, {})
	var pages: Array[Dictionary] = paginator_cls.call(
		&"paginate_elements", els, {"title": "EPIC"}, {}
	)
	var pdf: PackedByteArray = pdf_cls.call(&"build_pdf", pages, {"title": "EPIC"})
	var elapsed_ms: int = Time.get_ticks_msec() - t0
	_check(pages.size() >= 120, "Feature script paginates to %d pages (>= 120)" % pages.size())
	_check(
		pdf.size() > 50000 and elapsed_ms < 5000,
		"Feature-length PDF (%d pages, %d bytes) generated in %d ms"
		% [pages.size(), pdf.size(), elapsed_ms]
	)


func _await_flag(state: Dictionary, timeout_sec: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while not bool(state.get("done", false)) and Time.get_ticks_msec() < deadline:
		await process_frame


func _test_async_pdf_export(model_cls: GDScript, pdf_cls: GDScript) -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	_check(
		ds != null and ds.has_method(&"export_screenplay_pdf_async"),
		"DataStore exposes export_screenplay_pdf_async"
	)
	if ds == null or not ds.has_method(&"export_screenplay_pdf_async"):
		return
	var main_tid: int = OS.get_thread_caller_id()
	var big_proj: Dictionary = _make_sample_project(
		"EPIC ASYNC", "Feature Writer", _build_feature_script_120_pages()
	)
	var opts: Dictionary = {
		"include_title_page": true,
		"include_scene_numbers": true,
		"include_notes": false,
		"include_synopses": false,
		"include_chapter_headings": false,
		"include_seq_headings": false
	}
	var sync_pdf: PackedByteArray = model_cls.call(
		&"export_project_pdf", big_proj, "", "en", opts
	)

	# 1. Cold font cache async export on 120-page feature script
	pdf_cls.call(&"clear_font_cache")
	var cold_state: Dictionary = {"done": false, "res": {}, "cb_tid": -1}
	var on_cold: Callable = func(res: Dictionary) -> void:
		cold_state["res"] = res
		cold_state["cb_tid"] = OS.get_thread_caller_id()
		cold_state["done"] = true
	var t_cold0: int = Time.get_ticks_usec()
	var cold_tid: int = int(ds.call(
		&"export_screenplay_pdf_async",
		big_proj, "", "en", opts, "__test_async_pdf_cold", on_cold
	))
	var cold_dispatch_ms: float = float(Time.get_ticks_usec() - t_cold0) / 1000.0
	_check(
		cold_tid >= 0 and not bool(cold_state["done"]) and cold_dispatch_ms < 50.0,
		"export_screenplay_pdf_async dispatches off-thread quickly (%.2f ms, cold cache)"
		% cold_dispatch_ms
	)
	await _await_flag(cold_state, 15.0)
	var cold_total_ms: float = float(Time.get_ticks_usec() - t_cold0) / 1000.0
	var cold_res: Dictionary = cold_state["res"]
	var cold_path: String = str(cold_res.get("path", ""))
	_check(
		bool(cold_state["done"]) and int(cold_state["cb_tid"]) == main_tid
		and bool(cold_res.get("ok", false)) and FileAccess.file_exists(cold_path),
		"Async 120-page PDF export completes on main thread (%.1f ms total)" % cold_total_ms
	)
	var cold_bytes: PackedByteArray = FileAccess.get_file_as_bytes(cold_path)
	_check(
		cold_bytes == sync_pdf,
		"Async 120-page PDF bytes match synchronous export_project_pdf byte-for-byte"
	)
	_check(
		int(ds.call(&"get_active_pdf_export_task_count")) == 0,
		"WorkerThreadPool task ID reaped cleanly after async PDF export"
	)
	if not cold_path.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(cold_path))

	# 2. Concurrent cold-cache async exports to verify Mutex protection on _font_cache
	pdf_cls.call(&"clear_font_cache")
	var c1_state: Dictionary = {"done": false, "res": {}}
	var c2_state: Dictionary = {"done": false, "res": {}}
	var on_c1: Callable = func(res: Dictionary) -> void:
		c1_state["res"] = res
		c1_state["done"] = true
	var on_c2: Callable = func(res: Dictionary) -> void:
		c2_state["res"] = res
		c2_state["done"] = true
	var small_proj: Dictionary = _make_sample_project(
		"CONCURRENT", "Tester", "INT. LAB - DAY\n\nALICE\nHello."
	)
	var sync_small: PackedByteArray = model_cls.call(
		&"export_project_pdf", small_proj, "", "en", opts
	)
	pdf_cls.call(&"clear_font_cache")
	ds.call(&"export_screenplay_pdf_async", small_proj, "", "en", opts, "__test_conc_1", on_c1)
	ds.call(&"export_screenplay_pdf_async", small_proj, "", "en", opts, "__test_conc_2", on_c2)
	await _await_flag(c1_state, 15.0)
	await _await_flag(c2_state, 15.0)
	var c1_path: String = str((c1_state["res"] as Dictionary).get("path", ""))
	var c2_path: String = str((c2_state["res"] as Dictionary).get("path", ""))
	_check(
		bool((c1_state["res"] as Dictionary).get("ok", false))
		and bool((c2_state["res"] as Dictionary).get("ok", false))
		and FileAccess.get_file_as_bytes(c1_path) == sync_small
		and FileAccess.get_file_as_bytes(c2_path) == sync_small,
		"Concurrent cold-cache async PDF exports succeed with identical bytes"
	)
	_check(
		int(ds.call(&"get_active_pdf_export_task_count")) == 0,
		"All concurrent PDF worker tasks reaped cleanly"
	)
	for p: String in [c1_path, c2_path]:
		if not p.is_empty():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	# 3. Path traversal confinement in async export
	var trav_state: Dictionary = {"done": false, "res": {}}
	var on_trav: Callable = func(res: Dictionary) -> void:
		trav_state["res"] = res
		trav_state["done"] = true
	ds.call(
		&"export_screenplay_pdf_async",
		small_proj, "", "en", opts, "../../outside_async_evil", on_trav
	)
	await _await_flag(trav_state, 15.0)
	var trav_path: String = str((trav_state["res"] as Dictionary).get("path", ""))
	var md_dir: String = ProjectSettings.globalize_path(
		str(ds.get(&"md_export_dir")).strip_edges()
	).simplify_path().trim_suffix("/")
	var glob_trav: String = ProjectSettings.globalize_path(trav_path).simplify_path()
	_check(
		not trav_path.is_empty() and glob_trav.get_base_dir().trim_suffix("/") == md_dir,
		"export_screenplay_pdf_async confines path traversal inside md_export_dir"
	)
	if not trav_path.is_empty():
		DirAccess.remove_absolute(glob_trav)

	# 4. Empty project error path
	var empty_state: Dictionary = {"done": false, "res": {}}
	var on_empty: Callable = func(res: Dictionary) -> void:
		empty_state["res"] = res
		empty_state["done"] = true
	var empty_tid: int = int(ds.call(
		&"export_screenplay_pdf_async", {}, "", "en", opts, "__test_empty", on_empty
	))
	await _await_flag(empty_state, 5.0)
	_check(
		empty_tid == -1 and bool(empty_state["done"])
		and not bool((empty_state["res"] as Dictionary).get("ok", true))
		and int(ds.call(&"get_active_pdf_export_task_count")) == 0,
		"export_screenplay_pdf_async handles empty project cleanly without leaking tasks"
	)


func _test_concurrent_worker_pdf_and_ast_stress(
	model_cls: GDScript,
	paginator_cls: GDScript,
	pdf_cls: GDScript
) -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	if ds == null or not ds.has_method(&"export_screenplay_pdf_async"):
		return
	var opts: Dictionary = {
		"include_title_page": true,
		"include_scene_numbers": true,
		"include_notes": false
	}
	var stress_script: String = "\n".join([
		"INT. STATION - NIGHT #1#",
		"",
		"ALICE",
		"(urgently)",
		"Transmit the encrypted packet before the relay closes.",
		"",
		"BOB ^",
		"Already transmitting on channel four."
	])
	var stress_proj: Dictionary = _make_sample_project("STRESS TEST", "Tester", stress_script)
	var expected_pdf: PackedByteArray = model_cls.call(
		&"export_project_pdf", stress_proj, "", "en", opts
	)
	paginator_cls.call(&"clear_screenplay_model_cache")
	pdf_cls.call(&"clear_font_cache")
	model_cls.call(&"reset_parse_fountain_ast_calls")

	var job_count: int = 4
	var states: Array[Dictionary] = []
	for j: int in range(job_count):
		var st: Dictionary = {"done": false, "res": {}}
		states.append(st)
		var cb: Callable = func(res: Dictionary) -> void:
			st["res"] = res
			st["done"] = true
		ds.call(
			&"export_screenplay_pdf_async",
			stress_proj, "", "en", opts, "__test_stress_pdf_%d" % j, cb
		)

	var main_parses: int = 40
	for k: int in range(main_parses):
		var toks: Array[Dictionary] = model_cls.call(&"parse_fountain_ast", stress_script)
		if toks.is_empty():
			_check(false, "Main-thread parse_fountain_ast returned empty during worker stress")
			break

	for st: Dictionary in states:
		await _await_flag(st, 15.0)

	var all_ok: bool = true
	for st: Dictionary in states:
		var res: Dictionary = st["res"]
		var path: String = str(res.get("path", ""))
		if not bool(st["done"]) or not bool(res.get("ok", false)) or path.is_empty():
			all_ok = false
		else:
			if FileAccess.get_file_as_bytes(path) != expected_pdf:
				all_ok = false
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var ast_calls: int = int(model_cls.call(&"get_parse_fountain_ast_calls"))
	_check(
		all_ok,
		"Concurrent WorkerThreadPool PDF exports + main-thread AST parsing produce valid identical PDFs"
	)
	_check(
		ast_calls >= main_parses + job_count,
		"Thread-safe _parse_fountain_ast_calls recorded all calls (%d >= %d)"
		% [ast_calls, main_parses + job_count]
	)
	_check(
		int(ds.call(&"get_active_pdf_export_task_count")) == 0,
		"All concurrent stress worker tasks reaped cleanly"
	)


func _test_screenplay_tab_ui() -> void:
	var scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	_check(scene != null, "Loads screenplay_tab.tscn")
	if scene == null:
		return
	var tab: Node = scene.instantiate()
	root.add_child(tab)
	var pdf_btn: Button = tab.get_node_or_null(^"RootVBox/TopBar/TopRow/ExportPdfBtn") as Button
	var pdf_dlg: Node = tab.get_node_or_null(^"PdfExportDialog")
	var exp_dlg: FileDialog = tab.get_node_or_null(^"ExportFileDialog") as FileDialog
	_check(
		pdf_btn != null and pdf_dlg != null and exp_dlg != null,
		"ScreenplayTab has ExportPdfBtn, PdfExportDialog, and ExportFileDialog"
	)
	var proj: Dictionary = _make_sample_project(
		"Dialog Test", "Tester", "INT. ROOM - DAY\n\n**Bold** and _underlined_."
	)
	tab.set(&"_project", proj)
	tab.call(&"_on_pdf_export_confirmed")
	var filters: PackedStringArray = exp_dlg.filters
	var has_pdf_filter: bool = filters.size() > 0 and filters[0].contains("*.pdf")
	var pending_opts: Dictionary = tab.get(&"_pending_pdf_opts")
	_check(
		has_pdf_filter and str(tab.get(&"_pending_export_ext")) == "pdf"
		and not pending_opts.is_empty(),
		"Confirming PDF options opens _export_dialog with *.pdf filter and queues PDF options"
	)
	tab.call(&"_on_export_dialog_canceled")
	var cleared_opts: Dictionary = tab.get(&"_pending_pdf_opts")
	_check(
		cleared_opts.is_empty() and str(tab.get(&"_pending_export_ext")).is_empty(),
		"Canceling _export_dialog discards pending PDF options"
	)
	var save_target: String = "/tmp/__test_screenplay_tab_save.pdf"
	if FileAccess.file_exists(save_target):
		DirAccess.remove_absolute(save_target)
	tab.call(&"_on_pdf_export_confirmed")
	tab.call(&"_on_export_file_selected", save_target)
	_check(
		pdf_btn.disabled and bool(tab.get(&"_pdf_export_busy")),
		"Selecting a file disables ExportPdfBtn while async PDF export runs"
	)
	var save_deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_pdf_export_busy")) and Time.get_ticks_msec() < save_deadline:
		await process_frame
	var written_bytes: PackedByteArray = FileAccess.get_file_as_bytes(save_target)
	_check(
		not pdf_btn.disabled and not bool(tab.get(&"_pdf_export_busy"))
		and FileAccess.file_exists(save_target) and written_bytes.size() > 10000,
		"Selecting a file in _export_dialog writes PDF bytes asynchronously to chosen destination"
	)
	var post_save_opts: Dictionary = tab.get(&"_pending_pdf_opts")
	_check(post_save_opts.is_empty(), "Pending PDF options cleared after file selection")
	if FileAccess.file_exists(save_target):
		DirAccess.remove_absolute(save_target)
	var loc_cls: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	if loc_cls != null:
		var en_lbl: String = str(loc_cls.call(&"t", "script_export_pdf", "en"))
		var ru_lbl: String = str(loc_cls.call(&"t", "script_export_pdf", "ru"))
		_check(
			en_lbl == "Export PDF" and ru_lbl == "Экспорт PDF",
			"EN/RU localization for Export PDF"
		)
	var ds: Node = root.get_node_or_null(^"DataStore")
	await _test_screenplay_export_focus_and_loc(
		tab, pdf_btn, pdf_dlg as ConfirmationDialog, exp_dlg, ds
	)
	if ds != null and pdf_btn != null:
		# Verify freeing tab mid-export does not crash when deferred callback fires
		var tab2: Node = scene.instantiate()
		root.add_child(tab2)
		var ui_proj2: Dictionary = _make_sample_project(
			"__test_ui_freed_mid_export", "UI Tester", "INT. STUDIO - NIGHT\n\nAction."
		)
		var freed_target: String = "/tmp/__test_ui_freed_mid_export.pdf"
		if FileAccess.file_exists(freed_target):
			DirAccess.remove_absolute(freed_target)
		tab2.set(&"_project", ui_proj2)
		tab2.call(&"_on_pdf_export_confirmed")
		tab2.call(&"_on_export_file_selected", freed_target)
		tab2.queue_free()
		var freed_deadline: int = Time.get_ticks_msec() + 15000
		while int(ds.call(&"get_active_pdf_export_task_count")) > 0 and (
			Time.get_ticks_msec() < freed_deadline
		):
			await process_frame
		await process_frame
		_check(
			not is_instance_valid(tab2)
			and int(ds.call(&"get_active_pdf_export_task_count")) == 0,
			"Freeing ScreenplayTab mid-export completes safely and reaps worker task"
		)
		if FileAccess.file_exists(freed_target):
			DirAccess.remove_absolute(freed_target)
	tab.queue_free()
	await process_frame


func _test_screenplay_export_focus_and_loc(
	tab: Node,
	pdf_btn: Button,
	pdf_dlg: ConfirmationDialog,
	exp_dlg: FileDialog,
	ds: Node
) -> void:
	var fl_cls: GDScript = ResourceLoader.load("res://scripts/ui/focus_lifecycle.gd") as GDScript
	var uif_cls: GDScript = ResourceLoader.load("res://scripts/ui/ui_feedback.gd") as GDScript
	var search_edit: LineEdit = tab.get(&"_search_edit") as LineEdit
	if fl_cls == null or uif_cls == null or pdf_btn == null or pdf_dlg == null or exp_dlg == null:
		_check(false, "Loaded FocusLifecycle, UIFeedback, and ScreenplayTab export controls")
		return

	# 1. _export_script opens ExportFileDialog via FocusLifecycle with clamped size and fallback.
	pdf_btn.grab_focus()
	tab.call(&"_export_script", "fountain")
	var fb_ref: Variant = exp_dlg.get_meta(fl_cls.get(&"META_MODAL_FALLBACK"), null)
	var fb_ctrl: Control = (fb_ref as WeakRef).get_ref() as Control if fb_ref is WeakRef else null
	var vp_sz: Vector2 = (tab as Control).get_viewport().get_visible_rect().size
	var clamped: Vector2i = uif_cls.call(&"compute_clamped_dialog_size", Vector2i(720, 480), vp_sz)
	var min_dlg: Vector2i = Vector2i(exp_dlg.get_contents_minimum_size())
	var expected_max: Vector2i = Vector2i(maxi(clamped.x, min_dlg.x), maxi(clamped.y, min_dlg.y))
	_check(
		bool(exp_dlg.get_meta(fl_cls.get(&"META_MODAL_WIRED"), false))
		and bool(exp_dlg.get_meta(fl_cls.get(&"META_MODAL_ACTIVE"), false))
		and fb_ctrl == pdf_btn
		and exp_dlg.size.x <= expected_max.x and exp_dlg.size.y <= expected_max.y
		and exp_dlg.size.x <= 720 and exp_dlg.size.y <= 480,
		"_export_script opens _export_dialog via FocusLifecycle with fallback and clamped size"
	)
	exp_dlg.canceled.emit()
	exp_dlg.hide()
	await process_frame

	# 2. Chained _pdf_export_dialog -> _export_dialog handoff does not race deferred restore.
	pdf_btn.grab_focus()
	tab.call(&"_on_export_pdf_pressed")
	await process_frame
	pdf_dlg.get_ok_button().pressed.emit()
	await process_frame
	await process_frame
	var pdf_fb_ref: Variant = exp_dlg.get_meta(fl_cls.get(&"META_MODAL_FALLBACK"), null)
	var pdf_fb: Control = (
		(pdf_fb_ref as WeakRef).get_ref() as Control if pdf_fb_ref is WeakRef else null
	)
	_check(
		not bool(pdf_dlg.get_meta(fl_cls.get(&"META_MODAL_ACTIVE"), false))
		and bool(exp_dlg.get_meta(fl_cls.get(&"META_MODAL_ACTIVE"), false))
		and pdf_fb == pdf_btn
		and exp_dlg.visible
		and exp_dlg.gui_get_focus_owner() != null,
		"Confirming _pdf_export_dialog hands off focus cleanly to _export_dialog without race"
	)
	exp_dlg.canceled.emit()
	exp_dlg.hide()
	await process_frame
	_check(
		(tab as Control).get_viewport().gui_get_focus_owner() == pdf_btn,
		"Canceling _export_dialog after PDF confirm restores focus to _export_menu_btn"
	)

	# 3. Async PDF export restores focus to _export_menu_btn when focus was stranded.
	var focus_target: String = "/tmp/__test_screenplay_pdf_focus.pdf"
	if FileAccess.file_exists(focus_target):
		DirAccess.remove_absolute(focus_target)
	pdf_btn.grab_focus()
	tab.call(&"_on_pdf_export_confirmed")
	exp_dlg.hide()
	tab.call(&"_on_export_file_selected", focus_target)
	var deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_pdf_export_busy")) and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame
	_check(
		not pdf_btn.disabled
		and (tab as Control).get_viewport().gui_get_focus_owner() == pdf_btn,
		"Async PDF completion restores focus to _export_menu_btn when focus was stranded"
	)
	if FileAccess.file_exists(focus_target):
		DirAccess.remove_absolute(focus_target)

	# 4. Async PDF completion does not steal focus if user focused another control mid-export.
	if search_edit != null:
		var nosteal_target: String = "/tmp/__test_screenplay_pdf_nosteal.pdf"
		if FileAccess.file_exists(nosteal_target):
			DirAccess.remove_absolute(nosteal_target)
		pdf_btn.grab_focus()
		tab.call(&"_on_pdf_export_confirmed")
		exp_dlg.hide()
		tab.call(&"_on_export_file_selected", nosteal_target)
		search_edit.grab_focus()
		deadline = Time.get_ticks_msec() + 15000
		while bool(tab.get(&"_pdf_export_busy")) and Time.get_ticks_msec() < deadline:
			await process_frame
		await process_frame
		_check(
			not pdf_btn.disabled
			and (tab as Control).get_viewport().gui_get_focus_owner() == search_edit,
			"Async PDF completion leaves focus untouched when another control is focused"
		)
		if FileAccess.file_exists(nosteal_target):
			DirAccess.remove_absolute(nosteal_target)

	# 5. EN and RU file-filter descriptions for PDF and all standard text formats.
	if ds != null:
		var prev_lang: String = str(ds.get(&"language"))
		var expected_en: Dictionary = {
			"pdf": "*.pdf ; PDF Screenplay",
			"fountain": "*.fountain ; Fountain Screenplay",
			"fdx": "*.fdx ; Final Draft XML",
			"md": "*.md ; Markdown",
			"json": "*.json ; JSON",
			"csv": "*.csv ; CSV",
			"html": "*.html ; Printable HTML"
		}
		var expected_ru: Dictionary = {
			"pdf": "*.pdf ; Сценарий PDF",
			"fountain": "*.fountain ; Сценарий Fountain",
			"fdx": "*.fdx ; Сценарий Final Draft XML",
			"md": "*.md ; Документ Markdown",
			"json": "*.json ; Файл JSON",
			"csv": "*.csv ; Таблица CSV",
			"html": "*.html ; HTML для печати"
		}
		var en_ok: bool = true
		var ru_ok: bool = true
		ds.set(&"language", "en")
		for fmt: String in expected_en.keys():
			if fmt == "pdf":
				tab.call(&"_on_pdf_export_confirmed")
			else:
				tab.call(&"_export_script", fmt)
			var got_en: String = exp_dlg.filters[0] if exp_dlg.filters.size() > 0 else ""
			exp_dlg.hide()
			if got_en != str(expected_en[fmt]):
				en_ok = false
		ds.set(&"language", "ru")
		for fmt: String in expected_ru.keys():
			if fmt == "pdf":
				tab.call(&"_on_pdf_export_confirmed")
			else:
				tab.call(&"_export_script", fmt)
			var got_ru: String = exp_dlg.filters[0] if exp_dlg.filters.size() > 0 else ""
			exp_dlg.hide()
			if got_ru != str(expected_ru[fmt]):
				ru_ok = false
		ds.set(&"language", prev_lang)
		_check(en_ok, "All Screenplay export file filters use expected English descriptions")
		_check(ru_ok, "All Screenplay export file filters use localized Russian descriptions")


func _make_sample_project(title: String, author: String, fountain_body: String) -> Dictionary:
	return {
		"id": "pdf_test_proj",
		"title": title,
		"schema_version": 2,
		"chapters": [{
			"id": "ch_1",
			"chapter_num": 1,
			"title": "Chapter 1",
			"matrix": {
				"cells": {
					"a0_r0_c0": {
						"beat_uid": "b_1",
						"seq_code": "0100",
						"custom_title": "Opening",
						"beat_ids": [1],
						"notes": ""
					}
				}
			}
		}],
		"script": {
			"title_page": {
				"title": title,
				"credit": "Written by",
				"author": author,
				"draft_date": "December 2026"
			},
			"beat_scripts": {
				"ch_1::b_1": fountain_body
			}
		}
	}


func _collect_page_text(pages: Array[Dictionary]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for page: Dictionary in pages:
		for item: Dictionary in (page.get("items", []) as Array[Dictionary]):
			parts.append(str(item.get("text", "")))
	return "\n".join(parts)
