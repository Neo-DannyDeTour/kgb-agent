## Automated test and benchmark suite for async WorkerThreadPool non-PDF exports and imports.
extends SceneTree

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all_tests()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s" % label)


func _await_flag(state: Dictionary, timeout_sec: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while not bool(state.get("done", false)) and Time.get_ticks_msec() < deadline:
		await process_frame


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	var model_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/screenplay_model.gd"
	) as GDScript
	var fdx_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/fdx_codec.gd"
	) as GDScript
	var nar_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/exporters/narrative_exporter.gd"
	) as GDScript
	var tab_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/screenplay_tab.tscn"
	) as PackedScene
	_check(
		ds != null and model_cls != null and fdx_cls != null
		and nar_cls != null and tab_scene != null,
		"Load DataStore, exporters, FdxCodec, and ScreenplayTab scene"
	)
	if ds != null and model_cls != null and fdx_cls != null and nar_cls != null and tab_scene != null:
		var sample_proj: Dictionary = _make_two_chapter_project()
		_test_deferred_dialog_and_cancel(ds, tab_scene, sample_proj)
		await _test_all_formats_byte_parity(ds, model_cls, fdx_cls, nar_cls, sample_proj)
		await _test_screenplay_tab_chapter_scoped_export(ds, model_cls, nar_cls, tab_scene, sample_proj)
		await _test_async_imports_and_errors(ds, model_cls, fdx_cls, tab_scene, sample_proj)
		await _test_path_traversal_and_edge_cases(ds, sample_proj)
		await _test_freed_tab_safety(ds, fdx_cls, tab_scene)
		await _test_benchmark_and_regression(ds, model_cls, fdx_cls, nar_cls, tab_scene)
	print("SCREENPLAY ASYNC IO TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_deferred_dialog_and_cancel(
	ds: Node,
	tab_scene: PackedScene,
	proj: Dictionary
) -> void:
	var tab: Node = tab_scene.instantiate()
	root.add_child(tab)
	tab.set(&"_project", proj)
	var specs: Array[Array] = [
		["fountain", false, "fountain"],
		["fdx", false, "fdx"],
		["md", false, "md"],
		["json", false, "json"],
		["csv", false, "csv"],
		["html", false, "html"],
		["ink", true, "ink"],
		["yarn", true, "yarn"],
		["twee", true, "twee"],
		["articy", true, "articy.json"],
		["json", true, "json"]
	]
	var all_deferred: bool = true
	var all_canceled: bool = true
	for spec: Array in specs:
		var fmt: String = str(spec[0])
		var is_eng: bool = bool(spec[1])
		var expected_ext: String = str(spec[2])
		tab.call(&"_export_script", fmt, is_eng, true)
		var content_now: String = str(tab.get(&"_pending_export_content"))
		var ext_now: String = str(tab.get(&"_pending_export_ext"))
		var fmt_now: String = str(tab.get(&"_pending_export_fmt"))
		var eng_now: bool = bool(tab.get(&"_pending_export_is_engine"))
		var active_now: int = int(ds.call(&"get_active_screenplay_export_task_count"))
		if (
			not content_now.is_empty() or ext_now != expected_ext or fmt_now != fmt
			or eng_now != is_eng or active_now != 0 or bool(tab.get(&"_export_busy"))
		):
			all_deferred = false
		tab.call(&"_on_export_dialog_canceled")
		if (
			not str(tab.get(&"_pending_export_ext")).is_empty()
			or not str(tab.get(&"_pending_export_fmt")).is_empty()
			or not str(tab.get(&"_pending_export_content")).is_empty()
			or bool(tab.get(&"_pending_export_is_engine"))
			or int(ds.call(&"get_active_screenplay_export_task_count")) != 0
		):
			all_canceled = false
	_check(
		all_deferred,
		"All 10 non-PDF formats defer serialization out of _export_script with 0 worker tasks"
	)
	_check(
		all_canceled,
		"Canceling _export_dialog clears all pending export metadata and spawns 0 worker tasks"
	)
	root.remove_child(tab)
	tab.free()


