## Google AI Studio REST client supporting SSE streaming with generateContent fallback.
class_name GeminiClient
extends Node

## Internal state machine for non-blocking HTTPS SSE streaming.
enum StreamPhase {
	IDLE,
	CONNECTING,
	STREAMING
}

## Google Generative Language API hostname.
const HOST: String = "generativelanguage.googleapis.com"

## Standard HTTPS port.
const PORT: int = 443

## Default Google AI Studio model ID.
const DEFAULT_MODEL: String = "gemini-2.5-flash"

## Safe bounds and default for `generationConfig.maxOutputTokens`.
const DEFAULT_MAX_OUTPUT_TOKENS: int = 8192
const MIN_MAX_OUTPUT_TOKENS: int = 256
const MAX_MAX_OUTPUT_TOKENS: int = 65536

## Preset Gemini models exposed in AI Settings.
const PRESET_MODELS: Array[String] = [
	"gemini-2.5-flash",
	"gemini-2.5-pro",
	"gemini-2.5-flash-lite",
	"gemini-2.0-flash"
]

## Shared incremental UTF-8 line buffer preload.
const Utf8LineBufferCls = preload("res://scripts/ai/utf8_line_buffer.gd")
const HttpStreamHelperCls = preload("res://scripts/ai/http_stream_helper.gd")
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")
const ReasoningStreamFilterCls = preload("res://scripts/ai/reasoning_stream_filter.gd")

## Header content type string.
const HEADER_JSON: String = "Content-Type: application/json"

## Header prefix for Google AI Studio API key authentication.
const HEADER_API_KEY_PREFIX: String = "x-goog-api-key: "

## Current phase of SSE streaming state machine.
var _stream_phase: StreamPhase = StreamPhase.IDLE

## Non-blocking HTTPClient for TLS SSE streaming.
var _http_client: HTTPClient = HTTPClient.new()

## Fallback one-shot HTTPRequest for non-streaming `generateContent`.
var _fallback_http: HTTPRequest = HTTPRequest.new()

## One-shot HTTPRequest for API key and model verification.
var _test_http: HTTPRequest = HTTPRequest.new()

## One-shot HTTPRequest for fetching live Gemini models from `/v1beta/models`.
var _models_http: HTTPRequest = HTTPRequest.new()

## Pending SSE request URI path + query string.
var _pending_uri: String = ""

## Pending JSON request body.
var _pending_body: String = ""

## Active API key for fallback retry if needed.
var _active_api_key: String = ""

## Active model ID for fallback retry if needed.
var _active_model: String = DEFAULT_MODEL

## Timestamp in microseconds when the active generation request started.
var _stream_start_usec: int = 0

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

## Latest non-zero candidate token count buffered for emission after tokens.
var _pending_usage_tokens: int = 0

## Flag indicating active streaming or fallback request.
var _is_streaming: bool = false

## Flag preventing duplicate fallback requests per turn.
var _fallback_attempted: bool = false

## Flag preventing duplicate `Events.thinking_started` emissions per turn.
var _thinking_notified: bool = false

## Shared stateful streaming filter for inline `<think>...</think>` tags.
var _reasoning_filter: ReasoningStreamFilterCls = ReasoningStreamFilterCls.new()

## Active `maxOutputTokens` cap for the in-flight generation request.
var _active_max_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS

## Non-empty finish reason when Gemini stops due to `MAX_TOKENS`.
var _truncated_stop_reason: String = ""


## Initializes HTTPRequest child nodes and disables idle processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_fallback_http.max_redirects = 0
	_test_http.max_redirects = 0
	_models_http.max_redirects = 0
	add_child(_fallback_http)
	add_child(_test_http)
	add_child(_models_http)
	_fallback_http.request_completed.connect(_on_fallback_completed)
	_test_http.request_completed.connect(_on_test_completed)
	_models_http.request_completed.connect(_on_models_fetched)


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
			_handle_stream_closed("Gemini SSE closed with empty response")
		HTTPClient.STATUS_DISCONNECTED:
			_handle_stream_closed("Gemini connection closed unexpectedly")
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_trigger_fallback_or_fail(Loc.t("err_gemini_connect"))


## Returns true if a Gemini request is currently in flight.
func is_streaming() -> bool:
	return _is_streaming


