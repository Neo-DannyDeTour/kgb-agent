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

## Emitted when multiple selected matrix cells are dropped onto this bank card.
signal multi_cells_dropped(from_coords: Array[String])

## Emitted when the user commits inline edits to this bank card's title or synopsis.
signal inline_edited(uid: String, new_title: String, new_synopsis: String)

## Shared card color helper preload.
const BeatCardColorsCls = preload("res://scripts/ui/beat_card_colors.gd")

## Drag payload identifier for a Beat Bank card.
const DRAG_TYPE_BANK: String = "kgb_bank_card"

## Drag payload identifier for a Matrix cell.
const DRAG_TYPE_CELL: String = "kgb_matrix_cell"

## Drag payload identifier for a multi-selected group of Matrix cells.
const DRAG_TYPE_MULTI: String = "kgb_matrix_multi"
## BeatMatrixCell preload for shared keyboard pick-up/place payload state.
const BeatMatrixCellCls = preload("res://scripts/ui/beat_matrix_cell.gd")
## Propp archetype links preload for immutable framework_meta badge formatting.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
## Shared focus lifecycle helper preload.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
## Shared immutable StyleBoxFlat resources across all BeatBankCard instances.
static var _panel_default_box: StyleBoxFlat = null
static var _panel_bt_box: StyleBoxFlat = null

## Unique card identifier inside the project's beat bank.
var card_uid: String = ""

## Primary KGB beat ID (`0` if custom-only).
var primary_beat_id: int = 0

## Backing card dictionary (`{uid, beat_ids, synopsis, notes, locked, custom_title, color_tag}`).
var _card_data: Dictionary = {}

## True while inline title/synopsis editors are active.
var _editing_inline: bool = false

## Tracks left-click press to distinguish plain click from drag initiation.
var _press_pending: bool = false
var _press_pos: Vector2 = Vector2.ZERO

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

## Immutable framework metadata badge label.
var _fw_badge_label: Label = null

## Optional synopsis preview label.
var _notes_label: Label = null

## Inline custom title editor.
var _title_edit: LineEdit = null

## Inline synopsis editor.
var _synopsis_edit: TextEdit = null


## Disables per-frame processing and configures mouse/keyboard handling for drag-and-drop.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(_apply_panel_style)
	focus_exited.connect(_apply_panel_style)


## Handles click-vs-drag inline edit, F2/E edit, M/Enter pickup, and Escape cancel.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if (
				not _editing_inline
				and not mb.shift_pressed
				and not mb.ctrl_pressed
				and not mb.alt_pressed
				and not mb.meta_pressed
			):
				_press_pending = true
				_press_pos = mb.position
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _press_pending and not _editing_inline:
				_press_pending = false
				if (
					_press_pos.distance_to(mb.position) < 8.0
					and not mb.shift_pressed
					and not mb.ctrl_pressed
					and not mb.alt_pressed
					and not mb.meta_pressed
				):
					var focus_syn: bool = (
						_notes_label != null and _notes_label.visible
						and mb.position.y >= _notes_label.global_position.y - global_position.y
					)
					begin_inline_edit(focus_syn)
					accept_event()
		return
	if not (event is InputEventKey) or not has_focus():
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if (key_ev.keycode == KEY_F2 or key_ev.keycode == KEY_E) and not key_ev.shift_pressed:
		if not _editing_inline:
			begin_inline_edit(false)
			accept_event()
	elif key_ev.keycode == KEY_DELETE and not key_ev.shift_pressed:
		if not _editing_inline and not card_uid.is_empty():
			remove_requested.emit(card_uid)
			accept_event()
	elif key_ev.keycode == KEY_M or key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER:
		_handle_pickup_or_return()
		accept_event()
	elif key_ev.keycode == KEY_ESCAPE and BeatMatrixCellCls.has_kb_drag_payload():
		BeatMatrixCellCls.clear_kb_drag_payload()
		_apply_panel_style()
		accept_event()


## Returns drag payload when dragging this bank card onto the Act Matrix.
func _get_drag_data(_at_position: Vector2) -> Variant:
	_press_pending = false
	var preview: PanelContainer = PanelContainer.new()
	var lbl: Label = Label.new()
	lbl.text = _beats_label.text if _beats_label != null else card_uid
	preview.add_child(lbl)
	set_drag_preview(preview)
	return {"type": DRAG_TYPE_BANK, "uid": card_uid}


## Accepts dropped single or multi-selected matrix cells so dropping anywhere returns them.
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	if dtype == DRAG_TYPE_CELL:
		return not str(d.get("from_coord", "")).is_empty()
	if dtype == DRAG_TYPE_MULTI:
		var coords_var: Variant = d.get("from_coords")
		return coords_var is Array and not (coords_var as Array).is_empty()
	return false


## Emits return-to-bank signals when single or multi-selected matrix cells drop onto this card.
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	if dtype == DRAG_TYPE_CELL:
		var from_coord: String = str(d.get("from_coord", ""))
		if not from_coord.is_empty():
			matrix_cell_dropped.emit(from_coord)
	elif dtype == DRAG_TYPE_MULTI:
		var out: Array[String] = []
		var raw_var: Variant = d.get("from_coords")
		if raw_var is Array:
			for item: Variant in raw_var as Array:
				var s: String = str(item).strip_edges()
				if not s.is_empty():
					out.append(s)
		if not out.is_empty():
			multi_cells_dropped.emit(out)


