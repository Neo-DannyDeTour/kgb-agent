## Propp Lab tab with 31 Functions, Algebraic Notation, Split-View Examples, and Formula Builder.
class_name ProppLabTab
extends MarginContainer

## Ordered Propp palette symbols exposed as one-click buttons in the Formula Builder.
const PALETTE_SYMBOLS: Array[String] = [
	"α", "β", "γ", "δ", "ε", "ζ", "η", "θ",
	"A", "a", "B", "C", "↑", "D", "E", "F",
	"G", "H", "J", "I", "K", "↓", "Pr", "Rs",
	"o", "L", "M", "N", "Q", "Ex", "T", "U", "W", "X", "§", "->"
]

const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Highlight and neutral tints for selected/unselected segment pairs in Split View.
const HIGHLIGHT_COLOR: Color = Color(0.45, 0.72, 1.0, 1.0)
const NORMAL_COLOR: Color = Color(0.92, 0.94, 0.98, 1.0)

## Sub-view navigation, worked examples, split-view buttons, and parser state.
var _sub_buttons: Array[Button] = []
var _all_examples: Array[Dictionary] = []
var _examples: Array[Dictionary] = []
var _active_example_idx: int = 0
var _story_buttons: Array[Button] = []
var _formula_buttons: Array[Button] = []
var _active_segments: Array[Dictionary] = []
var _last_parse_result: Dictionary = {}
var _selected_palette_sym: String = ""
var _palette_buttons: Dictionary = {}

## Tracks which sub-views (`0..2`) have been populated on demand.
var _populated_sub_views: Array[bool] = [false, false, false]

## Sub-view button for Notation & 31 Functions.
@onready var _notation_sub_btn: Button = $MainVBox/SubNavRow/NotationSubBtn
@onready var _examples_sub_btn: Button = $MainVBox/SubNavRow/ExamplesSubBtn
@onready var _builder_sub_btn: Button = $MainVBox/SubNavRow/BuilderSubBtn
@onready var _sub_view_tabs: TabContainer = $MainVBox/SubViewTabs

## Header label for the Quick Start guide panel.
@onready var _quick_start_header: Label = (
	$MainVBox/SubViewTabs/NotationView/LeftRefScroll/LeftRefVBox
	/QuickStartPanel/QuickStartVBox/QuickStartHeader
)

## RichTextLabel displaying the 3-step Propp Quick Start guide.
@onready var _quick_start_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/NotationView/LeftRefScroll/LeftRefVBox
	/QuickStartPanel/QuickStartVBox/QuickStartRich
)

## Header label for the 7 Propp character archetypes section.
@onready var _archetypes_header: Label = (
	$MainVBox/SubViewTabs/NotationView/LeftRefScroll/LeftRefVBox/ArchetypesHeader
)

## RichTextLabel displaying the 7 Propp character archetypes.
@onready var _archetypes_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/NotationView/LeftRefScroll/LeftRefVBox/ArchetypesRich
)

## Header label for the algebraic notation guide section.
@onready var _notation_header: Label = (
	$MainVBox/SubViewTabs/NotationView/LeftRefScroll/LeftRefVBox/NotationHeader
)

## RichTextLabel displaying the algebraic notation rules.
@onready var _notation_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/NotationView/LeftRefScroll/LeftRefVBox/NotationRich
)

## Search LineEdit filtering the 31 sequential Propp functions.
@onready var _func_search_edit: LineEdit = (
	$MainVBox/SubViewTabs/NotationView/RightFuncsPane/FuncsFilterRow/FuncSearchEdit
)

## Phase filter dropdown for the 31 Propp functions.
@onready var _phase_option: OptionButton = (
	$MainVBox/SubViewTabs/NotationView/RightFuncsPane/FuncsFilterRow/PhaseOption
)

## Container holding filtered function cards.
@onready var _funcs_vbox: VBoxContainer = (
	$MainVBox/SubViewTabs/NotationView/RightFuncsPane/FuncsScroll/FuncsVBox
)

## Search LineEdit filtering worked examples by title, source, reference, or formula.
@onready var _example_search_edit: LineEdit = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesFilterRow/ExampleSearchEdit
)

## Category filter dropdown for worked examples.
@onready var _example_category_option: OptionButton = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesFilterRow/ExampleCategoryOption
)

## Label displaying matched vs total worked examples count.
@onready var _example_count_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesFilterRow/ExampleCountLabel
)

## Dropdown selecting one of the filtered worked examples.
@onready var _example_option: OptionButton = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/ExampleOption
)