## Migrates retired or fictional Gemini model IDs to [constant DEFAULT_MODEL].
static func migrate_legacy_model(model_id: String) -> String:
	var clean: String = model_id.strip_edges()
	var lower: String = clean.to_lower()
	if (
		clean.is_empty()
		or lower.begins_with("gemini-4-")
		or lower == "gemini-helium"
		or lower == "gemini-3.8-flash"
	):
		return DEFAULT_MODEL
	return clean


## Builds the Gemini `generateContent` / `streamGenerateContent` JSON dictionary.
static func build_chat_payload(
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	max_output_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS
) -> Dictionary:
	var resolved_max_tokens: int = clampi(
		max_output_tokens, MIN_MAX_OUTPUT_TOKENS, MAX_MAX_OUTPUT_TOKENS
	)
	var resolved_temp: float = snappedf(clampf(temperature, 0.0, 2.0), 0.01)
	var payload: Dictionary = {
		"contents": [
			{
				"role": "user",
				"parts": [{"text": user_prompt}]
			}
		],
		"generationConfig": {
			"temperature": resolved_temp,
			"maxOutputTokens": resolved_max_tokens
		}
	}
	if not system_prompt.strip_edges().is_empty():
		payload["system_instruction"] = {
			"parts": [{"text": system_prompt}]
		}
	return payload


## Extracts `candidates[0].finishReason` from a Gemini response dictionary if present.
static func extract_finish_reason(resp_dict: Dictionary) -> String:
	var candidates_var: Variant = resp_dict.get("candidates")
	if not (candidates_var is Array):
		return ""
	var candidates_arr: Array = candidates_var
	if candidates_arr.is_empty() or not (candidates_arr[0] is Dictionary):
		return ""
	var cand: Dictionary = candidates_arr[0]
	var reason_var: Variant = cand.get("finishReason")
	return str(reason_var).strip_edges() if reason_var != null else ""


## Returns true if a Gemini `finishReason` indicates output stopped due to a token limit.
static func is_truncation_stop_reason(finish_reason: String) -> bool:
	return finish_reason.strip_edges().to_upper() == "MAX_TOKENS"


## Starts streaming generation via `streamGenerateContent?alt=sse` with `generateContent` fallback.
func start_chat_stream(
	api_key: String,
	model_name: String,
	system_prompt: String,
	user_prompt: String,
	temperature: float = 0.7,
	max_output_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS
) -> void:
	var clean_key: String = api_key.strip_edges()
	var clean_model: String = migrate_legacy_model(model_name)
	if clean_key.is_empty():
		Events.generation_error.emit(Loc.t("err_gemini_key_missing"))
		return
	if clean_model.is_empty():
		clean_model = DEFAULT_MODEL

	if _is_streaming:
		stop_stream()

	_active_api_key = clean_key
	_active_model = clean_model
	_active_max_tokens = clampi(
		max_output_tokens, MIN_MAX_OUTPUT_TOKENS, MAX_MAX_OUTPUT_TOKENS
	)
	_truncated_stop_reason = ""
	_stream_start_usec = Time.get_ticks_usec()
	_sse_buffer.clear()
	_error_body_bytes.clear()
	_accumulated_response_buf.clear()
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_fallback_attempted = false
	_thinking_notified = false
	_reasoning_filter.reset()

	var payload: Dictionary = build_chat_payload(
		system_prompt, user_prompt, temperature, _active_max_tokens
	)

	_pending_body = JSON.stringify(payload)
	_pending_uri = _build_stream_uri(clean_model)

	var conn_err: Error = _http_client.connect_to_host(HOST, PORT, TLSOptions.client())
	if conn_err != OK:
		_trigger_fallback_or_fail(Loc.t("err_gemini_connect"))
		return

	_stream_phase = StreamPhase.CONNECTING
	_is_streaming = true
	set_process(true)
	print("GeminiClient: Streaming started with model ", clean_model)


## Aborts active SSE stream or fallback HTTPRequest.
func stop_stream() -> void:
	if not _is_streaming:
		return
	print("GeminiClient: Stopping active generation")
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_reasoning_filter.reset()
	_truncated_stop_reason = ""
	_http_client.close()
	if _fallback_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_fallback_http.cancel_request()
	_finish_stream(false, "", true)


