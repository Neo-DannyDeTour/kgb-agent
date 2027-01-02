## Headless regression and benchmark suite for RefBoardTab async media I/O and LRU texture cache.
extends SceneTree

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

const TEST_PID: String = "__test_ref_board_async_tmp"
const TEST_TMP_DIR: String = "user://projects_media/__test_ref_board_async_files"

var _passes: int = 0
var _failures: int = 0
var _started: bool = false
var _card_script: GDScript = null


func _process(_delta: float) -> bool:
	if _started:
		return true
	_started = true
	_run_all_tests()
	_cleanup_temp_files()
	print("=== RefBoard Async Suite: %d passed, %d failed ===" % [_passes, _failures])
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
	var card_res: Resource = ResourceLoader.load("res://scripts/ui/ref_image_card.gd")
	_card_script = card_res as GDScript
	_check(_card_script != null, "Loaded ref_image_card.gd script")
	if _card_script == null:
		return

	var saved_active_pid: String = str(ds.get(&"active_project_id"))
	_test_lru_eviction_and_cap()
	var abs_tmp: String = ProjectSettings.globalize_path(TEST_TMP_DIR)
	DirAccess.make_dir_recursive_absolute(abs_tmp)
	var png_paths: Array[String] = _generate_synthetic_pngs(abs_tmp, 160)
	_check(png_paths.size() == 160, "Generated 160 synthetic 2048x2048 PNG files")

	var proj: Dictionary = _build_test_project(png_paths.slice(0, 150), png_paths.slice(150, 160))
	ds.call(&"save_project", TEST_PID, proj, "", "")
	ds.set(&"active_project_id", "")

	var packed: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	_check(packed is PackedScene, "Loaded ref_board_tab.tscn")
	if not (packed is PackedScene):
		ds.set(&"active_project_id", saved_active_pid)
		return
	var ps: PackedScene = packed
	var tab: Control = ps.instantiate() as Control
	_check(tab != null and tab.get_script() != null, "Instantiated RefBoardTab with script")
	if tab == null:
		ds.set(&"active_project_id", saved_active_pid)
		return
	root.add_child(tab)
	ds.set(&"active_project_id", TEST_PID)
	tab.set(&"_project", proj)

	_test_benchmark_150_images(tab)
	_test_cached_batch_hydration_and_stat_dedup(tab, abs_tmp)
	_test_media_list_benchmark_and_lang_switch(tab)
	_test_missing_image_async_transition(tab)
	_test_incremental_append_and_mega_frame(tab, png_paths.slice(0, 50), png_paths.slice(150, 160))
	_test_async_100mb_media_copy(tab, abs_tmp)
	_test_rapid_switching_mid_load(tab)

	root.remove_child(tab)
	tab.free()
	_card_script.call(&"clear_tex_cache")
	ds.set(&"active_project_id", saved_active_pid)


func _test_lru_eviction_and_cap() -> void:
	_card_script.call(&"clear_tex_cache")
	var consts: Dictionary = _card_script.get_script_constant_map()
	_check(int(consts.get("MAX_CACHE_ENTRIES", 0)) == 256, "MAX_CACHE_ENTRIES == 256")
	var tiny_img: Image = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	tiny_img.fill(Color(0.2, 0.4, 0.8, 1.0))
	var dummy_tex: ImageTexture = ImageTexture.create_from_image(tiny_img)
	for i: int in range(256):
		_card_script.call(&"store_cached_texture", "/fake/img_%03d.png" % i, dummy_tex, 1.0, i)
	var keys_before_v: Variant = _card_script.call(&"get_tex_cache_keys")
	var keys_before: Array = keys_before_v if keys_before_v is Array else []
	_check(keys_before.size() == 256, "LRU cache retains 256 entries without eviction")
	_check(str(keys_before[0]) == "/fake/img_000.png", "Oldest key initially at index 0")

	var hit_v: Variant = _card_script.call(&"touch_cached_entry", "/fake/img_000.png")
	var hit: Dictionary = hit_v if hit_v is Dictionary else {}
	_check(not hit.is_empty(), "touch_cached_entry returns hit for img_000")
	var keys_touched_v: Variant = _card_script.call(&"get_tex_cache_keys")
	var keys_touched: Array = keys_touched_v if keys_touched_v is Array else []
	_check(str(keys_touched[255]) == "/fake/img_000.png", "LRU hit promotes img_000 to MRU tail")
	_check(str(keys_touched[0]) == "/fake/img_001.png", "img_001 becomes next LRU eviction target")

	_card_script.call(&"store_cached_texture", "/fake/img_256.png", dummy_tex, 1.0, 256)
	var keys_after_v: Variant = _card_script.call(&"get_tex_cache_keys")
	var keys_after: Array = keys_after_v if keys_after_v is Array else []
	_check(keys_after.size() == 256, "LRU cache stays capped at 256 after 257th insert")
	_check(
		not keys_after.has("/fake/img_001.png") and keys_after.has("/fake/img_000.png"),
		"LRU evicted untouched img_001 while preserving recently touched img_000"
	)
	_card_script.call(&"clear_tex_cache")


