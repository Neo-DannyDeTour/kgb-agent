## Headless verification suite for KGB Agent data, tools, FFmpeg playback, and live Ollama.
extends SceneTree

## Test phases executed sequentially across process frames.
enum Phase {
	INIT,
	DRAW_PROBE,
	HARDWARE_PROBE,
	OLLAMA_TAGS,
	OLLAMA_STREAM,
	OLLAMA_EVICT,
	OLLAMA_PS_CHECK,
	DONE
}

## Timeout in seconds for async Ollama steps.
const ASYNC_TIMEOUT_SEC: float = 35.0

## Target installed Ollama model for live streaming and eviction test.
const TEST_OLLAMA_MODEL: String = "qwen2.5-coder:1.5b-base"
const V2ChecksCls = preload("res://tests/smoke_v2_checks.gd")
const ThemeContrastCls = preload("res://tests/smoke_theme_contrast.gd")
const V22BibleChecksCls = preload("res://tests/smoke_v22_bible_checks.gd")
const TooltipChecksCls = preload("res://tests/smoke_tooltip_checks.gd")

## Async test phase state, counters, and streaming buffers.
var _phase: Phase = Phase.INIT
var _phase_elapsed: float = 0.0
var _failures: int = 0
var _passes: int = 0
var _stream_token_count: int = 0
var _stream_response_text: String = ""
var _saved_provider: String = "ollama"
var _saved_ollama_model: String = "qwen2.5:7b"

## Autoload references and async probe handles.
var _events: Node = null
var _data_store: Node = null
var _tools_script: GDScript = null
var _ai_backend: Node = null
var _ps_http: HTTPRequest = null
var _main_thread_id: int = 0
var _hw_probe_tab: Control = null


## Initializes autoload references; tests start on first `_process` after autoload `_ready()`.
func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")
	_ai_backend = root.get_node_or_null("AIBackend")

	_check(_events != null, "Autoload Events present")
	_check(_data_store != null, "Autoload DataStore present")
	_check(_ai_backend != null, "Autoload AIBackend present")

	if _data_store != null:
		var ds_script: Variant = _data_store.get_script()
		if ds_script is GDScript:
			var gd_cls: GDScript = ds_script
			var consts: Dictionary = gd_cls.get_script_constant_map()
			var tools_var: Variant = consts.get("Tools")
			if tools_var is GDScript:
				_tools_script = tools_var
	_check(_tools_script != null, "DataStore.Tools class resolved")


## Advances async Ollama verification phases until completion or timeout.
func _process(delta: float) -> bool:
	if _phase == Phase.DONE:
		return true

	if _phase == Phase.INIT:
		if _data_store != null and _tools_script != null and _ai_backend != null and _events != null:
			_saved_provider = str(_data_store.get(&"provider"))
			_saved_ollama_model = str(_data_store.get(&"ollama_model"))
			_run_sync_tests()
			_phase = Phase.DRAW_PROBE
			V2ChecksCls.start_timeline_draw_probe(root, _check, _start_hardware_probe_test)
		else:
			_finish_and_quit()
		return false

	_phase_elapsed += delta
	if _phase == Phase.OLLAMA_EVICT and _phase_elapsed >= 1.5:
		_start_ps_check()
		return false

	if _phase_elapsed > ASYNC_TIMEOUT_SEC:
		_fail("Async phase %d timed out after %.1fs" % [int(_phase), ASYNC_TIMEOUT_SEC])
		_finish_and_quit()
		return true
	return false


## Disconnects signal handlers when SceneTree finalizes.
func _finalize() -> void:
	V2ChecksCls.cleanup_hardware_probe_tab(_ai_backend, _hw_probe_tab, _on_hardware_probe_ready)
	_hw_probe_tab = null
	if _events == null:
		return
	if _events.is_connected(&"ollama_status_changed", _on_ollama_status_changed):
		_events.disconnect(&"ollama_status_changed", _on_ollama_status_changed)
	if _events.is_connected(&"models_loaded", _on_models_loaded):
		_events.disconnect(&"models_loaded", _on_models_loaded)
	if _events.is_connected(&"token_received", _on_token_received):
		_events.disconnect(&"token_received", _on_token_received)
	if _events.is_connected(&"generation_finished", _on_generation_finished):
		_events.disconnect(&"generation_finished", _on_generation_finished)
	if _events.is_connected(&"generation_error", _on_generation_error):
		_events.disconnect(&"generation_error", _on_generation_error)


## Runs synchronous checks covering FFmpeg, DataStore JSONs, tools, and exports.
func _run_sync_tests() -> void:
	print("=== KGB Agent Smoke Test ===")
	V2ChecksCls.test_ai_settings_hidden_startup(root, _ai_backend, _check)
	_test_ffmpeg_extension()
	_test_data_store_integrity()
	_test_beat_roller()
	_test_localization()
	_test_propp_parser()
	_test_propp_lab_scene()
	_test_ai_prompt_builder()
	_test_video_clip_player_defaults()
	V2ChecksCls.run_visibility_and_timeline_checks(root, _check)
	_test_pacing_stats()
	_test_session_and_markdown_export()
	_test_projects_crud_and_gdd_export()
	_test_jsonl_export()
	ThemeContrastCls.run_all(_check)
	V2ChecksCls.check_theme_focus_styles(_check)
	V2ChecksCls.run_all(root, _data_store, _ai_backend, _check)
	V22BibleChecksCls.run_all(root, _ai_backend, _check)
	TooltipChecksCls.run_all(root, _check)
	V2ChecksCls.run_datastore_sanitization_checks(_data_store, _check, _remove_user_file)


