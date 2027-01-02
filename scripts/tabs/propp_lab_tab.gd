## Propp Lab tab: Palette & 31 Functions (0), Worked Examples & Full Tales (1), Guide (2).
class_name ProppLabTab
extends MarginContainer

## Emitted on the main thread when background loading of `propp_tales_full.json` completes.
signal full_tales_loaded

## Lazy-loaded public-domain Afanasyev folk tales dataset (53 EN+RU tales).
const FULL_TALES_PATH: String = "res://data/propp_tales_full.json"

## Lazy-loaded annotated mixed tales dataset (53 EN+RU tales aligned to Propp beats).
const MIXED_TALES_PATH: String = "res://data/propp_tales_mixed.json"

## View modes inside Tab 1 (Worked Examples & Full Tales).
const MODE_MIXED: int = 0
const MODE_SEGMENTED: int = 1
const MODE_FULL_TALE: int = 2

## Highlight and neutral tints for selected/unselected segment pairs in Split View.
const HIGHLIGHT_COLOR: Color = Color(0.45, 0.72, 1.0, 1.0)
const NORMAL_COLOR: Color = Color(0.92, 0.94, 0.98, 1.0)

## One-shot debounce delay (seconds) batching rapid worked-example search typing.
const EXAMPLE_SEARCH_DEBOUNCE_SEC: float = 0.12

const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const ParserCls = preload("res://scripts/ui/propp_formula_parser.gd")
const PalettePanelCls = preload("res://scripts/ui/propp_palette_panel.gd")

var _sub_buttons: Array[Button] = []
var _all_examples: Array[Dictionary] = []
var _examples: Array[Dictionary] = []
var _active_example_idx: int = -1
var _story_buttons: Array[Button] = []
var _formula_buttons: Array[Button] = []
var _active_segments: Array[Dictionary] = []
var _segment_decoded_texts: Array[String] = []
var _populated_sub_views: Array[bool] = [false, false, false]
var _examples_view_mode: int = MODE_MIXED
var _mixed_tales_loaded: bool = false
var _mixed_tales_cache: Dictionary = {}
var _full_tale_mode: bool = false
var _full_tales_loaded: bool = false
var _full_tales_loading: bool = false
var _full_tales_task_id: int = -1
var _full_tales_cache: Dictionary = {}
var _pending_full_tales: Dictionary = {}
var _full_tales_mutex: Mutex = Mutex.new()
var _example_search_debounce_timer: Timer = null
var _back_to_palette_btn: Button = null
var _return_func_sym: String = ""
var _locale_dirty: bool = false
var _locale_refresh_count: int = 0

@onready var _palette_sub_btn: Button = $MainVBox/SubNavRow/PaletteSubBtn
@onready var _examples_sub_btn: Button = $MainVBox/SubNavRow/ExamplesSubBtn
@onready var _guide_sub_btn: Button = $MainVBox/SubNavRow/GuideSubBtn
@onready var _sub_view_tabs: TabContainer = $MainVBox/SubViewTabs
@onready var _palette_panel: PalettePanelCls = $MainVBox/SubViewTabs/PaletteView

@onready var _example_search_edit: LineEdit = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesFilterRow/ExampleSearchEdit
)
@onready var _example_category_option: OptionButton = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesFilterRow/ExampleCategoryOption
)
@onready var _example_count_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesFilterRow/ExampleCountLabel
)
@onready var _example_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/ExampleLabel
)
@onready var _example_option: OptionButton = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/ExampleOption
)
@onready var _source_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/SourceLabel
)
@onready var _clone_formula_btn: Button = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/CloneFormulaBtn
)
@onready var _mixed_view_btn: Button = (
	$MainVBox/SubViewTabs/ExamplesView/ViewModeRow/MixedViewBtn
)
@onready var _segmented_view_btn: Button = (
	$MainVBox/SubViewTabs/ExamplesView/ViewModeRow/SegmentedViewBtn
)
@onready var _full_tale_view_btn: Button = (
	$MainVBox/SubViewTabs/ExamplesView/ViewModeRow/FullTaleViewBtn
)
@onready var _mixed_panel: PanelContainer = (
	$MainVBox/SubViewTabs/ExamplesView/MixedPanel
)
@onready var _mixed_source_lbl: Label = (
	$MainVBox/SubViewTabs/ExamplesView/MixedPanel/MixedVBox/MixedSourceLabel
)
@onready var _mixed_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/ExamplesView/MixedPanel/MixedVBox/MixedRich
)
@onready var _formula_banner_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/FormulaBannerPanel/FormulaBannerLabel
)
@onready var _genre_note_panel: PanelContainer = (
	$MainVBox/SubViewTabs/ExamplesView/GenreNotePanel
)
@onready var _genre_note_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/GenreNotePanel/GenreNoteLabel
)
@onready var _split_view: HSplitContainer = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView
)
@onready var _story_col_header: Label = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/StorySide/StoryColHeader
)
@onready var _story_segments_vbox: VBoxContainer = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/StorySide/StoryScroll/StorySegmentsVBox
)
@onready var _formula_col_header: Label = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/FormulaSide/FormulaColHeader
)
@onready var _formula_segments_vbox: VBoxContainer = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/FormulaSide/FormulaScroll/FormulaSegmentsVBox
)
@onready var _segment_detail_panel: PanelContainer = (
	$MainVBox/SubViewTabs/ExamplesView/SegmentDetailPanel
)
@onready var _segment_detail_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/ExamplesView/SegmentDetailPanel/SegmentDetailRich
)
@onready var _full_tale_panel: PanelContainer = (
	$MainVBox/SubViewTabs/ExamplesView/FullTalePanel
)
@onready var _full_tale_source_lbl: Label = (
	$MainVBox/SubViewTabs/ExamplesView/FullTalePanel/FullTaleVBox/FullTaleSourceLabel
)
@onready var _full_tale_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/ExamplesView/FullTalePanel/FullTaleVBox/FullTaleRich
)

