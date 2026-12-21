## Top-level application shell managing header status, language toggle, and 9 workspace tabs.
class_name MainController
extends Control

## Tab index constants for the main workspace [TabContainer].
const TAB_PROJECTS: int = 0
const TAB_BEAT_STUDIO: int = 1
const TAB_SCRIPT: int = 2
const TAB_REF_BOARD: int = 3
const TAB_55_BEATS: int = 4
const TAB_PROPP_LAB: int = 5
const TAB_FRAMEWORKS: int = 6
const TAB_HISTORY: int = 7
const TAB_SETTINGS: int = 8

## Preloaded application icon texture applied at runtime outside headless mode.
const APP_ICON: Texture2D = preload("res://icon.png")

## Schema helper preload for resolving active chapter titles in the header badge.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Shortcut helper preload for cross-platform modifier labels and modal/focus guards.
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Localized shortcut reference dialog preload.
const ShortcutHelpDialogCls = preload("res://scripts/ui/shortcut_help_dialog.gd")

## Ordered InputMap action names for direct tab switching (`tab_1` .. `tab_9`).
const TAB_ACTIONS: Array[StringName] = [
	&"tab_1", &"tab_2", &"tab_3", &"tab_4", &"tab_5",
	&"tab_6", &"tab_7", &"tab_8", &"tab_9"
]

## InputMap actions routed directly to the active tab's `handle_shortcut_action()`.
const TAB_DISPATCH_ACTIONS: Array[StringName] = [
	&"save", &"find", &"new_item", &"export", &"zoom_in", &"zoom_out", &"zoom_reset",
	&"fmt_scene", &"fmt_action", &"fmt_character", &"fmt_paren", &"fmt_dialogue",
	&"fmt_transition", &"fmt_note", &"beat_prev", &"beat_next", &"toggle_preview",
	&"cancel_or_clear"
]

## Non-text-input actions routed to the active tab when no text field owns focus.
const NON_TEXT_TAB_ACTIONS: Array[StringName] = [&"delete_item", &"duplicate_item"]

## Ordered tab scene definitions (`[loc_key, scene_path]`).
const TAB_DEFS: Array[Array] = [
	["tab_projects", "res://scenes/tabs/projects_tab.tscn"],
	["tab_beat_studio", "res://scenes/tabs/beat_studio_tab.tscn"],
	["tab_script", "res://scenes/tabs/screenplay_tab.tscn"],
	["tab_ref_board", "res://scenes/tabs/ref_board_tab.tscn"],
	["tab_55_beats", "res://scenes/tabs/beats_library_tab.tscn"],
	["tab_propp_lab", "res://scenes/tabs/propp_lab_tab.tscn"],
	["tab_frameworks_craft", "res://scenes/tabs/frameworks_lessons_tab.tscn"],
	["tab_history", "res://scenes/tabs/history_tab.tscn"],
	["tab_settings", "res://scenes/tabs/ai_settings_tab.tscn"]
]

## Cached Ollama daemon connection status.
var _ollama_connected: bool = false

## True while AI generation is streaming.
var _is_streaming: bool = false

## Ordered navigation buttons in the top bar.
var _nav_buttons: Array[Button] = []

## Read-only localized shortcut reference dialog opened via F1, Cmd/Ctrl+/, or header button.
var _shortcut_dialog: ShortcutHelpDialogCls = null

## Top bar title label.
@onready var _app_title: Label = $RootVBox/TopBar/Margin/HeaderHBox/AppTitle

## Top bar navigation container.
@onready var _nav_row: HBoxContainer = $RootVBox/TopBar/Margin/HeaderHBox/NavRow

## Active project badge label in the top bar.
@onready var _active_project_badge: Label = $RootVBox/TopBar/Margin/HeaderHBox/ActiveProjectBadge

## EN/RU language toggle button.
@onready var _lang_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/LangBtn

## Keyboard shortcuts reference button in the top bar.
@onready var _shortcuts_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/ShortcutsBtn

