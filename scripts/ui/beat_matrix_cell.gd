# gdlint: ignore = max-file-lines
## Single matrix cell in Beat Studio Stage 1 supporting custom beats, KGB tags, and drag-drop.
class_name BeatMatrixCell
extends PanelContainer

## Emitted when the user clicks an empty cell or Edit button on a filled cell.
signal edit_requested(coord_key: String)

## Emitted when the user clears a filled cell.
signal clear_requested(coord_key: String)

## Emitted when the user toggles the SEQ lock state on a filled cell.
signal lock_toggled(coord_key: String, locked: bool)

## Emitted when the user inspects this cell's primary KGB beat in the 55 Beats Library.
signal inspect_requested(beat_id: int)

## Emitted when the user clicks Open in Script on a filled cell.
signal script_requested(coord_key: String)

## Emitted when a card from the Saved Generated Beats Bank is dropped onto this cell.
signal bank_card_dropped(uid: String, target_coord: String)

## Emitted when another matrix cell is dragged and dropped onto this cell.
signal cell_moved_or_swapped(from_coord: String, to_coord: String)

## Emitted when the user deletes an empty slot via its crimson `✕` button.
signal delete_slot_requested(coord_key: String)

## Emitted on Shift+Left-Click or Ctrl/Cmd+Left-Click for multi-cell selection.
signal cell_clicked(coord_key: String, shift_held: bool, ctrl_held: bool)

## Emitted when multiple selected cells are dragged and insert-dropped onto this cell.
signal multi_cells_dropped(from_coords: Array[String], to_coord: String)

## Emitted when the user commits inline edits to this cell's title or synopsis.
signal inline_edited(coord_key: String, new_title: String, new_synopsis: String)

## Emitted when the user selects a color tag for this cell.
signal color_tag_changed(coord_key: String, color_tag: String)

## Drag payload identifier for a Beat Bank card.
const DRAG_TYPE_BANK: String = "kgb_bank_card"

## Drag payload identifier for a Matrix cell.
const DRAG_TYPE_CELL: String = "kgb_matrix_cell"

## Drag payload identifier for a multi-selected group of Matrix cells.
const DRAG_TYPE_MULTI: String = "kgb_matrix_multi"

## BeatMatrixOps preload for per-Act slot count iteration.
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Entity registry helper preload for resolving beat entity tags.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## ScreenplayModel preload for extracting explicit outgoing cell links.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
## Shared card color helper preload.
const BeatCardColorsCls = preload("res://scripts/ui/beat_card_colors.gd")

## Shared focus lifecycle helper preload for keyed matrix focus restoration.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Shortcut helper preload for cross-platform Ctrl/Cmd modifier checks.
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Highlight border color for multi-selected cells (bright cyan).
const SELECT_BORDER_COLOR: Color = Color(0.22, 0.78, 0.96, 1.0)

## Highlight background color for multi-selected cells (`#14263B`).
const SELECT_BG_COLOR: Color = Color(0.078431, 0.149020, 0.231373, 1.0)

## Shared immutable StyleBoxFlat and FontVariation resources across all BeatMatrixCell instances.
static var _clear_normal_box: StyleBoxFlat = null
static var _clear_hover_box: StyleBoxFlat = null
static var _clear_pressed_box: StyleBoxFlat = null
static var _clear_bold_font: FontVariation = null
static var _panel_selected_box: StyleBoxFlat = null
static var _panel_empty_box: StyleBoxFlat = null
static var _panel_filled_box: StyleBoxFlat = null
static var _panel_bt_box: StyleBoxFlat = null

## Highlight border & left-edge insertion bar color during drag hover.
const DROP_BORDER_COLOR: Color = Color(0.22, 0.92, 0.78, 1.0)

## Highlight background color during drag hover.
const DROP_BG_COLOR: Color = Color(0.10, 0.22, 0.24, 1.0)

## Shared keyboard pick-up/place payload matching drag-and-drop dictionary format.
static var _kb_drag_payload: Dictionary = {}

## Optional static callback invoked with `(old_payload, new_payload)` on pickup changes.
static var _kb_drag_payload_listener: Callable = Callable()

## Canonical coordinate key (`a{act}_r{row}_c{col}`).
var coord_key: String = ""

## Zero-based act, row, and column indices.
var act_index: int = 0
var row_index: int = 0
var col_index: int = 0

## True when this cell currently holds custom text, beat IDs, or notes.
var is_filled: bool = false

## True when this cell contains Beat #31 (Backtracking).
var has_backtracking: bool = false