func _sync_export(
	model_cls: GDScript,
	fdx_cls: GDScript,
	nar_cls: GDScript,
	proj: Dictionary,
	fmt: String,
	ext: String,
	is_eng: bool,
	ch_filter: String,
	lang: String
) -> String:
	if is_eng:
		return str(nar_cls.call(&"export_project", fmt, proj, ch_filter, lang))
	match ext:
		"fountain":
			return str(model_cls.call(&"export_project_fountain", proj, ch_filter, lang))
		"fdx":
			return str(fdx_cls.call(&"export_project_fdx", proj, ch_filter, lang))
		"md":
			return str(model_cls.call(&"export_project_markdown", proj, ch_filter, lang))
		"json":
			return str(model_cls.call(&"export_project_json", proj, ch_filter, lang))
		"csv":
			return str(model_cls.call(&"export_project_csv", proj, ch_filter, lang))
		_:
			return str(model_cls.call(&"export_project_printable_html", proj, ch_filter, lang))


func _test_all_formats_byte_parity(
	ds: Node,
	model_cls: GDScript,
	fdx_cls: GDScript,
	nar_cls: GDScript,
	proj: Dictionary
) -> void:
	var main_tid: int = OS.get_thread_caller_id()
	var specs: Array[Array] = [
		["fountain", false, "fountain"],
		["fdx", false, "fdx"],
		["md", false, "md"],
		["json", false, "json"],
		["csv", false, "csv"],
		["html", false, "html"],
		["ink", true, "ink"],
		["yarn", true, "yarn"],
		["twee", true, "twee"],
		["articy", true, "articy.json"],
		["json", true, "json"]
	]
	for spec: Array in specs:
		var fmt: String = str(spec[0])
		var is_eng: bool = bool(spec[1])
		var ext: String = str(spec[2])
		var label_tag: String = "%s_%s" % [fmt, "eng" if is_eng else "scr"]
		var target: String = "/tmp/__test_async_parity_%s.%s" % [label_tag, ext]
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		var expected: String = _sync_export(
			model_cls, fdx_cls, nar_cls, proj, fmt, ext, is_eng, "", "en"
		)
		var state: Dictionary = {"done": false, "res": {}, "cb_tid": -1}
		var cb: Callable = func(res: Dictionary) -> void:
			state["res"] = res
			state["cb_tid"] = OS.get_thread_caller_id()
			state["done"] = true
		var tid: int = int(ds.call(
			&"export_screenplay_text_async",
			proj, fmt, ext, is_eng, "", "en", target, cb, true
		))
		await _await_flag(state, 15.0)
		var res: Dictionary = state["res"]
		var written_bytes: PackedByteArray = (
			FileAccess.get_file_as_bytes(target) if FileAccess.file_exists(target)
			else PackedByteArray()
		)
		_check(
			tid >= 0 and bool(state["done"]) and int(state["cb_tid"]) == main_tid
			and bool(res.get("ok", false)) and str(res.get("path", "")) == target
			and written_bytes == expected.to_utf8_buffer()
			and not expected.is_empty(),
			"Async export byte-for-byte parity for %s (.%s)" % [label_tag, ext]
		)
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
	_check(
		int(ds.call(&"get_active_screenplay_export_task_count")) == 0,
		"All 11 async export worker tasks reaped cleanly"
	)


