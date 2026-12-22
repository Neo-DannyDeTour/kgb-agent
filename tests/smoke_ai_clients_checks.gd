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
	client.set(&"_chat_error_bytes", PackedByteArray())
	client.call(&"_handle_chat_stream_closed", "Ollama stream closed with empty response")
	check_fn.call(
		not bool(client.call(&"is_streaming")) and captured_errors.size() == 1,
		"OllamaClient terminates empty stream and emits generation_error"
	)

	captured_errors.clear()
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	client.set(&"_chat_error_bytes", "{\"error\":\"model not found\"}".to_utf8_buffer())
	client.call(&"_handle_chat_stream_closed", "Ollama stream closed with empty response")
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
