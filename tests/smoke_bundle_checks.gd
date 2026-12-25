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

	var formula_proj: Dictionary = {
		"title": "Formula Test",
		"chapters": [
			{
				"id": "ch_f1",
				"chapter_num": 1,
				"title": "@SUM(1,1)",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "\t=1+1",
							"seq_code": "\r=1+1",
							"custom_title": "",
							"beat_ids": [1],
							"notes": "=1+1\n+1+1\n-1+1\n=1+1,\"a\""
						},
						"a0_r0_c1": {
							"beat_uid": "  =1+1",
							"seq_code": "0200",
							"custom_title": "Safe",
							"beat_ids": [2],
							"notes": "Normal line\n@SUM(1,1)"
						}
					}
				}
			}
		]
	}
	var formula_csv: String = ScreenplayModelCls.export_project_csv(formula_proj, "", "en")
	check_fn.call(
		formula_csv.contains("\"'\r=1+1\",'\t=1+1,\"'@SUM(1,1)\",1,1,1,note,,,\'=1+1")
		and formula_csv.contains(",action,,,\'+1+1\r\n")
		and formula_csv.contains(",action,,,'-1+1\r\n")
		and formula_csv.contains(",note,,,\"'=1+1,\"\"a\"\"\"\r\n")
		and formula_csv.contains("0200,'  =1+1,\"'@SUM(1,1)\",1,1,2,action,,,Normal line\r\n")
		and formula_csv.contains("0200,'  =1+1,\"'@SUM(1,1)\",1,1,2,action,,,\"'@SUM(1,1)\"\r\n"),
		"export_project_csv neutralizes leading formula trigger prefixes with single quote"
	)
	check_fn.call(
		ScreenplayModelCls._csv_escape("=1+1") == "'=1+1"
		and ScreenplayModelCls._csv_escape("+1+1") == "'+1+1"
		and ScreenplayModelCls._csv_escape("-1+1") == "'-1+1"
		and ScreenplayModelCls._csv_escape("@SUM(1,1)") == "\"'@SUM(1,1)\""
		and ScreenplayModelCls._csv_escape("\t=1+1") == "'\t=1+1"
		and ScreenplayModelCls._csv_escape("\r=1+1") == "\"'\r=1+1\""
		and ScreenplayModelCls._csv_escape("  =1+1") == "'  =1+1"
		and ScreenplayModelCls._csv_escape("=1+1,\"a\"") == "\"'=1+1,\"\"a\"\"\""
		and ScreenplayModelCls._csv_escape("0100") == "0100",
		"ScreenplayModel._csv_escape neutralizes formula triggers while preserving RFC 4180"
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
	_test_bundle_media_path_validation(data_store, check_fn)
	data_store.call(&"set_active_project", prev_active)


static func _test_bundle_media_path_validation(data_store: Node, check_fn: Callable) -> void:
	var created_v: Variant = data_store.call(
		&"create_project", "Bundle Security Test", 3, 3, 4, "Security test", "Chapter 1"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	var other_v: Variant = data_store.call(
		&"create_project", "Other Project", 3, 3, 4, "Other", "Chapter 1"
	)
	var other_proj: Dictionary = other_v if other_v is Dictionary else {}
	var other_pid: String = str(other_proj.get("id", ""))

	var media_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % pid)
	var other_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % other_pid)
	DirAccess.make_dir_recursive_absolute(media_dir)
	DirAccess.make_dir_recursive_absolute(other_dir)

	var valid_png_virt: String = "user://projects_media/%s/valid_img.png" % pid
	var valid_mp4_virt: String = "user://projects_media/%s/valid_clip.mp4" % pid
	var bad_txt_virt: String = "user://projects_media/%s/disallowed.txt" % pid
	var other_png_virt: String = "user://projects_media/%s/other_img.png" % other_pid
	var secrets_abs: String = ProjectSettings.globalize_path("user://secrets.cfg")
	var secrets_existed: bool = FileAccess.file_exists(secrets_abs)
	var outside_abs: String = ProjectSettings.globalize_path("user://exports/outside_os.png")
	DirAccess.make_dir_recursive_absolute(outside_abs.get_base_dir())

	var png_hdr: PackedByteArray = PackedByteArray([137, 80, 78, 71])
	var mp4_hdr: PackedByteArray = PackedByteArray([0, 0, 0, 24])
	_write_test_bytes(ProjectSettings.globalize_path(valid_png_virt), png_hdr)
	_write_test_bytes(ProjectSettings.globalize_path(valid_mp4_virt), mp4_hdr)
	_write_test_bytes(ProjectSettings.globalize_path(bad_txt_virt), "not media".to_utf8_buffer())
	_write_test_bytes(ProjectSettings.globalize_path(other_png_virt), png_hdr)
	_write_test_bytes(outside_abs, png_hdr)
	if not secrets_existed:
		_write_test_bytes(secrets_abs, "api_key=TOP_SECRET\n".to_utf8_buffer())

	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var rb: Dictionary = ch0["ref_board"]
	rb["images"] = [
		{"id": "img_ok", "path": valid_png_virt, "label": "valid_img.png"},
		{"id": "img_secret", "path": "user://secrets.cfg", "label": "secrets"},
		{"id": "img_os", "path": outside_abs, "label": "outside"},
		{"id": "img_trav", "path": "user://projects_media/%s/../../secrets.cfg" % pid, "label": "trav"},
		{"id": "img_other", "path": other_png_virt, "label": "other"},
		{"id": "img_res", "path": "res://icon.png", "label": "res"},
		{"id": "img_invalid_flag", "path": outside_abs, "path_valid": false, "label": "flagged"},
		{"id": "img_txt", "path": bad_txt_virt, "label": "txt"},
		{"id": "img_wrong_sec", "path": valid_mp4_virt, "label": "mp4_in_images"}
	]
	rb["media_refs"] = [
		{"id": "med_ok", "path": valid_mp4_virt, "label": "valid_clip.mp4"},
		{"id": "med_secret", "path": "user://secrets.cfg", "label": "secrets"},
		{"id": "med_png", "path": valid_png_virt, "label": "png_in_media_refs"}
	]

	var sec_zip: String = ProjectSettings.globalize_path("user://exports/smoke_sec_bundle.kgb.zip")
	var exp_res: Dictionary = ProjectBundleCls.export_bundle(proj, sec_zip)
	var packed_media: Array[String] = []
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(sec_zip) == OK:
		for f: String in reader.get_files():
			if f.begins_with("media/"):
				packed_media.append(f)
		reader.close()
	check_fn.call(
		bool(exp_res.get("ok", false))
		and int(exp_res.get("media_count", -1)) == 2
		and packed_media.size() == 2
		and packed_media.has("media/valid_img.png")
		and packed_media.has("media/valid_clip.mp4"),
		"ProjectBundle.export_bundle packs only validated per-project png/mp4 media"
	)

	var imp_res: Dictionary = ProjectBundleCls.import_bundle(
		sec_zip, "smoke_sec_imp", "user://projects_media"
	)
	var imp_proj: Dictionary = imp_res.get("project", {})
	var imp_images: Array = []
	var imp_media: Array = []
	if not imp_proj.is_empty():
		var ich0: Dictionary = (imp_proj["chapters"] as Array)[0]
		var irb: Dictionary = ich0["ref_board"]
		imp_images = irb.get("images", [])
		imp_media = irb.get("media_refs", [])
	var imp_ok: bool = imp_images.size() == 9 and imp_media.size() == 3
	if imp_ok:
		imp_ok = (
			str((imp_images[0] as Dictionary).get("path", ""))
			== "user://projects_media/smoke_sec_imp/valid_img.png"
			and bool((imp_images[0] as Dictionary).get("path_valid", false))
			and str((imp_media[0] as Dictionary).get("path", ""))
			== "user://projects_media/smoke_sec_imp/valid_clip.mp4"
			and bool((imp_media[0] as Dictionary).get("path_valid", false))
		)
		for idx: int in range(1, 7):
			var entry: Dictionary = imp_images[idx]
			if not str(entry.get("path", "")).is_empty() or bool(entry.get("path_valid", true)):
				imp_ok = false
		for idx: int in range(7, imp_images.size()):
			var entry: Dictionary = imp_images[idx]
			if bool(entry.get("path_valid", true)):
				imp_ok = false
		var med_secret_entry: Dictionary = imp_media[1]
		var med_png_entry: Dictionary = imp_media[2]
		if not str(med_secret_entry.get("path", "")).is_empty() \
				or bool(med_secret_entry.get("path_valid", true)) \
				or bool(med_png_entry.get("path_valid", true)):
			imp_ok = false
	check_fn.call(
		bool(imp_res.get("ok", false)) and imp_ok,
		"ProjectBundle.import_bundle clears non-bundle ref_board paths and keeps unpacked media"
	)

	ProjectBundleCls.delete_project_media_dir("smoke_sec_imp", "user://projects_media")
	data_store.call(&"delete_project", pid)
	data_store.call(&"delete_project", other_pid)
	DirAccess.remove_absolute(sec_zip)
	DirAccess.remove_absolute(outside_abs)
	if not secrets_existed:
		DirAccess.remove_absolute(secrets_abs)


static func _write_test_bytes(abs_path: String, bytes: PackedByteArray) -> void:
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(bytes)
		f.close()
