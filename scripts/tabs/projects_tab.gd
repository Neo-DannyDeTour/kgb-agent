## Projects tab for creating, searching, opening, duplicating, exporting, and deleting projects.
class_name ProjectsTab
extends MarginContainer

const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")
const FormSubmitHelperCls = preload("res://scripts/ui/form_submit_helper.gd")

## Debounce interval in seconds for filtering project cards while typing.
const SEARCH_DEBOUNCE_SEC: float = 0.15

## Selectable structure presets (`id`, `loc_key`, `acts`, `cols`, `rows`, EN+RU hover metadata).
const STRUCTURE_PRESETS: Array[Dictionary] = [
	{
		"id": "short_slice",
		"loc_key": "preset_short_slice",
		"acts": 1, "cols": 3, "rows": 3,
		"creator": "Vertical Slice / Aristotle Unity",
		"creator_ru": "Вертикальный срез / единство Аристотеля",
		"problem_solved": "Prevents scope creep by locking one tight, playable loop with unified stakes.",
		"problem_solved_ru": "Предотвращает раздувание масштаба, удерживая один плотный игровой цикл с единой ставкой.",
		"best_for": "Game jams, demos, single-mission slices, and prototype pitches.",
		"best_for_ru": "Геймджемы, демо, одиночные миссии и питчи прототипов."
	},
	{
		"id": "standard_3act",
		"loc_key": "preset_standard_3act",
		"acts": 3, "cols": 3, "rows": 4,
		"creator": "Aristotle & Syd Field",
		"creator_ru": "Аристотель и Сид Филд",
		"problem_solved": "Balances setup, rising confrontation, and resolution without sagging middle pacing.",
		"problem_solved_ru": "Балансирует завязку, конфронтацию и развязку без провисания середины.",
		"best_for": "Classic narrative campaigns, indie RPGs, and 6–12 hour story games.",
		"best_for_ru": "Классические сюжетные кампании, инди-RPG и игры на 6–12 часов."
	},
	{
		"id": "extended_3act",
		"loc_key": "preset_extended_3act",
		"acts": 3, "cols": 4, "rows": 5,
		"creator": "Kristin Thompson / Blake Snyder (4-Part / Save the Cat)",
		"creator_ru": "Кристин Томпсон / Блейк Снайдер (4 части / Save the Cat)",
		"problem_solved": "Splits the long Act II in half with a clear midpoint turn so progression stays sharp.",
		"problem_solved_ru": "Делит длинный второй акт пополам чётким мидпоинтом, сохраняя динамику прогрессии.",
		"best_for": "Deep branching quests, character-driven adventures, and multi-biome arcs.",
		"best_for_ru": "Глубокие ветвящиеся квесты, персонажные приключения и арки с несколькими биомами."
	},
	{
		"id": "campaign_5act",
		"loc_key": "preset_campaign_5act",
		"acts": 5, "cols": 3, "rows": 4,
		"creator": "Gustav Freytag (Freytag's Pyramid)",
		"creator_ru": "Густав Фрейтаг (пирамида Фрейтага)",
		"problem_solved": "Gives dramatic space for escalation, true climax, fallout, and catastrophe/denouement.",
		"problem_solved_ru": "Даёт драматическое пространство для эскалации, кульминации, спада и развязки.",
		"best_for": "Epic multi-chapter campaigns, tragedies, live-service seasons, and grand finales.",
		"best_for_ru": "Эпические многоглавные кампании, трагедии, сезоны и масштабные финалы."
	},
	{
		"id": "custom",
		"loc_key": "preset_custom",
		"acts": 0, "cols": 0, "rows": 0,
		"creator": "Freeform / Experimental",
		"creator_ru": "Свободная форма / Экспериментальная",
		"problem_solved": "Removes rigid template assumptions when your game uses bespoke pacing or loops.",
		"problem_solved_ru": "Убирает жёсткие рамки шаблонов для нестандартного темпа или игровых циклов.",
		"best_for": "Anthologies, roguelike narratives, non-linear mysteries, and custom pipelines.",
		"best_for_ru": "Антологии, нарратив в рогаликах, нелинейные детективы и собственные пайплайны."
	}
]

## Default preset index (`standard_3act`).
const DEFAULT_PRESET_IDX: int = 1

## Preloaded [UIFeedback] helper for viewport-clamped popup dialogs.
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

## Shared focus lifecycle helper preload for modals and project list rebuilds.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Unified game-engine narrative exporter preload.
const NarrativeExporterCls = preload("res://scripts/data/exporters/narrative_exporter.gd")
const NarrativeImporterCls = preload("res://scripts/data/importers/narrative_importer.gd")

## Bundle export/import helper preload for `.kgb.zip` previews.
const ProjectBundleCls = preload("res://scripts/data/project_bundle.gd")

## Script importer helper preload for `.fountain` and `.md` previews.
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")

## Screenplay model helper preload for structured JSON and CSV export.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Post-generation extractor and review dialog preloads for imported script entity sync.
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")
const PostGenReviewDialogCls = preload("res://scripts/ui/post_gen_review_dialog.gd")
const ExportValidationDialogCls = preload("res://scripts/ui/export_validation_dialog.gd")
const StarterProjectLoaderCls = preload("res://scripts/data/starter_project_loader.gd")
const ProjectTemplatesCls = preload("res://scripts/data/project_templates.gd")
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const DataPathHelperCls = preload("res://scripts/data/data_path_helper.gd")

## Project ID queued for deletion confirmation.
var _pending_delete_id: String = ""

## Project ID queued for rename confirmation.
var _pending_rename_id: String = ""

## Guard preventing recursive preset <-> SpinBox sync loops.
var _suppress_preset_sync: bool = false
var _templates_cache: Array[Dictionary] = []
var _review_dialog: PostGenReviewDialogCls = null
var _export_validation_dialog: ExportValidationDialogCls = null
var _pending_engine_export: Dictionary = {}
var _pending_import_project_id: String = ""
var _pending_import_project: Dictionary = {}
var _pending_import_proposals: Dictionary = {}

## Guard preventing concurrent async bundle export/import operations.
var _bundle_op_busy: bool = false

## Per-project guard preventing conflicting async duplicate/delete operations.
var _busy_project_ops: Dictionary = {}

## One-shot timer debouncing search keystrokes, plus visibility-gated dirty/coalesce state.
var _search_debounce_timer: Timer = null
var _projects_dirty: bool = false
var _refresh_queued: bool = false
var _refresh_count: int = 0

## Top dismissible quick-start strip controls.
@onready var _quick_start_panel: PanelContainer = $RootVBox/QuickStartPanel
@onready var _quick_start_title: Label = (
	$RootVBox/QuickStartPanel/QuickStartVBox/QuickStartTextVBox/QuickStartTitle
)
@onready var _quick_start_body: Label = (
	$RootVBox/QuickStartPanel/QuickStartVBox/QuickStartTextVBox/QuickStartBody
)
@onready var _open_starter_btn: Button = (
	$RootVBox/QuickStartPanel/QuickStartVBox/QuickStartActionsFlow/OpenStarterBtn
)
@onready var _reset_starter_btn: Button = (
	$RootVBox/QuickStartPanel/QuickStartVBox/QuickStartActionsFlow/ResetStarterBtn
)
@onready var _dismiss_quick_start_btn: Button = (
	$RootVBox/QuickStartPanel/QuickStartVBox/QuickStartActionsFlow/DismissQuickStartBtn
)

## Pending export mode (`"json"`, `"gdd"`, or `"bundle"`), project ID, and prepared text payload.
var _pending_export_mode: String = ""
var _pending_import_path: String = ""
var _pending_preview_project: Dictionary = {}
var _script_preview_seq: int = 0
var _script_preview_busy: bool = false
var _pending_export_project_id: String = ""
var _pending_export_content: String = ""

## Left card header label.
@onready var _new_header: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/NewProjectHeader
)

## New project title label and input.
@onready var _title_label: Label = $RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/TitleLabel
@onready var _title_edit: LineEdit = $RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/TitleEdit

## Optional first chapter title label and input.
@onready var _first_ch_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/FirstChapterLabel
)
@onready var _first_ch_edit: LineEdit = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/FirstChapterEdit
)

## Project template selector and one-line preview summary.
@onready var _template_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/ProjectTemplateLabel
)
@onready var _template_option: OptionButton = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/ProjectTemplateOption
)
@onready var _template_preview_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/TemplatePreviewLabel
)

