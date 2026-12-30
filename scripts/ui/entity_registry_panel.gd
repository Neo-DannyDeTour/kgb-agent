## Collapsible Stage 2 Game Bible Entity Registry panel with CRUD, slug validation, and seeding.
class_name EntityRegistryPanel
extends PanelContainer

## Emitted after entities are added, edited, deleted, or seeded from prose.
signal entities_changed(history_label: String, status_msg: String)

## Entity registry data helper preload.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Shared focus lifecycle helper preload.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Reference to the active V2 project dictionary (mutated in-place on confirmed edits).
var _project: Dictionary = {}

## True when the registry list body is expanded.
var _expanded: bool = true

## Entity ID currently open in the Create/Edit dialog (`""` when creating a new entity).
var _editing_id: String = ""

## True when the user manually edited the slug field during creation.
var _slug_manually_edited: bool = false

## Entity ID currently pending deletion confirmation.
var _pending_delete_id: String = ""

## Collapsible header and action controls.
var _toggle_btn: Button = null
var _add_btn: Button = null
var _seed_btn: Button = null
var _body_vbox: VBoxContainer = null
var _type_filter: OptionButton = null
var _search_edit: LineEdit = null
var _list_vbox: VBoxContainer = null
var _empty_label: Label = null

## Create/Edit modal dialog controls.
var _edit_dialog: ConfirmationDialog = null
var _type_lbl: Label = null
var _type_opt: OptionButton = null
var _name_lbl: Label = null
var _name_edit: LineEdit = null
var _slug_lbl: Label = null
var _slug_edit: LineEdit = null
var _aliases_lbl: Label = null
var _aliases_edit: LineEdit = null
var _summary_lbl: Label = null
var _summary_edit: LineEdit = null
var _err_lbl: Label = null

## Delete confirmation modal controls.
var _del_dialog: ConfirmationDialog = null
var _del_msg_lbl: Label = null
var _del_cleanup_chk: CheckBox = null


## Builds UI layout and dialogs on enter.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 6, 10, 8)
	)
	_build_ui()
	_build_dialogs()
	if not Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.connect(_on_language_changed)
	apply_localization()


## Disconnects global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Refreshes all visible panel and dialog labels on live EN/RU language switches.
func _on_language_changed(_lang_code: String) -> void:
	apply_localization()


## Binds this panel to `project` and refreshes the displayed entity list.
func set_project(project: Dictionary) -> void:
	_project = project
	_refresh_list()


## Instantiates and mounts an [EntityRegistryPanel] inside Stage 2 right after `after_node`.
static func mount_in_stage2(
	stage2_pane: Node,
	after_node: Node,
	on_changed_cb: Callable
) -> PanelContainer:
	var stage2_form: Node = stage2_pane.get_node_or_null(^"Stage2Scroll/Stage2Form")
	if stage2_form == null:
		return null
	var panel: PanelContainer = new()
	panel.name = "EntityRegistryPanel"
	stage2_form.add_child(panel)
	if after_node != null and after_node.get_parent() == stage2_form:
		stage2_form.move_child(panel, after_node.get_index() + 1)
	panel.connect(&"entities_changed", on_changed_cb)
	return panel


## Updates all visible labels, placeholders, and dropdowns to the active EN/RU language.
func apply_localization() -> void:
	if _toggle_btn == null:
		return
	_update_header_text()
	_add_btn.text = Loc.t("entity_add_btn")
	_seed_btn.text = Loc.t("entity_seed_prose_btn")
	_search_edit.placeholder_text = Loc.t("entity_search_ph")
	_empty_label.text = Loc.t("entity_empty_hint")
	_populate_type_filter()
	_populate_dialog_types()
	_type_lbl.text = Loc.t("entity_type_lbl")
	_name_lbl.text = Loc.t("entity_name_lbl")
	_name_edit.placeholder_text = Loc.t("entity_name_ph")
	_slug_lbl.text = Loc.t("entity_slug_lbl")
	_slug_edit.placeholder_text = Loc.t("entity_slug_ph")
	_aliases_lbl.text = Loc.t("entity_aliases_lbl")
	_aliases_edit.placeholder_text = Loc.t("entity_aliases_ph")
	_summary_lbl.text = Loc.t("entity_summary_lbl")
	_summary_edit.placeholder_text = Loc.t("entity_summary_ph")
	if _edit_dialog != null:
		_edit_dialog.title = Loc.t(
			"entity_dialog_add_title" if _editing_id.is_empty() else "entity_dialog_edit_title"
		)
		FocusLifecycleCls.localize_dialog_buttons(_edit_dialog, "save_btn", "cancel_btn")
	if _del_dialog != null:
		_del_dialog.title = Loc.t("entity_delete_title")
		FocusLifecycleCls.localize_dialog_buttons(_del_dialog, "delete_btn", "cancel_btn")
	_del_cleanup_chk.text = Loc.t("entity_delete_cleanup_chk")
	_refresh_list()


