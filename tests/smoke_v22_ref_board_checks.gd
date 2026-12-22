## Headless verification suite for Wave 2C Ref Board controls, groups, marquee, and selection.
extends SceneTree

## Preloaded schema, canvas, and theme helpers (no autoload dependencies).
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const RefCanvasCls = preload("res://scripts/ui/ref_canvas.gd")
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Guards single-shot standalone execution in `_process()` after autoloads register.
var _started: bool = false

## Assertion counters used when running standalone.
var _passes: int = 0
var _failures: int = 0


## Entrypoint waiting until frame 1 so autoloads (`DataStore`, `Events`) exist before loading `Loc`.
func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	print("=== Wave 2C Ref Board Checks ===")
	run_all(root, _check)
	print("=== Wave 2C Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


## Runs all Wave 2C checks against schema, group box, canvas, image card, and tab widgets.
static func run_all(parent_root: Node, check_fn: Callable) -> void:
	_test_schema_groups_normalization(check_fn)
	_test_ref_group_box(parent_root, check_fn)
	_test_ref_canvas_interactions(parent_root, check_fn)
	_test_ref_image_card_selection(parent_root, check_fn)
	_test_ref_board_tab_group_delete_preserves_cards(parent_root, check_fn)


## Verifies `ref_board["groups"]` defaults to `[]` and normalizes valid/invalid entries cleanly.
static func _test_schema_groups_normalization(check_fn: Callable) -> void:
	var def_rb: Dictionary = ProjectSchemaCls.make_default_ref_board()
	var def_groups_var: Variant = def_rb.get("groups")
	check_fn.call(
		def_groups_var is Array and (def_groups_var as Array).is_empty(),
		"make_default_ref_board includes empty groups array"
	)

	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"rb_grp_test", "Group Test", "Ch 1", 1, 2, 2, ""
	)
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	ch0["ref_board"] = {
		"view_offset": [10.0, 20.0],
		"zoom": 1.25,
		"images": [],
		"media_refs": [],
		"groups": [
			"invalid_string",
			{"id": "  ", "title": "Drop Me"},
			{
				"id": "grp_1",
				"title": "Mood Refs",
				"pos": [120, -40],
				"size": [40, 20],
				"color": "not-a-color",
				"member_ids": ["img_1", "img_1", "", "img_2"]
			}
		]
	}
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var n_chs: Array = norm["chapters"]
	var n_ch0: Dictionary = n_chs[0]
	var n_rb: Dictionary = n_ch0["ref_board"]
	var groups: Array = n_rb["groups"]
	check_fn.call(groups.size() == 1, "normalize_project filters invalid ref_board.groups entries")
	if groups.size() != 1:
		return
	var g: Dictionary = groups[0]
	var g_pos: Array = g["pos"]
	var g_sz: Array = g["size"]
	var g_members: Array = g["member_ids"]
	check_fn.call(
		str(g.get("id", "")) == "grp_1"
		and str(g.get("title", "")) == "Mood Refs"
		and is_equal_approx(float(g_pos[0]), 120.0)
		and is_equal_approx(float(g_pos[1]), -40.0),
		"ref_board group id, title, and pos normalized"
	)
	check_fn.call(
		float(g_sz[0]) >= 160.0 and float(g_sz[1]) >= 100.0,
		"ref_board group size clamped to minimums"
	)
	check_fn.call(
		str(g.get("color", "")) == "#4D8BFF",
		"ref_board group invalid color falls back to #4D8BFF"
	)
	check_fn.call(
		g_members.size() == 2 and str(g_members[0]) == "img_1" and str(g_members[1]) == "img_2",
		"ref_board group member_ids deduplicated and cleaned"
	)


