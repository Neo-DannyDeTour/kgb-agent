## Tab 0 widget: 8-phase color-coded Propp palette, 31 functions, subtype preview, and builder.
class_name ProppPalettePanel
extends MarginContainer

## Emitted when the user clicks a folktale link inside the inspector `propp_example` text.
signal tale_link_clicked(tale_key: String)

## Ordered Propp symbols shown in the color-coded symbol palette grid.
const PALETTE_SYMBOLS: Array[String] = [
	"α", "β", "γ", "δ", "ε", "ζ", "η", "θ",
	"A", "a", "B", "C", "↑", "D", "E", "F",
	"G", "H", "J", "I", "K", "↓", "Pr", "Rs",
	"o", "L", "M", "N", "Q", "Ex", "T", "U", "W", "X", "§", "->"
]

## Canonical phase order matching the 8 sections in `propp_data.json`.
const PHASE_ORDER: Array[String] = [
	"Setup",
	"Preparatory",
	"Complication",
	"Donor Sequence",
	"Climax Move I",
	"Return & Pursuit",
	"Move II (Recognition)",
	"Resolution"
]

## High-contrast dark-theme accent colors for all 8 Propp narrative phases.
const PHASE_COLORS: Dictionary = {
	"Setup": Color(0.376, 0.647, 0.980, 1.0),
	"Preparatory": Color(0.655, 0.545, 0.980, 1.0),
	"Complication": Color(0.973, 0.443, 0.443, 1.0),
	"Donor Sequence": Color(0.984, 0.749, 0.141, 1.0),
	"Climax Move I": Color(0.984, 0.573, 0.235, 1.0),
	"Return & Pursuit": Color(0.176, 0.831, 0.749, 1.0),
	"Move II (Recognition)": Color(0.910, 0.475, 0.976, 1.0),
	"Resolution": Color(0.290, 0.871, 0.502, 1.0)
}

## Neutral slate accent for connective/utility tokens (`X`, `§`, `->`).
const UTILITY_COLOR: Color = Color(0.580, 0.639, 0.722, 1.0)

## Default formula loaded in the live formula bar.
const DEFAULT_FORMULA: String = "α β γ δ A B C ↑ D E F H I K ↓ Pr Rs W"

## One-shot debounce delay (seconds) batching rapid formula bar typing.
const FORMULA_DEBOUNCE_SEC: float = 0.12

## One-shot debounce delay (seconds) batching rapid function search typing.
const FUNC_SEARCH_DEBOUNCE_SEC: float = 0.12

## Explicit preloads (acyclic).
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const FormSubmitHelperCls = preload("res://scripts/ui/form_submit_helper.gd")
const ParserCls = preload("res://scripts/ui/propp_formula_parser.gd")

## Symbol-to-phase lookup table built once for all palette symbols.
const SYMBOL_PHASE_MAP: Dictionary = {
	"α": "Setup",
	"β": "Preparatory", "γ": "Preparatory", "δ": "Preparatory",
	"ε": "Preparatory", "ζ": "Preparatory", "η": "Preparatory", "θ": "Preparatory",
	"A": "Complication", "a": "Complication", "B": "Complication",
	"C": "Complication", "↑": "Complication",
	"D": "Donor Sequence", "E": "Donor Sequence", "F": "Donor Sequence", "G": "Donor Sequence",
	"H": "Climax Move I", "J": "Climax Move I", "I": "Climax Move I", "K": "Climax Move I",
	"↓": "Return & Pursuit", "Pr": "Return & Pursuit", "Rs": "Return & Pursuit",
	"o": "Move II (Recognition)", "L": "Move II (Recognition)", "M": "Move II (Recognition)",
	"N": "Move II (Recognition)", "Q": "Move II (Recognition)", "Ex": "Move II (Recognition)",
	"T": "Resolution", "U": "Resolution", "W": "Resolution"
}

var _built: bool = false
var _locale_initialized: bool = false
var _refresh_locale_count: int = 0
var _formula_parse_pending: bool = false
var _selected_sym: String = ""
var _preview_token: String = ""
var _last_parse_result: Dictionary = {}
var _matched_func_count: int = 0
var _matched_symbols: Dictionary = {}
var _palette_buttons: Dictionary = {}
var _legend_buttons: Dictionary = {}
var _subtype_buttons: Dictionary = {}
var _tale_lookup_built: bool = false
var _tale_by_afanasyev: Dictionary = {}
var _tale_title_entries: Array[Dictionary] = []
var _tale_key_by_meta_id: Dictionary = {}
var _tale_meta_id_by_key: Dictionary = {}
var _tale_display_by_key: Dictionary = {}
var _afanasyev_regex: RegEx = null

var _palette_hdr: Label = null
var _legend_flow: HFlowContainer = null
var _palette_grid: GridContainer = null
var _inspector_hdr: Label = null
var _subtype_flow: HFlowContainer = null
var _preview_rich: RichTextLabel = null
var _tale_chips_box: VBoxContainer = null
var _tale_chips_hdr: Label = null
var _tale_chips_flow: HFlowContainer = null
var _add_formula_btn: Button = null
var _add_base_btn: Button = null

var _func_search_edit: LineEdit = null
var _func_search_debounce_timer: Timer = null
var _phase_option: OptionButton = null

var _formula_edit: LineEdit = null
var _clear_btn: Button = null
var _send_btn: Button = null
var _parse_status_lbl: Label = null
var _outline_scroll: ScrollContainer = null
var _outline_rich: RichTextLabel = null
var _formula_debounce_timer: Timer = null


## Returns the high-contrast accent [Color] assigned to `phase_en`.
static func get_phase_color(phase_en: String) -> Color:
	var val: Variant = PHASE_COLORS.get(phase_en)
	if val is Color:
		return val
	return UTILITY_COLOR


## Returns the canonical phase name for `sym`, or empty string for utility tokens.
static func get_symbol_phase(sym: String) -> String:
	return str(SYMBOL_PHASE_MAP.get(sym, ""))


## Builds the complete Tab 0 widget hierarchy and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_build_ui()
	refresh_locale()


## Replaces the formula bar string and refreshes validation and decoded breakdown.
func set_formula(formula_str: String) -> void:
	_build_ui()
	_formula_edit.text = formula_str
	_parse_and_render_formula(formula_str)


## Returns the trimmed text currently inside the live formula bar.
func get_formula() -> String:
	if _formula_edit == null:
		return ""
	return _formula_edit.text.strip_edges()


## Returns true once `refresh_locale()` has completed at least once.
func is_locale_initialized() -> bool:
	return _locale_initialized


