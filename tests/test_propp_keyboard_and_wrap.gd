## Headless regression test for Propp Lab keyboard tale chips, focus preservation,
## filtered palette button focus/contrast, distinct selection styling, and Russian ViewModeRow wrap.
extends SceneTree

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const ContrastCls = preload("res://tests/smoke_theme_contrast.gd")
const PROPP_LAB_SCENE: String = "res://scenes/tabs/propp_lab_tab.tscn"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _run_all() -> void:
	var data_store: Node = root.get_node_or_null("DataStore")
	var prev_lang: String = str(data_store.get(&"language")) if data_store != null else "en"
	if data_store != null:
		data_store.set(&"language", "en")

	var theme_res: Theme = ResourceLoader.load("res://resources/dark_pro_theme.tres") as Theme
	_check(theme_res != null, "Loaded dark_pro_theme.tres")

	var holder: Control = Control.new()
	holder.theme = theme_res
	holder.set_anchors_preset(Control.PRESET_TOP_LEFT)
	holder.size = Vector2(1100.0, 760.0)
	root.size = Vector2i(1280, 800)
	root.add_child(holder)

	var packed: PackedScene = ResourceLoader.load(PROPP_LAB_SCENE) as PackedScene
	_check(packed != null, "Loaded propp_lab_tab.tscn")
	if packed != null:
		var lab: Control = packed.instantiate() as Control
		lab.set_anchors_preset(Control.PRESET_FULL_RECT)
		holder.add_child(lab)
		await process_frame
		await process_frame

		await _test_keyboard_tale_chips_and_back_focus(lab, data_store)
		await _test_phase_legend_chip_focus_retention(lab)
		await _test_filtered_palette_focus_and_contrast(lab)
		await _test_selected_border_distinct_from_focus_ring(lab)
		await _test_russian_view_mode_row_wrapping(holder, lab, data_store)

		holder.remove_child(lab)
		lab.queue_free()
		await process_frame

	if data_store != null:
		data_store.set(&"language", prev_lang)
	holder.queue_free()
	await process_frame

	print(
		"Propp Lab keyboard & wrap tests complete: %d passed, %d failed" % [_passes, _failures]
	)
	quit(0 if _failures == 0 else 1)


