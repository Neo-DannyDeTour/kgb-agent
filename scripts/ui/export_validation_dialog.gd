## Non-blocking pre-export validation confirmation dialog showing narrative graph warnings.
class_name ExportValidationDialog
extends ConfirmationDialog

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

## Default preferred window size before viewport clamping.
const DEFAULT_DIALOG_SIZE: Vector2i = Vector2i(580, 420)

## Default minimum window size before capping against the clamped viewport size.
const DEFAULT_MIN_SIZE: Vector2i = Vector2i(420, 280)

## Maximum number of itemized beat warnings shown per category before truncating.
const MAX_ITEMS_PER_CATEGORY: int = 8

var _intro_label: Label = null
var _details_text: RichTextLabel = null
var _last_diagnostics: Dictionary = {}


## Builds the scrollable warning summary layout.
func _ready() -> void:
	wrap_controls = false
	size = DEFAULT_DIALOG_SIZE
	min_size = DEFAULT_MIN_SIZE
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.clip_contents = true
	root_vbox.add_theme_constant_override(&"separation", 8)
	add_child(root_vbox)

	_intro_label = Label.new()
	_intro_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_intro_label.custom_minimum_size = Vector2(360.0, 0.0)
	_intro_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vbox.add_child(_intro_label)

	_details_text = RichTextLabel.new()
	_details_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_details_text.bbcode_enabled = false
	_details_text.fit_content = false
	_details_text.scroll_active = true
	_details_text.selection_enabled = true
	_details_text.clip_contents = true
	_details_text.custom_minimum_size = Vector2(360.0, 120.0)
	root_vbox.add_child(_details_text)

	apply_localization()


## Re-applies localized title, buttons, and formatted warning details.
func apply_localization() -> void:
	title = Loc.t("export_validation_title")
	ok_button_text = Loc.t("export_validation_proceed_btn")
	cancel_button_text = Loc.t("export_validation_cancel_btn")
	if not _last_diagnostics.is_empty():
		_render_diagnostics(_last_diagnostics)


## Populates the dialog from `diagnostics` and opens it via `FocusLifecycle.open_modal`.
func open_for_diagnostics(diagnostics: Dictionary, fallback_ctrl: Control = null) -> void:
	_last_diagnostics = diagnostics.duplicate(true)
	apply_localization()
	_render_diagnostics(_last_diagnostics)
	var vp: Viewport = get_viewport()
	var clamped: Vector2i = DEFAULT_DIALOG_SIZE
	if vp != null:
		clamped = UIFeedbackCls.compute_clamped_dialog_size(
			DEFAULT_DIALOG_SIZE, vp.get_visible_rect().size
		)
	min_size = Vector2i(
		mini(DEFAULT_MIN_SIZE.x, clamped.x),
		mini(DEFAULT_MIN_SIZE.y, clamped.y)
	)
	FocusLifecycleCls.open_modal(self, get_ok_button(), fallback_ctrl, clamped)


## Returns the plain-text details currently displayed in the dialog (useful for tests).
func get_details_text() -> String:
	return _details_text.text if _details_text != null else ""


## Formats summary counts and affected beat codes into the intro label and details panel.
func _render_diagnostics(diagnostics: Dictionary) -> void:
	var summary_var: Variant = diagnostics.get("summary")
	var summary: Dictionary = summary_var if summary_var is Dictionary else {}
	var total: int = int(summary.get("total_warnings", 0))
	if _intro_label != null:
		var intro_fmt: String = Loc.t("export_validation_intro")
		_intro_label.text = (
			intro_fmt % total if intro_fmt.contains("%d") else "%s (%d)" % [intro_fmt, total]
		)
	var lines: Array[String] = []
	_append_category_section(
		lines,
		"export_diag_dropped_links",
		diagnostics.get("dropped_links", []),
		func(item: Dictionary) -> String:
			var tgt: String = str(item.get("target", "")).strip_edges()
			if tgt.is_empty():
				tgt = "<empty>"
			return "%s -> %s" % [_format_beat_ref(item), tgt]
	)
	_append_category_section(
		lines,
		"export_diag_external_links",
		diagnostics.get("external_chapter_links", []),
		func(item: Dictionary) -> String:
			var tgt_ch: String = str(item.get("target_chapter_id", ""))
			var tgt_uid: String = str(item.get("target_beat_uid", ""))
			return "%s -> %s::%s" % [_format_beat_ref(item), tgt_ch, tgt_uid]
	)
	_append_category_section(
		lines,
		"export_diag_ambiguous_links",
		diagnostics.get("ambiguous_links", []),
		func(item: Dictionary) -> String:
			return "%s -> %s" % [_format_beat_ref(item), str(item.get("target", ""))]
	)
	_append_category_section(
		lines,
		"export_diag_dangling_entities",
		diagnostics.get("dangling_entity_ids", []),
		func(item: Dictionary) -> String:
			return "%s: %s" % [_format_beat_ref(item), str(item.get("entity_id", ""))]
	)
	_append_category_section(
		lines,
		"export_diag_unresolved_speakers",
		diagnostics.get("unresolved_speakers", []),
		func(item: Dictionary) -> String:
			return "%s: %s" % [_format_beat_ref(item), str(item.get("speaker_cue", ""))]
	)
	_append_category_section(
		lines,
		"export_diag_dead_end_beats",
		diagnostics.get("dead_end_beats", []),
		func(item: Dictionary) -> String:
			return _format_beat_ref(item)
	)
	if _details_text != null:
		_details_text.text = "\n".join(lines).strip_edges()


## Appends one localized warning category section with bounded per-beat detail rows.
func _append_category_section(
	lines: Array[String],
	loc_key: String,
	items_var: Variant,
	formatter: Callable
) -> void:
	if not (items_var is Array):
		return
	var items: Array = items_var
	if items.is_empty():
		return
	var hdr_fmt: String = Loc.t(loc_key)
	var hdr: String = (
		hdr_fmt % items.size() if hdr_fmt.contains("%d")
		else "%s (%d)" % [hdr_fmt, items.size()]
	)
	lines.append(hdr)
	var shown: int = mini(items.size(), MAX_ITEMS_PER_CATEGORY)
	for i: int in range(shown):
		var item_var: Variant = items[i]
		if item_var is Dictionary:
			lines.append("  - %s" % str(formatter.call(item_var as Dictionary)))
	var hidden: int = items.size() - shown
	if hidden > 0:
		var more_fmt: String = Loc.t("export_diag_more_items")
		lines.append(
			"  " + (more_fmt % hidden if more_fmt.contains("%d") else "... +%d" % hidden)
		)
	lines.append("")


## Formats a beat diagnostic reference as `SEQ. <code> (<beat_uid>)`.
func _format_beat_ref(item: Dictionary) -> String:
	var seq: String = str(item.get("seq_code", "")).strip_edges()
	var uid: String = str(item.get("beat_uid", "")).strip_edges()
	if not seq.is_empty() and not uid.is_empty():
		return "SEQ. %s (%s)" % [seq, uid]
	if not seq.is_empty():
		return "SEQ. %s" % seq
	return uid