## Verifies RefGroupBox widgets, z_index, color swatches, selection border, and signals.
static func _test_ref_group_box(parent_root: Node, check_fn: Callable) -> void:
	var grp_script: GDScript = _load_gdscript("res://scripts/ui/ref_group_box.gd")
	check_fn.call(grp_script != null, "ref_group_box.gd loads cleanly")
	if grp_script == null:
		return
	var box_var: Variant = grp_script.new()
	var box: PanelContainer = box_var as PanelContainer
	if box == null:
		check_fn.call(false, "RefGroupBox instantiates as PanelContainer")
		return
	parent_root.add_child(box)
	box.call(&"setup", "ch_1", {
		"id": "grp_alpha",
		"title": "Lighting",
		"pos": [50.0, 60.0],
		"size": [400.0, 300.0],
		"color": "#34D399",
		"member_ids": ["img_a", "img_b"]
	}, Vector2.ZERO, func() -> float: return 1.0)
	check_fn.call(box.z_index == -1, "RefGroupBox renders behind cards (z_index == -1)")
	var title_edit: LineEdit = box.call(&"get_title_edit") as LineEdit
	check_fn.call(
		title_edit != null and title_edit.text == "Lighting",
		"RefGroupBox title LineEdit initialized"
	)
	var swatches_var: Variant = box.call(&"get_swatch_buttons")
	var swatches_ok: bool = swatches_var is Array and (swatches_var as Array).size() == 6
	check_fn.call(swatches_ok, "RefGroupBox creates 6 matte color swatch buttons")
	var resize_handle: Control = box.call(&"get_resize_handle") as Control
	var del_btn: Button = box.call(&"get_delete_button") as Button
	check_fn.call(
		resize_handle != null and del_btn != null,
		"RefGroupBox creates resize handle and crimson delete button"
	)

	var moved_log: Dictionary = {"id": "", "delta": Vector2.ZERO}
	var changed_log: Dictionary = {"count": 0, "color": "", "title": ""}
	var deleted_log: Dictionary = {"id": ""}
	box.connect(&"group_moved", func(gid: String, delta: Vector2) -> void:
		moved_log["id"] = gid
		moved_log["delta"] = delta
	)
	box.connect(&"group_changed", func(_gid: String, data: Dictionary) -> void:
		changed_log["count"] = int(changed_log["count"]) + 1
		changed_log["color"] = str(data.get("color", ""))
		changed_log["title"] = str(data.get("title", ""))
	)
	box.connect(&"group_deleted", func(gid: String) -> void:
		deleted_log["id"] = gid
	)

	box.call(&"move_by_delta", Vector2(25.0, -15.0))
	var moved_delta: Vector2 = moved_log["delta"]
	check_fn.call(
		str(moved_log["id"]) == "grp_alpha"
		and moved_delta.is_equal_approx(Vector2(25.0, -15.0))
		and box.position.is_equal_approx(Vector2(75.0, 45.0)),
		"RefGroupBox move_by_delta updates position and emits exact group_moved delta"
	)

	box.call(&"set_group_color", "#F59E0B", true)
	box.call(&"set_group_title", "Color Keys", true)
	check_fn.call(
		int(changed_log["count"]) == 2
		and str(changed_log["color"]) == "#F59E0B"
		and str(changed_log["title"]) == "Color Keys",
		"RefGroupBox emits group_changed on color and title edits"
	)

	box.call(&"set_selected", true)
	var sb_sel: StyleBox = box.get_theme_stylebox(&"panel")
	check_fn.call(
		sb_sel is StyleBoxFlat
		and (sb_sel as StyleBoxFlat).border_width_left == 2
		and (sb_sel as StyleBoxFlat).border_color.is_equal_approx(ThemeBuilderCls.ACCENT),
		"RefGroupBox shows 2px ACCENT border when selected"
	)

	if del_btn != null:
		del_btn.pressed.emit()
	check_fn.call(
		str(deleted_log["id"]) == "grp_alpha",
		"RefGroupBox delete button emits group_deleted"
	)
	parent_root.remove_child(box)
	box.free()


