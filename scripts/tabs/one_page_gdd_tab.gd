## One-Page GDD Builder tab: structured editor, live Wide/Tall preview, and exports.
class_name OnePageGddTab
extends MarginContainer

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const GddExporterCls = preload("res://scripts/data/gdd_exporter.gd")
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

const ONE_PAGE_GDD_DATA_PATH: String = "res://data/one_page_gdd.json"
const SAVE_DEBOUNCE_SEC: float = 0.35

const WIDE_PREVIEW_SIZE: Vector2 = Vector2(760.0, 588.0)
const TALL_PREVIEW_SIZE: Vector2 = Vector2(520.0, 672.0)

const EXPORT_PDF: int = 0
const EXPORT_MD: int = 1
const EXPORT_HTML: int = 2
const EXPORT_TXT: int = 3
const EXPORT_JSON: int = 4

const META_FIELDS: Array[Array] = [
	["game_name", "gdd.meta.game_name", "Game Name", "Название игры"],
	["release_date", "gdd.meta.release_date", "Release Date", "Дата релиза"],
	["genre", "gdd.meta.genre", "Genre", "Жанр"],
	["art_style", "gdd.meta.art_style", "Art Style", "Арт-стиль"],
	["platform", "gdd.meta.platform", "Platform", "Платформа"],
	["price_scope", "gdd.meta.price_scope", "Price / Scope", "Цена / Скоуп"],
	["tagline", "gdd.meta.tagline", "Tagline", "Слоган"]
]

const SECTION_FIELDS: Array[Array] = [
	["executive_pitch", "gdd.sec.executive_pitch", "Executive Pitch", "Питч / Концепт", 64],
	["usps", "gdd.sec.usps", "Unique Selling Points (USPs)",
		"Уникальные особенности (USPs)", 64],
	["core_loop", "gdd.sec.core_loop", "Core Gameplay Loop & 3-7s Verbs",
		"Базовый цикл и глаголы 3–7с", 64],
	["mechanics_tools", "gdd.sec.mechanics_tools", "Mechanics & Signature Tools",
		"Механики и инструменты", 64],
	["locations_flow", "gdd.sec.locations_flow", "Key Locations & 3-Zone Spatial Flow",
		"Локации и 3-зонный поток", 72],
	["encounters_boss", "gdd.sec.encounters_boss", "Enemies, Mixes & Climax",
		"Враги, миксы и кульминация", 64],
	["story_beats", "gdd.sec.story_beats", "Story & KGB Beat Skeleton",
		"Сюжет и биты КГБ", 72],
	["objectives_agency", "gdd.sec.objectives_agency", "Objectives & Player Agency",
		"Цели и свобода игрока", 60],
	["presentation_scope", "gdd.sec.presentation_scope", "Visual/Audio Readability & Scope",
		"Читаемость и границы скоупа", 60]
]

var _gdd: Dictionary = ProjectSchemaCls.make_default_one_page_gdd()
var _meta_edits: Dictionary = {}
var _meta_labels: Dictionary = {}
var _section_edits: Dictionary = {}
var _section_labels: Dictionary = {}
var _glance_header: Label = null
var _refs_header: Label = null
var _refs_list_box: VBoxContainer = null
var _pick_board_btn: Button = null
var _add_url_btn: Button = null
var _url_title_edit: LineEdit = null
var _url_value_edit: LineEdit = null
var _pick_item_list: ItemList = null
var _pick_candidates: Array[Dictionary] = []
var _pending_export_id: int = EXPORT_PDF
var _suppress_signals: bool = false
var _save_timer: Timer = null
var _dirty: bool = false
var _data_cache: Dictionary = {}