## Structure preset dropdown, info badge/hover panel, and collapsible matrix dims toggle.
@onready var _preset_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/StructurePresetLabel
)
@onready var _preset_option: OptionButton = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetRow/StructurePresetOption
)
@onready var _preset_info_badge: Button = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetRow/PresetInfoBadge
)
@onready var _preset_info_panel: PanelContainer = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetInfoPanel
)
@onready var _preset_info_rich: RichTextLabel = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PresetInfoPanel/PresetInfoRich
)
@onready var _advanced_toggle_btn: Button = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/AdvancedToggleBtn
)
@onready var _dims_grid: GridContainer = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid
)

## Matrix dimension labels and SpinBoxes (Acts, Cols/Act, Rows).
@onready var _acts_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid/ActsLabel
)
@onready var _acts_spin: SpinBox = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid/ActsSpin
)
@onready var _cols_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid/ColsLabel
)
@onready var _cols_spin: SpinBox = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid/ColsSpin
)
@onready var _rows_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid/RowsLabel
)
@onready var _rows_spin: SpinBox = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/DimsGrid/RowsSpin
)

## New project premise label and TextEdit.
@onready var _premise_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PremiseLabel
)
@onready var _premise_edit: TextEdit = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/PremiseEdit
)

## Primary CTA button creating and opening the new project in Beat Studio.
@onready var _create_open_btn: Button = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/CreateOpenBtn
)

## Status feedback label inside left panel.
@onready var _status_label: Label = (
	$RootVBox/MainSplit/NewProjectPanel/NewScroll/NewVBox/StatusLabel
)

## Right pane header, import button, and search input.
@onready var _recent_header: Label = (
	$RootVBox/MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/RecentHeader
)
@onready var _import_btn: Button = (
	$RootVBox/MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/ImportProjectBtn
)
@onready var _search_edit: LineEdit = (
	$RootVBox/MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/SearchEdit
)

## Empty list guidance label and projects card container.
@onready var _empty_hint: Label = (
	$RootVBox/MainSplit/RecentProjectsPanel/RecentVBox/EmptyHintLabel
)
@onready var _projects_list: VBoxContainer = (
	$RootVBox/MainSplit/RecentProjectsPanel/RecentVBox/ProjectsScroll/ProjectsList
)

## Confirmation dialogs guarding project rename, deletion, and starter reset.
@onready var _rename_dialog: ConfirmationDialog = $RenameProjectDialog
@onready var _rename_edit: LineEdit = $RenameProjectDialog/RenameEdit
@onready var _delete_dialog: ConfirmationDialog = $DeleteConfirmDialog
@onready var _reset_starter_dialog: ConfirmationDialog = $ResetStarterConfirmDialog

## OS-native file dialogs for importing projects and exporting JSON/Markdown files.
@onready var _import_dialog: FileDialog = $ImportProjectDialog
@onready var _export_dialog: FileDialog = $ExportFileDialog

## Preview confirmation dialog for importing `.kgb.zip`, `.fountain`, `.fdx`, and `.md` files.
@onready var _import_preview_dialog: ConfirmationDialog = $ImportPreviewDialog
@onready var _import_preview_text: RichTextLabel = $ImportPreviewDialog/PreviewText


## Connects UI and global Events signals, applies localization, and populates projects list.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_quick_start_panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.ACCENT, 6, 12, 8)
	)
	_quick_start_body.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_quick_start_panel.visible = not DataStore.quick_start_dismissed
	_dims_grid.visible = false
	_advanced_toggle_btn.set_pressed_no_signal(false)

	_open_starter_btn.pressed.connect(_on_open_starter_pressed)
	_reset_starter_btn.pressed.connect(_on_reset_starter_pressed.bind(_reset_starter_btn))
	_dismiss_quick_start_btn.pressed.connect(_on_dismiss_quick_start_pressed)
	_template_preview_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_template_option.item_selected.connect(_on_template_selected)
	_preset_option.item_selected.connect(_on_preset_selected)
	_preset_option.focus_entered.connect(_on_preset_focus_entered)
	_preset_info_badge.toggled.connect(_on_preset_info_badge_toggled)
	_preset_info_badge.set_pressed_no_signal(false)
	_preset_info_panel.visible = false
	_preset_info_panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.ACCENT.darkened(0.15), 5, 10, 8)
	)
	_preset_info_badge.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	_advanced_toggle_btn.toggled.connect(_on_advanced_toggled)
	for spin: SpinBox in [_acts_spin, _cols_spin, _rows_spin]:
		spin.value_changed.connect(_on_custom_dim_changed)
	_search_debounce_timer = Timer.new()
	_search_debounce_timer.one_shot = true
	_search_debounce_timer.wait_time = SEARCH_DEBOUNCE_SEC
	_search_debounce_timer.timeout.connect(_on_search_debounce_timeout)
	add_child(_search_debounce_timer)

	_create_open_btn.pressed.connect(_on_create_open_pressed)
	FormSubmitHelperCls.bind_submit(_title_edit, _on_create_open_pressed, _create_open_btn, true)
	FormSubmitHelperCls.bind_submit(
		_first_ch_edit, _on_create_open_pressed, _create_open_btn, true, _title_edit
	)
	_import_btn.pressed.connect(_on_import_project_pressed)
	_import_dialog.filters = PackedStringArray([
		"*.kgb.zip, *.zip, *.fountain, *.fdx, *.md, *.ink, *.yarn, *.twee, *.articy.json, *.json ; All Supported Projects",
		"*.kgb.zip, *.zip ; KGB Project Bundle (.kgb.zip)",
		"*.fountain ; Fountain Screenplay (.fountain)",
		"*.fdx ; Final Draft Screenplay (.fdx)",
		"*.md ; Markdown Outline (.md)",
		"*.ink ; Ink Narrative (.ink)",
		"*.yarn ; Yarn Spinner (.yarn)",
		"*.twee ; Twine / Twee 3 (.twee)",
		"*.articy.json ; articy:draft JSON (.articy.json)",
		"*.json ; Project or Narrative JSON (.json)"
	])
	_import_dialog.file_selected.connect(_on_import_file_selected)
	_import_preview_dialog.confirmed.connect(_on_import_confirmed)
	_import_preview_dialog.canceled.connect(_on_import_preview_canceled)
	_review_dialog = PostGenReviewDialogCls.new()
	add_child(_review_dialog)
	_review_dialog.sync_confirmed.connect(_on_import_sync_confirmed)
	_review_dialog.canceled.connect(_on_import_sync_canceled)
	_export_validation_dialog = ExportValidationDialogCls.new()
	add_child(_export_validation_dialog)
	_export_validation_dialog.confirmed.connect(_on_engine_export_validation_confirmed)
	_export_validation_dialog.canceled.connect(_on_engine_export_validation_canceled)
	_search_edit.text_changed.connect(_on_search_changed)
	_rename_dialog.confirmed.connect(_on_rename_confirmed)
	FormSubmitHelperCls.bind_submit(_rename_edit, _on_rename_edit_submitted)
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	_reset_starter_dialog.confirmed.connect(_on_reset_starter_confirmed)
	visibility_changed.connect(_on_visibility_changed)
	TextEditFocusHelperCls.install_tab_traversal(_premise_edit)

	_export_dialog.file_selected.connect(_on_export_file_selected)
	_export_dialog.canceled.connect(_on_export_dialog_canceled)

	Events.project_created.connect(_on_projects_changed)
	Events.project_opened.connect(_on_projects_changed)
	Events.project_saved.connect(_on_projects_changed)
	Events.project_deleted.connect(_on_projects_changed)
	Events.language_changed.connect(_on_language_changed)

	_populate_templates(ProjectTemplatesCls.BLANK_TEMPLATE_ID)
	_populate_presets(DEFAULT_PRESET_IDX)
	_apply_preset_index(DEFAULT_PRESET_IDX)
	_apply_localization()
	_refresh_projects_list()


## Disconnects global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	if _search_debounce_timer != null:
		_search_debounce_timer.stop()
	if Events.project_created.is_connected(_on_projects_changed):
		Events.project_created.disconnect(_on_projects_changed)
	if Events.project_opened.is_connected(_on_projects_changed):
		Events.project_opened.disconnect(_on_projects_changed)
	if Events.project_saved.is_connected(_on_projects_changed):
		Events.project_saved.disconnect(_on_projects_changed)
	if Events.project_deleted.is_connected(_on_projects_changed):
		Events.project_deleted.disconnect(_on_projects_changed)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Verifies mandatory scene node references.
