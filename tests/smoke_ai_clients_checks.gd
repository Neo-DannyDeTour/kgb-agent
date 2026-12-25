extends RefCounted
## Smoke checks for PR #46 AI provider clients and cloud tok/s.


static func _test_gemini_migration_and_headers(data_store: Node, check_fn: Callable) -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	if gem_res is GDScript:
		var gem_gd: GDScript = gem_res
		var uri: String = str(gem_gd.call(&"build_stream_uri", "gemini-2.5-flash"))
		check_fn.call(
			not uri.contains("key=") and uri.contains("gemini-2.5-flash"),
			"GeminiClient.build_stream_uri omits ?key= query string"
		)
		var hdrs_v: Variant = gem_gd.call(&"build_auth_headers", "AIza_test_key", true)
		var hdrs: PackedStringArray = hdrs_v if hdrs_v is PackedStringArray else PackedStringArray()
		var has_key_hdr: bool = false
		var has_json_hdr: bool = false
		for h: String in hdrs:
			if h == "x-goog-api-key: AIza_test_key":
				has_key_hdr = true
			if h == "Content-Type: application/json":
				has_json_hdr = true
		check_fn.call(
			has_key_hdr and has_json_hdr,
			"GeminiClient.build_auth_headers sets x-goog-api-key and Content-Type"
		)

	var prev_model: String = str(data_store.get(&"gemini_model"))
	data_store.set(&"gemini_model", "gemini-4-neon")
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")
	var migrated: String = str(data_store.get(&"gemini_model"))
	check_fn.call(
		migrated == "gemini-2.5-flash",
		"DataStore migrates saved gemini-4-neon to gemini-2.5-flash (got %s)" % migrated
	)
	data_store.set(&"gemini_model", prev_model)
	data_store.call(&"save_settings")


## Verifies OpenAI o3-mini reasoning payload construction and stream_options scoping.
static func _test_openai_reasoning_and_usage(check_fn: Callable) -> void:
	var oai_res: Resource = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	if not (oai_res is GDScript):
		check_fn.call(false, "openai_client.gd loaded")
		return
	var oai_gd: GDScript = oai_res
	var o3_v: Variant = oai_gd.call(&"build_chat_payload", "openai", "o3-mini", "Sys", "Usr", 0.7)
	var o3_d: Dictionary = o3_v if o3_v is Dictionary else {}
	var o3_msgs: Array = o3_d.get("messages") if o3_d.get("messages") is Array else []
	var o3_role: String = (
		str((o3_msgs[0] as Dictionary).get("role", "")) if not o3_msgs.is_empty() else ""
	)
	var o3_so: Dictionary = (
		o3_d.get("stream_options") if o3_d.get("stream_options") is Dictionary else {}
	)
	check_fn.call(
		not o3_d.has("temperature") and o3_role == "developer"
		and bool(o3_so.get("include_usage", false)),
		"OpenAIClient o3-mini omits temperature, uses developer role, and sets include_usage"
	)

	var gpt_v: Variant = oai_gd.call(&"build_chat_payload", "openai", "gpt-4.1", "Sys", "Usr", 0.7)
	var gpt_d: Dictionary = gpt_v if gpt_v is Dictionary else {}
	var gpt_msgs: Array = gpt_d.get("messages") if gpt_d.get("messages") is Array else []
	var gpt_role: String = (
		str((gpt_msgs[0] as Dictionary).get("role", "")) if not gpt_msgs.is_empty() else ""
	)
	check_fn.call(
		gpt_d.has("temperature") and gpt_role == "system" and gpt_d.has("stream_options"),
		"OpenAIClient gpt-4.1 keeps system role, temperature, and stream_options"
	)

	var cust_v: Variant = oai_gd.call(
		&"build_chat_payload", "custom", "deepseek-chat", "Sys", "Usr", 0.7
	)
	var cust_d: Dictionary = cust_v if cust_v is Dictionary else {}
	check_fn.call(
		not cust_d.has("stream_options"),
		"OpenAIClient custom provider omits stream_options"
	)