## Primary KGB beat ID for library inspection (`0` if custom-only).
var primary_beat_id: int = 0

## True when this empty slot can be deleted (Act has > 1 slot).
var can_delete_slot: bool = false

## Optional callback returning currently selected matrix coordinate keys.
var selected_coords_getter: Callable = Callable()

## True while a valid drag payload hovers over this cell.
var is_drag_hovered: bool = false

## Raw cell dictionary backing this widget.
var _cell_data: Dictionary = {}

## Cached beat IDs for re-applying styles on hover transitions.
var _cached_beat_ids: Array[int] = []

## True when this cell is part of the active multi-selection.
var _is_selected: bool = false

## True when this empty slot can be deleted (Act has > 1 slot).
var _can_delete_slot: bool = false

## True while inline title/synopsis editors are visible.
var _editing_inline: bool = false

## Tracks plain left-click press to distinguish click from drag start.
var _press_pending: bool = false
var _press_pos: Vector2 = Vector2.ZERO

## Left-edge insertion bar shown while a valid drag hovers over this cell.
var _drop_bar: ColorRect = null
## Header coordinate badge label (`A1 R1C1`).
var _coord_label: Label = null

## Subtle amber sequence code badge (`SEQ. 0100`).
var _seq_label: Label = null

## Compact branching badge (`↗ 2`) shown when a cell has explicit outgoing links.
var _links_badge_label: Label = null

## Compact color tag menu button on filled cells.
var _color_btn: MenuButton = null

## Edit button on filled cells.
var _edit_btn: Button = null

## Lock toggle button on filled cells protecting `seq_code` from renumbering.
var _lock_btn: Button = null

## Library inspect button on cells containing KGB beats.
var _lib_btn: Button = null

## Open in Script button on filled cells.
var _script_btn: Button = null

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

## Card synopsis preview label.
var _notes_label: Label = null

## Resolved entity tags preview label and immutable framework badge label.
var _entity_tags_label: Label = null
var _fw_badge_label: Label = null

## Inline custom title editor.
var _title_edit: LineEdit = null

## Inline synopsis editor.
var _synopsis_edit: TextEdit = null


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


## Clears drag-hover insertion feedback when mouse exits or any drag ends.
func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT or what == NOTIFICATION_DRAG_END:
		if is_drag_hovered:
			_set_drag_hovered(false)


## Handles Shift/Ctrl/Cmd multi-selection, plain-click inline editing, and keyboard controls.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var primary_mod: bool = ShortcutHelperCls.is_primary_mod_event(mb)
			if mb.shift_pressed or primary_mod:
				cell_clicked.emit(coord_key, mb.shift_pressed, primary_mod)
				accept_event()
				return
			if is_filled and not _editing_inline:
				_press_pending = true
				_press_pos = mb.position
		elif mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			if _press_pending and is_filled and not _editing_inline:
				_press_pending = false
				var primary_mod: bool = ShortcutHelperCls.is_primary_mod_event(mb)
				if (
					_press_pos.distance_to(mb.position) < 8.0
					and not mb.shift_pressed
					and not primary_mod
				):
					var focus_syn: bool = (
						_notes_label != null and _notes_label.visible
						and mb.position.y >= _notes_label.global_position.y - global_position.y
					)
					begin_inline_edit(focus_syn)
					accept_event()
	elif event is InputEventKey:
		_handle_key_input(event)


## Returns the active keyboard pick-up payload dictionary (empty when none).
static func get_kb_drag_payload() -> Dictionary:
	return _kb_drag_payload


## Registers a listener notified with `(old_payload, new_payload)` on pickup changes.
static func set_kb_drag_payload_listener(listener: Callable) -> void:
	_kb_drag_payload_listener = listener


## Clears the pickup listener unconditionally or only when it matches `listener`.
static func clear_kb_drag_payload_listener(listener: Callable = Callable()) -> void:
	if not listener.is_valid() or _kb_drag_payload_listener == listener:
		_kb_drag_payload_listener = Callable()


## Stores the active keyboard pick-up payload dictionary and notifies any listener.
static func set_kb_drag_payload(payload: Dictionary) -> void:
	var prev_payload: Dictionary = _kb_drag_payload.duplicate(true)
	_kb_drag_payload = payload.duplicate(true)
	if _kb_drag_payload_listener.is_valid():
		_kb_drag_payload_listener.call(prev_payload, _kb_drag_payload.duplicate(true))