func _test_benchmark_150_images(tab: Control) -> void:
	_card_script.call(&"clear_tex_cache")
	var t0: int = Time.get_ticks_usec()
	tab.call(&"_rebuild_canvas", true)
	var rebuild_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_check(
		rebuild_ms < 25.0,
		"150x 2048x2048 _rebuild_canvas() returned in %.2f ms (< 25 ms)" % rebuild_ms
	)
	_check(tab.is_processing(), "_process() enabled while async decode queue is active")

	var max_frame_ms: float = _pump_until_idle(tab, 90000)
	_check(
		max_frame_ms < 16.7,
		"Max per-frame upload drain during 150-image stream: %.2f ms (< 16.7 ms)" % max_frame_ms
	)
	_check(not tab.is_processing(), "_process() auto-disabled when queue and tasks complete")

	var cards: Array[Control] = _collect_cards(tab)
	var textured: int = 0
	for c: Control in cards:
		if not bool(c.call(&"needs_async_load")):
			textured += 1
	_check(
		cards.size() == 150 and textured == 150,
		"All 150 cards completed async decode (got %d/%d)" % [textured, cards.size()]
	)
	var cached_keys_v: Variant = _card_script.call(&"get_tex_cache_keys")
	var cached_keys: Array = cached_keys_v if cached_keys_v is Array else []
	_check(
		cached_keys.size() == 150,
		"All 150 decoded textures cached in 256-entry LRU cache (got %d)" % cached_keys.size()
	)
	tab.call(&"_rebuild_canvas", false)
	var cache_misses_after_switch: int = 0
	for c: Control in _collect_cards(tab):
		if bool(c.call(&"needs_async_load")):
			cache_misses_after_switch += 1
	_check(
		cache_misses_after_switch == 0,
		"Zero cache-eviction re-decodes on rebuild with 150 cached images"
	)
	_pump_until_idle(tab, 15000)