func _test_keyboard_tale_chips_and_back_focus(lab: Control, data_store: Node) -> void:
	var palette: Control = lab.call(&"get_palette_panel") as Control
	var sub_tabs: TabContainer = lab.get_node_or_null("MainVBox/SubViewTabs") as TabContainer
	var vp: Viewport = lab.get_viewport()

	# Find a Propp symbol whose example references at least one known tale (e.g. "A").
	palette.call(&"select_symbol_preview", "A")
	await process_frame
	var tale_box: Control = palette.find_child("TaleLinksBox", true, false) as Control
	var tale_flow: HFlowContainer = palette.find_child(
		"TaleLinksFlow", true, false
	) as HFlowContainer
	_check(
		tale_box != null and tale_box.visible and tale_flow != null
		and tale_flow.get_child_count() > 0,
		"SubtypeInspectorPanel renders visible TaleLinksBox with tale chips for symbol A"
	)

	var first_chip: Button = (
		tale_flow.get_child(0) as Button
		if (tale_flow != null and tale_flow.get_child_count() > 0) else null
	)
	_check(
		first_chip != null and FocusLifecycleCls.is_focusable(first_chip),
		"Tale action chip is focusable via keyboard Tab (FOCUS_ALL, enabled, visible)"
	)

	# Verify Enter key activates focused tale chip, emits tale_link_clicked, and opens Full Tale.
	var emitted_keys: Array[String] = []
	var on_link: Callable = func(k: String) -> void:
		emitted_keys.append(k)
	palette.connect(&"tale_link_clicked", on_link)

	if first_chip != null:
		first_chip.grab_focus()
		await process_frame
		_check(
			vp.gui_get_focus_owner() == first_chip,
			"Tale chip accepts keyboard focus"
		)
		_press_key(vp, KEY_ENTER)
		await process_frame
		await process_frame

	_check(
		not emitted_keys.is_empty()
		and sub_tabs != null and sub_tabs.current_tab == 1
		and int(lab.call(&"get_examples_view_mode")) == 2,
		"Pressing Enter on tale chip emits tale_link_clicked and opens Full Tale mode"
	)

	var back_btn: Button = lab.find_child("BackToPaletteBtn", true, false) as Button
	_check(
		back_btn != null and back_btn.visible and back_btn.text == "← Back",
		"BackToPaletteBtn is visible with localized EN label"
	)

	# Activate BackToPaletteBtn via keyboard Space and verify focus restores to symbol A button.
	var btn_a: Button = palette.call(&"get_palette_button", "A") as Button
	if back_btn != null:
		back_btn.grab_focus()
		await process_frame
		_press_key(vp, KEY_SPACE)
		var sync_owner: Control = vp.gui_get_focus_owner()
		await process_frame
		var post_owner: Control = vp.gui_get_focus_owner()
		_check(
			not back_btn.visible
			and sub_tabs != null and sub_tabs.current_tab == 0
			and sync_owner == btn_a and post_owner == btn_a,
			"Activating BackToPaletteBtn hides button without null focus and focuses symbol A"
		)

	# Verify Space key also activates a tale chip.
	emitted_keys.clear()
	var chip_again: Button = (
		tale_flow.get_child(0) as Button
		if (tale_flow != null and tale_flow.get_child_count() > 0) else null
	)
	if chip_again != null:
		chip_again.grab_focus()
		await process_frame
		_press_key(vp, KEY_SPACE)
		await process_frame
		_check(
			not emitted_keys.is_empty() and sub_tabs != null and sub_tabs.current_tab == 1,
			"Pressing Space on tale chip emits tale_link_clicked and opens Full Tale mode"
		)

	# Verify fallback to FuncSearchEdit when returning if the original symbol button is disabled.
	var search_edit: LineEdit = palette.find_child("FuncSearchEdit", true, false) as LineEdit
	if btn_a != null:
		btn_a.disabled = true
		btn_a.focus_mode = Control.FOCUS_NONE
	if back_btn != null:
		back_btn.grab_focus()
		await process_frame
		back_btn.emit_signal(&"pressed")
		await process_frame
		_check(
			vp.gui_get_focus_owner() == search_edit,
			"BackToPaletteBtn falls back to FuncSearchEdit when return symbol button is disabled"
		)
	if btn_a != null:
		btn_a.disabled = false
		btn_a.focus_mode = Control.FOCUS_ALL

	# Verify pointer BBCode meta_clicked still emits tale_link_clicked.
	emitted_keys.clear()
	var preview_rich: RichTextLabel = palette.find_child(
		"SubtypePreviewRich", true, false
	) as RichTextLabel
	var meta_map_var: Variant = palette.get(&"_tale_key_by_meta_id")
	var first_meta_id: String = ""
	if meta_map_var is Dictionary and not (meta_map_var as Dictionary).is_empty():
		first_meta_id = str((meta_map_var as Dictionary).keys()[0])
	if preview_rich != null and not first_meta_id.is_empty():
		preview_rich.emit_signal(&"meta_clicked", "tale:" + first_meta_id)
		await process_frame
		_check(
			not emitted_keys.is_empty(),
			"Pointer BBCode meta_clicked in SubtypePreviewRich still emits tale_link_clicked"
		)
	if back_btn != null and back_btn.visible:
		back_btn.emit_signal(&"pressed")
		await process_frame

	# Verify utility symbol without tales hides TaleLinksBox.
	palette.call(&"select_symbol_preview", "X")
	await process_frame
	_check(
		tale_box != null and not tale_box.visible,
		"TaleLinksBox hides when selected symbol has no referenced tales"
	)

	# Verify Russian tale chip localization.
	if data_store != null:
		data_store.set(&"language", "ru")
	lab.call(&"_on_language_changed", "ru")
	palette.call(&"select_symbol_preview", "A")
	await process_frame
	var tale_hdr: Label = palette.find_child("TaleLinksHeader", true, false) as Label
	var ru_chip: Button = (
		tale_flow.get_child(0) as Button
		if (tale_flow != null and tale_flow.get_child_count() > 0) else null
	)
	_check(
		tale_hdr != null and tale_hdr.text.contains("сказк")
		and ru_chip != null and ru_chip.text.contains("№"),
		"TaleLinksHeader and tale chips localize cleanly in Russian"
	)

	if palette.is_connected(&"tale_link_clicked", on_link):
		palette.disconnect(&"tale_link_clicked", on_link)
	if data_store != null:
		data_store.set(&"language", "en")
	lab.call(&"_on_language_changed", "en")
	await process_frame


