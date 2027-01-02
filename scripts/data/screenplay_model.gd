# gdlint: ignore = max-public-methods
## Screenplay data helpers, SEQ code allocation, Fountain BBCode parser, and exporters.
class_name ScreenplayModel
extends RefCounted

## Uppercase letters used when disambiguating adjacent sequence codes with gap < 2.
const SEQ_SUFFIXES: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

## Sequence number stride per chapter (allows up to 100 beats per chapter at step 10 without overlap).
const CHAPTER_SEQ_STRIDE: int = 1000

## Entity registry helper preload (acyclic).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
## Chapter continuity helper preload (acyclic).
const ChapterContinuityCls = preload("res://scripts/data/chapter_continuity.gd")

## Propp archetype links preload for carrying framework_meta onto screenplay beats.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const ScreenplayPaginatorCls = preload("res://scripts/data/screenplay_paginator.gd")
const PdfWriterCls = preload("res://scripts/data/pdf_writer.gd")

## Beat-aligned treatment windowing helper preload (acyclic).
const TreatmentWindowCls = preload("res://scripts/data/treatment_window.gd")
## Persistent line ID registry helper preload (acyclic).
const LineIdRegistryCls = preload("res://scripts/data/line_id_registry.gd")

## Versioned metadata codec leaf preload (acyclic).
const ScriptCodecMetadataCls = preload("res://scripts/data/script_codec_metadata.gd")


## Maximum characters injected from Stage 3 chapter treatment into screenplay beat prompts.
const MAX_STORY_EXCERPT_CHARS: int = 1800

## Maximum characters injected from each adjacent beat's script/notes into screenplay prompts.
const MAX_NEIGHBOR_EXCERPT_CHARS: int = 600

## Leading characters that spreadsheet apps interpret as formula triggers (CWE-1236).
const CSV_FORMULA_PREFIXES: String = "=+-@\t\r"

## Standard Fountain transitions shared across parsing, highlighting, formatting, and autocomplete.
const STANDARD_TRANSITIONS: Array[String] = [
	"CUT TO:", "FADE IN:", "FADE OUT.", "FADE TO BLACK.", "FADE FROM BLACK.",
	"CUT TO BLACK.", "FADE TO WHITE.", "DISSOLVE TO:", "SMASH CUT TO:",
	"MATCH CUT TO:", "JUMP CUT TO:", "BACK TO SCENE", "INTERCUT WITH:",
	"INTERCUT:", "TIME CUT:", "FLASHBACK:", "END FLASHBACK.", "MONTAGE:",
	"END MONTAGE.", "SERIES OF SHOTS:", "TITLE CARD:", "SUPER:", "CHYRON:"
]

## Fast lookup set for standard uppercase transitions that do not end in `TO:`.
const _NON_TO_TRANSITION_SET: Dictionary = {
	"FADE IN:": true,
	"FADE OUT.": true,
	"FADE TO BLACK.": true,
	"FADE FROM BLACK.": true,
	"CUT TO BLACK.": true,
	"FADE TO WHITE.": true,
	"BACK TO SCENE": true,
	"INTERCUT WITH:": true,
	"INTERCUT:": true,
	"TIME CUT:": true,
	"FLASHBACK:": true,
	"END FLASHBACK.": true,
	"MONTAGE:": true,
	"END MONTAGE.": true,
	"SERIES OF SHOTS:": true,
	"TITLE CARD:": true,
	"SUPER:": true,
	"CHYRON:": true
}

## Structured Fountain-safe divider delimiters for Continuous multi-beat editing mode.
const CONTINUOUS_DIVIDER_PREFIX: String = "[[=== BEAT: "
const CONTINUOUS_DIVIDER_SUFFIX: String = " ===]]"

## Read-only snapshot of `{beat_id: {"en": ..., "ru": ...}}` for worker-thread title lookups.
static var _beat_title_cache: Dictionary = {}
static var _beat_title_cache_mutex: Mutex = Mutex.new()

## Instrumentation counters incremented on hot-path calls (used by perf tests).
static var _parse_fountain_ast_calls: int = 0
static var _export_project_fountain_calls: int = 0
static var _collect_project_beats_calls: int = 0
static var _build_chapter_draft_context_calls: int = 0
static var _get_sorted_filled_coords_calls: int = 0
static var _collect_used_seq_codes_calls: int = 0
static var _scan_used_beat_uids_calls: int = 0
static var _build_beat_link_target_lookup_calls: int = 0

## Instrumentation counter incremented when emphasis scanning runs (plain fast-path skips it).
static var _parse_emphasis_scan_calls: int = 0
static var _metrics_mutex: Mutex = Mutex.new()


## Returns the thread-safe count of `parse_fountain_ast()` invocations.
static func get_parse_fountain_ast_calls() -> int:
	_metrics_mutex.lock()
	var count: int = _parse_fountain_ast_calls
	_metrics_mutex.unlock()
	return count


## Resets the thread-safe `parse_fountain_ast()` invocation counter to zero.
static func reset_parse_fountain_ast_calls() -> void:
	_metrics_mutex.lock()
	_parse_fountain_ast_calls = 0
	_metrics_mutex.unlock()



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
	_get_sorted_filled_coords_calls += 1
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
## Project-wide callers may pass `shared_state` (`used_codes`, `used_uids`, `sorted_coords`)
## to reuse pre-scanned state and update it incrementally.
static func ensure_chapter_seq_codes(
	chapter: Dictionary,
	project: Dictionary,
	shared_state: Dictionary = {}
) -> void:
	var cells: Dictionary = _get_chapter_cells(chapter)
	var needs_work: bool = false
	for cell_var: Variant in cells.values():
		if not (cell_var is Dictionary):
			continue
		var c: Dictionary = cell_var
		if (
			str(c.get("beat_uid", "")).strip_edges().is_empty()
			or str(c.get("seq_code", "")).strip_edges().is_empty()
		):
			needs_work = true
			break
	if not needs_work:
		return
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var sorted_coords: Array = []
	var sc_var: Variant = shared_state.get("sorted_coords")
	if sc_var is Array:
		sorted_coords = sc_var
	else:
		sorted_coords = get_sorted_filled_coords(chapter)
	var used_codes: Dictionary = {}
	var uc_var: Variant = shared_state.get("used_codes")
	if uc_var is Dictionary:
		used_codes = uc_var
	else:
		used_codes = _collect_used_seq_codes(project, chapter, false)
	var used_uids: Dictionary = {}
	var uid_seq: int = maxi(1, int(project.get("beat_uid_seq", 1)))
	var uu_var: Variant = shared_state.get("used_uids")
	if uu_var is Dictionary:
		used_uids = uu_var
	else:
		var uid_info: Dictionary = _scan_used_beat_uids(project, chapter)
		var used_uids_var: Variant = uid_info.get("used")
		used_uids = used_uids_var if used_uids_var is Dictionary else {}
		uid_seq = maxi(uid_seq, int(uid_info.get("next_seq", 1)))
	for idx: int in range(sorted_coords.size()):
		var coord: String = str(sorted_coords[idx])
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		if str(cell.get("beat_uid", "")).strip_edges().is_empty():
			var next_uid: String = "b_%d" % uid_seq
			uid_seq += 1
			while used_uids.has(next_uid):
				next_uid = "b_%d" % uid_seq
				uid_seq += 1
			cell["beat_uid"] = next_uid
			used_uids[next_uid] = true
		if str(cell.get("seq_code", "")).strip_edges().is_empty():
			var candidate_num: int = ch_num * CHAPTER_SEQ_STRIDE + idx * 10
			var candidate: String = format_seq_code(candidate_num)
			while _is_seq_code_used(candidate, used_codes):
				candidate_num += 10
				candidate = format_seq_code(candidate_num)
			cell["seq_code"] = candidate
			_mark_seq_code_used(candidate, used_codes)
	project["beat_uid_seq"] = uid_seq


## Allocates a reading-order sequence code for `target_coord` without altering existing cells.
static func allocate_seq_code_for_coord(
	chapter: Dictionary,
	target_coord: String,
	project: Dictionary = {}
) -> String:
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	var neighbors: Dictionary = _find_coord_neighbors(cells, sorted_coords, target_coord)
	var prev_num: int = int(neighbors.get("prev_num", -1))
	var next_num: int = int(neighbors.get("next_num", -1))
	var max_num: int = int(neighbors.get("max_num", -1))
	var used_codes: Dictionary = _collect_used_seq_codes(project, chapter, false)
	var local_used_var: Variant = neighbors.get("used")
	if local_used_var is Dictionary:
		for raw_k: Variant in (local_used_var as Dictionary).keys():
			_mark_seq_code_used(str(raw_k), used_codes)
	var base_start: int = ch_num * CHAPTER_SEQ_STRIDE
	if prev_num < 0 and next_num < 0:
		var start_num: int = base_start
		var start_code: String = format_seq_code(start_num)
		while _is_seq_code_used(start_code, used_codes):
			start_num += 10
			start_code = format_seq_code(start_num)
		return start_code
	if next_num < 0:
		var end_num: int = (max_num + 10) if max_num >= 0 else base_start
		var end_code: String = format_seq_code(end_num)
		while _is_seq_code_used(end_code, used_codes):
			end_num += 10
			end_code = format_seq_code(end_num)
		return end_code
	if prev_num < 0:
		var before_num: int = next_num - 5 if next_num >= 10 else maxi(1, next_num / 2)
		var before_code: String = format_seq_code(before_num)
		if not _is_seq_code_used(before_code, used_codes):
			return before_code
		var probe_before: int = before_num - 1
		while probe_before > 0:
			var alt_before: String = format_seq_code(probe_before)
			if not _is_seq_code_used(alt_before, used_codes):
				return alt_before
			probe_before -= 1
		return _allocate_suffixed_code(before_num, used_codes)
	if next_num - prev_num >= 2:
		var mid_num: int = (prev_num + next_num) / 2
		var mid_code: String = format_seq_code(mid_num)
		if not _is_seq_code_used(mid_code, used_codes):
			return mid_code
		for cand_num: int in range(prev_num + 1, next_num):
			var alt_mid: String = format_seq_code(cand_num)
			if not _is_seq_code_used(alt_mid, used_codes):
				return alt_mid
	return _allocate_suffixed_code(prev_num, used_codes)


## Reassigns unlocked filled cells in `chapter` sequentially while preserving locked `seq_code`s.
static func renumber_chapter_seqs(chapter: Dictionary, project: Dictionary = {}) -> void:
	var ch_num: int = maxi(1, int(chapter.get("chapter_num", 1)))
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	var used_codes: Dictionary = _collect_used_seq_codes(project, chapter, true)
	var next_num: int = ch_num * CHAPTER_SEQ_STRIDE
	for coord: String in sorted_coords:
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		if bool(cell.get("locked", false)):
			continue
		var candidate_num: int = next_num
		var candidate: String = format_seq_code(candidate_num)
		while _is_seq_code_used(candidate, used_codes):
			candidate_num += 10
			candidate = format_seq_code(candidate_num)
		cell["seq_code"] = candidate
		_mark_seq_code_used(candidate, used_codes)
		next_num = candidate_num + 10


## Reconciles `chapter` SEQ codes without rewriting existing codes; allocates only unnumbered beats.
static func reconcile_chapter_seqs(chapter: Dictionary, project: Dictionary = {}) -> void:
	var cells: Dictionary = _get_chapter_cells(chapter)
	var sorted_coords: Array[String] = get_sorted_filled_coords(chapter)
	for coord: String in sorted_coords:
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		if str(cell.get("seq_code", "")).strip_edges().is_empty():
			cell["seq_code"] = allocate_seq_code_for_coord(chapter, coord, project)


## Reassigns clean sequential SEQ codes across every chapter in `project`.
static func renumber_project_seqs(project: Dictionary) -> void:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			renumber_chapter_seqs(ch_var, project)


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
## Pass `include_entities = false` for lightweight analytics passes that skip entity tag resolution.
static func collect_project_beats(
	project: Dictionary,
	chapter_filter_id: String = "",
	include_entities: bool = true
) -> Array[Dictionary]:
	_metrics_mutex.lock()
	_collect_project_beats_calls += 1
	_metrics_mutex.unlock()
	var result: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return result
	var chapters: Array = chapters_var
	var entity_map: Dictionary = (
		EntityRegistryCls.build_entity_map(project) if include_entities else {}
	)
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
			var beat_entry: Dictionary = {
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
				"is_custom": bool(cell.get("is_custom", extract_beat_ids(cell).is_empty()))
			}
			if include_entities:
				var resolved: Dictionary = EntityRegistryCls.resolve_entity_tags(
					entity_map, cell.get("entity_tags")
				)
				beat_entry["entity_tags"] = resolved.get(
					"entity_tags", EntityRegistryCls.make_empty_entity_tags()
				)
				beat_entry["entity_slugs"] = resolved.get("entity_slugs", [])
				beat_entry["entity_names"] = resolved.get("entity_names", [])
				beat_entry["entity_tag_line"] = str(resolved.get("tag_line", ""))
			if cell.has("choices"):
				var choices_arr: Array = ScriptCodecMetadataCls.sanitize_choices(
					cell.get("choices")
				)
				if not choices_arr.is_empty():
					beat_entry["choices"] = choices_arr
			ProppArchetypeLinksCls.copy_framework_meta(cell, beat_entry)
			result.append(beat_entry)
	return result


## Extracts a per-beat override dict from either a single-beat override or a `{skey: override}` map.
static func _extract_beat_override(beat_override: Dictionary, skey: String) -> Dictionary:
	if beat_override.is_empty() or skey.is_empty():
		return {}
	if beat_override.has("key") and not (beat_override["key"] is Dictionary):
		return beat_override if str(beat_override.get("key", "")) == skey else {}
	if not beat_override.has(skey):
		return {}
	var entry_var: Variant = beat_override[skey]
	if entry_var is Dictionary:
		return entry_var as Dictionary
	if entry_var != null:
		return {"body": str(entry_var)}
	return {}


## Formats a Fountain-safe beat divider line embedding `chapter_id::beat_uid` and `SEQ.` heading.
static func format_continuous_beat_divider(beat: Dictionary, lang: String = "en") -> String:
	var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
	var beat_uid: String = str(beat.get("beat_uid", "")).strip_edges()
	var skey: String = "%s::%s" % [ch_id, beat_uid]
	var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
	var heading: String = format_beat_heading(
		str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, lang
	)
	heading = heading.replace("\r", " ").replace("\n", " ").replace("]]", "]").strip_edges()
	return "%s%s | %s%s" % [CONTINUOUS_DIVIDER_PREFIX, skey, heading, CONTINUOUS_DIVIDER_SUFFIX]


## Parses a continuous-mode beat divider line into `{ok, key, label}`.
static func parse_continuous_beat_divider(line: String) -> Dictionary:
	var trimmed: String = line.strip_edges()
	if (
		not trimmed.begins_with(CONTINUOUS_DIVIDER_PREFIX)
		or not trimmed.ends_with(CONTINUOUS_DIVIDER_SUFFIX)
	):
		return {"ok": false, "key": "", "label": ""}
	var min_len: int = CONTINUOUS_DIVIDER_PREFIX.length() + CONTINUOUS_DIVIDER_SUFFIX.length()
	if trimmed.length() <= min_len:
		return {"ok": false, "key": "", "label": ""}
	var inner: String = trimmed.substr(
		CONTINUOUS_DIVIDER_PREFIX.length(), trimmed.length() - min_len
	)
	var sep_pos: int = inner.find(" | ")
	if sep_pos <= 0:
		return {"ok": false, "key": "", "label": ""}
	var skey: String = inner.substr(0, sep_pos).strip_edges()
	var label: String = inner.substr(sep_pos + 3).strip_edges()
	var key_sep: int = skey.find("::")
	if key_sep <= 0 or key_sep + 2 >= skey.length():
		return {"ok": false, "key": "", "label": ""}
	return {"ok": true, "key": skey, "label": label}


## Returns true if `line` is a valid continuous-mode beat divider marker.
static func is_continuous_beat_divider(line: String) -> bool:
	return bool(parse_continuous_beat_divider(line).get("ok", false))


## Assembles ordered `beats` into one continuous Fountain buffer with structured beat dividers.
static func assemble_continuous_buffer(
	beats: Array[Dictionary],
	beat_scripts: Dictionary,
	lang: String = "en"
) -> Dictionary:
	var out_lines: PackedStringArray = PackedStringArray()
	var ranges: Array[Dictionary] = []
	var count: int = beats.size()
	for i: int in range(count):
		var beat: Dictionary = beats[i]
		var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
		var beat_uid: String = str(beat.get("beat_uid", "")).strip_edges()
		var skey: String = "%s::%s" % [ch_id, beat_uid]
		var divider_line: int = out_lines.size()
		out_lines.append(format_continuous_beat_divider(beat, lang))
		var raw_body: String = _get_beat_script_text_raw(beat_scripts, skey)
		var norm_body: String = raw_body.replace("\r\n", "\n").replace("\r", "\n")
		var body_lines: PackedStringArray = norm_body.split("\n")
		var body_start: int = out_lines.size()
		for bl: String in body_lines:
			out_lines.append(bl)
		var body_end: int = out_lines.size() - 1
		ranges.append({
			"key": skey,
			"index": i,
			"divider_line": divider_line,
			"body_start_line": body_start,
			"body_end_line": body_end
		})
		if i < count - 1:
			out_lines.append("")
	return {
		"text": "\n".join(out_lines),
		"ranges": ranges
	}


## Splits a continuous Fountain buffer back into per-beat bodies, validating every expected beat.
static func split_continuous_buffer(
	buffer_text: String,
	expected_beats: Array[Dictionary]
) -> Dictionary:
	var expected_keys: Array[String] = []
	var expected_set: Dictionary = {}
	for beat: Dictionary in expected_beats:
		var skey: String = "%s::%s" % [
			str(beat.get("chapter_id", "")).strip_edges(),
			str(beat.get("beat_uid", "")).strip_edges()
		]
		expected_keys.append(skey)
		expected_set[skey] = true
	if expected_keys.is_empty():
		return {
			"ok": true,
			"error_code": "",
			"missing_keys": [] as Array[String],
			"duplicate_keys": [] as Array[String],
			"unknown_keys": [] as Array[String],
			"bodies": {},
			"ranges": [] as Array[Dictionary]
		}
	var norm: String = buffer_text.replace("\r\n", "\n").replace("\r", "\n")
	var lines: PackedStringArray = norm.split("\n")
	var found: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	var duplicate_keys: Array[String] = []
	var unknown_keys: Array[String] = []
	for i: int in range(lines.size()):
		var parsed: Dictionary = parse_continuous_beat_divider(lines[i])
		if not bool(parsed.get("ok", false)):
			continue
		var skey: String = str(parsed.get("key", ""))
		if seen_keys.has(skey):
			if not duplicate_keys.has(skey):
				duplicate_keys.append(skey)
		else:
			seen_keys[skey] = true
		if not expected_set.has(skey) and not unknown_keys.has(skey):
			unknown_keys.append(skey)
		found.append({"line": i, "key": skey, "label": str(parsed.get("label", ""))})
	var missing_keys: Array[String] = []
	for exp_key: String in expected_keys:
		if not seen_keys.has(exp_key):
			missing_keys.append(exp_key)
	var error_code: String = ""
	if found.is_empty():
		error_code = "missing_dividers"
	elif not missing_keys.is_empty():
		error_code = "missing_dividers"
	elif not duplicate_keys.is_empty():
		error_code = "duplicate_dividers"
	elif not unknown_keys.is_empty():
		error_code = "unknown_dividers"
	else:
		var first_div_line: int = int(found[0].get("line", 0))
		for lead_i: int in range(first_div_line):
			if not lines[lead_i].strip_edges().is_empty():
				error_code = "orphaned_leading_text"
				break
		if error_code.is_empty():
			if found.size() != expected_keys.size():
				error_code = "divider_count_mismatch"
			else:
				for idx: int in range(expected_keys.size()):
					if str(found[idx].get("key", "")) != expected_keys[idx]:
						error_code = "reordered_dividers"
						break
	if not error_code.is_empty():
		return {
			"ok": false,
			"error_code": error_code,
			"missing_keys": missing_keys,
			"duplicate_keys": duplicate_keys,
			"unknown_keys": unknown_keys,
			"bodies": {},
			"ranges": [] as Array[Dictionary]
		}
	var bodies: Dictionary = {}
	var ranges: Array[Dictionary] = []
	var found_count: int = found.size()
	for i: int in range(found_count):
		var div_line: int = int(found[i].get("line", 0))
		var skey: String = str(found[i].get("key", ""))
		var start_line: int = div_line + 1
		var end_line: int = (
			int(found[i + 1].get("line", lines.size())) - 1
			if i + 1 < found_count
			else lines.size() - 1
		)
		var slice: PackedStringArray = PackedStringArray()
		for ln_idx: int in range(start_line, end_line + 1):
			slice.append(lines[ln_idx])
		if i + 1 < found_count and slice.size() > 1 and slice[slice.size() - 1] == "":
			slice.resize(slice.size() - 1)
			end_line -= 1
		bodies[skey] = "\n".join(slice)
		ranges.append({
			"key": skey,
			"index": i,
			"divider_line": div_line,
			"body_start_line": start_line,
			"body_end_line": end_line
		})
	return {
		"ok": true,
		"error_code": "",
		"missing_keys": missing_keys,
		"duplicate_keys": duplicate_keys,
		"unknown_keys": unknown_keys,
		"bodies": bodies,
		"ranges": ranges
	}


