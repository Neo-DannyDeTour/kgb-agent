## Headless regression suite and 50-project benchmark for DataStore metadata index & tab gating.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

var _data_store: Node = null
var _events: Node = null
var _ran: bool = false
var _passes: int = 0
var _failures: int = 0
var _temp_ids: Array[String] = []
var _temp_files: Array[String] = []


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")
	_events = root.get_node_or_null("Events")


func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_run_all_async()
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _run_all_async() -> void:
	print("=== Project Metadata Index & Visibility-Gated Tabs Regression Suite ===")
	if _data_store == null or _events == null:
		_check(false, "Required autoloads DataStore and Events present")
		quit(1)
		return
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var prev_lang: String = str(_data_store.get(&"language"))

	_test_index_lazy_load_parity_and_mutations()
	await _test_benchmark_50_projects_and_tab_gating()
	await _test_projects_tab_cards_crud_and_search_debounce()

	_cleanup_temp_artifacts()
	_data_store.call(&"set_language", prev_lang)
	if not prev_active.is_empty():
		_data_store.call(&"set_active_project", prev_active)
	else:
		_data_store.call(&"set_active_project", "")

	print("=== Regression Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _cleanup_temp_artifacts() -> void:
	for pid: String in _temp_ids:
		_data_store.call(&"delete_project", pid)
	_temp_ids.clear()
	for fpath: String in _temp_files:
		if FileAccess.file_exists(fpath):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(fpath))
	_temp_files.clear()


