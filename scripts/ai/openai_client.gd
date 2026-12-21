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
	{"name": "Mistral", "url": "https://api.mistral.ai/v1"}
]

## Header content type string.
const HEADER_JSON: String = "Content-Type: application/json"

## Current phase of SSE streaming state machine.
var _stream_phase: StreamPhase = StreamPhase.IDLE

## Non-blocking HTTPClient for SSE streaming.
var _http_client: HTTPClient = HTTPClient.new()

## One-shot HTTPRequest for API key and endpoint verification.
var _test_http: HTTPRequest = HTTPRequest.new()

## Active provider identifier (`"openai"` or `"custom"`).
var _active_provider_id: String = "openai"

## Provider identifier for in-flight connection test.
var _test_provider_id: String = "openai"

## Model name displayed in connection test success feedback.
var _test_model_name: String = ""

## Pending request path (`<base_path>/chat/completions`).
var _pending_uri: String = ""

## Pending JSON request body.
var _pending_body: String = ""

## Active API key (may be empty for local HTTP servers).
var _active_api_key: String = ""

## Buffer for incoming SSE text chunks.
var _sse_buffer: String = ""

## Buffer for non-200 error response bytes during SSE.
var _error_body_buffer: String = ""

## Accumulated response text for current generation turn.
var _accumulated_response: String = ""

## Coalesced text deltas buffered for once-per-frame emission.
var _frame_token_buffer: String = ""

## Latest non-zero completion token count buffered for emission after tokens.
var _pending_usage_tokens: int = 0

## Flag indicating active streaming request.
var _is_streaming: bool = false

## Flag set when SSE receives `[DONE]`.
var _saw_done: bool = false


## Initializes HTTPRequest child node and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_child(_test_http)
	_test_http.request_completed.connect(_on_test_completed)


## Polls non-blocking HTTP/HTTPS SSE client within the per-frame budget while streaming.
func _process(_delta: float) -> void:
	if not _is_streaming or _stream_phase == StreamPhase.IDLE:
		set_process(false)
		return

	var deadline_usec: int = HttpStreamHelper.create_deadline_usec()
	var status: HTTPClient.Status = HTTPClient.STATUS_DISCONNECTED
	if _stream_phase == StreamPhase.CONNECTING:
		status = HttpStreamHelper.advance_connecting(_http_client, deadline_usec)
		if not _poll_connecting(status):
			return
		status = HttpStreamHelper.poll_once(_http_client)
	else:
		status = HttpStreamHelper.poll_once(_http_client)

	if status == HTTPClient.STATUS_BODY:
		HttpStreamHelper.drain_body_chunks(_http_client, _process_sse_chunk, deadline_usec)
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
			_finish_stream(true, _label() + " HTTP connection error")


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
	temperature: float = 0.7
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
		Events.generation_error.emit(_label() + " base URL is invalid or empty.")
		return

	var use_tls: bool = bool(parsed_url.get("use_tls", true))
	if clean_key.is_empty() and (use_tls or _active_provider_id == "openai"):
		Events.generation_error.emit(_label() + " API key is empty. Set it in AI Settings.")
		return

	if clean_model.is_empty():
		if _active_provider_id == "openai":
			clean_model = OPENAI_PRESET_MODELS[1]
		else:
			Events.generation_error.emit(_label() + " model ID is empty. Set it in AI Settings.")
			return

	if _is_streaming:
		stop_stream()

	_active_api_key = clean_key
	_sse_buffer = ""
	_error_body_buffer = ""
	_accumulated_response = ""
	_frame_token_buffer = ""
	_pending_usage_tokens = 0
	_saw_done = false

	var messages: Array[Dictionary] = []
	if not system_prompt.strip_edges().is_empty():
		messages.append({"role": "system", "content": system_prompt})
	messages.append({"role": "user", "content": user_prompt})

	var payload: Dictionary = {
		"model": clean_model,
		"stream": true,
		"messages": messages,
		"temperature": temperature
	}
	_pending_body = JSON.stringify(payload)
	var base_path: String = str(parsed_url.get("base_path", ""))
	_pending_uri = base_path + "/chat/completions"

	var port: int = int(parsed_url.get("port", 443 if use_tls else 80))
	var tls_opts: TLSOptions = TLSOptions.client() if use_tls else null
	var conn_err: Error = _http_client.connect_to_host(host, port, tls_opts)
	if conn_err != OK:
		_finish_stream(true, "Failed to initialize connection to " + _label())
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
	_frame_token_buffer = ""
	_pending_usage_tokens = 0
	_finish_stream(false, "")


## Verifies endpoint via `GET <base_url>/models` and emits [signal Events.provider_test_completed].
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

	var clean_url: String = base_url.strip_edges().trim_suffix("/")
	if clean_url.is_empty() and pid == "openai":
		clean_url = OPENAI_BASE_URL
	var parsed_url: Dictionary = _parse_base_url(clean_url)
	if str(parsed_url.get("host", "")).is_empty():
		Events.provider_test_completed.emit(pid, false, "Base URL is invalid or empty")
		return

	var clean_key: String = api_key.strip_edges()
	var use_tls: bool = bool(parsed_url.get("use_tls", true))
	if clean_key.is_empty() and (use_tls or pid == "openai"):
		Events.provider_test_completed.emit(pid, false, "API key is empty")
		return

	if _test_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_test_http.cancel_request()

	var headers: PackedStringArray = PackedStringArray()
	if not clean_key.is_empty():
		headers.append("Authorization: Bearer " + clean_key)

	var url: String = clean_url + "/models"
	var err: Error = _test_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.provider_test_completed.emit(pid, false, "HTTP request failed: %d" % err)


