## Outgoing links editor widget for BeatSlotDialog supporting choices, conditions, and jumps.
class_name BeatLinksEditor
extends VBoxContainer

## Data model and focus lifecycle preloads (acyclic).
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Debounce interval for target search filter typing.
const FILTER_DEBOUNCE_SEC: float = 0.15

## Ordered list of outgoing link dictionaries (`{target, label, condition, _row_key}`).
var _links: Array[Dictionary] = []

## Monotonic counter generating unique per-row FocusLifecycle keys (even for duplicate targets).
var _next_row_id: int = 0

## Available target beats across all project chapters.
var _target_options: Array[Dictionary] = []

## Stored project reference for deferred `_build_target_options()` on zero-link beats.
var _pending_project: Dictionary = {}

## True when `_target_options` has not yet been indexed for `_pending_project`.
var _target_options_dirty: bool = false

## Language code currently formatted into `_target_options` labels (`""` when unformatted).
var _target_labels_lang: String = ""

## O(1) lookup maps populated by `_build_target_options()` preserving first-match order.
var _target_by_key: Dictionary = {}
var _target_by_shorthand: Dictionary = {}

## Shared filtered view of `_target_options` for the active `_filter_query`.
var _filtered_target_options: Array[Dictionary] = []
var _filtered_options_dirty: bool = true

## Active beat chapter ID and UID used for default target selection and local resolution.
var _current_chapter_id: String = ""
var _current_beat_uid: String = ""

## True when the outgoing links body is expanded.
var _expanded: bool = false

## Current lowercase search query filtering target beat dropdowns.
var _filter_query: String = ""
var _filter_pending: bool = false

## Dirty flags for deferred collapsed-state row builds and dropdown refreshes.
var _rows_dirty: bool = false
var _rows_dropdowns_dirty: bool = false

## Structured handles for currently mounted link rows (`card`, `target_opt`, buttons, edits).
var _row_entries: Array[Dictionary] = []

## Count of `_build_link_row()` calls for performance regression tests.
var _row_build_count: int = 0

## Count of `_refresh_target_option_labels()` formatting passes for regression tests.
var _label_refresh_count: int = 0

## Count of `_populate_target_dropdown()` calls for performance regression tests.
var _dropdown_populate_count: int = 0

## Cached StyleBoxFlat resources shared across all link rows.
var _row_panel_style: StyleBoxFlat = null
var _rm_normal_style: StyleBoxFlat = null
var _rm_hover_style: StyleBoxFlat = null
var _rm_focus_style: StyleBoxFlat = null

## UI controls.
var _toggle_btn: Button = null
var _add_btn: Button = null
var _body_vbox: VBoxContainer = null
var _filter_edit: LineEdit = null
var _filter_debounce_timer: Timer = null
var _empty_hint_label: Label = null
var _rows_vbox: VBoxContainer = null


## Builds controls once on enter.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_theme_constant_override(&"separation", 6)
	_build_ui()
	apply_localization()
	if _rows_dirty:
		_rebuild_rows()


## Populates target beats from `project` and initializes editable rows from `raw_links`.
func setup(
	project: Dictionary,
	current_chapter_id: String,
	current_beat_uid: String,
	raw_links: Variant
) -> void:
	_stop_filter_debounce()
	_current_chapter_id = current_chapter_id.strip_edges()
	_current_beat_uid = current_beat_uid.strip_edges()
	_pending_project = project
	_links.clear()
	_next_row_id = 0
	var normalized_links: Array[Dictionary] = []
	for link_d: Dictionary in ProjectSchemaCls.normalize_cell_links(raw_links):
		var raw_target: String = str(link_d.get("target", "")).strip_edges()
		if raw_target.is_empty():
			continue
		normalized_links.append(link_d)
	_filter_query = ""
	_filtered_options_dirty = true
	if _filter_edit != null:
		_filter_edit.text = ""
	if normalized_links.is_empty():
		_target_options.clear()
		_target_by_key.clear()
		_target_by_shorthand.clear()
		_filtered_target_options.clear()
		_target_labels_lang = ""
		_target_options_dirty = true
		_expanded = false
		_clear_rows()
		_rows_dirty = false
		_rows_dropdowns_dirty = false
		_apply_control_localization()
		_sync_visibility()
		return
	_target_options_dirty = false
	_build_target_options(project)
	for link_d: Dictionary in normalized_links:
		var raw_target: String = str(link_d.get("target", "")).strip_edges()
		_links.append({
			"target": _canonicalize_target(raw_target),
			"label": str(link_d.get("label", "")).strip_edges(),
			"condition": str(link_d.get("condition", "")).strip_edges(),
			"_row_key": _alloc_row_key()
		})
	_expanded = true
	_apply_control_localization()
	_rebuild_rows()


