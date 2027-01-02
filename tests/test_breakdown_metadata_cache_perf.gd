## Headless regression tests and benchmark for breakdown metadata caching & deferred localization.
extends SceneTree

const CUSTOM_BENCH_COUNT: int = 8
const BENCH_ITERS: int = 12
const TEST_CUSTOM_ID: String = "__test_bd_meta_custom"
const TEST_NEW_ID: String = "__test_bd_meta_new"
const TEST_OVERRIDE_ID: String = "journey"

var _data_store: Node = null
var _events: Node = null
var _started: bool = false
var _passes: int = 0
var _failures: int = 0
var _cleanup_ids: Array[String] = []


func _initialize() -> void:
	_data_store = root.get_node_or_null("DataStore")
	_events = root.get_node_or_null("Events")


func _process(_delta: float) -> bool:
	if not _started:
		_started = true
		_run_all_async()
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		print("[FAIL] %s" % label)


func _run_all_async() -> void:
	print("=== Breakdown Metadata Cache & Deferred Localization Test Suite ===")
	_check(_data_store != null and _events != null, "Autoloads DataStore and Events present")
	if _data_store == null or _events == null:
		quit(1)
		return

	var prev_lang: String = str(_data_store.get(&"language"))
	_data_store.set(&"language", "en")

	_test_metadata_parity_and_caching()
	await _test_editor_single_load_and_crud()
	await _test_hidden_and_visible_language_toggle()
	await _run_before_after_benchmark()

	_cleanup_all()
	_data_store.set(&"language", prev_lang)
	print("=== Breakdown Metadata Cache Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _cleanup_all() -> void:
	for vid: String in _cleanup_ids:
		_data_store.call(&"reset_breakdown", vid)
	_cleanup_ids.clear()


func _make_custom_breakdown(vid: String, title: String, title_ru: String) -> Dictionary:
	return {
		"video_id": vid,
		"title": title,
		"title_ru": title_ru,
		"author": "Test",
		"url": "",
		"local_filename": "",
		"duration_sec": 120,
		"entries": [
			{
				"id": "%s_1" % vid,
				"time_sec": 10,
				"time_str": "00:10",
				"end_sec": 25,
				"beat_ids": [1],
				"label": "Opening Beat",
				"label_ru": "Начальный бит",
				"notes": "",
				"notes_ru": ""
			}
		]
	}


func _test_metadata_parity_and_caching() -> void:
	_cleanup_ids.append(TEST_CUSTOM_ID)
	_cleanup_ids.append(TEST_OVERRIDE_ID)
	_data_store.call(&"reset_breakdown", TEST_CUSTOM_ID)
	_data_store.call(&"reset_breakdown", TEST_OVERRIDE_ID)

	# 1. Built-in metadata parity with zero load_breakdown or deep-copy calls.
	var ids_v: Variant = _data_store.call(&"list_breakdowns")
	var ids: Array = ids_v if ids_v is Array else []
	var loads_before: int = int(_data_store.get(&"_breakdown_load_count"))
	var copies_before: int = int(_data_store.get(&"_breakdown_builtin_deepcopy_count"))
	var reads_before: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var metas_v: Variant = _data_store.call(&"list_breakdown_metadata")
	var metas: Array = metas_v if metas_v is Array else []
	var loads_after: int = int(_data_store.get(&"_breakdown_load_count"))
	var copies_after: int = int(_data_store.get(&"_breakdown_builtin_deepcopy_count"))
	var reads_after: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))

	_check(
		metas.size() == ids.size() and metas.size() >= 8,
		"list_breakdown_metadata() matches list_breakdowns() count (%d)" % metas.size()
	)
	_check(
		loads_after == loads_before and copies_after == copies_before,
		"list_breakdown_metadata() performs 0 load_breakdown and 0 built-in deep copies"
	)
	_check(
		reads_after == reads_before,
		"list_breakdown_metadata() performs 0 disk reads when no uncached user files exist"
	)

	var order_ok: bool = true
	var title_ok: bool = true
	for i: int in range(ids.size()):
		var vid: String = str(ids[i])
		var meta: Dictionary = metas[i] as Dictionary
		if str(meta.get("video_id", "")) != vid:
			order_ok = false
		var full_bd: Dictionary = _data_store.call(&"load_breakdown", vid) as Dictionary
		if str(meta.get("title", "")) != str(full_bd.get("title", "")) or (
			str(meta.get("title_ru", "")) != str(full_bd.get("title_ru", ""))
		):
			title_ok = false
	_check(order_ok, "list_breakdown_metadata() preserves exact list_breakdowns() order")
	_check(title_ok, "list_breakdown_metadata() matches load_breakdown() title and title_ru")

	# 2. Save custom breakdown populates cache immediately (0 disk reads on metadata query).
	_data_store.call(
		&"save_breakdown",
		TEST_CUSTOM_ID,
		_make_custom_breakdown(TEST_CUSTOM_ID, "Custom Alpha", "Кастом Альфа")
	)
	var r0: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var c_meta: Dictionary = _data_store.call(&"get_breakdown_metadata", TEST_CUSTOM_ID) as Dictionary
	var r1: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	_check(
		str(c_meta.get("title", "")) == "Custom Alpha"
		and str(c_meta.get("title_ru", "")) == "Кастом Альфа"
		and r1 == r0,
		"save_breakdown() updates metadata cache with 0 disk reads on follow-up lookup"
	)

	# 3. External disk modification with newer mtime invalidates and refreshes cache.
	var custom_path: String = "user://breakdowns/%s.json" % TEST_CUSTOM_ID
	var global_path: String = ProjectSettings.globalize_path(custom_path)
	var f: FileAccess = FileAccess.open(custom_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"video_id": TEST_CUSTOM_ID,
		"title": "External Beta",
		"title_ru": "Внешний Бета",
		"entries": []
	}))
	f.close()
	OS.execute("touch", ["-d", "+5 seconds", global_path])

	var r2: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var c_meta2: Dictionary = _data_store.call(&"get_breakdown_metadata", TEST_CUSTOM_ID) as Dictionary
	var r3: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var c_meta3: Dictionary = _data_store.call(&"get_breakdown_metadata", TEST_CUSTOM_ID) as Dictionary
	var r4: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	_check(
		str(c_meta2.get("title", "")) == "External Beta"
		and str(c_meta2.get("title_ru", "")) == "Внешний Бета"
		and r3 - r2 == 1 and r4 == r3
		and str(c_meta3.get("title", "")) == "External Beta",
		"Modified file mtime refreshes metadata once then serves subsequent lookups from cache"
	)

	# 4. User override of built-in breakdown + reset_breakdown invalidation.
	var orig_j: Dictionary = (
		_data_store.call(&"get_breakdown_metadata", TEST_OVERRIDE_ID) as Dictionary
	)
	var orig_title: String = str(orig_j.get("title", ""))
	var j_bd: Dictionary = _data_store.call(&"load_breakdown", TEST_OVERRIDE_ID) as Dictionary
	j_bd["title"] = "Journey Custom Override"
	j_bd["title_ru"] = "Путешествие Переопределение"
	_data_store.call(&"save_breakdown", TEST_OVERRIDE_ID, j_bd)
	var ov_meta: Dictionary = (
		_data_store.call(&"get_breakdown_metadata", TEST_OVERRIDE_ID) as Dictionary
	)
	_check(
		str(ov_meta.get("title", "")) == "Journey Custom Override"
		and str(ov_meta.get("title_ru", "")) == "Путешествие Переопределение",
		"User override metadata supersedes built-in title and title_ru"
	)
	_data_store.call(&"reset_breakdown", TEST_OVERRIDE_ID)
	var reset_meta: Dictionary = (
		_data_store.call(&"get_breakdown_metadata", TEST_OVERRIDE_ID) as Dictionary
	)
	_check(
		str(reset_meta.get("title", "")) == orig_title,
		"reset_breakdown() invalidates cache and restores built-in metadata title"
	)


