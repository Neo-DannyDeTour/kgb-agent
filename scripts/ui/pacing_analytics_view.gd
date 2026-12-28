## Dedicated Pacing Analytics view supporting Valve 40s cadence and Indie chapter beat-set modes.
class_name PacingAnalyticsView
extends VBoxContainer

## Special source ID representing the currently active narrative project.
const ACTIVE_PROJECT_ID: String = "__active_project__"

## Framework mode identifiers.
const MODE_VALVE: String = "valve"
const MODE_INDIE: String = "indie"

## Target seconds per beat for Valve-style cadence badge.
const VALVE_TARGET_SEC: float = 40.0

## Semantic colors for badges and pills.
const COLOR_MUTED: Color = Color(0.62, 0.66, 0.72, 1.0)
const COLOR_NEW_BG: Color = Color(0.08, 0.28, 0.28, 0.95)
const COLOR_NEW_FG: Color = Color(0.32, 0.92, 0.84, 1.0)
const COLOR_EVOLVED_BG: Color = Color(0.26, 0.18, 0.08, 0.95)
const COLOR_EVOLVED_FG: Color = Color(0.98, 0.74, 0.28, 1.0)
const COLOR_CORE_BG: Color = Color(0.14, 0.20, 0.34, 0.95)
const COLOR_CORE_FG: Color = Color(0.76, 0.86, 1.0, 1.0)
const COLOR_OK: Color = Color(0.35, 0.86, 0.56, 1.0)
const COLOR_WARN: Color = Color(0.96, 0.68, 0.16, 1.0)
const COLOR_ERR: Color = Color(0.95, 0.34, 0.34, 1.0)

## Preloads for acyclic helpers.
const PacingAnalyticsCls = preload("res://scripts/data/pacing_analytics.gd")
const BeatTimelineEditorCls = preload("res://scripts/ui/beat_timeline_editor.gd")

const VALVE_PATH: String = "ContentScroll/ContentVBox/ValveContent/"
const INDIE_PATH: String = "ContentScroll/ContentVBox/IndieContent/"

var _initialized: bool = false
var _selected_source_id: String = ""
var _framework_mode: String = MODE_VALVE
var _active_source_dict: Dictionary = {}

@onready var _source_label: Label = $ControlsRow/SourceLabel
@onready var _source_option: OptionButton = $ControlsRow/SourceOption
@onready var _valve_mode_btn: Button = $ControlsRow/ValveModeBtn
@onready var _indie_mode_btn: Button = $ControlsRow/IndieModeBtn
@onready var _refresh_btn: Button = $ControlsRow/RefreshBtn
@onready var _empty_label: Label = $ContentScroll/ContentVBox/EmptyStateLabel

@onready var _valve_content: VBoxContainer = get_node(
	"ContentScroll/ContentVBox/ValveContent"
)
@onready var _valve_kpi_row: HFlowContainer = get_node(VALVE_PATH + "ValveKpiRow")
@onready var _valve_freq_header: Label = get_node(
	VALVE_PATH + "ValveFreqPanel/ValveFreqVBox/ValveFreqHeader"
)
@onready var _valve_freq_list: VBoxContainer = get_node(
	VALVE_PATH + "ValveFreqPanel/ValveFreqVBox/ValveFreqList"
)
@onready var _valve_acts_panel: PanelContainer = get_node(VALVE_PATH + "ValveActsPanel")
@onready var _valve_acts_header: Label = get_node(
	VALVE_PATH + "ValveActsPanel/ValveActsVBox/ValveActsHeader"
)
@onready var _valve_acts_row: HFlowContainer = get_node(
	VALVE_PATH + "ValveActsPanel/ValveActsVBox/ValveActsRow"
)
@onready var _valve_branch_panel: PanelContainer = get_node(VALVE_PATH + "ValveBranchPanel")
@onready var _valve_branch_header: Label = get_node(
	VALVE_PATH + "ValveBranchPanel/ValveBranchVBox/ValveBranchHeader"
)
@onready var _valve_branch_row: HFlowContainer = get_node(
	VALVE_PATH + "ValveBranchPanel/ValveBranchVBox/ValveBranchRow"
)

