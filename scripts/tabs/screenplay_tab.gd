## Screenplay workstation tab with SEQ navigator, Fountain editor, live preview, and exports.
class_name ScreenplayTab
extends MarginContainer

## Tab/source constants, Fountain Tab-cycle identifiers, font zoom bounds, and helper preloads.
const TAB_BEAT_STUDIO: int = 1
## Source identifier passed to [method DataStore.save_project] to prevent self-reload loops.
const SOURCE_TAB: String = "screenplay"
## Format cycle identifiers triggered by pressing Tab inside the screenplay editor.
const FMT_ACTION: int = 0
const FMT_CHARACTER: int = 1
const FMT_DIALOGUE: int = 2
const FMT_PAREN: int = 3
const FMT_TRANSITION: int = 4
const FMT_SCENE: int = 5
const FMT_COUNT: int = 6
## Preloaded helpers for chapter lookup, SEQ codes, Fountain BBCode, and diagnostics.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const NarrativeImporterCls = preload("res://scripts/data/importers/narrative_importer.gd")
const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")

## Preloaded [UIFeedback] helper for viewport-clamped popup dialogs.
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")


## Preloaded [ProjectSchema], [ScreenplayModel], and Fountain CodeEdit helpers.
const FountainHighlighterCls = preload("res://scripts/ui/fountain_syntax_highlighter.gd")
const FountainAutocompleteCls = preload("res://scripts/ui/fountain_autocomplete_provider.gd")
const FountainSmartFormatCls = preload("res://scripts/ui/fountain_smart_format.gd")
const EditorFindHelperCls = preload("res://scripts/ui/editor_find_helper.gd")

## Shared focus lifecycle helper preload for modal focus management.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")

## Method name on [AIBackend] used to stream a drafted Fountain scene for a beat.

const FONT_SIZE_STEP: int = 2
const EDITOR_MAX_COLUMN_WIDTH: float = 820.0
const TITLE_ITEM_INDEX: int = 0
const BEAT_LIST_OFFSET: int = 1
const EXPORT_MENU_PDF: int = 0
const EXPORT_MENU_HTML: int = 1
const EXPORT_MENU_FOUNTAIN: int = 2
const EXPORT_MENU_FDX: int = 3
const EXPORT_MENU_MD: int = 4
const EXPORT_MENU_JSON: int = 5
const EXPORT_MENU_CSV: int = 6
const EXPORT_MENU_ENGINE_BASE: int = 100
const ENGINE_EXPORT_ORDER: Array[String] = ["ink", "yarn", "twee", "articy", "json"]
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const ED_PATH: String = "RootVBox/MainSplit/EditorPreviewSplit/EditorPanel/EditorCenterMargin/EditorVBox/"
const PRV_PATH: String = "RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel/PreviewVBox/"
const METHOD_AI_DRAFT: StringName = &"draft_screenplay_beat"
const _OL_PATH: String = "RootVBox/MainSplit/OutlinePanel/OutlineVBox/"
const _ED_PATH: String = "RootVBox/MainSplit/EditorPreviewSplit/EditorPanel/EditorCenterMargin/EditorVBox/"
const _TB_PATH: String = _ED_PATH + "FountainToolbar/"
const _PR_PATH: String = "RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel/PreviewVBox/"

## Debounce and batch flush intervals (seconds) for preview, search, autocomplete, and AI.
const PREVIEW_DEBOUNCE_SEC: float = 0.15
const SEARCH_DEBOUNCE_SEC: float = 0.15
const STEERING_DEBOUNCE_SEC: float = 0.15
const AI_FLUSH_INTERVAL_SEC: float = 0.06
const AUTOCOMPLETE_DEBOUNCE_SEC: float = 0.25
const CARET_BEAT_DEBOUNCE_SEC: float = 0.08
const NAV_ROW: String = "RootVBox/MainSplit/OutlinePanel/OutlineVBox/NavBtnRow/"
const ED_VB: String = "RootVBox/MainSplit/EditorPreviewSplit/EditorPanel/EditorCenterMargin/EditorVBox/"
const TP_VB: String = ED_VB + "TitleCreditsScroll/TitleCreditsVBox/"
const TP_GRID: String = TP_VB + "TitleCreditsGrid/"

## Maps machine-readable parser/importer error codes to localization keys in [LocV2].
const IMPORT_ERROR_CODE_KEYS: Dictionary = {
	"empty_fdx": "script_import_err_empty_fdx",
	"fdx_xml_open_error": "script_import_err_fdx_xml_open_fmt",
	"fdx_no_paragraphs": "script_import_err_fdx_no_paragraphs",
	"fdx_no_beats": "script_import_err_fdx_no_beats",
	"no_scenes_or_beats": "script_import_err_no_scenes_or_beats",
	"invalid_import_data": "script_import_err_invalid_data",
	"no_beats_in_script": "script_import_err_no_beats_in_script",
	"no_beats_imported": "script_import_err_no_beats_imported",
	"narrative_empty_file": "script_import_err_narrative_empty",
	"narrative_invalid_json": "script_import_err_invalid_json",
	"narrative_invalid_dialect": "script_import_err_invalid_dialect",
	"no_beats_in_import": "script_import_err_no_beats_in_import"
}
## Maps standard screenplay export extensions to localization keys for FileDialog filters.
const EXPORT_FILTER_KEYS: Dictionary = {
	"pdf": "script_export_filter_pdf",
	"fountain": "script_export_filter_fountain",
	"fdx": "script_export_filter_fdx",
	"md": "script_export_filter_md",
	"json": "script_export_filter_json",
	"csv": "script_export_filter_csv",
	"html": "script_export_filter_html"
}
const FMT_TB: String = ED_VB + "FountainToolbar/"
const ST_VB: String = ED_VB + "AiSteeringDrawer/SteeringVBox/"
const FB_VB: String = ED_VB + "EditorFindBar/FindBarVBox/"
const PV_VB: String = "RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel/PreviewVBox/"
const PV_HDR: String = PV_VB + "PreviewHeaderRow/"

## Loaded V2 project, chapter scope, filtered beats, active beat, and UI loading/preview state.
const DiagnosticsPanelCls = preload("res://scripts/ui/structural_diagnostics_panel.gd")
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")
const PostGenReviewDialogCls = preload("res://scripts/ui/post_gen_review_dialog.gd")
const ExportValidationDialogCls = preload("res://scripts/ui/export_validation_dialog.gd")
## Method name on [AIBackend] used to stream a drafted Fountain scene for a beat.

## Currently loaded V2 project, scope filter, beat list, and UI/dirty state flags.
var _project: Dictionary = {}
var _scope_chapter_id: String = ""
var _filtered_beats: Array[Dictionary] = []
var _current_beat: Dictionary = {}
var _loading_ui: bool = false
var _preview_full_mode: bool = false
var _preview_stale: bool = false
var _pending_export_ext: String = ""
var _pending_export_fmt: String = ""
var _pending_export_is_engine: bool = false
var _pending_export_content: String = ""
var _pending_export_binary: PackedByteArray = PackedByteArray()
var _pending_pdf_opts: Dictionary = {}
var _pending_import_data: Dictionary = {}
var _pdf_export_busy: bool = false
var _export_busy: bool = false
var _import_busy: bool = false
var _page_est_beat_lines: Dictionary = {}
var _page_est_total_lines: int = 0
var _page_est_scope_id: String = ""
var _page_est_cache_valid: bool = false
var _page_est_rebuild_calls: int = 0
var _full_preview_cache: Dictionary = {}
var _full_preview_scope_id: String = ""
var _full_preview_lang: String = ""
var _full_preview_cache_valid: bool = false
var _full_preview_rebuild_calls: int = 0
var _full_preview_last_rendered_text: String = ""
var _full_preview_has_rendered: bool = false
var _full_preview_text_assign_calls: int = 0
var _full_preview_last_override_fountain: String = ""
var _full_preview_last_override_rendered: Dictionary = {}
var _beat_load_calls: int = 0
var _last_loaded_beat_key: String = ""

## Dirty flags and Tab line-format cycle state for the active beat.
var _dirty_seq: bool = false
var _dirty_title: bool = false
var _dirty_script: bool = false
var _dirty_title_page: bool = false
var _title_page_selected: bool = false
var _continuous_mode: bool = false
var _continuous_divider_error: bool = false
var _continuous_last_valid_text: String = ""
var _structure_dirty: bool = false
var _project_dirty: bool = false
var _chapter_dirty: bool = false
var _pending_chapter_id: String = ""
var _locale_dirty: bool = false
var _reload_count: int = 0
var _locale_refresh_count: int = 0
var _reparenting: bool = false
var _split_mode_active: bool = false
var _pre_split_preview_visible: bool = false


## Line format cycle, autocomplete provider, and re-entrancy guards for `_script_edit`.
var _last_cycled_line: int = -1
var _last_cycled_stage: int = -1
var _autocomplete: RefCounted = null
var _autocomplete_delta_dirty: bool = false
var _auto_editing: bool = false
var _completion_forced: bool = false
var _last_script_text: String = ""
var _find_matches: Array[Dictionary] = []
var _find_match_idx: int = -1

## AI draft streaming state and child one-shot debounce/flush timers.
var _ai_draft_active: bool = false
var _ai_repair_active: bool = false
var _truncation_warning: String = ""
var _ai_draft_mode: String = "replace"
var _ai_draft_key: String = ""
var _ai_draft_seq: String = ""
var _ai_draft_beat: Dictionary = {}
var _ai_draft_prefix: String = ""
var _ai_draft_original_text: String = ""
var _ai_draft_buffer_buf: StreamTextBufferCls = StreamTextBufferCls.new()
var _ai_draft_buffer: String:
	get:
		return _ai_draft_buffer_buf.to_text()
	set(value):
		_ai_draft_buffer_buf.set_text(value)
var _ai_pending_tokens_buf: StreamTextBufferCls = StreamTextBufferCls.new()
var _ai_pending_tokens: String:
	get:
		return _ai_pending_tokens_buf.to_text()
	set(value):
		_ai_pending_tokens_buf.set_text(value)
var _ai_editor_initialized: bool = false
var _steering_notes_by_beat: Dictionary = {}
var _steering_prompt_edited: bool = false
var _steering_debounce_timer: Timer = null
var _beat_draft_payload_cache: Dictionary = {}
var _beat_draft_payload_cache_valid: bool = false
var _beat_draft_payload_cache_beat_key: String = ""
var _beat_draft_payload_cache_mode: String = ""
var _beat_draft_payload_cache_lang: String = ""
var _steering_preview_assign_calls: int = 0
var _preview_debounce_timer: Timer = null
var _search_debounce_timer: Timer = null
var _ai_flush_timer: Timer = null
var _autocomplete_debounce_timer: Timer = null
var _caret_beat_debounce_timer: Timer = null
var _renumber_all_btn: Button = null
var _import_append_btn: Button = null
var _import_update_btn: Button = null
var _diag_panel: DiagnosticsPanelCls = null
var _review_dialog: PostGenReviewDialogCls = null
var _export_validation_dialog: ExportValidationDialogCls = null
var _pending_validation_export: Dictionary = {}
var _pending_proposals: Dictionary = {}

@onready var _outline_toggle_btn: Button = $RootVBox/TopBar/TopRow/OutlineToggleBtn
@onready var _scope_lbl: Label = $RootVBox/TopBar/TopRow/ScopeLabel
@onready var _scope_opt: OptionButton = $RootVBox/TopBar/TopRow/ScopeOption
@onready var _renumber_btn: Button = $RootVBox/TopBar/TopRow/RenumberBtn
@onready var _preview_toggle_btn: Button = $RootVBox/TopBar/TopRow/PreviewToggleBtn
@onready var _single_mode_btn: Button = $RootVBox/TopBar/TopRow/SingleBeatModeBtn
@onready var _continuous_mode_btn: Button = $RootVBox/TopBar/TopRow/ContinuousModeBtn
@onready var _history_undo_btn: Button = $RootVBox/TopBar/TopRow/HistoryUndoBtn
@onready var _page_count_badge: Label = $RootVBox/TopBar/TopRow/PageCountBadge
@onready var _import_btn: Button = $RootVBox/TopBar/TopRow/ImportScriptBtn
## Consolidated 2-click Export MenuButton (node kept as ExportPdfBtn for test_screenplay_pdf compat).
@onready var _export_menu_btn: MenuButton = $RootVBox/TopBar/TopRow/ExportPdfBtn
@onready var _outline_panel: PanelContainer = $RootVBox/MainSplit/OutlinePanel
@onready var _editor_panel: PanelContainer = $RootVBox/MainSplit/EditorPreviewSplit/EditorPanel
@onready var _editor_center_margin: MarginContainer = (
	$RootVBox/MainSplit/EditorPreviewSplit/EditorPanel/EditorCenterMargin
)
@onready var _outline_hdr: Label = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/OutlineHeader
@onready var _search_edit: LineEdit = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/SearchEdit
@onready var _outline_new_beat_btn: Button = (
	$RootVBox/MainSplit/OutlinePanel/OutlineVBox/OutlineNewBeatBtn
)
@onready var _beat_list: ItemList = $RootVBox/MainSplit/OutlinePanel/OutlineVBox/BeatList
@onready var _prev_btn: Button = get_node(NAV_ROW + "PrevBeatBtn") as Button
@onready var _next_btn: Button = get_node(NAV_ROW + "NextBeatBtn") as Button
@onready var _empty_hint: Label = get_node(ED_VB + "EmptyHintLabel") as Label
@onready var _title_credits_scroll: ScrollContainer = (
	get_node(ED_VB + "TitleCreditsScroll") as ScrollContainer
)
@onready var _title_credits_hdr: Label = get_node(TP_VB + "TitleCreditsHeader") as Label
@onready var _title_credits_hint: Label = get_node(TP_VB + "TitleCreditsHint") as Label
@onready var _inline_tp_title_lbl: Label = get_node(TP_GRID + "InlineTpTitleLbl") as Label
@onready var _inline_tp_title_edit: LineEdit = get_node(TP_GRID + "InlineTpTitleEdit") as LineEdit
@onready var _inline_tp_credit_lbl: Label = get_node(TP_GRID + "InlineTpCreditLbl") as Label
@onready var _inline_tp_credit_edit: LineEdit = get_node(TP_GRID + "InlineTpCreditEdit") as LineEdit
@onready var _inline_tp_author_lbl: Label = get_node(TP_GRID + "InlineTpAuthorLbl") as Label
@onready var _inline_tp_author_edit: LineEdit = get_node(TP_GRID + "InlineTpAuthorEdit") as LineEdit
@onready var _inline_tp_screenplay_lbl: Label = get_node(TP_GRID + "InlineTpScreenplayLbl") as Label
@onready var _inline_tp_screenplay_edit: LineEdit = (
	get_node(TP_GRID + "InlineTpScreenplayEdit") as LineEdit
)
@onready var _inline_tp_story_lbl: Label = get_node(TP_GRID + "InlineTpStoryLbl") as Label
@onready var _inline_tp_story_edit: LineEdit = get_node(TP_GRID + "InlineTpStoryEdit") as LineEdit
@onready var _inline_tp_based_on_lbl: Label = get_node(TP_GRID + "InlineTpBasedOnLbl") as Label
@onready var _inline_tp_based_on_edit: LineEdit = (
	get_node(TP_GRID + "InlineTpBasedOnEdit") as LineEdit
)
@onready var _inline_tp_source_lbl: Label = get_node(TP_GRID + "InlineTpSourceLbl") as Label
@onready var _inline_tp_source_edit: LineEdit = (
	get_node(TP_GRID + "InlineTpSourceEdit") as LineEdit
)
@onready var _inline_tp_date_lbl: Label = get_node(TP_GRID + "InlineTpDateLbl") as Label
@onready var _inline_tp_date_edit: LineEdit = get_node(TP_GRID + "InlineTpDateEdit") as LineEdit
@onready var _inline_tp_contact_lbl: Label = get_node(TP_GRID + "InlineTpContactLbl") as Label
@onready var _inline_tp_contact_edit: LineEdit = (
	get_node(TP_GRID + "InlineTpContactEdit") as LineEdit
)
@onready var _inline_tp_copyright_lbl: Label = get_node(TP_GRID + "InlineTpCopyrightLbl") as Label
@onready var _inline_tp_copyright_edit: LineEdit = (
	get_node(TP_GRID + "InlineTpCopyrightEdit") as LineEdit
)
@onready var _inline_tp_notes_lbl: Label = get_node(TP_GRID + "InlineTpNotesLbl") as Label
@onready var _inline_tp_notes_edit: TextEdit = get_node(TP_GRID + "InlineTpNotesEdit") as TextEdit
@onready var _beat_hdr_row: HFlowContainer = get_node(ED_VB + "BeatHeaderRow") as HFlowContainer
@onready var _seq_edit: LineEdit = get_node(ED_VB + "BeatHeaderRow/SeqCodeEdit") as LineEdit
@onready var _title_edit: LineEdit = get_node(ED_VB + "BeatHeaderRow/CustomTitleEdit") as LineEdit
@onready var _coord_badge: Label = get_node(ED_VB + "BeatHeaderRow/CoordBadge") as Label
@onready var _jump_btn: Button = get_node(ED_VB + "BeatHeaderRow/JumpTableBtn") as Button
@onready var _tags_badge: Label = get_node(ED_VB + "TagsBadge") as Label
@onready var _fmt_toolbar: HFlowContainer = get_node(ED_VB + "FountainToolbar") as HFlowContainer
@onready var _fmt_scene_btn: Button = get_node(FMT_TB + "FmtSceneBtn") as Button
@onready var _fmt_action_btn: Button = get_node(FMT_TB + "FmtActionBtn") as Button
@onready var _fmt_char_btn: Button = get_node(FMT_TB + "FmtCharBtn") as Button
@onready var _fmt_paren_btn: Button = get_node(FMT_TB + "FmtParenBtn") as Button
@onready var _fmt_dialogue_btn: Button = get_node(FMT_TB + "FmtDialogueBtn") as Button
@onready var _new_beat_btn: Button = get_node(FMT_TB + "NewBeatBtn") as Button
@onready var _fmt_trans_btn: Button = get_node(FMT_TB + "FmtTransBtn") as Button
@onready var _fmt_note_btn: Button = get_node(FMT_TB + "FmtNoteBtn") as Button
@onready var _ai_draft_btn: Button = get_node(FMT_TB + "AiDraftBtn") as Button
@onready var _ai_draft_mode_opt: OptionButton = (
	get_node(FMT_TB + "AiDraftModeOption") as OptionButton
)
@onready var _ai_steer_toggle_btn: Button = get_node(FMT_TB + "AiSteerToggleBtn") as Button
@onready var _sync_to_bible_btn: Button = get_node(FMT_TB + "SyncToBibleBtn") as Button
@onready var _ai_steering_drawer: PanelContainer = (
	get_node(ED_VB + "AiSteeringDrawer") as PanelContainer
)
@onready var _steering_note_lbl: Label = (
	get_node(ST_VB + "SteeringHeaderRow/SteeringNoteLabel") as Label
)
@onready var _refresh_prompt_btn: Button = (
	get_node(ST_VB + "SteeringHeaderRow/RefreshPromptBtn") as Button
)
@onready var _copy_prompt_btn: Button = (
	get_node(ST_VB + "SteeringHeaderRow/CopyPromptBtn") as Button
)
@onready var _send_edited_prompt_btn: Button = (
	get_node(ST_VB + "SteeringHeaderRow/SendEditedPromptBtn") as Button
)
@onready var _steering_note_edit: LineEdit = get_node(ST_VB + "SteeringNoteEdit") as LineEdit
@onready var _prompt_preview_lbl: Label = get_node(ST_VB + "PromptPreviewLabel") as Label
@onready var _prompt_preview_edit: TextEdit = get_node(ST_VB + "PromptPreviewEdit") as TextEdit
@onready var _editor_find_bar: PanelContainer = (
	get_node(ED_VB + "EditorFindBar") as PanelContainer
)
@onready var _find_query_edit: LineEdit = (
	get_node(FB_VB + "FindRow/FindQueryEdit") as LineEdit
)
@onready var _find_match_count_lbl: Label = (
	get_node(FB_VB + "FindRow/FindMatchCountLabel") as Label
)
@onready var _find_prev_btn: Button = get_node(FB_VB + "FindRow/FindPrevBtn") as Button
@onready var _find_next_btn: Button = get_node(FB_VB + "FindRow/FindNextBtn") as Button
@onready var _find_case_btn: Button = get_node(FB_VB + "FindRow/FindCaseBtn") as Button
@onready var _find_close_btn: Button = get_node(FB_VB + "FindRow/FindCloseBtn") as Button
@onready var _find_replace_edit: LineEdit = (
	get_node(FB_VB + "ReplaceRow/FindReplaceEdit") as LineEdit
)
@onready var _find_replace_btn: Button = (
	get_node(FB_VB + "ReplaceRow/FindReplaceBtn") as Button
)
@onready var _find_replace_all_btn: Button = (
	get_node(FB_VB + "ReplaceRow/FindReplaceAllBtn") as Button
)
@onready var _script_edit: CodeEdit = get_node(ED_VB + "ScriptEdit") as CodeEdit
@onready var _status_lbl: Label = get_node(ED_VB + "StatusRow/StatusLabel") as Label
@onready var _open_settings_btn: Button = get_node(ED_VB + "StatusRow/OpenSettingsBtn") as Button
@onready var _recover_dividers_btn: Button = (
	get_node(ED_VB + "StatusRow/RecoverDividersBtn") as Button
)
@onready var _preview_panel: PanelContainer = $RootVBox/MainSplit/EditorPreviewSplit/PreviewPanel
@onready var _preview_title_lbl: Label = get_node(PV_HDR + "PreviewTitleLabel") as Label
@onready var _mode_beat_btn: Button = get_node(PV_HDR + "ModeBeatBtn") as Button
@onready var _mode_full_btn: Button = get_node(PV_HDR + "ModeFullBtn") as Button
@onready var _preview_rich: RichTextLabel = get_node(PV_VB + "PreviewRich") as RichTextLabel
@onready var _renumber_dialog: ConfirmationDialog = $RenumberConfirmDialog
@onready var _export_dialog: FileDialog = $ExportFileDialog
@onready var _import_dialog: FileDialog = $ImportFileDialog
@onready var _import_mode_dialog: ConfirmationDialog = $ImportModeDialog
@onready var _pdf_export_dialog: ConfirmationDialog = $PdfExportDialog
@onready var _pdf_title_page_chk: CheckBox = $PdfExportDialog/PdfOptionsVBox/PdfTitlePageChk
@onready var _pdf_scene_nums_chk: CheckBox = $PdfExportDialog/PdfOptionsVBox/PdfSceneNumbersChk
@onready var _pdf_notes_chk: CheckBox = $PdfExportDialog/PdfOptionsVBox/PdfNotesChk
@onready var _pdf_headings_chk: CheckBox = $PdfExportDialog/PdfOptionsVBox/PdfHeadingsChk

## Disables frame loops, validates node refs, wires signals, and loads the active project.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()
	_setup_timers()
	var editor_vbox: Node = _script_edit.get_parent()
	_diag_panel = DiagnosticsPanelCls.create_in(editor_vbox, "fountain")
	editor_vbox.move_child(_diag_panel, _script_edit.get_index() + 1)
	_diag_panel.visible = false
	_diag_panel.strip_fences_requested.connect(_on_strip_fences_pressed)
	_diag_panel.fix_with_ai_requested.connect(_on_fix_fountain_with_ai_pressed)
	_review_dialog = PostGenReviewDialogCls.new()
	add_child(_review_dialog)
	_review_dialog.sync_confirmed.connect(_on_review_sync_confirmed)
	_export_validation_dialog = ExportValidationDialogCls.new()
	add_child(_export_validation_dialog)
	_export_validation_dialog.confirmed.connect(_on_export_validation_confirmed)
	_export_validation_dialog.canceled.connect(_on_export_validation_canceled)
	_configure_script_edit()
	_connect_ui_signals()
	_bind_event_signals(true)
	_preview_panel.visible = _preview_toggle_btn.button_pressed
	_outline_panel.visible = _outline_toggle_btn.button_pressed
	_apply_editor_font_size()
	_apply_localization()
	_reload_project(DataStore.active_project_id, true)
	call_deferred(&"_update_editor_column_margins")
## Reconnects global [Events] signals when reparented between TabContainer and split dock.
func _enter_tree() -> void:
	if _script_edit != null:
		_bind_event_signals(true)
## Flushes pending edits before application window shutdown.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_flush_all_dirty()
## Flushes pending edits (when not reparenting), stops timers, and disconnects global signals.
func _exit_tree() -> void:
	if not _reparenting:
		_flush_all_dirty()
	_stop_all_timers()
	_bind_event_signals(false)
## Marks transient reparenting so toggling split view preserves unsaved edits cleanly.
func set_reparenting(active: bool) -> void:
	_reparenting = active
