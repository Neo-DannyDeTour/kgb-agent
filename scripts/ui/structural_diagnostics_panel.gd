## Compact, non-blocking EN/RU diagnostics panel for treatment and Fountain validation reports.
class_name StructuralDiagnosticsPanel
extends PanelContainer

## Emitted when the user clicks the one-click Strip Fences button in Fountain mode.
signal strip_fences_requested

## Emitted when the user clicks Fix with AI to stream a single targeted repair pass.
signal fix_with_ai_requested

## Stateless structural validator preload for synchronous offline checks.
const StructuralValidatorCls = preload("res://scripts/data/structural_validator.gd")

## Shared focus lifecycle helper for async busy button handoff and restoration.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Color constants matching the dark studio theme for status pills and issue severities.
const COLOR_OK: Color = Color(0.24, 0.78, 0.48, 1.0)
const COLOR_WARN: Color = Color(0.96, 0.68, 0.16, 1.0)
const COLOR_ERR: Color = Color(0.95, 0.34, 0.34, 1.0)
const COLOR_MUTED: Color = Color(0.61, 0.64, 0.69, 1.0)

## Active panel mode (`"treatment"` or `"fountain"`).
var _mode: String = "treatment"

## Most recent validation report dictionary for re-rendering on language changes.
var _last_report: Dictionary = {}

## True when the issue details list is collapsed.
var _collapsed: bool = false

## True while an AI stream is active (disables Fix with AI button).
var _ai_busy: bool = false

## True when Offline Mode is active (relabels Fix with AI to Copy Repair Prompt).
var _offline_mode: bool = false

var _toggle_btn: Button = null
var _title_lbl: Label = null
var _badge_lbl: Label = null
var _strip_btn: Button = null
var _fix_ai_btn: Button = null
var _body_vbox: VBoxContainer = null
var _summary_lbl: Label = null
var _issues_rich: RichTextLabel = null


## Builds the compact diagnostics UI layout programmatically.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_offline_mode = (DataStore.provider == "offline")
	_build_ui()
	apply_localization()
	if not Events.provider_changed.is_connected(_on_provider_changed):
		Events.provider_changed.connect(_on_provider_changed)


## Disconnects global Events listeners when leaving the scene tree.
func _exit_tree() -> void:
	if Events.provider_changed.is_connected(_on_provider_changed):
		Events.provider_changed.disconnect(_on_provider_changed)


## Updates repair button label and tooltip when the active AI provider changes.
func _on_provider_changed(provider: String, _model: String) -> void:
	sync_offline_state(provider == "offline")


## Updates repair button label and tooltip for Offline Mode vs live AI providers.
func sync_offline_state(is_offline: bool) -> void:
	_offline_mode = is_offline
	_apply_fix_button_copy()


## Configures panel mode (`"treatment"` or `"fountain"`) and refreshes labels.
func configure(mode: String) -> void:
	_mode = "fountain" if mode == "fountain" else "treatment"
	if _title_lbl != null:
		apply_localization()


## Creates, configures, and attaches a diagnostics panel into `parent`.
static func create_in(parent: Node, mode: String) -> PanelContainer:
	var panel: PanelContainer = new()
	panel.call(&"configure", mode)
	parent.add_child(panel)
	return panel


## Runs treatment validation synchronously and displays the report (or clears when empty).
func validate_and_show_treatment(
	text: String,
	planned_beats: Array[Dictionary],
	framework_id: String,
	lang: String,
	context: Dictionary = {}
) -> Dictionary:
	if text.strip_edges().is_empty():
		clear_report()
		return {}
	var rep: Dictionary = StructuralValidatorCls.validate_treatment(
		text, planned_beats, framework_id, lang, context
	)
	set_report(rep)
	return rep


## Runs Fountain lint validation synchronously and displays the report (or clears when empty).
func validate_and_show_fountain(
	fountain_text: String,
	context: Dictionary = {}
) -> Dictionary:
	if fountain_text.strip_edges().is_empty():
		clear_report()
		return {}
	var rep: Dictionary = StructuralValidatorCls.validate_fountain(fountain_text, context)
	set_report(rep)
	return rep


## Returns a copy of the most recent validation report dictionary.
func get_last_report() -> Dictionary:
	return _last_report.duplicate(true)


