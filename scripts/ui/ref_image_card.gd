## Draggable, resizable reference image card rendered inside [RefCanvas].
class_name RefImageCard
extends PanelContainer

## Emitted once on mouse release when the card position or size changes.
signal card_changed(chapter_id: String, card_id: String, pos: Vector2, sz: Vector2)

## Emitted on keyboard arrow nudge or Shift+arrow resize when geometry changes.
signal card_nudged(chapter_id: String, card_id: String, pos: Vector2, sz: Vector2)

## Emitted when the user clicks the red delete button on this card.
signal card_deleted(chapter_id: String, card_id: String)

## Emitted when the user clicks or focuses this card.
signal card_focused(card_id: String)

## Emitted on left-mouse press with Shift/Ctrl modifier state for multi-selection.
signal card_clicked(card_id: String, shift_held: bool, ctrl_held: bool)

## Emitted incrementally while dragging this card so selected siblings move together.
signal card_drag_delta(card_id: String, world_delta: Vector2)

## Emitted when the user requests the context menu via keyboard on this card.
signal card_context_menu_requested(card_id: String, world_pos: Vector2)

## Theme helper preload for crisp flat dark StyleBoxes.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Centralized URL and local media launcher preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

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

## Hover crimson background (`#DC2626`) for destructive delete buttons.
const DELETE_HOVER: Color = Color(0.862745, 0.149020, 0.149020, 1.0)

## Pressed crimson background (`#991B1B`) for destructive delete buttons.
const DELETE_PRESSED: Color = Color(0.600000, 0.105882, 0.105882, 1.0)

## Crimson border tint for destructive delete buttons.
const DELETE_BORDER: Color = Color(0.862745, 0.149020, 0.149020, 1.0)

## Bright crimson border tint on hover for destructive delete buttons.
const DELETE_BORDER_HOVER: Color = Color(0.988235, 0.647059, 0.647059, 1.0)

## Maximum number of proxy textures retained in `_tex_cache`.
const MAX_CACHE_ENTRIES: int = 256

## Maximum proxy texture edge length in pixels for smooth GPU panning/zooming.
const MAX_PROXY_DIM: int = 1024

## World-space distance moved per arrow key press.
const NUDGE_STEP: float = 16.0

## World-space size delta per Shift+arrow key press.
const RESIZE_STEP: float = 16.0

## LRU cache mapping absolute path to `{"tex": ImageTexture, "aspect": float, "mtime": int}`.
static var _tex_cache: Dictionary = {}

## Shared immutable StyleBoxes preventing redundant per-card allocations and theme churn.
static var _style_card: StyleBoxFlat = null
static var _style_card_selected: StyleBoxFlat = null
static var _style_pill: StyleBoxFlat = null
static var _style_open: StyleBoxFlat = null
static var _style_del_normal: StyleBoxFlat = null
static var _style_del_hover: StyleBoxFlat = null
static var _style_del_pressed: StyleBoxFlat = null
static var _style_del_focus: StyleBoxFlat = null
static var _icon_open: ImageTexture = null
static var _icon_delete: ImageTexture = null

## Card owning chapter ID.
var chapter_id: String = ""

## Unique card ID inside the chapter's `ref_board.images` array.
var card_id: String = ""

## Saved image path (`user://`, `res://`, or absolute OS path).
var image_path: String = ""

## Callable returning the owning [RefCanvas] zoom float for drag math.
var zoom_getter: Callable = Callable()

## Selection state highlighting the card with a 2px [constant ThemeBuilder.ACCENT] border.
var is_selected: bool = false: set = set_selected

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

## True when `setup()` received explicit saved width and height (> 0).
var _has_explicit_size: bool = false

## True when the card had a cache miss and requires background image decoding.
var _needs_async_load: bool = false

## Cached file modification time from `_tex_cache` for background stat refresh.
var _cached_mtime: int = -1

## True when the card is currently showing the missing-file fallback message.
var _is_missing_state: bool = false

## Cached SafeLauncher-validated absolute OS path from the latest card setup or path update.
var _validated_abs_path: String = ""

## Cached texture waiting to be bound when lazy UI hydration builds `_texture_rect`.
var _pending_tex: ImageTexture = null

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


## Disables per-frame processing without forcing eager heavy child construction.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)


