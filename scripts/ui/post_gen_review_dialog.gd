## Non-destructive review dialog for confirming extracted entities, beat tags, and synopses.
class_name PostGenReviewDialog
extends ConfirmationDialog

## Emitted with the user-approved subset of proposals when the writer confirms the sync.
signal sync_confirmed(approved: Dictionary)

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Default preferred window size before viewport clamping.
const DEFAULT_DIALOG_SIZE: Vector2i = Vector2i(680, 540)

## Default minimum window size before capping against the clamped viewport size.
const DEFAULT_MIN_SIZE: Vector2i = Vector2i(520, 380)

## Bounded minimum width for beat update target-field pickers to prevent horizontal clipping.
const BEAT_FIELD_OPT_MIN_WIDTH: float = 190.0

## Warning accent color for unregistered entities when `strict_user_lore` is enabled.
const STRICT_LORE_WARN_COLOR: Color = Color(0.98, 0.72, 0.24, 1.0)

## Maps canonical entity types to their EN/RU localization keys in [LocV2].
const ENTITY_TYPE_LOC_KEYS: Dictionary = {
	"character": "entity_type_character",
	"location": "entity_type_location",
	"item": "entity_type_item",
	"enemy": "entity_type_enemy"
}

var _proposals: Dictionary = {}
var _strict_banner: PanelContainer = null
var _strict_label: Label = null
var _summary_label: Label = null
var _select_all_btn: Button = null
var _clear_all_btn: Button = null
var _sections_vbox: VBoxContainer = null
var _char_rows: Array[Dictionary] = []
var _loc_rows: Array[Dictionary] = []
var _tag_rows: Array[Dictionary] = []
var _beat_rows: Array[Dictionary] = []


## Builds the scrollable review UI and connects confirmation signals.
func _ready() -> void:
	wrap_controls = false
	size = DEFAULT_DIALOG_SIZE
	min_size = DEFAULT_MIN_SIZE
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 8)
	add_child(root_vbox)

	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.add_theme_constant_override(&"separation", 8)
	root_vbox.add_child(top_bar)
	_summary_label = Label.new()
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_bar.add_child(_summary_label)
	_select_all_btn = Button.new()
	_select_all_btn.pressed.connect(_set_all_checked.bind(true))
	top_bar.add_child(_select_all_btn)
	_clear_all_btn = Button.new()
	_clear_all_btn.pressed.connect(_set_all_checked.bind(false))
	top_bar.add_child(_clear_all_btn)

	_strict_banner = PanelContainer.new()
	_strict_banner.visible = false
	var sb_style: StyleBoxFlat = StyleBoxFlat.new()
	sb_style.bg_color = Color(0.24, 0.16, 0.05, 1.0)
	sb_style.border_color = STRICT_LORE_WARN_COLOR
	sb_style.set_border_width_all(1)
	sb_style.set_corner_radius_all(4)
	sb_style.set_content_margin_all(8)
	_strict_banner.add_theme_stylebox_override(&"panel", sb_style)
	_strict_label = Label.new()
	_strict_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_strict_label.add_theme_color_override(&"font_color", STRICT_LORE_WARN_COLOR)
	_strict_banner.add_child(_strict_label)
	root_vbox.add_child(_strict_banner)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	_sections_vbox = VBoxContainer.new()
	_sections_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sections_vbox.add_theme_constant_override(&"separation", 10)
	scroll.add_child(_sections_vbox)

	confirmed.connect(_on_confirmed)
	var events_bus: Node = _get_events_bus()
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		if not events_bus.is_connected(&"language_changed", _on_language_changed):
			events_bus.connect(&"language_changed", _on_language_changed)
	apply_localization()


## Disconnects global [Events] signals when leaving the scene tree.
func _exit_tree() -> void:
	var events_bus: Node = _get_events_bus()
	if events_bus != null and events_bus.has_signal(&"language_changed"):
		if events_bus.is_connected(&"language_changed", _on_language_changed):
			events_bus.disconnect(&"language_changed", _on_language_changed)


## Refreshes dialog chrome and populated proposal rows on live EN/RU language switches.
func _on_language_changed(_lang_code: String) -> void:
	apply_localization()