## Clears any active keyboard pick-up payload and notifies any listener.
static func clear_kb_drag_payload() -> void:
	if _kb_drag_payload.is_empty():
		return
	var prev_payload: Dictionary = _kb_drag_payload.duplicate(true)
	_kb_drag_payload = {}
	if _kb_drag_payload_listener.is_valid():
		_kb_drag_payload_listener.call(prev_payload, {})


## Returns true when a keyboard pick-up payload is active.
static func has_kb_drag_payload() -> bool:
	return not _kb_drag_payload.is_empty()


## Returns drag payload when dragging a filled cell or a multi-selected group.
func _get_drag_data(_at_position: Vector2) -> Variant:
	_press_pending = false
	if not is_filled:
		return null
	if _is_selected and selected_coords_getter.is_valid():
		var raw_var: Variant = selected_coords_getter.call()
		var coords: Array[String] = _to_string_array(raw_var)
		if coords.size() > 1:
			var multi_preview: PanelContainer = PanelContainer.new()
			var multi_lbl: Label = Label.new()
			multi_lbl.text = Loc.t("matrix_multi_drag_fmt") % coords.size()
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
	var ok: bool = _is_valid_drop_payload(data)
	_set_drag_hovered(ok)
	return ok


## Handles drop of a Bank card, Matrix cell, or multi-cell selection onto this cell.
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_set_drag_hovered(false)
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
	p_can_delete_slot: bool = false,
	entity_map: Dictionary = {}
) -> void:
	act_index = act_idx
	row_index = row_idx
	col_index = col_idx
	coord_key = "a%d_r%d_c%d" % [act_idx, row_idx, col_idx]
	_cell_data = cell_data.duplicate(true)
	_is_selected = is_selected
	can_delete_slot = p_can_delete_slot
	_can_delete_slot = p_can_delete_slot
	_editing_inline = false
	_press_pending = false
	is_drag_hovered = false
	_ensure_ui_built()

	var custom_title: String = str(_cell_data.get("custom_title", "")).strip_edges()
	var synopsis: String = BeatCardColorsCls.get_cell_synopsis(_cell_data).strip_edges()
	var beat_ids: Array[int] = extract_beat_ids(_cell_data)
	_cached_beat_ids = beat_ids
	primary_beat_id = beat_ids[0] if not beat_ids.is_empty() else 0
	is_filled = (
		not custom_title.is_empty()
		or not beat_ids.is_empty()
		or not synopsis.is_empty()
	)
	has_backtracking = beat_ids.has(31)

	var is_locked: bool = bool(_cell_data.get("locked", false))
	_coord_label.text = "A%d R%dC%d" % [act_idx + 1, row_idx + 1, col_idx + 1]
	var seq_code: String = str(_cell_data.get("seq_code", "")).strip_edges()
	var seq_prefix: String = "🔒 SEQ. " if is_locked else "SEQ. "
	_seq_label.text = "%s%s" % [seq_prefix, seq_code] if not seq_code.is_empty() else ""
	_seq_label.visible = is_filled and not seq_code.is_empty()
	var link_count: int = ScreenplayModelCls.extract_cell_links(_cell_data).size()
	_links_badge_label.text = "↗ %d" % link_count if link_count > 0 else ""
	_links_badge_label.tooltip_text = (
		Loc.t("outgoing_links_badge_tip_fmt") % link_count if link_count > 0 else ""
	)
	_links_badge_label.visible = is_filled and link_count > 0
	_empty_btn.text = Loc.t("click_or_drop_beat")
	_edit_btn.text = Loc.t("edit_btn")
	_lib_btn.text = Loc.t("lib_btn")
	_script_btn.text = Loc.t("cell_script_btn")
	_script_btn.tooltip_text = Loc.t("open_in_script_tip")
	_color_btn.tooltip_text = Loc.t("color_tag_tip")
	BeatCardColorsCls.populate_color_popup(_color_btn.get_popup())
	var color_tag: String = BeatCardColorsCls.normalize_tag(_cell_data.get("color_tag", ""))
	var dot_col: Color = BeatCardColorsCls.get_border_color(color_tag, ThemeBuilder.TEXT_MUTED)
	_color_btn.add_theme_color_override(&"font_color", dot_col)
	_color_btn.add_theme_color_override(&"font_hover_color", dot_col)
	_lock_btn.set_pressed_no_signal(is_locked)
	_lock_btn.text = "🔒" if is_locked else "🔓"
	_lock_btn.tooltip_text = Loc.t("beat_unlock_tip") if is_locked else Loc.t("beat_lock_tip")

	_empty_btn.visible = not is_filled
	_filled_vbox.visible = is_filled
	_color_btn.visible = is_filled
	_lock_btn.visible = is_filled
	_edit_btn.visible = is_filled
	_lib_btn.visible = is_filled and primary_beat_id > 0
	_script_btn.visible = is_filled
	_clear_btn.visible = is_filled or can_delete_slot
	FocusLifecycleCls.tag_list_control(self, coord_key, "card")
	FocusLifecycleCls.tag_list_control(_color_btn, coord_key, "color")
	FocusLifecycleCls.tag_list_control(_lock_btn, coord_key, "lock")
	FocusLifecycleCls.tag_list_control(_empty_btn, coord_key, "empty")
	FocusLifecycleCls.tag_list_control(_edit_btn, coord_key, "edit")
	FocusLifecycleCls.tag_list_control(_lib_btn, coord_key, "lib")
	FocusLifecycleCls.tag_list_control(_script_btn, coord_key, "script")
	FocusLifecycleCls.tag_list_control(_clear_btn, coord_key, "clear")
	_clear_btn.tooltip_text = (
		Loc.t("delete_empty_slot_tip") if (not is_filled and can_delete_slot) else ""
	)
	tooltip_text = Loc.t("inline_edit_tip") if is_filled else ""
	_title_edit.visible = false
	_synopsis_edit.visible = false
	_title_label.visible = true

	_apply_panel_style()
	if not is_filled:
		return

	var ds: Node = _get_data_store()
	var kgb_tags: Array[String] = []
	for b_id: int in beat_ids:
		var bt: String = str(ds.call(&"get_beat_title", b_id)) if ds != null else ("#%d" % b_id)
		kgb_tags.append("#%d %s" % [b_id, bt])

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
		_title_label.text = synopsis
		_chips_label.visible = false

	_notes_label.visible = not synopsis.is_empty() and (
		not custom_title.is_empty() or not kgb_tags.is_empty()
	)
	_notes_label.text = synopsis
	var resolved: Dictionary = EntityRegistryCls.resolve_entity_tags(
		entity_map, _cell_data.get("entity_tags")
	)
	var ent_names_var: Variant = resolved.get("entity_names")
	var ent_names: Array[String] = _to_string_array(ent_names_var)
	_entity_tags_label.visible = not ent_names.is_empty()
	_entity_tags_label.text = " • ".join(ent_names) if not ent_names.is_empty() else ""
	var fw_lang: String = str(ds.get(&"language")) if ds != null else "en"
	var badge_txt: String = ProppArchetypeLinksCls.format_framework_badge(
		_cell_data.get("framework_meta"), fw_lang
	)
	_fw_badge_label.visible = not badge_txt.is_empty()
	_fw_badge_label.text = badge_txt


