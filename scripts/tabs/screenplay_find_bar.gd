## Inline Find & Replace bar controller for the screenplay [TextEdit].
class_name ScreenplayFindBar
extends PanelContainer

## Emitted after one or more text replacements are applied to the bound editor.
signal text_replaced

## Bound screenplay [TextEdit] searched and modified by this bar.
var _editor: TextEdit = null

## Ordered match spans (`{"line": int, "col": int, "len": int}`) for the current query.
var _matches: Array[Dictionary] = []

## Index of the currently selected match inside `_matches` (`-1` when none).
var _current_idx: int = -1

@onready var _find_edit: LineEdit = $FindVBox/FindRow/FindEdit
@onready var _match_lbl: Label = $FindVBox/FindRow/MatchCountLabel
@onready var _prev_btn: Button = $FindVBox/FindRow/PrevMatchBtn
@onready var _next_btn: Button = $FindVBox/FindRow/NextMatchBtn
@onready var _close_btn: Button = $FindVBox/FindRow/CloseFindBtn
@onready var _replace_row: HBoxContainer = $FindVBox/ReplaceRow
@onready var _replace_edit: LineEdit = $FindVBox/ReplaceRow/ReplaceEdit
@onready var _replace_btn: Button = $FindVBox/ReplaceRow/ReplaceBtn
@onready var _replace_all_btn: Button = $FindVBox/ReplaceRow/ReplaceAllBtn


## Disables frame loops, validates node refs, and wires local widget signals.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	assert(_find_edit != null and _match_lbl != null and _prev_btn != null)
	assert(_next_btn != null and _close_btn != null and _replace_row != null)
	assert(_replace_edit != null and _replace_btn != null and _replace_all_btn != null)
	_find_edit.text_changed.connect(_on_find_text_changed)
	_find_edit.text_submitted.connect(_on_find_submitted)
	_find_edit.gui_input.connect(_on_bar_gui_input)
	_replace_edit.text_submitted.connect(func(_t: String) -> void: _replace_current())
	_replace_edit.gui_input.connect(_on_bar_gui_input)
	_prev_btn.pressed.connect(find_prev)
	_next_btn.pressed.connect(find_next)
	_replace_btn.pressed.connect(_replace_current)
	_replace_all_btn.pressed.connect(_replace_all)
	_close_btn.pressed.connect(close_bar)
	_update_match_label()


## Binds the target screenplay [TextEdit] controlled by this find bar.
func bind_editor(editor: TextEdit) -> void:
	_editor = editor


## Opens the bar (optionally showing the Replace row), seeds selection, and focuses input.
func open_bar(show_replace: bool) -> void:
	visible = true
	_replace_row.visible = show_replace
	if _editor != null:
		var sel: String = _editor.get_selected_text()
		if not sel.is_empty() and not sel.contains("\n"):
			_find_edit.text = sel
	_rebuild_matches(true)
	if show_replace and not _find_edit.text.is_empty():
		_replace_edit.grab_focus()
		_replace_edit.select_all()
	else:
		_find_edit.grab_focus()
		_find_edit.select_all()


## Closes the bar, clears transient match state, and returns focus to the editor.
func close_bar() -> void:
	visible = false
	_matches.clear()
	_current_idx = -1
	_update_match_label()
	if _editor != null and _editor.visible:
		_editor.grab_focus()


## Updates labels and placeholders for EN/RU localization.
func apply_localization(lang: String) -> void:
	var is_ru: bool = lang == "ru"
	_find_edit.placeholder_text = "Найти..." if is_ru else "Find..."
	_replace_edit.placeholder_text = "Заменить на..." if is_ru else "Replace with..."
	_prev_btn.text = "Назад" if is_ru else "Prev"
	_next_btn.text = "Далее" if is_ru else "Next"
	_replace_btn.text = "Заменить" if is_ru else "Replace"
	_replace_all_btn.text = "Заменить все" if is_ru else "Replace All"


## Recomputes matches against current editor contents without moving focus.
func refresh_matches() -> void:
	if not visible:
		return
	_rebuild_matches(false)


## Steps to the next match with wrap-around.
func find_next() -> void:
	_step_match(1)


## Steps to the previous match with wrap-around.
func find_prev() -> void:
	_step_match(-1)


## Handles live query typing inside `_find_edit`.
func _on_find_text_changed(_new_text: String) -> void:
	_rebuild_matches(true)


## Handles Enter / Shift+Enter inside `_find_edit`.
func _on_find_submitted(_submitted_text: String) -> void:
	if Input.is_key_pressed(KEY_SHIFT):
		find_prev()
	else:
		find_next()


## Handles Escape, Ctrl+F, and Ctrl+H while focus is inside the find/replace inputs.
func _on_bar_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.keycode == KEY_ESCAPE:
		close_bar()
		accept_event()
		return
	if key_ev.ctrl_pressed and (key_ev.keycode == KEY_F or key_ev.keycode == KEY_H):
		open_bar(key_ev.keycode == KEY_H)
		accept_event()


