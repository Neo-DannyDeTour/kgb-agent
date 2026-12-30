## Automated regression test and benchmark suite for async script import preview & project reuse.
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


func _await_preview_idle(tab: Node, timeout_sec: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while bool(tab.get(&"_script_preview_busy")) and Time.get_ticks_msec() < deadline:
		await process_frame


func _await_bundle_idle(tab: Node, timeout_sec: float) -> void:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while bool(tab.get(&"_bundle_op_busy")) and Time.get_ticks_msec() < deadline:
		await process_frame


func _build_fixture_fountain(chapters: int, beats_per_chapter: int) -> String:
	var lines: Array[String] = [
		"Title: Benchmark Noir Chronicles",
		"Credit: Written by",
		"Author: KGB Benchmark",
		"Draft date: 2026-12-30",
		""
	]
	var chars: Array[String] = [
		"DETECTIVE VANCE", "MARA KLINE", "INSPECTOR HALE", "DR. ORLOV"
	]
	var locs: Array[String] = [
		"HARBOR WAREHOUSE", "RAINY ALLEY", "SIGNAL TOWER", "ARCHIVE VAULT", "METRO PLATFORM"
	]
	for ch: int in range(1, chapters + 1):
		lines.append("# Chapter %d - Sector %d" % [ch, ch])
		lines.append("")
		for b: int in range(1, beats_per_chapter + 1):
			var loc: String = locs[(ch + b) % locs.size()]
			var c1: String = chars[(ch + b) % chars.size()]
			var c2: String = chars[(ch + b + 1) % chars.size()]
			lines.append("INT. %s %d - NIGHT" % [loc, b])
			lines.append("")
			lines.append("Sodium lamps flicker over wet concrete as footsteps echo down the hall.")
			lines.append("")
			lines.append(c1)
			lines.append("(lowering voice)")
			lines.append("The ledger from sector %d beat %d proves the relay was cut." % [ch, b])
			lines.append("")
			lines.append(c2)
			lines.append("Then we move before dawn and cut the main power line at the dock.")
			lines.append("")
	return "\n".join(lines) + "\n"


func _build_sample_fdx(title_str: String) -> String:
	return (
		"<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
		+ "<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"5\">\n"
		+ "  <TitlePage><Content>\n"
		+ "    <Paragraph Type=\"Title\"><Text>%s</Text></Paragraph>\n" % title_str
		+ "  </Content></TitlePage>\n"
		+ "  <Content>\n"
		+ "    <Paragraph Type=\"Scene Heading\">"
		+ "<Text>INT. SIGNAL TOWER - NIGHT</Text></Paragraph>\n"
		+ "    <Paragraph Type=\"Action\"><Text>Rain lashes the glass.</Text></Paragraph>\n"
		+ "    <Paragraph Type=\"Character\"><Text>MARA</Text></Paragraph>\n"
		+ "    <Paragraph Type=\"Dialogue\"><Text>We have five minutes.</Text></Paragraph>\n"
		+ "  </Content>\n"
		+ "</FinalDraft>\n"
	)


func _build_sample_md(title_str: String) -> String:
	return (
		"# %s\n\n" % title_str
		+ "## Chapter 1 - Harbor\n\n"
		+ "### Beat 1\n\n"
		+ "INT. DOCK - NIGHT\n\n"
		+ "VANCE\nWe hold the pier.\n"
	)


func _write_temp(path: String, content: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(content)
		f.close()


func _remove_temp(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null(^"DataStore")
	var events: Node = root.get_node_or_null(^"Events")
	var importer_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/script_importer.gd"
	) as GDScript
	var pge_cls: GDScript = ResourceLoader.load(
		"res://scripts/data/post_gen_extractor.gd"
	) as GDScript
	var tab_scene: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/projects_tab.tscn"
	) as PackedScene
	var loaded: bool = (
		ds != null and events != null and importer_cls != null
		and pge_cls != null and tab_scene != null
	)
	_check(loaded, "Load DataStore, Events, ScriptImporter, PostGenExtractor, and ProjectsTab")
	if loaded:
		var prev_active: String = str(ds.get(&"active_project_id"))
		_test_parse_file_include_proposals_flag(importer_cls, pge_cls)
		await _test_async_preview_and_single_parse_confirm(
			ds, events, importer_cls, pge_cls, tab_scene
		)
		await _test_cancel_stale_and_error_cases(ds, pge_cls, tab_scene)
		await _test_freed_tab_safety(ds, tab_scene)
		await _test_multi_chapter_benchmark(ds, pge_cls, tab_scene)
		ds.call(&"set_active_project", prev_active)
	print("SCRIPT IMPORT PREVIEW ASYNC TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_parse_file_include_proposals_flag(
	importer_cls: GDScript, pge_cls: GDScript
) -> void:
	var ftn_path: String = "/tmp/__test_si_flag.fountain"
	_write_temp(ftn_path, _build_fixture_fountain(2, 2))
	pge_cls.set(&"_extract_from_imported_project_calls", 0)
	var no_prop: Dictionary = importer_cls.call(&"parse_file", ftn_path, false)
	var calls_after_false: int = int(pge_cls.get(&"_extract_from_imported_project_calls"))
	var with_prop: Dictionary = importer_cls.call(&"parse_file", ftn_path)
	var calls_after_default: int = int(pge_cls.get(&"_extract_from_imported_project_calls"))
	var prop_false_v: Variant = no_prop.get("extraction_proposals")
	var prop_true_v: Variant = with_prop.get("extraction_proposals")
	_check(
		bool(no_prop.get("ok", false))
		and calls_after_false == 0
		and prop_false_v is Dictionary and (prop_false_v as Dictionary).is_empty(),
		"ScriptImporter.parse_file(path, false) skips extraction and returns empty proposals"
	)
	_check(
		bool(with_prop.get("ok", false))
		and calls_after_default == 1
		and prop_true_v is Dictionary
		and bool(pge_cls.call(&"has_proposals", prop_true_v as Dictionary)),
		"ScriptImporter.parse_file default still extracts proposals once"
	)
	_remove_temp(ftn_path)


func _test_async_preview_and_single_parse_confirm(
	ds: Node,
	events: Node,
	importer_cls: GDScript,
	pge_cls: GDScript,
	tab_scene: PackedScene
) -> void:
	var main_tid: int = OS.get_main_thread_id()
	var ftn_path: String = "/tmp/__test_async_prev.fountain"
	var fdx_path: String = "/tmp/__test_async_prev.fdx"
	var md_path: String = "/tmp/__test_async_prev.md"
	_write_temp(ftn_path, _build_fixture_fountain(2, 3))
	_write_temp(fdx_path, _build_sample_fdx("FDX Async Preview"))
	_write_temp(md_path, _build_sample_md("MD Async Preview"))

	var expected_full: Dictionary = importer_cls.call(&"parse_file", ftn_path, true)
	var expected_proj: Dictionary = expected_full.get("project", {}) as Dictionary
	var expected_props: Dictionary = expected_full.get("extraction_proposals", {}) as Dictionary

	# 1. Direct DataStore.preview_script_import_async main-thread delivery & zero extraction.
	pge_cls.set(&"_extract_from_imported_project_calls", 0)
	var direct_state: Dictionary = {"done": false, "res": {}, "cb_tid": -1}
	var on_direct: Callable = func(res: Dictionary) -> void:
		direct_state["res"] = res
		direct_state["cb_tid"] = OS.get_thread_caller_id()
		direct_state["done"] = true
	var tid: int = int(ds.call(&"preview_script_import_async", ftn_path, on_direct))
	await _await_flag(direct_state, 15.0)
	var direct_res: Dictionary = direct_state["res"] as Dictionary
	_check(
		tid >= 0 and bool(direct_state["done"]) and int(direct_state["cb_tid"]) == main_tid
		and bool(direct_res.get("ok", false))
		and int(pge_cls.get(&"_extract_from_imported_project_calls")) == 0
		and (direct_res.get("extraction_proposals", {}) as Dictionary).is_empty(),
		"DataStore.preview_script_import_async parses off-thread without extraction"
	)

	# 2. ProjectsTab non-blocking dispatch for .fountain, .fdx, .md with 0 extraction calls.
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	await process_frame
	var prev_dlg: ConfirmationDialog = tab.get(&"_import_preview_dialog") as ConfirmationDialog
	var prev_txt: RichTextLabel = tab.get(&"_import_preview_text") as RichTextLabel

	for spec: Array in [
		[fdx_path, "FDX Async Preview", "fdx"],
		[md_path, "MD Async Preview", "md"],
		[ftn_path, "Benchmark Noir Chronicles", "fountain"]
	]:
		var spath: String = str(spec[0])
		var stitle: String = str(spec[1])
		var sfmt: String = str(spec[2])
		pge_cls.set(&"_extract_from_imported_project_calls", 0)
		tab.call(&"_on_import_file_selected", spath)
		var dispatched_async: bool = (
			bool(tab.get(&"_script_preview_busy")) and not prev_dlg.visible
		)
		await _await_preview_idle(tab, 15.0)
		var calls_after_prev: int = int(pge_cls.get(&"_extract_from_imported_project_calls"))
		var cached_proj: Dictionary = tab.get(&"_pending_preview_project") as Dictionary
		_check(
			dispatched_async and not bool(tab.get(&"_script_preview_busy"))
			and prev_dlg.visible and prev_txt.text.contains(stitle)
			and prev_txt.text.contains(sfmt)
			and not cached_proj.is_empty() and calls_after_prev == 0,
			"ProjectsTab async preview (.%s) is non-blocking, caches project, 0 extractions" % sfmt
		)
		if sfmt != "fountain":
			prev_dlg.hide()

	# 3. Single-parse confirm parity: delete source file before confirm to prove no re-read!
	_remove_temp(ftn_path)
	var created_ids: Array[String] = []
	var on_created: Callable = func(pid: String) -> void:
		created_ids.append(pid)
	events.connect(&"project_created", on_created)

	pge_cls.set(&"_extract_from_imported_project_calls", 0)
	prev_dlg.hide()
	tab.call(&"_on_import_confirmed")
	var cache_cleared_on_confirm: bool = (
		(tab.get(&"_pending_preview_project") as Dictionary).is_empty()
		and str(tab.get(&"_pending_import_path")).is_empty()
	)
	await _await_bundle_idle(tab, 15.0)
	events.disconnect(&"project_created", on_created)

	var confirm_calls: int = int(pge_cls.get(&"_extract_from_imported_project_calls"))
	var imported_id: String = created_ids[0] if not created_ids.is_empty() else ""
	var saved_proj: Dictionary = (
		ds.call(&"load_project", imported_id) as Dictionary
		if not imported_id.is_empty() else {}
	)
	var actual_props: Dictionary = tab.get(&"_pending_import_proposals") as Dictionary
	var expected_chs: Array = expected_proj.get("chapters", []) as Array
	var saved_chs: Array = saved_proj.get("chapters", []) as Array
	var expected_new_chars: Array = expected_props.get("new_characters", []) as Array
	var actual_new_chars: Array = actual_props.get("new_characters", []) as Array
	var expected_new_locs: Array = expected_props.get("new_locations", []) as Array
	var actual_new_locs: Array = actual_props.get("new_locations", []) as Array
	_check(
		cache_cleared_on_confirm and confirm_calls == 1 and created_ids.size() == 1
		and str(saved_proj.get("title", "")) == str(expected_proj.get("title", ""))
		and saved_chs.size() == expected_chs.size()
		and actual_new_chars.size() == expected_new_chars.size()
		and actual_new_locs.size() == expected_new_locs.size(),
		"Confirm reuses cached project without re-reading disk, extracts once, matches parity"
	)

	var rev_dlg: Window = tab.get(&"_review_dialog") as Window
	if rev_dlg != null and rev_dlg.visible:
		rev_dlg.hide()
	if not imported_id.is_empty():
		ds.call(&"delete_project", imported_id)
	_remove_temp(fdx_path)
	_remove_temp(md_path)
	root.remove_child(tab)
	tab.queue_free()
	await process_frame


func _test_cancel_stale_and_error_cases(
	ds: Node, pge_cls: GDScript, tab_scene: PackedScene
) -> void:
	var path_a: String = "/tmp/__test_stale_a.fountain"
	var path_b: String = "/tmp/__test_stale_b.fountain"
	var bad_fdx: String = "/tmp/__test_empty_err.fdx"
	_write_temp(path_a, _build_fixture_fountain(4, 6))
	_write_temp(path_b, "Title: Second Selection Wins\n\n# Chapter 1\n\nINT. ROOM - DAY\n\nHi.\n")
	_write_temp(bad_fdx, "")

	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	await process_frame
	var prev_dlg: ConfirmationDialog = tab.get(&"_import_preview_dialog") as ConfirmationDialog
	var prev_txt: RichTextLabel = tab.get(&"_import_preview_text") as RichTextLabel

	tab.call(&"_on_import_file_selected", path_a)
	tab.call(&"_on_import_file_selected", path_b)
	await _await_preview_idle(tab, 15.0)
	ds.call(&"wait_for_script_preview_tasks")
	await process_frame
	_check(
		prev_dlg.visible
		and str(tab.get(&"_pending_import_path")) == path_b
		and prev_txt.text.contains("Second Selection Wins")
		and not prev_txt.text.contains("Benchmark Noir"),
		"Stale preview callback from earlier file selection is ignored"
	)

	pge_cls.set(&"_extract_from_imported_project_calls", 0)
	prev_dlg.hide()
	prev_dlg.canceled.emit()
	_check(
		str(tab.get(&"_pending_import_path")).is_empty()
		and (tab.get(&"_pending_preview_project") as Dictionary).is_empty()
		and int(pge_cls.get(&"_extract_from_imported_project_calls")) == 0,
		"Cancel clears _pending_import_path and _pending_preview_project with 0 extractions"
	)

	var err_state: Dictionary = {"done": false, "res": {}}
	var on_err: Callable = func(res: Dictionary) -> void:
		err_state["res"] = res
		err_state["done"] = true
	ds.call(&"preview_script_import_async", bad_fdx, on_err)
	await _await_flag(err_state, 15.0)
	var err_res: Dictionary = err_state["res"] as Dictionary
	_check(
		bool(err_state["done"]) and not bool(err_res.get("ok", true))
		and not str(err_res.get("error_code", "")).is_empty(),
		"preview_script_import_async propagates FdxCodec error_code on empty FDX"
	)

	tab.call(&"_on_import_file_selected", bad_fdx)
	await _await_preview_idle(tab, 15.0)
	_check(
		not prev_dlg.visible
		and str(tab.get(&"_pending_import_path")).is_empty()
		and (tab.get(&"_pending_preview_project") as Dictionary).is_empty(),
		"ProjectsTab keeps preview closed and clears pending state on parse error"
	)

	for p: String in [path_a, path_b, bad_fdx]:
		_remove_temp(p)
	root.remove_child(tab)
	tab.queue_free()
	await process_frame


func _test_freed_tab_safety(ds: Node, tab_scene: PackedScene) -> void:
	var ftn_path: String = "/tmp/__test_freed_tab.fountain"
	_write_temp(ftn_path, _build_fixture_fountain(4, 6))
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	await process_frame
	tab.call(&"_on_import_file_selected", ftn_path)
	root.remove_child(tab)
	tab.free()
	ds.call(&"wait_for_script_preview_tasks")
	await process_frame
	await process_frame
	_check(
		int(ds.call(&"get_active_script_preview_task_count")) == 0,
		"Freeing ProjectsTab while preview worker is in flight completes safely with 0 active tasks"
	)
	_remove_temp(ftn_path)


func _test_multi_chapter_benchmark(
	ds: Node, pge_cls: GDScript, tab_scene: PackedScene
) -> void:
	var ftn_path: String = "/tmp/__test_bench_multi_chapter.fountain"
	_write_temp(ftn_path, _build_fixture_fountain(8, 12))
	var tab: Control = tab_scene.instantiate() as Control
	root.add_child(tab)
	await process_frame
	var prev_dlg: ConfirmationDialog = tab.get(&"_import_preview_dialog") as ConfirmationDialog

	pge_cls.set(&"_extract_from_imported_project_calls", 0)
	var t0: int = Time.get_ticks_usec()
	tab.call(&"_on_import_file_selected", ftn_path)
	var t_dispatch_end: int = Time.get_ticks_usec()
	var main_stall_ms: float = float(t_dispatch_end - t0) / 1000.0

	await _await_preview_idle(tab, 15.0)
	var t_preview_ready: int = Time.get_ticks_usec()
	var preview_ready_ms: float = float(t_preview_ready - t0) / 1000.0
	var calls_after_preview: int = int(pge_cls.get(&"_extract_from_imported_project_calls"))

	prev_dlg.hide()
	tab.call(&"_on_import_confirmed")
	await _await_bundle_idle(tab, 15.0)
	var t_import_done: int = Time.get_ticks_usec()
	var total_ms: float = float(t_import_done - t0) / 1000.0
	var calls_total: int = int(pge_cls.get(&"_extract_from_imported_project_calls"))

	var bench_fmt: String = (
		"BENCH_AFTER main_thread_stall_ms=%.2f preview_ready_ms=%.2f "
		+ "total_import_ms=%.2f preview_extract_calls=%d total_extract_calls=%d"
	)
	print(bench_fmt % [main_stall_ms, preview_ready_ms, total_ms, calls_after_preview, calls_total])
	_check(
		main_stall_ms < 15.0 and calls_after_preview == 0 and calls_total == 1,
		"Multi-chapter benchmark: main-thread stall %.2fms (<15ms), 0 preview / 1 total extraction"
		% main_stall_ms
	)

	var rev_dlg: Window = tab.get(&"_review_dialog") as Window
	if rev_dlg != null and rev_dlg.visible:
		rev_dlg.hide()
	var created_id: String = str(ds.get(&"active_project_id"))
	if not created_id.is_empty():
		ds.call(&"delete_project", created_id)
	_remove_temp(ftn_path)
	root.remove_child(tab)
	tab.queue_free()
	await process_frame