## Status dot indicator label next to provider badge.
@onready var _status_dot: Label = $RootVBox/TopBar/Margin/HeaderHBox/StatusDot

## Provider and active model readout label.
@onready var _provider_badge: Label = $RootVBox/TopBar/Margin/HeaderHBox/ProviderBadge

## Main multi-tab container holding all 5 workspace scenes.
@onready var _tab_container: TabContainer = $RootVBox/ContentMargin/TabContainer


## Configures window size, mounts tabs, connects signals, and probes Ollama connectivity.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	if DisplayServer.get_name() != "headless":
		var win: Window = get_window()
		if win != null:
			win.min_size = Vector2i(1200, 740)
		var icon_img: Image = APP_ICON.get_image()
		if icon_img != null and not icon_img.is_empty():
			DisplayServer.set_icon(icon_img)

	_collect_nav_buttons()
	_mount_tab_scenes()
	_shortcut_dialog = ShortcutHelpDialogCls.new()
	add_child(_shortcut_dialog)
	_connect_signals()
	_provider_badge.visible = false
	_apply_localized_header()
	_update_active_project_badge()
	_update_status_badge()
	select_tab(0)
	AIBackend.check_ollama_connection()


## Disconnects global Events signals on exit tree.
func _exit_tree() -> void:
	if Events.ollama_status_changed.is_connected(_on_ollama_status_changed):
		Events.ollama_status_changed.disconnect(_on_ollama_status_changed)
	if Events.provider_changed.is_connected(_on_provider_changed):
		Events.provider_changed.disconnect(_on_provider_changed)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	if Events.generation_started.is_connected(_on_generation_started):
		Events.generation_started.disconnect(_on_generation_started)
	if Events.generation_finished.is_connected(_on_generation_finished):
		Events.generation_finished.disconnect(_on_generation_finished)
	if Events.generation_error.is_connected(_on_generation_error):
		Events.generation_error.disconnect(_on_generation_error)
	if Events.send_formula_to_studio.is_connected(_on_route_to_studio_formula):
		Events.send_formula_to_studio.disconnect(_on_route_to_studio_formula)
	if Events.use_framework_in_studio.is_connected(_on_route_to_studio_framework):
		Events.use_framework_in_studio.disconnect(_on_route_to_studio_framework)
	if Events.add_beat_to_studio.is_connected(_on_route_to_studio_beat):
		Events.add_beat_to_studio.disconnect(_on_route_to_studio_beat)
	if Events.open_beat_in_library.is_connected(_on_route_to_library):
		Events.open_beat_in_library.disconnect(_on_route_to_library)
	if Events.switch_main_tab.is_connected(select_tab):
		Events.switch_main_tab.disconnect(select_tab)
	if Events.project_opened.is_connected(_on_project_badge_dirty):
		Events.project_opened.disconnect(_on_project_badge_dirty)
	if Events.project_created.is_connected(_on_project_badge_dirty):
		Events.project_created.disconnect(_on_project_badge_dirty)
	if Events.project_deleted.is_connected(_on_project_badge_dirty):
		Events.project_deleted.disconnect(_on_project_badge_dirty)
	if Events.project_saved.is_connected(_on_project_badge_dirty):
		Events.project_saved.disconnect(_on_project_badge_dirty)
	if Events.active_chapter_changed.is_connected(_on_project_context_changed):
		Events.active_chapter_changed.disconnect(_on_project_context_changed)
	if Events.project_structure_changed.is_connected(_on_project_context_changed):
		Events.project_structure_changed.disconnect(_on_project_context_changed)


## Dispatches centralized InputMap shortcuts globally and to the active workspace tab.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if _shortcut_dialog != null and _shortcut_dialog.visible:
		if key_event.is_action_pressed(&"shortcut_help", false, true):
			_shortcut_dialog.hide()
			get_viewport().set_input_as_handled()
		return
	if ShortcutHelperCls.has_open_dialog(self, _shortcut_dialog):
		return
	if _handle_global_shortcut(key_event):
		get_viewport().set_input_as_handled()