@onready var _wide_btn: Button = %WideBtn
@onready var _tall_btn: Button = %TallBtn
@onready var _sync_btn: Button = %SyncBtn
@onready var _load_example_btn: Button = %LoadExampleBtn
@onready var _reset_btn: Button = %ResetBtn
@onready var _export_menu_btn: MenuButton = %ExportMenuBtn
@onready var _status_label: Label = %StatusLabel
@onready var _editor_vbox: VBoxContainer = %EditorVBox
@onready var _paper_sheet: PanelContainer = %PaperSheet
@onready var _preview_badge: Label = %PreviewBadge
@onready var _preview_title: Label = %PreviewTitle
@onready var _preview_tagline: Label = %PreviewTagline
@onready var _preview_meta_grid: GridContainer = %PreviewMetaGrid
@onready var _preview_sections_grid: GridContainer = %PreviewSectionsGrid
@onready var _preview_refs_vbox: VBoxContainer = %PreviewRefsVBox
@onready var _export_dialog: FileDialog = %ExportDialog
@onready var _reset_confirm_dialog: ConfirmationDialog = %ResetConfirmDialog
@onready var _add_url_dialog: ConfirmationDialog = %AddUrlDialog
@onready var _pick_ref_dialog: ConfirmationDialog = %PickRefDialog


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_build_editor_fields()
	_build_dialogs()
	_setup_export_menu()
	_apply_paper_style()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DEBOUNCE_SEC
	_save_timer.timeout.connect(_flush_save)
	add_child(_save_timer)
	_connect_signals()
	apply_localization()
	_reload_from_active_project()


## Updates all UI labels and preview headings for the active EN/RU language.
func apply_localization() -> void:
	_wide_btn.text = _tr_local("gdd.orient.wide", "Wide (Landscape)", "Широкий (Альбом)")
	_tall_btn.text = _tr_local("gdd.orient.tall", "Tall (Portrait)", "Высокий (Портрет)")
	_sync_btn.text = _tr_local("gdd.btn.sync", "Sync from Project", "Синхр. из проекта")
	_load_example_btn.text = _tr_local(
		"gdd.btn.load_example", "Load 100% Example", "Загрузить пример"
	)
	_reset_btn.text = _tr_local("gdd.btn.reset", "Reset / Clear", "Очистить")
	_export_menu_btn.text = _tr_local("gdd.btn.export", "Export ▾", "Экспорт ▾")
	_preview_badge.text = _tr_local("gdd.preview.header", "ONE-PAGE GDD", "ОДНОСТРАНИЧНЫЙ GDD")
	if _glance_header != null:
		_glance_header.text = _tr_local("gdd.sec.glance", "At a Glance", "Краткая сводка")
	if _refs_header != null:
		_refs_header.text = _tr_local(
			"gdd.sec.reference_art", "Reference Art & Links", "Референсы и ссылки"
		)
	if _pick_board_btn != null:
		_pick_board_btn.text = _tr_local(
			"gdd.ref.pick_board", "+ Pick from Ref Board", "+ Из доски референсов"
		)
	if _add_url_btn != null:
		_add_url_btn.text = _tr_local("gdd.ref.add_url", "+ Add URL", "+ Добавить URL")
	for row: Array in META_FIELDS:
		var mk: String = str(row[0])
		if _meta_labels.has(mk):
			(_meta_labels[mk] as Label).text = _tr_local(
				str(row[1]), str(row[2]), str(row[3])
			)
	for row: Array in SECTION_FIELDS:
		var sk: String = str(row[0])
		if _section_labels.has(sk):
			(_section_labels[sk] as Label).text = _tr_local(
				str(row[1]), str(row[2]), str(row[3])
			)
	_reset_confirm_dialog.title = _tr_local(
		"gdd.confirm.reset_title", "Reset One-Page GDD", "Очистить One-Page GDD"
	)
	_reset_confirm_dialog.dialog_text = _tr_local(
		"gdd.confirm.reset_body",
		"Clear all One-Page GDD fields for the active project?",
		"Очистить все поля One-Page GDD активного проекта?"
	)
	_add_url_dialog.title = _tr_local(
		"gdd.dlg.add_url_title", "Add Reference URL", "Добавить ссылку-референс"
	)
	_pick_ref_dialog.title = _tr_local(
		"gdd.dlg.pick_title", "Pick from Ref Board", "Выбрать с доски референсов"
	)
	_rebuild_export_popup()
	_refresh_refs_editor()
	_refresh_preview()


## Handles main-window keyboard shortcuts routed to this tab.
func handle_shortcut_action(action_name: StringName) -> bool:
	if action_name == &"save" or action_name == &"save_project":
		_flush_save()
		return true
	if action_name == &"export" or action_name == &"export_primary":
		_on_export_menu_id(EXPORT_PDF)
		return true
	return false