@onready var _archetypes_header: Label = (
	$MainVBox/SubViewTabs/GuideView/LeftRefScroll/LeftRefVBox/ArchetypesHeader
)
@onready var _archetypes_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/GuideView/LeftRefScroll/LeftRefVBox/ArchetypesRich
)
@onready var _guide_header: Label = (
	$MainVBox/SubViewTabs/GuideView/GuideScroll/GuideVBox/GuideHeader
)
@onready var _guide_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/GuideView/GuideScroll/GuideVBox/GuideRich
)


## Connects sub-tab controls, disables idle processing, and opens Tab 0 (Palette & 31 Functions).
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_sub_buttons = [_palette_sub_btn, _examples_sub_btn, _guide_sub_btn]
	_palette_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(0))
	_examples_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(1))
	_guide_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(2))

	_example_search_edit.text_changed.connect(_on_example_filter_changed)
	_example_search_debounce_timer = Timer.new()
	_example_search_debounce_timer.name = "ExampleSearchDebounceTimer"
	_example_search_debounce_timer.one_shot = true
	_example_search_debounce_timer.wait_time = EXAMPLE_SEARCH_DEBOUNCE_SEC
	_example_search_debounce_timer.timeout.connect(_on_example_search_debounce_timeout)
	add_child(_example_search_debounce_timer)
	_example_category_option.item_selected.connect(_on_example_category_selected)
	_example_option.item_selected.connect(_on_example_selected)
	for opt: OptionButton in [_example_category_option, _example_option]:
		ThemeBuilder.bind_option_tooltip(opt)
	_clone_formula_btn.pressed.connect(_on_clone_formula_pressed)
	_mixed_view_btn.pressed.connect(set_examples_view_mode.bind(MODE_MIXED))
	_segmented_view_btn.pressed.connect(set_examples_view_mode.bind(MODE_SEGMENTED))
	_full_tale_view_btn.pressed.connect(set_examples_view_mode.bind(MODE_FULL_TALE))
	_palette_panel.tale_link_clicked.connect(_on_tale_link_clicked)
	_ensure_back_to_palette_button()
	visibility_changed.connect(_on_visibility_changed)
	Events.language_changed.connect(_on_language_changed)

	_apply_localization()
	_switch_sub_view(0)


## Waits for any in-flight tale load and disconnects global [Events] signals on exit tree.
func _exit_tree() -> void:
	if _full_tales_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_full_tales_task_id)
		_full_tales_task_id = -1
	_full_tales_loading = false
	_full_tales_mutex.lock()
	_pending_full_tales = {}
	_full_tales_mutex.unlock()
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Returns the hosted Tab 0 [ProppPalettePanel] widget.
func get_palette_panel() -> PalettePanelCls:
	return _palette_panel


## Returns true once `res://data/propp_tales_full.json` has been lazy-loaded into memory.
func is_full_tales_loaded() -> bool:
	return _full_tales_loaded


## Returns the number of cached public-domain tales (0 before first Full Tale toggle).
func get_full_tale_count() -> int:
	return _full_tales_cache.size()


## Joins any in-flight background full-tale load and applies results idempotently on main thread.
func wait_for_full_tales_load() -> void:
	if _full_tales_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_full_tales_task_id)
		_full_tales_task_id = -1
	if _full_tales_loading:
		_on_full_tales_loaded()


