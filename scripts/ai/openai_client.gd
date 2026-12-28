## OpenAI and OpenAI-compatible Chat Completions REST client with SSE streaming.
class_name OpenAIClient
extends Node

## Internal state machine for non-blocking HTTP/HTTPS SSE streaming.
enum StreamPhase {
	IDLE,
	CONNECTING,
	STREAMING
}

## Default OpenAI API base URL.
const OPENAI_BASE_URL: String = "https://api.openai.com/v1"

## Safe bounds and default for `max_tokens` / `max_completion_tokens`.
const DEFAULT_MAX_TOKENS: int = 8192
const MIN_MAX_TOKENS: int = 256
const MAX_MAX_TOKENS: int = 65536

## Preset OpenAI models exposed in AI Settings.
const OPENAI_PRESET_MODELS: Array[String] = [
	"gpt-5.2",
	"gpt-4.1",
	"gpt-4o",
	"o3-mini"
]

## One-click base URL presets for OpenAI-compatible providers.
const CUSTOM_URL_PRESETS: Array[Dictionary] = [
	{"name": "OpenRouter", "url": "https://openrouter.ai/api/v1"},
	{"name": "DeepSeek", "url": "https://api.deepseek.com/v1"},
	{"name": "Groq", "url": "https://api.groq.com/openai/v1"},
	{"name": "xAI", "url": "https://api.x.ai/v1"},
	{"name": "Mistral", "url": "https://api.mistral.ai/v1"},
	{"name": "LM Studio", "url": "http://127.0.0.1:1234/v1"},
	{"name": "llama.cpp", "url": "http://127.0.0.1:8080/v1"},
	{"name": "Ollama OpenAI API", "url": "http://127.0.0.1:11434/v1"}
]

## Shared incremental UTF-8 line buffer preload.
const Utf8LineBufferCls = preload("res://scripts/ai/utf8_line_buffer.gd")
const HttpStreamHelperCls = preload("res://scripts/ai/http_stream_helper.gd")
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")
const ReasoningStreamFilterCls = preload("res://scripts/ai/reasoning_stream_filter.gd")

## Header content type string.
const HEADER_JSON: String = "Content-Type: application/json"

## Current phase of SSE streaming state machine.
var _stream_phase: StreamPhase = StreamPhase.IDLE

## Non-blocking HTTPClient for SSE streaming.
var _http_client: HTTPClient = HTTPClient.new()

## One-shot HTTPRequest for API key and endpoint verification.
var _test_http: HTTPRequest = HTTPRequest.new()

## One-shot HTTPRequest for live model catalog fetches.
var _models_http: HTTPRequest = HTTPRequest.new()

## Active provider identifier (`"openai"` or `"custom"`).
var _active_provider_id: String = "openai"

## Active model identifier for the current streaming request.
var _active_model: String = ""

## Provider identifier for in-flight connection test.
var _test_provider_id: String = "openai"

## Provider identifier for in-flight model list fetch.
var _models_provider_id: String = "openai"

## Model name displayed in connection test success feedback.
var _test_model_name: String = ""

## Pending request path (`<base_path>/chat/completions`).
var _pending_uri: String = ""

## Pending JSON request body.
var _pending_body: String = ""

## Active API key (may be empty for local HTTP servers).
var _active_api_key: String = ""

## Incremental UTF-8 line buffer for incoming SSE chunks.
var _sse_buffer: Utf8LineBufferCls = Utf8LineBufferCls.new()

## Raw byte buffer for non-200 error responses during SSE.
var _error_body_bytes: PackedByteArray = PackedByteArray()

## Accumulated response buffer for current generation turn.
var _accumulated_response_buf: StreamTextBufferCls = StreamTextBufferCls.new()

## Compatibility property backed by `_accumulated_response_buf` for tests using get/set.
var _accumulated_response: String:
	get:
		return _accumulated_response_buf.to_text()
	set(value):
		_accumulated_response_buf.set_text(value)

## Coalesced text deltas buffered for once-per-frame emission.
var _frame_token_buffer: StreamTextBufferCls = StreamTextBufferCls.new()

## Latest non-zero completion token count buffered for emission after tokens.
var _pending_usage_tokens: int = 0

## Flag indicating active streaming request.
var _is_streaming: bool = false

