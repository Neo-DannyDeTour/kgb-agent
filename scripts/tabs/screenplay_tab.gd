## Screenplay workstation tab with SEQ navigator, Fountain editor, live preview, and exports.
class_name ScreenplayTab
extends MarginContainer

## Tab/source constants, Fountain Tab-cycle identifiers, font zoom bounds, and helper preloads.
const TAB_BEAT_STUDIO: int = 1
const SOURCE_TAB: String = "screenplay"
const FMT_ACTION: int = 0
const FMT_CHARACTER: int = 1
const FMT_DIALOGUE: int = 2
const FMT_PAREN: int = 3
const FMT_TRANSITION: int = 4
const FMT_SCENE: int = 5
const FMT_COUNT: int = 6
const FONT_SIZE_DEFAULT: int = 14
const FONT_SIZE_MIN: int = 10
const FONT_SIZE_MAX: int = 28
const FONT_SIZE_STEP: int = 2
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const ED_PATH: String = "RootVBox/MainSplit/EditorPreviewSplit/EditorPanel/EditorVBox/"
const PRV_PATH: String = "RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel/PreviewVBox/"
const METHOD_AI_DRAFT: StringName = &"draft_screenplay_beat"

## Project, navigator, dirty flags, editor font zoom, and AI draft stream guard state.
var _project: Dictionary = {}
var _scope_chapter_id: String = ""
var _filtered_beats: Array[Dictionary] = []
var _current_beat: Dictionary = {}
var _loading_ui: bool = false
var _preview_full_mode: bool = false
var _dirty_seq: bool = false
var _dirty_title: bool = false
var _dirty_script: bool = false
var _last_cycled_line: int = -1
var _last_cycled_stage: int = -1
var _editor_font_size: int = FONT_SIZE_DEFAULT
var _ai_draft_active: bool = false
var _ai_draft_key: String = ""
var _ai_draft_seq: String = ""
var _ai_draft_beat: Dictionary = {}
var _ai_draft_prefix: String = ""
var _ai_draft_buffer: String = ""

@onready var _scope_lbl: Label = $RootVBox/TopBar/TopRow/ScopeLabel
@onready var _scope_opt: OptionButton = $RootVBox/TopBar/TopRow/ScopeOption
@onready var _title_page_btn: Button = $RootVBox/TopBar/TopRow/TitlePageBtn
@onready var _renumber_btn: Button = $RootVBox/TopBar/TopRow/RenumberBtn
@onready var _preview_toggle_btn: Button = $RootVBox/TopBar/TopRow/PreviewToggleBtn
@onready var _exp_fountain_btn: Button = $RootVBox/TopBar/TopRow/ExportFountainBtn
@onready var _exp_md_btn: Button = $RootVBox/TopBar/TopRow/ExportMdBtn
@onready var _exp_html_btn: Button = $RootVBox/TopBar/TopRow/ExportHtmlBtn
@onready var _credit_lbl: Label = $RootVBox/CreditBar/CreditLbl
@onready var _credit_edit: LineEdit = $RootVBox/CreditBar/CreditEdit
@onready var _author_lbl: Label = $RootVBox/CreditBar/AuthorLbl
@onready var _author_edit: LineEdit = $RootVBox/CreditBar/AuthorEdit
@onready var _outline_hdr: Label = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/OutlineHeader
@onready var _search_edit: LineEdit = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/SearchEdit
@onready var _beat_list: ItemList = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/BeatList
@onready var _prev_btn: Button = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/NavBtnRow/PrevBeatBtn
@onready var _next_btn: Button = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/NavBtnRow/NextBeatBtn
@onready var _empty_hint: Label = get_node(ED_PATH + "EmptyHintLabel") as Label
@onready var _beat_hdr_row: HBoxContainer = get_node(ED_PATH + "BeatHeaderRow") as HBoxContainer
@onready var _seq_edit: LineEdit = get_node(ED_PATH + "BeatHeaderRow/SeqCodeEdit") as LineEdit
@onready var _title_edit: LineEdit = get_node(ED_PATH + "BeatHeaderRow/CustomTitleEdit") as LineEdit
@onready var _coord_badge: Label = get_node(ED_PATH + "BeatHeaderRow/CoordBadge") as Label
@onready var _jump_btn: Button = get_node(ED_PATH + "BeatHeaderRow/JumpTableBtn") as Button
@onready var _tags_badge: Label = get_node(ED_PATH + "TagsBadge") as Label
@onready var _fmt_toolbar: HFlowContainer = get_node(ED_PATH + "FountainToolbar") as HFlowContainer
@onready var _fmt_scene_btn: Button = get_node(ED_PATH + "FountainToolbar/FmtSceneBtn") as Button
@onready var _fmt_action_btn: Button = get_node(ED_PATH + "FountainToolbar/FmtActionBtn") as Button
@onready var _fmt_char_btn: Button = get_node(ED_PATH + "FountainToolbar/FmtCharBtn") as Button
@onready var _fmt_paren_btn: Button = get_node(ED_PATH + "FountainToolbar/FmtParenBtn") as Button
@onready var _fmt_dialogue_btn: Button = (
	get_node(ED_PATH + "FountainToolbar/FmtDialogueBtn") as Button
)
@onready var _fmt_trans_btn: Button = get_node(ED_PATH + "FountainToolbar/FmtTransBtn") as Button
@onready var _fmt_note_btn: Button = get_node(ED_PATH + "FountainToolbar/FmtNoteBtn") as Button
@onready var _ai_draft_btn: Button = get_node(ED_PATH + "FountainToolbar/AiDraftBtn") as Button
@onready var _script_edit: TextEdit = get_node(ED_PATH + "ScriptEdit") as TextEdit
@onready var _status_lbl: Label = get_node(ED_PATH + "StatusLabel") as Label
@onready var _preview_panel: PanelContainer = $RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel
@onready var _preview_title_lbl: Label = (
	get_node(PRV_PATH + "PreviewHeaderRow/PreviewTitleLabel") as Label
)
@onready var _mode_beat_btn: Button = get_node(PRV_PATH + "PreviewHeaderRow/ModeBeatBtn") as Button
@onready var _mode_full_btn: Button = get_node(PRV_PATH + "PreviewHeaderRow/ModeFullBtn") as Button
@onready var _preview_rich: RichTextLabel = get_node(PRV_PATH + "PreviewRich") as RichTextLabel
@onready var _tp_dialog: ConfirmationDialog = $TitlePageDialog
@onready var _tp_title_edit: LineEdit = $TitlePageDialog/TitleForm/TpTitleEdit
@onready var _tp_credit_edit: LineEdit = $TitlePageDialog/TitleForm/TpCreditEdit
@onready var _tp_author_edit: LineEdit = $TitlePageDialog/TitleForm/TpAuthorEdit
@onready var _tp_date_edit: LineEdit = $TitlePageDialog/TitleForm/TpDateEdit
@onready var _renumber_dialog: ConfirmationDialog = $RenumberConfirmDialog

