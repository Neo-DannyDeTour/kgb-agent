extends RefCounted
## Smoke checks for PR #45 keyboard focus on custom widgets.


static func _test_keyboard_focus_controls(root: Node, check_fn: Callable) -> void:
	var RefCardCls: GDScript = ResourceLoader.load("res://scripts/ui/ref_image_card.gd") as GDScript
	var RefCanvasCls: GDScript = ResourceLoader.load("res://scripts/ui/ref_canvas.gd") as GDScript
	var MatrixCellCls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	var BankCardCls: GDScript = ResourceLoader.load("res://scripts/ui/beat_bank_card.gd") as GDScript

	var card: Control = RefCardCls.new()
	root.add_child(card)
	card.call(&"hydrate_ui")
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
		check_fn.call(
			slider != null
			and slider.value_changed.is_connected(Callable(vp_inst, &"_on_seek_value_changed")),
			"VideoClipPlayer connects SeekSlider.value_changed"
		)
		root.remove_child(vp_inst)
		vp_inst.free()