## Updates selection highlight state without rebuilding controls or deep-copying `_cell_data`.
func set_selected(selected: bool) -> void:
	if _is_selected == selected:
		return
	_is_selected = selected
	if _coord_label != null:
		_apply_panel_style(_cached_beat_ids)


## Activates inline editing of `custom_title` and `synopsis` on a filled card.
func begin_inline_edit(focus_synopsis: bool = false) -> void:
	if not is_filled or _editing_inline:
		return
	_ensure_ui_built()
	_editing_inline = true
	_title_edit.text = str(_cell_data.get("custom_title", ""))
	var ds_edit: Node = _get_data_store()
	var edit_bt: String = (
		str(ds_edit.call(&"get_beat_title", primary_beat_id))
		if ds_edit != null else ("#%d" % primary_beat_id)
	)
	_title_edit.placeholder_text = (
		"#%d %s" % [primary_beat_id, edit_bt]
		if primary_beat_id > 0 else Loc.t("custom_title_ph")
	)
	_synopsis_edit.text = BeatCardColorsCls.get_cell_synopsis(_cell_data)
	_synopsis_edit.placeholder_text = Loc.t("synopsis_ph")
	_title_label.visible = false
	_notes_label.visible = false
	_title_edit.visible = true
	_synopsis_edit.visible = true
	if focus_synopsis:
		_synopsis_edit.grab_focus()
	else:
		_title_edit.grab_focus()
		_title_edit.select_all()


