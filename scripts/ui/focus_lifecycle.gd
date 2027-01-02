## Shared static helper for view focus handoff, modal focus save/restore, and list rebuilds.
class_name FocusLifecycle
extends RefCounted

## Preloaded [UIFeedback] helper for viewport-clamped modal dimensions.
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

## Metadata key marking a modal Window as wired to close-time focus restoration.
const META_MODAL_WIRED: StringName = &"_focus_modal_wired"

## Metadata key tracking whether a modal Window currently has an active focus-restore cycle.
const META_MODAL_ACTIVE: StringName = &"_focus_modal_active"

## Metadata key storing the WeakRef of the Control that triggered a modal Window.
const META_MODAL_TRIGGER: StringName = &"_focus_modal_trigger"

## Metadata key storing the WeakRef of the fallback Control for a modal Window.
const META_MODAL_FALLBACK: StringName = &"_focus_modal_fallback"

## Metadata key storing the item key captured from a modal's triggering dynamic list Control.
const META_MODAL_TRIGGER_KEY: StringName = &"_focus_modal_trigger_key"

## Metadata key storing the action role captured from a modal's triggering dynamic list Control.
const META_MODAL_TRIGGER_ROLE: StringName = &"_focus_modal_trigger_role"

## Metadata key storing the WeakRef of the host view Node owning a modal Window.
const META_MODAL_HOST_VIEW: StringName = &"_focus_modal_host_view"

## Metadata key storing a modal Window's original `min_size` before viewport clamping.
const META_MODAL_ORIG_MIN_SIZE: StringName = &"_focus_modal_orig_min_size"

## Metadata key marking a dropdown ItemList as wired to Escape-to-collapse handling.
const META_DROPDOWN_ESC_WIRED: StringName = &"_focus_dropdown_esc_wired"

## Metadata key storing a stable item identifier on dynamic list controls.
const META_ITEM_KEY: StringName = &"_focus_item_key"

## Metadata key storing an action role (e.g. "edit", "delete") on dynamic list controls.
const META_ACTION_ROLE: StringName = &"_focus_action_role"

## Metadata key marking a [BaseButton] for conditional focus restore when an async job completes.
const META_ASYNC_RESTORE: StringName = &"_focus_async_restore"

## Metadata key storing the WeakRef of the fallback Control that received focus during async busy.
const META_ASYNC_FALLBACK: StringName = &"_focus_async_fallback"


## Returns true when `ctrl` is alive, in-tree, visible, enabled, and accepts keyboard focus.
static func is_focusable(ctrl: Control) -> bool:
	if ctrl == null or not is_instance_valid(ctrl) or _is_deleting(ctrl):
		return false
	if not ctrl.is_inside_tree() or not ctrl.is_visible_in_tree():
		return false
	if ctrl.focus_mode != Control.FOCUS_ALL:
		return false
	if ctrl is BaseButton:
		var btn: BaseButton = ctrl
		if btn.disabled:
			return false
	return true


## Moves keyboard focus to `ctrl` (deferred by default) when it is currently focusable.
static func focus_control(ctrl: Control, deferred: bool = true) -> bool:
	if not is_focusable(ctrl):
		return false
	if deferred:
		_apply_focus.call_deferred(weakref(ctrl))
		return true
	ctrl.grab_focus()
	return true


## Updates a [BaseButton] disabled state and hands off focus if a focused button becomes disabled.
static func set_button_disabled(
	btn: BaseButton,
	is_disabled: bool,
	fallbacks: Array = [],
	deferred: bool = true
) -> bool:
	if btn == null or not is_instance_valid(btn):
		return false
	var had_focus: bool = btn.has_focus()
	btn.disabled = is_disabled
	if not is_disabled or not had_focus:
		return false
	if deferred:
		var fb_refs: Array[WeakRef] = []
		for item_var: Variant in fallbacks:
			if item_var is Node:
				var fb_node: Node = item_var
				if is_instance_valid(fb_node):
					fb_refs.append(weakref(fb_node))
		_apply_fallback_focus.call_deferred(weakref(btn), fb_refs)
		return true
	var target: Control = _resolve_fallback_control(fallbacks, btn)
	if is_focusable(target):
		target.grab_focus()
	elif btn.has_focus():
		btn.release_focus()
	return true


## Toggles an async busy [BaseButton], handing off focus on disable and conditionally restoring it.
static func set_button_async_busy(
	btn: BaseButton,
	is_busy: bool,
	fallbacks: Array = [],
	restore_on_enable: bool = true,
	deferred: bool = true,
	assume_owned: bool = false
) -> bool:
	if btn == null or not is_instance_valid(btn):
		return false
	if is_busy:
		return _set_button_async_busy_on(btn, fallbacks, restore_on_enable, deferred, assume_owned)
	return _set_button_async_busy_off(btn, restore_on_enable, deferred)


