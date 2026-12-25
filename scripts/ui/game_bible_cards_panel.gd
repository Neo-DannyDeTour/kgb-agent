## Structured Game Bible card lists backed by [EntityRegistry] (`bible["entities"]`).
class_name GameBibleCardsPanel
extends VBoxContainer

## Emitted after entity cards are added, edited, deleted, or toggled as protagonist.
signal bible_entities_changed(history_label: String, status_msg: String)

## Preloaded [EntityRegistry] helper (acyclic).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Preloaded modal focus lifecycle helper.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Preloaded [TextEdit] Tab/Shift+Tab focus exit helper.
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")

## Ordered Game Bible card section definitions (`type`, header loc key, add button loc key).
const SECTION_DEFS: Array[Dictionary] = [
	{
		"type": "character",
		"hdr_key": "bible_characters_hdr",
		"add_key": "bible_add_character_btn",
		"accent": Color(0.45, 0.85, 0.56, 1.0)
	},
	{
		"type": "item",
		"hdr_key": "bible_items_hdr",
		"add_key": "bible_add_item_btn",
		"accent": Color(0.96, 0.72, 0.24, 1.0)
	},
	{
		"type": "enemy",
		"hdr_key": "bible_enemies_hdr",
		"add_key": "bible_add_enemy_btn",
		"accent": Color(0.95, 0.36, 0.36, 1.0)
	},
	{
		"type": "location",
		"hdr_key": "bible_locations_hdr",
		"add_key": "bible_add_location_btn",
		"accent": Color(0.22, 0.74, 0.97, 1.0)
	}
]

## Gold accent color used to highlight protagonist cards and toggle buttons.
const PROTAGONIST_GOLD: Color = Color(0.98, 0.78, 0.24, 1.0)

## Gold-tinted dark card background for protagonist character cards.
const PROTAGONIST_BG: Color = Color(0.145, 0.125, 0.075, 1.0)

## Active V2 project dictionary mutated in-place on confirmed edits.
var _project: Dictionary = {}

## Section expand/collapse states keyed by entity type.
var _section_expanded: Dictionary = {
	"character": true,
	"item": true,
	"enemy": true,
	"location": true
}

## Cached section UI node dictionaries keyed by entity type.
var _section_ui: Dictionary = {}

## Entity ID currently open in the Create/Edit dialog (`""` when adding a new card).
var _editing_id: String = ""

## True once the user manually edits the slug field during creation.
var _slug_manually_edited: bool = false

## Entity ID pending deletion confirmation.
var _pending_delete_id: String = ""

## Create/Edit modal dialog and form controls.
var _edit_dialog: ConfirmationDialog = null
var _type_lbl: Label = null
var _type_opt: OptionButton = null
var _protag_chk: CheckBox = null
var _name_lbl: Label = null
var _name_edit: LineEdit = null
var _role_lbl: Label = null
var _role_edit: LineEdit = null
var _slug_lbl: Label = null
var _slug_edit: LineEdit = null
var _aliases_lbl: Label = null
var _aliases_edit: LineEdit = null
var _desc_lbl: Label = null
var _desc_edit: TextEdit = null
var _err_lbl: Label = null

## Delete confirmation modal dialog and controls.
var _del_dialog: ConfirmationDialog = null
var _del_msg_lbl: Label = null
var _del_cleanup_chk: CheckBox = null


## Builds the four structured card sections and modal dialogs on scene entry.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 8)
	_build_sections()
	_build_dialogs()
	apply_localization()
	refresh()


## Instantiates and mounts a [GameBibleCardsPanel] inside Stage 2 right after `after_node`.
static func mount_in_stage2(
	stage2_pane: Node,
	after_node: Node,
	on_changed_cb: Callable
) -> GameBibleCardsPanel:
	var stage2_form: Node = stage2_pane.get_node_or_null(^"Stage2Scroll/Stage2Form")
	if stage2_form == null:
		return null
	var panel: GameBibleCardsPanel = new()
	panel.name = "GameBibleCardsPanel"
	stage2_form.add_child(panel)
	if after_node != null and after_node.get_parent() == stage2_form:
		stage2_form.move_child(panel, after_node.get_index() + 1)
	panel.bible_entities_changed.connect(on_changed_cb)
	return panel