## Disables frame loops, validates node refs, wires signals, and loads the active project.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()
	_connect_ui_signals()
	_bind_event_signals(true)
	_apply_localization()
	_reload_project(DataStore.active_project_id, true)

## Disconnects all global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	_bind_event_signals(false)

## Handles centralized InputMap actions dispatched from [MainController].
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	match action_name:
		&"save": _handle_save_shortcut()
		&"find": handled = ShortcutHelperCls.focus_search_field(_search_edit)
		&"cancel_or_clear":
			if not ShortcutHelperCls.clear_and_blur_search(_search_edit):
				if _ai_draft_active: _on_ai_draft_pressed()
				else: handled = false
		&"export": _export_script("fountain")
		&"beat_prev": _step_beat(-1)
		&"beat_next": _step_beat(1)
		&"toggle_preview":
			_preview_toggle_btn.button_pressed = not _preview_toggle_btn.button_pressed
		&"zoom_in": _set_editor_font_size(_editor_font_size + FONT_SIZE_STEP)
		&"zoom_out": _set_editor_font_size(_editor_font_size - FONT_SIZE_STEP)
		&"zoom_reset": _set_editor_font_size(FONT_SIZE_DEFAULT)
		_: handled = _handle_format_shortcut(action_name)
	return handled

## Applies direct Fountain toolbar format actions dispatched from [MainController].
func _handle_format_shortcut(action_name: StringName) -> bool:
	var handled: bool = true
	match action_name:
		&"fmt_scene": _apply_line_format(FMT_SCENE)
		&"fmt_action": _apply_line_format(FMT_ACTION)
		&"fmt_character": _apply_line_format(FMT_CHARACTER)
		&"fmt_paren": _apply_line_format(FMT_PAREN)
		&"fmt_dialogue": _apply_line_format(FMT_DIALOGUE)
		&"fmt_transition": _apply_line_format(FMT_TRANSITION)
		&"fmt_note": _insert_fountain_note()
		_: handled = false
	return handled

## Flushes all dirty screenplay fields and clarifies local editor undo vs project history undo.
func _handle_save_shortcut() -> void:
	var saved_any: bool = _flush_all_dirty()
	if _script_edit.has_focus():
		_set_status(ShortcutHelperCls.format_shortcut(Loc.t("script_saved_editor_hint")), false)
	elif not saved_any:
		_set_status(Loc.t("script_saved_clean"), false)

## Updates `_script_edit` font size within `[FONT_SIZE_MIN, FONT_SIZE_MAX]` and reports status.
func _set_editor_font_size(target_size: int) -> void:
	_editor_font_size = clampi(target_size, FONT_SIZE_MIN, FONT_SIZE_MAX)
	_script_edit.add_theme_font_size_override(&"font_size", _editor_font_size)
	_set_status(Loc.t("script_font_size_fmt") % _editor_font_size, false)

## Asserts mandatory @onready UI node references are valid.
func _verify_invariants() -> void:
	assert(_scope_opt != null and _title_page_btn != null and _renumber_btn != null)
	assert(_preview_toggle_btn != null and _exp_fountain_btn != null and _exp_md_btn != null)
	assert(_exp_html_btn != null and _search_edit != null and _beat_list != null)
	assert(_prev_btn != null and _next_btn != null and _empty_hint != null)
	assert(_seq_edit != null and _title_edit != null and _coord_badge != null)
	assert(_jump_btn != null and _tags_badge != null and _credit_edit != null)
	assert(_author_edit != null and _credit_lbl != null and _author_lbl != null)
	assert(_ai_draft_btn != null and _script_edit != null and _status_lbl != null)
	assert(_preview_panel != null and _mode_beat_btn != null and _mode_full_btn != null)
	assert(_preview_rich != null and _tp_dialog != null and _renumber_dialog != null)

