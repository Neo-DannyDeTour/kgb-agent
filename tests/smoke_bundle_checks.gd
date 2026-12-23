extends RefCounted
## Smoke checks for PR #22 .kgb.zip bundles, script import, and JSON/CSV.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ProjectBundleCls = preload("res://scripts/data/project_bundle.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")


static func _test_bundles_import_and_structured_exports(
	data_store: Node,
	check_fn: Callable
) -> void:
	check_fn.call(
		ProjectBundleCls.is_safe_archive_path("manifest.json")
		and ProjectBundleCls.is_safe_archive_path("media/ref_01.png")
		and not ProjectBundleCls.is_safe_archive_path("../evil.txt")
		and not ProjectBundleCls.is_safe_archive_path("/etc/passwd")
		and not ProjectBundleCls.is_safe_archive_path("media/../../x.png")
		and not ProjectBundleCls.is_safe_archive_path("C:/evil.png"),
		"ProjectBundle.is_safe_archive_path blocks traversal and absolute paths"
	)

	var prev_active: String = str(data_store.get(&"active_project_id"))
	var created_v: Variant = data_store.call(
		&"create_project", "Bundle Test", 3, 3, 4, "Test bundle premise", "Chapter 1 - Docks"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	var media_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % pid)
	DirAccess.make_dir_recursive_absolute(media_dir)
	var sample_img_virt: String = "user://projects_media/%s/ref_sample.png" % pid
	var sample_img_abs: String = ProjectSettings.globalize_path(sample_img_virt)
	var img_f: FileAccess = FileAccess.open(sample_img_abs, FileAccess.WRITE)
	if img_f != null:
		img_f.store_buffer(PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]))
		img_f.close()
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var rb: Dictionary = ch0["ref_board"]
	rb["images"] = [{"id": "img_1", "path": sample_img_virt, "label": "ref_sample.png"}]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Dock Arrival",
		"beat_ids": [1, 3], "notes": "INT. DOCK - NIGHT\n\nBELLA\n(quietly)\nWatch the \"gate\", ok?"
	}
	data_store.call(&"save_project", pid, proj)

	var dup_v: Variant = data_store.call(&"duplicate_project", pid)
	var dup: Dictionary = dup_v if dup_v is Dictionary else {}
	var dup_id: String = str(dup.get("id", ""))
	var dup_img_path: String = str(
		((((dup["chapters"] as Array)[0] as Dictionary)["ref_board"] as Dictionary)["images"]
		as Array)[0]["path"]
	)
	check_fn.call(
		dup_img_path == "user://projects_media/%s/ref_sample.png" % dup_id
		and FileAccess.file_exists(ProjectSettings.globalize_path(dup_img_path)),
		"duplicate_project copies media dir and rewrites ref_board paths"
	)

	var zip_path: String = ProjectSettings.globalize_path("user://exports/smoke_bundle.kgb.zip")
	var exp_res: Dictionary = ProjectBundleCls.export_bundle(
		data_store.call(&"load_project", pid), zip_path
	)
	check_fn.call(
		bool(exp_res.get("ok", false)) and int(exp_res.get("media_count", 0)) == 1
		and FileAccess.file_exists(zip_path),
		"ProjectBundle.export_bundle packs project.json, manifest.json, and media"
	)

	ProjectBundleCls.reset_zip_open_count()
	var imp_res: Dictionary = data_store.call(&"import_project_file", zip_path)
	var sync_zip_opens: int = ProjectBundleCls.get_zip_open_count()
	var imp_id: String = str(imp_res.get("project_id", ""))
	var imp_proj: Dictionary = imp_res.get("project", {})
	var imp_img_path: String = ""
	if not imp_proj.is_empty():
		var ich0: Dictionary = (imp_proj["chapters"] as Array)[0]
		imp_img_path = str(((ich0["ref_board"] as Dictionary)["images"] as Array)[0]["path"])
	check_fn.call(
		bool(imp_res.get("ok", false)) and imp_id != pid
		and imp_img_path == "user://projects_media/%s/ref_sample.png" % imp_id
		and FileAccess.file_exists(ProjectSettings.globalize_path(imp_img_path)),
		"import_project_file unpacks .kgb.zip media and rewrites ref_board paths"
	)
	check_fn.call(
		sync_zip_opens == 1,
		"import_project_file opens and parses .kgb.zip archive exactly once (opens=%d)"
		% sync_zip_opens
	)

	var loaded_proj: Dictionary = data_store.call(&"load_project", pid)
	var f_txt: String = ScreenplayModelCls.export_project_fountain(loaded_proj, "", "en")
	var f_imp: Dictionary = ScriptImporterCls.parse_fountain(f_txt, "Fallback")
	var f_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(f_imp, "")
	check_fn.call(
		f_beats.size() == 1 and str(f_beats[0].get("seq_code", "")) == "0100"
		and str(f_beats[0].get("chapter_title", "")) == "Chapter 1 - Docks"
		and str(f_beats[0].get("notes", "")).contains("INT. DOCK - NIGHT"),
		"ScriptImporter.parse_fountain round-trips export_project_fountain losslessly"
	)

	var md_sample: String = "# Outline Game\n\n## Chapter 1 - Harbor\n\n### SEQ. 0100 — Fog\n" \
		+ "```fountain\nEXT. HARBOR - DAWN\n```\n"
	var md_imp: Dictionary = ScriptImporterCls.parse_markdown(md_sample, "Fallback")
	var md_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(md_imp, "")
	check_fn.call(
		str(md_imp.get("title", "")) == "Outline Game" and md_beats.size() == 1
		and str(md_beats[0].get("seq_code", "")) == "0100"
		and str(md_beats[0].get("notes", "")).contains("EXT. HARBOR - DAWN"),
		"ScriptImporter.parse_markdown parses chapters, SEQ headings, and fenced blocks"
	)

	var json_str: String = ScreenplayModelCls.export_project_json(loaded_proj, "", "en")
	var json_v: Variant = JSON.parse_string(json_str)
	var json_d: Dictionary = json_v if json_v is Dictionary else {}
	var j_beats: Array = json_d.get("beats", []) if json_d.get("beats") is Array else []
	var j_dlg: Array = (
		(j_beats[0] as Dictionary).get("dialogue", []) if not j_beats.is_empty() else []
	)
	check_fn.call(
		int(json_d.get("schema_version", 0)) == 2 and json_d.has("bible")
		and json_d.has("chapters") and j_dlg.size() == 1
		and str((j_dlg[0] as Dictionary).get("character", "")) == "BELLA",
		"export_project_json outputs valid JSON with schema_version, bible, chapters, dialogue"
	)

	var csv_str: String = ScreenplayModelCls.export_project_csv(loaded_proj, "", "en")
	check_fn.call(
		csv_str.begins_with("seq_code,beat_uid,chapter,")
		and csv_str.contains("0100,b_1,Chapter 1 - Docks")
		and csv_str.contains("\"Watch the \"\"gate\"\", ok?\""),
		"export_project_csv outputs RFC 4180 escaped CSV rows"
	)

	data_store.call(&"delete_project", pid)
	data_store.call(&"delete_project", dup_id)
	if not imp_id.is_empty():
		data_store.call(&"delete_project", imp_id)
	DirAccess.remove_absolute(zip_path)
	check_fn.call(
		not DirAccess.dir_exists_absolute(media_dir)
		and not DirAccess.dir_exists_absolute(
			ProjectSettings.globalize_path("user://projects_media/%s" % dup_id)
		),
		"delete_project recursively removes user://projects_media/<id>/"
	)
	data_store.call(&"set_active_project", prev_active)


