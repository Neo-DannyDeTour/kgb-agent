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

## Combined content_scale_factor bounds preventing unusable extremes on misconfigured displays.
const MIN_CONTENT_SCALE: float = 0.75
const MAX_CONTENT_SCALE: float = 3.0

## Keyboard zoom step size for Ctrl+= and Ctrl+-.
const UI_SCALE_STEP: float = 0.10

## Baseline minimum logical window size before clamping against usable screen bounds.
const BASE_MIN_WINDOW_SIZE: Vector2i = Vector2i(1200, 740)

## Maximum fraction of usable screen dimensions allowed for window min_size.
const MAX_MIN_SIZE_SCREEN_RATIO: float = 0.90

## Schema helper preload for resolving active chapter titles in the header badge.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Shared focus lifecycle helper preload for tab handoff.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Shortcut helper preload for cross-platform modifier labels and modal/focus guards.
const ShortcutHelperCls = preload("res://scripts/ui/shortcut_helper.gd")

## Localized shortcut reference dialog preload.
const ShortcutHelpDialogCls = preload("res://scripts/ui/shortcut_help_dialog.gd")

## Localized About, Help, Update Check, and Feedback dialog preload.
const AboutDialogCls = preload("res://scripts/ui/about_dialog.gd")

## Opt-in GitHub Releases update checker preload.
const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")

## Safe external URL launcher preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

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

## True when the user activated StatusDot to pin the status text readout visible.
var _status_text_pinned: bool = false

## Ordered navigation buttons in the top bar.
var _nav_buttons: Array[Button] = []

## Tracks which workspace tab indices (`0..8`) have mounted their real scene.
var _tab_loaded: Array[bool] = []
var _shortcut_dialog: AcceptDialog = null
var _about_dialog: AcceptDialog = null
var _update_checker: Node = null
var _latest_release_url: String = ""
var _banner_latest_version: String = ""
var _banner_current_version: String = ""

## Top bar title label.
@onready var _app_title: Label = $RootVBox/TopBar/Margin/HeaderHBox/AppTitle

## Top bar navigation container.
@onready var _nav_row: HBoxContainer = $RootVBox/TopBar/Margin/HeaderHBox/NavRow

## Active project badge label in the top bar.
@onready var _active_project_badge: Label = $RootVBox/TopBar/Margin/HeaderHBox/ActiveProjectBadge

## EN/RU language toggle button.
@onready var _lang_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/LangBtn

## Clickable AI provider readiness button in the top bar.
@onready var _ai_status_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/AiStatusBtn

## Keyboard shortcuts reference button in the top bar.
@onready var _shortcuts_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/ShortcutsBtn

## About, Help, Updates & Feedback button in the top bar.
@onready var _about_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/AboutBtn

## Dismissible non-blocking update notification banner.
@onready var _update_banner: PanelContainer = $RootVBox/UpdateBanner
@onready var _update_banner_label: Label = (
	$RootVBox/UpdateBanner/BannerMargin/BannerHBox/UpdateBannerLabel
)
@onready var _update_banner_open_btn: Button = (
	$RootVBox/UpdateBanner/BannerMargin/BannerHBox/UpdateBannerOpenBtn
)
@onready var _update_banner_dismiss_btn: Button = (
	$RootVBox/UpdateBanner/BannerMargin/BannerHBox/UpdateBannerDismissBtn
)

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
		_apply_window_scale_and_bounds(true)
		var icon_img: Image = APP_ICON.get_image()
		if icon_img != null and not icon_img.is_empty():
			DisplayServer.set_icon(icon_img)

	_collect_nav_buttons()
	_mount_tab_scenes()
	_shortcut_dialog = ShortcutHelpDialogCls.new()
	add_child(_shortcut_dialog)
	_about_dialog = AboutDialogCls.new()
	add_child(_about_dialog)
	_update_checker = UpdateCheckerCls.new()
	add_child(_update_checker)
	_connect_signals()
	_apply_localized_header()
	_update_active_project_badge()
	_update_status_badge()
	select_tab(0)
	AIBackend.check_ollama_connection()
	if DataStore.auto_check_updates:
		_update_checker.call(&"check_for_updates", true)