## Returns the active Worked Examples view mode (`MODE_MIXED`, `MODE_SEGMENTED`, or `MODE_FULL_TALE`).
func get_examples_view_mode() -> int:
	return _examples_view_mode


## Switches Tab 1 between Mixed (`0`), Segmented Analysis (`1`), and Full Tale Text (`2`).
func set_examples_view_mode(mode: int) -> void:
	var clamped: int = clampi(mode, MODE_MIXED, MODE_FULL_TALE)
	_examples_view_mode = clamped
	_full_tale_mode = (clamped == MODE_FULL_TALE)
	_mixed_view_btn.set_pressed_no_signal(clamped == MODE_MIXED)
	_segmented_view_btn.set_pressed_no_signal(clamped == MODE_SEGMENTED)
	_full_tale_view_btn.set_pressed_no_signal(clamped == MODE_FULL_TALE)
	_mixed_panel.visible = (clamped == MODE_MIXED)
	_split_view.visible = (clamped == MODE_SEGMENTED)
	_segment_detail_panel.visible = (clamped == MODE_SEGMENTED)
	_full_tale_panel.visible = (clamped == MODE_FULL_TALE)
	if clamped == MODE_MIXED:
		_ensure_mixed_tales_loaded()
		_render_mixed_tale()
	elif clamped == MODE_FULL_TALE:
		_ensure_full_tales_loaded()
		_render_full_tale()


## Toggles Tab 1 between Segmented Analysis (`false`) and Full Tale Text (`true`).
func set_full_tale_mode(enabled: bool) -> void:
	set_examples_view_mode(MODE_FULL_TALE if enabled else MODE_SEGMENTED)


## Handles centralized desktop shortcuts dispatched from MainController.
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	if action_name == &"find":
		if _sub_view_tabs.current_tab == 0:
			handled = _palette_panel.focus_search()
		elif _sub_view_tabs.current_tab == 1:
			ShortcutHelperCls.focus_search_field(_example_search_edit)
		else:
			handled = false
	elif action_name == &"cancel_or_clear":
		if _sub_view_tabs.current_tab == 0:
			handled = _palette_panel.clear_search()
		elif _example_search_edit.has_focus():
			handled = ShortcutHelperCls.clear_and_blur_search(_example_search_edit)
		else:
			handled = false
	else:
		handled = false
	return handled


## Verifies mandatory scene node references.
func _verify_invariants() -> void:
	assert(_sub_view_tabs != null)
	assert(_palette_panel != null)
	assert(_example_search_edit != null)
	assert(_example_category_option != null)
	assert(_example_count_label != null)
	assert(_example_option != null)
	assert(_genre_note_panel != null)
	assert(_genre_note_label != null)
	assert(_story_segments_vbox != null)
	assert(_formula_segments_vbox != null)
	assert(_mixed_panel != null)
	assert(_mixed_rich != null)
	assert(_full_tale_panel != null)
	assert(_full_tale_rich != null)
	assert(_archetypes_rich != null)
	assert(_guide_rich != null)


## Switches between Palette (`0`), Worked Examples (`1`), and Guide (`2`).
func _switch_sub_view(
	index: int,
	move_focus: bool = true,
	preferred_focus: Control = null
) -> void:
	var clamped: int = clampi(index, 0, _sub_buttons.size() - 1)
	_ensure_sub_view_populated(clamped)
	_sub_view_tabs.current_tab = clamped
	for i: int in range(_sub_buttons.size()):
		_sub_buttons[i].set_pressed_no_signal(i == clamped)
	if move_focus and is_visible_in_tree():
		FocusLifecycleCls.focus_view(_sub_view_tabs.get_tab_control(clamped), preferred_focus)


## Populates sub-view `index` once on first visit so hidden sub-views stay deferred.
func _ensure_sub_view_populated(index: int) -> void:
	if index < 0 or index >= _populated_sub_views.size() or _populated_sub_views[index]:
		return
	_populated_sub_views[index] = true
	match index:
		0:
			if not _palette_panel.is_locale_initialized():
				_palette_panel.refresh_locale()
		1:
			_ensure_mixed_tales_loaded()
			_populate_worked_examples()
		2:
			_populate_archetypes()
			_populate_how_to_write_guide()


