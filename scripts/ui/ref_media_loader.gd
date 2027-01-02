## Shared WorkerThreadPool media loader for async image decode, upload budgeting, and file copies.
class_name RefMediaLoader
extends RefCounted

## Reference image card class preload for main-thread texture cache and card updates.
const RefImageCardCls = preload("res://scripts/ui/ref_image_card.gd")

## Project schema preload for chapter index lookups when applying completed copies.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Centralized allowlist validator preload for defense-in-depth media path checks.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Maximum proxy texture edge length in pixels for smooth GPU panning/zooming.
const MAX_PROXY_DIM: int = 1024

## Maximum decoded textures uploaded to the GPU per frame inside `_process()`.
const MAX_UPLOADS_PER_FRAME: int = 3

## Soft per-frame main-thread upload budget in microseconds (2.5 ms).
const UPLOAD_BUDGET_USEC: int = 2500

## Soft per-frame main-thread hydration budget in microseconds on non-upload frames (11.0 ms).
const HYDRATION_BUDGET_USEC: int = 11000

## Freshness window in milliseconds during which recently verified cached files skip disk statting.
const STAT_FRESHNESS_MSEC: int = 30000

## Mutex guarding generation counter, stat freshness map, and worker completion queues.
var _mutex: Mutex = Mutex.new()

## Monotonic generation counter invalidated on canvas rebuilds or tab exit.
var _generation: int = 0

## Completed image decode payloads waiting for main-thread texture upload.
var _image_queue: Array[Dictionary] = []

## Completed background file copy payloads waiting for main-thread project update.
var _copy_queue: Array[Dictionary] = []

## Main-thread list of active WorkerThreadPool task IDs to reap without leaks.
var _active_task_ids: Array[int] = []

## Reserved absolute destination paths preventing filename collisions across async copies.
var _reserved_copy_paths: Dictionary = {}

## Main-thread queue of lightweight card shells awaiting budgeted child UI hydration.
var _hydration_queue: Array[Dictionary] = []

## Read cursor index into `_hydration_queue` avoiding O(N) `pop_front()` array shifts.
var _hydration_head: int = 0

## Configurable freshness window in milliseconds for throttling background cache stat checks.
var _stat_freshness_msec: int = STAT_FRESHNESS_MSEC

## Mutex-guarded map of validated absolute path -> last verified timestamp (`Time.get_ticks_msec`).
var _stat_verified_msec: Dictionary = {}

## Main-thread set of validated absolute paths already dispatched for stat in the current gen.
var _gen_stat_paths: Dictionary = {}

## Main-thread map of validated absolute path -> `Array[int]` card instance IDs for current gen.
var _stat_target_cards: Dictionary = {}


## Increments the generation counter and drops any stale queued image results.
func bump_generation() -> int:
	_mutex.lock()
	_generation += 1
	var next_gen: int = _generation
	_image_queue.clear()
	_mutex.unlock()
	_clear_hydration_queue()
	_gen_stat_paths.clear()
	_stat_target_cards.clear()
	return next_gen


## Returns the current generation counter in a thread-safe manner.
func get_generation() -> int:
	_mutex.lock()
	var gen: int = _generation
	_mutex.unlock()
	return gen


## Enqueues background image decode on cache miss or deduplicated background mtime stat on hit.
func enqueue_card_load(card: RefImageCardCls, generation: int) -> bool:
	var queued: bool = false
	if not card.is_ui_hydrated():
		_hydration_queue.append({
			"card_instance_id": card.get_instance_id(),
			"generation": generation
		})
		queued = true
	if card.is_missing_state():
		return queued
	var abs_path: String = card.get_resolved_abs_path()
	if abs_path.is_empty():
		return queued
	if card.needs_async_load():
		return enqueue_image_decode(abs_path, card.get_instance_id(), generation) >= 0 or queued
	var cached_mtime: int = card.get_cached_mtime()
	if cached_mtime < 0:
		return queued
	var stat_queued: bool = _enqueue_cached_stat_check(
		abs_path, card.get_instance_id(), generation, cached_mtime
	)
	return stat_queued or queued