## Returns normalized outgoing links (`target`, `label`, `condition`) in display order.
func get_links() -> Array[Dictionary]:
	return ProjectSchemaCls.normalize_cell_links(_links)


## Returns a deep copy of all available cross-chapter target beat option dictionaries.
func get_target_options() -> Array[Dictionary]:
	_ensure_target_options()
	return _target_options.duplicate(true)


## Appends a link row (auto-picking the next beat when `target` is empty) and expands editor.
func add_link(target: String = "", label: String = "", condition: String = "") -> void:
	_ensure_target_options()
	var clean_target: String = target.strip_edges()
	if clean_target.is_empty():
		clean_target = _pick_default_target()
	else:
		clean_target = _canonicalize_target(clean_target)
	_links.append({
		"target": clean_target,
		"label": label.strip_edges(),
		"condition": condition.strip_edges(),
		"_row_key": _alloc_row_key()
	})
	_expanded = true
	if _rows_vbox == null:
		_rows_dirty = true
		_update_header_text()
		return
	if _rows_dirty:
		_rebuild_rows()
		return
	_sync_visibility()
	if _rows_dropdowns_dirty:
		_refresh_all_row_dropdowns()
	var new_idx: int = _links.size() - 1
	var entry: Dictionary = _build_link_row(new_idx)
	_row_entries.append(entry)
	_rows_vbox.add_child(entry["card"] as PanelContainer)
	_sync_reorder_buttons()


## Removes the link row at `index` if in range.
func remove_link_at(index: int) -> void:
	if index < 0 or index >= _links.size():
		return
	var focus_state: Dictionary = (
		FocusLifecycleCls.capture_list_focus(_rows_vbox) if _rows_vbox != null else {}
	)
	_links.remove_at(index)
	if _rows_vbox == null:
		_rows_dirty = true
		_update_header_text()
		return
	_sync_visibility()
	if _rows_dirty:
		return
	if index < _row_entries.size():
		var entry: Dictionary = _row_entries[index]
		var card: PanelContainer = entry["card"] as PanelContainer
		_row_entries.remove_at(index)
		if card != null:
			_rows_vbox.remove_child(card)
			card.queue_free()
		_sync_reorder_buttons()
		FocusLifecycleCls.restore_list_focus(_rows_vbox, focus_state, _add_btn)


## Reorders a link row from `from_index` to `to_index`.
func move_link(from_index: int, to_index: int) -> void:
	if from_index < 0 or from_index >= _links.size():
		return
	if to_index < 0 or to_index >= _links.size() or from_index == to_index:
		return
	var focus_state: Dictionary = (
		FocusLifecycleCls.capture_list_focus(_rows_vbox) if _rows_vbox != null else {}
	)
	var moved: Dictionary = _links[from_index]
	_links.remove_at(from_index)
	_links.insert(to_index, moved)
	if _rows_vbox == null or _rows_dirty:
		return
	if from_index < _row_entries.size() and to_index < _row_entries.size():
		var entry: Dictionary = _row_entries[from_index]
		_row_entries.remove_at(from_index)
		_row_entries.insert(to_index, entry)
		var card: PanelContainer = entry["card"] as PanelContainer
		if card != null:
			_rows_vbox.move_child(card, to_index)
		_sync_reorder_buttons()
		FocusLifecycleCls.restore_list_focus(_rows_vbox, focus_state, _add_btn)


