## Pure in-editor find, highlight, navigation, and undo-safe replace helpers for CodeEdit.
class_name EditorFindHelper
extends RefCounted

## Shared undo-safe range replacement helper preload.
const FountainSmartFormatCls = preload("res://scripts/ui/fountain_smart_format.gd")


## Finds all non-overlapping occurrences of `query` across lines of `edit`.
static func find_all_matches(
	edit: CodeEdit, query: String, match_case: bool
) -> Array[Dictionary]:
	var matches: Array[Dictionary] = []
	if edit == null or query.is_empty():
		return matches
	var needle: String = query if match_case else query.to_lower()
	var qlen: int = query.length()
	var line_count: int = edit.get_line_count()
	for line_idx: int in range(line_count):
		var raw_line: String = edit.get_line(line_idx)
		var hay: String = raw_line if match_case else raw_line.to_lower()
		var search_from: int = 0
		while search_from <= hay.length() - qlen:
			var found_col: int = hay.find(needle, search_from)
			if found_col < 0:
				break
			matches.append({"line": line_idx, "col": found_col, "length": qlen})
			search_from = found_col + qlen
	return matches


## Updates CodeEdit's built-in search highlight state for `query` and `match_case`.
static func sync_highlights(edit: CodeEdit, query: String, match_case: bool) -> void:
	if edit == null:
		return
	var flags: int = TextEdit.SEARCH_MATCH_CASE if match_case else 0
	edit.set_search_flags(flags)
	edit.set_search_text(query)


## Clears CodeEdit's built-in search highlight text and flags.
static func clear_highlights(edit: CodeEdit) -> void:
	if edit == null:
		return
	edit.set_search_text("")
	edit.set_search_flags(0)


## Selects `match_info` in `edit` and scrolls the viewport to keep the match visible.
static func select_match(edit: CodeEdit, match_info: Dictionary) -> void:
	if edit == null or match_info.is_empty():
		return
	var line_idx: int = int(match_info.get("line", 0))
	var col_idx: int = int(match_info.get("col", 0))
	var mlen: int = int(match_info.get("length", 0))
	if line_idx < 0 or line_idx >= edit.get_line_count():
		return
	var line_len: int = edit.get_line(line_idx).length()
	var s_col: int = clampi(col_idx, 0, line_len)
	var e_col: int = clampi(col_idx + mlen, s_col, line_len)
	edit.select(line_idx, s_col, line_idx, e_col)
	edit.set_caret_line(line_idx)
	edit.set_caret_column(e_col)
	edit.center_viewport_to_caret()


## Returns the index of the first match at or after `(caret_line, caret_col)`, wrapping to 0.
static func find_nearest_match_index(
	matches: Array[Dictionary], caret_line: int, caret_col: int
) -> int:
	if matches.is_empty():
		return -1
	for idx: int in range(matches.size()):
		var m: Dictionary = matches[idx]
		var m_line: int = int(m.get("line", 0))
		var m_col: int = int(m.get("col", 0))
		if m_line > caret_line or (m_line == caret_line and m_col >= caret_col):
			return idx
	return 0


## Replaces a single match in `edit` using a single undo-safe complex operation.
static func replace_match_undo_safe(
	edit: CodeEdit, match_info: Dictionary, replacement: String
) -> bool:
	if edit == null or match_info.is_empty():
		return false
	var line_idx: int = int(match_info.get("line", -1))
	var col_idx: int = int(match_info.get("col", -1))
	var mlen: int = int(match_info.get("length", 0))
	if line_idx < 0 or col_idx < 0 or mlen <= 0:
		return false
	return FountainSmartFormatCls.replace_range_undo_safe(
		edit, line_idx, col_idx, line_idx, col_idx + mlen, replacement
	)


## Replaces all `matches` in reverse order inside one CodeEdit complex operation for single undo.
static func replace_all_undo_safe(
	edit: CodeEdit, matches: Array[Dictionary], replacement: String
) -> int:
	if edit == null or matches.is_empty():
		return 0
	var replaced: int = 0
	edit.begin_complex_operation()
	edit.deselect()
	for idx: int in range(matches.size() - 1, -1, -1):
		var m: Dictionary = matches[idx]
		var line_idx: int = int(m.get("line", -1))
		var col_idx: int = int(m.get("col", -1))
		var mlen: int = int(m.get("length", 0))
		if line_idx < 0 or line_idx >= edit.get_line_count() or col_idx < 0 or mlen <= 0:
			continue
		var line_len: int = edit.get_line(line_idx).length()
		var s_col: int = clampi(col_idx, 0, line_len)
		var e_col: int = clampi(col_idx + mlen, s_col, line_len)
		if e_col <= s_col:
			continue
		edit.select(line_idx, s_col, line_idx, e_col)
		if replacement.is_empty():
			edit.delete_selection()
		else:
			edit.insert_text_at_caret(replacement)
		replaced += 1
	edit.deselect()
	edit.end_complex_operation()
	return replaced
