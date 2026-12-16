## Beat Studio tab: 3-stage workflow with Act Matrix, Beat Bank, Lore/Macros, and AI Writer.
class_name BeatStudioTab
extends MarginContainer

## Ordered macro framework IDs exposed in Stage 2 (including None, Random, and new frameworks).
const FRAMEWORK_CHOICES: Array[String] = [
	"none", "random", "campbell", "harmon", "propp", "borges",
	"booker", "vonnegut", "polti", "aristotle", "save_the_cat", "act_structures"
]

## Preloaded widget scripts so headless runs succeed regardless of class_name cache state.
const BeatMatrixCellCls = preload("res://scripts/ui/beat_matrix_cell.gd")
const BeatBankCardCls = preload("res://scripts/ui/beat_bank_card.gd")

## Concrete framework IDs eligible when Macro Framework is set to Random.
const RANDOM_FRAMEWORK_IDS: Array[String] = [
	"campbell", "harmon", "propp", "borges", "booker",
	"vonnegut", "polti", "aristotle", "save_the_cat", "act_structures"
]

## Active matrix dictionary (`{act_count, cols_per_act, rows, cells}`).
var _matrix: Dictionary = {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}

## Saved generated beats waiting in the right-hand Beat Bank (`[{uid, beat_ids, notes, locked}]`).
var _beat_bank: Array[Dictionary] = []

## Active stage index (`0` = Matrix & Bank, `1` = World & Macros, `2` = Review & Write).
var _active_stage: int = 0

## Accumulated Stage 3 story text for copy, session save, and markdown export.
var _story_text: String = ""

## Monotonic counter generating unique UIDs for Beat Bank cards.
var _bank_uid_counter: int = 0

## Coordinate key currently open in the CellEditDialog (`a{act}_r{row}_c{col}`).
var _editing_coord_key: String = ""

## Guard preventing SpinBox value_changed loops when loading a project into UI.
var _suppress_matrix_spin: bool = false

## Saved backtracking checkbox widgets mapped to modifier strings.
var _backtracking_checks: Array[CheckBox] = []

@onready var _stage1_btn: Button = %Stage1Btn
@onready var _stage2_btn: Button = %Stage2Btn
@onready var _stage3_btn: Button = %Stage3Btn
@onready var _stage_summary_label: Label = %StageSummaryLabel
@onready var _stage1_pane: VBoxContainer = %Stage1Pane
@onready var _stage2_pane: VBoxContainer = %Stage2Pane
@onready var _stage3_pane: HSplitContainer = %Stage3Pane
@onready var _acts_spin: SpinBox = %ActsSpin
@onready var _cols_spin: SpinBox = %ColsSpin
@onready var _rows_spin: SpinBox = %RowsSpin
@onready var _acts_hbox: HBoxContainer = %ActsHBox
@onready var _backtracking_panel: PanelContainer = %BacktrackingPanel
@onready var _backtracking_list: VBoxContainer = %BacktrackingList
@onready var _bank_pane: PanelContainer = %BankPane
@onready var _beat_count_spin: SpinBox = %BeatCountSpin
@onready var _merge_spin: SpinBox = %MergeSpin
@onready var _add_beat_btn: Button = %AddBeatBtn
@onready var _add5_btn: Button = %Add5BeatsBtn
@onready var _bank_scroll: ScrollContainer = %BankScroll
@onready var _bank_list: VBoxContainer = %BankList
@onready var _macro_label: Label = %MacroLabel
@onready var _framework_option: OptionButton = %FrameworkOption
@onready var _subtype_label: Label = %SubtypeLabel
@onready var _subtype_option: OptionButton = %SubtypeOption
@onready var _strict_lore_check: CheckBox = %StrictLoreCheck
@onready var _world_edit: TextEdit = %WorldEdit
@onready var _enemies_edit: TextEdit = %EnemiesEdit
@onready var _protagonist_edit: TextEdit = %ProtagonistEdit
@onready var _tone_edit: TextEdit = %ToneEdit
@onready var _story_mission_edit: TextEdit = %StoryMissionEdit
@onready var _prompt_edit: TextEdit = %PromptEdit
@onready var _metrics_label: Label = %MetricsLabel
@onready var _stop_btn: Button = %StopBtn
@onready var _session_name_edit: LineEdit = %SessionNameEdit
@onready var _load_session_option: OptionButton = %LoadSessionOption
@onready var _load_session_btn: Button = %LoadSessionBtn
@onready var _story_output: RichTextLabel = %StoryOutput
@onready var _status_label: Label = %StatusLabel
@onready var _cell_edit_dialog: ConfirmationDialog = %CellEditDialog
@onready var _custom_title_edit: LineEdit = %CustomTitleEdit
@onready var _slot0_option: OptionButton = %Slot0Option
@onready var _slot1_option: OptionButton = %Slot1Option
@onready var _slot2_option: OptionButton = %Slot2Option
@onready var _cell_notes_edit: TextEdit = %NotesEdit

## Initializes UI, binds signals, loads active project if any (otherwise starts EMPTY).
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()
	_connect_ui_signals()
	_bind_global_events(true)
	_populate_framework_dropdown()
	_populate_backtracking_checklist()
	_refresh_session_dropdown()
	_apply_localization()

	var loaded_ok: bool = false
	if not DataStore.active_project_id.is_empty():
		var active_proj: Dictionary = DataStore.load_project(DataStore.active_project_id)
		if not active_proj.is_empty():
			_load_project_into_ui(active_proj)
			loaded_ok = true
	if not loaded_ok:
		_reset_empty_workspace()

	_switch_stage(0, false)
	_status_label.text = Loc.t("status_ready")

## Disconnects all global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	_bind_global_events(false)

## Verifies required scene node references.
func _verify_invariants() -> void:
	assert(_stage1_pane != null and _stage2_pane != null and _stage3_pane != null)
	assert(_acts_hbox != null and _bank_list != null and _cell_edit_dialog != null)
	assert(_beat_count_spin != null and _merge_spin != null and _prompt_edit != null)
	assert(_framework_option != null and _subtype_option != null and _story_output != null)

