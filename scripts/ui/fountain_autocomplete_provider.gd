## Context-aware Fountain autocomplete provider indexing Game Bible and beat scripts.
class_name FountainAutocompleteProvider
extends RefCounted

## Shared Fountain classifier preload.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Structured Game Bible entity registry preload.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Syntax color palette preload for completion item colors.
const HighlighterCls = preload("res://scripts/ui/fountain_syntax_highlighter.gd")

## Standard Fountain scene heading intro prefixes.
const SCENE_INTROS: Array[String] = ["INT. ", "EXT. ", "INT./EXT. ", "I/E. "]

## Standard character cue extensions (Final Draft SmartType / Fade In / Beat).
const CHARACTER_EXTENSIONS: Array[String] = [
	"V.O.", "O.S.", "O.C.", "CONT'D", "PRE-LAP", "FILTERED", "ON RADIO", "ON SCREEN"
]

## Standard screenplay time-of-day tags.
const STANDARD_TIMES: Array[String] = [
	"DAY", "NIGHT", "CONTINUOUS", "LATER", "MOMENTS LATER",
	"SAME", "DAWN", "DUSK", "MORNING", "EVENING", "FLASHBACK"
]

## Standard Fountain transitions.
const STANDARD_TRANSITIONS: Array[String] = [
	"CUT TO:", "FADE IN:", "FADE OUT.", "FADE TO BLACK.", "FADE FROM BLACK.",
	"CUT TO BLACK.", "FADE TO WHITE.", "DISSOLVE TO:", "SMASH CUT TO:",
	"MATCH CUT TO:", "JUMP CUT TO:", "BACK TO SCENE", "INTERCUT WITH:",
	"INTERCUT:", "TIME CUT:", "FLASHBACK:", "END FLASHBACK.", "MONTAGE:",
	"END MONTAGE.", "SERIES OF SHOTS:", "TITLE CARD:", "SUPER:", "CHYRON:"
]

## Common dialogue parenthetical directions.
const COMMON_PARENTHETICALS: Array[String] = [
	"beat", "whispering", "softly", "quietly", "shouting", "laughing",
	"sighs", "sarcastic", "angry", "hesitates", "on radio", "to self", "under breath"
]

## Indexed uppercase character names from Game Bible and existing scripts.
var _characters: Array[String] = []

## Indexed uppercase scene locations extracted from existing scripts.
var _locations: Array[String] = []

## Indexed uppercase time-of-day tags (standard + custom script times).
var _times: Array[String] = []

## Indexed uppercase transitions (standard + custom script transitions).
var _transitions: Array[String] = []

## Reference-counted project-wide base symbol maps (symbol -> positive source count).
var _base_char_set: Dictionary = {}
var _base_loc_set: Dictionary = {}
var _base_time_set: Dictionary = {}
var _base_trans_set: Dictionary = {}

## Per-beat cached symbol sets for non-active beats (`beat_key -> {chars, locs, times, trans}`).
var _beat_symbol_cache: Dictionary = {}

## Whether `_base_*_set` has been built from a project via `rebuild_base_index`.
var _base_initialized: bool = false

## Project identity associated with the current `_base_*_set` cache.
var _indexed_project_id: String = ""
var _indexed_project_ref: Dictionary = {}

## Beat key currently represented in `_delta_*_set` (excluded from `_base_*_set`).
var _active_beat_key: String = ""

## Active-beat delta symbol sets refreshed independently from the project base.
var _delta_char_set: Dictionary = {}
var _delta_loc_set: Dictionary = {}
var _delta_time_set: Dictionary = {}
var _delta_trans_set: Dictionary = {}

## Lightweight invocation counters for regression tests and benchmarks.
var _bible_index_calls: int = 0
var _beat_scripts_index_calls: int = 0
var _delta_index_calls: int = 0


## Returns true if the reference-counted project base index has been initialized.
func is_base_initialized() -> bool:
	return _base_initialized


## Clears cached base sets and per-beat symbol cache so the next switch performs a full rebuild.
func invalidate_base_cache() -> void:
	_base_char_set.clear()
	_base_loc_set.clear()
	_base_time_set.clear()
	_base_trans_set.clear()
	_beat_symbol_cache.clear()
	_delta_char_set.clear()
	_delta_loc_set.clear()
	_delta_time_set.clear()
	_delta_trans_set.clear()
	_active_beat_key = ""
	_indexed_project_id = ""
	_indexed_project_ref = {}
	_base_initialized = false


