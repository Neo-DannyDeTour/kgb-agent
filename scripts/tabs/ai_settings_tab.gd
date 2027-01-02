## AI Settings tab managing Ollama, Gemini, Claude, OpenAI, and Custom OpenAI-compatible APIs.
class_name AISettingsTab
extends MarginContainer

## Preloaded cloud clients, Ollama install command, status colors, and tab/path constants.
const ClaudeClientCls = preload("res://scripts/ai/claude_client.gd")
const OpenAIClientCls = preload("res://scripts/ai/openai_client.gd")

## Preloaded API key environment-variable helper.
const ApiKeyStoreCls = preload("res://scripts/data/api_key_store.gd")

## Preloaded UI feedback/dialog clamping helper.
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

## Presets offered in the UI Scale dropdown (includes 10% keyboard zoom steps and 85%/125%).
const UI_SCALE_PRESETS: Array[float] = [0.85, 0.90, 1.00, 1.10, 1.20, 1.25, 1.30, 1.40, 1.50]

## Presets offered in the Ollama context window (`num_ctx`) dropdown.
const OLLAMA_CTX_PRESETS: Array[int] = [4096, 8192, 16384, 32768, 65536, 131072]

## OS-specific Ollama install commands or download links copied by Copy Install Command.
const OLLAMA_INSTALL_CMD_LINUX: String = "curl -fsSL https://ollama.com/install.sh | sh"
const OLLAMA_INSTALL_CMD_MACOS: String = "brew install --cask ollama"
const OLLAMA_INSTALL_CMD_WINDOWS: String = "winget install Ollama.Ollama"
const OLLAMA_DOWNLOAD_URL: String = "https://ollama.com/download"

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")
const FormSubmitHelperCls = preload("res://scripts/ui/form_submit_helper.gd")
const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")

## Color used for successful connection or installed status readouts.
const COLOR_OK: Color = Color(0.45, 0.88, 0.58, 1.0)
const COLOR_ERR: Color = Color(0.95, 0.55, 0.45, 1.0)
const CLOUD_TAB_GEMINI: int = 0
const CLOUD_TAB_CLAUDE: int = 1
const CLOUD_TAB_OPENAI: int = 2
const CLOUD_TAB_CUSTOM: int = 3

## Minimum inner scroll width required for side-by-side OllamaPanel + CloudTabs layout.
const SPLIT_ROW_TWO_COL_MIN_WIDTH: float = 860.0

## Stretch ratios preserved for OllamaPanel and CloudTabs in side-by-side mode.
const OLLAMA_PANEL_STRETCH_RATIO: float = 0.56
const CLOUD_TABS_STRETCH_RATIO: float = 0.44

## Bounded retry configuration for post-launch Ollama daemon connectivity probes.
const LAUNCH_PROBE_MAX_ATTEMPTS: int = 5
const LAUNCH_PROBE_INTERVAL_SEC: float = 1.0

## Node path prefixes for `@onready` lookups.
const P_ROW: String = "MainScroll/MainVBox/ProviderPanel/ProviderRow/"
const GEN_BOX: String = "MainScroll/MainVBox/GeneralPanel/GeneralVBox/"
const PARAMS_BOX: String = "MainScroll/MainVBox/GenerationPanel/GenerationVBox/"
const O_BOX: String = "MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/"
const G_BOX: String = "MainScroll/MainVBox/SplitRow/CloudTabs/Gemini/GeminiVBox/"

## Cached Ollama model list, daemon state, status flags, and dynamic cloud tab widgets.
var _installed_models: Array[String] = []
var _daemon_state: int = -1
var _daemon_error: String = ""
var _has_custom_pull_status: bool = false
var _has_custom_test_status: bool = false
var _hardware_populated: bool = false
var _cloud_ui: Dictionary = {}
var _cloud_has_status: Dictionary = {}
var _gemini_key_placeholder: String = ""
var _syncing_display_ui: bool = false
var _syncing_gen_ui: bool = false
var _hardware_snapshot: Dictionary = {}
var _hardware_probe_requested: bool = false
var _ollama_probe_requested: bool = false
var _launch_probe_timer: Timer = null
var _launch_probe_retries_left: int = 0
var _locale_dirty: bool = false
var _locale_refresh_count: int = 0

@onready var _main_scroll: ScrollContainer = $MainScroll
@onready var _split_row: BoxContainer = $MainScroll/MainVBox/SplitRow
@onready var _ollama_panel: PanelContainer = $MainScroll/MainVBox/SplitRow/OllamaPanel
@onready var _provider_title_label: Label = get_node(P_ROW + "ProviderTitle") as Label
@onready var _offline_mode_btn: Button = get_node(P_ROW + "OfflineModeBtn") as Button
@onready var _ollama_mode_btn: Button = get_node(P_ROW + "OllamaModeBtn") as Button
@onready var _gemini_mode_btn: Button = get_node(P_ROW + "GeminiModeBtn") as Button
@onready var _claude_mode_btn: Button = get_node(P_ROW + "ClaudeModeBtn") as Button
@onready var _openai_mode_btn: Button = get_node(P_ROW + "OpenAIModeBtn") as Button
@onready var _custom_mode_btn: Button = get_node(P_ROW + "CustomModeBtn") as Button
@onready var _active_model_label: Label = get_node(P_ROW + "ActiveModelLabel") as Label
@onready var _general_header_label: Label = get_node(GEN_BOX + "GeneralHeader") as Label
@onready var _export_dir_label: Label = get_node(GEN_BOX + "ExportDirRow/ExportDirLabel") as Label
@onready var _export_dir_edit: LineEdit = (
	get_node(GEN_BOX + "ExportDirRow/ExportDirEdit") as LineEdit
)
@onready var _browse_export_dir_btn: Button = (
	get_node(GEN_BOX + "ExportDirRow/BrowseExportDirBtn") as Button
)
@onready var _reset_export_dir_btn: Button = (
	get_node(GEN_BOX + "ExportDirRow/ResetExportDirBtn") as Button
)
@onready var _export_dir_dialog: FileDialog = $ExportDirDialog
@onready var _ui_scale_label: Label = get_node(GEN_BOX + "DisplayScaleRow/UiScaleLabel") as Label
@onready var _ui_scale_option: OptionButton = (
	get_node(GEN_BOX + "DisplayScaleRow/UiScaleOption") as OptionButton
)
@onready var _editor_font_label: Label = (
	get_node(GEN_BOX + "DisplayScaleRow/EditorFontLabel") as Label
)
@onready var _editor_font_spin: SpinBox = (
	get_node(GEN_BOX + "DisplayScaleRow/EditorFontSpin") as SpinBox
)
@onready var _glass_mode_check: CheckBox = (
	get_node(GEN_BOX + "DisplayScaleRow/GlassModeCheck") as CheckBox
)
@onready var _app_version_label: Label = (
	get_node(GEN_BOX + "AppInfoRow/AppVersionLabel") as Label
)
@onready var _auto_update_check: CheckBox = (
	get_node(GEN_BOX + "AppInfoRow/AutoUpdateCheck") as CheckBox
)
@onready var _about_help_btn: Button = (
	get_node(GEN_BOX + "AppInfoRow/AboutHelpBtn") as Button
)
@onready var _gen_header_label: Label = get_node(PARAMS_BOX + "GenerationHeader") as Label
@onready var _max_output_label: Label = (
	get_node(PARAMS_BOX + "GenerationRow/MaxOutputLabel") as Label
)
@onready var _max_output_spin: SpinBox = (
	get_node(PARAMS_BOX + "GenerationRow/MaxOutputSpin") as SpinBox
)
@onready var _custom_temp_check: CheckBox = (
	get_node(PARAMS_BOX + "GenerationRow/CustomTempCheck") as CheckBox
)
@onready var _temp_label: Label = get_node(PARAMS_BOX + "GenerationRow/TempLabel") as Label
@onready var _temp_spin: SpinBox = get_node(PARAMS_BOX + "GenerationRow/TempSpin") as SpinBox
@onready var _reset_gen_btn: Button = get_node(PARAMS_BOX + "GenerationRow/ResetGenBtn") as Button
@onready var _ollama_header_label: Label = get_node(O_BOX + "OllamaHeader") as Label
@onready var _hardware_label: Label = get_node(O_BOX + "HardwareLabel") as Label
@onready var _ollama_url_label: Label = (
	get_node(O_BOX + "OllamaUrlRow/OllamaUrlLbl") as Label
)
@onready var _ollama_url_edit: LineEdit = (
	get_node(O_BOX + "OllamaUrlRow/OllamaUrlEdit") as LineEdit
)
@onready var _save_ollama_url_btn: Button = (
	get_node(O_BOX + "OllamaUrlRow/SaveOllamaUrlBtn") as Button
)
@onready var _reset_ollama_url_btn: Button = (
	get_node(O_BOX + "OllamaUrlRow/ResetOllamaUrlBtn") as Button
)
@onready var _ollama_url_status_label: Label = (
	get_node(O_BOX + "OllamaUrlStatusLabel") as Label
)
@onready var _daemon_status_label: Label = (
	get_node(O_BOX + "DaemonRow/DaemonStatusLabel") as Label
)
@onready var _refresh_btn: Button = get_node(O_BOX + "DaemonRow/RefreshBtn") as Button
@onready var _launch_serve_btn: Button = get_node(O_BOX + "DaemonRow/LaunchServeBtn") as Button
@onready var _copy_install_btn: Button = get_node(O_BOX + "DaemonRow/CopyInstallBtn") as Button
@onready var _installed_label: Label = get_node(O_BOX + "InstalledRow/InstalledLbl") as Label
@onready var _installed_option: OptionButton = (
	get_node(O_BOX + "InstalledRow/InstalledOption") as OptionButton
)
@onready var _use_installed_btn: Button = get_node(O_BOX + "InstalledRow/UseInstalledBtn") as Button
@onready var _evict_vram_btn: Button = get_node(O_BOX + "InstalledRow/EvictVramBtn") as Button
@onready var _ollama_think_check: CheckBox = (
	get_node(O_BOX + "OllamaThinkCheck") as CheckBox
)
@onready var _ollama_ctx_label: Label = get_node(O_BOX + "ContextRow/ContextLbl") as Label
@onready var _ollama_ctx_option: OptionButton = (
	get_node(O_BOX + "ContextRow/ContextPresetOption") as OptionButton
)
@onready var _ollama_ctx_spin: SpinBox = get_node(O_BOX + "ContextRow/ContextSpin") as SpinBox
@onready var _custom_pull_edit: LineEdit = (
	get_node(O_BOX + "CustomPullRow/CustomPullEdit") as LineEdit
)
@onready var _custom_pull_btn: Button = get_node(O_BOX + "CustomPullRow/CustomPullBtn") as Button
@onready var _cancel_pull_btn: Button = get_node(O_BOX + "CustomPullRow/CancelPullBtn") as Button
@onready var _pull_progress_bar: ProgressBar = (
	get_node(O_BOX + "PullProgressRow/PullProgressBar") as ProgressBar
)
@onready var _pull_status_label: Label = (
	get_node(O_BOX + "PullProgressRow/PullStatusLabel") as Label
)
@onready var _catalog_header_label: Label = get_node(O_BOX + "CatalogHeader") as Label
@onready var _catalog_vbox: VBoxContainer = get_node(O_BOX + "CatalogVBox") as VBoxContainer
@onready var _cloud_tabs: TabContainer = $MainScroll/MainVBox/SplitRow/CloudTabs
@onready var _gemini_header_label: Label = get_node(G_BOX + "GeminiHeader") as Label
@onready var _api_key_label: Label = get_node(G_BOX + "ApiKeyLabel") as Label
@onready var _api_key_edit: LineEdit = get_node(G_BOX + "ApiKeyRow/ApiKeyEdit") as LineEdit
@onready var _show_key_btn: Button = get_node(G_BOX + "ApiKeyRow/ShowKeyBtn") as Button
@onready var _save_key_btn: Button = get_node(G_BOX + "ApiKeyRow/SaveKeyBtn") as Button
@onready var _preset_label: Label = get_node(G_BOX + "PresetLabel") as Label
@onready var _preset_option: OptionButton = (
	get_node(G_BOX + "PresetRow/PresetOption") as OptionButton
)
@onready var _fetch_models_btn: Button = (
	get_node(G_BOX + "PresetRow/FetchModelsBtn") as Button
)
@onready var _custom_model_label: Label = get_node(G_BOX + "CustomModelLabel") as Label
@onready var _custom_model_edit: LineEdit = (
	get_node(G_BOX + "CustomModelRow/CustomModelEdit") as LineEdit
)
@onready var _apply_custom_model_btn: Button = (
	get_node(G_BOX + "CustomModelRow/ApplyCustomModelBtn") as Button
)
@onready var _test_gemini_btn: Button = get_node(G_BOX + "TestRow/TestGeminiBtn") as Button
@onready var _test_status_label: Label = get_node(G_BOX + "TestRow/TestStatusLabel") as Label
@onready var _gemini_note_label: Label = get_node(G_BOX + "GeminiNoteLabel") as Label
@onready var _claude_vbox: VBoxContainer = (
	$MainScroll/MainVBox/SplitRow/CloudTabs/Claude/ClaudeVBox
)
@onready var _openai_vbox: VBoxContainer = (
	$"MainScroll/MainVBox/SplitRow/CloudTabs/OpenAI GPT/OpenAIVBox"
)
@onready var _custom_vbox: VBoxContainer = (
	$"MainScroll/MainVBox/SplitRow/CloudTabs/Custom API/CustomVBox"
)