@onready var _indie_content: VBoxContainer = get_node(
	"ContentScroll/ContentVBox/IndieContent"
)
@onready var _indie_banner_label: Label = get_node(
	INDIE_PATH + "IndieBannerPanel/IndieBannerLabel"
)
@onready var _indie_kpi_row: HFlowContainer = get_node(INDIE_PATH + "IndieKpiRow")
@onready var _indie_chapters_list: VBoxContainer = get_node(INDIE_PATH + "IndieChaptersList")
@onready var _indie_matrix_header: Label = get_node(
	INDIE_PATH + "IndieMatrixPanel/IndieMatrixVBox/IndieMatrixHeader"
)
@onready var _indie_matrix_grid: GridContainer = get_node(
	INDIE_PATH + "IndieMatrixPanel/IndieMatrixVBox/IndieMatrixScroll/IndieMatrixGrid"
)


## Connects signals and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_source_option.item_selected.connect(_on_source_selected)
	ThemeBuilder.bind_option_tooltip(_source_option)
	_valve_mode_btn.pressed.connect(_on_mode_btn_pressed.bind(MODE_VALVE))
	_indie_mode_btn.pressed.connect(_on_mode_btn_pressed.bind(MODE_INDIE))
	_refresh_btn.pressed.connect(_on_refresh_pressed)
	Events.language_changed.connect(_on_language_changed)
	Events.project_opened.connect(_on_project_event)
	Events.project_saved.connect(_on_project_event)
	Events.project_structure_changed.connect(_on_project_structure_changed)
	_apply_localization()


## Disconnects global event listeners on exit.
func _exit_tree() -> void:
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	if Events.project_opened.is_connected(_on_project_event):
		Events.project_opened.disconnect(_on_project_event)
	if Events.project_saved.is_connected(_on_project_event):
		Events.project_saved.disconnect(_on_project_event)
	if Events.project_structure_changed.is_connected(_on_project_structure_changed):
		Events.project_structure_changed.disconnect(_on_project_structure_changed)


## Populates source picker and renders analytics once when the sub-view is first opened.
func ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	refresh_sources()


## Reloads the source dropdown (Active Project + all breakdowns) and preserves selection.
func refresh_sources(prefer_id: String = "") -> void:
	var target: String = prefer_id if not prefer_id.is_empty() else _selected_source_id
	_source_option.clear()
	_source_option.add_item(_tr("pacing_active_project", "Active Project", "Активный проект"), 0)
	_source_option.set_item_metadata(0, ACTIVE_PROJECT_ID)

	var ids: Array[String] = DataStore.list_breakdowns()
	var select_idx: int = 0
	for i: int in range(ids.size()):
		var vid_id: String = ids[i]
		var bd: Dictionary = DataStore.load_breakdown(vid_id)
		var display_name: String = BeatTimelineEditorCls.format_breakdown_display_name(vid_id, bd)
		var item_idx: int = i + 1
		_source_option.add_item(display_name, item_idx)
		_source_option.set_item_metadata(item_idx, vid_id)
		if vid_id == target:
			select_idx = item_idx

	if target.is_empty():
		if DataStore.active_project_id.is_empty() and ids.has("hl2_ep2"):
			for i: int in range(_source_option.item_count):
				if str(_source_option.get_item_metadata(i)) == "hl2_ep2":
					select_idx = i
					break
		else:
			select_idx = 0

	_source_option.select(select_idx)
	ThemeBuilder.sync_option_tooltip(_source_option)
	_load_source(str(_source_option.get_item_metadata(select_idx)), true)


## Programmatically selects a source by ID (`__active_project__` or breakdown video_id).
func select_source(source_id: String) -> void:
	if not _initialized:
		ensure_initialized()
	for i: int in range(_source_option.item_count):
		if str(_source_option.get_item_metadata(i)) == source_id:
			_source_option.select(i)
			ThemeBuilder.sync_option_tooltip(_source_option)
			_load_source(source_id, true)
			return
	_load_source(source_id, true)


## Switches between `"valve"` and `"indie"` analysis modes and re-renders.
func set_framework_mode(mode: String) -> void:
	_framework_mode = MODE_INDIE if mode == MODE_INDIE else MODE_VALVE
	_sync_mode_buttons()
	_render_active_view()