## Builds the collapsible panel header, filter bar, and scrollable entity list.
func _build_ui() -> void:
	var root: VBoxContainer = VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override(&"separation", 6)
	add_child(root)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 8)
	root.add_child(hdr_row)

	_toggle_btn = Button.new()
	_toggle_btn.flat = true
	_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_toggle_btn.add_theme_font_size_override(&"font_size", 14)
	_toggle_btn.pressed.connect(_on_toggle_pressed)
	hdr_row.add_child(_toggle_btn)

	_seed_btn = Button.new()
	_seed_btn.pressed.connect(_on_seed_from_prose_pressed)
	hdr_row.add_child(_seed_btn)

	_add_btn = Button.new()
	_add_btn.pressed.connect(_open_entity_dialog.bind(""))
	hdr_row.add_child(_add_btn)

	_body_vbox = VBoxContainer.new()
	_body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_vbox.add_theme_constant_override(&"separation", 6)
	root.add_child(_body_vbox)

	var filter_row: HBoxContainer = HBoxContainer.new()
	filter_row.add_theme_constant_override(&"separation", 6)
	_body_vbox.add_child(filter_row)

	_type_filter = OptionButton.new()
	_type_filter.custom_minimum_size = Vector2(130, 0)
	_type_filter.item_selected.connect(func(_idx: int) -> void: _refresh_list())
	filter_row.add_child(_type_filter)

	_search_edit = LineEdit.new()
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(func(_t: String) -> void: _refresh_list())
	filter_row.add_child(_search_edit)

	_empty_label = Label.new()
	_empty_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_vbox.add_child(_empty_label)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 140)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_vbox.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override(&"separation", 4)
	scroll.add_child(_list_vbox)


## Builds Create/Edit and Delete confirmation dialogs.
func _build_dialogs() -> void:
	var center: Window.WindowInitialPosition = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	_edit_dialog = ConfirmationDialog.new()
	_edit_dialog.initial_position = center
	_edit_dialog.wrap_controls = false
	_edit_dialog.size = Vector2i(460, 360)
	_edit_dialog.confirmed.connect(_on_edit_dialog_confirmed)
	add_child(_edit_dialog)

	var edit_scroll: ScrollContainer = ScrollContainer.new()
	edit_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	edit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_edit_dialog.add_child(edit_scroll)

	var form: VBoxContainer = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override(&"separation", 6)
	edit_scroll.add_child(form)

	_type_lbl = Label.new()
	form.add_child(_type_lbl)
	_type_opt = OptionButton.new()
	form.add_child(_type_opt)

	_name_lbl = Label.new()
	form.add_child(_name_lbl)
	_name_edit = LineEdit.new()
	_name_edit.text_changed.connect(_on_name_changed)
	form.add_child(_name_edit)

	_slug_lbl = Label.new()
	form.add_child(_slug_lbl)
	_slug_edit = LineEdit.new()
	_slug_edit.text_changed.connect(_on_slug_changed)
	form.add_child(_slug_edit)

	_aliases_lbl = Label.new()
	form.add_child(_aliases_lbl)
	_aliases_edit = LineEdit.new()
	form.add_child(_aliases_edit)

	_summary_lbl = Label.new()
	form.add_child(_summary_lbl)
	_summary_edit = LineEdit.new()
	form.add_child(_summary_edit)
	FocusLifecycleCls.register_dialog_line_edits(
		_edit_dialog, [_name_edit, _slug_edit, _aliases_edit, _summary_edit]
	)

	_err_lbl = Label.new()
	_err_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)
	_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_err_lbl.visible = false
	form.add_child(_err_lbl)

	_del_dialog = ConfirmationDialog.new()
	_del_dialog.initial_position = center
	_del_dialog.wrap_controls = false
	_del_dialog.size = Vector2i(460, 280)
	_del_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(_del_dialog)

	var del_vbox: VBoxContainer = VBoxContainer.new()
	del_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	del_vbox.add_theme_constant_override(&"separation", 8)
	_del_dialog.add_child(del_vbox)

	var del_scroll: ScrollContainer = ScrollContainer.new()
	del_scroll.custom_minimum_size = Vector2(0, 80)
	del_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	del_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	del_vbox.add_child(del_scroll)

	_del_msg_lbl = Label.new()
	_del_msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_del_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	del_scroll.add_child(_del_msg_lbl)

	_del_cleanup_chk = CheckBox.new()
	_del_cleanup_chk.button_pressed = true
	_del_cleanup_chk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	del_vbox.add_child(_del_cleanup_chk)