## Applies localized EN/RU labels across Propp Lab navigation, headers, and action buttons.
func _apply_localization() -> void:
	_palette_sub_btn.text = Loc.t("subtab_propp_palette")
	_examples_sub_btn.text = Loc.t("subtab_propp_tales")
	_guide_sub_btn.text = Loc.t("subtab_propp_guide")
	_clone_formula_btn.text = Loc.t("clone_formula_btn")
	_mixed_view_btn.text = Loc.t("propp_view_mixed_btn")
	_segmented_view_btn.text = Loc.t("propp_view_segmented_btn")
	_full_tale_view_btn.text = Loc.t("propp_view_full_tale_btn")
	_example_search_edit.placeholder_text = Loc.t("propp_ex_search_ph")
	_populate_example_categories()
	_example_label.text = Loc.t("worked_example_lbl")
	_story_col_header.text = Loc.t("story_col_hdr")
	_formula_col_header.text = Loc.t("formula_col_hdr")
	_archetypes_header.text = Loc.t("archetypes_hdr")
	_guide_header.text = Loc.t("propp_guide_hdr")
	if _back_to_palette_btn != null:
		_back_to_palette_btn.text = Loc.t("propp_back_to_palette_btn")


## Lazy-loads `res://data/propp_tales_mixed.json` once when Tab 1 is first visited.
func _ensure_mixed_tales_loaded() -> void:
	if _mixed_tales_loaded:
		return
	_mixed_tales_loaded = true
	if not FileAccess.file_exists(MIXED_TALES_PATH):
		return
	var raw_txt: String = FileAccess.get_file_as_string(MIXED_TALES_PATH)
	var parsed: Variant = JSON.parse_string(raw_txt)
	if parsed is Dictionary:
		_mixed_tales_cache = parsed


## Renders the active example as interleaved phase-colored beat headers and verbatim tale passages.
func _render_mixed_tale() -> void:
	if _active_example_idx < 0 or _active_example_idx >= _examples.size():
		_mixed_source_lbl.text = ""
		_mixed_rich.text = Loc.t("propp_no_matches")
		return
	var ex: Dictionary = _examples[_active_example_idx]
	var title_key: String = str(ex.get("title", ""))
	var use_ru: bool = (DataStore.language == "ru")
	var src_text: String = _loc_str(ex, "source")
	_mixed_source_lbl.text = src_text
	var parts: Array[String] = []

	var entry_var: Variant = _mixed_tales_cache.get(title_key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		var lang_key: String = "ru" if use_ru else "en"
		var blocks_var: Variant = entry.get(lang_key, entry.get("en"))
		if blocks_var is Array:
			for b_var: Variant in blocks_var:
				if not (b_var is Dictionary):
					continue
				var b: Dictionary = b_var
				var phase: String = str(b.get("phase", "Setup"))
				var hex: String = PalettePanelCls.get_phase_color(phase).to_html(false)
				var header: String = str(b.get("header", "")).replace("[", "[lb]")
				var text: String = str(b.get("text", "")).replace("[", "[lb]")
				parts.append("[color=#%s][b]%s[/b][/color]\n%s" % [hex, header, text])
	if parts.is_empty():
		var segs_var: Variant = ex.get("segments")
		if segs_var is Array:
			for s_var: Variant in segs_var:
				if not (s_var is Dictionary):
					continue
				var seg: Dictionary = s_var
				var raw_tok: String = str(seg.get("formula_token", "")).replace("[", "[lb]")
				var fn_name: String = _loc_str(seg, "function_name").replace("[", "[lb]")
				var story_txt: String = _loc_str(seg, "story_text").replace("[", "[lb]")
				var header: String = "(%s) %s" % [raw_tok, fn_name] if not raw_tok.is_empty() else fn_name
				parts.append("[color=#60A5FA][b]%s[/b][/color]\n%s" % [header, story_txt])
	_mixed_rich.text = "\n\n".join(parts)


## Dispatches a background WorkerThreadPool task to load `res://data/propp_tales_full.json` once.
func _ensure_full_tales_loaded() -> void:
	if _full_tales_loaded or _full_tales_loading:
		return
	_full_tales_loading = true
	_full_tales_task_id = WorkerThreadPool.add_task(func() -> void:
		var parsed_dict: Dictionary = {}
		if FileAccess.file_exists(FULL_TALES_PATH):
			var raw_txt: String = FileAccess.get_file_as_string(FULL_TALES_PATH)
			var parsed: Variant = JSON.parse_string(raw_txt)
			if parsed is Dictionary:
				parsed_dict = parsed
		_full_tales_mutex.lock()
		_pending_full_tales = parsed_dict
		_full_tales_mutex.unlock()
		call_deferred(&"_on_full_tales_loaded")
	)


## Applies background-parsed full tales on the main thread and refreshes Full Tale view if active.
func _on_full_tales_loaded() -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if _full_tales_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_full_tales_task_id)
		_full_tales_task_id = -1
	if not _full_tales_loading:
		return
	_full_tales_mutex.lock()
	var loaded_dict: Dictionary = _pending_full_tales
	_pending_full_tales = {}
	_full_tales_mutex.unlock()
	_full_tales_cache = loaded_dict
	_full_tales_loaded = true
	_full_tales_loading = false
	full_tales_loaded.emit()
	if _full_tale_mode:
		_render_full_tale()