## Connects local UI widget signals to private handlers.
func _connect_ui_signals() -> void:
	_scope_opt.item_selected.connect(_on_scope_selected)
	_title_page_btn.pressed.connect(_on_title_page_pressed)
	_renumber_btn.pressed.connect(_on_renumber_pressed)
	_preview_toggle_btn.toggled.connect(_on_preview_toggled)
	_exp_fountain_btn.pressed.connect(func() -> void: _export_script("fountain"))
	_exp_md_btn.pressed.connect(func() -> void: _export_script("md"))
	_exp_html_btn.pressed.connect(func() -> void: _export_script("html"))
	_search_edit.text_changed.connect(_on_search_changed)
	_beat_list.item_selected.connect(_on_beat_selected)
	_prev_btn.pressed.connect(func() -> void: _step_beat(-1))
	_next_btn.pressed.connect(func() -> void: _step_beat(1))
	_seq_edit.text_changed.connect(func(_t: String) -> void: _mark_dirty(0))
	_seq_edit.focus_exited.connect(_commit_seq_edit)
	_seq_edit.text_submitted.connect(func(_t: String) -> void: _commit_seq_edit())
	_title_edit.text_changed.connect(func(_t: String) -> void: _mark_dirty(1))
	_title_edit.focus_exited.connect(_commit_title_edit)
	_title_edit.text_submitted.connect(func(_t: String) -> void: _commit_title_edit())
	_jump_btn.pressed.connect(_on_jump_to_table_pressed)
	_credit_edit.focus_exited.connect(_commit_credit_bar)
	_credit_edit.text_submitted.connect(func(_t: String) -> void: _commit_credit_bar())
	_author_edit.focus_exited.connect(_commit_credit_bar)
	_author_edit.text_submitted.connect(func(_t: String) -> void: _commit_credit_bar())
	_script_edit.text_changed.connect(func() -> void: _mark_dirty(3))
	_script_edit.focus_exited.connect(_commit_script_edit)
	_script_edit.gui_input.connect(_on_script_gui_input)
	_fmt_scene_btn.pressed.connect(func() -> void: _apply_line_format(FMT_SCENE))
	_fmt_action_btn.pressed.connect(func() -> void: _apply_line_format(FMT_ACTION))
	_fmt_char_btn.pressed.connect(func() -> void: _apply_line_format(FMT_CHARACTER))
	_fmt_paren_btn.pressed.connect(func() -> void: _apply_line_format(FMT_PAREN))
	_fmt_dialogue_btn.pressed.connect(func() -> void: _apply_line_format(FMT_DIALOGUE))
	_fmt_trans_btn.pressed.connect(func() -> void: _apply_line_format(FMT_TRANSITION))
	_fmt_note_btn.pressed.connect(_insert_fountain_note)
	_ai_draft_btn.pressed.connect(_on_ai_draft_pressed)
	_mode_beat_btn.pressed.connect(func() -> void: _set_preview_mode(false))
	_mode_full_btn.pressed.connect(func() -> void: _set_preview_mode(true))
	_tp_dialog.confirmed.connect(_on_title_page_confirmed)
	_renumber_dialog.confirmed.connect(_on_renumber_confirmed)

## Connects or disconnects all global [Events] signals symmetrically.
func _bind_event_signals(do_connect: bool) -> void:
	for pair: Array in [
		[Events.project_opened, _on_project_opened],
		[Events.project_structure_changed, _on_project_structure_changed],
		[Events.active_chapter_changed, _on_active_chapter_changed],
		[Events.language_changed, _on_language_changed],
		[Events.token_received, _on_token_received],
		[Events.generation_finished, _on_generation_finished],
		[Events.generation_error, _on_generation_error]
	]:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if do_connect and not sig.is_connected(cb):
			sig.connect(cb)
		elif not do_connect and sig.is_connected(cb):
			sig.disconnect(cb)

## Updates all static labels and button text to match the active EN/RU language.
func _apply_localization() -> void:
	_scope_lbl.text = Loc.t("chapter_lbl")
	_title_page_btn.text = Loc.t("script_title_page_btn")
	_renumber_btn.text = Loc.t("script_renumber_btn")
	_preview_toggle_btn.text = Loc.t("script_preview_btn")
	_exp_fountain_btn.text = Loc.t("script_export_fountain")
	_exp_md_btn.text = Loc.t("script_export_md")
	_exp_html_btn.text = Loc.t("script_export_html")
	_search_edit.placeholder_text = Loc.t("script_search_ph")
	_prev_btn.text = Loc.t("script_prev_btn")
	_next_btn.text = Loc.t("script_next_btn")
	_empty_hint.text = Loc.t("script_empty_hint")
	_credit_lbl.text = Loc.t("script_credit_lbl")
	_author_lbl.text = Loc.t("script_author_lbl")
	_author_edit.placeholder_text = Loc.t("script_author_ph")
	_jump_btn.text = Loc.t("script_jump_table_btn")
	_ai_draft_btn.text = "Stop AI" if _ai_draft_active else Loc.t("script_ai_draft_btn")
	_preview_title_lbl.text = Loc.t("script_preview_btn")
	_mode_beat_btn.text = Loc.t("script_current_beat_btn")
	_mode_full_btn.text = Loc.t("script_full_script_btn")
	_outline_hdr.text = (
		"Навигатор сцен" if DataStore.language == "ru" else "Sequence Navigator"
	)
	_tp_dialog.title = Loc.t("script_title_page_btn")
	_renumber_dialog.title = Loc.t("script_renumber_btn")
	_renumber_dialog.dialog_text = Loc.t("script_confirm_renumber")
	_script_edit.placeholder_text = ShortcutHelperCls.format_shortcut(Loc.t("script_editor_ph"))
	_apply_shortcut_tooltips()
	_populate_scope_options()
	_rebuild_beat_list(false)
	_refresh_preview()


## Applies localized platform-aware shortcut tooltips to Fountain toolbar and navigation buttons.
func _apply_shortcut_tooltips() -> void:
	for pair: Array in [
		[_fmt_scene_btn, "{mod}+Alt+1"], [_fmt_action_btn, "{mod}+Alt+2"],
		[_fmt_char_btn, "{mod}+Alt+3"], [_fmt_paren_btn, "{mod}+Alt+4"],
		[_fmt_dialogue_btn, "{mod}+Alt+5"], [_fmt_trans_btn, "{mod}+Alt+6"],
		[_fmt_note_btn, "{mod}+Shift+N"], [_preview_toggle_btn, "{mod}+Shift+P"],
		[_prev_btn, "Alt+Up"], [_next_btn, "Alt+Down"]
	]:
		var btn: Button = pair[0]
		btn.tooltip_text = ShortcutHelperCls.format_shortcut(str(pair[1]))