## Label before worked example selector dropdown.
@onready var _example_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/ExampleLabel
)

## Label displaying the source attribution of the selected worked example.
@onready var _source_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/SourceLabel
)

## Button copying the active worked example formula into the Formula Builder.
@onready var _clone_formula_btn: Button = (
	$MainVBox/SubViewTabs/ExamplesView/ExamplesTopRow/CloneFormulaBtn
)

## Banner label displaying the complete algebraic formula string for the active example.
@onready var _formula_banner_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/FormulaBannerPanel/FormulaBannerLabel
)

## Collapsible panel displaying genre/morphology contrast notes for non-wonder tales.
@onready var _genre_note_panel: PanelContainer = (
	$MainVBox/SubViewTabs/ExamplesView/GenreNotePanel
)

## Label displaying `genre_note` text inside `_genre_note_panel`.
@onready var _genre_note_label: Label = (
	$MainVBox/SubViewTabs/ExamplesView/GenreNotePanel/GenreNoteLabel
)

## Column header above story text segments in Split View.
@onready var _story_col_header: Label = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/StorySide/StoryColHeader
)

## Left split-view container holding story segment buttons.
@onready var _story_segments_vbox: VBoxContainer = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/StorySide/StoryScroll/StorySegmentsVBox
)

## Column header above formula segments in Split View.
@onready var _formula_col_header: Label = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/FormulaSide/FormulaColHeader
)

## Right split-view container holding formula segment buttons.
@onready var _formula_segments_vbox: VBoxContainer = (
	$MainVBox/SubViewTabs/ExamplesView/SplitView/FormulaSide/FormulaScroll/FormulaSegmentsVBox
)

## Footer RichTextLabel explaining the currently highlighted segment pair.
@onready var _segment_detail_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/ExamplesView/SegmentDetailPanel/SegmentDetailRich
)

## Header label above the Propp writing guide.
@onready var _guide_header: Label = (
	$MainVBox/SubViewTabs/BuilderView/GuideScroll/GuideVBox/GuideHeader
)

## RichTextLabel displaying the step-by-step Propp story writing guide.
@onready var _guide_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/BuilderView/GuideScroll/GuideVBox/GuideRich
)

## Header label above the clickable symbol palette grid.
@onready var _palette_header: Label = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/PaletteHeader
)

## Grid of clickable Propp symbol buttons.
@onready var _symbol_palette_grid: GridContainer = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/PaletteSplitRow/SymbolPaletteGrid
)

## Header/prompt label inside the subtype drawer panel.
@onready var _subtype_header_label: Label = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/PaletteSplitRow
	/SubtypeDrawerPanel/SubtypeDrawerVBox/SubtypeHeaderLabel
)

## Flow container holding clickable subtype variation buttons.
@onready var _subtype_flow: HFlowContainer = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/PaletteSplitRow
	/SubtypeDrawerPanel/SubtypeDrawerVBox/SubtypeScroll/SubtypeFlow
)

## Editable Propp formula input string.
@onready var _formula_edit: LineEdit = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/FormulaInputRow/FormulaEdit
)

## Button clearing the formula input box.
@onready var _clear_formula_btn: Button = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/FormulaInputRow/ClearFormulaBtn
)

## Button routing parsed KGB beats and formula outline to Beat Studio.
@onready var _send_to_studio_btn: Button = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/FormulaInputRow/SendToStudioBtn
)

## Label showing live validation status of the formula string.
@onready var _parse_status_label: Label = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/ParseStatusLabel
)

## RichTextLabel displaying the parsed plain-English outline and suggested KGB beats.
@onready var _outline_rich: RichTextLabel = (
	$MainVBox/SubViewTabs/BuilderView/BuilderPane/OutlineScroll/OutlineRich
)


## Populates Propp data, connects UI handlers, and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_sub_buttons = [_notation_sub_btn, _examples_sub_btn, _builder_sub_btn]
	_notation_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(0))
	_examples_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(1))
	_builder_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(2))

	_func_search_edit.text_changed.connect(_on_func_filter_changed)
	_phase_option.item_selected.connect(_on_phase_selected)
	_example_search_edit.text_changed.connect(_on_example_filter_changed)
	_example_category_option.item_selected.connect(_on_example_category_selected)
	_example_option.item_selected.connect(_on_example_selected)
	for opt: OptionButton in [_phase_option, _example_category_option, _example_option]:
		ThemeBuilder.bind_option_tooltip(opt)
	_clone_formula_btn.pressed.connect(_on_clone_formula_pressed)
	_formula_edit.text_changed.connect(_on_formula_text_changed)
	_clear_formula_btn.pressed.connect(_on_clear_formula_pressed)
	_send_to_studio_btn.pressed.connect(_on_send_to_studio_pressed)

	Events.language_changed.connect(_on_language_changed)

	_apply_localization()
	_switch_sub_view(0)


