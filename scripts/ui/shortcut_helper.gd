## Cross-platform shortcut formatting, modifier checks, modal guards, and search helpers.
class_name ShortcutHelper
extends RefCounted

## Placeholder token replaced with the active platform primary modifier (`Cmd` or `Ctrl`).
const MOD_TOKEN: String = "{mod}"


## Returns true when running on macOS.
static func is_macos() -> bool:
	return OS.get_name() == "macOS"


## Returns the platform-appropriate primary modifier label (`"Cmd"` on macOS, `"Ctrl"` elsewhere).
static func primary_mod_label() -> String:
	return "Cmd" if is_macos() else "Ctrl"


## Replaces `{mod}` placeholders in `template` with the active platform modifier label.
static func format_shortcut(template: String) -> String:
	return template.replace(MOD_TOKEN, primary_mod_label())


## Formats a primary-modifier shortcut chord such as `Cmd+S` or `Ctrl+S`.
static func mod_combo(suffix: String) -> String:
	return "%s+%s" % [primary_mod_label(), suffix]


## Returns true when `event` has the platform primary modifier (`Cmd` on macOS, `Ctrl` elsewhere).
static func is_primary_mod_event(event: InputEvent) -> bool:
	if event is InputEventWithModifiers:
		var mod_ev: InputEventWithModifiers = event
		return mod_ev.is_command_or_control_pressed()
	return false


## Returns true when the platform primary modifier key is currently held down.
static func is_primary_mod_held() -> bool:
	if is_macos():
		return Input.is_key_pressed(KEY_META)
	return Input.is_key_pressed(KEY_CTRL)


## Returns true when keyboard focus is currently inside a native text editing control.
static func is_text_input_focused(viewport: Viewport) -> bool:
	if viewport == null:
		return false
	var focus_owner: Control = viewport.gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit


## Returns true if any modal dialog or popup window under `root_node` is currently visible.
static func has_open_dialog(root_node: Node, ignore_window: Window = null) -> bool:
	if root_node == null:
		return false
	return _has_visible_child_window(root_node, ignore_window)


## Recursively inspects descendant [Window] nodes to detect active modals or popups.
static func _has_visible_child_window(node: Node, ignore_window: Window) -> bool:
	for child: Node in node.get_children():
		if child is Window:
			var win: Window = child
			if win != ignore_window and win.visible:
				return true
		if _has_visible_child_window(child, ignore_window):
			return true
	return false


## Focuses and selects all text in `edit` if it is visible in the scene tree.
static func focus_search_field(edit: LineEdit) -> bool:
	if edit == null or not edit.is_visible_in_tree():
		return false
	edit.grab_focus()
	edit.select_all()
	return true


## Clears text (emitting `text_changed`) and blurs `edit` when it currently owns focus.
static func clear_and_blur_search(edit: LineEdit) -> bool:
	if edit == null or not edit.has_focus():
		return false
	if not edit.text.is_empty():
		edit.text = ""
		edit.text_changed.emit("")
	edit.release_focus()
	return true
