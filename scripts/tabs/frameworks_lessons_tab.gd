## Frameworks & Craft tab: Story Frameworks, Craft Lessons, Formalism, Books, and One-Page GDD.
class_name FrameworksLessonsTab
extends MarginContainer

## Ordered story framework keys exposed in the Story Frameworks sub-view.
const FRAMEWORK_DEFS: Array[Dictionary] = [
	{"id": "campbell", "label": "Campbell's Hero's Journey (17)"},
	{"id": "harmon", "label": "Dan Harmon Story Circle (8)"},
	{"id": "borges", "label": "Jorge Luis Borges (4 Cycles)"},
	{"id": "booker", "label": "Christopher Booker (7 Plots)"},
	{"id": "vonnegut", "label": "Kurt Vonnegut (Shapes of Stories)"},
	{"id": "polti", "label": "Georges Polti (36 Situations)"},
	{"id": "aristotle", "label": "Aristotle Poetics (6 Elements)"},
	{"id": "save_the_cat", "label": "Save the Cat! (15 Beats & Rules)"},
	{"id": "act_structures", "label": "3, 4 & 5-Act Story Structures"}
]

## Book pagination limit, async cover upload budget, search debounce, and helper preloads.
const BOOKS_PER_PAGE: int = 36
const BOOK_CARD_MIN_WIDTH: float = 200.0
const BOOK_GRID_MIN_COLS: int = 1
const BOOK_GRID_MAX_COLS: int = 4
const MAX_COVER_UPLOADS_PER_FRAME: int = 3
const COVER_UPLOAD_BUDGET_USEC: int = 2500
const COVER_SLOT_MIN_SIZE: Vector2 = Vector2(0, 150)
const SEARCH_DEBOUNCE_SEC: float = 0.15
const ONE_PAGE_GDD_PATH: String = "res://data/one_page_gdd.json"
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Sub-view state, cached datasets, and Book Boulevard pagination state.
var _sub_buttons: Array[Button] = []
var _selected_framework_id: String = "campbell"
var _craft_topics: Array[Dictionary] = []
var _active_craft_url: String = ""
var _selected_craft_lens_id: String = ""
var _formalist_topics: Array[Dictionary] = []
var _selected_formalist_lens_id: String = ""

## Filtered Book Boulevard entry dictionaries, search cache, and async cover loader state.
var _filtered_books: Array[Dictionary] = []
var _book_search_index: Array[String] = []
var _book_page_idx: int = 0
var _cover_cache: Dictionary = {}
var _cover_mutex: Mutex = Mutex.new()
var _cover_generation: int = 0
var _cover_decoded_queue: Array[Dictionary] = []
var _cover_waiters: Dictionary = {}
var _cover_task_ids: Array[int] = []
var _one_page_gdd_cache: Dictionary = {}

## One-shot search debounce timers and lightweight rebuild/render telemetry counters.
var _book_search_debounce_timer: Timer = null
var _framework_search_debounce_timer: Timer = null
var _book_rebuild_count: int = 0
var _framework_render_count: int = 0
var _locale_dirty: bool = false
var _locale_refresh_count: int = 0

## Tracks which sub-views (`0..4`) have been populated on demand.
var _populated_sub_views: Array[bool] = [false, false, false, false, false]

## Sub-view navigation buttons and tab container.
@onready var _frameworks_sub_btn: Button = %FrameworksSubBtn
@onready var _craft_sub_btn: Button = %CraftSubBtn
@onready var _formalists_sub_btn: Button = %FormalistsSubBtn
@onready var _books_sub_btn: Button = %BooksSubBtn
@onready var _gdd_sub_btn: Button = %GddSubBtn
@onready var _sub_view_tabs: TabContainer = %SubViewTabs

## Story Frameworks sub-view controls.
@onready var _frameworks_list: ItemList = %FrameworksList
@onready var _framework_title_label: Label = %FrameworkTitleLabel
@onready var _framework_subtype_option: OptionButton = %FrameworkSubtypeOption
@onready var _use_in_studio_btn: Button = %UseInStudioBtn
@onready var _framework_search_edit: LineEdit = %FrameworkSearchEdit
@onready var _framework_detail_rich: RichTextLabel = %FrameworkDetailRich

## Craft Lessons sub-view controls.
@onready var _craft_topic_list: ItemList = %CraftTopicList
@onready var _craft_title_label: Label = %CraftTitleLabel
@onready var _craft_lesson_option: OptionButton = %CraftLessonOption
@onready var _craft_apply_lens_btn: Button = %CraftApplyLensBtn
@onready var _craft_open_url_btn: Button = %CraftOpenUrlBtn
@onready var _craft_detail_rich: RichTextLabel = %CraftDetailRich

## Russian Formalists sub-view controls.
@onready var _formalist_list: ItemList = %FormalistList
@onready var _formalist_title_label: Label = %FormalistTitleLabel
@onready var _formalist_rule_option: OptionButton = %FormalistRuleOption
@onready var _apply_lens_btn: Button = %ApplyLensBtn
@onready var _formalist_rich: RichTextLabel = %FormalistRich

## Book Boulevard sub-view controls.
@onready var _book_search_edit: LineEdit = %BookSearchEdit
@onready var _type_option: OptionButton = %TypeOption
@onready var _section_option: OptionButton = %SectionOption
@onready var _status_option: OptionButton = %StatusOption
@onready var _book_count_label: Label = %BookCountLabel
@onready var _prev_page_btn: Button = %PrevPageBtn
@onready var _page_label: Label = %PageLabel
@onready var _next_page_btn: Button = %NextPageBtn
@onready var _books_scroll: ScrollContainer = (
	$MainVBox/SubViewTabs/BookBoulevardView/BooksScroll
)
@onready var _books_grid: GridContainer = %BooksGrid

## One-Page GDD sub-view controls.
@onready var _gdd_title_label: Label = %GddTitleLabel
@onready var _open_gdd_builder_btn: Button = %OpenGddBuilderBtn
@onready var _copy_template_btn: Button = %CopyTemplateBtn
@onready var _export_example_btn: Button = %ExportExampleBtn
@onready var _gdd_status_label: Label = %GddStatusLabel
@onready var _gdd_template_rich: RichTextLabel = %GddTemplateRich
@onready var _gdd_sources_header: Label = %GddSourcesHeader
@onready var _gdd_sources_list: VBoxContainer = %GddSourcesList
@onready var _gdd_example_rich: RichTextLabel = %GddExampleRich

## Populates all 5 sub-views, connects UI handlers, and disables idle process loops.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_sub_buttons = [
		_frameworks_sub_btn, _craft_sub_btn, _formalists_sub_btn, _books_sub_btn, _gdd_sub_btn
	]
	for i: int in range(_sub_buttons.size()):
		_sub_buttons[i].pressed.connect(_switch_sub_view.bind(i))

	_book_search_debounce_timer = Timer.new()
	_book_search_debounce_timer.one_shot = true
	_book_search_debounce_timer.wait_time = SEARCH_DEBOUNCE_SEC
	_book_search_debounce_timer.timeout.connect(_on_book_search_debounce_timeout)
	add_child(_book_search_debounce_timer)

	_framework_search_debounce_timer = Timer.new()
	_framework_search_debounce_timer.one_shot = true
	_framework_search_debounce_timer.wait_time = SEARCH_DEBOUNCE_SEC
	_framework_search_debounce_timer.timeout.connect(_on_framework_search_debounce_timeout)
	add_child(_framework_search_debounce_timer)

	_frameworks_list.item_selected.connect(_display_framework)
	_framework_search_edit.text_changed.connect(_on_framework_search_changed)
	_framework_detail_rich.meta_clicked.connect(_on_framework_meta_clicked)
	_use_in_studio_btn.pressed.connect(_on_use_in_studio_pressed)
	_craft_topic_list.item_selected.connect(_display_craft_topic)
	_craft_apply_lens_btn.pressed.connect(_on_craft_apply_lens_pressed)
	_craft_open_url_btn.pressed.connect(_on_craft_open_url_pressed)
	_formalist_list.item_selected.connect(_display_formalist_topic)
	_apply_lens_btn.pressed.connect(_on_apply_lens_pressed)
	_book_search_edit.text_changed.connect(_on_book_search_changed)
	for opt: OptionButton in [_type_option, _section_option, _status_option]:
		opt.item_selected.connect(func(_i: int) -> void: _rebuild_filtered_books())
	for opt: OptionButton in [
		_framework_subtype_option,
		_craft_lesson_option,
		_formalist_rule_option,
		_type_option,
		_section_option,
		_status_option
	]:
		ThemeBuilder.bind_option_tooltip(opt)
	_prev_page_btn.pressed.connect(_on_page_step.bind(-1))
	_next_page_btn.pressed.connect(_on_page_step.bind(1))
	_open_gdd_builder_btn.pressed.connect(func() -> void: Events.switch_main_tab.emit(1))
	_books_scroll.resized.connect(_update_books_grid_columns)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_books_grid_columns):
		vp.size_changed.connect(_update_books_grid_columns)
	_copy_template_btn.pressed.connect(_on_gdd_action.bind(false))
	_export_example_btn.pressed.connect(_on_gdd_action.bind(true))

	_apply_localization()
	_switch_sub_view(0)
	visibility_changed.connect(_on_visibility_changed)
	Events.language_changed.connect(_on_language_changed)

