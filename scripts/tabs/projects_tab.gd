## Projects tab for creating, searching, opening, duplicating, exporting, and deleting projects.
class_name ProjectsTab
extends MarginContainer

## Schema query helper preload for multi-chapter beat totals and active chapter metadata.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Bundle export/import helper preload for `.kgb.zip` previews.
const ProjectBundleCls = preload("res://scripts/data/project_bundle.gd")

## Script importer helper preload for `.fountain` and `.md` previews.
const ScriptImporterCls = preload("res://scripts/data/script_importer.gd")

## Screenplay model helper preload for structured JSON and CSV export.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Project ID queued for deletion confirmation.
var _pending_delete_id: String = ""

## Selected file path queued for import preview confirmation.
var _pending_import_path: String = ""

## Left card header label.
@onready var _new_header: Label = $MainSplit/NewProjectPanel/NewVBox/NewProjectHeader

## New project title label and input.
@onready var _title_label: Label = $MainSplit/NewProjectPanel/NewVBox/TitleLabel
@onready var _title_edit: LineEdit = $MainSplit/NewProjectPanel/NewVBox/TitleEdit

## Optional first chapter title label and input.
@onready var _first_ch_label: Label = $MainSplit/NewProjectPanel/NewVBox/FirstChapterLabel
@onready var _first_ch_edit: LineEdit = $MainSplit/NewProjectPanel/NewVBox/FirstChapterEdit

## Matrix dimension labels and SpinBoxes (Acts, Cols/Act, Rows).
@onready var _acts_label: Label = $MainSplit/NewProjectPanel/NewVBox/DimsGrid/ActsLabel
@onready var _acts_spin: SpinBox = $MainSplit/NewProjectPanel/NewVBox/DimsGrid/ActsSpin
@onready var _cols_label: Label = $MainSplit/NewProjectPanel/NewVBox/DimsGrid/ColsLabel
@onready var _cols_spin: SpinBox = $MainSplit/NewProjectPanel/NewVBox/DimsGrid/ColsSpin
@onready var _rows_label: Label = $MainSplit/NewProjectPanel/NewVBox/DimsGrid/RowsLabel
@onready var _rows_spin: SpinBox = $MainSplit/NewProjectPanel/NewVBox/DimsGrid/RowsSpin

## New project premise label and TextEdit.
@onready var _premise_label: Label = $MainSplit/NewProjectPanel/NewVBox/PremiseLabel
@onready var _premise_edit: TextEdit = $MainSplit/NewProjectPanel/NewVBox/PremiseEdit

## Primary CTA button creating and opening the new project in Beat Studio.
@onready var _create_open_btn: Button = $MainSplit/NewProjectPanel/NewVBox/CreateOpenBtn

## Status feedback label inside left panel.
@onready var _status_label: Label = $MainSplit/NewProjectPanel/NewVBox/StatusLabel

## Right pane header, import button, and search input.
@onready var _recent_header: Label = (
	$MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/RecentHeader
)
@onready var _import_btn: Button = (
	$MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/ImportProjectBtn
)
@onready var _search_edit: LineEdit = (
	$MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/SearchEdit
)

## Empty list guidance label and projects card container.
@onready var _empty_hint: Label = $MainSplit/RecentProjectsPanel/RecentVBox/EmptyHintLabel
@onready var _projects_list: VBoxContainer = (
	$MainSplit/RecentProjectsPanel/RecentVBox/ProjectsScroll/ProjectsList
)

## Confirmation dialog guarding project deletion.
@onready var _delete_dialog: ConfirmationDialog = $DeleteConfirmDialog

## Native file picker and preview dialog for importing `.kgb.zip`, `.fountain`, and `.md`.
@onready var _import_dialog: FileDialog = $ImportFileDialog
@onready var _import_preview_dialog: ConfirmationDialog = $ImportPreviewDialog
@onready var _import_preview_text: RichTextLabel = $ImportPreviewDialog/PreviewText