func _verify_invariants() -> void:
	assert(_quick_start_panel != null)
	assert(_open_starter_btn != null)
	assert(_reset_starter_btn != null)
	assert(_dismiss_quick_start_btn != null)
	assert(_title_edit != null)
	assert(_first_ch_edit != null)
	assert(_template_label != null)
	assert(_template_option != null)
	assert(_template_preview_label != null)
	assert(_preset_option != null)
	assert(_preset_info_badge != null)
	assert(_preset_info_panel != null)
	assert(_preset_info_rich != null)
	assert(_advanced_toggle_btn != null)
	assert(_dims_grid != null)
	assert(_acts_spin != null)
	assert(_cols_spin != null)
	assert(_rows_spin != null)
	assert(_premise_edit != null)
	assert(_create_open_btn != null)
	assert(_import_btn != null)
	assert(_projects_list != null)
	assert(_rename_dialog != null)
	assert(_rename_edit != null)
	assert(_delete_dialog != null)
	assert(_reset_starter_dialog != null)
	assert(_import_dialog != null)
	assert(_export_dialog != null)
	assert(_import_preview_dialog != null)
	assert(_import_preview_text != null)


## Applies localized EN/RU labels and placeholders across the Projects tab.
func _apply_localization() -> void:
	_quick_start_title.text = Loc.t("quick_start_title")
	_quick_start_body.text = Loc.t("quick_start_body")
	_open_starter_btn.text = Loc.t("open_starter_btn")
	_reset_starter_btn.text = Loc.t("reset_starter_btn")
	_dismiss_quick_start_btn.text = Loc.t("dismiss_btn")
	_new_header.text = Loc.t("projects_new_hdr")
	_title_label.text = Loc.t("project_title_lbl")
	_title_edit.placeholder_text = Loc.t("project_title_ph")
	_first_ch_label.text = Loc.t("first_chapter_lbl")
	_first_ch_edit.placeholder_text = Loc.t("chapter_name_ph")
	_template_label.text = _loc_fallback(
		"project_template_lbl", "Project Template:", "Шаблон проекта:"
	)
	_populate_templates(_get_selected_template_id())
	_preset_label.text = Loc.t("structure_preset_lbl")
	_populate_presets(maxi(0, _preset_option.selected))
	_update_advanced_toggle_text()
	_acts_label.text = Loc.t("project_acts_lbl")
	_cols_label.text = Loc.t("project_cols_lbl")
	_rows_label.text = Loc.t("project_rows_lbl")
	_premise_label.text = Loc.t("project_premise_lbl")
	_premise_edit.placeholder_text = Loc.t("project_premise_ph")
	_create_open_btn.text = Loc.t("create_open_project_btn")
	_recent_header.text = Loc.t("recent_projects_hdr")
	_import_btn.text = Loc.t("import_project_btn")
	_search_edit.placeholder_text = Loc.t("search_placeholder")
	_empty_hint.text = Loc.t("no_projects_hint")
	_rename_dialog.title = _loc_fallback("rename_project_title", "Rename Project", "Переименовать проект")
	_rename_dialog.ok_button_text = _loc_fallback("rename_btn", "Rename", "Переименовать")
	_rename_edit.placeholder_text = _loc_fallback(
		"rename_project_ph", "Enter new project title...", "Введите новое название проекта..."
	)
	_preset_info_badge.tooltip_text = _loc_fallback(
		"preset_info_click_tooltip",
		"Click for structure preset details",
		"Нажмите для деталей пресета структуры"
	)
	_update_preset_info_panel(maxi(0, _preset_option.selected))
	_delete_dialog.title = Loc.t("delete_btn")
	_reset_starter_dialog.title = Loc.t("reset_starter_confirm_title")
	_reset_starter_dialog.dialog_text = Loc.t("reset_starter_confirm_body")
	_reset_starter_dialog.ok_button_text = Loc.t("reset_starter_confirm_ok")
	_import_dialog.title = Loc.t("import_dialog_title")
	_import_preview_dialog.title = Loc.t("import_preview_title")
	_import_preview_dialog.ok_button_text = Loc.t("import_confirm_btn")
	_export_dialog.title = Loc.t("export_project_json_title")
	if _review_dialog != null:
		_review_dialog.apply_localization()
	if _export_validation_dialog != null:
		_export_validation_dialog.apply_localization()


## Populates the Project Template dropdown from the bilingual catalog while keeping `keep_id`.
func _populate_templates(keep_id: String) -> void:
	_templates_cache = ProjectTemplatesCls.get_templates(DataStore.language)
	_template_option.clear()
	var popup: PopupMenu = _template_option.get_popup()
	var sel_idx: int = 0
	for i: int in range(_templates_cache.size()):
		var tpl: Dictionary = _templates_cache[i]
		var tid: String = str(tpl.get("id", ""))
		var title: String = str(tpl.get("title", tid))
		var desc: String = str(tpl.get("description", ""))
		_template_option.add_item(title, i)
		_template_option.set_item_metadata(i, tid)
		popup.set_item_tooltip(i, desc)
		if tid == keep_id:
			sel_idx = i
	if _template_option.item_count > 0:
		_template_option.select(sel_idx)
	_update_template_preview(sel_idx)


## Returns the currently selected template ID, defaulting to `"blank"`.
func _get_selected_template_id() -> String:
	var idx: int = _template_option.selected
	if idx >= 0 and idx < _template_option.item_count:
		var meta: String = str(_template_option.get_item_metadata(idx)).strip_edges()
		if not meta.is_empty():
			return meta
	return ProjectTemplatesCls.BLANK_TEMPLATE_ID


## Updates the one-line template preview label and tooltip for `_templates_cache[idx]`.
func _update_template_preview(idx: int) -> void:
	if idx < 0 or idx >= _templates_cache.size():
		_template_preview_label.text = ""
		_template_preview_label.tooltip_text = ""
		_template_option.tooltip_text = ""
		return
	var tpl: Dictionary = _templates_cache[idx]
	var desc: String = str(tpl.get("description", "")).strip_edges()
	_template_preview_label.text = desc
	_template_preview_label.tooltip_text = desc
	_template_option.tooltip_text = desc


## Handles template selection: updates preview text and syncs recommended matrix dimensions.
func _on_template_selected(index: int) -> void:
	_update_template_preview(index)
	if index < 0 or index >= _templates_cache.size():
		return
	var tpl: Dictionary = _templates_cache[index]
	var acts: int = int(tpl.get("acts", 0))
	var cols: int = int(tpl.get("cols", 0))
	var rows: int = int(tpl.get("rows", 0))
	if acts <= 0 or cols <= 0 or rows <= 0:
		return
	_suppress_preset_sync = true
	_acts_spin.value = float(acts)
	_cols_spin.value = float(cols)
	_rows_spin.value = float(rows)
	_suppress_preset_sync = false
	var match_idx: int = STRUCTURE_PRESETS.size() - 1
	for i: int in range(STRUCTURE_PRESETS.size()):
		var p: Dictionary = STRUCTURE_PRESETS[i]
		if (
			str(p.get("id", "")) != "custom"
			and int(p.get("acts", 0)) == acts
			and int(p.get("cols", 0)) == cols
			and int(p.get("rows", 0)) == rows
		):
			match_idx = i
			break
	_preset_option.select(match_idx)
	if match_idx >= 0 and match_idx < STRUCTURE_PRESETS.size():
		_preset_option.tooltip_text = _format_preset_tooltip(STRUCTURE_PRESETS[match_idx])
	_update_preset_info_panel(match_idx)


## Populates the structure preset OptionButton and rich popup tooltips while preserving `keep_idx`.
func _populate_presets(keep_idx: int) -> void:
	_preset_option.clear()
	var popup: PopupMenu = _preset_option.get_popup()
	for i: int in range(STRUCTURE_PRESETS.size()):
		var p: Dictionary = STRUCTURE_PRESETS[i]
		_preset_option.add_item(Loc.t(str(p.get("loc_key", ""))), i)
		_preset_option.set_item_metadata(i, str(p.get("id", "")))
		popup.set_item_tooltip(i, _format_preset_tooltip(p))
	var clamped: int = clampi(keep_idx, 0, STRUCTURE_PRESETS.size() - 1)
	_preset_option.select(clamped)
	_preset_option.tooltip_text = _format_preset_tooltip(STRUCTURE_PRESETS[clamped])