## Adapts minimum widths and auto-collapses PreviewPanel when docked in split view.
func set_split_mode(enabled: bool) -> void:
	if _split_mode_active == enabled:
		return
	_split_mode_active = enabled
	if enabled:
		_pre_split_preview_visible = _preview_toggle_btn.button_pressed
		if _preview_toggle_btn.button_pressed:
			_preview_toggle_btn.button_pressed = false
		_outline_panel.custom_minimum_size.x = 160.0
		_editor_panel.custom_minimum_size.x = 280.0
		_preview_panel.custom_minimum_size.x = 200.0
		_scope_opt.custom_minimum_size.x = 150.0
	else:
		_outline_panel.custom_minimum_size.x = 240.0
		_editor_panel.custom_minimum_size.x = 360.0
		_preview_panel.custom_minimum_size.x = 280.0
		_scope_opt.custom_minimum_size.x = 200.0
		if _preview_toggle_btn.button_pressed != _pre_split_preview_visible:
			_preview_toggle_btn.button_pressed = _pre_split_preview_visible
	call_deferred(&"_update_editor_column_margins")


## Centers the screenplay editor column at max width `EDITOR_MAX_COLUMN_WIDTH` (~820px).
func _update_editor_column_margins() -> void:
	if _editor_center_margin == null:
		return
	var avail_w: float = _editor_center_margin.size.x
	var side_pad: int = maxi(0, int(floor((avail_w - EDITOR_MAX_COLUMN_WIDTH) * 0.5)))
	_editor_center_margin.add_theme_constant_override(&"margin_left", side_pad)
	_editor_center_margin.add_theme_constant_override(&"margin_right", side_pad)
func _setup_timers() -> void:
	_preview_debounce_timer = _make_timer(PREVIEW_DEBOUNCE_SEC, _on_preview_debounce_timeout)
	_search_debounce_timer = _make_timer(SEARCH_DEBOUNCE_SEC, _on_search_debounce_timeout)
	_steering_debounce_timer = _make_timer(
		STEERING_DEBOUNCE_SEC, _on_steering_debounce_timeout
	)
	_ai_flush_timer = _make_timer(AI_FLUSH_INTERVAL_SEC, _flush_pending_ai_tokens)
	_autocomplete_debounce_timer = _make_timer(
		AUTOCOMPLETE_DEBOUNCE_SEC, _on_autocomplete_debounce_timeout
	)
	_caret_beat_debounce_timer = _make_timer(
		CARET_BEAT_DEBOUNCE_SEC, _on_caret_beat_debounce_timeout
	)
func _make_timer(wait_sec: float, cb: Callable) -> Timer:
	var t: Timer = Timer.new()
	t.one_shot = true
	t.wait_time = wait_sec
	t.timeout.connect(cb)
	add_child(t)
	return t
func _stop_all_timers() -> void:
	var timers: Array[Timer] = [
		_preview_debounce_timer, _search_debounce_timer,
		_steering_debounce_timer, _ai_flush_timer, _autocomplete_debounce_timer,
		_caret_beat_debounce_timer
	]
	for t: Timer in timers:
		if t != null:
			t.stop()

## Handles centralized InputMap actions dispatched from [MainController].
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	match action_name:
		&"save": _handle_save_shortcut()
		&"find": handled = _handle_find_shortcut()
		&"new_item": handled = _handle_new_item_shortcut()
		&"find_navigator": handled = _focus_navigator_search(true)
		&"cancel_or_clear": handled = _handle_editor_escape(false)
		&"export": _export_script("fountain")
		&"beat_prev": _step_beat(-1)
		&"beat_next": _step_beat(1)
		&"toggle_preview":
			_preview_toggle_btn.button_pressed = not _preview_toggle_btn.button_pressed
		&"zoom_in": _set_editor_font_size(DataStore.editor_font_size + FONT_SIZE_STEP)
		&"zoom_out": _set_editor_font_size(DataStore.editor_font_size - FONT_SIZE_STEP)
		&"zoom_reset": _set_editor_font_size(DataStore.EDITOR_FONT_DEFAULT)
		_: handled = _handle_format_shortcut(action_name)
	return handled


## Creates a new beat when an active project with at least one valid chapter is loaded.
func _handle_new_item_shortcut() -> bool:
	if DataStore.active_project_id.is_empty() or _project.is_empty():
		return false
	var chapters_var: Variant = _project.get("chapters")
	if not (chapters_var is Array):
		return false
	var has_chapter: bool = false
	for ch_var: Variant in (chapters_var as Array):
		if ch_var is Dictionary:
			has_chapter = true
			break
	if not has_chapter:
		return false
	_on_new_beat_pressed()
	return true

## Applies direct Fountain toolbar format actions dispatched from [MainController].
func _handle_format_shortcut(action_name: StringName) -> bool:
	var handled: bool = true
	match action_name:
		&"fmt_scene": _apply_line_format(FMT_SCENE)
		&"fmt_action": _apply_line_format(FMT_ACTION)
		&"fmt_character": _apply_line_format(FMT_CHARACTER)
		&"fmt_paren": _apply_line_format(FMT_PAREN)
		&"fmt_dialogue": _apply_line_format(FMT_DIALOGUE)
		&"fmt_transition": _apply_line_format(FMT_TRANSITION)
		&"fmt_note": _insert_fountain_note()
		_: handled = false
	return handled

## Flushes all dirty screenplay fields and clarifies local editor undo vs project history undo.
func _handle_save_shortcut() -> void:
	var saved_any: bool = _flush_all_dirty()
	if _continuous_mode and _continuous_divider_error:
		return
	if _script_edit.has_focus():
		_set_status(ShortcutHelperCls.format_shortcut(Loc.t("script_saved_editor_hint")), false)
	elif not saved_any:
		_set_status(Loc.t("script_saved_clean"), false)

## Updates persisted editor font size within DataStore bounds and reports status.
func _set_editor_font_size(target_size: int) -> void:
	var clamped: int = clampi(
		target_size, DataStore.EDITOR_FONT_MIN, DataStore.EDITOR_FONT_MAX
	)
	DataStore.set_editor_font_size(clamped)
	_apply_editor_font_size()
	_set_status(Loc.t("script_font_size_fmt") % DataStore.editor_font_size, false)

## Asserts mandatory @onready UI node references are valid.
func _verify_invariants() -> void:
	assert(_outline_toggle_btn != null and _scope_opt != null and _renumber_btn != null)
	assert(_preview_toggle_btn != null and _export_menu_btn != null and _search_edit != null)
	assert(_single_mode_btn != null and _continuous_mode_btn != null and _recover_dividers_btn != null)
	assert(_beat_list != null and _prev_btn != null and _next_btn != null and _empty_hint != null)
	assert(_seq_edit != null and _title_edit != null and _coord_badge != null)
	assert(_outline_new_beat_btn != null and _new_beat_btn != null and _editor_center_margin != null)
	assert(_title_credits_scroll != null and _inline_tp_title_edit != null)
	assert(_inline_tp_screenplay_edit != null and _inline_tp_story_edit != null)
	assert(_inline_tp_based_on_edit != null and _inline_tp_notes_edit != null)
	assert(_inline_tp_source_edit != null and _inline_tp_copyright_edit != null)
	assert(_pdf_export_dialog != null and _jump_btn != null and _tags_badge != null)
	assert(_ai_draft_btn != null and _script_edit != null and _status_lbl != null)
	assert(_editor_find_bar != null and _find_query_edit != null and _find_match_count_lbl != null)
	assert(_find_prev_btn != null and _find_next_btn != null and _find_case_btn != null)
	assert(_find_close_btn != null and _find_replace_edit != null)
	assert(_find_replace_btn != null and _find_replace_all_btn != null)
	assert(_copy_prompt_btn != null and _sync_to_bible_btn != null)
	assert(_open_settings_btn != null and _preview_panel != null and _mode_beat_btn != null)
	assert(_mode_full_btn != null and _preview_rich != null)
	assert(_renumber_dialog != null and _export_dialog != null)
	assert(_import_btn != null and _page_count_badge != null)
	assert(_import_dialog != null and _import_mode_dialog != null)

## Connects local UI widget signals to private handlers.
func _connect_ui_signals() -> void:
	_outline_toggle_btn.toggled.connect(_on_outline_toggled)
	_editor_center_margin.resized.connect(_update_editor_column_margins)
	_scope_opt.item_selected.connect(_on_scope_selected)
	ThemeBuilder.bind_option_tooltip(_scope_opt)
	_renumber_btn.pressed.connect(_on_renumber_pressed)
	_preview_toggle_btn.toggled.connect(_on_preview_toggled)
	_single_mode_btn.pressed.connect(func() -> void: _set_editor_mode(false))
	_continuous_mode_btn.pressed.connect(func() -> void: _set_editor_mode(true))
	_recover_dividers_btn.pressed.connect(_on_recover_dividers_pressed)
	_history_undo_btn.pressed.connect(func() -> void: DataStore.undo_project())
	visibility_changed.connect(_on_visibility_changed)
	_import_btn.pressed.connect(_on_import_pressed)
	_export_menu_btn.focus_mode = Control.FOCUS_ALL
	_export_menu_btn.get_popup().id_pressed.connect(_on_export_menu_selected)
	_export_dialog.file_selected.connect(_on_export_file_selected)
	_export_dialog.canceled.connect(_on_export_dialog_canceled)
	_import_dialog.file_selected.connect(_on_import_file_selected)
	_import_dialog.canceled.connect(_on_import_dialog_canceled)
	_import_mode_dialog.confirmed.connect(_on_import_mode_confirmed)
	_import_append_btn = _import_mode_dialog.add_button("", false, "append_current")
	_import_update_btn = _import_mode_dialog.add_button("", false, "update_matching")
	_import_mode_dialog.custom_action.connect(_on_import_mode_custom_action)
	_search_edit.text_changed.connect(_on_search_changed)
	_search_edit.text_submitted.connect(_on_search_submitted)
	_outline_new_beat_btn.pressed.connect(_on_new_beat_pressed)
	_beat_list.item_selected.connect(_on_beat_selected)
	_beat_list.item_activated.connect(_on_beat_activated)
	_prev_btn.pressed.connect(func() -> void: _step_beat(-1))
	_next_btn.pressed.connect(func() -> void: _step_beat(1))
	_seq_edit.text_changed.connect(func(_t: String) -> void: _mark_dirty(0))
	_seq_edit.focus_exited.connect(_commit_seq_edit)
	_seq_edit.text_submitted.connect(func(_t: String) -> void: _commit_seq_edit())
	_title_edit.text_changed.connect(func(_t: String) -> void: _mark_dirty(1))
	_title_edit.focus_exited.connect(_commit_title_edit)
	_title_edit.text_submitted.connect(func(_t: String) -> void: _commit_title_edit())
	_jump_btn.pressed.connect(_on_jump_to_table_pressed)
	for tp_le: LineEdit in _get_inline_title_line_edits():
		tp_le.text_changed.connect(func(_t: String) -> void: _mark_title_page_dirty())
		tp_le.focus_exited.connect(_commit_inline_title_page)
		tp_le.text_submitted.connect(func(_t: String) -> void: _commit_inline_title_page())
	_inline_tp_notes_edit.text_changed.connect(_mark_title_page_dirty)
	_inline_tp_notes_edit.focus_exited.connect(_commit_inline_title_page)
	TextEditFocusHelperCls.install_tab_traversal(_inline_tp_notes_edit)
	_script_edit.text_changed.connect(_on_script_text_changed)
	_script_edit.caret_changed.connect(_on_script_caret_changed)
	_script_edit.focus_exited.connect(_commit_script_edit)
	_script_edit.gui_input.connect(_on_script_gui_input)
	_script_edit.code_completion_requested.connect(_on_code_completion_requested)
	_find_query_edit.text_changed.connect(_on_find_query_changed)
	_find_query_edit.text_submitted.connect(func(_t: String) -> void: _step_editor_find_match(1))
	_find_query_edit.gui_input.connect(_on_find_query_gui_input)
	_find_prev_btn.pressed.connect(func() -> void: _step_editor_find_match(-1))
	_find_next_btn.pressed.connect(func() -> void: _step_editor_find_match(1))
	_find_case_btn.toggled.connect(_on_find_case_toggled)
	_find_close_btn.pressed.connect(func() -> void: _close_editor_find_bar(true))
	_find_replace_edit.text_submitted.connect(
		func(_t: String) -> void: _replace_current_editor_match()
	)
	_find_replace_edit.gui_input.connect(_on_find_replace_gui_input)
	_find_replace_btn.pressed.connect(_replace_current_editor_match)
	_find_replace_all_btn.pressed.connect(_replace_all_editor_matches)
	_fmt_scene_btn.pressed.connect(func() -> void: _apply_line_format(FMT_SCENE))
	_fmt_action_btn.pressed.connect(func() -> void: _apply_line_format(FMT_ACTION))
	_fmt_char_btn.pressed.connect(func() -> void: _apply_line_format(FMT_CHARACTER))
	_fmt_paren_btn.pressed.connect(func() -> void: _apply_line_format(FMT_PAREN))
	_fmt_dialogue_btn.pressed.connect(func() -> void: _apply_line_format(FMT_DIALOGUE))
	_new_beat_btn.pressed.connect(_on_new_beat_pressed)
	_fmt_trans_btn.pressed.connect(func() -> void: _apply_line_format(FMT_TRANSITION))
	_fmt_note_btn.pressed.connect(_insert_fountain_note)
	_ai_draft_btn.pressed.connect(_on_ai_draft_pressed)
	_ai_draft_mode_opt.item_selected.connect(_on_ai_draft_mode_selected)
	ThemeBuilder.bind_option_tooltip(_ai_draft_mode_opt)
	_ai_steer_toggle_btn.toggled.connect(_on_ai_steer_toggled)
	_sync_to_bible_btn.pressed.connect(_on_sync_to_bible_pressed)
	_steering_note_edit.text_changed.connect(_on_steering_note_changed)
	_steering_note_edit.text_submitted.connect(_on_steering_note_submitted)
	_refresh_prompt_btn.pressed.connect(_on_refresh_prompt_pressed)
	_copy_prompt_btn.pressed.connect(_on_copy_prompt_pressed)
	_send_edited_prompt_btn.pressed.connect(_on_send_edited_prompt_pressed)
	_prompt_preview_edit.text_changed.connect(_on_prompt_preview_changed)
	TextEditFocusHelperCls.install_tab_traversal(_prompt_preview_edit)
	_open_settings_btn.pressed.connect(
		func() -> void: Events.switch_main_tab.emit(MainController.TAB_SETTINGS)
	)
	_mode_beat_btn.pressed.connect(func() -> void: _set_preview_mode(false))
	_mode_full_btn.pressed.connect(func() -> void: _set_preview_mode(true))
	_preview_rich.meta_clicked.connect(_on_preview_meta_clicked)
	_renumber_dialog.confirmed.connect(_on_renumber_confirmed)
	_renumber_all_btn = _renumber_dialog.add_button("", false, "renumber_all")
	_renumber_dialog.custom_action.connect(_on_renumber_custom_action)
	_pdf_export_dialog.confirmed.connect(_on_pdf_export_confirmed)

## Connects or disconnects all global [Events] signals symmetrically.
func _bind_event_signals(do_connect: bool) -> void:
	for pair: Array in [
		[Events.project_opened, _on_project_opened],
		[Events.project_structure_changed, _on_project_structure_changed],
		[Events.active_chapter_changed, _on_active_chapter_changed],
		[Events.open_beat_in_script, _on_open_beat_in_script],
		[Events.history_changed, _on_history_changed],
		[Events.flush_pending_edits_requested, _on_flush_pending_edits_requested],
		[Events.provider_changed, _on_provider_changed],
		[Events.language_changed, _on_language_changed],
		[Events.ui_scale_changed, _on_ui_scale_changed],
		[Events.thinking_started, _on_thinking_started],
		[Events.token_received, _on_token_received],
		[Events.generation_truncated, _on_generation_truncated],
		[Events.generation_finished, _on_generation_finished],
		[Events.generation_cancelled, _on_generation_cancelled],
		[Events.generation_error, _on_generation_error]
	]:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if do_connect and not sig.is_connected(cb):
			sig.connect(cb)
		elif not do_connect and sig.is_connected(cb):
			sig.disconnect(cb)

## Returns localized string for `key`, falling back to EN/RU literal if key is not yet in Loc.
func _loc_or(key: String, fallback_en: String, fallback_ru: String) -> String:
	var val: String = Loc.t(key)
	if val != key:
		return val
	return fallback_ru if DataStore.language == "ru" else fallback_en


## Populates the consolidated 2-click `Export ▾` popup menu with all formats + Game Engines.
func _populate_export_menu() -> void:
	var popup: PopupMenu = _export_menu_btn.get_popup()
	popup.clear()
	var is_ru: bool = DataStore.language == "ru"
	popup.add_item(
		_loc_or("script_export_menu_pdf", "PDF Screenplay (.pdf)", "Сценарий PDF (.pdf)"),
		EXPORT_MENU_PDF
	)
	popup.add_item(
		_loc_or("script_export_menu_html", "HTML Printable (.html)", "HTML для печати (.html)"),
		EXPORT_MENU_HTML
	)
	popup.add_item(
		_loc_or("script_export_menu_fountain", "Fountain (.fountain)", "Fountain (.fountain)"),
		EXPORT_MENU_FOUNTAIN
	)
	popup.add_item(
		_loc_or("script_export_menu_fdx", "Final Draft (.fdx)", "Final Draft (.fdx)"),
		EXPORT_MENU_FDX
	)
	popup.add_item(
		_loc_or("script_export_menu_md", "Markdown (.md)", "Markdown (.md)"),
		EXPORT_MENU_MD
	)
	popup.add_item(
		_loc_or("script_export_menu_json", "JSON (.json)", "JSON (.json)"),
		EXPORT_MENU_JSON
	)
	popup.add_item(
		_loc_or("script_export_menu_csv", "CSV (.csv)", "CSV (.csv)"),
		EXPORT_MENU_CSV
	)
	popup.add_separator(
		_loc_or("script_export_engines_sep", "Game Engines", "Игровые движки")
	)
	var eng_labels: Dictionary = {
		"ink": ["Ink (.ink)", "Ink (.ink)"],
		"yarn": ["Yarn Spinner (.yarn)", "Yarn Spinner (.yarn)"],
		"twee": ["Twine (.twee)", "Twine (.twee)"],
		"articy": ["articy:draft (.articy.json)", "articy:draft (.articy.json)"],
		"json": ["Narrative JSON (.json)", "Нарративный JSON (.json)"]
	}
	for i: int in range(ENGINE_EXPORT_ORDER.size()):
		var fid: String = ENGINE_EXPORT_ORDER[i]
		var pair: Array = eng_labels[fid]
		popup.add_item(str(pair[1] if is_ru else pair[0]), EXPORT_MENU_ENGINE_BASE + i)


## Updates all static labels and button text to match the active EN/RU language.
func _apply_localization(rebuild_list: bool = true) -> void:
	_locale_refresh_count += 1
	_outline_toggle_btn.text = _loc_or("script_navigator_toggle_btn", "Navigator", "Навигатор")
	_scope_lbl.text = Loc.t("chapter_lbl")
	_renumber_btn.text = Loc.t("script_renumber_btn")
	_preview_toggle_btn.text = Loc.t("script_preview_btn")
	_single_mode_btn.text = Loc.t("script_mode_single_btn")
	_continuous_mode_btn.text = Loc.t("script_mode_continuous_btn")
	_recover_dividers_btn.text = Loc.t("script_continuous_recover_btn")
	_history_undo_btn.text = Loc.t("history_undo_action_btn")
	_history_undo_btn.tooltip_text = Loc.t("history_undo_action_tip")
	_import_btn.text = Loc.t("script_import_btn")
	_export_menu_btn.text = _loc_or("script_export_menu_btn", "Export ▾", "Экспорт ▾")
	_populate_export_menu()
	var new_beat_lbl: String = _loc_or("script_new_beat_btn", "+ New Beat", "+ Новый бит")
	_outline_new_beat_btn.text = new_beat_lbl
	_new_beat_btn.text = new_beat_lbl
	_title_credits_hdr.text = _loc_or(
		"script_title_credits_item", "Title & Credits", "Титульный лист и авторы"
	)
	_title_credits_hint.text = _loc_or(
		"script_title_credits_hint",
		"Saved with the project and emitted in Fountain, Final Draft, Printable HTML, and PDF exports.",
		"Сохраняется в проекте и попадает в экспорт Fountain, Final Draft, HTML и PDF."
	)
	_inline_tp_title_lbl.text = Loc.t("script_tp_title_lbl")
	_inline_tp_credit_lbl.text = Loc.t("script_credit_lbl")
	_inline_tp_credit_edit.placeholder_text = Loc.t("script_credit_ph")
	_inline_tp_author_lbl.text = Loc.t("script_author_lbl")
	_inline_tp_author_edit.placeholder_text = Loc.t("script_author_ph")
	_inline_tp_screenplay_lbl.text = _loc_or(
		"script_tp_screenplay_lbl", "Screenplay by:", "Сценарий:"
	)
	_inline_tp_story_lbl.text = _loc_or("script_tp_story_lbl", "Story by:", "Сюжет:")
	_inline_tp_based_on_lbl.text = _loc_or("script_tp_based_on_lbl", "Based on:", "По мотивам:")
	_inline_tp_source_lbl.text = Loc.t("script_tp_source_lbl")
	_inline_tp_date_lbl.text = Loc.t("script_tp_date_lbl")
	_inline_tp_contact_lbl.text = Loc.t("script_tp_contact_lbl")
	_inline_tp_copyright_lbl.text = Loc.t("script_tp_copyright_lbl")
	_inline_tp_notes_lbl.text = Loc.t("script_tp_notes_lbl")
	_import_dialog.title = Loc.t("script_import_dialog_title")
	_import_mode_dialog.title = Loc.t("script_import_mode_title")
	_import_mode_dialog.ok_button_text = Loc.t("script_import_new_ch_btn")
	if _import_append_btn != null:
		_import_append_btn.text = Loc.t("script_import_append_btn")
	if _import_update_btn != null:
		_import_update_btn.text = Loc.t("script_import_update_btn")
	_search_edit.placeholder_text = Loc.t("script_search_ph")
	_prev_btn.text = Loc.t("script_prev_btn")
	_next_btn.text = Loc.t("script_next_btn")
	_open_settings_btn.text = Loc.t("open_ai_settings_btn")
	_empty_hint.text = Loc.t("script_empty_hint")
	_title_edit.placeholder_text = Loc.t("script_custom_title_ph")
	_jump_btn.text = Loc.t("script_jump_table_btn")
	_ai_draft_btn.text = (
		Loc.t("script_stop_ai_btn") if _ai_draft_active else Loc.t("script_ai_draft_btn")
	)
	_ai_steer_toggle_btn.text = Loc.t("script_ai_steer_btn")
	_sync_to_bible_btn.text = Loc.t("postgen_manual_sync_btn")
	_sync_to_bible_btn.tooltip_text = Loc.t("postgen_manual_sync_script_tip")
	_steering_note_lbl.text = Loc.t("script_ai_steer_note_lbl")
	_steering_note_edit.placeholder_text = Loc.t("script_ai_steer_note_ph")
	_prompt_preview_lbl.text = Loc.t("script_ai_prompt_preview_lbl")
	_refresh_prompt_btn.text = Loc.t("script_ai_refresh_prompt_btn")
	_copy_prompt_btn.text = Loc.t("copy_prompt_btn")
	_sync_offline_ui()
	_populate_draft_mode_options()
	_preview_title_lbl.text = Loc.t("script_preview_btn")
	_mode_beat_btn.text = Loc.t("script_current_beat_btn")
	_mode_full_btn.text = Loc.t("script_full_script_btn")
	_outline_hdr.text = Loc.t("script_seq_navigator_hdr")
	_pdf_export_dialog.title = Loc.t("script_pdf_dialog_title")
	_pdf_export_dialog.ok_button_text = Loc.t("script_pdf_confirm_btn")
	_pdf_title_page_chk.text = Loc.t("script_pdf_opt_title_page")
	_pdf_scene_nums_chk.text = Loc.t("script_pdf_opt_scene_numbers")
	_pdf_notes_chk.text = Loc.t("script_pdf_opt_notes")
	_pdf_headings_chk.text = Loc.t("script_pdf_opt_headings")
	_renumber_dialog.title = Loc.t("script_renumber_btn")
	_renumber_dialog.dialog_text = Loc.t("script_confirm_renumber")
	_renumber_dialog.ok_button_text = Loc.t("script_renumber_chapter_btn")
	if _renumber_all_btn != null:
		_renumber_all_btn.text = Loc.t("script_renumber_all_btn")
	_diag_panel.apply_localization()
	_find_query_edit.placeholder_text = Loc.t("script_find_ph")
	_find_replace_edit.placeholder_text = Loc.t("script_find_replace_ph")
	_find_prev_btn.tooltip_text = Loc.t("script_find_prev_tip")
	_find_next_btn.tooltip_text = Loc.t("script_find_next_tip")
	_find_case_btn.tooltip_text = Loc.t("script_find_case_tip")
	_find_close_btn.tooltip_text = Loc.t("script_find_close_tip")
	_find_replace_btn.text = Loc.t("script_find_replace_btn")
	_find_replace_all_btn.text = Loc.t("script_find_replace_all_btn")
	_update_editor_find_count_label()
	_script_edit.placeholder_text = ShortcutHelperCls.format_shortcut(Loc.t("script_editor_ph"))
	_apply_shortcut_tooltips()
	if rebuild_list:
		_populate_scope_options()
		_rebuild_beat_list(true)
	_refresh_preview(false)
	_refresh_page_estimate()


