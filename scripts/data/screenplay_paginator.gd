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

## Lazy cached ScreenplayModel script reference (avoids cyclic preload with ScreenplayModel).
static var _screenplay_model_cls: GDScript = null
static var _screenplay_model_cls_mutex: Mutex = Mutex.new()


## Returns the cached `ScreenplayModel` GDScript without introducing a compile-time preload cycle.
static func _get_screenplay_model_cls() -> GDScript:
	_screenplay_model_cls_mutex.lock()
	var cached: GDScript = _screenplay_model_cls
	_screenplay_model_cls_mutex.unlock()
	if cached != null:
		return cached
	var loaded: GDScript = ResourceLoader.load(
		"res://scripts/data/screenplay_model.gd"
	) as GDScript
	_screenplay_model_cls_mutex.lock()
	if _screenplay_model_cls == null and loaded != null:
		_screenplay_model_cls = loaded
	var result: GDScript = _screenplay_model_cls
	_screenplay_model_cls_mutex.unlock()
	return result


## Clears the cached `ScreenplayModel` script reference (useful for concurrency tests).
static func clear_screenplay_model_cache() -> void:
	_screenplay_model_cls_mutex.lock()
	_screenplay_model_cls = null
	_screenplay_model_cls_mutex.unlock()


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


## Parses Fountain text into screenplay elements via `ScreenplayModel.parse_fountain_ast`.
static func parse_fountain_elements(
	fountain_text: String,
	options: Dictionary = {}
) -> Array[Dictionary]:
	var opts: Dictionary = normalize_options(options)
	var include_notes: bool = bool(opts.get("include_notes", false))
	var include_synopses: bool = bool(opts.get("include_synopses", false))
	var include_seq: bool = bool(opts.get("include_seq_headings", true))
	var model_cls: GDScript = _get_screenplay_model_cls()
	var tokens: Array[Dictionary] = (
		model_cls.call(&"parse_fountain_ast", fountain_text) if model_cls != null else []
	)
	var elements: Array[Dictionary] = []
	var cur_dlg: Dictionary = {}
	for tok: Dictionary in tokens:
		var ttype: String = str(tok.get("type", "action"))
		var text: String = str(tok.get("text", ""))
		match ttype:
			"boneyard", "section":
				continue
			"blank":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
			"page_break":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				elements.append({"type": "page_break", "text": ""})
			"synopsis":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				if include_synopses and not text.is_empty():
					elements.append({"type": "synopsis", "text": text})
			"note":
				var note_txt: String = "[[%s]]" % text
				if not cur_dlg.is_empty():
					if include_notes:
						(cur_dlg["parts"] as Array).append({"kind": "dialogue", "text": note_txt})
				elif include_notes:
					elements.append({"type": "note", "text": note_txt})
			"seq_heading":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				if include_seq and not text.is_empty():
					elements.append({"type": "seq_heading", "text": text})
			"scene_heading":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				var sh_filtered: String = _filter_inline_notes(text, include_notes)
				if not sh_filtered.is_empty():
					var sh: Dictionary = _parse_scene_heading(sh_filtered)
					var sh_text: String = str(sh.get("text", ""))
					if not sh_text.is_empty():
						elements.append({
							"type": "scene_heading",
							"text": sh_text,
							"scene_number": str(sh.get("scene_number", ""))
						})
			"centered":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				var center_txt: String = _filter_inline_notes(text, include_notes)
				if not center_txt.is_empty():
					elements.append({"type": "centered", "text": center_txt})
			"transition":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				var tr_txt: String = _filter_inline_notes(text, include_notes)
				if not tr_txt.is_empty():
					elements.append({"type": "transition", "text": tr_txt.to_upper()})
			"lyric":
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				var lyric_txt: String = _filter_inline_notes(text, include_notes)
				if not lyric_txt.is_empty():
					elements.append({"type": "lyric", "text": lyric_txt})
			"character":
				_flush_dialogue_group(elements, cur_dlg)
				var char_txt: String = _filter_inline_notes(text, include_notes)
				if char_txt.is_empty():
					cur_dlg = {}
				else:
					cur_dlg = {
						"type": "dialogue_group",
						"character": char_txt,
						"is_dual": bool(tok.get("dual", false)),
						"parts": []
					}
			"parenthetical":
				var p_txt: String = _filter_inline_notes(text, include_notes)
				if p_txt.begins_with("(") and p_txt.ends_with(")"):
					var p_inner: String = p_txt.substr(1, p_txt.length() - 2).strip_edges()
					p_txt = "" if p_inner.is_empty() else "(%s)" % p_inner
				if not cur_dlg.is_empty():
					if not p_txt.is_empty():
						(cur_dlg["parts"] as Array).append({"kind": "parenthetical", "text": p_txt})
				elif not p_txt.is_empty():
					elements.append({"type": "action", "text": p_txt})
			"dialogue":
				var dlg_txt: String = _filter_inline_notes(text, include_notes)
				if not cur_dlg.is_empty():
					if not dlg_txt.is_empty():
						(cur_dlg["parts"] as Array).append({"kind": "dialogue", "text": dlg_txt})
				elif not dlg_txt.is_empty():
					elements.append({"type": "action", "text": dlg_txt})
			_:
				_flush_dialogue_group(elements, cur_dlg)
				cur_dlg = {}
				var act_txt: String = _filter_inline_notes(text, include_notes)
				if not act_txt.is_empty():
					elements.append({"type": "action", "text": act_txt})
	_flush_dialogue_group(elements, cur_dlg)
	return elements


