## Headless automated test suite for NarrativeImporter and all 5 game-engine importers.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const NarrativeImporterCls = preload("res://scripts/data/importers/narrative_importer.gd")
const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false
var _tmp_dir: String = ""


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	print("=== Narrative Engine Importers Test Suite ===")
	_tmp_dir = "/tmp/kgb_narrative_importer_tests_%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(_tmp_dir)
	_run_all_tests()
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _write_tmp(filename: String, content: String) -> String:
	var path: String = _tmp_dir.path_join(filename)
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(content)
		f.close()
	return path


func _cleanup_tmp() -> void:
	var d: DirAccess = DirAccess.open(_tmp_dir)
	if d == null:
		return
	d.list_dir_begin()
	var n: String = d.get_next()
	while not n.is_empty():
		if n != "." and n != "..":
			DirAccess.remove_absolute(_tmp_dir.path_join(n))
		n = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(_tmp_dir)


func _run_all_tests() -> void:
	_test_format_registry()
	var fixture: Dictionary = _build_rich_fixture()
	_test_roundtrip_all_five_formats(fixture)
	_test_third_party_ink()
	_test_third_party_yarn()
	_test_third_party_twee()
	_test_third_party_articy()
	_test_json_dialect_detection(fixture)
	_test_screenplay_merge_modes(fixture)
	_test_error_handling()
	await _test_datastore_async_pipelines(fixture)
	await _test_ui_tabs_integration(fixture)
	_cleanup_tmp()
	print("=== Result: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _test_format_registry() -> void:
	var imp_specs: Array[Dictionary] = NarrativeImporterCls.get_format_specs()
	var exp_specs: Array[Dictionary] = NarrativeExporterCls.get_format_specs()
	_check(imp_specs.size() == 5, "NarrativeImporter registers 5 engine formats")
	_check(imp_specs.size() == exp_specs.size(), "NarrativeImporter mirrors NarrativeExporter count")
	for fmt: String in ["json", "ink", "yarn", "twee", "articy"]:
		_check(NarrativeImporterCls.is_supported_format(fmt), "Supports format '%s'" % fmt)
	_check(NarrativeImporterCls.detect_format_from_path("a/b/demo.articy.json") == "articy", "Detects .articy.json before .json")
	_check(NarrativeImporterCls.detect_format_from_path("a/b/demo.ink") == "ink", "Detects .ink")
	_check(NarrativeImporterCls.detect_format_from_path("a/b/demo.yarn") == "yarn", "Detects .yarn")
	_check(NarrativeImporterCls.detect_format_from_path("a/b/demo.twee") == "twee", "Detects .twee")
	_check(NarrativeImporterCls.detect_format_from_path("a/b/demo.json") == "json", "Detects .json")
	_check(NarrativeImporterCls.detect_format_from_path("a/b/demo.txt") == "", "Rejects .txt")


func _build_rich_fixture() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"proj_rt", "Station Zero", "Arrival", 3, 3, 4, "A deep-space mystery."
	)
	var bible: Dictionary = proj["bible"]
	bible["gameplay_mechanics"] = "Zero-G stealth and terminal hacking."
	bible["entities"] = [
		{
			"id": "ent_1",
			"slug": "elena_vance",
			"type": "character",
			"display_name": "Elena Vance",
			"role": "Lead Engineer",
			"aliases": ["VANCE"],
			"summary": "Resourceful survivor.",
			"is_protagonist": true
		},
		{
			"id": "ent_2",
			"slug": "airlock_bay",
			"type": "location",
			"display_name": "Airlock Bay",
			"role": "Entry Hub",
			"aliases": [],
			"summary": "Frost-covered docking bay.",
			"is_protagonist": false
		},
		{
			"id": "ent_3",
			"slug": "override_key",
			"type": "item",
			"display_name": "Override Key",
			"role": "Keycard",
			"aliases": [],
			"summary": "Unlocks bulkhead doors.",
			"is_protagonist": false
		}
	]
	bible["propp_archetypes"] = {
		"hero": ProppArchetypeLinksCls.make_binding("ent_1", "Elena Vance"),
		"villain": "Rogue AI",
		"donor": "",
		"helper": "",
		"princess": "",
		"dispatcher": "",
		"false_hero": ""
	}
	var ch1: Dictionary = (proj["chapters"] as Array)[0]
	ch1["id"] = "ch_1"
	ch1["title"] = "Arrival"
	ch1["craft_lens_id"] = "mystery"
	ch1["story_text"] = "Elena boards the silent orbital station."
	ch1["propp"] = {"formula_string": "A B C", "moves": [], "tokens": []}
	var cells1: Dictionary = (ch1["matrix"] as Dictionary)["cells"]
	cells1["a0_r0_c0"] = {
		"beat_uid": "b_1",
		"seq_code": "0100",
		"custom_title": "Airlock Breach",
		"beat_ids": [1],
		"tags": ["opening"],
		"synopsis": "Elena enters the airlock.",
		"notes": "",
		"entity_tags": {"character_ids": ["ent_1"], "location_ids": ["ent_2"], "item_ids": [], "enemy_ids": []},
		"locked": false,
		"is_custom": false,
		"framework_meta": {"framework_id": "propp", "stage_id": "A", "propp_symbol": "A", "move_index": 1, "repeat": 1},
		"links": [
			{"target": "b_2", "label": "Force the hatch", "condition": "has_crowbar"},
			{"target": "b_3", "label": "Hack the keypad", "condition": "has_key"}
		]
	}
	cells1["a0_r0_c1"] = {
		"beat_uid": "b_2",
		"seq_code": "0110",
		"custom_title": "Manual Override",
		"beat_ids": [],
		"tags": ["action"],
		"synopsis": "Elena pries open the jammed hatch.",
		"notes": "",
		"entity_tags": {"character_ids": ["ent_1"], "location_ids": [], "item_ids": ["ent_3"], "enemy_ids": []},
		"locked": false,
		"is_custom": true,
		"links": []
	}
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Core", 3, 3, 4, "Reach the reactor", "ch_2")
	var cells2: Dictionary = (ch2["matrix"] as Dictionary)["cells"]
	cells2["a0_r0_c0"] = {
		"beat_uid": "b_3",
		"seq_code": "0200",
		"custom_title": "Reactor Terminal",
		"beat_ids": [],
		"tags": ["tech"],
		"synopsis": "Elena accesses the central terminal.",
		"notes": "",
		"entity_tags": {"character_ids": ["ent_1"], "location_ids": [], "item_ids": ["ent_3"], "enemy_ids": []},
		"locked": false,
		"is_custom": true,
		"links": []
	}
	(proj["chapters"] as Array).append(ch2)
	var bs: Dictionary = (proj["script"] as Dictionary)["beat_scripts"]
	bs["ch_1::b_1"] = "INT. AIRLOCK BAY - NIGHT\n\nFrost crackles across the viewport.\n\nELENA VANCE\nStation Zero, come in."
	bs["ch_1::b_2"] = "Elena braces against the bulkhead.\n\nELENA VANCE\nCome on, open up!"
	bs["ch_2::b_3"] = "Green diagnostics flicker on the console.\n\nELENA VANCE\nPower is failing."
	return ProjectSchemaCls.normalize_project(proj)


