# gdlint: ignore = max-public-methods
## Handles HTTP communication with local Ollama daemon for tags, streaming chat, pull, and VRAM.
class_name OllamaClient
extends Node

## Emitted on the main thread when asynchronous hardware probing completes.
signal hardware_info_ready(snapshot: Dictionary)

## Internal state machine for non-blocking HTTPClient connection and NDJSON streaming.
enum StreamPhase {
	IDLE,
	CONNECTING,
	STREAMING
}

## Model-aware readiness state for local Ollama daemon and active model.
enum ReadinessState {
	OFFLINE,
	NO_MODEL,
	READY
}

## Cross-platform RAM and GPU probe helper.
const HardwareProbeCls = preload("res://scripts/ai/hardware_probe.gd")

## Shared incremental UTF-8 line buffer preload.
const Utf8LineBufferCls = preload("res://scripts/ai/utf8_line_buffer.gd")
const HttpStreamHelperCls = preload("res://scripts/ai/http_stream_helper.gd")
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")
const ReasoningStreamFilterCls = preload("res://scripts/ai/reasoning_stream_filter.gd")
const OpenAIClientCls = preload("res://scripts/ai/openai_client.gd")

## Default Ollama host endpoint.
const HOST: String = "127.0.0.1"

## Default Ollama port number.
const PORT: int = 11434

## Default Ollama base URL.
const DEFAULT_BASE_URL: String = "http://127.0.0.1:11434"

## Path for tags listing.
const URI_TAGS: String = "/api/tags"

## Path for model preload and VRAM eviction.
const URI_GENERATE: String = "/api/generate"

## Path for chat completion streaming.
const URI_CHAT: String = "/api/chat"

## Path for model pull streaming.
const URI_PULL: String = "/api/pull"

## Header content type string.
const HEADER_JSON: String = "Content-Type: application/json"

## Default repetition penalty to prevent loop artifacts.
const DEFAULT_REPEAT_PENALTY: float = 1.15

## Default token lookback window for repetition penalty.
const DEFAULT_REPEAT_LAST_N: int = 128

## Safe bounds and defaults for Ollama context window (`num_ctx`) and output limit (`num_predict`).
const DEFAULT_NUM_CTX: int = 8192
const MIN_NUM_CTX: int = 2048
const MAX_NUM_CTX: int = 131072
const DEFAULT_NUM_PREDICT: int = 8192
const MIN_NUM_PREDICT: int = 256
const MAX_NUM_PREDICT: int = 65536

## Tiered narrative model catalog recommended for game narrative generation.
const NARRATIVE_CATALOG: Array[Dictionary] = [
	{
		"name": "llama3.2:3b",
		"tier": 1,
		"tag": "3B (Q4)",
		"ram": "~2.5 GiB RAM",
		"desc": "Fast lightweight narrative ideation for < 8 GiB RAM machines.",
		"cmd": "ollama pull llama3.2:3b"
	},
	{
		"name": "qwen2.5:3b",
		"tier": 1,
		"tag": "3B (Q4)",
		"ram": "~2.5 GiB RAM",
		"desc": "Crisp instruction following and structured causal outlines on low RAM.",
		"cmd": "ollama pull qwen2.5:3b"
	},
	{
		"name": "gemma4:e4b",
		"tier": 2,
		"tag": "E4B (Q4)",
		"ram": "~4.6 GiB RAM",
		"desc": "Recommended Google Gemma 4 prose quality with deep thinking and high VRAM headroom.",
		"cmd": "ollama pull gemma4:e4b"
	},
	{
		"name": "ministral-3:8b",
		"tier": 2,
		"tag": "8B (Q4)",
		"ram": "~5.5 GiB RAM",
		"desc": "Mistral edge-optimized 8B writer with crisp dialogue and large context support.",
		"cmd": "ollama pull ministral-3:8b"
	},
	{
		"name": "deepseek-r1:8b",
		"tier": 2,
		"tag": "8B (Q4)",
		"ram": "~5.2 GiB RAM",
		"desc": "DeepSeek-R1 0528 Qwen3-8B reasoning model for complex plot and causal chains.",
		"cmd": "ollama pull deepseek-r1:8b"
	},
	{
		"name": "qwen3.5:9b",
		"tier": 2,
		"tag": "9B (Q4)",
		"ram": "~6.2 GiB RAM",
		"desc": "Strong EN/RU multilingual narrative and reasoning model for 8+ GiB VRAM.",
		"cmd": "ollama pull qwen3.5:9b"
	},
	{
		"name": "gemma2:9b",
		"tier": 2,
		"tag": "9B (Q4)",
		"ram": "~6.0 GiB RAM",
		"desc": "Strong prose voice and dramatic scene pacing for 8-16 GiB systems.",
		"cmd": "ollama pull gemma2:9b"
	},
	{
		"name": "qwen2.5:7b",
		"tier": 2,
		"tag": "7B (Q4)",
		"ram": "~5.2 GiB RAM",
		"desc": "Recommended balanced model with reliable Russian and English narrative control.",
		"cmd": "ollama pull qwen2.5:7b"
	},
	{
		"name": "mistral-nemo:12b",
		"tier": 2,
		"tag": "12B (Q4)",
		"ram": "~7.8 GiB RAM",
		"desc": "Rich dialogue and genre versatility with 128K context capacity.",
		"cmd": "ollama pull mistral-nemo:12b"
	},
	{
		"name": "qwen2.5:14b",
		"tier": 3,
		"tag": "14B (Q4)",
		"ram": "~9.8 GiB RAM",
		"desc": "High-coherence multi-beat causal chains and strict anti-slop discipline.",
		"cmd": "ollama pull qwen2.5:14b"
	},
	{
		"name": "gemma3:12b",
		"tier": 3,
		"tag": "12B (Q4)",
		"ram": "~8.5 GiB RAM",
		"desc": "Modern Gemma 3 prose quality with tight instruction adherence.",
		"cmd": "ollama pull gemma3:12b"
	},
	{
		"name": "qwen2.5:32b",
		"tier": 3,
		"tag": "32B (Q4)",
		"ram": "~20.0 GiB RAM",
		"desc": "Flagship local writer for 24+ GiB RAM or high-VRAM workstations.",
		"cmd": "ollama pull qwen2.5:32b"
	}
]

## Map of model names flagged as unavailable due to insufficient system RAM.
var unavailable_models: Dictionary = {}

## Current phase of chat streaming HTTP state machine.
var _stream_phase: StreamPhase = StreamPhase.IDLE

## Pending JSON request body queued while chat HTTPClient connects.
var _pending_request_body: String = ""

## Pending request URI (`<base_path>/api/chat`) queued while chat HTTPClient connects.
var _pending_chat_uri: String = URI_CHAT

## Non-blocking HTTPClient for chat NDJSON streaming.
var _http_client: HTTPClient = HTTPClient.new()

## Current phase of model pull HTTP state machine.
var _pull_phase: StreamPhase = StreamPhase.IDLE

## Active model tag being pulled.
var _pull_model_tag: String = ""

