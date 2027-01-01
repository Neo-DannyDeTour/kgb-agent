## Collapsible Project Pacing analytics bar for Beat Studio Stage 1.
class_name ProjectPacingBar
extends PanelContainer

## ProjectSchema preload for computing multi-chapter project pacing analytics.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Maximum number of top beat frequency bars rendered horizontally.
const MAX_HISTOGRAM_BARS: int = 7

## Muted color for secondary labels and empty-state guidance.
const COLOR_MUTED: Color = Color(0.61, 0.64, 0.69, 1.0)
## Warning color for non-fatal branching graph alerts (unreachable beats, dead ends).
const COLOR_WARN: Color = Color(0.96, 0.68, 0.16, 1.0)
## Error color for broken branching links (dangling links).
const COLOR_ERR: Color = Color(0.95, 0.34, 0.34, 1.0)

## Localization keys describing the active project deck mix.
const DECK_MIX_LOC_KEYS: Dictionary = {
	"kgb": "pacing_deck_kgb",
	"propp": "pacing_deck_propp",
	"campbell": "pacing_deck_campbell",
	"harmon": "pacing_deck_harmon",
	"borges": "pacing_deck_borges",
	"booker": "pacing_deck_booker",
	"vonnegut": "pacing_deck_vonnegut",
	"polti": "pacing_deck_polti",
	"aristotle": "pacing_deck_aristotle",
	"save_the_cat": "pacing_deck_save_the_cat",
	"act_structures": "pacing_deck_act_structures",
	"custom": "pacing_deck_custom",
	"mixed": "pacing_deck_mixed"
}

## Cached pacing statistics dictionary for instant EN/RU re-rendering.
var _last_stats: Dictionary = {}

## True when the frequency bar histogram and branching rows are collapsed.
var _collapsed: bool = false

## True when the current project contains at least one outgoing beat link.
var _has_branching: bool = false

## True when `_last_stats` or localization changed while `_collapsed` was true.
var _collapsible_dirty: bool = false

var _toggle_btn: Button = null
var _total_lbl: Label = null
var _unique_lbl: Label = null
var _acts_lbl: Label = null
var _scripted_lbl: Label = null
var _histogram_row: HBoxContainer = null
var _branching_row: HFlowContainer = null

## Persistent pooled histogram bar slots (`{box, label, bar}`) reused across refreshes.
var _histogram_pool: Array[Dictionary] = []
## Persistent empty-matrix hint label reused when `total_beats <= 0`.
var _empty_hint_lbl: Label = null
## Persistent 7-badge branching health labels reused across refreshes.
var _branching_badges: Array[Label] = []


## Frees any detached pooled nodes when the pacing bar is deleted to avoid orphan leaks.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE:
		return
	for slot: Dictionary in _histogram_pool:
		var box_var: Variant = slot.get("box")
		if is_instance_valid(box_var) and box_var is Node:
			var box_node: Node = box_var as Node
			if box_node.get_parent() == null:
				box_node.free()
	_histogram_pool.clear()
	if is_instance_valid(_empty_hint_lbl) and _empty_hint_lbl.get_parent() == null:
		_empty_hint_lbl.free()
	_empty_hint_lbl = null
	for badge: Label in _branching_badges:
		if is_instance_valid(badge) and badge.get_parent() == null:
			badge.free()
	_branching_badges.clear()


## Builds the collapsible pacing bar layout programmatically.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_ui()
	apply_localization()


## Creates and attaches a project pacing bar into `parent` at `at_index`.
static func create_in(parent: Node, at_index: int = 0) -> PanelContainer:
	var bar: PanelContainer = new()
	parent.add_child(bar)
	if at_index >= 0 and at_index < parent.get_child_count():
		parent.move_child(bar, at_index)
	return bar


## Recomputes project pacing stats from `project` and refreshes all labels and frequency bars.
func refresh_from_project(project: Dictionary) -> void:
	_last_stats = ProjectSchemaCls.compute_project_pacing_stats(project)
	if _toggle_btn == null:
		return
	_render_stats()