## Returns localized text from [Loc] or fallback EN/RU text if the key is not yet registered.
func _loc_fallback(key: String, en_text: String, ru_text: String) -> String:
	var val: String = Loc.t(key)
	if val != key:
		return val
	return ru_text if DataStore.language == "ru" else en_text


## Formats plain-text rich tooltip for a structure preset dropdown item.
func _format_preset_tooltip(p: Dictionary) -> String:
	var use_ru: bool = (DataStore.language == "ru")
	var creator: String = str(p.get("creator_ru" if use_ru else "creator", p.get("creator", "")))
	var problem: String = str(
		p.get("problem_solved_ru" if use_ru else "problem_solved", p.get("problem_solved", ""))
	)
	var best: String = str(p.get("best_for_ru" if use_ru else "best_for", p.get("best_for", "")))
	var c_lbl: String = _loc_fallback("preset_creator_lbl", "Creator", "Автор")
	var p_lbl: String = _loc_fallback("preset_problem_lbl", "Problem Solved", "Решает задачу")
	var b_lbl: String = _loc_fallback("preset_best_for_lbl", "Best For", "Лучше всего для")
	return "%s: %s\n%s: %s\n%s: %s" % [c_lbl, creator, p_lbl, problem, b_lbl, best]


## Updates the inline hover info panel with rich BBCode metadata for preset at `idx`.
func _update_preset_info_panel(idx: int) -> void:
	if idx < 0 or idx >= STRUCTURE_PRESETS.size():
		return
	var p: Dictionary = STRUCTURE_PRESETS[idx]
	var use_ru: bool = (DataStore.language == "ru")
	var title: String = Loc.t(str(p.get("loc_key", "")))
	var creator: String = str(p.get("creator_ru" if use_ru else "creator", p.get("creator", "")))
	var problem: String = str(
		p.get("problem_solved_ru" if use_ru else "problem_solved", p.get("problem_solved", ""))
	)
	var best: String = str(p.get("best_for_ru" if use_ru else "best_for", p.get("best_for", "")))
	var c_lbl: String = _loc_fallback("preset_creator_lbl", "Creator", "Автор")
	var p_lbl: String = _loc_fallback("preset_problem_lbl", "Problem Solved", "Решает задачу")
	var b_lbl: String = _loc_fallback("preset_best_for_lbl", "Best For", "Лучше всего для")
	_preset_info_rich.text = (
		"[b][color=#7DD3FC]%s[/color][/b]\n"
		+ "[b]%s:[/b] %s\n"
		+ "[b]%s:[/b] %s\n"
		+ "[b]%s:[/b] %s"
	) % [title, c_lbl, creator, p_lbl, problem, b_lbl, best]


## Applies preset dimensions to SpinBoxes, or expands Advanced section when Custom is selected.
func _apply_preset_index(index: int) -> void:
	if index < 0 or index >= STRUCTURE_PRESETS.size():
		return
	var p: Dictionary = STRUCTURE_PRESETS[index]
	var preset_id: String = str(p.get("id", ""))
	if preset_id == "custom":
		_advanced_toggle_btn.set_pressed_no_signal(true)
		_dims_grid.visible = true
		_update_advanced_toggle_text()
		return
	_suppress_preset_sync = true
	_acts_spin.value = float(int(p.get("acts", 3)))
	_cols_spin.value = float(int(p.get("cols", 3)))
	_rows_spin.value = float(int(p.get("rows", 4)))
	_suppress_preset_sync = false


## Updates the Advanced Matrix Dimensions toggle arrow text.
func _update_advanced_toggle_text() -> void:
	_advanced_toggle_btn.text = Loc.t(
		"advanced_matrix_expanded" if _dims_grid.visible else "advanced_matrix_collapsed"
	)



## Rebuilds the Recent Projects card list filtered by the search query.
func _refresh_projects_list() -> void:
	_projects_dirty = false
	_refresh_queued = false
	if _search_debounce_timer != null:
		_search_debounce_timer.stop()
	_refresh_count += 1
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_projects_list)
	for child: Node in _projects_list.get_children():
		child.queue_free()

	var query: String = _search_edit.text.strip_edges().to_lower()
	var all_projects: Array[Dictionary] = DataStore.list_project_summaries()
	var starter_id: String = StarterProjectLoaderCls.get_starter_project_id()
	var shown_count: int = 0

	for proj: Dictionary in all_projects:
		var title: String = str(proj.get("title", "")).strip_edges()
		var premise: String = str(proj.get("premise", "")).strip_edges()
		var fw_id: String = str(proj.get("framework_id", "none"))
		if not query.is_empty():
			var hay: String = (title + " " + premise + " " + fw_id).to_lower()
			if not hay.contains(query):
				continue
		_projects_list.add_child(_build_project_card(proj, starter_id))
		shown_count += 1

	_empty_hint.visible = (shown_count == 0)
	FocusLifecycleCls.restore_list_focus(_projects_list, focus_state, _search_edit)


## Builds a single interactive project card with metadata and action buttons.
func _build_project_card(proj: Dictionary, starter_id: String = "") -> PanelContainer:
	var proj_id: String = str(proj.get("id", ""))
	var title: String = str(proj.get("title", proj_id))
	var premise: String = str(proj.get("premise", "")).strip_edges()
	var updated_at: String = str(proj.get("updated_at", ""))
	var fw_id: String = str(proj.get("framework_id", "none"))
	var ch_count: int = int(proj.get("chapter_count", 1))
	var placed_count: int = int(proj.get("beat_count", 0))

	var is_active: bool = (proj_id == DataStore.active_project_id and not proj_id.is_empty())
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border_col: Color = ThemeBuilder.ACCENT if is_active else ThemeBuilder.BORDER
	var bg_col: Color = ThemeBuilder.BG_ELEVATED if is_active else ThemeBuilder.BG_PANEL
	card.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(bg_col, border_col, 5, 10, 8)
	)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 5)
	card.add_child(vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 8)
	vbox.add_child(top_row)

	var title_lbl: Label = Label.new()
	title_lbl.text = title
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.add_theme_font_size_override(&"font_size", 15)
	top_row.add_child(title_lbl)

	var meta_lbl: Label = Label.new()
	var ch_fmt: String = Loc.t("chapters_count_fmt")
	var ch_txt: String = ch_fmt % ch_count if ch_fmt.contains("%d") else "%d chapters" % ch_count
	var beats_fmt: String = Loc.t("beats_summary_fmt")
	var beats_txt: String = (
		beats_fmt % placed_count if beats_fmt.contains("%d") else "%d beats" % placed_count
	)
	var fw_txt: String = DataStore.get_framework_name(fw_id)
	meta_lbl.text = "%s  |  %s  |  %s  |  %s" % [ch_txt, beats_txt, fw_txt, updated_at]
	meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	meta_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	meta_lbl.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(meta_lbl)

	if not premise.is_empty():
		var prem_lbl: Label = Label.new()
		prem_lbl.text = premise
		prem_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		prem_lbl.max_lines_visible = 2
		prem_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
		prem_lbl.add_theme_font_size_override(&"font_size", 13)
		vbox.add_child(prem_lbl)

	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.add_theme_constant_override(&"h_separation", 6)
	btn_row.add_theme_constant_override(&"v_separation", 4)
	vbox.add_child(btn_row)

	var open_btn: Button = Button.new()
	open_btn.text = Loc.t("open_btn")
	open_btn.pressed.connect(_on_open_project_pressed.bind(proj_id))
	FocusLifecycleCls.tag_list_control(open_btn, proj_id, "open")
	btn_row.add_child(open_btn)

	var rename_btn: Button = Button.new()
	rename_btn.name = "RenameProjectBtn"
	rename_btn.text = _loc_fallback("rename_btn", "Rename", "Переименовать")
	rename_btn.pressed.connect(_on_rename_project_pressed.bind(proj_id, title, _search_edit))
	FocusLifecycleCls.tag_list_control(rename_btn, proj_id, "rename")
	btn_row.add_child(rename_btn)

	var export_menu_btn: MenuButton = MenuButton.new()
	export_menu_btn.name = "ExportMenuBtn"
	export_menu_btn.text = _loc_fallback("export_menu_btn", "Export ▾", "Экспорт ▾")
	export_menu_btn.flat = false
	export_menu_btn.focus_mode = Control.FOCUS_ALL
	var export_popup: PopupMenu = export_menu_btn.get_popup()
	export_popup.add_item(_loc_fallback("export_item_bundle", "Bundle .kgb.zip", "Архив .kgb.zip"), 0)
	export_popup.add_item(_loc_fallback("export_item_gdd", "One-Page GDD .md", "GDD на 1 стр. .md"), 1)
	export_popup.add_item(_loc_fallback("export_item_project_json", "Project JSON", "JSON проекта"), 2)
	export_popup.add_item(_loc_fallback("export_item_script_json", "Script JSON", "JSON сценария"), 3)
	export_popup.add_item(_loc_fallback("export_item_csv", "CSV", "CSV"), 4)
	export_popup.add_separator()
	var engine_submenu: PopupMenu = PopupMenu.new()
	engine_submenu.name = "ExportEngineSubmenu"
	NarrativeExporterCls.populate_export_popup(engine_submenu, DataStore.language)
	engine_submenu.id_pressed.connect(_on_export_engine_selected.bind(proj_id))
	export_popup.add_child(engine_submenu)
	export_popup.add_submenu_node_item(
		_loc_fallback("export_item_engines", "Game Engines...", "Игровые движки..."),
		engine_submenu,
		5
	)
	export_popup.id_pressed.connect(_on_export_menu_selected.bind(proj_id))
	FocusLifecycleCls.tag_list_control(export_menu_btn, proj_id, "export")
	btn_row.add_child(export_menu_btn)

	var resolved_starter_id: String = (
		starter_id if not starter_id.is_empty()
		else StarterProjectLoaderCls.get_starter_project_id()
	)
	if proj_id == resolved_starter_id:
		var reset_btn: Button = Button.new()
		reset_btn.name = "ResetStarterCardBtn"
		reset_btn.text = Loc.t("reset_starter_btn")
		reset_btn.pressed.connect(_on_reset_starter_pressed.bind(_search_edit))
		FocusLifecycleCls.tag_list_control(reset_btn, proj_id, "reset_starter")
		btn_row.add_child(reset_btn)

	var more_btn: MenuButton = MenuButton.new()
	more_btn.name = "MoreActionsBtn"
	more_btn.text = "⋯"
	more_btn.flat = false
	more_btn.focus_mode = Control.FOCUS_ALL
	more_btn.custom_minimum_size = Vector2(32, 0)
	var more_popup: PopupMenu = more_btn.get_popup()
	more_popup.add_item(Loc.t("duplicate_btn"), 0)
	more_popup.add_item(Loc.t("delete_btn"), 1)
	more_popup.add_item(
		_loc_fallback("open_project_folder_btn", "Open Project Folder", "Открыть папку проекта"),
		2
	)
	more_popup.id_pressed.connect(_on_more_action_selected.bind(proj_id, title))
	FocusLifecycleCls.tag_list_control(more_btn, proj_id, "more")
	btn_row.add_child(more_btn)

	return card


