## PureRef-style 2D pan/zoom canvas hosting [RefImageCard] nodes and chapter frames.
class_name RefCanvas
extends Control

## Emitted when zoom changes or a pan drag completes.
signal view_changed(offset: Vector2, zoom: float)

## Emitted immediately on wheel zoom for HUD updates without triggering disk saves.
signal zoom_display_changed(zoom: float)

## Emitted when a left-drag marquee finishes or an empty-canvas click clears selection.
signal marquee_selected(world_rect: Rect2, additive: bool, toggle: bool)

## Emitted on a short right-click (`travel < 6.0px`) to open the context menu.
signal context_menu_requested(screen_pos: Vector2, world_pos: Vector2)

## Emitted on a double left-click on empty canvas to add images at `world_pos`.
signal add_image_requested(world_pos: Vector2)

## Minimum allowed canvas zoom factor.
const MIN_ZOOM: float = 0.15

## Maximum allowed canvas zoom factor.
const MAX_ZOOM: float = 4.0

## Multiplicative zoom factor per mouse-wheel notch.
const ZOOM_STEP: float = 1.12

## World-space distance between minor grid lines.
const GRID_SPACING: float = 40.0

## Number of minor grid intervals per major grid line.
const MAJOR_EVERY: int = 5

## Padding in screen pixels added around content when fitting all items.
const FIT_PADDING: float = 60.0

## Deep matte canvas background color.
const BG_COLOR: Color = Color(0.043137, 0.050980, 0.062745, 1.0)

## Minor grid line tint.
const LINE_MINOR: Color = Color(0.145098, 0.172549, 0.215686, 0.35)

## Major grid line tint.
const LINE_MAJOR: Color = Color(0.203922, 0.247059, 0.313725, 0.55)

## Screen-space pan distance per arrow key press.
const PAN_KEY_STEP: float = 48.0

## Focus border accent color (`#4D8BFF`).
const FOCUS_BORDER_COLOR: Color = Color(0.301961, 0.545098, 1.0, 1.0)

## Maximum pointer travel in screen pixels treated as a right-click rather than a pan drag.
const RIGHT_CLICK_THRESHOLD: float = 6.0

## Minimum screen-pixel drag distance to draw and emit a marquee selection box.
const MARQUEE_THRESHOLD: float = 4.0

## Translucent fill color for the active marquee selection rectangle.
const MARQUEE_FILL_COLOR: Color = Color(0.301961, 0.545098, 1.0, 0.16)

## Border accent color for the active marquee selection rectangle.
const MARQUEE_BORDER_COLOR: Color = Color(0.301961, 0.545098, 1.0, 0.90)

## Current pan offset in screen pixels.
var _view_offset: Vector2 = Vector2.ZERO

## Current uniform zoom factor clamped to `[MIN_ZOOM, MAX_ZOOM]`.
var _zoom: float = 1.0

## World container node transformed by pan and zoom.
var _world: Control = null

## True while panning via middle-mouse, right-mouse, or Space+left-mouse drag.
var _is_panning: bool = false

## Screen-space pointer position when the current pan started.
var _pan_start_mouse: Vector2 = Vector2.ZERO

## Pan offset snapshot when the current pan started.
var _pan_start_offset: Vector2 = Vector2.ZERO

## True if pan offset moved during the active pan gesture.
var _pan_dirty: bool = false

## Mouse button currently driving panning (`MOUSE_BUTTON_RIGHT`, `MIDDLE`, or `LEFT`).
var _pan_button: MouseButton = MOUSE_BUTTON_NONE

## True while tracking a left-drag marquee rectangle on empty canvas.
var _is_marquee: bool = false

## Screen-space pointer position when marquee tracking started.
var _marquee_start_screen: Vector2 = Vector2.ZERO

## Current screen-space pointer position during marquee tracking.
var _marquee_cur_screen: Vector2 = Vector2.ZERO

## Overlay control drawing the translucent marquee rectangle above `_world` cards.
var _marquee_overlay: Control = null

## One-shot timer debouncing disk saves during rapid wheel zoom.
var _view_save_timer: Timer = null


## Configures clipping, input handling, and creates the world container node.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_ensure_world_node()
	_ensure_marquee_overlay()
	_view_save_timer = Timer.new()
	_view_save_timer.wait_time = 0.4
	_view_save_timer.one_shot = true
	_view_save_timer.timeout.connect(_on_view_save_timeout)
	add_child(_view_save_timer)
	resized.connect(_on_resized)
	_apply_transform()