## Verifies API key and model accessibility via `GET /v1beta/models/<model>`.
func test_connection(api_key: String, model_name: String) -> void:
	var clean_key: String = api_key.strip_edges()
	var clean_model: String = migrate_legacy_model(model_name)
	if clean_key.is_empty():
		Events.gemini_test_completed.emit(false, Loc.t("err_api_key_empty"))
		return
	if clean_model.is_empty():
		clean_model = DEFAULT_MODEL

	if _test_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_test_http.cancel_request()

	var url: String = _build_test_url(clean_model)
	var headers: PackedStringArray = _build_auth_headers(clean_key, false)
	var err: Error = _test_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.gemini_test_completed.emit(false, "HTTP request failed: %d" % err)


## Fetches live `generateContent`-capable Gemini models from `GET /v1beta/models`.
func fetch_models(api_key: String) -> void:
	var clean_key: String = api_key.strip_edges()
	var empty_models: Array[String] = []
	if clean_key.is_empty():
		Events.gemini_models_fetched.emit(false, empty_models, Loc.t("err_api_key_empty"))
		return
	if _models_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_models_http.cancel_request()
	var url: String = _build_models_url()
	var headers: PackedStringArray = _build_auth_headers(clean_key, false)
	var err: Error = _models_http.request(url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		Events.gemini_models_fetched.emit(
			false,
			empty_models,
			"HTTP request failed: %d" % err
		)


## Handles HTTPClient status transitions while establishing TLS connection.
## Returns true if the request was dispatched and polling should continue this frame.
func _poll_connecting(status: HTTPClient.Status) -> bool:
	match status:
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING:
			return false
		HTTPClient.STATUS_CONNECTED:
			var clean_key: String = _active_api_key.strip_edges()
			if clean_key.is_empty():
				_finish_stream(true, Loc.t("err_gemini_key_missing"))
				return false
			var headers: PackedStringArray = _build_auth_headers(clean_key, true)
			var req_err: Error = _http_client.request(
				HTTPClient.METHOD_POST,
				_pending_uri,
				headers,
				_pending_body
			)
			if req_err != OK:
				_trigger_fallback_or_fail("Failed to send Gemini SSE request")
				return false
			_stream_phase = StreamPhase.STREAMING
			return true
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_CONNECTION_ERROR:
			_trigger_fallback_or_fail("Gemini TLS connection error")
		_:
			_trigger_fallback_or_fail("Could not connect to Google AI Studio")
	return false


## Parses a single SSE body chunk. Returns false if streaming ended mid-chunk.
func _process_sse_chunk(chunk: PackedByteArray) -> bool:
	var response_code: int = _http_client.get_response_code()
	if response_code >= 400:
		_error_body_bytes.append_array(chunk)
		return true

	_process_sse_lines(_sse_buffer.push_chunk(chunk))
	return _is_streaming


## Parses complete SSE lines and emits extracted Gemini text deltas and usage metrics.
func _process_sse_lines(lines: PackedStringArray) -> bool:
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if not line.begins_with("data:"):
			continue
		var json_part: String = line.substr(5).strip_edges()
		if json_part.is_empty() or json_part == "[DONE]":
			continue

		var parsed: Variant = JSON.parse_string(json_part)
		if parsed is Dictionary:
			var resp_dict: Dictionary = parsed
			var delta: String = _extract_text_from_response(resp_dict)
			if not delta.is_empty():
				var visible: String = _reasoning_filter.push(delta)
				if _reasoning_filter.has_seen_thinking():
					_notify_thinking_started()
				if not visible.is_empty():
					_accumulated_response_buf.append(visible)
					_frame_token_buffer.append(visible)
			var finish_reason: String = extract_finish_reason(resp_dict)
			if is_truncation_stop_reason(finish_reason):
				_truncated_stop_reason = finish_reason
			_record_usage_if_present(resp_dict)
	return _is_streaming


## Emits coalesced tokens and pending usage metrics for the current frame in strict order.
func _flush_frame_updates() -> void:
	if not _frame_token_buffer.is_empty():
		Events.token_received.emit(_frame_token_buffer.take_text())
	if _is_streaming and _pending_usage_tokens > 0:
		var total_tokens: int = _pending_usage_tokens
		_pending_usage_tokens = 0
		var tok_per_sec: float = compute_tokens_per_sec(total_tokens, _stream_start_usec)
		Events.stream_metrics_updated.emit(tok_per_sec, total_tokens)


## Buffers candidate token count if `usageMetadata` is present in Gemini SSE payload.
func _record_usage_if_present(resp_dict: Dictionary) -> void:
	var usage_var: Variant = resp_dict.get("usageMetadata")
	if usage_var is Dictionary:
		var usage: Dictionary = usage_var
		var total_tokens: int = int(usage.get("candidatesTokenCount", 0))
		if total_tokens > 0:
			_pending_usage_tokens = total_tokens


## Flushes trailing SSE bytes and finalizes or falls back when connection closes.
func _handle_stream_closed(empty_msg: String) -> void:
	if not _error_body_bytes.is_empty():
		_handle_sse_http_error()
		return
	_process_sse_lines(_sse_buffer.flush())
	var tail: String = _reasoning_filter.flush(true)
	if not tail.is_empty():
		_accumulated_response_buf.append(tail)
		_frame_token_buffer.append(tail)
	_flush_frame_updates()
	if not _is_streaming:
		return
	if not _accumulated_response_buf.is_empty():
		_finish_stream(false, "")
	else:
		_trigger_fallback_or_fail(empty_msg)


## Falls back to synchronous `generateContent` endpoint once if SSE fails before streaming.
func _trigger_fallback_or_fail(reason: String) -> void:
	if _fallback_attempted or _active_api_key.is_empty():
		_finish_stream(true, reason)
		return

	_fallback_attempted = true
	_accumulated_response_buf.clear()
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_thinking_notified = false
	_reasoning_filter.reset()
	_http_client.close()
	_stream_phase = StreamPhase.IDLE
	set_process(false)

	var url: String = _build_generate_url(_active_model)
	var headers: PackedStringArray = _build_auth_headers(_active_api_key, true)
	var err: Error = _fallback_http.request(url, headers, HTTPClient.METHOD_POST, _pending_body)
	if err != OK:
		_finish_stream(true, reason + " (fallback HTTP error %d)" % err)
	else:
		print("GeminiClient: Falling back to non-streaming generateContent")


## Parses non-200 SSE error JSON or falls back if appropriate.
func _handle_sse_http_error() -> void:
	var code: int = _http_client.get_response_code()
	var msg: String = _extract_api_error(_error_body_bytes.get_string_from_utf8(), code)
	if code == 400 or code == 404:
		_trigger_fallback_or_fail(msg)
	else:
		_finish_stream(true, msg)


## Finalizes active Gemini request and emits completion, cancellation, or error signal.
func _finish_stream(has_error: bool, error_msg: String, cancelled: bool = false) -> void:
	var trunc_reason: String = _truncated_stop_reason
	var max_tok: int = _active_max_tokens
	_is_streaming = false
	_stream_phase = StreamPhase.IDLE
	_pending_body = ""
	_pending_uri = ""
	_active_api_key = ""
	_stream_start_usec = 0
	_frame_token_buffer.clear()
	_pending_usage_tokens = 0
	_thinking_notified = false
	_reasoning_filter.reset()
	_truncated_stop_reason = ""
	_sse_buffer.clear()
	_error_body_bytes.clear()
	set_process(false)
	_http_client.close()

	if cancelled:
		Events.generation_cancelled.emit()
		print("GeminiClient: Request cancelled, chars=", _accumulated_response_buf.length())
	elif has_error:
		Events.generation_error.emit(error_msg)
		print("GeminiClient: Request finished, chars=", _accumulated_response_buf.length())
	else:
		var final_text: String = _accumulated_response_buf.to_text()
		if not trunc_reason.is_empty():
			Events.generation_truncated.emit("gemini", trunc_reason, max_tok)
		Events.generation_finished.emit(final_text)
		print("GeminiClient: Request finished, chars=", final_text.length())


## Emits `Events.thinking_started` once per generation turn before visible text arrives.
func _notify_thinking_started() -> void:
	if not _thinking_notified and _accumulated_response_buf.is_empty():
		_thinking_notified = true
		Events.thinking_started.emit(_active_model)


## Extracts visible generated text from a Gemini candidate payload, skipping `thought: true` parts.
func _extract_text_from_response(resp_dict: Dictionary) -> String:
	var candidates_var: Variant = resp_dict.get("candidates")
	if not (candidates_var is Array):
		return ""
	var candidates_arr: Array = candidates_var
	if candidates_arr.is_empty() or not (candidates_arr[0] is Dictionary):
		return ""
	var cand: Dictionary = candidates_arr[0]
	var content_var: Variant = cand.get("content")
	if not (content_var is Dictionary):
		return ""
	var content_dict: Dictionary = content_var
	var parts_var: Variant = content_dict.get("parts")
	if not (parts_var is Array):
		return ""
	var parts_arr: Array = parts_var
	var out_text: String = ""
	for part_var: Variant in parts_arr:
		if part_var is Dictionary:
			var part_dict: Dictionary = part_var
			if bool(part_dict.get("thought", false)):
				_notify_thinking_started()
				continue
			var txt_var: Variant = part_dict.get("text")
			if txt_var != null:
				out_text += str(txt_var)
	return out_text


## Builds SSE streaming URI path without embedding API keys in query strings.
static func build_stream_uri(model_name: String) -> String:
	return "/v1beta/models/%s:streamGenerateContent?alt=sse" % model_name.strip_edges()


## Builds Google AI Studio request headers with `x-goog-api-key`.
static func build_auth_headers(api_key: String, include_json: bool = false) -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray()
	if include_json:
		headers.append(HEADER_JSON)
	headers.append(HEADER_API_KEY_PREFIX + api_key.strip_edges())
	return headers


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


## Emits token count and throughput metrics if `usageMetadata` is present in Gemini payload.
func _emit_usage_if_present(resp_dict: Dictionary) -> void:
	var usage_var: Variant = resp_dict.get("usageMetadata")
	if usage_var is Dictionary:
		var usage: Dictionary = usage_var
		var total_tokens: int = int(usage.get("candidatesTokenCount", 0))
		if total_tokens > 0:
			var tok_per_sec: float = compute_tokens_per_sec(total_tokens, _stream_start_usec)
			Events.stream_metrics_updated.emit(tok_per_sec, total_tokens)


## Extracts human-readable error message from Google AI Studio JSON error body.
func _extract_api_error(raw_body: String, response_code: int) -> String:
	var parsed: Variant = JSON.parse_string(raw_body)
	if parsed is Dictionary:
		var root: Dictionary = parsed
		var err_var: Variant = root.get("error")
		if err_var is Dictionary:
			var err_dict: Dictionary = err_var
			var msg_var: Variant = err_dict.get("message")
			if msg_var != null:
				return "Gemini API %d: %s" % [response_code, str(msg_var)]
	return "Gemini API error %d" % response_code


## Handles non-streaming `generateContent` fallback HTTP completion.
func _on_fallback_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if not _is_streaming:
		return
	if result != HTTPRequest.RESULT_SUCCESS:
		_finish_stream(true, "Gemini fallback HTTP failed (result=%d)" % result)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code != 200:
		_finish_stream(true, _extract_api_error(body_str, response_code))
		return
	var parsed: Variant = JSON.parse_string(body_str)
	if not (parsed is Dictionary):
		_finish_stream(true, "Invalid JSON from Gemini API")
		return
	var resp_dict: Dictionary = parsed
	var raw_out: String = _extract_text_from_response(resp_dict)
	if ReasoningStreamFilterCls.has_think_tags(raw_out):
		_notify_thinking_started()
	var text_out: String = ReasoningStreamFilterCls.strip_think_blocks(raw_out)
	if text_out.is_empty():
		_finish_stream(true, "Gemini returned empty text")
		return
	var finish_reason: String = extract_finish_reason(resp_dict)
	if is_truncation_stop_reason(finish_reason):
		_truncated_stop_reason = finish_reason
	_accumulated_response_buf.set_text(text_out)
	Events.token_received.emit(text_out)
	_emit_usage_if_present(resp_dict)
	_finish_stream(false, "")


## Handles connection test completion for API key verification.
func _on_test_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		Events.gemini_test_completed.emit(false, "Network failure (code %d)" % result)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code == 200:
		Events.gemini_test_completed.emit(true, "Connected to Google AI Studio")
	else:
		Events.gemini_test_completed.emit(false, _extract_api_error(body_str, response_code))


## Parses live Gemini model catalog response and emits prioritized `gemini-*` models.
func _on_models_fetched(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	var empty_models: Array[String] = []
	if result != HTTPRequest.RESULT_SUCCESS:
		Events.gemini_models_fetched.emit(
			false,
			empty_models,
			"Network failure (code %d)" % result
		)
		return
	var body_str: String = body.get_string_from_utf8()
	if response_code != 200:
		Events.gemini_models_fetched.emit(
			false,
			empty_models,
			_extract_api_error(body_str, response_code)
		)
		return
	var parsed: Variant = JSON.parse_string(body_str)
	if not (parsed is Dictionary):
		Events.gemini_models_fetched.emit(false, empty_models, "Invalid JSON from Gemini API")
		return
	var root: Dictionary = parsed
	var models_var: Variant = root.get("models")
	if not (models_var is Array):
		Events.gemini_models_fetched.emit(false, empty_models, "No models list returned")
		return
	var models_arr: Array = models_var
	var filtered: Array[String] = _extract_generate_models(models_arr)
	if filtered.is_empty():
		Events.gemini_models_fetched.emit(false, empty_models, "No Gemini text models found")
		return
	Events.gemini_models_fetched.emit(
		true,
		filtered,
		"Loaded %d models" % filtered.size()
	)


## Filters raw API model entries to `gemini-*` supporting `generateContent`, prioritized 4->3.
func _extract_generate_models(models_arr: Array) -> Array[String]:
	var out: Array[String] = []
	for item_var: Variant in models_arr:
		if not (item_var is Dictionary):
			continue
		var entry: Dictionary = item_var
		if not _supports_generate_content(entry):
			continue
		var raw_name: String = str(entry.get("name", "")).strip_edges()
		var model_id: String = raw_name.trim_prefix("models/")
		if model_id.begins_with("gemini-") and not out.has(model_id):
			out.append(model_id)
	out.sort_custom(_compare_gemini_models)
	return out


## Returns true if a model metadata dict lists `generateContent` in supported methods.
func _supports_generate_content(entry: Dictionary) -> bool:
	var methods_var: Variant = entry.get("supportedGenerationMethods")
	if not (methods_var is Array):
		return false
	var methods_arr: Array = methods_var
	for method_var: Variant in methods_arr:
		if str(method_var) == "generateContent":
			return true
	return false


## Sorts Gemini model IDs placing Gemini 4 first, then Gemini 3, then remaining lexicographically.
func _compare_gemini_models(a: String, b: String) -> bool:
	var rank_a: int = _gemini_model_rank(a)
	var rank_b: int = _gemini_model_rank(b)
	if rank_a != rank_b:
		return rank_a < rank_b
	return a < b


## Assigns sort priority rank (0 = Gemini 3, 1 = Gemini 2.5, 2 = Gemini 2.0, 3 = others).
func _gemini_model_rank(model_id: String) -> int:
	if model_id.begins_with("gemini-3"):
		return 0
	if model_id.begins_with("gemini-2.5"):
		return 1
	if model_id.begins_with("gemini-2.0"):
		return 2
	return 3


## Builds the SSE `streamGenerateContent` request URI without embedding API keys.
func _build_stream_uri(model_name: String) -> String:
	return "/v1beta/models/%s:streamGenerateContent?alt=sse" % model_name.uri_encode()


## Builds the synchronous `generateContent` fallback URL without embedding API keys.
func _build_generate_url(model_name: String) -> String:
	return "https://%s/v1beta/models/%s:generateContent" % [HOST, model_name.uri_encode()]


## Builds the model probe URL for `test_connection` without embedding API keys.
func _build_test_url(model_name: String) -> String:
	return "https://%s/v1beta/models/%s" % [HOST, model_name.uri_encode()]


## Builds the model catalog URL for `fetch_models` without embedding API keys.
func _build_models_url() -> String:
	return "https://%s/v1beta/models?pageSize=100" % HOST


## Builds HTTP headers containing `x-goog-api-key` and optional JSON content type.
func _build_auth_headers(api_key: String, include_json: bool = false) -> PackedStringArray:
	var headers: PackedStringArray = PackedStringArray()
	if include_json:
		headers.append(HEADER_JSON)
	headers.append(HEADER_API_KEY_PREFIX + api_key)
	return headers
