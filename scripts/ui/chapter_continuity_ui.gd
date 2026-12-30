## Stage 2 chapter continuity recap editor and prior-chapters preview helper for Beat Studio.
class_name ChapterContinuityUI
extends RefCounted

## Preloaded continuity data helper (acyclic).
const ChapterContinuityCls = preload("res://scripts/data/chapter_continuity.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")


## Mounts the compact Chapter Continuity panel inside Stage 2 right after StoryMissionEdit.
static func build_stage2_continuity_ui(
	stage2_form: VBoxContainer,
	on_recap_committed: Callable,
	on_summarize_pressed: Callable
) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "ChapterContinuityPanel"
	panel.visible = false
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_ELEVATED, ThemeBuilder.BORDER, 4, 10, 8)
	)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 6)
	panel.add_child(vbox)

	var prior_box: VBoxContainer = VBoxContainer.new()
	prior_box.name = "PriorContinuityBox"
	prior_box.visible = false
	prior_box.add_theme_constant_override(&"separation", 4)
	vbox.add_child(prior_box)

	var prior_hdr: Label = Label.new()
	prior_hdr.name = "PriorContinuityHeader"
	prior_hdr.add_theme_font_size_override(&"font_size", 12)
	prior_hdr.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	prior_box.add_child(prior_hdr)

	var prior_preview: Label = Label.new()
	prior_preview.name = "PriorContinuityPreview"
	prior_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prior_preview.add_theme_font_size_override(&"font_size", 12)
	prior_preview.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	prior_box.add_child(prior_preview)

	var sep: HSeparator = HSeparator.new()
	sep.name = "PriorContinuitySep"
	prior_box.add_child(sep)

	var hdr_row: HBoxContainer = HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 8)
	vbox.add_child(hdr_row)

	var recap_hdr: Label = Label.new()
	recap_hdr.name = "ChapterContinuityHeader"
	recap_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_hdr.add_theme_font_size_override(&"font_size", 13)
	hdr_row.add_child(recap_hdr)

	var summarize_btn: Button = Button.new()
	summarize_btn.name = "SummarizeRecapBtn"
	summarize_btn.pressed.connect(on_summarize_pressed)
	hdr_row.add_child(summarize_btn)

	var recap_edit: TextEdit = TextEdit.new()
	recap_edit.name = "ChapterContinuityEdit"
	recap_edit.custom_minimum_size = Vector2(0, 68)
	recap_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recap_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	recap_edit.focus_exited.connect(on_recap_committed)
	TextEditFocusHelperCls.install_tab_traversal(recap_edit)
	vbox.add_child(recap_edit)

	stage2_form.add_child(panel)
	var mission_edit: Node = stage2_form.get_node_or_null("StoryMissionEdit")
	if mission_edit != null:
		stage2_form.move_child(panel, mission_edit.get_index() + 1)

	return {
		"panel": panel,
		"prior_box": prior_box,
		"prior_header": prior_hdr,
		"prior_preview": prior_preview,
		"recap_header": recap_hdr,
		"summarize_btn": summarize_btn,
		"recap_edit": recap_edit
	}


## Applies EN/RU labels and placeholders to the Stage 2 Chapter Continuity UI.
static func apply_localization(refs: Dictionary) -> void:
	var prior_hdr: Label = refs.get("prior_header") as Label
	if prior_hdr != null:
		prior_hdr.text = Loc.t("prior_continuity_hdr")
	var recap_hdr: Label = refs.get("recap_header") as Label
	if recap_hdr != null:
		recap_hdr.text = Loc.t("chapter_continuity_hdr")
	sync_offline_state(refs, DataStore.provider == "offline")
	var recap_edit: TextEdit = refs.get("recap_edit") as TextEdit
	if recap_edit != null:
		recap_edit.placeholder_text = Loc.t("chapter_continuity_ph")


## Updates SummarizeRecapBtn label and tooltip for Offline Mode vs live AI providers.
static func sync_offline_state(refs: Dictionary, is_offline: bool) -> void:
	var summarize_btn: Button = refs.get("summarize_btn") as Button
	if summarize_btn == null or summarize_btn.disabled:
		return
	summarize_btn.text = (
		Loc.t("chapter_continuity_copy_prompt_btn")
		if is_offline else Loc.t("chapter_continuity_ai_btn")
	)
	summarize_btn.tooltip_text = (
		Loc.t("chapter_continuity_copy_prompt_tip")
		if is_offline else Loc.t("chapter_continuity_ai_tip")
	)


## Refreshes panel visibility, prior-chapters preview, and active chapter recap text.
static func refresh_from_project(
	refs: Dictionary,
	project: Dictionary,
	active_chapter: Dictionary,
	lang: String
) -> void:
	var panel: Control = refs.get("panel") as Control
	var prior_box: Control = refs.get("prior_box") as Control
	var prior_preview: Label = refs.get("prior_preview") as Label
	var recap_edit: TextEdit = refs.get("recap_edit") as TextEdit
	if panel == null or recap_edit == null:
		return
	var chs_var: Variant = project.get("chapters")
	var ch_count: int = (chs_var as Array).size() if chs_var is Array else 0
	panel.visible = (ch_count > 1)
	recap_edit.text = str(active_chapter.get("continuity_summary", ""))
	if prior_box == null or prior_preview == null:
		return
	var active_id: String = str(active_chapter.get("id", ""))
	var prior_text: String = ChapterContinuityCls.build_prior_chapters_recap(
		project, active_id, lang
	)
	prior_box.visible = (ch_count > 1 and not prior_text.is_empty())
	prior_preview.text = prior_text


## Copies the recap TextEdit value into `active_chapter["continuity_summary"]`.
static func sync_to_chapter(refs: Dictionary, active_chapter: Dictionary) -> void:
	var recap_edit: TextEdit = refs.get("recap_edit") as TextEdit
	if recap_edit != null and not active_chapter.is_empty():
		active_chapter["continuity_summary"] = recap_edit.text


## Commits a recap edit and returns true when the stored value changed.
static func commit_recap_edit(refs: Dictionary, active_chapter: Dictionary) -> bool:
	var recap_edit: TextEdit = refs.get("recap_edit") as TextEdit
	if recap_edit == null or active_chapter.is_empty():
		return false
	if str(active_chapter.get("continuity_summary", "")) == recap_edit.text:
		return false
	active_chapter["continuity_summary"] = recap_edit.text
	return true


## Enables or disables the AI Summarize button while a recap stream is active.
static func set_streaming_state(refs: Dictionary, active: bool) -> void:
	var btn: Button = refs.get("summarize_btn") as Button
	if btn == null:
		return
	btn.disabled = active
	if active:
		btn.text = Loc.t("chapter_continuity_ai_busy")
	else:
		sync_offline_state(refs, DataStore.provider == "offline")
