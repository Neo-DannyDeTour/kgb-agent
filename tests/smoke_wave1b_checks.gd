## Wave 1B verification helpers (media fallback, onboarding, AI setup & recovery) for smoke tests.
extends RefCounted

## Project schema v2 helper preload.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Starter project & OS locale detection helper preload.
const StarterProjectLoaderCls = preload("res://scripts/data/starter_project_loader.gd")

## Pure secret store and hardware probe preloads for v2.2 checks.
const HardwareProbeCls = preload("res://scripts/ai/hardware_probe.gd")
const SecretStoreCls = preload("res://scripts/data/secret_store.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")

## Provider settings property names round-tripped and restored during testing.
const PROVIDER_PROPS: Array[String] = [
	"provider", "ollama_model", "gemini_model", "gemini_api_key",
	"claude_model", "claude_api_key", "openai_model", "openai_api_key",
	"custom_base_url", "custom_api_key", "custom_model", "custom_preset_name"
]


## Executes all Wave 1B checks.
static func run_all(root: Node, data_store: Node, check_fn: Callable) -> void:
	_test_media_fallback_and_video_linker(root, data_store, check_fn)
	_test_onboarding_and_autosave(root, data_store, check_fn)
	_test_ai_setup_and_recovery_v22(root, data_store, check_fn)
	_test_ollama_readiness_and_auto_activate(root, data_store, check_fn)
	_test_dpi_scale_and_bounds(root, data_store, check_fn)
	_test_text_edit_focus_traversal(root, check_fn)