func _test_cached_batch_hydration_and_stat_dedup(tab: Control, abs_tmp: String) -> void:
	var loader: Object = tab.get(&"_media_loader") as Object
	_check(loader != null, "RefBoardTab exposes _media_loader for hydration/stat tests")
	if loader == null:
		return

	# 1) Switch from Chapter 2 back to 150-card cached Chapter 1: < 15 frames, 0 stat tasks.
	var proj_v: Variant = tab.get(&"_project")
	var proj: Dictionary = proj_v if proj_v is Dictionary else {}
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var ch1: Dictionary = chs[1]
	proj["active_chapter_id"] = str(ch1.get("id", ""))
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)
	proj["active_chapter_id"] = str(ch0.get("id", ""))
	loader.set(&"_stat_freshness_msec", 0)
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)
	loader.set(&"_stat_freshness_msec", 30000)
	proj["active_chapter_id"] = str(ch1.get("id", ""))
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)

	proj["active_chapter_id"] = str(ch0.get("id", ""))
	var t0: int = Time.get_ticks_usec()
	tab.call(&"_rebuild_canvas", false)
	var rebuild_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var fresh_tasks: int = int(loader.call(&"get_active_task_count"))
	_check(
		rebuild_ms < 25.0,
		"150-card cached _rebuild_canvas() returned in %.2f ms (< 25 ms)" % rebuild_ms
	)
	_check(
		fresh_tasks == 0,
		"Fresh 150-card cached board dispatched 0 worker stat tasks (got %d)" % fresh_tasks
	)

	var cards: Array[Control] = _collect_cards(tab)
	var frames: int = 0
	var max_frame_ms: float = 0.0
	var max_hydrated_per_frame: int = 0
	var prev_hydrated: int = _count_hydrated_cards(cards)
	var start_ms: int = Time.get_ticks_msec()
	while tab.is_processing():
		var f0: int = Time.get_ticks_usec()
		tab.call(&"_process", 0.016)
		var f_ms: float = float(Time.get_ticks_usec() - f0) / 1000.0
		max_frame_ms = maxf(max_frame_ms, f_ms)
		frames += 1
		var cur_hydrated: int = _count_hydrated_cards(cards)
		max_hydrated_per_frame = maxi(max_hydrated_per_frame, cur_hydrated - prev_hydrated)
		prev_hydrated = cur_hydrated
		if Time.get_ticks_msec() - start_ms > 15000:
			_check(false, "Timed out hydrating 150 cached cards")
			break
	_check(
		frames < 15,
		"150 cached cards hydrated in %d frames (< 15 frames)" % frames
	)
	_check(
		max_hydrated_per_frame > 1,
		"Batch hydration hydrated multiple cards per frame (max=%d)" % max_hydrated_per_frame
	)
	_check(
		max_frame_ms < 16.7,
		"Max per-frame cached hydration time: %.2f ms (< 16.7 ms)" % max_frame_ms
	)
	_check(
		prev_hydrated == 150 and not tab.is_processing(),
		"All 150 cached cards hydrated (%d/150) and _process() disabled" % prev_hydrated
	)

	# 2) Hydration runs on the same frame as texture uploads when frame budget remains.
	var rb: Dictionary = ch0["ref_board"]
	var saved_imgs: Array = (rb.get("images", []) as Array).duplicate(true)

	var tiny_uncached: String = abs_tmp.path_join("same_frame_uncached.png")
	var tiny_img: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	tiny_img.fill(Color(0.3, 0.7, 0.4, 1.0))
	tiny_img.save_png(tiny_uncached)

	var dup_path: String = abs_tmp.path_join("dedup_edit_target.png")
	tiny_img.save_png(dup_path)
	var del_path: String = abs_tmp.path_join("dedup_delete_target.png")
	tiny_img.save_png(del_path)

	# Warm cache for dup_path and del_path; leave tiny_uncached uncached.
	var mix_imgs: Array = []
	mix_imgs.append({
		"id": "dup_seed", "path": dup_path, "label": "dup_seed",
		"x": 0.0, "y": 0.0, "w": 200.0, "h": 150.0
	})
	mix_imgs.append({
		"id": "del_seed", "path": del_path, "label": "del_seed",
		"x": 220.0, "y": 0.0, "w": 200.0, "h": 150.0
	})
	rb["images"] = mix_imgs
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)

	var same_frame_imgs: Array = [{
		"id": "sf_uncached", "path": tiny_uncached, "label": "sf_uncached",
		"x": 0.0, "y": 0.0, "w": 200.0, "h": 150.0
	}]
	for i: int in range(6):
		same_frame_imgs.append({
			"id": "sf_cached_%d" % i, "path": dup_path, "label": "sf_cached_%d" % i,
			"x": float((i + 1) * 220), "y": 0.0, "w": 200.0, "h": 150.0
		})
	rb["images"] = same_frame_imgs
	tab.call(&"_rebuild_canvas", false)
	var wait_t0: int = Time.get_ticks_msec()
	while int(loader.call(&"reap_completed_tasks")) > 0:
		if Time.get_ticks_msec() - wait_t0 > 5000:
			break
		OS.delay_msec(2)
	var sf_cards: Array[Control] = _collect_cards(tab)
	var sf_gen: int = int(tab.get(&"_canvas_generation"))
	var uploaded_cnt: int = int(loader.call(&"drain_image_uploads", sf_gen, Callable()))
	var hydrated_after_upload: int = _count_hydrated_cards(sf_cards)
	_check(
		uploaded_cnt >= 1 and hydrated_after_upload >= 2,
		"Same-frame upload + hydration ran together (uploaded=%d, hydrated=%d)" % [
			uploaded_cnt, hydrated_after_upload
		]
	)
	_pump_until_idle(tab, 10000)

	# 3) Deduplicated stat checks per generation & multi-card propagation on edit/delete.
	var dedup_imgs: Array = []
	for i: int in range(4):
		dedup_imgs.append({
			"id": "dup_%d" % i, "path": dup_path, "label": "dup_%d" % i,
			"x": float(i * 220), "y": 0.0, "w": 200.0, "h": 150.0
		})
	for i: int in range(2):
		dedup_imgs.append({
			"id": "del_%d" % i, "path": del_path, "label": "del_%d" % i,
			"x": float(i * 220), "y": 200.0, "w": 200.0, "h": 150.0
		})
	rb["images"] = dedup_imgs

	# Expire freshness window, modify dup_path with a stale cached mtime, and delete del_path.
	var wide_img: Image = Image.create(32, 16, false, Image.FORMAT_RGBA8)
	wide_img.fill(Color(0.8, 0.2, 0.2, 1.0))
	wide_img.save_png(dup_path)
	var disk_mtime: int = int(FileAccess.get_modified_time(dup_path))
	var old_entry_v: Variant = _card_script.call(&"touch_cached_entry", dup_path)
	var old_entry: Dictionary = old_entry_v if old_entry_v is Dictionary else {}
	var old_tex: ImageTexture = old_entry.get("tex") as ImageTexture
	if old_tex != null:
		_card_script.call(&"store_cached_texture", dup_path, old_tex, 1.0, maxi(0, disk_mtime - 10))
	DirAccess.remove_absolute(del_path)

	loader.set(&"_stat_freshness_msec", 0)
	tab.call(&"_rebuild_canvas", false)
	var dedup_tasks: int = int(loader.call(&"get_active_task_count"))
	_check(
		dedup_tasks == 2,
		"6 duplicate cached cards across 2 paths dispatched 2 stat tasks (got %d)" % dedup_tasks
	)
	_pump_until_idle(tab, 15000)
	loader.set(&"_stat_freshness_msec", 30000)

	var updated_dups: int = 0
	var missing_dels: int = 0
	for c: Control in _collect_cards(tab):
		var cid: String = str(c.get(&"card_id"))
		if cid.begins_with("dup_"):
			if not bool(c.call(&"is_missing_state")) and int(c.call(&"get_cached_mtime")) == disk_mtime:
				updated_dups += 1
		elif cid.begins_with("del_"):
			if bool(c.call(&"is_missing_state")):
				missing_dels += 1
	_check(
		updated_dups == 4,
		"Disk edit propagated to all 4 duplicate cards (got %d/4)" % updated_dups
	)
	_check(
		missing_dels == 2,
		"Disk deletion propagated to all 2 duplicate cards (got %d/2)" % missing_dels
	)

	rb["images"] = saved_imgs
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)


