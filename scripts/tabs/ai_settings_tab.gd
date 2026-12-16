## AI Settings tab managing Local Ollama hardware/models/pulling and Google AI Studio config.
class_name AISettingsTab
extends MarginContainer

## Shell command copied when the user clicks Copy Install Command for Ollama.
const OLLAMA_INSTALL_CMD: String = "curl -fsSL https://ollama.com/install.sh | sh"

## Cached list of currently installed Ollama model tags.
var _installed_models: Array[String] = []

## Cached Ollama daemon state (`-1` checking, `0` offline, `1` connected, `2` custom text).
var _daemon_state: int = -1

## Cached Ollama daemon error text when `_daemon_state == 0`.
var _daemon_error: String = ""

## True after an action overwrote the initial Idle pull status text.
var _has_custom_pull_status: bool = false

## True after an action overwrote the initial Not tested status text.
var _has_custom_test_status: bool = false

## Label showing active provider header.
@onready var _provider_title_label: Label = (
	$MainScroll/MainVBox/ProviderPanel/ProviderRow/ProviderTitle
)

## Button selecting Local Ollama provider.
@onready var _ollama_mode_btn: Button = (
	$MainScroll/MainVBox/ProviderPanel/ProviderRow/OllamaModeBtn
)

## Button selecting Google AI Studio Gemini provider.
@onready var _gemini_mode_btn: Button = (
	$MainScroll/MainVBox/ProviderPanel/ProviderRow/GeminiModeBtn
)

## Label showing active provider and active model name.
@onready var _active_model_label: Label = (
	$MainScroll/MainVBox/ProviderPanel/ProviderRow/ActiveModelLabel
)

## Header label for General & Export Settings card.
@onready var _general_header_label: Label = (
	$MainScroll/MainVBox/GeneralPanel/GeneralVBox/GeneralHeader
)

## Label for `.md` export directory input.
@onready var _export_dir_label: Label = (
	$MainScroll/MainVBox/GeneralPanel/GeneralVBox/ExportDirRow/ExportDirLabel
)

## LineEdit holding current `.md` export directory path.
@onready var _export_dir_edit: LineEdit = (
	$MainScroll/MainVBox/GeneralPanel/GeneralVBox/ExportDirRow/ExportDirEdit
)

## Button opening folder picker dialog for `.md` exports.
@onready var _browse_export_dir_btn: Button = (
	$MainScroll/MainVBox/GeneralPanel/GeneralVBox/ExportDirRow/BrowseExportDirBtn
)

## Button resetting `.md` export folder back to `~/Downloads`.
@onready var _reset_export_dir_btn: Button = (
	$MainScroll/MainVBox/GeneralPanel/GeneralVBox/ExportDirRow/ResetExportDirBtn
)

## Native directory picker dialog for `.md` export folder.
@onready var _export_dir_dialog: FileDialog = $ExportDirDialog

## Header label for Local Ollama & Hardware Tiering panel.
@onready var _ollama_header_label: Label = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/OllamaHeader
)

## Label summarizing detected OS, RAM, GPU, and hardware tier.
@onready var _hardware_label: Label = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/HardwareLabel
)

## Label showing Ollama daemon connectivity status.
@onready var _daemon_status_label: Label = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/DaemonRow/DaemonStatusLabel
)

## Button triggering an Ollama `/api/tags` connectivity probe.
@onready var _refresh_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/DaemonRow/RefreshBtn
)

## Button launching `ollama serve` in the background.
@onready var _launch_serve_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/DaemonRow/LaunchServeBtn
)

## Button copying the official Linux Ollama install command to clipboard.
@onready var _copy_install_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/DaemonRow/CopyInstallBtn
)

## Label before installed Ollama models dropdown.
@onready var _installed_label: Label = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/InstalledRow/InstalledLbl
)

## Dropdown listing installed Ollama models.
@onready var _installed_option: OptionButton = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/InstalledRow/InstalledOption
)

