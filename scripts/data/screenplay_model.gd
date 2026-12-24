# gdlint: ignore = max-public-methods
## Screenplay data helpers, SEQ code allocation, Fountain BBCode parser, and exporters.
class_name ScreenplayModel
extends RefCounted

## Uppercase letters used when disambiguating adjacent sequence codes with gap < 2.
const SEQ_SUFFIXES: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

## Entity registry helper preload (acyclic).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")


## Maximum characters injected from Stage 3 chapter treatment into screenplay beat prompts.
const MAX_STORY_EXCERPT_CHARS: int = 1800

## Maximum characters injected from each adjacent beat's script/notes into screenplay prompts.
const MAX_NEIGHBOR_EXCERPT_CHARS: int = 600



## Returns true if a matrix cell dict contains a title, beat IDs, synopsis, or notes.
static func is_cell_filled(cell: Dictionary) -> bool:
	if not str(cell.get("custom_title", "")).strip_edges().is_empty():
		return true
	if not str(cell.get("synopsis", "")).strip_edges().is_empty():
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


## Extracts optional trimmed custom tag strings from a matrix cell dict.
static func extract_cell_tags(cell: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var tags_var: Variant = cell.get("tags")
	if tags_var is Array:
		var tags_arr: Array = tags_var
		for t_var: Variant in tags_arr:
			var clean: String = str(t_var).strip_edges()
			if not clean.is_empty() and not seen.has(clean):
				seen[clean] = true
				out.append(clean)
	return out


## Extracts optional explicit next-beat links from a matrix cell dict.
static func extract_cell_links(cell: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var links_var: Variant = cell.get("links")
	if not (links_var is Array):
		return out
	var links_arr: Array = links_var
	for item_var: Variant in links_arr:
		if item_var is Dictionary:
			var item: Dictionary = item_var
			var target: String = str(
				item.get("target", item.get("target_beat_uid", item.get("to", "")))
			).strip_edges()
			if not target.is_empty():
				out.append({
					"target": target,
					"label": str(item.get("label", item.get("text", ""))).strip_edges(),
					"condition": str(item.get("condition", "")).strip_edges()
				})
		elif item_var != null:
			var target_str: String = str(item_var).strip_edges()
			if not target_str.is_empty():
				out.append({"target": target_str, "label": "", "condition": ""})
	return out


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
	var keyed: Array[Array] = []
	var cells: Dictionary = _get_chapter_cells(chapter)
	for key_var: Variant in cells.keys():
		var coord: String = str(key_var)
		var cell_var: Variant = cells.get(key_var)
		if cell_var is Dictionary and is_cell_filled(cell_var):
			keyed.append([parse_coord(coord), coord])
	keyed.sort_custom(_compare_parsed_coords)
	var coords: Array[String] = []
	coords.resize(keyed.size())
	for i: int in range(keyed.size()):
		coords[i] = str(keyed[i][1])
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


## Reassigns unlocked filled cells in `chapter` sequentially while preserving locked `seq_code`s.
static func renumber_chapter_seqs(chapter: Dictionary) -> void:
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	var used_codes: Dictionary = {}
	for coord: String in sorted_coords:
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary:
			var c_dict: Dictionary = c_var
			if bool(c_dict.get("locked", false)):
				var locked_code: String = str(c_dict.get("seq_code", "")).strip_edges()
				if not locked_code.is_empty():
					used_codes[locked_code] = true
	var next_num: int = ch_num * 100
	for coord: String in sorted_coords:
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		if bool(cell.get("locked", false)):
			continue
		var candidate_num: int = next_num
		var candidate: String = format_seq_code(candidate_num)
		while used_codes.has(candidate):
			candidate_num += 10
			candidate = format_seq_code(candidate_num)
		cell["seq_code"] = candidate
		used_codes[candidate] = true
		next_num = candidate_num + 10


## Reconciles `chapter` SEQ codes in reading order after cell moves, inserts, or chapter reorders.
static func reconcile_chapter_seqs(chapter: Dictionary) -> void:
	renumber_chapter_seqs(chapter)


## Reassigns clean sequential SEQ codes across every chapter in `project`.
static func renumber_project_seqs(project: Dictionary) -> void:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			renumber_chapter_seqs(ch_var)


## Validates a manual SEQ code for digits + optional single A-Z suffix and chapter uniqueness.
static func validate_seq_code(
	raw_code: String,
	chapter: Dictionary,
	exclude_coord: String = ""
) -> Dictionary:
	var trimmed: String = raw_code.strip_edges()
	if trimmed.is_empty():
		return {"valid": false, "normalized": "", "error_key": "seq_err_empty"}
	var parsed: Dictionary = _split_seq_code(trimmed)
	if not bool(parsed.get("ok", false)):
		return {"valid": false, "normalized": "", "error_key": "seq_err_format"}
	var base_num: int = int(parsed.get("num", -1))
	var suffix: String = str(parsed.get("suffix", ""))
	var cells: Dictionary = _get_chapter_cells(chapter)
	for coord: String in get_sorted_filled_coords(chapter):
		if not exclude_coord.is_empty() and coord == exclude_coord:
			continue
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		var existing: String = str(c_dict.get("seq_code", "")).strip_edges()
		if existing.is_empty():
			continue
		var ex_parsed: Dictionary = _split_seq_code(existing)
		var same_canonical: bool = (
			bool(ex_parsed.get("ok", false))
			and int(ex_parsed.get("num", -1)) == base_num
			and str(ex_parsed.get("suffix", "")) == suffix
		)
		if existing == trimmed or same_canonical:
			return {"valid": false, "normalized": "", "error_key": "seq_err_duplicate"}
	return {"valid": true, "normalized": trimmed, "error_key": ""}


## Returns true if filled cells in `chapter` have invalid, duplicate, or out-of-order SEQ codes.
static func detect_seq_drift(chapter: Dictionary) -> bool:
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	var seen: Dictionary = {}
	var has_prev: bool = false
	var prev_num: int = -1
	var prev_suffix: String = ""
	for coord: String in sorted_coords:
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		var code: String = str(c_dict.get("seq_code", "")).strip_edges()
		var parsed: Dictionary = _split_seq_code(code)
		if not bool(parsed.get("ok", false)):
			return true
		var num: int = int(parsed.get("num", -1))
		var suffix: String = str(parsed.get("suffix", ""))
		var canon: String = "%d:%s" % [num, suffix]
		if seen.has(canon):
			return true
		seen[canon] = true
		if has_prev and (num < prev_num or (num == prev_num and suffix <= prev_suffix)):
			return true
		has_prev = true
		prev_num = num
		prev_suffix = suffix
	return false


## Splits a strict SEQ code into `{ok, num, suffix}` requiring digits + optional single A-Z letter.
static func _split_seq_code(code: String) -> Dictionary:
	if code.is_empty():
		return {"ok": false, "num": -1, "suffix": ""}
	var digit_end: int = 0
	while digit_end < code.length():
		var ch: String = code.substr(digit_end, 1)
		if ch >= "0" and ch <= "9":
			digit_end += 1
		else:
			break
	if digit_end == 0:
		return {"ok": false, "num": -1, "suffix": ""}
	var suffix: String = code.substr(digit_end)
	if not suffix.is_empty() and (suffix.length() != 1 or not SEQ_SUFFIXES.contains(suffix)):
		return {"ok": false, "num": -1, "suffix": ""}
	var base_num: int = parse_seq_num(code.substr(0, digit_end))
	if base_num < 0:
		return {"ok": false, "num": -1, "suffix": ""}
	return {"ok": true, "num": base_num, "suffix": suffix}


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
	var entity_map: Dictionary = EntityRegistryCls.build_entity_map(project)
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
			var resolved: Dictionary = EntityRegistryCls.resolve_entity_tags(
				entity_map, cell.get("entity_tags")
			)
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
				"synopsis": (
					str(cell.get("synopsis", ""))
					if cell.has("synopsis") else str(cell.get("notes", ""))
				),
				"tags": extract_cell_tags(cell),
				"links": extract_cell_links(cell),
				"notes": str(cell.get("notes", "")),
				"color_tag": str(cell.get("color_tag", "")),
				"locked": bool(cell.get("locked", false)),
				"entity_tags": resolved.get("entity_tags", EntityRegistryCls.make_empty_entity_tags()),
				"entity_slugs": resolved.get("entity_slugs", []),
				"entity_names": resolved.get("entity_names", []),
				"entity_tag_line": str(resolved.get("tag_line", ""))
			})
	return result


