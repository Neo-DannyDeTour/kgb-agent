## History tab with non-destructive snapshot diff inspector, selective restore, and rollback guard.
class_name HistoryTab
extends MarginContainer

## Preloaded deterministic screenplay diff helper.
const ScriptDiffCls = preload("res://scripts/data/script_diff.gd")

## Preloaded screenplay model helper for beat heading formatting.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Translucent hover overlay tint for clickable timeline rows.
const ROW_HOVER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.05)

## Translucent pressed overlay tint for clickable timeline rows.
const ROW_PRESSED_COLOR: Color = Color(0.301961, 0.545098, 1.0, 0.16)

## Border highlight color for the currently selected preview snapshot row.
const SELECTED_BORDER_COLOR: Color = Color(0.22, 0.78, 0.96, 1.0)

## Opacity applied to redo branch rows located ahead of the active snapshot.
const REDO_ROW_ALPHA: float = 0.78

## Transparent color helper for base button overlays.
const COLOR_CLEAR: Color = Color(0.0, 0.0, 0.0, 0.0)

## Preloaded [UIFeedback] helper for viewport-clamped popup dialogs.
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

## Patterns matching EN/RU restore and screenplay import snapshot labels for dynamic localization.
const _HISTORY_LABEL_PATTERNS: Array[Dictionary] = [
	{
		"key": "history_restore_full_label_fmt",
		"arg_types": ["int"],
		"patterns": [
			"^Restore full project \\(snapshot #(\\d+)\\)$",
			"^Восстановление всего проекта \\(снимок #(\\d+)\\)$"
		]
	},
	{
		"key": "history_restore_beat_label_fmt",
		"arg_types": ["str", "int"],
		"patterns": [
			"^Restore beat (.+) \\(snapshot #(\\d+)\\)$",
			"^Восстановление бита (.+) \\(снимок #(\\d+)\\)$"
		]
	},
	{
		"key": "history_restore_chapter_label_fmt",
		"arg_types": ["str", "int"],
		"patterns": [
			"^Restore chapter (.+) \\(snapshot #(\\d+)\\)$",
			"^Восстановление главы (.+) \\(снимок #(\\d+)\\)$"
		]
	},
	{
		"key": "history_restore_bible_label_fmt",
		"arg_types": ["int"],
		"patterns": [
			"^Restore Game Bible \\(snapshot #(\\d+)\\)$",
			"^Восстановление Библии игры \\(снимок #(\\d+)\\)$"
		]
	},
	{
		"key": "history_restore_gdd_label_fmt",
		"arg_types": ["int"],
		"patterns": [
			"^Restore One-Page GDD \\(snapshot #(\\d+)\\)$",
			"^Восстановление 1-стр\\. GDD \\(снимок #(\\d+)\\)$"
		]
	},
	{
		"key": "history_restore_script_label_fmt",
		"arg_types": ["int"],
		"patterns": [
			"^Restore screenplay \\(snapshot #(\\d+)\\)$",
			"^Восстановление сценария \\(снимок #(\\d+)\\)$"
		]
	},
	{
		"key": "history_import_screenplay_label_fmt",
		"arg_types": ["int"],
		"patterns": [
			"^Import screenplay \\((\\d+) beats?\\)$",
			"^Импорт сценария \\(битов: (\\d+)\\)$"
		]
	}
]

## Cache of compiled [RegEx] instances keyed by pattern string.
static var _compiled_label_regexes: Dictionary = {}

## Currently selected snapshot index for diff preview (`-1` when none selected).
var _selected_index: int = -1

## Compare target index (`-1` compares against the live active project on disk).
var _compare_index: int = -1

## Cached diff result dictionary for `_selected_index` vs `_compare_index`.
var _current_diff: Dictionary = {}

## Cached list of changed sections (Bible, chapter treatment/structure, beats) in the list.
var _changed_sections: Array[Dictionary] = []

## Currently selected section entry (`{}` when viewing all changes).
var _selected_section: Dictionary = {}

## Currently selected beat diff entry (`{}` when viewing all changes or a non-beat section).
var _selected_beat_diff: Dictionary = {}

## Whether timeline rows and diff inspector need refreshing when visible.
var _timeline_dirty: bool = false

## Whether localized toolbar/inspector strings need re-applying when visible.
var _localization_dirty: bool = false

## Whether a coalesced deferred refresh is already scheduled for the current frame.
var _refresh_queued: bool = false

## Total count of `_refresh_timeline()` executions (used by performance regression tests).
var _refresh_count: int = 0

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Shortcut helper preload for dynamic platform modifier labels.
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Tab title label in the top toolbar.
@onready var _title_label: Label = $RootVBox/ToolbarPanel/ToolbarVBox/ToolbarRow/TitleLabel