## Rebuilds completion indices from `project` (`bible` + `script.beat_scripts`) and `extra_text`.
func rebuild_index(project: Dictionary, extra_text: String = "") -> void:
	rebuild_base_index(project, "", extra_text)


## Rebuilds cached base sets (excluding `active_beat_key`) and seeds delta from `active_text`.
func rebuild_base_index(
	project: Dictionary, active_beat_key: String = "", active_text: String = ""
) -> void:
	_base_char_set.clear()
	_base_loc_set.clear()
	_base_time_set.clear()
	_base_trans_set.clear()
	_beat_symbol_cache.clear()
	for t: String in STANDARD_TIMES:
		_base_time_set[t] = int(_base_time_set.get(t, 0)) + 1
	for tr: String in STANDARD_TRANSITIONS:
		_base_trans_set[tr] = int(_base_trans_set.get(tr, 0)) + 1
	var bible_chars: Dictionary = {}
	var bible_locs: Dictionary = {}
	_index_bible(project, bible_chars, bible_locs)
	_increment_base_from_set(_base_char_set, bible_chars)
	_increment_base_from_set(_base_loc_set, bible_locs)
	_index_beat_scripts(
		project, _base_char_set, _base_loc_set, _base_time_set, _base_trans_set, active_beat_key
	)
	_active_beat_key = active_beat_key
	_indexed_project_id = str(project.get("id", ""))
	_indexed_project_ref = project
	_base_initialized = true
	_delta_char_set.clear()
	_delta_loc_set.clear()
	_delta_time_set.clear()
	_delta_trans_set.clear()
	if not active_text.strip_edges().is_empty():
		_index_fountain_text(
			active_text, _delta_char_set, _delta_loc_set, _delta_time_set, _delta_trans_set
		)
	_rebuild_merged_lists()


## Switches the active beat incrementally in O(L_active) without rescanning Bible or other beats.
func switch_active_beat(
	project: Dictionary, new_beat_key: String, new_active_text: String = ""
) -> void:
	var pid: String = str(project.get("id", ""))
	if (
		not _base_initialized
		or pid != _indexed_project_id
		or (pid.is_empty() and not is_same(_indexed_project_ref, project))
	):
		rebuild_base_index(project, new_beat_key, new_active_text)
		return
	if new_beat_key != _active_beat_key:
		if not _active_beat_key.is_empty():
			var out_entry: Dictionary = _make_beat_entry(
				_delta_char_set.duplicate(),
				_delta_loc_set.duplicate(),
				_delta_time_set.duplicate(),
				_delta_trans_set.duplicate()
			)
			if _is_beat_entry_empty(out_entry):
				_beat_symbol_cache.erase(_active_beat_key)
			else:
				_beat_symbol_cache[_active_beat_key] = out_entry
				_add_beat_entry_to_base(out_entry)
		if not new_beat_key.is_empty() and _beat_symbol_cache.has(new_beat_key):
			var in_var: Variant = _beat_symbol_cache[new_beat_key]
			if in_var is Dictionary:
				_remove_beat_entry_from_base(in_var as Dictionary)
			_beat_symbol_cache.erase(new_beat_key)
		_active_beat_key = new_beat_key
	_delta_char_set.clear()
	_delta_loc_set.clear()
	_delta_time_set.clear()
	_delta_trans_set.clear()
	if not new_active_text.strip_edges().is_empty():
		_index_fountain_text(
			new_active_text, _delta_char_set, _delta_loc_set, _delta_time_set, _delta_trans_set
		)
	_rebuild_merged_lists()