## Validates screenplay cues, duplicate entity slugs, dangling entity IDs, and dangling links.
static func validate_project_screenplay(
	project: Dictionary,
	chapter_filter_id: String = ""
) -> Dictionary:
	var issues: Array[Dictionary] = []
	var unknown_speakers: Array[Dictionary] = []
	var duplicate_slugs: Array[Dictionary] = []
	var missing_entity_ids: Array[Dictionary] = []
	var dangling_links: Array[Dictionary] = []
	var entities: Array = EntityRegistryCls.get_entities(project)
	var entity_map: Dictionary = EntityRegistryCls.build_entity_map(project)
	var char_lookup: Dictionary = _build_character_cue_lookup(entities)
	_check_entity_slug_conflicts(entities, duplicate_slugs, issues)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var all_beats: Array[Dictionary] = collect_project_beats(project, "")
	var link_lookup: Dictionary = _build_beat_link_target_lookup(all_beats)
	var beats: Array[Dictionary] = (
		all_beats if chapter_filter_id.is_empty()
		else collect_project_beats(project, chapter_filter_id)
	)
	for beat: Dictionary in beats:
		_check_beat_missing_entities(beat, entity_map, missing_entity_ids, issues)
		_check_beat_dangling_links(beat, link_lookup, dangling_links, issues)
		var ch_id: String = str(beat.get("chapter_id", ""))
		var buid: String = str(beat.get("beat_uid", ""))
		var skey: String = "%s::%s" % [ch_id, buid]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		var notes: String = str(beat.get("notes", "")).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else notes
		_check_beat_speaker_cues(beat, unified_body, char_lookup, unknown_speakers, issues)
	return {
		"valid": issues.is_empty(),
		"issues": issues,
		"unknown_speakers": unknown_speakers,
		"duplicate_slugs": duplicate_slugs,
		"missing_entity_ids": missing_entity_ids,
		"dangling_links": dangling_links
	}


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
	lang: String = "en",
	beat_override: Dictionary = {}
) -> String:
	var lines: Array[String] = _build_fountain_title_page(project)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var ov_key: String = str(beat_override.get("key", ""))
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			lines.append("")
			lines.append("# %s" % str(beat.get("chapter_title", "Chapter")))
			lines.append("")
			last_ch_id = ch_id

		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var use_ov: bool = not ov_key.is_empty() and skey == ov_key
		var seq_code: String = (
			str(beat_override.get("seq_code", "")).strip_edges()
			if use_ov and beat_override.has("seq_code")
			else str(beat.get("seq_code", ""))
		)
		var custom_title: String = (
			str(beat_override.get("custom_title", "")).strip_edges()
			if use_ov and beat_override.has("custom_title")
			else str(beat.get("custom_title", ""))
		)
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(seq_code, custom_title, bids, lang)
		lines.append(heading)
		var tag_line: String = str(beat.get("entity_tag_line", "")).strip_edges()
		if not tag_line.is_empty():
			lines.append(tag_line)
		var unified_body: String = ""
		if use_ov and beat_override.has("body"):
			unified_body = str(beat_override.get("body", "")).strip_edges()
		else:
			var script_body: String = _get_beat_script_text(beat_scripts, skey)
			var notes: String = str(beat.get("notes", "")).strip_edges()
			unified_body = script_body if not script_body.is_empty() else notes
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
		var tag_line: String = str(beat.get("entity_tag_line", "")).strip_edges()
		if not tag_line.is_empty():
			lines.append(tag_line)
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var script_body: String = _get_beat_script_text(beat_scripts, skey)
		var synopsis: String = str(beat.get("synopsis", beat.get("notes", ""))).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else synopsis
		if not unified_body.is_empty():
			lines.append("")
			lines.append("```fountain")
			lines.append(unified_body)
			lines.append("```")
		if (
			not synopsis.is_empty()
			and synopsis != unified_body
			and not unified_body.contains(synopsis)
		):
			lines.append("")
			lines.append("> %s" % synopsis.replace("\n", "\n> "))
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
		var tag_line: String = str(beat.get("entity_tag_line", "")).strip_edges()
		if not tag_line.is_empty():
			parts.append("<p class=\"note\">%s</p>" % _escape_html(tag_line))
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


