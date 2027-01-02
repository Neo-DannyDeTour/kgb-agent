## Unified Beat Slot editor dialog with SEQ code, chip tags, and searchable 55-beat picker.
class_name BeatSlotDialog
extends ConfirmationDialog

## Emitted when the user confirms edits for a matrix cell coordinate.
signal slot_saved(coord_key: String, cell_data: Dictionary)

## Preloaded widget helper scripts to avoid class_name cache issues in headless runs.
const BeatMatrixCellCls = preload("res://scripts/ui/beat_matrix_cell.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const BeatCardColorsCls = preload("res://scripts/ui/beat_card_colors.gd")

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const EntityTagPickerCls = preload("res://scripts/ui/entity_tag_picker.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const BeatLinksEditorCls = preload("res://scripts/ui/beat_links_editor.gd")

## Metadata key storing the canonical Beat #31 backtracking modifier ID on each CheckBox.
const BACKTRACKING_ID_META: StringName = &"backtracking_mod_id"

## Shared immutable StyleBoxFlat for Stage 1 Act header panels.
static var _act_header_box: StyleBoxFlat = null

const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Coordinate key currently open for editing (`a{act}_r{row}_c{col}`).
var _coord_key: String = ""

## Preserved unique beat identifier linking this slot to screenplay text.
var _preserved_uid: String = ""

## Preserved lock flag carried forward when saving slot edits.
var _preserved_locked: bool = false

## Preserved legacy `notes` string so V1/V2 notes are never lost on dialog save.
var _preserved_notes: String = ""
## Preserved immutable `framework_meta` carried forward when saving slot edits.
var _preserved_framework_meta: Dictionary = {}

## Preserved outgoing links fallback when editor widget is not yet initialized.
var _preserved_links: Array[Dictionary] = []
## Active chapter reference used to validate SEQ code uniqueness.
var _chapter_ref: Dictionary = {}

## Ordered list of selected KGB beat IDs (`1..55`).
var _selected_ids: Array[int] = []

## Beat IDs currently displayed inside the searchable ItemList picker.
var _filtered_ids: Array[int] = []

## True when the user toggled the full 55-beat catalog picker open.
var _catalog_expanded: bool = false

## True when a language switch arrived while the dialog was hidden.
var _localization_dirty: bool = false

## Header label showing human-readable coordinate (`A1 R1C1`).
var _coord_label: Label = null

## Editable sequence code field (`SEQ.`), inline error label, and lock checkbox.
var _seq_label: Label = null
var _seq_edit: LineEdit = null
var _seq_error_label: Label = null
var _lock_check: CheckBox = null

## Flow container displaying selected KGB beat chips with red remove buttons.
var _chips_flow: HFlowContainer = null

## Unified search/entry input for rapid beat ID or title entry.
var _beat_input: LineEdit = null

## Toggle button revealing or hiding the full 55-beat catalog list.
var _toggle_list_btn: Button = null

## Scrollable live autocomplete and full 55-beat catalog list.
var _beat_list: ItemList = null

## Custom title override controls.
var _custom_title_label: Label = null
var _custom_title_edit: LineEdit = null

## Color tag selector controls.
var _color_label: Label = null
var _color_option: OptionButton = null

## Synopsis controls.
var _notes_label: Label = null
var _notes_edit: TextEdit = null

## Searchable entity tag chip picker for characters, locations, items, and enemies.
var _entity_picker: VBoxContainer = null

## Outgoing links editor for authoring branching choices, conditions, and jumps.
var _links_editor: VBoxContainer = null

## Disables per-frame processing, builds the dialog UI, and binds live locale updates.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	min_size = Vector2i(520, 480)
	size = Vector2i(640, 680)
	_build_ui()
	FocusLifecycleCls.localize_dialog_buttons(self, "save_btn", "cancel_btn")
	confirmed.connect(_on_confirmed)
	if not Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.connect(_on_language_changed)


## Disconnects global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Refreshes all visible dialog labels, pickers, and chips on live EN/RU language switches.
func _on_language_changed(_lang_code: String) -> void:
	if not visible:
		FocusLifecycleCls.localize_dialog_buttons(self, "save_btn", "cancel_btn")
		_localization_dirty = true
		return
	_localization_dirty = false
	_apply_localization(true)

## Opens the dialog populated with `cell_data` and `suggested_seq` for `coord_key`.
func open_for_cell(
	coord_key: String,
	cell_data: Dictionary,
	suggested_seq: String,
	project_entities: Array = [],
	chapter: Dictionary = {},
	project: Dictionary = {}
) -> void:
	_coord_key = coord_key
	_chapter_ref = chapter
	_preserved_uid = str(cell_data.get("beat_uid", "")).strip_edges()
	_preserved_locked = bool(cell_data.get("locked", false))
	_preserved_notes = str(cell_data.get("notes", ""))
	_preserved_framework_meta = ProppArchetypeLinksCls.normalize_framework_meta(
		cell_data.get("framework_meta")
	)
	_preserved_links = ProjectSchemaCls.normalize_cell_links(cell_data.get("links"))
	_selected_ids = BeatMatrixCellCls.extract_beat_ids(cell_data)
	_catalog_expanded = false

	var pos: Vector3i = ScreenplayModelCls.parse_coord(coord_key)
	_coord_label.text = (
		"A%d R%dC%d" % [pos.x + 1, pos.y + 1, pos.z + 1] if pos.x >= 0 else coord_key
	)
	var existing_seq: String = str(cell_data.get("seq_code", "")).strip_edges()
	_seq_edit.text = existing_seq if not existing_seq.is_empty() else suggested_seq
	_seq_error_label.text = ""
	_seq_error_label.visible = false
	_lock_check.button_pressed = _preserved_locked
	_custom_title_edit.text = str(cell_data.get("custom_title", ""))
	_notes_edit.text = BeatCardColorsCls.get_cell_synopsis(cell_data)
	BeatCardColorsCls.populate_color_option(
		_color_option, false, BeatCardColorsCls.normalize_tag(cell_data.get("color_tag", ""))
	)
	_beat_input.text = ""
	if _entity_picker != null:
		_entity_picker.call(&"setup", project_entities, cell_data.get("entity_tags"))
	if _links_editor != null:
		var link_project: Dictionary = project
		if link_project.is_empty() and not chapter.is_empty():
			link_project = {"chapters": [chapter]}
		var ch_id: String = str(chapter.get("id", "")).strip_edges()
		_links_editor.call(&"setup", link_project, ch_id, _preserved_uid, _preserved_links)

	_localization_dirty = false
	_apply_localization(false)
	FocusLifecycleCls.open_modal(self, _beat_input)


## Populates a macro framework OptionButton preserving active framework ID and subtype.
static func populate_framework_dropdown(
	fw_opt: OptionButton,
	sub_opt: OptionButton,
	choices: Array[String]
) -> void:
	var prev_id: String = (
		str(fw_opt.get_item_metadata(fw_opt.selected)) if fw_opt.selected >= 0 else "none"
	)
	var prev_sub: String = (
		str(sub_opt.get_item_metadata(sub_opt.selected)) if sub_opt.selected >= 0 else ""
	)
	fw_opt.clear()
	var sel_idx: int = 0
	for idx: int in range(choices.size()):
		var fw_id: String = choices[idx]
		fw_opt.add_item(DataStore.get_framework_name(fw_id), idx)
		fw_opt.set_item_metadata(idx, fw_id)
		if fw_id == prev_id:
			sel_idx = idx
	fw_opt.select(sel_idx)
	populate_subtypes_for_framework(sub_opt, prev_id, prev_sub)


## Populates subtype dropdown (`All / General`, `Random`, plus localized framework entries).
static func populate_subtypes_for_framework(
	sub_opt: OptionButton,
	framework_id: String,
	target_subtype: String = ""
) -> void:
	sub_opt.clear()
	sub_opt.add_item(Loc.t("all_general"), 0)
	sub_opt.set_item_metadata(0, "")
	sub_opt.add_item(Loc.t("macro_random"), 1)
	sub_opt.set_item_metadata(1, "random")
	if framework_id == "none" or framework_id == "random":
		sub_opt.disabled = true
		sub_opt.select(0)
		return
	var items: Array[Dictionary] = DataStore.get_framework_subtypes(framework_id)
	var target_low: String = target_subtype.to_lower().strip_edges()
	var target_norm: String = target_low.replace("стадия ", "этап ")
	var sel_idx: int = 1 if target_low == "random" else 0
	for i: int in range(items.size()):
		var sub_id: String = str(items[i].get("id", ""))
		var label_str: String = str(items[i].get("label", sub_id))
		sub_opt.add_item(label_str, i + 2)
		sub_opt.set_item_metadata(i + 2, sub_id)
		if not target_low.is_empty():
			var label_low: String = label_str.to_lower()
			if (
				sub_id.to_lower() == target_low
				or label_low == target_low
				or label_low == target_norm
			):
				sel_idx = i + 2
	sub_opt.select(sel_idx)
	sub_opt.disabled = items.is_empty()


## Selects a macro framework and subtype in Stage 2 dropdowns.
static func select_framework_by_id(
	fw_opt: OptionButton,
	sub_opt: OptionButton,
	framework_id: String,
	target_subtype: String = ""
) -> void:
	var target: String = framework_id.to_lower().strip_edges()
	for idx: int in range(fw_opt.item_count):
		if str(fw_opt.get_item_metadata(idx)).to_lower() == target:
			fw_opt.select(idx)
			populate_subtypes_for_framework(sub_opt, target, target_subtype)
			return
	fw_opt.select(0)
	populate_subtypes_for_framework(sub_opt, "none", "")


## Populates the Formalist/Shklovsky craft lens dropdown preserving the active selection.
static func populate_craft_lens_dropdown(lens_opt: OptionButton, target_id: String = "") -> void:
	var prev_id: String = target_id.strip_edges().to_lower()
	if prev_id.is_empty() and lens_opt.selected >= 0:
		prev_id = str(lens_opt.get_item_metadata(lens_opt.selected)).strip_edges().to_lower()
	if prev_id.is_empty():
		prev_id = "none"
	lens_opt.clear()
	var lenses: Array[Dictionary] = AIBackend.PromptBuilder.get_available_craft_lenses(
		DataStore.language
	)
	var sel_idx: int = 0
	for idx: int in range(lenses.size()):
		var lid: String = str(lenses[idx].get("id", "none"))
		lens_opt.add_item(str(lenses[idx].get("label", lid)), idx)
		lens_opt.set_item_metadata(idx, lid)
		if lid.to_lower() == prev_id:
			sel_idx = idx
	if lens_opt.item_count > 0:
		lens_opt.select(sel_idx)


## Selects a craft lens item matching `lens_id` in `lens_opt`, falling back to `none`.
static func select_craft_lens_by_id(lens_opt: OptionButton, lens_id: String) -> void:
	var target: String = lens_id.strip_edges().to_lower()
	if target.is_empty():
		target = "none"
	for idx: int in range(lens_opt.item_count):
		if str(lens_opt.get_item_metadata(idx)).strip_edges().to_lower() == target:
			lens_opt.select(idx)
			return
	if lens_opt.item_count > 0:
		lens_opt.select(0)


## Reassigns sequential `chapter_num` values across a chapter dictionary array.
static func _renumber_chapters(chapters: Array) -> void:
	for i: int in range(chapters.size()):
		var item_var: Variant = chapters[i]
		if item_var is Dictionary:
			var ch_d: Dictionary = item_var
			ch_d["chapter_num"] = i + 1


## Rebuilds the chapter switcher dropdown and updates Up/Down/Delete button disabled states.
static func refresh_chapter_dropdown(
	opt: OptionButton,
	up_btn: BaseButton,
	dn_btn: BaseButton,
	dl_btn: BaseButton,
	project: Dictionary
) -> void:
	opt.clear()
	var ch_var: Variant = project.get("chapters")
	var chapters: Array = ch_var if ch_var is Array else []
	var active_id: String = str(project.get("active_chapter_id", ""))
	var sel_idx: int = 0
	for i: int in range(chapters.size()):
		var item_var: Variant = chapters[i]
		if not (item_var is Dictionary):
			continue
		var ch: Dictionary = item_var
		var ch_id: String = str(ch.get("id", ""))
		opt.add_item(str(ch.get("title", Loc.t("chapter_num_fmt") % (i + 1))), i)
		opt.set_item_metadata(i, ch_id)
		if ch_id == active_id:
			sel_idx = i
	if opt.item_count > 0:
		opt.select(sel_idx)
	if up_btn != null:
		up_btn.disabled = (sel_idx <= 0)
	if dn_btn != null:
		dn_btn.disabled = (sel_idx >= opt.item_count - 1)
	if dl_btn != null:
		dl_btn.disabled = (opt.item_count <= 1)


## Appends a new chapter to `project`, activates it, and returns its chapter ID.
static func add_chapter_to_project(project: Dictionary, title: String, mat: Dictionary) -> String:
	var ch_var: Variant = project.get("chapters")
	var chapters: Array = ch_var if ch_var is Array else []
	var new_ch: Dictionary = ProjectSchemaCls.create_chapter(
		chapters.size() + 1, title, int(mat.get("act_count", 3)),
		int(mat.get("cols_per_act", 3)), int(mat.get("rows", 4))
	)
	chapters.append(new_ch)
	project["chapters"] = chapters
	var new_id: String = str(new_ch.get("id", ""))
	project["active_chapter_id"] = new_id
	return new_id


## Moves the active chapter by `delta` (`-1` or `+1`), renumbers chapters, and reconciles SEQ codes.
static func move_chapter_in_project(project: Dictionary, delta: int) -> bool:
	var ch_var: Variant = project.get("chapters")
	if not (ch_var is Array):
		return false
	var chapters: Array = ch_var
	var idx: int = ProjectSchemaCls.find_chapter_index(
		project, str(project.get("active_chapter_id", ""))
	)
	var target: int = idx + delta
	if idx < 0 or target < 0 or target >= chapters.size():
		return false
	var tmp: Variant = chapters[idx]
	chapters[idx] = chapters[target]
	chapters[target] = tmp
	_renumber_chapters(chapters)
	if chapters[idx] is Dictionary:
		ScreenplayModelCls.reconcile_chapter_seqs(chapters[idx], project)
	if chapters[target] is Dictionary:
		ScreenplayModelCls.reconcile_chapter_seqs(chapters[target], project)
	return true


## Deletes the active chapter if more than one exists, prunes orphan scripts, and reconciles SEQ.
static func delete_active_chapter(project: Dictionary) -> Dictionary:
	var ch_var: Variant = project.get("chapters")
	if not (ch_var is Array):
		return {"ok": false}
	var chapters: Array = ch_var
	var idx: int = ProjectSchemaCls.find_chapter_index(
		project, str(project.get("active_chapter_id", ""))
	)
	if chapters.size() <= 1 or idx < 0:
		return {"ok": false}
	var cur_var: Variant = chapters[idx]
	var del_title: String = "Chapter"
	if cur_var is Dictionary:
		var cur_d: Dictionary = cur_var
		del_title = str(cur_d.get("title", "Chapter"))
	chapters.remove_at(idx)
	_renumber_chapters(chapters)
	for i: int in range(idx, chapters.size()):
		if chapters[i] is Dictionary:
			ScreenplayModelCls.reconcile_chapter_seqs(chapters[i], project)
	ProjectSchemaCls.prune_orphaned_beat_scripts(project)
	ProjectSchemaCls.prune_orphaned_beat_links(project)
	var next_var: Variant = chapters[clampi(idx, 0, chapters.size() - 1)]
	var next_id: String = "ch_1"
	if next_var is Dictionary:
		var next_d: Dictionary = next_var
		next_id = str(next_d.get("id", "ch_1"))
	project["active_chapter_id"] = next_id
	return {"ok": true, "deleted_title": del_title, "next_id": next_id}


## Returns the shared immutable StyleBoxFlat for Stage 1 Act header panels.
static func _get_act_header_box() -> StyleBoxFlat:
	if _act_header_box == null:
		_act_header_box = ThemeBuilder.make_flat_box(
			ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 10, 6
		)
	return _act_header_box


## Rebuilds Stage 1 vertical collapsible Act accordions with responsive HFlowContainer wrapping.
static func build_matrix_grid(
	acts_container: BoxContainer,
	matrix: Dictionary,
	cells: Dictionary,
	handler: Object,
	selected_coord_set: Dictionary = {},
	cells_by_coord: Dictionary = {},
	entity_map: Dictionary = {},
	view_opts: Dictionary = {},
	act_headers: Dictionary = {},
	act_bodies: Dictionary = {}
) -> Dictionary:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(acts_container)
	cells_by_coord.clear()
	act_headers.clear()
	act_bodies.clear()
	for child: Node in acts_container.get_children():
		acts_container.remove_child(child)
		child.queue_free()
	var act_count: int = clampi(int(matrix.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(matrix.get("cols_per_act", 3)), 1, 6)
	var act_counts: Array[int] = BeatMatrixOpsCls.ensure_act_slot_counts(matrix)
	var placed: int = 0
	var focus_coord: String = str(view_opts.get("focus_coord", ""))
	var bt_count: int = 0
	var hdr_box: StyleBoxFlat = _get_act_header_box()
	var getter_cb: Callable = Callable(handler, &"_get_selected_coords")
	var collapsed_var: Variant = view_opts.get("collapsed_acts")
	var collapsed_acts: Dictionary = collapsed_var if collapsed_var is Dictionary else {}
	var search_q: String = str(view_opts.get("search_query", "")).strip_edges()
	var color_f: String = BeatCardColorsCls.normalize_tag(view_opts.get("color_filter", ""))
	var is_filtering: bool = not search_q.is_empty() or not color_f.is_empty()
	for act_idx: int in range(act_count):
		var is_collapsed: bool = bool(collapsed_acts.get(act_idx, false))
		var act_col: VBoxContainer = VBoxContainer.new()
		act_col.add_theme_constant_override(&"separation", 6)
		act_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		acts_container.add_child(act_col)
		var hdr: PanelContainer = PanelContainer.new()
		hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_theme_stylebox_override(&"panel", hdr_box)
		var hdr_row: HBoxContainer = HBoxContainer.new()
		hdr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_row.add_theme_constant_override(&"separation", 8)
		hdr.add_child(hdr_row)
		var hdr_btn: Button = Button.new()
		hdr_btn.flat = true
		hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hdr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_btn.clip_text = true
		hdr_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hdr_btn.tooltip_text = Loc.t("collapse_act_tip")
		hdr_btn.add_theme_font_size_override(&"font_size", 14)
		hdr_btn.pressed.connect(Callable(handler, &"_on_act_collapse_toggled").bind(act_idx))
		var can_drop_act: Callable = Callable(handler, &"_can_drop_on_act_header").bind(act_idx)
		var drop_act: Callable = Callable(handler, &"_drop_on_act_header").bind(act_idx)
		hdr.set_drag_forwarding(Callable(), can_drop_act, drop_act)
		hdr_btn.set_drag_forwarding(Callable(), can_drop_act, drop_act)
		FocusLifecycleCls.tag_list_control(hdr_btn, "act_%d_hdr" % act_idx, "header")
		hdr_row.add_child(hdr_btn)
		var add_btn: Button = Button.new()
		add_btn.text = Loc.t("add_beat_slot_btn")
		add_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		add_btn.pressed.connect(Callable(handler, &"_on_add_beat_slot_requested").bind(act_idx))
		FocusLifecycleCls.tag_list_control(add_btn, "act_%d_add" % act_idx, "add")
		hdr_row.add_child(add_btn)
		act_col.add_child(hdr)
		var body_flow: HFlowContainer = HFlowContainer.new()
		body_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body_flow.add_theme_constant_override(&"h_separation", 8)
		body_flow.add_theme_constant_override(&"v_separation", 8)
		body_flow.visible = not is_collapsed
		act_col.add_child(body_flow)
		act_headers[act_idx] = hdr_btn
		act_bodies[act_idx] = body_flow
		var slot_count: int = act_counts[act_idx] if act_idx < act_counts.size() else 1
		var can_del: bool = slot_count > 1
		var act_filled: int = 0
		for slot_idx: int in range(slot_count):
			var row_idx: int = slot_idx / cols_per_act
			var col_idx: int = slot_idx % cols_per_act
			var key: String = BeatMatrixOpsCls.slot_index_to_coord(act_idx, slot_idx, cols_per_act)
			var c_var: Variant = cells.get(key)
			var c_dict: Dictionary = c_var if c_var is Dictionary else {}
			var cell_w: Control = BeatMatrixCellCls.new()
			body_flow.add_child(cell_w)
			cells_by_coord[key] = cell_w
			cell_w.set(&"selected_coords_getter", getter_cb)
			cell_w.call(
				&"setup", act_idx, row_idx, col_idx, c_dict,
				selected_coord_set.has(key), can_del, entity_map
			)
			if not focus_coord.is_empty() and key == focus_coord:
				cell_w.call_deferred(&"grab_focus")
			cell_w.connect(&"edit_requested", Callable(handler, &"_on_cell_edit_requested"))
			cell_w.connect(&"lock_toggled", Callable(handler, &"_on_cell_lock_toggled"))
			cell_w.connect(&"clear_requested", Callable(handler, &"_on_cell_clear_requested"))
			cell_w.connect(&"delete_slot_requested", Callable(handler, &"_on_delete_slot_requested"))
			cell_w.connect(&"cell_clicked", Callable(handler, &"_on_cell_clicked"))
			cell_w.connect(&"multi_cells_dropped", Callable(handler, &"_on_multi_cells_dropped"))
			cell_w.connect(&"inline_edited", Callable(handler, &"_on_cell_inline_edited"))
			cell_w.connect(&"color_tag_changed", Callable(handler, &"_on_cell_color_tag_changed"))
			cell_w.connect(
				&"inspect_requested", Callable(handler, &"_on_inspect_beat_requested")
			)
			cell_w.connect(
				&"script_requested", Callable(handler, &"_on_cell_script_requested")
			)
			cell_w.connect(
				&"bank_card_dropped", Callable(handler, &"_on_bank_card_dropped_on_cell")
			)
			cell_w.connect(
				&"cell_moved_or_swapped", Callable(handler, &"_on_cell_moved_or_swapped")
			)
			var filled: bool = bool(cell_w.get(&"is_filled"))
			if filled:
				placed += 1
				act_filled += 1
				if BeatMatrixCellCls.extract_beat_ids(c_dict).has(31):
					bt_count += 1
			if is_filtering:
				cell_w.visible = filled and BeatCardColorsCls.cell_matches_filter(
					c_dict, search_q, color_f
				)
		hdr_btn.text = format_act_header_text(act_idx, act_filled, is_collapsed)
	FocusLifecycleCls.restore_list_focus(acts_container, focus_state)
	return {"placed": placed, "has_bt": bt_count > 0, "bt_count": bt_count}


## Formats localized Act accordion header text with collapse indicator and filled beat count.
static func format_act_header_text(act_idx: int, act_filled: int, is_collapsed: bool) -> String:
	var act_tmpl: String = Loc.t("act_hdr_fmt")
	var act_name: String = (
		act_tmpl % (act_idx + 1) if act_tmpl.contains("%d") else "Act %d" % (act_idx + 1)
	)
	var beats_lbl: String = _fmt_act_beats_count(act_filled)
	return "%s %s — %s" % ["▸" if is_collapsed else "▾", act_name, beats_lbl]


## Formats localized beat count label for Stage 1 Act accordion header.
static func _fmt_act_beats_count(count: int) -> String:
	var tmpl: String = Loc.t("beats_summary_fmt")
	if tmpl != "beats_summary_fmt" and tmpl.contains("%d"):
		return tmpl % count
	return "%d beats" % count


## Builds Markdown treatment text for a single chapter's beat sequence and story text.
static func build_chapter_md_export(
	stem: String,
	chapter_title: String,
	matrix: Dictionary,
	story_text: String
) -> String:
	var lines: Array[String] = ["# %s — %s" % [stem, chapter_title], "", "## Beat Sequence"]
	var seq: Array[Dictionary] = BeatMatrixCellCls.collect_sequence(matrix)
	for idx: int in range(seq.size()):
		var row: Dictionary = seq[idx]
		var heading: String = ScreenplayModelCls.format_beat_heading(
			str(row.get("seq_code", "")), str(row.get("custom_title", "")),
			BeatMatrixCellCls.extract_beat_ids(row), DataStore.language
		)
		var note: String = BeatCardColorsCls.get_cell_synopsis(row).strip_edges()
		lines.append("%d. [%s] %s%s" % [
			idx + 1, str(row.get("coord", "")), heading, "" if note.is_empty() else " — " + note
		])
	if not story_text.is_empty():
		lines.append_array(["", "## Story Treatment (IF / BUT / THEREFORE)", story_text])
	return "\n".join(lines)


## Applies a legacy saved session dictionary into the shared Bible and active chapter.
static func apply_legacy_session(
	data: Dictionary,
	bible: Dictionary,
	ch: Dictionary,
	mat: Dictionary
) -> void:
	ch["framework_id"] = str(data.get("framework_id", "none"))
	ch["subtype"] = str(data.get("subtype", ""))
	var lore_var: Variant = data.get("lore")
	var lore: Dictionary = lore_var if lore_var is Dictionary else {}
	for k: String in ["characters", "world", "items", "enemies", "protagonist", "tone_constraints"]:
		if lore.has(k):
			bible[k] = str(lore.get(k, ""))
	ch["mission"] = str(lore.get("story_mission", data.get("context", "")))
	var seq_var: Variant = data.get("sequence")
	mat["cells"] = DataStore.Tools.sequence_to_cells(
		seq_var if seq_var is Array else [], clampi(int(mat.get("act_count", 3)), 1, 5),
		clampi(int(mat.get("cols_per_act", 3)), 1, 6), maxi(1, int(mat.get("rows", 4)))
	)
	ch["prompt_text"] = str(data.get("prompt_text", ""))
	ch["story_text"] = str(data.get("story_text", ""))
	var saved_lens: String = str(data.get("craft_lens_id", "none")).strip_edges()
	ch["craft_lens_id"] = "none" if saved_lens.is_empty() else saved_lens
	ch["include_beat_examples"] = bool(data.get("include_beat_examples", false))
	if data.has("backtracking_mods"):
		ch["backtracking_mods"] = DataStore.normalize_backtracking_mods(
			data.get("backtracking_mods")
		)


## Applies EN/RU text labels, placeholders, and tooltips across the Beat Studio scene tree.
static func apply_studio_localization(root: Node, ch_name_edit: LineEdit) -> void:
	for pair: Array in [
		["ChapterLabel", "chapter_lbl"], ["AddChapterBtn", "add_chapter_btn"],
		["RenameChapterBtn", "rename_chapter_btn"], ["DeleteChapterBtn", "delete_btn"],
		["UndoBtn", "undo_btn"], ["RedoBtn", "redo_btn"], ["Stage1Btn", "stage_1_btn"],
		["Stage2Btn", "stage_2_btn"], ["Stage3Btn", "stage_3_btn"], ["ActsLabel", "acts_lbl"],
		["ClearMatrixBtn", "clear_matrix_btn"], ["SaveProjectBtn", "save_project_btn"],
		["BankHeader", "beat_bank_hdr"], ["CountLabel", "beats_count_lbl"],
		["MergeLabel", "merge_pct_lbl"], ["RollBankBtn", "roll_to_bank_btn"],
		["ClearBankBtn", "clear_bank_btn"], ["BacktrackingHeader", "backtracking_drawer_title"],
		["ApproveBeatsBtn", "approve_beats_btn"], ["GameBibleHeader", "game_bible_hdr"],
		["CharactersLabel", "characters_lbl"], ["WorldLabel", "world_setting_lbl"],
		["ItemsLabel", "items_lbl"], ["EnemiesLabel", "enemies_factions_lbl"],
		["ProtagonistLabel", "protagonist_lbl"], ["ToneLabel", "tone_constraints_lbl"],
		["StrictLoreCheck", "strict_lore_check"], ["StoryMissionLabel", "chapter_mission_hdr"],
		["MacroLabel", "macro_framework_lbl"], ["SubtypeLabel", "macro_subtype_lbl"],
		["AcceptWorldBtn", "accept_world_btn"], ["PromptPreviewLabel", "prompt_preview_lbl"],
		["RebuildPromptBtn", "rebuild_prompt_btn"], ["CopyPromptBtn", "copy_prompt_btn"],
		["StartWritingBtn", "start_writing_btn"],
		["OutputTitle", "narrative_output_lbl"], ["StopBtn", "stop_btn"], ["CopyBtn", "copy_btn"],
		["SaveSessionBtn", "save_session_btn"], ["LoadSessionBtn", "load_session_btn"],
		["ExportMdBtn", "export_md_btn"], ["ExportOnePageGddBtn", "export_one_page_gdd_btn"]
	]:
		root.get_node(NodePath("%" + str(pair[0]))).set(&"text", Loc.t(str(pair[1])))
	for pair: Array in [
		["CharactersEdit", "characters_ph"], ["WorldEdit", "world_ph"], ["ItemsEdit", "items_ph"],
		["EnemiesEdit", "enemies_ph"], ["ProtagonistEdit", "protagonist_ph"],
		["ToneEdit", "tone_ph"], ["StoryMissionEdit", "story_mission_ph"],
		["PromptEdit", "prompt_ph"], ["SessionNameEdit", "session_name_ph"]
	]:
		root.get_node(NodePath("%" + str(pair[0]))).set(&"placeholder_text", Loc.t(str(pair[1])))
	ch_name_edit.placeholder_text = Loc.t("chapter_name_ph")
	root.get_node(NodePath("%AddBeatBtn")).set(&"text", "+1")
	root.get_node(NodePath("%Add5BeatsBtn")).set(&"text", "+5")
	var macro_lbl: Node = root.get_node_or_null(NodePath("%MacroLabel"))
	if macro_lbl is Label:
		ThemeBuilder.set_label_tooltip(macro_lbl as Label, Loc.t("macro_tooltip"))
	root.get_node(NodePath("%FrameworkOption")).set(&"tooltip_text", Loc.t("macro_tooltip"))
	var subtype_lbl: Node = root.get_node_or_null(NodePath("%SubtypeLabel"))
	if subtype_lbl is Label:
		ThemeBuilder.set_label_tooltip(subtype_lbl as Label, Loc.t("subtype_tooltip"))
	root.get_node(NodePath("%SubtypeOption")).set(&"tooltip_text", Loc.t("subtype_tooltip"))
	var lens_lbl: Node = root.get_node_or_null(NodePath("%CraftLensLabel"))
	if lens_lbl is Label:
		var lens_label: Label = lens_lbl as Label
		lens_label.text = Loc.t("craft_lens_lbl")
		ThemeBuilder.set_label_tooltip(lens_label, Loc.t("craft_lens_tooltip"))
	var lens_opt: Node = root.get_node_or_null(NodePath("%CraftLensOption"))
	if lens_opt != null:
		lens_opt.set(&"tooltip_text", Loc.t("craft_lens_tooltip"))
	var rich_chk: Node = root.get_node_or_null(NodePath("%RichBeatExamplesCheck"))
	if rich_chk != null:
		rich_chk.set(&"text", Loc.t("rich_beat_examples_check"))
		rich_chk.set(&"tooltip_text", Loc.t("rich_beat_examples_tooltip"))
	var rows_node: Node = root.get_node_or_null(NodePath("%RowsLabel"))
	if rows_node != null:
		rows_node.set(&"text", Loc.t("rows_lbl"))
	var hint_node: Node = root.get_node_or_null(NodePath("%MultiSelectHint"))
	if hint_node != null:
		hint_node.set(&"text", ShortcutHelperCls.format_shortcut(Loc.t("multi_select_hint")))
	var sel_count_node: Node = root.get_node_or_null(NodePath("%SelectionCountLabel"))
	if sel_count_node != null:
		sel_count_node.set(
			&"text", BeatCardColorsCls.fmt_loc_int("selection_count_fmt", 0, "0 selected")
		)
	var bank_empty_lbl: Node = root.get_node_or_null(NodePath("%BankEmptyDropLabel"))
	if bank_empty_lbl != null:
		bank_empty_lbl.set(&"text", Loc.t("bank_empty_drop_idle"))
	var search_node: Node = root.get_node_or_null(NodePath("%MatrixSearchEdit"))
	if search_node != null:
		search_node.set(&"placeholder_text", Loc.t("matrix_search_ph"))
	var bulk_bank: Node = root.get_node_or_null(NodePath("%BulkBankBtn"))
	if bulk_bank != null:
		bulk_bank.set(&"text", Loc.t("bulk_send_bank_btn"))
		bulk_bank.set(&"tooltip_text", Loc.t("bulk_send_bank_tip"))
	var bulk_color: Node = root.get_node_or_null(NodePath("%BulkColorBtn"))
	if bulk_color is MenuButton:
		var mb: MenuButton = bulk_color
		mb.text = Loc.t("bulk_color_btn")
		mb.tooltip_text = Loc.t("bulk_color_tip")
		BeatCardColorsCls.populate_color_popup(mb.get_popup())
	var col_opt: Node = root.get_node_or_null(NodePath("%ColorFilterOption"))
	if col_opt is OptionButton:
		var opt: OptionButton = col_opt
		var prev_tag: String = (
			str(opt.get_item_metadata(opt.selected)) if opt.selected >= 0 else ""
		)
		BeatCardColorsCls.populate_color_option(opt, true, prev_tag)


## Populates the 14 Backtracking Modifiers checkboxes for Beat #31 and returns references.
static func populate_backtracking_checklist(list_node: VBoxContainer) -> Array[CheckBox]:
	for child: Node in list_node.get_children():
		list_node.remove_child(child)
		child.queue_free()
	var out: Array[CheckBox] = []
	var entries: Array[Dictionary] = DataStore.get_backtracking_option_entries()
	for idx: int in range(entries.size()):
		var entry: Dictionary = entries[idx]
		var cb: CheckBox = CheckBox.new()
		cb.text = str(entry.get("label", ""))
		cb.set_meta(BACKTRACKING_ID_META, str(entry.get("id", "")))
		cb.button_pressed = (idx < 3)
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_node.add_child(cb)
		out.append(cb)
	return out


## Moves a bank card into `target_coord`, returning any displaced filled cell to `bank` with UID.
static func place_bank_card_on_cell(
	project: Dictionary,
	ch: Dictionary,
	cells: Dictionary,
	bank: Array,
	card_idx: int,
	target_coord: String,
	displaced_uid: String
) -> bool:
	var card_var: Variant = bank[card_idx]
	if not (card_var is Dictionary):
		return false
	var card: Dictionary = card_var
	bank.remove_at(card_idx)
	var old_var: Variant = cells.get(target_coord)
	if old_var is Dictionary:
		var old_d: Dictionary = old_var
		if BeatMatrixCellCls.is_cell_filled_dict(old_d):
			bank.insert(card_idx, BeatMatrixOpsCls.build_bank_card_from_cell(old_d, displaced_uid))
		cells.erase(target_coord)
	var custom_title: String = str(card.get("custom_title", "")).strip_edges()
	var beat_uid: String = str(card.get("beat_uid", "")).strip_edges()
	if beat_uid.is_empty():
		beat_uid = ProjectSchemaCls.next_beat_uid(project)
	var seq: String = str(card.get("seq_code", "")).strip_edges()
	if seq.is_empty():
		seq = ScreenplayModelCls.allocate_seq_code_for_coord(ch, target_coord, project)
	var synopsis: String = BeatCardColorsCls.get_cell_synopsis(card)
	var new_cell: Dictionary = {
		"beat_uid": beat_uid, "seq_code": seq, "custom_title": custom_title,
		"beat_ids": BeatMatrixCellCls.extract_beat_ids(card),
		"synopsis": synopsis,
		"notes": str(card.get("notes", "")),
		"color_tag": BeatCardColorsCls.normalize_tag(card.get("color_tag", "")),
		"locked": bool(card.get("locked", false)),
		"is_custom": not custom_title.is_empty(),
		"entity_tags": EntityRegistryCls.normalize_entity_tags(card.get("entity_tags")),
		"links": ProjectSchemaCls.normalize_cell_links(card.get("links"))
	}
	ProppArchetypeLinksCls.copy_framework_meta(card, new_cell)
	cells[target_coord] = new_cell
	return true


## Returns a filled matrix cell at `from_coord` to `bank` preserving all card metadata.
static func return_cell_to_bank(
	cells: Dictionary,
	bank: Array,
	from_coord: String,
	bank_card_uid: String
) -> bool:
	var cell_var: Variant = cells.get(from_coord)
	if not (cell_var is Dictionary):
		return false
	var cell: Dictionary = cell_var
	cells.erase(from_coord)
	bank.append(BeatMatrixOpsCls.build_bank_card_from_cell(cell, bank_card_uid))
	return true


## Moves or swaps two cells inside `cells` preserving `beat_uid` and reconciling `seq_code`.
static func swap_or_move_cells(
	cells: Dictionary,
	from_coord: String,
	to_coord: String,
	chapter: Dictionary = {}
) -> bool:
	if not cells.has(from_coord):
		return false
	var from_data: Variant = cells.get(from_coord)
	if cells.has(to_coord):
		cells[from_coord] = cells.get(to_coord)
		cells[to_coord] = from_data
	else:
		cells[to_coord] = from_data
		cells.erase(from_coord)
	if not chapter.is_empty():
		ScreenplayModelCls.reconcile_chapter_seqs(chapter)
	else:
		var ch_num: int = _infer_chapter_num(cells)
		ScreenplayModelCls.reconcile_chapter_seqs({"chapter_num": ch_num, "matrix": {"cells": cells}})
	return true


## Infers chapter number (`>= 1`) from cell SEQ prefixes when `chapter` is omitted.
static func _infer_chapter_num(cells: Dictionary) -> int:
	var min_num: int = -1
	for c_var: Variant in cells.values():
		if not (c_var is Dictionary):
			continue
		var c_dict: Dictionary = c_var
		var num: int = ScreenplayModelCls.parse_seq_num(str(c_dict.get("seq_code", "")))
		if num >= 100 and (min_num < 0 or num < min_num):
			min_num = num
	if min_num >= ScreenplayModelCls.CHAPTER_SEQ_STRIDE:
		return maxi(1, min_num / ScreenplayModelCls.CHAPTER_SEQ_STRIDE)
	return maxi(1, min_num / 100) if min_num >= 100 else 1


## Resolves `random` macro/subtype selections and assembles Stage 3 AI prompt preview.
static func resolve_and_assemble_prompt(
	fw_opt: OptionButton,
	sub_opt: OptionButton,
	matrix: Dictionary,
	lore: Dictionary,
	bt_mods: Array[String],
	random_ids: Array[String],
	resolve_ui: bool,
	craft_lens_id: String = "",
	include_beat_examples: bool = false
) -> Dictionary:
	var fw_id: String = str(fw_opt.get_item_metadata(maxi(0, fw_opt.selected)))
	if fw_id == "random":
		fw_id = random_ids[randi() % random_ids.size()]
		if resolve_ui:
			select_framework_by_id(fw_opt, sub_opt, fw_id, "random")
	var sub_idx: int = sub_opt.selected
	var sub_str: String = "" if sub_idx < 0 else str(sub_opt.get_item_metadata(sub_idx))
	if sub_str == "random" and sub_opt.item_count > 2:
		var pick: int = randi_range(2, sub_opt.item_count - 1)
		sub_str = str(sub_opt.get_item_metadata(pick))
		if resolve_ui:
			sub_opt.select(pick)
	var sub_lbl: String = (
		sub_opt.get_item_text(sub_opt.selected)
		if (not sub_str.is_empty() and sub_opt.selected >= 2) else sub_str
	)
	var seq_rows: Array[Dictionary] = BeatMatrixCellCls.collect_sequence(matrix)
	var ent_map: Dictionary = EntityRegistryCls.build_entity_map({"bible": lore})
	for row: Dictionary in seq_rows:
		var res_tags: Dictionary = EntityRegistryCls.resolve_entity_tags(
			ent_map, row.get("entity_tags")
		)
		row["entity_names"] = res_tags.get("entity_names", [])
		row["entity_slugs"] = res_tags.get("entity_slugs", [])
	var assembled: Dictionary = AIBackend.assemble_full_prompt(
		seq_rows, lore, fw_id, sub_str, bt_mods,
		DataStore.language, craft_lens_id, include_beat_examples
	)
	var arg: String = "%s%s" % [
		DataStore.get_framework_name(fw_id), "" if sub_lbl.is_empty() else " / " + sub_lbl
	]
	if not craft_lens_id.is_empty() and craft_lens_id.to_lower() != "none":
		arg += " | Lens: %s" % craft_lens_id
	return {"prompt": str(assembled.get("combined_preview", "")), "summary": arg}


## Instantiates, configures, and connects a single Beat Bank card inside `bank_list`.
static func _create_bank_card(
	bank_list: VBoxContainer,
	card_data: Dictionary,
	bank_card_script: GDScript,
	handler: Object
) -> Control:
	var w: Control = bank_card_script.new()
	bank_list.add_child(w)
	w.call(&"setup", card_data)
	var uid: String = str(card_data.get("uid", ""))
	if not uid.is_empty():
		FocusLifecycleCls.tag_list_control(w, uid, "card")
	w.connect(&"lock_toggled", Callable(handler, &"_on_bank_lock_toggled"))
	w.connect(&"remove_requested", Callable(handler, &"_on_bank_remove_requested"))
	w.connect(&"inspect_requested", Callable(handler, &"_on_inspect_beat_requested"))
	w.connect(&"matrix_cell_dropped", Callable(handler, &"_on_matrix_cell_returned_to_bank"))
	w.connect(&"multi_cells_dropped", Callable(handler, &"_on_multi_cells_returned_to_bank"))
	w.connect(&"inline_edited", Callable(handler, &"_on_bank_card_inline_edited"))
	return w


## Appends a single Beat Bank card widget into `bank_list` and registers it by UID.
static func append_bank_card(
	bank_list: VBoxContainer,
	bank_cards_by_uid: Dictionary,
	card_data: Dictionary,
	bank_card_script: GDScript,
	handler: Object
) -> void:
	var w: Control = _create_bank_card(bank_list, card_data, bank_card_script, handler)
	var uid: String = str(card_data.get("uid", ""))
	if not uid.is_empty():
		bank_cards_by_uid[uid] = w


## Removes and frees a single Beat Bank card widget by UID without touching siblings.
static func remove_bank_card(
	bank_list: VBoxContainer,
	bank_cards_by_uid: Dictionary,
	uid: String,
	fallback_focus: Control = null
) -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(bank_list)
	var card_var: Variant = bank_cards_by_uid.get(uid)
	bank_cards_by_uid.erase(uid)
	if is_instance_valid(card_var) and card_var is Node:
		var card_node: Node = card_var
		if card_node.get_parent() == bank_list:
			bank_list.remove_child(card_node)
		card_node.queue_free()
	FocusLifecycleCls.restore_list_focus(bank_list, focus_state, fallback_focus)


## Updates bank UI in-place after a drop onto a matrix cell; returns false if rebuild needed.
static func update_bank_after_drop(
	bank_list: VBoxContainer,
	bank_cards_by_uid: Dictionary,
	bank: Array,
	card_idx: int,
	old_uid: String,
	displaced_uid: String,
	fallback_focus: Control = null
) -> bool:
	if card_idx < bank.size() and bank[card_idx] is Dictionary:
		var slot_d: Dictionary = bank[card_idx]
		if str(slot_d.get("uid", "")) == displaced_uid:
			var card_var: Variant = bank_cards_by_uid.get(old_uid)
			bank_cards_by_uid.erase(old_uid)
			if is_instance_valid(card_var) and card_var is Control:
				var card_w: Control = card_var
				card_w.call(&"setup", slot_d)
				if not displaced_uid.is_empty():
					FocusLifecycleCls.tag_list_control(card_w, displaced_uid, "card")
				bank_cards_by_uid[displaced_uid] = card_w
				return true
			return false
	remove_bank_card(bank_list, bank_cards_by_uid, old_uid, fallback_focus)
	return true


## Builds a compact bank card list from `bank` connected to handlers on `handler`.
static func build_bank_cards(
	bank_list: VBoxContainer,
	bank: Array,
	bank_card_script: GDScript,
	handler: Object,
	bank_cards_by_uid: Dictionary = {}
) -> void:
	bank_cards_by_uid.clear()
	for child: Node in bank_list.get_children():
		bank_list.remove_child(child)
		child.queue_free()
	for card_var: Variant in bank:
		if not (card_var is Dictionary):
			continue
		var card_d: Dictionary = card_var
		var w: Control = _create_bank_card(bank_list, card_d, bank_card_script, handler)
		var uid: String = str(card_d.get("uid", ""))
		if not uid.is_empty():
			bank_cards_by_uid[uid] = w

## Builds all dialog controls inside a scrollable root VBoxContainer.
func _build_ui() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)

	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override(&"margin_right", 8)
	scroll.add_child(pad)

	var root: VBoxContainer = VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override(&"separation", 8)
	pad.add_child(root)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 8)
	root.add_child(hdr_row)

	_coord_label = Label.new()
	_coord_label.add_theme_font_size_override(&"font_size", 15)
	_coord_label.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	hdr_row.add_child(_coord_label)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_row.add_child(spacer)

	_seq_label = Label.new()
	_seq_label.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_WARN)
	hdr_row.add_child(_seq_label)

	_seq_edit = LineEdit.new()
	_seq_edit.custom_minimum_size = Vector2(96, 0)
	_seq_edit.placeholder_text = "0100"
	_seq_edit.text_changed.connect(func(_t: String) -> void: _seq_error_label.visible = false)
	hdr_row.add_child(_seq_edit)

	_lock_check = CheckBox.new()
	hdr_row.add_child(_lock_check)
	_seq_error_label = Label.new()
	_seq_error_label.visible = false
	_seq_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_seq_error_label.add_theme_font_size_override(&"font_size", 12)
	_seq_error_label.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)
	root.add_child(_seq_error_label)

	var input_row: HBoxContainer = HBoxContainer.new()
	input_row.add_theme_constant_override(&"separation", 6)
	root.add_child(input_row)

	_beat_input = LineEdit.new()
	_beat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beat_input.gui_input.connect(_on_beat_input_gui_input)
	_beat_input.text_changed.connect(_on_beat_input_changed)
	_beat_input.text_submitted.connect(_on_beat_input_submitted)
	input_row.add_child(_beat_input)

	_toggle_list_btn = Button.new()
	_toggle_list_btn.pressed.connect(_on_toggle_list_pressed)
	input_row.add_child(_toggle_list_btn)

	_beat_list = ItemList.new()
	_beat_list.custom_minimum_size = Vector2(0, 150)
	_beat_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_beat_list.visible = false
	_beat_list.item_clicked.connect(_on_beat_list_clicked)
	_beat_list.item_activated.connect(_on_beat_list_activated)
	FocusLifecycleCls.wire_dropdown_list_escape(
		_beat_list, _beat_input, _on_beat_list_escaped
	)
	root.add_child(_beat_list)

	_custom_title_label = Label.new()
	root.add_child(_custom_title_label)

	_custom_title_edit = LineEdit.new()
	_custom_title_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(_custom_title_edit)
	FocusLifecycleCls.register_dialog_line_edits(self, [_seq_edit, _custom_title_edit])

	_chips_flow = HFlowContainer.new()
	_chips_flow.add_theme_constant_override(&"h_separation", 6)
	_chips_flow.add_theme_constant_override(&"v_separation", 6)
	root.add_child(_chips_flow)

	var color_row: HBoxContainer = HBoxContainer.new()
	color_row.add_theme_constant_override(&"separation", 8)
	root.add_child(color_row)

	_color_label = Label.new()
	color_row.add_child(_color_label)

	_color_option = OptionButton.new()
	_color_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_row.add_child(_color_option)

	_entity_picker = EntityTagPickerCls.new()
	root.add_child(_entity_picker)

	_notes_label = Label.new()
	root.add_child(_notes_label)

	_notes_edit = TextEdit.new()
	_notes_edit.custom_minimum_size = Vector2(0, 76)
	_notes_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_notes_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	TextEditFocusHelperCls.install_tab_traversal(_notes_edit)
	root.add_child(_notes_edit)

	_links_editor = BeatLinksEditorCls.new()
	root.add_child(_links_editor)