## Connects UI and global Events signals, applies localization, and populates projects list.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_create_open_btn.pressed.connect(_on_create_open_pressed)
	_import_btn.pressed.connect(_on_import_project_pressed)
	_import_dialog.file_selected.connect(_on_import_file_selected)
	_import_preview_dialog.confirmed.connect(_on_import_confirmed)
	_search_edit.text_changed.connect(_on_search_changed)
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	_import_dialog.filters = PackedStringArray([
		"*.kgb.zip,*.fountain,*.md ; Supported Imports (*.kgb.zip, *.fountain, *.md)",
		"*.kgb.zip ; KGB Project Bundle (*.kgb.zip)",
		"*.fountain ; Fountain Screenplay (*.fountain)",
		"*.md ; Markdown Outline (*.md)"
	])

	Events.project_created.connect(_on_projects_changed)
	Events.project_opened.connect(_on_projects_changed)
	Events.project_saved.connect(_on_projects_changed)
	Events.project_deleted.connect(_on_projects_changed)
	Events.language_changed.connect(_on_language_changed)

	_apply_localization()
	_refresh_projects_list()


## Disconnects global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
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
	assert(_title_edit != null)
	assert(_first_ch_edit != null)
	assert(_acts_spin != null)
	assert(_cols_spin != null)
	assert(_rows_spin != null)
	assert(_premise_edit != null)
	assert(_create_open_btn != null)
	assert(_import_btn != null)
	assert(_projects_list != null)
	assert(_delete_dialog != null)
	assert(_import_dialog != null)
	assert(_import_preview_dialog != null)
	assert(_import_preview_text != null)


## Applies localized EN/RU labels and placeholders across the Projects tab.
func _apply_localization() -> void:
	_new_header.text = Loc.t("projects_new_hdr")
	_title_label.text = Loc.t("project_title_lbl")
	_title_edit.placeholder_text = Loc.t("project_title_ph")
	_first_ch_label.text = Loc.t("first_chapter_lbl")
	_first_ch_edit.placeholder_text = Loc.t("chapter_name_ph")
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
	_delete_dialog.title = Loc.t("delete_btn")
	_import_dialog.title = Loc.t("import_dialog_title")
	_import_preview_dialog.title = Loc.t("import_preview_title")
	_import_preview_dialog.ok_button_text = Loc.t("import_confirm_btn")


## Rebuilds the Recent Projects card list filtered by the search query.
func _refresh_projects_list() -> void:
	for child: Node in _projects_list.get_children():
		child.queue_free()

	var query: String = _search_edit.text.strip_edges().to_lower()
	var all_projects: Array[Dictionary] = DataStore.list_projects()
	var shown_count: int = 0

	for proj: Dictionary in all_projects:
		var title: String = str(proj.get("title", "")).strip_edges()
		var premise: String = str(proj.get("premise", "")).strip_edges()
		var fw_id: String = str(proj.get("framework_id", "none"))
		if not query.is_empty():
			var hay: String = (title + " " + premise + " " + fw_id).to_lower()
			if not hay.contains(query):
				continue
		_projects_list.add_child(_build_project_card(proj))
		shown_count += 1

	_empty_hint.visible = (shown_count == 0)