## Renders the matte background and adaptive pan/zoom-aligned grid lines.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR, true)
	var step: float = GRID_SPACING * _zoom
	while step < 24.0:
		step *= float(MAJOR_EVERY)
	var major_world: float = GRID_SPACING * float(MAJOR_EVERY)
	var start_x: float = fposmod(_view_offset.x, step)
	var start_y: float = fposmod(_view_offset.y, step)
	var x: float = start_x
	while x <= size.x:
		var world_x: float = (x - _view_offset.x) / _zoom
		var is_major_x: bool = absf(fposmod(world_x + 0.5, major_world)) < 1.0
		draw_line(
			Vector2(x, 0.0),
			Vector2(x, size.y),
			LINE_MAJOR if is_major_x else LINE_MINOR,
			1.0
		)
		x += step
	var y: float = start_y
	while y <= size.y:
		var world_y: float = (y - _view_offset.y) / _zoom
		var is_major_y: bool = absf(fposmod(world_y + 0.5, major_world)) < 1.0
		draw_line(
			Vector2(0.0, y),
			Vector2(size.x, y),
			LINE_MAJOR if is_major_y else LINE_MINOR,
			1.0
		)
		y += step
	if has_focus():
		var border_rect: Rect2 = Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0))
		draw_rect(border_rect, FOCUS_BORDER_COLOR, false, 2.0)


## Handles panning (middle, right-drag, Space+left), right-click menu, double-click, and marquee.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)
	elif event is InputEventKey:
		_handle_key_input(event)


## Handles mouse button press/release for wheel zoom, pan, right-click menu, double-click, marquee.
func _handle_mouse_button(mb: InputEventMouseButton) -> void:
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if mb.pressed:
			_zoom_at_screen_pos(mb.position, mb.button_index == MOUSE_BUTTON_WHEEL_UP)
			accept_event()
		return
	var is_pan_btn: bool = (
		mb.button_index == MOUSE_BUTTON_MIDDLE
		or mb.button_index == MOUSE_BUTTON_RIGHT
		or (mb.button_index == MOUSE_BUTTON_LEFT and Input.is_key_pressed(KEY_SPACE))
	)
	if is_pan_btn:
		_handle_pan_button(mb)
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_handle_marquee_button(mb)