## Binds the panel to `project` and rebuilds all four card lists.
func set_project(project: Dictionary) -> void:
	_project = project
	refresh()


## Updates all section headers, buttons, dialogs, and cards to the active EN/RU language.
func apply_localization() -> void:
	if _edit_dialog == null:
		return
	for def: Dictionary in SECTION_DEFS:
		var etype: String = str(def["type"])
		var ui_var: Variant = _section_ui.get(etype)
		if not (ui_var is Dictionary):
			continue
		var ui: Dictionary = ui_var
		var add_btn: Button = ui["add_btn"]
		add_btn.text = Loc.t(str(def["add_key"]))
		var empty_lbl: Label = ui["empty_lbl"]
		empty_lbl.text = Loc.t("bible_section_empty_fmt") % Loc.t(str(def["hdr_key"]))
	_populate_dialog_types()
	_type_lbl.text = Loc.t("entity_type_lbl")
	_protag_chk.text = Loc.t("bible_protagonist_chk")
	_name_lbl.text = Loc.t("entity_name_lbl")
	_name_edit.placeholder_text = Loc.t("entity_name_ph")
	_role_lbl.text = Loc.t("bible_role_lbl")
	_role_edit.placeholder_text = Loc.t("bible_role_ph")
	_slug_lbl.text = Loc.t("entity_slug_lbl")
	_slug_edit.placeholder_text = Loc.t("entity_slug_ph")
	_aliases_lbl.text = Loc.t("entity_aliases_lbl")
	_aliases_edit.placeholder_text = Loc.t("entity_aliases_ph")
	_desc_lbl.text = Loc.t("bible_desc_lbl")
	_desc_edit.placeholder_text = Loc.t("bible_desc_ph")
	_del_dialog.title = Loc.t("entity_delete_title")
	_del_cleanup_chk.text = Loc.t("entity_delete_cleanup_chk")
	refresh()


## Rebuilds all four section card lists from `_project["bible"]["entities"]`.
func refresh() -> void:
	if _section_ui.is_empty():
		return
	for def: Dictionary in SECTION_DEFS:
		_refresh_section(def)


## Returns entities for `entity_type` with protagonist characters pinned first.
func get_ordered_entities(entity_type: String) -> Array[Dictionary]:
	return EntityRegistryCls.get_entities_of_type(_project, entity_type)


## Returns the number of rendered entity cards inside the section for `entity_type`.
func get_section_cards_count(entity_type: String) -> int:
	return get_ordered_entities(entity_type).size()


## Toggles `is_protagonist` on a character entity, re-sorts, refreshes, and emits changed.
func toggle_protagonist(entity_id: String) -> bool:
	var ent: Dictionary = _find_entity_by_id(entity_id)
	if ent.is_empty() or str(ent.get("type", "")) != "character":
		return false
	var next_state: bool = not bool(ent.get("is_protagonist", false))
	ent["is_protagonist"] = next_state
	refresh()
	var dname: String = str(ent.get("display_name", entity_id))
	var label: String = (
		"Set protagonist %s" % dname if next_state else "Unset protagonist %s" % dname
	)
	bible_entities_changed.emit(label, "")
	return next_state


## Builds the four collapsible section panels.
func _build_sections() -> void:
	for def: Dictionary in SECTION_DEFS:
		var etype: String = str(def["type"])
		var accent_var: Variant = def.get("accent")
		var accent: Color = accent_var if accent_var is Color else ThemeBuilder.ACCENT
		var panel: PanelContainer = PanelContainer.new()
		panel.name = "BibleSection_%s" % etype
		panel.clip_contents = true
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		panel.add_theme_stylebox_override(
			&"panel",
			ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 6, 10, 8)
		)
		add_child(panel)

		var root: VBoxContainer = VBoxContainer.new()
		root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		root.add_theme_constant_override(&"separation", 6)
		panel.add_child(root)

		var hdr_row: HBoxContainer = HBoxContainer.new()
		hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_row.add_theme_constant_override(&"separation", 8)
		root.add_child(hdr_row)

		var toggle_btn: Button = Button.new()
		toggle_btn.flat = true
		toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		toggle_btn.clip_text = true
		toggle_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		toggle_btn.add_theme_font_size_override(&"font_size", 14)
		toggle_btn.add_theme_color_override(&"font_color", accent)
		toggle_btn.pressed.connect(_on_section_toggled.bind(etype))
		hdr_row.add_child(toggle_btn)

		var add_btn: Button = Button.new()
		add_btn.name = "Add_%s_Btn" % etype
		add_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		add_btn.pressed.connect(_open_entity_dialog.bind("", etype))
		hdr_row.add_child(add_btn)

		var body_vbox: VBoxContainer = VBoxContainer.new()
		body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_vbox.add_theme_constant_override(&"separation", 5)
		root.add_child(body_vbox)

		var empty_lbl: Label = Label.new()
		empty_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
		empty_lbl.add_theme_font_size_override(&"font_size", 12)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_vbox.add_child(empty_lbl)

		var list_vbox: VBoxContainer = VBoxContainer.new()
		list_vbox.name = "List_%s" % etype
		list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_vbox.add_theme_constant_override(&"separation", 5)
		body_vbox.add_child(list_vbox)

		_section_ui[etype] = {
			"toggle_btn": toggle_btn,
			"add_btn": add_btn,
			"body_vbox": body_vbox,
			"empty_lbl": empty_lbl,
			"list_vbox": list_vbox
		}