## Updates a single beat's symbols (active delta if active, or cached base entry if non-active).
func update_cached_beat(project: Dictionary, beat_key: String, beat_text: String) -> void:
	var pid: String = str(project.get("id", ""))
	if (
		not _base_initialized
		or pid != _indexed_project_id
		or (pid.is_empty() and not is_same(_indexed_project_ref, project))
	):
		rebuild_base_index(project, "", "")
		return
	if not beat_key.is_empty() and beat_key == _active_beat_key:
		update_active_beat_delta(beat_text)
		return
	if beat_key.is_empty():
		return
	if _beat_symbol_cache.has(beat_key):
		var old_var: Variant = _beat_symbol_cache[beat_key]
		if old_var is Dictionary:
			_remove_beat_entry_from_base(old_var as Dictionary)
		_beat_symbol_cache.erase(beat_key)
	var b_chars: Dictionary = {}
	var b_locs: Dictionary = {}
	var b_times: Dictionary = {}
	var b_trans: Dictionary = {}
	if not beat_text.strip_edges().is_empty():
		_index_fountain_text(beat_text, b_chars, b_locs, b_times, b_trans)
	var next_entry: Dictionary = _make_beat_entry(b_chars, b_locs, b_times, b_trans)
	if not _is_beat_entry_empty(next_entry):
		_beat_symbol_cache[beat_key] = next_entry
		_add_beat_entry_to_base(next_entry)
	_rebuild_merged_lists()


## Refreshes only the active-beat delta layer without rescanning the Game Bible or other beats.
func update_active_beat_delta(active_text: String) -> void:
	_delta_index_calls += 1
	_delta_char_set.clear()
	_delta_loc_set.clear()
	_delta_time_set.clear()
	_delta_trans_set.clear()
	if not active_text.strip_edges().is_empty():
		_index_fountain_text(
			active_text, _delta_char_set, _delta_loc_set, _delta_time_set, _delta_trans_set
		)
	_rebuild_merged_lists()


## Merges cached base sets with active-beat delta sets into sorted completion arrays.
func _rebuild_merged_lists() -> void:
	_characters = _merge_sorted_keys(_base_char_set, _delta_char_set)
	_locations = _merge_sorted_keys(_base_loc_set, _delta_loc_set)
	_times = _merge_sorted_keys(_base_time_set, _delta_time_set)
	_transitions = _merge_sorted_keys(_base_trans_set, _delta_trans_set)


## Returns indexed character names (uppercase, sorted).
func get_characters() -> Array[String]:
	return _characters.duplicate()


## Returns indexed scene locations (uppercase, sorted).
func get_locations() -> Array[String]:
	return _locations.duplicate()


## Returns indexed times of day (uppercase, sorted).
func get_times() -> Array[String]:
	return _times.duplicate()


## Returns indexed transitions (uppercase, sorted).
func get_transitions() -> Array[String]:
	return _transitions.duplicate()


## Populates native `CodeEdit` completion options using only the current non-blank block lines.
func populate_code_edit(edit: CodeEdit, forced: bool = false) -> int:
	if edit == null or edit.get_line_count() <= 0:
		return 0
	var caret_line: int = clampi(edit.get_caret_line(), 0, edit.get_line_count() - 1)
	var col: int = edit.get_caret_column()
	var local_lines: PackedStringArray = _extract_local_block(edit, caret_line)
	var suggestions: Array[Dictionary] = get_suggestions(
		local_lines, local_lines.size() - 1, col, forced
	)
	if suggestions.is_empty():
		edit.cancel_code_completion()
		return 0
	for item: Dictionary in suggestions:
		var kind: CodeEdit.CodeCompletionKind = _to_completion_kind(
			int(item.get("kind", CodeEdit.KIND_PLAIN_TEXT))
		)
		var display_txt: String = str(item.get("display", ""))
		var insert_txt: String = str(item.get("insert", display_txt))
		var col_val: Variant = item.get("color")
		var tint: Color = col_val if col_val is Color else Color(0.901961, 0.913725, 0.937255, 1.0)
		edit.add_code_completion_option(kind, display_txt, insert_txt, tint)
	edit.update_code_completion_options(forced)
	return suggestions.size()


## Extracts only the caret line and preceding non-blank block lines from `edit` via `get_line()`.
func _extract_local_block(edit: CodeEdit, caret_line: int) -> PackedStringArray:
	var caret_text: String = edit.get_line(caret_line)
	if caret_line <= 0:
		return PackedStringArray([caret_text])
	var prev_text: String = edit.get_line(caret_line - 1)
	if prev_text.strip_edges().is_empty():
		return PackedStringArray([caret_text])
	var rev_lines: Array[String] = [caret_text, prev_text]
	var idx: int = caret_line - 1
	while idx > 0:
		var candidate: String = edit.get_line(idx - 1)
		if candidate.strip_edges().is_empty():
			break
		rev_lines.append(candidate)
		idx -= 1
	rev_lines.reverse()
	return PackedStringArray(rev_lines)