func _count_hydrated_cards(cards: Array[Control]) -> int:
	var count: int = 0
	for c: Control in cards:
		if bool(c.call(&"is_ui_hydrated")):
			count += 1
	return count


func _test_media_list_benchmark_and_lang_switch(tab: Control) -> void:
	var proj_v: Variant = tab.get(&"_project")
	var proj: Dictionary = proj_v if proj_v is Dictionary else {}
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var rb: Dictionary = ch0["ref_board"]
	var saved_refs: Array = (rb.get("media_refs", []) as Array).duplicate(true)
	var bench_refs: Array = []
	for i: int in range(100):
		var is_aud: bool = (i % 2 == 1)
		var ext: String = "wav" if is_aud else "mp4"
		var vpath: String = "%s/bench_media_%03d.%s" % [TEST_TMP_DIR, i, ext]
		bench_refs.append({
			"id": "bench_m_%d" % i,
			"kind": "audio" if is_aud else "video",
			"path": vpath,
			"title": "bench_media_%03d.%s" % [i, ext],
			"note": ""
		})
	rb["media_refs"] = bench_refs

	var t0: int = Time.get_ticks_usec()
	tab.call(&"_rebuild_media_list")
	var media_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var media_list: VBoxContainer = tab.get(&"_media_list") as VBoxContainer
	var row_count: int = media_list.get_child_count() if media_list != null else 0
	_check(
		row_count == 100,
		"100-row _rebuild_media_list() rendered %d rows in %.2f ms" % [row_count, media_ms]
	)

	var added_count: Array[int] = [0]
	var on_child_added: Callable = func(_node: Node) -> void: added_count[0] += 1
	if media_list != null:
		media_list.child_entered_tree.connect(on_child_added)
	var t_lang: int = Time.get_ticks_usec()
	tab.call(&"_on_language_changed", "ru")
	var lang_ms: float = float(Time.get_ticks_usec() - t_lang) / 1000.0
	if media_list != null and media_list.child_entered_tree.is_connected(on_child_added):
		media_list.child_entered_tree.disconnect(on_child_added)
	_check(
		added_count[0] == 100,
		"_on_language_changed() rebuilt 100-row _media_list once (added=%d, %.2f ms)" % [
			added_count[0], lang_ms
		]
	)

	rb["media_refs"] = saved_refs
	tab.call(&"_on_language_changed", "en")