## Flag set when SSE receives `[DONE]`.
var _saw_done: bool = false

## Timestamp in microseconds when the active streaming request started.
var _stream_start_usec: int = 0

## Flag preventing duplicate `Events.thinking_started` emissions per turn.
var _thinking_notified: bool = false

## Shared stateful streaming filter for inline `<think>...</think>` tags.
var _reasoning_filter: ReasoningStreamFilterCls = ReasoningStreamFilterCls.new()

## Active output token limit for the in-flight request.
var _active_max_tokens: int = DEFAULT_MAX_TOKENS

## Non-empty finish reason when OpenAI/custom stream stops with `finish_reason == "length"`.
var _truncated_stop_reason: String = ""


## Initializes HTTPRequest child node and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_test_http.max_redirects = 0
	add_child(_test_http)
	_test_http.request_completed.connect(_on_test_completed)
	_models_http.max_redirects = 0
	add_child(_models_http)
	_models_http.request_completed.connect(_on_models_completed)


## Polls non-blocking HTTP/HTTPS SSE client within the per-frame budget while streaming.
func _process(_delta: float) -> void:
	if not _is_streaming or _stream_phase == StreamPhase.IDLE:
		set_process(false)
		return

	var deadline_usec: int = HttpStreamHelperCls.create_deadline_usec()
	var status: HTTPClient.Status = HTTPClient.STATUS_DISCONNECTED
	if _stream_phase == StreamPhase.CONNECTING:
		status = HttpStreamHelperCls.advance_connecting(_http_client, deadline_usec)
		if not _poll_connecting(status):
			return
		status = HttpStreamHelperCls.poll_once(_http_client)
	else:
		status = HttpStreamHelperCls.poll_once(_http_client)

	if status == HTTPClient.STATUS_BODY:
		HttpStreamHelperCls.drain_body_chunks(_http_client, _process_sse_chunk, deadline_usec)
		_flush_frame_updates()
		if not _is_streaming:
			return
		status = _http_client.get_status()

	match status:
		HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_BODY:
			pass
		HTTPClient.STATUS_CONNECTED:
			_handle_stream_closed()
		HTTPClient.STATUS_DISCONNECTED:
			_handle_stream_closed()
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_finish_stream(true, Loc.t("err_provider_connect_fmt") % _label())


## Returns true if `model_name` targets an OpenAI reasoning model (e.g. `o1`, `o3`, `o4`, `gpt-5.2`).
static func is_reasoning_model(model_name: String) -> bool:
	var norm: String = model_name.strip_edges().to_lower()
	var slash_idx: int = norm.rfind("/")
	if slash_idx >= 0:
		norm = norm.substr(slash_idx + 1)
	return (
		norm == "o1"
		or norm.begins_with("o1-")
		or norm == "o3"
		or norm.begins_with("o3-")
		or norm == "o4"
		or norm.begins_with("o4-")
		or norm == "gpt-5"
		or norm.begins_with("gpt-5-")
		or norm.begins_with("gpt-5.")
	)


## Builds the Chat Completions JSON dictionary, mapping output caps and reasoning options.
static func build_chat_payload(
	provider_id: String,
	model_name: String,
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	max_tokens: int = DEFAULT_MAX_TOKENS
) -> Dictionary:
	var reasoning: bool = is_reasoning_model(model_name)
	var resolved_max_tokens: int = clampi(max_tokens, MIN_MAX_TOKENS, MAX_MAX_TOKENS)
	var resolved_temp: float = snappedf(clampf(temperature, 0.0, 2.0), 0.01)
	var messages: Array[Dictionary] = []
	if not system_prompt.strip_edges().is_empty():
		var sys_role: String = "developer" if reasoning else "system"
		messages.append({"role": sys_role, "content": system_prompt})
	messages.append({"role": "user", "content": user_prompt})

	var payload: Dictionary = {
		"model": model_name,
		"stream": true,
		"messages": messages
	}
	if reasoning:
		payload["max_completion_tokens"] = resolved_max_tokens
	else:
		payload["temperature"] = resolved_temp
		payload["max_tokens"] = resolved_max_tokens
	if provider_id == "openai":
		payload["stream_options"] = {"include_usage": true}
	return payload


