## Deterministic US Letter Courier 12pt Fountain parser and screenplay paginator.
class_name ScreenplayPaginator
extends RefCounted

## Page dimensions and margins in PDF points (1 inch = 72 pt).
const PAGE_WIDTH_PT: float = 612.0
const PAGE_HEIGHT_PT: float = 792.0
const MARGIN_LEFT_PT: float = 108.0
const MARGIN_RIGHT_PT: float = 72.0
const MARGIN_TOP_PT: float = 72.0
const MARGIN_BOTTOM_PT: float = 72.0
const CONTENT_RIGHT_PT: float = 540.0
const CONTENT_WIDTH_PT: float = 432.0

## Courier 12pt metrics: 10 characters per inch (7.2pt), 6 lines per inch (12pt).
const FONT_SIZE_PT: float = 12.0
const LINE_HEIGHT_PT: float = 12.0
const CHAR_WIDTH_PT: float = 7.2
const LINES_PER_PAGE: int = 54

## Standard screenplay element X positions measured from the page left edge (points).
const X_ACTION_PT: float = 108.0
const X_DIALOGUE_PT: float = 180.0
const X_PAREN_PT: float = 223.2
const X_CHARACTER_PT: float = 266.4
const X_SCENE_NUM_LEFT_PT: float = 54.0
const X_SCENE_NUM_RIGHT_PT: float = 558.0
const Y_PAGE_NUM_PT: float = 756.0

## Dual dialogue column X positions (points) and widths (characters).
const X_DUAL_LEFT_DLG_PT: float = 108.0
const X_DUAL_LEFT_PAREN_PT: float = 136.8
const X_DUAL_LEFT_CHAR_PT: float = 165.6
const X_DUAL_RIGHT_DLG_PT: float = 338.4
const X_DUAL_RIGHT_PAREN_PT: float = 367.2
const X_DUAL_RIGHT_CHAR_PT: float = 396.0
const DUAL_DLG_CHARS: int = 28
const DUAL_PAREN_CHARS: int = 22
const DUAL_CHAR_CHARS: int = 20

## Character wrap limits per element type (at 10 characters per inch).
const MAX_ACTION_CHARS: int = 60
const MAX_DIALOGUE_CHARS: int = 35
const MAX_PAREN_CHARS: int = 25
const MAX_CHARACTER_CHARS: int = 38
const MAX_TITLE_CHARS: int = 50

const GRAY_BLACK: float = 0.0
const GRAY_MUTED: float = 0.42
const HEADING_TYPES: Array[String] = ["chapter_heading", "seq_heading", "scene_heading"]


## Returns normalized pagination options with industry defaults.
static func normalize_options(options: Dictionary = {}) -> Dictionary:
	var inc_notes: bool = bool(options.get("include_notes", false))
	var inc_synopses: bool = bool(options.get("include_synopses", inc_notes))
	var inc_headings: bool = bool(options.get("include_headings", true))
	return {
		"include_title_page": bool(options.get("include_title_page", true)),
		"include_scene_numbers": bool(options.get("include_scene_numbers", true)),
		"include_notes": inc_notes,
		"include_synopses": inc_synopses,
		"include_chapter_headings": bool(options.get("include_chapter_headings", inc_headings)),
		"include_seq_headings": bool(options.get("include_seq_headings", inc_headings))
	}


