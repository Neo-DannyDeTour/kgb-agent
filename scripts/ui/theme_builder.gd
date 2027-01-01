## Builds and exports the flat dark professional UI theme (`dark_pro_theme.tres`).
class_name ThemeBuilder
extends RefCounted

## Base window background color (`#0E1014`).
const BG_BASE: Color = Color(0.054902, 0.062745, 0.078431, 1.0)

## Surface panel background color (`#161A20`).
const BG_PANEL: Color = Color(0.086275, 0.101961, 0.125490, 1.0)

## Elevated control background color (`#1E242D`).
const BG_ELEVATED: Color = Color(0.117647, 0.141176, 0.176471, 1.0)

## Subtle hover background color (`#242B36`).
const BG_HOVER: Color = Color(0.141176, 0.168627, 0.211765, 1.0)

## Primary hairline border color (`#647082`).
const BORDER: Color = Color(0.392157, 0.439216, 0.509804, 1.0)

## Primary readable foreground text (`#E6E9EF`).
const TEXT_PRIMARY: Color = Color(0.901961, 0.913725, 0.937255, 1.0)

## Muted secondary text (`#9BA3B0`).
const TEXT_MUTED: Color = Color(0.607843, 0.639216, 0.690196, 1.0)

## Primary accent blue (`#4D8BFF`).
const ACCENT: Color = Color(0.301961, 0.545098, 1.0, 1.0)

## Pressed accent blue (`#2962CC`).
const ACCENT_PRESSED: Color = Color(0.160784, 0.384314, 0.800000, 1.0)

## High-contrast keyboard focus ring color (`#BFDBFE`, >= 3.0:1 on dark and colored fills).
const FOCUS_RING: Color = Color(0.749020, 0.858824, 0.996078, 1.0)

## Status green (`#34D399`).
const STATUS_OK: Color = Color(0.203922, 0.827451, 0.600000, 1.0)

## Status amber (`#F59E0B`).
const STATUS_WARN: Color = Color(0.960784, 0.619608, 0.043137, 1.0)

## Status red (`#FC8181`, >= 4.5:1 on solid and Glass Mode button normal/hover fills).
const STATUS_ERR: Color = Color(0.988235, 0.505882, 0.505882, 1.0)

## Glass Mode diagonal gradient midpoint (`#14182A`).
const GLASS_BACKDROP_MID: Color = Color(0.078431, 0.094118, 0.164706, 1.0)

## Glass Mode dimmed translucent border (>= 3.0:1 composited over `GLASS_BACKDROP_MID`).
const GLASS_BORDER_DIM: Color = Color(0.78, 0.84, 0.94, 0.44)

## Glass Mode primary translucent border (>= 3.0:1 composited over `GLASS_BACKDROP_MID`).
const GLASS_BORDER: Color = Color(0.82, 0.88, 0.98, 0.50)

## Glass Mode elevated popup border (>= 3.0:1 composited over `GLASS_BACKDROP_MID`).
const GLASS_BORDER_POPUP: Color = Color(0.85, 0.90, 1.0, 0.56)

## Glass Mode highlighted hover/selected border (>= 3.0:1 composited over `GLASS_BACKDROP_MID`).
const GLASS_BORDER_HIGHLIGHT: Color = Color(0.50, 0.72, 1.0, 0.82)

## Glass Mode translucent surface fills.
const GLASS_BG_PANEL: Color = Color(0.086, 0.106, 0.149, 0.74)
const GLASS_BG_BASE: Color = Color(0.055, 0.071, 0.102, 0.76)
const GLASS_BG_TAB_PANEL: Color = Color(0.055, 0.071, 0.102, 0.72)
const GLASS_BG_READ_ONLY: Color = Color(0.075, 0.094, 0.133, 0.68)
const GLASS_BG_BTN_NORMAL: Color = Color(0.133, 0.165, 0.224, 0.72)
const GLASS_BG_BTN_HOVER: Color = Color(0.196, 0.247, 0.341, 0.84)
const GLASS_BG_BTN_PRESSED: Color = Color(0.161, 0.384, 0.800, 0.86)
const GLASS_BG_BTN_DISABLED: Color = Color(0.086, 0.106, 0.141, 0.50)
const GLASS_BG_POPUP: Color = Color(0.094, 0.118, 0.165, 0.86)
const GLASS_BG_POPUP_HOVER: Color = Color(0.161, 0.384, 0.800, 0.84)
const GLASS_BG_TOPBAR: Color = Color(0.075, 0.094, 0.137, 0.78)