## Verifies RefCanvas right-click vs right-drag, double-click, marquee math, and world_to_screen.
static func _test_ref_canvas_interactions(parent_root: Node, check_fn: Callable) -> void:
	var canvas: RefCanvasCls = RefCanvasCls.new()
	canvas.size = Vector2(800.0, 600.0)
	parent_root.add_child(canvas)
	canvas.set_view(Vector2(100.0, 50.0), 2.0)

	var sample_world: Vector2 = Vector2(150.0, -25.0)
	var roundtrip_screen: Vector2 = canvas.world_to_screen(sample_world)
	var roundtrip_world: Vector2 = canvas.screen_to_world(roundtrip_screen)
	check_fn.call(
		roundtrip_screen.is_equal_approx(Vector2(400.0, 0.0))
		and roundtrip_world.is_equal_approx(sample_world),
		"RefCanvas world_to_screen round-trips screen_to_world"
	)

	check_fn.call(
		RefCanvasCls.is_right_click_tap(Vector2(10.0, 10.0), Vector2(15.0, 10.0))
		and not RefCanvasCls.is_right_click_tap(Vector2(10.0, 10.0), Vector2(16.0, 10.0)),
		"RefCanvas right-click threshold strictly splits < 6.0px tap vs >= 6.0px drag"
	)

	var ctx_log: Dictionary = {"count": 0, "screen": Vector2.ZERO, "world": Vector2.ZERO}
	var add_log: Dictionary = {"count": 0, "world": Vector2.ZERO}
	var marq_log: Dictionary = {
		"count": 0, "rect": Rect2(), "additive": false, "toggle": false
	}
	canvas.context_menu_requested.connect(func(sp: Vector2, wp: Vector2) -> void:
		ctx_log["count"] = int(ctx_log["count"]) + 1
		ctx_log["screen"] = sp
		ctx_log["world"] = wp
	)
	canvas.add_image_requested.connect(func(wp: Vector2) -> void:
		add_log["count"] = int(add_log["count"]) + 1
		add_log["world"] = wp
	)
	canvas.marquee_selected.connect(func(r: Rect2, add_f: bool, tog_f: bool) -> void:
		marq_log["count"] = int(marq_log["count"]) + 1
		marq_log["rect"] = r
		marq_log["additive"] = add_f
		marq_log["toggle"] = tog_f
	)

	var start_offset: Vector2 = canvas.get_view_offset()
	_send_mouse_btn(canvas, MOUSE_BUTTON_RIGHT, Vector2(200.0, 200.0), true)
	_send_mouse_motion(canvas, Vector2(203.0, 200.0))
	_send_mouse_btn(canvas, MOUSE_BUTTON_RIGHT, Vector2(203.0, 200.0), false)
	check_fn.call(
		int(ctx_log["count"]) == 1 and canvas.get_view_offset().is_equal_approx(start_offset),
		"RefCanvas short right-click emits context_menu_requested without panning"
	)

	_send_mouse_btn(canvas, MOUSE_BUTTON_RIGHT, Vector2(200.0, 200.0), true)
	_send_mouse_motion(canvas, Vector2(220.0, 210.0))
	_send_mouse_btn(canvas, MOUSE_BUTTON_RIGHT, Vector2(220.0, 210.0), false)
	check_fn.call(
		int(ctx_log["count"]) == 1
		and canvas.get_view_offset().is_equal_approx(start_offset + Vector2(20.0, 10.0)),
		"RefCanvas right-drag >= 6px pans without emitting context_menu_requested"
	)

	canvas.set_view(Vector2(100.0, 50.0), 2.0)
	_send_mouse_btn(canvas, MOUSE_BUTTON_LEFT, Vector2(300.0, 250.0), true, false, false, true)
	check_fn.call(
		int(add_log["count"]) == 1
		and (add_log["world"] as Vector2).is_equal_approx(Vector2(100.0, 100.0)),
		"RefCanvas double left-click emits add_image_requested at world pos"
	)

	_send_mouse_btn(canvas, MOUSE_BUTTON_LEFT, Vector2(500.0, 450.0), true, true, true)
	_send_mouse_motion(canvas, Vector2(300.0, 250.0))
	_send_mouse_btn(canvas, MOUSE_BUTTON_LEFT, Vector2(300.0, 250.0), false, true, true)
	var marq_rect: Rect2 = marq_log["rect"]
	check_fn.call(
		int(marq_log["count"]) == 1
		and marq_rect.position.is_equal_approx(Vector2(100.0, 100.0))
		and marq_rect.size.is_equal_approx(Vector2(100.0, 100.0))
		and bool(marq_log["additive"])
		and bool(marq_log["toggle"]),
		"RefCanvas marquee drag normalizes world rect and emits Shift/Ctrl flags"
	)
	parent_root.remove_child(canvas)
	canvas.free()


## Verifies RefImageCard selection border styling and click/drag signal declarations.
static func _test_ref_image_card_selection(parent_root: Node, check_fn: Callable) -> void:
	var card_script: GDScript = _load_gdscript("res://scripts/ui/ref_image_card.gd")
	check_fn.call(card_script != null, "ref_image_card.gd loads cleanly")
	if card_script == null:
		return
	var card_var: Variant = card_script.new()
	var card: PanelContainer = card_var as PanelContainer
	if card == null:
		check_fn.call(false, "RefImageCard instantiates as PanelContainer")
		return
	parent_root.add_child(card)
	card.call(
		&"setup", "ch_1", "img_test", "", "Sample",
		Vector2(10.0, 20.0), Vector2(200.0, 150.0), func() -> float: return 1.0
	)
	check_fn.call(
		card.has_signal(&"card_clicked") and card.has_signal(&"card_drag_delta"),
		"RefImageCard exposes card_clicked and card_drag_delta signals"
	)
	var sb_unsel: StyleBox = card.get_theme_stylebox(&"panel")
	check_fn.call(
		not bool(card.get(&"is_selected")) and sb_unsel is StyleBoxFlat
		and (sb_unsel as StyleBoxFlat).border_color.is_equal_approx(ThemeBuilderCls.BORDER),
		"RefImageCard unselected uses default BORDER StyleBox"
	)
	card.set(&"is_selected", true)
	var sb_sel: StyleBox = card.get_theme_stylebox(&"panel")
	check_fn.call(
		bool(card.get(&"is_selected")) and sb_sel is StyleBoxFlat
		and (sb_sel as StyleBoxFlat).border_width_left == 2
		and (sb_sel as StyleBoxFlat).border_color.is_equal_approx(ThemeBuilderCls.ACCENT),
		"RefImageCard selected displays 2px ACCENT border"
	)
	card.call(&"set_selected", false)
	var sb_reset: StyleBox = card.get_theme_stylebox(&"panel")
	check_fn.call(
		not bool(card.get(&"is_selected")) and sb_reset is StyleBoxFlat
		and (sb_reset as StyleBoxFlat).border_width_left == 1,
		"RefImageCard set_selected(false) restores 1px border"
	)
	parent_root.remove_child(card)
	card.free()


