extends RefCounted
## Smoke checks for PR #45 keyboard focus on custom widgets.


static func _test_keyboard_focus_controls(root: Node, check_fn: Callable) -> void:
	var RefCardCls: GDScript = ResourceLoader.load("res://scripts/ui/ref_image_card.gd") as GDScript
	var RefCanvasCls: GDScript = ResourceLoader.load("res://scripts/ui/ref_canvas.gd") as GDScript
	var MatrixCellCls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	var BankCardCls: GDScript = ResourceLoader.load("res://scripts/ui/beat_bank_card.gd") as GDScript

	var card: Control = RefCardCls.new()
	root.add_child(card)
	var open_btn: Button = card.get(&"_open_btn") as Button
	var del_btn: Button = card.get(&"_del_btn") as Button
	check_fn.call(
		card.focus_mode == Control.FOCUS_ALL
		and open_btn != null and open_btn.focus_mode == Control.FOCUS_ALL
		and del_btn != null and del_btn.focus_mode == Control.FOCUS_ALL,
		"RefImageCard and its Open/Delete buttons use FOCUS_ALL"
	)
	root.remove_child(card)
	card.free()

	var canvas: Control = RefCanvasCls.new()
	root.add_child(canvas)
	check_fn.call(canvas.focus_mode == Control.FOCUS_ALL, "RefCanvas uses FOCUS_ALL")
	root.remove_child(canvas)
	canvas.free()

	var cell: Control = MatrixCellCls.new()
	root.add_child(cell)
	check_fn.call(cell.focus_mode == Control.FOCUS_ALL, "BeatMatrixCell uses FOCUS_ALL")
	_test_beat_matrix_cell_gui_input(cell, MatrixCellCls, check_fn)
	var color_btn: MenuButton = cell.get(&"_color_btn") as MenuButton
	check_fn.call(
		color_btn != null and color_btn.focus_mode == Control.FOCUS_ALL,
		"BeatMatrixCell _color_btn MenuButton uses FOCUS_ALL"
	)
	root.remove_child(cell)
	cell.free()

	var bank_card: Control = BankCardCls.new()
	root.add_child(bank_card)
	check_fn.call(bank_card.focus_mode == Control.FOCUS_ALL, "BeatBankCard uses FOCUS_ALL")
	root.remove_child(bank_card)
	bank_card.free()

	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if main_res is PackedScene:
		var main_inst: Node = (main_res as PackedScene).instantiate()
		root.add_child(main_inst)
		var ai_btn: Node = main_inst.find_child("AiStatusBtn", true, false)
		check_fn.call(
			ai_btn is Button and (ai_btn as Button).focus_mode == Control.FOCUS_ALL
			and main_inst.find_child("StatusDot", true, false) == null,
			"Main AiStatusBtn is a focusable Button and legacy StatusDot is removed"
		)
		root.remove_child(main_inst)
		main_inst.free()

	var tl_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if tl_res is PackedScene:
		var tl_inst: Node = (tl_res as PackedScene).instantiate()
		root.add_child(tl_inst)
		var tl_canvas: Control = tl_inst.find_child("TimelineCanvas", true, false) as Control
		check_fn.call(
			tl_canvas != null and tl_canvas.focus_mode == Control.FOCUS_ALL,
			"TimelineCanvas uses FOCUS_ALL"
		)
		root.remove_child(tl_inst)
		tl_inst.free()

	var vp_res: Resource = ResourceLoader.load("res://scenes/ui/video_clip_player.tscn")
	if vp_res is PackedScene:
		var vp_inst: Node = (vp_res as PackedScene).instantiate()
		root.add_child(vp_inst)
		var slider: HSlider = vp_inst.find_child("SeekSlider", true, false) as HSlider
		var vframe: PanelContainer = vp_inst.find_child("VideoFrame", true, false) as PanelContainer
		var vplayer: VideoStreamPlayer = (
			vp_inst.find_child("VideoStreamPlayer", true, false) as VideoStreamPlayer
		)
		var mute_btn: Button = vp_inst.find_child("MuteBtn", true, false) as Button
		var loop_btn: Button = vp_inst.find_child("LoopBtn", true, false) as Button
		check_fn.call(
			slider != null
			and slider.value_changed.is_connected(Callable(vp_inst, &"_on_seek_value_changed")),
			"VideoClipPlayer connects SeekSlider.value_changed"
		)
		check_fn.call(
			vframe != null and vframe.focus_mode == Control.FOCUS_ALL,
			"VideoFrame uses FOCUS_ALL"
		)
		check_fn.call(
			vplayer != null and vplayer.mouse_filter == Control.MOUSE_FILTER_PASS,
			"VideoStreamPlayer passes mouse clicks to VideoFrame"
		)
		check_fn.call(
			slider != null and is_equal_approx(slider.page, 5.0)
			and is_equal_approx(slider.step, 0.05),
			"SeekSlider configures page=5.0 while keeping step=0.05"
		)
		if vframe != null and mute_btn != null and loop_btn != null and vplayer != null:
			vframe.focus_entered.emit()
			var focus_sb: StyleBoxFlat = vframe.get_theme_stylebox(&"panel") as StyleBoxFlat
			check_fn.call(
				focus_sb != null and focus_sb.border_width_left == 2
				and focus_sb.border_color.is_equal_approx(ThemeBuilder.FOCUS_RING),
				"VideoFrame applies 2px FOCUS_RING border on focus_entered"
			)
			vframe.focus_exited.emit()
			var normal_sb: StyleBoxFlat = vframe.get_theme_stylebox(&"panel") as StyleBoxFlat
			check_fn.call(
				normal_sb != null and normal_sb.border_width_left == 1,
				"VideoFrame restores 1px border on focus_exited"
			)

			var initial_muted: bool = mute_btn.button_pressed
			var key_m: InputEventKey = _make_key_event(KEY_M)
			vframe.gui_input.emit(key_m)
			check_fn.call(
				mute_btn.button_pressed != initial_muted,
				"VideoFrame M shortcut toggles mute state"
			)

			var key_ctrl_m: InputEventKey = _make_key_event(KEY_M, false, true)
			vframe.gui_input.emit(key_ctrl_m)
			check_fn.call(
				mute_btn.button_pressed != initial_muted,
				"VideoFrame ignores Ctrl+M shortcut"
			)

			var initial_loop: bool = loop_btn.button_pressed
			var key_r: InputEventKey = _make_key_event(KEY_R)
			vframe.gui_input.emit(key_r)
			check_fn.call(
				loop_btn.button_pressed != initial_loop and vplayer.loop == loop_btn.button_pressed,
				"VideoFrame R shortcut toggles loop state"
			)

			# Null-stream guard: Space/K/Right must not crash or alter seek value.
			vframe.gui_input.emit(_make_key_event(KEY_SPACE))
			vframe.gui_input.emit(_make_key_event(KEY_K))
			vframe.gui_input.emit(_make_key_event(KEY_RIGHT))
			check_fn.call(
				is_equal_approx(slider.value, 0.0),
				"VideoFrame playback shortcuts safely no-op with null stream"
			)

			# Attach a stream and stream length to verify keyboard seek increments & clamping.
			vplayer.stream = VideoStream.new()
			vp_inst.set(&"_stream_length", 30.0)
			slider.max_value = 30.0
			vframe.gui_input.emit(_make_key_event(KEY_RIGHT))
			var after_right: float = slider.value
			vframe.gui_input.emit(_make_key_event(KEY_LEFT, true))
			var after_shift_left: float = slider.value
			vframe.gui_input.emit(_make_key_event(KEY_L))
			var after_l: float = slider.value
			vframe.gui_input.emit(_make_key_event(KEY_J))
			var after_j: float = slider.value
			slider.gui_input.emit(_make_key_event(KEY_RIGHT))
			var after_slider_right: float = slider.value
			slider.gui_input.emit(_make_key_event(KEY_LEFT, true))
			var after_slider_shift_left: float = slider.value
			vframe.gui_input.emit(_make_key_event(KEY_J))
			var clamped_low: float = slider.value
			vframe.gui_input.emit(_make_key_event(KEY_L))
			vframe.gui_input.emit(_make_key_event(KEY_L))
			vframe.gui_input.emit(_make_key_event(KEY_L))
			vframe.gui_input.emit(_make_key_event(KEY_L))
			var clamped_high: float = slider.value
			check_fn.call(
				is_equal_approx(after_right, 5.0)
				and is_equal_approx(after_shift_left, 4.0)
				and is_equal_approx(after_l, 14.0)
				and is_equal_approx(after_j, 4.0)
				and is_equal_approx(after_slider_right, 9.0)
				and is_equal_approx(after_slider_shift_left, 8.0)
				and is_equal_approx(clamped_low, 0.0)
				and is_equal_approx(clamped_high, 30.0),
				"VideoFrame and SeekSlider keyboard seek shortcuts move by +/-5s, +/-1s, +/-10s"
			)
		root.remove_child(vp_inst)
		vp_inst.free()

	_test_richtext_focus_modes(root, check_fn)

	var sp_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sp_res is PackedScene:
		var sp_inst: Node = (sp_res as PackedScene).instantiate()
		root.add_child(sp_inst)
		var exp_pdf_btn: MenuButton = sp_inst.find_child("ExportPdfBtn", true, false) as MenuButton
		check_fn.call(
			exp_pdf_btn != null and exp_pdf_btn.focus_mode == Control.FOCUS_ALL,
			"ScreenplayTab ExportPdfBtn MenuButton uses FOCUS_ALL"
		)
		root.remove_child(sp_inst)
		sp_inst.free()

	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if bs_res is PackedScene:
		var bs_inst: Node = (bs_res as PackedScene).instantiate()
		root.add_child(bs_inst)
		var bulk_color_btn: MenuButton = bs_inst.find_child("BulkColorBtn", true, false) as MenuButton
		check_fn.call(
			bulk_color_btn != null and bulk_color_btn.focus_mode == Control.FOCUS_ALL,
			"BeatStudioTab BulkColorBtn MenuButton uses FOCUS_ALL"
		)
		root.remove_child(bs_inst)
		bs_inst.free()

	var pt_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pt_res is PackedScene:
		var pt_inst: Node = (pt_res as PackedScene).instantiate()
		root.add_child(pt_inst)
		var sample_card: PanelContainer = pt_inst.call(&"_build_project_card", {
			"id": "__smoke_widget_card",
			"title": "Smoke Card",
			"updated_at": "",
			"chapters": []
		}) as PanelContainer
		var card_exp: MenuButton = (
			sample_card.find_child("ExportMenuBtn", true, false) as MenuButton
			if sample_card != null else null
		)
		var card_more: MenuButton = (
			sample_card.find_child("MoreActionsBtn", true, false) as MenuButton
			if sample_card != null else null
		)
		check_fn.call(
			card_exp != null and card_exp.focus_mode == Control.FOCUS_ALL
			and card_more != null and card_more.focus_mode == Control.FOCUS_ALL,
			"ProjectsTab card ExportMenuBtn and MoreActionsBtn MenuButtons use FOCUS_ALL"
		)
		if sample_card != null:
			sample_card.free()
		root.remove_child(pt_inst)
		pt_inst.free()