func _test_screenplay_tab_chapter_scoped_export(
	ds: Node,
	model_cls: GDScript,
	nar_cls: GDScript,
	tab_scene: PackedScene,
	proj: Dictionary
) -> void:
	var tab: Node = tab_scene.instantiate()
	root.add_child(tab)
	tab.set(&"_project", proj)
	tab.set(&"_scope_chapter_id", "ch_2")
	var exp_btn: MenuButton = (
		tab.get_node_or_null(^"RootVBox/TopBar/TopRow/ExportPdfBtn") as MenuButton
	)
	var status_lbl: Label = tab.find_child("StatusLabel", true, false) as Label

	# Chapter-scoped Fountain export via ScreenplayTab
	var f_target: String = "/tmp/__test_tab_ch2_scoped.fountain"
	if FileAccess.file_exists(f_target):
		DirAccess.remove_absolute(f_target)
	tab.call(&"_export_script", "fountain", false)
	tab.call(&"_on_export_file_selected", f_target)
	_check(
		bool(tab.get(&"_export_busy")) and exp_btn != null and exp_btn.disabled,
		"ScreenplayTab disables export menu button and sets _export_busy during non-PDF export"
	)
	var deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_export_busy")) and Time.get_ticks_msec() < deadline:
		await process_frame
	var expected_f: String = str(
		model_cls.call(&"export_project_fountain", proj, "ch_2", str(ds.get(&"language")))
	)
	var written_f: PackedByteArray = FileAccess.get_file_as_bytes(f_target)
	_check(
		not bool(tab.get(&"_export_busy")) and exp_btn != null and not exp_btn.disabled
		and written_f == expected_f.to_utf8_buffer()
		and status_lbl != null and status_lbl.text.contains(f_target),
		"ScreenplayTab chapter-scoped Fountain async export matches sync bytes and updates status"
	)
	if FileAccess.file_exists(f_target):
		DirAccess.remove_absolute(f_target)

	# Chapter-scoped Ink engine export via ScreenplayTab
	var ink_target: String = "/tmp/__test_tab_ch2_scoped.ink"
	if FileAccess.file_exists(ink_target):
		DirAccess.remove_absolute(ink_target)
	tab.call(&"_export_script", "ink", true, true)
	tab.call(&"_on_export_file_selected", ink_target)
	var ink_deadline: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_export_busy")) and Time.get_ticks_msec() < ink_deadline:
		await process_frame
	var expected_ink: String = str(
		nar_cls.call(&"export_project", "ink", proj, "ch_2", str(ds.get(&"language")))
	)
	var written_ink: PackedByteArray = FileAccess.get_file_as_bytes(ink_target)
	_check(
		not bool(tab.get(&"_export_busy")) and written_ink == expected_ink.to_utf8_buffer(),
		"ScreenplayTab chapter-scoped Ink async export matches sync bytes"
	)
	if FileAccess.file_exists(ink_target):
		DirAccess.remove_absolute(ink_target)
	root.remove_child(tab)
	tab.free()