## Returns raw beat script text from `beat_scripts` without trimming whitespace.
static func _get_beat_script_text_raw(beat_scripts: Dictionary, key: String) -> String:
	var val: Variant = beat_scripts.get(key)
	if val is Dictionary:
		var d: Dictionary = val
		return str(d.get("fountain", d.get("text", "")))
	return str(val) if val != null else ""


## Resolves canonical beat text and metadata using precedence `script_body -> synopsis -> notes`.
static func resolve_beat_content(
	beat: Dictionary,
	beat_scripts: Dictionary,
	beat_override: Dictionary = {}
) -> Dictionary:
	var ch_id: String = str(beat.get("chapter_id", ""))
	var beat_uid: String = str(beat.get("beat_uid", ""))
	var skey: String = "%s::%s" % [ch_id, beat_uid]
	var ov: Dictionary = _extract_beat_override(beat_override, skey)
	var use_ov: bool = not ov.is_empty()
	var script_body: String = _get_beat_script_text(beat_scripts, skey)
	var notes: String = str(beat.get("notes", "")).strip_edges()
	var synopsis: String = str(beat.get("synopsis", "")).strip_edges()
	if synopsis.is_empty():
		synopsis = notes
	var unified_body: String = ""
	if use_ov and ov.has("body"):
		unified_body = str(ov.get("body", "")).strip_edges()
	else:
		unified_body = script_body if not script_body.is_empty() else synopsis
	return {
		"key": skey,
		"script_body": script_body,
		"synopsis": synopsis,
		"notes": notes,
		"unified_body": unified_body,
		"entity_tags": EntityRegistryCls.normalize_entity_tags(beat.get("entity_tags")),
		"entity_slugs": _to_string_array(beat.get("entity_slugs")),
		"entity_names": _to_string_array(beat.get("entity_names")),
		"entity_tag_line": str(beat.get("entity_tag_line", "")).strip_edges(),
		"tags": _to_string_array(beat.get("tags")),
		"links": _to_dict_array(beat.get("links"))
	}


## Validates screenplay cues, entity slugs, SEQ collisions, and dangling/ambiguous links.
static func validate_project_screenplay(
	project: Dictionary,
	chapter_filter_id: String = ""
) -> Dictionary:
	var issues: Array[Dictionary] = []
	var unknown_speakers: Array[Dictionary] = []
	var duplicate_slugs: Array[Dictionary] = []
	var missing_entity_ids: Array[Dictionary] = []
	var dangling_links: Array[Dictionary] = []
	var duplicate_seq_codes: Array[Dictionary] = []
	var ambiguous_links: Array[Dictionary] = []
	var entities: Array = EntityRegistryCls.get_entities(project)
	var entity_map: Dictionary = EntityRegistryCls.build_entity_map(project)
	var char_lookup: Dictionary = _build_character_cue_lookup(entities)
	_check_entity_slug_conflicts(entities, duplicate_slugs, issues)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var all_beats: Array[Dictionary] = collect_project_beats(project, "")
	var link_lookup: Dictionary = _build_beat_link_target_lookup(all_beats)
	_check_duplicate_seq_codes(all_beats, chapter_filter_id, duplicate_seq_codes, issues)
	var beats: Array[Dictionary] = (
		all_beats if chapter_filter_id.is_empty()
		else collect_project_beats(project, chapter_filter_id)
	)
	for beat: Dictionary in beats:
		_check_beat_missing_entities(beat, entity_map, missing_entity_ids, issues)
		_check_beat_dangling_links(beat, link_lookup, dangling_links, ambiguous_links, issues)
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
		var unified_body: String = str(resolved.get("unified_body", ""))
		_check_beat_speaker_cues(beat, unified_body, char_lookup, unknown_speakers, issues)
	return {
		"valid": issues.is_empty(),
		"issues": issues,
		"unknown_speakers": unknown_speakers,
		"duplicate_slugs": duplicate_slugs,
		"missing_entity_ids": missing_entity_ids,
		"dangling_links": dangling_links,
		"duplicate_seq_codes": duplicate_seq_codes,
		"ambiguous_links": ambiguous_links
	}


## Final Draft US Letter line budget per page (Courier 12pt, 1in top/bottom margins).
const LINES_PER_PAGE: int = 55

## Extended Fountain 1.1 title-page metadata keys.
const TITLE_PAGE_KEYS: Array[String] = [
	"title", "credit", "author", "screenplay_by", "story_by", "based_on",
	"draft_date", "source", "contact", "copyright", "notes"
]


## Parses Fountain 1.1 text into a typed array of AST element tokens.
static func parse_fountain_ast(fountain_text: String) -> Array[Dictionary]:
	_metrics_mutex.lock()
	_parse_fountain_ast_calls += 1
	_metrics_mutex.unlock()
	var norm: String = fountain_text.replace("\r\n", "\n").replace("\r", "\n")
	var raw_lines: PackedStringArray = norm.split("\n")
	var boneyard_entries: Array[Dictionary] = _strip_boneyard_lines(raw_lines)
	var pre_entries: Array[Dictionary] = (
		_preprocess_note_lines(boneyard_entries) if norm.contains("[[") else boneyard_entries
	)
	var tokens: Array[Dictionary] = []
	var prev_blank: bool = true
	var in_dialogue: bool = false
	var current_dual: bool = false
	var count: int = pre_entries.size()
	for i: int in range(count):
		var entry: Dictionary = pre_entries[i]
		var raw_line: String = str(entry.get("raw", ""))
		var kind: String = str(entry.get("kind", "line"))
		if kind == "boneyard":
			tokens.append(_make_ast_token("boneyard", "", raw_line, false, 0, false))
			continue
		if kind == "note":
			var note_txt: String = str(entry.get("note_text", ""))
			tokens.append(_make_ast_token("note", note_txt, raw_line, false, 0, false))
			continue
		var clean_line: String = str(entry.get("clean", ""))
		var trimmed: String = clean_line.strip_edges()
		if trimmed.is_empty():
			in_dialogue = false
			current_dual = false
			prev_blank = true
			tokens.append(_make_ast_token("blank", "", raw_line, false, 0, false))
			continue
		var next_non_blank: bool = _has_next_non_blank_line(pre_entries, i)
		if is_seq_heading(trimmed):
			in_dialogue = false
			current_dual = false
			tokens.append(_make_ast_token("seq_heading", trimmed, raw_line, false, 0, false))
		elif is_page_break(trimmed):
			in_dialogue = false
			current_dual = false
			tokens.append(_make_ast_token("page_break", "", raw_line, false, 0, false))
		elif trimmed.begins_with("#"):
			in_dialogue = false
			current_dual = false
			var lvl: int = _count_leading_hashes(trimmed)
			var sec_text: String = trimmed.substr(lvl).strip_edges()
			tokens.append(_make_ast_token("section", sec_text, raw_line, false, lvl, false))
		elif is_synopsis(trimmed):
			in_dialogue = false
			current_dual = false
			tokens.append(
				_make_ast_token("synopsis", trimmed.substr(1).strip_edges(), raw_line, false, 0, false)
			)
		elif _is_standalone_note(trimmed):
			var note_txt: String = trimmed.substr(2, trimmed.length() - 4).strip_edges()
			tokens.append(_make_ast_token("note", note_txt, raw_line, false, 0, false))
			continue
		elif in_dialogue:
			if is_parenthetical(trimmed):
				tokens.append(
					_make_ast_token("parenthetical", trimmed, raw_line, current_dual, 0, false)
				)
			else:
				tokens.append(_make_ast_token("dialogue", trimmed, raw_line, current_dual, 0, false))
		elif trimmed.begins_with("!"):
			in_dialogue = false
			current_dual = false
			var act_txt: String = trimmed.substr(1).strip_edges()
			tokens.append(_make_ast_token("action", act_txt, raw_line, false, 0, true))
		elif trimmed.begins_with("~"):
			in_dialogue = false
			current_dual = false
			var lyric_txt: String = trimmed.substr(1).strip_edges()
			tokens.append(_make_ast_token("lyric", lyric_txt, raw_line, false, 0, true))
		elif is_centered(trimmed):
			in_dialogue = false
			current_dual = false
			var ctr_txt: String = trimmed.substr(1, trimmed.length() - 2).strip_edges()
			tokens.append(_make_ast_token("centered", ctr_txt, raw_line, false, 0, true))
		elif prev_blank and is_scene_heading(trimmed):
			in_dialogue = false
			current_dual = false
			var is_forced_h: bool = trimmed.begins_with(".")
			var h_raw: String = trimmed.substr(1).strip_edges() if is_forced_h else trimmed
			var sn: Dictionary = _split_scene_heading_number(h_raw)
			tokens.append(
				_make_ast_token(
					"scene_heading",
					str(sn.get("heading", h_raw)),
					raw_line,
					false,
					0,
					is_forced_h,
					str(sn.get("scene_number", ""))
				)
			)
		elif (
			(trimmed.begins_with(">") and not trimmed.ends_with("<"))
			or (prev_blank and not next_non_blank and is_transition(trimmed))
		):
			in_dialogue = false
			current_dual = false
			var is_forced_t: bool = trimmed.begins_with(">")
			var t_txt: String = trimmed.substr(1).strip_edges() if is_forced_t else trimmed
			tokens.append(_make_ast_token("transition", t_txt, raw_line, false, 0, is_forced_t))
		elif is_character_cue(trimmed, prev_blank, next_non_blank):
			in_dialogue = true
			var is_forced_c: bool = trimmed.begins_with("@")
			var c_work: String = trimmed.substr(1).strip_edges() if is_forced_c else trimmed
			var is_dual_c: bool = c_work.ends_with("^")
			if is_dual_c:
				c_work = c_work.substr(0, c_work.length() - 1).strip_edges()
			current_dual = is_dual_c
			tokens.append(
				_make_ast_token("character", c_work, raw_line, is_dual_c, 0, is_forced_c)
			)
		else:
			tokens.append(_make_ast_token("action", trimmed, raw_line, false, 0, false))
		prev_blank = false
	return tokens


## Formats a parsed Fountain title-page dictionary as a styled BBCode cover block.
static func _format_title_page_bbcode(tp: Dictionary, has_body: bool) -> String:
	var out: Array[String] = []
	var title: String = str(tp.get("title", "")).strip_edges()
	var credit: String = str(tp.get("credit", "")).strip_edges()
	var author: String = str(tp.get("author", "")).strip_edges()
	var screenplay_by: String = str(tp.get("screenplay_by", "")).strip_edges()
	var story_by: String = str(tp.get("story_by", "")).strip_edges()
	var based_on: String = str(tp.get("based_on", "")).strip_edges()
	var source: String = str(tp.get("source", "")).strip_edges()
	var draft_date: String = str(tp.get("draft_date", "")).strip_edges()
	var contact: String = str(tp.get("contact", "")).strip_edges()
	var copyright_s: String = str(tp.get("copyright", "")).strip_edges()
	var notes_s: String = str(tp.get("notes", "")).strip_edges()
	if not title.is_empty():
		for ln: String in title.split("\n"):
			var clean_t: String = ln.strip_edges()
			if not clean_t.is_empty():
				out.append(
					"[center][b]%s[/b][/center]" % _format_inline_bbcode(clean_t.to_upper())
				)
	var show_credit: bool = (
		not author.is_empty() or (not credit.is_empty() and credit != "Written by")
	)
	if show_credit:
		if not out.is_empty():
			out.append("")
		if not credit.is_empty():
			for ln: String in credit.split("\n"):
				var clean_c: String = ln.strip_edges()
				if not clean_c.is_empty():
					out.append("[center]%s[/center]" % _format_inline_bbcode(clean_c))
		if not author.is_empty():
			for ln: String in author.split("\n"):
				var clean_a: String = ln.strip_edges()
				if not clean_a.is_empty():
					out.append("[center]%s[/center]" % _format_inline_bbcode(clean_a))
	if not screenplay_by.is_empty():
		if not out.is_empty():
			out.append("")
		out.append("[center]Screenplay by[/center]")
		for ln: String in screenplay_by.split("\n"):
			var clean_sp: String = ln.strip_edges()
			if not clean_sp.is_empty():
				out.append("[center]%s[/center]" % _format_inline_bbcode(clean_sp))
	if not story_by.is_empty():
		if not out.is_empty():
			out.append("")
		out.append("[center]Story by[/center]")
		for ln: String in story_by.split("\n"):
			var clean_st: String = ln.strip_edges()
			if not clean_st.is_empty():
				out.append("[center]%s[/center]" % _format_inline_bbcode(clean_st))
	if not based_on.is_empty():
		if not out.is_empty():
			out.append("")
		var based_txt: String = (
			based_on if based_on.to_lower().begins_with("based on")
			else "Based on %s" % based_on
		)
		for ln: String in based_txt.split("\n"):
			var clean_b: String = ln.strip_edges()
			if not clean_b.is_empty():
				out.append("[center]%s[/center]" % _format_inline_bbcode(clean_b))
	if not source.is_empty():
		if not out.is_empty():
			out.append("")
		for ln: String in source.split("\n"):
			var clean_src: String = ln.strip_edges()
			if not clean_src.is_empty():
				out.append("[center]%s[/center]" % _format_inline_bbcode(clean_src))
	var meta_lines: Array[String] = []
	for meta_val: String in [draft_date, contact, copyright_s]:
		if meta_val.is_empty():
			continue
		for ln: String in meta_val.split("\n"):
			var clean_m: String = ln.strip_edges()
			if not clean_m.is_empty():
				meta_lines.append(_format_inline_bbcode(clean_m))
	if not notes_s.is_empty():
		for ln: String in notes_s.split("\n"):
			var clean_n: String = ln.strip_edges()
			if not clean_n.is_empty():
				meta_lines.append(
					"[i][color=#858E9D]%s[/color][/i]" % _format_inline_bbcode(clean_n)
				)
	if not meta_lines.is_empty():
		if not out.is_empty():
			out.append("")
		out.append_array(meta_lines)
	if has_body:
		if not out.is_empty():
			out.append("")
		out.append("[center][color=#64748B]────────── PAGE BREAK ──────────[/color][/center]")
	return "\n".join(out)


## Formats a project's title-page metadata (with optional live override) as cover BBCode.
static func format_title_page_bbcode(
	project: Dictionary,
	title_page_override: Dictionary = {},
	has_body: bool = false
) -> String:
	var tp_lines: Array[String] = _build_fountain_title_page(project, title_page_override)
	var tp_parsed: Dictionary = _parse_fountain_title_page_block(PackedStringArray(tp_lines), "")
	if int(tp_parsed.get("body_start", 0)) > 0:
		return _format_title_page_bbcode(tp_parsed["title_page"] as Dictionary, has_body)
	var tp_body_lines: Array[String] = tp_lines.duplicate()
	if not tp_body_lines.is_empty() and tp_body_lines[tp_body_lines.size() - 1].is_empty():
		tp_body_lines.pop_back()
	return parse_fountain_to_bbcode("\n".join(tp_body_lines))


## Converts Fountain screenplay text into BBCode driven by `parse_fountain_ast`.
static func parse_fountain_to_bbcode(fountain_text: String) -> String:
	var norm: String = fountain_text.replace("\r\n", "\n").replace("\r", "\n")
	var raw_lines: PackedStringArray = norm.split("\n")
	var tp_meta: Dictionary = _parse_fountain_title_page_block(raw_lines, "")
	var body_start: int = int(tp_meta.get("body_start", 0))
	var out: Array[String] = []
	var body_source: String = fountain_text
	var tokens: Array[Dictionary]
	if body_start > 0:
		var tp: Dictionary = tp_meta["title_page"] as Dictionary
		var body_lines: PackedStringArray = raw_lines.slice(body_start)
		body_source = "\n".join(body_lines)
		tokens = parse_fountain_ast(body_source)
		var has_body: bool = false
		for bt: Dictionary in tokens:
			var btt: String = str(bt.get("type", "action"))
			if btt != "boneyard" and btt != "blank":
				has_body = true
				break
		var tp_bb: String = _format_title_page_bbcode(tp, has_body)
		if not tp_bb.is_empty():
			out.append(tp_bb)
		if not has_body:
			return "\n".join(out)
	else:
		tokens = parse_fountain_ast(body_source)
	var idx: int = 0
	var count: int = tokens.size()
	while idx < count:
		var tok: Dictionary = tokens[idx]
		var ttype: String = str(tok.get("type", "action"))
		if ttype == "boneyard":
			idx += 1
			continue
		if ttype == "character" and not bool(tok.get("dual", false)):
			var left_grp: Dictionary = _collect_dialogue_group(tokens, idx)
			var left_tokens: Array[Dictionary] = left_grp["tokens"]
			var next_idx: int = int(left_grp["next_idx"])
			var peek_idx: int = _skip_blank_and_ignored(tokens, next_idx)
			if (
				peek_idx < count
				and str(tokens[peek_idx].get("type", "")) == "character"
				and bool(tokens[peek_idx].get("dual", false))
			):
				var right_grp: Dictionary = _collect_dialogue_group(tokens, peek_idx)
				var right_tokens: Array[Dictionary] = right_grp["tokens"]
				var left_bb: String = _render_dialogue_group_bbcode(left_tokens)
				var right_bb: String = _render_dialogue_group_bbcode(right_tokens)
				out.append(
					"[table=2][cell expand=true]%s[/cell][cell expand=true]%s[/cell][/table]"
					% [left_bb, right_bb]
				)
				for skip_i: int in range(next_idx, peek_idx):
					var skip_tok: Dictionary = tokens[skip_i]
					var skip_type: String = str(skip_tok.get("type", ""))
					if skip_type in ["section", "synopsis", "note"]:
						out.append(_format_bbcode_token(skip_tok))
				idx = int(right_grp["next_idx"])
				continue
			for left_tok: Dictionary in left_tokens:
				out.append(_format_bbcode_token(left_tok))
			idx = next_idx
			continue
		out.append(_format_bbcode_token(tok))
		idx += 1
	return "\n".join(out)


## Renders a single non-boneyard Fountain AST token to its BBCode line representation.
static func _format_bbcode_token(tok: Dictionary) -> String:
	var ttype: String = str(tok.get("type", "action"))
	var text: String = str(tok.get("text", ""))
	match ttype:
		"blank":
			return ""
		"seq_heading":
			var seq_url: String = _build_seq_heading_url(text)
			var styled_seq: String = "[b][color=#F59E0B]%s[/color][/b]" % _format_inline_bbcode(text)
			if not seq_url.is_empty():
				return "[url=%s]%s[/url]" % [seq_url, styled_seq]
			return styled_seq
		"section":
			return "[b][color=#38BDF8]%s[/color][/b]" % _format_inline_bbcode(text)
		"synopsis":
			return "[i][color=#858E9D]%s[/color][/i]" % _format_inline_bbcode(text)
		"note":
			return "[i][color=#6EE7B7][lb][lb]%s]][/color][/i]" % text.replace("[", "[lb]")
		"page_break":
			return "[center][color=#64748B]────────── PAGE BREAK ──────────[/color][/center]"
		"scene_heading":
			return "[b][color=#60A5FA]%s[/color][/b]" % _format_inline_bbcode(text)
		"centered":
			return "[center]%s[/center]" % _format_inline_bbcode(text)
		"lyric":
			return "[indent][i][color=#C084FC]%s[/color][/i][/indent]" % _format_inline_bbcode(text)
		"transition":
			return "[right][b]%s[/b][/right]" % _format_inline_bbcode(text)
		"character":
			return "[center][b]%s[/b][/center]" % _format_inline_bbcode(text)
		"parenthetical":
			return "[center][i][color=#9CA3AF]%s[/color][/i][/center]" % _format_inline_bbcode(text)
		"dialogue":
			return "[indent]%s[/indent]" % _format_inline_bbcode(text)
		_:
			return _format_inline_bbcode(text)


## Renders a character/parenthetical/dialogue token group for one BBCode dual-dialogue column.
static func _render_dialogue_group_bbcode(group_tokens: Array[Dictionary]) -> String:
	var parts: Array[String] = []
	for tok: Dictionary in group_tokens:
		parts.append(_format_bbcode_token(tok))
	return "\n".join(parts)


## Returns true if `fountain_text` leaves a `/* ... */` boneyard open at its end.
## Advances Fountain boneyard open/closed state across `fountain_text`.
static func _advance_boneyard_state(in_boneyard: bool, fountain_text: String) -> bool:
	if not in_boneyard and not fountain_text.contains("/*"):
		return false
	if in_boneyard and not fountain_text.contains("*/"):
		return true
	var state: bool = in_boneyard
	var idx: int = 0
	var n: int = fountain_text.length()
	while idx < n:
		if state:
			var end_pos: int = fountain_text.find("*/", idx)
			if end_pos < 0:
				return true
			state = false
			idx = end_pos + 2
		else:
			var start_pos: int = fountain_text.find("/*", idx)
			if start_pos < 0:
				break
			state = true
			idx = start_pos + 2
	return state


static func has_unclosed_boneyard(fountain_text: String) -> bool:
	return _advance_boneyard_state(false, fountain_text)


## Builds a deterministic BBCode `[url]` navigation anchor for a `SEQ.` heading line.
static func _build_seq_heading_url(heading_text: String) -> String:
	var trimmed: String = heading_text.strip_edges()
	if not is_seq_heading(trimmed):
		return ""
	var rest: String = trimmed.substr(4).strip_edges()
	var code_end: int = 0
	while code_end < rest.length():
		var ch: String = rest.substr(code_end, 1)
		if ch == " " or ch == "\t" or ch == "—" or ch == "–" or ch == "-":
			break
		code_end += 1
	var seq_code: String = rest.substr(0, code_end).strip_edges()
	if not seq_code.is_empty():
		return "seq:%s" % seq_code
	return ""