## Appends a completed dialogue group to `elements`, merging `^` cues into `dual_dialogue`.
static func _flush_dialogue_group(elements: Array[Dictionary], cur_dlg: Dictionary) -> void:
	if cur_dlg.is_empty():
		return
	if bool(cur_dlg.get("is_dual", false)) and _can_merge_dual(elements):
		var left_el: Dictionary = elements.pop_back()
		elements.append({
			"type": "dual_dialogue",
			"left": left_el,
			"right": cur_dlg
		})
	else:
		elements.append(cur_dlg)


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
		var unified_body: String = ""
		if beat.has("unified_body"):
			unified_body = str(beat.get("unified_body", "")).strip_edges()
		else:
			var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
			var script_body: String = _get_script_text(beat_scripts, skey)
			var fallback_synopsis: String = str(beat.get("synopsis", "")).strip_edges()
			var fallback_notes: String = str(beat.get("notes", "")).strip_edges()
			var fallback_body: String = (
				fallback_synopsis if not fallback_synopsis.is_empty() else fallback_notes
			)
			unified_body = script_body if not script_body.is_empty() else fallback_body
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
		for tp_page: Dictionary in _build_title_pages(title_page):
			pages.append(tp_page)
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


## Wraps styled runs `{text, bold, italic, underline}` by visible character count at word bounds.
static func wrap_styled_runs(runs: Array[Dictionary], max_chars: int) -> Array[Array]:
	var limit: int = maxi(4, max_chars)
	var words: Array[Dictionary] = _split_runs_into_words(runs)
	if words.is_empty():
		return []
	var lines: Array[Array] = []
	var cur_runs: Array[Dictionary] = []
	var cur_len: int = 0
	for word: Dictionary in words:
		var w_len: int = int(word["len"])
		var w_runs: Array[Dictionary] = word["runs"]
		if cur_len == 0:
			if w_len <= limit:
				_append_runs(cur_runs, w_runs)
				cur_len = w_len
			else:
				var hard: Array[Array] = _hard_wrap_word_runs(w_runs, limit)
				for h_i: int in range(hard.size() - 1):
					lines.append(hard[h_i])
				cur_runs = hard[hard.size() - 1]
				cur_len = _visible_runs_length(cur_runs)
		elif cur_len + 1 + w_len <= limit:
			var sp: Dictionary = word["space_style"]
			_push_merged_run(
				cur_runs, " ", bool(sp["bold"]), bool(sp["italic"]), bool(sp["underline"])
			)
			_append_runs(cur_runs, w_runs)
			cur_len += 1 + w_len
		else:
			lines.append(cur_runs)
			cur_runs = []
			if w_len <= limit:
				_append_runs(cur_runs, w_runs)
				cur_len = w_len
			else:
				var hard_next: Array[Array] = _hard_wrap_word_runs(w_runs, limit)
				for h_i: int in range(hard_next.size() - 1):
					lines.append(hard_next[h_i])
				cur_runs = hard_next[hard_next.size() - 1]
				cur_len = _visible_runs_length(cur_runs)
	if not cur_runs.is_empty():
		lines.append(cur_runs)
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
		var h_lines: int = maxi(
			1,
			_wrap_element_lines(
				str(h_el.get("text", "")), MAX_ACTION_CHARS, _font_for_element(h_type)
			).size()
		)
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
	var font_name: String = _font_for_element(el_type)
	var wrapped: Array[Dictionary] = _wrap_element_lines(raw_text, MAX_ACTION_CHARS, font_name)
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
		var line_entry: Dictionary = wrapped[l_idx]
		var line_txt: String = str(line_entry["text"])
		var line_runs: Array = line_entry["runs"]
		var y_pt: float = line_index_to_y(int(state["line_idx"]))
		var gray: float = GRAY_MUTED if (el_type == "note" or el_type == "synopsis") else GRAY_BLACK
		var x_pt: float = X_ACTION_PT
		if el_type == "transition":
			x_pt = maxf(MARGIN_LEFT_PT, CONTENT_RIGHT_PT - float(line_txt.length()) * CHAR_WIDTH_PT)
		elif el_type == "centered":
			var w_pt: float = float(line_txt.length()) * CHAR_WIDTH_PT
			x_pt = MARGIN_LEFT_PT + maxf(0.0, (CONTENT_WIDTH_PT - w_pt) * 0.5)
		_add_item(state, line_txt, x_pt, y_pt, font_name, gray, el_type, line_runs)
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
	var contd_lines: Array[String] = wrap_text(contd_cue, MAX_CHARACTER_CHARS)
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
		var next_remaining: Array[Dictionary] = []
		for c_line: String in contd_lines:
			next_remaining.append({
				"kind": "character",
				"text": c_line,
				"x": X_CHARACTER_PT,
				"font": "regular",
				"gray": GRAY_BLACK
			})
		for rem_item: Dictionary in rest_part:
			next_remaining.append(rem_item)
		remaining = next_remaining
	state["prev_type"] = "dialogue_group"