## Lazily initializes shared immutable StyleBoxes once for all reference cards.
static func _ensure_shared_styles() -> void:
	if _style_card != null:
		return
	_style_card = ThemeBuilderCls.make_flat_box(
		ThemeBuilderCls.BG_PANEL, ThemeBuilderCls.BORDER, 5, 4, 4
	)
	_style_card_selected = ThemeBuilderCls.make_flat_box(
		ThemeBuilderCls.BG_PANEL, ThemeBuilderCls.ACCENT, 5, 4, 4
	)
	_style_card_selected.border_width_left = 2
	_style_card_selected.border_width_top = 2
	_style_card_selected.border_width_right = 2
	_style_card_selected.border_width_bottom = 2
	_style_pill = ThemeBuilderCls.make_flat_box(
		Color(0.18, 0.28, 0.48, 0.9), ThemeBuilderCls.ACCENT, 3, 5, 1
	)
	_style_open = ThemeBuilderCls.make_flat_box(
		ThemeBuilderCls.BG_ELEVATED, ThemeBuilderCls.BORDER, 3, 4, 1
	)
	_style_del_normal = ThemeBuilderCls.make_flat_box(DELETE_BG, DELETE_BORDER, 3, 6, 1)
	_style_del_hover = ThemeBuilderCls.make_flat_box(DELETE_HOVER, DELETE_BORDER_HOVER, 3, 6, 1)
	_style_del_pressed = ThemeBuilderCls.make_flat_box(DELETE_PRESSED, DELETE_BORDER, 3, 6, 1)
	_style_del_focus = ThemeBuilderCls.make_focus_box(3, 1.0)
	_icon_open = _make_open_icon()
	_icon_delete = _make_delete_icon()


## Builds a crisp 12x12 white external-open arrow (`↗`) texture shared across all cards.
static func _make_open_icon() -> ImageTexture:
	var img: Image = Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var col: Color = Color.WHITE
	for x: int in range(4, 10):
		img.set_pixel(x, 2, col)
		img.set_pixel(x, 3, col)
	for y: int in range(2, 8):
		img.set_pixel(8, y, col)
		img.set_pixel(9, y, col)
	for i: int in range(6):
		var px: int = 3 + i
		var py: int = 8 - i
		img.set_pixel(px, py, col)
		if px + 1 < 12:
			img.set_pixel(px + 1, py, col)
	return ImageTexture.create_from_image(img)


## Builds a crisp 12x12 white close cross (`✕`) texture shared across all cards.
static func _make_delete_icon() -> ImageTexture:
	var img: Image = Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var col: Color = Color.WHITE
	for i: int in range(2, 10):
		img.set_pixel(i, i, col)
		if i + 1 < 10:
			img.set_pixel(i + 1, i, col)
			img.set_pixel(i, i + 1, col)
		var rx: int = 11 - i
		img.set_pixel(rx, i, col)
		if rx - 1 >= 2:
			img.set_pixel(rx - 1, i, col)
		if i + 1 < 10:
			img.set_pixel(rx, i + 1, col)
	return ImageTexture.create_from_image(img)


## Applies bold crimson `#B91C1C` / `#EF4444` styling to a `✕` delete button.
static func apply_delete_style(btn: Button) -> void:
	_ensure_shared_styles()
	btn.add_theme_stylebox_override(&"normal", _style_del_normal)
	btn.add_theme_stylebox_override(&"hover", _style_del_hover)
	btn.add_theme_stylebox_override(&"pressed", _style_del_pressed)
	btn.add_theme_stylebox_override(&"focus", _style_del_focus)
	btn.add_theme_color_override(&"font_color", Color.WHITE)
	btn.add_theme_color_override(&"font_hover_color", Color.WHITE)
	btn.add_theme_color_override(&"font_pressed_color", Color.WHITE)
	btn.add_theme_color_override(&"font_focus_color", Color.WHITE)
	btn.add_theme_font_size_override(&"font_size", 12)


## Inserts a proxy texture into `_tex_cache`, evicting the least recently used entry past cap.
static func store_cached_texture(
	abs_path: String, tex: ImageTexture, aspect: float, mtime: int
) -> void:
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


## Returns cached entry and promotes `abs_path` to most-recently-used without disk statting.
static func touch_cached_entry(abs_path: String) -> Dictionary:
	var cached_var: Variant = _tex_cache.get(abs_path)
	if not (cached_var is Dictionary):
		return {}
	var entry: Dictionary = cached_var
	var tex_var: Variant = entry.get("tex")
	if not (tex_var is ImageTexture):
		_tex_cache.erase(abs_path)
		return {}
	_tex_cache.erase(abs_path)
	_tex_cache[abs_path] = entry
	return entry


