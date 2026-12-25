## Automated verification for unified Screenplay font scaling and monospace theme configuration.
extends SceneTree

const EXPECTED_MONO_STACK: Array[String] = [
	"Courier Prime",
	"JetBrains Mono",
	"Cascadia Mono",
	"DejaVu Sans Mono",
	"Liberation Mono",
	"Menlo",
	"Consolas",
	"monospace",
]

const PREVIEW_SIZE_KEYS: Array[StringName] = [
	&"normal_font_size",
	&"bold_font_size",
	&"italics_font_size",
	&"bold_italics_font_size",
	&"mono_font_size",
]

var _done: bool = false
var _passed: int = 0
var _failed: int = 0


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_run_all()
	print("test_screenplay_font_scaling: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % msg)
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _run_all() -> void:
	_test_theme_monospace()
	_test_screenplay_and_settings_sync()
	_test_existing_theme_and_codeedit_suites()


func _test_theme_monospace() -> void:
	var tb_gd: GDScript = ResourceLoader.load("res://scripts/ui/theme_builder.gd") as GDScript
	_check(tb_gd != null, "ThemeBuilder script loads")
	if tb_gd == null:
		return
	var built: Theme = tb_gd.call(&"build_dark_pro_theme") as Theme
	var saved: Theme = ResourceLoader.load("res://resources/dark_pro_theme.tres") as Theme
	_check(built != null and saved != null, "Built and saved dark_pro_theme resources load")
	if built == null or saved == null:
		return
	for pair: Array in [["built", built], ["saved", saved]]:
		var label: String = str(pair[0])
		var theme: Theme = pair[1] as Theme
		_verify_theme_fonts(label, theme)


func _verify_theme_fonts(label: String, theme: Theme) -> void:
	var ce_font: Font = theme.get_font(&"font", &"CodeEdit")
	_check(
		theme.has_font(&"font", &"CodeEdit") and _is_expected_mono(ce_font, 400, false),
		"%s theme assigns regular monospace SystemFont stack to CodeEdit" % label
	)
	_check(
		theme.get_type_variation_base(&"ScreenplayPreview") == &"RichTextLabel",
		"%s theme defines ScreenplayPreview variation inheriting RichTextLabel" % label
	)
	var expected_slots: Array[Array] = [
		[&"normal_font", 400, false],
		[&"bold_font", 700, false],
		[&"italics_font", 400, true],
		[&"bold_italics_font", 700, true],
		[&"mono_font", 400, false],
	]
	for slot: Array in expected_slots:
		var key: StringName = slot[0]
		var weight: int = int(slot[1])
		var italic: bool = bool(slot[2])
		var f: Font = theme.get_font(key, &"ScreenplayPreview")
		_check(
			theme.has_font(key, &"ScreenplayPreview") and _is_expected_mono(f, weight, italic),
			"%s theme ScreenplayPreview/%s matches monospace (%d, italic=%s)" % [
				label, String(key), weight, str(italic)
			]
		)
	_check(
		not theme.has_font(&"normal_font", &"RichTextLabel")
		and not theme.has_font(&"bold_font", &"RichTextLabel")
		and not theme.has_font(&"italics_font", &"RichTextLabel"),
		"%s theme leaves base RichTextLabel proportional (no font overrides)" % label
	)


func _is_expected_mono(font: Font, weight: int, italic: bool) -> bool:
	if not (font is SystemFont):
		return false
	var sf: SystemFont = font as SystemFont
	if sf.font_weight != weight or sf.font_italic != italic:
		return false
	var names: PackedStringArray = sf.font_names
	if names.size() != EXPECTED_MONO_STACK.size():
		return false
	for i: int in range(EXPECTED_MONO_STACK.size()):
		if names[i] != EXPECTED_MONO_STACK[i]:
			return false
	return true


func _test_screenplay_and_settings_sync() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload is available")
	if ds == null:
		return

	var orig_scale: float = float(ds.get(&"ui_scale"))
	var orig_font: int = int(ds.get(&"editor_font_size"))

	var sp_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	var set_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/ai_settings_tab.tscn"
	) as PackedScene
	_check(sp_scene != null and set_scene != null, "ScreenplayTab and AISettingsTab scenes load")
	if sp_scene == null or set_scene == null:
		return

	ds.call(&"set_editor_font_size", 16)
	var sp_tab: Node = sp_scene.instantiate()
	var set_tab: Node = set_scene.instantiate()
	root.add_child(sp_tab)
	root.add_child(set_tab)

	var script_edit: CodeEdit = sp_tab.find_child("ScriptEdit", true, false) as CodeEdit
	var preview_rich: RichTextLabel = sp_tab.find_child("PreviewRich", true, false) as RichTextLabel
	var status_lbl: Label = sp_tab.find_child("StatusLabel", true, false) as Label
	var font_spin: SpinBox = set_tab.find_child("EditorFontSpin", true, false) as SpinBox

	_check(
		script_edit != null and preview_rich != null and status_lbl != null and font_spin != null,
		"ScreenplayTab and AISettingsTab font controls exist"
	)
	if script_edit == null or preview_rich == null or status_lbl == null or font_spin == null:
		root.remove_child(sp_tab)
		root.remove_child(set_tab)
		sp_tab.free()
		set_tab.free()
		return

	_check(
		preview_rich.theme_type_variation == &"ScreenplayPreview",
		"PreviewRich uses theme_type_variation = &'ScreenplayPreview'"
	)
	_check(
		_all_font_sizes_equal(script_edit, preview_rich, 16),
		"ScreenplayTab applies persisted DataStore.editor_font_size (16) on _ready()"
	)

	# Changing UI scale emits Events.ui_scale_changed(float) - must not error and preserves font size.
	var new_scale: float = 1.15 if not is_equal_approx(orig_scale, 1.15) else 1.0
	ds.call(&"set_ui_scale", new_scale)
	_check(
		_all_font_sizes_equal(script_edit, preview_rich, 16),
		"Events.ui_scale_changed from set_ui_scale keeps ScriptEdit and PreviewRich synced"
	)

	# Changing EditorFontSpin in Settings updates DataStore, ScriptEdit, and all 5 PreviewRich sizes.
	font_spin.value = 22.0
	_check(
		int(ds.get(&"editor_font_size")) == 22
		and _all_font_sizes_equal(script_edit, preview_rich, 22),
		"EditorFontSpin=22 syncs DataStore, ScriptEdit, and all 5 PreviewRich overrides"
	)

	# zoom_in from 22 -> 24, then zoom_in again clamps at 24.
	sp_tab.call(&"handle_shortcut_action", &"zoom_in")
	_check(
		int(ds.get(&"editor_font_size")) == 24
		and int(roundf(font_spin.value)) == 24
		and _all_font_sizes_equal(script_edit, preview_rich, 24)
		and "24" in status_lbl.text,
		"zoom_in steps 22 -> 24 and syncs EditorFontSpin, PreviewRich, and StatusLabel"
	)
	sp_tab.call(&"handle_shortcut_action", &"zoom_in")
	_check(
		int(ds.get(&"editor_font_size")) == 24
		and _all_font_sizes_equal(script_edit, preview_rich, 24),
		"zoom_in clamps at DataStore.EDITOR_FONT_MAX (24)"
	)

	# zoom_reset returns to DataStore.EDITOR_FONT_DEFAULT (14).
	sp_tab.call(&"handle_shortcut_action", &"zoom_reset")
	_check(
		int(ds.get(&"editor_font_size")) == 14
		and int(roundf(font_spin.value)) == 14
		and _all_font_sizes_equal(script_edit, preview_rich, 14)
		and "14" in status_lbl.text,
		"zoom_reset resets to 14 and syncs EditorFontSpin, ScriptEdit, PreviewRich, StatusLabel"
	)

	# zoom_out steps 14 -> 12, then clamps at 12.
	sp_tab.call(&"handle_shortcut_action", &"zoom_out")
	sp_tab.call(&"handle_shortcut_action", &"zoom_out")
	_check(
		int(ds.get(&"editor_font_size")) == 12
		and int(roundf(font_spin.value)) == 12
		and _all_font_sizes_equal(script_edit, preview_rich, 12),
		"zoom_out steps to and clamps at DataStore.EDITOR_FONT_MIN (12)"
	)

	# Verify persistence across settings reload.
	sp_tab.call(&"handle_shortcut_action", &"zoom_in")
	sp_tab.call(&"handle_shortcut_action", &"zoom_in")
	sp_tab.call(&"handle_shortcut_action", &"zoom_in")
	ds.call(&"_load_settings")
	_check(
		int(ds.get(&"editor_font_size")) == 18,
		"Shortcut-adjusted editor_font_size (18) persists across settings reload"
	)

	root.remove_child(sp_tab)
	root.remove_child(set_tab)
	sp_tab.free()
	set_tab.free()

	ds.call(&"set_ui_scale", orig_scale)
	ds.call(&"set_editor_font_size", orig_font)


func _all_font_sizes_equal(
	script_edit: CodeEdit,
	preview_rich: RichTextLabel,
	expected: int
) -> bool:
	if script_edit.get_theme_font_size(&"font_size") != expected:
		return false
	for key: StringName in PREVIEW_SIZE_KEYS:
		if preview_rich.get_theme_font_size(key) != expected:
			return false
	return true


func _test_existing_theme_and_codeedit_suites() -> void:
	var contrast_gd: GDScript = ResourceLoader.load(
		"res://tests/smoke_theme_contrast.gd"
	) as GDScript
	if contrast_gd != null:
		contrast_gd.call(&"run_all", _check)
	var codeedit_gd: GDScript = ResourceLoader.load(
		"res://tests/smoke_codeedit_checks.gd"
	) as GDScript
	if codeedit_gd != null:
		codeedit_gd.call(&"_test_script_code_edit_v22", _check)
