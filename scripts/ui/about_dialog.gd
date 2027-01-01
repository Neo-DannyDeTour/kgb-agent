## Localized About, Help, Update Check, and Feedback modal dialog.
class_name AboutDialog
extends AcceptDialog

## Emitted when the user clicks Check for Updates inside the dialog.
signal check_updates_requested

## Emitted when the user clicks Update & Restart inside the dialog.
signal install_update_requested

## Official external documentation, release, community, and issue links.
const DOCS_URL: String = "https://github.com/Neo-DannyDeTour/kgb-agent#readme"
const RELEASES_URL: String = "https://github.com/Neo-DannyDeTour/kgb-agent/releases"
const DISCUSSIONS_URL: String = "https://github.com/Neo-DannyDeTour/kgb-agent/issues"
const BUG_REPORT_BASE_URL: String = (
	"https://github.com/Neo-DannyDeTour/kgb-agent/issues/new?template=bug_report.yml"
)

## Preferred logical dialog dimensions before viewport clamping.
const PREFERRED_SIZE: Vector2i = Vector2i(600, 560)

## Vertical scroll increment in pixels for Up/Down arrow navigation.
const SCROLL_LINE_STEP: int = 48

## Fallback vertical page scroll increment when container height is not yet laid out.
const SCROLL_PAGE_FALLBACK: int = 240

## Preloaded URL safety launcher, update checker, self-updater, and focus lifecycle helpers.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")
const UpdateInstallerCls = preload("res://scripts/data/update_installer.gd")
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Cached update check status dictionary rendered in the Updates panel.
var _update_status: Dictionary = {}

## True while a manual update check request is currently active.
var _is_checking: bool = false

## True while an in-app update install is currently active.
var _install_busy: bool = false

## Active in-app install stage ("checksums", "downloading", "verifying", "extracting").
var _install_stage: String = ""

## Active in-app download progress percentage (`0.0..100.0`).
var _install_pct: float = 0.0

## Most recent in-app install error code when an install attempt failed.
var _install_error_code: String = ""

## True while syncing the startup CheckBox from DataStore to avoid recursion.
var _syncing_toggle: bool = false

## Latest release URL when an update is available.
var _latest_release_url: String = RELEASES_URL

## UI widget references populated in `_build_ui()`.
var _scroll: ScrollContainer = null
var _app_title_lbl: Label = null
var _app_subtitle_lbl: Label = null
var _runtime_hdr_lbl: Label = null
var _version_lbl: Label = null
var _os_lbl: Label = null
var _engine_lbl: Label = null
var _copy_diag_btn: Button = null
var _diag_feedback_lbl: Label = null
var _updates_hdr_lbl: Label = null
var _check_updates_btn: Button = null
var _install_update_btn: Button = null
var _open_release_btn: Button = null
var _update_status_lbl: Label = null
var _auto_check_box: CheckBox = null
var _privacy_note_lbl: Label = null
var _links_hdr_lbl: Label = null
var _docs_btn: Button = null
var _releases_btn: Button = null
var _discussions_btn: Button = null
var _bug_btn: Button = null


## Configures dialog dimensions, builds layout once, and connects global signals.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	initial_position = Window.WINDOW_INITIAL_POSITION_CENTER_MAIN_WINDOW_SCREEN
	size = PREFERRED_SIZE
	_build_ui()
	Events.auto_update_setting_changed.connect(_on_auto_update_setting_changed)
	refresh_content()


## Disconnects global Events signals on exit tree.
func _exit_tree() -> void:
	if Events.auto_update_setting_changed.is_connected(_on_auto_update_setting_changed):
		Events.auto_update_setting_changed.disconnect(_on_auto_update_setting_changed)


## Returns the configured runtime application version from `project.godot`.
static func get_app_version() -> String:
	return UpdateCheckerCls.get_current_version()


## Returns a concise Godot engine version string (e.g. `Godot 4.8.0-stable`).
static func get_engine_version_string() -> String:
	var info: Dictionary = Engine.get_version_info()
	var maj: int = int(info.get("major", 4))
	var min_v: int = int(info.get("minor", 0))
	var pat: int = int(info.get("patch", 0))
	var status: String = str(info.get("status", "stable"))
	return "Godot %d.%d.%d-%s" % [maj, min_v, pat, status]