func _test_index_lazy_load_parity_and_mutations() -> void:
	_data_store.call(&"invalidate_project_cache")
	_check(
		not bool(_data_store.get(&"_project_index_loaded")),
		"invalidate_project_cache() resets _project_index_loaded to false"
	)

	var p1: Dictionary = _data_store.call(
		&"create_project", "IdxAlpha", 3, 3, 4, "Alpha premise", "Ch Alpha"
	) as Dictionary
	var p1_id: String = str(p1.get("id", ""))
	_temp_ids.append(p1_id)

	var scans_before_first: int = int(_data_store.get(&"_project_dir_scan_count"))
	var list1: Array = _data_store.call(&"list_project_summaries") as Array
	var scans_after_first: int = int(_data_store.get(&"_project_dir_scan_count"))
	var loads_before_second: int = int(_data_store.get(&"_project_load_count"))
	var list2: Array = _data_store.call(&"list_project_summaries") as Array
	var scans_after_second: int = int(_data_store.get(&"_project_dir_scan_count"))
	var loads_after_second: int = int(_data_store.get(&"_project_load_count"))
	_check(
		scans_after_first - scans_before_first == 1 and scans_after_second == scans_after_first
		and loads_after_second == loads_before_second and list1.size() == list2.size(),
		"list_project_summaries() lazily scans disk once and executes 0 scans/deep-copies after"
	)

	var s1: Dictionary = _data_store.call(&"get_project_summary", p1_id) as Dictionary
	s1["title"] = "MutatedCopy"
	var s1_fresh: Dictionary = _data_store.call(&"get_project_summary", p1_id) as Dictionary
	_check(
		str(s1_fresh.get("title", "")) == "IdxAlpha"
		and str(s1_fresh.get("active_chapter_title", "")) == "Ch Alpha"
		and int(s1_fresh.get("chapter_count", 0)) == 1
		and int(s1_fresh.get("beat_count", -1)) == 0,
		"get_project_summary() returns isolated shallow copy with accurate summary fields"
	)

	var loaded: Dictionary = _data_store.call(&"load_project", p1_id) as Dictionary
	var chs: Array = loaded["chapters"] as Array
	var ch0: Dictionary = chs[0] as Dictionary
	ch0["title"] = "Ch Alpha Updated"
	ch0["framework_id"] = "save_the_cat"
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"] as Dictionary
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "notes": "", "locked": false, "is_custom": true
	}
	loaded["title"] = "IdxAlpha Renamed"
	_data_store.call(&"set_active_project", p1_id)
	_data_store.call(&"save_project", p1_id, loaded, "Rename & add beat", "beat_studio")
	var s1_saved: Dictionary = _data_store.call(&"get_project_summary", p1_id) as Dictionary
	_check(
		str(s1_saved.get("title", "")) == "IdxAlpha Renamed"
		and str(s1_saved.get("active_chapter_title", "")) == "Ch Alpha Updated"
		and str(s1_saved.get("framework_id", "")) == "save_the_cat"
		and int(s1_saved.get("beat_count", 0)) == 1,
		"save_project() incrementally updates metadata index fields"
	)

	var undo_ok: bool = bool(_data_store.call(&"undo_project"))
	var s1_undo: Dictionary = _data_store.call(&"get_project_summary", p1_id) as Dictionary
	var redo_ok: bool = bool(_data_store.call(&"redo_project"))
	var s1_redo: Dictionary = _data_store.call(&"get_project_summary", p1_id) as Dictionary
	_check(
		undo_ok and str(s1_undo.get("title", "")) == "IdxAlpha"
		and int(s1_undo.get("beat_count", -1)) == 0
		and redo_ok and str(s1_redo.get("title", "")) == "IdxAlpha Renamed"
		and int(s1_redo.get("beat_count", -1)) == 1,
		"_apply_history_snapshot() (undo/redo) updates metadata index incrementally"
	)

	var dup: Dictionary = _data_store.call(&"duplicate_project", p1_id) as Dictionary
	var dup_id: String = str(dup.get("id", ""))
	_temp_ids.append(dup_id)
	var dup_sum: Dictionary = _data_store.call(&"get_project_summary", dup_id) as Dictionary
	_check(
		not dup_id.is_empty() and str(dup_sum.get("title", "")).contains("(Copy)"),
		"duplicate_project() inserts new project into metadata index"
	)

	var exp_path: String = str(_data_store.call(&"export_project_json", p1_id, "user://exports/__idx_imp.json"))
	_temp_files.append(exp_path)
	var imp_json: Dictionary = _data_store.call(&"import_project_json", exp_path) as Dictionary
	var imp_json_id: String = str(imp_json.get("id", ""))
	_temp_ids.append(imp_json_id)
	var imp_json_sum: Dictionary = _data_store.call(&"get_project_summary", imp_json_id) as Dictionary
	_check(
		not imp_json_id.is_empty() and str(imp_json_sum.get("title", "")) == "IdxAlpha Renamed",
		"import_project_json() inserts imported project into metadata index"
	)

	var md_path: String = "user://exports/__idx_script_imp.md"
	_temp_files.append(md_path)
	var mf: FileAccess = FileAccess.open(md_path, FileAccess.WRITE)
	if mf != null:
		mf.store_string("# Imported Script\n\n## Scene 1\nINT. LAB - NIGHT\n\nA pulse.\n")
		mf.close()
	var imp_file_res: Dictionary = _data_store.call(&"import_project_file", md_path) as Dictionary
	var imp_file_id: String = str(imp_file_res.get("project_id", ""))
	if not imp_file_id.is_empty():
		_temp_ids.append(imp_file_id)
	var imp_file_sum: Dictionary = _data_store.call(&"get_project_summary", imp_file_id) as Dictionary
	_check(
		bool(imp_file_res.get("ok", false)) and not imp_file_sum.is_empty(),
		"import_project_file() inserts imported project into metadata index"
	)

	var starter_id: String = str(_data_store.call(&"open_starter_project"))
	var starter_sum: Dictionary = _data_store.call(&"get_project_summary", starter_id) as Dictionary
	_check(
		not starter_id.is_empty() and not starter_sum.is_empty(),
		"open_starter_project() ensures starter project is present in metadata index"
	)

	var full_list: Array = _data_store.call(&"list_projects") as Array
	var sum_list: Array = _data_store.call(&"list_project_summaries") as Array
	var order_match: bool = (full_list.size() == sum_list.size())
	if order_match:
		for i: int in range(full_list.size()):
			var fd: Dictionary = full_list[i] as Dictionary
			var sd: Dictionary = sum_list[i] as Dictionary
			if str(fd.get("id", "")) != str(sd.get("id", "")):
				order_match = false
				break
	_check(order_match, "list_project_summaries() matches list_projects() sort order exactly")

	_data_store.call(&"delete_project", dup_id)
	_temp_ids.erase(dup_id)
	var after_del_sum: Dictionary = _data_store.call(&"get_project_summary", dup_id) as Dictionary
	_check(after_del_sum.is_empty(), "delete_project() removes entry from metadata index")

	_data_store.call(&"invalidate_project_cache", p1_id)
	_check(
		not (_data_store.get(&"_project_metadata_index") as Dictionary).has(p1_id)
		and not bool(_data_store.get(&"_project_index_loaded")),
		"invalidate_project_cache(id) clears affected summary and marks index for reload"
	)
	var reloaded_sum: Dictionary = _data_store.call(&"get_project_summary", p1_id) as Dictionary
	_check(
		str(reloaded_sum.get("title", "")) == "IdxAlpha Renamed",
		"get_project_summary(id) reloads invalidated entry from disk cleanly"
	)