## Aliases an existing cached texture under a newly copied local project path.
static func alias_cached_texture(
	old_abs_path: String, new_abs_path: String, new_mtime: int
) -> void:
	if old_abs_path.is_empty() or new_abs_path.is_empty() or old_abs_path == new_abs_path:
		return
	var entry: Dictionary = touch_cached_entry(old_abs_path)
	if entry.is_empty():
		return
	var tex_var: Variant = entry.get("tex")
	if tex_var is ImageTexture:
		var tex: ImageTexture = tex_var
		var aspect: float = maxf(0.05, float(entry.get("aspect", 1.5)))
		var mtime: int = new_mtime if new_mtime >= 0 else int(entry.get("mtime", -1))
		store_cached_texture(new_abs_path, tex, aspect, mtime)


## Removes a single cached proxy texture entry when disk staleness confirms the file is missing.
static func erase_cached_texture(abs_path: String) -> void:
	if not abs_path.is_empty():
		_tex_cache.erase(abs_path)


## Clears all cached proxy textures (used by tests and explicit resets).
static func clear_tex_cache() -> void:
	_tex_cache.clear()


## Returns cache keys in LRU-to-MRU order (for regression verification).
static func get_tex_cache_keys() -> Array:
	return _tex_cache.keys()


## Configures card identity, cached texture or placeholder shell, geometry, and chapter pill.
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
	_has_explicit_size = (sz.x > 0.0 and sz.y > 0.0)
	_ensure_shared_styles()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	if not focus_entered.is_connected(_on_focus_changed):
		focus_entered.connect(_on_focus_changed)
	if not focus_exited.is_connected(_on_focus_changed):
		focus_exited.connect(_on_focus_changed)
	_update_panel_style()
	var default_size: Vector2 = _init_texture_from_cache_or_placeholder()
	var target_size: Vector2 = sz if _has_explicit_size else default_size
	if target_size.x <= 0.0 or target_size.y <= 0.0:
		target_size = MISSING_SIZE
	target_size = Vector2(maxf(MIN_WIDTH, target_size.x), maxf(MIN_HEIGHT, target_size.y))
	position = pos
	size = target_size
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)
	if _ui_built:
		_sync_built_ui_state()


## Sets selection highlight state and updates the card border style.
func set_selected(selected: bool) -> void:
	if is_selected == selected:
		return
	is_selected = selected
	_update_panel_style()


## Returns true if internal header/body child controls have been built.
func is_ui_hydrated() -> bool:
	return _ui_built


## Builds internal header/body controls lazily on the main thread within the frame budget.
func hydrate_ui() -> void:
	if _ui_built:
		return
	_build_ui()
	_sync_built_ui_state()


## Returns true if this card missed the texture cache and needs async WorkerThreadPool decoding.
func needs_async_load() -> bool:
	return _needs_async_load


## Returns true if this card is in the missing or rejected file state.
func is_missing_state() -> bool:
	return _is_missing_state


## Returns the cached file mtime for background staleness checks, or `-1` on cache miss.
func get_cached_mtime() -> int:
	return _cached_mtime


## Returns the resolved absolute OS path for `image_path`.
func get_resolved_abs_path() -> String:
	return _resolve_abs_path()


## Applies a main-thread uploaded [ImageTexture] after async worker decode completes.
func apply_loaded_texture(tex: ImageTexture, aspect: float, mtime: int = -1) -> void:
	if tex == null:
		return
	if not _ui_built:
		_build_ui()
		_update_header_texts()
	_pending_tex = null
	_aspect_ratio = maxf(0.05, aspect)
	_cached_mtime = mtime
	_needs_async_load = false
	_is_missing_state = false
	_texture_rect.texture = tex
	_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_texture_rect.visible = true
	_missing_lbl.visible = false
	_update_open_button_state()
	if not _has_explicit_size and not _is_resizing and not _is_dragging:
		size = _compute_default_size(_aspect_ratio)


## Applies the missing-file fallback display after async worker decode reports missing/corrupt.
func apply_missing_state() -> void:
	if not _ui_built:
		_build_ui()
		_update_header_texts()
	_pending_tex = null
	_needs_async_load = false
	_cached_mtime = -1
	_validated_abs_path = ""
	_show_missing_state()
	if not _has_explicit_size and not _is_resizing and not _is_dragging:
		size = MISSING_SIZE


## Updates `image_path`, re-validates media state, and refreshes header/body UI if built.
func update_image_path(new_path: String) -> void:
	image_path = new_path
	var default_size: Vector2 = _init_texture_from_cache_or_placeholder()
	if _pending_tex != null and not _has_explicit_size and not _is_resizing and not _is_dragging:
		size = Vector2(maxf(MIN_WIDTH, default_size.x), maxf(MIN_HEIGHT, default_size.y))
	if not _ui_built:
		return
	_sync_built_ui_state()