## Refreshes all localized EN/RU labels, phase chips, palette tooltips, and inspector text.
func refresh_locale() -> void:
	_build_ui()
	if _func_search_debounce_timer != null:
		_func_search_debounce_timer.stop()
	_locale_initialized = true
	_refresh_locale_count += 1
	_palette_hdr.text = Loc.t("propp_phase_legend_hdr")
	_inspector_hdr.text = Loc.t("propp_inspector_hdr")
	if _tale_chips_hdr != null:
		_tale_chips_hdr.text = Loc.t("propp_linked_tales_hdr")
	_add_formula_btn.text = Loc.t("propp_add_to_formula_btn")
	_func_search_edit.placeholder_text = Loc.t("propp_search_ph")
	_formula_edit.placeholder_text = Loc.t("propp_formula_ph")
	_clear_btn.text = Loc.t("clear_btn")
	_send_btn.text = Loc.t("send_formula_btn")
	_populate_phases()
	_rebuild_legend_strip()
	_rebuild_palette_grid()
	_apply_palette_filter(false)
	_render_inspector(_selected_sym)
	_parse_and_render_formula(_formula_edit.text)


## Returns the default keyboard entry control for [FocusLifecycle.focus_view].
func get_preferred_focus_control() -> Control:
	return _func_search_edit


## Focuses the 31-functions search bar for global Find shortcut handling.
func focus_search() -> bool:
	if _func_search_edit == null:
		return false
	ShortcutHelperCls.focus_search_field(_func_search_edit)
	return true


## Clears and blurs the 31-functions search bar when focused.
func clear_search() -> bool:
	if _func_search_edit == null or not _func_search_edit.has_focus():
		return false
	return ShortcutHelperCls.clear_and_blur_search(_func_search_edit)


## Previews `sym` in the Unified Inspector (no auto-append).
func select_symbol_preview(sym: String) -> void:
	_build_ui()
	_selected_sym = sym
	var details: Array[Dictionary] = _get_subtype_details(sym)
	if not details.is_empty():
		_preview_token = str(details[0].get("code", sym))
	else:
		_preview_token = sym
	_refresh_palette_styles()
	_render_inspector(sym)


## Previews a specific subtype `code` inside the Inspector without mutating the formula bar.
func select_subtype_preview(code: String) -> void:
	_build_ui()
	if code.is_empty():
		return
	_preview_token = code
	_refresh_subtype_button_styles()
	_render_preview_card()


## Appends the currently previewed token (`_preview_token`) to the live formula bar.
func add_preview_to_formula() -> void:
	_build_ui()
	var tok: String = _preview_token.strip_edges()
	if tok.is_empty():
		tok = _selected_sym.strip_edges()
	if not tok.is_empty():
		_append_formula_token(tok)


## Appends the currently selected base symbol (`_selected_sym`) to the live formula bar.
func add_base_to_formula() -> void:
	_build_ui()
	var sym: String = _selected_sym.strip_edges()
	if not sym.is_empty():
		_append_formula_token(sym)


## Returns the currently selected base symbol in the palette.
func get_selected_symbol() -> String:
	return _selected_sym


## Returns the token currently staged in the Subtype Inspector preview card.
func get_preview_token() -> String:
	return _preview_token


## Returns the palette [Button] for `sym`, or null if missing.
func get_palette_button(sym: String) -> Button:
	var btn_var: Variant = _palette_buttons.get(sym)
	return btn_var as Button if btn_var is Button else null


## Returns the number of Propp functions matching the active filter (32 when unfiltered).
func get_func_card_count() -> int:
	return _matched_func_count


## Constructs the split Tab 0 layout once (left: Filter + Palette + Inspector, right: Formula).
func _build_ui() -> void:
	if _built:
		return
	_built = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	var split: HSplitContainer = HSplitContainer.new()
	split.name = "PaletteMainSplit"
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left_vbox: VBoxContainer = VBoxContainer.new()
	left_vbox.name = "LeftPalettePane"
	left_vbox.custom_minimum_size = Vector2(360, 0)
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vbox.size_flags_stretch_ratio = 0.54
	left_vbox.add_theme_constant_override(&"separation", 6)
	split.add_child(left_vbox)

	_build_palette_and_inspector(left_vbox)
	_build_formula_pane(split)


## Builds the filter bar, 8-phase legend, symbol grid, and Unified Function & Subtype Inspector.
func _build_palette_and_inspector(parent_vbox: VBoxContainer) -> void:
	var filter_row: HBoxContainer = HBoxContainer.new()
	filter_row.add_theme_constant_override(&"separation", 8)
	parent_vbox.add_child(filter_row)

	_func_search_edit = LineEdit.new()
	_func_search_edit.name = "FuncSearchEdit"
	_func_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_func_search_edit.text_changed.connect(_on_func_filter_changed)
	filter_row.add_child(_func_search_edit)

	_func_search_debounce_timer = Timer.new()
	_func_search_debounce_timer.name = "FuncSearchDebounceTimer"
	_func_search_debounce_timer.one_shot = true
	_func_search_debounce_timer.wait_time = FUNC_SEARCH_DEBOUNCE_SEC
	_func_search_debounce_timer.timeout.connect(_on_func_search_debounce_timeout)
	add_child(_func_search_debounce_timer)

	_phase_option = OptionButton.new()
	_phase_option.name = "PhaseOption"
	_phase_option.custom_minimum_size = Vector2(130, 0)
	_phase_option.clip_text = true
	_phase_option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_phase_option.fit_to_longest_item = false
	_phase_option.item_selected.connect(_on_phase_selected)
	ThemeBuilder.bind_option_tooltip(_phase_option)
	filter_row.add_child(_phase_option)

	_palette_hdr = Label.new()
	_palette_hdr.name = "PaletteHeader"
	parent_vbox.add_child(_palette_hdr)

	_legend_flow = HFlowContainer.new()
	_legend_flow.name = "PhaseLegendFlow"
	_legend_flow.add_theme_constant_override(&"h_separation", 6)
	_legend_flow.add_theme_constant_override(&"v_separation", 4)
	parent_vbox.add_child(_legend_flow)

	var pal_panel: PanelContainer = PanelContainer.new()
	pal_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent_vbox.add_child(pal_panel)

	_palette_grid = GridContainer.new()
	_palette_grid.name = "SymbolPaletteGrid"
	_palette_grid.columns = 9
	_palette_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_palette_grid.add_theme_constant_override(&"h_separation", 4)
	_palette_grid.add_theme_constant_override(&"v_separation", 4)
	pal_panel.add_child(_palette_grid)

	var insp_panel: PanelContainer = PanelContainer.new()
	insp_panel.name = "SubtypeInspectorPanel"
	insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent_vbox.add_child(insp_panel)

	var insp_vbox: VBoxContainer = VBoxContainer.new()
	insp_vbox.add_theme_constant_override(&"separation", 6)
	insp_panel.add_child(insp_vbox)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 8)
	insp_vbox.add_child(hdr_row)

	_inspector_hdr = Label.new()
	_inspector_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_hdr.clip_text = true
	_inspector_hdr.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hdr_row.add_child(_inspector_hdr)

	_add_base_btn = Button.new()
	_add_base_btn.name = "AddBaseBtn"
	_add_base_btn.visible = false
	_add_base_btn.pressed.connect(add_base_to_formula)
	hdr_row.add_child(_add_base_btn)

	_add_formula_btn = Button.new()
	_add_formula_btn.name = "AddToFormulaBtn"
	_add_formula_btn.disabled = true
	_add_formula_btn.add_theme_stylebox_override(
		&"normal",
		ThemeBuilder.make_flat_box(ThemeBuilder.ACCENT_PRESSED, ThemeBuilder.ACCENT, 4, 12, 6)
	)
	_add_formula_btn.pressed.connect(add_preview_to_formula)
	hdr_row.add_child(_add_formula_btn)

	var sub_scroll: ScrollContainer = ScrollContainer.new()
	sub_scroll.custom_minimum_size = Vector2(0, 56)
	sub_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_vbox.add_child(sub_scroll)

	_subtype_flow = HFlowContainer.new()
	_subtype_flow.name = "SubtypeButtonsFlow"
	_subtype_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtype_flow.add_theme_constant_override(&"h_separation", 4)
	_subtype_flow.add_theme_constant_override(&"v_separation", 4)
	sub_scroll.add_child(_subtype_flow)

	_preview_rich = RichTextLabel.new()
	_preview_rich.name = "SubtypePreviewRich"
	_preview_rich.custom_minimum_size = Vector2(0, 96)
	_preview_rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_rich.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_rich.bbcode_enabled = true
	_preview_rich.meta_underlined = true
	_preview_rich.selection_enabled = true
	_preview_rich.focus_mode = Control.FOCUS_ALL
	_preview_rich.meta_clicked.connect(_on_preview_meta_clicked)
	insp_vbox.add_child(_preview_rich)

	_tale_chips_box = VBoxContainer.new()
	_tale_chips_box.name = "TaleLinksBox"
	_tale_chips_box.visible = false
	_tale_chips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tale_chips_box.add_theme_constant_override(&"separation", 4)
	insp_vbox.add_child(_tale_chips_box)

	_tale_chips_hdr = Label.new()
	_tale_chips_hdr.name = "TaleLinksHeader"
	_tale_chips_hdr.add_theme_font_size_override(&"font_size", 11)
	_tale_chips_hdr.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_tale_chips_hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tale_chips_box.add_child(_tale_chips_hdr)

	_tale_chips_flow = HFlowContainer.new()
	_tale_chips_flow.name = "TaleLinksFlow"
	_tale_chips_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tale_chips_flow.add_theme_constant_override(&"h_separation", 6)
	_tale_chips_flow.add_theme_constant_override(&"v_separation", 4)
	_tale_chips_box.add_child(_tale_chips_flow)


