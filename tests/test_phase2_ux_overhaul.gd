## Headless Phase 2 verification suite covering all UX overhaul features + Propp/Theme/Exporter checks.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const BeatMatrixCellCls = preload("res://scripts/ui/beat_matrix_cell.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const FountainAutocompleteCls = preload("res://scripts/ui/fountain_autocomplete_provider.gd")
const SmokeExportersCls = preload("res://tests/smoke_exporters_checks.gd")
const SmokeShortcutsCls = preload("res://tests/smoke_shortcuts_checks.gd")
const SmokeThemeContrastCls = preload("res://tests/smoke_theme_contrast.gd")
const SmokeV22ProppCls = preload("res://tests/smoke_v22_propp_checks.gd")

var _passes: int = 0
var _failures: int = 0
var _started: bool = false
var _data_store: Node = null
var _events: Node = null


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_all()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


func _run_all() -> void:
	print("=== KGB Agent Phase 2 UX Overhaul Verification Suite ===")
	_check(_events != null and _data_store != null, "Autoloads Events and DataStore present")
	if _events != null and _data_store != null:
		await _test_screenplay_explicit_disk_exports()
		await _test_screenplay_new_beat_syncs_beat_studio()
		_test_act_collapse_preserves_cells()
		_test_retire_cols_spin_and_collapsed_act_workflows()
		await _test_stage2_min_width()
		_test_project_rename_persistence()
		_test_fountain_fade_from_black_autocomplete()
		_test_propp_folktale_link_parser()
		await _test_glass_mode_persistence_and_theme()
		_test_menubutton_focus_all_and_lifecycle()
		print("--- Running SmokeExportersChecks ---")
		SmokeExportersCls._test_narrative_exporters_v22(_check)
		print("--- Running SmokeThemeContrast ---")
		SmokeThemeContrastCls.run_all(_check)
		print("--- Running SmokeV22ProppChecks ---")
		SmokeV22ProppCls.run_all(root, _data_store, _events, _check)
		print("--- Running SmokeShortcutsChecks ---")
		SmokeShortcutsCls._test_shortcuts_v22(root, _check)
	print("=== Phase 2 Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_screenplay_explicit_disk_exports() -> void:
	var scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	var tab: Control = scene.instantiate() as Control
	root.add_child(tab)
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"__p2_exp", "Phase 2 Export Test", "Chapter 1"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_exp_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "synopsis": "Setup", "notes": "", "locked": false
	}
	((proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["ch_1::b_exp_1"] = (
		"FADE IN:\n\nINT. STUDIO - DAY\n\nALEX\nTesting exports.\n\nFADE OUT."
	)
	tab.set(&"_project", proj)
	tab.set(&"_scope_chapter_id", "")
	tab.call(&"_populate_scope_options")
	tab.call(&"_rebuild_beat_list", false)

	var pdf_path: String = "/tmp/__p2_screenplay_export.pdf"
	var html_path: String = "/tmp/__p2_screenplay_export.html"
	var md_path: String = "/tmp/__p2_screenplay_export.md"
	for p: String in [pdf_path, html_path, md_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

	# 1. PDF explicit disk export (async)
	tab.call(&"_on_pdf_export_confirmed")
	tab.call(&"_on_export_file_selected", pdf_path)
	var deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_pdf_export_busy")) and Time.get_ticks_msec() < deadline:
		await process_frame
	var pdf_bytes: PackedByteArray = FileAccess.get_file_as_bytes(pdf_path)
	var pdf_hdr: String = (
		pdf_bytes.slice(0, 8).get_string_from_ascii() if pdf_bytes.size() >= 8 else ""
	)
	_check(
		FileAccess.file_exists(pdf_path) and pdf_bytes.size() > 1000 and pdf_hdr == "%PDF-1.4",
		"Screenplay .pdf explicit export writes non-empty file starting with %PDF-1.4"
	)

	# 2. HTML explicit disk export (async)
	tab.call(&"_on_export_menu_selected", 1)
	tab.call(&"_on_export_file_selected", html_path)
	var html_deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_export_busy")) and Time.get_ticks_msec() < html_deadline:
		await process_frame
	var html_txt: String = FileAccess.get_file_as_string(html_path) if FileAccess.file_exists(html_path) else ""
	_check(
		FileAccess.file_exists(html_path) and not html_txt.is_empty() and html_txt.contains("Testing exports."),
		"Screenplay .html explicit export writes non-empty HTML file"
	)

	# 3. Markdown explicit disk export (async)
	tab.call(&"_on_export_menu_selected", 4)
	tab.call(&"_on_export_file_selected", md_path)
	var md_deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_export_busy")) and Time.get_ticks_msec() < md_deadline:
		await process_frame
	var md_txt: String = FileAccess.get_file_as_string(md_path) if FileAccess.file_exists(md_path) else ""
	_check(
		FileAccess.file_exists(md_path) and not md_txt.is_empty() and md_txt.contains("Testing exports."),
		"Screenplay .md explicit export writes non-empty Markdown file"
	)

	for p: String in [pdf_path, html_path, md_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	root.remove_child(tab)
	tab.free()


func _test_screenplay_new_beat_syncs_beat_studio() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created: Dictionary = _data_store.call(
		&"create_project", "__P2NewBeatSync", 3, 3, 4, "Sync test", "Chapter 1"
	) as Dictionary
	var pid: String = str(created.get("id", ""))
	_data_store.call(&"set_active_project", pid)

	var bs_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var sc_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	var bs_tab: Control = bs_scene.instantiate() as Control
	var sc_tab: Control = sc_scene.instantiate() as Control
	root.add_child(bs_tab)
	root.add_child(sc_tab)
	await process_frame

	var before_cells: Dictionary = bs_tab.call(&"_get_active_cells") as Dictionary
	var before_count: int = before_cells.size()
	sc_tab.call(&"_on_new_beat_pressed")
	await process_frame
	var after_cells: Dictionary = bs_tab.call(&"_get_active_cells") as Dictionary
	var reloaded: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ch0: Dictionary = (reloaded.get("chapters", []) as Array)[0] as Dictionary
	var persisted_cells: Dictionary = (ch0.get("matrix", {}) as Dictionary).get("cells", {}) as Dictionary
	_check(
		after_cells.size() == before_count + 1 and persisted_cells.size() == before_count + 1,
		"+ New Beat in ScreenplayTab adds a beat to Beat Studio matrix and syncs cleanly"
	)

	root.remove_child(sc_tab)
	root.remove_child(bs_tab)
	sc_tab.free()
	bs_tab.free()
	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_active_project", prev_active)


func _test_act_collapse_preserves_cells() -> void:
	var bs_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var bs_tab: Control = bs_scene.instantiate() as Control
	root.add_child(bs_tab)
	var cells_map: Dictionary = bs_tab.get(&"_cells_by_coord") as Dictionary
	var cell0: Control = cells_map.get("a0_r0_c0") as Control
	var id_before: int = cell0.get_instance_id() if cell0 != null else -1
	var bodies: Dictionary = bs_tab.get(&"_act_bodies") as Dictionary
	var body0: Control = bodies.get(0) as Control
	var vis_before: bool = body0 != null and body0.visible

	bs_tab.call(&"_on_act_collapse_toggled", 0)
	var vis_collapsed: bool = body0 != null and body0.visible
	var cell0_after: Control = (bs_tab.get(&"_cells_by_coord") as Dictionary).get("a0_r0_c0") as Control
	var id_after: int = cell0_after.get_instance_id() if cell0_after != null else -2

	bs_tab.call(&"_on_act_collapse_toggled", 0)
	var vis_restored: bool = body0 != null and body0.visible
	_check(
		vis_before and not vis_collapsed and vis_restored and id_before > 0 and id_before == id_after,
		"Act collapse toggles visibility without rebuilding matrix cells (same instance_id)"
	)
	root.remove_child(bs_tab)
	bs_tab.free()


func _test_retire_cols_spin_and_collapsed_act_workflows() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created: Dictionary = _data_store.call(
		&"create_project", "__P2CollapsedActs", 3, 3, 2, "Collapsed Act test", "Chapter 1"
	) as Dictionary
	var pid: String = str(created.get("id", ""))
	_data_store.call(&"set_active_project", pid)

	var bs_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var bs_tab: Control = bs_scene.instantiate() as Control
	root.add_child(bs_tab)

	# 1. ColsSpin and ColsLabel are retired from Beat Studio Stage 1 toolbar.
	var cols_spin: Node = bs_tab.find_child("ColsSpin", true, false)
	var cols_lbl: Node = bs_tab.find_child("ColsLabel", true, false)
	_check(
		cols_spin == null and cols_lbl == null,
		"Beat Studio Stage 1 toolbar omits retired ColsSpin and ColsLabel controls"
	)

	# 2. Clicking + Beat Slot on a collapsed Act expands it and appends a slot.
	var mat: Dictionary = bs_tab.call(&"_get_active_matrix") as Dictionary
	var act0_before: int = BeatMatrixOpsCls.get_act_slot_count(mat, 0)
	bs_tab.call(&"_on_act_collapse_toggled", 0)
	bs_tab.call(&"_on_add_beat_slot_requested", 0)
	var collapsed_map: Dictionary = bs_tab.get(&"_collapsed_acts") as Dictionary
	var body0: Control = (bs_tab.get(&"_act_bodies") as Dictionary).get(0) as Control
	var act0_after: int = BeatMatrixOpsCls.get_act_slot_count(mat, 0)
	_check(
		not bool(collapsed_map.get(0, false)) and body0 != null and body0.visible
		and act0_after == act0_before + 1,
		"+ Beat Slot auto-expands collapsed Act 1 and appends an empty slot"
	)

	# 3. Dropping a Beat Bank card onto a collapsed Act header places the beat and expands the Act.
	var bank: Array = bs_tab.call(&"_get_active_bank") as Array
	bank.append({
		"uid": "bank_collapsed_1",
		"beat_ids": [1],
		"custom_title": "Bank Drop Beat",
		"synopsis": "Dropped on Act 2 header",
		"notes": "",
		"locked": false
	})
	bs_tab.call(&"_rebuild_bank_ui")
	bs_tab.call(&"_on_act_collapse_toggled", 1)
	var bank_payload: Dictionary = {
		"type": BeatMatrixCellCls.DRAG_TYPE_BANK,
		"uid": "bank_collapsed_1"
	}
	var can_drop_bank: bool = bool(
		bs_tab.call(&"_can_drop_on_act_header", Vector2.ZERO, bank_payload, 1)
	)
	bs_tab.call(&"_drop_on_act_header", Vector2.ZERO, bank_payload, 1)
	var cells: Dictionary = bs_tab.call(&"_get_active_cells") as Dictionary
	var body1: Control = (bs_tab.get(&"_act_bodies") as Dictionary).get(1) as Control
	var placed_a1: Dictionary = cells.get("a1_r0_c0", {}) as Dictionary
	_check(
		can_drop_bank and not bool(collapsed_map.get(1, false))
		and body1 != null and body1.visible
		and str(placed_a1.get("custom_title", "")) == "Bank Drop Beat",
		"Dropping a bank card onto collapsed Act 2 header places beat and expands Act 2"
	)

	# 4. Dropping a matrix cell onto a collapsed Act header moves the beat and expands the Act.
	bs_tab.call(&"_on_act_collapse_toggled", 2)
	var cell_payload: Dictionary = {
		"type": BeatMatrixCellCls.DRAG_TYPE_CELL,
		"from_coord": "a1_r0_c0"
	}
	var can_drop_cell: bool = bool(
		bs_tab.call(&"_can_drop_on_act_header", Vector2.ZERO, cell_payload, 2)
	)
	bs_tab.call(&"_drop_on_act_header", Vector2.ZERO, cell_payload, 2)
	var body2: Control = (bs_tab.get(&"_act_bodies") as Dictionary).get(2) as Control
	var moved_a2: Dictionary = cells.get("a2_r0_c0", {}) as Dictionary
	_check(
		can_drop_cell and not bool(collapsed_map.get(2, false))
		and body2 != null and body2.visible
		and not cells.has("a1_r0_c0")
		and str(moved_a2.get("custom_title", "")) == "Bank Drop Beat",
		"Dropping a matrix cell onto collapsed Act 3 header moves beat and expands Act 3"
	)

	# 5. Dropping onto a full collapsed Act appends a slot before placing the beat.
	var act1_slots: int = BeatMatrixOpsCls.get_act_slot_count(mat, 1)
	var cols: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	for s_idx: int in range(act1_slots):
		var k: String = BeatMatrixOpsCls.slot_index_to_coord(1, s_idx, cols)
		cells[k] = {"custom_title": "Filler %d" % s_idx, "beat_ids": [2], "synopsis": ""}
	bank.append({
		"uid": "bank_collapsed_full",
		"beat_ids": [3],
		"custom_title": "Overflow Act Beat",
		"synopsis": "Appends slot",
		"notes": "",
		"locked": false
	})
	bs_tab.call(&"_rebuild_matrix_ui")
	bs_tab.call(&"_rebuild_bank_ui")
	bs_tab.call(&"_on_act_collapse_toggled", 1)
	bs_tab.call(&"_drop_on_act_header", Vector2.ZERO, {
		"type": BeatMatrixCellCls.DRAG_TYPE_BANK,
		"uid": "bank_collapsed_full"
	}, 1)
	var act1_slots_after: int = BeatMatrixOpsCls.get_act_slot_count(mat, 1)
	var appended_coord: String = BeatMatrixOpsCls.slot_index_to_coord(1, act1_slots, cols)
	var appended_cell: Dictionary = cells.get(appended_coord, {}) as Dictionary
	var body1_full: Control = (bs_tab.get(&"_act_bodies") as Dictionary).get(1) as Control
	_check(
		act1_slots_after == act1_slots + 1
		and not bool(collapsed_map.get(1, false))
		and body1_full != null and body1_full.visible
		and str(appended_cell.get("custom_title", "")) == "Overflow Act Beat",
		"Dropping onto a full collapsed Act appends a slot, places beat, and expands Act"
	)

	root.remove_child(bs_tab)
	bs_tab.free()
	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_active_project", prev_active)


func _test_stage2_min_width() -> void:
	var bs_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beat_studio_tab.tscn"
	) as PackedScene
	var bs_tab: Control = bs_scene.instantiate() as Control
	root.add_child(bs_tab)
	bs_tab.call(&"_switch_stage", 1, false)
	await process_frame
	var s2_form: Control = bs_tab.find_child("Stage2Form", true, false) as Control
	var min_w: float = s2_form.get_combined_minimum_size().x if s2_form != null else 9999.0
	_check(
		s2_form != null and min_w <= 1200.0,
		"Stage 2 Stage2Form.get_combined_minimum_size().x <= 1200.0 (got %.1f)" % min_w
	)
	root.remove_child(bs_tab)
	bs_tab.free()


func _test_project_rename_persistence() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created: Dictionary = _data_store.call(
		&"create_project", "__P2RenameBefore", 3, 3, 4, "Rename test", "Chapter 1"
	) as Dictionary
	var pid: String = str(created.get("id", ""))
	var pt_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/projects_tab.tscn"
	) as PackedScene
	var pt_tab: Control = pt_scene.instantiate() as Control
	root.add_child(pt_tab)
	pt_tab.set(&"_pending_rename_id", pid)
	var rename_edit: LineEdit = pt_tab.get(&"_rename_edit") as LineEdit
	rename_edit.text = "Renamed Narrative Showcase"
	pt_tab.call(&"_on_rename_confirmed")
	var loaded: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var tp_title: String = str(
		((loaded.get("script", {}) as Dictionary).get("title_page", {}) as Dictionary).get("title", "")
	)
	_check(
		str(loaded.get("title", "")) == "Renamed Narrative Showcase"
		and tp_title == "Renamed Narrative Showcase",
		"Project rename persists across DataStore.load_project() and syncs title_page.title"
	)
	root.remove_child(pt_tab)
	pt_tab.free()
	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_active_project", prev_active)


func _test_fountain_fade_from_black_autocomplete() -> void:
	var prov: RefCounted = FountainAutocompleteCls.new()
	prov.call(&"rebuild_index", {}, "")
	var lines: PackedStringArray = PackedStringArray(["FADE FR"])
	var suggs: Array = prov.call(&"get_suggestions", lines, 0, 7, false) as Array
	var found: bool = false
	for item_v: Variant in suggs:
		if item_v is Dictionary and str((item_v as Dictionary).get("display", "")) == "FADE FROM BLACK.":
			found = true
			break
	_check(found, "FADE FROM BLACK. appears in FountainAutocompleteProvider.get_suggestions()")


func _test_propp_folktale_link_parser() -> void:
	var pal_cls: GDScript = ResourceLoader.load(
		"res://scripts/ui/propp_palette_panel.gd"
	) as GDScript
	var pal: Control = pal_cls.new() as Control
	root.add_child(pal)
	var linked: String = str(pal.call(&"_linkify_propp_example", "Morozko (Afanasyev #95)"))
	var tale_map: Dictionary = pal.get(&"_tale_by_afanasyev") as Dictionary
	var tale_key: String = str(tale_map.get("95", ""))
	var meta_map: Dictionary = pal.get(&"_tale_meta_id_by_key") as Dictionary
	var meta_id: String = str(meta_map.get(tale_key, ""))
	_check(
		not tale_key.is_empty() and not meta_id.is_empty()
		and linked.contains("[url=tale:%s]" % meta_id),
		"Propp folktale link parser resolves Morozko (Afanasyev #95) to valid tale key '%s'" % tale_key
	)
	root.remove_child(pal)
	pal.free()


func _test_glass_mode_persistence_and_theme() -> void:
	var prev_glass: bool = bool(_data_store.get(&"glass_mode"))
	_data_store.call(&"set_glass_mode", false)
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	await process_frame

	_data_store.call(&"set_glass_mode", true)
	await process_frame
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load("user://settings.cfg")
	var panel_sb: StyleBoxFlat = main_ui.theme.get_stylebox(&"panel", &"PanelContainer") as StyleBoxFlat
	var tab_sb: StyleBoxFlat = main_ui.theme.get_stylebox(&"panel", &"TabContainer") as StyleBoxFlat
	var bg_rect: TextureRect = main_ui.get(&"_bg_gradient_rect") as TextureRect
	var glass_win_ok: bool = (
		not main_ui.theme.has_stylebox(&"embedded_border", &"Window")
		and not main_ui.theme.has_stylebox(&"embedded_unfocused_border", &"Window")
	)
	_check(
		err == OK and bool(cfg.get_value("ui", "glass_mode", false))
		and panel_sb != null and panel_sb.bg_color.a < 0.9
		and tab_sb != null and tab_sb.bg_color.a < 0.9
		and bg_rect != null and bg_rect.visible
		and glass_win_ok,
		"DataStore.set_glass_mode(true) persists to settings.cfg, updates translucent Panel/TabContainer, and keeps Window chrome intact"
	)

	var nav_row: Node = main_ui.find_child("NavRow", true, false)
	var split_btn: Button = main_ui.find_child("SplitViewBtn", true, false) as Button
	var nav_ok: bool = nav_row != null and nav_row.get_child_count() == 10 and split_btn != null
	if nav_ok:
		var nav_btns: Array[Node] = nav_row.get_children()
		nav_btns.append(split_btn)
		for child: Node in nav_btns:
			var b: Button = child as Button
			if b == null or b.theme_type_variation != &"NavButton":
				nav_ok = false
				break
			if b.has_theme_stylebox_override(&"normal") or b.has_theme_stylebox_override(&"pressed"):
				nav_ok = false
				break
	_check(
		nav_ok,
		"All 10 NavRow buttons and SplitViewBtn use NavButton variation with no hardcoded stylebox overrides"
	)

	_data_store.call(&"set_glass_mode", false)
	await process_frame
	var solid_tab_sb: StyleBoxFlat = main_ui.theme.get_stylebox(&"panel", &"TabContainer") as StyleBoxFlat
	var solid_panel_sb: StyleBoxFlat = main_ui.theme.get_stylebox(&"panel", &"PanelContainer") as StyleBoxFlat
	var solid_win_ok: bool = (
		not main_ui.theme.has_stylebox(&"embedded_border", &"Window")
		and not main_ui.theme.has_stylebox(&"embedded_unfocused_border", &"Window")
	)
	_check(
		solid_tab_sb != null and solid_tab_sb.bg_color.a <= 0.001
		and solid_panel_sb != null and solid_panel_sb.bg_color.a >= 0.999 and solid_win_ok,
		"Disabling Glass Mode restores borderless TabContainer, opaque PanelContainer, and Window titlebar chrome"
	)

	_data_store.call(&"set_glass_mode", prev_glass)
	await process_frame
	root.remove_child(main_ui)
	main_ui.free()


func _test_menubutton_focus_all_and_lifecycle() -> void:
	var box: VBoxContainer = VBoxContainer.new()
	root.add_child(box)
	var b_none: Button = Button.new()
	b_none.focus_mode = Control.FOCUS_NONE
	var b_click: Button = Button.new()
	b_click.focus_mode = Control.FOCUS_CLICK
	var b_a11y: MenuButton = MenuButton.new()
	b_a11y.focus_mode = Control.FOCUS_ACCESSIBILITY
	var b_all: MenuButton = MenuButton.new()
	b_all.focus_mode = Control.FOCUS_ALL
	box.add_child(b_none)
	box.add_child(b_click)
	box.add_child(b_a11y)
	box.add_child(b_all)
	_check(
		not FocusLifecycleCls.is_focusable(b_none)
		and not FocusLifecycleCls.is_focusable(b_click)
		and not FocusLifecycleCls.is_focusable(b_a11y)
		and FocusLifecycleCls.is_focusable(b_all),
		"FocusLifecycle.is_focusable() accepts only Control.FOCUS_ALL (rejects NONE/CLICK/ACCESSIBILITY)"
	)
	root.remove_child(box)
	box.free()

	var sp_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	).instantiate() as Control
	var bs_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	).instantiate() as Control
	var pt_tab: Control = (
		ResourceLoader.load("res://scenes/tabs/projects_tab.tscn") as PackedScene
	).instantiate() as Control
	var cell_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	var cell: Control = cell_cls.new() as Control
	root.add_child(sp_tab)
	root.add_child(bs_tab)
	root.add_child(pt_tab)
	root.add_child(cell)
	cell.call(&"setup", 0, 0, 0, {
		"custom_title": "Opening",
		"synopsis": "Setup",
		"beat_ids": [1]
	})

	var exp_pdf_btn: MenuButton = sp_tab.find_child("ExportPdfBtn", true, false) as MenuButton
	var bulk_color_btn: MenuButton = bs_tab.find_child("BulkColorBtn", true, false) as MenuButton
	var cell_color_btn: MenuButton = cell.get(&"_color_btn") as MenuButton
	var card: PanelContainer = pt_tab.call(&"_build_project_card", {
		"id": "__p2_focus_card",
		"title": "Phase 2 Focus Card",
		"updated_at": "",
		"chapters": []
	}) as PanelContainer
	var card_exp_btn: MenuButton = (
		card.find_child("ExportMenuBtn", true, false) as MenuButton if card != null else null
	)
	var card_more_btn: MenuButton = (
		card.find_child("MoreActionsBtn", true, false) as MenuButton if card != null else null
	)
	_check(
		exp_pdf_btn != null and exp_pdf_btn.focus_mode == Control.FOCUS_ALL
		and bulk_color_btn != null and bulk_color_btn.focus_mode == Control.FOCUS_ALL
		and cell_color_btn != null and cell_color_btn.focus_mode == Control.FOCUS_ALL
		and card_exp_btn != null and card_exp_btn.focus_mode == Control.FOCUS_ALL
		and card_more_btn != null and card_more_btn.focus_mode == Control.FOCUS_ALL,
		"All 5 MenuButtons (ExportPdfBtn, BulkColorBtn, _color_btn, ExportMenuBtn, MoreActionsBtn) use Control.FOCUS_ALL"
	)

	if card != null:
		card.free()
	root.remove_child(cell)
	root.remove_child(pt_tab)
	root.remove_child(bs_tab)
	root.remove_child(sp_tab)
	cell.free()
	pt_tab.free()
	bs_tab.free()
	sp_tab.free()