## Verifies OllamaClient closes empty and non-2xx error streams without hanging _is_streaming.
static func _test_ollama_stream_termination(root: Node, check_fn: Callable) -> void:
	var oll_res: Resource = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
	var events: Node = root.get_node_or_null("Events")
	if not (oll_res is GDScript) or events == null:
		check_fn.call(false, "OllamaClient and Events available for stream termination test")
		return
	var oll_gd: GDScript = oll_res
	var client: Node = oll_gd.new()
	var captured_errors: Array[String] = []
	var on_err: Callable = func(msg: String) -> void: captured_errors.append(msg)
	events.connect(&"generation_error", on_err)

	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	client.set(&"_error_body_buffer", "")
	client.call(&"_handle_chat_stream_closed")
	check_fn.call(
		not bool(client.call(&"is_streaming")) and captured_errors.size() == 1,
		"OllamaClient terminates empty stream and emits generation_error"
	)

	captured_errors.clear()
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	client.set(&"_error_body_buffer", "{\"error\":\"model not found\"}")
	client.call(&"_handle_chat_stream_closed")
	var err_text: String = captured_errors[0] if not captured_errors.is_empty() else ""
	check_fn.call(
		not bool(client.call(&"is_streaming")) and err_text.contains("model not found"),
		"OllamaClient reports buffered HTTP error and resets _is_streaming"
	)

	events.disconnect(&"generation_error", on_err)
	client.free()


## Verifies Claude max_tokens default/persistence and real tok/s math across all 3 cloud clients.
static func _test_claude_max_tokens_and_metrics(data_store: Node, check_fn: Callable) -> void:
	var claude_res: Resource = ResourceLoader.load("res://scripts/ai/claude_client.gd")
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var oai_res: Resource = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	if claude_res is GDScript:
		var claude_gd: GDScript = claude_res
		var consts: Dictionary = claude_gd.get_script_constant_map()
		check_fn.call(
			int(consts.get("MAX_TOKENS", 0)) == 8192,
			"ClaudeClient.MAX_TOKENS default == 8192"
		)

	var prev_max_tok: int = int(data_store.get(&"claude_max_tokens"))
	data_store.set(&"claude_max_tokens", 12288)
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")
	check_fn.call(
		int(data_store.get(&"claude_max_tokens")) == 12288,
		"DataStore.claude_max_tokens round-trips 12288"
	)
	data_store.set(&"claude_max_tokens", 10)
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")
	check_fn.call(
		int(data_store.get(&"claude_max_tokens")) == 256,
		"DataStore.claude_max_tokens clamps below-min value to 256"
	)
	data_store.set(&"claude_max_tokens", prev_max_tok)
	data_store.call(&"save_settings")

	for pair: Array in [
		["GeminiClient", gem_res], ["OpenAIClient", oai_res], ["ClaudeClient", claude_res]
	]:
		var label: String = str(pair[0])
		var res: Variant = pair[1]
		if res is GDScript:
			var gd: GDScript = res
			var tps: float = float(gd.call(&"compute_tokens_per_sec", 100, 1000000, 3000000))
			var zero_safe: float = float(gd.call(&"compute_tokens_per_sec", 50, 1000000, 1000000))
			check_fn.call(
				absf(tps - 50.0) < 0.01 and zero_safe > 0.0,
				"%s.compute_tokens_per_sec computes real tok/s and guards zero elapsed" % label
			)


## Verifies Stage 3 prompt parsing for CRLF, flexible markers, and missing-marker warnings.
static func _test_stage3_prompt_parser(check_fn: Callable) -> void:
	var ab_res: Resource = ResourceLoader.load("res://scripts/autoload/ai_backend.gd")
	if not (ab_res is GDScript):
		check_fn.call(false, "ai_backend.gd loaded for Stage 3 parser check")
		return
	var ab_gd: GDScript = ab_res
	var flex_prompt: String = "  ===   system ===  \r\nRule A\r\n==  user  ==\r\nBeat 1\r\n"
	var ok_v: Variant = ab_gd.call(&"parse_stage3_prompt", flex_prompt)
	var ok_d: Dictionary = ok_v if ok_v is Dictionary else {}
	check_fn.call(
		bool(ok_d.get("has_markers", false))
		and str(ok_d.get("system", "")) == "Rule A"
		and str(ok_d.get("user", "")) == "Beat 1"
		and str(ok_d.get("warning", "")).is_empty(),
		"AIBackend.parse_stage3_prompt handles CRLF and case/whitespace-flexible markers"
	)

	var miss_v: Variant = ab_gd.call(&"parse_stage3_prompt", "Just a user prompt without markers")
	var miss_d: Dictionary = miss_v if miss_v is Dictionary else {}
	check_fn.call(
		not bool(miss_d.get("has_markers", true))
		and str(miss_d.get("system", "")).is_empty()
		and not str(miss_d.get("warning", "")).is_empty(),
		"AIBackend.parse_stage3_prompt emits warning when markers are missing"
	)

	var rev_v: Variant = ab_gd.call(&"parse_stage3_prompt", "=== USER ===\nU\n=== SYSTEM ===\nS")
	var rev_d: Dictionary = rev_v if rev_v is Dictionary else {}
	check_fn.call(
		not bool(rev_d.get("has_markers", true))
		and str(rev_d.get("warning", "")).contains("out of order"),
		"AIBackend.parse_stage3_prompt emits warning when markers are out of order"
	)