## Pending JSON request body queued while pull HTTPClient connects.
var _pending_pull_body: String = ""

## Pending request URI (`<base_path>/api/pull`) queued while pull HTTPClient connects.
var _pending_pull_uri: String = URI_PULL

## Non-blocking HTTPClient for streaming `POST /api/pull`.
var _pull_client: HTTPClient = HTTPClient.new()

## Incremental UTF-8 line buffer for incoming pull NDJSON lines.
var _pull_buffer: Utf8LineBufferCls = Utf8LineBufferCls.new()

## Raw byte buffer for HTTP >= 400 error bodies during pull streaming.
var _pull_error_bytes: PackedByteArray = PackedByteArray()

## Last observed HTTP status code for the active pull stream.
var _pull_response_code: int = 0

## Flag indicating active pull stream.
var _is_pulling: bool = false

## Flag indicating coalesced pull progress is waiting to emit this frame.
var _has_pending_pull_progress: bool = false

## Latest pull status string buffered for per-frame emission.
var _pending_pull_status: String = ""

## Latest pull completion percentage buffered for per-frame emission.
var _pending_pull_pct: float = 0.0

## One-shot HTTP node for model tags discovery.
var _tags_http: HTTPRequest = HTTPRequest.new()

## One-shot HTTP node for model preload checks.
var _preload_http: HTTPRequest = HTTPRequest.new()

## One-shot HTTP node for VRAM eviction (`keep_alive: 0`).
var _evict_http: HTTPRequest = HTTPRequest.new()

## Active model name used for chat requests.
var _active_model: String = "gemma4:e4b"

## Cached list of installed models from last `/api/tags` check.
var _installed_models: Array[String] = []

## Cached model byte sizes from last `/api/tags` check (`model_name -> size_bytes`).
var _installed_model_sizes: Dictionary = {}

## Whether the last `/api/tags` probe succeeded.
var _daemon_connected: bool = false

## Cached model-aware readiness state from the latest probe or model install.
var _readiness_state: ReadinessState = ReadinessState.OFFLINE

## Incremental UTF-8 line buffer for incoming chat NDJSON chunks.
var _stream_buffer: Utf8LineBufferCls = Utf8LineBufferCls.new()

## Raw byte buffer for HTTP >= 400 error bodies during chat streaming.
var _chat_error_bytes: PackedByteArray = PackedByteArray()

## Last observed HTTP status code for the active chat stream.
var _chat_response_code: int = 0

## Buffer for non-2xx HTTP error response bodies during chat streaming.
var _error_body_buffer: String = ""

## Accumulated chat response buffer for current turn.
var _accumulated_response_buf: StreamTextBufferCls = StreamTextBufferCls.new()

## Compatibility property backed by `_accumulated_response_buf` for tests using get/set.
var _accumulated_response: String:
	get:
		return _accumulated_response_buf.to_text()
	set(value):
		_accumulated_response_buf.set_text(value)

## Coalesced chat token deltas buffered for once-per-frame emission.
var _frame_token_buffer: StreamTextBufferCls = StreamTextBufferCls.new()

## Flag indicating active chat streaming state.
var _is_streaming: bool = false

## Flag preventing duplicate thinking_started emissions per stream.
var _thinking_notified: bool = false

## Shared stateful streaming filter for inline `<think>...</think>` tags.
var _reasoning_filter: ReasoningStreamFilterCls = ReasoningStreamFilterCls.new()

## Active output token limit (`num_predict`) for the in-flight chat stream.
var _active_max_tokens: int = DEFAULT_NUM_PREDICT

## Non-empty stop reason when Ollama reports token-limit truncation (`done_reason == "length"`).
var _truncated_stop_reason: String = ""

## Cached GPU probe result dictionary.
var _gpu_info_cache: Dictionary = {}

## Cached total system physical RAM in GiB.
var _total_ram_gib_cache: float = -1.0

## Cached available system RAM in GiB.
var _available_ram_gib_cache: float = -1.0

## Cached hardware tier (1 = <8 GiB, 2 = 8-16 GiB, 3 = 16+ GiB, -1 = unprobed).
var _hardware_tier_cache: int = -1

## Cached hardware probe snapshot dictionary.
var _hardware_snapshot_cache: Dictionary = {}

## True once asynchronous hardware probing has completed at least once.
var _hardware_probed: bool = false

## True while a background hardware probe task is running.
var _hardware_probe_in_flight: bool = false

## Active WorkerThreadPool task ID for hardware probing (-1 when idle).
var _hardware_probe_task_id: int = -1

## Regex for parsing out-of-memory errors from Ollama.
var _memory_regex: RegEx = RegEx.new()


## Initializes HTTP nodes, compiles OOM regex, connects signals, and disables idle process.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	var compile_err: Error = _memory_regex.compile(
		"memory \\(([0-9.]+) GiB\\) than is available \\(([0-9.]+) GiB\\)"
	)
	if compile_err != OK:
		push_error("OllamaClient: Failed to compile memory regex parser")

	_tags_http.max_redirects = 0
	_preload_http.max_redirects = 0
	_evict_http.max_redirects = 0
	add_child(_tags_http)
	add_child(_preload_http)
	add_child(_evict_http)

	_tags_http.request_completed.connect(_on_tags_request_completed)
	_preload_http.request_completed.connect(_on_preload_request_completed)
	Events.ollama_vram_evict_requested.connect(evict_active_model_from_vram)


## Disconnects global event bus signals and waits for in-flight hardware probe on exit tree.
func _exit_tree() -> void:
	if _hardware_probe_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_hardware_probe_task_id)
		_hardware_probe_task_id = -1
	_hardware_probe_in_flight = false
	if Events.ollama_vram_evict_requested.is_connected(evict_active_model_from_vram):
		Events.ollama_vram_evict_requested.disconnect(evict_active_model_from_vram)


## Drives non-blocking HTTPClient loops for chat streaming and model pull streaming.
func _process(_delta: float) -> void:
	if not _is_streaming and not _is_pulling:
		set_process(false)
		return

	if _is_streaming:
		_poll_chat_stream()
	if _is_pulling:
		_poll_pull_stream()

	if not _is_streaming and not _is_pulling:
		set_process(false)


