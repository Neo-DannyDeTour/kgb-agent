## Anthropic Claude Messages REST client with non-blocking TLS SSE streaming.
class_name ClaudeClient
extends Node

## Internal state machine for non-blocking HTTPS SSE streaming.
enum StreamPhase {
	IDLE,
	CONNECTING,
	STREAMING
}

## Anthropic API hostname.
const HOST: String = "api.anthropic.com"

## Standard HTTPS port.
const PORT: int = 443

## Anthropic API version header value.
const API_VERSION: String = "2023-06-01"

## Default max output tokens per Messages API request.
const MAX_TOKENS: int = 8192

## Minimum allowed max_tokens value.
const MIN_MAX_TOKENS: int = 256

## Maximum allowed max_tokens value.
const MAX_MAX_TOKENS: int = 65536

## Preset Claude models exposed in AI Settings.
const PRESET_MODELS: Array[String] = [
	"claude-sonnet-4-6",
	"claude-opus-4-6",
	"claude-haiku-4-5"
]

## Header content type string.
const HEADER_JSON: String = "Content-Type: application/json"

## Current phase of SSE streaming state machine.
var _stream_phase: StreamPhase = StreamPhase.IDLE

## Non-blocking HTTPClient for TLS SSE streaming.
var _http_client: HTTPClient = HTTPClient.new()

## One-shot HTTPRequest for API key verification against `/v1/models`.
var _test_http: HTTPRequest = HTTPRequest.new()

## Pending JSON request body.
var _pending_body: String = ""

## Active API key for current streaming request.
var _active_api_key: String = ""

## Active model ID for current streaming request.
var _active_model: String = "claude-sonnet-4-6"

## Buffer for incoming SSE text chunks.
var _sse_buffer: String = ""

## Buffer for non-200 error response bytes during SSE.
var _error_body_buffer: String = ""

## Accumulated response text for current generation turn.
var _accumulated_response: String = ""

## Flag indicating active streaming request.
var _is_streaming: bool = false

## Flag set when SSE reports `message_stop`.
var _saw_stop: bool = false

## Timestamp in microseconds when the active streaming request started.
var _stream_start_usec: int = 0


## Initializes HTTPRequest child node and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_child(_test_http)
	_test_http.request_completed.connect(_on_test_completed)


## Polls non-blocking TLS SSE client while streaming.
func _process(_delta: float) -> void:
	if not _is_streaming or _stream_phase == StreamPhase.IDLE:
		set_process(false)
		return

	_http_client.poll()
	var status: HTTPClient.Status = _http_client.get_status()

	if _stream_phase == StreamPhase.CONNECTING:
		_poll_connecting(status)
		return

	match status:
		HTTPClient.STATUS_REQUESTING:
			pass
		HTTPClient.STATUS_BODY:
			_read_sse_chunks()
		HTTPClient.STATUS_CONNECTED:
			_handle_stream_closed("Claude SSE closed with empty response")
		HTTPClient.STATUS_DISCONNECTED:
			_handle_stream_closed("Claude connection closed unexpectedly")
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_finish_stream(true, "Claude HTTP connection error")


## Returns true if a Claude request is currently in flight.
func is_streaming() -> bool:
	return _is_streaming


## Starts streaming generation via `POST /v1/messages` with SSE deltas.
func start_chat_stream(
	api_key: String,
	model_name: String,
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	max_tokens: int = MAX_TOKENS
) -> void:
	var clean_key: String = api_key.strip_edges()
	var clean_model: String = model_name.strip_edges()
	if clean_key.is_empty():
		Events.generation_error.emit("Anthropic Claude API key is empty. Set it in AI Settings.")
		return
	if clean_model.is_empty():
		clean_model = PRESET_MODELS[0]

	if _is_streaming:
		stop_stream()

	_active_api_key = clean_key
	_active_model = clean_model
	_stream_start_usec = Time.get_ticks_usec()
	_sse_buffer = ""
	_error_body_buffer = ""
	_accumulated_response = ""
	_saw_stop = false

	var resolved_max_tokens: int = clampi(max_tokens, MIN_MAX_TOKENS, MAX_MAX_TOKENS)
	var payload: Dictionary = {
		"model": clean_model,
		"max_tokens": resolved_max_tokens,
		"stream": true,
		"temperature": temperature,
		"messages": [
			{"role": "user", "content": user_prompt}
		]
	}
	if not system_prompt.strip_edges().is_empty():
		payload["system"] = system_prompt

	_pending_body = JSON.stringify(payload)
	var conn_err: Error = _http_client.connect_to_host(HOST, PORT, TLSOptions.client())
	if conn_err != OK:
		_finish_stream(true, "Failed to initialize TLS connection to Anthropic")
		return

	_stream_phase = StreamPhase.CONNECTING
	_is_streaming = true
	set_process(true)
	print("ClaudeClient: Streaming started with model ", clean_model)


## Aborts active Claude SSE stream.
func stop_stream() -> void:
	if not _is_streaming:
		return
	print("ClaudeClient: Stopping active generation")
	_finish_stream(false, "")