## Returns the current framework mode (`"valve"` or `"indie"`).
func get_framework_mode() -> String:
	return _framework_mode


## Returns the currently selected source ID.
func get_selected_source_id() -> String:
	return _selected_source_id


## Resolves localized text with local EN/RU fallback for pending keys.
static func _tr(key: String, fallback_en: String, fallback_ru: String = "") -> String:
	var val: String = Loc.t(key)
	if not val.is_empty() and val != key:
		return val
	if DataStore.language == "ru" and not fallback_ru.is_empty():
		return fallback_ru
	return fallback_en


func _apply_localization() -> void:
	_source_label.text = _tr("pacing_source_lbl", "Source:", "Источник:")
	_valve_mode_btn.text = _tr("pacing_mode_valve", "Valve 40s Cadence", "Ритм Valve 40с")
	_indie_mode_btn.text = _tr(
		"pacing_mode_indie", "Indie Chapter Beat-Set (3-5/Ch)", "Инди-набор битов (3-5/глава)"
	)
	_refresh_btn.text = _tr("pacing_refresh_btn", "Refresh", "Обновить")
	_valve_freq_header.text = _tr(
		"pacing_freq_hdr", "Beat Frequency (All Sorted)", "Частота битов (все)"
	)
	_valve_acts_header.text = _tr(
		"pacing_acts_hdr", "Per-Act Distribution", "Распределение по актам"
	)
	_valve_branch_header.text = Loc.t("pacing_branching_title")
	_indie_banner_label.text = _tr(
		"pacing_indie_banner",
		"Indie pacing groups 3-5 signature beats per chapter, evolving the initial formula "
		+ "across chapters rather than enforcing a 40s timer.",
		"Инди-ритм опирается на 3-5 ключевых битов в главе, развивая исходную формулу "
		+ "от главы к главе вместо таймера 40с."
	)
	_indie_matrix_header.text = _tr(
		"pacing_indie_matrix_hdr",
		"Cross-Chapter Beat Evolution Matrix",
		"Матрица эволюции битов по главам"
	)
	if _source_option.item_count > 0:
		_source_option.set_item_text(
			0, _tr("pacing_active_project", "Active Project", "Активный проект")
		)
		for i: int in range(1, _source_option.item_count):
			var vid_id: String = str(_source_option.get_item_metadata(i))
			var bd: Dictionary = DataStore.load_breakdown(vid_id)
			_source_option.set_item_text(
				i, BeatTimelineEditorCls.format_breakdown_display_name(vid_id, bd)
			)
		ThemeBuilder.sync_option_tooltip(_source_option)


func _load_source(source_id: String, auto_pick_mode: bool) -> void:
	_selected_source_id = source_id
	if source_id == ACTIVE_PROJECT_ID:
		if DataStore.active_project_id.is_empty():
			_active_source_dict = {}
		else:
			_active_source_dict = DataStore.load_project(DataStore.active_project_id)
	else:
		_active_source_dict = DataStore.load_breakdown(source_id)

	if auto_pick_mode:
		var fw_tag: String = str(_active_source_dict.get("pacing_framework", "")).strip_edges()
		if fw_tag == "indie_chapter_set" or source_id == "journey":
			_framework_mode = MODE_INDIE
		else:
			_framework_mode = MODE_VALVE
	_sync_mode_buttons()
	_render_active_view()


func _sync_mode_buttons() -> void:
	_valve_mode_btn.set_pressed_no_signal(_framework_mode == MODE_VALVE)
	_indie_mode_btn.set_pressed_no_signal(_framework_mode == MODE_INDIE)