static func _test_beat_matrix_cell_gui_input(
	cell: Control,
	matrix_cell_cls: GDScript,
	check_fn: Callable
) -> void:
	cell.call(&"setup", 0, 0, 0, {
		"custom_title": "Opening Hook",
		"synopsis": "Scene summary",
		"beat_ids": [1]
	})
	var clicks: Array[Dictionary] = []
	cell.connect(&"cell_clicked", func(ck: String, shift_h: bool, ctrl_h: bool) -> void:
		clicks.append({"coord": ck, "shift": shift_h, "ctrl": ctrl_h})
	)

	var motion_ev: InputEventMouseMotion = InputEventMouseMotion.new()
	motion_ev.position = Vector2(16.0, 16.0)
	cell._gui_input(motion_ev)
	check_fn.call(
		not bool(cell.get(&"_editing_inline")) and clicks.is_empty(),
		"BeatMatrixCell._gui_input ignores InputEventMouseMotion without errors"
	)

	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_LEFT, true, Vector2(16.0, 16.0), true, false))
	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_LEFT, true, Vector2(16.0, 16.0), false, true))
	check_fn.call(
		clicks.size() == 2
		and str(clicks[0].get("coord", "")) == "a0_r0_c0"
		and bool(clicks[0].get("shift", false))
		and not bool(clicks[0].get("ctrl", false))
		and str(clicks[1].get("coord", "")) == "a0_r0_c0"
		and not bool(clicks[1].get("shift", false))
		and bool(clicks[1].get("ctrl", false))
		and not bool(cell.get(&"_press_pending")),
		"BeatMatrixCell._gui_input emits cell_clicked on Shift and Ctrl/Cmd left-click"
	)

	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_LEFT, true))
	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_RIGHT, false))
	var right_release_ignored: bool = (
		bool(cell.get(&"_press_pending")) and not bool(cell.get(&"_editing_inline"))
	)
	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_LEFT, false, Vector2(16.0, 16.0), false, true))
	var mod_release_ignored: bool = (
		not bool(cell.get(&"_press_pending")) and not bool(cell.get(&"_editing_inline"))
	)
	check_fn.call(
		right_release_ignored and mod_release_ignored,
		"BeatMatrixCell._gui_input does not open inline edit on right-click or Ctrl/Cmd release"
	)

	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_LEFT, true))
	cell._gui_input(_make_mouse_btn_event(MOUSE_BUTTON_LEFT, false))
	check_fn.call(
		bool(cell.get(&"_editing_inline")),
		"BeatMatrixCell._gui_input opens inline edit on plain left-click press and release"
	)
	cell.call(&"cancel_inline_edit")

	matrix_cell_cls.call(&"clear_kb_drag_payload")
	cell.grab_focus()
	var focus_sb: StyleBoxFlat = cell.get_theme_stylebox(&"panel") as StyleBoxFlat
	check_fn.call(
		focus_sb != null
		and focus_sb.border_width_left == 2
		and focus_sb.border_width_top == 2
		and focus_sb.border_width_right == 2
		and focus_sb.border_width_bottom == 2
		and focus_sb.border_color.is_equal_approx(ThemeBuilder.FOCUS_RING),
		"BeatMatrixCell applies 2px FOCUS_RING border when focused"
	)

	cell._gui_input(_make_key_event(KEY_SPACE))
	check_fn.call(
		clicks.size() == 3
		and str(clicks[2].get("coord", "")) == "a0_r0_c0"
		and not bool(clicks[2].get("shift", false))
		and bool(clicks[2].get("ctrl", false)),
		"BeatMatrixCell._gui_input routes KEY_SPACE to cell_clicked when focused"
	)

	var listener_events: Array[Dictionary] = []
	var listener_cb: Callable = func(old_p: Dictionary, new_p: Dictionary) -> void:
		listener_events.append({"old": old_p, "new": new_p})
	matrix_cell_cls.call(&"set_kb_drag_payload_listener", listener_cb)

	cell._gui_input(_make_key_event(KEY_M))
	var kb_payload_var: Variant = matrix_cell_cls.call(&"get_kb_drag_payload")
	var kb_payload: Dictionary = kb_payload_var if kb_payload_var is Dictionary else {}
	var pickup_sb: StyleBoxFlat = cell.get_theme_stylebox(&"panel") as StyleBoxFlat
	check_fn.call(
		bool(matrix_cell_cls.call(&"has_kb_drag_payload"))
		and str(kb_payload.get("from_coord", "")) == "a0_r0_c0",
		"BeatMatrixCell._gui_input routes KEY_M to keyboard pick-up when focused"
	)
	check_fn.call(
		pickup_sb != null
		and pickup_sb.border_width_left == 2
		and pickup_sb.border_width_top == 2
		and pickup_sb.border_width_right == 2
		and pickup_sb.border_width_bottom == 2
		and pickup_sb.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN),
		"BeatMatrixCell applies 2px STATUS_WARN border when picked up"
	)

	# Selected + color-tagged cell keeps SELECT_BG_COLOR and 4px left stripe while picked up or focused.
	cell.call(&"setup", 0, 0, 0, {
		"custom_title": "Tagged Hook",
		"synopsis": "Scene summary",
		"beat_ids": [1],
		"color_tag": "blue"
	})
	cell.call(&"set_selected", true)
	cell.call(&"refresh_panel_style")
	var tagged_pickup_sb: StyleBoxFlat = cell.get_theme_stylebox(&"panel") as StyleBoxFlat
	var sel_bg: Color = matrix_cell_cls.get(&"SELECT_BG_COLOR") as Color
	check_fn.call(
		tagged_pickup_sb != null
		and tagged_pickup_sb.bg_color.is_equal_approx(sel_bg)
		and tagged_pickup_sb.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN)
		and tagged_pickup_sb.border_width_left == 4
		and tagged_pickup_sb.border_width_top == 2,
		"BeatMatrixCell keeps SELECT_BG_COLOR and 4px left stripe when selected, color-tagged, and picked up"
	)

	matrix_cell_cls.call(&"clear_kb_drag_payload")
	cell.call(&"refresh_panel_style")
	var tagged_focus_sb: StyleBoxFlat = cell.get_theme_stylebox(&"panel") as StyleBoxFlat
	check_fn.call(
		tagged_focus_sb != null
		and tagged_focus_sb.bg_color.is_equal_approx(sel_bg)
		and tagged_focus_sb.border_color.is_equal_approx(ThemeBuilder.FOCUS_RING)
		and tagged_focus_sb.border_width_left == 4
		and tagged_focus_sb.border_width_top == 2,
		"BeatMatrixCell keeps SELECT_BG_COLOR and 4px left stripe when selected, color-tagged, and focused"
	)
	check_fn.call(
		listener_events.size() == 2
		and (listener_events[0]["old"] as Dictionary).is_empty()
		and str((listener_events[0]["new"] as Dictionary).get("from_coord", "")) == "a0_r0_c0"
		and str((listener_events[1]["old"] as Dictionary).get("from_coord", "")) == "a0_r0_c0"
		and (listener_events[1]["new"] as Dictionary).is_empty(),
		"BeatMatrixCell payload listener receives old and new payloads on set and clear"
	)
	matrix_cell_cls.call(&"clear_kb_drag_payload_listener", listener_cb)
	cell.call(&"set_selected", false)
	cell.release_focus()