## Undo action button in the top toolbar.
@onready var _undo_btn: Button = $RootVBox/ToolbarPanel/ToolbarVBox/ToolbarRow/UndoBtn

## Redo action button in the top toolbar.
@onready var _redo_btn: Button = $RootVBox/ToolbarPanel/ToolbarVBox/ToolbarRow/RedoBtn

## Button opening confirmation to prune older history snapshots.
@onready var _clear_btn: Button = $RootVBox/ToolbarPanel/ToolbarVBox/ToolbarRow/ClearBtn

## Keyboard shortcut guidance label beneath the toolbar buttons.
@onready var _shortcut_hint_label: Label = $RootVBox/ToolbarPanel/ToolbarVBox/ShortcutHintLabel

## Hint label shown when no project is open or no history entries exist.
@onready var _empty_hint_label: Label = (
	$RootVBox/MainSplit/TimelinePanel/TimelineVBox/EmptyHintLabel
)

## Vertical container holding timeline row cards.
@onready var _timeline_list: VBoxContainer = (
	$RootVBox/MainSplit/TimelinePanel/TimelineVBox/TimelineScroll/TimelineList
)

## Diff inspector title label.
@onready var _inspector_title_label: Label = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/InspectorHeaderRow/InspectorTitleLabel
)

## Compare target prefix label.
@onready var _compare_label: Label = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/InspectorHeaderRow/CompareLabel
)

## Dropdown selecting comparison target (Active Project or another snapshot).
@onready var _compare_opt: OptionButton = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/InspectorHeaderRow/CompareTargetOption
)

## Diff summary label displaying changed beat and line counts.
@onready var _diff_summary_label: Label = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/DiffSummaryLabel
)

## List of changed beats in the selected diff.
@onready var _changed_beats_list: ItemList = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/InspectorSplit/ChangedBeatsList
)

## RichTextLabel rendering color-coded BBCode diffs.
@onready var _diff_rich_text: RichTextLabel = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/InspectorSplit/DiffRichText
)

## Button restoring only the selected beat from `_selected_index`.
@onready var _restore_beat_btn: Button = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/RestoreRow/RestoreBeatBtn
)

## Button restoring only the selected chapter from `_selected_index`.
@onready var _restore_chapter_btn: Button = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/RestoreRow/RestoreChapterBtn
)

## Button restoring only the Game Bible from `_selected_index`.
@onready var _restore_bible_btn: Button = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/RestoreRow/RestoreBibleBtn
)

## Button restoring only the One-Page GDD from `_selected_index`.
@onready var _restore_gdd_btn: Button = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/RestoreRow/RestoreGddBtn
)

## Button restoring only the screenplay section from `_selected_index`.
@onready var _restore_script_btn: Button = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/RestoreRow/RestoreScriptBtn
)

## Button opening confirmation for full-project rollback.
@onready var _restore_full_btn: Button = (
	$RootVBox/MainSplit/InspectorPanel/InspectorVBox/RestoreRow/RestoreFullBtn
)

## Confirmation dialog guarding destructive history clearing.
@onready var _clear_dialog: ConfirmationDialog = $ClearConfirmDialog

## Confirmation dialog guarding full-project rollback.
@onready var _full_restore_dialog: ConfirmationDialog = $FullRestoreConfirmDialog


## Disables per-frame processing, wires UI and global [Events] signals, and populates timeline.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_undo_btn.pressed.connect(_on_undo_pressed)
	_redo_btn.pressed.connect(_on_redo_pressed)
	_clear_btn.pressed.connect(_on_clear_pressed)
	_clear_dialog.confirmed.connect(_on_clear_confirmed)
	_full_restore_dialog.confirmed.connect(_on_full_restore_confirmed)
	_compare_opt.item_selected.connect(_on_compare_target_selected)
	_changed_beats_list.item_selected.connect(_on_changed_beat_selected)
	_restore_beat_btn.pressed.connect(_on_restore_beat_pressed)
	_restore_chapter_btn.pressed.connect(_on_restore_chapter_pressed)
	_restore_bible_btn.pressed.connect(_on_restore_bible_pressed)
	_restore_gdd_btn.pressed.connect(_on_restore_gdd_pressed)
	_restore_script_btn.pressed.connect(_on_restore_script_pressed)
	_restore_full_btn.pressed.connect(_on_restore_full_pressed)

	Events.history_changed.connect(_on_history_changed)
	Events.project_opened.connect(_on_history_changed)
	Events.project_deleted.connect(_on_history_changed)
	Events.language_changed.connect(_on_language_changed)
	visibility_changed.connect(_on_visibility_changed)

	_apply_localization()
	if is_visible_in_tree():
		_refresh_timeline()
	else:
		_timeline_dirty = true


