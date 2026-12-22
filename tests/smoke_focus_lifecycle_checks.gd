extends RefCounted
## Smoke checks for PR #32 FocusLifecycle helper.

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")


static func _test_focus_lifecycle(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if main_res is PackedScene:
		var main_packed: PackedScene = main_res
		var main_inst: Node = main_packed.instantiate()
		root.add_child(main_inst)
		var nav_row: Node = main_inst.find_child("NavRow", true, false)
		var neighbors_ok: bool = nav_row != null and nav_row.get_child_count() == 9
		if neighbors_ok:
			for child: Node in nav_row.get_children():
				if child is Button:
					var btn: Button = child
					if btn.focus_neighbor_left.is_empty() or btn.focus_neighbor_right.is_empty():
						neighbors_ok = false
		check_fn.call(neighbors_ok, "NavRow wires focus_neighbor_left/right across all 9 buttons")
		root.remove_child(main_inst)
		main_inst.free()
	else:
		check_fn.call(false, "main.tscn failed to load for focus check")

	var box: VBoxContainer = VBoxContainer.new()
	root.add_child(box)
	var b1: Button = Button.new()
	var b2: Button = Button.new()
	FocusLifecycleCls.tag_list_control(b1, "item_1", "edit")
	FocusLifecycleCls.tag_list_control(b2, "item_2", "delete")
	box.add_child(b1)
	box.add_child(b2)
	b2.grab_focus()
	var state: Dictionary = FocusLifecycleCls.capture_list_focus(box)
	check_fn.call(
		bool(state.get("had_focus", false))
		and str(state.get("key", "")) == "item_2"
		and str(state.get("role", "")) == "delete"
		and int(state.get("index", -1)) == 1,
		"FocusLifecycle.capture_list_focus records key, role, and index"
	)
	check_fn.call(
		FocusLifecycleCls.find_first_focusable(box) == b1,
		"FocusLifecycle.find_first_focusable finds first visible enabled button"
	)
	root.remove_child(box)
	box.free()