## Drains bounded async cover texture uploads and reaps completed worker tasks.
func _process(_delta: float) -> void:
	_drain_cover_uploads()
	_reap_cover_tasks()
	if not _has_pending_cover_work():
		set_process(false)

## Stops debounce timers, cover worker tasks, and global [Events] signals on tree exit.
func _exit_tree() -> void:
	if _book_search_debounce_timer != null:
		_book_search_debounce_timer.stop()
	if _framework_search_debounce_timer != null:
		_framework_search_debounce_timer.stop()
	set_process(false)
	_shutdown_cover_workers()
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_update_books_grid_columns):
		vp.size_changed.disconnect(_update_books_grid_columns)

## Verifies required scene node references.
func _verify_invariants() -> void:
	for req: Node in [
		_sub_view_tabs, _frameworks_list, _framework_detail_rich, _craft_topic_list,
		_craft_apply_lens_btn, _craft_detail_rich, _formalist_list, _formalist_rich,
		_apply_lens_btn, _books_scroll, _books_grid, _gdd_sub_btn, _gdd_template_rich,
		_gdd_example_rich,
		_gdd_sources_list
	]:
		assert(req != null)

## Switches among Frameworks (0), Craft (1), Formalists (2), Books (3), and GDD (4).
func _switch_sub_view(index: int, move_focus: bool = true) -> void:
	var clamped: int = clampi(index, 0, _sub_buttons.size() - 1)
	_ensure_sub_view_populated(clamped)
	_sub_view_tabs.current_tab = clamped
	for i: int in range(_sub_buttons.size()):
		_sub_buttons[i].set_pressed_no_signal(i == clamped)
	if clamped == 3:
		_update_books_grid_columns()
	if move_focus and is_visible_in_tree():
		FocusLifecycleCls.focus_view(_sub_view_tabs.get_tab_control(clamped))

## Populates sub-view `index` once on first visit so hidden sub-views stay unloaded.
func _ensure_sub_view_populated(index: int) -> void:
	if index < 0 or index >= _populated_sub_views.size() or _populated_sub_views[index]:
		return
	_populated_sub_views[index] = true
	match index:
		0: _populate_frameworks_list()
		1: _populate_craft_topics()
		2: _populate_formalist_topics()
		3:
			_populate_book_filters()
			_rebuild_filtered_books()
		4: _render_gdd_view()

## Applies localized EN/RU labels across sub-tabs and action controls.
func _apply_localization() -> void:
	_frameworks_sub_btn.text = Loc.t("subtab_fw_list")
	_craft_sub_btn.text = Loc.t("subtab_craft")
	_formalists_sub_btn.text = Loc.t("subtab_formalism")
	_books_sub_btn.text = Loc.t("subtab_books")
	_gdd_sub_btn.text = Loc.t("subtab_gdd")
	_use_in_studio_btn.text = Loc.t("use_in_studio_btn")
	_apply_lens_btn.text = Loc.t("apply_lens_to_studio_btn")
	if _formalist_rule_option.item_count > 0:
		_formalist_rule_option.set_item_text(0, Loc.t("shklovsky_all_rules"))
		ThemeBuilder.sync_option_tooltip(_formalist_rule_option)
	_craft_apply_lens_btn.text = Loc.t("apply_lens_to_studio_btn")
	if _craft_lesson_option.item_count > 0:
		_craft_lesson_option.set_item_text(0, Loc.t("stranger_things_all_lessons"))
		ThemeBuilder.sync_option_tooltip(_craft_lesson_option)
	_craft_open_url_btn.text = Loc.t("open_source_btn")
	_framework_search_edit.placeholder_text = Loc.t("framework_search_ph")
	_book_search_edit.placeholder_text = Loc.t("book_search_ph")
	_prev_page_btn.text = Loc.t("prev_btn")
	_next_page_btn.text = Loc.t("next_btn")
	_open_gdd_builder_btn.text = _loc_pending(
		"fw_gdd_open_builder_btn",
		"Open in One-Page GDD Builder",
		"Открыть в конструкторе One-Page GDD"
	)
	_copy_template_btn.text = Loc.t("copy_template_btn")
	_export_example_btn.text = Loc.t("export_example_gdd_btn")
	var filter_opts: Array[Array] = [
		[_type_option, "all_types"], [_section_option, "all_sections"], [_status_option, "all_statuses"]
	]
	for pair: Array in filter_opts:
		var opt: OptionButton = pair[0]
		if opt.item_count > 0:
			opt.set_item_text(0, Loc.t(str(pair[1])))
			ThemeBuilder.sync_option_tooltip(opt)
	_gdd_sources_header.text = (
		"Источники и ссылки (кликните для открытия)" if DataStore.language == "ru"
		else "Sources & References (click to open)"
	)

## Populates the left-hand list of 10 story frameworks with localized names.
func _populate_frameworks_list() -> void:
	var prev_idx: int = 0
	var selected_arr: PackedInt32Array = _frameworks_list.get_selected_items()
	if not selected_arr.is_empty():
		prev_idx = selected_arr[0]
	_frameworks_list.clear()
	for fw_def: Dictionary in FRAMEWORK_DEFS:
		var fw_id: String = str(fw_def.get("id", ""))
		var fallback_lbl: String = str(fw_def.get("label", ""))
		var fw_var: Variant = DataStore.frameworks_data.get(fw_id)
		var display_name: String = fallback_lbl
		if fw_var is Dictionary:
			var fw_dict: Dictionary = fw_var
			display_name = _loc_field(fw_dict, "name", fallback_lbl)
		_frameworks_list.add_item(display_name)
	if _frameworks_list.item_count > 0:
		var target_idx: int = clampi(prev_idx, 0, _frameworks_list.item_count - 1)
		_frameworks_list.select(target_idx)
		_display_framework(target_idx)

## Displays details, stages/items, and subtype picker for framework index `idx`.
func _display_framework(idx: int) -> void:
	if idx < 0 or idx >= FRAMEWORK_DEFS.size():
		return
	if _framework_search_debounce_timer != null:
		_framework_search_debounce_timer.stop()
	_selected_framework_id = str(FRAMEWORK_DEFS[idx].get("id", "campbell"))
	var fw_var: Variant = DataStore.frameworks_data.get(_selected_framework_id)
	var fw: Dictionary = fw_var if fw_var is Dictionary else {}
	var fallback_lbl: String = str(FRAMEWORK_DEFS[idx].get("label", ""))
	var fw_name: String = _loc_field(fw, "name", fallback_lbl)
	_framework_title_label.text = "%s — %s" % [fw_name, str(fw.get("source", ""))]
	_use_in_studio_btn.disabled = false
	_rebuild_framework_subtypes(fw)
	_render_framework_body(fw)

## Populates the subtype dropdown for the active framework in the active language.
func _rebuild_framework_subtypes(_fw: Dictionary) -> void:
	_framework_subtype_option.clear()
	_framework_subtype_option.add_item(Loc.t("all_general"), 0)
	_framework_subtype_option.set_item_metadata(0, "")
	var items: Array[Dictionary] = DataStore.get_framework_subtypes(_selected_framework_id)
	for i: int in range(items.size()):
		var sub_id: String = str(items[i].get("id", ""))
		var label_str: String = str(items[i].get("label", sub_id))
		_framework_subtype_option.add_item(label_str, i + 1)
		_framework_subtype_option.set_item_metadata(i + 1, sub_id)
	ThemeBuilder.sync_option_tooltip(_framework_subtype_option)

## Returns the array key used inside `frameworks.json` for `fw_id`.
func _get_framework_list_key(fw_id: String) -> String:
	var key_map: Dictionary = {
		"campbell": "stages", "harmon": "steps", "propp": "key_concepts", "borges": "cycles",
		"booker": "plots", "vonnegut": "shapes", "polti": "situations", "aristotle": "elements",
		"save_the_cat": "beats", "act_structures": "structures"
	}
	return str(key_map.get(fw_id, ""))

## Returns the primary items array for `fw_id`, preferring `key_concepts_ru` in RU mode.
func _get_framework_items_variant(fw: Dictionary, fw_id: String) -> Variant:
	if fw_id == "propp" and DataStore.language == "ru":
		var ru_var: Variant = fw.get("key_concepts_ru")
		if ru_var is Array:
			var ru_arr: Array = ru_var
			if not ru_arr.is_empty():
				return ru_arr
	return fw.get(_get_framework_list_key(fw_id))

## Renders filtered entries for the active framework into `_framework_detail_rich`.
func _render_framework_body(fw: Dictionary) -> void:
	_framework_render_count += 1
	var query: String = _framework_search_edit.text.strip_edges().to_lower()
	var lines: Array[String] = []
	var is_ru: bool = (DataStore.language == "ru")
	var summary_str: String = _loc_field(fw, "summary")
	if not summary_str.is_empty():
		lines.append("[b]%s[/b] %s\n" % ["Обзор:" if is_ru else "Overview:", summary_str])
	var arr_var: Variant = _get_framework_items_variant(fw, _selected_framework_id)
	if arr_var is Array:
		var arr: Array = arr_var
		for item_var: Variant in arr:
			if item_var is String:
				var s: String = str(item_var)
				if query.is_empty() or s.to_lower().contains(query):
					lines.append("• %s" % s)
			elif item_var is Dictionary:
				var d: Dictionary = item_var
				var block: String = _format_framework_entry_bbcode(d)
				if query.is_empty() or block.to_lower().contains(query):
					lines.append("%s\n" % block)
	if _selected_framework_id == "save_the_cat":
		_append_snyder_rules_bbcode(fw, query, is_ru, lines)
	_append_quotes_bbcode(fw, query, is_ru, lines)
	_append_case_studies_bbcode(fw, query, is_ru, lines)
	_append_articles_bbcode(fw, query, is_ru, lines)
	_append_videos_bbcode(fw, query, is_ru, lines)
	_framework_detail_rich.text = "\n".join(lines)