static func _make_mouse_btn_event(
	button_index: MouseButton,
	pressed: bool,
	pos: Vector2 = Vector2(16.0, 16.0),
	shift_pressed: bool = false,
	primary_mod: bool = false
) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = button_index
	ev.pressed = pressed
	ev.position = pos
	ev.shift_pressed = shift_pressed
	if primary_mod:
		if OS.get_name() == "macOS":
			ev.meta_pressed = true
		else:
			ev.ctrl_pressed = true
	return ev


static func _make_key_event(
	keycode: Key,
	shift_pressed: bool = false,
	ctrl_pressed: bool = false
) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.pressed = true
	ev.keycode = keycode
	ev.shift_pressed = shift_pressed
	ev.ctrl_pressed = ctrl_pressed
	return ev


static func _test_richtext_focus_modes(root: Node, check_fn: Callable) -> void:
	var palette_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/propp_palette_panel.gd") as GDScript
	)
	var palette: Control = palette_cls.new()
	root.add_child(palette)
	var preview_rich: RichTextLabel = (
		palette.find_child("SubtypePreviewRich", true, false) as RichTextLabel
	)
	var outline_rich: RichTextLabel = (
		palette.find_child("OutlineRich", true, false) as RichTextLabel
	)
	check_fn.call(
		preview_rich != null and preview_rich.focus_mode == Control.FOCUS_ALL,
		"ProppPalettePanel SubtypePreviewRich uses FOCUS_ALL"
	)
	check_fn.call(
		outline_rich != null and outline_rich.focus_mode == Control.FOCUS_ALL,
		"ProppPalettePanel OutlineRich uses FOCUS_ALL"
	)
	root.remove_child(palette)
	palette.free()

	var diag_cls: GDScript = (
		ResourceLoader.load("res://scripts/ui/structural_diagnostics_panel.gd") as GDScript
	)
	var diag: Control = diag_cls.new()
	root.add_child(diag)
	var issues_rich: RichTextLabel = diag.get(&"_issues_rich") as RichTextLabel
	check_fn.call(
		issues_rich != null and issues_rich.focus_mode == Control.FOCUS_ALL,
		"StructuralDiagnosticsPanel _issues_rich uses FOCUS_ALL"
	)
	root.remove_child(diag)
	diag.free()

	var bl_res: Resource = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	if bl_res is PackedScene:
		var bl_inst: Node = (bl_res as PackedScene).instantiate()
		root.add_child(bl_inst)
		var bt_rich: RichTextLabel = (
			bl_inst.find_child("BacktrackingRichLabel", true, false) as RichTextLabel
		)
		check_fn.call(
			bt_rich != null and bt_rich.focus_mode == Control.FOCUS_ALL,
			"BeatsLibraryTab BacktrackingRichLabel uses FOCUS_ALL"
		)
		root.remove_child(bl_inst)
		bl_inst.free()
	else:
		check_fn.call(false, "beats_library_tab.tscn failed to load for RichTextLabel focus check")

	var pl_res: Resource = ResourceLoader.load("res://scenes/tabs/propp_lab_tab.tscn")
	if pl_res is PackedScene:
		var pl_inst: Node = (pl_res as PackedScene).instantiate()
		root.add_child(pl_inst)
		var seg_rich: RichTextLabel = (
			pl_inst.find_child("SegmentDetailRich", true, false) as RichTextLabel
		)
		check_fn.call(
			seg_rich != null and seg_rich.focus_mode == Control.FOCUS_ALL,
			"ProppLabTab SegmentDetailRich uses FOCUS_ALL"
		)
		root.remove_child(pl_inst)
		pl_inst.free()
	else:
		check_fn.call(false, "propp_lab_tab.tscn failed to load for RichTextLabel focus check")