## Updates localized labels, placeholders, pickers, chips, and button text from [Loc].
func _apply_localization(refresh_children: bool = true) -> void:
	if _seq_label == null:
		return
	title = Loc.t("edit_cell_title")
	FocusLifecycleCls.localize_dialog_buttons(self, "save_btn", "cancel_btn")
	_seq_label.text = Loc.t("seq_code_lbl")
	_lock_check.text = Loc.t("lock_seq_chk")
	_lock_check.tooltip_text = Loc.t("beat_lock_tip")
	_beat_input.placeholder_text = Loc.t("beat_input_ph")
	_custom_title_label.text = Loc.t("custom_title_lbl")
	_custom_title_edit.placeholder_text = Loc.t("custom_title_ph")
	_custom_title_edit.tooltip_text = Loc.t("use_custom_title_hint")
	_color_label.text = Loc.t("color_tag_lbl")
	if refresh_children and _color_option != null and _color_option.item_count > 0:
		var cur_color: String = (
			BeatCardColorsCls.normalize_tag(_color_option.get_item_metadata(_color_option.selected))
			if _color_option.selected >= 0 else ""
		)
		BeatCardColorsCls.populate_color_option(_color_option, false, cur_color)
	_notes_label.text = Loc.t("card_synopsis_lbl")
	_notes_edit.placeholder_text = Loc.t("synopsis_ph")
	if refresh_children:
		if _entity_picker != null:
			_entity_picker.call(&"apply_localization")
		if _links_editor != null:
			_links_editor.call(&"apply_localization")
	_update_toggle_btn_text()
	_rebuild_chips()
	_update_picker_list(_beat_input.text)