## Applies localized platform-aware shortcut tooltips to Fountain toolbar and navigation buttons.
func _apply_shortcut_tooltips() -> void:
	for pair: Array in [
		[_fmt_scene_btn, "{mod}+Alt+1"], [_fmt_action_btn, "{mod}+Alt+2"],
		[_fmt_char_btn, "{mod}+Alt+3"], [_fmt_paren_btn, "{mod}+Alt+4"],
		[_fmt_dialogue_btn, "{mod}+Alt+5"], [_fmt_trans_btn, "{mod}+Alt+6"],
		[_fmt_note_btn, "{mod}+Shift+N"], [_preview_toggle_btn, "{mod}+Shift+P"],
		[_prev_btn, "Alt+Up"], [_next_btn, "Alt+Down"]
	]:
		var btn: Button = pair[0]
		btn.tooltip_text = ShortcutHelperCls.format_shortcut(str(pair[1]))

## Loads `project_id` from [DataStore] and rebuilds scope options, navigator, and editor state.
func _reload_project(
	project_id: String, reset_scope: bool, preserve_dirty: bool = false
) -> void:
	_reload_count += 1
	_stop_all_timers()
	_invalidate_page_estimate_cache()
	_invalidate_full_preview_cache()
	_invalidate_beat_draft_payload_cache()
	_autocomplete_delta_dirty = false
	_ai_pending_tokens_buf.clear()
	_ai_editor_initialized = false
	_clear_continuous_divider_error()
	_continuous_last_valid_text = ""
	if project_id.is_empty():
		_project = {}
		_current_beat = {}
		_title_page_selected = false
		_filtered_beats.clear()
		if _autocomplete != null:
			_autocomplete.call(&"invalidate_base_cache")
		_sync_inline_title_page_from_project()
		_populate_scope_options()
		_rebuild_beat_list(false)
		_set_editor_enabled(false)
		_refresh_preview(false)
		_refresh_page_estimate()
		return
	var loaded: Dictionary = DataStore.load_project(project_id)
	_project = loaded
	if reset_scope:
		_scope_chapter_id = ""
		_title_page_selected = false
	elif not _scope_chapter_id.is_empty():
		if ProjectSchemaCls.find_chapter_index(_project, _scope_chapter_id) < 0:
			_scope_chapter_id = ""
	_sync_inline_title_page_from_project(preserve_dirty)
	_populate_scope_options()
	if _autocomplete != null:
		_autocomplete.call(&"invalidate_base_cache")
	_rebuild_beat_list(true, true, preserve_dirty)
	if _autocomplete != null and not bool(_autocomplete.call(&"is_base_initialized")):
		_refresh_autocomplete_index()
	_refresh_page_estimate()
	_history_undo_btn.disabled = not DataStore.history.can_undo()

## Populates the chapter scope dropdown with `All Chapters` followed by each project chapter.
func _populate_scope_options() -> void:
	_invalidate_page_estimate_cache()
	_invalidate_full_preview_cache()
	_scope_opt.clear()
	_scope_opt.add_item(Loc.t("script_all_chapters"))
	_scope_opt.set_item_metadata(0, "")
	var selected_idx: int = 0
	var chapters_var: Variant = _project.get("chapters")
	if chapters_var is Array:
		var chapters: Array = chapters_var
		for ch_var: Variant in chapters:
			if not (ch_var is Dictionary):
				continue
			var ch: Dictionary = ch_var
			var ch_id: String = str(ch.get("id", ""))
			var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
			var ch_title: String = str(ch.get("title", Loc.t("chapter_num_fmt") % ch_num))
			var item_idx: int = _scope_opt.item_count
			_scope_opt.add_item(Loc.t("script_scope_ch_fmt") % [ch_num, ch_title])
			_scope_opt.set_item_metadata(item_idx, ch_id)
			if ch_id == _scope_chapter_id:
				selected_idx = item_idx
	_scope_opt.select(selected_idx)
	ThemeBuilder.sync_option_tooltip(_scope_opt)

## Filters beats by chapter scope and search query, pins Title & Credits at index 0, keeps selection.
func _rebuild_beat_list(
	preserve_selection: bool,
	force_reload_current: bool = false,
	preserve_dirty: bool = false,
	defer_load: bool = false
) -> void:
	var prev_key: String = _get_beat_key(_current_beat) if preserve_selection else ""
	var was_title_sel: bool = _title_page_selected and preserve_selection
	_filtered_beats.clear()
	_beat_list.clear()
	if _project.is_empty():
		_current_beat = {}
		_title_page_selected = false
		_set_editor_enabled(false)
		_refresh_preview()
		return
	_beat_list.add_item(
		_loc_or("script_title_credits_item", "Title & Credits", "Титульный лист и авторы")
	)
	var query: String = _search_edit.text.strip_edges().to_lower()
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		_project, _scope_chapter_id
	)
	var beat_scripts: Dictionary = _get_beat_scripts_dict()
	var restore_idx: int = -1
	for beat: Dictionary in beats:
		var b_key: String = _get_beat_key(beat)
		var label: String = _format_outline_item(beat)
		if not query.is_empty() and not _beat_matches_query(beat, beat_scripts, query, label):
			continue
		var idx: int = _filtered_beats.size()
		_filtered_beats.append(beat)
		_beat_list.add_item(label)
		if not prev_key.is_empty() and b_key == prev_key:
			restore_idx = idx
	if was_title_sel:
		_beat_list.select(TITLE_ITEM_INDEX)
		_show_title_page_inline(preserve_dirty)
		return
	if _filtered_beats.is_empty():
		_current_beat = {}
		_title_page_selected = false
		_set_editor_enabled(false)
		_refresh_preview()
		return
	if defer_load:
		return
	var target_idx: int = restore_idx if restore_idx >= 0 else 0
	_beat_list.select(target_idx + BEAT_LIST_OFFSET)
	if preserve_selection and not force_reload_current and restore_idx >= 0:
		_title_page_selected = false
		_set_editor_enabled(true)
		return
	var keep_dirty: bool = preserve_dirty and preserve_selection and restore_idx >= 0
	_title_page_selected = false
	if _continuous_mode:
		_load_continuous_buffer(_get_beat_key(_filtered_beats[target_idx]), keep_dirty)
	else:
		_load_beat_into_editor(_filtered_beats[target_idx], keep_dirty)
## Returns true if `beat` or its script matches the lowercase search substring `query`.
func _beat_matches_query(
	beat: Dictionary, beat_scripts: Dictionary, query: String, heading_label: String = ""
) -> bool:
	var heading: String = (
		heading_label if not heading_label.is_empty() else _format_outline_item(beat)
	).to_lower()
	if heading.contains(query):
		return true
	if str(beat.get("synopsis", "")).to_lower().contains(query):
		return true
	if str(beat.get("notes", "")).to_lower().contains(query):
		return true
	var body: String = _get_script_text_from_dict(beat_scripts, _get_beat_key(beat))
	return body.to_lower().contains(query)
func _format_outline_item(beat: Dictionary) -> String:
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
	var heading: String = ScreenplayModelCls.format_beat_heading(
		str(beat.get("seq_code", "")), str(beat.get("custom_title", "")), bids, DataStore.language
	)
	var lock_prefix: String = "🔒 " if bool(beat.get("locked", false)) else ""
	return "%s[Ch %d] %s" % [lock_prefix, ch_num, heading]

## Loads `beat` fields and screenplay body into center editor controls without marking dirty.
func _load_beat_into_editor(beat: Dictionary, preserve_dirty: bool = false) -> void:
	_beat_load_calls += 1
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	_invalidate_beat_draft_payload_cache()
	var keep_seq: bool = preserve_dirty and _dirty_seq
	var keep_title: bool = preserve_dirty and _dirty_title
	var keep_script: bool = preserve_dirty and _dirty_script
	_loading_ui = true
	_ai_editor_initialized = false
	_current_beat = beat.duplicate(true)
	if not preserve_dirty:
		_clear_dirty_flags()
		_last_cycled_line = -1
		_last_cycled_stage = -1
	_title_page_selected = false
	_set_editor_enabled(true)
	var next_seq: String = str(beat.get("seq_code", ""))
	if not keep_seq and _seq_edit.text != next_seq:
		_seq_edit.text = next_seq
	var next_title: String = str(beat.get("custom_title", ""))
	if not keep_title and _title_edit.text != next_title:
		_title_edit.text = next_title
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var act_n: int = int(beat.get("act", 0)) + 1
	var row_n: int = int(beat.get("row", 0)) + 1
	var col_n: int = int(beat.get("col", 0)) + 1
	_coord_badge.text = Loc.t("script_coord_badge_fmt") % [ch_num, act_n, row_n, col_n]
	_tags_badge.text = _build_kgb_tags_text(beat)
	var skey: String = _get_beat_key(beat)
	_last_loaded_beat_key = skey
	var body: String = _get_script_text_from_dict(_get_beat_scripts_dict(), skey)
	if not keep_script and _script_edit.text != body:
		_script_edit.text = body
	_last_script_text = _script_edit.text
	if not preserve_dirty:
		_steering_note_edit.text = str(_steering_notes_by_beat.get(skey, ""))
		_steering_prompt_edited = false
		if _ai_draft_mode_opt.item_count > 0:
			_ai_draft_mode_opt.select(0)
			ThemeBuilder.sync_option_tooltip(_ai_draft_mode_opt)
	if not preserve_dirty or not _script_edit.has_focus():
		_script_edit.cancel_code_completion()
	_loading_ui = false
	if _ai_steering_drawer.visible:
		_refresh_steering_prompt_preview()
	var active_text: String = _script_edit.text if keep_script else body
	_switch_autocomplete_beat(skey, active_text)
	_refresh_preview(false)
	_refresh_page_estimate()
	_run_fountain_diagnostics(active_text)
	if _is_editor_find_bar_open():
		_refresh_editor_find_matches(false)
## Toggles editor interactivity, inline Title & Credits form, and empty-state guidance label.
func _set_editor_enabled(has_beat: bool) -> void:
	var show_tp: bool = _title_page_selected and not _project.is_empty()
	_title_credits_scroll.visible = show_tp
	_empty_hint.visible = not has_beat and not show_tp
	_beat_hdr_row.visible = has_beat and not show_tp
	_tags_badge.visible = has_beat and not show_tp
	_fmt_toolbar.visible = has_beat and not show_tp
	_ai_steering_drawer.visible = (
		has_beat and not show_tp and _ai_steer_toggle_btn.button_pressed
	)
	_script_edit.visible = has_beat and not show_tp
	var can_nav: bool = _beat_list.item_count > 1
	_prev_btn.disabled = not can_nav
	_next_btn.disabled = not can_nav
	if not has_beat or show_tp:
		_close_editor_find_bar(false)
		_diag_panel.clear_report()
		_diag_panel.visible = false


## Displays the inline Title & Credits form inside the center column.
func _show_title_page_inline(preserve_focused: bool = false) -> void:
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	_invalidate_beat_draft_payload_cache()
	_title_page_selected = true
	_current_beat = {}
	_sync_inline_title_page_from_project(preserve_focused)
	_set_editor_enabled(false)
	_refresh_preview(false)
## Builds localized KGB beat tag summary string for the current cell.


## Builds localized KGB beat and resolved entity tag summary string for the current cell.
func _build_kgb_tags_text(beat: Dictionary) -> String:
	var parts: Array[String] = []
	var bids: Array[int] = _to_int_array(beat.get("beat_ids"))
	if not bids.is_empty():
		var tags: Array[String] = []
		for bid: int in bids:
			tags.append("#%d %s" % [bid, DataStore.get_beat_title(bid, DataStore.language)])
		parts.append("KGB: " + "  •  ".join(tags))
	var names_var: Variant = beat.get("entity_names")
	if names_var is Array and not (names_var as Array).is_empty():
		var enames: Array[String] = []
		for n_var: Variant in (names_var as Array):
			enames.append(str(n_var))
		parts.append(Loc.t("script_entities_prefix") + "  •  ".join(enames))
	return "   |   ".join(parts)

## Flushes pending edits across all fields and clears dirty flags; returns true if anything saved.
func _flush_all_dirty() -> bool:
	var saved: bool = _commit_inline_title_page()
	if _current_beat.is_empty():
		return saved
	saved = _commit_seq_edit() or saved
	saved = _commit_title_edit() or saved
	saved = _commit_script_edit() or saved
	return saved
func _clear_dirty_flags() -> void:
	_dirty_seq = false
	_dirty_title = false
	_dirty_script = false

## Saves a modified matrix cell field directly into `_project` and pushes a history entry.
func _commit_cell_field(field_name: String, new_value: String, history_label: String) -> bool:
	var pid: String = str(_project.get("id", ""))
	if pid.is_empty():
		pid = DataStore.active_project_id
	if pid.is_empty() or _current_beat.is_empty():
		return false
	var cell: Dictionary = _get_cell_in_project(_project, _current_beat)
	if cell.is_empty():
		return false
	var old_value: String = str(cell.get(field_name, ""))
	if old_value == new_value:
		return false
	cell[field_name] = new_value
	_current_beat[field_name] = new_value
	var latest: Dictionary = DataStore.load_project(pid)
	var save_payload: Dictionary = _project
	if not latest.is_empty():
		var latest_cell: Dictionary = _get_cell_in_project(latest, _current_beat)
		if not latest_cell.is_empty():
			latest_cell[field_name] = new_value
			latest["script"] = _project.get("script", latest.get("script", {}))
			save_payload = latest
	var saved: String = DataStore.save_project(pid, save_payload, history_label, SOURCE_TAB)
	if not saved.is_empty():
		_set_status(Loc.t("script_saved_fmt") % history_label, false)
		_refresh_current_outline_label()
	return not saved.is_empty()

## Commits `seq_code` (with format/duplicate validation and drift notice) or `custom_title`.
func _commit_seq_edit() -> bool:
	if not _dirty_seq or _loading_ui or _current_beat.is_empty():
		return false
	_dirty_seq = false
	var ch: Dictionary = _get_chapter_for_beat(_project, _current_beat)
	var vres: Dictionary = ScreenplayModelCls.validate_seq_code(
		_seq_edit.text, ch, str(_current_beat.get("coord", ""))
	)
	if not bool(vres.get("valid", false)):
		_loading_ui = true
		_seq_edit.text = str(_current_beat.get("seq_code", ""))
		_loading_ui = false
		_set_status(Loc.t(str(vres.get("error_key", "seq_err_format"))), true)
		_refresh_preview()
		return false
	var clean_seq: String = str(vres.get("normalized", ""))
	var saved: bool = _commit_cell_field("seq_code", clean_seq, "Edit SEQ code (%s)" % clean_seq)
	if saved:
		_invalidate_beat_draft_payload_cache()
		_patch_full_preview_cache_beat(_current_beat, {"seq_code": clean_seq})
		if _continuous_mode:
			_update_continuous_divider_line(_current_beat)
	if saved and ScreenplayModelCls.detect_seq_drift(ch):
		_set_status(Loc.t("seq_drift_notice"), false)
	_refresh_preview()
	return saved
func _commit_title_edit() -> bool:
	if not _dirty_title or _loading_ui or _current_beat.is_empty():
		return false
	_dirty_title = false
	var seq_tag: String = str(_current_beat.get("seq_code", ""))
	var clean_title: String = _title_edit.text.strip_edges()
	var saved: bool = _commit_cell_field(
		"custom_title", clean_title, "Edit beat title (SEQ. %s)" % seq_tag
	)
	if saved:
		_invalidate_beat_draft_payload_cache()
		_patch_full_preview_cache_beat(_current_beat, {"custom_title": clean_title})
		if _continuous_mode:
			_update_continuous_divider_line(_current_beat)
	_refresh_preview()
	return saved

## Commits Fountain screenplay body to `beat_scripts[skey]` without modifying `cell["notes"]`.
func _commit_script_edit(custom_label: String = "") -> bool:
	if not _dirty_script or _loading_ui or _current_beat.is_empty():
		return false
	if _continuous_mode:
		return _commit_continuous_script_edit(custom_label)
	_dirty_script = false
	var pid: String = str(_project.get("id", ""))
	if pid.is_empty():
		pid = DataStore.active_project_id
	if pid.is_empty():
		return false
	var skey: String = _get_beat_key(_current_beat)
	var beat_scripts: Dictionary = _ensure_beat_scripts_dict()
	var old_text: String = _get_script_text_from_dict(beat_scripts, skey)
	var new_text: String = _script_edit.text
	if old_text == new_text:
		_refresh_page_estimate()
		return false
	beat_scripts[skey] = new_text
	var seq_tag: String = str(_current_beat.get("seq_code", ""))
	var label: String = (
		custom_label if not custom_label.is_empty() else "Edit script (SEQ. %s)" % seq_tag
	)
	var saved: String = DataStore.save_project(
		pid, {"script": _project["script"]}, label, SOURCE_TAB
	)
	if not saved.is_empty():
		_set_status(Loc.t("script_saved_fmt") % label, false)
		_refresh_current_outline_label()
	var committed_body: String = new_text.strip_edges()
	if committed_body.is_empty():
		var cell: Dictionary = _get_cell_in_project(_project, _current_beat)
		var resolved: Dictionary = ScreenplayModelCls.resolve_beat_content(
			{
				"chapter_id": str(_current_beat.get("chapter_id", "")),
				"beat_uid": str(_current_beat.get("beat_uid", "")),
				"synopsis": cell.get("synopsis", _current_beat.get("synopsis", "")),
				"notes": cell.get("notes", _current_beat.get("notes", ""))
			},
			beat_scripts
		)
		committed_body = str(resolved.get("unified_body", ""))
	_invalidate_beat_draft_payload_cache()
	_patch_page_estimate_cache_beat(_current_beat, committed_body)
	_patch_full_preview_cache_beat(_current_beat)
	_run_fountain_diagnostics(new_text)
	_refresh_autocomplete_active_delta(new_text)
	_refresh_page_estimate()
	return not saved.is_empty()


## Splits the continuous buffer and persists all modified beats in one atomic history snapshot.
func _commit_continuous_script_edit(custom_label: String = "") -> bool:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _filtered_beats.is_empty():
		return false
	var parsed: Dictionary = ScreenplayModelCls.split_continuous_buffer(
		_script_edit.text, _filtered_beats
	)
	if not bool(parsed.get("ok", false)):
		_set_continuous_divider_error(parsed)
		return false
	_clear_continuous_divider_error()
	_continuous_last_valid_text = _script_edit.text
	_dirty_script = false
	var bodies_var: Variant = parsed.get("bodies")
	var bodies: Dictionary = bodies_var if bodies_var is Dictionary else {}
	var beat_scripts: Dictionary = _ensure_beat_scripts_dict()
	var changed_beats: Array[Dictionary] = []
	var changed_bodies: Dictionary = {}
	for beat: Dictionary in _filtered_beats:
		var skey: String = _get_beat_key(beat)
		if not bodies.has(skey):
			continue
		var new_body: String = str(bodies[skey])
		var old_body: String = _get_script_text_from_dict(beat_scripts, skey)
		if old_body != new_body:
			beat_scripts[skey] = new_body
			changed_beats.append(beat)
			changed_bodies[skey] = new_body
	if changed_beats.is_empty():
		_refresh_page_estimate()
		return false
	var label: String = custom_label
	if label.is_empty():
		if changed_beats.size() == 1:
			label = "Edit script (SEQ. %s)" % str(changed_beats[0].get("seq_code", ""))
		else:
			label = "Edit script (%d beats)" % changed_beats.size()
	var saved: String = DataStore.save_project(
		pid, {"script": _project["script"]}, label, SOURCE_TAB
	)
	if not saved.is_empty():
		_set_status(Loc.t("script_saved_fmt") % label, false)
	var active_key: String = _get_beat_key(_current_beat)
	for c_beat: Dictionary in changed_beats:
		var c_key: String = _get_beat_key(c_beat)
		var c_body: String = str(changed_bodies.get(c_key, ""))
		var eff_body: String = c_body.strip_edges()
		if eff_body.is_empty():
			var cell: Dictionary = _get_cell_in_project(_project, c_beat)
			var resolved: Dictionary = ScreenplayModelCls.resolve_beat_content(
				{
					"chapter_id": str(c_beat.get("chapter_id", "")),
					"beat_uid": str(c_beat.get("beat_uid", "")),
					"synopsis": cell.get("synopsis", c_beat.get("synopsis", "")),
					"notes": cell.get("notes", c_beat.get("notes", ""))
				},
				beat_scripts
			)
			eff_body = str(resolved.get("unified_body", ""))
		_patch_page_estimate_cache_beat(c_beat, eff_body)
		_patch_full_preview_cache_beat(c_beat)
		if c_key != active_key and _autocomplete != null:
			_autocomplete.call(&"update_cached_beat", _project, c_key, c_body)
	var active_body: String = _get_active_beat_editor_body()
	_run_fountain_diagnostics(active_body)
	_refresh_autocomplete_active_delta(active_body)
	_refresh_page_estimate()
	return not saved.is_empty()

## Updates the selected row's label in the navigator list after editing SEQ or title.
func _refresh_current_outline_label() -> void:
	var sel_key: String = _get_beat_key(_current_beat)
	for i: int in range(_filtered_beats.size()):
		if _get_beat_key(_filtered_beats[i]) == sel_key:
			_filtered_beats[i]["seq_code"] = _current_beat.get("seq_code", "")
			_filtered_beats[i]["custom_title"] = _current_beat.get("custom_title", "")
			_filtered_beats[i]["notes"] = _current_beat.get("notes", "")
			_beat_list.set_item_text(
				i + BEAT_LIST_OFFSET, _format_outline_item(_filtered_beats[i])
			)
			break

## Renders live Fountain BBCode preview for either the current beat or the full scoped script.
func _refresh_preview(update_page_est: bool = true) -> void:
	if _preview_debounce_timer != null:
		_preview_debounce_timer.stop()
	if not _preview_panel.visible:
		_preview_stale = true
		if update_page_est:
			_refresh_page_estimate()
		return
	_preview_stale = false
	if _project.is_empty():
		_invalidate_full_preview_cache()
		if _preview_rich.text != "":
			_preview_rich.text = ""
		return
	if _preview_full_mode:
		var next_bbcode: String = _render_full_script_preview_cached()
		if not _full_preview_has_rendered or next_bbcode != _full_preview_last_rendered_text:
			_preview_rich.text = next_bbcode
			_full_preview_last_rendered_text = next_bbcode
			_full_preview_has_rendered = true
			_full_preview_text_assign_calls += 1
	else:
		var fountain_src: String = _build_current_beat_preview_fountain()
		_preview_rich.text = ScreenplayModelCls.parse_fountain_to_bbcode(fountain_src)
		_full_preview_has_rendered = false
		_full_preview_last_rendered_text = ""
	if update_page_est:
		_refresh_page_estimate()
func _schedule_preview_refresh() -> void:
	if not _preview_panel.visible:
		_preview_stale = true
		if _preview_debounce_timer != null:
			_preview_debounce_timer.stop()
		return
	if _preview_debounce_timer != null:
		_preview_debounce_timer.start()
	else:
		_refresh_preview()
func _on_preview_debounce_timeout() -> void:
	_refresh_preview()


## Clears the cached per-beat Full-Script BBCode segments so the next refresh rebuilds cleanly.
func _invalidate_full_preview_cache() -> void:
	_full_preview_cache_valid = false
	_full_preview_cache.clear()
	_full_preview_scope_id = ""
	_full_preview_lang = ""
	_full_preview_has_rendered = false
	_full_preview_last_rendered_text = ""
	_full_preview_last_override_fountain = ""
	_full_preview_last_override_rendered.clear()


## Rebuilds the per-beat Full-Script BBCode cache for `_project` under scope and active language.
func _rebuild_full_preview_cache() -> void:
	_full_preview_rebuild_calls += 1
	_full_preview_cache = ScreenplayModelCls.build_project_preview_cache(
		_project, _scope_chapter_id, DataStore.language
	)
	_full_preview_scope_id = _scope_chapter_id
	_full_preview_lang = DataStore.language
	_full_preview_cache_valid = true
	_full_preview_last_override_fountain = ""
	_full_preview_last_override_rendered.clear()