## Verifies FFmpegVideoStream exists and decodes a generated MP4 beat clip cleanly.
func _test_ffmpeg_extension() -> void:
	var has_cls: bool = ClassDB.class_exists(&"FFmpegVideoStream")
	_check(has_cls, "ClassDB.class_exists(&\"FFmpegVideoStream\")")
	if not has_cls:
		return

	var clip_path: String = _find_sample_clip_path()
	_check(not clip_path.is_empty(), "Sample clip exists in res://assets/clips/")
	if clip_path.is_empty():
		return

	var stream_var: Variant = ClassDB.instantiate(&"FFmpegVideoStream")
	_check(stream_var is VideoStream, "FFmpegVideoStream instantiates as VideoStream")
	if not (stream_var is VideoStream):
		return

	var stream: VideoStream = stream_var
	var global_clip: String = ProjectSettings.globalize_path(clip_path)
	stream.set(&"file", global_clip)
	var player: VideoStreamPlayer = VideoStreamPlayer.new()
	player.stream = stream
	root.add_child(player)
	player.play()
	var length_sec: float = player.get_stream_length()
	var tex: Texture2D = player.get_video_texture()
	_check(player.is_playing(), "VideoStreamPlayer plays FFmpegVideoStream")
	_check(length_sec > 0.0, "Decoded clip duration > 0.0 (%.2fs)" % length_sec)
	_check(tex != null and tex.get_width() > 0, "Decoded video frame texture is non-empty")
	player.stop()
	player.queue_free()


## Verifies required JSON datasets and canonical user edits loaded in DataStore.
func _test_data_store_integrity() -> void:
	var beats_var: Variant = _data_store.call(&"get_all_beats")
	var beats_count: int = 0
	if beats_var is Array:
		var beats_arr: Array = beats_var
		beats_count = beats_arr.size()
	_check(beats_count == 55, "DataStore loaded 55 beats (got %d)" % beats_count)

	var bt_var: Variant = _data_store.call(&"get_backtracking_options")
	var bt_count: int = 0
	if bt_var is Array:
		var bt_arr: Array = bt_var
		bt_count = bt_arr.size()
	_check(bt_count == 14, "DataStore loaded 14 backtracking options (got %d)" % bt_count)

	for edit_id: int in [7, 10, 25, 26, 38, 43, 48, 55]:
		var b_var: Variant = _data_store.call(&"get_beat", edit_id)
		var b_dict: Dictionary = b_var if b_var is Dictionary else {}
		var title_en: String = str(b_dict.get("title_en", ""))
		var title_ru: String = str(b_dict.get("title_ru", ""))
		_check(
			not title_en.is_empty() and not title_ru.is_empty(),
			"Beat #%d has EN+RU titles" % edit_id
		)

	var all_refs_ok: bool = true
	if beats_var is Array:
		var beats_arr: Array = beats_var
		for b_item_var: Variant in beats_arr:
			if not (b_item_var is Dictionary):
				all_refs_ok = false
				break
			var b_item: Dictionary = b_item_var
			var refs_var: Variant = b_item.get("game_references")
			if not (refs_var is Array):
				all_refs_ok = false
				break
			var refs_arr: Array = refs_var
			var games_seen: Dictionary = {}
			for r_var: Variant in refs_arr:
				if r_var is Dictionary:
					var r_dict: Dictionary = r_var
					var g_name: String = str(r_dict.get("game", ""))
					if not g_name.is_empty():
						games_seen[g_name] = true
			if refs_arr.size() < 3 or games_seen.size() < 3:
				all_refs_ok = false
				break
	_check(all_refs_ok, "All 55 beats have >= 3 distinct game_references")

	var clips_1_var: Variant = _data_store.call(&"get_beat_clips", 1)
	var clips_1: Array = clips_1_var if clips_1_var is Array else []
	_check(clips_1.size() >= 1, "DataStore.get_beat_clips(1) returns >= 1 clip")

	var propp_var: Variant = _data_store.get(&"propp_data")
	var propp_dict: Dictionary = propp_var if propp_var is Dictionary else {}
	var propp_funcs_var: Variant = propp_dict.get("functions")
	var propp_ex_var: Variant = propp_dict.get("worked_examples")
	var propp_func_count: int = 0
	if propp_funcs_var is Array:
		var propp_funcs_arr: Array = propp_funcs_var
		propp_func_count = propp_funcs_arr.size()
	var propp_ex_count: int = 0
	var ex_schema_ok: bool = true
	var ex_formulas_ok: bool = true
	var bad_formula_msg: String = ""
	var has_kolobok: bool = false
	var has_fox: bool = false
	var has_swan_geese: bool = false
	var valid_cats: Array[String] = ["propp_appendix_iii", "non_wonder_folk", "modern"]
	if propp_ex_var is Array:
		var propp_ex_arr: Array = propp_ex_var
		propp_ex_count = propp_ex_arr.size()
		for ex_var: Variant in propp_ex_arr:
			if not (ex_var is Dictionary):
				ex_schema_ok = false
				continue
			var ex_d: Dictionary = ex_var
			if not _is_worked_example_valid(ex_d, valid_cats):
				ex_schema_ok = false
			var title_s: String = str(ex_d.get("title", "")).strip_edges()
			var form_s: String = str(ex_d.get("formula_string", "")).strip_edges()
			var lower_t: String = title_s.to_lower()
			has_kolobok = has_kolobok or lower_t.contains("kolobok")
			has_fox = has_fox or lower_t.contains("fox")
			has_swan_geese = has_swan_geese or lower_t.contains("swan-geese")
			var p_var: Variant = _tools_script.call(&"parse_propp_formula", form_s)
			var p_res: Dictionary = p_var if p_var is Dictionary else {}
			if not bool(p_res.get("valid", false)):
				ex_formulas_ok = false
				if bad_formula_msg.is_empty():
					bad_formula_msg = "%s -> %s" % [title_s, str(p_res.get("errors", []))]
	_check(propp_func_count == 32, "Propp 32 functions")
	_check(propp_ex_count >= 45, "Propp >= 45 worked examples (got %d)" % propp_ex_count)
	_check(ex_schema_ok, "All worked_examples match required schema")
	_check(ex_formulas_ok, "All worked_examples parse cleanly (%s)" % bad_formula_msg)
	_check(has_kolobok, "Worked examples include Kolobok")
	_check(has_fox, "Worked examples include Fox tale")
	_check(has_swan_geese, "Worked examples include Swan-Geese")

	var fw_var: Variant = _data_store.get(&"frameworks_data")
	var fw_dict: Dictionary = fw_var if fw_var is Dictionary else {}
	var expected_fws: Array[String] = [
		"campbell", "harmon", "propp", "borges", "booker",
		"vonnegut", "polti", "aristotle", "save_the_cat", "act_structures"
	]
	for fw_key: String in expected_fws:
		_check(fw_dict.has(fw_key), "frameworks.json contains '%s'" % fw_key)
		var item_v: Variant = fw_dict.get(fw_key)
		var item_d: Dictionary = item_v if item_v is Dictionary else {}
		_check(
			not str(item_d.get("name_ru", "")).strip_edges().is_empty(),
			"frameworks.json '%s' has name_ru" % fw_key
		)

	var stc_ru_name: String = str(_data_store.call(&"get_framework_name", "save_the_cat", "ru"))
	_check(
		not stc_ru_name.is_empty() and stc_ru_name != "save_the_cat",
		"DataStore.get_framework_name('save_the_cat', 'ru') returns RU name"
	)
	var act_subs_v: Variant = _data_store.call(&"get_framework_subtypes", "act_structures", "ru")
	var act_subs: Array = act_subs_v if act_subs_v is Array else []
	_check(act_subs.size() == 3, "act_structures has 3 RU subtypes (got %d)" % act_subs.size())

	var gdd_var: Variant = _data_store.get(&"one_page_gdd_data")
	var gdd_dict: Dictionary = gdd_var if gdd_var is Dictionary else {}
	_check(
		not gdd_dict.is_empty() and gdd_dict.has("template_sections")
		and gdd_dict.has("filled_example"),
		"one_page_gdd.json loaded with template_sections + filled_example"
	)

	var craft_var: Variant = _data_store.get(&"craft_lessons")
	var craft_dict: Dictionary = craft_var if craft_var is Dictionary else {}
	_check(craft_dict.has("stranger_things"), "craft_lessons.json has stranger_things")
	_check(craft_dict.has("shklovsky_screenwriting"), "craft_lessons.json has shklovsky")

	var bb_var: Variant = _data_store.get(&"book_boulevard")
	var bb_dict: Dictionary = bb_var if bb_var is Dictionary else {}
	_check(not bb_dict.is_empty(), "book_boulevard.json loaded non-empty")

	var ep1_var: Variant = _data_store.call(&"load_breakdown", "hl2_ep1")
	var ep2_var: Variant = _data_store.call(&"load_breakdown", "hl2_ep2")
	var ep1: Dictionary = ep1_var if ep1_var is Dictionary else {}
	var ep2: Dictionary = ep2_var if ep2_var is Dictionary else {}
	_check(not ep1.is_empty(), "hl2_ep1_breakdown.json loaded")
	_check(not ep2.is_empty(), "hl2_ep2_breakdown.json loaded")


