## Pure static operations for per-Act Beat Matrix slot counts, range select, and insert moves.
class_name BeatMatrixOps
extends RefCounted

## ScreenplayModel preload for coordinate parsing and filled-cell checks.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## ProjectSchema preload for allocating unique beat IDs when duplicating cells.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## ProppArchetypeLinks preload for preserving card framework_meta.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## EntityRegistry preload for normalizing linked Game Bible entity tags.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Script path for runtime-loading BeatCardColors without preload-before-autoload issues.
const BEAT_CARD_COLORS_PATH: String = "res://scripts/ui/beat_card_colors.gd"


## Initializes or normalizes `matrix["act_slot_counts"]` (one `int >= 1` per Act).
static func ensure_act_slot_counts(matrix: Dictionary) -> Array[int]:
	var act_count: int = clampi(int(matrix.get("act_count", 3)), 1, 5)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(1, int(matrix.get("rows", 4)))
	var default_count: int = maxi(1, rows * cols)
	var counts: Array[int] = []
	var raw_var: Variant = matrix.get("act_slot_counts")
	if raw_var is Array:
		var raw_arr: Array = raw_var
		for i: int in range(act_count):
			if i < raw_arr.size():
				counts.append(maxi(1, int(raw_arr[i])))
			else:
				counts.append(default_count)
	else:
		for _i: int in range(act_count):
			counts.append(default_count)
	var cells: Dictionary = _get_cells_dict(matrix)
	for key_var: Variant in cells.keys():
		var c_var: Variant = cells.get(key_var)
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		if not ScreenplayModelCls.is_cell_filled(c_dict):
			continue
		var pos: Vector3i = ScreenplayModelCls.parse_coord(str(key_var))
		if pos.x >= 0 and pos.x < act_count and pos.y >= 0 and pos.z >= 0:
			var slot_idx: int = pos.y * cols + pos.z
			counts[pos.x] = maxi(counts[pos.x], slot_idx + 1)
	matrix["act_slot_counts"] = counts
	return counts


## Returns the configured slot count (`>= 1`) for `act_idx` in `matrix`.
static func get_act_slot_count(matrix: Dictionary, act_idx: int) -> int:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	if act_idx >= 0 and act_idx < counts.size():
		return counts[act_idx]
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(1, int(matrix.get("rows", 4)))
	return maxi(1, rows * cols)


## Converts a matrix coordinate string (`a{act}_r{row}_c{col}`) to a linear slot index.
static func coord_to_slot_index(coord: String, cols: int) -> int:
	var pos: Vector3i = ScreenplayModelCls.parse_coord(coord)
	if pos.x < 0 or pos.y < 0 or pos.z < 0:
		return -1
	var safe_cols: int = maxi(1, cols)
	return pos.y * safe_cols + pos.z


## Converts `(act_idx, slot_idx)` into a canonical coordinate string (`a{act}_r{row}_c{col}`).
static func slot_index_to_coord(act_idx: int, slot_idx: int, cols: int) -> String:
	var safe_cols: int = maxi(1, cols)
	var safe_slot: int = maxi(0, slot_idx)
	var row: int = safe_slot / safe_cols
	var col: int = safe_slot % safe_cols
	return "a%d_r%d_c%d" % [maxi(0, act_idx), row, col]


## Appends one empty slot to `act_idx`, updates `matrix["rows"]`, and returns the new coord.
static func add_slot_to_act(matrix: Dictionary, act_idx: int) -> String:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	if act_idx < 0 or act_idx >= counts.size():
		return ""
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var new_slot_idx: int = counts[act_idx]
	counts[act_idx] = new_slot_idx + 1
	matrix["act_slot_counts"] = counts
	_sync_matrix_rows(matrix, counts, cols)
	return slot_index_to_coord(act_idx, new_slot_idx, cols)


