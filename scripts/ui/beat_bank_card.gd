## Draggable beat card in Beat Studio's Saved Generated Beats Bank sidebar.
class_name BeatBankCard
extends PanelContainer

## Emitted when the user toggles the lock state on this bank card.
signal lock_toggled(uid: String, locked: bool)

## Emitted when the user removes this card from the bank.
signal remove_requested(uid: String)

## Emitted when the user inspects this card's primary beat in the 55 Beats Library.
signal inspect_requested(beat_id: int)

## Emitted when a filled matrix cell is dropped onto this bank card to return it to the bank.
signal matrix_cell_dropped(from_coord: String)

## Drag payload identifier for a Beat Bank card.
const DRAG_TYPE_BANK: String = "kgb_bank_card"

## Drag payload identifier for a Matrix cell.
const DRAG_TYPE_CELL: String = "kgb_matrix_cell"

## Shared immutable StyleBoxFlat resources across all BeatBankCard instances.
static var _panel_default_box: StyleBoxFlat = null
static var _panel_bt_box: StyleBoxFlat = null

## Unique card identifier inside the project's beat bank.
var card_uid: String = ""

## Primary KGB beat ID (`0` if custom-only).
var primary_beat_id: int = 0

## Backing card dictionary (`{uid, beat_ids, notes, locked, custom_title}`).
var _card_data: Dictionary = {}

## Drag handle indicator label.
var _drag_handle: Label = null

## Lock toggle button.
var _lock_btn: Button = null

## Library inspect button.
var _lib_btn: Button = null

## Remove card button.
var _remove_btn: Button = null

## Beat tags label.
var _beats_label: Label = null

## Optional notes preview label.
var _notes_label: Label = null


## Disables per-frame processing and configures mouse handling for drag-and-drop.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG


## Returns drag payload when dragging this bank card onto the Act Matrix.
func _get_drag_data(_at_position: Vector2) -> Variant:
	var preview: PanelContainer = PanelContainer.new()
	var lbl: Label = Label.new()
	lbl.text = _beats_label.text if _beats_label != null else card_uid
	preview.add_child(lbl)
	set_drag_preview(preview)
	return {"type": DRAG_TYPE_BANK, "uid": card_uid}


## Accepts dropped matrix cells so dropping anywhere in the bank returns them cleanly.
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data
	return str(d.get("type", "")) == DRAG_TYPE_CELL and not str(d.get("from_coord", "")).is_empty()


## Emits [signal matrix_cell_dropped] when a matrix cell is dropped onto this card.
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var from_coord: String = str(d.get("from_coord", ""))
	if not from_coord.is_empty():
		matrix_cell_dropped.emit(from_coord)


## Populates card controls from `card_data`.
func setup(card_data: Dictionary) -> void:
	_card_data = card_data.duplicate(true)
	card_uid = str(_card_data.get("uid", ""))
	_ensure_ui_built()

	var is_locked: bool = bool(_card_data.get("locked", false))
	_lock_btn.set_pressed_no_signal(is_locked)
	_lock_btn.text = "🔒" if is_locked else "🔓"

	var beat_ids: Array[int] = _extract_beat_ids(_card_data)
	primary_beat_id = beat_ids[0] if not beat_ids.is_empty() else 0
	_lib_btn.text = Loc.t("lib_btn")
	_lib_btn.visible = (primary_beat_id > 0)

	var parts: Array[String] = []
	var custom_title: String = str(_card_data.get("custom_title", "")).strip_edges()
	if not custom_title.is_empty():
		parts.append(custom_title)
	for b_id: int in beat_ids:
		parts.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
	_beats_label.text = " + ".join(parts) if not parts.is_empty() else card_uid

	var notes: String = str(_card_data.get("notes", "")).strip_edges()
	_notes_label.visible = not notes.is_empty()
	_notes_label.text = notes

	_ensure_shared_styles()
	add_theme_stylebox_override(
		&"panel",
		_panel_bt_box if beat_ids.has(31) else _panel_default_box
	)


## Updates lock button visual and backing flag without rebuilding or deep-copying card data.
func set_locked(locked: bool) -> void:
	_card_data["locked"] = locked
	if _lock_btn != null:
		_lock_btn.set_pressed_no_signal(locked)
		_lock_btn.text = "🔒" if locked else "🔓"


## Lazily initializes shared immutable StyleBoxFlat instances once.
static func _ensure_shared_styles() -> void:
	if _panel_default_box != null:
		return
	_panel_default_box = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 8, 6
	)
	_panel_bt_box = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.STATUS_WARN, 4, 8, 6
	)


## Builds internal card widgets once on initial setup.
func _ensure_ui_built() -> void:
	if _drag_handle != null:
		return

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 4)
	top_row.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(top_row)

	_drag_handle = Label.new()
	_drag_handle.text = "⠿"
	_drag_handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
	top_row.add_child(_drag_handle)

	_lock_btn = Button.new()
	_lock_btn.toggle_mode = true
	_lock_btn.add_theme_font_size_override(&"font_size", 11)
	_lock_btn.toggled.connect(func(pressed: bool) -> void:
		lock_toggled.emit(card_uid, pressed)
	)
	top_row.add_child(_lock_btn)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_PASS
	top_row.add_child(spacer)

	_lib_btn = Button.new()
	_lib_btn.add_theme_font_size_override(&"font_size", 11)
	_lib_btn.pressed.connect(func() -> void:
		if primary_beat_id > 0:
			inspect_requested.emit(primary_beat_id)
	)
	top_row.add_child(_lib_btn)

	_remove_btn = Button.new()
	_remove_btn.text = "✕"
	_remove_btn.add_theme_font_size_override(&"font_size", 11)
	_remove_btn.pressed.connect(func() -> void: remove_requested.emit(card_uid))
	top_row.add_child(_remove_btn)

	_beats_label = Label.new()
	_beats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_beats_label.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(_beats_label)

	_notes_label = Label.new()
	_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes_label.max_lines_visible = 2
	_notes_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_notes_label.add_theme_font_size_override(&"font_size", 11)
	vbox.add_child(_notes_label)


## Extracts integer beat IDs (`1..55`) from `card_data`.
func _extract_beat_ids(card_data: Dictionary) -> Array[int]:
	var ids: Array[int] = []
	var arr_var: Variant = card_data.get("beat_ids")
	if arr_var is Array:
		var arr: Array = arr_var
		for item_var: Variant in arr:
			var b_id: int = int(item_var)
			if b_id >= 1 and b_id <= 55 and not ids.has(b_id):
				ids.append(b_id)
	return ids
