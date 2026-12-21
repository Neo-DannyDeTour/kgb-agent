## Projects tab for creating, searching, opening, duplicating, exporting, and deleting projects.
class_name ProjectsTab
extends MarginContainer

## Schema query helper preload for multi-chapter beat totals and active chapter metadata.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Project ID queued for deletion confirmation.
var _pending_delete_id: String = ""

## Pending export mode (`"json"` or `"gdd"`), project ID, and prepared text payload.
var _pending_export_mode: String = ""
var _pending_export_project_id: String = ""
var _pending_export_content: String = ""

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

## Right pane header and search input.
@onready var _recent_header: Label = (
	$MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/RecentHeader
)
@onready var _search_edit: LineEdit = (
	$MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/SearchEdit
)
@onready var _import_btn: Button = (
	$MainSplit/RecentProjectsPanel/RecentVBox/RecentHeaderRow/ImportProjectBtn
)

## Empty list guidance label and projects card container.
@onready var _empty_hint: Label = $MainSplit/RecentProjectsPanel/RecentVBox/EmptyHintLabel
@onready var _projects_list: VBoxContainer = (
	$MainSplit/RecentProjectsPanel/RecentVBox/ProjectsScroll/ProjectsList
)

## Confirmation dialog guarding project deletion.
@onready var _delete_dialog: ConfirmationDialog = $DeleteConfirmDialog

## OS-native file dialogs for importing project JSON and exporting JSON/Markdown files.
@onready var _import_dialog: FileDialog = $ImportProjectDialog
@onready var _export_dialog: FileDialog = $ExportFileDialog


## Connects UI and global Events signals, applies localization, and populates projects list.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_create_open_btn.pressed.connect(_on_create_open_pressed)
	_search_edit.text_changed.connect(_on_search_changed)
	_import_btn.pressed.connect(_on_import_project_pressed)
	_delete_dialog.confirmed.connect(_on_delete_confirmed)
	_import_dialog.filters = PackedStringArray(["*.json ; Project JSON"])
	_import_dialog.file_selected.connect(_on_import_file_selected)
	_export_dialog.file_selected.connect(_on_export_file_selected)
	_export_dialog.canceled.connect(_on_export_dialog_canceled)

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
	assert(_projects_list != null)
	assert(_delete_dialog != null)
	assert(_import_btn != null)
	assert(_import_dialog != null)
	assert(_export_dialog != null)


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
	_search_edit.placeholder_text = Loc.t("search_placeholder")
	_import_btn.text = Loc.t("import_project_btn")
	_empty_hint.text = Loc.t("no_projects_hint")
	_delete_dialog.title = Loc.t("delete_btn")
	_import_dialog.title = Loc.t("import_project_title")
	_export_dialog.title = Loc.t("export_project_json_title")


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

	var export_json_btn: Button = Button.new()
	export_json_btn.text = Loc.t("export_project_json_btn")
	export_json_btn.pressed.connect(_on_export_json_pressed.bind(proj_id))
	btn_row.add_child(export_json_btn)

	var export_btn: Button = Button.new()
	export_btn.text = Loc.t("export_gdd_btn")
	export_btn.pressed.connect(_on_export_gdd_pressed.bind(proj_id))
	btn_row.add_child(export_btn)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(spacer)

	var del_btn: Button = Button.new()
	del_btn.text = Loc.t("delete_btn")
	del_btn.pressed.connect(_on_delete_project_pressed.bind(proj_id, title))
	btn_row.add_child(del_btn)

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


## Opens the OS-native dialog to import a portable project `.json` file.
func _on_import_project_pressed() -> void:
	_prepare_dialog_dir(_import_dialog)
	_import_dialog.popup_centered()


## Imports the chosen project JSON file and updates status feedback.
func _on_import_file_selected(path: String) -> void:
	var imported: Dictionary = DataStore.import_project_json(path)
	if imported.is_empty():
		_status_label.text = Loc.t("status_import_project_err")
		return
	var title: String = str(imported.get("title", ""))
	_status_label.text = _format_status("status_imported_project", title)
	_refresh_projects_list()


## Prompts an OS-native save dialog to export a project as portable JSON.
func _on_export_json_pressed(proj_id: String) -> void:
	var proj: Dictionary = DataStore.load_project(proj_id)
	if proj.is_empty():
		return
	_pending_export_mode = "json"
	_pending_export_project_id = proj_id
	_pending_export_content = ""
	var stem: String = _sanitize_export_stem(str(proj.get("title", "")), proj_id)
	_export_dialog.title = Loc.t("export_project_json_title")
	_export_dialog.filters = PackedStringArray(["*.json ; Project JSON"])
	_prepare_dialog_dir(_export_dialog)
	_export_dialog.current_file = "%s.json" % stem
	_export_dialog.popup_centered()


## Prompts an OS-native save dialog to export a project as a One-Page GDD Markdown file.
func _on_export_gdd_pressed(proj_id: String) -> void:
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
	_export_dialog.popup_centered()


## Writes the queued JSON or Markdown export to the path selected in the native save dialog.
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