## Parses Fountain text into structured screenplay elements including dual dialogue and page breaks.
static func parse_fountain_elements(
	fountain_text: String,
	options: Dictionary = {}
) -> Array[Dictionary]:
	var opts: Dictionary = normalize_options(options)
	var include_notes: bool = bool(opts.get("include_notes", false))
	var include_synopses: bool = bool(opts.get("include_synopses", false))
	var include_seq: bool = bool(opts.get("include_seq_headings", true))
	var lines: PackedStringArray = fountain_text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var elements: Array[Dictionary] = []
	var prev_blank: bool = true
	var i: int = 0
	var count: int = lines.size()
	while i < count:
		var trimmed: String = lines[i].strip_edges()
		if trimmed.is_empty():
			prev_blank = true
			i += 1
			continue
		if _is_page_break(trimmed):
			elements.append({"type": "page_break", "text": ""})
			prev_blank = true
			i += 1
			continue
		if _is_synopsis_line(trimmed):
			if include_synopses:
				elements.append({"type": "synopsis", "text": trimmed.trim_prefix("=").strip_edges()})
			prev_blank = false
			i += 1
			continue
		if _is_full_note_line(trimmed):
			if include_notes:
				elements.append({"type": "note", "text": trimmed})
			prev_blank = false
			i += 1
			continue
		if _is_seq_line(trimmed):
			if include_seq:
				elements.append({"type": "seq_heading", "text": trimmed})
			prev_blank = false
			i += 1
			continue
		if _is_scene_heading_line(trimmed):
			var sh: Dictionary = _parse_scene_heading(trimmed)
			elements.append({
				"type": "scene_heading",
				"text": str(sh.get("text", "")),
				"scene_number": str(sh.get("scene_number", ""))
			})
			prev_blank = false
			i += 1
			continue
		if _is_centered_line(trimmed):
			var center_txt: String = trimmed.substr(1, trimmed.length() - 2).strip_edges()
			center_txt = _filter_inline_notes(center_txt, include_notes)
			if not center_txt.is_empty():
				elements.append({"type": "centered", "text": center_txt})
			prev_blank = false
			i += 1
			continue
		if _is_transition_line(trimmed):
			var tr_txt: String = trimmed.substr(1).strip_edges() if trimmed.begins_with(">") else trimmed
			elements.append({"type": "transition", "text": tr_txt.to_upper()})
			prev_blank = false
			i += 1
			continue
		if _is_character_cue_line(trimmed, prev_blank):
			var parsed_dlg: Dictionary = _consume_dialogue_group(lines, i, include_notes)
			i = int(parsed_dlg.get("next_idx", i + 1))
			prev_blank = false
			var dlg_el: Dictionary = parsed_dlg.get("element", {})
			if bool(dlg_el.get("is_dual", false)) and _can_merge_dual(elements):
				var left_el: Dictionary = elements.pop_back()
				elements.append({
					"type": "dual_dialogue",
					"left": left_el,
					"right": dlg_el
				})
			else:
				elements.append(dlg_el)
			continue
		var act_txt: String = _filter_inline_notes(trimmed, include_notes)
		if not act_txt.is_empty():
			elements.append({"type": "action", "text": act_txt})
		prev_blank = false
		i += 1
	return elements


## Collects and parses all screenplay elements for a project (or filtered chapter).
static func build_project_elements(
	options: Dictionary = {},
	beats: Array[Dictionary] = [],
	beat_scripts: Dictionary = {}
) -> Array[Dictionary]:
	var opts: Dictionary = normalize_options(options)
	var include_chapters: bool = bool(opts.get("include_chapter_headings", true))
	var include_seq: bool = bool(opts.get("include_seq_headings", true))
	var include_notes: bool = bool(opts.get("include_notes", false))
	var elements: Array[Dictionary] = []
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			if include_chapters:
				var ch_title: String = str(beat.get("chapter_title", "Chapter")).strip_edges()
				if not ch_title.is_empty():
					elements.append({"type": "chapter_heading", "text": ch_title.to_upper()})
			last_ch_id = ch_id
		if include_seq:
			var heading: String = str(beat.get("formatted_heading", "")).strip_edges()
			if not heading.is_empty():
				elements.append({"type": "seq_heading", "text": heading})
		var tag_line: String = str(beat.get("entity_tag_line", "")).strip_edges()
		if include_notes and not tag_line.is_empty():
			elements.append({"type": "note", "text": tag_line})
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var script_body: String = _get_script_text(beat_scripts, skey)
		var fallback_notes: String = str(beat.get("notes", "")).strip_edges()
		var unified_body: String = script_body if not script_body.is_empty() else fallback_notes
		if not unified_body.is_empty():
			var parsed: Array[Dictionary] = parse_fountain_elements(unified_body, opts)
			for el: Dictionary in parsed:
				elements.append(el)
	return elements


## Paginates parsed screenplay elements onto US Letter pages with title page and scene numbers.
static func paginate_elements(
	elements: Array[Dictionary],
	title_page: Dictionary = {},
	options: Dictionary = {}
) -> Array[Dictionary]:
	var opts: Dictionary = normalize_options(options)
	var pages: Array[Dictionary] = []
	if bool(opts.get("include_title_page", true)):
		pages.append(_build_title_page(title_page))
	var numbered: Array[Dictionary] = _assign_scene_numbers(
		elements, bool(opts.get("include_scene_numbers", true))
	)
	var state: Dictionary = {
		"pages": pages,
		"page_num": 1,
		"line_idx": 0,
		"items": _make_empty_items(),
		"prev_type": "",
		"dialogue_cache": {}
	}
	var idx: int = 0
	var total: int = numbered.size()
	while idx < total:
		var el: Dictionary = numbered[idx]
		var el_type: String = str(el.get("type", "action"))
		if el_type == "page_break":
			if int(state["line_idx"]) > 0:
				_flush_page(state)
			state["prev_type"] = ""
			idx += 1
			continue
		if HEADING_TYPES.has(el_type):
			var chain_end: int = idx
			while chain_end < total and HEADING_TYPES.has(str(numbered[chain_end].get("type", ""))):
				chain_end += 1
			var needed: int = _measure_heading_chain(numbered, idx, chain_end, state)
			if int(state["line_idx"]) > 0 and int(state["line_idx"]) + needed > LINES_PER_PAGE:
				_flush_page(state)
			for h_i: int in range(idx, chain_end):
				_place_simple_element(state, numbered[h_i])
			idx = chain_end
			continue
		if el_type == "dialogue_group":
			_place_dialogue_group(state, el, idx)
		elif el_type == "dual_dialogue":
			_place_dual_dialogue(state, el)
		else:
			_place_simple_element(state, el)
		idx += 1
	if int(state["line_idx"]) > 0 or int(state["page_num"]) == 1:
		_flush_page(state)
	return pages


