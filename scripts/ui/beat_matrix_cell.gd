## Single matrix cell in Beat Studio Stage 1 supporting custom beats, KGB tags, and drag-drop.
class_name BeatMatrixCell
extends PanelContainer

## Emitted when the user clicks an empty cell or Edit button on a filled cell.
signal edit_requested(coord_key: String)

## Emitted when the user clears a filled cell.
signal clear_requested(coord_key: String)

## Emitted when the user inspects this cell's primary KGB beat in the 55 Beats Library.
signal inspect_requested(beat_id: int)

## Emitted when a card from the Saved Generated Beats Bank is dropped onto this cell.
signal bank_card_dropped(uid: String, target_coord: String)

## Emitted when another matrix cell is dragged and dropped onto this cell.
signal cell_moved_or_swapped(from_coord: String, to_coord: String)

## Emitted when the user deletes an empty slot via its crimson `✕` button.
signal delete_slot_requested(coord_key: String)

## Emitted on Shift+Left-Click or Ctrl+Left-Click for multi-cell selection.
signal cell_clicked(coord_key: String, shift_held: bool, ctrl_held: bool)

## Emitted when multiple selected cells are dragged and insert-dropped onto this cell.
signal multi_cells_dropped(from_coords: Array[String], to_coord: String)

## Drag payload identifier for a Beat Bank card.
const DRAG_TYPE_BANK: String = "kgb_bank_card"

## Drag payload identifier for a Matrix cell.
const DRAG_TYPE_CELL: String = "kgb_matrix_cell"

## Drag payload identifier for a multi-selected group of Matrix cells.
const DRAG_TYPE_MULTI: String = "kgb_matrix_multi"

## BeatMatrixOps preload for per-Act slot count iteration.
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Highlight border color for multi-selected cells (bright cyan).
const SELECT_BORDER_COLOR: Color = Color(0.22, 0.78, 0.96, 1.0)

## Highlight background color for multi-selected cells.
const SELECT_BG_COLOR: Color = Color(0.11, 0.19, 0.28, 1.0)

## Shared keyboard pick-up/place payload matching drag-and-drop dictionary format.
static var _kb_drag_payload: Dictionary = {}

## Canonical coordinate key (`a{act}_r{row}_c{col}`).
var coord_key: String = ""

## Zero-based act, row, and column indices.
var act_index: int = 0
var row_index: int = 0
var col_index: int = 0

## True when this cell currently holds custom text, beat IDs, or notes.
var is_filled: bool = false

## Primary KGB beat ID for library inspection (`0` if custom-only).
var primary_beat_id: int = 0

## Optional callback returning currently selected matrix coordinate keys.
var selected_coords_getter: Callable = Callable()

## Raw cell dictionary backing this widget.
var _cell_data: Dictionary = {}

## True when this cell is part of the active multi-selection.
var _is_selected: bool = false

## True when this empty slot can be deleted (Act has > 1 slot).
var _can_delete_slot: bool = false

## Header coordinate badge label (`A1 R1C1`).
var _coord_label: Label = null

## Subtle amber sequence code badge (`SEQ. 0100`).
var _seq_label: Label = null

## Edit button on filled cells.
var _edit_btn: Button = null

## Library inspect button on cells containing KGB beats.
var _lib_btn: Button = null

## Clear button on filled cells.
var _clear_btn: Button = null

## Empty-state clickable CTA button.
var _empty_btn: Button = null

## Filled-state content container.
var _filled_vbox: VBoxContainer = null

## Title label (custom beat title or primary KGB beat title).
var _title_label: Label = null

## Secondary KGB beat chips label.
var _chips_label: Label = null

## Designer notes preview label.
var _notes_label: Label = null


## Disables per-frame processing and configures default cell dimensions.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	custom_minimum_size = Vector2(168, 128)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(_refresh_panel_style)
	focus_exited.connect(_refresh_panel_style)


