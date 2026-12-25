## Shared Enter-to-submit binding and guard helpers for inline LineEdit action forms.
class_name FormSubmitHelper
extends RefCounted


## Returns true when `edit` passes button-state and non-empty-text submit guards.
static func can_submit(
	edit: LineEdit,
	action_btn: Button = null,
	require_non_empty: bool = false,
	required_edit: LineEdit = null
) -> bool:
	if edit == null or not is_instance_valid(edit):
		return false
	if action_btn != null:
		if not is_instance_valid(action_btn) or action_btn.disabled or not action_btn.visible:
			return false
	if required_edit != null:
		if not is_instance_valid(required_edit):
			return false
		return not required_edit.text.strip_edges().is_empty()
	if require_non_empty:
		return not edit.text.strip_edges().is_empty()
	return true


## Binds `edit.text_submitted` to `action` with duplicate, button-state, and text guards.
static func bind_submit(
	edit: LineEdit,
	action: Callable,
	action_btn: Button = null,
	require_non_empty: bool = false,
	required_edit: LineEdit = null
) -> void:
	if edit == null or not is_instance_valid(edit) or not action.is_valid():
		return
	var has_action_btn: bool = action_btn != null
	if has_action_btn and not is_instance_valid(action_btn):
		return
	var has_required_edit: bool = required_edit != null
	if has_required_edit and not is_instance_valid(required_edit):
		return
	var cb: Callable = _on_text_submitted.bind(
		edit,
		action,
		action_btn,
		has_action_btn,
		require_non_empty,
		required_edit,
		has_required_edit
	)
	if not edit.text_submitted.is_connected(cb):
		edit.text_submitted.connect(cb)


## Dispatches `action` on Enter only when all bound controls are still valid and guards pass.
static func _on_text_submitted(
	_submitted_text: String,
	edit: Variant,
	action: Callable,
	action_btn: Variant,
	has_action_btn: bool,
	require_non_empty: bool,
	required_edit: Variant,
	has_required_edit: bool
) -> void:
	if not is_instance_valid(edit) or not (edit is LineEdit) or not action.is_valid():
		return
	var valid_btn: Button = null
	if has_action_btn:
		if not is_instance_valid(action_btn) or not (action_btn is Button):
			return
		valid_btn = action_btn as Button
	var valid_req: LineEdit = null
	if has_required_edit:
		if not is_instance_valid(required_edit) or not (required_edit is LineEdit):
			return
		valid_req = required_edit as LineEdit
	if not can_submit(edit as LineEdit, valid_btn, require_non_empty, valid_req):
		return
	action.call()