## Dispatches async image stat, decode, Lanczos resize, and mipmap generation to WorkerThreadPool.
func enqueue_image_decode(
	abs_path: String,
	card_instance_id: int,
	generation: int,
	known_mtime: int = -1,
	stat_only_if_unchanged: bool = false
) -> int:
	if abs_path.is_empty() or card_instance_id <= 0:
		return -1
	var validated_path: String = SafeLauncherCls.validate_media_path(
		abs_path, SafeLauncherCls.IMAGE_EXTS, false, true
	)
	if validated_path.is_empty():
		return -1
	var task_id: int = WorkerThreadPool.add_task(
		_worker_decode_image.bind(
			validated_path, card_instance_id, generation, known_mtime, stat_only_if_unchanged
		),
		false,
		"RefImageDecode"
	)
	_active_task_ids.append(task_id)
	return task_id


## Reserves a collision-free filename inside `abs_dir`, respecting in-flight async copy targets.
func reserve_unique_filename(abs_dir: String, base_name: String) -> String:
	var ext: String = base_name.get_extension().to_lower()
	var stem: String = base_name.get_basename().strip_edges()
	if stem.is_empty():
		stem = "ref"
	var clean_name: String = stem if ext.is_empty() else "%s.%s" % [stem, ext]
	var suffix: int = 2
	while (
		FileAccess.file_exists(abs_dir.path_join(clean_name))
		or _reserved_copy_paths.has(abs_dir.path_join(clean_name))
	):
		clean_name = (
			"%s_%d" % [stem, suffix] if ext.is_empty() else "%s_%d.%s" % [stem, suffix, ext]
		)
		suffix += 1
	_reserved_copy_paths[abs_dir.path_join(clean_name)] = true
	return clean_name


## Reserves a collision-free project media destination and dispatches an async copy if needed.
func queue_project_media_copy(
	src_path: String,
	project_id: String,
	project_media_dir: String,
	ch_id: String,
	item_id: String,
	item_kind: String
) -> Dictionary:
	if project_id.is_empty():
		return {"path": src_path, "queued": false}
	var abs_src: String = ProjectSettings.globalize_path(src_path)
	if not FileAccess.file_exists(abs_src):
		return {"path": src_path, "queued": false}
	var dir_virtual: String = "%s/%s" % [project_media_dir, project_id]
	var abs_dir: String = ProjectSettings.globalize_path(dir_virtual)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	if abs_src.begins_with(abs_dir + "/"):
		return {"path": dir_virtual.path_join(abs_src.get_file()), "queued": false}
	var fname: String = reserve_unique_filename(abs_dir, abs_src.get_file())
	var abs_dest: String = abs_dir.path_join(fname)
	enqueue_file_copy(abs_src, abs_dest, {
		"project_id": project_id,
		"chapter_id": ch_id,
		"item_id": item_id,
		"item_kind": item_kind,
		"dest_virtual": dir_virtual.path_join(fname)
	})
	return {"path": src_path, "queued": true}


## Dispatches a background `DirAccess.copy_absolute()` job to WorkerThreadPool.
func enqueue_file_copy(abs_src: String, abs_dest: String, meta: Dictionary) -> int:
	if abs_src.is_empty() or abs_dest.is_empty():
		return -1
	var task_id: int = WorkerThreadPool.add_task(
		_worker_copy_file.bind(abs_src, abs_dest, meta.duplicate(true)),
		false,
		"RefFileCopy"
	)
	_active_task_ids.append(task_id)
	return task_id


## Drains decoded image uploads and hydrates queued card shells within `UPLOAD_BUDGET_USEC`.
func drain_image_uploads(
	generation: int, on_card_loaded: Callable = Callable()
) -> int:
	var start_usec: int = Time.get_ticks_usec()
	var uploaded: int = 0
	while uploaded < MAX_UPLOADS_PER_FRAME:
		if uploaded > 0 and (Time.get_ticks_usec() - start_usec) >= UPLOAD_BUDGET_USEC:
			break
		var res: Dictionary = _pop_one_image_result()
		if res.is_empty():
			break
		if int(res.get("generation", -1)) != generation:
			continue
		uploaded += _apply_image_result_to_targets(res, on_card_loaded)
	_drain_hydration_queue(generation, start_usec, uploaded)
	return uploaded


## Drains completed background file copy payloads and releases their reserved destination paths.
func pop_all_copy_results() -> Array[Dictionary]:
	_mutex.lock()
	if _copy_queue.is_empty():
		_mutex.unlock()
		return []
	var out: Array[Dictionary] = _copy_queue.duplicate()
	_copy_queue.clear()
	_mutex.unlock()
	for res: Dictionary in out:
		_reserved_copy_paths.erase(str(res.get("abs_dest", "")))
	return out