## Formats one beat's heading, entity tag line, and effective body as Fountain text in O(L_beat).
static func format_beat_preview_fountain(
	beat: Dictionary,
	beat_scripts: Dictionary,
	lang: String = "en",
	beat_override: Dictionary = {}
) -> String:
	var ch_id: String = str(beat.get("chapter_id", ""))
	var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
	var ov: Dictionary = _extract_beat_override(beat_override, skey)
	var use_ov: bool = not ov.is_empty()
	var seq_code: String = (
		str(ov.get("seq_code", "")).strip_edges()
		if use_ov and ov.has("seq_code")
		else str(beat.get("seq_code", ""))
	)
	var custom_title: String = (
		str(ov.get("custom_title", "")).strip_edges()
		if use_ov and ov.has("custom_title")
		else str(beat.get("custom_title", ""))
	)
	var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
	var heading: String = format_beat_heading(seq_code, custom_title, bids, lang)
	var lines: Array[String] = [heading]
	var resolved: Dictionary = resolve_beat_content(beat, beat_scripts, beat_override)
	var tag_line: String = str(resolved.get("entity_tag_line", ""))
	if not tag_line.is_empty():
		lines.append(tag_line)
	var synopsis: String = str(resolved.get("synopsis", ""))
	var unified_body: String = str(resolved.get("unified_body", ""))
	if not synopsis.is_empty() and synopsis != unified_body:
		var syn_norm: String = synopsis.replace("\r\n", "\n").replace("\r", "\n")
		for syn_line: String in syn_norm.split("\n"):
			var clean_syn: String = syn_line.strip_edges()
			if not clean_syn.is_empty():
				lines.append("= %s" % clean_syn)
	if not unified_body.is_empty():
		lines.append("")
		lines.append(unified_body)
	return "\n".join(lines)


## Renders a single beat to BBCode in O(L_beat) time and flags unclosed or empty-boneyard blocks.
static func render_beat_preview_bbcode(
	beat: Dictionary,
	beat_scripts: Dictionary,
	lang: String = "en",
	beat_override: Dictionary = {}
) -> Dictionary:
	var fountain: String = format_beat_preview_fountain(beat, beat_scripts, lang, beat_override)
	var bbcode: String = parse_fountain_to_bbcode(fountain)
	var unclosed_boneyard: bool = (
		has_unclosed_boneyard(fountain)
		or (bbcode.is_empty() and fountain.contains("/*"))
	)
	return {
		"fountain": fountain,
		"bbcode": bbcode,
		"has_unclosed_boneyard": unclosed_boneyard
	}


## Builds a per-beat Full-Script BBCode preview cache for `project` under `chapter_filter_id`.
static func build_project_preview_cache(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> Dictionary:
	var entries: Array[Dictionary] = []
	var key_to_indices: Dictionary = {}
	var coord_to_index: Dictionary = {}
	if project.is_empty():
		return {
			"title_bbcode": "",
			"entries": entries,
			"key_to_indices": key_to_indices,
			"coord_to_index": coord_to_index,
			"header_has_unclosed_boneyard": false,
			"empty_beats": true
		}
	var tp_lines: Array[String] = _build_fountain_title_page(project)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	if beats.is_empty():
		var empty_fountain: String = "\n".join(tp_lines).strip_edges() + "\n"
		return {
			"title_bbcode": parse_fountain_to_bbcode(empty_fountain),
			"entries": entries,
			"key_to_indices": key_to_indices,
			"coord_to_index": coord_to_index,
			"header_has_unclosed_boneyard": false,
			"empty_beats": true
		}
	var tp_body_lines: Array[String] = tp_lines.duplicate()
	if not tp_body_lines.is_empty() and tp_body_lines[tp_body_lines.size() - 1].is_empty():
		tp_body_lines.pop_back()
	var tp_fountain: String = "\n".join(tp_body_lines)
	var tp_parsed: Dictionary = _parse_fountain_title_page_block(PackedStringArray(tp_lines), "")
	var title_matched: bool = int(tp_parsed.get("body_start", 0)) > 0
	var title_bbcode: String = (
		_format_title_page_bbcode(tp_parsed["title_page"] as Dictionary, true)
		if title_matched
		else parse_fountain_to_bbcode(tp_fountain)
	)
	var header_unclosed: bool = (
		has_unclosed_boneyard(tp_fountain)
		or (title_bbcode.is_empty() and tp_fountain.contains("/*"))
	)
	var last_ch_id: String = ""
	var last_act: int = -1
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var starts_ch: bool = ch_id != last_ch_id
		var ch_bb: String = ""
		if starts_ch:
			var ch_fountain: String = "# %s" % str(beat.get("chapter_title", "Chapter"))
			ch_bb = parse_fountain_to_bbcode(ch_fountain)
			if has_unclosed_boneyard(ch_fountain) or (ch_bb.is_empty() and ch_fountain.contains("/*")):
				header_unclosed = true
			last_ch_id = ch_id
			last_act = -1
		var act_idx: int = int(beat.get("act", -1))
		var starts_act: bool = (act_idx >= 0 and act_idx != last_act)
		var act_bb: String = ""
		if starts_act:
			act_bb = parse_fountain_to_bbcode("## Act %d" % (act_idx + 1))
			last_act = act_idx
		var rendered: Dictionary = render_beat_preview_bbcode(beat, beat_scripts, lang)
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var coord_key: String = "%s::%s" % [ch_id, str(beat.get("coord", ""))]
		var idx: int = entries.size()
		entries.append({
			"key": skey,
			"coord_key": coord_key,
			"chapter_id": ch_id,
			"starts_chapter": starts_ch,
			"chapter_bbcode": ch_bb,
			"starts_act": starts_act,
			"act_bbcode": act_bb,
			"beat": beat,
			"bbcode": str(rendered.get("bbcode", "")),
			"has_unclosed_boneyard": bool(rendered.get("has_unclosed_boneyard", false)),
			"dirty": false
		})
		var idx_arr_var: Variant = key_to_indices.get(skey)
		if idx_arr_var is Array:
			(idx_arr_var as Array).append(idx)
		else:
			key_to_indices[skey] = [idx]
		coord_to_index[coord_key] = idx
	return {
		"title_bbcode": title_bbcode,
		"title_matched": title_matched,
		"entries": entries,
		"key_to_indices": key_to_indices,
		"coord_to_index": coord_to_index,
		"header_has_unclosed_boneyard": header_unclosed,
		"empty_beats": false
	}


## Assembles cached Full-Script BBCode segments, requesting full fallback on unclosed boneyards.
static func assemble_project_preview_bbcode(
	cache: Dictionary,
	override_by_index: Dictionary = {},
	title_bbcode_override: String = "",
	has_title_override: bool = false
) -> Dictionary:
	if bool(cache.get("header_has_unclosed_boneyard", false)):
		return {"ok": false, "bbcode": "", "needs_fallback": true}
	var eff_title_bb: String = (
		title_bbcode_override if has_title_override else str(cache.get("title_bbcode", ""))
	)
	if bool(cache.get("empty_beats", false)):
		return {
			"ok": true,
			"bbcode": eff_title_bb,
			"needs_fallback": false
		}
	var entries_var: Variant = cache.get("entries")
	if not (entries_var is Array):
		return {"ok": false, "bbcode": "", "needs_fallback": true}
	var entries: Array = entries_var
	var parts: PackedStringArray = PackedStringArray()
	parts.append(eff_title_bb)
	var title_matched: bool = bool(cache.get("title_matched", false)) or has_title_override
	for i: int in range(entries.size()):
		var entry_var: Variant = entries[i]
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var
		var has_ov: bool = override_by_index.has(i)
		var beat_unclosed: bool = false
		var beat_bb: String = ""
		if has_ov:
			var ov_dict: Dictionary = override_by_index[i] as Dictionary
			beat_unclosed = bool(ov_dict.get("has_unclosed_boneyard", false))
			beat_bb = str(ov_dict.get("bbcode", ""))
		else:
			beat_unclosed = bool(entry.get("has_unclosed_boneyard", false))
			beat_bb = str(entry.get("bbcode", ""))
		if beat_unclosed:
			return {"ok": false, "bbcode": "", "needs_fallback": true}
		if bool(entry.get("starts_chapter", false)):
			parts.append("")
			if i > 0 or not title_matched:
				parts.append("")
			parts.append(str(entry.get("chapter_bbcode", "")))
			parts.append("")
		else:
			parts.append("")
		if bool(entry.get("starts_act", false)):
			parts.append(str(entry.get("act_bbcode", "")))
			parts.append("")
		parts.append(beat_bb)
	parts.append("")
	return {"ok": true, "bbcode": "\n".join(parts), "needs_fallback": false}


## Counts printable US Letter lines for a single beat's Fountain body (0 when blank).
static func estimate_beat_print_lines(fountain_body: String) -> int:
	var clean: String = fountain_body.strip_edges()
	if clean.is_empty():
		return 0
	return _count_ast_print_lines(parse_fountain_ast(clean))


## Formats a total print-line count into US Letter page and 1-min/page runtime metrics.
static func format_page_estimate(total_lines: int) -> Dictionary:
	var clamped_lines: int = maxi(0, total_lines)
	var pages_exact: float = float(clamped_lines) / float(LINES_PER_PAGE)
	var display_pages: int = 0 if clamped_lines <= 0 else maxi(1, int(ceil(pages_exact)))
	return {
		"lines": clamped_lines,
		"pages": display_pages,
		"pages_exact": pages_exact,
		"minutes": display_pages
	}


## Estimates US Letter page count (55 lines/page) and 1-min/page runtime for Fountain text.
static func estimate_fountain_pages(fountain_text: String) -> Dictionary:
	return format_page_estimate(estimate_beat_print_lines(fountain_text))


## Builds a per-beat print-line cache by walking filled chapter cells without sorting or entities.
static func build_project_page_cache(
	project: Dictionary,
	chapter_filter_id: String = ""
) -> Dictionary:
	var beat_lines: Dictionary = {}
	var total_lines: int = 0
	if project.is_empty():
		return {"beat_lines": beat_lines, "total_lines": 0}
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return {"beat_lines": beat_lines, "total_lines": 0}
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		if not chapter_filter_id.is_empty() and ch_id != chapter_filter_id:
			continue
		var cells: Dictionary = _get_chapter_cells(ch)
		for coord_var: Variant in cells.keys():
			var cell_var: Variant = cells.get(coord_var)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			if not is_cell_filled(cell):
				continue
			var coord: String = str(coord_var)
			var buid: String = str(cell.get("beat_uid", ""))
			var cache_key: String = "%s::%s" % [ch_id, buid if not buid.is_empty() else coord]
			if beat_lines.has(cache_key):
				cache_key = "%s::%s" % [ch_id, coord]
			var resolved: Dictionary = resolve_beat_content(
				{
					"chapter_id": ch_id,
					"beat_uid": buid,
					"synopsis": cell.get("synopsis", ""),
					"notes": cell.get("notes", "")
				},
				beat_scripts
			)
			var unified_body: String = str(resolved.get("unified_body", ""))
			var lines: int = estimate_beat_print_lines(unified_body)
			beat_lines[cache_key] = lines
			total_lines += lines
	return {"beat_lines": beat_lines, "total_lines": total_lines}


## Estimates US Letter page count and 1-min/page runtime for a project (or chapter scope).
static func estimate_project_pages(
	project: Dictionary,
	chapter_filter_id: String = "",
	beat_override: Dictionary = {}
) -> Dictionary:
	if project.is_empty():
		return format_page_estimate(0)
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return format_page_estimate(0)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var total_lines: int = 0
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		if not chapter_filter_id.is_empty() and ch_id != chapter_filter_id:
			continue
		var cells: Dictionary = _get_chapter_cells(ch)
		for coord_var: Variant in cells.keys():
			var cell_var: Variant = cells.get(coord_var)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			if not is_cell_filled(cell):
				continue
			var skey: String = "%s::%s" % [ch_id, str(cell.get("beat_uid", ""))]
			var ov: Dictionary = _extract_beat_override(beat_override, skey)
			var unified_body: String = ""
			if not ov.is_empty() and ov.has("body"):
				unified_body = str(ov.get("body", "")).strip_edges()
			else:
				var script_body: String = _get_beat_script_text(beat_scripts, skey)
				var synopsis: String = str(cell.get("synopsis", "")).strip_edges()
				var notes: String = str(cell.get("notes", "")).strip_edges()
				var fallback: String = synopsis if not synopsis.is_empty() else notes
				unified_body = script_body if not script_body.is_empty() else fallback
			total_lines += estimate_beat_print_lines(unified_body)
	return format_page_estimate(total_lines)


## Parses a `.fountain` file into title-page metadata and chapter/beat structures for import.
static func parse_fountain_import(
	fountain_text: String,
	fallback_title: String = "Imported Script"
) -> Dictionary:
	var norm: String = fountain_text.replace("\r\n", "\n").replace("\r", "\n")
	var lines: PackedStringArray = norm.split("\n")
	var meta: Dictionary = _parse_fountain_title_page_block(lines, fallback_title)
	var tp: Dictionary = meta["title_page"]
	var start_idx: int = int(meta["body_start"])
	var body_slice: PackedStringArray = lines.slice(start_idx)
	var stripped_entries: Array[Dictionary] = _strip_boneyard_lines(body_slice)
	var has_seq: bool = false
	for entry: Dictionary in stripped_entries:
		if str(entry.get("kind", "line")) == "boneyard":
			continue
		if is_seq_heading(str(entry.get("clean", "")).strip_edges()):
			has_seq = true
			break
	var project_meta: Dictionary = {}
	var chapters: Array[Dictionary] = []
	var cur_ch: Dictionary = {}
	var cur_beat: Dictionary = {}
	var cur_act_index: int = -1
	var pending_entity_tag_line: String = ""
	for entry: Dictionary in stripped_entries:
		if str(entry.get("kind", "line")) == "boneyard":
			var meta_d: Dictionary = ScriptCodecMetadataCls.parse_fountain_boneyard(
				str(entry.get("raw", ""))
			)
			if not meta_d.is_empty():
				var m_scope: String = str(meta_d.get("scope", ""))
				if m_scope == "project":
					project_meta = meta_d
				elif m_scope == "chapter" and not cur_ch.is_empty():
					cur_ch["meta"] = meta_d
				elif m_scope == "beat" and not cur_beat.is_empty():
					cur_beat["meta"] = meta_d
			continue
		var raw_line: String = str(entry.get("clean", ""))
		var trimmed: String = raw_line.strip_edges()
		if is_entity_tag_line(trimmed):
			if not cur_beat.is_empty():
				(cur_beat["tag_lines"] as Array).append(trimmed)
				var prev_tags: String = str(cur_beat.get("entity_tag_line", "")).strip_edges()
				cur_beat["entity_tag_line"] = (
					trimmed if prev_tags.is_empty() else "%s %s" % [prev_tags, trimmed]
				)
			else:
				pending_entity_tag_line = (
					trimmed if pending_entity_tag_line.is_empty()
					else "%s %s" % [pending_entity_tag_line, trimmed]
				)
			continue
		if _is_import_entity_note_line(trimmed):
			if not cur_beat.is_empty():
				(cur_beat["tag_lines"] as Array).append(trimmed)
			continue
		var act_idx: int = _parse_fountain_act_heading(trimmed)
		if act_idx >= 0:
			if cur_ch.is_empty():
				cur_ch = {"title": "Chapter 1", "meta": {}, "beats": [] as Array[Dictionary]}
				chapters.append(cur_ch)
			cur_act_index = act_idx
			cur_beat = {}
			continue
		if trimmed.begins_with("#") and not trimmed.begins_with("##"):
			var ch_title: String = trimmed.substr(1).strip_edges()
			if ch_title.is_empty():
				ch_title = "Chapter %d" % (chapters.size() + 1)
			cur_ch = {"title": ch_title, "meta": {}, "beats": [] as Array[Dictionary]}
			chapters.append(cur_ch)
			cur_beat = {}
			cur_act_index = -1
			pending_entity_tag_line = ""
			continue
		if has_seq and is_seq_heading(trimmed):
			if cur_ch.is_empty():
				cur_ch = {"title": "Chapter 1", "meta": {}, "beats": [] as Array[Dictionary]}
				chapters.append(cur_ch)
			var seq_info: Dictionary = _parse_import_seq_line(trimmed)
			cur_beat = {
				"seq_code": str(seq_info.get("seq_code", "")),
				"title": str(seq_info.get("title", "")),
				"act": cur_act_index,
				"entity_tag_line": pending_entity_tag_line,
				"lines": [] as Array[String],
				"tag_lines": [] as Array[String],
				"meta": {}
			}
			pending_entity_tag_line = ""
			(cur_ch["beats"] as Array).append(cur_beat)
			continue
		if not has_seq and (trimmed.begins_with("##") or is_scene_heading(trimmed)):
			if cur_ch.is_empty():
				cur_ch = {"title": "Chapter 1", "meta": {}, "beats": [] as Array[Dictionary]}
				chapters.append(cur_ch)
			var b_title: String = (
				trimmed.substr(_count_leading_hashes(trimmed)).strip_edges()
				if trimmed.begins_with("##")
				else (trimmed.substr(1).strip_edges() if trimmed.begins_with(".") else trimmed)
			)
			cur_beat = {
				"seq_code": "",
				"title": b_title,
				"act": cur_act_index,
				"entity_tag_line": pending_entity_tag_line,
				"lines": [] as Array[String],
				"tag_lines": [] as Array[String],
				"meta": {}
			}
			pending_entity_tag_line = ""
			(cur_ch["beats"] as Array).append(cur_beat)
			if not trimmed.begins_with("##"):
				(cur_beat["lines"] as Array).append(raw_line)
			continue
		if trimmed.is_empty() and cur_beat.is_empty():
			continue
		if cur_ch.is_empty():
			cur_ch = {"title": "Chapter 1", "meta": {}, "beats": [] as Array[Dictionary]}
			chapters.append(cur_ch)
		if cur_beat.is_empty():
			cur_beat = {
				"seq_code": "",
				"title": "Opening Scene",
				"act": cur_act_index,
				"entity_tag_line": pending_entity_tag_line,
				"lines": [] as Array[String],
				"tag_lines": [] as Array[String],
				"meta": {}
			}
			pending_entity_tag_line = ""
			(cur_ch["beats"] as Array).append(cur_beat)
		(cur_beat["lines"] as Array).append(raw_line)
	var normalized_chapters: Array[Dictionary] = []
	for ch_d: Dictionary in chapters:
		var out_beats: Array[Dictionary] = []
		var raw_beats: Array = ch_d.get("beats", [])
		for b_var: Variant in raw_beats:
			if not (b_var is Dictionary):
				continue
			var b_d: Dictionary = b_var
			var b_lines_arr: Array = b_d.get("lines", [])
			var b_str_lines: PackedStringArray = PackedStringArray()
			var syn_lines: PackedStringArray = PackedStringArray()
			for bl: Variant in b_lines_arr:
				var bl_s: String = str(bl)
				var bl_trim: String = bl_s.strip_edges()
				if is_synopsis(bl_trim):
					var syn_txt: String = bl_trim.substr(1).strip_edges()
					if not syn_txt.is_empty():
						syn_lines.append(syn_txt)
					continue
				b_str_lines.append(bl_s)
			var body_txt: String = "\n".join(b_str_lines).strip_edges()
			var tag_lines_arr: Array[String] = _to_string_array(b_d.get("tag_lines"))
			var single_tag_line: String = str(b_d.get("entity_tag_line", "")).strip_edges()
			if not single_tag_line.is_empty() and not tag_lines_arr.has(single_tag_line):
				tag_lines_arr.insert(0, single_tag_line)
			var b_meta_var: Variant = b_d.get("meta")
			var b_meta: Dictionary = b_meta_var if b_meta_var is Dictionary else {}
			out_beats.append({
				"seq_code": str(b_d.get("seq_code", "")),
				"title": str(b_d.get("title", "Scene")),
				"act": int(b_d.get("act", -1)),
				"synopsis": "\n".join(syn_lines),
				"body": body_txt,
				"entity_tag_line": " ".join(tag_lines_arr),
				"tag_lines": tag_lines_arr,
				"meta": b_meta
			})
		if not out_beats.is_empty():
			var ch_meta_var: Variant = ch_d.get("meta")
			var ch_meta: Dictionary = ch_meta_var if ch_meta_var is Dictionary else {}
			normalized_chapters.append({
				"title": str(ch_d.get("title", "Chapter %d" % (normalized_chapters.size() + 1))),
				"meta": ch_meta,
				"beats": out_beats
			})
	return {
		"ok": not normalized_chapters.is_empty(),
		"error": "" if not normalized_chapters.is_empty() else "No scenes or beats found to import",
		"error_code": "" if not normalized_chapters.is_empty() else "no_scenes_or_beats",
		"title_page": tp,
		"project_meta": project_meta,
		"chapters": normalized_chapters
	}


## Applies parsed `.fountain` or `.fdx` import data into `project` without overwriting existing beats.
static func apply_imported_script_to_project(
	project: Dictionary,
	import_data: Dictionary,
	mode: String = "new_chapter",
	target_chapter_id: String = ""
) -> Dictionary:
	if project.is_empty() or not bool(import_data.get("ok", false)):
		var err_code: String = str(import_data.get("error_code", "")).strip_edges()
		var out_err: Dictionary = {
			"ok": false,
			"error": str(import_data.get("error", "Invalid import data")),
			"error_code": err_code if not err_code.is_empty() else "invalid_import_data"
		}
		if import_data.has("error_args"):
			out_err["error_args"] = import_data["error_args"]
		return out_err
	var imp_chapters_var: Variant = import_data.get("chapters")
	if not (imp_chapters_var is Array) or (imp_chapters_var as Array).is_empty():
		return {
			"ok": false,
			"error": "No beats found in imported screenplay",
			"error_code": "no_beats_in_script"
		}
	var imp_chapters: Array = imp_chapters_var
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = {
			"title_page": _make_empty_title_page(str(project.get("title", ""))),
			"beat_scripts": {}
		}
	var scr: Dictionary = project["script"]
	if not (scr.get("title_page") is Dictionary):
		scr["title_page"] = _make_empty_title_page(str(project.get("title", "")))
	if not (scr.get("beat_scripts") is Dictionary):
		scr["beat_scripts"] = {}
	var tp_dst: Dictionary = scr["title_page"]
	var tp_src_var: Variant = import_data.get("title_page")
	if tp_src_var is Dictionary:
		var tp_src: Dictionary = tp_src_var
		for k: String in TITLE_PAGE_KEYS:
			var v: String = str(tp_src.get(k, "")).strip_edges()
			if not v.is_empty():
				tp_dst[k] = v
	var beat_scripts: Dictionary = scr["beat_scripts"]
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		project["chapters"] = []
	var proj_chapters: Array = project["chapters"]
	var imported_beats: int = 0
	var imported_chapters: int = 0
	var focus_chapter_id: String = target_chapter_id
	var hints_var: Variant = import_data.get("tag_display_names")
	var name_hints: Dictionary = hints_var if hints_var is Dictionary else {}
	if mode == "append_current":
		var target_ch: Dictionary = _find_chapter_by_id(project, target_chapter_id)
		if target_ch.is_empty() and not proj_chapters.is_empty() and proj_chapters[0] is Dictionary:
			target_ch = proj_chapters[0]
		if target_ch.is_empty():
			target_ch = _make_import_chapter(1, "Chapter 1")
			proj_chapters.append(target_ch)
			imported_chapters += 1
		focus_chapter_id = str(target_ch.get("id", ""))
		var all_beats: Array[Dictionary] = []
		for ich_var: Variant in imp_chapters:
			if ich_var is Dictionary:
				var ibs_var: Variant = (ich_var as Dictionary).get("beats")
				if ibs_var is Array:
					for ib_var: Variant in (ibs_var as Array):
						if ib_var is Dictionary:
							all_beats.append(ib_var as Dictionary)
		imported_beats = _append_beats_to_chapter(
			project, target_ch, beat_scripts, all_beats, name_hints
		)
		ensure_chapter_seq_codes(target_ch, project)
	else:
		var next_ch_num: int = proj_chapters.size() + 1
		for ich_var: Variant in imp_chapters:
			if not (ich_var is Dictionary):
				continue
			var ich: Dictionary = ich_var
			var ch_title: String = str(ich.get("title", "Chapter %d" % next_ch_num)).strip_edges()
			if ch_title.is_empty():
				ch_title = "Chapter %d" % next_ch_num
			var new_ch: Dictionary = _make_import_chapter(next_ch_num, ch_title)
			_apply_import_chapter_meta(new_ch, ich.get("meta"))
			proj_chapters.append(new_ch)
			if focus_chapter_id.is_empty() or imported_chapters == 0:
				focus_chapter_id = str(new_ch.get("id", ""))
			imported_chapters += 1
			next_ch_num += 1
			var ibs: Array[Dictionary] = []
			var ibs_var: Variant = ich.get("beats")
			if ibs_var is Array:
				for ib_var: Variant in (ibs_var as Array):
					if ib_var is Dictionary:
						ibs.append(ib_var as Dictionary)
			imported_beats += _append_beats_to_chapter(
				project, new_ch, beat_scripts, ibs, name_hints
			)
			ensure_chapter_seq_codes(new_ch, project)
	return {
		"ok": imported_beats > 0,
		"error": "" if imported_beats > 0 else "No beats imported",
		"error_code": "" if imported_beats > 0 else "no_beats_imported",
		"chapters_added": imported_chapters,
		"beats_added": imported_beats,
		"chapter_id": focus_chapter_id
	}


## Exports a project's screenplay as Fountain plain text (optionally filtered to one chapter).
static func export_project_fountain(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en",
	beat_override: Dictionary = {},
	title_page_override: Dictionary = {}
) -> String:
	_metrics_mutex.lock()
	_export_project_fountain_calls += 1
	_metrics_mutex.unlock()
	var lines: Array[String] = _build_fountain_title_page(project, title_page_override)
	var proj_boneyard: String = ScriptCodecMetadataCls.format_fountain_boneyard(
		ScriptCodecMetadataCls.build_project_meta(project)
	)
	if not proj_boneyard.is_empty():
		if not lines.is_empty() and not lines[lines.size() - 1].is_empty():
			lines.append("")
		lines.append(proj_boneyard)
	var chapter_map: Dictionary = _build_chapter_lookup(project)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var last_ch_id: String = ""
	var last_act: int = -1
	var boneyard_open: bool = false
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			lines.append("")
			lines.append("# %s" % str(beat.get("chapter_title", "Chapter")))
			if not boneyard_open:
				var ch_var: Variant = chapter_map.get(ch_id)
				if ch_var is Dictionary:
					var ch_boneyard: String = ScriptCodecMetadataCls.format_fountain_boneyard(
						ScriptCodecMetadataCls.build_chapter_meta(ch_var as Dictionary)
					)
					if not ch_boneyard.is_empty():
						lines.append(ch_boneyard)
			lines.append("")
			last_ch_id = ch_id
			last_act = -1
		var act_idx: int = int(beat.get("act", -1))
		if act_idx >= 0 and act_idx != last_act:
			lines.append("## Act %d" % (act_idx + 1))
			lines.append("")
			last_act = act_idx

		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var ov: Dictionary = _extract_beat_override(beat_override, skey)
		var use_ov: bool = not ov.is_empty()
		var seq_code: String = (
			str(ov.get("seq_code", "")).strip_edges()
			if use_ov and ov.has("seq_code")
			else str(beat.get("seq_code", ""))
		)
		var custom_title: String = (
			str(ov.get("custom_title", "")).strip_edges()
			if use_ov and ov.has("custom_title")
			else str(beat.get("custom_title", ""))
		)
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(seq_code, custom_title, bids, lang)
		lines.append(heading)
		if not boneyard_open:
			var beat_boneyard: String = ScriptCodecMetadataCls.format_fountain_boneyard(
				ScriptCodecMetadataCls.build_beat_meta(beat)
			)
			if not beat_boneyard.is_empty():
				lines.append(beat_boneyard)
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts, beat_override)
		var tag_line: String = str(resolved.get("entity_tag_line", ""))
		if not tag_line.is_empty():
			lines.append(tag_line)
		var synopsis: String = str(resolved.get("synopsis", ""))
		var unified_body: String = str(resolved.get("unified_body", ""))
		if not synopsis.is_empty() and synopsis != unified_body:
			var syn_norm: String = synopsis.replace("\r\n", "\n").replace("\r", "\n")
			for syn_line: String in syn_norm.split("\n"):
				var clean_syn: String = syn_line.strip_edges()
				if not clean_syn.is_empty():
					lines.append("= %s" % clean_syn)
		if not unified_body.is_empty():
			lines.append("")
			lines.append(unified_body)
			boneyard_open = _advance_boneyard_state(boneyard_open, unified_body)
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
	var proj_comment: String = ScriptCodecMetadataCls.format_markdown_comment(
		ScriptCodecMetadataCls.build_project_meta(project)
	)
	if not proj_comment.is_empty():
		lines.append(proj_comment)
	var chapter_map: Dictionary = _build_chapter_lookup(project)
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var last_ch_id: String = ""
	var last_act: int = -1
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		if ch_id != last_ch_id:
			lines.append("")
			lines.append("## %s" % str(beat.get("chapter_title", "Chapter")))
			var ch_var: Variant = chapter_map.get(ch_id)
			if ch_var is Dictionary:
				var ch_comment: String = ScriptCodecMetadataCls.format_markdown_comment(
					ScriptCodecMetadataCls.build_chapter_meta(ch_var as Dictionary)
				)
				if not ch_comment.is_empty():
					lines.append(ch_comment)
			last_ch_id = ch_id
			last_act = -1
		var act_idx: int = int(beat.get("act", -1))
		if act_idx >= 0 and act_idx != last_act:
			lines.append("")
			lines.append("### Act %d" % (act_idx + 1))
			last_act = act_idx
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		var heading: String = format_beat_heading(
			str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, use_lang
		)
		lines.append("")
		lines.append("### %s" % heading)
		var beat_comment: String = ScriptCodecMetadataCls.format_markdown_comment(
			ScriptCodecMetadataCls.build_beat_meta(beat)
		)
		if not beat_comment.is_empty():
			lines.append(beat_comment)
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
		var tag_line: String = str(resolved.get("entity_tag_line", ""))
		if not tag_line.is_empty():
			lines.append(tag_line)
		var synopsis: String = str(resolved.get("synopsis", ""))
		var unified_body: String = str(resolved.get("unified_body", ""))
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
		".title-page { text-align: center; padding: 3in 0; page-break-after: always; break-after: page; }",
		".chapter { font-weight: bold; font-size: 14pt; margin: 1.5em 0 0.8em; page-break-after: avoid; break-after: avoid; }",
		".seq-heading { font-weight: bold; color: #b45309; margin-top: 1.2em; page-break-after: avoid; break-after: avoid; }",
		".scene-heading { font-weight: bold; text-transform: uppercase; margin-top: 1em; page-break-after: avoid; break-after: avoid; }",
		".character { margin-left: 2in; margin-top: 0.8em; page-break-after: avoid; break-after: avoid; }",
		".parenthetical { margin-left: 1.5in; font-style: italic; page-break-after: avoid; break-after: avoid; }",
		".dialogue { margin-left: 1in; margin-right: 1in; }",
		".dual-dialogue { display: flex; gap: 0.35in; align-items: flex-start; margin-top: 0.8em; break-inside: avoid; page-break-inside: avoid; }",
		".dual-column { flex: 1 1 50%; min-width: 0; }",
		".dual-column .character { margin-left: 0.6in; margin-top: 0; }",
		".dual-column .parenthetical { margin-left: 0.3in; }",
		".dual-column .dialogue { margin-left: 0; margin-right: 0; }",
		".centered { text-align: center; margin-top: 0.8em; }",
		".lyric { font-style: italic; margin-left: 1in; margin-right: 1in; }",
		".transition { text-align: right; font-weight: bold; margin-top: 0.8em; }",
		".page-break { page-break-before: always; break-before: page; height: 0; margin: 0; padding: 0; }",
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
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
		var tag_line: String = str(resolved.get("entity_tag_line", ""))
		if not tag_line.is_empty():
			parts.append("<p class=\"note\">%s</p>" % _escape_html(tag_line))
		var unified_body: String = str(resolved.get("unified_body", ""))
		if not unified_body.is_empty():
			parts.append(_fountain_to_html_blocks(unified_body))
	parts.append("</body></html>")
	return "\n".join(parts)


