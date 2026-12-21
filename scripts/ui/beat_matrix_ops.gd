## Pure static operations for per-Act Beat Matrix slot counts, range select, and insert moves.
class_name BeatMatrixOps
extends RefCounted

## ScreenplayModel preload for coordinate parsing and filled-cell checks.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## ProjectSchema preload for allocating unique beat IDs when duplicating cells.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")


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


## Returns all coords in reading order (`act -> slot_idx`) between `anchor` and `end` inclusive.
static func get_range_coords(
	matrix: Dictionary,
	anchor_coord: String,
	end_coord: String
) -> Array[String]:
	var counts: Array[int] = ensure_act_slot_counts(matrix)
	var cols: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var ordered: Array[String] = []
	for act_idx: int in range(counts.size()):
		for slot_idx: int in range(counts[act_idx]):
			ordered.append(slot_index_to_coord(act_idx, slot_idx, cols))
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
	target_coord: String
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
	return true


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


## Clears filled cells in `coords` (or deletes empty slots if none are filled); returns count.
static func clear_or_delete_coords(matrix: Dictionary, coords: Array[String]) -> int:
	if coords.is_empty():
		return 0
	var cells: Dictionary = _get_cells_dict(matrix)
	var cleared: int = 0
	for coord: String in coords:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary and ScreenplayModelCls.is_cell_filled(c_var):
			cells.erase(coord)
			cleared += 1
	if cleared > 0:
		return cleared
	var deleted: int = 0
	for i: int in range(coords.size() - 1, -1, -1):
		if delete_empty_slot(matrix, coords[i]):
			deleted += 1
	return deleted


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
	var target_act: int = last_pos.x
	var insert_slot: int = last_pos.y * cols + last_pos.z + 1
	var clones: Array[Dictionary] = []
	for coord: String in sorted_sel:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var clone: Dictionary = (c_var as Dictionary).duplicate(true)
			clone["beat_uid"] = ProjectSchemaCls.next_beat_uid(project)
			clone["seq_code"] = ""
			clones.append(clone)
	_insert_items_into_act(cells, counts, target_act, insert_slot, cols, clones)
	matrix["act_slot_counts"] = counts
	matrix["cells"] = cells
	_sync_matrix_rows(matrix, counts, cols)
	for i: int in range(clones.size()):
		var dest_coord: String = slot_index_to_coord(target_act, insert_slot + i, cols)
		clones[i]["seq_code"] = ScreenplayModelCls.allocate_seq_code_for_coord(chapter, dest_coord)
	return clones.size()