## Resolves cached entry index(es) for `beat`, preferring exact `chapter_id::coord` lookup.
func _find_full_preview_entry_indices(beat: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var ch_id: String = str(beat.get("chapter_id", ""))
	var coord: String = str(beat.get("coord", ""))
	var coord_map_var: Variant = _full_preview_cache.get("coord_to_index")
	if not coord.is_empty() and coord_map_var is Dictionary:
		var coord_map: Dictionary = coord_map_var
		var ckey: String = "%s::%s" % [ch_id, coord]
		if coord_map.has(ckey):
			out.append(int(coord_map[ckey]))
			return out
	var key_map_var: Variant = _full_preview_cache.get("key_to_indices")
	if key_map_var is Dictionary:
		var key_map: Dictionary = key_map_var
		var skey: String = _get_beat_key(beat)
		var arr_var: Variant = key_map.get(skey)
		if arr_var is Array:
			for idx_var: Variant in (arr_var as Array):
				out.append(int(idx_var))
	return out


## Patches a single beat's metadata and cached BBCode in place (or marks it dirty if hidden).
func _patch_full_preview_cache_beat(beat: Dictionary, updated_fields: Dictionary = {}) -> void:
	if (
		not _full_preview_cache_valid
		or _full_preview_scope_id != _scope_chapter_id
		or _full_preview_lang != DataStore.language
		or beat.is_empty()
	):
		return
	var ch_id: String = str(beat.get("chapter_id", ""))
	if not _scope_chapter_id.is_empty() and ch_id != _scope_chapter_id:
		return
	var entries_var: Variant = _full_preview_cache.get("entries")
	if not (entries_var is Array):
		return
	var entries: Array = entries_var
	var target_indices: Array[int] = _find_full_preview_entry_indices(beat)
	if target_indices.is_empty():
		return
	var beat_scripts: Dictionary = _get_beat_scripts_dict()
	var can_render_now: bool = _preview_panel.visible and _preview_full_mode
	for idx: int in target_indices:
		if idx < 0 or idx >= entries.size():
			continue
		var entry_var: Variant = entries[idx]
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var
		var entry_beat_var: Variant = entry.get("beat")
		if not (entry_beat_var is Dictionary):
			continue
		var entry_beat: Dictionary = entry_beat_var
		for k_var: Variant in updated_fields.keys():
			entry_beat[k_var] = updated_fields[k_var]
		if can_render_now:
			var committed_fountain: String = ScreenplayModelCls.format_beat_preview_fountain(
				entry_beat, beat_scripts, _full_preview_lang
			)
			if (
				not _full_preview_last_override_fountain.is_empty()
				and committed_fountain == _full_preview_last_override_fountain
				and not _full_preview_last_override_rendered.is_empty()
			):
				entry["bbcode"] = str(_full_preview_last_override_rendered.get("bbcode", ""))
				entry["has_unclosed_boneyard"] = bool(
					_full_preview_last_override_rendered.get("has_unclosed_boneyard", false)
				)
			else:
				var rendered: Dictionary = ScreenplayModelCls.render_beat_preview_bbcode(
					entry_beat, beat_scripts, _full_preview_lang
				)
				entry["bbcode"] = str(rendered.get("bbcode", ""))
				entry["has_unclosed_boneyard"] = bool(rendered.get("has_unclosed_boneyard", false))
			entry["dirty"] = false
		else:
			entry["dirty"] = true
	_full_preview_last_override_fountain = ""
	_full_preview_last_override_rendered.clear()


## Renders Full-Script BBCode incrementally from cached per-beat segments with boneyard fallback.
func _render_full_script_preview_cached() -> String:
	if (
		not _full_preview_cache_valid
		or _full_preview_scope_id != _scope_chapter_id
		or _full_preview_lang != DataStore.language
	):
		_rebuild_full_preview_cache()
	var beat_scripts: Dictionary = _get_beat_scripts_dict()
	var entries_var: Variant = _full_preview_cache.get("entries")
	if entries_var is Array:
		var entries: Array = entries_var
		for entry_var: Variant in entries:
			if not (entry_var is Dictionary):
				continue
			var entry: Dictionary = entry_var
			if bool(entry.get("dirty", false)):
				var entry_beat_var: Variant = entry.get("beat")
				if entry_beat_var is Dictionary:
					var refreshed: Dictionary = ScreenplayModelCls.render_beat_preview_bbcode(
						entry_beat_var as Dictionary, beat_scripts, _full_preview_lang
					)
					entry["bbcode"] = str(refreshed.get("bbcode", ""))
					entry["has_unclosed_boneyard"] = bool(
						refreshed.get("has_unclosed_boneyard", false)
					)
				entry["dirty"] = false
	var beat_override: Dictionary = {}
	var override_by_index: Dictionary = {}
	if _continuous_mode and not _filtered_beats.is_empty() and (_dirty_script or _dirty_seq or _dirty_title):
		beat_override = _collect_continuous_dirty_overrides()
		var key_map_var: Variant = _full_preview_cache.get("key_to_indices")
		if key_map_var is Dictionary and entries_var is Array:
			var entries: Array = entries_var
			var key_map: Dictionary = key_map_var
			for ov_k_var: Variant in beat_override.keys():
				var ov_k: String = str(ov_k_var)
				var idx_arr_var: Variant = key_map.get(ov_k)
				if not (idx_arr_var is Array):
					continue
				for idx_var: Variant in (idx_arr_var as Array):
					var idx: int = int(idx_var)
					if idx < 0 or idx >= entries.size():
						continue
					var entry_var: Variant = entries[idx]
					if not (entry_var is Dictionary):
						continue
					var entry_beat_var: Variant = (entry_var as Dictionary).get("beat")
					if not (entry_beat_var is Dictionary):
						continue
					var ov_rendered: Dictionary = ScreenplayModelCls.render_beat_preview_bbcode(
						entry_beat_var as Dictionary, beat_scripts, _full_preview_lang, beat_override
					)
					override_by_index[idx] = ov_rendered
	elif not _current_beat.is_empty() and (_dirty_script or _dirty_seq or _dirty_title):
		var ov_key: String = _get_beat_key(_current_beat)
		beat_override = {
			"key": ov_key,
			"body": _script_edit.text,
			"seq_code": _seq_edit.text.strip_edges(),
			"custom_title": _title_edit.text.strip_edges()
		}
		var key_map_var: Variant = _full_preview_cache.get("key_to_indices")
		if key_map_var is Dictionary and entries_var is Array:
			var entries: Array = entries_var
			var idx_arr_var: Variant = (key_map_var as Dictionary).get(ov_key)
			if idx_arr_var is Array:
				var idx_arr: Array = idx_arr_var
				for idx_var: Variant in idx_arr:
					var idx: int = int(idx_var)
					if idx < 0 or idx >= entries.size():
						continue
					var entry_var: Variant = entries[idx]
					if not (entry_var is Dictionary):
						continue
					var entry_beat_var: Variant = (entry_var as Dictionary).get("beat")
					if not (entry_beat_var is Dictionary):
						continue
					var ov_rendered: Dictionary = ScreenplayModelCls.render_beat_preview_bbcode(
						entry_beat_var as Dictionary, beat_scripts, _full_preview_lang, beat_override
					)
					override_by_index[idx] = ov_rendered
					if idx_arr.size() == 1:
						_full_preview_last_override_fountain = str(ov_rendered.get("fountain", ""))
						_full_preview_last_override_rendered = ov_rendered
	var tp_override: Dictionary = _get_live_title_page_override()
	var title_bb_override: String = ""
	var has_title_override: bool = not tp_override.is_empty()
	var title_override_unclosed: bool = false
	if has_title_override:
		var has_beats: bool = not bool(_full_preview_cache.get("empty_beats", false))
		var tp_fountain_ov: String = ScreenplayModelCls.format_title_page_fountain(
			_project, tp_override
		)
		title_override_unclosed = ScreenplayModelCls.has_unclosed_boneyard(tp_fountain_ov)
		if not title_override_unclosed:
			title_bb_override = ScreenplayModelCls.format_title_page_bbcode(
				_project, tp_override, has_beats
			)
	var assembled: Dictionary = (
		{"ok": false, "bbcode": "", "needs_fallback": true}
		if title_override_unclosed
		else ScreenplayModelCls.assemble_project_preview_bbcode(
			_full_preview_cache, override_by_index, title_bb_override, has_title_override
		)
	)
	if bool(assembled.get("needs_fallback", false)):
		var full_fountain: String = ScreenplayModelCls.export_project_fountain(
			_project, _scope_chapter_id, DataStore.language, beat_override, tp_override
		)
		return ScreenplayModelCls.parse_fountain_to_bbcode(full_fountain)
	return str(assembled.get("bbcode", ""))


## Clears the cached per-beat print-line totals so the next refresh rebuilds from `_project`.
func _invalidate_page_estimate_cache() -> void:
	_page_est_cache_valid = false
	_page_est_beat_lines.clear()
	_page_est_total_lines = 0
	_page_est_scope_id = ""


## Rebuilds the per-beat print-line cache for `_project` under `_scope_chapter_id`.
func _rebuild_page_estimate_cache() -> void:
	_page_est_rebuild_calls += 1
	var cache: Dictionary = ScreenplayModelCls.build_project_page_cache(
		_project, _scope_chapter_id
	)
	var lines_var: Variant = cache.get("beat_lines")
	_page_est_beat_lines = lines_var if lines_var is Dictionary else {}
	_page_est_total_lines = int(cache.get("total_lines", 0))
	_page_est_scope_id = _scope_chapter_id
	_page_est_cache_valid = true


## Returns the per-beat page-estimate cache key (`chapter_id::beat_uid` or `chapter_id::coord`).
func _get_page_cache_key(beat: Dictionary) -> String:
	var ch_id: String = str(beat.get("chapter_id", ""))
	var buid: String = str(beat.get("beat_uid", ""))
	if not buid.is_empty():
		var primary: String = "%s::%s" % [ch_id, buid]
		if _page_est_beat_lines.has(primary) or str(beat.get("coord", "")).is_empty():
			return primary
	return "%s::%s" % [ch_id, str(beat.get("coord", ""))]


## Updates a single beat's cached print-line count and adjusts `_page_est_total_lines` in place.
func _patch_page_estimate_cache_beat(beat: Dictionary, effective_body: String) -> void:
	if not _page_est_cache_valid or _page_est_scope_id != _scope_chapter_id:
		return
	if beat.is_empty():
		return
	var ch_id: String = str(beat.get("chapter_id", ""))
	if not _scope_chapter_id.is_empty() and ch_id != _scope_chapter_id:
		return
	var ckey: String = _get_page_cache_key(beat)
	var old_lines: int = int(_page_est_beat_lines.get(ckey, 0))
	var new_lines: int = ScreenplayModelCls.estimate_beat_print_lines(effective_body)
	_page_est_beat_lines[ckey] = new_lines
	_page_est_total_lines = maxi(0, _page_est_total_lines - old_lines + new_lines)


## Recomputes and displays live US Letter page-count and 1-min/page runtime estimate.
func _refresh_page_estimate() -> void:
	if _page_count_badge == null:
		return
	if _project.is_empty():
		_invalidate_page_estimate_cache()
		_page_count_badge.text = Loc.t("script_page_est_fmt") % [0, 0]
		return
	if not _page_est_cache_valid or _page_est_scope_id != _scope_chapter_id:
		_rebuild_page_estimate_cache()
	var total_lines: int = _page_est_total_lines
	if _continuous_mode and _dirty_script and not _filtered_beats.is_empty():
		var dirty_ovs: Dictionary = _collect_continuous_dirty_overrides()
		for beat: Dictionary in _filtered_beats:
			var skey: String = _get_beat_key(beat)
			if not dirty_ovs.has(skey):
				continue
			var b_ch_id: String = str(beat.get("chapter_id", ""))
			if not _scope_chapter_id.is_empty() and b_ch_id != _scope_chapter_id:
				continue
			var ov_var: Variant = dirty_ovs[skey]
			if not (ov_var is Dictionary) or not (ov_var as Dictionary).has("body"):
				continue
			var ckey: String = _get_page_cache_key(beat)
			var base_lines: int = int(_page_est_beat_lines.get(ckey, 0))
			var live_lines: int = ScreenplayModelCls.estimate_beat_print_lines(
				str((ov_var as Dictionary).get("body", ""))
			)
			total_lines = maxi(0, total_lines - base_lines + live_lines)
	elif not _current_beat.is_empty() and _dirty_script:
		var cur_ch_id: String = str(_current_beat.get("chapter_id", ""))
		if _scope_chapter_id.is_empty() or cur_ch_id == _scope_chapter_id:
			var ckey: String = _get_page_cache_key(_current_beat)
			var base_lines: int = int(_page_est_beat_lines.get(ckey, 0))
			var live_lines: int = ScreenplayModelCls.estimate_beat_print_lines(_script_edit.text)
			total_lines = maxi(0, _page_est_total_lines - base_lines + live_lines)
	var est: Dictionary = ScreenplayModelCls.format_page_estimate(total_lines)
	var pages: int = int(est.get("pages", 0))
	var mins: int = int(est.get("minutes", 0))
	if pages == 1 and mins == 1:
		_page_count_badge.text = Loc.t("script_page_est_one")
	else:
		_page_count_badge.text = Loc.t("script_page_est_fmt") % [pages, mins]

## Builds Fountain text for the currently selected beat (or Title & Credits when item 0 is active).
func _build_current_beat_preview_fountain() -> String:
	if _title_page_selected and not _project.is_empty():
		return ScreenplayModelCls.format_title_page_fountain(
			_project, _get_live_title_page_override()
		)
	if _current_beat.is_empty():
		return ""
	var bids: Array[int] = _to_int_array(_current_beat.get("beat_ids"))
	var heading: String = ScreenplayModelCls.format_beat_heading(
		_seq_edit.text, _title_edit.text, bids, DataStore.language
	)
	var lines: Array[String] = [heading]
	var body: String = _get_active_beat_editor_body().strip_edges()
	if not body.is_empty():
		lines.append("")
		lines.append(body)
	return "\n".join(lines)


## Formats the current caret line in `_script_edit` to the requested Fountain element stage.
func _apply_line_format(stage: int) -> void:
	if _current_beat.is_empty():
		return
	var line_idx: int = _script_edit.get_caret_line()
	var raw: String = _script_edit.get_line(line_idx)
	if _continuous_mode and ScreenplayModelCls.is_continuous_beat_divider(raw):
		return
	var formatted: String = FountainSmartFormatCls.format_line(raw, stage)
	_auto_editing = true
	var changed: bool = FountainSmartFormatCls.replace_line_undo_safe(
		_script_edit, line_idx, formatted, formatted.length()
	)
	_auto_editing = false
	_last_script_text = _script_edit.text
	_last_cycled_line = line_idx
	_last_cycled_stage = stage
	if changed:
		_mark_dirty(3)
		_schedule_autocomplete_delta_refresh()
		if _is_editor_find_bar_open():
			_refresh_editor_find_matches(false)
	_refocus_script_edit_preserving_caret()


## Inserts an inline Fountain `[[Note]]` marker at the current caret position.
func _insert_fountain_note() -> void:
	if _current_beat.is_empty():
		return
	var line_idx: int = _script_edit.get_caret_line()
	if (
		_continuous_mode
		and ScreenplayModelCls.is_continuous_beat_divider(_script_edit.get_line(line_idx))
	):
		return
	var sel: String = _script_edit.get_selected_text()
	var insert_txt: String = "[[%s]]" % (sel if not sel.is_empty() else "Note")
	_script_edit.insert_text_at_caret(insert_txt)
	_last_script_text = _script_edit.text
	_mark_dirty(3)
	_refocus_script_edit_preserving_caret()


## Returns keyboard focus to `_script_edit` while preserving its current caret position.
func _refocus_script_edit_preserving_caret() -> void:
	if not _script_edit.is_visible_in_tree():
		return
	var line_idx: int = _script_edit.get_caret_line()
	var col_idx: int = _script_edit.get_caret_column()
	_script_edit.grab_focus()
	var safe_line: int = clampi(line_idx, 0, maxi(0, _script_edit.get_line_count() - 1))
	_script_edit.set_caret_line(safe_line)
	_script_edit.set_caret_column(clampi(col_idx, 0, _script_edit.get_line(safe_line).length()))

## Strips common Fountain line prefixes/wrappers to recover raw text for format cycling.
func _strip_fountain_markers(line: String) -> String:
	var text: String = line.strip_edges()
	var up: String = text.to_upper()
	for prefix: String in ["INT./EXT. ", "INT./EXT.", "INT/EXT ", "INT. ", "EXT. ", "I/E. "]:
		if up.begins_with(prefix):
			text = text.substr(prefix.length()).strip_edges()
			break
	if text.begins_with(">") and not text.ends_with("<"):
		text = text.substr(1).strip_edges()
	if text.begins_with("(") and text.ends_with(")") and text.length() >= 2:
		text = text.substr(1, text.length() - 2).strip_edges()
	if text.to_upper().ends_with(" TO:") and text == text.to_upper():
		text = text.substr(0, text.length() - 4).strip_edges()
	return text

## Returns true when any asynchronous screenplay export (PDF or non-PDF) is active.
func _is_any_export_busy() -> bool:
	return _pdf_export_busy or _export_busy


## Queues format metadata and opens the save dialog without serializing on the main thread.
func _export_script(
	fmt: String,
	force_engine: bool = false,
	skip_validation: bool = false
) -> void:
	if _project.is_empty() or _is_any_export_busy():
		return
	_flush_all_dirty()
	var stem: String = _build_export_stem()
	var is_eng: bool = (
		force_engine
		or (fmt in ["ink", "yarn", "twee", "articy"] and NarrativeExporterCls.is_supported_format(fmt))
	)
	if is_eng and not skip_validation and is_instance_valid(_export_validation_dialog):
		var diag: Dictionary = NarrativeExporterCls.validate_project_for_export(
			_project, _scope_chapter_id, DataStore.language
		)
		if bool(diag.get("has_warnings", false)):
			if is_instance_valid(_export_dialog) and _export_dialog.visible:
				_export_dialog.hide()
			_pending_validation_export = {"fmt": fmt, "force_engine": force_engine}
			_export_validation_dialog.open_for_diagnostics(diag, _export_menu_btn)
			return
	var ext: String = (
		NarrativeExporterCls.get_format_extension(fmt) if is_eng
		else (fmt if fmt in ["fountain", "fdx", "md", "json", "csv"] else "html")
	)
	var filter_str: String = (
		"*.%s ; %s" % [ext, ext.to_upper()] if is_eng
		else _build_export_filter_str(ext)
	)
	_pending_export_ext = ext
	_pending_export_fmt = fmt
	_pending_export_is_engine = is_eng
	_pending_export_content = ""
	_pending_export_binary = PackedByteArray()
	_pending_pdf_opts = {}
	var export_dir: String = DataStore.md_export_dir.strip_edges()
	if export_dir.is_empty():
		export_dir = DataStore.Tools.get_default_md_export_dir()
	if not export_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(export_dir)
		if DirAccess.dir_exists_absolute(export_dir):
			_export_dialog.current_dir = export_dir
	_export_dialog.title = Loc.t("script_export_dialog_title")
	_export_dialog.filters = PackedStringArray([filter_str])
	_export_dialog.current_file = "%s.%s" % [stem, ext]
	_open_export_dialog()


## Proceeds to the native save dialog after the writer confirms pre-export warnings.
func _on_export_validation_confirmed() -> void:
	var pending: Dictionary = _pending_validation_export.duplicate(true)
	_pending_validation_export = {}
	if is_instance_valid(_export_validation_dialog):
		_export_validation_dialog.set_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false)
		if _export_validation_dialog.visible:
			_export_validation_dialog.hide()
	var fmt: String = str(pending.get("fmt", ""))
	if fmt.is_empty():
		return
	_export_script(fmt, bool(pending.get("force_engine", true)), true)


## Clears queued engine export metadata when the writer cancels pre-export warnings.
func _on_export_validation_canceled() -> void:
	_pending_validation_export = {}

## Builds the localized FileDialog filter string for a standard screenplay export extension.
func _build_export_filter_str(ext: String) -> String:
	var filter_ext: String = ext if EXPORT_FILTER_KEYS.has(ext) else "html"
	var label_key: String = str(EXPORT_FILTER_KEYS.get(filter_ext, "script_export_filter_html"))
	return "*.%s ; %s" % [filter_ext, Loc.t(label_key)]

## Opens `_export_dialog` via FocusLifecycle with a viewport-clamped size and menu fallback.
func _open_export_dialog() -> void:
	if not is_instance_valid(_export_dialog):
		return
	var base_size: Vector2i = _export_dialog.size
	if _export_dialog.has_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE):
		var orig_var: Variant = _export_dialog.get_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE)
		if orig_var is Vector2i and (orig_var as Vector2i).x > 0 and (orig_var as Vector2i).y > 0:
			base_size = orig_var
	elif base_size.x > 0 and base_size.y > 0:
		_export_dialog.set_meta(UIFeedbackCls.META_ORIG_POPUP_SIZE, base_size)
	var vp: Viewport = get_viewport()
	var clamped: Vector2i = base_size
	if vp != null:
		clamped = UIFeedbackCls.compute_clamped_dialog_size(base_size, vp.get_visible_rect().size)
	FocusLifecycleCls.open_modal(_export_dialog, null, _export_menu_btn, clamped)

## Dispatches the queued screenplay export (PDF or non-PDF text) to the chosen path.
func _on_export_file_selected(path: String) -> void:
	var target_path: String = path.strip_edges()
	var ext: String = _pending_export_ext
	var fmt: String = _pending_export_fmt
	var is_eng: bool = _pending_export_is_engine
	var content: String = _pending_export_content
	var binary_data: PackedByteArray = _pending_export_binary
	var pdf_opts: Dictionary = _pending_pdf_opts.duplicate(true)
	_on_export_dialog_canceled()
	if target_path.is_empty() or ext.is_empty():
		return
	if not target_path.to_lower().ends_with("." + ext):
		target_path += "." + ext
	if ext == "pdf" and binary_data.is_empty() and not pdf_opts.is_empty():
		if _project.is_empty() or _is_any_export_busy():
			return
		_pdf_export_busy = true
		FocusLifecycleCls.set_button_async_busy(
			_export_menu_btn, true, [_import_btn, _ai_draft_btn, _script_edit, _search_edit],
			true, true, true
		)
		_set_status(Loc.t("status_exporting_pdf"), false)
		DataStore.export_screenplay_pdf_async(
			_project, _scope_chapter_id, DataStore.language,
			pdf_opts, target_path, _on_pdf_export_completed, true
		)
		return
	if not fmt.is_empty() and content.is_empty() and binary_data.is_empty():
		if _project.is_empty() or _is_any_export_busy():
			return
		_export_busy = true
		FocusLifecycleCls.set_button_async_busy(
			_export_menu_btn, true, [_import_btn, _ai_draft_btn, _script_edit, _search_edit],
			true, true, true
		)
		_set_status(Loc.t("status_exporting_file") % ext, false)
		DataStore.export_screenplay_text_async(
			_project, fmt, ext, is_eng, _scope_chapter_id, DataStore.language,
			target_path, _on_text_export_completed, true
		)
		return
	var parent_dir: String = ProjectSettings.globalize_path(target_path).get_base_dir()
	if not parent_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(parent_dir)
	if ext == "pdf" or not binary_data.is_empty():
		var saved_bin: String = DataStore.export_binary_file(target_path, ext, binary_data, true)
		_set_status(
			Loc.t("status_export_failed") % ext if saved_bin.is_empty()
			else Loc.t("status_exported_file") % saved_bin,
			saved_bin.is_empty()
		)
		return
	var saved_path: String = DataStore.export_text_file(target_path, ext, content, true)
	_set_status(
		Loc.t("status_export_failed") % ext if saved_path.is_empty()
		else Loc.t("status_exported_file") % saved_path,
		saved_path.is_empty()
	)


func _on_export_dialog_canceled() -> void:
	_pending_export_ext = ""
	_pending_export_fmt = ""
	_pending_export_is_engine = false
	_pending_export_content = ""
	_pending_export_binary = PackedByteArray()
	_pending_pdf_opts = {}


## Opens the native PDF export options dialog.
func _on_export_pdf_pressed() -> void:
	if _project.is_empty() or _is_any_export_busy():
		return
	FocusLifecycleCls.open_modal(
		_pdf_export_dialog, _pdf_export_dialog.get_ok_button(), _export_menu_btn
	)


## Queues PDF export options and opens the save dialog to choose destination before worker export.
func _on_pdf_export_confirmed() -> void:
	if _project.is_empty() or _is_any_export_busy():
		return
	_flush_all_dirty()
	var opts: Dictionary = {
		"include_title_page": _pdf_title_page_chk.button_pressed,
		"include_scene_numbers": _pdf_scene_nums_chk.button_pressed,
		"include_notes": _pdf_notes_chk.button_pressed,
		"include_synopses": _pdf_notes_chk.button_pressed,
		"include_chapter_headings": _pdf_headings_chk.button_pressed,
		"include_seq_headings": _pdf_headings_chk.button_pressed
	}
	_pending_export_ext = "pdf"
	_pending_export_fmt = ""
	_pending_export_is_engine = false
	_pending_export_content = ""
	_pending_export_binary = PackedByteArray()
	_pending_pdf_opts = opts
	var stem: String = _build_export_stem()
	var export_dir: String = DataStore.md_export_dir.strip_edges()
	if export_dir.is_empty():
		export_dir = DataStore.Tools.get_default_md_export_dir()
	if not export_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(export_dir)
		if DirAccess.dir_exists_absolute(export_dir):
			_export_dialog.current_dir = export_dir
	if is_instance_valid(_pdf_export_dialog):
		_pdf_export_dialog.set_meta(FocusLifecycleCls.META_MODAL_ACTIVE, false)
		if _pdf_export_dialog.visible:
			_pdf_export_dialog.hide()
	_export_dialog.title = Loc.t("script_export_dialog_title")
	_export_dialog.filters = PackedStringArray([_build_export_filter_str("pdf")])
	_export_dialog.current_file = "%s.pdf" % stem
	_open_export_dialog()