## Loads `project_id` from [DataStore] and rebuilds scope options, navigator, and editor state.
func _reload_project(project_id: String, reset_scope: bool) -> void:
	if project_id.is_empty():
		_project = {}
		_current_beat = {}
		_filtered_beats.clear()
		_sync_credit_bar_from_project()
		_populate_scope_options()
		_rebuild_beat_list(false)
		_set_editor_enabled(false)
		_refresh_preview()
		return
	var loaded: Dictionary = DataStore.load_project(project_id)
	_project = loaded
	if reset_scope:
		_scope_chapter_id = ""
	elif not _scope_chapter_id.is_empty():
		if ProjectSchemaCls.find_chapter_index(_project, _scope_chapter_id) < 0:
			_scope_chapter_id = ""
	_sync_credit_bar_from_project()
	_populate_scope_options()
	_rebuild_beat_list(true)

## Populates the chapter scope dropdown with `All Chapters` followed by each project chapter.
func _populate_scope_options() -> void:
	_scope_opt.clear()
	_scope_opt.add_item(Loc.t("script_all_chapters"))
	_scope_opt.set_item_metadata(0, "")
	var selected_idx: int = 0
	var chapters_var: Variant = _project.get("chapters")
	if chapters_var is Array:
		var chapters: Array = chapters_var
		for ch_var: Variant in chapters:
			if not (ch_var is Dictionary):
				continue
			var ch: Dictionary = ch_var
			var ch_id: String = str(ch.get("id", ""))
			var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
			var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
			var item_idx: int = _scope_opt.item_count
			_scope_opt.add_item("Ch %d — %s" % [ch_num, ch_title])
			_scope_opt.set_item_metadata(item_idx, ch_id)
			if ch_id == _scope_chapter_id:
				selected_idx = item_idx
	_scope_opt.select(selected_idx)

## Filters beats by chapter scope and search query, updates [ItemList], and keeps selection.
func _rebuild_beat_list(preserve_selection: bool) -> void:
	var prev_key: String = _get_beat_key(_current_beat) if preserve_selection else ""
	_filtered_beats.clear()
	_beat_list.clear()
	var query: String = _search_edit.text.strip_edges().to_lower()
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		_project, _scope_chapter_id
	)
	var beat_scripts: Dictionary = _get_beat_scripts_dict()
	var restore_idx: int = -1
	for beat: Dictionary in beats:
		var b_key: String = _get_beat_key(beat)
		if not query.is_empty() and not _beat_matches_query(beat, beat_scripts, query):
			continue
		var label: String = _format_outline_item(beat)
		var idx: int = _filtered_beats.size()
		_filtered_beats.append(beat)
		_beat_list.add_item(label)
		if not prev_key.is_empty() and b_key == prev_key:
			restore_idx = idx
	if _filtered_beats.is_empty():
		_current_beat = {}
		_set_editor_enabled(false)
		_refresh_preview()
		return
	var target_idx: int = restore_idx if restore_idx >= 0 else 0
	_beat_list.select(target_idx)
	_load_beat_into_editor(_filtered_beats[target_idx])

## Returns true if `beat` or its script matches the lowercase search substring `query`.
func _beat_matches_query(beat: Dictionary, beat_scripts: Dictionary, query: String) -> bool:
	var heading: String = _format_outline_item(beat).to_lower()
	if heading.contains(query):
		return true
	if str(beat.get("notes", "")).to_lower().contains(query):
		return true
	var body: String = _get_script_text_from_dict(beat_scripts, _get_beat_key(beat))
	return body.to_lower().contains(query)

## Formats a single navigator list line including chapter prefix, `SEQ.` code, and title.
func _format_outline_item(beat: Dictionary) -> String:
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
	var heading: String = ScreenplayModelCls.format_beat_heading(
		str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, DataStore.language
	)
	return "[Ch %d] %s" % [ch_num, heading]

## Loads `beat` fields and screenplay body into center editor controls without marking dirty.
func _load_beat_into_editor(beat: Dictionary) -> void:
	_loading_ui = true
	_current_beat = beat.duplicate(true)
	_clear_dirty_flags()
	_last_cycled_line = -1
	_last_cycled_stage = -1
	_set_editor_enabled(true)
	_seq_edit.text = str(beat.get("seq_code", ""))
	_title_edit.text = str(beat.get("custom_title", ""))
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var act_n: int = int(beat.get("act", 0)) + 1
	var row_n: int = int(beat.get("row", 0)) + 1
	var col_n: int = int(beat.get("col", 0)) + 1
	_coord_badge.text = "Ch %d • A%d R%dC%d" % [ch_num, act_n, row_n, col_n]
	_tags_badge.text = _build_kgb_tags_text(beat)
	var skey: String = _get_beat_key(beat)
	var body: String = _get_script_text_from_dict(_get_beat_scripts_dict(), skey)
	if body.strip_edges().is_empty():
		body = str(beat.get("notes", ""))
	_script_edit.text = body
	_loading_ui = false
	_refresh_preview()

## Toggles editor interactivity and empty-state guidance label.
func _set_editor_enabled(has_beat: bool) -> void:
	_empty_hint.visible = not has_beat
	_beat_hdr_row.visible = has_beat
	_tags_badge.visible = has_beat
	_fmt_toolbar.visible = has_beat
	_script_edit.visible = has_beat
	_prev_btn.disabled = _filtered_beats.size() <= 1
	_next_btn.disabled = _filtered_beats.size() <= 1

## Builds localized KGB beat tag summary string for the current cell.
func _build_kgb_tags_text(beat: Dictionary) -> String:
	var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
	if bids.is_empty():
		return ""
	var tags: Array[String] = []
	for bid: int in bids:
		tags.append("#%d %s" % [bid, DataStore.get_beat_title(bid, DataStore.language)])
	return "KGB: " + "  •  ".join(tags)

## Flushes pending edits across all fields and clears dirty flags; returns true if anything saved.
func _flush_all_dirty() -> bool:
	var saved: bool = _commit_credit_bar()
	if _current_beat.is_empty():
		return saved
	saved = _commit_seq_edit() or saved
	saved = _commit_title_edit() or saved
	saved = _commit_script_edit() or saved
	return saved