## Deletes an empty slot at `coord`, shifting later slots in the same Act down by `-1`.
static func delete_empty_slot(matrix: Dictionary, coord: String) -> bool:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var pos: Vector3i = ScreenplayModelCls.parse_coord(coord)
	if pos.x < 0 or pos.x >= counts.size() or pos.y < 0 or pos.z < 0:
		return false
	var target_idx: int = pos.y * cols + pos.z
	if counts[pos.x] <= 1 or target_idx >= counts[pos.x]:
		return false
	var cells: Dictionary = _get_cells_dict(matrix)
	var target_var: Variant = cells.get(coord)
	if target_var is Dictionary and ScreenplayModelCls.is_cell_filled(target_var):
		return false
	var next_cells: Dictionary = {}
	for key_var: Variant in cells.keys():
		var k_str: String = str(key_var)
		var val: Variant = cells.get(key_var)
		var k_pos: Vector3i = ScreenplayModelCls.parse_coord(k_str)
		if k_pos.x != pos.x or k_pos.y < 0 or k_pos.z < 0:
			next_cells[k_str] = val
			continue
		var k_slot: int = k_pos.y * cols + k_pos.z
		if k_slot < target_idx:
			next_cells[k_str] = val
		elif k_slot > target_idx:
			next_cells[slot_index_to_coord(pos.x, k_slot - 1, cols)] = val
	counts[pos.x] = counts[pos.x] - 1
	matrix["act_slot_counts"] = counts
	matrix["cells"] = next_cells
	_sync_matrix_rows(matrix, counts, cols)
	return true


## Loads [BeatCardColors] at runtime so data-layer preloads never compile autoload refs early.
static func _load_beat_card_colors() -> GDScript:
	return ResourceLoader.load(BEAT_CARD_COLORS_PATH) as GDScript


## Returns true when `cell` has content matching [BeatMatrixCell]'s filled-card definition.
static func _is_cell_filled_for_filter(cell: Dictionary) -> bool:
	var colors_cls: GDScript = _load_beat_card_colors()
	var synopsis: String = (
		str(colors_cls.call(&"get_cell_synopsis", cell)).strip_edges()
		if colors_cls != null
		else str(cell.get("synopsis", cell.get("notes", ""))).strip_edges()
	)
	return (
		not str(cell.get("custom_title", "")).strip_edges().is_empty()
		or not synopsis.is_empty()
		or not ScreenplayModelCls.extract_beat_ids(cell).is_empty()
	)


## Returns true when `coord` is visible under active `search_query` and `color_filter`.
static func is_coord_visible(
	cells: Dictionary,
	coord: String,
	search_query: String = "",
	color_filter: String = ""
) -> bool:
	var colors_cls: GDScript = _load_beat_card_colors()
	var search_q: String = search_query.strip_edges()
	var color_f: String = (
		str(colors_cls.call(&"normalize_tag", color_filter))
		if colors_cls != null
		else color_filter.strip_edges().to_lower()
	)
	if search_q.is_empty() and color_f.is_empty():
		return true
	var c_var: Variant = cells.get(coord)
	if not (c_var is Dictionary):
		return false
	var c_dict: Dictionary = c_var
	if not _is_cell_filled_for_filter(c_dict):
		return false
	if colors_cls == null:
		return true
	return bool(colors_cls.call(&"cell_matches_filter", c_dict, search_q, color_f))


## Filters `coords` to entries visible under `search_query` and `color_filter`, preserving order.
static func prune_hidden_coords(
	cells: Dictionary,
	coords: Array[String],
	search_query: String = "",
	color_filter: String = ""
) -> Array[String]:
	var colors_cls: GDScript = _load_beat_card_colors()
	var search_q: String = search_query.strip_edges()
	var color_f: String = (
		str(colors_cls.call(&"normalize_tag", color_filter))
		if colors_cls != null
		else color_filter.strip_edges().to_lower()
	)
	if search_q.is_empty() and color_f.is_empty():
		return coords.duplicate()
	var out: Array[String] = []
	for coord: String in coords:
		if is_coord_visible(cells, coord, search_q, color_f):
			out.append(coord)
	return out