## Initializes UI controls, populates hardware readout and catalogs, and disables process loops.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_offline_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("offline"))
	_ollama_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("ollama"))
	_gemini_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("gemini"))
	_claude_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("claude"))
	_openai_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("openai"))
	_custom_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("custom"))
	_refresh_btn.pressed.connect(_on_refresh_pressed)
	_save_ollama_url_btn.pressed.connect(_on_save_ollama_url_pressed)
	FormSubmitHelperCls.bind_submit(
		_ollama_url_edit, _on_save_ollama_url_pressed, _save_ollama_url_btn
	)
	_reset_ollama_url_btn.pressed.connect(_on_reset_ollama_url_pressed)
	_launch_serve_btn.pressed.connect(_on_launch_serve_pressed)
	_copy_install_btn.pressed.connect(_on_copy_install_pressed)
	_use_installed_btn.pressed.connect(_on_use_installed_pressed)
	_installed_option.item_selected.connect(_on_installed_option_selected)
	_evict_vram_btn.pressed.connect(_on_evict_vram_pressed)
	_ollama_think_check.toggled.connect(_on_ollama_think_toggled)
	_custom_pull_btn.pressed.connect(_on_custom_pull_pressed)
	FormSubmitHelperCls.bind_submit(
		_custom_pull_edit, _on_custom_pull_pressed, _custom_pull_btn, true
	)
	_cancel_pull_btn.pressed.connect(_on_cancel_pull_pressed)
	_show_key_btn.toggled.connect(_on_show_key_toggled)
	_save_key_btn.pressed.connect(_on_save_key_pressed)
	FormSubmitHelperCls.bind_submit(_api_key_edit, _on_save_key_pressed, _save_key_btn)
	_preset_option.item_selected.connect(_on_preset_selected)
	ThemeBuilder.bind_option_tooltip(_installed_option)
	ThemeBuilder.bind_option_tooltip(_preset_option)
	_fetch_models_btn.pressed.connect(_on_fetch_models_pressed)
	_apply_custom_model_btn.pressed.connect(_on_apply_custom_model_pressed)
	FormSubmitHelperCls.bind_submit(
		_custom_model_edit, _on_apply_custom_model_pressed, _apply_custom_model_btn, true
	)
	_test_gemini_btn.pressed.connect(_on_test_gemini_pressed)
	_export_dir_edit.text_submitted.connect(_on_export_dir_submitted)
	_browse_export_dir_btn.pressed.connect(_on_browse_export_dir_pressed)
	_reset_export_dir_btn.pressed.connect(_on_reset_export_dir_pressed)
	_export_dir_dialog.dir_selected.connect(_on_export_dir_selected)
	_ui_scale_option.item_selected.connect(_on_ui_scale_selected)
	ThemeBuilder.bind_option_tooltip(_ui_scale_option)
	_editor_font_spin.value_changed.connect(_on_editor_font_size_changed)
	_glass_mode_check.toggled.connect(_on_glass_mode_toggled)
	_auto_update_check.toggled.connect(_on_auto_update_toggled)
	_about_help_btn.pressed.connect(_on_about_help_pressed)
	_max_output_spin.value_changed.connect(_on_max_output_tokens_changed)
	_custom_temp_check.toggled.connect(_on_custom_temp_toggled)
	_temp_spin.value_changed.connect(_on_temperature_changed)
	_reset_gen_btn.pressed.connect(_on_reset_generation_defaults_pressed)
	_ollama_ctx_option.item_selected.connect(_on_ollama_ctx_preset_selected)
	ThemeBuilder.bind_option_tooltip(_ollama_ctx_option)
	_ollama_ctx_spin.value_changed.connect(_on_ollama_ctx_spin_changed)

	_build_cloud_tab(
		"claude",
		_claude_vbox,
		"claude_hdr",
		"sk-ant-...",
		ClaudeClientCls.PRESET_MODELS,
		"e.g. claude-sonnet-4-6",
		false
	)
	_build_cloud_tab(
		"openai",
		_openai_vbox,
		"openai_hdr",
		"sk-...",
		OpenAIClientCls.OPENAI_PRESET_MODELS,
		"e.g. gpt-5.2",
		false
	)
	var no_presets: Array[String] = []
	_build_cloud_tab(
		"custom",
		_custom_vbox,
		"custom_api_hdr",
		"sk-... (optional on localhost)",
		no_presets,
		"e.g. deepseek-chat or anthropic/claude-sonnet-4",
		true
	)

	Events.ollama_status_changed.connect(_on_ollama_status_changed)
	Events.models_loaded.connect(_on_models_loaded)
	Events.model_pull_progress.connect(_on_model_pull_progress)
	Events.model_pull_finished.connect(_on_model_pull_finished)
	Events.provider_changed.connect(_on_provider_changed)
	Events.gemini_test_completed.connect(_on_gemini_test_completed)
	Events.gemini_models_fetched.connect(_on_gemini_models_fetched)
	Events.provider_models_fetched.connect(_on_provider_models_fetched)
	Events.provider_test_completed.connect(_on_provider_test_completed)
	Events.language_changed.connect(_on_language_changed)
	Events.ui_scale_changed.connect(_on_ui_scale_changed)
	Events.glass_mode_changed.connect(_on_glass_mode_changed)
	Events.auto_update_setting_changed.connect(_on_auto_update_setting_changed)
	visibility_changed.connect(_on_visibility_changed)
	_main_scroll.resized.connect(_update_split_row_layout)
	AIBackend.ollama.hardware_info_ready.connect(_on_hardware_info_ready)

	_launch_probe_timer = Timer.new()
	_launch_probe_timer.wait_time = LAUNCH_PROBE_INTERVAL_SEC
	_launch_probe_timer.one_shot = true
	_launch_probe_timer.timeout.connect(_on_launch_probe_timeout)
	add_child(_launch_probe_timer)

	_export_dir_edit.text = DataStore.md_export_dir
	_ollama_think_check.set_pressed_no_signal(DataStore.ollama_think)
	_gemini_key_placeholder = _api_key_edit.placeholder_text
	_populate_ui_scale_presets()
	_sync_display_scale_ui()
	_populate_ollama_ctx_presets()
	_sync_generation_controls_ui()
	_apply_localization()
	if AIBackend.ollama.has_hardware_info():
		_hardware_snapshot = AIBackend.ollama.get_cached_hardware_snapshot()
	_render_hardware_readout()
	_populate_gemini_presets()
	_sync_ollama_url_ui()
	_sync_cloud_tab_values()
	_sync_provider_ui()
	_installed_models = AIBackend.ollama.get_installed_models()
	if AIBackend.ollama.is_connected_to_daemon():
		_daemon_state = 1
		_refresh_daemon_status_label()
		_daemon_status_label.modulate = COLOR_OK
	_rebuild_narrative_catalog()
	_refresh_installed_dropdown()
	_sync_ollama_pull_controls()
	call_deferred(&"_update_split_row_layout")
	call_deferred(&"_on_visibility_changed")


## Switches SplitRow between vertical stacking on narrow widths and 0.56/0.44 side-by-side split.
func _update_split_row_layout() -> void:
	if _main_scroll == null or _split_row == null:
		return
	var avail_w: float = _main_scroll.size.x
	if avail_w <= 0.0:
		return
	var should_stack: bool = avail_w < SPLIT_ROW_TWO_COL_MIN_WIDTH
	if _split_row.vertical != should_stack:
		_split_row.vertical = should_stack
	if not should_stack:
		if _ollama_panel != null:
			_ollama_panel.size_flags_stretch_ratio = OLLAMA_PANEL_STRETCH_RATIO
		if _cloud_tabs != null:
			_cloud_tabs.size_flags_stretch_ratio = CLOUD_TABS_STRETCH_RATIO


## Returns the OS-appropriate Ollama install command or download URL for `os_name`.
static func get_ollama_install_command(os_name: String = "") -> String:
	var target_os: String = OS.get_name() if os_name.is_empty() else os_name
	match target_os:
		"Linux":
			return OLLAMA_INSTALL_CMD_LINUX
		"macOS":
			return OLLAMA_INSTALL_CMD_MACOS
		"Windows":
			return OLLAMA_INSTALL_CMD_WINDOWS
		_:
			return OLLAMA_DOWNLOAD_URL


## Disconnects global [Events] signals on exit tree.
func _exit_tree() -> void:
	_stop_launch_probe_retries()
	if Events.ollama_status_changed.is_connected(_on_ollama_status_changed):
		Events.ollama_status_changed.disconnect(_on_ollama_status_changed)
	if Events.models_loaded.is_connected(_on_models_loaded):
		Events.models_loaded.disconnect(_on_models_loaded)
	if Events.model_pull_progress.is_connected(_on_model_pull_progress):
		Events.model_pull_progress.disconnect(_on_model_pull_progress)
	if Events.model_pull_finished.is_connected(_on_model_pull_finished):
		Events.model_pull_finished.disconnect(_on_model_pull_finished)
	if Events.provider_changed.is_connected(_on_provider_changed):
		Events.provider_changed.disconnect(_on_provider_changed)
	if Events.gemini_test_completed.is_connected(_on_gemini_test_completed):
		Events.gemini_test_completed.disconnect(_on_gemini_test_completed)
	if Events.gemini_models_fetched.is_connected(_on_gemini_models_fetched):
		Events.gemini_models_fetched.disconnect(_on_gemini_models_fetched)
	if Events.provider_models_fetched.is_connected(_on_provider_models_fetched):
		Events.provider_models_fetched.disconnect(_on_provider_models_fetched)
	if Events.provider_test_completed.is_connected(_on_provider_test_completed):
		Events.provider_test_completed.disconnect(_on_provider_test_completed)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	if Events.ui_scale_changed.is_connected(_on_ui_scale_changed):
		Events.ui_scale_changed.disconnect(_on_ui_scale_changed)
	if Events.glass_mode_changed.is_connected(_on_glass_mode_changed):
		Events.glass_mode_changed.disconnect(_on_glass_mode_changed)
	if Events.auto_update_setting_changed.is_connected(_on_auto_update_setting_changed):
		Events.auto_update_setting_changed.disconnect(_on_auto_update_setting_changed)
	if AIBackend.ollama.hardware_info_ready.is_connected(_on_hardware_info_ready):
		AIBackend.ollama.hardware_info_ready.disconnect(_on_hardware_info_ready)


