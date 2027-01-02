## Top-level application shell managing header status, language toggle, and 10 workspace tabs.
class_name MainController
extends Control

## Tab index constants for the main workspace [TabContainer].
const TAB_PROJECTS: int = 0
const TAB_ONE_PAGE_GDD: int = 1
const TAB_BEAT_STUDIO: int = 2
const TAB_SCRIPT: int = 3
const TAB_REF_BOARD: int = 4
const TAB_55_BEATS: int = 5
const TAB_PROPP_LAB: int = 6
const TAB_FRAMEWORKS_CRAFT: int = 7
const TAB_FRAMEWORKS: int = 7
const TAB_HISTORY: int = 8
const TAB_SETTINGS: int = 9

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

## Debounce delay in seconds before persisting split divider drag changes.
const SPLIT_RATIO_SAVE_DEBOUNCE_SEC: float = 0.25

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
const UpdateInstallerCls = preload("res://scripts/data/update_installer.gd")

## Safe external URL launcher preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Ordered InputMap action names for direct tab switching (`tab_1` .. `tab_10`).
const TAB_ACTIONS: Array[StringName] = [
	&"tab_1", &"tab_2", &"tab_3", &"tab_4", &"tab_5",
	&"tab_6", &"tab_7", &"tab_8", &"tab_9", &"tab_10"
]

## InputMap actions routed directly to the active tab's `handle_shortcut_action()`.
const TAB_DISPATCH_ACTIONS: Array[StringName] = [
	&"save", &"find", &"find_navigator", &"new_item", &"export", &"zoom_in", &"zoom_out",
	&"zoom_reset", &"fmt_scene", &"fmt_action", &"fmt_character", &"fmt_paren", &"fmt_dialogue",
	&"fmt_transition", &"fmt_note", &"beat_prev", &"beat_next", &"toggle_preview",
	&"cancel_or_clear"
]

## Non-text-input actions routed to the active tab when no text field owns focus.
const NON_TEXT_TAB_ACTIONS: Array[StringName] = [&"delete_item", &"duplicate_item"]