## Places a dual-dialogue pair (`^`) side by side, splitting tall blocks with (MORE)/(CONT'D).
static func _place_dual_dialogue(state: Dictionary, dual_el: Dictionary) -> void:
	var left_el: Dictionary = dual_el.get("left", {})
	var right_el: Dictionary = dual_el.get("right", {})
	var left_rem: Array[Dictionary] = _flatten_dual_column(left_el, true)
	var right_rem: Array[Dictionary] = _flatten_dual_column(right_el, false)
	var max_rows: int = maxi(left_rem.size(), right_rem.size())
	if max_rows == 0:
		return
	var spacing: int = _spacing_before(
		"dual_dialogue", str(state["prev_type"]), int(state["line_idx"])
	)
	var start_needed: int = max_rows
	if max_rows > LINES_PER_PAGE:
		start_needed = maxi(
			1, maxi(_min_dual_column_lines(left_rem), _min_dual_column_lines(right_rem))
		)
	if int(state["line_idx"]) > 0 and int(state["line_idx"]) + spacing + start_needed > LINES_PER_PAGE:
		_flush_page(state)
		spacing = 0
	state["line_idx"] = int(state["line_idx"]) + spacing
	var left_char: String = str(left_el.get("character", "")).strip_edges()
	var right_char: String = str(right_el.get("character", "")).strip_edges()
	var left_contd: Array[String] = wrap_text(_format_contd_cue(left_char), DUAL_CHAR_CHARS)
	var right_contd: Array[String] = wrap_text(_format_contd_cue(right_char), DUAL_CHAR_CHARS)
	var guard: int = 0
	while (not left_rem.is_empty() or not right_rem.is_empty()) and guard < 64:
		guard += 1
		var avail: int = LINES_PER_PAGE - int(state["line_idx"])
		var cur_max: int = maxi(left_rem.size(), right_rem.size())
		if cur_max <= avail:
			_emit_dual_rows(state, left_rem, right_rem, cur_max)
			break
		var max_content: int = avail - 1
		var left_needs_split: bool = left_rem.size() > max_content
		var right_needs_split: bool = right_rem.size() > max_content
		var left_split: int = (
			_find_dual_column_split(left_rem, avail) if left_needs_split else left_rem.size()
		)
		var right_split: int = (
			_find_dual_column_split(right_rem, avail) if right_needs_split else right_rem.size()
		)
		if (left_needs_split and left_split <= 0) or (right_needs_split and right_split <= 0):
			if int(state["line_idx"]) > 0:
				_flush_page(state)
				continue
			if left_needs_split and left_split <= 0:
				left_split = maxi(1, max_content)
			if right_needs_split and right_split <= 0:
				right_split = maxi(1, max_content)
		var rows_this_page: int = maxi(left_split, right_split)
		_emit_dual_rows(
			state, left_rem.slice(0, left_split), right_rem.slice(0, right_split), rows_this_page
		)
		var more_y: float = line_index_to_y(int(state["line_idx"]))
		if left_needs_split:
			_add_item(
				state, "(MORE)", X_DUAL_LEFT_CHAR_PT, more_y, "regular", GRAY_BLACK, "dual_more"
			)
		if right_needs_split:
			_add_item(
				state, "(MORE)", X_DUAL_RIGHT_CHAR_PT, more_y, "regular", GRAY_BLACK, "dual_more"
			)
		state["line_idx"] = int(state["line_idx"]) + 1
		_flush_page(state)
		left_rem = (
			_prepend_dual_contd(left_contd, X_DUAL_LEFT_CHAR_PT, left_rem.slice(left_split))
			if left_needs_split
			else _make_empty_items()
		)
		right_rem = (
			_prepend_dual_contd(right_contd, X_DUAL_RIGHT_CHAR_PT, right_rem.slice(right_split))
			if right_needs_split
			else _make_empty_items()
		)
	state["prev_type"] = "dual_dialogue"


