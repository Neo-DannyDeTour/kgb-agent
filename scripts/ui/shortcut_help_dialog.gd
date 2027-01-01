## Read-only localized keyboard shortcut reference dialog grouped by workspace context.
class_name ShortcutHelpDialog
extends AcceptDialog

## Shortcut helper and focus lifecycle preloads for platform labels and modal focus.
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Preferred logical dialog dimensions before viewport clamping.
const PREFERRED_SIZE: Vector2i = Vector2i(660, 580)

## Vertical scroll increment in pixels for Up/Down arrow navigation.
const SCROLL_LINE_STEP: int = 48

## Fallback vertical page scroll increment when container height is not yet laid out.
const SCROLL_PAGE_FALLBACK: int = 240

## Ordered shortcut reference groups (`[group_loc_key, Array[[combo_tmpl, desc_loc_key]]]`).
const SHORTCUT_GROUPS: Array[Array] = [
	[
		"shortcuts_grp_global",
		[
			["{mod}+S", "sc_save"],
			["{mod}+F", "sc_find"],
			["{mod}+Z", "sc_undo"],
			["{mod}+Shift+Z / {mod}+Y", "sc_redo"],
			["{mod}+Alt+Z", "sc_undo_in_text"],
			["{mod}+Alt+Y", "sc_redo_in_text"],
			["{mod}+N", "sc_new_item"],
			["{mod}+E", "sc_export"],
			["{mod}+1 .. {mod}+9", "sc_switch_tabs"],
			["Ctrl+Tab / Ctrl+Shift+Tab", "sc_cycle_tabs"],
			["{mod}+\\", "sc_toggle_split_view"],
			["{mod}+= / {mod}+- / {mod}+0", "sc_global_zoom"],
			["F11 / Alt+Enter", "sc_toggle_fullscreen"],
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
			["{mod}+= / {mod}+- / {mod}+0", "sc_editor_zoom"],
			["{mod}+Shift+F", "sc_find_navigator"],
			["Ctrl+Space", "sc_autocomplete"],
			["Escape", "sc_exit_editor_focus"]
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
			["Space+Drag", "sc_pan_canvas"],
			["C", "sc_group_cards"],
			["{mod}+V", "sc_paste_card"],
			["Arrows / Shift+Arrows", "sc_pan_canvas_keys"],
			["Arrows", "sc_nudge_card"],
			["Shift+Arrows", "sc_resize_card"],
			["Enter", "sc_open_card"]
		]
	],
	[
		"shortcuts_grp_beat_timeline",
		[
			["{mod}+S", "sc_timeline_save"],
			["{mod}+N", "sc_timeline_add"],
			["{mod}+E", "sc_timeline_export"],
			["{mod}+= / {mod}+- / {mod}+0", "sc_timeline_zoom"]
		]
	]
]

## Top header banner title label inside the dialog body.
var _header_title_label: Label = null

## Top search input for case-insensitive shortcut and description filtering.
var _filter_edit: LineEdit = null

## Focusable scroll container hosting the shortcut groups list.
var _scroll: ScrollContainer = null

## Scrollable body container populated with grouped shortcut tables.
var _content_vbox: VBoxContainer = null

## Empty-state label shown when no shortcut rows match the active filter.
var _empty_label: Label = null

## Built group panels and row search metadata for live filtering.
var _group_entries: Array[Dictionary] = []


## Configures dialog dimensions and builds the scrollable layout once.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	size = PREFERRED_SIZE
	_apply_dialog_theme()
	_build_ui()
	refresh_content()


## Applies a dark professional panel style using ThemeBuilder tokens to the dialog window.
func _apply_dialog_theme() -> void:
	var win_bg: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_BASE, ThemeBuilder.BORDER, 10, 12, 10
	)
	add_theme_stylebox_override(&"panel", win_bg)


## Rebuilds all group headers and shortcut rows for the current language and platform.
func refresh_content() -> void:
	title = Loc.t("shortcuts_dialog_title")
	if _header_title_label != null:
		_header_title_label.text = title
	if _filter_edit != null:
		_filter_edit.placeholder_text = Loc.t("shortcuts_filter_placeholder")
	if _empty_label != null:
		_empty_label.text = Loc.t("shortcuts_no_matches")
	if _content_vbox == null:
		return
	for child: Node in _content_vbox.get_children():
		if child != _empty_label:
			_content_vbox.remove_child(child)
			child.queue_free()
	_group_entries.clear()
	for grp: Array in SHORTCUT_GROUPS:
		_group_entries.append(_add_group_section(str(grp[0]), grp[1]))
	var active_query: String = _filter_edit.text if _filter_edit != null else ""
	_apply_filter(active_query)