## Updates an existing link row in-place and refreshes controls.
func update_link_at(index: int, target: String, label: String, condition: String) -> void:
	if index < 0 or index >= _links.size():
		return
	_ensure_target_options()
	var row_key: String = str(_links[index].get("_row_key", ""))
	if row_key.is_empty():
		row_key = _alloc_row_key()
	_links[index] = {
		"target": _canonicalize_target(target.strip_edges()),
		"label": label.strip_edges(),
		"condition": condition.strip_edges(),
		"_row_key": row_key
	}
	if _rows_vbox == null or _rows_dirty:
		return
	if index < _row_entries.size():
		var entry: Dictionary = _row_entries[index]
		var target_opt: OptionButton = entry["target_opt"] as OptionButton
		var label_edit: LineEdit = entry["label_edit"] as LineEdit
		var cond_edit: LineEdit = entry["cond_edit"] as LineEdit
		_populate_target_dropdown(target_opt, str(_links[index].get("target", "")))
		label_edit.text = str(_links[index].get("label", ""))
		cond_edit.text = str(_links[index].get("condition", ""))


## Applies EN/RU localized strings to header, buttons, filter, target options, and existing rows.
func apply_localization() -> void:
	var labels_changed: bool = _refresh_target_option_labels()
	_apply_control_localization()
	if _toggle_btn == null:
		return
	for entry: Dictionary in _row_entries:
		(entry["up_btn"] as Button).tooltip_text = Loc.t("outgoing_links_up_tip")
		(entry["down_btn"] as Button).tooltip_text = Loc.t("outgoing_links_down_tip")
		(entry["rm_btn"] as Button).tooltip_text = Loc.t("outgoing_links_remove_tip")
		(entry["label_edit"] as LineEdit).placeholder_text = Loc.t("outgoing_links_label_ph")
		(entry["cond_edit"] as LineEdit).placeholder_text = Loc.t("outgoing_links_cond_ph")
	if not _row_entries.is_empty() and (labels_changed or _rows_dropdowns_dirty):
		if _expanded and not _rows_dirty:
			_refresh_all_row_dropdowns()
		else:
			_rows_dropdowns_dirty = true


## Updates header and static control strings without reformatting target labels or row dropdowns.
func _apply_control_localization() -> void:
	if _toggle_btn == null:
		return
	_update_header_text()
	_add_btn.text = Loc.t("outgoing_links_add_btn")
	_filter_edit.placeholder_text = Loc.t("outgoing_links_filter_ph")
	_empty_hint_label.text = Loc.t("outgoing_links_empty_hint")


## Builds header row, collapsible body, target filter, empty hint, and rows container.
func _build_ui() -> void:
	_row_panel_style = ThemeBuilder.make_flat_box(
		ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 6, 8, 6
	)
	_rm_normal_style = ThemeBuilder.make_flat_box(
		Color(0.72549, 0.109804, 0.109804, 1.0), Color(0.862745, 0.14902, 0.14902, 1.0), 4, 6, 2
	)
	_rm_hover_style = ThemeBuilder.make_flat_box(
		Color(0.862745, 0.149020, 0.149020, 1.0), Color(0.972549, 0.443137, 0.443137, 1.0), 4, 6, 2
	)
	_rm_focus_style = ThemeBuilder.make_focus_box(4, 1.0)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 6)
	add_child(hdr_row)

	_toggle_btn = Button.new()
	_toggle_btn.flat = true
	_toggle_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toggle_btn.pressed.connect(_on_toggle_pressed)
	hdr_row.add_child(_toggle_btn)

	_add_btn = Button.new()
	_add_btn.pressed.connect(_on_add_pressed)
	hdr_row.add_child(_add_btn)

	_body_vbox = VBoxContainer.new()
	_body_vbox.add_theme_constant_override(&"separation", 6)
	_body_vbox.visible = false
	add_child(_body_vbox)

	_filter_edit = LineEdit.new()
	_filter_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter_edit.text_changed.connect(_on_filter_changed)
	_body_vbox.add_child(_filter_edit)

	_filter_debounce_timer = Timer.new()
	_filter_debounce_timer.name = "FilterDebounceTimer"
	_filter_debounce_timer.one_shot = true
	_filter_debounce_timer.wait_time = FILTER_DEBOUNCE_SEC
	_filter_debounce_timer.timeout.connect(_on_filter_debounce_timeout)
	add_child(_filter_debounce_timer)

	_empty_hint_label = Label.new()
	_empty_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_hint_label.add_theme_font_size_override(&"font_size", 12)
	_empty_hint_label.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	_body_vbox.add_child(_empty_hint_label)

	_rows_vbox = VBoxContainer.new()
	_rows_vbox.add_theme_constant_override(&"separation", 6)
	_body_vbox.add_child(_rows_vbox)