## Populates the type filter dropdown while preserving the active selection.
func _populate_type_filter() -> void:
	var prev: String = (
		str(_type_filter.get_item_metadata(_type_filter.selected))
		if _type_filter.selected >= 0 else ""
	)
	_type_filter.clear()
	_type_filter.add_item(Loc.t("entity_type_all"), 0)
	_type_filter.set_item_metadata(0, "")
	var sel_idx: int = 0
	for i: int in range(EntityRegistryCls.ENTITY_TYPES.size()):
		var etype: String = EntityRegistryCls.ENTITY_TYPES[i]
		_type_filter.add_item(_localized_type_name(etype), i + 1)
		_type_filter.set_item_metadata(i + 1, etype)
		if etype == prev:
			sel_idx = i + 1
	_type_filter.select(sel_idx)


## Populates the entity type selector inside the Create/Edit dialog.
func _populate_dialog_types() -> void:
	var prev_idx: int = maxi(0, _type_opt.selected)
	_type_opt.clear()
	for i: int in range(EntityRegistryCls.ENTITY_TYPES.size()):
		var etype: String = EntityRegistryCls.ENTITY_TYPES[i]
		_type_opt.add_item(_localized_type_name(etype), i)
		_type_opt.set_item_metadata(i, etype)
	if _type_opt.item_count > 0:
		_type_opt.select(clampi(prev_idx, 0, _type_opt.item_count - 1))


## Updates the collapsible toggle header text with current entity count.
func _update_header_text() -> void:
	var arrow: String = "▾" if _expanded else "▸"
	var count: int = EntityRegistryCls.get_entities(_project).size()
	_toggle_btn.text = "%s %s (%d)" % [arrow, Loc.t("entity_registry_hdr"), count]


## Rebuilds the visible list of entity rows filtered by type and query.
func _refresh_list() -> void:
	if _list_vbox == null:
		return
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_list_vbox)
	_update_header_text()
	_body_vbox.visible = _expanded
	for child: Node in _list_vbox.get_children():
		child.queue_free()
	var ents: Array = EntityRegistryCls.get_entities(_project)
	var filter_type: String = (
		str(_type_filter.get_item_metadata(_type_filter.selected))
		if _type_filter.selected >= 0 else ""
	)
	var query: String = _search_edit.text.strip_edges().to_lower()
	var shown: int = 0
	for item_var: Variant in ents:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if not _matches_filter(ent, filter_type, query):
			continue
		_list_vbox.add_child(_build_entity_row(ent))
		shown += 1
	_empty_label.visible = (shown == 0)
	FocusLifecycleCls.restore_list_focus(_list_vbox, focus_state, _search_edit)


## Returns true if `ent` matches active type filter and search query.
func _matches_filter(ent: Dictionary, filter_type: String, query: String) -> bool:
	var etype: String = str(ent.get("type", "character"))
	if not filter_type.is_empty() and etype != filter_type:
		return false
	if query.is_empty():
		return true
	var hay: String = "%s %s %s %s" % [
		str(ent.get("display_name", "")),
		str(ent.get("slug", "")),
		str(ent.get("summary", "")),
		etype
	]
	var aliases_var: Variant = ent.get("aliases")
	if aliases_var is Array:
		for al_var: Variant in (aliases_var as Array):
			hay += " " + str(al_var)
	return hay.to_lower().contains(query)


## Builds one compact row card for `ent` with Edit and Delete buttons.
func _build_entity_row(ent: Dictionary) -> PanelContainer:
	var eid: String = str(ent.get("id", ""))
	var etype: String = str(ent.get("type", "character"))
	var dname: String = str(ent.get("display_name", eid))
	var slug: String = str(ent.get("slug", ""))
	var summary: String = str(ent.get("summary", "")).strip_edges()

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_BASE, ThemeBuilder.BORDER, 4, 8, 4)
	)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	card.add_child(row)

	var type_lbl: Label = Label.new()
	type_lbl.text = "[%s]" % _localized_type_name(etype)
	type_lbl.add_theme_color_override(&"font_color", _type_color(etype))
	type_lbl.add_theme_font_size_override(&"font_size", 12)
	row.add_child(type_lbl)

	var info_lbl: Label = Label.new()
	var info_txt: String = "%s  (#%s)" % [dname, slug]
	if not summary.is_empty():
		info_txt += " — %s" % summary
	info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeBuilder.configure_clipped_label(info_lbl, info_txt)
	info_lbl.add_theme_font_size_override(&"font_size", 12)
	row.add_child(info_lbl)

	var edit_btn: Button = Button.new()
	edit_btn.text = Loc.t("edit_btn")
	edit_btn.add_theme_font_size_override(&"font_size", 11)
	FocusLifecycleCls.tag_list_control(edit_btn, eid, "edit")
	edit_btn.pressed.connect(_open_entity_dialog.bind(eid))
	row.add_child(edit_btn)

	var del_btn: Button = Button.new()
	del_btn.text = "✕"
	del_btn.add_theme_font_size_override(&"font_size", 11)
	FocusLifecycleCls.tag_list_control(del_btn, eid, "delete")
	del_btn.pressed.connect(_on_delete_requested.bind(eid))
	row.add_child(del_btn)
	return card