## Handles Shift/Ctrl+Left-Click multi-selection and keyboard select/move/place actions.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if mb.shift_pressed or mb.ctrl_pressed:
				cell_clicked.emit(coord_key, mb.shift_pressed, mb.ctrl_pressed)
				accept_event()
		return
	if event is InputEventKey:
		_handle_key_input(event)


## Returns the active keyboard pick-up payload dictionary (empty when none).
static func get_kb_drag_payload() -> Dictionary:
	return _kb_drag_payload


## Stores the active keyboard pick-up payload dictionary.
static func set_kb_drag_payload(payload: Dictionary) -> void:
	_kb_drag_payload = payload


## Clears any active keyboard pick-up payload.
static func clear_kb_drag_payload() -> void:
	_kb_drag_payload = {}


## Returns true when a keyboard pick-up payload is active.
static func has_kb_drag_payload() -> bool:
	return not _kb_drag_payload.is_empty()


## Returns drag payload when dragging a filled cell or a multi-selected group.
func _get_drag_data(_at_position: Vector2) -> Variant:
	if not is_filled:
		return null
	if _is_selected and selected_coords_getter.is_valid():
		var raw_var: Variant = selected_coords_getter.call()
		var coords: Array[String] = _to_string_array(raw_var)
		if coords.size() > 1:
			var multi_preview: PanelContainer = PanelContainer.new()
			var multi_lbl: Label = Label.new()
			multi_lbl.text = "[%d beats]" % coords.size()
			multi_preview.add_child(multi_lbl)
			set_drag_preview(multi_preview)
			return {"type": DRAG_TYPE_MULTI, "from_coords": coords}
	var preview: PanelContainer = PanelContainer.new()
	var lbl: Label = Label.new()
	lbl.text = "[A%d R%dC%d] %s" % [
		act_index + 1,
		row_index + 1,
		col_index + 1,
		_get_summary_title()
	]
	preview.add_child(lbl)
	set_drag_preview(preview)
	return {
		"type": DRAG_TYPE_CELL,
		"from_coord": coord_key,
		"beat_uid": str(_cell_data.get("beat_uid", "")),
		"seq_code": str(_cell_data.get("seq_code", ""))
	}


## Accepts drag payloads from Beat Bank cards, Matrix cells, or multi-cell selections.
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	if dtype == DRAG_TYPE_BANK:
		return not str(d.get("uid", "")).is_empty()
	if dtype == DRAG_TYPE_CELL:
		var from_coord: String = str(d.get("from_coord", ""))
		return not from_coord.is_empty() and from_coord != coord_key
	if dtype == DRAG_TYPE_MULTI:
		var coords_var: Variant = d.get("from_coords")
		if coords_var is Array:
			var coords_arr: Array = coords_var
			return not coords_arr.is_empty()
		return false
	return false


## Handles drop of a Bank card, Matrix cell, or multi-cell selection onto this cell.
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	if dtype == DRAG_TYPE_BANK:
		var uid: String = str(d.get("uid", ""))
		if not uid.is_empty():
			bank_card_dropped.emit(uid, coord_key)
	elif dtype == DRAG_TYPE_CELL:
		var from_coord: String = str(d.get("from_coord", ""))
		if not from_coord.is_empty() and from_coord != coord_key:
			cell_moved_or_swapped.emit(from_coord, coord_key)
	elif dtype == DRAG_TYPE_MULTI:
		var from_coords: Array[String] = _to_string_array(d.get("from_coords"))
		if not from_coords.is_empty():
			multi_cells_dropped.emit(from_coords, coord_key)