## Builds the Create/Edit modal dialog and Delete confirmation dialog.
func _build_dialogs() -> void:
	var center: Window.WindowInitialPosition = (
		Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	)
	_edit_dialog = ConfirmationDialog.new()
	_edit_dialog.initial_position = center
	_edit_dialog.size = Vector2i(480, 460)
	_edit_dialog.confirmed.connect(_on_edit_dialog_confirmed)
	add_child(_edit_dialog)

	var form: VBoxContainer = VBoxContainer.new()
	form.add_theme_constant_override(&"separation", 5)
	_edit_dialog.add_child(form)

	_type_lbl = Label.new()
	form.add_child(_type_lbl)
	_type_opt = OptionButton.new()
	_type_opt.item_selected.connect(_on_dialog_type_changed)
	form.add_child(_type_opt)

	_protag_chk = CheckBox.new()
	_protag_chk.add_theme_color_override(&"font_color", PROTAGONIST_GOLD)
	form.add_child(_protag_chk)

	_name_lbl = Label.new()
	form.add_child(_name_lbl)
	_name_edit = LineEdit.new()
	_name_edit.text_changed.connect(_on_name_changed)
	form.add_child(_name_edit)

	_role_lbl = Label.new()
	form.add_child(_role_lbl)
	_role_edit = LineEdit.new()
	form.add_child(_role_edit)

	_slug_lbl = Label.new()
	form.add_child(_slug_lbl)
	_slug_edit = LineEdit.new()
	_slug_edit.text_changed.connect(_on_slug_changed)
	form.add_child(_slug_edit)

	_aliases_lbl = Label.new()
	form.add_child(_aliases_lbl)
	_aliases_edit = LineEdit.new()
	form.add_child(_aliases_edit)
	FocusLifecycleCls.register_dialog_line_edits(
		_edit_dialog, [_name_edit, _role_edit, _slug_edit, _aliases_edit]
	)

	_desc_lbl = Label.new()
	form.add_child(_desc_lbl)
	_desc_edit = TextEdit.new()
	_desc_edit.custom_minimum_size = Vector2(0, 76)
	_desc_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	TextEditFocusHelperCls.install_tab_traversal(_desc_edit)
	form.add_child(_desc_edit)

	_err_lbl = Label.new()
	_err_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)
	_err_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_err_lbl.visible = false
	form.add_child(_err_lbl)

	_del_dialog = ConfirmationDialog.new()
	_del_dialog.initial_position = center
	_del_dialog.size = Vector2i(460, 220)
	_del_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(_del_dialog)

	var del_vbox: VBoxContainer = VBoxContainer.new()
	del_vbox.add_theme_constant_override(&"separation", 8)
	_del_dialog.add_child(del_vbox)

	_del_msg_lbl = Label.new()
	_del_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	del_vbox.add_child(_del_msg_lbl)

	_del_cleanup_chk = CheckBox.new()
	_del_cleanup_chk.button_pressed = true
	del_vbox.add_child(_del_cleanup_chk)