func _test_benchmark_50_projects_and_tab_gating() -> void:
	var bench_ids: Array[String] = []
	for i: int in range(50):
		var proj: Dictionary = _data_store.call(
			&"create_project", "BenchProj_%02d" % i, 3, 3, 4, "Benchmark premise %d" % i, "Ch 1"
		) as Dictionary
		var pid: String = str(proj.get("id", ""))
		if not pid.is_empty():
			bench_ids.append(pid)
			_temp_ids.append(pid)
	var active_pid: String = bench_ids[bench_ids.size() - 1]
	_data_store.call(&"set_active_project", active_pid)

	# Prime metadata index once
	var primed: Array = _data_store.call(&"list_project_summaries") as Array
	_check(primed.size() >= 50, "Benchmark seeded >= 50 projects (count=%d)" % primed.size())

	var prev_split: bool = bool(_data_store.get(&"split_view_enabled"))
	_data_store.call(&"set_split_view_enabled", false)
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	var tc: TabContainer = (
		main_ui.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	)

	# Mount BeatStudio(2), Screenplay(3), RefBoard(4) so they stay mounted when hidden
	main_ui.call(&"select_tab", 2)
	main_ui.call(&"select_tab", 3)
	main_ui.call(&"select_tab", 4)
	await process_frame

	var projects_tab: Control = tc.get_tab_control(0)
	var beat_studio_tab: Control = tc.get_tab_control(2)
	var screenplay_tab: Control = tc.get_tab_control(3)
	var ref_board_tab: Control = tc.get_tab_control(4)

	var active_proj: Dictionary = _data_store.call(&"load_project", active_pid) as Dictionary
	var chs: Array = active_proj["chapters"] as Array
	var ch0: Dictionary = chs[0] as Dictionary

	# Measure 10 saves (5 plain pan/zoom settles + 5 structural saves from ref_board)
	var scans_before: int = int(_data_store.get(&"_project_dir_scan_count"))
	var loads_before: int = int(_data_store.get(&"_project_load_count"))
	var pt_refreshes_before: int = int(projects_tab.get(&"_refresh_count"))

	var t0: int = Time.get_ticks_usec()
	for i: int in range(5):
		_data_store.call(&"save_project", active_pid, active_proj, "", "")
	ch0["title"] = "Ch 1 Structural Edit"
	for i: int in range(5):
		_data_store.call(&"save_project", active_pid, active_proj, "", "ref_board")
	await process_frame
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	var scans_delta: int = int(_data_store.get(&"_project_dir_scan_count")) - scans_before
	var loads_delta: int = int(_data_store.get(&"_project_load_count")) - loads_before
	var pt_refreshes_delta: int = int(projects_tab.get(&"_refresh_count")) - pt_refreshes_before
	print("[BENCH] 50-project save_project x10 (5 plain + 5 structural): %.2f ms (scans=%d, loads=%d, pt_rebuilds=%d)" % [
		elapsed_ms, scans_delta, loads_delta, pt_refreshes_delta
	])

	_check(
		scans_delta == 0 and loads_delta == 0,
		"50-project save_project triggers 0 DirAccess scans and 0 load_project deep copies"
	)
	_check(
		pt_refreshes_delta == 0 and bool(projects_tab.get(&"_projects_dirty")),
		"Hidden ProjectsTab executes 0 card rebuilds on save and sets _projects_dirty = true"
	)
	var updated_sum: Dictionary = _data_store.call(&"get_project_summary", active_pid) as Dictionary
	_check(
		str(updated_sum.get("title", "")).contains("BenchProj_49")
		and str(updated_sum.get("active_chapter_title", "")).contains("Ch 1 Structural Edit"),
		"DataStore.get_project_summary() updates immediately after structural save"
	)
	_check(
		bool(beat_studio_tab.get(&"_structure_dirty"))
		and bool(screenplay_tab.get(&"_structure_dirty")),
		"Hidden BeatStudioTab and ScreenplayTab marked _structure_dirty without load_project()"
	)

	# Switch to BeatStudioTab -> should reload once and clear _structure_dirty
	var loads_bs_before: int = int(_data_store.get(&"_project_load_count"))
	main_ui.call(&"select_tab", 2)
	var loads_bs_delta: int = int(_data_store.get(&"_project_load_count")) - loads_bs_before
	_check(
		loads_bs_delta == 1 and not bool(beat_studio_tab.get(&"_structure_dirty")),
		"Switching to hidden dirty BeatStudioTab reloads once (loads=%d)" % loads_bs_delta
	)

	# Now RefBoardTab is hidden; emit structural change from beat_studio
	var loads_rb_hidden_before: int = int(_data_store.get(&"_project_load_count"))
	_data_store.call(&"save_project", active_pid, active_proj, "", "beat_studio")
	var loads_rb_hidden_delta: int = int(_data_store.get(&"_project_load_count")) - loads_rb_hidden_before
	_check(
		loads_rb_hidden_delta == 0 and bool(ref_board_tab.get(&"_structure_dirty")),
		"Hidden RefBoardTab marks _structure_dirty with 0 load_project() calls"
	)

	# Switch to ScreenplayTab -> reloads once
	var loads_sp_before: int = int(_data_store.get(&"_project_load_count"))
	main_ui.call(&"select_tab", 3)
	var loads_sp_delta: int = int(_data_store.get(&"_project_load_count")) - loads_sp_before
	_check(
		loads_sp_delta == 1 and not bool(screenplay_tab.get(&"_structure_dirty")),
		"Switching to hidden dirty ScreenplayTab reloads once (loads=%d)" % loads_sp_delta
	)

	# Switch to RefBoardTab -> reloads once
	var loads_rb_before: int = int(_data_store.get(&"_project_load_count"))
	main_ui.call(&"select_tab", 4)
	var loads_rb_delta: int = int(_data_store.get(&"_project_load_count")) - loads_rb_before
	_check(
		loads_rb_delta == 1 and not bool(ref_board_tab.get(&"_structure_dirty")),
		"Switching to hidden dirty RefBoardTab reloads once (loads=%d)" % loads_rb_delta
	)

	# Switch back to ProjectsTab -> flushes _projects_dirty once with 0 scans & 0 deep copies
	var scans_pt_show: int = int(_data_store.get(&"_project_dir_scan_count"))
	var loads_pt_show: int = int(_data_store.get(&"_project_load_count"))
	var pt_ref_before_show: int = int(projects_tab.get(&"_refresh_count"))
	main_ui.call(&"select_tab", 0)
	_check(
		int(projects_tab.get(&"_refresh_count")) - pt_ref_before_show == 1
		and not bool(projects_tab.get(&"_projects_dirty"))
		and int(_data_store.get(&"_project_dir_scan_count")) == scans_pt_show
		and int(_data_store.get(&"_project_load_count")) == loads_pt_show,
		"Returning to ProjectsTab flushes dirty cards once with 0 disk scans and 0 deep copies"
	)

	# Verify RU locale preserves project summary and AI status tooltip
	_data_store.call(&"set_language", "ru")
	await process_frame
	var ru_sum: Dictionary = _data_store.call(&"get_project_summary", active_pid) as Dictionary
	var ai_btn: Button = main_ui.find_child("AiStatusBtn", true, false) as Button
	_check(
		str(ru_sum.get("title", "")).contains("BenchProj_49")
		and str(ru_sum.get("active_chapter_title", "")).contains("Ch 1 Structural Edit")
		and ai_btn != null and not ai_btn.tooltip_text.is_empty(),
		"Summary and MainController AiStatusBtn preserve formatting in Russian locale"
	)
	_data_store.call(&"set_language", "en")
	await process_frame

	root.remove_child(main_ui)
	main_ui.free()
	_data_store.call(&"set_split_view_enabled", prev_split)