func _test_editor_single_load_and_crud() -> void:
	_cleanup_ids.append(TEST_NEW_ID)
	_data_store.call(&"reset_breakdown", TEST_NEW_ID)
	_data_store.set(&"language", "en")

	var packed: PackedScene = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	var editor: Control = packed.instantiate() as Control
	root.add_child(editor)
	await process_frame

	# Opening Timeline calls load_breakdown ONLY ONCE (for active breakdown hl2_ep2).
	var loads_before: int = int(_data_store.get(&"_breakdown_load_count"))
	editor.call(&"ensure_initialized")
	var loads_after: int = int(_data_store.get(&"_breakdown_load_count"))
	_check(
		loads_after - loads_before == 1,
		"Opening BeatTimelineEditor calls DataStore.load_breakdown exactly once (got %d)" % (
			loads_after - loads_before
		)
	)

	var opt: OptionButton = editor.get(&"_breakdown_option") as OptionButton
	var sel_id: String = str(opt.get_item_metadata(opt.selected))
	_check(sel_id == "hl2_ep2", "Default selection fallback preserves hl2_ep2")
	_check(opt.item_count >= 9, "Dropdown includes built-in + custom breakdowns (%d)" % opt.item_count)

	# Creating a new custom breakdown via dialog calls load_breakdown only once (for new item).
	var dlg_id: LineEdit = editor.get(&"_dlg_id_edit") as LineEdit
	var dlg_title: LineEdit = editor.get(&"_dlg_title_edit") as LineEdit
	dlg_id.text = TEST_NEW_ID
	dlg_title.text = "Created Breakdown EN"
	var loads_new0: int = int(_data_store.get(&"_breakdown_load_count"))
	editor.call(&"_on_new_dialog_confirmed")
	var loads_new1: int = int(_data_store.get(&"_breakdown_load_count"))
	_check(
		loads_new1 - loads_new0 == 1,
		"Creating breakdown loads only the new active breakdown (got %d)" % (loads_new1 - loads_new0)
	)
	_check(
		opt.get_item_text(opt.selected) == "Created Breakdown EN",
		"Created breakdown title appears immediately in dropdown"
	)

	# Saving updated title/title_ru reflects immediately in dropdown without loading inactive items.
	var bd: Dictionary = editor.get(&"_breakdown") as Dictionary
	bd["title"] = "Saved Breakdown EN"
	bd["title_ru"] = "Сохранённый Разбор RU"
	var loads_save0: int = int(_data_store.get(&"_breakdown_load_count"))
	editor.call(&"_on_save_pressed")
	var loads_save1: int = int(_data_store.get(&"_breakdown_load_count"))
	_check(
		loads_save1 == loads_save0
		and opt.get_item_text(opt.selected) == "Saved Breakdown EN",
		"Saving breakdown updates dropdown title immediately with 0 load_breakdown calls"
	)

	# Resetting a built-in breakdown restores its built-in title in the dropdown.
	editor.call(&"_load_breakdown_by_id", TEST_OVERRIDE_ID)
	for i: int in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == TEST_OVERRIDE_ID:
			opt.select(i)
			break
	var j_active: Dictionary = editor.get(&"_breakdown") as Dictionary
	var j_orig_title: String = str(j_active.get("title", ""))
	j_active["title"] = "Journey Temp Edit"
	editor.call(&"_on_save_pressed")
	var j_saved_meta: Dictionary = (
		_data_store.call(&"get_breakdown_metadata", TEST_OVERRIDE_ID) as Dictionary
	)
	_check(
		str(j_saved_meta.get("title", "")) == "Journey Temp Edit"
		and opt.get_item_text(opt.selected) == "Journey",
		"Saving built-in override updates metadata cache while keeping clean display name in dropdown"
	)
	editor.call(&"_on_reset_pressed")
	var j_reset_meta: Dictionary = (
		_data_store.call(&"get_breakdown_metadata", TEST_OVERRIDE_ID) as Dictionary
	)
	_check(
		str(j_reset_meta.get("title", "")) == j_orig_title
		and opt.get_item_text(opt.selected) == "Journey",
		"Resetting built-in breakdown restores original metadata title and clean display name"
	)

	root.remove_child(editor)
	editor.free()