## Updates localized tooltip, loading, and missing-file text when the app language changes.
func refresh_locale() -> void:
	if not _ui_built:
		return
	if _open_btn != null:
		_open_btn.tooltip_text = Loc.t("ref_open_external_tip")
	if _del_btn != null:
		_del_btn.tooltip_text = Loc.t("delete_btn")
	if _missing_lbl != null:
		if _is_missing_state:
			_missing_lbl.text = "%s\n%s" % [Loc.t("ref_missing_file"), image_path.get_file()]
		elif _needs_async_load and _missing_lbl.visible:
			_missing_lbl.text = Loc.t("ref_loading")


## Builds the compact card layout once and connects internal interaction signals.
func _build_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	_ensure_shared_styles()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)
	_update_panel_style()
	if not focus_entered.is_connected(_on_focus_changed):
		focus_entered.connect(_on_focus_changed)
	if not focus_exited.is_connected(_on_focus_changed):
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
	_tag_pill.add_theme_stylebox_override(&"normal", _style_pill)
	_tag_pill.add_theme_font_size_override(&"font_size", 12)
	_tag_pill.add_theme_color_override(&"font_color", Color.WHITE)
	_tag_pill.visible = false
	_header_bar.add_child(_tag_pill)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override(&"font_size", 12)
	_title_lbl.add_theme_color_override(&"font_color", ThemeBuilderCls.TEXT_PRIMARY)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	_header_bar.add_child(_title_lbl)

	_open_btn = Button.new()
	_open_btn.icon = _icon_open
	_open_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_open_btn.custom_minimum_size = Vector2(24.0, 22.0)
	_open_btn.tooltip_text = Loc.t("ref_open_external_tip")
	_open_btn.add_theme_stylebox_override(&"normal", _style_open)
	_open_btn.pressed.connect(_on_open_external_pressed)
	_header_bar.add_child(_open_btn)

	_del_btn = Button.new()
	_del_btn.icon = _icon_delete
	_del_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_del_btn.custom_minimum_size = Vector2(24.0, 22.0)
	_del_btn.tooltip_text = Loc.t("delete_btn")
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
		ThemeBuilderCls.set_label_tooltip(_title_lbl, image_path)


## Enables the external open button only when `image_path` is a safe external raster image.
func _update_open_button_state() -> void:
	if _open_btn == null:
		return
	if _is_missing_state:
		_open_btn.disabled = true
		return
	_open_btn.disabled = not SafeLauncherCls.is_valid_media_path(
		image_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS, false, true
	)


## Resolves cached proxy texture without disk I/O or marks card for async worker decode.
func _init_texture_from_cache_or_placeholder() -> Vector2:
	var abs_path: String = SafeLauncherCls.validate_media_path(
		image_path, SafeLauncherCls.IMAGE_EXTS, false, true
	)
	if abs_path.is_empty():
		_needs_async_load = false
		_cached_mtime = -1
		_is_missing_state = true
		_validated_abs_path = ""
		_pending_tex = null
		return MISSING_SIZE
	_validated_abs_path = abs_path
	var entry: Dictionary = touch_cached_entry(abs_path)
	if not entry.is_empty():
		var tex_var: Variant = entry.get("tex")
		if tex_var is ImageTexture:
			var tex: ImageTexture = tex_var
			_aspect_ratio = maxf(0.05, float(entry.get("aspect", 1.5)))
			_cached_mtime = int(entry.get("mtime", -1))
			_needs_async_load = false
			_is_missing_state = false
			_pending_tex = tex
			return _compute_default_size(_aspect_ratio)
	_needs_async_load = true
	_cached_mtime = -1
	_is_missing_state = false
	_pending_tex = null
	_aspect_ratio = 1.5
	return _compute_default_size(1.5)


## Synchronizes header labels and body display once internal child controls exist.
func _sync_built_ui_state() -> void:
	_update_header_texts()
	_update_open_button_state()
	if _pending_tex != null:
		_texture_rect.texture = _pending_tex
		_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_texture_rect.visible = true
		_missing_lbl.visible = false
		_pending_tex = null
	elif _is_missing_state:
		_show_missing_state()
	elif _needs_async_load:
		_show_loading_state()


## Computes default card dimensions for a given image aspect ratio.
func _compute_default_size(aspect: float) -> Vector2:
	var safe_aspect: float = maxf(0.05, aspect)
	var body_h: float = DEFAULT_WIDTH / safe_aspect
	var body_w: float = DEFAULT_WIDTH
	if body_h > DEFAULT_MAX_HEIGHT:
		body_h = DEFAULT_MAX_HEIGHT
		body_w = body_h * safe_aspect
	return Vector2(maxf(MIN_WIDTH, body_w + 10.0), maxf(MIN_HEIGHT, body_h + 38.0))


