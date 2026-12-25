## Read-only localized keyboard shortcut reference dialog grouped by workspace context.
class_name ShortcutHelpDialog
extends AcceptDialog

## Shortcut helper preload for dynamic platform modifier labels.
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Ordered shortcut reference groups (`[group_loc_key, Array[[combo_tmpl, desc_loc_key]]]`).
const SHORTCUT_GROUPS: Array[Array] = [
	[
		"shortcuts_grp_global",
		[
			["{mod}+S", "sc_save"],
			["{mod}+F", "sc_find"],
			["{mod}+Z", "sc_undo"],
			["{mod}+Shift+Z / {mod}+Y", "sc_redo"],
			["{mod}+N", "sc_new_item"],
			["{mod}+E", "sc_export"],
			["{mod}+1 .. {mod}+9", "sc_switch_tabs"],
			["Ctrl+Tab / Ctrl+Shift+Tab", "sc_cycle_tabs"],
			["{mod}+\\", "sc_toggle_split_view"],
			["Escape", "sc_cancel_clear"],
			["F1 / {mod}+/", "sc_help"]
		]
	],
	[
		"shortcuts_grp_screenplay",
		[
			["Tab / Shift+Tab", "sc_fountain_cycle"],
			["{mod}+Alt+1", "sc_fmt_scene"],
			["{mod}+Alt+2", "sc_fmt_action"],
			["{mod}+Alt+3", "sc_fmt_character"],
			["{mod}+Alt+4", "sc_fmt_paren"],
			["{mod}+Alt+5", "sc_fmt_dialogue"],
			["{mod}+Alt+6", "sc_fmt_transition"],
			["{mod}+Shift+N", "sc_fmt_note"],
			["Alt+Up / Alt+Down", "sc_beat_nav"],
			["{mod}+Shift+P", "sc_toggle_preview"],
			["{mod}+= / {mod}+- / {mod}+0", "sc_editor_zoom"]
		]
	],
	[
		"shortcuts_grp_beat_studio",
		[
			["Shift+Click", "sc_range_select"],
			["{mod}+Click", "sc_toggle_select"],
			["{mod}+D", "sc_duplicate_cell"],
			["Delete / Backspace", "sc_delete_cell"],
			["Escape", "sc_clear_sel_stop_ai"]
		]
	],
	[
		"shortcuts_grp_ref_board",
		[
			["{mod}+= / {mod}+- / {mod}+0", "sc_canvas_zoom"],
			["{mod}+D", "sc_duplicate_card"],
			["Delete / Backspace", "sc_delete_card"],
			["Space+Drag", "sc_pan_canvas"]
		]
	]
]

## Scrollable body container populated with grouped shortcut tables.
var _content_vbox: VBoxContainer = null


## Configures dialog dimensions and builds the scrollable layout once.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	size = Vector2i(620, 560)
	_build_ui()
	refresh_content()


## Rebuilds all group headers and shortcut rows for the current language and platform.
func refresh_content() -> void:
	title = Loc.t("shortcuts_dialog_title")
	if _content_vbox == null:
		return
	for child: Node in _content_vbox.get_children():
		child.queue_free()
	for grp: Array in SHORTCUT_GROUPS:
		_add_group_section(str(grp[0]), grp[1])


## Opens the dialog centered with freshly localized content.
func open_centered() -> void:
	refresh_content()
	popup_centered(size)


## Builds the dialog scroll container and inner vertical content box.
func _build_ui() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)

	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_left", 8)
	margin.add_theme_constant_override(&"margin_top", 6)
	margin.add_theme_constant_override(&"margin_right", 12)
	margin.add_theme_constant_override(&"margin_bottom", 8)
	scroll.add_child(margin)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(_content_vbox)


## Appends one titled shortcut group panel to `_content_vbox`.
func _add_group_section(header_key: String, rows_var: Variant) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_PANEL, ThemeBuilder.BORDER, 5, 10, 8)
	)
	_content_vbox.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 5)
	panel.add_child(vbox)

	var hdr: Label = Label.new()
	hdr.text = Loc.t(header_key)
	hdr.add_theme_font_size_override(&"font_size", 14)
	hdr.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	vbox.add_child(hdr)

	if not (rows_var is Array):
		return
	var rows: Array = rows_var
	for row_var: Variant in rows:
		if not (row_var is Array):
			continue
		var row: Array = row_var
		if row.size() < 2:
			continue
		vbox.add_child(_make_shortcut_row(str(row[0]), str(row[1])))


## Builds a single horizontal keybinding + localized description row.
func _make_shortcut_row(combo_tmpl: String, desc_key: String) -> HBoxContainer:
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override(&"separation", 12)

	var key_lbl: Label = Label.new()
	key_lbl.text = ShortcutHelperCls.format_shortcut(combo_tmpl)
	key_lbl.custom_minimum_size = Vector2(220.0, 0.0)
	key_lbl.add_theme_font_size_override(&"font_size", 12)
	key_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_WARN)
	hbox.add_child(key_lbl)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = Loc.t(desc_key)
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override(&"font_size", 12)
	desc_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
	hbox.add_child(desc_lbl)

	return hbox