## Disconnects global Events signals on exit tree.
func _exit_tree() -> void:
	if Events.ollama_status_changed.is_connected(_on_ollama_status_changed):
		Events.ollama_status_changed.disconnect(_on_ollama_status_changed)
	if Events.provider_changed.is_connected(_on_provider_changed):
		Events.provider_changed.disconnect(_on_provider_changed)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	if Events.ui_scale_changed.is_connected(_on_ui_scale_changed):
		Events.ui_scale_changed.disconnect(_on_ui_scale_changed)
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
	if Events.use_craft_lens_in_studio.is_connected(_on_route_to_studio_craft_lens):
		Events.use_craft_lens_in_studio.disconnect(_on_route_to_studio_craft_lens)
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
	if Events.open_about_dialog_requested.is_connected(_open_about_dialog):
		Events.open_about_dialog_requested.disconnect(_open_about_dialog)
	if Events.update_check_completed.is_connected(_on_update_check_completed):
		Events.update_check_completed.disconnect(_on_update_check_completed)


## Handles global zoom, Ctrl+Z/Y outside text inputs, and Ctrl+Alt+Z/Y project history undo/redo.
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if _handle_zoom_shortcut(key_event):
		get_viewport().set_input_as_handled()

	if not key_event.alt_pressed and not key_event.shift_pressed:
		if key_event.keycode >= KEY_1 and key_event.keycode <= KEY_9:
			select_tab(key_event.keycode - KEY_1)
			get_viewport().set_input_as_handled()
			return
	if not key_event.alt_pressed and key_event.keycode == KEY_TAB:
		var count: int = _tab_container.get_tab_count()
		if count > 0:
			var step: int = -1 if key_event.shift_pressed else 1
			select_tab(posmod(_tab_container.current_tab + step, count))
			get_viewport().set_input_as_handled()
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit:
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
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	var in_text_ctrl: bool = (
		focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit
	)
	if in_text_ctrl and not event.alt_pressed:
		return false
	if event.is_action_pressed(&"redo", false, true) or (
		event.ctrl_pressed and (event.keycode == KEY_Y or (event.keycode == KEY_Z and event.shift_pressed))
	):
		DataStore.redo_project()
		return true
	if event.is_action_pressed(&"undo", false, true) or (
		event.ctrl_pressed and event.keycode == KEY_Z and not event.shift_pressed
	):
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
		_shortcut_dialog.call(&"open_centered")


## Opens the localized About, Help, Updates & Feedback dialog centered on screen.
func _open_about_dialog() -> void:
	if _about_dialog != null:
		_about_dialog.call(&"open_centered")


## Computes clamped effective content_scale_factor from OS scale, DPI fallback, and user scale.
static func compute_effective_scale(
	screen_scale: float,
	screen_dpi: int,
	user_scale: float
) -> float:
	var os_scale: float = screen_scale
	if is_equal_approx(os_scale, 1.0) or os_scale <= 0.0:
		os_scale = float(screen_dpi) / 96.0 if screen_dpi > 0 else 1.0
	return clampf(os_scale * user_scale, MIN_CONTENT_SCALE, MAX_CONTENT_SCALE)


## Computes responsive window min_size clamped to 90% of `usable_size`.
static func compute_responsive_min_size(usable_size: Vector2i) -> Vector2i:
	if usable_size.x <= 0 or usable_size.y <= 0:
		return BASE_MIN_WINDOW_SIZE
	var max_w: int = int(floorf(float(usable_size.x) * MAX_MIN_SIZE_SCREEN_RATIO))
	var max_h: int = int(floorf(float(usable_size.y) * MAX_MIN_SIZE_SCREEN_RATIO))
	return Vector2i(mini(BASE_MIN_WINDOW_SIZE.x, max_w), mini(BASE_MIN_WINDOW_SIZE.y, max_h))