## Verifies required scene node references.
func _verify_invariants() -> void:
	assert(_main_scroll != null)
	assert(_split_row != null)
	assert(_ollama_panel != null)
	assert(_offline_mode_btn != null)
	assert(_ollama_mode_btn != null)
	assert(_gemini_mode_btn != null)
	assert(_claude_mode_btn != null)
	assert(_openai_mode_btn != null)
	assert(_custom_mode_btn != null)
	assert(_hardware_label != null)
	assert(_ollama_url_label != null)
	assert(_ollama_url_edit != null)
	assert(_save_ollama_url_btn != null)
	assert(_reset_ollama_url_btn != null)
	assert(_ollama_url_status_label != null)
	assert(_daemon_status_label != null)
	assert(_installed_option != null)
	assert(_catalog_vbox != null)
	assert(_cloud_tabs != null)
	assert(_api_key_edit != null)
	assert(_preset_option != null)
	assert(_fetch_models_btn != null)
	assert(_claude_vbox != null)
	assert(_openai_vbox != null)
	assert(_custom_vbox != null)
	assert(_export_dir_edit != null)
	assert(_export_dir_dialog != null)
	assert(_ui_scale_option != null)
	assert(_editor_font_spin != null)
	assert(_glass_mode_check != null)
	assert(_app_version_label != null)
	assert(_auto_update_check != null)
	assert(_about_help_btn != null)
	assert(_max_output_spin != null)
	assert(_custom_temp_check != null)
	assert(_temp_spin != null)
	assert(_reset_gen_btn != null)
	assert(_ollama_ctx_option != null)
	assert(_ollama_ctx_spin != null)


## Builds standardized cloud provider controls inside a TabContainer VBox.
func _build_cloud_tab(
	provider_id: String,
	parent_vbox: VBoxContainer,
	header_key: String,
	key_placeholder: String,
	preset_models: Array[String],
	model_placeholder: String,
	include_url_bar: bool
) -> void:
	var header_lbl: Label = Label.new()
	parent_vbox.add_child(header_lbl)

	var refs: Dictionary = {"header_key": header_key, "header_lbl": header_lbl}
	if include_url_bar:
		var url_lbl: Label = Label.new()
		url_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parent_vbox.add_child(url_lbl)
		var url_edit: LineEdit = LineEdit.new()
		url_edit.placeholder_text = "https://openrouter.ai/api/v1"
		url_edit.text_submitted.connect(_on_custom_url_submitted)
		url_edit.focus_exited.connect(_on_custom_url_focus_exited)
		parent_vbox.add_child(url_edit)
		var preset_lbl: Label = Label.new()
		preset_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parent_vbox.add_child(preset_lbl)
		var preset_flow: HFlowContainer = HFlowContainer.new()
		preset_flow.add_theme_constant_override(&"h_separation", 6)
		preset_flow.add_theme_constant_override(&"v_separation", 4)
		for entry: Dictionary in OpenAIClientCls.CUSTOM_URL_PRESETS:
			var p_name: String = str(entry.get("name", ""))
			var p_url: String = str(entry.get("url", ""))
			var p_btn: Button = Button.new()
			p_btn.text = p_name
			p_btn.pressed.connect(_on_custom_url_preset_pressed.bind(p_name, p_url))
			preset_flow.add_child(p_btn)
		parent_vbox.add_child(preset_flow)
		refs["url_lbl"] = url_lbl
		refs["url_edit"] = url_edit
		refs["url_presets_lbl"] = preset_lbl

	var key_lbl: Label = Label.new()
	key_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent_vbox.add_child(key_lbl)
	var key_row: HFlowContainer = HFlowContainer.new()
	key_row.add_theme_constant_override(&"h_separation", 6)
	key_row.add_theme_constant_override(&"v_separation", 4)
	var key_edit: LineEdit = LineEdit.new()
	key_edit.custom_minimum_size = Vector2(160, 0)
	key_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key_edit.placeholder_text = key_placeholder
	key_edit.secret = true
	var show_btn: Button = Button.new()
	show_btn.toggle_mode = true
	show_btn.toggled.connect(_on_cloud_show_key_toggled.bind(provider_id))
	var save_btn: Button = Button.new()
	save_btn.pressed.connect(_on_cloud_save_key_pressed.bind(provider_id))
	FormSubmitHelperCls.bind_submit(
		key_edit, _on_cloud_save_key_pressed.bind(provider_id), save_btn
	)
	key_row.add_child(key_edit)
	key_row.add_child(show_btn)
	key_row.add_child(save_btn)
	parent_vbox.add_child(key_row)

	var mp_lbl: Label = Label.new()
	parent_vbox.add_child(mp_lbl)
	var preset_row: HFlowContainer = HFlowContainer.new()
	preset_row.add_theme_constant_override(&"h_separation", 6)
	preset_row.add_theme_constant_override(&"v_separation", 4)
	var mp_opt: OptionButton = OptionButton.new()
	mp_opt.custom_minimum_size = Vector2(160, 0)
	mp_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp_opt.clip_text = true
	mp_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mp_opt.fit_to_longest_item = false
	if preset_models.is_empty():
		mp_opt.add_item(Loc.t("custom_models_not_fetched"), 0)
		mp_opt.disabled = true
	else:
		for i: int in range(preset_models.size()):
			mp_opt.add_item(preset_models[i], i)
	mp_opt.item_selected.connect(_on_cloud_preset_selected.bind(provider_id))
	ThemeBuilder.bind_option_tooltip(mp_opt)
	var fetch_btn: Button = Button.new()
	fetch_btn.pressed.connect(_on_cloud_fetch_models_pressed.bind(provider_id))
	preset_row.add_child(mp_opt)
	preset_row.add_child(fetch_btn)
	parent_vbox.add_child(preset_row)
	refs["preset_lbl"] = mp_lbl
	refs["preset_opt"] = mp_opt
	refs["fetch_btn"] = fetch_btn

	var model_lbl: Label = Label.new()
	model_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent_vbox.add_child(model_lbl)
	var model_row: HFlowContainer = HFlowContainer.new()
	model_row.add_theme_constant_override(&"h_separation", 6)
	model_row.add_theme_constant_override(&"v_separation", 4)
	var model_edit: LineEdit = LineEdit.new()
	model_edit.custom_minimum_size = Vector2(160, 0)
	model_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	model_edit.placeholder_text = model_placeholder
	var use_btn: Button = Button.new()
	use_btn.pressed.connect(_on_cloud_apply_model_pressed.bind(provider_id))
	FormSubmitHelperCls.bind_submit(
		model_edit, _on_cloud_apply_model_pressed.bind(provider_id), use_btn, true
	)
	model_row.add_child(model_edit)
	model_row.add_child(use_btn)
	parent_vbox.add_child(model_row)

	var test_row: HFlowContainer = HFlowContainer.new()
	test_row.add_theme_constant_override(&"h_separation", 8)
	test_row.add_theme_constant_override(&"v_separation", 4)
	var test_btn: Button = Button.new()
	test_btn.pressed.connect(_on_cloud_test_pressed.bind(provider_id))
	var status_lbl: Label = Label.new()
	status_lbl.custom_minimum_size = Vector2(140, 0)
	status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	test_row.add_child(test_btn)
	test_row.add_child(status_lbl)
	parent_vbox.add_child(test_row)

	refs["key_lbl"] = key_lbl
	refs["key_edit"] = key_edit
	refs["key_placeholder"] = key_placeholder
	refs["show_btn"] = show_btn
	refs["save_btn"] = save_btn
	refs["model_lbl"] = model_lbl
	refs["model_edit"] = model_edit
	refs["use_btn"] = use_btn
	refs["test_btn"] = test_btn
	refs["status_lbl"] = status_lbl
	_cloud_ui[provider_id] = refs
	_cloud_has_status[provider_id] = false


## Applies localized EN/RU labels for General, Ollama, and all Cloud API panels.
func _apply_localization() -> void:
	_provider_title_label.text = Loc.t("active_provider_hdr")
	_offline_mode_btn.text = Loc.t("offline_mode_btn")
	_ollama_mode_btn.text = Loc.t("ollama_mode_btn")
	_gemini_mode_btn.text = Loc.t("gemini_mode_btn")
	_claude_mode_btn.text = Loc.t("claude_mode_btn")
	_openai_mode_btn.text = Loc.t("openai_mode_btn")
	_custom_mode_btn.text = Loc.t("custom_mode_btn")
	_general_header_label.text = Loc.t("general_export_hdr")
	_export_dir_label.text = Loc.t("md_export_dir_lbl")
	_ui_scale_label.text = Loc.t("ui_scale_lbl")
	_editor_font_label.text = Loc.t("editor_font_size_lbl")
	_glass_mode_check.text = Loc.t("settings_glass_mode")
	_app_version_label.text = Loc.t("about_version_fmt") % UpdateCheckerCls.get_current_version()
	_auto_update_check.text = Loc.t("about_auto_check_chk")
	_about_help_btn.text = Loc.t("about_help_settings_btn")
	_browse_export_dir_btn.text = Loc.t("browse_btn")
	_reset_export_dir_btn.text = Loc.t("reset_downloads_btn")
	_export_dir_dialog.title = Loc.t("export_dir_dialog_title")
	_export_dir_dialog.ok_button_text = Loc.t("select_current_folder")
	_gen_header_label.text = Loc.t("gen_params_hdr")
	_max_output_label.text = Loc.t("gen_max_output_tokens_lbl")
	_max_output_label.tooltip_text = Loc.t("gen_max_output_tokens_tip")
	_max_output_spin.tooltip_text = Loc.t("gen_max_output_tokens_tip")
	_custom_temp_check.text = Loc.t("gen_custom_temp_cb")
	_custom_temp_check.tooltip_text = Loc.t("gen_custom_temp_tip")
	_temp_label.text = Loc.t("gen_temp_lbl")
	_temp_label.tooltip_text = Loc.t("gen_custom_temp_tip")
	_temp_spin.tooltip_text = Loc.t("gen_custom_temp_tip")
	_reset_gen_btn.text = Loc.t("gen_reset_defaults_btn")
	_ollama_ctx_label.text = Loc.t("ollama_num_ctx_lbl")
	_ollama_ctx_label.tooltip_text = Loc.t("ollama_num_ctx_tip")
	_ollama_ctx_spin.tooltip_text = Loc.t("ollama_num_ctx_tip")
	var custom_opt_idx: int = _ollama_ctx_option.item_count - 1
	if custom_opt_idx >= 0 and int(_ollama_ctx_option.get_item_metadata(custom_opt_idx)) == -1:
		_ollama_ctx_option.set_item_text(custom_opt_idx, Loc.t("ollama_ctx_custom_opt"))
	ThemeBuilder.sync_option_tooltip(_ollama_ctx_option)
	ThemeBuilder.sync_option_tooltip(_ui_scale_option)
	_ollama_header_label.text = Loc.t("ollama_hdr")
	_ollama_url_label.text = Loc.t("ollama_url_lbl")
	_save_ollama_url_btn.text = Loc.t("ollama_url_save_btn")
	_reset_ollama_url_btn.text = Loc.t("ollama_url_reset_btn")
	_refresh_btn.text = Loc.t("refresh_btn")
	_launch_serve_btn.text = Loc.t("launch_serve_btn")
	_copy_install_btn.text = Loc.t("copy_install_btn")
	_installed_label.text = Loc.t("installed_lbl")
	_use_installed_btn.text = Loc.t("use_model_btn")
	_evict_vram_btn.text = Loc.t("evict_vram_btn")
	_ollama_think_check.text = Loc.t("ollama_think_chk")
	_ollama_think_check.tooltip_text = Loc.t("ollama_think_tip")
	_custom_pull_edit.placeholder_text = Loc.t("custom_pull_ph")
	_custom_pull_btn.text = Loc.t("pull_tag_btn")
	_cancel_pull_btn.text = Loc.t("cancel_pull_btn")
	_catalog_header_label.text = Loc.t("catalog_hdr")
	_gemini_header_label.text = Loc.t("gemini_hdr")
	_apply_key_source_ui("gemini", _api_key_label, _api_key_edit, _gemini_key_placeholder)
	_show_key_btn.text = Loc.t("hide_btn") if _show_key_btn.button_pressed else Loc.t("show_btn")
	_save_key_btn.text = Loc.t("save_key_btn")
	_preset_label.text = Loc.t("model_preset_lbl")
	_fetch_models_btn.text = Loc.t("fetch_models_btn")
	_custom_model_label.text = Loc.t("custom_model_id_lbl")
	_custom_model_edit.placeholder_text = Loc.t("custom_model_ph")
	_apply_custom_model_btn.text = Loc.t("use_id_btn")
	_test_gemini_btn.text = Loc.t("test_connection_btn")
	_gemini_note_label.text = Loc.t("gemini_tip_lbl")
	if not _has_custom_pull_status:
		ThemeBuilder.configure_clipped_label(_pull_status_label, Loc.t("idle_lbl"))
	if not _has_custom_test_status:
		_test_status_label.text = Loc.t("not_tested_lbl")
	_apply_cloud_tabs_localization()
	_sync_ollama_url_ui()
	_refresh_daemon_status_label()
	_sync_ollama_pull_controls()


