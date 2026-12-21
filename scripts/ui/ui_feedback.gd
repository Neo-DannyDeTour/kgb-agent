## Transient visual feedback helpers for UI buttons and controls.
class_name UIFeedback
extends RefCounted

## Meta key storing the active save-flash Tween on a button.
const META_SAVE_FLASH_TWEEN: StringName = &"_save_flash_tween"

## Meta key storing a dialog's original preferred size before viewport clamping.
const META_ORIG_POPUP_SIZE: StringName = &"_orig_popup_size"

## Maximum fraction of logical viewport dimensions a clamped popup may occupy.
const MAX_DIALOG_VIEWPORT_RATIO: float = 0.90

## Green fill color (`#15803D`) used for the temporary Saved flash state.
const SAVED_BG_COLOR: Color = Color(0.082353, 0.501961, 0.239216, 1.0)

## Green border color (`#22C55E`) used for the temporary Saved flash state.
const SAVED_BORDER_COLOR: Color = Color(0.133333, 0.772549, 0.368627, 1.0)

## ThemeBuilder preload to avoid class_name cache issues in headless runs.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")


## Flashes `btn` green with `saved_loc_key` text for 1.5s, then restores `default_loc_key`.
static func flash_saved_button(
	btn: Button,
	owner: Node,
	default_loc_key: String,
	saved_loc_key: String = "saved_short"
) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	if owner == null or not is_instance_valid(owner):
		return
	if btn.has_meta(META_SAVE_FLASH_TWEEN):
		var old_var: Variant = btn.get_meta(META_SAVE_FLASH_TWEEN)
		if old_var is Tween:
			var old_tw: Tween = old_var
			if is_instance_valid(old_tw):
				old_tw.kill()
	var box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		SAVED_BG_COLOR, SAVED_BORDER_COLOR, 4, 10, 6
	)
	for sb_key: StringName in [&"normal", &"hover", &"pressed"]:
		btn.add_theme_stylebox_override(sb_key, box)
	for col_key: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		btn.add_theme_color_override(col_key, Color.WHITE)
	btn.text = Loc.t(saved_loc_key)
	var tw: Tween = owner.create_tween()
	btn.set_meta(META_SAVE_FLASH_TWEEN, tw)
	tw.tween_interval(1.5)
	tw.tween_callback(_restore_button.bind(btn, default_loc_key))


## Removes temporary green overrides and restores the localized default label on `btn`.
static func _restore_button(btn: Button, default_loc_key: String) -> void:
	if not is_instance_valid(btn):
		return
	for sb_key: StringName in [&"normal", &"hover", &"pressed"]:
		btn.remove_theme_stylebox_override(sb_key)
	for col_key: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		btn.remove_theme_color_override(col_key)
	btn.text = Loc.t(default_loc_key)
	if btn.has_meta(META_SAVE_FLASH_TWEEN):
		btn.remove_meta(META_SAVE_FLASH_TWEEN)


## Clamps `preferred_size` against 90% of `viewport_size` so dialogs stay visible.
static func compute_clamped_dialog_size(
	preferred_size: Vector2i,
	viewport_size: Vector2
) -> Vector2i:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return preferred_size
	var max_w: int = maxi(240, int(floorf(viewport_size.x * MAX_DIALOG_VIEWPORT_RATIO)))
	var max_h: int = maxi(120, int(floorf(viewport_size.y * MAX_DIALOG_VIEWPORT_RATIO)))
	return Vector2i(mini(preferred_size.x, max_w), mini(preferred_size.y, max_h))


## Clamps `dialog` size to the current logical viewport and opens it centered.
static func popup_clamped(dialog: Window, preferred_size: Vector2i = Vector2i.ZERO) -> void:
	if dialog == null or not is_instance_valid(dialog):
		return
	var base_size: Vector2i = preferred_size
	if base_size.x <= 0 or base_size.y <= 0:
		if dialog.has_meta(META_ORIG_POPUP_SIZE):
			var orig_var: Variant = dialog.get_meta(META_ORIG_POPUP_SIZE)
			base_size = orig_var if orig_var is Vector2i else dialog.size
		else:
			base_size = dialog.size
			dialog.set_meta(META_ORIG_POPUP_SIZE, base_size)
	var parent_node: Node = dialog.get_parent()
	var vp: Viewport = parent_node.get_viewport() if parent_node != null else dialog.get_viewport()
	var clamped: Vector2i = base_size
	if vp != null:
		clamped = compute_clamped_dialog_size(base_size, vp.get_visible_rect().size)
	if DisplayServer.get_name() == "headless":
		dialog.size = clamped
		return
	dialog.popup_centered(clamped)