## Opens the bundled starter project in Beat Studio from the Quick-Start strip.
func _on_open_starter_pressed() -> void:
	var sid: String = DataStore.open_starter_project()
	if not sid.is_empty():
		Events.switch_main_tab.emit(2)


## Prompts confirmation before overwriting the starter project and clearing its history.
func _on_reset_starter_pressed(fallback_ctrl: Control = null) -> void:
	var fallback: Control = fallback_ctrl if fallback_ctrl != null else _search_edit
	FocusLifecycleCls.open_modal(
		_reset_starter_dialog, _reset_starter_dialog.get_ok_button(), fallback
	)


## Re-seeds the starter project in the active language after user confirmation.
func _on_reset_starter_confirmed() -> void:
	var sid: String = DataStore.reset_starter_project(false)
	if not sid.is_empty():
		_status_label.text = Loc.t("status_starter_reset")
		_request_projects_refresh()


## Dismisses the Quick-Start strip and persists the preference.
func _on_dismiss_quick_start_pressed() -> void:
	_quick_start_panel.visible = false
	FocusLifecycleCls.focus_view(self, _title_edit)
	DataStore.set_quick_start_dismissed(true)


## Applies the selected structure preset to the hidden or expanded matrix SpinBoxes.
func _on_preset_selected(index: int) -> void:
	_apply_preset_index(index)
	if index >= 0 and index < STRUCTURE_PRESETS.size():
		_preset_option.tooltip_text = _format_preset_tooltip(STRUCTURE_PRESETS[index])
	_update_preset_info_panel(index)


## Updates the inline preset summary text when the preset dropdown receives focus.
func _on_preset_focus_entered() -> void:
	_update_preset_info_panel(maxi(0, _preset_option.selected))


## Toggles optional collapse or expansion of the preset summary on explicit badge click.
func _on_preset_info_badge_toggled(toggled_on: bool) -> void:
	if toggled_on:
		_update_preset_info_panel(maxi(0, _preset_option.selected))
	_preset_info_panel.visible = toggled_on


## Dynamically updates the preset summary as the user highlights items inside the open popup.
func _on_preset_popup_id_focused(id: int) -> void:
	_update_preset_info_panel(id)


## Restores selected preset summary when the preset dropdown popup closes.
func _on_preset_popup_hidden() -> void:
	_update_preset_info_panel(maxi(0, _preset_option.selected))
## Shows or hides the custom matrix dimension SpinBoxes.
func _on_advanced_toggled(toggled_on: bool) -> void:
	_dims_grid.visible = toggled_on
	_update_advanced_toggle_text()


## Syncs the preset dropdown when the user manually edits Acts, Cols, or Rows.
func _on_custom_dim_changed(_val: float) -> void:
	if _suppress_preset_sync:
		return
	var a: int = int(_acts_spin.value)
	var c: int = int(_cols_spin.value)
	var r: int = int(_rows_spin.value)
	var match_idx: int = STRUCTURE_PRESETS.size() - 1
	for i: int in range(STRUCTURE_PRESETS.size()):
		var p: Dictionary = STRUCTURE_PRESETS[i]
		if (
			str(p.get("id", "")) != "custom"
			and int(p.get("acts", 0)) == a
			and int(p.get("cols", 0)) == c
			and int(p.get("rows", 0)) == r
		):
			match_idx = i
			break
	_preset_option.select(match_idx)
	_update_preset_info_panel(match_idx)


## Creates a new project from form inputs, activates it, and switches to Beat Studio.
func _on_create_open_pressed() -> void:
	var title: String = _title_edit.text.strip_edges()
	var first_ch: String = _first_ch_edit.text.strip_edges()
	var template_id: String = _get_selected_template_id()
	if first_ch.is_empty():
		first_ch = "Chapter 1"
	var created: Dictionary = DataStore.create_project(
		title,
		int(_acts_spin.value),
		int(_cols_spin.value),
		int(_rows_spin.value),
		_premise_edit.text.strip_edges(),
		first_ch,
		template_id
	)
	if created.is_empty():
		return
	var proj_id: String = str(created.get("id", ""))
	_title_edit.text = ""
	_first_ch_edit.text = ""
	_premise_edit.text = ""
	DataStore.set_active_project(proj_id)
	Events.switch_main_tab.emit(2)


## Opens an existing project in Beat Studio.
func _on_open_project_pressed(proj_id: String) -> void:
	DataStore.set_active_project(proj_id)
	Events.switch_main_tab.emit(2)


## Duplicates an existing project asynchronously (list refreshes via project_created signal).
func _on_duplicate_project_pressed(proj_id: String) -> void:
	var pid: String = proj_id.strip_edges()
	if pid.is_empty():
		return
	if _busy_project_ops.has(pid) or DataStore.is_project_lifecycle_busy(pid):
		_status_label.text = Loc.t("status_project_busy")
		return
	_busy_project_ops[pid] = "duplicate"
	_status_label.text = Loc.t("status_duplicating_project")
	DataStore.duplicate_project_async(pid, _on_duplicate_project_completed)


## Updates UI status when asynchronous project duplication finishes.
func _on_duplicate_project_completed(res: Dictionary) -> void:
	var src_id: String = str(res.get("source_id", ""))
	if not src_id.is_empty():
		_busy_project_ops.erase(src_id)
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if not bool(res.get("ok", false)):
		if bool(res.get("busy", false)):
			_status_label.text = Loc.t("status_project_busy")
		else:
			_status_label.text = _format_status(
				"status_duplicate_failed", str(res.get("error", ""))
			)
		return
	var proj_var: Variant = res.get("project")
	var new_id: String = str(res.get("project_id", ""))
	var title: String = (
		str((proj_var as Dictionary).get("title", new_id)) if proj_var is Dictionary else new_id
	)
	_status_label.text = _format_status("status_duplicated_project", title)