## Applies localization text to dynamically built Claude, OpenAI, and Custom API tabs.
func _apply_cloud_tabs_localization() -> void:
	for pid_var: Variant in _cloud_ui.keys():
		var pid: String = str(pid_var)
		var refs: Dictionary = _cloud_ui[pid]
		var header_lbl: Label = refs["header_lbl"] as Label
		header_lbl.text = Loc.t(str(refs.get("header_key", "")))
		_apply_key_source_ui(
			pid,
			refs["key_lbl"] as Label,
			refs["key_edit"] as LineEdit,
			str(refs.get("key_placeholder", ""))
		)
		var show_btn: Button = refs["show_btn"] as Button
		show_btn.text = Loc.t("hide_btn") if show_btn.button_pressed else Loc.t("show_btn")
		(refs["save_btn"] as Button).text = Loc.t("save_key_btn")
		if refs.has("preset_lbl"):
			(refs["preset_lbl"] as Label).text = Loc.t("model_preset_lbl")
		if refs.has("fetch_btn"):
			(refs["fetch_btn"] as Button).text = Loc.t("fetch_models_btn")
		if refs.has("preset_opt"):
			var opt: OptionButton = refs["preset_opt"] as OptionButton
			if opt.disabled and opt.item_count == 1:
				opt.set_item_text(0, Loc.t("custom_models_not_fetched"))
				ThemeBuilder.sync_option_tooltip(opt)
		if refs.has("url_lbl"):
			(refs["url_lbl"] as Label).text = Loc.t("base_url_lbl")
		if refs.has("url_presets_lbl"):
			(refs["url_presets_lbl"] as Label).text = Loc.t("preset_providers_lbl")
		(refs["model_lbl"] as Label).text = Loc.t("custom_model_id_lbl")
		if refs.has("max_tokens_lbl"):
			(refs["max_tokens_lbl"] as Label).text = Loc.t("claude_max_tokens_lbl")
		(refs["use_btn"] as Button).text = Loc.t("use_id_btn")
		(refs["test_btn"] as Button).text = Loc.t("test_connection_btn")
		if not bool(_cloud_has_status.get(pid, false)):
			(refs["status_lbl"] as Label).text = Loc.t("not_tested_lbl")


## Refreshes daemon status label text for cached state on init or language toggle.
func _refresh_daemon_status_label() -> void:
	if _daemon_state == -1:
		_daemon_status_label.text = Loc.t("daemon_checking")
	elif _daemon_state == 1:
		_daemon_status_label.text = Loc.t("daemon_connected")
	elif _daemon_state == 0:
		_daemon_status_label.text = Loc.t("daemon_offline_fmt") % _daemon_error


## Formats OS, RAM, GPU, and tier readout from cached snapshot without synchronous probing.
func _render_hardware_readout() -> void:
	if _hardware_snapshot.is_empty():
		_hardware_label.text = Loc.t("hw_probing_status")
		return
	var os_name: String = str(_hardware_snapshot.get("os_name", OS.get_name()))
	var total_ram: float = float(_hardware_snapshot.get("total_ram_gib", -1.0))
	var avail_ram: float = float(_hardware_snapshot.get("available_ram_gib", -1.0))
	var gpu_var: Variant = _hardware_snapshot.get("gpu")
	var gpu: Dictionary = gpu_var if gpu_var is Dictionary else {}
	var tier: int = int(_hardware_snapshot.get("tier", 2))

	var ram_str: String = (
		Loc.t("ram_total_fmt") % total_ram if total_ram > 0.0 else Loc.t("ram_unknown")
	)
	if avail_ram > 0.0:
		ram_str += Loc.t("ram_free_fmt") % avail_ram

	var gpu_name: String = str(gpu.get("name", Loc.t("unknown_author")))
	var vram_gib: float = float(gpu.get("vram_gib", -1.0))
	var backend: String = str(gpu.get("backend", "cpu"))
	var unified: bool = bool(gpu.get("unified_memory", false))
	var gpu_str: String = gpu_name
	if vram_gib > 0.0:
		var mem_lbl: String = "Unified" if unified else "VRAM"
		gpu_str += " (%.1f GiB %s, %s)" % [vram_gib, mem_lbl, backend.to_upper()]

	_hardware_label.text = Loc.t("hw_readout_fmt") % [os_name, ram_str, gpu_str, tier]
	_copy_install_btn.tooltip_text = get_ollama_install_command()


## Flushes deferred locale rebuilds and triggers lazy async hardware/Ollama probing when visible.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		return
	if _locale_dirty:
		_flush_locale_refresh()
	if _daemon_state == -1:
		if AIBackend.ollama.is_connected_to_daemon():
			_daemon_state = 1
			_refresh_daemon_status_label()
			_daemon_status_label.modulate = COLOR_OK
			_sync_ollama_pull_controls()
		elif not _ollama_probe_requested:
			_ollama_probe_requested = true
			AIBackend.check_ollama_connection()
	if not _hardware_snapshot.is_empty():
		return
	if AIBackend.ollama.has_hardware_info():
		_on_hardware_info_ready(AIBackend.ollama.get_cached_hardware_snapshot())
		return
	if not _hardware_probe_requested:
		_hardware_probe_requested = true
		AIBackend.ollama.probe_hardware_async()


## Updates hardware readout and recommended catalog badges once async probing completes.
func _on_hardware_info_ready(snapshot: Dictionary) -> void:
	_hardware_snapshot = snapshot.duplicate(true)
	_hardware_probe_requested = false
	_render_hardware_readout()
	_rebuild_narrative_catalog()


## Populates Google AI Studio preset model options and API key input.
func _populate_gemini_presets() -> void:
	_preset_option.clear()
	var presets: Array[String] = GeminiClient.PRESET_MODELS
	for i: int in range(presets.size()):
		_preset_option.add_item(presets[i], i)
		if presets[i] == DataStore.gemini_model:
			_preset_option.select(i)
	ThemeBuilder.sync_option_tooltip(_preset_option)
	_custom_model_edit.text = DataStore.gemini_model
	_api_key_edit.text = (
		"" if DataStore.is_api_key_from_env("gemini_api_key") else DataStore.gemini_api_key
	)


## Loads stored keys, URLs, and models into Claude, OpenAI, and Custom API tabs.
func _sync_cloud_tab_values() -> void:
	_sync_single_cloud_tab("claude", DataStore.claude_api_key, DataStore.claude_model)
	_sync_single_cloud_tab("openai", DataStore.openai_api_key, DataStore.openai_model)
	_sync_single_cloud_tab("custom", DataStore.custom_api_key, DataStore.custom_model)
	var custom_refs: Dictionary = _cloud_ui["custom"]
	if custom_refs.has("url_edit"):
		(custom_refs["url_edit"] as LineEdit).text = DataStore.custom_base_url


## Populates one dynamic cloud tab's API key, preset dropdown, and model input.
func _sync_single_cloud_tab(provider_id: String, api_key: String, model_name: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	var prop_name: String = ApiKeyStoreCls.prop_for_provider(provider_id)
	(refs["key_edit"] as LineEdit).text = (
		"" if DataStore.is_api_key_from_env(prop_name) else api_key
	)
	(refs["model_edit"] as LineEdit).text = model_name
	if refs.has("preset_opt"):
		var opt: OptionButton = refs["preset_opt"] as OptionButton
		if not opt.disabled:
			for i: int in range(opt.item_count):
				if opt.get_item_text(i) == model_name:
					opt.select(i)
					break
		ThemeBuilder.sync_option_tooltip(opt)


## Syncs active provider toggle buttons, cloud tab selection, and header readout.
func _sync_provider_ui() -> void:
	var active: String = DataStore.provider
	_offline_mode_btn.set_pressed_no_signal(active == "offline")
	_ollama_mode_btn.set_pressed_no_signal(active == "ollama")
	_gemini_mode_btn.set_pressed_no_signal(active == "gemini")
	_claude_mode_btn.set_pressed_no_signal(active == "claude")
	_openai_mode_btn.set_pressed_no_signal(active == "openai")
	_custom_mode_btn.set_pressed_no_signal(active == "custom")

	if active == "offline":
		_active_model_label.text = Loc.t("active_provider_offline")
		return

	var provider_label: String = Loc.t("provider_ollama_name")
	match active:
		"gemini":
			provider_label = Loc.t("provider_gemini_name")
		"claude":
			provider_label = Loc.t("provider_claude_name")
		"openai":
			provider_label = Loc.t("provider_openai_name")
		"custom":
			provider_label = Loc.t("provider_custom_name")

	_active_model_label.text = Loc.t("active_provider_fmt") % [
		provider_label,
		DataStore.get_active_model()
	]


## Rebuilds the tiered narrative model catalog cards from `OllamaClient.NARRATIVE_CATALOG`.
func _rebuild_narrative_catalog() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_catalog_vbox)
	for child: Node in _catalog_vbox.get_children():
		child.queue_free()

	var hw_tier: int = int(_hardware_snapshot.get("tier", 2))
	if _hardware_snapshot.is_empty() and AIBackend.ollama.has_hardware_info():
		hw_tier = AIBackend.ollama.get_hardware_tier()
	for entry: Dictionary in OllamaClient.NARRATIVE_CATALOG:
		var model_name: String = str(entry.get("name", ""))
		var tier: int = int(entry.get("tier", 2))
		var is_installed: bool = OllamaClient.has_installed_model(model_name, _installed_models)

		var card: PanelContainer = PanelContainer.new()
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 8)
		card.add_child(row)

		var info_box: VBoxContainer = VBoxContainer.new()
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_box)

		var rec_tag: String = Loc.t("recommended_tag") if tier == hw_tier else ""
		var inst_tag: String = Loc.t("installed_tag") if is_installed else ""
		var title_lbl: Label = Label.new()
		title_lbl.text = "%s — %s (%s, %s)%s%s" % [
			Loc.t("tier_label_fmt") % tier,
			model_name,
			str(entry.get("tag", "")),
			str(entry.get("ram", "")),
			rec_tag,
			inst_tag
		]
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if is_installed:
			title_lbl.modulate = COLOR_OK
		info_box.add_child(title_lbl)

		var desc_lbl: Label = Label.new()
		desc_lbl.text = str(entry.get("desc", ""))
		desc_lbl.modulate = Color(0.72, 0.76, 0.82, 1.0)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_box.add_child(desc_lbl)

		var action_btn: Button = Button.new()
		if is_installed:
			action_btn.text = Loc.t("use_btn")
			action_btn.pressed.connect(_on_select_ollama_model.bind(model_name))
		else:
			action_btn.text = Loc.t("pull_btn")
			action_btn.set_meta(&"is_pull_btn", true)
			action_btn.disabled = (_daemon_state != 1)
			action_btn.tooltip_text = (
				"" if _daemon_state == 1 else Loc.t("pull_disabled_offline_tip")
			)
			action_btn.pressed.connect(_on_pull_catalog_model.bind(model_name))
		FocusLifecycleCls.tag_list_control(action_btn, model_name, "action")
		row.add_child(action_btn)
		_catalog_vbox.add_child(card)
	FocusLifecycleCls.restore_list_focus(_catalog_vbox, focus_state, _refresh_btn)