## Non-destructively merges project title, premise, Beat Studio beats, and Ref Board links.
func sync_from_project(project_override: Dictionary = {}) -> int:
	var proj: Dictionary = (
		project_override if not project_override.is_empty() else _load_active_project()
	)
	if proj.is_empty():
		return 0
	var changes: int = 0
	var meta: Dictionary = _ensure_meta_dict()
	var p_title: String = str(proj.get("title", "")).strip_edges()
	if str(meta.get("game_name", "")).strip_edges().is_empty() and not p_title.is_empty():
		meta["game_name"] = p_title
		changes += 1
	var premise: String = str(proj.get("premise", "")).strip_edges()
	if (
		str(_gdd.get("executive_pitch", "")).strip_edges().is_empty()
		and not premise.is_empty()
	):
		_gdd["executive_pitch"] = premise
		changes += 1
	var beat_summary: String = _collect_project_beat_summary(proj)
	if (
		str(_gdd.get("story_beats", "")).strip_edges().is_empty()
		and not beat_summary.is_empty()
	):
		_gdd["story_beats"] = beat_summary
		changes += 1
	var added_refs: int = _merge_ref_board_items(proj)
	changes += added_refs
	_push_model_to_ui()
	_refresh_preview()
	if project_override.is_empty() and changes > 0:
		_persist_now("Sync One-Page GDD from Project")
	_set_status(_tr_local(
		"gdd.status.synced",
		"Synced project fields (kept filled text).",
		"Поля синхронизированы (текст сохранён)."
	))
	return changes


## Loads the 100% filled Signal Zero example into the active project with Undo snapshot.
func load_example() -> bool:
	var data: Dictionary = _load_gdd_data()
	var key: String = "builder_example_ru" if _is_ru() else "builder_example"
	var ex_var: Variant = data.get(key, data.get("builder_example"))
	if not (ex_var is Dictionary):
		return false
	var current_orient: String = str(_gdd.get("orientation", "wide"))
	_gdd = (ex_var as Dictionary).duplicate(true)
	_gdd["orientation"] = "tall" if current_orient == "tall" else "wide"
	_push_model_to_ui()
	_refresh_preview()
	_persist_now("Load One-Page GDD Example")
	_set_status(_tr_local(
		"gdd.status.loaded_example",
		"Loaded 100% example: Signal Zero.",
		"Загружен пример: Сигнал Ноль."
	))
	return true


## Clears all One-Page GDD fields with Undo snapshot.
func reset_gdd() -> void:
	var orient: String = str(_gdd.get("orientation", "wide"))
	_gdd = ProjectSchemaCls.make_default_one_page_gdd("")
	_gdd["orientation"] = "tall" if orient == "tall" else "wide"
	_push_model_to_ui()
	_refresh_preview()
	_persist_now("Reset One-Page GDD")
	_set_status(_tr_local("gdd.status.reset", "One-Page GDD cleared.", "Одностраничный GDD очищен."))


## Returns a deep copy of the current in-memory One-Page GDD dictionary.
func get_gdd_data() -> Dictionary:
	return _gdd.duplicate(true)


## Switches orientation between `"wide"` (Landscape) and `"tall"` (Portrait).
func set_orientation(orient: String) -> void:
	var clean: String = "tall" if orient.strip_edges().to_lower() == "tall" else "wide"
	_gdd["orientation"] = clean
	_suppress_signals = true
	_wide_btn.button_pressed = (clean == "wide")
	_tall_btn.button_pressed = (clean == "tall")
	_suppress_signals = false
	_refresh_preview()
	_schedule_save()


func _connect_signals() -> void:
	_wide_btn.pressed.connect(func() -> void:
		if not _suppress_signals:
			set_orientation("wide")
	)
	_tall_btn.pressed.connect(func() -> void:
		if not _suppress_signals:
			set_orientation("tall")
	)
	_sync_btn.pressed.connect(func() -> void: sync_from_project())
	_load_example_btn.pressed.connect(func() -> void: load_example())
	_reset_btn.pressed.connect(func() -> void: _reset_confirm_dialog.popup_centered())
	_reset_confirm_dialog.confirmed.connect(reset_gdd)
	_export_dialog.file_selected.connect(_on_export_file_selected)
	var ev: Node = get_node_or_null("/root/Events")
	if ev != null:
		if not ev.is_connected("project_opened", _on_events_project_opened):
			ev.connect("project_opened", _on_events_project_opened)
		if not ev.is_connected("language_changed", _on_events_language_changed):
			ev.connect("language_changed", _on_events_language_changed)
		if not ev.is_connected("flush_pending_edits_requested", _flush_save):
			ev.connect("flush_pending_edits_requested", _flush_save)