## Toggles collapsed/expanded body visibility.
func _on_toggle_pressed() -> void:
	_expanded = not _expanded
	_body_vbox.visible = _expanded
	_update_header_text()


## Opens the Create (`entity_id == ""`) or Edit entity modal dialog.
func _open_entity_dialog(entity_id: String) -> void:
	_editing_id = entity_id
	_slug_manually_edited = not entity_id.is_empty()
	_populate_dialog_types()
	if entity_id.is_empty():
		_edit_dialog.title = Loc.t("entity_dialog_add_title")
		_type_opt.select(0)
		_name_edit.text = ""
		_slug_edit.text = ""
		_aliases_edit.text = ""
		_summary_edit.text = ""
	else:
		var ent: Dictionary = _find_entity_by_id(entity_id)
		_edit_dialog.title = Loc.t("entity_dialog_edit_title")
		var etype: String = str(ent.get("type", "character"))
		var type_idx: int = maxi(0, EntityRegistryCls.ENTITY_TYPES.find(etype))
		_type_opt.select(type_idx)
		_name_edit.text = str(ent.get("display_name", ""))
		_slug_edit.text = str(ent.get("slug", ""))
		var al_arr: Array[String] = []
		var al_var: Variant = ent.get("aliases")
		if al_var is Array:
			for a_v: Variant in (al_var as Array):
				al_arr.append(str(a_v))
		_aliases_edit.text = ", ".join(al_arr)
		_summary_edit.text = str(ent.get("summary", ""))
	_validate_dialog_inputs()
	FocusLifecycleCls.open_modal(_edit_dialog, _name_edit, _search_edit)


## Auto-generates a clean slug from display name during creation unless manually overridden.
func _on_name_changed(new_text: String) -> void:
	if _editing_id.is_empty() and not _slug_manually_edited:
		var ents: Array = EntityRegistryCls.get_entities(_project)
		var base: String = EntityRegistryCls.sanitize_slug(new_text)
		_slug_edit.text = (
			EntityRegistryCls.make_unique_slug(base, ents) if not base.is_empty() else ""
		)
	_validate_dialog_inputs()


## Marks slug as manually edited and re-validates uniqueness and format.
func _on_slug_changed(_new_text: String) -> void:
	_slug_manually_edited = true
	_validate_dialog_inputs()


## Validates name, slug format, and slug uniqueness; enables/disables dialog OK button.
func _validate_dialog_inputs() -> bool:
	var dname: String = _name_edit.text.strip_edges()
	var slug: String = _slug_edit.text.strip_edges()
	var ents: Array = EntityRegistryCls.get_entities(_project)
	var err_msg: String = ""
	if dname.is_empty():
		err_msg = Loc.t("entity_err_name_empty")
	elif not EntityRegistryCls.is_valid_slug(slug):
		err_msg = Loc.t("entity_err_slug_invalid")
	elif EntityRegistryCls.has_duplicate_slug(slug, ents, _editing_id):
		err_msg = Loc.t("entity_err_slug_dup")
	_err_lbl.text = err_msg
	_err_lbl.visible = not err_msg.is_empty()
	_edit_dialog.get_ok_button().disabled = not err_msg.is_empty()
	return err_msg.is_empty()