## Configures this cell's coordinates and renders empty, filled, or selected state.
func setup(
	act_idx: int,
	row_idx: int,
	col_idx: int,
	cell_data: Dictionary,
	is_selected: bool = false,
	can_delete_slot: bool = false
) -> void:
	act_index = act_idx
	row_index = row_idx
	col_index = col_idx
	coord_key = "a%d_r%d_c%d" % [act_idx, row_idx, col_idx]
	_cell_data = cell_data.duplicate(true)
	_is_selected = is_selected
	_can_delete_slot = can_delete_slot
	_ensure_ui_built()

	var custom_title: String = str(_cell_data.get("custom_title", "")).strip_edges()
	var notes: String = str(_cell_data.get("notes", "")).strip_edges()
	var beat_ids: Array[int] = extract_beat_ids(_cell_data)
	primary_beat_id = beat_ids[0] if not beat_ids.is_empty() else 0
	is_filled = (
		not custom_title.is_empty()
		or not beat_ids.is_empty()
		or not notes.is_empty()
	)

	_coord_label.text = "A%d R%dC%d" % [act_idx + 1, row_idx + 1, col_idx + 1]
	var seq_code: String = str(_cell_data.get("seq_code", "")).strip_edges()
	_seq_label.text = "SEQ. %s" % seq_code if not seq_code.is_empty() else ""
	_seq_label.visible = is_filled and not seq_code.is_empty()
	_empty_btn.text = Loc.t("click_or_drop_beat")
	_edit_btn.text = Loc.t("edit_btn")
	_lib_btn.text = Loc.t("lib_btn")

	_empty_btn.visible = not is_filled
	_filled_vbox.visible = is_filled
	_edit_btn.visible = is_filled
	_lib_btn.visible = is_filled and primary_beat_id > 0
	_clear_btn.visible = is_filled or can_delete_slot
	_clear_btn.tooltip_text = (
		Loc.t("delete_empty_slot_tip") if (not is_filled and can_delete_slot) else ""
	)

	_apply_panel_style(beat_ids)
	if not is_filled:
		return

	var kgb_tags: Array[String] = []
	for b_id: int in beat_ids:
		kgb_tags.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])

	if not custom_title.is_empty():
		_title_label.text = custom_title
		_chips_label.visible = not kgb_tags.is_empty()
		_chips_label.text = " • ".join(kgb_tags)
	elif not kgb_tags.is_empty():
		_title_label.text = kgb_tags[0]
		_chips_label.visible = (kgb_tags.size() > 1)
		if kgb_tags.size() > 1:
			_chips_label.text = " • ".join(kgb_tags.slice(1))
	else:
		_title_label.text = notes
		_chips_label.visible = false

	_notes_label.visible = not notes.is_empty() and (
		not custom_title.is_empty() or not kgb_tags.is_empty()
	)
	_notes_label.text = notes