## Switches card display to a non-blocking loading placeholder while worker decode runs.
func _show_loading_state() -> void:
	_is_missing_state = false
	_texture_rect.texture = null
	_texture_rect.visible = false
	_missing_lbl.visible = true
	_missing_lbl.text = Loc.t("ref_loading")
	_aspect_ratio = 1.5


## Switches card display to the clean `"Missing file"` fallback label.
func _show_missing_state() -> void:
	_is_missing_state = true
	_texture_rect.texture = null
	_texture_rect.visible = false
	_missing_lbl.visible = true
	_missing_lbl.text = "%s\n%s" % [Loc.t("ref_missing_file"), image_path.get_file()]
	if _open_btn != null:
		_open_btn.disabled = true
	_aspect_ratio = 1.5


## Resolves `user://` / `res://` image paths to a validated absolute OS filesystem path.
func _resolve_abs_path() -> String:
	if _is_missing_state:
		return ""
	if not _validated_abs_path.is_empty():
		return _validated_abs_path
	return SafeLauncherCls.validate_media_path(image_path, SafeLauncherCls.IMAGE_EXTS, false, true)


## Returns the current canvas zoom scale (>= 0.05) used to divide global mouse deltas.
func _get_zoom() -> float:
	if zoom_getter.is_valid():
		var z_var: Variant = zoom_getter.call()
		if z_var is float or z_var is int:
			return maxf(0.05, float(z_var))
	return 1.0


## Handles keyboard selection, menu, nudging, Shift+arrow resizing, Enter, and Delete.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not has_focus():
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if key_ev.keycode == KEY_SPACE:
		if not key_ev.echo:
			card_clicked.emit(card_id, key_ev.shift_pressed, not key_ev.shift_pressed)
			card_focused.emit(card_id)
		accept_event()
		return
	if key_ev.keycode == KEY_MENU or (key_ev.keycode == KEY_F10 and key_ev.shift_pressed):
		if not key_ev.echo:
			card_context_menu_requested.emit(card_id, position + size * 0.5)
		accept_event()
		return
	var dir: Vector2 = _arrow_direction(key_ev.keycode)
	if dir != Vector2.ZERO:
		if key_ev.shift_pressed:
			var new_w: float = maxf(MIN_WIDTH, size.x + dir.x * RESIZE_STEP)
			var new_h: float = maxf(MIN_HEIGHT, size.y + dir.y * RESIZE_STEP)
			size = Vector2(new_w, new_h)
			_has_explicit_size = true
		else:
			var step_delta: Vector2 = dir * NUDGE_STEP
			position += step_delta
			card_drag_delta.emit(card_id, step_delta)
		card_nudged.emit(chapter_id, card_id, position, size)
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


## Updates panel border styling to highlight selection or keyboard focus.
func _update_panel_style() -> void:
	_ensure_shared_styles()
	var highlighted: bool = is_selected or has_focus()
	add_theme_stylebox_override(&"panel", _style_card_selected if highlighted else _style_card)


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
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if not is_selected:
					card_clicked.emit(card_id, false, false)
				card_context_menu_requested.emit(card_id, position + mb.position)
				accept_event()
			return
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if Input.is_key_pressed(KEY_SPACE):
				return
			card_clicked.emit(card_id, mb.shift_pressed, mb.ctrl_pressed or mb.meta_pressed)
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
		var target_pos: Vector2 = (
			_drag_start_pos + (get_global_mouse_position() - _drag_start_mouse) / _get_zoom()
		)
		var step_delta: Vector2 = target_pos - position
		if step_delta.length_squared() > 0.0001:
			_gesture_dirty = true
			position = target_pos
			card_drag_delta.emit(card_id, step_delta)
		accept_event()


## Handles bottom-right resize handle drag (aspect locked unless Shift is held).
func _on_resize_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if not is_selected:
					card_clicked.emit(card_id, false, false)
				card_context_menu_requested.emit(card_id, position + mb.position)
				accept_event()
			return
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
	var was_resizing: bool = _is_resizing
	_is_dragging = false
	_is_resizing = false
	if _gesture_dirty:
		_gesture_dirty = false
		if was_resizing:
			_has_explicit_size = true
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
	SafeLauncherCls.open_media_file(image_path, SafeLauncherCls.EXTERNAL_IMAGE_EXTS, true)


## Requests deletion of this reference card.
func _on_delete_pressed() -> void:
	card_deleted.emit(chapter_id, card_id)
