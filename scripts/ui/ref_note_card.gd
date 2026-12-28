## Lightweight draggable and resizable sticky note card rendered inside [RefCanvas].
class_name RefNoteCard
extends PanelContainer

## Emitted when title, body, color, position, or size changes.
signal note_changed(chapter_id: String, note_id: String, data: Dictionary)

## Emitted when the user clicks the delete button on this note card.
signal note_deleted(chapter_id: String, note_id: String)

## Emitted on left-click with Shift/Ctrl modifier state for multi-selection.
signal note_clicked(note_id: String, shift_held: bool, ctrl_held: bool)

## Emitted incrementally while dragging so selected siblings move together.
signal note_drag_delta(note_id: String, world_delta: Vector2)

## Emitted on right-click to open the canvas context menu.
signal note_context_menu_requested(note_id: String, world_pos: Vector2)

## Preloaded theme builder for shared flat StyleBoxes and colors.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Preloaded image card helper for consistent crimson delete button styling.
const RefImageCardCls = preload("res://scripts/ui/ref_image_card.gd")

## Minimum note card width in world units.
const MIN_WIDTH: float = 140.0

## Minimum note card height in world units.
const MIN_HEIGHT: float = 100.0

## Default sticky note dimensions when saved data omits explicit size.
const DEFAULT_SIZE: Vector2 = Vector2(240.0, 160.0)

## Bottom-right square resize handle dimension in world units.
const HANDLE_SIZE: float = 16.0

## Default amber sticky note hex color.
const DEFAULT_COLOR_HEX: String = "#FBBF24"

## Four-color sticky note swatch palette cycled via the header color button.
const SWATCH_HEXES: Array[String] = [
	"#FBBF24", "#34D399", "#60A5FA", "#F472B6"
]

## Alpha applied to the dark-tinted sticky note body fill.
const BODY_ALPHA: float = 0.20

## Alpha applied to the sticky note header strip fill.
const HEADER_ALPHA: float = 0.42

## Owning chapter ID.
var chapter_id: String = ""

## Unique note ID inside the chapter's `ref_board.notes` array.
var note_id: String = ""

## Editable note title text.
var title_text: String = "Note"

## Editable note body text.
var body_text: String = ""

## Current swatch hex color string.
var color_hex: String = DEFAULT_COLOR_HEX

## Callable returning the owning [RefCanvas] zoom float for drag math.
var zoom_getter: Callable = Callable()

## Selection state highlighting the note with a 2px accent border.
var is_selected: bool = false: set = set_selected

## True after internal child controls are constructed once.
var _ui_built: bool = false

## True while dragging the header to move the note card.
var _is_dragging: bool = false

## True while dragging the bottom-right handle to resize the note card.
var _is_resizing: bool = false

## Global mouse position when drag or resize started.
var _drag_start_mouse: Vector2 = Vector2.ZERO

## Card world position snapshot when move drag started.
var _drag_start_pos: Vector2 = Vector2.ZERO

## Card world size snapshot when resize drag started.
var _resize_start_size: Vector2 = Vector2.ZERO

## True if position or size changed during the current mouse gesture.
var _gesture_dirty: bool = false

## Header strip container supporting drag and right-click menu.
var _header_panel: PanelContainer = null

## Editable note title [LineEdit].
var _title_edit: LineEdit = null

## Swatch cycler button displaying current note color.
var _color_btn: Button = null

## Crimson delete (`✕`) button.
var _del_btn: Button = null

## Editable note body [TextEdit].
var _body_edit: TextEdit = null

## Bottom-right 16x16 resize grip control.
var _resize_handle: Control = null


## Disables per-frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)