## Verifies model-list parsing, connection test model verification, and fetch_models signals.
static func _test_cloud_model_verification_and_fetch(root: Node, check_fn: Callable) -> void:
	var oai_res: Resource = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	var claude_res: Resource = ResourceLoader.load("res://scripts/ai/claude_client.gd")
	var events: Node = root.get_node_or_null("Events")
	if not (oai_res is GDScript) or not (claude_res is GDScript) or events == null:
		check_fn.call(false, "OpenAIClient, ClaudeClient, and Events available for model checks")
		return

	var oai_gd: GDScript = oai_res
	var claude_gd: GDScript = claude_res
	var oai_json: String = (
		"{\"data\":[{\"id\":\"gpt-4o\"},{\"id\":\"gpt-4.1\"},"
		+ "{\"id\":\"gpt-4o\"},{\"id\":\"\"}]}"
	)
	var oai_parsed: Dictionary = oai_gd.call(&"parse_models_response", oai_json)
	var oai_models: Array = oai_parsed.get("models") if oai_parsed.get("models") is Array else []
	check_fn.call(
		bool(oai_parsed.get("valid", false))
		and oai_models.size() == 2
		and str(oai_models[0]) == "gpt-4.1"
		and str(oai_models[1]) == "gpt-4o",
		"OpenAIClient.parse_models_response deduplicates and sorts model IDs"
	)

	var bad_parsed: Dictionary = oai_gd.call(&"parse_models_response", "not-json")
	check_fn.call(
		not bool(bad_parsed.get("valid", true))
		and (bad_parsed.get("models") as Array).is_empty(),
		"OpenAIClient.parse_models_response flags non-standard JSON bodies"
	)

	var claude_json: String = (
		"{\"data\":[{\"id\":\"claude-sonnet-4-6\"},{\"id\":\"claude-haiku-4-5\"}]}"
	)
	var claude_parsed: Dictionary = claude_gd.call(&"parse_models_response", claude_json)
	var claude_models: Array = (
		claude_parsed.get("models") if claude_parsed.get("models") is Array else []
	)
	check_fn.call(
		bool(claude_parsed.get("valid", false))
		and claude_models.size() == 2
		and str(claude_models[0]) == "claude-sonnet-4-6",
		"ClaudeClient.parse_models_response extracts Anthropic data[].id entries"
	)

	var test_events: Array[Dictionary] = []
	var on_test: Callable = func(p: String, ok: bool, msg: String) -> void:
		test_events.append({"provider": p, "ok": ok, "msg": msg})
	var fetch_events: Array[Dictionary] = []
	var on_fetch: Callable = func(
		p: String,
		ok: bool,
		models: Array[String],
		msg: String
	) -> void:
		fetch_events.append({"provider": p, "ok": ok, "models": models.duplicate(), "msg": msg})
	events.connect(&"provider_test_completed", on_test)
	events.connect(&"provider_models_fetched", on_fetch)

	var oai_client: Node = oai_gd.new()
	var claude_client: Node = claude_gd.new()
	var ok_headers: PackedStringArray = PackedStringArray()

	# 1. OpenAIClient rejects blank Custom model ID on test_connection and HTTP 200 completion.
	test_events.clear()
	oai_client.call(&"test_connection", "custom", "https://openrouter.ai/api/v1", "sk-test", "")
	check_fn.call(
		test_events.size() == 1
		and str(test_events[0].get("provider", "")) == "custom"
		and not bool(test_events[0].get("ok", true)),
		"OpenAIClient.test_connection rejects blank Custom model ID"
	)

	test_events.clear()
	oai_client.set(&"_test_provider_id", "custom")
	oai_client.set(&"_test_model_name", "")
	oai_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		oai_json.to_utf8_buffer()
	)
	check_fn.call(
		test_events.size() == 1 and not bool(test_events[0].get("ok", true)),
		"OpenAIClient._on_test_completed rejects blank Custom model ID on HTTP 200"
	)

	# 2. OpenAIClient rejects missing model ID and accepts present model ID on HTTP 200.
	test_events.clear()
	oai_client.set(&"_test_provider_id", "openai")
	oai_client.set(&"_test_model_name", "gpt-missing-99")
	oai_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		oai_json.to_utf8_buffer()
	)
	check_fn.call(
		test_events.size() == 1
		and not bool(test_events[0].get("ok", true))
		and str(test_events[0].get("msg", "")).contains("gpt-missing-99"),
		"OpenAIClient rejects unavailable model ID on HTTP 200"
	)

	test_events.clear()
	oai_client.set(&"_test_provider_id", "openai")
	oai_client.set(&"_test_model_name", "gpt-4.1")
	oai_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		oai_json.to_utf8_buffer()
	)
	check_fn.call(
		test_events.size() == 1 and bool(test_events[0].get("ok", false)),
		"OpenAIClient accepts available model ID on HTTP 200"
	)

	# 3. Custom gateway with non-standard or empty /models body reports clear unverified warning.
	test_events.clear()
	oai_client.set(&"_test_provider_id", "custom")
	oai_client.set(&"_test_model_name", "deepseek/deepseek-chat")
	oai_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		"{\"status\":\"ok\"}".to_utf8_buffer()
	)
	var custom_warn_msg: String = (
		str(test_events[0].get("msg", "")) if not test_events.is_empty() else ""
	)
	check_fn.call(
		test_events.size() == 1
		and not bool(test_events[0].get("ok", true))
		and custom_warn_msg.contains("HTTP 200")
		and custom_warn_msg.contains("deepseek/deepseek-chat"),
		"OpenAIClient reports clear warning on non-standard Custom /models body"
	)

	test_events.clear()
	oai_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		"{\"data\":[]}".to_utf8_buffer()
	)
	check_fn.call(
		test_events.size() == 1
		and not bool(test_events[0].get("ok", true))
		and str(test_events[0].get("msg", "")).contains("HTTP 200"),
		"OpenAIClient reports clear warning on empty Custom /models data array"
	)

	# 4. ClaudeClient rejects unavailable model ID and names it; accepts valid model ID.
	test_events.clear()
	claude_client.set(&"_test_model_name", "claude-unknown-99")
	claude_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		claude_json.to_utf8_buffer()
	)
	check_fn.call(
		test_events.size() == 1
		and str(test_events[0].get("provider", "")) == "claude"
		and not bool(test_events[0].get("ok", true))
		and str(test_events[0].get("msg", "")).contains("claude-unknown-99"),
		"ClaudeClient rejects unavailable model ID on HTTP 200 and names it"
	)

	test_events.clear()
	claude_client.set(&"_test_model_name", "claude-sonnet-4-6")
	claude_client.call(
		&"_on_test_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		claude_json.to_utf8_buffer()
	)
	check_fn.call(
		test_events.size() == 1 and bool(test_events[0].get("ok", false)),
		"ClaudeClient accepts available model ID on HTTP 200"
	)

	# 5. OpenAIClient and ClaudeClient fetch_models emit provider_models_fetched.
	fetch_events.clear()
	oai_client.set(&"_models_provider_id", "custom")
	oai_client.call(
		&"_on_models_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		oai_json.to_utf8_buffer()
	)
	claude_client.call(
		&"_on_models_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		ok_headers,
		claude_json.to_utf8_buffer()
	)
	check_fn.call(
		fetch_events.size() == 2
		and bool(fetch_events[0].get("ok", false))
		and (fetch_events[0].get("models") as Array).size() == 2
		and str(fetch_events[1].get("provider", "")) == "claude"
		and bool(fetch_events[1].get("ok", false)),
		"OpenAIClient and ClaudeClient emit provider_models_fetched on HTTP 200"
	)

	events.disconnect(&"provider_test_completed", on_test)
	events.disconnect(&"provider_models_fetched", on_fetch)
	oai_client.free()
	claude_client.free()