## Disables an async busy [BaseButton], records restore metadata, and hands off focus.
static func _set_button_async_busy_on(
	btn: BaseButton,
	fallbacks: Array,
	restore_on_enable: bool,
	deferred: bool,
	assume_owned: bool
) -> bool:
	var was_disabled: bool = btn.disabled
	var had_focus: bool = btn.has_focus()
	var vp: Viewport = _get_host_viewport(btn)
	var cur_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var stranded: bool = cur_owner == null or not is_focusable(cur_owner)
	var should_handoff: bool = had_focus or (assume_owned and stranded)
	btn.disabled = true
	if not should_handoff:
		if not was_disabled:
			_clear_async_busy_meta(btn)
		return false
	btn.set_meta(META_ASYNC_RESTORE, restore_on_enable)
	var preview_target: Control = _resolve_fallback_control(fallbacks, btn)
	btn.set_meta(
		META_ASYNC_FALLBACK,
		weakref(preview_target) if preview_target != null else null
	)
	if deferred:
		var fb_refs: Array[WeakRef] = _to_weak_refs(fallbacks)
		_apply_async_busy_fallback.call_deferred(weakref(btn), fb_refs)
		return true
	if is_focusable(preview_target):
		preview_target.grab_focus()
	elif btn.has_focus():
		btn.release_focus()
	return true


## Re-enables an async busy [BaseButton] and conditionally restores focus without stealing it.
static func _set_button_async_busy_off(
	btn: BaseButton,
	restore_on_enable: bool,
	deferred: bool
) -> bool:
	btn.disabled = false
	var should_restore: bool = (
		bool(btn.get_meta(META_ASYNC_RESTORE, false)) if btn.has_meta(META_ASYNC_RESTORE) else false
	)
	var fb_var: Variant = (
		btn.get_meta(META_ASYNC_FALLBACK) if btn.has_meta(META_ASYNC_FALLBACK) else null
	)
	var fb_ref: WeakRef = fb_var if fb_var is WeakRef else null
	_clear_async_busy_meta(btn)
	if not should_restore or not restore_on_enable or not is_focusable(btn):
		return false
	if not _can_restore_async_focus(btn, fb_ref):
		return false
	if deferred:
		_restore_async_busy_focus.call_deferred(weakref(btn), fb_ref)
		return true
	btn.grab_focus()
	return true


## Finds the first visible, enabled, focusable [Control] in depth-first order under `root`.
static func find_first_focusable(root: Node) -> Control:
	if root == null or not is_instance_valid(root) or root.is_queued_for_deletion():
		return null
	if root is CanvasItem:
		var ci: CanvasItem = root
		if not ci.visible:
			return null
	if root is Control:
		var ctrl: Control = root
		if is_focusable(ctrl):
			return ctrl
	for child: Node in root.get_children():
		var found: Control = find_first_focusable(child)
		if found != null:
			return found
	return null


## Releases any hidden focus owner and focuses `preferred`, view entry control, or first control.
static func focus_view(view: Node, preferred: Control = null, deferred: bool = true) -> bool:
	if view == null or not is_instance_valid(view) or not view.is_inside_tree():
		return false
	_release_hidden_focus(_get_host_viewport(view))
	if deferred:
		var pref_ref: WeakRef = weakref(preferred) if preferred != null else null
		_focus_view_deferred.call_deferred(weakref(view), pref_ref)
		return true
	var target: Control = _resolve_view_target(view, preferred)
	if target != null:
		target.grab_focus()
		return true
	return false


