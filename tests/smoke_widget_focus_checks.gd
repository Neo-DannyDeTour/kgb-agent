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
		var dot: Node = main_inst.find_child("StatusDot", true, false)
		check_fn.call(
			dot is Button and (dot as Button).focus_mode == Control.FOCUS_ALL,
			"Main StatusDot is a focusable Button"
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