## Updates UI state and status bar when asynchronous PDF export finishes on the main thread.
func _on_pdf_export_completed(res: Dictionary) -> void:
	if not is_instance_valid(self):
		return
	_pdf_export_busy = false
	FocusLifecycleCls.set_button_async_busy(
		_export_menu_btn, _is_any_export_busy(),
		[_import_btn, _ai_draft_btn, _script_edit, _search_edit]
	)
	var ok: bool = bool(res.get("ok", false))
	var saved_path: String = str(res.get("path", ""))
	var succeeded: bool = ok and not saved_path.is_empty()
	_set_status(
		Loc.t("status_exported_file") % saved_path if succeeded
		else Loc.t("status_export_failed") % "pdf",
		not succeeded
	)


## Updates UI state and status bar when asynchronous non-PDF export finishes on the main thread.
func _on_text_export_completed(res: Dictionary) -> void:
	if not is_instance_valid(self):
		return
	_export_busy = false
	FocusLifecycleCls.set_button_async_busy(
		_export_menu_btn, _is_any_export_busy(),
		[_import_btn, _ai_draft_btn, _script_edit, _search_edit]
	)
	var ok: bool = bool(res.get("ok", false))
	var saved_path: String = str(res.get("path", ""))
	var table_path: String = str(res.get("table_path", ""))
	var ext: String = str(res.get("ext", ""))
	var succeeded: bool = ok and not saved_path.is_empty()
	if succeeded and not table_path.is_empty():
		_set_status(Loc.t("status_exported_engine_bundle") % [saved_path, table_path], false)
		return
	_set_status(
		Loc.t("status_exported_file") % saved_path if succeeded
		else Loc.t("status_export_failed") % ext,
		not succeeded
	)


## Builds a sanitized export filename stem from project title and optional chapter scope.
func _build_export_stem() -> String:
	var stem: String = str(_project.get("title", "screenplay")).strip_edges()
	if not _scope_chapter_id.is_empty():
		var ch_idx: int = ProjectSchemaCls.find_chapter_index(_project, _scope_chapter_id)
		var chapters_var: Variant = _project.get("chapters")
		if ch_idx >= 0 and chapters_var is Array:
			var ch_var: Variant = (chapters_var as Array)[ch_idx]
			if ch_var is Dictionary:
				stem += "_" + str((ch_var as Dictionary).get("title", "chapter"))
	for bad_char: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		stem = stem.replace(bad_char, "_")
	return "screenplay" if stem.is_empty() else stem

## Steps selection backward or forward in the Sequence Navigator (including Title & Credits).
func _step_beat(delta: int) -> void:
	if _beat_list.item_count <= 1:
		return
	var selected: PackedInt32Array = _beat_list.get_selected_items()
	var cur_idx: int = selected[0] if selected.size() > 0 else 0
	var next_idx: int = clampi(cur_idx + delta, 0, _beat_list.item_count - 1)
	if next_idx == cur_idx:
		return
	_beat_list.select(next_idx)
	_beat_list.ensure_current_is_visible()
	_on_beat_selected(next_idx)

## Switches preview mode, displays status, marks field dirty, and builds beat script key.
func _set_preview_mode(full_mode: bool) -> void:
	_preview_full_mode = full_mode
	_mode_beat_btn.set_pressed_no_signal(not full_mode)
	_mode_full_btn.set_pressed_no_signal(full_mode)
	_refresh_preview()
func _set_status(msg: String, is_err: bool, show_settings_cta: bool = false) -> void:
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override(
		&"font_color", ThemeBuilder.STATUS_ERR if is_err else ThemeBuilder.TEXT_MUTED
	)
	_open_settings_btn.visible = show_settings_cta
func _mark_dirty(field_idx: int) -> void:
	if _loading_ui:
		return
	match field_idx:
		0: _dirty_seq = true
		1: _dirty_title = true
		3: _dirty_script = true
	_invalidate_beat_draft_payload_cache()
	_schedule_preview_refresh()
func _get_beat_key(beat: Dictionary) -> String:
	return ProjectSchemaCls.make_script_key(
		str(beat.get("chapter_id", "")), str(beat.get("beat_uid", ""))
	)

## Returns a reference to `_project["script"]["beat_scripts"]` (creating containers if missing).
func _ensure_beat_scripts_dict() -> Dictionary:
	var scr_var: Variant = _project.get("script")
	if not (scr_var is Dictionary):
		_project["script"] = ProjectSchemaCls.make_default_script(str(_project.get("title", "")))
	var scr: Dictionary = _project["script"]
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		scr["beat_scripts"] = {}
	return scr["beat_scripts"]

## Safely returns `beat_scripts`, extracts script text, and converts Variant array to ints.
func _get_beat_scripts_dict(proj: Dictionary = {}) -> Dictionary:
	var target: Dictionary = _project if proj.is_empty() else proj
	var scr_var: Variant = target.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}
func _get_script_text_from_dict(beat_scripts: Dictionary, key: String) -> String:
	var val: Variant = beat_scripts.get(key)
	if val is Dictionary:
		var d: Dictionary = val
		return str(d.get("fountain", d.get("text", "")))
	return str(val) if val != null else ""
func _get_chapter_for_beat(proj: Dictionary, beat: Dictionary) -> Dictionary:
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(proj, str(beat.get("chapter_id", "")))
	var chapters_var: Variant = proj.get("chapters")
	if ch_idx < 0 or not (chapters_var is Array):
		return {}
	var chapters: Array = chapters_var
	if ch_idx >= chapters.size():
		return {}
	var ch_var: Variant = chapters[ch_idx]
	return ch_var if ch_var is Dictionary else {}
func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			out.append(int(item))
	return out

## Handles chapter scope filter selection.
func _on_scope_selected(index: int) -> void:
	if not _can_leave_continuous_buffer():
		_populate_scope_options()
		return
	_scope_chapter_id = str(_scope_opt.get_item_metadata(index))
	_invalidate_page_estimate_cache()
	_invalidate_full_preview_cache()
	_rebuild_beat_list(true)
	if _preview_full_mode:
		_refresh_preview(false)
	_refresh_page_estimate()


## Opens the file picker to import a `.fountain` or `.fdx` screenplay into the active project.
func _on_import_pressed() -> void:
	if _project.is_empty() or _import_busy:
		return
	_flush_all_dirty()
	var export_dir: String = DataStore.md_export_dir.strip_edges()
	if not export_dir.is_empty() and DirAccess.dir_exists_absolute(export_dir):
		_import_dialog.current_dir = export_dir
	_import_dialog.title = Loc.t("script_import_dialog_title")
	FocusLifecycleCls.open_modal(_import_dialog, null, _import_btn)


## Validates the selected screenplay or engine narrative file and dispatches to WorkerThreadPool.
func _on_import_file_selected(path: String) -> void:
	if _import_busy:
		return
	var clean_path: String = path.strip_edges()
	if clean_path.is_empty() or not FileAccess.file_exists(clean_path):
		_set_status(
			Loc.t("script_import_err_fmt") % Loc.t("script_import_err_file_not_found"), true
		)
		return
	var ext: String = clean_path.get_extension().to_lower()
	if ext != "fdx" and ext != "fountain" and not NarrativeImporterCls.is_supported_path(clean_path):
		_set_status(
			Loc.t("script_import_err_fmt")
			% (Loc.t("script_import_err_unsupported_ext_fmt") % ext),
			true
		)
		return
	_import_busy = true
	FocusLifecycleCls.set_button_async_busy(
		_import_btn, true, [_export_menu_btn, _ai_draft_btn, _script_edit, _search_edit],
		true, true, true
	)
	_set_status(Loc.t("status_importing_script"), false)
	DataStore.import_screenplay_async(clean_path, _on_import_completed)


## Handles parsed screenplay/narrative import payload on the main thread and opens mode dialog.
func _on_import_completed(parsed: Dictionary) -> void:
	if not is_instance_valid(self):
		return
	_import_busy = false
	var parse_ok: bool = bool(parsed.get("ok", false))
	FocusLifecycleCls.set_button_async_busy(_import_btn, false, [], not parse_ok)
	if not parse_ok:
		_set_status(
			Loc.t("script_import_err_fmt")
			% _format_import_error(parsed, "script_import_err_parse"),
			true
		)
		return
	_pending_import_data = parsed
	var total_beats: int = 0
	var chs_var: Variant = parsed.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				var bs_var: Variant = (ch_var as Dictionary).get("beats")
				if bs_var is Array:
					total_beats += (bs_var as Array).size()
	var match_count: int = NarrativeImportModelCls.count_matching_beats(
		_project, parsed, _resolve_import_target_chapter_id()
	)
	var msg: String = (
		Loc.t("script_import_mode_match_msg") % [total_beats, match_count]
		if match_count > 0
		else Loc.t("script_import_mode_msg") % total_beats
	)
	var preserved_n: int = int(parsed.get("preserved_lines_count", 0))
	if preserved_n > 0:
		msg += "\n\n" + (Loc.t("import_preview_preserved_lines_fmt") % preserved_n)
	if _import_update_btn != null:
		_import_update_btn.visible = (
			bool(parsed.get("is_narrative_import", false)) or match_count > 0
		)
	_import_mode_dialog.dialog_text = msg
	FocusLifecycleCls.open_modal(
		_import_mode_dialog, _import_mode_dialog.get_ok_button(), _import_btn
	)


func _on_import_dialog_canceled() -> void:
	_pending_import_data = {}


func _on_import_mode_confirmed() -> void:
	_apply_pending_import("new_chapter")


func _on_import_mode_custom_action(action: StringName) -> void:
	if action == &"append_current":
		_import_mode_dialog.hide()
		_apply_pending_import("append_current")
	elif action == &"update_matching":
		_import_mode_dialog.hide()
		_apply_pending_import("update_matching")


func _resolve_import_target_chapter_id() -> String:
	var target_ch_id: String = _scope_chapter_id
	if target_ch_id.is_empty() and not _current_beat.is_empty():
		target_ch_id = str(_current_beat.get("chapter_id", ""))
	if target_ch_id.is_empty():
		target_ch_id = str(_project.get("active_chapter_id", ""))
	return target_ch_id


## Applies `_pending_import_data` non-destructively into `_project` and saves a history snapshot.
func _apply_pending_import(mode: String) -> void:
	var pid: String = DataStore.active_project_id
	var payload: Dictionary = _pending_import_data
	_pending_import_data = {}
	if pid.is_empty() or _project.is_empty() or payload.is_empty():
		return
	var target_ch_id: String = _resolve_import_target_chapter_id()
	var use_narrative: bool = (
		bool(payload.get("is_narrative_import", false)) or mode == "update_matching"
	)
	var res: Dictionary = (
		NarrativeImportModelCls.apply_import_to_project(_project, payload, mode, target_ch_id)
		if use_narrative
		else ScreenplayModelCls.apply_imported_script_to_project(
			_project, payload, mode, target_ch_id
		)
	)
	if not bool(res.get("ok", false)):
		_set_status(
			Loc.t("script_import_err_fmt")
			% _format_import_error(res, "script_import_err_failed"),
			true
		)
		return
	var beats_updated: int = int(res.get("beats_updated", 0))
	var beats_added: int = int(res.get("beats_added", 0))
	var beats_preserved: int = int(res.get("beats_preserved", 0))
	var preserved_lines: int = int(res.get("preserved_lines_count", 0))
	var history_lbl: String = (
		Loc.t("history_import_narrative_merge_fmt") % [beats_updated, beats_added]
		if mode == "update_matching"
		else Loc.t("history_import_screenplay_label_fmt") % beats_added
	)
	var saved: String = DataStore.save_project(pid, _project, history_lbl, SOURCE_TAB)
	if not saved.is_empty():
		var focus_ch: String = str(res.get("chapter_id", ""))
		if not focus_ch.is_empty() and mode == "new_chapter":
			_scope_chapter_id = focus_ch
		_invalidate_page_estimate_cache()
		_invalidate_full_preview_cache()
		_invalidate_beat_draft_payload_cache()
		if _autocomplete != null:
			_autocomplete.call(&"invalidate_base_cache")
		_sync_inline_title_page_from_project()
		_populate_scope_options()
		_rebuild_beat_list(false, true)
		_refresh_page_estimate()
		var status_msg: String = (
			Loc.t("script_imported_merge_fmt") % [beats_updated, beats_added, beats_preserved]
			if mode == "update_matching"
			else Loc.t("script_imported_fmt") % beats_added
		)
		if preserved_lines > 0:
			status_msg += Loc.t("script_imported_preserved_suffix_fmt") % preserved_lines
		_set_status(status_msg, false)


## Formats a localized import failure reason from a parser/importer result dictionary.
static func _format_import_error(
	result: Dictionary, fallback_key: String, lang: String = ""
) -> String:
	var code: String = str(result.get("error_code", "")).strip_edges()
	if IMPORT_ERROR_CODE_KEYS.has(code):
		var tmpl: String = Loc.t(str(IMPORT_ERROR_CODE_KEYS[code]), lang)
		if code == "fdx_xml_open_error":
			var args_var: Variant = result.get("error_args")
			var err_num: int = (
				int((args_var as Array)[0])
				if (args_var is Array and not (args_var as Array).is_empty())
				else 0
			)
			return tmpl % err_num
		return tmpl
	var raw_err: String = str(result.get("error", "")).strip_edges()
	return raw_err if not raw_err.is_empty() else Loc.t(fallback_key, lang)

## Returns `_project["script"]["title_page"]`, creating containers when requested.
func _get_title_page_dict(create_if_missing: bool) -> Dictionary:
	var scr_var: Variant = _project.get("script")
	if not (scr_var is Dictionary):
		if not create_if_missing:
			return {}
		_project["script"] = ProjectSchemaCls.make_default_script(str(_project.get("title", "")))
	var scr: Dictionary = _project["script"]
	var tp_var: Variant = scr.get("title_page")
	if tp_var is Dictionary:
		return tp_var
	if not create_if_missing:
		return {}
	var fresh: Dictionary = {
		"title": str(_project.get("title", "")),
		"credit": "Written by", "author": "", "screenplay_by": "", "story_by": "",
		"based_on": "", "draft_date": "", "source": "", "contact": "",
		"copyright": "", "notes": ""
	}
	scr["title_page"] = fresh
	return fresh


## Returns all inline Title & Credits LineEdit controls.
func _get_inline_title_line_edits() -> Array[LineEdit]:
	return [
		_inline_tp_title_edit, _inline_tp_credit_edit, _inline_tp_author_edit,
		_inline_tp_screenplay_edit, _inline_tp_story_edit, _inline_tp_based_on_edit,
		_inline_tp_source_edit, _inline_tp_date_edit, _inline_tp_contact_edit,
		_inline_tp_copyright_edit
	]


## Returns an in-memory title-page snapshot from the 11 inline inputs when dirty or active.
func _get_live_title_page_override() -> Dictionary:
	if _project.is_empty() or (not _dirty_title_page and not _title_page_selected):
		return {}
	return {
		"title": _inline_tp_title_edit.text.strip_edges(),
		"credit": _inline_tp_credit_edit.text.strip_edges(),
		"author": _inline_tp_author_edit.text.strip_edges(),
		"screenplay_by": _inline_tp_screenplay_edit.text.strip_edges(),
		"story_by": _inline_tp_story_edit.text.strip_edges(),
		"based_on": _inline_tp_based_on_edit.text.strip_edges(),
		"source": _inline_tp_source_edit.text.strip_edges(),
		"draft_date": _inline_tp_date_edit.text.strip_edges(),
		"contact": _inline_tp_contact_edit.text.strip_edges(),
		"copyright": _inline_tp_copyright_edit.text.strip_edges(),
		"notes": _inline_tp_notes_edit.text.strip_edges()
	}


## Marks the inline Title & Credits form dirty and schedules live preview refresh.
func _mark_title_page_dirty() -> void:
	if _loading_ui:
		return
	_dirty_title_page = true
	_schedule_preview_refresh()


## Populates inline Title & Credits fields from `_project["script"]["title_page"]`.
func _sync_inline_title_page_from_project(preserve_focused: bool = false) -> void:
	var prev_load: bool = _loading_ui
	_loading_ui = true
	var tp: Dictionary = _get_title_page_dict(false)
	var pairs: Array[Array] = [
		[_inline_tp_title_edit, str(tp.get("title", _project.get("title", "")))],
		[_inline_tp_credit_edit, str(tp.get("credit", "Written by"))],
		[_inline_tp_author_edit, str(tp.get("author", ""))],
		[_inline_tp_screenplay_edit, str(tp.get("screenplay_by", ""))],
		[_inline_tp_story_edit, str(tp.get("story_by", ""))],
		[_inline_tp_based_on_edit, str(tp.get("based_on", ""))],
		[_inline_tp_source_edit, str(tp.get("source", ""))],
		[_inline_tp_date_edit, str(tp.get("draft_date", ""))],
		[_inline_tp_contact_edit, str(tp.get("contact", ""))],
		[_inline_tp_copyright_edit, str(tp.get("copyright", ""))]
	]
	for pair: Array in pairs:
		var le: LineEdit = pair[0] as LineEdit
		var next_val: String = str(pair[1])
		if not (preserve_focused and le.has_focus()) and le.text != next_val:
			le.text = next_val
	var next_notes: String = str(tp.get("notes", ""))
	if (
		not (preserve_focused and _inline_tp_notes_edit.has_focus())
		and _inline_tp_notes_edit.text != next_notes
	):
		_inline_tp_notes_edit.text = next_notes
	if not preserve_focused:
		_dirty_title_page = false
	_loading_ui = prev_load


## Commits inline Title & Credits form edits to `_project["script"]["title_page"]`.
func _commit_inline_title_page() -> bool:
	var pid: String = str(_project.get("id", ""))
	if pid.is_empty():
		pid = DataStore.active_project_id
	if not _dirty_title_page or _loading_ui or pid.is_empty() or _project.is_empty():
		return false
	_dirty_title_page = false
	var tp: Dictionary = _get_title_page_dict(true)
	var next_vals: Dictionary = {
		"title": _inline_tp_title_edit.text.strip_edges(),
		"credit": _inline_tp_credit_edit.text.strip_edges(),
		"author": _inline_tp_author_edit.text.strip_edges(),
		"screenplay_by": _inline_tp_screenplay_edit.text.strip_edges(),
		"story_by": _inline_tp_story_edit.text.strip_edges(),
		"based_on": _inline_tp_based_on_edit.text.strip_edges(),
		"source": _inline_tp_source_edit.text.strip_edges(),
		"draft_date": _inline_tp_date_edit.text.strip_edges(),
		"contact": _inline_tp_contact_edit.text.strip_edges(),
		"copyright": _inline_tp_copyright_edit.text.strip_edges(),
		"notes": _inline_tp_notes_edit.text.strip_edges()
	}
	var changed: bool = false
	for k: String in next_vals.keys():
		if str(tp.get(k, "")) != str(next_vals[k]):
			tp[k] = str(next_vals[k])
			changed = true
	if not changed:
		return false
	var saved: String = DataStore.save_project(
		pid, {"script": _project["script"]}, "Edit title page", SOURCE_TAB
	)
	if not saved.is_empty():
		_invalidate_full_preview_cache()
		_set_status(Loc.t("script_saved_title_page"), false)
		_refresh_preview()
	return not saved.is_empty()


## Creates a new blank beat immediately after the selected beat, saves, and focuses it.
func _on_new_beat_pressed() -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	if not _can_leave_continuous_buffer():
		return
	var target_ch_id: String = ""
	var after_coord: String = ""
	if not _title_page_selected and not _current_beat.is_empty():
		target_ch_id = str(_current_beat.get("chapter_id", "")).strip_edges()
		after_coord = str(_current_beat.get("coord", "")).strip_edges()
	if target_ch_id.is_empty():
		target_ch_id = _scope_chapter_id
	if target_ch_id.is_empty():
		target_ch_id = str(_project.get("active_chapter_id", "")).strip_edges()
	var default_title: String = _loc_or(
		"script_new_beat_default_title", "New Beat", "Новый бит"
	)
	var res: Dictionary = ScreenplayModelCls.insert_new_beat_after(
		_project, target_ch_id, after_coord, default_title
	)
	if not bool(res.get("ok", false)):
		return
	var new_seq: String = str(res.get("seq_code", ""))
	var new_ch_id: String = str(res.get("chapter_id", ""))
	var new_coord: String = str(res.get("coord", ""))
	var new_buid: String = str(res.get("beat_uid", ""))
	var saved: String = DataStore.save_project(
		pid, _project, "Add beat (SEQ. %s)" % new_seq, SOURCE_TAB
	)
	if saved.is_empty():
		return
	if not _search_edit.text.is_empty():
		if _search_debounce_timer != null:
			_search_debounce_timer.stop()
		_search_edit.text = ""
	_title_page_selected = false
	_invalidate_page_estimate_cache()
	_invalidate_full_preview_cache()
	_invalidate_beat_draft_payload_cache()
	_rebuild_beat_list(false)
	var target_idx: int = _find_filtered_beat_index(new_ch_id, new_coord, new_buid)
	if target_idx >= 0 and target_idx < _filtered_beats.size():
		_beat_list.select(target_idx + BEAT_LIST_OFFSET)
		_beat_list.ensure_current_is_visible()
		if _continuous_mode:
			_load_continuous_buffer(_get_beat_key(_filtered_beats[target_idx]))
		else:
			_load_beat_into_editor(_filtered_beats[target_idx])
		if _script_edit.is_visible_in_tree():
			_script_edit.grab_focus()
	_set_status(
		_loc_or("script_beat_added_fmt", "Added SEQ. %s", "Добавлен SEQ. %s") % new_seq,
		false
	)

## Opens the SEQ renumber confirmation dialog.
func _on_renumber_pressed() -> void:
	if _project.is_empty():
		return
	FocusLifecycleCls.open_modal(
		_renumber_dialog, _renumber_dialog.get_ok_button(), _renumber_btn
	)

## Renumbers SEQ codes cleanly for the scoped (or current beat's) chapter.
func _on_renumber_confirmed() -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	_flush_all_dirty()
	var target_ch_id: String = _scope_chapter_id
	if target_ch_id.is_empty() and not _current_beat.is_empty():
		target_ch_id = str(_current_beat.get("chapter_id", ""))
	if target_ch_id.is_empty():
		target_ch_id = str(_project.get("active_chapter_id", ""))
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(_project, target_ch_id)
	var chapters_var: Variant = _project.get("chapters")
	if ch_idx < 0 or not (chapters_var is Array):
		return
	var chapters: Array = chapters_var
	var ch_var: Variant = chapters[ch_idx]
	if not (ch_var is Dictionary):
		return
	ScreenplayModelCls.renumber_chapter_seqs(ch_var, _project)
	DataStore.save_project(pid, _project, "Renumber chapter SEQ", SOURCE_TAB)
	_invalidate_full_preview_cache()
	_invalidate_beat_draft_payload_cache()
	_rebuild_beat_list(true, true)
	_set_status(Loc.t("script_renumbered_status"), false)

## Shows/hides outline or preview pane, debounces navigator search, or selects Title/beat.
func _on_outline_toggled(toggled_on: bool) -> void:
	_outline_panel.visible = toggled_on
	call_deferred(&"_update_editor_column_margins")
func _on_preview_toggled(toggled_on: bool) -> void:
	_preview_panel.visible = toggled_on
	if not toggled_on and _preview_debounce_timer != null:
		_preview_debounce_timer.stop()
	elif toggled_on:
		_refresh_preview()
	call_deferred(&"_update_editor_column_margins")
func _on_search_changed(_new_text: String) -> void:
	if _search_debounce_timer != null:
		_search_debounce_timer.start()
	else:
		_on_search_debounce_timeout()
func _on_search_debounce_timeout() -> void:
	if not _can_leave_continuous_buffer():
		return
	_rebuild_beat_list(true)
func _on_search_submitted(_query: String) -> void:
	if _search_debounce_timer != null and not _search_debounce_timer.is_stopped():
		_search_debounce_timer.stop()
		_on_search_debounce_timeout()
	if (
		not _search_edit.text.strip_edges().is_empty()
		and not _filtered_beats.is_empty()
		and (_current_beat.is_empty() or _title_page_selected)
	):
		_beat_list.select(BEAT_LIST_OFFSET)
		_beat_list.ensure_current_is_visible()
		_title_page_selected = false
		_load_beat_into_editor(_filtered_beats[0])
	_focus_active_editor_target()
func _on_beat_selected(index: int) -> void:
	if index == TITLE_ITEM_INDEX:
		if not _can_leave_continuous_buffer():
			_sync_beat_list_selection_to_current()
			return
		_show_title_page_inline()
		return
	var beat_idx: int = index - BEAT_LIST_OFFSET
	if beat_idx < 0 or beat_idx >= _filtered_beats.size():
		return
	if _continuous_mode:
		var target_beat: Dictionary = _filtered_beats[beat_idx]
		var target_key: String = _get_beat_key(target_beat)
		if _title_page_selected:
			_title_page_selected = false
			_load_continuous_buffer(target_key)
			return
		_commit_seq_edit()
		_commit_title_edit()
		_scroll_continuous_editor_to_beat(target_key)
		_sync_active_beat_from_caret()
		return
	_flush_all_dirty()
	_title_page_selected = false
	_load_beat_into_editor(_filtered_beats[beat_idx])