## Opens the dialog centered with freshly localized content and managed modal focus.
func open_centered(fallback_focus: Control = null) -> void:
	if _filter_edit != null and not _filter_edit.text.is_empty():
		_filter_edit.text = ""
	refresh_content()
	if _scroll != null:
		_scroll.scroll_vertical = 0
	FocusLifecycleCls.open_modal(self, _filter_edit, fallback_focus, PREFERRED_SIZE)


## Builds the dialog body with an accent header, filter input, and focusable scroll container.
func _build_ui() -> void:
	var body_vbox: VBoxContainer = VBoxContainer.new()
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override(&"separation", 10)
	add_child(body_vbox)

	var header_panel: PanelContainer = PanelContainer.new()
	header_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hdr_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		Color(0.110, 0.141, 0.212, 0.92), Color(0.302, 0.545, 1.0, 0.35), 8, 14, 10
	)
	hdr_box.border_width_left = 3
	hdr_box.border_color = ThemeBuilder.ACCENT
	header_panel.add_theme_stylebox_override(&"panel", hdr_box)
	_header_title_label = Label.new()
	_header_title_label.add_theme_font_size_override(&"font_size", 16)
	_header_title_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
	header_panel.add_child(_header_title_label)
	body_vbox.add_child(header_panel)

	_filter_edit = LineEdit.new()
	_filter_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter_edit.clear_button_enabled = true
	_filter_edit.placeholder_text = Loc.t("shortcuts_filter_placeholder")
	_filter_edit.add_theme_stylebox_override(
		&"normal",
		ThemeBuilder.make_flat_box(
			ThemeBuilder.BG_BASE, ThemeBuilder.BORDER, 6, 10, 7
		)
	)
	_filter_edit.text_changed.connect(_on_filter_text_changed)
	_filter_edit.gui_input.connect(_on_nav_gui_input.bind(_filter_edit))
	body_vbox.add_child(_filter_edit)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.focus_mode = Control.FOCUS_ALL
	_scroll.gui_input.connect(_on_nav_gui_input.bind(_scroll))
	body_vbox.add_child(_scroll)

	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_left", 8)
	margin.add_theme_constant_override(&"margin_top", 6)
	margin.add_theme_constant_override(&"margin_right", 12)
	margin.add_theme_constant_override(&"margin_bottom", 8)
	_scroll.add_child(margin)

	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(_content_vbox)

	_empty_label = Label.new()
	_empty_label.text = Loc.t("shortcuts_no_matches")
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.visible = false
	_empty_label.add_theme_font_size_override(&"font_size", 13)
	_empty_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_content_vbox.add_child(_empty_label)


## Appends one titled shortcut group panel to `_content_vbox` and returns filter metadata.
func _add_group_section(header_key: String, rows_var: Variant) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(
			ThemeBuilder.BG_PANEL, ThemeBuilder.BORDER, 8, 12, 10
		)
	)
	_content_vbox.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 3)
	panel.add_child(vbox)

	var hdr_bar: HBoxContainer = HBoxContainer.new()
	hdr_bar.add_theme_constant_override(&"separation", 8)
	var accent_bar: ColorRect = ColorRect.new()
	accent_bar.color = ThemeBuilder.ACCENT
	accent_bar.custom_minimum_size = Vector2(3.0, 16.0)
	hdr_bar.add_child(accent_bar)
	var hdr: Label = Label.new()
	hdr.text = Loc.t(header_key)
	hdr.add_theme_font_size_override(&"font_size", 13)
	hdr.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	hdr_bar.add_child(hdr)
	vbox.add_child(hdr_bar)

	var row_sep: HSeparator = HSeparator.new()
	row_sep.modulate = Color(1.0, 1.0, 1.0, 0.25)
	vbox.add_child(row_sep)

	var row_entries: Array[Dictionary] = []
	var row_idx: int = 0
	if rows_var is Array:
		var rows: Array = rows_var
		for row_var: Variant in rows:
			if not (row_var is Array):
				continue
			var row: Array = row_var
			if row.size() < 2:
				continue
			var combo_text: String = ShortcutHelperCls.format_shortcut(str(row[0]))
			var desc_text: String = Loc.t(str(row[1]))
			var row_node: Control = _make_shortcut_row(combo_text, desc_text, row_idx % 2 == 1)
			vbox.add_child(row_node)
			row_entries.append({
				"node": row_node,
				"combo_lower": combo_text.to_lower(),
				"desc_lower": desc_text.to_lower()
			})
			row_idx += 1

	return {
		"panel": panel,
		"rows": row_entries
	}