## Builds the right-hand Formula input bar, parse status, and scrollable decoded outline.
func _build_formula_pane(split: HSplitContainer) -> void:
	var right_vbox: VBoxContainer = VBoxContainer.new()
	right_vbox.name = "RightFormulaPane"
	right_vbox.custom_minimum_size = Vector2(300, 0)
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_stretch_ratio = 0.46
	right_vbox.add_theme_constant_override(&"separation", 8)
	split.add_child(right_vbox)

	var row: HFlowContainer = HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 6)
	row.add_theme_constant_override(&"v_separation", 4)
	right_vbox.add_child(row)

	_formula_edit = LineEdit.new()
	_formula_edit.name = "FormulaEdit"
	_formula_edit.custom_minimum_size = Vector2(120, 0)
	_formula_edit.text = DEFAULT_FORMULA
	_formula_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formula_edit.text_changed.connect(_on_formula_text_changed)
	row.add_child(_formula_edit)

	_formula_debounce_timer = Timer.new()
	_formula_debounce_timer.name = "FormulaDebounceTimer"
	_formula_debounce_timer.one_shot = true
	_formula_debounce_timer.wait_time = FORMULA_DEBOUNCE_SEC
	_formula_debounce_timer.timeout.connect(_on_formula_debounce_timeout)
	add_child(_formula_debounce_timer)

	_clear_btn = Button.new()
	_clear_btn.name = "ClearFormulaBtn"
	_clear_btn.pressed.connect(_on_clear_formula_pressed)
	row.add_child(_clear_btn)

	_send_btn = Button.new()
	_send_btn.name = "SendToStudioBtn"
	_send_btn.pressed.connect(_on_send_to_studio_pressed)
	FormSubmitHelperCls.bind_submit(_formula_edit, _on_formula_submitted)
	row.add_child(_send_btn)

	_parse_status_lbl = Label.new()
	_parse_status_lbl.name = "ParseStatusLabel"
	_parse_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right_vbox.add_child(_parse_status_lbl)

	_outline_scroll = ScrollContainer.new()
	_outline_scroll.name = "OutlineScroll"
	_outline_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outline_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outline_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_vbox.add_child(_outline_scroll)

	_outline_rich = RichTextLabel.new()
	_outline_rich.name = "OutlineRich"
	_outline_rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outline_rich.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outline_rich.bbcode_enabled = true
	_outline_rich.selection_enabled = true
	_outline_rich.fit_content = true
	_outline_rich.scroll_active = false
	_outline_rich.focus_mode = Control.FOCUS_ALL
	_outline_scroll.add_child(_outline_rich)


## Populates or updates clickable color-coded phase chips in place to preserve keyboard focus.
func _rebuild_legend_strip() -> void:
	var active_phase: String = _get_active_phase_filter()
	var can_update_in_place: bool = (_legend_buttons.size() == PHASE_ORDER.size())
	if can_update_in_place:
		for phase_en: String in PHASE_ORDER:
			var existing: Button = _legend_buttons.get(phase_en) as Button
			if existing == null or not is_instance_valid(existing) or existing.is_queued_for_deletion():
				can_update_in_place = false
				break
	var focus_state: Dictionary = {}
	if not can_update_in_place:
		focus_state = FocusLifecycleCls.capture_list_focus(_legend_flow)
		for child: Node in _legend_flow.get_children():
			child.queue_free()
		_legend_buttons.clear()
	for phase_en: String in PHASE_ORDER:
		var col: Color = get_phase_color(phase_en)
		var btn: Button = _legend_buttons.get(phase_en) as Button if can_update_in_place else null
		if btn == null:
			btn = Button.new()
			btn.toggle_mode = true
			btn.add_theme_font_size_override(&"font_size", 11)
			btn.pressed.connect(_on_legend_phase_pressed.bind(phase_en))
			FocusLifecycleCls.tag_list_control(btn, phase_en, "phase_chip")
			_legend_flow.add_child(btn)
			_legend_buttons[phase_en] = btn
		var is_active: bool = (active_phase == phase_en)
		btn.text = "● %s" % _get_phase_label(phase_en)
		btn.set_pressed_no_signal(is_active)
		var bg: Color = ThemeBuilder.BG_ELEVATED.lerp(col, 0.28 if is_active else 0.10)
		var border: Color = col if is_active else col.darkened(0.25)
		btn.add_theme_stylebox_override(&"normal", ThemeBuilder.make_flat_box(bg, border, 4, 7, 3))
		btn.add_theme_stylebox_override(&"pressed", ThemeBuilder.make_flat_box(bg, col, 4, 7, 3))
		btn.add_theme_stylebox_override(
			&"hover",
			ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED.lerp(col, 0.22), col, 4, 7, 3)
		)
	if not can_update_in_place and bool(focus_state.get("had_focus", false)):
		FocusLifecycleCls.restore_list_focus(_legend_flow, focus_state, _func_search_edit)


