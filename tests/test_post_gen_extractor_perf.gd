## Headless regression test and benchmark for PostGenExtractor and ScriptImporter optimizations.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all()
	print("=== PostGenExtractor Perf Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		push_error("[FAIL] %s" % label)
		print("[FAIL] %s" % label)


func _run_all() -> void:
	_test_regex_caching_and_segmentation_parity()
	_test_single_ast_parse_and_standalone_cues()
	_test_slug_set_and_cell_tag_cache_parity()
	_test_large_treatment_and_screenplay_import_benchmark()


func _make_small_project() -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"proj_perf_small", "Perf Small", "Chapter 1", 1, 3, 2, "Harbor noir"
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cells: Dictionary = (ch0["matrix"] as Dictionary)["cells"]
	cells["a0_r0_c0"] = {
		"beat_uid": "b_1", "seq_code": "0100", "custom_title": "Dock Arrival",
		"beat_ids": [12], "notes": "",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"locked": false, "is_custom": false
	}
	cells["a0_r0_c1"] = {
		"beat_uid": "b_2", "seq_code": "0200", "custom_title": "Vault Door",
		"beat_ids": [25], "notes": "",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"locked": false, "is_custom": false
	}
	cells["a0_r0_c2"] = {
		"beat_uid": "b_3", "seq_code": "0300", "custom_title": "Rooftop Escape",
		"beat_ids": [31], "notes": "",
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"locked": false, "is_custom": false
	}
	return ProjectSchemaCls.normalize_project(proj)


func _test_regex_caching_and_segmentation_parity() -> void:
	var proj: Dictionary = _make_small_project()
	var planned: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	# Warm all 5 header patterns across Tier 1 and Tier 2: rx_beat, rx_num, rx_seq, rx_hash, id.
	var warm_tier1: String = "### Beat #12 — #12\nFirst beat body.\n"
	var warm_tier2: String = (
		"1. Dock Intro: Watch the pier.\n\n"
		+ "2. SEQ. 0200 — Vault Clue: Open the safe.\n\n"
		+ "3. #31 — Rooftop Sprint\nJump across the skylight.\n"
	)
	var t1_segs: Array[Dictionary] = PostGenExtractorCls.segment_narrative_beats(
		warm_tier1, planned
	)
	var t2_segs: Array[Dictionary] = PostGenExtractorCls.segment_narrative_beats(
		warm_tier2, planned
	)
	_check(
		t1_segs.size() == 1
		and str((t1_segs[0] as Dictionary).get("title", "")) == ""
		and t2_segs.size() == 3
		and int((t2_segs[1] as Dictionary).get("beat_index", -1)) == 1
		and int((t2_segs[2] as Dictionary).get("beat_index", -1)) == 2,
		"Warm segmentation matches Beat #N, ID-only title stripping, SEQ., and #id headings"
	)
	var rx_after_warm: int = PostGenExtractorCls._regex_compile_count
	_check(
		rx_after_warm <= 5,
		"At most 5 header RegEx instances compiled (got %d)" % rx_after_warm
	)

	# Repeated calls on EN and RU text must trigger zero new RegEx compilations.
	var ru_text: String = (
		"### Бит #12 — Прибытие\nГерой входит в док.\n\n"
		+ "### SEQ. 0200 — Хранилище\nДверь заперта.\n"
	)
	var ru_segs: Array[Dictionary] = PostGenExtractorCls.segment_narrative_beats(ru_text, planned)
	_check(
		ru_segs.size() == 2
		and int((ru_segs[0] as Dictionary).get("beat_index", -1)) == 0
		and int((ru_segs[1] as Dictionary).get("beat_index", -1)) == 1,
		"RU segmentation preserves exact beat index matching via indexed lookup"
	)
	_check(
		PostGenExtractorCls._regex_compile_count == rx_after_warm,
		"Zero additional RegEx compilations occur after initial warmup (delta=%d)" % (
			PostGenExtractorCls._regex_compile_count - rx_after_warm
		)
	)


func _test_single_ast_parse_and_standalone_cues() -> void:
	var proj: Dictionary = _make_small_project()
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	var script_text: String = (
		"INT. FLOODED DOCK - NIGHT\n\n"
		+ "ИНТ. СТАРЫЙ БУНКЕР — РАССВЕТ\n\n"
		+ "DETECTIVE VOLKOV (V.O.)\nCheck the valve.\n\n"
		+ "@MYSTERY VOICE\n(whispers)\n\n"
		+ "КАПИТАН ОРЛОВ\nШлюз открыт.\n"
	)
	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var props: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(
		proj, beats[0], script_text
	)
	var ast_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before
	var chars: Array = props["new_characters"]
	var locs: Array = props["new_locations"]
	var char_names: Array[String] = []
	for c_var: Variant in chars:
		char_names.append(str((c_var as Dictionary).get("display_name", "")))
	_check(
		ast_delta == 1,
		"extract_from_fountain_beat parses Fountain AST exactly once (got %d)" % ast_delta
	)
	_check(
		char_names.size() == 3
		and char_names.has("Detective Volkov")
		and char_names.has("Mystery Voice")
		and char_names.has("Капитан Орлов")
		and locs.size() == 2,
		"Single AST pass detects EN/RU speakers, standalone @MYSTERY VOICE cue, and EN/RU locations"
	)


func _test_slug_set_and_cell_tag_cache_parity() -> void:
	var proj: Dictionary = _make_small_project()
	var ent1: Dictionary = EntityRegistryCls.create_entity(
		proj, "character", "Agent Alpha", "agent_alpha", ["Alpha"], ""
	)
	var ent2: Dictionary = EntityRegistryCls.create_entity(
		proj, "location", "Flooded Dock", "flooded_dock", [], ""
	)
	var ents: Array = EntityRegistryCls.get_entities(proj)
	var used_set: Dictionary = EntityRegistryCls.build_used_slug_set(ents)
	var slug_arr: String = EntityRegistryCls.make_unique_slug("Agent Alpha", ents)
	var slug_set: String = EntityRegistryCls.make_unique_slug_from_set("Agent Alpha", used_set)
	_check(
		slug_arr == "agent_alpha_2" and slug_set == slug_arr,
		"make_unique_slug_from_set matches make_unique_slug on collision (%s)" % slug_set
	)
	used_set[slug_set] = true
	var slug_set_3: String = EntityRegistryCls.make_unique_slug_from_set("Agent Alpha", used_set)
	_check(
		slug_set_3 == "agent_alpha_3",
		"Updating used_slugs set increments collision suffix cleanly (%s)" % slug_set_3
	)

	# Pre-tag cell with ent1 and mention both ent1 and ent2 repeatedly in one beat.
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var cell0: Dictionary = ((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"]
	cell0["entity_tags"] = {
		"character_ids": [str(ent1["id"])],
		"location_ids": [],
		"item_ids": [],
		"enemy_ids": []
	}
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(proj, "ch_1")
	var repeated_script: String = (
		"INT. FLOODED DOCK - NIGHT\n\n"
		+ "ALPHA\nFirst line.\n\n"
		+ "AGENT ALPHA\nSecond line.\n\n"
		+ "INT. FLOODED DOCK - DAY\n\n"
		+ "ALPHA (O.S.)\nThird line.\n"
	)
	var props: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(
		proj, beats[0], repeated_script
	)
	var btags: Array = props["beat_entity_tags"]
	_check(
		(props["new_characters"] as Array).is_empty()
		and (props["new_locations"] as Array).is_empty()
		and btags.size() == 1
		and str((btags[0] as Dictionary).get("entity_id", "")) == str(ent2["id"]),
		"Cached cell tag set skips pre-tagged entity and deduplicates repeated existing mentions"
	)


func _test_large_treatment_and_screenplay_import_benchmark() -> void:
	# 1. 500-line synthetic narrative treatment across 100 planned beats.
	var planned: Array[Dictionary] = []
	var treat_lines: PackedStringArray = PackedStringArray()
	for i: int in range(100):
		var seq_code: String = "%04d" % ((i + 1) * 10)
		planned.append({
			"chapter_id": "ch_1",
			"coord": "a0_r%d_c%d" % [i / 3, i % 3],
			"beat_uid": "b_%d" % (i + 1),
			"seq_code": seq_code,
			"beat_ids": [i + 1],
			"custom_title": "Beat %d" % (i + 1)
		})
		if i % 3 == 0:
			treat_lines.append("### SEQ. %s — Scene %d" % [seq_code, i + 1])
		elif i % 3 == 1:
			treat_lines.append("### Beat #%d — Scene %d" % [i + 1, i + 1])
		else:
			treat_lines.append("### Beat %d (Scene %d): Inline summary for beat %d." % [
				i + 1, i + 1, i + 1
			])
		treat_lines.append("Hero investigates the harbor pier and questions the informant.")
		treat_lines.append("Rain pours over the rusted cranes as shadows move near the dock.")
		treat_lines.append("A distant foghorn echoes while a signal light blinks twice.")
		treat_lines.append("")
	var treatment_text: String = "\n".join(treat_lines)
	var rx_before: int = PostGenExtractorCls._regex_compile_count
	var t0: int = Time.get_ticks_usec()
	var segs: Array[Dictionary] = PostGenExtractorCls.segment_narrative_beats(
		treatment_text, planned
	)
	var t1: int = Time.get_ticks_usec()
	var seg_ms: float = float(t1 - t0) / 1000.0
	var rx_delta: int = PostGenExtractorCls._regex_compile_count - rx_before
	_check(
		segs.size() == 100 and rx_delta == 0,
		"500-line treatment segmented 100 beats in %.2f ms with %d RegEx compiles" % [
			seg_ms, rx_delta
		]
	)

	# 2. 200-beat, 10-chapter imported screenplay.
	var f_lines: PackedStringArray = PackedStringArray()
	f_lines.append("Title: Benchmark Epic")
	f_lines.append("")
	var beat_idx: int = 0
	for c: int in range(10):
		f_lines.append("# Chapter %d" % (c + 1))
		f_lines.append("")
		for b: int in range(20):
			beat_idx += 1
			var seq_c: String = "%04d" % (beat_idx * 10)
			f_lines.append("SEQ. %s — Beat %d" % [seq_c, beat_idx])
			f_lines.append("")
			f_lines.append("INT. SECTOR %d VAULT - NIGHT" % beat_idx)
			f_lines.append("")
			f_lines.append("Dim fluorescent light flickers over the steel floor.")
			f_lines.append("")
			f_lines.append("AGENT %d (V.O.)" % beat_idx)
			f_lines.append("Check the perimeter before the relay resets.")
			f_lines.append("")
			f_lines.append("COMMANDER %d" % ((beat_idx % 25) + 1))
			f_lines.append("Copy that. Moving to the stairwell.")
			f_lines.append("")
	var f_path: String = ProjectSettings.globalize_path(
		"user://exports/test_postgen_perf_200.fountain"
	)
	DirAccess.make_dir_recursive_absolute(f_path.get_base_dir())
	var f: FileAccess = FileAccess.open(f_path, FileAccess.WRITE)
	f.store_string("\n".join(f_lines))
	f.close()

	var imp_ext_before: int = PostGenExtractorCls._extract_from_imported_project_calls
	var ast_before: int = ScreenplayModelCls._parse_fountain_ast_calls
	var t2: int = Time.get_ticks_usec()
	var parsed: Dictionary = ScriptImporterCls.parse_file(f_path)
	var t3: int = Time.get_ticks_usec()
	var imp_ms: float = float(t3 - t2) / 1000.0
	var imp_ext_delta: int = PostGenExtractorCls._extract_from_imported_project_calls - imp_ext_before
	var ast_delta: int = ScreenplayModelCls._parse_fountain_ast_calls - ast_before
	DirAccess.remove_absolute(f_path)

	var imp_props: Dictionary = parsed.get("extraction_proposals", {})
	var n_chars: Array = imp_props.get("new_characters", [])
	var n_locs: Array = imp_props.get("new_locations", [])
	var n_tags: Array = imp_props.get("beat_entity_tags", [])
	_check(
		bool(parsed.get("ok", false))
		and imp_ext_delta == 1
		and ast_delta == 200,
		"200-beat import invoked extract_from_imported_project %d time and AST %d times (%.2f ms)"
		% [imp_ext_delta, ast_delta, imp_ms]
	)
	_check(
		n_chars.size() == 225 and n_locs.size() == 200 and n_tags.size() == 600
		and str((n_chars[0] as Dictionary).get("display_name", "")) == "Agent 1"
		and str((n_locs[0] as Dictionary).get("display_name", "")) == "Sector 1 Vault",
		"200-beat import preserves exact entity counts (225 chars, 200 locs, 600 tags) and order"
	)