## Refreshes installed Ollama model dropdown from `_installed_models`.
func _refresh_installed_dropdown() -> void:
	_installed_option.clear()
	if _installed_models.is_empty():
		_installed_option.add_item(Loc.t("no_installed_models"), 0)
		_installed_option.set_item_metadata(0, "")
		FocusLifecycleCls.set_button_async_busy(
			_installed_option, true, [_refresh_btn, _custom_pull_edit, _evict_vram_btn], false
		)
		FocusLifecycleCls.set_button_async_busy(
			_use_installed_btn, true, [_refresh_btn, _custom_pull_edit, _evict_vram_btn], false
		)
		ThemeBuilder.sync_option_tooltip(_installed_option)
		return
	var matched_idx: int = -1
	for i: int in range(_installed_models.size()):
		if OllamaClient.model_tags_match(_installed_models[i], DataStore.ollama_model):
			matched_idx = i
			break
	FocusLifecycleCls.set_button_async_busy(_installed_option, false, [], false)
	if matched_idx >= 0:
		for i: int in range(_installed_models.size()):
			var tag: String = _installed_models[i]
			_installed_option.add_item(tag, i)
			_installed_option.set_item_metadata(i, tag)
		_installed_option.select(matched_idx)
		FocusLifecycleCls.set_button_async_busy(_use_installed_btn, false, [], false)
	else:
		var missing_name: String = DataStore.ollama_model.strip_edges()
		if missing_name.is_empty():
			missing_name = "—"
		_installed_option.add_item(Loc.t("active_model_missing_fmt") % missing_name, 0)
		_installed_option.set_item_metadata(0, "")
		for i: int in range(_installed_models.size()):
			var tag: String = _installed_models[i]
			_installed_option.add_item(tag, i + 1)
			_installed_option.set_item_metadata(i + 1, tag)
		_installed_option.select(0)
		FocusLifecycleCls.set_button_async_busy(
			_use_installed_btn, true, [_installed_option, _refresh_btn, _custom_pull_edit], false
		)
	ThemeBuilder.sync_option_tooltip(_installed_option)


## Switches active AI provider and selects the corresponding cloud settings tab.
func _on_provider_btn_pressed(provider_id: String) -> void:
	AIBackend.set_active_provider(provider_id)
	match provider_id:
		"gemini":
			_cloud_tabs.current_tab = CLOUD_TAB_GEMINI
		"claude":
			_cloud_tabs.current_tab = CLOUD_TAB_CLAUDE
		"openai":
			_cloud_tabs.current_tab = CLOUD_TAB_OPENAI
		"custom":
			_cloud_tabs.current_tab = CLOUD_TAB_CUSTOM
	_sync_provider_ui()


## Probes Ollama daemon status and refreshes installed models and hardware readout.
func _on_refresh_pressed() -> void:
	_stop_launch_probe_retries()
	_daemon_state = 2
	_daemon_status_label.text = Loc.t("daemon_probing")
	_sync_ollama_pull_controls()
	AIBackend.check_ollama_connection()
	AIBackend.ollama.probe_hardware_async(true)


## Syncs Ollama Server URL input, local serve button visibility, and endpoint status hint.
func _sync_ollama_url_ui() -> void:
	var eff_url: String = DataStore.get_effective_ollama_base_url()
	_ollama_url_edit.text = eff_url
	_ollama_url_edit.placeholder_text = DataStore.OLLAMA_BASE_URL_DEFAULT
	var ep: Dictionary = OllamaClient.parse_endpoint_url(eff_url)
	var valid: bool = bool(ep.get("valid", false))
	var is_local: bool = valid and bool(ep.get("is_loopback", false))
	_launch_serve_btn.visible = is_local
	if not valid:
		_set_ollama_url_status(str(ep.get("error", "Invalid Ollama server URL.")), false)
	elif not is_local:
		_set_ollama_url_status(Loc.t("ollama_url_remote_hint"), true)
	elif DataStore.is_ollama_url_from_env():
		_set_ollama_url_status(Loc.t("ollama_url_env_hint_fmt") % eff_url, true)
	else:
		_ollama_url_status_label.visible = false
		_ollama_url_status_label.text = ""


## Updates the inline Ollama Server URL status/validation label.
func _set_ollama_url_status(msg: String, is_ok: bool) -> void:
	_ollama_url_status_label.text = msg
	_ollama_url_status_label.modulate = COLOR_OK if is_ok else COLOR_ERR
	_ollama_url_status_label.visible = not msg.strip_edges().is_empty()


## Validates and persists the Ollama Server URL, then refreshes daemon connectivity.
func _on_save_ollama_url_pressed() -> void:
	var raw_url: String = _ollama_url_edit.text.strip_edges()
	if raw_url.is_empty():
		_on_reset_ollama_url_pressed()
		return
	var ep: Dictionary = OllamaClient.parse_endpoint_url(raw_url)
	if not bool(ep.get("valid", false)):
		_set_ollama_url_status(str(ep.get("error", "Invalid Ollama server URL.")), false)
		return
	var normalized: String = str(ep.get("normalized_url", raw_url))
	DataStore.ollama_base_url = normalized
	DataStore.save_settings()
	_sync_ollama_url_ui()
	if bool(ep.get("is_loopback", false)):
		_set_ollama_url_status(Loc.t("ollama_url_saved_fmt") % normalized, true)
	_stop_launch_probe_retries()
	_daemon_state = 2
	_daemon_status_label.text = Loc.t("daemon_probing")
	_sync_ollama_pull_controls()
	AIBackend.ollama.check_connection_and_fetch_models(true)


## Clears explicit Ollama Server URL override (reverting to OLLAMA_HOST or default) and refreshes.
func _on_reset_ollama_url_pressed() -> void:
	DataStore.ollama_base_url = ""
	DataStore.save_settings()
	_sync_ollama_url_ui()
	var eff_url: String = DataStore.get_effective_ollama_base_url()
	if OllamaClient.parse_endpoint_url(eff_url).get("is_loopback", false):
		_set_ollama_url_status(Loc.t("ollama_url_reset_fmt") % eff_url, true)
	_stop_launch_probe_retries()
	_daemon_state = 2
	_daemon_status_label.text = Loc.t("daemon_probing")
	_sync_ollama_pull_controls()
	AIBackend.ollama.check_connection_and_fetch_models(true)


## Stops any pending post-launch Ollama connectivity probe retries.
func _stop_launch_probe_retries() -> void:
	_launch_probe_retries_left = 0
	if _launch_probe_timer != null:
		_launch_probe_timer.stop()


## Triggers a forced Ollama `/api/tags` probe for each post-launch retry tick.
func _on_launch_probe_timeout() -> void:
	if _launch_probe_retries_left <= 0:
		return
	_launch_probe_retries_left -= 1
	_daemon_state = 2
	_daemon_status_label.text = Loc.t("daemon_probing")
	_sync_ollama_pull_controls()
	AIBackend.ollama.check_connection_and_fetch_models(true)


## Launches `ollama serve` locally and schedules bounded connectivity re-probes.
func _on_launch_serve_pressed() -> void:
	_stop_launch_probe_retries()
	var pid: int = AIBackend.ollama.launch_ollama_serve()
	if pid > 0:
		_daemon_state = 2
		_daemon_status_label.text = Loc.t("launched_serve_fmt") % pid
		_daemon_status_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
		_sync_ollama_pull_controls()
		_launch_probe_retries_left = LAUNCH_PROBE_MAX_ATTEMPTS
		if _launch_probe_timer != null and _launch_probe_timer.is_inside_tree():
			_launch_probe_timer.start(LAUNCH_PROBE_INTERVAL_SEC)
	else:
		_daemon_state = 0
		_daemon_error = Loc.t("launch_serve_err")
		_daemon_status_label.text = _daemon_error
		_daemon_status_label.modulate = COLOR_ERR
		_sync_ollama_pull_controls()


## Copies the OS-appropriate Ollama install command or download link to clipboard.
func _on_copy_install_pressed() -> void:
	var cmd: String = get_ollama_install_command()
	_daemon_state = 2
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(cmd)
	_daemon_status_label.text = Loc.t("copied_cmd_fmt") % cmd


## Enables Use Selected button only when an actual installed model tag is highlighted.
func _on_installed_option_selected(index: int) -> void:
	if index < 0 or index >= _installed_option.item_count:
		FocusLifecycleCls.set_button_async_busy(
			_use_installed_btn, true, [_installed_option, _refresh_btn, _custom_pull_edit], false
		)
		return
	var tag: String = str(_installed_option.get_item_metadata(index)).strip_edges()
	FocusLifecycleCls.set_button_async_busy(
		_use_installed_btn, tag.is_empty(), [_installed_option, _refresh_btn, _custom_pull_edit],
		false
	)


## Activates the selected installed Ollama model.
func _on_use_installed_pressed() -> void:
	if _installed_option.disabled or _installed_option.selected < 0:
		return
	var tag: String = str(
		_installed_option.get_item_metadata(_installed_option.selected)
	).strip_edges()
	if tag.is_empty():
		return
	_on_select_ollama_model(tag)


## Selects an Ollama model and switches provider to Ollama if needed.
func _on_select_ollama_model(model_tag: String) -> void:
	DataStore.ollama_model = model_tag
	DataStore.set_provider("ollama")
	_sync_provider_ui()