## Disconnects global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	if Events.history_changed.is_connected(_on_history_changed):
		Events.history_changed.disconnect(_on_history_changed)
	if Events.project_opened.is_connected(_on_history_changed):
		Events.project_opened.disconnect(_on_history_changed)
	if Events.project_deleted.is_connected(_on_history_changed):
		Events.project_deleted.disconnect(_on_history_changed)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Selects `entry_index` for non-destructive diff preview without modifying project data.
func select_snapshot_for_preview(entry_index: int) -> void:
	var entries: Array[Dictionary] = (
		DataStore.history.get_entries_meta()
		if not DataStore.active_project_id.is_empty() else []
	)
	if entry_index < 0 or entry_index >= entries.size():
		_selected_index = -1
		_refresh_inspector()
		return
	_selected_index = entry_index
	if _compare_index == _selected_index:
		_compare_index = -1
	_rebuild_timeline_rows(entries, DataStore.history.get_current_index())
	_populate_compare_options(entries)
	_refresh_inspector()


## Asserts mandatory scene node references exist.
func _verify_invariants() -> void:
	assert(_title_label != null and _undo_btn != null and _redo_btn != null)
	assert(_clear_btn != null and _shortcut_hint_label != null and _empty_hint_label != null)
	assert(_timeline_list != null and _inspector_title_label != null and _compare_label != null)
	assert(_compare_opt != null and _diff_summary_label != null and _changed_beats_list != null)
	assert(_diff_rich_text != null and _restore_beat_btn != null and _restore_chapter_btn != null)
	assert(_restore_bible_btn != null and _restore_gdd_btn != null)
	assert(_restore_script_btn != null and _restore_full_btn != null)
	assert(_clear_dialog != null and _full_restore_dialog != null)


## Applies localized EN/RU labels across toolbar, inspector, and confirmation dialogs.
func _apply_localization() -> void:
	_title_label.text = Loc.t("history_hdr")
	_undo_btn.text = "%s (%s)" % [Loc.t("undo_btn"), ShortcutHelperCls.mod_combo("Z")]
	_redo_btn.text = "%s (%s / %s)" % [
		Loc.t("redo_btn"), ShortcutHelperCls.mod_combo("Y"), ShortcutHelperCls.mod_combo("Shift+Z")
	]
	_clear_btn.text = Loc.t("history_clear_btn")
	_shortcut_hint_label.text = ShortcutHelperCls.format_shortcut(Loc.t("history_shortcut_hint"))
	_empty_hint_label.text = Loc.t("history_empty_hint")
	_inspector_title_label.text = Loc.t("history_inspector_hdr")
	_compare_label.text = Loc.t("history_compare_lbl")
	_restore_beat_btn.text = Loc.t("history_restore_beat_btn")
	_restore_chapter_btn.text = Loc.t("history_restore_chapter_btn")
	_restore_bible_btn.text = Loc.t("history_restore_bible_btn")
	_restore_gdd_btn.text = Loc.t("history_restore_gdd_btn")
	_restore_script_btn.text = Loc.t("history_restore_script_btn")
	_restore_full_btn.text = Loc.t("history_restore_full_btn")
	_clear_dialog.title = Loc.t("history_clear_btn")
	_clear_dialog.dialog_text = Loc.t("history_confirm_clear")
	_full_restore_dialog.title = Loc.t("history_confirm_full_title")


## Rebuilds the timeline list newest-first, updates toolbar states, and refreshes inspector.
func _refresh_timeline() -> void:
	_refresh_count += 1
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_timeline_list)

	var has_project: bool = not DataStore.active_project_id.is_empty()
	var entries: Array[Dictionary] = []
	if has_project:
		entries = DataStore.history.get_entries_meta()
	var current_index: int = DataStore.history.get_current_index() if has_project else -1

	_undo_btn.disabled = not (has_project and DataStore.history.can_undo())
	_redo_btn.disabled = not (has_project and DataStore.history.can_redo())
	_clear_btn.disabled = not (has_project and entries.size() > 1)
	_empty_hint_label.visible = (not has_project or entries.is_empty())

	if not has_project or entries.is_empty():
		_selected_index = -1
		_compare_index = -1
		_rebuild_timeline_rows([], -1, focus_state)
		_populate_compare_options([])
		_refresh_inspector()
		return

	if _selected_index < 0 or _selected_index >= entries.size():
		_selected_index = maxi(0, current_index - 1) if current_index > 0 else current_index
	if _compare_index >= entries.size() or _compare_index == _selected_index:
		_compare_index = -1

	_rebuild_timeline_rows(entries, current_index, focus_state)
	_populate_compare_options(entries)
	_refresh_inspector()


