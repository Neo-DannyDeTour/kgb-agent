## Transient visual feedback helpers for UI buttons and controls.
class_name UIFeedback
extends RefCounted

## Meta key storing the active save-flash Tween on a button.
const META_SAVE_FLASH_TWEEN: StringName = &"_save_flash_tween"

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
