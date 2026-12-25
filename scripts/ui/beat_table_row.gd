## Single editable beat row widget with 3 beat slots, notes, actions, and drag reorder.
class_name BeatTableRow
extends PanelContainer

## Emitted when the user toggles the lock state of this row.
signal lock_toggled(row_idx: int, locked: bool)

## Emitted when any of the 3 beat slot dropdowns changes (`slot_idx` 0..2).
signal beat_slot_changed(row_idx: int, slot_idx: int, beat_id: int)

## Emitted when the row's designer notes change.
signal notes_changed(row_idx: int, text: String)

## Emitted when the Up (`-1`) or Down (`+1`) button is pressed.
signal move_requested(row_idx: int, delta: int)

## Emitted when the Reroll button is pressed for this row.
signal reroll_requested(row_idx: int)

## Emitted when the Library inspect button is pressed for this row's primary beat.
signal inspect_requested(beat_id: int)

## Emitted when the Delete button is pressed for this row.
signal delete_requested(row_idx: int)

## Emitted when another row is dragged and dropped onto this row.
signal row_reordered(from_idx: int, to_idx: int)

## Drag payload type identifier for beat row reordering.
const DRAG_TYPE_ROW: String = "kgb_beat_row"

## Zero-based index of this row inside the Beat Studio sequence.
var row_index: int = 0

## Current primary beat ID (`1..55`).
var primary_beat_id: int = 1

## Label displaying 1-based row number.
var _index_label: Label = null

## Drag handle label indicating click-and-drag reordering.
var _drag_handle: Label = null

## Lock toggle button preserving row across sequence rolls.
var _lock_btn: Button = null

## Beat slot dropdowns (`[0]` required `1..55`, `[1]` & `[2]` optional `0..55`).
var _slot_options: Array[OptionButton] = []

## Editable designer notes field for this beat row.
var _notes_edit: LineEdit = null

## Move up arrow button.
var _up_btn: Button = null

## Move down arrow button.
var _down_btn: Button = null

## Reroll single beat button.
var _reroll_btn: Button = null

## Inspect beat in 55 Beats Library button.
var _lib_btn: Button = null

## Delete row button.
var _del_btn: Button = null


## Builds internal row widgets and disables idle frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	focus_mode = Control.FOCUS_ALL
	Events.language_changed.connect(_on_language_changed)


## Handles Alt+Up / Alt+Down keyboard reorder parity outside text inputs.
func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or not key_ev.alt_pressed or key_ev.ctrl_pressed or key_ev.meta_pressed:
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit:
		return
	if key_ev.keycode == KEY_UP and _up_btn != null and not _up_btn.disabled:
		move_requested.emit(row_index, -1)
		accept_event()
	elif key_ev.keycode == KEY_DOWN and _down_btn != null and not _down_btn.disabled:
		move_requested.emit(row_index, 1)
		accept_event()


## Disconnects global [Events] signals on exit tree.
func _exit_tree() -> void:
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Returns drag payload dictionary when user drags this beat row.
func _get_drag_data(_at_position: Vector2) -> Variant:
	var preview_panel: PanelContainer = PanelContainer.new()
	var preview_lbl: Label = Label.new()
	preview_lbl.text = "#%d — %s" % [row_index + 1, DataStore.get_beat_title(primary_beat_id)]
	preview_panel.add_child(preview_lbl)
	set_drag_preview(preview_panel)
	return {"type": DRAG_TYPE_ROW, "from_idx": row_index}


## Accepts drag payload only when it originates from another [BeatTableRow].
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data
	return str(d.get("type", "")) == DRAG_TYPE_ROW and int(d.get("from_idx", -1)) != row_index


## Emits [signal row_reordered] when another beat row is dropped onto this row.
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var from_idx: int = int(d.get("from_idx", -1))
	if from_idx >= 0 and from_idx != row_index:
		row_reordered.emit(from_idx, row_index)


## Populates row controls from `row_data` at `idx` out of `total_count`.
func setup(idx: int, total_count: int, row_data: Dictionary) -> void:
	row_index = idx
	_ensure_ui_built()

	var beat_ids: Array[int] = _extract_beat_ids(row_data)
	primary_beat_id = beat_ids[0] if not beat_ids.is_empty() else 1
	var b2: int = beat_ids[1] if beat_ids.size() > 1 else 0
	var b3: int = beat_ids[2] if beat_ids.size() > 2 else 0

	_index_label.text = "%d" % (idx + 1)
	var is_locked: bool = bool(row_data.get("locked", false))
	_lock_btn.set_pressed_no_signal(is_locked)
	_lock_btn.text = Loc.t("lock_short") if is_locked else Loc.t("unlock_short")
	ThemeBuilder.set_label_tooltip(_drag_handle, Loc.t("drag_row_tip"))
	_notes_edit.placeholder_text = Loc.t("notes_ph")

	_populate_slot_option(_slot_options[0], primary_beat_id, false)
	_populate_slot_option(_slot_options[1], b2, true)
	_populate_slot_option(_slot_options[2], b3, true)

	_notes_edit.text = str(row_data.get("notes", ""))
	_up_btn.disabled = (idx <= 0)
	_down_btn.disabled = (idx >= total_count - 1)
	_reroll_btn.text = Loc.t("reroll_btn")
	_lib_btn.text = Loc.t("lib_btn")