func _test_async_imports_and_errors(
	ds: Node,
	model_cls: GDScript,
	fdx_cls: GDScript,
	tab_scene: PackedScene,
	proj: Dictionary
) -> void:
	var main_tid: int = OS.get_thread_caller_id()
	var fdx_path: String = "/tmp/__test_async_import.fdx"
	var ftn_path: String = "/tmp/__test_async_import.fountain"
	var bad_fdx_path: String = "/tmp/__test_async_import_empty.fdx"
	var fdx_str: String = str(fdx_cls.call(&"export_project_fdx", proj, "", "en"))
	var ftn_str: String = str(model_cls.call(&"export_project_fountain", proj, "", "en"))
	_write_text(fdx_path, fdx_str)
	_write_text(ftn_path, ftn_str)
	_write_text(bad_fdx_path, "")

	# 1. Direct DataStore.import_screenplay_async for .fdx and .fountain
	for pair: Array in [[fdx_path, "fdx"], [ftn_path, "fountain"]]:
		var p: String = str(pair[0])
		var kind: String = str(pair[1])
		var state: Dictionary = {"done": false, "res": {}, "cb_tid": -1}
		var cb: Callable = func(res: Dictionary) -> void:
			state["res"] = res
			state["cb_tid"] = OS.get_thread_caller_id()
			state["done"] = true
		var tid: int = int(ds.call(&"import_screenplay_async", p, cb))
		await _await_flag(state, 15.0)
		var res: Dictionary = state["res"]
		_check(
			tid >= 0 and bool(state["done"]) and int(state["cb_tid"]) == main_tid
			and bool(res.get("ok", false)) and _count_import_beats(res) >= 2,
			"DataStore.import_screenplay_async parses .%s on worker and delivers on main thread" % kind
		)

	# 2. ScreenplayTab async import UI flow (.fdx and .fountain)
	var tab: Node = tab_scene.instantiate()
	root.add_child(tab)
	tab.set(&"_project", proj)
	var imp_btn: Button = tab.get_node_or_null(^"RootVBox/TopBar/TopRow/ImportScriptBtn") as Button
	var imp_dlg: AcceptDialog = tab.get_node_or_null(^"ImportModeDialog") as AcceptDialog
	var status_lbl: Label = tab.find_child("StatusLabel", true, false) as Label
	for pair: Array in [[fdx_path, "fdx"], [ftn_path, "fountain"]]:
		var p: String = str(pair[0])
		var kind: String = str(pair[1])
		tab.call(&"_on_import_file_selected", p)
		_check(
			bool(tab.get(&"_import_busy")) and imp_btn != null and imp_btn.disabled,
			"ScreenplayTab disables ImportScriptBtn while async .%s import runs" % kind
		)
		var dl: int = Time.get_ticks_msec() + 15000
		while bool(tab.get(&"_import_busy")) and Time.get_ticks_msec() < dl:
			await process_frame
		var pending: Dictionary = tab.get(&"_pending_import_data")
		var beat_cnt: int = _count_import_beats(pending)
		_check(
			not bool(tab.get(&"_import_busy")) and imp_btn != null and not imp_btn.disabled
			and beat_cnt >= 2 and imp_dlg != null and imp_dlg.dialog_text.contains(str(beat_cnt)),
			"ScreenplayTab async .%s import opens _import_mode_dialog with %d beats" % [kind, beat_cnt]
		)

	# 3. Localized error handling for empty .fdx
	var prev_lang: String = str(ds.get(&"language"))
	ds.set(&"language", "en")
	tab.call(&"_on_import_file_selected", bad_fdx_path)
	var err_dl: int = Time.get_ticks_msec() + 15000
	while bool(tab.get(&"_import_busy")) and Time.get_ticks_msec() < err_dl:
		await process_frame
	_check(
		not bool(tab.get(&"_import_busy")) and imp_btn != null and not imp_btn.disabled
		and status_lbl != null and status_lbl.text.contains("Empty FDX"),
		"ScreenplayTab async import displays localized parse error for empty .fdx"
	)
	ds.set(&"language", prev_lang)
	_check(
		int(ds.call(&"get_active_screenplay_import_task_count")) == 0,
		"All screenplay import worker tasks reaped cleanly"
	)
	for p: String in [fdx_path, ftn_path, bad_fdx_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	root.remove_child(tab)
	tab.free()


func _test_path_traversal_and_edge_cases(ds: Node, proj: Dictionary) -> void:
	var md_dir: String = ProjectSettings.globalize_path(
		str(ds.get(&"md_export_dir")).strip_edges()
	).simplify_path().trim_suffix("/")
	var probe_abs: String = "/tmp/__async_probe_escape.txt"
	if FileAccess.file_exists(probe_abs):
		DirAccess.remove_absolute(probe_abs)
	var cfg_before: String = FileAccess.get_file_as_string("user://settings.cfg")

	# Contained mode traversal attempts
	for bad_stem: String in ["../../outside_async", probe_abs, "user://settings.cfg"]:
		var state: Dictionary = {"done": false, "res": {}}
		var cb: Callable = func(res: Dictionary) -> void:
			state["res"] = res
			state["done"] = true
		ds.call(
			&"export_screenplay_text_async",
			proj, "md", "md", false, "", "en", bad_stem, cb, false
		)
		await _await_flag(state, 15.0)
		var res: Dictionary = state["res"]
		var saved: String = str(res.get("path", ""))
		var glob: String = ProjectSettings.globalize_path(saved).simplify_path()
		_check(
			bool(res.get("ok", false)) and not saved.is_empty()
			and glob.get_base_dir().trim_suffix("/") == md_dir
			and not glob.get_file().contains(".."),
			"export_screenplay_text_async confines '%s' inside md_export_dir" % bad_stem
		)
		if not saved.is_empty() and FileAccess.file_exists(saved):
			DirAccess.remove_absolute(glob)
	_check(
		not FileAccess.file_exists(probe_abs)
		and FileAccess.get_file_as_string("user://settings.cfg") == cfg_before,
		"Contained async export never touches external /tmp probe or user://settings.cfg"
	)

	# Explicit mode invalid path rejection
	for bad_explicit: String in ["res://evil_async.md", "/tmp/../etc/evil_async.md"]:
		var st_bad: Dictionary = {"done": false, "res": {}}
		var cb_bad: Callable = func(res: Dictionary) -> void:
			st_bad["res"] = res
			st_bad["done"] = true
		ds.call(
			&"export_screenplay_text_async",
			proj, "md", "md", false, "", "en", bad_explicit, cb_bad, true
		)
		await _await_flag(st_bad, 15.0)
		var r_bad: Dictionary = st_bad["res"]
		_check(
			not bool(r_bad.get("ok", true)) and str(r_bad.get("path", "")).is_empty(),
			"Explicit async export rejects invalid path '%s'" % bad_explicit
		)

	# Empty project rejection
	var st_empty: Dictionary = {"done": false, "res": {}}
	var cb_empty: Callable = func(res: Dictionary) -> void:
		st_empty["res"] = res
		st_empty["done"] = true
	var empty_tid: int = int(ds.call(
		&"export_screenplay_text_async",
		{}, "fountain", "fountain", false, "", "en", "__empty_async", cb_empty, false
	))
	await _await_flag(st_empty, 5.0)
	_check(
		empty_tid == -1 and bool(st_empty["done"])
		and not bool((st_empty["res"] as Dictionary).get("ok", true))
		and int(ds.call(&"get_active_screenplay_export_task_count")) == 0,
		"export_screenplay_text_async handles empty project cleanly without leaking tasks"
	)


func _test_freed_tab_safety(
	ds: Node,
	fdx_cls: GDScript,
	tab_scene: PackedScene
) -> void:
	var big_proj: Dictionary = _make_large_project(120)
	var exp_target: String = "/tmp/__test_freed_tab_export.fdx"
	if FileAccess.file_exists(exp_target):
		DirAccess.remove_absolute(exp_target)
	var tab1: Node = tab_scene.instantiate()
	root.add_child(tab1)
	tab1.set(&"_project", big_proj)
	tab1.call(&"_export_script", "fdx", false)
	tab1.call(&"_on_export_file_selected", exp_target)
	tab1.queue_free()
	var dl1: int = Time.get_ticks_msec() + 15000
	while int(ds.call(&"get_active_screenplay_export_task_count")) > 0 and (
		Time.get_ticks_msec() < dl1
	):
		await process_frame
	await process_frame
	await process_frame
	_check(
		not is_instance_valid(tab1) and FileAccess.file_exists(exp_target)
		and int(ds.call(&"get_active_screenplay_export_task_count")) == 0,
		"Freeing ScreenplayTab mid-export finishes write safely with 0 active tasks"
	)

	var tab2: Node = tab_scene.instantiate()
	root.add_child(tab2)
	tab2.set(&"_project", big_proj)
	tab2.call(&"_on_import_file_selected", exp_target)
	tab2.queue_free()
	var dl2: int = Time.get_ticks_msec() + 15000
	while int(ds.call(&"get_active_screenplay_import_task_count")) > 0 and (
		Time.get_ticks_msec() < dl2
	):
		await process_frame
	await process_frame
	await process_frame
	_check(
		not is_instance_valid(tab2)
		and int(ds.call(&"get_active_screenplay_import_task_count")) == 0,
		"Freeing ScreenplayTab mid-import completes safely with 0 active tasks"
	)
	if FileAccess.file_exists(exp_target):
		DirAccess.remove_absolute(exp_target)
	# Suppress unused parameter warning
	_check(fdx_cls != null, "FdxCodec valid during freed-tab safety test")


func _test_benchmark_and_regression(
	ds: Node,
	model_cls: GDScript,
	fdx_cls: GDScript,
	nar_cls: GDScript,
	tab_scene: PackedScene
) -> void:
	var large_proj: Dictionary = _make_large_project(260)
	var tab: Node = tab_scene.instantiate()
	root.add_child(tab)
	tab.set(&"_project", large_proj)

	# 1. Dialog open time (was synchronous serialization before!)
	var t_dlg0: int = Time.get_ticks_usec()
	tab.call(&"_export_script", "fdx", false)
	var dlg_open_ms: float = float(Time.get_ticks_usec() - t_dlg0) / 1000.0
	tab.call(&"_on_export_dialog_canceled")
	_check(
		dlg_open_ms < 25.0,
		"Opening FDX export dialog on 260-beat project takes %.2f ms (< 25 ms, zero serialization)"
		% dlg_open_ms
	)

	# 2. Before vs after benchmark: FDX export
	var sync_fdx_path: String = "/tmp/__bench_sync.fdx"
	var async_fdx_path: String = "/tmp/__bench_async.fdx"
	var t_sf0: int = Time.get_ticks_usec()
	var sync_fdx_txt: String = str(fdx_cls.call(&"export_project_fdx", large_proj, "", "en"))
	_write_text(sync_fdx_path, sync_fdx_txt)
	var sync_fdx_ms: float = float(Time.get_ticks_usec() - t_sf0) / 1000.0

	var st_fdx: Dictionary = {"done": false, "res": {}}
	var cb_fdx: Callable = func(res: Dictionary) -> void:
		st_fdx["res"] = res
		st_fdx["done"] = true
	var t_af0: int = Time.get_ticks_usec()
	ds.call(
		&"export_screenplay_text_async",
		large_proj, "fdx", "fdx", false, "", "en", async_fdx_path, cb_fdx, true
	)
	var async_fdx_dispatch_ms: float = float(Time.get_ticks_usec() - t_af0) / 1000.0
	await _await_flag(st_fdx, 20.0)
	var async_fdx_total_ms: float = float(Time.get_ticks_usec() - t_af0) / 1000.0

	# 3. Before vs after benchmark: HTML export
	var sync_html_path: String = "/tmp/__bench_sync.html"
	var async_html_path: String = "/tmp/__bench_async.html"
	var t_sh0: int = Time.get_ticks_usec()
	var sync_html_txt: String = str(
		model_cls.call(&"export_project_printable_html", large_proj, "", "en")
	)
	_write_text(sync_html_path, sync_html_txt)
	var sync_html_ms: float = float(Time.get_ticks_usec() - t_sh0) / 1000.0

	var st_html: Dictionary = {"done": false, "res": {}}
	var cb_html: Callable = func(res: Dictionary) -> void:
		st_html["res"] = res
		st_html["done"] = true
	var t_ah0: int = Time.get_ticks_usec()
	ds.call(
		&"export_screenplay_text_async",
		large_proj, "html", "html", false, "", "en", async_html_path, cb_html, true
	)
	var async_html_dispatch_ms: float = float(Time.get_ticks_usec() - t_ah0) / 1000.0
	await _await_flag(st_html, 20.0)

	# 4. Before vs after benchmark: Ink engine export
	var sync_ink_path: String = "/tmp/__bench_sync.ink"
	var async_ink_path: String = "/tmp/__bench_async.ink"
	var t_si0: int = Time.get_ticks_usec()
	var sync_ink_txt: String = str(nar_cls.call(&"export_project", "ink", large_proj, "", "en"))
	_write_text(sync_ink_path, sync_ink_txt)
	var sync_ink_ms: float = float(Time.get_ticks_usec() - t_si0) / 1000.0

	var st_ink: Dictionary = {"done": false, "res": {}}
	var cb_ink: Callable = func(res: Dictionary) -> void:
		st_ink["res"] = res
		st_ink["done"] = true
	var t_ai0: int = Time.get_ticks_usec()
	ds.call(
		&"export_screenplay_text_async",
		large_proj, "ink", "ink", true, "", "en", async_ink_path, cb_ink, true
	)
	var async_ink_dispatch_ms: float = float(Time.get_ticks_usec() - t_ai0) / 1000.0
	await _await_flag(st_ink, 20.0)

	# 5. Before vs after benchmark: FDX & Fountain import
	var sync_ftn_path: String = "/tmp/__bench_sync.fountain"
	_write_text(
		sync_ftn_path,
		str(model_cls.call(&"export_project_fountain", large_proj, "", "en"))
	)
	var t_imp_sf0: int = Time.get_ticks_usec()
	var _sync_imp_fdx: Dictionary = fdx_cls.call(
		&"parse_fdx", FileAccess.get_file_as_string(sync_fdx_path), "Bench"
	)
	var sync_imp_fdx_ms: float = float(Time.get_ticks_usec() - t_imp_sf0) / 1000.0

	var st_imp_fdx: Dictionary = {"done": false, "res": {}}
	var cb_imp_fdx: Callable = func(res: Dictionary) -> void:
		st_imp_fdx["res"] = res
		st_imp_fdx["done"] = true
	var t_imp_af0: int = Time.get_ticks_usec()
	ds.call(&"import_screenplay_async", sync_fdx_path, cb_imp_fdx)
	var async_imp_fdx_dispatch_ms: float = float(Time.get_ticks_usec() - t_imp_af0) / 1000.0
	await _await_flag(st_imp_fdx, 20.0)

	var t_imp_sft0: int = Time.get_ticks_usec()
	var _sync_imp_ftn: Dictionary = model_cls.call(
		&"parse_fountain_import", FileAccess.get_file_as_string(sync_ftn_path), "Bench"
	)
	var sync_imp_ftn_ms: float = float(Time.get_ticks_usec() - t_imp_sft0) / 1000.0

	var st_imp_ftn: Dictionary = {"done": false, "res": {}}
	var cb_imp_ftn: Callable = func(res: Dictionary) -> void:
		st_imp_ftn["res"] = res
		st_imp_ftn["done"] = true
	var t_imp_aft0: int = Time.get_ticks_usec()
	ds.call(&"import_screenplay_async", sync_ftn_path, cb_imp_ftn)
	var async_imp_ftn_dispatch_ms: float = float(Time.get_ticks_usec() - t_imp_aft0) / 1000.0
	await _await_flag(st_imp_ftn, 20.0)

	print("BENCHMARK (260 beats):")
	print("  FDX export  : sync=%.2f ms | async_dispatch=%.2f ms (total=%.2f ms)" % [
		sync_fdx_ms, async_fdx_dispatch_ms, async_fdx_total_ms
	])
	print("  HTML export : sync=%.2f ms | async_dispatch=%.2f ms" % [
		sync_html_ms, async_html_dispatch_ms
	])
	print("  Ink export  : sync=%.2f ms | async_dispatch=%.2f ms" % [
		sync_ink_ms, async_ink_dispatch_ms
	])
	print("  FDX import  : sync=%.2f ms | async_dispatch=%.2f ms" % [
		sync_imp_fdx_ms, async_imp_fdx_dispatch_ms
	])
	print("  Ftn import  : sync=%.2f ms | async_dispatch=%.2f ms" % [
		sync_imp_ftn_ms, async_imp_ftn_dispatch_ms
	])

	_check(
		async_fdx_dispatch_ms < sync_fdx_ms and async_fdx_dispatch_ms < 50.0,
		"FDX async dispatch (%.2f ms) is off main thread vs sync (%.2f ms)"
		% [async_fdx_dispatch_ms, sync_fdx_ms]
	)
	_check(
		async_html_dispatch_ms < sync_html_ms and async_html_dispatch_ms < 50.0,
		"HTML async dispatch (%.2f ms) is off main thread vs sync (%.2f ms)"
		% [async_html_dispatch_ms, sync_html_ms]
	)
	_check(
		async_ink_dispatch_ms < sync_ink_ms and async_ink_dispatch_ms < 50.0,
		"Ink async dispatch (%.2f ms) is off main thread vs sync (%.2f ms)"
		% [async_ink_dispatch_ms, sync_ink_ms]
	)
	_check(
		async_imp_fdx_dispatch_ms < sync_imp_fdx_ms and async_imp_fdx_dispatch_ms < 25.0,
		"FDX async import dispatch (%.2f ms) is off main thread vs sync (%.2f ms)"
		% [async_imp_fdx_dispatch_ms, sync_imp_fdx_ms]
	)
	_check(
		async_imp_ftn_dispatch_ms < sync_imp_ftn_ms and async_imp_ftn_dispatch_ms < 25.0,
		"Fountain async import dispatch (%.2f ms) is off main thread vs sync (%.2f ms)"
		% [async_imp_ftn_dispatch_ms, sync_imp_ftn_ms]
	)

	for p: String in [
		sync_fdx_path, async_fdx_path, sync_html_path, async_html_path,
		sync_ink_path, async_ink_path, sync_ftn_path
	]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	root.remove_child(tab)
	tab.free()


func _write_text(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _count_import_beats(parsed: Dictionary) -> int:
	var total: int = 0
	var chs_var: Variant = parsed.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				var bs_var: Variant = (ch_var as Dictionary).get("beats")
				if bs_var is Array:
					total += (bs_var as Array).size()
	return total


func _make_two_chapter_project() -> Dictionary:
	return {
		"id": "async_io_test_proj",
		"title": "Cold Signal Async",
		"schema_version": 2,
		"chapters": [
			{
				"id": "ch_1",
				"chapter_num": 1,
				"title": "Chapter One",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_1",
							"seq_code": "0100",
							"custom_title": "Dock Arrival",
							"beat_ids": [1, 2],
							"synopsis": "Elena reaches the coastal relay.",
							"notes": ""
						}
					}
				}
			},
			{
				"id": "ch_2",
				"chapter_num": 2,
				"title": "Chapter Two",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_2",
							"seq_code": "0200",
							"custom_title": "Signal Breach",
							"beat_ids": [5],
							"synopsis": "The tower receiver locks on.",
							"notes": ""
						}
					}
				}
			}
		],
		"script": {
			"title_page": {
				"title": "Cold Signal Async",
				"credit": "Written by",
				"author": "A. Writer",
				"draft_date": "December 2026"
			},
			"beat_scripts": {
				"ch_1::b_1": "\n".join([
					"INT. DOCK - NIGHT",
					"",
					"Rain hammers the pier.",
					"",
					"ELENA",
					"(whispering)",
					"The signal is live."
				]),
				"ch_2::b_2": "\n".join([
					"INT. TOWER - NIGHT",
					"",
					"Static clears on the console. Привет мир.",
					"",
					"ALEX",
					"We have the coordinates."
				])
			}
		}
	}