func _test_roundtrip_all_five_formats(fixture: Dictionary) -> void:
	var formats: Array[Dictionary] = [
		{"id": "json", "file": "roundtrip.json"},
		{"id": "ink", "file": "roundtrip.ink"},
		{"id": "yarn", "file": "roundtrip.yarn"},
		{"id": "twee", "file": "roundtrip.twee"},
		{"id": "articy", "file": "roundtrip.articy.json"}
	]
	for spec: Dictionary in formats:
		var fmt_id: String = str(spec["id"])
		var exported: String = NarrativeExporterCls.export_project(fmt_id, fixture, "", "en")
		var path: String = _write_tmp(str(spec["file"]), exported)
		var res: Dictionary = NarrativeImporterCls.parse_file(path)
		_check(bool(res.get("ok", false)), "Round-trip [%s] parses ok" % fmt_id)
		var imp_proj: Dictionary = res.get("project", {})
		_check(ProjectSchemaCls.is_valid_project_dict(imp_proj), "Round-trip [%s] produces valid V2 project" % fmt_id)
		_check(int(res.get("chapters_count", 0)) == 2, "Round-trip [%s] preserves 2 chapters" % fmt_id)
		_check(int(res.get("beats_count", 0)) == 3, "Round-trip [%s] preserves 3 beats" % fmt_id)
		_check(int(res.get("links_count", 0)) >= 2, "Round-trip [%s] preserves >= 2 explicit branch links" % fmt_id)
		_check(int(res.get("entities_count", 0)) == 3, "Round-trip [%s] preserves 3 Game Bible entities" % fmt_id)
		var proposals: Dictionary = res.get("extraction_proposals", {})
		_check(not PostGenExtractorCls.has_proposals(proposals), "Round-trip [%s] skips redundant entity proposals when Bible exists" % fmt_id)
		var ch1_cells: Dictionary = (((imp_proj["chapters"] as Array)[0] as Dictionary)["matrix"] as Dictionary)["cells"]
		var found_b1: Dictionary = {}
		for c_var: Variant in ch1_cells.values():
			if c_var is Dictionary and str((c_var as Dictionary).get("beat_uid", "")) == "b_1":
				found_b1 = c_var
				break
		_check(not found_b1.is_empty(), "Round-trip [%s] preserves beat_uid b_1" % fmt_id)
		var b1_links: Array = found_b1.get("links", [])
		_check(b1_links.size() == 2, "Round-trip [%s] preserves 2 branching links on b_1" % fmt_id)
		if b1_links.size() == 2:
			_check(str((b1_links[0] as Dictionary).get("label", "")) == "Force the hatch", "Round-trip [%s] preserves choice label 1" % fmt_id)
			_check(str((b1_links[1] as Dictionary).get("label", "")) == "Hack the keypad", "Round-trip [%s] preserves choice label 2" % fmt_id)
		var bs: Dictionary = (imp_proj["script"] as Dictionary)["beat_scripts"]
		var b1_script: String = str(bs.get("ch_1::b_1", ""))
		_check(b1_script.contains("Station Zero, come in."), "Round-trip [%s] preserves dialogue line" % fmt_id)
		var imp_ents: Array = (imp_proj["bible"] as Dictionary).get("entities", [])
		_check(imp_ents.size() == 3, "Round-trip [%s] materializes 3 Bible entities in V2 project" % fmt_id)
		if fmt_id == "json":
			_check(str((b1_links[0] as Dictionary).get("condition", "")) == "has_crowbar", "Round-trip [json] preserves link condition")