## Connects Stage 1, 2, and 3 widget signals and bank drag-forwarding.
func _connect_ui_signals() -> void:
	for pair: Array in [
		[%Stage1Btn, _switch_stage.bind(0)], [%Stage2Btn, _switch_stage.bind(1)],
		[%Stage3Btn, _switch_stage.bind(2)], [%ClearMatrixBtn, _on_clear_matrix_pressed],
		[%SaveProjectBtn, _on_save_project_pressed], [%ApproveBeatsBtn, _switch_stage.bind(1)],
		[%RollBankBtn, func() -> void: _append_rolled_to_bank(int(_beat_count_spin.value), true)],
		[%AddBeatBtn, _append_rolled_to_bank.bind(1, false)],
		[%Add5BeatsBtn, _append_rolled_to_bank.bind(5, false)],
		[%ClearBankBtn, _on_clear_bank_pressed],
		[%AcceptWorldBtn, func() -> void: _assemble_and_fill_prompt(true); _switch_stage(2)],
		[%RebuildPromptBtn, _assemble_and_fill_prompt.bind(false)],
		[%StartWritingBtn, _on_start_writing_pressed], [%StopBtn, _on_stop_pressed],
		[%CopyBtn, _on_copy_pressed], [%SaveSessionBtn, _on_save_session_pressed],
		[%LoadSessionBtn, _on_load_session_pressed], [%ExportMdBtn, _on_export_md_pressed],
		[%ExportOnePageGddBtn, _on_export_one_page_gdd_pressed]
	]:
		var btn: Button = pair[0]
		btn.pressed.connect(pair[1])
	for spin: SpinBox in [_acts_spin, _cols_spin, _rows_spin]:
		spin.value_changed.connect(_on_matrix_dims_changed)
	for bank_ctrl: Control in [_bank_pane, _bank_scroll, _bank_list]:
		bank_ctrl.set_drag_forwarding(Callable(), _can_drop_on_bank, _drop_on_bank)
	_cell_edit_dialog.confirmed.connect(_on_cell_edit_confirmed)
	_framework_option.item_selected.connect(_on_framework_selected)

## Connects or disconnects all global [Events] listeners symmetrically.
func _bind_global_events(do_connect: bool) -> void:
	var bindings: Array[Array] = [
		[Events.generation_started, _on_generation_started],
		[Events.token_received, _on_token_received],
		[Events.generation_finished, _on_generation_finished],
		[Events.generation_error, _on_generation_error],
		[Events.stream_metrics_updated, _on_stream_metrics_updated],
		[Events.send_formula_to_studio, _on_send_formula_to_studio],
		[Events.use_framework_in_studio, _on_use_framework_in_studio],
		[Events.add_beat_to_studio, _on_add_beat_to_studio],
		[Events.language_changed, _on_language_changed], [Events.project_opened, _on_project_opened]
	]
	for pair: Array in bindings:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if do_connect and not sig.is_connected(cb):
			sig.connect(cb)
		elif not do_connect and sig.is_connected(cb):
			sig.disconnect(cb)

## Switches between Stage 1 (`0`), Stage 2 (`1`), and Stage 3 (`2`), auto-saving active project.
func _switch_stage(stage_idx: int, auto_save: bool = true) -> void:
	_active_stage = clampi(stage_idx, 0, 2)
	_stage1_pane.visible = (_active_stage == 0)
	_stage2_pane.visible = (_active_stage == 1)
	_stage3_pane.visible = (_active_stage == 2)
	_stage1_btn.set_pressed_no_signal(_active_stage == 0)
	_stage2_btn.set_pressed_no_signal(_active_stage == 1)
	_stage3_btn.set_pressed_no_signal(_active_stage == 2)
	if _active_stage == 2 and _prompt_edit.text.strip_edges().is_empty():
		_assemble_and_fill_prompt(false)
	if auto_save and not DataStore.active_project_id.is_empty():
		_save_active_project(false)

## Applies localized UI labels, placeholders, and tooltips from [Loc].
func _apply_localization() -> void:
	for pair: Array in [
		["Stage1Btn", "stage_1_btn"], ["Stage2Btn", "stage_2_btn"], ["Stage3Btn", "stage_3_btn"],
		["ActsLabel", "acts_lbl"], ["ColsLabel", "cols_per_act_lbl"], ["RowsLabel", "rows_lbl"],
		["ClearMatrixBtn", "clear_matrix_btn"], ["SaveProjectBtn", "save_project_btn"],
		["BankHeader", "beat_bank_hdr"], ["CountLabel", "beats_count_lbl"],
		["MergeLabel", "merge_pct_lbl"], ["RollBankBtn", "roll_to_bank_btn"],
		["ClearBankBtn", "clear_bank_btn"], ["BacktrackingHeader", "backtracking_drawer_title"],
		["ApproveBeatsBtn", "approve_beats_btn"], ["CustomTitleLabel", "custom_title_lbl"],
		["OptionalKgbLabel", "optional_kgb_lbl"], ["MacroLabel", "macro_framework_lbl"],
		["SubtypeLabel", "macro_subtype_lbl"], ["StrictLoreCheck", "strict_lore_check"],
		["WorldLabel", "world_setting_lbl"], ["EnemiesLabel", "enemies_factions_lbl"],
		["ProtagonistLabel", "protagonist_lbl"], ["ToneLabel", "tone_constraints_lbl"],
		["StoryMissionLabel", "story_mission_lbl"], ["AcceptWorldBtn", "accept_world_btn"],
		["PromptPreviewLabel", "prompt_preview_lbl"], ["RebuildPromptBtn", "rebuild_prompt_btn"],
		["StartWritingBtn", "start_writing_btn"], ["OutputTitle", "narrative_output_lbl"],
		["StopBtn", "stop_btn"], ["CopyBtn", "copy_btn"],
		["SaveSessionBtn", "save_session_btn"], ["LoadSessionBtn", "load_session_btn"],
		["ExportMdBtn", "export_md_btn"], ["ExportOnePageGddBtn", "export_one_page_gdd_btn"]
	]:
		get_node(NodePath("%" + str(pair[0]))).set(&"text", Loc.t(str(pair[1])))
	for pair: Array in [
		[_custom_title_edit, "custom_title_ph"], [_cell_notes_edit, "notes_ph"],
		[_world_edit, "world_ph"], [_enemies_edit, "enemies_ph"],
		[_protagonist_edit, "protagonist_ph"], [_tone_edit, "tone_ph"],
		[_story_mission_edit, "story_mission_ph"], [_prompt_edit, "prompt_ph"],
		[_session_name_edit, "session_name_ph"]
	]:
		var ctrl: Control = pair[0]
		ctrl.set(&"placeholder_text", Loc.t(str(pair[1])))
	_add_beat_btn.text = "+1"
	_add5_btn.text = "+5"
	_cell_edit_dialog.title = Loc.t("edit_cell_title")
	_macro_label.tooltip_text = Loc.t("macro_tooltip")
	_framework_option.tooltip_text = Loc.t("macro_tooltip")
	_subtype_label.tooltip_text = Loc.t("subtype_tooltip")
	_subtype_option.tooltip_text = Loc.t("subtype_tooltip")
	_metrics_label.text = (
		Loc.t("streaming_lbl") if AIBackend.is_streaming() else Loc.t("idle_lbl")
	)