## Re-renders all pacing KPI labels and beat tooltips in the active EN/RU language.
func apply_localization() -> void:
	if _toggle_btn == null:
		return
	var arrow: String = "▸" if _collapsed else "▾"
	_toggle_btn.text = "%s %s" % [arrow, Loc.t("pacing_bar_title")]
	_render_stats()


## Builds the header KPI row, beat-frequency histogram row, and branching health row.
func _build_ui() -> void:
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 4)
	add_child(root_vbox)

	var top_row: HFlowContainer = HFlowContainer.new()
	top_row.add_theme_constant_override("h_separation", 12)
	top_row.add_theme_constant_override("v_separation", 2)
	root_vbox.add_child(top_row)

	_toggle_btn = Button.new()
	_toggle_btn.flat = true
	_toggle_btn.add_theme_font_size_override("font_size", 13)
	_toggle_btn.pressed.connect(_on_toggle_pressed)
	top_row.add_child(_toggle_btn)

	_total_lbl = Label.new()
	_total_lbl.add_theme_font_size_override("font_size", 12)
	top_row.add_child(_total_lbl)

	_unique_lbl = Label.new()
	_unique_lbl.add_theme_font_size_override("font_size", 12)
	top_row.add_child(_unique_lbl)

	_acts_lbl = Label.new()
	_acts_lbl.add_theme_font_size_override("font_size", 12)
	_acts_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	top_row.add_child(_acts_lbl)

	_scripted_lbl = Label.new()
	_scripted_lbl.add_theme_font_size_override("font_size", 12)
	_scripted_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	top_row.add_child(_scripted_lbl)

	_histogram_row = HBoxContainer.new()
	_histogram_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_histogram_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(_histogram_row)

	_branching_row = HFlowContainer.new()
	_branching_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_branching_row.add_theme_constant_override("h_separation", 10)
	_branching_row.add_theme_constant_override("v_separation", 2)
	_branching_row.visible = false
	root_vbox.add_child(_branching_row)


## Collapses or expands the beat-frequency histogram and branching health rows.
func _on_toggle_pressed() -> void:
	_collapsed = not _collapsed
	if not _collapsed and _collapsible_dirty:
		_collapsible_dirty = false
		_render_histogram_row(int(_last_stats.get("total_beats", 0)))
		_render_branching_row()
	_update_collapsible_visibility()
	var arrow: String = "▸" if _collapsed else "▾"
	_toggle_btn.text = "%s %s" % [arrow, Loc.t("pacing_bar_title")]


## Synchronizes visibility of collapsible rows based on collapse state and branching presence.
func _update_collapsible_visibility() -> void:
	if _histogram_row != null:
		_histogram_row.visible = not _collapsed
	if _branching_row != null:
		_branching_row.visible = (not _collapsed) and _has_branching


## Populates KPI labels, frequency bars, and branching health badges from `_last_stats`.
func _render_stats() -> void:
	var total_beats: int = int(_last_stats.get("total_beats", 0))
	var unique_count: int = int(_last_stats.get("unique_beats_count", 0))
	var unique_max: int = (
		int(_last_stats.get("unique_beats_max", 0))
		if _last_stats.has("unique_beats_max") else 55
	)
	var framework_mix: String = str(_last_stats.get("framework_mix", "kgb"))
	var total_cells: int = int(_last_stats.get("total_cells", 0))
	var scripted_cnt: int = int(_last_stats.get("scripted_beats_count", 0))
	var scripted_pct: int = int(round(float(_last_stats.get("scripted_coverage_pct", 0.0))))

	_total_lbl.text = Loc.t("pacing_total_beats_fmt") % total_beats
	if unique_max > 0:
		_unique_lbl.text = Loc.t("pacing_unique_beats_ratio_fmt") % [unique_count, unique_max]
	else:
		_unique_lbl.text = Loc.t("pacing_unique_beats_plain_fmt") % unique_count
	var mix_loc_key: String = str(DECK_MIX_LOC_KEYS.get(framework_mix, "pacing_deck_custom"))
	ThemeBuilder.set_label_tooltip(_unique_lbl, Loc.t(mix_loc_key))
	_scripted_lbl.text = Loc.t("pacing_scripted_fmt") % [scripted_cnt, total_cells, scripted_pct]

	var act_parts: Array[String] = []
	var acts_var: Variant = _last_stats.get("per_act_counts")
	if acts_var is Array:
		var acts_arr: Array = acts_var
		for i: int in range(acts_arr.size()):
			act_parts.append(Loc.t("pacing_act_item_fmt") % [i + 1, int(acts_arr[i])])
	_acts_lbl.text = "  •  ".join(act_parts)

	var br_var: Variant = _last_stats.get("branching")
	_has_branching = (
		br_var is Dictionary
		and int((br_var as Dictionary).get("total_links", 0)) > 0
	)
	if _collapsed:
		_collapsible_dirty = true
	else:
		_collapsible_dirty = false
		_render_histogram_row(total_beats)
		_render_branching_row()
	_update_collapsible_visibility()