## Maps an integer kind constant to a typed `CodeEdit.CodeCompletionKind` without unsafe casts.
func _to_completion_kind(kind_id: int) -> CodeEdit.CodeCompletionKind:
	var out: CodeEdit.CodeCompletionKind = CodeEdit.KIND_PLAIN_TEXT
	match kind_id:
		CodeEdit.KIND_CLASS:
			out = CodeEdit.KIND_CLASS
		CodeEdit.KIND_VARIABLE:
			out = CodeEdit.KIND_VARIABLE
		CodeEdit.KIND_ENUM:
			out = CodeEdit.KIND_ENUM
		CodeEdit.KIND_CONSTANT:
			out = CodeEdit.KIND_CONSTANT
		CodeEdit.KIND_SIGNAL:
			out = CodeEdit.KIND_SIGNAL
	return out


## Computes context-aware completion entries for `(lines, line_idx, col)`.
func get_suggestions(
	lines: PackedStringArray, line_idx: int, col: int, forced: bool = false
) -> Array[Dictionary]:
	if lines.is_empty() or line_idx < 0 or line_idx >= lines.size():
		return []
	var raw_line: String = lines[line_idx]
	var safe_col: int = clampi(col, 0, raw_line.length())
	var before_caret: String = raw_line.substr(0, safe_col)
	var after_caret: String = raw_line.substr(safe_col)
	var has_closing_paren: bool = after_caret.begins_with(")")
	var ctx: Dictionary = _line_context(lines, line_idx)
	var prev_blank: bool = bool(ctx.get("prev_blank", true))
	var in_dialogue: bool = bool(ctx.get("in_dialogue", false))
	var scene_prefix: String = ScreenplayModelCls.extract_scene_prefix(before_caret)
	var is_scene: bool = (
		(not scene_prefix.is_empty() and _has_scene_prefix_space(before_caret))
		or _is_forced_scene_prefix(before_caret, raw_line)
	)
	if is_scene:
		return _suggest_scene_parts(before_caret, after_caret.begins_with(" "))
	if (
		in_dialogue
		and before_caret.strip_edges().begins_with("(")
		and not before_caret.contains(")")
	):
		return _suggest_parentheticals(before_caret, has_closing_paren)
	if prev_blank and _is_open_char_extension(before_caret):
		return _suggest_char_extensions(before_caret, has_closing_paren)
	if prev_blank:
		return _suggest_block_start(before_caret, forced)
	return []


## Returns true if `before_caret` is inside an unclosed `(` following a valid character cue.
func _is_open_char_extension(before_caret: String) -> bool:
	var open_pos: int = before_caret.rfind("(")
	if open_pos < 0 or before_caret.rfind(")") >= open_pos:
		return false
	var name_part: String = before_caret.substr(0, open_pos).strip_edges()
	return ScreenplayModelCls.is_character_cue(name_part, true)


## Suggests scene locations or times of day depending on whether ` - ` or ` -` precedes the caret.
func _suggest_scene_parts(
	before_caret: String, has_trailing_space: bool = false
) -> Array[Dictionary]:
	var loc_start: int = _scene_body_start_col(before_caret)
	var dash_pos: int = before_caret.rfind(" -")
	if dash_pos >= loc_start:
		var after_dash: String = before_caret.substr(dash_pos + 2)
		var has_space: bool = after_dash.begins_with(" ")
		var time_phrase: String = after_dash.substr(1) if has_space else after_dash
		var matches: Array[Dictionary] = _match_candidates(
			_times, time_phrase, CodeEdit.KIND_ENUM, HighlighterCls.COLOR_SCENE, true
		)
		if not has_space and not has_trailing_space and not time_phrase.contains(" "):
			for item: Dictionary in matches:
				item["insert"] = " " + str(item.get("insert", ""))
		return matches
	var loc_phrase: String = before_caret.substr(loc_start)
	return _match_candidates(
		_locations, loc_phrase, CodeEdit.KIND_CLASS, HighlighterCls.COLOR_SCENE, true
	)


