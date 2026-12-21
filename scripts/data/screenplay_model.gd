# gdlint: ignore = max-public-methods
## Screenplay data helpers, SEQ code allocation, Fountain BBCode parser, and exporters.
class_name ScreenplayModel
extends RefCounted

## Uppercase letters used when disambiguating adjacent sequence codes with gap < 2.
const SEQ_SUFFIXES: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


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
	var lines: PackedStringArray = fountain_text.replace("\r\n", "\n").split("\n")
	var out: Array[String] = []
	var prev_blank: bool = true
	var in_dialogue: bool = false
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			in_dialogue = false
			prev_blank = true
			out.append("")
			continue
		var styled: String = _style_fountain_line(raw_line, trimmed, prev_blank, in_dialogue)
		out.append(styled)
		if _is_character_cue(trimmed, prev_blank):
			in_dialogue = true
		elif _is_seq_or_heading_or_transition(trimmed):
			in_dialogue = false
		prev_blank = false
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
		var notes: String = str(beat.get("notes", "")).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else notes
		if not unified_body.is_empty():
			lines.append("")
			lines.append(unified_body)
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
		var unified_body: String = script_body if not script_body.is_empty() else notes
		if not unified_body.is_empty():
			lines.append("")
			lines.append("```fountain")
			lines.append(unified_body)
			lines.append("```")
		if not notes.is_empty() and notes != unified_body and not unified_body.contains(notes):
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
		".chapter { font-weight: bold; font-size: 14pt; margin: 1.5em 0 0.8em; }",
		".seq-heading { font-weight: bold; color: #b45309; margin-top: 1.2em; }",
		".scene-heading { font-weight: bold; text-transform: uppercase; margin-top: 1em; }",
		".character { margin-left: 2in; text-transform: uppercase; margin-top: 0.8em; }",
		".parenthetical { margin-left: 1.5in; font-style: italic; }",
		".dialogue { margin-left: 1in; margin-right: 1in; }",
		".transition { text-align: right; font-weight: bold; margin-top: 0.8em; }",
		".note { font-style: italic; color: #555; }",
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
		var notes: String = str(beat.get("notes", "")).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else notes
		if not unified_body.is_empty():
			parts.append(_fountain_to_html_blocks(unified_body))
	parts.append("</body></html>")
	return "\n".join(parts)


## Parses Fountain screenplay body text into structured dialogue, action, and heading blocks.
static func parse_fountain_blocks(fountain_text: String) -> Array[Dictionary]:
	var lines: PackedStringArray = fountain_text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var blocks: Array[Dictionary] = []
	var prev_blank: bool = true
	var in_dialogue: bool = false
	var current_char: String = ""
	var current_paren: String = ""
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			in_dialogue = false
			current_char = ""
			current_paren = ""
			prev_blank = true
			continue
		if trimmed.to_upper().begins_with("SEQ."):
			in_dialogue = false
			current_char = ""
			current_paren = ""
			blocks.append(_make_block("seq_heading", "", "", "", trimmed))
		elif _is_scene_heading(trimmed):
			in_dialogue = false
			current_char = ""
			current_paren = ""
			blocks.append(_make_block("scene_heading", "", "", "", trimmed))
		elif _is_transition(trimmed):
			in_dialogue = false
			current_char = ""
			current_paren = ""
			blocks.append(_make_block("transition", "", "", "", trimmed))
		elif trimmed.begins_with("=") or (trimmed.begins_with("[[") and trimmed.ends_with("]]")):
			blocks.append(_make_block("note", "", "", "", trimmed))
		elif _is_character_cue(trimmed, prev_blank):
			in_dialogue = true
			current_char = trimmed.trim_prefix("@").trim_suffix("^").strip_edges()
			current_paren = ""
		elif in_dialogue and trimmed.begins_with("(") and trimmed.ends_with(")"):
			current_paren = trimmed if current_paren.is_empty() else current_paren + " " + trimmed
		elif in_dialogue:
			blocks.append(_make_block("dialogue", current_char, current_paren, trimmed, trimmed))
			current_paren = ""
		else:
			blocks.append(_make_block("action", "", "", "", trimmed))
		prev_blank = false
	return blocks