## Renders the horizontal frequency histogram bars or empty-matrix hint reusing pooled widgets.
func _render_histogram_row(total_beats: int) -> void:
	var entries: Array[Dictionary] = _resolve_frequency_entries()
	if entries.is_empty() and total_beats <= 0:
		_detach_histogram_slots_from(0)
		if _empty_hint_lbl == null:
			_empty_hint_lbl = Label.new()
			_empty_hint_lbl.add_theme_font_size_override("font_size", 11)
			_empty_hint_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_empty_hint_lbl.text = Loc.t("pacing_empty_hint")
		if _empty_hint_lbl.get_parent() != _histogram_row:
			_histogram_row.add_child(_empty_hint_lbl)
		return

	if _empty_hint_lbl != null and _empty_hint_lbl.get_parent() == _histogram_row:
		_histogram_row.remove_child(_empty_hint_lbl)

	if entries.is_empty():
		_detach_histogram_slots_from(0)
		return

	var max_count: int = 1
	for item: Dictionary in entries:
		max_count = maxi(max_count, int(item.get("count", 0)))

	var limit: int = mini(entries.size(), MAX_HISTOGRAM_BARS)
	_detach_histogram_slots_from(limit)
	for i: int in range(limit):
		var slot: Dictionary = _ensure_histogram_slot(i)
		var bar_box: VBoxContainer = slot["box"] as VBoxContainer
		var lbl: Label = slot["label"] as Label
		var bar: ProgressBar = slot["bar"] as ProgressBar
		if bar_box.get_parent() != _histogram_row:
			_histogram_row.add_child(bar_box)
		var item: Dictionary = entries[i]
		var b_id: int = int(item.get("beat_id", 0))
		var cnt: int = int(item.get("count", 0))
		if b_id >= 1 and b_id <= 55:
			lbl.text = "#%d (%d)" % [b_id, cnt]
			lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			ThemeBuilder.set_label_tooltip(lbl, DataStore.get_beat_title(b_id))
		else:
			var short_lbl: String = str(item.get("label", "")).strip_edges()
			var tip_txt: String = str(item.get("tooltip", "")).strip_edges()
			if tip_txt.is_empty():
				tip_txt = short_lbl
			lbl.text = "%s (%d)" % [short_lbl, cnt]
			lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			ThemeBuilder.set_label_tooltip(lbl, tip_txt)
		bar.max_value = float(max_count)
		bar.value = float(cnt)


## Lazily creates and returns pooled histogram bar slot `index`.
func _ensure_histogram_slot(index: int) -> Dictionary:
	while _histogram_pool.size() <= index:
		var bar_box: VBoxContainer = VBoxContainer.new()
		bar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl: Label = Label.new()
		lbl.add_theme_font_size_override("font_size", 11)
		var bar: ProgressBar = ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 10)
		bar.show_percentage = false
		bar_box.add_child(lbl)
		bar_box.add_child(bar)
		_histogram_pool.append({"box": bar_box, "label": lbl, "bar": bar})
	return _histogram_pool[index]