## Ordered tab scene definitions (`[loc_key, scene_path]`).
const TAB_DEFS: Array[Array] = [
	["tab_projects", "res://scenes/tabs/projects_tab.tscn"],
	["tab_one_page_gdd", "res://scenes/tabs/one_page_gdd_tab.tscn"],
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

## Cached model-aware Ollama readiness state (OFFLINE, NO_MODEL, READY).
var _ollama_readiness: int = OllamaClient.ReadinessState.OFFLINE

## True while AI generation is streaming.
var _is_streaming: bool = false

## Ordered navigation buttons in the top bar.
var _nav_buttons: Array[Button] = []

## Tracks which workspace tab indices (`0..8`) have mounted their real scene.
var _tab_loaded: Array[bool] = []
var _shortcut_dialog: AcceptDialog = null
var _about_dialog: AcceptDialog = null
var _split_script_focused: bool = false
var _update_checker: Node = null
var _update_installer: Node = null
var _latest_update_status: Dictionary = {}
var _latest_release_url: String = ""
var _banner_latest_version: String = ""
var _banner_current_version: String = ""
var _update_install_busy: bool = false
var _update_install_stage: String = ""
var _update_install_pct: float = 0.0
var _update_install_error_code: String = ""
var _split_mode_active: bool = false
var _docked_script_tab: Control = null
var _script_dock_placeholder: Control = null
var _split_ratio_save_timer: Timer = null
var _pending_split_ratio: float = 0.55
var _has_pending_split_ratio: bool = false
var _glass_backdrop_tex: GradientTexture2D = null
var _glass_mode_applied: bool = false
var _last_screen_idx: int = -1
var _scale_bounds_apply_count: int = 0
var _last_scale_bounds_clamped: bool = false

## Optional gradient backdrop shown behind frosted surfaces when Glass Mode is enabled.
@onready var _bg_gradient_rect: TextureRect = $BgGradientRect

## Top bar panel container styled dynamically for Glass Mode.
@onready var _top_bar: PanelContainer = $RootVBox/TopBar

## Top bar navigation container.
@onready var _nav_row: HFlowContainer = $RootVBox/TopBar/Margin/HeaderHBox/NavRow

## Split View toggle button in the top bar.
@onready var _split_btn: Button = $RootVBox/TopBar/Margin/HeaderHBox/SplitViewBtn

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
@onready var _update_banner_install_btn: Button = (
	$RootVBox/UpdateBanner/BannerMargin/BannerHBox/UpdateBannerInstallBtn
)
@onready var _update_banner_open_btn: Button = (
	$RootVBox/UpdateBanner/BannerMargin/BannerHBox/UpdateBannerOpenBtn
)
@onready var _update_banner_dismiss_btn: Button = (
	$RootVBox/UpdateBanner/BannerMargin/BannerHBox/UpdateBannerDismissBtn
)

## Top-level horizontal split host holding TabContainer and toggleable SecondaryDock.
@onready var _workspace_split: HSplitContainer = $RootVBox/ContentMargin/WorkspaceSplit

## Main multi-tab container holding all 9 workspace scenes.
@onready var _tab_container: TabContainer = $RootVBox/ContentMargin/WorkspaceSplit/TabContainer

## Secondary dock hosting the live ScreenplayTab while split view is active.
@onready var _secondary_dock: PanelContainer = $RootVBox/ContentMargin/WorkspaceSplit/SecondaryDock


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
	_update_installer = UpdateInstallerCls.new()
	add_child(_update_installer)
	_split_ratio_save_timer = Timer.new()
	_split_ratio_save_timer.wait_time = SPLIT_RATIO_SAVE_DEBOUNCE_SEC
	_split_ratio_save_timer.one_shot = true
	_split_ratio_save_timer.timeout.connect(_flush_pending_split_ratio)
	add_child(_split_ratio_save_timer)
	_connect_signals()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.gui_focus_changed.is_connected(_on_gui_focus_changed):
		vp.gui_focus_changed.connect(_on_gui_focus_changed)
	_ollama_connected = AIBackend.ollama.is_connected_to_daemon()
	_ollama_readiness = AIBackend.ollama.get_readiness_state()
	_apply_localized_header()
	_apply_glass_mode(DataStore.glass_mode)
	_update_status_badge()
	_apply_split_ratio(DataStore.split_view_ratio)
	if DataStore.split_view_enabled:
		set_split_mode(true, false)
	else:
		select_tab(0)
	if DataStore.provider != "offline":
		AIBackend.check_ollama_connection()
	if DataStore.auto_check_updates:
		_update_checker.call(&"check_for_updates", true)


## Disconnects global Events signals on exit tree.
func _exit_tree() -> void:
	_flush_pending_split_ratio()
	var vp: Viewport = get_viewport()
	if vp != null and vp.gui_focus_changed.is_connected(_on_gui_focus_changed):
		vp.gui_focus_changed.disconnect(_on_gui_focus_changed)
	if Events.ollama_status_changed.is_connected(_on_ollama_status_changed):
		Events.ollama_status_changed.disconnect(_on_ollama_status_changed)
	if Events.ollama_readiness_changed.is_connected(_on_ollama_readiness_changed):
		Events.ollama_readiness_changed.disconnect(_on_ollama_readiness_changed)
	if Events.provider_changed.is_connected(_on_provider_changed):
		Events.provider_changed.disconnect(_on_provider_changed)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	if Events.ui_scale_changed.is_connected(_on_ui_scale_changed):
		Events.ui_scale_changed.disconnect(_on_ui_scale_changed)
	if Events.glass_mode_changed.is_connected(_on_glass_mode_changed):
		Events.glass_mode_changed.disconnect(_on_glass_mode_changed)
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
	if Events.open_beat_in_script.is_connected(_on_route_to_script):
		Events.open_beat_in_script.disconnect(_on_route_to_script)
	if Events.focus_beat_in_studio.is_connected(_on_route_focus_beat_in_studio):
		Events.focus_beat_in_studio.disconnect(_on_route_focus_beat_in_studio)
	if Events.switch_main_tab.is_connected(select_tab):
		Events.switch_main_tab.disconnect(select_tab)
	if Events.open_about_dialog_requested.is_connected(_open_about_dialog):
		Events.open_about_dialog_requested.disconnect(_open_about_dialog)
	if Events.update_check_completed.is_connected(_on_update_check_completed):
		Events.update_check_completed.disconnect(_on_update_check_completed)


## Flushes pending edits and split divider ratio on shutdown and reapplies scaling on DPI/screen changes.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Events.flush_pending_edits_requested.emit()
		_flush_pending_split_ratio()
	elif what == NOTIFICATION_WM_DPI_CHANGE:
		if is_node_ready():
			_apply_window_scale_and_bounds(false)
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		if is_node_ready() and DisplayServer.get_name() != "headless":
			var win: Window = get_window()
			if win != null and win.current_screen != _last_screen_idx:
				_apply_window_scale_and_bounds(false)


## Routes unhandled key presses through the modal guard, split toggle, and InputMap dispatcher.
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo:
		return
	if ShortcutHelperCls.has_open_dialog(self, _shortcut_dialog):
		return
	if _shortcut_dialog != null and _shortcut_dialog.visible:
		if key_event.is_action_pressed(&"shortcut_help", false, true):
			_open_shortcut_help()
			get_viewport().set_input_as_handled()
		return
	if _is_toggle_split_shortcut(key_event):
		toggle_split_mode()
		get_viewport().set_input_as_handled()
		return
	if _handle_global_shortcut(key_event):
		get_viewport().set_input_as_handled()


## Returns true when `event` matches `toggle_split_view` (`Ctrl+\` / `Cmd+\`).
func _is_toggle_split_shortcut(event: InputEventKey) -> bool:
	if event.is_action_pressed(&"toggle_split_view", false, true):
		return true
	return (
		ShortcutHelperCls.is_primary_mod_event(event)
		and not event.alt_pressed
		and not event.shift_pressed
		and (event.keycode == KEY_BACKSLASH or event.physical_keycode == KEY_BACKSLASH)
	)


## Handles shell-level shortcuts and forwards tab actions to the active workspace tab.
func _handle_global_shortcut(event: InputEventKey) -> bool:
	if _is_toggle_fullscreen_shortcut(event):
		_toggle_fullscreen()
		return true
	if event.is_action_pressed(&"shortcut_help", false, true):
		_open_shortcut_help()
		return true
	var text_focused: bool = ShortcutHelperCls.is_text_input_focused(get_viewport())
	if _handle_tab_switch_shortcut(event, text_focused):
		return true
	if _handle_undo_redo_shortcut(event, text_focused):
		return true
	for action_name: StringName in TAB_DISPATCH_ACTIONS:
		if event.is_action_pressed(action_name, false, true):
			if _dispatch_to_active_tab(action_name):
				return true
			return _handle_global_zoom_fallback(action_name)
	if not text_focused:
		for action_name: StringName in NON_TEXT_TAB_ACTIONS:
			if event.is_action_pressed(action_name, false, true):
				return _dispatch_to_active_tab(action_name)
	return false


## Handles direct (`tab_1..10` / `Ctrl+1..9`) and cyclic (`tab_next`/`tab_prev`) tab shortcuts.
func _handle_tab_switch_shortcut(event: InputEventKey, text_focused: bool = false) -> bool:
	if not text_focused:
		for idx: int in range(TAB_ACTIONS.size()):
			if event.is_action_pressed(TAB_ACTIONS[idx], false, true):
				select_tab(idx)
				return true
		if (
			ShortcutHelperCls.is_primary_mod_event(event)
			and not event.alt_pressed
			and not event.shift_pressed
			and event.keycode >= KEY_1
			and event.keycode <= KEY_9
		):
			select_tab(event.keycode - KEY_1)
			return true
	var count: int = _tab_container.get_tab_count()
	if count > 1 and (
		event.is_action_pressed(&"tab_next", false, true)
		or (event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed and event.keycode == KEY_TAB)
	):
		var cur_idx: int = _get_active_cycle_tab_index()
		select_tab((cur_idx + 1) % count)
		return true
	if count > 1 and (
		event.is_action_pressed(&"tab_prev", false, true)
		or (event.ctrl_pressed and not event.alt_pressed and event.shift_pressed and event.keycode == KEY_TAB)
	):
		var cur_idx: int = _get_active_cycle_tab_index()
		select_tab((cur_idx - 1 + count) % count)
		return true
	return false


## Returns the logical active tab index for cyclic `Ctrl+Tab` navigation, including docked Script.
func _get_active_cycle_tab_index() -> int:
	if _split_mode_active and _docked_script_tab != null and _split_script_focused:
		return TAB_SCRIPT
	return _tab_container.current_tab


## Tracks whether keyboard focus moved into the docked Script pane or primary tabs in split mode.
func _on_gui_focus_changed(control: Control) -> void:
	if not _split_mode_active or _docked_script_tab == null or control == null:
		return
	if control == _docked_script_tab or _docked_script_tab.is_ancestor_of(control):
		_split_script_focused = true
	elif _tab_container.is_ancestor_of(control):
		_split_script_focused = false


## Handles project-level undo and redo, requiring Alt chords when a text control owns focus.
func _handle_undo_redo_shortcut(event: InputEventKey, text_focused: bool) -> bool:
	if DataStore.active_project_id.is_empty():
		return false
	var has_primary_mod: bool = ShortcutHelperCls.is_primary_mod_event(event)
	var alt_matches: bool = event.alt_pressed == text_focused
	var is_z: bool = event.keycode == KEY_Z or event.physical_keycode == KEY_Z
	var is_y: bool = event.keycode == KEY_Y or event.physical_keycode == KEY_Y
	var redo_action: StringName = &"project_redo_in_text" if text_focused else &"redo"
	var undo_action: StringName = &"project_undo_in_text" if text_focused else &"undo"
	if event.is_action_pressed(redo_action, false, true) or (
		has_primary_mod
		and alt_matches
		and ((is_y and not event.shift_pressed) or (is_z and event.shift_pressed))
	):
		DataStore.redo_project()
		return true
	if event.is_action_pressed(undo_action, false, true) or (
		has_primary_mod and alt_matches and is_z and not event.shift_pressed
	):
		DataStore.undo_project()
		return true
	return false


## Routes an InputMap action name to the focused docked tab or active primary workspace tab.
func _dispatch_to_active_tab(action_name: StringName) -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if _split_mode_active and _docked_script_tab != null:
		if focus_owner != null and (
			focus_owner == _docked_script_tab or _docked_script_tab.is_ancestor_of(focus_owner)
		):
			if _docked_script_tab.has_method(&"handle_shortcut_action"):
				return bool(_docked_script_tab.call(&"handle_shortcut_action", action_name))
	var tab_ctrl: Control = _tab_container.get_current_tab_control()
	if action_name == &"cancel_or_clear" and focus_owner != null and tab_ctrl != null:
		if focus_owner != tab_ctrl and not tab_ctrl.is_ancestor_of(focus_owner):
			return false
	if tab_ctrl != null and tab_ctrl.has_method(&"handle_shortcut_action"):
		return bool(tab_ctrl.call(&"handle_shortcut_action", action_name))
	return false


## Toggles the localized keyboard shortcuts reference dialog centered on screen.
func _open_shortcut_help() -> void:
	if _shortcut_dialog == null:
		return
	if _shortcut_dialog.visible:
		_shortcut_dialog.hide()
		return
	_shortcut_dialog.call(&"open_centered", _shortcuts_btn)


## Opens the localized About, Help, Updates & Feedback dialog centered on screen.
func _open_about_dialog() -> void:
	if _about_dialog != null:
		_about_dialog.call(&"open_centered", _about_btn)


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


## Computes physical window min_size scaled by `content_scale` and clamped to 90% usable.
static func compute_responsive_min_size(
	usable_size: Vector2i,
	content_scale: float = 1.0
) -> Vector2i:
	var eff_scale: float = (
		clampf(content_scale, MIN_CONTENT_SCALE, MAX_CONTENT_SCALE)
		if content_scale > 0.0
		else 1.0
	)
	var target_w: int = int(roundf(float(BASE_MIN_WINDOW_SIZE.x) * eff_scale))
	var target_h: int = int(roundf(float(BASE_MIN_WINDOW_SIZE.y) * eff_scale))
	if usable_size.x <= 0 or usable_size.y <= 0:
		return Vector2i(target_w, target_h)
	var max_w: int = int(floorf(float(usable_size.x) * MAX_MIN_SIZE_SCREEN_RATIO))
	var max_h: int = int(floorf(float(usable_size.y) * MAX_MIN_SIZE_SCREEN_RATIO))
	return Vector2i(mini(target_w, max_w), mini(target_h, max_h))


## Switches the active workspace tab, mounting it lazily on first visit, and updates nav buttons.
func select_tab(tab_index: int) -> void:
	var count: int = _tab_container.get_tab_count()
	if count == 0:
		return
	var clamped: int = clampi(tab_index, 0, count - 1)
	if _split_mode_active and clamped == TAB_SCRIPT and _docked_script_tab != null:
		_split_script_focused = true
		_sync_nav_buttons()
		FocusLifecycleCls.focus_view(_docked_script_tab)
		return
	_split_script_focused = false
	_ensure_tab_mounted(clamped)
	_tab_container.current_tab = clamped
	_sync_nav_buttons()
	var active_tab: Control = _tab_container.get_tab_control(clamped)
	FocusLifecycleCls.focus_view(active_tab)


## Updates top-bar nav buttons to reflect the active primary tab and docked split tab.
func _sync_nav_buttons() -> void:
	var active_idx: int = _tab_container.current_tab
	for i: int in range(_nav_buttons.size()):
		var pressed: bool = (i == active_idx) or (_split_mode_active and i == TAB_SCRIPT)
		_nav_buttons[i].set_pressed_no_signal(pressed)


## Returns true when side-by-side Beat Studio + Script split view is active.
func is_split_mode_active() -> bool:
	return _split_mode_active


## Toggles side-by-side Beat Studio + Script split view and persists preference.
func toggle_split_mode() -> void:
	set_split_mode(not _split_mode_active, true)


## Activates or closes side-by-side split view by reparenting the single live `TAB_SCRIPT` instance.
func set_split_mode(enabled: bool, persist: bool = true) -> void:
	_flush_pending_split_ratio()
	if _split_mode_active == enabled:
		_split_btn.set_pressed_no_signal(_split_mode_active)
		if persist:
			DataStore.set_split_view_enabled(enabled)
		return
	if enabled:
		var studio_tab: Control = _ensure_tab_mounted(TAB_BEAT_STUDIO)
		var script_tab: Control = _ensure_tab_mounted(TAB_SCRIPT)
		if script_tab == null:
			_split_btn.set_pressed_no_signal(false)
			return
		_split_mode_active = true
		_split_script_focused = false
		_docked_script_tab = script_tab
		_script_dock_placeholder = Control.new()
		_script_dock_placeholder.name = "__script_docked_placeholder"
		_script_dock_placeholder.set_meta(&"split_dock_placeholder", true)
		_tab_container.add_child(_script_dock_placeholder)
		_tab_container.move_child(_script_dock_placeholder, TAB_SCRIPT)
		if script_tab.has_method(&"set_reparenting"):
			script_tab.call(&"set_reparenting", true)
		script_tab.reparent(_secondary_dock, false)
		script_tab.visible = true
		if script_tab.has_method(&"set_reparenting"):
			script_tab.call(&"set_reparenting", false)
		if studio_tab != null and studio_tab.has_method(&"set_split_mode"):
			studio_tab.call(&"set_split_mode", true)
		if script_tab.has_method(&"set_split_mode"):
			script_tab.call(&"set_split_mode", true)
		_secondary_dock.visible = true
		_apply_split_ratio(DataStore.split_view_ratio)
		_tab_container.current_tab = TAB_BEAT_STUDIO
		_split_btn.set_pressed_no_signal(true)
		_sync_nav_buttons()
		FocusLifecycleCls.focus_view(studio_tab)
	else:
		_split_mode_active = false
		_split_script_focused = false
		var studio_tab: Control = get_workspace_tab(TAB_BEAT_STUDIO)
		if studio_tab != null and studio_tab.has_method(&"set_split_mode"):
			studio_tab.call(&"set_split_mode", false)
		if _docked_script_tab != null and is_instance_valid(_docked_script_tab):
			if _docked_script_tab.has_method(&"set_split_mode"):
				_docked_script_tab.call(&"set_split_mode", false)
			if _docked_script_tab.has_method(&"set_reparenting"):
				_docked_script_tab.call(&"set_reparenting", true)
			_docked_script_tab.reparent(_tab_container, false)
			_tab_container.move_child(_docked_script_tab, TAB_SCRIPT)
			if _docked_script_tab.has_method(&"set_reparenting"):
				_docked_script_tab.call(&"set_reparenting", false)
		_docked_script_tab = null
		if _script_dock_placeholder != null and is_instance_valid(_script_dock_placeholder):
			if _script_dock_placeholder.get_parent() == _tab_container:
				_tab_container.remove_child(_script_dock_placeholder)
			_script_dock_placeholder.queue_free()
		_script_dock_placeholder = null
		_secondary_dock.visible = false
		_split_btn.set_pressed_no_signal(false)
		_sync_nav_buttons()
		FocusLifecycleCls.focus_view(_tab_container.get_current_tab_control())
	if persist:
		DataStore.set_split_view_enabled(enabled)


## Returns the live Control for `tab_index`, resolving `TAB_SCRIPT` even while docked.
func get_workspace_tab(tab_index: int) -> Control:
	if tab_index == TAB_SCRIPT and _split_mode_active and _docked_script_tab != null:
		return _docked_script_tab
	if tab_index >= 0 and tab_index < _tab_container.get_tab_count():
		return _tab_container.get_tab_control(tab_index)
	return null


## Applies saved horizontal split-pane ratio (`0.25..0.75`) to `_workspace_split`.
func _apply_split_ratio(ratio: float) -> void:
	var r: float = clampf(ratio, DataStore.SPLIT_RATIO_MIN, DataStore.SPLIT_RATIO_MAX)
	_tab_container.size_flags_stretch_ratio = r
	_secondary_dock.size_flags_stretch_ratio = 1.0 - r
	_workspace_split.split_offset = 0


## Debounces split divider ratio persistence while the user drags `_workspace_split`.
func _on_workspace_split_dragged(_offset: int) -> void:
	if not _split_mode_active:
		return
	var total_w: float = _workspace_split.size.x
	if total_w <= 0.0:
		return
	var left_w: float = _tab_container.size.x
	if left_w <= 0.0:
		return
	var ratio: float = clampf(
		left_w / total_w, DataStore.SPLIT_RATIO_MIN, DataStore.SPLIT_RATIO_MAX
	)
	_pending_split_ratio = ratio
	_has_pending_split_ratio = true
	if not is_inside_tree() or _split_ratio_save_timer == null:
		_flush_pending_split_ratio()
	else:
		_split_ratio_save_timer.start()


## Flushes any debounced split divider ratio change to [DataStore] immediately.
func _flush_pending_split_ratio() -> void:
	if _split_ratio_save_timer != null:
		_split_ratio_save_timer.stop()
	if not _has_pending_split_ratio:
		return
	var ratio: float = _pending_split_ratio
	_has_pending_split_ratio = false
	DataStore.set_split_view_ratio(ratio)


## Handles Split View toggle button clicks in the top bar.
func _on_split_btn_toggled(toggled_on: bool) -> void:
	set_split_mode(toggled_on, true)


## Returns true if the workspace tab scene at `tab_index` has been instantiated and mounted.
func is_tab_mounted(tab_index: int) -> bool:
	return tab_index >= 0 and tab_index < _tab_loaded.size() and _tab_loaded[tab_index]


## Returns true when `event` matches `toggle_fullscreen` (`F11` or `Alt+Enter`).
func _is_toggle_fullscreen_shortcut(event: InputEventKey) -> bool:
	if event.is_action_pressed(&"toggle_fullscreen", false, true):
		return true
	if not event.ctrl_pressed and not event.meta_pressed and not event.shift_pressed:
		if not event.alt_pressed and (event.keycode == KEY_F11 or event.physical_keycode == KEY_F11):
			return true
		if event.alt_pressed and (
			event.keycode == KEY_ENTER
			or event.physical_keycode == KEY_ENTER
			or event.keycode == KEY_KP_ENTER
		):
			return true
	return false


## Toggles window mode between fullscreen and maximized outside headless mode.
func _toggle_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


## Verifies mandatory UI node references in `_ready()`.
func _verify_invariants() -> void:
	assert(_bg_gradient_rect != null)
	assert(_top_bar != null)
	assert(_nav_row != null)
	assert(_split_btn != null)
	assert(_lang_btn != null)
	assert(_ai_status_btn != null)

	assert(_shortcuts_btn != null)
	assert(_about_btn != null)
	assert(_update_banner != null)
	assert(_update_banner_label != null)
	assert(_update_banner_install_btn != null)
	assert(_update_banner_open_btn != null)
	assert(_update_banner_dismiss_btn != null)
	assert(_workspace_split != null)
	assert(_tab_container != null)
	assert(_secondary_dock != null)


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
		return get_workspace_tab(tab_index)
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
	_split_btn.toggled.connect(_on_split_btn_toggled)
	_workspace_split.dragged.connect(_on_workspace_split_dragged)
	_lang_btn.pressed.connect(_on_lang_pressed)
	_ai_status_btn.pressed.connect(_on_ai_status_pressed)

	_shortcuts_btn.pressed.connect(_open_shortcut_help)
	_about_btn.pressed.connect(_open_about_dialog)
	_update_banner_install_btn.pressed.connect(_on_install_update_requested)
	_update_banner_open_btn.pressed.connect(_on_update_banner_open_pressed)
	_update_banner_dismiss_btn.pressed.connect(_on_update_banner_dismiss_pressed)
	if _about_dialog != null:
		_about_dialog.connect(&"check_updates_requested", _on_manual_update_check_requested)
		_about_dialog.connect(&"install_update_requested", _on_install_update_requested)
	if _update_installer != null:
		_update_installer.connect(&"progress_changed", _on_update_install_progress)
		_update_installer.connect(&"update_failed", _on_update_install_failed)

	Events.ollama_status_changed.connect(_on_ollama_status_changed)
	Events.ollama_readiness_changed.connect(_on_ollama_readiness_changed)
	Events.provider_changed.connect(_on_provider_changed)
	Events.language_changed.connect(_on_language_changed)
	Events.ui_scale_changed.connect(_on_ui_scale_changed)
	Events.glass_mode_changed.connect(_on_glass_mode_changed)
	Events.generation_started.connect(_on_generation_started)
	Events.generation_finished.connect(_on_generation_finished)
	Events.generation_cancelled.connect(_on_generation_cancelled)
	Events.generation_error.connect(_on_generation_error)
	Events.send_formula_to_studio.connect(_on_route_to_studio_formula)
	Events.use_framework_in_studio.connect(_on_route_to_studio_framework)
	Events.use_craft_lens_in_studio.connect(_on_route_to_studio_craft_lens)
	Events.add_beat_to_studio.connect(_on_route_to_studio_beat)
	Events.open_beat_in_library.connect(_on_route_to_library)
	Events.open_beat_in_script.connect(_on_route_to_script)
	Events.focus_beat_in_studio.connect(_on_route_focus_beat_in_studio)
	Events.switch_main_tab.connect(select_tab)
	Events.open_about_dialog_requested.connect(_open_about_dialog)
	Events.update_check_completed.connect(_on_update_check_completed)


## Updates top-bar title, tab buttons, and EN/RU toggle label to match current language.
func _apply_localized_header() -> void:
	for i: int in range(mini(_nav_buttons.size(), TAB_DEFS.size())):
		_nav_buttons[i].text = Loc.t(str(TAB_DEFS[i][0]))
	_split_btn.text = Loc.t("split_view_btn")
	_split_btn.tooltip_text = ShortcutHelperCls.format_shortcut(Loc.t("split_view_btn_tip"))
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
	if _update_install_busy:
		_render_update_banner_install_state()
	elif not _update_install_error_code.is_empty():
		_render_update_banner_install_error()
	else:
		_update_banner_install_btn.text = Loc.t("update_install_restart_btn")
		if not _banner_latest_version.is_empty():
			_update_banner_label.text = Loc.t("update_banner_fmt") % [
				_banner_latest_version, _banner_current_version
			]
	if _shortcut_dialog != null:
		_shortcut_dialog.call(&"refresh_content")
	if _about_dialog != null:
		_about_dialog.call(&"refresh_content")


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
	if prov == "offline":
		_ai_status_btn.text = "○ %s" % Loc.t("status_pill_offline_mode")
		_apply_status_btn_color(ThemeBuilder.TEXT_MUTED)
		_ai_status_btn.tooltip_text = "%s — %s" % [
			Loc.t("status_offline_mode_tip"),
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
			var state_text: String = Loc.t("status_pill_offline")
			var badge_color: Color = ThemeBuilder.STATUS_ERR
			var detail: String = Loc.t("status_ollama_err")
			if _ollama_readiness == OllamaClient.ReadinessState.READY:
				state_text = Loc.t("status_pill_ready")
				badge_color = ThemeBuilder.STATUS_OK
				detail = "%s (%s)" % [Loc.t("status_ollama_ok"), model]
			elif _ollama_readiness == OllamaClient.ReadinessState.NO_MODEL:
				state_text = Loc.t("status_pill_no_model")
				badge_color = ThemeBuilder.STATUS_WARN
				detail = Loc.t("status_ollama_no_model")
			_ai_status_btn.text = "● %s: %s" % [Loc.t(short_key), state_text]
			_apply_status_btn_color(badge_color)
			_ai_status_btn.tooltip_text = "%s — %s" % [detail, Loc.t("open_ai_settings_btn")]
			return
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
	if not connected:
		_ollama_readiness = OllamaClient.ReadinessState.OFFLINE
	else:
		_ollama_readiness = AIBackend.ollama.get_readiness_state()
	_update_status_badge()


## Updates model-aware Ollama readiness state in header status indicator.
func _on_ollama_readiness_changed(state: int, _active_model: String) -> void:
	_ollama_readiness = state
	_ollama_connected = (state != OllamaClient.ReadinessState.OFFLINE)
	_update_status_badge()


## Refreshes header badge when active provider or model changes.
func _on_provider_changed(new_provider: String, _model: String) -> void:
	if AIBackend.ollama.is_connected_to_daemon():
		_ollama_connected = true
		_ollama_readiness = AIBackend.ollama.get_readiness_state()
	elif new_provider == "ollama":
		AIBackend.check_ollama_connection()
	_update_status_badge()


## Refreshes header labels and status tooltip when language changes.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_header()
	_update_status_badge()


## Applies or removes frosted Glass Mode styling on the shell theme and backdrop.
func _apply_glass_mode(enabled: bool) -> void:
	if theme != null and (enabled or _glass_mode_applied):
		ThemeBuilder.apply_glass_mode(theme, enabled)
		_glass_mode_applied = enabled
	_top_bar.add_theme_stylebox_override(&"panel", ThemeBuilder.make_topbar_style(enabled))
	if enabled:
		if _glass_backdrop_tex == null:
			_glass_backdrop_tex = ThemeBuilder.make_glass_backdrop_texture()
		_bg_gradient_rect.texture = _glass_backdrop_tex
		_bg_gradient_rect.visible = true
	else:
		_bg_gradient_rect.visible = false


## Reacts to live Glass Mode toggle changes from Settings.
func _on_glass_mode_changed(enabled: bool) -> void:
	_apply_glass_mode(enabled)


## Reapplies window content_scale_factor and responsive bounds when UI scale changes.
func _on_ui_scale_changed(_scale_factor: float) -> void:
	_apply_window_scale_and_bounds(false)


## Applies OS DPI * user scale to Window.content_scale_factor and clamps window bounds.
func _apply_window_scale_and_bounds(clamp_current_size: bool) -> void:
	_scale_bounds_apply_count += 1
	_last_scale_bounds_clamped = clamp_current_size
	if DisplayServer.get_name() == "headless":
		return
	var win: Window = get_window()
	if win == null:
		return
	var screen_idx: int = win.current_screen
	_last_screen_idx = screen_idx
	var screen_scale: float = DisplayServer.screen_get_scale(screen_idx)
	var screen_dpi: int = DisplayServer.screen_get_dpi(screen_idx)
	var effective_scale: float = compute_effective_scale(
		screen_scale, screen_dpi, DataStore.ui_scale
	)
	win.content_scale_factor = effective_scale
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_idx)
	win.min_size = compute_responsive_min_size(usable.size, effective_scale)
	if clamp_current_size:
		if usable.size.x > 0 and usable.size.y > 0:
			if win.size.x > usable.size.x or win.size.y > usable.size.y:
				win.size = Vector2i(
					mini(win.size.x, usable.size.x), mini(win.size.y, usable.size.y)
				)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)