## Handles shell-level shortcuts and forwards tab actions to the active workspace tab.
func _handle_global_shortcut(event: InputEventKey) -> bool:
	if event.is_action_pressed(&"shortcut_help", false, true):
		_open_shortcut_help()
		return true
	if _handle_tab_switch_shortcut(event):
		return true
	var text_focused: bool = ShortcutHelperCls.is_text_input_focused(get_viewport())
	if not text_focused and _handle_undo_redo_shortcut(event):
		return true
	for action_name: StringName in TAB_DISPATCH_ACTIONS:
		if event.is_action_pressed(action_name, false, true):
			return _dispatch_to_active_tab(action_name)
	if not text_focused:
		for action_name: StringName in NON_TEXT_TAB_ACTIONS:
			if event.is_action_pressed(action_name, false, true):
				return _dispatch_to_active_tab(action_name)
	return false


## Handles direct (`tab_1..9`) and cyclic (`tab_next`/`tab_prev`) tab switching shortcuts.
func _handle_tab_switch_shortcut(event: InputEventKey) -> bool:
	for idx: int in range(TAB_ACTIONS.size()):
		if event.is_action_pressed(TAB_ACTIONS[idx], false, true):
			select_tab(idx)
			return true
	var count: int = _tab_container.get_tab_count()
	if count > 1 and event.is_action_pressed(&"tab_next", false, true):
		select_tab((_tab_container.current_tab + 1) % count)
		return true
	if count > 1 and event.is_action_pressed(&"tab_prev", false, true):
		select_tab((_tab_container.current_tab - 1 + count) % count)
		return true
	return false


## Handles project-level undo and redo when focus is outside native text editing controls.
func _handle_undo_redo_shortcut(event: InputEventKey) -> bool:
	if DataStore.active_project_id.is_empty():
		return false
	if event.is_action_pressed(&"redo", false, true):
		DataStore.redo_project()
		return true
	if event.is_action_pressed(&"undo", false, true):
		DataStore.undo_project()
		return true
	return false


## Routes an InputMap action name to the active tab's optional `handle_shortcut_action()` method.
func _dispatch_to_active_tab(action_name: StringName) -> bool:
	var tab_ctrl: Control = _tab_container.get_current_tab_control()
	if tab_ctrl != null and tab_ctrl.has_method(&"handle_shortcut_action"):
		return bool(tab_ctrl.call(&"handle_shortcut_action", action_name))
	return false


## Opens the localized keyboard shortcuts reference dialog centered on screen.
func _open_shortcut_help() -> void:
	if _shortcut_dialog != null:
		_shortcut_dialog.open_centered()


## Switches the active workspace tab and updates navigation button states.
func select_tab(tab_index: int) -> void:
	var count: int = _tab_container.get_tab_count()
	if count == 0:
		return
	var clamped: int = clampi(tab_index, 0, count - 1)
	_tab_container.current_tab = clamped
	for i: int in range(_nav_buttons.size()):
		_nav_buttons[i].set_pressed_no_signal(i == clamped)


## Verifies mandatory UI node references in `_ready()`.
func _verify_invariants() -> void:
	assert(_app_title != null)
	assert(_nav_row != null)
	assert(_active_project_badge != null)
	assert(_lang_btn != null)
	assert(_shortcuts_btn != null)
	assert(_status_dot != null)
	assert(_provider_badge != null)
	assert(_tab_container != null)


## Collects top bar navigation buttons and binds click handlers.
func _collect_nav_buttons() -> void:
	_nav_buttons.clear()
	var children: Array[Node] = _nav_row.get_children()
	for i: int in range(children.size()):
		var child: Node = children[i]
		if child is Button:
			var btn: Button = child
			var tab_idx: int = _nav_buttons.size()
			_nav_buttons.append(btn)
			btn.pressed.connect(func() -> void: select_tab(tab_idx))


