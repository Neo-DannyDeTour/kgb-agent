## Draggable, resizable reference image card rendered inside [RefCanvas].
class_name RefImageCard
extends PanelContainer

## Emitted once on mouse release when the card position or size changes.
signal card_changed(chapter_id: String, card_id: String, pos: Vector2, sz: Vector2)

## Emitted when the user clicks the red delete button on this card.
signal card_deleted(chapter_id: String, card_id: String)

## Emitted when the user clicks or focuses this card.
signal card_focused(card_id: String)

## Theme helper preload for crisp flat dark StyleBoxes.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Minimum card width in canvas units.
const MIN_WIDTH: float = 120.0

## Minimum card height in canvas units.
const MIN_HEIGHT: float = 96.0

## Default width assigned to newly added images without explicit saved size.
const DEFAULT_WIDTH: float = 300.0

## Maximum auto-derived height for newly added tall images.
const DEFAULT_MAX_HEIGHT: float = 360.0

## Fallback card size when an image file is missing or unreadable.
const MISSING_SIZE: Vector2 = Vector2(260.0, 170.0)

## Bottom-right square resize handle dimension in canvas units.
const HANDLE_SIZE: float = 16.0

## Normal crimson background (`#B91C1C`) for destructive delete buttons.
const DELETE_BG: Color = Color(0.725490, 0.109804, 0.109804, 1.0)

## Hover crimson background (`#EF4444`) for destructive delete buttons.
const DELETE_HOVER: Color = Color(0.937255, 0.266667, 0.266667, 1.0)

## Pressed crimson background (`#991B1B`) for destructive delete buttons.
const DELETE_PRESSED: Color = Color(0.600000, 0.105882, 0.105882, 1.0)

## Crimson border tint for destructive delete buttons.
const DELETE_BORDER: Color = Color(0.862745, 0.149020, 0.149020, 1.0)

## Bright crimson border tint on hover for destructive delete buttons.
const DELETE_BORDER_HOVER: Color = Color(0.988235, 0.647059, 0.647059, 1.0)

## Maximum number of proxy textures retained in `_tex_cache`.
const MAX_CACHE_ENTRIES: int = 128

## Maximum proxy texture edge length in pixels for smooth GPU panning/zooming.
const MAX_PROXY_DIM: int = 1024

## World-space distance moved per arrow key press.
const NUDGE_STEP: float = 16.0

## World-space size delta per Shift+arrow key press.
const RESIZE_STEP: float = 16.0

## Path-keyed cache mapping absolute path to `{"tex": ImageTexture, "aspect": float, "mtime": int}`.
static var _tex_cache: Dictionary = {}

## Card owning chapter ID.
var chapter_id: String = ""

## Unique card ID inside the chapter's `ref_board.images` array.
var card_id: String = ""

## Saved image path (`user://`, `res://`, or absolute OS path).
var image_path: String = ""

## Callable returning the owning [RefCanvas] zoom float for drag math.
var zoom_getter: Callable = Callable()

## Short chapter tag text shown in All-Chapters Mega-Board mode.
var _chapter_tag: String = ""

## Whether the optional chapter tag pill should be displayed.
var _show_chapter_tag: bool = false

## Display label shown in the compact header bar.
var _label_text: String = ""

## Image width / height ratio used when resizing without Shift.
var _aspect_ratio: float = 1.5

## True after child UI nodes have been built once.
var _ui_built: bool = false

## True while dragging the card body to move it.
var _is_dragging: bool = false

## True while dragging the bottom-right handle to resize the card.
var _is_resizing: bool = false

## Global mouse position when drag or resize started.
var _drag_start_mouse: Vector2 = Vector2.ZERO

## Card position in world space when move drag started.
var _drag_start_pos: Vector2 = Vector2.ZERO

## Card size in world space when resize drag started.
var _resize_start_size: Vector2 = Vector2.ZERO

## Tracks whether the card actually moved or resized during the current gesture.
var _gesture_dirty: bool = false

## Compact top header row container.
var _header_bar: HBoxContainer = null

## Optional chapter badge pill visible in Mega-Board mode.
var _tag_pill: Label = null

## Compact filename / label readout in the header.
var _title_lbl: Label = null

## External viewer (`↗`) button.
var _open_btn: Button = null

## Crimson delete (`✕`) button.
var _del_btn: Button = null

## Body wrapper hosting image texture, missing fallback, and resize handle.
var _body_holder: Control = null

## Texture display node for loaded reference images.
var _texture_rect: TextureRect = null

## Centered fallback label shown when the image file is missing or corrupt.
var _missing_lbl: Label = null

## Bottom-right 16x16 resize grip handle.
var _resize_handle: Control = null


## Disables per-frame processing and ensures internal UI hierarchy exists.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_build_ui()


