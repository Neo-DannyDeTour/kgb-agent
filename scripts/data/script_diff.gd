## Deterministic beat-level and line-level screenplay diff and selective snapshot restore helpers.
class_name ScriptDiff
extends RefCounted

## Preloaded schema helper for chapter lookup and composite beat script keys.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Preloaded screenplay helper for ordered beat collection and headings.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Maximum DP cell count for exact LCS before falling back to linear matching.
const MAX_LCS_CELLS: int = 250000

## BBCode color hex for added lines (Final Draft ScriptCompare blue).
const COLOR_ADD_HEX: String = "#60A5FA"

## BBCode color hex for deleted lines (Final Draft ScriptCompare red strikethrough).
const COLOR_DEL_HEX: String = "#F87171"

## BBCode color hex for muted headers and fold markers.
const COLOR_MUTED_HEX: String = "#9CA3AF"

## BBCode color hex for beat section headers.
const COLOR_HEADER_HEX: String = "#F59E0B"


## Escapes `[` characters so user screenplay text cannot inject raw BBCode tags.
static func escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


## Computes a deterministic line-level diff between `old_text` and `new_text`.
static func diff_lines(old_text: String, new_text: String) -> Array[Dictionary]:
	var old_lines: Array[String] = _split_lines(old_text)
	var new_lines: Array[String] = _split_lines(new_text)
	var prefix_len: int = 0
	var max_prefix: int = mini(old_lines.size(), new_lines.size())
	while prefix_len < max_prefix and old_lines[prefix_len] == new_lines[prefix_len]:
		prefix_len += 1

	var old_end: int = old_lines.size()
	var new_end: int = new_lines.size()
	while old_end > prefix_len and new_end > prefix_len \
			and old_lines[old_end - 1] == new_lines[new_end - 1]:
		old_end -= 1
		new_end -= 1

	var ops: Array[Dictionary] = []
	for i: int in range(prefix_len):
		ops.append({"type": "equal", "text": old_lines[i], "old_line": i + 1, "new_line": i + 1})

	var mid_old: Array[String] = old_lines.slice(prefix_len, old_end)
	var mid_new: Array[String] = new_lines.slice(prefix_len, new_end)
	if not mid_old.is_empty() or not mid_new.is_empty():
		var mid_ops: Array[Dictionary] = (
			_diff_lines_lcs(mid_old, mid_new, prefix_len, prefix_len)
			if mid_old.size() * mid_new.size() <= MAX_LCS_CELLS
			else _diff_lines_linear(mid_old, mid_new, prefix_len, prefix_len)
		)
		ops.append_array(mid_ops)

	var tail_count: int = old_lines.size() - old_end
	for t: int in range(tail_count):
		var oi: int = old_end + t
		var ni: int = new_end + t
		ops.append({"type": "equal", "text": old_lines[oi], "old_line": oi + 1, "new_line": ni + 1})
	return ops


