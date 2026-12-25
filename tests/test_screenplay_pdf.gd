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
	print("SCREENPLAY PDF TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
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
	if paginator_cls == null or pdf_cls == null or model_cls == null:
		return
	_test_fountain_parsing(paginator_cls)
	_test_geometry_and_numbering(paginator_cls)
	_test_orphan_protection(paginator_cls)
	_test_dialogue_splitting(paginator_cls)
	_test_special_fountain_elements(paginator_cls)
	_test_note_and_synopsis_toggles(paginator_cls)
	_test_outline_only_synopsis_pdf(model_cls)
	_test_pdf_binary_en_and_ru(model_cls)
	_test_datastore_binary_export(model_cls)
	_test_performance_120_pages(paginator_cls, pdf_cls)
	_test_screenplay_tab_ui()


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


func _test_performance_120_pages(paginator_cls: GDScript, pdf_cls: GDScript) -> void:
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
	var big_script: String = "\n".join(lines)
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


func _test_screenplay_tab_ui() -> void:
	var scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	_check(scene != null, "Loads screenplay_tab.tscn")
	if scene == null:
		return
	var tab: Node = scene.instantiate()
	root.add_child(tab)
	var pdf_btn: Node = tab.get_node_or_null(^"RootVBox/TopBar/TopRow/ExportPdfBtn")
	var pdf_dlg: Node = tab.get_node_or_null(^"PdfExportDialog")
	_check(pdf_btn != null and pdf_dlg != null, "ScreenplayTab has ExportPdfBtn and PdfExportDialog")
	var loc_cls: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	if loc_cls != null:
		var en_lbl: String = str(loc_cls.call(&"t", "script_export_pdf", "en"))
		var ru_lbl: String = str(loc_cls.call(&"t", "script_export_pdf", "ru"))
		_check(
			en_lbl == "Export PDF" and ru_lbl == "Экспорт PDF",
			"EN/RU localization for Export PDF"
		)
	tab.queue_free()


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