## Tests beat roller bounds (1..55), merge%, and backtracking trigger on beat #31.
func _test_beat_roller() -> void:
	var no_merge_var: Variant = _tools_script.call(&"roll_beat_sequence", 55, 0.0)
	var no_merge: Array = no_merge_var if no_merge_var is Array else []
	_check(no_merge.size() == 55, "roll_beat_sequence(55, 0.0) returns 55 rows")
	var valid_bounds: bool = true
	var any_merged_on_zero: bool = false
	for row_var: Variant in no_merge:
		var row: Dictionary = row_var if row_var is Dictionary else {}
		var bids_var: Variant = row.get("beat_ids")
		var bids: Array = bids_var if bids_var is Array else []
		if bids.size() != 1:
			any_merged_on_zero = true
		for b_var: Variant in bids:
			var b_id: int = int(b_var)
			if b_id < 1 or b_id > 55:
				valid_bounds = false
		var has_bt: bool = bool(row.get("has_backtracking", false))
		if has_bt != bids.has(31):
			_fail("Backtracking flag mismatch on row: %s" % str(row))
	_check(valid_bounds, "All rolled beat IDs strictly within 1..55")
	_check(not any_merged_on_zero, "merge_pct=0 produces single-beat rows")

	var full_merge_var: Variant = _tools_script.call(&"roll_beat_sequence", 55, 100.0)
	var full_merge: Array = full_merge_var if full_merge_var is Array else []
	var all_merged: bool = not full_merge.is_empty()
	var saw_triple: bool = false
	for row_var: Variant in full_merge:
		var row: Dictionary = row_var if row_var is Dictionary else {}
		var bids_var: Variant = row.get("beat_ids")
		var bids: Array = bids_var if bids_var is Array else []
		if bids.size() < 2 or bids.size() > 3:
			all_merged = false
		var uniq_map: Dictionary = {}
		for b_var: Variant in bids:
			uniq_map[int(b_var)] = true
		if uniq_map.size() != bids.size():
			all_merged = false
		if bids.size() == 3:
			saw_triple = true
	_check(all_merged, "merge_pct=100 produces 2..3 distinct merged beats")
	_check(saw_triple, "merge_pct=100 produces at least one 3-beat merge across 55 rows")

	var saw_31: bool = false
	var bt_trigger_ok: bool = false
	for _attempt: int in range(25):
		var roll_var: Variant = _tools_script.call(&"roll_beat_sequence", 55, 50.0)
		var roll: Array = roll_var if roll_var is Array else []
		for row_var: Variant in roll:
			var row: Dictionary = row_var if row_var is Dictionary else {}
			var bids_var: Variant = row.get("beat_ids")
			var bids: Array = bids_var if bids_var is Array else []
			if bids.has(31):
				saw_31 = true
				bt_trigger_ok = bool(row.get("has_backtracking", false))
				break
		if saw_31:
			break
	_check(saw_31 and bt_trigger_ok, "Beat #31 triggers has_backtracking=true")