func _render_active_view() -> void:
	if _active_source_dict.is_empty():
		_valve_content.visible = false
		_indie_content.visible = false
		_empty_label.visible = true
		if _selected_source_id == ACTIVE_PROJECT_ID:
			_empty_label.text = _tr(
				"pacing_no_active_project",
				"No active project selected. Open a project or pick a timeline breakdown.",
				"Нет активного проекта. Откройте проект или выберите разбор таймлайна."
			)
		else:
			_empty_label.text = _tr(
				"pacing_no_chapters",
				"No chapters or beat entries found for this source.",
				"Для этого источника не найдено глав или битов."
			)
		return

	_empty_label.visible = false
	var is_indie: bool = (_framework_mode == MODE_INDIE)
	_valve_content.visible = not is_indie
	_indie_content.visible = is_indie
	if is_indie:
		_render_indie_view()
	else:
		_render_valve_view()


func _clear_children(container: Node) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _make_kpi_card(text: String, color: Color = Color(0.92, 0.94, 0.98, 1.0)) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_font_size_override("font_size", 12)
	panel.add_child(lbl)
	return panel


func _make_pill(text: String, bg: Color, fg: Color, tip: String = "") -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", sb)
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", fg)
	if not tip.is_empty():
		ThemeBuilder.set_label_tooltip(lbl, tip)
	panel.add_child(lbl)
	return panel


func _render_valve_view() -> void:
	_clear_children(_valve_kpi_row)
	_clear_children(_valve_freq_list)
	_clear_children(_valve_acts_row)
	_clear_children(_valve_branch_row)

	var is_project: bool = (_selected_source_id == ACTIVE_PROJECT_ID)
	var stats: Dictionary = (
		PacingAnalyticsCls.compute_project_pacing_stats(_active_source_dict)
		if is_project
		else DataStore.Tools.compute_breakdown_stats(_active_source_dict)
	)
	var total_beats: int = int(stats.get("total_beats", 0))
	var unique_count: int = int(stats.get("unique_beats_count", 0))
	var unique_max: int = int(stats.get("unique_beats_max", 55))
	_valve_kpi_row.add_child(_make_kpi_card(Loc.t("pacing_total_beats_fmt") % total_beats))
	if unique_max > 0:
		_valve_kpi_row.add_child(
			_make_kpi_card(Loc.t("pacing_unique_beats_ratio_fmt") % [unique_count, unique_max])
		)
	else:
		_valve_kpi_row.add_child(
			_make_kpi_card(Loc.t("pacing_unique_beats_plain_fmt") % unique_count)
		)

	if is_project:
		_valve_kpi_row.add_child(_make_kpi_card(
			_tr(
				"pacing_valve_no_duration",
				"Avg: N/A (project matrix)",
				"Средн.: н/д (матрица проекта)"
			),
			COLOR_MUTED
		))
	else:
		var avg_sec: float = float(stats.get("avg_seconds_per_beat", 0.0))
		var pacing_col: Color = (
			COLOR_OK if avg_sec >= 25.0 and avg_sec <= 55.0
			else (COLOR_MUTED if avg_sec <= 0.0 else COLOR_WARN)
		)
		var avg_fmt: String = _tr(
			"pacing_valve_target_fmt",
			"Avg: %.1fs / beat (target ~%.0fs)",
			"Средн.: %.1fс / бит (цель ~%.0fс)"
		)
		_valve_kpi_row.add_child(
			_make_kpi_card(avg_fmt % [avg_sec, VALVE_TARGET_SEC], pacing_col)
		)

	_render_valve_frequency_bars(stats, is_project)
	_render_valve_acts(stats, is_project)
	_render_valve_branching(stats, is_project)


