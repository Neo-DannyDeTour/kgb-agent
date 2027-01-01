## Headless verification suite for Reference Board keyboard workflow, menus, and focus.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const RefCanvasCls = preload("res://scripts/ui/ref_canvas.gd")
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

var _started: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_async_suite()
	return false


func _run_async_suite() -> void:
	print("=== Ref Board Keyboard Workflow Checks ===")
	await _test_eager_focus_and_hydration()
	await _test_space_selection_grouping_and_nudge()
	await _test_shift_arrow_explicit_size_persistence()
	await _test_keyboard_context_menu_and_clamping()
	await _test_duplicate_and_delete_focus_restoration()
	await _test_arrow_nudge_burst_debounced_save()
	await _test_nudge_debounce_lifecycle_flush_and_cancel()
	await _test_group_box_focus_selection_and_title_edit()
	await _test_group_create_nudge_resize_and_delete_focus()
	await _test_group_nudge_burst_debounced_save()
	print("=== Ref Board Keyboard Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)


func _make_key_event(
	keycode: Key,
	pressed: bool = true,
	shift_held: bool = false,
	ctrl_held: bool = false,
	echo: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = pressed
	ev.shift_pressed = shift_held
	ev.ctrl_pressed = ctrl_held
	ev.echo = echo
	return ev


func _create_tab_with_cards(card_specs: Array) -> Dictionary:
	root.size = Vector2i(1280, 720)
	var ds: Node = root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "KbdTest", "Ch 1", 1, 2, 2, ""
	)
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	ch0["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": card_specs,
		"media_refs": [],
		"groups": []
	}
	tab.set(&"_project", proj)
	tab.call(&"_rebuild_canvas", true)
	return {"tab": tab, "proj": proj, "ch0": ch0, "ds": ds, "prev_active_id": prev_active_id}


func _destroy_tab(ctx: Dictionary) -> void:
	var tab: Control = ctx.get("tab") as Control
	if tab != null and is_instance_valid(tab):
		if tab.get_parent() == root:
			root.remove_child(tab)
		tab.free()
	var ds: Node = ctx.get("ds") as Node
	if ds != null:
		ds.set(&"active_project_id", str(ctx.get("prev_active_id", "")))


func _test_eager_focus_and_hydration() -> void:
	var card_res: Resource = ResourceLoader.load("res://scripts/ui/ref_image_card.gd")
	var card_script: GDScript = card_res as GDScript
	var card: PanelContainer = card_script.new() as PanelContainer
	root.add_child(card)
	card.call(
		&"setup", "ch_1", "img_eager", "", "Unhydrated",
		Vector2(20.0, 20.0), Vector2(220.0, 160.0), func() -> float: return 1.0
	)
	_check(
		not bool(card.call(&"is_ui_hydrated")) and card.focus_mode == Control.FOCUS_ALL,
		"Unhydrated RefImageCard has focus_mode == FOCUS_ALL immediately after setup()"
	)
	var focus_hits: Array[int] = [0]
	card.connect(&"card_focused", func(_cid: String) -> void: focus_hits[0] += 1)
	card.grab_focus()
	_check(
		card.has_focus() and focus_hits[0] == 1,
		"Unhydrated RefImageCard receives focus and emits card_focused once"
	)
	card.release_focus()
	card.call(&"hydrate_ui")
	card.grab_focus()
	_check(
		bool(card.call(&"is_ui_hydrated")) and focus_hits[0] == 2,
		"Lazy hydrate_ui() does not double-connect focus_entered/focus_exited"
	)
	root.remove_child(card)
	card.free()
	await process_frame


func _test_space_selection_grouping_and_nudge() -> void:
	var ctx: Dictionary = _create_tab_with_cards([
		{"id": "img_1", "path": "", "label": "A", "x": 100.0, "y": 100.0, "w": 200.0, "h": 150.0},
		{"id": "img_2", "path": "", "label": "B", "x": 360.0, "y": 100.0, "w": 200.0, "h": 150.0}
	])
	var tab: Control = ctx["tab"] as Control
	var ch0: Dictionary = ctx["ch0"]
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control
	var c2: Control = cards_map.get("ch_1::img_2") as Control

	c1.grab_focus()
	c1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	var sel: Dictionary = tab.get(&"_selected_cards") as Dictionary
	_check(
		sel.has("ch_1::img_1") and bool(c1.get(&"is_selected")),
		"Space on focused card selects it in _selected_cards and updates visuals"
	)

	c1._gui_input(_make_key_event(KEY_SPACE, true, false, false, true))
	_check(
		sel.has("ch_1::img_1"),
		"Space key echo does not toggle selection (preserves Space+drag gesture)"
	)

	c1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	_check(
		not sel.has("ch_1::img_1") and not bool(c1.get(&"is_selected")),
		"Second Space press toggles card back off in _selected_cards"
	)

	c1._gui_input(_make_key_event(KEY_SPACE, true, true, false, false))
	c2.grab_focus()
	c2._gui_input(_make_key_event(KEY_SPACE, true, true, false, false))
	_check(
		sel.size() == 2 and sel.has("ch_1::img_1") and sel.has("ch_1::img_2"),
		"Shift+Space adds multiple focused cards into _selected_cards"
	)

	var c1_before: Vector2 = c1.position
	var c2_before: Vector2 = c2.position
	c2._gui_input(_make_key_event(KEY_RIGHT, true, false, false, false))
	var rb: Dictionary = ch0["ref_board"]
	var imgs: Array = rb["images"]
	var d0: Dictionary = imgs[0]
	var d1: Dictionary = imgs[1]
	_check(
		c1.position.is_equal_approx(c1_before + Vector2(16.0, 0.0))
		and c2.position.is_equal_approx(c2_before + Vector2(16.0, 0.0))
		and is_equal_approx(float(d0.get("x", 0.0)), 116.0)
		and is_equal_approx(float(d1.get("x", 0.0)), 376.0),
		"Arrow nudge on selected card moves and persists all selected sibling cards"
	)

	tab._unhandled_input(_make_key_event(KEY_C, true, false, false, false))
	var grps_map: Dictionary = tab.get(&"_groups_by_key") as Dictionary
	_check(
		grps_map.size() == 1,
		"Pressing C creates a RefGroupBox around keyboard-selected cards"
	)

	var edit: LineEdit = LineEdit.new()
	tab.add_child(edit)
	edit.grab_focus()
	tab._unhandled_input(_make_key_event(KEY_C, true, false, false, false))
	_check(
		grps_map.size() == 1,
		"LineEdit focus prevents RefBoardTab._unhandled_input from intercepting typing shortcuts"
	)
	tab.remove_child(edit)
	edit.free()

	_destroy_tab(ctx)
	await process_frame


func _test_shift_arrow_explicit_size_persistence() -> void:
	var card_res: Resource = ResourceLoader.load("res://scripts/ui/ref_image_card.gd")
	var card_script: GDScript = card_res as GDScript
	var card: PanelContainer = card_script.new() as PanelContainer
	root.add_child(card)
	card.call(
		&"setup", "ch_1", "img_sz", "", "AutoSized",
		Vector2(0.0, 0.0), Vector2.ZERO, func() -> float: return 1.0
	)
	_check(
		not bool(card.get(&"_has_explicit_size")),
		"Card with Vector2.ZERO initial size starts with _has_explicit_size == false"
	)
	card.grab_focus()
	var size_before: Vector2 = card.size
	card._gui_input(_make_key_event(KEY_RIGHT, true, true, false, false))
	card._gui_input(_make_key_event(KEY_DOWN, true, true, false, false))
	var resized: Vector2 = card.size
	_check(
		bool(card.get(&"_has_explicit_size"))
		and resized.is_equal_approx(size_before + Vector2(16.0, 16.0)),
		"Shift+Arrow sets _has_explicit_size = true and updates card size"
	)

	var tiny_img: Image = Image.create(64, 32, false, Image.FORMAT_RGBA8)
	tiny_img.fill(Color(0.3, 0.5, 0.8, 1.0))
	var tex: ImageTexture = ImageTexture.create_from_image(tiny_img)
	card.call(&"apply_loaded_texture", tex, 2.0, 123)
	_check(
		card.size.is_equal_approx(resized),
		"apply_loaded_texture() preserves keyboard-resized dimensions"
	)

	card.call(&"apply_missing_state")
	_check(
		card.size.is_equal_approx(resized),
		"apply_missing_state() preserves keyboard-resized dimensions"
	)
	root.remove_child(card)
	card.free()
	await process_frame


func _test_keyboard_context_menu_and_clamping() -> void:
	var ctx: Dictionary = _create_tab_with_cards([
		{"id": "img_1", "path": "", "label": "Off", "x": 2500.0, "y": -500.0, "w": 200.0, "h": 150.0}
	])
	await process_frame
	var tab: Control = ctx["tab"] as Control
	var canvas: RefCanvasCls = tab.get(&"_canvas") as RefCanvasCls
	var menu: PopupMenu = tab.get(&"_context_menu") as PopupMenu
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control

	var canvas_ctx_count: Array[int] = [0]
	var last_screen: Array[Vector2] = [Vector2.ZERO]
	canvas.context_menu_requested.connect(func(sp: Vector2, _wp: Vector2) -> void:
		canvas_ctx_count[0] += 1
		last_screen[0] = sp
	)

	canvas.grab_focus()
	canvas._gui_input(_make_key_event(KEY_MENU, true, false, false, false))
	_check(
		canvas_ctx_count[0] == 1
		and last_screen[0].is_equal_approx(canvas.size * 0.5)
		and menu.item_count >= 6,
		"KEY_MENU on focused RefCanvas emits context_menu_requested at center and populates menu"
	)
	menu.hide()

	canvas._gui_input(_make_key_event(KEY_F10, true, true, false, false))
	_check(
		canvas_ctx_count[0] == 2,
		"Shift+F10 on focused RefCanvas emits context_menu_requested"
	)
	menu.hide()

	c1.grab_focus()
	c1._gui_input(_make_key_event(KEY_F10, true, true, false, false))
	var canvas_rect: Rect2 = canvas.get_global_rect()
	var win_off: Vector2i = (
		Vector2i.ZERO if root.is_embedding_subwindows() else root.position
	)
	var menu_pos: Vector2 = Vector2(menu.position - win_off)
	var dup_idx: int = menu.get_item_index(3)
	var del_idx: int = menu.get_item_index(4)
	var grp_idx: int = menu.get_item_index(2)
	_check(
		menu_pos.x >= canvas_rect.position.x - 1.0
		and menu_pos.x <= canvas_rect.end.x + 1.0
		and menu_pos.y >= canvas_rect.position.y - 1.0
		and menu_pos.y <= canvas_rect.end.y + 1.0,
		"Keyboard context menu on offscreen card clamps coordinates within visible canvas bounds"
	)
	_check(
		not menu.is_item_disabled(dup_idx)
		and not menu.is_item_disabled(del_idx)
		and menu.is_item_disabled(grp_idx),
		"Card keyboard context menu sets valid enabled states (Duplicate/Delete enabled, Group disabled)"
	)
	menu.hide()

	c1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	c1._gui_input(_make_key_event(KEY_MENU, true, false, false, false))
	_check(
		not menu.is_item_disabled(menu.get_item_index(2)),
		"KEY_MENU on Space-selected card enables Group Selected menu item"
	)
	menu.hide()

	_destroy_tab(ctx)
	await process_frame


func _test_duplicate_and_delete_focus_restoration() -> void:
	var ctx: Dictionary = _create_tab_with_cards([
		{"id": "img_1", "path": "", "label": "A", "x": 100.0, "y": 100.0, "w": 200.0, "h": 150.0},
		{"id": "img_2", "path": "", "label": "B", "x": 360.0, "y": 100.0, "w": 200.0, "h": 150.0}
	])
	var tab: Control = ctx["tab"] as Control
	var canvas: Control = tab.get(&"_canvas") as Control
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control

	c1.grab_focus()
	var dup_ok: bool = bool(tab.call(&"_duplicate_selected_cards"))
	await process_frame
	var dup_id: String = str(tab.get(&"_focused_card_id"))
	var cards_after_dup: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var dup_card: Control = cards_after_dup.get("ch_1::%s" % dup_id) as Control
	_check(
		dup_ok and dup_card != null and root.gui_get_focus_owner() == dup_card,
		"Duplicating focused card restores keyboard focus to the newly duplicated card"
	)

	# Delete the newly focused duplicate via _on_card_deleted -> should focus adjacent remaining card.
	tab.call(&"_on_card_deleted", "ch_1", dup_id)
	await process_frame
	var owner_after_single_del: Control = root.gui_get_focus_owner()
	_check(
		owner_after_single_del != null and owner_after_single_del != canvas
		and str(owner_after_single_del.get(&"card_id")) == "img_2",
		"Deleting focused card via _on_card_deleted moves focus to adjacent remaining card"
	)

	# Delete img_2 via _delete_selected_items -> should move focus to remaining img_1.
	var del1_ok: bool = bool(tab.call(&"_delete_selected_items"))
	await process_frame
	var owner_after_sel_del: Control = root.gui_get_focus_owner()
	_check(
		del1_ok and owner_after_sel_del != null
		and str(owner_after_sel_del.get(&"card_id")) == "img_1",
		"Deleting focused card via _delete_selected_items moves focus to remaining card"
	)

	# Delete last remaining card img_1 -> should move focus to _canvas.
	var del2_ok: bool = bool(tab.call(&"_delete_selected_items"))
	await process_frame
	_check(
		del2_ok and root.gui_get_focus_owner() == canvas,
		"Deleting the last card restores keyboard focus to _canvas"
	)

	_destroy_tab(ctx)
	await process_frame


func _create_saved_tab_with_cards(card_specs: Array) -> Dictionary:
	root.size = Vector2i(1280, 720)
	var ds: Node = root.get_node("DataStore")
	var ev_bus: Node = root.get_node("Events")
	var prev_active_id: String = str(ds.get(&"active_project_id"))
	var proj: Dictionary = ds.call(&"create_project", "KbdDebounceTest", 1, 2, 2, "", "Ch 1")
	var pid: String = str(proj.get("id", ""))
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	ch0["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": card_specs,
		"media_refs": [],
		"groups": []
	}
	ds.call(&"save_project", pid, proj, "", "")
	ds.call(&"set_active_project", pid)
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	return {
		"tab": tab,
		"pid": pid,
		"ds": ds,
		"ev_bus": ev_bus,
		"prev_active_id": prev_active_id
	}


func _destroy_saved_tab(ctx: Dictionary) -> void:
	var tab: Control = ctx.get("tab") as Control
	if tab != null and is_instance_valid(tab):
		if tab.get_parent() == root:
			root.remove_child(tab)
		tab.free()
	var ds: Node = ctx.get("ds") as Node
	var pid: String = str(ctx.get("pid", ""))
	if ds != null:
		ds.call(&"set_active_project", str(ctx.get("prev_active_id", "")))
		if not pid.is_empty():
			ds.call(&"delete_project", pid)
		var hist_mgr: RefCounted = ds.get(&"history") as RefCounted
		if hist_mgr != null:
			hist_mgr.call(&"flush")


func _get_saved_card_x(ds: Node, pid: String, card_id: String) -> float:
	var reloaded: Dictionary = ds.call(&"load_project", pid) as Dictionary
	var chs: Array = reloaded.get("chapters", []) as Array
	if chs.is_empty():
		return -1.0
	var ch0: Dictionary = chs[0] as Dictionary
	var rb: Dictionary = ch0.get("ref_board", {}) as Dictionary
	var imgs: Array = rb.get("images", []) as Array
	for item_var: Variant in imgs:
		if item_var is Dictionary:
			var d: Dictionary = item_var
			if str(d.get("id", "")) == card_id:
				return float(d.get("x", -1.0))
	return -1.0


func _test_arrow_nudge_burst_debounced_save() -> void:
	var icon_path: String = ProjectSettings.globalize_path("res://icon.png")
	var ctx: Dictionary = _create_saved_tab_with_cards([
		{
			"id": "img_1",
			"path": icon_path,
			"label": "A",
			"x": 100.0,
			"y": 100.0,
			"w": 200.0,
			"h": 150.0
		}
	])
	await process_frame
	var tab: Control = ctx["tab"] as Control
	var ds: Node = ctx["ds"] as Node
	var ev_bus: Node = ctx["ev_bus"] as Node
	var pid: String = str(ctx["pid"])
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control
	var timer: Timer = tab.get(&"_card_save_timer") as Timer
	var hist_mgr: RefCounted = ds.get(&"history") as RefCounted
	var seq_before: int = int(hist_mgr.get(&"_next_seq"))

	var saved_count: Array[int] = [0]
	var hist_count: Array[int] = [0]
	var on_saved: Callable = func(saved_pid: String) -> void:
		if saved_pid == pid:
			saved_count[0] += 1
	var on_hist: Callable = func(hist_pid: String) -> void:
		if hist_pid == pid:
			hist_count[0] += 1
	ev_bus.connect(&"project_saved", on_saved)
	ev_bus.connect(&"history_changed", on_hist)

	c1.grab_focus()
	for i: int in range(60):
		c1._gui_input(_make_key_event(KEY_RIGHT, true, false, false, i > 0))

	var proj_dict: Dictionary = tab.get(&"_project") as Dictionary
	var chs_mem: Array = proj_dict["chapters"]
	var ch0_mem: Dictionary = chs_mem[0]
	var rb_mem: Dictionary = ch0_mem["ref_board"]
	var imgs_mem: Array = rb_mem["images"]
	var d0_mem: Dictionary = imgs_mem[0]
	_check(
		saved_count[0] == 0 and hist_count[0] == 0
		and bool(tab.get(&"_pending_card_save")) and not timer.is_stopped(),
		"60 rapid KEY_RIGHT nudges emit 0 project_saved events during burst and arm debounce timer"
	)
	_check(
		is_equal_approx(c1.position.x, 1060.0)
		and is_equal_approx(float(d0_mem.get("x", 0.0)), 1060.0),
		"In-memory card position and _project coordinates update immediately during nudge burst"
	)

	await timer.timeout
	await process_frame
	var seq_after: int = int(hist_mgr.get(&"_next_seq"))
	var saved_x: float = _get_saved_card_x(ds, pid, "img_1")
	_check(
		saved_count[0] == 1 and hist_count[0] == 1 and (seq_after - seq_before) == 1
		and not bool(tab.get(&"_pending_card_save")) and is_equal_approx(saved_x, 1060.0),
		"Debounce timeout persists 1 project save and 1 undo snapshot with final nudged position"
	)

	ev_bus.disconnect(&"project_saved", on_saved)
	ev_bus.disconnect(&"history_changed", on_hist)
	_destroy_saved_tab(ctx)
	await process_frame


func _test_nudge_debounce_lifecycle_flush_and_cancel() -> void:
	var icon_path: String = ProjectSettings.globalize_path("res://icon.png")
	var ctx: Dictionary = _create_saved_tab_with_cards([
		{
			"id": "img_1",
			"path": icon_path,
			"label": "A",
			"x": 100.0,
			"y": 100.0,
			"w": 200.0,
			"h": 150.0
		}
	])
	await process_frame
	var tab: Control = ctx["tab"] as Control
	var ds: Node = ctx["ds"] as Node
	var ev_bus: Node = ctx["ev_bus"] as Node
	var pid: String = str(ctx["pid"])
	var timer: Timer = tab.get(&"_card_save_timer") as Timer

	var saved_count: Array[int] = [0]
	var on_saved: Callable = func(saved_pid: String) -> void:
		if saved_pid == pid:
			saved_count[0] += 1
	ev_bus.connect(&"project_saved", on_saved)

	# 1) Hiding the tab flushes pending nudge save immediately.
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control
	c1.grab_focus()
	for i: int in range(3):
		c1._gui_input(_make_key_event(KEY_RIGHT, true, false, false, i > 0))
	tab.hide()
	var x_after_hide: float = _get_saved_card_x(ds, pid, "img_1")
	_check(
		saved_count[0] == 1 and not bool(tab.get(&"_pending_card_save"))
		and is_equal_approx(x_after_hide, 148.0),
		"Hiding RefBoardTab flushes pending nudge save immediately"
	)
	tab.show()

	# 2) External project_structure_changed cancels pending nudge save.
	saved_count[0] = 0
	c1.grab_focus()
	for i: int in range(2):
		c1._gui_input(_make_key_event(KEY_RIGHT, true, false, false, i > 0))
	ev_bus.emit_signal(&"project_structure_changed", pid, "history")
	var cancelled_immediately: bool = (
		not bool(tab.get(&"_pending_card_save")) and timer.is_stopped()
	)
	await create_timer(0.45).timeout
	var x_after_cancel: float = _get_saved_card_x(ds, pid, "img_1")
	_check(
		cancelled_immediately and saved_count[0] == 0 and is_equal_approx(x_after_cancel, 148.0),
		"External project_structure_changed cancels pending nudge save without clobbering reload"
	)

	# 3) Removing tab from tree (_exit_tree) flushes pending nudge save.
	saved_count[0] = 0
	var rebuilt_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1_rebuilt: Control = rebuilt_map.get("ch_1::img_1") as Control
	c1_rebuilt.grab_focus()
	for i: int in range(2):
		c1_rebuilt._gui_input(_make_key_event(KEY_RIGHT, true, false, false, i > 0))
	root.remove_child(tab)
	var x_after_exit: float = _get_saved_card_x(ds, pid, "img_1")
	_check(
		saved_count[0] == 1 and not bool(tab.get(&"_pending_card_save"))
		and is_equal_approx(x_after_exit, 180.0),
		"Removing RefBoardTab from tree (_exit_tree) flushes pending nudge save"
	)

	ev_bus.disconnect(&"project_saved", on_saved)
	_destroy_saved_tab(ctx)
	await process_frame


func _create_tab_with_cards_and_groups(card_specs: Array, group_specs: Array) -> Dictionary:
	var ctx: Dictionary = _create_tab_with_cards(card_specs)
	var tab: Control = ctx["tab"] as Control
	var ch0: Dictionary = ctx["ch0"]
	var rb: Dictionary = ch0["ref_board"]
	rb["groups"] = group_specs
	tab.call(&"_rebuild_canvas", true)
	return ctx


func _get_saved_group_pos(ds: Node, pid: String, group_id: String) -> Vector2:
	var reloaded: Dictionary = ds.call(&"load_project", pid) as Dictionary
	var chs: Array = reloaded.get("chapters", []) as Array
	if chs.is_empty():
		return Vector2(-1.0, -1.0)
	var ch0: Dictionary = chs[0] as Dictionary
	var rb: Dictionary = ch0.get("ref_board", {}) as Dictionary
	var groups: Array = rb.get("groups", []) as Array
	for item_var: Variant in groups:
		if item_var is Dictionary:
			var d: Dictionary = item_var
			if str(d.get("id", "")) == group_id:
				var p: Array = d.get("pos", [-1.0, -1.0]) as Array
				if p.size() >= 2:
					return Vector2(float(p[0]), float(p[1]))
	return Vector2(-1.0, -1.0)


func _test_group_box_focus_selection_and_title_edit() -> void:
	var ctx: Dictionary = _create_tab_with_cards_and_groups(
		[],
		[
			{
				"id": "grp_1",
				"title": "Mood",
				"pos": [40.0, 50.0],
				"size": [320.0, 220.0],
				"color": "#4D8BFF",
				"member_ids": []
			},
			{
				"id": "grp_2",
				"title": "Lighting",
				"pos": [420.0, 50.0],
				"size": [320.0, 220.0],
				"color": "#34D399",
				"member_ids": []
			}
		]
	)
	await process_frame
	var tab: Control = ctx["tab"] as Control
	var grps_map: Dictionary = tab.get(&"_groups_by_key") as Dictionary
	var g1: Control = grps_map.get("ch_1::grp_1") as Control
	var g2: Control = grps_map.get("ch_1::grp_2") as Control
	var menu: PopupMenu = tab.get(&"_context_menu") as PopupMenu

	_check(
		g1.focus_mode == Control.FOCUS_ALL
		and g1.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"RefGroupBox has FOCUS_ALL and keeps MOUSE_FILTER_IGNORE after setup()"
	)

	g1.grab_focus()
	var sb_focus: StyleBox = g1.get_theme_stylebox(&"panel")
	_check(
		g1.has_focus() and sb_focus is StyleBoxFlat
		and (sb_focus as StyleBoxFlat).border_width_left == 2
		and (sb_focus as StyleBoxFlat).border_color.is_equal_approx(ThemeBuilderCls.ACCENT),
		"Focusing RefGroupBox applies 2px ACCENT focus border"
	)

	g1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	var sel_grps: Dictionary = tab.get(&"_selected_groups") as Dictionary
	_check(
		sel_grps.has("ch_1::grp_1") and bool(g1.get(&"is_selected")),
		"Space on focused RefGroupBox selects it in _selected_groups"
	)

	g1._gui_input(_make_key_event(KEY_SPACE, true, false, false, true))
	_check(
		sel_grps.has("ch_1::grp_1"),
		"Space key echo on RefGroupBox does not toggle selection"
	)

	g1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	_check(
		not sel_grps.has("ch_1::grp_1") and not bool(g1.get(&"is_selected")),
		"Second Space press toggles RefGroupBox selection back off"
	)

	g1._gui_input(_make_key_event(KEY_SPACE, true, true, false, false))
	g2.grab_focus()
	g2._gui_input(_make_key_event(KEY_SPACE, true, true, false, false))
	_check(
		sel_grps.size() == 2 and sel_grps.has("ch_1::grp_1") and sel_grps.has("ch_1::grp_2"),
		"Shift+Space adds multiple focused RefGroupBox items into _selected_groups"
	)

	g1.grab_focus()
	g1._gui_input(_make_key_event(KEY_ENTER, true, false, false, false))
	var title_edit: LineEdit = g1.call(&"get_title_edit") as LineEdit
	_check(
		title_edit != null and root.gui_get_focus_owner() == title_edit,
		"Pressing Enter on focused RefGroupBox focuses _title_edit"
	)

	title_edit.text = "Renamed Group"
	title_edit.text_submitted.emit(title_edit.text)
	_check(
		str(g1.get(&"title_text")) == "Renamed Group" and root.gui_get_focus_owner() == g1,
		"Submitting _title_edit commits title and returns focus to parent RefGroupBox"
	)

	g1._gui_input(_make_key_event(KEY_F10, true, true, false, false))
	var del_idx: int = menu.get_item_index(4)
	_check(
		menu.item_count >= 6 and not menu.is_item_disabled(del_idx),
		"Shift+F10 on focused RefGroupBox opens context menu with Delete enabled"
	)
	menu.hide()

	_destroy_tab(ctx)
	await process_frame


func _test_group_create_nudge_resize_and_delete_focus() -> void:
	var ctx: Dictionary = _create_tab_with_cards([
		{"id": "img_1", "path": "", "label": "A", "x": 100.0, "y": 100.0, "w": 200.0, "h": 150.0}
	])
	await process_frame
	var tab: Control = ctx["tab"] as Control
	var ch0: Dictionary = ctx["ch0"]
	var canvas: Control = tab.get(&"_canvas") as Control
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control

	# Press C on selected card -> creates group and moves focus to new RefGroupBox.
	c1.grab_focus()
	c1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	tab._unhandled_input(_make_key_event(KEY_C, true, false, false, false))
	await process_frame
	var grps_map: Dictionary = tab.get(&"_groups_by_key") as Dictionary
	var created_box: Control = null
	for g_var: Variant in grps_map.values():
		created_box = g_var as Control
	_check(
		created_box != null and root.gui_get_focus_owner() == created_box,
		"Pressing C with selected card focuses the newly created RefGroupBox"
	)

	# Arrow nudge moves both RefGroupBox and member card, updating _project immediately.
	var box_pos_before: Vector2 = created_box.position
	var card_pos_before: Vector2 = c1.position
	created_box._gui_input(_make_key_event(KEY_RIGHT, true, false, false, false))
	created_box._gui_input(_make_key_event(KEY_DOWN, true, false, false, false))
	var rb: Dictionary = ch0["ref_board"]
	var imgs: Array = rb["images"]
	var d0: Dictionary = imgs[0]
	_check(
		created_box.position.is_equal_approx(box_pos_before + Vector2(16.0, 16.0))
		and c1.position.is_equal_approx(card_pos_before + Vector2(16.0, 16.0))
		and is_equal_approx(float(d0.get("x", 0.0)), 116.0)
		and is_equal_approx(float(d0.get("y", 0.0)), 116.0),
		"Arrow nudge on focused RefGroupBox moves and syncs group box and member card"
	)

	# Shift+Arrow resizes RefGroupBox and clamps at MIN_WIDTH / MIN_HEIGHT.
	var sz_before: Vector2 = created_box.size
	created_box._gui_input(_make_key_event(KEY_RIGHT, true, true, false, false))
	created_box._gui_input(_make_key_event(KEY_DOWN, true, true, false, false))
	var grew_ok: bool = created_box.size.is_equal_approx(sz_before + Vector2(16.0, 16.0))
	for _i: int in range(40):
		created_box._gui_input(_make_key_event(KEY_LEFT, true, true, false, false))
		created_box._gui_input(_make_key_event(KEY_UP, true, true, false, false))
	_check(
		grew_ok and is_equal_approx(created_box.size.x, 160.0)
		and is_equal_approx(created_box.size.y, 100.0),
		"Shift+Arrow resizes RefGroupBox and clamps at MIN_WIDTH and MIN_HEIGHT"
	)

	# Ctrl+N (new_item) opens _image_dialog via FocusLifecycle and restores focus on close.
	var img_dialog: FileDialog = tab.get(&"_image_dialog") as FileDialog
	created_box.grab_focus()
	var new_handled: bool = bool(tab.call(&"handle_shortcut_action", &"new_item"))
	await process_frame
	var opened_ok: bool = new_handled and img_dialog.visible
	img_dialog.hide()
	await process_frame
	_check(
		opened_ok and root.gui_get_focus_owner() == created_box,
		"handle_shortcut_action(new_item) opens _image_dialog and restores focus on close"
	)

	# Spawn a second group so deleting group 1 via _del_btn moves focus to group 2.
	var g2_data: Dictionary = {
		"id": "grp_second",
		"title": "Second",
		"pos": [450.0, 100.0],
		"size": [240.0, 160.0],
		"color": "#F59E0B",
		"member_ids": []
	}
	var groups_arr: Array = rb["groups"]
	groups_arr.append(g2_data)
	var g2: Control = tab.call(&"_spawn_single_group", "ch_1", g2_data, Vector2.ZERO) as Control
	var del_btn: Button = created_box.call(&"get_delete_button") as Button
	del_btn.grab_focus()
	del_btn.pressed.emit()
	await process_frame
	_check(
		root.gui_get_focus_owner() == g2,
		"Deleting focused RefGroupBox via _del_btn moves focus to adjacent remaining group"
	)

	# Deleting last group via KEY_DELETE moves focus to remaining card (preserving card).
	g2._gui_input(_make_key_event(KEY_DELETE, true, false, false, false))
	await process_frame
	_check(
		root.gui_get_focus_owner() == c1 and cards_map.has("ch_1::img_1"),
		"Deleting last RefGroupBox via Delete moves focus to remaining card and preserves it"
	)

	# Deleting sole group when no cards remain moves focus to _canvas.
	tab.call(&"_on_card_deleted", "ch_1", "img_1")
	await process_frame
	var g3_data: Dictionary = {
		"id": "grp_solo",
		"title": "Solo",
		"pos": [80.0, 80.0],
		"size": [240.0, 160.0],
		"color": "#A78BFA",
		"member_ids": []
	}
	groups_arr.append(g3_data)
	var g3: Control = tab.call(&"_spawn_single_group", "ch_1", g3_data, Vector2.ZERO) as Control
	g3.grab_focus()
	var del_sel_ok: bool = bool(tab.call(&"_delete_selected_items"))
	await process_frame
	_check(
		del_sel_ok and root.gui_get_focus_owner() == canvas,
		"Deleting sole focused RefGroupBox with no cards restores focus to _canvas"
	)

	_destroy_tab(ctx)
	await process_frame


func _test_group_nudge_burst_debounced_save() -> void:
	var icon_path: String = ProjectSettings.globalize_path("res://icon.png")
	var ctx: Dictionary = _create_saved_tab_with_cards([
		{
			"id": "img_1",
			"path": icon_path,
			"label": "A",
			"x": 100.0,
			"y": 100.0,
			"w": 200.0,
			"h": 150.0
		}
	])
	await process_frame
	var tab: Control = ctx["tab"] as Control
	var ds: Node = ctx["ds"] as Node
	var ev_bus: Node = ctx["ev_bus"] as Node
	var pid: String = str(ctx["pid"])
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	var c1: Control = cards_map.get("ch_1::img_1") as Control
	var timer: Timer = tab.get(&"_card_save_timer") as Timer
	var hist_mgr: RefCounted = ds.get(&"history") as RefCounted

	c1.grab_focus()
	c1._gui_input(_make_key_event(KEY_SPACE, true, false, false, false))
	tab._unhandled_input(_make_key_event(KEY_C, true, false, false, false))
	await process_frame
	var grps_map: Dictionary = tab.get(&"_groups_by_key") as Dictionary
	var grp: Control = null
	for g_var: Variant in grps_map.values():
		grp = g_var as Control
	var grp_id: String = str(grp.get(&"group_id"))
	var grp_x_before: float = grp.position.x
	var seq_before: int = int(hist_mgr.get(&"_next_seq"))

	var saved_count: Array[int] = [0]
	var hist_count: Array[int] = [0]
	var on_saved: Callable = func(saved_pid: String) -> void:
		if saved_pid == pid:
			saved_count[0] += 1
	var on_hist: Callable = func(hist_pid: String) -> void:
		if hist_pid == pid:
			hist_count[0] += 1
	ev_bus.connect(&"project_saved", on_saved)
	ev_bus.connect(&"history_changed", on_hist)

	grp.grab_focus()
	for i: int in range(30):
		grp._gui_input(_make_key_event(KEY_RIGHT, true, false, false, i > 0))

	_check(
		saved_count[0] == 0 and hist_count[0] == 0
		and bool(tab.get(&"_pending_card_save")) and not timer.is_stopped(),
		"30 rapid RefGroupBox KEY_RIGHT nudges emit 0 project_saved events and arm debounce timer"
	)

	await timer.timeout
	await process_frame
	var seq_after: int = int(hist_mgr.get(&"_next_seq"))
	var saved_grp_pos: Vector2 = _get_saved_group_pos(ds, pid, grp_id)
	var saved_card_x: float = _get_saved_card_x(ds, pid, "img_1")
	_check(
		saved_count[0] == 1 and hist_count[0] == 1 and (seq_after - seq_before) == 1
		and not bool(tab.get(&"_pending_card_save"))
		and is_equal_approx(saved_grp_pos.x, grp_x_before + 480.0)
		and is_equal_approx(saved_card_x, 580.0),
		"Group nudge debounce timeout persists 1 save and 1 undo snapshot with final geometry"
	)

	ev_bus.disconnect(&"project_saved", on_saved)
	ev_bus.disconnect(&"history_changed", on_hist)
	_destroy_saved_tab(ctx)
	await process_frame
