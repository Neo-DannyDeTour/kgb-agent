## Headless regression suite verifying lazy tabs, lazy JSON parsing, and one-time V2 migration.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _data_store: Node = null
var _events: Node = null
var _done: bool = false
var _snapshot_taken: bool = false
var _cleanup_done: bool = false
var _saved_active_project_id: String = ""
var _saved_settings_existed: bool = false
var _saved_settings_bytes: PackedByteArray = PackedByteArray()
var _initial_project_ids: Array[String] = []
var _initial_history_ids: Array[String] = []


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	print("=== KGB Agent Startup Regression Test ===")
	_check(_events != null and _data_store != null, "Autoloads Events and DataStore present")
	if _events != null and _data_store != null:
		_snapshot_user_state()
		_test_lazy_data_store_and_breakdowns()
		_test_v2_migration_flag_and_on_demand_load()
		_test_main_lazy_tabs_and_return_visits()
		_test_cross_tab_routing_before_mount()
		_test_frameworks_deferred_sub_views()
		_test_beats_library_deferred_sub_views()
		_test_propp_lab_deferred_sub_views()
		_restore_and_cleanup_user_state()
	print("=== Startup Regression Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


## Safety net restoring user state if the tree finalizes early.
func _finalize() -> void:
	_restore_and_cleanup_user_state()


## Snapshots existing project IDs, history dirs, active project, and settings.cfg bytes.
func _snapshot_user_state() -> void:
	if _snapshot_taken or _data_store == null:
		return
	_snapshot_taken = true
	_saved_active_project_id = str(_data_store.get(&"active_project_id"))
	_initial_project_ids = _list_project_json_ids()
	_initial_history_ids = _list_history_dir_ids()
	var settings_abs: String = ProjectSettings.globalize_path("user://settings.cfg")
	_saved_settings_existed = FileAccess.file_exists(settings_abs)
	if _saved_settings_existed:
		_saved_settings_bytes = FileAccess.get_file_as_bytes(settings_abs)


## Deletes projects/history created during tests and restores settings.cfg verbatim.
func _restore_and_cleanup_user_state() -> void:
	if _cleanup_done or not _snapshot_taken:
		return
	_cleanup_done = true
	for pid: String in _list_project_json_ids():
		if not _initial_project_ids.has(pid):
			if _data_store != null:
				_data_store.call(&"delete_project", pid)
			var proj_abs: String = ProjectSettings.globalize_path("user://projects/%s.json" % pid)
			if FileAccess.file_exists(proj_abs):
				DirAccess.remove_absolute(proj_abs)
			_remove_dir_recursive(ProjectSettings.globalize_path("user://history/%s" % pid))
	for hid: String in _list_history_dir_ids():
		if not _initial_history_ids.has(hid):
			_remove_dir_recursive(ProjectSettings.globalize_path("user://history/%s" % hid))
	if _data_store != null:
		_data_store.set(&"active_project_id", _saved_active_project_id)
	var settings_abs: String = ProjectSettings.globalize_path("user://settings.cfg")
	if _saved_settings_existed:
		var f: FileAccess = FileAccess.open(settings_abs, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_saved_settings_bytes)
			f.close()
	elif FileAccess.file_exists(settings_abs):
		DirAccess.remove_absolute(settings_abs)


## Returns project IDs (filename stems) currently present in `user://projects/`.
func _list_project_json_ids() -> Array[String]:
	var ids: Array[String] = []
	var d: DirAccess = DirAccess.open("user://projects")
	if d == null:
		return ids
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if not d.current_is_dir() and fname.ends_with(".json"):
			ids.append(fname.trim_suffix(".json"))
		fname = d.get_next()
	d.list_dir_end()
	return ids


## Returns project history directory names currently present in `user://history/`.
func _list_history_dir_ids() -> Array[String]:
	var ids: Array[String] = []
	var d: DirAccess = DirAccess.open("user://history")
	if d == null:
		return ids
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if d.current_is_dir() and fname != "." and fname != "..":
			ids.append(fname)
		fname = d.get_next()
	d.list_dir_end()
	return ids


## Recursively removes an absolute directory path if it exists.
func _remove_dir_recursive(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d: DirAccess = DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var full: String = abs_dir.path_join(fname)
			if d.current_is_dir():
				_remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fname = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


## Verifies fresh DataStore parses zero static JSONs at _ready() and loads each lazily once.
func _test_lazy_data_store_and_breakdowns() -> void:
	var ds_script: GDScript = ResourceLoader.load("res://scripts/autoload/data_store.gd") as GDScript
	var ds: Node = ds_script.new()
	root.add_child(ds)

	var cache_v: Variant = ds.get(&"_json_cache")
	var bd_cache_v: Variant = ds.get(&"_builtin_breakdowns")
	var cache: Dictionary = cache_v if cache_v is Dictionary else {}
	var bd_cache: Dictionary = bd_cache_v if bd_cache_v is Dictionary else {}
	_check(cache.is_empty(), "Fresh DataStore._ready() parses 0 static JSON files")
	_check(bd_cache.is_empty(), "Fresh DataStore._ready() parses 0 built-in breakdowns")
	_check(not ds.is_processing() and not ds.is_physics_processing(), "DataStore idle processing off")

	var bd_ids_v: Variant = ds.call(&"list_breakdowns")
	var bd_ids: Array = bd_ids_v if bd_ids_v is Array else []
	_check(bd_ids.size() >= 8, "list_breakdowns() lists >= 8 built-in breakdowns")
	var bd_after_list: Dictionary = ds.get(&"_builtin_breakdowns") as Dictionary
	_check(bd_after_list.is_empty(), "list_breakdowns() does not parse breakdown JSON files")

	var propp_v: Variant = ds.get(&"propp_data")
	var propp_d: Dictionary = propp_v if propp_v is Dictionary else {}
	var cache_after: Dictionary = ds.get(&"_json_cache") as Dictionary
	_check(not propp_d.is_empty(), "Object.get(&'propp_data') lazily parses propp_data.json")
	_check(
		cache_after.size() == 1 and cache_after.has("propp_data"),
		"Only propp_data was parsed on first access (size=%d)" % cache_after.size()
	)

	var ep1_v: Variant = ds.call(&"load_breakdown", "hl2_ep1")
	var ep1: Dictionary = ep1_v if ep1_v is Dictionary else {}
	var bd_after_one: Dictionary = ds.get(&"_builtin_breakdowns") as Dictionary
	_check(not ep1.is_empty(), "load_breakdown('hl2_ep1') parses hl2_ep1_breakdown.json")
	_check(
		bd_after_one.size() == 1 and bd_after_one.has("hl2_ep1"),
		"Only hl2_ep1 breakdown parsed on demand (size=%d)" % bd_after_one.size()
	)

	for prop_name: StringName in [
		&"kgb_beats_data", &"video_clips_manifest", &"propp_data", &"frameworks_data",
		&"formalism_extract", &"craft_lessons", &"book_boulevard", &"video_sources",
		&"one_page_gdd_data", &"hl2_ep1_breakdown", &"hl2_ep2_breakdown"
	]:
		var val: Variant = ds.get(prop_name)
		var d: Dictionary = val if val is Dictionary else {}
		_check(not d.is_empty(), "Lazy property DataStore.%s resolves non-empty" % str(prop_name))

	root.remove_child(ds)
	ds.queue_free()


## Verifies V1->V2 migration runs once, writes settings flag, skips repeats, and load_project works.
func _test_v2_migration_flag_and_on_demand_load() -> void:
	var ds_script: GDScript = ResourceLoader.load("res://scripts/autoload/data_store.gd") as GDScript
	var v1_id: String = "_reg_v1_mig_test"
	var v1_skip_id: String = "_reg_v1_skip_test"
	var v1_path: String = "user://projects/%s.json" % v1_id
	var v1_bak: String = v1_path + ".v1.bak"
	var v1_skip_path: String = "user://projects/%s.json" % v1_skip_id
	var v1_skip_bak: String = v1_skip_path + ".v1.bak"

	_write_v1_stub(v1_path, v1_id)
	var ds1: Node = ds_script.new()
	root.add_child(ds1)
	ds1.set(&"_v2_migrated", false)
	ds1.call(&"_migrate_v1_projects_to_v2")
	var migrated_raw: Dictionary = _read_json_dict(v1_path)
	_check(
		int(migrated_raw.get("schema_version", 1)) == 2 and migrated_raw.has("chapters"),
		"First migration upgrades V1 project file to V2"
	)
	_check(FileAccess.file_exists(v1_bak), "First migration writes .v1.bak backup")

	var cfg: ConfigFile = ConfigFile.new()
	var cfg_err: Error = cfg.load("user://settings.cfg")
	_check(
		cfg_err == OK and bool(cfg.get_value("migration", "v2_migrated", false)),
		"Migration persists [migration] v2_migrated = true in settings.cfg"
	)
	root.remove_child(ds1)
	ds1.queue_free()

	_write_v1_stub(v1_skip_path, v1_skip_id)
	var ds2: Node = ds_script.new()
	root.add_child(ds2)
	var unmigrated_raw: Dictionary = _read_json_dict(v1_skip_path)
	_check(
		not unmigrated_raw.has("chapters") and not FileAccess.file_exists(v1_skip_bak),
		"Repeat launch with v2_migrated=true skips _migrate_v1_projects_to_v2() scan"
	)
	var norm_v: Variant = ds2.call(&"load_project", v1_skip_id)
	var norm_d: Dictionary = norm_v if norm_v is Dictionary else {}
	_check(
		int(norm_d.get("schema_version", 1)) == 2 and norm_d.has("chapters"),
		"load_project() still normalizes externally imported V1 files on demand"
	)
	root.remove_child(ds2)
	ds2.queue_free()

	for p: String in [v1_path, v1_bak, v1_skip_path, v1_skip_bak]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## Verifies MainController mounts only ProjectsTab at launch and caches each tab on first select.
func _test_main_lazy_tabs_and_return_visits() -> void:
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	var main_ui: Control = main_packed.instantiate() as Control
	root.add_child(main_ui)
	var tc: TabContainer = main_ui.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	_check(tc.get_tab_count() == 10, "MainController TabContainer has 10 tabs")
	_check(
		not main_ui.is_processing() and not main_ui.is_physics_processing(),
		"MainController idle processing remains disabled"
	)
	_check(bool(main_ui.call(&"is_tab_mounted", 0)), "TAB_PROJECTS (0) mounted at cold launch")
	var hidden_deferred: bool = true
	for i: int in range(1, 10):
		var ctrl: Control = tc.get_tab_control(i)
		if bool(main_ui.call(&"is_tab_mounted", i)) or not bool(ctrl.get_meta(&"deferred_tab", false)):
			hidden_deferred = false
	_check(hidden_deferred, "Tabs 1..9 start as deferred placeholders")

	var mounted_refs: Array[Control] = []
	for i: int in range(10):
		main_ui.call(&"select_tab", i)
		_check(
			bool(main_ui.call(&"is_tab_mounted", i)) and tc.get_tab_count() == 10,
			"select_tab(%d) mounts tab and preserves tab_count == 10" % i
		)
		mounted_refs.append(tc.get_tab_control(i))

	var all_cached: bool = true
	for i: int in range(10):
		main_ui.call(&"select_tab", 0)
		main_ui.call(&"select_tab", i)
		if tc.get_tab_control(i) != mounted_refs[i]:
			all_cached = false
	_check(all_cached, "Returning to previously visited tabs reuses cached tab instances")

	root.remove_child(main_ui)
	main_ui.queue_free()


## Verifies cross-tab Events mount target tabs on demand and deliver payloads without duplication.
func _test_cross_tab_routing_before_mount() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created_v: Variant = _data_store.call(&"create_project", "_RegRouteTest", 3, 3, 4, "Test")
	var created: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(created.get("id", ""))
	_data_store.call(&"set_active_project", pid)

	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene

	# 1. send_formula_to_studio before Beat Studio is mounted
	var m1: Control = main_packed.instantiate() as Control
	root.add_child(m1)
	var tc1: TabContainer = m1.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	var formula_beats: Array[int] = [1, 2]
	_events.emit_signal(&"send_formula_to_studio", formula_beats, "propp", "Propp Note X")
	var s1: Control = tc1.get_tab_control(2)
	var bank1_v: Variant = s1.call(&"_get_active_bank")
	var bank1: Array = bank1_v if bank1_v is Array else []
	var mission1: TextEdit = s1.get(&"_story_mission_edit") as TextEdit
	_check(
		bool(m1.call(&"is_tab_mounted", 2)) and tc1.current_tab == 2 and bank1.size() == 2
		and mission1.text.contains("Propp Note X"),
		"send_formula_to_studio mounts Beat Studio and applies 2 beats + note once"
	)
	root.remove_child(m1)
	m1.queue_free()

	# 2. use_framework_in_studio before Beat Studio is mounted
	var m2: Control = main_packed.instantiate() as Control
	root.add_child(m2)
	var tc2: TabContainer = m2.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	_events.emit_signal(&"use_framework_in_studio", "campbell", "")
	var s2: Control = tc2.get_tab_control(2)
	var fw_opt: OptionButton = s2.get(&"_framework_option") as OptionButton
	var fw_meta: String = (
		str(fw_opt.get_item_metadata(fw_opt.selected)) if fw_opt.selected >= 0 else ""
	)
	_check(
		bool(m2.call(&"is_tab_mounted", 2)) and tc2.current_tab == 2 and fw_meta == "campbell",
		"use_framework_in_studio mounts Beat Studio and selects 'campbell'"
	)
	root.remove_child(m2)
	m2.queue_free()

	# 3. add_beat_to_studio before mount (1x) and after mount (1x, no duplication)
	var created3_v: Variant = _data_store.call(&"create_project", "_RegBeatTest", 3, 3, 4, "Test")
	var created3: Dictionary = created3_v if created3_v is Dictionary else {}
	var pid3: String = str(created3.get("id", ""))
	_data_store.call(&"set_active_project", pid3)
	var m3: Control = main_packed.instantiate() as Control
	root.add_child(m3)
	var tc3: TabContainer = m3.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	_events.emit_signal(&"add_beat_to_studio", 7)
	var s3: Control = tc3.get_tab_control(2)
	var bank3_a: Array = s3.call(&"_get_active_bank") as Array
	_check(
		bool(m3.call(&"is_tab_mounted", 2)) and tc3.current_tab == 2 and bank3_a.size() == 1,
		"add_beat_to_studio mounts Beat Studio and appends beat once"
	)
	_events.emit_signal(&"add_beat_to_studio", 8)
	var bank3_b: Array = s3.call(&"_get_active_bank") as Array
	_check(
		bank3_b.size() == 2,
		"Second add_beat_to_studio (already mounted) appends beat once without duplication"
	)
	root.remove_child(m3)
	m3.queue_free()
	if not pid3.is_empty():
		_data_store.call(&"delete_project", pid3)

	# 4. open_beat_in_library before 55 Beats is mounted
	var m4: Control = main_packed.instantiate() as Control
	root.add_child(m4)
	var tc4: TabContainer = m4.get_node("RootVBox/ContentMargin/WorkspaceSplit/TabContainer") as TabContainer
	_events.emit_signal(&"open_beat_in_library", 31)
	var lib4: Control = tc4.get_tab_control(5)
	_check(
		bool(m4.call(&"is_tab_mounted", 5)) and tc4.current_tab == 5
		and int(lib4.get(&"_selected_beat_id")) == 31,
		"open_beat_in_library mounts 55 Beats tab and selects beat #31"
	)
	root.remove_child(m4)
	m4.queue_free()

	if not pid.is_empty():
		_data_store.call(&"delete_project", pid)
	_data_store.call(&"set_active_project", prev_active)


## Verifies FrameworksLessonsTab defers Book cover decoding and hidden sub-views until visited.
func _test_frameworks_deferred_sub_views() -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/frameworks_lessons_tab.tscn"
	) as PackedScene
	var tab: Control = packed.instantiate() as Control
	root.add_child(tab)
	var cover_cache: Dictionary = tab.get(&"_cover_cache") as Dictionary
	var books_grid: GridContainer = tab.get(&"_books_grid") as GridContainer
	var craft_list: ItemList = tab.get(&"_craft_topic_list") as ItemList
	_check(
		cover_cache.is_empty() and books_grid.get_child_count() == 0 and craft_list.item_count == 0,
		"FrameworksLessonsTab._ready() decodes 0 book covers and defers hidden sub-views"
	)
	tab.call(&"_switch_sub_view", 3)
	var pump_start: int = Time.get_ticks_msec()
	while tab.is_processing() and Time.get_ticks_msec() - pump_start < 15000:
		tab.call(&"_process", 0.016)
		OS.delay_msec(4)
	var books_after: GridContainer = tab.get(&"_books_grid") as GridContainer
	var covers_after: Dictionary = tab.get(&"_cover_cache") as Dictionary
	_check(
		books_after.get_child_count() > 0 and not covers_after.is_empty()
		and not tab.is_processing(),
		"FrameworksLessonsTab populates Book Boulevard and decodes covers on sub-view 3"
	)
	root.remove_child(tab)
	tab.queue_free()


## Verifies BeatsLibraryTab defers 117 video source cards and BeatTimelineEditor breakdown loading.
func _test_beats_library_deferred_sub_views() -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/beats_library_tab.tscn"
	) as PackedScene
	var tab: Control = packed.instantiate() as Control
	root.add_child(tab)
	var sources_vbox: VBoxContainer = tab.get(&"_sources_vbox") as VBoxContainer
	var timeline: Control = tab.get(&"_timeline_editor") as Control
	var bd_opt: OptionButton = timeline.get(&"_breakdown_option") as OptionButton
	_check(
		sources_vbox.get_child_count() == 0 and bd_opt.item_count == 0,
		"BeatsLibraryTab._ready() builds 0 video source cards and defers timeline breakdowns"
	)
	tab.call(&"_switch_sub_view", 1)
	_check(
		bd_opt.item_count >= 8,
		"BeatsLibraryTab populates timeline breakdowns on first switch to sub-view 1"
	)
	tab.call(&"_switch_sub_view", 3)
	_check(
		sources_vbox.get_child_count() > 0,
		"BeatsLibraryTab populates video source cards on first switch to sub-view 3"
	)
	root.remove_child(tab)
	tab.queue_free()


