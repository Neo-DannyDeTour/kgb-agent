extends RefCounted
## Smoke checks for PR #22 .kgb.zip bundles, script import, and JSON/CSV.

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const ProjectBundleCls = preload("res://scripts/data/project_bundle.gd")
const ProjectMediaInventoryCls = preload("res://scripts/data/project_media_inventory.gd")
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")
const StarterProjectLoaderCls = preload("res://scripts/data/starter_project_loader.gd")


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
		and int(exp_res.get("skipped_media_count", -1)) == 0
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

	_test_bundle_media_allowlist_and_refs(data_store, check_fn)

	var loaded_proj: Dictionary = data_store.call(&"load_project", pid)
	var f_txt: String = ScreenplayModelCls.export_project_fountain(loaded_proj, "", "en")
	var f_imp: Dictionary = ScriptImporterCls.parse_fountain(f_txt, "Fallback")
	var f_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(f_imp, "")
	var f_scripts: Dictionary = (f_imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var f_resolved: Dictionary = (
		ScreenplayModelCls.resolve_beat_content(f_beats[0], f_scripts)
		if not f_beats.is_empty() else {}
	)
	var f_skey: String = (
		ProjectSchemaCls.make_script_key(
			str(f_beats[0].get("chapter_id", "")), str(f_beats[0].get("beat_uid", ""))
		) if not f_beats.is_empty() else ""
	)
	check_fn.call(
		f_beats.size() == 1 and str(f_beats[0].get("seq_code", "")) == "0100"
		and str(f_beats[0].get("chapter_title", "")) == "Chapter 1 - Docks"
		and str(f_scripts.get(f_skey, "")).contains("INT. DOCK - NIGHT")
		and str(f_beats[0].get("notes", "")).contains("INT. DOCK - NIGHT")
		and str(f_resolved.get("script_body", "")).contains("INT. DOCK - NIGHT"),
		"ScriptImporter.parse_fountain round-trips export_project_fountain losslessly"
	)

	var md_sample: String = "# Outline Game\n\n## Chapter 1 - Harbor\n\n### SEQ. 0100 — Fog\n" \
		+ "```fountain\nEXT. HARBOR - DAWN\n```\n"
	var md_imp: Dictionary = ScriptImporterCls.parse_markdown(md_sample, "Fallback")
	var md_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(md_imp, "")
	var md_scripts: Dictionary = (md_imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var md_resolved: Dictionary = (
		ScreenplayModelCls.resolve_beat_content(md_beats[0], md_scripts)
		if not md_beats.is_empty() else {}
	)
	var md_skey: String = (
		ProjectSchemaCls.make_script_key(
			str(md_beats[0].get("chapter_id", "")), str(md_beats[0].get("beat_uid", ""))
		) if not md_beats.is_empty() else ""
	)
	check_fn.call(
		str(md_imp.get("title", "")) == "Outline Game" and md_beats.size() == 1
		and str(md_beats[0].get("seq_code", "")) == "0100"
		and str(md_scripts.get(md_skey, "")).contains("EXT. HARBOR - DAWN")
		and str(md_beats[0].get("notes", "")).is_empty()
		and str(md_resolved.get("script_body", "")).contains("EXT. HARBOR - DAWN"),
		"ScriptImporter.parse_markdown parses chapters, SEQ headings, and fenced blocks"
	)
	_test_markdown_round_trips(check_fn)

	_test_fountain_importer_enhancements(check_fn)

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

	var narr_d: Dictionary = NarrativeExportModelCls.build(loaded_proj, "", "en")
	var sp_d: Dictionary = ScreenplayModelCls.export_project_json_dict(loaded_proj, "", "en")
	var before_exp_imp_v: Variant = data_store.call(&"list_projects")
	var before_exp_imp: int = (before_exp_imp_v as Array).size() if before_exp_imp_v is Array else 0
	var exp_reject_cases: Array[Array] = [
		["__smoke_bundle_narrative_export.json", JSON.stringify(narr_d)],
		["__smoke_bundle_screenplay_export.json", JSON.stringify(sp_d)]
	]
	var exports_rejected: bool = (
		not ProjectSchemaCls.is_valid_project_dict(narr_d)
		and not ProjectSchemaCls.is_valid_project_dict(sp_d)
	)
	for exp_pair: Array in exp_reject_cases:
		var ep: String = ProjectSettings.globalize_path("user://exports/" + str(exp_pair[0]))
		var ef: FileAccess = FileAccess.open(ep, FileAccess.WRITE)
		if ef != null:
			ef.store_string(str(exp_pair[1]))
			ef.close()
		var res_v: Variant = data_store.call(&"import_project_json", ep)
		if res_v is Dictionary and not (res_v as Dictionary).is_empty():
			exports_rejected = false
		if FileAccess.file_exists(ep):
			DirAccess.remove_absolute(ep)
	var after_exp_imp_v: Variant = data_store.call(&"list_projects")
	var after_exp_imp: int = (after_exp_imp_v as Array).size() if after_exp_imp_v is Array else 0
	check_fn.call(
		exports_rejected and before_exp_imp == after_exp_imp,
		"DataStore.import_project_json rejects NarrativeExportModel and ScreenplayModel exports"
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
		formula_csv.contains("\"'\r=1+1\",'\t=1+1,\"'@SUM(1,1)\",1,1,1,note,,,\'=1+1,")
		and formula_csv.contains(",action,,,\'+1+1,")
		and formula_csv.contains(",action,,,'-1+1,")
		and formula_csv.contains(",note,,,\"'=1+1,\"\"a\"\"\",")
		and formula_csv.contains("0200,'  =1+1,\"'@SUM(1,1)\",1,1,2,action,,,Normal line,")
		and formula_csv.contains("0200,'  =1+1,\"'@SUM(1,1)\",1,1,2,action,,,\"'@SUM(1,1)\","),
		"export_project_csv neutralizes leading formula trigger prefixes with single quote"
	)

	# Outline-only Beat Studio JSON & CSV regression (synopsis + entity_tags, empty notes/scripts).
	var outline_proj: Dictionary = {
		"id": "outline_json_csv",
		"schema_version": 2,
		"title": "Outline Bundle",
		"premise": "Testing outline-only beats",
		"bible": {
			"entities": [
				{
					"id": "ent_c1",
					"type": "character",
					"slug": "bella",
					"display_name": "Bella"
				},
				{
					"id": "ent_l1",
					"type": "location",
					"slug": "docks",
					"display_name": "Harbor Docks"
				}
			]
		},
		"script": {"title_page": {"title": "Outline Bundle"}, "beat_scripts": {}},
		"chapters": [
			{
				"id": "ch_o1",
				"chapter_num": 1,
				"title": "Chapter 1",
				"matrix": {
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_o1",
							"seq_code": "0100",
							"custom_title": "Dock Arrival",
							"beat_ids": [1],
							"synopsis": "Bella arrives at the misty docks.",
							"notes": "",
							"tags": ["stealth"],
							"links": [{"target_beat_uid": "b_o2", "label": "Next"}],
							"entity_tags": {
								"character_ids": ["ent_c1"],
								"location_ids": ["ent_l1"],
								"item_ids": [],
								"enemy_ids": []
							}
						},
						"a0_r0_c1": {
							"beat_uid": "b_o2",
							"seq_code": "0200",
							"custom_title": "Empty Fallback Beat",
							"beat_ids": [2],
							"synopsis": "",
							"notes": "",
							"entity_tags": {
								"character_ids": ["ent_c1"],
								"location_ids": [],
								"item_ids": [],
								"enemy_ids": []
							}
						}
					}
				}
			}
		]
	}
	var o_json_d: Dictionary = ScreenplayModelCls.export_project_json_dict(outline_proj, "", "en")
	var o_jbeats: Array = o_json_d.get("beats", []) if o_json_d.get("beats") is Array else []
	var o_jb0: Dictionary = o_jbeats[0] as Dictionary if not o_jbeats.is_empty() else {}
	var o_etags: Dictionary = (
		o_jb0.get("entity_tags", {}) if o_jb0.get("entity_tags") is Dictionary else {}
	)
	var o_eslugs: Array = o_jb0.get("entity_slugs", []) if o_jb0.get("entity_slugs") is Array else []
	var o_enames: Array = o_jb0.get("entity_names", []) if o_jb0.get("entity_names") is Array else []
	var o_tags: Array = o_jb0.get("tags", []) if o_jb0.get("tags") is Array else []
	var o_links: Array = o_jb0.get("links", []) if o_jb0.get("links") is Array else []
	check_fn.call(
		int(o_json_d.get("export_version", 0)) == 1
		and o_jbeats.size() == 2
		and str(o_jb0.get("synopsis", "")) == "Bella arrives at the misty docks."
		and str(o_jb0.get("notes", "")) == ""
		and str(o_jb0.get("script", "")) == "Bella arrives at the misty docks."
		and str(o_jb0.get("entity_tag_line", "")) == "# character:bella # location:docks"
		and o_eslugs.has("bella") and o_eslugs.has("docks")
		and o_enames.has("Bella") and o_enames.has("Harbor Docks")
		and (o_etags.get("character_ids", []) as Array).has("ent_c1")
		and o_tags.has("stealth") and o_links.size() == 1,
		"export_project_json_dict emits outline synopsis, entity metadata, tags, links, and notes"
	)

	var o_csv: String = ScreenplayModelCls.export_project_csv(outline_proj, "", "en")
	check_fn.call(
		o_csv.begins_with(
			"seq_code,beat_uid,chapter,chapter_num,act,beat_ids,"
			+ "block_type,character,parenthetical,text,synopsis,entity_tags,line_id,locale,dual,scene_number\r\n"
		)
		and o_csv.contains(
			"0100,b_o1,Chapter 1,1,1,1,action,,,Bella arrives at the misty docks.,"
			+ "Bella arrives at the misty docks.,# character:bella # location:docks,b_o1_1,en,false,\r\n"
		)
		and o_csv.contains(
			"0200,b_o2,Chapter 1,1,1,2,beat,,,SEQ. 0200 — Empty Fallback Beat,,"
			+ "# character:bella,,en,false,\r\n"
		),
		"export_project_csv appends synopsis, entity_tags, line_id, locale, dual, and scene_number"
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
	_test_bundle_svg_rasterization_roundtrip(data_store, check_fn)
	_test_bundle_budgets_and_media_allowlists(check_fn)
	_test_project_media_inventory_and_portability(data_store, check_fn)
	_test_starter_ref_board_materialization_and_bundle_export(data_store, check_fn)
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
	var manifest_d: Dictionary = {}
	var exported_proj: Dictionary = {}
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(sec_zip) == OK:
		for f: String in reader.get_files():
			if f.begins_with("media/") and not f.ends_with("/"):
				packed_media.append(f)
		var m_v: Variant = JSON.parse_string(reader.read_file("manifest.json").get_string_from_utf8())
		if m_v is Dictionary:
			manifest_d = m_v
		var p_v: Variant = JSON.parse_string(reader.read_file("project.json").get_string_from_utf8())
		if p_v is Dictionary:
			exported_proj = p_v
		reader.close()
	check_fn.call(
		bool(exp_res.get("ok", false))
		and int(exp_res.get("media_count", -1)) == 2
		and int(exp_res.get("skipped_media_count", -1)) == 10
		and int(manifest_d.get("media_count", -1)) == 2
		and int(manifest_d.get("skipped_media_count", -1)) == 10
		and packed_media.size() == 2
		and packed_media.has("media/valid_img.png")
		and packed_media.has("media/valid_clip.mp4"),
		"ProjectBundle.export_bundle packs only validated per-project png/mp4 media"
	)
	var scrub_ok: bool = not exported_proj.is_empty()
	if scrub_ok:
		var ech0: Dictionary = (exported_proj["chapters"] as Array)[0]
		var erb: Dictionary = ech0["ref_board"]
		var e_imgs: Array = erb.get("images", [])
		var e_meds: Array = erb.get("media_refs", [])
		scrub_ok = e_imgs.size() == 9 and e_meds.size() == 3
		if scrub_ok:
			scrub_ok = (
				str((e_imgs[0] as Dictionary).get("path", "")) == "media/valid_img.png"
				and bool((e_imgs[0] as Dictionary).get("path_valid", false))
				and str((e_meds[0] as Dictionary).get("path", "")) == "media/valid_clip.mp4"
				and bool((e_meds[0] as Dictionary).get("path_valid", false))
			)
			for idx: int in range(1, e_imgs.size()):
				var entry: Dictionary = e_imgs[idx]
				if not str(entry.get("path", "")).is_empty() or bool(entry.get("path_valid", true)):
					scrub_ok = false
			for idx: int in range(1, e_meds.size()):
				var entry: Dictionary = e_meds[idx]
				if not str(entry.get("path", "")).is_empty() or bool(entry.get("path_valid", true)):
					scrub_ok = false
	var live_imgs: Array = rb.get("images", [])
	var live_unmutated: bool = (
		live_imgs.size() == 9
		and str((live_imgs[1] as Dictionary).get("path", "")) == "user://secrets.cfg"
		and str((live_imgs[2] as Dictionary).get("path", "")) == outside_abs
		and str((live_imgs[4] as Dictionary).get("path", "")) == other_png_virt
	)
	check_fn.call(
		scrub_ok and live_unmutated,
		"ProjectBundle.export_bundle scrubs skipped paths in project.json without mutating live project"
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


static func _test_bundle_svg_rasterization_roundtrip(
	data_store: Node,
	check_fn: Callable
) -> void:
	var created_v: Variant = data_store.call(
		&"create_project", "Bundle SVG Test", 3, 3, 4, "SVG rasterization test", "Chapter 1"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	var media_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % pid)
	DirAccess.make_dir_recursive_absolute(media_dir)

	var valid_svg_virt: String = "user://projects_media/%s/vector_art.svg" % pid
	var bad_svg_virt: String = "user://projects_media/%s/broken_art.svg" % pid
	var svg_xml: String = (
		"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"16\" height=\"16\">"
		+ "<rect width=\"16\" height=\"16\" fill=\"#cc3344\"/></svg>"
	)
	_write_test_bytes(ProjectSettings.globalize_path(valid_svg_virt), svg_xml.to_utf8_buffer())
	_write_test_bytes(
		ProjectSettings.globalize_path(bad_svg_virt),
		"<<<not valid svg xml>>>".to_utf8_buffer()
	)

	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var rb: Dictionary = ch0["ref_board"]
	rb["images"] = [
		{"id": "svg_1", "path": valid_svg_virt, "label": "vector_art.svg"},
		{"id": "svg_dup", "path": valid_svg_virt, "label": "vector_art_dup.svg"},
		{"id": "svg_bad", "path": bad_svg_virt, "label": "broken_art.svg"}
	]

	var svg_zip: String = ProjectSettings.globalize_path("user://exports/smoke_svg_bundle.kgb.zip")
	var exp_res: Dictionary = ProjectBundleCls.export_bundle(proj, svg_zip)
	var packed_media: Array[String] = []
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(svg_zip) == OK:
		for f: String in reader.get_files():
			if f.begins_with("media/") and not f.ends_with("/"):
				packed_media.append(f)
		reader.close()
	check_fn.call(
		bool(exp_res.get("ok", false))
		and int(exp_res.get("media_count", -1)) == 1
		and packed_media.size() == 1
		and packed_media.has("media/vector_art.png")
		and not ProjectBundleCls.is_allowed_media_entry("media/vector.svg"),
		"ProjectBundle.export_bundle rasterizes Ref Board SVG to deduplicated PNG and skips bad SVG"
	)

	var insp_res: Dictionary = ProjectBundleCls.inspect_bundle(svg_zip)
	var imp_id: String = "smoke_svg_imp"
	var imp_res: Dictionary = ProjectBundleCls.import_bundle(
		svg_zip, imp_id, "user://projects_media"
	)
	var imp_proj: Dictionary = imp_res.get("project", {})
	var imp_images: Array = []
	if not imp_proj.is_empty():
		var ich0: Dictionary = (imp_proj["chapters"] as Array)[0]
		var irb: Dictionary = ich0["ref_board"]
		imp_images = irb.get("images", [])
	var expected_png_virt: String = "user://projects_media/%s/vector_art.png" % imp_id
	var expected_png_abs: String = ProjectSettings.globalize_path(expected_png_virt)
	var decoded_img: Image = (
		Image.load_from_file(expected_png_abs) if FileAccess.file_exists(expected_png_abs) else null
	)
	var imp_ok: bool = imp_images.size() == 3 and decoded_img != null and not decoded_img.is_empty()
	if imp_ok:
		var img0: Dictionary = imp_images[0]
		var img1: Dictionary = imp_images[1]
		var img2: Dictionary = imp_images[2]
		imp_ok = (
			str(img0.get("path", "")) == expected_png_virt
			and bool(img0.get("path_valid", false))
			and str(img1.get("path", "")) == expected_png_virt
			and bool(img1.get("path_valid", false))
			and str(img2.get("path", "")).is_empty()
			and not bool(img2.get("path_valid", true))
		)
	check_fn.call(
		bool(insp_res.get("ok", false))
		and int(insp_res.get("media_count", -1)) == 1
		and bool(imp_res.get("ok", false))
		and int(imp_res.get("media_count", -1)) == 1
		and imp_ok,
		"ProjectBundle inspects and imports rasterized SVG bundle with intact PNG and cleared bad SVG"
	)

	ProjectBundleCls.delete_project_media_dir(imp_id, "user://projects_media")
	data_store.call(&"delete_project", pid)
	DirAccess.remove_absolute(svg_zip)


static func _write_test_bytes(abs_path: String, bytes: PackedByteArray) -> void:
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(bytes)
		f.close()


## Regression checks for ZIP budgets, spoofed headers, media allowlists, and trailing comments.
static func _test_bundle_budgets_and_media_allowlists(check_fn: Callable) -> void:
	var media_root: String = "user://projects_media"
	var tmp_dir: String = ProjectSettings.globalize_path("user://exports/smoke_budget_tests")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var min_proj: PackedByteArray = JSON.stringify(
		{"id": "orig_id", "title": "Budget Test", "chapters": []}
	).to_utf8_buffer()
	var png_bytes: PackedByteArray = PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])

	_test_media_allowlist_and_extensions(tmp_dir, media_root, min_proj, png_bytes, check_fn)
	_test_entry_count_and_size_budgets(tmp_dir, media_root, min_proj, png_bytes, check_fn)
	_test_spoofed_headers_and_cleanup(tmp_dir, media_root, min_proj, png_bytes, check_fn)
	_test_trailing_comment_and_zip64(tmp_dir, media_root, min_proj, png_bytes, check_fn)
	ProjectBundleCls._delete_dir_recursive(tmp_dir)