## Parses and validates an Ollama server URL (supporting `OLLAMA_HOST` shorthand for loopback).
static func parse_endpoint_url(raw_url: String) -> Dictionary:
	var cleaned: String = raw_url.strip_edges()
	if cleaned.is_empty():
		return _invalid_endpoint("Ollama server URL is empty.")
	var candidate: String = cleaned
	if not candidate.contains("://"):
		if candidate.begins_with(":"):
			candidate = "http://%s%s" % [HOST, candidate]
		else:
			candidate = "http://" + candidate
			var slash_idx: int = candidate.find("/", 7)
			var authority: String = (
				candidate.substr(7, slash_idx - 7) if slash_idx >= 0 else candidate.substr(7)
			)
			var path_part: String = candidate.substr(slash_idx) if slash_idx >= 0 else ""
			var low_auth: String = authority.to_lower()
			if low_auth == "localhost" or low_auth == "127.0.0.1" or low_auth == "[::1]":
				candidate = "http://%s:%d%s" % [authority, PORT, path_part]
	elif candidate.to_lower().begins_with("http://"):
		var slash_idx: int = candidate.find("/", 7)
		var authority: String = (
			candidate.substr(7, slash_idx - 7) if slash_idx >= 0 else candidate.substr(7)
		)
		var path_part: String = candidate.substr(slash_idx) if slash_idx >= 0 else ""
		var low_auth: String = authority.to_lower()
		if low_auth == "localhost" or low_auth == "127.0.0.1" or low_auth == "[::1]":
			candidate = "http://%s:%d%s" % [authority, PORT, path_part]

	var parsed: Dictionary = OpenAIClientCls.parse_base_url(candidate)
	var host: String = str(parsed.get("host", ""))
	if host.is_empty():
		return _invalid_endpoint(str(parsed.get("error", "Invalid Ollama server URL.")))
	return {
		"valid": true,
		"use_tls": bool(parsed.get("use_tls", false)),
		"host": host,
		"port": int(parsed.get("port", PORT)),
		"base_path": str(parsed.get("base_path", "")),
		"normalized_url": str(parsed.get("normalized_url", "")),
		"is_loopback": OpenAIClientCls.is_loopback_host(host),
		"error": ""
	}


## Returns a standardized invalid endpoint dictionary.
static func _invalid_endpoint(error_msg: String) -> Dictionary:
	return {
		"valid": false,
		"use_tls": false,
		"host": "",
		"port": PORT,
		"base_path": "",
		"normalized_url": "",
		"is_loopback": false,
		"error": error_msg
	}


## Resolves the active Ollama endpoint from `DataStore.get_effective_ollama_base_url()`.
func get_resolved_endpoint() -> Dictionary:
	var raw_url: String = DataStore.get_effective_ollama_base_url()
	return parse_endpoint_url(raw_url)


## Returns true if the active Ollama endpoint is valid and targets a local loopback host.
func is_local_endpoint() -> bool:
	var ep: Dictionary = get_resolved_endpoint()
	return bool(ep.get("valid", false)) and bool(ep.get("is_loopback", false))


## Queries Ollama `/api/tags` endpoint to discover installed models and daemon status.
func check_connection_and_fetch_models(force: bool = false) -> void:
	if _tags_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		if not force:
			return
		_tags_http.cancel_request()
	var ep: Dictionary = get_resolved_endpoint()
	if not bool(ep.get("valid", false)):
		_daemon_connected = false
		_installed_models.clear()
		_readiness_state = ReadinessState.OFFLINE
		var ep_err: String = str(ep.get("error", Loc.t("err_ollama_daemon_unreachable")))
		Events.ollama_status_changed.emit(false, ep_err)
		Events.ollama_readiness_changed.emit(_readiness_state, "")
		var empty_models: Array[String] = []
		Events.models_loaded.emit(empty_models)
		return
	var url: String = str(ep.get("normalized_url", "")) + URI_TAGS
	var err: Error = _tags_http.request(url)
	if err == ERR_BUSY:
		return
	if err != OK:
		_daemon_connected = false
		_installed_models.clear()
		_readiness_state = ReadinessState.OFFLINE
		Events.ollama_status_changed.emit(false, Loc.t("err_ollama_daemon_unreachable"))
		Events.ollama_readiness_changed.emit(_readiness_state, "")
		var empty_models: Array[String] = []
		Events.models_loaded.emit(empty_models)


## Returns whether the local Ollama daemon responded to the latest health probe.
func is_connected_to_daemon() -> bool:
	return _daemon_connected


## Returns the list of installed Ollama models discovered in the last check.
func get_installed_models() -> Array[String]:
	return _installed_models.duplicate()


## Normalizes an Ollama model tag, appending `:latest` when no explicit tag is present.
static func normalize_model_tag(model_tag: String) -> String:
	var clean: String = model_tag.strip_edges()
	if clean.is_empty():
		return ""
	if not clean.contains(":"):
		return clean + ":latest"
	return clean


## Returns true if two Ollama model tags refer to the same model (normalizing `:latest`).
static func model_tags_match(tag_a: String, tag_b: String) -> bool:
	var norm_a: String = normalize_model_tag(tag_a)
	var norm_b: String = normalize_model_tag(tag_b)
	if norm_a.is_empty() or norm_b.is_empty():
		return false
	return norm_a == norm_b


## Returns true if `model_tag` matches any tag in `installed_list` (with `:latest` normalization).
static func has_installed_model(model_tag: String, installed_list: Array[String]) -> bool:
	var norm_target: String = normalize_model_tag(model_tag)
	if norm_target.is_empty():
		return false
	for tag: String in installed_list:
		if normalize_model_tag(tag) == norm_target:
			return true
	return false


## Picks the best installed fallback model, preferring `NARRATIVE_CATALOG` entries for `tier`.
static func select_fallback_model(installed_list: Array[String], hardware_tier: int) -> String:
	if installed_list.is_empty():
		return ""
	for entry: Dictionary in NARRATIVE_CATALOG:
		if int(entry.get("tier", 2)) != hardware_tier:
			continue
		var catalog_name: String = str(entry.get("name", ""))
		for installed_tag: String in installed_list:
			if model_tags_match(installed_tag, catalog_name):
				return installed_tag
	return installed_list[0]


## Returns true if `model_tag` matches any currently cached installed model tag.
func is_model_installed(model_tag: String) -> bool:
	return has_installed_model(model_tag, _installed_models)


## Evaluates current model-aware Ollama readiness (`OFFLINE`, `NO_MODEL`, or `READY`).
func get_readiness_state(model_tag: String = "") -> ReadinessState:
	if not _daemon_connected:
		return ReadinessState.OFFLINE
	var target: String = DataStore.ollama_model if model_tag.is_empty() else model_tag
	if is_model_installed(target):
		return ReadinessState.READY
	return ReadinessState.NO_MODEL


## Records a newly pulled model in the local cache and refreshes readiness state.
func mark_model_installed(model_tag: String) -> void:
	var clean: String = model_tag.strip_edges()
	if clean.is_empty():
		return
	if not is_model_installed(clean):
		_installed_models.append(clean)
	_readiness_state = get_readiness_state()
	if _daemon_connected:
		Events.ollama_readiness_changed.emit(_readiness_state, DataStore.ollama_model)


## Returns true if a chat stream is currently active.
func is_streaming() -> bool:
	return _is_streaming


## Returns true if a model pull stream is currently active.
func is_pulling() -> bool:
	return _is_pulling