func _test_missing_image_async_transition(tab: Control) -> void:
	var proj_v: Variant = tab.get(&"_project")
	var proj: Dictionary = proj_v if proj_v is Dictionary else {}
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var rb: Dictionary = ch0["ref_board"]
	var saved_imgs: Array = (rb.get("images", []) as Array).duplicate(true)
	var missing_path: String = TEST_TMP_DIR.path_join("does_not_exist_async_check.png")
	rb["images"] = [{
		"id": "missing_async_0",
		"path": missing_path,
		"label": "Missing Async",
		"x": 0.0,
		"y": 0.0,
		"w": 260.0,
		"h": 170.0
	}]

	tab.call(&"_rebuild_canvas", false)
	var cards: Array[Control] = _collect_cards(tab)
	_check(cards.size() == 1, "Missing-file async test spawned 1 card")
	if cards.size() == 1:
		var card: Control = cards[0]
		_check(
			not bool(card.call(&"is_missing_state")) and bool(card.call(&"needs_async_load")),
			"Missing image defers existence check off main thread (starts in loading state)"
		)
		_pump_until_idle(tab, 10000)
		var open_btn: Button = card.get(&"_open_btn") as Button
		_check(
			bool(card.call(&"is_missing_state"))
			and not bool(card.call(&"needs_async_load"))
			and open_btn != null
			and open_btn.disabled,
			"Worker decode transitions missing image to missing state with _open_btn disabled"
		)

	rb["images"] = saved_imgs
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)