## Opens a modal [Window], saves its triggering [Control], focuses `initial_focus`, and restores.
static func open_modal(
	dialog: Window,
	initial_focus: Control = null,
	fallback_focus: Control = null,
	popup_size: Vector2i = Vector2i.ZERO
) -> void:
	if dialog == null or not is_instance_valid(dialog) or not dialog.is_inside_tree():
		return
	var host_vp: Viewport = _get_host_viewport(dialog)
	var host_view: Node = dialog.get_parent()
	var trigger: Control = host_vp.gui_get_focus_owner() if host_vp != null else null
	var trigger_key: String = ""
	var trigger_role: String = ""
	if trigger != null:
		var meta_info: Dictionary = _extract_item_meta(trigger, host_view)
		trigger_key = str(meta_info.get("key", ""))
		trigger_role = str(meta_info.get("role", ""))
	dialog.set_meta(META_MODAL_TRIGGER, weakref(trigger) if trigger != null else null)
	dialog.set_meta(
		META_MODAL_FALLBACK, weakref(fallback_focus) if fallback_focus != null else null
	)
	dialog.set_meta(META_MODAL_TRIGGER_KEY, trigger_key)
	dialog.set_meta(META_MODAL_TRIGGER_ROLE, trigger_role)
	dialog.set_meta(META_MODAL_HOST_VIEW, weakref(host_view) if host_view != null else null)
	dialog.set_meta(META_MODAL_ACTIVE, true)
	_wire_modal_close_signals(dialog)
	_prepare_and_popup_modal(dialog, host_vp, popup_size)
	var init_ref: WeakRef = weakref(initial_focus) if initial_focus != null else null
	_focus_modal_initial.call_deferred(weakref(dialog), init_ref)


## Reopens a modal [Window] after validation failure while preserving original trigger metadata.
static func reopen_modal(
	dialog: Window,
	initial_focus: Control = null,
	popup_size: Vector2i = Vector2i.ZERO
) -> void:
	if dialog == null or not is_instance_valid(dialog) or not dialog.is_inside_tree():
		return
	var host_vp: Viewport = _get_host_viewport(dialog)
	dialog.set_meta(META_MODAL_ACTIVE, true)
	_wire_modal_close_signals(dialog)
	_prepare_and_popup_modal(dialog, host_vp, popup_size)
	var init_ref: WeakRef = weakref(initial_focus) if initial_focus != null else null
	_focus_modal_initial.call_deferred(weakref(dialog), init_ref)


## Binds Escape on a dropdown [ItemList] to hide it, consume the event, and focus `paired_input`.
static func wire_dropdown_list_escape(
	list: ItemList,
	paired_input: LineEdit,
	on_collapse: Callable = Callable()
) -> void:
	if list == null or not is_instance_valid(list):
		return
	if bool(list.get_meta(META_DROPDOWN_ESC_WIRED, false)):
		return
	list.set_meta(META_DROPDOWN_ESC_WIRED, true)
	var input_ref: WeakRef = weakref(paired_input) if paired_input != null else null
	list.gui_input.connect(
		_on_dropdown_list_gui_input.bind(weakref(list), input_ref, on_collapse)
	)


## Localizes `ok_button_text` (and `cancel_button_text` for [ConfirmationDialog]) via [Loc].
static func localize_dialog_buttons(
	dialog: AcceptDialog,
	ok_key: String,
	cancel_key: String = "cancel_btn"
) -> void:
	if dialog == null or not is_instance_valid(dialog):
		return
	if not ok_key.is_empty():
		dialog.ok_button_text = Loc.t(ok_key)
	if dialog is ConfirmationDialog and not cancel_key.is_empty():
		(dialog as ConfirmationDialog).cancel_button_text = Loc.t(cancel_key)


## Registers an array of [LineEdit] controls on `dialog` so Enter confirms the dialog.
static func register_dialog_line_edits(dialog: AcceptDialog, line_edits: Array) -> void:
	if dialog == null or not is_instance_valid(dialog):
		return
	for item_var: Variant in line_edits:
		if item_var is LineEdit:
			var le: LineEdit = item_var
			if is_instance_valid(le):
				dialog.register_text_enter(le)


## Tags a dynamic list [Control] with a stable `item_key` and optional `action_role`.
static func tag_list_control(ctrl: Control, item_key: String, action_role: String = "") -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	ctrl.set_meta(META_ITEM_KEY, item_key)
	if not action_role.is_empty():
		ctrl.set_meta(META_ACTION_ROLE, action_role)


## Captures the focused item key, role, and index inside `container` before `queue_free()`.
static func capture_list_focus(container: Node) -> Dictionary:
	if container == null or not is_instance_valid(container) or not container.is_inside_tree():
		return {"had_focus": false}
	var host_vp: Viewport = _get_host_viewport(container)
	var owner: Control = host_vp.gui_get_focus_owner() if host_vp != null else null
	if owner == null or not is_instance_valid(owner):
		return {"had_focus": false}
	if owner != container and not container.is_ancestor_of(owner):
		return {"had_focus": false}
	var info: Dictionary = _extract_item_meta(owner, container)
	var item_key: String = str(info.get("key", ""))
	var role: String = str(info.get("role", ""))
	var ordered_keys: Array[String] = []
	var grouped: Dictionary = {}
	_collect_tagged_controls(container, ordered_keys, grouped, false)
	var prev_idx: int = ordered_keys.find(item_key) if not item_key.is_empty() else -1
	return {
		"had_focus": true,
		"key": item_key,
		"role": role,
		"index": prev_idx
	}


