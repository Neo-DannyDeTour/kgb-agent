## Automated regression tests for HttpStreamHelper bounded draining and per-frame coalescing.
extends SceneTree

enum Phase {
	INIT,
	OPENAI_BURST,
	OPENAI_CANCEL,
	OPENAI_CANCEL_SETTLE,
	OPENAI_HTTP_ERROR,
	DONE
}

const BURST_CHUNK_COUNT: int = 40
const PHASE_TIMEOUT_SEC: float = 8.0

var _phase: Phase = Phase.INIT
var _phase_elapsed: float = 0.0
var _phase_frames: int = 0
var _passes: int = 0
var _failures: int = 0

var _events: Node = null
var _server: TCPServer = TCPServer.new()
var _server_port: int = 0
var _peer: StreamPeerTCP = null
var _peer_responded: bool = false
var _peer_request_buf: String = ""

var _openai: Node = null
var _token_emissions: int = 0
var _frame_emissions: int = 0
var _max_emissions_in_frame: int = 0
var _received_text: String = ""
var _signal_order: Array[String] = []
var _metrics_events: Array[Dictionary] = []
var _last_error: String = ""
var _last_finished: String = ""
var _finished_emissions: int = 0
var _cancel_emissions: int = 0
var _tokens_after_cancel: int = 0
var _cancelled: bool = false
var _cancel_settle_frames: int = 0


func _initialize() -> void:
	Engine.max_fps = 60
	_events = root.get_node_or_null("Events")
	_check(_events != null, "Autoload Events present")
	if _events != null:
		_events.connect(&"token_received", _on_token_received)
		_events.connect(&"stream_metrics_updated", _on_stream_metrics_updated)
		_events.connect(&"generation_finished", _on_generation_finished)
		_events.connect(&"generation_cancelled", _on_generation_cancelled)
		_events.connect(&"generation_error", _on_generation_error)
	var openai_script: GDScript = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	_openai = openai_script.new()
	root.add_child(_openai)


func _finalize() -> void:
	_close_peer()
	if _server.is_listening():
		_server.stop()
	if _events == null:
		return
	if _events.is_connected(&"token_received", _on_token_received):
		_events.disconnect(&"token_received", _on_token_received)
	if _events.is_connected(&"stream_metrics_updated", _on_stream_metrics_updated):
		_events.disconnect(&"stream_metrics_updated", _on_stream_metrics_updated)
	if _events.is_connected(&"generation_finished", _on_generation_finished):
		_events.disconnect(&"generation_finished", _on_generation_finished)
	if _events.is_connected(&"generation_cancelled", _on_generation_cancelled):
		_events.disconnect(&"generation_cancelled", _on_generation_cancelled)
	if _events.is_connected(&"generation_error", _on_generation_error):
		_events.disconnect(&"generation_error", _on_generation_error)


func _process(delta: float) -> bool:
	if _phase == Phase.DONE:
		return true

	if _phase == Phase.INIT:
		print("=== HTTP Stream Drain & Coalescing Regression Test ===")
		_test_helper_constants()
		_test_ollama_chat_and_pull_coalescing()
		_test_claude_and_gemini_coalescing()
		_test_all_clients_stop_stream_emits_cancelled()
		if not _start_local_server():
			_finish_and_quit()
			return true
		_start_openai_burst_test()
		return false

	_phase_elapsed += delta
	_phase_frames += 1
	if _frame_emissions > _max_emissions_in_frame:
		_max_emissions_in_frame = _frame_emissions
	_frame_emissions = 0

	_poll_mock_server()

	if _phase == Phase.OPENAI_CANCEL_SETTLE:
		_cancel_settle_frames += 1
		if _cancel_settle_frames >= 4:
			_check(
				not bool(_openai.call(&"is_streaming")),
				"stop_stream leaves client not streaming"
			)
			_check(
				_tokens_after_cancel == 0,
				"stop_stream emits zero trailing tokens (got %d)" % _tokens_after_cancel
			)
			_check(
				_cancel_emissions == 1 and _finished_emissions == 0,
				"Live OpenAI stop_stream emits generation_cancelled once and zero generation_finished"
			)
			_start_openai_error_test()
		return false

	if _phase_elapsed > PHASE_TIMEOUT_SEC:
		_fail("Phase %d timed out after %.1fs" % [int(_phase), PHASE_TIMEOUT_SEC])
		_finish_and_quit()
		return true
	return false


