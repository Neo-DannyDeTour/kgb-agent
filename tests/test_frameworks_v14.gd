## Verification suite for v1.4 Frameworks & Craft overhaul.
extends SceneTree

const FRAMEWORKS_JSON_PATH: String = "res://data/frameworks.json"
const TAB_SCENE_PATH: String = "res://scenes/tabs/frameworks_lessons_tab.tscn"
const TAB_SCRIPT_PATH: String = "res://scripts/tabs/frameworks_lessons_tab.gd"
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

const EXPECTED_UI_IDS: Array[String] = [
	"campbell", "harmon", "borges", "booker", "vonnegut",
	"polti", "aristotle", "save_the_cat", "act_structures"
]
const REQUIRED_RM_EPS: Array[String] = ["S01E01", "S02E04", "S03E03", "S04E06"]
const REQUIRED_COMMUNITY_EPS: Array[String] = ["S01E23", "S02E06", "S03E04"]

var _passed: int = 0
var _failed: int = 0
var _started: bool = false


## Runs schema, EN/RU parity, URL, and scene checks once autoloads are ready.
func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run_all()
	print("test_frameworks_v14: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


## Logs and counts one assertion result.
func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL: %s" % msg)


## Runs all data and UI verification steps.
func _run_all() -> void:
	_test_framework_defs_omit_propp()
	var data: Dictionary = _load_frameworks_json()
	_check(not data.is_empty(), "frameworks.json parses as non-empty Dictionary")
	_check(data.has("propp"), "frameworks.json retains propp key for backward compatibility")
	if not data.is_empty():
		_test_enriched_sections(data)
		_test_harmon_case_studies(data)
	_test_scene_integration()


## Verifies Propp is removed from FRAMEWORK_DEFS and all 9 expected IDs remain.
func _test_framework_defs_omit_propp() -> void:
	var script_res: Resource = ResourceLoader.load(TAB_SCRIPT_PATH)
	_check(script_res is GDScript, "Loaded frameworks_lessons_tab.gd")
	if not (script_res is GDScript):
		return
	var fw_script: GDScript = script_res
	var consts: Dictionary = fw_script.get_script_constant_map()
	var defs_var: Variant = consts.get("FRAMEWORK_DEFS")
	_check(defs_var is Array, "FRAMEWORK_DEFS constant exists")
	if not (defs_var is Array):
		return
	var defs: Array = defs_var
	var ids: Array[String] = []
	for item_var: Variant in defs:
		if item_var is Dictionary:
			var d: Dictionary = item_var
			ids.append(str(d.get("id", "")))
	_check(not ids.has("propp"), "Propp removed from FRAMEWORK_DEFS")
	_check(ids.size() == EXPECTED_UI_IDS.size(), "FRAMEWORK_DEFS has 9 entries")
	for exp_id: String in EXPECTED_UI_IDS:
		_check(ids.has(exp_id), "FRAMEWORK_DEFS contains %s" % exp_id)


## Parses `res://data/frameworks.json` into a Dictionary.
func _load_frameworks_json() -> Dictionary:
	if not FileAccess.file_exists(FRAMEWORKS_JSON_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FRAMEWORKS_JSON_PATH))
	return parsed if parsed is Dictionary else {}


## Validates quotes, articles, and videos EN/RU parity and https:// URLs.
func _test_enriched_sections(data: Dictionary) -> void:
	for fw_id: String in EXPECTED_UI_IDS:
		var fw_var: Variant = data.get(fw_id)
		_check(fw_var is Dictionary, "frameworks.json has dict for %s" % fw_id)
		if not (fw_var is Dictionary):
			continue
		var fw: Dictionary = fw_var
		_check_quotes(fw_id, fw.get("quotes"))
		_check_links(fw_id, "articles", fw.get("articles"))
		_check_links(fw_id, "videos", fw.get("videos"))


## Checks quotes array structure and EN/RU parity.
func _check_quotes(fw_id: String, quotes_var: Variant) -> void:
	_check(quotes_var is Array and not (quotes_var as Array).is_empty(), "%s has quotes" % fw_id)
	if not (quotes_var is Array):
		return
	var arr: Array = quotes_var
	for i: int in range(arr.size()):
		var q_var: Variant = arr[i]
		_check(q_var is Dictionary, "%s.quotes[%d] is Dictionary" % [fw_id, i])
		if not (q_var is Dictionary):
			continue
		var q: Dictionary = q_var
		_check(_non_empty(q, "text") and _non_empty(q, "text_ru"), "%s.quotes[%d] EN/RU" % [fw_id, i])
		_check(_non_empty(q, "author") and _non_empty(q, "source"), "%s.quotes[%d] meta" % [fw_id, i])


## Checks articles/videos array structure, EN/RU parity, and valid https:// URLs.
func _check_links(fw_id: String, key: String, list_var: Variant) -> void:
	_check(list_var is Array and not (list_var as Array).is_empty(), "%s has %s" % [fw_id, key])
	if not (list_var is Array):
		return
	var arr: Array = list_var
	for i: int in range(arr.size()):
		var item_var: Variant = arr[i]
		_check(item_var is Dictionary, "%s.%s[%d] is Dictionary" % [fw_id, key, i])
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var tag: String = "%s.%s[%d]" % [fw_id, key, i]
		_check(_non_empty(d, "title") and _non_empty(d, "title_ru"), "%s title EN/RU" % tag)
		_check(_non_empty(d, "note") and _non_empty(d, "note_ru"), "%s note EN/RU" % tag)
		var url: String = str(d.get("url", "")).strip_edges()
		_check(url.begins_with("https://"), "%s url starts with https://" % tag)
		_check(SafeLauncherCls.is_valid_web_url(url), "%s url passes SafeLauncher" % tag)