## Updates the collapsible section header text with disclosure arrow and link count.
func _update_header_text() -> void:
	if _toggle_btn == null:
		return
	var arrow: String = "▾ " if _expanded else "▸ "
	_toggle_btn.text = arrow + (Loc.t("outgoing_links_hdr_fmt") % _links.size())


## Updates body, filter bar, empty hint visibility, and header text without rebuilding rows.
func _sync_visibility() -> void:
	if _body_vbox == null:
		return
	_body_vbox.visible = _expanded
	_filter_edit.visible = _expanded and not _target_options.is_empty() and not _links.is_empty()
	_empty_hint_label.visible = _expanded and _links.is_empty()
	_update_header_text()


## Lazily indexes target beats from `_pending_project` on first demand.
func _ensure_target_options() -> void:
	if not _target_options_dirty:
		return
	_target_options_dirty = false
	_build_target_options(_pending_project)


## Collects all filled beats across project chapters into indexed target options.
func _build_target_options(project: Dictionary) -> void:
	_target_options_dirty = false
	_target_options.clear()
	_target_by_key.clear()
	_target_by_shorthand.clear()
	_filtered_target_options.clear()
	_filtered_options_dirty = true
	_target_labels_lang = ""
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, "")
	for b_dict: Dictionary in beats:
		var ch_id: String = str(b_dict.get("chapter_id", "")).strip_edges()
		var ch_num: int = maxi(1, int(b_dict.get("chapter_num", 1)))
		var uid: String = str(b_dict.get("beat_uid", "")).strip_edges()
		var seq: String = str(b_dict.get("seq_code", "")).strip_edges()
		if ch_id.is_empty() or uid.is_empty():
			continue
		var custom_title: String = str(b_dict.get("custom_title", "")).strip_edges()
		var beat_ids: Array[int] = _to_int_array(b_dict.get("beat_ids"))
		var target_key: String = "%s::%s" % [ch_id, uid]
		var opt_dict: Dictionary = {
			"target": target_key,
			"label": "",
			"chapter_id": ch_id,
			"chapter_num": ch_num,
			"beat_uid": uid,
			"seq_code": seq,
			"custom_title": custom_title,
			"beat_ids": beat_ids,
			"search_text": ""
		}
		_target_options.append(opt_dict)
		if not _target_by_key.has(target_key):
			_target_by_key[target_key] = opt_dict
		if not _target_by_shorthand.has(uid):
			_target_by_shorthand[uid] = target_key
		if not seq.is_empty() and not _target_by_shorthand.has(seq):
			_target_by_shorthand[seq] = target_key
	_refresh_target_option_labels()


## Reformats `_target_options` labels and search text when active `DataStore.language` changed.
func _refresh_target_option_labels() -> bool:
	if _target_options_dirty:
		return false
	var lang: String = DataStore.language if DataStore != null else "en"
	if _target_labels_lang == lang:
		return false
	if _target_options.is_empty():
		var had_prev_lang: bool = not _target_labels_lang.is_empty()
		_target_labels_lang = lang
		return had_prev_lang
	_label_refresh_count += 1
	var target_fmt: String = Loc.t("outgoing_links_target_fmt")
	for opt: Dictionary in _target_options:
		var ch_id: String = str(opt.get("chapter_id", ""))
		var ch_num: int = maxi(1, int(opt.get("chapter_num", 1)))
		var uid: String = str(opt.get("beat_uid", ""))
		var seq: String = str(opt.get("seq_code", ""))
		var custom_title: String = str(opt.get("custom_title", ""))
		var beat_ids: Array[int] = _to_int_array(opt.get("beat_ids"))
		var heading: String = ScreenplayModelCls.format_beat_heading(
			seq, custom_title, beat_ids, lang
		)
		var display: String = target_fmt % [ch_num, heading]
		opt["label"] = display
		opt["search_text"] = ("%s %s %s %s" % [display, ch_id, uid, seq]).to_lower()
	_target_labels_lang = lang
	_filtered_options_dirty = true
	return true


