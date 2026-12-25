extends SceneTree
## Unit and integration tests for unified generation controls and truncation warnings.

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	_run_all()
	print("test_generation_controls: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % msg)
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _run_all() -> void:
	_test_ollama_payload_and_clamping()
	_test_gemini_payload_and_clamping()
	_test_openai_payload_and_reasoning()
	_test_claude_payload_and_clamping()
	_test_datastore_persistence_clamping_and_migration()
	_test_truncation_detection_all_clients()
	_test_ui_controls_and_truncation_banners()


func _test_ollama_payload_and_clamping() -> void:
	var oll_gd: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd") as GDScript
	_check(oll_gd != null, "OllamaClient script loaded")
	if oll_gd == null:
		return
	var msgs: Array[Dictionary] = [{"role": "user", "content": "Hello"}]
	var stops: Array[String] = []
	var payload_v: Variant = oll_gd.call(
		&"build_chat_payload", "gemma4:e4b", msgs, 32768, 0.85, 0.9, stops, 12288
	)
	var payload: Dictionary = payload_v if payload_v is Dictionary else {}
	var opts: Dictionary = payload.get("options") if payload.get("options") is Dictionary else {}
	_check(
		int(opts.get("num_ctx", 0)) == 32768
		and int(opts.get("num_predict", 0)) == 12288
		and absf(float(opts.get("temperature", -1.0)) - 0.85) < 0.001,
		"OllamaClient.build_chat_payload serializes num_ctx=32768, num_predict=12288, temp=0.85"
	)

	var low_v: Variant = oll_gd.call(
		&"build_chat_payload", "gemma4:e4b", msgs, 512, -1.0, 0.9, stops, 16
	)
	var low_opts: Dictionary = (
		(low_v as Dictionary).get("options")
		if low_v is Dictionary and (low_v as Dictionary).get("options") is Dictionary
		else {}
	)
	var high_v: Variant = oll_gd.call(
		&"build_chat_payload", "gemma4:e4b", msgs, 999999, 5.0, 0.9, stops, 999999
	)
	var high_opts: Dictionary = (
		(high_v as Dictionary).get("options")
		if high_v is Dictionary and (high_v as Dictionary).get("options") is Dictionary
		else {}
	)
	_check(
		int(low_opts.get("num_ctx", 0)) == 2048
		and int(low_opts.get("num_predict", 0)) == 256
		and absf(float(low_opts.get("temperature", -1.0))) < 0.001
		and int(high_opts.get("num_ctx", 0)) == 131072
		and int(high_opts.get("num_predict", 0)) == 65536
		and absf(float(high_opts.get("temperature", -1.0)) - 2.0) < 0.001,
		"OllamaClient.build_chat_payload clamps num_ctx, num_predict, and temperature to safe ranges"
	)


func _test_gemini_payload_and_clamping() -> void:
	var gem_gd: GDScript = ResourceLoader.load("res://scripts/ai/gemini_client.gd") as GDScript
	_check(gem_gd != null, "GeminiClient script loaded")
	if gem_gd == null:
		return
	var p_v: Variant = gem_gd.call(&"build_chat_payload", "Sys", "Usr", 0.9, 16384)
	var p: Dictionary = p_v if p_v is Dictionary else {}
	var cfg: Dictionary = (
		p.get("generationConfig") if p.get("generationConfig") is Dictionary else {}
	)
	_check(
		int(cfg.get("maxOutputTokens", 0)) == 16384
		and absf(float(cfg.get("temperature", -1.0)) - 0.9) < 0.001,
		"GeminiClient.build_chat_payload sets generationConfig.maxOutputTokens and temperature"
	)
	var clamped_v: Variant = gem_gd.call(&"build_chat_payload", "Sys", "Usr", 3.5, 32)
	var clamped_cfg: Dictionary = (
		(clamped_v as Dictionary).get("generationConfig")
		if clamped_v is Dictionary and (clamped_v as Dictionary).get("generationConfig") is Dictionary
		else {}
	)
	_check(
		int(clamped_cfg.get("maxOutputTokens", 0)) == 256
		and absf(float(clamped_cfg.get("temperature", -1.0)) - 2.0) < 0.001,
		"GeminiClient.build_chat_payload clamps maxOutputTokens and temperature"
	)


func _test_openai_payload_and_reasoning() -> void:
	var oai_gd: GDScript = ResourceLoader.load("res://scripts/ai/openai_client.gd") as GDScript
	_check(oai_gd != null, "OpenAIClient script loaded")
	if oai_gd == null:
		return
	var std_v: Variant = oai_gd.call(
		&"build_chat_payload", "openai", "gpt-4.1", "Sys", "Usr", 0.65, 12000
	)
	var std_d: Dictionary = std_v if std_v is Dictionary else {}
	_check(
		int(std_d.get("max_tokens", 0)) == 12000
		and not std_d.has("max_completion_tokens")
		and absf(float(std_d.get("temperature", -1.0)) - 0.65) < 0.001,
		"OpenAIClient standard model sets max_tokens and temperature"
	)

	var cust_v: Variant = oai_gd.call(
		&"build_chat_payload", "custom", "deepseek-chat", "Sys", "Usr", 0.8, 6000
	)
	var cust_d: Dictionary = cust_v if cust_v is Dictionary else {}
	_check(
		int(cust_d.get("max_tokens", 0)) == 6000
		and not cust_d.has("max_completion_tokens")
		and absf(float(cust_d.get("temperature", -1.0)) - 0.8) < 0.001,
		"OpenAIClient custom provider sets max_tokens and temperature"
	)

	var reas_v: Variant = oai_gd.call(
		&"build_chat_payload", "openai", "o3-mini", "Sys", "Usr", 1.2, 20000
	)
	var reas_d: Dictionary = reas_v if reas_v is Dictionary else {}
	_check(
		int(reas_d.get("max_completion_tokens", 0)) == 20000
		and not reas_d.has("max_tokens")
		and not reas_d.has("temperature"),
		"OpenAIClient reasoning model sets max_completion_tokens and omits temperature"
	)

	var gpt5_cases: Array[Array] = [
		["openai", "gpt-5.2"],
		["openai", "gpt-5-mini"],
		["openai", "gpt-5"],
		["custom", "openai/gpt-5.2"]
	]
	for case_pair: Array in gpt5_cases:
		var prov: String = str(case_pair[0])
		var model: String = str(case_pair[1])
		var g5_v: Variant = oai_gd.call(
			&"build_chat_payload", prov, model, "Sys", "Usr", 1.1, 16000
		)
		var g5_d: Dictionary = g5_v if g5_v is Dictionary else {}
		var g5_msgs: Array = g5_d.get("messages") if g5_d.get("messages") is Array else []
		var g5_role: String = (
			str((g5_msgs[0] as Dictionary).get("role", ""))
			if not g5_msgs.is_empty() and g5_msgs[0] is Dictionary
			else ""
		)
		_check(
			int(g5_d.get("max_completion_tokens", 0)) == 16000
			and g5_role == "developer"
			and not g5_d.has("max_tokens")
			and not g5_d.has("temperature"),
			"OpenAIClient %s uses max_completion_tokens, developer role, no max_tokens/temp"
			% model
		)

	var non_gpt5: bool = bool(oai_gd.call(&"is_reasoning_model", "gpt-50"))
	_check(
		not non_gpt5,
		"OpenAIClient.is_reasoning_model does not match unrelated gpt-50 prefix"
	)


func _test_claude_payload_and_clamping() -> void:
	var claude_gd: GDScript = ResourceLoader.load("res://scripts/ai/claude_client.gd") as GDScript
	_check(claude_gd != null, "ClaudeClient script loaded")
	if claude_gd == null:
		return
	var p_v: Variant = claude_gd.call(
		&"build_chat_payload", "claude-sonnet-4-6", "Sys", "Usr", 0.8, 10000
	)
	var p: Dictionary = p_v if p_v is Dictionary else {}
	_check(
		int(p.get("max_tokens", 0)) == 10000
		and absf(float(p.get("temperature", -1.0)) - 0.8) < 0.001,
		"ClaudeClient.build_chat_payload sets max_tokens and temperature"
	)
	var high_v: Variant = claude_gd.call(
		&"build_chat_payload", "claude-sonnet-4-6", "Sys", "Usr", 1.8, 100000
	)
	var high_d: Dictionary = high_v if high_v is Dictionary else {}
	_check(
		int(high_d.get("max_tokens", 0)) == 65536
		and absf(float(high_d.get("temperature", -1.0)) - 1.0) < 0.001,
		"ClaudeClient.build_chat_payload clamps max_tokens to 65536 and temperature to 1.0"
	)


func _test_datastore_persistence_clamping_and_migration() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload available")
	if ds == null:
		return
	var prev_ctx: int = int(ds.get(&"ollama_num_ctx"))
	var prev_max_out: int = int(ds.get(&"max_output_tokens"))
	var prev_use_temp: bool = bool(ds.get(&"use_custom_temperature"))
	var prev_temp: float = float(ds.get(&"temperature"))
	var prev_provider: String = str(ds.get(&"provider"))

	ds.set(&"ollama_num_ctx", 32768)
	ds.set(&"max_output_tokens", 16384)
	ds.set(&"use_custom_temperature", true)
	ds.set(&"temperature", 1.15)
	ds.call(&"save_settings")
	ds.call(&"_load_settings")
	_check(
		int(ds.get(&"ollama_num_ctx")) == 32768
		and int(ds.get(&"max_output_tokens")) == 16384
		and int(ds.get(&"claude_max_tokens")) == 16384
		and bool(ds.get(&"use_custom_temperature"))
		and absf(float(ds.get(&"temperature")) - 1.15) < 0.001,
		"DataStore persists ollama_num_ctx, max_output_tokens, and custom temperature"
	)

	var eff_override: float = float(ds.call(&"get_effective_temperature", 0.72))
	_check(
		absf(eff_override - 1.15) < 0.001,
		"DataStore.get_effective_temperature applies custom override when enabled"
	)

	ds.set(&"use_custom_temperature", false)
	var eff_pitch: float = float(ds.call(&"get_effective_temperature", 0.7))
	var eff_story: float = float(ds.call(&"get_effective_temperature", 0.75))
	var eff_script: float = float(ds.call(&"get_effective_temperature", 0.72))
	_check(
		absf(eff_pitch - 0.7) < 0.001
		and absf(eff_story - 0.75) < 0.001
		and absf(eff_script - 0.72) < 0.001,
		"DataStore.get_effective_temperature preserves workflow defaults (0.7, 0.75, 0.72)"
	)

	ds.set(&"ollama_num_ctx", 512)
	ds.set(&"max_output_tokens", 999999)
	ds.set(&"temperature", 9.9)
	ds.call(&"save_settings")
	ds.call(&"_load_settings")
	_check(
		int(ds.get(&"ollama_num_ctx")) == 2048
		and int(ds.get(&"max_output_tokens")) == 65536
		and absf(float(ds.get(&"temperature")) - 2.0) < 0.001,
		"DataStore clamps out-of-range generation settings on save/load"
	)

	# Legacy claude_max_tokens migration when max_output_tokens key is absent.
	var cfg_path: String = "user://settings.cfg"
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(cfg_path) == OK:
		if cfg.has_section_key("ai", "max_output_tokens"):
			cfg.erase_section_key("ai", "max_output_tokens")
		cfg.set_value("ai", "claude_max_tokens", 12288)
		cfg.set_value("ai", "provider", "claude")
		cfg.save(cfg_path)
		ds.call(&"_load_settings")
		_check(
			int(ds.get(&"max_output_tokens")) == 12288
			and int(ds.get(&"claude_max_tokens")) == 12288
			and str(ds.get(&"provider")) == "claude",
			"DataStore migrates legacy claude_max_tokens without data loss"
		)

	ds.call(&"reset_generation_settings")
	_check(
		int(ds.get(&"ollama_num_ctx")) == 8192
		and int(ds.get(&"max_output_tokens")) == 8192
		and not bool(ds.get(&"use_custom_temperature"))
		and absf(float(ds.get(&"temperature")) - 0.7) < 0.001,
		"DataStore.reset_generation_settings restores all defaults"
	)

	# Restore pre-test settings.
	ds.set(&"ollama_num_ctx", prev_ctx)
	ds.set(&"max_output_tokens", prev_max_out)
	ds.set(&"use_custom_temperature", prev_use_temp)
	ds.set(&"temperature", prev_temp)
	ds.set(&"provider", prev_provider)
	ds.call(&"save_settings")


func _test_truncation_detection_all_clients() -> void:
	var events: Node = root.get_node_or_null("Events")
	_check(events != null, "Events autoload available")
	if events == null:
		return

	var event_log: Array[String] = []
	var on_trunc: Callable = func(prov: String, reason: String, max_tok: int) -> void:
		event_log.append("trunc:%s:%s:%d" % [prov, reason, max_tok])
	var on_fin: Callable = func(_resp: String) -> void:
		event_log.append("fin")
	events.connect(&"generation_truncated", on_trunc)
	events.connect(&"generation_finished", on_fin)

	# 1. Ollama
	var oll_gd: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd") as GDScript
	var oll: Node = oll_gd.new()
	oll.set(&"_is_streaming", true)
	oll.set(&"_active_max_tokens", 1024)
	oll.set(&"_accumulated_response", "")
	oll.call(&"_process_chat_lines", PackedStringArray([
		"{\"message\":{\"content\":\"Part 1\"},\"done\":false}",
		"{\"done\":true,\"done_reason\":\"length\",\"eval_count\":1024}"
	]))
	_check(
		event_log.size() == 2 and event_log[0] == "trunc:ollama:length:1024" and event_log[1] == "fin",
		"OllamaClient emits generation_truncated before generation_finished on done_reason=length"
	)
	event_log.clear()
	oll.set(&"_is_streaming", true)
	oll.set(&"_active_max_tokens", 1024)
	oll.set(&"_accumulated_response", "")
	oll.call(&"_process_chat_lines", PackedStringArray([
		"{\"message\":{\"content\":\"Done\"},\"done\":false}",
		"{\"done\":true,\"done_reason\":\"stop\",\"eval_count\":10}"
	]))
	_check(
		event_log.size() == 1 and event_log[0] == "fin",
		"OllamaClient does not emit generation_truncated on done_reason=stop"
	)
	oll.free()

	# 2. Gemini
	event_log.clear()
	var gem_gd: GDScript = ResourceLoader.load("res://scripts/ai/gemini_client.gd") as GDScript
	var gem: Node = gem_gd.new()
	gem.set(&"_is_streaming", true)
	gem.set(&"_active_max_tokens", 2048)
	gem.set(&"_accumulated_response", "")
	var gem_trunc_line: String = (
		"data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Cut\"}]},"
		+ "\"finishReason\":\"MAX_TOKENS\"}]}"
	)
	gem.call(&"_process_sse_lines", PackedStringArray([gem_trunc_line]))
	gem.call(&"_handle_stream_closed", "empty")
	_check(
		event_log.size() == 2
		and event_log[0] == "trunc:gemini:MAX_TOKENS:2048"
		and event_log[1] == "fin",
		"GeminiClient emits generation_truncated before generation_finished on MAX_TOKENS"
	)
	event_log.clear()
	gem.set(&"_is_streaming", true)
	gem.set(&"_active_max_tokens", 2048)
	gem.set(&"_accumulated_response", "")
	var gem_stop_line: String = (
		"data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Ok\"}]},"
		+ "\"finishReason\":\"STOP\"}]}"
	)
	gem.call(&"_process_sse_lines", PackedStringArray([gem_stop_line]))
	gem.call(&"_handle_stream_closed", "empty")
	_check(
		event_log.size() == 1 and event_log[0] == "fin",
		"GeminiClient does not emit generation_truncated on finishReason=STOP"
	)
	gem.free()

	# 3. OpenAI & Custom
	event_log.clear()
	var oai_gd: GDScript = ResourceLoader.load("res://scripts/ai/openai_client.gd") as GDScript
	var oai: Node = oai_gd.new()
	oai.set(&"_is_streaming", true)
	oai.set(&"_active_provider_id", "openai")
	oai.set(&"_active_max_tokens", 4096)
	oai.set(&"_accumulated_response", "")
	oai.call(&"_handle_sse_payload", {
		"choices": [{"delta": {"content": "Long"}, "finish_reason": "length"}]
	})
	oai.call(&"_handle_stream_closed")
	_check(
		event_log.size() == 2 and event_log[0] == "trunc:openai:length:4096" and event_log[1] == "fin",
		"OpenAIClient emits generation_truncated before generation_finished on finish_reason=length"
	)
	event_log.clear()
	oai.set(&"_is_streaming", true)
	oai.set(&"_active_provider_id", "custom")
	oai.set(&"_active_max_tokens", 4096)
	oai.set(&"_accumulated_response", "")
	oai.call(&"_handle_sse_payload", {
		"choices": [{"delta": {"content": "Ok"}, "finish_reason": "stop"}]
	})
	oai.call(&"_handle_stream_closed")
	_check(
		event_log.size() == 1 and event_log[0] == "fin",
		"OpenAIClient does not emit generation_truncated on finish_reason=stop"
	)
	oai.free()

	# 4. Claude
	event_log.clear()
	var claude_gd: GDScript = ResourceLoader.load("res://scripts/ai/claude_client.gd") as GDScript
	var claude: Node = claude_gd.new()
	claude.set(&"_is_streaming", true)
	claude.set(&"_active_max_tokens", 3072)
	claude.set(&"_accumulated_response", "")
	claude.call(&"_handle_sse_event", {
		"type": "content_block_delta",
		"delta": {"type": "text_delta", "text": "Cut"}
	})
	claude.call(&"_handle_sse_event", {
		"type": "message_delta",
		"delta": {"stop_reason": "max_tokens"},
		"usage": {"output_tokens": 3072}
	})
	claude.call(&"_handle_sse_event", {"type": "message_stop"})
	claude.call(&"_handle_stream_closed", "empty")
	_check(
		event_log.size() == 2
		and event_log[0] == "trunc:claude:max_tokens:3072"
		and event_log[1] == "fin",
		"ClaudeClient emits generation_truncated before generation_finished on stop_reason=max_tokens"
	)
	event_log.clear()
	claude.set(&"_is_streaming", true)
	claude.set(&"_active_max_tokens", 3072)
	claude.set(&"_accumulated_response", "")
	claude.call(&"_handle_sse_event", {
		"type": "content_block_delta",
		"delta": {"type": "text_delta", "text": "Done"}
	})
	claude.call(&"_handle_sse_event", {
		"type": "message_delta",
		"delta": {"stop_reason": "end_turn"},
		"usage": {"output_tokens": 50}
	})
	claude.call(&"_handle_sse_event", {"type": "message_stop"})
	claude.call(&"_handle_stream_closed", "empty")
	_check(
		event_log.size() == 1 and event_log[0] == "fin",
		"ClaudeClient does not emit generation_truncated on stop_reason=end_turn"
	)
	claude.free()

	events.disconnect(&"generation_truncated", on_trunc)
	events.disconnect(&"generation_finished", on_fin)


func _test_ui_controls_and_truncation_banners() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	var events: Node = root.get_node_or_null("Events")
	if ds == null or events == null:
		return

	var prev_ctx: int = int(ds.get(&"ollama_num_ctx"))
	var prev_max_out: int = int(ds.get(&"max_output_tokens"))
	var prev_use_temp: bool = bool(ds.get(&"use_custom_temperature"))
	var prev_temp: float = float(ds.get(&"temperature"))
	var prev_lang: String = str(ds.get(&"language"))

	# AISettingsTab controls + EN/RU localization
	var settings_scene: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn") as PackedScene
	)
	var settings_tab: Node = settings_scene.instantiate()
	root.add_child(settings_tab)

	var ctx_opt: OptionButton = settings_tab.get(&"_ollama_ctx_option") as OptionButton
	var ctx_spin: SpinBox = settings_tab.get(&"_ollama_ctx_spin") as SpinBox
	var max_spin: SpinBox = settings_tab.get(&"_max_output_spin") as SpinBox
	var temp_cb: CheckBox = settings_tab.get(&"_custom_temp_check") as CheckBox
	var temp_spin: SpinBox = settings_tab.get(&"_temp_spin") as SpinBox
	var reset_btn: Button = settings_tab.get(&"_reset_gen_btn") as Button

	_check(
		ctx_opt != null and ctx_spin != null and max_spin != null
		and temp_cb != null and temp_spin != null and reset_btn != null,
		"AISettingsTab instantiates all unified generation controls"
	)

	# Select 32768 preset (index 3: [4096, 8192, 16384, 32768, 65536, 131072])
	settings_tab.call(&"_on_ollama_ctx_preset_selected", 3)
	_check(
		int(ds.get(&"ollama_num_ctx")) == 32768 and int(roundf(ctx_spin.value)) == 32768,
		"AISettingsTab Ollama context preset updates DataStore and SpinBox to 32768"
	)

	# Custom non-preset value selects trailing Custom option
	ctx_spin.value = 12288.0
	_check(
		int(ds.get(&"ollama_num_ctx")) == 12288
		and int(ctx_opt.get_item_metadata(ctx_opt.selected)) == -1,
		"AISettingsTab custom Ollama num_ctx selects Custom preset entry"
	)

	# Reset defaults restores everything
	max_spin.value = 16384.0
	temp_cb.button_pressed = true
	temp_spin.value = 1.25
	reset_btn.pressed.emit()
	_check(
		int(ds.get(&"ollama_num_ctx")) == 8192
		and int(ds.get(&"max_output_tokens")) == 8192
		and not bool(ds.get(&"use_custom_temperature"))
		and not temp_spin.editable,
		"AISettingsTab Reset Defaults restores all generation settings and disables temp SpinBox"
	)

	# Russian localization check
	ds.set(&"language", "ru")
	settings_tab.call(&"_apply_localization")
	var gen_hdr: Label = settings_tab.get(&"_gen_header_label") as Label
	_check(
		gen_hdr != null and gen_hdr.text.contains("Параметры генерации"),
		"AISettingsTab applies Russian localization to generation controls"
	)
	ds.set(&"language", "en")
	settings_tab.call(&"_apply_localization")
	root.remove_child(settings_tab)
	settings_tab.free()

	# BeatStudioTab truncation banner
	var bs_scene: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn") as PackedScene
	)
	var bs_tab: Node = bs_scene.instantiate()
	root.add_child(bs_tab)
	events.emit_signal(&"generation_started", "story")
	events.emit_signal(&"generation_truncated", "ollama", "length", 4096)
	events.emit_signal(&"generation_finished", "Partial story output")
	var bs_status: Label = bs_tab.get(&"_status_label") as Label
	var bs_settings_btn: Button = bs_tab.get(&"_open_settings_btn") as Button
	_check(
		bs_status != null and bs_status.text.contains("4096") and bs_status.text.contains("length")
		and bs_settings_btn != null and bs_settings_btn.visible,
		"BeatStudioTab displays truncation warning with token limit and AI Settings CTA"
	)
	root.remove_child(bs_tab)
	bs_tab.free()

	# ScreenplayTab truncation banner
	var sp_scene: PackedScene = (
		ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn") as PackedScene
	)
	var sp_tab: Node = sp_scene.instantiate()
	root.add_child(sp_tab)
	sp_tab.set(&"_ai_draft_active", true)
	sp_tab.set(&"_truncation_warning", "")
	events.emit_signal(&"generation_truncated", "openai", "length", 2048)
	events.emit_signal(&"generation_finished", "INT. OFFICE - NIGHT")
	var sp_status: Label = sp_tab.get(&"_status_lbl") as Label
	var sp_settings_btn: Button = sp_tab.get(&"_open_settings_btn") as Button
	_check(
		sp_status != null and sp_status.text.contains("2048") and sp_status.text.contains("length")
		and sp_settings_btn != null and sp_settings_btn.visible,
		"ScreenplayTab displays truncation warning with token limit and AI Settings CTA"
	)
	root.remove_child(sp_tab)
	sp_tab.free()

	# Restore pre-test settings.
	ds.set(&"ollama_num_ctx", prev_ctx)
	ds.set(&"max_output_tokens", prev_max_out)
	ds.set(&"use_custom_temperature", prev_use_temp)
	ds.set(&"temperature", prev_temp)
	ds.set(&"language", prev_lang)
	ds.call(&"save_settings")
