## Headless unit tests for bilingual project templates, RefMediaLoader res:// fallback, and ProjectsTab UI.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ProjectTemplatesCls = preload("res://scripts/data/project_templates.gd")
const RefMediaLoaderCls = preload("res://scripts/ui/ref_media_loader.gd")
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

const EXPECTED_GENRE_IDS: Array[String] = [
	"action_adventure_slice",
	"narrative_rpg_quest",
	"survival_horror_chapter",
	"mystery_investigation_case"
]

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Bilingual Project Templates & RefMediaLoader Test Suite ===")
	_run_all_tests()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	_test_catalog_completeness()
	_test_blank_backwards_compatibility()
	_test_genre_templates_en_and_ru()
	_test_dimension_override_safety()
	_test_ref_media_loader_res_buffer_fallback()
	_test_projects_tab_template_selector()


func _test_catalog_completeness() -> void:
	var en_list: Array[Dictionary] = ProjectTemplatesCls.get_templates("en")
	var ru_list: Array[Dictionary] = ProjectTemplatesCls.get_templates("ru")
	_check(en_list.size() == 5 and ru_list.size() == 5, "Template catalog has 5 entries (blank + 4 genres)")
	if en_list.is_empty() or ru_list.is_empty():
		return
	_check(
		str(en_list[0].get("id", "")) == "blank",
		"First template entry is 'blank'"
	)
	_check(
		str(en_list[0].get("title", "")) != str(ru_list[0].get("title", "")),
		"Blank template title is localized between EN and RU"
	)
	for gid: String in EXPECTED_GENRE_IDS:
		var raw: Dictionary = ProjectTemplatesCls.get_template(gid)
		_check(not raw.is_empty(), "Template '%s' exists in catalog" % gid)