## Applies completed background copies to `project` and live cards, returning update flags.
func drain_completed_copies(
	project: Dictionary, active_project_id: String, world_node: Control
) -> Dictionary:
	var copies: Array[Dictionary] = pop_all_copy_results()
	if copies.is_empty():
		return {"any_updated": false, "media_updated": false}
	var any_updated: bool = false
	var media_updated: bool = false
	for res: Dictionary in copies:
		if not bool(res.get("ok", false)):
			continue
		var meta_var: Variant = res.get("meta")
		if not (meta_var is Dictionary):
			continue
		var meta: Dictionary = meta_var
		if str(meta.get("project_id", "")) != active_project_id:
			continue
		if _apply_completed_copy(project, world_node, res, meta):
			any_updated = true
			if str(meta.get("item_kind", "")) == "media":
				media_updated = true
	return {"any_updated": any_updated, "media_updated": media_updated}


## Updates the matching image or media item path in `project` after a background copy succeeds.
func _apply_completed_copy(
	project: Dictionary, world_node: Control, res: Dictionary, meta: Dictionary
) -> bool:
	var ch_id: String = str(meta.get("chapter_id", ""))
	var item_id: String = str(meta.get("item_id", ""))
	var item_kind: String = str(meta.get("item_kind", ""))
	var dest_virtual: String = str(meta.get("dest_virtual", ""))
	var idx: int = ProjectSchemaCls.find_chapter_index(project, ch_id)
	var chs_var: Variant = project.get("chapters")
	if idx < 0 or not (chs_var is Array) or dest_virtual.is_empty():
		return false
	var chs: Array = chs_var
	var ch_var: Variant = chs[idx]
	if not (ch_var is Dictionary):
		return false
	var ch: Dictionary = ch_var
	var rb_var: Variant = ch.get("ref_board")
	if not (rb_var is Dictionary):
		return false
	var rb: Dictionary = rb_var
	var list_key: String = "images" if item_kind == "image" else "media_refs"
	var list_var: Variant = rb.get(list_key)
	if not (list_var is Array):
		return false
	var list: Array = list_var
	for item_var: Variant in list:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		if str(d.get("id", "")) == item_id:
			d["path"] = dest_virtual
			if item_kind == "image":
				RefImageCardCls.alias_cached_texture(
					str(res.get("abs_src", "")),
					str(res.get("abs_dest", "")),
					int(res.get("mtime", -1))
				)
				_update_live_card_path(world_node, ch_id, item_id, dest_virtual)
			return true
	return false


## Updates a live [RefImageCard]'s path and triggers a validated reload after local copy completes.
func _update_live_card_path(
	world_node: Control, ch_id: String, card_id: String, new_path: String
) -> void:
	if world_node == null or not is_instance_valid(world_node):
		return
	for child: Node in world_node.get_children():
		if child is RefImageCardCls:
			var card: RefImageCardCls = child
			if card.chapter_id == ch_id and card.card_id == card_id:
				card.update_image_path(new_path)
				enqueue_card_load(card, get_generation())
				return


## Reaps completed WorkerThreadPool task IDs and returns the remaining active task count.
func reap_completed_tasks() -> int:
	for i: int in range(_active_task_ids.size() - 1, -1, -1):
		var tid: int = _active_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_active_task_ids.remove_at(i)
	return _active_task_ids.size()


## Returns true if any worker tasks are still running or queued results await main-thread drain.
func has_pending_work() -> bool:
	if not _active_task_ids.is_empty() or _has_pending_hydration():
		return true
	_mutex.lock()
	var pending: bool = not _image_queue.is_empty() or not _copy_queue.is_empty()
	_mutex.unlock()
	return pending


## Returns the number of currently tracked WorkerThreadPool task IDs.
func get_active_task_count() -> int:
	return _active_task_ids.size()


## Invalidates pending image jobs, waits for all active worker tasks to finish, and clears queues.
func shutdown() -> void:
	bump_generation()
	for tid: int in _active_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_active_task_ids.clear()
	_reserved_copy_paths.clear()
	_clear_hydration_queue()
	_gen_stat_paths.clear()
	_stat_target_cards.clear()
	_mutex.lock()
	_image_queue.clear()
	_copy_queue.clear()
	_stat_verified_msec.clear()
	_mutex.unlock()


