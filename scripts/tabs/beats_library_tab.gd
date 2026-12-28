## 55 Beats Library tab housing Beat Catalog, Multi-Clips, Game Refs, Timeline, and Video Credits.
class_name BeatsLibraryTab
extends MarginContainer

## Centralized URL and local media launcher preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const PacingAnalyticsViewCls = preload("res://scripts/ui/pacing_analytics_view.gd")

## Currently selected beat ID in the 55 Beats Catalog (`1..55`).
var _selected_beat_id: int = 1

## Filtered list of beat dictionaries matching search and category filters.
var _filtered_beats: Array[Dictionary] = []

## Ordered sub-view navigation buttons.
var _sub_buttons: Array[Button] = []

## Clips available for the currently selected beat ID.
var _active_clips: Array[Dictionary] = []

## Active clip index within `_active_clips`.
var _active_clip_idx: int = 0

## Toggle buttons inside `_clip_selector_row`.
var _clip_buttons: Array[Button] = []

## Currently displayed beat ID in the detail panel (`-1` uninitialized, `0` empty state).
var _displayed_beat_id: int = -1

## Precomputed lowercase search text per beat ID.
var _search_index: Dictionary = {}

## One-shot debounce timer (120 ms) batching rapid search input keystrokes.
var _search_debounce_timer: Timer = null

## True when a selected beat clip is waiting for Catalog visibility before loading.
var _pending_clip_load: bool = false

## True after `_ready()` has settled in the parent container so visibility checks are final.
var _initial_ready_settled: bool = false

## True once the Video Sources & Credits sub-view has been populated.
var _sources_populated: bool = false

## Sub-view button for 55 Beats Catalog.
@onready var _catalog_sub_btn: Button = $MainVBox/SubNavRow/CatalogSubBtn

## Sub-view button for Timeline Breakdowns.
@onready var _timeline_sub_btn: Button = $MainVBox/SubNavRow/TimelineSubBtn

## Sub-view button for Pacing Analytics.
@onready var _pacing_sub_btn: Button = $MainVBox/SubNavRow/PacingSubBtn

## Sub-view button for Video Sources & Credits.
@onready var _sources_sub_btn: Button = $MainVBox/SubNavRow/SourcesSubBtn

## Container switching between Catalog, Timeline Breakdowns, and Video Sources.
@onready var _sub_view_tabs: TabContainer = $MainVBox/SubViewTabs

## Search input filtering beats by ID, title, summary, or examples.
@onready var _search_edit: LineEdit = $MainVBox/SubViewTabs/CatalogView/FilterRow/SearchEdit

## Dropdown filtering beats by category.
@onready var _category_option: OptionButton = (
	$MainVBox/SubViewTabs/CatalogView/FilterRow/CategoryOption
)

## EN/RU language toggle button synced with [DataStore].
@onready var _lang_toggle_btn: Button = $MainVBox/SubViewTabs/CatalogView/FilterRow/LangToggleBtn

## Left-hand ItemList of filtered KGB beats.
@onready var _beats_list: ItemList = $MainVBox/SubViewTabs/CatalogView/CatalogSplit/BeatsList

## Header label showing selected beat ID and localized title.
@onready var _beat_title_label: Label = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/HeaderRow/BeatTitleLabel"
)

## Category label next to selected beat title.
@onready var _category_badge_label: Label = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/"
	+ "DetailScroll/DetailVBox/HeaderRow/CategoryBadgeLabel"
)

## Button appending the active beat to Beat Studio.
@onready var _add_to_studio_btn: Button = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/HeaderRow/AddToStudioBtn"
)

## RichTextLabel displaying full beat explanation and examples.
@onready var _summary_rich: RichTextLabel = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/"
	+ "DetailScroll/DetailVBox/SummaryPanel/SummaryRichLabel"
)

## Panel containing analyzed game references for the selected beat.
@onready var _game_refs_panel: PanelContainer = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/GameRefsPanel"
)

