## Headless unit tests for Offline Mode, Stage 3 Copy Prompt, QuickStart guidance,
## AI Settings panel reordering, and offline Ollama pull gating.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _ran: bool = false

var _events: Node = null
var _data_store: Node = null
var _ai_backend: Node = null


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_data_store = root.get_node_or_null("DataStore")
	_ai_backend = root.get_node_or_null("AIBackend")


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== Offline Mode & AI Settings Unit Tests ===")
	_check(_events != null and _data_store != null and _ai_backend != null, "Autoloads present")
	if _events != null and _data_store != null and _ai_backend != null:
		var saved_settings: String = ""
		var had_settings: bool = FileAccess.file_exists("user://settings.cfg")
		if had_settings:
			saved_settings = FileAccess.get_file_as_string("user://settings.cfg")
		var saved_lang: String = str(_data_store.get(&"language"))
		var saved_provider: String = str(_data_store.get(&"provider"))

		_test_clean_install_and_existing_config()
		_test_set_provider_offline_and_active_model()
		_test_ai_backend_offline_guard()
		_test_main_status_badge_and_startup_probe()
		_test_quick_start_panel_localization()
		_test_beat_studio_copy_prompt_and_offline_start_writing()
		_test_offline_repair_budget_and_copy_workflows()
		_test_manual_sync_to_beats_and_bible()
		_test_ai_settings_layout_offline_btn_and_pull_gating()

		# Restore settings.cfg and in-memory state cleanly.
		if had_settings:
			var wf: FileAccess = FileAccess.open("user://settings.cfg", FileAccess.WRITE)
			if wf != null:
				wf.store_string(saved_settings)
				wf.close()
			_data_store.call(&"_load_settings")
		else:
			_data_store.set(&"language", saved_lang)
			_data_store.set(&"provider", saved_provider)
			_data_store.call(&"save_settings")

	print("=== Offline Mode & AI Settings Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		print("[FAIL] %s" % msg)


func _test_clean_install_and_existing_config() -> void:
	var cfg_global: String = ProjectSettings.globalize_path("user://settings.cfg")
	if FileAccess.file_exists("user://settings.cfg"):
		DirAccess.remove_absolute(cfg_global)
	_data_store.set(&"provider", "ollama")
	_data_store.call(&"_load_settings")
	_check(
		str(_data_store.get(&"provider")) == "offline",
		"Clean install (no settings.cfg) defaults DataStore.provider to 'offline'"
	)
	_check(
		str(_data_store.call(&"get_active_model")) == "",
		"Offline mode get_active_model() returns empty string"
	)

	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("ai", "provider", "ollama")
	cfg.set_value("ai", "ollama_model", "gemma4:e4b")
	cfg.save("user://settings.cfg")
	_data_store.set(&"provider", "offline")
	_data_store.call(&"_load_settings")
	_check(
		str(_data_store.get(&"provider")) == "ollama",
		"Existing settings.cfg with provider='ollama' preserves Ollama"
	)


func _test_set_provider_offline_and_active_model() -> void:
	var emitted: Array[String] = []
	var on_prov: Callable = func(p: String, m: String) -> void:
		emitted.append("%s:%s" % [p, m])
	_events.connect(&"provider_changed", on_prov)
	_data_store.call(&"set_provider", "offline")
	_events.disconnect(&"provider_changed", on_prov)

	_check(
		str(_data_store.get(&"provider")) == "offline"
		and str(_data_store.call(&"get_active_model")) == ""
		and emitted.size() == 1
		and emitted[0] == "offline:",
		"DataStore.set_provider('offline') persists and emits provider_changed('offline', '')"
	)

	_data_store.call(&"_load_settings")
	_check(
		str(_data_store.get(&"provider")) == "offline",
		"DataStore._load_settings() round-trips saved 'offline' provider"
	)


func _test_ai_backend_offline_guard() -> void:
	_data_store.call(&"set_provider", "offline")
	_data_store.call(&"set_language", "en")
	var errors: Array[String] = []
	var on_err: Callable = func(msg: String) -> void:
		errors.append(msg)
	_events.connect(&"generation_error", on_err)
	_ai_backend.call(&"generate_from_prompts", "sys", "user", 0.7)
	_events.disconnect(&"generation_error", on_err)

	var ollama_node: Node = _ai_backend.get(&"ollama") as Node
	var is_streaming: bool = bool(ollama_node.call(&"is_streaming")) if ollama_node != null else false
	_check(
		errors.size() == 1
		and errors[0] == Loc.t("ai_offline_mode_error")
		and not is_streaming,
		"AIBackend.generate_from_prompts() in offline mode emits localized error without streaming"
	)


func _test_main_status_badge_and_startup_probe() -> void:
	_data_store.call(&"set_provider", "offline")
	_data_store.call(&"set_language", "en")
	var main_packed: PackedScene = ResourceLoader.load("res://scenes/main.tscn") as PackedScene
	_check(main_packed != null, "main.tscn loads for status badge check")
	if main_packed == null:
		return
	var main_node: Node = main_packed.instantiate()
	root.add_child(main_node)

	var status_btn: Button = main_node.get(&"_ai_status_btn") as Button
	var badge_color: Color = (
		status_btn.get_theme_color(&"font_color") if status_btn != null else Color.BLACK
	)
	var ollama_node: Node = _ai_backend.get(&"ollama") as Node
	var tags_http: HTTPRequest = (
		ollama_node.get(&"_tags_http") as HTTPRequest if ollama_node != null else null
	)
	var probe_active: bool = (
		tags_http != null and tags_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED
	)
	_check(
		status_btn != null
		and status_btn.text.contains(Loc.t("status_pill_offline_mode"))
		and badge_color.is_equal_approx(ThemeBuilder.TEXT_MUTED)
		and status_btn.tooltip_text.contains(Loc.t("open_ai_settings_btn")),
		"MainController renders muted Offline Mode pill with ThemeBuilder.TEXT_MUTED and tooltip"
	)
	_check(
		not probe_active,
		"MainController skips startup Ollama TCP probe when provider == 'offline'"
	)

	# Switch to ollama and verify badge color switches to STATUS_ERR when offline.
	_data_store.call(&"set_provider", "ollama")
	main_node.set(&"_ollama_readiness", 0)
	main_node.call(&"_update_status_badge")
	var err_color: Color = status_btn.get_theme_color(&"font_color")
	_check(
		err_color.is_equal_approx(ThemeBuilder.STATUS_ERR)
		and status_btn.text.contains(Loc.t("status_pill_offline")),
		"MainController renders STATUS_ERR when provider == 'ollama' and daemon is offline"
	)

	root.remove_child(main_node)
	main_node.free()


func _test_quick_start_panel_localization() -> void:
	var pt_packed: PackedScene = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn") as PackedScene
	_check(pt_packed != null, "projects_tab.tscn loads for QuickStart check")
	if pt_packed == null:
		return
	_data_store.call(&"set_language", "en")
	var pt: Node = pt_packed.instantiate()
	root.add_child(pt)
	var body_lbl: Label = pt.get(&"_quick_start_body") as Label
	var en_txt: String = body_lbl.text if body_lbl != null else ""
	_check(
		en_txt.to_lower().contains("offline") and en_txt.to_lower().contains("optional"),
		"QuickStartPanel EN copy states offline tabs and optional AI"
	)
	_data_store.call(&"set_language", "ru")
	var ru_txt: String = body_lbl.text if body_lbl != null else ""
	_check(
		ru_txt.to_lower().contains("офлайн") and ru_txt.to_lower().contains("не обязателен"),
		"QuickStartPanel RU copy states offline tabs and optional AI"
	)
	_data_store.call(&"set_language", "en")
	root.remove_child(pt)
	pt.free()


func _test_beat_studio_copy_prompt_and_offline_start_writing() -> void:
	_data_store.call(&"set_provider", "offline")
	_data_store.call(&"set_language", "en")
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created_v: Variant = _data_store.call(
		&"create_project", "Offline Copy Prompt Test", 3, 3, 4, "Test mission"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		_check(false, "Temp project created for Beat Studio Copy Prompt test")
		return
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["story_text"] = "Existing manual draft in StoryOutput."
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_cp1", "seq_code": "0100", "custom_title": "Signal Relay",
		"beat_ids": [1], "notes": "Check relay panel.", "locked": false
	}
	_data_store.call(&"save_project", proj_id, proj, "", "")
	_data_store.call(&"set_active_project", proj_id)

	var bs_packed: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	)
	var bs: Node = bs_packed.instantiate()
	root.add_child(bs)

	var prompt_edit: TextEdit = bs.get(&"_prompt_edit") as TextEdit
	var copy_prompt_btn: Button = bs.get(&"_copy_prompt_btn") as Button
	var start_btn: Button = bs.get(&"_start_writing_btn") as Button
	var status_lbl: Label = bs.get(&"_status_label") as Label
	var open_settings_btn: Button = bs.get(&"_open_settings_btn") as Button
	var story_out: TextEdit = bs.get(&"_story_output") as TextEdit

	_check(
		copy_prompt_btn != null
		and copy_prompt_btn.has_theme_stylebox_override(&"normal")
		and start_btn != null
		and not start_btn.has_theme_stylebox_override(&"normal"),
		"Stage 3 highlights CopyPromptBtn and demotes StartWritingBtn in Offline Mode"
	)

	# Empty PromptEdit should be rebuilt and copied when Copy Prompt is pressed.
	prompt_edit.text = ""
	bs.call(&"_on_copy_prompt_pressed")
	var rebuilt_len: int = prompt_edit.text.length()
	_check(
		rebuilt_len > 0
		and status_lbl.text.contains(str(rebuilt_len)),
		"CopyPromptBtn rebuilds empty PromptEdit and updates _status_label with character count"
	)

	# CopyBtn in OutputToolbar still copies StoryOutput text, not PromptEdit.
	bs.call(&"_on_copy_pressed")
	_check(
		status_lbl.text.contains(str("Existing manual draft in StoryOutput.".length())),
		"OutputToolbar CopyBtn continues to copy StoryOutput text unchanged"
	)

	# Clicking StartWritingBtn in Offline Mode shows inline hint & OpenSettingsBtn without wiping draft.
	open_settings_btn.visible = false
	bs.call(&"_on_start_writing_pressed")
	_check(
		status_lbl.text == Loc.t("status_offline_start_writing_hint")
		and open_settings_btn.visible
		and story_out.text == "Existing manual draft in StoryOutput.",
		"StartWritingBtn in Offline Mode shows inline hint, reveals OpenSettingsBtn, and keeps draft"
	)

	root.remove_child(bs)
	bs.free()
	_data_store.call(&"delete_project", proj_id)
	_data_store.call(&"set_active_project", prev_active)