## Allocates a unique internal row key for FocusLifecycle tracking.
func _alloc_row_key() -> String:
	_next_row_id += 1
	return "link_%d" % _next_row_id


## Resolves shorthand link targets (`beat_uid`, `seq_code`) to canonical `chapter_id::beat_uid`.
func _canonicalize_target(raw_target: String) -> String:
	if raw_target.is_empty():
		return ""
	if _target_by_key.has(raw_target):
		return raw_target
	var local_key: String = "%s::%s" % [_current_chapter_id, raw_target]
	if _target_by_key.has(local_key):
		return local_key
	if _target_by_shorthand.has(raw_target):
		return str(_target_by_shorthand[raw_target])
	return raw_target


## Picks a sensible default target beat (next beat in reading order, else first non-self beat).
func _pick_default_target() -> String:
	if _target_options.is_empty():
		return ""
	var self_key: String = "%s::%s" % [_current_chapter_id, _current_beat_uid]
	for idx: int in range(_target_options.size()):
		if str(_target_options[idx].get("target", "")) == self_key:
			if idx + 1 < _target_options.size():
				return str(_target_options[idx + 1].get("target", ""))
			break
	for opt: Dictionary in _target_options:
		var cand: String = str(opt.get("target", ""))
		if cand != self_key:
			return cand
	return str(_target_options[0].get("target", ""))


## Filters `_target_options` once per query change into `_filtered_target_options`.
func _ensure_filtered_target_options() -> void:
	_ensure_target_options()
	if not _filtered_options_dirty:
		return
	_filtered_target_options.clear()
	if _filter_query.is_empty():
		_filtered_target_options.assign(_target_options)
	else:
		for item: Dictionary in _target_options:
			if str(item.get("search_text", "")).contains(_filter_query):
				_filtered_target_options.append(item)
	_filtered_options_dirty = false


## Frees all row widgets and clears `_row_entries`.
func _clear_rows() -> void:
	_row_entries.clear()
	if _rows_vbox == null:
		return
	for child: Node in _rows_vbox.get_children():
		_rows_vbox.remove_child(child)
		child.queue_free()


## Rebuilds all link row widgets inside `_rows_vbox` only when expanded.
func _rebuild_rows() -> void:
	if _rows_vbox == null:
		_rows_dirty = true
		return
	_sync_visibility()
	if not _expanded:
		_rows_dirty = true
		return
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_rows_vbox)
	_clear_rows()
	_ensure_filtered_target_options()
	for idx: int in range(_links.size()):
		var entry: Dictionary = _build_link_row(idx)
		_row_entries.append(entry)
		_rows_vbox.add_child(entry["card"] as PanelContainer)
	_sync_reorder_buttons()
	_rows_dirty = false
	_rows_dropdowns_dirty = false
	FocusLifecycleCls.restore_list_focus(_rows_vbox, focus_state, _add_btn)


## Refreshes only existing row OptionButtons in place without freeing or rebuilding rows.
func _refresh_all_row_dropdowns() -> void:
	_ensure_filtered_target_options()
	var count: int = mini(_row_entries.size(), _links.size())
	for idx: int in range(count):
		var entry: Dictionary = _row_entries[idx]
		var target_opt: OptionButton = entry["target_opt"] as OptionButton
		var cur_target: String = str(_links[idx].get("target", "")).strip_edges()
		_populate_target_dropdown(target_opt, cur_target)
	_rows_dropdowns_dirty = false


## Syncs `up_btn.disabled` and `down_btn.disabled` flags across all mounted rows.
func _sync_reorder_buttons() -> void:
	var count: int = _row_entries.size()
	for idx: int in range(count):
		var entry: Dictionary = _row_entries[idx]
		(entry["up_btn"] as Button).disabled = (idx == 0)
		(entry["down_btn"] as Button).disabled = (idx >= count - 1)


## Resolves the current index of a mounted row card dynamically.
func _find_row_index(card: PanelContainer) -> int:
	if card == null:
		return -1
	for idx: int in range(_row_entries.size()):
		if _row_entries[idx]["card"] == card:
			return idx
	return -1