## Wraps `text` into lines of at most `max_chars` characters using word boundaries.
static func wrap_text(text: String, max_chars: int) -> Array[String]:
	var clean: String = text.strip_edges()
	var limit: int = maxi(4, max_chars)
	if clean.is_empty():
		return []
	if clean.length() <= limit:
		return [clean]
	var words: PackedStringArray = clean.split(" ", false)
	var lines: Array[String] = []
	var cur: String = ""
	for word: String in words:
		if cur.is_empty():
			if word.length() <= limit:
				cur = word
			else:
				_append_hard_wrapped(lines, word, limit)
				cur = lines.pop_back() if not lines.is_empty() else ""
		elif cur.length() + 1 + word.length() <= limit:
			cur += " " + word
		else:
			lines.append(cur)
			if word.length() <= limit:
				cur = word
			else:
				_append_hard_wrapped(lines, word, limit)
				cur = lines.pop_back() if not lines.is_empty() else ""
	if not cur.is_empty():
		lines.append(cur)
	return lines


## Converts a 0-based page line index into a PDF Y baseline coordinate (points from bottom).
static func line_index_to_y(line_idx: int) -> float:
	return PAGE_HEIGHT_PT - MARGIN_TOP_PT - float(line_idx + 1) * LINE_HEIGHT_PT + 2.0


## Computes blank lines required before `el_type` given the previous element type on the page.
static func _spacing_before(el_type: String, prev_type: String, line_idx: int) -> int:
	if line_idx == 0 or prev_type.is_empty():
		return 0
	if el_type == "scene_heading" or el_type == "chapter_heading":
		return 2 if prev_type != "chapter_heading" and prev_type != "seq_heading" else 1
	if el_type == "seq_heading":
		return 1
	if el_type == "action" and prev_type == "action":
		return 1
	return 1


## Measures total lines needed for consecutive headings plus the minimum lead-in of the next block.
static func _measure_heading_chain(
	elements: Array[Dictionary],
	start_idx: int,
	end_idx: int,
	state: Dictionary
) -> int:
	var sim_line: int = int(state["line_idx"])
	var sim_prev: String = str(state["prev_type"])
	var total: int = 0
	for i: int in range(start_idx, end_idx):
		var h_el: Dictionary = elements[i]
		var h_type: String = str(h_el.get("type", ""))
		var sp: int = _spacing_before(h_type, sim_prev, sim_line)
		var h_lines: int = maxi(1, wrap_text(str(h_el.get("text", "")), MAX_ACTION_CHARS).size())
		total += sp + h_lines
		sim_line += sp + h_lines
		sim_prev = h_type
	if end_idx < elements.size():
		var next_el: Dictionary = elements[end_idx]
		var next_type: String = str(next_el.get("type", "action"))
		if next_type != "page_break":
			var sp_next: int = _spacing_before(next_type, sim_prev, sim_line)
			if next_type == "dialogue_group":
				var dlg_entries: Array[Dictionary] = _get_flattened_dialogue_lines(
					state, end_idx, next_el
				)
				total += sp_next + _min_dialogue_lines_from_entries(dlg_entries)
			elif next_type == "dual_dialogue":
				total += sp_next + _measure_dual_dialogue(next_el)
			else:
				total += sp_next + 1
	return total


## Returns minimum lines needed to start a dialogue block without orphaning cue or parenthetical.
static func _min_dialogue_lines(dlg_el: Dictionary) -> int:
	return _min_dialogue_lines_from_entries(_flatten_dialogue_lines(dlg_el))


## Computes minimum dialogue start lines from already-flattened dialogue entries.
static func _min_dialogue_lines_from_entries(entries: Array[Dictionary]) -> int:
	if entries.is_empty():
		return 1
	var needed: int = 1
	var found_dialogue: bool = false
	for i: int in range(1, entries.size()):
		needed += 1
		if str(entries[i].get("kind", "")) == "dialogue":
			found_dialogue = true
			break
	if found_dialogue and needed < entries.size():
		return needed + 1
	return entries.size()