## Returns `Loc.t(key)` when registered, else EN/RU fallback text.
func _loc_pending(key: String, fallback_en: String, fallback_ru: String) -> String:
	var val: String = Loc.t(key)
	if val != key:
		return val
	return fallback_ru if DataStore.language == "ru" else fallback_en

## Opens clicked BBCode `[url=...]` links in `_framework_detail_rich` via [SafeLauncher].
func _on_framework_meta_clicked(meta: Variant) -> void:
	var url: String = str(meta).strip_edges()
	if not url.is_empty():
		SafeLauncherCls.open_web_url(url)

## Appends localized quotes section to `lines` when present in `fw`.
func _append_quotes_bbcode(
	fw: Dictionary, query: String, _is_ru: bool, lines: Array[String]
) -> void:
	var quotes_var: Variant = fw.get("quotes")
	if not (quotes_var is Array):
		return
	var blocks: Array[String] = []
	var quotes_arr: Array = quotes_var
	var src_lbl: String = _loc_pending("fw_source_lbl", "Source:", "Источник:")
	for q_var: Variant in quotes_arr:
		if not (q_var is Dictionary):
			continue
		var q: Dictionary = q_var
		var q_text: String = _loc_field(q, "text")
		var q_author: String = str(q.get("author", "")).strip_edges()
		var q_source: String = str(q.get("source", "")).strip_edges()
		var block: String = "[i]\"%s\"[/i]\n[color=#9BA3B0]— %s (%s %s)[/color]" % [
			q_text, q_author, src_lbl, q_source
		]
		if query.is_empty() or block.to_lower().contains(query):
			blocks.append("%s\n" % block)
	if blocks.is_empty():
		return
	var hdr: String = _loc_pending("fw_hdr_quotes", "Quotes", "Цитаты")
	lines.append("[b][color=#E5B567]=== %s ===[/color][/b]\n" % hdr)
	lines.append_array(blocks)

## Appends fair-use script case studies with short analytical excerpts and beat breakdowns.
func _append_case_studies_bbcode(
	fw: Dictionary, query: String, is_ru: bool, lines: Array[String]
) -> void:
	var cs_var: Variant = fw.get("script_case_studies")
	if not (cs_var is Array):
		return
	var blocks: Array[String] = []
	var cs_arr: Array = cs_var
	var link_lbl: String = _loc_pending(
		"fw_open_script_link", "Open Transcript / Script", "Открыть транскрипт / сценарий"
	)
	var exc_lbl: String = _loc_pending("fw_script_excerpt_lbl", "Excerpt:", "Фрагмент:")
	var sp_lbl: String = "Шаг" if is_ru else "Step"
	for item_var: Variant in cs_arr:
		if not (item_var is Dictionary):
			continue
		var cs: Dictionary = item_var
		var parts: Array[String] = []
		var head: String = "%s %s — %s" % [
			str(cs.get("show", "")), str(cs.get("episode", "")), _loc_field(cs, "title")
		]
		parts.append("[b][color=#4D8BFF]%s[/color][/b]" % head)
		var excerpt: String = _loc_field(cs, "excerpt")
		if not excerpt.is_empty():
			parts.append("[i]%s %s[/i]" % [exc_lbl, excerpt])
		var beats_var: Variant = cs.get("beats")
		if beats_var is Array:
			var beats_arr: Array = beats_var
			for b_var: Variant in beats_arr:
				if b_var is Dictionary:
					var b: Dictionary = b_var
					parts.append("  • [b]%s %s:[/b] %s" % [
						sp_lbl, str(b.get("step", "")), _loc_field(b, "summary")
					])
		var script_url: String = str(cs.get("script_url", "")).strip_edges()
		if SafeLauncherCls.is_valid_web_url(script_url):
			parts.append("[url=%s]%s[/url]" % [script_url, link_lbl])
		var block: String = "\n".join(parts)
		if query.is_empty() or block.to_lower().contains(query):
			blocks.append("%s\n" % block)
	if blocks.is_empty():
		return
	var hdr: String = _loc_pending(
		"fw_hdr_case_studies",
		"Case Studies & Script Excerpts (Fair Use)",
		"Разборы и фрагменты сценариев (добросовестное использование)"
	)
	lines.append("[b][color=#E5B567]=== %s ===[/color][/b]\n" % hdr)
	lines.append_array(blocks)

## Appends curated articles and guides with clickable `[url=...]` links.
func _append_articles_bbcode(
	fw: Dictionary, query: String, _is_ru: bool, lines: Array[String]
) -> void:
	var arts_var: Variant = fw.get("articles")
	if not (arts_var is Array):
		return
	var blocks: Array[String] = []
	var arts_arr: Array = arts_var
	for a_var: Variant in arts_arr:
		if not (a_var is Dictionary):
			continue
		var a: Dictionary = a_var
		var title: String = _loc_field(a, "title")
		var note: String = _loc_field(a, "note")
		var url: String = str(a.get("url", "")).strip_edges()
		var head: String = (
			"[url=%s]%s[/url]" % [url, title]
			if SafeLauncherCls.is_valid_web_url(url) else title
		)
		var block: String = "• %s\n  [color=#9BA3B0]%s[/color]" % [head, note]
		if query.is_empty() or block.to_lower().contains(query):
			blocks.append(block)
	if blocks.is_empty():
		return
	var hdr: String = _loc_pending("fw_hdr_articles", "Articles & Guides", "Статьи и руководства")
	lines.append("[b][color=#E5B567]=== %s ===[/color][/b]\n" % hdr)
	lines.append_array(blocks)
	lines.append("")

## Appends curated YouTube video essays with clickable `[url=...]` links.
func _append_videos_bbcode(
	fw: Dictionary, query: String, _is_ru: bool, lines: Array[String]
) -> void:
	var vids_var: Variant = fw.get("videos")
	if not (vids_var is Array):
		return
	var blocks: Array[String] = []
	var vids_arr: Array = vids_var
	for v_var: Variant in vids_arr:
		if not (v_var is Dictionary):
			continue
		var v: Dictionary = v_var
		var title: String = _loc_field(v, "title")
		var channel: String = str(v.get("channel", "")).strip_edges()
		var note: String = _loc_field(v, "note")
		var url: String = str(v.get("url", "")).strip_edges()
		var head: String = (
			"[url=%s]%s[/url]" % [url, title]
			if SafeLauncherCls.is_valid_web_url(url) else title
		)
		var ch_txt: String = "" if channel.is_empty() else " — [color=#7CD494]%s[/color]" % channel
		var block: String = "• %s%s\n  [color=#9BA3B0]%s[/color]" % [head, ch_txt, note]
		if query.is_empty() or block.to_lower().contains(query):
			blocks.append(block)
	if blocks.is_empty():
		return
	var hdr: String = _loc_pending(
		"fw_hdr_videos", "YouTube Video Essays", "Видеоэссе на YouTube"
	)
	lines.append("[b][color=#E5B567]=== %s ===[/color][/b]\n" % hdr)
	lines.append_array(blocks)
	lines.append("")

## Appends Blake Snyder & Story Sambo rules to `lines` when rendering `save_the_cat`.
func _append_snyder_rules_bbcode(
	fw: Dictionary, query: String, is_ru: bool, lines: Array[String]
) -> void:
	var rules_var: Variant = fw.get("rules")
	if not (rules_var is Array):
		return
	var blocks: Array[String] = []
	var rules_arr: Array = rules_var
	for rule_var: Variant in rules_arr:
		if rule_var is Dictionary:
			var r_dict: Dictionary = rule_var
			var block: String = _format_framework_entry_bbcode(r_dict)
			if query.is_empty() or block.to_lower().contains(query):
				blocks.append("%s\n" % block)
	if blocks.is_empty():
		return
	var hdr: String = (
		"Правила Блейка Снайдера и Story Sambo" if is_ru else "Blake Snyder & Story Sambo Rules"
	)
	lines.append("[b][color=#E5B567]=== %s ===[/color][/b]\n" % hdr)
	lines.append_array(blocks)