## Disconnects global [Events] signals on exit tree.
func _exit_tree() -> void:
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Verifies mandatory scene node references.
func _verify_invariants() -> void:
	assert(_sub_view_tabs != null)
	assert(_quick_start_rich != null)
	assert(_archetypes_rich != null)
	assert(_notation_rich != null)
	assert(_funcs_vbox != null)
	assert(_example_search_edit != null)
	assert(_example_category_option != null)
	assert(_example_count_label != null)
	assert(_example_option != null)
	assert(_genre_note_panel != null)
	assert(_genre_note_label != null)
	assert(_story_segments_vbox != null)
	assert(_formula_segments_vbox != null)
	assert(_symbol_palette_grid != null)
	assert(_subtype_header_label != null)
	assert(_subtype_flow != null)
	assert(_formula_edit != null)
	assert(_outline_rich != null)


## Switches between Notation (`0`), Worked Examples (`1`), and Builder (`2`).
func _switch_sub_view(index: int) -> void:
	var clamped: int = clampi(index, 0, _sub_buttons.size() - 1)
	_ensure_sub_view_populated(clamped)
	_sub_view_tabs.current_tab = clamped
	for i: int in range(_sub_buttons.size()):
		_sub_buttons[i].set_pressed_no_signal(i == clamped)

## Populates sub-view `index` once on first visit so hidden sub-views stay unloaded.
func _ensure_sub_view_populated(index: int) -> void:
	if index < 0 or index >= _populated_sub_views.size() or _populated_sub_views[index]:
		return
	_populated_sub_views[index] = true
	match index:
		0:
			_populate_quickstart()
			_populate_archetypes_and_notation()
			_populate_phases()
			_rebuild_functions_list()
		1: _populate_worked_examples()
		2:
			_populate_how_to_write_guide()
			_build_symbol_palette()
			_render_subtype_drawer(_selected_palette_sym)
			_parse_and_render_formula(_formula_edit.text)


## Applies localized EN/RU labels across Propp Lab sub-tabs, headers, and action buttons.
func _apply_localization() -> void:
	_notation_sub_btn.text = Loc.t("subtab_propp_ref")
	_examples_sub_btn.text = Loc.t("subtab_propp_split")
	_builder_sub_btn.text = Loc.t("subtab_propp_builder")
	_clone_formula_btn.text = Loc.t("clone_formula_btn")
	_send_to_studio_btn.text = Loc.t("send_formula_btn")
	_clear_formula_btn.text = Loc.t("clear_btn")
	_func_search_edit.placeholder_text = Loc.t("propp_search_ph")
	_example_search_edit.placeholder_text = Loc.t("propp_ex_search_ph")
	_populate_example_categories()
	_formula_edit.placeholder_text = Loc.t("propp_formula_ph")
	_archetypes_header.text = Loc.t("archetypes_hdr")
	_notation_header.text = Loc.t("notation_hdr")
	_example_label.text = Loc.t("worked_example_lbl")
	_story_col_header.text = Loc.t("story_col_hdr")
	_formula_col_header.text = Loc.t("formula_col_hdr")
	_guide_header.text = Loc.t("propp_guide_hdr")
	_palette_header.text = Loc.t("propp_palette_hdr")
	_quick_start_header.text = Loc.t("propp_quickstart_hdr")


## Renders the localized 3-step Propp Quick Start panel.
func _populate_quickstart() -> void:
	var qs_var: Variant = DataStore.propp_data.get("quick_start")
	if qs_var is Dictionary:
		var qs: Dictionary = qs_var
		var key: String = "ru" if DataStore.language == "ru" else "en"
		var txt: String = str(qs.get(key, qs.get("en", "")))
		_quick_start_rich.text = txt
	else:
		_quick_start_rich.text = ""