## Instantiates the 5 workspace tab scenes via threaded ResourceLoader with missing-scene guard.
func _mount_tab_scenes() -> void:
	for tab_def: Array in TAB_DEFS:
		var tab_title: String = Loc.t(str(tab_def[0]))
		var scene_path: String = str(tab_def[1])
		var tab_node: Control = null

		if ResourceLoader.exists(scene_path):
			var req_err: Error = ResourceLoader.load_threaded_request(scene_path)
			if req_err == OK:
				var res: Resource = ResourceLoader.load_threaded_get(scene_path)
				if res is PackedScene:
					var packed: PackedScene = res
					var inst: Node = packed.instantiate()
					if inst is Control:
						tab_node = inst
					elif inst != null:
						inst.queue_free()

		if tab_node == null:
			tab_node = _make_placeholder_tab(tab_title, scene_path)

		tab_node.name = tab_title
		_tab_container.add_child(tab_node)


## Creates a fallback placeholder panel if a tab scene is not yet on disk.
func _make_placeholder_tab(tab_title: String, scene_path: String) -> Control:
	var panel: PanelContainer = PanelContainer.new()
	var label: Label = Label.new()
	label.text = "%s\nWaiting for scene: %s" % [tab_title, scene_path]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(label)
	return panel


## Connects header buttons and global [Events] signals.
func _connect_signals() -> void:
	_lang_btn.pressed.connect(_on_lang_pressed)
	_shortcuts_btn.pressed.connect(_open_shortcut_help)
	Events.ollama_status_changed.connect(_on_ollama_status_changed)
	Events.provider_changed.connect(_on_provider_changed)
	Events.language_changed.connect(_on_language_changed)
	Events.generation_started.connect(_on_generation_started)
	Events.generation_finished.connect(_on_generation_finished)
	Events.generation_error.connect(_on_generation_error)
	Events.send_formula_to_studio.connect(_on_route_to_studio_formula)
	Events.use_framework_in_studio.connect(_on_route_to_studio_framework)
	Events.add_beat_to_studio.connect(_on_route_to_studio_beat)
	Events.open_beat_in_library.connect(_on_route_to_library)
	Events.switch_main_tab.connect(select_tab)
	Events.project_opened.connect(_on_project_badge_dirty)
	Events.project_created.connect(_on_project_badge_dirty)
	Events.project_deleted.connect(_on_project_badge_dirty)
	Events.project_saved.connect(_on_project_badge_dirty)
	Events.active_chapter_changed.connect(_on_project_context_changed)
	Events.project_structure_changed.connect(_on_project_context_changed)


## Updates top-bar title, tab buttons, and EN/RU toggle label to match current language.
func _apply_localized_header() -> void:
	_app_title.text = Loc.t("app_title")
	for i: int in range(mini(_nav_buttons.size(), TAB_DEFS.size())):
		_nav_buttons[i].text = Loc.t(str(TAB_DEFS[i][0]))
	_lang_btn.text = "%s: %s" % [Loc.t("lang_btn_prefix"), DataStore.language.to_upper()]
	_shortcuts_btn.text = Loc.t("shortcuts_btn")
	_shortcuts_btn.tooltip_text = ShortcutHelperCls.format_shortcut(Loc.t("shortcuts_btn_tip"))
	if _shortcut_dialog != null:
		_shortcut_dialog.refresh_content()


## Updates the active project badge text and color in the top bar.
func _update_active_project_badge() -> void:
	var prefix: String = Loc.t("active_project_prefix")
	var pid: String = DataStore.active_project_id
	if pid.is_empty():
		_active_project_badge.text = "%s: %s" % [prefix, Loc.t("no_active_project")]
		_active_project_badge.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
		return
	var proj: Dictionary = DataStore.load_project(pid)
	var proj_title: String = str(proj.get("title", pid)).strip_edges()
	if proj_title.is_empty():
		proj_title = pid
	var active_ch: Dictionary = ProjectSchemaCls.get_active_chapter(proj)
	var ch_title: String = str(active_ch.get("title", "")).strip_edges()
	if ch_title.is_empty():
		_active_project_badge.text = "%s: %s" % [prefix, proj_title]
	else:
		_active_project_badge.text = "%s: %s / %s" % [prefix, proj_title, ch_title]
	_active_project_badge.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_OK)