## Builds a privacy-safe diagnostics summary string for bug reports (no projects or API keys).
static func build_diagnostics_text(
	version_override: String = "",
	os_override: String = "",
	engine_override: String = ""
) -> String:
	var app_ver: String = get_app_version() if version_override.is_empty() else version_override
	var os_name: String = OS.get_name() if os_override.is_empty() else os_override
	var engine_str: String = (
		get_engine_version_string() if engine_override.is_empty() else engine_override
	)
	var os_ver: String = OS.get_version()
	var os_line: String = os_name if os_ver.is_empty() else "%s (%s)" % [os_name, os_ver]
	var lines: Array[String] = [
		"App: KGB Agent v%s" % app_ver,
		"OS: %s" % os_line,
		"Engine: %s" % engine_str,
		"UI Language: %s" % DataStore.language.to_upper(),
		"UI Scale: %d%%" % int(roundf(DataStore.ui_scale * 100.0))
	]
	return "\n".join(lines)


## Builds a pre-filled GitHub Bug Report URL encoded safely for `SafeLauncher.open_web_url`.
static func build_bug_report_url(
	version_override: String = "",
	os_override: String = ""
) -> String:
	var app_ver: String = get_app_version() if version_override.is_empty() else version_override
	var os_name: String = OS.get_name() if os_override.is_empty() else os_override
	var ver_q: String = ("v%s" % app_ver).uri_encode()
	var os_q: String = os_name.uri_encode()
	return "%s&version=%s&os=%s" % [BUG_REPORT_BASE_URL, ver_q, os_q]


## Refreshes all localized labels, runtime details, and update status text.
func refresh_content() -> void:
	title = Loc.t("about_dialog_title")
	if _app_title_lbl == null:
		return
	var app_ver: String = get_app_version()
	_app_title_lbl.text = "KGB Agent  v%s" % app_ver
	_app_subtitle_lbl.text = Loc.t("about_app_subtitle")
	_runtime_hdr_lbl.text = Loc.t("about_runtime_hdr")
	_version_lbl.text = Loc.t("about_version_fmt") % app_ver
	_os_lbl.text = Loc.t("about_os_fmt") % OS.get_name()
	_engine_lbl.text = Loc.t("about_engine_fmt") % get_engine_version_string()
	_copy_diag_btn.text = Loc.t("about_copy_diag_btn")
	_updates_hdr_lbl.text = Loc.t("about_updates_hdr")
	_check_updates_btn.text = Loc.t("about_check_updates_btn")
	if not _install_busy:
		_install_update_btn.text = Loc.t("update_install_restart_btn")
	_open_release_btn.text = Loc.t("about_open_release_btn")
	_auto_check_box.text = Loc.t("about_auto_check_chk")
	_privacy_note_lbl.text = Loc.t("about_privacy_note")
	_links_hdr_lbl.text = Loc.t("about_links_hdr")
	_docs_btn.text = Loc.t("about_docs_btn")
	_releases_btn.text = Loc.t("about_releases_btn")
	_discussions_btn.text = Loc.t("about_discussions_btn")
	_bug_btn.text = Loc.t("about_report_bug_btn")
	_sync_auto_check_toggle()
	_render_update_status()


## Opens the dialog centered with freshly localized content and managed modal focus.
func open_centered(fallback_focus: Control = null) -> void:
	if _diag_feedback_lbl != null:
		_diag_feedback_lbl.text = ""
	refresh_content()
	FocusLifecycleCls.open_modal(self, get_ok_button(), fallback_focus, PREFERRED_SIZE)


## Marks the update check UI as in-progress while awaiting GitHub Releases response.
func set_checking_state() -> void:
	_is_checking = true
	_install_busy = false
	_install_stage = ""
	_install_pct = 0.0
	_install_error_code = ""
	_render_update_status()


## Applies a completed [UpdateChecker] status dictionary to the Updates panel.
func apply_update_status(status: Dictionary) -> void:
	_is_checking = false
	_install_busy = false
	_install_stage = ""
	_install_pct = 0.0
	_install_error_code = ""
	_update_status = status.duplicate(true)
	var url: String = str(_update_status.get("release_url", "")).strip_edges()
	_latest_release_url = url if not url.is_empty() else RELEASES_URL
	_render_update_status()


## Renders live download/verify/extract progress inside the Updates panel.
func apply_install_progress(stage: String, pct: float) -> void:
	_install_busy = true
	_install_stage = stage
	_install_pct = pct
	_install_error_code = ""
	_render_install_progress()


## Surfaces an in-app install failure inside the Updates panel.
func apply_install_error(error_code: String) -> void:
	_install_busy = false
	_install_stage = ""
	_install_pct = 0.0
	_install_error_code = error_code
	_render_install_error()