## Builds one editable link row with target selector, reorder buttons, remove, label, condition.
func _build_link_row(idx: int) -> Dictionary:
	_row_build_count += 1
	var link_d: Dictionary = _links[idx]
	var row_key: String = str(link_d.get("_row_key", "link_%d" % idx))
	var cur_target: String = str(link_d.get("target", "")).strip_edges()
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", _row_panel_style)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 5)
	card.add_child(vbox)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.add_theme_constant_override(&"separation", 4)
	vbox.add_child(top_row)

	var target_opt: OptionButton = OptionButton.new()
	target_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_opt.clip_text = true
	target_opt.fit_to_longest_item = false
	target_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_populate_target_dropdown(target_opt, cur_target)
	target_opt.item_selected.connect(_on_row_target_selected.bind(card, target_opt))
	FocusLifecycleCls.tag_list_control(target_opt, row_key, "target")
	top_row.add_child(target_opt)

	var up_btn: Button = Button.new()
	up_btn.text = "↑"
	up_btn.disabled = (idx == 0)
	up_btn.tooltip_text = Loc.t("outgoing_links_up_tip")
	up_btn.pressed.connect(_on_row_move_pressed.bind(card, -1))
	FocusLifecycleCls.tag_list_control(up_btn, row_key, "move_up")
	top_row.add_child(up_btn)

	var down_btn: Button = Button.new()
	down_btn.text = "↓"
	down_btn.disabled = (idx >= _links.size() - 1)
	down_btn.tooltip_text = Loc.t("outgoing_links_down_tip")
	down_btn.pressed.connect(_on_row_move_pressed.bind(card, 1))
	FocusLifecycleCls.tag_list_control(down_btn, row_key, "move_down")
	top_row.add_child(down_btn)

	var rm_btn: Button = Button.new()
	rm_btn.text = "✕"
	rm_btn.tooltip_text = Loc.t("outgoing_links_remove_tip")
	_style_remove_button(rm_btn)
	rm_btn.pressed.connect(_on_row_remove_pressed.bind(card))
	FocusLifecycleCls.tag_list_control(rm_btn, row_key, "remove")
	top_row.add_child(rm_btn)

	var fields_row: HBoxContainer = HBoxContainer.new()
	fields_row.add_theme_constant_override(&"separation", 6)
	vbox.add_child(fields_row)

	var label_edit: LineEdit = LineEdit.new()
	label_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label_edit.placeholder_text = Loc.t("outgoing_links_label_ph")
	label_edit.text = str(link_d.get("label", ""))
	label_edit.text_changed.connect(_on_row_label_changed.bind(card))
	FocusLifecycleCls.tag_list_control(label_edit, row_key, "label")
	fields_row.add_child(label_edit)

	var cond_edit: LineEdit = LineEdit.new()
	cond_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cond_edit.placeholder_text = Loc.t("outgoing_links_cond_ph")
	cond_edit.text = str(link_d.get("condition", ""))
	cond_edit.text_changed.connect(_on_row_condition_changed.bind(card))
	FocusLifecycleCls.tag_list_control(cond_edit, row_key, "condition")
	fields_row.add_child(cond_edit)

	return {
		"card": card,
		"target_opt": target_opt,
		"up_btn": up_btn,
		"down_btn": down_btn,
		"rm_btn": rm_btn,
		"label_edit": label_edit,
		"cond_edit": cond_edit
	}


## Populates a row's target OptionButton honoring `_filter_query` while keeping `cur_target`.
func _populate_target_dropdown(opt: OptionButton, cur_target: String) -> void:
	_dropdown_populate_count += 1
	_ensure_filtered_target_options()
	opt.clear()
	var sel_idx: int = -1
	var matched_cur: bool = false
	for item: Dictionary in _filtered_target_options:
		var t_key: String = str(item.get("target", ""))
		var item_idx: int = opt.item_count
		opt.add_item(str(item.get("label", t_key)), item_idx)
		opt.set_item_metadata(item_idx, t_key)
		if t_key == cur_target:
			sel_idx = item_idx
			matched_cur = true
	if not cur_target.is_empty() and not matched_cur:
		var extra_idx: int = opt.item_count
		if _target_by_key.has(cur_target):
			var cur_item: Dictionary = _target_by_key[cur_target] as Dictionary
			opt.add_item(str(cur_item.get("label", cur_target)), extra_idx)
		else:
			opt.add_item("⚠ " + (Loc.t("outgoing_links_missing_fmt") % cur_target), extra_idx)
		opt.set_item_metadata(extra_idx, cur_target)
		sel_idx = extra_idx
	if opt.item_count == 0:
		opt.add_item(Loc.t("outgoing_links_no_targets"), 0)
		opt.set_item_metadata(0, "")
		opt.select(0)
		return
	opt.select(maxi(0, sel_idx))