## Suggests common parentheticals inside a dialogue block after `(`.
func _suggest_parentheticals(before_caret: String, has_closing: bool) -> Array[Dictionary]:
	var open_pos: int = before_caret.rfind("(")
	if open_pos < 0 or before_caret.contains(")"):
		return []
	var typed: String = before_caret.substr(open_pos + 1)
	var suffix: String = "" if has_closing else ")"
	var out: Array[Dictionary] = []
	var low_typed: String = typed.to_lower()
	for p: String in COMMON_PARENTHETICALS:
		if low_typed.is_empty() or p.to_lower().begins_with(low_typed):
			var ins: String = _compute_insert_tail(p, typed) + suffix
			out.append({
				"display": "(%s)" % p,
				"insert": ins,
				"kind": CodeEdit.KIND_PLAIN_TEXT,
				"color": HighlighterCls.COLOR_PAREN
			})
	return out


## Suggests character extensions such as `(V.O.)` and `(CONT'D)` after `(` on a character cue.
func _suggest_char_extensions(before_caret: String, has_closing: bool) -> Array[Dictionary]:
	var open_pos: int = before_caret.rfind("(")
	if open_pos < 0 or before_caret.rfind(")") >= open_pos:
		return []
	var name_part: String = before_caret.substr(0, open_pos).strip_edges()
	if not ScreenplayModelCls.is_character_cue(name_part, true):
		return []
	var typed: String = before_caret.substr(open_pos + 1)
	var suffix: String = "" if has_closing else ")"
	var out: Array[Dictionary] = []
	var up_typed: String = typed.to_upper()
	for ext: String in CHARACTER_EXTENSIONS:
		if up_typed.is_empty() or ext.begins_with(up_typed):
			var ins: String = _compute_insert_tail(ext, typed) + suffix
			out.append({
				"display": "(%s)" % ext,
				"insert": ins,
				"kind": CodeEdit.KIND_CONSTANT,
				"color": HighlighterCls.COLOR_PAREN
			})
	return out


## Suggests character cues, scene intros, and transitions at the start of a new block.
func _suggest_block_start(before_caret: String, forced: bool) -> Array[Dictionary]:
	var trimmed: String = before_caret.strip_edges(true, false)
	if trimmed.begins_with(">"):
		var tr_typed: String = trimmed.substr(1).strip_edges(true, false)
		return _match_candidates(
			_transitions, tr_typed, CodeEdit.KIND_SIGNAL, HighlighterCls.COLOR_TRANSITION, true
		)
	if trimmed.begins_with("@"):
		var ch_typed: String = trimmed.substr(1).strip_edges(true, false)
		return _match_candidates(
			_characters, ch_typed, CodeEdit.KIND_VARIABLE, HighlighterCls.COLOR_CHARACTER, true
		)
	if trimmed.is_empty() and not forced:
		return []
	var out: Array[Dictionary] = []
	out.append_array(_match_candidates(
		_characters, trimmed, CodeEdit.KIND_VARIABLE, HighlighterCls.COLOR_CHARACTER, forced
	))
	out.append_array(_match_candidates(
		SCENE_INTROS, trimmed, CodeEdit.KIND_CLASS, HighlighterCls.COLOR_SCENE, forced
	))
	if forced or trimmed.length() >= 2:
		out.append_array(_match_candidates(
			_transitions, trimmed, CodeEdit.KIND_SIGNAL, HighlighterCls.COLOR_TRANSITION, forced
		))
	return out


## Filters `candidates` by case-insensitive prefix `phrase` and computes CodeEdit `insert` text.
func _match_candidates(
	candidates: Array[String],
	phrase: String,
	kind: int,
	color: Color,
	allow_empty: bool
) -> Array[Dictionary]:
	var up_phrase: String = phrase.to_upper()
	if up_phrase.is_empty() and not allow_empty:
		return []
	var out: Array[Dictionary] = []
	for cand: String in candidates:
		if up_phrase.is_empty() or cand.to_upper().begins_with(up_phrase):
			if not up_phrase.is_empty() and cand.to_upper() == up_phrase:
				continue
			out.append({
				"display": cand,
				"insert": _compute_insert_tail(cand, phrase),
				"kind": kind,
				"color": color
			})
	return out


## Strips already-typed non-word prefix before the active word token to avoid duplicate inserts.
func _compute_insert_tail(candidate: String, typed_phrase: String) -> String:
	var word_start: int = typed_phrase.length()
	while word_start > 0 and _is_word_char(typed_phrase.substr(word_start - 1, 1)):
		word_start -= 1
	if word_start <= 0:
		return candidate
	if candidate.length() >= word_start:
		var prefix_before_word: String = typed_phrase.substr(0, word_start).to_upper()
		if candidate.substr(0, word_start).to_upper() == prefix_before_word:
			return candidate.substr(word_start)
	return candidate