## Applies global UI scale fallback when the active tab does not handle a zoom InputMap action.
func _handle_global_zoom_fallback(action_name: StringName) -> bool:
	if action_name == &"zoom_in":
		DataStore.set_ui_scale(DataStore.ui_scale + UI_SCALE_STEP)
		return true
	if action_name == &"zoom_out":
		DataStore.set_ui_scale(DataStore.ui_scale - UI_SCALE_STEP)
		return true
	if action_name == &"zoom_reset":
		DataStore.set_ui_scale(DataStore.UI_SCALE_DEFAULT)
		return true
	return false


## Shows busy amber indicator when streaming starts.
func _on_generation_started(_mode: String) -> void:
	_is_streaming = true
	_update_status_badge()


## Restores idle status indicator when streaming finishes.
func _on_generation_finished(_full_response: String) -> void:
	_is_streaming = false
	_update_status_badge()


## Restores idle status indicator when streaming is cancelled.
func _on_generation_cancelled() -> void:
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
			studio._on_send_formula_to_studio(
				beats, framework_id, formula_note, propp_payload
			)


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


## Switches to Beat Studio tab when Frameworks tab sends a craft lens, forwarding if newly mounted.
func _on_route_to_studio_craft_lens(lens_id: String) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_BEAT_STUDIO)
	select_tab(TAB_BEAT_STUDIO)
	if not was_mounted:
		var studio: BeatStudioTab = _tab_container.get_tab_control(TAB_BEAT_STUDIO) as BeatStudioTab
		if studio != null:
			studio._on_use_craft_lens_in_studio(lens_id)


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
		_latest_update_status = status.duplicate(true)
		_banner_latest_version = str(status.get("latest_version", ""))
		_banner_current_version = str(
			status.get("current_version", UpdateCheckerCls.get_current_version())
		)
		_latest_release_url = str(
			status.get("release_url", UpdateCheckerCls.RELEASES_FALLBACK_URL)
		)
		_update_install_busy = false
		_update_install_stage = ""
		_update_install_pct = 0.0
		_update_install_error_code = ""
		_update_banner_label.text = Loc.t("update_banner_fmt") % [
			_banner_latest_version, _banner_current_version
		]
		var can_install: bool = _can_install_in_app(status)
		_update_banner_install_btn.visible = can_install
		FocusLifecycleCls.set_button_async_busy(_update_banner_install_btn, false)
		_update_banner_install_btn.text = Loc.t("update_install_restart_btn")
		_update_banner.visible = true