## Applies bold crimson `#B91C1C` / `#EF4444` styling to a `✕` delete button.
static func apply_delete_style(btn: Button) -> void:
	var n_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(DELETE_BG, DELETE_BORDER, 3, 6, 1)
	var h_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		DELETE_HOVER, DELETE_BORDER_HOVER, 3, 6, 1
	)
	var p_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		DELETE_PRESSED, DELETE_BORDER, 3, 6, 1
	)
	btn.add_theme_stylebox_override(&"normal", n_box)
	btn.add_theme_stylebox_override(&"hover", h_box)
	btn.add_theme_stylebox_override(&"pressed", p_box)
	btn.add_theme_color_override(&"font_color", Color.WHITE)
	btn.add_theme_color_override(&"font_hover_color", Color.WHITE)
	btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	btn.add_theme_color_override(&"font_focus_color", Color.WHITE)
	btn.add_theme_font_size_override(&"font_size", 12)


## Configures card identity, image loading, layout geometry, and optional chapter pill.
func setup(
	ch_id: String,
	id_val: String,
	img_path: String,
	label_text: String,
	pos: Vector2,
	sz: Vector2,
	zoom_fn: Callable,
	ch_tag: String = "",
	show_tag: bool = false
) -> void:
	chapter_id = ch_id
	card_id = id_val
	image_path = img_path
	_label_text = label_text.strip_edges()
	zoom_getter = zoom_fn
	_chapter_tag = ch_tag.strip_edges()
	_show_chapter_tag = show_tag
	_build_ui()
	_update_header_texts()
	var loaded_size: Vector2 = _load_image_texture()
	var target_size: Vector2 = sz if (sz.x > 0.0 and sz.y > 0.0) else loaded_size
	if target_size.x <= 0.0 or target_size.y <= 0.0:
		target_size = MISSING_SIZE
	target_size = Vector2(maxf(MIN_WIDTH, target_size.x), maxf(MIN_HEIGHT, target_size.y))
	position = pos
	size = target_size
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)


## Updates localized tooltip and missing-file text when the app language changes.
func refresh_locale() -> void:
	if not _ui_built:
		return
	if _open_btn != null:
		_open_btn.tooltip_text = Loc.t("ref_open_external_tip")
	if _missing_lbl != null:
		_missing_lbl.text = "%s\n%s" % [Loc.t("ref_missing_file"), image_path.get_file()]


## Builds the compact card layout once and connects internal interaction signals.
func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)
	_update_panel_style()
	focus_entered.connect(_on_focus_changed)
	focus_exited.connect(_on_focus_changed)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 4)
	add_child(root_vbox)

	_build_header(root_vbox)
	_build_body(root_vbox)


## Creates the compact header row with optional chapter pill, label, open, and red delete.
func _build_header(parent_vbox: VBoxContainer) -> void:
	_header_bar = HBoxContainer.new()
	_header_bar.custom_minimum_size = Vector2(0.0, 24.0)
	_header_bar.add_theme_constant_override(&"separation", 4)
	_header_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_header_bar.gui_input.connect(_on_body_gui_input)
	parent_vbox.add_child(_header_bar)

	_tag_pill = Label.new()
	var pill_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		Color(0.18, 0.28, 0.48, 0.9), ThemeBuilderCls.ACCENT, 3, 5, 1
	)
	_tag_pill.add_theme_stylebox_override(&"normal", pill_box)
	_tag_pill.add_theme_font_size_override(&"font_size", 10)
	_tag_pill.add_theme_color_override(&"font_color", Color.WHITE)
	_tag_pill.visible = false
	_header_bar.add_child(_tag_pill)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override(&"font_size", 12)
	_title_lbl.add_theme_color_override(&"font_color", ThemeBuilderCls.TEXT_PRIMARY)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_bar.add_child(_title_lbl)

	_open_btn = Button.new()
	_open_btn.text = "↗"
	_open_btn.custom_minimum_size = Vector2(24.0, 22.0)
	_open_btn.tooltip_text = Loc.t("ref_open_external_tip")
	_open_btn.add_theme_font_size_override(&"font_size", 12)
	var open_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		ThemeBuilderCls.BG_ELEVATED, ThemeBuilderCls.BORDER, 3, 4, 1
	)
	_open_btn.add_theme_stylebox_override(&"normal", open_box)
	_open_btn.pressed.connect(_on_open_external_pressed)
	_header_bar.add_child(_open_btn)

	_del_btn = Button.new()
	_del_btn.text = "✕"
	_del_btn.custom_minimum_size = Vector2(24.0, 22.0)
	_del_btn.tooltip_text = "Delete"
	apply_delete_style(_del_btn)
	_del_btn.pressed.connect(_on_delete_pressed)
	_header_bar.add_child(_del_btn)


