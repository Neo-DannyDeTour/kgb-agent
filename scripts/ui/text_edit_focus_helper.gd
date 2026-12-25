## Keyboard focus traversal helpers for TextEdit controls (WCAG 2.1 SC 2.1.2).
class_name TextEditFocusHelper
extends RefCounted


## Moves keyboard focus to the previous or next valid focus neighbor, falling back to release.
static func move_focus(ctrl: Control, backward: bool) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	var target: Control = (
		ctrl.find_prev_valid_focus() if backward else ctrl.find_next_valid_focus()
	)
	if target != null and is_instance_valid(target) and target != ctrl:
		target.grab_focus()
		return true
	ctrl.release_focus()
	return false


## Escapes focus from a CodeEdit/TextEdit on Ctrl+Tab (forward) or Ctrl+Shift+Tab (backward).
static func handle_ctrl_tab_escape(event: InputEvent, edit: TextEdit) -> bool:
	if edit == null or not is_instance_valid(edit) or not (event is InputEventKey):
		return false
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return false
	if (
		key_ev.keycode == KEY_TAB
		and key_ev.ctrl_pressed
		and not key_ev.alt_pressed
		and not key_ev.meta_pressed
	):
		move_focus(edit, key_ev.shift_pressed)
		edit.accept_event()
		return true
	return false


## Installs Tab / Shift+Tab focus traversal on a form TextEdit without intercepting Escape.
static func install_tab_traversal(edit: TextEdit) -> void:
	if edit == null or not is_instance_valid(edit):
		return
	var cb: Callable = _on_text_edit_gui_input.bind(edit)
	if not edit.gui_input.is_connected(cb):
		edit.gui_input.connect(cb)


## Handles Tab and Shift+Tab inside form TextEdit controls so focus never traps.
static func _on_text_edit_gui_input(event: InputEvent, edit: TextEdit) -> void:
	if not is_instance_valid(edit) or not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if (
		key_ev.keycode == KEY_TAB
		and not key_ev.ctrl_pressed
		and not key_ev.alt_pressed
		and not key_ev.meta_pressed
	):
		move_focus(edit, key_ev.shift_pressed)
		edit.accept_event()