## Renders the cached active in-app install stage and percentage in the current locale.
func _render_install_progress() -> void:
	if _update_status_lbl == null:
		return
	var lat_ver: String = str(_update_status.get("latest_version", ""))
	var is_downloading: bool = _install_stage == "checksums" or _install_stage == "downloading"
	_install_update_btn.visible = true
	FocusLifecycleCls.set_button_async_busy(
		_install_update_btn, not is_downloading,
		[_open_release_btn, _auto_check_box, _copy_diag_btn, get_ok_button()]
	)
	FocusLifecycleCls.set_button_async_busy(
		_check_updates_btn, true,
		[_install_update_btn, _open_release_btn, _auto_check_box, get_ok_button()]
	)
	_install_update_btn.text = (
		Loc.t("update_cancel_btn") if is_downloading else Loc.t("update_installing_btn")
	)
	var text: String = Loc.t("update_installing_btn")
	if _install_stage == "checksums":
		text = Loc.t("update_stage_checksums")
	elif _install_stage == "downloading":
		text = Loc.t("update_stage_downloading_fmt") % [lat_ver, int(roundf(_install_pct))]
	elif _install_stage == "verifying":
		text = Loc.t("update_stage_verifying")
	elif _install_stage == "extracting":
		text = Loc.t("update_stage_extracting")
	_update_status_lbl.text = text
	_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)


## Renders the cached in-app install error message in the current locale.
func _render_install_error() -> void:
	if _update_status_lbl == null:
		return
	FocusLifecycleCls.set_button_async_busy(_check_updates_btn, false)
	FocusLifecycleCls.set_button_async_busy(_install_update_btn, false)
	_install_update_btn.text = Loc.t("update_install_restart_btn")
	_open_release_btn.visible = true
	var is_hash_err: bool = (
		_install_error_code == "checksum_mismatch"
		or _install_error_code == "checksum_missing"
		or _install_error_code == "signature_invalid"
		or _install_error_code == "os_signature_invalid"
	)
	_update_status_lbl.text = (
		Loc.t("update_install_err_checksum") if is_hash_err else Loc.t("update_install_err_generic")
	)
	_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)


## Constructs the scrollable 3-section dialog body.
func _build_ui() -> void:
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.focus_mode = Control.FOCUS_ALL
	_scroll.gui_input.connect(_on_scroll_gui_input)
	add_child(_scroll)

	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_left", 10)
	margin.add_theme_constant_override(&"margin_top", 8)
	margin.add_theme_constant_override(&"margin_right", 14)
	margin.add_theme_constant_override(&"margin_bottom", 8)
	_scroll.add_child(margin)

	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override(&"separation", 12)
	margin.add_child(root_vbox)

	_build_identity_section(root_vbox)
	_build_updates_section(root_vbox)
	_build_links_section(root_vbox)


## Builds the app header, runtime info, and Copy Diagnostics section.
func _build_identity_section(parent_vbox: VBoxContainer) -> void:
	var vbox: VBoxContainer = _make_section_panel(parent_vbox)

	_app_title_lbl = Label.new()
	_app_title_lbl.add_theme_font_size_override(&"font_size", 18)
	_app_title_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
	vbox.add_child(_app_title_lbl)

	_app_subtitle_lbl = Label.new()
	_app_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_app_subtitle_lbl.add_theme_font_size_override(&"font_size", 12)
	_app_subtitle_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	vbox.add_child(_app_subtitle_lbl)

	_runtime_hdr_lbl = _make_section_header(vbox)
	_version_lbl = _make_info_label(vbox)
	_os_lbl = _make_info_label(vbox)
	_engine_lbl = _make_info_label(vbox)

	var diag_row: HBoxContainer = HBoxContainer.new()
	diag_row.add_theme_constant_override(&"separation", 10)
	vbox.add_child(diag_row)

	_copy_diag_btn = Button.new()
	_copy_diag_btn.pressed.connect(_on_copy_diagnostics_pressed)
	diag_row.add_child(_copy_diag_btn)

	_diag_feedback_lbl = Label.new()
	_diag_feedback_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_diag_feedback_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_diag_feedback_lbl.add_theme_font_size_override(&"font_size", 12)
	_diag_feedback_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_OK)
	diag_row.add_child(_diag_feedback_lbl)