## Counts filled slots within `act_idx` in `matrix` using [BeatMatrixCell]'s filled rule.
static func count_filled_in_act(matrix: Dictionary, act_idx: int) -> int:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	if act_idx < 0 or act_idx >= counts.size():
		return 0
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var cells: Dictionary = _get_cells_dict(matrix)
	var filled: int = 0
	for slot_idx: int in range(counts[act_idx]):
		var coord: String = slot_index_to_coord(act_idx, slot_idx, cols)
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary and _is_cell_filled_for_filter(c_var):
			filled += 1
	return filled


## Returns visible coords in reading order (`act -> slot_idx`) between `anchor` and `end`.
static func get_range_coords(
	matrix: Dictionary,
	anchor_coord: String,
	end_coord: String,
	search_query: String = "",
	color_filter: String = ""
) -> Array[String]:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var colors_cls: GDScript = _load_beat_card_colors()
	var search_q: String = search_query.strip_edges()
	var color_f: String = (
		str(colors_cls.call(&"normalize_tag", color_filter))
		if colors_cls != null
		else color_filter.strip_edges().to_lower()
	)
	var is_filtering: bool = not search_q.is_empty() or not color_f.is_empty()
	var cells: Dictionary = _get_cells_dict(matrix) if is_filtering else {}
	var ordered: Array[String] = []
	for act_idx: int in range(counts.size()):
		for slot_idx: int in range(counts[act_idx]):
			var coord: String = slot_index_to_coord(act_idx, slot_idx, cols)
			if not is_filtering or is_coord_visible(cells, coord, search_q, color_f):
				ordered.append(coord)
	var idx_a: int = ordered.find(anchor_coord)
	var idx_b: int = ordered.find(end_coord)
	if idx_b < 0:
		return []
	if idx_a < 0:
		return [end_coord]
	var lo: int = mini(idx_a, idx_b)
	var hi: int = maxi(idx_a, idx_b)
	var out: Array[String] = []
	for i: int in range(lo, hi + 1):
		out.append(ordered[i])
	return out


## Moves filled selected cells to `target_coord`, shifting later slots right without overwrites.
static func move_selected_cells_insert(
	matrix: Dictionary,
	selected_coords: Array[String],
	target_coord: String,
	chapter: Dictionary = {}
) -> bool:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var target_pos: Vector3i = ScreenplayModelCls.parse_coord(target_coord)
	if target_pos.x < 0 or target_pos.x >= counts.size() or target_pos.y < 0 or target_pos.z < 0:
		return false
	var target_act: int = target_pos.x
	var target_slot: int = target_pos.y * cols + target_pos.z
	var cells: Dictionary = _get_cells_dict(matrix)
	var sorted_sel: Array[String] = _collect_unique_filled_sorted(cells, selected_coords, cols)
	if sorted_sel.is_empty():
		return false
	var moving_items: Array[Dictionary] = []
	for coord: String in sorted_sel:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var c_dict: Dictionary = c_var
			moving_items.append(c_dict.duplicate(true))
		cells.erase(coord)
	_insert_items_into_act(cells, counts, target_act, target_slot, cols, moving_items)
	matrix["act_slot_counts"] = counts
	matrix["cells"] = cells
	_sync_matrix_rows(matrix, counts, cols)
	if not chapter.is_empty():
		ScreenplayModelCls.reconcile_chapter_seqs(chapter)
	else:
		var inferred_ch: int = _infer_chapter_num_from_cells(cells)
		ScreenplayModelCls.reconcile_chapter_seqs({"chapter_num": inferred_ch, "matrix": matrix})
	return true