## Runs async WorkerThreadPool bundle export/import round-trip, latency, and error-cleanup checks.
static func run_async_checks(
	tree: SceneTree,
	data_store: Node,
	check_fn: Callable
) -> void:
	var prev_active: String = str(data_store.get(&"active_project_id"))
	var prev_export_dir: String = str(data_store.get(&"md_export_dir"))
	var tmp_export_dir: String = ProjectSettings.globalize_path(
		"user://exports/__async_bundle_test"
	)
	DirAccess.make_dir_recursive_absolute(tmp_export_dir)
	data_store.set(&"md_export_dir", tmp_export_dir)

	var created_v: Variant = data_store.call(
		&"create_project", "Async Bundle Heavy", 3, 3, 4, "Heavy media fixture", "Chapter 1"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	var media_size: int = 8 * 1024 * 1024
	var media_virt: String = "user://projects_media/%s/heavy_clip.mp4" % pid
	var media_abs: String = ProjectSettings.globalize_path(media_virt)
	DirAccess.make_dir_recursive_absolute(media_abs.get_base_dir())
	var payload: PackedByteArray = PackedByteArray()
	payload.resize(media_size)
	for i: int in range(0, media_size, 4096):
		payload[i] = (i / 4096) % 251
	var mf: FileAccess = FileAccess.open(media_abs, FileAccess.WRITE)
	if mf != null:
		mf.store_buffer(payload)
		mf.close()
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var rb: Dictionary = ch0["ref_board"]
	rb["media_refs"] = [{"id": "m_1", "path": media_virt, "label": "heavy_clip.mp4"}]
	data_store.call(&"save_project", pid, proj)

	var exp_state: Dictionary = {"done": false, "res": {}}
	var on_exp: Callable = func(res: Dictionary) -> void:
		exp_state["res"] = res
		exp_state["done"] = true
	var t_exp0: int = Time.get_ticks_usec()
	var exp_tid: int = int(data_store.call(&"export_project_bundle_async", pid, on_exp))
	var exp_dispatch_ms: float = float(Time.get_ticks_usec() - t_exp0) / 1000.0
	check_fn.call(
		exp_tid >= 0 and exp_dispatch_ms < 50.0,
		"export_project_bundle_async dispatches off-thread in constant time (%.2f ms)"
		% exp_dispatch_ms
	)
	await _await_flag(tree, exp_state, 15.0)
	var exp_res: Dictionary = exp_state["res"]
	var zip_path: String = str(exp_res.get("path", ""))
	check_fn.call(
		bool(exp_state["done"]) and bool(exp_res.get("ok", false))
		and int(exp_res.get("media_count", 0)) == 1
		and FileAccess.file_exists(zip_path),
		"export_project_bundle_async completes with valid 8 MB .kgb.zip bundle"
	)

	ProjectBundleCls.reset_zip_open_count()
	var imp_state: Dictionary = {"done": false, "res": {}}
	var on_imp: Callable = func(res: Dictionary) -> void:
		imp_state["res"] = res
		imp_state["done"] = true
	var t_imp0: int = Time.get_ticks_usec()
	var imp_tid: int = int(data_store.call(&"import_project_file_async", zip_path, on_imp))
	var imp_dispatch_ms: float = float(Time.get_ticks_usec() - t_imp0) / 1000.0
	check_fn.call(
		imp_tid >= 0 and imp_dispatch_ms < 50.0,
		"import_project_file_async dispatches off-thread in constant time (%.2f ms)"
		% imp_dispatch_ms
	)
	await _await_flag(tree, imp_state, 15.0)
	var async_zip_opens: int = ProjectBundleCls.get_zip_open_count()
	var imp_res: Dictionary = imp_state["res"]
	var imp_id: String = str(imp_res.get("project_id", ""))
	var imp_proj: Dictionary = imp_res.get("project", {})
	var imp_media_path: String = ""
	if not imp_proj.is_empty():
		var ich0: Dictionary = (imp_proj["chapters"] as Array)[0]
		imp_media_path = str(
			((ich0["ref_board"] as Dictionary)["media_refs"] as Array)[0]["path"]
		)
	var imp_media_abs: String = ProjectSettings.globalize_path(imp_media_path)
	var imp_file_len: int = 0
	if FileAccess.file_exists(imp_media_abs):
		var rf: FileAccess = FileAccess.open(imp_media_abs, FileAccess.READ)
		if rf != null:
			imp_file_len = rf.get_length()
			rf.close()
	check_fn.call(
		bool(imp_state["done"]) and bool(imp_res.get("ok", false))
		and not imp_id.is_empty() and imp_id != pid
		and imp_media_path == "user://projects_media/%s/heavy_clip.mp4" % imp_id
		and imp_file_len == media_size,
		"import_project_file_async unpacks 8 MB media, rewrites paths, and registers project"
	)
	check_fn.call(
		async_zip_opens == 1,
		"import_project_file_async opens and parses .kgb.zip archive exactly once (opens=%d)"
		% async_zip_opens
	)
	check_fn.call(
		_count_staging_dirs() == 0,
		"import_project_file_async leaves zero staging directories after success"
	)

	await _test_async_import_error_cleanup(tree, data_store, tmp_export_dir, check_fn)
	await _test_projects_tab_async_guard_and_detach(tree, data_store, pid, check_fn)

	data_store.call(&"wait_for_bundle_tasks")
	data_store.call(&"delete_project", pid)
	if not imp_id.is_empty():
		data_store.call(&"delete_project", imp_id)
	if not zip_path.is_empty() and FileAccess.file_exists(zip_path):
		DirAccess.remove_absolute(zip_path)
	ProjectBundleCls._delete_dir_recursive(tmp_export_dir)
	data_store.set(&"md_export_dir", prev_export_dir)
	data_store.call(&"set_active_project", prev_active)


## Verifies async import cleans up staging directories when archive validation or parsing fails.
static func _test_async_import_error_cleanup(
	tree: SceneTree,
	data_store: Node,
	tmp_dir: String,
	check_fn: Callable
) -> void:
	var missing_state: Dictionary = {"done": false, "res": {}}
	var on_missing: Callable = func(res: Dictionary) -> void:
		missing_state["res"] = res
		missing_state["done"] = true
	data_store.call(
		&"import_project_file_async", tmp_dir.path_join("does_not_exist.kgb.zip"), on_missing
	)
	await _await_flag(tree, missing_state, 10.0)
	var missing_res: Dictionary = missing_state["res"]
	check_fn.call(
		bool(missing_state["done"]) and not bool(missing_res.get("ok", true))
		and _count_staging_dirs() == 0,
		"import_project_file_async fails cleanly on missing file with zero staging leftovers"
	)

	var bad_zip: String = tmp_dir.path_join("invalid_no_project.kgb.zip")
	var packer: ZIPPacker = ZIPPacker.new()
	if packer.open(bad_zip) == OK:
		packer.start_file("media/orphan.bin")
		packer.write_file(PackedByteArray([1, 2, 3, 4]))
		packer.close_file()
		packer.close()
	var bad_state: Dictionary = {"done": false, "res": {}}
	var on_bad: Callable = func(res: Dictionary) -> void:
		bad_state["res"] = res
		bad_state["done"] = true
	data_store.call(&"import_project_file_async", bad_zip, on_bad)
	await _await_flag(tree, bad_state, 10.0)
	var bad_res: Dictionary = bad_state["res"]
	check_fn.call(
		bool(bad_state["done"]) and not bool(bad_res.get("ok", true))
		and _count_staging_dirs() == 0,
		"import_project_file_async fails cleanly on missing project.json with zero staging leftovers"
	)
	DirAccess.remove_absolute(bad_zip)


## Verifies ProjectsTab busy guard and stale-callback safety when removed from scene tree.
static func _test_projects_tab_async_guard_and_detach(
	tree: SceneTree,
	data_store: Node,
	pid: String,
	check_fn: Callable
) -> void:
	var packed: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (packed is PackedScene):
		check_fn.call(false, "Loaded projects_tab.tscn for async UI guard test")
		return
	var tab: Control = (packed as PackedScene).instantiate() as Control
	tree.root.add_child(tab)
	tab.call(&"_on_export_bundle_pressed", pid)
	var busy_after_first: bool = bool(tab.get(&"_bundle_op_busy"))
	tab.call(&"_on_export_bundle_pressed", pid)
	var status_lbl: Label = tab.get(&"_status_label") as Label
	var busy_msg_shown: bool = status_lbl != null and not status_lbl.text.is_empty()
	tree.root.remove_child(tab)
	tab.free()
	data_store.call(&"wait_for_bundle_tasks")
	await tree.process_frame
	await tree.process_frame
	check_fn.call(
		busy_after_first and busy_msg_shown,
		"ProjectsTab sets busy guard on async bundle export and safely ignores callbacks after free"
	)


## Polls `state["done"]` across process frames until true or `timeout_sec` elapses.
static func _await_flag(tree: SceneTree, state: Dictionary, timeout_sec: float) -> void:
	var deadline: int = Time.get_ticks_usec() + int(timeout_sec * 1000000.0)
	while not bool(state.get("done", false)) and Time.get_ticks_usec() < deadline:
		await tree.process_frame


## Counts any leftover `__import_staging_*` directories under `user://projects_media`.
static func _count_staging_dirs() -> int:
	var abs_media: String = ProjectSettings.globalize_path("user://projects_media")
	var dir: DirAccess = DirAccess.open(abs_media)
	if dir == null:
		return 0
	var count: int = 0
	dir.list_dir_begin()
	var name: String = dir.get_next()
	while not name.is_empty():
		if dir.current_is_dir() and name.begins_with("__import_staging_"):
			count += 1
		name = dir.get_next()
	dir.list_dir_end()
	return count