## Preloads target model into memory via keep_alive generation request.
func preload_model(model_name: String) -> void:
	_active_model = model_name
	var ep: Dictionary = get_resolved_endpoint()
	if not bool(ep.get("valid", false)):
		Events.ollama_status_changed.emit(false, str(ep.get("error", "Invalid Ollama URL")))
		return
	print("OllamaClient: Preloading model ", model_name)
	var url: String = str(ep.get("normalized_url", "")) + URI_GENERATE
	var headers: PackedStringArray = PackedStringArray([HEADER_JSON])
	var body_dict: Dictionary = {
		"model": model_name,
		"keep_alive": "5m"
	}
	var err: Error = _preload_http.request(
		url,
		headers,
		HTTPClient.METHOD_POST,
		JSON.stringify(body_dict)
	)
	if err != OK:
		Events.ollama_status_changed.emit(false, "Failed to send preload request")


## Immediately unloads the active Ollama model from GPU VRAM (`keep_alive: 0`).
func evict_active_model_from_vram() -> void:
	evict_model_from_vram(_active_model)


## Unloads a specified model (or active model) from GPU VRAM (`keep_alive: 0`).
func evict_model_from_vram(model_name: String = "") -> void:
	var target: String = model_name if not model_name.is_empty() else _active_model
	if target.is_empty():
		return
	if _is_streaming:
		stop_stream()
	var ep: Dictionary = get_resolved_endpoint()
	if not bool(ep.get("valid", false)):
		return
	print("OllamaClient: Evicting model from VRAM: ", target)
	if _evict_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		_evict_http.cancel_request()
	var url: String = str(ep.get("normalized_url", "")) + URI_GENERATE
	var headers: PackedStringArray = PackedStringArray([HEADER_JSON])
	var body_dict: Dictionary = {
		"model": target,
		"keep_alive": 0
	}
	_evict_http.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(body_dict))


## Returns true if `model_name` belongs to an Ollama reasoning model family supporting `think`.
static func is_thinking_model(model_name: String) -> bool:
	var norm: String = model_name.strip_edges().to_lower()
	var slash_idx: int = norm.rfind("/")
	if slash_idx >= 0:
		norm = norm.substr(slash_idx + 1)
	var colon_idx: int = norm.find(":")
	var base: String = norm.substr(0, colon_idx) if colon_idx >= 0 else norm
	for prefix: String in [
		"gemma4", "deepseek-r1", "qwen3", "qwq", "gpt-oss", "cogito", "magistral", "phi4-reasoning"
	]:
		if base == prefix or base.begins_with(prefix + "-") or base.begins_with(prefix + "."):
			return true
	return false


## Builds the `/api/chat` JSON payload with clamped `num_ctx`, `num_predict`, `temperature`, and `think`.
static func build_chat_payload(
	model_name: String,
	messages: Array[Dictionary],
	num_ctx: int = DEFAULT_NUM_CTX,
	temperature: float = 0.7,
	top_p: float = 0.9,
	stop_tokens: Array[String] = [],
	num_predict: int = DEFAULT_NUM_PREDICT,
	think_enabled: bool = true
) -> Dictionary:
	var resolved_ctx: int = clampi(num_ctx, MIN_NUM_CTX, MAX_NUM_CTX)
	var resolved_predict: int = clampi(num_predict, MIN_NUM_PREDICT, MAX_NUM_PREDICT)
	var resolved_temp: float = snappedf(clampf(temperature, 0.0, 2.0), 0.01)
	var options_dict: Dictionary = {
		"num_ctx": resolved_ctx,
		"num_predict": resolved_predict,
		"temperature": resolved_temp,
		"top_p": top_p,
		"repeat_penalty": DEFAULT_REPEAT_PENALTY,
		"repeat_last_n": DEFAULT_REPEAT_LAST_N
	}
	if not stop_tokens.is_empty():
		options_dict["stop"] = stop_tokens
	var payload_dict: Dictionary = {
		"model": model_name,
		"messages": messages,
		"stream": true,
		"options": options_dict
	}
	if is_thinking_model(model_name):
		payload_dict["think"] = think_enabled
	return payload_dict


## Returns true if an Ollama `done_reason` indicates generation stopped due to a token limit.
static func is_truncation_stop_reason(done_reason: String) -> bool:
	return done_reason.strip_edges().to_lower() == "length"


## Starts non-blocking chunked NDJSON streaming chat request via `/api/chat`.
func start_chat_stream(
	model_name: String,
	messages: Array[Dictionary],
	num_ctx: int = DEFAULT_NUM_CTX,
	temperature: float = 0.7,
	top_p: float = 0.9,
	stop_tokens: Array[String] = [],
	think_enabled: bool = true,
	num_predict: int = DEFAULT_NUM_PREDICT
) -> void:
	if _is_streaming:
		stop_stream()

	_active_model = model_name
	_active_max_tokens = clampi(num_predict, MIN_NUM_PREDICT, MAX_NUM_PREDICT)
	_truncated_stop_reason = ""
	_stream_buffer.clear()
	_chat_error_bytes.clear()
	_chat_response_code = 0
	_accumulated_response_buf.clear()
	_frame_token_buffer.clear()
	_thinking_notified = false
	_reasoning_filter.reset()

	var ep: Dictionary = get_resolved_endpoint()
	if not bool(ep.get("valid", false)):
		Events.generation_error.emit(str(ep.get("error", Loc.t("err_ollama_connect_init"))))
		return

	var payload_dict: Dictionary = build_chat_payload(
		model_name,
		messages,
		num_ctx,
		temperature,
		top_p,
		stop_tokens,
		_active_max_tokens,
		think_enabled
	)
	_pending_request_body = JSON.stringify(payload_dict)
	_pending_chat_uri = str(ep.get("base_path", "")) + URI_CHAT

	var use_tls: bool = bool(ep.get("use_tls", false))
	var tls_opts: TLSOptions = TLSOptions.client() if use_tls else null
	var conn_err: Error = _http_client.connect_to_host(
		str(ep.get("host", HOST)),
		int(ep.get("port", PORT)),
		tls_opts
	)
	if conn_err != OK:
		Events.generation_error.emit(Loc.t("err_ollama_connect_init"))
		return

	_stream_phase = StreamPhase.CONNECTING
	_is_streaming = true
	set_process(true)
	print("OllamaClient: Streaming chat started with ", model_name)


## Aborts active chat stream connection immediately.
func stop_stream() -> void:
	if not _is_streaming:
		return
	print("OllamaClient: Stopping active chat stream")
	_frame_token_buffer.clear()
	_reasoning_filter.reset()
	_truncated_stop_reason = ""
	_http_client.close()
	_finish_stream(false, "", true)