## Returns true if unconsumed entries remain in `_hydration_queue`.
func _has_pending_hydration() -> bool:
	return _hydration_head < _hydration_queue.size()


## Clears `_hydration_queue` and resets its O(1) read cursor back to `0`.
func _clear_hydration_queue() -> void:
	_hydration_queue.clear()
	_hydration_head = 0


## Hydrates queued card shells within the remaining `HYDRATION_BUDGET_USEC` frame budget.
func _drain_hydration_queue(generation: int, start_usec: int, uploaded: int) -> int:
	if not _has_pending_hydration():
		return 0
	var hydrated: int = 0
	while _hydration_head < _hydration_queue.size():
		if (
			(hydrated > 0 or uploaded > 0)
			and (Time.get_ticks_usec() - start_usec) >= HYDRATION_BUDGET_USEC
		):
			break
		var item: Dictionary = _hydration_queue[_hydration_head]
		_hydration_head += 1
		if int(item.get("generation", -1)) != generation:
			continue
		var obj: Object = instance_from_id(int(item.get("card_instance_id", 0)))
		if not is_instance_valid(obj) or not (obj is RefImageCardCls):
			continue
		var card: RefImageCardCls = obj
		if not card.is_ui_hydrated():
			card.hydrate_ui()
			hydrated += 1
	if _hydration_head >= _hydration_queue.size():
		_clear_hydration_queue()
	return hydrated


## Registers a cached card for path invalidation and dispatches one stat task if stale/untracked.
func _enqueue_cached_stat_check(
	abs_path: String, card_instance_id: int, generation: int, cached_mtime: int
) -> bool:
	if abs_path.is_empty():
		return false
	_register_stat_target(abs_path, card_instance_id)
	if _is_path_stat_fresh(abs_path):
		return false
	if _gen_stat_paths.has(abs_path):
		return false
	_gen_stat_paths[abs_path] = true
	var tid: int = enqueue_image_decode(
		abs_path, card_instance_id, generation, cached_mtime, true
	)
	if tid < 0:
		_gen_stat_paths.erase(abs_path)
		return false
	return true


## Records `card_instance_id` as a live listener for invalidations on `validated_path`.
func _register_stat_target(validated_path: String, card_instance_id: int) -> void:
	var list_var: Variant = _stat_target_cards.get(validated_path)
	var ids: Array[int] = []
	if list_var is Array:
		ids = list_var
	else:
		_stat_target_cards[validated_path] = ids
	if not ids.has(card_instance_id):
		ids.append(card_instance_id)


## Returns true if `abs_path` was verified on disk within `_stat_freshness_msec`.
func _is_path_stat_fresh(abs_path: String) -> bool:
	if _stat_freshness_msec <= 0 or abs_path.is_empty():
		return false
	var now_msec: int = Time.get_ticks_msec()
	_mutex.lock()
	var has_entry: bool = _stat_verified_msec.has(abs_path)
	var verified_at: int = int(_stat_verified_msec.get(abs_path, 0)) if has_entry else 0
	_mutex.unlock()
	return has_entry and (now_msec - verified_at) < _stat_freshness_msec


## Marks `abs_path` as freshly verified on disk at the current millisecond tick.
func _mark_path_verified(abs_path: String) -> void:
	if abs_path.is_empty():
		return
	var now_msec: int = Time.get_ticks_msec()
	_mutex.lock()
	_stat_verified_msec[abs_path] = now_msec
	_mutex.unlock()


## Clears any recorded stat freshness timestamp for `abs_path`.
func _clear_path_verified(abs_path: String) -> void:
	if abs_path.is_empty():
		return
	_mutex.lock()
	_stat_verified_msec.erase(abs_path)
	_mutex.unlock()