## Localized header label inside the Game References panel.
@onready var _game_refs_header: Label = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/"
	+ "DetailScroll/DetailVBox/GameRefsPanel/GameRefsVBox/GameRefsHeader"
)

## Container holding analyzed game reference rows.
@onready var _game_refs_list: VBoxContainer = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/"
	+ "DetailScroll/DetailVBox/GameRefsPanel/GameRefsVBox/GameRefsList"
)

## Panel showing the 14 Backtracking Evolution Rules when Beat #31 is selected.
@onready var _backtracking_panel: PanelContainer = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/BacktrackingPanel"
)

## RichTextLabel listing all 14 backtracking rules for Beat #31.
@onready var _backtracking_rich: RichTextLabel = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/"
	+ "DetailScroll/DetailVBox/BacktrackingPanel/BacktrackingRichLabel"
)

## Multi-clip selector bar above the video player.
@onready var _clip_selector_row: HFlowContainer = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/ClipSelectorRow"
)

## Embedded 1080p60 VideoClipPlayer for beat demonstration clips.
@onready var _video_player: VideoClipPlayer = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/VideoClipPlayer"
)

## Horizontal container holding clickable YouTube reference timestamp buttons.
@onready var _refs_row: HFlowContainer = get_node(
	"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/RefsRow"
)

## Embedded interactive timeline editor for HL2:EP1, HL2:EP2, and custom videos.
@onready var _timeline_editor: BeatTimelineEditor = $MainVBox/SubViewTabs/TimelineView

## Dedicated Pacing Analytics sub-view supporting Valve and Indie modes.
@onready var _pacing_view: PacingAnalyticsViewCls = $MainVBox/SubViewTabs/PacingView

## Title label inside Video Sources & Credits sub-view.
@onready var _sources_title_label: Label = (
	$MainVBox/SubViewTabs/SourcesView/SourcesHeader/SourcesTitle
)

## Label showing total video count in the Video Sources & Credits sub-view.
@onready var _sources_count_label: Label = (
	$MainVBox/SubViewTabs/SourcesView/SourcesHeader/SourcesCountLabel
)

## Container holding video source credit cards.
@onready var _sources_vbox: VBoxContainer = (
	$MainVBox/SubViewTabs/SourcesView/SourcesScroll/SourcesVBox
)


## Connects UI controls, populates beats and video credits, and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_sub_buttons = [_catalog_sub_btn, _timeline_sub_btn, _pacing_sub_btn, _sources_sub_btn]
	_catalog_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(0))
	_timeline_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(1))
	_pacing_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(2))
	_sources_sub_btn.pressed.connect(_on_sub_tab_pressed.bind(3))

	_search_edit.text_changed.connect(_on_filter_changed)
	_category_option.item_selected.connect(_on_category_selected)
	ThemeBuilder.bind_option_tooltip(_category_option)
	_lang_toggle_btn.toggled.connect(_on_lang_toggled)
	_beats_list.item_selected.connect(_on_beat_selected)
	_add_to_studio_btn.pressed.connect(_on_add_to_studio_pressed)
	_video_player.visibility_changed.connect(_on_catalog_visibility_changed)

	Events.language_changed.connect(_on_global_language_changed)
	Events.open_beat_in_library.connect(_on_open_beat_in_library)
	Events.custom_clip_attached.connect(_on_custom_clip_attached)

	_search_debounce_timer = Timer.new()
	_search_debounce_timer.one_shot = true
	_search_debounce_timer.wait_time = 0.12
	_search_debounce_timer.timeout.connect(_on_search_debounce_timeout)
	add_child(_search_debounce_timer)

	_apply_localization()
	_build_search_index()
	_populate_categories()
	_rebuild_beats_list(true)
	_switch_sub_view(0)
	call_deferred(&"_finish_initial_setup")


## Disconnects global [Events] signals on exit tree.
func _exit_tree() -> void:
	if Events.language_changed.is_connected(_on_global_language_changed):
		Events.language_changed.disconnect(_on_global_language_changed)
	if Events.open_beat_in_library.is_connected(_on_open_beat_in_library):
		Events.open_beat_in_library.disconnect(_on_open_beat_in_library)
	if Events.custom_clip_attached.is_connected(_on_custom_clip_attached):
		Events.custom_clip_attached.disconnect(_on_custom_clip_attached)