## Returns true when the current runtime and release payload support in-app self-update.
func _can_install_in_app(status: Dictionary) -> bool:
	var preflight: Dictionary = UpdateInstallerCls.can_self_update()
	if not bool(preflight.get("ok", false)):
		return false
	return (
		not str(status.get("asset_url", "")).is_empty()
		and not str(status.get("checksums_url", "")).is_empty()
		and not str(status.get("checksums_sig_url", "")).is_empty()
	)


## Starts or cancels an in-app download + SHA-256 verify + swap update flow.
func _on_install_update_requested() -> void:
	if _update_installer == null:
		return
	if bool(_update_installer.call(&"is_busy")):
		_update_installer.call(&"cancel")
		_update_install_busy = false
		_update_install_stage = ""
		_update_install_pct = 0.0
		_update_install_error_code = ""
		FocusLifecycleCls.set_button_async_busy(_update_banner_install_btn, false)
		_update_banner_install_btn.text = Loc.t("update_install_restart_btn")
		if not _banner_latest_version.is_empty():
			_update_banner_label.text = Loc.t("update_banner_fmt") % [
				_banner_latest_version, _banner_current_version
			]
		if _about_dialog != null:
			_about_dialog.call(&"apply_update_status", _latest_update_status)
		return
	_update_installer.call(&"start_update", _latest_update_status)