## Rebuilds the visual row cards inside `_timeline_list`.
func _rebuild_timeline_rows(
	entries: Array[Dictionary],
	current_index: int,
	focus_state: Dictionary = {}
) -> void:
	var effective_focus: Dictionary = (
		focus_state if not focus_state.is_empty()
		else FocusLifecycleCls.capture_list_focus(_timeline_list)
	)
	for child: Node in _timeline_list.get_children():
		child.queue_free()
	if entries.is_empty():
		FocusLifecycleCls.restore_list_focus(
			_timeline_list, effective_focus, _get_toolbar_fallback()
		)
		return

	var btn_normal: StyleBoxFlat = ThemeBuilder.make_flat_box(COLOR_CLEAR, COLOR_CLEAR, 5, 0, 0)
	var btn_hover: StyleBoxFlat = ThemeBuilder.make_flat_box(ROW_HOVER_COLOR, COLOR_CLEAR, 5, 0, 0)
	var btn_press: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ROW_PRESSED_COLOR, ThemeBuilder.ACCENT, 5, 0, 0
	)
	var btn_focus: StyleBoxFlat = ThemeBuilder.make_focus_box(5, 1.0)

	for i: int in range(entries.size() - 1, -1, -1):
		var row: PanelContainer = _build_entry_row(
			entries[i], current_index, btn_normal, btn_hover, btn_press, btn_focus
		)
		_timeline_list.add_child(row)

	FocusLifecycleCls.restore_list_focus(
		_timeline_list, effective_focus, _get_toolbar_fallback()
	)


## Builds one clickable timeline snapshot card with active and selected highlights.
func _build_entry_row(
	meta: Dictionary,
	current_index: int,
	btn_normal: StyleBoxFlat,
	btn_hover: StyleBoxFlat,
	btn_press: StyleBoxFlat,
	btn_focus: StyleBoxFlat
) -> PanelContainer:
	var entry_index: int = int(meta.get("index", 0))
	var display_label: String = _format_entry_label(meta)
	var time_str: String = str(meta.get("time_str", ""))
	var is_current: bool = (entry_index == current_index)
	var is_selected: bool = (entry_index == _selected_index)
	var is_redo: bool = (current_index >= 0 and entry_index > current_index)

	var bg_col: Color = ThemeBuilder.BG_PANEL
	var border_col: Color = ThemeBuilder.BORDER
	if is_selected:
		bg_col = ThemeBuilder.BG_ELEVATED
		border_col = SELECTED_BORDER_COLOR
	elif is_current:
		bg_col = ThemeBuilder.BG_ELEVATED
		border_col = ThemeBuilder.ACCENT
	elif is_redo:
		bg_col = ThemeBuilder.BG_BASE

	var panel_box: StyleBoxFlat = ThemeBuilder.make_flat_box(bg_col, border_col, 5, 0, 0)
	if is_selected or is_current:
		panel_box.border_width_left = 3

	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.add_theme_stylebox_override(&"panel", panel_box)

	var hit_btn: Button = Button.new()
	hit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hit_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hit_btn.tooltip_text = display_label
	hit_btn.add_theme_stylebox_override(&"normal", btn_normal)
	hit_btn.add_theme_stylebox_override(&"hover", btn_hover)
	hit_btn.add_theme_stylebox_override(&"pressed", btn_press)
	hit_btn.add_theme_stylebox_override(&"focus", btn_focus)
	hit_btn.pressed.connect(_on_entry_clicked.bind(entry_index))
	FocusLifecycleCls.tag_list_control(hit_btn, str(entry_index), "jump")
	row_panel.add_child(hit_btn)

	var margin: MarginContainer = MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override(&"margin_left", 12)
	margin.add_theme_constant_override(&"margin_right", 12)
	margin.add_theme_constant_override(&"margin_top", 8)
	margin.add_theme_constant_override(&"margin_bottom", 8)
	if is_redo:
		margin.modulate = Color(1.0, 1.0, 1.0, REDO_ROW_ALPHA)
	row_panel.add_child(margin)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override(&"separation", 10)
	margin.add_child(hbox)

	var idx_lbl: Label = Label.new()
	idx_lbl.text = "#%d" % (entry_index + 1)
	idx_lbl.custom_minimum_size = Vector2(46, 0)
	idx_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	idx_lbl.add_theme_color_override(
		&"font_color",
		SELECTED_BORDER_COLOR if is_selected
		else (ThemeBuilder.ACCENT if is_current else ThemeBuilder.TEXT_MUTED)
	)
	hbox.add_child(idx_lbl)

	var action_lbl: Label = Label.new()
	action_lbl.text = display_label
	action_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_lbl.clip_text = true
	action_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_lbl.add_theme_color_override(
		&"font_color", ThemeBuilder.TEXT_MUTED if is_redo else ThemeBuilder.TEXT_PRIMARY
	)
	hbox.add_child(action_lbl)

	if is_current:
		hbox.add_child(_build_current_badge())

	var time_lbl: Label = Label.new()
	time_lbl.text = time_str
	time_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_lbl.add_theme_font_size_override(&"font_size", 12)
	time_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	hbox.add_child(time_lbl)

	return row_panel