## Returns true if `ch` is an alphanumeric or underscore token char matching CodeEdit word splits.
func _is_word_char(ch: String) -> bool:
	if ch.is_empty():
		return false
	var code: int = ch.unicode_at(0)
	var is_num: bool = code >= 48 and code <= 57
	var is_upper: bool = code >= 65 and code <= 90
	var is_lower: bool = code >= 97 and code <= 122
	return is_num or is_upper or is_lower or ch == "_" or code >= 128


## Returns true if `before_caret` contains a scene prefix followed by whitespace.
func _has_scene_prefix_space(before_caret: String) -> bool:
	var up: String = before_caret.strip_edges(true, false).to_upper()
	for p: String in ["INT./EXT. ", "INT/EXT ", "I/E. ", "I/E ", "EXT. ", "INT. "]:
		if up.begins_with(p):
			return true
	return false


## Returns true if `before_caret` starts a forced Fountain scene heading (`.` excluding `..`).
func _is_forced_scene_prefix(before_caret: String, raw_line: String) -> bool:
	var trimmed_before: String = before_caret.strip_edges(true, false)
	var trimmed_line: String = raw_line.strip_edges(true, false)
	return trimmed_before.begins_with(".") and not trimmed_line.begins_with("..")


## Returns the column index where the location name begins after a scene prefix.
func _scene_body_start_col(before_caret: String) -> int:
	var lead: int = before_caret.length() - before_caret.strip_edges(true, false).length()
	var up: String = before_caret.substr(lead).to_upper()
	for p: String in ["INT./EXT. ", "INT/EXT ", "I/E. ", "I/E ", "EXT. ", "INT. "]:
		if up.begins_with(p):
			return lead + p.length()
	if up.begins_with(".") and not up.begins_with(".."):
		var pos: int = lead + 1
		while pos < before_caret.length() and before_caret.substr(pos, 1) == " ":
			pos += 1
		return pos
	return lead


## Extracts characters and locations from structured Game Bible entities and legacy prose fields.
func _index_bible(project: Dictionary, char_set: Dictionary, loc_set: Dictionary) -> void:
	_bible_index_calls += 1
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return
	var bible: Dictionary = bible_var
	_extract_names_from_blob(str(bible.get("protagonist", "")), char_set)
	_extract_names_from_blob(str(bible.get("characters", "")), char_set)
	_extract_names_from_blob(str(bible.get("world", "")), loc_set)
	if not (bible.get("entities") is Array):
		return
	for item_var: Variant in EntityRegistryCls.get_entities(project):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "")).strip_edges().to_lower()
		if etype == "character":
			_add_entity_names(ent, char_set)
		elif etype == "location":
			_add_entity_names(ent, loc_set)


## Adds an entity's uppercase `display_name` and `aliases` into `target_set`.
func _add_entity_names(ent: Dictionary, target_set: Dictionary) -> void:
	var dname: String = str(ent.get("display_name", "")).strip_edges()
	if not dname.is_empty():
		target_set[dname.to_upper()] = true
	var aliases_var: Variant = ent.get("aliases")
	if aliases_var is Array:
		var aliases_arr: Array = aliases_var
		for alias_var: Variant in aliases_arr:
			var alias: String = str(alias_var).strip_edges()
			if not alias.is_empty():
				target_set[alias.to_upper()] = true
	elif aliases_var is String:
		for part: String in (aliases_var as String).split(","):
			var alias: String = part.strip_edges()
			if not alias.is_empty():
				target_set[alias.to_upper()] = true


## Parses comma/semicolon/newline-separated names from freeform Bible fields.
func _extract_names_from_blob(blob: String, target_set: Dictionary) -> void:
	var normalized: String = blob.replace("\r\n", "\n").replace(";", "\n").replace(",", "\n")
	for raw_entry: String in normalized.split("\n"):
		var entry: String = raw_entry.strip_edges()
		if entry.is_empty():
			continue
		entry = _strip_list_bullet(entry)
		for sep: String in [":", " — ", " – ", " - ", "("]:
			var pos: int = entry.find(sep)
			if pos > 0:
				entry = entry.substr(0, pos).strip_edges()
		if entry.length() >= 2 and entry.length() <= 40:
			target_set[entry.to_upper()] = true