## Updates localized dialog title, buttons, static labels, and populated proposal rows.
func apply_localization() -> void:
	title = Loc.t("postgen_review_title")
	FocusLifecycleCls.localize_dialog_buttons(self, "postgen_apply_btn", "cancel_btn")
	if _select_all_btn != null:
		_select_all_btn.text = Loc.t("postgen_select_all_btn")
	if _clear_all_btn != null:
		_clear_all_btn.text = Loc.t("postgen_clear_all_btn")
	if _strict_label != null:
		_strict_label.text = Loc.t("postgen_strict_lore_warn")
	if not _proposals.is_empty() and _sections_vbox != null:
		var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_sections_vbox)
		var char_states: Array[bool] = _capture_checked_states(_char_rows)
		var loc_states: Array[bool] = _capture_checked_states(_loc_rows)
		var tag_states: Array[bool] = _capture_checked_states(_tag_rows)
		var beat_states: Array[bool] = _capture_checked_states(_beat_rows)
		var beat_fields: Array[int] = _capture_beat_field_selections()
		populate_proposals(_proposals)
		_restore_checked_states(_char_rows, char_states)
		_restore_checked_states(_loc_rows, loc_states)
		_restore_checked_states(_tag_rows, tag_states)
		_restore_checked_states(_beat_rows, beat_states)
		_restore_beat_field_selections(beat_fields)
		FocusLifecycleCls.restore_list_focus(_sections_vbox, focus_state, get_ok_button())


## Populates checkboxes from `proposals` and opens the modal dialog clamped to the viewport.
func open_with_proposals(proposals: Dictionary, return_focus: Control = null) -> void:
	populate_proposals(proposals)
	if is_inside_tree():
		FocusLifecycleCls.open_modal(self, get_ok_button(), return_focus, DEFAULT_DIALOG_SIZE)


## Populates all review sections from `proposals` without opening the popup window.
func populate_proposals(proposals: Dictionary) -> void:
	_proposals = proposals.duplicate(true)
	_char_rows.clear()
	_loc_rows.clear()
	_tag_rows.clear()
	_beat_rows.clear()
	for child: Node in _sections_vbox.get_children():
		_sections_vbox.remove_child(child)
		child.queue_free()

	var strict_lore: bool = bool(_proposals.get("strict_user_lore", false))
	var new_chars: Array = _as_array(_proposals.get("new_characters"))
	var new_locs: Array = _as_array(_proposals.get("new_locations"))
	var beat_tags: Array = _as_array(_proposals.get("beat_entity_tags"))
	var beat_upds: Array = _as_array(_proposals.get("beat_updates"))

	var has_unreg: bool = not new_chars.is_empty() or not new_locs.is_empty()
	_strict_banner.visible = strict_lore and has_unreg
	var total: int = new_chars.size() + new_locs.size() + beat_tags.size() + beat_upds.size()
	_summary_label.text = Loc.t("postgen_summary_fmt") % total

	if not new_chars.is_empty():
		_build_entity_section(
			Loc.t("postgen_sec_characters"), new_chars, _char_rows, strict_lore, "char"
		)
	if not new_locs.is_empty():
		_build_entity_section(
			Loc.t("postgen_sec_locations"), new_locs, _loc_rows, strict_lore, "loc"
		)
	if not beat_tags.is_empty():
		_build_tags_section(Loc.t("postgen_sec_beat_tags"), beat_tags)
	if not beat_upds.is_empty():
		_build_beat_updates_section(Loc.t("postgen_sec_beat_updates"), beat_upds)


## Returns true if the `strict_user_lore` warning banner is currently visible.
func is_strict_lore_warning_visible() -> bool:
	return _strict_banner != null and _strict_banner.visible


## Collects the currently checked items into an approval dictionary for `PostGenExtractor`.
func get_selected_payload() -> Dictionary:
	var out_chars: Array[Dictionary] = []
	for row: Dictionary in _char_rows:
		var cb: CheckBox = row["check"]
		if cb.button_pressed:
			out_chars.append((row["item"] as Dictionary).duplicate(true))

	var out_locs: Array[Dictionary] = []
	for row: Dictionary in _loc_rows:
		var cb: CheckBox = row["check"]
		if cb.button_pressed:
			out_locs.append((row["item"] as Dictionary).duplicate(true))

	var out_tags: Array[Dictionary] = []
	for row: Dictionary in _tag_rows:
		var cb: CheckBox = row["check"]
		if cb.button_pressed:
			out_tags.append((row["item"] as Dictionary).duplicate(true))

	var out_beats: Array[Dictionary] = []
	for row: Dictionary in _beat_rows:
		var cb: CheckBox = row["check"]
		if cb.button_pressed:
			var item: Dictionary = (row["item"] as Dictionary).duplicate(true)
			var opt_var: Variant = row.get("field_opt")
			if opt_var is OptionButton:
				var opt: OptionButton = opt_var
				var sel: int = maxi(0, opt.selected)
				item["target_field"] = str(opt.get_item_metadata(sel))
			out_beats.append(item)

	return {
		"new_characters": out_chars,
		"new_locations": out_locs,
		"beat_entity_tags": out_tags,
		"beat_updates": out_beats
	}


