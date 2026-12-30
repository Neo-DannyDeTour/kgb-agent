## Headless regression test for responsive Propp columns, Beat Studio pane defaults,
## wrapping AI Settings General rows, and clipped/tooltip-synced dropdowns.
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
	var data_store: Node = root.get_node_or_null("DataStore")
	var prev_lang: String = str(data_store.get(&"language")) if data_store != null else "en"
	var theme_res: Theme = ResourceLoader.load("res://resources/dark_pro_theme.tres") as Theme
	_check(theme_res != null, "Loaded dark_pro_theme.tres")

	var holder: Control = Control.new()
	holder.theme = theme_res
	holder.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.size = Vector2i(1280, 800)
	root.add_child(holder)

	await _test_beat_studio_propp_and_split_defaults(holder, data_store)
	await _test_ai_settings_wrapping_and_dropdowns(holder, data_store)
	await _test_screenplay_draft_mode_dropdown(holder, data_store)

	if data_store != null:
		data_store.set(&"language", prev_lang)
	holder.queue_free()
	await process_frame

	print(
		"Responsive Propp & Settings tests complete: %d passed, %d failed" % [_passes, _failures]
	)
	quit(0 if _failures == 0 else 1)


func _test_beat_studio_propp_and_split_defaults(holder: Control, data_store: Node) -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	_check(packed != null, "Loaded beat_studio_tab.tscn")
	if packed == null:
		return
	var tab: Control = packed.instantiate() as Control
	holder.size = Vector2(900.0, 740.0)
	holder.add_child(tab)
	await process_frame
	await process_frame

	# 1. Split mode toggle restores scene-authored pane defaults (420/220 and 320/340).
	var matrix_pane: Control = tab.get(&"_matrix_pane") as Control
	var bank_pane: Control = tab.get(&"_bank_pane") as Control
	var prompt_pane: Control = tab.get(&"_prompt_pane") as Control
	var output_pane: Control = tab.get(&"_output_pane") as Control
	tab.call(&"set_split_mode", true)
	_check(
		is_equal_approx(matrix_pane.custom_minimum_size.x, 300.0)
		and is_equal_approx(bank_pane.custom_minimum_size.x, 180.0)
		and is_equal_approx(prompt_pane.custom_minimum_size.x, 220.0)
		and is_equal_approx(output_pane.custom_minimum_size.x, 220.0),
		"BeatStudioTab.set_split_mode(true) applies compact split minimums"
	)
	tab.call(&"set_split_mode", false)
	var s1_sum: float = matrix_pane.custom_minimum_size.x + bank_pane.custom_minimum_size.x
	var s3_sum: float = prompt_pane.custom_minimum_size.x + output_pane.custom_minimum_size.x
	_check(
		is_equal_approx(matrix_pane.custom_minimum_size.x, 420.0)
		and is_equal_approx(bank_pane.custom_minimum_size.x, 220.0)
		and is_equal_approx(prompt_pane.custom_minimum_size.x, 320.0)
		and is_equal_approx(output_pane.custom_minimum_size.x, 340.0)
		and s1_sum <= 660.0
		and s3_sum <= 660.0,
		"BeatStudioTab.set_split_mode(false) restores scene defaults (420/220, 320/340)"
	)

	# 2. Switch to Stage 2 and populate entities for Propp archetypes.
	tab.call(&"_switch_stage", 1, false)
	var propp_ui_var: Variant = tab.get(&"_propp_ui")
	_check(propp_ui_var is Dictionary, "BeatStudioTab exposes _propp_ui")
	var propp_ui: Dictionary = propp_ui_var if propp_ui_var is Dictionary else {}
	var arch_panel: PanelContainer = propp_ui.get("panel") as PanelContainer
	var grid: GridContainer = propp_ui.get("grid") as GridContainer
	var stage2_scroll: ScrollContainer = tab.get_node_or_null(
		"RootVBox/Stage2Pane/Stage2Scroll"
	) as ScrollContainer
	_check(
		stage2_scroll != null
		and stage2_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"Stage2Scroll keeps horizontal_scroll_mode = 0"
	)
	_check(arch_panel != null and grid != null, "ProppArchetypesPanel and Grid exist")

	var propp_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/propp_studio_helper.gd"
	) as GDScript
	var test_bible: Dictionary = {
		"entities": [
			{
				"id": "ent_hero",
				"type": "character",
				"is_protagonist": true,
				"display_name": "Commander Alexandra Vance",
				"role": "Lead Investigator"
			},
			{
				"id": "ent_villain",
				"type": "enemy",
				"display_name": "Director Viktor Kestrel",
				"role": "Shadow Antagonist"
			}
		],
		"propp_archetypes": {
			"hero": {"entity_id": "ent_hero", "label": "Commander Alexandra Vance"},
			"villain": {"entity_id": "ent_villain", "label": "Director Viktor Kestrel"}
		}
	}
	propp_cls.call(&"apply_archetypes_to_ui", propp_ui, test_bible, false)

	# Check responsive collapse at Split View widths: 396px, 480px, 580px.
	var pickers: Dictionary = propp_ui.get("pickers") as Dictionary
	var edits: Dictionary = propp_ui.get("edits") as Dictionary
	for pane_w: float in [396.0, 480.0, 580.0]:
		holder.size = Vector2(pane_w, 740.0)
		await process_frame
		await process_frame
		await process_frame
		_check(
			grid.columns == 1,
			"ProppArchetypesGrid collapses to 1 column at %.0fpx width (panel=%.1fpx)" % [
				pane_w, arch_panel.size.x
			]
		)
		var panel_right: float = arch_panel.get_global_rect().end.x
		var all_fit: bool = true
		for key_var: Variant in pickers.keys():
			var p: Control = pickers[key_var] as Control
			var e: Control = edits.get(key_var) as Control
			if p != null and p.get_global_rect().end.x > panel_right + 1.0:
				all_fit = false
			if e != null and e.get_global_rect().end.x > panel_right + 1.0:
				all_fit = false
		_check(
			all_fit,
			"No Propp picker or input clips against ProppArchetypesPanel at %.0fpx" % pane_w
		)

	# Check wide non-split width restores 2 columns.
	holder.size = Vector2(900.0, 740.0)
	await process_frame
	await process_frame
	await process_frame
	_check(
		arch_panel.size.x >= 660.0 and grid.columns == 2,
		"ProppArchetypesGrid restores 2 columns at wide width (panel=%.1fpx)" % arch_panel.size.x
	)

	# Check picker and role label tooltips in EN and RU.
	var labels: Dictionary = propp_ui.get("labels") as Dictionary
	for lang: String in ["en", "ru"]:
		if data_store != null:
			data_store.set(&"language", lang)
		propp_cls.call(&"apply_localization", propp_ui)
		propp_cls.call(&"apply_archetypes_to_ui", propp_ui, test_bible, false)
		var tooltips_ok: bool = true
		for key_var: Variant in pickers.keys():
			var picker: OptionButton = pickers[key_var] as OptionButton
			var lbl: Label = labels.get(key_var) as Label
			if picker == null or not picker.clip_text or picker.fit_to_longest_item:
				tooltips_ok = false
			elif picker.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
				tooltips_ok = false
			elif picker.selected < 0 or picker.tooltip_text != picker.get_item_text(picker.selected):
				tooltips_ok = false
			if lbl == null or lbl.mouse_filter != Control.MOUSE_FILTER_PASS:
				tooltips_ok = false
			elif lbl.tooltip_text != lbl.text or lbl.tooltip_text.is_empty():
				tooltips_ok = false
		_check(
			tooltips_ok,
			"Propp pickers and role labels have ellipsis + synced tooltips (%s)" % lang.to_upper()
		)

	holder.remove_child(tab)
	tab.queue_free()
	await process_frame