func _test_third_party_ink() -> void:
	var ink_src: String = """VAR trust = 0
-> dockyard

=== dockyard ===
~ trust = trust + 1
Fog rolls over the harbor.
MARA: Did you bring the cipher?
* {trust > 0} [Hand over the cipher] -> safehouse
* [Walk away] -> pier

=== safehouse ===
MARA: Smart choice.
-> END

=== pier ===
The ferry horn echoes in the dark.
-> END
"""
	var path: String = _write_tmp("third_party.ink", ink_src)
	var res: Dictionary = NarrativeImporterCls.parse_file(path)
	_check(bool(res.get("ok", false)), "Third-party .ink parses cleanly")
	_check(int(res.get("beats_count", 0)) == 3, "Third-party .ink extracts 3 knots as beats")
	_check(int(res.get("links_count", 0)) == 2, "Third-party .ink extracts 2 choice links")
	_check(int(res.get("preserved_lines_count", 0)) >= 2, "Third-party .ink preserves VAR/~ lines safely")
	var model_beats: Array = (res["model"] as Dictionary)["beats"]
	var first_links: Array = (model_beats[0] as Dictionary)["links"]
	_check(str((first_links[0] as Dictionary).get("condition", "")) == "trust > 0", "Third-party .ink preserves choice condition")
	var proposals: Dictionary = res.get("extraction_proposals", {})
	_check(PostGenExtractorCls.has_proposals(proposals), "Third-party .ink without Bible triggers PostGenReviewDialog proposals")


func _test_third_party_yarn() -> void:
	var yarn_src: String = """title: Start
---
<<declare $hasKey = false>>
<<set $hasKey = true>>
GUARD: Halt! Who goes there?
-> Show pass <<if $hasKey>>
    <<jump GateOpen>>
-> Sneak around
    <<jump Alley>>
===

title: GateOpen
---
GUARD: Move along.
===

title: Alley
---
Shadows stretch across the wet bricks.
===
"""
	var path: String = _write_tmp("third_party.yarn", yarn_src)
	var res: Dictionary = NarrativeImporterCls.parse_file(path)
	_check(bool(res.get("ok", false)), "Third-party .yarn parses cleanly")
	_check(int(res.get("beats_count", 0)) == 3, "Third-party .yarn extracts 3 nodes")
	_check(int(res.get("links_count", 0)) == 2, "Third-party .yarn extracts 2 option jumps")
	_check(int(res.get("preserved_lines_count", 0)) >= 2, "Third-party .yarn preserves <<declare>>/<<set>> lines")
	var model_beats: Array = (res["model"] as Dictionary)["beats"]
	var first_links: Array = (model_beats[0] as Dictionary)["links"]
	_check(str((first_links[0] as Dictionary).get("condition", "")) == "$hasKey", "Third-party .yarn preserves inline <<if>> option condition")