func _test_helper_constants() -> void:
	_check(
		HttpStreamHelper.MAX_FRAME_BUDGET_USEC == 4000,
		"HttpStreamHelper.MAX_FRAME_BUDGET_USEC == 4000"
	)
	_check(
		HttpStreamHelper.MAX_CHUNKS_PER_FRAME == 64,
		"HttpStreamHelper.MAX_CHUNKS_PER_FRAME == 64"
	)
	var before_usec: int = Time.get_ticks_usec()
	var deadline: int = HttpStreamHelper.create_deadline_usec(4000)
	_check(
		deadline >= before_usec + 4000 and deadline <= before_usec + 20000,
		"HttpStreamHelper.create_deadline_usec computes monotonic 4ms deadline"
	)


func _test_ollama_chat_and_pull_coalescing() -> void:
	var ollama_script: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
	var ollama: Node = ollama_script.new()
	root.add_child(ollama)
	_reset_signal_trackers()
	var pull_progress_events: Array[Dictionary] = []
	var pull_finished_events: Array[Dictionary] = []
	var on_pull_prog: Callable = func(model: String, status: String, pct: float) -> void:
		pull_progress_events.append({"model": model, "status": status, "pct": pct})
	var on_pull_done: Callable = func(model: String, ok: bool, err: String) -> void:
		pull_finished_events.append({"model": model, "ok": ok, "err": err})
	_events.connect(&"model_pull_progress", on_pull_prog)
	_events.connect(&"model_pull_finished", on_pull_done)

	ollama.set(&"_is_streaming", true)
	var chunk1: PackedByteArray = (
		"{\"message\":{\"content\":\"Hello \"}}\n"
		+ "{\"message\":{\"content\":\"world\"}}\n"
	).to_utf8_buffer()
	var chunk2: PackedByteArray = (
		"{\"message\":{\"content\":\"!\"}}\n"
		+ "{\"done\":true,\"eval_count\":3,\"eval_duration\":1000000000}\n"
	).to_utf8_buffer()
	var cont1: bool = bool(ollama.call(&"_process_chat_chunk", chunk1))
	var cont2: bool = bool(ollama.call(&"_process_chat_chunk", chunk2))
	ollama.call(&"_flush_frame_tokens")
	_check(cont1 and not cont2, "Ollama chat chunk callback stops immediately on done=true")
	_check(_token_emissions == 1, "Ollama coalesced 3 deltas into 1 token_received emission")
	_check(_received_text == "Hello world!", "Ollama coalesced text matches 'Hello world!'")
	_check(
		_signal_order == ["token", "metrics", "finished"],
		"Ollama signal order is token -> metrics -> finished (got %s)" % str(_signal_order)
	)

	ollama.set(&"_is_pulling", true)
	ollama.set(&"_pull_model_tag", "qwen2.5:7b")
	var pull_chunk1: PackedByteArray = (
		"{\"status\":\"downloading\",\"total\":100,\"completed\":10}\n"
		+ "{\"status\":\"downloading\",\"total\":100,\"completed\":50}\n"
		+ "{\"status\":\"downloading\",\"total\":100,\"completed\":80}\n"
	).to_utf8_buffer()
	var p_cont1: bool = bool(ollama.call(&"_process_pull_chunk", pull_chunk1))
	ollama.call(&"_flush_pull_progress")
	_check(p_cont1, "Ollama pull continues after non-terminal progress chunks")
	_check(
		pull_progress_events.size() == 1 and absf(float(pull_progress_events[0]["pct"]) - 80.0) < 0.1,
		"Ollama pull coalesced 3 updates into 1 emission with latest pct=80"
	)

	var pull_chunk2: PackedByteArray = (
		"{\"status\":\"verifying\"}\n{\"status\":\"success\"}\n"
	).to_utf8_buffer()
	var p_cont2: bool = bool(ollama.call(&"_process_pull_chunk", pull_chunk2))
	_check(not p_cont2, "Ollama pull stops immediately on status=='success'")
	_check(
		pull_progress_events.size() == 2 and str(pull_progress_events[1]["status"]) == "success",
		"Ollama pull emitted final success progress before finishing"
	)
	_check(
		pull_finished_events.size() == 1 and bool(pull_finished_events[0]["ok"]),
		"Ollama pull emitted model_pull_finished(success=true)"
	)

	ollama.set(&"_is_pulling", true)
	ollama.set(&"_pull_model_tag", "qwen2.5:3b")
	var cancel_chunk: PackedByteArray = (
		"{\"status\":\"downloading\",\"total\":100,\"completed\":25}\n"
	).to_utf8_buffer()
	ollama.call(&"_process_pull_chunk", cancel_chunk)
	ollama.call(&"cancel_pull")
	ollama.call(&"_flush_pull_progress")
	_check(
		pull_progress_events.size() == 2,
		"cancel_pull clears buffered progress with no trailing emission"
	)

	_events.disconnect(&"model_pull_progress", on_pull_prog)
	_events.disconnect(&"model_pull_finished", on_pull_done)
	ollama.queue_free()