## Starts streaming `POST /api/pull` to download `model_tag` with progress updates.
func pull_model(model_tag: String) -> void:
	var clean_tag: String = model_tag.strip_edges()
	if clean_tag.is_empty():
		Events.model_pull_finished.emit("", false, "Model tag cannot be empty")
		return
	if _is_pulling:
		cancel_pull()

	_pull_model_tag = clean_tag
	_pull_buffer.clear()
	_pull_error_bytes.clear()
	_pull_response_code = 0
	_has_pending_pull_progress = false
	_pending_pull_status = ""
	_pending_pull_pct = 0.0
	var ep: Dictionary = get_resolved_endpoint()
	if not bool(ep.get("valid", false)):
		Events.model_pull_finished.emit(
			clean_tag, false, str(ep.get("error", "Invalid Ollama server URL"))
		)
		return

	var payload: Dictionary = {
		"model": clean_tag,
		"stream": true
	}
	_pending_pull_body = JSON.stringify(payload)
	_pending_pull_uri = str(ep.get("base_path", "")) + URI_PULL

	var use_tls: bool = bool(ep.get("use_tls", false))
	var tls_opts: TLSOptions = TLSOptions.client() if use_tls else null
	var conn_err: Error = _pull_client.connect_to_host(
		str(ep.get("host", HOST)),
		int(ep.get("port", PORT)),
		tls_opts
	)
	if conn_err != OK:
		Events.model_pull_finished.emit(clean_tag, false, "Failed to connect to Ollama for pull")
		return

	_pull_phase = StreamPhase.CONNECTING
	_is_pulling = true
	set_process(true)
	print("OllamaClient: Pulling model ", clean_tag)


## Aborts active model pull stream.
func cancel_pull() -> void:
	if not _is_pulling:
		return
	print("OllamaClient: Cancelling model pull ", _pull_model_tag)
	_has_pending_pull_progress = false
	_pending_pull_status = ""
	_pending_pull_pct = 0.0
	_pull_client.close()
	_finish_pull(false, "Pull cancelled")


## Looks up an environment variable with optional test overrides.
static func _get_env_value(key: String, env_overrides: Dictionary) -> String:
	if env_overrides.has(key):
		return str(env_overrides.get(key, ""))
	return OS.get_environment(key)


## Resolves the Ollama executable path across standard OS install locations.
static func resolve_ollama_executable(
	os_name: String = "",
	env_overrides: Dictionary = {},
	exists_fn: Callable = Callable()
) -> String:
	var target_os: String = OS.get_name() if os_name.is_empty() else os_name
	var candidates: Array[String] = []
	match target_os:
		"macOS":
			candidates = [
				"/opt/homebrew/bin/ollama",
				"/usr/local/bin/ollama",
				"/Applications/Ollama.app/Contents/Resources/ollama"
			]
		"Windows":
			var local_app_data: String = _get_env_value(
				"LOCALAPPDATA", env_overrides
			).strip_edges()
			if not local_app_data.is_empty():
				var trimmed: String = local_app_data.trim_suffix("\\").trim_suffix("/")
				candidates.append(trimmed + "\\Programs\\Ollama\\ollama.exe")
		"Linux":
			candidates = ["/usr/local/bin/ollama", "/usr/bin/ollama"]
			var home_dir: String = _get_env_value("HOME", env_overrides).strip_edges()
			if not home_dir.is_empty():
				candidates.append(home_dir.trim_suffix("/") + "/.local/bin/ollama")
	for candidate: String in candidates:
		var found: bool = (
			bool(exists_fn.call(candidate))
			if exists_fn.is_valid()
			else FileAccess.file_exists(candidate)
		)
		if found:
			return candidate
	return "ollama.exe" if target_os == "Windows" else "ollama"


## Launches `ollama serve` as a detached background process for local endpoints only.
func launch_ollama_serve() -> int:
	if not is_local_endpoint():
		return -1
	var exe_path: String = resolve_ollama_executable()
	var pid: int = OS.create_process(exe_path, ["serve"])
	print("OllamaClient: Spawned '%s serve' PID=%d" % [exe_path, pid])
	return pid


## Returns true once asynchronous hardware probing has populated cached hardware values.
func has_hardware_info() -> bool:
	return _hardware_probed


## Returns true while an asynchronous hardware probe worker task is currently running.
func is_hardware_probe_in_flight() -> bool:
	return _hardware_probe_in_flight


## Returns a copy of the latest cached hardware probe snapshot (empty if unprobed).
func get_cached_hardware_snapshot() -> Dictionary:
	return _hardware_snapshot_cache.duplicate(true)


## Probes OS, RAM, GPU, and hardware tier asynchronously via WorkerThreadPool.
func probe_hardware_async(force_refresh: bool = false) -> void:
	if _hardware_probe_in_flight:
		return
	if not force_refresh and _hardware_probed:
		hardware_info_ready.emit(_hardware_snapshot_cache.duplicate(true))
		return

	var os_name: String = OS.get_name()
	var mem_info: Dictionary = OS.get_memory_info()
	var adapter_name: String = RenderingServer.get_video_adapter_name()
	var physical_ram_gib: float = _extract_physical_ram_gib(mem_info)

	_hardware_probe_in_flight = true
	_hardware_probe_task_id = WorkerThreadPool.add_task(func() -> void:
		var snapshot: Dictionary = _run_hardware_probe_worker(
			os_name,
			mem_info,
			physical_ram_gib,
			adapter_name
		)
		call_deferred(&"_on_hardware_probe_completed", snapshot)
	)


## Queries system total physical RAM in GiB using cached value or OS / `/proc/meminfo` fallback.
func get_system_total_ram_gib() -> float:
	if _total_ram_gib_cache > 0.0:
		return _total_ram_gib_cache

	var physical_gib: float = _extract_physical_ram_gib(OS.get_memory_info())
	if physical_gib > 0.0:
		_total_ram_gib_cache = physical_gib
		return _total_ram_gib_cache

	if OS.get_name() == "Linux":
		var proc_total: float = HardwareProbeCls.read_proc_meminfo_gib("MemTotal:")
		if proc_total > 0.0:
			_total_ram_gib_cache = proc_total
		return proc_total

	return -1.0


## Returns cached available RAM in GiB, or `-1.0` while triggering async probe if unprobed.
func get_system_available_ram_gib() -> float:
	if _available_ram_gib_cache > 0.0:
		return _available_ram_gib_cache
	if not _hardware_probed and not _hardware_probe_in_flight:
		probe_hardware_async()
	return -1.0


## Returns cached GPU info dictionary, or `{}` while triggering async probe if unprobed.
func get_gpu_info() -> Dictionary:
	if not _gpu_info_cache.is_empty():
		return _gpu_info_cache.duplicate(true)
	if not _hardware_probed and not _hardware_probe_in_flight:
		probe_hardware_async()
	return {}


## Computes hardware tier (1 = <8 GiB, 2 = 8-16 GiB, 3 = 16+ GiB), cached once computed.
func get_hardware_tier() -> int:
	if _hardware_tier_cache > 0:
		return _hardware_tier_cache
	var ram_gib: float = get_system_total_ram_gib()
	_hardware_tier_cache = _compute_hardware_tier(ram_gib)
	return _hardware_tier_cache


## Returns true if model is not blocked due to insufficient RAM.
func is_model_available(model_name: String) -> bool:
	return not unavailable_models.has(model_name)


## Removes a model from the unavailable cache to allow manual override.
func force_allow_model(model_name: String) -> void:
	if unavailable_models.has(model_name):
		unavailable_models.erase(model_name)
		Events.model_availability_updated.emit(unavailable_models)


## Returns memory shortfall info for a model, or `{}` if available.
func get_model_memory_info(model_name: String) -> Dictionary:
	var info_var: Variant = unavailable_models.get(model_name)
	if info_var is Dictionary:
		return info_var
	return {}