## Builds a Beat Bank card dictionary from a matrix cell preserving metadata and `entity_tags`.
static func build_bank_card_from_cell(cell: Dictionary, bank_uid: String) -> Dictionary:
	var synopsis: String = (
		str(cell.get("synopsis", "")) if cell.has("synopsis") else str(cell.get("notes", ""))
	)
	var card: Dictionary = {
		"uid": bank_uid,
		"beat_uid": str(cell.get("beat_uid", "")).strip_edges(),
		"seq_code": str(cell.get("seq_code", "")).strip_edges(),
		"custom_title": str(cell.get("custom_title", "")).strip_edges(),
		"beat_ids": ScreenplayModelCls.extract_beat_ids(cell),
		"synopsis": synopsis,
		"notes": str(cell.get("notes", "")),
		"color_tag": str(cell.get("color_tag", "")).strip_edges().to_lower(),
		"locked": bool(cell.get("locked", false)),
		"entity_tags": EntityRegistryCls.normalize_entity_tags(cell.get("entity_tags")),
		"links": ProjectSchemaCls.normalize_cell_links(cell.get("links"))
	}
	ProppArchetypeLinksCls.copy_framework_meta(cell, card)
	return card


## Moves filled cells at `coords` from `matrix` into `bank`, preserving `beat_uid` and `seq_code`.
static func move_cells_to_bank(
	matrix: Dictionary,
	bank: Array,
	coords: Array[String],
	next_uid_fn: Callable
) -> int:
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var cells: Dictionary = _get_cells_dict(matrix)
	var sorted_sel: Array[String] = _collect_unique_filled_sorted(cells, coords, cols)
	var moved: int = 0
	for coord: String in sorted_sel:
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary):
			continue
		var bank_uid: String = (
			str(next_uid_fn.call()) if next_uid_fn.is_valid() else "bank_%d" % moved
		)
		bank.append(build_bank_card_from_cell(c_var, bank_uid))
		cells.erase(coord)
		moved += 1
	return moved


## Returns sorted filled coords that would fall outside `(new_acts, new_cols)` bounds.
static func find_out_of_bounds_filled_coords(
	matrix: Dictionary,
	new_acts: int,
	new_cols: int
) -> Array[String]:
	var safe_acts: int = clampi(new_acts, 1, 5)
	var safe_cols: int = clampi(new_cols, 1, 6)
	var cells: Dictionary = _get_cells_dict(matrix)
	var out: Array[String] = []
	for key_var: Variant in cells.keys():
		var coord: String = str(key_var)
		var c_var: Variant = cells.get(key_var)
		if not (c_var is Dictionary) or not ScreenplayModelCls.is_cell_filled(c_var):
			continue
		var pos: Vector3i = ScreenplayModelCls.parse_coord(coord)
		if pos.x < 0 or pos.y < 0 or pos.z < 0:
			continue
		if pos.x >= safe_acts or pos.z >= safe_cols:
			out.append(coord)
	out.sort_custom(func(a: String, b: String) -> bool:
		var pa: Vector3i = ScreenplayModelCls.parse_coord(a)
		var pb: Vector3i = ScreenplayModelCls.parse_coord(b)
		if pa.x != pb.x:
			return pa.x < pb.x
		if pa.y != pb.y:
			return pa.y < pb.y
		return pa.z < pb.z
	)
	return out


## Resizes `matrix` to `(new_acts, new_cols)`, moving any out-of-bounds filled beats to `bank`.
static func shrink_matrix_moving_overflow(
	matrix: Dictionary,
	bank: Array,
	new_acts: int,
	new_cols: int,
	next_uid_fn: Callable
) -> int:
	var safe_acts: int = clampi(new_acts, 1, 5)
	var safe_cols: int = clampi(new_cols, 1, 6)
	var overflow: Array[String] = find_out_of_bounds_filled_coords(matrix, safe_acts, safe_cols)
	var moved: int = move_cells_to_bank(matrix, bank, overflow, next_uid_fn)
	matrix["act_count"] = safe_acts
	matrix["cols_per_act"] = safe_cols
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	_sync_matrix_rows(matrix, counts, safe_cols)
	return moved


## Infers chapter number (`>= 1`) from existing `seq_code` prefixes when chapter dict is omitted.
static func _infer_chapter_num_from_cells(cells: Dictionary) -> int:
	var min_num: int = -1
	for c_var: Variant in cells.values():
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		var num: int = ScreenplayModelCls.parse_seq_num(str(c_dict.get("seq_code", "")))
		if num >= 100 and (min_num < 0 or num < min_num):
			min_num = num
	if min_num >= ScreenplayModelCls.CHAPTER_SEQ_STRIDE:
		return maxi(1, min_num / ScreenplayModelCls.CHAPTER_SEQ_STRIDE)
	return maxi(1, min_num / 100) if min_num >= 100 else 1