func _clear_dirty_flags() -> void:
	_dirty_seq = false
	_dirty_title = false
	_dirty_script = false

## Saves a modified matrix cell field directly into `_project` and pushes a history entry.
func _commit_cell_field(field_name: String, new_value: String, history_label: String) -> bool:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _current_beat.is_empty():
		return false
	var cell: Dictionary = _get_cell_in_project(_project, _current_beat)
	if cell.is_empty():
		return false
	var old_value: String = str(cell.get(field_name, ""))
	if old_value == new_value:
		return false
	cell[field_name] = new_value
	_current_beat[field_name] = new_value
	var saved: String = DataStore.save_project(pid, _project, history_label, SOURCE_TAB)
	if not saved.is_empty():
		_set_status("Saved: %s" % history_label, false)
		_refresh_current_outline_label()
	return not saved.is_empty()

## Commits `seq_code` or `custom_title` edits when changed.
func _commit_seq_edit() -> bool:
	if not _dirty_seq or _loading_ui or _current_beat.is_empty():
		return false
	_dirty_seq = false
	var clean_seq: String = _seq_edit.text.strip_edges()
	var saved: bool = _commit_cell_field("seq_code", clean_seq, "Edit SEQ code (%s)" % clean_seq)
	_refresh_preview()
	return saved
func _commit_title_edit() -> bool:
	if not _dirty_title or _loading_ui or _current_beat.is_empty():
		return false
	_dirty_title = false
	var seq_tag: String = str(_current_beat.get("seq_code", ""))
	var saved: bool = _commit_cell_field(
		"custom_title", _title_edit.text.strip_edges(), "Edit beat title (SEQ. %s)" % seq_tag
	)
	_refresh_preview()
	return saved

## Commits unified screenplay body to both `beat_scripts[skey]` and `cell["notes"]`.
func _commit_script_edit() -> bool:
	if not _dirty_script or _loading_ui or _current_beat.is_empty():
		return false
	_dirty_script = false
	var pid: String = DataStore.active_project_id
	if pid.is_empty():
		return false
	var skey: String = _get_beat_key(_current_beat)
	var beat_scripts: Dictionary = _ensure_beat_scripts_dict()
	var old_text: String = _get_script_text_from_dict(beat_scripts, skey)
	var cell: Dictionary = _get_cell_in_project(_project, _current_beat)
	var old_notes: String = str(cell.get("notes", "")) if not cell.is_empty() else ""
	var new_text: String = _script_edit.text
	if old_text == new_text and (cell.is_empty() or old_notes == new_text):
		return false
	beat_scripts[skey] = new_text
	if not cell.is_empty():
		cell["notes"] = new_text
	_current_beat["notes"] = new_text
	var seq_tag: String = str(_current_beat.get("seq_code", ""))
	var label: String = "Edit script (SEQ. %s)" % seq_tag
	var saved: String = DataStore.save_project(pid, _project, label, SOURCE_TAB)
	if not saved.is_empty():
		_set_status("Saved: %s" % label, false)
		_refresh_current_outline_label()
	return not saved.is_empty()

## Updates the selected row's label in the navigator list after editing SEQ or title.
func _refresh_current_outline_label() -> void:
	var sel_key: String = _get_beat_key(_current_beat)
	for i: int in range(_filtered_beats.size()):
		if _get_beat_key(_filtered_beats[i]) == sel_key:
			_filtered_beats[i]["seq_code"] = _current_beat.get("seq_code", "")
			_filtered_beats[i]["custom_title"] = _current_beat.get("custom_title", "")
			_filtered_beats[i]["notes"] = _current_beat.get("notes", "")
			_beat_list.set_item_text(i, _format_outline_item(_filtered_beats[i]))
			break

## Renders live Fountain BBCode preview for either the current beat or the full scoped script.
func _refresh_preview() -> void:
	if _project.is_empty():
		_preview_rich.text = ""
		return
	var fountain_src: String = ""
	if _preview_full_mode:
		var preview_proj: Dictionary = _project
		if not _current_beat.is_empty() and (_dirty_script or _dirty_seq or _dirty_title):
			preview_proj = _build_live_preview_project_copy()
		fountain_src = ScreenplayModelCls.export_project_fountain(
			preview_proj, _scope_chapter_id, DataStore.language
		)
	else:
		fountain_src = _build_current_beat_preview_fountain()
	_preview_rich.text = ScreenplayModelCls.parse_fountain_to_bbcode(fountain_src)

## Builds Fountain text for the currently selected beat including live header and body.
func _build_current_beat_preview_fountain() -> String:
	if _current_beat.is_empty():
		return ""
	var bids: Array[int] = _to_int_array(_current_beat.get("beat_ids"))
	var heading: String = ScreenplayModelCls.format_beat_heading(
		_seq_edit.text, _title_edit.text, bids, DataStore.language
	)
	var lines: Array[String] = [heading]
	var body: String = _script_edit.text.strip_edges()
	if not body.is_empty():
		lines.append("")
		lines.append(body)
	return "\n".join(lines)

## Returns a deep copy of `_project` overlaid with unsaved edits for Full Script live preview.
func _build_live_preview_project_copy() -> Dictionary:
	var copy_proj: Dictionary = _project.duplicate(true)
	var scr_var: Variant = copy_proj.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			var bs: Dictionary = bs_var
			bs[_get_beat_key(_current_beat)] = _script_edit.text
		else:
			scr["beat_scripts"] = {_get_beat_key(_current_beat): _script_edit.text}
	var cell: Dictionary = _get_cell_in_project(copy_proj, _current_beat)
	if not cell.is_empty():
		cell["seq_code"] = _seq_edit.text.strip_edges()
		cell["custom_title"] = _title_edit.text.strip_edges()
		cell["notes"] = _script_edit.text
	return copy_proj

