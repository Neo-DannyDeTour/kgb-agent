## Headless regression and benchmark suite for Book Boulevard async cover loading.
extends SceneTree

const TEST_TMP_DIR: String = "user://__test_book_boulevard_async_files"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run_all_tests()
	_cleanup_temp_files()
	print("=== Book Boulevard Async Cover Suite: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_all_tests() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload present")
	if ds == null:
		return
	var packed_res: Resource = ResourceLoader.load(
		"res://scenes/tabs/frameworks_lessons_tab.tscn"
	)
	_check(packed_res is PackedScene, "Loaded frameworks_lessons_tab.tscn")
	if not (packed_res is PackedScene):
		return
	var packed: PackedScene = packed_res
	var tab: Control = packed.instantiate() as Control
	_check(tab != null and tab.get_script() != null, "Instantiated FrameworksLessonsTab")
	if tab == null:
		return
	root.add_child(tab)

	_test_cold_render_and_warm_cache(tab)
	_test_rapid_page_switching(tab)
	_test_duplicate_coalescing_and_missing_fallbacks(tab)

	root.remove_child(tab)
	tab.free()

	_test_exit_tree_mid_load(packed)


func _test_cold_render_and_warm_cache(tab: Control) -> void:
	_check(not tab.is_processing(), "Idle _process disabled before visiting Book Boulevard")
	tab.call(&"_ensure_sub_view_populated", 3)
	_pump_until_idle(tab, 20000)

	# Clear cover cache to measure a true cold page render of up to 36 book cards.
	var cover_cache: Dictionary = tab.get(&"_cover_cache") as Dictionary
	cover_cache.clear()
	tab.set(&"_book_page_idx", 0)

	var t0: int = Time.get_ticks_usec()
	tab.call(&"_render_books_page")
	var cold_render_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_check(
		cover_cache.is_empty(),
		"Cold _render_books_page() performs 0 synchronous cover decodes on the main thread"
	)
	_check(
		cold_render_ms < 100.0,
		"Cold _render_books_page() returned in %.2f ms (< 100 ms headless UI cap)" % cold_render_ms
	)
	_check(tab.is_processing(), "_process() enabled while cold cover tasks are active")

	var expected_covers: int = _count_page_entries_with_cover(tab)
	var grid: GridContainer = tab.get(&"_books_grid") as GridContainer
	_check(
		grid.get_child_count() > 0 and expected_covers > 0,
		"Cold page rendered %d cards (%d with cover paths)" % [
			grid.get_child_count(), expected_covers
		]
	)
	_check(
		_count_loaded_texture_rects(grid) == 0,
		"Cold render displays typographic placeholders immediately before worker decode"
	)

	var max_frame_ms: float = _pump_until_idle(tab, 20000)
	_check(
		max_frame_ms < 16.7,
		"Max per-frame _process() upload drain: %.2f ms (< 16.7 ms)" % max_frame_ms
	)
	_check(not tab.is_processing(), "_process() auto-disabled once cover queue and tasks finish")
	var task_ids: Array = tab.get(&"_cover_task_ids") as Array
	_check(task_ids.is_empty(), "All WorkerThreadPool task IDs reaped on idle")

	var loaded_after: int = _count_loaded_texture_rects(grid)
	var valid_cached: int = _count_page_valid_cached_covers(tab)
	_check(
		loaded_after == valid_cached and loaded_after > 0,
		"All %d valid covers swapped into TextureRects (got %d)" % [valid_cached, loaded_after]
	)
	_check(
		_all_cover_slots_fixed_height(grid),
		"All book card cover slots preserve fixed 150px minimum height"
	)

	# Warm cache re-render should be instant and not activate _process().
	var w0: int = Time.get_ticks_usec()
	tab.call(&"_render_books_page")
	var warm_render_ms: float = float(Time.get_ticks_usec() - w0) / 1000.0
	_check(
		not tab.is_processing(),
		"Warm cached _render_books_page() stays idle without spawning worker tasks"
	)
	_check(
		cold_render_ms <= warm_render_ms + 25.0,
		"Cold render (%.2f ms) adds no blocking I/O vs warm render (%.2f ms)" % [
			cold_render_ms, warm_render_ms
		]
	)
	var warm_loaded: int = _count_loaded_texture_rects(grid)
	_check(
		warm_loaded == valid_cached,
		"Warm cached page immediately renders %d/%d TextureRects" % [warm_loaded, valid_cached]
	)