## Opens the OS-native dialog to import `.kgb.zip`, `.fountain`, `.fdx`, `.md`, or `.json` files.
func _on_import_project_pressed() -> void:
	_prepare_dialog_dir(_import_dialog)
	FocusLifecycleCls.open_modal(_import_dialog, null, _import_btn)


## Routes the selected file to native JSON import or bundle/script/narrative preview confirmation.
func _on_import_file_selected(path: String) -> void:
	var clean_path: String = path.strip_edges()
	var lower: String = clean_path.to_lower()
	_script_preview_seq += 1
	_script_preview_busy = false
	_pending_import_path = ""
	_pending_preview_project = {}
	if lower.ends_with(".json") and not lower.ends_with(".articy.json"):
		var dialect_res: Dictionary = NarrativeImporterCls.detect_file_json_dialect(clean_path)
		if not bool(dialect_res.get("ok", false)):
			_status_label.text = _format_status(
				"status_import_failed", str(dialect_res.get("error", ""))
			)
			return
		var dialect: String = str(dialect_res.get("dialect", ""))
		if dialect == NarrativeImporterCls.DIALECT_NATIVE:
			var imported: Dictionary = DataStore.import_project_json(clean_path)
			if imported.is_empty():
				_status_label.text = Loc.t("status_import_project_err")
				return
			var title: String = str(imported.get("title", ""))
			_status_label.text = _format_status("status_imported_project", title)
			_refresh_projects_list()
			return
	if lower.ends_with(".kgb.zip") or lower.ends_with(".zip"):
		var preview: Dictionary = ProjectBundleCls.inspect_bundle(clean_path)
		if not bool(preview.get("ok", false)):
			_status_label.text = _format_status(
				"status_import_failed", str(preview.get("error", ""))
			)
			return
		_show_import_preview(clean_path, preview)
		return
	var req_id: int = _script_preview_seq
	_script_preview_busy = true
	_status_label.text = Loc.t("status_importing_script")
	DataStore.preview_script_import_async(
		clean_path, _on_script_preview_completed.bind(req_id, clean_path)
	)


## Handles async script preview completion, caching the parsed project and opening preview dialog.
func _on_script_preview_completed(
	preview: Dictionary, req_id: int, clean_path: String
) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if req_id != _script_preview_seq:
		return
	_script_preview_busy = false
	if not bool(preview.get("ok", false)):
		_pending_import_path = ""
		_pending_preview_project = {}
		_status_label.text = _format_status("status_import_failed", str(preview.get("error", "")))
		return
	var proj_var: Variant = preview.get("project")
	_pending_preview_project = proj_var as Dictionary if proj_var is Dictionary else {}
	_show_import_preview(clean_path, preview)


## Populates and opens the import preview confirmation dialog for a parsed bundle or script.
func _show_import_preview(clean_path: String, preview: Dictionary) -> void:
	_pending_import_path = clean_path
	var header: String = Loc.t("import_preview_summary_fmt") % [
		str(preview.get("title", "")),
		str(preview.get("format", "")),
		int(preview.get("chapters_count", 0)),
		int(preview.get("beats_count", 0)),
		int(preview.get("media_count", 0))
	]
	var lines: Array[String] = [header]
	if preview.has("links_count") or preview.has("entities_count"):
		lines.append(
			Loc.t("import_preview_narrative_meta_fmt")
			% [int(preview.get("links_count", 0)), int(preview.get("entities_count", 0))]
		)
	var preserved_n: int = int(preview.get("preserved_lines_count", 0))
	if preserved_n > 0:
		lines.append(Loc.t("import_preview_preserved_lines_fmt") % preserved_n)
	lines.append("")
	var summaries_var: Variant = preview.get("chapter_summaries")
	if summaries_var is Array:
		for ch_sum: Variant in (summaries_var as Array):
			lines.append("- %s" % str(ch_sum))
	_import_preview_text.text = "\n".join(lines)
	FocusLifecycleCls.open_modal(
		_import_preview_dialog, _import_preview_dialog.get_ok_button(), _import_btn
	)


## Clears pending import state when the user cancels the preview dialog.
func _on_import_preview_canceled() -> void:
	_script_preview_seq += 1
	_script_preview_busy = false
	_pending_import_path = ""
	_pending_preview_project = {}


## Prompts an OS-native save dialog to export a project as portable JSON.
func _on_export_json_pressed(proj_id: String) -> void:
	DataStore.flush_pending_edits_for_project(proj_id)
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	_pending_export_mode = "json"
	_pending_export_project_id = proj_id
	_pending_export_content = ""
	var stem: String = _sanitize_export_stem(str(proj.get("title", "")), proj_id)
	_export_dialog.title = Loc.t("export_project_json_title")
	if _review_dialog != null:
		_review_dialog.apply_localization()
	_export_dialog.filters = PackedStringArray(["*.json ; Project JSON"])
	_prepare_dialog_dir(_export_dialog)
	_export_dialog.current_file = "%s.json" % stem
	FocusLifecycleCls.open_modal(_export_dialog, null, _search_edit)


## Prompts an OS-native save dialog to export a project as a One-Page GDD Markdown file.
func _on_export_gdd_pressed(proj_id: String) -> void:
	DataStore.flush_pending_edits_for_project(proj_id)
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	_pending_export_mode = "gdd"
	_pending_export_project_id = proj_id
	_pending_export_content = DataStore.Tools.format_one_page_gdd_markdown(
		proj, DataStore.language
	)
	var stem: String = "%s_one_page_gdd" % _sanitize_export_stem(
		str(proj.get("title", "")), proj_id
	)
	_export_dialog.title = Loc.t("export_gdd_title")
	_export_dialog.filters = PackedStringArray(["*.md ; Markdown"])
	_prepare_dialog_dir(_export_dialog)
	_export_dialog.current_file = "%s.md" % stem
	FocusLifecycleCls.open_modal(_export_dialog, null, _search_edit)


## Writes the queued JSON, Markdown, or bundle export to the path selected in the save dialog.
func _on_export_file_selected(path: String) -> void:
	var target_path: String = path.strip_edges()
	var mode: String = _pending_export_mode
	var proj_id: String = _pending_export_project_id
	var content: String = _pending_export_content
	_clear_pending_export()
	if target_path.is_empty() or mode.is_empty():
		return
	if mode == "json":
		if not target_path.to_lower().ends_with(".json"):
			target_path += ".json"
		var out_json: String = DataStore.export_project_json(proj_id, target_path)
		if out_json.is_empty():
			_status_label.text = Loc.t("status_export_failed")
			return
		_status_label.text = _format_status("status_exported_json", out_json)
		return
	if mode == "gdd":
		if not target_path.to_lower().ends_with(".md"):
			target_path += ".md"
		var out_md: String = DataStore.export_text_file(target_path, "md", content, true)
		if out_md.is_empty():
			_status_label.text = Loc.t("status_export_failed")
			return
		_status_label.text = _format_status("status_exported_md", out_md)
		return
	if mode == "bundle":
		if _bundle_op_busy:
			_status_label.text = Loc.t("status_bundle_busy")
			return
		_bundle_op_busy = true
		_status_label.text = Loc.t("status_exporting_bundle")
		DataStore.export_project_bundle_async(proj_id, _on_export_bundle_completed, target_path)


## Clears pending export state quietly when the user cancels the save dialog.
func _on_export_dialog_canceled() -> void:
	_clear_pending_export()


## Resets pending export state variables.
func _clear_pending_export() -> void:
	_pending_export_mode = ""
	_pending_export_project_id = ""
	_pending_export_content = ""


## Points a file dialog at `DataStore.md_export_dir` if available.
func _prepare_dialog_dir(dlg: FileDialog) -> void:
	var export_dir: String = DataStore.md_export_dir.strip_edges()
	if export_dir.is_empty():
		export_dir = DataStore.Tools.get_default_md_export_dir()
	if not export_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(export_dir)
		if DirAccess.dir_exists_absolute(export_dir):
			dlg.current_dir = export_dir


## Sanitizes a suggested filename stem for native save dialogs.
func _sanitize_export_stem(raw: String, fallback: String) -> String:
	var out: String = raw.strip_edges()
	for bad_char: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", ".."]:
		out = out.replace(bad_char, "_")
	return out if not out.is_empty() else fallback


