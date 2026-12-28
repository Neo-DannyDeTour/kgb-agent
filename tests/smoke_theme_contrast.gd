## WCAG 2.1 AA contrast and dark_pro_theme.tres parity checks for `tests/smoke_test.gd`.
extends RefCounted

## Minimum WCAG 2.1 AA contrast ratio for normal-sized text.
const MIN_TEXT_CONTRAST: float = 4.5

## Minimum WCAG 2.1 AA contrast ratio for UI component boundaries and graphics.
const MIN_UI_CONTRAST: float = 3.0

## Path to the serialized Dark Pro theme resource on disk.
const THEME_RESOURCE_PATH: String = "res://resources/dark_pro_theme.tres"


## Runs all Dark Pro theme WCAG 2.1 contrast and serialized resource parity assertions.
static func run_all(check_fn: Callable) -> void:
	var built: Theme = ThemeBuilder.build_dark_pro_theme()
	_test_token_contrast(check_fn)
	_test_theme_stylebox_contrast(built, check_fn)
	_test_checkbox_and_checkbutton_styles(built, check_fn)
	_test_saved_theme_matches_builder(built, check_fn)


## Converts a single sRGB channel in [0.0, 1.0] to linear light per WCAG 2.1.
static func _srgb_to_linear(channel: float) -> float:
	if channel <= 0.04045:
		return channel / 12.92
	return pow((channel + 0.055) / 1.055, 2.4)


## Computes WCAG 2.1 relative luminance for an opaque sRGB [Color].
static func relative_luminance(col: Color) -> float:
	var r: float = _srgb_to_linear(col.r)
	var g: float = _srgb_to_linear(col.g)
	var b: float = _srgb_to_linear(col.b)
	return 0.2126 * r + 0.7152 * g + 0.0722 * b


## Computes WCAG 2.1 contrast ratio between foreground and background colors.
static func contrast_ratio(fg: Color, bg: Color) -> float:
	var eff_fg: Color = fg if fg.a >= 0.999 else bg.lerp(fg, fg.a)
	var l1: float = relative_luminance(eff_fg)
	var l2: float = relative_luminance(bg)
	var lighter: float = maxf(l1, l2)
	var darker: float = minf(l1, l2)
	return (lighter + 0.05) / (darker + 0.05)


## Verifies core ThemeBuilder text and UI boundary token pairs meet WCAG 2.1 AA.
static func _test_token_contrast(check_fn: Callable) -> void:
	var text_pairs: Array[Array] = [
		["TEXT_PRIMARY on BG_BASE", ThemeBuilder.TEXT_PRIMARY, ThemeBuilder.BG_BASE],
		["TEXT_PRIMARY on BG_PANEL", ThemeBuilder.TEXT_PRIMARY, ThemeBuilder.BG_PANEL],
		["TEXT_PRIMARY on BG_ELEVATED", ThemeBuilder.TEXT_PRIMARY, ThemeBuilder.BG_ELEVATED],
		["TEXT_PRIMARY on BG_HOVER", ThemeBuilder.TEXT_PRIMARY, ThemeBuilder.BG_HOVER],
		[
			"TEXT_PRIMARY on ACCENT_PRESSED",
			ThemeBuilder.TEXT_PRIMARY,
			ThemeBuilder.ACCENT_PRESSED
		],
		["TEXT_MUTED on BG_BASE", ThemeBuilder.TEXT_MUTED, ThemeBuilder.BG_BASE],
		["TEXT_MUTED on BG_PANEL", ThemeBuilder.TEXT_MUTED, ThemeBuilder.BG_PANEL]
	]
	for pair: Array in text_pairs:
		var label: String = str(pair[0])
		var fg: Color = pair[1]
		var bg: Color = pair[2]
		var ratio: float = contrast_ratio(fg, bg)
		check_fn.call(
			ratio >= MIN_TEXT_CONTRAST,
			"WCAG AA text %s >= %.1f:1 (got %.2f:1)" % [label, MIN_TEXT_CONTRAST, ratio]
		)

	var ui_pairs: Array[Array] = [
		["BORDER on BG_BASE", ThemeBuilder.BORDER, ThemeBuilder.BG_BASE],
		["BORDER on BG_PANEL", ThemeBuilder.BORDER, ThemeBuilder.BG_PANEL],
		["BORDER on BG_ELEVATED", ThemeBuilder.BORDER, ThemeBuilder.BG_ELEVATED],
		["ACCENT on BG_BASE", ThemeBuilder.ACCENT, ThemeBuilder.BG_BASE],
		["ACCENT_PRESSED on BG_BASE", ThemeBuilder.ACCENT_PRESSED, ThemeBuilder.BG_BASE]
	]
	for pair: Array in ui_pairs:
		var label: String = str(pair[0])
		var fg: Color = pair[1]
		var bg: Color = pair[2]
		var ratio: float = contrast_ratio(fg, bg)
		check_fn.call(
			ratio >= MIN_UI_CONTRAST,
			"WCAG AA UI %s >= %.1f:1 (got %.2f:1)" % [label, MIN_UI_CONTRAST, ratio]
		)