## Commits active inline edits and emits [signal inline_edited] when values changed.
func commit_inline_edit() -> void:
	if not _editing_inline:
		return
	_editing_inline = false
	var new_title: String = _title_edit.text.strip_edges()
	var new_syn: String = _synopsis_edit.text.strip_edges()
	var old_title: String = str(_cell_data.get("custom_title", "")).strip_edges()
	var old_syn: String = BeatCardColorsCls.get_cell_synopsis(_cell_data).strip_edges()
	_title_edit.visible = false
	_synopsis_edit.visible = false
	_title_label.visible = true
	_notes_label.visible = not old_syn.is_empty() and (
		not old_title.is_empty() or primary_beat_id > 0
	)
	if is_inside_tree():
		grab_focus()
	if new_title != old_title or new_syn != old_syn:
		inline_edited.emit(coord_key, new_title, new_syn)


## Cancels active inline edits and restores read-only labels without saving.
func cancel_inline_edit() -> void:
	if not _editing_inline:
		return
	_editing_inline = false
	_title_edit.visible = false
	_synopsis_edit.visible = false
	_title_label.visible = true
	var old_title: String = str(_cell_data.get("custom_title", "")).strip_edges()
	var old_syn: String = BeatCardColorsCls.get_cell_synopsis(_cell_data).strip_edges()
	_notes_label.visible = not old_syn.is_empty() and (
		not old_title.is_empty() or primary_beat_id > 0
	)
	if is_inside_tree():
		grab_focus()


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


## Returns true if a matrix cell dictionary has custom title, beat IDs, synopsis, or notes.
static func is_cell_filled_dict(cell: Dictionary) -> bool:
	return (
		not str(cell.get("custom_title", "")).strip_edges().is_empty()
		or not extract_beat_ids(cell).is_empty()
		or not str(cell.get("synopsis", "")).strip_edges().is_empty()
		or not str(cell.get("notes", "")).strip_edges().is_empty()
	)