## Tests Propp algebraic formula parser on valid and invalid inputs.
func _test_propp_parser() -> void:
	var valid_var: Variant = _tools_script.call(
		&"parse_propp_formula",
		"α β³ γ¹ δ¹ A¹ B¹ ↑ H¹ I¹ K⁴ ↓ Pr¹ Rs¹ W*"
	)
	var valid_res: Dictionary = valid_var if valid_var is Dictionary else {}
	_check(bool(valid_res.get("valid", false)), "Valid Propp formula parses cleanly")
	var tokens_var: Variant = valid_res.get("tokens")
	var tok_count: int = 0
	if tokens_var is Array:
		var tokens_arr: Array = tokens_var
		tok_count = tokens_arr.size()
	_check(tok_count == 14, "Propp formula parsed 14 tokens (got %d)" % tok_count)
	var beats_var: Variant = valid_res.get("suggested_beats")
	var beat_count: int = 0
	if beats_var is Array:
		var beats_arr: Array = beats_var
		beat_count = beats_arr.size()
	_check(beat_count > 0, "Propp formula produced suggested beats (%d)" % beat_count)

	for bad_case: Array in [
		["", "Empty Propp formula flagged invalid"],
		["α ZZZ W", "Parser rejects bogus token 'ZZZ'"],
		["α Alice W", "Parser rejects bogus word 'Alice'"]
	]:
		var bad_v: Variant = _tools_script.call(&"parse_propp_formula", str(bad_case[0]))
		var bad_d: Dictionary = bad_v if bad_v is Dictionary else {}
		_check(not bool(bad_d.get("valid", true)), str(bad_case[1]))

	var ok_cases: Array[Array] = [
		["(D¹ E_neg F_neg)×3", 3, "Parser handles grouped repeat (D¹ E_neg F_neg)×3"],
		[
			"Move 1: α A¹ ↑ H¹ I¹ K⁴ ↓ | Move 2: § M N Q T³ U W*", 14,
			"Parser handles Move 1/Move 2 and § symbol"
		],
		[
			"Move 1-2: α A^xvii ↑ { *D⁴ E⁴ F₉⁶ ; d⁷ E_neg⁷ F_neg } [ H¹ I¹ ]³ KF² W_*^*", 13,
			"Parser accepts authentic Appendix III notations"
		]
	]
	for ok_case: Array in ok_cases:
		var res_v: Variant = _tools_script.call(&"parse_propp_formula", str(ok_case[0]))
		var res_d: Dictionary = res_v if res_v is Dictionary else {}
		var toks: Array = res_d.get("tokens") if res_d.get("tokens") is Array else []
		var errs: Array = res_d.get("errors") if res_d.get("errors") is Array else []
		_check(
			bool(res_d.get("valid", false)) and errs.is_empty() and toks.size() == int(ok_case[1]),
			"%s (toks=%d, errs=%s)" % [str(ok_case[2]), toks.size(), str(errs)]
		)


## Tests ProppLabTab scene instantiation, category filtering, search, and GenreNote visibility.
func _test_propp_lab_scene() -> void:
	var packed_res: Resource = ResourceLoader.load("res://scenes/tabs/propp_lab_tab.tscn")
	_check(packed_res is PackedScene, "propp_lab_tab.tscn loads")
	if not (packed_res is PackedScene):
		return
	var packed: PackedScene = packed_res
	var lab_ui: Node = packed.instantiate()
	root.add_child(lab_ui)
	var base: String = "MainVBox/SubViewTabs/ExamplesView/"
	var search_edit: LineEdit = lab_ui.get_node_or_null(base + "ExamplesFilterRow/ExampleSearchEdit")
	var cat_opt: OptionButton = lab_ui.get_node_or_null(
		base + "ExamplesFilterRow/ExampleCategoryOption"
	)
	var count_lbl: Label = lab_ui.get_node_or_null(base + "ExamplesFilterRow/ExampleCountLabel")
	var ex_opt: OptionButton = lab_ui.get_node_or_null(base + "ExamplesTopRow/ExampleOption")
	var genre_panel: PanelContainer = lab_ui.get_node_or_null(base + "GenreNotePanel")
	var nodes_ok: bool = (
		search_edit != null and cat_opt != null and count_lbl != null
		and ex_opt != null and genre_panel != null
	)
	_check(nodes_ok, "ProppLabTab filter and genre note nodes present")
	if not nodes_ok:
		lab_ui.queue_free()
		return

	var total_count: int = ex_opt.item_count
	_check(
		count_lbl.text == "%d / %d" % [total_count, total_count],
		"ProppLabTab ExampleCountLabel shows %d / %d initially" % [total_count, total_count]
	)
	cat_opt.select(2)
	lab_ui.call(&"_on_example_category_selected", 2)
	_check(str(cat_opt.get_item_metadata(2)) == "non_wonder_folk", "Category 2 is non_wonder_folk")
	if ex_opt.item_count > 0:
		_check(genre_panel.visible, "GenreNotePanel visible for non_wonder_folk tale")
	cat_opt.select(3)
	lab_ui.call(&"_on_example_category_selected", 3)
	if ex_opt.item_count > 0:
		_check(not genre_panel.visible, "GenreNotePanel hidden for modern tale without genre_note")
	cat_opt.select(0)
	lab_ui.call(&"_on_example_category_selected", 0)
	search_edit.text = "zzzz_nonexistent_query"
	lab_ui.call(&"_on_example_filter_changed", search_edit.text)
	_check(
		ex_opt.item_count == 0 and count_lbl.text == "0 / %d" % total_count
		and not genre_panel.visible,
		"ProppLabTab handles empty filter result gracefully"
	)
	lab_ui.queue_free()