## Returns cached flattened dialogue entries for `el_idx` within a pagination pass.
static func _get_flattened_dialogue_lines(
	state: Dictionary,
	el_idx: int,
	dlg_el: Dictionary
) -> Array[Dictionary]:
	if el_idx < 0:
		return _flatten_dialogue_lines(dlg_el)
	var cache: Dictionary = state["dialogue_cache"]
	if cache.has(el_idx):
		return cache[el_idx]
	var entries: Array[Dictionary] = _flatten_dialogue_lines(dlg_el)
	cache[el_idx] = entries
	return entries


## Places a single non-dialogue element onto the current page, turning pages as needed.
static func _place_simple_element(state: Dictionary, el: Dictionary) -> void:
	var el_type: String = str(el.get("type", "action"))
	var raw_text: String = str(el.get("text", ""))
	var wrapped: Array[String] = wrap_text(raw_text, MAX_ACTION_CHARS)
	if wrapped.is_empty():
		return
	var spacing: int = _spacing_before(el_type, str(state["prev_type"]), int(state["line_idx"]))
	if int(state["line_idx"]) > 0 and int(state["line_idx"]) + spacing + 1 > LINES_PER_PAGE:
		_flush_page(state)
		spacing = 0
	state["line_idx"] = int(state["line_idx"]) + spacing
	var scene_num: String = str(el.get("display_scene_number", ""))
	for l_idx: int in range(wrapped.size()):
		if int(state["line_idx"]) >= LINES_PER_PAGE:
			_flush_page(state)
		var line_txt: String = wrapped[l_idx]
		var y_pt: float = line_index_to_y(int(state["line_idx"]))
		var font_name: String = _font_for_element(el_type)
		var gray: float = GRAY_MUTED if (el_type == "note" or el_type == "synopsis") else GRAY_BLACK
		var x_pt: float = X_ACTION_PT
		if el_type == "transition":
			x_pt = maxf(MARGIN_LEFT_PT, CONTENT_RIGHT_PT - float(line_txt.length()) * CHAR_WIDTH_PT)
		elif el_type == "centered":
			var w_pt: float = float(line_txt.length()) * CHAR_WIDTH_PT
			x_pt = MARGIN_LEFT_PT + maxf(0.0, (CONTENT_WIDTH_PT - w_pt) * 0.5)
		_add_item(state, line_txt, x_pt, y_pt, font_name, gray, el_type)
		if l_idx == 0 and el_type == "scene_heading" and not scene_num.is_empty():
			_add_item(
				state, scene_num, X_SCENE_NUM_LEFT_PT, y_pt,
				"bold", GRAY_BLACK, "scene_number_left"
			)
			_add_item(
				state, scene_num, X_SCENE_NUM_RIGHT_PT, y_pt,
				"bold", GRAY_BLACK, "scene_number_right"
			)
		state["line_idx"] = int(state["line_idx"]) + 1
	state["prev_type"] = el_type


## Places a dialogue group, preventing orphan cues and splitting across pages with (MORE)/(CONT'D).
static func _place_dialogue_group(
	state: Dictionary,
	dlg_el: Dictionary,
	el_idx: int = -1
) -> void:
	var char_name: String = str(dlg_el.get("character", "")).strip_edges()
	var entries: Array[Dictionary] = _get_flattened_dialogue_lines(state, el_idx, dlg_el)
	if entries.is_empty():
		return
	var spacing: int = _spacing_before(
		"dialogue_group", str(state["prev_type"]), int(state["line_idx"])
	)
	var min_start: int = _min_dialogue_lines_from_entries(entries)
	if int(state["line_idx"]) > 0 and int(state["line_idx"]) + spacing + min_start > LINES_PER_PAGE:
		_flush_page(state)
		spacing = 0
	state["line_idx"] = int(state["line_idx"]) + spacing
	var remaining: Array[Dictionary] = entries
	var contd_cue: String = _format_contd_cue(char_name)
	var guard: int = 0
	while not remaining.is_empty() and guard < 64:
		guard += 1
		var avail: int = LINES_PER_PAGE - int(state["line_idx"])
		if remaining.size() <= avail:
			_emit_dialogue_entries(state, remaining)
			break
		var split_at: int = _find_dialogue_split(remaining, avail)
		if split_at <= 0:
			if int(state["line_idx"]) > 0:
				_flush_page(state)
				continue
			split_at = maxi(1, avail - 1)
		var first_part: Array[Dictionary] = remaining.slice(0, split_at)
		var rest_part: Array[Dictionary] = remaining.slice(split_at)
		_emit_dialogue_entries(state, first_part)
		var more_y: float = line_index_to_y(int(state["line_idx"]))
		_add_item(state, "(MORE)", X_CHARACTER_PT, more_y, "regular", GRAY_BLACK, "more")
		state["line_idx"] = int(state["line_idx"]) + 1
		_flush_page(state)
		var next_remaining: Array[Dictionary] = [{
			"kind": "character",
			"text": contd_cue,
			"x": X_CHARACTER_PT,
			"font": "regular",
			"gray": GRAY_BLACK
		}]
		for rem_item: Dictionary in rest_part:
			next_remaining.append(rem_item)
		remaining = next_remaining
	state["prev_type"] = "dialogue_group"