## Builds the manual Check for Updates and opt-in startup toggle section.
func _build_updates_section(parent_vbox: VBoxContainer) -> void:
	var vbox: VBoxContainer = _make_section_panel(parent_vbox)
	_updates_hdr_lbl = _make_section_header(vbox)

	var btn_row: HFlowContainer = HFlowContainer.new()
	btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_theme_constant_override(&"h_separation", 8)
	btn_row.add_theme_constant_override(&"v_separation", 8)
	vbox.add_child(btn_row)

	_check_updates_btn = Button.new()
	_check_updates_btn.pressed.connect(_on_check_updates_pressed)
	btn_row.add_child(_check_updates_btn)

	_install_update_btn = Button.new()
	_install_update_btn.visible = false
	_install_update_btn.pressed.connect(_on_install_update_pressed)
	btn_row.add_child(_install_update_btn)

	_open_release_btn = Button.new()
	_open_release_btn.visible = false
	_open_release_btn.pressed.connect(_on_open_release_pressed)
	btn_row.add_child(_open_release_btn)

	_update_status_lbl = Label.new()
	_update_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_status_lbl.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(_update_status_lbl)

	_auto_check_box = CheckBox.new()
	_auto_check_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto_check_box.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auto_check_box.toggled.connect(_on_auto_check_toggled)
	vbox.add_child(_auto_check_box)

	_privacy_note_lbl = Label.new()
	_privacy_note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_privacy_note_lbl.add_theme_font_size_override(&"font_size", 12)
	_privacy_note_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	vbox.add_child(_privacy_note_lbl)


## Builds the Documentation, Release Notes, Community/Issues, and Report Bug links section.
func _build_links_section(parent_vbox: VBoxContainer) -> void:
	var vbox: VBoxContainer = _make_section_panel(parent_vbox)
	_links_hdr_lbl = _make_section_header(vbox)

	var flow: HFlowContainer = HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override(&"h_separation", 8)
	flow.add_theme_constant_override(&"v_separation", 8)
	vbox.add_child(flow)

	_docs_btn = Button.new()
	_docs_btn.pressed.connect(_open_url.bind(DOCS_URL))
	flow.add_child(_docs_btn)

	_releases_btn = Button.new()
	_releases_btn.pressed.connect(_open_url.bind(RELEASES_URL))
	flow.add_child(_releases_btn)

	_discussions_btn = Button.new()
	_discussions_btn.pressed.connect(_open_url.bind(DISCUSSIONS_URL))
	flow.add_child(_discussions_btn)

	_bug_btn = Button.new()
	_bug_btn.pressed.connect(_on_report_bug_pressed)
	flow.add_child(_bug_btn)


## Creates a styled panel section container and returns its inner VBoxContainer.
func _make_section_panel(parent_vbox: VBoxContainer) -> VBoxContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		&"panel",
		ThemeBuilder.make_flat_box(ThemeBuilder.BG_PANEL, ThemeBuilder.BORDER, 5, 12, 10)
	)
	parent_vbox.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 6)
	panel.add_child(vbox)
	return vbox


## Creates an accent-colored section header label.
func _make_section_header(parent_vbox: VBoxContainer) -> Label:
	var lbl: Label = Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override(&"font_size", 14)
	lbl.add_theme_color_override(&"font_color", ThemeBuilder.ACCENT)
	parent_vbox.add_child(lbl)
	return lbl


## Creates a standard runtime info label.
func _make_info_label(parent_vbox: VBoxContainer) -> Label:
	var lbl: Label = Label.new()
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_PRIMARY)
	parent_vbox.add_child(lbl)
	return lbl


## Syncs the opt-in startup update CheckBox from DataStore.
func _sync_auto_check_toggle() -> void:
	if _auto_check_box == null:
		return
	_syncing_toggle = true
	_auto_check_box.button_pressed = DataStore.auto_check_updates
	_syncing_toggle = false


## Renders the current update check state into `_update_status_lbl` and button controls.
func _render_update_status() -> void:
	if _update_status_lbl == null:
		return
	if _install_busy:
		_render_install_progress()
		return
	if not _install_error_code.is_empty():
		_render_install_error()
		return
	if _is_checking:
		_install_update_btn.visible = false
		_open_release_btn.visible = false
		FocusLifecycleCls.set_button_async_busy(
			_check_updates_btn, true, [_auto_check_box, _copy_diag_btn, get_ok_button()]
		)
		_update_status_lbl.text = Loc.t("update_status_checking")
		_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
		return
	FocusLifecycleCls.set_button_async_busy(_check_updates_btn, false)
	_render_update_check_result()