## Polls the chat stream HTTPClient state machine within the per-frame budget.
func _poll_chat_stream() -> void:
	var deadline_usec: int = HttpStreamHelperCls.create_deadline_usec()
	var status: HTTPClient.Status = HTTPClient.STATUS_DISCONNECTED

	if _stream_phase == StreamPhase.CONNECTING:
		status = HttpStreamHelperCls.advance_connecting(_http_client, deadline_usec)
		match status:
			HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING:
				return
			HTTPClient.STATUS_CONNECTED:
				var headers: PackedStringArray = PackedStringArray([HEADER_JSON])
				var req_err: Error = _http_client.request(
					HTTPClient.METHOD_POST,
					_pending_chat_uri,
					headers,
					_pending_request_body
				)
				_pending_request_body = ""
				if req_err != OK:
					_finish_stream(true, Loc.t("err_ollama_dispatch"))
					return
				_stream_phase = StreamPhase.STREAMING
				status = HttpStreamHelperCls.poll_once(_http_client)
			_:
				_finish_stream(true, Loc.t("err_ollama_unreachable"))
				return
	else:
		status = HttpStreamHelperCls.poll_once(_http_client)

	if status == HTTPClient.STATUS_BODY:
		HttpStreamHelperCls.drain_body_chunks(_http_client, _process_chat_chunk, deadline_usec)
		_flush_frame_tokens()
		if not _is_streaming:
			return
		status = _http_client.get_status()

	match status:
		HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_BODY:
			pass
		HTTPClient.STATUS_CONNECTED:
			_handle_chat_stream_closed("Ollama stream closed with empty response")
		HTTPClient.STATUS_DISCONNECTED:
			_handle_chat_stream_closed(Loc.t("err_ollama_closed"))
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_finish_stream(true, Loc.t("err_ollama_http"))


## Polls the model pull HTTPClient state machine within the per-frame budget.
func _poll_pull_stream() -> void:
	var deadline_usec: int = HttpStreamHelperCls.create_deadline_usec()
	var status: HTTPClient.Status = HTTPClient.STATUS_DISCONNECTED

	if _pull_phase == StreamPhase.CONNECTING:
		status = HttpStreamHelperCls.advance_connecting(_pull_client, deadline_usec)
		match status:
			HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING:
				return
			HTTPClient.STATUS_CONNECTED:
				var headers: PackedStringArray = PackedStringArray([HEADER_JSON])
				var req_err: Error = _pull_client.request(
					HTTPClient.METHOD_POST,
					_pending_pull_uri,
					headers,
					_pending_pull_body
				)
				_pending_pull_body = ""
				if req_err != OK:
					_finish_pull(false, "Failed to dispatch model pull request")
					return
				_pull_phase = StreamPhase.STREAMING
				status = HttpStreamHelperCls.poll_once(_pull_client)
			_:
				_finish_pull(false, "Could not reach Ollama host for pull")
				return
	else:
		status = HttpStreamHelperCls.poll_once(_pull_client)

	if status == HTTPClient.STATUS_BODY:
		HttpStreamHelperCls.drain_body_chunks(_pull_client, _process_pull_chunk, deadline_usec)
		_flush_pull_progress()
		if not _is_pulling:
			return
		status = _pull_client.get_status()

	match status:
		HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_BODY:
			pass
		HTTPClient.STATUS_CONNECTED:
			_handle_pull_stream_closed(true, "")
		HTTPClient.STATUS_DISCONNECTED:
			_handle_pull_stream_closed(false, "Pull connection closed unexpectedly")
		HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_finish_pull(false, "HTTP connection error during pull")


## Parses a single NDJSON chunk from `/api/chat`. Returns false when streaming ends.
func _process_chat_chunk(chunk: PackedByteArray) -> bool:
	_ingest_chat_chunk(chunk, _http_client.get_response_code())
	return _is_streaming

## Buffers an incoming `/api/chat` chunk, routing HTTP >= 400 bytes to error collection.
func _ingest_chat_chunk(chunk: PackedByteArray, response_code: int) -> void:
	if response_code > 0:
		_chat_response_code = response_code
	if response_code >= 400:
		_chat_error_bytes.append_array(chunk)
		return
	_process_chat_lines(_stream_buffer.push_chunk(chunk))


## Parses complete NDJSON lines from `/api/chat` and emits tokens, metrics, or errors.
func _process_chat_lines(lines: PackedStringArray) -> bool:
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue

		var parse_res: Variant = JSON.parse_string(line)
		if parse_res is Dictionary:
			var dict: Dictionary = parse_res
			var err_var: Variant = dict.get("error")
			if err_var != null:
				_flush_frame_tokens()
				if _is_streaming:
					_finish_stream(true, str(err_var))
				return false

			var msg_var: Variant = dict.get("message")
			if msg_var is Dictionary:
				var msg_dict: Dictionary = msg_var
				var thinking_var: Variant = msg_dict.get("thinking")
				var thinking: String = str(thinking_var) if thinking_var != null else ""
				if not thinking.is_empty():
					_notify_thinking_started()
				var content_var: Variant = msg_dict.get("content")
				var content: String = str(content_var) if content_var != null else ""
				if not content.is_empty():
					var visible: String = _reasoning_filter.push(content)
					if _reasoning_filter.has_seen_thinking():
						_notify_thinking_started()
					if not visible.is_empty():
						_accumulated_response_buf.append(visible)
						_frame_token_buffer.append(visible)

			var done_var: Variant = dict.get("done")
			var is_done: bool = bool(done_var) if done_var != null else false
			if is_done:
				var tail: String = _reasoning_filter.flush(true)
				if not tail.is_empty():
					_accumulated_response_buf.append(tail)
					_frame_token_buffer.append(tail)
				_flush_frame_tokens()
				if not _is_streaming:
					return false
				var done_reason_var: Variant = dict.get("done_reason")
				if done_reason_var != null:
					var done_reason: String = str(done_reason_var).strip_edges()
					if is_truncation_stop_reason(done_reason):
						_truncated_stop_reason = done_reason
				var eval_count: int = int(dict.get("eval_count", 0))
				var eval_dur_ns: float = float(dict.get("eval_duration", 0.0))
				if eval_count > 0 and eval_dur_ns > 0.0:
					var tok_per_sec: float = float(eval_count) / (eval_dur_ns / 1e9)
					Events.stream_metrics_updated.emit(tok_per_sec, eval_count)
				_finish_stream(false, "")
				return false
	return _is_streaming


## Emits `Events.thinking_started` once per generation turn before visible text arrives.
func _notify_thinking_started() -> void:
	if not _thinking_notified and _accumulated_response_buf.is_empty():
		_thinking_notified = true
		Events.thinking_started.emit(_active_model)