## Populates the 36 color-coded Propp symbol buttons inside `_palette_grid`.
func _rebuild_palette_grid() -> void:
	for child: Node in _palette_grid.get_children():
		_palette_grid.remove_child(child)
		child.queue_free()
	_palette_buttons.clear()
	for sym: String in PALETTE_SYMBOLS:
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(32, 32)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.text = sym
		btn.tooltip_text = _lookup_symbol_name(sym)
		btn.pressed.connect(_on_palette_symbol_pressed.bind(sym))
		_palette_grid.add_child(btn)
		_palette_buttons[sym] = btn
	_refresh_palette_styles()


## Styles palette buttons with phase accent selection and opaque high-contrast disabled state.
func _refresh_palette_styles() -> void:
	var box_dis: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_BASE, ThemeBuilder.BORDER, 4, 4, 4
	)
	for sym_var: Variant in _palette_buttons.keys():
		var sym: String = str(sym_var)
		var btn: Button = _palette_buttons[sym_var] as Button
		if btn == null:
			continue
		var phase_en: String = get_symbol_phase(sym)
		var col: Color = get_phase_color(phase_en)
		var active: bool = (sym == _selected_sym)
		btn.set_pressed_no_signal(active)
		var bg_norm: Color = ThemeBuilder.BG_ELEVATED.lerp(col, 0.16)
		var bg_hov: Color = ThemeBuilder.BG_ELEVATED.lerp(col, 0.24)
		var bg_act: Color = ThemeBuilder.BG_ELEVATED.lerp(col, 0.36)
		var box_norm: StyleBoxFlat = ThemeBuilder.make_flat_box(
			bg_norm, col.darkened(0.20), 4, 4, 4
		)
		var box_act: StyleBoxFlat = ThemeBuilder.make_flat_box(bg_act, col, 4, 4, 4)
		box_act.border_width_left = 2
		box_act.border_width_top = 2
		box_act.border_width_right = 2
		box_act.border_width_bottom = 2
		btn.add_theme_stylebox_override(&"normal", box_norm)
		btn.add_theme_stylebox_override(&"hover", ThemeBuilder.make_flat_box(bg_hov, col, 4, 4, 4))
		btn.add_theme_stylebox_override(&"pressed", box_act)
		btn.add_theme_stylebox_override(&"hover_pressed", box_act)
		btn.add_theme_stylebox_override(&"disabled", box_dis)
		btn.add_theme_color_override(&"font_disabled_color", ThemeBuilder.TEXT_MUTED)


## Populates the phase filter dropdown from `propp_data["functions"]` preserving selection.
func _populate_phases() -> void:
	var prev_phase: String = _get_active_phase_filter()
	_phase_option.clear()
	_phase_option.add_item(Loc.t("all_phases"), 0)
	_phase_option.set_item_metadata(0, "")
	var seen: Dictionary = {}
	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if not (funcs_var is Array):
		return
	var funcs_arr: Array = funcs_var
	var idx: int = 1
	var select_idx: int = 0
	for item_var: Variant in funcs_arr:
		if not (item_var is Dictionary):
			continue
		var fn_d: Dictionary = item_var
		var phase_en: String = str(fn_d.get("phase", "")).strip_edges()
		if not phase_en.is_empty() and not seen.has(phase_en):
			seen[phase_en] = true
			_phase_option.add_item(_loc_str(fn_d, "phase"), idx)
			_phase_option.set_item_metadata(idx, phase_en)
			if phase_en == prev_phase:
				select_idx = idx
			idx += 1
	_phase_option.select(select_idx)
	ThemeBuilder.sync_option_tooltip(_phase_option)


## Updates `_matched_func_count` and dims non-matching palette buttons for active filters.
func _apply_palette_filter(auto_select_first: bool) -> void:
	var query: String = _func_search_edit.text.strip_edges().to_lower()
	var phase_filter: String = _get_active_phase_filter()
	var filter_active: bool = (not query.is_empty()) or (not phase_filter.is_empty())
	_matched_symbols.clear()
	_matched_func_count = 0
	var first_match_sym: String = ""
	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if funcs_var is Array:
		var funcs_arr: Array = funcs_var
		for item_var: Variant in funcs_arr:
			if not (item_var is Dictionary):
				continue
			var fn_dict: Dictionary = item_var
			var phase: String = str(fn_dict.get("phase", ""))
			if not phase_filter.is_empty() and phase != phase_filter:
				continue
			if not query.is_empty() and not _function_matches_query(fn_dict, query):
				continue
			var sym: String = str(fn_dict.get("symbol", ""))
			_matched_func_count += 1
			if not sym.is_empty():
				_matched_symbols[sym] = true
				if sym == "A":
					_matched_symbols["a"] = true
				if first_match_sym.is_empty():
					first_match_sym = sym
	# Pass 1: enable matching symbols first so fallback focus targets are immediately focusable.
	for sym_var: Variant in _palette_buttons.keys():
		var sym: String = str(sym_var)
		var btn: Button = _palette_buttons[sym_var] as Button
		if btn == null:
			continue
		var matches: bool = (not filter_active) or _matched_symbols.has(sym)
		if matches:
			btn.modulate = Color(1, 1, 1, 1)
			btn.disabled = false
			btn.focus_mode = Control.FOCUS_ALL
	var fallbacks: Array = []
	if not first_match_sym.is_empty():
		var first_btn: Button = _palette_buttons.get(first_match_sym) as Button
		if first_btn != null:
			fallbacks.append(first_btn)
	if _func_search_edit != null:
		fallbacks.append(_func_search_edit)
	if _phase_option != null:
		fallbacks.append(_phase_option)
	# Pass 2: disable non-matching symbols, hand off focus if needed, then exclude from Tab order.
	for sym_var: Variant in _palette_buttons.keys():
		var sym: String = str(sym_var)
		var btn: Button = _palette_buttons[sym_var] as Button
		if btn == null:
			continue
		var matches: bool = (not filter_active) or _matched_symbols.has(sym)
		if not matches:
			btn.modulate = Color(1, 1, 1, 1)
			FocusLifecycleCls.set_button_disabled(btn, true, fallbacks, false)
			btn.focus_mode = Control.FOCUS_NONE
	if auto_select_first and filter_active and not first_match_sym.is_empty():
		if not _matched_symbols.has(_selected_sym):
			select_symbol_preview(first_match_sym)