## Builds a structured dictionary containing bible, chapters, beats, and parsed dialogue blocks.
static func export_project_json_dict(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> Dictionary:
	var bible_var: Variant = project.get("bible")
	var bible: Dictionary = (
		(bible_var as Dictionary).duplicate(true) if bible_var is Dictionary else {}
	)
	var tp: Dictionary = _get_title_page(project).duplicate(true)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats_raw: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var chapters_out: Array[Dictionary] = _collect_export_chapters(project, chapter_filter_id)
	var beats_out: Array[Dictionary] = []
	for beat: Dictionary in beats_raw:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var beat_uid: String = str(beat.get("beat_uid", ""))
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(
			str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, lang
		)
		var skey: String = "%s::%s" % [ch_id, beat_uid]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		var notes: String = str(beat.get("notes", "")).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else notes
		var blocks: Array[Dictionary] = parse_fountain_blocks(unified_body)
		var dialogue: Array[Dictionary] = []
		for blk: Dictionary in blocks:
			if str(blk.get("type", "")) == "dialogue":
				dialogue.append({
					"character": str(blk.get("character", "")),
					"parenthetical": str(blk.get("parenthetical", "")),
					"line": str(blk.get("line", ""))
				})
		beats_out.append({
			"chapter_id": ch_id,
			"chapter_num": int(beat.get("chapter_num", 1)),
			"chapter_title": str(beat.get("chapter_title", "")),
			"act": int(beat.get("act", 0)) + 1,
			"row": int(beat.get("row", 0)) + 1,
			"col": int(beat.get("col", 0)) + 1,
			"coord": str(beat.get("coord", "")),
			"beat_uid": beat_uid,
			"seq_code": str(beat.get("seq_code", "")),
			"custom_title": str(beat.get("custom_title", "")),
			"heading": heading,
			"beat_ids": bids,
			"notes": notes,
			"script": unified_body,
			"blocks": blocks,
			"dialogue": dialogue
		})
	return {
		"export_format": "kgb_screenplay_json",
		"export_version": 1,
		"schema_version": int(project.get("schema_version", 2)),
		"project_id": str(project.get("id", "")),
		"title": str(project.get("title", "Untitled")),
		"premise": str(project.get("premise", "")),
		"title_page": tp,
		"bible": bible,
		"chapters": chapters_out,
		"beats": beats_out
	}


## Exports structured narrative and dialogue data as formatted JSON text.
static func export_project_json(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var payload: Dictionary = export_project_json_dict(project, chapter_filter_id, lang)
	return JSON.stringify(payload, "\t") + "\n"


## Exports ordered beats and parsed Fountain dialogue/action blocks as RFC 4180 CSV text.
static func export_project_csv(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var rows: Array[String] = [
		"seq_code,beat_uid,chapter,chapter_num,act,beat_ids,block_type,character,parenthetical,text"
	]
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var beat_uid: String = str(beat.get("beat_uid", ""))
		var seq_code: String = str(beat.get("seq_code", ""))
		var ch_title: String = str(beat.get("chapter_title", ""))
		var ch_num: String = str(int(beat.get("chapter_num", 1)))
		var act_num: String = str(int(beat.get("act", 0)) + 1)
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var bid_strs: PackedStringArray = PackedStringArray()
		for bid: int in bids:
			bid_strs.append(str(bid))
		var bid_cell: String = ";".join(bid_strs)
		var skey: String = "%s::%s" % [ch_id, beat_uid]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		var notes: String = str(beat.get("notes", "")).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else notes
		var blocks: Array[Dictionary] = parse_fountain_blocks(unified_body)
		if blocks.is_empty():
			var heading: String = format_beat_heading(
				seq_code, str(beat.get("custom_title", "")), bids, lang
			)
			rows.append(_format_csv_row([
				seq_code, beat_uid, ch_title, ch_num, act_num, bid_cell, "beat", "", "", heading
			]))
			continue
		for blk: Dictionary in blocks:
			rows.append(_format_csv_row([
				seq_code, beat_uid, ch_title, ch_num, act_num, bid_cell,
				str(blk.get("type", "action")), str(blk.get("character", "")),
				str(blk.get("parenthetical", "")), str(blk.get("text", ""))
			]))
	return "\r\n".join(rows) + "\r\n"


## Creates a single parsed Fountain block dictionary.
static func _make_block(
	block_type: String,
	character: String,
	parenthetical: String,
	line: String,
	text: String
) -> Dictionary:
	return {
		"type": block_type,
		"character": character,
		"parenthetical": parenthetical,
		"line": line,
		"text": text
	}


## Collects normalized chapter metadata summaries for structured JSON export.
static func _collect_export_chapters(
	project: Dictionary,
	chapter_filter_id: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return out
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		if not chapter_filter_id.is_empty() and ch_id != chapter_filter_id:
			continue
		out.append({
			"id": ch_id,
			"chapter_num": maxi(1, int(ch.get("chapter_num", 1))),
			"title": str(ch.get("title", "Chapter")),
			"mission": str(ch.get("mission", "")),
			"framework_id": str(ch.get("framework_id", "none")),
			"subtype": str(ch.get("subtype", "")),
			"beat_count": get_sorted_filled_coords(ch).size()
		})
	return out


## Formats an array of CSV fields into one RFC 4180 escaped row.
static func _format_csv_row(fields: Array[String]) -> String:
	var escaped: PackedStringArray = PackedStringArray()
	for f: String in fields:
		escaped.append(_csv_escape(f))
	return ",".join(escaped)


## Escapes a single CSV field according to RFC 4180.
static func _csv_escape(value: String) -> String:
	if value.contains(",") or value.contains("\"") or value.contains("\n") or value.contains("\r"):
		return "\"%s\"" % value.replace("\"", "\"\"")
	return value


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


## Returns true if `trimmed` looks like a Fountain scene heading.
static func _is_scene_heading(trimmed: String) -> bool:
	var up: String = trimmed.to_upper()
	if up.begins_with("INT.") or up.begins_with("EXT.") or up.begins_with("INT./EXT."):
		return true
	if up.begins_with("INT/EXT") or up.begins_with("I/E.") or up.begins_with("I/E "):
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


## Returns true if `trimmed` is a Fountain character cue line.
static func _is_character_cue(trimmed: String, prev_blank: bool) -> bool:
	if not prev_blank or trimmed.length() > 48:
		return false
	if _is_seq_or_heading_or_transition(trimmed):
		return false
	if trimmed.begins_with("=") or trimmed.begins_with("[[") or trimmed.begins_with("#"):
		return false
	if trimmed.begins_with("(") or trimmed.begins_with(">"):
		return false
	var stripped: String = trimmed.trim_prefix("@").trim_suffix("^").strip_edges()
	var has_letter: bool = false
	for i: int in range(stripped.length()):
		var ch: String = stripped.substr(i, 1)
		if ch != ch.to_upper():
			return false
		if ch != ch.to_lower():
			has_letter = true
	return has_letter


## Escapes `[` to `[lb]` and wraps inline `[[notes]]` in muted italic green BBCode.
static func _escape_and_style_inline(text: String) -> String:
	var out: String = ""
	var idx: int = 0
	var length: int = text.length()
	while idx < length:
		var open_pos: int = text.find("[[", idx)
		if open_pos < 0:
			out += text.substr(idx).replace("[", "[lb]")
			break
		out += text.substr(idx, open_pos - idx).replace("[", "[lb]")
		var close_pos: int = text.find("]]", open_pos + 2)
		if close_pos < 0:
			out += text.substr(open_pos).replace("[", "[lb]")
			break
		var note_inner: String = text.substr(open_pos + 2, close_pos - open_pos - 2)
		out += "[i][color=#6EE7B7][lb][lb]%s]][/color][/i]" % note_inner.replace("[", "[lb]")
		idx = close_pos + 2
	return out


## Styles a single non-blank Fountain line into BBCode.
static func _style_fountain_line(
	raw_line: String,
	trimmed: String,
	prev_blank: bool,
	in_dialogue: bool
) -> String:
	var safe_trim: String = _escape_and_style_inline(trimmed)
	if trimmed.to_upper().begins_with("SEQ."):
		return "[b][color=#F59E0B]%s[/color][/b]" % safe_trim
	if trimmed.begins_with("=") and not trimmed.begins_with("==="):
		return "[i][color=#6B7280]%s[/color][/i]" % safe_trim
	if _is_scene_heading(trimmed):
		return "[b][color=#60A5FA]%s[/color][/b]" % safe_trim
	if trimmed.begins_with(">") and trimmed.ends_with("<") and trimmed.length() > 2:
		return "[center]%s[/center]" % _escape_and_style_inline(
			trimmed.substr(1, trimmed.length() - 2).strip_edges()
		)
	if _is_transition(trimmed):
		var t_txt: String = trimmed.substr(1).strip_edges() if trimmed.begins_with(">") else trimmed
		return "[right][b]%s[/b][/right]" % _escape_and_style_inline(t_txt)
	if _is_character_cue(trimmed, prev_blank):
		return "[center][b]%s[/b][/center]" % safe_trim
	if in_dialogue and trimmed.begins_with("(") and trimmed.ends_with(")"):
		return "[center][i][color=#9CA3AF]%s[/color][/i][/center]" % safe_trim
	if in_dialogue:
		return "[indent]%s[/indent]" % safe_trim
	return _escape_and_style_inline(raw_line)


## Builds Fountain title-page header lines from project metadata.
static func _build_fountain_title_page(project: Dictionary) -> Array[String]:
	var tp: Dictionary = _get_title_page(project)
	var lines: Array[String] = []
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	lines.append("Title: %s" % title)
	var credit: String = str(tp.get("credit", "Written by")).strip_edges()
	if not credit.is_empty():
		lines.append("Credit: %s" % credit)
	var author: String = str(tp.get("author", "")).strip_edges()
	if not author.is_empty():
		lines.append("Author: %s" % author)
	var draft_date: String = str(tp.get("draft_date", "")).strip_edges()
	if not draft_date.is_empty():
		lines.append("Draft date: %s" % draft_date)
	lines.append("")
	return lines


## Builds HTML title-page block for printable screenplay export.
static func _build_html_title_page(tp: Dictionary, title: String) -> String:
	var credit: String = _escape_html(str(tp.get("credit", "Written by")).strip_edges())
	var author: String = _escape_html(str(tp.get("author", "")).strip_edges())
	var draft_date: String = _escape_html(str(tp.get("draft_date", "")).strip_edges())
	var html: String = "<div class=\"title-page\"><h1>%s</h1>" % _escape_html(title)
	if not author.is_empty():
		html += "<p>%s</p><p>%s</p>" % [credit, author]
	if not draft_date.is_empty():
		html += "<p>%s</p>" % draft_date
	return html + "</div>"


## Converts Fountain body text into HTML paragraphs with screenplay CSS classes.
static func _fountain_to_html_blocks(fountain_text: String) -> String:
	var lines: PackedStringArray = fountain_text.replace("\r\n", "\n").split("\n")
	var blocks: Array[String] = []
	var prev_blank: bool = true
	var in_dialogue: bool = false
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			in_dialogue = false
			prev_blank = true
			continue
		var cls: String = "action"
		if trimmed.to_upper().begins_with("SEQ."):
			cls = "seq-heading"
			in_dialogue = false
		elif _is_scene_heading(trimmed):
			cls = "scene-heading"
			in_dialogue = false
		elif _is_transition(trimmed):
			cls = "transition"
			in_dialogue = false
		elif trimmed.begins_with("=") or trimmed.begins_with("[["):
			cls = "note"
		elif _is_character_cue(trimmed, prev_blank):
			cls = "character"
			in_dialogue = true
		elif in_dialogue and trimmed.begins_with("(") and trimmed.ends_with(")"):
			cls = "parenthetical"
		elif in_dialogue:
			cls = "dialogue"
		blocks.append("<p class=\"%s\">%s</p>" % [cls, _escape_html(trimmed)])
		prev_blank = false
	return "\n".join(blocks)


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
		var scr: Dictionary = scr_var
		var tp_var: Variant = scr.get("title_page")
		if tp_var is Dictionary:
			return tp_var
	return {}


## Extracts the `script.beat_scripts` dictionary from a project.
static func _get_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}


## Returns screenplay text string for a `chapter_id::beat_uid` key (handles String or Dict entry).
static func _get_beat_script_text(beat_scripts: Dictionary, key: String) -> String:
	var entry_var: Variant = beat_scripts.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		return str(entry.get("fountain", entry.get("text", ""))).strip_edges()
	if entry_var != null:
		return str(entry_var).strip_edges()
	return ""


## Converts an untyped Variant array into a typed `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			out.append(int(item))
	return out