## Initializes note identity, text, color, geometry, and builds child UI controls.
func setup(
	ch_id: String,
	data: Dictionary,
	origin: Vector2 = Vector2.ZERO,
	zoom_fn: Callable = Callable()
) -> void:
	chapter_id = ch_id
	note_id = str(data.get("id", "")).strip_edges()
	var raw_title: String = str(data.get("title", "")).strip_edges()
	title_text = raw_title if not raw_title.is_empty() else _loc_t("ref_note_default_title", "Note")
	body_text = str(data.get("body", ""))
	color_hex = _sanitize_color_hex(str(data.get("color", DEFAULT_COLOR_HEX)))
	zoom_getter = zoom_fn
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_build_ui()
	var rel_pos: Vector2 = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	var note_w: float = maxf(MIN_WIDTH, float(data.get("w", DEFAULT_SIZE.x)))
	var note_h: float = maxf(MIN_HEIGHT, float(data.get("h", DEFAULT_SIZE.y)))
	position = origin + rel_pos
	size = Vector2(note_w, note_h)
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)
	_sync_ui_values()
	_apply_styles()


## Serializes current note state into a chapter-relative persistence dictionary.
func to_data(origin: Vector2 = Vector2.ZERO) -> Dictionary:
	var rel_pos: Vector2 = position - origin
	return {
		"id": note_id,
		"title": title_text,
		"body": body_text,
		"x": rel_pos.x,
		"y": rel_pos.y,
		"w": size.x,
		"h": size.y,
		"color": color_hex
	}


## Sets selection highlight state and refreshes border styling.
func set_selected(selected: bool) -> void:
	if is_selected == selected:
		return
	is_selected = selected
	_apply_styles()


## Cycles through the 4 sticky note swatch colors and optionally emits [signal note_changed].
func cycle_color(emit_change: bool = true) -> void:
	var idx: int = SWATCH_HEXES.find(color_hex.to_upper())
	var next_idx: int = (idx + 1) % SWATCH_HEXES.size() if idx >= 0 else 0
	color_hex = SWATCH_HEXES[next_idx]
	_apply_styles()
	if emit_change:
		note_changed.emit(chapter_id, note_id, to_data())


## Returns the editable title [LineEdit] control.
func get_title_edit() -> LineEdit:
	return _title_edit


## Returns the editable body [TextEdit] control.
func get_body_edit() -> TextEdit:
	return _body_edit


## Returns the color cycler button control.
func get_color_button() -> Button:
	return _color_btn


## Returns the crimson delete button control.
func get_delete_button() -> Button:
	return _del_btn


## Updates localized placeholders and tooltips when language changes.
func refresh_locale() -> void:
	if not _ui_built:
		return
	if _title_edit != null:
		_title_edit.placeholder_text = _loc_t("ref_note_title_ph", "Note title...")
	if _body_edit != null:
		_body_edit.placeholder_text = _loc_t("ref_note_body_ph", "Write sticky note...")
	if _color_btn != null:
		_color_btn.tooltip_text = _loc_t("ref_note_color_tip", "Cycle note color")
	if _del_btn != null:
		_del_btn.tooltip_text = _loc_t("delete_btn", "Delete")


