## Syntax highlighter for Fountain screenplays matching the dark pro theme palette.
class_name FountainSyntaxHighlighter
extends SyntaxHighlighter

## Shared Fountain classifier preload.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Dark pro theme color palette preload.
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")

## Color for `SEQ.` beat headers (amber, matching BBCode preview `#F59E0B`).
const COLOR_SEQ: Color = Color(0.960784, 0.619608, 0.043137, 1.0)

## Color for scene headings (`INT.`, `EXT.`, etc., matching `#60A5FA`).
const COLOR_SCENE: Color = Color(0.376471, 0.647059, 0.980392, 1.0)

## Color for character cue names (soft violet `#C4B5FD`).
const COLOR_CHARACTER: Color = Color(0.768627, 0.709804, 0.992157, 1.0)

## Color for parentheticals and character extensions (muted gray `#9CA3AF`).
const COLOR_PAREN: Color = Color(0.611765, 0.639216, 0.686275, 1.0)

## Color for transitions (`CUT TO:`, `> FADE OUT.`, warm coral `#FB923C`).
const COLOR_TRANSITION: Color = Color(0.984314, 0.572549, 0.235294, 1.0)

## Color for inline and standalone `[[notes]]` (mint green `#6EE7B7`).
const COLOR_NOTE: Color = Color(0.431373, 0.905882, 0.717647, 1.0)

## Color for `= synopsis` lines (dim gray `#6B7280`).
const COLOR_SYNOPSIS: Color = Color(0.419608, 0.447059, 0.501961, 1.0)

## Color for dialogue text (primary readable foreground `#E6E9EF`).
const COLOR_DIALOGUE: Color = ThemeBuilderCls.TEXT_PRIMARY

## Color for action prose (slightly softer primary `#D1D5DB`).
const COLOR_ACTION: Color = Color(0.819608, 0.835294, 0.858824, 1.0)


## Returns Godot `TextEdit`/`CodeEdit` column-to-color map for `line`.
func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var te: TextEdit = get_text_edit()
	if te == null or line < 0 or line >= te.get_line_count():
		return {}
	var raw_line: String = te.get_line(line)
	var ctx: Dictionary = _compute_line_context(te, line)
	return highlight_line_with_context(
		raw_line, bool(ctx.get("prev_blank", true)), bool(ctx.get("in_dialogue", false))
	)


## Pure helper returning column-to-color map for `raw_line` given Fountain block context.
func highlight_line_with_context(
	raw_line: String, prev_blank: bool, in_dialogue: bool
) -> Dictionary:
	var trimmed: String = raw_line.strip_edges()
	if trimmed.is_empty():
		return {}
	if ScreenplayModelCls.is_continuous_beat_divider(trimmed):
		return {0: {"color": COLOR_SEQ}}
	var base_color: Color = _resolve_base_color(trimmed, prev_blank, in_dialogue)
	var out: Dictionary = {}
	if base_color == COLOR_CHARACTER:
		_apply_character_and_notes(out, raw_line, base_color)
		return out
	_apply_color_with_inline_notes(out, raw_line, 0, raw_line.length(), base_color)
	return out


## Resolves the base Fountain element color for a non-empty `trimmed` line.
func _resolve_base_color(trimmed: String, prev_blank: bool, in_dialogue: bool) -> Color:
	if ScreenplayModelCls.is_seq_heading(trimmed):
		return COLOR_SEQ
	if ScreenplayModelCls.is_synopsis(trimmed):
		return COLOR_SYNOPSIS
	if ScreenplayModelCls.is_scene_heading(trimmed):
		return COLOR_SCENE
	if ScreenplayModelCls.is_transition(trimmed):
		return COLOR_TRANSITION
	if ScreenplayModelCls.is_character_cue(trimmed, prev_blank):
		return COLOR_CHARACTER
	return _resolve_body_color(trimmed, in_dialogue)


## Resolves dialogue, parenthetical, or action color for non-header lines.
func _resolve_body_color(trimmed: String, in_dialogue: bool) -> Color:
	if in_dialogue and ScreenplayModelCls.is_parenthetical(trimmed):
		return COLOR_PAREN
	if in_dialogue:
		return COLOR_DIALOGUE
	return COLOR_ACTION


## Scans backward to the nearest blank line in `te` to determine `prev_blank` and `in_dialogue`.
func _compute_line_context(te: TextEdit, line: int) -> Dictionary:
	if line <= 0:
		return {"prev_blank": true, "in_dialogue": false}
	var prev_trim: String = te.get_line(line - 1).strip_edges()
	if prev_trim.is_empty() or ScreenplayModelCls.is_continuous_beat_divider(prev_trim):
		return {"prev_blank": true, "in_dialogue": false}
	var block_start: int = line - 1
	while block_start > 0:
		var cand: String = te.get_line(block_start - 1).strip_edges()
		if cand.is_empty() or ScreenplayModelCls.is_continuous_beat_divider(cand):
			break
		block_start -= 1
	var first_trim: String = te.get_line(block_start).strip_edges()
	var in_dlg: bool = ScreenplayModelCls.is_character_cue(first_trim, true)
	for k: int in range(block_start + 1, line):
		var t_k: String = te.get_line(k).strip_edges()
		if ScreenplayModelCls.is_seq_or_heading_or_transition(t_k):
			in_dlg = false
	return {"prev_blank": false, "in_dialogue": in_dlg}


## Highlights character cues while coloring `(V.O.)` / `(CONT'D)` extensions and `[[notes]]`.
func _apply_character_and_notes(out: Dictionary, raw_line: String, base_color: Color) -> void:
	var note_pos: int = raw_line.find("[[")
	var paren_pos: int = raw_line.find("(")
	var has_ext: bool = paren_pos >= 0 and (note_pos < 0 or paren_pos < note_pos)
	if not has_ext:
		_apply_color_with_inline_notes(out, raw_line, 0, raw_line.length(), base_color)
		return
	var close_paren: int = raw_line.find(")", paren_pos + 1)
	var ext_end: int = close_paren + 1 if close_paren >= 0 else raw_line.length()
	_apply_color_with_inline_notes(out, raw_line, 0, paren_pos, base_color)
	out[paren_pos] = {"color": COLOR_PAREN}
	if ext_end < raw_line.length():
		_apply_color_with_inline_notes(out, raw_line, ext_end, raw_line.length(), base_color)


## Emits ascending column spans in `[start_col, end_col)` with inline `[[notes]]` in `COLOR_NOTE`.
func _apply_color_with_inline_notes(
	out: Dictionary, raw_line: String, start_col: int, end_col: int, base_color: Color
) -> void:
	var idx: int = start_col
	while idx < end_col:
		var open_pos: int = raw_line.find("[[", idx)
		if open_pos < 0 or open_pos >= end_col:
			out[idx] = {"color": base_color}
			return
		if open_pos > idx:
			out[idx] = {"color": base_color}
		var close_pos: int = raw_line.find("]]", open_pos + 2)
		out[open_pos] = {"color": COLOR_NOTE}
		if close_pos < 0 or close_pos + 2 > end_col:
			return
		idx = close_pos + 2