## Restores keyboard focus after a dynamic list rebuild to the matching item, sibling, or fallback.
static func restore_list_focus(
	container: Node,
	state: Dictionary,
	fallback: Control = null
) -> bool:
	if not bool(state.get("had_focus", false)):
		return false
	if container == null or not is_instance_valid(container):
		return false
	var fb_ref: WeakRef = weakref(fallback) if fallback != null else null
	_restore_list_focus_deferred.call_deferred(weakref(container), state, fb_ref)
	return true


## Resolves and clamps the target modal size to 90% of `host_vp`, preserving original size metadata.
static func _resolve_modal_popup_size(
	dialog: Window,
	popup_size: Vector2i,
	host_vp: Viewport
) -> Vector2i:
	var base_size: Vector2i = popup_size
	if base_size.x <= 0 or base_size.y <= 0:
		if dialog.has_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE):
			var orig_var: Variant = dialog.get_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE)
			base_size = orig_var if orig_var is Vector2i else dialog.size
		else:
			base_size = dialog.size
			if base_size.x > 0 and base_size.y > 0:
				dialog.set_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE, base_size)
	elif not dialog.has_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE):
		dialog.set_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE, base_size)
	if base_size.x <= 0 or base_size.y <= 0:
		return Vector2i.ZERO
	if host_vp != null and is_instance_valid(host_vp):
		return UIFeedbackCls.compute_clamped_dialog_size(base_size, host_vp.get_visible_rect().size)
	return base_size


## Returns the viewport hosting `node` (parent viewport for sub-windows).
static func _get_host_viewport(node: Node) -> Viewport:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return null
	if node is Window:
		var parent_node: Node = node.get_parent()
		if parent_node != null and is_instance_valid(parent_node):
			return parent_node.get_viewport()
		var tree: SceneTree = node.get_tree()
		return tree.root if tree != null else null
	return node.get_viewport()


## Releases focus if the current viewport focus owner is hidden or queued for deletion.
static func _release_hidden_focus(vp: Viewport) -> void:
	if vp == null or not is_instance_valid(vp):
		return
	var owner: Control = vp.gui_get_focus_owner()
	if owner == null or not is_instance_valid(owner):
		return
	if _is_deleting(owner) or not owner.is_visible_in_tree():
		owner.release_focus()


## Returns true if `node` or any ancestor is queued for deletion.
static func _is_deleting(node: Node) -> bool:
	var cur: Node = node
	while cur != null and is_instance_valid(cur):
		if cur.is_queued_for_deletion():
			return true
		cur = cur.get_parent()
	return false


## Resolves the target focus [Control] for a view pane or tab.
static func _resolve_view_target(view: Node, preferred: Control) -> Control:
	if is_focusable(preferred):
		return preferred
	if view.has_method(&"get_preferred_focus_control"):
		var pref_var: Variant = view.call(&"get_preferred_focus_control")
		if pref_var is Control:
			var pref_ctrl: Control = pref_var
			if is_focusable(pref_ctrl):
				return pref_ctrl
	return find_first_focusable(view)


## Deferred worker transferring focus away from a disabled button to the first focusable fallback.
static func _apply_fallback_focus(btn_ref: WeakRef, fb_refs: Array[WeakRef]) -> void:
	var btn: Control = _deref_control(btn_ref)
	if btn != null and is_focusable(btn):
		return
	var target: Control = _resolve_fallback_control(fb_refs, btn)
	if is_focusable(target):
		target.grab_focus()
	elif btn != null and btn.has_focus():
		btn.release_focus()


## Deferred worker handing off focus for an async busy button and updating its fallback metadata.
static func _apply_async_busy_fallback(btn_ref: WeakRef, fb_refs: Array[WeakRef]) -> void:
	var btn: Control = _deref_control(btn_ref)
	if btn != null and is_focusable(btn):
		return
	var vp: Viewport = _get_host_viewport(btn) if btn != null else null
	var cur_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	if cur_owner != null and cur_owner != btn and is_focusable(cur_owner):
		if btn != null:
			_clear_async_busy_meta(btn)
		return
	var target: Control = _resolve_fallback_control(fb_refs, btn)
	if btn != null and btn.has_meta(META_ASYNC_RESTORE):
		btn.set_meta(META_ASYNC_FALLBACK, weakref(target) if target != null else null)
	if is_focusable(target):
		target.grab_focus()
	elif btn != null and btn.has_focus():
		btn.release_focus()