## Programmatically triggers confirmation (used by headless unit tests).
func confirm_for_test() -> void:
	hide()
	_on_confirmed()


## Emits `sync_confirmed` with the user-selected proposals.
func _on_confirmed() -> void:
	sync_confirmed.emit(get_selected_payload())


## Sets all checkboxes across all sections to `checked`.
func _set_all_checked(checked: bool) -> void:
	for rows: Array[Dictionary] in [_char_rows, _loc_rows, _tag_rows, _beat_rows]:
		for row: Dictionary in rows:
			var cb: CheckBox = row["check"]
			cb.button_pressed = checked


## Builds a section of proposed new character or location checkboxes.
func _build_entity_section(
	header_text: String,
	items: Array,
	target_rows: Array[Dictionary],
	strict_lore: bool,
	section_key: String = "entity"
) -> void:
	var sec_box: VBoxContainer = _make_section_box(header_text, items.size())
	for idx: int in range(items.size()):
		var item_var: Variant = items[idx]
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var dname: String = str(item.get("display_name", ""))
		var slug: String = str(item.get("slug", ""))
		var cb: CheckBox = CheckBox.new()
		cb.button_pressed = true
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if strict_lore:
			cb.text = "%s (%s)  [%s]" % [dname, slug, Loc.t("postgen_unregistered_badge")]
			cb.add_theme_color_override(&"font_color", STRICT_LORE_WARN_COLOR)
		else:
			cb.text = "%s (%s)" % [dname, slug]
		FocusLifecycleCls.tag_list_control(cb, "%s:%d:%s" % [section_key, idx, slug], "check")
		sec_box.add_child(cb)
		target_rows.append({"check": cb, "item": item})


## Builds the proposed beat `entity_tags` checkbox section.
func _build_tags_section(header_text: String, items: Array) -> void:
	var sec_box: VBoxContainer = _make_section_box(header_text, items.size())
	for idx: int in range(items.size()):
		var item_var: Variant = items[idx]
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var seq_code: String = str(item.get("seq_code", ""))
		var dname: String = str(item.get("display_name", ""))
		var etype: String = str(item.get("entity_type", "character"))
		var etype_label: String = _localize_entity_type(etype)
		var status_tag: String = (
			Loc.t("postgen_tag_new") if bool(item.get("is_new", false))
			else Loc.t("postgen_tag_existing")
		)
		var cb: CheckBox = CheckBox.new()
		cb.button_pressed = true
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.text = "SEQ. %s  +  %s (%s, %s)" % [seq_code, dname, etype_label, status_tag]
		FocusLifecycleCls.tag_list_control(
			cb, "tag:%d:%s:%s" % [idx, seq_code, dname], "check"
		)
		sec_box.add_child(cb)
		_tag_rows.append({"check": cb, "item": item})