## Removes leading markdown/numbered list bullets (`- `, `* `, `• `, `1. `).
func _strip_list_bullet(entry: String) -> String:
	var text: String = entry
	for prefix: String in ["- ", "* ", "• "]:
		if text.begins_with(prefix):
			text = text.substr(prefix.length()).strip_edges()
	var dot_pos: int = text.find(". ")
	if dot_pos > 0 and dot_pos <= 3 and text.substr(0, dot_pos).is_valid_int():
		text = text.substr(dot_pos + 2).strip_edges()
	return text


## Indexes cues, locations, times, and transitions across `_project["script"]["beat_scripts"]`.
func _index_beat_scripts(
	project: Dictionary,
	char_set: Dictionary,
	loc_set: Dictionary,
	time_set: Dictionary,
	trans_set: Dictionary,
	exclude_beat_key: String = ""
) -> void:
	_beat_scripts_index_calls += 1
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		return
	var scr: Dictionary = scr_var
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		return
	var beat_scripts: Dictionary = bs_var
	for key_var: Variant in beat_scripts.keys():
		var beat_key: String = str(key_var)
		if not exclude_beat_key.is_empty() and beat_key == exclude_beat_key:
			continue
		var val: Variant = beat_scripts[key_var]
		var text: String = ""
		if val is Dictionary:
			var d: Dictionary = val
			text = str(d.get("fountain", d.get("text", "")))
		elif val != null:
			text = str(val)
		if not text.strip_edges().is_empty():
			var b_chars: Dictionary = {}
			var b_locs: Dictionary = {}
			var b_times: Dictionary = {}
			var b_trans: Dictionary = {}
			_index_fountain_text(text, b_chars, b_locs, b_times, b_trans)
			var entry: Dictionary = _make_beat_entry(b_chars, b_locs, b_times, b_trans)
			if not _is_beat_entry_empty(entry):
				_beat_symbol_cache[beat_key] = entry
				_increment_base_from_set(char_set, b_chars)
				_increment_base_from_set(loc_set, b_locs)
				_increment_base_from_set(time_set, b_times)
				_increment_base_from_set(trans_set, b_trans)


## Wraps per-beat symbol dictionaries into a structured cache entry.
func _make_beat_entry(
	chars: Dictionary, locs: Dictionary, times: Dictionary, trans: Dictionary
) -> Dictionary:
	return {"chars": chars, "locs": locs, "times": times, "trans": trans}


## Returns true when a per-beat cache entry contains no symbols in any category.
func _is_beat_entry_empty(entry: Dictionary) -> bool:
	for k: String in ["chars", "locs", "times", "trans"]:
		var d_var: Variant = entry.get(k)
		if d_var is Dictionary and not (d_var as Dictionary).is_empty():
			return false
	return true


## Increments `_base_*_set` counts once per symbol present in `entry`.
func _add_beat_entry_to_base(entry: Dictionary) -> void:
	var c_var: Variant = entry.get("chars")
	if c_var is Dictionary:
		_increment_base_from_set(_base_char_set, c_var as Dictionary)
	var l_var: Variant = entry.get("locs")
	if l_var is Dictionary:
		_increment_base_from_set(_base_loc_set, l_var as Dictionary)
	var ti_var: Variant = entry.get("times")
	if ti_var is Dictionary:
		_increment_base_from_set(_base_time_set, ti_var as Dictionary)
	var tr_var: Variant = entry.get("trans")
	if tr_var is Dictionary:
		_increment_base_from_set(_base_trans_set, tr_var as Dictionary)


## Decrements `_base_*_set` counts once per symbol present in `entry`, erasing zero-count keys.
func _remove_beat_entry_from_base(entry: Dictionary) -> void:
	var c_var: Variant = entry.get("chars")
	if c_var is Dictionary:
		_decrement_base_from_set(_base_char_set, c_var as Dictionary)
	var l_var: Variant = entry.get("locs")
	if l_var is Dictionary:
		_decrement_base_from_set(_base_loc_set, l_var as Dictionary)
	var ti_var: Variant = entry.get("times")
	if ti_var is Dictionary:
		_decrement_base_from_set(_base_time_set, ti_var as Dictionary)
	var tr_var: Variant = entry.get("trans")
	if tr_var is Dictionary:
		_decrement_base_from_set(_base_trans_set, tr_var as Dictionary)