## Scans `_editor` case-insensitively for all occurrences of the current find query.
func _rebuild_matches(jump_to_nearest: bool) -> void:
	_matches.clear()
	_current_idx = -1
	var query: String = _find_edit.text
	if _editor == null or query.is_empty():
		_update_match_label()
		return
	var q_low: String = query.to_lower()
	var q_len: int = query.length()
	for line_idx: int in range(_editor.get_line_count()):
		var line_low: String = _editor.get_line(line_idx).to_lower()
		var pos: int = line_low.find(q_low, 0)
		while pos >= 0:
			_matches.append({"line": line_idx, "col": pos, "len": q_len})
			pos = line_low.find(q_low, pos + maxi(1, q_len))
	if _matches.is_empty():
		_update_match_label()
		return
	if jump_to_nearest:
		_current_idx = _find_nearest_match_index()
		_select_current_match()
	else:
		_current_idx = 0
		_update_match_label()


## Returns the first match index at or after the editor's current caret (wrapping to 0).
func _find_nearest_match_index() -> int:
	var caret_line: int = _editor.get_caret_line()
	var caret_col: int = _editor.get_caret_column()
	for i: int in range(_matches.size()):
		var m: Dictionary = _matches[i]
		var m_line: int = int(m.get("line", 0))
		var m_col: int = int(m.get("col", 0))
		if m_line > caret_line or (m_line == caret_line and m_col >= caret_col):
			return i
	return 0


## Advances `_current_idx` by `delta` with wrap-around and highlights the target match.
func _step_match(delta: int) -> void:
	if _matches.is_empty():
		_rebuild_matches(true)
		return
	_current_idx = posmod(_current_idx + delta, _matches.size())
	_select_current_match()


## Selects the active match span in `_editor` and centers the viewport on it.
func _select_current_match() -> void:
	if _editor == null or _current_idx < 0 or _current_idx >= _matches.size():
		_update_match_label()
		return
	var m: Dictionary = _matches[_current_idx]
	var line_idx: int = int(m.get("line", 0))
	var col_idx: int = int(m.get("col", 0))
	var match_len: int = int(m.get("len", 0))
	_editor.set_caret_line(line_idx)
	_editor.set_caret_column(col_idx + match_len)
	_editor.select(line_idx, col_idx, line_idx, col_idx + match_len)
	_editor.center_viewport_to_caret()
	_update_match_label()


## Replaces the currently highlighted match and advances to the next match.
func _replace_current() -> void:
	if _editor == null or _find_edit.text.is_empty():
		return
	if _matches.is_empty() or _current_idx < 0 or _current_idx >= _matches.size():
		_rebuild_matches(true)
		if _matches.is_empty():
			return
	var m: Dictionary = _matches[_current_idx]
	var line_idx: int = int(m.get("line", 0))
	var col_idx: int = int(m.get("col", 0))
	var match_len: int = int(m.get("len", 0))
	var line_txt: String = _editor.get_line(line_idx)
	if line_txt.substr(col_idx, match_len).to_lower() != _find_edit.text.to_lower():
		_rebuild_matches(true)
		return
	var rep: String = _replace_edit.text
	var updated: String = (
		line_txt.substr(0, col_idx) + rep + line_txt.substr(col_idx + match_len)
	)
	_editor.set_line(line_idx, updated)
	_editor.set_caret_line(line_idx)
	_editor.set_caret_column(col_idx + rep.length())
	text_replaced.emit()
	_rebuild_matches(true)


## Replaces all case-insensitive occurrences across `_editor` in a single undo step.
func _replace_all() -> void:
	if _editor == null or _find_edit.text.is_empty():
		return
	var query: String = _find_edit.text
	var q_low: String = query.to_lower()
	var q_len: int = query.length()
	var rep: String = _replace_edit.text
	var changed: bool = false
	_editor.begin_complex_operation()
	for line_idx: int in range(_editor.get_line_count()):
		var raw: String = _editor.get_line(line_idx)
		var low: String = raw.to_lower()
		var pos: int = low.find(q_low, 0)
		if pos < 0:
			continue
		var built: String = ""
		var cursor: int = 0
		while pos >= 0:
			built += raw.substr(cursor, pos - cursor) + rep
			cursor = pos + q_len
			pos = low.find(q_low, cursor)
		built += raw.substr(cursor)
		_editor.set_line(line_idx, built)
		changed = true
	_editor.end_complex_operation()
	if changed:
		text_replaced.emit()
		_rebuild_matches(false)


## Updates the `N/M` match counter label and navigation button disabled states.
func _update_match_label() -> void:
	var total: int = _matches.size()
	var cur: int = _current_idx + 1 if (_current_idx >= 0 and total > 0) else 0
	_match_lbl.text = "%d/%d" % [cur, total]
	var no_matches: bool = total == 0
	_prev_btn.disabled = no_matches
	_next_btn.disabled = no_matches
	_replace_btn.disabled = no_matches
	_replace_all_btn.disabled = no_matches