## Immediately evicts the active Ollama model from GPU VRAM (`keep_alive: 0`).
func _on_evict_vram_pressed() -> void:
	AIBackend.evict_ollama_vram()
	_has_custom_pull_status = true
	ThemeBuilder.configure_clipped_label(_pull_status_label, Loc.t("vram_evicted_msg"))


## Persists Ollama thinking preference when the user toggles the checkbox.
func _on_ollama_think_toggled(pressed: bool) -> void:
	DataStore.ollama_think = pressed
	DataStore.save_settings()


## Starts pulling a custom Ollama model tag entered by the user.
func _on_custom_pull_pressed() -> void:
	var tag: String = _custom_pull_edit.text.strip_edges()
	if tag.is_empty():
		_has_custom_pull_status = true
		ThemeBuilder.configure_clipped_label(_pull_status_label, Loc.t("enter_model_tag_hint"))
		return
	_start_pull_ui(tag)


## Starts pulling a recommended catalog model tag.
func _on_pull_catalog_model(model_tag: String) -> void:
	_start_pull_ui(model_tag)


## Enables or disables Ollama pull controls based on whether the daemon is online.
func _sync_ollama_pull_controls() -> void:
	var daemon_online: bool = (_daemon_state == 1)
	var offline_tip: String = "" if daemon_online else Loc.t("pull_disabled_offline_tip")
	_custom_pull_btn.disabled = not daemon_online
	_custom_pull_btn.tooltip_text = offline_tip
	for card: Node in _catalog_vbox.get_children():
		for btn_node: Node in card.find_children("*", "Button", true, false):
			if btn_node is Button:
				var btn: Button = btn_node as Button
				if bool(btn.get_meta(&"is_pull_btn", false)):
					btn.disabled = not daemon_online
					btn.tooltip_text = offline_tip


## Initializes progress UI and triggers `AIBackend.pull_ollama_model`.
func _start_pull_ui(model_tag: String) -> void:
	if _daemon_state != 1:
		_has_custom_pull_status = true
		ThemeBuilder.configure_clipped_label(
			_pull_status_label, Loc.t("pull_disabled_offline_tip")
		)
		_sync_ollama_pull_controls()
		return
	_pull_progress_bar.value = 0.0
	_has_custom_pull_status = true
	ThemeBuilder.configure_clipped_label(_pull_status_label, Loc.t("pulling_fmt") % model_tag)
	FocusLifecycleCls.set_button_async_busy(_cancel_pull_btn, false, [], false)
	AIBackend.pull_ollama_model(model_tag)


## Cancels an active Ollama pull stream.
func _on_cancel_pull_pressed() -> void:
	AIBackend.cancel_ollama_pull()
	FocusLifecycleCls.set_button_async_busy(
		_cancel_pull_btn, true, [_custom_pull_btn, _custom_pull_edit, _refresh_btn], false
	)
	_has_custom_pull_status = true
	ThemeBuilder.configure_clipped_label(_pull_status_label, Loc.t("pull_cancelled"))


## Toggles Gemini API key secret masking.
func _on_show_key_toggled(pressed: bool) -> void:
	_api_key_edit.secret = not pressed
	_show_key_btn.text = Loc.t("hide_btn") if pressed else Loc.t("show_btn")


## Saves Gemini API key to encrypted `user://secrets.cfg` (without persisting env-var secrets).
func _on_save_key_pressed() -> void:
	DataStore.save_api_key("gemini_api_key", _api_key_edit.text.strip_edges())
	_apply_key_source_ui("gemini", _api_key_label, _api_key_edit, _gemini_key_placeholder)
	_has_custom_test_status = true
	_test_status_label.text = _format_key_saved_status("gemini_api_key")
	_test_status_label.modulate = COLOR_OK


## Selects a Gemini preset model and persists it.
func _on_preset_selected(index: int) -> void:
	var model_id: String = _preset_option.get_item_text(index)
	_custom_model_edit.text = model_id
	DataStore.gemini_model = model_id
	DataStore.set_provider("gemini")
	_sync_provider_ui()


## Applies custom Gemini model ID from the input box.
func _on_apply_custom_model_pressed() -> void:
	var model_id: String = _custom_model_edit.text.strip_edges()
	if model_id.is_empty():
		return
	DataStore.gemini_model = model_id
	DataStore.set_provider("gemini")
	_sync_provider_ui()


## Tests the Google AI Studio API key and active/entered Gemini model without saving to disk.
func _on_test_gemini_pressed() -> void:
	var key: String = _api_key_edit.text.strip_edges()
	var model_id: String = _custom_model_edit.text.strip_edges()
	if model_id.is_empty():
		model_id = DataStore.gemini_model
	_has_custom_test_status = true
	_test_status_label.text = Loc.t("testing_model_fmt") % model_id
	AIBackend.test_gemini_connection(key, model_id)


## Requests live Gemini model list from Google AI Studio without saving to disk.
func _on_fetch_models_pressed() -> void:
	var key: String = _api_key_edit.text.strip_edges()
	FocusLifecycleCls.set_button_async_busy(
		_fetch_models_btn, true,
		[_preset_option, _custom_model_edit, _test_gemini_btn, _api_key_edit]
	)
	_has_custom_test_status = true
	_test_status_label.text = Loc.t("fetching_models_msg")
	_test_status_label.modulate = Color(0.85, 0.85, 0.85, 1.0)
	AIBackend.fetch_gemini_models(key)