func _test_projects_tab_cards_crud_and_search_debounce() -> void:
	var pt_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn") as PackedScene
	var pt: Control = pt_packed.instantiate() as Control
	root.add_child(pt)
	await process_frame

	# 1. Duplicate -> 1 rebuild
	var seed_p: Dictionary = _data_store.call(
		&"create_project", "CardCheckUnique", 3, 3, 4, "UniquePremiseXYZ", "Ch 1"
	) as Dictionary
	var seed_id: String = str(seed_p.get("id", ""))
	_temp_ids.append(seed_id)
	await process_frame

	var r_before_dup: int = int(pt.get(&"_refresh_count"))
	pt.call(&"_on_duplicate_project_pressed", seed_id)
	_data_store.call(&"wait_for_project_lifecycle_tasks")
	await process_frame
	await process_frame
	var r_after_dup: int = int(pt.get(&"_refresh_count"))
	_check(
		r_after_dup - r_before_dup == 1,
		"ProjectsTab duplicate executes exactly 1 list rebuild (got %d)" % (r_after_dup - r_before_dup)
	)
	# Track the duplicated project ID for cleanup
	for s_var: Variant in (_data_store.call(&"list_project_summaries") as Array):
		var sd: Dictionary = s_var as Dictionary
		if str(sd.get("title", "")).begins_with("CardCheckUnique (Copy)"):
			var did: String = str(sd.get("id", ""))
			if not _temp_ids.has(did):
				_temp_ids.append(did)

	# 2. Import JSON -> 1 rebuild
	var imp_path: String = str(_data_store.call(&"export_project_json", seed_id, "user://exports/__pt_imp.json"))
	_temp_files.append(imp_path)
	var r_before_imp: int = int(pt.get(&"_refresh_count"))
	pt.call(&"_on_import_file_selected", imp_path)
	await process_frame
	var r_after_imp: int = int(pt.get(&"_refresh_count"))
	_check(
		r_after_imp - r_before_imp == 1,
		"ProjectsTab import JSON executes exactly 1 list rebuild (got %d)" % (r_after_imp - r_before_imp)
	)
	for s_var: Variant in (_data_store.call(&"list_project_summaries") as Array):
		var sd: Dictionary = s_var as Dictionary
		var sid: String = str(sd.get("id", ""))
		if str(sd.get("title", "")) == "CardCheckUnique" and sid != seed_id and not _temp_ids.has(sid):
			_temp_ids.append(sid)

	# 3. Delete -> 1 rebuild
	pt.set(&"_pending_delete_id", seed_id)
	var r_before_del: int = int(pt.get(&"_refresh_count"))
	pt.call(&"_on_delete_confirmed")
	await process_frame
	_data_store.call(&"wait_for_project_lifecycle_tasks")
	await process_frame
	var r_after_del: int = int(pt.get(&"_refresh_count"))
	_temp_ids.erase(seed_id)
	_check(
		r_after_del - r_before_del == 1,
		"ProjectsTab delete executes exactly 1 list rebuild (got %d)" % (r_after_del - r_before_del)
	)

	# 4. 10-character search query debounce: 0 immediate rebuilds, 1 after timer, 0 scans/loads
	var search_edit: LineEdit = pt.get(&"_search_edit") as LineEdit
	var projects_list: VBoxContainer = pt.get(&"_projects_list") as VBoxContainer
	var scans_before_s: int = int(_data_store.get(&"_project_dir_scan_count"))
	var loads_before_s: int = int(_data_store.get(&"_project_load_count"))
	var r_before_s: int = int(pt.get(&"_refresh_count"))
	var query_str: String = "BenchProj_"
	var acc: String = ""
	for i: int in range(query_str.length()):
		acc += query_str[i]
		search_edit.text = acc
		pt.call(&"_on_search_changed", acc)
	var r_immediate_s: int = int(pt.get(&"_refresh_count"))
	_check(
		r_immediate_s == r_before_s,
		"10-char rapid search typing defers rebuilds via debounce timer (immediate=%d)" % (r_immediate_s - r_before_s)
	)
	# Trigger debounce timeout (simulating timer expiry without sleeping real wall-clock if headless)
	pt.call(&"_on_search_debounce_timeout")
	await process_frame
	var r_after_s: int = int(pt.get(&"_refresh_count"))
	var scans_after_s: int = int(_data_store.get(&"_project_dir_scan_count"))
	var loads_after_s: int = int(_data_store.get(&"_project_load_count"))
	_check(
		r_after_s - r_before_s == 1
		and scans_after_s == scans_before_s
		and loads_after_s == loads_before_s
		and projects_list.get_child_count() == 50,
		"Debounced 10-char search filters 50 cards in memory with 1 rebuild, 0 scans, 0 deep copies"
	)

	root.remove_child(pt)
	pt.free()