## Flushes trailing chat lines and terminates cleanly on HTTP errors or empty streams.
func _handle_chat_stream_closed(empty_msg: String) -> void:
	var code: int = _http_client.get_response_code()
	if code <= 0:
		code = _chat_response_code
	if code >= 400 or not _chat_error_bytes.is_empty():
		var err_body: String = _chat_error_bytes.get_string_from_utf8()
		_finish_stream(true, _extract_ollama_error(err_body, code))
		return

	_process_chat_lines(_stream_buffer.flush())
	if not _is_streaming:
		return
	var tail: String = _reasoning_filter.flush(true)
	if not tail.is_empty():
		_accumulated_response_buf.append(tail)
		_frame_token_buffer.append(tail)
	_flush_frame_tokens()
	if not _is_streaming:
		return
	if not _accumulated_response_buf.is_empty():
		_finish_stream(false, "")
	else:
		_finish_stream(true, empty_msg)


## Reads NDJSON lines from `POST /api/pull` and emits pull progress updates.
func _process_pull_chunk(chunk: PackedByteArray) -> bool:
	_ingest_pull_chunk(chunk, _pull_client.get_response_code())
	return _is_pulling

## Buffers an incoming `/api/pull` chunk, routing HTTP >= 400 bytes to error collection.
func _ingest_pull_chunk(chunk: PackedByteArray, response_code: int) -> void:
	if response_code > 0:
		_pull_response_code = response_code
	if response_code >= 400:
		_pull_error_bytes.append_array(chunk)
		return
	_process_pull_lines(_pull_buffer.push_chunk(chunk))


## Parses complete NDJSON lines from `/api/pull` and emits pull progress or errors.
func _process_pull_lines(lines: PackedStringArray) -> bool:
	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue

		var parse_res: Variant = JSON.parse_string(line)
		if parse_res is Dictionary:
			var dict: Dictionary = parse_res
			var err_var: Variant = dict.get("error")
			if err_var != null:
				_flush_pull_progress()
				if _is_pulling:
					_finish_pull(false, str(err_var))
				return false

			var status_str: String = str(dict.get("status", ""))
			var total_bytes: float = float(dict.get("total", 0.0))
			var completed_bytes: float = float(dict.get("completed", 0.0))
			var pct: float = 0.0
			if total_bytes > 0.0:
				pct = clampf((completed_bytes / total_bytes) * 100.0, 0.0, 100.0)
			elif status_str == "success":
				pct = 100.0

			_has_pending_pull_progress = true
			_pending_pull_status = status_str
			_pending_pull_pct = pct
			if status_str == "success":
				_flush_pull_progress()
				if _is_pulling:
					_finish_pull(true, "")
				return false
	return _is_pulling


## Emits coalesced chat tokens for the current frame if any arrived.
func _flush_frame_tokens() -> void:
	if _frame_token_buffer.is_empty():
		return
	Events.token_received.emit(_frame_token_buffer.take_text())


## Emits the latest coalesced model pull progress for the current frame if any arrived.
func _flush_pull_progress() -> void:
	if not _has_pending_pull_progress:
		return
	var status_str: String = _pending_pull_status
	var pct: float = _pending_pull_pct
	_has_pending_pull_progress = false
	_pending_pull_status = ""
	_pending_pull_pct = 0.0
	Events.model_pull_progress.emit(_pull_model_tag, status_str, pct)


## Flushes trailing pull lines and terminates cleanly on HTTP errors or stream close.
func _handle_pull_stream_closed(clean_close: bool, disconnect_msg: String) -> void:
	var code: int = _pull_client.get_response_code()
	if code <= 0:
		code = _pull_response_code
	if code >= 400 or not _pull_error_bytes.is_empty():
		var err_body: String = _pull_error_bytes.get_string_from_utf8()
		_finish_pull(false, _extract_ollama_error(err_body, code))
		return

	_process_pull_lines(_pull_buffer.flush())
	if not _is_pulling:
		return
	if clean_close:
		_finish_pull(true, "")
	else:
		_finish_pull(false, disconnect_msg)


## Extracts a human-readable error message from an Ollama HTTP error response body.
func _extract_ollama_error(raw_body: String, response_code: int) -> String:
	var trimmed: String = raw_body.strip_edges()
	var parsed: Variant = JSON.parse_string(trimmed) if not trimmed.is_empty() else null
	if parsed is Dictionary:
		var err_dict: Dictionary = parsed
		var err_var: Variant = err_dict.get("error")
		if err_var != null and not str(err_var).strip_edges().is_empty():
			return "Ollama API %d: %s" % [response_code, str(err_var).strip_edges()]
	if not trimmed.is_empty():
		return "Ollama API %d: %s" % [response_code, trimmed]
	return "Ollama API error %d" % response_code


## Finalizes active chat streaming session and emits result, cancellation, or error.
func _finish_stream(has_error: bool, error_msg: String, cancelled: bool = false) -> void:
	var trunc_reason: String = _truncated_stop_reason
	var max_tok: int = _active_max_tokens
	_is_streaming = false
	_stream_phase = StreamPhase.IDLE
	_pending_request_body = ""
	_frame_token_buffer.clear()
	_thinking_notified = false
	_reasoning_filter.reset()
	_truncated_stop_reason = ""
	_stream_buffer.clear()
	_chat_error_bytes.clear()
	_chat_response_code = 0
	_http_client.close()

	if cancelled:
		Events.generation_cancelled.emit()
		print("OllamaClient: Stream cancelled, chars=", _accumulated_response_buf.length())
	elif has_error:
		Events.generation_error.emit(error_msg)
		print("OllamaClient: Stream finished, chars=", _accumulated_response_buf.length())
	else:
		var final_text: String = _accumulated_response_buf.to_text()
		if not trunc_reason.is_empty():
			Events.generation_truncated.emit("ollama", trunc_reason, max_tok)
		Events.generation_finished.emit(final_text)
		print("OllamaClient: Stream finished, chars=", final_text.length())


## Finalizes active pull session and refreshes installed model list on success.
func _finish_pull(success: bool, error_msg: String) -> void:
	var finished_tag: String = _pull_model_tag
	_is_pulling = false
	_pull_phase = StreamPhase.IDLE
	_pending_pull_body = ""
	_pull_model_tag = ""
	_has_pending_pull_progress = false
	_pending_pull_status = ""
	_pending_pull_pct = 0.0
	_pull_buffer.clear()
	_pull_error_bytes.clear()
	_pull_response_code = 0
	_pull_client.close()

	Events.model_pull_finished.emit(finished_tag, success, error_msg)
	print("OllamaClient: Pull finished tag=", finished_tag, " success=", success)
	if success:
		check_connection_and_fetch_models(true)


## Extracts physical RAM in GiB from an `OS.get_memory_info()` dictionary.
func _extract_physical_ram_gib(mem_info: Dictionary) -> float:
	var physical_var: Variant = mem_info.get("physical")
	if physical_var != null:
		var physical_bytes: float = float(physical_var)
		if physical_bytes > 0.0:
			return physical_bytes / (1024.0 * 1024.0 * 1024.0)
	return -1.0