## Verifies ProppLabTab populates only sub-view 0 at _ready() and defers Examples & Builder.
func _test_propp_lab_deferred_sub_views() -> void:
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/propp_lab_tab.tscn"
	) as PackedScene
	var tab: Control = packed.instantiate() as Control
	root.add_child(tab)
	var funcs_vbox: VBoxContainer = tab.get(&"_funcs_vbox") as VBoxContainer
	var all_ex: Array = tab.get(&"_all_examples") as Array
	var palette: GridContainer = tab.get(&"_symbol_palette_grid") as GridContainer
	_check(
		funcs_vbox.get_child_count() > 0 and all_ex.is_empty() and palette.get_child_count() == 0,
		"ProppLabTab._ready() populates Notation (0) and defers Worked Examples (1) & Builder (2)"
	)
	tab.call(&"_switch_sub_view", 1)
	var ex_after: Array = tab.get(&"_all_examples") as Array
	_check(ex_after.size() >= 45, "ProppLabTab populates worked examples on sub-view 1")
	tab.call(&"_switch_sub_view", 2)
	_check(palette.get_child_count() > 0, "ProppLabTab builds symbol palette on sub-view 2")
	root.remove_child(tab)
	tab.queue_free()


func _write_v1_stub(path: String, proj_id: String) -> void:
	var fa: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if fa != null:
		fa.store_string(JSON.stringify({
			"id": proj_id, "title": "Legacy V1 Test", "schema_version": 1,
			"matrix": {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}
		}, "\t"))
		fa.close()


func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