## Formats one framework entry dictionary (including Save the Cat & Act Structures).
func _format_framework_entry_bbcode(d: Dictionary) -> String:
	var lines: Array[String] = []
	var is_ru: bool = (DataStore.language == "ru")
	var heading: String = _loc_field(d, "title")
	var st_lbl: String = "Стадия" if is_ru else "Stage"
	var sp_lbl: String = "Шаг" if is_ru else "Step"
	if d.has("stage"):
		var ph: String = _loc_field(d, "phase")
		heading = "%s %d (%s): %s" % [st_lbl, int(d.get("stage", 0)), ph, heading]
	elif d.has("step"):
		var pct: String = str(d.get("pct", "")).strip_edges()
		var p_txt: String = "" if pct.is_empty() else " [%s]" % pct
		heading = "%s %d%s: %s" % [sp_lbl, int(d.get("step", 0)), p_txt, heading]
	elif d.has("num") or d.has("rank"):
		var n_val: int = int(d.get("num", d.get("rank", 0)))
		heading = "#%d %s" % [n_val, heading]
	lines.append("[b][color=#4D8BFF]%s[/color][/b]" % heading)

	for field: String in ["summary", "arc", "dynamic"]:
		var val: String = _loc_field(d, field)
		if not val.is_empty():
			lines.append(val)
	var acts_var: Variant = d.get("acts_ru") if (is_ru and d.has("acts_ru")) else d.get("acts")
	if acts_var is Array:
		lines.append("[color=#E5B567]%s[/color]" % ("Акты:" if is_ru else "Acts Breakdown:"))
		for act_line: String in _to_str_array(acts_var):
			lines.append("  • %s" % act_line)
	var meta_fields: Array[Array] = [
		["when_to_use", "Когда применять:", "When to Use:", "#9BA3B0"],
		["game_application", "В играх:", "Game Application:", "#7CD494"],
		["kgb_beat_mapping", "Биты КГБ:", "KGB Beat Mapping:", "#7CD494"],
		["game_example", "Пример в игре:", "Game Example:", "#7CD494"]
	]
	for spec: Array in meta_fields:
		var val: String = _loc_field(d, str(spec[0]))
		if not val.is_empty():
			var lbl: String = str(spec[1]) if is_ru else str(spec[2])
			lines.append("[color=%s]%s %s[/color]" % [str(spec[3]), lbl, val])
	var roles_arr: Array[String] = _loc_str_array(d, "roles")
	if not roles_arr.is_empty():
		lines.append("[color=#9BA3B0]%s %s[/color]" % [
			"Роли:" if is_ru else "Roles:", ", ".join(roles_arr)
		])
	var examples_arr: Array[String] = _loc_str_array(d, "examples")
	if not examples_arr.is_empty():
		lines.append("[color=#9BA3B0]%s %s[/color]" % [
			"Примеры:" if is_ru else "Examples:", ", ".join(examples_arr)
		])
	if d.get("curve") is Array:
		lines.append("[color=#7CD494]%s %s[/color]" % [
			"Эмоциональная дуга:" if is_ru else "Emotional Curve:",
			_render_ascii_curve(d.get("curve"))
		])
	return "\n".join(lines)

## Renders a compact sparkline string for Vonnegut story shape curve arrays.
func _render_ascii_curve(curve_var: Variant) -> String:
	if not (curve_var is Array):
		return ""
	var bars: Array[String] = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]
	var out: Array[String] = []
	var arr: Array = curve_var
	for v_var: Variant in arr:
		var val: float = clampf(float(v_var), -1.0, 1.0)
		var norm: float = (val + 1.0) * 0.5
		var idx: int = clampi(int(round(norm * float(bars.size() - 1))), 0, bars.size() - 1)
		out.append("%s (%.1f)" % [bars[idx], val])
	return " ".join(out)

## Populates the Stranger Things & Literature Craft topic list from `craft_lessons.json`.
func _populate_craft_topics(keep_idx: int = 0) -> void:
	_craft_topic_list.clear()
	_craft_topics.clear()
	for pair: Array in [
		["stranger_things", "stranger_things", Loc.t("craft_topic_stranger_things")],
		["thesis_on_story_notes", "thesis", Loc.t("craft_topic_thesis")]
	]:
		var v: Variant = DataStore.craft_lessons.get(str(pair[0]))
		if v is Dictionary:
			_craft_topics.append({
				"kind": str(pair[1]),
				"lens_id": str(pair[0]),
				"data": v
			})
			_craft_topic_list.add_item(str(pair[2]))
	var sites_var: Variant = DataStore.craft_lessons.get("literature_sites")
	if sites_var is Array:
		var sites_arr: Array = sites_var
		for item_var: Variant in sites_arr:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				_craft_topics.append({
					"kind": "site",
					"lens_id": str(d.get("id", "")).strip_edges(),
					"data": d
				})
				_craft_topic_list.add_item(
					"[%s] %s" % [str(d.get("site", "Craft")), _loc_field(d, "title")]
				)
	if _craft_topic_list.item_count > 0:
		var sel: int = clampi(keep_idx, 0, _craft_topic_list.item_count - 1)
		_craft_topic_list.select(sel)
		_display_craft_topic(sel)

## Renders the selected craft lesson topic into `_craft_detail_rich`.
func _display_craft_topic(idx: int) -> void:
	if idx < 0 or idx >= _craft_topics.size():
		return
	var topic: Dictionary = _craft_topics[idx]
	var kind: String = str(topic.get("kind", ""))
	var d_var: Variant = topic.get("data")
	var d: Dictionary = d_var if d_var is Dictionary else {}
	var lines: Array[String] = []
	_selected_craft_lens_id = str(topic.get("lens_id", "")).strip_edges()
	_craft_apply_lens_btn.disabled = _selected_craft_lens_id.is_empty()
	_craft_lesson_option.clear()
	_craft_lesson_option.visible = (kind == "stranger_things")
	_active_craft_url = str(d.get("url", ""))
	_craft_open_url_btn.disabled = not SafeLauncherCls.is_valid_web_url(_active_craft_url)
	_craft_open_url_btn.tooltip_text = _active_craft_url

	if kind == "stranger_things":
		_craft_lesson_option.add_item(Loc.t("stranger_things_all_lessons"), 0)
		_craft_lesson_option.set_item_metadata(0, "stranger_things")
		_craft_title_label.text = "%s (%s)" % [
			_loc_field(d, "title", "Stranger Things"), str(d.get("author", ""))
		]
		lines.append("[b]%s[/b] %s\n" % [
			Loc.t("craft_hdr_core_premise"), _loc_field(d, "core_premise")
		])
		var lessons_var: Variant = d.get("lessons")
		if lessons_var is Array:
			var lessons_arr: Array = lessons_var
			for l_var: Variant in lessons_arr:
				if l_var is Dictionary:
					var l: Dictionary = l_var
					var l_num: int = int(l.get("number", 0))
					var l_title: String = _loc_field(l, "title")
					if l_num > 0:
						var item_idx: int = _craft_lesson_option.item_count
						_craft_lesson_option.add_item("%d. %s" % [l_num, l_title], item_idx)
						_craft_lesson_option.set_item_metadata(
							item_idx, "stranger_things:%d" % l_num
						)
					lines.append("[b][color=#4D8BFF]%d. %s[/color][/b]" % [l_num, l_title])
					lines.append(_loc_field(l, "summary"))
					for g: String in _loc_str_array(l, "editing_goals"):
						lines.append("[color=#9BA3B0]  • %s[/color]" % (
							Loc.t("craft_hdr_goal_fmt") % g
						))
					var gdt: String = _loc_field(l, "game_design_takeaway")
					if not gdt.is_empty():
						lines.append("[color=#7CD494]  %s[/color]" % (
							Loc.t("craft_hdr_game_takeaway_fmt") % gdt
						))
					lines.append("")
		_craft_lesson_option.select(0)
		ThemeBuilder.sync_option_tooltip(_craft_lesson_option)
		var lithub_var: Variant = d.get("lithub_complement")
		if lithub_var is Dictionary:
			var lithub_dict: Dictionary = lithub_var
			lines.append("[b]%s[/b] %s" % [
				Loc.t("craft_hdr_lithub_note"), _loc_field(lithub_dict, "note")
			])
	elif kind == "thesis":
		_craft_title_label.text = _loc_field(d, "source_post", Loc.t("craft_topic_thesis"))
		lines.append("[b]%s[/b] %s\n" % [
			Loc.t("craft_hdr_core_workflow"), _loc_field(d, "core_workflow")
		])
		lines.append("[b]%s[/b] %s\n" % [
			Loc.t("craft_hdr_writing_routine"), _loc_field(d, "writing_routine")
		])
		_append_formalism_section(
			lines, Loc.t("craft_hdr_frameworks_creators"),
			_loc_str_array(d, "referenced_frameworks_and_creators")
		)
		_append_formalism_section(
			lines, Loc.t("craft_hdr_notes_quotes"), _loc_str_array(d, "lynch_quotes")
		)
	else:
		_craft_title_label.text = "%s — %s" % [_loc_field(d, "title"), str(d.get("author", ""))]
		lines.append("[b]%s[/b] %s (%s)" % [
			Loc.t("craft_hdr_source"), str(d.get("site", "")), str(d.get("xml_reference", ""))
		])
		lines.append("[b]%s[/b] %s\n" % [Loc.t("craft_hdr_core_idea"), _loc_field(d, "core_idea")])
		var key_var: Variant = (
			d.get("key_lessons_ru") if (DataStore.language == "ru" and d.has("key_lessons_ru"))
			else d.get("key_lessons")
		)
		if key_var is Array:
			var key_arr: Array = key_var
			for item_var: Variant in key_arr:
				if item_var is Dictionary:
					var kl: Dictionary = item_var
					lines.append("[b][color=#4D8BFF]%s[/color][/b]\n%s\n" % [
						_loc_field(kl, "name"), _loc_field(kl, "detail")
					])
				elif item_var is String:
					lines.append("• %s" % str(item_var))
	_craft_detail_rich.text = "\n".join(lines)