func _test_ai_settings_layout_offline_btn_and_pull_gating() -> void:
	_data_store.call(&"set_provider", "offline")
	_data_store.call(&"set_language", "en")
	var ai_packed: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn") as PackedScene
	)
	_check(ai_packed != null, "ai_settings_tab.tscn loads for layout and pull gating checks")
	if ai_packed == null:
		return
	var tab: Control = ai_packed.instantiate() as Control
	tab.visible = false
	root.add_child(tab)

	var main_vbox: VBoxContainer = tab.get_node("MainScroll/MainVBox") as VBoxContainer
	var idx_provider: int = main_vbox.get_node("ProviderPanel").get_index()
	var idx_split: int = main_vbox.get_node("SplitRow").get_index()
	var idx_general: int = main_vbox.get_node("GeneralPanel").get_index()
	var idx_gen: int = main_vbox.get_node("GenerationPanel").get_index()
	_check(
		idx_provider < idx_split and idx_split < idx_general and idx_general < idx_gen,
		"AI Settings places ProviderPanel and SplitRow above GeneralPanel and GenerationPanel"
	)

	var offline_btn: Button = tab.get(&"_offline_mode_btn") as Button
	var active_lbl: Label = tab.get(&"_active_model_label") as Label
	_check(
		offline_btn != null
		and offline_btn.button_pressed
		and active_lbl.text == Loc.t("active_provider_offline"),
		"AI Settings OfflineModeBtn is active and displays localized offline label"
	)

	# Simulate daemon offline -> catalog Pull buttons and CustomPullBtn must be disabled.
	tab.call(&"_on_ollama_status_changed", false, "Connection refused")
	var custom_pull_btn: Button = tab.get(&"_custom_pull_btn") as Button
	var catalog_vbox: VBoxContainer = tab.get(&"_catalog_vbox") as VBoxContainer
	var pull_btns_found: int = 0
	var all_pull_disabled: bool = true
	for card: Node in catalog_vbox.get_children():
		for b_node: Node in card.find_children("*", "Button", true, false):
			if b_node is Button and bool((b_node as Button).get_meta(&"is_pull_btn", false)):
				pull_btns_found += 1
				if not (b_node as Button).disabled or (b_node as Button).tooltip_text.is_empty():
					all_pull_disabled = false
	_check(
		custom_pull_btn.disabled
		and not custom_pull_btn.tooltip_text.is_empty()
		and pull_btns_found > 0
		and all_pull_disabled,
		"All catalog Pull buttons and CustomPullBtn are disabled with tooltip when Ollama is offline"
	)

	# Calling _start_pull_ui while offline must NOT invoke OllamaClient.pull_model().
	var cancel_btn: Button = tab.get(&"_cancel_pull_btn") as Button
	var ollama_node: Node = _ai_backend.get(&"ollama") as Node
	var was_pulling: bool = bool(ollama_node.call(&"is_pulling")) if ollama_node != null else false
	tab.call(&"_start_pull_ui", "gemma4:e4b")
	var now_pulling: bool = bool(ollama_node.call(&"is_pulling")) if ollama_node != null else false
	_check(
		not was_pulling and not now_pulling and cancel_btn.disabled,
		"_start_pull_ui() guards against offline daemon and does not invoke OllamaClient.pull_model()"
	)

	# Simulate daemon online -> pull buttons re-enable automatically.
	tab.call(&"_on_ollama_status_changed", true, "")
	var all_pull_enabled: bool = true
	for card: Node in catalog_vbox.get_children():
		for b_node: Node in card.find_children("*", "Button", true, false):
			if b_node is Button and bool((b_node as Button).get_meta(&"is_pull_btn", false)):
				if (b_node as Button).disabled:
					all_pull_enabled = false
	_check(
		not custom_pull_btn.disabled and all_pull_enabled,
		"Catalog Pull buttons and CustomPullBtn re-enable automatically when Ollama connects"
	)

	root.remove_child(tab)
	tab.free()