## Emits `row_count` side-by-side rows from `left_rows` and `right_rows` onto the active page.
static func _emit_dual_rows(
	state: Dictionary,
	left_rows: Array[Dictionary],
	right_rows: Array[Dictionary],
	row_count: int
) -> void:
	for row: int in range(row_count):
		var y_pt: float = line_index_to_y(int(state["line_idx"]))
		if row < left_rows.size():
			var l_item: Dictionary = left_rows[row]
			_add_item(
				state, str(l_item["text"]), float(l_item["x"]), y_pt,
				str(l_item["font"]), float(l_item["gray"]), str(l_item["kind"]),
				l_item.get("runs", []) as Array
			)
		if row < right_rows.size():
			var r_item: Dictionary = right_rows[row]
			_add_item(
				state, str(r_item["text"]), float(r_item["x"]), y_pt,
				str(r_item["font"]), float(r_item["gray"]), str(r_item["kind"]),
				r_item.get("runs", []) as Array
			)
		state["line_idx"] = int(state["line_idx"]) + 1


## Computes minimum start lines for one dual-dialogue column without orphaning cue/parenthetical.
static func _min_dual_column_lines(entries: Array[Dictionary]) -> int:
	if entries.is_empty():
		return 0
	var needed: int = 1
	var found_dialogue: bool = false
	for i: int in range(1, entries.size()):
		needed += 1
		if str(entries[i].get("kind", "")) == "dual_dialogue":
			found_dialogue = true
			break
	if found_dialogue and needed < entries.size():
		return needed + 1
	return entries.size()


## Computes a safe split index for one dual-dialogue column leaving room for `(MORE)`.
static func _find_dual_column_split(entries: Array[Dictionary], avail: int) -> int:
	var max_content: int = avail - 1
	if max_content < 2:
		return 0
	var split_at: int = mini(max_content, entries.size() - 1)
	while split_at > 0:
		var last_kind: String = str(entries[split_at - 1].get("kind", ""))
		if last_kind == "dual_parenthetical" or last_kind == "dual_character":
			split_at -= 1
		else:
			break
	var has_dlg: bool = false
	for i: int in range(split_at):
		if str(entries[i].get("kind", "")) == "dual_dialogue":
			has_dlg = true
			break
	return split_at if has_dlg else 0


## Prepends wrapped `(CONT'D)` cue entries ahead of remaining dual-dialogue column rows.
static func _prepend_dual_contd(
	contd_lines: Array[String],
	x_char: float,
	rest_part: Array[Dictionary]
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c_line: String in contd_lines:
		out.append({
			"kind": "dual_character",
			"text": c_line,
			"x": x_char,
			"font": "regular",
			"gray": GRAY_BLACK,
			"runs": []
		})
	for rem_item: Dictionary in rest_part:
		out.append(rem_item)
	return out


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
			str(item["font"]), float(item["gray"]), str(item["kind"]),
			item.get("runs", []) as Array
		)
		state["line_idx"] = int(state["line_idx"]) + 1