## Sorts two `[Vector3i, String]` coordinate pairs by `act`, then `row`, then `col`.
static func _compare_parsed_coords(a: Array, b: Array) -> bool:
	var pa: Vector3i = a[0]
	var pb: Vector3i = b[0]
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


## Returns true if `trimmed` is a `SEQ.` sequence header line.
static func is_seq_heading(trimmed: String) -> bool:
	return trimmed.to_upper().begins_with("SEQ.")


## Returns true if `trimmed` looks like a Fountain scene heading.
static func is_scene_heading(trimmed: String) -> bool:
	var up: String = trimmed.to_upper()
	if up.begins_with("INT.") or up.begins_with("EXT.") or up.begins_with("INT./EXT."):
		return true
	if up.begins_with("INT/EXT") or up.begins_with("I/E.") or up.begins_with("I/E "):
		return true
	return trimmed.begins_with(".") and not trimmed.begins_with("..") and trimmed.length() > 1


## Returns true if `trimmed` looks like a Fountain transition line.
static func is_transition(trimmed: String) -> bool:
	if trimmed.begins_with(">") and not trimmed.ends_with("<"):
		return true
	return trimmed.ends_with("TO:") and trimmed == trimmed.to_upper()


## Returns true if `trimmed` is a `SEQ.`, scene heading, or transition line.
static func is_seq_or_heading_or_transition(trimmed: String) -> bool:
	return is_seq_heading(trimmed) or is_scene_heading(trimmed) or is_transition(trimmed)


