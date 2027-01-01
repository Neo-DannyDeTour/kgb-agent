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

## Shared incremental UTF-8 line buffer preload.
const Utf8LineBufferCls = preload("res://scripts/ai/utf8_line_buffer.gd")
const HttpStreamHelperCls = preload("res://scripts/ai/http_stream_helper.gd")
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")

## Header content type string.
const HEADER_JSON: String = "Content-Type: application/json"

## Current phase of SSE streaming state machine.
var _stream_phase: StreamPhase = StreamPhase.IDLE

## Non-blocking HTTPClient for TLS SSE streaming.
var _http_client: HTTPClient = HTTPClient.new()

## One-shot HTTPRequest for API key verification against `/v1/models`.
var _test_http: HTTPRequest = HTTPRequest.new()

## One-shot HTTPRequest for live Claude model catalog fetches.
var _models_http: HTTPRequest = HTTPRequest.new()

## Requested model ID for in-flight connection test.
var _test_model_name: String = ""

## Pending JSON request body.
var _pending_body: String = ""

## Active API key for current streaming request.
var _active_api_key: String = ""

## Active model ID for current streaming request.
var _active_model: String = "claude-sonnet-4-6"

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

## Latest non-zero output token count buffered for emission after tokens.
var _pending_output_tokens: int = 0

## Flag indicating active streaming request.
var _is_streaming: bool = false

## Flag set when SSE reports `message_stop`.
var _saw_stop: bool = false

## Timestamp in microseconds when the active streaming request started.
var _stream_start_usec: int = 0

## Active `max_tokens` cap for the in-flight request.
var _active_max_tokens: int = MAX_TOKENS

## Non-empty stop reason when Claude reports `stop_reason == "max_tokens"`.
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


## Polls non-blocking TLS SSE client within the per-frame budget while streaming.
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
			_handle_stream_closed("Claude SSE closed with empty response")
		HTTPClient.STATUS_DISCONNECTED:
			_handle_stream_closed("Claude connection closed unexpectedly")
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_finish_stream(true, Loc.t("err_claude_connect"))


## Returns true if a Claude request is currently in flight.
func is_streaming() -> bool:
	return _is_streaming


## Builds the Anthropic `/v1/messages` JSON dictionary with clamped `max_tokens` and `temperature`.
static func build_chat_payload(
	model_name: String,
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	max_tokens: int = MAX_TOKENS
) -> Dictionary:
	var resolved_max_tokens: int = clampi(max_tokens, MIN_MAX_TOKENS, MAX_MAX_TOKENS)
	var resolved_temp: float = snappedf(clampf(temperature, 0.0, 1.0), 0.01)
	var payload: Dictionary = {
		"model": model_name,
		"max_tokens": resolved_max_tokens,
		"stream": true,
		"temperature": resolved_temp,
		"messages": [
			{"role": "user", "content": user_prompt}
		]
	}
	if not system_prompt.strip_edges().is_empty():
		payload["system"] = system_prompt
	return payload


## Returns true if a Claude `stop_reason` indicates generation stopped due to a token limit.
static func is_truncation_stop_reason(stop_reason: String) -> bool:
	return stop_reason.strip_edges().to_lower() == "max_tokens"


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
		Events.generation_error.emit(Loc.t("err_claude_key_missing"))
		return
	if clean_model.is_empty():
		clean_model = PRESET_MODELS[0]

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
	_pending_output_tokens = 0
	_saw_stop = false

	var payload: Dictionary = build_chat_payload(
		clean_model, system_prompt, user_prompt, temperature, _active_max_tokens
	)

	_pending_body = JSON.stringify(payload)
	var conn_err: Error = _http_client.connect_to_host(HOST, PORT, TLSOptions.client())
	if conn_err != OK:
		_finish_stream(true, Loc.t("err_claude_connect"))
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
	_frame_token_buffer.clear()
	_pending_output_tokens = 0
	_truncated_stop_reason = ""
	_finish_stream(false, "", true)


## Verifies API key and model availability via `GET /v1/models`.
func test_connection(api_key: String, model_name: String = "") -> void:
	var clean_key: String = api_key.strip_edges()
	_test_model_name = model_name.strip_edges()
	if clean_key.is_empty():
		Events.provider_test_completed.emit("claude", false, Loc.t("err_api_key_empty"))
		return
	if _test_model_name.is_empty():
		Events.provider_test_completed.emit(
			"claude",
			false,
			Loc.t("err_provider_model_empty_fmt") % Loc.t("provider_claude_name")
		)
		return

	if _test_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_test_http.cancel_request()

	var url: String = "https://%s/v1/models?limit=100" % HOST
	var headers: PackedStringArray = PackedStringArray([
		"x-api-key: " + clean_key,
		"anthropic-version: " + API_VERSION
	])
	var err: Error = _test_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.provider_test_completed.emit("claude", false, "HTTP request failed: %d" % err)


