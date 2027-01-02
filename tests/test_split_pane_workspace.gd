## Headless test suite verifying Split View host, live reparenting, shortcuts, persistence, and sync.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _data_store: Node = null
var _events: Node = null
var _done: bool = false
var _started: bool = false


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if _done:
		return true
	if not _started:
		_started = true
		_run_and_quit()
	return false


func _run_and_quit() -> void:
	print("=== KGB Agent Split-Pane Workspace Test Suite ===")
	_check(_events != null and _data_store != null, "Autoloads Events and DataStore present")
	if _events != null and _data_store != null:
		await _run_all_tests()
	print("=== Split-Pane Summary: %d passed, %d failed ===" % [_passes, _failures])
	_done = true
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


func _run_all_tests() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_split: bool = bool(_data_store.get(&"split_view_enabled"))
	var prev_ratio: float = float(_data_store.get(&"split_view_ratio"))
	var prev_lang: String = str(_data_store.get(&"language"))

	# Reset split preference before creating MainController
	_data_store.call(&"set_split_view_enabled", false)
	_data_store.call(&"set_split_view_ratio", 0.52)

	# Create a multi-chapter test project with populated beats and scripts
	var schema_cls: GDScript = ResourceLoader.load("res://scripts/data/project_schema.gd") as GDScript
	var created_v: Variant = _data_store.call(&"create_project", "_SplitPaneTestProj", 3, 3, 4, "Test")
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	_check(not pid.is_empty(), "Created temporary test project")

	var chs_v: Variant = proj.get("chapters")
	var chs: Array = chs_v if chs_v is Array else []
	var ch1: Dictionary = chs[0] as Dictionary
	var ch1_id: String = str(ch1.get("id", "ch_1"))
	var ch2: Dictionary = schema_cls.call(&"create_chapter", 2, "Chapter 2 - Dock", 3, 3, 4) as Dictionary
	var ch2_id: String = str(ch2.get("id", "ch_2"))
	chs.append(ch2)
	proj["chapters"] = chs

	var mat1: Dictionary = ch1["matrix"] as Dictionary
	var cells1: Dictionary = mat1["cells"] as Dictionary
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_sp_1", "seq_code": "0100", "custom_title": "Opening Ambush",
		"beat_ids": [1], "synopsis": "Player enters courtyard", "notes": "Note 1", "locked": false
	}
	cells1["a1_r0_c1"] = {
		"beat_uid": "b_sp_2", "seq_code": "0110", "custom_title": "Midpoint Reveal",
		"beat_ids": [15], "synopsis": "Hidden vault opens", "notes": "Note 2", "locked": false
	}
	var mat2: Dictionary = ch2["matrix"] as Dictionary
	var cells2: Dictionary = mat2["cells"] as Dictionary
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_sp_3", "seq_code": "0200", "custom_title": "Chapter 2 Bridge",
		"beat_ids": [31], "synopsis": "Return across broken bridge", "notes": "Note 3", "locked": false
	}
	var scr: Dictionary = proj["script"] as Dictionary
	var bs: Dictionary = scr["beat_scripts"] as Dictionary
	bs["%s::b_sp_1" % ch1_id] = "INT. COURTYARD - NIGHT\n\nRain hammers the stone."
	bs["%s::b_sp_2" % ch1_id] = "INT. VAULT - NIGHT\n\nThe door groans open."
	bs["%s::b_sp_3" % ch2_id] = "EXT. BRIDGE - DAWN\n\nFog blankets the canyon."
	_data_store.call(&"save_project", pid, proj, "Seed split test", "test")
	_data_store.call(&"set_active_project", pid)

	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)

	var ws_split: HSplitContainer = main_ui.get_node("RootVBox/ContentMargin/WorkspaceSplit") as HSplitContainer
	var tc: TabContainer = main_ui.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	var dock: PanelContainer = main_ui.get_node("RootVBox/ContentMargin/WorkspaceSplit/SecondaryDock") as PanelContainer
	var split_btn: Button = main_ui.get_node("RootVBox/TopBar/Margin/HeaderHBox/SplitViewBtn") as Button

	_check(ws_split != null and tc != null and dock != null, "WorkspaceSplit, TabContainer, and SecondaryDock exist")
	_check(not dock.visible and not bool(main_ui.call(&"is_split_mode_active")), "Split mode starts disabled when setting is false")
	_check(tc.get_tab_count() == 10, "TabContainer has 10 tabs before split")

	# Test 1: Activate split mode, verify single-instance live reparenting & compact layout
	main_ui.call(&"select_tab", 3) # Mount Script tab first
	var script_before: Control = main_ui.call(&"get_workspace_tab", 3) as Control
	var script_edit: CodeEdit = script_before.get(&"_script_edit") as CodeEdit
	var preview_panel: PanelContainer = script_before.get(&"_preview_panel") as PanelContainer
	var preview_btn: Button = script_before.get(&"_preview_toggle_btn") as Button
	_check(not preview_panel.visible, "PreviewPanel starts hidden by default before split mode")
	preview_btn.button_pressed = true
	_check(preview_panel.visible, "PreviewPanel opens when toggled on before split mode")

	# Make an unsaved edit in Script tab before toggling split mode
	script_edit.text = "INT. COURTYARD - NIGHT\n\nUNSAVED EDIT LINE"
	script_before.set(&"_dirty_script", true)

	main_ui.call(&"set_split_mode", true, true)
	_check(bool(main_ui.call(&"is_split_mode_active")), "set_split_mode(true) activates split view")
	_check(dock.visible and split_btn.button_pressed, "SecondaryDock visible and SplitViewBtn pressed")
	_check(tc.current_tab == 2, "Left pane displays TAB_BEAT_STUDIO (2)")
	_check(tc.get_tab_count() == 10, "TabContainer preserves 10 slots via placeholder while docked")
	var script_docked: Control = main_ui.call(&"get_workspace_tab", 3) as Control
	_check(script_docked == script_before, "Live ScreenplayTab instance is reused (no duplicate)")
	_check(script_docked.get_parent() == dock and script_docked.visible, "ScreenplayTab reparented into SecondaryDock and visible")
	_check(script_edit.text.contains("UNSAVED EDIT LINE"), "Unsaved edits preserved when activating split view")
	_check(not preview_panel.visible, "PreviewPanel auto-collapses when docked in split mode")

	# Check compact minimum widths fit inside 1200x740
	var studio_tab: Control = main_ui.call(&"get_workspace_tab", 2) as Control
	var matrix_pane: Control = studio_tab.get(&"_matrix_pane") as Control
	var bank_pane: Control = studio_tab.get(&"_bank_pane") as Control
	var outline_panel: Control = script_docked.get(&"_outline_panel") as Control
	var editor_panel: Control = script_docked.get(&"_editor_panel") as Control
	var combined_min_w: float = (
		matrix_pane.custom_minimum_size.x + bank_pane.custom_minimum_size.x
		+ outline_panel.custom_minimum_size.x + editor_panel.custom_minimum_size.x
	)
	_check(
		combined_min_w <= 1120.0,
		"Compact split minimum widths fit inside 1200x740 (sum=%.0fpx)" % combined_min_w
	)

	# Test 2: BeatMatrixCell Open in Script button loads exact beat in ScreenplayTab without changing left pane
	var cells_map: Dictionary = studio_tab.get(&"_cells_by_coord") as Dictionary
	var cell_a1: Control = cells_map.get("a1_r0_c1") as Control
	_check(cell_a1 != null, "BeatStudioTab._cells_by_coord populated for a1_r0_c1")
	if cell_a1 != null:
		var cell_script_btn: Button = cell_a1.get(&"_script_btn") as Button
		_check(cell_script_btn != null and cell_script_btn.visible, "Filled BeatMatrixCell shows Open in Script button")
		cell_script_btn.pressed.emit()
		var seq_edit: LineEdit = script_docked.get(&"_seq_edit") as LineEdit
		var title_edit: LineEdit = script_docked.get(&"_title_edit") as LineEdit
		_check(seq_edit.text == "0110", "Clicking Open in Script loads SEQ. 0110 (got '%s')" % seq_edit.text)
		_check(title_edit.text == "Midpoint Reveal", "Clicking Open in Script loads beat title (got '%s')" % title_edit.text)
		_check(script_edit.text.contains("The door groans open."), "Clicking Open in Script loads Fountain body")
		_check(tc.current_tab == 2, "Left pane remains on Beat Studio while in split mode")

	# Test 3: Open in Table in ScreenplayTab switches chapter, selects cell, and scrolls in BeatStudioTab
	_events.emit_signal(&"open_beat_in_script", pid, ch2_id, "a0_r0_c0", "b_sp_3")
	var seq_edit2: LineEdit = script_docked.get(&"_seq_edit") as LineEdit
	_check(seq_edit2.text == "0200", "open_beat_in_script switches to Chapter 2 beat SEQ. 0200")
	script_docked.call(&"_on_jump_to_table_pressed")
	var studio_proj: Dictionary = studio_tab.get(&"_project") as Dictionary
	var sel_coords_v: Variant = studio_tab.get(&"_selected_coords")
	var sel_coords: Array = sel_coords_v if sel_coords_v is Array else []
	_check(str(studio_proj.get("active_chapter_id", "")) == ch2_id, "Open in Table activates beat's chapter in BeatStudioTab")
	_check(sel_coords.has("a0_r0_c0"), "Open in Table highlights target cell a0_r0_c0 in BeatStudioTab")
	var persisted_after_jump: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var disk_path: String = str(_data_store.call(&"_get_project_path", pid))
	var disk_after_jump: Dictionary = _data_store.call(&"_load_json_dict", disk_path) as Dictionary
	_check(
		str(persisted_after_jump.get("active_chapter_id", "")) == ch2_id
		and str(disk_after_jump.get("active_chapter_id", "")) == ch2_id,
		"Open in Table persists active_chapter_id in DataStore cache and on disk"
	)

	# Edge case: Jumping to a beat with empty chapter_id must not overwrite active_chapter_id
	var saved_cur_beat: Dictionary = (script_docked.get(&"_current_beat") as Dictionary).duplicate(true)
	script_docked.set(&"_current_beat", {"chapter_id": "", "coord": "a0_r0_c0", "beat_uid": "b_empty"})
	script_docked.call(&"_on_jump_to_table_pressed")
	var persisted_after_empty_jump: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	_check(
		str(persisted_after_empty_jump.get("active_chapter_id", "")) == ch2_id,
		"Open in Table with empty chapter_id skips overwriting active_chapter_id"
	)
	script_docked.set(&"_current_beat", saved_cur_beat)

	# Stale Screenplay full save must preserve Beat Studio pitch_text, continuity_summary, and active_chapter_id
	var stale_screenplay_proj: Dictionary = (
		(_data_store.call(&"load_project", pid) as Dictionary).duplicate(true)
	)
	var beat_studio_proj: Dictionary = (
		(_data_store.call(&"load_project", pid) as Dictionary).duplicate(true)
	)
	beat_studio_proj["active_chapter_id"] = ch1_id
	var bs_chs: Array = beat_studio_proj["chapters"] as Array
	var bs_ch1: Dictionary = bs_chs[0] as Dictionary
	bs_ch1["pitch_text"] = "Updated Beat Studio pitch logline"
	bs_ch1["continuity_summary"] = "Hero injured left arm in Chapter 1"
	_data_store.call(&"save_project", pid, beat_studio_proj, "Beat Studio chapter meta", "beat_studio")

	# Simulate stale Screenplay full save (e.g. SEQ renumber) with old chapter metadata & ch2 active
	stale_screenplay_proj["active_chapter_id"] = ch2_id
	var sp_chs: Array = stale_screenplay_proj["chapters"] as Array
	var sp_ch1: Dictionary = sp_chs[0] as Dictionary
	sp_ch1["pitch_text"] = "STALE_PITCH_SHOULD_NOT_OVERWRITE"
	sp_ch1["continuity_summary"] = "STALE_CONTINUITY_SHOULD_NOT_OVERWRITE"
	var sp_cells1: Dictionary = (sp_ch1["matrix"] as Dictionary)["cells"] as Dictionary
	(sp_cells1["a0_r0_c0"] as Dictionary)["seq_code"] = "0105"
	_data_store.call(&"save_project", pid, stale_screenplay_proj, "Stale SEQ renumber", "screenplay")

	var after_stale_sp: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var merged_ch1: Dictionary = (after_stale_sp["chapters"] as Array)[0] as Dictionary
	var merged_c0: Dictionary = (
		((merged_ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary
	)
	_check(
		str(after_stale_sp.get("active_chapter_id", "")) == ch1_id,
		"Stale Screenplay full save does not revert Beat Studio active_chapter_id"
	)
	_check(
		str(merged_ch1.get("pitch_text", "")) == "Updated Beat Studio pitch logline"
		and str(merged_ch1.get("continuity_summary", "")) == "Hero injured left arm in Chapter 1"
		and str(merged_c0.get("seq_code", "")) == "0105",
		"Stale Screenplay full save preserves pitch_text and continuity_summary while keeping SEQ edit"
	)
	# Restore ch2 active_chapter_id and reload studio_tab so Test 4 runs on the expected chapter
	_data_store.call(&"save_project", pid, {"active_chapter_id": ch2_id}, "", "screenplay")
	_events.emit_signal(&"active_chapter_changed", pid, ch2_id)

	# Test 4: Cross-pane editing sync without duplicate history entries
	var hist_node: Object = _data_store.get(&"history")
	var count_before: int = int(hist_node.call(&"get_entry_count")) if hist_node.has_method(&"get_entry_count") else 0
	studio_tab.call(&"_on_cell_inline_edited", "a0_r0_c0", "Chapter 2 Bridge Revised", "Updated synopsis")
	var title_after_studio: LineEdit = script_docked.get(&"_title_edit") as LineEdit
	_check(
		title_after_studio.text == "Chapter 2 Bridge Revised",
		"Editing beat in BeatStudioTab updates ScreenplayTab cleanly (got '%s')" % title_after_studio.text
	)
	script_edit.text = "EXT. BRIDGE - DAWN\n\nFog clears over the ravine."
	script_docked.set(&"_dirty_script", true)
	script_docked.call(&"_commit_script_edit")
	var count_after: int = int(hist_node.call(&"get_entry_count")) if hist_node.has_method(&"get_entry_count") else 0
	_check(
		count_after <= count_before + 2,
		"Cross-pane edits do not cause reload loops or duplicate history entries (%d -> %d)" % [count_before, count_after]
	)

	# Test 4b: Centralized cross-pane chapter switching flushes dirty edits across all tabs
	await _test_cross_pane_chapter_switch_flush(main_ui, pid, ch1_id, ch2_id)

	# Test 5: Closing split mode reparents ScreenplayTab back to TabContainer[2] and restores preview
	script_edit.text = "EXT. BRIDGE - DAWN\n\nKEEP ACROSS UNSPLIT"
	script_docked.set(&"_dirty_script", true)
	main_ui.call(&"set_split_mode", false, true)
	_check(not bool(main_ui.call(&"is_split_mode_active")), "set_split_mode(false) closes split view")
	_check(not dock.visible and not split_btn.button_pressed, "SecondaryDock hidden and SplitViewBtn unpressed")
	_check(tc.get_tab_count() == 10 and tc.get_tab_control(3) == script_before, "ScreenplayTab reparented back to TabContainer index 3")
	_check(script_edit.text.contains("KEEP ACROSS UNSPLIT"), "Unsaved edits preserved when closing split view")
	_check(preview_panel.visible, "PreviewPanel visibility restored when leaving split mode")

	# Test 5b: Screenplay diagnostics mount inside EditorVBox and gate visibility cleanly
	_test_screenplay_diagnostics_visibility(main_ui, script_before)

	# Test 6: Keyboard shortcuts Ctrl+1..9, text-input guard, and Ctrl+\
	var k_tab4: InputEventKey = InputEventKey.new()
	k_tab4.pressed = true
	k_tab4.ctrl_pressed = true
	k_tab4.keycode = KEY_5
	k_tab4.physical_keycode = KEY_5
	main_ui.call(&"_unhandled_key_input", k_tab4)
	_check(tc.current_tab == 4, "Ctrl+5 switches to tab index 4 (Ref Board)")

	# Focus a LineEdit and verify Ctrl+1 does NOT hijack text input
	var tmp_edit: LineEdit = LineEdit.new()
	main_ui.add_child(tmp_edit)
	tmp_edit.grab_focus()
	var k_tab1: InputEventKey = InputEventKey.new()
	k_tab1.pressed = true
	k_tab1.ctrl_pressed = true
	k_tab1.keycode = KEY_1
	k_tab1.physical_keycode = KEY_1
	main_ui.call(&"_unhandled_key_input", k_tab1)
	_check(tc.current_tab == 4, "Ctrl+1 does not switch tabs while LineEdit owns focus")
	tmp_edit.release_focus()
	main_ui.remove_child(tmp_edit)
	tmp_edit.queue_free()

	# Ctrl+\ toggles split mode on and off
	var k_split: InputEventKey = InputEventKey.new()
	k_split.pressed = true
	k_split.ctrl_pressed = true
	k_split.keycode = KEY_BACKSLASH
	k_split.physical_keycode = KEY_BACKSLASH
	main_ui.call(&"_unhandled_key_input", k_split)
	_check(bool(main_ui.call(&"is_split_mode_active")), "Ctrl+\\ activates split mode")
	main_ui.call(&"_unhandled_key_input", k_split)
	_check(not bool(main_ui.call(&"is_split_mode_active")), "Ctrl+\\ toggles split mode off")

	# Test 8: Split-mode cyclic tab switching, Ctrl+3 docked focus, Escape routing, and focus handoff
	var focus_cls: GDScript = ResourceLoader.load("res://scripts/ui/focus_lifecycle.gd") as GDScript
	var cell_cls: GDScript = ResourceLoader.load("res://scripts/ui/beat_matrix_cell.gd") as GDScript
	await _test_split_keyboard_workflows(main_ui, tc, split_btn, focus_cls, cell_cls)

	# Test 7: Persistence to user://settings.cfg and restore in a fresh MainController
	main_ui.call(&"set_split_mode", true, true)
	_data_store.call(&"set_split_view_ratio", 0.61)
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load("user://settings.cfg")
	_check(
		err == OK
		and bool(cfg.get_value("ui", "split_view_enabled", false)) == true
		and is_equal_approx(float(cfg.get_value("ui", "split_view_ratio", 0.0)), 0.61),
		"split_view_enabled and split_view_ratio persisted in user://settings.cfg"
	)

	root.remove_child(main_ui)
	main_ui.queue_free()

	# Reload fresh MainController and confirm it restores split mode and ratio
	var main_ui2: Control = main_packed.instantiate() as Control
	root.add_child(main_ui2)
	var tc2: TabContainer = main_ui2.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	_check(bool(main_ui2.call(&"is_split_mode_active")), "Fresh MainController restores saved split_view_enabled=true")
	_check(is_equal_approx(tc2.size_flags_stretch_ratio, 0.61), "Fresh MainController restores saved split_view_ratio=0.61")

	# Test 8: Debounced split-drag saves and skipped unchanged secret writes
	var ws_split2: HSplitContainer = (
		main_ui2.get_node("RootVBox/ContentMargin/WorkspaceSplit") as HSplitContainer
	)
	_data_store.call(&"set_split_view_ratio", 0.25)
	ws_split2.size = Vector2(2000.0, 600.0)
	var settings_before_drag: int = int(_data_store.get(&"_settings_save_count"))
	var secrets_before_drag: int = int(_data_store.get(&"_secrets_save_count"))
	for i: int in range(50):
		var target_ratio: float = 0.25 + float(i + 1) * 0.01
		tc2.size = Vector2(target_ratio * 2000.0, 600.0)
		main_ui2.call(&"_on_workspace_split_dragged", i)
	_check(
		int(_data_store.get(&"_settings_save_count")) == settings_before_drag,
		"50 rapid split drags perform 0 settings.cfg writes before debounce flush"
	)
	_check(
		int(_data_store.get(&"_secrets_save_count")) == secrets_before_drag,
		"50 rapid split drags perform 0 secrets.cfg writes before debounce flush"
	)
	main_ui2.call(&"_flush_pending_split_ratio")
	var cfg_debounced: ConfigFile = ConfigFile.new()
	var debounced_err: Error = cfg_debounced.load("user://settings.cfg")
	_check(
		int(_data_store.get(&"_settings_save_count")) == settings_before_drag + 1,
		"Debounce flush increments _settings_save_count by exactly 1"
	)
	_check(
		int(_data_store.get(&"_secrets_save_count")) == secrets_before_drag,
		"Debounce flush skips secrets.cfg write when API keys are unchanged"
	)
	_check(
		debounced_err == OK
		and is_equal_approx(float(cfg_debounced.get_value("ui", "split_view_ratio", 0.0)), 0.75),
		"user://settings.cfg stores final debounced split_view_ratio=0.75"
	)

	# Verify NOTIFICATION_WM_CLOSE_REQUEST flushes pending split drag immediately
	tc2.size = Vector2(0.42 * 2000.0, 600.0)
	main_ui2.call(&"_on_workspace_split_dragged", 51)
	main_ui2.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check(
		is_equal_approx(float(_data_store.get(&"split_view_ratio")), 0.42)
		and int(_data_store.get(&"_settings_save_count")) == settings_before_drag + 2
		and int(_data_store.get(&"_secrets_save_count")) == secrets_before_drag,
		"WM close notification flushes pending split ratio without rewriting secrets"
	)

	# Verify direct API key mutation and save_api_key both write user://secrets.cfg
	var secret_store_cls: GDScript = (
		ResourceLoader.load("res://scripts/data/secret_store.gd") as GDScript
	)
	var prev_gemini_key: String = str(_data_store.get(&"gemini_api_key"))
	var env_keys_map: Dictionary = _data_store.get(&"_env_api_keys") as Dictionary
	var had_env_gemini: bool = env_keys_map.has("gemini_api_key")
	var prev_env_gemini_val: Variant = env_keys_map.get("gemini_api_key", "")
	if had_env_gemini:
		env_keys_map.erase("gemini_api_key")
	var secrets_before_key: int = int(_data_store.get(&"_secrets_save_count"))
	_data_store.set(&"gemini_api_key", "gk_split_debounce_direct_test")
	_data_store.call(&"save_settings")
	var loaded_direct: Dictionary = secret_store_cls.call(&"load_secrets") as Dictionary
	_check(
		int(_data_store.get(&"_secrets_save_count")) == secrets_before_key + 1
		and str(loaded_direct.get("gemini", "")) == "gk_split_debounce_direct_test",
		"Direct gemini_api_key mutation + save_settings writes user://secrets.cfg"
	)
	_data_store.call(&"save_api_key", "gemini_api_key", "gk_split_debounce_setter_test")
	var loaded_setter: Dictionary = secret_store_cls.call(&"load_secrets") as Dictionary
	_check(
		int(_data_store.get(&"_secrets_save_count")) == secrets_before_key + 2
		and str(loaded_setter.get("gemini", "")) == "gk_split_debounce_setter_test",
		"save_api_key increments _secrets_save_count by 1 and updates user://secrets.cfg"
	)
	if had_env_gemini:
		env_keys_map["gemini_api_key"] = prev_env_gemini_val
	_data_store.set(&"gemini_api_key", prev_gemini_key)
	_data_store.call(&"save_settings")

	# Verify EN/RU localization keys exist
	_data_store.call(&"set_language", "ru")
	var split_btn2: Button = main_ui2.get_node("RootVBox/TopBar/Margin/HeaderHBox/SplitViewBtn") as Button
	_check(split_btn2.text == "Сплит", "SplitViewBtn localizes to Russian ('Сплит')")
	_data_store.call(&"set_language", "en")
	_check(split_btn2.text == "Split", "SplitViewBtn localizes to English ('Split')")

	root.remove_child(main_ui2)
	main_ui2.queue_free()

	# Cleanup temporary project and restore original settings
	_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_language", prev_lang)
	_data_store.call(&"set_split_view_enabled", prev_split)
	_data_store.call(&"set_split_view_ratio", prev_ratio)
	_data_store.call(&"set_active_project", prev_active)


func _test_screenplay_diagnostics_visibility(main_ui: Control, script_tab: Control) -> void:
	main_ui.call(&"select_tab", 2)
	var script_edit: CodeEdit = script_tab.get(&"_script_edit") as CodeEdit
	var diag_panel: PanelContainer = script_tab.get(&"_diag_panel") as PanelContainer
	var preview_panel: PanelContainer = script_tab.get(&"_preview_panel") as PanelContainer
	var preview_btn: Button = script_tab.get(&"_preview_toggle_btn") as Button
	var editor_vbox: Node = script_edit.get_parent()
	var status_row: Node = editor_vbox.get_node_or_null("StatusRow")

	_check(
		diag_panel != null and diag_panel.get_parent() == editor_vbox,
		"Screenplay _diag_panel mounts inside EditorVBox (_script_edit.get_parent())"
	)
	_check(
		status_row != null
		and diag_panel.get_index() == script_edit.get_index() + 1
		and diag_panel.get_index() < status_row.get_index(),
		"Screenplay _diag_panel sits immediately after ScriptEdit and above StatusRow"
	)

	preview_btn.button_pressed = false
	_check(not preview_panel.visible, "PreviewPanel is collapsed in 2-pane diagnostics check")

	script_tab.call(&"_run_fountain_diagnostics", "INT. COURTYARD - NIGHT\n\nRain hammers the stone.")
	_check(not diag_panel.visible, "Screenplay _diag_panel stays hidden on clean Fountain beat")

	script_tab.call(&"_run_fountain_diagnostics", "")
	_check(not diag_panel.visible, "Screenplay _diag_panel stays hidden on empty Fountain beat")

	script_tab.call(&"_run_fountain_diagnostics", "```fountain\nmissing slugline line\n```")
	_check(
		not preview_panel.visible and diag_panel.visible,
		"Screenplay _diag_panel appears on Fountain warnings/fences in 2-pane mode with Preview hidden"
	)

	main_ui.call(&"set_split_mode", true, true)
	_check(
		not preview_panel.visible and diag_panel.visible,
		"Screenplay _diag_panel stays visible on Fountain warnings in Split View with Preview collapsed"
	)

	script_tab.call(&"_run_fountain_diagnostics", "INT. COURTYARD - NIGHT\n\nClean scene restored.")
	_check(
		not diag_panel.visible,
		"Screenplay _diag_panel hides in Split View once Fountain diagnostics are clean"
	)

	script_tab.call(&"_run_fountain_diagnostics", "missing scene heading line")
	_check(
		diag_panel.visible,
		"Screenplay _diag_panel reappears in Split View on missing scene heading warning"
	)

	script_tab.call(&"_show_title_page_inline")
	_check(
		not script_edit.visible and not diag_panel.visible,
		"Screenplay _diag_panel hides when inline Title and Credits is open"
	)

	script_tab.call(&"_run_fountain_diagnostics", "missing scene heading line")
	_check(
		not diag_panel.visible,
		"Screenplay _diag_panel stays hidden if diagnostics run while Title and Credits is open"
	)

	main_ui.call(&"set_split_mode", false, true)
	var beat_list: ItemList = script_tab.get(&"_beat_list") as ItemList
	if beat_list != null and beat_list.item_count > 1:
		script_tab.call(&"_on_beat_selected", 1)


func _make_key(kc: Key, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = kc
	ev.physical_keycode = kc
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	return ev


func _test_split_keyboard_workflows(
	main_ui: Control,
	tc: TabContainer,
	split_btn: Button,
	focus_cls: GDScript,
	cell_cls: GDScript
) -> void:
	# Advance past frame-1 _process so subsequent await process_frame flushes call_deferred
	await process_frame

	# Enable split mode via Ctrl+\ and verify focus lands on a visible focusable control
	var k_split: InputEventKey = _make_key(KEY_BACKSLASH, true, false)
	main_ui.call(&"_unhandled_key_input", k_split)
	await process_frame
	var owner_after_ctrl_on: Control = root.gui_get_focus_owner()
	_check(
		bool(main_ui.call(&"is_split_mode_active"))
		and bool(focus_cls.call(&"is_focusable", owner_after_ctrl_on)),
		"Ctrl+\\ enabling split mode leaves focus on a visible focusable control (owner=%s)" % str(owner_after_ctrl_on)
	)

	# Cyclic Ctrl+Tab from TAB_BEAT_STUDIO (2) visits docked TAB_SCRIPT (3) and all primary tabs
	var k_next: InputEventKey = _make_key(KEY_TAB, true, false)
	var k_prev: InputEventKey = _make_key(KEY_TAB, true, true)
	var expected_forward: Array[int] = [3, 4, 5, 6, 7, 8, 9, 0, 1, 2]
	var forward_actual: Array[int] = []
	for _i: int in range(expected_forward.size()):
		main_ui.call(&"_unhandled_key_input", k_next)
		var is_script_focused: bool = bool(main_ui.get(&"_split_script_focused"))
		forward_actual.append(3 if is_script_focused else tc.current_tab)
	_check(
		forward_actual == expected_forward,
		"Ctrl+Tab in split mode visits docked TAB_SCRIPT and cycles all tabs (%s)" % str(forward_actual)
	)

	# Cyclic Ctrl+Shift+Tab from TAB_REF_BOARD (4) visits docked TAB_SCRIPT (3) then TAB_BEAT_STUDIO (2)
	main_ui.call(&"select_tab", 4)
	main_ui.call(&"_unhandled_key_input", k_prev)
	var prev_first_is_script: bool = bool(main_ui.get(&"_split_script_focused"))
	main_ui.call(&"_unhandled_key_input", k_prev)
	_check(
		prev_first_is_script and tc.current_tab == 2,
		"Ctrl+Shift+Tab from TAB_REF_BOARD (4) visits TAB_SCRIPT (3) then TAB_BEAT_STUDIO (2) (got %d)" % tc.current_tab
	)

	# Direct Ctrl+4 focuses the docked ScreenplayTab without switching left pane
	var script_docked: Control = main_ui.call(&"get_workspace_tab", 3) as Control
	var studio_tab: Control = main_ui.call(&"get_workspace_tab", 2) as Control
	main_ui.call(&"_unhandled_key_input", _make_key(KEY_4, true, false))
	await process_frame
	var owner_ctrl3: Control = root.gui_get_focus_owner()
	_check(
		tc.current_tab == 2
		and owner_ctrl3 != null
		and (owner_ctrl3 == script_docked or script_docked.is_ancestor_of(owner_ctrl3)),
		"Ctrl+4 in split mode focuses docked ScreenplayTab without switching left pane"
	)

	# Escape in docked ScreenplayTab clears search and preserves BeatStudioTab selection and kb drag
	var seed_sel: Array[String] = ["a0_r0_c0", "a1_r0_c1"]
	studio_tab.call(&"_apply_selection_change", seed_sel)
	cell_cls.call(&"set_kb_drag_payload", {"type": "matrix_cell", "coord": "a0_r0_c0"})
	var search_edit: LineEdit = script_docked.get(&"_search_edit") as LineEdit
	search_edit.text = "bridge"
	search_edit.grab_focus()
	main_ui.call(&"_unhandled_key_input", _make_key(KEY_ESCAPE))
	var sel_after_script_esc: Array = studio_tab.get(&"_selected_coords") as Array
	_check(
		search_edit.text.is_empty()
		and not search_edit.has_focus()
		and sel_after_script_esc.size() == 2
		and bool(cell_cls.call(&"has_kb_drag_payload")),
		"Escape in docked ScreenplayTab clears search and preserves BeatStudioTab selection and kb drag"
	)

	# Full viewport push_input Escape in docked ScreenplayTab stops AI drafting without BeatStudioTab intercepting
	var script_focus_ctrl: Control = focus_cls.call(&"find_first_focusable", script_docked) as Control
	var beat_list: Control = script_docked.get(&"_beat_list") as Control
	if beat_list != null:
		beat_list.grab_focus()
	elif script_focus_ctrl != null:
		script_focus_ctrl.grab_focus()
	script_docked.set(&"_ai_draft_active", true)
	root.push_input(_make_key(KEY_ESCAPE))
	var sel_after_draft_esc: Array = studio_tab.get(&"_selected_coords") as Array
	_check(
		not bool(script_docked.get(&"_ai_draft_active"))
		and sel_after_draft_esc.size() == 2
		and bool(cell_cls.call(&"has_kb_drag_payload")),
		"Viewport push_input Escape in docked ScreenplayTab stops AI drafting and keeps BeatStudioTab selection"
	)

	# Escape while focus is on TopBar does not dispatch to unfocused BeatStudioTab
	split_btn.grab_focus()
	root.push_input(_make_key(KEY_ESCAPE))
	var sel_after_topbar_esc: Array = studio_tab.get(&"_selected_coords") as Array
	_check(
		sel_after_topbar_esc.size() == 2 and bool(cell_cls.call(&"has_kb_drag_payload")),
		"Escape while focus is on TopBar does not clear unfocused BeatStudioTab selection"
	)

	# Escape with focus inside BeatStudioTab clears _selected_coords and keyboard drag payload
	var studio_focus_ctrl: Control = focus_cls.call(&"find_first_focusable", studio_tab) as Control
	if studio_focus_ctrl != null:
		studio_focus_ctrl.grab_focus()
	root.push_input(_make_key(KEY_ESCAPE))
	var sel_after_studio_esc: Array = studio_tab.get(&"_selected_coords") as Array
	_check(
		sel_after_studio_esc.is_empty() and not bool(cell_cls.call(&"has_kb_drag_payload")),
		"Escape with focus inside BeatStudioTab clears _selected_coords and kb drag payload"
	)

	# Escape with focus inside BeatStudioTab also clears kb drag payload when selection is empty
	cell_cls.call(&"set_kb_drag_payload", {"type": "matrix_cell", "coord": "a0_r0_c0"})
	if studio_focus_ctrl != null:
		studio_focus_ctrl.grab_focus()
	root.push_input(_make_key(KEY_ESCAPE))
	_check(
		not bool(cell_cls.call(&"has_kb_drag_payload")),
		"Escape with focus inside BeatStudioTab clears standalone kb drag payload"
	)

	# Picking up bank cards, switching pickup, and Escape on another card/tab refreshes source borders
	var active_bank: Array = studio_tab.call(&"_get_active_bank") as Array
	active_bank.append({
		"uid": "bk_test_1", "beat_ids": [1], "custom_title": "Bank Card 1",
		"synopsis": "First bank card", "notes": "", "locked": false
	})
	active_bank.append({
		"uid": "bk_test_2", "beat_ids": [2], "custom_title": "Bank Card 2",
		"synopsis": "Second bank card", "notes": "", "locked": false
	})
	studio_tab.call(&"_rebuild_bank_ui")
	var bank_map: Dictionary = studio_tab.get(&"_bank_cards_by_uid") as Dictionary
	var card1: Control = bank_map.get("bk_test_1") as Control
	var card2: Control = bank_map.get("bk_test_2") as Control
	_check(card1 != null and card2 != null, "Seeded two BeatBankCard instances in BeatStudioTab")
	if card1 != null and card2 != null:
		card1.grab_focus()
		card1._gui_input(_make_key(KEY_M))
		var c1_picked_sb: StyleBoxFlat = card1.get_theme_stylebox(&"panel") as StyleBoxFlat
		_check(
			c1_picked_sb != null
			and c1_picked_sb.border_width_left == 2
			and c1_picked_sb.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN),
			"Picked-up BeatBankCard shows 2px STATUS_WARN border"
		)

		# Switching pickup directly to card2 clears card1's warning border
		card2.grab_focus()
		card2._gui_input(_make_key(KEY_M))
		var c1_after_switch: StyleBoxFlat = card1.get_theme_stylebox(&"panel") as StyleBoxFlat
		var c2_picked_sb: StyleBoxFlat = card2.get_theme_stylebox(&"panel") as StyleBoxFlat
		_check(
			c1_after_switch != null
			and c1_after_switch.border_width_left == 1
			and not c1_after_switch.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN)
			and c2_picked_sb != null
			and c2_picked_sb.border_width_left == 2
			and c2_picked_sb.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN),
			"Switching pickup between BeatBankCards refreshes previous source card border"
		)

		# Pressing Escape on card1 clears card2's warning border
		card1.grab_focus()
		card1._gui_input(_make_key(KEY_ESCAPE))
		var c2_after_card_esc: StyleBoxFlat = card2.get_theme_stylebox(&"panel") as StyleBoxFlat
		_check(
			not bool(cell_cls.call(&"has_kb_drag_payload"))
			and c2_after_card_esc != null
			and c2_after_card_esc.border_width_left == 1
			and not c2_after_card_esc.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN),
			"Escape on another BeatBankCard clears original source card warning border"
		)

		# Picking up card1 then pressing Escape on another BeatStudioTab control clears card1 border
		card1.grab_focus()
		card1._gui_input(_make_key(KEY_M))
		if studio_focus_ctrl != null:
			studio_focus_ctrl.grab_focus()
		root.push_input(_make_key(KEY_ESCAPE))
		var c1_after_tab_esc: StyleBoxFlat = card1.get_theme_stylebox(&"panel") as StyleBoxFlat
		_check(
			not bool(cell_cls.call(&"has_kb_drag_payload"))
			and c1_after_tab_esc != null
			and c1_after_tab_esc.border_width_left == 1
			and not c1_after_tab_esc.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN),
			"Escape routed through BeatStudioTab clears source BeatBankCard warning border"
		)

	# Multi-cell pickup refreshes all source cells on set and Escape clear
	var cells_map: Dictionary = studio_tab.get(&"_cells_by_coord") as Dictionary
	var mcell_a: Control = cells_map.get("a0_r0_c0") as Control
	var mcell_b: Control = cells_map.get("a0_r0_c1") as Control
	if mcell_a != null and mcell_b != null:
		var multi_coords: Array[String] = ["a0_r0_c0", "a0_r0_c1"]
		studio_tab.call(&"_apply_selection_change", multi_coords)
		cell_cls.call(&"set_kb_drag_payload", {
			"type": str(cell_cls.get(&"DRAG_TYPE_MULTI")),
			"from_coords": multi_coords
		})
		var sb_a_pick: StyleBoxFlat = mcell_a.get_theme_stylebox(&"panel") as StyleBoxFlat
		var sb_b_pick: StyleBoxFlat = mcell_b.get_theme_stylebox(&"panel") as StyleBoxFlat
		_check(
			sb_a_pick != null and sb_b_pick != null
			and sb_a_pick.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN)
			and sb_b_pick.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN),
			"Multi-cell keyboard pickup highlights all source BeatMatrixCells with STATUS_WARN"
		)
		if studio_focus_ctrl != null:
			studio_focus_ctrl.grab_focus()
		root.push_input(_make_key(KEY_ESCAPE))
		var sb_a_clr: StyleBoxFlat = mcell_a.get_theme_stylebox(&"panel") as StyleBoxFlat
		var sb_b_clr: StyleBoxFlat = mcell_b.get_theme_stylebox(&"panel") as StyleBoxFlat
		_check(
			sb_a_clr != null and sb_b_clr != null
			and not (sb_a_clr.border_width_top == 2 and sb_a_clr.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN))
			and not (sb_b_clr.border_width_top == 2 and sb_b_clr.border_color.is_equal_approx(ThemeBuilder.STATUS_WARN)),
			"Escape clears multi-cell pickup warning borders across all source BeatMatrixCells"
		)

	# Closing split mode via Ctrl+\ when focus is in docked ScreenplayTab moves focus to visible primary tab
	if script_focus_ctrl != null:
		script_focus_ctrl.grab_focus()
	main_ui.call(&"_unhandled_key_input", k_split)
	await process_frame
	var owner_after_ctrl_off: Control = root.gui_get_focus_owner()
	_check(
		not bool(main_ui.call(&"is_split_mode_active"))
		and bool(focus_cls.call(&"is_focusable", owner_after_ctrl_off))
		and (owner_after_ctrl_off == studio_tab or studio_tab.is_ancestor_of(owner_after_ctrl_off)),
		"Ctrl+\\ closing split mode moves focus out of hidden SecondaryDock into active primary tab"
	)

	# Toggling split mode on and off via SplitViewBtn always leaves focus on a visible focusable control
	split_btn.grab_focus()
	split_btn.button_pressed = true
	await process_frame
	var owner_btn_on: Control = root.gui_get_focus_owner()
	_check(
		bool(main_ui.call(&"is_split_mode_active"))
		and bool(focus_cls.call(&"is_focusable", owner_btn_on)),
		"SplitViewBtn enabling split mode leaves focus on a visible focusable control"
	)
	if script_focus_ctrl != null:
		script_focus_ctrl.grab_focus()
	split_btn.button_pressed = false
	await process_frame
	var owner_btn_off: Control = root.gui_get_focus_owner()
	_check(
		not bool(main_ui.call(&"is_split_mode_active"))
		and bool(focus_cls.call(&"is_focusable", owner_btn_off))
		and (owner_btn_off == studio_tab or studio_tab.is_ancestor_of(owner_btn_off)),
		"SplitViewBtn closing split mode moves focus to a visible focusable control in active primary tab"
	)


