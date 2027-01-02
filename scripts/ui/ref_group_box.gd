## UE4 Blueprint-style comment group box rendered behind [RefImageCard] nodes on [RefCanvas].
class_name RefGroupBox
extends PanelContainer

## Emitted incrementally while dragging the header bar so contained cards move in unison.
signal group_moved(group_id: String, world_delta: Vector2)

## Emitted when title, color, position, or size changes and should be persisted.
signal group_changed(group_id: String, data: Dictionary)

## Emitted when the user clicks the crimson delete button (deletes box only, keeping cards).
signal group_deleted(group_id: String)

## Emitted when the user clicks the group header to select it.
signal group_selected(group_id: String, shift_held: bool, ctrl_held: bool)

## Emitted on keyboard arrow nudge or Shift+arrow resize when geometry changes.
signal group_nudged(group_id: String, data: Dictionary)

## Emitted when the user clicks or focuses this group box.
signal group_focused(group_id: String)

## Emitted when the user requests the context menu via keyboard on this group box.
signal group_context_menu_requested(group_id: String, world_pos: Vector2)

## Preloaded theme builder for shared color tokens and flat StyleBoxes.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Preloaded image card helper for matching crimson delete button styling.
const RefImageCardCls = preload("res://scripts/ui/ref_image_card.gd")

## Minimum comment box width in world units.
const MIN_WIDTH: float = 160.0

## Minimum comment box height in world units.
const MIN_HEIGHT: float = 100.0

## Default comment box dimensions when saved data omits a valid size.
const DEFAULT_SIZE: Vector2 = Vector2(360.0, 260.0)

## Bottom-right square resize handle dimension in world units.
const HANDLE_SIZE: float = 16.0

## Default group accent hex color (`#4D8BFF`).
const DEFAULT_COLOR_HEX: String = "#4D8BFF"

## Six matte accent palette colors available in the group header swatch row.
const SWATCH_HEXES: Array[String] = [
	"#4D8BFF", "#34D399", "#F59E0B", "#EF4444", "#A78BFA", "#94A3B8"
]

## Alpha applied to the translucent group box body fill.
const BODY_ALPHA: float = 0.13

## Alpha applied to the group box header strip fill.
const HEADER_ALPHA: float = 0.40

## World-space distance moved per arrow key press.
const NUDGE_STEP: float = 16.0

## World-space size delta per Shift+arrow key press.
const RESIZE_STEP: float = 16.0

## Owning chapter ID for this group box.
var chapter_id: String = ""

## Unique group box ID inside the chapter's `ref_board.groups` array.
var group_id: String = ""

## Display title shown and edited inside the header [LineEdit].
var title_text: String = "Group"

## Hex color string defining the matte tint of the header and border.
var color_hex: String = DEFAULT_COLOR_HEX

## IDs of [RefImageCard] nodes explicitly grouped with this box.
var member_ids: Array[String] = []

## Callable returning the owning [RefCanvas] zoom float for drag math.
var zoom_getter: Callable = Callable()

## Selection highlight state rendering a 2px accent outline when true.
var is_selected: bool = false: set = set_selected

## True after child UI nodes have been built once.
var _ui_built: bool = false

## True while dragging the header strip to translate the group box.
var _is_dragging: bool = false

## True while dragging the bottom-right handle to resize the group box.
var _is_resizing: bool = false

## Global mouse position when the current drag or resize started.
var _drag_start_mouse: Vector2 = Vector2.ZERO

## World position snapshot when move drag started.
var _drag_start_pos: Vector2 = Vector2.ZERO

## World size snapshot when resize drag started.
var _resize_start_size: Vector2 = Vector2.ZERO

## True if position or size changed during the current mouse gesture.
var _gesture_dirty: bool = false

## Header strip panel hosting title input, swatches, and delete button.
var _header_panel: PanelContainer = null

## Editable group title input inside the header strip.
var _title_edit: LineEdit = null

## Container holding the 6 matte color swatch buttons.
var _swatch_row: HBoxContainer = null