## Formats a localized status string with a single `%s` argument.
func _format_status(loc_key: String, value: String) -> String:
	var fmt: String = Loc.t(loc_key)
	return fmt % value if fmt.contains("%s") else "%s: %s" % [fmt, value]


## Exports an existing project into the selected game-engine narrative format and companion table.
func _on_export_engine_selected(id: int, proj_id: String) -> void:
	var fmt_id: String = NarrativeExporterCls.get_format_id_by_index(id)
	if fmt_id.is_empty():
		return
	DataStore.flush_pending_edits_for_project(proj_id)
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	if is_instance_valid(_export_validation_dialog):
		var diag: Dictionary = NarrativeExporterCls.validate_project_for_export(
			proj, "", DataStore.language
		)
		if bool(diag.get("has_warnings", false)):
			_pending_engine_export = {"fmt_id": fmt_id, "proj_id": proj_id}
			_export_validation_dialog.open_for_diagnostics(diag, _search_edit)
			return
	_execute_engine_export(fmt_id, proj_id, proj)


## Executes the deferred engine export after the writer confirms pre-export warnings.
func _on_engine_export_validation_confirmed() -> void:
	var pending: Dictionary = _pending_engine_export.duplicate(true)
	_pending_engine_export = {}
	var fmt_id: String = str(pending.get("fmt_id", ""))
	var proj_id: String = str(pending.get("proj_id", ""))
	if fmt_id.is_empty() or proj_id.is_empty():
		return
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	_execute_engine_export(fmt_id, proj_id, proj)


## Clears deferred engine export state when the writer cancels pre-export warnings.
func _on_engine_export_validation_canceled() -> void:
	_pending_engine_export = {}


## Serializes and saves `proj` to the requested game-engine format bundle and updates status text.
func _execute_engine_export(fmt_id: String, proj_id: String, proj: Dictionary) -> void:
	var bundle: Dictionary = NarrativeExporterCls.export_project_bundle(
		fmt_id, proj, "", DataStore.language, "csv"
	)
	var ext: String = str(bundle.get("script_ext", NarrativeExporterCls.get_format_extension(fmt_id)))
	var content: String = str(bundle.get("script_content", ""))
	var table_ext: String = str(bundle.get("table_ext", "strings.csv"))
	var table_content: String = str(bundle.get("table_content", ""))
	var stem: String = str(proj.get("title", proj_id)).strip_edges()
	var out_path: String = DataStore.export_text_file(stem, ext, content)
	if out_path.is_empty():
		var err_fmt: String = Loc.t("status_export_failed")
		_status_label.text = (
			err_fmt % ext if err_fmt.contains("%s") else "Export failed (.%s)" % ext
		)
		return
	var table_stem: String = out_path
	var dot_ext: String = "." + ext
	if table_stem.to_lower().ends_with(dot_ext.to_lower()):
		table_stem = table_stem.substr(0, table_stem.length() - dot_ext.length())
	var table_path: String = DataStore.export_text_file(
		"%s.%s" % [table_stem, table_ext], table_ext, table_content, true
	)
	if not table_path.is_empty():
		var bundle_fmt: String = Loc.t("status_exported_engine_bundle")
		_status_label.text = (
			bundle_fmt % [out_path, table_path]
			if bundle_fmt.contains("%s")
			else "Exported: %s + %s" % [out_path, table_path]
		)
		return
	var ok_fmt: String = Loc.t("status_exported_engine")
	_status_label.text = (
		ok_fmt % out_path if ok_fmt.contains("%s") else "Exported: %s" % out_path
	)


## Prompts an OS-native save dialog to export a project and its media as a `.kgb.zip` bundle.
func _on_export_bundle_pressed(proj_id: String) -> void:
	if _bundle_op_busy:
		_status_label.text = Loc.t("status_bundle_busy")
		return
	DataStore.flush_pending_edits_for_project(proj_id)
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	_pending_export_mode = "bundle"
	_pending_export_project_id = proj_id
	_pending_export_content = ""
	var stem: String = _sanitize_export_stem(str(proj.get("title", "")), proj_id)
	_export_dialog.title = _loc_fallback(
		"export_bundle_title", "Export Project Bundle", "Экспорт архива проекта"
	)
	_export_dialog.filters = PackedStringArray(["*.kgb.zip ; KGB Project Bundle"])
	_prepare_dialog_dir(_export_dialog)
	_export_dialog.current_file = "%s.kgb.zip" % stem
	FocusLifecycleCls.open_modal(_export_dialog, null, _search_edit)


## Updates UI status when asynchronous `.kgb.zip` bundle export completes.
func _on_export_bundle_completed(res: Dictionary) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_bundle_op_busy = false
	if bool(res.get("ok", false)):
		var out_path: String = str(res.get("path", ""))
		var skipped: int = int(res.get("skipped_media_count", 0))
		if skipped > 0:
			_status_label.text = Loc.t("status_exported_bundle_skipped") % [out_path, skipped]
		else:
			_status_label.text = Loc.t("status_exported_bundle") % out_path
	else:
		_status_label.text = Loc.t("status_export_failed") % str(res.get("error", "bundle"))


## Exports an existing project's structured screenplay data as JSON or CSV.
func _on_export_structured_pressed(proj_id: String, fmt: String) -> void:
	DataStore.flush_pending_edits_for_project(proj_id)
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	var stem: String = str(proj.get("title", proj_id)).strip_edges()
	var content: String = (
		ScreenplayModelCls.export_project_json(proj, "", DataStore.language)
		if fmt == "json" else ScreenplayModelCls.export_project_csv(proj, "", DataStore.language)
	)
	var out_path: String = DataStore.export_text_file(stem, fmt, content)
	if out_path.is_empty():
		_status_label.text = Loc.t("status_export_failed") % (".%s" % fmt)
	else:
		_status_label.text = Loc.t("status_exported_file") % out_path


## Executes confirmed import asynchronously, activates the new project, and opens Beat Studio.
func _on_import_confirmed() -> void:
	if _bundle_op_busy:
		_status_label.text = Loc.t("status_bundle_busy")
		return
	var path: String = _pending_import_path
	var cached_proj: Dictionary = _pending_preview_project
	_pending_import_path = ""
	_pending_preview_project = {}
	if path.is_empty() and cached_proj.is_empty():
		return
	_bundle_op_busy = true
	_status_label.text = Loc.t("status_importing_bundle")
	if not cached_proj.is_empty():
		DataStore.commit_parsed_script_import_async(cached_proj, _on_import_completed)
	else:
		DataStore.import_project_file_async(path, _on_import_completed)


## Updates UI status, refreshes cards, and switches to Beat Studio after async import finishes.
func _on_import_completed(res: Dictionary) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	_bundle_op_busy = false
	if not bool(res.get("ok", false)):
		_status_label.text = Loc.t("status_import_failed") % str(res.get("error", ""))
		return
	var new_id: String = str(res.get("project_id", ""))
	var proj_var: Variant = res.get("project")
	var proj_title: String = (
		str((proj_var as Dictionary).get("title", new_id)) if proj_var is Dictionary else new_id
	)
	_status_label.text = Loc.t("status_import_ok") % proj_title
	if not new_id.is_empty():
		DataStore.set_active_project(new_id)
		var prop_var: Variant = res.get("extraction_proposals")
		if (
			prop_var is Dictionary
			and proj_var is Dictionary
			and PostGenExtractorCls.has_proposals(prop_var as Dictionary)
			and _review_dialog != null
		):
			_pending_import_project_id = new_id
			_pending_import_project = (proj_var as Dictionary).duplicate(true)
			_pending_import_proposals = (prop_var as Dictionary).duplicate(true)
			_review_dialog.open_with_proposals(_pending_import_proposals, _import_btn)
			return
		Events.switch_main_tab.emit(2)


## Applies confirmed entity/tag extractions from an imported script in one undoable save.
func _on_import_sync_confirmed(approved: Dictionary) -> void:
	var pid: String = _pending_import_project_id
	var proj: Dictionary = _pending_import_project
	var proposals: Dictionary = _pending_import_proposals
	_pending_import_project_id = ""
	_pending_import_project = {}
	_pending_import_proposals = {}
	if not pid.is_empty() and not proj.is_empty():
		var stats: Dictionary = PostGenExtractorCls.apply_approved_sync(proj, proposals, approved)
		if bool(stats.get("changed", false)):
			DataStore.save_project(pid, proj, "Sync imported script entities", "projects")
			var created_arr: Array = stats.get("created_entities", [])
			_status_label.text = Loc.t("postgen_sync_applied_fmt") % [
				created_arr.size(), int(stats.get("tags_added", 0)),
				int(stats.get("beats_updated", 0))
			]
	Events.switch_main_tab.emit(2)