## Populates card controls from `card_data`.
func setup(card_data: Dictionary) -> void:
	_card_data = card_data.duplicate(true)
	card_uid = str(_card_data.get("uid", ""))
	_editing_inline = false
	_press_pending = false
	_ensure_ui_built()

	var is_locked: bool = bool(_card_data.get("locked", false))
	_lock_btn.set_pressed_no_signal(is_locked)
	_lock_btn.text = "🔒" if is_locked else "🔓"

	var beat_ids: Array[int] = _extract_beat_ids(_card_data)
	primary_beat_id = beat_ids[0] if not beat_ids.is_empty() else 0
	_lib_btn.text = Loc.t("lib_btn")
	_lib_btn.visible = (primary_beat_id > 0)
	if not card_uid.is_empty():
		FocusLifecycleCls.tag_list_control(self, card_uid, "card")
		FocusLifecycleCls.tag_list_control(_lock_btn, card_uid, "lock")
		FocusLifecycleCls.tag_list_control(_lib_btn, card_uid, "lib")
		FocusLifecycleCls.tag_list_control(_remove_btn, card_uid, "remove")
	tooltip_text = Loc.t("inline_edit_tip")

	var parts: Array[String] = []
	var custom_title: String = str(_card_data.get("custom_title", "")).strip_edges()
	if not custom_title.is_empty():
		parts.append(custom_title)
	for b_id: int in beat_ids:
		parts.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
	_beats_label.text = " + ".join(parts) if not parts.is_empty() else card_uid
	_beats_label.visible = true
	var badge_txt: String = ProppArchetypeLinksCls.format_framework_badge(
		_card_data.get("framework_meta"), DataStore.language
	)
	_fw_badge_label.visible = not badge_txt.is_empty()
	_fw_badge_label.text = badge_txt

	var synopsis: String = BeatCardColorsCls.get_cell_synopsis(_card_data).strip_edges()
	_notes_label.visible = not synopsis.is_empty()
	_notes_label.text = synopsis
	_title_edit.visible = false
	_synopsis_edit.visible = false

	_apply_panel_style()


## Public wrapper refreshing panel styling for current focus and pickup state.
func refresh_panel_style() -> void:
	_apply_panel_style()


## Applies panel border styling for default, focused, backtracking, or picked-up state.
func _apply_panel_style() -> void:
	var beat_ids: Array[int] = _extract_beat_ids(_card_data)
	var picked: bool = _is_kb_pickup_source()
	var focused: bool = has_focus()
	var is_bt: bool = beat_ids.has(31)
	if not picked and not focused:
		_ensure_shared_styles()
		add_theme_stylebox_override(&"panel", _panel_bt_box if is_bt else _panel_default_box)
		return
	var border_col: Color = ThemeBuilder.STATUS_WARN if picked else ThemeBuilder.ACCENT
	var box: StyleBoxFlat = ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, border_col, 4, 8, 6)
	box.border_width_left = 2
	box.border_width_top = 2
	box.border_width_right = 2
	box.border_width_bottom = 2
	add_theme_stylebox_override(&"panel", box)


## Returns true if this bank card is currently picked up for keyboard placement.
func _is_kb_pickup_source() -> bool:
	var payload: Dictionary = BeatMatrixCellCls.get_kb_drag_payload()
	return (
		str(payload.get("type", "")) == DRAG_TYPE_BANK
		and str(payload.get("uid", "")) == card_uid
	)


## Activates inline editing of this bank card's `custom_title` and `synopsis`.
func begin_inline_edit(focus_synopsis: bool = false) -> void:
	if _editing_inline:
		return
	_ensure_ui_built()
	_editing_inline = true
	_title_edit.text = str(_card_data.get("custom_title", ""))
	_title_edit.placeholder_text = Loc.t("custom_title_ph")
	_synopsis_edit.text = BeatCardColorsCls.get_cell_synopsis(_card_data)
	_synopsis_edit.placeholder_text = Loc.t("synopsis_ph")
	_beats_label.visible = false
	_notes_label.visible = false
	_title_edit.visible = true
	_synopsis_edit.visible = true
	if focus_synopsis:
		_synopsis_edit.grab_focus()
	else:
		_title_edit.grab_focus()
		_title_edit.select_all()


## Commits active inline edits and emits [signal inline_edited] if anything changed.
func commit_inline_edit() -> void:
	if not _editing_inline:
		return
	_editing_inline = false
	var new_title: String = _title_edit.text.strip_edges()
	var new_syn: String = _synopsis_edit.text.strip_edges()
	var old_title: String = str(_card_data.get("custom_title", "")).strip_edges()
	var old_syn: String = BeatCardColorsCls.get_cell_synopsis(_card_data).strip_edges()
	_title_edit.visible = false
	_synopsis_edit.visible = false
	_beats_label.visible = true
	_notes_label.visible = not old_syn.is_empty()
	if is_inside_tree():
		grab_focus()
	if new_title != old_title or new_syn != old_syn:
		inline_edited.emit(card_uid, new_title, new_syn)


