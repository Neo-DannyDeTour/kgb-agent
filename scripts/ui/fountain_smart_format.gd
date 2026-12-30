## Smart Fountain formatting, Tab/Shift+Tab cycling, smart Enter, and live auto-uppercase helpers.
class_name FountainSmartFormat
extends RefCounted

## Shared Fountain classifier and text helpers preload.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Format cycle stage identifiers matching [ScreenplayTab].
const FMT_ACTION: int = 0
const FMT_CHARACTER: int = 1
const FMT_DIALOGUE: int = 2
const FMT_PAREN: int = 3
const FMT_TRANSITION: int = 4
const FMT_SCENE: int = 5
const FMT_COUNT: int = 6


## Standard uppercase transitions without `TO:` recognized for smart Enter and format cycling.
const KNOWN_TRANSITIONS: Array[String] = [
	"FADE IN:", "FADE OUT.", "FADE TO BLACK.", "FADE FROM BLACK.",
	"CUT TO BLACK.", "FADE TO WHITE.", "BACK TO SCENE", "INTERCUT:",
	"TIME CUT:", "FLASHBACK:", "END FLASHBACK.", "MONTAGE:",
	"END MONTAGE.", "SERIES OF SHOTS:", "TITLE CARD:", "SUPER:", "CHYRON:"
]


## Returns true if `trimmed` is a Fountain transition or a known standard screenplay transition.
static func _is_transition_line(trimmed: String) -> bool:
	if ScreenplayModelCls.is_transition(trimmed):
		return true
	return not trimmed.is_empty() and trimmed == trimmed.to_upper() and KNOWN_TRANSITIONS.has(trimmed)


## Formats `raw` line text to the requested Fountain element `stage`.
static func format_line(raw: String, stage: int) -> String:
	var scene_prefix: String = ScreenplayModelCls.extract_scene_prefix(raw)
	var core: String = strip_fountain_markers(raw)
	var formatted: String = core
	match stage:
		FMT_ACTION:
			if not core.is_empty() and core == core.to_upper():
				formatted = ScreenplayModelCls.to_sentence_case(core)
		FMT_CHARACTER:
			formatted = core.to_upper() if not core.is_empty() else "CHARACTER"
		FMT_DIALOGUE:
			if not core.is_empty() and core == core.to_upper():
				formatted = ScreenplayModelCls.to_sentence_case(core)
		FMT_PAREN:
			formatted = "(%s)" % (core.to_lower() if not core.is_empty() else "beat")
		FMT_TRANSITION:
			var tr_base: String = core.to_upper() if not core.is_empty() else "CUT"
			if tr_base.ends_with("TO:"):
				formatted = tr_base
			elif tr_base.ends_with(":") or tr_base.ends_with(".") or KNOWN_TRANSITIONS.has(tr_base):
				formatted = "> %s" % tr_base
			else:
				formatted = "%s TO:" % tr_base
		FMT_SCENE:
			var prefix: String = scene_prefix if not scene_prefix.is_empty() else "INT. "
			var sc_base: String = core.to_upper() if not core.is_empty() else "LOCATION - DAY"
			formatted = "%s%s" % [prefix, sc_base]
	return formatted


## Strips common Fountain line prefixes/wrappers to recover raw text for format cycling.
static func strip_fountain_markers(line: String) -> String:
	var text: String = line.strip_edges()
	if text.begins_with(">") and text.ends_with("<") and text.length() >= 2:
		text = text.substr(1, text.length() - 2).strip_edges()
	if text.begins_with(".") and not text.begins_with(".."):
		text = text.substr(1).strip_edges()
	elif text.begins_with("@") or text.begins_with("!") or text.begins_with("~"):
		text = text.substr(1).strip_edges()
	if text.ends_with("^"):
		text = text.substr(0, text.length() - 1).strip_edges()
	var up: String = text.to_upper()
	for prefix: String in [
		"INT./EXT. ", "INT./EXT.", "INT/EXT ", "INT. ", "EXT. ", "I/E. ", "I/E "
	]:
		if up.begins_with(prefix):
			text = text.substr(prefix.length()).strip_edges()
			break
	if text.begins_with(">") and not text.ends_with("<"):
		text = text.substr(1).strip_edges()
	if text.begins_with("(") and text.ends_with(")") and text.length() >= 2:
		text = text.substr(1, text.length() - 2).strip_edges()
	if text.to_upper().ends_with(" TO:") and text == text.to_upper():
		text = text.substr(0, text.length() - 4).strip_edges()
	return text