## Verifies RefBoardTab group batch drag and delete-box-only preserving cards inside.
static func _test_ref_board_tab_group_delete_preserves_cards(
	parent_root: Node, check_fn: Callable
) -> void:
	var ds: Node = parent_root.get_node_or_null("DataStore")
	var prev_active_id: String = str(ds.get(&"active_project_id")) if ds != null else ""
	if ds != null:
		ds.set(&"active_project_id", "")
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	if not (scene_res is PackedScene):
		if ds != null:
			ds.set(&"active_project_id", prev_active_id)
		check_fn.call(false, "ref_board_tab.tscn loads cleanly")
		return
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	parent_root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"", "TabGrpTest", "Ch 1", 1, 2, 2, ""
	)
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	ch0["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [
			{"id": "img_1", "path": "", "label": "A", "x": 100.0, "y": 100.0, "w": 200.0, "h": 150.0},
			{"id": "img_2", "path": "", "label": "B", "x": 350.0, "y": 100.0, "w": 200.0, "h": 150.0}
		],
		"media_refs": [],
		"groups": []
	}
	tab.set(&"_project", proj)
	tab.call(&"_rebuild_canvas", true)
	var cards_map: Dictionary = tab.get(&"_cards_by_key") as Dictionary
	check_fn.call(cards_map.size() == 2, "RefBoardTab spawned 2 cards")
	tab.call(&"_on_canvas_marquee_selected", Rect2(80.0, 80.0, 500.0, 200.0), false, false)
	var created: bool = bool(tab.call(&"_group_selected_cards"))
	var grps_map: Dictionary = tab.get(&"_groups_by_key") as Dictionary
	check_fn.call(created and grps_map.size() == 1, "RefBoardTab grouped selected cards")
	var c1: Control = cards_map.get("ch_1::img_1") as Control
	var c1_before: Vector2 = c1.position if c1 != null else Vector2.ZERO
	var first_gkey: String = str(grps_map.keys()[0]) if not grps_map.is_empty() else ""
	var grp_ctrl: Control = grps_map.get(first_gkey) as Control
	if grp_ctrl != null:
		grp_ctrl.call(&"move_by_delta", Vector2(40.0, 20.0))
	check_fn.call(
		c1 != null and c1.position.is_equal_approx(c1_before + Vector2(40.0, 20.0)),
		"RefBoardTab group header drag moves member cards in unison"
	)
	if grp_ctrl != null:
		tab.call(&"_on_group_deleted", str(grp_ctrl.get(&"group_id")), "ch_1")
	var rb_after: Dictionary = ch0["ref_board"]
	var imgs_after: Array = rb_after["images"]
	var grps_after: Array = rb_after["groups"]
	check_fn.call(
		grps_after.is_empty() and imgs_after.size() == 2,
		"RefBoardTab group delete removes box only and preserves member cards"
	)
	parent_root.remove_child(tab)
	tab.free()
	if ds != null:
		ds.set(&"active_project_id", prev_active_id)


## Loads a GDScript resource at runtime (after autoload initialization) with strict typing.
static func _load_gdscript(path: String) -> GDScript:
	var res: Resource = ResourceLoader.load(path)
	return res as GDScript


## Dispatches a synthetic mouse button event directly to `ctrl._gui_input()`.
static func _send_mouse_btn(
	ctrl: Control,
	btn: MouseButton,
	pos: Vector2,
	pressed: bool,
	shift_held: bool = false,
	ctrl_held: bool = false,
	double_click: bool = false
) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = btn
	ev.position = pos
	ev.pressed = pressed
	ev.shift_pressed = shift_held
	ev.ctrl_pressed = ctrl_held
	ev.double_click = double_click
	ctrl._gui_input(ev)


## Dispatches a synthetic mouse motion event directly to `ctrl._gui_input()`.
static func _send_mouse_motion(ctrl: Control, pos: Vector2) -> void:
	var ev: InputEventMouseMotion = InputEventMouseMotion.new()
	ev.position = pos
	ctrl._gui_input(ev)


## Records one pass or failure when running this script standalone.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)