## Verifies required scene node references.
func _verify_invariants() -> void:
	assert(_sub_view_tabs != null)
	assert(_search_edit != null)
	assert(_category_option != null)
	assert(_beats_list != null)
	assert(_summary_rich != null)
	assert(_game_refs_list != null)
	assert(_clip_selector_row != null)
	assert(_video_player != null)
	assert(_timeline_editor != null)
	assert(_pacing_view != null)
	assert(_sources_vbox != null)


## Switches between Catalog (`0`), Timeline (`1`), Pacing (`2`), and Sources (`3`) sub-views.
func _switch_sub_view(index: int, move_focus: bool = true) -> void:
	var clamped: int = clampi(index, 0, _sub_buttons.size() - 1)
	if clamped == 1:
		_timeline_editor.ensure_initialized()
	elif clamped == 2:
		_pacing_view.ensure_initialized()
	elif clamped == 3 and not _sources_populated:
		_sources_populated = true
		_populate_video_sources()
	_sub_view_tabs.current_tab = clamped
	for i: int in range(_sub_buttons.size()):
		_sub_buttons[i].set_pressed_no_signal(i == clamped)
	if move_focus and is_visible_in_tree():
		FocusLifecycleCls.focus_view(_sub_view_tabs.get_tab_control(clamped))


## Applies localized EN/RU labels across the library UI.
func _apply_localization() -> void:
	_catalog_sub_btn.text = Loc.t("subtab_catalog")
	_timeline_sub_btn.text = Loc.t("subtab_timeline")
	var pacing_lbl: String = Loc.t("subtab_pacing")
	_pacing_sub_btn.text = (
		pacing_lbl if (not pacing_lbl.is_empty() and pacing_lbl != "subtab_pacing")
		else ("Аналитика ритма" if DataStore.language == "ru" else "Pacing Analytics")
	)
	_sources_sub_btn.text = Loc.t("subtab_sources")
	_search_edit.placeholder_text = Loc.t("search_placeholder")
	_add_to_studio_btn.text = Loc.t("add_to_studio_btn")
	_game_refs_header.text = Loc.t("game_refs_hdr")
	_sources_title_label.text = Loc.t("subtab_sources")
	_sync_lang_button()


## Syncs the local EN/RU button state with [DataStore.language].
func _sync_lang_button() -> void:
	var is_ru: bool = (DataStore.language == "ru")
	_lang_toggle_btn.set_pressed_no_signal(is_ru)
	_lang_toggle_btn.text = "%s: %s" % [
		Loc.t("lang_btn_prefix"),
		"RU" if is_ru else "EN"
	]


## Populates category filter dropdown from all 55 beats preserving active filter.
func _populate_categories() -> void:
	var prev_cat: String = ""
	if _category_option.selected >= 0:
		prev_cat = str(_category_option.get_item_metadata(_category_option.selected))
	_category_option.clear()
	_category_option.add_item(Loc.t("all_categories"), 0)
	_category_option.set_item_metadata(0, "")

	var seen: Dictionary = {}
	var cats: Array[String] = []
	for beat: Dictionary in DataStore.get_all_beats():
		var cat: String = str(beat.get("category", "")).strip_edges()
		if not cat.is_empty() and not seen.has(cat):
			seen[cat] = true
			cats.append(cat)
	cats.sort()

	var select_idx: int = 0
	for i: int in range(cats.size()):
		_category_option.add_item(Loc.translate_category(cats[i]), i + 1)
		_category_option.set_item_metadata(i + 1, cats[i])
		if cats[i] == prev_cat:
			select_idx = i + 1
	_category_option.select(select_idx)
	ThemeBuilder.sync_option_tooltip(_category_option)


