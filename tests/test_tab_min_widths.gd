## Headless regression test verifying all workspace tabs fit within 732px inner width.
extends SceneTree

## Maximum inner tab width (768px logical at 150% scale on 1152px window minus 36px shell).
const MAX_TAB_MIN_WIDTH: float = 732.0

## Number of passed assertions.
var _passes: int = 0

## Number of failed assertions.
var _failures: int = 0

## Guard ensuring the async suite starts once on first process frame.
var _started: bool = false


## Kicks off the headless layout minimum-width suite once autoloads are ready.
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


## Runs all workspace tab minimum-width, stretch-ratio, and guardrail checks.
func _run_all() -> void:
	var theme_res: Theme = ResourceLoader.load("res://resources/dark_pro_theme.tres") as Theme
	_check(theme_res != null, "Loaded dark_pro_theme.tres")
	var holder: Control = Control.new()
	holder.theme = theme_res
	root.size = Vector2i(1280, 720)
	root.add_child(holder)

	await _test_all_tabs_fit_budget(holder)
	await _test_book_boulevard_adaptive_columns_and_guards(holder)
	await _test_stretch_ratios_and_scroll_modes(holder)
	await _test_main_topbar_unclipped()
	_test_window_and_scale_guardrails()

	holder.queue_free()
	await process_frame

	print("Tab minimum-width tests complete: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


## Instantiates every workspace tab and subview in EN and RU and asserts min width <= 732px.
func _test_all_tabs_fit_budget(holder: Control) -> void:
	var tab_specs: Array[Array] = [
		["ProjectsTab", "res://scenes/tabs/projects_tab.tscn"],
		["BeatStudioTab", "res://scenes/tabs/beat_studio_tab.tscn"],
		["ScreenplayTab", "res://scenes/tabs/screenplay_tab.tscn"],
		["RefBoardTab", "res://scenes/tabs/ref_board_tab.tscn"],
		["BeatsLibraryTab", "res://scenes/tabs/beats_library_tab.tscn"],
		["ProppLabTab", "res://scenes/tabs/propp_lab_tab.tscn"],
		["FrameworksLessonsTab", "res://scenes/tabs/frameworks_lessons_tab.tscn"],
		["HistoryTab", "res://scenes/tabs/history_tab.tscn"],
		["AISettingsTab", "res://scenes/tabs/ai_settings_tab.tscn"],
		["BeatTimelineEditor", "res://scenes/ui/beat_timeline_editor.tscn"],
	]

	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload is available")
	if ds == null:
		return
	var orig_lang: String = str(ds.get(&"language"))
	for lang_code: String in ["en", "ru"]:
		ds.call(&"set_language", lang_code)
		await process_frame
		for spec: Array in tab_specs:
			var label: String = str(spec[0])
			var path: String = str(spec[1])
			var packed: PackedScene = ResourceLoader.load(path) as PackedScene
			_check(packed != null, "[%s] Loaded scene: %s" % [lang_code, path])
			if packed == null:
				continue
			var inst: Control = packed.instantiate() as Control
			holder.add_child(inst)
			await process_frame
			await process_frame

			var min_w: float = inst.get_combined_minimum_size().x
			_check(
				min_w <= MAX_TAB_MIN_WIDTH,
				"[%s] %s combined min width %.1fpx <= %.1fpx" % [
					lang_code, label, min_w, MAX_TAB_MIN_WIDTH
				]
			)

			if label == "BeatStudioTab":
				await _check_beat_studio_stages(inst, lang_code)
			elif (
				label == "BeatsLibraryTab"
				or label == "ProppLabTab"
				or label == "FrameworksLessonsTab"
			):
				await _check_subview_tabs(inst, label, "MainVBox/SubViewTabs", lang_code)
			elif label == "AISettingsTab":
				await _check_subview_tabs(
					inst, label, "MainScroll/MainVBox/SplitRow/CloudTabs", lang_code
				)

			holder.remove_child(inst)
			inst.queue_free()
			await process_frame
	ds.call(&"set_language", orig_lang)
	await process_frame


## Verifies all three stages of BeatStudioTab fit within the 732px budget.
func _check_beat_studio_stages(tab: Control, lang_code: String = "en") -> void:
	var s1: Control = tab.get_node_or_null("RootVBox/Stage1Pane") as Control
	var s2: Control = tab.get_node_or_null("RootVBox/Stage2Pane") as Control
	var s3: Control = tab.get_node_or_null("RootVBox/Stage3Pane") as Control
	if s1 == null or s2 == null or s3 == null:
		_check(false, "[%s] BeatStudioTab exposes Stage1Pane, Stage2Pane, Stage3Pane" % lang_code)
		return
	var panes: Array[Control] = [s1, s2, s3]
	for idx: int in range(panes.size()):
		for j: int in range(panes.size()):
			panes[j].visible = (j == idx)
		await process_frame
		var w: float = tab.get_combined_minimum_size().x
		_check(
			w <= MAX_TAB_MIN_WIDTH,
			"[%s] BeatStudioTab Stage %d combined min width %.1fpx <= %.1fpx" % [
				lang_code, idx + 1, w, MAX_TAB_MIN_WIDTH
			]
		)


## Iterates a nested TabContainer via `_switch_sub_view` when available and checks <= 732px.
func _check_subview_tabs(
	tab: Control,
	label: String,
	sub_path: String,
	lang_code: String = "en"
) -> void:
	var sub_tabs: TabContainer = tab.get_node_or_null(sub_path) as TabContainer
	if sub_tabs == null:
		_check(false, "[%s] %s has TabContainer at %s" % [lang_code, label, sub_path])
		return
	var has_switcher: bool = tab.has_method(&"_switch_sub_view")
	for i: int in range(sub_tabs.get_tab_count()):
		if has_switcher:
			tab.call(&"_switch_sub_view", i, false)
		else:
			sub_tabs.current_tab = i
		await process_frame
		await process_frame
		var w: float = tab.get_combined_minimum_size().x
		_check(
			w <= MAX_TAB_MIN_WIDTH,
			"[%s] %s subtab %d combined min width %.1fpx <= %.1fpx" % [
				lang_code, label, i, w, MAX_TAB_MIN_WIDTH
			]
		)
		if label == "FrameworksLessonsTab" and i == 2:
			var f_list: ItemList = tab.get_node_or_null("%FormalistList") as ItemList
			var rule_opt: OptionButton = (
				tab.get_node_or_null("%FormalistRuleOption") as OptionButton
			)
			if f_list != null and f_list.item_count > 2 and tab.has_method(&"_display_formalist_topic"):
				tab.call(&"_display_formalist_topic", 2)
				await process_frame
				var fw_rule_w: float = tab.get_combined_minimum_size().x
				_check(
					rule_opt != null and rule_opt.visible,
					"[%s] FrameworksLessonsTab Shklovsky exposes FormalistRuleOption" % lang_code
				)
				_check(
					fw_rule_w <= MAX_TAB_MIN_WIDTH,
					"[%s] FrameworksLessonsTab Formalists+RuleOption %.1fpx <= %.1fpx" % [
						lang_code, fw_rule_w, MAX_TAB_MIN_WIDTH
					]
				)
		elif label == "FrameworksLessonsTab" and i == 3:
			var books_grid: GridContainer = tab.get_node_or_null("%BooksGrid") as GridContainer
			_check(
				books_grid != null and books_grid.get_child_count() > 0,
				"[%s] FrameworksLessonsTab Book Boulevard populated %d cards" % [
					lang_code, books_grid.get_child_count() if books_grid != null else 0
				]
			)


## Verifies adaptive BooksGrid columns across widths, BooksScroll mode, and ColorFilterOption.
func _test_book_boulevard_adaptive_columns_and_guards(holder: Control) -> void:
	var fw_packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/frameworks_lessons_tab.tscn"
	) as PackedScene
	var fw_inst: Control = fw_packed.instantiate() as Control
	holder.add_child(fw_inst)
	await process_frame
	fw_inst.call(&"_switch_sub_view", 3, false)
	await process_frame
	await process_frame

	var books_scroll: ScrollContainer = fw_inst.get_node_or_null(
		"MainVBox/SubViewTabs/BookBoulevardView/BooksScroll"
	) as ScrollContainer
	var books_grid: GridContainer = fw_inst.get_node_or_null("%BooksGrid") as GridContainer
	_check(
		books_scroll != null
		and books_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"FrameworksLessonsTab BooksScroll preserves horizontal_scroll_mode = 0"
	)
	_check(
		books_grid != null and books_grid.get_child_count() > 0,
		"Book Boulevard populates cards for adaptive column check"
	)
	if books_grid != null:
		fw_inst.size = Vector2(732.0, 600.0)
		await process_frame
		await process_frame
		_check(
			books_grid.columns == 3,
			"Book Boulevard uses 3 columns at 732px tab width (got %d)" % books_grid.columns
		)
		fw_inst.size = Vector2(1040.0, 600.0)
		await process_frame
		await process_frame
		_check(
			books_grid.columns == 4,
			"Book Boulevard uses 4 columns at 1040px desktop width (got %d)" % books_grid.columns
		)
		fw_inst.size = Vector2(500.0, 600.0)
		await process_frame
		await process_frame
		_check(
			books_grid.columns == 2,
			"Book Boulevard uses 2 columns at 500px width (got %d)" % books_grid.columns
		)
		fw_inst.size = Vector2(300.0, 600.0)
		await process_frame
		await process_frame
		_check(
			books_grid.columns == 1,
			"Book Boulevard uses 1 column at 300px width (got %d)" % books_grid.columns
		)

	holder.remove_child(fw_inst)
	fw_inst.queue_free()
	await process_frame

	var bs_packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var bs_inst: Control = bs_packed.instantiate() as Control
	holder.add_child(bs_inst)
	await process_frame
	var color_opt: OptionButton = bs_inst.get_node_or_null("%ColorFilterOption") as OptionButton
	_check(
		color_opt != null and color_opt.clip_text and not color_opt.fit_to_longest_item,
		"BeatStudioTab ColorFilterOption sets clip_text = true and fit_to_longest_item = false"
	)
	holder.remove_child(bs_inst)
	bs_inst.queue_free()
	await process_frame