## Populates the macro framework dropdown preserving the active selection ID and subtype.
func _populate_framework_dropdown() -> void:
	var prev_id: String = (
		str(_framework_option.get_item_metadata(_framework_option.selected))
		if _framework_option.selected >= 0 else "none"
	)
	var prev_sub: String = (
		str(_subtype_option.get_item_metadata(_subtype_option.selected))
		if _subtype_option.selected >= 0 else ""
	)
	_framework_option.clear()
	var select_idx: int = 0
	for idx: int in range(FRAMEWORK_CHOICES.size()):
		var fw_id: String = FRAMEWORK_CHOICES[idx]
		_framework_option.add_item(DataStore.get_framework_name(fw_id), idx)
		_framework_option.set_item_metadata(idx, fw_id)
		if fw_id == prev_id:
			select_idx = idx
	_framework_option.select(select_idx)
	_populate_subtypes_for_framework(prev_id, prev_sub)

## Populates subtype dropdown (`All / General`, `Random`, plus localized framework entries).
func _populate_subtypes_for_framework(framework_id: String, target_subtype: String = "") -> void:
	_subtype_option.clear()
	_subtype_option.add_item(Loc.t("all_general"), 0)
	_subtype_option.set_item_metadata(0, "")
	_subtype_option.add_item(Loc.t("macro_random"), 1)
	_subtype_option.set_item_metadata(1, "random")
	if framework_id == "none" or framework_id == "random":
		_subtype_option.disabled = true
		_subtype_option.select(0)
		return
	var items: Array[Dictionary] = DataStore.get_framework_subtypes(framework_id)
	var target_low: String = target_subtype.to_lower().strip_edges()
	var select_idx: int = 1 if target_low == "random" else 0
	for i: int in range(items.size()):
		var sub_id: String = str(items[i].get("id", ""))
		var label_str: String = str(items[i].get("label", sub_id))
		var item_pos: int = i + 2
		_subtype_option.add_item(label_str, item_pos)
		_subtype_option.set_item_metadata(item_pos, sub_id)
		if not target_low.is_empty():
			if sub_id.to_lower() == target_low or label_str.to_lower() == target_low:
				select_idx = item_pos
	_subtype_option.select(select_idx)
	_subtype_option.disabled = items.is_empty()

## Populates the 14 Backtracking Modifiers checkboxes for Beat #31.
func _populate_backtracking_checklist() -> void:
	for child: Node in _backtracking_list.get_children():
		child.queue_free()
	_backtracking_checks.clear()
	var options: Array[String] = DataStore.get_backtracking_options()
	for idx: int in range(options.size()):
		var cb: CheckBox = CheckBox.new()
		cb.text = options[idx]
		cb.button_pressed = (idx < 3)
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_backtracking_list.add_child(cb)
		_backtracking_checks.append(cb)

## Resets the workspace to a completely empty 3x3x4 matrix and empty Beat Bank.
func _reset_empty_workspace() -> void:
	_matrix = {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}
	_beat_bank.clear()
	_set_matrix_spins(3, 3, 4)
	_select_framework_by_id("none", "")
	_apply_lore_dict({}, "")
	_prompt_edit.text = ""
	_story_text = ""
	_story_output.clear()
	_rebuild_matrix_ui()
	_rebuild_bank_ui()