## Ordered cross-platform monospace fallback stack with full Latin and Cyrillic coverage.
const MONOSPACE_FONT_NAMES: Array[String] = [
	"Courier Prime",
	"JetBrains Mono",
	"Cascadia Mono",
	"DejaVu Sans Mono",
	"Liberation Mono",
	"Menlo",
	"Consolas",
	"monospace",
]


## Constructs the complete flat dark professional [Theme] resource.
static func build_dark_pro_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font_size = 14

	var panel_box: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 6, 10, 8)
	var base_box: StyleBoxFlat = make_flat_box(BG_BASE, BORDER, 4, 8, 6)
	var base_focus_box: StyleBoxFlat = make_focus_box(4, 1.0, 8, 6)
	var btn_normal: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 10, 6)
	var btn_hover: StyleBoxFlat = make_flat_box(BG_HOVER, ACCENT, 4, 10, 6)
	var btn_pressed: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT, 4, 10, 6)
	var btn_disabled: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 4, 10, 6)
	var btn_focus: StyleBoxFlat = make_focus_box(4, 1.0, 0, 0)
	var check_focus: StyleBoxFlat = make_focus_box(4, 1.0, 0, 0)

	theme.set_stylebox(&"panel", &"PanelContainer", panel_box)
	theme.set_stylebox(&"panel", &"Panel", panel_box)

	theme.set_color(&"font_color", &"Label", TEXT_PRIMARY)

	for btn_type: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
		theme.set_stylebox(&"normal", btn_type, btn_normal)
		theme.set_stylebox(&"hover", btn_type, btn_hover)
		theme.set_stylebox(&"pressed", btn_type, btn_pressed)
		theme.set_stylebox(&"disabled", btn_type, btn_disabled)
		theme.set_stylebox(&"focus", btn_type, btn_focus)
		theme.set_color(&"font_color", btn_type, TEXT_PRIMARY)
		theme.set_color(&"font_hover_color", btn_type, TEXT_PRIMARY)
		theme.set_color(&"font_pressed_color", btn_type, TEXT_PRIMARY)
		theme.set_color(&"font_hover_pressed_color", btn_type, TEXT_PRIMARY)
		theme.set_color(&"font_focus_color", btn_type, TEXT_PRIMARY)
		theme.set_color(&"font_disabled_color", btn_type, TEXT_MUTED)

	var nav_normal: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 5, 6)
	var nav_hover: StyleBoxFlat = make_flat_box(BG_HOVER, ACCENT, 4, 5, 6)
	var nav_pressed: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT, 4, 5, 6)
	var nav_disabled: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 4, 5, 6)
	theme.set_type_variation(&"NavButton", &"Button")
	theme.set_stylebox(&"normal", &"NavButton", nav_normal)
	theme.set_stylebox(&"hover", &"NavButton", nav_hover)
	theme.set_stylebox(&"pressed", &"NavButton", nav_pressed)
	theme.set_stylebox(&"hover_pressed", &"NavButton", nav_pressed)
	theme.set_stylebox(&"disabled", &"NavButton", nav_disabled)
	theme.set_stylebox(&"focus", &"NavButton", btn_focus)

	var check_normal: StyleBoxFlat = _make_check_style(Color(0.0, 0.0, 0.0, 0.0), false)
	var check_hover: StyleBoxFlat = _make_check_style(Color(1.0, 1.0, 1.0, 0.06), true)
	var check_disabled: StyleBoxFlat = _make_check_style(Color(0.0, 0.0, 0.0, 0.0), false)
	for check_type: StringName in [&"CheckBox", &"CheckButton"]:
		theme.set_stylebox(&"normal", check_type, check_normal)
		theme.set_stylebox(&"pressed", check_type, check_normal)
		theme.set_stylebox(&"hover", check_type, check_hover)
		theme.set_stylebox(&"hover_pressed", check_type, check_hover)
		theme.set_stylebox(&"disabled", check_type, check_disabled)
		theme.set_stylebox(&"focus", check_type, check_focus)
		theme.set_color(&"font_color", check_type, TEXT_PRIMARY)
		theme.set_color(&"font_hover_color", check_type, TEXT_PRIMARY)
		theme.set_color(&"font_pressed_color", check_type, TEXT_PRIMARY)
		theme.set_color(&"font_hover_pressed_color", check_type, TEXT_PRIMARY)
		theme.set_color(&"font_focus_color", check_type, TEXT_PRIMARY)
		theme.set_color(&"font_disabled_color", check_type, TEXT_MUTED)

	theme.set_stylebox(&"normal", &"LineEdit", base_box)
	theme.set_stylebox(&"focus", &"LineEdit", base_focus_box)
	theme.set_stylebox(&"read_only", &"LineEdit", panel_box)
	theme.set_color(&"font_color", &"LineEdit", TEXT_PRIMARY)
	theme.set_color(&"font_placeholder_color", &"LineEdit", TEXT_MUTED)
	theme.set_color(&"caret_color", &"LineEdit", ACCENT)

	theme.set_stylebox(&"normal", &"TextEdit", base_box)
	theme.set_stylebox(&"focus", &"TextEdit", base_focus_box)
	theme.set_stylebox(&"read_only", &"TextEdit", panel_box)
	theme.set_color(&"font_color", &"TextEdit", TEXT_PRIMARY)
	theme.set_color(&"font_placeholder_color", &"TextEdit", TEXT_MUTED)
	theme.set_color(&"caret_color", &"TextEdit", ACCENT)

	var mono_regular: SystemFont = make_monospace_font(400, false)
	var completion_box: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 4, 4)
	theme.set_font(&"font", &"CodeEdit", mono_regular)
	theme.set_stylebox(&"normal", &"CodeEdit", base_box)
	theme.set_stylebox(&"focus", &"CodeEdit", base_focus_box)
	theme.set_stylebox(&"read_only", &"CodeEdit", panel_box)
	theme.set_stylebox(&"completion", &"CodeEdit", completion_box)
	theme.set_color(&"font_color", &"CodeEdit", TEXT_PRIMARY)
	theme.set_color(&"font_placeholder_color", &"CodeEdit", TEXT_MUTED)
	theme.set_color(&"caret_color", &"CodeEdit", ACCENT)
	theme.set_color(&"brace_mismatch_color", &"CodeEdit", STATUS_ERR)
	theme.set_color(&"completion_background_color", &"CodeEdit", BG_ELEVATED)
	theme.set_color(
		&"completion_selected_color", &"CodeEdit", Color(0.301961, 0.545098, 1.0, 0.28)
	)
	theme.set_color(
		&"completion_existing_color", &"CodeEdit", Color(0.301961, 0.545098, 1.0, 0.16)
	)
	theme.set_color(&"completion_scroll_color", &"CodeEdit", BORDER)
	theme.set_color(&"completion_scroll_hovered_color", &"CodeEdit", TEXT_MUTED)
	theme.set_constant(&"completion_lines", &"CodeEdit", 8)
	theme.set_constant(&"completion_max_width", &"CodeEdit", 50)
	theme.set_constant(&"completion_scroll_width", &"CodeEdit", 6)

	theme.set_stylebox(&"normal", &"RichTextLabel", base_box)
	theme.set_stylebox(&"focus", &"RichTextLabel", base_focus_box)
	theme.set_color(&"default_color", &"RichTextLabel", TEXT_PRIMARY)

	theme.set_type_variation(&"ScreenplayPreview", &"RichTextLabel")
	theme.set_font(&"normal_font", &"ScreenplayPreview", mono_regular)
	theme.set_font(&"bold_font", &"ScreenplayPreview", make_monospace_font(700, false))
	theme.set_font(&"italics_font", &"ScreenplayPreview", make_monospace_font(400, true))
	theme.set_font(&"bold_italics_font", &"ScreenplayPreview", make_monospace_font(700, true))
	theme.set_font(&"mono_font", &"ScreenplayPreview", mono_regular)

	var tab_panel: StyleBoxFlat = make_borderless_panel_box()
	var tab_sel: StyleBoxFlat = make_flat_box(BG_ELEVATED, ACCENT, 4, 12, 6)
	var tab_unsel: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 4, 12, 6)
	var tab_hov: StyleBoxFlat = make_flat_box(BG_HOVER, BORDER, 4, 12, 6)
	var tab_focus: StyleBoxFlat = make_focus_box(4, 1.0, 12, 6)

	for tab_type: StringName in [&"TabContainer", &"TabBar"]:
		theme.set_stylebox(&"panel", tab_type, tab_panel)
		theme.set_stylebox(&"tab_selected", tab_type, tab_sel)
		theme.set_stylebox(&"tab_unselected", tab_type, tab_unsel)
		theme.set_stylebox(&"tab_hovered", tab_type, tab_hov)
		theme.set_stylebox(&"tab_focus", tab_type, tab_focus)
		theme.set_color(&"font_selected_color", tab_type, TEXT_PRIMARY)
		theme.set_color(&"font_unselected_color", tab_type, TEXT_MUTED)
		theme.set_color(&"font_hovered_color", tab_type, TEXT_PRIMARY)

	_apply_list_and_scroll_styles(theme, base_box, base_focus_box)
	return theme