## Returns true if `trimmed` is a Fountain character cue line.
static func is_character_cue(trimmed: String, prev_blank: bool) -> bool:
	if not prev_blank or trimmed.length() > 48:
		return false
	if is_seq_or_heading_or_transition(trimmed):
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


## Returns true if `trimmed` is a Fountain parenthetical line `(like this)`.
static func is_parenthetical(trimmed: String) -> bool:
	return trimmed.begins_with("(") and trimmed.ends_with(")") and trimmed.length() >= 2


## Returns true if `trimmed` is a Fountain synopsis line (`= summary`, excluding page breaks).
static func is_synopsis(trimmed: String) -> bool:
	return trimmed.begins_with("=") and not trimmed.begins_with("===")


## Returns true if `trimmed` is a centered Fountain line (`>text<`).
static func is_centered(trimmed: String) -> bool:
	return trimmed.begins_with(">") and trimmed.ends_with("<") and trimmed.length() > 2


## Extracts a normalized uppercase scene prefix (`INT. `, `EXT. `, `INT./EXT. `, `I/E. `) or `""`.
static func extract_scene_prefix(raw_line: String) -> String:
	var up: String = raw_line.strip_edges().to_upper()
	if up.begins_with("INT./EXT.") or up.begins_with("INT/EXT ") or up == "INT/EXT":
		return "INT./EXT. "
	if up.begins_with("I/E.") or up.begins_with("I/E ") or up == "I/E":
		return "I/E. "
	if up.begins_with("EXT.") or up.begins_with("EXT "):
		return "EXT. "
	if up.begins_with("INT.") or up.begins_with("INT "):
		return "INT. "
	return ""


## Converts `text` to sentence case without stripping underscores or title-casing every word.
static func to_sentence_case(text: String) -> String:
	if text.is_empty():
		return ""
	var lower: String = text.to_lower()
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		var up_ch: String = ch.to_upper()
		if ch != up_ch:
			return lower.substr(0, i) + up_ch + lower.substr(i + 1)
	return lower


## Returns true if `trimmed` looks like a Fountain scene heading.
static func _is_scene_heading(trimmed: String) -> bool:
	return is_scene_heading(trimmed)


## Returns true if `trimmed` looks like a Fountain transition line.
static func _is_transition(trimmed: String) -> bool:
	return is_transition(trimmed)


## Returns true if `trimmed` is a `SEQ.`, scene heading, or transition line.
static func _is_seq_or_heading_or_transition(trimmed: String) -> bool:
	return is_seq_or_heading_or_transition(trimmed)


## Returns true if `trimmed` is a Fountain character cue line.
static func _is_character_cue(trimmed: String, prev_blank: bool) -> bool:
	return is_character_cue(trimmed, prev_blank)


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
	var out: String = _escape_and_style_inline(raw_line)
	if trimmed.to_upper().begins_with("SEQ."):
		out = "[b][color=#F59E0B]%s[/color][/b]" % safe_trim
	elif trimmed.begins_with("# ") and trimmed.contains(":"):
		out = "[color=#38BDF8]%s[/color]" % safe_trim
	elif trimmed.begins_with("=") and not trimmed.begins_with("==="):
		out = "[i][color=#858E9D]%s[/color][/i]" % safe_trim
	elif _is_scene_heading(trimmed):
		out = "[b][color=#60A5FA]%s[/color][/b]" % safe_trim
	elif trimmed.begins_with(">") and trimmed.ends_with("<") and trimmed.length() > 2:
		out = "[center]%s[/center]" % _escape_and_style_inline(
			trimmed.substr(1, trimmed.length() - 2).strip_edges()
		)
	elif _is_transition(trimmed):
		var t_txt: String = trimmed.substr(1).strip_edges() if trimmed.begins_with(">") else trimmed
		out = "[right][b]%s[/b][/right]" % _escape_and_style_inline(t_txt)
	elif _is_character_cue(trimmed, prev_blank):
		out = "[center][b]%s[/b][/center]" % safe_trim
	elif in_dialogue and trimmed.begins_with("(") and trimmed.ends_with(")"):
		out = "[center][i][color=#9CA3AF]%s[/color][/i][/center]" % safe_trim
	elif in_dialogue:
		out = "[indent]%s[/indent]" % safe_trim
	return out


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