## Places a Fountain dual-dialogue pair (`^`) side by side in two columns.
static func _place_dual_dialogue(state: Dictionary, dual_el: Dictionary) -> void:
	var left_el: Dictionary = dual_el.get("left", {})
	var right_el: Dictionary = dual_el.get("right", {})
	var left_lines: Array[Dictionary] = _flatten_dual_column(left_el, true)
	var right_lines: Array[Dictionary] = _flatten_dual_column(right_el, false)
	var max_rows: int = maxi(left_lines.size(), right_lines.size())
	if max_rows == 0:
		return
	var spacing: int = _spacing_before(
		"dual_dialogue", str(state["prev_type"]), int(state["line_idx"])
	)
	if int(state["line_idx"]) > 0 and int(state["line_idx"]) + spacing + max_rows > LINES_PER_PAGE:
		_flush_page(state)
		spacing = 0
	state["line_idx"] = int(state["line_idx"]) + spacing
	for row: int in range(max_rows):
		if int(state["line_idx"]) >= LINES_PER_PAGE:
			_flush_page(state)
		var y_pt: float = line_index_to_y(int(state["line_idx"]))
		if row < left_lines.size():
			var l_item: Dictionary = left_lines[row]
			_add_item(
				state, str(l_item["text"]), float(l_item["x"]), y_pt,
				str(l_item["font"]), float(l_item["gray"]), str(l_item["kind"])
			)
		if row < right_lines.size():
			var r_item: Dictionary = right_lines[row]
			_add_item(
				state, str(r_item["text"]), float(r_item["x"]), y_pt,
				str(r_item["font"]), float(r_item["gray"]), str(r_item["kind"])
			)
		state["line_idx"] = int(state["line_idx"]) + 1
	state["prev_type"] = "dual_dialogue"


## Measures total row height of a dual dialogue block.
static func _measure_dual_dialogue(dual_el: Dictionary) -> int:
	var left_n: int = _flatten_dual_column(dual_el.get("left", {}), true).size()
	var right_n: int = _flatten_dual_column(dual_el.get("right", {}), false).size()
	return maxi(1, maxi(left_n, right_n))


## Computes a safe split index in `entries` leaving room for `(MORE)` and avoiding orphan cues.
static func _find_dialogue_split(entries: Array[Dictionary], avail: int) -> int:
	var max_content: int = avail - 1
	if max_content < 2:
		return 0
	var split_at: int = mini(max_content, entries.size() - 1)
	while split_at > 0:
		var last_kind: String = str(entries[split_at - 1].get("kind", ""))
		if last_kind == "parenthetical" or last_kind == "character":
			split_at -= 1
		else:
			break
	var has_dlg: bool = false
	for i: int in range(split_at):
		if str(entries[i].get("kind", "")) == "dialogue":
			has_dlg = true
			break
	return split_at if has_dlg else 0


## Emits flattened dialogue entries onto the current page.
static func _emit_dialogue_entries(state: Dictionary, entries: Array[Dictionary]) -> void:
	for item: Dictionary in entries:
		var y_pt: float = line_index_to_y(int(state["line_idx"]))
		_add_item(
			state, str(item["text"]), float(item["x"]), y_pt,
			str(item["font"]), float(item["gray"]), str(item["kind"])
		)
		state["line_idx"] = int(state["line_idx"]) + 1