## Refreshes the `+ Add` / `Hide List` button label based on catalog state.
func _update_toggle_btn_text() -> void:
	_toggle_list_btn.text = (
		Loc.t("hide_list_btn") if _catalog_expanded else "+ " + Loc.t("add_from_list_btn")
	)

## Rebuilds selected KGB beat pill chips with crimson `✕` remove buttons.
func _rebuild_chips() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_chips_flow)
	for child: Node in _chips_flow.get_children():
		child.queue_free()
	_chips_flow.visible = not _selected_ids.is_empty()
	for beat_id: int in _selected_ids:
		var pill: PanelContainer = PanelContainer.new()
		pill.add_theme_stylebox_override(
			&"panel",
			ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.ACCENT, 12, 8, 3)
		)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 6)
		pill.add_child(row)

		var lbl: Label = Label.new()
		lbl.text = "#%d %s" % [beat_id, DataStore.get_beat_title(beat_id)]
		lbl.add_theme_font_size_override(&"font_size", 12)
		row.add_child(lbl)

		var rm_btn: Button = Button.new()
		rm_btn.text = "✕"
		rm_btn.add_theme_font_size_override(&"font_size", 12)
		_style_crimson_button(rm_btn)
		FocusLifecycleCls.tag_list_control(rm_btn, str(beat_id), "remove")
		rm_btn.pressed.connect(_on_remove_chip_pressed.bind(beat_id))
		row.add_child(rm_btn)
		_chips_flow.add_child(pill)
	FocusLifecycleCls.restore_list_focus(_chips_flow, focus_state, _beat_input)