func _test_incremental_append_and_mega_frame(
	tab: Control, base_50: Array[String], extra_10: Array[String]
) -> void:
	var proj_v: Variant = tab.get(&"_project")
	var proj: Dictionary = proj_v if proj_v is Dictionary else {}
	var chs_v: Variant = proj.get("chapters")
	var chs: Array = chs_v if chs_v is Array else []
	var ch0: Dictionary = chs[0]
	var ch0_id: String = str(ch0.get("id", ""))
	var rb: Dictionary = ch0["ref_board"]
	var imgs: Array = []
	for i: int in range(base_50.size()):
		imgs.append({
			"id": "base_%d" % i, "path": base_50[i], "label": "base_%d.png" % i,
			"x": float((i % 10) * 320), "y": float((i / 10) * 240), "w": 300.0, "h": 200.0
		})
	rb["images"] = imgs
	tab.call(&"_rebuild_canvas", false)
	_pump_until_idle(tab, 15000)

	var before_cards: Array[Control] = _collect_cards(tab)
	var before_ids: Dictionary = {}
	for c: Control in before_cards:
		before_ids[c.get_instance_id()] = true
	_check(before_ids.size() == 50, "Baseline chapter has 50 card instances")

	var t0: int = Time.get_ticks_usec()
	tab.call(&"_add_images_to_chapter", ch0_id, extra_10, Vector2(0.0, 1400.0))
	var append_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_check(
		append_ms < 10.0,
		"Incremental import of 10 images dispatched in %.2f ms (< 10 ms)" % append_ms
	)

	var after_cards: Array[Control] = _collect_cards(tab)
	var preserved: int = 0
	for c: Control in after_cards:
		if before_ids.has(c.get_instance_id()):
			preserved += 1
	_check(
		after_cards.size() == 60 and preserved == 50,
		"All 50 existing RefImageCard instances preserved (total=%d, preserved=%d)" % [
			after_cards.size(), preserved
		]
	)
	_pump_until_idle(tab, 15000)

	tab.call(&"_on_all_chapters_toggled", true)
	_pump_until_idle(tab, 15000)
	var frames_v: Variant = tab.get(&"_mega_frames")
	var frames: Dictionary = frames_v if frames_v is Dictionary else {}
	var frame: PanelContainer = frames.get(ch0_id) as PanelContainer
	var h_before: float = frame.size.y if frame != null else 0.0
	var deep_paths: Array[String] = [extra_10[0]]
	tab.call(&"_add_images_to_chapter", ch0_id, deep_paths, Vector2(40.0, h_before + 400.0))
	var h_after: float = frame.size.y if frame != null else 0.0
	_check(
		h_after > h_before,
		"Mega-Board chapter frame height expanded on append (%.1f -> %.1f)" % [h_before, h_after]
	)
	_pump_until_idle(tab, 15000)
	tab.call(&"_on_all_chapters_toggled", false)
	_pump_until_idle(tab, 15000)


func _test_async_100mb_media_copy(tab: Control, abs_tmp: String) -> void:
	var big_path: String = abs_tmp.path_join("big_media_100mb.mp4")
	var f: FileAccess = FileAccess.open(big_path, FileAccess.WRITE)
	_check(f != null, "Created 100 MB test media file handle")
	if f == null:
		return
	var chunk: PackedByteArray = PackedByteArray()
	chunk.resize(1024 * 1024)
	chunk.fill(65)
	for _i: int in range(100):
		f.store_buffer(chunk)
	f.close()

	var proj_v: Variant = tab.get(&"_project")
	var proj: Dictionary = proj_v if proj_v is Dictionary else {}
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var ch0_id: String = str(ch0.get("id", ""))
	var copy_chk: CheckBox = tab.get(&"_copy_local_chk") as CheckBox
	copy_chk.button_pressed = true
	var media_paths: Array[String] = [big_path]
	var t0: int = Time.get_ticks_usec()
	tab.call(&"_add_media_to_chapter", ch0_id, media_paths)
	var dispatch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	_check(
		dispatch_ms < 10.0,
		"100 MB _add_media_to_chapter() with local copy returned in %.2f ms (< 10 ms)" % dispatch_ms
	)
	_pump_until_idle(tab, 20000)

	var rb: Dictionary = ch0["ref_board"]
	var refs: Array = rb["media_refs"]
	var last_ref: Dictionary = refs[refs.size() - 1] if not refs.is_empty() else {}
	var copied_path: String = str(last_ref.get("path", ""))
	var abs_copied: String = ProjectSettings.globalize_path(copied_path)
	_check(
		copied_path.begins_with("user://projects_media/") and FileAccess.file_exists(abs_copied),
		"100 MB media file copied on worker thread and media_refs path updated (%s)" % copied_path
	)
	copy_chk.button_pressed = false