## Collects placed matrix cells in Act 0..N-1 -> slot order across per-Act slot counts.
static func collect_sequence(matrix: Dictionary) -> Array[Dictionary]:
	var seq: Array[Dictionary] = []
	var act_count: int = clampi(int(matrix.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var cells_var: Variant = matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	var act_counts: Array[int] = BeatMatrixOpsCls.ensure_act_slot_counts(matrix)
	for act_idx: int in range(act_count):
		var slot_count: int = act_counts[act_idx] if act_idx < act_counts.size() else 1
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
			var row_d: Dictionary = {
				"act": act_idx, "row": row_idx, "col": col_idx, "coord": coord_key,
				"beat_uid": str(cell.get("beat_uid", "")).strip_edges(),
				"seq_code": str(cell.get("seq_code", "")).strip_edges(),
				"custom_title": custom_title, "beat_ids": extract_beat_ids(cell),
				"synopsis": BeatCardColorsCls.get_cell_synopsis(cell).strip_edges(),
				"notes": str(cell.get("notes", "")).strip_edges(),
				"color_tag": BeatCardColorsCls.normalize_tag(cell.get("color_tag", "")),
				"locked": bool(cell.get("locked", false)),
				"is_custom": bool(cell.get("is_custom", not custom_title.is_empty())),
				"entity_tags": EntityRegistryCls.normalize_entity_tags(cell.get("entity_tags")),
				"links": ScreenplayModelCls.extract_cell_links(cell)
			}
			ProppArchetypeLinksCls.copy_framework_meta(cell, row_d)
			seq.append(row_d)
	return seq


## Populates an OptionButton with `None` plus all 55 localized KGB beats.
static func populate_slot_option(opt: OptionButton, selected_id: int) -> void:
	opt.clear()
	opt.add_item(Loc.t("none_option"), 0)
	var select_idx: int = 0
	var ds_opt: Node = _get_data_store()
	for beat_id: int in range(1, 56):
		var opt_bt: String = (
			str(ds_opt.call(&"get_beat_title", beat_id)) if ds_opt != null else ("#%d" % beat_id)
		)
		opt.add_item("#%d %s" % [beat_id, opt_bt], beat_id)
		if beat_id == selected_id:
			select_idx = beat_id
	opt.select(select_idx)


## Builds child widgets once on first setup.
func _ensure_ui_built() -> void:
	if _coord_label != null:
		return

	var outer_hbox: HBoxContainer = HBoxContainer.new()
	outer_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer_hbox.add_theme_constant_override(&"separation", 4)
	outer_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(outer_hbox)

	_drop_bar = ColorRect.new()
	_drop_bar.custom_minimum_size = Vector2(4, 0)
	_drop_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drop_bar.color = Color(0.0, 0.0, 0.0, 0.0)
	_drop_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_hbox.add_child(_drop_bar)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 4)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	outer_hbox.add_child(root_vbox)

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
	_coord_label.add_theme_font_size_override(&"font_size", 12)
	badge_row.add_child(_coord_label)

	_seq_label = Label.new()
	_seq_label.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_WARN)
	_seq_label.add_theme_font_size_override(&"font_size", 12)
	_seq_label.visible = false
	badge_row.add_child(_seq_label)

	_links_badge_label = Label.new()
	_links_badge_label.add_theme_color_override(&"font_color", Color(0.38, 0.84, 0.68, 1.0))
	_links_badge_label.add_theme_font_size_override(&"font_size", 11)
	_links_badge_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_links_badge_label.visible = false
	badge_row.add_child(_links_badge_label)

	var compact_normal: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 3, 2
	)
	var compact_hover: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_HOVER, ThemeBuilder.ACCENT, 4, 3, 2
	)
	var compact_pressed: StyleBoxFlat = ThemeBuilder.make_flat_box(
		ThemeBuilder.ACCENT_PRESSED, ThemeBuilder.ACCENT, 4, 3, 2
	)
	_color_btn = MenuButton.new()
	_color_btn.text = "●"
	_color_btn.flat = true
	_color_btn.focus_mode = Control.FOCUS_ALL
	_color_btn.add_theme_font_size_override(&"font_size", 12)
	_color_btn.get_popup().id_pressed.connect(_on_color_popup_id_pressed)
	top_row.add_child(_color_btn)
	_lock_btn = Button.new()
	_lock_btn.toggle_mode = true
	_lock_btn.add_theme_font_size_override(&"font_size", 11)
	_lock_btn.toggled.connect(func(pressed: bool) -> void:
		lock_toggled.emit(coord_key, pressed)
	)
	top_row.add_child(_lock_btn)

	_edit_btn = Button.new()
	_edit_btn.add_theme_font_size_override(&"font_size", 11)
	_edit_btn.add_theme_stylebox_override(&"normal", compact_normal)
	_edit_btn.add_theme_stylebox_override(&"hover", compact_hover)
	_edit_btn.add_theme_stylebox_override(&"pressed", compact_pressed)
	_edit_btn.pressed.connect(func() -> void: edit_requested.emit(coord_key))
	top_row.add_child(_edit_btn)

	_lib_btn = Button.new()
	_lib_btn.add_theme_font_size_override(&"font_size", 11)
	_lib_btn.add_theme_stylebox_override(&"normal", compact_normal)
	_lib_btn.add_theme_stylebox_override(&"hover", compact_hover)
	_lib_btn.add_theme_stylebox_override(&"pressed", compact_pressed)
	_lib_btn.pressed.connect(func() -> void:
		if primary_beat_id > 0:
			inspect_requested.emit(primary_beat_id)
	)
	top_row.add_child(_lib_btn)

	_script_btn = Button.new()
	_script_btn.add_theme_font_size_override(&"font_size", 11)
	_script_btn.add_theme_stylebox_override(&"normal", compact_normal)
	_script_btn.add_theme_stylebox_override(&"hover", compact_hover)
	_script_btn.add_theme_stylebox_override(&"pressed", compact_pressed)
	_script_btn.pressed.connect(func() -> void:
		if is_filled:
			script_requested.emit(coord_key)
	)
	top_row.add_child(_script_btn)

	_ensure_shared_styles()
	_clear_btn = Button.new()
	_clear_btn.text = "✕"
	_clear_btn.add_theme_font_size_override(&"font_size", 11)
	_clear_btn.add_theme_stylebox_override(&"normal", _clear_normal_box)
	_clear_btn.add_theme_stylebox_override(&"hover", _clear_hover_box)
	_clear_btn.add_theme_stylebox_override(&"pressed", _clear_pressed_box)
	_clear_btn.add_theme_stylebox_override(&"focus", ThemeBuilder.make_focus_box(4, 1.0))
	for col_key: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		_clear_btn.add_theme_color_override(col_key, Color.WHITE)
	if _clear_bold_font != null:
		_clear_btn.add_theme_font_override(&"font", _clear_bold_font)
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
	_fw_badge_label = Label.new()
	_fw_badge_label.visible = false
	_fw_badge_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_fw_badge_label.add_theme_color_override(&"font_color", Color(0.75, 0.58, 0.98, 1.0))
	_fw_badge_label.add_theme_font_size_override(&"font_size", 10)
	_filled_vbox.add_child(_fw_badge_label)

	_title_label = Label.new()
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.max_lines_visible = 2
	_title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_title_label.add_theme_font_size_override(&"font_size", 13)
	_filled_vbox.add_child(_title_label)

	_title_edit = LineEdit.new()
	_title_edit.visible = false
	_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_edit.add_theme_font_size_override(&"font_size", 12)
	_title_edit.text_submitted.connect(func(_t: String) -> void: commit_inline_edit())
	_title_edit.focus_exited.connect(_on_inline_focus_exited)
	_title_edit.gui_input.connect(_on_title_edit_gui_input)
	_filled_vbox.add_child(_title_edit)

	_chips_label = Label.new()
	_chips_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chips_label.max_lines_visible = 2
	_chips_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_chips_label.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	_chips_label.add_theme_font_size_override(&"font_size", 12)
	_filled_vbox.add_child(_chips_label)

	_notes_label = Label.new()
	_notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notes_label.max_lines_visible = 3
	_notes_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_notes_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_notes_label.add_theme_font_size_override(&"font_size", 12)
	_filled_vbox.add_child(_notes_label)

	_entity_tags_label = Label.new()
	_entity_tags_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entity_tags_label.max_lines_visible = 1
	_entity_tags_label.add_theme_color_override(&"font_color", Color(0.22, 0.74, 0.97, 1.0))
	_entity_tags_label.add_theme_font_size_override(&"font_size", 10)
	_entity_tags_label.visible = false
	_filled_vbox.add_child(_entity_tags_label)
	_synopsis_edit = TextEdit.new()
	_synopsis_edit.visible = false
	_synopsis_edit.custom_minimum_size = Vector2(0, 48)
	_synopsis_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_synopsis_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_synopsis_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_synopsis_edit.add_theme_font_size_override(&"font_size", 11)
	_synopsis_edit.focus_exited.connect(_on_inline_focus_exited)
	_synopsis_edit.gui_input.connect(_on_synopsis_edit_gui_input)
	_filled_vbox.add_child(_synopsis_edit)


