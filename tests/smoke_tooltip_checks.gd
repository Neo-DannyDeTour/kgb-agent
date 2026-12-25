## Headless smoke checks for ThemeBuilder tooltip helpers and repaired UI controls.
extends RefCounted


## Runs all tooltip, mouse_filter, and ellipsis overrun checks across repaired scenes and widgets.
static func run_all(root: Node, check_fn: Callable) -> void:
	_check_theme_builder_helpers(check_fn)
	_check_main_and_library_scenes(root, check_fn)
	_check_beat_studio_and_row(root, check_fn)
	_check_ref_card_and_pacing_bar(root, check_fn)
	_check_ai_settings_and_history(root, check_fn)
	_check_entity_and_bible_panels(root, check_fn)
	_check_timeline_and_frameworks(root, check_fn)


## Verifies ThemeBuilder.set_label_tooltip, configure_clipped_label, and bind_option_tooltip.
static func _check_theme_builder_helpers(check_fn: Callable) -> void:
	var lbl: Label = Label.new()
	ThemeBuilder.set_label_tooltip(lbl, "Full tooltip")
	check_fn.call(
		lbl.tooltip_text == "Full tooltip" and lbl.mouse_filter == Control.MOUSE_FILTER_PASS,
		"ThemeBuilder.set_label_tooltip sets tooltip_text and MOUSE_FILTER_PASS"
	)
	lbl.free()

	var clipped: Label = Label.new()
	ThemeBuilder.configure_clipped_label(clipped, "Long status text")
	check_fn.call(
		clipped.clip_text
		and clipped.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and clipped.mouse_filter == Control.MOUSE_FILTER_PASS
		and clipped.tooltip_text == "Long status text",
		"ThemeBuilder.configure_clipped_label enables clip, ellipsis, PASS, and synced tooltip"
	)
	ThemeBuilder.configure_clipped_label(clipped, "[Short]", "Custom Tooltip")
	check_fn.call(
		clipped.text == "[Short]" and clipped.tooltip_text == "Custom Tooltip",
		"ThemeBuilder.configure_clipped_label respects explicit tooltip override"
	)
	clipped.free()

	var opt: OptionButton = OptionButton.new()
	opt.clip_text = true
	opt.add_item("First Item", 0)
	opt.add_item("Second Item", 1)
	opt.select(0)
	ThemeBuilder.bind_option_tooltip(opt)
	check_fn.call(
		opt.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and opt.tooltip_text == "First Item",
		"ThemeBuilder.bind_option_tooltip sets ellipsis overrun and initial tooltip"
	)
	opt.select(1)
	opt.item_selected.emit(1)
	check_fn.call(
		opt.tooltip_text == "Second Item",
		"ThemeBuilder.bind_option_tooltip updates tooltip on item_selected"
	)
	opt.free()