## Validates required schema keys and non-empty segments of a worked example dictionary.
func _is_worked_example_valid(ex_d: Dictionary, valid_cats: Array[String]) -> bool:
	var ok: bool = valid_cats.has(str(ex_d.get("category", "")).strip_edges())
	for req_key: String in ["title", "source", "formula_string"]:
		ok = ok and not str(ex_d.get(req_key, "")).strip_edges().is_empty()
	for opt_key: String in ["afanasyev_old", "afanasyev_new", "propp_ref", "genre_note"]:
		ok = ok and ex_d.has(opt_key)
	var segs_v: Variant = ex_d.get("segments")
	if not ok or not (segs_v is Array):
		return false
	var segs_a: Array = segs_v
	if segs_a.is_empty():
		return false
	for seg_v: Variant in segs_a:
		if not (seg_v is Dictionary):
			return false
		var seg_d: Dictionary = seg_v
		for sk: String in ["story_text", "formula_token", "function_name", "explanation"]:
			if str(seg_d.get(sk, "")).strip_edges().is_empty():
				return false
	return true


## Tests bilingual EN/RU localization lookup via Loc.t().
func _test_localization() -> void:
	var loc_res: Variant = ResourceLoader.load("res://scripts/ui/loc.gd")
	var loc_script: GDScript = loc_res if loc_res is GDScript else null
	_check(loc_script != null, "Loc script loaded")
	if loc_script == null:
		return
	var en_set: String = str(loc_script.call(&"t", "tab_settings", "en"))
	var ru_set: String = str(loc_script.call(&"t", "tab_settings", "ru"))
	var en_title: String = str(loc_script.call(&"t", "app_title", "en"))
	var ru_title: String = str(loc_script.call(&"t", "app_title", "ru"))
	_check(en_set == "Settings", "Loc.t EN tab_settings == Settings")
	_check(ru_set == "Настройки", "Loc.t RU tab_settings == Настройки")
	_check(not ru_title.is_empty() and ru_title != en_title, "Loc.t RU app_title differs from EN")
	for new_key: String in [
		"tab_projects", "no_active_project", "create_open_project_btn",
		"roll_to_bank_btn", "export_one_page_gdd_btn", "subtab_gdd", "all_general",
		"propp_ex_search_ph", "propp_cat_all", "propp_cat_appendix",
		"propp_cat_folk", "propp_cat_modern", "propp_genre_note_prefix", "propp_no_matches",
		"card_synopsis_lbl", "synopsis_ph", "color_filter_all", "color_tag_red",
		"matrix_search_ph", "bulk_send_bank_btn", "bulk_color_btn",
		"shrink_guard_title", "shrink_guard_confirm_btn", "cancel_btn"
	]:
		var en_v: String = str(loc_script.call(&"t", new_key, "en"))
		var ru_v: String = str(loc_script.call(&"t", new_key, "ru"))
		_check(
			not en_v.is_empty() and en_v != new_key and not ru_v.is_empty() and ru_v != en_v,
			"Loc.t EN/RU verified for '%s'" % new_key
		)


## Tests Stage 3 prompt assembly with Aristotle framework and strict user lore preservation.
func _test_ai_prompt_builder() -> void:
	var beats_rows: Array[Dictionary] = [
		{"beat_ids": [1, 25, 26], "notes": "Sewer grate ambush"}
	]
	var bt_mods: Array[String] = ["Add new enemies."]
	var lore: Dictionary = {
		"world": "Submerged Soviet hydro-plant",
		"enemies": "Bio-mechanical divers",
		"protagonist": "Engineer Volkov with harpoon",
		"story_mission": "Restore turbine pressure before flood",
		"tone_constraints": "Claustrophobic industrial dread",
		"strict_user_lore": true
	}
	var res_var: Variant = _ai_backend.call(
		&"assemble_full_prompt",
		beats_rows,
		lore,
		"aristotle",
		"Plot (Mythos)",
		bt_mods,
		"en"
	)
	var res: Dictionary = res_var if res_var is Dictionary else {}
	var sys_txt: String = str(res.get("system", ""))
	var usr_txt: String = str(res.get("user", ""))
	var preview: String = str(res.get("combined_preview", ""))
	_check(
		sys_txt.contains("ARISTOTLE") and sys_txt.contains("peripeteia"),
		"assemble_full_prompt activates Aristotle framework and subtype details"
	)
	_check(
		sys_txt.contains("STRICT USER LORE") and usr_txt.contains("Engineer Volkov"),
		"assemble_full_prompt preserves user lore under strict_user_lore"
	)
	_check(
		preview.contains("=== SYSTEM ===") and preview.contains("=== USER ==="),
		"assemble_full_prompt builds Stage 3 combined preview"
	)

	var matrix_rows: Array[Dictionary] = [
		{
			"act": 0, "row": 0, "col": 0,
			"custom_title": "Laser Corridor", "beat_ids": [], "notes": "Timing jump"
		},
		{
			"act": 1, "row": 0, "col": 0,
			"custom_title": "", "beat_ids": [12], "notes": "Citadel reveal"
		}
	]
	var empty_mods: Array[String] = []
	var m_res_v: Variant = _ai_backend.call(
		&"assemble_full_prompt", matrix_rows, lore, "save_the_cat", "Midpoint", empty_mods, "en"
	)
	var m_res: Dictionary = m_res_v if m_res_v is Dictionary else {}
	var m_sys: String = str(m_res.get("system", ""))
	var m_usr: String = str(m_res.get("user", ""))
	var pos_act1: int = m_usr.find("ACT 1:")
	var pos_custom: int = m_usr.find("Laser Corridor")
	var pos_act2: int = m_usr.find("ACT 2:")
	_check(
		pos_act1 >= 0 and pos_custom > pos_act1 and pos_act2 > pos_custom,
		"Matrix prompt orders ACT 1 -> custom beat -> ACT 2"
	)
	_check(m_sys.contains("SAVE THE CAT"), "assemble_full_prompt supports save_the_cat")

	var act_res_v: Variant = _ai_backend.call(
		&"assemble_full_prompt", matrix_rows, lore, "act_structures", "four_act", empty_mods, "en"
	)
	var act_res: Dictionary = act_res_v if act_res_v is Dictionary else {}
	var act_sys: String = str(act_res.get("system", ""))
	_check(
		act_sys.contains("3, 4 & 5-ACT STORY STRUCTURES") and act_sys.contains("Kishotenketsu"),
		"assemble_full_prompt supports act_structures"
	)