## Loads a project dictionary from [DataStore] into all 3 stages.
func _load_project_into_ui(proj: Dictionary) -> void:
	var matrix_var: Variant = proj.get("matrix")
	var loaded_matrix: Dictionary = matrix_var if matrix_var is Dictionary else {}
	var act_count: int = clampi(int(loaded_matrix.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(loaded_matrix.get("cols_per_act", 3)), 1, 6)
	var rows: int = clampi(int(loaded_matrix.get("rows", 4)), 1, 8)
	var cells_var: Variant = loaded_matrix.get("cells")
	var cells_d: Dictionary = cells_var if cells_var is Dictionary else {}
	_matrix = {
		"act_count": act_count, "cols_per_act": cols_per_act, "rows": rows,
		"cells": cells_d.duplicate(true)
	}
	_set_matrix_spins(act_count, cols_per_act, rows)

	_beat_bank.clear()
	var bank_var: Variant = proj.get("beat_bank")
	if bank_var is Array:
		var bank_arr: Array = bank_var
		for item_var: Variant in bank_arr:
			if item_var is Dictionary:
				var item_d: Dictionary = item_var
				var card: Dictionary = item_d.duplicate(true)
				if str(card.get("uid", "")).is_empty():
					card["uid"] = _next_bank_uid()
				_beat_bank.append(card)

	_select_framework_by_id(str(proj.get("framework_id", "none")), str(proj.get("subtype", "")))
	var lore_var: Variant = proj.get("lore")
	_apply_lore_dict(lore_var if lore_var is Dictionary else {}, str(proj.get("premise", "")))

	var bt_var: Variant = proj.get("backtracking_mods")
	if bt_var is Array:
		var bt_arr: Array = bt_var
		var saved_mods: Array[String] = []
		for m_var: Variant in bt_arr:
			saved_mods.append(str(m_var))
		for cb: CheckBox in _backtracking_checks:
			cb.button_pressed = saved_mods.has(cb.text)

	_session_name_edit.text = str(proj.get("title", ""))
	_prompt_edit.text = str(proj.get("prompt_text", ""))
	_story_text = str(proj.get("story_text", ""))
	_story_output.text = _story_text
	_rebuild_matrix_ui()
	_rebuild_bank_ui()

## Updates Stage 1 matrix dimension SpinBoxes without triggering resize callbacks.
func _set_matrix_spins(act_count: int, cols_per_act: int, rows: int) -> void:
	_suppress_matrix_spin = true
	_acts_spin.value = float(act_count)
	_cols_spin.value = float(cols_per_act)
	_rows_spin.value = float(rows)
	_suppress_matrix_spin = false

## Applies a lore dictionary (or fallback premise string) to Stage 2 TextEdits.
func _apply_lore_dict(lore: Dictionary, fallback_premise: String) -> void:
	_world_edit.text = str(lore.get("world", ""))
	_enemies_edit.text = str(lore.get("enemies", ""))
	_protagonist_edit.text = str(lore.get("protagonist", ""))
	_tone_edit.text = str(lore.get("tone_constraints", ""))
	var mission: String = str(lore.get("story_mission", ""))
	_story_mission_edit.text = fallback_premise if mission.is_empty() else mission
	_strict_lore_check.button_pressed = bool(lore.get("strict_user_lore", true))

## Rebuilds the periodic/calendar Act columns and [BeatMatrixCell] grids in Stage 1.
func _rebuild_matrix_ui() -> void:
	for child: Node in _acts_hbox.get_children():
		child.queue_free()
	var act_count: int = clampi(int(_matrix.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(_matrix.get("cols_per_act", 3)), 1, 6)
	var rows: int = clampi(int(_matrix.get("rows", 4)), 1, 8)
	var cells_var: Variant = _matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	var placed_count: int = 0
	var has_backtracking: bool = false

	for act_idx: int in range(act_count):
		var act_col: VBoxContainer = VBoxContainer.new()
		act_col.add_theme_constant_override(&"separation", 8)
		act_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_acts_hbox.add_child(act_col)

		var hdr_panel: PanelContainer = PanelContainer.new()
		hdr_panel.add_theme_stylebox_override(
			&"panel",
			ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 10, 6)
		)
		act_col.add_child(hdr_panel)

		var act_hdr_lbl: Label = Label.new()
		act_hdr_lbl.text = _format_loc_int("act_hdr_fmt", act_idx + 1, "Act %d" % (act_idx + 1))
		act_hdr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		act_hdr_lbl.add_theme_font_size_override(&"font_size", 14)
		hdr_panel.add_child(act_hdr_lbl)

		var grid: GridContainer = GridContainer.new()
		grid.columns = cols_per_act
		grid.add_theme_constant_override(&"h_separation", 6)
		grid.add_theme_constant_override(&"v_separation", 6)
		act_col.add_child(grid)

		for row_idx: int in range(rows):
			for col_idx: int in range(cols_per_act):
				var coord_key: String = "a%d_r%d_c%d" % [act_idx, row_idx, col_idx]
				var cell_var: Variant = cells.get(coord_key)
				var cell_dict: Dictionary = cell_var if cell_var is Dictionary else {}
				var cell_widget: Control = BeatMatrixCellCls.new()
				grid.add_child(cell_widget)
				cell_widget.call(&"setup", act_idx, row_idx, col_idx, cell_dict)
				cell_widget.connect(&"edit_requested", _on_cell_edit_requested)
				cell_widget.connect(&"clear_requested", _on_cell_clear_requested)
				cell_widget.connect(&"inspect_requested", _on_inspect_beat_requested)
				cell_widget.connect(&"bank_card_dropped", _on_bank_card_dropped_on_cell)
				cell_widget.connect(&"cell_moved_or_swapped", _on_cell_moved_or_swapped)
				if bool(cell_widget.get(&"is_filled")):
					placed_count += 1
					if BeatMatrixCellCls.extract_beat_ids(cell_dict).has(31):
						has_backtracking = true

	_stage_summary_label.text = _format_loc_int(
		"beats_summary_fmt", placed_count, "%d beats" % placed_count
	)
	_backtracking_panel.visible = has_backtracking

## Rebuilds draggable [BeatBankCard] items in the right-hand Saved Generated Beats Bank.
func _rebuild_bank_ui() -> void:
	for child: Node in _bank_list.get_children():
		child.queue_free()
	for card_data: Dictionary in _beat_bank:
		var card_widget: Control = BeatBankCardCls.new()
		_bank_list.add_child(card_widget)
		card_widget.call(&"setup", card_data)
		card_widget.connect(&"lock_toggled", _on_bank_lock_toggled)
		card_widget.connect(&"remove_requested", _on_bank_remove_requested)
		card_widget.connect(&"inspect_requested", _on_inspect_beat_requested)
		card_widget.connect(&"matrix_cell_dropped", _on_matrix_cell_returned_to_bank)

## Returns selected backtracking modifier strings when Beat #31 is placed in the matrix.
func _get_selected_backtracking_mods() -> Array[String]:
	var mods: Array[String] = []
	if not _backtracking_panel.visible:
		return mods
	for cb: CheckBox in _backtracking_checks:
		if cb.button_pressed:
			mods.append(cb.text)
	return mods

## Collects Stage 2 lore fields into the dictionary expected by [AIBackend.assemble_full_prompt].
func _collect_lore_dict() -> Dictionary:
	return {
		"world": _world_edit.text, "enemies": _enemies_edit.text,
		"protagonist": _protagonist_edit.text, "story_mission": _story_mission_edit.text,
		"tone_constraints": _tone_edit.text, "strict_user_lore": _strict_lore_check.button_pressed
	}

## Resolves `Random` macro/subtype selections (optionally updating UI) and assembles Stage 3 prompt.
func _assemble_and_fill_prompt(resolve_random_ui: bool) -> void:
	var fw_idx: int = maxi(0, _framework_option.selected)
	var fw_id: String = str(_framework_option.get_item_metadata(fw_idx))
	if fw_id == "random":
		fw_id = RANDOM_FRAMEWORK_IDS[randi() % RANDOM_FRAMEWORK_IDS.size()]
		if resolve_random_ui:
			_select_framework_by_id(fw_id, "random")
	var sub_idx: int = _subtype_option.selected
	var sub_str: String = "" if sub_idx < 0 else str(_subtype_option.get_item_metadata(sub_idx))
	if sub_str == "random" and _subtype_option.item_count > 2:
		var pick_idx: int = randi_range(2, _subtype_option.item_count - 1)
		sub_str = str(_subtype_option.get_item_metadata(pick_idx))
		if resolve_random_ui:
			_subtype_option.select(pick_idx)
	var sub_label: String = sub_str
	if not sub_str.is_empty() and _subtype_option.selected >= 2:
		sub_label = _subtype_option.get_item_text(_subtype_option.selected)
	var seq: Array[Dictionary] = BeatMatrixCellCls.collect_sequence(_matrix)
	var assembled: Dictionary = AIBackend.assemble_full_prompt(
		seq, _collect_lore_dict(), fw_id, sub_label,
		_get_selected_backtracking_mods(), DataStore.language
	)
	_prompt_edit.text = str(assembled.get("combined_preview", ""))
	var summary_arg: String = "%s%s" % [
		DataStore.get_framework_name(fw_id), "" if sub_label.is_empty() else " / " + sub_label
	]
	_status_label.text = _format_loc_str(
		"status_prompt_assembled", summary_arg, "Prompt assembled (%s)." % summary_arg
	)

## Selects a macro framework and subtype in Stage 2 dropdowns.
func _select_framework_by_id(framework_id: String, target_subtype: String = "") -> void:
	var target: String = framework_id.to_lower().strip_edges()
	for idx: int in range(_framework_option.item_count):
		var item_id: String = str(_framework_option.get_item_metadata(idx)).to_lower()
		if item_id == target:
			_framework_option.select(idx)
			_populate_subtypes_for_framework(item_id, target_subtype)
			return
	_framework_option.select(0)
	_populate_subtypes_for_framework("none", "")

## Builds the full project payload dictionary from current Stage 1/2/3 UI state.
func _build_project_payload(title_override: String = "") -> Dictionary:
	var fw_idx: int = maxi(0, _framework_option.selected)
	var sub_idx: int = _subtype_option.selected
	var payload: Dictionary = {
		"matrix": _matrix.duplicate(true), "beat_bank": _beat_bank.duplicate(true),
		"framework_id": str(_framework_option.get_item_metadata(fw_idx)),
		"subtype": "" if sub_idx < 0 else str(_subtype_option.get_item_metadata(sub_idx)),
		"lore": _collect_lore_dict(), "backtracking_mods": _get_selected_backtracking_mods(),
		"prompt_text": _prompt_edit.text, "story_text": _story_text
	}
	if not title_override.strip_edges().is_empty():
		payload["title"] = title_override.strip_edges()
	return payload

## Saves current workspace into `DataStore.active_project_id` (creating one if `create_if_none`).
func _save_active_project(create_if_none: bool = false) -> void:
	if DataStore.active_project_id.is_empty():
		if not create_if_none:
			return
		var title: String = _session_name_edit.text.strip_edges()
		if title.is_empty():
			title = "Project %s" % Time.get_date_string_from_system()
		var created: Dictionary = DataStore.create_project(
			title, int(_matrix.get("act_count", 3)), int(_matrix.get("cols_per_act", 3)),
			int(_matrix.get("rows", 4)), _story_mission_edit.text.strip_edges()
		)
		if created.is_empty():
			return
		DataStore.set_active_project(str(created.get("id", "")))
	var saved_path: String = DataStore.save_project(
		DataStore.active_project_id, _build_project_payload()
	)
	if not saved_path.is_empty():
		_status_label.text = _format_loc_str(
			"status_saved_project", DataStore.active_project_id,
			"Saved project: %s" % DataStore.active_project_id
		)

## Refreshes legacy saved sessions dropdown from [DataStore].
func _refresh_session_dropdown() -> void:
	_load_session_option.clear()
	var sessions: Array[String] = DataStore.list_sessions()
	_load_session_option.disabled = sessions.is_empty()
	_load_session_btn.disabled = sessions.is_empty()
	if sessions.is_empty():
		_load_session_option.add_item("—", 0)
		return
	for i: int in range(sessions.size()):
		_load_session_option.add_item(sessions[i], i)

## Rolls `count` beats into the Bank (optionally replacing unlocked cards).
func _append_rolled_to_bank(count: int, clear_unlocked: bool) -> void:
	var rolled: Array[Dictionary] = DataStore.Tools.roll_beat_sequence(count, _merge_spin.value)
	var next_bank: Array[Dictionary] = []
	for card: Dictionary in _beat_bank:
		if not clear_unlocked or bool(card.get("locked", false)):
			next_bank.append(card)
	for row: Dictionary in rolled:
		next_bank.append({
			"uid": _next_bank_uid(),
			"beat_ids": BeatMatrixCellCls.extract_beat_ids(row),
			"notes": "", "locked": false
		})
	_beat_bank = next_bank
	_rebuild_bank_ui()
	_save_active_project(false)

## Exports Markdown text via [DataStore.export_markdown] and updates status label.
func _export_markdown_file(stem: String, content: String) -> void:
	var out_path: String = DataStore.export_markdown(stem, content)
	if not out_path.is_empty():
		_status_label.text = _format_loc_str(
			"status_exported_md", out_path, "Exported Markdown: %s" % out_path
		)

## Updates matrix grid dimensions when Acts, Cols/Act, or Rows SpinBoxes change.
func _on_matrix_dims_changed(_val: float) -> void:
	if _suppress_matrix_spin:
		return
	_matrix["act_count"] = clampi(int(_acts_spin.value), 1, 5)
	_matrix["cols_per_act"] = clampi(int(_cols_spin.value), 1, 6)
	_matrix["rows"] = clampi(int(_rows_spin.value), 1, 8)
	_rebuild_matrix_ui()
	_save_active_project(false)

## Clears all non-locked cells from the Stage 1 matrix.
func _on_clear_matrix_pressed() -> void:
	var cells_var: Variant = _matrix.get("cells")
	if not (cells_var is Dictionary):
		return
	var cells: Dictionary = cells_var
	var kept: Dictionary = {}
	for key_var: Variant in cells.keys():
		var cell_var: Variant = cells[key_var]
		if cell_var is Dictionary:
			var cell_d: Dictionary = cell_var
			if bool(cell_d.get("locked", false)):
				kept[key_var] = cell_d
	_matrix["cells"] = kept
	_rebuild_matrix_ui()
	_save_active_project(false)

## Saves active project explicitly (creating one if none is currently active).
func _on_save_project_pressed() -> void:
	_save_active_project(true)

## Clears all non-locked cards from the Beat Bank.
func _on_clear_bank_pressed() -> void:
	var kept: Array[Dictionary] = []
	for card: Dictionary in _beat_bank:
		if bool(card.get("locked", false)):
			kept.append(card)
	_beat_bank = kept
	_rebuild_bank_ui()
	_save_active_project(false)

## Opens the compact cell editor dialog for `coord_key`.
func _on_cell_edit_requested(coord_key: String) -> void:
	_editing_coord_key = coord_key
	var cells_var: Variant = _matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	var cell_var: Variant = cells.get(coord_key)
	var cell: Dictionary = cell_var if cell_var is Dictionary else {}
	_custom_title_edit.text = str(cell.get("custom_title", ""))
	_cell_notes_edit.text = str(cell.get("notes", ""))
	var beat_ids: Array[int] = BeatMatrixCellCls.extract_beat_ids(cell)
	BeatMatrixCellCls.populate_slot_option(_slot0_option, beat_ids[0] if beat_ids.size() > 0 else 0)
	BeatMatrixCellCls.populate_slot_option(_slot1_option, beat_ids[1] if beat_ids.size() > 1 else 0)
	BeatMatrixCellCls.populate_slot_option(_slot2_option, beat_ids[2] if beat_ids.size() > 2 else 0)
	_cell_edit_dialog.popup_centered()

## Saves edited custom title, KGB tags, and notes into `_matrix.cells`.
func _on_cell_edit_confirmed() -> void:
	if _editing_coord_key.is_empty():
		return
	var custom_title: String = _custom_title_edit.text.strip_edges()
	var notes: String = _cell_notes_edit.text.strip_edges()
	var beat_ids: Array[int] = []
	for opt: OptionButton in [_slot0_option, _slot1_option, _slot2_option]:
		if opt.selected >= 0:
			var b_id: int = opt.get_item_id(opt.selected)
			if b_id >= 1 and b_id <= 55 and not beat_ids.has(b_id):
				beat_ids.append(b_id)
	var cells_var: Variant = _matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	if custom_title.is_empty() and beat_ids.is_empty() and notes.is_empty():
		cells.erase(_editing_coord_key)
	else:
		var old_var: Variant = cells.get(_editing_coord_key)
		var old_locked: bool = false
		if old_var is Dictionary:
			var old_d: Dictionary = old_var
			old_locked = bool(old_d.get("locked", false))
		cells[_editing_coord_key] = {
			"custom_title": custom_title, "beat_ids": beat_ids, "notes": notes,
			"locked": old_locked, "is_custom": not custom_title.is_empty()
		}
	_matrix["cells"] = cells
	_editing_coord_key = ""
	_rebuild_matrix_ui()
	_save_active_project(false)

## Clears a single cell from `_matrix.cells`.
func _on_cell_clear_requested(coord_key: String) -> void:
	var cells_var: Variant = _matrix.get("cells")
	if cells_var is Dictionary:
		var cells: Dictionary = cells_var
		cells.erase(coord_key)
	_rebuild_matrix_ui()
	_save_active_project(false)

## Places a dragged Beat Bank card onto `target_coord` (returning any displaced cell to the Bank).
func _on_bank_card_dropped_on_cell(uid: String, target_coord: String) -> void:
	var card_idx: int = _find_bank_index(uid)
	if card_idx < 0:
		return
	var card: Dictionary = _beat_bank[card_idx]
	_beat_bank.remove_at(card_idx)
	var cells_var: Variant = _matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	if cells.has(target_coord) and cells[target_coord] is Dictionary:
		var displaced: Dictionary = cells[target_coord]
		if BeatMatrixCellCls.is_cell_filled_dict(displaced):
			_beat_bank.insert(card_idx, {
				"uid": _next_bank_uid(),
				"custom_title": str(displaced.get("custom_title", "")).strip_edges(),
				"beat_ids": BeatMatrixCellCls.extract_beat_ids(displaced),
				"notes": str(displaced.get("notes", "")),
				"locked": bool(displaced.get("locked", false))
			})
	var custom_title: String = str(card.get("custom_title", "")).strip_edges()
	cells[target_coord] = {
		"custom_title": custom_title, "beat_ids": BeatMatrixCellCls.extract_beat_ids(card),
		"notes": str(card.get("notes", "")), "locked": bool(card.get("locked", false)),
		"is_custom": not custom_title.is_empty()
	}
	_matrix["cells"] = cells
	_rebuild_matrix_ui()
	_rebuild_bank_ui()
	_save_active_project(false)

## Moves or swaps two cells inside the Act Matrix.
func _on_cell_moved_or_swapped(from_coord: String, to_coord: String) -> void:
	var cells_var: Variant = _matrix.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	if not cells.has(from_coord):
		return
	var from_data: Variant = cells.get(from_coord)
	if cells.has(to_coord):
		cells[from_coord] = cells.get(to_coord)
		cells[to_coord] = from_data
	else:
		cells[to_coord] = from_data
		cells.erase(from_coord)
	_matrix["cells"] = cells
	_rebuild_matrix_ui()
	_save_active_project(false)

## Drag-forwarding predicate allowing filled matrix cells to drop onto the Beat Bank.
func _can_drop_on_bank(_at_pos: Vector2, data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data
	return (
		str(d.get("type", "")) == "kgb_matrix_cell"
		and not str(d.get("from_coord", "")).is_empty()
	)

## Drag-forwarding drop handler returning a matrix cell back into the Beat Bank.
func _drop_on_bank(_at_pos: Vector2, data: Variant) -> void:
	if data is Dictionary:
		var d: Dictionary = data
		var from_coord: String = str(d.get("from_coord", ""))
		if not from_coord.is_empty():
			_on_matrix_cell_returned_to_bank(from_coord)

## Moves a placed matrix cell back to the Saved Generated Beats Bank.
func _on_matrix_cell_returned_to_bank(from_coord: String) -> void:
	var cells_var: Variant = _matrix.get("cells")
	if not (cells_var is Dictionary):
		return
	var cells: Dictionary = cells_var
	var cell_var: Variant = cells.get(from_coord)
	if not (cell_var is Dictionary):
		return
	var cell: Dictionary = cell_var
	cells.erase(from_coord)
	_beat_bank.append({
		"uid": _next_bank_uid(), "custom_title": str(cell.get("custom_title", "")).strip_edges(),
		"beat_ids": BeatMatrixCellCls.extract_beat_ids(cell), "notes": str(cell.get("notes", "")),
		"locked": bool(cell.get("locked", false))
	})
	_rebuild_matrix_ui()
	_rebuild_bank_ui()
	_save_active_project(false)

## Toggles lock state on a Beat Bank card.
func _on_bank_lock_toggled(uid: String, locked: bool) -> void:
	var idx: int = _find_bank_index(uid)
	if idx >= 0:
		_beat_bank[idx]["locked"] = locked
		_rebuild_bank_ui()
		_save_active_project(false)

## Removes a card from the Beat Bank.
func _on_bank_remove_requested(uid: String) -> void:
	var idx: int = _find_bank_index(uid)
	if idx >= 0:
		_beat_bank.remove_at(idx)
		_rebuild_bank_ui()
		_save_active_project(false)

## Opens `beat_id` in the 55 Beats Library tab (index 2).
func _on_inspect_beat_requested(beat_id: int) -> void:
	Events.open_beat_in_library.emit(beat_id)
	Events.switch_main_tab.emit(2)

## Updates subtype dropdown when Stage 2 Macro Framework changes.
func _on_framework_selected(index: int) -> void:
	_populate_subtypes_for_framework(str(_framework_option.get_item_metadata(index)))

## Streams AI generation directly from the user-edited Stage 3 prompt.
func _on_start_writing_pressed() -> void:
	if BeatMatrixCellCls.collect_sequence(_matrix).is_empty():
		_status_label.text = Loc.t("status_stage1_empty")
		return
	var prompt_txt: String = _prompt_edit.text.strip_edges()
	if prompt_txt.is_empty():
		_assemble_and_fill_prompt(false)
		prompt_txt = _prompt_edit.text.strip_edges()
	_story_text = ""
	_story_output.clear()
	_status_label.text = Loc.t("streaming_lbl")
	AIBackend.generate_from_edited_prompt(prompt_txt)

## Aborts active AI stream.
func _on_stop_pressed() -> void:
	AIBackend.stop_generation()
	_stop_btn.disabled = true
	_status_label.text = Loc.t("status_gen_stopped")

## Copies Narrative Output text to clipboard.
func _on_copy_pressed() -> void:
	if _story_text.is_empty():
		return
	DisplayServer.clipboard_set(_story_text)
	_status_label.text = _format_loc_int(
		"status_copied_fmt", _story_text.length(), "Copied %d characters." % _story_text.length()
	)

## Saves current 3-stage session to `user://sessions/` for backward compatibility.
func _on_save_session_pressed() -> void:
	var session_name: String = _session_name_edit.text.strip_edges()
	if session_name.is_empty():
		session_name = "studio_%d" % int(Time.get_unix_time_from_system())
		_session_name_edit.text = session_name
	var f_num: int = maxi(0, _framework_option.selected)
	var s_num: int = _subtype_option.selected
	var saved_path: String = DataStore.save_session(session_name, {
		"beat_count": int(_beat_count_spin.value), "merge_pct": _merge_spin.value,
		"framework_id": str(_framework_option.get_item_metadata(f_num)),
		"subtype": "" if s_num < 0 else str(_subtype_option.get_item_metadata(s_num)),
		"lore": _collect_lore_dict(), "sequence": BeatMatrixCellCls.collect_sequence(_matrix),
		"backtracking_mods": _get_selected_backtracking_mods(),
		"prompt_text": _prompt_edit.text, "story_text": _story_text
	})
	if not saved_path.is_empty():
		_status_label.text = saved_path
		_refresh_session_dropdown()

## Loads selected legacy saved session from `user://sessions/` into the matrix.
func _on_load_session_pressed() -> void:
	if _load_session_option.disabled or _load_session_option.selected < 0:
		return
	var s_name: String = _load_session_option.get_item_text(_load_session_option.selected)
	var data: Dictionary = DataStore.load_session(s_name)
	if data.is_empty():
		return
	_session_name_edit.text = s_name
	_select_framework_by_id(str(data.get("framework_id", "none")), str(data.get("subtype", "")))
	var lore_var: Variant = data.get("lore")
	_apply_lore_dict(lore_var if lore_var is Dictionary else {}, str(data.get("context", "")))
	var seq_var: Variant = data.get("sequence")
	_matrix["cells"] = DataStore.Tools.sequence_to_cells(
		seq_var if seq_var is Array else [], clampi(int(_matrix.get("act_count", 3)), 1, 5),
		clampi(int(_matrix.get("cols_per_act", 3)), 1, 6), clampi(int(_matrix.get("rows", 4)), 1, 8)
	)
	_prompt_edit.text = str(data.get("prompt_text", ""))
	_story_text = str(data.get("story_text", ""))
	_story_output.text = _story_text
	_rebuild_matrix_ui()

## Exports current matrix sequence and generated treatment as Markdown to `md_export_dir`.
func _on_export_md_pressed() -> void:
	var stem: String = _session_name_edit.text.strip_edges()
	if stem.is_empty():
		stem = "beat_studio_%d" % int(Time.get_unix_time_from_system())
	var lines: Array[String] = ["# KGB Beat Studio Treatment: %s" % stem, "", "## Beat Sequence"]
	var seq: Array[Dictionary] = BeatMatrixCellCls.collect_sequence(_matrix)
	for idx: int in range(seq.size()):
		var row: Dictionary = seq[idx]
		var titles: Array[String] = []
		var custom_title: String = str(row.get("custom_title", "")).strip_edges()
		if not custom_title.is_empty():
			titles.append(custom_title)
		for b_id: int in BeatMatrixCellCls.extract_beat_ids(row):
			titles.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
		var note: String = str(row.get("notes", "")).strip_edges()
		lines.append("%d. [%s] %s%s" % [
			idx + 1, str(row.get("coord", "")), " + ".join(titles),
			"" if note.is_empty() else " — " + note
		])
	if not _story_text.is_empty():
		lines.append("")
		lines.append("## Story Treatment (IF / BUT / THEREFORE)")
		lines.append(_story_text)
	_export_markdown_file(stem, "\n".join(lines))

## Exports active workspace snapshot as a structured One-Page GDD Markdown file.
func _on_export_one_page_gdd_pressed() -> void:
	var title: String = _session_name_edit.text.strip_edges()
	if title.is_empty() and not DataStore.active_project_id.is_empty():
		var active_proj: Dictionary = DataStore.load_project(DataStore.active_project_id)
		title = str(active_proj.get("title", DataStore.active_project_id)).strip_edges()
	if title.is_empty():
		title = "one_page_gdd_%d" % int(Time.get_unix_time_from_system())
	var snapshot: Dictionary = _build_project_payload(title)
	snapshot["premise"] = _story_mission_edit.text.strip_edges()
	snapshot["updated_at"] = Time.get_datetime_string_from_system()
	_export_markdown_file(
		"%s_one_page_gdd" % title,
		DataStore.Tools.format_one_page_gdd_markdown(snapshot, DataStore.language)
	)

## Handles AI generation start signal.
func _on_generation_started(_mode: String) -> void:
	_stop_btn.disabled = false
	_metrics_label.text = Loc.t("streaming_lbl")

## Appends incoming streaming token to Narrative Output.
func _on_token_received(token: String) -> void:
	_story_text += token
	_story_output.append_text(token)

## Finalizes streaming state when AI response completes.
func _on_generation_finished(full_response: String) -> void:
	_stop_btn.disabled = true
	if _story_text.is_empty():
		_story_text = full_response
		_story_output.text = full_response
	_status_label.text = Loc.t("status_gen_done")
	_save_active_project(false)

## Reports AI backend error in status footer.
func _on_generation_error(error_message: String) -> void:
	_stop_btn.disabled = true
	_status_label.text = "AI Error: %s" % error_message

## Updates token throughput metrics in toolbar.
func _on_stream_metrics_updated(tokens_per_sec: float, total_tokens: int) -> void:
	_metrics_label.text = "%.1f tok/s | %d tokens" % [tokens_per_sec, total_tokens]

## Appends Propp Lab formula beats into the Saved Generated Beats Bank and switches to Stage 1.
func _on_send_formula_to_studio(
	beats: Array[int], framework_id: String, formula_note: String
) -> void:
	for beat_id: int in beats:
		_beat_bank.append({
			"uid": _next_bank_uid(), "beat_ids": [clampi(beat_id, 1, 55)],
			"notes": "", "locked": false
		})
	_select_framework_by_id(framework_id)
	if not formula_note.strip_edges().is_empty():
		var existing: String = _story_mission_edit.text.strip_edges()
		_story_mission_edit.text = (
			formula_note if existing.is_empty() else formula_note + "\n\n" + existing
		)
	_rebuild_bank_ui()
	_switch_stage(0)

## Applies framework and subtype sent from Frameworks & Craft tab.
func _on_use_framework_in_studio(framework_id: String, subtype: String) -> void:
	_select_framework_by_id(framework_id, subtype)
	_switch_stage(1)

## Appends a single beat sent from 55 Beats Library tab into the Beat Bank.
func _on_add_beat_to_studio(beat_id: int) -> void:
	var clamped: int = clampi(beat_id, 1, 55)
	_beat_bank.append({
		"uid": _next_bank_uid(), "beat_ids": [clamped], "notes": "", "locked": false
	})
	_rebuild_bank_ui()
	_save_active_project(false)
	_status_label.text = "#%d %s" % [clamped, DataStore.get_beat_title(clamped)]

## Loads newly activated project from [DataStore] when `project_opened` emits.
func _on_project_opened(project_id: String) -> void:
	if project_id.is_empty():
		_reset_empty_workspace()
		return
	var proj: Dictionary = DataStore.load_project(project_id)
	if not proj.is_empty():
		_load_project_into_ui(proj)
		_switch_stage(0, false)

## Refreshes UI chrome, dropdowns, matrix, and bank when global EN/RU language toggles.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	_populate_framework_dropdown()
	_rebuild_matrix_ui()
	_rebuild_bank_ui()

## Returns array index in `_beat_bank` matching `uid`, or `-1` if not found.
func _find_bank_index(uid: String) -> int:
	for i: int in range(_beat_bank.size()):
		if str(_beat_bank[i].get("uid", "")) == uid:
			return i
	return -1

## Generates a unique runtime UID string for a Beat Bank card.
func _next_bank_uid() -> String:
	_bank_uid_counter += 1
	return "bank_%d_%d" % [int(Time.get_unix_time_from_system()), _bank_uid_counter]

## Formats a localized string taking one integer placeholder safely.
func _format_loc_int(loc_key: String, val: int, fallback: String) -> String:
	var tmpl: String = Loc.t(loc_key)
	if tmpl == loc_key:
		return fallback
	return tmpl % val if tmpl.contains("%d") else "%s (%d)" % [tmpl, val]

## Formats a localized string taking one string placeholder safely.
func _format_loc_str(loc_key: String, val: String, fallback: String) -> String:
	var tmpl: String = Loc.t(loc_key)
	if tmpl == loc_key:
		return fallback
	return tmpl % val if tmpl.contains("%s") else "%s: %s" % [tmpl, val]