## Returns true if an OpenAI `finish_reason` indicates generation stopped due to a token limit.
static func is_truncation_stop_reason(finish_reason: String) -> bool:
	return finish_reason.strip_edges().to_lower() == "length"


## Returns true if a request is currently in flight on this client.
func is_streaming() -> bool:
	return _is_streaming


## Starts streaming generation via `POST <base_path>/chat/completions`.
func start_chat_stream(
	provider_id: String,
	base_url: String,
	api_key: String,
	model_name: String,
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	max_tokens: int = DEFAULT_MAX_TOKENS
) -> void:
	var clean_url: String = base_url.strip_edges()
	var clean_key: String = api_key.strip_edges()
	var clean_model: String = model_name.strip_edges()
	_active_provider_id = provider_id.strip_edges()
	if _active_provider_id.is_empty():
		_active_provider_id = "openai"

	if clean_url.is_empty() and _active_provider_id == "openai":
		clean_url = OPENAI_BASE_URL
	var parsed_url: Dictionary = _parse_base_url(clean_url)
	var host: String = str(parsed_url.get("host", ""))
	if host.is_empty():
		var parse_err: String = str(parsed_url.get("error", ""))
		if parse_err.is_empty():
			Events.generation_error.emit(Loc.t("err_provider_url_invalid_fmt") % _label())
		else:
			Events.generation_error.emit("%s: %s" % [_label(), parse_err])
		return

	var use_tls: bool = bool(parsed_url.get("use_tls", true))
	if clean_key.is_empty() and (use_tls or _active_provider_id == "openai"):
		Events.generation_error.emit(Loc.t("err_provider_key_missing_fmt") % _label())
		return

	if clean_model.is_empty():
		if _active_provider_id == "openai":
			clean_model = OPENAI_PRESET_MODELS[1]
		else:
			Events.generation_error.emit(Loc.t("err_provider_model_empty_fmt") % _label())
			return

	if _is_streaming:
		stop_stream()

	_active_api_key = clean_key
	_active_model = clean_model
	_active_max_tokens = clampi(max_tokens, MIN_MAX_TOKENS, MAX_MAX_TOKENS)
	_truncated_stop_reason = ""
	_stream_start_usec = Time.get_ticks_usec()
	_sse_buffer.clear()
	_error_body_bytes.clear()
	_accumulated_response_buf.clear()
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_saw_done = false
	_thinking_notified = false
	_reasoning_filter.reset()

	var payload: Dictionary = build_chat_payload(
		_active_provider_id,
		clean_model,
		system_prompt,
		user_prompt,
		temperature,
		_active_max_tokens
	)
	_pending_body = JSON.stringify(payload)
	var base_path: String = str(parsed_url.get("base_path", ""))
	_pending_uri = base_path + "/chat/completions"

	var port: int = int(parsed_url.get("port", 443 if use_tls else 80))
	var tls_opts: TLSOptions = TLSOptions.client() if use_tls else null
	var conn_err: Error = _http_client.connect_to_host(host, port, tls_opts)
	if conn_err != OK:
		_finish_stream(true, Loc.t("err_provider_connect_fmt") % _label())
		return

	_stream_phase = StreamPhase.CONNECTING
	_is_streaming = true
	set_process(true)
	print("OpenAIClient: Streaming started (", _active_provider_id, ") model=", clean_model)


## Aborts active OpenAI/compatible SSE stream.
func stop_stream() -> void:
	if not _is_streaming:
		return
	print("OpenAIClient: Stopping active generation")
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_reasoning_filter.reset()
	_truncated_stop_reason = ""
	_finish_stream(false, "", true)