func _test_rapid_page_switching(tab: Control) -> void:
	var cover_cache: Dictionary = tab.get(&"_cover_cache") as Dictionary
	cover_cache.clear()
	tab.set(&"_book_page_idx", 0)
	tab.call(&"_render_books_page")
	tab.call(&"_on_page_step", 1)
	tab.call(&"_on_page_step", 1)
	tab.call(&"_on_page_step", -1)
	tab.call(&"_on_page_step", 1)

	var max_frame_ms: float = _pump_until_idle(tab, 20000)
	var task_ids: Array = tab.get(&"_cover_task_ids") as Array
	var grid: GridContainer = tab.get(&"_books_grid") as GridContainer
	var valid_cached: int = _count_page_valid_cached_covers(tab)
	var loaded_after: int = _count_loaded_texture_rects(grid)
	_check(
		not tab.is_processing() and task_ids.is_empty(),
		"Rapid page switching completes with _process off and 0 leaked tasks (max %.2f ms)" % (
			max_frame_ms
		)
	)
	_check(
		loaded_after == valid_cached,
		"Final page after rapid switching displays %d/%d valid covers" % [
			loaded_after, valid_cached
		]
	)


func _test_duplicate_coalescing_and_missing_fallbacks(tab: Control) -> void:
	var abs_tmp: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	DirAccess.make_dir_recursive_absolute(abs_tmp)
	var valid_png: String = abs_tmp.path_join("dup_cover.png")
	var img: Image = Image.create(64, 96, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.5, 0.8, 1.0))
	img.save_png(valid_png)

	var corrupt_jpg: String = abs_tmp.path_join("corrupt_cover.jpg")
	var f: FileAccess = FileAccess.open(corrupt_jpg, FileAccess.WRITE)
	if f != null:
		f.store_string("not a valid jpeg image")
		f.close()
	var missing_jpg: String = abs_tmp.path_join("does_not_exist.jpg")

	var orig_filtered: Array[Dictionary] = (
		(tab.get(&"_filtered_books") as Array[Dictionary]).duplicate()
	)
	var synth_entries: Array[Dictionary] = [
		{
			"title": "Dup A", "author": "Auth", "section": "Sec",
			"entry_type": "book", "cover_path": valid_png
		},
		{
			"title": "Dup B", "author": "Auth", "section": "Sec",
			"entry_type": "book", "cover_path": valid_png
		},
		{
			"title": "Dup C", "author": "Auth", "section": "Sec",
			"entry_type": "book", "cover_path": valid_png
		},
		{
			"title": "Missing", "author": "Auth", "section": "Sec",
			"entry_type": "book", "cover_path": missing_jpg
		},
		{
			"title": "Corrupt", "author": "Auth", "section": "Sec",
			"entry_type": "book", "cover_path": corrupt_jpg
		},
		{
			"title": "Empty", "author": "Auth", "section": "Sec",
			"entry_type": "book", "cover_path": ""
		}
	]
	var cover_cache: Dictionary = tab.get(&"_cover_cache") as Dictionary
	cover_cache.clear()
	tab.set(&"_filtered_books", synth_entries)
	tab.set(&"_book_page_idx", 0)
	tab.call(&"_render_books_page")

	var task_ids_now: Array = tab.get(&"_cover_task_ids") as Array
	_check(
		task_ids_now.size() == 3,
		"Duplicate cover_path coalesced: 3 unique paths spawned 3 tasks (got %d)" % (
			task_ids_now.size()
		)
	)
	_pump_until_idle(tab, 15000)

	var grid: GridContainer = tab.get(&"_books_grid") as GridContainer
	var loaded_rects: int = _count_loaded_texture_rects(grid)
	var fallback_panels: int = _count_fallback_panels(grid)
	_check(
		loaded_rects == 3 and fallback_panels == 3,
		"Coalesced covers applied to all 3 dup cards and 3 missing/corrupt/empty kept fallbacks"
	)
	_check(
		cover_cache.has(missing_jpg) and cover_cache[missing_jpg] == null
		and cover_cache.has(corrupt_jpg) and cover_cache[corrupt_jpg] == null,
		"Missing and corrupt cover paths cached as null"
	)

	# Re-rendering should not spawn tasks for cached null or cached texture entries.
	tab.call(&"_render_books_page")
	_check(
		not tab.is_processing(),
		"Re-rendering cached textures and cached null fallbacks does not spawn worker tasks"
	)
	tab.set(&"_filtered_books", orig_filtered)