## Updates banner and AboutDialog progress while downloading, verifying, or extracting.
func _on_update_install_progress(stage: String, pct: float) -> void:
	_update_install_busy = true
	_update_install_stage = stage
	_update_install_pct = pct
	_update_install_error_code = ""
	_render_update_banner_install_state()
	if _about_dialog != null:
		_about_dialog.call(&"apply_install_progress", stage, pct)


## Surfaces an in-app update error while keeping the manual release link available.
func _on_update_install_failed(error_code: String, _detail: String) -> void:
	_update_install_busy = false
	_update_install_stage = ""
	_update_install_pct = 0.0
	_update_install_error_code = error_code
	_render_update_banner_install_error()
	if _about_dialog != null:
		_about_dialog.call(&"apply_install_error", error_code)


## Renders the active in-app install stage and button state in the top update banner.
func _render_update_banner_install_state() -> void:
	_update_banner_label.text = _format_install_stage(_update_install_stage, _update_install_pct)
	var is_downloading: bool = (
		_update_install_stage == "checksums" or _update_install_stage == "downloading"
	)
	FocusLifecycleCls.set_button_async_busy(
		_update_banner_install_btn, not is_downloading,
		[_update_banner_open_btn, _update_banner_dismiss_btn, _about_btn]
	)
	_update_banner_install_btn.text = (
		Loc.t("update_cancel_btn") if is_downloading else Loc.t("update_installing_btn")
	)