## Builds an uppercase lookup set of registered `character` names, slugs, and aliases.
static func _build_character_cue_lookup(entities: Array) -> Dictionary:
	var out: Dictionary = {}
	for item_var: Variant in entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if str(ent.get("type", "")).strip_edges().to_lower() != "character":
			continue
		var dname: String = str(ent.get("display_name", "")).strip_edges().to_upper()
		var slug: String = str(ent.get("slug", "")).strip_edges().to_upper()
		if not dname.is_empty():
			out[dname] = true
		if not slug.is_empty():
			out[slug] = true
		var aliases_var: Variant = ent.get("aliases")
		if aliases_var is Array:
			var aliases: Array = aliases_var
			for al_var: Variant in aliases:
				var al: String = str(al_var).strip_edges().to_upper()
				if not al.is_empty():
					out[al] = true
	return out


## Records duplicate or invalid entity slugs into `duplicate_slugs` and `issues`.
static func _check_entity_slug_conflicts(
	entities: Array,
	duplicate_slugs: Array[Dictionary],
	issues: Array[Dictionary]
) -> void:
	var by_slug: Dictionary = {}
	for item_var: Variant in entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var eid: String = str(ent.get("id", "")).strip_edges()
		var slug: String = str(ent.get("slug", "")).strip_edges().to_lower()
		if not EntityRegistryCls.is_valid_slug(slug):
			var inv: Dictionary = {
				"code": "invalid_slug",
				"severity": "error",
				"entity_id": eid,
				"slug": slug,
				"message": "Invalid entity slug '%s' on %s" % [slug, eid]
			}
			duplicate_slugs.append(inv)
			issues.append(inv)
			continue
		if not by_slug.has(slug):
			by_slug[slug] = []
		(by_slug[slug] as Array).append(eid)
	for slug_var: Variant in by_slug.keys():
		var slug_s: String = str(slug_var)
		var ids: Array = by_slug[slug_var]
		if ids.size() > 1:
			var dup: Dictionary = {
				"code": "duplicate_slug",
				"severity": "error",
				"slug": slug_s,
				"entity_ids": ids.duplicate(),
				"message": "Duplicate entity slug '%s' shared by %s" % [slug_s, ", ".join(ids)]
			}
			duplicate_slugs.append(dup)
			issues.append(dup)


## Records any entity IDs in `beat["entity_tags"]` that do not exist in `entity_map`.
static func _check_beat_missing_entities(
	beat: Dictionary,
	entity_map: Dictionary,
	missing_entity_ids: Array[Dictionary],
	issues: Array[Dictionary]
) -> void:
	var tags_var: Variant = beat.get("entity_tags")
	if not (tags_var is Dictionary):
		return
	var tags: Dictionary = tags_var
	var ch_id: String = str(beat.get("chapter_id", ""))
	var buid: String = str(beat.get("beat_uid", ""))
	var seq_code: String = str(beat.get("seq_code", ""))
	for key: String in EntityRegistryCls.TAG_KEYS:
		var arr_var: Variant = tags.get(key)
		if not (arr_var is Array):
			continue
		var arr: Array = arr_var
		for id_var: Variant in arr:
			var eid: String = str(id_var).strip_edges()
			if eid.is_empty() or entity_map.has(eid):
				continue
			var miss: Dictionary = {
				"code": "missing_entity_id",
				"severity": "error",
				"chapter_id": ch_id,
				"beat_uid": buid,
				"seq_code": seq_code,
				"tag_key": key,
				"entity_id": eid,
				"message": "SEQ. %s references missing entity '%s'" % [seq_code, eid]
			}
			missing_entity_ids.append(miss)
			issues.append(miss)


## Scans Fountain lines for `_is_character_cue` speakers missing from registered characters.
static func _check_beat_speaker_cues(
	beat: Dictionary,
	body_text: String,
	char_lookup: Dictionary,
	unknown_speakers: Array[Dictionary],
	issues: Array[Dictionary]
) -> void:
	if body_text.strip_edges().is_empty():
		return
	var ch_id: String = str(beat.get("chapter_id", ""))
	var buid: String = str(beat.get("beat_uid", ""))
	var seq_code: String = str(beat.get("seq_code", ""))
	var lines: PackedStringArray = body_text.replace("\r\n", "\n").split("\n")
	var prev_blank: bool = true
	var flagged_in_beat: Dictionary = {}
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			prev_blank = true
			continue
		if _is_character_cue(trimmed, prev_blank):
			var speaker: String = _normalize_speaker_cue(trimmed)
			if not speaker.is_empty() and not char_lookup.has(speaker):
				if not flagged_in_beat.has(speaker):
					flagged_in_beat[speaker] = true
					var warn: Dictionary = {
						"code": "unknown_speaker",
						"severity": "warning",
						"chapter_id": ch_id,
						"beat_uid": buid,
						"seq_code": seq_code,
						"speaker": speaker,
						"message": "SEQ. %s has unregistered speaker cue '%s'" % [
							seq_code, speaker
						]
					}
					unknown_speakers.append(warn)
					issues.append(warn)
		prev_blank = false


