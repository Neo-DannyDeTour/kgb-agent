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
	data_store.call(&"set_active_project", prev_active)