## Styles a compact button with bold crimson fill and crisp white text.
func _style_crimson_button(btn: Button) -> void:
	var n_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		Color(0.72549, 0.109804, 0.109804, 1.0), Color(0.862745, 0.14902, 0.14902, 1.0), 4, 5, 1
	)
	var h_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		Color(0.862745, 0.149020, 0.149020, 1.0), Color(0.972549, 0.443137, 0.443137, 1.0), 4, 5, 1
	)
	var p_box: StyleBoxFlat = ThemeBuilder.make_flat_box(
		Color(0.6, 0.105882, 0.105882, 1.0), Color(0.72549, 0.109804, 0.109804, 1.0), 4, 5, 1
	)
	btn.add_theme_stylebox_override(&"normal", n_box)
	btn.add_theme_stylebox_override(&"hover", h_box)
	btn.add_theme_stylebox_override(&"pressed", p_box)
	btn.add_theme_stylebox_override(&"focus", ThemeBuilder.make_focus_box(4, 1.0))
	for col_key: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		btn.add_theme_color_override(col_key, Color.WHITE)

## Populates `_beat_list` prioritizing exact ID, ID prefix, then EN/RU title substring matches.
func _update_picker_list(raw_query: String) -> void:
	var q: String = raw_query.strip_edges().to_lower()
	var exact_id: Array[int] = []
	var prefix_id: Array[int] = []
	var title_match: Array[int] = []

	for beat_id: int in range(1, 56):
		var id_str: String = str(beat_id)
		if q.is_empty():
			exact_id.append(beat_id)
		elif id_str == q or ("#" + id_str) == q:
			exact_id.append(beat_id)
		elif id_str.begins_with(q.trim_prefix("#")):
			prefix_id.append(beat_id)
		else:
			var t_en: String = DataStore.get_beat_title(beat_id, "en").to_lower()
			var t_ru: String = DataStore.get_beat_title(beat_id, "ru").to_lower()
			if t_en.contains(q) or t_ru.contains(q):
				title_match.append(beat_id)

	_filtered_ids.clear()
	_filtered_ids.append_array(exact_id)
	_filtered_ids.append_array(prefix_id)
	_filtered_ids.append_array(title_match)

	_beat_list.clear()
	for beat_id: int in _filtered_ids:
		_beat_list.add_item("#%d %s" % [beat_id, DataStore.get_beat_title(beat_id)])
	if not _filtered_ids.is_empty() and not q.is_empty():
		_beat_list.select(0)
	_beat_list.visible = _catalog_expanded or not q.is_empty()