## Returns the `cells` dictionary inside `matrix` (or empty dict if missing).
static func _get_cells_dict(matrix: Dictionary) -> Dictionary:
	var cells_var: Variant = matrix.get("cells")
	if cells_var is Dictionary:
		return cells_var
	return {}


## Recomputes `matrix["rows"]` as the max rows needed across all per-Act slot counts.
static func _sync_matrix_rows(matrix: Dictionary, counts: Array[int], cols: int) -> void:
	var safe_cols: int = maxi(1, cols)
	var max_rows: int = 1
	for c: int in counts:
		var need: int = int(ceil(float(maxi(1, c)) / float(safe_cols)))
		max_rows = maxi(max_rows, need)
	matrix["rows"] = max_rows


## Filters `coords` to unique filled cells and sorts them by `(act, slot_idx)`.
static func _collect_unique_filled_sorted(
	cells: Dictionary,
	coords: Array[String],
	cols: int
) -> Array[String]:
	var seen: Dictionary = {}
	var out: Array[String] = []
	for coord: String in coords:
		if seen.has(coord):
			continue
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary):
			continue
		if not ScreenplayModelCls.is_cell_filled(c_var):
			continue
		seen[coord] = true
		out.append(coord)
	out.sort_custom(func(a: String, b: String) -> bool:
		var pa: Vector3i = ScreenplayModelCls.parse_coord(a)
		var pb: Vector3i = ScreenplayModelCls.parse_coord(b)
		if pa.x != pb.x:
			return pa.x < pb.x
		return (pa.y * cols + pa.z) < (pb.y * cols + pb.z)
	)
	return out


## Inserts `moving_items` into `target_act` at `target_slot`, shifting occupied slots right.
static func _insert_items_into_act(
	cells: Dictionary,
	counts: Array[int],
	target_act: int,
	target_slot: int,
	cols: int,
	moving_items: Array[Dictionary]
) -> void:
	var old_count: int = counts[target_act]
	var max_slot: int = maxi(old_count, target_slot)
	var by_slot: Dictionary = {}
	var to_erase: Array[String] = []
	for key_var: Variant in cells.keys():
		var k_str: String = str(key_var)
		var k_pos: Vector3i = ScreenplayModelCls.parse_coord(k_str)
		if k_pos.x != target_act or k_pos.y < 0 or k_pos.z < 0:
			continue
		var k_slot: int = k_pos.y * cols + k_pos.z
		by_slot[k_slot] = cells.get(key_var)
		max_slot = maxi(max_slot, k_slot + 1)
		to_erase.append(k_str)
	for k_str: String in to_erase:
		cells.erase(k_str)
	var new_slots: Array[Variant] = []
	for i: int in range(target_slot):
		new_slots.append(by_slot.get(i))
	for item: Dictionary in moving_items:
		new_slots.append(item)
	for i: int in range(target_slot, max_slot):
		new_slots.append(by_slot.get(i))
	var last_filled: int = -1
	for i: int in range(new_slots.size()):
		var entry: Variant = new_slots[i]
		if entry is Dictionary:
			cells[slot_index_to_coord(target_act, i, cols)] = entry
			last_filled = i
	counts[target_act] = maxi(old_count, last_filled + 1)


## Diffs old vs next selection sets and calls `set_selected()` only on changed cells.
static func apply_selection_diff(
	cells_by_coord: Dictionary,
	old_set: Dictionary,
	next_coords: Array[String]
) -> Dictionary:
	var next_set: Dictionary = {}
	for k: String in next_coords:
		next_set[k] = true
	for old_var: Variant in old_set.keys():
		var old_k: String = str(old_var)
		if not next_set.has(old_k):
			var old_cell: Variant = cells_by_coord.get(old_k)
			if is_instance_valid(old_cell) and old_cell is Control:
				(old_cell as Control).call(&"set_selected", false)
	for new_var: Variant in next_set.keys():
		var new_k: String = str(new_var)
		if not old_set.has(new_k):
			var new_cell: Variant = cells_by_coord.get(new_k)
			if is_instance_valid(new_cell) and new_cell is Control:
				(new_cell as Control).call(&"set_selected", true)
	return next_set