## Parses `http(s)://host[:port][/base_path]` into connection components.
func _parse_base_url(raw_url: String) -> Dictionary:
	var cleaned: String = raw_url.strip_edges()
	while cleaned.ends_with("/"):
		cleaned = cleaned.substr(0, cleaned.length() - 1)
	if cleaned.is_empty():
		return {"use_tls": true, "host": "", "port": 443, "base_path": ""}

	var use_tls: bool = true
	var port: int = 443
	if cleaned.begins_with("https://"):
		cleaned = cleaned.substr(8)
	elif cleaned.begins_with("http://"):
		cleaned = cleaned.substr(7)
		use_tls = false
		port = 80

	var slash_idx: int = cleaned.find("/")
	var host_port: String = cleaned
	var base_path: String = ""
	if slash_idx >= 0:
		host_port = cleaned.substr(0, slash_idx)
		base_path = cleaned.substr(slash_idx)

	var host: String = host_port
	var colon_idx: int = host_port.rfind(":")
	if colon_idx > 0:
		var port_str: String = host_port.substr(colon_idx + 1)
		if port_str.is_valid_int():
			var parsed_port: int = int(port_str)
			if parsed_port > 0:
				port = parsed_port
				host = host_port.substr(0, colon_idx)

	return {
		"use_tls": use_tls,
		"host": host.strip_edges(),
		"port": port,
		"base_path": base_path
	}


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
			_finish_stream(true, _label() + " connection error")
		_:
			_finish_stream(true, "Could not connect to " + _label())
	return false


## Parses a single SSE body chunk. Returns false if streaming ended mid-chunk.
func _process_sse_chunk(chunk: PackedByteArray) -> bool:
	var response_code: int = _http_client.get_response_code()
	var text_chunk: String = chunk.get_string_from_utf8().replace("\r\n", "\n")
	if response_code >= 400:
		_error_body_buffer += text_chunk
		return true

	_sse_buffer += text_chunk
	while _sse_buffer.contains("\n"):
		var nl_pos: int = _sse_buffer.find("\n")
		var line: String = _sse_buffer.substr(0, nl_pos).strip_edges()
		_sse_buffer = _sse_buffer.substr(nl_pos + 1)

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
				var content_var: Variant = delta_dict.get("content")
				if content_var != null:
					var text_val: String = str(content_var)
					if not text_val.is_empty():
						_accumulated_response += text_val
						_frame_token_buffer += text_val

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
		var batch: String = _frame_token_buffer
		_frame_token_buffer = ""
		Events.token_received.emit(batch)
	if _is_streaming and _pending_usage_tokens > 0:
		var out_tokens: int = _pending_usage_tokens
		_pending_usage_tokens = 0
		Events.stream_metrics_updated.emit(0.0, out_tokens)


## Finalizes stream when connection returns to connected or disconnected state.
func _handle_stream_closed() -> void:
	if not _error_body_buffer.is_empty():
		var code: int = _http_client.get_response_code()
		_finish_stream(true, _extract_api_error(_error_body_buffer, code))
	elif _accumulated_response.length() > 0 or _saw_done:
		_finish_stream(false, "")
	else:
		_finish_stream(true, _label() + " SSE closed with empty response")


## Finalizes active request and emits completion or error signal.
func _finish_stream(has_error: bool, error_msg: String) -> void:
	_is_streaming = false
	_stream_phase = StreamPhase.IDLE
	_pending_body = ""
	_pending_uri = ""
	_active_api_key = ""
	_frame_token_buffer = ""
	_pending_usage_tokens = 0
	_saw_done = false
	set_process(false)
	_http_client.close()

	if has_error:
		Events.generation_error.emit(error_msg)
	else:
		Events.generation_finished.emit(_accumulated_response)
	print("OpenAIClient: Request finished, chars=", _accumulated_response.length())


## Returns display label for current active provider ID.
func _label() -> String:
	return "OpenAI" if _active_provider_id == "openai" else "Custom API"


## Extracts human-readable error message from OpenAI-compatible JSON error body.
func _extract_api_error(raw_body: String, response_code: int) -> String:
	var parsed: Variant = JSON.parse_string(raw_body)
	if parsed is Dictionary:
		var root: Dictionary = parsed
		var err_var: Variant = root.get("error")
		if err_var is Dictionary:
			var err_dict: Dictionary = err_var
			var msg_var: Variant = err_dict.get("message")
			if msg_var != null:
				return "%s API %d: %s" % [_label(), response_code, str(msg_var)]
		elif err_var != null:
			return "%s API %d: %s" % [_label(), response_code, str(err_var)]
	return "%s API error %d" % [_label(), response_code]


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
	if response_code == 200:
		var ok_msg: String = "Connected to %s" % (
			"OpenAI" if _test_provider_id == "openai" else "Custom API"
		)
		if not _test_model_name.is_empty():
			ok_msg += " (%s)" % _test_model_name
		Events.provider_test_completed.emit(_test_provider_id, true, ok_msg)
	else:
		var prev_id: String = _active_provider_id
		_active_provider_id = _test_provider_id
		var err_msg: String = _extract_api_error(body_str, response_code)
		_active_provider_id = prev_id
		Events.provider_test_completed.emit(_test_provider_id, false, err_msg)