func _on_beat_activated(index: int) -> void:
	if index == TITLE_ITEM_INDEX:
		if not _title_page_selected:
			_on_beat_selected(index)
		_focus_active_editor_target()
		return
	var beat_idx: int = index - BEAT_LIST_OFFSET
	if beat_idx < 0 or beat_idx >= _filtered_beats.size():
		return
	var target_key: String = _get_beat_key(_filtered_beats[beat_idx])
	if _title_page_selected or _get_beat_key(_current_beat) != target_key:
		_on_beat_selected(index)
	_focus_active_editor_target()
func _focus_active_editor_target() -> bool:
	if _title_page_selected and _inline_tp_title_edit.is_visible_in_tree():
		_inline_tp_title_edit.grab_focus()
		return true
	if _script_edit.is_visible_in_tree():
		_script_edit.grab_focus()
		return true
	return false

## Handles Tab format cycling, Ctrl+S save, and Shift+Tab/Ctrl+Tab/Esc focus exit.
## Configures CodeEdit, indexes autocomplete, and handles live typing/completion callbacks.
func _configure_script_edit() -> void:
	FountainSmartFormatCls.configure_code_edit(_script_edit, FountainHighlighterCls.new())
	_autocomplete = FountainAutocompleteCls.new()
func _refresh_autocomplete_index() -> void:
	if _autocomplete_debounce_timer != null:
		_autocomplete_debounce_timer.stop()
	_autocomplete_delta_dirty = false
	if _autocomplete != null:
		var active_key: String = (
			_get_beat_key(_current_beat) if not _current_beat.is_empty() else ""
		)
		_autocomplete.call(&"rebuild_base_index", _project, active_key, _get_active_beat_editor_body())
func _switch_autocomplete_beat(beat_key: String, active_text: String) -> void:
	if _autocomplete_debounce_timer != null:
		_autocomplete_debounce_timer.stop()
	_autocomplete_delta_dirty = false
	if _autocomplete != null:
		_autocomplete.call(&"switch_active_beat", _project, beat_key, active_text)
func _refresh_autocomplete_active_delta(active_text: String) -> void:
	if _autocomplete_debounce_timer != null:
		_autocomplete_debounce_timer.stop()
	_autocomplete_delta_dirty = false
	if _autocomplete != null:
		_autocomplete.call(&"update_active_beat_delta", active_text)
func _schedule_autocomplete_delta_refresh() -> void:
	_autocomplete_delta_dirty = true
	if _autocomplete_debounce_timer != null and _autocomplete_debounce_timer.is_inside_tree():
		_autocomplete_debounce_timer.start()
	else:
		_flush_autocomplete_delta()
func _on_autocomplete_debounce_timeout() -> void:
	_flush_autocomplete_delta()
func _flush_autocomplete_delta() -> void:
	if _autocomplete_debounce_timer != null:
		_autocomplete_debounce_timer.stop()
	if not _autocomplete_delta_dirty:
		return
	_autocomplete_delta_dirty = false
	if _autocomplete != null:
		_autocomplete.call(&"update_active_beat_delta", _get_active_beat_editor_body())
func _on_script_text_changed() -> void:
	if _loading_ui or _auto_editing:
		return
	_last_cycled_line = -1
	_last_cycled_stage = -1
	var cur_text: String = _script_edit.text
	var is_case_only_revert: bool = (
		not _last_script_text.is_empty()
		and cur_text != _last_script_text
		and cur_text.to_upper() == _last_script_text.to_upper()
	)
	if not _ai_draft_active and not is_case_only_revert:
		var cur_line_idx: int = _script_edit.get_caret_line()
		var on_divider: bool = (
			_continuous_mode
			and ScreenplayModelCls.is_continuous_beat_divider(_script_edit.get_line(cur_line_idx))
		)
		if not on_divider:
			_auto_editing = true
			FountainSmartFormatCls.apply_auto_uppercase(_script_edit)
			_auto_editing = false
	_last_script_text = _script_edit.text
	_mark_dirty(3)
	if _continuous_mode and _continuous_divider_error:
		var recheck: Dictionary = ScreenplayModelCls.split_continuous_buffer(
			_script_edit.text, _filtered_beats
		)
		if bool(recheck.get("ok", false)):
			_clear_continuous_divider_error()
			_continuous_last_valid_text = _script_edit.text
			_set_status(Loc.t("script_continuous_recovered_status"), false)
	if _is_editor_find_bar_open():
		_refresh_editor_find_matches(false)
	if not _ai_draft_active:
		_schedule_autocomplete_delta_refresh()
		_request_script_completion(false)
func _request_script_completion(forced: bool) -> void:
	if _loading_ui or _ai_draft_active or _current_beat.is_empty():
		return
	_completion_forced = forced
	_script_edit.request_code_completion(forced)
func _on_code_completion_requested() -> void:
	var forced: bool = _completion_forced
	_completion_forced = false
	if _loading_ui or _ai_draft_active or _autocomplete == null:
		_script_edit.cancel_code_completion()
		return
	_autocomplete.call(&"populate_code_edit", _script_edit, forced)

## Handles Cmd/Ctrl+S, Ctrl+Space, Tab/Shift+Tab cycling, and smart Enter inside `_script_edit`.
func _on_script_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.is_command_or_control_pressed() and key_ev.keycode == KEY_S:
		_flush_all_dirty()
		_script_edit.accept_event()
		return
	if key_ev.ctrl_pressed and key_ev.keycode == KEY_SPACE:
		_flush_autocomplete_delta()
		_request_script_completion(true)
		_script_edit.accept_event()
		return
	if key_ev.keycode == KEY_ESCAPE and not key_ev.ctrl_pressed and not key_ev.alt_pressed:
		_handle_editor_escape(true)
		_script_edit.accept_event()
		return
	if not _script_edit.get_code_completion_options().is_empty():
		return
	if TextEditFocusHelperCls.handle_ctrl_tab_escape(key_ev, _script_edit):
		return
	if key_ev.keycode == KEY_TAB and not key_ev.ctrl_pressed and not key_ev.alt_pressed:
		_apply_line_format(FountainSmartFormatCls.compute_next_stage_for_edit(
			_script_edit, _last_cycled_line, _last_cycled_stage, key_ev.shift_pressed
		))
		_script_edit.accept_event()
	elif (
		(key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER)
		and not key_ev.ctrl_pressed and not key_ev.alt_pressed and not key_ev.shift_pressed
		and FountainSmartFormatCls.apply_smart_enter(_script_edit)
	):
		_last_cycled_line = -1
		_last_cycled_stage = -1
		_script_edit.accept_event()


## Routes `Ctrl+F` to the in-editor find bar when editing, or navigator search when in outline.
func _handle_find_shortcut() -> bool:
	var vp: Viewport = get_viewport()
	var focus_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var focus_in_outline: bool = (
		focus_owner != null
		and (focus_owner == _outline_panel or _outline_panel.is_ancestor_of(focus_owner))
	)
	if focus_in_outline and _search_edit.is_visible_in_tree():
		return ShortcutHelperCls.focus_search_field(_search_edit)
	if _script_edit.is_visible_in_tree():
		return _open_editor_find_bar()
	return _focus_navigator_search(true)


## Expands `OutlinePanel` when requested and focuses the navigator `SearchEdit` field.
func _focus_navigator_search(expand_outline: bool) -> bool:
	if expand_outline and _outline_panel != null and not _outline_panel.visible:
		if _outline_toggle_btn != null and not _outline_toggle_btn.button_pressed:
			_outline_toggle_btn.button_pressed = true
		if not _outline_panel.visible:
			_outline_panel.visible = true
			call_deferred(&"_update_editor_column_margins")
	return ShortcutHelperCls.focus_search_field(_search_edit)


## Returns true while the collapsible in-editor find and replace bar is visible.
func _is_editor_find_bar_open() -> bool:
	return _editor_find_bar != null and _editor_find_bar.visible


## Opens the in-editor find bar above `ScriptEdit`, pre-filling single-line selection if any.
func _open_editor_find_bar() -> bool:
	if not _script_edit.is_visible_in_tree():
		return false
	var sel: String = _script_edit.get_selected_text()
	if not sel.is_empty():
		var sel_from_line: int = _script_edit.get_selection_from_line()
		var sel_from_col: int = _script_edit.get_selection_from_column()
		var first_line: String = sel.replace("\r\n", "\n").split("\n")[0]
		if not first_line.is_empty():
			_find_query_edit.text = first_line
		_script_edit.set_caret_line(sel_from_line)
		_script_edit.set_caret_column(sel_from_col)
	_editor_find_bar.visible = true
	_find_query_edit.grab_focus()
	_find_query_edit.select_all()
	_refresh_editor_find_matches(true)
	return true


## Clears editor search highlights, hides the in-editor find bar, and optionally refocuses editor.
func _close_editor_find_bar(refocus_script: bool) -> void:
	EditorFindHelperCls.clear_highlights(_script_edit)
	_find_matches.clear()
	_find_match_idx = -1
	if _editor_find_bar != null:
		_editor_find_bar.visible = false
	_update_editor_find_count_label()
	if refocus_script and _script_edit.is_visible_in_tree():
		_script_edit.grab_focus()


## Enforces layered Escape order: completion -> AI draft -> find bar -> search -> exit editor.
func _handle_editor_escape(from_script_edit: bool) -> bool:
	if _script_edit.has_focus() and not _script_edit.get_code_completion_options().is_empty():
		_script_edit.cancel_code_completion()
		return true
	if _ai_draft_active:
		_on_ai_draft_pressed()
		return true
	if _is_editor_find_bar_open():
		_close_editor_find_bar(true)
		return true
	if not from_script_edit and ShortcutHelperCls.clear_and_blur_search(_search_edit):
		return true
	if from_script_edit or _script_edit.has_focus():
		TextEditFocusHelperCls.move_focus(_script_edit, false)
		return true
	return false


## Recomputes matches and highlights in `_script_edit` for the current find query.
func _refresh_editor_find_matches(select_nearest: bool) -> void:
	var query: String = _find_query_edit.text
	var match_case: bool = _find_case_btn.button_pressed
	EditorFindHelperCls.sync_highlights(_script_edit, query, match_case)
	_find_matches = EditorFindHelperCls.find_all_matches(_script_edit, query, match_case)
	if _find_matches.is_empty():
		_find_match_idx = -1
	elif select_nearest:
		var c_line: int = _script_edit.get_caret_line()
		var c_col: int = _script_edit.get_caret_column()
		if _script_edit.has_selection():
			c_line = _script_edit.get_selection_from_line()
			c_col = _script_edit.get_selection_from_column()
		_find_match_idx = EditorFindHelperCls.find_nearest_match_index(
			_find_matches, c_line, c_col
		)
		EditorFindHelperCls.select_match(_script_edit, _find_matches[_find_match_idx])
	else:
		_find_match_idx = clampi(_find_match_idx, 0, _find_matches.size() - 1)
	_update_editor_find_count_label()


## Updates the match counter label and disables replace buttons when no matches exist.
func _update_editor_find_count_label() -> void:
	if _find_match_count_lbl == null:
		return
	var total: int = _find_matches.size()
	var current_num: int = (_find_match_idx + 1) if (_find_match_idx >= 0 and total > 0) else 0
	_find_match_count_lbl.text = Loc.t("script_find_count_fmt") % [current_num, total]
	var has_matches: bool = total > 0
	_find_prev_btn.disabled = not has_matches
	_find_next_btn.disabled = not has_matches
	_find_replace_btn.disabled = not has_matches
	_find_replace_all_btn.disabled = not has_matches


## Steps forward (`delta = 1`) or backward (`delta = -1`) through in-editor find matches.
func _step_editor_find_match(delta: int) -> void:
	if _find_matches.is_empty():
		_refresh_editor_find_matches(true)
		return
	var count: int = _find_matches.size()
	if _find_match_idx < 0 or _find_match_idx >= count:
		_find_match_idx = 0 if delta >= 0 else count - 1
	else:
		_find_match_idx = (_find_match_idx + delta + count) % count
	EditorFindHelperCls.select_match(_script_edit, _find_matches[_find_match_idx])
	_update_editor_find_count_label()


## Replaces the active find match in a single undo-safe complex operation and selects the next.
func _replace_current_editor_match() -> void:
	if _current_beat.is_empty() or _find_matches.is_empty():
		return
	var idx: int = clampi(_find_match_idx, 0, _find_matches.size() - 1)
	var match_info: Dictionary = _find_matches[idx]
	_auto_editing = true
	var replaced: bool = EditorFindHelperCls.replace_match_undo_safe(
		_script_edit, match_info, _find_replace_edit.text
	)
	_auto_editing = false
	if not replaced:
		return
	_last_script_text = _script_edit.text
	_mark_dirty(3)
	_schedule_autocomplete_delta_refresh()
	_refresh_editor_find_matches(true)


## Replaces all find matches in one undo-safe complex operation so Ctrl+Z reverts them together.
func _replace_all_editor_matches() -> void:
	if _current_beat.is_empty() or _find_matches.is_empty():
		return
	_auto_editing = true
	var count: int = EditorFindHelperCls.replace_all_undo_safe(
		_script_edit, _find_matches, _find_replace_edit.text
	)
	_auto_editing = false
	if count <= 0:
		return
	_last_script_text = _script_edit.text
	_mark_dirty(3)
	_schedule_autocomplete_delta_refresh()
	_refresh_editor_find_matches(false)


func _on_find_query_changed(_new_text: String) -> void:
	_refresh_editor_find_matches(true)


func _on_find_case_toggled(_toggled_on: bool) -> void:
	_refresh_editor_find_matches(true)


func _on_find_query_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.keycode == KEY_ESCAPE and not key_ev.ctrl_pressed and not key_ev.alt_pressed:
		_handle_editor_escape(false)
		_find_query_edit.accept_event()
		return
	if (
		(key_ev.keycode == KEY_ENTER or key_ev.keycode == KEY_KP_ENTER)
		and not key_ev.ctrl_pressed and not key_ev.alt_pressed
	):
		_step_editor_find_match(-1 if key_ev.shift_pressed else 1)
		_find_query_edit.accept_event()


func _on_find_replace_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	if key_ev.keycode == KEY_ESCAPE and not key_ev.ctrl_pressed and not key_ev.alt_pressed:
		_handle_editor_escape(false)
		_find_replace_edit.accept_event()

## Switches to Beat Studio tab (or focuses its cell in split view) for the current beat.
func _on_jump_to_table_pressed() -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _current_beat.is_empty():
		return
	_flush_all_dirty()
	var ch_id: String = str(_current_beat.get("chapter_id", ""))
	var coord_key: String = str(_current_beat.get("coord", ""))
	if not ch_id.is_empty():
		DataStore.set_active_chapter(pid, ch_id, SOURCE_TAB)
	Events.focus_beat_in_studio.emit(pid, ch_id, coord_key)

## Populates the compact Replace / Append selector while preserving the current choice.
func _populate_draft_mode_options() -> void:
	var prev_mode: String = _get_selected_draft_mode()
	_ai_draft_mode_opt.clear()
	_ai_draft_mode_opt.add_item(Loc.t("script_ai_mode_replace"))
	_ai_draft_mode_opt.set_item_metadata(0, "replace")
	_ai_draft_mode_opt.add_item(Loc.t("script_ai_mode_append"))
	_ai_draft_mode_opt.set_item_metadata(1, "append")
	_ai_draft_mode_opt.select(1 if prev_mode == "append" else 0)
	ThemeBuilder.sync_option_tooltip(_ai_draft_mode_opt)

## Returns the currently selected AI draft mode (`"replace"` or `"append"`).
func _get_selected_draft_mode() -> String:
	var idx: int = _ai_draft_mode_opt.selected
	if idx >= 0 and idx < _ai_draft_mode_opt.item_count:
		return str(_ai_draft_mode_opt.get_item_metadata(idx))
	return "replace"

## Assembles streamed AI output according to active Replace or Append draft mode.
func _assemble_draft_output(final_trim: bool) -> String:
	var raw_buf: String = _ai_draft_buffer_buf.to_text()
	var buf: String = raw_buf.strip_edges() if final_trim else raw_buf
	if _ai_draft_mode == "append" and not _ai_draft_prefix.is_empty():
		return _ai_draft_prefix if (final_trim and buf.is_empty()) else _ai_draft_prefix + "\n\n" + buf
	return buf

## Restores pre-draft text when a Replace or Append draft is cancelled or errors mid-stream.
func _restore_replace_prefix_if_active() -> void:
	if _ai_editor_initialized and (_continuous_mode or _get_beat_key(_current_beat) == _ai_draft_key):
		var restore_text: String = (
			_ai_draft_original_text
			if _ai_draft_original_text.strip_edges() == _ai_draft_prefix
			else _ai_draft_prefix
		)
		if _continuous_mode:
			_replace_beat_body_in_continuous_editor(_ai_draft_key, restore_text)
			_dirty_script = not _collect_continuous_dirty_overrides().is_empty()
		else:
			_loading_ui = true
			_script_edit.text = restore_text
			_loading_ui = false
			_dirty_script = false
		_refresh_preview()

## Resets active AI draft state and rolls back editor text without saving or post-gen sync.
func _reset_cancelled_ai_draft() -> void:
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	_ai_pending_tokens_buf.clear()
	_ai_draft_buffer_buf.clear()
	_ai_draft_active = false
	_ai_repair_active = false
	_truncation_warning = ""
	_sync_offline_ui()
	FocusLifecycleCls.set_button_async_busy(_send_edited_prompt_btn, false)
	_diag_panel.set_ai_busy(false)
	_restore_replace_prefix_if_active()
	_ai_editor_initialized = false
	_ai_draft_original_text = ""
	_set_status(Loc.t("script_ai_draft_cancelled"), false)
	_refresh_preview()

## Starts or stops streaming an AI-drafted Fountain scene for the currently selected beat.
func _on_ai_draft_pressed() -> void:
	if _ai_draft_active:
		_reset_cancelled_ai_draft()
		AIBackend.stop_generation()
		return
	_start_ai_draft(
		_ai_steering_drawer.visible and _steering_prompt_edited
		and not _prompt_preview_edit.text.strip_edges().is_empty()
	)

## Dispatches drafting from the steering drawer using the edited prompt when modified.
func _on_send_edited_prompt_pressed() -> void:
	if _ai_draft_active:
		return
	var has_prompt: bool = not _prompt_preview_edit.text.strip_edges().is_empty()
	_start_ai_draft(_steering_prompt_edited and has_prompt)

## Toggles the collapsible steering and prompt preview drawer.
func _on_ai_steer_toggled(pressed: bool) -> void:
	var was_visible: bool = _ai_steering_drawer.visible
	var vp: Viewport = get_viewport()
	var focus_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var focus_in_drawer: bool = (
		focus_owner != null
		and (focus_owner == _ai_steering_drawer or _ai_steering_drawer.is_ancestor_of(focus_owner))
	)
	_ai_steering_drawer.visible = pressed and not _current_beat.is_empty()
	if _ai_steering_drawer.visible:
		if _prompt_preview_edit.text.strip_edges().is_empty() or not _steering_prompt_edited:
			_refresh_steering_prompt_preview()
		FocusLifecycleCls.focus_control(_steering_note_edit)
	else:
		if _steering_debounce_timer != null:
			_steering_debounce_timer.stop()
		if was_visible and focus_in_drawer:
			FocusLifecycleCls.focus_control(_ai_steer_toggle_btn)

## Submits the active steering prompt when Enter is pressed in `_steering_note_edit`.
func _on_steering_note_submitted(new_text: String) -> void:
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	if _ai_draft_active:
		return
	if not _current_beat.is_empty():
		_steering_notes_by_beat[_get_beat_key(_current_beat)] = new_text
	_on_send_edited_prompt_pressed()

## Stores per-beat steering note in memory and schedules a debounced prompt preview refresh.
func _on_steering_note_changed(new_text: String) -> void:
	if _loading_ui or _current_beat.is_empty():
		return
	_steering_notes_by_beat[_get_beat_key(_current_beat)] = new_text
	if _ai_steering_drawer.visible and not _steering_prompt_edited:
		_schedule_steering_prompt_refresh()

## Schedules or immediately runs a debounced steering prompt preview refresh.
func _schedule_steering_prompt_refresh() -> void:
	if not _ai_steering_drawer.visible or _steering_prompt_edited:
		if _steering_debounce_timer != null:
			_steering_debounce_timer.stop()
		return
	if _steering_debounce_timer != null:
		_steering_debounce_timer.start()
	else:
		_refresh_steering_prompt_preview()

## Refreshes the steering prompt preview after the typing debounce interval expires.
func _on_steering_debounce_timeout() -> void:
	if not _ai_steering_drawer.visible or _steering_prompt_edited:
		return
	_refresh_steering_prompt_preview()

## Marks prompt preview as manually edited when the writer modifies its text.
func _on_prompt_preview_changed() -> void:
	if _loading_ui:
		return
	_steering_prompt_edited = true
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()

## Rebuilds the prompt preview from current beat, chapter context, and steering note.
func _on_refresh_prompt_pressed() -> void:
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	_invalidate_beat_draft_payload_cache()
	_refresh_steering_prompt_preview()

## Updates prompt preview when Replace / Append mode changes while drawer is open.
func _on_ai_draft_mode_selected(_index: int) -> void:
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	_invalidate_beat_draft_payload_cache()
	if _ai_steering_drawer.visible and not _steering_prompt_edited:
		_refresh_steering_prompt_preview()

## Clears the cached base beat draft payload so the next prompt assembly rebuilds fresh context.
func _invalidate_beat_draft_payload_cache() -> void:
	_beat_draft_payload_cache_valid = false
	_beat_draft_payload_cache.clear()
	_beat_draft_payload_cache_beat_key = ""
	_beat_draft_payload_cache_mode = ""
	_beat_draft_payload_cache_lang = ""

## Collects bible, chapter metadata, and beat-aligned chapter context for AI drafting.
func _build_beat_draft_payload(mode: String) -> Dictionary:
	var beat_key: String = _get_beat_key(_current_beat)
	var lang: String = DataStore.language
	var base_payload: Dictionary = {}
	if (
		_beat_draft_payload_cache_valid
		and _beat_draft_payload_cache_beat_key == beat_key
		and _beat_draft_payload_cache_mode == mode
		and _beat_draft_payload_cache_lang == lang
		and not _beat_draft_payload_cache.is_empty()
	):
		base_payload = _beat_draft_payload_cache
	else:
		var bible_var: Variant = _project.get("bible")
		var bible: Dictionary = bible_var if bible_var is Dictionary else {}
		var ch_title: String = str(_current_beat.get("chapter_title", "Chapter"))
		var ch_propp: Dictionary = {}
		var craft_lens_id: String = "none"
		var include_examples: bool = false
		var ch_idx: int = ProjectSchemaCls.find_chapter_index(
			_project, str(_current_beat.get("chapter_id", ""))
		)
		var chs_var: Variant = _project.get("chapters")
		if ch_idx >= 0 and chs_var is Array and ch_idx < (chs_var as Array).size():
			var ch_v: Variant = (chs_var as Array)[ch_idx]
			if ch_v is Dictionary:
				var ch_d: Dictionary = ch_v
				var p_v: Variant = ch_d.get("propp")
				if p_v is Dictionary:
					ch_propp = p_v
				craft_lens_id = str(ch_d.get("craft_lens_id", "none"))
				include_examples = bool(ch_d.get("include_beat_examples", false))
		var ch_ctx: Dictionary = ScreenplayModelCls.build_chapter_draft_context(
			_project, _current_beat, mode, lang
		)
		base_payload = {
			"bible": bible,
			"chapter_title": ch_title,
			"chapter_propp": ch_propp,
			"craft_lens_id": craft_lens_id,
			"include_examples": include_examples,
			"chapter_context": ch_ctx
		}
		_beat_draft_payload_cache = base_payload
		_beat_draft_payload_cache_beat_key = beat_key
		_beat_draft_payload_cache_mode = mode
		_beat_draft_payload_cache_lang = lang
		_beat_draft_payload_cache_valid = true
	var base_ctx: Dictionary = base_payload["chapter_context"] as Dictionary
	var ch_ctx_out: Dictionary = base_ctx.duplicate(false)
	var steer_note: String = str(
		_steering_notes_by_beat.get(beat_key, "")
	).strip_edges()
	if not steer_note.is_empty():
		ch_ctx_out["steering_note"] = steer_note
	else:
		ch_ctx_out.erase("steering_note")
	ch_ctx_out["one_page_gdd"] = ProjectSchemaCls.normalize_one_page_gdd(
		_project.get("one_page_gdd"), str(_project.get("title", ""))
	)
	var out: Dictionary = base_payload.duplicate(false)
	out["chapter_context"] = ch_ctx_out
	return out

## Formats a `{"system", "user"}` prompt dictionary with standard section headers.
static func _format_prompt_pair(prompts: Dictionary) -> String:
	return "=== SYSTEM ===\n%s\n\n=== USER ===\n%s" % [
		str(prompts.get("system", "")),
		str(prompts.get("user", ""))
	]