func _exit_tree() -> void:
	if _save_timer != null:
		_save_timer.stop()
	var ev: Node = get_node_or_null("/root/Events")
	if ev != null:
		if ev.is_connected("project_opened", _on_events_project_opened):
			ev.disconnect("project_opened", _on_events_project_opened)
		if ev.is_connected("language_changed", _on_events_language_changed):
			ev.disconnect("language_changed", _on_events_language_changed)
		if ev.is_connected("flush_pending_edits_requested", _flush_save):
			ev.disconnect("flush_pending_edits_requested", _flush_save)


func _on_events_project_opened(_pid: String) -> void:
	if not is_inside_tree():
		return
	_reload_from_active_project()


func _on_events_language_changed(_lang: String) -> void:
	if not is_inside_tree():
		return
	apply_localization()


func _build_editor_fields() -> void:
	_glance_header = Label.new()
	_glance_header.add_theme_font_size_override("font_size", 13)
	_editor_vbox.add_child(_glance_header)
	var meta_grid: GridContainer = GridContainer.new()
	meta_grid.columns = 2
	meta_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	meta_grid.add_theme_constant_override("h_separation", 8)
	meta_grid.add_theme_constant_override("v_separation", 4)
	_editor_vbox.add_child(meta_grid)
	for row: Array in META_FIELDS:
		var mk: String = str(row[0])
		var lbl: Label = Label.new()
		lbl.custom_minimum_size = Vector2(108, 0)
		meta_grid.add_child(lbl)
		var le: LineEdit = LineEdit.new()
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(_on_meta_changed.bind(mk))
		meta_grid.add_child(le)
		_meta_labels[mk] = lbl
		_meta_edits[mk] = le
	for row: Array in SECTION_FIELDS:
		var sk: String = str(row[0])
		var lbl: Label = Label.new()
		lbl.add_theme_font_size_override("font_size", 12)
		_editor_vbox.add_child(lbl)
		var te: TextEdit = TextEdit.new()
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.custom_minimum_size = Vector2(0, float(row[4]))
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		te.text_changed.connect(_on_section_changed.bind(sk))
		_editor_vbox.add_child(te)
		_section_labels[sk] = lbl
		_section_edits[sk] = te
	var refs_bar: HBoxContainer = HBoxContainer.new()
	refs_bar.add_theme_constant_override("separation", 6)
	_editor_vbox.add_child(refs_bar)
	_refs_header = Label.new()
	_refs_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_refs_header.add_theme_font_size_override("font_size", 13)
	refs_bar.add_child(_refs_header)
	_pick_board_btn = Button.new()
	_pick_board_btn.pressed.connect(_open_pick_ref_dialog)
	refs_bar.add_child(_pick_board_btn)
	_add_url_btn = Button.new()
	_add_url_btn.pressed.connect(_open_add_url_dialog)
	refs_bar.add_child(_add_url_btn)
	_refs_list_box = VBoxContainer.new()
	_refs_list_box.add_theme_constant_override("separation", 4)
	_editor_vbox.add_child(_refs_list_box)


func _build_dialogs() -> void:
	var url_vbox: VBoxContainer = VBoxContainer.new()
	url_vbox.add_theme_constant_override("separation", 6)
	_url_title_edit = LineEdit.new()
	_url_title_edit.placeholder_text = Loc.t("gdd_url_title_ph")
	url_vbox.add_child(_url_title_edit)
	_url_value_edit = LineEdit.new()
	_url_value_edit.placeholder_text = "https://..."
	url_vbox.add_child(_url_value_edit)
	_add_url_dialog.add_child(url_vbox)
	_add_url_dialog.confirmed.connect(_on_add_url_confirmed)
	_pick_item_list = ItemList.new()
	_pick_item_list.select_mode = ItemList.SELECT_MULTI
	_pick_item_list.custom_minimum_size = Vector2(420, 200)
	_pick_ref_dialog.add_child(_pick_item_list)
	_pick_ref_dialog.confirmed.connect(_on_pick_ref_confirmed)


func _setup_export_menu() -> void:
	var popup: PopupMenu = _export_menu_btn.get_popup()
	popup.id_pressed.connect(_on_export_menu_id)
	_rebuild_export_popup()