## Precomputes lowercase searchable text per beat for O(1) lookup during filtering.
func _build_search_index() -> void:
	_search_index.clear()
	for beat: Dictionary in DataStore.get_all_beats():
		var b_id: int = int(beat.get("id", 0))
		_search_index[b_id] = _build_beat_search_text(beat)


## Builds the lowercase searchable haystack string for a single beat dictionary.
func _build_beat_search_text(beat: Dictionary) -> String:
	var hay_parts: Array[String] = [
		str(beat.get("id", "")),
		str(beat.get("title_en", "")),
		str(beat.get("title_ru", "")),
		str(beat.get("summary_en", "")),
		str(beat.get("summary_ru", "")),
		str(beat.get("category", ""))
	]
	for ex_key: String in ["examples_en", "examples_ru"]:
		var arr_var: Variant = beat.get(ex_key)
		if arr_var is Array:
			var arr: Array = arr_var
			for item: Variant in arr:
				hay_parts.append(str(item))
	return " ".join(hay_parts).to_lower()


## Filters and populates the left-hand 55 Beats ItemList.
func _rebuild_beats_list(force_refresh: bool = false) -> void:
	var query: String = _search_edit.text.strip_edges().to_lower()
	var cat_idx: int = _category_option.selected
	var cat_filter: String = ""
	if cat_idx >= 0:
		cat_filter = str(_category_option.get_item_metadata(cat_idx))

	_beats_list.clear()
	_filtered_beats.clear()

	var select_list_idx: int = -1
	for beat: Dictionary in DataStore.get_all_beats():
		var b_cat: String = str(beat.get("category", ""))
		if not cat_filter.is_empty() and b_cat != cat_filter:
			continue
		if not query.is_empty() and not _beat_matches_query(beat, query):
			continue

		var b_id: int = int(beat.get("id", 0))
		var title: String = DataStore.get_beat_title(b_id)
		var clip_count: int = DataStore.get_beat_clip_count(b_id)
		var clip_badge: String = "" if clip_count <= 0 else " [%d MP4]" % clip_count
		_beats_list.add_item("#%02d  %s%s" % [b_id, title, clip_badge])
		_filtered_beats.append(beat)
		if b_id == _selected_beat_id:
			select_list_idx = _filtered_beats.size() - 1

	if not _filtered_beats.is_empty():
		if select_list_idx < 0:
			select_list_idx = 0
		_beats_list.select(select_list_idx)
		_beats_list.ensure_current_is_visible()
		var target_beat: Dictionary = _filtered_beats[select_list_idx]
		var target_id: int = int(target_beat.get("id", 1))
		_selected_beat_id = target_id
		if force_refresh or target_id != _displayed_beat_id:
			_display_beat_details(target_beat, force_refresh)
	else:
		_beat_title_label.text = Loc.t("no_matching_beats")
		_category_badge_label.text = ""
		_category_badge_label.tooltip_text = ""
		_summary_rich.text = Loc.t("adjust_filters_hint")
		_game_refs_panel.visible = false
		_backtracking_panel.visible = false
		if force_refresh or _displayed_beat_id != 0:
			_displayed_beat_id = 0
			_rebuild_clip_selector([])
			_pending_clip_load = false
			_video_player.load_clip("", {"beat_id": 0})


## Returns true if `beat` matches the lowercase search string `query`.
func _beat_matches_query(beat: Dictionary, query: String) -> bool:
	var b_id: int = int(beat.get("id", 0))
	var indexed: Variant = _search_index.get(b_id)
	var combined: String = str(indexed) if indexed is String else _build_beat_search_text(beat)
	return combined.contains(query)