## Detaches pooled histogram bar slots starting at `from_index` without freeing them.
func _detach_histogram_slots_from(from_index: int) -> void:
	for i: int in range(from_index, _histogram_pool.size()):
		var bar_box: VBoxContainer = _histogram_pool[i]["box"] as VBoxContainer
		if bar_box.get_parent() == _histogram_row:
			_histogram_row.remove_child(bar_box)


## Resolves sorted frequency entries from `frequency_entries` or legacy `beat_frequency`.
func _resolve_frequency_entries() -> Array[Dictionary]:
	var entries_var: Variant = _last_stats.get("frequency_entries")
	if entries_var is Array and not (entries_var as Array).is_empty():
		var typed: Array[Dictionary] = []
		for item_var: Variant in (entries_var as Array):
			if item_var is Dictionary:
				typed.append(item_var as Dictionary)
		return typed

	var freq_var: Variant = _last_stats.get("beat_frequency")
	if not (freq_var is Dictionary) or (freq_var as Dictionary).is_empty():
		return []

	var freq_dict: Dictionary = freq_var
	var legacy: Array[Dictionary] = []
	for k_var: Variant in freq_dict.keys():
		var bid: int = int(k_var)
		legacy.append({
			"framework_id": "kgb",
			"beat_id": bid,
			"label": "#%d" % bid,
			"tooltip": "",
			"count": int(freq_dict[k_var])
		})
	legacy.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("count", 0))
		var cb: int = int(b.get("count", 0))
		if ca != cb:
			return ca > cb
		return int(a.get("beat_id", 0)) < int(b.get("beat_id", 0))
	)
	return legacy


## Populates the compact branching health summary row reusing persistent badge labels.
func _render_branching_row() -> void:
	var br_var: Variant = _last_stats.get("branching")
	if not (br_var is Dictionary):
		_has_branching = false
		return
	var br: Dictionary = br_var
	var total_links: int = int(br.get("total_links", 0))
	_has_branching = total_links > 0
	if not _has_branching:
		return

	var branches_cnt: int = int(br.get("branching_beats_count", 0))
	var max_fan_out: int = int(br.get("max_fan_out", 0))
	var dangling_cnt: int = int(br.get("dangling_links_count", 0))
	var unreachable_cnt: int = int(br.get("unreachable_beats_count", 0))
	var dead_ends_cnt: int = int(br.get("dead_end_beats_count", 0))

	_set_branching_badge(0, Loc.t("pacing_branching_title"), COLOR_MUTED)
	_set_branching_badge(1, Loc.t("pacing_branch_links_fmt") % total_links, COLOR_MUTED)
	_set_branching_badge(2, Loc.t("pacing_branch_beats_fmt") % branches_cnt, COLOR_MUTED)
	_set_branching_badge(3, Loc.t("pacing_branch_max_fanout_fmt") % max_fan_out, COLOR_MUTED)
	_set_branching_badge(
		4,
		Loc.t("pacing_branch_dangling_fmt") % dangling_cnt,
		COLOR_ERR if dangling_cnt > 0 else COLOR_MUTED
	)
	_set_branching_badge(
		5,
		Loc.t("pacing_branch_unreachable_fmt") % unreachable_cnt,
		COLOR_WARN if unreachable_cnt > 0 else COLOR_MUTED
	)
	_set_branching_badge(
		6,
		Loc.t("pacing_branch_dead_ends_fmt") % dead_ends_cnt,
		COLOR_WARN if dead_ends_cnt > 0 else COLOR_MUTED
	)


## Lazily creates and updates persistent branching badge label `index` in `_branching_row`.
func _set_branching_badge(index: int, text: String, color: Color) -> void:
	while _branching_badges.size() <= index:
		var new_lbl: Label = Label.new()
		new_lbl.add_theme_font_size_override("font_size", 11)
		_branching_row.add_child(new_lbl)
		_branching_badges.append(new_lbl)
	var lbl: Label = _branching_badges[index]
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