func _render_valve_frequency_bars(stats: Dictionary, is_project: bool) -> void:
	var rows: Array[Dictionary] = []
	if is_project and stats.get("frequency_entries") is Array:
		for item_var: Variant in (stats["frequency_entries"] as Array):
			if item_var is Dictionary:
				rows.append(item_var)
	elif stats.get("beat_frequency") is Dictionary:
		var freq: Dictionary = stats["beat_frequency"]
		for k_var: Variant in freq.keys():
			var bid: int = int(k_var)
			rows.append({"beat_id": bid, "label": "#%d" % bid, "count": int(freq[k_var])})
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ca: int = int(a["count"])
			var cb: int = int(b["count"])
			if ca != cb:
				return ca > cb
			return int(a["beat_id"]) < int(b["beat_id"])
		)

	var max_cnt: int = 1
	for item: Dictionary in rows:
		max_cnt = maxi(max_cnt, int(item.get("count", 0)))

	for item: Dictionary in rows:
		var bid: int = int(item.get("beat_id", 0))
		var cnt: int = int(item.get("count", 0))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var lbl: Label = Label.new()
		lbl.custom_minimum_size = Vector2(210, 0)
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if bid >= 1 and bid <= 55:
			var title: String = DataStore.get_beat_title(bid)
			lbl.text = "#%02d %s" % [bid, title]
			ThemeBuilder.set_label_tooltip(lbl, title)
		else:
			var txt: String = str(item.get("label", ""))
			lbl.text = txt
			ThemeBuilder.set_label_tooltip(lbl, str(item.get("tooltip", txt)))
		var bar: ProgressBar = ProgressBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.custom_minimum_size = Vector2(0, 12)
		bar.max_value = float(max_cnt)
		bar.value = float(cnt)
		bar.show_percentage = false
		var cnt_lbl: Label = Label.new()
		cnt_lbl.custom_minimum_size = Vector2(36, 0)
		cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt_lbl.text = str(cnt)
		row.add_child(lbl)
		row.add_child(bar)
		row.add_child(cnt_lbl)
		_valve_freq_list.add_child(row)


func _render_valve_acts(stats: Dictionary, is_project: bool) -> void:
	var act_counts: Array[int] = []
	if is_project and stats.get("per_act_counts") is Array:
		for v: Variant in (stats["per_act_counts"] as Array):
			act_counts.append(int(v))
	else:
		act_counts = _derive_breakdown_act_counts(_active_source_dict)

	_valve_acts_panel.visible = not act_counts.is_empty()
	for i: int in range(act_counts.size()):
		_valve_acts_row.add_child(
			_make_kpi_card(Loc.t("pacing_act_item_fmt") % [i + 1, act_counts[i]])
		)


func _derive_breakdown_act_counts(bd: Dictionary) -> Array[int]:
	var entries_var: Variant = bd.get("entries")
	if not (entries_var is Array):
		return []
	var entries: Array = entries_var
	if entries.is_empty():
		return []
	var dur: float = maxf(float(bd.get("duration_sec", 0)), 1.0)
	var counts: Array[int] = [0, 0, 0]
	for item_var: Variant in entries:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var t_sec: float = float(d.get("time_sec", 0))
		var act_idx: int = clampi(int((t_sec / dur) * 3.0), 0, 2)
		var bids_var: Variant = d.get("beat_ids")
		if bids_var is Array:
			counts[act_idx] += (bids_var as Array).size()
	return counts


func _render_valve_branching(stats: Dictionary, is_project: bool) -> void:
	if not is_project:
		_valve_branch_panel.visible = false
		return
	var br_var: Variant = stats.get("branching")
	if not (br_var is Dictionary):
		_valve_branch_panel.visible = false
		return
	var br: Dictionary = br_var
	if not bool(br.get("has_branching", false)):
		_valve_branch_panel.visible = false
		return
	_valve_branch_panel.visible = true
	var dangling: int = int(br.get("dangling_links_count", 0))
	var unreach: int = int(br.get("unreachable_beats_count", 0))
	var dead_ends: int = int(br.get("dead_end_beats_count", 0))
	_valve_branch_row.add_child(
		_make_kpi_card(Loc.t("pacing_branch_links_fmt") % int(br.get("total_links", 0)))
	)
	_valve_branch_row.add_child(
		_make_kpi_card(Loc.t("pacing_branch_beats_fmt") % int(br.get("branching_beats_count", 0)))
	)
	_valve_branch_row.add_child(
		_make_kpi_card(Loc.t("pacing_branch_max_fanout_fmt") % int(br.get("max_fan_out", 0)))
	)
	_valve_branch_row.add_child(_make_kpi_card(
		Loc.t("pacing_branch_dangling_fmt") % dangling,
		COLOR_ERR if dangling > 0 else COLOR_MUTED
	))
	_valve_branch_row.add_child(_make_kpi_card(
		Loc.t("pacing_branch_unreachable_fmt") % unreach,
		COLOR_WARN if unreach > 0 else COLOR_MUTED
	))
	_valve_branch_row.add_child(_make_kpi_card(
		Loc.t("pacing_branch_dead_ends_fmt") % dead_ends,
		COLOR_WARN if dead_ends > 0 else COLOR_MUTED
	))