## Updates status dot color and localized hover tooltip (model badge stays in Settings).
func _update_status_badge() -> void:
	var prov: String = DataStore.provider
	var model: String = DataStore.get_active_model()
	_provider_badge.visible = false
	if _is_streaming:
		_status_dot.modulate = ThemeBuilder.STATUS_WARN
		_status_dot.tooltip_text = Loc.t("status_streaming")
		return
	var ok: bool = false
	var ok_key: String = "status_ollama_ok"
	var err_key: String = "status_ollama_err"
	match prov:
		"gemini":
			ok = not DataStore.gemini_api_key.strip_edges().is_empty()
			ok_key = "status_gemini_ok"
			err_key = "status_gemini_err"
		"claude":
			ok = not DataStore.claude_api_key.strip_edges().is_empty()
			ok_key = "status_claude_ok"
			err_key = "status_claude_err"
		"openai":
			ok = not DataStore.openai_api_key.strip_edges().is_empty()
			ok_key = "status_openai_ok"
			err_key = "status_openai_err"
		"custom":
			ok = (
				not DataStore.custom_base_url.strip_edges().is_empty()
				and not DataStore.custom_model.strip_edges().is_empty()
			)
			ok_key = "status_custom_ok"
			err_key = "status_custom_err"
		_:
			ok = _ollama_connected
	_status_dot.modulate = ThemeBuilder.STATUS_OK if ok else ThemeBuilder.STATUS_ERR
	_status_dot.tooltip_text = (
		"%s (%s)" % [Loc.t(ok_key), model] if ok else Loc.t(err_key)
	)


## Toggles between English (`"en"`) and Russian (`"ru"`).
func _on_lang_pressed() -> void:
	var next_lang: String = "ru" if DataStore.language == "en" else "en"
	DataStore.set_language(next_lang)


## Updates local Ollama connectivity state in header status indicator.
func _on_ollama_status_changed(connected: bool, _error_message: String) -> void:
	_ollama_connected = connected
	_update_status_badge()


## Refreshes header badge when active provider or model changes.
func _on_provider_changed(_provider: String, _model: String) -> void:
	_update_status_badge()


## Refreshes header labels and status tooltip when language changes.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_header()
	_update_active_project_badge()
	_update_status_badge()


## Refreshes active project badge when a project is created, opened, saved, or deleted.
func _on_project_badge_dirty(_project_id: String) -> void:
	_update_active_project_badge()


## Refreshes active project badge when active chapter or project structure changes.
func _on_project_context_changed(_project_id: String, _detail: String) -> void:
	_update_active_project_badge()


## Shows busy amber indicator when streaming starts.
func _on_generation_started(_mode: String) -> void:
	_is_streaming = true
	_update_status_badge()


## Restores idle status indicator when streaming finishes.
func _on_generation_finished(_full_response: String) -> void:
	_is_streaming = false
	_update_status_badge()


## Restores idle status indicator when streaming errors out.
func _on_generation_error(_error_message: String) -> void:
	_is_streaming = false
	_update_status_badge()


## Switches to Beat Studio tab when Propp Lab sends a formula.
func _on_route_to_studio_formula(
	_beats: Array[int],
	_framework_id: String,
	_formula_note: String
) -> void:
	select_tab(TAB_BEAT_STUDIO)


## Switches to Beat Studio tab when Frameworks tab sends a framework.
func _on_route_to_studio_framework(_framework_id: String, _subtype: String) -> void:
	select_tab(TAB_BEAT_STUDIO)


## Switches to Beat Studio tab when 55 Beats Library appends a beat.
func _on_route_to_studio_beat(_beat_id: int) -> void:
	select_tab(TAB_BEAT_STUDIO)


## Switches to 55 Beats Library tab when inspecting a beat.
func _on_route_to_library(_beat_id: int) -> void:
	select_tab(TAB_55_BEATS)