## Refreshes one cell widget in-place; returns `{ok, placed_delta, bt_delta, visible, act_index}`.
static func refresh_matrix_cell(
	cells_by_coord: Dictionary,
	cells: Dictionary,
	coord_key: String,
	is_selected: bool,
	entity_map: Dictionary = {},
	view_opts: Dictionary = {}
) -> Dictionary:
	var cell_var: Variant = cells_by_coord.get(coord_key)
	if not (is_instance_valid(cell_var) and cell_var is Control):
		return {"ok": false}
	var cell_w: Control = cell_var
	var was_filled: bool = bool(cell_w.get(&"is_filled"))
	var had_bt: bool = bool(cell_w.get(&"has_backtracking"))
	var act_idx: int = int(cell_w.get(&"act_index"))
	var c_var: Variant = cells.get(coord_key)
	var c_dict: Dictionary = c_var if c_var is Dictionary else {}
	var colors_cls: GDScript = _load_beat_card_colors()
	var search_q: String = str(view_opts.get("search_query", "")).strip_edges()
	var color_f: String = (
		str(colors_cls.call(&"normalize_tag", view_opts.get("color_filter", "")))
		if colors_cls != null
		else str(view_opts.get("color_filter", "")).strip_edges().to_lower()
	)
	var is_filtering: bool = not search_q.is_empty() or not color_f.is_empty()
	cell_w.call(
		&"setup", act_idx, int(cell_w.get(&"row_index")),
		int(cell_w.get(&"col_index")), c_dict, is_selected,
		bool(cell_w.get(&"can_delete_slot")), entity_map
	)
	var is_filled: bool = bool(cell_w.get(&"is_filled"))
	var is_visible: bool = true
	if is_filtering:
		is_visible = is_filled and (
			colors_cls == null
			or bool(colors_cls.call(&"cell_matches_filter", c_dict, search_q, color_f))
		)
	cell_w.visible = is_visible
	return {
		"ok": true,
		"placed_delta": int(is_filled) - int(was_filled),
		"bt_delta": int(bool(cell_w.get(&"has_backtracking"))) - int(had_bt),
		"visible": is_visible,
		"act_index": act_idx
	}


## Filters a cells dictionary keeping only locked entries.
static func filter_locked_cells(cells: Dictionary) -> Dictionary:
	var kept: Dictionary = {}
	for key_var: Variant in cells.keys():
		var c_var: Variant = cells[key_var]
		if c_var is Dictionary and bool((c_var as Dictionary).get("locked", false)):
			kept[key_var] = c_var
	return kept


## Filters a Beat Bank array keeping only locked cards.
static func filter_locked_bank(bank: Array) -> Array:
	var kept: Array = []
	for card_var: Variant in bank:
		if card_var is Dictionary and bool((card_var as Dictionary).get("locked", false)):
			kept.append(card_var)
	return kept


## Returns the `coord_key` of the focused [BeatMatrixCell] ancestor, or `""` if none.
static func resolve_focused_coord(viewport: Viewport) -> String:
	if viewport == null:
		return ""
	var node: Node = viewport.gui_get_focus_owner()
	while node != null:
		if node.get(&"coord_key") is String:
			var ck: String = str(node.get(&"coord_key")).strip_edges()
			if not ck.is_empty():
				return ck
		node = node.get_parent()
	return ""