## Compares two project snapshots at beat level and line level deterministically.
static func diff_projects(base_project: Dictionary, target_project: Dictionary) -> Dictionary:
	var base_map: Dictionary = _collect_beat_map(base_project)
	var target_map: Dictionary = _collect_beat_map(target_project)
	var ordered_keys: Array[String] = _merge_ordered_keys(base_map, target_map)
	var changed_beats: Array[Dictionary] = []
	var chapters_seen: Dictionary = {}
	var chapters_affected: Array[String] = []
	var total_added: int = 0
	var total_removed: int = 0

	for key: String in ordered_keys:
		var b_var: Variant = base_map.get(key)
		var t_var: Variant = target_map.get(key)
		var has_b: bool = (b_var is Dictionary)
		var has_t: bool = (t_var is Dictionary)
		var b_entry: Dictionary = b_var if has_b else {}
		var t_entry: Dictionary = t_var if has_t else {}
		var b_text: String = str(b_entry.get("text", ""))
		var t_text: String = str(t_entry.get("text", ""))
		var b_seq: String = str(b_entry.get("seq_code", ""))
		var t_seq: String = str(t_entry.get("seq_code", ""))
		var b_title: String = str(b_entry.get("custom_title", ""))
		var t_title: String = str(t_entry.get("custom_title", ""))
		if has_b and has_t and b_text == t_text and b_seq == t_seq and b_title == t_title:
			continue

		var status: String = "modified"
		if not has_b:
			status = "added"
		elif not has_t:
			status = "removed"

		var line_ops: Array[Dictionary] = diff_lines(b_text, t_text)
		var add_cnt: int = 0
		var del_cnt: int = 0
		for op: Dictionary in line_ops:
			var op_t: String = str(op.get("type", "equal"))
			if op_t == "add":
				add_cnt += 1
			elif op_t == "del":
				del_cnt += 1
		total_added += add_cnt
		total_removed += del_cnt

		var ref: Dictionary = t_entry if has_t else b_entry
		var ch_id: String = str(ref.get("chapter_id", ""))
		if not ch_id.is_empty() and not chapters_seen.has(ch_id):
			chapters_seen[ch_id] = true
			chapters_affected.append(ch_id)

		changed_beats.append({
			"key": key,
			"chapter_id": ch_id,
			"chapter_num": int(ref.get("chapter_num", 1)),
			"chapter_title": str(ref.get("chapter_title", "Chapter 1")),
			"beat_uid": str(ref.get("beat_uid", "")),
			"coord": str(ref.get("coord", "")),
			"seq_code": str(ref.get("seq_code", "")),
			"custom_title": str(ref.get("custom_title", "")),
			"beat_ids": ref.get("beat_ids", []),
			"status": status,
			"base_seq": b_seq,
			"target_seq": t_seq,
			"base_title": b_title,
			"target_title": t_title,
			"base_text": b_text,
			"target_text": t_text,
			"added_count": add_cnt,
			"removed_count": del_cnt,
			"line_ops": line_ops
		})

	return {
		"changed_beats": changed_beats,
		"changed_beat_count": changed_beats.size(),
		"added_lines": total_added,
		"removed_lines": total_removed,
		"chapters_affected": chapters_affected
	}


## Formats line diff ops into safe BBCode (blue additions, red strikethrough deletions).
static func format_line_diff_bbcode(
	line_ops: Array[Dictionary],
	context_lines: int = 3
) -> String:
	if line_ops.is_empty():
		return "[i][color=%s](empty)[/color][/i]" % COLOR_MUTED_HEX
	var visible_flags: Array[bool] = _compute_visible_lines(line_ops, context_lines)
	var out: Array[String] = []
	var hidden_run: int = 0
	for i: int in range(line_ops.size()):
		if not visible_flags[i]:
			hidden_run += 1
			continue
		if hidden_run > 0:
			out.append("[color=%s]... (%d) ...[/color]" % [COLOR_MUTED_HEX, hidden_run])
			hidden_run = 0
		var op: Dictionary = line_ops[i]
		var op_type: String = str(op.get("type", "equal"))
		var safe_txt: String = escape_bbcode(str(op.get("text", "")))
		if op_type == "add":
			out.append("[color=%s]+ %s[/color]" % [COLOR_ADD_HEX, safe_txt])
		elif op_type == "del":
			out.append("[color=%s][s]- %s[/s][/color]" % [COLOR_DEL_HEX, safe_txt])
		else:
			out.append("  %s" % safe_txt)
	if hidden_run > 0:
		out.append("[color=%s]... (%d) ...[/color]" % [COLOR_MUTED_HEX, hidden_run])
	return "\n".join(out)


