## Collapsible Project Pacing analytics bar for Beat Studio Stage 1.
class_name ProjectPacingBar
extends PanelContainer

## ProjectSchema preload for computing multi-chapter project pacing analytics.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Maximum number of top beat frequency bars rendered horizontally.
const MAX_HISTOGRAM_BARS: int = 7

## Muted color for secondary labels and empty-state guidance.
const COLOR_MUTED: Color = Color(0.61, 0.64, 0.69, 1.0)

## Cached pacing statistics dictionary for instant EN/RU re-rendering.
var _last_stats: Dictionary = {}

## True when the frequency bar histogram row is collapsed.
var _collapsed: bool = false

var _toggle_btn: Button = null
var _total_lbl: Label = null
var _unique_lbl: Label = null
var _acts_lbl: Label = null
var _scripted_lbl: Label = null
var _histogram_row: HBoxContainer = null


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


## Builds the header KPI row and collapsible beat-frequency histogram container.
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


## Collapses or expands the top beat-frequency histogram row.
func _on_toggle_pressed() -> void:
	_collapsed = not _collapsed
	_histogram_row.visible = not _collapsed
	var arrow: String = "▸" if _collapsed else "▾"
	_toggle_btn.text = "%s %s" % [arrow, Loc.t("pacing_bar_title")]


## Populates KPI labels and horizontal beat-frequency bars from `_last_stats`.
func _render_stats() -> void:
	var total_beats: int = int(_last_stats.get("total_beats", 0))
	var unique_count: int = int(_last_stats.get("unique_beats_count", 0))
	var total_cells: int = int(_last_stats.get("total_cells", 0))
	var scripted_cnt: int = int(_last_stats.get("scripted_beats_count", 0))
	var scripted_pct: int = int(round(float(_last_stats.get("scripted_coverage_pct", 0.0))))

	_total_lbl.text = Loc.t("pacing_total_beats_fmt") % total_beats
	_unique_lbl.text = Loc.t("pacing_unique_beats_fmt") % unique_count
	_scripted_lbl.text = Loc.t("pacing_scripted_fmt") % [scripted_cnt, total_cells, scripted_pct]

	var act_parts: Array[String] = []
	var acts_var: Variant = _last_stats.get("per_act_counts")
	if acts_var is Array:
		var acts_arr: Array = acts_var
		for i: int in range(acts_arr.size()):
			act_parts.append(Loc.t("pacing_act_item_fmt") % [i + 1, int(acts_arr[i])])
	_acts_lbl.text = "  •  ".join(act_parts)

	for child: Node in _histogram_row.get_children():
		child.queue_free()

	var freq_var: Variant = _last_stats.get("beat_frequency")
	if not (freq_var is Dictionary) or (freq_var as Dictionary).is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = Loc.t("pacing_empty_hint")
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_histogram_row.add_child(empty_lbl)
		return

	var freq_dict: Dictionary = freq_var
	var pairs: Array[Dictionary] = []
	var max_count: int = 1
	for k_var: Variant in freq_dict.keys():
		var cnt: int = int(freq_dict[k_var])
		max_count = maxi(max_count, cnt)
		pairs.append({"id": int(k_var), "count": cnt})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("count", 0))
		var cb: int = int(b.get("count", 0))
		if ca != cb:
			return ca > cb
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)

	var limit: int = mini(pairs.size(), MAX_HISTOGRAM_BARS)
	for i: int in range(limit):
		var item: Dictionary = pairs[i]
		var b_id: int = int(item.get("id", 0))
		var cnt: int = int(item.get("count", 0))
		var bar_box: VBoxContainer = VBoxContainer.new()
		bar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl: Label = Label.new()
		lbl.text = "#%d (%d)" % [b_id, cnt]
		lbl.add_theme_font_size_override("font_size", 11)
		ThemeBuilder.set_label_tooltip(lbl, DataStore.get_beat_title(b_id))
		var bar: ProgressBar = ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 10)
		bar.max_value = float(max_count)
		bar.value = float(cnt)
		bar.show_percentage = false
		bar_box.add_child(lbl)
		bar_box.add_child(bar)
		_histogram_row.add_child(bar_box)
