## Searchable entity chip picker for BeatSlotDialog saving typed `entity_tags` arrays.
class_name EntityTagPicker
extends VBoxContainer

## Entity registry helper preload.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Shared focus lifecycle helper preload.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Project entities available for selection (`bible["entities"]`).
var _entities: Array = []

## Lookup map `entity_id -> entity Dictionary`.
var _entity_map: Dictionary = {}

## Selected entity IDs bucketed by typed tag key (`character_ids`, `location_ids`, etc.).
var _selected_tags: Dictionary = {}

## Entities currently shown in `_entity_list`.
var _filtered_entities: Array[Dictionary] = []

## True when the full entity catalog dropdown is toggled open.
var _list_expanded: bool = false

## UI controls.
var _header_label: Label = null
var _chips_flow: HFlowContainer = null
var _search_edit: LineEdit = null
var _toggle_btn: Button = null
var _entity_list: ItemList = null


## Builds controls once on enter.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_theme_constant_override(&"separation", 6)
	_selected_tags = EntityRegistryCls.make_empty_entity_tags()
	_build_ui()
	apply_localization()


## Populates available entities and initial cell `entity_tags`.
func setup(entities: Array, raw_entity_tags: Variant) -> void:
	_entities = entities.duplicate(true)
	_entity_map.clear()
	for item_var: Variant in _entities:
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			var eid: String = str(ent.get("id", "")).strip_edges()
			if not eid.is_empty():
				_entity_map[eid] = ent
	_selected_tags = EntityRegistryCls.normalize_entity_tags(raw_entity_tags)
	_list_expanded = false
	if _search_edit != null:
		_search_edit.text = ""
	apply_localization()


## Returns a deep copy of the selected typed `entity_tags` dictionary.
func get_entity_tags() -> Dictionary:
	return EntityRegistryCls.normalize_entity_tags(_selected_tags)


## Applies EN/RU localized labels, placeholders, chips, and picker rows.
func apply_localization() -> void:
	if _header_label == null:
		return
	_header_label.text = Loc.t("entity_tags_lbl")
	_search_edit.placeholder_text = Loc.t("entity_picker_ph")
	_update_toggle_btn_text()
	_rebuild_chips()
	_update_picker_list(_search_edit.text)


## Builds the header, chip strip, search input, browse toggle, and ItemList.
func _build_ui() -> void:
	_header_label = Label.new()
	add_child(_header_label)

	_chips_flow = HFlowContainer.new()
	_chips_flow.add_theme_constant_override(&"h_separation", 6)
	_chips_flow.add_theme_constant_override(&"v_separation", 6)
	add_child(_chips_flow)

	var input_row: HBoxContainer = HBoxContainer.new()
	input_row.add_theme_constant_override(&"separation", 6)
	add_child(input_row)

	_search_edit = LineEdit.new()
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.gui_input.connect(_on_search_gui_input)
	_search_edit.text_changed.connect(_on_search_changed)
	_search_edit.text_submitted.connect(_on_search_submitted)
	input_row.add_child(_search_edit)

	_toggle_btn = Button.new()
	_toggle_btn.pressed.connect(_on_toggle_pressed)
	input_row.add_child(_toggle_btn)

	_entity_list = ItemList.new()
	_entity_list.custom_minimum_size = Vector2(0, 110)
	_entity_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entity_list.visible = false
	_entity_list.item_clicked.connect(_on_list_clicked)
	_entity_list.item_activated.connect(_on_list_activated)
	FocusLifecycleCls.wire_dropdown_list_escape(
		_entity_list, _search_edit, _on_entity_list_escaped
	)
	add_child(_entity_list)


## Updates Browse/Hide toggle button label.
func _update_toggle_btn_text() -> void:
	_toggle_btn.text = (
		Loc.t("hide_list_btn") if _list_expanded else "+ " + Loc.t("entity_browse_btn")
	)


## Rebuilds selected entity pill chips with remove buttons (including dangling ID warning chips).
func _rebuild_chips() -> void:
	if _chips_flow == null:
		return
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_chips_flow)
	for child: Node in _chips_flow.get_children():
		child.queue_free()
	var total: int = 0
	for tag_key: String in EntityRegistryCls.TAG_KEYS:
		var arr_var: Variant = _selected_tags.get(tag_key)
		if not (arr_var is Array):
			continue
		for id_var: Variant in (arr_var as Array):
			var eid: String = str(id_var).strip_edges()
			if eid.is_empty():
				continue
			_chips_flow.add_child(_make_entity_chip(tag_key, eid))
			total += 1
	_chips_flow.visible = (total > 0)
	FocusLifecycleCls.restore_list_focus(_chips_flow, focus_state, _search_edit)


## Creates a single entity pill chip with type-colored border and crimson `✕` remove button.
func _make_entity_chip(tag_key: String, entity_id: String) -> PanelContainer:
	var ent_var: Variant = _entity_map.get(entity_id)
	var is_missing: bool = not (ent_var is Dictionary)
	var border_col: Color = ThemeBuilder.STATUS_ERR
	var chip_text: String = Loc.t("entity_missing_chip_fmt") % entity_id
	if not is_missing:
		var ent: Dictionary = ent_var
		var etype: String = str(ent.get("type", "character"))
		var dname: String = str(ent.get("display_name", entity_id))
		border_col = _type_color(etype)
		chip_text = "[%s] %s" % [Loc.t("entity_type_" + etype), dname]

	var pill: PanelContainer = PanelContainer.new()
	pill.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, border_col, 12, 8, 3)
	)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	pill.add_child(row)

	var lbl: Label = Label.new()
	lbl.text = chip_text
	lbl.add_theme_font_size_override(&"font_size", 12)
	if is_missing:
		lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)
	row.add_child(lbl)

	var rm_btn: Button = Button.new()
	rm_btn.text = "✕"
	rm_btn.add_theme_font_size_override(&"font_size", 11)
	FocusLifecycleCls.tag_list_control(rm_btn, "%s:%s" % [tag_key, entity_id], "remove")
	rm_btn.pressed.connect(_on_remove_chip.bind(tag_key, entity_id))
	row.add_child(rm_btn)
	return pill