func _rebuild_export_popup() -> void:
	var popup: PopupMenu = _export_menu_btn.get_popup()
	popup.clear()
	popup.add_item(_tr_local("gdd.export.pdf", "PDF (.pdf)", "PDF (.pdf)"), EXPORT_PDF)
	popup.add_item(_tr_local("gdd.export.md", "Markdown (.md)", "Markdown (.md)"), EXPORT_MD)
	popup.add_item(_tr_local("gdd.export.html", "HTML (.html)", "HTML (.html)"), EXPORT_HTML)
	popup.add_item(_tr_local("gdd.export.txt", "Plain Text (.txt)", "Текст (.txt)"), EXPORT_TXT)
	popup.add_item(_tr_local("gdd.export.json", "JSON (.json)", "JSON (.json)"), EXPORT_JSON)


func _apply_paper_style() -> void:
	var sheet_style: StyleBoxFlat = StyleBoxFlat.new()
	sheet_style.bg_color = Color(0.99, 0.99, 0.97, 1.0)
	sheet_style.border_color = Color(0.75, 0.77, 0.80, 1.0)
	sheet_style.set_border_width_all(1)
	sheet_style.set_corner_radius_all(3)
	sheet_style.shadow_color = Color(0.0, 0.0, 0.0, 0.22)
	sheet_style.shadow_size = 8
	sheet_style.shadow_offset = Vector2(0, 3)
	_paper_sheet.add_theme_stylebox_override("panel", sheet_style)
	_preview_badge.add_theme_color_override("font_color", Color(0.06, 0.34, 0.78))
	_preview_title.add_theme_color_override("font_color", Color(0.08, 0.10, 0.14))
	_preview_tagline.add_theme_color_override("font_color", Color(0.32, 0.36, 0.42))


func _on_meta_changed(new_text: String, key: String) -> void:
	if _suppress_signals:
		return
	var meta: Dictionary = _ensure_meta_dict()
	meta[key] = new_text
	_refresh_preview()
	_schedule_save()


func _on_section_changed(key: String) -> void:
	if _suppress_signals:
		return
	var te: TextEdit = _section_edits.get(key)
	if te != null:
		_gdd[key] = te.text
	_refresh_preview()
	_schedule_save()


func _reload_from_active_project() -> void:
	var proj: Dictionary = _load_active_project()
	var title: String = str(proj.get("title", "")).strip_edges()
	var raw_gdd: Variant = proj.get("one_page_gdd")
	if raw_gdd is Dictionary:
		_gdd = (raw_gdd as Dictionary).duplicate(true)
	else:
		_gdd = ProjectSchemaCls.make_default_one_page_gdd(title)
	_dirty = false
	_push_model_to_ui()
	_refresh_preview()


func _push_model_to_ui() -> void:
	_suppress_signals = true
	var orient: String = str(_gdd.get("orientation", "wide")).to_lower()
	_wide_btn.button_pressed = (orient != "tall")
	_tall_btn.button_pressed = (orient == "tall")
	var meta: Dictionary = _ensure_meta_dict()
	for row: Array in META_FIELDS:
		var mk: String = str(row[0])
		if _meta_edits.has(mk):
			(_meta_edits[mk] as LineEdit).text = str(meta.get(mk, ""))
	for row: Array in SECTION_FIELDS:
		var sk: String = str(row[0])
		if _section_edits.has(sk):
			(_section_edits[sk] as TextEdit).text = str(_gdd.get(sk, ""))
	_suppress_signals = false
	_refresh_refs_editor()


func _refresh_refs_editor() -> void:
	if _refs_list_box == null:
		return
	for child: Node in _refs_list_box.get_children():
		child.queue_free()
	var refs: Array = _ensure_refs_array()
	if refs.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = _tr_local(
			"gdd.ref.empty", "No reference art or links yet.", "Референсов и ссылок пока нет."
		)
		_refs_list_box.add_child(empty_lbl)
		return
	for i: int in range(refs.size()):
		var item_var: Variant = refs[i]
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var r_title: String = str(item.get("title", "")).strip_edges()
		var r_url: String = str(item.get("path_or_url", "")).strip_edges()
		lbl.text = "%s — %s" % [r_title, r_url] if not r_title.is_empty() else r_url
		row.add_child(lbl)
		var del_btn: Button = Button.new()
		del_btn.text = _tr_local("gdd.ref.remove", "Remove", "Удалить")
		del_btn.pressed.connect(_remove_ref_at.bind(i))
		row.add_child(del_btn)
		_refs_list_box.add_child(row)