## Renders the 7 character archetypes and full algebraic notation guide.
func _populate_archetypes_and_notation() -> void:
	var arch_lines: Array[String] = []
	var arch_var: Variant = DataStore.propp_data.get("archetypes")
	if arch_var is Array:
		var arch_arr: Array = arch_var
		for item_var: Variant in arch_arr:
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

	var note_lines: Array[String] = []
	var note_var: Variant = DataStore.propp_data.get("notation")
	if note_var is Array:
		var note_arr: Array = note_var
		for item_var: Variant in note_arr:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				note_lines.append("[b]%s[/b] — [color=#4D8BFF]%s[/color]" % [
					str(d.get("symbol", "")),
					_loc_str(d, "category")
				])
				note_lines.append(_loc_str(d, "meaning"))
				note_lines.append("[color=#9BA3B0][i]%s[/i][/color]" % _loc_str(d, "example"))
				note_lines.append("")
	_notation_rich.text = "\n".join(note_lines)


## Populates the phase filter dropdown from `propp_data["functions"]` preserving selection.
func _populate_phases() -> void:
	var prev_phase: String = ""
	if _phase_option.selected >= 0:
		prev_phase = str(_phase_option.get_item_metadata(_phase_option.selected))
	_phase_option.clear()
	_phase_option.add_item(Loc.t("all_phases"), 0)
	_phase_option.set_item_metadata(0, "")

	var seen: Dictionary = {}
	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if not (funcs_var is Array):
		return
	var funcs_arr: Array = funcs_var
	var idx: int = 1
	var select_idx: int = 0
	for item_var: Variant in funcs_arr:
		if item_var is Dictionary:
			var fn_item: Dictionary = item_var
			var phase: String = str(fn_item.get("phase", "")).strip_edges()
			if not phase.is_empty() and not seen.has(phase):
				seen[phase] = true
				_phase_option.add_item(_loc_str(fn_item, "phase"), idx)
				_phase_option.set_item_metadata(idx, phase)
				if phase == prev_phase:
					select_idx = idx
				idx += 1
	_phase_option.select(select_idx)
	ThemeBuilder.sync_option_tooltip(_phase_option)

## Filters and renders the sequential 31 Propp functions (+ α).
func _rebuild_functions_list() -> void:
	for child: Node in _funcs_vbox.get_children():
		child.queue_free()

	var query: String = _func_search_edit.text.strip_edges().to_lower()
	var p_idx: int = _phase_option.selected
	var phase_filter: String = ""
	if p_idx >= 0:
		phase_filter = str(_phase_option.get_item_metadata(p_idx))

	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if not (funcs_var is Array):
		return
	var funcs_arr: Array = funcs_var
	for item_var: Variant in funcs_arr:
		if not (item_var is Dictionary):
			continue
		var fn_dict: Dictionary = item_var
		var phase: String = str(fn_dict.get("phase", ""))
		if not phase_filter.is_empty() and phase != phase_filter:
			continue
		if not query.is_empty():
			var hay: String = ("%s %s %s %s %s %s %s %s" % [
				str(fn_dict.get("number", "")),
				str(fn_dict.get("symbol", "")),
				str(fn_dict.get("name", "")),
				str(fn_dict.get("name_ru", "")),
				str(fn_dict.get("description", "")),
				str(fn_dict.get("description_ru", "")),
				str(fn_dict.get("game_example", "")),
				str(fn_dict.get("game_example_ru", ""))
			]).to_lower()
			if not hay.contains(query):
				continue

		_funcs_vbox.add_child(_build_function_card(fn_dict))