## Creates the body container holding image texture, missing label, and resize handle.
func _build_body(parent_vbox: VBoxContainer) -> void:
	_body_holder = Control.new()
	_body_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_holder.clip_contents = true
	_body_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	_body_holder.gui_input.connect(_on_body_gui_input)
	parent_vbox.add_child(_body_holder)

	_texture_rect = TextureRect.new()
	_texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_holder.add_child(_texture_rect)

	_missing_lbl = Label.new()
	_missing_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_missing_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_missing_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_missing_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_missing_lbl.add_theme_color_override(&"font_color", ThemeBuilderCls.TEXT_MUTED)
	_missing_lbl.add_theme_font_size_override(&"font_size", 12)
	_missing_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_missing_lbl.visible = false
	_body_holder.add_child(_missing_lbl)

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


## Updates header label text and optional chapter tag pill visibility.
func _update_header_texts() -> void:
	if _tag_pill != null:
		_tag_pill.text = _chapter_tag
		_tag_pill.visible = _show_chapter_tag and not _chapter_tag.is_empty()
	if _title_lbl != null:
		var display: String = _label_text if not _label_text.is_empty() else image_path.get_file()
		_title_lbl.text = display
		_title_lbl.tooltip_text = image_path


## Loads cached mipmapped proxy texture for `image_path` and returns default card size.
func _load_image_texture() -> Vector2:
	var abs_path: String = _resolve_abs_path()
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		_show_missing_state()
		return MISSING_SIZE
	var mtime: int = int(FileAccess.get_modified_time(abs_path))
	var tex: ImageTexture = _get_cached_texture(abs_path, mtime)
	if tex == null:
		var img: Image = Image.load_from_file(abs_path)
		if img == null or img.is_empty():
			_show_missing_state()
			return MISSING_SIZE
		var orig_w: int = img.get_width()
		var orig_h: int = img.get_height()
		var img_w: float = maxf(1.0, float(orig_w))
		var img_h: float = maxf(1.0, float(orig_h))
		_aspect_ratio = img_w / img_h
		var max_dim: int = maxi(orig_w, orig_h)
		if max_dim > MAX_PROXY_DIM:
			var scale_f: float = float(MAX_PROXY_DIM) / float(max_dim)
			var tw: int = maxi(1, roundi(img_w * scale_f))
			var th: int = maxi(1, roundi(img_h * scale_f))
			img.resize(tw, th, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
		_store_cached_texture(abs_path, tex, _aspect_ratio, mtime)
	_texture_rect.texture = tex
	_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_texture_rect.visible = true
	_missing_lbl.visible = false
	var body_h: float = DEFAULT_WIDTH / _aspect_ratio
	var body_w: float = DEFAULT_WIDTH
	if body_h > DEFAULT_MAX_HEIGHT:
		body_h = DEFAULT_MAX_HEIGHT
		body_w = body_h * _aspect_ratio
	return Vector2(maxf(MIN_WIDTH, body_w + 10.0), maxf(MIN_HEIGHT, body_h + 38.0))


## Returns cached [ImageTexture] and restores `_aspect_ratio` if path and mtime match.
func _get_cached_texture(abs_path: String, mtime: int) -> ImageTexture:
	var cached_var: Variant = _tex_cache.get(abs_path)
	if not (cached_var is Dictionary):
		return null
	var entry: Dictionary = cached_var
	if int(entry.get("mtime", -1)) != mtime:
		return null
	var tex_var: Variant = entry.get("tex")
	if not (tex_var is ImageTexture):
		return null
	var tex: ImageTexture = tex_var
	_aspect_ratio = maxf(0.05, float(entry.get("aspect", 1.5)))
	return tex


## Inserts a proxy texture into `_tex_cache`, evicting the oldest entry past `MAX_CACHE_ENTRIES`.
func _store_cached_texture(abs_path: String, tex: ImageTexture, aspect: float, mtime: int) -> void:
	if _tex_cache.has(abs_path):
		_tex_cache.erase(abs_path)
	_tex_cache[abs_path] = {
		"tex": tex,
		"aspect": aspect,
		"mtime": mtime
	}
	while _tex_cache.size() > MAX_CACHE_ENTRIES:
		var keys: Array = _tex_cache.keys()
		_tex_cache.erase(keys[0])


## Switches card display to the clean `"Missing file"` fallback label.
func _show_missing_state() -> void:
	_texture_rect.texture = null
	_texture_rect.visible = false
	_missing_lbl.visible = true
	_missing_lbl.text = "%s\n%s" % [Loc.t("ref_missing_file"), image_path.get_file()]
	_aspect_ratio = 1.5


## Resolves `user://` / `res://` image paths to an absolute OS filesystem path.
func _resolve_abs_path() -> String:
	var trimmed: String = image_path.strip_edges()
	if trimmed.is_empty():
		return ""
	return ProjectSettings.globalize_path(trimmed)


## Returns the current canvas zoom scale (>= 0.05) used to divide global mouse deltas.
func _get_zoom() -> float:
	if zoom_getter.is_valid():
		var z_var: Variant = zoom_getter.call()
		if z_var is float or z_var is int:
			return maxf(0.05, float(z_var))
	return 1.0


## Handles keyboard nudging, Shift+arrow resizing, Enter to open, and Delete to remove.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not has_focus():
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	var dir: Vector2 = _arrow_direction(key_ev.keycode)
	if dir != Vector2.ZERO:
		if key_ev.shift_pressed:
			var new_w: float = maxf(MIN_WIDTH, size.x + dir.x * RESIZE_STEP)
			var new_h: float = maxf(MIN_HEIGHT, size.y + dir.y * RESIZE_STEP)
			size = Vector2(new_w, new_h)
		else:
			position += dir * NUDGE_STEP
		card_changed.emit(chapter_id, card_id, position, size)
		accept_event()
		return
	if key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		_on_open_external_pressed()
		accept_event()
	elif key_ev.keycode == KEY_DELETE or key_ev.keycode == KEY_BACKSPACE:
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


## Updates panel border styling to highlight keyboard focus.
func _update_panel_style() -> void:
	var focused: bool = has_focus()
	var border_col: Color = ThemeBuilderCls.ACCENT if focused else ThemeBuilderCls.BORDER
	var card_box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		ThemeBuilderCls.BG_PANEL, border_col, 5, 4, 4
	)
	if focused:
		card_box.border_width_left = 2
		card_box.border_width_top = 2
		card_box.border_width_right = 2
		card_box.border_width_bottom = 2
	add_theme_stylebox_override(&"panel", card_box)