func _test_third_party_twee() -> void:
	var twee_src: String = """:: StoryTitle
Midnight Express

:: StoryData
{
  "ifid": "12345678-1234-4123-8123-1234567890AB",
  "start": "Platform"
}

:: Platform
(set: $ticket to true)
CONDUCTOR: All aboard!
(if: $ticket)[[[Board the train->Cabin]]]
[[Stay behind|Station]]

:: Cabin
The carriage lurches forward.

:: Station
You watch the tail lamps fade.
"""
	var path: String = _write_tmp("third_party.twee", twee_src)
	var res: Dictionary = NarrativeImporterCls.parse_file(path)
	_check(bool(res.get("ok", false)), "Third-party .twee parses cleanly")
	_check(str(res.get("title", "")) == "Midnight Express", "Third-party .twee reads StoryTitle")
	_check(int(res.get("beats_count", 0)) == 3, "Third-party .twee extracts 3 passages")
	_check(int(res.get("links_count", 0)) == 2, "Third-party .twee extracts 2 links")
	_check(int(res.get("preserved_lines_count", 0)) >= 1, "Third-party .twee preserves (set:) macro safely")
	var model_beats: Array = (res["model"] as Dictionary)["beats"]
	var first_links: Array = (model_beats[0] as Dictionary)["links"]
	_check(str((first_links[0] as Dictionary).get("condition", "")) == "$ticket", "Third-party .twee preserves Harlowe (if:) link condition")


func _test_third_party_articy() -> void:
	var articy_doc: Dictionary = {
		"Settings": {"ExportVersion": "1.0"},
		"Project": {"Name": "Vault Heist", "DetailName": "Crack the vault."},
		"Packages": [{
			"Name": "Default",
			"Models": [
				{
					"Type": "Entity",
					"Properties": {"Id": "0x0100000000000010", "TechnicalName": "Chr_Nadia", "DisplayName": "Nadia"}
				},
				{
					"Type": "FlowFragment",
					"Properties": {"Id": "0x0100000000000020", "TechnicalName": "Ch_Lobby", "DisplayName": "The Lobby"}
				},
				{
					"Type": "DialogueFragment",
					"Properties": {
						"Id": "0x0100000000000030",
						"Parent": "0x0100000000000020",
						"TechnicalName": "Dlg_Intro",
						"MenuText": "Lobby Entry",
						"Speaker": "0x0100000000000010",
						"Text": "Cameras are down for thirty seconds.",
						"OutputPins": [{
							"Id": "0x0100000000000031",
							"Connections": [{"Label": "Move in", "Target": "0x0100000000000040"}]
						}]
					}
				},
				{
					"Type": "DialogueFragment",
					"Properties": {
						"Id": "0x0100000000000040",
						"Parent": "0x0100000000000020",
						"TechnicalName": "Dlg_Vault",
						"MenuText": "Vault Door",
						"Speaker": "0x0100000000000010",
						"Text": "We are in.",
						"OutputPins": []
					}
				}
			]
		}]
	}
	var path: String = _write_tmp("third_party.articy.json", JSON.stringify(articy_doc, "\t"))
	var res: Dictionary = NarrativeImporterCls.parse_file(path)
	_check(bool(res.get("ok", false)), "Third-party .articy.json parses cleanly")
	_check(str(res.get("title", "")) == "Vault Heist", "Third-party .articy.json reads Project.Name")
	_check(int(res.get("chapters_count", 0)) == 1, "Third-party .articy.json maps FlowFragment to chapter")
	_check(int(res.get("beats_count", 0)) == 2, "Third-party .articy.json maps 2 DialogueFragments")
	_check(int(res.get("entities_count", 0)) == 1, "Third-party .articy.json maps Entity to Game Bible")
	_check(int(res.get("links_count", 0)) == 1, "Third-party .articy.json maps labeled Connection to explicit link")