## Disables or enables the Fix with AI button while an AI stream is active.
func set_ai_busy(busy: bool) -> void:
	_ai_busy = busy
	if _fix_ai_btn != null:
		FocusLifecycleCls.set_button_async_busy(
			_fix_ai_btn, _ai_busy, [_strip_btn, _toggle_btn, _issues_rich]
		)


## Strips markdown code fences from `text` via [StructuralValidator.strip_markdown_fences].
static func strip_fences(text: String) -> String:
	return StructuralValidatorCls.strip_markdown_fences(text)


## Strips `<think>...</think>` blocks from `text` via [StructuralValidator.strip_think_blocks].
static func strip_think_blocks(text: String) -> String:
	return StructuralValidatorCls.strip_think_blocks(text)


## Updates the panel with a new validation report dictionary from [StructuralValidator].
func set_report(report: Dictionary) -> void:
	_last_report = report.duplicate(true)
	if _title_lbl == null:
		return
	_render_report()


## Clears the current report and resets the panel to idle state.
func clear_report() -> void:
	_last_report = {}
	if _title_lbl == null:
		return
	_render_report()


## Re-renders all headers, badges, buttons, and issue descriptions in the active language.
func apply_localization() -> void:
	if _title_lbl == null:
		return
	_offline_mode = (DataStore.provider == "offline")
	_title_lbl.text = (
		Loc.t("val_fountain_hdr") if _mode == "fountain" else Loc.t("val_treatment_hdr")
	)
	_strip_btn.text = Loc.t("val_strip_fences_btn")
	_apply_fix_button_copy()
	_render_report()


## Applies offline-aware label and tooltip to `_fix_ai_btn`.
func _apply_fix_button_copy() -> void:
	if _fix_ai_btn == null:
		return
	_fix_ai_btn.text = (
		Loc.t("val_copy_repair_prompt_btn") if _offline_mode else Loc.t("val_fix_ai_btn")
	)
	_fix_ai_btn.tooltip_text = (
		Loc.t("val_copy_repair_prompt_tip") if _offline_mode else Loc.t("val_fix_ai_tip")
	)


## Constructs header row, action buttons, metrics summary, and scrollable issues list.
func _build_ui() -> void:
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 4)
	add_child(root_vbox)

	var hdr_row: HFlowContainer = HFlowContainer.new()
	hdr_row.add_theme_constant_override("h_separation", 6)
	hdr_row.add_theme_constant_override("v_separation", 4)
	root_vbox.add_child(hdr_row)

	_toggle_btn = Button.new()
	_toggle_btn.text = "▾"
	_toggle_btn.flat = true
	_toggle_btn.custom_minimum_size = Vector2(22, 0)
	_toggle_btn.pressed.connect(_on_toggle_collapsed)
	hdr_row.add_child(_toggle_btn)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 13)
	hdr_row.add_child(_title_lbl)

	_badge_lbl = Label.new()
	_badge_lbl.add_theme_font_size_override("font_size", 12)
	_badge_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hdr_row.add_child(_badge_lbl)

	_strip_btn = Button.new()
	_strip_btn.visible = false
	_strip_btn.add_theme_font_size_override("font_size", 12)
	_strip_btn.pressed.connect(func() -> void: strip_fences_requested.emit())
	hdr_row.add_child(_strip_btn)

	_fix_ai_btn = Button.new()
	_fix_ai_btn.visible = false
	_fix_ai_btn.disabled = _ai_busy
	_fix_ai_btn.add_theme_font_size_override("font_size", 12)
	_fix_ai_btn.pressed.connect(func() -> void: fix_with_ai_requested.emit())
	hdr_row.add_child(_fix_ai_btn)

	_body_vbox = VBoxContainer.new()
	_body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_vbox.add_theme_constant_override("separation", 3)
	root_vbox.add_child(_body_vbox)

	_summary_lbl = Label.new()
	_summary_lbl.add_theme_font_size_override("font_size", 12)
	_summary_lbl.add_theme_color_override("font_color", COLOR_MUTED)
	_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_vbox.add_child(_summary_lbl)

	_issues_rich = RichTextLabel.new()
	_issues_rich.bbcode_enabled = true
	_issues_rich.fit_content = false
	_issues_rich.scroll_active = true
	_issues_rich.selection_enabled = true
	_issues_rich.focus_mode = Control.FOCUS_ALL
	_issues_rich.custom_minimum_size = Vector2(0, 76)
	_issues_rich.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_issues_rich.add_theme_font_size_override("normal_font_size", 12)
	_body_vbox.add_child(_issues_rich)