func _test_ai_settings_wrapping_and_dropdowns(holder: Control, data_store: Node) -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/ai_settings_tab.tscn"
	) as PackedScene
	_check(packed != null, "Loaded ai_settings_tab.tscn")
	if packed == null:
		return
	var tab: Control = packed.instantiate() as Control
	holder.size = Vector2(800.0, 740.0)
	holder.add_child(tab)
	await process_frame
	await process_frame

	var main_scroll: ScrollContainer = tab.get_node_or_null("MainScroll") as ScrollContainer
	var split_row: BoxContainer = (
		tab.get_node_or_null("MainScroll/MainVBox/SplitRow") as BoxContainer
	)
	var ollama_panel: Control = tab.get_node_or_null(
		"MainScroll/MainVBox/SplitRow/OllamaPanel"
	) as Control
	var cloud_tabs: TabContainer = tab.get_node_or_null(
		"MainScroll/MainVBox/SplitRow/CloudTabs"
	) as TabContainer
	var export_row: Node = tab.find_child("ExportDirRow", true, false)
	var scale_row: Node = tab.find_child("DisplayScaleRow", true, false)
	var info_row: Node = tab.find_child("AppInfoRow", true, false)
	var ollama_url_row: Node = tab.find_child("OllamaUrlRow", true, false)
	var custom_pull_row: Node = tab.find_child("CustomPullRow", true, false)
	var api_key_row: Node = tab.find_child("ApiKeyRow", true, false)
	var ollama_think_chk: CheckBox = tab.find_child("OllamaThinkCheck", true, false) as CheckBox
	var auto_update_chk: CheckBox = tab.find_child("AutoUpdateCheck", true, false) as CheckBox
	var export_edit: LineEdit = tab.find_child("ExportDirEdit", true, false) as LineEdit
	_check(
		main_scroll != null
		and main_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"AISettingsTab MainScroll keeps horizontal_scroll_mode = 0"
	)
	_check(
		split_row != null and ollama_panel != null and cloud_tabs != null,
		"AISettingsTab SplitRow is BoxContainer with OllamaPanel and CloudTabs"
	)
	_check(
		export_row is HFlowContainer
		and scale_row is HFlowContainer
		and info_row is HFlowContainer,
		"ExportDirRow, DisplayScaleRow, and AppInfoRow are HFlowContainers"
	)
	_check(
		ollama_url_row is HFlowContainer
		and custom_pull_row is HFlowContainer
		and api_key_row is HFlowContainer,
		"OllamaUrlRow, CustomPullRow, and ApiKeyRow are HFlowContainers"
	)
	_check(
		ollama_think_chk != null
		and ollama_think_chk.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART
		and auto_update_chk != null
		and auto_update_chk.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
		"OllamaThinkCheck and AutoUpdateCheck enable AUTOWRAP_WORD_SMART"
	)
	_check(
		export_edit != null
		and export_edit.custom_minimum_size.x > 0.0
		and export_edit.size_flags_horizontal == Control.SIZE_EXPAND_FILL,
		"ExportDirEdit has bounded min width and SIZE_EXPAND_FILL"
	)

	var ui_scale_opt: OptionButton = tab.find_child("UiScaleOption", true, false) as OptionButton
	var ctx_opt: OptionButton = tab.find_child("ContextPresetOption", true, false) as OptionButton
	var glass_chk: Control = tab.find_child("GlassModeCheck", true, false) as Control
	var about_btn: Control = tab.find_child("AboutHelpBtn", true, false) as Control
	var reset_dir_btn: Control = tab.find_child("ResetExportDirBtn", true, false) as Control
	var save_url_btn: Control = tab.find_child("SaveOllamaUrlBtn", true, false) as Control
	var cancel_pull_btn: Control = tab.find_child("CancelPullBtn", true, false) as Control
	var save_key_btn: Control = tab.find_child("SaveKeyBtn", true, false) as Control

	for lang: String in ["en", "ru"]:
		if data_store != null:
			data_store.set(&"language", lang)
		tab.call(&"_apply_localization")
		for narrow_w: float in [680.0, 800.0, 853.0]:
			holder.size = Vector2(narrow_w, 740.0)
			await process_frame
			await process_frame
			await process_frame

			var scroll_right: float = main_scroll.get_global_rect().end.x
			var stacked_ok: bool = (
				split_row != null
				and split_row.vertical
				and (
					cloud_tabs.get_global_rect().position.y
					>= ollama_panel.get_global_rect().end.y - 1.0
				)
			)
			_check(
				stacked_ok,
				"SplitRow stacks OllamaPanel above CloudTabs at %.0fpx (%s)" % [
					narrow_w, lang.to_upper()
				]
			)
			var all_cloud_fit: bool = true
			for ct_idx: int in range(cloud_tabs.get_tab_count()):
				cloud_tabs.current_tab = ct_idx
				await process_frame
				if cloud_tabs.get_global_rect().end.x > scroll_right + 1.0:
					all_cloud_fit = false
			cloud_tabs.current_tab = 0
			await process_frame
			var controls_fit: bool = (
				all_cloud_fit
				and ollama_panel.get_global_rect().end.x <= scroll_right + 1.0
				and save_url_btn != null
				and save_url_btn.get_global_rect().end.x <= scroll_right + 1.0
				and cancel_pull_btn != null
				and cancel_pull_btn.get_global_rect().end.x <= scroll_right + 1.0
				and save_key_btn != null
				and save_key_btn.get_global_rect().end.x <= scroll_right + 1.0
				and glass_chk != null and glass_chk.get_global_rect().end.x <= scroll_right + 1.0
				and about_btn != null and about_btn.get_global_rect().end.x <= scroll_right + 1.0
				and reset_dir_btn != null
				and reset_dir_btn.get_global_rect().end.x <= scroll_right + 1.0
			)
			_check(
				controls_fit,
				"AI Settings Ollama, Cloud, and General controls fit at %.0fpx (%s)" % [
					narrow_w, lang.to_upper()
				]
			)

		holder.size = Vector2(960.0, 740.0)
		await process_frame
		await process_frame
		await process_frame
		var wide_scroll_right: float = main_scroll.get_global_rect().end.x
		_check(
			split_row != null
			and not split_row.vertical
			and is_equal_approx(ollama_panel.size_flags_stretch_ratio, 0.56)
			and is_equal_approx(cloud_tabs.size_flags_stretch_ratio, 0.44)
			and cloud_tabs.get_global_rect().end.x <= wide_scroll_right + 1.0,
			"SplitRow restores 0.56/0.44 side-by-side layout at 960px (%s)" % lang.to_upper()
		)

		var opts_ok: bool = true
		for opt: OptionButton in [ui_scale_opt, ctx_opt]:
			if opt == null or not opt.clip_text or opt.fit_to_longest_item:
				opts_ok = false
			elif opt.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
				opts_ok = false
			elif opt.selected < 0 or opt.tooltip_text != opt.get_item_text(opt.selected):
				opts_ok = false
		_check(
			opts_ok,
			"UiScaleOption and ContextPresetOption clip and sync selected tooltips (%s)" % [
				lang.to_upper()
			]
		)

	# Verify selecting Custom item on ContextPresetOption updates its tooltip.
	if ctx_opt != null and ctx_opt.item_count > 0:
		var last_idx: int = ctx_opt.item_count - 1
		ctx_opt.select(last_idx)
		ctx_opt.item_selected.emit(last_idx)
		_check(
			ctx_opt.tooltip_text == ctx_opt.get_item_text(last_idx),
			"ContextPresetOption updates tooltip when Custom item is selected"
		)

	holder.remove_child(tab)
	tab.queue_free()
	await process_frame