## Verifies stretch ratios and vertical ScrollContainer horizontal_scroll_mode guardrails.
func _test_stretch_ratios_and_scroll_modes(holder: Control) -> void:
	var checks: Array[Array] = [
		["res://scenes/tabs/screenplay_tab.tscn", "RootVBox/MainSplit/OutlinePanel", 0.22],
		[
			"res://scenes/tabs/screenplay_tab.tscn",
			"RootVBox/MainSplit/EditorPreviewSplit/EditorPanel",
			0.6
		],
		[
			"res://scenes/tabs/screenplay_tab.tscn",
			"RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel",
			0.4
		],
		["res://scenes/tabs/projects_tab.tscn", "RootVBox/MainSplit/NewProjectPanel", 0.38],
		["res://scenes/tabs/projects_tab.tscn", "RootVBox/MainSplit/RecentProjectsPanel", 0.62],
		[
			"res://scenes/tabs/beat_studio_tab.tscn",
			"RootVBox/Stage1Pane/Stage1Split/MatrixPane",
			0.74
		],
		["res://scenes/tabs/beat_studio_tab.tscn", "RootVBox/Stage1Pane/Stage1Split/BankPane", 0.26],
		["res://scenes/tabs/beat_studio_tab.tscn", "RootVBox/Stage3Pane/PromptPane", 0.46],
		["res://scenes/tabs/beat_studio_tab.tscn", "RootVBox/Stage3Pane/OutputPane", 0.54],
		[
			"res://scenes/tabs/ai_settings_tab.tscn",
			"MainScroll/MainVBox/SplitRow/OllamaPanel",
			0.56
		],
		["res://scenes/tabs/ai_settings_tab.tscn", "MainScroll/MainVBox/SplitRow/CloudTabs", 0.44],
		["res://scenes/tabs/history_tab.tscn", "RootVBox/MainSplit/TimelinePanel", 0.36],
		["res://scenes/tabs/history_tab.tscn", "RootVBox/MainSplit/InspectorPanel", 0.64],
		["res://scenes/ui/beat_timeline_editor.tscn", "MainSplit/LeftVideoPane", 0.52],
		["res://scenes/ui/beat_timeline_editor.tscn", "MainSplit/RightEditorPane", 0.48],
	]

	var cache: Dictionary = {}
	for row: Array in checks:
		var path: String = str(row[0])
		var node_path: String = str(row[1])
		var expected: float = float(row[2])
		if not cache.has(path):
			var packed: PackedScene = ResourceLoader.load(path) as PackedScene
			var inst: Control = packed.instantiate() as Control
			holder.add_child(inst)
			await process_frame
			cache[path] = inst
		var root_ctrl: Control = cache[path] as Control
		var target: Control = root_ctrl.get_node_or_null(node_path) as Control
		_check(
			target != null and is_equal_approx(target.size_flags_stretch_ratio, expected),
			"%s:%s preserves stretch_ratio %.2f" % [path.get_file(), node_path, expected]
		)

	var ai_tab: Control = cache.get("res://scenes/tabs/ai_settings_tab.tscn") as Control
	if ai_tab != null:
		var main_scroll: ScrollContainer = ai_tab.get_node_or_null("MainScroll") as ScrollContainer
		_check(
			main_scroll != null
			and main_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
			"AISettingsTab MainScroll preserves horizontal_scroll_mode = 0"
		)

	var propp_packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/propp_lab_tab.tscn"
	) as PackedScene
	var propp_inst: Control = propp_packed.instantiate() as Control
	holder.add_child(propp_inst)
	await process_frame
	var left_pane: Control = propp_inst.get_node_or_null(
		"MainVBox/SubViewTabs/PaletteView/PaletteMainSplit/LeftPalettePane"
	) as Control
	var right_pane: Control = propp_inst.get_node_or_null(
		"MainVBox/SubViewTabs/PaletteView/PaletteMainSplit/RightFormulaPane"
	) as Control
	var outline_scroll: ScrollContainer = propp_inst.get_node_or_null(
		"MainVBox/SubViewTabs/PaletteView/PaletteMainSplit/RightFormulaPane/OutlineScroll"
	) as ScrollContainer
	_check(
		left_pane != null and is_equal_approx(left_pane.size_flags_stretch_ratio, 0.54),
		"ProppPalettePanel LeftPalettePane preserves stretch_ratio 0.54"
	)
	_check(
		right_pane != null and is_equal_approx(right_pane.size_flags_stretch_ratio, 0.46),
		"ProppPalettePanel RightFormulaPane preserves stretch_ratio 0.46"
	)
	_check(
		outline_scroll != null
		and outline_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"ProppPalettePanel OutlineScroll preserves horizontal_scroll_mode = 0"
	)
	holder.remove_child(propp_inst)
	propp_inst.queue_free()

	for inst_var: Variant in cache.values():
		var ctrl: Control = inst_var as Control
		if ctrl != null:
			holder.remove_child(ctrl)
			ctrl.queue_free()
	await process_frame