## Renders the most recent in-app install error in the top update banner.
func _render_update_banner_install_error() -> void:
	var msg: String = Loc.t("update_install_err_checksum") if (
		_update_install_error_code == "checksum_mismatch"
		or _update_install_error_code == "checksum_missing"
		or _update_install_error_code == "signature_invalid"
		or _update_install_error_code == "os_signature_invalid"
	) else Loc.t("update_install_err_generic")
	_update_banner_label.text = msg
	FocusLifecycleCls.set_button_async_busy(_update_banner_install_btn, false)
	_update_banner_install_btn.text = Loc.t("update_install_restart_btn")


## Formats localized progress text for each in-app update stage.
func _format_install_stage(stage: String, pct: float) -> String:
	match stage:
		"checksums":
			return Loc.t("update_stage_checksums")
		"downloading":
			return Loc.t("update_stage_downloading_fmt") % [
				_banner_latest_version, int(roundf(pct))
			]
		"verifying":
			return Loc.t("update_stage_verifying")
		"extracting":
			return Loc.t("update_stage_extracting")
	return Loc.t("update_installing_btn")


## Opens the official release page from the dismissible top update banner.
func _on_update_banner_open_pressed() -> void:
	var target: String = (
		UpdateCheckerCls.RELEASES_FALLBACK_URL
		if _latest_release_url.is_empty()
		else _latest_release_url
	)
	SafeLauncherCls.open_web_url(target)


