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

	var imp_res: Dictionary = data_store.call(&"import_project_file", zip_path)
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

	_test_bundle_media_allowlist_and_refs(data_store, check_fn)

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


static func _write_test_bundle(
	zip_path: String,
	proj: Dictionary,
	extra_entries: Dictionary
) -> void:
	DirAccess.make_dir_recursive_absolute(zip_path.get_base_dir())
	var packer: ZIPPacker = ZIPPacker.new()
	if packer.open(zip_path) != OK:
		return
	var manifest: Dictionary = {
		"bundle_version": ProjectBundleCls.BUNDLE_VERSION,
		"schema_version": ProjectSchemaCls.SCHEMA_VERSION,
		"project_id": str(proj.get("id", "")),
		"project_title": str(proj.get("title", "Test Bundle"))
	}
	packer.start_file("manifest.json")
	packer.write_file(JSON.stringify(manifest).to_utf8_buffer())
	packer.close_file()
	packer.start_file("project.json")
	packer.write_file(JSON.stringify(proj).to_utf8_buffer())
	packer.close_file()
	for entry_key: Variant in extra_entries.keys():
		var path_s: String = str(entry_key)
		var bytes_v: Variant = extra_entries[entry_key]
		var bytes: PackedByteArray = (
			bytes_v if bytes_v is PackedByteArray else str(bytes_v).to_utf8_buffer()
		)
		packer.start_file(path_s)
		packer.write_file(bytes)
		packer.close_file()
	packer.close()