## Populates Russian Formalists & Classics list from `formalism_extract.json` and Shklovsky.
func _populate_formalist_topics(keep_idx: int = 0) -> void:
	_formalist_list.clear()
	_formalist_topics.clear()
	var sources: Array[Array] = [
		[DataStore.formalism_extract, "gogol_overcoat", "formalism",
			Loc.t("formalist_topic_gogol")],
		[DataStore.formalism_extract, "formal_method", "formalism",
			Loc.t("formalist_topic_method")],
		[DataStore.craft_lessons, "shklovsky_screenwriting", "shklovsky",
			Loc.t("formalist_topic_shklovsky")]
	]
	for spec: Array in sources:
		var store: Dictionary = spec[0]
		var val: Variant = store.get(str(spec[1]))
		if val is Dictionary:
			_formalist_topics.append({"kind": str(spec[2]), "lens_id": str(spec[1]), "data": val})
			_formalist_list.add_item(str(spec[3]))
	if _formalist_list.item_count > 0:
		var sel: int = clampi(keep_idx, 0, _formalist_list.item_count - 1)
		_formalist_list.select(sel)
		_display_formalist_topic(sel)

## Renders the selected Russian Formalist treatise into `_formalist_rich`.
func _display_formalist_topic(idx: int) -> void:
	if idx < 0 or idx >= _formalist_topics.size():
		return
	var item: Dictionary = _formalist_topics[idx]
	var kind: String = str(item.get("kind", ""))
	_selected_formalist_lens_id = str(item.get("lens_id", ""))
	var d_var: Variant = item.get("data")
	var d: Dictionary = d_var if d_var is Dictionary else {}
	var title_txt: String = _loc_field(d, "title")
	_formalist_title_label.text = title_txt
	_apply_lens_btn.disabled = _selected_formalist_lens_id.is_empty()
	_formalist_rule_option.clear()
	_formalist_rule_option.visible = (kind == "shklovsky")
	var lines: Array[String] = [
		"[b][color=#4D8BFF]%s[/color][/b]" % title_txt,
		"[color=#9BA3B0]%s[/color]\n" % (
			Loc.t("formalist_hdr_author_fmt") % _loc_field(d, "author")
		)
	]
	if kind == "shklovsky":
		_formalist_rule_option.add_item(Loc.t("shklovsky_all_rules"), 0)
		_formalist_rule_option.set_item_metadata(0, "shklovsky_screenwriting")
		var note: String = _loc_field(d, "note")
		if not note.is_empty():
			lines.append("%s\n" % note)
		var rules_var: Variant = d.get("rules")
		if rules_var is Array:
			var rules_arr: Array = rules_var
			for r_idx: int in range(rules_arr.size()):
				var r_var: Variant = rules_arr[r_idx]
				if r_var is Dictionary:
					var r: Dictionary = r_var
					var r_id: String = str(r.get("id", "")).strip_edges()
					var r_title: String = _loc_field(r, "title")
					if not r_id.is_empty():
						var item_idx: int = _formalist_rule_option.item_count
						_formalist_rule_option.add_item(r_title, item_idx)
						_formalist_rule_option.set_item_metadata(item_idx, "shklovsky:%s" % r_id)
					lines.append("[b]%s[/b]" % r_title)
					lines.append(_loc_field(r, "principle"))
					for det: String in _loc_str_array(r, "details"):
						lines.append("  • %s" % det)
					var gdt: String = _loc_field(r, "game_design_takeaway")
					if not gdt.is_empty():
						lines.append("[color=#7CD494]  %s[/color]" % (
							Loc.t("craft_hdr_game_takeaway_fmt") % gdt
						))
					lines.append("")
		_formalist_rule_option.select(0)
		ThemeBuilder.sync_option_tooltip(_formalist_rule_option)
		_append_formalism_section(
			lines, Loc.t("formalist_hdr_toc"), _loc_str_array(d, "table_of_contents")
		)
	else:
		for pair: Array in [
			[Loc.t("formalist_hdr_core_principles"), "core_principles"],
			[Loc.t("formalist_hdr_key_techniques"), "key_techniques"],
			[Loc.t("formalist_hdr_game_takeaways"), "game_design_takeaways"],
			[Loc.t("formalist_hdr_notable_quotes"), "notable_quotes"]
		]:
			_append_formalism_section(lines, str(pair[0]), _loc_str_array(d, str(pair[1])))
	_formalist_rich.text = "\n".join(lines)

## Appends a formatted bullet list section for Formalist treatises.
func _append_formalism_section(lines: Array[String], heading: String, arr_var: Variant) -> void:
	var items: Array[String] = _to_str_array(arr_var)
	if items.is_empty():
		return
	lines.append("[b]%s:[/b]" % heading)
	for entry: String in items:
		lines.append("• %s" % entry)
	lines.append("")

## Populates type, section, and link status filter dropdowns for Book Boulevard.
func _populate_book_filters() -> void:
	var specs: Array[Array] = [
		[_type_option, "all_types", "entry_type", {}],
		[_section_option, "all_sections", "section", {}],
		[_status_option, "all_statuses", "link_status", {}]
	]
	for spec: Array in specs:
		var opt: OptionButton = spec[0]
		opt.clear()
		opt.add_item(Loc.t(str(spec[1])), 0)
		opt.set_item_metadata(0, "")
	var entries_var: Variant = DataStore.book_boulevard.get("entries")
	if entries_var is Array:
		var entries_arr: Array = entries_var
		for item_var: Variant in entries_arr:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				for spec: Array in specs:
					var field_k: String = str(spec[2])
					var val: String = str(d.get(field_k, "")).strip_edges()
					if not val.is_empty():
						var seen: Dictionary = spec[3]
						if not seen.has(val):
							seen[val] = _book_filter_label(field_k, val, d)
	for spec: Array in specs:
		var opt: OptionButton = spec[0]
		var seen: Dictionary = spec[3]
		_fill_sorted_filter_option(opt, seen)
		ThemeBuilder.sync_option_tooltip(opt)

## Returns localized display label for a Book Boulevard filter option value.
func _book_filter_label(field_k: String, raw_val: String, entry: Dictionary) -> String:
	if field_k == "section":
		return _loc_field(entry, "section", raw_val)
	if field_k == "entry_type":
		var tk: String = "book_type_%s" % raw_val.to_lower()
		var loc_t: String = Loc.t(tk)
		return raw_val if loc_t == tk else loc_t
	if field_k == "link_status":
		var sk: String = "book_status_%s" % raw_val.to_lower()
		var loc_s: String = Loc.t(sk)
		return raw_val if loc_s == sk else loc_s
	return raw_val

## Populates an OptionButton with sorted unique keys mapped to localized display labels.
func _fill_sorted_filter_option(opt: OptionButton, label_map: Dictionary) -> void:
	var keys: Array[String] = _to_str_array(label_map.keys())
	keys.sort()
	for i: int in range(keys.size()):
		opt.add_item(str(label_map.get(keys[i], keys[i])), i + 1)
		opt.set_item_metadata(i + 1, keys[i])

## Builds or refreshes the cached lowercased 7-field search haystack per Book Boulevard entry.
func _ensure_book_search_index(entries_arr: Array) -> void:
	if _book_search_index.size() == entries_arr.size():
		return
	_book_search_index.clear()
	_book_search_index.resize(entries_arr.size())
	for idx: int in range(entries_arr.size()):
		var item_var: Variant = entries_arr[idx]
		if not (item_var is Dictionary):
			_book_search_index[idx] = ""
			continue
		var d: Dictionary = item_var
		_book_search_index[idx] = ("%s %s %s %s %s %s %s" % [
			str(d.get("title", "")), str(d.get("title_ru", "")),
			str(d.get("author", "")),
			str(d.get("section", "")), str(d.get("section_ru", "")),
			str(d.get("notes", "")), str(d.get("notes_ru", ""))
		]).to_lower()

## Filters Book Boulevard entries and resets to page 0.
func _rebuild_filtered_books() -> void:
	if _book_search_debounce_timer != null:
		_book_search_debounce_timer.stop()
	_book_rebuild_count += 1
	_filtered_books.clear()
	_book_page_idx = 0
	var query: String = _book_search_edit.text.strip_edges().to_lower()
	var filters: Array[Array] = [
		["entry_type", _selected_metadata(_type_option)],
		["section", _selected_metadata(_section_option)],
		["link_status", _selected_metadata(_status_option)]
	]
	var entries_var: Variant = DataStore.book_boulevard.get("entries")
	if entries_var is Array:
		var entries_arr: Array = entries_var
		if not query.is_empty():
			_ensure_book_search_index(entries_arr)
		for idx: int in range(entries_arr.size()):
			var item_var: Variant = entries_arr[idx]
			if not (item_var is Dictionary):
				continue
			var d: Dictionary = item_var
			var matched: bool = true
			for f_pair: Array in filters:
				var f_val: String = str(f_pair[1])
				if not f_val.is_empty() and str(d.get(str(f_pair[0]), "")) != f_val:
					matched = false
					break
			if not matched:
				continue
			if not query.is_empty() and not _book_search_index[idx].contains(query):
				continue
			_filtered_books.append(d)
	_render_books_page()