## Builds note header, editable body, and resize handle once.
func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	gui_input.connect(_on_header_gui_input)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 4)
	add_child(root_vbox)

	_header_panel = PanelContainer.new()
	_header_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_header_panel.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_header_panel.gui_input.connect(_on_header_gui_input)
	root_vbox.add_child(_header_panel)

	var hdr_hbox: HBoxContainer = HBoxContainer.new()
	hdr_hbox.add_theme_constant_override(&"separation", 4)
	hdr_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	_header_panel.add_child(hdr_hbox)

	_title_edit = LineEdit.new()
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.placeholder_text = _loc_t("ref_note_title_ph", "Note title...")
	_title_edit.add_theme_font_size_override(&"font_size", 12)
	_title_edit.text_submitted.connect(_on_title_submitted)
	_title_edit.focus_exited.connect(_on_title_focus_exited)
	hdr_hbox.add_child(_title_edit)

	_color_btn = Button.new()
	_color_btn.custom_minimum_size = Vector2(20.0, 20.0)
	_color_btn.tooltip_text = _loc_t("ref_note_color_tip", "Cycle note color")
	_color_btn.pressed.connect(func() -> void: cycle_color(true))
	hdr_hbox.add_child(_color_btn)

	_del_btn = Button.new()
	_del_btn.text = "✕"
	_del_btn.custom_minimum_size = Vector2(24.0, 22.0)
	_del_btn.tooltip_text = _loc_t("delete_btn", "Delete")
	RefImageCardCls.apply_delete_style(_del_btn)
	_del_btn.pressed.connect(_on_delete_pressed)
	hdr_hbox.add_child(_del_btn)

	var body_wrap: Control = Control.new()
	body_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(body_wrap)

	_body_edit = TextEdit.new()
	_body_edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body_edit.placeholder_text = _loc_t("ref_note_body_ph", "Write sticky note...")
	_body_edit.add_theme_font_size_override(&"font_size", 12)
	_body_edit.focus_exited.connect(_on_body_focus_exited)
	body_wrap.add_child(_body_edit)

	_resize_handle = Control.new()
	_resize_handle.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_resize_handle.offset_left = -HANDLE_SIZE
	_resize_handle.offset_top = -HANDLE_SIZE
	_resize_handle.offset_right = 0.0
	_resize_handle.offset_bottom = 0.0
	_resize_handle.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_resize_handle.mouse_filter = Control.MOUSE_FILTER_STOP
	_resize_handle.draw.connect(_on_draw_resize_grip)
	_resize_handle.gui_input.connect(_on_resize_gui_input)
	body_wrap.add_child(_resize_handle)


## Copies current `title_text` and `body_text` into child edit widgets.
func _sync_ui_values() -> void:
	if _title_edit != null and _title_edit.text != title_text:
		_title_edit.text = title_text
	if _body_edit != null and _body_edit.text != body_text:
		_body_edit.text = body_text


## Applies tinted sticky-note background, header, swatch, and selection border styles.
func _apply_styles() -> void:
	if not _ui_built:
		return
	var base_col: Color = Color.html(color_hex)
	var bg_col: Color = Color(
		lerpf(ThemeBuilderCls.BG_PANEL.r, base_col.r, BODY_ALPHA),
		lerpf(ThemeBuilderCls.BG_PANEL.g, base_col.g, BODY_ALPHA),
		lerpf(ThemeBuilderCls.BG_PANEL.b, base_col.b, BODY_ALPHA),
		0.96
	)
	var border_col: Color = ThemeBuilderCls.ACCENT if is_selected else base_col
	var panel_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(bg_col, border_col, 5, 4, 4)
	var bw: int = 2 if is_selected else 1
	panel_box.border_width_left = bw
	panel_box.border_width_top = bw
	panel_box.border_width_right = bw
	panel_box.border_width_bottom = bw
	add_theme_stylebox_override(&"panel", panel_box)

	var hdr_col: Color = Color(base_col.r, base_col.g, base_col.b, HEADER_ALPHA)
	var hdr_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(hdr_col, base_col, 3, 4, 2)
	_header_panel.add_theme_stylebox_override(&"panel", hdr_box)

	var swatch_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(base_col, Color.WHITE, 3, 2, 2)
	_color_btn.add_theme_stylebox_override(&"normal", swatch_box)
	_color_btn.add_theme_stylebox_override(&"hover", swatch_box)
	_color_btn.add_theme_stylebox_override(&"pressed", swatch_box)