## Deferred worker restoring focus to a re-enabled async button if focus stayed on fallback.
static func _restore_async_busy_focus(btn_ref: WeakRef, fb_ref: WeakRef) -> void:
	var btn: Control = _deref_control(btn_ref)
	if not is_focusable(btn):
		return
	if _can_restore_async_focus(btn, fb_ref):
		btn.grab_focus()


## Returns true if viewport focus is stranded, on `btn`, or still on the recorded fallback control.
static func _can_restore_async_focus(btn: Control, fb_ref: WeakRef) -> bool:
	var vp: Viewport = _get_host_viewport(btn)
	if vp == null:
		return false
	var cur_owner: Control = vp.gui_get_focus_owner()
	if cur_owner == null or cur_owner == btn or not is_focusable(cur_owner):
		return true
	var saved_fb: Control = _deref_control(fb_ref)
	return saved_fb != null and cur_owner == saved_fb


## Removes async busy focus tracking metadata from `btn`.
static func _clear_async_busy_meta(btn: Control) -> void:
	if btn.has_meta(META_ASYNC_RESTORE):
		btn.remove_meta(META_ASYNC_RESTORE)
	if btn.has_meta(META_ASYNC_FALLBACK):
		btn.remove_meta(META_ASYNC_FALLBACK)


## Converts an array of candidate fallback nodes into [WeakRef] instances.
static func _to_weak_refs(nodes: Array) -> Array[WeakRef]:
	var refs: Array[WeakRef] = []
	for item_var: Variant in nodes:
		if item_var is Node:
			var fb_node: Node = item_var
			if is_instance_valid(fb_node):
				refs.append(weakref(fb_node))
	return refs


## Resolves the first focusable [Control] from an ordered list of controls, containers, or WeakRefs.
static func _resolve_fallback_control(fallbacks: Array, exclude: Control = null) -> Control:
	for item_var: Variant in fallbacks:
		var node: Node = null
		if item_var is WeakRef:
			var ref_obj: Variant = (item_var as WeakRef).get_ref()
			if ref_obj is Node:
				node = ref_obj
		elif item_var is Node:
			node = item_var
		if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node == exclude:
			continue
		if node is Control:
			var ctrl: Control = node
			if is_focusable(ctrl):
				return ctrl
		var nested: Control = find_first_focusable(node)
		if nested != null and nested != exclude:
			return nested
	return null


## Deferred worker applying focus to a [WeakRef]-guarded [Control].
static func _apply_focus(ctrl_ref: WeakRef) -> void:
	var ctrl: Control = _deref_control(ctrl_ref)
	if is_focusable(ctrl):
		ctrl.grab_focus()


## Deferred worker focusing a view pane after layout and visibility updates complete.
static func _focus_view_deferred(view_ref: WeakRef, pref_ref: WeakRef) -> void:
	if view_ref == null:
		return
	var view_var: Variant = view_ref.get_ref()
	if not (view_var is Node):
		return
	var view: Node = view_var
	if not is_instance_valid(view) or not view.is_inside_tree():
		return
	if view is CanvasItem:
		var ci: CanvasItem = view
		if not ci.is_visible_in_tree():
			return
	var target: Control = _resolve_view_target(view, _deref_control(pref_ref))
	if target != null:
		target.grab_focus()


## Deferred worker focusing a modal's initial input or primary action button after popup.
static func _focus_modal_initial(dialog_ref: WeakRef, init_ref: WeakRef) -> void:
	var dialog: Window = _deref_window(dialog_ref)
	if dialog == null or not dialog.visible:
		return
	var target: Control = _deref_control(init_ref)
	if not is_focusable(target):
		target = _find_modal_default_focus(dialog)
	if is_focusable(target):
		target.grab_focus()


## Resolves a sensible default focus control inside `dialog` when none was explicitly provided.
static func _find_modal_default_focus(dialog: Window) -> Control:
	if dialog is FileDialog:
		var fd: FileDialog = dialog
		var le: LineEdit = fd.get_line_edit()
		if is_focusable(le):
			return le
	if dialog is AcceptDialog:
		var ad: AcceptDialog = dialog
		var ok_btn: Button = ad.get_ok_button()
		if is_focusable(ok_btn):
			return ok_btn
	return find_first_focusable(dialog)