## Verifies API key via `GET /v1/models` and emits [signal Events.provider_test_completed].
func test_connection(api_key: String, _model_name: String = "") -> void:
	var clean_key: String = api_key.strip_edges()
	if clean_key.is_empty():
		Events.provider_test_completed.emit("claude", false, "API key is empty")
		return

	if _test_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_test_http.cancel_request()

	var url: String = "https://%s/v1/models" % HOST
	var headers: PackedStringArray = PackedStringArray([
		"x-api-key: " + clean_key,
		"anthropic-version: " + API_VERSION
	])
	var err: Error = _test_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.provider_test_completed.emit("claude", false, "HTTP request failed: %d" % err)


## Handles HTTPClient status transitions while establishing TLS connection.
func _poll_connecting(status: HTTPClient.Status) -> void:
	match status:
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING:
			return
		HTTPClient.STATUS_CONNECTED:
			var headers: PackedStringArray = PackedStringArray([
				HEADER_JSON,
				"x-api-key: " + _active_api_key,
				"anthropic-version: " + API_VERSION
			])
			var req_err: Error = _http_client.request(
				HTTPClient.METHOD_POST,
				"/v1/messages",
				headers,
				_pending_body
			)
			if req_err != OK:
				_finish_stream(true, "Failed to send Claude SSE request")
				return
			_stream_phase = StreamPhase.STREAMING
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_CONNECTION_ERROR:
			_finish_stream(true, "Claude TLS connection error")
		_:
			_finish_stream(true, "Could not connect to Anthropic Claude")


## Reads available SSE body bytes and emits parsed text delta tokens.
func _read_sse_chunks() -> void:
	var chunk: PackedByteArray = _http_client.read_response_body_chunk()
	if chunk.size() == 0:
		return

	var response_code: int = _http_client.get_response_code()
	var text_chunk: String = chunk.get_string_from_utf8().replace("\r\n", "\n")
	if response_code >= 400:
		_error_body_buffer += text_chunk
		return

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

		var parsed: Variant = JSON.parse_string(json_part)
		if parsed is Dictionary:
			var resp_dict: Dictionary = parsed
			if not _handle_sse_event(resp_dict):
				return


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


## Processes a single parsed Anthropic SSE event dictionary. Returns false if stream failed.
func _handle_sse_event(resp_dict: Dictionary) -> bool:
	var evt_type: String = str(resp_dict.get("type", ""))
	if evt_type == "content_block_delta":
		var delta_var: Variant = resp_dict.get("delta")
		if delta_var is Dictionary:
			var delta_dict: Dictionary = delta_var
			if str(delta_dict.get("type", "")) == "text_delta":
				var text_val: String = str(delta_dict.get("text", ""))
				if not text_val.is_empty():
					_accumulated_response += text_val
					Events.token_received.emit(text_val)
	elif evt_type == "message_delta":
		var usage_var: Variant = resp_dict.get("usage")
		if usage_var is Dictionary:
			var usage_dict: Dictionary = usage_var
			var out_tokens: int = int(usage_dict.get("output_tokens", 0))
			if out_tokens > 0:
				var tok_per_sec: float = compute_tokens_per_sec(out_tokens, _stream_start_usec)
				Events.stream_metrics_updated.emit(tok_per_sec, out_tokens)
	elif evt_type == "message_stop":
		_saw_stop = true
	elif evt_type == "error":
		var err_msg: String = _extract_api_error(JSON.stringify(resp_dict), 500)
		_finish_stream(true, err_msg)
		return false
	return true


## Finalizes stream when connection returns to connected or disconnected state.
func _handle_stream_closed(empty_msg: String) -> void:
	if not _error_body_buffer.is_empty():
		var code: int = _http_client.get_response_code()
		_finish_stream(true, _extract_api_error(_error_body_buffer, code))
	elif _accumulated_response.length() > 0 or _saw_stop:
		_finish_stream(false, "")
	else:
		_finish_stream(true, empty_msg)


## Finalizes active Claude request and emits completion or error signal.
func _finish_stream(has_error: bool, error_msg: String) -> void:
	_is_streaming = false
	_stream_phase = StreamPhase.IDLE
	_pending_body = ""
	_active_api_key = ""
	_saw_stop = false
	_stream_start_usec = 0
	set_process(false)
	_http_client.close()

	if has_error:
		Events.generation_error.emit(error_msg)
	else:
		Events.generation_finished.emit(_accumulated_response)
	print("ClaudeClient: Request finished, chars=", _accumulated_response.length())


## Extracts human-readable error message from Anthropic JSON error body.
func _extract_api_error(raw_body: String, response_code: int) -> String:
	var parsed: Variant = JSON.parse_string(raw_body)
	if parsed is Dictionary:
		var root: Dictionary = parsed
		var err_var: Variant = root.get("error")
		if err_var is Dictionary:
			var err_dict: Dictionary = err_var
			var msg_var: Variant = err_dict.get("message")
			if msg_var != null:
				return "Claude API %d: %s" % [response_code, str(msg_var)]
	return "Claude API error %d" % response_code


## Handles connection test completion for Anthropic API key verification.
func _on_test_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		Events.provider_test_completed.emit("claude", false, "Network failure (code %d)" % result)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code == 200:
		Events.provider_test_completed.emit("claude", true, "Connected to Anthropic Claude")
	else:
		Events.provider_test_completed.emit(
			"claude",
			false,
			_extract_api_error(body_str, response_code)
		)