## Formats the current caret line in `_script_edit` to the requested Fountain element stage.
func _apply_line_format(stage: int) -> void:
	if _current_beat.is_empty():
		return
	var line_idx: int = _script_edit.get_caret_line()
	var raw: String = _script_edit.get_line(line_idx)
	var core: String = _strip_fountain_markers(raw)
	var formatted: String = ""
	match stage:
		FMT_CHARACTER:
			formatted = core.to_upper() if not core.is_empty() else "CHARACTER"
		FMT_DIALOGUE:
			formatted = core.capitalize() if (not core.is_empty() and core == core.to_upper()) \
				else core
		FMT_PAREN:
			formatted = "(%s)" % (core.to_lower() if not core.is_empty() else "beat")
		FMT_TRANSITION:
			var tr_base: String = core.to_upper() if not core.is_empty() else "CUT"
			formatted = tr_base if tr_base.ends_with("TO:") else "%s TO:" % tr_base
		FMT_SCENE:
			var sc_base: String = core.to_upper() if not core.is_empty() else "LOCATION - DAY"
			formatted = "INT. %s" % sc_base
		_:
			formatted = core
	_script_edit.set_line(line_idx, formatted)
	_script_edit.set_caret_column(formatted.length())
	_last_cycled_line = line_idx
	_last_cycled_stage = stage
	_mark_dirty(3)

## Inserts an inline Fountain `[[Note]]` marker at the current caret position.
func _insert_fountain_note() -> void:
	if _current_beat.is_empty():
		return
	var sel: String = _script_edit.get_selected_text()
	var insert_txt: String = "[[%s]]" % (sel if not sel.is_empty() else "Note")
	_script_edit.insert_text_at_caret(insert_txt)
	_mark_dirty(3)

## Strips common Fountain line prefixes/wrappers to recover raw text for format cycling.
func _strip_fountain_markers(line: String) -> String:
	var text: String = line.strip_edges()
	var up: String = text.to_upper()
	for prefix: String in ["INT./EXT. ", "INT./EXT.", "INT/EXT ", "INT. ", "EXT. ", "I/E. "]:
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

## Exports the current scoped project as `.fountain`, `.md`, or printable `.html`.
func _export_script(fmt: String) -> void:
	if _project.is_empty():
		return
	_flush_all_dirty()
	var stem: String = str(_project.get("title", "screenplay")).strip_edges()
	if not _scope_chapter_id.is_empty():
		var ch_idx: int = ProjectSchemaCls.find_chapter_index(_project, _scope_chapter_id)
		var chapters_var: Variant = _project.get("chapters")
		if ch_idx >= 0 and chapters_var is Array:
			var chapters: Array = chapters_var
			var ch_var: Variant = chapters[ch_idx]
			if ch_var is Dictionary:
				var ch_dict: Dictionary = ch_var
				stem += "_" + str(ch_dict.get("title", "chapter"))
	var content: String = ""
	var ext: String = fmt
	if fmt == "fountain":
		content = ScreenplayModelCls.export_project_fountain(
			_project, _scope_chapter_id, DataStore.language
		)
	elif fmt == "md":
		content = ScreenplayModelCls.export_project_markdown(
			_project, _scope_chapter_id, DataStore.language
		)
	else:
		ext = "html"
		content = ScreenplayModelCls.export_project_printable_html(
			_project, _scope_chapter_id, DataStore.language
		)
	var saved_path: String = DataStore.export_text_file(stem, ext, content)
	if saved_path.is_empty():
		_set_status("Export failed (.%s)" % ext, true)
	else:
		_set_status("Exported: %s" % saved_path, false)

## Steps selection backward or forward in the filtered navigator list.
func _step_beat(delta: int) -> void:
	if _filtered_beats.is_empty():
		return
	var selected: PackedInt32Array = _beat_list.get_selected_items()
	var cur_idx: int = selected[0] if selected.size() > 0 else 0
	var next_idx: int = clampi(cur_idx + delta, 0, _filtered_beats.size() - 1)
	if next_idx == cur_idx:
		return
	_flush_all_dirty()
	_beat_list.select(next_idx)
	_beat_list.ensure_current_is_visible()
	_load_beat_into_editor(_filtered_beats[next_idx])

## Switches preview mode, displays status, marks field dirty, and builds beat script key.
func _set_preview_mode(full_mode: bool) -> void:
	_preview_full_mode = full_mode
	_mode_beat_btn.set_pressed_no_signal(not full_mode)
	_mode_full_btn.set_pressed_no_signal(full_mode)
	_refresh_preview()
func _set_status(msg: String, is_err: bool) -> void:
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override(
		&"font_color", ThemeBuilder.STATUS_ERR if is_err else ThemeBuilder.TEXT_MUTED
	)
func _mark_dirty(field_idx: int) -> void:
	if _loading_ui:
		return
	match field_idx:
		0: _dirty_seq = true
		1: _dirty_title = true
		3: _dirty_script = true
	_refresh_preview()
func _get_beat_key(beat: Dictionary) -> String:
	return ProjectSchemaCls.make_script_key(
		str(beat.get("chapter_id", "")), str(beat.get("beat_uid", ""))
	)

## Returns a reference to `_project["script"]["beat_scripts"]` (creating containers if missing).
func _ensure_beat_scripts_dict() -> Dictionary:
	var scr_var: Variant = _project.get("script")
	if not (scr_var is Dictionary):
		_project["script"] = ProjectSchemaCls.make_default_script(str(_project.get("title", "")))
	var scr: Dictionary = _project["script"]
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		scr["beat_scripts"] = {}
	return scr["beat_scripts"]

## Safely returns `beat_scripts`, extracts script text, and converts Variant array to ints.
func _get_beat_scripts_dict(proj: Dictionary = {}) -> Dictionary:
	var target: Dictionary = _project if proj.is_empty() else proj
	var scr_var: Variant = target.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}
func _get_script_text_from_dict(beat_scripts: Dictionary, key: String) -> String:
	var val: Variant = beat_scripts.get(key)
	if val is Dictionary:
		var d: Dictionary = val
		return str(d.get("fountain", d.get("text", "")))
	return str(val) if val != null else ""