## Extracts validated integer beat IDs (`1..55`) from a cell, card, or row dictionary.
static func extract_beat_ids(data_dict: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	var arr_var: Variant = data_dict.get("beat_ids")
	if arr_var is Array:
		var arr: Array = arr_var
		for item_var: Variant in arr:
			var b_id: int = int(item_var)
			if b_id >= 1 and b_id <= 55 and not ids.has(b_id):
				ids.append(b_id)
	elif data_dict.has("primary_id"):
		var prim: int = int(data_dict.get("primary_id", 0))
		if prim >= 1 and prim <= 55:
			ids.append(prim)
	return ids


## Returns true if a matrix cell dictionary has custom title, beat IDs, or notes.
static func is_cell_filled_dict(cell: Dictionary) -> bool:
	return (
		not str(cell.get("custom_title", "")).strip_edges().is_empty()
		or not extract_beat_ids(cell).is_empty()
		or not str(cell.get("notes", "")).strip_edges().is_empty()
	)


## Collects placed matrix cells in Act 0..N-1 -> slot order across per-Act slot counts.
static func collect_sequence(matrix: Dictionary) -> Array[Dictionary]:
	var seq: Array[Dictionary] = []
	var act_count: int = clampi(int(matrix.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var cells_var: Variant = matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	for act_idx: int in range(act_count):
		var slot_count: int = BeatMatrixOpsCls.get_act_slot_count(matrix, act_idx)
		for slot_idx: int in range(slot_count):
			var row_idx: int = slot_idx / cols_per_act
			var col_idx: int = slot_idx % cols_per_act
			var coord_key: String = BeatMatrixOpsCls.slot_index_to_coord(
				act_idx, slot_idx, cols_per_act
			)
			var cell_var: Variant = cells.get(coord_key)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			if not is_cell_filled_dict(cell):
				continue
			var custom_title: String = str(cell.get("custom_title", "")).strip_edges()
			seq.append({
				"act": act_idx, "row": row_idx, "col": col_idx, "coord": coord_key,
				"beat_uid": str(cell.get("beat_uid", "")).strip_edges(),
				"seq_code": str(cell.get("seq_code", "")).strip_edges(),
				"custom_title": custom_title, "beat_ids": extract_beat_ids(cell),
				"notes": str(cell.get("notes", "")).strip_edges(),
				"locked": bool(cell.get("locked", false)),
				"is_custom": bool(cell.get("is_custom", not custom_title.is_empty()))
			})
	return seq


## Populates an OptionButton with `None` plus all 55 localized KGB beats.
static func populate_slot_option(opt: OptionButton, selected_id: int) -> void:
	opt.clear()
	opt.add_item(Loc.t("none_option"), 0)
	var select_idx: int = 0
	for beat_id: int in range(1, 56):
		opt.add_item("#%d %s" % [beat_id, DataStore.get_beat_title(beat_id)], beat_id)
		if beat_id == selected_id:
			select_idx = beat_id
	opt.select(select_idx)


## Builds child widgets once on first setup.
func _ensure_ui_built() -> void:
	if _coord_label != null:
		return

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 4)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(root_vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 3)
	top_row.mouse_filter = Control.MOUSE_FILTER_PASS
	root_vbox.add_child(top_row)

	var badge_row: HBoxContainer = HBoxContainer.new()
	badge_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge_row.add_theme_constant_override(&"separation", 5)
	badge_row.mouse_filter = Control.MOUSE_FILTER_PASS
	top_row.add_child(badge_row)

	_coord_label = Label.new()
	_coord_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_coord_label.add_theme_font_size_override(&"font_size", 11)
	badge_row.add_child(_coord_label)

	_seq_label = Label.new()
	_seq_label.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_WARN)
	_seq_label.add_theme_font_size_override(&"font_size", 10)
	_seq_label.visible = false
	badge_row.add_child(_seq_label)

	_edit_btn = Button.new()
	_edit_btn.add_theme_font_size_override(&"font_size", 11)
	_edit_btn.pressed.connect(func() -> void: edit_requested.emit(coord_key))
	top_row.add_child(_edit_btn)

	_lib_btn = Button.new()
	_lib_btn.add_theme_font_size_override(&"font_size", 11)
	_lib_btn.pressed.connect(func() -> void:
		if primary_beat_id > 0:
			inspect_requested.emit(primary_beat_id)
	)
	top_row.add_child(_lib_btn)

	_clear_btn = Button.new()
	_clear_btn.text = "✕"
	_clear_btn.add_theme_font_size_override(&"font_size", 11)
	_clear_btn.add_theme_stylebox_override(&"normal", ThemeBuilder.make_flat_box(
		Color(0.72549, 0.109804, 0.109804, 1.0), Color(0.862745, 0.14902, 0.14902, 1.0), 4, 5, 2
	))
	_clear_btn.add_theme_stylebox_override(&"hover", ThemeBuilder.make_flat_box(
		Color(0.937255, 0.266667, 0.266667, 1.0), Color(0.972549, 0.443137, 0.443137, 1.0), 4, 5, 2
	))
	_clear_btn.add_theme_stylebox_override(&"pressed", ThemeBuilder.make_flat_box(
		Color(0.6, 0.105882, 0.105882, 1.0), Color(0.72549, 0.109804, 0.109804, 1.0), 4, 5, 2
	))
	for col_key: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		_clear_btn.add_theme_color_override(col_key, Color.WHITE)
	var bold_font: Font = ThemeDB.fallback_font
	if bold_font != null:
		var fv: FontVariation = FontVariation.new()
		fv.base_font = bold_font
		fv.variation_embolden = 0.65
		_clear_btn.add_theme_font_override(&"font", fv)
	_clear_btn.pressed.connect(_on_clear_btn_pressed)
	top_row.add_child(_clear_btn)

	_empty_btn = Button.new()
	_empty_btn.flat = true
	_empty_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	_empty_btn.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_empty_btn.add_theme_font_size_override(&"font_size", 12)
	_empty_btn.gui_input.connect(_on_empty_btn_gui_input)
	_empty_btn.pressed.connect(_on_empty_btn_pressed)
	root_vbox.add_child(_empty_btn)

	_filled_vbox = VBoxContainer.new()
	_filled_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filled_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_filled_vbox.add_theme_constant_override(&"separation", 3)
	_filled_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	root_vbox.add_child(_filled_vbox)

	_title_label = Label.new()
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.max_lines_visible = 2
	_title_label.add_theme_font_size_override(&"font_size", 13)
	_filled_vbox.add_child(_title_label)

	_chips_label = Label.new()
	_chips_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chips_label.max_lines_visible = 2
	_chips_label.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	_chips_label.add_theme_font_size_override(&"font_size", 11)
	_filled_vbox.add_child(_chips_label)

	_notes_label = Label.new()
	_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes_label.max_lines_visible = 2
	_notes_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_notes_label.add_theme_font_size_override(&"font_size", 11)
	_filled_vbox.add_child(_notes_label)


## Applies panel fill and border style for empty, filled, focused, or selected state.
func _apply_panel_style(beat_ids: Array[int]) -> void:
	var focused: bool = has_focus()
	if _is_kb_pickup_source():
		var pick_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
			ThemeBuilder.BG_ELEVATED, ThemeBuilder.STATUS_WARN, 5, 6, 6
		)
		pick_box.border_width_left = 2
		pick_box.border_width_top = 2
		pick_box.border_width_right = 2
		pick_box.border_width_bottom = 2
		add_theme_stylebox_override(&"panel", pick_box)
		return
	if _is_selected:
		var sel_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
			SELECT_BG_COLOR, SELECT_BORDER_COLOR, 5, 6, 6
		)
		var sel_w: int = 3 if focused else 2
		sel_box.border_width_left = sel_w
		sel_box.border_width_top = sel_w
		sel_box.border_width_right = sel_w
		sel_box.border_width_bottom = sel_w
		add_theme_stylebox_override(&"panel", sel_box)
		return
	if not is_filled:
		var empty_col: Color = ThemeBuilder.ACCENT if focused else ThemeBuilder.BORDER
		var empty_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
			ThemeBuilder.BG_BASE, empty_col, 5, 6, 6
		)
		if focused:
			empty_box.border_width_left = 2
			empty_box.border_width_top = 2
			empty_box.border_width_right = 2
			empty_box.border_width_bottom = 2
		add_theme_stylebox_override(&"panel", empty_box)
		return
	var has_bt: bool = beat_ids.has(31)
	var border_col: Color = ThemeBuilder.STATUS_WARN if has_bt else ThemeBuilder.ACCENT
	var fill_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, border_col, 5, 6, 6
	)
	if focused:
		fill_box.border_width_left = 2
		fill_box.border_width_top = 2
		fill_box.border_width_right = 2
		fill_box.border_width_bottom = 2
	add_theme_stylebox_override(&"panel", fill_box)