func _render_indie_view() -> void:
	_clear_children(_indie_kpi_row)
	_clear_children(_indie_chapters_list)
	_clear_children(_indie_matrix_grid)

	var analysis: Dictionary = PacingAnalyticsCls.compute_indie_chapter_analysis(_active_source_dict)
	var ch_count: int = int(analysis.get("chapter_count", 0))
	var total_occ: int = int(analysis.get("total_beat_occurrences", 0))
	var unique_cnt: int = int(analysis.get("unique_beats_count", 0))
	var reuse_pct: int = int(round(float(analysis.get("overall_reuse_ratio", 0.0)) * 100.0))

	_indie_kpi_row.add_child(_make_kpi_card(
		_tr("pacing_indie_chapters_fmt", "Chapters: %d", "Глав: %d") % ch_count
	))
	_indie_kpi_row.add_child(_make_kpi_card(
		_tr("pacing_indie_occurrences_fmt", "Beat Occurrences: %d", "Вхождений битов: %d")
		% total_occ
	))
	_indie_kpi_row.add_child(_make_kpi_card(
		_tr("pacing_indie_unique_fmt", "Unique Beats: %d", "Уникальных битов: %d") % unique_cnt
	))
	_indie_kpi_row.add_child(_make_kpi_card(
		_tr("pacing_indie_reuse_fmt", "Evolution / Reuse: %d%%", "Развитие / повтор: %d%%")
		% reuse_pct,
		COLOR_EVOLVED_FG
	))

	var chapters: Array = analysis.get("chapters", [])
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			_indie_chapters_list.add_child(_build_indie_chapter_card(ch_var as Dictionary))

	var lineage: Array = analysis.get("beat_lineage", [])
	_render_indie_matrix(chapters, lineage)


func _build_indie_chapter_card(ch_d: Dictionary) -> PanelContainer:
	var card: PanelContainer = PanelContainer.new()
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	card.add_child(vbox)

	var header: HFlowContainer = HFlowContainer.new()
	header.add_theme_constant_override("h_separation", 10)
	var title_lbl: Label = Label.new()
	title_lbl.text = str(ch_d.get("title", ch_d.get("id", "")))
	title_lbl.add_theme_font_size_override("font_size", 13)
	header.add_child(title_lbl)

	var ratio_pct: int = int(round(float(ch_d.get("reuse_ratio", 0.0)) * 100.0))
	var meta_lbl: Label = Label.new()
	meta_lbl.text = "%d entries • %d beats • %d%% evolved" % [
		int(ch_d.get("entry_count", 0)),
		int(ch_d.get("total_occurrences", 0)),
		ratio_pct
	]
	meta_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	meta_lbl.add_theme_font_size_override("font_size", 11)
	header.add_child(meta_lbl)
	vbox.add_child(header)

	var counts: Dictionary = ch_d.get("beat_counts", {})
	vbox.add_child(_build_pill_row(
		_tr("pacing_indie_core_lbl", "Core Beat Set:", "Ядро битов:"),
		ch_d.get("core_beats", []), counts, COLOR_CORE_BG, COLOR_CORE_FG
	))
	var new_beats: Array = ch_d.get("new_beats", [])
	if not new_beats.is_empty():
		vbox.add_child(_build_pill_row(
			_tr("pacing_indie_new_lbl", "New:", "Новые:"),
			new_beats, counts, COLOR_NEW_BG, COLOR_NEW_FG
		))
	var evolved_beats: Array = ch_d.get("evolved_beats", [])
	if not evolved_beats.is_empty():
		vbox.add_child(_build_pill_row(
			_tr("pacing_indie_evolved_lbl", "Evolved:", "Развитие:"),
			evolved_beats, counts, COLOR_EVOLVED_BG, COLOR_EVOLVED_FG
		))
	return card