## Paginates a project's screenplay onto US Letter Courier 12pt pages.
static func paginate_project_screenplay(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en",
	options: Dictionary = {}
) -> Array[Dictionary]:
	var tp: Dictionary = _get_title_page(project).duplicate(true)
	if str(tp.get("title", "")).strip_edges().is_empty():
		tp["title"] = str(project.get("title", "Untitled")).strip_edges()
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	for beat: Dictionary in beats:
		var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
		beat["formatted_heading"] = format_beat_heading(
			str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, lang
		)
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
		beat["unified_body"] = str(resolved.get("unified_body", ""))
	var elements: Array[Dictionary] = ScreenplayPaginatorCls.build_project_elements(
		options, beats, beat_scripts
	)
	return ScreenplayPaginatorCls.paginate_elements(elements, tp, options)


## Exports a project's screenplay as a native US Letter Courier 12pt PDF 1.4 byte array.
static func export_project_pdf(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en",
	options: Dictionary = {}
) -> PackedByteArray:
	var tp: Dictionary = _get_title_page(project)
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	var author: String = str(tp.get("author", "")).strip_edges()
	var pages: Array[Dictionary] = paginate_project_screenplay(
		project, chapter_filter_id, lang, options
	)
	return PdfWriterCls.build_pdf(pages, {
		"title": title,
		"author": author,
		"creator": "KGB Agent"
	})