## Adds a validated KGB beat ID to `_selected_ids` if not already selected.
func _add_beat_id(beat_id: int) -> void:
	if beat_id >= 1 and beat_id <= 55 and not _selected_ids.has(beat_id):
		_selected_ids.append(beat_id)
		_rebuild_chips()

## Forwards Up/Down navigation and Escape collapse from `_beat_input` into `_beat_list`.
func _on_beat_input_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed:
		return
	if key_ev.keycode == KEY_ESCAPE:
		if _beat_list.visible:
			_catalog_expanded = false
			_beat_list.visible = false
			_update_toggle_btn_text()
			_beat_input.accept_event()
		return
	var is_arrow: bool = key_ev.keycode == KEY_DOWN or key_ev.keycode == KEY_UP
	if not is_arrow or _beat_list.item_count == 0:
		return
	if not _beat_list.visible:
		if key_ev.keycode == KEY_DOWN:
			_beat_list.visible = true
			_beat_list.select(0)
			_beat_list.ensure_current_is_visible()
			_beat_input.accept_event()
		return
	var sel: PackedInt32Array = _beat_list.get_selected_items()
	var cur: int = sel[0] if not sel.is_empty() else -1
	var delta: int = 1 if key_ev.keycode == KEY_DOWN else -1
	var next_idx: int = (
		clampi(cur + delta, 0, _beat_list.item_count - 1)
		if cur >= 0 else (0 if delta > 0 else _beat_list.item_count - 1)
	)
	_beat_list.select(next_idx)
	_beat_list.ensure_current_is_visible()
	_beat_input.accept_event()