## Verifies ActiveProjectBadge in main.tscn and CategoryBadgeLabel in beats_library_tab.tscn.
static func _check_main_and_library_scenes(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if main_res is PackedScene:
		var main_inst: Node = (main_res as PackedScene).instantiate()
		root.add_child(main_inst)
		var badge: Label = main_inst.find_child("ActiveProjectBadge", true, false) as Label
		check_fn.call(
			badge != null
			and badge.mouse_filter == Control.MOUSE_FILTER_PASS
			and badge.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and not badge.tooltip_text.is_empty(),
			"Main ActiveProjectBadge uses MOUSE_FILTER_PASS, ellipsis, and tooltip_text"
		)
		root.remove_child(main_inst)
		main_inst.free()

	var lib_res: Resource = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	if lib_res is PackedScene:
		var lib_inst: Node = (lib_res as PackedScene).instantiate()
		root.add_child(lib_inst)
		var cat_lbl: Label = lib_inst.find_child("CategoryBadgeLabel", true, false) as Label
		check_fn.call(
			cat_lbl != null
			and cat_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
			and cat_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and not cat_lbl.tooltip_text.is_empty(),
			"BeatsLibraryTab CategoryBadgeLabel uses MOUSE_FILTER_PASS, ellipsis, and tooltip_text"
		)
		root.remove_child(lib_inst)
		lib_inst.free()


## Verifies BeatStudioTab labels and BeatTableRow drag handle + slot OptionButtons.
static func _check_beat_studio_and_row(root: Node, check_fn: Callable) -> void:
	var studio_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if studio_res is PackedScene:
		var studio_inst: Node = (studio_res as PackedScene).instantiate()
		root.add_child(studio_inst)
		var ok: bool = true
		for lbl_name: String in ["MacroLabel", "SubtypeLabel", "CraftLensLabel"]:
			var lbl: Label = studio_inst.find_child(lbl_name, true, false) as Label
			if lbl == null or lbl.mouse_filter != Control.MOUSE_FILTER_PASS:
				ok = false
			elif lbl.tooltip_text.is_empty():
				ok = false
		check_fn.call(
			ok,
			"BeatStudioTab MacroLabel/SubtypeLabel/CraftLensLabel have PASS filter and tooltips"
		)
		root.remove_child(studio_inst)
		studio_inst.free()

	var row_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_table_row.gd") as GDScript
	var row: Control = row_cls.new() as Control
	root.add_child(row)
	row.call(&"setup", 0, 2, {"beat_ids": [1, 2, 0], "locked": false, "notes": ""})
	var handle: Label = row.get(&"_drag_handle") as Label
	check_fn.call(
		handle != null
		and handle.mouse_filter == Control.MOUSE_FILTER_PASS
		and handle.mouse_default_cursor_shape == Control.CURSOR_DRAG
		and not handle.tooltip_text.is_empty(),
		"BeatTableRow _drag_handle uses MOUSE_FILTER_PASS, CURSOR_DRAG, and tooltip_text"
	)
	var slot_opts_var: Variant = row.get(&"_slot_options")
	var opts_ok: bool = slot_opts_var is Array and (slot_opts_var as Array).size() == 3
	if opts_ok:
		for opt_var: Variant in (slot_opts_var as Array):
			var opt: OptionButton = opt_var as OptionButton
			if opt == null or opt.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
				opts_ok = false
			elif opt.selected < 0 or opt.tooltip_text != opt.get_item_text(opt.selected):
				opts_ok = false
		var first_opt: OptionButton = (slot_opts_var as Array)[0] as OptionButton
		if first_opt != null and first_opt.item_count > 1:
			first_opt.select(1)
			first_opt.item_selected.emit(1)
			if first_opt.tooltip_text != first_opt.get_item_text(1):
				opts_ok = false
	check_fn.call(
		opts_ok,
		"BeatTableRow slot OptionButtons use ellipsis overrun and synced tooltips"
	)
	root.remove_child(row)
	row.free()


## Verifies RefImageCard _title_lbl and ProjectPacingBar histogram labels.
static func _check_ref_card_and_pacing_bar(root: Node, check_fn: Callable) -> void:
	var card_cls: GDScript = ResourceLoader.load("res://scripts/ui/ref_image_card.gd") as GDScript
	var card: Control = card_cls.new() as Control
	root.add_child(card)
	card.call(&"hydrate_ui")
	card.call(&"update_image_path", "user://refs/very_long_concept_art_filename.png")
	var title_lbl: Label = card.get(&"_title_lbl") as Label
	check_fn.call(
		title_lbl != null
		and title_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
		and title_lbl.tooltip_text == "user://refs/very_long_concept_art_filename.png",
		"RefImageCard _title_lbl uses MOUSE_FILTER_PASS and full path tooltip_text"
	)
	root.remove_child(card)
	card.free()

	var bar_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/project_pacing_bar.gd"
	) as GDScript
	var bar: Control = bar_cls.new() as Control
	root.add_child(bar)
	bar.set(&"_last_stats", {
		"total_beats": 4,
		"unique_beats_count": 2,
		"total_cells": 2,
		"scripted_beats_count": 1,
		"scripted_coverage_pct": 50.0,
		"per_act_counts": [4],
		"beat_frequency": {1: 3, 2: 1}
	})
	bar.call(&"_render_stats")
	var hist_row: HBoxContainer = bar.get(&"_histogram_row") as HBoxContainer
	var bar_count: int = 0
	var hist_ok: bool = hist_row != null
	if hist_ok:
		for child: Node in hist_row.get_children():
			if child.is_queued_for_deletion() or not (child is VBoxContainer):
				continue
			bar_count += 1
			var lbl: Label = child.get_child(0) as Label if child.get_child_count() > 0 else null
			if lbl == null or lbl.mouse_filter != Control.MOUSE_FILTER_PASS:
				hist_ok = false
			elif lbl.tooltip_text.is_empty():
				hist_ok = false
	check_fn.call(
		hist_ok and bar_count == 2,
		"ProjectPacingBar histogram labels use MOUSE_FILTER_PASS and beat title tooltips"
	)
	root.remove_child(bar)
	bar.free()