## Computes hardware tier (1 = <8 GiB, 2 = 8-16 GiB, 3 = 16+ GiB) from total RAM in GiB.
func _compute_hardware_tier(ram_gib: float) -> int:
	if ram_gib > 0.0 and ram_gib < 8.0:
		return 1
	if ram_gib >= 16.0:
		return 3
	return 2


## Executes cross-platform hardware probes on a WorkerThreadPool thread and returns a snapshot.
func _run_hardware_probe_worker(
	os_name: String,
	mem_info: Dictionary,
	physical_ram_gib: float,
	adapter_name: String
) -> Dictionary:
	var total_ram_gib: float = physical_ram_gib
	if total_ram_gib <= 0.0 and os_name == "Linux":
		total_ram_gib = HardwareProbeCls.read_proc_meminfo_gib("MemTotal:")
	var available_ram_gib: float = HardwareProbeCls.get_available_ram_gib_from_snapshot(
		os_name,
		mem_info
	)
	var gpu_info: Dictionary = HardwareProbeCls.get_gpu_info_from_snapshot(
		total_ram_gib,
		os_name,
		adapter_name
	)
	var tier: int = _compute_hardware_tier(total_ram_gib)
	return {
		"os_name": os_name,
		"total_ram_gib": total_ram_gib,
		"available_ram_gib": available_ram_gib,
		"gpu": gpu_info,
		"tier": tier
	}


## Populates hardware caches on the main thread when the WorkerThreadPool probe completes.
func _on_hardware_probe_completed(snapshot: Dictionary) -> void:
	if _hardware_probe_task_id != -1:
		WorkerThreadPool.wait_for_task_completion(_hardware_probe_task_id)
		_hardware_probe_task_id = -1
	_hardware_probe_in_flight = false
	if not is_inside_tree():
		return

	_total_ram_gib_cache = float(snapshot.get("total_ram_gib", -1.0))
	_available_ram_gib_cache = float(snapshot.get("available_ram_gib", -1.0))
	var gpu_var: Variant = snapshot.get("gpu")
	if gpu_var is Dictionary:
		var gpu_dict: Dictionary = gpu_var
		_gpu_info_cache = gpu_dict.duplicate(true)
	_hardware_tier_cache = _compute_hardware_tier(_total_ram_gib_cache)
	var normalized: Dictionary = snapshot.duplicate(true)
	normalized["tier"] = _hardware_tier_cache
	_hardware_snapshot_cache = normalized
	_hardware_probed = true
	if not _installed_model_sizes.is_empty() and _available_ram_gib_cache > 0.0:
		_evaluate_model_availability(_available_ram_gib_cache)
		Events.model_availability_updated.emit(unavailable_models)
	hardware_info_ready.emit(_hardware_snapshot_cache.duplicate(true))


## Evaluates `unavailable_models` from cached `_installed_model_sizes` against available RAM.
func _evaluate_model_availability(avail_ram_gib: float) -> void:
	unavailable_models.clear()
	if avail_ram_gib <= 0.0:
		return
	for model_name_var: Variant in _installed_model_sizes.keys():
		var model_name: String = str(model_name_var)
		var size_bytes: float = float(_installed_model_sizes[model_name_var])
		var req_gib: float = size_bytes / 1073741824.0
		if (req_gib * 1.15) > avail_ram_gib:
			unavailable_models[model_name] = {
				"required_gib": req_gib,
				"available_gib": avail_ram_gib,
				"reason": "Insufficient system RAM"
			}


## Callback for `/api/tags` response; populates installed models and memory warnings.
func _on_tags_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	unavailable_models.clear()
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_daemon_connected = false
		_installed_models.clear()
		_installed_model_sizes.clear()
		_readiness_state = ReadinessState.OFFLINE
		Events.ollama_status_changed.emit(false, Loc.t("err_ollama_daemon_unreachable"))
		Events.ollama_readiness_changed.emit(_readiness_state, "")
		var empty_models: Array[String] = []
		Events.models_loaded.emit(empty_models)
		Events.model_availability_updated.emit(unavailable_models)
		return

	var body_text: String = body.get_string_from_utf8()
	var json_res: Variant = JSON.parse_string(body_text)
	var model_names: Array[String] = []
	_installed_model_sizes.clear()

	if json_res is Dictionary:
		var root_dict: Dictionary = json_res
		var models_var: Variant = root_dict.get("models")
		if models_var is Array:
			var models_arr: Array = models_var
			for item: Variant in models_arr:
				if item is Dictionary:
					var model_dict: Dictionary = item
					var name_var: Variant = model_dict.get("name")
					if name_var != null:
						var model_name: String = str(name_var)
						model_names.append(model_name)
						var size_var: Variant = model_dict.get("size")
						if size_var != null:
							_installed_model_sizes[model_name] = float(size_var)

	_daemon_connected = true
	_installed_models = model_names.duplicate()
	if (
		DataStore.provider == "ollama"
		and not _installed_models.is_empty()
		and not is_model_installed(DataStore.ollama_model)
	):
		var fallback_model: String = select_fallback_model(
			_installed_models, get_hardware_tier()
		)
		if not fallback_model.is_empty():
			DataStore.ollama_model = fallback_model
			DataStore.save_settings()
			Events.provider_changed.emit(DataStore.provider, DataStore.ollama_model)

	_readiness_state = get_readiness_state()
	Events.ollama_status_changed.emit(true, "")
	Events.ollama_readiness_changed.emit(_readiness_state, DataStore.ollama_model)
	if _available_ram_gib_cache > 0.0:
		_evaluate_model_availability(_available_ram_gib_cache)
		Events.models_loaded.emit(model_names)
		Events.model_availability_updated.emit(unavailable_models)
	else:
		Events.models_loaded.emit(model_names)
		Events.model_availability_updated.emit(unavailable_models)
		probe_hardware_async()


## Callback for preload response, parsing insufficient memory errors.
func _on_preload_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if response_code == 200:
		print("OllamaClient: Model preloaded ", _active_model)
		return

	var response_text: String = body.get_string_from_utf8()
	if response_code == 500 or result != HTTPRequest.RESULT_SUCCESS:
		var error_msg: String = response_text
		var json_res: Variant = JSON.parse_string(response_text)
		if json_res is Dictionary:
			var error_dict: Dictionary = json_res
			var err_val: Variant = error_dict.get("error")
			if err_val != null:
				error_msg = str(err_val)

		var req_gib: float = 0.0
		var avail_gib: float = -1.0
		var reg_match: RegExMatch = _memory_regex.search(error_msg)
		if reg_match != null:
			req_gib = float(reg_match.get_string(1))
			avail_gib = float(reg_match.get_string(2))
		elif _available_ram_gib_cache > 0.0:
			avail_gib = _available_ram_gib_cache
		elif not _hardware_probed and not _hardware_probe_in_flight:
			probe_hardware_async()

		unavailable_models[_active_model] = {
			"required_gib": req_gib,
			"available_gib": avail_gib,
			"reason": error_msg
		}
		Events.model_availability_updated.emit(unavailable_models)
		Events.memory_error_occurred.emit(error_msg, req_gib, avail_gib)