## Creates a cross-platform monospace [SystemFont] using the ordered fallback stack.
static func make_monospace_font(weight: int = 400, italic: bool = false) -> SystemFont:
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(MONOSPACE_FONT_NAMES)
	font.font_weight = weight
	font.font_italic = italic
	return font


## Creates a crisp flat [StyleBoxFlat] with 1px border and uniform padding.
static func make_flat_box(
	bg_color: Color,
	border_color: Color,
	radius: int = 4,
	pad_h: int = 8,
	pad_v: int = 6
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	box.border_width_left = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.border_width_bottom = 1
	box.border_color = border_color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.content_margin_left = float(pad_h)
	box.content_margin_right = float(pad_h)
	box.content_margin_top = float(pad_v)
	box.content_margin_bottom = float(pad_v)
	return box


## Creates a borderless zero-padding [StyleBoxFlat] for TabContainer/TabBar panels.
static func make_borderless_panel_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	box.draw_center = false
	box.border_width_left = 0
	box.border_width_top = 0
	box.border_width_right = 0
	box.border_width_bottom = 0
	box.corner_radius_top_left = 0
	box.corner_radius_top_right = 0
	box.corner_radius_bottom_right = 0
	box.corner_radius_bottom_left = 0
	box.content_margin_left = 0.0
	box.content_margin_right = 0.0
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	return box


## Creates a 2px transparent-center focus ring [StyleBoxFlat] with expand margins.
static func make_focus_box(
	radius: int = 4,
	expand: float = 1.0,
	pad_h: int = 0,
	pad_v: int = 0
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	box.draw_center = false
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 2
	box.border_color = FOCUS_RING
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.expand_margin_left = expand
	box.expand_margin_top = expand
	box.expand_margin_right = expand
	box.expand_margin_bottom = expand
	box.content_margin_left = float(pad_h)
	box.content_margin_right = float(pad_h)
	box.content_margin_top = float(pad_v)
	box.content_margin_bottom = float(pad_v)
	return box


## Generates and saves `res://resources/dark_pro_theme.tres` on disk.
static func save_theme_resource(
	target_path: String = "res://resources/dark_pro_theme.tres"
) -> Error:
	var theme: Theme = build_dark_pro_theme()
	return ResourceSaver.save(theme, target_path)


## Applies translucent frosted Glass Mode surfaces (`enabled == true`) or restores solid dark pro.
static func apply_glass_mode(theme: Theme, enabled: bool) -> void:
	if theme == null:
		return
	var prev_block: bool = theme.is_blocking_signals()
	theme.set_block_signals(true)
	if theme.has_stylebox(&"embedded_border", &"Window"):
		theme.clear_stylebox(&"embedded_border", &"Window")
	if theme.has_stylebox(&"embedded_unfocused_border", &"Window"):
		theme.clear_stylebox(&"embedded_unfocused_border", &"Window")
	theme.set_type_variation(&"NavButton", &"Button")
	if enabled:
		var panel_box: StyleBoxFlat = make_flat_box(GLASS_BG_PANEL, GLASS_BORDER, 8, 10, 8)
		var base_box: StyleBoxFlat = make_flat_box(GLASS_BG_BASE, GLASS_BORDER, 5, 8, 6)
		var ro_box: StyleBoxFlat = make_flat_box(GLASS_BG_READ_ONLY, GLASS_BORDER_DIM, 5, 8, 6)
		var btn_normal: StyleBoxFlat = make_flat_box(GLASS_BG_BTN_NORMAL, GLASS_BORDER, 5, 10, 6)
		var btn_hover: StyleBoxFlat = make_flat_box(
			GLASS_BG_BTN_HOVER, GLASS_BORDER_HIGHLIGHT, 5, 10, 6
		)
		var btn_pressed: StyleBoxFlat = make_flat_box(GLASS_BG_BTN_PRESSED, ACCENT, 5, 10, 6)
		var btn_disabled: StyleBoxFlat = make_flat_box(
			GLASS_BG_BTN_DISABLED, GLASS_BORDER_DIM, 5, 10, 6
		)
		var nav_normal: StyleBoxFlat = make_flat_box(GLASS_BG_BTN_NORMAL, GLASS_BORDER, 5, 5, 6)
		var nav_hover: StyleBoxFlat = make_flat_box(
			GLASS_BG_BTN_HOVER, GLASS_BORDER_HIGHLIGHT, 5, 5, 6
		)
		var nav_pressed: StyleBoxFlat = make_flat_box(GLASS_BG_BTN_PRESSED, ACCENT, 5, 5, 6)
		var nav_disabled: StyleBoxFlat = make_flat_box(
			GLASS_BG_BTN_DISABLED, GLASS_BORDER_DIM, 5, 5, 6
		)
		var popup_box: StyleBoxFlat = make_flat_box(GLASS_BG_POPUP, GLASS_BORDER_POPUP, 6, 6, 6)
		var popup_hover: StyleBoxFlat = make_flat_box(GLASS_BG_POPUP_HOVER, ACCENT, 4, 6, 4)
		var tab_panel: StyleBoxFlat = make_borderless_panel_box()
		var tab_sel: StyleBoxFlat = make_flat_box(
			GLASS_BG_BTN_NORMAL, GLASS_BORDER_HIGHLIGHT, 5, 12, 6
		)
		var tab_unsel: StyleBoxFlat = make_flat_box(GLASS_BG_PANEL, GLASS_BORDER_DIM, 5, 12, 6)
		var tab_hov: StyleBoxFlat = make_flat_box(GLASS_BG_BTN_HOVER, GLASS_BORDER, 5, 12, 6)
		theme.set_stylebox(&"panel", &"PanelContainer", panel_box)
		theme.set_stylebox(&"panel", &"Panel", panel_box)
		for btn_type: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
			theme.set_stylebox(&"normal", btn_type, btn_normal)
			theme.set_stylebox(&"hover", btn_type, btn_hover)
			theme.set_stylebox(&"pressed", btn_type, btn_pressed)
			theme.set_stylebox(&"disabled", btn_type, btn_disabled)
		theme.set_stylebox(&"normal", &"NavButton", nav_normal)
		theme.set_stylebox(&"hover", &"NavButton", nav_hover)
		theme.set_stylebox(&"pressed", &"NavButton", nav_pressed)
		theme.set_stylebox(&"hover_pressed", &"NavButton", nav_pressed)
		theme.set_stylebox(&"disabled", &"NavButton", nav_disabled)
		for edit_type: StringName in [&"LineEdit", &"TextEdit", &"CodeEdit"]:
			theme.set_stylebox(&"normal", edit_type, base_box)
			theme.set_stylebox(&"read_only", edit_type, ro_box)
		for tab_type: StringName in [&"TabContainer", &"TabBar"]:
			theme.set_stylebox(&"panel", tab_type, tab_panel)
			theme.set_stylebox(&"tab_selected", tab_type, tab_sel)
			theme.set_stylebox(&"tab_unselected", tab_type, tab_unsel)
			theme.set_stylebox(&"tab_hovered", tab_type, tab_hov)
		theme.set_stylebox(&"panel", &"PopupMenu", popup_box)
		theme.set_stylebox(&"panel", &"PopupPanel", popup_box)
		theme.set_stylebox(&"hover", &"PopupMenu", popup_hover)
	else:
		var solid_panel: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 6, 10, 8)
		var solid_base: StyleBoxFlat = make_flat_box(BG_BASE, BORDER, 4, 8, 6)
		var solid_btn_normal: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 10, 6)
		var solid_btn_hover: StyleBoxFlat = make_flat_box(BG_HOVER, ACCENT, 4, 10, 6)
		var solid_btn_pressed: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT, 4, 10, 6)
		var solid_btn_disabled: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 4, 10, 6)
		var solid_nav_normal: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 5, 6)
		var solid_nav_hover: StyleBoxFlat = make_flat_box(BG_HOVER, ACCENT, 4, 5, 6)
		var solid_nav_pressed: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT, 4, 5, 6)
		var solid_nav_disabled: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 4, 5, 6)
		var solid_popup: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 6, 6)
		var solid_popup_hover: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT, 3, 6, 4)
		var solid_tab_panel: StyleBoxFlat = make_borderless_panel_box()
		var solid_tab_sel: StyleBoxFlat = make_flat_box(BG_ELEVATED, ACCENT, 4, 12, 6)
		var solid_tab_unsel: StyleBoxFlat = make_flat_box(BG_PANEL, BORDER, 4, 12, 6)
		var solid_tab_hov: StyleBoxFlat = make_flat_box(BG_HOVER, BORDER, 4, 12, 6)
		theme.set_stylebox(&"panel", &"PanelContainer", solid_panel)
		theme.set_stylebox(&"panel", &"Panel", solid_panel)
		for btn_type: StringName in [&"Button", &"OptionButton", &"MenuButton"]:
			theme.set_stylebox(&"normal", btn_type, solid_btn_normal)
			theme.set_stylebox(&"hover", btn_type, solid_btn_hover)
			theme.set_stylebox(&"pressed", btn_type, solid_btn_pressed)
			theme.set_stylebox(&"disabled", btn_type, solid_btn_disabled)
		theme.set_stylebox(&"normal", &"NavButton", solid_nav_normal)
		theme.set_stylebox(&"hover", &"NavButton", solid_nav_hover)
		theme.set_stylebox(&"pressed", &"NavButton", solid_nav_pressed)
		theme.set_stylebox(&"hover_pressed", &"NavButton", solid_nav_pressed)
		theme.set_stylebox(&"disabled", &"NavButton", solid_nav_disabled)
		for edit_type: StringName in [&"LineEdit", &"TextEdit", &"CodeEdit"]:
			theme.set_stylebox(&"normal", edit_type, solid_base)
			theme.set_stylebox(&"read_only", edit_type, solid_panel)
		for tab_type: StringName in [&"TabContainer", &"TabBar"]:
			theme.set_stylebox(&"panel", tab_type, solid_tab_panel)
			theme.set_stylebox(&"tab_selected", tab_type, solid_tab_sel)
			theme.set_stylebox(&"tab_unselected", tab_type, solid_tab_unsel)
			theme.set_stylebox(&"tab_hovered", tab_type, solid_tab_hov)
		theme.set_stylebox(&"panel", &"PopupMenu", solid_popup)
		theme.set_stylebox(&"panel", &"PopupPanel", solid_popup)
		theme.set_stylebox(&"hover", &"PopupMenu", solid_popup_hover)
	theme.set_block_signals(prev_block)
	if not prev_block:
		theme.emit_changed()