## Switches the active workspace tab, mounting it lazily on first visit, and updates nav buttons.
func select_tab(tab_index: int) -> void:
	var count: int = _tab_container.get_tab_count()
	if count == 0:
		return
	var clamped: int = clampi(tab_index, 0, count - 1)
	_ensure_tab_mounted(clamped)
	_tab_container.current_tab = clamped
	for i: int in range(_nav_buttons.size()):
		_nav_buttons[i].set_pressed_no_signal(i == clamped)
	var active_tab: Control = _tab_container.get_tab_control(clamped)
	FocusLifecycleCls.focus_view(active_tab)


## Returns true if the workspace tab scene at `tab_index` has been instantiated and mounted.
func is_tab_mounted(tab_index: int) -> bool:
	return tab_index >= 0 and tab_index < _tab_loaded.size() and _tab_loaded[tab_index]


## Verifies mandatory UI node references in `_ready()`.
func _verify_invariants() -> void:
	assert(_app_title != null)
	assert(_nav_row != null)
	assert(_active_project_badge != null)
	assert(_lang_btn != null)
	assert(_ai_status_btn != null)

	assert(_shortcuts_btn != null)
	assert(_about_btn != null)
	assert(_update_banner != null)
	assert(_update_banner_label != null)
	assert(_update_banner_open_btn != null)
	assert(_update_banner_dismiss_btn != null)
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


## Mounts only `TAB_PROJECTS` at startup and fills slots `1..8` with lightweight placeholders.
func _mount_tab_scenes() -> void:
	_tab_loaded.clear()
	for i: int in range(TAB_DEFS.size()):
		_tab_loaded.append(false)
		var tab_title: String = Loc.t(str(TAB_DEFS[i][0]))
		var tab_node: Control = null
		if i == TAB_PROJECTS:
			tab_node = _instantiate_tab_scene(i)
			_tab_loaded[i] = true
		else:
			tab_node = Control.new()
			tab_node.set_meta(&"deferred_tab", true)
		tab_node.name = tab_title
		_tab_container.add_child(tab_node)


## Instantiates `TAB_DEFS[tab_index][1]` or returns a fallback placeholder if missing on disk.
func _instantiate_tab_scene(tab_index: int) -> Control:
	var tab_def: Array = TAB_DEFS[tab_index]
	var tab_title: String = Loc.t(str(tab_def[0]))
	var scene_path: String = str(tab_def[1])
	if ResourceLoader.exists(scene_path):
		var res: Resource = ResourceLoader.load(scene_path)
		if res is PackedScene:
			var packed: PackedScene = res
			var inst: Node = packed.instantiate()
			if inst is Control:
				return inst
			if inst != null:
				inst.queue_free()
	return _make_placeholder_tab(tab_title, scene_path)