## Verifies media extension allowlist helper and rejection of disallowed `media/*` entries.
static func _test_media_allowlist_and_extensions(
	tmp_dir: String,
	media_root: String,
	min_proj: PackedByteArray,
	png_bytes: PackedByteArray,
	check_fn: Callable
) -> void:
	check_fn.call(
		ProjectBundleCls.is_allowed_media_path("ref.png")
		and ProjectBundleCls.is_allowed_media_path("sub/CLIP.MP4")
		and ProjectBundleCls.is_allowed_media_path("voice.ogg")
		and not ProjectBundleCls.is_allowed_media_path("payload.exe")
		and not ProjectBundleCls.is_allowed_media_path("run.sh")
		and not ProjectBundleCls.is_allowed_media_path("no_extension"),
		"ProjectBundle.is_allowed_media_path enforces SafeLauncher image/media extensions"
	)

	var bad_ext_zip: String = tmp_dir.path_join("bad_ext.kgb.zip")
	_write_test_zip(bad_ext_zip, {
		"project.json": min_proj,
		"media/ok.png": png_bytes,
		"media/evil.exe": "MZ".to_utf8_buffer()
	})
	var bad_ext_id: String = "smoke_bad_ext_proj"
	var bad_inspect: Dictionary = ProjectBundleCls.inspect_bundle(bad_ext_zip)
	var bad_import: Dictionary = ProjectBundleCls.import_bundle(bad_ext_zip, bad_ext_id, media_root)
	var bad_dir_abs: String = ProjectSettings.globalize_path("%s/%s" % [media_root, bad_ext_id])
	check_fn.call(
		not bool(bad_inspect.get("ok", true))
		and not bool(bad_import.get("ok", true))
		and not DirAccess.dir_exists_absolute(bad_dir_abs),
		"ProjectBundle rejects disallowed media/* extensions without leaving extracted files"
	)


## Verifies entry count, project.json, media entry, and total uncompressed size budgets.
static func _test_entry_count_and_size_budgets(
	tmp_dir: String,
	media_root: String,
	min_proj: PackedByteArray,
	png_bytes: PackedByteArray,
	check_fn: Callable
) -> void:
	var many_entries: Dictionary = {"project.json": min_proj}
	for i: int in range(ProjectBundleCls.MAX_ARCHIVE_ENTRIES):
		many_entries["media/f_%04d.png" % i] = png_bytes
	var many_zip: String = tmp_dir.path_join("too_many_entries.kgb.zip")
	_write_test_zip(many_zip, many_entries)
	var many_insp: Dictionary = ProjectBundleCls.inspect_bundle(many_zip)
	var many_imp: Dictionary = ProjectBundleCls.import_bundle(
		many_zip, "smoke_many_entries", media_root
	)
	check_fn.call(
		not bool(many_insp.get("ok", true)) and not bool(many_imp.get("ok", true)),
		"ProjectBundle rejects archives exceeding MAX_ARCHIVE_ENTRIES"
	)

	var big_json_zip: String = tmp_dir.path_join("big_json.kgb.zip")
	_write_test_zip(big_json_zip, {"project.json": min_proj})
	_patch_zip_entry_uncomp_size(
		big_json_zip, "project.json", ProjectBundleCls.MAX_PROJECT_JSON_BYTES + 1, true
	)
	check_fn.call(
		not bool(ProjectBundleCls.inspect_bundle(big_json_zip).get("ok", true))
		and not bool(ProjectBundleCls.import_bundle(
			big_json_zip, "smoke_big_json", media_root
		).get("ok", true)),
		"ProjectBundle rejects archives exceeding MAX_PROJECT_JSON_BYTES"
	)

	var big_media_zip: String = tmp_dir.path_join("big_media.kgb.zip")
	_write_test_zip(big_media_zip, {"project.json": min_proj, "media/huge.png": png_bytes})
	_patch_zip_entry_uncomp_size(
		big_media_zip, "media/huge.png", ProjectBundleCls.MAX_MEDIA_ENTRY_BYTES + 1, true
	)
	check_fn.call(
		not bool(ProjectBundleCls.inspect_bundle(big_media_zip).get("ok", true))
		and not bool(ProjectBundleCls.import_bundle(
			big_media_zip, "smoke_big_media", media_root
		).get("ok", true)),
		"ProjectBundle rejects archives exceeding MAX_MEDIA_ENTRY_BYTES"
	)

	var total_entries: Dictionary = {"project.json": min_proj}
	for j: int in range(6):
		total_entries["media/part_%d.png" % j] = png_bytes
	var big_total_zip: String = tmp_dir.path_join("big_total.kgb.zip")
	_write_test_zip(big_total_zip, total_entries)
	var chunk_sz: int = 45 * 1024 * 1024
	for j: int in range(6):
		_patch_zip_entry_uncomp_size(big_total_zip, "media/part_%d.png" % j, chunk_sz, true)
	check_fn.call(
		not bool(ProjectBundleCls.inspect_bundle(big_total_zip).get("ok", true))
		and not bool(ProjectBundleCls.import_bundle(
			big_total_zip, "smoke_big_total", media_root
		).get("ok", true)),
		"ProjectBundle rejects archives exceeding MAX_TOTAL_UNCOMPRESSED_BYTES"
	)