## Verifies AISettingsTab PullStatusLabel + cloud preset OptionButtons and HistoryTab rows.
static func _check_ai_settings_and_history(root: Node, check_fn: Callable) -> void:
	var ai_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if ai_res is PackedScene:
		var ai_inst: Node = (ai_res as PackedScene).instantiate()
		root.add_child(ai_inst)
		var pull_lbl: Label = ai_inst.find_child("PullStatusLabel", true, false) as Label
		check_fn.call(
			pull_lbl != null
			and pull_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
			and pull_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and pull_lbl.tooltip_text == pull_lbl.text
			and not pull_lbl.tooltip_text.is_empty(),
			"AISettingsTab PullStatusLabel has PASS filter, ellipsis overrun, and synced tooltip"
		)
		var cloud_ui_var: Variant = ai_inst.get(&"_cloud_ui")
		var cloud_ok: bool = cloud_ui_var is Dictionary and not (cloud_ui_var as Dictionary).is_empty()
		var checked_opts: int = 0
		if cloud_ok:
			for prov_key: Variant in (cloud_ui_var as Dictionary).keys():
				var refs_var: Variant = (cloud_ui_var as Dictionary)[prov_key]
				if refs_var is Dictionary and (refs_var as Dictionary).has("preset_opt"):
					var opt: OptionButton = (refs_var as Dictionary)["preset_opt"] as OptionButton
					checked_opts += 1
					if opt == null or opt.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
						cloud_ok = false
					elif opt.selected < 0 or opt.tooltip_text != opt.get_item_text(opt.selected):
						cloud_ok = false
		check_fn.call(
			cloud_ok and checked_opts > 0,
			"AISettingsTab cloud preset OptionButtons use ellipsis overrun and synced tooltips"
		)
		root.remove_child(ai_inst)
		ai_inst.free()

	var hist_res: Resource = ResourceLoader.load("res://scenes/tabs/history_tab.tscn")
	if hist_res is PackedScene:
		var hist_inst: Node = (hist_res as PackedScene).instantiate()
		root.add_child(hist_inst)
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		var meta: Dictionary = {
			"index": 0,
			"label": "Very Long History Snapshot Action Description",
			"timestamp": "2026-01-01T12:00:00"
		}
		var row_panel: PanelContainer = hist_inst.call(
			&"_build_entry_row", meta, 0, sb, sb, sb, sb
		) as PanelContainer
		var hit_btn: Button = row_panel.get_child(0) as Button if row_panel != null else null
		var action_lbl: Label = null
		if row_panel != null and row_panel.get_child_count() > 1:
			var margin: Node = row_panel.get_child(1)
			if margin.get_child_count() > 0:
				var hbox: Node = margin.get_child(0)
				if hbox.get_child_count() > 1:
					action_lbl = hbox.get_child(1) as Label
		check_fn.call(
			hit_btn != null
			and action_lbl != null
			and hit_btn.tooltip_text == action_lbl.text
			and not hit_btn.tooltip_text.is_empty()
			and action_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and action_lbl.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"HistoryTab row sets hit_btn.tooltip_text and action_lbl ellipsis with IGNORE filter"
		)
		if row_panel != null:
			row_panel.free()
		root.remove_child(hist_inst)
		hist_inst.free()