## Formats one changed beat diff entry into safe BBCode with heading and line diff.
static func format_beat_diff_bbcode(beat_diff: Dictionary, lang: String = "en") -> String:
	var ch_num: int = int(beat_diff.get("chapter_num", 1))
	var seq: String = str(beat_diff.get("seq_code", ""))
	var title: String = str(beat_diff.get("custom_title", ""))
	var bids: Array[int] = _to_int_array(beat_diff.get("beat_ids"))
	var heading: String = ScreenplayModelCls.format_beat_heading(seq, title, bids, lang)
	var status: String = str(beat_diff.get("status", "modified")).to_upper()
	var add_c: int = int(beat_diff.get("added_count", 0))
	var del_c: int = int(beat_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s][Ch %d] %s[/color][/b]  [color=%s][%s] +%d / -%d[/color]" % [
			COLOR_HEADER_HEX, ch_num, escape_bbcode(heading),
			COLOR_MUTED_HEX, escape_bbcode(status), add_c, del_c
		]
	]
	var b_seq: String = str(beat_diff.get("base_seq", ""))
	var t_seq: String = str(beat_diff.get("target_seq", ""))
	if b_seq != t_seq and status == "MODIFIED":
		lines.append(
			"[color=%s]SEQ: [s]%s[/s][/color] -> [color=%s]%s[/color]" % [
				COLOR_DEL_HEX, escape_bbcode(b_seq), COLOR_ADD_HEX, escape_bbcode(t_seq)
			]
		)
	var b_title: String = str(beat_diff.get("base_title", ""))
	var t_title: String = str(beat_diff.get("target_title", ""))
	if b_title != t_title and status == "MODIFIED":
		lines.append(
			"[color=%s]Title: [s]%s[/s][/color] -> [color=%s]%s[/color]" % [
				COLOR_DEL_HEX, escape_bbcode(b_title), COLOR_ADD_HEX, escape_bbcode(t_title)
			]
		)
	var ops_var: Variant = beat_diff.get("line_ops")
	var ops: Array[Dictionary] = _to_dict_array(ops_var)
	lines.append(format_line_diff_bbcode(ops))
	return "\n".join(lines)


## Formats a full project diff dictionary into BBCode across all changed beats.
static func format_project_diff_bbcode(diff_result: Dictionary, lang: String = "en") -> String:
	var beats_var: Variant = diff_result.get("changed_beats")
	var beats: Array[Dictionary] = _to_dict_array(beats_var)
	if beats.is_empty():
		var msg: String = (
			"Изменений в сценарии между этими состояниями нет."
			if lang == "ru" else "No screenplay changes between these snapshots."
		)
		return "[i][color=%s]%s[/color][/i]" % [COLOR_MUTED_HEX, msg]
	var sections: Array[String] = []
	for beat_diff: Dictionary in beats:
		sections.append(format_beat_diff_bbcode(beat_diff, lang))
	return "\n\n".join(sections)


## Selectively restores one beat's script and notes from `source_snap` into `active_proj`.
static func apply_beat_restore(
	active_proj: Dictionary,
	source_snap: Dictionary,
	chapter_id: String,
	beat_uid: String
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	if chapter_id.is_empty() or beat_uid.is_empty():
		return out
	var skey: String = ProjectSchemaCls.make_script_key(chapter_id, beat_uid)
	var src_scripts: Dictionary = _get_beat_scripts(source_snap)
	var src_cell_info: Dictionary = _find_cell_by_uid(source_snap, chapter_id, beat_uid)
	var has_src_cell: bool = not src_cell_info.is_empty()
	var src_text: String = _get_script_raw(src_scripts, skey)
	if src_text.strip_edges().is_empty() and has_src_cell:
		var sc_dict: Dictionary = src_cell_info["cell"]
		src_text = str(sc_dict.get("notes", ""))

	var out_scripts: Dictionary = _ensure_beat_scripts(out)
	var dst_cell_info: Dictionary = _find_cell_by_uid(out, chapter_id, beat_uid)
	if not dst_cell_info.is_empty():
		var dst_cell: Dictionary = dst_cell_info["cell"]
		dst_cell["notes"] = src_text
		out_scripts[skey] = src_text
	elif has_src_cell:
		var ch_idx: int = ProjectSchemaCls.find_chapter_index(out, chapter_id)
		var chapters_var: Variant = out.get("chapters")
		if ch_idx >= 0 and chapters_var is Array:
			var chapters: Array = chapters_var
			var ch_var: Variant = chapters[ch_idx]
			if ch_var is Dictionary:
				var ch_cells: Dictionary = _ensure_chapter_cells(ch_var)
				var coord: String = str(src_cell_info.get("coord", ""))
				var restored_cell: Dictionary = (src_cell_info["cell"] as Dictionary).duplicate(true)
				restored_cell["notes"] = src_text
				if not coord.is_empty():
					ch_cells[coord] = restored_cell
					out_scripts[skey] = src_text
	else:
		out_scripts.erase(skey)
	return out


## Restores one chapter's beats and scripts from `source_snap` preserving Bible and RefBoard.
static func apply_chapter_restore(
	active_proj: Dictionary,
	source_snap: Dictionary,
	chapter_id: String
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	var src_idx: int = ProjectSchemaCls.find_chapter_index(source_snap, chapter_id)
	var src_chapters_var: Variant = source_snap.get("chapters")
	if src_idx < 0 or not (src_chapters_var is Array):
		return out
	var src_chapters: Array = src_chapters_var
	var src_ch_var: Variant = src_chapters[src_idx]
	if not (src_ch_var is Dictionary):
		return out
	var src_ch_copy: Dictionary = (src_ch_var as Dictionary).duplicate(true)

	var out_chapters_var: Variant = out.get("chapters")
	if not (out_chapters_var is Array):
		out["chapters"] = []
	var out_chapters: Array = out["chapters"]
	var dst_idx: int = ProjectSchemaCls.find_chapter_index(out, chapter_id)
	if dst_idx >= 0 and out_chapters[dst_idx] is Dictionary:
		var dst_ch: Dictionary = out_chapters[dst_idx]
		if dst_ch.has("ref_board"):
			src_ch_copy["ref_board"] = (dst_ch["ref_board"] as Dictionary).duplicate(true)
		out_chapters[dst_idx] = src_ch_copy
	else:
		out_chapters.append(src_ch_copy)

	var out_scripts: Dictionary = _ensure_beat_scripts(out)
	var prefix: String = chapter_id + "::"
	var to_remove: Array[String] = []
	for k_var: Variant in out_scripts.keys():
		var k_str: String = str(k_var)
		if k_str.begins_with(prefix):
			to_remove.append(k_str)
	for rm_k: String in to_remove:
		out_scripts.erase(rm_k)

	var src_scripts: Dictionary = _get_beat_scripts(source_snap)
	for k_var: Variant in src_scripts.keys():
		var k_str: String = str(k_var)
		if k_str.begins_with(prefix):
			out_scripts[k_str] = src_scripts[k_var]
	return out


## Selectively restores the screenplay section (`script` + synced beat `notes`) from `source_snap`.
static func apply_screenplay_restore(
	active_proj: Dictionary,
	source_snap: Dictionary
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	var src_scr_var: Variant = source_snap.get("script")
	var src_scr: Dictionary = (
		(src_scr_var as Dictionary).duplicate(true)
		if src_scr_var is Dictionary
		else ProjectSchemaCls.make_default_script(str(out.get("title", "")))
	)
	out["script"] = src_scr
	var src_scripts: Dictionary = _get_beat_scripts(out)
	var out_chapters_var: Variant = out.get("chapters")
	if not (out_chapters_var is Array):
		return out
	var out_chapters: Array = out_chapters_var
	for ch_var: Variant in out_chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var cells: Dictionary = _get_chapter_cells(ch)
		for coord_var: Variant in cells.keys():
			var c_var: Variant = cells.get(coord_var)
			if not (c_var is Dictionary):
				continue
			var cell: Dictionary = c_var
			var uid: String = str(cell.get("beat_uid", "")).strip_edges()
			if uid.is_empty():
				continue
			var skey: String = ProjectSchemaCls.make_script_key(ch_id, uid)
			var restored_text: String = _get_script_raw(src_scripts, skey)
			if restored_text.strip_edges().is_empty():
				var src_info: Dictionary = _find_cell_by_uid(source_snap, ch_id, uid)
				if not src_info.is_empty():
					var src_cell: Dictionary = src_info["cell"]
					restored_text = str(src_cell.get("notes", ""))
			cell["notes"] = restored_text
			src_scripts[skey] = restored_text
	return out


## Dispatches selective or full snapshot restore and returns `{project, label}` or `{}`.
static func build_restore_result(
	active_proj: Dictionary,
	source_snap: Dictionary,
	snapshot_index: int,
	mode: String,
	chapter_id: String = "",
	beat_uid: String = ""
) -> Dictionary:
	if source_snap.is_empty():
		return {}
	if mode == "full":
		return {
			"project": source_snap.duplicate(true),
			"label": "Restore full project (snapshot #%d)" % (snapshot_index + 1)
		}
	if active_proj.is_empty():
		return {}
	if mode == "beat":
		return {
			"project": apply_beat_restore(active_proj, source_snap, chapter_id, beat_uid),
			"label": "Restore beat %s (snapshot #%d)" % [beat_uid, snapshot_index + 1]
		}
	if mode == "chapter":
		return {
			"project": apply_chapter_restore(active_proj, source_snap, chapter_id),
			"label": "Restore chapter %s (snapshot #%d)" % [chapter_id, snapshot_index + 1]
		}
	return {
		"project": apply_screenplay_restore(active_proj, source_snap),
		"label": "Restore screenplay (snapshot #%d)" % (snapshot_index + 1)
	}


## Splits normalized text into an array of lines (empty string yields empty array).
static func _split_lines(text: String) -> Array[String]:
	if text.is_empty():
		return []
	var raw: PackedStringArray = text.replace("\r\n", "\n").split("\n")
	var out: Array[String] = []
	for line: String in raw:
		out.append(line)
	return out


## Exact deterministic LCS diff for trimmed middle line slices.
static func _diff_lines_lcs(
	old_lines: Array[String],
	new_lines: Array[String],
	old_offset: int,
	new_offset: int
) -> Array[Dictionary]:
	var n: int = old_lines.size()
	var m: int = new_lines.size()
	var stride: int = m + 1
	var dp: PackedInt32Array = PackedInt32Array()
	dp.resize((n + 1) * stride)
	for i: int in range(n - 1, -1, -1):
		for j: int in range(m - 1, -1, -1):
			if old_lines[i] == new_lines[j]:
				dp[i * stride + j] = dp[(i + 1) * stride + (j + 1)] + 1
			else:
				dp[i * stride + j] = maxi(dp[(i + 1) * stride + j], dp[i * stride + (j + 1)])

	var ops: Array[Dictionary] = []
	var i: int = 0
	var j: int = 0
	while i < n and j < m:
		if old_lines[i] == new_lines[j]:
			ops.append({
				"type": "equal", "text": old_lines[i],
				"old_line": old_offset + i + 1, "new_line": new_offset + j + 1
			})
			i += 1
			j += 1
		elif dp[(i + 1) * stride + j] >= dp[i * stride + (j + 1)]:
			ops.append({
				"type": "del", "text": old_lines[i],
				"old_line": old_offset + i + 1, "new_line": -1
			})
			i += 1
		else:
			ops.append({
				"type": "add", "text": new_lines[j],
				"old_line": -1, "new_line": new_offset + j + 1
			})
			j += 1
	while i < n:
		ops.append({
			"type": "del", "text": old_lines[i],
			"old_line": old_offset + i + 1, "new_line": -1
		})
		i += 1
	while j < m:
		ops.append({
			"type": "add", "text": new_lines[j],
			"old_line": -1, "new_line": new_offset + j + 1
		})
		j += 1
	return ops


## Fallback deterministic linear diff for very large line slices exceeding MAX_LCS_CELLS.
static func _diff_lines_linear(
	old_lines: Array[String],
	new_lines: Array[String],
	old_offset: int,
	new_offset: int
) -> Array[Dictionary]:
	var ops: Array[Dictionary] = []
	for i: int in range(old_lines.size()):
		ops.append({
			"type": "del", "text": old_lines[i],
			"old_line": old_offset + i + 1, "new_line": -1
		})
	for j: int in range(new_lines.size()):
		ops.append({
			"type": "add", "text": new_lines[j],
			"old_line": -1, "new_line": new_offset + j + 1
		})
	return ops


## Computes boolean visibility flags around changed lines with `context_lines` padding.
static func _compute_visible_lines(
	line_ops: Array[Dictionary],
	context_lines: int
) -> Array[bool]:
	var count: int = line_ops.size()
	var flags: Array[bool] = []
	flags.resize(count)
	if context_lines < 0:
		for i: int in range(count):
			flags[i] = true
		return flags
	var has_change: bool = false
	for i: int in range(count):
		if str(line_ops[i].get("type", "equal")) != "equal":
			has_change = true
			var lo: int = maxi(0, i - context_lines)
			var hi: int = mini(count - 1, i + context_lines)
			for k: int in range(lo, hi + 1):
				flags[k] = true
	if not has_change:
		for i: int in range(mini(count, maxi(1, context_lines * 2))):
			flags[i] = true
	return flags


## Builds an ordered key -> beat entry map for a project snapshot.
static func _collect_beat_map(project: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if project.is_empty():
		return out
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, "")
	var order_idx: int = 0
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var uid: String = str(beat.get("beat_uid", "")).strip_edges()
		var coord: String = str(beat.get("coord", ""))
		var key_id: String = uid if not uid.is_empty() else coord
		var key: String = ProjectSchemaCls.make_script_key(ch_id, key_id)
		var body: String = _get_script_raw(beat_scripts, key)
		if body.strip_edges().is_empty():
			body = str(beat.get("notes", ""))
		var entry: Dictionary = beat.duplicate(true)
		entry["key"] = key
		entry["text"] = body
		entry["order"] = order_idx
		out[key] = entry
		order_idx += 1
	return out


## Merges beat keys from target and base maps in deterministic reading order.
static func _merge_ordered_keys(base_map: Dictionary, target_map: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	var seen: Dictionary = {}
	for k_var: Variant in target_map.keys():
		var k: String = str(k_var)
		seen[k] = true
		keys.append(k)
	for k_var: Variant in base_map.keys():
		var k: String = str(k_var)
		if not seen.has(k):
			seen[k] = true
			keys.append(k)
	keys.sort_custom(func(a: String, b: String) -> bool:
		var ea: Dictionary = target_map[a] if target_map.has(a) else base_map[a]
		var eb: Dictionary = target_map[b] if target_map.has(b) else base_map[b]
		var ca: int = int(ea.get("chapter_num", 1))
		var cb: int = int(eb.get("chapter_num", 1))
		if ca != cb:
			return ca < cb
		var oa: int = int(ea.get("order", 0))
		var ob: int = int(eb.get("order", 0))
		if oa != ob:
			return oa < ob
		return a < b
	)
	return keys


## Finds a cell and its coord in `project` by `chapter_id` and `beat_uid`.
static func _find_cell_by_uid(
	project: Dictionary,
	chapter_id: String,
	beat_uid: String
) -> Dictionary:
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(project, chapter_id)
	var chapters_var: Variant = project.get("chapters")
	if ch_idx < 0 or not (chapters_var is Array):
		return {}
	var chapters: Array = chapters_var
	var ch_var: Variant = chapters[ch_idx]
	if not (ch_var is Dictionary):
		return {}
	var cells: Dictionary = _get_chapter_cells(ch_var)
	for coord_var: Variant in cells.keys():
		var c_var: Variant = cells.get(coord_var)
		if c_var is Dictionary:
			var cell: Dictionary = c_var
			if str(cell.get("beat_uid", "")).strip_edges() == beat_uid:
				return {"coord": str(coord_var), "cell": cell}
	return {}


## Returns `project["script"]["beat_scripts"]` (or empty dict).
static func _get_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}


## Ensures `project["script"]["beat_scripts"]` exists and returns it.
static func _ensure_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = ProjectSchemaCls.make_default_script(str(project.get("title", "")))
	var scr: Dictionary = project["script"]
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		scr["beat_scripts"] = {}
	return scr["beat_scripts"]


## Returns `chapter["matrix"]["cells"]` (or empty dict).
static func _get_chapter_cells(chapter: Dictionary) -> Dictionary:
	var mat_var: Variant = chapter.get("matrix")
	if mat_var is Dictionary:
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if cells_var is Dictionary:
			return cells_var
	return {}


## Ensures `chapter["matrix"]["cells"]` exists and returns it.
static func _ensure_chapter_cells(chapter: Dictionary) -> Dictionary:
	var mat_var: Variant = chapter.get("matrix")
	if not (mat_var is Dictionary):
		chapter["matrix"] = {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}
	var mat: Dictionary = chapter["matrix"]
	var cells_var: Variant = mat.get("cells")
	if not (cells_var is Dictionary):
		mat["cells"] = {}
	return mat["cells"]


## Extracts raw script string for `key` from `beat_scripts` (handles String or Dict).
static func _get_script_raw(beat_scripts: Dictionary, key: String) -> String:
	var val: Variant = beat_scripts.get(key)
	if val is Dictionary:
		var d: Dictionary = val
		return str(d.get("fountain", d.get("text", "")))
	return str(val) if val != null else ""


## Converts an untyped Variant array into `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			out.append(int(item))
	return out


## Converts an untyped Variant array into `Array[Dictionary]`.
static func _to_dict_array(value: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			if item is Dictionary:
				out.append(item)
	return out