## Creates child UI controls once on initial setup.
func _ensure_ui_built() -> void:
	if _index_label != null:
		return

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 4)
	hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(hbox)

	_index_label = Label.new()
	_index_label.custom_minimum_size = Vector2(24, 0)
	_index_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hbox.add_child(_index_label)

	_drag_handle = Label.new()
	_drag_handle.custom_minimum_size = Vector2(22, 0)
	_drag_handle.text = "⠿"
	_drag_handle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_drag_handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
	ThemeBuilder.set_label_tooltip(_drag_handle, Loc.t("drag_row_tip"))
	hbox.add_child(_drag_handle)

	_lock_btn = Button.new()
	_lock_btn.custom_minimum_size = Vector2(44, 0)
	_lock_btn.toggle_mode = true
	_lock_btn.toggled.connect(func(pressed: bool) -> void:
		lock_toggled.emit(row_index, pressed)
	)
	hbox.add_child(_lock_btn)

	_slot_options.clear()
	for slot_idx: int in range(3):
		var opt: OptionButton = OptionButton.new()
		opt.fit_to_longest_item = false
		opt.clip_text = true
		opt.custom_minimum_size = Vector2(115, 0)
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var s_idx: int = slot_idx
		opt.item_selected.connect(func(item_idx: int) -> void:
			beat_slot_changed.emit(row_index, s_idx, opt.get_item_id(item_idx))
		)
		ThemeBuilder.bind_option_tooltip(opt)
		hbox.add_child(opt)
		_slot_options.append(opt)

	_notes_edit = LineEdit.new()
	_notes_edit.custom_minimum_size = Vector2(110, 0)
	_notes_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notes_edit.placeholder_text = Loc.t("notes_ph")
	_notes_edit.text_changed.connect(func(txt: String) -> void:
		notes_changed.emit(row_index, txt)
	)
	hbox.add_child(_notes_edit)

	_up_btn = Button.new()
	_up_btn.custom_minimum_size = Vector2(26, 0)
	_up_btn.text = "▲"
	_up_btn.pressed.connect(func() -> void: move_requested.emit(row_index, -1))
	hbox.add_child(_up_btn)

	_down_btn = Button.new()
	_down_btn.custom_minimum_size = Vector2(26, 0)
	_down_btn.text = "▼"
	_down_btn.pressed.connect(func() -> void: move_requested.emit(row_index, 1))
	hbox.add_child(_down_btn)

	_reroll_btn = Button.new()
	_reroll_btn.pressed.connect(func() -> void: reroll_requested.emit(row_index))
	hbox.add_child(_reroll_btn)

	_lib_btn = Button.new()
	_lib_btn.pressed.connect(func() -> void: inspect_requested.emit(primary_beat_id))
	hbox.add_child(_lib_btn)

	_del_btn = Button.new()
	_del_btn.custom_minimum_size = Vector2(26, 0)
	_del_btn.text = "✕"
	_del_btn.pressed.connect(func() -> void: delete_requested.emit(row_index))
	hbox.add_child(_del_btn)


## Populates an OptionButton with optional None item plus beats `#1..#55`.
func _populate_slot_option(opt: OptionButton, selected_id: int, allow_none: bool) -> void:
	opt.clear()
	var select_idx: int = 0
	var item_pos: int = 0
	if allow_none:
		opt.add_item(Loc.t("none_option"), 0)
		if selected_id <= 0:
			select_idx = 0
		item_pos = 1

	for beat_id: int in range(1, 56):
		opt.add_item("#%d %s" % [beat_id, DataStore.get_beat_title(beat_id)], beat_id)
		if beat_id == selected_id:
			select_idx = item_pos
		item_pos += 1
	opt.select(select_idx)
	ThemeBuilder.sync_option_tooltip(opt)


## Extracts integer beat IDs from `row_data`.
func _extract_beat_ids(row_data: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	var arr_var: Variant = row_data.get("beat_ids")
	if arr_var is Array:
		var arr: Array = arr_var
		for item_var: Variant in arr:
			ids.append(int(item_var))
	if ids.is_empty():
		ids.append(int(row_data.get("primary_id", 1)))
	return ids


## Refreshes localized chrome and slot beat titles when global language changes.
func _on_language_changed(_lang_code: String) -> void:
	if _index_label == null:
		return
	_lock_btn.text = Loc.t("lock_short") if _lock_btn.button_pressed else Loc.t("unlock_short")
	ThemeBuilder.set_label_tooltip(_drag_handle, Loc.t("drag_row_tip"))
	_notes_edit.placeholder_text = Loc.t("notes_ph")
	_reroll_btn.text = Loc.t("reroll_btn")
	_lib_btn.text = Loc.t("lib_btn")
	for slot_idx: int in range(_slot_options.size()):
		var opt: OptionButton = _slot_options[slot_idx]
		var sel_id: int = opt.get_item_id(opt.selected) if opt.selected >= 0 else 0
		_populate_slot_option(opt, sel_id, slot_idx > 0)