## Rebuilds one section's header count and ordered card list.
func _refresh_section(def: Dictionary) -> void:
	var etype: String = str(def["type"])
	var ui_var: Variant = _section_ui.get(etype)
	if not (ui_var is Dictionary):
		return
	var ui: Dictionary = ui_var
	var toggle_btn: Button = ui["toggle_btn"]
	var body_vbox: VBoxContainer = ui["body_vbox"]
	var empty_lbl: Label = ui["empty_lbl"]
	var list_vbox: VBoxContainer = ui["list_vbox"]

	var items: Array[Dictionary] = get_ordered_entities(etype)
	var expanded: bool = bool(_section_expanded.get(etype, true))
	var arrow: String = "▾" if expanded else "▸"
	toggle_btn.text = "%s %s (%d)" % [arrow, Loc.t(str(def["hdr_key"])), items.size()]
	body_vbox.visible = expanded

	for child: Node in list_vbox.get_children():
		child.queue_free()
	empty_lbl.visible = items.is_empty()
	var accent_var: Variant = def.get("accent")
	var accent: Color = accent_var if accent_var is Color else ThemeBuilder.ACCENT
	for ent: Dictionary in items:
		list_vbox.add_child(_build_entity_card(ent, accent))


## Builds one structured card for `ent` with optional Protagonist star toggle and badge.
func _build_entity_card(ent: Dictionary, accent: Color) -> PanelContainer:
	var eid: String = str(ent.get("id", ""))
	var etype: String = str(ent.get("type", "character"))
	var dname: String = str(ent.get("display_name", eid))
	var slug: String = str(ent.get("slug", ""))
	var role: String = str(ent.get("role", "")).strip_edges()
	var summary: String = str(ent.get("summary", "")).strip_edges()
	var is_protag: bool = etype == "character" and bool(ent.get("is_protagonist", false))

	var card: PanelContainer = PanelContainer.new()
	card.name = "Card_%s" % eid
	card.clip_contents = true
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_col: Color = PROTAGONIST_BG if is_protag else ThemeBuilder.BG_BASE
	var border_col: Color = PROTAGONIST_GOLD if is_protag else ThemeBuilder.BORDER
	card.add_theme_stylebox_override(
		&"panel", ThemeBuilder.make_flat_box(bg_col, border_col, 5, 10, 7)
	)

	var outer: VBoxContainer = VBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.add_theme_constant_override(&"separation", 3)
	card.add_child(outer)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override(&"separation", 6)
	outer.add_child(top_row)

	if etype == "character":
		var star_btn: Button = Button.new()
		star_btn.name = "ProtagToggle_%s" % eid
		star_btn.text = "★" if is_protag else "☆"
		star_btn.tooltip_text = Loc.t("bible_protagonist_tip")
		star_btn.flat = true
		star_btn.add_theme_font_size_override(&"font_size", 15)
		star_btn.add_theme_color_override(
			&"font_color", PROTAGONIST_GOLD if is_protag else ThemeBuilder.TEXT_MUTED
		)
		star_btn.pressed.connect(toggle_protagonist.bind(eid))
		top_row.add_child(star_btn)

	if is_protag:
		var badge: Label = Label.new()
		badge.name = "ProtagBadge_%s" % eid
		badge.text = Loc.t("bible_protagonist_badge")
		badge.add_theme_font_size_override(&"font_size", 11)
		badge.add_theme_color_override(&"font_color", PROTAGONIST_GOLD)
		top_row.add_child(badge)

	var name_lbl: Label = Label.new()
	name_lbl.text = dname
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override(&"font_size", 13)
	name_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
	top_row.add_child(name_lbl)

	if not role.is_empty():
		var role_lbl: Label = Label.new()
		role_lbl.text = "[%s]" % role
		role_lbl.clip_text = true
		role_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		role_lbl.add_theme_font_size_override(&"font_size", 12)
		role_lbl.add_theme_color_override(&"font_color", accent)
		top_row.add_child(role_lbl)

	var slug_lbl: Label = Label.new()
	slug_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeBuilder.configure_clipped_label(slug_lbl, "#%s" % slug)
	slug_lbl.add_theme_font_size_override(&"font_size", 11)
	slug_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	top_row.add_child(slug_lbl)

	var edit_btn: Button = Button.new()
	edit_btn.text = Loc.t("edit_btn")
	edit_btn.add_theme_font_size_override(&"font_size", 11)
	edit_btn.pressed.connect(_open_entity_dialog.bind(eid, etype))
	top_row.add_child(edit_btn)

	var del_btn: Button = Button.new()
	del_btn.text = "✕"
	del_btn.add_theme_font_size_override(&"font_size", 11)
	del_btn.pressed.connect(_on_delete_requested.bind(eid))
	top_row.add_child(del_btn)

	var aliases_txt: String = _join_aliases(ent.get("aliases"))
	if not aliases_txt.is_empty():
		var al_lbl: Label = Label.new()
		al_lbl.text = aliases_txt
		al_lbl.add_theme_font_size_override(&"font_size", 11)
		al_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
		al_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		outer.add_child(al_lbl)

	if not summary.is_empty():
		var desc_lbl: Label = Label.new()
		desc_lbl.text = summary
		desc_lbl.add_theme_font_size_override(&"font_size", 12)
		desc_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		outer.add_child(desc_lbl)

	return card