## Filters the live beat picker whenever the unified input changes.
func _on_beat_input_changed(new_text: String) -> void:
	_update_picker_list(new_text)

## Adds matched beat ID chip on Enter, or sets custom title if no match or Shift+Enter.
func _on_beat_input_submitted(text: String) -> void:
	var query: String = text.strip_edges()
	if query.is_empty():
		if _beat_list.visible and not _filtered_ids.is_empty():
			var sel_empty: PackedInt32Array = _beat_list.get_selected_items()
			if not sel_empty.is_empty() and sel_empty[0] < _filtered_ids.size():
				_add_beat_id(_filtered_ids[sel_empty[0]])
		return
	var shift_held: bool = Input.is_key_pressed(KEY_SHIFT)
	if not shift_held and not _filtered_ids.is_empty():
		var sel_items: PackedInt32Array = _beat_list.get_selected_items()
		var pick_idx: int = sel_items[0] if not sel_items.is_empty() else 0
		if pick_idx >= 0 and pick_idx < _filtered_ids.size():
			_add_beat_id(_filtered_ids[pick_idx])
			_beat_input.text = ""
			_update_picker_list("")
			return
	_custom_title_edit.text = query
	_beat_input.text = ""
	_update_picker_list("")

## Toggles full 55-beat catalog picker visibility.
func _on_toggle_list_pressed() -> void:
	_catalog_expanded = not _catalog_expanded
	_update_toggle_btn_text()
	_update_picker_list(_beat_input.text)