func _remove_ref_at(idx: int) -> void:
	var refs: Array = _ensure_refs_array()
	if idx >= 0 and idx < refs.size():
		refs.remove_at(idx)
		_refresh_refs_editor()
		_refresh_preview()
		_schedule_save()


func _refresh_preview() -> void:
	var is_tall: bool = (str(_gdd.get("orientation", "wide")).to_lower() == "tall")
	_paper_sheet.custom_minimum_size = TALL_PREVIEW_SIZE if is_tall else WIDE_PREVIEW_SIZE
	_preview_sections_grid.columns = 1 if is_tall else 2
	_preview_meta_grid.columns = 2 if is_tall else 3
	var meta: Dictionary = _ensure_meta_dict()
	var title: String = str(meta.get("game_name", "")).strip_edges()
	_preview_title.text = title if not title.is_empty() else (
		"Без названия" if _is_ru() else "Untitled Game"
	)
	var tagline: String = str(meta.get("tagline", "")).strip_edges()
	_preview_tagline.visible = not tagline.is_empty()
	_preview_tagline.text = tagline
	for child: Node in _preview_meta_grid.get_children():
		child.queue_free()
	var meta_labels: Dictionary = (
		GddExporterCls.META_LABELS_RU if _is_ru() else GddExporterCls.META_LABELS_EN
	)
	for mk: String in ["release_date", "genre", "art_style", "platform", "price_scope"]:
		var val: String = str(meta.get(mk, "")).strip_edges()
		var ml: Label = Label.new()
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.add_theme_font_size_override("font_size", 10)
		ml.add_theme_color_override("font_color", Color(0.20, 0.23, 0.28))
		ml.text = "%s: %s" % [str(meta_labels[mk]), val if not val.is_empty() else "—"]
		_preview_meta_grid.add_child(ml)
	for child: Node in _preview_sections_grid.get_children():
		child.queue_free()
	var sec_labels: Dictionary = (
		GddExporterCls.SECTION_LABELS_RU if _is_ru() else GddExporterCls.SECTION_LABELS_EN
	)
	for sk: String in GddExporterCls.SECTION_KEYS:
		_preview_sections_grid.add_child(
			_make_preview_card(str(sec_labels[sk]), str(_gdd.get(sk, "")))
		)
	for child: Node in _preview_refs_vbox.get_children():
		child.queue_free()
	var refs: Array = _ensure_refs_array()
	if not refs.is_empty():
		var rh: Label = Label.new()
		rh.text = _tr_local(
			"gdd.sec.reference_art", "Reference Art & Links", "Референсы и ссылки"
		).to_upper()
		rh.add_theme_font_size_override("font_size", 10)
		rh.add_theme_color_override("font_color", Color(0.06, 0.34, 0.78))
		_preview_refs_vbox.add_child(rh)
		for ref_var: Variant in refs:
			if not (ref_var is Dictionary):
				continue
			var rd: Dictionary = ref_var
			var rl: Label = Label.new()
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.add_theme_font_size_override("font_size", 9)
			rl.add_theme_color_override("font_color", Color(0.18, 0.22, 0.28))
			rl.text = "• %s (%s)" % [str(rd.get("title", "")), str(rd.get("path_or_url", ""))]
			_preview_refs_vbox.add_child(rl)


func _make_preview_card(heading: String, body: String) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st: StyleBoxFlat = StyleBoxFlat.new()
	st.bg_color = Color(0.96, 0.97, 0.98, 1.0)
	st.border_color = Color(0.84, 0.86, 0.90, 1.0)
	st.set_border_width_all(1)
	st.set_corner_radius_all(3)
	st.content_margin_left = 8.0
	st.content_margin_right = 8.0
	st.content_margin_top = 6.0
	st.content_margin_bottom = 6.0
	card.add_theme_stylebox_override("panel", st)
	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	card.add_child(vb)
	var hl: Label = Label.new()
	hl.text = heading.to_upper()
	hl.add_theme_font_size_override("font_size", 9)
	hl.add_theme_color_override("font_color", Color(0.06, 0.34, 0.78))
	vb.add_child(hl)
	var bl: Label = Label.new()
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var clean: String = body.strip_edges()
	bl.text = clean if not clean.is_empty() else "—"
	bl.add_theme_font_size_override("font_size", 10)
	bl.add_theme_color_override("font_color", Color(0.14, 0.16, 0.20))
	vb.add_child(bl)
	return card