## Renders the localized public-domain full tale text for the active worked example.
func _render_full_tale() -> void:
	if _full_tales_loading:
		_full_tale_source_lbl.text = ""
		_full_tale_rich.text = Loc.t("propp_full_tale_loading")
		return
	if _active_example_idx < 0 or _active_example_idx >= _examples.size():
		_full_tale_source_lbl.text = ""
		_full_tale_rich.text = Loc.t("propp_no_matches")
		return
	var ex: Dictionary = _examples[_active_example_idx]
	var title_key: String = str(ex.get("title", ""))
	var entry_var: Variant = _full_tales_cache.get(title_key)
	if not (entry_var is Dictionary):
		_full_tale_source_lbl.text = ""
		_full_tale_rich.text = Loc.t("propp_full_tale_missing")
		return
	var entry: Dictionary = entry_var
	var use_ru: bool = (DataStore.language == "ru")
	var text_key: String = "ru" if use_ru else "en"
	var src_key: String = "source_ru" if use_ru else "source_en"
	var tale_text: String = str(entry.get(text_key, "")).strip_edges()
	var src_text: String = str(entry.get(src_key, "")).strip_edges()
	if tale_text.is_empty():
		tale_text = str(entry.get("en", "")).strip_edges()
	_full_tale_source_lbl.text = Loc.t("propp_full_tale_source_fmt") % src_text
	_full_tale_rich.text = tale_text


## Populates the worked-examples category filter dropdown preserving selection.
func _populate_example_categories() -> void:
	var prev_cat: String = ""
	if _example_category_option.selected >= 0:
		var meta: Variant = _example_category_option.get_item_metadata(
			_example_category_option.selected
		)
		prev_cat = str(meta) if meta != null else ""
	_example_category_option.clear()
	var items: Array[Array] = [
		["propp_cat_all", ""],
		["propp_cat_appendix", "propp_appendix_iii"],
		["propp_cat_folk", "non_wonder_folk"],
		["propp_cat_modern", "modern"]
	]
	var select_idx: int = 0
	for i: int in range(items.size()):
		var row: Array = items[i]
		var cat_val: String = str(row[1])
		_example_category_option.add_item(Loc.t(str(row[0])), i)
		_example_category_option.set_item_metadata(i, cat_val)
		if cat_val == prev_cat:
			select_idx = i
	_example_category_option.select(select_idx)
	ThemeBuilder.sync_option_tooltip(_example_category_option)


## Caches all worked examples from `propp_data.json` and applies active filters.
func _populate_worked_examples() -> void:
	_all_examples.clear()
	var ex_var: Variant = DataStore.propp_data.get("worked_examples")
	if ex_var is Array:
		for item_var: Variant in ex_var:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				_all_examples.append(d)
	_apply_example_filter()


## Filters `_all_examples` by category metadata and search query, updating dropdown and view.
func _apply_example_filter() -> void:
	if _example_search_debounce_timer != null:
		_example_search_debounce_timer.stop()
	var prev_title: String = ""
	if _active_example_idx >= 0 and _active_example_idx < _examples.size():
		prev_title = str(_examples[_active_example_idx].get("title", ""))

	var query: String = _example_search_edit.text.strip_edges().to_lower()
	var cat_idx: int = _example_category_option.selected
	var cat_filter: String = ""
	if cat_idx >= 0:
		var meta: Variant = _example_category_option.get_item_metadata(cat_idx)
		cat_filter = str(meta) if meta != null else ""

	_example_option.clear()
	_examples.clear()
	var next_idx: int = 0
	for d: Dictionary in _all_examples:
		if not cat_filter.is_empty() and str(d.get("category", "")) != cat_filter:
			continue
		if not query.is_empty() and not _example_matches_query(d, query):
			continue
		var out_idx: int = _examples.size()
		var canon_title: String = str(d.get("title", "Example %d" % (out_idx + 1)))
		_examples.append(d)
		_example_option.add_item(_loc_str(d, "title", canon_title), out_idx)
		if not prev_title.is_empty() and canon_title == prev_title:
			next_idx = out_idx

	_example_count_label.text = "%d / %d" % [_examples.size(), _all_examples.size()]
	if _examples.is_empty():
		_example_option.tooltip_text = ""
		_load_worked_example(-1)
	else:
		_example_option.select(next_idx)
		ThemeBuilder.sync_option_tooltip(_example_option)
		_load_worked_example(next_idx)