## Toggles API key masking inside a dynamic cloud provider tab.
func _on_cloud_show_key_toggled(pressed: bool, provider_id: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	(refs["key_edit"] as LineEdit).secret = not pressed
	(refs["show_btn"] as Button).text = Loc.t("hide_btn") if pressed else Loc.t("show_btn")


## Populates Ollama context window presets and trailing Custom option.
func _populate_ollama_ctx_presets() -> void:
	_ollama_ctx_option.clear()
	for i: int in range(OLLAMA_CTX_PRESETS.size()):
		var ctx_val: int = OLLAMA_CTX_PRESETS[i]
		var k_val: int = int(ctx_val / 1024)
		_ollama_ctx_option.add_item("%d (%dK)" % [ctx_val, k_val], i)
		_ollama_ctx_option.set_item_metadata(i, ctx_val)
	var custom_idx: int = OLLAMA_CTX_PRESETS.size()
	_ollama_ctx_option.add_item(Loc.t("ollama_ctx_custom_opt"), custom_idx)
	_ollama_ctx_option.set_item_metadata(custom_idx, -1)


## Syncs universal generation controls and Ollama context widgets from [DataStore].
func _sync_generation_controls_ui() -> void:
	_syncing_gen_ui = true
	var cur_max_out: int = DataStore.get_effective_max_output_tokens()
	_max_output_spin.set_value_no_signal(float(cur_max_out))
	_custom_temp_check.set_pressed_no_signal(DataStore.use_custom_temperature)
	_temp_spin.set_value_no_signal(DataStore.temperature)
	_temp_spin.editable = DataStore.use_custom_temperature
	var cur_ctx: int = DataStore.get_effective_ollama_num_ctx()
	_ollama_ctx_spin.set_value_no_signal(float(cur_ctx))
	_select_ollama_ctx_preset_for_value(cur_ctx)
	_syncing_gen_ui = false


## Selects matching preset in `_ollama_ctx_option`, or `Custom` when non-preset.
func _select_ollama_ctx_preset_for_value(ctx_val: int) -> void:
	var matched_idx: int = _ollama_ctx_option.item_count - 1
	for i: int in range(OLLAMA_CTX_PRESETS.size()):
		if OLLAMA_CTX_PRESETS[i] == ctx_val:
			matched_idx = i
			break
	if matched_idx >= 0:
		_ollama_ctx_option.select(matched_idx)
	ThemeBuilder.sync_option_tooltip(_ollama_ctx_option)


## Persists universal max output tokens when the SpinBox value changes.
func _on_max_output_tokens_changed(new_value: float) -> void:
	if _syncing_gen_ui:
		return
	DataStore.max_output_tokens = clampi(
		int(roundf(new_value)),
		DataStore.MAX_OUTPUT_TOKENS_MIN,
		DataStore.MAX_OUTPUT_TOKENS_MAX
	)
	DataStore.save_settings()


## Toggles custom sampling temperature override vs workflow defaults.
func _on_custom_temp_toggled(pressed: bool) -> void:
	if _syncing_gen_ui:
		return
	DataStore.use_custom_temperature = pressed
	_temp_spin.editable = pressed
	DataStore.save_settings()


## Persists custom sampling temperature when the SpinBox value changes.
func _on_temperature_changed(new_value: float) -> void:
	if _syncing_gen_ui:
		return
	DataStore.temperature = snappedf(
		clampf(new_value, DataStore.TEMPERATURE_MIN, DataStore.TEMPERATURE_MAX),
		0.01
	)
	DataStore.save_settings()


## Applies selected Ollama context window preset and syncs the custom SpinBox.
func _on_ollama_ctx_preset_selected(index: int) -> void:
	if _syncing_gen_ui or index < 0:
		return
	var preset_val: int = int(_ollama_ctx_option.get_item_metadata(index))
	if preset_val <= 0:
		return
	_syncing_gen_ui = true
	_ollama_ctx_spin.set_value_no_signal(float(preset_val))
	_syncing_gen_ui = false
	DataStore.ollama_num_ctx = clampi(
		preset_val, DataStore.OLLAMA_NUM_CTX_MIN, DataStore.OLLAMA_NUM_CTX_MAX
	)
	DataStore.save_settings()


## Persists custom Ollama `num_ctx` value and syncs preset dropdown selection.
func _on_ollama_ctx_spin_changed(new_value: float) -> void:
	if _syncing_gen_ui:
		return
	var clamped: int = clampi(
		int(roundf(new_value)),
		DataStore.OLLAMA_NUM_CTX_MIN,
		DataStore.OLLAMA_NUM_CTX_MAX
	)
	DataStore.ollama_num_ctx = clamped
	_syncing_gen_ui = true
	_select_ollama_ctx_preset_for_value(clamped)
	_syncing_gen_ui = false
	DataStore.save_settings()


## Resets all generation controls (`num_ctx`, output token limit, temperature) to defaults.
func _on_reset_generation_defaults_pressed() -> void:
	DataStore.reset_generation_settings()
	_sync_generation_controls_ui()


## Persists API key, model ID, and custom base URL (when applicable) for a cloud provider tab.
func _on_cloud_save_key_pressed(provider_id: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	var key_val: String = (refs["key_edit"] as LineEdit).text.strip_edges()
	var model_val: String = (refs["model_edit"] as LineEdit).text.strip_edges()
	if provider_id == "custom":
		var url_res: Dictionary = _commit_custom_base_url(false)
		if not bool(url_res.get("ok", false)):
			return
		DataStore.custom_model = model_val
	elif provider_id == "claude" and not model_val.is_empty():
		DataStore.claude_model = model_val
	elif provider_id == "openai" and not model_val.is_empty():
		DataStore.openai_model = model_val
	var prop_name: String = ApiKeyStoreCls.prop_for_provider(provider_id)
	DataStore.save_api_key(prop_name, key_val)
	if refs.has("preset_opt") and not model_val.is_empty():
		var opt: OptionButton = refs["preset_opt"] as OptionButton
		if not opt.disabled:
			for i: int in range(opt.item_count):
				if opt.get_item_text(i) == model_val:
					opt.select(i)
					ThemeBuilder.sync_option_tooltip(opt)
					break
	_apply_key_source_ui(
		provider_id,
		refs["key_lbl"] as Label,
		refs["key_edit"] as LineEdit,
		str(refs.get("key_placeholder", ""))
	)
	_sync_provider_ui()
	_set_cloud_status(provider_id, _format_key_saved_status(prop_name), true)


## Applies selected preset or fetched model in Claude, OpenAI, or Custom tab.
func _on_cloud_preset_selected(index: int, provider_id: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	var opt: OptionButton = refs["preset_opt"] as OptionButton
	if opt.disabled or index < 0 or index >= opt.item_count:
		return
	var model_id: String = opt.get_item_text(index).strip_edges()
	if model_id.is_empty():
		return
	(refs["model_edit"] as LineEdit).text = model_id
	_apply_cloud_model(provider_id, model_id)


## Requests live model catalog for a dynamic cloud provider tab (persisting valid custom URLs).
func _on_cloud_fetch_models_pressed(provider_id: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	var key_val: String = (refs["key_edit"] as LineEdit).text.strip_edges()
	var custom_url: String = ""
	if provider_id == "custom":
		var url_res: Dictionary = _commit_custom_base_url(false)
		if not bool(url_res.get("ok", false)):
			return
		custom_url = str(url_res.get("url", ""))
	var fetch_btn: Button = refs["fetch_btn"] as Button
	FocusLifecycleCls.set_button_async_busy(
		fetch_btn, true, [refs.get("preset_opt"), refs.get("model_edit"), refs.get("key_edit")]
	)
	var status_lbl: Label = refs["status_lbl"] as Label
	_cloud_has_status[provider_id] = true
	status_lbl.text = Loc.t("fetching_provider_models_msg")
	status_lbl.modulate = Color(0.85, 0.85, 0.85, 1.0)
	match provider_id:
		"claude":
			AIBackend.fetch_claude_models(key_val)
		"openai":
			AIBackend.fetch_openai_models(key_val)
		"custom":
			AIBackend.fetch_custom_models(custom_url, key_val)


## Applies custom model ID entered in a cloud provider tab.
func _on_cloud_apply_model_pressed(provider_id: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	var model_id: String = (refs["model_edit"] as LineEdit).text.strip_edges()
	if model_id.is_empty():
		return
	_apply_cloud_model(provider_id, model_id)


## Stores model ID (and validated Custom Base URL) for a cloud provider and activates it.
func _apply_cloud_model(provider_id: String, model_id: String) -> void:
	match provider_id:
		"claude":
			DataStore.claude_model = model_id
		"openai":
			DataStore.openai_model = model_id
		"custom":
			var url_res: Dictionary = _commit_custom_base_url(false)
			if not bool(url_res.get("ok", false)):
				return
			DataStore.custom_model = model_id
	DataStore.set_provider(provider_id)
	_sync_provider_ui()


## Validates and persists the Custom API Base URL from `url_edit`, showing inline errors if invalid.
func _commit_custom_base_url(show_saved_feedback: bool = false) -> Dictionary:
	if not _cloud_ui.has("custom"):
		return {"ok": false, "url": "", "error": "Custom UI not initialized."}
	var refs: Dictionary = _cloud_ui["custom"]
	var url_edit: LineEdit = refs["url_edit"] as LineEdit
	var raw_url: String = url_edit.text.strip_edges()
	var parsed: Dictionary = OpenAIClientCls.parse_base_url(raw_url)
	var host: String = str(parsed.get("host", ""))
	if host.is_empty():
		var err_msg: String = str(parsed.get("error", Loc.t("err_base_url_invalid")))
		_set_cloud_status("custom", err_msg, false)
		return {"ok": false, "url": "", "error": err_msg}

	var normalized: String = str(parsed.get("normalized_url", raw_url))
	var matched_preset: String = "Custom"
	for entry: Dictionary in OpenAIClientCls.CUSTOM_URL_PRESETS:
		if str(entry.get("url", "")) == normalized:
			matched_preset = str(entry.get("name", "Custom"))
			break
	var changed: bool = (
		DataStore.custom_base_url != normalized
		or DataStore.custom_preset_name != matched_preset
	)
	url_edit.text = normalized
	DataStore.custom_base_url = normalized
	DataStore.custom_preset_name = matched_preset
	if changed or show_saved_feedback:
		DataStore.save_settings()
		if DataStore.provider == "custom":
			Events.provider_changed.emit(DataStore.provider, DataStore.get_active_model())
	if show_saved_feedback:
		_set_cloud_status("custom", Loc.t("custom_url_saved_fmt") % normalized, true)
	return {"ok": true, "url": normalized, "error": ""}


## Applies a one-click OpenAI-compatible base URL preset.
func _on_custom_url_preset_pressed(preset_name: String, preset_url: String) -> void:
	var refs: Dictionary = _cloud_ui["custom"]
	(refs["url_edit"] as LineEdit).text = preset_url
	DataStore.custom_base_url = preset_url
	DataStore.custom_preset_name = preset_name
	DataStore.save_settings()
	if DataStore.provider == "custom":
		Events.provider_changed.emit(DataStore.provider, DataStore.get_active_model())
	_set_cloud_status("custom", "%s: %s" % [preset_name, preset_url], true)


## Saves custom base URL when the user submits the Base URL LineEdit.
func _on_custom_url_submitted(_new_url: String) -> void:
	_commit_custom_base_url(true)


## Auto-persists valid custom base URL (or shows inline validation error) when url_edit loses focus.
func _on_custom_url_focus_exited() -> void:
	_commit_custom_base_url(false)


## Triggers live connection test for a cloud provider tab (persisting valid custom URLs first).
func _on_cloud_test_pressed(provider_id: String) -> void:
	var refs: Dictionary = _cloud_ui[provider_id]
	var key_val: String = (refs["key_edit"] as LineEdit).text.strip_edges()
	var model_val: String = (refs["model_edit"] as LineEdit).text.strip_edges()
	var custom_url: String = ""
	if provider_id == "custom":
		var url_res: Dictionary = _commit_custom_base_url(false)
		if not bool(url_res.get("ok", false)):
			return
		custom_url = str(url_res.get("url", ""))
	var test_label: String = model_val if not model_val.is_empty() else provider_id
	_set_cloud_status(provider_id, Loc.t("testing_model_fmt") % test_label, true)
	match provider_id:
		"claude":
			AIBackend.test_claude_connection(key_val, model_val)
		"openai":
			AIBackend.test_openai_connection(key_val, model_val)
		"custom":
			AIBackend.test_custom_connection(custom_url, key_val, model_val)


## Updates API key label and placeholder to indicate when a key is loaded from the environment.
func _apply_key_source_ui(
	provider_id: String,
	key_lbl: Label,
	key_edit: LineEdit,
	default_ph: String
) -> void:
	var prop_name: String = ApiKeyStoreCls.prop_for_provider(provider_id)
	var env_var: String = ApiKeyStoreCls.get_env_var_name(prop_name)
	if DataStore.is_api_key_from_env(prop_name):
		key_lbl.text = Loc.t("api_key_env_lbl_fmt") % env_var
		key_edit.placeholder_text = Loc.t("api_key_env_ph_fmt") % env_var
	else:
		key_lbl.text = Loc.t("api_key_lbl")
		key_edit.placeholder_text = default_ph


## Formats status text after Save Key, noting environment variable precedence when applicable.
func _format_key_saved_status(prop_name: String) -> String:
	var env_var: String = ApiKeyStoreCls.get_env_var_name(prop_name)
	if DataStore.is_api_key_from_env(prop_name):
		return Loc.t("api_key_env_active_fmt") % env_var
	if not ApiKeyStoreCls.get_env_value(prop_name).is_empty():
		return Loc.t("api_key_saved_env_note_fmt") % env_var
	return Loc.t("api_key_saved")


## Updates a cloud provider tab status label text and tint color.
func _set_cloud_status(provider_id: String, text_val: String, is_ok: bool) -> void:
	if not _cloud_ui.has(provider_id):
		return
	var refs: Dictionary = _cloud_ui[provider_id]
	var lbl: Label = refs["status_lbl"] as Label
	_cloud_has_status[provider_id] = true
	lbl.text = text_val
	lbl.modulate = COLOR_OK if is_ok else COLOR_ERR


## Updates daemon connectivity label when Ollama status probe returns.
func _on_ollama_status_changed(connected: bool, error_message: String) -> void:
	_ollama_probe_requested = false
	if connected:
		_stop_launch_probe_retries()
		_daemon_state = 1
		_daemon_error = ""
		_refresh_daemon_status_label()
		_daemon_status_label.modulate = COLOR_OK
		_sync_ollama_pull_controls()
		return
	if _launch_probe_retries_left > 0:
		_daemon_state = 2
		_daemon_status_label.text = Loc.t("daemon_probing")
		_sync_ollama_pull_controls()
		if (
			_launch_probe_timer != null
			and _launch_probe_timer.is_inside_tree()
			and _launch_probe_timer.is_stopped()
		):
			_launch_probe_timer.start(LAUNCH_PROBE_INTERVAL_SEC)
		return
	_stop_launch_probe_retries()
	_daemon_state = 0
	_daemon_error = error_message
	_refresh_daemon_status_label()
	_daemon_status_label.modulate = COLOR_ERR
	_sync_ollama_pull_controls()


## Refreshes installed model dropdown and catalog badges when `/api/tags` completes.
func _on_models_loaded(models: Array[String]) -> void:
	_installed_models = models.duplicate()
	_refresh_installed_dropdown()
	_rebuild_narrative_catalog()


## Updates model pull progress bar during streaming `/api/pull`.
func _on_model_pull_progress(model: String, status: String, pct: float) -> void:
	_pull_progress_bar.value = clampf(pct, 0.0, 100.0)
	_has_custom_pull_status = true
	ThemeBuilder.configure_clipped_label(
		_pull_status_label, "%s: %s (%.0f%%)" % [model, status, pct]
	)


## Finalizes model pull UI, activates the pulled model when appropriate, and refreshes tags.
func _on_model_pull_finished(model: String, success: bool, error_message: String) -> void:
	FocusLifecycleCls.set_button_async_busy(
		_cancel_pull_btn, true, [_custom_pull_btn, _custom_pull_edit, _refresh_btn], false
	)
	_has_custom_pull_status = true
	if success:
		_pull_progress_bar.value = 100.0
		ThemeBuilder.configure_clipped_label(_pull_status_label, Loc.t("pulled_ok_fmt") % model)
		var clean_model: String = model.strip_edges()
		if not clean_model.is_empty():
			var active_missing: bool = not AIBackend.ollama.is_model_installed(
				DataStore.ollama_model
			)
			AIBackend.ollama.mark_model_installed(clean_model)
			if not OllamaClient.has_installed_model(clean_model, _installed_models):
				_installed_models.append(clean_model)
			if DataStore.provider == "ollama" or active_missing:
				DataStore.ollama_model = clean_model
				DataStore.save_settings()
				Events.provider_changed.emit(DataStore.provider, DataStore.get_active_model())
				if AIBackend.ollama.is_connected_to_daemon():
					Events.ollama_readiness_changed.emit(
						AIBackend.ollama.get_readiness_state(),
						DataStore.ollama_model
					)
			_sync_provider_ui()
			_refresh_installed_dropdown()
			_rebuild_narrative_catalog()
	else:
		ThemeBuilder.configure_clipped_label(
			_pull_status_label, Loc.t("pull_failed_fmt") % [model, error_message]
		)


## Updates active provider UI and installed dropdown when changed externally.
func _on_provider_changed(_provider: String, _model: String) -> void:
	_sync_provider_ui()
	_refresh_installed_dropdown()


## Displays Gemini connection test result.
func _on_gemini_test_completed(success: bool, message: String) -> void:
	_has_custom_test_status = true
	_test_status_label.text = message
	_test_status_label.modulate = COLOR_OK if success else COLOR_ERR


## Populates Gemini model dropdown when live model fetch finishes.
func _on_gemini_models_fetched(
	success: bool,
	models: Array[String],
	message: String
) -> void:
	FocusLifecycleCls.set_button_async_busy(_fetch_models_btn, false)
	_has_custom_test_status = true
	if not success or models.is_empty():
		_test_status_label.text = message
		_test_status_label.modulate = COLOR_ERR
		return
	var current_sel: String = _custom_model_edit.text.strip_edges()
	if current_sel.is_empty():
		current_sel = DataStore.gemini_model
	_preset_option.clear()
	var matched_idx: int = -1
	for i: int in range(models.size()):
		_preset_option.add_item(models[i], i)
		if models[i] == current_sel:
			matched_idx = i
		elif matched_idx == -1 and models[i] == DataStore.gemini_model:
			matched_idx = i
	if matched_idx >= 0:
		_preset_option.select(matched_idx)
	ThemeBuilder.sync_option_tooltip(_preset_option)
	_test_status_label.text = Loc.t("fetched_models_fmt") % models.size()
	_test_status_label.modulate = COLOR_OK


## Populates dynamic cloud tab model dropdown when live model fetch completes.
func _on_provider_models_fetched(
	provider_id: String,
	success: bool,
	models: Array[String],
	message: String
) -> void:
	if not _cloud_ui.has(provider_id):
		return
	var refs: Dictionary = _cloud_ui[provider_id]
	FocusLifecycleCls.set_button_async_busy(refs["fetch_btn"] as Button, false)
	if not success or models.is_empty():
		_set_cloud_status(provider_id, message, false)
		return
	var saved_model: String = ""
	match provider_id:
		"claude":
			saved_model = DataStore.claude_model
		"openai":
			saved_model = DataStore.openai_model
		"custom":
			saved_model = DataStore.custom_model
	var current_sel: String = (refs["model_edit"] as LineEdit).text.strip_edges()
	if current_sel.is_empty():
		current_sel = saved_model
	var opt: OptionButton = refs["preset_opt"] as OptionButton
	opt.clear()
	opt.disabled = false
	var matched_idx: int = -1
	for i: int in range(models.size()):
		opt.add_item(models[i], i)
		if models[i] == current_sel:
			matched_idx = i
		elif matched_idx == -1 and models[i] == saved_model:
			matched_idx = i
	if matched_idx >= 0:
		opt.select(matched_idx)
	ThemeBuilder.sync_option_tooltip(opt)
	_set_cloud_status(provider_id, Loc.t("fetched_models_fmt") % models.size(), true)


## Displays connection test result emitted by any provider client.
func _on_provider_test_completed(provider_id: String, success: bool, message: String) -> void:
	if provider_id == "gemini":
		_on_gemini_test_completed(success, message)
		return
	_set_cloud_status(provider_id, message, success)


## Persists manually typed `.md` export directory path.
func _on_export_dir_submitted(new_dir: String) -> void:
	var clean_dir: String = new_dir.strip_edges()
	if clean_dir.is_empty():
		return
	DataStore.md_export_dir = clean_dir
	DataStore.save_settings()


## Opens directory picker dialog seeded to the current `.md` export folder.
func _on_browse_export_dir_pressed() -> void:
	_export_dir_dialog.current_dir = DataStore.md_export_dir
	FocusLifecycleCls.open_modal(
		_export_dir_dialog, _export_dir_dialog.get_line_edit(), _browse_export_dir_btn
	)


## Updates and saves `.md` export folder when user picks a directory.
func _on_export_dir_selected(dir_path: String) -> void:
	_export_dir_edit.text = dir_path
	DataStore.md_export_dir = dir_path
	DataStore.save_settings()


## Resets `.md` export folder to default system Downloads path.
func _on_reset_export_dir_pressed() -> void:
	var default_dir: String = DataStore.Tools.get_default_md_export_dir()
	_export_dir_edit.text = default_dir
	DataStore.md_export_dir = default_dir
	DataStore.save_settings()


## Applies deferred EN/RU localization and catalog rebuilds once when visible.
func _flush_locale_refresh() -> void:
	_locale_dirty = false
	_locale_refresh_count += 1
	_apply_localization()
	_render_hardware_readout()
	_sync_provider_ui()
	_rebuild_narrative_catalog()
	_refresh_installed_dropdown()


## Refreshes localized EN/RU labels when global language toggles, deferring while hidden.
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_locale_dirty = true
		return
	_flush_locale_refresh()


## Populates UI Scale dropdown presets from `UI_SCALE_PRESETS`.
func _populate_ui_scale_presets() -> void:
	_ui_scale_option.clear()
	for i: int in range(UI_SCALE_PRESETS.size()):
		var pct: int = int(roundf(UI_SCALE_PRESETS[i] * 100.0))
		_ui_scale_option.add_item("%d%%" % pct, i)
		_ui_scale_option.set_item_metadata(i, UI_SCALE_PRESETS[i])


## Syncs UI Scale selector and Script Editor font SpinBox from [DataStore].
func _sync_display_scale_ui() -> void:
	_syncing_display_ui = true
	var best_idx: int = 0
	var best_diff: float = 999.0
	for i: int in range(UI_SCALE_PRESETS.size()):
		var diff: float = absf(UI_SCALE_PRESETS[i] - DataStore.ui_scale)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	_ui_scale_option.select(best_idx)
	ThemeBuilder.sync_option_tooltip(_ui_scale_option)
	_editor_font_spin.value = float(DataStore.editor_font_size)
	_glass_mode_check.set_pressed_no_signal(DataStore.glass_mode)
	_auto_update_check.button_pressed = DataStore.auto_check_updates
	_syncing_display_ui = false


## Persists and broadcasts UI Scale when the user selects a preset.
func _on_ui_scale_selected(index: int) -> void:
	if _syncing_display_ui or index < 0:
		return
	DataStore.set_ui_scale(float(_ui_scale_option.get_item_metadata(index)))


## Persists and broadcasts Script Editor font size when the user adjusts the SpinBox.
func _on_editor_font_size_changed(value: float) -> void:
	if not _syncing_display_ui:
		DataStore.set_editor_font_size(int(roundf(value)))


## Keeps GeneralPanel controls synced when UI scale changes via keyboard shortcuts.
func _on_ui_scale_changed(_scale_factor: float) -> void:
	_sync_display_scale_ui()


## Persists and broadcasts translucent Glass Mode preference from GeneralPanel.
func _on_glass_mode_toggled(toggled_on: bool) -> void:
	if not _syncing_display_ui:
		DataStore.set_glass_mode(toggled_on)


## Keeps GeneralPanel Glass Mode CheckBox synced when changed externally.
func _on_glass_mode_changed(_enabled: bool) -> void:
	_sync_display_scale_ui()


## Persists opt-in startup update check preference from GeneralPanel.
func _on_auto_update_toggled(toggled_on: bool) -> void:
	if not _syncing_display_ui:
		DataStore.set_auto_check_updates(toggled_on)


## Keeps GeneralPanel update CheckBox synced when toggled from AboutDialog.
func _on_auto_update_setting_changed(_enabled: bool) -> void:
	_sync_display_scale_ui()


## Requests MainController to open the localized About, Help & Feedback dialog.
func _on_about_help_pressed() -> void:
	Events.open_about_dialog_requested.emit()

## Handles centralized desktop shortcuts dispatched from MainController.
func handle_shortcut_action(action_name: StringName) -> bool:
	if action_name != &"save":
		return false
	var dir_val: String = _export_dir_edit.text.strip_edges()
	if not dir_val.is_empty():
		DataStore.md_export_dir = dir_val
	DataStore.prepare_api_key_for_save("gemini_api_key", _api_key_edit.text.strip_edges())
	var gem_model: String = _custom_model_edit.text.strip_edges()
	if not gem_model.is_empty():
		DataStore.gemini_model = gem_model
	for pid: String in ["claude", "openai", "custom"]:
		if not _cloud_ui.has(pid):
			continue
		var refs: Dictionary = _cloud_ui[pid]
		var key_v: String = (refs["key_edit"] as LineEdit).text.strip_edges()
		var mod_v: String = (refs["model_edit"] as LineEdit).text.strip_edges()
		var prop_name: String = ApiKeyStoreCls.prop_for_provider(pid)
		DataStore.prepare_api_key_for_save(prop_name, key_v)
		if pid == "claude":
			if not mod_v.is_empty():
				DataStore.claude_model = mod_v
		elif pid == "openai":
			if not mod_v.is_empty():
				DataStore.openai_model = mod_v
		elif pid == "custom":
			if not mod_v.is_empty():
				DataStore.custom_model = mod_v
			var raw_custom_url: String = (refs["url_edit"] as LineEdit).text.strip_edges()
			var parsed_custom: Dictionary = OpenAIClientCls.parse_base_url(raw_custom_url)
			if not str(parsed_custom.get("host", "")).is_empty():
				DataStore.custom_base_url = str(parsed_custom.get("normalized_url", raw_custom_url))
			else:
				_set_cloud_status(
					"custom",
					str(parsed_custom.get("error", Loc.t("err_base_url_invalid"))),
					false
				)
	var raw_ollama_url: String = _ollama_url_edit.text.strip_edges()
	if raw_ollama_url.is_empty():
		DataStore.ollama_base_url = ""
	elif raw_ollama_url != DataStore.get_effective_ollama_base_url():
		var parsed_oll: Dictionary = OllamaClient.parse_endpoint_url(raw_ollama_url)
		if bool(parsed_oll.get("valid", false)):
			DataStore.ollama_base_url = str(parsed_oll.get("normalized_url", raw_ollama_url))
			_sync_ollama_url_ui()
		else:
			_set_ollama_url_status(
				str(parsed_oll.get("error", "Invalid Ollama server URL.")), false
			)
	DataStore.ollama_num_ctx = clampi(
		int(roundf(_ollama_ctx_spin.value)),
		DataStore.OLLAMA_NUM_CTX_MIN,
		DataStore.OLLAMA_NUM_CTX_MAX
	)
	DataStore.max_output_tokens = clampi(
		int(roundf(_max_output_spin.value)),
		DataStore.MAX_OUTPUT_TOKENS_MIN,
		DataStore.MAX_OUTPUT_TOKENS_MAX
	)
	DataStore.use_custom_temperature = _custom_temp_check.button_pressed
	DataStore.temperature = snappedf(
		clampf(_temp_spin.value, DataStore.TEMPERATURE_MIN, DataStore.TEMPERATURE_MAX),
		0.01
	)
	DataStore.save_settings()
	Events.provider_changed.emit(DataStore.provider, DataStore.get_active_model())
	_apply_key_source_ui("gemini", _api_key_label, _api_key_edit, _gemini_key_placeholder)
	for pid: String in ["claude", "openai", "custom"]:
		if not _cloud_ui.has(pid):
			continue
		var refs: Dictionary = _cloud_ui[pid]
		_apply_key_source_ui(
			pid,
			refs["key_lbl"] as Label,
			refs["key_edit"] as LineEdit,
			str(refs.get("key_placeholder", ""))
		)
	_sync_provider_ui()
	_has_custom_test_status = true
	_test_status_label.text = Loc.t("settings_saved_msg")
	_test_status_label.modulate = COLOR_OK
	return true