## Verifies Main.RootVBox grows downward and TopBar stays unclipped on ProjectsTab & ProppLabTab.
func _test_main_topbar_unclipped() -> void:
	var prev_size: Vector2i = root.size
	root.size = Vector2i(1280, 720)
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(main_packed != null, "Loaded res://scenes/main.tscn for TopBar clip check")
	if main_packed == null:
		root.size = prev_size
		return
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	await process_frame
	await process_frame

	var root_vbox: Control = main_ui.get_node_or_null("RootVBox") as Control
	var top_bar: Control = main_ui.get_node_or_null("RootVBox/TopBar") as Control
	var header_box: Node = main_ui.get_node_or_null("RootVBox/TopBar/Margin/HeaderHBox")
	var nav_row: Node = main_ui.get_node_or_null("RootVBox/TopBar/Margin/HeaderHBox/NavRow")
	_check(
		root_vbox != null and root_vbox.grow_vertical == Control.GROW_DIRECTION_END,
		"Main.RootVBox.grow_vertical == Control.GROW_DIRECTION_END"
	)
	_check(
		header_box is HFlowContainer and nav_row is HFlowContainer,
		"Main TopBar HeaderHBox and NavRow are HFlowContainers"
	)
	_check(
		main_ui.get_node_or_null("RootVBox/TopBar/Margin/HeaderHBox/AppTitle") == null
		and main_ui.get_node_or_null("RootVBox/TopBar/Margin/HeaderHBox/TitleSep") == null,
		"Main TopBar removed AppTitle and TitleSep"
	)
	_check(
		top_bar != null and top_bar.position.y >= 0.0 and root_vbox.position.y >= 0.0,
		"Main TopBar stays unclipped (position.y >= 0) with ProjectsTab mounted"
	)

	var neighbors_ok: bool = nav_row != null and nav_row.get_child_count() == 10
	if neighbors_ok:
		for child: Node in nav_row.get_children():
			if child is Button:
				var btn: Button = child as Button
				if btn.focus_neighbor_left.is_empty() or btn.focus_neighbor_right.is_empty():
					neighbors_ok = false
	_check(neighbors_ok, "NavRow keeps focus_neighbor_left/right across all 10 buttons")

	var dpi_before: int = int(main_ui.get(&"_scale_bounds_apply_count"))
	main_ui.notification(Node.NOTIFICATION_WM_DPI_CHANGE)
	var dpi_after: int = int(main_ui.get(&"_scale_bounds_apply_count"))
	var dpi_clamped: bool = bool(main_ui.get(&"_last_scale_bounds_clamped"))
	_check(
		dpi_after == dpi_before + 1 and not dpi_clamped,
		"NOTIFICATION_WM_DPI_CHANGE triggers _apply_window_scale_and_bounds(false)"
	)

	var data_store: Node = root.get_node_or_null("DataStore")
	var prev_lang: String = str(data_store.get(&"language")) if data_store != null else "en"
	var topbar_cases: Array[Array] = [
		["1440x860@125%", Vector2i(1152, 688)],
		["1440x860@150%", Vector2i(960, 573)],
		["1280x720@125%", Vector2i(1024, 576)],
		["1280x720@150%", Vector2i(853, 480)],
	]
	for lang: String in ["en", "ru"]:
		if data_store != null:
			data_store.call(&"set_language", lang)
		for tc: Array in topbar_cases:
			var case_lbl: String = str(tc[0])
			var vp_sz: Vector2i = tc[1] as Vector2i
			root.size = vp_sz
			await process_frame
			await process_frame
			var all_btns: Array[Button] = []
			if nav_row != null:
				for ch: Node in nav_row.get_children():
					if ch is Button:
						all_btns.append(ch as Button)
			if header_box != null:
				for ch: Node in header_box.get_children():
					if ch is Button:
						all_btns.append(ch as Button)
			var all_inside: bool = all_btns.size() == 15
			for b: Button in all_btns:
				var r: Rect2 = b.get_global_rect()
				if r.position.x < -1.0 or r.end.x > float(vp_sz.x) + 1.0 or r.size.x <= 0.0:
					all_inside = false
			_check(
				all_inside and top_bar != null and top_bar.position.y >= 0.0,
				"All 15 TopBar buttons fit inside %s logical viewport (%s)" % [
					case_lbl, lang.to_upper()
				]
			)
	if data_store != null:
		data_store.call(&"set_language", prev_lang)
	root.size = Vector2i(1280, 720)
	await process_frame

	main_ui.call(&"select_tab", 6)
	await process_frame
	await process_frame
	_check(
		top_bar != null and top_bar.position.y >= 0.0 and root_vbox.position.y >= 0.0,
		"Main TopBar stays unclipped (position.y >= 0) with ProppLabTab mounted"
	)

	root.size = Vector2i(800, 493)
	await process_frame
	await process_frame
	_check(
		top_bar != null and top_bar.position.y >= 0.0 and root_vbox.position.y >= 0.0,
		"Main TopBar stays unclipped at 800x493 logical viewport with ProppLabTab mounted"
	)
	main_ui.call(&"select_tab", 0)
	await process_frame
	await process_frame
	_check(
		top_bar != null and top_bar.position.y >= 0.0 and root_vbox.position.y >= 0.0,
		"Main TopBar stays unclipped at 800x493 logical viewport with ProjectsTab mounted"
	)

	root.remove_child(main_ui)
	main_ui.queue_free()
	root.size = prev_size
	await process_frame