## Computes the next format stage for Tab (`reverse=false`) or Shift+Tab (`reverse=true`).
static func next_cycle_stage(
	last_line: int,
	last_stage: int,
	line_idx: int,
	reverse: bool,
	raw_line: String = "",
	prev_blank: bool = true,
	in_dialogue: bool = false
) -> int:
	var delta: int = -1 if reverse else 1
	if line_idx == last_line and last_stage >= 0:
		return (last_stage + delta + FMT_COUNT) % FMT_COUNT
	var detected: int = detect_line_stage(raw_line, prev_blank, in_dialogue)
	return (detected + delta + FMT_COUNT) % FMT_COUNT


## Detects the Fountain format stage of `raw_line` given `prev_blank` and `in_dialogue`.
static func detect_line_stage(raw_line: String, prev_blank: bool, in_dialogue: bool) -> int:
	var trimmed: String = raw_line.strip_edges()
	if trimmed.is_empty():
		return FMT_ACTION
	if ScreenplayModelCls.is_scene_heading(trimmed):
		return FMT_SCENE
	if _is_transition_line(trimmed):
		return FMT_TRANSITION
	if ScreenplayModelCls.is_character_cue(trimmed, prev_blank):
		return FMT_CHARACTER
	if in_dialogue and ScreenplayModelCls.is_parenthetical(trimmed):
		return FMT_PAREN
	return FMT_DIALOGUE if in_dialogue else FMT_ACTION


## Computes smart Enter behavior at `(line_idx, col)` inside `lines`.
static func compute_enter_action(
	lines: PackedStringArray, line_idx: int, col: int
) -> Dictionary:
	if lines.is_empty() or line_idx < 0 or line_idx >= lines.size():
		return {"handled": false, "move_to_eol": false, "insert_text": "\n"}
	var raw_line: String = lines[line_idx]
	var trimmed: String = raw_line.strip_edges()
	var ctx: Dictionary = compute_line_context(lines, line_idx)
	var prev_blank: bool = bool(ctx.get("prev_blank", true))
	var in_dialogue: bool = bool(ctx.get("in_dialogue", false))
	var at_eol: bool = col >= raw_line.length()
	if in_dialogue and ScreenplayModelCls.is_parenthetical(trimmed):
		var right_before_close: bool = (
			col == raw_line.length() - 1 and raw_line.ends_with(")")
		)
		if at_eol or right_before_close:
			return {"handled": true, "move_to_eol": true, "insert_text": "\n"}
	if not at_eol:
		return {"handled": false, "move_to_eol": false, "insert_text": "\n"}
	return _compute_eol_enter_action(trimmed, prev_blank, in_dialogue)


## Resolves smart Enter insertion when caret is at end-of-line.
static func _compute_eol_enter_action(
	trimmed: String, prev_blank: bool, in_dialogue: bool
) -> Dictionary:
	if trimmed.is_empty():
		if in_dialogue:
			return {"handled": true, "move_to_eol": false, "insert_text": "\n"}
		return {"handled": false, "move_to_eol": false, "insert_text": "\n"}
	if ScreenplayModelCls.is_scene_heading(trimmed) or _is_transition_line(trimmed):
		return {"handled": true, "move_to_eol": false, "insert_text": "\n\n"}
	if ScreenplayModelCls.is_character_cue(trimmed, prev_blank):
		return {"handled": true, "move_to_eol": false, "insert_text": "\n"}
	return {"handled": false, "move_to_eol": false, "insert_text": "\n"}


## Auto-uppercases typed lowercase/mixed-case scene intro prefixes (`ext.` -> `EXT.`, etc.).
static func auto_uppercase_scene_prefix(line: String, col: int) -> Dictionary:
	var safe_col: int = clampi(col, 0, line.length())
	var lead: int = line.length() - line.strip_edges(true, false).length()
	if safe_col <= lead:
		return {"changed": false, "new_line": line}
	var body: String = line.substr(lead)
	var up: String = body.to_upper()
	for target: String in ["INT./EXT.", "INT/EXT ", "I/E.", "I/E ", "EXT.", "INT."]:
		if up.begins_with(target) and safe_col >= lead + target.length():
			var current_seg: String = body.substr(0, target.length())
			if current_seg != target:
				var updated: String = (
					line.substr(0, lead) + target + body.substr(target.length())
				)
				return {"changed": true, "new_line": updated}
			return {"changed": false, "new_line": line}
	return {"changed": false, "new_line": line}


## Determines `prev_blank` and `in_dialogue` for `line_idx` inside `lines`.
static func compute_line_context(lines: PackedStringArray, line_idx: int) -> Dictionary:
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


