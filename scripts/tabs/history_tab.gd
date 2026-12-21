## History tab displaying per-project undo/redo timeline snapshots with instant jump-to-state.
class_name HistoryTab
extends MarginContainer

## Translucent hover overlay tint for clickable timeline rows.
const ROW_HOVER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.05)

## Translucent pressed overlay tint for clickable timeline rows.
const ROW_PRESSED_COLOR: Color = Color(0.301961, 0.545098, 1.0, 0.16)

## Opacity applied to redo branch rows located ahead of the active snapshot.
const REDO_ROW_ALPHA: float = 0.55

## Transparent color helper for base button overlays.
const COLOR_CLEAR: Color = Color(0.0, 0.0, 0.0, 0.0)

## Shared focus lifecycle helper preload for modal and timeline list rebuilds.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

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
@onready var _empty_hint_label: Label = $RootVBox/TimelinePanel/TimelineVBox/EmptyHintLabel

## Vertical container holding timeline row cards.
@onready var _timeline_list: VBoxContainer = (
	$RootVBox/TimelinePanel/TimelineVBox/TimelineScroll/TimelineList
)

## Confirmation dialog guarding destructive history clearing.
@onready var _clear_dialog: ConfirmationDialog = $ClearConfirmDialog


## Disables per-frame processing, wires UI and global [Events] signals, and populates timeline.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_undo_btn.pressed.connect(_on_undo_pressed)
	_redo_btn.pressed.connect(_on_redo_pressed)
	_clear_btn.pressed.connect(_on_clear_pressed)
	_clear_dialog.confirmed.connect(_on_clear_confirmed)

	Events.history_changed.connect(_on_history_changed)
	Events.project_opened.connect(_on_history_changed)
	Events.project_deleted.connect(_on_history_changed)
	Events.language_changed.connect(_on_language_changed)

	_apply_localization()
	_refresh_timeline()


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


## Asserts mandatory scene node references exist.
func _verify_invariants() -> void:
	assert(_title_label != null)
	assert(_undo_btn != null)
	assert(_redo_btn != null)
	assert(_clear_btn != null)
	assert(_shortcut_hint_label != null)
	assert(_empty_hint_label != null)
	assert(_timeline_list != null)
	assert(_clear_dialog != null)


## Applies localized EN/RU labels across toolbar controls, empty state, and confirm dialog.
func _apply_localization() -> void:
	_title_label.text = Loc.t("history_hdr")
	_undo_btn.text = "%s (Ctrl+Z)" % Loc.t("undo_btn")
	_redo_btn.text = "%s (Ctrl+Y / Ctrl+Shift+Z)" % Loc.t("redo_btn")
	_clear_btn.text = Loc.t("history_clear_btn")
	_shortcut_hint_label.text = Loc.t("history_shortcut_hint")
	_empty_hint_label.text = Loc.t("history_empty_hint")
	_clear_dialog.title = Loc.t("history_clear_btn")
	_clear_dialog.dialog_text = Loc.t("history_confirm_clear")


## Rebuilds the timeline list newest-first and updates toolbar button states.
func _refresh_timeline() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_timeline_list)
	for child: Node in _timeline_list.get_children():
		child.queue_free()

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
		FocusLifecycleCls.restore_list_focus(_timeline_list, focus_state, _get_toolbar_fallback())
		return

	var btn_normal: StyleBoxFlat = ThemeBuilder.make_flat_box(COLOR_CLEAR, COLOR_CLEAR, 5, 0, 0)
	var btn_hover: StyleBoxFlat = ThemeBuilder.make_flat_box(ROW_HOVER_COLOR, COLOR_CLEAR, 5, 0, 0)
	var btn_press: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ROW_PRESSED_COLOR, ThemeBuilder.ACCENT, 5, 0, 0
	)
	var btn_focus: StyleBoxFlat = ThemeBuilder.make_flat_box(COLOR_CLEAR, ThemeBuilder.ACCENT, 5, 0, 0)
	btn_focus.draw_center = false

	for i: int in range(entries.size() - 1, -1, -1):
		var meta: Dictionary = entries[i]
		var row: PanelContainer = _build_entry_row(
			meta, current_index, btn_normal, btn_hover, btn_press, btn_focus
		)
		_timeline_list.add_child(row)

	FocusLifecycleCls.restore_list_focus(_timeline_list, focus_state, _get_toolbar_fallback())


## Builds one clickable timeline snapshot card with active highlight and redo dimming.
func _build_entry_row(
	meta: Dictionary,
	current_index: int,
	btn_normal: StyleBoxFlat,
	btn_hover: StyleBoxFlat,
	btn_press: StyleBoxFlat,
	btn_focus: StyleBoxFlat
) -> PanelContainer:
	var entry_index: int = int(meta.get("index", 0))
	var raw_label: String = str(meta.get("label", "Edit"))
	var display_label: String = (
		Loc.t("history_initial_state") if raw_label == "Initial State" else raw_label
	)
	var time_str: String = str(meta.get("time_str", ""))
	var is_current: bool = (entry_index == current_index)
	var is_redo: bool = (current_index >= 0 and entry_index > current_index)

	var bg_col: Color = ThemeBuilder.BG_PANEL
	var border_col: Color = ThemeBuilder.BORDER
	if is_current:
		bg_col = ThemeBuilder.BG_ELEVATED
		border_col = ThemeBuilder.ACCENT
	elif is_redo:
		bg_col = ThemeBuilder.BG_BASE

	var panel_box: StyleBoxFlat = ThemeBuilder.make_flat_box(bg_col, border_col, 5, 0, 0)
	if is_current:
		panel_box.border_width_left = 3

	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row_panel.add_theme_stylebox_override(&"panel", panel_box)

	var hit_btn: Button = Button.new()
	hit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hit_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
		&"font_color", ThemeBuilder.ACCENT if is_current else ThemeBuilder.TEXT_MUTED
	)
	hbox.add_child(idx_lbl)

	var action_lbl: Label = Label.new()
	action_lbl.text = display_label
	action_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_lbl.clip_text = true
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
	badge_lbl.add_theme_font_size_override(&"font_size", 11)
	badge_lbl.add_theme_color_override(&"font_color", ThemeBuilder.BG_BASE)
	badge.add_child(badge_lbl)
	return badge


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
	FocusLifecycleCls.open_modal(
		_clear_dialog, _clear_dialog.get_ok_button(), _get_toolbar_fallback()
	)


## Returns the first enabled toolbar button as a safe focus fallback.
func _get_toolbar_fallback() -> Control:
	for btn: Button in [_undo_btn, _redo_btn, _clear_btn]:
		if btn != null and not btn.disabled:
			return btn
	return FocusLifecycleCls.find_first_focusable(_timeline_list)


## Clears older snapshots while preserving the current project state.
func _on_clear_confirmed() -> void:
	DataStore.clear_project_history()
	print("[HistoryTab] Cleared older history snapshots")


## Restores the project snapshot at `entry_index` across all tabs.
func _on_entry_clicked(entry_index: int) -> void:
	if DataStore.jump_to_history(entry_index):
		print("[HistoryTab] Jumped to history snapshot #%d" % (entry_index + 1))


## Refreshes the timeline when project history or active project changes.
func _on_history_changed(_project_id: String) -> void:
	_refresh_timeline()


## Re-applies translations and rebuilds timeline labels on EN/RU language toggle.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	_refresh_timeline()