## Displays full EN/RU explanation, examples, game refs, #31 rules, and multi-clips for `beat`.
func _display_beat_details(beat: Dictionary, force_refresh: bool = false) -> void:
	var b_id: int = int(beat.get("id", 1))
	_selected_beat_id = b_id
	if not force_refresh and b_id == _displayed_beat_id:
		return
	_displayed_beat_id = b_id
	var is_ru: bool = (DataStore.language == "ru")
	var title: String = DataStore.get_beat_title(b_id)
	var alt_title: String = str(beat.get("title_en" if is_ru else "title_ru", ""))
	var cat: String = str(beat.get("category", ""))

	_beat_title_label.text = "#%d  %s" % [b_id, title]
	if not alt_title.is_empty() and alt_title != title:
		_beat_title_label.text += "  (%s)" % alt_title
	var translated_cat: String = Loc.translate_category(cat)
	ThemeBuilder.configure_clipped_label(
		_category_badge_label, "[%s]" % translated_cat, translated_cat
	)

	var summary_main: String = str(beat.get("summary_ru" if is_ru else "summary_en", ""))
	var summary_alt: String = str(beat.get("summary_en" if is_ru else "summary_ru", ""))
	var ex_key: String = "examples_ru" if is_ru else "examples_en"
	var ex_var: Variant = beat.get(ex_key)
	var bb_lines: Array[String] = []
	bb_lines.append("[b]%s:[/b] %s" % [Loc.t("design_role_hdr"), summary_main])
	if not summary_alt.is_empty():
		bb_lines.append("")
		bb_lines.append("[color=#9BA3B0][i]%s[/i][/color]" % summary_alt)
	if ex_var is Array:
		var ex_arr: Array = ex_var
		if not ex_arr.is_empty():
			bb_lines.append("")
			bb_lines.append("[b]%s:[/b]" % Loc.t("examples_hdr"))
			for item: Variant in ex_arr:
				bb_lines.append("• %s" % str(item))
	_summary_rich.text = "\n".join(bb_lines)

	_rebuild_game_references(beat, is_ru)

	if b_id == 31:
		_backtracking_panel.visible = true
		var bt_lines: Array[String] = ["[b]%s[/b]" % Loc.t("backtracking_drawer_title")]
		var opts: Array[String] = DataStore.get_backtracking_options()
		for i: int in range(opts.size()):
			bt_lines.append("%d. %s" % [i + 1, opts[i]])
		_backtracking_rich.text = "\n".join(bt_lines)
	else:
		_backtracking_panel.visible = false

	_rebuild_video_ref_buttons(beat)
	_video_player.set_allow_custom_drop(true, b_id)

	var clips: Array[Dictionary] = DataStore.get_beat_clips(b_id)
	_rebuild_clip_selector(clips)
	if clips.is_empty():
		_pending_clip_load = false
		_video_player.load_clip("", {"beat_id": b_id})
	else:
		_select_clip_index(0)


## Renders analyzed multi-game references (`game_references` array) for the selected beat.
func _rebuild_game_references(beat: Dictionary, is_ru: bool) -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_game_refs_list)
	for child: Node in _game_refs_list.get_children():
		_game_refs_list.remove_child(child)
		child.queue_free()

	var refs_var: Variant = beat.get("game_references")
	if not (refs_var is Array):
		_game_refs_panel.visible = false
		FocusLifecycleCls.restore_list_focus(_game_refs_list, focus_state, _beats_list)
		return
	var refs_arr: Array = refs_var
	if refs_arr.is_empty():
		_game_refs_panel.visible = false
		FocusLifecycleCls.restore_list_focus(_game_refs_list, focus_state, _beats_list)
		return

	_game_refs_panel.visible = true
	for ref_idx: int in range(refs_arr.size()):
		var item_var: Variant = refs_arr[ref_idx]
		if not (item_var is Dictionary):
			continue
		var ref_d: Dictionary = item_var
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 8)

		var game_name: String = str(ref_d.get("game", "Game"))
		var ts: String = str(ref_d.get("timestamp", ""))
		var note: String = str(ref_d.get("note_ru" if is_ru else "note_en", ""))
		if note.is_empty():
			note = str(ref_d.get("note_en", ""))

		var lbl: Label = Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "• %s [%s]: %s" % [game_name, ts, note]
		row.add_child(lbl)

		var url_str: String = str(ref_d.get("url", "")).strip_edges()
		if SafeLauncherCls.is_valid_web_url(url_str):
			var btn: Button = Button.new()
			btn.text = Loc.t("open_yt_btn")
			btn.tooltip_text = url_str
			btn.pressed.connect(func() -> void: SafeLauncherCls.open_web_url(url_str))
			FocusLifecycleCls.tag_list_control(btn, "%d:%s" % [ref_idx, url_str], "open")
			row.add_child(btn)

		_game_refs_list.add_child(row)
	FocusLifecycleCls.restore_list_focus(_game_refs_list, focus_state, _beats_list)