## Resets catalog toggle state after `_beat_list` is collapsed via Escape.
func _on_beat_list_escaped() -> void:
	_catalog_expanded = false
	_update_toggle_btn_text()

## Adds a clicked beat row from `_beat_list` immediately.
func _on_beat_list_clicked(index: int, _at_pos: Vector2, mouse_btn: int) -> void:
	if mouse_btn != MOUSE_BUTTON_LEFT:
		return
	if index >= 0 and index < _filtered_ids.size():
		_add_beat_id(_filtered_ids[index])

## Adds an activated (Enter / double-click) beat row from `_beat_list`.
func _on_beat_list_activated(index: int) -> void:
	if index >= 0 and index < _filtered_ids.size():
		_add_beat_id(_filtered_ids[index])

## Removes a single KGB beat chip by ID.
func _on_remove_chip_pressed(beat_id: int) -> void:
	_selected_ids.erase(beat_id)
	_rebuild_chips()

## Validates SEQ code for filled cells and emits `slot_saved` with preserved metadata.
func _on_confirmed() -> void:
	if _coord_key.is_empty():
		return
	var custom_title: String = _custom_title_edit.text.strip_edges()
	var synopsis: String = _notes_edit.text.strip_edges()
	var color_tag: String = (
		BeatCardColorsCls.normalize_tag(_color_option.get_item_metadata(_color_option.selected))
		if _color_option.selected >= 0 else ""
	)
	var entity_tags: Dictionary = (
		_entity_picker.call(&"get_entity_tags")
		if _entity_picker != null else EntityRegistryCls.make_empty_entity_tags()
	)
	var links: Array[Dictionary] = (
		_links_editor.call(&"get_links")
		if _links_editor != null else _preserved_links.duplicate(true)
	)
	var out_cell: Dictionary = {
		"beat_uid": _preserved_uid,
		"seq_code": _seq_edit.text.strip_edges(),
		"custom_title": custom_title,
		"beat_ids": _selected_ids.duplicate(),
		"synopsis": synopsis,
		"notes": _preserved_notes,
		"color_tag": color_tag,
		"locked": _lock_check.button_pressed if _lock_check != null else _preserved_locked,
		"is_custom": not custom_title.is_empty(),
		"entity_tags": entity_tags,
		"links": links
	}
	if not _preserved_framework_meta.is_empty():
		out_cell["framework_meta"] = _preserved_framework_meta.duplicate(true)
	if BeatMatrixCellCls.is_cell_filled_dict(out_cell):
		var vres: Dictionary = ScreenplayModelCls.validate_seq_code(
			str(out_cell.get("seq_code", "")), _chapter_ref, _coord_key
		)
		if not bool(vres.get("valid", false)):
			_seq_error_label.text = Loc.t(str(vres.get("error_key", "seq_err_format")))
			_seq_error_label.visible = true
			if is_inside_tree():
				FocusLifecycleCls.reopen_modal(self, _seq_edit)
				_seq_edit.grab_focus()
				_seq_edit.select_all()
			return
		out_cell["seq_code"] = str(vres.get("normalized", out_cell["seq_code"]))
	_seq_error_label.visible = false
	slot_saved.emit(_coord_key, out_cell)
	_coord_key = ""