## Builds a single interactive project card with metadata and action buttons.
func _build_project_card(proj: Dictionary) -> PanelContainer:
	var proj_id: String = str(proj.get("id", ""))
	var title: String = str(proj.get("title", proj_id))
	var premise: String = str(proj.get("premise", "")).strip_edges()
	var updated_at: String = str(proj.get("updated_at", ""))
	var active_ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var fw_id: String = str(active_ch.get("framework_id", proj.get("framework_id", "none")))
	var chapters_var: Variant = proj.get("chapters")
	var ch_count: int = 1
	if chapters_var is Array:
		var chapters_arr: Array = chapters_var
		ch_count = chapters_arr.size()
	var placed_count: int = ProjectSchemaCls.count_total_beats(proj)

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

	var btn_row: HBoxContainer = HBoxContainer.new()
	btn_row.add_theme_constant_override(&"separation", 6)
	vbox.add_child(btn_row)

	var open_btn: Button = Button.new()
	open_btn.text = Loc.t("open_btn")
	open_btn.pressed.connect(_on_open_project_pressed.bind(proj_id))
	btn_row.add_child(open_btn)

	var dup_btn: Button = Button.new()
	dup_btn.text = Loc.t("duplicate_btn")
	dup_btn.pressed.connect(_on_duplicate_project_pressed.bind(proj_id))
	btn_row.add_child(dup_btn)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	var del_btn: Button = Button.new()
	del_btn.text = Loc.t("delete_btn")
	del_btn.pressed.connect(_on_delete_project_pressed.bind(proj_id, title))
	btn_row.add_child(del_btn)

	var exp_row: HFlowContainer = HFlowContainer.new()
	exp_row.add_theme_constant_override(&"h_separation", 6)
	exp_row.add_theme_constant_override(&"v_separation", 4)
	vbox.add_child(exp_row)

	var bundle_btn: Button = Button.new()
	bundle_btn.text = Loc.t("export_bundle_btn")
	bundle_btn.pressed.connect(_on_export_bundle_pressed.bind(proj_id))
	exp_row.add_child(bundle_btn)

	var export_btn: Button = Button.new()
	export_btn.text = Loc.t("export_gdd_btn")
	export_btn.pressed.connect(_on_export_gdd_pressed.bind(proj_id))
	exp_row.add_child(export_btn)

	var json_btn: Button = Button.new()
	json_btn.text = Loc.t("export_json_btn")
	json_btn.pressed.connect(_on_export_structured_pressed.bind(proj_id, "json"))
	exp_row.add_child(json_btn)

	var csv_btn: Button = Button.new()
	csv_btn.text = Loc.t("export_csv_btn")
	csv_btn.pressed.connect(_on_export_structured_pressed.bind(proj_id, "csv"))
	exp_row.add_child(csv_btn)

	return card


## Creates a new project from form inputs, activates it, and switches to Beat Studio.
func _on_create_open_pressed() -> void:
	var title: String = _title_edit.text.strip_edges()
	var first_ch: String = _first_ch_edit.text.strip_edges()
	if first_ch.is_empty():
		first_ch = "Chapter 1"
	var created: Dictionary = DataStore.create_project(
		title,
		int(_acts_spin.value),
		int(_cols_spin.value),
		int(_rows_spin.value),
		_premise_edit.text.strip_edges(),
		first_ch
	)
	if created.is_empty():
		return
	var proj_id: String = str(created.get("id", ""))
	_title_edit.text = ""
	_first_ch_edit.text = ""
	_premise_edit.text = ""
	DataStore.set_active_project(proj_id)
	Events.switch_main_tab.emit(1)


## Opens an existing project in Beat Studio.
func _on_open_project_pressed(proj_id: String) -> void:
	DataStore.set_active_project(proj_id)
	Events.switch_main_tab.emit(1)


## Duplicates an existing project and refreshes the list.
func _on_duplicate_project_pressed(proj_id: String) -> void:
	DataStore.duplicate_project(proj_id)
	_refresh_projects_list()


## Exports an existing project as a One-Page GDD Markdown file.
func _on_export_gdd_pressed(proj_id: String) -> void:
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	var md_text: String = DataStore.Tools.format_one_page_gdd_markdown(proj, DataStore.language)
	var stem: String = "%s_one_page_gdd" % str(proj.get("title", proj_id))
	var out_path: String = DataStore.export_markdown(stem, md_text)
	if not out_path.is_empty():
		var fmt: String = Loc.t("status_exported_md")
		_status_label.text = fmt % out_path if fmt.contains("%s") else "%s: %s" % [fmt, out_path]