## Builds multi-clip selector buttons (`Clip 1 (Game A) | Clip 2 (Game B) ...`).
func _rebuild_clip_selector(clips: Array[Dictionary]) -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_clip_selector_row)
	for child: Node in _clip_selector_row.get_children():
		_clip_selector_row.remove_child(child)
		child.queue_free()
	_clip_buttons.clear()
	_active_clips = clips.duplicate(true)
	_active_clip_idx = 0
	_clip_selector_row.visible = not _active_clips.is_empty()

	for i: int in range(_active_clips.size()):
		var clip_d: Dictionary = _active_clips[i]
		var tag: String = str(clip_d.get(
			"source_game",
			clip_d.get("game", clip_d.get("source_author", ""))
		))
		if bool(clip_d.get("is_custom", false)):
			tag = Loc.t("custom_tag")
		elif tag.is_empty():
			tag = str(clip_d.get("source_title", ""))
		var btn: Button = Button.new()
		btn.toggle_mode = true
		btn.text = "%s %d%s" % [
			Loc.t("clip_prefix"),
			i + 1,
			"" if tag.is_empty() else " (%s)" % tag
		]
		var idx_copy: int = i
		btn.pressed.connect(func() -> void: _select_clip_index(idx_copy))
		var clip_key: String = str(clip_d.get("clip_path", "")).strip_edges()
		if clip_key.is_empty():
			clip_key = str(clip_d.get("source_url", "")).strip_edges()
		if clip_key.is_empty():
			clip_key = str(i)
		FocusLifecycleCls.tag_list_control(btn, clip_key, "select")
		_clip_selector_row.add_child(btn)
		_clip_buttons.append(btn)
	FocusLifecycleCls.restore_list_focus(_clip_selector_row, focus_state, _beats_list)


## Returns true when BeatsLibraryTab and its Catalog video player are visible in the tree.
func _is_catalog_visible() -> bool:
	return _initial_ready_settled and _video_player.is_visible_in_tree()


## Loads clip at `clip_idx` from `_active_clips` into [VideoClipPlayer], deferring while hidden.
func _select_clip_index(clip_idx: int) -> void:
	if clip_idx < 0 or clip_idx >= _active_clips.size():
		return
	_active_clip_idx = clip_idx
	for i: int in range(_clip_buttons.size()):
		_clip_buttons[i].set_pressed_no_signal(i == clip_idx)
	if not _is_catalog_visible():
		_pending_clip_load = true
		return
	_pending_clip_load = false
	var meta: Dictionary = _active_clips[clip_idx].duplicate(true)
	meta["beat_id"] = _selected_beat_id
	meta["loop"] = true
	meta["autoplay"] = true
	_video_player.load_clip(str(meta.get("clip_path", "")), meta)


## Marks initial container visibility as settled and loads any deferred clip if visible.
func _finish_initial_setup() -> void:
	_initial_ready_settled = true
	_flush_pending_clip_load()


## Loads any deferred clip once the Catalog sub-view becomes visible.
func _flush_pending_clip_load() -> void:
	if _pending_clip_load and _is_catalog_visible():
		_select_clip_index(_active_clip_idx)


## Triggers deferred clip load when the Catalog video player becomes visible.
func _on_catalog_visibility_changed() -> void:
	if _video_player.is_visible_in_tree():
		_initial_ready_settled = true
		_flush_pending_clip_load()