## Duplicates filled cells in `coords` into the next slot after the last selected cell.
static func duplicate_coords(
	project: Dictionary,
	chapter: Dictionary,
	matrix: Dictionary,
	coords: Array[String]
) -> int:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var cells: Dictionary = _get_cells_dict(matrix)
	var sorted_sel: Array[String] = _collect_unique_filled_sorted(cells, coords, cols)
	if sorted_sel.is_empty():
		return 0
	var last_pos: Vector3i = ScreenplayModelCls.parse_coord(sorted_sel[sorted_sel.size() - 1])
	if last_pos.x < 0 or last_pos.x >= counts.size():
		return 0
	var ch_id: String = str(chapter.get("id", "")).strip_edges()
	var beat_scripts: Dictionary = {}
	var has_beat_scripts: bool = false
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var bs_var: Variant = (scr_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			beat_scripts = bs_var
			has_beat_scripts = true
	var target_act: int = last_pos.x
	var insert_slot: int = last_pos.y * cols + last_pos.z + 1
	var clones: Array[Dictionary] = []
	for coord: String in sorted_sel:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var src: Dictionary = c_var
			var old_uid: String = str(src.get("beat_uid", "")).strip_edges()
			var clone: Dictionary = src.duplicate(true)
			var new_uid: String = ProjectSchemaCls.next_beat_uid(project)
			clone["beat_uid"] = new_uid
			clone["seq_code"] = ""
			clone["locked"] = false
			if has_beat_scripts and not ch_id.is_empty() and not old_uid.is_empty():
				var old_key: String = ProjectSchemaCls.make_script_key(ch_id, old_uid)
				if beat_scripts.has(old_key):
					var new_key: String = ProjectSchemaCls.make_script_key(ch_id, new_uid)
					var entry_var: Variant = beat_scripts.get(old_key)
					if entry_var is Dictionary:
						beat_scripts[new_key] = (entry_var as Dictionary).duplicate(true)
					else:
						beat_scripts[new_key] = entry_var
			clones.append(clone)
	_insert_items_into_act(cells, counts, target_act, insert_slot, cols, clones)
	matrix["act_slot_counts"] = counts
	matrix["cells"] = cells
	_sync_matrix_rows(matrix, counts, cols)
	for i: int in range(clones.size()):
		var dest_coord: String = slot_index_to_coord(target_act, insert_slot + i, cols)
		clones[i]["seq_code"] = ScreenplayModelCls.allocate_seq_code_for_coord(
			chapter, dest_coord, project
		)
	return clones.size()


## Clears unlocked filled cells in `coords` (or deletes empty slots); returns detailed counts.
static func clear_or_delete_coords_detailed(
	matrix: Dictionary,
	coords: Array[String]
) -> Dictionary:
	if coords.is_empty():
		return {"cleared": 0, "deleted_slots": 0}
	var unique_coords: Array[String] = []
	var seen: Dictionary = {}
	for coord: String in coords:
		if not seen.has(coord):
			seen[coord] = true
			unique_coords.append(coord)
	var cells: Dictionary = _get_cells_dict(matrix)
	var had_filled: bool = false
	var cleared: int = 0
	for coord: String in unique_coords:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary and ScreenplayModelCls.is_cell_filled(c_var):
			had_filled = true
			if bool((c_var as Dictionary).get("locked", false)):
				continue
			cells.erase(coord)
			cleared += 1
	if had_filled:
		return {"cleared": cleared, "deleted_slots": 0}
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	unique_coords.sort_custom(func(a: String, b: String) -> bool:
		var pa: Vector3i = ScreenplayModelCls.parse_coord(a)
		var pb: Vector3i = ScreenplayModelCls.parse_coord(b)
		if pa.x != pb.x:
			return pa.x > pb.x
		return (pa.y * cols + pa.z) > (pb.y * cols + pb.z)
	)
	var deleted_slots: int = 0
	for coord: String in unique_coords:
		if delete_empty_slot(matrix, coord):
			deleted_slots += 1
	return {"cleared": 0, "deleted_slots": deleted_slots}


## Clears filled cells in `coords` (or deletes empty slots if none are filled); returns count.
static func clear_or_delete_coords(matrix: Dictionary, coords: Array[String]) -> int:
	var res: Dictionary = clear_or_delete_coords_detailed(matrix, coords)
	return int(res.get("cleared", 0)) + int(res.get("deleted_slots", 0))