func _test_offline_repair_budget_and_copy_workflows() -> void:
	const RepairBuilderCls = preload("res://scripts/ai/repair_prompt_builder.gd")
	_check(
		RepairBuilderCls.get_safe_draft_char_limit("offline", 4096)
		== RepairBuilderCls.CLOUD_REPAIR_MAX_DRAFT_CHARS,
		"RepairPromptBuilder.get_safe_draft_char_limit('offline', 4096) uses cloud limit"
	)

	_data_store.call(&"set_provider", "offline")
	_data_store.call(&"set_language", "en")
	var errors: Array[String] = []
	var on_err: Callable = func(msg: String) -> void:
		errors.append(msg)
	_events.connect(&"generation_error", on_err)

	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created_v: Variant = _data_store.call(
		&"create_project", "Offline Parity Test", 3, 3, 4, "Test mission for offline copy"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		_events.disconnect(&"generation_error", on_err)
		_check(false, "Temp project created for offline parity workflows")
		return
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	ch0["story_text"] = "And then the hero walked in. And then they left."
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_op1", "seq_code": "0100", "custom_title": "Relay Breach",
		"beat_ids": [1], "notes": "Inspect the relay room.", "locked": false
	}
	var script_d: Dictionary = proj.get("script", {})
	var beat_scripts: Dictionary = script_d.get("beat_scripts", {})
	beat_scripts["%s::b_op1" % str(ch0.get("id", ""))] = "```\nNo heading here.\n```"
	script_d["beat_scripts"] = beat_scripts
	proj["script"] = script_d
	_data_store.call(&"save_project", proj_id, proj, "", "")
	_data_store.call(&"set_active_project", proj_id)

	var bs_packed: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	)
	var bs: Node = bs_packed.instantiate()
	root.add_child(bs)

	var pitch_btn: Button = bs.get(&"_pitch_beats_btn") as Button
	var story_out: TextEdit = bs.get(&"_story_output") as TextEdit
	var cont_ui: Dictionary = bs.get(&"_continuity_ui") as Dictionary
	var recap_btn: Button = cont_ui.get("summarize_btn") as Button
	var diag_bs: Node = bs.get(&"_diag_panel") as Node
	var bs_fix_btn: Button = diag_bs.get(&"_fix_ai_btn") as Button if diag_bs != null else null

	_check(
		pitch_btn != null and pitch_btn.text == Loc.t("stage1_pitch_beats_offline_btn")
		and recap_btn != null and recap_btn.text == Loc.t("chapter_continuity_copy_prompt_btn")
		and bs_fix_btn != null and bs_fix_btn.text == Loc.t("val_copy_repair_prompt_btn"),
		"Offline Mode relabels Pitch Beats, Chapter Recap, and Beat Studio Fix with AI buttons"
	)

	var orig_story: String = story_out.text
	bs.call(&"_on_pitch_beats_pressed")
	_check(
		story_out.text == orig_story and story_out.editable and errors.is_empty(),
		"Offline Pitch Beats copies prompt without clearing/locking StoryOutput or emitting error"
	)

	bs.call(&"_on_summarize_recap_pressed")
	_check(
		errors.is_empty(),
		"Offline Summarize Recap copies prompt without emitting ai_offline_mode_error"
	)

	bs.call(&"_run_story_diagnostics")
	bs.call(&"_on_fix_story_with_ai_pressed")
	_check(
		story_out.text == orig_story and errors.is_empty(),
		"Offline Beat Studio Fix with AI copies repair prompt and preserves StoryOutput"
	)

	var sp_packed: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	)
	var sp: Node = sp_packed.instantiate()
	root.add_child(sp)

	var sp_draft_btn: Button = sp.get(&"_ai_draft_btn") as Button
	var sp_copy_btn: Button = sp.get(&"_copy_prompt_btn") as Button
	var sp_send_btn: Button = sp.get(&"_send_edited_prompt_btn") as Button
	var sp_edit: CodeEdit = sp.get(&"_script_edit") as CodeEdit
	var sp_diag: Node = sp.get(&"_diag_panel") as Node
	var sp_fix_btn: Button = sp_diag.get(&"_fix_ai_btn") as Button if sp_diag != null else null

	_check(
		sp_draft_btn != null and sp_draft_btn.text == Loc.t("script_copy_prompt_btn")
		and sp_copy_btn != null and sp_copy_btn.has_theme_stylebox_override(&"normal")
		and sp_send_btn != null and sp_send_btn.text == Loc.t("script_copy_edited_prompt_btn")
		and sp_fix_btn != null and sp_fix_btn.text == Loc.t("val_copy_repair_prompt_btn"),
		"Offline Mode relabels Screenplay AI Draft, Send Edited Prompt, Copy Prompt, and Fix with AI"
	)

	var orig_script: String = sp_edit.text
	sp.call(&"_on_ai_draft_pressed")
	sp.call(&"_on_send_edited_prompt_pressed")
	sp.call(&"_on_copy_prompt_pressed")
	sp.call(&"_run_fountain_diagnostics", sp_edit.text)
	sp.call(&"_on_fix_fountain_with_ai_pressed")
	_check(
		sp_edit.text == orig_script and errors.is_empty(),
		"Offline Screenplay Draft, Edited Prompt, Copy Prompt, and Repair emit no errors"
	)

	# Switching provider to gemini restores live AI labels and clears offline prominence.
	_data_store.call(&"set_provider", "gemini")
	_check(
		pitch_btn.text == Loc.t("stage1_pitch_beats_btn")
		and recap_btn.text == Loc.t("chapter_continuity_ai_btn")
		and bs_fix_btn.text == Loc.t("val_fix_ai_btn")
		and sp_draft_btn.text == Loc.t("script_ai_draft_btn")
		and not sp_copy_btn.has_theme_stylebox_override(&"normal")
		and sp_send_btn.text == Loc.t("script_ai_draft_prompt_btn")
		and sp_fix_btn.text == Loc.t("val_fix_ai_btn"),
		"Switching to live AI provider restores labels, tooltips, and prominence across all panels"
	)

	_data_store.call(&"set_provider", "offline")
	_events.disconnect(&"generation_error", on_err)
	root.remove_child(sp)
	sp.free()
	root.remove_child(bs)
	bs.free()
	_data_store.call(&"delete_project", proj_id)
	_data_store.call(&"set_active_project", prev_active)