## Populates the entity type dropdown in the Create/Edit dialog.
func _populate_dialog_types() -> void:
	var prev_idx: int = maxi(0, _type_opt.selected)
	_type_opt.clear()
	for i: int in range(EntityRegistryCls.ENTITY_TYPES.size()):
		var etype: String = EntityRegistryCls.ENTITY_TYPES[i]
		_type_opt.add_item(Loc.t("entity_type_" + etype), i)
		_type_opt.set_item_metadata(i, etype)
	if _type_opt.item_count > 0:
		_type_opt.select(clampi(prev_idx, 0, _type_opt.item_count - 1))


## Toggles collapse state for one card section.
func _on_section_toggled(etype: String) -> void:
	_section_expanded[etype] = not bool(_section_expanded.get(etype, true))
	for def: Dictionary in SECTION_DEFS:
		if str(def["type"]) == etype:
			_refresh_section(def)
			break


## Opens the Create (`entity_id == ""`) or Edit modal dialog pre-set to `default_type`.
func _open_entity_dialog(entity_id: String, default_type: String) -> void:
	_editing_id = entity_id
	_slug_manually_edited = not entity_id.is_empty()
	_populate_dialog_types()
	if entity_id.is_empty():
		_edit_dialog.title = Loc.t("entity_dialog_add_title")
		var add_idx: int = maxi(0, EntityRegistryCls.ENTITY_TYPES.find(default_type))
		_type_opt.select(add_idx)
		_protag_chk.button_pressed = false
		_name_edit.text = ""
		_role_edit.text = ""
		_slug_edit.text = ""
		_aliases_edit.text = ""
		_desc_edit.text = ""
	else:
		var ent: Dictionary = _find_entity_by_id(entity_id)
		_edit_dialog.title = Loc.t("entity_dialog_edit_title")
		var etype: String = str(ent.get("type", default_type))
		var edit_idx: int = maxi(0, EntityRegistryCls.ENTITY_TYPES.find(etype))
		_type_opt.select(edit_idx)
		_protag_chk.button_pressed = (
			etype == "character" and bool(ent.get("is_protagonist", false))
		)
		_name_edit.text = str(ent.get("display_name", ""))
		_role_edit.text = str(ent.get("role", ""))
		_slug_edit.text = str(ent.get("slug", ""))
		_aliases_edit.text = _join_aliases(ent.get("aliases"))
		_desc_edit.text = str(ent.get("summary", ""))
	_update_protag_checkbox_visibility()
	_validate_dialog_inputs()
	FocusLifecycleCls.open_modal(_edit_dialog, _name_edit, self)


## Shows the Protagonist toggle checkbox only when editing a character entity.
func _on_dialog_type_changed(_index: int) -> void:
	_update_protag_checkbox_visibility()


## Updates visibility of the Protagonist checkbox based on selected entity type.
func _update_protag_checkbox_visibility() -> void:
	var sel_type: String = str(_type_opt.get_item_metadata(maxi(0, _type_opt.selected)))
	_protag_chk.visible = (sel_type == "character")
	if not _protag_chk.visible:
		_protag_chk.button_pressed = false