## Checks whether a worked example matches the search query across titles, refs, and formulas.
func _example_matches_query(d: Dictionary, query: String) -> bool:
	var hay: String = ("%s %s %s %s %s %s %s %s" % [
		str(d.get("title", "")),
		str(d.get("title_ru", "")),
		str(d.get("source", "")),
		str(d.get("source_ru", "")),
		str(d.get("afanasyev_old", "")),
		str(d.get("afanasyev_new", "")),
		str(d.get("propp_ref", "")),
		str(d.get("formula_string", ""))
	]).to_lower()
	return hay.contains(query)


## Renders the selected worked example in synchronized split view and refreshes full tale panel.
func _load_worked_example(idx: int) -> void:
	var story_focus: Dictionary = FocusLifecycleCls.capture_list_focus(_story_segments_vbox)
	var formula_focus: Dictionary = FocusLifecycleCls.capture_list_focus(_formula_segments_vbox)
	for child: Node in _story_segments_vbox.get_children():
		_story_segments_vbox.remove_child(child)
		child.queue_free()
	for child: Node in _formula_segments_vbox.get_children():
		_formula_segments_vbox.remove_child(child)
		child.queue_free()
	_story_buttons.clear()
	_formula_buttons.clear()
	_active_segments.clear()
	_segment_decoded_texts.clear()

	if idx < 0 or idx >= _examples.size():
		_active_example_idx = -1
		_source_label.text = ""
		_formula_banner_label.text = Loc.t("propp_no_matches")
		_genre_note_panel.visible = false
		_genre_note_label.text = ""
		_segment_detail_rich.text = ""
		_clone_formula_btn.disabled = true
		if _examples_view_mode == MODE_MIXED:
			_render_mixed_tale()
		elif _full_tale_mode:
			_render_full_tale()
		FocusLifecycleCls.restore_list_focus(_story_segments_vbox, story_focus, _example_option)
		FocusLifecycleCls.restore_list_focus(_formula_segments_vbox, formula_focus, _example_option)
		return

	_active_example_idx = idx
	_clone_formula_btn.disabled = false
	var ex: Dictionary = _examples[idx]
	_source_label.text = _loc_str(ex, "source")
	_formula_banner_label.text = Loc.t("formula_prefix_fmt") % str(ex.get("formula_string", ""))
	var genre_note: String = _loc_str(ex, "genre_note").strip_edges()
	_genre_note_panel.visible = not genre_note.is_empty()
	_genre_note_label.text = (
		Loc.t("propp_genre_note_prefix") + genre_note if not genre_note.is_empty() else ""
	)

	var segs_var: Variant = ex.get("segments")
	if segs_var is Array:
		for seg_var: Variant in segs_var:
			if seg_var is Dictionary:
				var seg: Dictionary = seg_var
				_add_segment_row(seg)

	if not _active_segments.is_empty():
		_highlight_segment(0)
	if _examples_view_mode == MODE_MIXED:
		_render_mixed_tale()
	elif _full_tale_mode:
		_render_full_tale()
	FocusLifecycleCls.restore_list_focus(_story_segments_vbox, story_focus, _example_option)
	FocusLifecycleCls.restore_list_focus(_formula_segments_vbox, formula_focus, _example_option)


## Appends one synchronized story + decoded-formula button pair to Split View.
func _add_segment_row(seg: Dictionary) -> void:
	var s_idx: int = _active_segments.size()
	var seg_key: String = str(s_idx)
	_active_segments.append(seg)

	var story_btn: Button = Button.new()
	story_btn.toggle_mode = true
	story_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	story_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_btn.text = "%d. %s" % [s_idx + 1, _loc_str(seg, "story_text")]
	story_btn.pressed.connect(_on_segment_clicked.bind(s_idx))
	FocusLifecycleCls.tag_list_control(story_btn, seg_key, "story")
	_story_segments_vbox.add_child(story_btn)
	_story_buttons.append(story_btn)

	var raw_tok: String = str(seg.get("formula_token", ""))
	var decoded: String = ParserCls.describe_token(
		raw_tok, DataStore.PROPP_SYMBOL_FALLBACK, DataStore.propp_data, DataStore.language
	)
	_segment_decoded_texts.append(decoded)
	var form_btn: Button = Button.new()
	form_btn.toggle_mode = true
	form_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	form_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_btn.text = decoded if not decoded.is_empty() else (
		"[%s]  %s" % [raw_tok, _loc_str(seg, "function_name")]
	)
	form_btn.tooltip_text = raw_tok
	form_btn.pressed.connect(_on_segment_clicked.bind(s_idx))
	FocusLifecycleCls.tag_list_control(form_btn, seg_key, "formula")
	_formula_segments_vbox.add_child(form_btn)
	_formula_buttons.append(form_btn)