func _test_phase_legend_chip_focus_retention(lab: Control) -> void:
	var palette: Control = lab.call(&"get_palette_panel") as Control
	var legend_flow: HFlowContainer = palette.find_child(
		"PhaseLegendFlow", true, false
	) as HFlowContainer
	var vp: Viewport = lab.get_viewport()
	_check(
		legend_flow != null and legend_flow.get_child_count() == 8,
		"PhaseLegendFlow renders all 8 phase chips"
	)
	if legend_flow == null or legend_flow.get_child_count() < 3:
		return

	var chip: Button = legend_flow.get_child(2) as Button
	chip.grab_focus()
	await process_frame
	_press_key(vp, KEY_ENTER)
	var owner_on_sync: Control = vp.gui_get_focus_owner()
	await process_frame
	var owner_on_post: Control = vp.gui_get_focus_owner()
	_check(
		owner_on_sync == chip and owner_on_post == chip and chip.button_pressed,
		"Activating a PhaseLegendFlow chip keeps gui_get_focus_owner() on that same chip (on)"
	)

	# Toggle off again and verify focus stays on the same chip.
	_press_key(vp, KEY_SPACE)
	var owner_off_sync: Control = vp.gui_get_focus_owner()
	await process_frame
	var owner_off_post: Control = vp.gui_get_focus_owner()
	_check(
		owner_off_sync == chip and owner_off_post == chip and not chip.button_pressed,
		"Toggling a PhaseLegendFlow chip off keeps gui_get_focus_owner() on that same chip (off)"
	)


func _test_filtered_palette_focus_and_contrast(lab: Control) -> void:
	var palette: Control = lab.call(&"get_palette_panel") as Control
	var search_edit: LineEdit = palette.find_child("FuncSearchEdit", true, false) as LineEdit
	var btn_a: Button = palette.call(&"get_palette_button", "A") as Button
	var btn_w: Button = palette.call(&"get_palette_button", "W") as Button
	var vp: Viewport = lab.get_viewport()

	# Focus W, then filter to "villainy" (matches A, excludes W).
	btn_w.grab_focus()
	await process_frame
	search_edit.text = "villainy"
	palette.call(&"_apply_palette_filter", true)
	await process_frame

	var owner_after_filter: Control = vp.gui_get_focus_owner()
	_check(
		not btn_a.disabled and btn_a.focus_mode == Control.FOCUS_ALL
		and btn_w.disabled and btn_w.focus_mode == Control.FOCUS_NONE
		and is_equal_approx(btn_w.modulate.a, 1.0),
		"Active search filter disables non-matching button W with FOCUS_NONE and opaque modulate"
	)
	_check(
		owner_after_filter != null and owner_after_filter != btn_w
		and FocusLifecycleCls.is_focusable(owner_after_filter),
		"Filtering out focused button W hands focus off cleanly to a valid focusable control"
	)

	# Check opaque disabled button contrast ratio >= 4.5:1.
	var dis_box: StyleBoxFlat = btn_w.get_theme_stylebox(&"disabled") as StyleBoxFlat
	var dis_fg: Color = btn_w.get_theme_color(&"font_disabled_color")
	var ratio_bg: float = (
		ContrastCls.contrast_ratio(dis_fg, dis_box.bg_color) if dis_box != null else 0.0
	)
	var ratio_panel: float = ContrastCls.contrast_ratio(dis_fg, ThemeBuilder.BG_PANEL)
	_check(
		dis_box != null and dis_box.bg_color.a >= 0.999 and dis_fg.a >= 0.999
		and ratio_bg >= 4.5 and ratio_panel >= 4.5,
		"Disabled palette button uses opaque muted styling >= 4.5:1 (bg=%.2f:1, panel=%.2f:1)" % [
			ratio_bg, ratio_panel
		]
	)

	# Zero-match search while a symbol button holds focus falls back to FuncSearchEdit.
	btn_a.grab_focus()
	await process_frame
	search_edit.text = "zzzz_no_match_propp"
	palette.call(&"_apply_palette_filter", true)
	await process_frame
	_check(
		btn_a.disabled and btn_a.focus_mode == Control.FOCUS_NONE
		and vp.gui_get_focus_owner() == search_edit,
		"Zero-match filter hands focus from excluded symbol button to FuncSearchEdit"
	)

	# Clear filter restores enabled FOCUS_ALL on all buttons.
	search_edit.text = ""
	palette.call(&"_apply_palette_filter", false)
	await process_frame
	_check(
		not btn_a.disabled and btn_a.focus_mode == Control.FOCUS_ALL
		and not btn_w.disabled and btn_w.focus_mode == Control.FOCUS_ALL,
		"Clearing search filter restores enabled FOCUS_ALL on palette buttons"
	)