## Auto-generates a unique slug while creating a card unless manually overridden.
func _on_name_changed(new_text: String) -> void:
	if _editing_id.is_empty() and not _slug_manually_edited:
		var ents: Array = EntityRegistryCls.get_entities(_project)
		var base: String = EntityRegistryCls.sanitize_slug(new_text)
		_slug_edit.text = (
			EntityRegistryCls.make_unique_slug(base, ents) if not base.is_empty() else ""
		)
	_validate_dialog_inputs()


## Flags slug as manually edited and validates format and uniqueness.
func _on_slug_changed(_new_text: String) -> void:
	_slug_manually_edited = true
	_validate_dialog_inputs()


## Validates display name, slug format, and slug uniqueness; updates dialog OK button.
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


## Saves a newly created or edited card into `_project["bible"]["entities"]`.
func _on_edit_dialog_confirmed() -> void:
	if not _validate_dialog_inputs():
		return
	var etype: String = str(_type_opt.get_item_metadata(maxi(0, _type_opt.selected)))
	var dname: String = _name_edit.text.strip_edges()
	var role: String = _role_edit.text.strip_edges()
	var slug: String = _slug_edit.text.strip_edges()
	var aliases: Array[String] = _parse_aliases_csv(_aliases_edit.text)
	var summary: String = _desc_edit.text.strip_edges()
	var is_protag: bool = etype == "character" and _protag_chk.button_pressed
	if _editing_id.is_empty():
		EntityRegistryCls.create_entity(
			_project, etype, dname, slug, aliases, summary, is_protag, role
		)
		_section_expanded[etype] = true
		refresh()
		bible_entities_changed.emit("Add %s %s" % [etype, dname], "")
	else:
		var ent: Dictionary = _find_entity_by_id(_editing_id)
		if ent.is_empty():
			return
		var prev_type: String = str(ent.get("type", "character"))
		ent["type"] = etype
		ent["display_name"] = dname
		ent["role"] = role
		ent["slug"] = slug
		ent["aliases"] = aliases
		ent["summary"] = summary
		ent["is_protagonist"] = is_protag
		if prev_type != etype:
			EntityRegistryCls.migrate_entity_type_references(_project, _editing_id, etype)
		_section_expanded[etype] = true
		refresh()
		bible_entities_changed.emit("Edit %s %s" % [etype, dname], "")


## Opens delete confirmation modal, listing any beats that reference `entity_id`.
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
	FocusLifecycleCls.open_modal(_del_dialog, _del_dialog.get_ok_button(), self)


## Deletes the confirmed entity and optionally cleans up beat tag references.
func _on_delete_confirmed() -> void:
	if _pending_delete_id.is_empty():
		return
	var ents: Array = EntityRegistryCls.get_entities(_project)
	var del_name: String = _pending_delete_id
	for i: int in range(ents.size() - 1, -1, -1):
		var item_var: Variant = ents[i]
		if item_var is Dictionary:
			var item_d: Dictionary = item_var
			if str(item_d.get("id", "")) == _pending_delete_id:
				del_name = str(item_d.get("display_name", _pending_delete_id))
				ents.remove_at(i)
				break
	EntityRegistryCls.clear_propp_archetype_entity_link(_project, _pending_delete_id, del_name)
	if _del_cleanup_chk.visible and _del_cleanup_chk.button_pressed:
		EntityRegistryCls.remove_entity_references(_project, _pending_delete_id)
	_pending_delete_id = ""
	refresh()
	bible_entities_changed.emit("Delete entity %s" % del_name, "")


## Finds an entity dictionary by immutable `entity_id`.
func _find_entity_by_id(entity_id: String) -> Dictionary:
	for item_var: Variant in EntityRegistryCls.get_entities(_project):
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			if str(ent.get("id", "")) == entity_id:
				return ent
	return {}


## Joins an entity aliases array into a comma-separated string.
func _join_aliases(aliases_var: Variant) -> String:
	var parts: Array[String] = []
	if aliases_var is Array:
		for item_var: Variant in (aliases_var as Array):
			var clean: String = str(item_var).strip_edges()
			if not clean.is_empty():
				parts.append(clean)
	return ", ".join(parts)


## Parses a comma-separated alias string into a deduplicated `Array[String]`.
func _parse_aliases_csv(raw_csv: String) -> Array[String]:
	var out: Array[String] = []
	for p: String in raw_csv.split(","):
		var clean: String = p.strip_edges()
		if not clean.is_empty() and not out.has(clean):
			out.append(clean)
	return out