## Cancels active inline edits and restores read-only labels without saving.
func cancel_inline_edit() -> void:
	if not _editing_inline:
		return
	_editing_inline = false
	_title_edit.visible = false
	_synopsis_edit.visible = false
	_beats_label.visible = true
	_notes_label.visible = not BeatCardColorsCls.get_cell_synopsis(_card_data).strip_edges().is_empty()
	if is_inside_tree():
		grab_focus()


## Returns a carried matrix cell to the bank, or picks up / cancels this bank card.
func _handle_pickup_or_return() -> void:
	var payload: Dictionary = BeatMatrixCellCls.get_kb_drag_payload()
	if _can_drop_data(Vector2.ZERO, payload):
		BeatMatrixCellCls.clear_kb_drag_payload()
		_drop_data(Vector2.ZERO, payload)
		return
	if _is_kb_pickup_source():
		BeatMatrixCellCls.clear_kb_drag_payload()
		_apply_panel_style()
		return
	BeatMatrixCellCls.set_kb_drag_payload({"type": DRAG_TYPE_BANK, "uid": card_uid})
	_apply_panel_style()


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
	_drag_handle.mouse_filter = Control.MOUSE_FILTER_PASS
	_drag_handle.mouse_default_cursor_shape = Control.CURSOR_DRAG
	top_row.add_child(_drag_handle)

	_lock_btn = Button.new()
	_lock_btn.toggle_mode = true
	_lock_btn.add_theme_font_size_override(&"font_size", 12)
	_lock_btn.toggled.connect(func(pressed: bool) -> void:
		lock_toggled.emit(card_uid, pressed)
	)
	top_row.add_child(_lock_btn)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_PASS
	top_row.add_child(spacer)

	_lib_btn = Button.new()
	_lib_btn.add_theme_font_size_override(&"font_size", 12)
	_lib_btn.pressed.connect(func() -> void:
		if primary_beat_id > 0:
			inspect_requested.emit(primary_beat_id)
	)
	top_row.add_child(_lib_btn)

	_remove_btn = Button.new()
	_remove_btn.text = "✕"
	_remove_btn.add_theme_font_size_override(&"font_size", 12)
	_remove_btn.pressed.connect(func() -> void: remove_requested.emit(card_uid))
	top_row.add_child(_remove_btn)

	_fw_badge_label = Label.new()
	_fw_badge_label.visible = false
	_fw_badge_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_fw_badge_label.add_theme_color_override(&"font_color", Color(0.75, 0.58, 0.98, 1.0))
	_fw_badge_label.add_theme_font_size_override(&"font_size", 10)
	vbox.add_child(_fw_badge_label)

	_beats_label = Label.new()
	_beats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_beats_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_beats_label.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(_beats_label)

	_notes_label = Label.new()
	_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes_label.max_lines_visible = 2
	_notes_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_notes_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_notes_label.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(_notes_label)

	_title_edit = LineEdit.new()
	_title_edit.visible = false
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.add_theme_font_size_override(&"font_size", 12)
	_title_edit.text_submitted.connect(func(_t: String) -> void: commit_inline_edit())
	_title_edit.focus_exited.connect(_on_inline_focus_exited)
	_title_edit.gui_input.connect(_on_title_edit_gui_input)
	vbox.add_child(_title_edit)

	_synopsis_edit = TextEdit.new()
	_synopsis_edit.visible = false
	_synopsis_edit.custom_minimum_size = Vector2(0, 48)
	_synopsis_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_synopsis_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_synopsis_edit.add_theme_font_size_override(&"font_size", 11)
	_synopsis_edit.focus_exited.connect(_on_inline_focus_exited)
	_synopsis_edit.gui_input.connect(_on_synopsis_edit_gui_input)
	vbox.add_child(_synopsis_edit)


## Commits inline edits once focus leaves both inline text fields.
func _on_inline_focus_exited() -> void:
	call_deferred(&"_check_inline_focus_lost")


## Deferred focus check allowing Tab navigation between title and synopsis editors.
func _check_inline_focus_lost() -> void:
	if not _editing_inline:
		return
	if not _title_edit.has_focus() and not _synopsis_edit.has_focus():
		commit_inline_edit()


## Cancels inline editing when Escape is pressed in the title editor.
func _on_title_edit_gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event
		if kev.pressed and not kev.echo and kev.keycode == KEY_ESCAPE:
			cancel_inline_edit()
			_title_edit.accept_event()


## Commits on Enter (without Shift) and cancels on Escape inside the synopsis editor.
func _on_synopsis_edit_gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event
		if kev.pressed and not kev.echo:
			if kev.keycode == KEY_ESCAPE:
				cancel_inline_edit()
				_synopsis_edit.accept_event()
			elif (kev.keycode == KEY_ENTER or kev.keycode == KEY_KP_ENTER) and not kev.shift_pressed:
				commit_inline_edit()
				_synopsis_edit.accept_event()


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