func _test_selected_border_distinct_from_focus_ring(lab: Control) -> void:
	var palette: Control = lab.call(&"get_palette_panel") as Control
	palette.call(&"select_symbol_preview", "A")
	await process_frame
	var btn_a: Button = palette.call(&"get_palette_button", "A") as Button
	var pressed_box: StyleBoxFlat = btn_a.get_theme_stylebox(&"pressed") as StyleBoxFlat
	var pal_scr: GDScript = palette.get_script() as GDScript
	var phase_col: Color = pal_scr.call(&"get_phase_color", "Complication") as Color
	_check(
		pressed_box != null
		and not pressed_box.border_color.is_equal_approx(ThemeBuilder.FOCUS_RING)
		and pressed_box.border_color.is_equal_approx(phase_col),
		"Selected palette button uses phase accent border instead of ThemeBuilder.FOCUS_RING"
	)


func _test_russian_view_mode_row_wrapping(
	holder: Control,
	lab: Control,
	data_store: Node
) -> void:
	if data_store != null:
		data_store.set(&"language", "ru")
	lab.call(&"_on_language_changed", "ru")
	lab.call(&"_switch_sub_view", 1, false)
	var back_btn: Button = lab.find_child("BackToPaletteBtn", true, false) as Button
	if back_btn != null:
		back_btn.visible = true

	var examples_view: Control = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView"
	) as Control
	var mode_row: Control = lab.get_node_or_null(
		"MainVBox/SubViewTabs/ExamplesView/ViewModeRow"
	) as Control
	_check(
		mode_row is HFlowContainer and back_btn != null and back_btn.text == "← Назад",
		"ViewModeRow is HFlowContainer and BackToPaletteBtn uses Russian localization"
	)

	for width_px: float in [540.0, 600.0, 720.0]:
		holder.size = Vector2(width_px, 760.0)
		await process_frame
		await process_frame
		await process_frame
		var view_right: float = examples_view.get_global_rect().end.x
		var all_fit: bool = true
		var max_right: float = 0.0
		for child: Node in mode_row.get_children():
			if child is Control:
				var ctrl: Control = child
				if ctrl.visible:
					var r: float = ctrl.get_global_rect().end.x
					max_right = maxf(max_right, r)
					if r > view_right + 1.0:
						all_fit = false
		_check(
			all_fit,
			"Russian ViewModeRow buttons fit inside ExamplesView at %.0fpx (max=%.1f <= %.1f)" % [
				width_px, max_right, view_right
			]
		)


func _press_key(vp: Viewport, keycode: Key) -> void:
	var ev_down: InputEventKey = InputEventKey.new()
	ev_down.keycode = keycode
	ev_down.physical_keycode = keycode
	ev_down.pressed = true
	vp.push_input(ev_down)
	var ev_up: InputEventKey = InputEventKey.new()
	ev_up.keycode = keycode
	ev_up.physical_keycode = keycode
	ev_up.pressed = false
	vp.push_input(ev_up)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)