## Connects close signals once on `dialog` (including AcceptDialog and native FileDialog signals).
static func _wire_modal_close_signals(dialog: Window) -> void:
	if bool(dialog.get_meta(META_MODAL_WIRED, false)):
		return
	dialog.set_meta(META_MODAL_WIRED, true)
	var d_ref: WeakRef = weakref(dialog)
	dialog.visibility_changed.connect(_on_modal_visibility_changed.bind(d_ref))
	if dialog is AcceptDialog:
		var ad: AcceptDialog = dialog
		ad.confirmed.connect(_on_modal_closed.bind(d_ref))
		ad.canceled.connect(_on_modal_closed.bind(d_ref))
	if dialog is FileDialog:
		var fd: FileDialog = dialog
		fd.file_selected.connect(_on_modal_closed_arg.bind(d_ref))
		fd.files_selected.connect(_on_modal_closed_arg.bind(d_ref))
		fd.dir_selected.connect(_on_modal_closed_arg.bind(d_ref))


## Restores focus to the triggering control (or fallback) when a tracked modal hides.
static func _on_modal_visibility_changed(dialog_ref: WeakRef) -> void:
	var dialog: Window = _deref_window(dialog_ref)
	if dialog == null or dialog.visible:
		return
	_on_modal_closed(dialog_ref)


## Adapter for 1-argument FileDialog selection signals forwarding to `_on_modal_closed`.
static func _on_modal_closed_arg(_unused: Variant, dialog_ref: WeakRef) -> void:
	_on_modal_closed(dialog_ref)


## Idempotently schedules focus restoration once per modal open/close cycle.
static func _on_modal_closed(dialog_ref: WeakRef) -> void:
	var dialog: Window = _deref_window(dialog_ref)
	if dialog == null:
		return
	if dialog.visible and not (dialog is FileDialog):
		return
	if not bool(dialog.get_meta(META_MODAL_ACTIVE, false)):
		return
	dialog.set_meta(META_MODAL_ACTIVE, false)
	var trig_var: Variant = (
		dialog.get_meta(META_MODAL_TRIGGER) if dialog.has_meta(META_MODAL_TRIGGER) else null
	)
	var fb_var: Variant = (
		dialog.get_meta(META_MODAL_FALLBACK) if dialog.has_meta(META_MODAL_FALLBACK) else null
	)
	var host_var: Variant = (
		dialog.get_meta(META_MODAL_HOST_VIEW) if dialog.has_meta(META_MODAL_HOST_VIEW) else null
	)
	var trig_ref: WeakRef = trig_var if trig_var is WeakRef else null
	var fb_ref: WeakRef = fb_var if fb_var is WeakRef else null
	var host_ref: WeakRef = host_var if host_var is WeakRef else null
	var trig_key: String = str(dialog.get_meta(META_MODAL_TRIGGER_KEY, ""))
	var trig_role: String = str(dialog.get_meta(META_MODAL_TRIGGER_ROLE, ""))
	var host_vp: Viewport = _get_host_viewport(dialog)
	var vp_ref: WeakRef = weakref(host_vp) if host_vp != null else null
	_restore_modal_focus_deferred.call_deferred(
		trig_ref, fb_ref, vp_ref, host_ref, trig_key, trig_role, dialog_ref
	)


## Deferred worker restoring focus after modal close without clobbering rebuilt list focus.
static func _restore_modal_focus_deferred(
	trig_ref: WeakRef,
	fb_ref: WeakRef,
	vp_ref: WeakRef,
	host_view_ref: WeakRef = null,
	trigger_key: String = "",
	trigger_role: String = "",
	dialog_ref: WeakRef = null
) -> void:
	var active_dialog: Window = _deref_window(dialog_ref)
	if active_dialog != null and bool(active_dialog.get_meta(META_MODAL_ACTIVE, false)):
		return
	var trigger: Control = _deref_control(trig_ref)
	if is_focusable(trigger):
		trigger.grab_focus()
		return
	if trigger != null and trigger.has_meta(META_ASYNC_RESTORE):
		return
	if _viewport_has_valid_focus(vp_ref):
		return
	var host_view: Node = _deref_node(host_view_ref)
	var host_visible: bool = _is_host_view_visible(host_view)
	if host_visible:
		var rebuilt: Control = _find_rebuilt_tagged_control(host_view, trigger_key, trigger_role)
		if is_focusable(rebuilt):
			rebuilt.grab_focus()
			return
	var fallback: Control = _deref_control(fb_ref)
	if is_focusable(fallback):
		fallback.grab_focus()
		return
	if host_visible:
		var view_target: Control = _resolve_view_target(host_view, null)
		if is_focusable(view_target):
			view_target.grab_focus()