## Highlights matching story + formula segments and shows decoded subtype meanings + explanation.
func _highlight_segment(seg_idx: int) -> void:
	if seg_idx < 0 or seg_idx >= _active_segments.size():
		return
	for i: int in range(_story_buttons.size()):
		var active: bool = (i == seg_idx)
		_story_buttons[i].set_pressed_no_signal(active)
		_formula_buttons[i].set_pressed_no_signal(active)
		_story_buttons[i].modulate = HIGHLIGHT_COLOR if active else NORMAL_COLOR
		_formula_buttons[i].modulate = HIGHLIGHT_COLOR if active else NORMAL_COLOR

	var seg: Dictionary = _active_segments[seg_idx]
	var raw_tok: String = str(seg.get("formula_token", ""))
	var decoded: String = (
		_segment_decoded_texts[seg_idx]
		if seg_idx < _segment_decoded_texts.size() else ""
	)
	var lines: Array[String] = [
		"[b][%s] %s[/b]" % [raw_tok, _loc_str(seg, "function_name")]
	]
	if not decoded.is_empty():
		lines.append("[color=#60A5FA]%s[/color]" % decoded)
	lines.append(_loc_str(seg, "explanation"))
	_segment_detail_rich.text = "\n".join(lines)


## Renders the 7 character archetypes inside Tab 2.
func _populate_archetypes() -> void:
	var arch_lines: Array[String] = []
	var arch_var: Variant = DataStore.propp_data.get("archetypes")
	if arch_var is Array:
		for item_var: Variant in arch_var:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				var ex_list: Array[String] = _loc_str_arr(d, "game_examples")
				arch_lines.append("[b]%s[/b]" % _loc_str(d, "name"))
				arch_lines.append(_loc_str(d, "role"))
				if not ex_list.is_empty():
					var ex_fmt: String = Loc.t("examples_prefix_fmt")
					arch_lines.append("[color=#9BA3B0]%s[/color]" % (ex_fmt % ", ".join(ex_list)))
				arch_lines.append("")
	_archetypes_rich.text = "\n".join(arch_lines)


## Renders the step-by-step How to Write guide inside Tab 2.
func _populate_how_to_write_guide() -> void:
	var lines: Array[String] = []
	var guide_var: Variant = DataStore.propp_data.get("how_to_write_guide")
	if guide_var is Array:
		for item_var: Variant in guide_var:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				lines.append("[b]%s[/b]" % (Loc.t("step_fmt") % [
					int(d.get("step", 0)),
					_loc_str(d, "title")
				]))
				lines.append(_loc_str(d, "guidance"))
				for tip: String in _loc_str_arr(d, "tips"):
					lines.append("[color=#9BA3B0]  • %s[/color]" % tip)
				lines.append("")
	_guide_rich.text = "\n".join(lines)


## Returns localized string `<key>_ru` when Russian is active, else `<key>`.
func _loc_str(d: Dictionary, key: String, fallback: String = "") -> String:
	if DataStore.language == "ru":
		var ru_val: String = str(d.get(key + "_ru", "")).strip_edges()
		if not ru_val.is_empty():
			return ru_val
	return str(d.get(key, fallback))


## Returns localized string array `<key>_ru` when Russian is active, else `<key>`.
func _loc_str_arr(d: Dictionary, key: String) -> Array[String]:
	if DataStore.language == "ru":
		var ru_arr: Array[String] = _variant_to_string_array(d.get(key + "_ru"))
		if not ru_arr.is_empty():
			return ru_arr
	return _variant_to_string_array(d.get(key))


