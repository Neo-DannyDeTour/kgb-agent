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


## Verifies OpenAI reasoning payload construction (o3-mini, gpt-5.2) and stream_options scoping.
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

	for pair: Array in [["openai", "gpt-5.2"], ["custom", "openai/gpt-5.2"]]:
		var g5_d: Dictionary = oai_gd.call(
			&"build_chat_payload", str(pair[0]), str(pair[1]), "Sys", "Usr", 0.7
		)
		var g5_msgs: Array = g5_d.get("messages", [])
		var g5_role: String = str((g5_msgs[0] as Dictionary).get("role", "")) if g5_msgs else ""
		check_fn.call(
			not g5_d.has("temperature") and not g5_d.has("max_tokens")
			and g5_d.has("max_completion_tokens") and g5_role == "developer",
			"OpenAIClient %s uses max_completion_tokens, developer role, no temperature" % pair[1]
		)
	check_fn.call(
		not bool(oai_gd.call(&"is_reasoning_model", "gpt-50")),
		"OpenAIClient.is_reasoning_model rejects non-GPT-5 prefix gpt-50"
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

	var ru_flex: String = (
		"  ===   система ===  \r\nПравило А\r\n==  пользователь  ==\r\nБит 1\r\n"
	)
	var ru_ok_v: Variant = ab_gd.call(&"parse_stage3_prompt", ru_flex)
	var ru_ok_d: Dictionary = ru_ok_v if ru_ok_v is Dictionary else {}
	check_fn.call(
		bool(ru_ok_d.get("has_markers", false))
		and str(ru_ok_d.get("system", "")) == "Правило А"
		and str(ru_ok_d.get("user", "")) == "Бит 1"
		and str(ru_ok_d.get("warning", "")).is_empty(),
		"AIBackend.parse_stage3_prompt handles Russian CRLF, lowercase Cyrillic, and extra spaces"
	)

	var mix_prompt: String = "=== СИСТЕМА ===\nSys rule\n\n=== USER ===\nUser beat"
	var mix_v: Variant = ab_gd.call(&"parse_stage3_prompt", mix_prompt)
	var mix_d: Dictionary = mix_v if mix_v is Dictionary else {}
	check_fn.call(
		bool(mix_d.get("has_markers", false))
		and str(mix_d.get("system", "")) == "Sys rule"
		and str(mix_d.get("user", "")) == "User beat"
		and str(mix_d.get("warning", "")).is_empty(),
		"AIBackend.parse_stage3_prompt handles mixed Russian/English markers"
	)

	var ru_rev_v: Variant = ab_gd.call(
		&"parse_stage3_prompt", "=== ПОЛЬЗОВАТЕЛЬ ===\nU\n=== СИСТЕМА ===\nS"
	)
	var ru_rev_d: Dictionary = ru_rev_v if ru_rev_v is Dictionary else {}
	check_fn.call(
		not bool(ru_rev_d.get("has_markers", true))
		and str(ru_rev_d.get("warning", "")).contains("out of order"),
		"AIBackend.parse_stage3_prompt emits out-of-order warning for reversed Russian markers"
	)

	var ab_consts: Dictionary = ab_gd.get_script_constant_map()
	var pb_v: Variant = ab_consts.get("PromptBuilder")
	if pb_v is GDScript:
		var pb_gd: GDScript = pb_v
		var ru_beats: Array[Dictionary] = [
			{"act": 0, "custom_title": "Засада на мосту", "beat_ids": [], "notes": "Проверка"}
		]
		var ru_lore: Dictionary = {
			"chapter_title": "Глава 1",
			"world": "Заснеженная станция",
			"strict_user_lore": true
		}
		var empty_mods: Array[String] = []
		var assembled_v: Variant = pb_gd.call(
			&"assemble_full_prompt", ru_beats, ru_lore, "none", "", empty_mods, "ru"
		)
		var assembled_d: Dictionary = assembled_v if assembled_v is Dictionary else {}
		var preview: String = str(assembled_d.get("combined_preview", ""))
		var rt_v: Variant = ab_gd.call(&"parse_stage3_prompt", preview)
		var rt_d: Dictionary = rt_v if rt_v is Dictionary else {}
		check_fn.call(
			bool(rt_d.get("has_markers", false))
			and str(rt_d.get("warning", "")).is_empty()
			and str(rt_d.get("system", "")) == str(assembled_d.get("system", "")).strip_edges()
			and str(rt_d.get("user", "")) == str(assembled_d.get("user", "")).strip_edges()
			and not str(rt_d.get("system", "")).is_empty(),
			"AIBackend.parse_stage3_prompt round-trips Russian assemble_full_prompt output"
		)
	else:
		check_fn.call(false, "AIBackend.PromptBuilder resolved for Russian round-trip check")


## Verifies overlapping Ollama `/api/tags` probes coalesce and pull completion refreshes once.
static func _test_ollama_probe_guard_and_pull_refresh(
	root: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var events: Node = root.get_node_or_null("Events")
	var ollama_v: Variant = ai_backend.get(&"ollama") if ai_backend != null else null
	if events == null or not (ollama_v is Node):
		check_fn.call(false, "Events and AIBackend.ollama available for probe guard test")
		return
	var ollama: Node = ollama_v
	var tags_v: Variant = ollama.get(&"_tags_http")
	if not (tags_v is HTTPRequest):
		check_fn.call(false, "OllamaClient._tags_http is an HTTPRequest")
		return
	var tags_http: HTTPRequest = tags_v

	var prev_connected: bool = bool(ollama.get(&"_daemon_connected"))
	var prev_models_v: Variant = ollama.call(&"get_installed_models")
	var prev_models: Array[String] = prev_models_v if prev_models_v is Array else []

	tags_http.cancel_request()
	ollama.set(&"_daemon_connected", true)

	var disconnect_emits: Array[String] = []
	var empty_model_emits: Array[int] = []
	var loaded_emits: Array[int] = []
	var on_status: Callable = func(connected: bool, err_msg: String) -> void:
		if not connected:
			disconnect_emits.append(err_msg)
	var on_models: Callable = func(models: Array[String]) -> void:
		loaded_emits.append(models.size())
		if models.is_empty():
			empty_model_emits.append(1)

	events.connect(&"ollama_status_changed", on_status)
	events.connect(&"models_loaded", on_models)

	ollama.call(&"check_connection_and_fetch_models")
	ollama.call(&"check_connection_and_fetch_models")
	check_fn.call(
		disconnect_emits.is_empty()
		and empty_model_emits.is_empty()
		and bool(ollama.get(&"_daemon_connected")),
		"Overlapping check_connection_and_fetch_models() emits zero disconnects or empty models"
	)

	ollama.call(&"check_connection_and_fetch_models", true)
	check_fn.call(
		disconnect_emits.is_empty() and empty_model_emits.is_empty(),
		"Forced check_connection_and_fetch_models(true) cancels and re-probes without ERR_BUSY"
	)
	tags_http.cancel_request()

	var tab_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if not (tab_res is PackedScene):
		events.disconnect(&"ollama_status_changed", on_status)
		events.disconnect(&"models_loaded", on_models)
		check_fn.call(false, "ai_settings_tab.tscn loaded for pull refresh test")
		return
	var tab_packed: PackedScene = tab_res
	var tab_inst: Node = tab_packed.instantiate()
	root.add_child(tab_inst)

	var catalog_vbox_v: Variant = tab_inst.get(&"_catalog_vbox")
	var catalog_cards_added: Array[int] = []
	var on_card_added: Callable = func(_child: Node) -> void:
		catalog_cards_added.append(1)
	if catalog_vbox_v is Node:
		var catalog_vbox: Node = catalog_vbox_v
		catalog_vbox.child_entered_tree.connect(on_card_added)

	var status_during_pull_signal: Array[int] = []
	var on_pull_done: Callable = func(_tag: String, _ok: bool, _err: String) -> void:
		status_during_pull_signal.append(tags_http.get_http_client_status())
	events.connect(&"model_pull_finished", on_pull_done)

	disconnect_emits.clear()
	empty_model_emits.clear()
	loaded_emits.clear()
	tags_http.cancel_request()
	ollama.set(&"_daemon_connected", true)
	ollama.set(&"_pull_model_tag", "gemma4:e4b")
	ollama.call(&"_finish_pull", true, "")

	var tab_skipped_probe: bool = (
		status_during_pull_signal.size() == 1
		and status_during_pull_signal[0] == HTTPClient.STATUS_DISCONNECTED
	)
	var client_started_probe: bool = (
		tags_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED
	)
	check_fn.call(
		tab_skipped_probe and client_started_probe,
		"_finish_pull(true) triggers a single /api/tags request owned by OllamaClient"
	)
	check_fn.call(
		disconnect_emits.is_empty() and empty_model_emits.is_empty(),
		"_finish_pull(true) with AISettingsTab mounted emits zero false disconnects or empty models"
	)

	tags_http.cancel_request()
	var payload: PackedByteArray = (
		"{\"models\":[{\"name\":\"gemma4:e4b\",\"size\":1024}]}"
	).to_utf8_buffer()
	ollama.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		PackedStringArray(),
		payload
	)

	var oll_script_v: Variant = ollama.get_script()
	var expected_catalog_size: int = 12
	if oll_script_v is GDScript:
		var oll_gd: GDScript = oll_script_v
		var consts: Dictionary = oll_gd.get_script_constant_map()
		var cat_v: Variant = consts.get("NARRATIVE_CATALOG")
		if cat_v is Array:
			var cat_arr: Array = cat_v
			expected_catalog_size = cat_arr.size()
	check_fn.call(
		loaded_emits.size() == 1 and catalog_cards_added.size() == expected_catalog_size,
		"_finish_pull(true) triggers one models_loaded and one catalog rebuild (%d cards)"
		% catalog_cards_added.size()
	)

	events.disconnect(&"model_pull_finished", on_pull_done)
	events.disconnect(&"ollama_status_changed", on_status)
	events.disconnect(&"models_loaded", on_models)
	if catalog_vbox_v is Node:
		var catalog_vbox: Node = catalog_vbox_v
		if catalog_vbox.child_entered_tree.is_connected(on_card_added):
			catalog_vbox.child_entered_tree.disconnect(on_card_added)
	root.remove_child(tab_inst)
	tab_inst.free()
	tags_http.cancel_request()
	ollama.set(&"_daemon_connected", prev_connected)
	ollama.set(&"_installed_models", prev_models)


## Verifies ReasoningStreamFilter, Gemini/OpenAI/Ollama reasoning isolation, and Ollama think.
static func _test_reasoning_isolation_and_ollama_think(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	_test_reasoning_stream_filter(check_fn)
	_test_gemini_thought_isolation(root, check_fn)
	_test_openai_reasoning_isolation(root, check_fn)
	_test_ollama_think_and_isolation(root, data_store, check_fn)


## Verifies ReasoningStreamFilter across chunk-split tags, multiple blocks, and unclosed tags.
static func _test_reasoning_stream_filter(check_fn: Callable) -> void:
	var flt_res: Resource = ResourceLoader.load("res://scripts/ai/reasoning_stream_filter.gd")
	if not (flt_res is GDScript):
		check_fn.call(false, "reasoning_stream_filter.gd loaded")
		return
	var flt_gd: GDScript = flt_res
	var flt: RefCounted = flt_gd.new()
	var think_signals: Array[int] = [0]
	flt.connect(&"thinking_started", func() -> void: think_signals[0] += 1)

	var out: String = ""
	for piece: String in ["<thi", "nk>secret plan</th", "ink>\n\nVisible prose."]:
		out += str(flt.call(&"push", piece))
	out += str(flt.call(&"flush", true))
	check_fn.call(
		out == "Visible prose." and think_signals[0] == 1,
		"ReasoningStreamFilter strips chunk-split <think> and emits thinking_started once"
	)

	var multi: String = ""
	multi += str(flt.call(&"push", "A <THINK>x</THINK>B<think>y</think>C"))
	multi += str(flt.call(&"flush", true))
	check_fn.call(
		multi == "A BC",
		"ReasoningStreamFilter strips multiple case-insensitive <think> blocks"
	)

	var unclosed: String = str(flt.call(&"push", "Story <think>kept prose"))
	unclosed += str(flt.call(&"flush", true))
	check_fn.call(
		unclosed == "Story kept prose",
		"ReasoningStreamFilter recovers prose on unclosed <think> at stream completion"
	)

	var aborted: String = str(flt.call(&"push", "<think>partial hidden"))
	aborted += str(flt.call(&"flush", false))
	check_fn.call(
		aborted.is_empty(),
		"ReasoningStreamFilter discards unclosed <think> on abort flush"
	)

	var literal_lt: String = str(flt.call(&"push", "a <"))
	literal_lt += str(flt.call(&"push", " b"))
	literal_lt += str(flt.call(&"flush", true))
	check_fn.call(
		literal_lt == "a < b",
		"ReasoningStreamFilter preserves literal '<' across chunk boundaries"
	)


## Verifies GeminiClient skips thought: true parts in SSE and fallback and signals thinking once.
static func _test_gemini_thought_isolation(root: Node, check_fn: Callable) -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var events: Node = root.get_node_or_null("Events")
	if not (gem_res is GDScript) or events == null:
		check_fn.call(false, "GeminiClient and Events available for thought isolation test")
		return
	var gem_gd: GDScript = gem_res
	var client: Node = gem_gd.new()
	var think_models: Array[String] = []
	var tokens: Array[String] = []
	var finished: Array[String] = []
	var on_think: Callable = func(m: String) -> void: think_models.append(m)
	var on_tok: Callable = func(t: String) -> void: tokens.append(t)
	var on_fin: Callable = func(full: String) -> void: finished.append(full)
	events.connect(&"thinking_started", on_think)
	events.connect(&"token_received", on_tok)
	events.connect(&"generation_finished", on_fin)

	client.set(&"_is_streaming", true)
	client.set(&"_active_model", "gemini-2.5-flash")
	var sse_lines: PackedStringArray = PackedStringArray([
		'data: {"candidates":[{"content":{"parts":[{"thought":true,"text":"Plan 1"}]}}]}',
		'data: {"candidates":[{"content":{"parts":[{"thought":true,"text":"Plan 2"}]}}]}'
	])
	client.call(&"_process_sse_lines", sse_lines)
	client.call(&"_flush_frame_updates")
	var no_empty_tok: bool = tokens.is_empty()
	client.call(&"_process_sse_lines", PackedStringArray([
		'data: {"candidates":[{"content":{"parts":[{"text":"Clean Gemini prose."}]}}]}'
	]))
	client.call(&"_flush_frame_updates")
	check_fn.call(
		think_models.size() == 1 and think_models[0] == "gemini-2.5-flash"
		and no_empty_tok and "".join(tokens) == "Clean Gemini prose.",
		"GeminiClient SSE skips thought: true parts, avoids empty tokens, signals thinking once"
	)

	think_models.clear()
	tokens.clear()
	finished.clear()
	client.call(&"_finish_stream", false, "")
	finished.clear()
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	client.set(&"_active_model", "gemini-2.5-pro")
	var fb_json: String = (
		'{"candidates":[{"content":{"parts":['
		+ '{"thought":true,"text":"Hidden chain"},'
		+ '{"text":"Fallback clean story."}'
		+ ']}}]}'
	)
	client.call(&"_on_fallback_completed", 0, 200, PackedStringArray(), fb_json.to_utf8_buffer())
	check_fn.call(
		think_models.size() == 1 and think_models[0] == "gemini-2.5-pro"
		and "".join(tokens) == "Fallback clean story."
		and finished.size() == 1 and finished[0] == "Fallback clean story.",
		"GeminiClient fallback skips thought: true parts and emits thinking_started once"
	)

	events.disconnect(&"thinking_started", on_think)
	events.disconnect(&"token_received", on_tok)
	events.disconnect(&"generation_finished", on_fin)
	client.free()


## Verifies OpenAIClient isolates reasoning_content, reasoning, and chunk-split <think> tags.
static func _test_openai_reasoning_isolation(root: Node, check_fn: Callable) -> void:
	var oai_res: Resource = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	var events: Node = root.get_node_or_null("Events")
	if not (oai_res is GDScript) or events == null:
		check_fn.call(false, "OpenAIClient and Events available for reasoning isolation test")
		return
	var oai_gd: GDScript = oai_res
	var client: Node = oai_gd.new()
	var think_models: Array[String] = []
	var tokens: Array[String] = []
	var finished: Array[String] = []
	var on_think: Callable = func(m: String) -> void: think_models.append(m)
	var on_tok: Callable = func(t: String) -> void: tokens.append(t)
	var on_fin: Callable = func(full: String) -> void: finished.append(full)
	events.connect(&"thinking_started", on_think)
	events.connect(&"token_received", on_tok)
	events.connect(&"generation_finished", on_fin)

	client.set(&"_is_streaming", true)
	client.set(&"_active_model", "deepseek-reasoner")
	client.call(&"_process_sse_lines", PackedStringArray([
		'data: {"choices":[{"delta":{"reasoning_content":"Internal step 1"}}]}',
		'data: {"choices":[{"delta":{"reasoning":"Internal step 2"}}]}'
	]))
	client.call(&"_flush_frame_updates")
	var no_empty_tok: bool = tokens.is_empty()
	client.call(&"_process_sse_lines", PackedStringArray([
		'data: {"choices":[{"delta":{"content":"<thi"}}]}',
		'data: {"choices":[{"delta":{"content":"nk>inline hidden</th"}}]}',
		'data: {"choices":[{"delta":{"content":"ink>\\nVisible OpenAI prose."}}]}',
		'data: [DONE]'
	]))
	client.call(&"_handle_stream_closed")
	check_fn.call(
		think_models.size() == 1 and think_models[0] == "deepseek-reasoner"
		and no_empty_tok and "".join(tokens) == "Visible OpenAI prose."
		and finished.size() == 1 and finished[0] == "Visible OpenAI prose.",
		"OpenAIClient isolates reasoning_content, reasoning, and chunk-split <think> tags"
	)

	events.disconnect(&"thinking_started", on_think)
	events.disconnect(&"token_received", on_tok)
	events.disconnect(&"generation_finished", on_fin)
	client.free()


## Verifies OllamaClient think payload gating, DataStore persistence, and inline <think> stripping.
static func _test_ollama_think_and_isolation(
	root: Node,
	data_store: Node,
	check_fn: Callable
) -> void:
	var oll_res: Resource = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
	var events: Node = root.get_node_or_null("Events")
	if not (oll_res is GDScript) or events == null:
		check_fn.call(false, "OllamaClient and Events available for think isolation test")
		return
	var oll_gd: GDScript = oll_res
	var msgs: Array[Dictionary] = [{"role": "user", "content": "Draft beat 1"}]
	var no_stops: Array[String] = []
	var p_on: Dictionary = oll_gd.call(
		&"build_chat_payload", "gemma4:e4b", msgs, 8192, 0.7, 0.9, no_stops, true
	)
	var p_off: Dictionary = oll_gd.call(
		&"build_chat_payload", "deepseek-r1:8b", msgs, 8192, 0.7, 0.9, no_stops, false
	)
	var p_q3: Dictionary = oll_gd.call(
		&"build_chat_payload", "qwen3.5:9b", msgs, 8192, 0.7, 0.9, no_stops, false
	)
	var p_plain: Dictionary = oll_gd.call(
		&"build_chat_payload", "llama3.2:3b", msgs, 8192, 0.7, 0.9, no_stops, true
	)
	check_fn.call(
		p_on.has("think") and bool(p_on["think"])
		and p_off.has("think") and not bool(p_off["think"])
		and p_q3.has("think") and not bool(p_q3["think"])
		and not p_plain.has("think"),
		"OllamaClient.build_chat_payload sets think for reasoning models and omits for non-reasoning"
	)

	var prev_think: bool = bool(data_store.get(&"ollama_think"))
	data_store.set(&"ollama_think", false)
	data_store.call(&"save_settings")
	data_store.call(&"_load_settings")
	var persisted_off: bool = not bool(data_store.get(&"ollama_think"))
	data_store.set(&"ollama_think", prev_think)
	data_store.call(&"save_settings")
	check_fn.call(persisted_off, "DataStore.ollama_think round-trips false through settings.cfg")

	var client: Node = oll_gd.new()
	var think_models: Array[String] = []
	var tokens: Array[String] = []
	var finished: Array[String] = []
	var on_think: Callable = func(m: String) -> void: think_models.append(m)
	var on_tok: Callable = func(t: String) -> void: tokens.append(t)
	var on_fin: Callable = func(full: String) -> void: finished.append(full)
	events.connect(&"thinking_started", on_think)
	events.connect(&"token_received", on_tok)
	events.connect(&"generation_finished", on_fin)

	client.set(&"_is_streaming", true)
	client.set(&"_active_model", "gemma4:e4b")
	client.call(&"_process_chat_lines", PackedStringArray([
		'{"message":{"thinking":"pondering beats","content":""},"done":false}',
		'{"message":{"content":"<thi"},"done":false}',
		'{"message":{"content":"nk>leaked</th"},"done":false}',
		'{"message":{"content":"ink>\\nClean Ollama scene."},"done":false}',
		'{"message":{"content":""},"done":true}'
	]))
	check_fn.call(
		think_models.size() == 1 and think_models[0] == "gemma4:e4b"
		and "".join(tokens) == "Clean Ollama scene."
		and finished.size() == 1 and finished[0] == "Clean Ollama scene.",
		"OllamaClient preserves message.thinking signal and strips inline <think> blocks"
	)

	events.disconnect(&"thinking_started", on_think)
	events.disconnect(&"token_received", on_tok)
	events.disconnect(&"generation_finished", on_fin)
	client.free()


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
		"{\"data\":[{\"id\":\"claude-sonnet-4-6\"},{\"id\":\"claude-haiku-4-5-20251001\"}]}"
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

	test_events.clear()
	claude_client.set(&"_test_model_name", "claude-haiku-4-5")
	claude_client.call(&"_on_test_completed", 0, 200, ok_headers, claude_json.to_utf8_buffer())
	var pro_models: Array[String] = ["claude-haiku-4-5-pro"]
	check_fn.call(
		test_events.size() == 1 and bool(test_events[0].get("ok", false))
		and not bool(claude_gd.call(&"matches_available_model", pro_models, "claude-haiku-4-5")),
		"ClaudeClient accepts dated alias claude-haiku-4-5 and rejects non-date suffix"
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


## Verifies Custom URL auto-persistence, local presets, inline validation, and Ollama host config.
static func _test_custom_url_persistence_presets_and_ollama_host(
	root: Node,
	data_store: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var oai_gd: GDScript = ResourceLoader.load("res://scripts/ai/openai_client.gd") as GDScript
	var oll_gd: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd") as GDScript
	var preset_urls: Dictionary = {}
	if oai_gd != null:
		var oai_consts: Dictionary = oai_gd.get_script_constant_map()
		var presets_v: Variant = oai_consts.get("CUSTOM_URL_PRESETS")
		if presets_v is Array:
			for entry_v: Variant in (presets_v as Array):
				if entry_v is Dictionary:
					var entry: Dictionary = entry_v
					preset_urls[str(entry.get("name", ""))] = str(entry.get("url", ""))
	check_fn.call(
		str(preset_urls.get("LM Studio", "")) == "http://127.0.0.1:1234/v1"
		and str(preset_urls.get("llama.cpp", "")) == "http://127.0.0.1:8080/v1"
		and str(preset_urls.get("Ollama OpenAI API", "")) == "http://127.0.0.1:11434/v1",
		"OpenAIClient.CUSTOM_URL_PRESETS includes LM Studio, llama.cpp, and Ollama OpenAI API"
	)

	var prev_prov: String = str(data_store.get(&"provider"))
	var prev_url: String = str(data_store.get(&"custom_base_url"))
	var prev_preset: String = str(data_store.get(&"custom_preset_name"))
	var prev_model: String = str(data_store.get(&"custom_model"))
	var prev_ollama_url: String = str(data_store.get(&"ollama_base_url"))

	var tab_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if not (tab_res is PackedScene):
		check_fn.call(false, "AISettingsTab scene loads for custom URL and Ollama host checks")
		return
	var tab_node: Control = (tab_res as PackedScene).instantiate() as Control
	root.add_child(tab_node)

	var cloud_ui: Dictionary = tab_node.get(&"_cloud_ui") as Dictionary
	var custom_refs: Dictionary = cloud_ui.get("custom", {}) as Dictionary
	var url_edit: LineEdit = custom_refs.get("url_edit") as LineEdit
	var model_edit: LineEdit = custom_refs.get("model_edit") as LineEdit
	var status_lbl: Label = custom_refs.get("status_lbl") as Label

	# 1. Local preset click persists across settings reload.
	tab_node.call(&"_on_custom_url_preset_pressed", "LM Studio", "http://127.0.0.1:1234/v1")
	data_store.call(&"_load_settings")
	check_fn.call(
		str(data_store.get(&"custom_base_url")) == "http://127.0.0.1:1234/v1"
		and str(data_store.get(&"custom_preset_name")) == "LM Studio"
		and url_edit.text == "http://127.0.0.1:1234/v1",
		"Clicking LM Studio preset persists custom_base_url across settings reload"
	)

	# 2. Typing a loopback URL + focus_exited persists without clicking Save Key.
	data_store.set(&"custom_base_url", "https://openrouter.ai/api/v1")
	url_edit.text = "http://127.0.0.1:8080/v1"
	url_edit.focus_exited.emit()
	check_fn.call(
		str(data_store.get(&"custom_base_url")) == "http://127.0.0.1:8080/v1",
		"Custom url_edit focus_exited auto-persists valid loopback URL"
	)

	# 3. Typing a loopback URL + Use ID (_apply_cloud_model) persists URL & activates Custom.
	data_store.set(&"provider", "ollama")
	data_store.set(&"custom_base_url", "https://openrouter.ai/api/v1")
	url_edit.text = "http://127.0.0.1:1234/v1"
	model_edit.text = "local-llama"
	tab_node.call(&"_on_cloud_apply_model_pressed", "custom")
	check_fn.call(
		str(data_store.get(&"provider")) == "custom"
		and str(data_store.get(&"custom_base_url")) == "http://127.0.0.1:1234/v1"
		and str(data_store.get(&"custom_model")) == "local-llama",
		"Use ID auto-persists typed Custom URL instead of keeping OpenRouter default"
	)

	# 4. Malformed/blocked Custom URL shows inline validation error and blocks activation.
	data_store.set(&"provider", "ollama")
	data_store.set(&"custom_base_url", "https://openrouter.ai/api/v1")
	url_edit.text = "http://192.168.1.50:1234/v1"
	model_edit.text = "lan-model"
	tab_node.call(&"_on_cloud_apply_model_pressed", "custom")
	check_fn.call(
		str(data_store.get(&"provider")) == "ollama"
		and str(data_store.get(&"custom_base_url")) == "https://openrouter.ai/api/v1"
		and status_lbl.text.to_lower().contains("loopback"),
		"Blocked remote http:// Custom URL shows inline validation feedback and blocks activation"
	)

	# 5. OllamaClient.parse_endpoint_url cases.
	var ep_port: Dictionary = (
		oll_gd.call(&"parse_endpoint_url", "http://127.0.0.1:11435") as Dictionary
		if oll_gd != null else {}
	)
	var ep_short: Dictionary = (
		oll_gd.call(&"parse_endpoint_url", "127.0.0.1:11436") as Dictionary
		if oll_gd != null else {}
	)
	var ep_v6: Dictionary = (
		oll_gd.call(&"parse_endpoint_url", "http://[::1]:11437") as Dictionary
		if oll_gd != null else {}
	)
	var ep_tls: Dictionary = (
		oll_gd.call(&"parse_endpoint_url", "https://ollama.example.invalid:8443/sub/") as Dictionary
		if oll_gd != null else {}
	)
	check_fn.call(
		bool(ep_port.get("valid", false)) and int(ep_port.get("port", 0)) == 11435
		and bool(ep_short.get("valid", false)) and int(ep_short.get("port", 0)) == 11436
		and bool(ep_v6.get("valid", false)) and str(ep_v6.get("host", "")) == "::1"
		and bool(ep_tls.get("valid", false)) and bool(ep_tls.get("use_tls", false))
		and int(ep_tls.get("port", 0)) == 8443 and str(ep_tls.get("base_path", "")) == "/sub",
		"OllamaClient.parse_endpoint_url parses custom port, shorthand, IPv6, and HTTPS proxy"
	)

	# 6. Ollama Server URL UI Save, Reset, remote launch guard, and persistence.
	var oll_edit: LineEdit = tab_node.get(&"_ollama_url_edit") as LineEdit
	var oll_status: Label = tab_node.get(&"_ollama_url_status_label") as Label
	var launch_btn: Button = tab_node.get(&"_launch_serve_btn") as Button
	var ollama_node: Node = ai_backend.get(&"ollama") as Node

	oll_edit.text = "http://127.0.0.1:11435"
	tab_node.call(&"_on_save_ollama_url_pressed")
	data_store.call(&"_load_settings")
	check_fn.call(
		str(data_store.get(&"ollama_base_url")) == "http://127.0.0.1:11435"
		and str(data_store.call(&"get_effective_ollama_base_url")) == "http://127.0.0.1:11435"
		and launch_btn.visible,
		"Ollama Server URL Save persists custom localhost port and keeps launch button visible"
	)

	oll_edit.text = "https://ollama.example.invalid/api-proxy"
	tab_node.call(&"_on_save_ollama_url_pressed")
	check_fn.call(
		str(data_store.get(&"ollama_base_url")) == "https://ollama.example.invalid/api-proxy"
		and not launch_btn.visible
		and oll_status.visible
		and ollama_node != null and int(ollama_node.call(&"launch_ollama_serve")) == -1,
		"Remote HTTPS Ollama URL hides launch button, shows hint, and blocks launch_ollama_serve"
	)

	oll_edit.text = "http://192.168.1.99:11434"
	tab_node.call(&"_on_save_ollama_url_pressed")
	check_fn.call(
		str(data_store.get(&"ollama_base_url")) == "https://ollama.example.invalid/api-proxy"
		and oll_status.visible and oll_status.text.to_lower().contains("loopback"),
		"Blocked remote http:// Ollama URL shows inline error without overwriting saved URL"
	)

	tab_node.call(&"_on_reset_ollama_url_pressed")
	check_fn.call(
		str(data_store.get(&"ollama_base_url")).is_empty()
		and launch_btn.visible,
		"Ollama Server URL Reset clears override and restores local default"
	)

	# 7. OllamaClient.resolve_ollama_executable across macOS, Windows, Linux, and fallbacks.
	if oll_gd != null:
		var mac_hb: String = str(oll_gd.call(
			&"resolve_ollama_executable", "macOS", {},
			func(p: String) -> bool: return p == "/opt/homebrew/bin/ollama"
		))
		var mac_ul: String = str(oll_gd.call(
			&"resolve_ollama_executable", "macOS", {},
			func(p: String) -> bool: return p == "/usr/local/bin/ollama"
		))
		var mac_app: String = str(oll_gd.call(
			&"resolve_ollama_executable", "macOS", {},
			func(p: String) -> bool:
				return p == "/Applications/Ollama.app/Contents/Resources/ollama"
		))
		var mac_fb: String = str(oll_gd.call(
			&"resolve_ollama_executable", "macOS", {},
			func(_p: String) -> bool: return false
		))
		check_fn.call(
			mac_hb == "/opt/homebrew/bin/ollama"
			and mac_ul == "/usr/local/bin/ollama"
			and mac_app == "/Applications/Ollama.app/Contents/Resources/ollama"
			and mac_fb == "ollama",
			"OllamaClient.resolve_ollama_executable resolves macOS install paths and fallback"
		)

		var win_env: Dictionary = {"LOCALAPPDATA": "C:\\Users\\Test\\AppData\\Local"}
		var win_expected: String = "C:\\Users\\Test\\AppData\\Local\\Programs\\Ollama\\ollama.exe"
		var win_hit: String = str(oll_gd.call(
			&"resolve_ollama_executable", "Windows", win_env,
			func(p: String) -> bool: return p == win_expected
		))
		var win_fb: String = str(oll_gd.call(
			&"resolve_ollama_executable", "Windows", {"LOCALAPPDATA": ""},
			func(_p: String) -> bool: return false
		))
		check_fn.call(
			win_hit == win_expected and win_fb == "ollama.exe",
			"OllamaClient.resolve_ollama_executable resolves Windows LOCALAPPDATA path and fallback"
		)

		var lin_ul: String = str(oll_gd.call(
			&"resolve_ollama_executable", "Linux", {},
			func(p: String) -> bool: return p == "/usr/local/bin/ollama"
		))
		var lin_ub: String = str(oll_gd.call(
			&"resolve_ollama_executable", "Linux", {},
			func(p: String) -> bool: return p == "/usr/bin/ollama"
		))
		var lin_home: String = str(oll_gd.call(
			&"resolve_ollama_executable", "Linux", {"HOME": "/home/tester"},
			func(p: String) -> bool: return p == "/home/tester/.local/bin/ollama"
		))
		var lin_fb: String = str(oll_gd.call(
			&"resolve_ollama_executable", "Linux", {"HOME": ""},
			func(_p: String) -> bool: return false
		))
		check_fn.call(
			lin_ul == "/usr/local/bin/ollama"
			and lin_ub == "/usr/bin/ollama"
			and lin_home == "/home/tester/.local/bin/ollama"
			and lin_fb == "ollama",
			"OllamaClient.resolve_ollama_executable resolves Linux paths and fallback"
		)

	# 8. AISettingsTab post-launch probe retry timer, status transitions, and cancellation.
	var probe_timer: Timer = tab_node.get(&"_launch_probe_timer") as Timer
	var daemon_lbl: Label = tab_node.get(&"_daemon_status_label") as Label
	var pull_btn: Button = tab_node.get(&"_custom_pull_btn") as Button
	check_fn.call(
		probe_timer != null and probe_timer.one_shot
		and not Loc.t("launched_serve_fmt").contains("Click Refresh"),
		"AISettingsTab creates one-shot _launch_probe_timer and uses auto-probe launch copy"
	)

	if probe_timer != null:
		# Bounded retry keeps probing state while attempts remain, then transitions to offline.
		tab_node.set(&"_launch_probe_retries_left", 2)
		tab_node.call(&"_on_launch_probe_timeout")
		var retries_after_first: int = int(tab_node.get(&"_launch_probe_retries_left"))
		tab_node.call(&"_on_ollama_status_changed", false, "connection refused")
		var still_probing: bool = (
			int(tab_node.get(&"_daemon_state")) == 2 and not probe_timer.is_stopped()
		)
		tab_node.call(&"_on_launch_probe_timeout")
		tab_node.call(&"_on_ollama_status_changed", false, "connection refused")
		var exhausted_offline: bool = (
			int(tab_node.get(&"_daemon_state")) == 0
			and int(tab_node.get(&"_launch_probe_retries_left")) == 0
			and probe_timer.is_stopped()
			and pull_btn != null and pull_btn.disabled
		)
		check_fn.call(
			retries_after_first == 1 and still_probing and exhausted_offline,
			"AISettingsTab retries bounded post-launch probes before showing offline error"
		)

		# Connection stops retries and enables pull controls.
		tab_node.set(&"_launch_probe_retries_left", 3)
		probe_timer.start(1.0)
		tab_node.call(&"_on_ollama_status_changed", true, "")
		check_fn.call(
			int(tab_node.get(&"_daemon_state")) == 1
			and int(tab_node.get(&"_launch_probe_retries_left")) == 0
			and probe_timer.is_stopped()
			and pull_btn != null and not pull_btn.disabled,
			"AISettingsTab stops post-launch retries on connection and enables pull controls"
		)

		# Refresh, Save URL, and Reset URL cancel active post-launch retries.
		tab_node.set(&"_launch_probe_retries_left", 3)
		probe_timer.start(1.0)
		tab_node.call(&"_on_refresh_pressed")
		var stopped_refresh: bool = (
			probe_timer.is_stopped() and int(tab_node.get(&"_launch_probe_retries_left")) == 0
		)
		tab_node.set(&"_launch_probe_retries_left", 3)
		probe_timer.start(1.0)
		oll_edit.text = "http://127.0.0.1:11434"
		tab_node.call(&"_on_save_ollama_url_pressed")
		var stopped_save: bool = (
			probe_timer.is_stopped() and int(tab_node.get(&"_launch_probe_retries_left")) == 0
		)
		tab_node.set(&"_launch_probe_retries_left", 3)
		probe_timer.start(1.0)
		tab_node.call(&"_on_reset_ollama_url_pressed")
		var stopped_reset: bool = (
			probe_timer.is_stopped() and int(tab_node.get(&"_launch_probe_retries_left")) == 0
		)
		check_fn.call(
			stopped_refresh and stopped_save and stopped_reset,
			"Refresh, Save URL, and Reset URL cancel pending post-launch retries"
		)

		# Failed launch (pid <= 0 via remote HTTPS guard) sets offline error state and COLOR_ERR.
		data_store.set(&"ollama_base_url", "https://ollama.example.invalid/api-proxy")
		tab_node.call(&"_on_launch_serve_pressed")
		check_fn.call(
			int(tab_node.get(&"_daemon_state")) == 0
			and probe_timer.is_stopped()
			and int(tab_node.get(&"_launch_probe_retries_left")) == 0
			and daemon_lbl != null and daemon_lbl.text == Loc.t("launch_serve_err")
			and pull_btn != null and pull_btn.disabled,
			"Failed launch_ollama_serve sets _daemon_state=0, error text, and disables pull buttons"
		)
		data_store.set(&"ollama_base_url", "")

	if ollama_node != null:
		var tags_http: HTTPRequest = ollama_node.get(&"_tags_http") as HTTPRequest
		if tags_http != null:
			tags_http.cancel_request()
	tab_node.free()
	data_store.set(&"provider", prev_prov)
	data_store.set(&"custom_base_url", prev_url)
	data_store.set(&"custom_preset_name", prev_preset)
	data_store.set(&"custom_model", prev_model)
	data_store.set(&"ollama_base_url", prev_ollama_url)
	data_store.call(&"save_settings")
