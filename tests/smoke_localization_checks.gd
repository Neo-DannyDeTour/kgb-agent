## Runtime EN/RU localization smoke checks invoked from `tests/smoke_v2_checks.gd`.
extends RefCounted


## Verifies runtime EN/RU switching across Loc, DataStore, Breakdowns, Propp, and Frameworks.
static func run_all(_root: Node, data_store: Node, check_fn: Callable) -> void:
	var loc_cls: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	check_fn.call(loc_cls != null, "Localization: Loc script loads cleanly")
	if loc_cls == null:
		return

	var prev_lang: String = str(data_store.get("language"))

	# 1. Verify newly added LocV2 keys resolve cleanly in both EN and RU.
	data_store.set("language", "en")
	var en_stop: String = str(loc_cls.call("t", "script_stop_ai_btn", "en"))
	check_fn.call(en_stop == "Stop AI", "Localization: EN Loc.t('script_stop_ai_btn') resolves")
	var en_gdd: String = str(loc_cls.call("t", "gdd_no_data", "en"))
	check_fn.call(
		en_gdd.find("One-Page GDD") >= 0,
		"Localization: EN Loc.t('gdd_no_data') resolves"
	)

	data_store.set("language", "ru")
	var ru_stop: String = str(loc_cls.call("t", "script_stop_ai_btn", "ru"))
	check_fn.call(
		ru_stop != "Stop AI" and not ru_stop.is_empty(),
		"Localization: RU Loc.t('script_stop_ai_btn') translates"
	)
	var ru_gdd: String = str(loc_cls.call("t", "gdd_no_data", "ru"))
	check_fn.call(
		ru_gdd != "gdd_no_data" and ru_gdd.find("One-Page GDD") < 0,
		"Localization: RU Loc.t('gdd_no_data') translates"
	)

	# 2. Verify DataStore.get_backtracking_options() switches between EN and RU.
	var en_bt: Array = data_store.call("get_backtracking_options", "en")
	var ru_bt: Array = data_store.call("get_backtracking_options", "ru")
	check_fn.call(
		en_bt.size() == 14 and ru_bt.size() == 14,
		"Localization: Backtracking options count matches (14)"
	)
	check_fn.call(
		en_bt.size() > 0 and ru_bt.size() > 0 and str(en_bt[0]) != str(ru_bt[0]),
		"Localization: Backtracking options differ in RU vs EN"
	)

	# 3. Verify all 8 built-in breakdowns have EN + RU titles and first-entry labels.
	var bd_ids: Array[String] = [
		"hl2_ep2", "hl2_ep1", "hl2", "hl2_lost_coast",
		"hl2_downfall", "hl1", "black_mesa", "journey"
	]
	var all_bd_ok: bool = true
	for bid: String in bd_ids:
		var bd: Dictionary = data_store.call("load_breakdown", bid)
		var t_en: String = str(bd.get("title", ""))
		var t_ru: String = str(bd.get("title_ru", ""))
		var entries: Array = bd.get("entries", [])
		if t_en.is_empty() or t_ru.is_empty() or entries.is_empty():
			all_bd_ok = false
			break
		var e0: Dictionary = entries[0]
		if str(e0.get("label", "")).is_empty() or str(e0.get("label_ru", "")).is_empty():
			all_bd_ok = false
			break
	check_fn.call(all_bd_ok, "Localization: All 8 breakdowns have EN & RU titles/labels")

	# 4. Verify BeatTimelineEditor locale helper preserves backward compatibility.
	var editor_script: GDScript = (
		ResourceLoader.load("res://scripts/ui/beat_timeline_editor.gd") as GDScript
	)
	var editor: Control = editor_script.new()
	var legacy_entry: Dictionary = {"label": "Legacy EN only", "notes": "Old note"}
	data_store.set("language", "ru")
	check_fn.call(
		str(editor.call("_get_loc_field", legacy_entry, "label")) == "Legacy EN only",
		"Localization: Legacy breakdown entry falls back cleanly in RU"
	)
	editor.call("_set_loc_field", legacy_entry, "label", "Русская правка")
	check_fn.call(
		str(legacy_entry.get("label", "")) == "Legacy EN only"
		and str(legacy_entry.get("label_ru", "")) == "Русская правка",
		"Localization: RU edit writes to label_ru without overwriting EN label"
	)
	editor.free()

	# 5. Verify Propp worked example #51 (Kolobok) has genre_note_ru.
	var propp_dict: Dictionary = data_store.get("propp_data")
	var propp_examples: Array = propp_dict.get("worked_examples", [])
	var kolobok_ok: bool = false
	for ex_v: Variant in propp_examples:
		var ex: Dictionary = ex_v
		if str(ex.get("title", "")).find("Kolobok") >= 0:
			kolobok_ok = not str(ex.get("genre_note_ru", "")).is_empty()
			break
	check_fn.call(kolobok_ok, "Localization: Propp Kolobok has genre_note_ru")

	# 6. Verify newly added review/diff/import localization keys resolve in EN and RU.
	var new_keys: Array[String] = [
		"history_chapter_fallback_fmt",
		"history_restore_full_label_fmt",
		"history_restore_beat_label_fmt",
		"history_restore_chapter_label_fmt",
		"history_restore_script_label_fmt",
		"history_import_screenplay_label_fmt",
		"script_import_err_file_not_found",
		"script_import_err_unsupported_ext_fmt",
		"script_import_err_parse",
		"script_import_err_failed",
		"script_import_err_empty_fdx",
		"script_import_err_fdx_xml_open_fmt",
		"script_import_err_fdx_no_paragraphs",
		"script_import_err_fdx_no_beats",
		"script_import_err_no_scenes_or_beats",
		"script_import_err_invalid_data",
		"script_import_err_no_beats_in_script",
		"script_import_err_no_beats_imported"
	]
	var all_new_ok: bool = true
	for k: String in new_keys:
		var en_v: String = str(loc_cls.call("t", k, "en"))
		var ru_v: String = str(loc_cls.call("t", k, "ru"))
		if en_v == k or ru_v == k or en_v.is_empty() or ru_v.is_empty() or en_v == ru_v:
			all_new_ok = false
			break
	check_fn.call(all_new_ok, "Localization: New diff/history/import keys resolve in EN & RU")

	# Restore original language.
	data_store.set("language", prev_lang)