func _test_hidden_and_visible_language_toggle() -> void:
	_data_store.set(&"language", "en")

	var tab_container: TabContainer = TabContainer.new()
	var dummy_tab: Control = Control.new()
	var packed: PackedScene = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	var editor: Control = packed.instantiate() as Control
	tab_container.add_child(dummy_tab)
	tab_container.add_child(editor)
	root.add_child(tab_container)

	# Open Timeline tab, initialize, then switch away so editor is hidden.
	tab_container.current_tab = 1
	await process_frame
	editor.call(&"ensure_initialized")
	await process_frame
	tab_container.current_tab = 0
	await process_frame

	# Toggle language while hidden -> 0 loads, 0 title refreshes, 0 flushes.
	var loads0: int = int(_data_store.get(&"_breakdown_load_count"))
	var reads0: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var copies0: int = int(_data_store.get(&"_breakdown_builtin_deepcopy_count"))
	var titles0: int = int(editor.get(&"_title_refresh_count"))
	var flushes0: int = int(editor.get(&"_localization_flush_count"))

	_data_store.set(&"language", "ru")
	_events.emit_signal(&"language_changed", "ru")
	_data_store.set(&"language", "en")
	_events.emit_signal(&"language_changed", "en")
	_data_store.set(&"language", "ru")
	_events.emit_signal(&"language_changed", "ru")

	var loads1: int = int(_data_store.get(&"_breakdown_load_count"))
	var reads1: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var copies1: int = int(_data_store.get(&"_breakdown_builtin_deepcopy_count"))
	var titles1: int = int(editor.get(&"_title_refresh_count"))
	var flushes1: int = int(editor.get(&"_localization_flush_count"))

	_check(
		loads1 == loads0 and reads1 == reads0 and copies1 == copies0
		and titles1 == titles0 and flushes1 == flushes0,
		"Hidden language toggles run 0 loads, 0 disk reads, 0 deep copies, 0 dropdown updates"
	)

	# Switch back to Timeline tab -> flushes exactly once with 0 loads, 0 disk reads, 0 deep copies.
	tab_container.current_tab = 1
	await process_frame
	var loads2: int = int(_data_store.get(&"_breakdown_load_count"))
	var reads2: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var copies2: int = int(_data_store.get(&"_breakdown_builtin_deepcopy_count"))
	var titles2: int = int(editor.get(&"_title_refresh_count"))
	var flushes2: int = int(editor.get(&"_localization_flush_count"))

	_check(
		flushes2 - flushes1 == 1 and titles2 - titles1 == 1,
		"Becoming visible flushes deferred localization exactly once"
	)
	_check(
		loads2 == loads1 and reads2 == reads1 and copies2 == copies1,
		"Deferred localization flush executes with 0 loads, 0 disk reads, 0 deep copies"
	)

	var opt: OptionButton = editor.get(&"_breakdown_option") as OptionButton
	var found_ru_custom: bool = false
	for i: int in range(opt.item_count):
		if str(opt.get_item_metadata(i)) == TEST_NEW_ID:
			found_ru_custom = opt.get_item_text(i) == "Сохранённый Разбор RU"
			break
	_check(found_ru_custom, "Dropdown reflects Russian custom title after deferred visibility flush")

	# Visible language toggle back to EN -> 0 loads, 0 disk reads, 0 deep copies.
	_data_store.set(&"language", "en")
	_events.emit_signal(&"language_changed", "en")
	var loads3: int = int(_data_store.get(&"_breakdown_load_count"))
	var reads3: int = int(_data_store.get(&"_breakdown_user_disk_read_count"))
	var copies3: int = int(_data_store.get(&"_breakdown_builtin_deepcopy_count"))
	_check(
		loads3 == loads2 and reads3 == reads2 and copies3 == copies2,
		"Visible language toggle executes with 0 loads, 0 disk reads, 0 deep copies"
	)

	root.remove_child(tab_container)
	tab_container.free()