## Verifies BASE_MIN_WINDOW_SIZE and UI_SCALE_PRESETS constants remain untouched.
func _test_window_and_scale_guardrails() -> void:
	var main_gd: GDScript = ResourceLoader.load("res://scripts/main.gd") as GDScript
	var ai_gd: GDScript = ResourceLoader.load("res://scripts/tabs/ai_settings_tab.gd") as GDScript
	var base_min: Variant = main_gd.get_script_constant_map().get("BASE_MIN_WINDOW_SIZE")
	_check(
		base_min is Vector2i and (base_min as Vector2i) == Vector2i(1200, 740),
		"MainController.BASE_MIN_WINDOW_SIZE remains Vector2i(1200, 740)"
	)
	var presets: Variant = ai_gd.get_script_constant_map().get("UI_SCALE_PRESETS")
	var has_150: bool = false
	if presets is Array:
		var arr: Array = presets
		for item: Variant in arr:
			if item is float and is_equal_approx(float(item), 1.5):
				has_150 = true
	_check(has_150, "AISettingsTab.UI_SCALE_PRESETS still includes 1.50")

	var min_1x: Variant = main_gd.call(&"compute_responsive_min_size", Vector2i(1366, 768))
	var min_2560_15: Variant = main_gd.call(
		&"compute_responsive_min_size", Vector2i(2560, 1440), 1.5
	)
	var min_1920_15: Variant = main_gd.call(
		&"compute_responsive_min_size", Vector2i(1920, 1080), 1.5
	)
	var min_1440_125: Variant = main_gd.call(
		&"compute_responsive_min_size", Vector2i(1440, 860), 1.25
	)
	_check(
		min_1x is Vector2i and Vector2i(min_1x) == Vector2i(1200, 691),
		"compute_responsive_min_size(1366x768) defaults to 1.0x and clamps to 90%"
	)
	_check(
		min_2560_15 is Vector2i and Vector2i(min_2560_15) == Vector2i(1800, 1110),
		"compute_responsive_min_size(2560x1440, 1.5) scales BASE_MIN_WINDOW_SIZE by 1.5x"
	)
	_check(
		min_1920_15 is Vector2i and Vector2i(min_1920_15) == Vector2i(1728, 972),
		"compute_responsive_min_size(1920x1080, 1.5) clamps scaled min_size to 90% usable"
	)
	_check(
		min_1440_125 is Vector2i and Vector2i(min_1440_125) == Vector2i(1296, 774),
		"compute_responsive_min_size(1440x860, 1.25) clamps scaled min_size to 90% usable"
	)


## Records assertion result and prints failure details.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures += 1
		printerr("FAIL: ", label)