## Handles middle/right/Space+left press and release, separating right-click taps from pan drags.
func _handle_pan_button(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		if is_inside_tree():
			grab_focus()
		_is_panning = true
		_pan_button = mb.button_index
		_pan_dirty = false
		_pan_start_mouse = mb.position
		_pan_start_offset = _view_offset
		accept_event()
		return
	if not _is_panning:
		return
	var released_btn: MouseButton = _pan_button
	var is_tap: bool = is_right_click_tap(_pan_start_mouse, mb.position)
	var was_dirty: bool = _pan_dirty
	_is_panning = false
	_pan_button = MOUSE_BUTTON_NONE
	_pan_dirty = false
	if released_btn == MOUSE_BUTTON_RIGHT and is_tap and not was_dirty:
		context_menu_requested.emit(mb.position, screen_to_world(mb.position))
	elif was_dirty:
		if _view_save_timer != null:
			_view_save_timer.stop()
		view_changed.emit(_view_offset, _zoom)
	accept_event()


## Handles left-button double-click add-image requests and marquee selection drags.
func _handle_marquee_button(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		if is_inside_tree():
			grab_focus()
		if mb.double_click:
			_is_marquee = false
			_redraw_marquee()
			add_image_requested.emit(screen_to_world(mb.position))
			accept_event()
			return
		_is_marquee = true
		_marquee_start_screen = mb.position
		_marquee_cur_screen = mb.position
		_redraw_marquee()
		accept_event()
		return
	if not _is_marquee:
		return
	_is_marquee = false
	_marquee_cur_screen = mb.position
	_redraw_marquee()
	var drag_dist: float = _marquee_start_screen.distance_to(_marquee_cur_screen)
	var additive: bool = mb.shift_pressed
	var toggle: bool = mb.ctrl_pressed or mb.meta_pressed
	if drag_dist >= MARQUEE_THRESHOLD:
		var world_rect: Rect2 = compute_marquee_world_rect(
			_marquee_start_screen, _marquee_cur_screen
		)
		marquee_selected.emit(world_rect, additive, toggle)
	else:
		marquee_selected.emit(Rect2(screen_to_world(mb.position), Vector2.ZERO), additive, toggle)
	accept_event()


## Handles pointer motion for active canvas panning or marquee rectangle dragging.
func _handle_mouse_motion(mm: InputEventMouseMotion) -> void:
	if _is_panning:
		var delta: Vector2 = mm.position - _pan_start_mouse
		if _pan_button == MOUSE_BUTTON_RIGHT and not _pan_dirty:
			if delta.length() < RIGHT_CLICK_THRESHOLD:
				accept_event()
				return
		if delta.length_squared() > 0.25:
			_pan_dirty = true
		_view_offset = _pan_start_offset + delta
		_apply_transform()
		accept_event()
	elif _is_marquee:
		_marquee_cur_screen = mm.position
		_redraw_marquee()
		accept_event()


## Handles keyboard pan (arrows), zoom (+/-), view reset (0), and context menu when focused.
func _handle_key_input(key_ev: InputEventKey) -> void:
	if not key_ev.pressed or not has_focus():
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if key_ev.keycode == KEY_MENU or (key_ev.keycode == KEY_F10 and key_ev.shift_pressed):
		if not key_ev.echo:
			var center_screen: Vector2 = size * 0.5
			context_menu_requested.emit(center_screen, screen_to_world(center_screen))
		accept_event()
		return
	var step: float = PAN_KEY_STEP * (3.0 if key_ev.shift_pressed else 1.0)
	match key_ev.keycode:
		KEY_LEFT:
			_pan_by(Vector2(step, 0.0))
		KEY_RIGHT:
			_pan_by(Vector2(-step, 0.0))
		KEY_UP:
			_pan_by(Vector2(0.0, step))
		KEY_DOWN:
			_pan_by(Vector2(0.0, -step))
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_zoom_at_screen_pos(size * 0.5, true)
			accept_event()
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_at_screen_pos(size * 0.5, false)
			accept_event()
		KEY_0, KEY_KP_0:
			reset_zoom()
			accept_event()


## Shifts the canvas pan offset by `delta`, redraws, and debounces persistence.
func _pan_by(delta: Vector2) -> void:
	_view_offset += delta
	_apply_transform()
	if _view_save_timer != null:
		_view_save_timer.start()
	accept_event()


## Sets canvas pan offset and zoom (clamped) and schedules a redraw.
func set_view(offset: Vector2, zoom: float) -> void:
	if _view_save_timer != null:
		_view_save_timer.stop()
	_view_offset = offset
	_zoom = clampf(zoom, MIN_ZOOM, MAX_ZOOM)
	_apply_transform()


## Returns the current pan offset in screen pixels.
func get_view_offset() -> Vector2:
	return _view_offset


## Returns the current zoom scale factor.
func get_zoom() -> float:
	return _zoom


## Adjusts pan and zoom so all visible child Controls fit inside the viewport.
func fit_all() -> void:
	_ensure_world_node()
	var has_bounds: bool = false
	var bounds: Rect2 = Rect2()
	for child: Node in _world.get_children():
		if child is Control:
			var ctrl: Control = child
			if not ctrl.visible:
				continue
			var r: Rect2 = Rect2(ctrl.position, ctrl.size)
			if not has_bounds:
				bounds = r
				has_bounds = true
			else:
				bounds = bounds.merge(r)
	if not has_bounds:
		_zoom = 1.0
		_view_offset = size * 0.5
		_apply_transform()
		if _view_save_timer != null:
			_view_save_timer.stop()
		view_changed.emit(_view_offset, _zoom)
		return
	var avail_w: float = maxf(64.0, size.x - FIT_PADDING * 2.0)
	var avail_h: float = maxf(64.0, size.y - FIT_PADDING * 2.0)
	var bw: float = maxf(1.0, bounds.size.x)
	var bh: float = maxf(1.0, bounds.size.y)
	_zoom = clampf(minf(avail_w / bw, avail_h / bh), MIN_ZOOM, MAX_ZOOM)
	var center_world: Vector2 = bounds.position + bounds.size * 0.5
	_view_offset = (size * 0.5) - center_world * _zoom
	_apply_transform()
	if _view_save_timer != null:
		_view_save_timer.stop()
	view_changed.emit(_view_offset, _zoom)


## Resets zoom to 100% anchored at the center of the canvas viewport.
func reset_zoom() -> void:
	var center: Vector2 = size * 0.5
	var world_center: Vector2 = screen_to_world(center)
	_zoom = 1.0
	_view_offset = center - world_center
	_apply_transform()
	if _view_save_timer != null:
		_view_save_timer.stop()
	view_changed.emit(_view_offset, _zoom)


## Zooms in by one step anchored at the center of the canvas viewport.
func zoom_in() -> void:
	_zoom_at_screen_pos(size * 0.5, true)


## Zooms out by one step anchored at the center of the canvas viewport.
func zoom_out() -> void:
	_zoom_at_screen_pos(size * 0.5, false)


## Returns true if pointer travel is below [constant RIGHT_CLICK_THRESHOLD].
static func is_right_click_tap(start_pos: Vector2, end_pos: Vector2) -> bool:
	return start_pos.distance_to(end_pos) < RIGHT_CLICK_THRESHOLD


## Converts a local canvas screen coordinate into world-space coordinates.
func screen_to_world(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _view_offset) / maxf(0.05, _zoom)


## Converts a world-space coordinate into local canvas screen coordinates.
func world_to_screen(world_pos: Vector2) -> Vector2:
	return world_pos * _zoom + _view_offset


## Computes a normalized world-space selection rectangle from two screen-space corners.
func compute_marquee_world_rect(start_screen: Vector2, end_screen: Vector2) -> Rect2:
	var a: Vector2 = screen_to_world(start_screen)
	var b: Vector2 = screen_to_world(end_screen)
	var top_left: Vector2 = Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var bot_right: Vector2 = Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	return Rect2(top_left, bot_right - top_left)


## Returns the transformed world container holding cards and chapter frames.
func get_world_node() -> Control:
	_ensure_world_node()
	return _world


## Immediately removes and frees all child nodes inside the world container.
func clear_world() -> void:
	_ensure_world_node()
	var children: Array[Node] = _world.get_children()
	for child: Node in children:
		_world.remove_child(child)
		child.queue_free()


## Ensures the transformed `_world` node exists before access.
func _ensure_world_node() -> void:
	if _world != null:
		return
	_world = Control.new()
	_world.name = "World"
	_world.z_index = 2
	_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world.size = Vector2.ZERO
	add_child(_world)


## Ensures the marquee overlay exists above `_world` so cards never occlude the selection box.
func _ensure_marquee_overlay() -> void:
	if _marquee_overlay != null:
		return
	_marquee_overlay = Control.new()
	_marquee_overlay.name = "MarqueeOverlay"
	_marquee_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marquee_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marquee_overlay.z_index = 100
	_marquee_overlay.draw.connect(_on_draw_marquee_overlay)
	add_child(_marquee_overlay)


## Requests a redraw on the marquee overlay node.
func _redraw_marquee() -> void:
	if _marquee_overlay != null:
		_marquee_overlay.queue_redraw()


## Renders the translucent accent marquee rectangle while dragging on empty canvas.
func _on_draw_marquee_overlay() -> void:
	if _marquee_overlay == null or not _is_marquee:
		return
	if _marquee_start_screen.distance_to(_marquee_cur_screen) < MARQUEE_THRESHOLD:
		return
	var top_left: Vector2 = Vector2(
		minf(_marquee_start_screen.x, _marquee_cur_screen.x),
		minf(_marquee_start_screen.y, _marquee_cur_screen.y)
	)
	var bot_right: Vector2 = Vector2(
		maxf(_marquee_start_screen.x, _marquee_cur_screen.x),
		maxf(_marquee_start_screen.y, _marquee_cur_screen.y)
	)
	var rect: Rect2 = Rect2(top_left, bot_right - top_left)
	_marquee_overlay.draw_rect(rect, MARQUEE_FILL_COLOR, true)
	_marquee_overlay.draw_rect(rect, MARQUEE_BORDER_COLOR, false, 1.5)


## Applies pan/zoom transform to `_world` and triggers a single grid redraw.
func _apply_transform() -> void:
	if _world != null:
		_world.position = _view_offset
		_world.scale = Vector2(_zoom, _zoom)
	queue_redraw()


## Applies cursor-anchored mouse wheel zoom and debounces [signal view_changed].
func _zoom_at_screen_pos(screen_pos: Vector2, zoom_in: bool) -> void:
	var world_before: Vector2 = screen_to_world(screen_pos)
	var factor: float = ZOOM_STEP if zoom_in else (1.0 / ZOOM_STEP)
	var new_zoom: float = clampf(_zoom * factor, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(new_zoom, _zoom):
		return
	_zoom = new_zoom
	_view_offset = screen_pos - world_before * _zoom
	_apply_transform()
	zoom_display_changed.emit(_zoom)
	if _view_save_timer != null:
		_view_save_timer.start()


## Emits [signal view_changed] once rapid wheel-zoom input settles.
func _on_view_save_timeout() -> void:
	if not is_instance_valid(self):
		return
	view_changed.emit(_view_offset, _zoom)


## Redraws grid lines when the canvas container resizes.
func _on_resized() -> void:
	queue_redraw()
