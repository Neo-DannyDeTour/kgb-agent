## Regression tests for v1.4 projects-theme changes: borderless TabContainer,
## click-only structure preset details, and Recent Projects Open Project Folder.
extends SceneTree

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
	_test_borderless_tab_panel_theme()
	await _test_projects_tab_interactions()
	_test_margin_trim()
	print("projects-theme v1.4 tests complete: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures += 1
		printerr("FAIL: %s" % msg)


func _assert_borderless_panel(sb: StyleBox, label: String) -> void:
	var flat: StyleBoxFlat = sb as StyleBoxFlat
	_check(flat != null, "%s is StyleBoxFlat" % label)
	if flat == null:
		return
	_check(
		flat.border_width_left == 0
		and flat.border_width_top == 0
		and flat.border_width_right == 0
		and flat.border_width_bottom == 0,
		"%s has 0 border widths" % label
	)
	_check(
		flat.corner_radius_top_left == 0
		and flat.corner_radius_top_right == 0
		and flat.corner_radius_bottom_right == 0
		and flat.corner_radius_bottom_left == 0,
		"%s has 0 corner radii" % label
	)
	_check(
		is_zero_approx(flat.content_margin_left)
		and is_zero_approx(flat.content_margin_top)
		and is_zero_approx(flat.content_margin_right)
		and is_zero_approx(flat.content_margin_bottom),
		"%s has 0 content margins" % label
	)
	_check(not flat.draw_center, "%s has draw_center = false" % label)


func _test_borderless_tab_panel_theme() -> void:
	var built: Theme = ThemeBuilder.build_dark_pro_theme()
	for tab_type: StringName in [&"TabContainer", &"TabBar"]:
		_assert_borderless_panel(built.get_stylebox(&"panel", tab_type), "built %s" % tab_type)

	ThemeBuilder.apply_glass_mode(built, true)
	for tab_type: StringName in [&"TabContainer", &"TabBar"]:
		_assert_borderless_panel(built.get_stylebox(&"panel", tab_type), "glass %s" % tab_type)

	ThemeBuilder.apply_glass_mode(built, false)
	for tab_type: StringName in [&"TabContainer", &"TabBar"]:
		_assert_borderless_panel(built.get_stylebox(&"panel", tab_type), "solid %s" % tab_type)

	var saved: Theme = ResourceLoader.load("res://resources/dark_pro_theme.tres") as Theme
	_check(saved != null, "dark_pro_theme.tres loads")
	if saved != null:
		for tab_type: StringName in [&"TabContainer", &"TabBar"]:
			_assert_borderless_panel(saved.get_stylebox(&"panel", tab_type), "saved %s" % tab_type)


func _test_projects_tab_interactions() -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn") as PackedScene
	_check(packed != null, "Loaded projects_tab.tscn")
	if packed == null:
		return
	var tab: Control = packed.instantiate() as Control
	root.add_child(tab)
	await process_frame

	var panel: PanelContainer = tab.get_node_or_null(
		"RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetInfoPanel"
	) as PanelContainer
	var badge: Button = tab.get_node_or_null(
		"RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetRow/PresetInfoBadge"
	) as Button
	var opt: OptionButton = tab.get_node_or_null(
		"RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetRow/StructurePresetOption"
	) as OptionButton
	var rich: RichTextLabel = tab.get_node_or_null(
		"RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetInfoPanel/PresetInfoRich"
	) as RichTextLabel

	_check(panel != null and badge != null and opt != null and rich != null, "Preset nodes exist")
	if panel != null and badge != null and opt != null and rich != null:
		_check(not panel.visible, "PresetInfoPanel starts hidden")
		_check(
			badge.tooltip_text == "Click for structure preset details"
			or badge.tooltip_text == "Нажмите для деталей пресета структуры",
			"PresetInfoBadge tooltip updated (got: %s)" % badge.tooltip_text
		)

		opt.mouse_entered.emit()
		badge.mouse_entered.emit()
		await process_frame
		_check(not panel.visible, "Hovering preset/badge does not open PresetInfoPanel")

		opt.get_popup().id_focused.emit(2)
		await process_frame
		_check(not panel.visible, "Focusing preset popup item does not open PresetInfoPanel")

		opt.item_selected.emit(2)
		await process_frame
		_check(not panel.visible, "Selecting preset does not force PresetInfoPanel open")
		_check(rich.text.length() > 0, "Selecting preset still updates PresetInfoRich content")

		badge.button_pressed = true
		await process_frame
		_check(panel.visible, "Toggling badge ON opens PresetInfoPanel")

		badge.mouse_exited.emit()
		opt.mouse_exited.emit()
		opt.get_popup().popup_hide.emit()
		await process_frame
		_check(panel.visible, "Mouse exit / popup hide does not auto-close toggled panel")

		badge.button_pressed = false
		await process_frame
		_check(not panel.visible, "Toggling badge OFF closes PresetInfoPanel")

	var card: PanelContainer = tab.call(
		"_build_project_card", {"id": "proj_test_v14", "title": "Test"}
	) as PanelContainer
	_check(card != null, "Built project card")
	if card != null:
		var more_btn: MenuButton = card.find_child("MoreActionsBtn", true, false) as MenuButton
		_check(more_btn != null, "Card has MoreActionsBtn")
		if more_btn != null:
			var popup: PopupMenu = more_btn.get_popup()
			var idx: int = popup.get_item_index(2)
			_check(idx >= 0, "MoreActionsBtn popup has item id 2")
			if idx >= 0:
				var txt: String = popup.get_item_text(idx)
				_check(
					txt == "Open Project Folder" or txt == "Открыть папку проекта",
					"Item 2 label is Open Project Folder (got: %s)" % txt
				)
		card.queue_free()

	tab.queue_free()
	await process_frame


func _test_margin_trim() -> void:
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(main_packed != null, "Loaded main.tscn")
	if main_packed != null:
		var main_inst: Control = main_packed.instantiate() as Control
		var cm: MarginContainer = main_inst.get_node_or_null(
			"RootVBox/ContentMargin"
		) as MarginContainer
		_check(cm != null, "main.tscn has ContentMargin")
		if cm != null:
			_check(
				cm.get_theme_constant(&"margin_left") == 4
				and cm.get_theme_constant(&"margin_top") == 2
				and cm.get_theme_constant(&"margin_right") == 4
				and cm.get_theme_constant(&"margin_bottom") == 4,
				"ContentMargin trimmed to 4/2/4/4"
			)
		main_inst.queue_free()

	var tabs: Array[String] = [
		"res://scenes/tabs/projects_tab.tscn",
		"res://scenes/tabs/propp_lab_tab.tscn",
		"res://scenes/tabs/beat_studio_tab.tscn",
		"res://scenes/tabs/screenplay_tab.tscn",
		"res://scenes/tabs/history_tab.tscn",
		"res://scenes/tabs/ai_settings_tab.tscn",
	]
	for path: String in tabs:
		var ps: PackedScene = ResourceLoader.load(path) as PackedScene
		if ps == null:
			_check(false, "Load %s" % path)
			continue
		var inst: MarginContainer = ps.instantiate() as MarginContainer
		_check(
			inst != null
			and inst.get_theme_constant(&"margin_left") == 4
			and inst.get_theme_constant(&"margin_top") == 2
			and inst.get_theme_constant(&"margin_right") == 4
			and inst.get_theme_constant(&"margin_bottom") == 4,
			"%s root margins trimmed to 4/2/4/4" % path.get_file()
		)
		if inst != null:
			inst.queue_free()