## Mounts the real scene at `tab_index` on first access, replacing its deferred placeholder.
func _ensure_tab_mounted(tab_index: int) -> Control:
	if tab_index < 0 or tab_index >= TAB_DEFS.size():
		return null
	if _tab_loaded[tab_index]:
		return _tab_container.get_tab_control(tab_index)
	var old_node: Control = _tab_container.get_tab_control(tab_index)
	if old_node != null:
		old_node.name = "__deferred_%d" % tab_index
	var tab_node: Control = _instantiate_tab_scene(tab_index)
	tab_node.name = Loc.t(str(TAB_DEFS[tab_index][0]))
	_tab_container.add_child(tab_node)
	_tab_container.move_child(tab_node, tab_index)
	if old_node != null and old_node != tab_node:
		_tab_container.remove_child(old_node)
		old_node.queue_free()
	_tab_loaded[tab_index] = true
	return tab_node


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
	_ai_status_btn.pressed.connect(_on_ai_status_pressed)

	_shortcuts_btn.pressed.connect(_open_shortcut_help)
	_about_btn.pressed.connect(_open_about_dialog)
	_update_banner_open_btn.pressed.connect(_on_update_banner_open_pressed)
	_update_banner_dismiss_btn.pressed.connect(_on_update_banner_dismiss_pressed)
	if _about_dialog != null:
		_about_dialog.connect(&"check_updates_requested", _on_manual_update_check_requested)

	Events.ollama_status_changed.connect(_on_ollama_status_changed)
	Events.provider_changed.connect(_on_provider_changed)
	Events.language_changed.connect(_on_language_changed)
	Events.ui_scale_changed.connect(_on_ui_scale_changed)
	Events.generation_started.connect(_on_generation_started)
	Events.generation_finished.connect(_on_generation_finished)
	Events.generation_error.connect(_on_generation_error)
	Events.send_formula_to_studio.connect(_on_route_to_studio_formula)
	Events.use_framework_in_studio.connect(_on_route_to_studio_framework)
	Events.use_craft_lens_in_studio.connect(_on_route_to_studio_craft_lens)
	Events.add_beat_to_studio.connect(_on_route_to_studio_beat)
	Events.open_beat_in_library.connect(_on_route_to_library)
	Events.switch_main_tab.connect(select_tab)
	Events.project_opened.connect(_on_project_badge_dirty)
	Events.project_created.connect(_on_project_badge_dirty)
	Events.project_deleted.connect(_on_project_badge_dirty)
	Events.project_saved.connect(_on_project_badge_dirty)
	Events.active_chapter_changed.connect(_on_project_context_changed)
	Events.project_structure_changed.connect(_on_project_context_changed)
	Events.open_about_dialog_requested.connect(_open_about_dialog)
	Events.update_check_completed.connect(_on_update_check_completed)


## Updates top-bar title, tab buttons, and EN/RU toggle label to match current language.
func _apply_localized_header() -> void:
	_app_title.text = Loc.t("app_title")
	for i: int in range(mini(_nav_buttons.size(), TAB_DEFS.size())):
		_nav_buttons[i].text = Loc.t(str(TAB_DEFS[i][0]))
	_lang_btn.text = "%s: %s" % [Loc.t("lang_btn_prefix"), DataStore.language.to_upper()]
	_shortcuts_btn.text = Loc.t("shortcuts_btn")
	_shortcuts_btn.tooltip_text = ShortcutHelperCls.format_shortcut(Loc.t("shortcuts_btn_tip"))
	_about_btn.text = Loc.t("about_btn")
	_about_btn.tooltip_text = "%s (v%s)" % [
		Loc.t("about_btn_tip"),
		UpdateCheckerCls.get_current_version()
	]
	_update_banner_open_btn.text = Loc.t("update_banner_open_btn")
	_update_banner_dismiss_btn.tooltip_text = Loc.t("update_banner_dismiss_tip")
	if not _banner_latest_version.is_empty():
		_update_banner_label.text = Loc.t("update_banner_fmt") % [
			_banner_latest_version, _banner_current_version
		]
	if _shortcut_dialog != null:
		_shortcut_dialog.call(&"refresh_content")
	if _about_dialog != null:
		_about_dialog.call(&"refresh_content")


## Updates the active project badge text and color in the top bar.
func _update_active_project_badge() -> void:
	var prefix: String = Loc.t("active_project_prefix")
	var pid: String = DataStore.active_project_id
	if pid.is_empty():
		_active_project_badge.text = "%s: %s" % [prefix, Loc.t("no_active_project")]
		_active_project_badge.tooltip_text = _active_project_badge.text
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
	_active_project_badge.tooltip_text = _active_project_badge.text
	_active_project_badge.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_OK)