func _make_large_project(beat_count: int) -> Dictionary:
	var chapters: Array = []
	var beat_scripts: Dictionary = {}
	var per_ch: int = maxi(1, beat_count / 5)
	for c: int in range(5):
		var ch_id: String = "ch_%d" % (c + 1)
		var cells: Dictionary = {}
		for i: int in range(per_ch):
			var idx: int = c * per_ch + i
			var buid: String = "b_%d" % (idx + 1)
			var coord: String = "a%d_r%d_c%d" % [i / 20, (i / 4) % 5, i % 4]
			cells[coord] = {
				"beat_uid": buid,
				"seq_code": "%04d" % ((idx + 1) * 10),
				"custom_title": "Scene Beat %d" % (idx + 1),
				"beat_ids": [(idx % 55) + 1],
				"synopsis": "Synopsis for beat %d describing pacing and action." % (idx + 1),
				"notes": ""
			}
			beat_scripts["%s::%s" % [ch_id, buid]] = "\n".join([
				"INT. SECTOR %d CORRIDOR - NIGHT" % (idx + 1),
				"",
				"Alarms pulse along the steel bulkhead as dust drifts through the beam.",
				"",
				"ELENA",
				"(urgent)",
				"Sector %d is sealed. Reroute power through the auxiliary conduit now." % (idx + 1),
				"",
				"ALEX",
				"Working on it! Hold the bulkhead door for thirty seconds.",
				"",
				"CUT TO:"
			])
		chapters.append({
			"id": ch_id,
			"chapter_num": c + 1,
			"title": "Chapter %d" % (c + 1),
			"matrix": {"cells": cells}
		})
	return {
		"id": "bench_large_proj",
		"title": "Large Benchmark Screenplay",
		"schema_version": 2,
		"chapters": chapters,
		"script": {
			"title_page": {
				"title": "Large Benchmark Screenplay",
				"credit": "Written by",
				"author": "Benchmark Suite",
				"draft_date": "December 2026"
			},
			"beat_scripts": beat_scripts
		}
	}