## Renders the current page of Book Boulevard cards into `_books_grid`.
func _render_books_page() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_books_grid)
	_reset_pending_cover_loads()
	for child: Node in _books_grid.get_children():
		_books_grid.remove_child(child)
		child.queue_free()
	var total: int = _filtered_books.size()
	var total_pages: int = maxi(1, ceili(float(total) / float(BOOKS_PER_PAGE)))
	_book_page_idx = clampi(_book_page_idx, 0, total_pages - 1)
	var prev_disabled: bool = (_book_page_idx <= 0)
	var next_disabled: bool = (_book_page_idx >= total_pages - 1)
	_page_label.text = Loc.t("page_fmt") % [_book_page_idx + 1, total_pages]
	_book_count_label.text = Loc.t("matching_entries_fmt") % total
	var start_i: int = _book_page_idx * BOOKS_PER_PAGE
	var end_i: int = mini(start_i + BOOKS_PER_PAGE, total)
	for i: int in range(start_i, end_i):
		_books_grid.add_child(_create_book_card(_filtered_books[i]))
	if not prev_disabled:
		_prev_page_btn.disabled = false
	if not next_disabled:
		_next_page_btn.disabled = false
	FocusLifecycleCls.set_button_disabled(
		_prev_page_btn, prev_disabled, [_next_page_btn, _books_grid, _book_search_edit]
	)
	FocusLifecycleCls.set_button_disabled(
		_next_page_btn, next_disabled, [_prev_page_btn, _books_grid, _book_search_edit]
	)
	FocusLifecycleCls.restore_list_focus(_books_grid, focus_state, _book_search_edit)
	_update_books_grid_columns()


## Dynamically adjusts Book Boulevard grid columns (1..4) to fit `BooksScroll` width.
func _update_books_grid_columns() -> void:
	if not is_instance_valid(_books_scroll) or not is_instance_valid(_books_grid):
		return
	var avail_w: float = _books_scroll.size.x
	if avail_w <= 0.0:
		return
	var vp: Viewport = get_viewport()
	if vp != null:
		var vp_w: float = vp.get_visible_rect().size.x
		if vp_w > 0.0 and avail_w > vp_w:
			avail_w = maxf(0.0, vp_w - 20.0)
	var v_bar: VScrollBar = _books_scroll.get_v_scroll_bar()
	var scrollbar_w: float = v_bar.size.x if (v_bar != null and v_bar.visible) else 0.0
	var usable_w: float = maxf(0.0, avail_w - scrollbar_w)
	var h_sep: float = maxf(0.0, float(_books_grid.get_theme_constant(&"h_separation")))
	var target_cols: int = clampi(
		int(floorf((usable_w + h_sep) / (BOOK_CARD_MIN_WIDTH + h_sep))),
		BOOK_GRID_MIN_COLS,
		BOOK_GRID_MAX_COLS
	)
	if _books_grid.columns != target_cols:
		_books_grid.columns = target_cols


## Returns a stable, locale-independent focus key for a Book Boulevard entry.
func _book_focus_key(entry: Dictionary) -> String:
	var id_str: String = str(entry.get("id", "")).strip_edges()
	if not id_str.is_empty():
		return id_str
	var slug: String = str(entry.get("slug", "")).strip_edges()
	if not slug.is_empty():
		return slug
	var url_str: String = str(entry.get("url", "")).strip_edges()
	if not url_str.is_empty():
		return url_str
	return str(entry.get("title", "")).strip_edges()

## Creates one Book Boulevard card with cached cover image or dark typographic cover fallback.
func _create_book_card(entry: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(0.0, 300.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 6)
	card.add_child(vbox)

	var title_str: String = _loc_field(entry, "title", Loc.t("book_untitled"))
	var author_str: String = str(entry.get("author", ""))
	var cover_path: String = str(entry.get("cover_path", "")).strip_edges()
	var cover_slot: MarginContainer = MarginContainer.new()
	cover_slot.name = &"CoverSlot"
	cover_slot.custom_minimum_size = COVER_SLOT_MIN_SIZE
	cover_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(cover_slot)

	var cached_tex: Texture2D = null
	var has_cache_entry: bool = (not cover_path.is_empty()) and _cover_cache.has(cover_path)
	if has_cache_entry:
		var cached_var: Variant = _cover_cache[cover_path]
		if cached_var is Texture2D:
			cached_tex = cached_var
	if cached_tex != null:
		cover_slot.add_child(_make_cover_texture_rect(cached_tex))
	else:
		cover_slot.add_child(_make_cover_fallback(entry, title_str, author_str))
		if not cover_path.is_empty() and not has_cache_entry:
			_enqueue_cover_load(cover_path, cover_slot)

	vbox.add_child(_make_label(title_str, true, 2))
	var sec_str: String = _loc_field(entry, "section")
	var meta_text: String = sec_str if author_str.is_empty() else "%s • %s" % [author_str, sec_str]
	vbox.add_child(_make_label(
		meta_text, true, 2, HORIZONTAL_ALIGNMENT_LEFT, Color(0.65, 0.70, 0.78, 1.0)
	))

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var footer_row: HBoxContainer = HBoxContainer.new()
	footer_row.add_theme_constant_override(&"separation", 6)
	vbox.add_child(footer_row)
	var link_status: String = str(entry.get("link_status", "unknown"))
	var status_lbl: Label = _make_label(
		_book_filter_label("link_status", link_status, entry).to_upper(),
		false, 0, HORIZONTAL_ALIGNMENT_LEFT, _status_badge_color(link_status)
	)
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.clip_text = true
	status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer_row.add_child(status_lbl)
	var open_btn: Button = _make_open_btn(str(entry.get("url", "")).strip_edges())
	FocusLifecycleCls.tag_list_control(open_btn, _book_focus_key(entry), "open")
	footer_row.add_child(open_btn)
	return card

## Renders the One-Page GDD sub-view: 8 template sections, clickable source links, and example.
func _render_gdd_view() -> void:
	var gdd: Dictionary = _get_one_page_gdd_data()
	var is_ru: bool = (DataStore.language == "ru")
	if gdd.is_empty():
		_gdd_title_label.text = Loc.t("subtab_gdd")
		_gdd_template_rich.text = Loc.t("gdd_no_data")
		_gdd_example_rich.text = ""
		return
	_gdd_title_label.text = _loc_pair(gdd, "title_en", "title_ru", Loc.t("subtab_gdd"))
	var tmpl_lines: Array[String] = []
	var intro_text: String = _loc_pair(gdd, "intro_en", "intro_ru")
	if not intro_text.is_empty():
		tmpl_lines.append("%s\n" % intro_text)
	var tmpl_hdr: String = (
		"Шаблон одностраничного GDD (8 разделов)" if is_ru else "One-Page GDD Template (8 Sections)"
	)
	tmpl_lines.append("[b][color=#E5B567]=== %s ===[/color][/b]\n" % tmpl_hdr)
	tmpl_lines.append_array(_format_gdd_sections(gdd.get("template_sections"), "guidance", false))
	_gdd_template_rich.text = "\n".join(tmpl_lines)

	for child: Node in _gdd_sources_list.get_children():
		child.queue_free()
	var refs_var: Variant = gdd.get("source_refs")
	if refs_var is Array:
		var refs_arr: Array = refs_var
		for ref_var: Variant in refs_arr:
			if ref_var is Dictionary:
				_gdd_sources_list.add_child(_create_gdd_source_row(ref_var))

	var ex_lines: Array[String] = []
	var ex_var: Variant = gdd.get("filled_example")
	if ex_var is Dictionary:
		var ex: Dictionary = ex_var
		var ex_badge: String = (
			"ЗАПОЛНЕННЫЙ ПРИМЕР (ВЕРТИКАЛЬНЫЙ СРЕЗ)" if is_ru else "FILLED EXAMPLE (VERTICAL SLICE)"
		)
		ex_lines.append("[b][color=#7CD494]%s[/color][/b]" % ex_badge)
		ex_lines.append("[b][color=#4D8BFF]%s[/color][/b]" % _loc_pair(ex, "title_en", "title_ru"))
		var logline: String = _loc_pair(ex, "logline_en", "logline_ru")
		if not logline.is_empty():
			ex_lines.append("[b]%s[/b] %s\n" % ["Логлайн:" if is_ru else "Logline:", logline])
		ex_lines.append_array(_format_gdd_sections(ex.get("sections"), "body", false))
	_gdd_example_rich.text = "\n".join(ex_lines)

## Creates one clickable source link row for the One-Page GDD sub-view.
func _create_gdd_source_row(ref_dict: Dictionary) -> PanelContainer:
	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 8)
	row_panel.add_child(hbox)
	var text_col: VBoxContainer = VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(text_col)
	text_col.add_child(_make_label(str(ref_dict.get("title", "")), true))
	var note_str: String = _loc_pair(ref_dict, "note_en", "note_ru")
	if not note_str.is_empty():
		text_col.add_child(_make_label(
			note_str, true, 0, HORIZONTAL_ALIGNMENT_LEFT, Color(0.68, 0.72, 0.80, 1.0)
		))
	hbox.add_child(_make_open_btn(str(ref_dict.get("url", "")).strip_edges()))
	return row_panel