## Verifies endpoint and model availability via `GET <base_url>/models`.
func test_connection(
	provider_id: String,
	base_url: String,
	api_key: String,
	model_name: String
) -> void:
	var pid: String = provider_id.strip_edges()
	if pid.is_empty():
		pid = "openai"
	_test_provider_id = pid
	_test_model_name = model_name.strip_edges()

	var clean_url: String = base_url.strip_edges()
	if clean_url.is_empty() and pid == "openai":
		clean_url = OPENAI_BASE_URL
	var parsed_url: Dictionary = _parse_base_url(clean_url)
	if str(parsed_url.get("host", "")).is_empty():
		var parse_err: String = str(parsed_url.get("error", ""))
		if parse_err.is_empty():
			parse_err = Loc.t("err_base_url_invalid")
		Events.provider_test_completed.emit(pid, false, parse_err)
		return

	var clean_key: String = api_key.strip_edges()
	var use_tls: bool = bool(parsed_url.get("use_tls", true))
	if clean_key.is_empty() and (use_tls or pid == "openai"):
		Events.provider_test_completed.emit(pid, false, Loc.t("err_api_key_empty"))
		return

	if _test_model_name.is_empty():
		Events.provider_test_completed.emit(
			pid,
			false,
			Loc.t("err_provider_model_empty_fmt") % _label_for(pid)
		)
		return

	if _test_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_test_http.cancel_request()

	var headers: PackedStringArray = PackedStringArray()
	if not clean_key.is_empty():
		headers.append("Authorization: Bearer " + clean_key)

	var url: String = str(parsed_url.get("normalized_url", "")) + "/models"
	var err: Error = _test_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.provider_test_completed.emit(pid, false, "HTTP request failed: %d" % err)


## Fetches live model IDs via `GET <base_url>/models` and emits `provider_models_fetched`.
func fetch_models(provider_id: String, base_url: String, api_key: String) -> void:
	var pid: String = provider_id.strip_edges()
	if pid.is_empty():
		pid = "openai"
	_models_provider_id = pid
	var empty_models: Array[String] = []

	var clean_url: String = base_url.strip_edges()
	if clean_url.is_empty() and pid == "openai":
		clean_url = OPENAI_BASE_URL
	var parsed_url: Dictionary = _parse_base_url(clean_url)
	if str(parsed_url.get("host", "")).is_empty():
		var parse_err: String = str(parsed_url.get("error", ""))
		if parse_err.is_empty():
			parse_err = Loc.t("err_base_url_invalid")
		Events.provider_models_fetched.emit(pid, false, empty_models, parse_err)
		return

	var clean_key: String = api_key.strip_edges()
	var use_tls: bool = bool(parsed_url.get("use_tls", true))
	if clean_key.is_empty() and (use_tls or pid == "openai"):
		Events.provider_models_fetched.emit(pid, false, empty_models, Loc.t("err_api_key_empty"))
		return

	if _models_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_models_http.cancel_request()

	var headers: PackedStringArray = PackedStringArray()
	if not clean_key.is_empty():
		headers.append("Authorization: Bearer " + clean_key)

	var url: String = str(parsed_url.get("normalized_url", "")) + "/models"
	var err: Error = _models_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.provider_models_fetched.emit(
			pid,
			false,
			empty_models,
			"HTTP request failed: %d" % err
		)


## Parses an OpenAI-compatible `/models` JSON response into `{"valid": bool, "models": Array}`.
static func parse_models_response(raw_body: String) -> Dictionary:
	var models: Array[String] = []
	var json: JSON = JSON.new()
	if json.parse(raw_body) != OK or not (json.data is Dictionary):
		return {"valid": false, "models": models}
	var root: Dictionary = json.data as Dictionary
	var data_var: Variant = root.get("data")
	if not (data_var is Array):
		return {"valid": false, "models": models}
	var seen: Dictionary = {}
	var data_arr: Array = data_var
	for item_var: Variant in data_arr:
		if not (item_var is Dictionary):
			continue
		var entry: Dictionary = item_var
		var model_id: String = str(entry.get("id", "")).strip_edges()
		if not model_id.is_empty() and not seen.has(model_id):
			seen[model_id] = true
			models.append(model_id)
	models.sort()
	return {"valid": true, "models": models}


