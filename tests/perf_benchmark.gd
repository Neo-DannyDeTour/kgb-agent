## Headless performance benchmark and regression verifier for beat lookups and UI list updates.
extends SceneTree

var _data_store: Node = null
var _events: Node = null
var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")
	_events = root.get_node_or_null("Events")


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	if _data_store == null or _events == null:
		print("[ERROR] Required autoloads missing")
		quit(1)
		return true
	_run_benchmarks()
	_run_behavioral_checks()
	print("=== Verification Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _run_benchmarks() -> void:
	print("=== KGB Agent Performance Benchmark ===")
	_bench_datastore_lookups()
	_bench_timeline_editor()
	_bench_beats_library_tab()
	print("=== Benchmark Complete ===")


func _bench_datastore_lookups() -> void:
	var t0: int = Time.get_ticks_usec()
	var checksum: int = 0
	for i: int in range(10000):
		var beat_id: int = (i % 55) + 1
		var lang: String = "ru" if (i % 2 == 1) else "en"
		var title: String = str(_data_store.call(&"get_beat_title", beat_id, lang))
		checksum += title.length()
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[BENCH] DataStore.get_beat_title x10000: %.2f ms (checksum=%d)" % [elapsed_ms, checksum])

	var t1: int = Time.get_ticks_usec()
	var clip_sum: int = 0
	for i: int in range(1000):
		var beat_id: int = (i % 55) + 1
		clip_sum += int(_data_store.call(&"get_beat_clip_count", beat_id))
	var clip_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	print("[BENCH] DataStore.get_beat_clip_count x1000: %.2f ms (sum=%d)" % [clip_ms, clip_sum])


func _bench_timeline_editor() -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	var lib: Node = packed.instantiate()
	root.add_child(lib)
	var editor: Node = lib.get(&"_timeline_editor")
	editor.call(&"_load_breakdown_by_id", "hl2")

	var t0: int = Time.get_ticks_usec()
	for i: int in range(50):
		editor.call(&"_on_entry_label_changed", "Renamed Label %d" % i)
	var label_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[BENCH] BeatTimelineEditor label edit x50 (hl2, 288 rows): %.2f ms" % label_ms)

	var canvas: Control = editor.get(&"_timeline_canvas")
	canvas.size = Vector2(1000.0, 80.0)
	editor.set(&"_selected_idx", 10)
	editor.set(&"_dragging_idx", 10)

	var t1: int = Time.get_ticks_usec()
	for i: int in range(200):
		var mm: InputEventMouseMotion = InputEventMouseMotion.new()
		mm.position = Vector2(100.0 + float(i * 3), 40.0)
		editor.call(&"_on_timeline_gui_input", mm)
	var drag_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	editor.set(&"_dragging_idx", -1)
	print("[BENCH] BeatTimelineEditor marker drag motion x200: %.2f ms" % drag_ms)

	root.remove_child(lib)
	lib.free()


func _bench_beats_library_tab() -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	var lib: Node = packed.instantiate()
	root.add_child(lib)
	var search_edit: LineEdit = lib.get(&"_search_edit")
	var queries: Array[String] = ["a", "be", "bat", "comb", ""]

	var t0: int = Time.get_ticks_usec()
	for i: int in range(50):
		search_edit.text = queries[i % queries.size()]
		lib.call(&"_rebuild_beats_list")
	var search_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[BENCH] BeatsLibraryTab._rebuild_beats_list x50 (mixed): %.2f ms" % search_ms)

	lib.set(&"_selected_beat_id", 1)
	search_edit.text = ""
	lib.call(&"_rebuild_beats_list")
	var stable_queries: Array[String] = ["1", "a", "e", ""]
	var t1: int = Time.get_ticks_usec()
	for i: int in range(50):
		search_edit.text = stable_queries[i % stable_queries.size()]
		lib.call(&"_rebuild_beats_list")
	var stable_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	print("[BENCH] BeatsLibraryTab._rebuild_beats_list x50 (same beat): %.2f ms" % stable_ms)

	root.remove_child(lib)
	lib.free()


func _run_behavioral_checks() -> void:
	print("=== Behavioral Regression Checks ===")
	_check_datastore_caches()
	_check_timeline_incremental_updates()
	_check_library_debounce_and_refresh()


func _check_datastore_caches() -> void:
	var b1_v: Variant = _data_store.call(&"get_all_beats")
	var b2_v: Variant = _data_store.call(&"get_all_beats")
	_check(b1_v is Array and is_same(b1_v, b2_v), "get_all_beats() returns cached array reference")
	var missing_v: Variant = _data_store.call(&"get_beat", 999)
	_check(missing_v is Dictionary and (missing_v as Dictionary).is_empty(), "get_beat(999) == {}")
	_check(
		str(_data_store.call(&"get_beat_title", 999)) == "Beat #999",
		"get_beat_title(999) fallback == 'Beat #999'"
	)

	var counts_match: bool = true
	for beat_id: int in range(1, 56):
		var c_cnt: int = int(_data_store.call(&"get_beat_clip_count", beat_id))
		var clips_v: Variant = _data_store.call(&"get_beat_clips", beat_id)
		var clips_arr: Array = clips_v if clips_v is Array else []
		if c_cnt != clips_arr.size():
			counts_match = false
			break
	_check(counts_match, "get_beat_clip_count() matches get_beat_clips().size() for all 55 beats")

	var base_cnt: int = int(_data_store.call(&"get_beat_clip_count", 2))
	_data_store.call(&"import_custom_clip", "res://icon.png", 2)
	var after_attach: int = int(_data_store.call(&"get_beat_clip_count", 2))
	_data_store.call(&"import_custom_clip", "", 2)
	var after_clear: int = int(_data_store.call(&"get_beat_clip_count", 2))
	_check(
		after_attach == base_cnt + 1 and after_clear == base_cnt,
		"import_custom_clip() invalidates clip count cache on attach and clear"
	)


func _check_timeline_incremental_updates() -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	var lib: Node = packed.instantiate()
	root.add_child(lib)
	var editor: Node = lib.get(&"_timeline_editor")
	editor.call(&"_load_breakdown_by_id", "hl2")
	var entries_list: ItemList = editor.get(&"_entries_list")
	var marker_lbl: Label = editor.get(&"_selected_marker_label")
	var row0_before: String = entries_list.get_item_text(0)
	var row1_before: String = entries_list.get_item_text(1)

	editor.set(&"_selected_idx", 0)
	editor.call(&"_on_entry_label_changed", "Incremental Test Label")
	var row0_after: String = entries_list.get_item_text(0)
	var row1_after: String = entries_list.get_item_text(1)
	_check(
		row0_after != row0_before and row0_after.contains("Incremental Test Label")
		and row1_after == row1_before,
		"Label edit updates only _selected_idx row in _entries_list"
	)
	_check(
		marker_lbl.text.contains("Incremental Test Label"),
		"Label edit updates _selected_marker_label"
	)
	editor.call(&"_refresh_entries_list")
	_check(
		entries_list.get_item_text(0) == row0_after,
		"Incremental row text matches _refresh_entries_list() formatting exactly"
	)

	var cached_dur: float = float(editor.get(&"_cached_duration_sec"))
	_check(cached_dur > 60.0, "BeatTimelineEditor caches hl2 timeline duration > 60s")

	root.remove_child(lib)
	lib.free()


func _check_library_debounce_and_refresh() -> void:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beats_library_tab.tscn")
	var lib: Node = packed.instantiate()
	root.add_child(lib)
	var timer_v: Variant = lib.get(&"_search_debounce_timer")
	_check(
		timer_v is Timer and (timer_v as Timer).one_shot
		and is_equal_approx((timer_v as Timer).wait_time, 0.12),
		"BeatsLibraryTab configures 120ms one-shot debounce Timer"
	)

	var search_edit: LineEdit = lib.get(&"_search_edit")
	search_edit.text = "zzzz_no_match"
	lib.call(&"_on_filter_changed", "zzzz_no_match")
	var beats_list: ItemList = lib.get(&"_beats_list")
	_check(
		beats_list.item_count == 55 and not (timer_v as Timer).is_stopped(),
		"Search keystroke debounces instead of immediately rebuilding list"
	)
	lib.call(&"_on_search_debounce_timeout")
	_check(beats_list.item_count == 0, "Debounce timeout triggers list rebuild")
	_check(int(lib.get(&"_displayed_beat_id")) == 0, "Empty search sets _displayed_beat_id == 0")

	search_edit.text = ""
	lib.call(&"_rebuild_beats_list")
	_check(int(lib.get(&"_displayed_beat_id")) == 1, "Clearing search restores _displayed_beat_id")

	var title_lbl: Label = lib.get(&"_beat_title_label")
	var orig_lang: String = str(_data_store.get(&"language"))
	var en_title: String = title_lbl.text
	_data_store.call(&"set_language", "ru")
	var ru_title: String = title_lbl.text
	_data_store.call(&"set_language", orig_lang)
	_check(
		en_title != ru_title,
		"Events.language_changed forces detail panel refresh even when beat ID is unchanged"
	)

	root.remove_child(lib)
	lib.free()