func _test_claude_and_gemini_coalescing() -> void:
	var claude_script: GDScript = ResourceLoader.load("res://scripts/ai/claude_client.gd")
	var claude: Node = claude_script.new()
	root.add_child(claude)
	_reset_signal_trackers()
	claude.set(&"_is_streaming", true)
	claude.set(&"_stream_start_usec", maxi(1, Time.get_ticks_usec() - 100000))
	var claude_chunk: PackedByteArray = (
		"data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"A\"}}\n"
		+ "data: {\"type\":\"content_block_delta\",\"delta\":{\"type\":\"text_delta\",\"text\":\"B\"}}\n"
		+ "data: {\"type\":\"message_delta\",\"usage\":{\"output_tokens\":2}}\n"
	).to_utf8_buffer()
	var c_cont: bool = bool(claude.call(&"_process_sse_chunk", claude_chunk))
	claude.call(&"_flush_frame_updates")
	_check(c_cont, "Claude SSE chunk processing continues on valid deltas")
	_check(_token_emissions == 1 and _received_text == "AB", "Claude coalesced deltas into 'AB'")
	_check(
		_signal_order == ["token", "metrics"],
		"Claude emits token_received before stream_metrics_updated"
	)
	_check(
		_metrics_events.size() == 1
		and float(_metrics_events[0]["tps"]) > 0.0
		and int(_metrics_events[0]["total"]) == 2,
		"Claude emits single positive tok/s metrics update (got %s)" % str(_metrics_events)
	)
	claude.queue_free()

	var gemini_script: GDScript = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var gemini: Node = gemini_script.new()
	root.add_child(gemini)
	_reset_signal_trackers()
	gemini.set(&"_is_streaming", true)
	gemini.set(&"_stream_start_usec", maxi(1, Time.get_ticks_usec() - 100000))
	var gem_chunk: PackedByteArray = (
		"data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Hi \"}]}}]}\n"
		+ "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"Gemini\"}]}}],"
		+ "\"usageMetadata\":{\"candidatesTokenCount\":5}}\n"
	).to_utf8_buffer()
	var g_cont: bool = bool(gemini.call(&"_process_sse_chunk", gem_chunk))
	gemini.call(&"_flush_frame_updates")
	_check(g_cont, "Gemini SSE chunk processing continues on valid deltas")
	_check(
		_token_emissions == 1 and _received_text == "Hi Gemini",
		"Gemini coalesced deltas into 'Hi Gemini'"
	)
	_check(
		_signal_order == ["token", "metrics"],
		"Gemini emits token_received before stream_metrics_updated"
	)
	_check(
		_metrics_events.size() == 1
		and float(_metrics_events[0]["tps"]) > 0.0
		and int(_metrics_events[0]["total"]) == 5,
		"Gemini emits single positive tok/s metrics update (got %s)" % str(_metrics_events)
	)
	gemini.queue_free()


func _start_local_server() -> bool:
	var err: Error = _server.listen(0, "127.0.0.1")
	_check(err == OK, "Local TCPServer started on 127.0.0.1")
	if err != OK:
		return false
	_server_port = _server.get_local_port()
	return true


func _start_openai_burst_test() -> void:
	_phase = Phase.OPENAI_BURST
	_phase_elapsed = 0.0
	_phase_frames = 0
	_close_peer()
	_reset_signal_trackers()
	_openai.call(
		&"start_chat_stream",
		"custom",
		"http://127.0.0.1:%d/v1" % _server_port,
		"",
		"mock-model",
		"",
		"burst",
		0.0
	)