## Collects all live `RefImageCard` targets for a worker decode/invalidation payload.
func _collect_result_target_cards(
	primary_id: int, abs_path: String
) -> Array[RefImageCardCls]:
	var targets: Array[RefImageCardCls] = []
	var seen_ids: Dictionary = {}
	var candidate_ids: Array[int] = []
	if primary_id > 0:
		candidate_ids.append(primary_id)
	if not abs_path.is_empty() and _stat_target_cards.has(abs_path):
		var tracked_var: Variant = _stat_target_cards.get(abs_path)
		if tracked_var is Array:
			var tracked: Array = tracked_var
			for cid_var: Variant in tracked:
				var cid: int = int(cid_var)
				if cid > 0 and cid != primary_id:
					candidate_ids.append(cid)
	for cid: int in candidate_ids:
		if seen_ids.has(cid):
			continue
		seen_ids[cid] = true
		var obj: Object = instance_from_id(cid)
		if not is_instance_valid(obj) or not (obj is RefImageCardCls):
			continue
		var card: RefImageCardCls = obj
		if cid != primary_id and not abs_path.is_empty():
			if card.get_resolved_abs_path() != abs_path:
				continue
		targets.append(card)
	return targets


## Applies one worker decode or invalidation payload to every live card referencing its path.
func _apply_image_result_to_targets(
	res: Dictionary, on_card_loaded: Callable
) -> int:
	var primary_id: int = int(res.get("card_instance_id", 0))
	var abs_path: String = str(res.get("abs_path", ""))
	var targets: Array[RefImageCardCls] = _collect_result_target_cards(primary_id, abs_path)
	if targets.is_empty():
		return 0
	var img_var: Variant = res.get("image")
	if str(res.get("status", "")) != "ok" or not (img_var is Image):
		RefImageCardCls.erase_cached_texture(abs_path)
		_clear_path_verified(abs_path)
		for card: RefImageCardCls in targets:
			card.apply_missing_state()
		return 1
	var aspect: float = maxf(0.05, float(res.get("aspect", 1.5)))
	var mtime: int = int(res.get("mtime", -1))
	var tex: ImageTexture = null
	var cached: Dictionary = RefImageCardCls.touch_cached_entry(abs_path)
	if not cached.is_empty() and int(cached.get("mtime", -2)) == mtime:
		var cached_tex: Variant = cached.get("tex")
		if cached_tex is ImageTexture:
			tex = cached_tex
	if tex == null:
		var img: Image = img_var
		tex = ImageTexture.create_from_image(img)
		RefImageCardCls.store_cached_texture(abs_path, tex, aspect, mtime)
	_mark_path_verified(abs_path)
	for card: RefImageCardCls in targets:
		card.apply_loaded_texture(tex, aspect, mtime)
		if on_card_loaded.is_valid():
			on_card_loaded.call(card)
	return 1


## Pops one completed image decode payload from the front of the queue, or `{}` if empty.
func _pop_one_image_result() -> Dictionary:
	_mutex.lock()
	if _image_queue.is_empty():
		_mutex.unlock()
		return {}
	var item: Dictionary = _image_queue.pop_front()
	_mutex.unlock()
	return item


## Worker routine performing off-thread disk stat, image decode, Lanczos downscale, and mipmaps.
func _worker_decode_image(
	abs_path: String,
	card_instance_id: int,
	generation: int,
	known_mtime: int,
	stat_only_if_unchanged: bool
) -> void:
	if generation != get_generation():
		return
	var validated: String = SafeLauncherCls.validate_media_path(
		abs_path, SafeLauncherCls.IMAGE_EXTS, false, true
	)
	if validated.is_empty():
		_push_missing_result(generation, card_instance_id, abs_path)
		return
	abs_path = validated
	var exists_on_disk: bool = not abs_path.is_empty() and FileAccess.file_exists(abs_path)
	var res_path: String = _resolve_bundled_res_path(abs_path) if not exists_on_disk else ""
	var exists_in_pck: bool = not res_path.is_empty() and FileAccess.file_exists(res_path)
	if not exists_on_disk and not exists_in_pck:
		if stat_only_if_unchanged:
			_clear_path_verified(abs_path)
		_push_missing_result(generation, card_instance_id, abs_path)
		return
	var mtime: int = int(FileAccess.get_modified_time(abs_path)) if exists_on_disk else 0
	if stat_only_if_unchanged and known_mtime >= 0 and mtime == known_mtime:
		_mark_path_verified(abs_path)
		return
	var decoded: Dictionary = _decode_and_resize_image(abs_path, generation)
	if decoded.is_empty():
		return
	if not bool(decoded.get("ok", false)):
		if stat_only_if_unchanged:
			_clear_path_verified(abs_path)
		_push_missing_result(generation, card_instance_id, abs_path)
		return
	_push_image_result({
		"generation": generation,
		"card_instance_id": card_instance_id,
		"abs_path": abs_path,
		"status": "ok",
		"image": decoded.get("image"),
		"aspect": float(decoded.get("aspect", 1.5)),
		"mtime": mtime
	})