## Verifies EntityRegistryPanel info_lbl and GameBibleCardsPanel slug_lbl.
static func _check_entity_and_bible_panels(root: Node, check_fn: Callable) -> void:
	var reg_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/entity_registry_panel.gd"
	) as GDScript
	var reg: Control = reg_cls.new() as Control
	root.add_child(reg)
	var ent_row: PanelContainer = reg.call(
		&"_build_entity_row",
		{
			"id": "ent_1",
			"type": "character",
			"display_name": "Gordon Freeman",
			"slug": "gordon_freeman",
			"summary": "Theoretical physicist carrying a crowbar"
		}
	) as PanelContainer
	var info_lbl: Label = null
	if ent_row != null and ent_row.get_child_count() > 0:
		var hbox: Node = ent_row.get_child(0)
		if hbox.get_child_count() > 1:
			info_lbl = hbox.get_child(1) as Label
	check_fn.call(
		info_lbl != null
		and info_lbl.clip_text
		and info_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and info_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
		and info_lbl.tooltip_text == info_lbl.text,
		"EntityRegistryPanel info_lbl uses ellipsis overrun, PASS filter, and synced tooltip"
	)
	if ent_row != null:
		ent_row.free()
	root.remove_child(reg)
	reg.free()

	var bible_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/game_bible_cards_panel.gd"
	) as GDScript
	var bible: Control = bible_cls.new() as Control
	root.add_child(bible)
	var card: PanelContainer = bible.call(
		&"_build_entity_card",
		{
			"id": "ent_2",
			"type": "location",
			"display_name": "City 17",
			"slug": "city_17_trainstation_plaza",
			"role": "Hub"
		},
		ThemeBuilder.ACCENT
	) as PanelContainer
	var slug_lbl: Label = null
	if card != null and card.get_child_count() > 0:
		var vbox: Node = card.get_child(0)
		if vbox.get_child_count() > 0:
			var top_row: Node = vbox.get_child(0)
			for child: Node in top_row.get_children():
				if child is Label and (child as Label).text.begins_with("#"):
					slug_lbl = child as Label
					break
	check_fn.call(
		slug_lbl != null
		and slug_lbl.clip_text
		and slug_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
		and slug_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
		and slug_lbl.tooltip_text == "#city_17_trainstation_plaza",
		"GameBibleCardsPanel slug_lbl uses ellipsis overrun, PASS filter, and synced tooltip"
	)
	if card != null:
		card.free()
	root.remove_child(bible)
	bible.free()


## Verifies BeatTimelineEditor labels/histogram and FrameworksLessonsTab OptionButtons.
static func _check_timeline_and_frameworks(root: Node, check_fn: Callable) -> void:
	var tl_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if tl_res is PackedScene:
		var tl_inst: Node = (tl_res as PackedScene).instantiate()
		root.add_child(tl_inst)
		tl_inst.call(&"ensure_initialized")
		var v_lbl: Label = tl_inst.find_child("VideoSourceInfoLabel", true, false) as Label
		var m_lbl: Label = tl_inst.find_child("SelectedMarkerLabel", true, false) as Label
		var s_lbl: Label = tl_inst.find_child("StatusLabel", true, false) as Label
		check_fn.call(
			v_lbl != null
			and v_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
			and v_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and m_lbl != null
			and m_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
			and m_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and m_lbl.tooltip_text == m_lbl.text
			and not m_lbl.tooltip_text.is_empty()
			and s_lbl != null
			and s_lbl.mouse_filter == Control.MOUSE_FILTER_PASS
			and s_lbl.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS
			and s_lbl.tooltip_text == s_lbl.text
			and not s_lbl.tooltip_text.is_empty(),
			"BeatTimelineEditor clipped labels use PASS filter, ellipsis overrun, and tooltips"
		)
		var hist_row: HBoxContainer = tl_inst.find_child("HistogramRow", true, false) as HBoxContainer
		var hist_ok: bool = hist_row != null and hist_row.get_child_count() > 0
		if hist_ok:
			for child: Node in hist_row.get_children():
				var lbl: Label = child.get_child(0) as Label if child.get_child_count() > 0 else null
				if lbl == null or lbl.mouse_filter != Control.MOUSE_FILTER_PASS:
					hist_ok = false
				elif lbl.tooltip_text.is_empty():
					hist_ok = false
		check_fn.call(
			hist_ok,
			"BeatTimelineEditor histogram labels use MOUSE_FILTER_PASS and beat title tooltips"
		)
		root.remove_child(tl_inst)
		tl_inst.free()

	var fw_res: Resource = ResourceLoader.load("res://scenes/tabs/frameworks_lessons_tab.tscn")
	if fw_res is PackedScene:
		var fw_inst: Node = (fw_res as PackedScene).instantiate()
		root.add_child(fw_inst)
		fw_inst.call(&"_switch_sub_view", 0)
		fw_inst.call(&"_switch_sub_view", 2)
		fw_inst.call(&"_switch_sub_view", 3)
		var fw_ok: bool = true
		for opt_name: String in [
			"FrameworkSubtypeOption",
			"FormalistRuleOption",
			"TypeOption",
			"SectionOption",
			"StatusOption"
		]:
			var opt: OptionButton = fw_inst.find_child(opt_name, true, false) as OptionButton
			if opt == null or opt.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
				fw_ok = false
			elif opt.item_count > 0 and opt.selected >= 0:
				if opt.tooltip_text != opt.get_item_text(opt.selected):
					fw_ok = false
		check_fn.call(
			fw_ok,
			"FrameworksLessonsTab 5 OptionButtons use ellipsis overrun and synced tooltips"
		)
		root.remove_child(fw_inst)
		fw_inst.free()