## Strips Fountain `@` / `^` markers and trailing `(V.O.)`-style extensions from a cue line.
static func _normalize_speaker_cue(cue_line: String) -> String:
	var s: String = cue_line.trim_prefix("@").trim_suffix("^").strip_edges()
	var paren_idx: int = s.find("(")
	if paren_idx > 0:
		s = s.substr(0, paren_idx).strip_edges()
	return s.to_upper()


## Truncates `text` to `max_chars` cleanly with an ellipsis suffix when exceeding budget.
static func truncate_excerpt(text: String, max_chars: int) -> String:
	var clean: String = text.strip_edges()
	if max_chars <= 0 or clean.length() <= max_chars:
		return clean
	var keep: int = maxi(1, max_chars - 3)
	return clean.substr(0, keep).strip_edges() + "..."


## Builds bounded chapter structure and neighboring-beat context for screenplay AI drafting.
static func build_chapter_draft_context(
	project: Dictionary,
	beat: Dictionary,
	draft_mode: String = "replace"
) -> Dictionary:
	var ctx: Dictionary = {
		"framework_id": "",
		"subtype": "",
		"mission": "",
		"backtracking_mods": [] as Array[String],
		"story_text": "",
		"prev_beat": {},
		"next_beat": {},
		"incoming_beats": [] as Array[Dictionary],
		"outgoing_beats": [] as Array[Dictionary],
		"draft_mode": "append" if draft_mode == "append" else "replace"
	}
	var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
	if project.is_empty() or ch_id.is_empty():
		return ctx
	var ch: Dictionary = _find_chapter_by_id(project, ch_id)
	if ch.is_empty():
		return ctx
	ctx["framework_id"] = str(ch.get("framework_id", "")).strip_edges()
	ctx["subtype"] = str(ch.get("subtype", "")).strip_edges()
	ctx["mission"] = str(ch.get("mission", "")).strip_edges()
	var mods: Array[String] = []
	var mods_var: Variant = ch.get("backtracking_mods")
	if mods_var is Array:
		var mods_arr: Array = mods_var
		for m_var: Variant in mods_arr:
			var m_str: String = str(m_var).strip_edges()
			if not m_str.is_empty():
				mods.append(m_str)
	ctx["backtracking_mods"] = mods
	ctx["story_text"] = truncate_excerpt(str(ch.get("story_text", "")), MAX_STORY_EXCERPT_CHARS)
	var all_beats: Array[Dictionary] = collect_project_beats(project, "")
	var ch_beats: Array[Dictionary] = collect_project_beats(project, ch_id)
	var target_idx: int = _find_beat_index_in_list(ch_beats, beat)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var link_lookup: Dictionary = _build_beat_link_target_lookup(all_beats)
	var resolved_beat: Dictionary = ch_beats[target_idx] if target_idx >= 0 else beat
	var outgoing_beats: Array[Dictionary] = _resolve_outgoing_neighbor_beats(
		resolved_beat, beat, link_lookup, beat_scripts
	)
	var incoming_beats: Array[Dictionary] = _resolve_incoming_neighbor_beats(
		resolved_beat, all_beats, link_lookup, beat_scripts
	)
	ctx["incoming_beats"] = incoming_beats
	ctx["outgoing_beats"] = outgoing_beats
	if not incoming_beats.is_empty():
		ctx["prev_beat"] = incoming_beats[0]
	elif target_idx > 0:
		ctx["prev_beat"] = _build_neighbor_beat_summary(ch_beats[target_idx - 1], beat_scripts)
	if not outgoing_beats.is_empty():
		ctx["next_beat"] = outgoing_beats[0]
	elif target_idx >= 0 and target_idx + 1 < ch_beats.size():
		ctx["next_beat"] = _build_neighbor_beat_summary(ch_beats[target_idx + 1], beat_scripts)
	return ctx