func _test_rapid_switching_mid_load(tab: Control) -> void:
	_card_script.call(&"clear_tex_cache")
	var proj_v: Variant = tab.get(&"_project")
	var proj: Dictionary = proj_v if proj_v is Dictionary else {}
	var chs: Array = proj["chapters"]
	var ch0: Dictionary = chs[0]
	var ch1: Dictionary = chs[1]
	var ch0_id: String = str(ch0.get("id", ""))
	var ch1_id: String = str(ch1.get("id", ""))

	proj["active_chapter_id"] = ch0_id
	tab.call(&"_rebuild_canvas", true)
	tab.call(&"_on_all_chapters_toggled", true)
	proj["active_chapter_id"] = ch1_id
	tab.call(&"_on_all_chapters_toggled", false)
	tab.call(&"_on_all_chapters_toggled", true)
	proj["active_chapter_id"] = ch0_id
	tab.call(&"_on_all_chapters_toggled", false)

	_pump_until_idle(tab, 30000)
	var cards: Array[Control] = _collect_cards(tab)
	var wrong_chapter: int = 0
	var unloaded: int = 0
	for c: Control in cards:
		if str(c.get(&"chapter_id")) != ch0_id:
			wrong_chapter += 1
		if bool(c.call(&"needs_async_load")):
			unloaded += 1
	var loader: Object = tab.get(&"_media_loader") as Object
	var active_tasks: int = int(loader.call(&"get_active_task_count")) if loader != null else -1
	_check(
		wrong_chapter == 0 and unloaded == 0 and active_tasks == 0,
		"Rapid chapter/Mega-Board switching mid-load: 0 wrong, 0 unloaded, 0 leaked tasks"
	)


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
			_check(false, "Timed out waiting for RefBoardTab async queue to drain")
			break
		OS.delay_msec(4)
	return max_frame_ms


func _collect_cards(tab: Control) -> Array[Control]:
	var out: Array[Control] = []
	var canvas: Object = tab.get(&"_canvas") as Object
	if canvas == null:
		return out
	var world: Control = canvas.call(&"get_world_node") as Control
	if world == null:
		return out
	for child: Node in world.get_children():
		if child.get_script() == _card_script and child is Control:
			var card: Control = child
			out.append(card)
	return out


func _generate_synthetic_pngs(abs_dir: String, count: int) -> Array[String]:
	var out: Array[String] = []
	var seed_path: String = abs_dir.path_join("img_000.png")
	var img: Image = Image.create(2048, 2048, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.18, 0.34, 0.56, 1.0))
	img.save_png(seed_path)
	out.append(seed_path)
	for i: int in range(1, count):
		var dst: String = abs_dir.path_join("img_%03d.png" % i)
		DirAccess.copy_absolute(seed_path, dst)
		out.append(dst)
	return out


func _build_test_project(ch1_paths: Array[String], ch2_paths: Array[String]) -> Dictionary:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		TEST_PID, "Async Bench", "Chapter 1", 3, 3, 4, ""
	)
	var ch2: Dictionary = ProjectSchemaCls.create_chapter(2, "Chapter 2", 3, 3, 4, "")
	var chs: Array = proj["chapters"]
	chs.append(ch2)
	var ch1: Dictionary = chs[0]
	var rb1: Dictionary = ch1["ref_board"]
	var imgs1: Array = []
	for i: int in range(ch1_paths.size()):
		imgs1.append({
			"id": "c1_%d" % i, "path": ch1_paths[i], "label": "img_%03d.png" % i,
			"x": float((i % 15) * 320), "y": float((i / 15) * 240), "w": 300.0, "h": 200.0
		})
	rb1["images"] = imgs1
	var rb2: Dictionary = ch2["ref_board"]
	var imgs2: Array = []
	for i: int in range(ch2_paths.size()):
		imgs2.append({
			"id": "c2_%d" % i, "path": ch2_paths[i], "label": "ch2_%03d.png" % i,
			"x": float(i * 320), "y": 0.0, "w": 300.0, "h": 200.0
		})
	rb2["images"] = imgs2
	return proj


func _cleanup_temp_files() -> void:
	_rm_dir_recursive(ProjectSettings.globalize_path(TEST_TMP_DIR))
	_rm_dir_recursive(ProjectSettings.globalize_path("user://projects_media/%s" % TEST_PID))
	var proj_file: String = ProjectSettings.globalize_path("user://projects/%s.json" % TEST_PID)
	if FileAccess.file_exists(proj_file):
		DirAccess.remove_absolute(proj_file)


func _rm_dir_recursive(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var d: DirAccess = DirAccess.open(abs_dir)
	if d == null:
		return
	d.list_dir_begin()
	var fname: String = d.get_next()
	while not fname.is_empty():
		if fname != "." and fname != "..":
			var full: String = abs_dir.path_join(fname)
			if d.current_is_dir():
				_rm_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		fname = d.get_next()
	d.list_dir_end()
	DirAccess.remove_absolute(abs_dir)