## Returns the currently active workspace view (docked Script pane in split mode, or current tab).
func _get_active_workspace_view() -> Control:
	if _split_mode_active and _docked_script_tab != null and _split_script_focused:
		return _docked_script_tab
	return _tab_container.get_current_tab_control()


## Hides the update notification banner for the current session and hands off keyboard focus.
func _on_update_banner_dismiss_pressed() -> void:
	_update_banner.visible = false
	var active_view: Control = _get_active_workspace_view()
	if active_view != null:
		FocusLifecycleCls.focus_view(active_view)


## Routes Beat Studio's Open in Script request without changing the left pane in split mode.
func _on_route_to_script(
	project_id: String,
	chapter_id: String,
	coord_key: String,
	beat_uid: String
) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_SCRIPT)
	if not _split_mode_active:
		select_tab(TAB_SCRIPT)
	else:
		_ensure_tab_mounted(TAB_SCRIPT)
	if not was_mounted:
		var script_tab: Control = get_workspace_tab(TAB_SCRIPT)
		if script_tab != null and script_tab.has_method(&"_on_open_beat_in_script"):
			script_tab.call(&"_on_open_beat_in_script", project_id, chapter_id, coord_key, beat_uid)


## Routes Script's Open in Table request to Beat Studio (in-place in split mode, or tab switch).
func _on_route_focus_beat_in_studio(
	project_id: String,
	chapter_id: String,
	coord_key: String
) -> void:
	var was_mounted: bool = is_tab_mounted(TAB_BEAT_STUDIO)
	if not _split_mode_active or _tab_container.current_tab != TAB_BEAT_STUDIO:
		select_tab(TAB_BEAT_STUDIO)
	if not was_mounted:
		var studio_tab: Control = get_workspace_tab(TAB_BEAT_STUDIO)
		if studio_tab != null and studio_tab.has_method(&"_on_focus_beat_in_studio"):
			studio_tab.call(&"_on_focus_beat_in_studio", project_id, chapter_id, coord_key)


