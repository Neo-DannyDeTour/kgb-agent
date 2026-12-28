## Headless unit tests for One-Page GDD data, exporter, Wide/Tall PDF, and tab logic.
extends SceneTree

const GddExporterCls = preload("res://scripts/data/gdd_exporter.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const OnePageGddTabScene = preload("res://scenes/tabs/one_page_gdd_tab.tscn")

var _passed: int = 0
var _failed: int = 0


func _init() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	_test_data_file()
	_test_markdown_and_text_exports()
	_test_html_exports_and_escaping()
	_test_json_export()
	_test_pdf_wide_and_tall()
	_test_tab_sync_example_and_orientation()
	print("test_one_page_gdd: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: %s" % label)


func _load_json() -> Dictionary:
	var raw: String = FileAccess.get_file_as_string("res://data/one_page_gdd.json")
	var parsed: Variant = JSON.parse_string(raw)
	return parsed if parsed is Dictionary else {}


func _test_data_file() -> void:
	var data: Dictionary = _load_json()
	_check(not data.is_empty(), "one_page_gdd.json parses cleanly")
	for k: String in [
		"title_en", "title_ru", "intro_en", "intro_ru",
		"source_refs", "template_sections", "filled_example",
		"builder_example", "builder_example_ru"
	]:
		_check(data.has(k), "data has key %s" % k)
	var refs: Array = data.get("source_refs", [])
	var url_counts: Dictionary = {}
	for ref_v: Variant in refs:
		if ref_v is Dictionary:
			var u: String = str((ref_v as Dictionary).get("url", ""))
			url_counts[u] = int(url_counts.get(u, 0)) + 1
	for req_url: String in [
		"https://www.youtube.com/watch?v=E9_wLks1kAg",
		"https://www.youtube.com/watch?v=Qi6RK-9w0R0",
		"https://www.youtube.com/watch?v=xUo0rL2c_LQ",
		"https://gist.github.com/dlweatherhead/895e51d67837ab3f2bcd55428f303a06"
	]:
		_check(int(url_counts.get(req_url, 0)) == 1, "source_ref unique: %s" % req_url)
	var ex: Dictionary = data.get("builder_example", {})
	var ex_meta: Dictionary = ex.get("meta", {})
	_check(
		str(ex_meta.get("game_name", "")).contains("Signal Zero"),
		"builder_example filled with Signal Zero"
	)
	for sk: String in GddExporterCls.SECTION_KEYS:
		_check(not str(ex.get(sk, "")).strip_edges().is_empty(), "example section %s filled" % sk)


func _test_markdown_and_text_exports() -> void:
	var data: Dictionary = _load_json()
	var ex: Dictionary = data.get("builder_example", {})
	var md: String = GddExporterCls.build_markdown(ex, "en")
	_check(md.begins_with("# Signal Zero: Sector 9 Relay"), "MD starts with game title")
	_check(md.contains("| Field | Value |"), "MD has At-a-Glance table")
	_check(md.contains("## Core Gameplay Loop & 3-7s Verbs"), "MD has core loop section")
	_check(md.contains("https://www.youtube.com/watch?v=E9_wLks1kAg"), "MD includes ref URL")
	var txt: String = GddExporterCls.build_plain_text(ex, "en")
	_check(txt.contains("SIGNAL ZERO: SECTOR 9 RELAY"), "TXT has uppercase title")
	_check(txt.contains("[Executive Pitch]"), "TXT has bracketed section header")


func _test_html_exports_and_escaping() -> void:
	var data: Dictionary = _load_json()
	var ex: Dictionary = (data.get("builder_example", {}) as Dictionary).duplicate(true)
	ex["orientation"] = "wide"
	ex["executive_pitch"] = "Fast <script>alert(1)</script> & tactical"
	var html_w: String = GddExporterCls.build_html(ex, "en")
	_check(html_w.contains("@page { size: landscape;"), "HTML wide uses landscape @page")
	_check(html_w.contains("grid-template-columns: 1fr 1fr;"), "HTML wide uses 2-col grid")
	_check(not html_w.contains("<script>"), "HTML escapes raw <script> tag")
	_check(html_w.contains("&lt;script&gt;"), "HTML contains escaped script tag")
	ex["orientation"] = "tall"
	var html_t: String = GddExporterCls.build_html(ex, "en")
	_check(html_t.contains("@page { size: portrait;"), "HTML tall uses portrait @page")
	_check(html_t.contains("grid-template-columns: 1fr;"), "HTML tall uses 1-col grid")


func _test_json_export() -> void:
	var data: Dictionary = _load_json()
	var ex: Dictionary = data.get("builder_example", {})
	var raw_json: String = GddExporterCls.build_json(ex)
	var reparsed: Variant = JSON.parse_string(raw_json)
	_check(reparsed is Dictionary, "JSON export reparses as Dictionary")
	_check(
		str((reparsed as Dictionary).get("orientation", "")) == "wide",
		"JSON preserves orientation"
	)


func _bytes_contain_ascii(buf: PackedByteArray, needle: String) -> bool:
	var n: PackedByteArray = needle.to_ascii_buffer()
	var n_len: int = n.size()
	var limit: int = buf.size() - n_len
	if n_len == 0 or limit < 0:
		return false
	for i: int in range(limit + 1):
		if buf[i] != n[0]:
			continue
		var matched: bool = true
		for j: int in range(1, n_len):
			if buf[i + j] != n[j]:
				matched = false
				break
		if matched:
			return true
	return false


func _test_pdf_wide_and_tall() -> void:
	var data: Dictionary = _load_json()
	var ex_en: Dictionary = (data.get("builder_example", {}) as Dictionary).duplicate(true)
	ex_en["orientation"] = "wide"
	var pdf_w: PackedByteArray = GddExporterCls.build_pdf(ex_en, "en")
	_check(pdf_w.size() > 500, "Wide PDF non-empty")
	_check(_bytes_contain_ascii(pdf_w, "%PDF-"), "Wide PDF has %PDF- header")
	_check(
		_bytes_contain_ascii(pdf_w, "/MediaBox [0 0 792.00 612.00]"),
		"Wide PDF MediaBox is 792x612 landscape"
	)

	var ex_ru: Dictionary = (data.get("builder_example_ru", {}) as Dictionary).duplicate(true)
	ex_ru["orientation"] = "tall"
	var pdf_t: PackedByteArray = GddExporterCls.build_pdf(ex_ru, "ru")
	_check(pdf_t.size() > 500, "Tall RU PDF non-empty")
	_check(_bytes_contain_ascii(pdf_t, "%PDF-"), "Tall RU PDF has %PDF- header")
	_check(
		_bytes_contain_ascii(pdf_t, "/MediaBox [0 0 612.00 792.00]"),
		"Tall RU PDF MediaBox is 612x792 portrait"
	)


func _test_tab_sync_example_and_orientation() -> void:
	var tab: Control = OnePageGddTabScene.instantiate()
	root.add_child(tab)
	tab.call("set_orientation", "tall")
	var gdd_tall: Dictionary = tab.call("get_gdd_data")
	_check(str(gdd_tall.get("orientation", "")) == "tall", "Tab set_orientation('tall')")
	var grid: GridContainer = tab.get_node("%PreviewSectionsGrid") as GridContainer
	_check(grid != null and grid.columns == 1, "Tall preview uses 1 column")

	tab.call("set_orientation", "wide")
	_check(grid != null and grid.columns == 2, "Wide preview uses 2 columns")

	var loaded: bool = bool(tab.call("load_example"))
	_check(loaded, "Tab load_example() returns true")
	var ex_gdd: Dictionary = tab.call("get_gdd_data")
	_check(
		str((ex_gdd.get("meta", {}) as Dictionary).get("game_name", "")).contains("Signal Zero"),
		"Tab load_example populates Signal Zero"
	)
	_check(str(ex_gdd.get("orientation", "")) == "wide", "Tab load_example keeps orientation")

	tab.call("reset_gdd")
	var cleared: Dictionary = tab.call("get_gdd_data")
	_check(str(cleared.get("executive_pitch", "")).is_empty(), "Tab reset_gdd clears pitch")

	var fake_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"test_sync_proj", "Iron Tide", "Act 1: Dock", 3, 3, 4, "Escape the sunken lab."
	)
	var ch0: Dictionary = (fake_proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["0_0_0"] = {
		"custom_title": "Dock Arrival",
		"beat_ids": [24, 1],
		"beat_uid": "b_1"
	}
	var rb: Dictionary = ch0["ref_board"]
	rb["media_refs"] = [{"title": "Mood Video", "url": "https://www.youtube.com/watch?v=test"}]
	var changed: int = int(tab.call("sync_from_project", fake_proj))
	_check(changed >= 3, "sync_from_project merged title, pitch, beats, and ref")
	var synced: Dictionary = tab.call("get_gdd_data")
	_check(
		str((synced.get("meta", {}) as Dictionary).get("game_name", "")) == "Iron Tide",
		"sync filled game_name"
	)
	_check(
		str(synced.get("executive_pitch", "")) == "Escape the sunken lab.",
		"sync filled executive_pitch"
	)
	_check(
		str(synced.get("story_beats", "")).contains("Dock Arrival"),
		"sync filled story_beats from Beat Studio"
	)
	_check((synced.get("reference_art", []) as Array).size() == 1, "sync merged ref board item")

	# Non-destructive check: second sync must not overwrite filled executive_pitch.
	fake_proj["premise"] = "SHOULD NOT OVERWRITE"
	tab.call("sync_from_project", fake_proj)
	var after_second: Dictionary = tab.call("get_gdd_data")
	_check(
		str(after_second.get("executive_pitch", "")) == "Escape the sunken lab.",
		"sync does not wipe existing executive_pitch"
	)
	tab.queue_free()