## Button setting the selected installed Ollama model as active.
@onready var _use_installed_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/InstalledRow/UseInstalledBtn
)

## Button sending `keep_alive: 0` to immediately free GPU VRAM.
@onready var _evict_vram_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/InstalledRow/EvictVramBtn
)

## LineEdit accepting a custom Ollama model tag to pull.
@onready var _custom_pull_edit: LineEdit = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/CustomPullRow/CustomPullEdit
)

## Button starting a pull for the custom Ollama tag.
@onready var _custom_pull_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/CustomPullRow/CustomPullBtn
)

## Button cancelling an active Ollama pull stream.
@onready var _cancel_pull_btn: Button = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/CustomPullRow/CancelPullBtn
)

## ProgressBar showing percentage progress during `POST /api/pull`.
@onready var _pull_progress_bar: ProgressBar = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/PullProgressRow/PullProgressBar
)

## Status label accompanying the model pull progress bar.
@onready var _pull_status_label: Label = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/PullProgressRow/PullStatusLabel
)

## Header label for Tiered Narrative Model Catalog section.
@onready var _catalog_header_label: Label = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/CatalogHeader
)

## Container holding tiered narrative model recommendation cards.
@onready var _catalog_vbox: VBoxContainer = (
	$MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/CatalogVBox
)

## Header label for Google AI Studio (Gemini) panel.
@onready var _gemini_header_label: Label = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/GeminiHeader
)

## Label describing local storage of the Gemini API key.
@onready var _api_key_label: Label = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/ApiKeyLabel
)

## Masked LineEdit storing Google AI Studio API key.
@onready var _api_key_edit: LineEdit = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/ApiKeyRow/ApiKeyEdit
)

## Toggle button revealing or masking the Gemini API key.
@onready var _show_key_btn: Button = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/ApiKeyRow/ShowKeyBtn
)

## Button persisting the Gemini API key to `user://settings.cfg`.
@onready var _save_key_btn: Button = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/ApiKeyRow/SaveKeyBtn
)

## Label above Gemini model preset selector.
@onready var _preset_label: Label = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/PresetLabel
)

## Dropdown listing preset Gemini models.
@onready var _preset_option: OptionButton = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/PresetOption
)

## Label above custom Gemini model ID field.
@onready var _custom_model_label: Label = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/CustomModelLabel
)

## LineEdit allowing any custom Gemini model ID string.
@onready var _custom_model_edit: LineEdit = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/CustomModelRow/CustomModelEdit
)

## Button applying the custom Gemini model ID.
@onready var _apply_custom_model_btn: Button = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/CustomModelRow/ApplyCustomModelBtn
)

## Button sending a live verification request to Google AI Studio.
@onready var _test_gemini_btn: Button = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/TestRow/TestGeminiBtn
)

## Label showing Gemini connection test results.
@onready var _test_status_label: Label = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/TestRow/TestStatusLabel
)

## Tip label at the bottom of the Gemini settings panel.
@onready var _gemini_note_label: Label = (
	$MainScroll/MainVBox/SplitRow/GeminiPanel/GeminiVBox/GeminiNoteLabel
)