## Applies or removes Offline Mode primary button prominence on `btn`.
func _apply_offline_prominence(btn: Button, prominent: bool) -> void:
	if btn == null:
		return
	if prominent:
		btn.add_theme_stylebox_override(
			&"normal",
			ThemeBuilder.make_flat_box(Color(0.13, 0.45, 0.28, 1.0), ThemeBuilder.STATUS_OK, 4, 8, 4)
		)
		btn.add_theme_stylebox_override(
			&"hover",
			ThemeBuilder.make_flat_box(Color(0.16, 0.54, 0.34, 1.0), ThemeBuilder.STATUS_OK, 4, 8, 4)
		)
		btn.add_theme_stylebox_override(
			&"pressed",
			ThemeBuilder.make_flat_box(Color(0.11, 0.39, 0.24, 1.0), ThemeBuilder.STATUS_OK, 4, 8, 4)
		)
		btn.add_theme_stylebox_override(
			&"focus",
			ThemeBuilder.make_flat_box(Color(0.13, 0.45, 0.28, 1.0), ThemeBuilder.FOCUS_RING, 4, 8, 4)
		)
	else:
		for style_name: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
			btn.remove_theme_stylebox_override(style_name)


## Syncs Screenplay AI/Copy Prompt button labels, tooltips, and prominence for Offline Mode.
func _sync_offline_ui() -> void:
	var is_offline: bool = (DataStore.provider == "offline")
	if _ai_draft_active:
		_ai_draft_btn.text = Loc.t("script_stop_ai_btn")
		_ai_draft_btn.tooltip_text = ""
	elif is_offline:
		_ai_draft_btn.text = Loc.t("script_copy_prompt_btn")
		_ai_draft_btn.tooltip_text = Loc.t("script_copy_prompt_tip")
	else:
		_ai_draft_btn.text = Loc.t("script_ai_draft_btn")
		_ai_draft_btn.tooltip_text = ""
	_copy_prompt_btn.text = Loc.t("copy_prompt_btn")
	_copy_prompt_btn.tooltip_text = Loc.t("script_copy_prompt_tip")
	_apply_offline_prominence(_copy_prompt_btn, is_offline)
	_send_edited_prompt_btn.text = (
		Loc.t("script_copy_edited_prompt_btn")
		if is_offline else Loc.t("script_ai_draft_prompt_btn")
	)
	_send_edited_prompt_btn.tooltip_text = (
		Loc.t("script_copy_edited_prompt_tip") if is_offline else ""
	)
	if _diag_panel != null:
		_diag_panel.sync_offline_state(is_offline)


## Updates Screenplay offline controls when the active AI provider changes.
func _on_provider_changed(_provider: String, _model: String) -> void:
	_sync_offline_ui()


## Assembles the current beat's formatted `=== SYSTEM ===` / `=== USER ===` prompt text.
func _build_current_screenplay_prompt_text() -> String:
	if _current_beat.is_empty() or _project.is_empty():
		return ""
	var payload: Dictionary = _build_beat_draft_payload(_get_selected_draft_mode())
	var prompts: Dictionary = AIBackend.build_screenplay_beat_prompt(
		_current_beat,
		str(payload["chapter_title"]),
		payload["bible"] as Dictionary,
		_get_active_beat_editor_body().strip_edges(),
		DataStore.language,
		payload["chapter_propp"] as Dictionary,
		str(payload["craft_lens_id"]),
		bool(payload["include_examples"]),
		payload["chapter_context"] as Dictionary
	)
	return _format_prompt_pair(prompts)


## Copies the assembled (or edited) Steering Panel prompt to clipboard for external chat.
func _on_copy_prompt_pressed() -> void:
	if _current_beat.is_empty() or _project.is_empty():
		return
	if _prompt_preview_edit.text.strip_edges().is_empty() or not _steering_prompt_edited:
		_refresh_steering_prompt_preview()
	var prompt_text: String = _prompt_preview_edit.text
	if prompt_text.strip_edges().is_empty():
		return
	DisplayServer.clipboard_set(prompt_text)
	_set_status(Loc.t("status_prompt_copied_fmt") % prompt_text.length(), false)


## Populates `_prompt_preview_edit` with the assembled system/user prompt for the active beat.
func _refresh_steering_prompt_preview() -> void:
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	if _current_beat.is_empty() or _project.is_empty():
		_loading_ui = true
		_prompt_preview_edit.text = ""
		_steering_preview_assign_calls += 1
		_loading_ui = false
		_steering_prompt_edited = false
		return
	var assembled: String = _build_current_screenplay_prompt_text()
	_loading_ui = true
	_prompt_preview_edit.text = assembled
	_steering_preview_assign_calls += 1
	_loading_ui = false
	_steering_prompt_edited = false

## Begins streaming an AI scene draft, or copies the assembled prompt in Offline Mode.
func _start_ai_draft(use_edited_prompt: bool) -> void:
	if _continuous_mode:
		_sync_active_beat_from_caret()
	if _steering_debounce_timer != null:
		_steering_debounce_timer.stop()
	if _current_beat.is_empty() or _project.is_empty():
		return
	if DataStore.provider == "offline":
		_flush_all_dirty()
		if not _ai_steering_drawer.visible:
			_ai_steer_toggle_btn.set_pressed_no_signal(true)
			_ai_steering_drawer.visible = true
		var preserve_preview: bool = (
			(use_edited_prompt or _steering_prompt_edited)
			and not _prompt_preview_edit.text.strip_edges().is_empty()
		)
		if not preserve_preview:
			_refresh_steering_prompt_preview()
		var prompt_text: String = _prompt_preview_edit.text
		if prompt_text.strip_edges().is_empty():
			return
		DisplayServer.clipboard_set(prompt_text)
		_set_status(Loc.t("status_prompt_copied_fmt") % prompt_text.length(), false, true)
		return
	if not use_edited_prompt and not AIBackend.has_method(METHOD_AI_DRAFT):
		_set_status("AI draft backend method not available yet", true)
		return
	if not _can_leave_continuous_buffer():
		return
	_flush_all_dirty()
	AIBackend.stop_generation()
	_ai_draft_active = true
	_ai_repair_active = false
	_truncation_warning = ""
	_ai_draft_mode = _get_selected_draft_mode()
	_ai_draft_key = _get_beat_key(_current_beat)
	_ai_draft_seq = str(_current_beat.get("seq_code", ""))
	_ai_draft_beat = _current_beat.duplicate(true)
	var active_body: String = _get_active_beat_editor_body()
	_ai_draft_original_text = active_body
	_ai_draft_prefix = active_body.strip_edges()
	_ai_draft_buffer = ""
	_ai_pending_tokens = ""
	_ai_editor_initialized = false
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	_ai_draft_btn.text = Loc.t("script_stop_ai_btn")
	FocusLifecycleCls.set_button_async_busy(
		_send_edited_prompt_btn, true,
		[_ai_draft_btn, _prompt_preview_edit, _steering_note_edit, _script_edit]
	)
	_set_status("Drafting SEQ. %s..." % _ai_draft_seq, false)
	if use_edited_prompt:
		var parsed: Dictionary = AIBackend.parse_stage3_prompt(_prompt_preview_edit.text)
		AIBackend.generate_from_prompts(
			str(parsed.get("system", "")),
			str(parsed.get("user", "")),
			0.72,
			"screenplay"
		)
		return
	var payload: Dictionary = _build_beat_draft_payload(_ai_draft_mode)
	AIBackend.call(
		METHOD_AI_DRAFT,
		_current_beat,
		str(payload["chapter_title"]),
		payload["bible"] as Dictionary,
		_ai_draft_prefix,
		DataStore.language,
		payload["chapter_propp"] as Dictionary,
		str(payload["craft_lens_id"]),
		bool(payload["include_examples"]),
		payload["chapter_context"] as Dictionary
	)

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

	var did_rebuild_list: bool = false
	if need_project or need_structure:
		if need_locale:
			_invalidate_full_preview_cache()
			_apply_localization(false)
			if _review_dialog != null:
				_review_dialog.apply_localization()
		if (
			not need_project
			and need_chapter
			and not _scope_chapter_id.is_empty()
			and not pending_ch.is_empty()
		):
			_scope_chapter_id = pending_ch
		_reload_project(DataStore.active_project_id, need_project)
		did_rebuild_list = true
	elif need_chapter:
		var scope_changed: bool = (
			not _scope_chapter_id.is_empty()
			and not pending_ch.is_empty()
			and _scope_chapter_id != pending_ch
		)
		if scope_changed:
			_scope_chapter_id = pending_ch
			if need_locale:
				_invalidate_full_preview_cache()
				_apply_localization(true)
				if _review_dialog != null:
					_review_dialog.apply_localization()
			else:
				_populate_scope_options()
				_rebuild_beat_list(false)
			did_rebuild_list = true

	if need_locale and not did_rebuild_list:
		_invalidate_full_preview_cache()
		_apply_localization(true)
		if _review_dialog != null:
			_review_dialog.apply_localization()


## Reloads project/chapter or toggles language on global events, deferring while hidden.
func _on_project_opened(project_id: String) -> void:
	_flush_all_dirty()
	_structure_dirty = false
	_chapter_dirty = false
	_pending_chapter_id = ""
	if not is_visible_in_tree():
		_project_dirty = true
		return
	_project_dirty = false
	_reload_project(project_id, true)
func _on_project_structure_changed(project_id: String, source_tab: String) -> void:
	if project_id != DataStore.active_project_id or source_tab == SOURCE_TAB:
		return
	if not is_visible_in_tree():
		_structure_dirty = true
		return
	_structure_dirty = false
	_reload_project(project_id, false, source_tab != "history")
func _on_active_chapter_changed(project_id: String, chapter_id: String) -> void:
	if project_id != DataStore.active_project_id:
		return
	if not is_visible_in_tree():
		_chapter_dirty = true
		_pending_chapter_id = chapter_id
		return
	if not _project.is_empty() and not chapter_id.is_empty():
		_project["active_chapter_id"] = chapter_id
	if not _scope_chapter_id.is_empty() and _scope_chapter_id != chapter_id:
		_flush_all_dirty()
		_scope_chapter_id = chapter_id
		_invalidate_page_estimate_cache()
		_invalidate_full_preview_cache()
		_populate_scope_options()
		_rebuild_beat_list(false)
		if _preview_full_mode:
			_refresh_preview(false)
		_refresh_page_estimate()
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_locale_dirty = true
		return
	_locale_dirty = false
	_invalidate_full_preview_cache()
	_invalidate_beat_draft_payload_cache()
	_apply_localization(true)
	if (
		_ai_steering_drawer != null
		and _ai_steering_drawer.visible
		and not _steering_prompt_edited
		and not _current_beat.is_empty()
		and not _project.is_empty()
	):
		_refresh_steering_prompt_preview()
	if _review_dialog != null:
		_review_dialog.apply_localization()
	if _export_validation_dialog != null:
		_export_validation_dialog.apply_localization()
func _on_history_changed(_project_id: String) -> void:
	var has_proj: bool = not DataStore.active_project_id.is_empty()
	_history_undo_btn.disabled = not (has_proj and DataStore.history.can_undo())
func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		if not _reparenting:
			_on_flush_pending_edits_requested()
	else:
		_flush_deferred_state()
## Opens a specific beat requested by Beat Studio, flushing dirty edits and switching scope.
func _on_open_beat_in_script(
	project_id: String,
	chapter_id: String,
	coord_key: String,
	beat_uid: String
) -> void:
	_flush_all_dirty()
	_flush_deferred_state()
	var target_pid: String = project_id if not project_id.is_empty() else DataStore.active_project_id
	if target_pid.is_empty():
		return
	if _project.is_empty() or str(_project.get("id", "")) != target_pid:
		_reload_project(target_pid, false)
	else:
		var prev_updated_ts: float = float(_project.get("updated_ts", 0.0))
		var prev_updated_at: String = str(_project.get("updated_at", ""))
		_project = DataStore.load_project(target_pid)
		var next_updated_ts: float = float(_project.get("updated_ts", 0.0))
		var next_updated_at: String = str(_project.get("updated_at", ""))
		if (
			_structure_dirty
			or prev_updated_ts != next_updated_ts
			or prev_updated_at != next_updated_at
		):
			_structure_dirty = false
			_invalidate_page_estimate_cache()
			_invalidate_full_preview_cache()
			_invalidate_beat_draft_payload_cache()
			if _autocomplete != null:
				_autocomplete.call(&"invalidate_base_cache")
	if not _search_edit.text.is_empty():
		if _search_debounce_timer != null:
			_search_debounce_timer.stop()
		_search_edit.text = ""
	if not _scope_chapter_id.is_empty() and not chapter_id.is_empty() and _scope_chapter_id != chapter_id:
		_scope_chapter_id = chapter_id
		_populate_scope_options()
	_rebuild_beat_list(false, false, false, true)
	var target_idx: int = _find_filtered_beat_index(chapter_id, coord_key, beat_uid)
	if target_idx < 0 and not _scope_chapter_id.is_empty():
		_scope_chapter_id = ""
		_populate_scope_options()
		_rebuild_beat_list(false, false, false, true)
		target_idx = _find_filtered_beat_index(chapter_id, coord_key, beat_uid)
	if target_idx >= 0 and target_idx < _filtered_beats.size():
		_title_page_selected = false
		_beat_list.select(target_idx + BEAT_LIST_OFFSET)
		_beat_list.ensure_current_is_visible()
		if _continuous_mode:
			_load_continuous_buffer(_get_beat_key(_filtered_beats[target_idx]))
		else:
			_load_beat_into_editor(_filtered_beats[target_idx])
		if _script_edit.is_visible_in_tree():
			_script_edit.grab_focus()
	elif not _filtered_beats.is_empty():
		_title_page_selected = false
		_beat_list.select(BEAT_LIST_OFFSET)
		_beat_list.ensure_current_is_visible()
		if _continuous_mode:
			_load_continuous_buffer(_get_beat_key(_filtered_beats[0]))
		else:
			_load_beat_into_editor(_filtered_beats[0])
## Finds a beat index in `_filtered_beats` by `beat_uid` first, then `(chapter_id, coord_key)`.
func _find_filtered_beat_index(chapter_id: String, coord_key: String, beat_uid: String) -> int:
	if not beat_uid.is_empty():
		for i: int in range(_filtered_beats.size()):
			if str(_filtered_beats[i].get("beat_uid", "")).strip_edges() == beat_uid:
				return i
	if not coord_key.is_empty():
		for i: int in range(_filtered_beats.size()):
			var b: Dictionary = _filtered_beats[i]
			if str(b.get("coord", "")) == coord_key:
				if chapter_id.is_empty() or str(b.get("chapter_id", "")) == chapter_id:
					return i
	return -1
func _on_flush_pending_edits_requested() -> void:
	_flush_all_dirty()

## Displays thinking indicator while a reasoning model plans before emitting text.
func _on_thinking_started(_model_name: String) -> void:
	if not _ai_draft_active:
		return
	_set_status(Loc.t("thinking_lbl"), false)

## Buffers streamed AI tokens and flushes them in short batches to `_script_edit`.
func _on_token_received(token: String) -> void:
	if not _ai_draft_active:
		return
	if _ai_draft_buffer_buf.is_empty():
		_set_status(Loc.t("streaming_lbl"), false)
	_ai_draft_buffer_buf.append(token)
	_ai_pending_tokens_buf.append(token)
	if _ai_flush_timer != null and _ai_flush_timer.is_stopped():
		_ai_flush_timer.start()
func _flush_pending_ai_tokens() -> void:
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	if _ai_pending_tokens_buf.is_empty():
		return
	var delta: String = _ai_pending_tokens_buf.take_text()
	if _continuous_mode:
		_ai_editor_initialized = true
		var draft_text: String = _ai_draft_buffer_buf.to_text()
		var next_body: String = (
			_ai_draft_prefix + "\n\n" + draft_text
			if (_ai_draft_mode == "append" and not _ai_draft_prefix.is_empty())
			else draft_text
		)
		if _replace_beat_body_in_continuous_editor(_ai_draft_key, next_body):
			_dirty_script = true
			_schedule_preview_refresh()
		return
	if _get_beat_key(_current_beat) != _ai_draft_key:
		return
	_loading_ui = true
	if not _ai_editor_initialized:
		_ai_editor_initialized = true
		var draft_text: String = _ai_draft_buffer_buf.to_text()
		_script_edit.text = (
			_ai_draft_prefix + "\n\n" + draft_text
			if (_ai_draft_mode == "append" and not _ai_draft_prefix.is_empty())
			else draft_text
		)
	else:
		var last_line: int = maxi(0, _script_edit.get_line_count() - 1)
		_script_edit.insert_text(delta, last_line, _script_edit.get_line(last_line).length())
	_loading_ui = false
	_dirty_script = true
	_schedule_preview_refresh()
func _on_generation_truncated(_provider: String, stop_reason: String, max_tokens: int) -> void:
	if not _ai_draft_active:
		return
	_truncation_warning = Loc.t("status_gen_truncated_fmt") % [max_tokens, stop_reason]
	_set_status(_truncation_warning, true, true)
func _on_generation_finished(full_response: String) -> void:
	if not _ai_draft_active:
		return
	_flush_pending_ai_tokens()
	var was_repair: bool = _ai_repair_active
	_ai_draft_active = false
	_ai_repair_active = false
	_ai_editor_initialized = false
	var trunc_msg: String = _truncation_warning
	_truncation_warning = ""
	_sync_offline_ui()
	FocusLifecycleCls.set_button_async_busy(_send_edited_prompt_btn, false)
	_diag_panel.set_ai_busy(false)
	if _ai_draft_buffer_buf.is_empty() and not full_response.is_empty():
		_ai_draft_buffer_buf.set_text(full_response)
	var sanitized_draft: String = DiagnosticsPanelCls.strip_think_blocks(
		_ai_draft_buffer_buf.to_text()
	)
	_ai_draft_buffer_buf.set_text(sanitized_draft)
	var combined: String = _assemble_draft_output(true)
	var beat_scripts: Dictionary = _ensure_beat_scripts_dict()
	beat_scripts[_ai_draft_key] = combined
	var is_active_draft_beat: bool = _get_beat_key(_current_beat) == _ai_draft_key
	if _continuous_mode:
		_replace_beat_body_in_continuous_editor(_ai_draft_key, combined)
		_dirty_script = not _collect_continuous_dirty_overrides().is_empty()
		if not _dirty_script:
			_continuous_last_valid_text = _script_edit.text
	elif is_active_draft_beat:
		if _script_edit.text != combined:
			_loading_ui = true
			_script_edit.text = combined
			_loading_ui = false
		_dirty_script = false
	_ai_draft_original_text = ""
	var pid: String = DataStore.active_project_id
	if not pid.is_empty():
		var prefix_lbl: String = "AI structural repair" if was_repair else "AI draft"
		var label: String = "%s (SEQ. %s)" % [prefix_lbl, _ai_draft_seq]
		DataStore.save_project(
			pid,
			{"script": _project["script"]},
			label,
			SOURCE_TAB
		)
		if trunc_msg.is_empty():
			_set_status(Loc.t("script_saved_fmt") % label, false)
	if not trunc_msg.is_empty():
		_set_status(trunc_msg, true, true)
	_invalidate_beat_draft_payload_cache()
	_patch_page_estimate_cache_beat(_ai_draft_beat, combined)
	_patch_full_preview_cache_beat(_ai_draft_beat)
	if is_active_draft_beat:
		_refresh_autocomplete_active_delta(combined)
	elif _autocomplete != null:
		_autocomplete.call(&"update_cached_beat", _project, _ai_draft_key, combined)
	_refresh_preview(false)
	_refresh_page_estimate()
	if is_active_draft_beat:
		_run_fountain_diagnostics(combined)
	if not was_repair:
		_trigger_post_gen_sync(_ai_draft_beat, combined)
## Builds Fountain validation context from active beat, chapter craft lens, and Game Bible lore.
func _build_fountain_validation_context() -> Dictionary:
	var bible_var: Variant = _project.get("bible")
	var bible: Dictionary = bible_var if bible_var is Dictionary else {}
	var ch: Dictionary = _get_chapter_for_beat(_project, _current_beat)
	var ch_is_propp: bool = (
		str(ch.get("framework_id", "")).strip_edges().to_lower() == "propp"
	)
	var beat_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
		_current_beat.get("framework_meta")
	)
	var beat_is_propp: bool = (str(beat_meta.get("framework_id", "")) == "propp")
	var ch_propp_var: Variant = ch.get("propp")
	var active_propp: Dictionary = (
		ch_propp_var as Dictionary
		if (ch_is_propp or beat_is_propp) and ch_propp_var is Dictionary
		else {}
	)
	return {
		"beat": _current_beat,
		"entities": bible.get("entities", []),
		"strict_user_lore": bool(bible.get("strict_user_lore", false)),
		"propp_archetypes": bible.get("propp_archetypes", {}),
		"propp": active_propp,
		"craft_lens_id": str(ch.get("craft_lens_id", "none"))
	}
func _run_fountain_diagnostics(fountain_text: String) -> void:
	var report: Dictionary = _diag_panel.validate_and_show_fountain(
		fountain_text, _build_fountain_validation_context()
	)
	var has_issues: bool = (
		bool(report.get("has_errors", false))
		or bool(report.get("has_warnings", false))
		or bool(report.get("has_code_fences", false))
		or bool(report.get("has_think_blocks", false))
	)
	_diag_panel.visible = (
		_script_edit.visible and not _current_beat.is_empty() and has_issues
	)
## Streams a single targeted AI repair pass for the active beat's Fountain diagnostics.
func _on_fix_fountain_with_ai_pressed() -> void:
	if _continuous_mode:
		_sync_active_beat_from_caret()
	if _ai_draft_active or _current_beat.is_empty() or _project.is_empty():
		return
	var active_body: String = _get_active_beat_editor_body()
	var current_text: String = active_body.strip_edges()
	if current_text.is_empty():
		return
	var report: Dictionary = _diag_panel.get_last_report()
	if not bool(report.get("has_errors", false)) and not bool(report.get("has_warnings", false)):
		return
	var clean_len: int = DiagnosticsPanelCls.strip_think_blocks(current_text).strip_edges().length()
	var max_chars: int = AIBackend.get_repair_max_draft_chars()
	if clean_len > max_chars:
		_set_status(Loc.t("val_repair_too_long_fmt") % [clean_len, max_chars], true, true)
		return
	if not _can_leave_continuous_buffer():
		return
	_flush_all_dirty()
	var repair_ctx: Dictionary = _build_fountain_validation_context()
	if DataStore.provider == "offline":
		var prompts: Dictionary = AIBackend.PromptBuilder.build_repair_prompt(
			"fountain", current_text, report, repair_ctx, DataStore.language
		)
		var assembled: String = _format_prompt_pair(prompts)
		DisplayServer.clipboard_set(assembled)
		_set_status(Loc.t("status_repair_prompt_copied_fmt") % assembled.length(), false, true)
		return
	AIBackend.stop_generation()
	_ai_draft_active = true
	_ai_repair_active = true
	_truncation_warning = ""
	_ai_draft_mode = "replace"
	_ai_draft_key = _get_beat_key(_current_beat)
	_ai_draft_seq = str(_current_beat.get("seq_code", ""))
	_ai_draft_beat = _current_beat.duplicate(true)
	_ai_draft_original_text = active_body
	_ai_draft_prefix = current_text
	_ai_draft_buffer = ""
	_ai_pending_tokens = ""
	_ai_editor_initialized = false
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	_ai_draft_btn.text = Loc.t("script_stop_ai_btn")
	_diag_panel.set_ai_busy(true)
	_set_status(Loc.t("val_repairing_status"), false)
	AIBackend.repair_draft(
		"fountain", current_text, report, repair_ctx, DataStore.language
	)

## Commits pending edits and manually triggers PostGenExtractor sync on the active beat script.
func _on_sync_to_bible_pressed() -> void:
	if _ai_draft_active or _current_beat.is_empty() or _project.is_empty():
		return
	_flush_all_dirty()
	var fountain_text: String = _script_edit.text
	if fountain_text.strip_edges().is_empty():
		_set_status(Loc.t("postgen_sync_empty_text"), false)
		return
	_trigger_post_gen_sync(_current_beat, fountain_text, true)

## Extracts unregistered Fountain speakers/locations from `fountain_text` and opens review dialog.
func _trigger_post_gen_sync(
	beat: Dictionary, fountain_text: String, manual: bool = false
) -> void:
	var proposals: Dictionary = PostGenExtractorCls.extract_from_fountain_beat(
		_project, beat, fountain_text
	)
	if not PostGenExtractorCls.has_proposals(proposals):
		if manual:
			_set_status(Loc.t("postgen_sync_no_proposals"), false)
		return
	_pending_proposals = proposals
	if _review_dialog != null:
		_review_dialog.open_with_proposals(proposals, _script_edit)