## Lazily initializes shared immutable StyleBoxFlat and FontVariation instances once.
static func _ensure_shared_styles() -> void:
	if _panel_empty_box != null:
		return
	_clear_normal_box = ThemeBuilder.make_flat_box(
		Color(0.72549, 0.109804, 0.109804, 1.0), Color(0.862745, 0.14902, 0.14902, 1.0), 4, 5, 2
	)
	_clear_hover_box = ThemeBuilder.make_flat_box(
		Color(0.937255, 0.266667, 0.266667, 1.0), Color(0.972549, 0.443137, 0.443137, 1.0), 4, 5, 2
	)
	_clear_pressed_box = ThemeBuilder.make_flat_box(
		Color(0.6, 0.105882, 0.105882, 1.0), Color(0.72549, 0.109804, 0.109804, 1.0), 4, 5, 2
	)
	var bold_font: Font = ThemeDB.fallback_font
	if bold_font != null:
		var fv: FontVariation = FontVariation.new()
		fv.base_font = bold_font
		fv.variation_embolden = 0.65
		_clear_bold_font = fv
	var sel_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		SELECT_BG_COLOR, SELECT_BORDER_COLOR, 5, 6, 6
	)
	sel_box.border_width_left = 2
	sel_box.border_width_top = 2
	sel_box.border_width_right = 2
	sel_box.border_width_bottom = 2
	_panel_selected_box = sel_box
	_panel_empty_box = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_BASE, ThemeBuilder.BORDER, 5, 6, 6
	)
	_panel_filled_box = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.ACCENT, 5, 6, 6
	)
	_panel_bt_box = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.STATUS_WARN, 5, 6, 6
	)