## Toggles visibility of the summary and issue list body.
func _on_toggle_collapsed() -> void:
	_collapsed = not _collapsed
	_toggle_btn.text = "▸" if _collapsed else "▾"
	_body_vbox.visible = not _collapsed


## Renders `_last_report` into header status pill, summary line, action button, and issue list.
func _render_report() -> void:
	if _last_report.is_empty():
		_badge_lbl.text = Loc.t("val_status_idle")
		_badge_lbl.add_theme_color_override("font_color", COLOR_MUTED)
		_strip_btn.visible = false
		if _fix_ai_btn != null:
			_fix_ai_btn.visible = false
		_summary_lbl.text = ""
		_summary_lbl.visible = false
		_issues_rich.text = ""
		_issues_rich.visible = false
		return

	var has_err: bool = bool(_last_report.get("has_errors", false))
	var has_warn: bool = bool(_last_report.get("has_warnings", false))
	var issues_var: Variant = _last_report.get("issues")
	var issues: Array = issues_var if issues_var is Array else []
	var issue_count: int = issues.size()

	if has_err:
		_badge_lbl.text = Loc.t("val_status_issues_fmt") % issue_count
		_badge_lbl.add_theme_color_override("font_color", COLOR_ERR)
	elif has_warn:
		_badge_lbl.text = Loc.t("val_status_issues_fmt") % issue_count
		_badge_lbl.add_theme_color_override("font_color", COLOR_WARN)
	else:
		_badge_lbl.text = Loc.t("val_status_clean")
		_badge_lbl.add_theme_color_override("font_color", COLOR_OK)

	_strip_btn.visible = _mode == "fountain" and (
		bool(_last_report.get("has_code_fences", false))
		or bool(_last_report.get("has_think_blocks", false))
	)
	if _fix_ai_btn != null:
		_fix_ai_btn.visible = has_err or has_warn
		FocusLifecycleCls.set_button_async_busy(
			_fix_ai_btn, _ai_busy, [_strip_btn, _toggle_btn, _issues_rich]
		)
	_summary_lbl.visible = true
	_summary_lbl.text = _format_summary_line()

	_issues_rich.visible = true
	if issues.is_empty():
		_issues_rich.text = "[color=#3DC77A]✓ %s[/color]" % Loc.t("val_all_checks_passed")
		return

	var lines: Array[String] = []
	for item_var: Variant in issues:
		if item_var is Dictionary:
			lines.append(_format_issue_bbcode(item_var))
	_issues_rich.text = "\n".join(lines)


## Formats the compact KPI summary line for either treatment or Fountain reports.
func _format_summary_line() -> String:
	if _mode == "fountain":
		var h_ok: bool = bool(_last_report.get("has_scene_heading", false))
		var f_has: bool = bool(_last_report.get("has_code_fences", false))
		var cl_var: Variant = _last_report.get("cliche_matches")
		var cl_cnt: int = (cl_var as Array).size() if cl_var is Array else 0
		return Loc.t("val_fountain_summary_fmt") % [
			Loc.t("val_ok") if h_ok else Loc.t("val_missing"),
			Loc.t("val_yes") if f_has else Loc.t("val_no"),
			cl_cnt
		]

	var m_var: Variant = _last_report.get("metrics")
	var m: Dictionary = m_var if m_var is Dictionary else {}
	var cl_var2: Variant = m.get("cliche_matches")
	var cl_cnt2: int = (cl_var2 as Array).size() if cl_var2 is Array else 0
	return Loc.t("val_treatment_summary_fmt") % [
		int(m.get("covered_beats_count", 0)),
		int(m.get("planned_beats_count", 0)),
		int(m.get("but_count", 0)),
		int(m.get("therefore_count", 0)),
		cl_cnt2
	]


## Formats a single structured validation issue dictionary as a localized BBCode line.
func _format_issue_bbcode(issue: Dictionary) -> String:
	var sev: String = str(issue.get("severity", "info"))
	var sev_color: String = "#60A5FA"
	var sev_tag: String = Loc.t("val_sev_info")
	if sev == "error":
		sev_color = "#F25757"
		sev_tag = Loc.t("val_sev_error")
	elif sev == "warning":
		sev_color = "#F5AD29"
		sev_tag = Loc.t("val_sev_warning")
	var msg: String = _format_issue_message(
		str(issue.get("code", "")), issue.get("params")
	)
	var safe_msg: String = msg.replace("[", "[lb]")
	return "[color=%s][b][lb]%s][/b][/color] %s" % [sev_color, sev_tag, safe_msg]