## Flattens a single-column dialogue group into wrapped line entries with X positions.
static func _flatten_dialogue_lines(dlg_el: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var char_name: String = str(dlg_el.get("character", "")).strip_edges()
	for c_line: String in wrap_text(char_name, MAX_CHARACTER_CHARS):
		out.append({
			"kind": "character", "text": c_line, "x": X_CHARACTER_PT,
			"font": "regular", "gray": GRAY_BLACK, "runs": []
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
			for w_entry: Dictionary in _wrap_element_lines(p_text, max_w, "regular"):
				out.append({
					"kind": p_kind, "text": str(w_entry["text"]), "x": x_pt,
					"font": "regular", "gray": GRAY_BLACK, "runs": w_entry["runs"]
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
			"font": "regular", "gray": GRAY_BLACK, "runs": []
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
			for w_entry: Dictionary in _wrap_element_lines(str(part.get("text", "")), max_w, "regular"):
				out.append({
					"kind": out_kind, "text": str(w_entry["text"]), "x": x_pt,
					"font": "regular", "gray": GRAY_BLACK, "runs": w_entry["runs"]
				})
	return out


## Builds the primary unnumbered title page dictionary (first page of `_build_title_pages`).
static func _build_title_page(tp: Dictionary) -> Dictionary:
	return _build_title_pages(tp)[0]


## Builds one or more unnumbered title pages protecting `MARGIN_TOP_PT` and `MARGIN_BOTTOM_PT`.
static func _build_title_pages(tp: Dictionary) -> Array[Dictionary]:
	var upper_rows: Array[Dictionary] = _collect_title_upper_rows(tp)
	var bottom_rows: Array[Dictionary] = _collect_title_bottom_rows(tp)
	var top_y_max: float = PAGE_HEIGHT_PT - MARGIN_TOP_PT - LINE_HEIGHT_PT
	var default_start_y: float = 540.0

	var single_page: Dictionary = _try_layout_single_title_page(
		upper_rows, bottom_rows, default_start_y, top_y_max, 2
	)
	if not single_page.is_empty():
		return [single_page]

	var compact_upper: Array[Dictionary] = _compact_title_rows(upper_rows)
	var compact_page: Dictionary = _try_layout_single_title_page(
		compact_upper, bottom_rows, default_start_y, top_y_max, 1
	)
	if not compact_page.is_empty():
		return [compact_page]

	var all_rows: Array[Dictionary] = []
	for u_row: Dictionary in compact_upper:
		all_rows.append(u_row)
	if not compact_upper.is_empty() and not bottom_rows.is_empty():
		all_rows.append({"blank": true})
	for b_row: Dictionary in bottom_rows:
		all_rows.append(b_row)
	return _paginate_overflow_title_rows(all_rows, top_y_max)


## Collects centered upper title-page rows with gap tiers for optional compaction.
static func _collect_title_upper_rows(tp: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var title: String = str(tp.get("title", "UNTITLED")).strip_edges()
	if title.is_empty():
		title = "UNTITLED"
	var credit: String = str(tp.get("credit", "Written by")).strip_edges()
	var author: String = str(tp.get("author", "")).strip_edges()
	var screenplay_by: String = str(tp.get("screenplay_by", "")).strip_edges()
	var story_by: String = str(tp.get("story_by", "")).strip_edges()
	var based_on: String = str(tp.get("based_on", "")).strip_edges()
	var source: String = str(tp.get("source", "")).strip_edges()

	for t_line: String in wrap_text(title.to_upper(), MAX_TITLE_CHARS):
		rows.append(_make_upper_title_row(t_line, "bold"))
	if not author.is_empty() or (tp.has("credit") and not credit.is_empty()):
		_append_title_gap(rows, 2)
		if not credit.is_empty():
			for c_line: String in wrap_text(credit, MAX_TITLE_CHARS):
				rows.append(_make_upper_title_row(c_line, "regular"))
			_append_title_gap(rows, 1)
		for a_line: String in wrap_text(author, MAX_TITLE_CHARS):
			rows.append(_make_upper_title_row(a_line, "regular"))
	if not screenplay_by.is_empty():
		_append_title_gap(rows, 2)
		rows.append(_make_upper_title_row("Screenplay by", "regular"))
		_append_title_gap(rows, 1)
		for sp_line: String in wrap_text(screenplay_by, MAX_TITLE_CHARS):
			rows.append(_make_upper_title_row(sp_line, "regular"))
	if not story_by.is_empty():
		_append_title_gap(rows, 2)
		rows.append(_make_upper_title_row("Story by", "regular"))
		_append_title_gap(rows, 1)
		for st_line: String in wrap_text(story_by, MAX_TITLE_CHARS):
			rows.append(_make_upper_title_row(st_line, "regular"))
	if not based_on.is_empty():
		_append_title_gap(rows, 2)
		var based_txt: String = (
			based_on if based_on.to_lower().begins_with("based on")
			else "Based on %s" % based_on
		)
		for b_line: String in wrap_text(based_txt, MAX_TITLE_CHARS):
			rows.append(_make_upper_title_row(b_line, "regular"))
	if not source.is_empty():
		_append_title_gap(rows, 2)
		for s_line: String in wrap_text(source, MAX_TITLE_CHARS):
			rows.append(_make_upper_title_row(s_line, "regular"))
	return rows


## Creates a centered upper title-page row descriptor.
static func _make_upper_title_row(text: String, font_name: String) -> Dictionary:
	return {
		"blank": false,
		"centered": true,
		"text": text,
		"font": font_name,
		"gray": GRAY_BLACK
	}


## Collects left-aligned lower title-page metadata rows.
static func _collect_title_bottom_rows(tp: Dictionary) -> Array[Dictionary]:
	var draft_date: String = str(tp.get("draft_date", "")).strip_edges()
	var contact: String = str(tp.get("contact", "")).strip_edges()
	var copyright_s: String = str(tp.get("copyright", "")).strip_edges()
	var notes_s: String = str(tp.get("notes", "")).strip_edges()
	var bottom_rows: Array[Dictionary] = []
	var bottom_fields: Array[Array] = [
		[draft_date, "regular", GRAY_BLACK],
		[contact, "regular", GRAY_BLACK],
		[copyright_s, "regular", GRAY_BLACK],
		[notes_s, "italic", GRAY_MUTED]
	]
	for f_spec: Array in bottom_fields:
		var val: String = str(f_spec[0])
		if val.is_empty():
			continue
		if not bottom_rows.is_empty():
			bottom_rows.append({"blank": true, "gap_tier": 1})
		var f_font: String = str(f_spec[1])
		var f_gray: float = float(f_spec[2])
		for raw_sub: String in val.replace("\r\n", "\n").replace("\r", "\n").split("\n"):
			for w_line: String in wrap_text(raw_sub, MAX_ACTION_CHARS):
				bottom_rows.append({
					"blank": false, "centered": false, "text": w_line, "font": f_font, "gray": f_gray
				})
	return bottom_rows


## Appends `count` blank separator rows tagged with gap tiers (`1` mandatory, `2` compactable).
static func _append_title_gap(rows: Array[Dictionary], count: int) -> void:
	for i: int in range(count):
		rows.append({"blank": true, "gap_tier": 1 if i == 0 else 2})


## Compacts 2-line inter-section gaps in `rows` down to 1-line gaps when space is tight.
static func _compact_title_rows(rows: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in rows:
		if bool(row.get("blank", false)) and int(row.get("gap_tier", 1)) >= 2:
			continue
		out.append(row)
	return out


## Attempts to place upper and bottom title blocks on one page within page margins.
static func _try_layout_single_title_page(
	upper_rows: Array[Dictionary],
	bottom_rows: Array[Dictionary],
	default_start_y: float,
	top_y_max: float,
	inter_gap_lines: int
) -> Dictionary:
	var u_count: int = upper_rows.size()
	var b_count: int = bottom_rows.size()
	var bottom_top_y: float = 0.0
	var needed_start_y: float = MARGIN_BOTTOM_PT + float(maxi(0, u_count - 1)) * LINE_HEIGHT_PT
	if b_count > 0:
		bottom_top_y = maxf(
			108.0, MARGIN_BOTTOM_PT + float(b_count - 1) * LINE_HEIGHT_PT
		)
		var min_upper_bottom_y: float = bottom_top_y + float(inter_gap_lines + 1) * LINE_HEIGHT_PT
		needed_start_y = maxf(
			needed_start_y, min_upper_bottom_y + float(maxi(0, u_count - 1)) * LINE_HEIGHT_PT
		)
	if needed_start_y > top_y_max + 0.01:
		return {}
	var start_y: float = maxf(default_start_y, needed_start_y)
	var items: Array[Dictionary] = []
	for u_i: int in range(u_count):
		var u_row: Dictionary = upper_rows[u_i]
		if bool(u_row.get("blank", false)):
			continue
		var y_pt: float = start_y - float(u_i) * LINE_HEIGHT_PT
		items.append(_make_title_row_item(u_row, y_pt))
	if b_count > 0:
		for b_i: int in range(b_count):
			var b_row: Dictionary = bottom_rows[b_i]
			if bool(b_row.get("blank", false)):
				continue
			var y_pt: float = bottom_top_y - float(b_i) * LINE_HEIGHT_PT
			items.append(_make_title_row_item(b_row, y_pt))
	return _make_title_page_dict(items)


## Paginates overflowing title-page rows across unnumbered title pages within page margins.
static func _paginate_overflow_title_rows(
	rows: Array[Dictionary],
	top_y_max: float
) -> Array[Dictionary]:
	var pages: Array[Dictionary] = []
	var cur_items: Array[Dictionary] = []
	var cur_y: float = top_y_max
	for row: Dictionary in rows:
		var is_blank: bool = bool(row.get("blank", false))
		if cur_items.is_empty() and is_blank:
			continue
		if cur_y < MARGIN_BOTTOM_PT - 0.01:
			pages.append(_make_title_page_dict(cur_items))
			cur_items = []
			cur_y = top_y_max
			if is_blank:
				continue
		if not is_blank:
			cur_items.append(_make_title_row_item(row, cur_y))
		cur_y -= LINE_HEIGHT_PT
	if not cur_items.is_empty() or pages.is_empty():
		pages.append(_make_title_page_dict(cur_items))
	return pages


## Converts a structured title row dictionary into a positioned PDF page item at `y_pt`.
static func _make_title_row_item(row: Dictionary, y_pt: float) -> Dictionary:
	var txt: String = str(row.get("text", ""))
	var font_name: String = str(row.get("font", "regular"))
	if bool(row.get("centered", false)):
		return _make_centered_title_item(txt, y_pt, font_name)
	return {
		"text": txt,
		"x": MARGIN_LEFT_PT,
		"y": y_pt,
		"font": font_name,
		"size": FONT_SIZE_PT,
		"gray": float(row.get("gray", GRAY_BLACK)),
		"kind": "title_page"
	}


## Wraps positioned title-page items in an unnumbered title page dictionary.
static func _make_title_page_dict(items: Array[Dictionary]) -> Dictionary:
	return {
		"page_number": 0,
		"is_title_page": true,
		"show_page_number": false,
		"items": items
	}


## Creates a horizontally centered title-page text item at `y_pt`.
static func _make_centered_title_item(text: String, y_pt: float, font_name: String) -> Dictionary:
	var w_pt: float = float(text.length()) * CHAR_WIDTH_PT
	var x_pt: float = MARGIN_LEFT_PT + maxf(0.0, (CONTENT_WIDTH_PT - w_pt) * 0.5)
	return {
		"text": text, "x": x_pt, "y": y_pt, "font": font_name,
		"size": FONT_SIZE_PT, "gray": GRAY_BLACK, "kind": "title_page"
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


## Appends a single positioned text item (with optional inline style runs) to the active page state.
static func _add_item(
	state: Dictionary,
	text: String,
	x_pt: float,
	y_pt: float,
	font_name: String,
	gray: float,
	kind: String,
	runs: Array = []
) -> void:
	var items: Array[Dictionary] = state["items"]
	var entry: Dictionary = {
		"text": text,
		"x": x_pt,
		"y": y_pt,
		"font": font_name,
		"size": FONT_SIZE_PT,
		"gray": gray,
		"kind": kind
	}
	if not runs.is_empty():
		entry["runs"] = runs
	items.append(entry)


## Wraps element text into `{text, runs}` lines, tokenizing inline emphasis when present.
static func _wrap_element_lines(
	raw_text: String,
	max_chars: int,
	base_font: String
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw_text.contains("*") and not raw_text.contains("_") and not raw_text.contains("\\"):
		for line: String in wrap_text(raw_text, max_chars):
			out.append({"text": line, "runs": []})
		return out
	var model_cls: GDScript = _get_screenplay_model_cls()
	var parsed_runs: Array[Dictionary] = (
		model_cls.call(&"parse_inline_emphasis_runs", raw_text) if model_cls != null else []
	)
	var wrapped_lines: Array[Array] = wrap_styled_runs(parsed_runs, max_chars)
	var base_bold: bool = base_font == "bold" or base_font == "bold_italic"
	var base_italic: bool = base_font == "italic" or base_font == "bold_italic"
	for line_runs: Array in wrapped_lines:
		var plain_parts: PackedStringArray = PackedStringArray()
		var pdf_runs: Array[Dictionary] = []
		var has_style_diff: bool = false
		for r_var: Variant in line_runs:
			var r: Dictionary = r_var
			var r_text: String = str(r.get("text", ""))
			if r_text.is_empty():
				continue
			plain_parts.append(r_text)
			var eff_bold: bool = base_bold or bool(r.get("bold", false))
			var eff_italic: bool = base_italic or bool(r.get("italic", false))
			var eff_under: bool = bool(r.get("underline", false))
			var r_font: String = _resolve_font_name(eff_bold, eff_italic)
			if r_font != base_font or eff_under:
				has_style_diff = true
			pdf_runs.append({"text": r_text, "font": r_font, "underline": eff_under})
		var plain_line: String = "".join(plain_parts)
		if not plain_line.is_empty():
			out.append({
				"text": plain_line,
				"runs": pdf_runs if has_style_diff else []
			})
	return out


## Resolves PDF font style key from effective bold/italic flags.
static func _resolve_font_name(is_bold: bool, is_italic: bool) -> String:
	if is_bold and is_italic:
		return "bold_italic"
	if is_bold:
		return "bold"
	if is_italic:
		return "italic"
	return "regular"


## Splits styled runs into word tokens while recording the style of spaces preceding each word.
static func _split_runs_into_words(runs: Array[Dictionary]) -> Array[Dictionary]:
	var words: Array[Dictionary] = []
	var cur_word_runs: Array[Dictionary] = []
	var cur_word_len: int = 0
	var pending_space: Dictionary = {"bold": false, "italic": false, "underline": false}
	var word_space: Dictionary = {"bold": false, "italic": false, "underline": false}
	for r: Dictionary in runs:
		var r_text: String = str(r.get("text", ""))
		var r_bold: bool = bool(r.get("bold", false))
		var r_italic: bool = bool(r.get("italic", false))
		var r_under: bool = bool(r.get("underline", false))
		var n: int = r_text.length()
		var seg_start: int = 0
		for i: int in range(n):
			if r_text.substr(i, 1) == " ":
				if i > seg_start:
					var chunk: String = r_text.substr(seg_start, i - seg_start)
					if cur_word_len == 0:
						word_space = pending_space
					_push_merged_run(cur_word_runs, chunk, r_bold, r_italic, r_under)
					cur_word_len += chunk.length()
				if cur_word_len > 0:
					words.append({
						"len": cur_word_len, "runs": cur_word_runs, "space_style": word_space
					})
					cur_word_runs = []
					cur_word_len = 0
				pending_space = {"bold": r_bold, "italic": r_italic, "underline": r_under}
				seg_start = i + 1
		if seg_start < n:
			var tail: String = r_text.substr(seg_start)
			if cur_word_len == 0:
				word_space = pending_space
			_push_merged_run(cur_word_runs, tail, r_bold, r_italic, r_under)
			cur_word_len += tail.length()
	if cur_word_len > 0:
		words.append({"len": cur_word_len, "runs": cur_word_runs, "space_style": word_space})
	return words


## Hard-wraps a single styled word exceeding `limit` visible characters into lines.
static func _hard_wrap_word_runs(word_runs: Array[Dictionary], limit: int) -> Array[Array]:
	var lines: Array[Array] = []
	var cur_line: Array[Dictionary] = []
	var cur_len: int = 0
	for r: Dictionary in word_runs:
		var txt: String = str(r["text"])
		var r_bold: bool = bool(r["bold"])
		var r_italic: bool = bool(r["italic"])
		var r_under: bool = bool(r["underline"])
		var pos: int = 0
		var total: int = txt.length()
		while pos < total:
			var room: int = limit - cur_len
			if room <= 0:
				lines.append(cur_line)
				cur_line = []
				cur_len = 0
				room = limit
			var take: int = mini(room, total - pos)
			_push_merged_run(cur_line, txt.substr(pos, take), r_bold, r_italic, r_under)
			cur_len += take
			pos += take
	if not cur_line.is_empty():
		lines.append(cur_line)
	return lines


## Appends all runs in `src` into `dst`, merging adjacent runs with matching style flags.
static func _append_runs(dst: Array[Dictionary], src: Array[Dictionary]) -> void:
	for r: Dictionary in src:
		_push_merged_run(
			dst, str(r["text"]), bool(r["bold"]), bool(r["italic"]), bool(r["underline"])
		)


## Pushes a text chunk into `runs`, merging with the previous entry if style flags match.
static func _push_merged_run(
	runs: Array[Dictionary],
	text: String,
	is_bold: bool,
	is_italic: bool,
	is_under: bool
) -> void:
	if text.is_empty():
		return
	if not runs.is_empty():
		var prev: Dictionary = runs[runs.size() - 1]
		if (
			bool(prev["bold"]) == is_bold
			and bool(prev["italic"]) == is_italic
			and bool(prev["underline"]) == is_under
		):
			prev["text"] = str(prev["text"]) + text
			return
	runs.append({"text": text, "bold": is_bold, "italic": is_italic, "underline": is_under})


## Returns total visible character length across `runs`.
static func _visible_runs_length(runs: Array[Dictionary]) -> int:
	var total: int = 0
	for r: Dictionary in runs:
		total += str(r.get("text", "")).length()
	return total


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
	if el_type == "note" or el_type == "synopsis" or el_type == "lyric":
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