## Populates clickable YouTube reference timestamp buttons below the video player.
func _rebuild_video_ref_buttons(beat: Dictionary) -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_refs_row)
	for child: Node in _refs_row.get_children():
		_refs_row.remove_child(child)
		child.queue_free()
	var refs_var: Variant = beat.get("video_refs")
	if not (refs_var is Array):
		FocusLifecycleCls.restore_list_focus(_refs_row, focus_state, _beats_list)
		return
	var refs_arr: Array = refs_var
	if refs_arr.is_empty():
		FocusLifecycleCls.restore_list_focus(_refs_row, focus_state, _beats_list)
		return
	var lbl: Label = Label.new()
	lbl.text = Loc.t("yt_refs_lbl")
	_refs_row.add_child(lbl)
	for i: int in range(mini(refs_arr.size(), 4)):
		var url_str: String = str(refs_arr[i]).strip_edges()
		var btn: Button = Button.new()
		btn.text = "%s #%d" % [Loc.t("open_yt_btn"), i + 1]
		btn.disabled = not SafeLauncherCls.is_valid_web_url(url_str)
		btn.tooltip_text = url_str
		btn.pressed.connect(func() -> void: SafeLauncherCls.open_web_url(url_str))
		var ref_key: String = url_str if not url_str.is_empty() else str(i)
		FocusLifecycleCls.tag_list_control(btn, ref_key, "open")
		_refs_row.add_child(btn)
	FocusLifecycleCls.restore_list_focus(_refs_row, focus_state, _beats_list)


## Populates the Video Sources & Credits table from [DataStore.video_sources].
func _populate_video_sources() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_sources_vbox)
	for child: Node in _sources_vbox.get_children():
		_sources_vbox.remove_child(child)
		child.queue_free()
	var videos_var: Variant = DataStore.video_sources.get("videos")
	if not (videos_var is Array):
		_sources_count_label.text = Loc.t("videos_count_fmt") % 0
		FocusLifecycleCls.restore_list_focus(_sources_vbox, focus_state, _sources_sub_btn)
		return
	var videos_arr: Array = videos_var
	_sources_count_label.text = Loc.t("videos_count_fmt") % videos_arr.size()

	for src_idx: int in range(videos_arr.size()):
		var item_var: Variant = videos_arr[src_idx]
		if not (item_var is Dictionary):
			continue
		var v: Dictionary = item_var
		var card: PanelContainer = PanelContainer.new()
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 10)
		card.add_child(row)

		var info_box: VBoxContainer = VBoxContainer.new()
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_box)

		var title_lbl: Label = Label.new()
		title_lbl.text = str(v.get("title", Loc.t("untitled_video")))
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_box.add_child(title_lbl)

		var author: String = str(v.get("author", v.get("channel", Loc.t("unknown_author"))))
		var dur: int = int(v.get("duration_sec", 0))
		var status: String = str(v.get("status", "unknown"))
		var beats_text: String = _format_beat_list(v.get("used_in_beats"))
		var meta_lbl: Label = Label.new()
		meta_lbl.text = Loc.t("video_meta_fmt") % [
			author,
			dur,
			status,
			beats_text
		]
		meta_lbl.modulate = Color(0.65, 0.70, 0.78, 1.0)
		meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_box.add_child(meta_lbl)

		var url_str: String = str(v.get("url", "")).strip_edges()
		var open_btn: Button = Button.new()
		open_btn.text = Loc.t("open_yt_btn")
		open_btn.disabled = not SafeLauncherCls.is_valid_web_url(url_str)
		open_btn.tooltip_text = url_str
		open_btn.pressed.connect(func() -> void: SafeLauncherCls.open_web_url(url_str))
		var src_key: String = str(v.get("id", "")).strip_edges()
		if src_key.is_empty():
			src_key = url_str if not url_str.is_empty() else str(src_idx)
		FocusLifecycleCls.tag_list_control(open_btn, src_key, "open")
		row.add_child(open_btn)

		_sources_vbox.add_child(card)
	FocusLifecycleCls.restore_list_focus(_sources_vbox, focus_state, _sources_sub_btn)