## Builds a subtle dark slate/indigo diagonal backdrop texture for Glass Mode depth.
static func make_glass_backdrop_texture() -> GradientTexture2D:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	grad.colors = PackedColorArray([
		Color(0.055, 0.075, 0.129, 1.0),
		GLASS_BACKDROP_MID,
		Color(0.047, 0.059, 0.102, 1.0)
	])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(1.0, 1.0)
	return tex


## Builds a frosted top-bar [StyleBoxFlat] when `glass_enabled` is true, else solid dark pro.
static func make_topbar_style(glass_enabled: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = GLASS_BG_TOPBAR if glass_enabled else BG_PANEL
	box.border_width_bottom = 1
	box.border_color = (
		GLASS_BORDER if glass_enabled else Color(0.164706, 0.192157, 0.239216, 1.0)
	)
	return box


## Applies styles for lists, trees, progress bars, sliders, popups, and scrollbars.
static func _apply_list_and_scroll_styles(
	theme: Theme,
	base_box: StyleBoxFlat,
	base_focus_box: StyleBoxFlat
) -> void:
	var sel_box: StyleBoxFlat = make_flat_box(
		Color(0.301961, 0.545098, 1.0, 0.24),
		ACCENT,
		3,
		6,
		4
	)
	var sel_focus_box: StyleBoxFlat = make_flat_box(
		Color(0.301961, 0.545098, 1.0, 0.42),
		FOCUS_RING,
		3,
		6,
		4
	)
	sel_focus_box.border_width_left = 2
	sel_focus_box.border_width_top = 2
	sel_focus_box.border_width_right = 2
	sel_focus_box.border_width_bottom = 2
	for list_type: StringName in [&"ItemList", &"Tree"]:
		theme.set_stylebox(&"panel", list_type, base_box)
		theme.set_stylebox(&"focus", list_type, base_focus_box)
		theme.set_stylebox(&"selected", list_type, sel_box)
		theme.set_stylebox(&"selected_focus", list_type, sel_focus_box)
		theme.set_color(&"font_color", list_type, TEXT_PRIMARY)
		theme.set_color(&"font_selected_color", list_type, TEXT_PRIMARY)

	var popup_box: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 4, 6, 6)
	var popup_hover: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT, 3, 6, 4)
	theme.set_stylebox(&"panel", &"PopupMenu", popup_box)
	theme.set_stylebox(&"panel", &"PopupPanel", popup_box)
	theme.set_stylebox(&"hover", &"PopupMenu", popup_hover)
	theme.set_color(&"font_color", &"PopupMenu", TEXT_PRIMARY)
	theme.set_color(&"font_hover_color", &"PopupMenu", TEXT_PRIMARY)

	var prog_bg: StyleBoxFlat = make_flat_box(BG_BASE, BORDER, 4, 2, 2)
	var prog_fill: StyleBoxFlat = make_flat_box(ACCENT_PRESSED, ACCENT_PRESSED, 4, 2, 2)
	theme.set_stylebox(&"background", &"ProgressBar", prog_bg)
	theme.set_stylebox(&"fill", &"ProgressBar", prog_fill)
	theme.set_color(&"font_color", &"ProgressBar", TEXT_PRIMARY)

	var slider_bg: StyleBoxFlat = make_flat_box(BG_ELEVATED, BORDER, 3, 2, 3)
	var slider_fill: StyleBoxFlat = make_flat_box(ACCENT, ACCENT, 3, 2, 3)
	var slider_fill_hl: StyleBoxFlat = make_flat_box(ACCENT, FOCUS_RING, 3, 2, 3)
	slider_fill_hl.border_width_left = 2
	slider_fill_hl.border_width_top = 2
	slider_fill_hl.border_width_right = 2
	slider_fill_hl.border_width_bottom = 2
	theme.set_stylebox(&"slider", &"HSlider", slider_bg)
	theme.set_stylebox(&"grabber_area", &"HSlider", slider_fill)
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", slider_fill_hl)
	theme.set_icon(&"grabber", &"HSlider", _make_slider_grabber_icon(TEXT_PRIMARY, BORDER, 14))
	theme.set_icon(
		&"grabber_highlight", &"HSlider", _make_slider_grabber_icon(ACCENT, FOCUS_RING, 16)
	)

	var sb_track: StyleBoxFlat = make_flat_box(BG_BASE, BG_BASE, 4, 2, 2)
	var sb_grab: StyleBoxFlat = make_flat_box(BORDER, BORDER, 4, 2, 2)
	var sb_grab_hov: StyleBoxFlat = make_flat_box(TEXT_MUTED, TEXT_MUTED, 4, 2, 2)
	for sb_type: StringName in [&"VScrollBar", &"HScrollBar"]:
		theme.set_stylebox(&"scroll", sb_type, sb_track)
		theme.set_stylebox(&"grabber", sb_type, sb_grab)
		theme.set_stylebox(&"grabber_highlight", sb_type, sb_grab_hov)
		theme.set_stylebox(&"grabber_pressed", sb_type, prog_fill)

	var hsep: StyleBoxLine = StyleBoxLine.new()
	hsep.color = BORDER
	hsep.thickness = 1
	theme.set_stylebox(&"separator", &"HSeparator", hsep)
	var vsep: StyleBoxLine = StyleBoxLine.new()
	vsep.color = BORDER
	vsep.thickness = 1
	vsep.vertical = true
	theme.set_stylebox(&"separator", &"VSeparator", vsep)