## Checks whether `fn_dict` matches search query across EN/RU fields and examples.
func _function_matches_query(fn_dict: Dictionary, query: String) -> bool:
	var hay: String = ("%s %s %s %s %s %s %s %s" % [
		str(fn_dict.get("number", "")),
		str(fn_dict.get("symbol", "")),
		str(fn_dict.get("name", "")),
		str(fn_dict.get("name_ru", "")),
		str(fn_dict.get("description", "")),
		str(fn_dict.get("description_ru", "")),
		str(fn_dict.get("game_example", "")),
		str(fn_dict.get("game_example_ru", ""))
	]).to_lower()
	return hay.contains(query)


## Populates subtype buttons and renders the preview card for `sym`.
func _render_inspector(sym: String) -> void:
	for child: Node in _subtype_flow.get_children():
		_subtype_flow.remove_child(child)
		child.queue_free()
	_subtype_buttons.clear()

	if sym.is_empty():
		_inspector_hdr.text = Loc.t("propp_inspector_hdr")
		_add_formula_btn.disabled = true
		_add_base_btn.visible = false
		_preview_rich.text = "[color=#9BA3B0]%s[/color]" % Loc.t("propp_inspector_prompt")
		_render_tale_chips([])
		return

	var fn_dict: Dictionary = _get_function_dict("A" if sym == "a" else sym)
	if not fn_dict.is_empty():
		_inspector_hdr.text = "#%d [%s] %s — %s" % [
			int(fn_dict.get("number", 0)),
			sym,
			_loc_str(fn_dict, "name"),
			_loc_str(fn_dict, "phase")
		]
	else:
		_inspector_hdr.text = Loc.t("propp_inspector_hdr")

	_add_formula_btn.disabled = false
	var details: Array[Dictionary] = _get_subtype_details(sym)
	var show_base: bool = details.size() > 1
	_add_base_btn.visible = show_base
	_add_base_btn.text = Loc.t("propp_add_base_btn_fmt") % sym

	var use_ru: bool = (DataStore.language == "ru")
	for d: Dictionary in details:
		var code: String = str(d.get("code", sym))
		var en_txt: String = str(d.get("en", ""))
		var ru_txt: String = str(d.get("ru", ""))
		var meaning: String = ru_txt if use_ru and not ru_txt.is_empty() else en_txt
		var btn: Button = Button.new()
		btn.toggle_mode = true
		btn.text = code
		btn.tooltip_text = "%s — %s" % [code, meaning]
		btn.pressed.connect(_on_subtype_btn_pressed.bind(code))
		_subtype_flow.add_child(btn)
		_subtype_buttons[code] = btn
	_refresh_subtype_button_styles()
	_render_preview_card()


## Styles subtype chip buttons to highlight `_preview_token` with the symbol's phase color.
func _refresh_subtype_button_styles() -> void:
	var col: Color = get_phase_color(get_symbol_phase(_selected_sym))
	for code_var: Variant in _subtype_buttons.keys():
		var code: String = str(code_var)
		var btn: Button = _subtype_buttons[code_var] as Button
		if btn == null:
			continue
		var active: bool = (code == _preview_token)
		btn.set_pressed_no_signal(active)
		var bg: Color = ThemeBuilder.BG_ELEVATED.lerp(col, 0.30 if active else 0.10)
		var border: Color = col if active else col.darkened(0.20)
		var box: StyleBoxFlat = ThemeBuilder.make_flat_box(bg, border, 4, 9, 4)
		if active:
			box.border_width_left = 2
			box.border_width_top = 2
			box.border_width_right = 2
			box.border_width_bottom = 2
		btn.add_theme_stylebox_override(&"normal", box)
		btn.add_theme_stylebox_override(&"pressed", box)


## Renders the full rich preview card for `_selected_sym` and `_preview_token`.
func _render_preview_card() -> void:
	if _selected_sym.is_empty():
		return
	var phase_en: String = get_symbol_phase(_selected_sym)
	var col_hex: String = get_phase_color(phase_en).to_html(false)
	var fn_dict: Dictionary = _get_function_dict("A" if _selected_sym == "a" else _selected_sym)
	var decoded: String = ParserCls.describe_token(
		_preview_token, DataStore.PROPP_SYMBOL_FALLBACK, DataStore.propp_data, DataStore.language
	)
	var lines: Array[String] = []
	var phase_lbl: String = (
		_get_phase_label(phase_en) if not phase_en.is_empty() else Loc.t("propp_utility_phase")
	)
	lines.append("[b][color=#%s]%s[/color][/b]  [color=#9BA3B0][%s][/color]" % [
		col_hex, decoded if not decoded.is_empty() else _lookup_symbol_name(_selected_sym),
		phase_lbl
	])
	lines.append("[color=#FBBF24][i]%s[/i][/color]" % Loc.t("propp_inspector_preview_tag"))
	lines.append("")
	var linked_tale_keys: Array[String] = []
	if not fn_dict.is_empty():
		var desc_txt: String = _loc_str(fn_dict, "description")
		if not desc_txt.is_empty():
			lines.append("[b]%s[/b] %s" % [Loc.t("propp_inspector_role_lbl"), desc_txt])
		var propp_ex: String = _loc_str(fn_dict, "propp_example")
		if not propp_ex.is_empty():
			var ex_hdr: String = (
				"Пример Проппа: " if DataStore.language == "ru" else "Propp Example: "
			)
			lines.append("[color=#CBD5E1][b]%s[/b]%s[/color]" % [
				ex_hdr, _linkify_propp_example(propp_ex)
			])
			linked_tale_keys = _extract_referenced_tale_keys(propp_ex)
		var game_ex: String = _loc_str(fn_dict, "game_example")
		if not game_ex.is_empty():
			lines.append("[color=#99D9AD]%s%s[/color]" % [Loc.t("game_example_prefix"), game_ex])
	var beat_ids: Array[int] = _get_symbol_beats(_selected_sym)
	if not beat_ids.is_empty():
		var beat_tags: Array[String] = []
		for b_id: int in beat_ids:
			beat_tags.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
		lines.append("[b]%s[/b] %s" % [Loc.t("propp_inspector_beats_lbl"), " • ".join(beat_tags)])
	_preview_rich.text = "\n".join(lines)
	_render_tale_chips(linked_tale_keys)