## Fetches live Claude models via `GET /v1/models` and emits `provider_models_fetched`.
func fetch_models(api_key: String) -> void:
	var clean_key: String = api_key.strip_edges()
	var empty_models: Array[String] = []
	if clean_key.is_empty():
		Events.provider_models_fetched.emit("claude", false, empty_models, Loc.t("err_api_key_empty"))
		return

	if _models_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_models_http.cancel_request()

	var url: String = "https://%s/v1/models?limit=100" % HOST
	var headers: PackedStringArray = PackedStringArray([
		"x-api-key: " + clean_key,
		"anthropic-version: " + API_VERSION
	])
	var err: Error = _models_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.provider_models_fetched.emit(
			"claude",
			false,
			empty_models,
			"HTTP request failed: %d" % err
		)


## Parses Anthropic `/v1/models` JSON response into `{"valid": bool, "models": Array}`.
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
	return {"valid": true, "models": models}


## Returns true if `target_model` matches `models` exactly or via a `YYYYMMDD` date suffix.
static func matches_available_model(models: Array[String], target_model: String) -> bool:
	var clean_target: String = target_model.strip_edges()
	if clean_target.is_empty():
		return false
	if models.has(clean_target):
		return true
	var prefix: String = clean_target + "-"
	for model_id: String in models:
		if not model_id.begins_with(prefix):
			continue
		var suffix: String = model_id.substr(prefix.length())
		if suffix.length() != 8:
			continue
		var all_digits: bool = true
		for i: int in range(8):
			var ch: int = suffix.unicode_at(i)
			if ch < 48 or ch > 57:
				all_digits = false
				break
		if all_digits:
			return true
	return false


## Handles HTTPClient status transitions while establishing TLS connection.
## Returns true if the request was dispatched and polling should continue this frame.
func _poll_connecting(status: HTTPClient.Status) -> bool:
	match status:
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING:
			return false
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
				return false
			_stream_phase = StreamPhase.STREAMING
			return true
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_CONNECTION_ERROR:
			_finish_stream(true, Loc.t("err_claude_connect"))
		_:
			_finish_stream(true, Loc.t("err_claude_connect"))
	return false


## Parses a single SSE body chunk. Returns false if streaming ended mid-chunk.
func _process_sse_chunk(chunk: PackedByteArray) -> bool:
	var response_code: int = _http_client.get_response_code()
	if response_code >= 400:
		_error_body_bytes.append_array(chunk)
		return true

	_process_sse_lines(_sse_buffer.push_chunk(chunk))
	return _is_streaming


## Parses complete SSE lines and dispatches Anthropic event payloads.
func _process_sse_lines(lines: PackedStringArray) -> bool:
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if not line.begins_with("data:"):
			continue
		var json_part: String = line.substr(5).strip_edges()
		if json_part.is_empty():
			continue

		var parsed: Variant = JSON.parse_string(json_part)
		if parsed is Dictionary:
			var resp_dict: Dictionary = parsed
			if not _handle_sse_event(resp_dict):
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
					_accumulated_response_buf.append(text_val)
					_frame_token_buffer.append(text_val)
	elif evt_type == "message_delta":
		var msg_delta_var: Variant = resp_dict.get("delta")
		if msg_delta_var is Dictionary:
			var msg_delta_dict: Dictionary = msg_delta_var
			var stop_reason_var: Variant = msg_delta_dict.get("stop_reason")
			if stop_reason_var != null:
				var stop_reason: String = str(stop_reason_var).strip_edges()
				if is_truncation_stop_reason(stop_reason):
					_truncated_stop_reason = stop_reason
		var usage_var: Variant = resp_dict.get("usage")
		if usage_var is Dictionary:
			var usage_dict: Dictionary = usage_var
			var out_tokens: int = int(usage_dict.get("output_tokens", 0))
			if out_tokens > 0:
				_pending_output_tokens = out_tokens
	elif evt_type == "message_stop":
		_saw_stop = true
	elif evt_type == "error":
		_flush_frame_updates()
		if _is_streaming:
			var err_msg: String = _extract_api_error(JSON.stringify(resp_dict), 500)
			_finish_stream(true, err_msg)
		return false
	return true