## Creates a card PanelContainer for one Propp function dictionary.
func _build_function_card(fn_dict: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	card.add_child(vbox)

	var header: Label = Label.new()
	header.text = "#%d [%s] %s  —  %s" % [
		int(fn_dict.get("number", 0)),
		str(fn_dict.get("symbol", "")),
		_loc_str(fn_dict, "name"),
		_loc_str(fn_dict, "phase")
	]
	header.modulate = Color(0.55, 0.78, 1.0, 1.0)
	vbox.add_child(header)

	var desc: Label = Label.new()
	desc.text = _loc_str(fn_dict, "description")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var subtypes: Array[String] = _loc_str_arr(fn_dict, "subtypes")
	if not subtypes.is_empty():
		var sub_lbl: Label = Label.new()
		sub_lbl.text = Loc.t("subtypes_prefix") + " | ".join(subtypes)
		sub_lbl.modulate = Color(0.75, 0.78, 0.84, 1.0)
		sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(sub_lbl)

	var game_ex: String = _loc_str(fn_dict, "game_example")
	if not game_ex.is_empty():
		var ex_lbl: Label = Label.new()
		ex_lbl.text = Loc.t("game_example_prefix") + game_ex
		ex_lbl.modulate = Color(0.60, 0.85, 0.68, 1.0)
		ex_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(ex_lbl)

	return card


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
		var key: String = str(row[0])
		var cat_val: String = str(row[1])
		_example_category_option.add_item(Loc.t(key), i)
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
		var ex_arr: Array = ex_var
		for item_var: Variant in ex_arr:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				_all_examples.append(d)
	_apply_example_filter()


## Filters `_all_examples` by category metadata and search query, updating dropdown and view.
func _apply_example_filter() -> void:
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
		var item_cat: String = str(d.get("category", ""))
		if not cat_filter.is_empty() and item_cat != cat_filter:
			continue
		if not query.is_empty():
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
			if not hay.contains(query):
				continue
		var out_idx: int = _examples.size()
		var canon_title: String = str(d.get("title", "Example %d" % (out_idx + 1)))
		var title_str: String = _loc_str(d, "title", canon_title)
		_examples.append(d)
		_example_option.add_item(title_str, out_idx)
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

## Renders the selected worked example in synchronized split-view columns.
func _load_worked_example(idx: int) -> void:
	for child: Node in _story_segments_vbox.get_children():
		child.queue_free()
	for child: Node in _formula_segments_vbox.get_children():
		child.queue_free()
	_story_buttons.clear()
	_formula_buttons.clear()
	_active_segments.clear()

	if idx < 0 or idx >= _examples.size():
		_active_example_idx = -1
		_source_label.text = ""
		_formula_banner_label.text = Loc.t("propp_no_matches")
		_genre_note_panel.visible = false
		_genre_note_label.text = ""
		_segment_detail_rich.text = ""
		_clone_formula_btn.disabled = true
		return

	_active_example_idx = idx
	_clone_formula_btn.disabled = false
	var ex: Dictionary = _examples[idx]
	_source_label.text = _loc_str(ex, "source")
	_formula_banner_label.text = Loc.t("formula_prefix_fmt") % str(ex.get("formula_string", ""))
	var genre_note: String = str(ex.get("genre_note", "")).strip_edges()
	if genre_note.is_empty():
		_genre_note_panel.visible = false
		_genre_note_label.text = ""
	else:
		_genre_note_panel.visible = true
		_genre_note_label.text = Loc.t("propp_genre_note_prefix") + genre_note

	var segs_var: Variant = ex.get("segments")
	if not (segs_var is Array):
		return
	var segs_arr: Array = segs_var
	for seg_idx: int in range(segs_arr.size()):
		if not (segs_arr[seg_idx] is Dictionary):
			continue
		var seg: Dictionary = segs_arr[seg_idx]
		var s_idx: int = _active_segments.size()
		_active_segments.append(seg)

		var story_btn: Button = Button.new()
		story_btn.toggle_mode = true
		story_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		story_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		story_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		story_btn.text = "%d. %s" % [s_idx + 1, _loc_str(seg, "story_text")]
		story_btn.pressed.connect(_on_segment_clicked.bind(s_idx))
		_story_segments_vbox.add_child(story_btn)
		_story_buttons.append(story_btn)

		var form_btn: Button = Button.new()
		form_btn.toggle_mode = true
		form_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		form_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		form_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		form_btn.text = "[%s]  %s" % [
			str(seg.get("formula_token", "")),
			_loc_str(seg, "function_name")
		]
		form_btn.pressed.connect(_on_segment_clicked.bind(s_idx))
		_formula_segments_vbox.add_child(form_btn)
		_formula_buttons.append(form_btn)

	if not _active_segments.is_empty():
		_highlight_segment(0)


## Highlights matching story + formula segments on both sides and shows explanation.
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
	_segment_detail_rich.text = "[b][%s] %s[/b]\n%s" % [
		str(seg.get("formula_token", "")),
		_loc_str(seg, "function_name"),
		_loc_str(seg, "explanation")
	]


## Renders the step-by-step How to Write guide from `propp_data.json`.
func _populate_how_to_write_guide() -> void:
	var lines: Array[String] = []
	var guide_var: Variant = DataStore.propp_data.get("how_to_write_guide")
	if guide_var is Array:
		var guide_arr: Array = guide_var
		for item_var: Variant in guide_arr:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				lines.append("[b]%s[/b]" % (Loc.t("step_fmt") % [
					int(d.get("step", 0)),
					_loc_str(d, "title")
				]))
				lines.append(_loc_str(d, "guidance"))
				var tips: Array[String] = _loc_str_arr(d, "tips")
				for tip: String in tips:
					lines.append("[color=#9BA3B0]  • %s[/color]" % tip)
				lines.append("")
	_guide_rich.text = "\n".join(lines)


## Creates clickable Propp symbol buttons inside `_symbol_palette_grid`.
func _build_symbol_palette() -> void:
	for child: Node in _symbol_palette_grid.get_children():
		child.queue_free()
	_palette_buttons.clear()
	for sym: String in PALETTE_SYMBOLS:
		var btn: Button = Button.new()
		btn.custom_minimum_size = Vector2(44, 30)
		btn.toggle_mode = true
		btn.text = sym
		btn.tooltip_text = _lookup_symbol_name(sym)
		btn.pressed.connect(_on_palette_symbol_pressed.bind(sym))
		_symbol_palette_grid.add_child(btn)
		_palette_buttons[sym] = btn
	_refresh_palette_highlights()


## Updates toggle/tint highlight on palette buttons for `_selected_palette_sym`.
func _refresh_palette_highlights() -> void:
	for sym_var: Variant in _palette_buttons.keys():
		var sym: String = str(sym_var)
		var btn_var: Variant = _palette_buttons[sym_var]
		if btn_var is Button:
			var btn: Button = btn_var
			var active: bool = (sym == _selected_palette_sym)
			btn.set_pressed_no_signal(active)
			btn.modulate = HIGHLIGHT_COLOR if active else NORMAL_COLOR


## Looks up a localized human-readable Propp function name for palette display.
func _lookup_symbol_name(sym: String) -> String:
	if sym == "->":
		return Loc.t("seq_separator")
	var fn_dict: Dictionary = _get_function_dict("A" if sym == "a" else sym)
	if sym == "a" and not fn_dict.is_empty() and DataStore.language == "ru":
		var lack_ru: String = str(fn_dict.get("lack_name_ru", "")).strip_edges()
		if not lack_ru.is_empty():
			return "a: %s" % lack_ru
	if sym != "a" and not fn_dict.is_empty():
		return "%s: %s" % [sym, _loc_str(fn_dict, "name")]
	var info_var: Variant = DataStore.PROPP_SYMBOL_FALLBACK.get(sym)
	if info_var is Dictionary:
		var info_dict: Dictionary = info_var
		return "%s: %s" % [sym, str(info_dict.get("name", ""))]
	return sym


## Finds the function dictionary matching `sym` in `propp_data["functions"]`.
func _get_function_dict(sym: String) -> Dictionary:
	var funcs_var: Variant = DataStore.propp_data.get("functions")
	if not (funcs_var is Array):
		return {}
	var funcs_arr: Array = funcs_var
	for item_var: Variant in funcs_arr:
		if item_var is Dictionary:
			var fn_dict: Dictionary = item_var
			if str(fn_dict.get("symbol", "")) == sym:
				return fn_dict
	return {}

## Returns subtype detail dictionaries for `sym` (`"a"` maps to `lack_subtype_details`).
func _get_subtype_details(sym: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var fn_dict: Dictionary = _get_function_dict("A" if sym == "a" else sym)
	var key: String = "lack_subtype_details" if sym == "a" else "subtype_details"
	var list_var: Variant = fn_dict.get(key)
	if list_var is Array:
		var list_arr: Array = list_var
		for item_var: Variant in list_arr:
			if item_var is Dictionary:
				var d: Dictionary = item_var
				out.append(d)
	return out

## Populates the right-hand subtype drawer for `sym` or shows prompt when empty.
func _render_subtype_drawer(sym: String) -> void:
	for child: Node in _subtype_flow.get_children():
		_subtype_flow.remove_child(child)
		child.queue_free()
	if sym.is_empty():
		_subtype_header_label.text = Loc.t("propp_subtypes_prompt")
		return
	var details: Array[Dictionary] = _get_subtype_details(sym)
	if details.size() > 1:
		_subtype_header_label.text = Loc.t("propp_subtypes_drawer_hdr") % sym
		var base_btn: Button = Button.new()
		base_btn.text = Loc.t("propp_insert_base_fmt") % sym
		base_btn.pressed.connect(_on_subtype_token_pressed.bind(sym))
		_subtype_flow.add_child(base_btn)
		var use_ru: bool = (DataStore.language == "ru")
		for d: Dictionary in details:
			var code: String = str(d.get("code", sym))
			var en_txt: String = str(d.get("en", ""))
			var ru_txt: String = str(d.get("ru", ""))
			var desc: String = ru_txt if use_ru and not ru_txt.is_empty() else en_txt
			var full_txt: String = "%s — %s" % [code, desc]
			var shown_desc: String = (
				desc.left(34).strip_edges() + "…" if desc.length() > 36 else desc
			)
			var sub_btn: Button = Button.new()
			sub_btn.text = "%s — %s" % [code, shown_desc]
			sub_btn.tooltip_text = full_txt
			sub_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			sub_btn.pressed.connect(_on_subtype_token_pressed.bind(code))
			_subtype_flow.add_child(sub_btn)
		return
	_subtype_header_label.text = _lookup_symbol_name(sym)
	var fn_dict: Dictionary = _get_function_dict(sym)
	var info_txt: String = (
		_loc_str(fn_dict, "description") if not fn_dict.is_empty() else _lookup_symbol_name(sym)
	)
	var info_lbl: Label = Label.new()
	info_lbl.text = info_txt
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.custom_minimum_size = Vector2(230, 0)
	_subtype_flow.add_child(info_lbl)

## Validates `formula_str` via [ProppFormulaParser.parse] and renders localized outline.
func _parse_and_render_formula(formula_str: String) -> void:
	_last_parse_result = ProppFormulaParser.parse(
		formula_str,
		DataStore.PROPP_SYMBOL_FALLBACK,
		DataStore.propp_data,
		DataStore.language
	)
	var valid: bool = bool(_last_parse_result.get("valid", false))
	var errors: Array[String] = _variant_to_string_array(_last_parse_result.get("errors"))
	var outline: Array[String] = _variant_to_string_array(
		_last_parse_result.get("outline_lines")
	)
	var beats_var: Variant = _last_parse_result.get("suggested_beats")
	var beat_ids: Array[int] = []
	if beats_var is Array:
		var beats_arr: Array = beats_var
		for b_var: Variant in beats_arr:
			beat_ids.append(int(b_var))

	_send_to_studio_btn.disabled = beat_ids.is_empty()

	if not errors.is_empty():
		_parse_status_label.text = Loc.t("warnings_prefix") + " | ".join(errors)
		_parse_status_label.modulate = Color(0.95, 0.65, 0.30, 1.0)
	elif valid:
		_parse_status_label.text = Loc.t("propp_valid_fmt") % [
			outline.size(),
			beat_ids.size()
		]
		_parse_status_label.modulate = Color(0.45, 0.85, 0.55, 1.0)
	else:
		_parse_status_label.text = Loc.t("propp_empty_hint")
		_parse_status_label.modulate = Color(0.65, 0.70, 0.78, 1.0)

	var bb_lines: Array[String] = []
	if not outline.is_empty():
		bb_lines.append("[b]%s[/b]" % Loc.t("propp_outline_hdr"))
		for i: int in range(outline.size()):
			bb_lines.append("%d. %s" % [i + 1, outline[i]])
	if not beat_ids.is_empty():
		bb_lines.append("")
		bb_lines.append("[b]%s[/b]" % Loc.t("propp_mapped_beats_hdr"))
		var beat_tags: Array[String] = []
		for b_id: int in beat_ids:
			beat_tags.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
		bb_lines.append(" • ".join(beat_tags))
	_outline_rich.text = "\n".join(bb_lines)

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

## Appends `token` to the editable formula input and re-parses it.
func _append_formula_token(token: String) -> void:
	var current: String = _formula_edit.text.strip_edges()
	_formula_edit.text = token if current.is_empty() else current + " " + token
	_parse_and_render_formula(_formula_edit.text)

## Converts a Variant array into a typed array of strings.
func _variant_to_string_array(arr_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr_var is Array:
		var arr: Array = arr_var
		for item: Variant in arr:
			out.append(str(item))
	return out

## Handles sub-view navigation clicks.
func _on_sub_tab_pressed(index: int) -> void:
	_switch_sub_view(index)

## Rebuilds the 31 functions list when search text changes.
func _on_func_filter_changed(_new_text: String) -> void:
	_rebuild_functions_list()

## Rebuilds the 31 functions list when phase dropdown changes.
func _on_phase_selected(_index: int) -> void:
	_rebuild_functions_list()

## Refreshes worked examples list when search query changes.
func _on_example_filter_changed(_new_text: String) -> void:
	if _populated_sub_views[1]:
		_apply_example_filter()

## Refreshes worked examples list when category dropdown changes.
func _on_example_category_selected(_index: int) -> void:
	if _populated_sub_views[1]:
		_apply_example_filter()

## Loads selected worked example into the synchronized split view.
func _on_example_selected(index: int) -> void:
	_load_worked_example(index)

## Highlights the clicked segment pair across both story and formula columns.
func _on_segment_clicked(seg_idx: int) -> void:
	_highlight_segment(seg_idx)

## Clones the active worked example's formula into the Formula Builder sub-view.
func _on_clone_formula_pressed() -> void:
	if _active_example_idx < 0 or _active_example_idx >= _examples.size():
		return
	var formula_str: String = str(_examples[_active_example_idx].get("formula_string", ""))
	_switch_sub_view(2)
	_formula_edit.text = formula_str
	_parse_and_render_formula(formula_str)

## Opens subtype drawer for multi-form symbols or inserts single-form symbols immediately.
func _on_palette_symbol_pressed(sym: String) -> void:
	_selected_palette_sym = sym
	_refresh_palette_highlights()
	if _get_subtype_details(sym).size() <= 1:
		_append_formula_token(sym)
	_render_subtype_drawer(sym)

## Inserts a clicked subtype code (or base symbol) from the subtype drawer.
func _on_subtype_token_pressed(token: String) -> void:
	_append_formula_token(token)

## Clears the Formula Builder input string.
func _on_clear_formula_pressed() -> void:
	_formula_edit.text = ""
	_parse_and_render_formula("")

## Re-parses the editable formula live as the user types.
func _on_formula_text_changed(new_text: String) -> void:
	_parse_and_render_formula(new_text)

## Emits parsed KGB beat IDs, outline note, and structured Propp payload to Beat Studio.
func _on_send_to_studio_pressed() -> void:
	var beats_var: Variant = _last_parse_result.get("suggested_beats")
	var beat_ids: Array[int] = []
	if beats_var is Array:
		for b_var: Variant in beats_var:
			beat_ids.append(int(b_var))
	var toks_var: Variant = _last_parse_result.get("tokens")
	var toks: Array = (toks_var as Array).duplicate(true) if toks_var is Array else []
	if beat_ids.is_empty() and toks.is_empty():
		return
	var mv_var: Variant = _last_parse_result.get("moves")
	var ord_var: Variant = _last_parse_result.get("ordered_beats")
	var formula_str: String = _formula_edit.text.strip_edges()
	var outline: Array[String] = _variant_to_string_array(_last_parse_result.get("outline_lines"))
	var note: String = "Propp Formula: %s\nOutline: %s" % [formula_str, " -> ".join(outline)]
	Events.send_formula_to_studio.emit(beat_ids, "propp", note, {
		"formula_string": formula_str, "tokens": toks,
		"moves": (mv_var as Array).duplicate(true) if mv_var is Array else [],
		"ordered_beats": (ord_var as Array).duplicate(true) if ord_var is Array else []
	})

## Re-renders localized UI chrome and already-populated sub-views when language toggles.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	if _populated_sub_views[0]:
		_populate_quickstart()
		_populate_archetypes_and_notation()
		_populate_phases()
		_rebuild_functions_list()
	if _populated_sub_views[1]:
		_apply_example_filter()
	if _populated_sub_views[2]:
		_populate_how_to_write_guide()
		_build_symbol_palette()
		_render_subtype_drawer(_selected_palette_sym)
		_parse_and_render_formula(_formula_edit.text)

	_populate_quickstart()
	_populate_archetypes_and_notation()
	_populate_phases()
	_rebuild_functions_list()
	_apply_example_filter()
	_populate_how_to_write_guide()
	_build_symbol_palette()
	_render_subtype_drawer(_selected_palette_sym)
	_parse_and_render_formula(_formula_edit.text)


## Handles centralized desktop shortcuts dispatched from MainController.
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	if action_name == &"find":
		if _sub_view_tabs.current_tab == 0:
			ShortcutHelperCls.focus_search_field(_func_search_edit)
		elif _sub_view_tabs.current_tab == 1:
			ShortcutHelperCls.focus_search_field(_example_search_edit)
		else:
			handled = false
	elif action_name == &"cancel_or_clear":
		if _func_search_edit.has_focus():
			handled = ShortcutHelperCls.clear_and_blur_search(_func_search_edit)
		elif _example_search_edit.has_focus():
			handled = ShortcutHelperCls.clear_and_blur_search(_example_search_edit)
		else:
			handled = false
	else:
		handled = false
	return handled