## Builds the highlighted `[CURRENT]` pill badge shown on the active snapshot row.
func _build_current_badge() -> PanelContainer:
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.ACCENT, ThemeBuilder.ACCENT, 3, 7, 2)
	)
	var badge_lbl: Label = Label.new()
	badge_lbl.text = Loc.t("history_current_tag")
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_lbl.add_theme_font_size_override(&"font_size", 12)
	badge_lbl.add_theme_color_override(&"font_color", ThemeBuilder.BG_BASE)
	badge.add_child(badge_lbl)
	return badge


## Populates the compare target dropdown with Active Project and other snapshots.
func _populate_compare_options(entries: Array[Dictionary]) -> void:
	_compare_opt.clear()
	_compare_opt.add_item(Loc.t("history_active_project"))
	_compare_opt.set_item_metadata(0, -1)
	var select_item: int = 0
	for i: int in range(entries.size() - 1, -1, -1):
		if i == _selected_index:
			continue
		var meta: Dictionary = entries[i]
		var item_idx: int = _compare_opt.item_count
		_compare_opt.add_item("#%d — %s" % [i + 1, _format_entry_label(meta)])
		_compare_opt.set_item_metadata(item_idx, i)
		if i == _compare_index:
			select_item = item_idx
	_compare_opt.select(select_item)
	_compare_opt.disabled = entries.is_empty()


## Computes and renders the diff between `_selected_index` and `_compare_index` (or active project).
func _refresh_inspector() -> void:
	_changed_sections.clear()
	_changed_beats_list.clear()
	_selected_section = {}
	_selected_beat_diff = {}
	_current_diff = {}

	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _selected_index < 0:
		_diff_summary_label.text = Loc.t("history_select_hint")
		_diff_rich_text.text = ""
		_update_restore_buttons()
		return

	if _compare_index < 0:
		Events.flush_pending_edits_requested.emit()
	var base_snap: Dictionary = DataStore.history.get_snapshot_at(_selected_index)
	var target_snap: Dictionary = (
		DataStore.load_project(pid)
		if _compare_index < 0
		else DataStore.history.get_snapshot_at(_compare_index)
	)
	if base_snap.is_empty() or target_snap.is_empty():
		_diff_summary_label.text = Loc.t("history_select_hint")
		_diff_rich_text.text = ""
		_update_restore_buttons()
		return

	_current_diff = ScriptDiffCls.diff_projects(base_snap, target_snap)
	_populate_changed_sections()

	var total_changes: int = int(_current_diff.get("total_change_count", _changed_sections.size()))
	var add_lines: int = int(_current_diff.get("added_lines", 0))
	var del_lines: int = int(_current_diff.get("removed_lines", 0))
	_diff_summary_label.text = (
		Loc.t("history_no_changes")
		if total_changes == 0
		else Loc.t("history_diff_summary_fmt") % [total_changes, add_lines, del_lines]
	)

	_changed_beats_list.add_item(Loc.t("history_all_changed_beats"))
	for sec: Dictionary in _changed_sections:
		_changed_beats_list.add_item(_format_section_list_label(sec))
	_changed_beats_list.select(0)
	_render_selected_diff(0)
	_update_restore_buttons()