func _test_screenplay_draft_mode_dropdown(holder: Control, data_store: Node) -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	_check(packed != null, "Loaded screenplay_tab.tscn")
	if packed == null:
		return
	var tab: Control = packed.instantiate() as Control
	holder.size = Vector2(800.0, 740.0)
	holder.add_child(tab)
	await process_frame
	await process_frame

	_check(
		tab.find_child("CreditBar", true, false) == null,
		"ScreenplayTab does not reintroduce CreditBar"
	)
	var draft_opt: OptionButton = tab.find_child("AiDraftModeOption", true, false) as OptionButton
	_check(
		draft_opt != null
		and draft_opt.clip_text
		and not draft_opt.fit_to_longest_item
		and draft_opt.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS,
		"AiDraftModeOption enables clip_text, ellipsis overrun, and fit_to_longest_item = false"
	)
	for lang: String in ["en", "ru"]:
		if data_store != null:
			data_store.set(&"language", lang)
		tab.call(&"_apply_localization")
		_check(
			draft_opt != null
			and draft_opt.selected >= 0
			and draft_opt.tooltip_text == draft_opt.get_item_text(draft_opt.selected),
			"AiDraftModeOption syncs tooltip after localization (%s)" % lang.to_upper()
		)
	if draft_opt != null and draft_opt.item_count > 1:
		draft_opt.select(1)
		draft_opt.item_selected.emit(1)
		_check(
			draft_opt.tooltip_text == draft_opt.get_item_text(1),
			"AiDraftModeOption updates tooltip when Append mode is selected"
		)

	holder.remove_child(tab)
	tab.queue_free()
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)