## Updates `_entity_list` items matching `raw_query`.
func _update_picker_list(raw_query: String) -> void:
	if _entity_list == null:
		return
	var q: String = raw_query.strip_edges().to_lower()
	_filtered_entities.clear()
	_entity_list.clear()
	for item_var: Variant in _entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if not q.is_empty() and not _entity_matches_query(ent, q):
			continue
		_filtered_entities.append(ent)
		var etype: String = str(ent.get("type", "character"))
		var dname: String = str(ent.get("display_name", ""))
		var slug: String = str(ent.get("slug", ""))
		_entity_list.add_item("[%s] %s (#%s)" % [Loc.t("entity_type_" + etype), dname, slug])
	if not _filtered_entities.is_empty() and not q.is_empty():
		_entity_list.select(0)
	_entity_list.visible = (_list_expanded or not q.is_empty()) and not _entities.is_empty()


## Returns true if `ent` matches lowercase substring `q`.
func _entity_matches_query(ent: Dictionary, q: String) -> bool:
	var hay: String = "%s %s %s" % [
		str(ent.get("display_name", "")),
		str(ent.get("slug", "")),
		str(ent.get("type", ""))
	]
	var aliases_var: Variant = ent.get("aliases")
	if aliases_var is Array:
		for al_var: Variant in (aliases_var as Array):
			hay += " " + str(al_var)
	return hay.to_lower().contains(q)


## Adds an entity to its typed tag array if not already present.
func _add_entity(ent: Dictionary) -> void:
	var eid: String = str(ent.get("id", "")).strip_edges()
	var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
	var tag_key: String = str(EntityRegistryCls.TYPE_TO_TAG_KEY.get(etype, "character_ids"))
	if eid.is_empty():
		return
	var arr_var: Variant = _selected_tags.get(tag_key)
	var arr: Array = arr_var if arr_var is Array else []
	if not arr.has(eid):
		arr.append(eid)
		_selected_tags[tag_key] = arr
		_rebuild_chips()


## Handles Up/Down navigation and Escape collapse from `_search_edit` into `_entity_list`.
func _on_search_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed:
		return
	if key_ev.keycode == KEY_ESCAPE:
		if _entity_list.visible:
			_list_expanded = false
			_entity_list.visible = false
			_update_toggle_btn_text()
			_search_edit.accept_event()
		return
	var is_arrow: bool = key_ev.keycode == KEY_DOWN or key_ev.keycode == KEY_UP
	if not is_arrow or _entity_list.item_count == 0:
		return
	if not _entity_list.visible:
		if key_ev.keycode == KEY_DOWN:
			_entity_list.visible = true
			_entity_list.select(0)
			_entity_list.ensure_current_is_visible()
			_search_edit.accept_event()
		return
	var sel: PackedInt32Array = _entity_list.get_selected_items()
	var cur: int = sel[0] if not sel.is_empty() else -1
	var delta: int = 1 if key_ev.keycode == KEY_DOWN else -1
	var next_idx: int = (
		clampi(cur + delta, 0, _entity_list.item_count - 1)
		if cur >= 0 else (0 if delta > 0 else _entity_list.item_count - 1)
	)
	_entity_list.select(next_idx)
	_entity_list.ensure_current_is_visible()
	_search_edit.accept_event()


## Handles search text changes.
func _on_search_changed(new_text: String) -> void:
	_update_picker_list(new_text)


## Adds the top/selected entity match on Enter.
func _on_search_submitted(_text: String) -> void:
	if _filtered_entities.is_empty():
		return
	var sel: PackedInt32Array = _entity_list.get_selected_items()
	var idx: int = sel[0] if not sel.is_empty() else 0
	if idx >= 0 and idx < _filtered_entities.size():
		_add_entity(_filtered_entities[idx])
		_search_edit.text = ""
		_update_picker_list("")


## Toggles browse list visibility.
func _on_toggle_pressed() -> void:
	_list_expanded = not _list_expanded
	_update_toggle_btn_text()
	_update_picker_list(_search_edit.text)


## Resets browse toggle state after `_entity_list` is collapsed via Escape.
func _on_entity_list_escaped() -> void:
	_list_expanded = false
	_update_toggle_btn_text()


## Adds a clicked entity row.
func _on_list_clicked(index: int, _at_pos: Vector2, mouse_btn: int) -> void:
	if mouse_btn != MOUSE_BUTTON_LEFT:
		return
	if index >= 0 and index < _filtered_entities.size():
		_add_entity(_filtered_entities[index])


## Adds an activated entity row.
func _on_list_activated(index: int) -> void:
	if index >= 0 and index < _filtered_entities.size():
		_add_entity(_filtered_entities[index])


## Removes one entity ID chip from its typed tag array.
func _on_remove_chip(tag_key: String, entity_id: String) -> void:
	var arr_var: Variant = _selected_tags.get(tag_key)
	if arr_var is Array:
		(arr_var as Array).erase(entity_id)
		_rebuild_chips()


## Returns accent color for an entity type chip border.
func _type_color(etype: String) -> Color:
	match etype:
		"location":
			return Color(0.22, 0.74, 0.97, 1.0)
		"item":
			return Color(0.96, 0.72, 0.24, 1.0)
		"enemy":
			return Color(0.95, 0.36, 0.36, 1.0)
		_:
			return Color(0.45, 0.85, 0.56, 1.0)