## Parses `http(s)://host[:port][/base_path]` into validated connection components.
static func parse_base_url(raw_url: String) -> Dictionary:
	var cleaned: String = raw_url.strip_edges()
	while cleaned.ends_with("/"):
		cleaned = cleaned.substr(0, cleaned.length() - 1)
	if cleaned.is_empty():
		return _invalid_url_result("Base URL is empty.")

	var lower_url: String = cleaned.to_lower()
	var use_tls: bool = true
	var default_port: int = 443
	if lower_url.begins_with("https://"):
		cleaned = cleaned.substr(8)
	elif lower_url.begins_with("http://"):
		cleaned = cleaned.substr(7)
		use_tls = false
		default_port = 80
	else:
		return _invalid_url_result(
			"Base URL must start with https:// (or http:// for localhost)."
		)

	var slash_idx: int = cleaned.find("/")
	var host_port: String = cleaned
	var base_path: String = ""
	if slash_idx >= 0:
		host_port = cleaned.substr(0, slash_idx)
		base_path = cleaned.substr(slash_idx)

	var parsed_hp: Dictionary = _parse_host_port(host_port, default_port)
	var host: String = str(parsed_hp.get("host", ""))
	if host.is_empty():
		return _invalid_url_result(str(parsed_hp.get("error", "Base URL is invalid.")))

	if not use_tls and not is_loopback_host(host):
		return _invalid_url_result(
			"Plain http:// is only allowed for loopback hosts "
			+ "(localhost, 127.0.0.1, [::1]). Use https:// for remote hosts."
		)

	var port: int = int(parsed_hp.get("port", default_port))
	var scheme: String = "https" if use_tls else "http"
	var url_host: String = "[%s]" % host if host.contains(":") else host
	var port_suffix: String = "" if port == default_port else ":%d" % port
	var normalized_url: String = "%s://%s%s%s" % [scheme, url_host, port_suffix, base_path]
	return {
		"use_tls": use_tls,
		"host": host,
		"port": port,
		"base_path": base_path,
		"normalized_url": normalized_url,
		"error": ""
	}


## Instance wrapper around `parse_base_url` preserved for existing callers and tests.
func _parse_base_url(raw_url: String) -> Dictionary:
	return parse_base_url(raw_url)


## Returns a standardized error dictionary for invalid base URLs.
static func _invalid_url_result(error_msg: String) -> Dictionary:
	return {
		"use_tls": true,
		"host": "",
		"port": 443,
		"base_path": "",
		"normalized_url": "",
		"error": error_msg
	}


## Parses `host[:port]` or bracketed IPv6 `[host][:port]` into host and port.
static func _parse_host_port(host_port: String, default_port: int) -> Dictionary:
	var raw_hp: String = host_port.strip_edges()
	if raw_hp.is_empty() or raw_hp.contains("@") or raw_hp.contains("?") or raw_hp.contains("#"):
		return {"host": "", "port": default_port, "error": "Base URL host is invalid."}
	if raw_hp.begins_with("["):
		return _parse_bracketed_host_port(raw_hp, default_port)
	return _parse_plain_host_port(raw_hp, default_port)


## Parses a bracketed IPv6 authority such as `[::1]` or `[::1]:8080`.
static func _parse_bracketed_host_port(raw_hp: String, default_port: int) -> Dictionary:
	var close_idx: int = raw_hp.find("]")
	if close_idx <= 1:
		return {"host": "", "port": default_port, "error": "Base URL has invalid IPv6 host."}
	var ipv6_host: String = raw_hp.substr(1, close_idx - 1).strip_edges()
	var remainder: String = raw_hp.substr(close_idx + 1)
	if ipv6_host.is_empty() or ipv6_host.contains("[") or ipv6_host.contains("]"):
		return {"host": "", "port": default_port, "error": "Base URL has invalid IPv6 host."}
	if remainder.is_empty():
		return {"host": ipv6_host, "port": default_port, "error": ""}
	if not remainder.begins_with(":"):
		return {"host": "", "port": default_port, "error": "Base URL has invalid port."}
	var parsed_port: int = _parse_port(remainder.substr(1))
	if parsed_port <= 0:
		return {"host": "", "port": default_port, "error": "Base URL has invalid port."}
	return {"host": ipv6_host, "port": parsed_port, "error": ""}


## Parses a non-bracketed `host[:port]` authority.
static func _parse_plain_host_port(raw_hp: String, default_port: int) -> Dictionary:
	var host: String = raw_hp
	var port: int = default_port
	var colon_idx: int = raw_hp.rfind(":")
	if colon_idx == 0:
		return {"host": "", "port": default_port, "error": "Base URL host is empty."}
	if colon_idx > 0:
		var parsed_port: int = _parse_port(raw_hp.substr(colon_idx + 1))
		if parsed_port <= 0:
			return {"host": "", "port": default_port, "error": "Base URL has invalid port."}
		port = parsed_port
		host = raw_hp.substr(0, colon_idx)
	host = host.strip_edges()
	if (
		host.is_empty()
		or host.contains(":")
		or host.contains("[")
		or host.contains("]")
		or host.contains(" ")
	):
		return {"host": "", "port": default_port, "error": "Base URL host is invalid."}
	return {"host": host, "port": port, "error": ""}