## Verifies Harmon flagship case studies cover required Rick and Morty + Community episodes.
func _test_harmon_case_studies(data: Dictionary) -> void:
	var harmon_var: Variant = data.get("harmon")
	if not (harmon_var is Dictionary):
		_check(false, "harmon missing from frameworks.json")
		return
	var harmon: Dictionary = harmon_var
	var cs_var: Variant = harmon.get("script_case_studies")
	_check(cs_var is Array, "harmon.script_case_studies is Array")
	if not (cs_var is Array):
		return
	var cs_arr: Array = cs_var
	var rm_found: Array[String] = []
	var comm_found: Array[String] = []
	for i: int in range(cs_arr.size()):
		var item_var: Variant = cs_arr[i]
		if not (item_var is Dictionary):
			_check(false, "harmon.script_case_studies[%d] is Dictionary" % i)
			continue
		var cs: Dictionary = item_var
		var show_name: String = str(cs.get("show", ""))
		var ep: String = str(cs.get("episode", ""))
		var tag: String = "harmon.cs[%s %s]" % [show_name, ep]
		if show_name == "Rick and Morty":
			rm_found.append(ep)
		elif show_name == "Community":
			comm_found.append(ep)
		_check(_non_empty(cs, "title") and _non_empty(cs, "title_ru"), "%s title EN/RU" % tag)
		_check(_non_empty(cs, "excerpt") and _non_empty(cs, "excerpt_ru"), "%s excerpt EN/RU" % tag)
		var s_url: String = str(cs.get("script_url", "")).strip_edges()
		_check(s_url.begins_with("https://"), "%s script_url https://" % tag)
		_check(SafeLauncherCls.is_valid_web_url(s_url), "%s script_url valid" % tag)
		var beats_var: Variant = cs.get("beats")
		_check(beats_var is Array and (beats_var as Array).size() == 8, "%s has 8 beats" % tag)
		if beats_var is Array:
			for b_var: Variant in (beats_var as Array):
				if b_var is Dictionary:
					var b: Dictionary = b_var
					_check(
						_non_empty(b, "summary") and _non_empty(b, "summary_ru"),
						"%s beat %s EN/RU" % [tag, str(b.get("step", ""))]
					)
	for ep: String in REQUIRED_RM_EPS:
		_check(rm_found.has(ep), "Harmon includes Rick and Morty %s" % ep)
	for ep: String in REQUIRED_COMMUNITY_EPS:
		_check(comm_found.has(ep), "Harmon includes Community %s" % ep)


## Verifies margins, meta_clicked signal, Harmon BBCode output, and OpenGddBuilderBtn signal.
func _test_scene_integration() -> void:
	var packed_res: Resource = ResourceLoader.load(TAB_SCENE_PATH)
	_check(packed_res is PackedScene, "Loaded frameworks_lessons_tab.tscn")
	if not (packed_res is PackedScene):
		return
	var packed: PackedScene = packed_res
	var tab: Node = packed.instantiate()
	root.add_child(tab)

	if tab is MarginContainer:
		var mc: MarginContainer = tab
		_check(mc.get_theme_constant(&"margin_left") == 4, "margin_left == 4")
		_check(mc.get_theme_constant(&"margin_top") == 2, "margin_top == 2")
		_check(mc.get_theme_constant(&"margin_right") == 4, "margin_right == 4")
		_check(mc.get_theme_constant(&"margin_bottom") == 4, "margin_bottom == 4")

	var rich_node: Node = tab.find_child("FrameworkDetailRich", true, false)
	_check(rich_node is RichTextLabel, "FrameworkDetailRich exists")
	if rich_node is RichTextLabel:
		var rich: RichTextLabel = rich_node
		_check(
			rich.get_signal_connection_list(&"meta_clicked").size() > 0,
			"FrameworkDetailRich.meta_clicked connected"
		)
		tab.call(&"_display_framework", 1)
		var bb: String = rich.text
		_check(bb.contains("Total Rickall"), "Harmon render includes Total Rickall")
		_check(bb.contains("Remedial Chaos Theory"), "Harmon render includes Remedial Chaos Theory")
		_check(bb.contains("[url=https://"), "Harmon render contains clickable [url=...] links")

	var builder_node: Node = tab.find_child("OpenGddBuilderBtn", true, false)
	_check(builder_node is Button, "OpenGddBuilderBtn exists")
	var events: Node = root.get_node_or_null("Events")
	if builder_node is Button and events != null:
		var captured: Array[int] = []
		var cb: Callable = func(idx: int) -> void: captured.append(idx)
		events.connect(&"switch_main_tab", cb)
		(builder_node as Button).emit_signal(&"pressed")
		events.disconnect(&"switch_main_tab", cb)
		_check(captured.size() == 1 and captured[0] == 1, "OpenGddBuilderBtn emits tab 1")

	root.remove_child(tab)
	tab.free()


## Returns true if `dict[key]` exists and is non-empty after stripping whitespace.
func _non_empty(dict: Dictionary, key: String) -> bool:
	return not str(dict.get(key, "")).strip_edges().is_empty()