func _start_openai_cancel_test() -> void:
	_phase = Phase.OPENAI_CANCEL
	_phase_elapsed = 0.0
	_phase_frames = 0
	_cancelled = false
	_tokens_after_cancel = 0
	_cancel_settle_frames = 0
	_close_peer()
	_reset_signal_trackers()
	_openai.call(
		&"start_chat_stream",
		"custom",
		"http://127.0.0.1:%d/v1" % _server_port,
		"",
		"mock-model",
		"",
		"cancel",
		0.0
	)


func _start_openai_error_test() -> void:
	_phase = Phase.OPENAI_HTTP_ERROR
	_phase_elapsed = 0.0
	_phase_frames = 0
	_close_peer()
	_reset_signal_trackers()
	_openai.call(
		&"start_chat_stream",
		"custom",
		"http://127.0.0.1:%d/v1" % _server_port,
		"",
		"mock-model",
		"",
		"error",
		0.0
	)


func _poll_mock_server() -> void:
	if _peer == null and _server.is_connection_available():
		_peer = _server.take_connection()
		_peer.set_no_delay(true)
		_peer_responded = false
		_peer_request_buf = ""
	if _peer == null:
		return
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	var avail: int = _peer.get_available_bytes()
	if avail > 0:
		var got: Array = _peer.get_data(avail)
		if int(got[0]) == OK and got[1] is PackedByteArray:
			var raw: PackedByteArray = got[1]
			_peer_request_buf += raw.get_string_from_utf8()
	if not _peer_responded and _peer_request_buf.contains("\r\n\r\n"):
		_peer_responded = true
		if _phase == Phase.OPENAI_BURST:
			_send_sse_burst(_peer, BURST_CHUNK_COUNT, true)
		elif _phase == Phase.OPENAI_CANCEL:
			_send_sse_burst(_peer, 10, false)
		elif _phase == Phase.OPENAI_HTTP_ERROR:
			_send_http_429(_peer)


func _send_sse_burst(peer: StreamPeerTCP, count: int, finish_stream: bool) -> void:
	var header: String = (
		"HTTP/1.1 200 OK\r\n"
		+ "Content-Type: text/event-stream\r\n"
		+ "Transfer-Encoding: chunked\r\n"
		+ "Connection: keep-alive\r\n\r\n"
	)
	peer.put_data(header.to_utf8_buffer())
	for idx: int in range(count):
		var evt: Dictionary = {"choices": [{"delta": {"content": "w%d " % idx}}]}
		if idx == count - 1 and finish_stream:
			evt["usage"] = {"completion_tokens": count}
		var payload: PackedByteArray = ("data: %s\n\n" % JSON.stringify(evt)).to_utf8_buffer()
		_put_http_chunk(peer, payload)
	if finish_stream:
		_put_http_chunk(peer, "data: [DONE]\n\n".to_utf8_buffer())
		peer.put_data("0\r\n\r\n".to_utf8_buffer())


func _send_http_429(peer: StreamPeerTCP) -> void:
	var body: PackedByteArray = "{\"error\":{\"message\":\"Rate limit exceeded\"}}".to_utf8_buffer()
	var resp: String = (
		"HTTP/1.1 429 Too Many Requests\r\n"
		+ "Content-Type: application/json\r\n"
		+ "Content-Length: %d\r\n" % body.size()
		+ "Connection: close\r\n\r\n"
	)
	peer.put_data(resp.to_utf8_buffer())
	peer.put_data(body)


func _put_http_chunk(peer: StreamPeerTCP, payload: PackedByteArray) -> void:
	var prefix: String = "%x\r\n" % payload.size()
	peer.put_data(prefix.to_utf8_buffer())
	peer.put_data(payload)
	peer.put_data("\r\n".to_utf8_buffer())


func _close_peer() -> void:
	if _peer != null:
		_peer.disconnect_from_host()
		_peer = null
	_peer_responded = false
	_peer_request_buf = ""


func _reset_signal_trackers() -> void:
	_token_emissions = 0
	_frame_emissions = 0
	_max_emissions_in_frame = 0
	_received_text = ""
	_signal_order.clear()
	_metrics_events.clear()
	_last_error = ""
	_last_finished = ""
	_finished_emissions = 0
	_cancel_emissions = 0