## Renders the idle, available, up-to-date, or error result from `_update_status`.
func _render_update_check_result() -> void:
	if _update_status.is_empty():
		_install_update_btn.visible = false
		_open_release_btn.visible = false
		_update_status_lbl.text = Loc.t("update_status_idle")
		_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
		return
	var state: String = str(_update_status.get("state", ""))
	var cur_ver: String = str(_update_status.get("current_version", get_app_version()))
	var lat_ver: String = str(_update_status.get("latest_version", ""))
	if state == "update_available":
		var can_install: bool = (
			bool(UpdateInstallerCls.can_self_update().get("ok", false))
			and not str(_update_status.get("asset_url", "")).is_empty()
			and not str(_update_status.get("checksums_url", "")).is_empty()
			and not str(_update_status.get("checksums_sig_url", "")).is_empty()
		)
		_install_update_btn.visible = can_install
		FocusLifecycleCls.set_button_async_busy(_install_update_btn, false)
		_install_update_btn.text = Loc.t("update_install_restart_btn")
		_open_release_btn.visible = true
		_update_status_lbl.text = Loc.t("update_status_available_fmt") % [lat_ver, cur_ver]
		_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_WARN)
	elif state == "platform_unavailable":
		_install_update_btn.visible = false
		_open_release_btn.visible = false
		var target_os: String = str(_update_status.get("os_name", OS.get_name())).strip_edges()
		if target_os.is_empty():
			target_os = OS.get_name()
		_update_status_lbl.text = (
			Loc.t("update_status_platform_unavailable_fmt") % [lat_ver, target_os, cur_ver]
		)
		_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.TEXT_MUTED)
	elif state == "up_to_date":
		_install_update_btn.visible = false
		_open_release_btn.visible = false
		_update_status_lbl.text = Loc.t("update_status_up_to_date_fmt") % cur_ver
		_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_OK)
	else:
		_install_update_btn.visible = false
		_open_release_btn.visible = false
		var err_code: String = str(_update_status.get("error_code", "network_error"))
		if err_code == "rate_limited":
			_update_status_lbl.text = Loc.t("update_status_rate_limited")
		elif err_code == "timeout":
			_update_status_lbl.text = Loc.t("update_status_timeout")
		else:
			_update_status_lbl.text = Loc.t("update_status_error")
		_update_status_lbl.add_theme_color_override(&"font_color", ThemeBuilder.STATUS_ERR)


## Copies diagnostic details to clipboard and displays confirmation feedback.
func _on_copy_diagnostics_pressed() -> void:
	var diag: String = build_diagnostics_text()
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(diag)
	_diag_feedback_lbl.text = Loc.t("about_diag_copied")


## Requests a manual GitHub Releases update check.
func _on_check_updates_pressed() -> void:
	set_checking_state()
	check_updates_requested.emit()


## Requests an in-app download + SHA-256 verify + restart update.
func _on_install_update_pressed() -> void:
	install_update_requested.emit()


## Opens the latest GitHub Release URL in the OS default browser.
func _on_open_release_pressed() -> void:
	SafeLauncherCls.open_web_url(_latest_release_url)


## Persists opt-in startup update check preference in DataStore.
func _on_auto_check_toggled(toggled_on: bool) -> void:
	if not _syncing_toggle:
		DataStore.set_auto_check_updates(toggled_on)


## Keeps CheckBox synced when updated from Settings tab.
func _on_auto_update_setting_changed(_enabled: bool) -> void:
	_sync_auto_check_toggle()


## Opens a pre-filled GitHub Bug Report form in the OS default browser.
func _on_report_bug_pressed() -> void:
	SafeLauncherCls.open_web_url(build_bug_report_url())


## Opens an external HTTPS URL via SafeLauncher.
func _open_url(url: String) -> void:
	SafeLauncherCls.open_web_url(url)


## Handles Up, Down, PageUp, and PageDown keyboard scrolling on the dialog ScrollContainer.
func _on_scroll_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed:
		return
	if key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	var page_step: int = _get_scroll_page_step()
	var delta: int = 0
	match key_ev.keycode:
		KEY_UP:
			delta = -SCROLL_LINE_STEP
		KEY_DOWN:
			delta = SCROLL_LINE_STEP
		KEY_PAGEUP:
			delta = -page_step
		KEY_PAGEDOWN:
			delta = page_step
		_:
			return
	_scroll_by(delta)
	if _scroll != null:
		_scroll.accept_event()


## Returns the vertical page scroll increment based on current scroll container height.
func _get_scroll_page_step() -> int:
	if _scroll != null and _scroll.size.y > float(SCROLL_LINE_STEP):
		return maxi(SCROLL_LINE_STEP, int(_scroll.size.y) - SCROLL_LINE_STEP)
	return SCROLL_PAGE_FALLBACK


## Adjusts vertical scroll position by `delta` pixels, clamped to non-negative offsets.
func _scroll_by(delta: int) -> void:
	if _scroll == null:
		return
	_scroll.scroll_vertical = maxi(0, _scroll.scroll_vertical + delta)