## Swatch button list aligned to [constant SWATCH_HEXES].
var _swatch_buttons: Array[Button] = []

## Crimson delete button removing only the box frame.
var _del_btn: Button = null

## Transparent body wrapper passing clicks through to cards or canvas.
var _body_holder: Control = null

## Bottom-right 16x16 resize grip handle.
var _resize_handle: Control = null


## Configures z-order behind image cards and disables per-frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	z_index = -1


## Initializes group identity, geometry, color, member IDs, and builds child UI controls.
func setup(
	ch_id: String,
	data: Dictionary,
	origin: Vector2 = Vector2.ZERO,
	zoom_fn: Callable = Callable()
) -> void:
	chapter_id = ch_id
	group_id = str(data.get("id", "")).strip_edges()
	var raw_title: String = str(data.get("title", "")).strip_edges()
	title_text = raw_title if not raw_title.is_empty() else Loc.t("ref_group_default_title")
	color_hex = _sanitize_color_hex(str(data.get("color", DEFAULT_COLOR_HEX)))
	zoom_getter = zoom_fn
	member_ids = _parse_member_ids(data.get("member_ids"))
	z_index = -1
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_ALL
	if not focus_entered.is_connected(_on_focus_changed):
		focus_entered.connect(_on_focus_changed)
	if not focus_exited.is_connected(_on_focus_changed):
		focus_exited.connect(_on_focus_changed)
	_build_ui()
	var rel_pos: Vector2 = _parse_vec2(data.get("pos"), Vector2.ZERO)
	var box_sz: Vector2 = _parse_vec2(data.get("size"), DEFAULT_SIZE)
	position = origin + rel_pos
	size = Vector2(maxf(MIN_WIDTH, box_sz.x), maxf(MIN_HEIGHT, box_sz.y))
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)
	_sync_ui_values()
	_apply_styles()


## Serializes current group state into a chapter-relative persistence dictionary.
func to_data(origin: Vector2 = Vector2.ZERO) -> Dictionary:
	var rel_pos: Vector2 = position - origin
	var members_copy: Array = []
	for mid: String in member_ids:
		members_copy.append(mid)
	return {
		"id": group_id,
		"title": title_text,
		"pos": [rel_pos.x, rel_pos.y],
		"size": [size.x, size.y],
		"color": color_hex,
		"member_ids": members_copy
	}


## Updates selection highlight state and refreshes panel border styling.
func set_selected(selected: bool) -> void:
	if is_selected == selected:
		return
	is_selected = selected
	_apply_styles()


## Updates the matte group color and optionally emits [signal group_changed].
func set_group_color(hex: String, emit_change: bool = false) -> void:
	var clean_hex: String = _sanitize_color_hex(hex)
	if color_hex == clean_hex and not emit_change:
		return
	color_hex = clean_hex
	_apply_styles()
	if emit_change:
		group_changed.emit(group_id, to_data())


## Updates the group title text and optionally emits [signal group_changed].
func set_group_title(new_title: String, emit_change: bool = false) -> void:
	var clean_title: String = new_title.strip_edges()
	if clean_title.is_empty():
		clean_title = Loc.t("ref_group_default_title")
	if _title_edit != null and _title_edit.text != clean_title:
		_title_edit.text = clean_title
	if title_text == clean_title:
		return
	title_text = clean_title
	if emit_change:
		group_changed.emit(group_id, to_data())


## Translates the box by `world_delta` and emits [signal group_moved].
func move_by_delta(world_delta: Vector2) -> void:
	if world_delta.length_squared() <= 0.0001:
		return
	position += world_delta
	group_moved.emit(group_id, world_delta)


## Returns the group box bounds in canvas world space.
func get_world_rect() -> Rect2:
	return Rect2(position, size)


## Returns the editable header [LineEdit] control.
func get_title_edit() -> LineEdit:
	return _title_edit


## Returns the 6 color swatch buttons in palette order.
func get_swatch_buttons() -> Array[Button]:
	return _swatch_buttons