func _test_json_dialect_detection(fixture: Dictionary) -> void:
	var native_path: String = _write_tmp("native.json", JSON.stringify(fixture, "\t"))
	var canon_path: String = _write_tmp("canon.json", NarrativeExporterCls.export_project("json", fixture))
	var articy_path: String = _write_tmp("articy_plain.json", NarrativeExporterCls.export_project("articy", fixture))
	var bad_path: String = _write_tmp("bad.json", "{not valid json")
	var unknown_path: String = _write_tmp("unknown.json", "{\"hello\": \"world\"}")

	_check(str(NarrativeImporterCls.detect_file_json_dialect(native_path).get("dialect", "")) == "native_project", "Auto-detects native V2 project JSON")
	_check(str(NarrativeImporterCls.detect_file_json_dialect(canon_path).get("dialect", "")) == "kgb_narrative_v1", "Auto-detects kgb_narrative_v1 JSON")
	_check(str(NarrativeImporterCls.detect_file_json_dialect(articy_path).get("dialect", "")) == "articy", "Auto-detects articy:draft JSON even with plain .json extension")
	_check(str(NarrativeImporterCls.detect_file_json_dialect(bad_path).get("error_code", "")) == "narrative_invalid_json", "Reports narrative_invalid_json for malformed JSON")
	_check(str(NarrativeImporterCls.detect_file_json_dialect(unknown_path).get("error_code", "")) == "narrative_invalid_dialect", "Reports narrative_invalid_dialect for unrecognized JSON")


func _test_screenplay_merge_modes(fixture: Dictionary) -> void:
	var ink_exported: String = NarrativeExporterCls.export_project("ink", fixture, "ch_1", "en")
	ink_exported = ink_exported.replace("Station Zero, come in.", "Station Zero, EDITED EXTERNAL DIALOGUE.")
	var path: String = _write_tmp("edited_ch1.ink", ink_exported)
	var payload: Dictionary = NarrativeImporterCls.parse_for_screenplay(path)
	_check(bool(payload.get("ok", false)), "parse_for_screenplay parses edited .ink")

	var proj_copy: Dictionary = fixture.duplicate(true)
	var match_cnt: int = NarrativeImportModelCls.count_matching_beats(proj_copy, payload, "ch_1")
	_check(match_cnt == 2, "count_matching_beats detects 2 matching beats in ch_1")

	var merge_res: Dictionary = NarrativeImportModelCls.apply_import_to_project(
		proj_copy, payload, "update_matching", "ch_1"
	)
	_check(bool(merge_res.get("ok", false)), "update_matching mode succeeds")
	_check(int(merge_res.get("beats_updated", 0)) == 2, "update_matching updates 2 matching beats")
	_check(int(merge_res.get("beats_added", 0)) == 0, "update_matching adds 0 unmatched beats")
	_check(int(merge_res.get("beats_preserved", 0)) == 1, "update_matching preserves 1 untouched beat in ch_2")
	var updated_script: String = str(((proj_copy["script"] as Dictionary)["beat_scripts"] as Dictionary).get("ch_1::b_1", ""))
	_check(updated_script.contains("EDITED EXTERNAL DIALOGUE"), "update_matching applies external dialogue edit")

	var proj_new_ch: Dictionary = fixture.duplicate(true)
	var new_ch_res: Dictionary = NarrativeImportModelCls.apply_import_to_project(
		proj_new_ch, payload, "new_chapter", "ch_1"
	)
	_check(bool(new_ch_res.get("ok", false)) and int(new_ch_res.get("chapters_added", 0)) == 1, "new_chapter mode adds a new chapter")

	var proj_app: Dictionary = fixture.duplicate(true)
	var app_res: Dictionary = NarrativeImportModelCls.apply_import_to_project(
		proj_app, payload, "append_current", "ch_1"
	)
	_check(bool(app_res.get("ok", false)) and int(app_res.get("beats_added", 0)) == 2, "append_current mode appends 2 beats")