## Tests VideoClipPlayer V2 defaults: muted on load, 16:9 AspectRatioContainer, 5x speed.
func _test_video_clip_player_defaults() -> void:
	var packed_res: Resource = ResourceLoader.load("res://scenes/ui/video_clip_player.tscn")
	_check(packed_res is PackedScene, "video_clip_player.tscn loads")
	if not (packed_res is PackedScene):
		return
	var packed: PackedScene = packed_res
	var player_ui: Node = packed.instantiate()
	root.add_child(player_ui)
	var mute_btn: Button = player_ui.get_node_or_null("MainVBox/ControlsRow/MuteBtn")
	var vsp: VideoStreamPlayer = player_ui.get_node_or_null(
		"MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer"
	)
	var aspect: AspectRatioContainer = player_ui.get_node_or_null(
		"MainVBox/VideoFrame/AspectContainer"
	)
	_check(mute_btn != null and mute_btn.button_pressed, "VideoClipPlayer muted by default")
	_check(vsp != null and vsp.volume_db <= -79.0, "VideoStreamPlayer volume_db == -80")
	_check(aspect != null and absf(aspect.ratio - 1.7778) < 0.01, "AspectRatioContainer is 16:9")
	player_ui.call(&"set_playback_speed", 5.0)
	var spd: float = float(player_ui.call(&"get_playback_speed"))
	_check(absf(spd - 5.0) < 0.01 and absf(vsp.speed_scale - 5.0) < 0.01, "5.0x speed supported")
	player_ui.queue_free()


## Tests pacing analytics math on synthetic data and HL2 breakdowns.
func _test_pacing_stats() -> void:
	var synthetic: Dictionary = {
		"video_id": "synth",
		"duration_sec": 100,
		"entries": [
			{"time_sec": 0, "end_sec": 40, "beat_ids": [1, 2]},
			{"time_sec": 40, "end_sec": 100, "beat_ids": [2, 26]}
		]
	}
	var stats_var: Variant = _tools_script.call(&"compute_breakdown_stats", synthetic)
	var stats: Dictionary = stats_var if stats_var is Dictionary else {}
	_check(int(stats.get("total_beats", 0)) == 4, "Pacing total_beats == 4")
	_check(int(stats.get("unique_beats_count", 0)) == 3, "Pacing unique_beats_count == 3")
	var avg_spb: float = float(stats.get("avg_seconds_per_beat", 0.0))
	_check(absf(avg_spb - 25.0) < 0.01, "Pacing avg_seconds_per_beat == 25.0")
	var freq_var: Variant = stats.get("beat_frequency")
	var freq: Dictionary = freq_var if freq_var is Dictionary else {}
	_check(int(freq.get(2, 0)) == 2, "Pacing beat_frequency[2] == 2")

	var ep2_var: Variant = _data_store.call(&"load_breakdown", "hl2_ep2")
	var ep2: Dictionary = ep2_var if ep2_var is Dictionary else {}
	var ep2_stats_var: Variant = _tools_script.call(&"compute_breakdown_stats", ep2)
	var ep2_stats: Dictionary = ep2_stats_var if ep2_stats_var is Dictionary else {}
	_check(int(ep2_stats.get("total_beats", 0)) > 0, "HL2:EP2 pacing stats non-zero")


## Tests Beat Studio session save/load round-trip and Markdown export.
func _test_session_and_markdown_export() -> void:
	var payload: Dictionary = {
		"context": "Smoke test Ravenholm corridor",
		"framework_id": "harmon",
		"beats": [{"beat_ids": [1, 25], "notes": "Test note"}]
	}
	var saved_path: String = str(_data_store.call(&"save_session", "smoke_test_session", payload))
	_check(
		not saved_path.is_empty() and FileAccess.file_exists(saved_path),
		"save_session writes file"
	)

	var sessions_var: Variant = _data_store.call(&"list_sessions")
	var sessions: Array = sessions_var if sessions_var is Array else []
	_check(sessions.has("smoke_test_session"), "list_sessions lists saved session")

	var loaded_var: Variant = _data_store.call(&"load_session", "smoke_test_session")
	var loaded: Dictionary = loaded_var if loaded_var is Dictionary else {}
	_check(
		str(loaded.get("context", "")) == "Smoke test Ravenholm corridor",
		"load_session round-trips payload"
	)

	var default_dl: String = str(_tools_script.call(&"get_default_md_export_dir"))
	var active_md_dir: String = str(_data_store.get(&"md_export_dir"))
	_check(
		not default_dl.is_empty() and active_md_dir == default_dl,
		"DataStore.md_export_dir defaults to Downloads (%s)" % default_dl
	)
	var md_path: String = str(
		_data_store.call(&"export_markdown", "smoke_test_export.md", "# Smoke Test\nOK\n")
	)
	_check(
		not md_path.is_empty() and md_path.begins_with(active_md_dir)
		and FileAccess.file_exists(md_path),
		"export_markdown writes .md into md_export_dir"
	)
	if FileAccess.file_exists(md_path):
		var md_txt: String = FileAccess.get_file_as_string(md_path)
		_check(md_txt.contains("# Smoke Test"), "export_markdown content verified")

	_remove_user_file(saved_path)
	_remove_user_file(md_path)