## Populates focusable keyboard-activatable tale chips below `SubtypePreviewRich`.
func _render_tale_chips(tale_keys: Array[String]) -> void:
	if _tale_chips_box == null or _tale_chips_flow == null:
		return
	for child: Node in _tale_chips_flow.get_children():
		_tale_chips_flow.remove_child(child)
		child.queue_free()
	if tale_keys.is_empty():
		_tale_chips_box.visible = false
		return
	_tale_chips_box.visible = true
	if _tale_chips_hdr != null:
		_tale_chips_hdr.text = Loc.t("propp_linked_tales_hdr")
	var chip_border: Color = Color(0.490, 0.827, 0.988, 1.0)
	var chip_norm: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED.lerp(chip_border, 0.12), chip_border.darkened(0.20), 4, 8, 3
	)
	var chip_hov: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED.lerp(chip_border, 0.24), chip_border, 4, 8, 3
	)
	for tale_key: String in tale_keys:
		var btn: Button = Button.new()
		btn.focus_mode = Control.FOCUS_ALL
		btn.text = _get_tale_chip_label(tale_key)
		btn.tooltip_text = _get_tale_chip_tooltip(tale_key)
		btn.add_theme_font_size_override(&"font_size", 12)
		btn.add_theme_stylebox_override(&"normal", chip_norm)
		btn.add_theme_stylebox_override(&"hover", chip_hov)
		btn.set_meta(&"tale_key", tale_key)
		btn.pressed.connect(_on_tale_chip_pressed.bind(tale_key))
		_tale_chips_flow.add_child(btn)


## Returns a concise localized chip label for `tale_key` (e.g. `"Vasilisa the Beautiful (#104)"`).
func _get_tale_chip_label(tale_key: String) -> String:
	var info_var: Variant = _tale_display_by_key.get(tale_key)
	if not (info_var is Dictionary):
		return tale_key
	var info: Dictionary = info_var
	var use_ru: bool = (DataStore.language == "ru")
	var base: String = str(info.get("ru_short" if use_ru else "en_short", "")).strip_edges()
	if base.is_empty():
		base = tale_key
	var af_num: String = str(info.get("af_num", "")).strip_edges()
	if not af_num.is_empty():
		return "%s (%s%s)" % [base, "№" if use_ru else "#", af_num]
	return base


## Returns the full localized title tooltip for a tale chip.
func _get_tale_chip_tooltip(tale_key: String) -> String:
	var info_var: Variant = _tale_display_by_key.get(tale_key)
	if info_var is Dictionary:
		var info: Dictionary = info_var
		var key_name: String = "title_ru" if DataStore.language == "ru" else "title_en"
		var full_title: String = str(info.get(key_name, "")).strip_edges()
		if not full_title.is_empty():
			return full_title
	return tale_key


## Validates `formula_str` via [ProppFormulaParser.parse] and renders localized decoded breakdown.
func _parse_and_render_formula(formula_str: String) -> void:
	if _formula_debounce_timer != null:
		_formula_debounce_timer.stop()
	_formula_parse_pending = false
	_last_parse_result = ParserCls.parse(
		formula_str,
		DataStore.PROPP_SYMBOL_FALLBACK,
		DataStore.propp_data,
		DataStore.language
	)
	var valid: bool = bool(_last_parse_result.get("valid", false))
	var errors: Array[String] = _variant_to_string_array(_last_parse_result.get("errors"))
	var warnings: Array[String] = _variant_to_string_array(_last_parse_result.get("warnings"))
	var outline: Array[String] = _variant_to_string_array(_last_parse_result.get("outline_lines"))
	var beat_ids: Array[int] = _extract_beat_ids(_last_parse_result.get("suggested_beats"))
	_send_btn.disabled = beat_ids.is_empty()

	if not errors.is_empty():
		_parse_status_lbl.text = Loc.t("warnings_prefix") + " | ".join(errors)
		_parse_status_lbl.modulate = ThemeBuilder.STATUS_ERR
	elif valid and not warnings.is_empty():
		_parse_status_lbl.text = (
			Loc.t("propp_valid_warn_fmt") % [outline.size(), beat_ids.size(), warnings.size()]
		)
		_parse_status_lbl.modulate = ThemeBuilder.STATUS_WARN
	elif valid:
		_parse_status_lbl.text = Loc.t("propp_valid_fmt") % [outline.size(), beat_ids.size()]
		_parse_status_lbl.modulate = ThemeBuilder.STATUS_OK
	else:
		_parse_status_lbl.text = Loc.t("propp_empty_hint")
		_parse_status_lbl.modulate = ThemeBuilder.TEXT_MUTED

	var bb_lines: Array[String] = []
	if not warnings.is_empty():
		bb_lines.append("[b][color=#FBBF24]%s[/color][/b]" % Loc.t("propp_morph_warnings_hdr"))
		for w_msg: String in warnings:
			bb_lines.append("[color=#FBBF24]⚠ %s[/color]" % w_msg)
		bb_lines.append("")
	if not outline.is_empty():
		bb_lines.append("[b]%s[/b]" % Loc.t("propp_outline_hdr"))
		for i: int in range(outline.size()):
			bb_lines.append("%d. %s" % [i + 1, outline[i]])
	if not beat_ids.is_empty():
		bb_lines.append("")
		bb_lines.append("[b]%s[/b]" % Loc.t("propp_mapped_beats_hdr"))
		var beat_tags: Array[String] = []
		for b_id: int in beat_ids:
			beat_tags.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
		bb_lines.append(" • ".join(beat_tags))
	_outline_rich.text = "\n".join(bb_lines)


## Returns the currently selected phase metadata string from `_phase_option`.
func _get_active_phase_filter() -> String:
	if _phase_option == null or _phase_option.selected < 0:
		return ""
	var meta: Variant = _phase_option.get_item_metadata(_phase_option.selected)
	return str(meta) if meta != null else ""


## Returns the localized display name for a canonical English phase string.
func _get_phase_label(phase_en: String) -> String:
	if DataStore.language != "ru":
		return phase_en
	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if funcs_var is Array:
		for item_var: Variant in funcs_var:
			if item_var is Dictionary:
				var fn_d: Dictionary = item_var
				if str(fn_d.get("phase", "")) == phase_en:
					return str(fn_d.get("phase_ru", phase_en))
	return phase_en


## Looks up a localized human-readable name for a palette symbol.
func _lookup_symbol_name(sym: String) -> String:
	if sym == "->":
		return Loc.t("seq_separator")
	var decoded: String = ParserCls.describe_token(
		sym, DataStore.PROPP_SYMBOL_FALLBACK, DataStore.propp_data, DataStore.language
	)
	return decoded if not decoded.is_empty() else sym


## Finds the function dictionary matching `sym` in `propp_data["functions"]`.
func _get_function_dict(sym: String) -> Dictionary:
	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if not (funcs_var is Array):
		return {}
	for item_var: Variant in funcs_var:
		if item_var is Dictionary:
			var fn_d: Dictionary = item_var
			if str(fn_d.get("symbol", "")) == sym:
				return fn_d
	return {}