## Recomputes panel styling using current cell data and focus/pickup state.
func _refresh_panel_style() -> void:
	_apply_panel_style(extract_beat_ids(_cell_data))


## Returns true if this cell is currently picked up for a keyboard move.
func _is_kb_pickup_source() -> bool:
	if _kb_drag_payload.is_empty():
		return false
	var dtype: String = str(_kb_drag_payload.get("type", ""))
	if dtype == DRAG_TYPE_CELL:
		return str(_kb_drag_payload.get("from_coord", "")) == coord_key
	if dtype == DRAG_TYPE_MULTI:
		return _to_string_array(_kb_drag_payload.get("from_coords")).has(coord_key)
	return false


## Handles Space selection, M/Enter pick-up or place, Escape cancel, and Delete clear.
func _handle_key_input(key_ev: InputEventKey) -> void:
	if not key_ev.pressed or key_ev.echo or not has_focus():
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	match key_ev.keycode:
		KEY_SPACE:
			cell_clicked.emit(coord_key, key_ev.shift_pressed, not key_ev.shift_pressed)
			accept_event()
		KEY_M, KEY_ENTER, KEY_KP_ENTER:
			_handle_pickup_or_place(key_ev.keycode)
			accept_event()
		KEY_ESCAPE:
			if has_kb_drag_payload():
				clear_kb_drag_payload()
				_refresh_panel_style()
				accept_event()
		KEY_DELETE:
			if is_filled or _can_delete_slot:
				_on_clear_btn_pressed()
				accept_event()