func _test_error_handling() -> void:
	var empty_path: String = _write_tmp("empty.ink", "   \n  ")
	var bad_ext: String = _write_tmp("notes.xyz", "hello")
	_check(not bool(NarrativeImporterCls.parse_file(empty_path).get("ok", false)), "Empty .ink returns ok=false")
	_check(str(NarrativeImporterCls.parse_file(empty_path).get("error_code", "")) == "narrative_empty_file", "Empty .ink returns narrative_empty_file")
	_check(str(NarrativeImporterCls.parse_file(bad_ext).get("error_code", "")) == "unsupported_ext", "Unsupported extension returns unsupported_ext")
	_check(str(NarrativeImporterCls.parse_file("/nonexistent/path/missing.yarn").get("error_code", "")) == "file_not_found", "Missing file returns file_not_found")
	_check(not bool(ScriptImporterCls.parse_file(empty_path).get("ok", false)), "ScriptImporter.parse_file delegates engine errors cleanly")


func _test_datastore_async_pipelines(fixture: Dictionary) -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	if ds == null:
		_check(false, "DataStore autoload available for async pipeline tests")
		return
	var ink_path: String = _write_tmp("async_test.ink", NarrativeExporterCls.export_project("ink", fixture))
	var captured_proj: Dictionary = {}
	ds.call("import_project_file_async", ink_path, func(res: Dictionary) -> void:
		captured_proj["res"] = res
	)
	ds.call("wait_for_bundle_tasks")
	await process_frame
	await process_frame
	var async_res: Dictionary = captured_proj.get("res", {})
	_check(bool(async_res.get("ok", false)), "DataStore.import_project_file_async imports .ink off main thread")
	var new_pid: String = str(async_res.get("project_id", ""))
	_check(not new_pid.is_empty(), "DataStore.import_project_file_async creates saved project ID")
	if not new_pid.is_empty():
		ds.call("delete_project", new_pid)

	var captured_sp: Dictionary = {}
	ds.call("import_screenplay_async", ink_path, func(res: Dictionary) -> void:
		captured_sp["res"] = res
	)
	ds.call("wait_for_screenplay_import_tasks")
	await process_frame
	await process_frame
	var sp_res: Dictionary = captured_sp.get("res", {})
	_check(bool(sp_res.get("ok", false)), "DataStore.import_screenplay_async parses .ink off main thread")
	_check(bool(sp_res.get("is_narrative_import", false)), "DataStore.import_screenplay_async marks narrative payload")


func _test_ui_tabs_integration(fixture: Dictionary) -> void:
	var pt_scene: PackedScene = load("res://scenes/tabs/projects_tab.tscn") as PackedScene
	if pt_scene != null:
		var pt: Control = pt_scene.instantiate() as Control
		root.add_child(pt)
		await process_frame
		var dlg: FileDialog = pt.get_node_or_null("ImportProjectDialog") as FileDialog
		if dlg == null:
			dlg = pt.get("_import_dialog") as FileDialog
		if dlg != null:
			var f_joined: String = ",".join(dlg.filters)
			_check(f_joined.contains("*.ink") and f_joined.contains("*.yarn") and f_joined.contains("*.twee") and f_joined.contains("*.articy.json"), "ProjectsTab import dialog filters include all 5 engine formats")
		var ink_path: String = _write_tmp("ui_preview.ink", NarrativeExporterCls.export_project("ink", fixture))
		pt.call("_on_import_file_selected", ink_path)
		var deadline: int = Time.get_ticks_msec() + 15000
		while bool(pt.get(&"_script_preview_busy")) and Time.get_ticks_msec() < deadline:
			await process_frame
		var preview_txt: RichTextLabel = pt.get("_import_preview_text") as RichTextLabel
		if preview_txt != null:
			var ptext: String = preview_txt.text
			_check(ptext.contains("Station Zero") and ptext.contains("Links:") and ptext.contains("Bible Entities:"), "ProjectsTab preview shows title, links, and Bible entities for .ink")
		pt.queue_free()
		await process_frame

	var sp_scene: PackedScene = load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	if sp_scene != null:
		var sp: Control = sp_scene.instantiate() as Control
		root.add_child(sp)
		await process_frame
		var sp_dlg: FileDialog = sp.get_node_or_null("ImportFileDialog") as FileDialog
		if sp_dlg != null:
			var sf_joined: String = ",".join(sp_dlg.filters)
			_check(sf_joined.contains("*.ink") and sf_joined.contains("*.yarn") and sf_joined.contains("*.twee") and sf_joined.contains("*.articy.json"), "ScreenplayTab import dialog filters include all 5 engine formats")
		var upd_btn: Button = sp.get("_import_update_btn") as Button
		_check(upd_btn != null, "ScreenplayTab creates Update Matching Beats button in ImportModeDialog")
		sp.queue_free()
		await process_frame