## Applies cached crimson remove button styles matching BeatSlotDialog chips.
func _style_remove_button(btn: Button) -> void:
	btn.add_theme_stylebox_override(&"normal", _rm_normal_style)
	btn.add_theme_stylebox_override(&"hover", _rm_hover_style)
	btn.add_theme_stylebox_override(&"focus", _rm_focus_style)
	for col_key: StringName in [
		&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"
	]:
		btn.add_theme_color_override(col_key, Color.WHITE)


## Stops any active filter debounce timer and clears pending state.
func _stop_filter_debounce() -> void:
	_filter_pending = false
	if _filter_debounce_timer != null:
		_filter_debounce_timer.stop()


## Applies a normalized filter query, refreshing dropdowns in place if expanded.
func _apply_filter_query(next_query: String) -> void:
	if _filter_query == next_query and not _filtered_options_dirty:
		return
	_filter_query = next_query
	_filtered_options_dirty = true
	if not _expanded:
		_rows_dropdowns_dirty = true
		return
	if _rows_dirty:
		_rebuild_rows()
		return
	_refresh_all_row_dropdowns()


## Handles the Add Link header button press.
func _on_add_pressed() -> void:
	add_link()


## Toggles outgoing links section visibility without rebuilding rows on collapse.
func _on_toggle_pressed() -> void:
	_expanded = not _expanded
	if _expanded:
		_ensure_target_options()
	_sync_visibility()
	if not _expanded:
		return
	if _rows_dirty:
		_rebuild_rows()
	elif _rows_dropdowns_dirty:
		_refresh_all_row_dropdowns()


## Debounces target beat dropdown filtering as the user types in the search box.
func _on_filter_changed(new_text: String) -> void:
	if _filter_debounce_timer != null and _filter_debounce_timer.is_inside_tree():
		_filter_pending = true
		_filter_debounce_timer.start()
	else:
		_apply_filter_query(new_text.strip_edges().to_lower())


## Commits the pending filter query once the typing debounce elapses.
func _on_filter_debounce_timeout() -> void:
	_filter_pending = false
	var next_query: String = ""
	if _filter_edit != null:
		next_query = _filter_edit.text.strip_edges().to_lower()
	_apply_filter_query(next_query)


## Moves a link row up or down by `delta` using its current index.
func _on_row_move_pressed(card: PanelContainer, delta: int) -> void:
	var row_idx: int = _find_row_index(card)
	if row_idx >= 0:
		move_link(row_idx, row_idx + delta)


## Removes a link row using its current index.
func _on_row_remove_pressed(card: PanelContainer) -> void:
	var row_idx: int = _find_row_index(card)
	if row_idx >= 0:
		remove_link_at(row_idx)


## Updates the stored target when the user selects a beat from a row's OptionButton.
func _on_row_target_selected(item_idx: int, card: PanelContainer, opt: OptionButton) -> void:
	var row_idx: int = _find_row_index(card)
	if row_idx < 0 or row_idx >= _links.size() or item_idx < 0:
		return
	_links[row_idx]["target"] = str(opt.get_item_metadata(item_idx)).strip_edges()


## Updates the stored choice label for a link row.
func _on_row_label_changed(new_text: String, card: PanelContainer) -> void:
	var row_idx: int = _find_row_index(card)
	if row_idx >= 0 and row_idx < _links.size():
		_links[row_idx]["label"] = new_text.strip_edges()


## Updates the stored condition expression for a link row.
func _on_row_condition_changed(new_text: String, card: PanelContainer) -> void:
	var row_idx: int = _find_row_index(card)
	if row_idx >= 0 and row_idx < _links.size():
		_links[row_idx]["condition"] = new_text.strip_edges()


## Converts a Variant Array into a typed `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		for item: Variant in (value as Array):
			out.append(int(item))
	return out