## Exports an existing project and its Ref Board media as a `.kgb.zip` bundle.
func _on_export_bundle_pressed(proj_id: String) -> void:
	var res: Dictionary = DataStore.export_project_bundle(proj_id)
	if bool(res.get("ok", false)):
		_status_label.text = Loc.t("status_exported_bundle") % str(res.get("path", ""))
	else:
		_status_label.text = Loc.t("status_export_failed") % str(res.get("error", "bundle"))


## Exports an existing project's structured screenplay data as JSON or CSV.
func _on_export_structured_pressed(proj_id: String, fmt: String) -> void:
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


## Opens the native file picker for importing `.kgb.zip`, `.fountain`, or `.md` files.
func _on_import_project_pressed() -> void:
	_import_dialog.popup_centered()


## Inspects the chosen import file and shows detected chapters/beats before creating the project.
func _on_import_file_selected(file_path: String) -> void:
	var lower: String = file_path.strip_edges().to_lower()
	var preview: Dictionary = (
		ProjectBundleCls.inspect_bundle(file_path)
		if (lower.ends_with(".kgb.zip") or lower.ends_with(".zip"))
		else ScriptImporterCls.parse_file(file_path)
	)
	if not bool(preview.get("ok", false)):
		_status_label.text = Loc.t("status_import_failed") % str(preview.get("error", ""))
		return
	_pending_import_path = file_path
	var header: String = Loc.t("import_preview_summary_fmt") % [
		str(preview.get("title", "")),
		str(preview.get("format", "")),
		int(preview.get("chapters_count", 0)),
		int(preview.get("beats_count", 0)),
		int(preview.get("media_count", 0))
	]
	var lines: Array[String] = [header, ""]
	var summaries_var: Variant = preview.get("chapter_summaries")
	if summaries_var is Array:
		for ch_sum: Variant in (summaries_var as Array):
			lines.append("- %s" % str(ch_sum))
	_import_preview_text.text = "\n".join(lines)
	_import_preview_dialog.popup_centered()


## Executes confirmed import, activates the new project, and opens Beat Studio.
func _on_import_confirmed() -> void:
	var path: String = _pending_import_path
	_pending_import_path = ""
	if path.is_empty():
		return
	var res: Dictionary = DataStore.import_project_file(path)
	if not bool(res.get("ok", false)):
		_status_label.text = Loc.t("status_import_failed") % str(res.get("error", ""))
		return
	var new_id: String = str(res.get("project_id", ""))
	var proj_var: Variant = res.get("project")
	var proj_title: String = (
		str((proj_var as Dictionary).get("title", new_id)) if proj_var is Dictionary else new_id
	)
	_status_label.text = Loc.t("status_import_ok") % proj_title
	_refresh_projects_list()
	if not new_id.is_empty():
		DataStore.set_active_project(new_id)
		Events.switch_main_tab.emit(1)


## Prompts confirmation before deleting a project.
func _on_delete_project_pressed(proj_id: String, title: String) -> void:
	_pending_delete_id = proj_id
	var msg_fmt: String = Loc.t("confirm_delete_project")
	_delete_dialog.dialog_text = (
		msg_fmt % title if msg_fmt.contains("%s") else "%s (%s)" % [msg_fmt, title]
	)
	_delete_dialog.popup_centered()


## Executes confirmed project deletion.
func _on_delete_confirmed() -> void:
	if not _pending_delete_id.is_empty():
		DataStore.delete_project(_pending_delete_id)
		_pending_delete_id = ""
		_refresh_projects_list()


## Re-filters the project list when search text changes.
func _on_search_changed(_new_text: String) -> void:
	_refresh_projects_list()


## Refreshes project cards when project data changes globally.
func _on_projects_changed(_project_id: String) -> void:
	_refresh_projects_list()


## Refreshes localized labels and cards on EN/RU language toggle.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	_refresh_projects_list()