## Translates an issue `code` and `params` dictionary into localized EN/RU text.
func _format_issue_message(code: String, params_var: Variant) -> String:
	var p: Dictionary = params_var if params_var is Dictionary else {}
	var out: String = code
	match code:
		"empty_treatment":
			out = Loc.t("val_issue_empty_treatment")
		"missing_beats":
			out = Loc.t("val_issue_missing_beats_fmt") % _join_prefixed_ints(p.get("ids"), "#")
		"missing_cards":
			out = Loc.t("val_issue_missing_cards_fmt") % _join_strings(p.get("labels"))
		"low_causality":
			out = Loc.t("val_issue_low_causality_fmt") % [
				int(p.get("but_count", 0)), int(p.get("therefore_count", 0))
			]
		"and_then_connector":
			out = Loc.t("val_issue_and_then_fmt") % int(p.get("count", 0))
		"cliches_found":
			out = Loc.t("val_issue_cliches_fmt") % [
				int(p.get("count", 0)), _join_strings(p.get("matches"))
			]
		"missing_framework_terms":
			out = Loc.t("val_issue_framework_fmt") % [
				str(p.get("framework_id", "")), _join_strings(p.get("terms"))
			]
		"missing_propp_moves":
			out = Loc.t("val_issue_missing_propp_moves_fmt") % [
				int(p.get("covered", 0)),
				int(p.get("total", 0)),
				_join_strings(p.get("missing"))
			]
		"missing_propp_archetypes":
			out = Loc.t("val_issue_missing_propp_arch_fmt") % _join_strings(p.get("missing"))
		"craft_lens_violation":
			var lens_id: String = str(p.get("lens_id", ""))
			var lens_matches: String = _join_strings(p.get("matches"))
			var reason: String = str(p.get("reason", "abstraction")).strip_edges().to_lower()
			var fmt_key: String = "val_issue_craft_lens_fmt"
			match reason:
				"visual_vs_dialogue":
					fmt_key = "val_issue_craft_lens_visual_fmt"
				"causality":
					fmt_key = "val_issue_craft_lens_causality_fmt"
				"obstacle_conflict":
					fmt_key = "val_issue_craft_lens_obstacle_fmt"
				"hooks_and_tension":
					fmt_key = "val_issue_craft_lens_hooks_fmt"
			out = Loc.t(fmt_key) % [lens_id, lens_matches]
		"missing_tagged_entities":
			out = Loc.t("val_issue_missing_entities_fmt") % [
				int(p.get("count", 0)), _join_strings(p.get("names"))
			]
		"unregistered_character_cues":
			out = Loc.t("val_issue_unregistered_cues_fmt") % [
				int(p.get("count", 0)), _join_strings(p.get("speakers"))
			]
		"unaddressed_branches":
			out = Loc.t("val_issue_unaddressed_branches_fmt") % _join_strings(p.get("labels"))
		"empty_fountain":
			out = Loc.t("val_issue_empty_fountain")
		"markdown_code_fences":
			out = Loc.t("val_issue_code_fences_fmt") % int(p.get("count", 0))
		"missing_scene_heading":
			out = Loc.t("val_issue_missing_heading")
		"unclosed_parenthetical":
			out = Loc.t("val_issue_unclosed_paren_fmt") % _join_prefixed_ints(p.get("lines"), "")
		"leaked_think_blocks":
			out = Loc.t("val_issue_think_blocks_fmt") % int(p.get("count", 1))
	return out


## Joins an array of integers with an optional prefix (e.g. `"#"`).
static func _join_prefixed_ints(arr_var: Variant, prefix: String) -> String:
	if not (arr_var is Array):
		return ""
	var arr: Array = arr_var
	var parts: Array[String] = []
	for item_var: Variant in arr:
		parts.append("%s%d" % [prefix, int(item_var)])
	return ", ".join(parts)


## Joins an array of strings with comma separators.
static func _join_strings(arr_var: Variant) -> String:
	if not (arr_var is Array):
		return ""
	var arr: Array = arr_var
	var parts: Array[String] = []
	for item_var: Variant in arr:
		parts.append(str(item_var))
	return ", ".join(parts)