## Initializes UI controls, populates hardware readout and catalogs, and disables process loops.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_ollama_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("ollama"))
	_gemini_mode_btn.pressed.connect(_on_provider_btn_pressed.bind("gemini"))
	_refresh_btn.pressed.connect(_on_refresh_pressed)
	_launch_serve_btn.pressed.connect(_on_launch_serve_pressed)
	_copy_install_btn.pressed.connect(_on_copy_install_pressed)
	_use_installed_btn.pressed.connect(_on_use_installed_pressed)
	_evict_vram_btn.pressed.connect(_on_evict_vram_pressed)
	_custom_pull_btn.pressed.connect(_on_custom_pull_pressed)
	_cancel_pull_btn.pressed.connect(_on_cancel_pull_pressed)
	_show_key_btn.toggled.connect(_on_show_key_toggled)
	_save_key_btn.pressed.connect(_on_save_key_pressed)
	_preset_option.item_selected.connect(_on_preset_selected)
	_apply_custom_model_btn.pressed.connect(_on_apply_custom_model_pressed)
	_test_gemini_btn.pressed.connect(_on_test_gemini_pressed)
	_export_dir_edit.text_submitted.connect(_on_export_dir_submitted)
	_browse_export_dir_btn.pressed.connect(_on_browse_export_dir_pressed)
	_reset_export_dir_btn.pressed.connect(_on_reset_export_dir_pressed)
	_export_dir_dialog.dir_selected.connect(_on_export_dir_selected)

	Events.ollama_status_changed.connect(_on_ollama_status_changed)
	Events.models_loaded.connect(_on_models_loaded)
	Events.model_pull_progress.connect(_on_model_pull_progress)
	Events.model_pull_finished.connect(_on_model_pull_finished)
	Events.provider_changed.connect(_on_provider_changed)
	Events.gemini_test_completed.connect(_on_gemini_test_completed)
	Events.language_changed.connect(_on_language_changed)

	_export_dir_edit.text = DataStore.md_export_dir
	_apply_localization()
	_populate_hardware_readout()
	_populate_gemini_presets()
	_sync_provider_ui()
	_rebuild_narrative_catalog()
	_installed_models = AIBackend.ollama.get_installed_models()
	_refresh_installed_dropdown()


## Disconnects global [Events] signals on exit tree.
func _exit_tree() -> void:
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
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)


## Verifies required scene node references.
func _verify_invariants() -> void:
	assert(_ollama_mode_btn != null)
	assert(_gemini_mode_btn != null)
	assert(_hardware_label != null)
	assert(_daemon_status_label != null)
	assert(_installed_option != null)
	assert(_catalog_vbox != null)
	assert(_api_key_edit != null)
	assert(_preset_option != null)
	assert(_export_dir_edit != null)
	assert(_export_dir_dialog != null)


## Applies localized EN/RU labels for General, Ollama, and Gemini settings panels.
func _apply_localization() -> void:
	_provider_title_label.text = Loc.t("active_provider_hdr")
	_ollama_mode_btn.text = Loc.t("ollama_mode_btn")
	_gemini_mode_btn.text = Loc.t("gemini_mode_btn")
	_general_header_label.text = Loc.t("general_export_hdr")
	_export_dir_label.text = Loc.t("md_export_dir_lbl")
	_browse_export_dir_btn.text = Loc.t("browse_btn")
	_reset_export_dir_btn.text = Loc.t("reset_downloads_btn")
	_export_dir_dialog.title = Loc.t("export_dir_dialog_title")
	_export_dir_dialog.ok_button_text = Loc.t("select_current_folder")
	_ollama_header_label.text = Loc.t("ollama_hdr")
	_refresh_btn.text = Loc.t("refresh_btn")
	_launch_serve_btn.text = Loc.t("launch_serve_btn")
	_copy_install_btn.text = Loc.t("copy_install_btn")
	_installed_label.text = Loc.t("installed_lbl")
	_use_installed_btn.text = Loc.t("use_model_btn")
	_evict_vram_btn.text = Loc.t("evict_vram_btn")
	_custom_pull_edit.placeholder_text = Loc.t("custom_pull_ph")
	_custom_pull_btn.text = Loc.t("pull_tag_btn")
	_cancel_pull_btn.text = Loc.t("cancel_pull_btn")
	_catalog_header_label.text = Loc.t("catalog_hdr")
	_gemini_header_label.text = Loc.t("gemini_hdr")
	_api_key_label.text = Loc.t("api_key_lbl")
	_show_key_btn.text = Loc.t("hide_btn") if _show_key_btn.button_pressed else Loc.t("show_btn")
	_save_key_btn.text = Loc.t("save_key_btn")
	_preset_label.text = Loc.t("model_preset_lbl")
	_custom_model_label.text = Loc.t("custom_model_id_lbl")
	_custom_model_edit.placeholder_text = Loc.t("custom_model_ph")
	_apply_custom_model_btn.text = Loc.t("use_id_btn")
	_test_gemini_btn.text = Loc.t("test_connection_btn")
	_gemini_note_label.text = Loc.t("gemini_tip_lbl")
	if not _has_custom_pull_status:
		_pull_status_label.text = Loc.t("idle_lbl")
	if not _has_custom_test_status:
		_test_status_label.text = Loc.t("not_tested_lbl")
	_refresh_daemon_status_label()