## Returns the crimson delete button control.
func get_delete_button() -> Button:
	return _del_btn


## Returns the bottom-right resize grip control.
func get_resize_handle() -> Control:
	return _resize_handle


## Updates localized placeholder and tooltips when the app language changes.
func refresh_locale() -> void:
	if not _ui_built:
		return
	if _title_edit != null:
		_title_edit.placeholder_text = Loc.t("ref_group_title_ph")
	if _del_btn != null:
		_del_btn.tooltip_text = Loc.t("ref_group_delete_tip")
	for btn: Button in _swatch_buttons:
		btn.tooltip_text = Loc.t("ref_group_color_tip")


## Constructs the header bar, swatch buttons, delete button, body, and resize handle once.
func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 0)
	add_child(root_vbox)
	_build_header(root_vbox)
	_build_body(root_vbox)


## Builds the draggable comment header with title input, 6 color swatches, and delete button.
func _build_header(parent_vbox: VBoxContainer) -> void:
	_header_panel = PanelContainer.new()
	_header_panel.custom_minimum_size = Vector2(0.0, 32.0)
	_header_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_header_panel.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_header_panel.gui_input.connect(_on_header_gui_input)
	parent_vbox.add_child(_header_panel)

	var header_clip: Control = Control.new()
	header_clip.clip_contents = true
	header_clip.custom_minimum_size = Vector2(0.0, 26.0)
	header_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	header_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	_header_panel.add_child(header_clip)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override(&"separation", 6)
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	header_clip.add_child(hbox)

	var grip_lbl: Label = Label.new()
	grip_lbl.text = "⋮⋮"
	grip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grip_lbl.add_theme_font_size_override(&"font_size", 12)
	grip_lbl.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0, 0.72))
	hbox.add_child(grip_lbl)

	_title_edit = LineEdit.new()
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.placeholder_text = Loc.t("ref_group_title_ph")
	_title_edit.add_theme_font_size_override(&"font_size", 13)
	_title_edit.add_theme_color_override(&"font_color", ThemeBuilderCls.TEXT_PRIMARY)
	var title_bg: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 3, 4, 2
	)
	var title_focus: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		Color(0.055, 0.063, 0.078, 0.65), ThemeBuilderCls.ACCENT, 3, 4, 2
	)
	_title_edit.add_theme_stylebox_override(&"normal", title_bg)
	_title_edit.add_theme_stylebox_override(&"focus", title_focus)
	_title_edit.text_submitted.connect(_on_title_submitted)
	_title_edit.focus_exited.connect(_on_title_focus_exited)
	hbox.add_child(_title_edit)

	_swatch_row = HBoxContainer.new()
	_swatch_row.add_theme_constant_override(&"separation", 3)
	_swatch_row.mouse_filter = Control.MOUSE_FILTER_PASS
	hbox.add_child(_swatch_row)

	_swatch_buttons.clear()
	for hex: String in SWATCH_HEXES:
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(14.0, 14.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.tooltip_text = Loc.t("ref_group_color_tip")
		btn.focus_mode = Control.FOCUS_ALL
		btn.pressed.connect(_on_swatch_pressed.bind(hex))
		_swatch_row.add_child(btn)
		_swatch_buttons.append(btn)

	_del_btn = Button.new()
	_del_btn.text = "✕"
	_del_btn.custom_minimum_size = Vector2(24.0, 22.0)
	_del_btn.tooltip_text = Loc.t("ref_group_delete_tip")
	RefImageCardCls.apply_delete_style(_del_btn)
	_del_btn.pressed.connect(_on_delete_pressed)
	hbox.add_child(_del_btn)


## Builds the pass-through body area and bottom-right resize handle.
func _build_body(parent_vbox: VBoxContainer) -> void:
	_body_holder = Control.new()
	_body_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent_vbox.add_child(_body_holder)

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
	_body_holder.add_child(_resize_handle)


## Copies current `title_text` into the header [LineEdit].
func _sync_ui_values() -> void:
	if _title_edit != null:
		_title_edit.text = title_text


## Applies translucent matte box/header StyleBoxes and updates swatch button borders.
func _apply_styles() -> void:
	if not _ui_built:
		return
	var base_col: Color = Color.from_string(
		color_hex, Color.from_string(DEFAULT_COLOR_HEX, Color.WHITE)
	)
	var fill_col: Color = Color(base_col.r, base_col.g, base_col.b, BODY_ALPHA)
	var highlighted: bool = is_selected or has_focus()
	var border_col: Color = ThemeBuilderCls.ACCENT if highlighted else Color(
		base_col.r, base_col.g, base_col.b, 0.78
	)
	var panel_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(fill_col, border_col, 6, 0, 0)
	if highlighted:
		panel_box.border_width_left = 2
		panel_box.border_width_top = 2
		panel_box.border_width_right = 2
		panel_box.border_width_bottom = 2
	add_theme_stylebox_override(&"panel", panel_box)

	if _header_panel != null:
		var hdr_col: Color = Color(base_col.r, base_col.g, base_col.b, HEADER_ALPHA)
		var hdr_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(hdr_col, border_col, 5, 8, 4)
		hdr_box.corner_radius_bottom_left = 0
		hdr_box.corner_radius_bottom_right = 0
		hdr_box.border_width_left = 0
		hdr_box.border_width_right = 0
		hdr_box.border_width_top = 0
		hdr_box.border_width_bottom = 1
		_header_panel.add_theme_stylebox_override(&"panel", hdr_box)

	for i: int in range(mini(_swatch_buttons.size(), SWATCH_HEXES.size())):
		var hex: String = SWATCH_HEXES[i]
		var sw_col: Color = Color.from_string(hex, base_col)
		var active: bool = (hex.to_upper() == color_hex.to_upper())
		var sw_border: Color = Color.WHITE if active else Color(0.05, 0.06, 0.08, 0.7)
		var sw_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(sw_col, sw_border, 7, 0, 0)
		var btn: Button = _swatch_buttons[i]
		btn.add_theme_stylebox_override(&"normal", sw_box)
		btn.add_theme_stylebox_override(&"hover", sw_box)
		btn.add_theme_stylebox_override(&"pressed", sw_box)
		btn.add_theme_stylebox_override(&"focus", ThemeBuilderCls.make_focus_box(7, 1.0))
	if _resize_handle != null:
		_resize_handle.queue_redraw()


## Returns the current canvas zoom scale (>= 0.05) used to divide global mouse deltas.
func _get_zoom() -> float:
	if zoom_getter.is_valid():
		var z_var: Variant = zoom_getter.call()
		if z_var is float or z_var is int:
			return maxf(0.05, float(z_var))
	return 1.0


## Validates and normalizes a hex color string against supported formatting.
func _sanitize_color_hex(raw_hex: String) -> String:
	var trimmed: String = raw_hex.strip_edges()
	if not trimmed.is_empty() and Color.html_is_valid(trimmed):
		return trimmed if trimmed.begins_with("#") else "#" + trimmed
	return DEFAULT_COLOR_HEX


## Parses a 2-element JSON array into a [Vector2], falling back to `fallback`.
func _parse_vec2(val: Variant, fallback: Vector2) -> Vector2:
	if val is Array:
		var arr: Array = val
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
	return fallback


## Extracts non-empty deduplicated string IDs from a serialized `member_ids` array.
func _parse_member_ids(val: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (val is Array):
		return out
	var seen: Dictionary = {}
	var arr: Array = val
	for item_var: Variant in arr:
		var mid: String = str(item_var).strip_edges()
		if not mid.is_empty() and not seen.has(mid):
			seen[mid] = true
			out.append(mid)
	return out


## Handles keyboard selection, menu, nudging, Shift+arrow resizing, Enter, and Delete.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not has_focus():
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if key_ev.keycode == KEY_SPACE:
		if not key_ev.echo:
			group_selected.emit(group_id, key_ev.shift_pressed, not key_ev.shift_pressed)
			group_focused.emit(group_id)
		accept_event()
		return
	if key_ev.keycode == KEY_MENU or (key_ev.keycode == KEY_F10 and key_ev.shift_pressed):
		if not key_ev.echo:
			group_context_menu_requested.emit(group_id, position + size * 0.5)
		accept_event()
		return
	var dir: Vector2 = _arrow_direction(key_ev.keycode)
	if dir != Vector2.ZERO:
		if key_ev.shift_pressed:
			var new_w: float = maxf(MIN_WIDTH, size.x + dir.x * RESIZE_STEP)
			var new_h: float = maxf(MIN_HEIGHT, size.y + dir.y * RESIZE_STEP)
			size = Vector2(new_w, new_h)
		else:
			move_by_delta(dir * NUDGE_STEP)
		group_nudged.emit(group_id, to_data())
		accept_event()
		return
	if key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		if not key_ev.echo and _title_edit != null:
			_title_edit.grab_focus()
			_title_edit.select_all()
		accept_event()
	elif key_ev.keycode == KEY_DELETE or key_ev.keycode == KEY_BACKSPACE:
		if not key_ev.echo:
			_on_delete_pressed()
		accept_event()


## Returns unit arrow direction for arrow keycodes, or [constant Vector2.ZERO].
func _arrow_direction(keycode: Key) -> Vector2:
	match keycode:
		KEY_LEFT:
			return Vector2.LEFT
		KEY_RIGHT:
			return Vector2.RIGHT
		KEY_UP:
			return Vector2.UP
		KEY_DOWN:
			return Vector2.DOWN
	return Vector2.ZERO


## Refreshes border styling and notifies board when keyboard focus changes.
func _on_focus_changed() -> void:
	_apply_styles()
	if has_focus():
		group_focused.emit(group_id)


## Handles left-mouse header dragging and selection clicks.
func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if Input.is_key_pressed(KEY_SPACE):
				return
			group_selected.emit(group_id, mb.shift_pressed, mb.ctrl_pressed or mb.meta_pressed)
			grab_focus()
			group_focused.emit(group_id)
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
			move_by_delta(step_delta)
		accept_event()


## Handles bottom-right corner resize handle dragging.
func _on_resize_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if Input.is_key_pressed(KEY_SPACE):
				return
			group_selected.emit(group_id, mb.shift_pressed, mb.ctrl_pressed or mb.meta_pressed)
			grab_focus()
			group_focused.emit(group_id)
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


## Ends move/resize gesture and emits [signal group_changed] if geometry changed.
func _finish_gesture() -> void:
	_is_dragging = false
	_is_resizing = false
	if _gesture_dirty:
		_gesture_dirty = false
		group_changed.emit(group_id, to_data())


## Draws diagonal grip lines in the bottom-right resize handle.
func _on_draw_resize_grip() -> void:
	if _resize_handle == null:
		return
	var grip_col: Color = Color.from_string(color_hex, ThemeBuilderCls.TEXT_MUTED)
	grip_col.a = 0.8
	for offset: float in [4.0, 8.0, 12.0]:
		_resize_handle.draw_line(
			Vector2(HANDLE_SIZE - offset, HANDLE_SIZE - 2.0),
			Vector2(HANDLE_SIZE - 2.0, HANDLE_SIZE - offset),
			grip_col,
			1.5
		)


## Commits edited title text on Enter and returns keyboard focus to this group box.
func _on_title_submitted(new_text: String) -> void:
	set_group_title(new_text, true)
	if is_inside_tree():
		grab_focus()


## Commits edited title text when focus leaves the header [LineEdit].
func _on_title_focus_exited() -> void:
	if _title_edit != null:
		set_group_title(_title_edit.text, true)


## Applies the clicked matte palette color and emits [signal group_changed].
func _on_swatch_pressed(hex: String) -> void:
	set_group_color(hex, true)


## Requests deletion of this comment box only (cards remain untouched).
func _on_delete_pressed() -> void:
	group_deleted.emit(group_id)
