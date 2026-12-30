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
	_test_ref_board_scoped_save_preserves_other_tabs(parent_root, check_fn)
	_test_hidden_ref_board_dirty_drain_and_saves(parent_root, check_fn)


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


## Verifies stale `"ref_board"` saves preserve Beat Studio, lore, Screenplay, and chapter edits.
static func _test_ref_board_scoped_save_preserves_other_tabs(
	parent_root: Node, check_fn: Callable
) -> void:
	var ds: Node = parent_root.get_node_or_null("DataStore")
	if ds == null:
		check_fn.call(false, "DataStore autoload available for scoped ref_board save test")
		return
	var prev_active_id: String = str(ds.get(&"active_project_id"))
	var pid: String = "__smoke_rb_scoped_save_tmp"
	ds.call(&"delete_project", pid)

	var base_proj: Dictionary = ProjectSchemaCls.create_game_project(
		pid, "Original Title", "Ch 1", 1, 2, 2, "Old Premise"
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2 Delete", 1, 2, 2, "", "ch_2")
	(base_proj["chapters"] as Array).append(ch2)
	var base_ch0: Dictionary = (base_proj["chapters"] as Array)[0] as Dictionary
	base_ch0["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [
			{"id": "img_1", "path": "/tmp/orig.png", "label": "Ref1",
			"x": 10.0, "y": 20.0, "w": 200.0, "h": 150.0}
		],
		"media_refs": [],
		"groups": []
	}
	ds.call(&"save_project", pid, base_proj, "", "")

	var stale_proj: Dictionary = base_proj.duplicate(true)
	var newer_proj: Dictionary = (ds.call(&"load_project", pid) as Dictionary).duplicate(true)
	newer_proj["title"] = "Updated Title"
	var bible: Dictionary = newer_proj["bible"] as Dictionary
	bible["world"] = "Updated World Lore"
	bible["protagonist"] = "Updated Hero"
	var script_d: Dictionary = newer_proj["script"] as Dictionary
	(script_d["beat_scripts"] as Dictionary)["ch_1::b_1"] = "INT. BUNKER - NIGHT\n\nNew dialogue."
	(script_d["title_page"] as Dictionary)["title"] = "Updated Screenplay Title"
	var newer_chs: Array = newer_proj["chapters"] as Array
	var newer_ch1: Dictionary = newer_chs[0] as Dictionary
	newer_ch1["title"] = "Ch 1 Revised"
	newer_ch1["mission"] = "Revised Mission"
	newer_ch1["story_text"] = "Revised Beat Studio treatment"
	newer_ch1["beat_bank"] = [
		{"uid": "bank_new", "beat_ids": [7], "synopsis": "New Bank", "notes": "", "locked": false}
	]
	((newer_ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "New Beat",
		"beat_ids": [1], "synopsis": "Beat Synopsis", "notes": "", "locked": false
	}
	newer_chs.remove_at(1)
	var ch3: Dictionary = ProjectSchemaCls.create_chapter(3, "Ch 3 Added", 1, 2, 2, "", "ch_3")
	newer_chs.append(ch3)
	ds.call(&"save_project", pid, newer_proj, "", "")

	var stale_chs: Array = stale_proj["chapters"] as Array
	var stale_ch1_rb: Dictionary = (stale_chs[0] as Dictionary)["ref_board"] as Dictionary
	((stale_ch1_rb["images"] as Array)[0] as Dictionary)["path"] = "user://projects_media/c1.png"
	stale_ch1_rb["zoom"] = 1.75
	var stale_ch2_rb: Dictionary = (stale_chs[1] as Dictionary)["ref_board"] as Dictionary
	stale_ch2_rb["zoom"] = 2.0
	ds.call(&"save_project", pid, stale_proj, "", "ref_board")

	var saved: Dictionary = ds.call(&"load_project", pid) as Dictionary
	var saved_chs: Array = saved.get("chapters", []) as Array
	var saved_bible: Dictionary = saved.get("bible", {}) as Dictionary
	var saved_script: Dictionary = saved.get("script", {}) as Dictionary
	var saved_bs: Dictionary = saved_script.get("beat_scripts", {}) as Dictionary
	var saved_tp: Dictionary = saved_script.get("title_page", {}) as Dictionary
	check_fn.call(
		str(saved.get("title", "")) == "Updated Title"
		and str(saved_bible.get("world", "")) == "Updated World Lore"
		and str(saved_bible.get("protagonist", "")) == "Updated Hero",
		"Scoped ref_board save preserves newer project title and bible/lore fields"
	)
	check_fn.call(
		str(saved_bs.get("ch_1::b_1", "")).contains("New dialogue.")
		and str(saved_tp.get("title", "")) == "Updated Screenplay Title",
		"Scoped ref_board save preserves newer Screenplay beat_scripts and title_page"
	)
	var ch_ids_ok: bool = (
		saved_chs.size() == 2
		and str((saved_chs[0] as Dictionary).get("id", "")) == "ch_1"
		and str((saved_chs[1] as Dictionary).get("id", "")) == "ch_3"
	)
	check_fn.call(
		ch_ids_ok,
		"Scoped ref_board save preserves added chapter ch_3 and keeps deleted ch_2 removed"
	)
	if saved_chs.size() >= 1:
		var s_ch1: Dictionary = saved_chs[0] as Dictionary
		var s_cells: Dictionary = (s_ch1["matrix"] as Dictionary)["cells"] as Dictionary
		var s_rb: Dictionary = s_ch1["ref_board"] as Dictionary
		var s_imgs: Array = s_rb["images"] as Array
		check_fn.call(
			str(s_ch1.get("title", "")) == "Ch 1 Revised"
			and str(s_ch1.get("mission", "")) == "Revised Mission"
			and str(s_ch1.get("story_text", "")) == "Revised Beat Studio treatment"
			and (s_ch1.get("beat_bank", []) as Array).size() == 1
			and s_cells.has("a0_r0_c0"),
			"Scoped ref_board save preserves newer Beat Studio chapter fields and matrix"
		)
		check_fn.call(
			s_imgs.size() == 1
			and str((s_imgs[0] as Dictionary).get("path", "")) == "user://projects_media/c1.png"
			and is_equal_approx(float(s_rb.get("zoom", 0.0)), 1.75),
			"Scoped ref_board save persists copied ref_board path and zoom on matching chapter"
		)

	ds.call(&"delete_project", pid)
	ds.set(&"active_project_id", prev_active_id)


## Verifies hidden dirty RefBoardTab reloads before draining copies and routes view/chapter saves.
static func _test_hidden_ref_board_dirty_drain_and_saves(
	parent_root: Node, check_fn: Callable
) -> void:
	var ds: Node = parent_root.get_node_or_null("DataStore")
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	if ds == null or not (scene_res is PackedScene):
		check_fn.call(false, "DataStore and ref_board_tab.tscn available for dirty drain test")
		return
	var prev_active_id: String = str(ds.get(&"active_project_id"))
	var pid: String = "__smoke_rb_dirty_drain_tmp"
	ds.call(&"delete_project", pid)

	var base_proj: Dictionary = ProjectSchemaCls.create_game_project(
		pid, "Dirty Drain Proj", "Ch 1", 1, 2, 2, ""
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Ch 2", 1, 2, 2, "", "ch_2")
	(base_proj["chapters"] as Array).append(ch2)
	var ch0: Dictionary = (base_proj["chapters"] as Array)[0] as Dictionary
	ch0["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [
			{"id": "img_1", "path": "/tmp/src1.png", "label": "One",
			"x": 0.0, "y": 0.0, "w": 120.0, "h": 90.0}
		],
		"media_refs": [],
		"groups": []
	}
	ch2["ref_board"] = {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [
			{"id": "img_2", "path": "/tmp/src2.png", "label": "Two",
			"x": 0.0, "y": 0.0, "w": 120.0, "h": 90.0}
		],
		"media_refs": [],
		"groups": []
	}
	ds.call(&"save_project", pid, base_proj, "", "")
	ds.set(&"active_project_id", pid)

	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	parent_root.add_child(tab)
	tab.visible = false

	# Simulate Beat Studio editing project, deleting ch_2, and adding ch_3 while RefBoard is hidden.
	var newer: Dictionary = (ds.call(&"load_project", pid) as Dictionary).duplicate(true)
	(newer["bible"] as Dictionary)["world"] = "Fresh Lore While Hidden"
	var newer_chs: Array = newer["chapters"] as Array
	(newer_chs[0] as Dictionary)["story_text"] = "Fresh Treatment While Hidden"
	newer_chs.remove_at(1)
	newer_chs.append(ProjectSchemaCls.create_chapter(3, "Ch 3", 1, 2, 2, "", "ch_3"))
	ds.call(&"save_project", pid, newer, "", "beat_studio")
	check_fn.call(
		bool(tab.get(&"_structure_dirty")),
		"Hidden RefBoardTab marks _structure_dirty on external project_structure_changed"
	)

	# Inject completed background copies for ch_1 (exists) and ch_2 (deleted) and drain while hidden.
	var loader: RefCounted = tab.get(&"_media_loader") as RefCounted
	var copy_q: Array = loader.get(&"_copy_queue") as Array
	copy_q.append({
		"ok": true, "abs_src": "/tmp/src1.png", "abs_dest": "/tmp/dst1.png", "mtime": 123,
		"meta": {
			"project_id": pid, "chapter_id": "ch_1", "item_id": "img_1",
			"item_kind": "image", "dest_virtual": "user://projects_media/ch1_copied.png"
		}
	})
	copy_q.append({
		"ok": true, "abs_src": "/tmp/src2.png", "abs_dest": "/tmp/dst2.png", "mtime": 124,
		"meta": {
			"project_id": pid, "chapter_id": "ch_2", "item_id": "img_2",
			"item_kind": "image", "dest_virtual": "user://projects_media/ch2_copied.png"
		}
	})
	tab.call(&"_drain_copy_results")

	var after_drain: Dictionary = ds.call(&"load_project", pid) as Dictionary
	var drain_chs: Array = after_drain.get("chapters", []) as Array
	var drain_ch1: Dictionary = drain_chs[0] as Dictionary
	var drain_imgs: Array = (drain_ch1["ref_board"] as Dictionary)["images"] as Array
	check_fn.call(
		bool(tab.get(&"_structure_dirty")),
		"Hidden RefBoardTab keeps _structure_dirty = true after _drain_copy_results"
	)
	check_fn.call(
		drain_chs.size() == 2
		and str((drain_chs[1] as Dictionary).get("id", "")) == "ch_3"
		and str((after_drain["bible"] as Dictionary).get("world", "")) == "Fresh Lore While Hidden"
		and str(drain_ch1.get("story_text", "")) == "Fresh Treatment While Hidden"
		and str((drain_imgs[0] as Dictionary).get("path", ""))
			== "user://projects_media/ch1_copied.png",
		"Hidden _drain_copy_results reloads dirty state, persists copied path, and keeps edits"
	)

	# Verify _flush_pending_view_save uses scoped ref_board merge even with a stale _project.
	var stale_view_proj: Dictionary = base_proj.duplicate(true)
	var stale_rb: Dictionary = (
		(stale_view_proj["chapters"] as Array)[0] as Dictionary
	)["ref_board"] as Dictionary
	stale_rb["view_offset"] = [42.0, -18.0]
	stale_rb["zoom"] = 1.5
	tab.set(&"_project", stale_view_proj)
	tab.set(&"_pending_view_save", true)
	tab.set(&"_pending_view_project_id", pid)
	tab.call(&"_flush_pending_view_save")
	var after_view: Dictionary = ds.call(&"load_project", pid) as Dictionary
	var view_chs: Array = after_view.get("chapters", []) as Array
	var view_rb: Dictionary = (view_chs[0] as Dictionary)["ref_board"] as Dictionary
	check_fn.call(
		view_chs.size() == 2
		and str((after_view["bible"] as Dictionary).get("world", "")) == "Fresh Lore While Hidden"
		and is_equal_approx(float(view_rb.get("zoom", 0.0)), 1.5),
		"_flush_pending_view_save persists view zoom without overwriting newer project fields"
	)

	# Show tab to clear _structure_dirty and verify _on_chapter_selected persists active_chapter_id.
	tab.visible = true
	tab.call(&"_on_chapter_selected", 1)
	var after_ch_sel: Dictionary = ds.call(&"load_project", pid) as Dictionary
	check_fn.call(
		str(after_ch_sel.get("active_chapter_id", "")) == "ch_3"
		and str((after_ch_sel["bible"] as Dictionary).get("world", ""))
			== "Fresh Lore While Hidden",
		"_on_chapter_selected persists active_chapter_id via partial save safely"
	)

	parent_root.remove_child(tab)
	tab.free()
	ds.call(&"delete_project", pid)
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