## Emits coalesced tokens and pending usage metrics for the current frame in strict order.
func _flush_frame_updates() -> void:
	if not _frame_token_buffer.is_empty():
		Events.token_received.emit(_frame_token_buffer.take_text())
	if _is_streaming and _pending_output_tokens > 0:
		var out_tokens: int = _pending_output_tokens
		_pending_output_tokens = 0
		var tok_per_sec: float = compute_tokens_per_sec(out_tokens, _stream_start_usec)
		Events.stream_metrics_updated.emit(tok_per_sec, out_tokens)


## Finalizes stream when connection returns to connected or disconnected state.
func _handle_stream_closed(empty_msg: String) -> void:
	if not _error_body_bytes.is_empty():
		var code: int = _http_client.get_response_code()
		_finish_stream(true, _extract_api_error(_error_body_bytes.get_string_from_utf8(), code))
		return
	_process_sse_lines(_sse_buffer.flush())
	if not _is_streaming:
		return
	_flush_frame_updates()
	if not _is_streaming:
		return
	if not _accumulated_response_buf.is_empty() or _saw_stop:
		_finish_stream(false, "")
	else:
		_finish_stream(true, empty_msg)


## Finalizes active Claude request and emits completion, cancellation, or error signal.
func _finish_stream(has_error: bool, error_msg: String, cancelled: bool = false) -> void:
	var trunc_reason: String = _truncated_stop_reason
	var max_tok: int = _active_max_tokens
	_is_streaming = false
	_stream_phase = StreamPhase.IDLE
	_pending_body = ""
	_active_api_key = ""
	_frame_token_buffer.clear()
	_pending_output_tokens = 0
	_truncated_stop_reason = ""
	_saw_stop = false
	_stream_start_usec = 0
	_sse_buffer.clear()
	_error_body_bytes.clear()
	set_process(false)
	_http_client.close()

	if cancelled:
		Events.generation_cancelled.emit()
		print("ClaudeClient: Request cancelled, chars=", _accumulated_response_buf.length())
	elif has_error:
		Events.generation_error.emit(error_msg)
		print("ClaudeClient: Request finished, chars=", _accumulated_response_buf.length())
	else:
		var final_text: String = _accumulated_response_buf.to_text()
		if not trunc_reason.is_empty():
			Events.generation_truncated.emit("claude", trunc_reason, max_tok)
		Events.generation_finished.emit(final_text)
		print("ClaudeClient: Request finished, chars=", final_text.length())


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


## Handles connection test completion for Anthropic API key and model verification.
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
	if response_code != 200:
		Events.provider_test_completed.emit(
			"claude",
			false,
			_extract_api_error(body_str, response_code)
		)
		return

	var target_model: String = _test_model_name.strip_edges()
	if target_model.is_empty():
		Events.provider_test_completed.emit(
			"claude",
			false,
			Loc.t("err_provider_model_empty_fmt") % Loc.t("provider_claude_name")
		)
		return

	var parsed: Dictionary = parse_models_response(body_str)
	var models: Array[String] = []
	var models_var: Variant = parsed.get("models")
	if models_var is Array:
		models.assign(models_var as Array)
	if not matches_available_model(models, target_model):
		Events.provider_test_completed.emit(
			"claude",
			false,
			Loc.t("err_model_not_found_fmt") % target_model
		)
		return

	Events.provider_test_completed.emit(
		"claude",
		true,
		"Connected to Anthropic Claude (%s)" % target_model
	)


## Handles live `/v1/models` catalog fetch completion for Anthropic Claude.
func _on_models_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var empty_models: Array[String] = []
	if result != HTTPRequest.RESULT_SUCCESS:
		Events.provider_models_fetched.emit(
			"claude",
			false,
			empty_models,
			"Network failure (code %d)" % result
		)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code != 200:
		Events.provider_models_fetched.emit(
			"claude",
			false,
			empty_models,
			_extract_api_error(body_str, response_code)
		)
		return

	var parsed: Dictionary = parse_models_response(body_str)
	var models: Array[String] = []
	var models_var: Variant = parsed.get("models")
	if models_var is Array:
		models.assign(models_var as Array)
	if models.is_empty():
		Events.provider_models_fetched.emit(
			"claude",
			false,
			empty_models,
			Loc.t("err_no_models_returned")
		)
		return

	Events.provider_models_fetched.emit(
		"claude",
		true,
		models,
		Loc.t("fetched_models_fmt") % models.size()
	)