## Returns subtype detail dicts for `sym` (`"a"` maps to `lack_subtype_details`).
func _get_subtype_details(sym: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fn_dict: Dictionary = _get_function_dict("A" if sym == "a" else sym)
	var keys: Array[String] = []
	if sym == "a":
		keys = ["lack_subtype_details"]
	else:
		keys = ["subtype_details", "variant_subtype_details"]
	for key: String in keys:
		var list_var: Variant = fn_dict.get(key)
		if list_var is Array:
			for item_var: Variant in list_var:
				if item_var is Dictionary:
					var d: Dictionary = item_var
					out.append(d)
	return out


## Returns KGB beat IDs mapped to `sym` from `DataStore.PROPP_SYMBOL_FALLBACK`.
func _get_symbol_beats(sym: String) -> Array[int]:
	var info_var: Variant = DataStore.PROPP_SYMBOL_FALLBACK.get(sym)
	if info_var is Dictionary:
		var info_d: Dictionary = info_var
		return _extract_beat_ids(info_d.get("beats"))
	return []


## Appends `token` to the formula bar and re-parses it.
func _append_formula_token(token: String) -> void:
	var current: String = _formula_edit.text.strip_edges()
	_formula_edit.text = token if current.is_empty() else current + " " + token
	_parse_and_render_formula(_formula_edit.text)


## Returns localized string `<key>_ru` when Russian is active, else `<key>`.
func _loc_str(d: Dictionary, key: String, fallback: String = "") -> String:
	if DataStore.language == "ru":
		var ru_val: String = str(d.get(key + "_ru", "")).strip_edges()
		if not ru_val.is_empty():
			return ru_val
	return str(d.get(key, fallback))


## Converts a Variant array into a typed array of strings.
func _variant_to_string_array(arr_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr_var is Array:
		for item: Variant in arr_var:
			out.append(str(item))
	return out


## Converts a Variant array of beat numbers into a typed `Array[int]`.
func _extract_beat_ids(arr_var: Variant) -> Array[int]:
	var out: Array[int] = []
	if arr_var is Array:
		for item: Variant in arr_var:
			out.append(int(item))
	return out


## Handles palette symbol clicks (preview only, never auto-appends).
func _on_palette_symbol_pressed(sym: String) -> void:
	select_symbol_preview(sym)


## Handles subtype chip clicks (preview only, never auto-appends).
func _on_subtype_btn_pressed(code: String) -> void:
	select_subtype_preview(code)


## Handles phase legend chip toggle by syncing `_phase_option` and filtering palette.
func _on_legend_phase_pressed(phase_en: String) -> void:
	if _func_search_debounce_timer != null:
		_func_search_debounce_timer.stop()
	var target: String = "" if _get_active_phase_filter() == phase_en else phase_en
	for i: int in range(_phase_option.item_count):
		if str(_phase_option.get_item_metadata(i)) == target:
			_phase_option.select(i)
			ThemeBuilder.sync_option_tooltip(_phase_option)
			break
	_rebuild_legend_strip()
	_apply_palette_filter(true)


## Filters palette buttons when the search query changes (debounced while inside tree).
func _on_func_filter_changed(_new_text: String) -> void:
	if _func_search_debounce_timer != null and _func_search_debounce_timer.is_inside_tree():
		_func_search_debounce_timer.start()
	else:
		_apply_palette_filter(true)


## Applies the active function search filter once the typing debounce elapses.
func _on_func_search_debounce_timeout() -> void:
	_apply_palette_filter(true)


## Rebuilds legend highlights and filters palette buttons when phase dropdown changes.
func _on_phase_selected(_index: int) -> void:
	if _func_search_debounce_timer != null:
		_func_search_debounce_timer.stop()
	_rebuild_legend_strip()
	_apply_palette_filter(true)


## Debounces live formula bar re-parsing while the user types rapidly.
func _on_formula_text_changed(new_text: String) -> void:
	if _formula_debounce_timer != null and _formula_debounce_timer.is_inside_tree():
		_formula_parse_pending = true
		_formula_debounce_timer.start()
	else:
		_parse_and_render_formula(new_text)


## Parses the current formula bar text once the typing debounce elapses.
func _on_formula_debounce_timeout() -> void:
	_formula_parse_pending = false
	if _formula_edit != null:
		_parse_and_render_formula(_formula_edit.text)


## Flushes any pending debounced formula edit so `_last_parse_result` is up to date.
func _flush_pending_formula_parse() -> void:
	var had_pending: bool = _formula_parse_pending or (
		_formula_debounce_timer != null and not _formula_debounce_timer.is_stopped()
	)
	if _formula_debounce_timer != null:
		_formula_debounce_timer.stop()
	_formula_parse_pending = false
	if had_pending and _formula_edit != null:
		_parse_and_render_formula(_formula_edit.text)


## Clears the formula bar and resets parse preview.
func _on_clear_formula_pressed() -> void:
	_formula_edit.text = ""
	_parse_and_render_formula("")


## Flushes pending debounced formula parsing and submits when Send to Studio is enabled.
func _on_formula_submitted() -> void:
	_flush_pending_formula_parse()
	if FormSubmitHelperCls.can_submit(_formula_edit, _send_btn, true):
		_on_send_to_studio_pressed()


## Emits `tale_link_clicked` when the user clicks a BBCode folktale link in the inspector.
func _on_preview_meta_clicked(meta: Variant) -> void:
	var meta_str: String = str(meta)
	if meta_str.begins_with("tale:"):
		var tale_id: String = meta_str.substr(5)
		var tale_key: String = str(_tale_key_by_meta_id.get(tale_id, ""))
		if not tale_key.is_empty():
			tale_link_clicked.emit(tale_key)


## Emits `tale_link_clicked` when the user activates a keyboard tale action chip.
func _on_tale_chip_pressed(tale_key: String) -> void:
	if not tale_key.is_empty():
		tale_link_clicked.emit(tale_key)


## Lazily builds Afanasyev number and title lookup tables from `propp_data["worked_examples"]`.
func _ensure_tale_lookup_built() -> void:
	if _tale_lookup_built:
		return
	_tale_lookup_built = true
	_tale_by_afanasyev.clear()
	_tale_title_entries.clear()
	_tale_key_by_meta_id.clear()
	_tale_meta_id_by_key.clear()
	_tale_display_by_key.clear()
	_afanasyev_regex = RegEx.new()
	_afanasyev_regex.compile("(?i)(?:Afanasyev\\s*#|Афанасьев\\s*№)\\s*(\\d+[a-z]?)")

	var ex_var: Variant = DataStore.propp_data.get("worked_examples")
	if not (ex_var is Array):
		return
	var seen_needles: Dictionary = {}
	for item_var: Variant in ex_var:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var canon_key: String = str(d.get("title", "")).strip_edges()
		if canon_key.is_empty():
			continue
		if not _tale_meta_id_by_key.has(canon_key):
			var meta_id: String = "t%d" % _tale_key_by_meta_id.size()
			_tale_key_by_meta_id[meta_id] = canon_key
			_tale_meta_id_by_key[canon_key] = meta_id
		var af_new: String = str(d.get("afanasyev_new", "")).strip_edges().to_lower()
		if not af_new.is_empty() and af_new.is_valid_int():
			_tale_by_afanasyev[af_new] = canon_key
		elif not af_new.is_empty() and not af_new.contains("–") and not af_new.contains("-"):
			_tale_by_afanasyev[af_new] = canon_key

		var base_part: String = canon_key.split(" — ")[0].strip_edges()
		var full_title_ru: String = str(d.get("title_ru", "")).strip_edges()
		var title_ru: String = full_title_ru.split(" — ")[0].strip_edges()
		var en_short: String = base_part
		if not title_ru.is_empty():
			var ru_suffix: String = " (%s)" % title_ru
			if en_short.ends_with(ru_suffix):
				en_short = en_short.substr(0, en_short.length() - ru_suffix.length()).strip_edges()
		_tale_display_by_key[canon_key] = {
			"en_short": en_short,
			"ru_short": title_ru if not title_ru.is_empty() else en_short,
			"title_en": canon_key,
			"title_ru": full_title_ru if not full_title_ru.is_empty() else canon_key,
			"af_num": str(d.get("afanasyev_new", "")).strip_edges()
		}
		var candidates: Array[String] = []
		if not title_ru.is_empty():
			candidates.append(title_ru)
		var paren_idx: int = base_part.find("(")
		if paren_idx > 0:
			candidates.append(base_part.substr(0, paren_idx).strip_edges())
			var close_idx: int = base_part.rfind(")")
			if close_idx > paren_idx + 1:
				var inner: String = base_part.substr(paren_idx + 1, close_idx - paren_idx - 1).strip_edges()
				if not inner.is_empty():
					candidates.append(inner)
		else:
			candidates.append(base_part)
		for cand: String in candidates:
			var low: String = cand.to_lower()
			if low.length() >= 5 and not seen_needles.has(low):
				seen_needles[low] = true
				_tale_title_entries.append({
					"needle": cand,
					"needle_lower": low,
					"key": canon_key
				})
	_tale_title_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("needle_lower", "")).length() > str(b.get("needle_lower", "")).length()
	)


