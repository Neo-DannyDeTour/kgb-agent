## Beat Studio tab: multi-chapter V2 workflow with Matrix, Bank, Game Bible, and AI Writer.
class_name BeatStudioTab
extends MarginContainer
## Ordered macro framework IDs exposed in Stage 2 (including None, Random, and new frameworks).
const FRAMEWORK_CHOICES: Array[String] = [
	"none", "random", "campbell", "harmon", "propp", "borges",
	"booker", "vonnegut", "polti", "aristotle", "save_the_cat", "act_structures"
]
## Concrete framework IDs eligible when Macro Framework is set to Random.
const RANDOM_FRAMEWORK_IDS: Array[String] = [
	"campbell", "harmon", "propp", "borges", "booker",
	"vonnegut", "polti", "aristotle", "save_the_cat", "act_structures"
]
## Preloaded scripts so headless runs succeed regardless of class_name cache state.
const BeatMatrixCellCls = preload("res://scripts/ui/beat_matrix_cell.gd")
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")
const BeatCardColorsCls = preload("res://scripts/ui/beat_card_colors.gd")
const BeatBankCardCls = preload("res://scripts/ui/beat_bank_card.gd")
const BeatDeckControllerCls = preload("res://scripts/ui/beat_deck_controller.gd")
const BeatSlotDialogCls = preload("res://scripts/ui/beat_slot_dialog.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const GameBibleCardsPanelCls = preload("res://scripts/ui/game_bible_cards_panel.gd")
const DiagnosticsPanelCls = preload("res://scripts/ui/structural_diagnostics_panel.gd")
const PacingBarCls = preload("res://scripts/ui/project_pacing_bar.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")
const FormSubmitHelperCls = preload("res://scripts/ui/form_submit_helper.gd")
const ProppStudioHelperCls = preload("res://scripts/ui/propp_studio_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const ChapterContinuityCls = preload("res://scripts/data/chapter_continuity.gd")
const ChapterContinuityUICls = preload("res://scripts/ui/chapter_continuity_ui.gd")
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")
const PostGenReviewDialogCls = preload("res://scripts/ui/post_gen_review_dialog.gd")
const STORY_EDIT_DEBOUNCE_SEC: float = 0.6
const AI_FLUSH_INTERVAL_SEC: float = 0.06

var _project: Dictionary = {}
var _active_stage: int = 0
var _story_text_buf: StreamTextBufferCls = StreamTextBufferCls.new()
var _story_text: String:
	get:
		return _story_text_buf.to_text()
	set(value):
		_story_text_buf.set_text(value)
var _loading_story_ui: bool = false
var _story_dirty: bool = false
var _story_edit_timer: Timer = null
var _ai_flush_timer: Timer = null
var _story_stream_snapshot: String = ""
var _has_stream_snapshot: bool = false
var _showing_pitch_output: bool = false
var _bank_uid_counter: int = 0
var _chapter_dialog_mode: String = ""
var _suppress_matrix_spin: bool = false
var _suppress_chapter_sel: bool = false
var _suppress_self_project_open: bool = false
var _structure_dirty: bool = false
var _project_dirty: bool = false
var _chapter_dirty: bool = false
var _pending_chapter_id: String = ""
var _locale_dirty: bool = false
var _project_load_ui_count: int = 0
var _chapter_load_ui_count: int = 0
var _locale_refresh_count: int = 0
var _deferred_reload_queued: bool = false
var _deferred_reload_project_id: String = ""
var _deferred_reload_sources: Dictionary = {}
var _owns_ai_stream: bool = false
var _ai_stream_mode: String = ""
var _stream_target_chapter_id: String = ""
var _stream_output_buf: StreamTextBufferCls = StreamTextBufferCls.new()
var _recap_stream_chapter_id: String = ""
var _recap_stream_buf: StreamTextBufferCls = StreamTextBufferCls.new()
var _recap_stream_buffer: String:
	get:
		return _recap_stream_buf.to_text()
	set(value):
		_recap_stream_buf.set_text(value)
var _ai_pending_tokens_buf: StreamTextBufferCls = StreamTextBufferCls.new()
var _ai_pending_tokens: String:
	get:
		return _ai_pending_tokens_buf.to_text()
	set(value):
		_ai_pending_tokens_buf.set_text(value)
var _continuity_ui: Dictionary = {}
var _repair_stream_active: bool = false
var _repair_backup_text: String = ""
var _truncation_warning: String = ""
var _pending_proposals: Dictionary = {}
var _backtracking_checks: Array[CheckBox] = []
var _selected_coords: Array[String] = []
var _selected_coord_set: Dictionary = {}
var _selection_anchor: String = ""
var _cells_by_coord: Dictionary = {}
var _bank_cards_by_uid: Dictionary = {}
var _placed_count: int = 0
var _bt_count: int = 0
var _collapsed_acts: Dictionary = {}
var _act_headers: Dictionary = {}
var _act_bodies: Dictionary = {}
var _search_query: String = ""
var _color_filter: String = ""
var _pending_shrink_acts: int = 3
var _slot_dialog: ConfirmationDialog = null
var _chapter_name_dialog: ConfirmationDialog = null
var _chapter_name_edit: LineEdit = null
var _delete_chapter_dialog: ConfirmationDialog = null
var _bible_cards_panel: GameBibleCardsPanelCls = null
var _propp_ui: Dictionary = {}
var _shrink_guard_dialog: ConfirmationDialog = null
var _pacing_bar: PacingBarCls = null
var _pacing_dirty: bool = false
var _diag_panel: DiagnosticsPanelCls = null
var _custom_card_dialog: Dictionary = {}
var _review_dialog: PostGenReviewDialogCls = null
var _default_matrix_min_w: float = 420.0
var _default_bank_min_w: float = 220.0
var _default_prompt_min_w: float = 320.0
var _default_output_min_w: float = 340.0
var _primary_btn_styles: Dictionary = {}

@onready var _chapter_option: OptionButton = %ChapterOption
@onready var _undo_btn: Button = %UndoBtn
@onready var _redo_btn: Button = %RedoBtn
@onready var _stage1_pane: VBoxContainer = %Stage1Pane
@onready var _stage2_pane: VBoxContainer = %Stage2Pane
@onready var _stage3_pane: HSplitContainer = %Stage3Pane
@onready var _acts_spin: SpinBox = %ActsSpin
@onready var _deck_option: OptionButton = %DeckOption
@onready var _scene_target_spin: SpinBox = %SceneTargetSpin
@onready var _scene_count_badge: Label = %SceneCountBadge
@onready var _matrix_search_edit: LineEdit = %MatrixSearchEdit
@onready var _color_filter_option: OptionButton = %ColorFilterOption
@onready var _bulk_bank_btn: Button = %BulkBankBtn
@onready var _bulk_color_btn: MenuButton = %BulkColorBtn
@onready var _selection_action_bar: PanelContainer = %SelectionActionBar
@onready var _selection_count_label: Label = %SelectionCountLabel
@onready var _acts_vbox: VBoxContainer = %ActsVBox
@onready var _pacing_toggle_btn: Button = %PacingToggleBtn
@onready var _matrix_tools_toggle_btn: Button = %MatrixToolsToggleBtn
@onready var _matrix_secondary_row: HFlowContainer = %MatrixSecondaryRow
@onready var _bank_options_toggle_btn: Button = %BankOptionsToggleBtn
@onready var _bank_options_row: HFlowContainer = %BankOptionsRow
@onready var _bank_empty_drop_zone: PanelContainer = %BankEmptyDropZone
@onready var _bank_empty_drop_label: Label = %BankEmptyDropLabel
@onready var _matrix_scroll: ScrollContainer = $RootVBox/Stage1Pane/Stage1Split/MatrixPane/MatrixScroll
@onready var _matrix_pane: VBoxContainer = $RootVBox/Stage1Pane/Stage1Split/MatrixPane
@onready var _bank_pane: PanelContainer = %BankPane
@onready var _prompt_pane: VBoxContainer = $RootVBox/Stage3Pane/PromptPane
@onready var _output_pane: VBoxContainer = $RootVBox/Stage3Pane/OutputPane
@onready var _backtracking_panel: PanelContainer = %BacktrackingPanel
@onready var _backtracking_list: VBoxContainer = %BacktrackingList
@onready var _bank_list: VBoxContainer = %BankList
@onready var _beat_count_spin: SpinBox = %BeatCountSpin
@onready var _merge_spin: SpinBox = %MergeSpin
@onready var _roll_bank_btn: Button = %RollBankBtn
@onready var _custom_card_btn: Button = %CustomCardBtn
@onready var _pitch_beats_btn: Button = %PitchBeatsBtn
@onready var _deck_hint_label: Label = %DeckHintLabel
@onready var _characters_edit: TextEdit = %CharactersEdit
@onready var _world_edit: TextEdit = %WorldEdit
@onready var _items_edit: TextEdit = %ItemsEdit
@onready var _enemies_edit: TextEdit = %EnemiesEdit
@onready var _protagonist_edit: TextEdit = %ProtagonistEdit
@onready var _mechanics_label: Label = %MechanicsLabel
@onready var _mechanics_edit: TextEdit = %MechanicsEdit
@onready var _tone_edit: TextEdit = %ToneEdit
@onready var _strict_lore_check: CheckBox = %StrictLoreCheck
@onready var _story_mission_edit: TextEdit = %StoryMissionEdit
@onready var _framework_option: OptionButton = %FrameworkOption
@onready var _subtype_option: OptionButton = %SubtypeOption
@onready var _craft_lens_option: OptionButton = %CraftLensOption
@onready var _rich_examples_check: CheckBox = %RichBeatExamplesCheck
@onready var _prompt_edit: TextEdit = %PromptEdit
@onready var _copy_prompt_btn: Button = %CopyPromptBtn
@onready var _start_writing_btn: Button = %StartWritingBtn
@onready var _metrics_label: Label = %MetricsLabel
@onready var _stop_btn: Button = %StopBtn
@onready var _sync_to_bible_btn: Button = %SyncToBibleBtn
@onready var _session_name_edit: LineEdit = %SessionNameEdit
@onready var _load_session_option: OptionButton = %LoadSessionOption
@onready var _load_session_btn: Button = %LoadSessionBtn
@onready var _story_output: TextEdit = %StoryOutput
@onready var _status_label: Label = %StatusLabel
@onready var _open_settings_btn: Button = %OpenSettingsBtn

## Initializes dialogs, binds signals, and loads the active V2 project (or blank workspace).
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()
	_default_matrix_min_w = _matrix_pane.custom_minimum_size.x
	_default_bank_min_w = _bank_pane.custom_minimum_size.x
	_default_prompt_min_w = _prompt_pane.custom_minimum_size.x
	_default_output_min_w = _output_pane.custom_minimum_size.x
	_story_edit_timer = Timer.new()
	_story_edit_timer.one_shot = true
	_story_edit_timer.wait_time = STORY_EDIT_DEBOUNCE_SEC
	_story_edit_timer.timeout.connect(_commit_story_edit)
	add_child(_story_edit_timer)
	_ai_flush_timer = Timer.new()
	_ai_flush_timer.one_shot = true
	_ai_flush_timer.wait_time = AI_FLUSH_INTERVAL_SEC
	_ai_flush_timer.timeout.connect(_flush_pending_ai_tokens)
	add_child(_ai_flush_timer)
	_build_dialogs()
	_propp_ui = ProppStudioHelperCls.build_stage2_propp_ui(
		_stage2_pane.get_node("Stage2Scroll/Stage2Form") as VBoxContainer,
		_stage2_pane.get_node("Stage2Scroll/Stage2Form/MacroPanel/MacroVBox") as VBoxContainer,
		_on_propp_archetype_committed,
		_on_use_protagonist_for_hero
	)
	_continuity_ui = ChapterContinuityUICls.build_stage2_continuity_ui(
		_stage2_pane.get_node("Stage2Scroll/Stage2Form") as VBoxContainer,
		_on_continuity_recap_committed,
		_on_summarize_recap_pressed
	)
	_connect_ui_signals()
	_bind_global_events(true)
	BeatSlotDialogCls.populate_framework_dropdown(
		_framework_option, _subtype_option, FRAMEWORK_CHOICES
	)
	BeatSlotDialogCls.populate_craft_lens_dropdown(_craft_lens_option)
	_populate_backtracking_checklist()
	_refresh_session_dropdown()
	_cache_primary_btn_styles()
	_apply_localization()
	_sync_offline_stage3_ui()
	var loaded: bool = false
	if not DataStore.active_project_id.is_empty():
		var active_proj: Dictionary = DataStore.load_project(DataStore.active_project_id)
		if not active_proj.is_empty():
			_load_project_into_ui(active_proj)
			loaded = true
	if not loaded:
		_reset_empty_workspace()
	_update_history_buttons()
	_switch_stage(0, false)
	_status_label.text = Loc.t("status_ready")
	BeatMatrixCellCls.set_kb_drag_payload_listener(_on_kb_drag_payload_changed)
## Flushes pending edits before application window shutdown.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_flush_pending_edits()
## Flushes pending edits and disconnects all global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	_flush_pending_edits()
	BeatMatrixCellCls.clear_kb_drag_payload_listener(_on_kb_drag_payload_changed)
	if _story_edit_timer != null:
		_story_edit_timer.stop()
	_clear_pending_ai_tokens()
	_deferred_reload_queued = false
	_deferred_reload_project_id = ""
	_deferred_reload_sources.clear()
	_bind_global_events(false)
## Refreshes affected bank cards and matrix cells when keyboard pick-up state changes.
func _on_kb_drag_payload_changed(old_payload: Dictionary, new_payload: Dictionary) -> void:
	_refresh_kb_pickup_payload_widgets(old_payload)
	_refresh_kb_pickup_payload_widgets(new_payload)
	_refresh_bank_empty_drop_zone_state()
## Refreshes valid bank card or matrix cell widgets referenced by a pick-up payload.
func _refresh_kb_pickup_payload_widgets(payload: Dictionary) -> void:
	if payload.is_empty():
		return
	var dtype: String = str(payload.get("type", ""))
	if dtype == BeatMatrixCellCls.DRAG_TYPE_BANK:
		var uid: String = str(payload.get("uid", ""))
		if uid.is_empty():
			return
		var card_var: Variant = _bank_cards_by_uid.get(uid)
		if is_instance_valid(card_var) and card_var is BeatBankCard:
			(card_var as BeatBankCard).refresh_panel_style()
	elif dtype == BeatMatrixCellCls.DRAG_TYPE_CELL:
		_refresh_matrix_cell_panel_style(str(payload.get("from_coord", "")))
	elif dtype == BeatMatrixCellCls.DRAG_TYPE_MULTI:
		var coords_var: Variant = payload.get("from_coords")
		if coords_var is Array:
			for coord_item: Variant in coords_var as Array:
				_refresh_matrix_cell_panel_style(str(coord_item))
## Refreshes a single matrix cell's panel style if still valid in `_cells_by_coord`.
func _refresh_matrix_cell_panel_style(coord: String) -> void:
	if coord.is_empty():
		return
	var cell_var: Variant = _cells_by_coord.get(coord)
	if is_instance_valid(cell_var) and cell_var is BeatMatrixCell:
		(cell_var as BeatMatrixCell).refresh_panel_style()
## Handles centralized InputMap actions dispatched from [MainController].
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	match action_name:
		&"save": _on_save_project_pressed()
		&"export": _on_export_md_pressed()
		&"new_item":
			if _active_stage == 0: _on_add_beat_slot_requested(0)
			else: handled = false
		&"cancel_or_clear":
			if AIBackend.is_streaming(): _on_stop_pressed()
			elif not _selected_coords.is_empty() or BeatMatrixCellCls.has_kb_drag_payload():
				_apply_selection_change([])
				_selection_anchor = ""
				BeatMatrixCellCls.clear_kb_drag_payload()
				_update_bulk_buttons()
			else: handled = false
		&"delete_item": handled = _handle_delete_shortcut()
		&"duplicate_item": handled = _handle_matrix_shortcut_op(true)
		_: handled = false
	return handled

## Deletes selected/focused Stage 1 matrix cells, or falls back to a focused BeatBankCard.
func _handle_delete_shortcut() -> bool:
	if _handle_matrix_shortcut_op(false):
		return true
	if _active_stage != 0 or not _selected_coords.is_empty():
		return false
	var bank_uid: String = _resolve_focused_bank_uid()
	if bank_uid.is_empty():
		return false
	_on_bank_remove_requested(bank_uid)
	return true

## Returns the UID of the focused [BeatBankCard] ancestor (ignoring inline text editors).
func _resolve_focused_bank_uid() -> String:
	var vp: Viewport = get_viewport()
	if vp == null:
		return ""
	var owner: Control = vp.gui_get_focus_owner()
	if owner == null or owner is LineEdit or owner is TextEdit:
		return ""
	var node: Node = owner
	while node != null:
		if node is BeatBankCard:
			var uid: String = str((node as BeatBankCard).card_uid).strip_edges()
			if not uid.is_empty() and _find_bank_index(uid) >= 0:
				return uid
			return ""
		node = node.get_parent()
	return ""

## Executes keyboard delete or duplicate on selected/focused Stage 1 matrix cells.
func _handle_matrix_shortcut_op(do_dup: bool) -> bool:
	if _active_stage != 0: return false
	var coords: Array[String] = _get_selected_coords()
	if coords.is_empty():
		var focused: String = BeatMatrixOpsCls.resolve_focused_coord(get_viewport())
		if (
			not focused.is_empty()
			and BeatMatrixOpsCls.is_coord_visible(
				_get_active_cells(), focused, _search_query, _color_filter
			)
		):
			coords.append(focused)
	if coords.is_empty(): return false
	var mat: Dictionary = _get_active_matrix()
	var count: int = 0
	var history_label: String = ""
	if do_dup:
		count = BeatMatrixOpsCls.duplicate_coords(_project, _get_active_chapter(), mat, coords)
		history_label = "Duplicate %d beat(s)" % count
	else:
		var del_res: Dictionary = BeatMatrixOpsCls.clear_or_delete_coords_detailed(mat, coords)
		var cleared: int = int(del_res.get("cleared", 0))
		var deleted_slots: int = int(del_res.get("deleted_slots", 0))
		if cleared > 0:
			ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
			count = cleared
			history_label = "Delete %d beat(s)" % cleared
		elif deleted_slots > 0:
			BeatDeckControllerCls.adjust_target_on_slot_delta(mat, -deleted_slots)
			count = deleted_slots
			history_label = "Delete %d empty slot(s)" % deleted_slots
	if count <= 0: return false
	if not do_dup:
		ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
		ProjectSchemaCls.prune_orphaned_beat_links(_project)
	_clear_selection()
	_rebuild_matrix_ui()
	_save_active_project(false, history_label)
	return true

## Verifies mandatory scene node references.
func _verify_invariants() -> void:
	assert(_chapter_option != null and _undo_btn != null and _redo_btn != null)
	assert(_stage1_pane != null and _stage2_pane != null and _stage3_pane != null)
	assert(_acts_vbox != null and _bank_list != null and _prompt_edit != null)
	assert(_selection_action_bar != null and _selection_count_label != null)
	assert(_bank_empty_drop_zone != null and _bank_empty_drop_label != null)
	assert(_framework_option != null and _subtype_option != null and _story_output != null)
	assert(_craft_lens_option != null and _rich_examples_check != null)
	assert(_characters_edit != null and _items_edit != null and _world_edit != null)
	assert(_mechanics_edit != null)

## Instantiates the unified [BeatSlotDialog] and chapter/shrink confirmation dialogs.
func _build_dialogs() -> void:
	_slot_dialog = BeatSlotDialogCls.new()
	add_child(_slot_dialog)
	_slot_dialog.connect(&"slot_saved", _on_slot_dialog_saved)
	_chapter_name_dialog = BeatCardColorsCls.make_confirm_dialog(
		self, Vector2i(420, 130), _on_chapter_name_confirmed
	)
	_chapter_name_edit = LineEdit.new()
	_chapter_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chapter_name_dialog.add_child(_chapter_name_edit)
	_chapter_name_dialog.register_text_enter(_chapter_name_edit)
	_delete_chapter_dialog = BeatCardColorsCls.make_confirm_dialog(
		self, Vector2i(420, 130), _on_delete_chapter_confirmed
	)
	_shrink_guard_dialog = BeatCardColorsCls.make_confirm_dialog(
		self, Vector2i(440, 150), _on_shrink_guard_confirmed
	)
	_bible_cards_panel = GameBibleCardsPanelCls.mount_in_stage2(
		_stage2_pane, _strict_lore_check, _on_entities_changed
	)
	_pacing_bar = PacingBarCls.create_in(_stage1_pane, 0)
	_pacing_bar.visible = false
	_diag_panel = DiagnosticsPanelCls.create_in(_story_output.get_parent(), "treatment")
	_diag_panel.fix_with_ai_requested.connect(_on_fix_story_with_ai_pressed)
	_custom_card_dialog = BeatDeckControllerCls.create_custom_card_dialog(
		self, _on_custom_card_created
	)
	_review_dialog = PostGenReviewDialogCls.new()
	add_child(_review_dialog)
	_review_dialog.sync_confirmed.connect(_on_review_sync_confirmed)

## Connects chapter bar, Stage 1/2/3 controls, and bank drag-forwarding signals.
func _connect_ui_signals() -> void:
	var btn_pairs: Array[Array] = [
		["AddChapterBtn", _open_chapter_dialog.bind("add")],
		["RenameChapterBtn", _open_chapter_dialog.bind("rename")],
		["MoveChapterUpBtn", _on_move_chapter.bind(-1)],
		["MoveChapterDownBtn", _on_move_chapter.bind(1)],
		["DeleteChapterBtn", _on_delete_chapter_pressed],
		["UndoBtn", DataStore.undo_project], ["RedoBtn", DataStore.redo_project],
		["Stage1Btn", _switch_stage.bind(0)], ["Stage2Btn", _switch_stage.bind(1)],
		["Stage3Btn", _switch_stage.bind(2)], ["ClearMatrixBtn", _on_clear_matrix_pressed],
		["SaveProjectBtn", _on_save_project_pressed], ["PitchBeatsBtn", _on_pitch_beats_pressed],
		["ApproveBeatsBtn", _switch_stage.bind(1)],
		["RollBankBtn", func() -> void: _append_rolled_to_bank(int(_beat_count_spin.value), true)],
		["AddBeatBtn", _append_rolled_to_bank.bind(1, false)],
		["Add5BeatsBtn", _append_rolled_to_bank.bind(5, false)],
		["CustomCardBtn", func() -> void: BeatDeckControllerCls.open_custom_card_dialog(
			_custom_card_dialog
		)],
		["ClearBankBtn", _on_clear_bank_pressed],
		["AcceptWorldBtn", func() -> void: _assemble_and_fill_prompt(true); _switch_stage(2)],
		["RebuildPromptBtn", _assemble_and_fill_prompt.bind(false)],
		["CopyPromptBtn", _on_copy_prompt_pressed],
		["StartWritingBtn", _on_start_writing_pressed], ["StopBtn", _on_stop_pressed],
		["CopyBtn", _on_copy_pressed], ["SyncToBibleBtn", _on_sync_to_bible_pressed],
		["SaveSessionBtn", _on_save_session_pressed],
		["LoadSessionBtn", _on_load_session_pressed], ["ExportMdBtn", _on_export_md_pressed],
		["ExportOnePageGddBtn", _on_export_one_page_gdd_pressed],
		["OpenSettingsBtn", func() -> void: Events.switch_main_tab.emit(MainController.TAB_SETTINGS)]
	]
	for pair: Array in btn_pairs:
		var btn_node: Node = get_node(NodePath("%" + str(pair[0])))
		if btn_node is Button:
			(btn_node as Button).pressed.connect(pair[1])
	var save_session_btn: Button = get_node(NodePath("%SaveSessionBtn")) as Button
	FormSubmitHelperCls.bind_submit(
		_session_name_edit, _on_save_session_pressed, save_session_btn, true
	)
	_chapter_option.item_selected.connect(_on_chapter_selected)
	_acts_spin.value_changed.connect(_on_matrix_dims_changed)
	_deck_option.item_selected.connect(_on_deck_source_selected)
	_scene_target_spin.value_changed.connect(_on_scene_target_changed)
	_matrix_search_edit.text_changed.connect(_on_matrix_search_changed)
	_color_filter_option.item_selected.connect(_on_color_filter_selected)
	_bulk_bank_btn.pressed.connect(_on_bulk_send_to_bank_pressed)
	_bulk_color_btn.get_popup().id_pressed.connect(_on_bulk_color_selected)
	_pacing_toggle_btn.toggled.connect(func(pressed: bool) -> void:
		if _pacing_bar != null:
			_pacing_bar.visible = pressed
			if pressed and _pacing_dirty:
				_pacing_dirty = false
				_pacing_bar.refresh_from_project(_project)
	)
	_matrix_tools_toggle_btn.toggled.connect(func(pressed: bool) -> void:
		_matrix_secondary_row.visible = pressed
		_matrix_tools_toggle_btn.text = "%s %s" % [
			Loc.t("matrix_tools_toggle_btn"), "▾" if pressed else "▸"
		]
	)
	_bank_options_toggle_btn.toggled.connect(func(pressed: bool) -> void:
		_bank_options_row.visible = pressed
		_bank_options_toggle_btn.text = "%s %s" % [
			Loc.t("bank_options_toggle_btn"), "▾" if pressed else "▸"
		]
	)
	for ctrl_name: String in ["BankPane", "BankScroll", "BankList", "BankEmptyDropZone"]:
		var ctrl_node: Node = get_node(NodePath("%" + ctrl_name))
		if ctrl_node is Control:
			(ctrl_node as Control).set_drag_forwarding(Callable(), _can_drop_on_bank, _drop_on_bank)
	_bank_empty_drop_zone.gui_input.connect(_on_bank_empty_drop_zone_gui_input)
	_bank_empty_drop_zone.focus_entered.connect(_refresh_bank_empty_drop_zone_state)
	_bank_empty_drop_zone.focus_exited.connect(_refresh_bank_empty_drop_zone_state)
	_framework_option.item_selected.connect(_on_framework_selected)
	_subtype_option.item_selected.connect(_on_subtype_selected)
	_craft_lens_option.item_selected.connect(_on_craft_lens_selected)
	_rich_examples_check.toggled.connect(_on_rich_examples_toggled)
	_strict_lore_check.toggled.connect(_on_strict_lore_toggled)
	for pair: Array in [
		[_characters_edit, "characters"], [_world_edit, "world"], [_items_edit, "items"],
		[_enemies_edit, "enemies"], [_protagonist_edit, "protagonist"],
		[_mechanics_edit, "gameplay_mechanics"], [_tone_edit, "tone_constraints"]
	]:
		var edit: TextEdit = pair[0]
		edit.focus_exited.connect(_on_bible_field_committed.bind(str(pair[1]), edit))
		TextEditFocusHelperCls.install_tab_traversal(edit)
	_story_mission_edit.focus_exited.connect(_on_mission_committed)
	visibility_changed.connect(_on_visibility_changed)
	TextEditFocusHelperCls.install_tab_traversal(_story_mission_edit)
	_prompt_edit.focus_exited.connect(_on_prompt_committed)
	TextEditFocusHelperCls.install_tab_traversal(_prompt_edit)
	_story_output.text_changed.connect(_on_story_output_text_changed)
	_story_output.focus_exited.connect(_commit_story_edit)
	TextEditFocusHelperCls.install_tab_traversal(_story_output)

## Connects or disconnects all global [Events] listeners symmetrically.
func _bind_global_events(do_connect: bool) -> void:
	for pair: Array in [
		[Events.generation_started, _on_generation_started],
		[Events.thinking_started, _on_thinking_started],
		[Events.token_received, _on_token_received],
		[Events.generation_truncated, _on_generation_truncated],
		[Events.generation_finished, _on_generation_finished],
		[Events.generation_cancelled, _on_generation_cancelled],
		[Events.generation_error, _on_generation_error],
		[Events.prompt_warning, _on_prompt_warning],
		[Events.stream_metrics_updated, _on_stream_metrics_updated],
		[Events.send_formula_to_studio, _on_send_formula_to_studio],
		[Events.use_framework_in_studio, _on_use_framework_in_studio],
		[Events.use_craft_lens_in_studio, _on_use_craft_lens_in_studio],
		[Events.add_beat_to_studio, _on_add_beat_to_studio],
		[Events.provider_changed, _on_provider_changed],
		[Events.language_changed, _on_language_changed],
		[Events.project_opened, _on_project_opened], [Events.history_changed, _on_history_changed],
		[Events.project_structure_changed, _on_project_structure_changed],
		[Events.active_chapter_changed, _on_active_chapter_changed],
		[Events.focus_beat_in_studio, _on_focus_beat_in_studio],
		[Events.flush_pending_edits_requested, _flush_all_pending_edits]
	]:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if do_connect and not sig.is_connected(cb):
			sig.connect(cb)
		elif not do_connect and sig.is_connected(cb):
			sig.disconnect(cb)
## Switches stages, applies localization, syncs Bible/chapter fields, and builds UI lists.
func _switch_stage(stage_idx: int, auto_save: bool = true) -> void:
	_commit_story_edit()
	_sync_text_fields_to_project()
	_active_stage = clampi(stage_idx, 0, 2)
	_stage1_pane.visible = (_active_stage == 0)
	_stage2_pane.visible = (_active_stage == 1)
	_stage3_pane.visible = (_active_stage == 2)
	for i: int in range(3):
		var s_node: Node = get_node(NodePath("%Stage" + str(i + 1) + "Btn"))
		if s_node is Button:
			(s_node as Button).set_pressed_no_signal(_active_stage == i)
	if _active_stage == 2 and _prompt_edit.text.strip_edges().is_empty():
		_assemble_and_fill_prompt(false)
	if auto_save and not DataStore.active_project_id.is_empty():
		_save_active_project(false, "")
	if is_visible_in_tree():
		var panes: Array[Control] = [_stage1_pane, _stage2_pane, _stage3_pane]
		FocusLifecycleCls.focus_view(panes[_active_stage])
func _apply_localization() -> void:
	BeatSlotDialogCls.apply_studio_localization(self, _chapter_name_edit)
	_mechanics_label.text = Loc.t("bible_mechanics_lbl")
	_mechanics_edit.placeholder_text = Loc.t("bible_mechanics_ph")
	_story_output.placeholder_text = Loc.t("story_output_ph")
	if _bible_cards_panel != null:
		_bible_cards_panel.apply_localization()
	ProppStudioHelperCls.apply_localization(_propp_ui)
	ProppStudioHelperCls.refresh_formula_summary(_propp_ui, _get_active_chapter())
	_delete_chapter_dialog.title = Loc.t("delete_chapter_btn")
	_delete_chapter_dialog.dialog_text = Loc.t("confirm_delete_chapter")
	_metrics_label.text = Loc.t("streaming_lbl") if AIBackend.is_streaming() else Loc.t("idle_lbl")
	_open_settings_btn.text = Loc.t("open_ai_settings_btn")
	_pitch_beats_btn.text = Loc.t("stage1_pitch_beats_btn")
	_sync_to_bible_btn.text = Loc.t("postgen_manual_sync_btn")
	_sync_to_bible_btn.tooltip_text = Loc.t("postgen_manual_sync_tip")
	_pacing_toggle_btn.text = Loc.t("pacing_toggle_btn")
	_matrix_tools_toggle_btn.text = "%s %s" % [
		Loc.t("matrix_tools_toggle_btn"), "▾" if _matrix_tools_toggle_btn.button_pressed else "▸"
	]
	_bank_options_toggle_btn.text = "%s %s" % [
		Loc.t("bank_options_toggle_btn"), "▾" if _bank_options_toggle_btn.button_pressed else "▸"
	]
	if _review_dialog != null:
		_review_dialog.apply_localization()
	_pacing_bar.apply_localization()
	_diag_panel.apply_localization()
	ChapterContinuityUICls.apply_localization(_continuity_ui)
	BeatDeckControllerCls.apply_localization(
		_deck_option, _scene_target_spin, _custom_card_btn,
		_roll_bank_btn, _deck_hint_label, _scene_count_badge, _get_active_matrix()
	)
	if _selection_action_bar != null and _selection_action_bar.visible:
		var sel_cnt: int = _count_filled_selection(_get_active_cells(), _selected_coords)
		_selection_count_label.text = _fmt_loc(
			"selection_count_fmt", sel_cnt, "%d selected" % sel_cnt
		)
	_refresh_bank_empty_drop_zone_state()
	_sync_offline_stage3_ui()

## Returns active chapter dict, matrix dict, cells dict, Bible dict, or bank array.
func _get_active_chapter() -> Dictionary:
	return ProjectSchemaCls.get_active_chapter(_project)
## Returns the chapter dictionary matching `chapter_id` in `_project`, or `{}` if missing.
func _find_chapter_by_id(chapter_id: String) -> Dictionary:
	if chapter_id.is_empty():
		return {}
	var idx: int = ProjectSchemaCls.find_chapter_index(_project, chapter_id)
	if idx < 0:
		return {}
	var chs_var: Variant = _project.get("chapters")
	if chs_var is Array and idx < (chs_var as Array).size():
		var ch_var: Variant = (chs_var as Array)[idx]
		if ch_var is Dictionary:
			return ch_var
	return {}
## Returns true when the currently active chapter matches `_stream_target_chapter_id`.
func _is_stream_target_chapter_active() -> bool:
	if _ai_stream_mode == "recap":
		return (
			_recap_stream_chapter_id.is_empty()
			or str(_get_active_chapter().get("id", "")) == _recap_stream_chapter_id
		)
	return (
		_stream_target_chapter_id.is_empty()
		or str(_get_active_chapter().get("id", "")) == _stream_target_chapter_id
	)
func _ensure_dict(parent: Dictionary, key: String, fallback: Dictionary) -> Dictionary:
	var val: Variant = parent.get(key)
	if val is Dictionary:
		return val
	parent[key] = fallback
	return fallback
func _get_active_matrix() -> Dictionary:
	return _ensure_dict(
		_get_active_chapter(), "matrix", {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}
	)
func _get_active_cells() -> Dictionary:
	return _ensure_dict(_get_active_matrix(), "cells", {})
func _get_bible() -> Dictionary:
	return _ensure_dict(_project, "bible", ProjectSchemaCls.make_default_bible())
func _get_active_bank() -> Array:
	var ch: Dictionary = _get_active_chapter()
	var bank_var: Variant = ch.get("beat_bank")
	if bank_var is Array:
		return bank_var
	var fresh: Array = []
	ch["beat_bank"] = fresh
	return fresh
## Resets the workspace to an unsaved blank V2 game project.
func _reset_empty_workspace() -> void:
	_load_project_into_ui(ProjectSchemaCls.create_game_project("", "Untitled Project", "Chapter 1"))
## Loads a V2 project dictionary into the chapter bar and all 3 stages.
func _load_project_into_ui(proj: Dictionary, preserve_ui_state: bool = false) -> void:
	_project_load_ui_count += 1
	var prev_pid: String = str(_project.get("id", ""))
	var prev_ch_id: String = str(_project.get("active_chapter_id", ""))
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	if (
		preserve_ui_state
		and not prev_ch_id.is_empty()
		and prev_pid == str(norm.get("id", ""))
		and ProjectSchemaCls.find_chapter_index(norm, prev_ch_id) >= 0
	):
		norm["active_chapter_id"] = prev_ch_id
	var same_chapter: bool = (
		preserve_ui_state
		and not prev_pid.is_empty()
		and prev_pid == str(norm.get("id", ""))
		and prev_ch_id == str(norm.get("active_chapter_id", ""))
	)
	if not same_chapter:
		_clear_selection()
	_project = norm
	EntityRegistryCls.auto_migrate_bible_prose(_project)
	_refresh_chapter_bar()
	_apply_bible_to_ui()
	_load_active_chapter_into_ui(same_chapter)
## Rebuilds the Chapter switcher dropdown and updates Up/Down/Delete button states.
func _refresh_chapter_bar() -> void:
	_suppress_chapter_sel = true
	BeatSlotDialogCls.refresh_chapter_dropdown(
		_chapter_option, get_node(NodePath("%MoveChapterUpBtn")) as BaseButton,
		get_node(NodePath("%MoveChapterDownBtn")) as BaseButton,
		get_node(NodePath("%DeleteChapterBtn")) as BaseButton, _project
	)
	_suppress_chapter_sel = false
## Populates shared Game Bible fields in Stage 2 from `_project["bible"]`.
func _apply_bible_to_ui() -> void:
	var bible: Dictionary = _get_bible()
	_characters_edit.text = str(bible.get("characters", ""))
	_world_edit.text = str(bible.get("world", ""))
	_items_edit.text = str(bible.get("items", ""))
	_enemies_edit.text = str(bible.get("enemies", ""))
	_protagonist_edit.text = str(bible.get("protagonist", ""))
	_mechanics_edit.text = str(bible.get("gameplay_mechanics", ""))
	_tone_edit.text = str(bible.get("tone_constraints", ""))
	_strict_lore_check.set_pressed_no_signal(bool(bible.get("strict_user_lore", true)))
	if _bible_cards_panel != null:
		_bible_cards_panel.set_project(_project)
	ProppStudioHelperCls.apply_archetypes_to_ui(_propp_ui, bible)

## Loads active chapter matrix, bank, mission, framework, prompt, and story into UI.
func _load_active_chapter_into_ui(preserve_ui_state: bool = false) -> void:
	_chapter_load_ui_count += 1
	var ch: Dictionary = _get_active_chapter()
	var mat: Dictionary = _get_active_matrix()
	_suppress_matrix_spin = true
	_acts_spin.value = float(clampi(int(mat.get("act_count", 3)), 1, 5))
	_suppress_matrix_spin = false
	for card_var: Variant in _get_active_bank():
		if card_var is Dictionary:
			var card_d: Dictionary = card_var
			if str(card_d.get("uid", "")).is_empty():
				card_d["uid"] = _next_bank_uid()
	BeatSlotDialogCls.select_framework_by_id(
		_framework_option, _subtype_option,
		str(ch.get("framework_id", "none")), str(ch.get("subtype", ""))
	)
	BeatSlotDialogCls.select_craft_lens_by_id(
		_craft_lens_option, str(ch.get("craft_lens_id", "none"))
	)
	_rich_examples_check.set_pressed_no_signal(bool(ch.get("include_beat_examples", false)))
	_story_mission_edit.text = str(ch.get("mission", ""))
	var saved_mods: Array[String] = DataStore.normalize_backtracking_mods(
		ch.get("backtracking_mods")
	)
	_apply_backtracking_selection_to_checks(saved_mods)
	_session_name_edit.text = str(_project.get("title", ""))
	_prompt_edit.text = str(ch.get("prompt_text", ""))
	if _owns_ai_stream and _is_stream_target_chapter_active() and _ai_stream_mode != "recap":
		if _story_edit_timer != null:
			_story_edit_timer.stop()
		_story_dirty = false
		_showing_pitch_output = false
		_set_story_output_text(_stream_output_buf.to_text())
	elif preserve_ui_state and _story_dirty and _story_output != null and not _owns_ai_stream:
		_story_text = _story_output.text
		if _showing_pitch_output:
			ch["pitch_text"] = _story_text
		else:
			ch["story_text"] = _story_text
	else:
		if _story_edit_timer != null:
			_story_edit_timer.stop()
		_story_dirty = false
		_showing_pitch_output = false
		_set_story_output_text(str(ch.get("story_text", "")))
	ProppStudioHelperCls.refresh_formula_summary(_propp_ui, ch)
	ChapterContinuityUICls.refresh_from_project(_continuity_ui, _project, ch, DataStore.language)
	if _owns_ai_stream and _ai_stream_mode == "recap" and _is_stream_target_chapter_active():
		var recap_edit: TextEdit = _continuity_ui.get("recap_edit") as TextEdit
		if recap_edit != null:
			recap_edit.text = _recap_stream_buffer
	if not preserve_ui_state:
		_collapsed_acts.clear()
	_rebuild_matrix_ui()
	_rebuild_bank_ui()
	_run_story_diagnostics()

## Copies current Stage 2/3 text fields into `_project` without saving to disk.
func _sync_text_fields_to_project() -> void:
	var bible: Dictionary = _get_bible()
	for pair: Array in [
		["characters", _characters_edit], ["world", _world_edit], ["items", _items_edit],
		["enemies", _enemies_edit], ["protagonist", _protagonist_edit],
		["gameplay_mechanics", _mechanics_edit], ["tone_constraints", _tone_edit]
	]:
		bible[str(pair[0])] = (pair[1] as TextEdit).text
	bible["strict_user_lore"] = _strict_lore_check.button_pressed
	ProppStudioHelperCls.sync_archetypes_from_ui(_propp_ui, bible)
	var ch: Dictionary = _get_active_chapter()
	if not ch.is_empty():
		ch["mission"] = _story_mission_edit.text
		ch["backtracking_mods"] = _collect_persisted_backtracking_mods(ch)
		ch["prompt_text"] = _prompt_edit.text
		if not _owns_ai_stream:
			if _story_output != null:
				_story_text = _story_output.text
			if _showing_pitch_output:
				ch["pitch_text"] = _story_text_buf.to_text()
			else:
				ch["story_text"] = _story_text_buf.to_text()
		ch["framework_id"] = str(
			_framework_option.get_item_metadata(maxi(0, _framework_option.selected))
		)
		var sub_idx: int = _subtype_option.selected
		ch["subtype"] = "" if sub_idx < 0 else str(_subtype_option.get_item_metadata(sub_idx))

## Builds merged lore dict (shared Bible + Propp archetypes + chapter propp) for AI prompts.
		ch["craft_lens_id"] = _get_selected_craft_lens_id()
		ch["include_beat_examples"] = _rich_examples_check.button_pressed
		if not _owns_ai_stream:
			ChapterContinuityUICls.sync_to_chapter(_continuity_ui, ch)
## Builds merged lore dict (shared Bible + active chapter title & mission) for AI prompts.
func _collect_merged_lore_dict() -> Dictionary:
	var ch: Dictionary = _get_active_chapter()
	return {
		"characters": _characters_edit.text, "world": _world_edit.text,
		"items": _items_edit.text, "enemies": _enemies_edit.text,
		"protagonist": _protagonist_edit.text, "gameplay_mechanics": _mechanics_edit.text,
		"tone_constraints": _tone_edit.text,
		"strict_user_lore": _strict_lore_check.button_pressed,
		"entities": EntityRegistryCls.get_entities(_project),
		"propp_archetypes": ProppStudioHelperCls.collect_archetypes_from_ui(_propp_ui),
		"propp": ProjectSchemaCls.normalize_chapter_propp(ch.get("propp")),
		"one_page_gdd": ProjectSchemaCls.normalize_one_page_gdd(
			_project.get("one_page_gdd"), str(_project.get("title", ""))
		),
		"chapter_title": str(ch.get("title", "")),
		"story_mission": _story_mission_edit.text,
		"prior_chapters_continuity": ChapterContinuityCls.build_prior_chapters_recap(
			_project, str(ch.get("id", "")), DataStore.language
		)
	}
## Populates the 14 Backtracking Modifiers checkboxes for Beat #31.
func _populate_backtracking_checklist() -> void:
	_backtracking_checks = BeatSlotDialogCls.populate_backtracking_checklist(_backtracking_list)
## Rebuilds the Act columns and [BeatMatrixCell] grids in Stage 1.
func _rebuild_matrix_ui(focus_coord: String = "", refresh_pacing: bool = true) -> void:
	var view_opts: Dictionary = {
		"collapsed_acts": _collapsed_acts,
		"search_query": _search_query,
		"color_filter": _color_filter,
		"focus_coord": focus_coord
	}
	var stats: Dictionary = BeatSlotDialogCls.build_matrix_grid(
		_acts_vbox, _get_active_matrix(), _get_active_cells(), self,
		_selected_coord_set, _cells_by_coord, EntityRegistryCls.build_entity_map(_project),
		view_opts, _act_headers, _act_bodies
	)
	_placed_count = int(stats.get("placed", 0))
	_bt_count = int(stats.get("bt_count", 0))
	_apply_matrix_summary(refresh_pacing)
func _apply_matrix_summary(refresh_pacing: bool = true) -> void:
	get_node(NodePath("%StageSummaryLabel")).set(
		&"text", _fmt_loc("beats_summary_fmt", _placed_count, "%d beats" % _placed_count)
	)
	var was_bt_visible: bool = _backtracking_panel.visible
	var next_bt_visible: bool = (_bt_count > 0)
	if was_bt_visible and not next_bt_visible:
		var ch: Dictionary = _get_active_chapter()
		if not ch.is_empty():
			ch["backtracking_mods"] = _collect_persisted_backtracking_mods(ch)
	_backtracking_panel.visible = next_bt_visible
	_update_bulk_buttons()
	if refresh_pacing:
		_invalidate_pacing_bar()
	BeatDeckControllerCls.sync_controls(
		_deck_option, _scene_target_spin, _scene_count_badge,
		_deck_hint_label, _roll_bank_btn, _get_active_matrix()
	)
func _invalidate_pacing_bar() -> void:
	if _pacing_bar == null:
		return
	if not _pacing_bar.visible:
		_pacing_dirty = true
		return
	_pacing_dirty = false
	_pacing_bar.refresh_from_project(_project)
func _refresh_matrix_cell(coord_key: String, refresh_pacing: bool = true) -> void:
	var view_opts: Dictionary = {
		"search_query": _search_query,
		"color_filter": _color_filter
	}
	var res: Dictionary = BeatMatrixOpsCls.refresh_matrix_cell(
		_cells_by_coord, _get_active_cells(), coord_key, _selected_coord_set.has(coord_key),
		EntityRegistryCls.build_entity_map(_project), view_opts
	)
	if not bool(res.get("ok", false)):
		_rebuild_matrix_ui("", refresh_pacing)
		return
	if not bool(res.get("visible", true)):
		if _selected_coord_set.has(coord_key):
			var next_coords: Array[String] = _selected_coords.duplicate()
			next_coords.erase(coord_key)
			_apply_selection_change(next_coords)
		if _selection_anchor == coord_key:
			_selection_anchor = ""
	_placed_count += int(res.get("placed_delta", 0))
	_bt_count += int(res.get("bt_delta", 0))
	_update_act_header_count(int(res.get("act_index", -1)))
	_apply_matrix_summary(refresh_pacing)
## Updates a single Act accordion header label with the exact filled beat count.
func _update_act_header_count(act_idx: int) -> void:
	if act_idx < 0:
		return
	var hdr_var: Variant = _act_headers.get(act_idx)
	if is_instance_valid(hdr_var) and hdr_var is Button:
		var act_filled: int = BeatMatrixOpsCls.count_filled_in_act(_get_active_matrix(), act_idx)
		var is_collapsed: bool = bool(_collapsed_acts.get(act_idx, false))
		(hdr_var as Button).text = BeatSlotDialogCls.format_act_header_text(
			act_idx, act_filled, is_collapsed
		)


## Returns a valid Stage 1 fallback control when Beat Bank becomes empty after removal.
func _get_bank_fallback_focus() -> Control:
	if FocusLifecycleCls.is_focusable(_roll_bank_btn):
		return _roll_bank_btn
	if FocusLifecycleCls.is_focusable(_custom_card_btn):
		return _custom_card_btn
	return FocusLifecycleCls.find_first_focusable(_stage1_pane)
## Rebuilds draggable [BeatBankCard] items in the right-hand Beat Bank.
func _rebuild_bank_ui() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_bank_list)
	BeatSlotDialogCls.build_bank_cards(
		_bank_list, _get_active_bank(), BeatBankCardCls, self, _bank_cards_by_uid
	)
	FocusLifecycleCls.restore_list_focus(_bank_list, focus_state, _get_bank_fallback_focus())
	_sync_bank_empty_drop_zone()

## Shows BankEmptyDropZone when the active Beat Bank is empty and refreshes its prompt/style.
func _sync_bank_empty_drop_zone() -> void:
	if _bank_empty_drop_zone == null:
		return
	_bank_empty_drop_zone.visible = _get_active_bank().is_empty()
	_refresh_bank_empty_drop_zone_state()

## Updates BankEmptyDropZone highlight style and prompt text for keyboard pickup/focus state.
func _refresh_bank_empty_drop_zone_state() -> void:
	if _bank_empty_drop_zone == null or _bank_empty_drop_label == null:
		return
	var can_drop: bool = _can_drop_on_bank(Vector2.ZERO, BeatMatrixCellCls.get_kb_drag_payload())
	var focused: bool = _bank_empty_drop_zone.has_focus()
	_bank_empty_drop_label.text = (
		Loc.t("bank_empty_drop_active") if can_drop else Loc.t("bank_empty_drop_idle")
	)
	var text_col: Color = (
		ThemeBuilder.TEXT_PRIMARY if (can_drop or focused) else ThemeBuilder.TEXT_MUTED
	)
	_bank_empty_drop_label.add_theme_color_override(&"font_color", text_col)
	var bg_col: Color = (
		BeatMatrixCellCls.DROP_BG_COLOR if can_drop
		else (ThemeBuilder.BG_ELEVATED if focused else ThemeBuilder.BG_BASE)
	)
	var border_col: Color = (
		ThemeBuilder.FOCUS_RING if focused
		else (BeatMatrixCellCls.DROP_BORDER_COLOR if can_drop else ThemeBuilder.BORDER)
	)
	var box: StyleBoxFlat = ThemeBuilder.make_flat_box(bg_col, border_col, 4, 10, 8)
	var border_w: int = 2 if (can_drop or focused) else 1
	box.border_width_left = border_w
	box.border_width_top = border_w
	box.border_width_right = border_w
	box.border_width_bottom = border_w
	_bank_empty_drop_zone.add_theme_stylebox_override(&"panel", box)

## Handles keyboard drops (M / Enter / Space) and Escape cancel on BankEmptyDropZone.
func _on_bank_empty_drop_zone_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if key_ev.keycode == KEY_ESCAPE and BeatMatrixCellCls.has_kb_drag_payload():
		BeatMatrixCellCls.clear_kb_drag_payload()
		_bank_empty_drop_zone.accept_event()
		return
	if key_ev.keycode in [KEY_M, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		var payload: Dictionary = BeatMatrixCellCls.get_kb_drag_payload().duplicate(true)
		if _can_drop_on_bank(Vector2.ZERO, payload):
			var had_focus: bool = _bank_empty_drop_zone.has_focus()
			BeatMatrixCellCls.clear_kb_drag_payload()
			_drop_on_bank(Vector2.ZERO, payload)
			if had_focus and _bank_list.get_child_count() > 0:
				var first_card: Node = _bank_list.get_child(0)
				if first_card is Control and (first_card as Control).is_visible_in_tree():
					(first_card as Control).grab_focus()
			_bank_empty_drop_zone.accept_event()

func _get_backtracking_checkbox_id(cb: CheckBox) -> String:
	if cb.has_meta(BeatSlotDialogCls.BACKTRACKING_ID_META):
		var meta_id: String = str(cb.get_meta(BeatSlotDialogCls.BACKTRACKING_ID_META)).strip_edges()
		if not meta_id.is_empty():
			return meta_id
	return DataStore.normalize_backtracking_mod(cb.text)
func _get_checked_backtracking_mod_ids() -> Array[String]:
	var ids: Array[String] = []
	for cb: CheckBox in _backtracking_checks:
		if cb.button_pressed:
			var mod_id: String = _get_backtracking_checkbox_id(cb)
			if not mod_id.is_empty() and not ids.has(mod_id):
				ids.append(mod_id)
	return ids
func _apply_backtracking_selection_to_checks(saved_ids: Array[String]) -> void:
	for cb: CheckBox in _backtracking_checks:
		cb.button_pressed = saved_ids.has(_get_backtracking_checkbox_id(cb))
func _collect_persisted_backtracking_mods(ch: Dictionary) -> Array[String]:
	var existing: Array[String] = DataStore.normalize_backtracking_mods(
		ch.get("backtracking_mods")
	)
	if not _backtracking_panel.visible:
		return existing
	var persisted: Array[String] = _get_checked_backtracking_mod_ids()
	var known_ids: Array[String] = DataStore.get_backtracking_option_ids()
	for item: String in existing:
		if not known_ids.has(item) and not persisted.has(item):
			persisted.append(item)
	return persisted
func _get_selected_backtracking_mods() -> Array[String]:
	if not _backtracking_panel.visible:
		return []
	return DataStore.resolve_backtracking_mods(
		_get_checked_backtracking_mod_ids(), DataStore.language
	)
## Resolves `Random` macro/subtype selections and assembles Stage 3 prompt with full Bible.
func _assemble_and_fill_prompt(resolve_random_ui: bool) -> void:
	_sync_text_fields_to_project()
	var res: Dictionary = BeatSlotDialogCls.resolve_and_assemble_prompt(
		_framework_option, _subtype_option, _get_active_matrix(), _collect_merged_lore_dict(),
		_get_selected_backtracking_mods(), RANDOM_FRAMEWORK_IDS, resolve_random_ui,
		_get_selected_craft_lens_id(), _rich_examples_check.button_pressed
	)
	_prompt_edit.text = str(res.get("prompt", ""))
	_get_active_chapter()["prompt_text"] = _prompt_edit.text
	var arg: String = str(res.get("summary", ""))
	_status_label.text = _fmt_loc("status_prompt_assembled", arg, "Prompt assembled (%s)." % arg)

## Persists full V2 `_project`, auto-creating a draft project on first edit if none is active.
func _save_active_project(create_if_none: bool, history_label: String = "") -> void:
	_sync_text_fields_to_project()
	var pid: String = DataStore.active_project_id
	if pid.is_empty():
		if not create_if_none and history_label.strip_edges().is_empty():
			return
		var title: String = _session_name_edit.text.strip_edges()
		if title.is_empty() or title == "Untitled Project":
			title = "%s %s" % [Loc.t("draft_project_prefix"), Time.get_date_string_from_system()]
		var mat: Dictionary = _get_active_matrix()
		var created: Dictionary = DataStore.create_project(
			title, int(mat.get("act_count", 3)), int(mat.get("cols_per_act", 3)),
			int(mat.get("rows", 4)), _story_mission_edit.text.strip_edges(),
			str(_get_active_chapter().get("title", "Chapter 1"))
		)
		if created.is_empty():
			return
		pid = str(created.get("id", ""))
		_project["id"] = pid
		_project["title"] = title
		_session_name_edit.text = title
		var tp: Dictionary = _ensure_dict(
			_ensure_dict(_project, "script", ProjectSchemaCls.make_default_script(title)),
			"title_page", {}
		)
		if str(tp.get("title", "")).strip_edges() in ["", "Untitled Project"]:
			tp["title"] = title
		_suppress_self_project_open = true
		DataStore.set_active_project(pid)
		_suppress_self_project_open = false
	var saved_path: String = DataStore.save_project(pid, _project, history_label, "beat_studio")
	if not saved_path.is_empty():
		_status_label.text = _fmt_loc("status_saved_project", pid, "Saved project: %s" % pid)
	_update_history_buttons()

## Updates Undo/Redo buttons and refreshes legacy saved sessions dropdown.
func _update_history_buttons() -> void:
	_undo_btn.disabled = not DataStore.history.can_undo()
	_redo_btn.disabled = not DataStore.history.can_redo()
## Refreshes legacy saved sessions dropdown from [DataStore].
func _refresh_session_dropdown() -> void:
	BeatCardColorsCls.refresh_session_dropdown(_load_session_option, _load_session_btn)

## Rolls or generates cards into the active chapter's Beat Bank based on deck source.
func _append_rolled_to_bank(count: int, clear_unlocked: bool) -> void:
	var deck_src: String = BeatDeckControllerCls.normalize_deck_source(
		_get_active_matrix().get("deck_source", "kgb")
	)
	var next_bank: Array = BeatCardColorsCls.keep_bank_cards(_get_active_bank(), clear_unlocked)
	var full_deck: bool = (
		clear_unlocked and BeatDeckControllerCls.is_structured_framework_deck(deck_src)
	)
	var cards: Array[Dictionary] = BeatDeckControllerCls.generate_bank_cards(
		deck_src, count, _merge_spin.value, _next_bank_uid,
		full_deck, next_bank.size(), DataStore.language
	)
	for card_d: Dictionary in cards:
		next_bank.append(card_d)
	_get_active_chapter()["beat_bank"] = next_bank
	if clear_unlocked:
		ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
		if ProjectSchemaCls.prune_orphaned_beat_links(_project) > 0:
			_rebuild_matrix_ui()
	_rebuild_bank_ui()
	_save_active_project(false, "Roll beats" if clear_unlocked else "Add bank beats")
## Handles deck source switching (`kgb`, `custom`, `campbell`, `propp`) and 70-scene preset.
func _on_deck_source_selected(index: int) -> void:
	if index < 0:
		return
	var mat: Dictionary = _get_active_matrix()
	var next_src: String = BeatDeckControllerCls.normalize_deck_source(
		_deck_option.get_item_metadata(index)
	)
	if BeatDeckControllerCls.normalize_deck_source(mat.get("deck_source", "kgb")) == next_src:
		return
	mat["deck_source"] = next_src
	if next_src == "custom" and int(mat.get("target_scene_count", 0)) <= 0:
		var res: Dictionary = BeatDeckControllerCls.apply_scene_target_preset(
			mat, BeatDeckControllerCls.CUSTOM_DEFAULT_SCENES
		)
		_rebuild_matrix_ui()
		var tmpl: String = Loc.t("status_deck_preset_fmt")
		_status_label.text = tmpl % [int(res.get("target", 70)), int(res.get("preserved_filled", 0))]
	else:
		BeatDeckControllerCls.sync_controls(
			_deck_option, _scene_target_spin, _scene_count_badge,
			_deck_hint_label, _roll_bank_btn, mat
		)
	_save_active_project(false, "Switch deck %s" % next_src)
## Redistributes matrix slots evenly for the user-chosen target scene count without wiping beats.
func _on_scene_target_changed(val: float) -> void:
	var mat: Dictionary = _get_active_matrix()
	var res: Dictionary = BeatDeckControllerCls.apply_scene_target_preset(mat, int(val))
	_rebuild_matrix_ui()
	var tmpl: String = Loc.t("status_deck_preset_fmt")
	_status_label.text = tmpl % [int(res.get("target", 0)), int(res.get("preserved_filled", 0))]
	_save_active_project(false, "Set scene target %d" % int(res.get("target", 0)))
## Appends a pure custom index card (zero forced KGB beat IDs) into the active Beat Bank.
func _on_custom_card_created(title: String, synopsis: String, color_tag: String) -> void:
	var card_data: Dictionary = BeatDeckControllerCls.create_custom_card(
		_next_bank_uid(), title, synopsis, color_tag
	)
	_get_active_bank().append(card_data)
	BeatSlotDialogCls.append_bank_card(
		_bank_list, _bank_cards_by_uid, card_data, BeatBankCardCls, self
	)
	_sync_bank_empty_drop_zone()
	_status_label.text = Loc.t("status_custom_card_added")
	_save_active_project(false, "Add custom index card")
## Opens the add or rename chapter modal dialog.
func _open_chapter_dialog(mode: String) -> void:
	_chapter_dialog_mode = mode
	if mode == "add":
		var ch_var: Variant = _project.get("chapters")
		var count: int = 1
		if ch_var is Array:
			var ch_arr: Array = ch_var
			count = ch_arr.size()
		_chapter_name_dialog.title = Loc.t("new_chapter_title")
		_chapter_name_edit.text = Loc.t("chapter_num_fmt") % (count + 1)
	else:
		_chapter_name_dialog.title = Loc.t("rename_chapter_title")
		_chapter_name_edit.text = str(_get_active_chapter().get("title", ""))
	FocusLifecycleCls.open_modal(_chapter_name_dialog, _chapter_name_edit, _chapter_option)
	_chapter_name_edit.select_all.call_deferred()

## Commits adding or renaming a chapter inside `_project`.
func _on_chapter_name_confirmed() -> void:
	var clean: String = _chapter_name_edit.text.strip_edges()
	if clean.is_empty():
		return
	if _chapter_dialog_mode == "add":
		Events.flush_pending_edits_requested.emit()
		if not DataStore.active_project_id.is_empty():
			var latest: Dictionary = DataStore.load_project(DataStore.active_project_id)
			if not latest.is_empty():
				_project = latest
		_clear_selection()
		var new_id: String = BeatSlotDialogCls.add_chapter_to_project(
			_project, clean, _get_active_matrix()
		)
		_refresh_chapter_bar()
		_load_active_chapter_into_ui()
		_save_active_project(false, "Add chapter %s" % clean)
		if not DataStore.active_project_id.is_empty():
			Events.active_chapter_changed.emit(DataStore.active_project_id, new_id)
	elif _chapter_dialog_mode == "rename":
		_get_active_chapter()["title"] = clean
		_refresh_chapter_bar()
		_save_active_project(false, "Rename chapter %s" % clean)

## Handles chapter switching, reordering, deleting, and explicit project saving.
func _on_chapter_selected(index: int) -> void:
	if _suppress_chapter_sel or index < 0:
		return
	var ch_id: String = str(_chapter_option.get_item_metadata(index))
	if ch_id.is_empty() or ch_id == str(_project.get("active_chapter_id", "")):
		return
	_sync_text_fields_to_project()
	_clear_selection()
	if not DataStore.active_project_id.is_empty():
		DataStore.set_active_chapter(DataStore.active_project_id, ch_id, "beat_studio")
		return
	_project["active_chapter_id"] = ch_id
	_refresh_chapter_bar()
	_load_active_chapter_into_ui()
## Moves the active chapter up (`-1`) or down (`+1`) in `_project["chapters"]`.
func _on_move_chapter(delta: int) -> void:
	if BeatSlotDialogCls.move_chapter_in_project(_project, delta):
		_refresh_chapter_bar()
		ChapterContinuityUICls.refresh_from_project(
			_continuity_ui, _project, _get_active_chapter(), DataStore.language
		)
		_rebuild_matrix_ui()
		_save_active_project(false, "Reorder chapters")
## Deletes active chapter immediately if empty, or asks confirmation if it has beats.
func _on_delete_chapter_pressed() -> void:
	var ch_var: Variant = _project.get("chapters")
	if not (ch_var is Array) or (ch_var as Array).size() <= 1:
		return
	if ScreenplayModelCls.get_sorted_filled_coords(_get_active_chapter()).is_empty():
		_on_delete_chapter_confirmed()
	else:
		FocusLifecycleCls.open_modal(
			_delete_chapter_dialog, _delete_chapter_dialog.get_ok_button(), _chapter_option
		)

## Removes the active chapter and switches cleanly to a neighbor chapter.
func _on_delete_chapter_confirmed() -> void:
	Events.flush_pending_edits_requested.emit()
	if not DataStore.active_project_id.is_empty():
		var latest: Dictionary = DataStore.load_project(DataStore.active_project_id)
		if not latest.is_empty():
			_project = latest
	var res: Dictionary = BeatSlotDialogCls.delete_active_chapter(_project)
	if not bool(res.get("ok", false)):
		return
	_clear_selection()
	_refresh_chapter_bar()
	_load_active_chapter_into_ui()
	_save_active_project(false, "Delete chapter %s" % str(res.get("deleted_title", "Chapter")))
	if not DataStore.active_project_id.is_empty():
		Events.active_chapter_changed.emit(
			DataStore.active_project_id, str(res.get("next_id", "ch_1"))
		)
## Saves active project explicitly (creating one if none is active).
func _on_save_project_pressed() -> void:
	_save_active_project(true, "Save project")
	var btn_node: Node = get_node(NodePath("%SaveProjectBtn"))
	if btn_node is Button:
		UIFeedbackCls.flash_saved_button(btn_node, self, "save_project_btn")

## Guards matrix shrinking when filled beats fall out of bounds; otherwise resizes directly.
func _on_matrix_dims_changed(_val: float) -> void:
	if _suppress_matrix_spin:
		return
	var mat: Dictionary = _get_active_matrix()
	var a: int = clampi(int(_acts_spin.value), 1, 5)
	var c: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var overflow: Array[String] = BeatMatrixOpsCls.find_out_of_bounds_filled_coords(mat, a, c)
	if not overflow.is_empty():
		_pending_shrink_acts = a
		_suppress_matrix_spin = true
		_acts_spin.value = float(clampi(int(mat.get("act_count", 3)), 1, 5))
		_suppress_matrix_spin = false
		_shrink_guard_dialog.title = Loc.t("shrink_guard_title")
		_shrink_guard_dialog.dialog_text = _fmt_loc(
			"shrink_guard_msg_fmt", overflow.size(),
			"%d filled beat(s) would fall outside the new grid bounds." % overflow.size()
		)
		_shrink_guard_dialog.ok_button_text = Loc.t("shrink_guard_confirm_btn")
		_shrink_guard_dialog.cancel_button_text = Loc.t("cancel_btn")
		_shrink_guard_dialog.popup_centered()
		return
	mat["act_count"] = a
	BeatMatrixOpsCls.ensure_act_slot_counts(mat)
	_rebuild_matrix_ui()
	_save_active_project(false, "Resize table %dx%d" % [a, c])

## Moves overflow beats to Beat Bank and commits the confirmed grid shrink.
func _on_shrink_guard_confirmed() -> void:
	var mat: Dictionary = _get_active_matrix()
	var c: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var moved: int = BeatMatrixOpsCls.shrink_matrix_moving_overflow(
		mat, _get_active_bank(), _pending_shrink_acts, c, _next_bank_uid
	)
	_suppress_matrix_spin = true
	_acts_spin.value = float(_pending_shrink_acts)
	_suppress_matrix_spin = false
	_clear_selection()
	_rebuild_matrix_ui()
	_rebuild_bank_ui()
	_save_active_project(
		false, "Resize table %dx%d (banked %d)" % [_pending_shrink_acts, c, moved]
	)

## Clears all non-locked cells from the active chapter's Stage 1 matrix or Beat Bank.
func _on_clear_matrix_pressed() -> void:
	_get_active_matrix()["cells"] = BeatCardColorsCls.keep_locked_cells(_get_active_cells())
	ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
	ProjectSchemaCls.prune_orphaned_beat_links(_project)
	_clear_selection()
	_rebuild_matrix_ui()
	_save_active_project(false, "Clear table")
func _on_clear_bank_pressed() -> void:
	_get_active_chapter()["beat_bank"] = BeatMatrixOpsCls.filter_locked_bank(_get_active_bank())
	ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
	if ProjectSchemaCls.prune_orphaned_beat_links(_project) > 0:
		_rebuild_matrix_ui()
	_rebuild_bank_ui()
	_save_active_project(false, "Clear bank")

## Opens a cell dialog, saves cell metadata, or clears a cell.
func _on_cell_edit_requested(coord_key: String) -> void:
	var c_var: Variant = _get_active_cells().get(coord_key)
	var cell: Dictionary = c_var if c_var is Dictionary else {}
	var ch: Dictionary = _get_active_chapter()
	var seq: String = str(cell.get("seq_code", "")).strip_edges()
	if seq.is_empty():
		seq = ScreenplayModelCls.allocate_seq_code_for_coord(ch, coord_key, _project)
	_slot_dialog.call(
		&"open_for_cell", coord_key, cell, seq, EntityRegistryCls.get_entities(_project),
		ch, _project
	)
func _on_slot_dialog_saved(coord_key: String, cell_data: Dictionary) -> void:
	var cells: Dictionary = _get_active_cells()
	var ch: Dictionary = _get_active_chapter()
	var label: String = "Delete beat %s" % _fmt_coord(coord_key)
	var rebuild_matrix: bool = false
	if not BeatMatrixCellCls.is_cell_filled_dict(cell_data):
		cells.erase(coord_key)
		ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
		rebuild_matrix = ProjectSchemaCls.prune_orphaned_beat_links(_project) > 0
	else:
		var vres: Dictionary = ScreenplayModelCls.validate_seq_code(
			str(cell_data.get("seq_code", "")), ch, coord_key
		)
		if not bool(vres.get("valid", false)):
			_status_label.text = Loc.t(str(vres.get("error_key", "seq_err_format")))
			return
		var seq: String = str(vres.get("normalized", ""))
		cell_data["seq_code"] = seq
		if str(cell_data.get("beat_uid", "")).strip_edges().is_empty():
			cell_data["beat_uid"] = ProjectSchemaCls.next_beat_uid(_project)
		var prev_cell_var: Variant = cells.get(coord_key)
		if prev_cell_var is Dictionary and not cell_data.has("framework_meta"):
			var prev_fm: Variant = (prev_cell_var as Dictionary).get("framework_meta")
			if prev_fm is Dictionary and not (prev_fm as Dictionary).is_empty():
				cell_data["framework_meta"] = (prev_fm as Dictionary).duplicate(true)
		cells[coord_key] = cell_data
		label = "Edit beat SEQ. %s" % seq
	if rebuild_matrix:
		_rebuild_matrix_ui()
	else:
		_refresh_matrix_cell(coord_key)
	_save_active_project(false, label)
	if ScreenplayModelCls.detect_seq_drift(ch):
		_status_label.text = Loc.t("seq_drift_notice")
func _on_cell_inline_edited(coord_key: String, new_title: String, new_synopsis: String) -> void:
	var cells: Dictionary = _get_active_cells()
	var c_var: Variant = cells.get(coord_key)
	if not (c_var is Dictionary):
		return
	var cell: Dictionary = c_var
	cell["custom_title"] = new_title
	cell["synopsis"] = new_synopsis
	cell["is_custom"] = not new_title.is_empty()
	if not BeatMatrixCellCls.is_cell_filled_dict(cell):
		cells.erase(coord_key)
		ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
		ProjectSchemaCls.prune_orphaned_beat_links(_project)
	_prune_hidden_selection()
	_rebuild_matrix_ui()
	_save_active_project(false, "Edit beat %s" % _fmt_coord(coord_key))
func _on_cell_color_tag_changed(coord_key: String, color_tag: String) -> void:
	var c_var: Variant = _get_active_cells().get(coord_key)
	if not (c_var is Dictionary):
		return
	var cell: Dictionary = c_var
	var clean: String = BeatCardColorsCls.normalize_tag(color_tag)
	if str(cell.get("color_tag", "")) == clean:
		return
	cell["color_tag"] = clean
	_prune_hidden_selection()
	_rebuild_matrix_ui()
	_save_active_project(false, "Tag beat color %s" % _fmt_coord(coord_key))
func _on_cell_clear_requested(coord_key: String) -> void:
	_get_active_cells().erase(coord_key)
	ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
	if ProjectSchemaCls.prune_orphaned_beat_links(_project) > 0:
		_rebuild_matrix_ui()
	else:
		_refresh_matrix_cell(coord_key)
	_save_active_project(false, "Delete beat %s" % _fmt_coord(coord_key))
func _on_cell_lock_toggled(coord_key: String, locked: bool) -> void:
	var c_var: Variant = _get_active_cells().get(coord_key)
	if c_var is Dictionary:
		(c_var as Dictionary)["locked"] = locked
		_rebuild_matrix_ui()
		_save_active_project(false, "%s %s" % ["Lock" if locked else "Unlock", _fmt_coord(coord_key)])
## Places a dragged Beat Bank card onto `target_coord`, returning any displaced cell to the Bank.
func _on_bank_card_dropped_on_cell(uid: String, target_coord: String) -> void:
	var card_idx: int = _find_bank_index(uid)
	if card_idx < 0:
		return
	var bank: Array = _get_active_bank()
	var displaced_uid: String = _next_bank_uid()
	var ok: bool = BeatSlotDialogCls.place_bank_card_on_cell(
		_project, _get_active_chapter(), _get_active_cells(),
		bank, card_idx, target_coord, displaced_uid
	)
	if ok:
		_refresh_matrix_cell(target_coord)
		if not BeatSlotDialogCls.update_bank_after_drop(
			_bank_list, _bank_cards_by_uid, bank, card_idx, uid, displaced_uid,
			_get_bank_fallback_focus()
		):
			_rebuild_bank_ui()
		else:
			_sync_bank_empty_drop_zone()
		_save_active_project(false, "Place beat %s" % _fmt_coord(target_coord))

## Moves or swaps two cells inside the active matrix, preserving `beat_uid` and reconciling SEQ.
func _on_cell_moved_or_swapped(from_coord: String, to_coord: String) -> void:
	if BeatSlotDialogCls.swap_or_move_cells(
		_get_active_cells(), from_coord, to_coord, _get_active_chapter()
	):
		_rebuild_matrix_ui()
		_save_active_project(
			false, "Move beat %s -> %s" % [_fmt_coord(from_coord), _fmt_coord(to_coord)]
		)
## Returns a copy of the active multi-selected cell coordinate list scoped to visible cards.
func _get_selected_coords() -> Array[String]:
	return BeatMatrixOpsCls.prune_hidden_coords(
		_get_active_cells(), _selected_coords, _search_query, _color_filter
	)
func _prune_hidden_selection() -> void:
	var cells: Dictionary = _get_active_cells()
	var pruned: Array[String] = BeatMatrixOpsCls.prune_hidden_coords(
		cells, _selected_coords, _search_query, _color_filter
	)
	_apply_selection_change(pruned)
	if (
		not _selection_anchor.is_empty()
		and not BeatMatrixOpsCls.is_coord_visible(
			cells, _selection_anchor, _search_query, _color_filter
		)
	):
		_selection_anchor = ""
func _on_cell_clicked(coord: String, shift_held: bool, ctrl_held: bool) -> void:
	var cells: Dictionary = _get_active_cells()
	var next_coords: Array[String] = _get_selected_coords()
	if shift_held:
		if (
			_selection_anchor.is_empty()
			or not BeatMatrixOpsCls.is_coord_visible(
				cells, _selection_anchor, _search_query, _color_filter
			)
		):
			_selection_anchor = coord
			next_coords = [coord]
		else:
			next_coords = BeatMatrixOpsCls.get_range_coords(
				_get_active_matrix(), _selection_anchor, coord, _search_query, _color_filter
			)
	elif ctrl_held:
		if _selected_coord_set.has(coord):
			next_coords.erase(coord)
		else:
			next_coords.append(coord)
		_selection_anchor = coord
	_apply_selection_change(
		BeatMatrixOpsCls.prune_hidden_coords(cells, next_coords, _search_query, _color_filter)
	)
	_update_bulk_buttons()
func _apply_selection_change(next_coords: Array[String]) -> void:
	_selected_coord_set = BeatMatrixOpsCls.apply_selection_diff(
		_cells_by_coord, _selected_coord_set, next_coords
	)
	_selected_coords = next_coords
func _on_delete_slot_requested(coord: String) -> void:
	var mat: Dictionary = _get_active_matrix()
	if BeatMatrixOpsCls.delete_empty_slot(mat, coord):
		BeatDeckControllerCls.adjust_target_on_slot_delta(mat, -1)
		_selected_coords.erase(coord)
		_selected_coord_set.erase(coord)
		_rebuild_matrix_ui()
		_save_active_project(false, "Delete empty slot %s" % _fmt_coord(coord))
## Appends one empty slot to the specified Act column and expands it if collapsed.
func _on_add_beat_slot_requested(act_idx: int) -> void:
	var mat: Dictionary = _get_active_matrix()
	var new_coord: String = BeatMatrixOpsCls.add_slot_to_act(mat, act_idx)
	if not new_coord.is_empty():
		_collapsed_acts.erase(act_idx)
		BeatDeckControllerCls.adjust_target_on_slot_delta(mat, 1)
		_rebuild_matrix_ui(new_coord)
		_save_active_project(false, "Add beat slot A%d" % (act_idx + 1))

## Returns the first empty slot coordinate in `act_idx`, or `""` when all slots are filled.
func _find_first_empty_slot_in_act(mat: Dictionary, act_idx: int) -> String:
	var counts: Array[int] = BeatMatrixOpsCls.ensure_act_slot_counts(mat)
	if act_idx < 0 or act_idx >= counts.size():
		return ""
	var cols: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var cells: Dictionary = _get_active_cells()
	for slot_idx: int in range(counts[act_idx]):
		var coord: String = BeatMatrixOpsCls.slot_index_to_coord(act_idx, slot_idx, cols)
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary) or not ScreenplayModelCls.is_cell_filled(c_var):
			return coord
	return ""

## Validates drag payloads dropped onto an Act accordion header (expanded or collapsed).
func _can_drop_on_act_header(_at_pos: Vector2, data: Variant, act_idx: int) -> bool:
	var mat: Dictionary = _get_active_matrix()
	var act_count: int = clampi(int(mat.get("act_count", 3)), 1, 5)
	if not (data is Dictionary) or act_idx < 0 or act_idx >= act_count:
		return false
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	if dtype == BeatMatrixCellCls.DRAG_TYPE_BANK:
		return not str(d.get("uid", "")).is_empty()
	if dtype == BeatMatrixCellCls.DRAG_TYPE_CELL:
		var from_coord: String = str(d.get("from_coord", ""))
		var target: String = _find_first_empty_slot_in_act(mat, act_idx)
		return not from_coord.is_empty() and from_coord != target
	if dtype == BeatMatrixCellCls.DRAG_TYPE_MULTI:
		var coords_var: Variant = d.get("from_coords")
		return coords_var is Array and not (coords_var as Array).is_empty()
	return false

## Expands `act_idx` and routes a bank card, cell, or multi-cell drop into its first empty slot.
func _drop_on_act_header(_at_pos: Vector2, data: Variant, act_idx: int) -> void:
	if not _can_drop_on_act_header(_at_pos, data, act_idx):
		return
	var d: Dictionary = data
	var dtype: String = str(d.get("type", ""))
	var mat: Dictionary = _get_active_matrix()
	var uid: String = str(d.get("uid", ""))
	var from_coord: String = str(d.get("from_coord", ""))
	var from_coords: Array[String] = []
	if dtype == BeatMatrixCellCls.DRAG_TYPE_BANK and _find_bank_index(uid) < 0:
		return
	if dtype == BeatMatrixCellCls.DRAG_TYPE_CELL and not _get_active_cells().has(from_coord):
		return
	if dtype == BeatMatrixCellCls.DRAG_TYPE_MULTI:
		for item_v: Variant in d.get("from_coords", []) as Array:
			var s: String = str(item_v).strip_edges()
			if not s.is_empty():
				from_coords.append(s)
		if from_coords.is_empty():
			return
	var target_coord: String = _find_first_empty_slot_in_act(mat, act_idx)
	var appended_slot: bool = false
	if target_coord.is_empty():
		target_coord = BeatMatrixOpsCls.add_slot_to_act(mat, act_idx)
		if target_coord.is_empty():
			return
		BeatDeckControllerCls.adjust_target_on_slot_delta(mat, 1)
		appended_slot = true
	var was_collapsed: bool = bool(_collapsed_acts.get(act_idx, false))
	_collapsed_acts.erase(act_idx)
	if dtype == BeatMatrixCellCls.DRAG_TYPE_BANK:
		_on_bank_card_dropped_on_cell(uid, target_coord)
		if was_collapsed and not appended_slot:
			_rebuild_matrix_ui(target_coord)
	elif dtype == BeatMatrixCellCls.DRAG_TYPE_CELL:
		if from_coord != target_coord:
			_on_cell_moved_or_swapped(from_coord, target_coord)
	elif dtype == BeatMatrixCellCls.DRAG_TYPE_MULTI:
		_on_multi_cells_dropped(from_coords, target_coord)
## Insert-moves multiple selected cells starting at `to_coord` without overwriting beats.
func _on_multi_cells_dropped(from_coords: Array[String], to_coord: String) -> void:
	var visible_coords: Array[String] = BeatMatrixOpsCls.prune_hidden_coords(
		_get_active_cells(), from_coords, _search_query, _color_filter
	)
	if visible_coords.is_empty():
		return
	if BeatMatrixOpsCls.move_selected_cells_insert(
		_get_active_matrix(), visible_coords, to_coord, _get_active_chapter()
	):
		_clear_selection()
		_rebuild_matrix_ui()
		_save_active_project(
			false, "Move %d beats -> %s" % [visible_coords.size(), _fmt_coord(to_coord)]
		)
## Clears active matrix multi-selection and anchor.
func _clear_selection() -> void:
	_selected_coords.clear()
	_selected_coord_set.clear()
	_selection_anchor = ""
	BeatMatrixCellCls.clear_kb_drag_payload()

## Drag-forwarding handlers returning single or multi-selected matrix cells to Beat Bank.
func _can_drop_on_bank(_at_pos: Vector2, data: Variant) -> bool:
	return not BeatCardColorsCls.extract_bank_drop_coords(data).is_empty()
func _drop_on_bank(_at_pos: Vector2, data: Variant) -> void:
	var coords: Array[String] = BeatCardColorsCls.extract_bank_drop_coords(data)
	if coords.size() == 1:
		_on_matrix_cell_returned_to_bank(coords[0])
	elif coords.size() > 1:
		_on_multi_cells_returned_to_bank(coords)
func _on_matrix_cell_returned_to_bank(from_coord: String) -> void:
	var single: Array[String] = [from_coord]
	var moved: int = BeatMatrixOpsCls.move_cells_to_bank(
		_get_active_matrix(), _get_active_bank(), single, _next_bank_uid
	)
	if moved > 0:
		_selected_coords.erase(from_coord)
		_selected_coord_set.erase(from_coord)
		_rebuild_matrix_ui()
		_rebuild_bank_ui()
		_save_active_project(false, "Move beat %s to bank" % _fmt_coord(from_coord))
func _on_multi_cells_returned_to_bank(from_coords: Array[String]) -> void:
	var visible_coords: Array[String] = BeatMatrixOpsCls.prune_hidden_coords(
		_get_active_cells(), from_coords, _search_query, _color_filter
	)
	if visible_coords.is_empty():
		return
	var moved: int = BeatMatrixOpsCls.move_cells_to_bank(
		_get_active_matrix(), _get_active_bank(), visible_coords, _next_bank_uid
	)
	if moved > 0:
		_clear_selection()
		_rebuild_matrix_ui()
		_rebuild_bank_ui()
		_save_active_project(false, "Move %d beats to bank" % moved)

## Handles Act header collapse instantly (0ms) without rebuilding matrix cells.
func _on_act_collapse_toggled(act_idx: int) -> void:
	var collapsed: bool = not bool(_collapsed_acts.get(act_idx, false))
	_collapsed_acts[act_idx] = collapsed
	var body_var: Variant = _act_bodies.get(act_idx)
	if is_instance_valid(body_var) and body_var is Control:
		(body_var as Control).visible = not collapsed
	var hdr_var: Variant = _act_headers.get(act_idx)
	if is_instance_valid(hdr_var) and hdr_var is Button:
		var hdr_btn: Button = hdr_var
		var rest: String = hdr_btn.text
		if rest.begins_with("▾") or rest.begins_with("▸"):
			rest = rest.substr(1).strip_edges()
		hdr_btn.text = "%s %s" % ["▸" if collapsed else "▾", rest]
func _on_matrix_search_changed(new_text: String) -> void:
	_search_query = new_text.strip_edges()
	_prune_hidden_selection()
	_rebuild_matrix_ui("", false)
func _on_color_filter_selected(index: int) -> void:
	_color_filter = "" if index < 0 else str(_color_filter_option.get_item_metadata(index))
	_prune_hidden_selection()
	_rebuild_matrix_ui("", false)
func _on_bulk_send_to_bank_pressed() -> void:
	var visible_sel: Array[String] = _get_selected_coords()
	if not visible_sel.is_empty():
		_on_multi_cells_returned_to_bank(visible_sel)
func _on_bulk_color_selected(id: int) -> void:
	var tag: String = BeatCardColorsCls.tag_from_popup_id(id)
	var visible_sel: Array[String] = _get_selected_coords()
	var changed: int = BeatCardColorsCls.apply_bulk_color_tag(
		_get_active_cells(), visible_sel, tag
	)
	if changed > 0:
		_prune_hidden_selection()
		_rebuild_matrix_ui()
		_save_active_project(false, "Tag %d beats color" % changed)
func _update_bulk_buttons() -> void:
	var cells: Dictionary = _get_active_cells()
	var visible_sel: Array[String] = _get_selected_coords()
	var has_sel: bool = BeatCardColorsCls.has_filled_selection(cells, visible_sel)
	_bulk_bank_btn.disabled = not has_sel
	_bulk_color_btn.disabled = not has_sel
	_selection_action_bar.visible = has_sel
	if has_sel:
		var sel_cnt: int = _count_filled_selection(cells, visible_sel)
		_selection_count_label.text = _fmt_loc(
			"selection_count_fmt", sel_cnt, "%d selected" % sel_cnt
		)
func _count_filled_selection(cells: Dictionary, coords: Array[String]) -> int:
	var seen: Dictionary = {}
	var count: int = 0
	for coord: String in coords:
		if seen.has(coord):
			continue
		seen[coord] = true
		var c_var: Variant = cells.get(coord)
		if c_var is Dictionary and BeatMatrixCellCls.is_cell_filled_dict(c_var as Dictionary):
			count += 1
	return count
func _on_bank_card_inline_edited(uid: String, new_title: String, new_synopsis: String) -> void:
	var idx: int = _find_bank_index(uid)
	if idx >= 0 and _get_active_bank()[idx] is Dictionary:
		var card_d: Dictionary = _get_active_bank()[idx]
		card_d["custom_title"] = new_title
		card_d["synopsis"] = new_synopsis
		_rebuild_bank_ui()
		_save_active_project(false, "Edit bank beat")

## Handles Beat Bank lock, remove, library inspect, Bible/mission/lore/macro edits.
func _on_bank_lock_toggled(uid: String, locked: bool) -> void:
	var idx: int = _find_bank_index(uid)
	if idx < 0:
		return
	var card_var: Variant = _get_active_bank()[idx]
	if card_var is Dictionary:
		(card_var as Dictionary)["locked"] = locked
		var w_var: Variant = _bank_cards_by_uid.get(uid)
		if is_instance_valid(w_var) and w_var is BeatBankCard:
			(w_var as BeatBankCard).set_locked(locked)
		else:
			_rebuild_bank_ui()
		_save_active_project(false, "Toggle bank lock")
func _on_bank_remove_requested(uid: String) -> void:
	var idx: int = _find_bank_index(uid)
	if idx >= 0:
		_get_active_bank().remove_at(idx)
		ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
		var pruned_links: int = ProjectSchemaCls.prune_orphaned_beat_links(_project)
		BeatSlotDialogCls.remove_bank_card(
			_bank_list, _bank_cards_by_uid, uid, _get_bank_fallback_focus()
		)
		_sync_bank_empty_drop_zone()
		if pruned_links > 0:
			_rebuild_matrix_ui()
		_save_active_project(false, "Remove bank beat")
func _on_inspect_beat_requested(beat_id: int) -> void:
	Events.open_beat_in_library.emit(beat_id)
## Emits [signal Events.open_beat_in_script] for the filled matrix cell at `coord_key`.
func _on_cell_script_requested(coord_key: String) -> void:
	var pid: String = str(_project.get("id", DataStore.active_project_id))
	if pid.is_empty():
		return
	var ch: Dictionary = _get_active_chapter()
	var ch_id: String = str(ch.get("id", ""))
	var cells: Dictionary = _get_active_cells()
	var cell_var: Variant = cells.get(coord_key)
	if not (cell_var is Dictionary):
		return
	var cell: Dictionary = cell_var
	if not BeatMatrixCellCls.is_cell_filled_dict(cell):
		return
	var beat_uid: String = str(cell.get("beat_uid", "")).strip_edges()
	Events.open_beat_in_script.emit(pid, ch_id, coord_key, beat_uid)
## Adapts minimum pane widths for compact side-by-side split view at 1200x740.
func set_split_mode(enabled: bool) -> void:
	if _matrix_pane != null:
		_matrix_pane.custom_minimum_size.x = 300.0 if enabled else _default_matrix_min_w
	if _bank_pane != null:
		_bank_pane.custom_minimum_size.x = 180.0 if enabled else _default_bank_min_w
	if _prompt_pane != null:
		_prompt_pane.custom_minimum_size.x = 220.0 if enabled else _default_prompt_min_w
	if _output_pane != null:
		_output_pane.custom_minimum_size.x = 220.0 if enabled else _default_output_min_w
## Switches to the target chapter/stage, highlights `coord_key`, and scrolls it into view.
func _on_focus_beat_in_studio(
	project_id: String,
	chapter_id: String,
	coord_key: String
) -> void:
	_flush_deferred_state()
	if not project_id.is_empty() and project_id != str(_project.get("id", "")):
		var proj: Dictionary = DataStore.load_project(project_id)
		if not proj.is_empty():
			_load_project_into_ui(proj)
	if not chapter_id.is_empty() and chapter_id != str(_project.get("active_chapter_id", "")):
		_clear_selection()
		_project["active_chapter_id"] = chapter_id
		_refresh_chapter_bar()
		_load_active_chapter_into_ui()
	if _active_stage != 0:
		_switch_stage(0, false)
	if coord_key.is_empty():
		return
	var needs_rebuild: bool = false
	var pos: Vector3i = ScreenplayModelCls.parse_coord(coord_key)
	if pos.x >= 0 and bool(_collapsed_acts.get(pos.x, false)):
		_on_act_collapse_toggled(pos.x)
	if not _search_query.is_empty() or not _color_filter.is_empty():
		var cell_v: Variant = _get_active_cells().get(coord_key)
		var cell_d: Dictionary = cell_v if cell_v is Dictionary else {}
		if not BeatCardColorsCls.cell_matches_filter(cell_d, _search_query, _color_filter):
			_search_query = ""
			_color_filter = ""
			_matrix_search_edit.text = ""
			_color_filter_option.select(0)
			needs_rebuild = true
	if needs_rebuild:
		_rebuild_matrix_ui()
	_selection_anchor = coord_key
	_apply_selection_change([coord_key])
	_update_bulk_buttons()
	_scroll_to_cell(coord_key)
	call_deferred(&"_scroll_to_cell", coord_key)
## Scrolls `_matrix_scroll` so the cell widget at `coord_key` is visible and focused.
func _scroll_to_cell(coord_key: String) -> void:
	if _matrix_scroll == null or coord_key.is_empty():
		return
	var cell_var: Variant = _cells_by_coord.get(coord_key)
	if is_instance_valid(cell_var) and cell_var is Control:
		var cell_ctrl: Control = cell_var
		if cell_ctrl.is_inside_tree():
			_matrix_scroll.ensure_control_visible(cell_ctrl)
			if cell_ctrl.is_visible_in_tree():
				cell_ctrl.grab_focus()
func _on_bible_field_committed(field_key: String, edit: TextEdit) -> void:
	var bible: Dictionary = _get_bible()
	if str(bible.get(field_key, "")) != edit.text:
		bible[field_key] = edit.text
		_save_active_project(false, "Edit Game Bible")
func _on_propp_archetype_committed(role_key: String) -> void:
	if ProppStudioHelperCls.commit_archetype_control(_get_bible(), _propp_ui, role_key):
		_save_active_project(false, "Edit Propp archetypes")
func _on_use_protagonist_for_hero() -> void:
	if ProppStudioHelperCls.default_empty_hero_to_protagonist(_get_bible()):
		ProppStudioHelperCls.apply_archetypes_to_ui(_propp_ui, _get_bible())
		_save_active_project(false, "Bind Hero to protagonist")
func _on_mission_committed() -> void:
	var ch: Dictionary = _get_active_chapter()
	if str(ch.get("mission", "")) != _story_mission_edit.text:
		ch["mission"] = _story_mission_edit.text
		_save_active_project(false, "Edit chapter mission")
func _on_continuity_recap_committed() -> void:
	if _owns_ai_stream:
		return
	if ChapterContinuityUICls.commit_recap_edit(_continuity_ui, _get_active_chapter()):
		_save_active_project(false, "Edit chapter continuity recap")
func _on_prompt_committed() -> void:
	var ch: Dictionary = _get_active_chapter()
	if (
		_prompt_edit != null
		and not ch.is_empty()
		and str(ch.get("prompt_text", "")) != _prompt_edit.text
	):
		ch["prompt_text"] = _prompt_edit.text
		_save_active_project(false, "Edit Stage 3 prompt")
func _on_summarize_recap_pressed() -> void:
	AIBackend.stop_generation()
	_sync_text_fields_to_project()
	var ch: Dictionary = _get_active_chapter()
	var seq_rows: Array[Dictionary] = BeatMatrixCellCls.collect_sequence(_get_active_matrix())
	if not ChapterContinuityCls.has_summarizable_content(ch, seq_rows):
		_status_label.text = Loc.t("status_recap_empty_source")
		return
	if DataStore.provider == "offline":
		var prompts: Dictionary = ChapterContinuityCls.build_chapter_recap_prompt(
			ch, _get_bible(), seq_rows, DataStore.language
		)
		var assembled: String = _format_prompt_pair(prompts)
		DisplayServer.clipboard_set(assembled)
		_status_label.text = _fmt_loc(
			"status_recap_prompt_copied_fmt",
			assembled.length(),
			"Copied chapter recap prompt (%d characters)." % assembled.length()
		)
		_open_settings_btn.visible = true
		return
	_recap_stream_chapter_id = str(ch.get("id", ""))
	_recap_stream_buf.clear()
	_clear_pending_ai_tokens()
	_status_label.text = Loc.t("streaming_lbl")
	AIBackend.summarize_chapter_recap(ch, _get_bible(), seq_rows, DataStore.language)
func _on_strict_lore_toggled(pressed: bool) -> void:
	var bible: Dictionary = _get_bible()
	if bool(bible.get("strict_user_lore", true)) != pressed:
		bible["strict_user_lore"] = pressed
		_save_active_project(false, "Toggle strict lore")
func _on_entities_changed(history_label: String, status_msg: String) -> void:
	EntityRegistryCls.sync_propp_archetype_labels(_project)
	ProppStudioHelperCls.apply_archetypes_to_ui(_propp_ui, _get_bible())
	_rebuild_matrix_ui()
	if not history_label.is_empty():
		_save_active_project(false, history_label)
	if not status_msg.is_empty():
		_status_label.text = status_msg
func _on_framework_selected(index: int) -> void:
	var fw_id: String = str(_framework_option.get_item_metadata(index))
	BeatSlotDialogCls.populate_subtypes_for_framework(_subtype_option, fw_id)
	var ch: Dictionary = _get_active_chapter()
	ch["framework_id"] = fw_id
	ch["subtype"] = ""
	ProppStudioHelperCls.refresh_formula_summary(_propp_ui, ch)
	_save_active_project(false, "Change macro framework")
func _on_subtype_selected(index: int) -> void:
	_get_active_chapter()["subtype"] = (
		"" if index < 0 else str(_subtype_option.get_item_metadata(index))
	)
	_save_active_project(false, "Change macro subtype")
func _on_craft_lens_selected(_index: int) -> void:
	_get_active_chapter()["craft_lens_id"] = _get_selected_craft_lens_id()
	_save_active_project(false, "Change craft lens")
func _on_rich_examples_toggled(pressed: bool) -> void:
	_get_active_chapter()["include_beat_examples"] = pressed
	_save_active_project(false, "Toggle rich beat examples")
func _get_selected_craft_lens_id() -> String:
	var idx: int = _craft_lens_option.selected
	return "none" if idx < 0 else str(_craft_lens_option.get_item_metadata(idx))

## Launches Stage 1 AI beat pitching via `AIBackend.pitch_beats` and streams into Stage 3.
func _on_pitch_beats_pressed() -> void:
	var seq: Array[Dictionary] = BeatMatrixCellCls.collect_sequence(_get_active_matrix())
	if seq.is_empty():
		_status_label.text = Loc.t("status_stage1_empty")
		return
	AIBackend.stop_generation()
	_commit_story_edit()
	_sync_text_fields_to_project()
	var ch: Dictionary = _get_active_chapter()
	var ctx_parts: Array[String] = []
	var ch_title: String = str(ch.get("title", "")).strip_edges()
	var mission: String = _story_mission_edit.text.strip_edges()
	var premise: String = str(_project.get("premise", "")).strip_edges()
	if not ch_title.is_empty():
		ctx_parts.append(ch_title)
	if not mission.is_empty():
		ctx_parts.append(mission)
	elif not premise.is_empty():
		ctx_parts.append(premise)
	var fw_id: String = str(ch.get("framework_id", "none"))
	var subtype: String = str(ch.get("subtype", ""))
	var ctx_str: String = " — ".join(ctx_parts)
	var bt_mods: Array[String] = _get_selected_backtracking_mods()
	var craft_lens: String = _get_selected_craft_lens_id()
	var rich_ex: bool = _rich_examples_check.button_pressed
	var lore_dict: Dictionary = _collect_merged_lore_dict()
	if DataStore.provider == "offline":
		var prompts: Dictionary = AIBackend.build_beat_pitch_prompt(
			seq, ctx_str, fw_id, subtype, bt_mods,
			DataStore.language, craft_lens, rich_ex, lore_dict
		)
		var assembled: String = _format_prompt_pair(prompts)
		DisplayServer.clipboard_set(assembled)
		_status_label.text = _fmt_loc(
			"status_pitch_prompt_copied_fmt",
			assembled.length(),
			"Copied beat pitch prompt (%d characters)." % assembled.length()
		)
		_open_settings_btn.visible = true
		return
	_switch_stage(2, false)
	_story_stream_snapshot = (
		str(ch.get("story_text", "")) if _showing_pitch_output else _story_output.text
	)
	_has_stream_snapshot = true
	_story_output.editable = false
	_set_story_output_text("")
	_diag_panel.clear_report()
	_status_label.text = Loc.t("streaming_lbl")
	AIBackend.pitch_beats(
		seq, ctx_str, fw_id, subtype, bt_mods,
		DataStore.language, craft_lens, rich_ex, lore_dict
	)

## Caches primary green StyleBox overrides from StartWritingBtn for offline prominence toggling.
func _cache_primary_btn_styles() -> void:
	_primary_btn_styles.clear()
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		if _start_writing_btn.has_theme_stylebox_override(style_name):
			_primary_btn_styles[style_name] = _start_writing_btn.get_theme_stylebox(style_name)


## Applies or clears primary green button styleboxes on `btn`.
func _apply_primary_btn_styles(btn: Button, primary: bool) -> void:
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		if primary and _primary_btn_styles.has(style_name):
			btn.add_theme_stylebox_override(style_name, _primary_btn_styles[style_name] as StyleBox)
		else:
			btn.remove_theme_stylebox_override(style_name)


## Formats a `{"system", "user"}` prompt dictionary with standard Stage 3 section headers.
static func _format_prompt_pair(prompts: Dictionary) -> String:
	return "=== SYSTEM ===\n%s\n\n=== USER ===\n%s" % [
		str(prompts.get("system", "")),
		str(prompts.get("user", ""))
	]


## Highlights Copy Prompt in Offline Mode and updates offline labels across Beat Studio stages.
func _sync_offline_stage3_ui() -> void:
	var is_offline: bool = (DataStore.provider == "offline")
	_apply_primary_btn_styles(_copy_prompt_btn, is_offline)
	_apply_primary_btn_styles(_start_writing_btn, not is_offline)
	_copy_prompt_btn.tooltip_text = Loc.t("copy_prompt_btn_tip")
	_start_writing_btn.tooltip_text = (
		Loc.t("start_writing_offline_tip") if is_offline else ""
	)
	_pitch_beats_btn.text = (
		Loc.t("stage1_pitch_beats_offline_btn") if is_offline else Loc.t("stage1_pitch_beats_btn")
	)
	_pitch_beats_btn.tooltip_text = (
		Loc.t("stage1_pitch_beats_offline_tip") if is_offline else ""
	)
	ChapterContinuityUICls.sync_offline_state(_continuity_ui, is_offline)
	if _diag_panel != null:
		_diag_panel.sync_offline_state(is_offline)


## Refreshes Stage 3 button prominence when the active AI provider changes.
func _on_provider_changed(_provider: String, _model: String) -> void:
	_sync_offline_stage3_ui()


## Rebuilds an empty Stage 3 prompt if needed and copies `PromptEdit.text` to the clipboard.
func _on_copy_prompt_pressed() -> void:
	if _prompt_edit.text.strip_edges().is_empty():
		_assemble_and_fill_prompt(false)
	var prompt_text: String = _prompt_edit.text
	if prompt_text.strip_edges().is_empty():
		_status_label.text = Loc.t("status_stage1_empty")
		return
	DisplayServer.clipboard_set(prompt_text)
	_status_label.text = _fmt_loc(
		"status_prompt_copied_fmt",
		prompt_text.length(),
		"Copied prompt (%d characters)." % prompt_text.length()
	)


## Streams AI generation, aborts, copies output, saves/loads sessions, and exports Markdown/GDD.
func _on_start_writing_pressed() -> void:
	if DataStore.provider == "offline":
		if _prompt_edit.text.strip_edges().is_empty():
			_assemble_and_fill_prompt(false)
		_status_label.text = Loc.t("status_offline_start_writing_hint")
		_open_settings_btn.visible = true
		return
	if BeatMatrixCellCls.collect_sequence(_get_active_matrix()).is_empty():
		_status_label.text = Loc.t("status_stage1_empty")
		return
	if _prompt_edit.text.strip_edges().is_empty():
		_assemble_and_fill_prompt(false)
	AIBackend.stop_generation()
	_commit_story_edit()
	var ch: Dictionary = _get_active_chapter()
	_story_stream_snapshot = (
		str(ch.get("story_text", "")) if _showing_pitch_output else _story_output.text
	)
	_showing_pitch_output = false
	_has_stream_snapshot = true
	_story_output.editable = false
	_set_story_output_text("")
	_diag_panel.clear_report()
	_status_label.text = Loc.t("streaming_lbl")
	AIBackend.generate_from_edited_prompt(_prompt_edit.text.strip_edges())

## Aborts active AI stream or copies Narrative Output text to clipboard.
func _on_stop_pressed() -> void:
	_reset_aborted_stream_state()
	AIBackend.stop_generation()
	_status_label.text = Loc.t("status_gen_stopped")
## Copies Narrative Output text to clipboard.
func _on_copy_pressed() -> void:
	if _story_text_buf.is_empty():
		return
	var full_story: String = _story_text_buf.to_text()
	DisplayServer.clipboard_set(full_story)
	_status_label.text = _fmt_loc(
		"status_copied_fmt", full_story.length(), "Copied %d characters." % full_story.length()
	)
## Saves current chapter snapshot to legacy `user://sessions/`.
func _on_save_session_pressed() -> void:
	var s_name: String = _session_name_edit.text.strip_edges()
	if s_name.is_empty():
		s_name = "studio_%d" % int(Time.get_unix_time_from_system())
		_session_name_edit.text = s_name
	var fw_idx: int = maxi(0, _framework_option.selected)
	var sub_idx: int = _subtype_option.selected
	var saved_path: String = DataStore.save_session(s_name, {
		"beat_count": int(_beat_count_spin.value), "merge_pct": _merge_spin.value,
		"framework_id": str(_framework_option.get_item_metadata(fw_idx)),
		"subtype": "" if sub_idx < 0 else str(_subtype_option.get_item_metadata(sub_idx)),
		"craft_lens_id": _get_selected_craft_lens_id(),
		"include_beat_examples": _rich_examples_check.button_pressed,
		"lore": _collect_merged_lore_dict(),
		"sequence": BeatMatrixCellCls.collect_sequence(_get_active_matrix()),
		"backtracking_mods": _collect_persisted_backtracking_mods(_get_active_chapter()),
		"prompt_text": _prompt_edit.text, "story_text": _story_text_buf.to_text()
	})
	if not saved_path.is_empty():
		_status_label.text = saved_path
		_refresh_session_dropdown()
## Loads selected legacy saved session, normalizes UIDs, prunes scripts, persists, and reloads.
func _on_load_session_pressed() -> void:
	if _load_session_option.disabled or _load_session_option.selected < 0:
		return
	var session_name: String = _load_session_option.get_item_text(_load_session_option.selected)
	var data: Dictionary = DataStore.load_session(session_name)
	if data.is_empty():
		return
	_flush_all_pending_edits()
	BeatSlotDialogCls.apply_legacy_session(
		data, _get_bible(), _get_active_chapter(), _get_active_matrix()
	)
	_project = ProjectSchemaCls.normalize_project(_project)
	ProjectSchemaCls.prune_orphaned_beat_scripts(_project)
	_clear_selection()
	_apply_bible_to_ui()
	_load_active_chapter_into_ui()
	_save_active_project(true, "Load session %s" % session_name.trim_suffix(".json"))
	var saved_pid: String = DataStore.active_project_id
	if not saved_pid.is_empty():
		var persisted: Dictionary = DataStore.load_project(saved_pid)
		if not persisted.is_empty():
			_load_project_into_ui(persisted)
## Exports active chapter beat sequence and treatment as Markdown.
func _on_export_md_pressed() -> void:
	var stem: String = _session_name_edit.text.strip_edges()
	if stem.is_empty():
		stem = "beat_studio_%d" % int(Time.get_unix_time_from_system())
	var md: String = BeatSlotDialogCls.build_chapter_md_export(
		stem, str(_get_active_chapter().get("title", "Chapter 1")),
		_get_active_matrix(), _story_text_buf.to_text()
	)
	var out_path: String = DataStore.export_markdown(stem, md)
	if not out_path.is_empty():
		_status_label.text = _fmt_loc(
			"status_exported_md", out_path, "Exported Markdown: %s" % out_path
		)
## Exports full V2 project as a structured One-Page GDD Markdown file.
func _on_export_one_page_gdd_pressed() -> void:
	_sync_text_fields_to_project()
	var title: String = str(_project.get("title", "")).strip_edges()
	if title.is_empty():
		title = "one_page_gdd_%d" % int(Time.get_unix_time_from_system())
	var out_path: String = DataStore.export_markdown(
		"%s_one_page_gdd" % title,
		DataStore.Tools.format_one_page_gdd_markdown(_project, DataStore.language)
	)
	if not out_path.is_empty():
		_status_label.text = _fmt_loc(
			"status_exported_md", out_path, "Exported Markdown: %s" % out_path
		)
## Handles AI streaming start, token, completion, error, and metrics updates.
func _on_generation_started(mode: String) -> void:
	_ai_stream_mode = mode
	_owns_ai_stream = (
		mode == "story" or mode == "pitch" or mode == "recap" or mode == "repair_treatment"
	)
	if not _owns_ai_stream:
		return
	_clear_pending_ai_tokens()
	_stream_target_chapter_id = (
		_recap_stream_chapter_id
		if (mode == "recap" and not _recap_stream_chapter_id.is_empty())
		else str(_get_active_chapter().get("id", ""))
	)
	_stream_output_buf.clear()
	if mode == "recap":
		_recap_stream_chapter_id = _stream_target_chapter_id
		_recap_stream_buf.clear()
	_story_output.editable = false
	_truncation_warning = ""
	if mode == "recap":
		_recap_stream_buf.clear()
		var recap_edit: TextEdit = _continuity_ui.get("recap_edit") as TextEdit
		var active_id: String = str(_get_active_chapter().get("id", ""))
		if recap_edit != null and active_id == _recap_stream_chapter_id:
			recap_edit.text = ""
	else:
		_set_story_output_text("")
	_stop_btn.disabled = false
	_diag_panel.set_ai_busy(true)
	_open_settings_btn.visible = false
	_metrics_label.text = Loc.t("streaming_lbl")
	ChapterContinuityUICls.set_streaming_state(_continuity_ui, mode == "recap")
## Updates status labels while a reasoning model streams hidden thinking tokens.
func _on_thinking_started(_model_name: String) -> void:
	if not _owns_ai_stream:
		return
	_status_label.text = Loc.t("thinking_lbl")
	_metrics_label.text = Loc.t("thinking_lbl")
func _on_token_received(token: String) -> void:
	if not _owns_ai_stream or token.is_empty():
		return
	var is_target_active: bool = _is_stream_target_chapter_active()
	if _ai_stream_mode == "recap":
		if _recap_stream_buf.is_empty():
			_status_label.text = Loc.t("streaming_lbl")
			_metrics_label.text = Loc.t("streaming_lbl")
		_recap_stream_buf.append(token)
		if is_target_active:
			_ai_pending_tokens_buf.append(token)
			if _ai_flush_timer != null and _ai_flush_timer.is_stopped():
				_ai_flush_timer.start()
		return
	if _stream_output_buf.is_empty():
		_status_label.text = Loc.t("streaming_lbl")
		_metrics_label.text = Loc.t("streaming_lbl")
	_stream_output_buf.append(token)
	if is_target_active:
		_story_text_buf.append(token)
		_ai_pending_tokens_buf.append(token)
		if _ai_flush_timer != null and _ai_flush_timer.is_stopped():
			_ai_flush_timer.start()
## Stops the AI batch flush timer and discards any pending un-flushed token delta.
func _clear_pending_ai_tokens() -> void:
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	_ai_pending_tokens_buf.clear()
## Flushes coalesced streamed AI tokens into the active story or recap TextEdit.
func _flush_pending_ai_tokens() -> void:
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	if _ai_pending_tokens_buf.is_empty():
		return
	var delta: String = _ai_pending_tokens_buf.take_text()
	if delta.is_empty() or not _is_stream_target_chapter_active():
		return
	if _ai_stream_mode == "recap":
		var recap_edit: TextEdit = _continuity_ui.get("recap_edit") as TextEdit
		var active_id: String = str(_get_active_chapter().get("id", ""))
		if recap_edit != null and active_id == _recap_stream_chapter_id:
			var last_line: int = maxi(0, recap_edit.get_line_count() - 1)
			recap_edit.insert_text(delta, last_line, recap_edit.get_line(last_line).length())
		return
	_append_story_output_token(delta)
func _on_generation_truncated(_provider: String, stop_reason: String, max_tokens: int) -> void:
	if not _owns_ai_stream:
		return
	_truncation_warning = Loc.t("status_gen_truncated_fmt") % [max_tokens, stop_reason]
	_status_label.text = _truncation_warning
	_open_settings_btn.visible = true
func _on_generation_finished(full_response: String) -> void:
	if not _owns_ai_stream:
		return
	_flush_pending_ai_tokens()
	var finished_mode: String = _ai_stream_mode
	var target_ch_id: String = _stream_target_chapter_id
	var streamed_text: String = _stream_output_buf.to_text()
	var recap_text: String = _recap_stream_buffer
	_owns_ai_stream = false
	_ai_stream_mode = ""
	_stream_target_chapter_id = ""
	_stream_output_buf.clear()
	_recap_stream_chapter_id = ""
	_recap_stream_buffer = ""
	var was_repair: bool = _repair_stream_active
	_repair_stream_active = false
	_repair_backup_text = ""
	_has_stream_snapshot = false
	_story_stream_snapshot = ""
	_story_output.editable = true
	_stop_btn.disabled = true
	_diag_panel.set_ai_busy(false)
	var trunc_msg: String = _truncation_warning
	_truncation_warning = ""
	if trunc_msg.is_empty():
		_open_settings_btn.visible = false
	ChapterContinuityUICls.set_streaming_state(_continuity_ui, false)
	var target_ch: Dictionary = _find_chapter_by_id(target_ch_id)
	if target_ch.is_empty():
		return
	var is_target_active: bool = (str(_get_active_chapter().get("id", "")) == target_ch_id)
	if finished_mode == "recap":
		var final_recap: String = DiagnosticsPanelCls.strip_think_blocks(
			recap_text if not recap_text.is_empty() else full_response
		).strip_edges()
		target_ch["continuity_summary"] = final_recap
		if is_target_active:
			var recap_edit: TextEdit = _continuity_ui.get("recap_edit") as TextEdit
			if recap_edit != null and recap_edit.text != final_recap:
				recap_edit.text = final_recap
		_status_label.text = Loc.t("status_recap_done")
		_save_active_project(false, "AI summarize chapter recap")
		return
	var raw_story: String = full_response if streamed_text.is_empty() else streamed_text
	var sanitized: String = DiagnosticsPanelCls.strip_think_blocks(raw_story)
	var is_pitch: bool = (finished_mode == "pitch")
	if is_pitch:
		target_ch["pitch_text"] = sanitized
	else:
		target_ch["story_text"] = sanitized
	if is_target_active:
		_showing_pitch_output = is_pitch
		if _story_text_buf.to_text() != sanitized:
			_set_story_output_text(sanitized)
	if trunc_msg.is_empty():
		_status_label.text = Loc.t("status_gen_done")
	var hist_lbl: String = (
		"AI structural repair" if was_repair
		else ("AI beat pitch" if is_pitch else "AI story generation")
	)
	_save_active_project(false, hist_lbl)
	if not trunc_msg.is_empty():
		_status_label.text = trunc_msg
		_open_settings_btn.visible = true
	if is_target_active and not is_pitch:
		_run_story_diagnostics()
	if not was_repair:
		_trigger_post_gen_sync(finished_mode, target_ch_id, sanitized)

## Commits pending edits and manually triggers PostGenExtractor review for pasted drafts.
func _on_sync_to_bible_pressed() -> void:
	if _owns_ai_stream:
		return
	if _story_output != null and _story_text_buf.to_text() != _story_output.text:
		_story_text = _story_output.text
		_story_dirty = true
	_commit_story_edit()
	if _story_text_buf.to_text().strip_edges().is_empty():
		_status_label.text = Loc.t("postgen_sync_empty_text")
		return
	var mode: String = "pitch" if _showing_pitch_output else "story"
	_trigger_post_gen_sync(mode, "", "", true)


## Extracts beat pitches/synopses and entities from narrative output and opens review dialog.
func _trigger_post_gen_sync(
	mode: String,
	target_ch_id: String = "",
	output_text: String = "",
	manual: bool = false
) -> void:
	var ch_id: String = (
		target_ch_id if not target_ch_id.is_empty() else str(_get_active_chapter().get("id", ""))
	)
	var text_to_scan: String = (
		output_text if not output_text.is_empty() else _story_text_buf.to_text()
	)
	var proposals: Dictionary = PostGenExtractorCls.extract_from_narrative_output(
		_project, ch_id, text_to_scan, mode, DataStore.language
	)
	if not PostGenExtractorCls.has_proposals(proposals):
		if manual:
			_status_label.text = Loc.t("postgen_sync_no_proposals")
		return
	_pending_proposals = proposals
	if _review_dialog != null:
		_review_dialog.open_with_proposals(proposals, _story_output)

## Applies confirmed review dialog updates in one undoable save and refreshes Bible & Matrix UI.
func _on_review_sync_confirmed(approved: Dictionary) -> void:
	var stats: Dictionary = PostGenExtractorCls.apply_approved_sync(
		_project, _pending_proposals, approved
	)
	_pending_proposals = {}
	if not bool(stats.get("changed", false)):
		return
	if _bible_cards_panel != null:
		_bible_cards_panel.refresh()
	_rebuild_matrix_ui()
	_save_active_project(false, "Sync extracted entities & beats")
	var created_arr: Array = stats.get("created_entities", [])
	_status_label.text = Loc.t("postgen_sync_applied_fmt") % [
		created_arr.size(), int(stats.get("tags_added", 0)), int(stats.get("beats_updated", 0))
	]
func _build_treatment_validation_context() -> Dictionary:
	var ch: Dictionary = _get_active_chapter()
	var is_propp: bool = (
		str(ch.get("framework_id", "none")).strip_edges().to_lower() == "propp"
	)
	return {
		"subtype": str(ch.get("subtype", "")),
		"propp": ProjectSchemaCls.normalize_chapter_propp(ch.get("propp")) if is_propp else {},
		"propp_archetypes": (
			ProppStudioHelperCls.collect_archetypes_from_ui(_propp_ui) if is_propp else {}
		),
		"craft_lens_id": _get_selected_craft_lens_id(),
		"entities": EntityRegistryCls.get_entities(_project),
		"strict_user_lore": _strict_lore_check.button_pressed
	}
func _run_story_diagnostics() -> void:
	var fw: String = str(_get_active_chapter().get("framework_id", "none"))
	_diag_panel.validate_and_show_treatment(
		_story_text_buf.to_text(),
		BeatMatrixCellCls.collect_sequence(_get_active_matrix()),
		fw,
		DataStore.language,
		_build_treatment_validation_context()
	)
func _on_fix_story_with_ai_pressed() -> void:
	if _owns_ai_stream or _story_text_buf.to_text().strip_edges().is_empty():
		return
	var report: Dictionary = _diag_panel.get_last_report()
	if not bool(report.get("has_errors", false)) and not bool(report.get("has_warnings", false)):
		return
	var raw_draft: String = _story_text_buf.to_text()
	var clean_len: int = DiagnosticsPanelCls.strip_think_blocks(raw_draft).strip_edges().length()
	var max_chars: int = AIBackend.get_repair_max_draft_chars()
	if clean_len > max_chars:
		_status_label.text = Loc.t("val_repair_too_long_fmt") % [clean_len, max_chars]
		_open_settings_btn.visible = true
		return
	var repair_ctx: Dictionary = _build_treatment_validation_context()
	if DataStore.provider == "offline":
		var prompts: Dictionary = AIBackend.PromptBuilder.build_repair_prompt(
			"treatment", raw_draft, report, repair_ctx, DataStore.language
		)
		var assembled: String = _format_prompt_pair(prompts)
		DisplayServer.clipboard_set(assembled)
		_status_label.text = _fmt_loc(
			"status_repair_prompt_copied_fmt",
			assembled.length(),
			"Copied repair prompt (%d characters)." % assembled.length()
		)
		_open_settings_btn.visible = true
		return
	AIBackend.stop_generation()
	_repair_backup_text = raw_draft
	_repair_stream_active = true
	_set_story_output_text("")
	_diag_panel.set_ai_busy(true)
	_status_label.text = Loc.t("val_repairing_status")
	AIBackend.repair_draft(
		"treatment", _repair_backup_text, report,
		repair_ctx, DataStore.language
	)
## Resets active stream flags and restores pre-stream UI snapshots only if target chapter is active.
func _reset_aborted_stream_state() -> void:
	_clear_pending_ai_tokens()
	var was_target_active: bool = _is_stream_target_chapter_active()
	var was_recap: bool = (_ai_stream_mode == "recap")
	_owns_ai_stream = false
	_ai_stream_mode = ""
	_stream_target_chapter_id = ""
	_stream_output_buf.clear()
	_recap_stream_chapter_id = ""
	_recap_stream_buffer = ""
	_truncation_warning = ""
	_stop_btn.disabled = true
	_diag_panel.set_ai_busy(false)
	ChapterContinuityUICls.set_streaming_state(_continuity_ui, false)
	if _story_output != null:
		_story_output.editable = true
	if was_recap and was_target_active:
		var recap_edit: TextEdit = _continuity_ui.get("recap_edit") as TextEdit
		if recap_edit != null:
			recap_edit.text = str(_get_active_chapter().get("continuity_summary", ""))
	if _repair_stream_active:
		_repair_stream_active = false
		if was_target_active and not _repair_backup_text.is_empty():
			_set_story_output_text(_repair_backup_text)
			_run_story_diagnostics()
		_repair_backup_text = ""
	if _has_stream_snapshot:
		if was_target_active:
			_restore_story_stream_snapshot()
		else:
			_has_stream_snapshot = false
			_story_stream_snapshot = ""
func _on_generation_cancelled() -> void:
	if not _owns_ai_stream:
		return
	_reset_aborted_stream_state()
	_status_label.text = Loc.t("status_gen_stopped")
func _on_generation_error(error_message: String) -> void:
	if not _owns_ai_stream:
		return
	_reset_aborted_stream_state()
	_status_label.text = Loc.t("ai_error_fmt") % error_message
	_open_settings_btn.visible = true

## Programmatically sets Stage 3 treatment text without marking manual edit dirty.
func _set_story_output_text(text: String) -> void:
	_story_text = text
	if _story_output == null:
		return
	_loading_story_ui = true
	_story_output.text = text
	_loading_story_ui = false

## Appends a streamed AI token into `_story_output` and scrolls to the bottom.
func _append_story_output_token(token: String) -> void:
	if _story_output == null or token.is_empty():
		return
	_loading_story_ui = true
	var last_line: int = maxi(0, _story_output.get_line_count() - 1)
	_story_output.insert_text(token, last_line, _story_output.get_line(last_line).length())
	_story_output.scroll_vertical = _story_output.get_line_count()
	_loading_story_ui = false

## Tracks manual Stage 3 treatment edits and schedules debounced persistence + diagnostics.
func _on_story_output_text_changed() -> void:
	if _loading_story_ui or _owns_ai_stream:
		return
	_story_text = _story_output.text
	_story_dirty = true
	if _story_edit_timer != null:
		_story_edit_timer.start()

## Persists pending manual Stage 3 edits to DataStore undo history and refreshes diagnostics.
func _commit_story_edit() -> void:
	if _story_edit_timer != null:
		_story_edit_timer.stop()
	if not _story_dirty or _owns_ai_stream or _story_output == null:
		return
	_story_dirty = false
	_story_text = _story_output.text
	var ch: Dictionary = _get_active_chapter()
	var loaded_pid: String = str(_project.get("id", ""))
	var saving_prev_project: bool = (
		not loaded_pid.is_empty() and loaded_pid != DataStore.active_project_id
	)
	if _showing_pitch_output:
		if not ch.is_empty() and str(ch.get("pitch_text", "")) != _story_text:
			ch["pitch_text"] = _story_text
			if saving_prev_project:
				DataStore.save_project(loaded_pid, _project, "Edit beat pitch", "beat_studio")
			else:
				_save_active_project(false, "Edit beat pitch")
		return
	if not ch.is_empty() and str(ch.get("story_text", "")) != _story_text:
		ch["story_text"] = _story_text
		if saving_prev_project:
			DataStore.save_project(loaded_pid, _project, "Edit story treatment", "beat_studio")
		else:
			_save_active_project(false, "Edit story treatment")
	if not saving_prev_project:
		_run_story_diagnostics()

## Synchronously flushes all dirty Stage 2/3 inputs in one coalesced save; returns true if saved.
func _flush_all_pending_edits() -> bool:
	if _project.is_empty():
		return false
	var changed_labels: Array[String] = []
	var bible: Dictionary = _get_bible()
	var bible_changed: bool = false
	for pair: Array in [
		[_characters_edit, "characters"], [_world_edit, "world"], [_items_edit, "items"],
		[_enemies_edit, "enemies"], [_protagonist_edit, "protagonist"],
		[_mechanics_edit, "gameplay_mechanics"], [_tone_edit, "tone_constraints"]
	]:
		var edit: TextEdit = pair[0] as TextEdit
		var field_key: String = str(pair[1])
		if edit != null and str(bible.get(field_key, "")) != edit.text:
			bible[field_key] = edit.text
			bible_changed = true
	if bible_changed:
		changed_labels.append("Edit Game Bible")
	if not _propp_ui.is_empty():
		var propp_changed: bool = false
		for role_key: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
			if ProppStudioHelperCls.commit_archetype_control(bible, _propp_ui, role_key):
				propp_changed = true
		if propp_changed:
			changed_labels.append("Edit Propp archetypes")
	var ch: Dictionary = _get_active_chapter()
	if not ch.is_empty():
		if _story_mission_edit != null and str(ch.get("mission", "")) != _story_mission_edit.text:
			ch["mission"] = _story_mission_edit.text
			changed_labels.append("Edit chapter mission")
		if (
			not _owns_ai_stream
			and ChapterContinuityUICls.commit_recap_edit(_continuity_ui, ch)
		):
			changed_labels.append("Edit chapter continuity recap")
		if _prompt_edit != null and str(ch.get("prompt_text", "")) != _prompt_edit.text:
			ch["prompt_text"] = _prompt_edit.text
			changed_labels.append("Edit Stage 3 prompt")
	var story_treatment_changed: bool = false
	if not _owns_ai_stream and _story_output != null:
		if _story_edit_timer != null:
			_story_edit_timer.stop()
		_story_dirty = false
		_story_text = _story_output.text
		if not ch.is_empty():
			if _showing_pitch_output:
				if str(ch.get("pitch_text", "")) != _story_text:
					ch["pitch_text"] = _story_text
					changed_labels.append("Edit beat pitch")
			elif str(ch.get("story_text", "")) != _story_text:
				ch["story_text"] = _story_text
				story_treatment_changed = true
				changed_labels.append("Edit story treatment")
	if changed_labels.is_empty():
		return false
	var history_label: String = (
		changed_labels[0] if changed_labels.size() == 1 else "Edit Beat Studio fields"
	)
	_save_active_project(false, history_label)
	if story_treatment_changed:
		_run_story_diagnostics()
	return true

## Restores pre-stream Stage 3 treatment snapshot and diagnostics after Stop or AI error.
func _restore_story_stream_snapshot() -> void:
	if _story_output != null:
		_story_output.editable = true
	if _has_stream_snapshot:
		_showing_pitch_output = false
		_set_story_output_text(_story_stream_snapshot)
		_has_stream_snapshot = false
		_story_stream_snapshot = ""
		_run_story_diagnostics()

## Alias forwarding external edit-flush calls to `_flush_all_pending_edits`.
func _flush_pending_edits() -> void:
	_flush_all_pending_edits()

## Flushes pending Stage 2/3 edits when hidden, or applies deferred state when shown.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_flush_all_pending_edits()
		return
	_flush_deferred_state()


## Updates localized chrome labels and framework/craft-lens dropdowns without rebuilding cards.
func _apply_locale_chrome_and_dropdowns() -> void:
	_locale_refresh_count += 1
	_apply_localization()
	BeatSlotDialogCls.populate_framework_dropdown(
		_framework_option, _subtype_option, FRAMEWORK_CHOICES
	)
	BeatSlotDialogCls.populate_craft_lens_dropdown(_craft_lens_option)


## Flushes deferred project, structure, chapter, and locale updates once in precedence order.
func _flush_deferred_state() -> void:
	var need_project: bool = _project_dirty
	var need_structure: bool = _structure_dirty
	var need_chapter: bool = _chapter_dirty
	var pending_ch: String = _pending_chapter_id
	var need_locale: bool = _locale_dirty
	if not (need_project or need_structure or need_chapter or need_locale):
		return
	_project_dirty = false
	_structure_dirty = false
	_chapter_dirty = false
	_pending_chapter_id = ""
	_locale_dirty = false

	var did_rebuild_cards: bool = false
	if need_locale:
		_apply_locale_chrome_and_dropdowns()

	if need_project or need_structure:
		var pid: String = DataStore.active_project_id
		if pid.is_empty():
			_reset_empty_workspace()
			did_rebuild_cards = true
		else:
			var proj: Dictionary = DataStore.load_project(pid)
			if not proj.is_empty():
				if (
					need_chapter
					and not pending_ch.is_empty()
					and ProjectSchemaCls.find_chapter_index(proj, pending_ch) >= 0
				):
					proj["active_chapter_id"] = pending_ch
				_load_project_into_ui(proj)
				if need_project:
					_switch_stage(0, false)
				did_rebuild_cards = true
		_update_history_buttons()
	elif need_chapter and not pending_ch.is_empty():
		if pending_ch != str(_project.get("active_chapter_id", "")):
			_clear_selection()
			_project["active_chapter_id"] = pending_ch
			_refresh_chapter_bar()
			_load_active_chapter_into_ui()
			did_rebuild_cards = true

	if need_locale and not did_rebuild_cards:
		ChapterContinuityUICls.refresh_from_project(
			_continuity_ui, _project, _get_active_chapter(), DataStore.language
		)
		_rebuild_matrix_ui()
		_rebuild_bank_ui()
func _on_prompt_warning(warning_message: String) -> void:
	_status_label.text = Loc.t("status_warning_fmt") % warning_message
func _on_stream_metrics_updated(tokens_per_sec: float, total_tokens: int) -> void:
	if not _owns_ai_stream:
		return
	_metrics_label.text = Loc.t("stream_metrics_fmt") % [tokens_per_sec, total_tokens]

## Stores structured Propp formula on active chapter, adds ordered Bank cards, and saves.
func _on_send_formula_to_studio(
	beats: Array[int], framework_id: String, _note: String, propp_payload: Dictionary = {}
) -> void:
	_flush_deferred_state()
	var ch: Dictionary = _get_active_chapter()
	ch["propp"] = ProjectSchemaCls.normalize_chapter_propp(propp_payload)
	ProppStudioHelperCls.append_formula_cards_to_bank(
		_get_active_bank(), beats, propp_payload, _next_bank_uid, _get_bible()
	)
	BeatSlotDialogCls.select_framework_by_id(_framework_option, _subtype_option, framework_id)
	ProppStudioHelperCls.refresh_formula_summary(_propp_ui, ch)
	_rebuild_bank_ui()
	_switch_stage(0, false)
	_save_active_project(false, "Apply Propp formula")

## Applies framework, single beat, project open, external reload, and chapter sync events.
func _on_use_framework_in_studio(framework_id: String, subtype: String) -> void:
	_flush_deferred_state()
	BeatSlotDialogCls.select_framework_by_id(
		_framework_option, _subtype_option, framework_id, subtype
	)
	if BeatDeckControllerCls.is_supported_deck_source(framework_id):
		var mat: Dictionary = _get_active_matrix()
		mat["deck_source"] = BeatDeckControllerCls.normalize_deck_source(framework_id)
		BeatDeckControllerCls.sync_controls(
			_deck_option, _scene_target_spin, _scene_count_badge,
			_deck_hint_label, _roll_bank_btn, mat
		)
	_save_active_project(false, "Apply macro framework")
	_switch_stage(1, false)
	_switch_stage(1)
## Applies Formalist/Shklovsky craft lens sent from Frameworks & Craft tab and updates preview.
func _on_use_craft_lens_in_studio(lens_id: String) -> void:
	_flush_deferred_state()
	BeatSlotDialogCls.populate_craft_lens_dropdown(_craft_lens_option, lens_id)
	BeatSlotDialogCls.select_craft_lens_by_id(_craft_lens_option, lens_id)
	_get_active_chapter()["craft_lens_id"] = _get_selected_craft_lens_id()
	_assemble_and_fill_prompt(false)
	_switch_stage(2)

## Appends a single beat sent from 55 Beats Library tab into active chapter Bank.
func _on_add_beat_to_studio(beat_id: int) -> void:
	_flush_deferred_state()
	var clamped: int = clampi(beat_id, 1, 55)
	var card_data: Dictionary = {
		"uid": _next_bank_uid(), "beat_ids": [clamped], "synopsis": "", "notes": "", "locked": false
	}
	_get_active_bank().append(card_data)
	BeatSlotDialogCls.append_bank_card(
		_bank_list, _bank_cards_by_uid, card_data, BeatBankCardCls, self
	)
	_sync_bank_empty_drop_zone()
	_save_active_project(false, "Add beat #%d" % clamped)
	_status_label.text = "#%d %s" % [clamped, DataStore.get_beat_title(clamped)]
## Loads newly activated project from [DataStore] when `project_opened` emits.
func _on_project_opened(project_id: String) -> void:
	_deferred_reload_queued = false
	_deferred_reload_project_id = ""
	_deferred_reload_sources.clear()
	if _suppress_self_project_open and project_id == str(_project.get("id", "")):
		_structure_dirty = false
		_project_dirty = false
		_chapter_dirty = false
		_pending_chapter_id = ""
		_update_history_buttons()
		return
	_commit_story_edit()
	_structure_dirty = false
	_chapter_dirty = false
	_pending_chapter_id = ""
	if not is_visible_in_tree():
		_project_dirty = true
		_update_history_buttons()
		return
	_project_dirty = false
	if project_id.is_empty():
		_reset_empty_workspace()
	else:
		var proj: Dictionary = DataStore.load_project(project_id)
		if not proj.is_empty():
			_load_project_into_ui(proj)
			_switch_stage(0, false)
	_update_history_buttons()
## Defers and coalesces cross-pane reloads so mouse-down focus exits never free controls mid-click.
func _on_project_structure_changed(project_id: String, source_tab: String) -> void:
	if source_tab == "beat_studio" or project_id != DataStore.active_project_id:
		return
	if not is_visible_in_tree():
		_structure_dirty = true
		return
	_structure_dirty = false
	_deferred_reload_project_id = project_id
	_deferred_reload_sources[source_tab] = true
	if not _deferred_reload_queued:
		_deferred_reload_queued = true
		call_deferred(&"_apply_deferred_structure_reload")
## Applies a coalesced cross-pane structure reload on idle without disrupting active interactions.
func _apply_deferred_structure_reload() -> void:
	_deferred_reload_queued = false
	var project_id: String = _deferred_reload_project_id
	var sources: Dictionary = _deferred_reload_sources.duplicate(true)
	_deferred_reload_project_id = ""
	_deferred_reload_sources.clear()
	if not is_inside_tree() or project_id.is_empty() or project_id != DataStore.active_project_id:
		return
	if not is_visible_in_tree():
		_structure_dirty = true
		return
	var proj: Dictionary = DataStore.load_project(project_id)
	if proj.is_empty():
		return
	if sources.size() == 1 and sources.has("screenplay"):
		if _try_apply_incremental_screenplay_sync(proj):
			return
	_load_project_into_ui(proj, not sources.has("history"))
## Applies screenplay-only updates in place or skips rebuilds when matrix/bank structure is intact.
func _try_apply_incremental_screenplay_sync(incoming: Dictionary) -> bool:
	var norm: Dictionary = ProjectSchemaCls.normalize_project(incoming)
	var cur_pid: String = str(_project.get("id", ""))
	if cur_pid.is_empty() or cur_pid != str(norm.get("id", "")):
		return false
	var cur_ch_id: String = str(_project.get("active_chapter_id", ""))
	if cur_ch_id.is_empty() or ProjectSchemaCls.find_chapter_index(norm, cur_ch_id) < 0:
		return false
	norm["active_chapter_id"] = cur_ch_id
	var old_chs_var: Variant = _project.get("chapters")
	var new_chs_var: Variant = norm.get("chapters")
	if not (old_chs_var is Array) or not (new_chs_var is Array):
		return false
	var old_chs: Array = old_chs_var
	var new_chs: Array = new_chs_var
	if old_chs.size() != new_chs.size():
		return false
	for i: int in range(old_chs.size()):
		if not (old_chs[i] is Dictionary) or not (new_chs[i] is Dictionary):
			return false
		var old_id: String = str((old_chs[i] as Dictionary).get("id", ""))
		var new_id: String = str((new_chs[i] as Dictionary).get("id", ""))
		if old_id != new_id:
			return false
	if _project.get("bible") != norm.get("bible"):
		return false
	var old_ch: Dictionary = _get_active_chapter()
	var new_ch: Dictionary = ProjectSchemaCls.get_active_chapter(norm)
	if old_ch.get("beat_bank") != new_ch.get("beat_bank"):
		return false
	var old_mat: Dictionary = _get_active_matrix()
	var new_mat_var: Variant = new_ch.get("matrix")
	if not (new_mat_var is Dictionary):
		return false
	var new_mat: Dictionary = new_mat_var
	for dim_k: String in ["act_count", "cols_per_act", "rows", "act_slot_counts"]:
		if old_mat.get(dim_k) != new_mat.get(dim_k):
			return false
	var old_cells: Dictionary = _get_active_cells()
	var new_cells_var: Variant = new_mat.get("cells")
	var new_cells: Dictionary = new_cells_var if new_cells_var is Dictionary else {}
	var changed_coords: Array[String] = _diff_matrix_cells(old_cells, new_cells)
	_project = norm
	if _story_dirty and _story_output != null and not _owns_ai_stream:
		_story_text = _story_output.text
		_get_active_chapter()["story_text"] = _story_text
	if changed_coords.is_empty():
		return true
	var needs_rebuild: bool = false
	var is_filtered: bool = not _search_query.is_empty() or not _color_filter.is_empty()
	for coord_key: String in changed_coords:
		if _cells_by_coord.has(coord_key):
			_refresh_matrix_cell(coord_key, false)
		else:
			var pos: Vector3i = ScreenplayModelCls.parse_coord(coord_key)
			var act_collapsed: bool = pos.x >= 0 and bool(_collapsed_acts.get(pos.x, false))
			if not act_collapsed and not is_filtered:
				needs_rebuild = true
	if needs_rebuild:
		_rebuild_matrix_ui("", false)
	_invalidate_pacing_bar()
	return true
## Returns coordinate keys whose cell dictionary was added, removed, or modified.
func _diff_matrix_cells(old_cells: Dictionary, new_cells: Dictionary) -> Array[String]:
	var changed: Array[String] = []
	var seen: Dictionary = {}
	for k_var: Variant in old_cells.keys():
		var k: String = str(k_var)
		seen[k] = true
		if not new_cells.has(k_var) or old_cells.get(k_var) != new_cells.get(k_var):
			changed.append(k)
	for k_var: Variant in new_cells.keys():
		var k: String = str(k_var)
		if not seen.has(k):
			changed.append(k)
	return changed
## Syncs chapter selection when another tab switches the active chapter.
func _on_active_chapter_changed(project_id: String, chapter_id: String) -> void:
	if project_id != DataStore.active_project_id or chapter_id.is_empty():
		return
	if not is_visible_in_tree():
		_chapter_dirty = true
		_pending_chapter_id = chapter_id
		return
	if chapter_id == str(_project.get("active_chapter_id", "")):
		return
	_clear_selection()
	_project["active_chapter_id"] = chapter_id
	_refresh_chapter_bar()
	_load_active_chapter_into_ui()
## Updates Undo/Redo buttons, reloads project/chapter on external signals, handles language.
func _on_history_changed(_project_id: String) -> void:
	_update_history_buttons()
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_locale_dirty = true
		return
	_locale_dirty = false
	var checked_bt_ids: Array[String] = _get_checked_backtracking_mod_ids()
	_apply_locale_chrome_and_dropdowns()
	ChapterContinuityUICls.refresh_from_project(
		_continuity_ui, _project, _get_active_chapter(), DataStore.language
	)
	_populate_backtracking_checklist()
	_apply_backtracking_selection_to_checks(checked_bt_ids)
	_rebuild_matrix_ui("", false)
	_rebuild_bank_ui()
## Returns bank index matching `uid`, generates bank UIDs, and formats coords/localized strings.
func _find_bank_index(uid: String) -> int:
	var bank: Array = _get_active_bank()
	for i: int in range(bank.size()):
		var item_var: Variant = bank[i]
		if item_var is Dictionary and str((item_var as Dictionary).get("uid", "")) == uid:
			return i
	return -1
func _next_bank_uid() -> String:
	_bank_uid_counter += 1
	return "bank_%d_%d" % [int(Time.get_unix_time_from_system()), _bank_uid_counter]
func _fmt_coord(coord_key: String) -> String:
	var pos: Vector3i = ScreenplayModelCls.parse_coord(coord_key)
	return "A%d R%dC%d" % [pos.x + 1, pos.y + 1, pos.z + 1] if pos.x >= 0 else coord_key
func _fmt_loc(loc_key: String, val: Variant, fallback: String) -> String:
	var tmpl: String = Loc.t(loc_key)
	if tmpl == loc_key:
		return fallback
	return tmpl % val if (tmpl.contains("%d") or tmpl.contains("%s")) else "%s: %s" % [tmpl, val]