## Tests Project CRUD, duplication, One-Page GDD Markdown formatting, and cleanup.
func _test_projects_crud_and_gdd_export() -> void:
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created_v: Variant = _data_store.call(
		&"create_project", "Smoke Slice", 3, 4, 5, "Escape the flooded lab"
	)
	var created: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(created.get("id", ""))
	_check(not proj_id.is_empty(), "DataStore.create_project returns valid ID")

	var payload: Dictionary = {
		"framework_id": "save_the_cat",
		"subtype": "Midpoint",
		"matrix": {
			"act_count": 3,
			"cols_per_act": 4,
			"rows": 5,
			"cells": {
				"a0_r0_c0": {
					"custom_title": "Valve Lock",
					"beat_ids": [3],
					"notes": "Introduce wrench friction",
					"locked": false,
					"is_custom": true
				}
			}
		}
	}
	var saved_path: String = str(_data_store.call(&"save_project", proj_id, payload))
	_check(not saved_path.is_empty() and FileAccess.file_exists(saved_path), "save_project writes")

	var loaded_v: Variant = _data_store.call(&"load_project", proj_id)
	var loaded: Dictionary = loaded_v if loaded_v is Dictionary else {}
	_check(str(loaded.get("title", "")) == "Smoke Slice", "load_project round-trips title")

	var list_v: Variant = _data_store.call(&"list_projects")
	var list_arr: Array = list_v if list_v is Array else []
	var found_in_list: bool = false
	for item_v: Variant in list_arr:
		if item_v is Dictionary:
			var item_d: Dictionary = item_v
			if str(item_d.get("id", "")) == proj_id:
				found_in_list = true
	_check(found_in_list, "list_projects includes created project")

	var dup_v: Variant = _data_store.call(&"duplicate_project", proj_id)
	var dup: Dictionary = dup_v if dup_v is Dictionary else {}
	var dup_id: String = str(dup.get("id", ""))
	_check(
		not dup_id.is_empty() and dup_id != proj_id
		and str(dup.get("title", "")).contains("(Copy)"),
		"duplicate_project creates distinct copy"
	)

	var gdd_en: String = str(_tools_script.call(&"format_one_page_gdd_markdown", loaded, "en"))
	var gdd_ru: String = str(_tools_script.call(&"format_one_page_gdd_markdown", loaded, "ru"))
	_check(
		gdd_en.contains("Smoke Slice") and gdd_en.contains("Valve Lock")
		and gdd_en.contains("Act 1"),
		"format_one_page_gdd_markdown EN formats project + matrix"
	)
	_check(
		gdd_ru.contains("Одностраничный GDD") and gdd_ru.contains("Акт 1"),
		"format_one_page_gdd_markdown RU formats localized headers"
	)

	_data_store.call(&"set_active_project", proj_id)
	_check(
		str(_data_store.get(&"active_project_id")) == proj_id,
		"set_active_project sets active_project_id"
	)
	var del_ok: bool = bool(_data_store.call(&"delete_project", proj_id))
	var del_dup_ok: bool = bool(_data_store.call(&"delete_project", dup_id))
	_check(del_ok and del_dup_ok, "delete_project cleans up test projects")
	_data_store.call(&"set_active_project", prev_active)


## Tests JSONL breakdown dataset export and validates JSON lines.
func _test_jsonl_export() -> void:
	var res_var: Variant = _data_store.call(&"export_breakdowns_jsonl", "smoke_test_dataset.jsonl")
	var res: Dictionary = res_var if res_var is Dictionary else {}
	var err_str: String = str(res.get("error", ""))
	var out_path: String = str(res.get("path", ""))
	var rec_count: int = int(res.get("record_count", 0))
	_check(err_str.is_empty(), "export_breakdowns_jsonl has no error")
	_check(rec_count > 0, "export_breakdowns_jsonl wrote %d records" % rec_count)
	_check(FileAccess.file_exists(out_path), "JSONL file exists on disk")

	if FileAccess.file_exists(out_path):
		var raw: String = FileAccess.get_file_as_string(out_path)
		var lines: PackedStringArray = raw.split("\n", false)
		var parsed_ok: bool = not lines.is_empty()
		for line: String in lines:
			var obj: Variant = JSON.parse_string(line)
			if not (obj is Dictionary):
				parsed_ok = false
				break
		_check(parsed_ok, "Every JSONL line parses as a valid JSON object (%d lines)" % lines.size())
		_remove_user_file(out_path)


## Starts async hardware probe verification triggered by AISettingsTab becoming visible.
func _start_hardware_probe_test() -> void:
	_phase = Phase.HARDWARE_PROBE
	_phase_elapsed = 0.0
	_main_thread_id = OS.get_thread_caller_id()
	_hw_probe_tab = V2ChecksCls.start_hardware_probe_tab(
		root, _ai_backend, _on_hardware_probe_ready
	)
	if _hw_probe_tab == null and not (_ai_backend.get(&"ollama") is Node):
		_fail("AIBackend.ollama missing for async hardware probe test")
		_start_ollama_tags_test()


## Verifies async hardware probe delivers snapshot on main thread and populates caches.
func _on_hardware_probe_ready(snapshot: Dictionary) -> void:
	if _phase != Phase.HARDWARE_PROBE:
		return
	V2ChecksCls.cleanup_hardware_probe_tab(_ai_backend, null, _on_hardware_probe_ready)
	V2ChecksCls.verify_hardware_probe_ready(
		root, _ai_backend, _hw_probe_tab, snapshot, _main_thread_id, _check
	)
	_hw_probe_tab = null
	_start_ollama_tags_test()


## Starts live Ollama `/api/tags` probe.
func _start_ollama_tags_test() -> void:
	_phase = Phase.OLLAMA_TAGS
	_phase_elapsed = 0.0
	_events.connect(&"ollama_status_changed", _on_ollama_status_changed)
	_events.connect(&"models_loaded", _on_models_loaded)
	_events.connect(&"token_received", _on_token_received)
	_events.connect(&"generation_finished", _on_generation_finished)
	_events.connect(&"generation_error", _on_generation_error)
	_ai_backend.call(&"check_ollama_connection")