## Parses a TCP port string in range 1..65535, returning -1 if invalid.
static func _parse_port(port_str: String) -> int:
	if not port_str.is_valid_int():
		return -1
	var parsed_port: int = int(port_str)
	if parsed_port <= 0 or parsed_port > 65535:
		return -1
	return parsed_port


## Returns true if host is a loopback address permitted for plain HTTP.
static func is_loopback_host(host: String) -> bool:
	var lower_host: String = host.strip_edges().to_lower()
	return lower_host == "localhost" or lower_host == "127.0.0.1" or lower_host == "::1"


## Instance wrapper around `is_loopback_host` preserved for existing callers.
func _is_loopback_host(host: String) -> bool:
	return is_loopback_host(host)


## Handles HTTPClient status transitions while establishing connection.
## Returns true if the request was dispatched and polling should continue this frame.
func _poll_connecting(status: HTTPClient.Status) -> bool:
	match status:
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING:
			return false
		HTTPClient.STATUS_CONNECTED:
			var headers: PackedStringArray = PackedStringArray([HEADER_JSON])
			if not _active_api_key.is_empty():
				headers.append("Authorization: Bearer " + _active_api_key)
			var req_err: Error = _http_client.request(
				HTTPClient.METHOD_POST,
				_pending_uri,
				headers,
				_pending_body
			)
			if req_err != OK:
				_finish_stream(true, "Failed to send " + _label() + " SSE request")
				return false
			_stream_phase = StreamPhase.STREAMING
			return true
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_CONNECTION_ERROR:
			_finish_stream(true, Loc.t("err_provider_connect_fmt") % _label())
		_:
			_finish_stream(true, Loc.t("err_provider_connect_fmt") % _label())
	return false


## Parses a single SSE body chunk. Returns false if streaming ended mid-chunk.
func _process_sse_chunk(chunk: PackedByteArray) -> bool:
	var response_code: int = _http_client.get_response_code()
	if response_code >= 400:
		_error_body_bytes.append_array(chunk)
		return true

	_process_sse_lines(_sse_buffer.push_chunk(chunk))
	return _is_streaming


## Parses complete SSE lines and dispatches OpenAI-compatible delta payloads.
func _process_sse_lines(lines: PackedStringArray) -> bool:
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if not line.begins_with("data:"):
			continue
		var json_part: String = line.substr(5).strip_edges()
		if json_part.is_empty():
			continue
		if json_part == "[DONE]":
			_saw_done = true
			continue

		var parsed: Variant = JSON.parse_string(json_part)
		if parsed is Dictionary:
			var resp_dict: Dictionary = parsed
			if not _handle_sse_payload(resp_dict):
				return false
	return _is_streaming


## Computes streaming throughput in tokens/sec with a 1 ms floor to prevent division by zero.
static func compute_tokens_per_sec(
	total_tokens: int,
	start_usec: int,
	now_usec: int = -1
) -> float:
	if total_tokens <= 0 or start_usec <= 0:
		return 0.0
	var end_usec: int = Time.get_ticks_usec() if now_usec < 0 else now_usec
	var elapsed_sec: float = maxf(float(end_usec - start_usec) / 1000000.0, 0.001)
	return float(total_tokens) / elapsed_sec