## Refreshes daemon status label text for cached state on init or language toggle.
func _refresh_daemon_status_label() -> void:
	if _daemon_state == -1:
		_daemon_status_label.text = Loc.t("daemon_checking")
	elif _daemon_state == 1:
		_daemon_status_label.text = Loc.t("daemon_connected")
	elif _daemon_state == 0:
		_daemon_status_label.text = Loc.t("daemon_offline_fmt") % _daemon_error


## Populates OS, RAM, GPU, and recommended tier readout from [OllamaClient].
func _populate_hardware_readout() -> void:
	var os_name: String = OS.get_name()
	var total_ram: float = AIBackend.ollama.get_system_total_ram_gib()
	var avail_ram: float = AIBackend.ollama.get_system_available_ram_gib()
	var gpu: Dictionary = AIBackend.ollama.get_gpu_info()
	var tier: int = AIBackend.ollama.get_hardware_tier()

	var ram_str: String = (
		Loc.t("ram_total_fmt") % total_ram if total_ram > 0.0 else Loc.t("ram_unknown")
	)
	if avail_ram > 0.0:
		ram_str += Loc.t("ram_free_fmt") % avail_ram

	var gpu_name: String = str(gpu.get("name", Loc.t("unknown_author")))
	var vram_gib: float = float(gpu.get("vram_gib", -1.0))
	var backend: String = str(gpu.get("backend", "cpu"))
	var gpu_str: String = gpu_name
	if vram_gib > 0.0:
		gpu_str += " (%.1f GiB VRAM, %s)" % [vram_gib, backend.to_upper()]

	_hardware_label.text = Loc.t("hw_readout_fmt") % [
		os_name,
		ram_str,
		gpu_str,
		tier
	]


## Populates Google AI Studio preset model options and API key input.
func _populate_gemini_presets() -> void:
	_preset_option.clear()
	var presets: Array[String] = GeminiClient.PRESET_MODELS
	for i: int in range(presets.size()):
		_preset_option.add_item(presets[i], i)
		if presets[i] == DataStore.gemini_model:
			_preset_option.select(i)
	_custom_model_edit.text = DataStore.gemini_model
	_api_key_edit.text = DataStore.gemini_api_key


## Syncs active provider toggle buttons and header model readout.
func _sync_provider_ui() -> void:
	var is_gemini: bool = (DataStore.provider == "gemini")
	_ollama_mode_btn.set_pressed_no_signal(not is_gemini)
	_gemini_mode_btn.set_pressed_no_signal(is_gemini)
	_active_model_label.text = Loc.t("active_provider_fmt") % [
		Loc.t("provider_gemini_name") if is_gemini else Loc.t("provider_ollama_name"),
		DataStore.get_active_model()
	]