static func _test_bundle_media_allowlist_and_refs(
	data_store: Node,
	check_fn: Callable
) -> void:
	check_fn.call(
		ProjectBundleCls.is_allowed_media_entry("media/ref_01.png")
		and ProjectBundleCls.is_allowed_media_entry("media/REF_02.PNG")
		and ProjectBundleCls.is_allowed_media_entry("media/clip.MP4")
		and ProjectBundleCls.is_allowed_media_entry("media/track.wav")
		and ProjectBundleCls.is_allowed_media_entry("media/photo.jpeg")
		and not ProjectBundleCls.is_allowed_media_entry("media/canary_marker.sh")
		and not ProjectBundleCls.is_allowed_media_entry("media/canary_marker.html")
		and not ProjectBundleCls.is_allowed_media_entry("media/vector.svg")
		and not ProjectBundleCls.is_allowed_media_entry("media/run.bat")
		and not ProjectBundleCls.is_allowed_media_entry("media/payload.exe")
		and not ProjectBundleCls.is_allowed_media_entry("media/shortcut.lnk")
		and not ProjectBundleCls.is_allowed_media_entry("media/noext")
		and not ProjectBundleCls.is_allowed_media_entry("media/.png")
		and not ProjectBundleCls.is_allowed_media_entry(""),
		"ProjectBundle.is_allowed_media_entry allows safe media and rejects scripts/docs"
	)

	var png_hdr: PackedByteArray = PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])
	var sh_zip: String = ProjectSettings.globalize_path("user://exports/smoke_bad_sh.kgb.zip")
	var sh_proj: Dictionary = ProjectSchemaCls.normalize_project({
		"id": "bad_sh_src",
		"title": "Bad SH Bundle",
		"chapters": [{"id": "ch_1", "title": "Ch 1"}]
	})
	((sh_proj["chapters"] as Array)[0] as Dictionary)["ref_board"] = {
		"images": [{"id": "img_1", "path": "media/ref_sample.png"}],
		"media_refs": []
	}
	_write_test_bundle(sh_zip, sh_proj, {
		"media/ref_sample.png": png_hdr,
		"media/canary_marker.sh": "#!/bin/sh\necho pwned\n".to_utf8_buffer()
	})
	var sh_target_id: String = "__smoke_bad_sh_target"
	var sh_media_dir: String = ProjectSettings.globalize_path(
		"user://projects_media/%s" % sh_target_id
	)
	var sh_inspect: Dictionary = ProjectBundleCls.inspect_bundle(sh_zip)
	var sh_imp: Dictionary = ProjectBundleCls.import_bundle(
		sh_zip, sh_target_id, "user://projects_media"
	)
	var sh_ds_imp: Dictionary = data_store.call(&"import_project_file", sh_zip)
	check_fn.call(
		not bool(sh_inspect.get("ok", false))
		and str(sh_inspect.get("error", "")).contains("canary_marker.sh")
		and not bool(sh_imp.get("ok", false))
		and str(sh_imp.get("error", "")).contains("canary_marker.sh")
		and not bool(sh_ds_imp.get("ok", false))
		and not DirAccess.dir_exists_absolute(sh_media_dir),
		"Bundle with media/canary_marker.sh is rejected before writing to projects_media"
	)

	var html_zip: String = ProjectSettings.globalize_path("user://exports/smoke_bad_html.kgb.zip")
	var html_proj: Dictionary = ProjectSchemaCls.normalize_project({
		"id": "bad_html_src",
		"title": "Bad HTML Bundle",
		"chapters": [{"id": "ch_1", "title": "Ch 1"}]
	})
	((html_proj["chapters"] as Array)[0] as Dictionary)["ref_board"] = {
		"images": [{"id": "img_1", "path": "media/canary_marker.html"}],
		"media_refs": []
	}
	_write_test_bundle(html_zip, html_proj, {
		"media/canary_marker.html": "<html><body>canary</body></html>".to_utf8_buffer()
	})
	var html_target_id: String = "__smoke_bad_html_target"
	var html_media_dir: String = ProjectSettings.globalize_path(
		"user://projects_media/%s" % html_target_id
	)
	var html_inspect: Dictionary = ProjectBundleCls.inspect_bundle(html_zip)
	var html_imp: Dictionary = ProjectBundleCls.import_bundle(
		html_zip, html_target_id, "user://projects_media"
	)
	var html_ds_imp: Dictionary = data_store.call(&"import_project_file", html_zip)
	check_fn.call(
		not bool(html_inspect.get("ok", false))
		and str(html_inspect.get("error", "")).contains("canary_marker.html")
		and not bool(html_imp.get("ok", false))
		and str(html_imp.get("error", "")).contains("canary_marker.html")
		and not bool(html_ds_imp.get("ok", false))
		and not DirAccess.dir_exists_absolute(html_media_dir),
		"Bundle with media/canary_marker.html is rejected before writing to projects_media"
	)

	var valid_zip: String = ProjectSettings.globalize_path(
		"user://exports/smoke_valid_media.kgb.zip"
	)
	var valid_proj: Dictionary = ProjectSchemaCls.normalize_project({
		"id": "legacy_src_id",
		"title": "Valid Media Bundle",
		"chapters": [{"id": "ch_1", "title": "Ch 1"}]
	})
	((valid_proj["chapters"] as Array)[0] as Dictionary)["ref_board"] = {
		"images": [
			{"id": "img_1", "path": "media/ref_sample.PNG"},
			{"id": "img_2", "path": "user://projects_media/legacy_src_id/legacy_still.jpg"}
		],
		"media_refs": [
			{"id": "vid_1", "path": "media/clip.MP4"},
			{"id": "aud_1", "path": "media/voice.wav"}
		]
	}
	_write_test_bundle(valid_zip, valid_proj, {
		"media/ref_sample.PNG": png_hdr,
		"media/legacy_still.jpg": PackedByteArray([255, 216, 255, 224]),
		"media/clip.MP4": PackedByteArray([0, 0, 0, 24, 102, 116, 121, 112]),
		"media/voice.wav": PackedByteArray([82, 73, 70, 70, 36, 0, 0, 0]),
		"media/orphan.png": png_hdr
	})
	var valid_inspect: Dictionary = ProjectBundleCls.inspect_bundle(valid_zip)
	var valid_imp: Dictionary = data_store.call(&"import_project_file", valid_zip)
	var valid_id: String = str(valid_imp.get("project_id", ""))
	var valid_base: String = "user://projects_media/%s" % valid_id
	check_fn.call(
		bool(valid_inspect.get("ok", false))
		and int(valid_inspect.get("media_count", 0)) == 4
		and bool(valid_imp.get("ok", false))
		and int(valid_imp.get("media_count", 0)) == 4
		and FileAccess.file_exists(
			ProjectSettings.globalize_path("%s/ref_sample.PNG" % valid_base)
		)
		and FileAccess.file_exists(
			ProjectSettings.globalize_path("%s/legacy_still.jpg" % valid_base)
		)
		and FileAccess.file_exists(ProjectSettings.globalize_path("%s/clip.MP4" % valid_base))
		and FileAccess.file_exists(ProjectSettings.globalize_path("%s/voice.wav" % valid_base))
		and not FileAccess.file_exists(
			ProjectSettings.globalize_path("%s/orphan.png" % valid_base)
		),
		"Valid .png/audio/video/legacy media imports cleanly and skips unreferenced media"
	)

	if not valid_id.is_empty():
		data_store.call(&"delete_project", valid_id)
	DirAccess.remove_absolute(sh_zip)
	DirAccess.remove_absolute(html_zip)
	DirAccess.remove_absolute(valid_zip)