## Increments integer reference counts in `base_set` for each key in `sym_set`.
func _increment_base_from_set(base_set: Dictionary, sym_set: Dictionary) -> void:
	for k: Variant in sym_set.keys():
		base_set[k] = int(base_set.get(k, 0)) + 1


## Decrements integer reference counts in `base_set` for each key in `sym_set`, erasing <= 0.
func _decrement_base_from_set(base_set: Dictionary, sym_set: Dictionary) -> void:
	for k: Variant in sym_set.keys():
		var next_cnt: int = int(base_set.get(k, 0)) - 1
		if next_cnt <= 0:
			base_set.erase(k)
		else:
			base_set[k] = next_cnt


## Scans a Fountain text block for character cues, scene locations, times, and transitions.
func _index_fountain_text(
	fountain_text: String,
	char_set: Dictionary,
	loc_set: Dictionary,
	time_set: Dictionary,
	trans_set: Dictionary
) -> void:
	var lines: PackedStringArray = fountain_text.replace("\r\n", "\n").split("\n")
	var prev_blank: bool = true
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			prev_blank = true
			continue
		if ScreenplayModelCls.is_scene_heading(trimmed):
			_index_scene_heading(trimmed, loc_set, time_set)
		elif ScreenplayModelCls.is_transition(trimmed):
			var tr: String = trimmed.trim_prefix(">").strip_edges().to_upper()
			if not tr.is_empty():
				trans_set[tr] = true
		elif ScreenplayModelCls.is_character_cue(trimmed, prev_blank):
			var cue: String = trimmed.trim_prefix("@").trim_suffix("^").strip_edges()
			var paren_idx: int = cue.find("(")
			if paren_idx > 0:
				cue = cue.substr(0, paren_idx).strip_edges()
			if not cue.is_empty():
				char_set[cue.to_upper()] = true
		prev_blank = false


## Splits a Fountain scene heading into location and optional time-of-day tag.
func _index_scene_heading(trimmed: String, loc_set: Dictionary, time_set: Dictionary) -> void:
	var body: String = trimmed.trim_prefix(".").strip_edges()
	var up: String = body.to_upper()
	for p: String in ["INT./EXT. ", "INT./EXT.", "INT/EXT ", "I/E. ", "I/E ", "EXT. ", "INT. "]:
		if up.begins_with(p):
			body = body.substr(p.length()).strip_edges()
			break
	if body.is_empty():
		return
	var dash_pos: int = body.rfind(" - ")
	if dash_pos > 0:
		var loc: String = body.substr(0, dash_pos).strip_edges().to_upper()
		var time_tag: String = body.substr(dash_pos + 3).strip_edges().to_upper()
		if not loc.is_empty():
			loc_set[loc] = true
		if not time_tag.is_empty():
			time_set[time_tag] = true
		return
	loc_set[body.to_upper()] = true


## Determines `prev_blank` and `in_dialogue` for `line_idx` inside `lines`.
func _line_context(lines: PackedStringArray, line_idx: int) -> Dictionary:
	if line_idx <= 0:
		return {"prev_blank": true, "in_dialogue": false}
	if lines[line_idx - 1].strip_edges().is_empty():
		return {"prev_blank": true, "in_dialogue": false}
	var block_start: int = line_idx - 1
	while block_start > 0 and not lines[block_start - 1].strip_edges().is_empty():
		block_start -= 1
	var in_dlg: bool = ScreenplayModelCls.is_character_cue(lines[block_start].strip_edges(), true)
	for k: int in range(block_start + 1, line_idx):
		if ScreenplayModelCls.is_seq_or_heading_or_transition(lines[k].strip_edges()):
			in_dlg = false
	return {"prev_blank": false, "in_dialogue": in_dlg}


## Returns sorted string keys from the union of `base_set` and `delta_set`.
func _merge_sorted_keys(base_set: Dictionary, delta_set: Dictionary) -> Array[String]:
	if delta_set.is_empty():
		return _sorted_keys(base_set)
	var merged: Dictionary = base_set.duplicate()
	for k: Variant in delta_set.keys():
		merged[k] = true
	return _sorted_keys(merged)


## Returns sorted string keys from a dictionary set.
func _sorted_keys(set_dict: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k: Variant in set_dict.keys():
		out.append(str(k))
	out.sort()
	return out