func _find_option_index_by_meta(opt: OptionButton, target_meta: String) -> int:
	for i: int in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == target_meta:
			return i
	return -1


func _test_cross_pane_chapter_switch_flush(
	main_ui: Control, pid: String, ch1_id: String, ch2_id: String
) -> void:
	var studio_tab: Control = main_ui.call(&"get_workspace_tab", 2) as Control
	var script_tab: Control = main_ui.call(&"get_workspace_tab", 3) as Control
	var hist_node: Object = _data_store.get(&"history")

	# Ensure Chapter 1 is active and ScreenplayTab is scoped to Chapter 1
	_data_store.call(&"set_active_chapter", pid, ch1_id, "test")
	script_tab.set(&"_scope_chapter_id", ch1_id)
	script_tab.call(&"_populate_scope_options")
	script_tab.call(&"_rebuild_beat_list", false)
	await process_frame

	# 1) Dirty script, seq, title, and inline title-page survive BeatStudioTab chapter switch
	var script_edit: CodeEdit = script_tab.get(&"_script_edit") as CodeEdit
	var seq_edit: LineEdit = script_tab.get(&"_seq_edit") as LineEdit
	var title_edit: LineEdit = script_tab.get(&"_title_edit") as LineEdit
	var tp_author_edit: LineEdit = script_tab.get(&"_inline_tp_author_edit") as LineEdit
	script_edit.text = "INT. COURTYARD - NIGHT\n\nUNSAVED DIALOGUE BEFORE CH SWITCH"
	script_tab.set(&"_dirty_script", true)
	seq_edit.text = "0107"
	script_tab.set(&"_dirty_seq", true)
	title_edit.text = "Opening Ambush Flushed"
	script_tab.set(&"_dirty_title", true)
	tp_author_edit.text = "Flush Test Author"
	script_tab.set(&"_dirty_title_page", true)

	# Inject stale script data into BeatStudioTab._project to verify it cannot clobber DataStore
	var stale_studio_proj: Dictionary = studio_tab.get(&"_project") as Dictionary
	var stale_studio_scr: Dictionary = stale_studio_proj["script"] as Dictionary
	var stale_studio_bs: Dictionary = stale_studio_scr["beat_scripts"] as Dictionary
	stale_studio_bs["%s::b_sp_1" % ch1_id] = "STALE_STUDIO_SCRIPT_MUST_NOT_WIN"

	var studio_ch_opt: OptionButton = studio_tab.get(&"_chapter_option") as OptionButton
	var ch2_studio_idx: int = _find_option_index_by_meta(studio_ch_opt, ch2_id)
	var ch1_studio_idx: int = _find_option_index_by_meta(studio_ch_opt, ch1_id)
	_check(ch1_studio_idx >= 0 and ch2_studio_idx >= 0, "BeatStudioTab chapter dropdown has ch1/ch2")
	studio_tab.call(&"_on_chapter_selected", ch2_studio_idx)
	await process_frame

	var after_bs_switch: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var bs_scr: Dictionary = after_bs_switch["script"] as Dictionary
	var bs_map: Dictionary = bs_scr["beat_scripts"] as Dictionary
	var bs_tp: Dictionary = bs_scr["title_page"] as Dictionary
	var bs_ch1: Dictionary = (after_bs_switch["chapters"] as Array)[0] as Dictionary
	var bs_c0: Dictionary = (
		((bs_ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary
	)
	_check(
		str(after_bs_switch.get("active_chapter_id", "")) == ch2_id
		and str(script_tab.get(&"_scope_chapter_id")) == ch2_id,
		"BeatStudioTab chapter switch persists ch2 and updates ScreenplayTab scope"
	)
	_check(
		str(bs_map.get("%s::b_sp_1" % ch1_id, "")).contains("UNSAVED DIALOGUE BEFORE CH SWITCH")
		and not str(bs_map.get("%s::b_sp_1" % ch1_id, "")).contains("STALE_STUDIO_SCRIPT"),
		"BeatStudioTab chapter switch flushes _script_edit and blocks stale studio script overwrite"
	)
	_check(
		str(bs_c0.get("seq_code", "")) == "0107"
		and str(bs_c0.get("custom_title", "")) == "Opening Ambush Flushed"
		and str(bs_tp.get("author", "")) == "Flush Test Author",
		"BeatStudioTab chapter switch flushes _seq_edit, _title_edit, and inline title page"
	)

	# Switching back with no dirty edits restores Chapter 1 edits without adding history snapshots
	var hist_before_clean_switch: int = (
		int(hist_node.call(&"get_entry_count")) if hist_node.has_method(&"get_entry_count") else 0
	)
	studio_tab.call(&"_on_chapter_selected", ch1_studio_idx)
	await process_frame
	var hist_after_clean_switch: int = (
		int(hist_node.call(&"get_entry_count")) if hist_node.has_method(&"get_entry_count") else 0
	)
	_check(
		hist_after_clean_switch == hist_before_clean_switch,
		"Clean chapter switch adds 0 undo history snapshots (%d -> %d)"
		% [hist_before_clean_switch, hist_after_clean_switch]
	)
	_check(
		script_edit.text.contains("UNSAVED DIALOGUE BEFORE CH SWITCH")
		and seq_edit.text == "0107"
		and title_edit.text == "Opening Ambush Flushed",
		"Switching back to Chapter 1 restores all flushed screenplay edits"
	)

	# 2) Switching chapters from RefBoardTab flushes ScreenplayTab, BeatStudioTab, and RefBoardTab
	main_ui.call(&"select_tab", 4)
	var ref_tab: Control = main_ui.call(&"get_workspace_tab", 4) as Control
	await process_frame
	script_edit.text = "INT. COURTYARD - NIGHT\n\nUNSAVED SCRIPT BEFORE REFBOARD SWITCH"
	script_tab.set(&"_dirty_script", true)
	var story_out: TextEdit = studio_tab.get(&"_story_output") as TextEdit
	story_out.text = "Flushed Beat Studio treatment before RefBoard chapter switch"
	studio_tab.set(&"_story_dirty", true)
	ref_tab.call(&"_on_canvas_view_changed", Vector2(42.0, 24.0), 1.25)

	var ref_ch_opt: OptionButton = ref_tab.get(&"_chapter_opt") as OptionButton
	var ch2_ref_idx: int = _find_option_index_by_meta(ref_ch_opt, ch2_id)
	_check(ch2_ref_idx >= 0, "RefBoardTab chapter dropdown contains ch2")
	ref_tab.call(&"_on_chapter_selected", ch2_ref_idx)
	await process_frame

	var after_ref_switch: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var ref_scr: Dictionary = after_ref_switch["script"] as Dictionary
	var ref_bs_map: Dictionary = ref_scr["beat_scripts"] as Dictionary
	var ref_ch1: Dictionary = (after_ref_switch["chapters"] as Array)[0] as Dictionary
	var ref_board1: Dictionary = ref_ch1["ref_board"] as Dictionary
	_check(
		str(after_ref_switch.get("active_chapter_id", "")) == ch2_id
		and str(ref_bs_map.get("%s::b_sp_1" % ch1_id, "")).contains(
			"UNSAVED SCRIPT BEFORE REFBOARD SWITCH"
		),
		"RefBoardTab chapter switch flushes dirty ScreenplayTab script before reloading ch2"
	)
	_check(
		str(ref_ch1.get("story_text", "")).contains("Flushed Beat Studio treatment")
		and is_equal_approx(float(ref_board1.get("zoom", 1.0)), 1.25),
		"RefBoardTab chapter switch flushes BeatStudioTab treatment and RefBoardTab view state"
	)

	# Stale RefBoard full save with source_tab='ref_board' must protect merged['script']
	var stale_ref_proj: Dictionary = after_ref_switch.duplicate(true)
	((stale_ref_proj["script"] as Dictionary)["beat_scripts"] as Dictionary)["%s::b_sp_1" % ch1_id] = (
		"STALE_REF_BOARD_SCRIPT"
	)
	_data_store.call(&"save_project", pid, stale_ref_proj, "", "ref_board")
	var after_stale_ref: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var prot_scr: Dictionary = after_stale_ref["script"] as Dictionary
	var protected_bs: Dictionary = prot_scr["beat_scripts"] as Dictionary
	_check(
		str(protected_bs.get("%s::b_sp_1" % ch1_id, "")).contains(
			"UNSAVED SCRIPT BEFORE REFBOARD SWITCH"
		),
		"DataStore protects merged['script'] when source_tab == 'ref_board'"
	)

	# 3) Adding and deleting a chapter in BeatStudioTab flushes pending ScreenplayTab edits
	main_ui.call(&"select_tab", 2)
	_data_store.call(&"set_active_chapter", pid, ch1_id, "test")
	await process_frame
	script_edit.text = "INT. COURTYARD - NIGHT\n\nUNSAVED BEFORE ADD CHAPTER"
	script_tab.set(&"_dirty_script", true)
	title_edit.text = "Title Before Add Chapter"
	script_tab.set(&"_dirty_title", true)
	studio_tab.set(&"_chapter_dialog_mode", "add")
	var ch_name_edit: LineEdit = studio_tab.get(&"_chapter_name_edit") as LineEdit
	ch_name_edit.text = "Chapter 3 - Flush"
	studio_tab.call(&"_on_chapter_name_confirmed")
	await process_frame

	var after_add_ch: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var add_bs: Dictionary = (after_add_ch["script"] as Dictionary)["beat_scripts"] as Dictionary
	var add_ch1: Dictionary = (after_add_ch["chapters"] as Array)[0] as Dictionary
	var add_c0: Dictionary = (
		((add_ch1["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] as Dictionary
	)
	_check(
		(after_add_ch["chapters"] as Array).size() == 3
		and str(add_bs.get("%s::b_sp_1" % ch1_id, "")).contains("UNSAVED BEFORE ADD CHAPTER")
		and str(add_c0.get("custom_title", "")) == "Title Before Add Chapter",
		"BeatStudioTab add chapter flushes dirty ScreenplayTab script and title edits"
	)

	# Delete the newly added chapter while ScreenplayTab has a dirty inline title-page edit
	tp_author_edit.text = "Author Before Delete Chapter"
	script_tab.set(&"_dirty_title_page", true)
	studio_tab.call(&"_on_delete_chapter_confirmed")
	await process_frame

	var after_del_ch: Dictionary = _data_store.call(&"load_project", pid) as Dictionary
	var del_tp: Dictionary = (after_del_ch["script"] as Dictionary)["title_page"] as Dictionary
	var del_bs: Dictionary = (after_del_ch["script"] as Dictionary)["beat_scripts"] as Dictionary
	_check(
		(after_del_ch["chapters"] as Array).size() == 2
		and str(del_tp.get("author", "")) == "Author Before Delete Chapter"
		and str(del_bs.get("%s::b_sp_1" % ch1_id, "")).contains("UNSAVED BEFORE ADD CHAPTER"),
		"BeatStudioTab delete chapter flushes dirty ScreenplayTab edits and preserves ch1 script"
	)

	# Restore Chapter 2 active so subsequent tests run on the expected state
	_data_store.call(&"set_active_chapter", pid, ch2_id, "test")
	await process_frame