## Updates clickable AI status button text, color, and localized hover tooltip.
func _update_status_badge() -> void:
	var prov: String = DataStore.provider
	var model: String = DataStore.get_active_model()
	if _is_streaming:
		_ai_status_btn.text = "● %s" % Loc.t("status_pill_streaming")
		_apply_status_btn_color(ThemeBuilder.STATUS_WARN)
		_ai_status_btn.tooltip_text = "%s — %s" % [
			Loc.t("status_streaming"),
			Loc.t("open_ai_settings_btn")
		]
		return
	var ok: bool = false
	var ok_key: String = "status_ollama_ok"
	var err_key: String = "status_ollama_err"
	var short_key: String = "provider_short_ollama"
	var err_pill_key: String = "status_pill_offline"
	match prov:
		"gemini":
			ok = not DataStore.get_effective_api_key("gemini").is_empty()
			ok_key = "status_gemini_ok"
			err_key = "status_gemini_err"
			short_key = "provider_short_gemini"
			err_pill_key = "status_pill_no_key"
		"claude":
			ok = not DataStore.get_effective_api_key("claude").is_empty()
			ok_key = "status_claude_ok"
			err_key = "status_claude_err"
			short_key = "provider_short_claude"
			err_pill_key = "status_pill_no_key"
		"openai":
			ok = not DataStore.get_effective_api_key("openai").is_empty()
			ok_key = "status_openai_ok"
			err_key = "status_openai_err"
			short_key = "provider_short_openai"
			err_pill_key = "status_pill_no_key"
		"custom":
			ok = (
				not DataStore.custom_base_url.strip_edges().is_empty()
				and not DataStore.custom_model.strip_edges().is_empty()
			)
			ok_key = "status_custom_ok"
			err_key = "status_custom_err"
			short_key = "provider_short_custom"
			err_pill_key = "status_pill_setup"
		_:
			ok = _ollama_connected
	var state_text: String = Loc.t("status_pill_ready") if ok else Loc.t(err_pill_key)
	_ai_status_btn.text = "● %s: %s" % [Loc.t(short_key), state_text]
	_apply_status_btn_color(ThemeBuilder.STATUS_OK if ok else ThemeBuilder.STATUS_ERR)
	var detail: String = "%s (%s)" % [Loc.t(ok_key), model] if ok else Loc.t(err_key)
	_ai_status_btn.tooltip_text = "%s — %s" % [detail, Loc.t("open_ai_settings_btn")]


## Applies consistent readiness color overrides to `_ai_status_btn`.
func _apply_status_btn_color(color: Color) -> void:
	_ai_status_btn.add_theme_color_override(&"font_color", color)
	_ai_status_btn.add_theme_color_override(&"font_hover_color", color)
	_ai_status_btn.add_theme_color_override(&"font_focus_color", color)


## Opens AI Settings tab when the top-bar AI status pill is clicked.
func _on_ai_status_pressed() -> void:
	select_tab(TAB_SETTINGS)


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


## Reapplies window content_scale_factor and responsive bounds when UI scale changes.
func _on_ui_scale_changed(_scale_factor: float) -> void:
	_apply_window_scale_and_bounds(false)


## Applies OS DPI * user scale to Window.content_scale_factor and clamps window bounds.
func _apply_window_scale_and_bounds(clamp_current_size: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win: Window = get_window()
	if win == null:
		return
	var screen_idx: int = win.current_screen
	var screen_scale: float = DisplayServer.screen_get_scale(screen_idx)
	var screen_dpi: int = DisplayServer.screen_get_dpi(screen_idx)
	win.content_scale_factor = compute_effective_scale(
		screen_scale, screen_dpi, DataStore.ui_scale
	)
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_idx)
	win.min_size = compute_responsive_min_size(usable.size)
	if clamp_current_size and usable.size.x > 0 and usable.size.y > 0:
		if win.size.x > usable.size.x or win.size.y > usable.size.y:
			win.size = Vector2i(mini(win.size.x, usable.size.x), mini(win.size.y, usable.size.y))


## Processes Ctrl+=, Ctrl+-, and Ctrl+0 global UI scale shortcuts.
func _handle_zoom_shortcut(key_event: InputEventKey) -> bool:
	var kc: Key = key_event.keycode
	if kc == KEY_EQUAL or kc == KEY_PLUS or kc == KEY_KP_ADD:
		DataStore.set_ui_scale(DataStore.ui_scale + UI_SCALE_STEP)
		return true
	if kc == KEY_MINUS or kc == KEY_KP_SUBTRACT:
		DataStore.set_ui_scale(DataStore.ui_scale - UI_SCALE_STEP)
		return true
	if kc == KEY_0 or kc == KEY_KP_0:
		DataStore.set_ui_scale(DataStore.UI_SCALE_DEFAULT)
		return true
	return false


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