## Decodes `abs_path`, downscales above `MAX_PROXY_DIM` with Lanczos, and generates mipmaps.
func _decode_and_resize_image(abs_path: String, generation: int) -> Dictionary:
	if generation != get_generation():
		return {}
	var img: Image = null
	if not abs_path.begins_with("res://") and FileAccess.file_exists(abs_path):
		img = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		var res_path: String = _resolve_bundled_res_path(abs_path)
		if not res_path.is_empty() and FileAccess.file_exists(res_path):
			var raw_bytes: PackedByteArray = FileAccess.get_file_as_bytes(res_path)
			img = _decode_image_from_buffer(raw_bytes, res_path.get_extension().to_lower())
	if img == null or img.is_empty():
		return {"ok": false}
	var orig_w: int = img.get_width()
	var orig_h: int = img.get_height()
	var img_w: float = maxf(1.0, float(orig_w))
	var img_h: float = maxf(1.0, float(orig_h))
	var aspect: float = img_w / img_h
	var max_dim: int = maxi(orig_w, orig_h)
	if max_dim > MAX_PROXY_DIM:
		if generation != get_generation():
			return {}
		var scale_f: float = float(MAX_PROXY_DIM) / float(max_dim)
		var tw: int = maxi(1, roundi(img_w * scale_f))
		var th: int = maxi(1, roundi(img_h * scale_f))
		img.resize(tw, th, Image.INTERPOLATE_LANCZOS)
	if generation != get_generation():
		return {}
	img.generate_mipmaps()
	if generation != get_generation():
		return {}
	return {"ok": true, "image": img, "aspect": aspect}


## Maps `path` to a bundled `res://` path if it is already virtual or resides inside `res://`.
static func _resolve_bundled_res_path(path: String) -> String:
	var trimmed: String = path.strip_edges()
	if trimmed.is_empty():
		return ""
	if trimmed.begins_with("res://"):
		return trimmed
	var norm: String = trimmed.replace("\\", "/").simplify_path()
	var res_root: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	res_root = res_root.simplify_path().trim_suffix("/")
	if not res_root.is_empty() and norm.begins_with(res_root + "/"):
		return "res://" + norm.substr(res_root.length() + 1)
	return ""


## Decodes an in-memory image buffer by extension for PCK-bundled `res://` assets.
static func _decode_image_from_buffer(bytes: PackedByteArray, ext: String) -> Image:
	if bytes.is_empty():
		return null
	var img: Image = Image.new()
	var err: Error = ERR_UNAVAILABLE
	match ext:
		"png":
			err = img.load_png_from_buffer(bytes)
		"jpg", "jpeg":
			err = img.load_jpg_from_buffer(bytes)
		"webp":
			err = img.load_webp_from_buffer(bytes)
		"bmp":
			err = img.load_bmp_from_buffer(bytes)
		"svg":
			err = img.load_svg_from_buffer(bytes)
		_:
			return null
	return img if err == OK and not img.is_empty() else null


## Worker routine copying a media file to the project folder without blocking the main thread.
func _worker_copy_file(abs_src: String, abs_dest: String, meta: Dictionary) -> void:
	var err: Error = DirAccess.copy_absolute(abs_src, abs_dest)
	var mtime: int = int(FileAccess.get_modified_time(abs_dest)) if err == OK else -1
	_mutex.lock()
	_copy_queue.append({
		"ok": (err == OK),
		"abs_src": abs_src,
		"abs_dest": abs_dest,
		"mtime": mtime,
		"meta": meta
	})
	_mutex.unlock()


## Pushes a missing-file payload into `_image_queue` if its generation is still current.
func _push_missing_result(generation: int, card_instance_id: int, abs_path: String) -> void:
	_push_image_result({
		"generation": generation,
		"card_instance_id": card_instance_id,
		"abs_path": abs_path,
		"status": "missing",
		"image": null,
		"aspect": 1.5,
		"mtime": -1
	})


## Pushes a decode result into `_image_queue` only if its generation is still current.
func _push_image_result(payload: Dictionary) -> void:
	_mutex.lock()
	if int(payload.get("generation", -1)) == _generation:
		_image_queue.append(payload)
	_mutex.unlock()