## Applies panel fill, border, color tag stripe, focus/pickup, and drag-hover styles.
func _apply_panel_style(beat_ids: Array[int] = []) -> void:
	_ensure_shared_styles()
	if _drop_bar != null:
		_drop_bar.color = DROP_BORDER_COLOR if is_drag_hovered else Color(0.0, 0.0, 0.0, 0.0)
	if is_drag_hovered:
		var drop_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
			DROP_BG_COLOR, DROP_BORDER_COLOR, 5, 6, 6
		)
		drop_box.border_width_left = 3
		drop_box.border_width_top = 2
		drop_box.border_width_right = 2
		drop_box.border_width_bottom = 2
		add_theme_stylebox_override(&"panel", drop_box)
		return
	var color_tag: String = (
		BeatCardColorsCls.normalize_tag(_cell_data.get("color_tag", ""))
		if is_filled
		else ""
	)
	var picked: bool = _is_kb_pickup_source()
	var focused: bool = has_focus()
	if picked or focused:
		var state_border: Color = (
			ThemeBuilder.STATUS_WARN if picked else ThemeBuilder.FOCUS_RING
		)
		var state_bg: Color = ThemeBuilder.BG_BASE
		if _is_selected:
			state_bg = SELECT_BG_COLOR
		elif is_filled:
			state_bg = BeatCardColorsCls.get_bg_color(color_tag, ThemeBuilder.BG_ELEVATED)
		var state_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
			state_bg, state_border, 5, 6, 6
		)
		state_box.border_width_left = 4 if not color_tag.is_empty() else 2
		state_box.border_width_top = 2
		state_box.border_width_right = 2
		state_box.border_width_bottom = 2
		add_theme_stylebox_override(&"panel", state_box)
		return
	if _is_selected:
		add_theme_stylebox_override(&"panel", _panel_selected_box)
		return
	if not is_filled:
		add_theme_stylebox_override(&"panel", _panel_empty_box)
		return
	var default_border: Color = (
		ThemeBuilder.STATUS_WARN if beat_ids.has(31) else ThemeBuilder.ACCENT
	)
	var border_col: Color = BeatCardColorsCls.get_border_color(color_tag, default_border)
	var bg_col: Color = BeatCardColorsCls.get_bg_color(color_tag, ThemeBuilder.BG_ELEVATED)
	var box: StyleBoxFlat = ThemeBuilder.make_flat_box(bg_col, border_col, 5, 6, 6)
	if not color_tag.is_empty():
		box.border_width_left = 4
	add_theme_stylebox_override(&"panel", box)


## Validates whether `data` is a droppable bank card, matrix cell, or multi-cell selection.
func _is_valid_drop_payload(data: Variant) -> bool:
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
		return coords_var is Array and not (coords_var as Array).is_empty()
	return false


## Updates drag-hover state and refreshes panel + left-edge insertion bar visuals.
func _set_drag_hovered(hovered: bool) -> void:
	if is_drag_hovered == hovered:
		return
	is_drag_hovered = hovered
	_apply_panel_style(_cached_beat_ids)


## Emits [signal color_tag_changed] when a color tag is picked from the card popup menu.
func _on_color_popup_id_pressed(id: int) -> void:
	var tag: String = BeatCardColorsCls.tag_from_popup_id(id)
	color_tag_changed.emit(coord_key, tag)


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

## Public wrapper refreshing panel styling for current cell, focus, and pickup state.
func refresh_panel_style() -> void:
	_refresh_panel_style()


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


## Handles Space selection, F2/E edit, M/Enter pick-up or place, Escape cancel, and Delete.
func _handle_key_input(key_ev: InputEventKey) -> void:
	if not key_ev.pressed or key_ev.echo or not has_focus():
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	match key_ev.keycode:
		KEY_SPACE:
			cell_clicked.emit(coord_key, key_ev.shift_pressed, not key_ev.shift_pressed)
			accept_event()
		KEY_F2, KEY_E:
			if is_filled and not _editing_inline and not key_ev.shift_pressed:
				begin_inline_edit(false)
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
			if not key_ev.shift_pressed and not _editing_inline and (is_filled or _can_delete_slot):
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
	elif can_delete_slot:
		delete_slot_requested.emit(coord_key)


## Handles Shift or Ctrl/Cmd+Left-Click on empty button without opening the edit dialog.
func _on_empty_btn_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event
	if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
		var primary_mod: bool = ShortcutHelperCls.is_primary_mod_event(mb)
		if mb.shift_pressed or primary_mod:
			cell_clicked.emit(coord_key, mb.shift_pressed, primary_mod)
			_empty_btn.accept_event()


## Opens slot edit dialog on plain click of an empty cell button.
func _on_empty_btn_pressed() -> void:
	if Input.is_key_pressed(KEY_SHIFT) or ShortcutHelperCls.is_primary_mod_held():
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
		var ds_lbl: Node = _get_data_store()
		var lbl_bt: String = (
			str(ds_lbl.call(&"get_beat_title", primary_beat_id))
			if ds_lbl != null else ("#%d" % primary_beat_id)
		)
		return "#%d %s" % [primary_beat_id, lbl_bt]
	return BeatCardColorsCls.get_cell_synopsis(_cell_data)


## Resolves the `DataStore` autoload without bare identifier dependency for pre-autoload preload.
static func _get_data_store() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null(^"DataStore")
	return null