## Enables text autowrap on text-bearing dialogs, clamps size to viewport, and opens `dialog`.
static func _prepare_and_popup_modal(
	dialog: Window,
	host_vp: Viewport,
	popup_size: Vector2i
) -> void:
	if dialog is AcceptDialog and not (dialog is FileDialog):
		var ad: AcceptDialog = dialog
		if not ad.dialog_text.strip_edges().is_empty() and not ad.dialog_autowrap:
			ad.dialog_autowrap = true
			var lbl: Label = ad.get_label()
			if lbl != null:
				lbl.update_minimum_size()
			ad.child_controls_changed()
	var clamped: Vector2i = _resolve_modal_popup_size(dialog, popup_size, host_vp)
	_clamp_modal_min_size(dialog, clamped, host_vp)
	if DisplayServer.get_name() == "headless":
		if clamped.x > 0 and clamped.y > 0:
			dialog.size = clamped
		dialog.visible = true
	elif clamped.x > 0 and clamped.y > 0:
		dialog.popup_centered(clamped)
	else:
		dialog.popup_centered()


## Clamps `dialog.min_size` against `clamped` while storing original minimum size in metadata.
static func _clamp_modal_min_size(
	dialog: Window,
	clamped: Vector2i,
	host_vp: Viewport
) -> void:
	if not dialog.has_meta(META_MODAL_ORIG_MIN_SIZE):
		dialog.set_meta(META_MODAL_ORIG_MIN_SIZE, dialog.min_size)
	var orig_var: Variant = dialog.get_meta(META_MODAL_ORIG_MIN_SIZE, dialog.min_size)
	var orig_min: Vector2i = orig_var if orig_var is Vector2i else dialog.min_size
	if clamped.x > 0 and clamped.y > 0:
		dialog.min_size = Vector2i(mini(orig_min.x, clamped.x), mini(orig_min.y, clamped.y))
	elif host_vp != null and is_instance_valid(host_vp) and (orig_min.x > 0 or orig_min.y > 0):
		var cap: Vector2i = UIFeedbackCls.compute_clamped_dialog_size(
			orig_min, host_vp.get_visible_rect().size
		)
		dialog.min_size = Vector2i(mini(orig_min.x, cap.x), mini(orig_min.y, cap.y))


## Collapses a dropdown [ItemList] on Escape, accepts the event, and focuses its paired [LineEdit].
static func _on_dropdown_list_gui_input(
	event: InputEvent,
	list_ref: WeakRef,
	input_ref: WeakRef,
	on_collapse: Callable
) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.keycode != KEY_ESCAPE:
		return
	var list_ctrl: Control = _deref_control(list_ref)
	if not (list_ctrl is ItemList) or not list_ctrl.visible:
		return
	list_ctrl.visible = false
	if on_collapse.is_valid():
		on_collapse.call()
	list_ctrl.accept_event()
	var input_ctrl: Control = _deref_control(input_ref)
	if is_focusable(input_ctrl):
		input_ctrl.grab_focus()


## Returns true when `host_view` is non-null, in-tree, and visible if it is a [CanvasItem].
static func _is_host_view_visible(host_view: Node) -> bool:
	if host_view == null or not is_instance_valid(host_view) or not host_view.is_inside_tree():
		return false
	if host_view is CanvasItem:
		return (host_view as CanvasItem).is_visible_in_tree()
	return true


## Finds a live focusable rebuilt control in `host_view` matching `item_key` and `role`.
static func _find_rebuilt_tagged_control(
	host_view: Node,
	item_key: String,
	role: String
) -> Control:
	if host_view == null or item_key.is_empty():
		return null
	var ordered_keys: Array[String] = []
	var grouped: Dictionary = {}
	_collect_tagged_controls(host_view, ordered_keys, grouped, true)
	if not grouped.has(item_key):
		return null
	return _pick_control_by_role(grouped.get(item_key), role)


## Safely dereferences a [WeakRef] to a live in-tree [Node], or returns `null`.
static func _deref_node(ref: WeakRef) -> Node:
	if ref == null:
		return null
	var obj_var: Variant = ref.get_ref()
	if obj_var is Node:
		var node: Node = obj_var
		if is_instance_valid(node) and node.is_inside_tree():
			return node
	return null


## Deferred worker restoring focus inside a rebuilt dynamic list container.
static func _restore_list_focus_deferred(
	container_ref: WeakRef,
	state: Dictionary,
	fb_ref: WeakRef
) -> void:
	if container_ref == null:
		return
	var cont_var: Variant = container_ref.get_ref()
	if not (cont_var is Node):
		return
	var container: Node = cont_var
	if not is_instance_valid(container) or not container.is_inside_tree():
		return
	var ordered_keys: Array[String] = []
	var grouped: Dictionary = {}
	_collect_tagged_controls(container, ordered_keys, grouped, true)
	var target: Control = _pick_list_target(
		ordered_keys, grouped, str(state.get("key", "")),
		str(state.get("role", "")), int(state.get("index", -1))
	)
	if target == null:
		var fb: Control = _deref_control(fb_ref)
		target = fb if is_focusable(fb) else find_first_focusable(container)
	if is_focusable(target):
		target.grab_focus()