func _run_before_after_benchmark() -> void:
	for i: int in range(CUSTOM_BENCH_COUNT):
		var cid: String = "__bench_bd_meta_%02d" % i
		_cleanup_ids.append(cid)
		var entries: Array[Dictionary] = []
		for j: int in range(30):
			entries.append({
				"id": "%s_%d" % [cid, j],
				"time_sec": j * 15,
				"time_str": "00:%02d" % (j % 60),
				"end_sec": j * 15 + 10,
				"beat_ids": [(j % 55) + 1],
				"label": "Bench Entry %d" % j,
				"label_ru": "Запись %d" % j,
				"notes": "Benchmark notes %d" % j,
				"notes_ru": "Заметки %d" % j
			})
		_data_store.call(&"save_breakdown", cid, {
			"video_id": cid,
			"title": "Bench Custom %02d" % i,
			"title_ru": "Тест Разбор %02d" % i,
			"author": "Bench",
			"url": "",
			"local_filename": "",
			"duration_sec": 450,
			"entries": entries
		})

	var tab_container: TabContainer = TabContainer.new()
	var dummy_tab: Control = Control.new()
	var packed: PackedScene = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	var editor: Control = packed.instantiate() as Control
	tab_container.add_child(dummy_tab)
	tab_container.add_child(editor)
	root.add_child(tab_container)

	tab_container.current_tab = 1
	await process_frame
	editor.call(&"ensure_initialized")
	await process_frame

	# Simulated baseline title scan (old load_breakdown per item) vs cached list_breakdown_metadata.
	var t_base0: int = Time.get_ticks_usec()
	for _it: int in range(BENCH_ITERS):
		var all_ids: Array = _data_store.call(&"list_breakdowns") as Array
		for vid_v: Variant in all_ids:
			var _bd: Dictionary = _data_store.call(&"load_breakdown", str(vid_v)) as Dictionary
	var t_base1: int = Time.get_ticks_usec()
	var base_scan_ms: float = float(t_base1 - t_base0) / 1000.0

	var t_opt0: int = Time.get_ticks_usec()
	for _it: int in range(BENCH_ITERS):
		var _metas: Array = _data_store.call(&"list_breakdown_metadata") as Array
	var t_opt1: int = Time.get_ticks_usec()
	var opt_scan_ms: float = float(t_opt1 - t_opt0) / 1000.0

	var t_ref0: int = Time.get_ticks_usec()
	for _it: int in range(BENCH_ITERS):
		editor.call(&"refresh_breakdowns_list", "hl2_ep2")
	var t_ref1: int = Time.get_ticks_usec()
	var ref_ms: float = float(t_ref1 - t_ref0) / 1000.0

	var t_vlang0: int = Time.get_ticks_usec()
	for it: int in range(BENCH_ITERS):
		var lang: String = "ru" if (it % 2 == 0) else "en"
		_data_store.set(&"language", lang)
		_events.emit_signal(&"language_changed", lang)
	var t_vlang1: int = Time.get_ticks_usec()
	var vlang_ms: float = float(t_vlang1 - t_vlang0) / 1000.0

	tab_container.current_tab = 0
	await process_frame
	var t_hlang0: int = Time.get_ticks_usec()
	for it: int in range(BENCH_ITERS):
		var lang: String = "ru" if (it % 2 == 0) else "en"
		_data_store.set(&"language", lang)
		_events.emit_signal(&"language_changed", lang)
	var t_hlang1: int = Time.get_ticks_usec()
	var hlang_ms: float = float(t_hlang1 - t_hlang0) / 1000.0

	print("=== Breakdown Metadata Benchmark (%d iters, 8 built-in + %d custom) ===" % [
		BENCH_ITERS, CUSTOM_BENCH_COUNT
	])
	print("Title scan baseline (load_breakdown): %.2f ms (avg %.3f ms)" % [
		base_scan_ms, base_scan_ms / float(BENCH_ITERS)
	])
	print("Title scan cached (list_breakdown_metadata): %.2f ms (avg %.3f ms)" % [
		opt_scan_ms, opt_scan_ms / float(BENCH_ITERS)
	])
	print("refresh_breakdowns_list (cached): %.2f ms (avg %.3f ms)" % [
		ref_ms, ref_ms / float(BENCH_ITERS)
	])
	print("_on_language_changed visible (cached): %.2f ms (avg %.3f ms)" % [
		vlang_ms, vlang_ms / float(BENCH_ITERS)
	])
	print("_on_language_changed hidden (deferred): %.2f ms (avg %.3f ms)" % [
		hlang_ms, hlang_ms / float(BENCH_ITERS)
	])

	_check(
		opt_scan_ms < base_scan_ms,
		"Cached metadata scan (%.2f ms) is faster than load_breakdown scan (%.2f ms)" % [
			opt_scan_ms, base_scan_ms
		]
	)
	_check(
		hlang_ms < vlang_ms,
		"Deferred hidden language toggle (%.2f ms) is faster than visible toggle (%.2f ms)" % [
			hlang_ms, vlang_ms
		]
	)

	root.remove_child(tab_container)
	tab_container.free()