## Finds sorted non-overlapping tale reference spans inside `raw_text`.
func _find_tale_spans(raw_text: String) -> Array[Dictionary]:
	_ensure_tale_lookup_built()
	var spans: Array[Dictionary] = []
	if raw_text.is_empty():
		return spans
	if _afanasyev_regex != null:
		for m: RegExMatch in _afanasyev_regex.search_all(raw_text):
			var num: String = m.get_string(1).to_lower()
			if _tale_by_afanasyev.has(num):
				spans.append({
					"start": m.get_start(0),
					"end": m.get_end(0),
					"key": str(_tale_by_afanasyev[num])
				})
	var lower_txt: String = raw_text.to_lower()
	for entry: Dictionary in _tale_title_entries:
		var needle_low: String = str(entry.get("needle_lower", ""))
		var key: String = str(entry.get("key", ""))
		var from_idx: int = 0
		while from_idx < lower_txt.length():
			var hit: int = lower_txt.find(needle_low, from_idx)
			if hit == -1:
				break
			var hit_end: int = hit + needle_low.length()
			if _span_is_free(spans, hit, hit_end) and _has_word_boundary(raw_text, hit, hit_end):
				spans.append({"start": hit, "end": hit_end, "key": key})
			from_idx = hit_end
	spans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("start", 0)) < int(b.get("start", 0))
	)
	return spans


## Returns deduplicated canonical tale keys referenced in `raw_text` in order of appearance.
func _extract_referenced_tale_keys(raw_text: String) -> Array[String]:
	var keys: Array[String] = []
	var seen: Dictionary = {}
	for sp: Dictionary in _find_tale_spans(raw_text):
		var k: String = str(sp.get("key", ""))
		if not k.is_empty() and not seen.has(k):
			seen[k] = true
			keys.append(k)
	return keys


## Converts Afanasyev numbers and known tale titles in `raw_text` into clickable BBCode links.
func _linkify_propp_example(raw_text: String) -> String:
	var spans: Array[Dictionary] = _find_tale_spans(raw_text)
	if spans.is_empty():
		return raw_text
	var out: String = ""
	var cursor: int = 0
	for sp: Dictionary in spans:
		var s: int = int(sp.get("start", 0))
		var e: int = int(sp.get("end", 0))
		var k: String = str(sp.get("key", ""))
		if s < cursor:
			continue
		out += raw_text.substr(cursor, s - cursor)
		var meta_id: String = str(_tale_meta_id_by_key.get(k, ""))
		if meta_id.is_empty():
			meta_id = "t%d" % _tale_key_by_meta_id.size()
			_tale_key_by_meta_id[meta_id] = k
			_tale_meta_id_by_key[k] = meta_id
		out += "[url=tale:%s][color=#7DD3FC][u]%s[/u][/color][/url]" % [
			meta_id, raw_text.substr(s, e - s)
		]
		cursor = e
	out += raw_text.substr(cursor)
	return out


## Returns true if `[start, end)` does not overlap any span already collected.
func _span_is_free(spans: Array[Dictionary], start: int, end: int) -> bool:
	for sp: Dictionary in spans:
		if start < int(sp.get("end", 0)) and end > int(sp.get("start", 0)):
			return false
	return true


## Returns true if `[start, end)` sits on non-alphanumeric boundaries in `txt`.
func _has_word_boundary(txt: String, start: int, end: int) -> bool:
	var left_ok: bool = start == 0 or not txt[start - 1].is_valid_unicode_identifier()
	var right_ok: bool = end >= txt.length() or not txt[end].is_valid_unicode_identifier()
	return left_ok and right_ok


## Emits the structured Propp formula payload to Beat Studio via [Events.send_formula_to_studio].
func _on_send_to_studio_pressed() -> void:
	_flush_pending_formula_parse()
	var beat_ids: Array[int] = _extract_beat_ids(_last_parse_result.get("suggested_beats"))
	var toks_var: Variant = _last_parse_result.get("tokens")
	var toks: Array = (toks_var as Array).duplicate(true) if toks_var is Array else []
	if beat_ids.is_empty() and toks.is_empty():
		return
	var mv_var: Variant = _last_parse_result.get("moves")
	var ord_var: Variant = _last_parse_result.get("ordered_beats")
	var formula_str: String = _formula_edit.text.strip_edges()
	var outline: Array[String] = _variant_to_string_array(_last_parse_result.get("outline_lines"))
	var note: String = "Propp Formula: %s\nOutline: %s" % [formula_str, " -> ".join(outline)]
	Events.send_formula_to_studio.emit(beat_ids, "propp", note, {
		"formula_string": formula_str,
		"tokens": toks,
		"moves": (mv_var as Array).duplicate(true) if mv_var is Array else [],
		"ordered_beats": (ord_var as Array).duplicate(true) if ord_var is Array else []
	})