## Brings card to front and refreshes border when keyboard focus changes.
func _on_focus_changed() -> void:
	_update_panel_style()
	if has_focus():
		move_to_front()
		card_focused.emit(card_id)


## Handles drag-to-move and double-click-to-open interactions on body/header.
func _on_body_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if Input.is_key_pressed(KEY_SPACE):
				return
			grab_focus()
			move_to_front()
			card_focused.emit(card_id)
			if mb.double_click:
				_on_open_external_pressed()
				accept_event()
				return
			_is_dragging = true
			_gesture_dirty = false
			_drag_start_mouse = get_global_mouse_position()
			_drag_start_pos = position
			accept_event()
		elif _is_dragging:
			_finish_gesture()
			accept_event()
	elif event is InputEventMouseMotion and _is_dragging:
		var delta_world: Vector2 = (get_global_mouse_position() - _drag_start_mouse) / _get_zoom()
		if delta_world.length_squared() > 0.25:
			_gesture_dirty = true
		position = _drag_start_pos + delta_world
		accept_event()


## Handles bottom-right resize handle drag (aspect locked unless Shift is held).
func _on_resize_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if Input.is_key_pressed(KEY_SPACE):
				return
			grab_focus()
			move_to_front()
			card_focused.emit(card_id)
			_is_resizing = true
			_gesture_dirty = false
			_drag_start_mouse = get_global_mouse_position()
			_resize_start_size = size
			accept_event()
		elif _is_resizing:
			_finish_gesture()
			accept_event()
	elif event is InputEventMouseMotion and _is_resizing:
		var mm: InputEventMouseMotion = event
		var delta_world: Vector2 = (get_global_mouse_position() - _drag_start_mouse) / _get_zoom()
		var new_w: float = maxf(MIN_WIDTH, _resize_start_size.x + delta_world.x)
		var new_h: float = maxf(MIN_HEIGHT, _resize_start_size.y + delta_world.y)
		if not mm.shift_pressed and not Input.is_key_pressed(KEY_SHIFT):
			var body_w: float = maxf(64.0, new_w - 10.0)
			new_h = maxf(MIN_HEIGHT, (body_w / maxf(0.05, _aspect_ratio)) + 38.0)
		var target_sz: Vector2 = Vector2(new_w, new_h)
		if target_sz.distance_squared_to(_resize_start_size) > 0.25:
			_gesture_dirty = true
		size = target_sz
		accept_event()


## Ends move/resize gesture and emits [signal card_changed] once if geometry changed.
func _finish_gesture() -> void:
	_is_dragging = false
	_is_resizing = false
	if _gesture_dirty:
		_gesture_dirty = false
		card_changed.emit(chapter_id, card_id, position, size)


## Draws diagonal grip lines in the bottom-right 16x16 resize handle.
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


## Opens the image file in the operating system's default viewer.
func _on_open_external_pressed() -> void:
	var abs_path: String = _resolve_abs_path()
	if not abs_path.is_empty() and FileAccess.file_exists(abs_path):
		OS.shell_open(abs_path)


## Requests deletion of this reference card.
func _on_delete_pressed() -> void:
	card_deleted.emit(chapter_id, card_id)