## Verifies interactive control styleboxes built by ThemeBuilder pass WCAG 2.1 AA.
static func _test_theme_stylebox_contrast(built: Theme, check_fn: Callable) -> void:
	var btn_pressed: StyleBoxFlat = built.get_stylebox(&"pressed", &"Button") as StyleBoxFlat
	var btn_fg: Color = built.get_color(&"font_pressed_color", &"Button")
	var btn_ratio: float = (
		contrast_ratio(btn_fg, btn_pressed.bg_color) if btn_pressed != null else 0.0
	)
	check_fn.call(
		btn_ratio >= MIN_TEXT_CONTRAST,
		"Theme Button pressed text contrast >= 4.5:1 (got %.2f:1)" % btn_ratio
	)

	var popup_hov: StyleBoxFlat = built.get_stylebox(&"hover", &"PopupMenu") as StyleBoxFlat
	var popup_fg: Color = built.get_color(&"font_hover_color", &"PopupMenu")
	var popup_ratio: float = (
		contrast_ratio(popup_fg, popup_hov.bg_color) if popup_hov != null else 0.0
	)
	check_fn.call(
		popup_ratio >= MIN_TEXT_CONTRAST,
		"Theme PopupMenu hover text contrast >= 4.5:1 (got %.2f:1)" % popup_ratio
	)

	var prog_fill: StyleBoxFlat = built.get_stylebox(&"fill", &"ProgressBar") as StyleBoxFlat
	var prog_bg: StyleBoxFlat = built.get_stylebox(&"background", &"ProgressBar") as StyleBoxFlat
	var prog_fg: Color = built.get_color(&"font_color", &"ProgressBar")
	var prog_txt_ratio: float = (
		contrast_ratio(prog_fg, prog_fill.bg_color) if prog_fill != null else 0.0
	)
	var prog_ui_ratio: float = (
		contrast_ratio(prog_fill.bg_color, prog_bg.bg_color)
		if (prog_fill != null and prog_bg != null) else 0.0
	)
	check_fn.call(
		prog_txt_ratio >= MIN_TEXT_CONTRAST and prog_ui_ratio >= MIN_UI_CONTRAST,
		"Theme ProgressBar fill passes text (%.2f:1) & UI (%.2f:1)" % [
			prog_txt_ratio, prog_ui_ratio
		]
	)

	var rtl_focus: StyleBoxFlat = built.get_stylebox(&"focus", &"RichTextLabel") as StyleBoxFlat
	var rtl_ratio: float = (
		contrast_ratio(rtl_focus.border_color, rtl_focus.bg_color) if rtl_focus != null else 0.0
	)
	var rtl_border_ok: bool = rtl_focus != null and (
		rtl_focus.border_color.is_equal_approx(ThemeBuilder.FOCUS_RING)
		or rtl_focus.border_color.is_equal_approx(ThemeBuilder.ACCENT)
	)
	check_fn.call(
		rtl_border_ok and rtl_ratio >= MIN_UI_CONTRAST,
		"Theme RichTextLabel focus uses high-contrast ring border (%.2f:1)" % rtl_ratio
	)

	var sb_grab: StyleBoxFlat = built.get_stylebox(&"grabber", &"VScrollBar") as StyleBoxFlat
	var sb_track: StyleBoxFlat = built.get_stylebox(&"scroll", &"VScrollBar") as StyleBoxFlat
	var sb_ratio: float = (
		contrast_ratio(sb_grab.bg_color, sb_track.bg_color)
		if (sb_grab != null and sb_track != null) else 0.0
	)
	check_fn.call(
		sb_ratio >= MIN_UI_CONTRAST,
		"Theme VScrollBar grabber contrast >= 3.0:1 (got %.2f:1)" % sb_ratio
	)