## Returns parsed One-Page GDD dictionary from [DataStore] or `res://data/one_page_gdd.json`.
func _get_one_page_gdd_data() -> Dictionary:
	if _one_page_gdd_cache.is_empty():
		var ds_val: Variant = DataStore.get("one_page_gdd_data")
		if ds_val is Dictionary:
			var ds_dict: Dictionary = ds_val
			if not ds_dict.is_empty():
				_one_page_gdd_cache = ds_dict
		if _one_page_gdd_cache.is_empty() and FileAccess.file_exists(ONE_PAGE_GDD_PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ONE_PAGE_GDD_PATH))
			if parsed is Dictionary:
				_one_page_gdd_cache = parsed
	return _one_page_gdd_cache

## Builds a Markdown string for either the 8-section template or the filled vertical slice example.
func _build_gdd_markdown(include_example: bool) -> String:
	var gdd: Dictionary = _get_one_page_gdd_data()
	if gdd.is_empty():
		return ""
	var lines: Array[String] = []
	if not include_example:
		lines.append("# %s\n" % _loc_pair(gdd, "title_en", "title_ru"))
		lines.append("%s\n" % _loc_pair(gdd, "intro_en", "intro_ru"))
		lines.append_array(_format_gdd_sections(gdd.get("template_sections"), "guidance", true))
		return "\n".join(lines)
	var ex_var: Variant = gdd.get("filled_example")
	var ex: Dictionary = ex_var if ex_var is Dictionary else {}
	lines.append("# %s\n" % _loc_pair(ex, "title_en", "title_ru"))
	lines.append("**Logline:** %s\n" % _loc_pair(ex, "logline_en", "logline_ru"))
	lines.append_array(_format_gdd_sections(ex.get("sections"), "body", true))
	return "\n".join(lines)

## Formats GDD section arrays as BBCode or Markdown lines.
func _format_gdd_sections(arr_var: Variant, prefix: String, as_markdown: bool) -> Array[String]:
	var out: Array[String] = []
	if not (arr_var is Array):
		return out
	var arr: Array = arr_var
	for item_var: Variant in arr:
		if item_var is Dictionary:
			var sec: Dictionary = item_var
			var title_str: String = _loc_pair(sec, "title_en", "title_ru")
			var body_str: String = _loc_pair(sec, "%s_en" % prefix, "%s_ru" % prefix)
			if as_markdown:
				out.append("## %s" % title_str)
				out.append(("> %s\n" if prefix == "guidance" else "%s\n") % body_str)
			else:
				out.append("[b][color=#4D8BFF]%s[/color][/b]" % title_str)
				out.append("%s\n" % body_str)
	return out

## Creates a configured Label node for Book Boulevard cards and GDD source rows.
func _make_label(
	text_str: String,
	wrap: bool = false,
	max_lines: int = 0,
	align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT,
	tint: Color = Color.WHITE
) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text_str
	lbl.horizontal_alignment = align
	if tint != Color.WHITE:
		lbl.modulate = tint
	if wrap:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if max_lines > 0:
		lbl.max_lines_visible = max_lines
	return lbl

## Creates a localized Open URL button wired to [SafeLauncher.open_web_url].
func _make_open_btn(url_str: String) -> Button:
	var btn: Button = Button.new()
	btn.text = Loc.t("open_link_btn")
	btn.disabled = not SafeLauncherCls.is_valid_web_url(url_str)
	btn.tooltip_text = url_str
	btn.pressed.connect(func() -> void: SafeLauncherCls.open_web_url(url_str))
	return btn

## Creates a fixed-height TextureRect displaying a loaded book cover texture.
func _make_cover_texture_rect(cover_tex: Texture2D) -> TextureRect:
	var tex_rect: TextureRect = TextureRect.new()
	tex_rect.custom_minimum_size = COVER_SLOT_MIN_SIZE
	tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.texture = cover_tex
	return tex_rect

## Creates a fixed-height typographic fallback cover panel for uncached or missing covers.
func _make_cover_fallback(
	entry: Dictionary, title_str: String, author_str: String
) -> PanelContainer:
	var typo_panel: PanelContainer = PanelContainer.new()
	typo_panel.custom_minimum_size = COVER_SLOT_MIN_SIZE
	typo_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	typo_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var typo_box: VBoxContainer = VBoxContainer.new()
	typo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	typo_panel.add_child(typo_box)
	var entry_type: String = str(entry.get("entry_type", "book")).to_upper()
	typo_box.add_child(_make_label(
		"[%s]" % entry_type, false, 0, HORIZONTAL_ALIGNMENT_CENTER, Color(0.45, 0.70, 1.0, 1.0)
	))
	typo_box.add_child(_make_label(title_str, true, 3, HORIZONTAL_ALIGNMENT_CENTER))
	if not author_str.is_empty():
		typo_box.add_child(_make_label(
			author_str, false, 0, HORIZONTAL_ALIGNMENT_CENTER, Color(0.65, 0.70, 0.78, 1.0)
		))
	return typo_panel

## Invalidates in-flight cover decode results and clears waiting card slots for a new page.
func _reset_pending_cover_loads() -> void:
	_cover_mutex.lock()
	_cover_generation += 1
	_cover_decoded_queue.clear()
	_cover_mutex.unlock()
	_cover_waiters.clear()

## Returns the current cover decode generation in a thread-safe manner.
func _get_cover_generation() -> int:
	_cover_mutex.lock()
	var gen: int = _cover_generation
	_cover_mutex.unlock()
	return gen

## Enqueues one WorkerThreadPool decode job per unique uncached `cover_path`.
func _enqueue_cover_load(cover_path: String, cover_slot: Control) -> void:
	var slot_id: int = cover_slot.get_instance_id()
	if _cover_waiters.has(cover_path):
		var existing_var: Variant = _cover_waiters[cover_path]
		if existing_var is Array:
			var existing: Array = existing_var
			existing.append(slot_id)
		set_process(true)
		return
	var waiters: Array[int] = [slot_id]
	_cover_waiters[cover_path] = waiters
	var abs_path: String = ProjectSettings.globalize_path(cover_path)
	var gen: int = _get_cover_generation()
	var task_id: int = WorkerThreadPool.add_task(
		_worker_decode_cover.bind(cover_path, abs_path, gen),
		false,
		"BookCoverDecode"
	)
	_cover_task_ids.append(task_id)
	set_process(true)