## Switches to Beat Studio tab when Propp Lab sends a formula, forwarding if newly mounted.
func _on_route_to_studio_formula(
	beats: Array[int],
	framework_id: String,
	formula_note: String,
	propp_payload: Dictionary = {}
) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_BEAT_STUDIO)
	select_tab(TAB_BEAT_STUDIO)
	if not was_mounted:
		var studio: BeatStudioTab = _tab_container.get_tab_control(TAB_BEAT_STUDIO) as BeatStudioTab
		if studio != null:
			studio._on_send_formula_to_studio(beats, framework_id, formula_note)


## Switches to Beat Studio tab when Frameworks tab sends a framework, forwarding if newly mounted.
func _on_route_to_studio_framework(framework_id: String, subtype: String) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_BEAT_STUDIO)
	select_tab(TAB_BEAT_STUDIO)
	if not was_mounted:
		var studio: BeatStudioTab = _tab_container.get_tab_control(TAB_BEAT_STUDIO) as BeatStudioTab
		if studio != null:
			studio._on_use_framework_in_studio(framework_id, subtype)


## Switches to Beat Studio tab when 55 Beats Library appends a beat, forwarding if newly mounted.
func _on_route_to_studio_beat(beat_id: int) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_BEAT_STUDIO)
	select_tab(TAB_BEAT_STUDIO)
	if not was_mounted:
		var studio: BeatStudioTab = _tab_container.get_tab_control(TAB_BEAT_STUDIO) as BeatStudioTab
		if studio != null:
			studio._on_add_beat_to_studio(beat_id)


## Switches to 55 Beats Library tab when inspecting a beat, forwarding if newly mounted.
func _on_route_to_library(beat_id: int) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_55_BEATS)
	select_tab(TAB_55_BEATS)
	if not was_mounted:
		var lib: BeatsLibraryTab = _tab_container.get_tab_control(TAB_55_BEATS) as BeatsLibraryTab
		if lib != null:
			lib._on_open_beat_in_library(beat_id)


## Switches to Beat Studio tab when Frameworks tab sends a Formalist/Shklovsky craft lens.
func _on_route_to_studio_craft_lens(_lens_id: String) -> void:
	select_tab(TAB_BEAT_STUDIO)


## Starts a manual GitHub Releases check requested from [AboutDialog].
func _on_manual_update_check_requested() -> void:
	if _update_checker != null:
		_update_checker.call(&"check_for_updates", false)


## Applies completed update check results to [AboutDialog] and the top update banner.
func _on_update_check_completed(status: Dictionary) -> void:
	var state: String = str(status.get("state", ""))
	var silent: bool = bool(status.get("silent", false))
	if _about_dialog != null and (not silent or state == "update_available"):
		_about_dialog.call(&"apply_update_status", status)
	if state == "update_available":
		_banner_latest_version = str(status.get("latest_version", ""))
		_banner_current_version = str(
			status.get("current_version", UpdateCheckerCls.get_current_version())
		)
		_latest_release_url = str(
			status.get("release_url", UpdateCheckerCls.RELEASES_FALLBACK_URL)
		)
		_update_banner_label.text = Loc.t("update_banner_fmt") % [
			_banner_latest_version, _banner_current_version
		]
		_update_banner.visible = true


## Opens the official release page from the dismissible top update banner.
func _on_update_banner_open_pressed() -> void:
	var target: String = (
		UpdateCheckerCls.RELEASES_FALLBACK_URL
		if _latest_release_url.is_empty()
		else _latest_release_url
	)
	SafeLauncherCls.open_web_url(target)


## Hides the update notification banner for the current session.
func _on_update_banner_dismiss_pressed() -> void:
	_update_banner.visible = false