## Converts a Variant array into a typed array of strings.
func _variant_to_string_array(arr_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr_var is Array:
		for item: Variant in arr_var:
			out.append(str(item))
	return out


## Handles sub-view navigation clicks.
func _on_sub_tab_pressed(index: int) -> void:
	_switch_sub_view(index)


## Debounces worked examples list rebuilds when search query changes.
func _on_example_filter_changed(_new_text: String) -> void:
	if not _populated_sub_views[1]:
		return
	if _example_search_debounce_timer != null and _example_search_debounce_timer.is_inside_tree():
		_example_search_debounce_timer.start()
	else:
		_apply_example_filter()


## Applies worked-example search filter once the typing debounce elapses.
func _on_example_search_debounce_timeout() -> void:
	if _populated_sub_views[1]:
		_apply_example_filter()


## Refreshes worked examples list when category dropdown changes.
func _on_example_category_selected(_index: int) -> void:
	if _example_search_debounce_timer != null:
		_example_search_debounce_timer.stop()
	if _populated_sub_views[1]:
		_apply_example_filter()


## Loads selected worked example into split view (and full tale panel if active).
func _on_example_selected(index: int) -> void:
	if _example_search_debounce_timer != null:
		_example_search_debounce_timer.stop()
	_load_worked_example(index)


## Highlights the clicked segment pair across both story and formula columns.
func _on_segment_clicked(seg_idx: int) -> void:
	_highlight_segment(seg_idx)


## Creates the compact `← Back` button inside ViewModeRow for returning from a linked tale.
func _ensure_back_to_palette_button() -> void:
	if _back_to_palette_btn != null:
		return
	var row: Node = _mixed_view_btn.get_parent()
	if row == null:
		return
	_back_to_palette_btn = Button.new()
	_back_to_palette_btn.name = "BackToPaletteBtn"
	_back_to_palette_btn.visible = false
	_back_to_palette_btn.text = Loc.t("propp_back_to_palette_btn")
	_back_to_palette_btn.pressed.connect(_on_back_to_palette_pressed)
	row.add_child(_back_to_palette_btn)
	row.move_child(_back_to_palette_btn, 0)


## Opens Worked Examples Full Tale view for `tale_key` clicked inside ProppPalettePanel.
func _on_tale_link_clicked(tale_key: String) -> void:
	var clean_key: String = tale_key.strip_edges()
	if clean_key.is_empty():
		return
	_return_func_sym = _palette_panel.get_selected_symbol()
	_switch_sub_view(1)
	_example_search_edit.text = ""
	if _example_category_option.item_count > 0:
		_example_category_option.select(0)
		ThemeBuilder.sync_option_tooltip(_example_category_option)
	_apply_example_filter()
	var target_idx: int = -1
	var key_low: String = clean_key.to_lower()
	for i: int in range(_examples.size()):
		var ex: Dictionary = _examples[i]
		if str(ex.get("title", "")).strip_edges() == clean_key:
			target_idx = i
			break
		if str(ex.get("afanasyev_new", "")).strip_edges().to_lower() == key_low:
			target_idx = i
			break
	if target_idx == -1:
		for i: int in range(_examples.size()):
			if str(_examples[i].get("title", "")).to_lower().contains(key_low):
				target_idx = i
				break
	if target_idx >= 0:
		_example_option.select(target_idx)
		ThemeBuilder.sync_option_tooltip(_example_option)
		_load_worked_example(target_idx)
	set_full_tale_mode(true)
	if _back_to_palette_btn != null:
		_back_to_palette_btn.visible = true


## Returns to Tab 0 with the previously selected Propp function and keyboard focus restored.
func _on_back_to_palette_pressed() -> void:
	var target_btn: Button = null
	if not _return_func_sym.is_empty():
		_palette_panel.select_symbol_preview(_return_func_sym)
		target_btn = _palette_panel.get_palette_button(_return_func_sym)
	_switch_sub_view(0, false)
	if is_visible_in_tree():
		FocusLifecycleCls.focus_view(_palette_panel, target_btn, false)
	if _back_to_palette_btn != null:
		_back_to_palette_btn.visible = false


## Clones the active worked example formula into Tab 0 [ProppPalettePanel] and switches to Tab 0.
func _on_clone_formula_pressed() -> void:
	if _active_example_idx < 0 or _active_example_idx >= _examples.size():
		return
	var formula_str: String = str(_examples[_active_example_idx].get("formula_string", ""))
	_palette_panel.set_formula(formula_str)
	_switch_sub_view(0)


## Flushes pending localization rebuild when Propp Lab becomes visible.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree() or not _locale_dirty:
		return
	_flush_locale_refresh()


## Re-renders localized UI chrome, palette, and populated sub-views once.
func _flush_locale_refresh() -> void:
	_locale_dirty = false
	_locale_refresh_count += 1
	_apply_localization()
	_palette_panel.refresh_locale()
	if _populated_sub_views[1]:
		_apply_example_filter()
	if _populated_sub_views[2]:
		_populate_archetypes()
		_populate_how_to_write_guide()


## Re-renders localized UI chrome and populated sub-views when language toggles.
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_locale_dirty = true
		return
	_flush_locale_refresh()