## Verifies spoofed Central Directory sizes, post-inflation defense in depth, and media cleanup.
static func _test_spoofed_headers_and_cleanup(
	tmp_dir: String,
	media_root: String,
	min_proj: PackedByteArray,
	png_bytes: PackedByteArray,
	check_fn: Callable
) -> void:
	var spoof_zip: String = tmp_dir.path_join("spoof_cd.kgb.zip")
	_write_test_zip(spoof_zip, {"project.json": min_proj, "media/a.png": png_bytes})
	_patch_zip_entry_uncomp_size(spoof_zip, "project.json", 4, false)
	check_fn.call(
		not bool(ProjectBundleCls.inspect_bundle(spoof_zip).get("ok", true))
		and not bool(ProjectBundleCls.import_bundle(
			spoof_zip, "smoke_spoof_cd", media_root
		).get("ok", true)),
		"ProjectBundle rejects archives with spoofed Central Directory uncompressed sizes"
	)

	var post_zip: String = tmp_dir.path_join("post_budget.kgb.zip")
	var medium_blob: PackedByteArray = PackedByteArray()
	medium_blob.resize(256)
	medium_blob.fill(65)
	_write_test_zip(post_zip, {
		"project.json": min_proj,
		"media/01_ok.png": png_bytes,
		"media/02_over.png": medium_blob
	})
	var reader: ZIPReader = ZIPReader.new()
	var opened: bool = reader.open(post_zip) == OK
	var proj_over: Dictionary = ProjectBundleCls._read_bundle_project(reader, 16)
	var cleanup_id: String = "smoke_post_cleanup"
	var tight_budget: Dictionary = ProjectBundleCls._resolve_limits({
		"max_media_entry_bytes": 512,
		"max_total_uncompressed_bytes": 120
	})
	var post_proj: Dictionary = {
		"id": "old",
		"title": "Cleanup Test",
		"chapters": [{
			"id": "ch_1",
			"ref_board": {
				"images": [
					{"id": "i1", "path": "media/01_ok.png"},
					{"id": "i2", "path": "media/02_over.png"}
				],
				"media_refs": []
			}
		}]
	}
	var imp_over: Dictionary = ProjectBundleCls._import_open_bundle(
		reader, reader.get_files(), post_proj,
		min_proj.size(), cleanup_id, media_root, tight_budget
	)
	var cleanup_abs: String = ProjectSettings.globalize_path("%s/%s" % [media_root, cleanup_id])
	check_fn.call(
		opened and not bool(proj_over.get("ok", true))
		and not bool(imp_over.get("ok", true))
		and not DirAccess.dir_exists_absolute(cleanup_abs),
		"Post-inflation byte budgets reject oversized payloads and delete partial media dirs"
	)


## Verifies trailing ZIP comments are accepted and ZIP64 sentinel headers are rejected.
static func _test_trailing_comment_and_zip64(
	tmp_dir: String,
	media_root: String,
	min_proj: PackedByteArray,
	png_bytes: PackedByteArray,
	check_fn: Callable
) -> void:
	var comment_zip: String = tmp_dir.path_join("with_comment.kgb.zip")
	var comment_proj: PackedByteArray = JSON.stringify({
		"id": "orig_id",
		"title": "Budget Test",
		"chapters": [{
			"id": "ch_1",
			"ref_board": {"images": [{"id": "i1", "path": "media/ok.png"}], "media_refs": []}
		}]
	}).to_utf8_buffer()
	_write_test_zip(comment_zip, {"project.json": comment_proj, "media/ok.png": png_bytes})
	_append_zip_comment(comment_zip, "KGB bundle trailing comment")
	var c_insp: Dictionary = ProjectBundleCls.inspect_bundle(comment_zip)
	var c_imp: Dictionary = ProjectBundleCls.import_project_source(
		comment_zip, media_root, func(_title: String) -> String: return "smoke_comment_proj",
		ScriptImporterCls
	)
	var c_id: String = str(c_imp.get("project_id", ""))
	check_fn.call(
		bool(c_insp.get("ok", false)) and bool(c_imp.get("ok", false))
		and c_id == "smoke_comment_proj" and int(c_imp.get("media_count", 0)) == 1,
		"ProjectBundle accepts valid .kgb.zip archives with trailing ZIP comments"
	)
	ProjectBundleCls.delete_project_media_dir("smoke_comment_proj", media_root)

	var zip64_zip: String = tmp_dir.path_join("zip64_sentinel.kgb.zip")
	_write_test_zip(zip64_zip, {"project.json": min_proj})
	_patch_eocd_total_entries(zip64_zip, 0xFFFF)
	check_fn.call(
		not bool(ProjectBundleCls.inspect_bundle(zip64_zip).get("ok", true)),
		"ProjectBundle rejects ZIP64 sentinel archives"
	)


## Helper that writes a ZIP file at `abs_path` from a map of `archive_path -> PackedByteArray`.
static func _write_test_zip(abs_path: String, entries: Dictionary) -> void:
	var packer: ZIPPacker = ZIPPacker.new()
	if packer.open(abs_path) != OK:
		return
	for key: Variant in entries.keys():
		var name_str: String = str(key)
		var payload: PackedByteArray = entries[key]
		packer.start_file(name_str)
		packer.write_file(payload)
		packer.close_file()
	packer.close()


static func _write_test_bundle(
	zip_path: String,
	proj: Dictionary,
	extra_entries: Dictionary
) -> void:
	DirAccess.make_dir_recursive_absolute(zip_path.get_base_dir())
	var entries: Dictionary = {
		"manifest.json": JSON.stringify({
			"bundle_version": ProjectBundleCls.BUNDLE_VERSION,
			"schema_version": ProjectSchemaCls.SCHEMA_VERSION,
			"project_id": str(proj.get("id", "")),
			"project_title": str(proj.get("title", "Test Bundle"))
		}).to_utf8_buffer(),
		"project.json": JSON.stringify(proj).to_utf8_buffer()
	}
	for entry_key: Variant in extra_entries.keys():
		var bytes_v: Variant = extra_entries[entry_key]
		entries[str(entry_key)] = (
			bytes_v if bytes_v is PackedByteArray else str(bytes_v).to_utf8_buffer()
		)
	_write_test_zip(zip_path, entries)