## Worker routine reading and decoding a book cover into an Image without touching the main thread.
func _worker_decode_cover(cover_path: String, abs_path: String, generation: int) -> void:
	if generation != _get_cover_generation():
		return
	var img: Image = Image.new()
	var loaded: bool = false
	if FileAccess.file_exists(cover_path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(cover_path)
		if generation != _get_cover_generation():
			return
		if not bytes.is_empty():
			var ext: String = cover_path.get_extension().to_lower()
			var err: Error = (
				img.load_jpg_from_buffer(bytes) if (ext == "jpg" or ext == "jpeg")
				else (img.load_png_from_buffer(bytes) if ext == "png"
				else (img.load_webp_from_buffer(bytes) if ext == "webp" else ERR_UNAVAILABLE))
			)
			loaded = (err == OK and not img.is_empty())
	if generation != _get_cover_generation():
		return
	if not loaded and not abs_path.is_empty() and FileAccess.file_exists(abs_path):
		img = Image.load_from_file(abs_path)
		loaded = (img != null and not img.is_empty())
	_cover_mutex.lock()
	if generation == _cover_generation:
		_cover_decoded_queue.append({
			"generation": generation,
			"cover_path": cover_path,
			"image": img if loaded else null
		})
	_cover_mutex.unlock()

## Pops one decoded cover payload from `_cover_decoded_queue`, or `{}` if empty.
func _pop_decoded_cover() -> Dictionary:
	_cover_mutex.lock()
	if _cover_decoded_queue.is_empty():
		_cover_mutex.unlock()
		return {}
	var item: Dictionary = _cover_decoded_queue.pop_front()
	_cover_mutex.unlock()
	return item

## Uploads decoded book covers within a per-frame cap and microsecond budget on the main thread.
func _drain_cover_uploads() -> void:
	var start_usec: int = Time.get_ticks_usec()
	var uploaded: int = 0
	while uploaded < MAX_COVER_UPLOADS_PER_FRAME:
		if uploaded > 0 and (Time.get_ticks_usec() - start_usec) >= COVER_UPLOAD_BUDGET_USEC:
			break
		var res: Dictionary = _pop_decoded_cover()
		if res.is_empty():
			break
		if int(res.get("generation", -1)) != _cover_generation:
			continue
		var cover_path: String = str(res.get("cover_path", ""))
		var tex: Texture2D = null
		if _cover_cache.has(cover_path):
			var cached_var: Variant = _cover_cache[cover_path]
			if cached_var is Texture2D:
				tex = cached_var
		else:
			var img_var: Variant = res.get("image")
			if img_var is Image:
				var img: Image = img_var
				if not img.is_empty():
					tex = ImageTexture.create_from_image(img)
			_cover_cache[cover_path] = tex
		var waiters_var: Variant = _cover_waiters.get(cover_path)
		_cover_waiters.erase(cover_path)
		if tex != null and waiters_var is Array:
			var waiters: Array = waiters_var
			for slot_id_var: Variant in waiters:
				var obj: Object = instance_from_id(int(slot_id_var))
				if is_instance_valid(obj) and obj is Control:
					var slot: Control = obj
					_apply_cover_to_slot(slot, tex)
		uploaded += 1

## Replaces a cover slot's fallback placeholder with a TextureRect displaying `cover_tex`.
func _apply_cover_to_slot(slot: Control, cover_tex: Texture2D) -> void:
	for child: Node in slot.get_children():
		slot.remove_child(child)
		child.queue_free()
	slot.add_child(_make_cover_texture_rect(cover_tex))

## Reaps finished WorkerThreadPool cover decode task IDs without leaking handles.
func _reap_cover_tasks() -> void:
	for i: int in range(_cover_task_ids.size() - 1, -1, -1):
		var tid: int = _cover_task_ids[i]
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
			_cover_task_ids.remove_at(i)

## Returns true while cover worker tasks are running or decoded images await upload.
func _has_pending_cover_work() -> bool:
	if not _cover_task_ids.is_empty():
		return true
	_cover_mutex.lock()
	var pending: bool = not _cover_decoded_queue.is_empty()
	_cover_mutex.unlock()
	return pending

## Cancels pending cover updates and waits for all active worker tasks to finish.
func _shutdown_cover_workers() -> void:
	_reset_pending_cover_loads()
	for tid: int in _cover_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_cover_task_ids.clear()
	_cover_mutex.lock()
	_cover_decoded_queue.clear()
	_cover_mutex.unlock()

## Returns a status badge color for Book Boulevard link verification statuses.
func _status_badge_color(link_status: String) -> Color:
	match link_status:
		"verified", "repaired":
			return Color(0.42, 0.86, 0.56, 1.0)
		"archived", "bot_blocked", "amazon_blocked":
			return Color(0.95, 0.72, 0.30, 1.0)
		"unreachable", "dead", "error":
			return Color(0.92, 0.42, 0.42, 1.0)
	return Color(0.62, 0.66, 0.74, 1.0)

## Returns localized `<field>_ru` when Russian is active and present, else `<field>`.
func _loc_field(dict: Dictionary, base_key: String, fallback: String = "") -> String:
	return _loc_pair(dict, base_key, "%s_ru" % base_key, fallback)

## Returns localized text from explicit EN and RU keys in a dictionary.
func _loc_pair(
	dict: Dictionary, en_key: String, ru_key: String, fallback: String = ""
) -> String:
	if DataStore.language == "ru":
		var ru_val: String = str(dict.get(ru_key, "")).strip_edges()
		if not ru_val.is_empty():
			return ru_val
	var en_val: String = str(dict.get(en_key, "")).strip_edges()
	return en_val if not en_val.is_empty() else fallback

## Returns metadata string for the selected item of an OptionButton.
func _selected_metadata(opt: OptionButton) -> String:
	return "" if opt.selected < 0 else str(opt.get_item_metadata(opt.selected))

## Returns localized `<field>_ru` string array when Russian is active and present, else `<field>`.
func _loc_str_array(dict: Dictionary, base_key: String) -> Array[String]:
	if DataStore.language == "ru":
		var ru_arr: Array[String] = _to_str_array(dict.get("%s_ru" % base_key))
		if not ru_arr.is_empty():
			return ru_arr
	return _to_str_array(dict.get(base_key))

## Converts a Variant array into a typed array of strings.
func _to_str_array(arr_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr_var is Array:
		var arr: Array = arr_var
		for item: Variant in arr:
			out.append(str(item))
	return out

## Schedules a debounced Book Boulevard filter rebuild when search text changes.
func _on_book_search_changed(_new_text: String) -> void:
	if _book_search_debounce_timer != null and is_inside_tree():
		_book_search_debounce_timer.start()
	else:
		_rebuild_filtered_books()

## Flushes debounced Book Boulevard search filtering when the timer expires.
func _on_book_search_debounce_timeout() -> void:
	_rebuild_filtered_books()

## Schedules a debounced Story Frameworks body re-render when search text changes.
func _on_framework_search_changed(_new_text: String) -> void:
	if _framework_search_debounce_timer != null and is_inside_tree():
		_framework_search_debounce_timer.start()
	else:
		_on_framework_search_debounce_timeout()

## Flushes debounced Story Frameworks search filtering when the timer expires.
func _on_framework_search_debounce_timeout() -> void:
	var fw_var: Variant = DataStore.frameworks_data.get(_selected_framework_id)
	var fw: Dictionary = fw_var if fw_var is Dictionary else {}
	_render_framework_body(fw)


## Emits selected framework and canonical subtype ID to Beat Studio.
func _on_use_in_studio_pressed() -> void:
	var subtype_id: String = ""
	if _framework_subtype_option.selected > 0:
		subtype_id = str(
			_framework_subtype_option.get_item_metadata(_framework_subtype_option.selected)
		)
	Events.use_framework_in_studio.emit(_selected_framework_id, subtype_id)

## Emits selected Formalist treatise or Shklovsky rule craft lens to Beat Studio.
func _on_apply_lens_pressed() -> void:
	var lens_id: String = _selected_formalist_lens_id
	if _formalist_rule_option.visible and _formalist_rule_option.selected >= 0:
		lens_id = str(_formalist_rule_option.get_item_metadata(_formalist_rule_option.selected))
	if not lens_id.is_empty():
		Events.use_craft_lens_in_studio.emit(lens_id)

## Emits selected Craft Lessons corpus, lesson, or article lens ID to Beat Studio.
func _on_craft_apply_lens_pressed() -> void:
	var lens_id: String = _selected_craft_lens_id
	if _craft_lesson_option.visible and _craft_lesson_option.selected >= 0:
		lens_id = str(_craft_lesson_option.get_item_metadata(_craft_lesson_option.selected))
	if not lens_id.is_empty():
		Events.use_craft_lens_in_studio.emit(lens_id)


## Opens active craft article URL in default browser.
func _on_craft_open_url_pressed() -> void:
	SafeLauncherCls.open_web_url(_active_craft_url)

## Navigates Book Boulevard pages by `delta` (`-1` or `+1`).
func _on_page_step(delta: int) -> void:
	var next_idx: int = _book_page_idx + delta
	if next_idx >= 0:
		_book_page_idx = next_idx
		_render_books_page()

## Copies the One-Page GDD template (`export_example = false`) or exports the example `.md`.
func _on_gdd_action(export_example: bool) -> void:
	var md: String = _build_gdd_markdown(export_example)
	if md.is_empty():
		return
	var is_ru: bool = (DataStore.language == "ru")
	if not export_example:
		DisplayServer.clipboard_set(md)
		_gdd_status_label.text = (
			"Шаблон One-Page GDD скопирован в буфер обмена." if is_ru
			else "One-Page GDD template copied to clipboard."
		)
	else:
		var saved_path: String = DataStore.export_markdown("one_page_gdd_example", md)
		if saved_path.is_empty():
			_gdd_status_label.text = (
				"Ошибка экспорта файла .md." if is_ru else "Failed to export .md file."
			)
		else:
			_gdd_status_label.text = ("Экспортировано: %s" if is_ru else "Exported: %s") % saved_path
	_gdd_status_label.visible = true

## Flushes pending localization rebuild when this tab becomes visible.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree() or not _locale_dirty:
		return
	_flush_locale_refresh()

## Applies localization to chrome and already-populated sub-views once.
func _flush_locale_refresh() -> void:
	_locale_dirty = false
	_locale_refresh_count += 1
	_apply_localization()
	if _populated_sub_views[0]:
		_populate_frameworks_list()
	if _populated_sub_views[1]:
		var c_sel: PackedInt32Array = _craft_topic_list.get_selected_items()
		_populate_craft_topics(c_sel[0] if not c_sel.is_empty() else 0)
	if _populated_sub_views[2]:
		var f_sel: PackedInt32Array = _formalist_list.get_selected_items()
		_populate_formalist_topics(f_sel[0] if not f_sel.is_empty() else 0)
	if _populated_sub_views[3]:
		_populate_book_filters()
		_render_books_page()
	if _populated_sub_views[4]:
		_render_gdd_view()

## Refreshes localized UI labels and already-populated sub-views on language toggle.
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_locale_dirty = true
		return
	_flush_locale_refresh()

## Handles centralized desktop shortcuts dispatched from MainController.
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	if action_name == &"find":
		if _sub_view_tabs.current_tab == 0:
			ShortcutHelperCls.focus_search_field(_framework_search_edit)
		elif _sub_view_tabs.current_tab == 3:
			ShortcutHelperCls.focus_search_field(_book_search_edit)
		else:
			handled = false
	elif action_name == &"cancel_or_clear":
		if _framework_search_edit.has_focus():
			handled = ShortcutHelperCls.clear_and_blur_search(_framework_search_edit)
		elif _book_search_edit.has_focus():
			handled = ShortcutHelperCls.clear_and_blur_search(_book_search_edit)
		else:
			handled = false
	elif action_name == &"export" and _sub_view_tabs.current_tab == 4:
		_on_gdd_action(true)
	else:
		handled = false
	return handled