func _open_add_url_dialog() -> void:
	_url_title_edit.text = ""
	_url_value_edit.text = ""
	_add_url_dialog.popup_centered()


func _on_add_url_confirmed() -> void:
	var r_title: String = _url_title_edit.text.strip_edges()
	var r_url: String = _url_value_edit.text.strip_edges()
	if r_url.is_empty() and r_title.is_empty():
		return
	if r_url.contains("://") and not SafeLauncherCls.is_valid_web_url(r_url):
		_set_status("Invalid URL scheme (use http/https).")
		return
	var refs: Array = _ensure_refs_array()
	refs.append({"title": r_title, "path_or_url": r_url})
	_refresh_refs_editor()
	_refresh_preview()
	_schedule_save()


func _open_pick_ref_dialog() -> void:
	_pick_candidates = _collect_ref_board_candidates(_load_active_project())
	_pick_item_list.clear()
	if _pick_candidates.is_empty():
		_set_status(_tr_local(
			"gdd.ref.none_on_board",
			"No images or media links found on active chapter's Ref Board.",
			"На доске референсов активной главы нет изображений или ссылок."
		))
		return
	for cand: Dictionary in _pick_candidates:
		_pick_item_list.add_item(
			"%s (%s)" % [str(cand.get("title", "")), str(cand.get("path_or_url", ""))]
		)
	_pick_ref_dialog.popup_centered()


func _on_pick_ref_confirmed() -> void:
	var refs: Array = _ensure_refs_array()
	var added: bool = false
	for idx: int in _pick_item_list.get_selected_items():
		if idx >= 0 and idx < _pick_candidates.size():
			refs.append(_pick_candidates[idx].duplicate(true))
			added = true
	if added:
		_refresh_refs_editor()
		_refresh_preview()
		_schedule_save()


func _on_export_menu_id(id: int) -> void:
	_pending_export_id = id
	var ext: String = "pdf"
	if id == EXPORT_MD:
		ext = "md"
	elif id == EXPORT_HTML:
		ext = "html"
	elif id == EXPORT_TXT:
		ext = "txt"
	elif id == EXPORT_JSON:
		ext = "json"
	var base: String = str(_ensure_meta_dict().get("game_name", "")).strip_edges()
	if base.is_empty():
		base = "one_page_gdd"
	var safe_name: String = base.to_lower().replace(" ", "_").replace(":", "")
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.clear_filters()
	_export_dialog.add_filter("*.%s" % ext, ext.to_upper())
	_export_dialog.current_file = "%s.%s" % [safe_name, ext]
	_export_dialog.popup_centered_ratio(0.65)


func _on_export_file_selected(path: String) -> void:
	var lang: String = "ru" if _is_ru() else "en"
	var ok: bool = false
	if _pending_export_id == EXPORT_PDF:
		var bytes: PackedByteArray = GddExporterCls.build_pdf(_gdd, lang)
		if not bytes.is_empty():
			var pf: FileAccess = FileAccess.open(path, FileAccess.WRITE)
			if pf != null:
				pf.store_buffer(bytes)
				pf.close()
				ok = true
	else:
		var content: String = ""
		if _pending_export_id == EXPORT_MD:
			content = GddExporterCls.build_markdown(_gdd, lang)
		elif _pending_export_id == EXPORT_HTML:
			content = GddExporterCls.build_html(_gdd, lang)
		elif _pending_export_id == EXPORT_TXT:
			content = GddExporterCls.build_plain_text(_gdd, lang)
		elif _pending_export_id == EXPORT_JSON:
			content = GddExporterCls.build_json(_gdd)
		var tf: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if tf != null:
			tf.store_string(content)
			tf.close()
			ok = true
	if ok:
		_set_status(_tr_local("gdd.status.exported", "Exported: ", "Экспортировано: ")
			+ path.get_file())
	else:
		_set_status(_tr_local("gdd.status.export_failed", "Export failed.", "Ошибка экспорта."))


func _schedule_save() -> void:
	_dirty = true
	if _save_timer != null and _save_timer.is_inside_tree():
		_save_timer.start()


func _flush_save() -> void:
	if not _dirty or not is_inside_tree():
		return
	_dirty = false
	_persist_now("")