## Formats an array of beat IDs as a concise comma-separated tag list.
func _format_beat_list(beats_var: Variant) -> String:
	if not (beats_var is Array):
		return Loc.t("general_tag")
	var arr: Array = beats_var
	if arr.is_empty():
		return Loc.t("general_tag")
	var parts: Array[String] = []
	for item: Variant in arr:
		parts.append("#%d" % int(item))
	return ", ".join(parts)


## Handles sub-view navigation button clicks.
func _on_sub_tab_pressed(index: int) -> void:
	_switch_sub_view(index)


## Debounces filtered beat list rebuilds when search text changes.
func _on_filter_changed(_new_text: String) -> void:
	if _search_debounce_timer != null and _search_debounce_timer.is_inside_tree():
		_search_debounce_timer.start()
	else:
		_rebuild_beats_list()


## Rebuilds the filtered beat list once search input debounce elapses.
func _on_search_debounce_timeout() -> void:
	_rebuild_beats_list()


## Rebuilds filtered beat list when category dropdown changes.
func _on_category_selected(_index: int) -> void:
	if _search_debounce_timer != null:
		_search_debounce_timer.stop()
	_rebuild_beats_list()


## Toggles global EN/RU language from the catalog toolbar.
func _on_lang_toggled(pressed: bool) -> void:
	DataStore.set_language("ru" if pressed else "en")


## Updates detail panel when user selects a beat in the ItemList.
func _on_beat_selected(index: int) -> void:
	if index >= 0 and index < _filtered_beats.size():
		_display_beat_details(_filtered_beats[index])


## Sends the selected beat ID to Beat Studio.
func _on_add_to_studio_pressed() -> void:
	Events.add_beat_to_studio.emit(_selected_beat_id)


## Syncs catalog UI and translations when global language changes.
func _on_global_language_changed(_lang_code: String) -> void:
	if _search_debounce_timer != null:
		_search_debounce_timer.stop()
	_apply_localization()
	_populate_categories()
	_rebuild_beats_list(true)
	if _sources_populated:
		_populate_video_sources()


## Opens Catalog sub-view and selects `beat_id` when requested from another tab.
func _on_open_beat_in_library(beat_id: int) -> void:
	if _search_debounce_timer != null:
		_search_debounce_timer.stop()
	_selected_beat_id = clampi(beat_id, 1, 55)
	_switch_sub_view(0)
	_search_edit.text = ""
	_category_option.select(0)
	ThemeBuilder.sync_option_tooltip(_category_option)
	_rebuild_beats_list()


## Reloads beat clips and list badges when a custom clip is attached or cleared.
func _on_custom_clip_attached(beat_id: int, _clip_path: String) -> void:
	if _search_debounce_timer != null:
		_search_debounce_timer.stop()
	for i: int in range(_filtered_beats.size()):
		if int(_filtered_beats[i].get("id", 0)) == beat_id:
			var title: String = DataStore.get_beat_title(beat_id)
			var clip_count: int = DataStore.get_beat_clip_count(beat_id)
			var badge: String = "" if clip_count <= 0 else " [%d MP4]" % clip_count
			_beats_list.set_item_text(i, "#%02d  %s%s" % [beat_id, title, badge])
			break
	if beat_id == _selected_beat_id:
		var clips: Array[Dictionary] = DataStore.get_beat_clips(beat_id)
		_rebuild_clip_selector(clips)
		if not clips.is_empty():
			_select_clip_index(0)


## Handles centralized desktop shortcuts dispatched from MainController.
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = false
	if action_name == &"find":
		if _sub_view_tabs.current_tab != 0:
			_switch_sub_view(0, false)
		ShortcutHelperCls.focus_search_field(_search_edit)
		handled = true
	elif action_name == &"cancel_or_clear":
		handled = ShortcutHelperCls.clear_and_blur_search(_search_edit)
	elif _sub_view_tabs.current_tab == 1 and _timeline_editor != null:
		handled = _timeline_editor.handle_shortcut_action(action_name)
	return handled