func _build_pill_row(
	prefix: String,
	beat_ids: Array,
	counts: Dictionary,
	bg: Color,
	fg: Color
) -> HFlowContainer:
	var row: HFlowContainer = HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 3)
	var lbl: Label = Label.new()
	lbl.text = prefix
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", COLOR_MUTED)
	row.add_child(lbl)
	for b_var: Variant in beat_ids:
		var bid: int = int(b_var)
		var cnt: int = int(counts.get(bid, 1))
		var title: String = DataStore.get_beat_title(bid)
		var txt: String = "#%d %s" % [bid, title] if cnt <= 1 else "#%d %s (×%d)" % [bid, title, cnt]
		row.add_child(_make_pill(txt, bg, fg, title))
	return row


func _render_indie_matrix(chapters: Array, lineage: Array) -> void:
	var ch_count: int = chapters.size()
	_indie_matrix_grid.columns = ch_count + 2
	if ch_count == 0 or lineage.is_empty():
		return

	var beat_hdr: Label = Label.new()
	beat_hdr.text = "Beat"
	beat_hdr.add_theme_color_override("font_color", COLOR_MUTED)
	_indie_matrix_grid.add_child(beat_hdr)
	for ch_var: Variant in chapters:
		var ch_lbl: Label = Label.new()
		ch_lbl.text = str((ch_var as Dictionary).get("id", "")) if ch_var is Dictionary else ""
		ch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ch_lbl.add_theme_font_size_override("font_size", 11)
		ch_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_indie_matrix_grid.add_child(ch_lbl)
	var tot_hdr: Label = Label.new()
	tot_hdr.text = "Σ"
	tot_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tot_hdr.add_theme_color_override("font_color", COLOR_MUTED)
	_indie_matrix_grid.add_child(tot_hdr)

	for row_var: Variant in lineage:
		if not (row_var is Dictionary):
			continue
		var r: Dictionary = row_var
		var bid: int = int(r.get("beat_id", 0))
		var first_idx: int = int(r.get("first_chapter_idx", 0))
		var b_lbl: Label = Label.new()
		b_lbl.custom_minimum_size = Vector2(160, 0)
		b_lbl.clip_text = true
		b_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var title: String = DataStore.get_beat_title(bid)
		b_lbl.text = "#%02d %s" % [bid, title]
		b_lbl.add_theme_font_size_override("font_size", 11)
		ThemeBuilder.set_label_tooltip(b_lbl, title)
		_indie_matrix_grid.add_child(b_lbl)

		var per_ch: Array = r.get("chapter_counts", [])
		for c_idx: int in range(ch_count):
			var cnt: int = int(per_ch[c_idx]) if c_idx < per_ch.size() else 0
			if cnt <= 0:
				var dash: Label = Label.new()
				dash.text = "·"
				dash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				dash.add_theme_color_override("font_color", COLOR_MUTED)
				_indie_matrix_grid.add_child(dash)
			elif c_idx == first_idx:
				_indie_matrix_grid.add_child(_make_pill("NEW", COLOR_NEW_BG, COLOR_NEW_FG))
			else:
				_indie_matrix_grid.add_child(
					_make_pill("×%d" % cnt, COLOR_EVOLVED_BG, COLOR_EVOLVED_FG)
				)
		var tot_lbl: Label = Label.new()
		tot_lbl.text = str(int(r.get("total_count", 0)))
		tot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tot_lbl.add_theme_font_size_override("font_size", 11)
		_indie_matrix_grid.add_child(tot_lbl)


func _on_source_selected(index: int) -> void:
	var src_id: String = str(_source_option.get_item_metadata(index))
	_load_source(src_id, true)


func _on_mode_btn_pressed(mode: String) -> void:
	set_framework_mode(mode)


func _on_refresh_pressed() -> void:
	refresh_sources(_selected_source_id)


func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	if _initialized:
		_render_active_view()


func _on_project_event(_project_id: String) -> void:
	if _initialized and _selected_source_id == ACTIVE_PROJECT_ID:
		_load_source(ACTIVE_PROJECT_ID, false)


func _on_project_structure_changed(_project_id: String, _source_tab: String) -> void:
	if _initialized and _selected_source_id == ACTIVE_PROJECT_ID:
		_load_source(ACTIVE_PROJECT_ID, false)