func _get_cell_in_project(proj: Dictionary, beat: Dictionary) -> Dictionary:
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(proj, str(beat.get("chapter_id", "")))
	var chapters_var: Variant = proj.get("chapters")
	if ch_idx < 0 or not (chapters_var is Array):
		return {}
	var chapters: Array = chapters_var
	var ch_var: Variant = chapters[ch_idx]
	if not (ch_var is Dictionary):
		return {}
	var ch: Dictionary = ch_var
	var mat_var: Variant = ch.get("matrix")
	if not (mat_var is Dictionary):
		return {}
	var mat: Dictionary = mat_var
	var cells_var: Variant = mat.get("cells")
	if not (cells_var is Dictionary):
		return {}
	var cells: Dictionary = cells_var
	var cell_var: Variant = cells.get(str(beat.get("coord", "")))
	return cell_var if cell_var is Dictionary else {}
func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			out.append(int(item))
	return out

## Handles chapter scope filter selection.
func _on_scope_selected(index: int) -> void:
	_flush_all_dirty()
	_scope_chapter_id = str(_scope_opt.get_item_metadata(index))
	_rebuild_beat_list(true)

## Returns `_project["script"]["title_page"]`, creating containers when requested.
func _get_title_page_dict(create_if_missing: bool) -> Dictionary:
	var scr_var: Variant = _project.get("script")
	if not (scr_var is Dictionary):
		if not create_if_missing:
			return {}
		_project["script"] = ProjectSchemaCls.make_default_script(str(_project.get("title", "")))
	var scr: Dictionary = _project["script"]
	var tp_var: Variant = scr.get("title_page")
	if tp_var is Dictionary:
		return tp_var
	if not create_if_missing:
		return {}
	var fresh: Dictionary = {
		"title": str(_project.get("title", "")),
		"credit": "Written by", "author": "", "draft_date": ""
	}
	scr["title_page"] = fresh
	return fresh

## Opens the title page editor dialog populated with current project metadata.
func _on_title_page_pressed() -> void:
	if _project.is_empty():
		return
	var tp: Dictionary = _get_title_page_dict(false)
	_tp_title_edit.text = str(tp.get("title", _project.get("title", "")))
	_tp_credit_edit.text = str(tp.get("credit", "Written by"))
	_tp_author_edit.text = str(tp.get("author", ""))
	_tp_date_edit.text = str(tp.get("draft_date", ""))
	_tp_dialog.popup_centered()

## Saves title page fields into `_project["script"]["title_page"]` with a history snapshot.
func _on_title_page_confirmed() -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	var tp: Dictionary = _get_title_page_dict(true)
	tp["title"] = _tp_title_edit.text.strip_edges()
	tp["credit"] = _tp_credit_edit.text.strip_edges()
	tp["author"] = _tp_author_edit.text.strip_edges()
	tp["draft_date"] = _tp_date_edit.text.strip_edges()
	var saved: String = DataStore.save_project(pid, _project, "Edit title page", SOURCE_TAB)
	if not saved.is_empty():
		_sync_credit_bar_from_project()
		_set_status("Saved: Edit title page", false)
		_refresh_preview()

## Populates inline Credit and Author LineEdits from `_project["script"]["title_page"]`.
func _sync_credit_bar_from_project() -> void:
	var prev_load: bool = _loading_ui
	_loading_ui = true
	var tp: Dictionary = _get_title_page_dict(false)
	_credit_edit.text = str(tp.get("credit", "Written by"))
	_author_edit.text = str(tp.get("author", ""))
	_loading_ui = prev_load

## Commits inline CreditBar edits to `_project["script"]["title_page"]` when modified.
func _commit_credit_bar() -> bool:
	var pid: String = DataStore.active_project_id
	if _loading_ui or pid.is_empty() or _project.is_empty():
		return false
	var tp: Dictionary = _get_title_page_dict(true)
	var new_credit: String = _credit_edit.text.strip_edges()
	var new_author: String = _author_edit.text.strip_edges()
	if str(tp.get("credit", "")) == new_credit and str(tp.get("author", "")) == new_author:
		return false
	tp["credit"] = new_credit
	tp["author"] = new_author
	var saved: String = DataStore.save_project(pid, _project, "Edit author credit", SOURCE_TAB)
	if not saved.is_empty():
		_set_status("Saved: Edit author credit", false)
		_refresh_preview()
	return not saved.is_empty()

## Opens the SEQ renumber confirmation dialog.
func _on_renumber_pressed() -> void:
	if _project.is_empty():
		return
	_renumber_dialog.popup_centered()

## Renumbers SEQ codes cleanly for the scoped (or current beat's) chapter.
func _on_renumber_confirmed() -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	_flush_all_dirty()
	var target_ch_id: String = _scope_chapter_id
	if target_ch_id.is_empty() and not _current_beat.is_empty():
		target_ch_id = str(_current_beat.get("chapter_id", ""))
	if target_ch_id.is_empty():
		target_ch_id = str(_project.get("active_chapter_id", ""))
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(_project, target_ch_id)
	var chapters_var: Variant = _project.get("chapters")
	if ch_idx < 0 or not (chapters_var is Array):
		return
	var chapters: Array = chapters_var
	var ch_var: Variant = chapters[ch_idx]
	if not (ch_var is Dictionary):
		return
	ScreenplayModelCls.renumber_chapter_seqs(ch_var)
	DataStore.save_project(pid, _project, "Renumber chapter SEQ", SOURCE_TAB)
	_rebuild_beat_list(true)
	_set_status("Renumbered chapter SEQ codes", false)

## Shows/hides preview pane, filters navigator, or selects a beat.
func _on_preview_toggled(toggled_on: bool) -> void:
	_preview_panel.visible = toggled_on
func _on_search_changed(_new_text: String) -> void:
	_flush_all_dirty()
	_rebuild_beat_list(true)