## Handles header drag-to-move, selection click, and right-click context menu.
func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if not is_selected:
					note_clicked.emit(note_id, false, false)
				note_context_menu_requested.emit(note_id, position + mb.position)
				accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if Input.is_key_pressed(KEY_SPACE):
				return
			note_clicked.emit(note_id, mb.shift_pressed, mb.ctrl_pressed or mb.meta_pressed)
			grab_focus()
			move_to_front()
			_is_dragging = true
			_gesture_dirty = false
			_drag_start_mouse = get_global_mouse_position()
			_drag_start_pos = position
			accept_event()
		elif _is_dragging:
			_finish_gesture()
			accept_event()
	elif event is InputEventMouseMotion and _is_dragging:
		var target_pos: Vector2 = (
			_drag_start_pos + (get_global_mouse_position() - _drag_start_mouse) / _get_zoom()
		)
		var step_delta: Vector2 = target_pos - position
		if step_delta.length_squared() > 0.0001:
			_gesture_dirty = true
			position = target_pos
			note_drag_delta.emit(note_id, step_delta)
		accept_event()


## Handles bottom-right resize handle drag.
func _on_resize_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			grab_focus()
			move_to_front()
			_is_resizing = true
			_gesture_dirty = false
			_drag_start_mouse = get_global_mouse_position()
			_resize_start_size = size
			accept_event()
		elif _is_resizing:
			_finish_gesture()
			accept_event()
	elif event is InputEventMouseMotion and _is_resizing:
		var delta_world: Vector2 = (get_global_mouse_position() - _drag_start_mouse) / _get_zoom()
		var target_sz: Vector2 = Vector2(
			maxf(MIN_WIDTH, _resize_start_size.x + delta_world.x),
			maxf(MIN_HEIGHT, _resize_start_size.y + delta_world.y)
		)
		if target_sz.distance_squared_to(_resize_start_size) > 0.25:
			_gesture_dirty = true
		size = target_sz
		accept_event()


## Ends move/resize gesture and emits [signal note_changed] if geometry changed.
func _finish_gesture() -> void:
	_is_dragging = false
	_is_resizing = false
	if _gesture_dirty:
		_gesture_dirty = false
		note_changed.emit(chapter_id, note_id, to_data())


## Draws diagonal grip lines in the bottom-right resize handle.
func _on_draw_resize_grip() -> void:
	if _resize_handle == null:
		return
	var grip_col: Color = ThemeBuilderCls.TEXT_MUTED
	for offset: float in [4.0, 8.0, 12.0]:
		_resize_handle.draw_line(
			Vector2(HANDLE_SIZE - offset, HANDLE_SIZE - 2.0),
			Vector2(HANDLE_SIZE - 2.0, HANDLE_SIZE - offset),
			grip_col,
			1.5
		)


## Commits edited title on Enter.
func _on_title_submitted(new_text: String) -> void:
	var clean: String = new_text.strip_edges()
	if clean != title_text:
		title_text = clean
		note_changed.emit(chapter_id, note_id, to_data())


## Commits edited title on focus exit.
func _on_title_focus_exited() -> void:
	if _title_edit != null:
		_on_title_submitted(_title_edit.text)


## Commits edited body text on focus exit.
func _on_body_focus_exited() -> void:
	if _body_edit != null and _body_edit.text != body_text:
		body_text = _body_edit.text
		note_changed.emit(chapter_id, note_id, to_data())


## Emits [signal note_deleted] when the crimson delete button is pressed.
func _on_delete_pressed() -> void:
	note_deleted.emit(chapter_id, note_id)


## Returns the current canvas zoom scale (>= 0.05).
func _get_zoom() -> float:
	if zoom_getter.is_valid():
		var z_var: Variant = zoom_getter.call()
		if z_var is float or z_var is int:
			return maxf(0.05, float(z_var))
	return 1.0


## Returns a valid `#RRGGBB` hex string, falling back to [constant DEFAULT_COLOR_HEX].
func _sanitize_color_hex(raw: String) -> String:
	var clean: String = raw.strip_edges()
	if clean.is_empty() or not Color.html_is_valid(clean):
		return DEFAULT_COLOR_HEX
	if not clean.begins_with("#"):
		clean = "#" + clean
	return clean.to_upper()


## Looks up a localization key via Loc autoload with a local literal fallback.
static func _loc_t(key: String, fallback: String) -> String:
	var val: String = Loc.t(key)
	if val.is_empty() or val == key:
		return fallback
	return val