## Parses Fountain screenplay body text into structured dialogue, action, and heading blocks.
static func parse_fountain_blocks(fountain_text: String) -> Array[Dictionary]:
	var tokens: Array[Dictionary] = parse_fountain_ast(fountain_text)
	var blocks: Array[Dictionary] = []
	var current_char: String = ""
	var current_paren: String = ""
	var current_dual: bool = false
	for tok: Dictionary in tokens:
		var ttype: String = str(tok.get("type", "action"))
		var text: String = str(tok.get("text", ""))
		match ttype:
			"blank":
				current_char = ""
				current_paren = ""
				current_dual = false
			"boneyard", "section":
				continue
			"seq_heading", "transition", "page_break":
				current_char = ""
				current_paren = ""
				current_dual = false
				blocks.append(_make_block(ttype, "", "", "", text))
			"scene_heading":
				current_char = ""
				current_paren = ""
				current_dual = false
				blocks.append(
					_make_block(ttype, "", "", "", text, false, str(tok.get("scene_number", "")))
				)
			"synopsis", "note":
				var note_raw: String = str(tok.get("raw", "")).strip_edges()
				blocks.append(
					_make_block("note", "", "", "", note_raw if not note_raw.is_empty() else text)
				)
			"character":
				current_char = text
				current_paren = ""
				current_dual = bool(tok.get("dual", false))
			"parenthetical":
				current_paren = text if current_paren.is_empty() else current_paren + " " + text
				current_dual = current_dual or bool(tok.get("dual", false))
			"dialogue":
				var is_dual_dlg: bool = current_dual or bool(tok.get("dual", false))
				blocks.append(_make_block("dialogue", current_char, current_paren, text, text, is_dual_dlg))
				current_paren = ""
			"centered", "lyric", "action":
				blocks.append(_make_block(ttype, "", "", "", text))
			_:
				blocks.append(_make_block("action", "", "", "", text))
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
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
		var unified_body: String = str(resolved.get("unified_body", ""))
		var blocks: Array[Dictionary] = parse_fountain_blocks(unified_body)
		var dialogue: Array[Dictionary] = []
		for blk: Dictionary in blocks:
			if str(blk.get("type", "")) == "dialogue":
				dialogue.append({
					"character": str(blk.get("character", "")),
					"parenthetical": str(blk.get("parenthetical", "")),
					"line": str(blk.get("line", "")),
					"dual": bool(blk.get("dual", false))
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
			"synopsis": str(resolved.get("synopsis", "")),
			"notes": str(resolved.get("notes", "")),
			"tags": resolved.get("tags", []),
			"links": resolved.get("links", []),
			"entity_tags": resolved.get(
				"entity_tags", EntityRegistryCls.make_empty_entity_tags()
			),
			"entity_slugs": resolved.get("entity_slugs", []),
			"entity_names": resolved.get("entity_names", []),
			"entity_tag_line": str(resolved.get("entity_tag_line", "")),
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
	var use_lang: String = "ru" if lang == "ru" else "en"
	var rows: Array[String] = [
		"seq_code,beat_uid,chapter,chapter_num,act,beat_ids,"
		+ "block_type,character,parenthetical,text,synopsis,entity_tags,line_id,locale,dual,scene_number"
	]
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = collect_project_beats(project, chapter_filter_id)
	var registry: Dictionary = LineIdRegistryCls.ensure_project_registry(project)
	var used_node_ids: Dictionary = {}
	var beat_node_ids: Array[String] = []
	var beat_reg_keys: Array[String] = []
	var active_reg_keys: Dictionary = {}
	for idx: int in range(beats.size()):
		var b_item: Dictionary = beats[idx]
		var ch_id: String = str(b_item.get("chapter_id", "")).strip_edges()
		var buid: String = str(b_item.get("beat_uid", "")).strip_edges()
		if buid.is_empty():
			buid = "b_idx_%d" % (idx + 1)
		var base_nid: String = LineIdRegistryCls.make_beat_node_id(buid, idx)
		var nid: String = base_nid
		var suffix: int = 2
		while used_node_ids.has(nid):
			nid = "%s_%d" % [base_nid, suffix]
			suffix += 1
		used_node_ids[nid] = true
		beat_node_ids.append(nid)
		var base_key: String = "%s::%s" % [ch_id, buid]
		var reg_key: String = base_key
		if active_reg_keys.has(reg_key):
			reg_key = "%s::%s" % [base_key, nid]
		active_reg_keys[reg_key] = true
		beat_reg_keys.append(reg_key)
	var used_line_ids: Dictionary = LineIdRegistryCls.collect_used_line_ids(
		registry, active_reg_keys
	)
	var empty_links: Array[Dictionary] = []
	for idx: int in range(beats.size()):
		var beat: Dictionary = beats[idx]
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
		var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
		var synopsis: String = str(resolved.get("synopsis", ""))
		var entity_tags_cell: String = str(resolved.get("entity_tag_line", ""))
		if entity_tags_cell.is_empty():
			var slug_arr: Array[String] = _to_string_array(resolved.get("entity_slugs"))
			entity_tags_cell = ";".join(PackedStringArray(slug_arr))
		var unified_body: String = str(resolved.get("unified_body", ""))
		var blocks: Array[Dictionary] = parse_fountain_blocks(unified_body)
		LineIdRegistryCls.reconcile_beat(
			registry, beat_reg_keys[idx], beat_node_ids[idx],
			blocks, empty_links, used_line_ids, false, idx
		)
		if blocks.is_empty():
			var heading: String = format_beat_heading(
				seq_code, str(beat.get("custom_title", "")), bids, use_lang
			)
			rows.append(_format_csv_row([
				seq_code, beat_uid, ch_title, ch_num, act_num, bid_cell,
				"beat", "", "", heading, synopsis, entity_tags_cell, "", use_lang, "false", ""
			]))
			continue
		for blk: Dictionary in blocks:
			var dual_cell: String = "true" if bool(blk.get("dual", false)) else "false"
			rows.append(_format_csv_row([
				seq_code, beat_uid, ch_title, ch_num, act_num, bid_cell,
				str(blk.get("type", "action")), str(blk.get("character", "")),
				str(blk.get("parenthetical", "")), str(blk.get("text", "")),
				synopsis, entity_tags_cell, str(blk.get("line_id", "")), use_lang,
				dual_cell, str(blk.get("scene_number", ""))
			]))
	return "\r\n".join(rows) + "\r\n"


## Creates a single parsed Fountain block dictionary.
static func _make_block(
	block_type: String,
	character: String,
	parenthetical: String,
	line: String,
	text: String,
	dual: bool = false,
	scene_number: String = ""
) -> Dictionary:
	return {
		"type": block_type,
		"character": character,
		"parenthetical": parenthetical,
		"line": line,
		"text": text,
		"dual": dual,
		"scene_number": scene_number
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


## Returns true if a CSV field starts with a spreadsheet formula trigger character.
static func _has_csv_formula_prefix(value: String) -> bool:
	if value.is_empty():
		return false
	if CSV_FORMULA_PREFIXES.contains(value.left(1)):
		return true
	var trimmed: String = value.lstrip(" \t")
	return not trimmed.is_empty() and CSV_FORMULA_PREFIXES.contains(trimmed.left(1))


## Escapes a single CSV field according to RFC 4180 and neutralizes formula prefixes.
static func _csv_escape(value: String) -> String:
	var safe_value: String = "'" + value if _has_csv_formula_prefix(value) else value
	if (
		safe_value.contains(",")
		or safe_value.contains("\"")
		or safe_value.contains("\n")
		or safe_value.contains("\r")
	):
		return "\"%s\"" % safe_value.replace("\"", "\"\"")
	return safe_value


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
		if not _is_seq_code_used(candidate, used_codes):
			return candidate
	var extra: int = 1
	while _is_seq_code_used("%sX%d" % [base, extra], used_codes):
		extra += 1
	return "%sX%d" % [base, extra]


## Returns a canonical comparison key for `code` (normalizing leading zeros on valid SEQ codes).
static func _seq_canonical_key(code: String) -> String:
	var trimmed: String = code.strip_edges()
	if trimmed.is_empty():
		return ""
	var parsed: Dictionary = _split_seq_code(trimmed)
	if bool(parsed.get("ok", false)):
		return "%d:%s" % [int(parsed.get("num", -1)), str(parsed.get("suffix", ""))]
	return trimmed.to_upper()


## Records `code` (both raw and canonical) in `used_codes`.
static func _mark_seq_code_used(code: String, used_codes: Dictionary) -> void:
	var trimmed: String = code.strip_edges()
	if trimmed.is_empty():
		return
	used_codes[trimmed] = true
	var canon: String = _seq_canonical_key(trimmed)
	if not canon.is_empty():
		used_codes["__canon__:" + canon] = true


## Returns true if `code` or its canonical form already exists in `used_codes`.
static func _is_seq_code_used(code: String, used_codes: Dictionary) -> bool:
	var trimmed: String = code.strip_edges()
	if trimmed.is_empty():
		return false
	if used_codes.has(trimmed):
		return true
	var canon: String = _seq_canonical_key(trimmed)
	return not canon.is_empty() and used_codes.has("__canon__:" + canon)


## Collects used SEQ codes across all chapters in `project` plus `chapter` (optionally excluding
## unlocked cells in `chapter` when renumbering that chapter).
static func _collect_used_seq_codes(
	project: Dictionary,
	chapter: Dictionary,
	exclude_unlocked_in_chapter: bool
) -> Dictionary:
	_collect_used_seq_codes_calls += 1
	var used: Dictionary = {}
	var target_ch_id: String = str(chapter.get("id", "")).strip_edges()
	var saw_chapter: bool = false
	var chapters_var: Variant = project.get("chapters")
	if chapters_var is Array:
		for ch_var: Variant in (chapters_var as Array):
			if not (ch_var is Dictionary):
				continue
			var ch_d: Dictionary = ch_var
			var is_target: bool = (
				ch_d == chapter
				or (not target_ch_id.is_empty()
					and str(ch_d.get("id", "")).strip_edges() == target_ch_id)
			)
			if is_target:
				saw_chapter = true
			_collect_chapter_seq_codes(ch_d, used, is_target and exclude_unlocked_in_chapter)
	if not saw_chapter and not chapter.is_empty():
		_collect_chapter_seq_codes(chapter, used, exclude_unlocked_in_chapter)
	return used


## Records used SEQ codes from all filled cells in `chapter` into `used`.
static func _collect_chapter_seq_codes(
	chapter: Dictionary,
	used: Dictionary,
	locked_only: bool
) -> void:
	var cells: Dictionary = _get_chapter_cells(chapter)
	for c_var: Variant in cells.values():
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		if not is_cell_filled(c_dict):
			continue
		if locked_only and not bool(c_dict.get("locked", false)):
			continue
		var code: String = str(c_dict.get("seq_code", "")).strip_edges()
		if not code.is_empty():
			_mark_seq_code_used(code, used)


## Extracts positive integer suffix from a `b_<n>` beat UID, or `0` if non-numeric.
static func _extract_beat_uid_num(buid: String) -> int:
	if not buid.begins_with("b_"):
		return 0
	var tail: String = buid.substr(2)
	if not tail.is_valid_int():
		return 0
	var num: int = tail.to_int()
	return num if num > 0 else 0


## Scans existing beat UIDs across `project` and `chapter` and returns `{used, next_seq}`.
static func _scan_used_beat_uids(project: Dictionary, chapter: Dictionary) -> Dictionary:
	_scan_used_beat_uids_calls += 1
	var used: Dictionary = {}
	var next_seq: int = 1
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	for raw_k: Variant in beat_scripts.keys():
		var skey: String = str(raw_k).strip_edges()
		var sep_idx: int = skey.rfind("::")
		var buid: String = (
			skey.substr(sep_idx + 2).strip_edges() if sep_idx >= 0 else skey
		)
		if not buid.is_empty():
			used[buid] = true
			next_seq = maxi(next_seq, _extract_beat_uid_num(buid) + 1)
	var chapters_to_scan: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if chapters_var is Array:
		for ch_var: Variant in (chapters_var as Array):
			if ch_var is Dictionary:
				chapters_to_scan.append(ch_var)
	if not chapter.is_empty() and not chapters_to_scan.has(chapter):
		chapters_to_scan.append(chapter)
	for ch_d: Dictionary in chapters_to_scan:
		var cells: Dictionary = _get_chapter_cells(ch_d)
		for c_var: Variant in cells.values():
			if c_var is Dictionary:
				var buid: String = str((c_var as Dictionary).get("beat_uid", "")).strip_edges()
				if not buid.is_empty():
					used[buid] = true
					next_seq = maxi(next_seq, _extract_beat_uid_num(buid) + 1)
		var bank_var: Variant = ch_d.get("beat_bank")
		if bank_var is Array:
			for card_var: Variant in (bank_var as Array):
				if card_var is Dictionary:
					var buid: String = str(
						(card_var as Dictionary).get("beat_uid", "")
					).strip_edges()
					if not buid.is_empty():
						used[buid] = true
						next_seq = maxi(next_seq, _extract_beat_uid_num(buid) + 1)
	return {"used": used, "next_seq": next_seq}


## Populates a read-only beat-title snapshot on the main thread for worker-thread exporters.
static func set_beat_title_cache(beats_by_id: Dictionary) -> void:
	var snap: Dictionary = {}
	for k: Variant in beats_by_id.keys():
		var b_var: Variant = beats_by_id[k]
		if b_var is Dictionary:
			var bd: Dictionary = b_var
			var bid: int = int(k)
			snap[bid] = {
				"en": str(bd.get("title_en", "Beat #%d" % bid)),
				"ru": str(bd.get("title_ru", ""))
			}
	_beat_title_cache_mutex.lock()
	_beat_title_cache = snap
	_beat_title_cache_mutex.unlock()


## Safely looks up a beat title without circular preloads or off-thread SceneTree access.
static func _lookup_beat_title(beat_id: int, lang: String) -> String:
	_beat_title_cache_mutex.lock()
	var cache_ref: Dictionary = _beat_title_cache
	_beat_title_cache_mutex.unlock()
	var cached_var: Variant = cache_ref.get(beat_id)
	if cached_var is Dictionary:
		var cd: Dictionary = cached_var
		var out: String = str(cd.get("ru", "")) if lang == "ru" else ""
		var en_fallback: String = str(cd.get("en", "Beat #%d" % beat_id))
		return en_fallback if out.is_empty() else out
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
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


## Returns true if `trimmed` looks like a Fountain 1.1 scene heading (EN or RU, incl. `EST.` and forced `.`).
static func is_scene_heading(trimmed: String) -> bool:
	var up: String = trimmed.to_upper()
	for prefix: String in [
		"INT.", "EXT.", "EST.", "INT ", "EXT ", "EST ",
		"INT./EXT.", "INT/EXT.", "INT/EXT ", "I/E.", "I/E ",
		"ИНТ.", "НАТ.", "ИНТ./НАТ.", "ИНТ/НАТ"
	]:
		if up.begins_with(prefix):
			return true
	if up == "INT/EXT" or up == "I/E":
		return true
	return trimmed.begins_with(".") and not trimmed.begins_with("..") and trimmed.length() > 1


## Returns true if `trimmed` looks like a Fountain transition line.
static func is_transition(trimmed: String) -> bool:
	if trimmed.begins_with(">") and not trimmed.ends_with("<"):
		return true
	if trimmed.ends_with("TO:") and trimmed == trimmed.to_upper():
		return true
	return _NON_TO_TRANSITION_SET.has(trimmed)


## Returns true if `trimmed` is a `SEQ.`, scene heading, or transition line.
static func is_seq_or_heading_or_transition(trimmed: String) -> bool:
	return is_seq_heading(trimmed) or is_scene_heading(trimmed) or is_transition(trimmed)


## Returns true if `trimmed` is a Fountain 1.1 character cue (supports `@` forced and lookahead).
static func is_character_cue(
	trimmed: String,
	prev_blank: bool,
	next_non_blank: bool = true
) -> bool:
	if not prev_blank or not next_non_blank or trimmed.is_empty() or trimmed.length() > 64:
		return false
	if is_seq_or_heading_or_transition(trimmed) or is_page_break(trimmed) or is_centered(trimmed):
		return false
	if (
		trimmed.begins_with("=") or trimmed.begins_with("[[") or trimmed.begins_with("#")
		or trimmed.begins_with("(") or trimmed.begins_with(">")
		or trimmed.begins_with("!") or trimmed.begins_with("~")
	):
		return false
	if trimmed.begins_with("@"):
		var forced_name: String = trimmed.substr(1).strip_edges()
		if forced_name.ends_with("^"):
			forced_name = forced_name.substr(0, forced_name.length() - 1).strip_edges()
		return not forced_name.is_empty()
	var stripped: String = trimmed
	if stripped.ends_with("^"):
		stripped = stripped.substr(0, stripped.length() - 1).strip_edges()
	var paren_idx: int = stripped.find("(")
	var name_part: String = (
		stripped.substr(0, paren_idx).strip_edges() if paren_idx > 0 else stripped
	)
	var has_letter: bool = false
	for i: int in range(name_part.length()):
		var ch: String = name_part.substr(i, 1)
		if ch != ch.to_upper():
			return false
		if ch != ch.to_lower():
			has_letter = true
	return has_letter


## Returns true if `trimmed` is a Fountain page break (`===` or more `=` characters).
static func is_page_break(trimmed: String) -> bool:
	if trimmed.length() < 3:
		return false
	for i: int in range(trimmed.length()):
		if trimmed.substr(i, 1) != "=":
			return false
	return true


## Returns true if `trimmed` is a Fountain parenthetical line `(like this)`.
static func is_parenthetical(trimmed: String) -> bool:
	return trimmed.begins_with("(") and trimmed.ends_with(")") and trimmed.length() >= 2


## Returns true if `trimmed` is a Fountain synopsis line (`= summary`, excluding page breaks).
static func is_synopsis(trimmed: String) -> bool:
	return trimmed.begins_with("=") and not is_page_break(trimmed)


## Returns true if `trimmed` is a centered Fountain line (`>text<`).
static func is_centered(trimmed: String) -> bool:
	return trimmed.begins_with(">") and trimmed.ends_with("<") and trimmed.length() > 2


## Extracts a normalized uppercase scene prefix (`INT. `, `EXT. `, `EST. `, `INT./EXT. `, `I/E. `).
static func extract_scene_prefix(raw_line: String) -> String:
	var up: String = raw_line.strip_edges().to_upper()
	if up.begins_with("INT./EXT.") or up.begins_with("INT/EXT.") or up.begins_with("INT/EXT ") or up == "INT/EXT":
		return "INT./EXT. "
	if up.begins_with("I/E.") or up.begins_with("I/E ") or up == "I/E":
		return "I/E. "
	if up.begins_with("EST.") or up.begins_with("EST "):
		return "EST. "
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


## Escapes `[` to `[lb]` and formats inline `[[notes]]` and Fountain 1.1 emphasis for BBCode.
static func _format_inline_bbcode(text: String) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var idx: int = 0
	var length: int = text.length()
	while idx < length:
		var open_pos: int = text.find("[[", idx)
		if open_pos < 0:
			var seg_tail: String = text if idx == 0 else text.substr(idx)
			_append_bbcode_runs(parts, seg_tail)
			break
		if open_pos > idx:
			_append_bbcode_runs(parts, text.substr(idx, open_pos - idx))
		var close_pos: int = text.find("]]", open_pos + 2)
		if close_pos < 0:
			_append_bbcode_runs(parts, text.substr(open_pos))
			break
		var note_inner: String = text.substr(open_pos + 2, close_pos - open_pos - 2)
		parts.append("[i][color=#6EE7B7][lb][lb]%s]][/color][/i]" % note_inner.replace("[", "[lb]"))
		idx = close_pos + 2
	return "".join(parts)


## Appends BBCode-escaped and styled emphasis runs for a non-note segment into `parts`.
static func _append_bbcode_runs(parts: PackedStringArray, seg: String) -> void:
	var runs: Array[Dictionary] = parse_inline_emphasis_runs(seg)
	for run: Dictionary in runs:
		var escaped: String = str(run.get("text", "")).replace("[", "[lb]")
		var is_b: bool = bool(run.get("bold", false))
		var is_i: bool = bool(run.get("italic", false))
		var is_u: bool = bool(run.get("underline", false))
		if not is_b and not is_i and not is_u:
			parts.append(escaped)
			continue
		if is_b:
			parts.append("[b]")
		if is_i:
			parts.append("[i]")
		if is_u:
			parts.append("[u]")
		parts.append(escaped)
		if is_u:
			parts.append("[/u]")
		if is_i:
			parts.append("[/i]")
		if is_b:
			parts.append("[/b]")


## Formats inline Fountain 1.1 emphasis for printable HTML (strips inline `[[notes]]`).
static func _format_inline_html(text: String) -> String:
	var no_notes: String = _strip_inline_notes(text)
	var runs: Array[Dictionary] = parse_inline_emphasis_runs(no_notes)
	if runs.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for run: Dictionary in runs:
		var escaped: String = _escape_html(str(run.get("text", "")))
		var is_b: bool = bool(run.get("bold", false))
		var is_i: bool = bool(run.get("italic", false))
		var is_u: bool = bool(run.get("underline", false))
		if not is_b and not is_i and not is_u:
			parts.append(escaped)
			continue
		if is_b:
			parts.append("<strong>")
		if is_i:
			parts.append("<em>")
		if is_u:
			parts.append("<u>")
		parts.append(escaped)
		if is_u:
			parts.append("</u>")
		if is_i:
			parts.append("</em>")
		if is_b:
			parts.append("</strong>")
	return "".join(parts)


## Removes inline `[[...]]` notes from printable HTML text.
static func _strip_inline_notes(text: String) -> String:
	if not text.contains("[["):
		return text.strip_edges()
	var parts: PackedStringArray = PackedStringArray()
	var idx: int = 0
	var length: int = text.length()
	while idx < length:
		var open_pos: int = text.find("[[", idx)
		if open_pos < 0:
			parts.append(text.substr(idx))
			break
		if open_pos > idx:
			parts.append(text.substr(idx, open_pos - idx))
		var close_pos: int = text.find("]]", open_pos + 2)
		if close_pos < 0:
			parts.append(text.substr(open_pos))
			break
		idx = close_pos + 2
	return "".join(parts).strip_edges()


## Tokenizes Fountain inline emphasis (`***`, `**`, `*`, `_`, `\*`, `\**`, `\***`, `\_`) in O(L).
static func parse_inline_emphasis_runs(text: String) -> Array[Dictionary]:
	if text.is_empty():
		return []
	if not text.contains("*") and not text.contains("_") and not text.contains("\\"):
		return [{"text": text, "bold": false, "italic": false, "underline": false}]
	var runs: Array[Dictionary] = []
	_parse_emphasis_delimiter_stack(text, runs)
	return runs


## Single-pass O(L) delimiter-stack emphasis tokenizer supporting nesting, escapes, and whitespace rules.
static func _parse_emphasis_delimiter_stack(text: String, runs: Array[Dictionary]) -> void:
	_metrics_mutex.lock()
	_parse_emphasis_scan_calls += 1
	_metrics_mutex.unlock()
	var tok_kind: PackedInt32Array = PackedInt32Array()
	var tok_text: Array[String] = []
	var tok_rem: PackedInt32Array = PackedInt32Array()
	var tok_flags: PackedInt32Array = PackedInt32Array()
	var tok_open_b: PackedInt32Array = PackedInt32Array()
	var tok_open_i: PackedInt32Array = PackedInt32Array()
	var tok_open_u: PackedInt32Array = PackedInt32Array()
	var tok_close_b: PackedInt32Array = PackedInt32Array()
	var tok_close_i: PackedInt32Array = PackedInt32Array()
	var tok_close_u: PackedInt32Array = PackedInt32Array()
	var plain_chunks: PackedStringArray = PackedStringArray()
	var plain_start: int = 0
	var i: int = 0
	var n: int = text.length()
	while i < n:
		var code: int = text.unicode_at(i)
		if code == 92 and i + 1 < n:
			var next_code: int = text.unicode_at(i + 1)
			if next_code == 42:
				if i > plain_start:
					plain_chunks.append(text.substr(plain_start, i - plain_start))
				var k: int = i + 1
				while k < n and text.unicode_at(k) == 42:
					k += 1
				plain_start = i + 1
				i = k
				continue
			if next_code == 95:
				if i > plain_start:
					plain_chunks.append(text.substr(plain_start, i - plain_start))
				plain_start = i + 1
				i += 2
				continue
		if code == 42:
			if i > plain_start:
				plain_chunks.append(text.substr(plain_start, i - plain_start))
			if not plain_chunks.is_empty():
				tok_kind.append(0)
				tok_text.append("".join(plain_chunks))
				tok_rem.append(0)
				tok_flags.append(0)
				tok_open_b.append(0)
				tok_open_i.append(0)
				tok_open_u.append(0)
				tok_close_b.append(0)
				tok_close_i.append(0)
				tok_close_u.append(0)
				plain_chunks.clear()
			var run_start: int = i
			while i < n and text.unicode_at(i) == 42:
				i += 1
			var run_len: int = i - run_start
			var prev_space: bool = run_start == 0 or _is_space_code(text.unicode_at(run_start - 1))
			var next_space: bool = i >= n or _is_space_code(text.unicode_at(i))
			var flags: int = (1 if not next_space else 0) | (2 if not prev_space else 0)
			tok_kind.append(1)
			tok_text.append("")
			tok_rem.append(run_len)
			tok_flags.append(flags)
			tok_open_b.append(0)
			tok_open_i.append(0)
			tok_open_u.append(0)
			tok_close_b.append(0)
			tok_close_i.append(0)
			tok_close_u.append(0)
			plain_start = i
			continue
		if code == 95:
			var run_start_u: int = i
			while i < n and text.unicode_at(i) == 95:
				i += 1
			if i - run_start_u == 1:
				var prev_word: bool = (
					run_start_u > 0 and _is_word_char(text.substr(run_start_u - 1, 1))
				)
				var next_word: bool = i < n and _is_word_char(text.substr(i, 1))
				var prev_space_u: bool = (
					run_start_u == 0 or _is_space_code(text.unicode_at(run_start_u - 1))
				)
				var next_space_u: bool = i >= n or _is_space_code(text.unicode_at(i))
				var can_open_u: bool = not prev_word and not next_space_u
				var can_close_u: bool = not next_word and not prev_space_u
				if can_open_u or can_close_u:
					if run_start_u > plain_start:
						plain_chunks.append(text.substr(plain_start, run_start_u - plain_start))
					if not plain_chunks.is_empty():
						tok_kind.append(0)
						tok_text.append("".join(plain_chunks))
						tok_rem.append(0)
						tok_flags.append(0)
						tok_open_b.append(0)
						tok_open_i.append(0)
						tok_open_u.append(0)
						tok_close_b.append(0)
						tok_close_i.append(0)
						tok_close_u.append(0)
						plain_chunks.clear()
					var u_flags: int = (1 if can_open_u else 0) | (2 if can_close_u else 0)
					tok_kind.append(2)
					tok_text.append("")
					tok_rem.append(1)
					tok_flags.append(u_flags)
					tok_open_b.append(0)
					tok_open_i.append(0)
					tok_open_u.append(0)
					tok_close_b.append(0)
					tok_close_i.append(0)
					tok_close_u.append(0)
					plain_start = i
			continue
		i += 1

	if n > plain_start:
		plain_chunks.append(text.substr(plain_start, n - plain_start))
	if not plain_chunks.is_empty():
		tok_kind.append(0)
		tok_text.append("".join(plain_chunks))
		tok_rem.append(0)
		tok_flags.append(0)
		tok_open_b.append(0)
		tok_open_i.append(0)
		tok_open_u.append(0)
		tok_close_b.append(0)
		tok_close_i.append(0)
		tok_close_u.append(0)
		plain_chunks.clear()

	# Phase 2: Match delimiters using stacks with O(L) worst-case watermark.
	var star_stack: PackedInt32Array = PackedInt32Array()
	var under_stack: PackedInt32Array = PackedInt32Array()
	var no_star2_below: int = 0
	var tok_count: int = tok_kind.size()
	for ci: int in range(tok_count):
		var kind: int = tok_kind[ci]
		if kind == 0:
			continue
		var flags: int = tok_flags[ci]
		var can_open: bool = (flags & 1) != 0
		var can_close: bool = (flags & 2) != 0
		if kind == 2:
			if can_close and not under_stack.is_empty():
				var oi_u: int = under_stack[under_stack.size() - 1]
				under_stack.resize(under_stack.size() - 1)
				while not star_stack.is_empty() and star_stack[star_stack.size() - 1] > oi_u:
					star_stack.resize(star_stack.size() - 1)
				if no_star2_below > star_stack.size():
					no_star2_below = star_stack.size()
				tok_rem[oi_u] = tok_rem[oi_u] - 1
				tok_rem[ci] = tok_rem[ci] - 1
				tok_open_u[oi_u] = tok_open_u[oi_u] + 1
				tok_close_u[ci] = tok_close_u[ci] + 1
			if can_open and tok_rem[ci] > 0:
				under_stack.append(ci)
		else:
			if can_close:
				while tok_rem[ci] > 0 and not star_stack.is_empty():
					var top_pos: int = star_stack.size() - 1
					var match_pos: int = top_pos
					if tok_rem[ci] == 2 and tok_rem[star_stack[top_pos]] == 1:
						var found_pos: int = -1
						var s: int = top_pos - 1
						while s >= no_star2_below:
							if tok_rem[star_stack[s]] >= 2:
								found_pos = s
								break
							s -= 1
						if found_pos >= 0:
							match_pos = found_pos
						else:
							no_star2_below = star_stack.size()
					var oi_s: int = star_stack[match_pos]
					var use: int = mini(mini(tok_rem[oi_s], tok_rem[ci]), 3)
					if match_pos < top_pos:
						star_stack.resize(match_pos + 1)
					while not under_stack.is_empty() and under_stack[under_stack.size() - 1] > oi_s:
						under_stack.resize(under_stack.size() - 1)
					tok_rem[oi_s] = tok_rem[oi_s] - use
					tok_rem[ci] = tok_rem[ci] - use
					if use == 3:
						tok_open_b[oi_s] = tok_open_b[oi_s] + 1
						tok_open_i[oi_s] = tok_open_i[oi_s] + 1
						tok_close_b[ci] = tok_close_b[ci] + 1
						tok_close_i[ci] = tok_close_i[ci] + 1
					elif use == 2:
						tok_open_b[oi_s] = tok_open_b[oi_s] + 1
						tok_close_b[ci] = tok_close_b[ci] + 1
					else:
						tok_open_i[oi_s] = tok_open_i[oi_s] + 1
						tok_close_i[ci] = tok_close_i[ci] + 1
					if tok_rem[oi_s] == 0:
						star_stack.resize(star_stack.size() - 1)
					if no_star2_below > star_stack.size():
						no_star2_below = star_stack.size()
			if can_open and tok_rem[ci] > 0:
				star_stack.append(ci)

	# Phase 3: Emit merged style runs in a single linear pass.
	var bold_depth: int = 0
	var italic_depth: int = 0
	var under_depth: int = 0
	for ci: int in range(tok_count):
		var kind: int = tok_kind[ci]
		if kind == 0:
			_push_style_run(
				runs, tok_text[ci], bold_depth > 0, italic_depth > 0, under_depth > 0
			)
		else:
			bold_depth -= tok_close_b[ci]
			italic_depth -= tok_close_i[ci]
			under_depth -= tok_close_u[ci]
			var rem: int = tok_rem[ci]
			if rem > 0:
				var ch: String = "*" if kind == 1 else "_"
				_push_style_run(
					runs, ch.repeat(rem), bold_depth > 0, italic_depth > 0, under_depth > 0
				)
			bold_depth += tok_open_b[ci]
			italic_depth += tok_open_i[ci]
			under_depth += tok_open_u[ci]


## Appends a non-empty style run to `runs`, merging with the previous run if styles match.
static func _push_style_run(
	runs: Array[Dictionary],
	text: String,
	bold: bool,
	italic: bool,
	underline: bool
) -> void:
	if text.is_empty():
		return
	if not runs.is_empty():
		var prev: Dictionary = runs[runs.size() - 1]
		if (
			bool(prev.get("bold", false)) == bold
			and bool(prev.get("italic", false)) == italic
			and bool(prev.get("underline", false)) == underline
		):
			prev["text"] = str(prev.get("text", "")) + text
			return
	runs.append({
		"text": text,
		"bold": bold,
		"italic": italic,
		"underline": underline
	})


## Returns true if Unicode codepoint `code` is ASCII whitespace.
static func _is_space_code(code: int) -> bool:
	return code == 32 or code == 9 or code == 10 or code == 13


## Returns true if `ch` is a Unicode letter or ASCII digit.
static func _is_word_char(ch: String) -> bool:
	if ch.is_empty():
		return false
	if ch != ch.to_lower() or ch != ch.to_upper():
		return true
	return ch >= "0" and ch <= "9"


## Splits a trailing Fountain 1.1 `#scene_number#` suffix from a scene heading line.
static func _split_scene_heading_number(text: String) -> Dictionary:
	var trimmed: String = text.strip_edges()
	if not trimmed.ends_with("#") or trimmed.length() < 4:
		return {"heading": trimmed, "scene_number": ""}
	var open_idx: int = trimmed.rfind("#", trimmed.length() - 2)
	if open_idx <= 0 or open_idx >= trimmed.length() - 2:
		return {"heading": trimmed, "scene_number": ""}
	var before_code: int = trimmed.unicode_at(open_idx - 1)
	if before_code != 32 and before_code != 9:
		return {"heading": trimmed, "scene_number": ""}
	var num: String = trimmed.substr(open_idx + 1, trimmed.length() - open_idx - 2).strip_edges()
	if num.is_empty():
		return {"heading": trimmed, "scene_number": ""}
	for i: int in range(num.length()):
		var c: int = num.unicode_at(i)
		var is_ok: bool = (
			(c >= 48 and c <= 57)
			or (c >= 65 and c <= 90)
			or (c >= 97 and c <= 122)
			or c == 45 or c == 46 or c == 95
		)
		if not is_ok:
			return {"heading": trimmed, "scene_number": ""}
	return {"heading": trimmed.substr(0, open_idx).strip_edges(), "scene_number": num}


## Creates a typed Fountain AST token dictionary.
static func _make_ast_token(
	tok_type: String,
	text: String,
	raw: String,
	dual: bool,
	level: int,
	forced: bool,
	scene_number: String = ""
) -> Dictionary:
	return {
		"type": tok_type,
		"text": text,
		"raw": raw,
		"dual": dual,
		"level": level,
		"forced": forced,
		"scene_number": scene_number
	}


## Strips single-line, inline, and multi-line `/* ... */` boneyards before AST classification.
static func _strip_boneyard_lines(raw_lines: PackedStringArray) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var in_boneyard: bool = false
	for raw_line: String in raw_lines:
		var had_boneyard: bool = in_boneyard
		var clean: String = ""
		var idx: int = 0
		var n: int = raw_line.length()
		while idx < n:
			if in_boneyard:
				var end_pos: int = raw_line.find("*/", idx)
				if end_pos < 0:
					idx = n
					break
				in_boneyard = false
				idx = end_pos + 2
			else:
				var start_pos: int = raw_line.find("/*", idx)
				if start_pos < 0:
					clean += raw_line.substr(idx)
					break
				had_boneyard = true
				clean += raw_line.substr(idx, start_pos - idx)
				in_boneyard = true
				idx = start_pos + 2
		if had_boneyard and clean.strip_edges().is_empty():
			entries.append({"kind": "boneyard", "raw": raw_line, "clean": ""})
		else:
			entries.append({"kind": "line", "raw": raw_line, "clean": clean})
	return entries


## Preprocesses standalone and inline multi-line `[[...]]` notes after boneyard stripping.
static func _preprocess_note_lines(entries: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var count: int = entries.size()
	var i: int = 0
	while i < count:
		var entry: Dictionary = entries[i]
		if str(entry.get("kind", "line")) != "line":
			out.append(entry)
			i += 1
			continue
		var clean: String = str(entry.get("clean", ""))
		var raw_line: String = str(entry.get("raw", ""))
		if not clean.contains("[["):
			out.append(entry)
			i += 1
			continue
		var trimmed: String = clean.strip_edges()
		if _is_standalone_note(trimmed):
			out.append({
				"kind": "note",
				"raw": raw_line,
				"clean": "",
				"note_text": trimmed.substr(2, trimmed.length() - 4).strip_edges()
			})
			i += 1
			continue
		# Check for an unclosed `[[` on this line that closes on a later line.
		var cur_clean: String = clean
		var raw_parts: PackedStringArray = PackedStringArray([raw_line])
		var scan_pos: int = 0
		var merged_any: bool = false
		var is_standalone_multi: bool = false
		var standalone_note_text: String = ""
		while true:
			var open_pos: int = cur_clean.find("[[", scan_pos)
			if open_pos < 0:
				break
			var close_pos: int = cur_clean.find("]]", open_pos + 2)
			if close_pos >= 0:
				scan_pos = close_pos + 2
				continue
			# Look ahead across subsequent non-boneyard lines for closing `]]`.
			var j: int = i + 1
			var found_j: int = -1
			var found_close: int = -1
			while j < count:
				var next_e: Dictionary = entries[j]
				if str(next_e.get("kind", "line")) == "boneyard":
					j += 1
					continue
				var next_c: String = str(next_e.get("clean", ""))
				var cpos: int = next_c.find("]]")
				if cpos >= 0:
					found_j = j
					found_close = cpos
					break
				j += 1
			if found_j < 0:
				break
			merged_any = true
			var prefix: String = cur_clean.substr(0, open_pos)
			var inner_lines: PackedStringArray = PackedStringArray()
			var first_seg: String = cur_clean.substr(open_pos + 2)
			if not first_seg.strip_edges().is_empty():
				inner_lines.append(first_seg.strip_edges())
			for k: int in range(i + 1, found_j):
				var mid_e: Dictionary = entries[k]
				raw_parts.append(str(mid_e.get("raw", "")))
				if str(mid_e.get("kind", "line")) == "line":
					var mid_c: String = str(mid_e.get("clean", "")).strip_edges()
					if not mid_c.is_empty():
						inner_lines.append(mid_c)
			var last_e: Dictionary = entries[found_j]
			raw_parts.append(str(last_e.get("raw", "")))
			var last_clean: String = str(last_e.get("clean", ""))
			var last_seg: String = last_clean.substr(0, found_close).strip_edges()
			if not last_seg.is_empty():
				inner_lines.append(last_seg)
			var suffix: String = last_clean.substr(found_close + 2)
			i = found_j
			if prefix.strip_edges().is_empty() and suffix.strip_edges().is_empty():
				is_standalone_multi = true
				standalone_note_text = "\n".join(inner_lines).strip_edges()
				break
			var inline_note: String = "[[%s]]" % " ".join(inner_lines)
			cur_clean = prefix + inline_note + suffix
			scan_pos = prefix.length() + inline_note.length()
		if is_standalone_multi:
			out.append({
				"kind": "note",
				"raw": "\n".join(raw_parts),
				"clean": "",
				"note_text": standalone_note_text
			})
		elif merged_any:
			out.append({
				"kind": "line",
				"raw": "\n".join(raw_parts),
				"clean": cur_clean
			})
		else:
			out.append(entry)
		i += 1
	return out


## Returns true if the next non-boneyard, non-note line after `idx` exists and is non-blank.
static func _has_next_non_blank_line(entries: Array[Dictionary], idx: int) -> bool:
	var j: int = idx + 1
	var count: int = entries.size()
	while j < count:
		var e: Dictionary = entries[j]
		var k: String = str(e.get("kind", "line"))
		if k == "boneyard" or k == "note":
			j += 1
			continue
		return not str(e.get("clean", "")).strip_edges().is_empty()
	return false


## Counts leading `#` characters (clamped to 1..6) on a Fountain section heading line.
static func _count_leading_hashes(trimmed: String) -> int:
	var lvl: int = 0
	while lvl < trimmed.length() and lvl < 6 and trimmed.substr(lvl, 1) == "#":
		lvl += 1
	return maxi(1, lvl)


## Returns true if `trimmed` is a standalone `[[note]]` line without trailing text.
static func _is_standalone_note(trimmed: String) -> bool:
	if not trimmed.begins_with("[[") or not trimmed.ends_with("]]") or trimmed.length() < 4:
		return false
	var first_close: int = trimmed.find("]]", 2)
	return first_close == trimmed.length() - 2


## Formats a project's title page metadata as Fountain header lines.
static func format_title_page_fountain(
	project: Dictionary,
	title_page_override: Dictionary = {}
) -> String:
	return "\n".join(_build_fountain_title_page(project, title_page_override))


## Returns true if `line` is a `# <type>:<slug>` Game Bible entity tag line.
static func is_entity_tag_line(line: String) -> bool:
	var trimmed: String = line.strip_edges()
	if not trimmed.begins_with("#"):
		return false
	var parts: PackedStringArray = trimmed.split("#", false)
	if parts.is_empty():
		return false
	for raw_part: String in parts:
		var token: String = raw_part.strip_edges()
		if token.is_empty():
			return false
		var colon_idx: int = token.find(":")
		if colon_idx <= 0 or colon_idx >= token.length() - 1:
			return false
		var etype: String = token.substr(0, colon_idx).strip_edges()
		if not EntityRegistryCls.ENTITY_TYPES.has(etype):
			return false
	return true


## Returns true if `trimmed` is an exported `[[Entities: ...]]` Fountain note line.
static func _is_import_entity_note_line(trimmed: String) -> bool:
	if trimmed.begins_with("[[") and trimmed.ends_with("]]") and trimmed.length() > 4:
		var inner: String = trimmed.substr(2, trimmed.length() - 4).strip_edges().to_lower()
		return inner.begins_with("entities:")
	return false


## Parses an explicit Fountain act heading (`# Act 1`, `# Act II`, `## Act 3`) to a 0-based index.
static func _parse_fountain_act_heading(trimmed: String) -> int:
	if not trimmed.begins_with("#") or trimmed.begins_with("###"):
		return -1
	var heading: String = trimmed
	while heading.begins_with("#"):
		heading = heading.substr(1)
	var lower: String = heading.strip_edges().to_lower()
	var rest: String = ""
	if lower.begins_with("act "):
		rest = lower.substr(4).strip_edges()
	elif lower.begins_with("акт "):
		rest = lower.substr(4).strip_edges()
	else:
		return -1
	if rest.is_empty():
		return -1
	var token: String = ""
	for i: int in range(rest.length()):
		var ch: String = rest.substr(i, 1)
		if ch in [" ", ":", "-", "—", "–", "."]:
			break
		token += ch
	const ACT_MAP: Dictionary = {
		"1": 0, "i": 0, "one": 0,
		"2": 1, "ii": 1, "two": 1,
		"3": 2, "iii": 2, "three": 2,
		"4": 3, "iv": 3, "four": 3,
		"5": 4, "v": 4, "five": 4
	}
	return int(ACT_MAP[token]) if ACT_MAP.has(token) else -1


## Computes balanced beat counts per act so imported beats spread evenly across available acts.
static func compute_act_beat_counts(total_beats: int, num_acts: int) -> Array[int]:
	var safe_acts: int = maxi(1, num_acts)
	var counts: Array[int] = []
	var base: int = maxi(0, total_beats) / safe_acts
	var rem: int = maxi(0, total_beats) % safe_acts
	for a: int in range(safe_acts):
		counts.append(base + (1 if a < rem else 0))
	return counts


## Merges optional `title_page_override` over project title-page metadata without mutating `project`.
static func _resolve_effective_title_page(
	project: Dictionary,
	title_page_override: Dictionary = {}
) -> Dictionary:
	var base_tp: Dictionary = _get_title_page(project)
	if title_page_override.is_empty():
		return base_tp
	var merged: Dictionary = base_tp.duplicate()
	for k_var: Variant in title_page_override.keys():
		merged[k_var] = title_page_override[k_var]
	return merged


## Builds Fountain title-page header lines from project metadata (incl. extended and custom keys).
static func _build_fountain_title_page(
	project: Dictionary,
	title_page_override: Dictionary = {}
) -> Array[String]:
	var tp: Dictionary = _resolve_effective_title_page(project, title_page_override)
	var lines: Array[String] = []
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	_append_fountain_title_field(lines, "Title", title, true)
	const STANDARD_FIELDS: Array = [
		["credit", "Credit", "Written by"],
		["author", "Author", ""],
		["screenplay_by", "Screenplay by", ""],
		["story_by", "Story by", ""],
		["based_on", "Based on", ""],
		["source", "Source", ""],
		["draft_date", "Draft date", ""],
		["contact", "Contact", ""],
		["copyright", "Copyright", ""],
		["notes", "Notes", ""]
	]
	var handled_keys: Dictionary = {"title": true}
	for field_spec: Array in STANDARD_FIELDS:
		var fkey: String = str(field_spec[0])
		var flabel: String = str(field_spec[1])
		var fdef: String = str(field_spec[2])
		handled_keys[fkey] = true
		var val: String = str(tp.get(fkey, fdef)).strip_edges()
		if not val.is_empty():
			_append_fountain_title_field(lines, flabel, val, false)
	var extra_keys: Array[String] = []
	for k_var: Variant in tp.keys():
		var k_str: String = str(k_var).strip_edges()
		if not k_str.is_empty() and not handled_keys.has(k_str):
			extra_keys.append(k_str)
	extra_keys.sort()
	for extra_k: String in extra_keys:
		var extra_v: String = str(tp.get(extra_k, "")).strip_edges()
		if not extra_v.is_empty():
			var extra_label: String = to_sentence_case(extra_k.replace("_", " "))
			_append_fountain_title_field(lines, extra_label, extra_v, false)
	lines.append("")
	return lines


## Appends a single-line or Fountain-indented multi-line title-page field to `lines`.
static func _append_fountain_title_field(
	lines: Array[String],
	label: String,
	value: String,
	allow_empty: bool = false
) -> void:
	var norm_val: String = value.replace("\r\n", "\n").replace("\r", "\n").strip_edges()
	if norm_val.is_empty():
		if allow_empty:
			lines.append("%s:" % label)
		return
	var parts: PackedStringArray = norm_val.split("\n")
	lines.append("%s: %s" % [label, parts[0].strip_edges()])
	for i: int in range(1, parts.size()):
		var cont: String = parts[i].strip_edges()
		if not cont.is_empty():
			lines.append("   %s" % cont)


## Builds HTML title-page block for printable screenplay export.
static func _build_html_title_page(tp: Dictionary, title: String) -> String:
	var credit: String = _escape_html(str(tp.get("credit", "Written by")).strip_edges())
	var author: String = _escape_html(str(tp.get("author", "")).strip_edges())
	var screenplay_by: String = _escape_html(str(tp.get("screenplay_by", "")).strip_edges())
	var story_by: String = _escape_html(str(tp.get("story_by", "")).strip_edges())
	var based_on_raw: String = str(tp.get("based_on", "")).strip_edges()
	var based_on: String = _escape_html(based_on_raw)
	var source: String = _escape_html(str(tp.get("source", "")).strip_edges())
	var draft_date: String = _escape_html(str(tp.get("draft_date", "")).strip_edges())
	var contact: String = _escape_html(str(tp.get("contact", "")).strip_edges())
	var copyright_s: String = _escape_html(str(tp.get("copyright", "")).strip_edges())
	var notes_s: String = _escape_html(str(tp.get("notes", "")).strip_edges())
	var html: String = "<div class=\"title-page\"><h1>%s</h1>" % _escape_html(title)
	if not author.is_empty():
		html += "<p>%s</p><p>%s</p>" % [credit, author]
	if not screenplay_by.is_empty():
		html += "<p>Screenplay by</p><p>%s</p>" % screenplay_by
	if not story_by.is_empty():
		html += "<p>Story by</p><p>%s</p>" % story_by
	if not based_on.is_empty():
		var based_lbl: String = (
			based_on if based_on_raw.to_lower().begins_with("based on")
			else "Based on %s" % based_on
		)
		html += "<p>%s</p>" % based_lbl
	if not source.is_empty():
		html += "<p>%s</p>" % source
	if not draft_date.is_empty():
		html += "<p>%s</p>" % draft_date
	if not contact.is_empty():
		html += "<p>%s</p>" % contact
	if not copyright_s.is_empty():
		html += "<p>%s</p>" % copyright_s
	if not notes_s.is_empty():
		html += "<p class=\"note\">%s</p>" % notes_s
	return html + "</div>"


## Converts Fountain body text into printable HTML driven by `parse_fountain_ast`.
static func _fountain_to_html_blocks(fountain_text: String) -> String:
	var tokens: Array[Dictionary] = parse_fountain_ast(fountain_text)
	var blocks: Array[String] = []
	var idx: int = 0
	var count: int = tokens.size()
	while idx < count:
		var tok: Dictionary = tokens[idx]
		var ttype: String = str(tok.get("type", "action"))
		if ttype in ["blank", "boneyard", "section", "synopsis", "note"]:
			idx += 1
			continue
		if ttype == "page_break":
			blocks.append("<div class=\"page-break\"></div>")
			idx += 1
			continue
		if ttype == "character" and not bool(tok.get("dual", false)):
			var left_grp: Dictionary = _collect_dialogue_group(tokens, idx)
			var left_tokens: Array[Dictionary] = left_grp["tokens"]
			var next_idx: int = int(left_grp["next_idx"])
			var peek_idx: int = _skip_blank_and_ignored(tokens, next_idx)
			if (
				peek_idx < count
				and str(tokens[peek_idx].get("type", "")) == "character"
				and bool(tokens[peek_idx].get("dual", false))
			):
				var right_grp: Dictionary = _collect_dialogue_group(tokens, peek_idx)
				var right_tokens: Array[Dictionary] = right_grp["tokens"]
				var left_html: String = _render_dialogue_group_html(left_tokens)
				var right_html: String = _render_dialogue_group_html(right_tokens)
				blocks.append(
					("<div class=\"dual-dialogue\"><div class=\"dual-column\">%s</div>"
					+ "<div class=\"dual-column\">%s</div></div>") % [left_html, right_html]
				)
				idx = int(right_grp["next_idx"])
				continue
			blocks.append(_render_dialogue_group_html(left_tokens))
			idx = next_idx
			continue
		var cls: String = _ast_type_to_html_class(ttype)
		var text: String = str(tok.get("text", ""))
		blocks.append("<p class=\"%s\">%s</p>" % [cls, _format_inline_html(text)])
		idx += 1
	return "\n".join(blocks)


## Escapes HTML special characters for safe printable export.
static func _escape_html(text: String) -> String:
	return (
		text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
		.replace("\"", "&quot;")
	)


## Collects one character cue plus its contiguous parenthetical/dialogue tokens.
static func _collect_dialogue_group(tokens: Array[Dictionary], start_idx: int) -> Dictionary:
	var group: Array[Dictionary] = [tokens[start_idx]]
	var j: int = start_idx + 1
	var count: int = tokens.size()
	while j < count:
		var ttype: String = str(tokens[j].get("type", ""))
		if ttype == "parenthetical" or ttype == "dialogue":
			group.append(tokens[j])
			j += 1
		else:
			break
	return {"tokens": group, "next_idx": j}


## Advances past blank and non-printing tokens (`boneyard`, `section`, `synopsis`, `note`).
static func _skip_blank_and_ignored(tokens: Array[Dictionary], start_idx: int) -> int:
	var j: int = start_idx
	var count: int = tokens.size()
	while j < count:
		var ttype: String = str(tokens[j].get("type", ""))
		if ttype in ["blank", "boneyard", "section", "synopsis", "note"]:
			j += 1
		else:
			break
	return j


## Renders a single character/parenthetical/dialogue token group as HTML paragraphs.
static func _render_dialogue_group_html(group_tokens: Array[Dictionary]) -> String:
	var parts: Array[String] = []
	for tok: Dictionary in group_tokens:
		var ttype: String = str(tok.get("type", "dialogue"))
		var cls: String = _ast_type_to_html_class(ttype)
		parts.append("<p class=\"%s\">%s</p>" % [cls, _format_inline_html(str(tok.get("text", "")))])
	return "\n".join(parts)


## Maps an AST token type string to its printable HTML CSS class name.
static func _ast_type_to_html_class(ttype: String) -> String:
	match ttype:
		"seq_heading": return "seq-heading"
		"scene_heading": return "scene-heading"
		"character": return "character"
		"parenthetical": return "parenthetical"
		"dialogue": return "dialogue"
		"transition": return "transition"
		"centered": return "centered"
		"lyric": return "lyric"
		_: return "action"


## Counts Final Draft US Letter printable lines from AST tokens (handling dual dialogue and breaks).
static func _count_ast_print_lines(tokens: Array[Dictionary]) -> int:
	var total: int = 0
	var idx: int = 0
	var count: int = tokens.size()
	while idx < count:
		var tok: Dictionary = tokens[idx]
		var ttype: String = str(tok.get("type", "action"))
		if ttype in ["blank", "boneyard", "section", "synopsis", "note"]:
			idx += 1
			continue
		if ttype == "page_break":
			if total > 0:
				var rem: int = total % LINES_PER_PAGE
				if rem != 0:
					total += LINES_PER_PAGE - rem
			idx += 1
			continue
		if ttype == "character" and not bool(tok.get("dual", false)):
			var left_grp: Dictionary = _collect_dialogue_group(tokens, idx)
			var left_tokens: Array[Dictionary] = left_grp["tokens"]
			var next_idx: int = int(left_grp["next_idx"])
			var peek_idx: int = _skip_blank_and_ignored(tokens, next_idx)
			if (
				peek_idx < count
				and str(tokens[peek_idx].get("type", "")) == "character"
				and bool(tokens[peek_idx].get("dual", false))
			):
				var right_grp: Dictionary = _collect_dialogue_group(tokens, peek_idx)
				var right_tokens: Array[Dictionary] = right_grp["tokens"]
				total += 1 + maxi(
					_count_dialogue_group_lines(left_tokens),
					_count_dialogue_group_lines(right_tokens)
				)
				idx = int(right_grp["next_idx"])
				continue
			total += 1 + _count_dialogue_group_lines(left_tokens)
			idx = next_idx
			continue
		var text: String = str(tok.get("text", ""))
		match ttype:
			"seq_heading", "scene_heading":
				total += 1 + _wrapped_line_count(text, 60)
			"transition":
				total += 1 + _wrapped_line_count(text, 60)
			"lyric":
				total += _wrapped_line_count(text, 35)
			"centered":
				total += 1 + _wrapped_line_count(text, 60)
			"character":
				total += 1 + _wrapped_line_count(text, 38)
			"parenthetical":
				total += _wrapped_line_count(text, 25)
			"dialogue":
				total += _wrapped_line_count(text, 35)
			_:
				total += 1 + _wrapped_line_count(text, 60)
		idx += 1
	return total


## Counts wrapped line height of one character/parenthetical/dialogue group.
static func _count_dialogue_group_lines(group_tokens: Array[Dictionary]) -> int:
	var lines_sum: int = 0
	for tok: Dictionary in group_tokens:
		var ttype: String = str(tok.get("type", "dialogue"))
		var text: String = str(tok.get("text", ""))
		if ttype == "character":
			lines_sum += _wrapped_line_count(text, 38)
		elif ttype == "parenthetical":
			lines_sum += _wrapped_line_count(text, 25)
		else:
			lines_sum += _wrapped_line_count(text, 35)
	return lines_sum


## Returns how many US Letter Courier 12pt lines `text` occupies at `chars_per_line`.
static func _wrapped_line_count(text: String, chars_per_line: int) -> int:
	var clean_len: int = text.strip_edges().length()
	if clean_len <= 0:
		return 1
	return maxi(1, int(ceil(float(clean_len) / float(maxi(1, chars_per_line)))))


## Parses Fountain 1.1 title-page key-value block (single-line and indented multi-line values).
static func _parse_fountain_title_page_block(
	lines: PackedStringArray,
	fallback_title: String
) -> Dictionary:
	var tp: Dictionary = _make_empty_title_page(fallback_title)
	var idx: int = 0
	var matched_any: bool = false
	var in_title_key: bool = false
	var last_key: String = ""
	while idx < lines.size():
		var raw: String = lines[idx]
		var trimmed: String = raw.strip_edges()
		if trimmed.is_empty():
			if matched_any:
				idx += 1
				break
			idx += 1
			continue
		if (raw.begins_with(" ") or raw.begins_with("\t")) and in_title_key:
			if not last_key.is_empty():
				var existing: String = str(tp.get(last_key, ""))
				tp[last_key] = trimmed if existing.is_empty() else (existing + "\n" + trimmed)
			idx += 1
			continue
		if is_seq_or_heading_or_transition(trimmed):
			break
		if trimmed.begins_with("#") or trimmed.begins_with("=") or trimmed.begins_with("[["):
			break
		var colon: int = trimmed.find(":")
		if colon <= 0:
			break
		var key: String = trimmed.substr(0, colon).strip_edges().to_lower()
		var val: String = trimmed.substr(colon + 1).strip_edges()
		if not matched_any and val.is_empty():
			var has_cont: bool = (
				idx + 1 < lines.size()
				and not lines[idx + 1].strip_edges().is_empty()
				and (lines[idx + 1].begins_with(" ") or lines[idx + 1].begins_with("\t"))
			)
			if not has_cont:
				break
		var mapped: String = _map_fountain_title_key(key)
		if mapped.is_empty():
			if not _is_unknown_fountain_title_key(trimmed, val, lines, idx):
				break
			var parts: PackedStringArray = key.split(" ", false)
			mapped = "_".join(parts)
		if mapped.is_empty():
			break
		tp[mapped] = val
		last_key = mapped
		in_title_key = true
		matched_any = true
		idx += 1
	return {"title_page": tp, "body_start": idx if matched_any else 0}


## Returns true if a non-mapped `Key: Value` line is a valid Fountain 1.1 custom title-page key.
static func _is_unknown_fountain_title_key(
	trimmed: String,
	val: String,
	lines: PackedStringArray,
	idx: int
) -> bool:
	if trimmed.begins_with("#") or trimmed.begins_with("/*"):
		return false
	if is_seq_heading(trimmed) or is_scene_heading(trimmed):
		return false
	if val.is_empty():
		var has_indented_next: bool = false
		if idx + 1 < lines.size():
			var next_raw: String = lines[idx + 1]
			has_indented_next = (
				(next_raw.begins_with("   ") or next_raw.begins_with("\t"))
				and not next_raw.strip_edges().is_empty()
			)
		if not has_indented_next:
			return false
	return true


## Maps Fountain title-page key names to normalized `script.title_page` dictionary keys.
static func _map_fountain_title_key(raw_key: String) -> String:
	match raw_key:
		"title": return "title"
		"credit": return "credit"
		"author", "authors": return "author"
		"screenplay by", "screenplay": return "screenplay_by"
		"story by", "story": return "story_by"
		"based on": return "based_on"
		"draft date", "date": return "draft_date"
		"source": return "source"
		"contact": return "contact"
		"copyright": return "copyright"
		"notes": return "notes"
		_: return ""


## Splits a `SEQ. <code> — <title>` heading line into `{seq_code, title}` for import.
static func _parse_import_seq_line(line: String) -> Dictionary:
	var rest: String = line.strip_edges().substr(4).strip_edges()
	if rest.is_empty():
		return {"seq_code": "", "title": ""}
	for sep: String in [" — ", "—", " – ", "–", " - ", ": ", ":"]:
		var sep_idx: int = rest.find(sep)
		if sep_idx > 0:
			return {
				"seq_code": rest.substr(0, sep_idx).strip_edges(),
				"title": rest.substr(sep_idx + sep.length()).strip_edges()
			}
	var sp_idx: int = rest.find(" ")
	if sp_idx > 0:
		return {
			"seq_code": rest.substr(0, sp_idx).strip_edges(),
			"title": rest.substr(sp_idx + 1).strip_edges()
		}
	return {"seq_code": rest, "title": ""}


## Builds an empty normalized title-page dictionary without preloading `ProjectSchema`.
static func _make_empty_title_page(title: String) -> Dictionary:
	return {
		"title": title,
		"credit": "Written by",
		"author": "",
		"screenplay_by": "",
		"story_by": "",
		"based_on": "",
		"draft_date": "",
		"source": "",
		"contact": "",
		"copyright": "",
		"notes": ""
	}


## Inserts a new blank beat immediately after `after_coord` in `chapter_id`, auto-adding a row if full.
static func insert_new_beat_after(
	project: Dictionary,
	chapter_id: String,
	after_coord: String = "",
	default_title: String = "New Beat"
) -> Dictionary:
	if project.is_empty():
		return {"ok": false}
	var ch: Dictionary = _find_chapter_by_id(project, chapter_id)
	if ch.is_empty():
		var chs_var: Variant = project.get("chapters")
		if chs_var is Array and not (chs_var as Array).is_empty() and (chs_var as Array)[0] is Dictionary:
			ch = (chs_var as Array)[0]
		else:
			return {"ok": false}
	var ch_id: String = str(ch.get("id", "")).strip_edges()
	var mat_var: Variant = ch.get("matrix")
	if not (mat_var is Dictionary):
		ch["matrix"] = {
			"act_count": 3, "cols_per_act": 3, "rows": 4,
			"act_slot_counts": [12, 12, 12], "deck_source": "kgb",
			"target_scene_count": 0, "cells": {}
		}
	var mat: Dictionary = ch["matrix"]
	if not (mat.get("cells") is Dictionary):
		mat["cells"] = {}
	var cells: Dictionary = mat["cells"]
	var act_count: int = clampi(int(mat.get("act_count", 3)), 1, 5)
	var cols: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(1, int(mat.get("rows", 4)))
	var counts: Array[int] = _ensure_matrix_act_counts(mat, act_count, cols, rows)

	var target_act: int = 0
	var insert_slot: int = 0
	var after_pos: Vector3i = parse_coord(after_coord)
	if after_pos.x >= 0 and after_pos.y >= 0 and after_pos.z >= 0:
		target_act = clampi(after_pos.x, 0, act_count - 1)
		insert_slot = after_pos.y * cols + after_pos.z + 1
	else:
		var sorted_coords: Array[String] = get_sorted_filled_coords(ch)
		if not sorted_coords.is_empty():
			var last_pos: Vector3i = parse_coord(sorted_coords[sorted_coords.size() - 1])
			if last_pos.x >= 0:
				target_act = clampi(last_pos.x, 0, act_count - 1)
				insert_slot = maxi(0, last_pos.y) * cols + maxi(0, last_pos.z) + 1

	var uid_info: Dictionary = _scan_used_beat_uids(project, ch)
	var used_uids: Dictionary = (
		uid_info.get("used") if uid_info.get("used") is Dictionary else {}
	)
	var uid_seq: int = maxi(
		maxi(1, int(project.get("beat_uid_seq", 1))),
		int(uid_info.get("next_seq", 1))
	)
	var beat_uid: String = "b_%d" % uid_seq
	uid_seq += 1
	while used_uids.has(beat_uid):
		beat_uid = "b_%d" % uid_seq
		uid_seq += 1
	project["beat_uid_seq"] = uid_seq

	var clean_title: String = default_title.strip_edges()
	if clean_title.is_empty():
		clean_title = "New Beat"
	var new_cell: Dictionary = {
		"beat_uid": beat_uid,
		"seq_code": "",
		"custom_title": clean_title,
		"beat_ids": [],
		"synopsis": "",
		"notes": "",
		"color_tag": "",
		"locked": false,
		"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
		"links": []
	}

	var dest_coord: String = "a%d_r%d_c%d" % [target_act, insert_slot / cols, insert_slot % cols]
	var dest_var: Variant = cells.get(dest_coord)
	var dest_filled: bool = dest_var is Dictionary and is_cell_filled(dest_var as Dictionary)
	if insert_slot < counts[target_act] and not dest_filled:
		cells[dest_coord] = new_cell
	elif insert_slot >= counts[target_act]:
		var needed_rows: int = (insert_slot / cols) + 1
		counts[target_act] = maxi(counts[target_act] + cols, needed_rows * cols)
		cells[dest_coord] = new_cell
	else:
		var old_count: int = counts[target_act]
		var max_slot: int = maxi(old_count, insert_slot)
		var by_slot: Dictionary = {}
		var to_erase: Array[String] = []
		for key_var: Variant in cells.keys():
			var k_str: String = str(key_var)
			var k_pos: Vector3i = parse_coord(k_str)
			if k_pos.x != target_act or k_pos.y < 0 or k_pos.z < 0:
				continue
			var k_slot: int = k_pos.y * cols + k_pos.z
			by_slot[k_slot] = cells.get(key_var)
			max_slot = maxi(max_slot, k_slot + 1)
			to_erase.append(k_str)
		for k_str: String in to_erase:
			cells.erase(k_str)
		var shifted: Array[Variant] = []
		for i: int in range(insert_slot):
			shifted.append(by_slot.get(i))
		shifted.append(new_cell)
		for i: int in range(insert_slot, max_slot):
			shifted.append(by_slot.get(i))
		var last_filled: int = insert_slot
		for i: int in range(shifted.size()):
			var entry: Variant = shifted[i]
			if entry is Dictionary:
				var slot_coord: String = "a%d_r%d_c%d" % [target_act, i / cols, i % cols]
				cells[slot_coord] = entry
				if is_cell_filled(entry as Dictionary):
					last_filled = maxi(last_filled, i)
		if last_filled >= counts[target_act]:
			var next_rows: int = (last_filled / cols) + 1
			counts[target_act] = maxi(old_count + cols, next_rows * cols)

	mat["act_slot_counts"] = counts
	var max_rows: int = 1
	for c: int in counts:
		max_rows = maxi(max_rows, int(ceil(float(maxi(1, c)) / float(cols))))
	mat["rows"] = max_rows

	var seq_code: String = allocate_seq_code_for_coord(ch, dest_coord, project)
	new_cell["seq_code"] = seq_code

	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = {
			"title_page": _make_empty_title_page(str(project.get("title", ""))),
			"beat_scripts": {}
		}
	var scr: Dictionary = project["script"]
	if not (scr.get("beat_scripts") is Dictionary):
		scr["beat_scripts"] = {}
	if not ch_id.is_empty():
		(scr["beat_scripts"] as Dictionary)["%s::%s" % [ch_id, beat_uid]] = ""

	return {
		"ok": true,
		"chapter_id": ch_id,
		"coord": dest_coord,
		"beat_uid": beat_uid,
		"seq_code": seq_code
	}


## Normalizes per-act slot counts inside `mat` without preloading `BeatMatrixOps`.
static func _ensure_matrix_act_counts(
	mat: Dictionary, act_count: int, cols: int, rows: int
) -> Array[int]:
	var default_count: int = maxi(1, rows * cols)
	var counts: Array[int] = []
	var raw_var: Variant = mat.get("act_slot_counts")
	if raw_var is Array:
		var raw_arr: Array = raw_var
		for i: int in range(act_count):
			counts.append(maxi(1, int(raw_arr[i])) if i < raw_arr.size() else default_count)
	else:
		for _i: int in range(act_count):
			counts.append(default_count)
	var cells_var: Variant = mat.get("cells")
	if cells_var is Dictionary:
		for key_var: Variant in (cells_var as Dictionary).keys():
			var c_var: Variant = (cells_var as Dictionary).get(key_var)
			if c_var is Dictionary and is_cell_filled(c_var as Dictionary):
				var pos: Vector3i = parse_coord(str(key_var))
				if pos.x >= 0 and pos.x < act_count and pos.y >= 0 and pos.z >= 0:
					counts[pos.x] = maxi(counts[pos.x], pos.y * cols + pos.z + 1)
	mat["act_slot_counts"] = counts
	return counts


## Builds a new chapter dictionary matching `ProjectSchema.create_chapter` without circular preload.
static func _make_import_chapter(ch_num: int, title: String) -> Dictionary:
	var safe_num: int = maxi(1, ch_num)
	var ch_id: String = "ch_%d_%d" % [safe_num, int(Time.get_ticks_usec())]
	var slot_counts: Array[int] = [12, 12, 12]
	return {
		"id": ch_id,
		"chapter_num": safe_num,
		"title": title.strip_edges() if not title.strip_edges().is_empty() else "Chapter %d" % safe_num,
		"mission": "",
		"framework_id": "none",
		"subtype": "",
		"craft_lens_id": "none",
		"include_beat_examples": false,
		"backtracking_mods": [],
		"matrix": {
			"act_count": 3,
			"cols_per_act": 3,
			"rows": 4,
			"act_slot_counts": slot_counts,
			"deck_source": "kgb",
			"target_scene_count": 0,
			"cells": {}
		},
		"beat_bank": [],
		"propp": {"formula_string": "", "moves": [], "tokens": []},
		"prompt_text": "",
		"story_text": "",
		"ref_board": {
			"view_offset": [0.0, 0.0],
			"zoom": 1.0,
			"images": [],
			"media_refs": [],
			"groups": [],
			"links": [],
			"notes": []
		}
	}


## Appends imported beat dictionaries into free matrix cells of `chapter`, expanding rows if needed.
static func _append_beats_to_chapter(
	project: Dictionary,
	chapter: Dictionary,
	beat_scripts: Dictionary,
	beats: Array[Dictionary],
	entity_name_hints: Dictionary = {}
) -> int:
	if beats.is_empty():
		return 0
	var mat_var: Variant = chapter.get("matrix")
	if not (mat_var is Dictionary):
		chapter["matrix"] = {
			"act_count": 3, "cols_per_act": 3, "rows": 4,
			"act_slot_counts": [12, 12, 12], "deck_source": "kgb",
			"target_scene_count": 0, "cells": {}
		}
	var mat: Dictionary = chapter["matrix"]
	if not (mat.get("cells") is Dictionary):
		mat["cells"] = {}
	var cells: Dictionary = mat["cells"]
	var act_count: int = clampi(int(mat.get("act_count", 3)), 1, 5)
	var cols: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(4, int(mat.get("rows", 4)))
	var has_explicit_acts: bool = false
	var max_explicit_act: int = -1
	for b_scan: Dictionary in beats:
		var scan_act: int = int(b_scan.get("act", -1))
		if scan_act >= 0:
			has_explicit_acts = true
			max_explicit_act = maxi(max_explicit_act, clampi(scan_act, 0, 4))
	if has_explicit_acts and max_explicit_act + 1 > act_count:
		act_count = clampi(max_explicit_act + 1, 1, 5)
		mat["act_count"] = act_count
	var existing_sorted: Array[String] = get_sorted_filled_coords(chapter)
	var start_act: int = 0
	var start_slot: int = 0
	if not existing_sorted.is_empty():
		var last_pos: Vector3i = parse_coord(existing_sorted[existing_sorted.size() - 1])
		if last_pos.x >= 0:
			start_act = clampi(last_pos.x, 0, act_count - 1)
			start_slot = maxi(0, last_pos.y) * cols + maxi(0, last_pos.z) + 1
	var uid_seq: int = maxi(1, int(project.get("beat_uid_seq", 1)))
	var ch_id: String = str(chapter.get("id", ""))
	var added: int = 0
	if has_explicit_acts:
		var act_slot_cursors: Dictionary = {}
		for b_dict: Dictionary in beats:
			var raw_act: int = int(b_dict.get("act", -1))
			var cur_act: int = clampi(raw_act if raw_act >= 0 else start_act, 0, act_count - 1)
			var slot_cursor: int = int(act_slot_cursors.get(cur_act, 0))
			var placement: Dictionary = _find_next_free_cell_in_act(
				cells, cur_act, slot_cursor, cols, rows
			)
			rows = int(placement["rows"])
			act_slot_cursors[cur_act] = int(placement["next_slot"])
			_write_imported_beat_cell(
				project, chapter, cells, beat_scripts, ch_id,
				str(placement["coord"]), b_dict, "b_%d" % uid_seq, added, entity_name_hints
			)
			uid_seq += 1
			added += 1
	else:
		var avail_acts: int = maxi(1, act_count - start_act)
		var act_quotas: Array[int] = compute_act_beat_counts(beats.size(), avail_acts)
		var beat_idx: int = 0
		for act_offset: int in range(avail_acts):
			var quota: int = act_quotas[act_offset]
			if quota <= 0:
				continue
			var cur_act: int = start_act + act_offset
			var slot_cursor: int = start_slot if act_offset == 0 else 0
			for _q: int in range(quota):
				var b_dict: Dictionary = beats[beat_idx]
				beat_idx += 1
				var placement: Dictionary = _find_next_free_cell_in_act(
					cells, cur_act, slot_cursor, cols, rows
				)
				rows = int(placement["rows"])
				slot_cursor = int(placement["next_slot"])
				_write_imported_beat_cell(
					project, chapter, cells, beat_scripts, ch_id,
					str(placement["coord"]), b_dict, "b_%d" % uid_seq, added, entity_name_hints
				)
				uid_seq += 1
				added += 1
	mat["act_count"] = act_count
	mat["rows"] = rows
	var slot_counts: Array[int] = []
	for _a: int in range(act_count):
		slot_counts.append(rows * cols)
	mat["act_slot_counts"] = slot_counts
	project["beat_uid_seq"] = uid_seq
	return added


## Finds the next unfilled matrix coordinate in `act_idx`, expanding `rows` if needed.
static func _find_next_free_cell_in_act(
	cells: Dictionary,
	act_idx: int,
	slot_cursor: int,
	cols: int,
	rows: int
) -> Dictionary:
	var cursor: int = slot_cursor
	var r_idx: int = cursor / cols
	var c_idx: int = cursor % cols
	var coord: String = "a%d_r%d_c%d" % [act_idx, r_idx, c_idx]
	while cells.has(coord) and is_cell_filled(cells[coord] as Dictionary):
		cursor += 1
		r_idx = cursor / cols
		c_idx = cursor % cols
		coord = "a%d_r%d_c%d" % [act_idx, r_idx, c_idx]
	var out_rows: int = maxi(rows, r_idx + 1)
	return {"coord": coord, "next_slot": cursor + 1, "rows": out_rows}


## Populates one imported matrix cell with v1 metadata, synopsis, entity tags, and script body.
static func _write_imported_beat_cell(
	project: Dictionary,
	chapter: Dictionary,
	cells: Dictionary,
	beat_scripts: Dictionary,
	ch_id: String,
	coord: String,
	b_dict: Dictionary,
	buid: String,
	added_idx: int,
	entity_name_hints: Dictionary = {}
) -> void:
	var b_body: String = str(b_dict.get("body", "")).strip_edges()
	var b_title: String = str(b_dict.get("title", "Scene %d" % (added_idx + 1))).strip_edges()
	if b_title.is_empty():
		b_title = "Scene %d" % (added_idx + 1)
	var raw_seq: String = str(b_dict.get("seq_code", "")).strip_edges()
	var use_seq: String = ""
	if not raw_seq.is_empty():
		var vres: Dictionary = validate_seq_code(raw_seq, chapter)
		if bool(vres.get("valid", false)):
			use_seq = str(vres.get("normalized", ""))
	var b_meta_var: Variant = b_dict.get("meta")
	var b_meta: Dictionary = b_meta_var if b_meta_var is Dictionary else {}
	var b_ids: Array[int] = (
		extract_beat_ids(b_meta) if b_meta.has("beat_ids")
		else (
			extract_beat_ids(b_dict) if b_dict.has("beat_ids")
			else ScriptCodecMetadataCls.extract_beat_ids_from_heading(b_title)
		)
	)
	var b_synopsis: String = str(b_dict.get("synopsis", "")).strip_edges()
	if b_synopsis.is_empty() and b_meta.has("synopsis"):
		b_synopsis = str(b_meta.get("synopsis", "")).strip_edges()
	var b_entity_tags: Dictionary = _resolve_append_entity_tags(
		b_dict, b_meta, project, entity_name_hints
	)
	var b_fw_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
		b_meta.get("framework_meta", b_dict.get("framework_meta"))
	)
	var b_links: Array[Dictionary] = extract_cell_links(
		b_meta if b_meta.has("links") else b_dict
	)
	var b_choices: Array = ScriptCodecMetadataCls.sanitize_choices(
		b_meta.get("choices", b_dict.get("choices"))
	)
	var b_tags: Array[String] = extract_cell_tags(
		b_meta if b_meta.has("tags") else b_dict
	)
	var cell_dict: Dictionary = {
		"beat_uid": buid,
		"seq_code": use_seq,
		"custom_title": b_title,
		"beat_ids": b_ids,
		"synopsis": b_synopsis,
		"notes": str(b_meta.get("notes", "")),
		"color_tag": str(b_meta.get("color_tag", "")),
		"locked": bool(b_meta.get("locked", false)),
		"is_custom": bool(b_meta.get("is_custom", b_ids.is_empty())),
		"entity_tags": b_entity_tags,
		"links": b_links
	}
	if not b_fw_meta.is_empty():
		cell_dict["framework_meta"] = b_fw_meta
	if not b_tags.is_empty():
		cell_dict["tags"] = b_tags
	if not b_choices.is_empty():
		cell_dict["choices"] = b_choices
	cells[coord] = cell_dict
	if not ch_id.is_empty() and not b_body.is_empty():
		beat_scripts["%s::%s" % [ch_id, buid]] = b_body


## Builds an `id -> chapter Dictionary` lookup map from `project["chapters"]`.
static func _build_chapter_lookup(project: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var chs_var: Variant = project.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				var cid: String = str((ch_var as Dictionary).get("id", "")).strip_edges()
				if not cid.is_empty():
					out[cid] = ch_var
	return out


## Applies v1 chapter metadata onto a newly created import chapter dictionary.
static func _apply_import_chapter_meta(chapter: Dictionary, meta_var: Variant) -> void:
	if not (meta_var is Dictionary):
		return
	var meta: Dictionary = meta_var
	if str(meta.get("scope", "")) != "chapter":
		return
	if meta.has("framework_id"):
		chapter["framework_id"] = str(meta.get("framework_id", "none")).strip_edges()
	if meta.has("subtype"):
		chapter["subtype"] = str(meta.get("subtype", "")).strip_edges()
	if meta.has("craft_lens_id"):
		var lens: String = str(meta.get("craft_lens_id", "none")).strip_edges()
		chapter["craft_lens_id"] = "none" if lens.is_empty() else lens
	if meta.has("include_beat_examples"):
		chapter["include_beat_examples"] = bool(meta.get("include_beat_examples", false))
	if meta.has("mission"):
		chapter["mission"] = str(meta.get("mission", "")).strip_edges()
	var mods_var: Variant = meta.get("backtracking_mods")
	if mods_var is Array:
		chapter["backtracking_mods"] = (mods_var as Array).duplicate(true)
	var propp_var: Variant = meta.get("propp")
	if propp_var is Dictionary:
		chapter["propp"] = (propp_var as Dictionary).duplicate(true)
	if meta.has("story_text") and not str(meta.get("story_text", "")).is_empty():
		chapter["story_text"] = str(meta.get("story_text", ""))
	if meta.has("continuity_summary"):
		chapter["continuity_summary"] = str(meta.get("continuity_summary", ""))
	var m_mat_var: Variant = meta.get("matrix")
	if m_mat_var is Dictionary and chapter.get("matrix") is Dictionary:
		var m_mat: Dictionary = m_mat_var
		var dst_mat: Dictionary = chapter["matrix"]
		dst_mat["act_count"] = clampi(int(m_mat.get("act_count", 3)), 1, 5)
		dst_mat["cols_per_act"] = clampi(int(m_mat.get("cols_per_act", 3)), 1, 6)
		dst_mat["rows"] = maxi(4, int(m_mat.get("rows", 4)))
		var raw_deck: String = str(m_mat.get("deck_source", "kgb")).strip_edges().to_lower()
		if ["kgb", "custom", "campbell", "propp"].has(raw_deck):
			dst_mat["deck_source"] = raw_deck
		dst_mat["target_scene_count"] = maxi(0, int(m_mat.get("target_scene_count", 0)))


## Resolves `entity_tags` for an appended beat from v1 metadata or visible entity tag lines.
static func _resolve_append_entity_tags(
	b_dict: Dictionary,
	b_meta: Dictionary,
	project: Dictionary,
	entity_name_hints: Dictionary = {}
) -> Dictionary:
	var tags: Dictionary = EntityRegistryCls.make_empty_entity_tags()
	if b_meta.has("entity_tags"):
		tags = EntityRegistryCls.normalize_entity_tags(b_meta.get("entity_tags"))
	elif b_dict.has("entity_tags"):
		tags = EntityRegistryCls.normalize_entity_tags(b_dict.get("entity_tags"))
	var has_any: bool = false
	var all_exist: bool = true
	var ent_map: Dictionary = EntityRegistryCls.build_entity_map(project)
	for k: String in EntityRegistryCls.TAG_KEYS:
		var arr_var: Variant = tags.get(k)
		if arr_var is Array and not (arr_var as Array).is_empty():
			has_any = true
			for eid_var: Variant in (arr_var as Array):
				if not ent_map.has(str(eid_var)):
					all_exist = false
					break
	if has_any and all_exist:
		return tags
	var raw_lines: Array[String] = _to_string_array(b_dict.get("tag_lines"))
	var tag_line: String = str(b_dict.get("entity_tag_line", "")).strip_edges()
	if not tag_line.is_empty() and not raw_lines.has(tag_line):
		raw_lines.append(tag_line)
	if not raw_lines.is_empty():
		if not entity_name_hints.is_empty():
			return EntityRegistryCls.hydrate_entity_tag_line(
				project, " ".join(raw_lines), entity_name_hints
			)
		return EntityRegistryCls.hydrate_entity_tags_from_lines(project, raw_lines, true)
	return tags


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


## Converts an untyped Variant array into a typed `Array[String]`.
static func _to_string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			var text: String = str(item).strip_edges()
			if not text.is_empty():
				out.append(text)
	return out


## Converts an untyped Variant array into a typed `Array[Dictionary]`.
static func _to_dict_array(value: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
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


## Scans Fountain AST `character` tokens for speakers missing from registered characters.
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
	var tokens: Array[Dictionary] = parse_fountain_ast(body_text)
	var flagged_in_beat: Dictionary = {}
	for tok: Dictionary in tokens:
		if str(tok.get("type", "")) != "character":
			continue
		var speaker: String = _normalize_speaker_cue(str(tok.get("text", "")))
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
	draft_mode: String = "replace",
	lang: String = "en"
) -> Dictionary:
	_build_chapter_draft_context_calls += 1
	var ctx: Dictionary = {
		"framework_id": "",
		"subtype": "",
		"mission": "",
		"backtracking_mods": [] as Array[String],
		"story_text": "",
		"prior_chapters_continuity": "",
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
	ctx["prior_chapters_continuity"] = ChapterContinuityCls.build_prior_chapters_recap(
		project, ch_id, lang
	)
	var all_beats: Array[Dictionary] = collect_project_beats(project, "")
	var ch_beats: Array[Dictionary] = collect_project_beats(project, ch_id)
	var target_idx: int = _find_beat_index_in_list(ch_beats, beat)
	var mat_var: Variant = ch.get("matrix")
	var act_count: int = (
		maxi(1, int((mat_var as Dictionary).get("act_count", 3)))
		if mat_var is Dictionary else 3
	)
	var beat_progress: float = TreatmentWindowCls.compute_beat_progress(
		ch_beats, target_idx, beat, act_count
	)
	ctx["act_count"] = act_count
	ctx["beat_progress"] = beat_progress
	ctx["story_text"] = TreatmentWindowCls.extract_beat_aligned_excerpt(
		str(ch.get("story_text", "")),
		MAX_STORY_EXCERPT_CHARS,
		beat_progress,
		int(beat.get("act", -1)),
		act_count
	)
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
	elif target_idx == 0:
		ctx["prev_beat"] = ChapterContinuityCls.get_boundary_neighbor_beat(
			project, ch_id, -1, beat_scripts, collect_project_beats, _build_neighbor_beat_summary
		)
	if not outgoing_beats.is_empty():
		ctx["next_beat"] = outgoing_beats[0]
	elif target_idx >= 0 and target_idx + 1 < ch_beats.size():
		ctx["next_beat"] = _build_neighbor_beat_summary(ch_beats[target_idx + 1], beat_scripts)
	elif target_idx >= 0 and target_idx == ch_beats.size() - 1:
		ctx["next_beat"] = ChapterContinuityCls.get_boundary_neighbor_beat(
			project, ch_id, 1, beat_scripts, collect_project_beats, _build_neighbor_beat_summary
		)
	return ctx


## Sanitizes an identifier token into lowercase ASCII `[a-z0-9_]` without circular preloads.
static func _sanitize_node_token(raw: String, fallback: String = "id") -> String:
	var lower: String = raw.strip_edges().to_lower()
	var out: String = ""
	var prev_under: bool = false
	for i: int in range(lower.length()):
		var code: int = lower.unicode_at(i)
		var is_alnum: bool = (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		if is_alnum:
			out += lower.substr(i, 1)
			prev_under = false
		elif not prev_under and not out.is_empty():
			out += "_"
			prev_under = true
	out = out.trim_suffix("_")
	return fallback if out.is_empty() else out


## Builds lookup dictionaries mapping link target keys to beat dictionaries across all beats.
static func _build_beat_link_target_lookup(all_beats: Array[Dictionary]) -> Dictionary:
	_build_beat_link_target_lookup_calls += 1
	var by_composite: Dictionary = {}
	var by_uid: Dictionary = {}
	var by_chapter_seq: Dictionary = {}
	var by_seq_matches: Dictionary = {}
	var by_node: Dictionary = {}
	for b_dict: Dictionary in all_beats:
		var ch_id: String = str(b_dict.get("chapter_id", "")).strip_edges()
		var uid: String = str(b_dict.get("beat_uid", "")).strip_edges()
		var seq: String = str(b_dict.get("seq_code", "")).strip_edges()
		if not ch_id.is_empty() and not uid.is_empty():
			by_composite["%s::%s" % [ch_id, uid]] = b_dict
		if not uid.is_empty() and not by_uid.has(uid):
			by_uid[uid] = b_dict
		if not uid.is_empty():
			var node_key: String = "beat_%s" % _sanitize_node_token(uid, "b_0")
			if not by_node.has(node_key):
				by_node[node_key] = b_dict
			var raw_node_key: String = "beat_%s" % uid.to_lower()
			if not by_node.has(raw_node_key):
				by_node[raw_node_key] = b_dict
		if not seq.is_empty() and not uid.is_empty():
			var legacy_raw: String = "seq_%s_%s" % [seq.to_lower(), uid.to_lower()]
			if not by_node.has(legacy_raw):
				by_node[legacy_raw] = b_dict
			var legacy_san: String = "seq_%s_%s" % [
				_sanitize_node_token(seq, "0000"), _sanitize_node_token(uid, "b_0")
			]
			if not by_node.has(legacy_san):
				by_node[legacy_san] = b_dict
		if not seq.is_empty():
			if not ch_id.is_empty():
				var ch_seq_key: String = "%s::%s" % [ch_id, seq]
				var ch_list_var: Variant = by_chapter_seq.get(ch_seq_key)
				var ch_list: Array = ch_list_var if ch_list_var is Array else []
				ch_list.append(b_dict)
				by_chapter_seq[ch_seq_key] = ch_list
			var seq_list_var: Variant = by_seq_matches.get(seq)
			var seq_list: Array = seq_list_var if seq_list_var is Array else []
			seq_list.append(b_dict)
			by_seq_matches[seq] = seq_list
	return {
		"by_composite": by_composite,
		"by_uid": by_uid,
		"by_chapter_seq": by_chapter_seq,
		"by_seq_matches": by_seq_matches,
		"by_node": by_node
	}


## Resolves a link target key against `link_lookup`, returning `{beat, ambiguous, matches}`.
## Prefers current-chapter `seq_code` before falling back to an unambiguous global `seq_code`.
static func _resolve_beat_link_status(
	target_key: String,
	cur_ch_id: String,
	link_lookup: Dictionary
) -> Dictionary:
	var clean: String = target_key.strip_edges()
	if clean.is_empty():
		return {"beat": {}, "ambiguous": false, "matches": []}
	var by_composite: Dictionary = link_lookup.get("by_composite", {})
	var by_uid: Dictionary = link_lookup.get("by_uid", {})
	var by_chapter_seq: Dictionary = link_lookup.get("by_chapter_seq", {})
	var by_seq_matches: Dictionary = link_lookup.get("by_seq_matches", {})
	var by_node: Dictionary = link_lookup.get("by_node", {})
	var local_key: String = "%s::%s" % [cur_ch_id, clean]
	var lower_clean: String = clean.to_lower()
	var found_var: Variant = null
	if by_composite.has(clean):
		found_var = by_composite.get(clean)
	elif by_composite.has(local_key):
		found_var = by_composite.get(local_key)
	elif by_uid.has(clean):
		found_var = by_uid.get(clean)
	elif by_node.has(lower_clean):
		found_var = by_node.get(lower_clean)
	elif by_chapter_seq.has(local_key):
		var local_matches_var: Variant = by_chapter_seq.get(local_key)
		if local_matches_var is Array:
			var local_arr: Array = local_matches_var
			if local_arr.size() == 1:
				found_var = local_arr[0]
			elif local_arr.size() > 1:
				return {"beat": {}, "ambiguous": true, "matches": local_arr}
	elif by_seq_matches.has(clean):
		var global_matches_var: Variant = by_seq_matches.get(clean)
		if global_matches_var is Array:
			var global_arr: Array = global_matches_var
			if global_arr.size() == 1:
				found_var = global_arr[0]
			elif global_arr.size() > 1:
				return {"beat": {}, "ambiguous": true, "matches": global_arr}
	return {
		"beat": found_var if found_var is Dictionary else {},
		"ambiguous": false,
		"matches": []
	}


## Resolves a link target key against `link_lookup`, returning `{}` when missing or ambiguous.
static func _lookup_beat_by_link_target(
	target_key: String,
	cur_ch_id: String,
	link_lookup: Dictionary
) -> Dictionary:
	var status: Dictionary = _resolve_beat_link_status(target_key, cur_ch_id, link_lookup)
	var beat_var: Variant = status.get("beat")
	return beat_var if beat_var is Dictionary else {}


## Records duplicate project-wide/cross-chapter `seq_code` collisions across `all_beats`.
static func _check_duplicate_seq_codes(
	all_beats: Array[Dictionary],
	chapter_filter_id: String,
	duplicate_seq_codes: Array[Dictionary],
	issues: Array[Dictionary]
) -> void:
	var by_canon: Dictionary = {}
	for beat: Dictionary in all_beats:
		var seq: String = str(beat.get("seq_code", "")).strip_edges()
		if seq.is_empty():
			continue
		var canon: String = _seq_canonical_key(seq)
		var group_var: Variant = by_canon.get(canon)
		var group: Array = group_var if group_var is Array else []
		group.append(beat)
		by_canon[canon] = group
	for group_var: Variant in by_canon.values():
		if not (group_var is Array):
			continue
		var group: Array = group_var
		if group.size() <= 1:
			continue
		var involves_filter: bool = chapter_filter_id.is_empty()
		var refs: Array[String] = []
		var chapter_ids: Array[String] = []
		var seq_display: String = ""
		for b_var: Variant in group:
			if not (b_var is Dictionary):
				continue
			var b_dict: Dictionary = b_var
			var ch_id: String = str(b_dict.get("chapter_id", "")).strip_edges()
			var buid: String = str(b_dict.get("beat_uid", "")).strip_edges()
			if seq_display.is_empty():
				seq_display = str(b_dict.get("seq_code", "")).strip_edges()
			if ch_id == chapter_filter_id:
				involves_filter = true
			if not ch_id.is_empty() and not chapter_ids.has(ch_id):
				chapter_ids.append(ch_id)
			refs.append("%s::%s" % [ch_id, buid])
		if not involves_filter:
			continue
		var diag: Dictionary = {
			"code": "duplicate_seq_code",
			"severity": "error",
			"seq_code": seq_display,
			"chapter_ids": chapter_ids,
			"beats": refs,
			"message": "Duplicate SEQ. %s across beats: %s" % [seq_display, ", ".join(refs)]
		}
		duplicate_seq_codes.append(diag)
		issues.append(diag)


## Records outgoing links in `beat["links"]` that are missing (`dangling_link`) or ambiguous.
static func _check_beat_dangling_links(
	beat: Dictionary,
	link_lookup: Dictionary,
	dangling_links: Array[Dictionary],
	ambiguous_links: Array[Dictionary],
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
		var status: Dictionary = _resolve_beat_link_status(target_key, ch_id, link_lookup)
		var resolved_var: Variant = status.get("beat")
		if resolved_var is Dictionary and not (resolved_var as Dictionary).is_empty():
			continue
		if bool(status.get("ambiguous", false)):
			var match_refs: Array[String] = []
			var matches_var: Variant = status.get("matches")
			if matches_var is Array:
				for m_var: Variant in (matches_var as Array):
					if m_var is Dictionary:
						var m_d: Dictionary = m_var
						match_refs.append("%s::%s" % [
							str(m_d.get("chapter_id", "")), str(m_d.get("beat_uid", ""))
						])
			var amb_diag: Dictionary = {
				"code": "ambiguous_seq_link",
				"severity": "error",
				"chapter_id": ch_id,
				"beat_uid": buid,
				"seq_code": seq_code,
				"target": target_key,
				"matches": match_refs,
				"label": str(link.get("label", "")).strip_edges(),
				"message": "SEQ. %s links to ambiguous target '%s' (%s)" % [
					seq_code, target_key, ", ".join(match_refs)
				]
			}
			ambiguous_links.append(amb_diag)
			issues.append(amb_diag)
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
	var resolved: Dictionary = resolve_beat_content(beat, beat_scripts)
	var excerpt_src: String = str(resolved.get("unified_body", ""))
	return {
		"seq_code": str(beat.get("seq_code", "")).strip_edges(),
		"custom_title": str(beat.get("custom_title", "")).strip_edges(),
		"beat_ids": _to_int_array(beat.get("beat_ids")),
		"act": int(beat.get("act", -1)),
		"excerpt": truncate_excerpt(excerpt_src, MAX_NEIGHBOR_EXCERPT_CHARS)
	}