## Applies approved entity/tag sync in one undoable save and refreshes autocomplete and preview.
func _on_review_sync_confirmed(approved: Dictionary) -> void:
	var stats: Dictionary = PostGenExtractorCls.apply_approved_sync(
		_project, _pending_proposals, approved
	)
	_pending_proposals = {}
	if not bool(stats.get("changed", false)):
		return
	var pid: String = DataStore.active_project_id
	if not pid.is_empty():
		DataStore.save_project(pid, _project, "Sync extracted entities", SOURCE_TAB)
	_invalidate_page_estimate_cache()
	_invalidate_full_preview_cache()
	_invalidate_beat_draft_payload_cache()
	_rebuild_beat_list(false)
	_refresh_autocomplete_index()
	_refresh_preview()
	var created_arr: Array = stats.get("created_entities", [])
	_set_status(
		Loc.t("postgen_sync_applied_fmt") % [
			created_arr.size(), int(stats.get("tags_added", 0)), int(stats.get("beats_updated", 0))
		],
		false
	)
## Strips markdown code fences from the active beat script while keeping undo history intact.
func _on_strip_fences_pressed() -> void:
	if _continuous_mode:
		_sync_active_beat_from_caret()
	if _current_beat.is_empty():
		return
	var active_body: String = _get_active_beat_editor_body()
	var cleaned: String = DiagnosticsPanelCls.strip_think_blocks(
		DiagnosticsPanelCls.strip_fences(active_body)
	)
	if cleaned == active_body:
		return
	if _continuous_mode:
		_replace_beat_body_in_continuous_editor(_get_beat_key(_current_beat), cleaned)
	else:
		_loading_ui = true
		_script_edit.select_all()
		_script_edit.insert_text_at_caret(cleaned)
		_loading_ui = false
	_dirty_script = true
	var _committed: bool = _commit_script_edit(
		"Strip markdown fences (SEQ. %s)" % str(_current_beat.get("seq_code", ""))
	)
	_set_status(Loc.t("val_stripped_fences_msg"), false)
	_refresh_preview(false)
	_run_fountain_diagnostics(cleaned)
## Handles AI generation cancellation while drafting or repairing a scene from this tab.
func _on_generation_cancelled() -> void:
	if not _ai_draft_active:
		return
	_reset_cancelled_ai_draft()

## Handles AI generation errors while drafting a scene from this tab.
func _on_generation_error(error_message: String) -> void:
	if not _ai_draft_active:
		return
	if _ai_flush_timer != null:
		_ai_flush_timer.stop()
	_ai_pending_tokens_buf.clear()
	_ai_draft_buffer_buf.clear()
	_ai_draft_active = false
	_ai_repair_active = false
	_truncation_warning = ""
	_sync_offline_ui()
	FocusLifecycleCls.set_button_async_busy(_send_edited_prompt_btn, false)
	_diag_panel.set_ai_busy(false)
	_restore_replace_prefix_if_active()
	_ai_editor_initialized = false
	_ai_draft_original_text = ""
	_set_status(Loc.t("ai_draft_error_fmt") % error_message, true, true)


func _get_cell_in_project(proj: Dictionary, beat: Dictionary) -> Dictionary:
	var ch: Dictionary = _get_chapter_for_beat(proj, beat)
	var mat_var: Variant = ch.get("matrix")
	if not (mat_var is Dictionary):
		return {}
	var mat: Dictionary = mat_var
	var cells_var: Variant = mat.get("cells")
	if not (cells_var is Dictionary):
		return {}
	var cells: Dictionary = cells_var
	var cell_var: Variant = cells.get(str(beat.get("coord", "")))
	return cell_var if cell_var is Dictionary else {}


## Handles the project-wide renumber action from the renumber confirmation dialog.
func _on_renumber_custom_action(action: StringName) -> void:
	if action != &"renumber_all":
		return
	_renumber_dialog.hide()
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	_flush_all_dirty()
	ScreenplayModelCls.renumber_project_seqs(_project)
	DataStore.save_project(pid, _project, "Renumber all chapters SEQ", SOURCE_TAB)
	_invalidate_full_preview_cache()
	_invalidate_beat_draft_payload_cache()
	_rebuild_beat_list(true)
	_set_status(Loc.t("script_renumbered_all"), false)


## Reapplies editor and preview font sizes when UI scale or editor font preference changes.
func _on_ui_scale_changed(_scale_factor: float) -> void:
	_apply_editor_font_size()


## Applies `DataStore.editor_font_size` to `_script_edit` and `_preview_rich`.
func _apply_editor_font_size() -> void:
	var clamped: int = clampi(
		DataStore.editor_font_size, DataStore.EDITOR_FONT_MIN, DataStore.EDITOR_FONT_MAX
	)
	if _script_edit != null:
		_script_edit.add_theme_font_size_override(&"font_size", clamped)
	if _preview_rich != null:
		for size_key: StringName in [
			&"normal_font_size",
			&"bold_font_size",
			&"italics_font_size",
			&"bold_italics_font_size",
			&"mono_font_size"
		]:
			_preview_rich.add_theme_font_size_override(size_key, clamped)


## Dispatches the selected item from the consolidated `Export ▾` MenuButton popup.
func _on_export_menu_selected(id: int) -> void:
	match id:
		EXPORT_MENU_PDF: _on_export_pdf_pressed()
		EXPORT_MENU_HTML: _export_script("html", false)
		EXPORT_MENU_FOUNTAIN: _export_script("fountain", false)
		EXPORT_MENU_FDX: _export_script("fdx", false)
		EXPORT_MENU_MD: _export_script("md", false)
		EXPORT_MENU_JSON: _export_script("json", false)
		EXPORT_MENU_CSV: _export_script("csv", false)
		_:
			var eng_idx: int = id - EXPORT_MENU_ENGINE_BASE
			if eng_idx >= 0 and eng_idx < ENGINE_EXPORT_ORDER.size():
				_export_script(ENGINE_EXPORT_ORDER[eng_idx], true)


## Switches between Single Beat and Continuous multi-beat editor modes.
func _set_editor_mode(continuous: bool) -> void:
	if _continuous_mode == continuous:
		_single_mode_btn.set_pressed_no_signal(not _continuous_mode)
		_continuous_mode_btn.set_pressed_no_signal(_continuous_mode)
		return
	if not _can_leave_continuous_buffer():
		_single_mode_btn.set_pressed_no_signal(not _continuous_mode)
		_continuous_mode_btn.set_pressed_no_signal(_continuous_mode)
		return
	_continuous_mode = continuous
	_single_mode_btn.set_pressed_no_signal(not _continuous_mode)
	_continuous_mode_btn.set_pressed_no_signal(_continuous_mode)
	if _filtered_beats.is_empty():
		_set_editor_enabled(false)
		return
	var focus_key: String = _get_beat_key(_current_beat)
	if focus_key.is_empty():
		focus_key = _get_beat_key(_filtered_beats[0])
	_title_page_selected = false
	if _continuous_mode:
		_load_continuous_buffer(focus_key)
	else:
		var target_idx: int = _find_filtered_beat_index_by_key(focus_key)
		if target_idx < 0:
			target_idx = 0
		_beat_list.select(target_idx + BEAT_LIST_OFFSET)
		_load_beat_into_editor(_filtered_beats[target_idx])


## Flushes dirty edits and returns false if a corrupted continuous divider blocks leaving.
func _can_leave_continuous_buffer() -> bool:
	_flush_all_dirty()
	return not (_continuous_mode and _continuous_divider_error)


## Loads all `_filtered_beats` into `_script_edit` separated by structured Fountain beat dividers.
func _load_continuous_buffer(focus_beat_key: String = "", preserve_dirty: bool = false) -> void:
	if _filtered_beats.is_empty():
		_current_beat = {}
		_set_editor_enabled(false)
		_refresh_preview(false)
		return
	var target_idx: int = _find_filtered_beat_index_by_key(focus_beat_key)
	if target_idx < 0:
		target_idx = 0
	var target_beat: Dictionary = _filtered_beats[target_idx]
	var keep_script: bool = preserve_dirty and _dirty_script
	_loading_ui = true
	_ai_editor_initialized = false
	_current_beat = target_beat.duplicate(true)
	if not preserve_dirty:
		_clear_dirty_flags()
		_clear_continuous_divider_error()
		_last_cycled_line = -1
		_last_cycled_stage = -1
	_title_page_selected = false
	_set_editor_enabled(true)
	_sync_beat_header_ui(target_beat, preserve_dirty)
	var beat_scripts: Dictionary = _get_beat_scripts_dict()
	var assembled: Dictionary = ScreenplayModelCls.assemble_continuous_buffer(
		_filtered_beats, beat_scripts, DataStore.language
	)
	var full_text: String = str(assembled.get("text", ""))
	if not keep_script:
		_script_edit.text = full_text
		_continuous_last_valid_text = full_text
	_scroll_continuous_editor_to_beat(_get_beat_key(target_beat))
	if not preserve_dirty or not _script_edit.has_focus():
		_script_edit.cancel_code_completion()
	_loading_ui = false
	_beat_list.select(target_idx + BEAT_LIST_OFFSET)
	_beat_list.ensure_current_is_visible()
	if _ai_steering_drawer.visible:
		_refresh_steering_prompt_preview()
	var active_body: String = _get_active_beat_editor_body()
	_switch_autocomplete_beat(_get_beat_key(target_beat), active_body)
	_refresh_preview(false)
	_refresh_page_estimate()
	_run_fountain_diagnostics(active_body)


## Updates beat header controls (`SEQ.`, title, coord badge, tags, steering note) without reloading text.
func _sync_beat_header_ui(beat: Dictionary, preserve_dirty: bool = false) -> void:
	var prev_loading: bool = _loading_ui
	_loading_ui = true
	var keep_seq: bool = preserve_dirty and _dirty_seq
	var keep_title: bool = preserve_dirty and _dirty_title
	var next_seq: String = str(beat.get("seq_code", ""))
	if not keep_seq and _seq_edit.text != next_seq:
		_seq_edit.text = next_seq
	var next_title: String = str(beat.get("custom_title", ""))
	if not keep_title and _title_edit.text != next_title:
		_title_edit.text = next_title
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var act_n: int = int(beat.get("act", 0)) + 1
	var row_n: int = int(beat.get("row", 0)) + 1
	var col_n: int = int(beat.get("col", 0)) + 1
	_coord_badge.text = Loc.t("script_coord_badge_fmt") % [ch_num, act_n, row_n, col_n]
	_tags_badge.text = _build_kgb_tags_text(beat)
	var skey: String = _get_beat_key(beat)
	if not preserve_dirty:
		_steering_note_edit.text = str(_steering_notes_by_beat.get(skey, ""))
		_steering_prompt_edited = false
	_loading_ui = prev_loading


## Finds the index of `beat_key` (`chapter_id::beat_uid`) inside `_filtered_beats`.
func _find_filtered_beat_index_by_key(beat_key: String) -> int:
	if beat_key.is_empty():
		return -1
	for i: int in range(_filtered_beats.size()):
		if _get_beat_key(_filtered_beats[i]) == beat_key:
			return i
	return -1


## Re-selects `_current_beat` in `_beat_list` without emitting `item_selected`.
func _sync_beat_list_selection_to_current() -> void:
	var idx: int = _find_filtered_beat_index_by_key(_get_beat_key(_current_beat))
	if idx >= 0:
		_beat_list.select(idx + BEAT_LIST_OFFSET)
		_beat_list.ensure_current_is_visible()


## Scrolls `_script_edit` to `beat_key`'s divider and places the caret on its first body line.
func _scroll_continuous_editor_to_beat(beat_key: String) -> bool:
	var rng: Dictionary = _find_beat_range_in_continuous_editor(beat_key)
	if rng.is_empty():
		return false
	var line_count: int = _script_edit.get_line_count()
	if line_count <= 0:
		return false
	var body_start: int = clampi(int(rng.get("body_start_line", 0)), 0, line_count - 1)
	var prev_loading: bool = _loading_ui
	_loading_ui = true
	_script_edit.set_caret_line(body_start)
	_script_edit.set_caret_column(0)
	_script_edit.center_viewport_to_caret()
	_loading_ui = prev_loading
	return true


## Locates `{divider_line, body_start_line, body_end_line, is_last}` for `beat_key` in `_script_edit`.
func _find_beat_range_in_continuous_editor(beat_key: String) -> Dictionary:
	if beat_key.is_empty() or _script_edit == null:
		return {}
	var line_count: int = _script_edit.get_line_count()
	var div_line: int = -1
	var next_div_line: int = -1
	for i: int in range(line_count):
		var parsed: Dictionary = ScreenplayModelCls.parse_continuous_beat_divider(
			_script_edit.get_line(i)
		)
		if not bool(parsed.get("ok", false)):
			continue
		if div_line < 0:
			if str(parsed.get("key", "")) == beat_key:
				div_line = i
		else:
			next_div_line = i
			break
	if div_line < 0:
		return {}
	var body_start: int = mini(div_line + 1, line_count - 1)
	var is_last: bool = next_div_line < 0
	var raw_end: int = (line_count - 1) if is_last else (next_div_line - 1)
	return {
		"key": beat_key,
		"divider_line": div_line,
		"body_start_line": body_start,
		"body_end_line": raw_end,
		"is_last": is_last
	}


## Scans upward from `line_idx` in `_script_edit` to resolve the beat key containing that line.
func _resolve_beat_key_at_line(line_idx: int) -> String:
	if _script_edit == null or _script_edit.get_line_count() <= 0:
		return ""
	var clamped: int = clampi(line_idx, 0, _script_edit.get_line_count() - 1)
	var i: int = clamped
	while i >= 0:
		var parsed: Dictionary = ScreenplayModelCls.parse_continuous_beat_divider(
			_script_edit.get_line(i)
		)
		if bool(parsed.get("ok", false)):
			return str(parsed.get("key", ""))
		i -= 1
	for j: int in range(clamped + 1, _script_edit.get_line_count()):
		var parsed_down: Dictionary = ScreenplayModelCls.parse_continuous_beat_divider(
			_script_edit.get_line(j)
		)
		if bool(parsed_down.get("ok", false)):
			return str(parsed_down.get("key", ""))
	return ""


## Returns the Fountain body text of the active beat (scoped to its divider slice in Continuous mode).
func _get_active_beat_editor_body() -> String:
	if not _continuous_mode:
		return _script_edit.text
	if _current_beat.is_empty():
		return ""
	var skey: String = _get_beat_key(_current_beat)
	var rng: Dictionary = _find_beat_range_in_continuous_editor(skey)
	if rng.is_empty():
		return ""
	var start_ln: int = int(rng.get("body_start_line", 0))
	var end_ln: int = int(rng.get("body_end_line", -1))
	var is_last: bool = bool(rng.get("is_last", true))
	if end_ln < start_ln:
		return ""
	var slice: PackedStringArray = PackedStringArray()
	for ln: int in range(start_ln, end_ln + 1):
		slice.append(_script_edit.get_line(ln))
	if not is_last and slice.size() > 1 and slice[slice.size() - 1] == "":
		slice.resize(slice.size() - 1)
	return "\n".join(slice)


## Replaces only `beat_key`'s body inside `_script_edit` in Continuous mode, preserving all other beats.
func _replace_beat_body_in_continuous_editor(beat_key: String, new_body: String) -> bool:
	var rng: Dictionary = _find_beat_range_in_continuous_editor(beat_key)
	if rng.is_empty():
		return false
	var div_line: int = int(rng.get("divider_line", 0))
	var raw_end: int = int(rng.get("body_end_line", div_line))
	var is_last: bool = bool(rng.get("is_last", true))
	var norm_lines: PackedStringArray = _script_edit.text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var out_lines: PackedStringArray = PackedStringArray()
	for i: int in range(0, div_line + 1):
		out_lines.append(norm_lines[i])
	var body_lines: PackedStringArray = new_body.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	for bl: String in body_lines:
		out_lines.append(bl)
	if not is_last:
		out_lines.append("")
		for j: int in range(raw_end + 1, norm_lines.size()):
			out_lines.append(norm_lines[j])
	var next_text: String = "\n".join(out_lines)
	var prev_line: int = _script_edit.get_caret_line()
	var prev_col: int = _script_edit.get_caret_column()
	var prev_loading: bool = _loading_ui
	_loading_ui = true
	_script_edit.text = next_text
	var max_ln: int = maxi(0, _script_edit.get_line_count() - 1)
	_script_edit.set_caret_line(clampi(prev_line, 0, max_ln))
	_script_edit.set_caret_column(
		clampi(prev_col, 0, _script_edit.get_line(clampi(prev_line, 0, max_ln)).length())
	)
	_loading_ui = prev_loading
	return true


## Updates the visible beat divider line in `_script_edit` when `SEQ.` or title changes in Continuous mode.
func _update_continuous_divider_line(beat: Dictionary) -> void:
	var skey: String = _get_beat_key(beat)
	var rng: Dictionary = _find_beat_range_in_continuous_editor(skey)
	if rng.is_empty():
		return
	var div_line: int = int(rng.get("divider_line", -1))
	if div_line < 0 or div_line >= _script_edit.get_line_count():
		return
	var next_div: String = ScreenplayModelCls.format_continuous_beat_divider(beat, DataStore.language)
	if _script_edit.get_line(div_line) == next_div:
		return
	var prev_loading: bool = _loading_ui
	_loading_ui = true
	_script_edit.set_line(div_line, next_div)
	_loading_ui = prev_loading
	if not _continuous_divider_error:
		_continuous_last_valid_text = _script_edit.text


## Debounces caret-to-beat synchronization when navigating inside `_script_edit` in Continuous mode.
func _on_script_caret_changed() -> void:
	if _loading_ui or not _continuous_mode or _filtered_beats.is_empty():
		return
	if _caret_beat_debounce_timer != null:
		_caret_beat_debounce_timer.start()
	else:
		_sync_active_beat_from_caret()


func _on_caret_beat_debounce_timeout() -> void:
	_sync_active_beat_from_caret()


## Resolves the beat under the caret in Continuous mode and syncs header, navigator, diagnostics, and autocomplete.
func _sync_active_beat_from_caret() -> void:
	if _loading_ui or not _continuous_mode or _filtered_beats.is_empty():
		return
	var skey: String = _resolve_beat_key_at_line(_script_edit.get_caret_line())
	if skey.is_empty() or skey == _get_beat_key(_current_beat):
		return
	var target_idx: int = _find_filtered_beat_index_by_key(skey)
	if target_idx < 0:
		return
	_commit_seq_edit()
	_commit_title_edit()
	_current_beat = _filtered_beats[target_idx].duplicate(true)
	_sync_beat_header_ui(_current_beat, false)
	_beat_list.select(target_idx + BEAT_LIST_OFFSET)
	_beat_list.ensure_current_is_visible()
	var active_body: String = _get_active_beat_editor_body()
	_switch_autocomplete_beat(skey, active_body)
	_run_fountain_diagnostics(active_body)
	if _ai_steering_drawer.visible:
		_refresh_steering_prompt_preview()
	if not _preview_full_mode:
		_refresh_preview(false)


## Collects `{skey: {body, ...}}` overrides for all beats currently modified in the continuous buffer.
func _collect_continuous_dirty_overrides() -> Dictionary:
	var overrides: Dictionary = {}
	if not _continuous_mode or _filtered_beats.is_empty():
		return overrides
	var parsed: Dictionary = ScreenplayModelCls.split_continuous_buffer(
		_script_edit.text, _filtered_beats
	)
	var beat_scripts: Dictionary = _get_beat_scripts_dict()
	var cur_key: String = _get_beat_key(_current_beat)
	if bool(parsed.get("ok", false)):
		var bodies_var: Variant = parsed.get("bodies")
		if bodies_var is Dictionary:
			var bodies: Dictionary = bodies_var
			for beat: Dictionary in _filtered_beats:
				var skey: String = _get_beat_key(beat)
				if not bodies.has(skey):
					continue
				var live_body: String = str(bodies[skey])
				var saved_body: String = _get_script_text_from_dict(beat_scripts, skey)
				if live_body != saved_body or (skey == cur_key and (_dirty_seq or _dirty_title)):
					var ov: Dictionary = {"body": live_body}
					if skey == cur_key:
						if _dirty_seq:
							ov["seq_code"] = _seq_edit.text.strip_edges()
						if _dirty_title:
							ov["custom_title"] = _title_edit.text.strip_edges()
					overrides[skey] = ov
	elif not cur_key.is_empty() and (_dirty_seq or _dirty_title):
		var cur_ov: Dictionary = {}
		if _dirty_seq:
			cur_ov["seq_code"] = _seq_edit.text.strip_edges()
		if _dirty_title:
			cur_ov["custom_title"] = _title_edit.text.strip_edges()
		overrides[cur_key] = cur_ov
	return overrides


## Displays a blocking divider-corruption warning and reveals the recovery button.
func _set_continuous_divider_error(parsed: Dictionary) -> void:
	_continuous_divider_error = true
	var err_code: String = str(parsed.get("error_code", ""))
	var msg: String = ""
	match err_code:
		"missing_dividers":
			var missing_var: Variant = parsed.get("missing_keys")
			var missing_list: PackedStringArray = PackedStringArray()
			if missing_var is Array:
				for mk: Variant in (missing_var as Array):
					missing_list.append(str(mk))
			msg = Loc.t("script_continuous_divider_err_missing") % ", ".join(missing_list)
		"duplicate_dividers":
			var dup_var: Variant = parsed.get("duplicate_keys")
			var dup_list: PackedStringArray = PackedStringArray()
			if dup_var is Array:
				for dk: Variant in (dup_var as Array):
					dup_list.append(str(dk))
			msg = Loc.t("script_continuous_divider_err_duplicate") % ", ".join(dup_list)
		"reordered_dividers":
			msg = Loc.t("script_continuous_divider_err_reordered")
		"orphaned_leading_text":
			msg = Loc.t("script_continuous_divider_err_leading")
		_:
			msg = Loc.t("script_continuous_divider_err_generic")
	_set_status(msg, true)
	if _recover_dividers_btn != null:
		_recover_dividers_btn.visible = true


## Clears divider-corruption error state and hides the recovery button.
func _clear_continuous_divider_error() -> void:
	_continuous_divider_error = false
	if _recover_dividers_btn != null:
		_recover_dividers_btn.visible = false


## Recovers corrupted continuous beat dividers via CodeEdit Undo or last-valid buffer snapshot.
func _on_recover_dividers_pressed() -> void:
	if not _continuous_mode:
		_clear_continuous_divider_error()
		return
	if _script_edit.has_undo():
		_script_edit.undo()
		var check_after_undo: Dictionary = ScreenplayModelCls.split_continuous_buffer(
			_script_edit.text, _filtered_beats
		)
		if bool(check_after_undo.get("ok", false)):
			_clear_continuous_divider_error()
			_continuous_last_valid_text = _script_edit.text
			_set_status(Loc.t("script_continuous_recovered_status"), false)
			_refresh_preview()
			return
	if not _continuous_last_valid_text.is_empty():
		var prev_loading: bool = _loading_ui
		_loading_ui = true
		_script_edit.text = _continuous_last_valid_text
		_loading_ui = prev_loading
		_clear_continuous_divider_error()
		_set_status(Loc.t("script_continuous_recovered_status"), false)
		_refresh_preview()


## Jumps the editor caret to the beat clicked via a `[url]` heading anchor in `PreviewRich`.
func _on_preview_meta_clicked(meta: Variant) -> void:
	var meta_str: String = str(meta).strip_edges()
	if meta_str.is_empty() or _project.is_empty():
		return
	var target_idx: int = -1
	if meta_str.begins_with("beat:"):
		target_idx = _find_filtered_beat_index_by_key(meta_str.substr(5).strip_edges())
	elif meta_str.begins_with("seq:"):
		var target_seq: String = meta_str.substr(4).strip_edges().to_upper()
		for i: int in range(_filtered_beats.size()):
			if str(_filtered_beats[i].get("seq_code", "")).strip_edges().to_upper() == target_seq:
				target_idx = i
				break
	if target_idx < 0 and not _search_edit.text.is_empty():
		if not _can_leave_continuous_buffer():
			return
		if _search_debounce_timer != null:
			_search_debounce_timer.stop()
		_search_edit.text = ""
		_rebuild_beat_list(true)
		if meta_str.begins_with("beat:"):
			target_idx = _find_filtered_beat_index_by_key(meta_str.substr(5).strip_edges())
		elif meta_str.begins_with("seq:"):
			var target_seq2: String = meta_str.substr(4).strip_edges().to_upper()
			for j: int in range(_filtered_beats.size()):
				if str(_filtered_beats[j].get("seq_code", "")).strip_edges().to_upper() == target_seq2:
					target_idx = j
					break
	if target_idx < 0 or target_idx >= _filtered_beats.size():
		return
	var target_beat: Dictionary = _filtered_beats[target_idx]
	var target_key: String = _get_beat_key(target_beat)
	if _continuous_mode:
		if _title_page_selected:
			_title_page_selected = false
			_load_continuous_buffer(target_key)
		else:
			_commit_seq_edit()
			_commit_title_edit()
			_scroll_continuous_editor_to_beat(target_key)
			_sync_active_beat_from_caret()
	else:
		_flush_all_dirty()
		_title_page_selected = false
		_beat_list.select(target_idx + BEAT_LIST_OFFSET)
		_beat_list.ensure_current_is_visible()
		_load_beat_into_editor(target_beat)
	if _script_edit.is_visible_in_tree():
		_script_edit.grab_focus()