## Verifies creator-friendly media fallbacks, capability checks, and breakdown video linker UI.
static func _test_media_fallback_and_video_linker(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var loc_res: Variant = ResourceLoader.load("res://scripts/ui/loc.gd")
	var loc_gd: GDScript = loc_res if loc_res is GDScript else null
	check_fn.call(loc_gd != null, "Loc script loads for media fallback checks")
	if loc_gd != null:
		for key: String in [
			"ffmpeg_missing_fallback", "ffmpeg_unavailable", "ffmpeg_init_failed",
			"video_none_readonly_yt", "video_none_readonly", "watch_yt_fallback_btn",
			"link_local_video_btn", "link_video_dialog_title", "link_video_ok_btn",
			"linked_video_fmt", "link_video_failed", "local_video_missing_no_yt_hint"
		]:
			var en_s: String = str(loc_gd.call(&"t", key, "en"))
			var ru_s: String = str(loc_gd.call(&"t", key, "ru"))
			var no_dev: bool = (
				not en_s.contains("GDExtension") and not en_s.contains("addons/ffmpeg/")
				and not ru_s.contains("GDExtension") and not ru_s.contains("addons/ffmpeg/")
			)
			check_fn.call(
				not en_s.is_empty() and en_s != key and not ru_s.is_empty()
				and ru_s != en_s and no_dev,
				"Loc media fallback key '%s' is localized and creator-friendly" % key
			)

	var has_ff: bool = bool(data_store.call(&"is_inline_video_supported"))
	check_fn.call(
		has_ff == ClassDB.class_exists(&"FFmpegVideoStream"),
		"DataStore.is_inline_video_supported matches ClassDB"
	)
	check_fn.call(
		not bool(data_store.call(&"clip_file_exists", "")),
		"DataStore.clip_file_exists('') returns false"
	)
	check_fn.call(
		not bool(data_store.call(&"can_play_clip_locally", "res://assets/clips/__missing__.mp4")),
		"DataStore.can_play_clip_locally returns false for missing file"
	)

	var vp_res: Resource = ResourceLoader.load("res://scenes/ui/video_clip_player.tscn")
	if vp_res is PackedScene:
		var vp_packed: PackedScene = vp_res
		var vp: Node = vp_packed.instantiate()
		root.add_child(vp)
		vp.call(&"set_allow_custom_drop", false)
		vp.call(&"load_clip", "", {"source_url": "https://www.youtube.com/watch?v=test"})
		var fb_lbl: Label = vp.get_node_or_null("MainVBox/VideoFrame/FallbackOverlay/FallbackLabel")
		var fb_btn: Button = vp.get_node_or_null(
			"MainVBox/VideoFrame/FallbackOverlay/FallbackActionBtn"
		)
		check_fn.call(
			fb_lbl != null and not fb_lbl.text.contains("Drop an MP4")
			and fb_btn != null and fb_btn.visible,
			"VideoClipPlayer readonly empty state hides drop prompt and shows YouTube button"
		)
		root.remove_child(vp)
		vp.free()

	var te_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if te_res is PackedScene:
		var te_packed: PackedScene = te_res
		var te: Node = te_packed.instantiate()
		root.add_child(te)
		var link_btn: Button = te.get_node_or_null("TopToolbar/LinkVideoBtn")
		var link_dlg: FileDialog = te.get_node_or_null("LinkVideoDialog")
		var yt_btn: Button = te.get_node_or_null("TopToolbar/YouTubeBtn")
		check_fn.call(
			link_btn != null and link_dlg != null and yt_btn != null,
			"BeatTimelineEditor has LinkVideoBtn, LinkVideoDialog, and YouTubeBtn"
		)
		te.call(&"_load_breakdown_by_id", "journey")
		check_fn.call(
			yt_btn != null and yt_btn.disabled and not yt_btn.tooltip_text.is_empty(),
			"BeatTimelineEditor disables YouTubeBtn with tooltip for journey breakdown"
		)
		root.remove_child(te)
		te.free()


## Verifies OS locale mapping, bilingual starter project, ProjectsTab presets, and BeatStudio draft.
static func _test_onboarding_and_autosave(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	check_fn.call(
		StarterProjectLoaderCls.detect_locale_language("ru_RU") == "ru"
		and StarterProjectLoaderCls.detect_locale_language("ru") == "ru"
		and StarterProjectLoaderCls.detect_locale_language("en_US") == "en"
		and StarterProjectLoaderCls.detect_locale_language("de_DE") == "en",
		"StarterProjectLoader maps ru* locales to 'ru' and others to 'en'"
	)
	var en_starter: Dictionary = StarterProjectLoaderCls.build_starter_project("en")
	var ru_starter: Dictionary = StarterProjectLoaderCls.build_starter_project("ru")
	var en_bible_v: Variant = en_starter.get("bible")
	var en_bible: Dictionary = en_bible_v if en_bible_v is Dictionary else {}
	var en_scr_v: Variant = en_starter.get("script")
	var en_scr: Dictionary = en_scr_v if en_scr_v is Dictionary else {}
	var en_bs_v: Variant = en_scr.get("beat_scripts")
	var en_bs: Dictionary = en_bs_v if en_bs_v is Dictionary else {}
	check_fn.call(
		not en_starter.is_empty() and not ru_starter.is_empty()
		and str(en_starter.get("title", "")) != str(ru_starter.get("title", ""))
		and ProjectSchemaCls.count_total_beats(en_starter) >= 6
		and not str(en_bible.get("world", "")).is_empty()
		and en_bs.size() >= 6,
		"Bilingual starter_project.json builds valid EN/RU V2 projects with beats and scripts"
	)
	var loc_res: Variant = ResourceLoader.load("res://scripts/ui/loc.gd")
	var loc_gd: GDScript = loc_res if loc_res is GDScript else null
	var hint_en: String = str(loc_gd.call(&"t", "no_projects_hint", "en")) if loc_gd != null else ""
	var hint_ru: String = str(loc_gd.call(&"t", "no_projects_hint", "ru")) if loc_gd != null else ""
	check_fn.call(
		hint_en.to_lower().contains("left") and not hint_en.to_lower().contains("above")
		and hint_ru.to_lower().contains("слева") and not hint_ru.to_lower().contains("выше"),
		"Loc.t('no_projects_hint') matches side-by-side layout in EN and RU"
	)

	var proj_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if proj_res is PackedScene:
		var pt: Node = (proj_res as PackedScene).instantiate()
		root.add_child(pt)
		var dims: Control = pt.find_child("DimsGrid", true, false) as Control
		var preset_opt: OptionButton = (
			pt.find_child("StructurePresetOption", true, false) as OptionButton
		)
		var qs_panel: Control = pt.find_child("QuickStartPanel", true, false) as Control
		var acts_spin: SpinBox = pt.find_child("ActsSpin", true, false) as SpinBox
		check_fn.call(
			dims != null and not dims.visible and preset_opt != null and preset_opt.item_count >= 4
			and qs_panel != null,
			"ProjectsTab hides DimsGrid by default and exposes presets + QuickStartPanel"
		)
		if preset_opt != null and acts_spin != null:
			preset_opt.select(0)
			pt.call(&"_on_preset_selected", 0)
			check_fn.call(int(acts_spin.value) == 1, "Short Slice preset sets ActsSpin == 1")
			var custom_idx: int = preset_opt.item_count - 1
			preset_opt.select(custom_idx)
			pt.call(&"_on_preset_selected", custom_idx)
			check_fn.call(dims != null and dims.visible, "Custom preset expands DimsGrid")
		root.remove_child(pt)
		pt.free()

	var prev_active: String = str(data_store.get(&"active_project_id"))
	data_store.call(&"set_active_project", "")
	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if bs_res is PackedScene:
		var bs: Node = (bs_res as PackedScene).instantiate()
		root.add_child(bs)
		bs.call(&"_append_rolled_to_bank", 2, false)
		var draft_id: String = str(data_store.get(&"active_project_id"))
		check_fn.call(
			not draft_id.is_empty()
			and not (data_store.call(&"load_project", draft_id) as Dictionary).is_empty(),
			"BeatStudioTab auto-creates and activates persisted draft project on first edit"
		)
		if not draft_id.is_empty():
			data_store.call(&"delete_project", draft_id)
		root.remove_child(bs)
		bs.free()
	data_store.call(&"set_active_project", prev_active)


## Verifies v2.2 AI presets, reasoning payloads, OS helpers, hardware probes, secrets, and CTAs.
static func _test_ai_setup_and_recovery_v22(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var oai_res: Resource = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	var oai_ok: bool = false
	if oai_res is GDScript:
		var oai_gd: GDScript = oai_res
		var o3_p: Dictionary = oai_gd.call(&"build_chat_payload", "openai", "o3-mini", "sys", "usr", 0.7)
		var o1_p: Dictionary = oai_gd.call(&"build_chat_payload", "openai", "o1", "sys", "usr", 0.7)
		var gpt_p: Dictionary = oai_gd.call(&"build_chat_payload", "openai", "gpt-4.1", "sys", "usr", 0.7)
		oai_ok = (
			not o3_p.has("temperature")
			and not JSON.stringify(o3_p).contains("\"temperature\"")
			and not o1_p.has("temperature")
			and gpt_p.has("temperature")
		)
	check_fn.call(oai_ok, "OpenAIClient omits temperature for o3-mini/o1 and keeps it for gpt-4.1")

	var set_res: Resource = ResourceLoader.load("res://scripts/tabs/ai_settings_tab.gd")
	var os_cmd_ok: bool = false
	if set_res is GDScript:
		var set_gd: GDScript = set_res
		var lin_cmd: String = str(set_gd.call(&"get_ollama_install_command", "Linux"))
		var mac_cmd: String = str(set_gd.call(&"get_ollama_install_command", "macOS"))
		var win_cmd: String = str(set_gd.call(&"get_ollama_install_command", "Windows"))
		os_cmd_ok = (
			lin_cmd.contains("install.sh")
			and mac_cmd != lin_cmd and not mac_cmd.is_empty()
			and win_cmd != lin_cmd and not win_cmd.is_empty()
		)
	check_fn.call(
		os_cmd_ok,
		"AISettingsTab returns OS-specific Ollama install commands for Linux/macOS/Windows"
	)

	var win_ram: float = HardwareProbeCls.parse_windows_free_mem_gib("8388608\r\n")
	var win_gpu: Dictionary = HardwareProbeCls.parse_windows_gpu_csv(
		"\"Name\",\"AdapterRAM\"\n\"NVIDIA GeForce RTX 4070\",\"4293918720\""
	)
	var mac_ram: float = HardwareProbeCls.parse_macos_vm_stat_gib(
		"Mach Virtual Memory Statistics: (page size of 16384 bytes)\n"
		+ "Pages free: 100000.\nPages inactive: 200000.\nPages speculative: 10000.\n"
	)
	var mac_gpu: Dictionary = HardwareProbeCls.parse_macos_displays_info(
		"Chipset Model: Apple M3 Pro\nType: GPU\n", "", 36.0
	)
	var lin_ram: float = HardwareProbeCls.get_available_ram_gib("Linux")
	check_fn.call(
		lin_ram >= 0.0
		and absf(win_ram - 8.0) < 0.01
		and float(win_gpu.get("vram_gib", -1.0)) > 0.0
		and str(win_gpu.get("backend", "")) == "cuda"
		and mac_ram > 0.0
		and bool(mac_gpu.get("unified_memory", false))
		and str(mac_gpu.get("backend", "")) == "metal"
		and absf(float(mac_gpu.get("vram_gib", -1.0)) - 36.0) < 0.01,
		"HardwareProbe parses RAM and GPU/unified memory across Linux, Windows, and macOS"
	)

	var loc_res: Resource = ResourceLoader.load("res://scripts/ui/loc.gd")
	var loc_ok: bool = false
	if loc_res is GDScript:
		var loc_gd: GDScript = loc_res
		var err_en: String = str(loc_gd.call(&"t", "err_gemini_key_missing", "en"))
		var err_ru: String = str(loc_gd.call(&"t", "err_gemini_key_missing", "ru"))
		var ollama_en: String = str(loc_gd.call(&"t", "err_ollama_unreachable", "en"))
		var ollama_ru: String = str(loc_gd.call(&"t", "err_ollama_unreachable", "ru"))
		loc_ok = (
			err_en != "err_gemini_key_missing" and err_ru != err_en
			and ollama_en != "err_ollama_unreachable" and ollama_ru != ollama_en
		)
	check_fn.call(loc_ok, "Missing-key and Ollama connection errors are localized in EN and RU")

	_test_secret_storage_v22(data_store, check_fn)
	_test_clickable_ctas_v22(root, check_fn)


## Verifies encrypted secrets persistence, plaintext scrubbing, and env var fallbacks.
static func _test_secret_storage_v22(data_store: Node, check_fn: Callable) -> void:
	var backup: Dictionary = {}
	for prop: String in PROVIDER_PROPS:
		backup[prop] = data_store.get(StringName(prop))

	data_store.set(&"gemini_api_key", "gk_secret_test_999")
	data_store.set(&"openai_api_key", "sk_secret_test_888")
	data_store.call(&"save_settings")

	var raw_cfg: ConfigFile = ConfigFile.new()
	var cfg_ok: bool = raw_cfg.load("user://settings.cfg") == OK
	var no_plaintext: bool = (
		cfg_ok
		and not raw_cfg.has_section_key("ai", "gemini_api_key")
		and not raw_cfg.has_section_key("ai", "claude_api_key")
		and not raw_cfg.has_section_key("ai", "openai_api_key")
		and not raw_cfg.has_section_key("ai", "custom_api_key")
	)
	check_fn.call(no_plaintext, "user://settings.cfg contains no plaintext API keys")
	check_fn.call(
		FileAccess.file_exists(SecretStoreCls.SECRETS_PATH),
		"Encrypted user://secrets.cfg exists after save_settings()"
	)

	var raw_bytes: PackedByteArray = FileAccess.get_file_as_bytes(SecretStoreCls.SECRETS_PATH)
	check_fn.call(
		not raw_bytes.get_string_from_ascii().contains("gk_secret_test_999"),
		"user://secrets.cfg does not store API key in plaintext"
	)

	var legacy_cfg: ConfigFile = ConfigFile.new()
	legacy_cfg.set_value("ai", "claude_api_key", "ck_legacy_plain")
	var tmp_sec: String = "user://__smoke_tmp_secrets.cfg"
	if FileAccess.file_exists(tmp_sec):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_sec))
	var mig: Dictionary = SecretStoreCls.load_and_migrate_legacy(legacy_cfg, tmp_sec)
	var mig_keys: Dictionary = mig["keys"] as Dictionary
	check_fn.call(
		bool(mig.get("migrated", false)) and str(mig_keys.get("claude", "")) == "ck_legacy_plain",
		"SecretStore migrates legacy plaintext keys cleanly"
	)

	check_fn.call(
		SecretStoreCls.resolve_key("local_k", "gemini") == "local_k"
		and SecretStoreCls.ENV_KEY_MAP.get("gemini") == "GEMINI_API_KEY"
		and SecretStoreCls.ENV_KEY_MAP.get("claude") == "ANTHROPIC_API_KEY"
		and SecretStoreCls.ENV_KEY_MAP.get("openai") == "OPENAI_API_KEY"
		and SecretStoreCls.ENV_KEY_MAP.get("custom") == "CUSTOM_AI_API_KEY",
		"SecretStore resolves local keys first and maps all 4 provider env vars"
	)

	var had_custom_env: bool = OS.has_environment("CUSTOM_AI_API_KEY")
	var prev_custom_env: String = OS.get_environment("CUSTOM_AI_API_KEY") if had_custom_env else ""
	OS.set_environment("CUSTOM_AI_API_KEY", "cust_env_fallback_999")
	data_store.set(&"custom_api_key", "")
	check_fn.call(
		str(data_store.call(&"get_effective_api_key", "custom")) == "cust_env_fallback_999",
		"DataStore.get_effective_api_key('custom') resolves CUSTOM_AI_API_KEY fallback"
	)
	data_store.set(&"custom_api_key", "cust_local_override_999")
	check_fn.call(
		str(data_store.call(&"get_effective_api_key", "custom")) == "cust_local_override_999",
		"DataStore.get_effective_api_key('custom') prefers local key over CUSTOM_AI_API_KEY"
	)
	if had_custom_env:
		OS.set_environment("CUSTOM_AI_API_KEY", prev_custom_env)
	else:
		OS.unset_environment("CUSTOM_AI_API_KEY")

	for prop: String in PROVIDER_PROPS:
		data_store.set(StringName(prop), backup[prop])
	data_store.call(&"save_settings")


## Verifies top-bar AiStatusBtn and Beat Studio / Screenplay inline OpenSettingsBtn CTAs.
static func _test_clickable_ctas_v22(root: Node, check_fn: Callable) -> void:
	var events_node: Node = root.get_node_or_null("Events")
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if main_res is PackedScene:
		var main_inst: Node = (main_res as PackedScene).instantiate()
		root.add_child(main_inst)
		var status_btn: Button = main_inst.find_child("AiStatusBtn", true, false) as Button
		var tab_cont: TabContainer = main_inst.find_child("TabContainer", true, false) as TabContainer
		var click_ok: bool = false
		if status_btn != null and tab_cont != null:
			status_btn.emit_signal(&"pressed")
			click_ok = (tab_cont.current_tab == 9)
		check_fn.call(click_ok, "Clicking top-bar AiStatusBtn switches immediately to TAB_SETTINGS")
		root.remove_child(main_inst)
		main_inst.free()

	var routed_tabs: Array[int] = []
	var on_switch: Callable = func(idx: int) -> void: routed_tabs.append(idx)
	if events_node != null:
		events_node.connect(&"switch_main_tab", on_switch)

	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if bs_res is PackedScene:
		var bs: Node = (bs_res as PackedScene).instantiate()
		root.add_child(bs)
		var cta: Button = bs.find_child("OpenSettingsBtn", true, false) as Button
		var hidden_init: bool = cta != null and not cta.visible
		bs.set(&"_owns_ai_stream", true)
		bs.call(&"_on_generation_error", "offline")
		var shown_err: bool = cta != null and cta.visible
		if cta != null:
			cta.emit_signal(&"pressed")
		check_fn.call(
			hidden_init and shown_err and routed_tabs.has(9),
			"BeatStudioTab shows inline OpenSettingsBtn on error and routes to TAB_SETTINGS"
		)
		root.remove_child(bs)
		bs.free()

	routed_tabs.clear()
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if sc_res is PackedScene:
		var sc: Node = (sc_res as PackedScene).instantiate()
		root.add_child(sc)
		var cta: Button = sc.find_child("OpenSettingsBtn", true, false) as Button
		var hidden_init: bool = cta != null and not cta.visible
		sc.set(&"_ai_draft_active", true)
		sc.call(&"_on_generation_error", "offline")
		var shown_err: bool = cta != null and cta.visible
		if cta != null:
			cta.emit_signal(&"pressed")
		check_fn.call(
			hidden_init and shown_err and routed_tabs.has(9),
			"ScreenplayTab shows inline OpenSettingsBtn on error and routes to TAB_SETTINGS"
		)
		root.remove_child(sc)
		sc.free()

	if events_node != null and events_node.is_connected(&"switch_main_tab", on_switch):
		events_node.disconnect(&"switch_main_tab", on_switch)


## Verifies DPI scaling math, responsive window/dialog bounds, and UI scale settings persistence.
static func _test_dpi_scale_and_bounds(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var main_res: Resource = ResourceLoader.load("res://scripts/main.gd")
	var main_gd: GDScript = main_res as GDScript
	check_fn.call(main_gd != null, "MainController script loads for DPI scale checks")
	if main_gd == null:
		return
	check_fn.call(
		is_equal_approx(float(main_gd.call(&"compute_effective_scale", 1.0, 96, 1.0)), 1.0),
		"Effective scale 100% display == 1.0"
	)
	check_fn.call(
		is_equal_approx(float(main_gd.call(&"compute_effective_scale", 1.0, 144, 1.0)), 1.5),
		"Effective scale falls back to DPI/96.0 when screen_scale == 1.0"
	)
	check_fn.call(
		is_equal_approx(float(main_gd.call(&"compute_effective_scale", 2.0, 192, 1.25)), 2.5),
		"Effective scale multiplies OS scale * user scale"
	)
	check_fn.call(
		is_equal_approx(float(main_gd.call(&"compute_effective_scale", 2.0, 192, 2.0)), 3.0)
		and is_equal_approx(float(main_gd.call(&"compute_effective_scale", 1.0, 48, 0.85)), 0.75),
		"Effective scale clamps to [0.75, 3.0]"
	)
	var min_1366: Variant = main_gd.call(&"compute_responsive_min_size", Vector2i(1366, 768))
	var min_1920: Variant = main_gd.call(&"compute_responsive_min_size", Vector2i(1920, 1080))
	check_fn.call(
		min_1366 is Vector2i and Vector2i(min_1366) == Vector2i(1200, 691)
		and min_1920 is Vector2i and Vector2i(min_1920) == Vector2i(1200, 740),
		"Responsive min_size clamps to 90% of usable screen on 1366x768"
	)
	var uif_res: Resource = ResourceLoader.load("res://scripts/ui/ui_feedback.gd")
	var uif_gd: GDScript = uif_res as GDScript
	var dlg_sz: Variant = (
		uif_gd.call(&"compute_clamped_dialog_size", Vector2i(720, 480), Vector2(680.0, 400.0))
		if uif_gd != null else Vector2i.ZERO
	)
	check_fn.call(
		dlg_sz is Vector2i and Vector2i(dlg_sz) == Vector2i(612, 360),
		"Dialog size clamps to 90% of logical viewport dimensions"
	)

	var orig_scale: float = float(data_store.get(&"ui_scale"))
	var orig_font: int = int(data_store.get(&"editor_font_size"))
	data_store.call(&"set_ui_scale", 1.25)
	data_store.call(&"set_editor_font_size", 18)
	data_store.call(&"_load_settings")
	check_fn.call(
		is_equal_approx(float(data_store.get(&"ui_scale")), 1.25)
		and int(data_store.get(&"editor_font_size")) == 18,
		"DataStore persists ui_scale and editor_font_size in [ui]"
	)
	data_store.call(&"set_ui_scale", 9.9)
	data_store.call(&"set_editor_font_size", 4)
	check_fn.call(
		is_equal_approx(float(data_store.get(&"ui_scale")), 1.50)
		and int(data_store.get(&"editor_font_size")) == 12,
		"DataStore clamps ui_scale [0.85..1.50] and editor_font_size [12..24]"
	)
	data_store.call(&"set_ui_scale", orig_scale)
	data_store.call(&"set_editor_font_size", orig_font)

	var set_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if set_res is PackedScene:
		var set_packed: PackedScene = set_res
		var set_node: Node = set_packed.instantiate()
		root.add_child(set_node)
		check_fn.call(
			set_node.find_child("UiScaleOption", true, false) != null
			and set_node.find_child("EditorFontSpin", true, false) != null,
			"ai_settings_tab.tscn GeneralPanel exposes UiScaleOption and EditorFontSpin"
		)
		root.remove_child(set_node)
		set_node.free()
	else:
		check_fn.call(false, "ai_settings_tab.tscn failed to load")


## Builds a synthetic key-press InputEventKey for headless focus traversal tests.
static func _make_key_ev(keycode: Key, shift: bool = false, ctrl: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	return ev


## Verifies Tab and Shift+Tab move focus away from a form TextEdit without inserting a tab.
static func _assert_form_text_edit_exits(
	edit: TextEdit,
	label: String,
	check_fn: Callable
) -> void:
	if edit == null:
		check_fn.call(false, "Focus test missing TextEdit: %s" % label)
		return
	var vp: Viewport = edit.get_viewport()
	edit.text = "hello"
	edit.grab_focus()
	var had_focus_fwd: bool = edit.has_focus()
	vp.push_input(_make_key_ev(KEY_TAB, false, false))
	var fwd_ok: bool = had_focus_fwd and not edit.has_focus() and not edit.text.contains("\t")
	check_fn.call(fwd_ok, "%s exits focus on Tab without inserting tab" % label)
	edit.text = "hello"
	edit.grab_focus()
	var had_focus_bwd: bool = edit.has_focus()
	vp.push_input(_make_key_ev(KEY_TAB, true, false))
	var bwd_ok: bool = had_focus_bwd and not edit.has_focus() and not edit.text.contains("\t")
	check_fn.call(bwd_ok, "%s exits focus on Shift+Tab without inserting tab" % label)


## Verifies keyboard focus exit across ScriptEdit and all 11 form TextEdit controls.
static func _test_text_edit_focus_traversal(root: Node, check_fn: Callable) -> void:
	_test_screenplay_focus_exit(root, check_fn)
	_test_beat_studio_focus_exit(root, check_fn)
	_test_projects_and_timeline_focus_exit(root, check_fn)
	_test_beat_slot_dialog_and_fallback_focus(root, check_fn)


## Verifies ScriptEdit cycles Fountain format on Tab and exits on Shift+Tab, Ctrl+Tab, and Esc.
static func _test_screenplay_focus_exit(root: Node, check_fn: Callable) -> void:
	var sc_res: Resource = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	if not (sc_res is PackedScene):
		check_fn.call(false, "ScreenplayTab loads for focus test")
		return
	var sc: Node = (sc_res as PackedScene).instantiate()
	root.add_child(sc)
	sc.set(&"_current_beat", {"chapter_id": "ch_1", "beat_uid": "b_1", "seq_code": "0100"})
	sc.call(&"_set_editor_enabled", true)
	var edit: TextEdit = sc.find_child("ScriptEdit", true, false) as TextEdit
	if edit == null:
		check_fn.call(false, "ScriptEdit found in ScreenplayTab")
		root.remove_child(sc)
		sc.free()
		return
	var vp: Viewport = edit.get_viewport()
	edit.text = "hero"
	edit.set_caret_line(0)
	edit.set_caret_column(4)
	edit.grab_focus()
	vp.push_input(_make_key_ev(KEY_TAB, false, false))
	check_fn.call(
		edit.has_focus() and edit.text == "HERO",
		"ScriptEdit plain Tab cycles Fountain format and keeps focus (text='%s')" % edit.text
	)
	vp.push_input(_make_key_ev(KEY_TAB, true, false))
	check_fn.call(not edit.has_focus(), "ScriptEdit Shift+Tab moves focus away")
	edit.grab_focus()
	vp.push_input(_make_key_ev(KEY_TAB, false, true))
	check_fn.call(not edit.has_focus(), "ScriptEdit Ctrl+Tab moves focus away")
	edit.grab_focus()
	vp.push_input(_make_key_ev(KEY_TAB, true, true))
	check_fn.call(not edit.has_focus(), "ScriptEdit Ctrl+Shift+Tab moves focus away")
	edit.grab_focus()
	vp.push_input(_make_key_ev(KEY_ESCAPE, false, false))
	check_fn.call(not edit.has_focus(), "ScriptEdit Escape moves focus away")
	root.remove_child(sc)
	sc.free()


## Verifies visible BeatStudioTab form TextEdit controls exit on Tab and Shift+Tab.
static func _test_beat_studio_focus_exit(root: Node, check_fn: Callable) -> void:
	var bs_res: Resource = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	if not (bs_res is PackedScene):
		check_fn.call(false, "BeatStudioTab loads for focus test")
		return
	var bs: Node = (bs_res as PackedScene).instantiate()
	root.add_child(bs)
	bs.call(&"_switch_stage", 1, false)
	for field_name: String in [
		"WorldEdit", "MechanicsEdit", "ToneEdit", "StoryMissionEdit"
	]:
		var ed: TextEdit = bs.find_child(field_name, true, false) as TextEdit
		_assert_form_text_edit_exits(ed, "BeatStudioTab.%s" % field_name, check_fn)
	bs.call(&"_switch_stage", 2, false)
	var prompt_ed: TextEdit = bs.find_child("PromptEdit", true, false) as TextEdit
	_assert_form_text_edit_exits(prompt_ed, "BeatStudioTab.PromptEdit", check_fn)
	root.remove_child(bs)
	bs.free()


## Verifies ProjectsTab.PremiseEdit and BeatTimelineEditor.NotesEdit exit on Tab and Shift+Tab.
static func _test_projects_and_timeline_focus_exit(root: Node, check_fn: Callable) -> void:
	var pr_res: Resource = ResourceLoader.load("res://scenes/tabs/projects_tab.tscn")
	if pr_res is PackedScene:
		var pr: Node = (pr_res as PackedScene).instantiate()
		root.add_child(pr)
		var premise_ed: TextEdit = pr.find_child("PremiseEdit", true, false) as TextEdit
		_assert_form_text_edit_exits(premise_ed, "ProjectsTab.PremiseEdit", check_fn)
		root.remove_child(pr)
		pr.free()
	else:
		check_fn.call(false, "ProjectsTab loads for focus test")

	var tl_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if tl_res is PackedScene:
		var tl: Node = (tl_res as PackedScene).instantiate()
		root.add_child(tl)
		var notes_ed: TextEdit = tl.find_child("NotesEdit", true, false) as TextEdit
		_assert_form_text_edit_exits(notes_ed, "BeatTimelineEditor.NotesEdit", check_fn)
		root.remove_child(tl)
		tl.free()
	else:
		check_fn.call(false, "BeatTimelineEditor loads for focus test")


## Verifies BeatSlotDialog._notes_edit traversal and move_focus release_focus fallback.
static func _test_beat_slot_dialog_and_fallback_focus(root: Node, check_fn: Callable) -> void:
	var dlg_res: Resource = ResourceLoader.load("res://scripts/ui/beat_slot_dialog.gd")
	if dlg_res is GDScript:
		var dlg_inst: Variant = (dlg_res as GDScript).new()
		if dlg_inst is ConfirmationDialog:
			var dlg: ConfirmationDialog = dlg_inst
			root.add_child(dlg)
			dlg.visible = true
			var notes_var: Variant = dlg.get(&"_notes_edit")
			var notes_ed: TextEdit = notes_var as TextEdit
			_assert_form_text_edit_exits(notes_ed, "BeatSlotDialog._notes_edit", check_fn)
			root.remove_child(dlg)
			dlg.free()
		else:
			check_fn.call(false, "BeatSlotDialog instantiates as ConfirmationDialog")
	else:
		check_fn.call(false, "BeatSlotDialog script loads for focus test")

	var solo_edit: TextEdit = TextEdit.new()
	root.add_child(solo_edit)
	solo_edit.grab_focus()
	var moved: bool = TextEditFocusHelperCls.move_focus(solo_edit, false)
	check_fn.call(
		not moved and not solo_edit.has_focus(),
		"TextEditFocusHelper.move_focus falls back to release_focus when isolated"
	)
	root.remove_child(solo_edit)
	solo_edit.free()


## Verifies model-aware Ollama readiness states, fallback activation, dropdown sync, and post-pull.
static func _test_ollama_readiness_and_auto_activate(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var loc_gd: GDScript = ResourceLoader.load("res://scripts/ui/loc.gd") as GDScript
	var theme_gd: GDScript = ResourceLoader.load("res://scripts/ui/theme_builder.gd") as GDScript
	var ollama_gd: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd") as GDScript
	check_fn.call(
		loc_gd != null and theme_gd != null and ollama_gd != null,
		"Loc, ThemeBuilder, and OllamaClient scripts load for readiness checks"
	)
	if loc_gd == null or theme_gd == null or ollama_gd == null:
		return

	for key: String in [
		"status_pill_no_model",
		"status_ollama_no_model",
		"active_model_missing_fmt"
	]:
		var en_s: String = str(loc_gd.call(&"t", key, "en"))
		var ru_s: String = str(loc_gd.call(&"t", key, "ru"))
		check_fn.call(
			not en_s.is_empty() and en_s != key and not ru_s.is_empty() and ru_s != en_s,
			"Loc Ollama readiness key '%s' has EN and RU translations" % key
		)

	var latest_tags: Array[String] = ["llama3.2:latest"]
	var tier2_tags: Array[String] = ["custom-local:latest", "qwen2.5:7b"]
	var tier1_tags: Array[String] = ["custom-local:latest", "llama3.2:3b"]
	var custom_tags: Array[String] = ["custom-a:latest", "custom-b:latest"]
	var empty_tags: Array[String] = []
	check_fn.call(
		str(ollama_gd.call(&"normalize_model_tag", "llama3.2")) == "llama3.2:latest"
		and str(ollama_gd.call(&"normalize_model_tag", "gemma4:e4b")) == "gemma4:e4b"
		and bool(ollama_gd.call(&"model_tags_match", "llama3.2", "llama3.2:latest"))
		and bool(ollama_gd.call(&"has_installed_model", "llama3.2", latest_tags))
		and not bool(ollama_gd.call(&"has_installed_model", "gemma4:e4b", tier1_tags)),
		"OllamaClient tag normalization matches :latest and rejects missing tags"
	)
	check_fn.call(
		str(ollama_gd.call(&"select_fallback_model", tier2_tags, 2)) == "qwen2.5:7b"
		and str(ollama_gd.call(&"select_fallback_model", tier1_tags, 1)) == "llama3.2:3b"
		and str(ollama_gd.call(&"select_fallback_model", custom_tags, 2)) == "custom-a:latest"
		and str(ollama_gd.call(&"select_fallback_model", empty_tags, 2)).is_empty(),
		"OllamaClient.select_fallback_model prefers tier catalog model else first installed"
	)

	var ai_backend: Node = root.get_node_or_null("AIBackend")
	var events_node: Node = root.get_node_or_null("Events")
	if ai_backend == null or events_node == null:
		check_fn.call(false, "AIBackend and Events autoloads present for Ollama readiness tests")
		return
	var ollama_node: Node = ai_backend.get(&"ollama") as Node
	if ollama_node == null:
		check_fn.call(false, "AIBackend.ollama child node exists")
		return

	var backup_provider: String = str(data_store.get(&"provider"))
	var backup_model: String = str(data_store.get(&"ollama_model"))
	var backup_lang: String = str(data_store.get(&"language"))
	var backup_connected: bool = bool(ollama_node.get(&"_daemon_connected"))
	var backup_installed: Variant = ollama_node.call(&"get_installed_models")
	var backup_readiness: int = int(ollama_node.get(&"_readiness_state"))

	data_store.set(&"language", "en")
	data_store.set(&"provider", "ollama")
	data_store.set(&"ollama_model", "gemma4:e4b")

	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	var settings_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if not (main_res is PackedScene) or not (settings_res is PackedScene):
		check_fn.call(false, "Main and AISettingsTab scenes load for Ollama readiness checks")
		return

	var main_inst: Node = (main_res as PackedScene).instantiate()
	var settings_inst: Node = (settings_res as PackedScene).instantiate()
	root.add_child(main_inst)
	root.add_child(settings_inst)

	var status_btn: Button = main_inst.find_child("AiStatusBtn", true, false) as Button
	var installed_opt: OptionButton = (
		settings_inst.find_child("InstalledOption", true, false) as OptionButton
	)
	var use_btn: Button = settings_inst.find_child("UseInstalledBtn", true, false) as Button
	var active_lbl: Label = settings_inst.find_child("ActiveModelLabel", true, false) as Label

	var color_err: Color = theme_gd.get(&"STATUS_ERR")
	var color_warn: Color = theme_gd.get(&"STATUS_WARN")
	var color_ok: Color = theme_gd.get(&"STATUS_OK")
	var empty_headers: PackedStringArray = PackedStringArray()

	# 1. Offline state: unreachable daemon -> red Ollama: Offline
	ollama_node.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_CANT_CONNECT,
		0,
		empty_headers,
		PackedByteArray()
	)
	check_fn.call(
		int(ollama_node.call(&"get_readiness_state")) == 0
		and status_btn != null
		and status_btn.text.contains("Offline")
		and status_btn.get_theme_color(&"font_color") == color_err,
		"Unreachable Ollama daemon shows red Ollama: Offline badge"
	)

	# 2. No Model state: reachable daemon with empty /api/tags -> amber Ollama: No Model
	var empty_tags_body: PackedByteArray = "{\"models\":[]}".to_utf8_buffer()
	ollama_node.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		empty_headers,
		empty_tags_body
	)
	check_fn.call(
		int(ollama_node.call(&"get_readiness_state")) == 1
		and str(data_store.get(&"ollama_model")) == "gemma4:e4b"
		and status_btn != null
		and status_btn.text.contains("No Model")
		and status_btn.get_theme_color(&"font_color") == color_warn
		and status_btn.tooltip_text.contains("AI Settings"),
		"Connected Ollama with 0 models shows amber Ollama: No Model badge and keeps default"
	)

	# 3. Auto-fallback: gemma4:e4b absent, llama3.2:3b installed -> switches and shows green Ready
	var llama_tags_body: PackedByteArray = (
		"{\"models\":[{\"name\":\"llama3.2:3b\",\"size\":2000000000}]}".to_utf8_buffer()
	)
	ollama_node.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		empty_headers,
		llama_tags_body
	)
	check_fn.call(
		str(data_store.get(&"ollama_model")) == "llama3.2:3b"
		and int(ollama_node.call(&"get_readiness_state")) == 2
		and status_btn != null
		and status_btn.text.contains("Ready")
		and status_btn.get_theme_color(&"font_color") == color_ok
		and status_btn.tooltip_text.contains("llama3.2:3b")
		and installed_opt != null
		and installed_opt.get_item_text(installed_opt.selected) == "llama3.2:3b",
		"Missing gemma4:e4b auto-activates llama3.2:3b and syncs badge and AI Settings dropdown"
	)

	# 4. Cloud provider guardrail + missing-model placeholder alignment in dropdown
	data_store.set(&"provider", "gemini")
	data_store.set(&"ollama_model", "gemma4:e4b")
	ollama_node.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		empty_headers,
		llama_tags_body
	)
	var placeholder_text: String = (
		installed_opt.get_item_text(installed_opt.selected) if installed_opt != null else ""
	)
	settings_inst.call(&"_on_use_installed_pressed")
	check_fn.call(
		str(data_store.get(&"ollama_model")) == "gemma4:e4b"
		and placeholder_text.contains("Not installed")
		and placeholder_text.contains("gemma4:e4b")
		and use_btn != null
		and use_btn.disabled,
		"Cloud provider keeps ollama_model and dropdown shows missing-model placeholder"
	)

	# 5. Post-pull activation: pulling llama3.2:3b activates it and updates ActiveModelLabel & badge
	data_store.set(&"provider", "ollama")
	data_store.set(&"ollama_model", "gemma4:e4b")
	ollama_node.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		empty_headers,
		empty_tags_body
	)
	events_node.emit_signal(&"model_pull_finished", "llama3.2:3b", true, "")
	check_fn.call(
		str(data_store.get(&"ollama_model")) == "llama3.2:3b"
		and active_lbl != null
		and active_lbl.text.contains("llama3.2:3b")
		and status_btn != null
		and status_btn.text.contains("Ready")
		and status_btn.get_theme_color(&"font_color") == color_ok
		and status_btn.tooltip_text.contains("llama3.2:3b")
		and installed_opt != null
		and installed_opt.get_item_text(installed_opt.selected) == "llama3.2:3b",
		"Successful model pull activates pulled model and updates ActiveModelLabel and Ready badge"
	)

	root.remove_child(settings_inst)
	settings_inst.free()
	root.remove_child(main_inst)
	main_inst.free()

	ollama_node.set(&"_daemon_connected", backup_connected)
	ollama_node.set(&"_installed_models", backup_installed)
	ollama_node.set(&"_readiness_state", backup_readiness)
	data_store.set(&"language", backup_lang)
	data_store.set(&"provider", backup_provider)
	data_store.set(&"ollama_model", backup_model)
	data_store.call(&"save_settings")