## Assigns `text` as a [Label]'s hover tooltip and ensures hover events can reach it.
static func set_label_tooltip(lbl: Label, text: String) -> void:
	if lbl == null:
		return
	lbl.tooltip_text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_PASS


## Configures a clipped [Label] with ellipsis trimming, `text`, and a synced hover tooltip.
static func configure_clipped_label(lbl: Label, text: String, tooltip: String = "") -> void:
	if lbl == null:
		return
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.text = text
	set_label_tooltip(lbl, tooltip if not tooltip.is_empty() else text)


## Syncs an [OptionButton]'s hover tooltip to the full text of its currently selected item.
static func sync_option_tooltip(opt: OptionButton) -> void:
	if opt != null:
		opt.tooltip_text = opt.get_item_text(opt.selected) if opt.selected >= 0 else ""


## Connects `item_selected` on `opt` so its hover tooltip always mirrors the selected item text.
static func bind_option_tooltip(opt: OptionButton) -> void:
	if opt == null:
		return
	if opt.clip_text:
		opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sync_option_tooltip(opt)
	opt.item_selected.connect(func(_idx: int) -> void: sync_option_tooltip(opt))


## Creates a borderless [StyleBoxFlat] for CheckBox/CheckButton states with uniform padding.
static func _make_check_style(bg_color: Color, draw_center: bool) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg_color
	box.draw_center = draw_center
	box.border_width_left = 0
	box.border_width_top = 0
	box.border_width_right = 0
	box.border_width_bottom = 0
	box.corner_radius_top_left = 4
	box.corner_radius_top_right = 4
	box.corner_radius_bottom_right = 4
	box.corner_radius_bottom_left = 4
	box.content_margin_left = 4.0
	box.content_margin_right = 4.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 2.0
	return box


## Builds a circular radial [GradientTexture2D] grabber icon for sliders.
static func _make_slider_grabber_icon(
	fill_color: Color,
	ring_color: Color,
	size_px: int
) -> GradientTexture2D:
	var grad: Gradient = Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.56, 0.60, 0.86, 0.92, 1.0])
	grad.colors = PackedColorArray([
		fill_color,
		fill_color,
		ring_color,
		ring_color,
		Color(ring_color.r, ring_color.g, ring_color.b, 0.0),
		Color(0.0, 0.0, 0.0, 0.0)
	])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = grad
	tex.width = size_px
	tex.height = size_px
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex
