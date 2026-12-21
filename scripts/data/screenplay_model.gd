# gdlint: ignore = max-public-methods
## Screenplay data helpers, SEQ code allocation, Fountain BBCode parser, and exporters.
class_name ScreenplayModel
extends RefCounted

## Uppercase letters used when disambiguating adjacent sequence codes with gap < 2.
const SEQ_SUFFIXES: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

## Standard Fountain 1.1 scene heading prefixes (case-insensitive).
const SCENE_PREFIXES: Array[String] = [
	"INT.", "INT ", "EXT.", "EXT ", "EST.", "EST ",
	"INT./EXT.", "INT./EXT ", "INT/EXT.", "INT/EXT ", "I/E.", "I/E "
]

## Standard Fountain 1.1 title page key output order before custom keys.
const TITLE_PAGE_ORDER: Array[String] = [
	"title", "credit", "author", "authors", "source",
	"draft_date", "contact", "copyright", "notes"
]

## Inline emphasis delimiters checked longest-first.
const INLINE_MARKERS: Array[String] = ["***", "**", "*", "_"]


## Returns true if a matrix cell dict contains a title, any beat IDs, or non-empty notes.
static func is_cell_filled(cell: Dictionary) -> bool:
	if not str(cell.get("custom_title", "")).strip_edges().is_empty():
		return true
	if not str(cell.get("notes", "")).strip_edges().is_empty():
		return true
	return not extract_beat_ids(cell).is_empty()


## Extracts positive integer beat IDs from a matrix cell dict.
static func extract_beat_ids(cell: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	var bids_var: Variant = cell.get("beat_ids")
	if bids_var is Array:
		var bids_arr: Array = bids_var
		for b_var: Variant in bids_arr:
			var bid: int = int(b_var)
			if bid > 0:
				ids.append(bid)
	return ids


## Parses a matrix coordinate key (`a<act>_r<row>_c<col>`) into `Vector3i(act, row, col)`.
static func parse_coord(coord: String) -> Vector3i:
	var parts: PackedStringArray = coord.split("_")
	if parts.size() != 3:
		return Vector3i(-1, -1, -1)
	if not parts[0].begins_with("a") or not parts[1].begins_with("r") or not parts[2].begins_with("c"):
		return Vector3i(-1, -1, -1)
	var a_str: String = parts[0].substr(1)
	var r_str: String = parts[1].substr(1)
	var c_str: String = parts[2].substr(1)
	if not a_str.is_valid_int() or not r_str.is_valid_int() or not c_str.is_valid_int():
		return Vector3i(-1, -1, -1)
	return Vector3i(a_str.to_int(), r_str.to_int(), c_str.to_int())


## Returns filled cell coord keys in `chapter` sorted by reading order (`act -> row -> col`).
static func get_sorted_filled_coords(chapter: Dictionary) -> Array[String]:
	var coords: Array[String] = []
	var cells: Dictionary = _get_chapter_cells(chapter)
	for key_var: Variant in cells.keys():
		var coord: String = str(key_var)
		var cell_var: Variant = cells.get(key_var)
		if cell_var is Dictionary and is_cell_filled(cell_var):
			coords.append(coord)
	coords.sort_custom(_compare_coords)
	return coords


## Parses the base integer from a sequence code (strips non-digit prefix/suffix; `-1` if invalid).
static func parse_seq_num(code: String) -> int:
	var digits: String = ""
	var started: bool = false
	for i: int in range(code.length()):
		var ch: String = code.substr(i, 1)
		if ch >= "0" and ch <= "9":
			digits += ch
			started = true
		elif started:
			break
	if digits.is_empty():
		return -1
	return digits.to_int()


## Formats an integer sequence number as a zero-padded 4-digit string (e.g. `0100`).
static func format_seq_code(num: int) -> String:
	return "%04d" % maxi(0, num)


## Ensures every filled cell in `chapter` has a unique `beat_uid` and non-empty `seq_code`.
static func ensure_chapter_seq_codes(chapter: Dictionary, project: Dictionary) -> void:
	var cells: Dictionary = _get_chapter_cells(chapter)
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	var used_codes: Dictionary = {}
	for coord: String in sorted_coords:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var c_dict: Dictionary = c_var
			var existing_code: String = str(c_dict.get("seq_code", "")).strip_edges()
			if not existing_code.is_empty():
				used_codes[existing_code] = true
	var uid_seq: int = maxi(1, int(project.get("beat_uid_seq", 1)))
	for idx: int in range(sorted_coords.size()):
		var coord: String = sorted_coords[idx]
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		if str(cell.get("beat_uid", "")).strip_edges().is_empty():
			cell["beat_uid"] = "b_%d" % uid_seq
			uid_seq += 1
		if str(cell.get("seq_code", "")).strip_edges().is_empty():
			var candidate_num: int = ch_num * 100 + idx * 10
			var candidate: String = format_seq_code(candidate_num)
			while used_codes.has(candidate):
				candidate_num += 10
				candidate = format_seq_code(candidate_num)
			cell["seq_code"] = candidate
			used_codes[candidate] = true
	project["beat_uid_seq"] = uid_seq


## Allocates a reading-order sequence code for `target_coord` without altering existing cells.
static func allocate_seq_code_for_coord(chapter: Dictionary, target_coord: String) -> String:
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	var neighbors: Dictionary = _find_coord_neighbors(cells, sorted_coords, target_coord)
	var prev_num: int = int(neighbors.get("prev_num", -1))
	var next_num: int = int(neighbors.get("next_num", -1))
	var max_num: int = int(neighbors.get("max_num", -1))
	var used_var: Variant = neighbors.get("used")
	var used_codes: Dictionary = used_var if used_var is Dictionary else {}
	if prev_num < 0 and next_num < 0:
		return format_seq_code(ch_num * 100)
	if next_num < 0:
		return format_seq_code(maxi(max_num, ch_num * 100 - 10) + 10)
	if prev_num < 0:
		var before_num: int = next_num - 5 if next_num >= 10 else maxi(1, next_num / 2)
		return format_seq_code(before_num)
	if next_num - prev_num >= 2:
		return format_seq_code((prev_num + next_num) / 2)
	return _allocate_suffixed_code(prev_num, used_codes)


## Reassigns all filled cells in `chapter` to clean `chapter_num * 100 + idx * 10` codes.
static func renumber_chapter_seqs(chapter: Dictionary) -> void:
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	for idx: int in range(sorted_coords.size()):
		var cell_var: Variant = cells.get(sorted_coords[idx])
		if cell_var is Dictionary:
			var cell: Dictionary = cell_var
			cell["seq_code"] = format_seq_code(ch_num * 100 + idx * 10)


## Formats a beat heading line combining optional `SEQ.` code with custom or KGB beat title.
static func format_beat_heading(
	seq_code: String,
	custom_title: String,
	beat_ids: Array[int],
	lang: String = "en"
) -> String:
	var use_lang: String = "ru" if lang == "ru" else "en"
	var label: String = custom_title.strip_edges()
	if label.is_empty() and not beat_ids.is_empty():
		var parts: Array[String] = []
		for bid: int in beat_ids:
			parts.append("#%d %s" % [bid, _lookup_beat_title(bid, use_lang)])
		label = " + ".join(parts)
	elif label.is_empty():
		label = "Свой бит" if use_lang == "ru" else "Custom Beat"
	var clean_seq: String = seq_code.strip_edges()
	if clean_seq.is_empty():
		return label
	return "SEQ. %s — %s" % [clean_seq, label]


## Collects ordered beat entries across all chapters (or a single `chapter_filter_id`).
static func collect_project_beats(
	project: Dictionary,
	chapter_filter_id: String = ""
) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return result
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		if not chapter_filter_id.is_empty() and ch_id != chapter_filter_id:
			continue
		var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
		var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
		var cells: Dictionary = _get_chapter_cells(ch)
		for coord: String in get_sorted_filled_coords(ch):
			var cell_var: Variant = cells.get(coord)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			var pos: Vector3i = parse_coord(coord)
			result.append({
				"chapter_id": ch_id,
				"chapter_num": ch_num,
				"chapter_title": ch_title,
				"act": pos.x,
				"row": pos.y,
				"col": pos.z,
				"coord": coord,
				"beat_uid": str(cell.get("beat_uid", "")),
				"seq_code": str(cell.get("seq_code", "")),
				"custom_title": str(cell.get("custom_title", "")),
				"beat_ids": extract_beat_ids(cell),
				"notes": str(cell.get("notes", "")),
				"locked": bool(cell.get("locked", false))
			})
	return result


## Converts Fountain screenplay text into BBCode with syntax styling and safe `[` escaping.
static func parse_fountain_to_bbcode(fountain_text: String) -> String:
	var blocks: Array[Dictionary] = _parse_fountain_blocks(fountain_text)
	var out: Array[String] = []
	for block: Dictionary in blocks:
		_append_bbcode_block(out, block)
	return "\n".join(out)


## Exports a project's screenplay as Fountain plain text (optionally filtered to one chapter).
static func export_project_fountain(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var lines: Array[String] = _build_fountain_title_page(project)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			lines.append("")
			lines.append("# %s" % str(beat.get("chapter_title", "Chapter")))
			lines.append("")
			last_ch_id = ch_id
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(
			str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, lang
		)
		lines.append(heading)
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		if not script_body.is_empty():
			lines.append("")
			lines.append(script_body)
		lines.append("")
	return "\n".join(lines).strip_edges() + "\n"


## Exports a project's screenplay as structured Markdown (optionally filtered to one chapter).
static func export_project_markdown(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var use_lang: String = "ru" if lang == "ru" else "en"
	var tp: Dictionary = _get_title_page(project)
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	var lines: Array[String] = ["# %s" % title]
	var author: String = str(tp.get("author", "")).strip_edges()
	var draft_date: String = str(tp.get("draft_date", "")).strip_edges()
	if not author.is_empty():
		lines.append("_%s %s_" % [str(tp.get("credit", "Written by")), author])
	if not draft_date.is_empty():
		lines.append("_%s_" % draft_date)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			lines.append("")
			lines.append("## %s" % str(beat.get("chapter_title", "Chapter")))
			last_ch_id = ch_id
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(
			str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, use_lang
		)
		lines.append("")
		lines.append("### %s" % heading)
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		var notes: String = str(beat.get("notes", "")).strip_edges()
		if not script_body.is_empty():
			lines.append("")
			lines.append("```fountain")
			lines.append(script_body)
			lines.append("```")
		if not notes.is_empty():
			lines.append("")
			lines.append("> %s" % notes.replace("\n", "\n> "))
	return "\n".join(lines).strip_edges() + "\n"


## Exports a project's screenplay as US Letter Courier New printable HTML (Print-to-PDF ready).
static func export_project_printable_html(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var tp: Dictionary = _get_title_page(project)
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	var parts: Array[String] = [
		"<!DOCTYPE html><html><head><meta charset=\"utf-8\">",
		"<title>%s</title><style>" % _escape_html(title),
		"@page { size: letter; margin: 1in 1in 1in 1.5in; }",
		"body { font-family: 'Courier New', Courier, monospace; font-size: 12pt;",
		" line-height: 1.2; color: #111; max-width: 6in; margin: 0 auto; }",
		".title-page { text-align: center; padding: 3in 0; page-break-after: always; }",
		".title-meta { margin-top: 0.6em; }",
		".chapter { font-weight: bold; font-size: 14pt; margin: 1.5em 0 0.8em; }",
		".section { font-weight: bold; margin-top: 1.2em; }",
		".seq-heading { font-weight: bold; color: #b45309; margin-top: 1.2em; }",
		".scene-heading { font-weight: bold; text-transform: uppercase; margin-top: 1em; }",
		".scene-number { margin-right: 0.8em; color: #555; }",
		".scene-number-right { float: right; color: #555; }",
		".character { margin-left: 2in; margin-top: 0.8em; }",
		".parenthetical { margin-left: 1.5in; font-style: italic; }",
		".dialogue { margin-left: 1in; margin-right: 1in; }",
		".dual-dialogue { display: flex; gap: 0.4in; margin-top: 0.8em; }",
		".dual-col { flex: 1; min-width: 0; }",
		".dual-col .character { margin-left: 0.5in; }",
		".dual-col .parenthetical { margin-left: 0.25in; }",
		".dual-col .dialogue { margin-left: 0; margin-right: 0; }",
		".centered { text-align: center; }",
		".lyric { font-style: italic; }",
		".transition { text-align: right; font-weight: bold; margin-top: 0.8em; }",
		".note { font-style: italic; color: #555; }",
		".inline-note { font-style: italic; color: #555; }",
		".page-break { border: 0; border-top: 1px dashed #999; page-break-after: always; }",
		"</style></head><body>"
	]
	parts.append(_build_html_title_page(tp, title))
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			parts.append("<h2 class=\"chapter\">%s</h2>" % _escape_html(
				str(beat.get("chapter_title", "Chapter"))
			))
			last_ch_id = ch_id
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(
			str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, lang
		)
		parts.append("<p class=\"seq-heading\">%s</p>" % _escape_html(heading))
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		if not script_body.is_empty():
			parts.append(_fountain_to_html_blocks(script_body))
	parts.append("</body></html>")
	return "\n".join(parts)


## Returns the cells dictionary from a chapter dict (or empty dict).
static func _get_chapter_cells(chapter: Dictionary) -> Dictionary:
	var mat_var: Variant = chapter.get("matrix")
	if mat_var is Dictionary:
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if cells_var is Dictionary:
			return cells_var
	return {}


## Sorts two coordinate keys by `act`, then `row`, then `col`.
static func _compare_coords(a: String, b: String) -> bool:
	var pa: Vector3i = parse_coord(a)
	var pb: Vector3i = parse_coord(b)
	if pa.x != pb.x:
		return pa.x < pb.x
	if pa.y != pb.y:
		return pa.y < pb.y
	return pa.z < pb.z


## Finds reading-order neighbor sequence numbers and used codes around `target_coord`.
static func _find_coord_neighbors(
	cells: Dictionary,
	sorted_coords: Array[String],
	target_coord: String
) -> Dictionary:
	var target_pos: Vector3i = parse_coord(target_coord)
	var prev_num: int = -1
	var next_num: int = -1
	var max_num: int = -1
	var used: Dictionary = {}
	for coord: String in sorted_coords:
		if coord == target_coord:
			continue
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		var code: String = str(c_dict.get("seq_code", "")).strip_edges()
		if code.is_empty():
			continue
		used[code] = true
		var num: int = parse_seq_num(code)
		if num < 0:
			continue
		max_num = maxi(max_num, num)
		if _pos_is_before(parse_coord(coord), target_pos):
			prev_num = num
		elif next_num < 0:
			next_num = num
	return {"prev_num": prev_num, "next_num": next_num, "max_num": max_num, "used": used}


## Returns true if coordinate `a` precedes coordinate `b` in `act -> row -> col` order.
static func _pos_is_before(a: Vector3i, b: Vector3i) -> bool:
	if a.x != b.x:
		return a.x < b.x
	if a.y != b.y:
		return a.y < b.y
	return a.z < b.z


## Returns a unique suffixed sequence code (`0100A`..`0100Z`) not already in `used_codes`.
static func _allocate_suffixed_code(base_num: int, used_codes: Dictionary) -> String:
	var base: String = format_seq_code(base_num)
	for i: int in range(SEQ_SUFFIXES.length()):
		var candidate: String = base + SEQ_SUFFIXES.substr(i, 1)
		if not used_codes.has(candidate):
			return candidate
	var extra: int = 1
	while used_codes.has("%sX%d" % [base, extra]):
		extra += 1
	return "%sX%d" % [base, extra]


## Safely looks up a beat title from the `DataStore` autoload without circular preloads.
static func _lookup_beat_title(beat_id: int, lang: String) -> String:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop
		var ds: Node = tree.root.get_node_or_null(^"DataStore")
		if ds != null and ds.has_method(&"get_beat_title"):
			return str(ds.call(&"get_beat_title", beat_id, lang))
	return "Beat #%d" % beat_id


## Strips closed multiline `/* ... */` boneyard blocks; preserves unclosed `/*` literally.
static func _strip_boneyard(text: String) -> String:
	var out: String = ""
	var idx: int = 0
	var length: int = text.length()
	while idx < length:
		var open_pos: int = text.find("/*", idx)
		if open_pos < 0:
			out += text.substr(idx)
			break
		var close_pos: int = text.find("*/", open_pos + 2)
		if close_pos < 0:
			out += text.substr(idx)
			break
		out += text.substr(idx, open_pos - idx)
		idx = close_pos + 2
	return out

## Parses Fountain 1.1 text into typed block dictionaries for BBCode and HTML renderers.
static func _parse_fountain_blocks(fountain_text: String) -> Array[Dictionary]:
	var cleaned: String = _strip_boneyard(fountain_text.replace("\r\n", "\n"))
	var lines: PackedStringArray = cleaned.split("\n")
	var blocks: Array[Dictionary] = []
	var prev_blank: bool = true
	var active_dlg: Dictionary = {}
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			_flush_dialogue_block(blocks, active_dlg)
			active_dlg = {}
			prev_blank = true
			blocks.append({"type": "blank"})
			continue
		if not active_dlg.is_empty():
			if _is_seq_or_heading_or_transition(trimmed) or _is_page_break(trimmed):
				_flush_dialogue_block(blocks, active_dlg)
				active_dlg = {}
			else:
				_append_dialogue_line(active_dlg, trimmed)
				prev_blank = false
				continue
		if _is_character_cue(trimmed, prev_blank):
			active_dlg = _make_dialogue_block(trimmed)
		else:
			blocks.append(_classify_non_dialogue_line(raw_line, trimmed))
		prev_blank = false
	_flush_dialogue_block(blocks, active_dlg)
	return blocks

## Classifies a non-blank, non-dialogue Fountain 1.1 line into a typed block dictionary.
static func _classify_non_dialogue_line(raw_line: String, trimmed: String) -> Dictionary:
	if _is_page_break(trimmed):
		return {"type": "page_break"}
	if trimmed.to_upper().begins_with("SEQ."):
		return {"type": "seq_heading", "text": trimmed}
	if trimmed.begins_with("#"):
		return {"type": "section", "text": trimmed}
	if trimmed.begins_with("="):
		return {"type": "synopsis", "text": trimmed}
	if trimmed.begins_with("!"):
		return {"type": "action", "text": raw_line.substr(raw_line.find("!") + 1)}
	return _classify_other_block(raw_line, trimmed)

## Classifies lyrics, scene headings, centered text, transitions, or action lines.
static func _classify_other_block(raw_line: String, trimmed: String) -> Dictionary:
	if trimmed.begins_with("~"):
		return {"type": "lyric", "text": trimmed.substr(1).strip_edges()}
	if _is_scene_heading(trimmed):
		return _make_scene_heading_block(trimmed)
	if trimmed.begins_with(">") and trimmed.ends_with("<") and trimmed.length() >= 2:
		return {"type": "centered", "text": trimmed.substr(1, trimmed.length() - 2).strip_edges()}
	if _is_transition(trimmed):
		var t_txt: String = trimmed.substr(1).strip_edges() if trimmed.begins_with(">") else trimmed
		return {"type": "transition", "text": t_txt}
	return {"type": "action", "text": raw_line}

## Creates a dialogue block dictionary from a character cue, tracking `@` and trailing `^`.
static func _make_dialogue_block(trimmed: String) -> Dictionary:
	var cue: String = trimmed.substr(1).strip_edges() if trimmed.begins_with("@") else trimmed
	var is_dual: bool = cue.ends_with("^")
	if is_dual:
		cue = cue.trim_suffix("^").strip_edges()
	var dlg_lines: Array[Dictionary] = []
	return {"type": "dialogue_block", "character": cue, "dual": is_dual, "lines": dlg_lines}

## Appends a parenthetical or spoken line to an active dialogue block.
static func _append_dialogue_line(dlg: Dictionary, trimmed: String) -> void:
	var lines_var: Variant = dlg.get("lines")
	if not (lines_var is Array):
		return
	var dlg_lines: Array = lines_var
	var ltype: String = (
		"parenthetical" if (trimmed.begins_with("(") and trimmed.ends_with(")")) else "dialogue"
	)
	dlg_lines.append({"type": ltype, "text": trimmed})

## Flushes an active dialogue block, pairing `^` dual dialogue with the preceding dialogue block.
static func _flush_dialogue_block(blocks: Array[Dictionary], dlg: Dictionary) -> void:
	if dlg.is_empty():
		return
	if bool(dlg.get("dual", false)):
		var prev_idx: int = blocks.size() - 1
		while prev_idx >= 0 and str(blocks[prev_idx].get("type", "")) == "blank":
			prev_idx -= 1
		if prev_idx >= 0:
			var prev_blk: Dictionary = blocks[prev_idx]
			if str(prev_blk.get("type", "")) == "dialogue_block" \
					and not bool(prev_blk.get("dual", false)):
				blocks.resize(prev_idx)
				blocks.append({"type": "dual_dialogue", "left": prev_blk, "right": dlg})
				return
	blocks.append(dlg)

## Builds a scene heading block, stripping forced `.` and extracting optional `#num#` scene numbers.
static func _make_scene_heading_block(trimmed: String) -> Dictionary:
	var text: String = (
		trimmed.substr(1).strip_edges()
		if (trimmed.begins_with(".") and not trimmed.begins_with("..")) else trimmed
	)
	var scene_num: String = ""
	if text.ends_with("#") and text.length() > 2:
		var open_hash: int = text.rfind("#", text.length() - 2)
		if open_hash > 0:
			var prev_ch: String = text.substr(open_hash - 1, 1)
			var candidate: String = text.substr(open_hash + 1, text.length() - open_hash - 2)
			if (prev_ch == " " or prev_ch == "\t") and _is_valid_scene_number(candidate):
				scene_num = candidate
				text = text.substr(0, open_hash).strip_edges()
	return {"type": "scene_heading", "text": text, "scene_number": scene_num}

## Returns true if `num` is a valid Fountain 1.1 scene number (`[A-Za-z0-9.-]+`).
static func _is_valid_scene_number(num: String) -> bool:
	if num.is_empty():
		return false
	for i: int in range(num.length()):
		var ch: String = num.substr(i, 1)
		if not ((ch >= "0" and ch <= "9") or (ch >= "A" and ch <= "Z")
				or (ch >= "a" and ch <= "z") or ch == "-" or ch == "."):
			return false
	return true

## Returns true if `trimmed` is a Fountain 1.1 page break (`===` or more `=`).
static func _is_page_break(trimmed: String) -> bool:
	if trimmed.length() < 3:
		return false
	for i: int in range(trimmed.length()):
		if trimmed.substr(i, 1) != "=":
			return false
	return true

## Returns true if `trimmed` looks like a Fountain 1.1 scene heading.
static func _is_scene_heading(trimmed: String) -> bool:
	var up: String = trimmed.to_upper()
	for prefix: String in SCENE_PREFIXES:
		if up.begins_with(prefix):
			return true
	return trimmed.begins_with(".") and not trimmed.begins_with("..") and trimmed.length() > 1

## Returns true if `trimmed` looks like a Fountain transition line.
static func _is_transition(trimmed: String) -> bool:
	if trimmed.begins_with(">") and not trimmed.ends_with("<"):
		return true
	return trimmed.ends_with("TO:") and trimmed == trimmed.to_upper()

## Returns true if `trimmed` is a `SEQ.`, scene heading, or transition line.
static func _is_seq_or_heading_or_transition(trimmed: String) -> bool:
	return (
		trimmed.to_upper().begins_with("SEQ.")
		or _is_scene_heading(trimmed)
		or _is_transition(trimmed)
	)

## Returns true if `trimmed` is a Fountain 1.1 character cue (`@` forced or uppercase + extensions).
static func _is_character_cue(trimmed: String, prev_blank: bool) -> bool:
	if not prev_blank or trimmed.is_empty() or _is_seq_or_heading_or_transition(trimmed):
		return false
	if _is_page_break(trimmed) or (trimmed.begins_with(">") and trimmed.ends_with("<")):
		return false
	var ch0: String = trimmed.substr(0, 1)
	if ch0 == "=" or ch0 == "#" or ch0 == "(" or ch0 == ">" or ch0 == "!" or ch0 == "~" \
			or trimmed.begins_with("[["):
		return false
	if ch0 == "@":
		return not trimmed.substr(1).strip_edges().trim_suffix("^").strip_edges().is_empty()
	var stripped: String = trimmed.trim_suffix("^").strip_edges()
	var base: String = stripped
	var paren_idx: int = stripped.find("(")
	if paren_idx > 0 and stripped.ends_with(")"):
		base = stripped.substr(0, paren_idx).strip_edges()
	return _is_all_upper_with_letter(base)

## Returns true if `text` contains at least one cased letter and no lowercase letters.
static func _is_all_upper_with_letter(text: String) -> bool:
	var has_letter: bool = false
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		if ch != ch.to_upper():
			return false
		if ch != ch.to_lower():
			has_letter = true
	return has_letter

## Escapes `[` to `[lb]` and formats inline Fountain 1.1 emphasis, `[[notes]]`, and escapes.
static func _escape_and_style_inline(text: String) -> String:
	return _format_inline(text, false)

## Escapes HTML and formats inline Fountain 1.1 emphasis, `[[notes]]`, and backslash escapes.
static func _format_inline_html(text: String) -> String:
	return _format_inline(text, true)

## Recursively formats Fountain 1.1 inline emphasis, `[[notes]]`, and escapes for BBCode or HTML.
static func _format_inline(text: String, as_html: bool) -> String:
	var out: String = ""
	var idx: int = 0
	var length: int = text.length()
	while idx < length:
		var ch: String = text.substr(idx, 1)
		if ch == "\\" and idx + 1 < length:
			var nxt: String = text.substr(idx + 1, 1)
			if nxt == "*" or nxt == "_" or nxt == "\\" or nxt == "[" or nxt == "]":
				out += _escape_html(nxt) if as_html else ("[lb]" if nxt == "[" else nxt)
				idx += 2
				continue
		if text.substr(idx, 2) == "[[":
			var close_note: int = text.find("]]", idx + 2)
			if close_note >= 0:
				var note_inner: String = text.substr(idx + 2, close_note - idx - 2)
				out += (
					"<span class=\"inline-note\">[[%s]]</span>" % _escape_html(note_inner)
					if as_html else "[i][color=#6EE7B7][lb][lb]%s]][/color][/i]"
					% note_inner.replace("[", "[lb]")
				)
				idx = close_note + 2
				continue
		var span: Vector2i = _match_emphasis_span(text, idx)
		if span.y >= 0:
			var marker: String = text.substr(idx, span.x)
			var inner_raw: String = text.substr(idx + span.x, span.y - idx - span.x)
			out += _wrap_inline_emphasis(marker, _format_inline(inner_raw, as_html), as_html)
			idx = span.y + span.x
			continue
		out += _escape_html(ch) if as_html else ("[lb]" if ch == "[" else ch)
		idx += 1
	return out

## Returns `Vector2i(marker_len, close_pos)` if an emphasis span starts at `idx`, else `(0, -1)`.
static func _match_emphasis_span(text: String, idx: int) -> Vector2i:
	var length: int = text.length()
	for marker: String in INLINE_MARKERS:
		var mlen: int = marker.length()
		if idx + mlen >= length or text.substr(idx, mlen) != marker:
			continue
		var after_open: String = text.substr(idx + mlen, 1)
		if after_open == " " or after_open == "\t":
			continue
		var close_pos: int = _find_closing_marker(text, idx + mlen, marker)
		if close_pos >= 0:
			return Vector2i(mlen, close_pos)
	return Vector2i(0, -1)

## Finds the next unescaped closing emphasis `marker` starting at `start_idx`, or `-1`.
static func _find_closing_marker(text: String, start_idx: int, marker: String) -> int:
	var mlen: int = marker.length()
	var limit: int = text.length() - mlen
	var i: int = start_idx
	while i <= limit:
		if text.substr(i, 1) == "\\" and i + 1 < text.length():
			i += 2
			continue
		if marker == "*" and text.substr(i, 2) == "**":
			i += 2
			continue
		if text.substr(i, mlen) == marker and i > start_idx:
			var prev_ch: String = text.substr(i - 1, 1)
			if prev_ch != " " and prev_ch != "\t":
				return i
		i += 1
	return -1

## Wraps formatted inner text in BBCode or HTML emphasis tags for `marker`.
static func _wrap_inline_emphasis(marker: String, inner: String, as_html: bool) -> String:
	if marker == "***":
		return "<strong><em>%s</em></strong>" % inner if as_html else "[b][i]%s[/i][/b]" % inner
	if marker == "**":
		return "<strong>%s</strong>" % inner if as_html else "[b]%s[/b]" % inner
	if marker == "*":
		return "<em>%s</em>" % inner if as_html else "[i]%s[/i]" % inner
	return "<u>%s</u>" % inner if as_html else "[u]%s[/u]" % inner

## Appends BBCode line(s) for a parsed Fountain block to `out`.
static func _append_bbcode_block(out: Array[String], block: Dictionary) -> void:
	var btype: String = str(block.get("type", "action"))
	if btype == "blank":
		out.append("")
		return
	if btype == "page_break":
		out.append("[center][color=#6B7280]───────────────[/color][/center]")
		return
	if btype == "dialogue_block":
		_append_bbcode_dialogue(out, block, "")
		return
	if btype == "dual_dialogue":
		var left_var: Variant = block.get("left")
		var right_var: Variant = block.get("right")
		if left_var is Dictionary:
			_append_bbcode_dialogue(out, left_var, "Dual — Left")
		if right_var is Dictionary:
			_append_bbcode_dialogue(out, right_var, "Dual — Right")
		return
	out.append(_render_simple_bbcode_block(btype, block))

## Renders a single-line parsed Fountain block to BBCode.
static func _render_simple_bbcode_block(btype: String, block: Dictionary) -> String:
	var styled: String = _escape_and_style_inline(str(block.get("text", "")))
	var res: String = styled
	match btype:
		"seq_heading":
			res = "[b][color=#F59E0B]%s[/color][/b]" % styled
		"synopsis":
			res = "[i][color=#6B7280]%s[/color][/i]" % styled
		"scene_heading":
			var snum: String = str(block.get("scene_number", ""))
			if not snum.is_empty():
				var sn: String = _escape_and_style_inline(snum)
				res = "[b][color=#60A5FA]%s  %s  %s[/color][/b]" % [sn, styled, sn]
			else:
				res = "[b][color=#60A5FA]%s[/color][/b]" % styled
		"centered":
			res = "[center]%s[/center]" % styled
		"transition":
			res = "[right][b]%s[/b][/right]" % styled
		"lyric":
			res = "[i]%s[/i]" % styled
	return res

## Appends BBCode lines for a dialogue block with an optional dual-dialogue label.
static func _append_bbcode_dialogue(out: Array[String], dlg: Dictionary, dual: String) -> void:
	var cue: String = _escape_and_style_inline(str(dlg.get("character", "")))
	out.append(
		"[center][b]%s[/b][/center]" % cue if dual.is_empty()
		else "[center][b]%s[/b] [i][color=#9CA3AF](%s)[/color][/i][/center]" % [cue, dual]
	)
	var lines_var: Variant = dlg.get("lines")
	if not (lines_var is Array):
		return
	for line_var: Variant in (lines_var as Array):
		if not (line_var is Dictionary):
			continue
		var line_d: Dictionary = line_var
		var styled: String = _escape_and_style_inline(str(line_d.get("text", "")))
		out.append(
			"[center][i][color=#9CA3AF]%s[/color][/i][/center]" % styled
			if str(line_d.get("type", "")) == "parenthetical" else "[indent]%s[/indent]" % styled
		)

## Returns title page keys in standard Fountain 1.1 order followed by sorted custom keys.
static func _ordered_title_page_keys(tp: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	for k: String in TITLE_PAGE_ORDER:
		if tp.has(k):
			keys.append(k)
	var extra: Array[String] = []
	for k_var: Variant in tp.keys():
		var k: String = str(k_var).strip_edges()
		if not k.is_empty() and not keys.has(k):
			extra.append(k)
	extra.sort()
	keys.append_array(extra)
	return keys

## Formats a title page dictionary key into a Fountain 1.1 display label.
static func _format_title_page_label(key: String) -> String:
	if key == "draft_date":
		return "Draft date"
	var clean: String = key.replace("_", " ").strip_edges()
	return key if clean.is_empty() else clean.substr(0, 1).to_upper() + clean.substr(1)

## Builds Fountain 1.1 title-page header lines from all non-empty project metadata keys.
static func _build_fountain_title_page(project: Dictionary) -> Array[String]:
	var tp: Dictionary = _get_title_page(project)
	var lines: Array[String] = []
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	_append_fountain_tp_entry(lines, "Title", title)
	for key: String in _ordered_title_page_keys(tp):
		if key == "title":
			continue
		var val: String = str(tp.get(key, "")).replace("\r\n", "\n").strip_edges()
		if not val.is_empty():
			_append_fountain_tp_entry(lines, _format_title_page_label(key), val)
	lines.append("")
	return lines

## Appends a single-line or indented multi-line Fountain 1.1 title page key/value entry.
static func _append_fountain_tp_entry(lines: Array[String], label: String, val: String) -> void:
	if val.contains("\n"):
		lines.append("%s:" % label)
		for sub: String in val.split("\n"):
			lines.append("   %s" % sub.strip_edges())
	else:
		lines.append("%s: %s" % [label, val])

## Builds HTML title-page block for printable screenplay export including all extra keys.
static func _build_html_title_page(tp: Dictionary, title: String) -> String:
	var html: String = "<div class=\"title-page\"><h1>%s</h1>" % _escape_html_multiline(title)
	var credit: String = str(tp.get("credit", "Written by")).replace("\r\n", "\n").strip_edges()
	var author: String = str(tp.get("author", "")).replace("\r\n", "\n").strip_edges()
	if not author.is_empty():
		html += "<p>%s</p><p>%s</p>" % [
			_escape_html_multiline(credit), _escape_html_multiline(author)
		]
	for key: String in _ordered_title_page_keys(tp):
		if key == "title" or key == "credit" or key == "author":
			continue
		var val: String = str(tp.get(key, "")).replace("\r\n", "\n").strip_edges()
		if not val.is_empty():
			html += "<p class=\"title-meta\">%s</p>" % _escape_html_multiline(val)
	return html + "</div>"

## Escapes HTML and converts newlines to `<br>` tags for multi-line title page values.
static func _escape_html_multiline(text: String) -> String:
	var escaped_lines: Array[String] = []
	for line: String in text.replace("\r\n", "\n").split("\n"):
		escaped_lines.append(_escape_html(line.strip_edges()))
	return "<br>".join(escaped_lines)

## Converts Fountain 1.1 body text into HTML blocks with screenplay CSS classes.
static func _fountain_to_html_blocks(fountain_text: String) -> String:
	var blocks: Array[Dictionary] = _parse_fountain_blocks(fountain_text)
	var html_blocks: Array[String] = []
	for block: Dictionary in blocks:
		var rendered: String = _render_html_block(block)
		if not rendered.is_empty():
			html_blocks.append(rendered)
	return "\n".join(html_blocks)

## Renders a single parsed Fountain block dictionary into an HTML element string.
static func _render_html_block(block: Dictionary) -> String:
	var btype: String = str(block.get("type", "action"))
	if btype == "blank":
		return ""
	if btype == "page_break":
		return "<hr class=\"page-break\">"
	if btype == "dialogue_block":
		return _render_html_dialogue(block)
	if btype == "dual_dialogue":
		var left_var: Variant = block.get("left")
		var right_var: Variant = block.get("right")
		var left_html: String = _render_html_dialogue(left_var) if left_var is Dictionary else ""
		var right_html: String = _render_html_dialogue(right_var) if right_var is Dictionary else ""
		return "<div class=\"dual-dialogue\"><div class=\"dual-col\">%s</div>" \
			% left_html + "<div class=\"dual-col\">%s</div></div>" % right_html
	return _render_simple_html_block(btype, block)

## Renders a single-line parsed Fountain block into an HTML paragraph.
static func _render_simple_html_block(btype: String, block: Dictionary) -> String:
	var text: String = str(block.get("text", "")).strip_edges()
	var inner: String = _format_inline_html(text)
	if btype == "scene_heading":
		var snum: String = str(block.get("scene_number", ""))
		if not snum.is_empty():
			var sn: String = _escape_html(snum)
			return "<p class=\"scene-heading\"><span class=\"scene-number\">%s</span>%s" \
				% [sn, inner] + "<span class=\"scene-number-right\">%s</span></p>" % sn
		return "<p class=\"scene-heading\">%s</p>" % inner
	var cls: String = "action"
	if btype == "seq_heading":
		cls = "seq-heading"
	elif btype == "section":
		cls = "section"
	elif btype == "synopsis" or text.begins_with("[["):
		cls = "note"
	elif btype == "centered" or btype == "lyric" or btype == "transition":
		cls = btype
	return "<p class=\"%s\">%s</p>" % [cls, inner]

## Renders a dialogue block (character cue + parentheticals + dialogue lines) into HTML.
static func _render_html_dialogue(dlg: Dictionary) -> String:
	var parts: Array[String] = [
		"<p class=\"character\">%s</p>" % _format_inline_html(str(dlg.get("character", "")))
	]
	var lines_var: Variant = dlg.get("lines")
	if lines_var is Array:
		for line_var: Variant in (lines_var as Array):
			if line_var is Dictionary:
				var ld: Dictionary = line_var
				parts.append("<p class=\"%s\">%s</p>" % [
					str(ld.get("type", "dialogue")), _format_inline_html(str(ld.get("text", "")))
				])
	return "\n".join(parts)

## Escapes HTML special characters for safe printable export.
static func _escape_html(text: String) -> String:
	return (
		text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
		.replace("\"", "&quot;")
	)

## Extracts the `script.title_page` dictionary from a project.
static func _get_title_page(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var tp_var: Variant = (scr_var as Dictionary).get("title_page")
		if tp_var is Dictionary:
			return tp_var
	return {}

## Extracts the `script.beat_scripts` dictionary from a project.
static func _get_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var bs_var: Variant = (scr_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}

## Returns screenplay text string for a `chapter_id::beat_uid` key (handles String or Dict entry).
static func _get_beat_script_text(beat_scripts: Dictionary, key: String) -> String:
	var entry_var: Variant = beat_scripts.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		return str(entry.get("fountain", entry.get("text", ""))).strip_edges()
	return str(entry_var).strip_edges() if entry_var != null else ""

## Converts an untyped Variant array into a typed `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		for item: Variant in (value as Array):
			out.append(int(item))
	return out