## Processes a single parsed OpenAI SSE chunk payload. Returns false if stream failed.
func _handle_sse_payload(resp_dict: Dictionary) -> bool:
	if resp_dict.has("error"):
		_flush_frame_updates()
		if _is_streaming:
			_finish_stream(true, _extract_api_error(JSON.stringify(resp_dict), 500))
		return false

	var choices_var: Variant = resp_dict.get("choices")
	if choices_var is Array:
		var choices_arr: Array = choices_var
		if not choices_arr.is_empty() and choices_arr[0] is Dictionary:
			var choice_dict: Dictionary = choices_arr[0]
			var delta_var: Variant = choice_dict.get("delta")
			if delta_var is Dictionary:
				var delta_dict: Dictionary = delta_var
				if (
					_has_non_empty_field(delta_dict, "reasoning_content")
					or _has_non_empty_field(delta_dict, "reasoning")
				):
					_notify_thinking_started()
				var content_var: Variant = delta_dict.get("content")
				if content_var != null:
					var text_val: String = str(content_var)
					if not text_val.is_empty():
						var visible: String = _reasoning_filter.push(text_val)
						if _reasoning_filter.has_seen_thinking():
							_notify_thinking_started()
						if not visible.is_empty():
							_accumulated_response_buf.append(visible)
							_frame_token_buffer.append(visible)
			var finish_var: Variant = choice_dict.get("finish_reason")
			if finish_var != null:
				var finish_reason: String = str(finish_var).strip_edges()
				if is_truncation_stop_reason(finish_reason):
					_truncated_stop_reason = finish_reason

	var usage_var: Variant = resp_dict.get("usage")
	if usage_var is Dictionary:
		var usage_dict: Dictionary = usage_var
		var out_tokens: int = int(usage_dict.get("completion_tokens", 0))
		if out_tokens > 0:
			_pending_usage_tokens = out_tokens
	return true


## Emits coalesced tokens and pending usage metrics for the current frame in strict order.
func _flush_frame_updates() -> void:
	if not _frame_token_buffer.is_empty():
		Events.token_received.emit(_frame_token_buffer.take_text())
	if _is_streaming and _pending_usage_tokens > 0:
		var out_tokens: int = _pending_usage_tokens
		_pending_usage_tokens = 0
		var tok_per_sec: float = compute_tokens_per_sec(out_tokens, _stream_start_usec)
		Events.stream_metrics_updated.emit(tok_per_sec, out_tokens)


## Returns true if `dict[key]` exists, is non-null, and converts to a non-empty string.
static func _has_non_empty_field(dict: Dictionary, key: String) -> bool:
	var val: Variant = dict.get(key)
	return val != null and not str(val).is_empty()


## Emits `Events.thinking_started` once per generation turn before visible text arrives.
func _notify_thinking_started() -> void:
	if not _thinking_notified and _accumulated_response_buf.is_empty():
		_thinking_notified = true
		Events.thinking_started.emit(_active_model)


## Finalizes stream when connection returns to connected or disconnected state.
func _handle_stream_closed() -> void:
	if not _error_body_bytes.is_empty():
		var code: int = _http_client.get_response_code()
		_finish_stream(true, _extract_api_error(_error_body_bytes.get_string_from_utf8(), code))
		return
	_process_sse_lines(_sse_buffer.flush())
	if not _is_streaming:
		return
	var tail: String = _reasoning_filter.flush(true)
	if not tail.is_empty():
		_accumulated_response_buf.append(tail)
		_frame_token_buffer.append(tail)
	_flush_frame_updates()
	if not _is_streaming:
		return
	if not _accumulated_response_buf.is_empty() or _saw_done:
		_finish_stream(false, "")
	else:
		_finish_stream(true, _label() + " SSE closed with empty response")


## Finalizes active request and emits completion, cancellation, or error signal.
func _finish_stream(has_error: bool, error_msg: String, cancelled: bool = false) -> void:
	var trunc_reason: String = _truncated_stop_reason
	var max_tok: int = _active_max_tokens
	var provider_id: String = _active_provider_id
	_is_streaming = false
	_stream_phase = StreamPhase.IDLE
	_pending_body = ""
	_pending_uri = ""
	_active_api_key = ""
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_truncated_stop_reason = ""
	_saw_done = false
	_stream_start_usec = 0
	_thinking_notified = false
	_reasoning_filter.reset()
	_sse_buffer.clear()
	_error_body_bytes.clear()
	set_process(false)
	_http_client.close()

	if cancelled:
		Events.generation_cancelled.emit()
		print("OpenAIClient: Request cancelled, chars=", _accumulated_response_buf.length())
	elif has_error:
		Events.generation_error.emit(error_msg)
		print("OpenAIClient: Request finished, chars=", _accumulated_response_buf.length())
	else:
		var final_text: String = _accumulated_response_buf.to_text()
		if not trunc_reason.is_empty():
			Events.generation_truncated.emit(provider_id, trunc_reason, max_tok)
		Events.generation_finished.emit(final_text)
		print("OpenAIClient: Request finished, chars=", final_text.length())