## Builds the unified `_changed_sections` array from `_current_diff`.
func _populate_changed_sections() -> void:
	var prem_var: Variant = _current_diff.get("premise_diff")
	if prem_var is Dictionary and not (prem_var as Dictionary).is_empty():
		_changed_sections.append({"kind": "premise", "chapter_id": "", "data": prem_var})
	var bible_var: Variant = _current_diff.get("bible_diff")
	if bible_var is Dictionary and not (bible_var as Dictionary).is_empty():
		_changed_sections.append({"kind": "bible", "chapter_id": "", "data": bible_var})
	var gdd_var: Variant = _current_diff.get("gdd_diff")
	if gdd_var is Dictionary and not (gdd_var as Dictionary).is_empty():
		_changed_sections.append({"kind": "gdd", "chapter_id": "", "data": gdd_var})
	var tp_var: Variant = _current_diff.get("title_page_diff")
	if tp_var is Dictionary and not (tp_var as Dictionary).is_empty():
		_changed_sections.append({"kind": "title_page", "chapter_id": "", "data": tp_var})
	var chs_var: Variant = _current_diff.get("changed_chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				var ch_d: Dictionary = ch_var
				_changed_sections.append({
					"kind": "chapter",
					"chapter_id": str(ch_d.get("chapter_id", "")),
					"data": ch_d
				})
	var beats_var: Variant = _current_diff.get("changed_beats")
	if beats_var is Array:
		for b_var: Variant in (beats_var as Array):
			if b_var is Dictionary:
				var b_d: Dictionary = b_var
				_changed_sections.append({
					"kind": "beat",
					"chapter_id": str(b_d.get("chapter_id", "")),
					"data": b_d
				})


## Renders either the full project diff (index 0) or a single changed section (index >= 1).
func _render_selected_diff(list_idx: int) -> void:
	if list_idx <= 0 or list_idx - 1 >= _changed_sections.size():
		_selected_section = {}
		_selected_beat_diff = {}
		_diff_rich_text.text = ScriptDiffCls.format_project_diff_bbcode(
			_current_diff, DataStore.language
		)
	else:
		_selected_section = _changed_sections[list_idx - 1]
		var kind: String = str(_selected_section.get("kind", "beat"))
		var data_var: Variant = _selected_section.get("data")
		var data: Dictionary = data_var if data_var is Dictionary else {}
		if kind == "premise":
			_selected_beat_diff = {}
			_diff_rich_text.text = ScriptDiffCls.format_premise_diff_bbcode(
				data, DataStore.language
			)
		elif kind == "bible":
			_selected_beat_diff = {}
			_diff_rich_text.text = ScriptDiffCls.format_bible_diff_bbcode(data, DataStore.language)
		elif kind == "gdd":
			_selected_beat_diff = {}
			_diff_rich_text.text = ScriptDiffCls.format_gdd_diff_bbcode(data, DataStore.language)
		elif kind == "title_page":
			_selected_beat_diff = {}
			_diff_rich_text.text = ScriptDiffCls.format_title_page_diff_bbcode(
				data, DataStore.language
			)
		elif kind == "chapter":
			_selected_beat_diff = {}
			_diff_rich_text.text = ScriptDiffCls.format_chapter_diff_bbcode(
				data, DataStore.language
			)
		else:
			_selected_beat_diff = data
			_diff_rich_text.text = ScriptDiffCls.format_beat_diff_bbcode(data, DataStore.language)
	_update_restore_buttons()


## Updates enabled states of the selective and full restore buttons.
func _update_restore_buttons() -> void:
	var has_snap: bool = (not DataStore.active_project_id.is_empty() and _selected_index >= 0)
	var has_beat: bool = (
		has_snap and not _selected_beat_diff.is_empty()
		and not str(_selected_beat_diff.get("beat_uid", "")).is_empty()
	)
	var target_ch: String = _resolve_restore_chapter_id()
	_restore_beat_btn.disabled = not has_beat
	_restore_chapter_btn.disabled = not (has_snap and not target_ch.is_empty())
	_restore_bible_btn.disabled = not has_snap
	_restore_gdd_btn.disabled = not has_snap
	_restore_script_btn.disabled = not has_snap
	_restore_full_btn.disabled = not has_snap


## Resolves the chapter ID to restore from the selected section or first affected chapter.
func _resolve_restore_chapter_id() -> String:
	if not _selected_section.is_empty():
		var kind: String = str(_selected_section.get("kind", ""))
		if kind == "premise" or kind == "bible" or kind == "gdd" or kind == "title_page":
			return ""
		return str(_selected_section.get("chapter_id", ""))
	var chs_var: Variant = _current_diff.get("chapters_affected")
	if chs_var is Array:
		var chs: Array = chs_var
		if not chs.is_empty():
			return str(chs[0])
	return ""


## Formats a snapshot entry's localized display label (including legacy EN/RU restore/import).
func _format_entry_label(meta: Dictionary, lang: String = "") -> String:
	var raw_label: String = str(meta.get("label", "Edit"))
	if raw_label == "Initial State" or raw_label == "Начальное состояние":
		return Loc.t("history_initial_state", lang)
	for spec: Dictionary in _HISTORY_LABEL_PATTERNS:
		var patterns: Array = spec["patterns"]
		for pat_var: Variant in patterns:
			var rx: RegEx = _get_compiled_label_regex(str(pat_var))
			var m: RegExMatch = rx.search(raw_label)
			if m != null:
				return _format_matched_entry_label(
					str(spec["key"]), spec["arg_types"] as Array, m, lang
				)
	return raw_label


## Returns a cached compiled [RegEx] for a history label translation pattern.
static func _get_compiled_label_regex(pattern: String) -> RegEx:
	if _compiled_label_regexes.has(pattern):
		return _compiled_label_regexes[pattern] as RegEx
	var rx: RegEx = RegEx.new()
	rx.compile(pattern)
	_compiled_label_regexes[pattern] = rx
	return rx


## Formats a matched legacy or localized history label using the target language template.
static func _format_matched_entry_label(
	loc_key: String, arg_types: Array, match_obj: RegExMatch, lang: String
) -> String:
	var tmpl: String = Loc.t(loc_key, lang)
	if arg_types.size() == 1:
		var val0: Variant = (
			int(match_obj.get_string(1)) if str(arg_types[0]) == "int"
			else match_obj.get_string(1)
		)
		return tmpl % val0
	var args: Array = []
	for i: int in range(arg_types.size()):
		var raw_s: String = match_obj.get_string(i + 1)
		args.append(int(raw_s) if str(arg_types[i]) == "int" else raw_s)
	return tmpl % args


## Formats one unified changed section row inside `_changed_beats_list`.
func _format_section_list_label(sec: Dictionary) -> String:
	var kind: String = str(sec.get("kind", "beat"))
	var data_var: Variant = sec.get("data")
	var data: Dictionary = data_var if data_var is Dictionary else {}
	if kind == "premise":
		var add_p: int = int(data.get("added_count", 0))
		var del_p: int = int(data.get("removed_count", 0))
		return "%s (+%d/-%d)" % [Loc.t("history_section_premise"), add_p, del_p]
	if kind == "bible":
		var add_b: int = int(data.get("added_count", 0))
		var del_b: int = int(data.get("removed_count", 0))
		return "%s (+%d/-%d)" % [Loc.t("history_section_bible"), add_b, del_b]
	if kind == "gdd":
		var add_g: int = int(data.get("added_count", 0))
		var del_g: int = int(data.get("removed_count", 0))
		return "%s (+%d/-%d)" % [Loc.t("history_section_gdd"), add_g, del_g]
	if kind == "title_page":
		var add_tp: int = int(data.get("added_count", 0))
		var del_tp: int = int(data.get("removed_count", 0))
		return "%s (+%d/-%d)" % [Loc.t("history_section_title_page"), add_tp, del_tp]
	if kind == "chapter":
		var ch_num: int = int(data.get("chapter_num", 1))
		var ch_title: String = str(data.get("chapter_title", "")).strip_edges()
		if ch_title.is_empty():
			ch_title = Loc.t("history_chapter_fallback_fmt") % ch_num
		var add_c: int = int(data.get("added_count", 0))
		var del_c: int = int(data.get("removed_count", 0))
		return "[Ch %d] %s — %s (+%d/-%d)" % [
			ch_num, ch_title, Loc.t("history_section_chapter_meta"), add_c, del_c
		]
	return _format_beat_list_label(data)


## Formats one changed beat row inside `_changed_beats_list`.
func _format_beat_list_label(beat_diff: Dictionary) -> String:
	var ch_num: int = int(beat_diff.get("chapter_num", 1))
	var seq: String = str(beat_diff.get("seq_code", ""))
	var title: String = str(beat_diff.get("custom_title", ""))
	var bids_var: Variant = beat_diff.get("beat_ids")
	var bids: Array[int] = []
	if bids_var is Array:
		var arr: Array = bids_var
		for b_var: Variant in arr:
			bids.append(int(b_var))
	var heading: String = ScreenplayModelCls.format_beat_heading(
		seq, title, bids, DataStore.language
	)
	var add_c: int = int(beat_diff.get("added_count", 0))
	var del_c: int = int(beat_diff.get("removed_count", 0))
	return "[Ch %d] %s (+%d/-%d)" % [ch_num, heading, add_c, del_c]


## Steps back one history snapshot in [DataStore].
func _on_undo_pressed() -> void:
	if DataStore.undo_project():
		print("[HistoryTab] Undo applied")


## Steps forward one history snapshot in [DataStore].
func _on_redo_pressed() -> void:
	if DataStore.redo_project():
		print("[HistoryTab] Redo applied")


## Opens the confirmation dialog before clearing older snapshots.
func _on_clear_pressed() -> void:
	UIFeedbackCls.popup_clamped(_clear_dialog)




## Clears older snapshots while preserving the current project state.
func _on_clear_confirmed() -> void:
	DataStore.clear_project_history()
	print("[HistoryTab] Cleared older history snapshots")


## Selects a timeline row for non-destructive diff preview instead of immediate rollback.
func _on_entry_clicked(entry_index: int) -> void:
	select_snapshot_for_preview(entry_index)


## Updates comparison target snapshot and re-renders the diff inspector.
func _on_compare_target_selected(item_index: int) -> void:
	_compare_index = int(_compare_opt.get_item_metadata(item_index))
	_refresh_inspector()


## Renders diff for the selected beat item in `_changed_beats_list`.
func _on_changed_beat_selected(item_index: int) -> void:
	_render_selected_diff(item_index)


## Selectively restores only the chosen beat from `_selected_index`.
func _on_restore_beat_pressed() -> void:
	if _selected_index < 0 or _selected_beat_diff.is_empty():
		return
	var ch_id: String = str(_selected_beat_diff.get("chapter_id", ""))
	var beat_uid: String = str(_selected_beat_diff.get("beat_uid", ""))
	if DataStore.restore_beat_from_history(_selected_index, ch_id, beat_uid):
		print("[HistoryTab] Restored beat %s from snapshot #%d" % [beat_uid, _selected_index + 1])


## Selectively restores only the chosen chapter from `_selected_index`.
func _on_restore_chapter_pressed() -> void:
	if _selected_index < 0:
		return
	var ch_id: String = _resolve_restore_chapter_id()
	if not ch_id.is_empty() and DataStore.restore_chapter_from_history(_selected_index, ch_id):
		print("[HistoryTab] Restored chapter %s from snapshot #%d" % [ch_id, _selected_index + 1])


## Selectively restores only the Game Bible section from `_selected_index`.
func _on_restore_bible_pressed() -> void:
	if _selected_index < 0:
		return
	if DataStore.restore_bible_from_history(_selected_index):
		print("[HistoryTab] Restored Game Bible from snapshot #%d" % (_selected_index + 1))


## Selectively restores only the One-Page GDD section from `_selected_index`.
func _on_restore_gdd_pressed() -> void:
	if _selected_index < 0:
		return
	if DataStore.restore_gdd_from_history(_selected_index):
		print("[HistoryTab] Restored One-Page GDD from snapshot #%d" % (_selected_index + 1))


## Selectively restores only the screenplay section from `_selected_index`.
func _on_restore_script_pressed() -> void:
	if _selected_index < 0:
		return
	if DataStore.restore_screenplay_from_history(_selected_index):
		print("[HistoryTab] Restored screenplay from snapshot #%d" % (_selected_index + 1))


## Opens confirmation dialog before executing a full-project rollback.
func _on_restore_full_pressed() -> void:
	if _selected_index < 0:
		return
	var meta: Dictionary = DataStore.history.get_entry_meta(_selected_index)
	var label: String = _format_entry_label(meta)
	_full_restore_dialog.dialog_text = Loc.t("history_confirm_full_body") % [
		_selected_index + 1, label
	]
	_full_restore_dialog.popup_centered()


## Executes confirmed full-project rollback with a reversible undo entry.
func _on_full_restore_confirmed() -> void:
	if _selected_index < 0:
		return
	if DataStore.restore_full_from_history(_selected_index):
		print("[HistoryTab] Restored full project from snapshot #%d" % (_selected_index + 1))


## Flushes pending localization or timeline refreshes when the History tab becomes visible.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		return
	if _localization_dirty or _timeline_dirty:
		_flush_pending_refresh()


## Schedules a single coalesced deferred refresh for back-to-back signals in one frame.
func _schedule_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	call_deferred(&"_flush_pending_refresh")


## Applies pending localization and/or timeline refresh once while visible.
func _flush_pending_refresh() -> void:
	_refresh_queued = false
	if not is_visible_in_tree():
		return
	var need_localization: bool = _localization_dirty
	var need_timeline: bool = _timeline_dirty
	_localization_dirty = false
	_timeline_dirty = false
	if need_localization:
		_apply_localization()
	if need_timeline:
		_refresh_timeline()


## Marks timeline dirty and defers or coalesces refresh when history or active project changes.
func _on_history_changed(_project_id: String) -> void:
	_timeline_dirty = true
	if not is_visible_in_tree():
		return
	_schedule_refresh()


## Marks localization and timeline dirty and defers or coalesces refresh on language toggle.
func _on_language_changed(_lang_code: String) -> void:
	_localization_dirty = true
	_timeline_dirty = true
	if not is_visible_in_tree():
		return
	_schedule_refresh()


## Returns the first enabled toolbar button as a safe focus fallback.
func _get_toolbar_fallback() -> Control:
	for btn: Button in [_undo_btn, _redo_btn, _clear_btn]:
		if btn != null and not btn.disabled:
			return btn
	return FocusLifecycleCls.find_first_focusable(_timeline_list)