func _test_exit_tree_mid_load(packed: PackedScene) -> void:
	var tab: Control = packed.instantiate() as Control
	root.add_child(tab)
	tab.call(&"_switch_sub_view", 3)
	var was_processing: bool = tab.is_processing()
	root.remove_child(tab)
	var tasks_after_exit: Array = tab.get(&"_cover_task_ids") as Array
	_check(
		was_processing and not tab.is_processing() and tasks_after_exit.is_empty(),
		"_exit_tree() mid-load stops _process and waits/clears all worker tasks"
	)
	tab.free()


func _pump_until_idle(tab: Control, timeout_ms: int) -> float:
	var start_ms: int = Time.get_ticks_msec()
	var max_frame_ms: float = 0.0
	while tab.is_processing():
		var f0: int = Time.get_ticks_usec()
		tab.call(&"_process", 0.016)
		var f_ms: float = float(Time.get_ticks_usec() - f0) / 1000.0
		if f_ms > max_frame_ms:
			max_frame_ms = f_ms
		if Time.get_ticks_msec() - start_ms > timeout_ms:
			_check(false, "Timed out waiting for FrameworksLessonsTab async cover queue")
			break
		OS.delay_msec(4)
	return max_frame_ms


func _count_page_entries_with_cover(tab: Control) -> int:
	var filtered: Array = tab.get(&"_filtered_books") as Array
	var page_idx: int = int(tab.get(&"_book_page_idx"))
	var start_i: int = page_idx * 36
	var end_i: int = mini(start_i + 36, filtered.size())
	var count: int = 0
	for i: int in range(start_i, end_i):
		var d: Dictionary = filtered[i]
		if not str(d.get("cover_path", "")).strip_edges().is_empty():
			count += 1
	return count


func _count_page_valid_cached_covers(tab: Control) -> int:
	var filtered: Array = tab.get(&"_filtered_books") as Array
	var cover_cache: Dictionary = tab.get(&"_cover_cache") as Dictionary
	var page_idx: int = int(tab.get(&"_book_page_idx"))
	var start_i: int = page_idx * 36
	var end_i: int = mini(start_i + 36, filtered.size())
	var count: int = 0
	for i: int in range(start_i, end_i):
		var d: Dictionary = filtered[i]
		var cp: String = str(d.get("cover_path", "")).strip_edges()
		if not cp.is_empty() and cover_cache.get(cp) is Texture2D:
			count += 1
	return count


func _count_loaded_texture_rects(grid: GridContainer) -> int:
	var count: int = 0
	for card: Node in grid.get_children():
		if card.is_queued_for_deletion():
			continue
		var slot: Node = card.find_child("CoverSlot", true, false)
		if slot != null and slot.get_child_count() > 0 and slot.get_child(0) is TextureRect:
			var tr: TextureRect = slot.get_child(0) as TextureRect
			if tr.texture != null:
				count += 1
	return count


func _count_fallback_panels(grid: GridContainer) -> int:
	var count: int = 0
	for card: Node in grid.get_children():
		if card.is_queued_for_deletion():
			continue
		var slot: Node = card.find_child("CoverSlot", true, false)
		if slot != null and slot.get_child_count() > 0 and slot.get_child(0) is PanelContainer:
			count += 1
	return count


func _all_cover_slots_fixed_height(grid: GridContainer) -> bool:
	for card: Node in grid.get_children():
		if card.is_queued_for_deletion():
			continue
		var slot: Control = card.find_child("CoverSlot", true, false) as Control
		if slot == null or slot.custom_minimum_size.y < 150.0:
			return false
	return true


func _cleanup_temp_files() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d: DirAccess = DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			DirAccess.remove_absolute(abs_dir.path_join(fname))
		fname = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)