## Rebuilds the tiered narrative model catalog cards from `OllamaClient.NARRATIVE_CATALOG`.
func _rebuild_narrative_catalog() -> void:
	for child: Node in _catalog_vbox.get_children():
		child.queue_free()

	var hw_tier: int = AIBackend.ollama.get_hardware_tier()
	for entry: Dictionary in OllamaClient.NARRATIVE_CATALOG:
		var model_name: String = str(entry.get("name", ""))
		var tier: int = int(entry.get("tier", 2))
		var is_installed: bool = _installed_models.has(model_name)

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
		if is_installed:
			title_lbl.modulate = Color(0.45, 0.88, 0.58, 1.0)
		info_box.add_child(title_lbl)

		var desc_lbl: Label = Label.new()
		desc_lbl.text = str(entry.get("desc", ""))
		desc_lbl.modulate = Color(0.72, 0.76, 0.82, 1.0)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_box.add_child(desc_lbl)

		if is_installed:
			var use_btn: Button = Button.new()
			use_btn.text = Loc.t("use_btn")
			use_btn.pressed.connect(_on_select_ollama_model.bind(model_name))
			row.add_child(use_btn)
		else:
			var pull_btn: Button = Button.new()
			pull_btn.text = Loc.t("pull_btn")
			pull_btn.pressed.connect(_on_pull_catalog_model.bind(model_name))
			row.add_child(pull_btn)

		_catalog_vbox.add_child(card)


## Refreshes installed Ollama model dropdown from `_installed_models`.
func _refresh_installed_dropdown() -> void:
	_installed_option.clear()
	if _installed_models.is_empty():
		_installed_option.add_item(Loc.t("no_installed_models"), 0)
		_installed_option.disabled = true
		_use_installed_btn.disabled = true
		return
	_installed_option.disabled = false
	_use_installed_btn.disabled = false
	for i: int in range(_installed_models.size()):
		var tag: String = _installed_models[i]
		_installed_option.add_item(tag, i)
		if tag == DataStore.ollama_model:
			_installed_option.select(i)


## Switches active AI provider (`"ollama"` or `"gemini"`).
func _on_provider_btn_pressed(provider_id: String) -> void:
	AIBackend.set_active_provider(provider_id)
	_sync_provider_ui()


## Probes Ollama daemon status and refreshes installed models.
func _on_refresh_pressed() -> void:
	_daemon_state = 2
	_daemon_status_label.text = Loc.t("daemon_probing")
	AIBackend.check_ollama_connection()


## Launches `ollama serve` locally and re-probes connectivity.
func _on_launch_serve_pressed() -> void:
	_daemon_state = 2
	var pid: int = AIBackend.ollama.launch_ollama_serve()
	if pid > 0:
		_daemon_status_label.text = Loc.t("launched_serve_fmt") % pid
	else:
		_daemon_status_label.text = Loc.t("launch_serve_err")


## Copies the Linux Ollama install command to clipboard.
func _on_copy_install_pressed() -> void:
	_daemon_state = 2
	DisplayServer.clipboard_set(OLLAMA_INSTALL_CMD)
	_daemon_status_label.text = Loc.t("copied_cmd_fmt") % OLLAMA_INSTALL_CMD


## Activates the selected installed Ollama model.
func _on_use_installed_pressed() -> void:
	if _installed_option.disabled or _installed_option.selected < 0:
		return
	var tag: String = _installed_option.get_item_text(_installed_option.selected)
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
	_pull_status_label.text = Loc.t("vram_evicted_msg")


## Starts pulling a custom Ollama model tag entered by the user.
func _on_custom_pull_pressed() -> void:
	var tag: String = _custom_pull_edit.text.strip_edges()
	if tag.is_empty():
		_has_custom_pull_status = true
		_pull_status_label.text = Loc.t("enter_model_tag_hint")
		return
	_start_pull_ui(tag)


## Starts pulling a recommended catalog model tag.
func _on_pull_catalog_model(model_tag: String) -> void:
	_start_pull_ui(model_tag)


## Initializes progress UI and triggers `AIBackend.pull_ollama_model`.
func _start_pull_ui(model_tag: String) -> void:
	_pull_progress_bar.value = 0.0
	_has_custom_pull_status = true
	_pull_status_label.text = Loc.t("pulling_fmt") % model_tag
	_cancel_pull_btn.disabled = false
	AIBackend.pull_ollama_model(model_tag)