## Verifies Custom Save Key persists model_edit, updates status badge, and Fetch Models UI works.
static func _test_custom_save_key_and_fetch_ui(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var events: Node = root.get_node_or_null("Events")
	var tab_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (tab_res is PackedScene) or not (main_res is PackedScene) or events == null:
		check_fn.call(false, "AI Settings and Main scenes loaded for Save Key checks")
		return

	var prev_prov: String = str(data_store.get(&"provider"))
	var prev_url: String = str(data_store.get(&"custom_base_url"))
	var prev_key: String = str(data_store.get(&"custom_api_key"))
	var prev_model: String = str(data_store.get(&"custom_model"))

	data_store.set(&"provider", "custom")
	data_store.set(&"custom_base_url", "")
	data_store.set(&"custom_api_key", "")
	data_store.set(&"custom_model", "")

	var tab_node: Control = (tab_res as PackedScene).instantiate() as Control
	var main_node: Control = (main_res as PackedScene).instantiate() as Control
	root.add_child(tab_node)
	root.add_child(main_node)

	var cloud_ui_v: Variant = tab_node.get(&"_cloud_ui")
	var cloud_ui: Dictionary = cloud_ui_v if cloud_ui_v is Dictionary else {}
	var has_all_fetch: bool = true
	for pid: String in ["claude", "openai", "custom"]:
		var refs: Dictionary = cloud_ui.get(pid, {}) as Dictionary
		if not refs.has("fetch_btn") or not refs.has("preset_opt"):
			has_all_fetch = false
	check_fn.call(
		has_all_fetch,
		"AISettingsTab renders Fetch Models button and dropdown on Claude, OpenAI, and Custom"
	)

	var custom_refs: Dictionary = cloud_ui.get("custom", {}) as Dictionary
	(custom_refs["url_edit"] as LineEdit).text = "https://openrouter.ai/api/v1"
	(custom_refs["key_edit"] as LineEdit).text = "sk-or-smoke-key"
	(custom_refs["model_edit"] as LineEdit).text = "anthropic/claude-sonnet-4"

	var provider_signals: Array[String] = []
	var on_prov: Callable = func(p: String, m: String) -> void:
		provider_signals.append("%s:%s" % [p, m])
	events.connect(&"provider_changed", on_prov)
	tab_node.call(&"_on_cloud_save_key_pressed", "custom")
	events.disconnect(&"provider_changed", on_prov)

	var status_btn: Button = main_node.get(&"_ai_status_btn") as Button
	var status_txt: String = status_btn.text if status_btn != null else ""
	check_fn.call(
		str(data_store.get(&"custom_base_url")) == "https://openrouter.ai/api/v1"
		and str(data_store.get(&"custom_model")) == "anthropic/claude-sonnet-4"
		and not provider_signals.is_empty()
		and status_txt.contains("Ready"),
		"Custom Save Key persists URL/key/model and turns header badge Ready (got: %s)"
		% status_txt
	)

	var fetched_list: Array[String] = [
		"deepseek/deepseek-chat",
		"anthropic/claude-sonnet-4"
	]
	events.emit_signal(&"provider_models_fetched", "custom", true, fetched_list, "Loaded 2")
	var custom_opt: OptionButton = custom_refs["preset_opt"] as OptionButton
	check_fn.call(
		not custom_opt.disabled
		and custom_opt.item_count == 2
		and custom_opt.get_item_text(custom_opt.selected) == "anthropic/claude-sonnet-4",
		"provider_models_fetched populates Custom dropdown and preserves selected model"
	)

	tab_node.free()
	main_node.free()
	data_store.set(&"provider", prev_prov)
	data_store.set(&"custom_base_url", prev_url)
	data_store.set(&"custom_api_key", prev_key)
	data_store.set(&"custom_model", prev_model)
	data_store.call(&"save_settings")