static func _assert_disallowed_bundle_rejected(
	data_store: Node,
	zip_path: String,
	proj_id: String,
	img_path: String,
	entries: Dictionary,
	canary_name: String,
	check_fn: Callable
) -> void:
	var proj: Dictionary = ProjectSchemaCls.normalize_project({
		"id": proj_id, "title": "Bad Bundle", "chapters": [{"id": "ch_1", "title": "Ch 1"}]
	})
	((proj["chapters"] as Array)[0] as Dictionary)["ref_board"] = {
		"images": [{"id": "img_1", "path": img_path}], "media_refs": []
	}
	_write_test_bundle(zip_path, proj, entries)
	var target_id: String = "__smoke_bad_%s_target" % proj_id
	var media_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % target_id)
	var insp: Dictionary = ProjectBundleCls.inspect_bundle(zip_path)
	var imp: Dictionary = ProjectBundleCls.import_bundle(zip_path, target_id, "user://projects_media")
	var ds_imp: Dictionary = data_store.call(&"import_project_file", zip_path)
	check_fn.call(
		not bool(insp.get("ok", false))
		and str(insp.get("error", "")).contains(canary_name)
		and not bool(imp.get("ok", false))
		and str(imp.get("error", "")).contains(canary_name)
		and not bool(ds_imp.get("ok", false))
		and not DirAccess.dir_exists_absolute(media_dir),
		"Bundle with media/%s is rejected before writing to projects_media" % canary_name
	)
	DirAccess.remove_absolute(zip_path)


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
	_assert_disallowed_bundle_rejected(
		data_store, ProjectSettings.globalize_path("user://exports/smoke_bad_sh.kgb.zip"),
		"bad_sh_src", "media/ref_sample.png",
		{
			"media/ref_sample.png": png_hdr,
			"media/canary_marker.sh": "#!/bin/sh\necho pwned\n".to_utf8_buffer()
		},
		"canary_marker.sh", check_fn
	)
	_assert_disallowed_bundle_rejected(
		data_store, ProjectSettings.globalize_path("user://exports/smoke_bad_html.kgb.zip"),
		"bad_html_src", "media/canary_marker.html",
		{"media/canary_marker.html": "<html><body>canary</body></html>".to_utf8_buffer()},
		"canary_marker.html", check_fn
	)

	var valid_zip: String = ProjectSettings.globalize_path("user://exports/smoke_valid_media.kgb.zip")
	var valid_proj: Dictionary = ProjectSchemaCls.normalize_project({
		"id": "legacy_src_id", "title": "Valid Media Bundle",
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
		and FileAccess.file_exists(ProjectSettings.globalize_path("%s/ref_sample.PNG" % valid_base))
		and FileAccess.file_exists(
			ProjectSettings.globalize_path("%s/legacy_still.jpg" % valid_base)
		)
		and FileAccess.file_exists(ProjectSettings.globalize_path("%s/clip.MP4" % valid_base))
		and FileAccess.file_exists(ProjectSettings.globalize_path("%s/voice.wav" % valid_base))
		and not FileAccess.file_exists(ProjectSettings.globalize_path("%s/orphan.png" % valid_base)),
		"Valid .png/audio/video/legacy media imports cleanly and skips unreferenced media"
	)

	if not valid_id.is_empty():
		data_store.call(&"delete_project", valid_id)
	DirAccess.remove_absolute(valid_zip)


## Patches the declared uncompressed size of `target_name` in CD (and optionally LFH) for testing.
static func _patch_zip_entry_uncomp_size(
	abs_path: String,
	target_name: String,
	new_size: int,
	patch_lfh: bool
) -> void:
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(abs_path)
	var eocd_off: int = ProjectBundleCls._find_eocd_offset(raw)
	if eocd_off < 0:
		return
	var total_entries: int = raw.decode_u16(eocd_off + 10)
	var pos: int = raw.decode_u32(eocd_off + 16)
	for _i: int in range(total_entries):
		var name_len: int = raw.decode_u16(pos + 28)
		var extra_len: int = raw.decode_u16(pos + 30)
		var comment_len: int = raw.decode_u16(pos + 32)
		var entry_name: String = raw.slice(pos + 46, pos + 46 + name_len).get_string_from_utf8()
		if entry_name == target_name:
			raw.encode_u32(pos + 24, new_size)
			if patch_lfh:
				var lfh_off: int = raw.decode_u32(pos + 42)
				raw.encode_u32(lfh_off + 22, new_size)
			break
		pos += 46 + name_len + extra_len + comment_len
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(raw)
		f.close()


## Appends a trailing ZIP comment to a standard EOCD record.
static func _append_zip_comment(abs_path: String, comment: String) -> void:
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(abs_path)
	var eocd_off: int = ProjectBundleCls._find_eocd_offset(raw)
	if eocd_off < 0:
		return
	var comment_bytes: PackedByteArray = comment.to_utf8_buffer()
	raw.encode_u16(eocd_off + 20, comment_bytes.size())
	raw.append_array(comment_bytes)
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(raw)
		f.close()


## Patches the EOCD total-entries u16 field (e.g. to `0xFFFF` to simulate a ZIP64 sentinel).
static func _patch_eocd_total_entries(abs_path: String, value: int) -> void:
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(abs_path)
	var eocd_off: int = ProjectBundleCls._find_eocd_offset(raw)
	if eocd_off < 0:
		return
	raw.encode_u16(eocd_off + 10, value)
	var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if f != null:
		f.store_buffer(raw)
		f.close()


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
	data_store.call(&"list_project_summaries")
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
	var imp_props_v: Variant = imp_res.get("extraction_proposals")
	var imp_summary_v: Variant = data_store.call(&"get_project_summary", imp_id)
	var imp_summary: Dictionary = imp_summary_v if imp_summary_v is Dictionary else {}
	var imp_in_list: bool = _summaries_contain_id(
		data_store.call(&"list_project_summaries"), imp_id
	)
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
		and imp_file_len == media_size
		and imp_props_v is Dictionary and (imp_props_v as Dictionary).is_empty()
		and str(imp_summary.get("id", "")) == imp_id and imp_in_list,
		"import_project_file_async unpacks 8 MB media, rewrites paths, and syncs metadata index"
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

	await _test_async_script_import_proposals_and_index(tree, data_store, tmp_export_dir, check_fn)
	await _test_async_bundle_explicit_target_path(tree, data_store, pid, tmp_export_dir, check_fn)
	await _test_async_import_error_cleanup(tree, data_store, tmp_export_dir, check_fn)
	await _test_projects_tab_async_guard_and_detach(
		tree, data_store, pid, tmp_export_dir, check_fn
	)
	await _test_default_ref_board_copy_and_export_warning(
		tree, data_store, tmp_export_dir, check_fn
	)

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


## Returns true if `summaries_v` contains a project summary dictionary matching `project_id`.
static func _summaries_contain_id(summaries_v: Variant, project_id: String) -> bool:
	if not (summaries_v is Array) or project_id.is_empty():
		return false
	for item_v: Variant in (summaries_v as Array):
		if item_v is Dictionary and str((item_v as Dictionary).get("id", "")) == project_id:
			return true
	return false


## Verifies async `.fountain` import forwards `extraction_proposals` and updates metadata index.
static func _test_async_script_import_proposals_and_index(
	tree: SceneTree,
	data_store: Node,
	tmp_dir: String,
	check_fn: Callable
) -> void:
	data_store.call(&"list_project_summaries")
	var fountain_path: String = tmp_dir.path_join("async_proposal_script.fountain")
	var fountain_txt: String = (
		"Title: Async Fountain Probe\n\n"
		+ "INT. ARCHIVE VAULT - NIGHT\n\n"
		+ "VIKTOR\n"
		+ "We lock the dossier before dawn.\n\n"
		+ "ELENA\n"
		+ "Then leave no trace behind.\n"
	)
	var f: FileAccess = FileAccess.open(fountain_path, FileAccess.WRITE)
	if f != null:
		f.store_string(fountain_txt)
		f.close()
	var state: Dictionary = {"done": false, "res": {}}
	var on_done: Callable = func(res: Dictionary) -> void:
		state["res"] = res
		state["done"] = true
	data_store.call(&"import_project_file_async", fountain_path, on_done)
	await _await_flag(tree, state, 10.0)
	var res: Dictionary = state["res"]
	var new_id: String = str(res.get("project_id", ""))
	var props_v: Variant = res.get("extraction_proposals")
	var has_props: bool = (
		props_v is Dictionary and PostGenExtractorCls.has_proposals(props_v as Dictionary)
	)
	var summary_v: Variant = data_store.call(&"get_project_summary", new_id)
	var summary: Dictionary = summary_v if summary_v is Dictionary else {}
	var in_list: bool = _summaries_contain_id(data_store.call(&"list_project_summaries"), new_id)
	check_fn.call(
		bool(state["done"]) and bool(res.get("ok", false))
		and not new_id.is_empty() and has_props
		and str(summary.get("id", "")) == new_id
		and str(summary.get("title", "")) == "Async Fountain Probe"
		and in_list,
		"import_project_file_async preserves .fountain extraction_proposals and updates index"
	)
	if not new_id.is_empty():
		data_store.call(&"delete_project", new_id)
	if FileAccess.file_exists(fountain_path):
		DirAccess.remove_absolute(fountain_path)


## Verifies `export_project_bundle_async` explicit `target_path` normalization and validation.
static func _test_async_bundle_explicit_target_path(
	tree: SceneTree,
	data_store: Node,
	pid: String,
	tmp_dir: String,
	check_fn: Callable
) -> void:
	var raw_target: String = tmp_dir.path_join("custom_named_bundle")
	var expected_zip: String = raw_target + ".kgb.zip"
	var ok_state: Dictionary = {"done": false, "res": {}}
	var on_ok: Callable = func(res: Dictionary) -> void:
		ok_state["res"] = res
		ok_state["done"] = true
	var ok_tid: int = int(
		data_store.call(&"export_project_bundle_async", pid, on_ok, raw_target)
	)
	await _await_flag(tree, ok_state, 15.0)
	var ok_res: Dictionary = ok_state["res"]
	check_fn.call(
		ok_tid >= 0 and bool(ok_state["done"]) and bool(ok_res.get("ok", false))
		and str(ok_res.get("path", "")) == expected_zip
		and FileAccess.file_exists(expected_zip),
		"export_project_bundle_async normalizes missing .kgb.zip on explicit target_path"
	)
	if FileAccess.file_exists(expected_zip):
		DirAccess.remove_absolute(expected_zip)

	var bad_state: Dictionary = {"done": false, "res": {}}
	var on_bad: Callable = func(res: Dictionary) -> void:
		bad_state["res"] = res
		bad_state["done"] = true
	var bad_tid: int = int(
		data_store.call(&"export_project_bundle_async", pid, on_bad, "res://disallowed_bundle")
	)
	await _await_flag(tree, bad_state, 5.0)
	var bad_res: Dictionary = bad_state["res"]
	check_fn.call(
		bad_tid < 0 and bool(bad_state["done"]) and not bool(bad_res.get("ok", true)),
		"export_project_bundle_async rejects res:// explicit target_path cleanly"
	)


## Verifies ProjectsTab save-dialog bundle export, invalid-path reset, busy guard, and detach.
static func _test_projects_tab_async_guard_and_detach(
	tree: SceneTree,
	data_store: Node,
	pid: String,
	tmp_dir: String,
	check_fn: Callable
) -> void:
	var packed: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (packed is PackedScene):
		check_fn.call(false, "Loaded projects_tab.tscn for async UI guard test")
		return
	var tab: Control = (packed as PackedScene).instantiate() as Control
	tree.root.add_child(tab)
	tab.call(&"_on_export_bundle_pressed", pid)
	var dlg: FileDialog = tab.get(&"_export_dialog") as FileDialog
	var mode_after_press: String = str(tab.get(&"_pending_export_mode"))
	var busy_before_select: bool = bool(tab.get(&"_bundle_op_busy"))
	var suggested_ok: bool = dlg != null and dlg.current_file.ends_with(".kgb.zip")
	if dlg != null:
		dlg.hide()
	tab.call(&"_on_export_file_selected", "res://forbidden_bundle")
	await tree.process_frame
	await tree.process_frame
	var busy_after_invalid: bool = bool(tab.get(&"_bundle_op_busy"))

	var dialog_target: String = tmp_dir.path_join("dialog_exported_bundle")
	var expected_dialog_zip: String = dialog_target + ".kgb.zip"
	tab.call(&"_on_export_bundle_pressed", pid)
	if dlg != null:
		dlg.hide()
	tab.call(&"_on_export_file_selected", dialog_target)
	var busy_after_select: bool = bool(tab.get(&"_bundle_op_busy"))
	tab.call(&"_on_export_bundle_pressed", pid)
	var status_lbl: Label = tab.get(&"_status_label") as Label
	var busy_msg_shown: bool = status_lbl != null and not status_lbl.text.is_empty()
	tree.root.remove_child(tab)
	tab.free()
	data_store.call(&"wait_for_bundle_tasks")
	await tree.process_frame
	await tree.process_frame
	var exported_ok: bool = FileAccess.file_exists(expected_dialog_zip)
	if exported_ok:
		DirAccess.remove_absolute(expected_dialog_zip)
	check_fn.call(
		mode_after_press == "bundle" and not busy_before_select and suggested_ok
		and not busy_after_invalid and busy_after_select and busy_msg_shown and exported_ok,
		"ProjectsTab routes bundle export via save dialog, resets on invalid path, and guards busy"
	)


## Verifies default RefBoard copy-to-project, export scrubbing on unchecked refs, and UI warnings.
static func _test_default_ref_board_copy_and_export_warning(
	tree: SceneTree,
	data_store: Node,
	tmp_dir: String,
	check_fn: Callable
) -> void:
	var rb_packed: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	var pt_packed: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if not (rb_packed is PackedScene) or not (pt_packed is PackedScene):
		check_fn.call(false, "Loaded ref_board_tab.tscn and projects_tab.tscn for default copy checks")
		return

	var src_dir: String = tmp_dir.path_join("default_ref_src")
	DirAccess.make_dir_recursive_absolute(src_dir)
	var ext_png1: String = src_dir.path_join("ref_default_1.png")
	var ext_png2: String = src_dir.path_join("ref_external_2.png")
	var ext_mp4: String = src_dir.path_join("ref_default_clip.mp4")
	var tiny_img: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	tiny_img.fill(Color(0.3, 0.6, 0.9, 1.0))
	tiny_img.save_png(ext_png1)
	tiny_img.save_png(ext_png2)
	_write_test_bytes(ext_mp4, PackedByteArray([0, 0, 0, 24, 102, 116, 121, 112]))

	var created_v: Variant = data_store.call(
		&"create_project", "Default Copy Export Test", 3, 3, 4, "Premise", "Chapter 1"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	data_store.call(&"set_active_project", pid)

	var rb_tab: Control = (rb_packed as PackedScene).instantiate() as Control
	tree.root.add_child(rb_tab)
	await tree.process_frame
	var copy_chk: CheckBox = rb_tab.get(&"_copy_local_chk") as CheckBox
	check_fn.call(
		copy_chk != null and copy_chk.button_pressed,
		"RefBoardTab CopyLocalChk is checked by default"
	)

	var ch0_id: String = str(((proj["chapters"] as Array)[0] as Dictionary).get("id", ""))
	var img1_arr: Array[String] = [ext_png1]
	var mp4_arr: Array[String] = [ext_mp4]
	rb_tab.call(&"_add_images_to_chapter", ch0_id, img1_arr, Vector2(40.0, 40.0))
	rb_tab.call(&"_add_media_to_chapter", ch0_id, mp4_arr)
	var loader: Object = rb_tab.get(&"_media_loader") as Object
	var deadline: int = Time.get_ticks_usec() + 10000000
	while loader != null and bool(loader.call(&"has_pending_work")) \
			and Time.get_ticks_usec() < deadline:
		await tree.process_frame
	await tree.process_frame

	var saved_default: Dictionary = data_store.call(&"load_project", pid)
	var def_rb: Dictionary = ((saved_default["chapters"] as Array)[0] as Dictionary)["ref_board"]
	var def_img_path: String = str(((def_rb["images"] as Array)[0] as Dictionary).get("path", ""))
	var def_mp4_path: String = str(((def_rb["media_refs"] as Array)[0] as Dictionary).get("path", ""))
	var expected_prefix: String = "user://projects_media/%s/" % pid
	check_fn.call(
		def_img_path.begins_with(expected_prefix)
		and FileAccess.file_exists(ProjectSettings.globalize_path(def_img_path))
		and def_mp4_path.begins_with(expected_prefix)
		and FileAccess.file_exists(ProjectSettings.globalize_path(def_mp4_path)),
		"Default RefBoardTab ingestion copies added image and media into user://projects_media/<pid>/"
	)

	var clean_zip: String = tmp_dir.path_join("default_copy_clean.kgb.zip")
	var clean_exp: Dictionary = ProjectBundleCls.export_bundle(saved_default, clean_zip)
	var clean_imp: Dictionary = ProjectBundleCls.import_bundle(
		clean_zip, "smoke_def_imp", "user://projects_media"
	)
	var clean_imp_proj: Dictionary = clean_imp.get("project", {})
	var clean_imp_ok: bool = false
	if bool(clean_imp.get("ok", false)) and not clean_imp_proj.is_empty():
		var irb: Dictionary = ((clean_imp_proj["chapters"] as Array)[0] as Dictionary)["ref_board"]
		var i_img: String = str(((irb["images"] as Array)[0] as Dictionary).get("path", ""))
		var i_mp4: String = str(((irb["media_refs"] as Array)[0] as Dictionary).get("path", ""))
		clean_imp_ok = (
			i_img.begins_with("user://projects_media/smoke_def_imp/")
			and FileAccess.file_exists(ProjectSettings.globalize_path(i_img))
			and i_mp4.begins_with("user://projects_media/smoke_def_imp/")
			and FileAccess.file_exists(ProjectSettings.globalize_path(i_mp4))
		)
	check_fn.call(
		bool(clean_exp.get("ok", false))
		and int(clean_exp.get("media_count", -1)) == 2
		and int(clean_exp.get("skipped_media_count", -1)) == 0
		and clean_imp_ok,
		"Default RefBoardTab assets export with skipped_media_count=0 and import intact"
	)

	if copy_chk != null:
		copy_chk.button_pressed = false
	var img2_arr: Array[String] = [ext_png2]
	rb_tab.call(&"_add_images_to_chapter", ch0_id, img2_arr, Vector2(120.0, 40.0))
	await tree.process_frame

	var saved_mixed: Dictionary = data_store.call(&"load_project", pid)
	var mixed_imgs: Array = (
		((saved_mixed["chapters"] as Array)[0] as Dictionary)["ref_board"] as Dictionary
	)["images"]
	var ext_stored: String = (
		str((mixed_imgs[1] as Dictionary).get("path", "")) if mixed_imgs.size() >= 2 else ""
	)
	var mixed_zip: String = tmp_dir.path_join("default_copy_mixed.kgb.zip")
	var mixed_exp: Dictionary = ProjectBundleCls.export_bundle(saved_mixed, mixed_zip)
	var m_manifest: Dictionary = {}
	var m_proj: Dictionary = {}
	var zr: ZIPReader = ZIPReader.new()
	if zr.open(mixed_zip) == OK:
		var mv: Variant = JSON.parse_string(zr.read_file("manifest.json").get_string_from_utf8())
		if mv is Dictionary:
			m_manifest = mv
		var pv: Variant = JSON.parse_string(zr.read_file("project.json").get_string_from_utf8())
		if pv is Dictionary:
			m_proj = pv
		zr.close()
	var scrubbed_ext: bool = false
	if not m_proj.is_empty():
		var e_imgs: Array = (
			((m_proj["chapters"] as Array)[0] as Dictionary)["ref_board"] as Dictionary
		)["images"]
		if e_imgs.size() >= 2:
			var e2: Dictionary = e_imgs[1]
			scrubbed_ext = str(e2.get("path", "")).is_empty() and not bool(e2.get("path_valid", true))
	var reloaded_after_exp: Dictionary = data_store.call(&"load_project", pid)
	var disk_imgs: Array = (
		((reloaded_after_exp["chapters"] as Array)[0] as Dictionary)["ref_board"] as Dictionary
	)["images"]
	var disk_retained: bool = (
		disk_imgs.size() >= 2 and str((disk_imgs[1] as Dictionary).get("path", "")) == ext_png2
	)
	check_fn.call(
		ext_stored == ext_png2
		and bool(mixed_exp.get("ok", false))
		and int(mixed_exp.get("media_count", -1)) == 2
		and int(mixed_exp.get("skipped_media_count", -1)) == 1
		and int(m_manifest.get("skipped_media_count", -1)) == 1
		and scrubbed_ext and disk_retained,
		"Unchecked CopyLocalChk keeps local path on disk, scrubs exported project.json, and reports skipped_media_count=1"
	)

	var prev_lang: String = str(data_store.get(&"language"))
	var pt_tab: Control = (pt_packed as PackedScene).instantiate() as Control
	tree.root.add_child(pt_tab)
	var status_lbl: Label = pt_tab.get(&"_status_label") as Label
	data_store.set(&"language", "en")
	pt_tab.call(
		&"_on_export_bundle_completed",
		{"ok": true, "path": "/tmp/demo.kgb.zip", "media_count": 2, "skipped_media_count": 0}
	)
	var ok_en: String = status_lbl.text if status_lbl != null else ""
	pt_tab.call(
		&"_on_export_bundle_completed",
		{"ok": true, "path": "/tmp/demo.kgb.zip", "media_count": 2, "skipped_media_count": 3}
	)
	var warn_en: String = status_lbl.text if status_lbl != null else ""
	data_store.set(&"language", "ru")
	pt_tab.call(
		&"_on_export_bundle_completed",
		{"ok": true, "path": "/tmp/demo.kgb.zip", "media_count": 2, "skipped_media_count": 3}
	)
	var warn_ru: String = status_lbl.text if status_lbl != null else ""
	data_store.set(&"language", prev_lang)
	check_fn.call(
		ok_en.contains("/tmp/demo.kgb.zip") and not ok_en.contains("Warning")
		and warn_en.contains("/tmp/demo.kgb.zip") and warn_en.contains("3")
		and warn_en.contains("Warning")
		and warn_ru.contains("/tmp/demo.kgb.zip") and warn_ru.contains("3")
		and warn_ru.contains("Предупреждение"),
		"ProjectsTab._on_export_bundle_completed shows localized skipped-media warnings in EN and RU"
	)

	tree.root.remove_child(pt_tab)
	pt_tab.free()
	tree.root.remove_child(rb_tab)
	rb_tab.free()
	ProjectBundleCls.delete_project_media_dir("smoke_def_imp", "user://projects_media")
	data_store.call(&"delete_project", pid)
	if FileAccess.file_exists(clean_zip):
		DirAccess.remove_absolute(clean_zip)
	if FileAccess.file_exists(mixed_zip):
		DirAccess.remove_absolute(mixed_zip)
	ProjectBundleCls._delete_dir_recursive(src_dir)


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


## Verifies Screenplay Markdown and EN/RU One-Page GDD Markdown round-trips via ScriptImporter.
static func _test_markdown_round_trips(check_fn: Callable) -> void:
	var src: Dictionary = ProjectSchemaCls.normalize_project({
		"id": "md_rt_src",
		"schema_version": 2,
		"title": "Harbor Noir",
		"premise": "A detective uncovers a dockside conspiracy.",
		"bible": {
			"world": "Foggy coastal port in 1949.",
			"entities": [
				{
					"id": "ent_c1",
					"type": "character",
					"slug": "bella",
					"display_name": "Bella",
					"is_protagonist": true
				},
				{
					"id": "ent_l1",
					"type": "location",
					"slug": "docks",
					"display_name": "Harbor Docks"
				}
			],
			"propp_archetypes": {"hero": "ent_c1"}
		},
		"script": {
			"title_page": {
				"title": "Harbor Noir",
				"credit": "Written by",
				"author": "Jane Doe",
				"draft_date": "2026-05-01"
			},
			"beat_scripts": {
				"ch_1::b_1": "INT. DOCK - NIGHT\n\nBELLA\nWatch the gate.",
				"ch_1::b_2": "EXT. PIER - NIGHT\n\nA foghorn echoes."
			}
		},
		"chapters": [
			{
				"id": "ch_1",
				"chapter_num": 1,
				"title": "Chapter 1 - Docks",
				"mission": "Infiltrate the harbor",
				"story_text": "Fog rolls over the pier.\nBella slips past the sentry.",
				"propp": {
					"formula_string": "A B C",
					"moves": [
						{
							"label": "Move 1",
							"tokens": [{"raw": "A", "name": "Villainy", "repeat": 1}]
						}
					]
				},
				"matrix": {
					"act_count": 3,
					"cols_per_act": 3,
					"rows": 4,
					"cells": {
						"a0_r0_c0": {
							"beat_uid": "b_1",
							"seq_code": "0100",
							"custom_title": "Dock Arrival",
							"beat_ids": [1],
							"synopsis": "Bella arrives at the misty docks.\nShe spots a guard.",
							"notes": "",
							"entity_tags": {
								"character_ids": ["ent_c1"],
								"location_ids": ["ent_l1"],
								"item_ids": [],
								"enemy_ids": []
							}
						},
						"a1_r0_c0": {
							"beat_uid": "b_2",
							"seq_code": "0200",
							"custom_title": "Pier Watch",
							"beat_ids": [2],
							"synopsis": "",
							"notes": "",
							"entity_tags": {
								"character_ids": ["ent_c1"],
								"location_ids": [],
								"item_ids": [],
								"enemy_ids": []
							}
						}
					}
				}
			},
			{
				"id": "ch_2",
				"chapter_num": 2,
				"title": "Chapter 2 - Warehouse",
				"mission": "Escape before dawn",
				"matrix": {
					"act_count": 3,
					"cols_per_act": 3,
					"rows": 4,
					"cells": {}
				}
			}
		]
	})

	var expected_syn: String = "Bella arrives at the misty docks.\nShe spots a guard."
	var expected_story: String = "Fog rolls over the pier.\nBella slips past the sentry."

	# 1. ScreenplayModel.export_project_markdown round-trip.
	var sp_md: String = ScreenplayModelCls.export_project_markdown(src, "", "en")
	var sp_imp: Dictionary = ScriptImporterCls.parse_markdown(sp_md, "Fallback")
	var sp_tp: Dictionary = (sp_imp.get("script", {}) as Dictionary).get("title_page", {})
	var sp_bs: Dictionary = (sp_imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var sp_chs: Array = sp_imp.get("chapters", [])
	var sp_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(sp_imp, "")
	var sp_b0: Dictionary = sp_beats[0] if sp_beats.size() > 0 else {}
	var sp_b1: Dictionary = sp_beats[1] if sp_beats.size() > 1 else {}
	var sp_k0: String = ProjectSchemaCls.make_script_key(
		str(sp_b0.get("chapter_id", "")), str(sp_b0.get("beat_uid", ""))
	)
	var sp_k1: String = ProjectSchemaCls.make_script_key(
		str(sp_b1.get("chapter_id", "")), str(sp_b1.get("beat_uid", ""))
	)
	var sp_s0: String = str(sp_bs.get(sp_k0, ""))
	var sp_s1: String = str(sp_bs.get(sp_k1, ""))
	check_fn.call(
		str(sp_imp.get("title", "")) == "Harbor Noir"
		and str(sp_tp.get("credit", "")) == "Written by"
		and str(sp_tp.get("author", "")) == "Jane Doe"
		and str(sp_tp.get("draft_date", "")) == "2026-05-01"
		and sp_chs.size() == 1
		and sp_beats.size() == 2
		and str(sp_b0.get("seq_code", "")) == "0100"
		and str(sp_b0.get("synopsis", "")) == expected_syn
		and sp_s0 == "INT. DOCK - NIGHT\n\nBELLA\nWatch the gate."
		and not sp_s0.contains("# character:")
		and not sp_s0.contains("She spots a guard.")
		and str(sp_b1.get("seq_code", "")) == "0200"
		and str(sp_b1.get("synopsis", "")) == ""
		and sp_s1 == "EXT. PIER - NIGHT\n\nA foghorn echoes.",
		"ScriptImporter.parse_markdown round-trips export_project_markdown with split fields"
	)

	# 1b. Synopsis-only beat edge case (no fenced script block).
	var syn_only_md: String = "# Solo Synopsis\n\n## Chapter 1\n\n### SEQ. 0100 — Quiet Beat\n" \
		+ "# character:bella\n\n> Line one.\n> Line two.\n"
	var syn_imp: Dictionary = ScriptImporterCls.parse_markdown(syn_only_md, "Fallback")
	var syn_bs: Dictionary = (syn_imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var syn_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(syn_imp, "")
	check_fn.call(
		syn_beats.size() == 1
		and str(syn_beats[0].get("seq_code", "")) == "0100"
		and str(syn_beats[0].get("synopsis", "")) == "Line one.\nLine two."
		and syn_bs.is_empty(),
		"ScriptImporter.parse_markdown keeps synopsis-only beats out of beat_scripts"
	)

	# 2. English One-Page GDD Markdown round-trip.
	var gdd_en: String = ProjectSchemaCls.format_one_page_gdd_markdown(src, "en")
	var en_imp: Dictionary = ScriptImporterCls.parse_markdown(gdd_en, "Fallback")
	var en_chs: Array = en_imp.get("chapters", [])
	var en_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(en_imp, "")
	var en_bs: Dictionary = (en_imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var en_ch0: Dictionary = en_chs[0] as Dictionary if en_chs.size() > 0 else {}
	var en_ch1: Dictionary = en_chs[1] as Dictionary if en_chs.size() > 1 else {}
	check_fn.call(
		str(en_imp.get("title", "")) == "Harbor Noir"
		and str(en_imp.get("premise", "")) == "A detective uncovers a dockside conspiracy."
		and en_chs.size() == 2
		and str(en_ch0.get("title", "")) == "Chapter 1 - Docks"
		and str(en_ch0.get("mission", "")) == "Infiltrate the harbor"
		and str(en_ch0.get("story_text", "")) == expected_story
		and str(en_ch1.get("title", "")) == "Chapter 2 - Warehouse"
		and str(en_ch1.get("mission", "")) == "Escape before dawn"
		and en_beats.size() == 2
		and str(en_beats[0].get("seq_code", "")) == "0100"
		and int(en_beats[0].get("act", -1)) == 0
		and str(en_beats[0].get("synopsis", "")) == expected_syn
		and str(en_beats[1].get("seq_code", "")) == "0200"
		and int(en_beats[1].get("act", -1)) == 1
		and en_bs.is_empty(),
		"ScriptImporter.parse_markdown round-trips EN One-Page GDD Markdown with acts and metadata"
	)

	# 3. Russian One-Page GDD Markdown round-trip.
	var gdd_ru: String = ProjectSchemaCls.format_one_page_gdd_markdown(src, "ru")
	var ru_imp: Dictionary = ScriptImporterCls.parse_markdown(gdd_ru, "Fallback")
	var ru_chs: Array = ru_imp.get("chapters", [])
	var ru_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(ru_imp, "")
	var ru_bs: Dictionary = (ru_imp.get("script", {}) as Dictionary).get("beat_scripts", {})
	var ru_ch0: Dictionary = ru_chs[0] as Dictionary if ru_chs.size() > 0 else {}
	var ru_ch1: Dictionary = ru_chs[1] as Dictionary if ru_chs.size() > 1 else {}
	check_fn.call(
		str(ru_imp.get("title", "")) == "Harbor Noir"
		and str(ru_imp.get("premise", "")) == "A detective uncovers a dockside conspiracy."
		and ru_chs.size() == 2
		and str(ru_ch0.get("mission", "")) == "Infiltrate the harbor"
		and str(ru_ch0.get("story_text", "")) == expected_story
		and str(ru_ch1.get("mission", "")) == "Escape before dawn"
		and ru_beats.size() == 2
		and str(ru_beats[0].get("seq_code", "")) == "0100"
		and int(ru_beats[0].get("act", -1)) == 0
		and str(ru_beats[1].get("seq_code", "")) == "0200"
		and int(ru_beats[1].get("act", -1)) == 1
		and ru_bs.is_empty(),
		"ScriptImporter.parse_markdown round-trips RU One-Page GDD Markdown with acts and metadata"
	)


## Verifies multi-line/custom title pages, 3-act placement, act headers, entity tags, and synopses.
static func _test_fountain_importer_enhancements(check_fn: Callable) -> void:
	# 1. Multi-line title-page continuations, extended keys, custom keys, and round-trip export.
	var tp_fountain: String = "\n".join([
		"Title: Cold Harbor",
		"Credit: Written by",
		"Author:",
		"   Jane Doe",
		"   John Smith",
		"Source: Original dossier",
		"Notes: Shooting draft",
		"   Rev 2",
		"Contact:",
		"\t123 Pier Ave",
		"\tSuite 4",
		"Copyright: 2026 Noir",
		"Revision: Blue Draft",
		"Production Code: KGB-42",
		"",
		"# Chapter 1 - Harbor",
		"",
		"SEQ. 0100 — Arrival",
		"# character:bella # location:docks",
		"[[Entities: Bella, Docks]]",
		"= Bella sneaks past the harbor sentry.",
		"",
		"INT. DOCK - NIGHT",
		"",
		"Rain lashes the pilings.",
		"",
		"SEQ. 0200",
		"",
		"EXT. PIER - DAWN",
		"",
		"Fog lifts over the water."
	])
	var tp_proj: Dictionary = ScriptImporterCls.parse_fountain(tp_fountain, "Fallback")
	var tp_dict: Dictionary = (tp_proj.get("script", {}) as Dictionary).get("title_page", {})
	var tp_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(tp_proj, "")
	var tp_scripts: Dictionary = (tp_proj.get("script", {}) as Dictionary).get("beat_scripts", {})
	var b0_key: String = ProjectSchemaCls.make_script_key(
		str(tp_beats[0].get("chapter_id", "")), str(tp_beats[0].get("beat_uid", ""))
	) if tp_beats.size() >= 1 else ""
	var b1_key: String = ProjectSchemaCls.make_script_key(
		str(tp_beats[1].get("chapter_id", "")), str(tp_beats[1].get("beat_uid", ""))
	) if tp_beats.size() >= 2 else ""
	var b0_body: String = str(tp_scripts.get(b0_key, ""))
	check_fn.call(
		str(tp_dict.get("title", "")) == "Cold Harbor"
		and str(tp_dict.get("author", "")) == "Jane Doe\nJohn Smith"
		and str(tp_dict.get("source", "")) == "Original dossier"
		and str(tp_dict.get("notes", "")) == "Shooting draft\nRev 2"
		and str(tp_dict.get("contact", "")) == "123 Pier Ave\nSuite 4"
		and str(tp_dict.get("copyright", "")) == "2026 Noir"
		and str(tp_dict.get("revision", "")) == "Blue Draft"
		and str(tp_dict.get("production_code", "")) == "KGB-42"
		and not b0_body.contains("Blue Draft") and not b0_body.contains("Jane Doe"),
		"ScriptImporter parses multi-line and custom Fountain title-page keys without leaking"
	)

	var rt_txt: String = ScreenplayModelCls.export_project_fountain(tp_proj, "", "en")
	var rt_proj: Dictionary = ScriptImporterCls.parse_fountain(rt_txt, "Fallback")
	var rt_tp: Dictionary = (rt_proj.get("script", {}) as Dictionary).get("title_page", {})
	check_fn.call(
		str(rt_tp.get("author", "")) == "Jane Doe\nJohn Smith"
		and str(rt_tp.get("contact", "")) == "123 Pier Ave\nSuite 4"
		and str(rt_tp.get("revision", "")) == "Blue Draft"
		and str(rt_tp.get("production_code", "")) == "KGB-42",
		"Fountain title-page multi-line and custom keys round-trip through export and import"
	)

	check_fn.call(
		(tp_proj.get("chapters", []) as Array).size() == 1
		and tp_beats.size() == 2
		and not b0_body.contains("# character:bella")
		and not b0_body.contains("[[Entities:")
		and str(tp_beats[0].get("synopsis", "")) == "Bella sneaks past the harbor sentry."
		and str(tp_beats[0].get("notes", "")).is_empty()
		and b0_body.contains("INT. DOCK - NIGHT")
		and str(tp_beats[1].get("synopsis", "")).is_empty()
		and str(tp_beats[1].get("notes", "")).is_empty()
		and str(tp_beats[1].get("custom_title", "")) == "Beat 2"
		and str(tp_scripts.get(b1_key, "")).contains("EXT. PIER - DAWN"),
		"ScriptImporter strips entity tags, extracts = synopsis, clears notes, sets fallback title"
	)

	# 2. Scene heading or transition with colon at line 0 must not be mistaken for title-page keys.
	var colon_scene: String = "INT. OFFICE: DESK - NIGHT\n\nA lamp flickers.\n"
	var colon_proj: Dictionary = ScriptImporterCls.parse_fountain(colon_scene, "ColonFallback")
	var colon_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(colon_proj, "")
	var colon_scripts: Dictionary = (
		colon_proj.get("script", {}) as Dictionary
	).get("beat_scripts", {})
	var colon_key: String = ProjectSchemaCls.make_script_key(
		str(colon_beats[0].get("chapter_id", "")), str(colon_beats[0].get("beat_uid", ""))
	) if not colon_beats.is_empty() else ""
	var fade_in_script: String = "FADE IN:\n\nEXT. STREET - DAY\n\nCars pass.\n"
	var fade_proj: Dictionary = ScriptImporterCls.parse_fountain(fade_in_script, "FadeFallback")
	var fade_tp: Dictionary = (fade_proj.get("script", {}) as Dictionary).get("title_page", {})
	check_fn.call(
		str(colon_proj.get("title", "")) == "ColonFallback"
		and colon_beats.size() == 1
		and str(colon_scripts.get(colon_key, "")).contains("INT. OFFICE: DESK - NIGHT")
		and str(fade_proj.get("title", "")) == "FadeFallback"
		and not fade_tp.has("fade_in"),
		"Line-0 scene headings and transitions containing colons are not parsed as title-page keys"
	)

	# 3. Balanced 3-act distribution without act headers (6 beats -> 2/2/2, <3 beats -> order).
	var six_lines: Array[String] = ["Title: Balanced Six", ""]
	for i: int in range(1, 7):
		six_lines.append("INT. ROOM %d - NIGHT" % i)
		six_lines.append("Action %d." % i)
		six_lines.append("")
	var six_proj: Dictionary = ScriptImporterCls.parse_fountain("\n".join(six_lines), "Fallback")
	var six_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(six_proj, "")
	var six_acts: Array[int] = [0, 0, 0]
	for sb: Dictionary in six_beats:
		var ai: int = int(sb.get("act", -1))
		if ai >= 0 and ai < 3:
			six_acts[ai] += 1
	var two_proj: Dictionary = ScriptImporterCls.parse_fountain(
		"INT. A - DAY\n\nOne.\n\nINT. B - NIGHT\n\nTwo.\n", "TwoBeats"
	)
	var two_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(two_proj, "")
	check_fn.call(
		six_beats.size() == 6 and six_acts == [2, 2, 2]
		and (two_proj.get("chapters", []) as Array).size() == 1
		and two_beats.size() == 2
		and int(two_beats[0].get("act", -1)) == 0
		and int(two_beats[1].get("act", -1)) == 1,
		"ScriptImporter balances unmarked chapters across Acts 1-3 and handles <3 beats cleanly"
	)

	# 4. Explicit # Act headings and row expansion for >12 beats in a single act.
	var act_lines: Array[String] = ["Title: Explicit Acts", "", "# Chapter 1 - Operations", "# Act 1"]
	for j: int in range(1, 15):
		act_lines.append("INT. CELL %d - NIGHT" % j)
		act_lines.append("Beat %d." % j)
		act_lines.append("")
	act_lines.append("# Act II - Escalation")
	act_lines.append("EXT. ROOF - NIGHT")
	act_lines.append("Midpoint.")
	act_lines.append("")
	act_lines.append("# Act 3 - Finale")
	act_lines.append("INT. VAULT - DAWN")
	act_lines.append("Resolution.")
	var act_proj: Dictionary = ScriptImporterCls.parse_fountain("\n".join(act_lines), "Fallback")
	var act_chapters: Array = act_proj.get("chapters", [])
	var act_ch0: Dictionary = act_chapters[0] if not act_chapters.is_empty() else {}
	var act_rows: int = int((act_ch0.get("matrix", {}) as Dictionary).get("rows", 0))
	var act_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(act_proj, "")
	var act_counts: Array[int] = [0, 0, 0]
	for ab: Dictionary in act_beats:
		var a_i: int = int(ab.get("act", -1))
		if a_i >= 0 and a_i < 3:
			act_counts[a_i] += 1
	check_fn.call(
		act_chapters.size() == 1
		and act_beats.size() == 16
		and act_counts == [14, 1, 1]
		and act_rows == 5,
		"ScriptImporter respects explicit # Act headers and expands rows for >12 beats per act"
	)


## Verifies ProjectMediaInventory, One-Page GDD Markdown export/round-trip, bundle reference_art,
## duplication remapping, and standalone JSON export/import path sanitization.
static func _test_project_media_inventory_and_portability(
	data_store: Node,
	check_fn: Callable
) -> void:
	# 1. Unified path classification & schema normalization for reference_art.
	var created_v: Variant = data_store.call(
		&"create_project", "Portability Slice", 3, 3, 4,
		"A lone courier crosses a frozen relay.", "Chapter 1 - Crossing"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var pid: String = str(proj.get("id", ""))
	var other_v: Variant = data_store.call(
		&"create_project", "Foreign Project", 3, 3, 4, "Foreign", "Chapter 1"
	)
	var other_proj: Dictionary = other_v if other_v is Dictionary else {}
	var other_pid: String = str(other_proj.get("id", ""))

	var media_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % pid)
	var other_dir: String = ProjectSettings.globalize_path("user://projects_media/%s" % other_pid)
	DirAccess.make_dir_recursive_absolute(media_dir)
	DirAccess.make_dir_recursive_absolute(other_dir)

	var png_hdr: PackedByteArray = PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10])
	var mp4_hdr: PackedByteArray = PackedByteArray([0, 0, 0, 24, 102, 116, 121, 112])
	var in_proj_art_virt: String = "user://projects_media/%s/concept_art.png" % pid
	var in_proj_rb_virt: String = "user://projects_media/%s/board_shot.png" % pid
	var in_proj_clip_virt: String = "user://projects_media/%s/board_clip.mp4" % pid
	var foreign_art_virt: String = "user://projects_media/%s/foreign_art.png" % other_pid
	var outside_host_abs: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_host_concept.png"
	)
	DirAccess.make_dir_recursive_absolute(outside_host_abs.get_base_dir())
	_write_test_bytes(ProjectSettings.globalize_path(in_proj_art_virt), png_hdr)
	_write_test_bytes(ProjectSettings.globalize_path(in_proj_rb_virt), png_hdr)
	_write_test_bytes(ProjectSettings.globalize_path(in_proj_clip_virt), mp4_hdr)
	_write_test_bytes(ProjectSettings.globalize_path(foreign_art_virt), png_hdr)
	_write_test_bytes(outside_host_abs, png_hdr)

	var web_url: String = "https://example.com/art/relay_tower.png"
	var http_url: String = "http://example.org/moodboard"
	var invalid_ref: String = "javascript:alert(1)"

	var cls_web: Dictionary = ProjectMediaInventoryCls.classify_media_path(
		web_url, SafeLauncherCls.IMAGE_EXTS, true, pid, false
	)
	var cls_web_disallowed: Dictionary = ProjectMediaInventoryCls.classify_media_path(
		web_url, SafeLauncherCls.IMAGE_EXTS, false, pid, false
	)
	var cls_in_proj: Dictionary = ProjectMediaInventoryCls.classify_media_path(
		in_proj_art_virt, SafeLauncherCls.IMAGE_EXTS, true, pid, true
	)
	var cls_foreign: Dictionary = ProjectMediaInventoryCls.classify_media_path(
		foreign_art_virt, SafeLauncherCls.IMAGE_EXTS, true, pid, true
	)
	var cls_host: Dictionary = ProjectMediaInventoryCls.classify_media_path(
		outside_host_abs, SafeLauncherCls.IMAGE_EXTS, true, pid, true
	)
	var cls_invalid: Dictionary = ProjectMediaInventoryCls.classify_media_path(
		invalid_ref, SafeLauncherCls.IMAGE_EXTS, true, pid, false
	)
	check_fn.call(
		str(cls_web.get("kind", "")) == ProjectMediaInventoryCls.KIND_WEB_URL
		and bool(cls_web.get("valid", false))
		and str(cls_web_disallowed.get("kind", "")) == ProjectMediaInventoryCls.KIND_INVALID
		and str(cls_in_proj.get("kind", "")) == ProjectMediaInventoryCls.KIND_IN_PROJECT_MEDIA
		and str(cls_foreign.get("kind", "")) == ProjectMediaInventoryCls.KIND_EXTERNAL_HOST_PATH
		and str(cls_host.get("kind", "")) == ProjectMediaInventoryCls.KIND_EXTERNAL_HOST_PATH
		and str(cls_invalid.get("kind", "")) == ProjectMediaInventoryCls.KIND_INVALID
		and not bool(cls_invalid.get("valid", true)),
		"ProjectMediaInventory classifies web URLs, in-project, host, foreign, and invalid paths"
	)

	# 2. Populate one_page_gdd + ref_board + chapter beat, verify normalization & Markdown export.
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var rb0: Dictionary = ch0["ref_board"]
	rb0["images"] = [
		{"id": "rb_ok", "path": in_proj_rb_virt, "label": "board_shot.png"},
		{"id": "rb_host", "path": outside_host_abs, "label": "host_shot.png"}
	]
	rb0["media_refs"] = [
		{"id": "rb_clip", "path": in_proj_clip_virt, "label": "board_clip.mp4"}
	]
	var cells0: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells0["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Frozen Bridge",
		"beat_ids": [1], "synopsis": "Courier tests the ice.", "notes": ""
	}
	proj["one_page_gdd"] = {
		"orientation": "wide",
		"meta": {
			"game_name": "Relay Zero",
			"release_date": "Q4 2026",
			"genre": "Tactical Stealth",
			"art_style": "Brutalist Watercolor",
			"platform": "PC / Steam",
			"price_scope": "$19.99 / 4h slice",
			"tagline": "Every signal costs heat."
		},
		"executive_pitch": "Cross a frozen relay station before the storm hits.",
		"usps": "Thermal stealth and magnetic grapple traversal.",
		"core_loop": "Scout -> Reroute power -> Slip past sentries -> Warm up.",
		"mechanics_tools": "Thermal flare, magnetic tether, signal jammer.",
		"locations_flow": "Dockyard -> Substation -> Spire.",
		"encounters_boss": "Patrol drones and the Warden Sentinel.",
		"story_beats": "Arrival, betrayal on comms, final broadcast.",
		"objectives_agency": "Ghost, sabotage, or overload the grid.",
		"presentation_scope": "Crisp silhouettes with diegetic frost HUD.",
		"reference_art": [
			{"title": "Local Concept", "path_or_url": in_proj_art_virt},
			{"title": "Online Moodboard", "path_or_url": web_url},
			{"title": "HTTP Ref", "path_or_url": http_url},
			{"title": "Host Leak", "path_or_url": outside_host_abs},
			{"title": "Bad Scheme", "path_or_url": invalid_ref}
		]
	}
	var norm_proj: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var inv_entries: Array[Dictionary] = ProjectMediaInventoryCls.iter_media_entries(norm_proj)
	var norm_art: Array = (norm_proj["one_page_gdd"] as Dictionary)["reference_art"]
	check_fn.call(
		inv_entries.size() == 8
		and norm_art.size() == 5
		and bool((norm_art[0] as Dictionary).get("path_valid", false))
		and str((norm_art[1] as Dictionary).get("path_or_url", "")) == web_url
		and bool((norm_art[1] as Dictionary).get("path_valid", false))
		and str((norm_art[2] as Dictionary).get("path_or_url", "")) == http_url
		and bool((norm_art[2] as Dictionary).get("path_valid", false))
		and bool((norm_art[3] as Dictionary).get("path_valid", false))
		and not bool((norm_art[4] as Dictionary).get("path_valid", true)),
		"ProjectSchema._normalize_one_page_gdd validates reference_art and keeps valid web URLs"
	)

	var md_en: String = ProjectSchemaCls.format_one_page_gdd_markdown(norm_proj, "en")
	var md_ru: String = ProjectSchemaCls.format_one_page_gdd_markdown(norm_proj, "ru")
	var en_has_all: bool = (
		md_en.contains("## One-Page GDD")
		and md_en.contains("### Metadata")
		and md_en.contains("**Game Name**: Relay Zero")
		and md_en.contains("**Genre**: Tactical Stealth")
		and md_en.contains("**Tagline**: Every signal costs heat.")
		and md_en.contains("### Executive Pitch")
		and md_en.contains("### Unique Selling Points (USPs)")
		and md_en.contains("### Core Gameplay Loop")
		and md_en.contains("### Mechanics & Tools")
		and md_en.contains("### Locations & Spatial Flow")
		and md_en.contains("### Encounters & Boss")
		and md_en.contains("### Story & Beats")
		and md_en.contains("### Objectives & Player Agency")
		and md_en.contains("### Presentation & Scope")
		and md_en.contains("### Reference Art")
		and md_en.contains("**Online Moodboard**: %s" % web_url)
	)
	var ru_has_all: bool = (
		md_ru.contains("## Одностраничный GDD")
		and md_ru.contains("### Метаданные")
		and md_ru.contains("**Название игры**: Relay Zero")
		and md_ru.contains("**Жанр**: Tactical Stealth")
		and md_ru.contains("### Краткий питч")
		and md_ru.contains("### Уникальные особенности (USP)")
		and md_ru.contains("### Базовый игровой цикл")
		and md_ru.contains("### Механики и инструменты")
		and md_ru.contains("### Локации и поток пространства")
		and md_ru.contains("### Столкновения и босс")
		and md_ru.contains("### Сюжет и биты")
		and md_ru.contains("### Цели и свобода игрока")
		and md_ru.contains("### Презентация и рамки скоупа")
		and md_ru.contains("### Референс-арт")
	)
	var partial_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"partial_gdd", "Partial Slice", "Chapter 1"
	)
	(partial_proj["one_page_gdd"] as Dictionary)["core_loop"] = "Move -> Act -> Repeat."
	var md_partial: String = ProjectSchemaCls.format_one_page_gdd_markdown(partial_proj, "en")
	var partial_clean: bool = (
		md_partial.contains("## One-Page GDD")
		and md_partial.contains("### Core Gameplay Loop")
		and not md_partial.contains("### Metadata")
		and not md_partial.contains("### Executive Pitch")
		and not md_partial.contains("### Reference Art")
	)
	check_fn.call(
		en_has_all and ru_has_all and partial_clean,
		"format_one_page_gdd_markdown emits EN/RU metadata, 9 sections, and reference_art cleanly"
	)

	var rt_en: Dictionary = ScriptImporterCls.parse_markdown(md_en, "Fallback")
	var rt_ru: Dictionary = ScriptImporterCls.parse_markdown(md_ru, "Fallback")
	var rt_en_chs: Array = rt_en.get("chapters", [])
	var rt_ru_chs: Array = rt_ru.get("chapters", [])
	var rt_en_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(rt_en, "")
	var rt_ru_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(rt_ru, "")
	check_fn.call(
		rt_en_chs.size() == 1
		and str((rt_en_chs[0] as Dictionary).get("title", "")) == "Chapter 1 - Crossing"
		and str(rt_en.get("premise", "")) == "A lone courier crosses a frozen relay."
		and rt_en_beats.size() == 1
		and str(rt_en_beats[0].get("seq_code", "")) == "0100"
		and rt_ru_chs.size() == 1
		and str((rt_ru_chs[0] as Dictionary).get("title", "")) == "Chapter 1 - Crossing"
		and str(rt_ru.get("premise", "")) == "A lone courier crosses a frozen relay."
		and rt_ru_beats.size() == 1
		and str(rt_ru_beats[0].get("seq_code", "")) == "0100",
		"ScriptImporter.parse_markdown round-trips full EN/RU One-Page GDD without bogus chapters"
	)

	# 3. Save project, duplicate it, and export/import .kgb.zip bundle with reference_art.
	data_store.call(&"save_project", pid, norm_proj)
	var dup_v: Variant = data_store.call(&"duplicate_project", pid)
	var dup: Dictionary = dup_v if dup_v is Dictionary else {}
	var dup_id: String = str(dup.get("id", ""))
	var dup_art: Array = (dup.get("one_page_gdd", {}) as Dictionary).get("reference_art", [])
	var dup_art0_path: String = (
		str((dup_art[0] as Dictionary).get("path_or_url", "")) if dup_art.size() > 0 else ""
	)
	var dup_art1_path: String = (
		str((dup_art[1] as Dictionary).get("path_or_url", "")) if dup_art.size() > 1 else ""
	)
	check_fn.call(
		not dup_id.is_empty()
		and dup_art0_path == "user://projects_media/%s/concept_art.png" % dup_id
		and FileAccess.file_exists(ProjectSettings.globalize_path(dup_art0_path))
		and dup_art1_path == web_url,
		"duplicate_project remaps local one_page_gdd.reference_art and preserves web URLs"
	)

	var bundle_zip: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_portability_bundle.kgb.zip"
	)
	var exp_res: Dictionary = ProjectBundleCls.export_bundle(
		data_store.call(&"load_project", pid), bundle_zip
	)
	var packed_files: Array[String] = []
	var bundle_proj_json: Dictionary = {}
	var zr: ZIPReader = ZIPReader.new()
	if zr.open(bundle_zip) == OK:
		for f: String in zr.get_files():
			if f.begins_with("media/") and not f.ends_with("/"):
				packed_files.append(f)
		var pj_v: Variant = JSON.parse_string(zr.read_file("project.json").get_string_from_utf8())
		if pj_v is Dictionary:
			bundle_proj_json = pj_v
		zr.close()
	var b_art: Array = (
		bundle_proj_json.get("one_page_gdd", {}) as Dictionary
	).get("reference_art", [])
	check_fn.call(
		bool(exp_res.get("ok", false))
		and int(exp_res.get("media_count", -1)) == 3
		and int(exp_res.get("skipped_media_count", -1)) == 3
		and packed_files.has("media/concept_art.png")
		and packed_files.has("media/board_shot.png")
		and packed_files.has("media/board_clip.mp4")
		and b_art.size() == 5
		and str((b_art[0] as Dictionary).get("path_or_url", "")) == "media/concept_art.png"
		and str((b_art[1] as Dictionary).get("path_or_url", "")) == web_url
		and str((b_art[2] as Dictionary).get("path_or_url", "")) == http_url
		and str((b_art[3] as Dictionary).get("path_or_url", "")).is_empty()
		and not bool((b_art[3] as Dictionary).get("path_valid", true))
		and str((b_art[4] as Dictionary).get("path_or_url", "")).is_empty()
		and not bool((b_art[4] as Dictionary).get("path_valid", true)),
		"ProjectBundle.export_bundle packs local reference_art, scrubs host/bad paths, keeps URLs"
	)

	var b_imp: Dictionary = ProjectBundleCls.import_bundle(
		bundle_zip, "smoke_port_imp", "user://projects_media"
	)
	var b_imp_proj: Dictionary = b_imp.get("project", {})
	var b_imp_art: Array = (
		b_imp_proj.get("one_page_gdd", {}) as Dictionary
	).get("reference_art", [])
	check_fn.call(
		bool(b_imp.get("ok", false))
		and int(b_imp.get("media_count", 0)) == 3
		and b_imp_art.size() == 5
		and str((b_imp_art[0] as Dictionary).get("path_or_url", ""))
		== "user://projects_media/smoke_port_imp/concept_art.png"
		and FileAccess.file_exists(
			ProjectSettings.globalize_path("user://projects_media/smoke_port_imp/concept_art.png")
		)
		and str((b_imp_art[1] as Dictionary).get("path_or_url", "")) == web_url
		and bool((b_imp_art[1] as Dictionary).get("path_valid", false))
		and str((b_imp_art[3] as Dictionary).get("path_or_url", "")).is_empty(),
		"ProjectBundle.import_bundle remaps local reference_art and preserves web URLs"
	)

	# 3b. Crafted bundle with unbundled local reference_art path is cleared on import.
	var unbundled_zip: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_unbundled_ref_art.kgb.zip"
	)
	var crafted_proj: Dictionary = ProjectSchemaCls.create_game_project(
		"crafted_old_id", "Crafted Art Bundle", "Chapter 1"
	)
	(crafted_proj["one_page_gdd"] as Dictionary)["reference_art"] = [
		{
			"title": "Unbundled Local",
			"path_or_url": "user://projects_media/crafted_old_id/missing.png"
		},
		{"title": "Host Path", "path_or_url": outside_host_abs},
		{"title": "Web Art", "path_or_url": web_url}
	]
	_write_test_bundle(unbundled_zip, crafted_proj, {})
	var unb_imp: Dictionary = ProjectBundleCls.import_bundle(
		unbundled_zip, "smoke_unb_imp", "user://projects_media"
	)
	var unb_art: Array = (
		(unb_imp.get("project", {}) as Dictionary).get("one_page_gdd", {}) as Dictionary
	).get("reference_art", [])
	check_fn.call(
		bool(unb_imp.get("ok", false))
		and unb_art.size() == 3
		and str((unb_art[0] as Dictionary).get("path_or_url", "")).is_empty()
		and not bool((unb_art[0] as Dictionary).get("path_valid", true))
		and str((unb_art[1] as Dictionary).get("path_or_url", "")).is_empty()
		and str((unb_art[2] as Dictionary).get("path_or_url", "")) == web_url
		and bool((unb_art[2] as Dictionary).get("path_valid", false)),
		"ProjectBundle.import_bundle clears unbundled local reference_art paths and keeps web URLs"
	)

	# 4. Standalone JSON export and import strip local/host paths while keeping web URLs.
	var json_exp_path: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_portability_export.json"
	)
	var written_json_path: String = str(data_store.call(&"export_project_json", pid, json_exp_path))
	var raw_json_txt: String = (
		FileAccess.get_file_as_string(json_exp_path)
		if FileAccess.file_exists(json_exp_path) else ""
	)
	var parsed_exp_v: Variant = JSON.parse_string(raw_json_txt)
	var parsed_exp: Dictionary = parsed_exp_v if parsed_exp_v is Dictionary else {}
	var exp_rb: Dictionary = (
		((parsed_exp.get("chapters", []) as Array)[0] as Dictionary).get("ref_board", {})
		if not parsed_exp.is_empty() else {}
	)
	var exp_art: Array = (
		(parsed_exp.get("one_page_gdd", {}) as Dictionary).get("reference_art", [])
		if not parsed_exp.is_empty() else []
	)
	var live_after_exp: Dictionary = data_store.call(&"load_project", pid)
	var live_art_after: Array = (
		(live_after_exp.get("one_page_gdd", {}) as Dictionary).get("reference_art", [])
	)
	var exp_meds: Array = exp_rb.get("media_refs", [])
	check_fn.call(
		written_json_path == json_exp_path
		and not raw_json_txt.contains("user://projects_media/")
		and not raw_json_txt.contains(outside_host_abs)
		and str(((exp_rb.get("images", []) as Array)[0] as Dictionary).get("path", "")).is_empty()
		and str((exp_meds[0] as Dictionary).get("path", "")).is_empty()
		and str((exp_art[0] as Dictionary).get("path_or_url", "")).is_empty()
		and str((exp_art[1] as Dictionary).get("path_or_url", "")) == web_url
		and str((exp_art[2] as Dictionary).get("path_or_url", "")) == http_url
		and str((exp_art[3] as Dictionary).get("path_or_url", "")).is_empty()
		and str((live_art_after[0] as Dictionary).get("path_or_url", "")) == in_proj_art_virt,
		"DataStore.export_project_json scrubs local/host paths, keeps web URLs, leaves disk intact"
	)

	var dirty_json_path: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_dirty_import.json"
	)
	_write_test_bytes(dirty_json_path, JSON.stringify(norm_proj, "\t").to_utf8_buffer())
	var dirty_imp_v: Variant = data_store.call(&"import_project_json", dirty_json_path)
	var dirty_imp: Dictionary = dirty_imp_v if dirty_imp_v is Dictionary else {}
	var dirty_imp_id: String = str(dirty_imp.get("id", ""))
	var dirty_rb: Dictionary = (
		((dirty_imp.get("chapters", []) as Array)[0] as Dictionary).get("ref_board", {})
		if not dirty_imp.is_empty() else {}
	)
	var dirty_art: Array = (
		(dirty_imp.get("one_page_gdd", {}) as Dictionary).get("reference_art", [])
		if not dirty_imp.is_empty() else []
	)
	var dirty_meds: Array = dirty_rb.get("media_refs", [])
	check_fn.call(
		not dirty_imp_id.is_empty()
		and dirty_imp_id != pid
		and str(((dirty_rb.get("images", []) as Array)[0] as Dictionary).get("path", "")).is_empty()
		and str(((dirty_rb.get("images", []) as Array)[1] as Dictionary).get("path", "")).is_empty()
		and str((dirty_meds[0] as Dictionary).get("path", "")).is_empty()
		and str((dirty_art[0] as Dictionary).get("path_or_url", "")).is_empty()
		and str((dirty_art[1] as Dictionary).get("path_or_url", "")) == web_url
		and bool((dirty_art[1] as Dictionary).get("path_valid", false))
		and str((dirty_art[2] as Dictionary).get("path_or_url", "")) == http_url
		and str((dirty_art[3] as Dictionary).get("path_or_url", "")).is_empty()
		and str((dirty_art[4] as Dictionary).get("path_or_url", "")).is_empty(),
		"DataStore.import_project_json clears stale local/host paths while keeping valid web URLs"
	)

	# Cleanup temporary test projects and files.
	ProjectBundleCls.delete_project_media_dir("smoke_port_imp", "user://projects_media")
	ProjectBundleCls.delete_project_media_dir("smoke_unb_imp", "user://projects_media")
	if not pid.is_empty():
		data_store.call(&"delete_project", pid)
	if not other_pid.is_empty():
		data_store.call(&"delete_project", other_pid)
	if not dup_id.is_empty():
		data_store.call(&"delete_project", dup_id)
	if not dirty_imp_id.is_empty():
		data_store.call(&"delete_project", dirty_imp_id)
	var tmp_files: Array[String] = [
		outside_host_abs, bundle_zip, unbundled_zip, json_exp_path, dirty_json_path
	]
	for tmp_f: String in tmp_files:
		if FileAccess.file_exists(tmp_f):
			DirAccess.remove_absolute(tmp_f)