func _test_blank_backwards_compatibility() -> void:
	var p_default: Dictionary = ProjectSchemaCls.create_game_project(
		"__tpl_blank_default", "Blank Default", "Chapter 1", 3, 3, 4, "Custom premise"
	)
	var p_blank: Dictionary = ProjectSchemaCls.create_game_project(
		"__tpl_blank_explicit", "Blank Explicit", "Chapter 1", 3, 3, 4, "Custom premise", "blank", "en"
	)
	for pair: Array in [["default", p_default], ["blank", p_blank]]:
		var label: String = str(pair[0])
		var proj: Dictionary = pair[1] as Dictionary
		var chs: Array = proj.get("chapters", []) as Array
		var ch1: Dictionary = chs[0] as Dictionary
		var cells: Dictionary = (ch1.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
		var bible: Dictionary = proj.get("bible", {}) as Dictionary
		var rb: Dictionary = ch1.get("ref_board", {}) as Dictionary
		_check(
			str(ch1.get("framework_id", "")) == "none"
			and str(ch1.get("subtype", "")) == ""
			and cells.is_empty()
			and (bible.get("entities", []) as Array).is_empty()
			and str(bible.get("characters", "")).is_empty()
			and (rb.get("groups", []) as Array).is_empty(),
			"ProjectSchema.create_game_project (%s) produces exact empty V2 project" % label
		)


func _test_genre_templates_en_and_ru() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	_check(ds != null, "DataStore autoload is available")
	if ds == null:
		return
	var orig_lang: String = str(ds.get(&"language"))
	var fw_data: Dictionary = ds.get(&"frameworks_data") as Dictionary
	var created_ids: Array[String] = []

	for lang: String in ["en", "ru"]:
		ds.call(&"set_language", lang)
		for gid: String in EXPECTED_GENRE_IDS:
			var raw: Dictionary = ProjectTemplatesCls.get_template(gid)
			var acts: int = int(raw.get("acts", 3))
			var cols: int = int(raw.get("cols", 3))
			var rows: int = int(raw.get("rows", 4))
			var proj: Dictionary = ds.call(
				&"create_project", "Test_%s_%s" % [gid, lang], acts, cols, rows, "", "Chapter 1", gid
			) as Dictionary
			var pid: String = str(proj.get("id", ""))
			if not pid.is_empty():
				created_ids.append(pid)
			var chs: Array = proj.get("chapters", []) as Array
			_check(not proj.is_empty() and chs.size() == 1, "[%s][%s] created valid V2 project" % [lang, gid])
			if chs.is_empty():
				continue
			var ch1: Dictionary = chs[0] as Dictionary
			var fw_id: String = str(ch1.get("framework_id", ""))
			var subtype: String = str(ch1.get("subtype", ""))
			var fw_valid: bool = fw_data.has(fw_id)
			var sub_valid: bool = false
			if fw_valid:
				var subs: Array = ds.call(&"get_framework_subtypes", fw_id, lang) as Array
				for sv: Variant in subs:
					if sv is Dictionary and str((sv as Dictionary).get("id", "")) == subtype:
						sub_valid = true
						break
			_check(
				fw_valid and sub_valid,
				"[%s][%s] binds valid framework '%s' / subtype '%s'" % [lang, gid, fw_id, subtype]
			)
			var cells: Dictionary = (ch1.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
			_check(
				cells.size() >= 3 and cells.size() <= 5,
				"[%s][%s] populates 3..5 anchor beats (got %d)" % [lang, gid, cells.size()]
			)
			var bible: Dictionary = proj.get("bible", {}) as Dictionary
			var ents: Array = bible.get("entities", []) as Array
			_check(
				not str(bible.get("characters", "")).is_empty()
				and not str(bible.get("gameplay_mechanics", "")).is_empty()
				and ents.size() >= 2 and ents.size() <= 3,
				"[%s][%s] populates Game Bible prompts and 2..3 entities (got %d)" % [
					lang, gid, ents.size()
				]
			)
			var rb: Dictionary = ch1.get("ref_board", {}) as Dictionary
			var groups: Array = rb.get("groups", []) as Array
			_check(
				groups.size() == 2 and (rb.get("images", []) as Array).is_empty(),
				"[%s][%s] creates 2 named Ref Board groups ready for images" % [lang, gid]
			)
			if lang == "ru":
				var first_grp_title: String = str((groups[0] as Dictionary).get("title", "")) if not groups.is_empty() else ""
				_check(
					_contains_cyrillic(first_grp_title)
					and _contains_cyrillic(str(ch1.get("title", ""))),
					"[ru][%s] chapter title and Ref Board group titles are localized in Russian" % gid
				)

	for pid: String in created_ids:
		ds.call(&"delete_project", pid)
	if str(ds.get(&"language")) != orig_lang:
		ds.call(&"set_language", orig_lang)


func _test_dimension_override_safety() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"__tpl_small_override", "Small Override", "My Custom Ch 1", 1, 2, 2,
		"My custom premise", "narrative_rpg_quest", "en"
	)
	var ch1: Dictionary = (proj.get("chapters", []) as Array)[0] as Dictionary
	var mat: Dictionary = ch1.get("matrix", {}) as Dictionary
	var cells: Dictionary = mat.get("cells", {}) as Dictionary
	_check(
		int(mat.get("act_count", 0)) == 1
		and int(mat.get("cols_per_act", 0)) == 2
		and int(mat.get("rows", 0)) == 2,
		"User-overridden matrix dimensions are preserved on template projects"
	)
	_check(
		str(proj.get("premise", "")) == "My custom premise"
		and str(ch1.get("title", "")) == "My Custom Ch 1",
		"User-supplied premise and first chapter title override template defaults"
	)
	var all_in_bounds: bool = not cells.is_empty()
	for k: Variant in cells.keys():
		if not str(k).begins_with("a0_"):
			all_in_bounds = false
	_check(all_in_bounds, "Out-of-bounds template anchor beats are safely filtered when grid shrinks")


func _test_ref_media_loader_res_buffer_fallback() -> void:
	var loader: RefMediaLoaderCls = RefMediaLoaderCls.new()
	var gen: int = loader.bump_generation()
	var res_path: String = "res://assets/starter_refs/ch1_storm_pier.png"
	var decoded: Dictionary = loader._decode_and_resize_image(res_path, gen)
	_check(
		bool(decoded.get("ok", false)) and decoded.get("image") is Image,
		"RefMediaLoader decodes bundled res:// PNG via FileAccess.get_file_as_bytes fallback"
	)
	var valid_ext: bool = SafeLauncherCls.is_valid_media_path(
		res_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS, true
	)
	_check(valid_ext, "SafeLauncher accepts bundled starter PNG for external OS viewer")


func _test_projects_tab_template_selector() -> void:
	var ds: Node = root.get_node_or_null(^"/root/DataStore")
	if ds == null:
		return
	var orig_lang: String = str(ds.get(&"language"))
	ds.call(&"set_language", "en")
	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (pt_res is PackedScene):
		_check(false, "projects_tab.tscn failed to load")
		return
	var pt: Control = (pt_res as PackedScene).instantiate() as Control
	root.add_child(pt)
	var tpl_opt: OptionButton = pt.get(&"_template_option") as OptionButton
	var tpl_preview: Label = pt.get(&"_template_preview_label") as Label
	var acts_spin: SpinBox = pt.get(&"_acts_spin") as SpinBox
	var cols_spin: SpinBox = pt.get(&"_cols_spin") as SpinBox
	var rows_spin: SpinBox = pt.get(&"_rows_spin") as SpinBox
	_check(
		tpl_opt != null and tpl_opt.item_count == 5 and tpl_preview != null,
		"ProjectsTab exposes ProjectTemplateOption (5 items) and TemplatePreviewLabel"
	)
	# Select Narrative RPG Quest Arc (index 2 -> 3x4x5)
	tpl_opt.select(2)
	pt.call(&"_on_template_selected", 2)
	_check(
		int(acts_spin.value) == 3 and int(cols_spin.value) == 4 and int(rows_spin.value) == 5,
		"Selecting Narrative RPG template updates matrix dimensions to 3x4x5"
	)
	_check(
		tpl_preview.text.contains("Booker"),
		"Template preview label displays selected template summary in EN"
	)
	# Switch to RU -> keeps selection and translates preview
	ds.call(&"set_language", "ru")
	_check(
		str(pt.call(&"_get_selected_template_id")) == "narrative_rpg_quest"
		and _contains_cyrillic(tpl_preview.text),
		"Switching to RU preserves selected template ID and localizes preview label"
	)
	ds.call(&"set_language", orig_lang)
	root.remove_child(pt)
	pt.free()


func _contains_cyrillic(text: String) -> bool:
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if code >= 0x0400 and code <= 0x04FF:
			return true
	return false