## Builds lookup dictionaries mapping link target keys to beat dictionaries across all beats.
static func _build_beat_link_target_lookup(all_beats: Array[Dictionary]) -> Dictionary:
	var by_composite: Dictionary = {}
	var by_uid: Dictionary = {}
	var by_seq: Dictionary = {}
	var by_node: Dictionary = {}
	for b_dict: Dictionary in all_beats:
		var ch_id: String = str(b_dict.get("chapter_id", "")).strip_edges()
		var uid: String = str(b_dict.get("beat_uid", "")).strip_edges()
		var seq: String = str(b_dict.get("seq_code", "")).strip_edges()
		if not ch_id.is_empty() and not uid.is_empty():
			by_composite["%s::%s" % [ch_id, uid]] = b_dict
		if not uid.is_empty() and not by_uid.has(uid):
			by_uid[uid] = b_dict
		if not seq.is_empty() and not by_seq.has(seq):
			by_seq[seq] = b_dict
		if not seq.is_empty() and not uid.is_empty():
			by_node["seq_%s_%s" % [seq.to_lower(), uid.to_lower()]] = b_dict
	return {
		"by_composite": by_composite,
		"by_uid": by_uid,
		"by_seq": by_seq,
		"by_node": by_node
	}


## Resolves a link target key against `link_lookup`, returning `{}` when not found.
static func _lookup_beat_by_link_target(
	target_key: String,
	cur_ch_id: String,
	link_lookup: Dictionary
) -> Dictionary:
	var clean: String = target_key.strip_edges()
	if clean.is_empty():
		return {}
	var by_composite: Dictionary = link_lookup.get("by_composite", {})
	var by_uid: Dictionary = link_lookup.get("by_uid", {})
	var by_seq: Dictionary = link_lookup.get("by_seq", {})
	var by_node: Dictionary = link_lookup.get("by_node", {})
	var local_key: String = "%s::%s" % [cur_ch_id, clean]
	var found_var: Variant = null
	if by_composite.has(clean):
		found_var = by_composite.get(clean)
	elif by_composite.has(local_key):
		found_var = by_composite.get(local_key)
	elif by_uid.has(clean):
		found_var = by_uid.get(clean)
	elif by_seq.has(clean):
		found_var = by_seq.get(clean)
	elif by_node.has(clean.to_lower()):
		found_var = by_node.get(clean.to_lower())
	return found_var if found_var is Dictionary else {}


## Records any outgoing link in `beat["links"]` whose target does not exist in `link_lookup`.
static func _check_beat_dangling_links(
	beat: Dictionary,
	link_lookup: Dictionary,
	dangling_links: Array[Dictionary],
	issues: Array[Dictionary]
) -> void:
	var links_var: Variant = beat.get("links")
	if not (links_var is Array):
		return
	var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
	var buid: String = str(beat.get("beat_uid", "")).strip_edges()
	var seq_code: String = str(beat.get("seq_code", "")).strip_edges()
	for link_var: Variant in (links_var as Array):
		if not (link_var is Dictionary):
			continue
		var link: Dictionary = link_var
		var target_key: String = str(link.get("target", "")).strip_edges()
		if target_key.is_empty():
			continue
		var resolved: Dictionary = _lookup_beat_by_link_target(target_key, ch_id, link_lookup)
		if not resolved.is_empty():
			continue
		var diag: Dictionary = {
			"code": "dangling_link",
			"severity": "error",
			"chapter_id": ch_id,
			"beat_uid": buid,
			"seq_code": seq_code,
			"target": target_key,
			"label": str(link.get("label", "")).strip_edges(),
			"message": "SEQ. %s links to missing target '%s'" % [seq_code, target_key]
		}
		dangling_links.append(diag)
		issues.append(diag)