## Builds a single horizontal keycap pill + localized description row with optional alt tint.
func _make_shortcut_row(combo_text: String, desc_text: String, alt_bg: bool) -> Control:
	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row_box: StyleBoxFlat = StyleBoxFlat.new()
	row_box.bg_color = Color(1.0, 1.0, 1.0, 0.035) if alt_bg else Color(0.0, 0.0, 0.0, 0.0)
	row_box.corner_radius_top_left = 4
	row_box.corner_radius_top_right = 4
	row_box.corner_radius_bottom_right = 4
	row_box.corner_radius_bottom_left = 4
	row_box.content_margin_left = 6.0
	row_box.content_margin_right = 6.0
	row_box.content_margin_top = 4.0
	row_box.content_margin_bottom = 4.0
	row_panel.add_theme_stylebox_override(&"panel", row_box)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override(&"separation", 12)
	row_panel.add_child(hbox)

	var key_container: HFlowContainer = HFlowContainer.new()
	key_container.custom_minimum_size = Vector2(236.0, 0.0)
	key_container.add_theme_constant_override(&"h_separation", 4)
	key_container.add_theme_constant_override(&"v_separation", 3)
	var parts: PackedStringArray = combo_text.split(" / ", false)
	for i: int in range(parts.size()):
		if i > 0:
			var slash_lbl: Label = Label.new()
			slash_lbl.text = "/"
			slash_lbl.add_theme_font_size_override(&"font_size", 12)
			slash_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
			key_container.add_child(slash_lbl)
		key_container.add_child(_make_keycap_pill(parts[i]))
	hbox.add_child(key_container)

	var desc_lbl: Label = Label.new()
	desc_lbl.text = desc_text
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override(&"font_size", 12)
	desc_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
	hbox.add_child(desc_lbl)

	return row_panel


## Builds a compact rounded keycap badge panel for a single shortcut chord.
func _make_keycap_pill(key_text: String) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	var pill_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 5, 7, 2
	)
	pill_box.border_width_bottom = 2
	pill.add_theme_stylebox_override(&"panel", pill_box)
	var lbl: Label = Label.new()
	lbl.text = key_text
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", Color(0.95, 0.80, 0.45, 1.0))
	pill.add_child(lbl)
	return pill


## Applies live filter text changes and resets scroll to the top of results.
func _on_filter_text_changed(new_text: String) -> void:
	_apply_filter(new_text)
	if _scroll != null:
		_scroll.scroll_vertical = 0


## Filters shortcut rows case-insensitively, hides empty groups, and toggles empty-state label.
func _apply_filter(query: String) -> void:
	var needle: String = query.strip_edges().to_lower()
	var any_visible: bool = false
	for grp_entry: Dictionary in _group_entries:
		var panel: Control = grp_entry.get("panel") as Control
		var rows_var: Variant = grp_entry.get("rows")
		var group_has_match: bool = false
		if rows_var is Array:
			var rows: Array = rows_var
			for row_var: Variant in rows:
				if not (row_var is Dictionary):
					continue
				var row_entry: Dictionary = row_var
				var row_node: Control = row_entry.get("node") as Control
				var combo_lower: String = str(row_entry.get("combo_lower", ""))
				var desc_lower: String = str(row_entry.get("desc_lower", ""))
				var matches: bool = (
					needle.is_empty()
					or combo_lower.contains(needle)
					or desc_lower.contains(needle)
				)
				if row_node != null:
					row_node.visible = matches
				if matches:
					group_has_match = true
		if panel != null:
			panel.visible = group_has_match
		if group_has_match:
			any_visible = true
	if _empty_label != null:
		_empty_label.visible = not any_visible


## Handles keyboard scroll keys and Escape filter-clearing from filter input or scroll container.
func _on_nav_gui_input(event: InputEvent, source: Control) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed:
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if source == _filter_edit and key_ev.keycode == KEY_ESCAPE:
		if _filter_edit != null and not _filter_edit.text.is_empty():
			_filter_edit.text = ""
			_on_filter_text_changed("")
			source.accept_event()
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
		return
	var page_step: int = _get_scroll_page_step()
	var delta: int = 0
	match key_ev.keycode:
		KEY_UP:
			delta = -SCROLL_LINE_STEP
		KEY_DOWN:
			delta = SCROLL_LINE_STEP
		KEY_PAGEUP:
			delta = -page_step
		KEY_PAGEDOWN:
			delta = page_step
		_:
			return
	_scroll_by(delta)
	source.accept_event()


## Returns the vertical page scroll increment based on current scroll container height.
func _get_scroll_page_step() -> int:
	if _scroll != null and _scroll.size.y > float(SCROLL_LINE_STEP):
		return maxi(SCROLL_LINE_STEP, int(_scroll.size.y) - SCROLL_LINE_STEP)
	return SCROLL_PAGE_FALLBACK


## Adjusts vertical scroll position by `delta` pixels, clamped to non-negative offsets.
func _scroll_by(delta: int) -> void:
	if _scroll == null:
		return
	_scroll.scroll_vertical = maxi(0, _scroll.scroll_vertical + delta)