static func _test_starter_ref_board_materialization_and_bundle_export(
	data_store: Node,
	check_fn: Callable
) -> void:
	var orig_lang: String = str(data_store.get(&"language"))
	data_store.call(&"set_language", "en")
	var sid: String = str(data_store.call(&"reset_starter_project", false))
	var expected_files: Array[String] = [
		"ch1_storm_pier.png",
		"ch1_switchgear.png",
		"ch1_beacon_deck.png",
		"ch2_causeway.png",
		"ch2_relay_vault.png"
	]
	var all_on_disk: bool = not sid.is_empty()
	for fname: String in expected_files:
		var virt_p: String = "user://projects_media/%s/%s" % [sid, fname]
		var abs_p: String = ProjectSettings.globalize_path(virt_p)
		if not FileAccess.file_exists(abs_p) or FileAccess.get_file_as_bytes(abs_p).is_empty():
			all_on_disk = false
	check_fn.call(
		all_on_disk,
		"reset_starter_project materializes all 5 starter Ref Board PNGs under user://projects_media/%s/"
		% sid
	)

	var starter_proj: Dictionary = data_store.call(&"load_project", sid) as Dictionary
	var rewritten_paths: Array[String] = []
	for ch_v: Variant in (starter_proj.get("chapters", []) as Array):
		if not (ch_v is Dictionary):
			continue
		var rb: Dictionary = (ch_v as Dictionary).get("ref_board", {}) as Dictionary
		for img_v: Variant in (rb.get("images", []) as Array):
			if img_v is Dictionary:
				rewritten_paths.append(str((img_v as Dictionary).get("path", "")))
	var paths_ok: bool = rewritten_paths.size() == expected_files.size()
	for fname: String in expected_files:
		var expected_virt: String = "user://projects_media/%s/%s" % [sid, fname]
		if not rewritten_paths.has(expected_virt):
			paths_ok = false
	check_fn.call(
		paths_ok and StarterProjectLoaderCls.match_starter_language(starter_proj) == "en",
		"Materialized starter project uses user://projects_media paths and preserves unmodified detection"
	)

	var starter_zip: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_starter_bundle.kgb.zip"
	)
	var exp_res: Dictionary = ProjectBundleCls.export_bundle(starter_proj, starter_zip)
	var packed_files: Array[String] = []
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(starter_zip) == OK:
		for f: String in reader.get_files():
			if f.begins_with("media/") and not f.ends_with("/"):
				packed_files.append(f)
		reader.close()
	var all_packed: bool = packed_files.size() == 5
	for fname: String in expected_files:
		if not packed_files.has("media/%s" % fname):
			all_packed = false
	check_fn.call(
		bool(exp_res.get("ok", false))
		and int(exp_res.get("media_count", -1)) == 5
		and int(exp_res.get("skipped_media_count", -1)) == 0
		and all_packed,
		"Starter project .kgb.zip export packs all 5 Ref Board PNGs with 0 skipped media"
	)

	var with_icon: Dictionary = starter_proj.duplicate(true)
	var ch0_rb: Dictionary = ((with_icon["chapters"] as Array)[0] as Dictionary)["ref_board"]
	(ch0_rb["images"] as Array).append({
		"id": "img_disallowed_res_icon",
		"path": "res://icon.png",
		"path_valid": true,
		"label": "Disallowed res icon"
	})
	var icon_zip: String = ProjectSettings.globalize_path(
		"user://exports/__smoke_starter_icon_reject.kgb.zip"
	)
	var icon_res: Dictionary = ProjectBundleCls.export_bundle(with_icon, icon_zip)
	check_fn.call(
		bool(icon_res.get("ok", false))
		and int(icon_res.get("media_count", -1)) == 5
		and int(icon_res.get("skipped_media_count", -1)) == 1,
		"Starter project .kgb.zip export still rejects arbitrary res://icon.png paths"
	)

	# Legacy migration: starter JSON with res://assets/starter_refs/ + custom user image
	var legacy_proj: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var custom_virt: String = "user://projects_media/%s/custom_user_ref.png" % sid
	var leg_rb: Dictionary = ((legacy_proj["chapters"] as Array)[0] as Dictionary)["ref_board"]
	(leg_rb["images"] as Array).append({
		"id": "img_custom_user",
		"path": custom_virt,
		"label": "Custom User Ref"
	})
	ProjectBundleCls.delete_project_media_dir(sid, "user://projects_media")
	var legacy_json_path: String = ProjectSettings.globalize_path(
		"user://projects/%s.json" % sid
	)
	_write_test_bytes(legacy_json_path, JSON.stringify(legacy_proj, "\t").to_utf8_buffer())
	data_store.call(&"invalidate_project_cache", sid)
	var migrated_proj: Dictionary = data_store.call(&"load_project", sid) as Dictionary
	var mig_paths: Array[String] = []
	for ch_v: Variant in (migrated_proj.get("chapters", []) as Array):
		if not (ch_v is Dictionary):
			continue
		var rb: Dictionary = (ch_v as Dictionary).get("ref_board", {}) as Dictionary
		for img_v: Variant in (rb.get("images", []) as Array):
			if img_v is Dictionary:
				mig_paths.append(str((img_v as Dictionary).get("path", "")))
	var mig_ok: bool = mig_paths.has(custom_virt) and mig_paths.size() == 6
	for fname: String in expected_files:
		var expected_virt: String = "user://projects_media/%s/%s" % [sid, fname]
		if not mig_paths.has(expected_virt):
			mig_ok = false
		if not FileAccess.file_exists(ProjectSettings.globalize_path(expected_virt)):
			mig_ok = false
	check_fn.call(
		mig_ok,
		"Legacy starter JSON load migrates starter PNGs to user://projects_media and keeps user refs"
	)

	for tmp_zip: String in [starter_zip, icon_zip]:
		if FileAccess.file_exists(tmp_zip):
			DirAccess.remove_absolute(tmp_zip)
	data_store.call(&"set_language", orig_lang)
	data_store.call(&"reset_starter_project", false)