## Flattens a single-column dialogue group into wrapped line entries with X positions.
static func _flatten_dialogue_lines(dlg_el: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var char_name: String = str(dlg_el.get("character", "")).strip_edges()
	for c_line: String in wrap_text(char_name, MAX_CHARACTER_CHARS):
		out.append({
			"kind": "character", "text": c_line, "x": X_CHARACTER_PT,
			"font": "regular", "gray": GRAY_BLACK
		})
	var parts_var: Variant = dlg_el.get("parts")
	if parts_var is Array:
		for p_var: Variant in (parts_var as Array):
			if not (p_var is Dictionary):
				continue
			var part: Dictionary = p_var
			var p_kind: String = str(part.get("kind", "dialogue"))
			var p_text: String = str(part.get("text", ""))
			var is_paren: bool = p_kind == "parenthetical"
			var max_w: int = MAX_PAREN_CHARS if is_paren else MAX_DIALOGUE_CHARS
			var x_pt: float = X_PAREN_PT if is_paren else X_DIALOGUE_PT
			for w_line: String in wrap_text(p_text, max_w):
				out.append({
					"kind": p_kind, "text": w_line, "x": x_pt,
					"font": "regular", "gray": GRAY_BLACK
				})
	return out


## Flattens one side of a dual-dialogue pair into wrapped column entries.
static func _flatten_dual_column(dlg_el: Dictionary, is_left: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var x_char: float = X_DUAL_LEFT_CHAR_PT if is_left else X_DUAL_RIGHT_CHAR_PT
	var x_paren: float = X_DUAL_LEFT_PAREN_PT if is_left else X_DUAL_RIGHT_PAREN_PT
	var x_dlg: float = X_DUAL_LEFT_DLG_PT if is_left else X_DUAL_RIGHT_DLG_PT
	var char_name: String = str(dlg_el.get("character", "")).strip_edges()
	for c_line: String in wrap_text(char_name, DUAL_CHAR_CHARS):
		out.append({
			"kind": "dual_character", "text": c_line, "x": x_char,
			"font": "regular", "gray": GRAY_BLACK
		})
	var parts_var: Variant = dlg_el.get("parts")
	if parts_var is Array:
		for p_var: Variant in (parts_var as Array):
			if not (p_var is Dictionary):
				continue
			var part: Dictionary = p_var
			var p_kind: String = str(part.get("kind", "dialogue"))
			var is_paren: bool = p_kind == "parenthetical"
			var max_w: int = DUAL_PAREN_CHARS if is_paren else DUAL_DLG_CHARS
			var x_pt: float = x_paren if is_paren else x_dlg
			var out_kind: String = "dual_parenthetical" if is_paren else "dual_dialogue"
			for w_line: String in wrap_text(str(part.get("text", "")), max_w):
				out.append({
					"kind": out_kind, "text": w_line, "x": x_pt,
					"font": "regular", "gray": GRAY_BLACK
				})
	return out


## Builds the unnumbered title page dictionary.
static func _build_title_page(tp: Dictionary) -> Dictionary:
	var items: Array[Dictionary] = []
	var title: String = str(tp.get("title", "UNTITLED")).strip_edges()
	if title.is_empty():
		title = "UNTITLED"
	var credit: String = str(tp.get("credit", "Written by")).strip_edges()
	var author: String = str(tp.get("author", "")).strip_edges()
	var draft_date: String = str(tp.get("draft_date", "")).strip_edges()
	var title_lines: Array[String] = wrap_text(title.to_upper(), MAX_TITLE_CHARS)
	var cur_y: float = 540.0
	for t_line: String in title_lines:
		var tw: float = float(t_line.length()) * CHAR_WIDTH_PT
		var tx: float = MARGIN_LEFT_PT + maxf(0.0, (CONTENT_WIDTH_PT - tw) * 0.5)
		items.append({
			"text": t_line, "x": tx, "y": cur_y, "font": "bold",
			"size": FONT_SIZE_PT, "gray": GRAY_BLACK, "kind": "title_page"
		})
		cur_y -= LINE_HEIGHT_PT
	if not author.is_empty():
		cur_y -= LINE_HEIGHT_PT * 2.0
		if not credit.is_empty():
			var cw: float = float(credit.length()) * CHAR_WIDTH_PT
			var cx: float = MARGIN_LEFT_PT + maxf(0.0, (CONTENT_WIDTH_PT - cw) * 0.5)
			items.append({
				"text": credit, "x": cx, "y": cur_y, "font": "regular",
				"size": FONT_SIZE_PT, "gray": GRAY_BLACK, "kind": "title_page"
			})
			cur_y -= LINE_HEIGHT_PT * 2.0
		for a_line: String in wrap_text(author, MAX_TITLE_CHARS):
			var aw: float = float(a_line.length()) * CHAR_WIDTH_PT
			var ax: float = MARGIN_LEFT_PT + maxf(0.0, (CONTENT_WIDTH_PT - aw) * 0.5)
			items.append({
				"text": a_line, "x": ax, "y": cur_y, "font": "regular",
				"size": FONT_SIZE_PT, "gray": GRAY_BLACK, "kind": "title_page"
			})
			cur_y -= LINE_HEIGHT_PT
	if not draft_date.is_empty():
		items.append({
			"text": draft_date, "x": MARGIN_LEFT_PT, "y": 108.0, "font": "regular",
			"size": FONT_SIZE_PT, "gray": GRAY_BLACK, "kind": "title_page"
		})
	return {
		"page_number": 0,
		"is_title_page": true,
		"show_page_number": false,
		"items": items
	}


## Assigns explicit `#1#` or sequential auto-numbered scene numbers when enabled.
static func _assign_scene_numbers(
	elements: Array[Dictionary],
	include_scene_numbers: bool
) -> Array[Dictionary]:
	if not include_scene_numbers:
		return elements
	var out: Array[Dictionary] = []
	out.resize(elements.size())
	var auto_num: int = 1
	for i: int in range(elements.size()):
		var el: Dictionary = elements[i]
		if str(el.get("type", "")) == "scene_heading":
			var copy_el: Dictionary = el.duplicate(false)
			var explicit: String = str(copy_el.get("scene_number", "")).strip_edges()
			if not explicit.is_empty():
				copy_el["display_scene_number"] = explicit
				if explicit.is_valid_int():
					auto_num = maxi(auto_num, explicit.to_int() + 1)
			else:
				copy_el["display_scene_number"] = str(auto_num)
				auto_num += 1
			out[i] = copy_el
		else:
			out[i] = el
	return out


## Finalizes the current script page, attaching top-right page number on page 2 onward.
static func _flush_page(state: Dictionary) -> void:
	var page_num: int = int(state["page_num"])
	var show_num: bool = page_num >= 2
	var items: Array[Dictionary] = state["items"]
	if show_num:
		var num_str: String = "%d." % page_num
		var nx: float = CONTENT_RIGHT_PT - float(num_str.length()) * CHAR_WIDTH_PT
		items.append({
			"text": num_str, "x": nx, "y": Y_PAGE_NUM_PT, "font": "regular",
			"size": FONT_SIZE_PT, "gray": GRAY_BLACK, "kind": "page_number"
		})
	var pages: Array[Dictionary] = state["pages"]
	pages.append({
		"page_number": page_num,
		"is_title_page": false,
		"show_page_number": show_num,
		"items": items
	})
	state["page_num"] = page_num + 1
	state["line_idx"] = 0
	state["items"] = _make_empty_items()
	state["prev_type"] = ""


## Appends a single positioned text item to the active page state.
static func _add_item(
	state: Dictionary,
	text: String,
	x_pt: float,
	y_pt: float,
	font_name: String,
	gray: float,
	kind: String
) -> void:
	var items: Array[Dictionary] = state["items"]
	items.append({
		"text": text,
		"x": x_pt,
		"y": y_pt,
		"font": font_name,
		"size": FONT_SIZE_PT,
		"gray": gray,
		"kind": kind
	})


## Consumes a character cue and its following parenthetical/dialogue lines.
static func _consume_dialogue_group(
	lines: PackedStringArray,
	start_idx: int,
	include_notes: bool
) -> Dictionary:
	var raw_cue: String = lines[start_idx].strip_edges()
	var is_dual: bool = raw_cue.ends_with("^")
	var clean_cue: String = raw_cue.trim_prefix("@").trim_suffix("^").strip_edges()
	var parts: Array[Dictionary] = []
	var idx: int = start_idx + 1
	var count: int = lines.size()
	while idx < count:
		var trimmed: String = lines[idx].strip_edges()
		if trimmed.is_empty():
			break
		if _is_page_break(trimmed) or _is_seq_line(trimmed) or _is_scene_heading_line(trimmed):
			break
		if _is_full_note_line(trimmed):
			if include_notes:
				parts.append({"kind": "dialogue", "text": trimmed})
			idx += 1
			continue
		if _is_synopsis_line(trimmed):
			idx += 1
			continue
		if trimmed.begins_with("(") and trimmed.ends_with(")") and trimmed.length() >= 2:
			parts.append({"kind": "parenthetical", "text": trimmed})
		else:
			var dlg_txt: String = _filter_inline_notes(trimmed, include_notes)
			if not dlg_txt.is_empty():
				parts.append({"kind": "dialogue", "text": dlg_txt})
		idx += 1
	return {
		"next_idx": idx,
		"element": {
			"type": "dialogue_group",
			"character": clean_cue,
			"is_dual": is_dual,
			"parts": parts
		}
	}


## Extracts display text and optional `#1#` explicit scene number from a scene heading line.
static func _parse_scene_heading(trimmed: String) -> Dictionary:
	var work: String = trimmed
	if work.begins_with(".") and not work.begins_with(".."):
		work = work.substr(1).strip_edges()
	var scene_num: String = ""
	if work.ends_with("#"):
		var prev_hash: int = work.rfind("#", work.length() - 2)
		if prev_hash >= 0:
			var candidate: String = work.substr(prev_hash + 1, work.length() - prev_hash - 2).strip_edges()
			if not candidate.is_empty() and candidate.length() <= 16:
				scene_num = candidate
				work = work.substr(0, prev_hash).strip_edges()
	return {"text": work.to_upper(), "scene_number": scene_num}


## Strips inline `[[notes]]` when `include_notes` is false.
static func _filter_inline_notes(text: String, include_notes: bool) -> String:
	if include_notes or not text.contains("[["):
		return text
	var out: String = ""
	var idx: int = 0
	var length: int = text.length()
	while idx < length:
		var open_pos: int = text.find("[[", idx)
		if open_pos < 0:
			out += text.substr(idx)
			break
		out += text.substr(idx, open_pos - idx)
		var close_pos: int = text.find("]]", open_pos + 2)
		if close_pos < 0:
			out += text.substr(open_pos)
			break
		idx = close_pos + 2
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()


## Formats a continued character cue without duplicating `(CONT'D)`.
static func _format_contd_cue(char_name: String) -> String:
	var up: String = char_name.to_upper()
	if up.ends_with("(CONT'D)") or up.ends_with("(CONT’D)"):
		return char_name
	return "%s (CONT'D)" % char_name


## Hard-wraps a single long token that exceeds `limit` characters.
static func _append_hard_wrapped(lines: Array[String], word: String, limit: int) -> void:
	var pos: int = 0
	var total: int = word.length()
	while pos < total:
		lines.append(word.substr(pos, mini(limit, total - pos)))
		pos += limit


## Returns the font style name for a non-dialogue element type.
static func _font_for_element(el_type: String) -> String:
	if el_type == "scene_heading" or el_type == "chapter_heading" or el_type == "seq_heading":
		return "bold"
	if el_type == "note" or el_type == "synopsis":
		return "italic"
	return "regular"


## Returns true if the previous element can pair with a `^` dual dialogue block.
static func _can_merge_dual(elements: Array[Dictionary]) -> bool:
	if elements.is_empty():
		return false
	return str(elements[elements.size() - 1].get("type", "")) == "dialogue_group"


## Returns a freshly typed empty items array.
static func _make_empty_items() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	return arr


## Extracts raw script text from `beat_scripts[key]`.
static func _get_script_text(beat_scripts: Dictionary, key: String) -> String:
	var entry_var: Variant = beat_scripts.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		return str(entry.get("fountain", entry.get("text", ""))).strip_edges()
	if entry_var != null:
		return str(entry_var).strip_edges()
	return ""


## Returns true if `trimmed` is a Fountain `===` page break (3+ `=` characters only).
static func _is_page_break(trimmed: String) -> bool:
	if trimmed.length() < 3:
		return false
	for i: int in range(trimmed.length()):
		if trimmed.substr(i, 1) != "=":
			return false
	return true


## Returns true if `trimmed` is a Fountain `=` synopsis line (excluding `===` page breaks).
static func _is_synopsis_line(trimmed: String) -> bool:
	return trimmed.begins_with("=") and not _is_page_break(trimmed)


## Returns true if `trimmed` is a standalone `[[note]]` line.
static func _is_full_note_line(trimmed: String) -> bool:
	return trimmed.begins_with("[[") and trimmed.ends_with("]]") and trimmed.length() >= 4


## Returns true if `trimmed` is a `SEQ.` heading line.
static func _is_seq_line(trimmed: String) -> bool:
	return trimmed.to_upper().begins_with("SEQ.")


## Returns true if `trimmed` is a Fountain scene heading (EN or RU prefixes, or forced `.`).
static func _is_scene_heading_line(trimmed: String) -> bool:
	var up: String = trimmed.to_upper()
	if (
		up.begins_with("INT.") or up.begins_with("EXT.") or up.begins_with("INT./EXT.")
		or up.begins_with("INT/EXT") or up.begins_with("I/E.") or up.begins_with("I/E ")
		or up.begins_with("ИНТ.") or up.begins_with("НАТ.") or up.begins_with("ИНТ./НАТ.")
	):
		return true
	return trimmed.begins_with(".") and not trimmed.begins_with("..") and trimmed.length() > 1


## Returns true if `trimmed` is a centered Fountain line (`>text<`).
static func _is_centered_line(trimmed: String) -> bool:
	return trimmed.begins_with(">") and trimmed.ends_with("<") and trimmed.length() > 2


## Returns true if `trimmed` is a Fountain transition line.
static func _is_transition_line(trimmed: String) -> bool:
	if trimmed.begins_with(">") and not trimmed.ends_with("<"):
		return true
	return trimmed.ends_with("TO:") and trimmed == trimmed.to_upper()


## Returns true if `trimmed` is a Fountain character cue line (supports Latin and Cyrillic).
static func _is_character_cue_line(trimmed: String, prev_blank: bool) -> bool:
	var disqualified: bool = (
		not prev_blank or trimmed.length() > 48
		or _is_seq_line(trimmed) or _is_scene_heading_line(trimmed) or _is_transition_line(trimmed)
		or trimmed.begins_with("=") or trimmed.begins_with("[[") or trimmed.begins_with("#")
		or trimmed.begins_with("(") or trimmed.begins_with(">")
	)
	if disqualified:
		return false
	if trimmed.begins_with("@"):
		return trimmed.length() > 1
	var stripped: String = trimmed.trim_suffix("^").strip_edges()
	var has_letter: bool = false
	for i: int in range(stripped.length()):
		var ch: String = stripped.substr(i, 1)
		if ch != ch.to_upper():
			return false
		if ch != ch.to_lower():
			has_letter = true
	return has_letter