## Builds the proposed beat synopsis / pitch update section with optional target field picker.
func _build_beat_updates_section(header_text: String, items: Array) -> void:
	var sec_box: VBoxContainer = _make_section_box(header_text, items.size())
	for idx: int in range(items.size()):
		var item_var: Variant = items[idx]
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var row_vbox: VBoxContainer = VBoxContainer.new()
		row_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_vbox.add_theme_constant_override(&"separation", 2)
		var top_hbox: HBoxContainer = HBoxContainer.new()
		top_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_hbox.add_theme_constant_override(&"separation", 8)
		var seq_code: String = str(item.get("seq_code", ""))
		var btitle: String = str(item.get("beat_title", ""))
		var prop_title: String = str(item.get("proposed_title", ""))
		var item_key: String = "beat:%d:%s" % [idx, seq_code]
		var cb: CheckBox = CheckBox.new()
		cb.button_pressed = true
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb.text = (
			"SEQ. %s — %s" % [seq_code, btitle] if not btitle.is_empty()
			else "SEQ. %s" % seq_code
		)
		FocusLifecycleCls.tag_list_control(cb, item_key, "check")
		top_hbox.add_child(cb)

		var field_opt: OptionButton = null
		if not prop_title.is_empty():
			field_opt = OptionButton.new()
			field_opt.clip_text = true
			field_opt.fit_to_longest_item = false
			field_opt.custom_minimum_size = Vector2(BEAT_FIELD_OPT_MIN_WIDTH, 0.0)
			field_opt.add_item(Loc.t("postgen_field_notes"), 0)
			field_opt.set_item_metadata(0, "synopsis")
			field_opt.add_item(Loc.t("postgen_field_title"), 1)
			field_opt.set_item_metadata(1, "custom_title")
			field_opt.add_item(Loc.t("postgen_field_both"), 2)
			field_opt.set_item_metadata(2, "both")
			field_opt.select(0)
			FocusLifecycleCls.tag_list_control(field_opt, item_key, "field")
			top_hbox.add_child(field_opt)
		row_vbox.add_child(top_hbox)

		var preview: Label = Label.new()
		preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		preview.add_theme_font_size_override(&"font_size", 12)
		preview.add_theme_color_override(&"font_color", Color(0.75, 0.78, 0.84, 1.0))
		var excerpt: String = str(item.get("proposed_notes", "")).strip_edges()
		if excerpt.length() > 160:
			excerpt = excerpt.substr(0, 157).strip_edges() + "..."
		preview.text = (
			"%s: %s\n%s" % [Loc.t("postgen_field_title"), prop_title, excerpt]
			if not prop_title.is_empty() else excerpt
		)
		row_vbox.add_child(preview)
		sec_box.add_child(row_vbox)
		_beat_rows.append({"check": cb, "item": item, "field_opt": field_opt})


## Creates a styled section container with a bold header label.
func _make_section_box(header_text: String, count: int) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inner: VBoxContainer = VBoxContainer.new()
	inner.add_theme_constant_override(&"separation", 4)
	panel.add_child(inner)
	var hdr: Label = Label.new()
	hdr.text = "%s (%d)" % [header_text, count]
	hdr.add_theme_font_size_override(&"font_size", 13)
	inner.add_child(hdr)
	_sections_vbox.add_child(panel)
	return inner


## Returns the global [Events] autoload node when attached to a scene tree.
func _get_events_bus() -> Node:
	return get_node_or_null(^"/root/Events")


## Captures checkbox pressed states from `rows` before a live-locale rebuild.
static func _capture_checked_states(rows: Array[Dictionary]) -> Array[bool]:
	var states: Array[bool] = []
	for row: Dictionary in rows:
		var cb_var: Variant = row.get("check")
		if cb_var is CheckBox and is_instance_valid(cb_var):
			states.append((cb_var as CheckBox).button_pressed)
		else:
			states.append(true)
	return states


## Restores captured checkbox pressed states onto rebuilt `rows`.
static func _restore_checked_states(rows: Array[Dictionary], states: Array[bool]) -> void:
	var count: int = mini(rows.size(), states.size())
	for idx: int in range(count):
		var cb_var: Variant = rows[idx].get("check")
		if cb_var is CheckBox and is_instance_valid(cb_var):
			(cb_var as CheckBox).button_pressed = states[idx]


## Captures selected target-field indices from `_beat_rows` before a live-locale rebuild.
func _capture_beat_field_selections() -> Array[int]:
	var selections: Array[int] = []
	for row: Dictionary in _beat_rows:
		var opt_var: Variant = row.get("field_opt")
		if opt_var is OptionButton and is_instance_valid(opt_var):
			selections.append((opt_var as OptionButton).selected)
		else:
			selections.append(-1)
	return selections


## Restores captured target-field indices onto rebuilt `_beat_rows`.
func _restore_beat_field_selections(selections: Array[int]) -> void:
	var count: int = mini(_beat_rows.size(), selections.size())
	for idx: int in range(count):
		var sel: int = selections[idx]
		if sel < 0:
			continue
		var opt_var: Variant = _beat_rows[idx].get("field_opt")
		if opt_var is OptionButton and is_instance_valid(opt_var):
			var opt: OptionButton = opt_var
			if sel < opt.item_count:
				opt.select(sel)


## Returns the localized display name for `entity_type`, falling back to the raw value.
static func _localize_entity_type(entity_type: String, lang: String = "") -> String:
	var key_var: Variant = ENTITY_TYPE_LOC_KEYS.get(entity_type.strip_edges().to_lower())
	if key_var != null:
		return Loc.t(str(key_var), lang)
	return entity_type


## Safely unwraps a Variant into an Array.
static func _as_array(raw_var: Variant) -> Array:
	return raw_var as Array if raw_var is Array else []