func _test_manual_sync_to_beats_and_bible() -> void:
	_data_store.call(&"set_provider", "offline")
	_data_store.call(&"set_language", "en")
	var prev_active: String = str(_data_store.get(&"active_project_id"))
	var created_v: Variant = _data_store.call(
		&"create_project", "Manual Sync Test", 3, 3, 4, "Manual sync test mission"
	)
	var proj: Dictionary = created_v if created_v is Dictionary else {}
	var proj_id: String = str(proj.get("id", ""))
	if proj_id.is_empty():
		_check(false, "Temp project created for manual sync test")
		return
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	((ch0["matrix"] as Dictionary)["cells"] as Dictionary)["a0_r0_c0"] = {
		"beat_uid": "b_ms1", "seq_code": "0100", "custom_title": "Opening",
		"beat_ids": [1], "notes": "", "locked": false
	}
	_data_store.call(&"save_project", proj_id, proj, "", "")
	_data_store.call(&"set_active_project", proj_id)

	var bs_packed: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	)
	var bs: Node = bs_packed.instantiate()
	root.add_child(bs)

	var sync_bs_btn: Button = bs.get(&"_sync_to_bible_btn") as Button
	var story_out: TextEdit = bs.get(&"_story_output") as TextEdit
	var bs_status: Label = bs.get(&"_status_label") as Label
	var bs_dialog: Node = bs.get(&"_review_dialog") as Node

	story_out.text = "Plain text without any beat markers or characters."
	bs.call(&"_on_sync_to_bible_pressed")
	_check(
		sync_bs_btn != null and bs_status.text == Loc.t("postgen_sync_no_proposals"),
		"Beat Studio Sync to Beats/Bible reports clear status when no proposals exist"
	)

	story_out.text = "SEQ. 0100 - Opening\nINT. SIGNAL BUNKER - NIGHT\n\nAGENT VERA\nSignal locked."
	bs.call(&"_on_sync_to_bible_pressed")
	var bs_props: Dictionary = bs.get(&"_pending_proposals") as Dictionary
	_check(
		not bs_props.is_empty() and bs_dialog != null,
		"Beat Studio Sync to Beats/Bible extracts proposals from pasted treatment"
	)
	if bs_dialog != null and bs_dialog is Window:
		(bs_dialog as Window).hide()

	var sp_packed: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	)
	var sp: Node = sp_packed.instantiate()
	root.add_child(sp)

	var sync_sp_btn: Button = sp.get(&"_sync_to_bible_btn") as Button
	var sp_edit: CodeEdit = sp.get(&"_script_edit") as CodeEdit
	var sp_status: Label = sp.get(&"_status_lbl") as Label
	var sp_dialog: Node = sp.get(&"_review_dialog") as Node

	sp_edit.text = "Just an action line with no speakers or headings."
	sp.call(&"_on_sync_to_bible_pressed")
	_check(
		sync_sp_btn != null and sp_status.text == Loc.t("postgen_sync_no_proposals"),
		"Screenplay Sync to Beats/Bible reports clear status when no proposals exist"
	)

	sp_edit.text = "INT. OLD WATCHTOWER - NIGHT\n\nINSPECTOR KROK\nWe found the cipher."
	sp.call(&"_on_sync_to_bible_pressed")
	var sp_props: Dictionary = sp.get(&"_pending_proposals") as Dictionary
	_check(
		not sp_props.is_empty() and sp_dialog != null,
		"Screenplay Sync to Beats/Bible extracts unregistered speakers/locations from pasted Fountain"
	)
	if sp_dialog != null and sp_dialog is Window:
		(sp_dialog as Window).hide()

	root.remove_child(sp)
	sp.free()
	root.remove_child(bs)
	bs.free()
	_data_store.call(&"delete_project", proj_id)
	_data_store.call(&"set_active_project", prev_active)