## Returns display label for current active provider ID.
func _label() -> String:
	return _label_for(_active_provider_id)


## Returns display label for a given provider ID (`"openai"` or `"custom"`).
func _label_for(provider_id: String) -> String:
	return (
		Loc.t("provider_openai_name")
		if provider_id == "openai"
		else Loc.t("provider_custom_name")
	)


## Extracts human-readable error message from OpenAI-compatible JSON error body.
func _extract_api_error(
	raw_body: String,
	response_code: int,
	provider_id: String = ""
) -> String:
	var lbl: String = _label() if provider_id.is_empty() else _label_for(provider_id)
	var parsed: Variant = JSON.parse_string(raw_body)
	if parsed is Dictionary:
		var root: Dictionary = parsed
		var err_var: Variant = root.get("error")
		if err_var is Dictionary:
			var err_dict: Dictionary = err_var
			var msg_var: Variant = err_dict.get("message")
			if msg_var != null:
				return "%s API %d: %s" % [lbl, response_code, str(msg_var)]
		elif err_var != null:
			return "%s API %d: %s" % [lbl, response_code, str(err_var)]
	return "%s API error %d" % [lbl, response_code]


## Handles connection test completion for OpenAI or Custom endpoint verification.
func _on_test_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		Events.provider_test_completed.emit(
			_test_provider_id,
			false,
			"Network failure (code %d)" % result
		)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code != 200:
		var err_msg: String = _extract_api_error(body_str, response_code, _test_provider_id)
		Events.provider_test_completed.emit(_test_provider_id, false, err_msg)
		return

	var target_model: String = _test_model_name.strip_edges()
	if target_model.is_empty():
		Events.provider_test_completed.emit(
			_test_provider_id,
			false,
			Loc.t("err_provider_model_empty_fmt") % _label_for(_test_provider_id)
		)
		return

	var parsed: Dictionary = parse_models_response(body_str)
	var models: Array[String] = []
	var models_var: Variant = parsed.get("models")
	if models_var is Array:
		models.assign(models_var as Array)
	if models.is_empty():
		if _test_provider_id == "custom":
			Events.provider_test_completed.emit(
				_test_provider_id,
				false,
				Loc.t("warn_custom_model_unverified_fmt") % target_model
			)
		else:
			Events.provider_test_completed.emit(
				_test_provider_id,
				false,
				Loc.t("err_model_not_found_fmt") % target_model
			)
		return

	if not models.has(target_model):
		Events.provider_test_completed.emit(
			_test_provider_id,
			false,
			Loc.t("err_model_not_found_fmt") % target_model
		)
		return

	var ok_msg: String = "Connected to %s (%s)" % [
		"OpenAI" if _test_provider_id == "openai" else "Custom API",
		target_model
	]
	Events.provider_test_completed.emit(_test_provider_id, true, ok_msg)


## Handles live `/models` catalog fetch completion for OpenAI or Custom endpoints.
func _on_models_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var empty_models: Array[String] = []
	if result != HTTPRequest.RESULT_SUCCESS:
		Events.provider_models_fetched.emit(
			_models_provider_id,
			false,
			empty_models,
			"Network failure (code %d)" % result
		)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code != 200:
		var err_msg: String = _extract_api_error(body_str, response_code, _models_provider_id)
		Events.provider_models_fetched.emit(_models_provider_id, false, empty_models, err_msg)
		return

	var parsed: Dictionary = parse_models_response(body_str)
	var models: Array[String] = []
	var models_var: Variant = parsed.get("models")
	if models_var is Array:
		models.assign(models_var as Array)
	if models.is_empty():
		Events.provider_models_fetched.emit(
			_models_provider_id,
			false,
			empty_models,
			Loc.t("err_no_models_returned")
		)
		return

	Events.provider_models_fetched.emit(
		_models_provider_id,
		true,
		models,
		Loc.t("fetched_models_fmt") % models.size()
	)