func _persist_now(history_label: String) -> void:
	if not is_inside_tree():
		return
	var ds: Node = get_node_or_null("/root/DataStore")
	if ds == null:
		return
	var pid: String = str(ds.get("active_project_id")).strip_edges()
	if pid.is_empty():
		return
	var proj: Dictionary = ds.call("load_project", pid)
	if proj.is_empty():
		return
	proj["one_page_gdd"] = _gdd.duplicate(true)
	var saved_path: String = str(ds.call("save_project", pid, proj, history_label, "one_page_gdd"))
	if not saved_path.is_empty() and history_label.is_empty():
		_set_status(_tr_local("gdd.status.saved", "Saved", "Сохранено"))


func _load_active_project() -> Dictionary:
	if not is_inside_tree():
		return {}
	var ds: Node = get_node_or_null("/root/DataStore")
	if ds == null:
		return {}
	var pid: String = str(ds.get("active_project_id")).strip_edges()
	if pid.is_empty():
		return {}
	return ds.call("load_project", pid)


func _load_gdd_data() -> Dictionary:
	if not _data_cache.is_empty():
		return _data_cache
	var text: String = FileAccess.get_file_as_string(ONE_PAGE_GDD_DATA_PATH)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		_data_cache = parsed
	return _data_cache


func _collect_project_beat_summary(proj: Dictionary) -> String:
	var beats: Array[Dictionary] = ProjectSchemaCls.collect_all_beats_with_chapters(proj)
	if beats.is_empty():
		return ""
	var lines: Array[String] = []
	var cur_ch: String = ""
	for entry: Dictionary in beats:
		var ch_title: String = str(entry.get("chapter_title", "Chapter")).strip_edges()
		if ch_title != cur_ch:
			cur_ch = ch_title
			lines.append("• %s:" % ch_title)
		var lbl: String = str(entry.get("custom_title", "")).strip_edges()
		var ids: Array = []
		var raw_ids: Variant = entry.get("beat_ids", [])
		if raw_ids is Array:
			for id_v: Variant in (raw_ids as Array):
				ids.append("#%d" % int(id_v))
		var id_s: String = " + ".join(ids)
		if not lbl.is_empty() and not id_s.is_empty():
			lines.append("  - %s [%s]" % [lbl, id_s])
		elif not id_s.is_empty():
			lines.append("  - %s" % id_s)
		elif not lbl.is_empty():
			lines.append("  - %s" % lbl)
	return "\n".join(lines)


func _merge_ref_board_items(proj: Dictionary) -> int:
	var refs: Array = _ensure_refs_array()
	var seen: Dictionary = {}
	for existing_var: Variant in refs:
		if existing_var is Dictionary:
			seen[str((existing_var as Dictionary).get("path_or_url", "")).strip_edges()] = true
	var added: int = 0
	for cand: Dictionary in _collect_ref_board_candidates(proj):
		var key: String = str(cand.get("path_or_url", "")).strip_edges()
		if key.is_empty() or seen.has(key):
			continue
		refs.append(cand.duplicate(true))
		seen[key] = true
		added += 1
	return added


func _collect_ref_board_candidates(proj: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var rb_var: Variant = ch.get("ref_board")
	if not (rb_var is Dictionary):
		return out
	var rb: Dictionary = rb_var
	for key: String in ["images", "media_refs"]:
		var arr_var: Variant = rb.get(key)
		if not (arr_var is Array):
			continue
		for item_var: Variant in (arr_var as Array):
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var
			var path_or_url: String = str(
				item.get("url", item.get("path", item.get("source_path", "")))
			).strip_edges()
			if path_or_url.is_empty():
				continue
			var title: String = str(
				item.get("title", item.get("label", path_or_url.get_file()))
			).strip_edges()
			out.append({"title": title, "path_or_url": path_or_url})
	return out


func _ensure_meta_dict() -> Dictionary:
	var m_var: Variant = _gdd.get("meta")
	if not (m_var is Dictionary):
		_gdd["meta"] = {}
	return _gdd["meta"]


func _ensure_refs_array() -> Array:
	var r_var: Variant = _gdd.get("reference_art")
	if not (r_var is Array):
		_gdd["reference_art"] = []
	return _gdd["reference_art"]


func _is_ru() -> bool:
	if not is_inside_tree():
		return false
	var ds: Node = get_node_or_null("/root/DataStore")
	return ds != null and str(ds.get("language")) == "ru"


func _tr_local(_key: String, en: String, ru: String) -> String:
	return ru if _is_ru() else en


func _set_status(msg: String) -> void:
	if _status_label != null:
		_status_label.text = msg