## Handles Ollama daemon status response from `/api/tags`.
func _on_ollama_status_changed(connected: bool, error_message: String) -> void:
	if _phase != Phase.OLLAMA_TAGS:
		return
	_check(connected, "Ollama /api/tags connected (%s)" % error_message)
	if not connected:
		_finish_and_quit()


## Handles Ollama installed model list and launches streaming chat on test model.
func _on_models_loaded(models: Array[String]) -> void:
	if _phase != Phase.OLLAMA_TAGS:
		return
	_check(models.has(TEST_OLLAMA_MODEL), "Ollama has %s installed" % TEST_OLLAMA_MODEL)
	if not models.has(TEST_OLLAMA_MODEL):
		_finish_and_quit()
		return

	_phase = Phase.OLLAMA_STREAM
	_phase_elapsed = 0.0
	_stream_token_count = 0
	_stream_response_text = ""
	_data_store.set(&"provider", "ollama")
	_data_store.set(&"ollama_model", TEST_OLLAMA_MODEL)
	_ai_backend.call(
		&"generate_from_prompts",
		"Reply concisely in plain English.",
		"Say hello in 5 words.",
		0.2
	)


## Counts streamed NDJSON tokens from Ollama `/api/chat`.
func _on_token_received(token: String) -> void:
	if _phase != Phase.OLLAMA_STREAM:
		return
	_stream_token_count += 1
	_stream_response_text += token


## Verifies streamed output and triggers `keep_alive: 0` VRAM eviction.
func _on_generation_finished(full_response: String) -> void:
	if _phase != Phase.OLLAMA_STREAM:
		return
	_check(_stream_token_count >= 1, "Ollama streamed %d tokens" % _stream_token_count)
	_check(
		not full_response.strip_edges().is_empty(),
		"Ollama response non-empty (len=%d)" % full_response.length()
	)

	_phase = Phase.OLLAMA_EVICT
	_phase_elapsed = 0.0
	var ollama_var: Variant = _ai_backend.get(&"ollama")
	if ollama_var is Node:
		var ollama_node: Node = ollama_var
		ollama_node.call(&"evict_model_from_vram", TEST_OLLAMA_MODEL)
	else:
		_fail("AIBackend.ollama missing")
		_finish_and_quit()


## Fails test if Ollama streaming emits an error.
func _on_generation_error(error_message: String) -> void:
	if _phase == Phase.OLLAMA_STREAM:
		_fail("Ollama generation error: %s" % error_message)
		_finish_and_quit()


## Queries Ollama `/api/ps` to confirm model eviction after `keep_alive: 0`.
func _start_ps_check() -> void:
	_phase = Phase.OLLAMA_PS_CHECK
	_phase_elapsed = 0.0
	_ps_http = HTTPRequest.new()
	root.add_child(_ps_http)
	_ps_http.request_completed.connect(_on_ps_completed)
	var err: Error = _ps_http.request("http://127.0.0.1:11434/api/ps")
	if err != OK:
		_fail("Failed to query /api/ps (err=%d)" % err)
		_finish_and_quit()


## Validates `/api/ps` response shows `TEST_OLLAMA_MODEL` evicted from VRAM.
func _on_ps_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if _ps_http != null:
		_ps_http.queue_free()
		_ps_http = null
	_check(result == HTTPRequest.RESULT_SUCCESS and response_code == 200, "Ollama /api/ps HTTP 200")
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	var evicted: bool = false
	if parsed is Dictionary:
		var ps_dict: Dictionary = parsed
		var models_var: Variant = ps_dict.get("models")
		if models_var is Array:
			var models_arr: Array = models_var
			var still_loaded: bool = false
			for m_var: Variant in models_arr:
				if m_var is Dictionary:
					var m_dict: Dictionary = m_var
					var m_name: String = str(m_dict.get("name", ""))
					if m_name == TEST_OLLAMA_MODEL:
						still_loaded = true
			evicted = not still_loaded
	_check(evicted, "keep_alive:0 evicted %s from VRAM" % TEST_OLLAMA_MODEL)
	_finish_and_quit()


## Finds the first MP4 clip path from `video_clips_manifest` or `res://assets/clips/`.
func _find_sample_clip_path() -> String:
	var manifest_var: Variant = _data_store.get(&"video_clips_manifest")
	var manifest: Dictionary = manifest_var if manifest_var is Dictionary else {}
	var clips_var: Variant = manifest.get("clips")
	if clips_var is Dictionary:
		var clips_dict: Dictionary = clips_var
		for key_var: Variant in clips_dict.keys():
			var item_var: Variant = clips_dict[key_var]
			if item_var is Dictionary:
				var item_dict: Dictionary = item_var
				var p: String = str(item_dict.get("clip_path", ""))
				if not p.is_empty() and FileAccess.file_exists(p):
					return p
	var dir: DirAccess = DirAccess.open("res://assets/clips")
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while not entry.is_empty():
			if not dir.current_is_dir() and entry.ends_with(".mp4"):
				dir.list_dir_end()
				return "res://assets/clips/" + entry
			entry = dir.get_next()
		dir.list_dir_end()
	return ""


## Deletes a temporary `user://` test artifact if present.
func _remove_user_file(user_path: String) -> void:
	if user_path.is_empty():
		return
	var abs_path: String = ProjectSettings.globalize_path(user_path)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


## Records pass or fail for a single assertion and logs it.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_fail(label)


## Records a failure and logs it.
func _fail(label: String) -> void:
	_failures += 1
	printerr("[FAIL] %s" % label)


## Restores saved settings, prints summary, and exits with status code.
func _finish_and_quit() -> void:
	_phase = Phase.DONE
	if _data_store != null:
		_data_store.set(&"provider", _saved_provider)
		_data_store.set(&"ollama_model", _saved_ollama_model)
		_data_store.call(&"save_settings")
	print("=== Smoke Test Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