## Selects the best focus target from `grouped` by exact key+role, same key, or adjacent row.
static func _pick_list_target(
	ordered_keys: Array[String],
	grouped: Dictionary,
	item_key: String,
	role: String,
	prev_idx: int
) -> Control:
	if ordered_keys.is_empty():
		return null
	if not item_key.is_empty() and grouped.has(item_key):
		var exact: Control = _pick_control_by_role(grouped.get(item_key), role)
		if exact != null:
			return exact
	var adj_idx: int = clampi(prev_idx, 0, ordered_keys.size() - 1) if prev_idx >= 0 else 0
	var adj_key: String = ordered_keys[adj_idx]
	return _pick_control_by_role(grouped.get(adj_key), role)


## Picks the control matching `role` from a group array, or the first focusable control.
static func _pick_control_by_role(group_var: Variant, role: String) -> Control:
	if not (group_var is Array):
		return null
	var group: Array = group_var
	var first_ctrl: Control = null
	for item_var: Variant in group:
		if not (item_var is Control):
			continue
		var ctrl: Control = item_var
		if not is_focusable(ctrl):
			continue
		if first_ctrl == null:
			first_ctrl = ctrl
		if not role.is_empty() and str(ctrl.get_meta(META_ACTION_ROLE, "")) == role:
			return ctrl
	return first_ctrl


## Walks up from `ctrl` to `stop_at` to find item key and action role metadata.
static func _extract_item_meta(ctrl: Node, stop_at: Node) -> Dictionary:
	var item_key: String = ""
	var role: String = ""
	var cur: Node = ctrl
	while cur != null and is_instance_valid(cur):
		if role.is_empty() and cur.has_meta(META_ACTION_ROLE):
			role = str(cur.get_meta(META_ACTION_ROLE, ""))
		if item_key.is_empty() and cur.has_meta(META_ITEM_KEY):
			item_key = str(cur.get_meta(META_ITEM_KEY, ""))
		if cur == stop_at or (not item_key.is_empty() and not role.is_empty()):
			break
		cur = cur.get_parent()
	return {"key": item_key, "role": role}


## Collects tagged controls under `node` in tree order into `ordered_keys` and `grouped`.
static func _collect_tagged_controls(
	node: Node,
	ordered_keys: Array[String],
	grouped: Dictionary,
	require_focusable: bool
) -> void:
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return
	if node is Control:
		var ctrl: Control = node
		if ctrl.has_meta(META_ITEM_KEY):
			if not require_focusable or is_focusable(ctrl):
				var key: String = str(ctrl.get_meta(META_ITEM_KEY, ""))
				if not key.is_empty():
					if not grouped.has(key):
						ordered_keys.append(key)
						grouped[key] = []
					var arr_var: Variant = grouped.get(key)
					if arr_var is Array:
						var arr: Array = arr_var
						arr.append(ctrl)
	for child: Node in node.get_children():
		_collect_tagged_controls(child, ordered_keys, grouped, require_focusable)


## Safely dereferences a [WeakRef] to a live [Control], or returns `null`.
static func _deref_control(ref: WeakRef) -> Control:
	if ref == null:
		return null
	var obj_var: Variant = ref.get_ref()
	if obj_var is Control:
		var ctrl: Control = obj_var
		if is_instance_valid(ctrl):
			return ctrl
	return null


## Safely dereferences a [WeakRef] to a live [Window], or returns `null`.
static func _deref_window(ref: WeakRef) -> Window:
	if ref == null:
		return null
	var obj_var: Variant = ref.get_ref()
	if obj_var is Window:
		var win: Window = obj_var
		if is_instance_valid(win) and win.is_inside_tree():
			return win
	return null


## Returns true if the viewport referenced by `vp_ref` already has a valid visible focus owner.
static func _viewport_has_valid_focus(vp_ref: WeakRef) -> bool:
	if vp_ref == null:
		return false
	var vp_var: Variant = vp_ref.get_ref()
	if not (vp_var is Viewport):
		return false
	var vp: Viewport = vp_var
	if not is_instance_valid(vp):
		return false
	return is_focusable(vp.gui_get_focus_owner())