## Cancels an active Ollama pull stream.
func _on_cancel_pull_pressed() -> void:
	AIBackend.cancel_ollama_pull()
	_cancel_pull_btn.disabled = true
	_has_custom_pull_status = true
	_pull_status_label.text = Loc.t("pull_cancelled")


## Toggles Gemini API key secret masking.
func _on_show_key_toggled(pressed: bool) -> void:
	_api_key_edit.secret = not pressed
	_show_key_btn.text = Loc.t("hide_btn") if pressed else Loc.t("show_btn")


## Saves Gemini API key to `user://settings.cfg`.
func _on_save_key_pressed() -> void:
	DataStore.gemini_api_key = _api_key_edit.text.strip_edges()
	DataStore.save_settings()
	_has_custom_test_status = true
	_test_status_label.text = Loc.t("api_key_saved")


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


## Tests the Google AI Studio API key and active/entered Gemini model.
func _on_test_gemini_pressed() -> void:
	var key: String = _api_key_edit.text.strip_edges()
	var model_id: String = _custom_model_edit.text.strip_edges()
	if model_id.is_empty():
		model_id = DataStore.gemini_model
	DataStore.gemini_api_key = key
	DataStore.gemini_model = model_id
	DataStore.save_settings()
	_has_custom_test_status = true
	_test_status_label.text = Loc.t("testing_model_fmt") % model_id
	AIBackend.test_gemini_connection(key, model_id)


## Updates daemon connectivity label when Ollama status probe returns.
func _on_ollama_status_changed(connected: bool, error_message: String) -> void:
	_daemon_state = 1 if connected else 0
	_daemon_error = error_message
	_refresh_daemon_status_label()
	if connected:
		_daemon_status_label.modulate = Color(0.45, 0.88, 0.58, 1.0)
	else:
		_daemon_status_label.modulate = Color(0.95, 0.55, 0.45, 1.0)


## Refreshes installed model dropdown and catalog badges when `/api/tags` completes.
func _on_models_loaded(models: Array[String]) -> void:
	_installed_models = models.duplicate()
	_refresh_installed_dropdown()
	_rebuild_narrative_catalog()


## Updates model pull progress bar during streaming `/api/pull`.
func _on_model_pull_progress(model: String, status: String, pct: float) -> void:
	_pull_progress_bar.value = clampf(pct, 0.0, 100.0)
	_has_custom_pull_status = true
	_pull_status_label.text = "%s: %s (%.0f%%)" % [model, status, pct]


## Finalizes model pull UI and refreshes installed tags on success.
func _on_model_pull_finished(model: String, success: bool, error_message: String) -> void:
	_cancel_pull_btn.disabled = true
	_has_custom_pull_status = true
	if success:
		_pull_progress_bar.value = 100.0
		_pull_status_label.text = Loc.t("pulled_ok_fmt") % model
		AIBackend.check_ollama_connection()
	else:
		_pull_status_label.text = Loc.t("pull_failed_fmt") % [model, error_message]


## Updates active provider UI when changed externally.
func _on_provider_changed(_provider: String, _model: String) -> void:
	_sync_provider_ui()


## Displays Gemini connection test result.
func _on_gemini_test_completed(success: bool, message: String) -> void:
	_has_custom_test_status = true
	_test_status_label.text = message
	if success:
		_test_status_label.modulate = Color(0.45, 0.88, 0.58, 1.0)
	else:
		_test_status_label.modulate = Color(0.95, 0.55, 0.45, 1.0)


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
	_export_dir_dialog.popup_centered()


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


## Refreshes localized EN/RU labels when global language toggles.
func _on_language_changed(_lang_code: String) -> void:
	_apply_localization()
	_populate_hardware_readout()
	_sync_provider_ui()
	_rebuild_narrative_catalog()
	_refresh_installed_dropdown()