## Resolves explicit outgoing link targets for `resolved_beat` into neighbor summaries.
static func _resolve_outgoing_neighbor_beats(
	resolved_beat: Dictionary,
	input_beat: Dictionary,
	link_lookup: Dictionary,
	beat_scripts: Dictionary
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var links: Array[Dictionary] = extract_cell_links(input_beat)
	if links.is_empty():
		links = extract_cell_links(resolved_beat)
	if links.is_empty():
		return out
	var cur_ch_id: String = str(resolved_beat.get("chapter_id", "")).strip_edges()
	for link: Dictionary in links:
		var target_key: String = str(link.get("target", "")).strip_edges()
		if target_key.is_empty():
			continue
		var label: String = str(link.get("label", "")).strip_edges()
		var cond: String = str(link.get("condition", "")).strip_edges()
		var target_b: Dictionary = _lookup_beat_by_link_target(target_key, cur_ch_id, link_lookup)
		var entry: Dictionary = {}
		if not target_b.is_empty():
			entry = _build_neighbor_beat_summary(target_b, beat_scripts)
			entry["chapter_id"] = str(target_b.get("chapter_id", "")).strip_edges()
			entry["chapter_num"] = int(target_b.get("chapter_num", 1))
			entry["beat_uid"] = str(target_b.get("beat_uid", "")).strip_edges()
		else:
			entry = {
				"seq_code": "",
				"custom_title": target_key,
				"beat_ids": [] as Array[int],
				"act": -1,
				"excerpt": "",
				"missing_target": true
			}
		entry["target"] = target_key
		entry["link_label"] = label
		entry["link_condition"] = cond
		out.append(entry)
	return out


## Resolves beats across `all_beats` whose explicit outgoing links point to `target_beat`.
static func _resolve_incoming_neighbor_beats(
	target_beat: Dictionary,
	all_beats: Array[Dictionary],
	link_lookup: Dictionary,
	beat_scripts: Dictionary
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var target_ch: String = str(target_beat.get("chapter_id", "")).strip_edges()
	var target_uid: String = str(target_beat.get("beat_uid", "")).strip_edges()
	var target_key: String = "%s::%s" % [target_ch, target_uid]
	if target_ch.is_empty() or target_uid.is_empty():
		return out
	var seen: Dictionary = {}
	for src_b: Dictionary in all_beats:
		var src_links: Array[Dictionary] = extract_cell_links(src_b)
		if src_links.is_empty():
			continue
		var src_ch: String = str(src_b.get("chapter_id", "")).strip_edges()
		var src_uid: String = str(src_b.get("beat_uid", "")).strip_edges()
		for link: Dictionary in src_links:
			var t_ref: String = str(link.get("target", "")).strip_edges()
			var resolved: Dictionary = _lookup_beat_by_link_target(t_ref, src_ch, link_lookup)
			if resolved.is_empty():
				continue
			var res_key: String = "%s::%s" % [
				str(resolved.get("chapter_id", "")).strip_edges(),
				str(resolved.get("beat_uid", "")).strip_edges()
			]
			if res_key != target_key:
				continue
			var label: String = str(link.get("label", "")).strip_edges()
			var cond: String = str(link.get("condition", "")).strip_edges()
			var dedup_key: String = "%s::%s|%s|%s" % [src_ch, src_uid, label, cond]
			if seen.has(dedup_key):
				continue
			seen[dedup_key] = true
			var entry: Dictionary = _build_neighbor_beat_summary(src_b, beat_scripts)
			entry["chapter_id"] = src_ch
			entry["chapter_num"] = int(src_b.get("chapter_num", 1))
			entry["beat_uid"] = src_uid
			entry["link_label"] = label
			entry["link_condition"] = cond
			out.append(entry)
	return out


## Finds a chapter dictionary in `project["chapters"]` matching `chapter_id`.
static func _find_chapter_by_id(project: Dictionary, chapter_id: String) -> Dictionary:
	var chapters_var: Variant = project.get("chapters")
	if chapters_var is Array:
		var chapters: Array = chapters_var
		for ch_var: Variant in chapters:
			if ch_var is Dictionary:
				var ch: Dictionary = ch_var
				if str(ch.get("id", "")) == chapter_id:
					return ch
	return {}


## Finds index of `target_beat` inside `beats` matching `beat_uid` or matrix `coord`.
static func _find_beat_index_in_list(beats: Array[Dictionary], target_beat: Dictionary) -> int:
	var want_uid: String = str(target_beat.get("beat_uid", "")).strip_edges()
	var want_coord: String = str(target_beat.get("coord", "")).strip_edges()
	for idx: int in range(beats.size()):
		var b: Dictionary = beats[idx]
		if not want_uid.is_empty() and str(b.get("beat_uid", "")).strip_edges() == want_uid:
			return idx
		if not want_coord.is_empty() and str(b.get("coord", "")).strip_edges() == want_coord:
			return idx
	return -1


## Builds a compact neighboring beat dictionary with bounded script/notes excerpt.
static func _build_neighbor_beat_summary(
	beat: Dictionary,
	beat_scripts: Dictionary
) -> Dictionary:
	var ch_id: String = str(beat.get("chapter_id", ""))
	var b_uid: String = str(beat.get("beat_uid", ""))
	var skey: String = "%s::%s" % [ch_id, b_uid]
	var excerpt_src: String = _get_beat_script_text(beat_scripts, skey)
	if excerpt_src.is_empty():
		excerpt_src = str(beat.get("notes", "")).strip_edges()
	return {
		"seq_code": str(beat.get("seq_code", "")).strip_edges(),
		"custom_title": str(beat.get("custom_title", "")).strip_edges(),
		"beat_ids": _to_int_array(beat.get("beat_ids")),
		"act": int(beat.get("act", -1)),
		"excerpt": truncate_excerpt(excerpt_src, MAX_NEIGHBOR_EXCERPT_CHARS)
	}