## Clears pending import sync state when the user skips entity extraction after import.
func _on_import_sync_canceled() -> void:
	_pending_import_project_id = ""
	_pending_import_project = {}
	_pending_import_proposals = {}
	Events.switch_main_tab.emit(2)


## Routes selections from the unified `Export ▾` card menu button.
func _on_export_menu_selected(id: int, proj_id: String) -> void:
	match id:
		0:
			_on_export_bundle_pressed(proj_id)
		1:
			_on_export_gdd_pressed(proj_id)
		2:
			_on_export_json_pressed(proj_id)
		3:
			_on_export_structured_pressed(proj_id, "json")
		4:
			_on_export_structured_pressed(proj_id, "csv")


## Routes selections from the compact `⋯` card actions menu button.
func _on_more_action_selected(id: int, proj_id: String, title: String) -> void:
	match id:
		0:
			_on_duplicate_project_pressed(proj_id)
		1:
			_on_delete_project_pressed(proj_id, title)
		2:
			_on_open_project_folder_pressed(proj_id)


## Auto-creates and opens `user://projects_media/<safe_project_id>` in the OS file manager.
func _on_open_project_folder_pressed(proj_id: String) -> void:
	var safe_id: String = DataPathHelperCls.sanitize_filename(proj_id)
	if safe_id.is_empty():
		return
	var folder_path: String = "%s/%s" % [SafeLauncherCls.PROJECT_MEDIA_DIR, safe_id]
	var abs_dir: String = SafeLauncherCls.validate_user_directory(folder_path)
	if abs_dir.is_empty():
		return
	if not DirAccess.dir_exists_absolute(abs_dir):
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
		if mk_err != OK and not DirAccess.dir_exists_absolute(abs_dir):
			_status_label.text = _loc_fallback(
				"open_project_folder_err",
				"Could not create project folder.",
				"Не удалось создать папку проекта."
			)
			return
	SafeLauncherCls.open_user_directory(folder_path)


## Opens the rename confirmation dialog prefilled with the project's current title.
func _on_rename_project_pressed(
	proj_id: String, current_title: String, fallback_ctrl: Control = null
) -> void:
	_pending_rename_id = proj_id
	_rename_edit.text = current_title
	var fallback: Control = fallback_ctrl if fallback_ctrl != null else _search_edit
	FocusLifecycleCls.open_modal(_rename_dialog, _rename_edit, fallback)
	_rename_edit.select_all()


## Confirms rename when the user presses Enter inside the rename LineEdit.
func _on_rename_edit_submitted() -> void:
	_rename_dialog.hide()
	_on_rename_confirmed()


## Updates project title (and matching/empty screenplay title page) and persists via DataStore.
func _on_rename_confirmed() -> void:
	var pid: String = _pending_rename_id
	var new_title: String = _rename_edit.text.strip_edges()
	_pending_rename_id = ""
	if pid.is_empty() or new_title.is_empty():
		return
	var proj: Dictionary = DataStore.load_project(pid)
	if proj.is_empty():
		return
	var old_title: String = str(proj.get("title", "")).strip_edges()
	proj["title"] = new_title
	var script_var: Variant = proj.get("script")
	if script_var is Dictionary:
		var script_d: Dictionary = script_var
		var tp_var: Variant = script_d.get("title_page")
		if tp_var is Dictionary:
			var tp_d: Dictionary = tp_var
			var tp_title: String = str(tp_d.get("title", "")).strip_edges()
			if tp_title.is_empty() or tp_title == old_title:
				tp_d["title"] = new_title
				script_d["title_page"] = tp_d
				proj["script"] = script_d
	DataStore.save_project(pid, proj, "Rename project", "projects")
	_request_projects_refresh()


## Prompts confirmation before deleting a project.
func _on_delete_project_pressed(proj_id: String, title: String) -> void:
	var pid: String = proj_id.strip_edges()
	if pid.is_empty():
		return
	if _busy_project_ops.has(pid) or DataStore.is_project_lifecycle_busy(pid):
		_status_label.text = Loc.t("status_project_busy")
		return
	_pending_delete_id = pid
	var msg_fmt: String = Loc.t("confirm_delete_project")
	_delete_dialog.dialog_text = (
		msg_fmt % title if msg_fmt.contains("%s") else "%s (%s)" % [msg_fmt, title]
	)
	FocusLifecycleCls.open_modal(_delete_dialog, _delete_dialog.get_ok_button(), _search_edit)


## Executes confirmed project deletion asynchronously (list refreshes via project_deleted signal).
func _on_delete_confirmed() -> void:
	var pid: String = _pending_delete_id
	_pending_delete_id = ""
	if pid.is_empty():
		return
	if _busy_project_ops.has(pid) or DataStore.is_project_lifecycle_busy(pid):
		_status_label.text = Loc.t("status_project_busy")
		return
	_busy_project_ops[pid] = "delete"
	_status_label.text = Loc.t("status_deleting_project")
	DataStore.delete_project_async(pid, _on_delete_project_completed)


## Updates UI status when asynchronous project deletion finishes.
func _on_delete_project_completed(res: Dictionary) -> void:
	var pid: String = str(res.get("project_id", ""))
	if not pid.is_empty():
		_busy_project_ops.erase(pid)
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if not bool(res.get("ok", false)):
		if bool(res.get("busy", false)):
			_status_label.text = Loc.t("status_project_busy")
		else:
			_status_label.text = _format_status(
				"status_delete_failed", str(res.get("error", ""))
			)
		return
	_status_label.text = Loc.t("status_deleted_project")


## Schedules a debounced in-memory filter rebuild when search text changes.
func _on_search_changed(_new_text: String) -> void:
	if not is_visible_in_tree():
		_projects_dirty = true
		return
	if _search_debounce_timer != null and is_inside_tree():
		_search_debounce_timer.start()
	else:
		_refresh_projects_list()


## Flushes debounced search query filtering when the search timer expires.
func _on_search_debounce_timeout() -> void:
	if not is_visible_in_tree():
		_projects_dirty = true
		return
	_refresh_projects_list()


## Marks project list dirty and coalesces visible refreshes into one deferred rebuild.
func _request_projects_refresh() -> void:
	_projects_dirty = true
	if not is_visible_in_tree():
		return
	if _refresh_queued:
		return
	_refresh_queued = true
	call_deferred(&"_flush_projects_refresh")


## Flushes a coalesced deferred projects list rebuild if still visible and dirty.
func _flush_projects_refresh() -> void:
	_refresh_queued = false
	if not _projects_dirty or not is_visible_in_tree():
		return
	_refresh_projects_list()


## Flushes deferred project card rebuilds once when this tab becomes visible again.
func _on_visibility_changed() -> void:
	if is_visible_in_tree() and _projects_dirty:
		_refresh_projects_list()


## Refreshes project cards when project data changes globally.
func _on_projects_changed(_project_id: String) -> void:
	_request_projects_refresh()


## Refreshes localized labels and cards on EN/RU language toggle.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	_request_projects_refresh()


## Handles centralized desktop shortcuts dispatched from MainController.
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	if action_name == &"find":
		ShortcutHelperCls.focus_search_field(_search_edit)
	elif action_name == &"cancel_or_clear":
		handled = ShortcutHelperCls.clear_and_blur_search(_search_edit)
	elif action_name == &"new_item":
		_title_edit.grab_focus()
		_title_edit.select_all()
	elif action_name == &"save":
		if not _title_edit.text.strip_edges().is_empty():
			_on_create_open_pressed()
		elif not DataStore.active_project_id.is_empty():
			var proj: Dictionary = DataStore.load_project(DataStore.active_project_id)
			if not proj.is_empty():
				DataStore.save_project(str(proj.get("id", "")), proj)
				_status_label.text = Loc.t("status_saved_project")
	elif action_name == &"export":
		if not DataStore.active_project_id.is_empty():
			_on_export_gdd_pressed(DataStore.active_project_id)
		else:
			handled = false
	else:
		handled = false
	return handled