## Configures a screenplay `CodeEdit` with clean gutters, completion, auto-brace, and highlighter.
static func configure_code_edit(edit: CodeEdit, highlighter: SyntaxHighlighter) -> void:
	edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	edit.minimap_draw = false
	edit.gutters_draw_breakpoints_gutter = false
	edit.gutters_draw_bookmarks = false
	edit.gutters_draw_executing_lines = false
	edit.gutters_draw_line_numbers = false
	edit.gutters_draw_fold_gutter = false
	edit.code_completion_enabled = true
	var prefixes: Array[String] = [".", "-", "(", ">", "@"]
	edit.code_completion_prefixes = prefixes
	edit.auto_brace_completion_enabled = true
	edit.auto_brace_completion_highlight_matching = true
	edit.auto_brace_completion_pairs = {"(": ")"}
	edit.syntax_highlighter = highlighter


## Replaces `[from_line:from_col .. to_line:to_col]` using a CodeEdit complex op to preserve undo.
static func replace_range_undo_safe(
	edit: CodeEdit,
	from_line: int,
	from_col: int,
	to_line: int,
	to_col: int,
	replacement: String,
	caret_line: int = -1,
	caret_col: int = -1
) -> bool:
	if edit == null or edit.get_line_count() <= 0:
		return false
	var max_line: int = edit.get_line_count() - 1
	var s_line: int = clampi(from_line, 0, max_line)
	var e_line: int = clampi(to_line, 0, max_line)
	var s_col: int = clampi(from_col, 0, edit.get_line(s_line).length())
	var e_col: int = clampi(to_col, 0, edit.get_line(e_line).length())
	edit.begin_complex_operation()
	edit.deselect()
	if s_line == e_line and s_col == e_col:
		edit.set_caret_line(s_line)
		edit.set_caret_column(s_col)
		if not replacement.is_empty():
			edit.insert_text_at_caret(replacement)
	else:
		edit.select(s_line, s_col, e_line, e_col)
		if replacement.is_empty():
			edit.delete_selection()
		else:
			edit.insert_text_at_caret(replacement)
	edit.deselect()
	if caret_line >= 0:
		var target_line: int = clampi(caret_line, 0, maxi(0, edit.get_line_count() - 1))
		edit.set_caret_line(target_line)
		if caret_col >= 0:
			edit.set_caret_column(clampi(caret_col, 0, edit.get_line(target_line).length()))
	edit.end_complex_operation()
	return true


## Replaces `line_idx` in `edit` with `new_text` while preserving CodeEdit undo history.
static func replace_line_undo_safe(
	edit: CodeEdit, line_idx: int, new_text: String, caret_col: int = -1
) -> bool:
	if edit == null or line_idx < 0 or line_idx >= edit.get_line_count():
		return false
	var old_text: String = edit.get_line(line_idx)
	var target_col: int = caret_col if caret_col >= 0 else new_text.length()
	if old_text == new_text:
		edit.set_caret_line(line_idx)
		edit.set_caret_column(clampi(target_col, 0, new_text.length()))
		return false
	return replace_range_undo_safe(
		edit, line_idx, 0, line_idx, old_text.length(), new_text, line_idx, target_col
	)


## Applies live scene intro auto-uppercase on the caret line; returns true if modified.
static func apply_auto_uppercase(edit: CodeEdit) -> bool:
	var line_idx: int = edit.get_caret_line()
	var col: int = edit.get_caret_column()
	var cur_line: String = edit.get_line(line_idx)
	var auto_up: Dictionary = auto_uppercase_scene_prefix(cur_line, col)
	if not bool(auto_up.get("changed", false)):
		return false
	var new_line: String = str(auto_up.get("new_line", cur_line))
	return replace_line_undo_safe(edit, line_idx, new_line, col)


## Computes the next format cycle stage for the caret line of `edit`.
static func compute_next_stage_for_edit(
	edit: CodeEdit, last_line: int, last_stage: int, reverse: bool
) -> int:
	var line_idx: int = edit.get_caret_line()
	var lines: PackedStringArray = edit.text.replace("\r\n", "\n").split("\n")
	var ctx: Dictionary = compute_line_context(lines, line_idx)
	return next_cycle_stage(
		last_line, last_stage, line_idx, reverse, edit.get_line(line_idx),
		bool(ctx.get("prev_blank", true)), bool(ctx.get("in_dialogue", false))
	)


## Applies smart Fountain Enter transitions on `edit`; returns true if handled.
static func apply_smart_enter(edit: CodeEdit) -> bool:
	var line_idx: int = edit.get_caret_line()
	var col: int = edit.get_caret_column()
	var lines: PackedStringArray = edit.text.replace("\r\n", "\n").split("\n")
	var action: Dictionary = compute_enter_action(lines, line_idx, col)
	if not bool(action.get("handled", false)):
		return false
	if bool(action.get("move_to_eol", false)):
		edit.set_caret_column(edit.get_line(line_idx).length())
	edit.insert_text_at_caret(str(action.get("insert_text", "\n")))
	return true