## Verifies CheckBox and CheckButton define explicit uniform states with non-accent hover.
static func _test_checkbox_and_checkbutton_styles(built: Theme, check_fn: Callable) -> void:
	var state_names: Array[StringName] = [
		&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"
	]
	for ctrl_type: StringName in [&"CheckBox", &"CheckButton"]:
		var all_explicit: bool = true
		var margins_equal: bool = true
		var hover_non_accent: bool = true
		var base_margins: Vector4 = Vector4.ZERO
		var first_set: bool = false
		for st: StringName in state_names:
			if not built.has_stylebox(st, ctrl_type):
				all_explicit = false
				continue
			var sb: StyleBoxFlat = built.get_stylebox(st, ctrl_type) as StyleBoxFlat
			if sb == null:
				all_explicit = false
				continue
			var m: Vector4 = Vector4(
				sb.content_margin_left,
				sb.content_margin_top,
				sb.content_margin_right,
				sb.content_margin_bottom
			)
			if not first_set:
				base_margins = m
				first_set = true
			elif not m.is_equal_approx(base_margins):
				margins_equal = false
			if st == &"hover" or st == &"hover_pressed":
				var is_accent: bool = (
					_colors_close(sb.bg_color, ThemeBuilder.ACCENT)
					or _colors_close(sb.bg_color, ThemeBuilder.ACCENT_PRESSED)
				)
				if is_accent or sb.bg_color.a >= 0.25:
					hover_non_accent = false
		check_fn.call(
			all_explicit and margins_equal and hover_non_accent,
			"%s defines explicit states with equal margins and non-accent hover" % String(ctrl_type)
		)


## Verifies `resources/dark_pro_theme.tres` matches `ThemeBuilder.build_dark_pro_theme()`.
static func _test_saved_theme_matches_builder(built: Theme, check_fn: Callable) -> void:
	var saved_res: Resource = ResourceLoader.load(THEME_RESOURCE_PATH)
	check_fn.call(saved_res is Theme, "dark_pro_theme.tres loads as Theme")
	if not (saved_res is Theme):
		return
	var saved: Theme = saved_res
	check_fn.call(
		saved.default_font_size == built.default_font_size,
		"dark_pro_theme.tres default_font_size matches ThemeBuilder"
	)

	var mismatches: PackedStringArray = PackedStringArray()
	for type_name: String in built.get_type_list():
		var t_sn: StringName = StringName(type_name)
		for col_name: String in built.get_color_list(type_name):
			var c_sn: StringName = StringName(col_name)
			var b_col: Color = built.get_color(c_sn, t_sn)
			var s_col: Color = saved.get_color(c_sn, t_sn)
			if not saved.has_color(c_sn, t_sn) or not _colors_close(b_col, s_col):
				mismatches.append("%s/colors/%s" % [type_name, col_name])
		for sb_name: String in built.get_stylebox_list(type_name):
			var sb_sn: StringName = StringName(sb_name)
			if not saved.has_stylebox(sb_sn, t_sn):
				mismatches.append("%s/styles/%s (missing)" % [type_name, sb_name])
				continue
			var b_sb: StyleBox = built.get_stylebox(sb_sn, t_sn)
			var s_sb: StyleBox = saved.get_stylebox(sb_sn, t_sn)
			if not _styleboxes_match(b_sb, s_sb):
				mismatches.append("%s/styles/%s" % [type_name, sb_name])
	check_fn.call(
		mismatches.is_empty(),
		"dark_pro_theme.tres matches ThemeBuilder.build_dark_pro_theme() (%s)" % (
			"OK" if mismatches.is_empty() else ", ".join(mismatches)
		)
	)


## Compares two colors with small floating-point tolerance for `.tres` serialization.
static func _colors_close(a: Color, b: Color) -> bool:
	return (
		absf(a.r - b.r) < 0.001
		and absf(a.g - b.g) < 0.001
		and absf(a.b - b.b) < 0.001
		and absf(a.a - b.a) < 0.001
	)


## Compares key color and geometry properties of two [StyleBox] instances.
static func _styleboxes_match(a: StyleBox, b: StyleBox) -> bool:
	if a is StyleBoxFlat and b is StyleBoxFlat:
		var fa: StyleBoxFlat = a
		var fb: StyleBoxFlat = b
		return (
			_colors_close(fa.bg_color, fb.bg_color)
			and _colors_close(fa.border_color, fb.border_color)
			and fa.draw_center == fb.draw_center
		)
	if a is StyleBoxLine and b is StyleBoxLine:
		var la: StyleBoxLine = a
		var lb: StyleBoxLine = b
		return _colors_close(la.color, lb.color) and la.vertical == lb.vertical
	return false