func _on_beat_selected(index: int) -> void:
	if index < 0 or index >= _filtered_beats.size():
		return
	_flush_all_dirty()
	_load_beat_into_editor(_filtered_beats[index])

## Handles Tab / Shift+Tab forward and backward Fountain line-format cycling.
func _on_script_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	var plain_tab: bool = (
		key_ev.keycode == KEY_TAB and not key_ev.ctrl_pressed
		and not key_ev.alt_pressed and not key_ev.meta_pressed
	)
	if not plain_tab:
		return
	var line_idx: int = _script_edit.get_caret_line()
	var next_stage: int = FMT_CHARACTER
	if key_ev.shift_pressed:
		next_stage = (
			(_last_cycled_stage - 1 + FMT_COUNT) % FMT_COUNT
			if line_idx == _last_cycled_line else FMT_SCENE
		)
	else:
		next_stage = (
			(_last_cycled_stage + 1) % FMT_COUNT
			if line_idx == _last_cycled_line else FMT_CHARACTER
		)
	_apply_line_format(next_stage)
	_script_edit.accept_event()

## Switches to Beat Studio tab and activates the current beat's chapter.
func _on_jump_to_table_pressed() -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _current_beat.is_empty():
		return
	_flush_all_dirty()
	var ch_id: String = str(_current_beat.get("chapter_id", ""))
	if not ch_id.is_empty() and str(_project.get("active_chapter_id", "")) != ch_id:
		_project["active_chapter_id"] = ch_id
		DataStore.save_project(pid, _project, "", SOURCE_TAB)
	Events.active_chapter_changed.emit(pid, ch_id)
	Events.switch_main_tab.emit(TAB_BEAT_STUDIO)

## Starts or stops streaming an AI-drafted Fountain scene for the currently selected beat.
func _on_ai_draft_pressed() -> void:
	if _ai_draft_active:
		AIBackend.stop_generation()
		_ai_draft_active = false
		_ai_draft_btn.text = Loc.t("script_ai_draft_btn")
		_set_status("AI draft cancelled", false)
		return
	if _current_beat.is_empty() or _project.is_empty():
		return
	if not AIBackend.has_method(METHOD_AI_DRAFT):
		_set_status("AI draft backend method not available yet", true)
		return
	_flush_all_dirty()
	_ai_draft_active = true
	_ai_draft_key = _get_beat_key(_current_beat)
	_ai_draft_seq = str(_current_beat.get("seq_code", ""))
	_ai_draft_beat = _current_beat.duplicate(true)
	_ai_draft_prefix = _script_edit.text.strip_edges()
	_ai_draft_buffer = ""
	_ai_draft_btn.text = "Stop AI"
	_set_status("Drafting SEQ. %s..." % _ai_draft_seq, false)
	var bible_var: Variant = _project.get("bible")
	var bible: Dictionary = bible_var if bible_var is Dictionary else {}
	var ch_title: String = str(_current_beat.get("chapter_title", "Chapter"))
	AIBackend.call(
		METHOD_AI_DRAFT, _current_beat, ch_title, bible, _ai_draft_prefix, DataStore.language
	)

## Reloads project/chapter or toggles language on global events.
func _on_project_opened(project_id: String) -> void:
	_reload_project(project_id, true)
func _on_project_structure_changed(project_id: String, source_tab: String) -> void:
	if project_id != DataStore.active_project_id or source_tab == SOURCE_TAB:
		return
	_reload_project(project_id, false)
func _on_active_chapter_changed(project_id: String, chapter_id: String) -> void:
	if project_id != DataStore.active_project_id:
		return
	if not _scope_chapter_id.is_empty() and _scope_chapter_id != chapter_id:
		_scope_chapter_id = chapter_id
		_populate_scope_options()
		_rebuild_beat_list(false)
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()

## Appends streamed AI tokens strictly when an AI draft started from this tab is active.
func _on_token_received(token: String) -> void:
	if not _ai_draft_active:
		return
	_ai_draft_buffer += token
	if _get_beat_key(_current_beat) == _ai_draft_key:
		var combined: String = (
			_ai_draft_prefix + "\n\n" + _ai_draft_buffer
			if not _ai_draft_prefix.is_empty() else _ai_draft_buffer
		)
		_loading_ui = true
		_script_edit.text = combined
		_loading_ui = false
		_dirty_script = true
		_refresh_preview()

## Commits the completed AI-drafted screenplay beat when streaming finishes cleanly.
func _on_generation_finished(_full_response: String) -> void:
	if not _ai_draft_active:
		return
	_ai_draft_active = false
	_ai_draft_btn.text = Loc.t("script_ai_draft_btn")
	var combined: String = (
		_ai_draft_prefix + "\n\n" + _ai_draft_buffer.strip_edges()
		if not _ai_draft_prefix.is_empty() else _ai_draft_buffer.strip_edges()
	)
	var beat_scripts: Dictionary = _ensure_beat_scripts_dict()
	beat_scripts[_ai_draft_key] = combined
	var draft_cell: Dictionary = _get_cell_in_project(_project, _ai_draft_beat)
	if not draft_cell.is_empty():
		draft_cell["notes"] = combined
	if _get_beat_key(_current_beat) == _ai_draft_key:
		_current_beat["notes"] = combined
	_dirty_script = false
	var pid: String = DataStore.active_project_id
	if not pid.is_empty():
		var label: String = "AI draft (SEQ. %s)" % _ai_draft_seq
		DataStore.save_project(pid, _project, label, SOURCE_TAB)
		_set_status("Saved: %s" % label, false)
	_refresh_preview()

## Handles AI generation errors while drafting a scene from this tab.
func _on_generation_error(error_message: String) -> void:
	if not _ai_draft_active:
		return
	_ai_draft_active = false
	_ai_draft_btn.text = Loc.t("script_ai_draft_btn")
	_set_status("AI draft error: %s" % error_message, true)