## Saves newly created or edited entity into `_project["bible"]["entities"]`.
func _on_edit_dialog_confirmed() -> void:
	if not _validate_dialog_inputs():
		return
	var etype: String = str(_type_opt.get_item_metadata(maxi(0, _type_opt.selected)))
	var dname: String = _name_edit.text.strip_edges()
	var slug: String = _slug_edit.text.strip_edges()
	var aliases: Array[String] = []
	for p: String in _aliases_edit.text.split(","):
		var clean_al: String = p.strip_edges()
		if not clean_al.is_empty() and not aliases.has(clean_al):
			aliases.append(clean_al)
	var summary: String = _summary_edit.text.strip_edges()
	if _editing_id.is_empty():
		EntityRegistryCls.create_entity(_project, etype, dname, slug, aliases, summary)
		_refresh_list()
		entities_changed.emit("Add entity %s" % dname, "")
	else:
		var ent: Dictionary = _find_entity_by_id(_editing_id)
		if ent.is_empty():
			return
		var prev_type: String = str(ent.get("type", "character"))
		ent["type"] = etype
		ent["display_name"] = dname
		ent["slug"] = slug
		ent["aliases"] = aliases
		ent["summary"] = summary
		if prev_type != etype:
			EntityRegistryCls.migrate_entity_type_references(_project, _editing_id, etype)
		_refresh_list()
		entities_changed.emit("Edit entity %s" % dname, "")


## Prompts confirmation before deleting an entity, listing affected beats if referenced.
func _on_delete_requested(entity_id: String) -> void:
	var ent: Dictionary = _find_entity_by_id(entity_id)
	if ent.is_empty():
		return
	_pending_delete_id = entity_id
	var dname: String = str(ent.get("display_name", entity_id))
	var refs: Array[Dictionary] = EntityRegistryCls.find_referencing_beats(_project, entity_id)
	if refs.is_empty():
		_del_msg_lbl.text = Loc.t("entity_delete_confirm") % dname
		_del_cleanup_chk.visible = false
	else:
		var lines: Array[String] = []
		var max_show: int = mini(refs.size(), 8)
		for i: int in range(max_show):
			var r: Dictionary = refs[i]
			var seq_s: String = str(r.get("seq_code", ""))
			var t_s: String = str(r.get("custom_title", ""))
			var ch_s: String = str(r.get("chapter_title", ""))
			var lbl: String = "- SEQ. %s" % seq_s if not seq_s.is_empty() else "- %s" % str(
				r.get("coord", "")
			)
			if not t_s.is_empty():
				lbl += " — %s" % t_s
			if not ch_s.is_empty():
				lbl += " (%s)" % ch_s
			lines.append(lbl)
		if refs.size() > max_show:
			lines.append("... (+%d)" % (refs.size() - max_show))
		_del_msg_lbl.text = Loc.t("entity_delete_referenced_fmt") % [
			dname, refs.size(), "\n".join(lines)
		]
		_del_cleanup_chk.visible = true
		_del_cleanup_chk.button_pressed = true
	FocusLifecycleCls.open_modal(_del_dialog, _del_dialog.get_ok_button(), _search_edit)


## Executes confirmed entity deletion and optional beat reference cleanup.
func _on_delete_confirmed() -> void:
	if _pending_delete_id.is_empty():
		return
	var ents: Array = EntityRegistryCls.get_entities(_project)
	var del_name: String = _pending_delete_id
	for i: int in range(ents.size() - 1, -1, -1):
		var item_var: Variant = ents[i]
		if item_var is Dictionary and str((item_var as Dictionary).get("id", "")) == _pending_delete_id:
			del_name = str((item_var as Dictionary).get("display_name", _pending_delete_id))
			ents.remove_at(i)
			break
	EntityRegistryCls.clear_propp_archetype_entity_link(_project, _pending_delete_id, del_name)
	if _del_cleanup_chk.visible and _del_cleanup_chk.button_pressed:
		EntityRegistryCls.remove_entity_references(_project, _pending_delete_id)
	_pending_delete_id = ""
	_refresh_list()
	entities_changed.emit("Delete entity %s" % del_name, "")


## Seeds entities from existing Game Bible prose text boxes into `bible["entities"]`.
func _on_seed_from_prose_pressed() -> void:
	var added: int = EntityRegistryCls.seed_entities_from_prose(_project)
	_refresh_list()
	if added > 0:
		var msg: String = Loc.t("entity_seed_done_fmt") % added
		entities_changed.emit("Seed %d entities from prose" % added, msg)
	else:
		entities_changed.emit("", Loc.t("entity_seed_none"))


## Finds an entity dictionary by immutable `entity_id`.
func _find_entity_by_id(entity_id: String) -> Dictionary:
	for item_var: Variant in EntityRegistryCls.get_entities(_project):
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			if str(ent.get("id", "")) == entity_id:
				return ent
	return {}


## Returns localized display label for an entity type key.
func _localized_type_name(etype: String) -> String:
	return Loc.t("entity_type_" + etype)


## Returns accent color for an entity type badge.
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