## Picks up this cell (or multi-selection) or places the active keyboard payload here.
func _handle_pickup_or_place(keycode: Key) -> void:
	if has_kb_drag_payload():
		var payload: Dictionary = _kb_drag_payload.duplicate(true)
		var dtype: String = str(payload.get("type", ""))
		if dtype == DRAG_TYPE_CELL and str(payload.get("from_coord", "")) == coord_key:
			clear_kb_drag_payload()
			_refresh_panel_style()
			return
		if _can_drop_data(Vector2.ZERO, payload):
			clear_kb_drag_payload()
			_drop_data(Vector2.ZERO, payload)
		return
	if _is_selected and selected_coords_getter.is_valid():
		var coords: Array[String] = _to_string_array(selected_coords_getter.call())
		if coords.size() > 1:
			set_kb_drag_payload({"type": DRAG_TYPE_MULTI, "from_coords": coords})
			_refresh_panel_style()
			return
	if is_filled:
		set_kb_drag_payload({
			"type": DRAG_TYPE_CELL,
			"from_coord": coord_key,
			"beat_uid": str(_cell_data.get("beat_uid", "")),
			"seq_code": str(_cell_data.get("seq_code", ""))
		})
		_refresh_panel_style()
		return
	if keycode == KEY_ENTER or keycode == KEY_KP_ENTER:
		edit_requested.emit(coord_key)


## Routes crimson `✕` click to clear filled cell or delete empty slot.
func _on_clear_btn_pressed() -> void:
	if is_filled:
		clear_requested.emit(coord_key)
	elif _can_delete_slot:
		delete_slot_requested.emit(coord_key)


## Handles Shift/Ctrl+Left-Click on empty button without opening the edit dialog.
func _on_empty_btn_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		if mb.shift_pressed or mb.ctrl_pressed:
			cell_clicked.emit(coord_key, mb.shift_pressed, mb.ctrl_pressed)
			_empty_btn.accept_event()


## Opens slot edit dialog on plain click of an empty cell button.
func _on_empty_btn_pressed() -> void:
	if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_CTRL):
		return
	edit_requested.emit(coord_key)


## Converts a Variant Array into a typed `Array[String]`.
static func _to_string_array(raw_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw_var is Array:
		var arr: Array = raw_var
		for item: Variant in arr:
			var s: String = str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


## Returns concise drag preview title for this cell.
func _get_summary_title() -> String:
	var custom_title: String = str(_cell_data.get("custom_title", "")).strip_edges()
	if not custom_title.is_empty():
		return custom_title
	if primary_beat_id > 0:
		return "#%d %s" % [primary_beat_id, DataStore.get_beat_title(primary_beat_id)]
	return str(_cell_data.get("notes", ""))