func _test_all_clients_stop_stream_emits_cancelled() -> void:
	var client_specs: Array[Array] = [
		["OllamaClient", "res://scripts/ai/ollama_client.gd"],
		["GeminiClient", "res://scripts/ai/gemini_client.gd"],
		["ClaudeClient", "res://scripts/ai/claude_client.gd"],
		["OpenAIClient", "res://scripts/ai/openai_client.gd"]
	]
	for spec: Array in client_specs:
		var label: String = str(spec[0])
		var script_res: GDScript = ResourceLoader.load(str(spec[1])) as GDScript
		var client: Node = script_res.new()
		root.add_child(client)
		_reset_signal_trackers()
		client.set(&"_is_streaming", true)
		var buf_v: Variant = client.get(&"_accumulated_response_buf")
		if buf_v is Object:
			(buf_v as Object).call(&"append", "Partial aborted output")
		client.call(&"stop_stream")
		_check(
			not bool(client.call(&"is_streaming"))
			and _cancel_emissions == 1
			and _finished_emissions == 0
			and _last_error.is_empty(),
			"%s.stop_stream emits generation_cancelled (not generation_finished)" % label
		)
		root.remove_child(client)
		client.free()


func _on_token_received(token: String) -> void:
	if _phase == Phase.OPENAI_CANCEL_SETTLE:
		_tokens_after_cancel += 1
		return
	_token_emissions += 1
	_frame_emissions += 1
	_received_text += token
	_signal_order.append("token")
	if _phase == Phase.OPENAI_CANCEL and not _cancelled:
		_cancelled = true
		_phase = Phase.OPENAI_CANCEL_SETTLE
		_openai.call(&"stop_stream")


func _on_stream_metrics_updated(tps: float, total: int) -> void:
	_signal_order.append("metrics")
	_metrics_events.append({"tps": tps, "total": total})


func _on_generation_cancelled() -> void:
	_cancel_emissions += 1
	_signal_order.append("cancelled")


func _on_generation_finished(full_response: String) -> void:
	_finished_emissions += 1
	_last_finished = full_response
	_signal_order.append("finished")
	if _phase == Phase.OPENAI_BURST:
		if _frame_emissions > _max_emissions_in_frame:
			_max_emissions_in_frame = _frame_emissions
		var expected: String = ""
		for idx: int in range(BURST_CHUNK_COUNT):
			expected += "w%d " % idx
		_check(full_response == expected, "Burst stream reconstructed all 40 chunks accurately")
		_check(
			_phase_frames < 10,
			"40-chunk burst drained in %d frames (< 10; fails on 1-chunk/frame)" % _phase_frames
		)
		_check(
			_max_emissions_in_frame <= 1,
			"token_received fired at most once per frame (max=%d)" % _max_emissions_in_frame
		)
		_check(
			_token_emissions < BURST_CHUNK_COUNT,
			"token_received coalesced 40 chunks into %d emissions" % _token_emissions
		)
		var last_tok: int = _signal_order.rfind("token")
		var first_met: int = _signal_order.find("metrics")
		var first_fin: int = _signal_order.find("finished")
		_check(
			last_tok >= 0 and first_met > last_tok and first_fin > first_met,
			"Signal order preserved: token -> metrics -> finished (%s)" % str(_signal_order)
		)
		_check(
			_metrics_events.size() == 1
			and float(_metrics_events[0]["tps"]) > 0.0
			and int(_metrics_events[0]["total"]) == BURST_CHUNK_COUNT,
			"OpenAI burst emits single positive tok/s metrics update (got %s)"
			% str(_metrics_events)
		)
		_start_openai_cancel_test()


func _on_generation_error(error_message: String) -> void:
	_last_error = error_message
	if _phase == Phase.OPENAI_HTTP_ERROR:
		_check(
			error_message == "Custom API API 429: Rate limit exceeded",
			"HTTP 429 error extracted accurately (got '%s')" % error_message
		)
		_finish_and_quit()
	elif _phase == Phase.OPENAI_BURST or _phase == Phase.OPENAI_CANCEL:
		_fail("Unexpected generation_error in phase %d: %s" % [int(_phase), error_message])
		_finish_and_quit()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_fail(label)


func _fail(label: String) -> void:
	_failures += 1
	printerr("[FAIL] %s" % label)


func _finish_and_quit() -> void:
	_phase = Phase.DONE
	print("=== HTTP Stream Test Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
