## Headless benchmark and regression test for streaming text accumulation across clients and tabs.
extends SceneTree

const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")
const Utf8LineBufferCls = preload("res://scripts/ai/utf8_line_buffer.gd")
const ReasoningStreamFilterCls = preload("res://scripts/ai/reasoning_stream_filter.gd")

const SMALL_TOKEN_COUNT: int = 4000
const LARGE_TOKEN_COUNT: int = 8192
const TOKEN_PIECE: String = "word "
## Upper bound on (T_8192 / T_4000) ratio to confirm linear O(N) scaling (quadratic is ~4.2x+).
const MAX_LINEAR_RATIO: float = 3.5

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== StreamTextBuffer & Utf8LineBuffer Benchmark and Regression Test ===")
	_test_stream_text_buffer_unit()
	_test_utf8_line_buffer_regressions()
	_bench_and_verify_utf8_line_buffer()
	_bench_and_verify_reasoning_stream_filter_thinking()
	_bench_and_verify_strip_think_blocks()
	_bench_and_verify_ollama_client()
	_bench_and_verify_ollama_interleaved()
	_bench_and_verify_openai_client()
	_bench_and_verify_gemini_client()
	_bench_and_verify_gemini_interleaved()
	_bench_and_verify_claude_client()
	_bench_and_verify_beat_studio_tab()
	_bench_and_verify_beat_studio_recap()
	_bench_and_verify_screenplay_tab()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _check_linear_scaling(label: String, ms_small: float, ms_large: float) -> void:
	var denom: float = maxf(ms_small, 0.25)
	var ratio: float = ms_large / denom
	print(
		"[BENCH] %s: %d=%.2f ms, %d=%.2f ms (ratio=%.2fx)"
		% [label, SMALL_TOKEN_COUNT, ms_small, LARGE_TOKEN_COUNT, ms_large, ratio]
	)
	_check(
		ratio < MAX_LINEAR_RATIO,
		"%s scales linearly from %d to %d (%.2fx < %.1fx)"
		% [label, SMALL_TOKEN_COUNT, LARGE_TOKEN_COUNT, ratio, MAX_LINEAR_RATIO]
	)


func _test_stream_text_buffer_unit() -> void:
	var buf: StreamTextBufferCls = StreamTextBufferCls.new()
	_check(
		buf.is_empty() and buf.length() == 0 and buf.to_text() == "",
		"StreamTextBuffer starts empty"
	)
	buf.append("")
	_check(buf.is_empty() and buf.length() == 0, "StreamTextBuffer ignores empty append")
	buf.append("Hello ")
	buf.append("мир! 🎬")
	_check(
		not buf.is_empty() and buf.length() == 12,
		"StreamTextBuffer tracks O(1) emptiness and length"
	)
	var first_read: String = buf.to_text()
	var second_read: String = buf.to_text()
	_check(
		first_read == "Hello мир! 🎬" and second_read == first_read,
		"StreamTextBuffer.to_text() joins and caches"
	)
	buf.append(" OK")
	_check(
		buf.to_text() == "Hello мир! 🎬 OK",
		"StreamTextBuffer appends cleanly after cached to_text()"
	)
	var taken: String = buf.take_text()
	_check(
		taken == "Hello мир! 🎬 OK" and buf.is_empty() and buf.to_text() == "",
		"StreamTextBuffer.take_text() returns text and clears"
	)
	buf.set_text("Reset value")
	_check(
		not buf.is_empty() and buf.to_text() == "Reset value",
		"StreamTextBuffer.set_text() replaces content"
	)
	buf.set_text("")
	_check(buf.is_empty() and buf.length() == 0, "StreamTextBuffer.set_text('') clears buffer")


func _test_utf8_line_buffer_regressions() -> void:
	var buf: Utf8LineBufferCls = Utf8LineBufferCls.new()
	var split_cr_chunk1: PackedByteArray = "alpha\r".to_utf8_buffer()
	var split_cr_chunk2: PackedByteArray = "\nbeta\r\n\ngamma 🎬".to_utf8_buffer()
	var out1: PackedStringArray = buf.push_chunk(split_cr_chunk1)
	var out2: PackedStringArray = buf.push_chunk(split_cr_chunk2)
	var out3: PackedStringArray = buf.flush()
	_check(
		out1.is_empty()
		and out2.size() == 3
		and out2[0] == "alpha"
		and out2[1] == "beta"
		and out2[2] == ""
		and out3.size() == 1
		and out3[0] == "gamma 🎬",
		"Utf8LineBuffer handles split CRLF, empty lines, and UTF-8 EOF flush"
	)

	var utf8_line: String = "Привет, мир! 🎬🔥"
	var raw_utf8: PackedByteArray = (utf8_line + "\r\n").to_utf8_buffer()
	var collected: PackedStringArray = PackedStringArray()
	for i: int in range(raw_utf8.size()):
		collected.append_array(buf.push_chunk(raw_utf8.slice(i, i + 1)))
	_check(
		collected.size() == 1 and collected[0] == utf8_line,
		"Utf8LineBuffer preserves multi-byte UTF-8 across 1-byte chunks"
	)


func _bench_utf8_once(count: int) -> Dictionary:
	var parts: PackedStringArray = PackedStringArray()
	parts.resize(count)
	for i: int in range(count):
		parts[i] = "line_%d_payload_abcdef\r\n" % i
	var raw: PackedByteArray = "".join(parts).to_utf8_buffer()
	var buf: Utf8LineBufferCls = Utf8LineBufferCls.new()
	var t0: int = Time.get_ticks_usec()
	var lines: PackedStringArray = buf.push_chunk(raw)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var match_ok: bool = (
		lines.size() == count
		and lines[0] == "line_0_payload_abcdef"
		and lines[count - 1] == "line_%d_payload_abcdef" % (count - 1)
	)
	return {"ms": ms, "ok": match_ok}


func _bench_and_verify_utf8_line_buffer() -> void:
	var r_small: Dictionary = _bench_utf8_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_utf8_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"Utf8LineBuffer output matches at 4000 and 8192 lines"
	)
	_check_linear_scaling("Utf8LineBuffer", float(r_small["ms"]), float(r_large["ms"]))


func _bench_ollama_once(count: int) -> Dictionary:
	var gd: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
	var client: Node = gd.new()
	root.add_child(client)
	var lines: PackedStringArray = PackedStringArray()
	lines.resize(count)
	for i: int in range(count):
		lines[i] = "{\"message\":{\"content\":\"%s\"},\"done\":false}" % TOKEN_PIECE
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	var t0: int = Time.get_ticks_usec()
	client.call(&"_process_chat_lines", lines)
	var acc: String = str(client.get(&"_accumulated_response"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var expected: String = TOKEN_PIECE.repeat(count)
	var ok: bool = acc == expected
	client.set(&"_accumulated_response", "")
	var cleared_ok: bool = str(client.get(&"_accumulated_response")).is_empty()
	root.remove_child(client)
	client.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_ollama_client() -> void:
	var r_small: Dictionary = _bench_ollama_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_ollama_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"OllamaClient output & get/set contract match at 4000 and 8192 tokens"
	)
	_check_linear_scaling("OllamaClient", float(r_small["ms"]), float(r_large["ms"]))


func _bench_openai_once(count: int) -> Dictionary:
	var gd: GDScript = ResourceLoader.load("res://scripts/ai/openai_client.gd")
	var client: Node = gd.new()
	root.add_child(client)
	var payload: Dictionary = {"choices": [{"delta": {"content": TOKEN_PIECE}}]}
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	var t0: int = Time.get_ticks_usec()
	for i: int in range(count):
		client.call(&"_handle_sse_payload", payload)
	var acc: String = str(client.get(&"_accumulated_response"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var ok: bool = acc == TOKEN_PIECE.repeat(count)
	client.set(&"_accumulated_response", "")
	var cleared_ok: bool = str(client.get(&"_accumulated_response")).is_empty()
	root.remove_child(client)
	client.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_openai_client() -> void:
	var r_small: Dictionary = _bench_openai_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_openai_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"OpenAIClient output & get/set contract match at 4000 and 8192 tokens"
	)
	_check_linear_scaling("OpenAIClient", float(r_small["ms"]), float(r_large["ms"]))


func _bench_gemini_once(count: int) -> Dictionary:
	var gd: GDScript = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var client: Node = gd.new()
	root.add_child(client)
	var lines: PackedStringArray = PackedStringArray()
	lines.resize(count)
	for i: int in range(count):
		lines[i] = "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"%s\"}]}}]}" % TOKEN_PIECE
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	var t0: int = Time.get_ticks_usec()
	client.call(&"_process_sse_lines", lines)
	var acc: String = str(client.get(&"_accumulated_response"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var ok: bool = acc == TOKEN_PIECE.repeat(count)
	client.set(&"_accumulated_response", "")
	var cleared_ok: bool = str(client.get(&"_accumulated_response")).is_empty()
	root.remove_child(client)
	client.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_gemini_client() -> void:
	var r_small: Dictionary = _bench_gemini_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_gemini_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"GeminiClient output & get/set contract match at 4000 and 8192 tokens"
	)
	_check_linear_scaling("GeminiClient", float(r_small["ms"]), float(r_large["ms"]))


func _bench_claude_once(count: int) -> Dictionary:
	var gd: GDScript = ResourceLoader.load("res://scripts/ai/claude_client.gd")
	var client: Node = gd.new()
	root.add_child(client)
	var evt: Dictionary = {
		"type": "content_block_delta",
		"delta": {"type": "text_delta", "text": TOKEN_PIECE}
	}
	client.set(&"_is_streaming", true)
	client.set(&"_accumulated_response", "")
	var t0: int = Time.get_ticks_usec()
	for i: int in range(count):
		client.call(&"_handle_sse_event", evt)
	var acc: String = str(client.get(&"_accumulated_response"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var ok: bool = acc == TOKEN_PIECE.repeat(count)
	client.set(&"_accumulated_response", "")
	var cleared_ok: bool = str(client.get(&"_accumulated_response")).is_empty()
	root.remove_child(client)
	client.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_claude_client() -> void:
	var r_small: Dictionary = _bench_claude_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_claude_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"ClaudeClient output & get/set contract match at 4000 and 8192 tokens"
	)
	_check_linear_scaling("ClaudeClient", float(r_small["ms"]), float(r_large["ms"]))


func _bench_beat_studio_once(count: int) -> Dictionary:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Node = packed.instantiate()
	root.add_child(tab)
	var story_out: TextEdit = tab.find_child("StoryOutput", true, false) as TextEdit
	var flush_timer: Timer = tab.get(&"_ai_flush_timer") as Timer
	if story_out != null:
		story_out.text = ""
	tab.set(&"_owns_ai_stream", true)
	tab.set(&"_ai_stream_mode", "story")
	tab.set(&"_story_text", "")
	tab.set(&"_ai_pending_tokens", "")
	var t0: int = Time.get_ticks_usec()
	for i: int in range(count):
		tab.call(&"_on_token_received", TOKEN_PIECE)
	var batched_before_flush: bool = (
		story_out != null
		and story_out.text.is_empty()
		and flush_timer != null
		and not flush_timer.is_stopped()
	)
	tab.call(&"_flush_pending_ai_tokens")
	var full: String = str(tab.get(&"_story_text"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var expected: String = TOKEN_PIECE.repeat(count)
	var ok: bool = (
		batched_before_flush
		and full == expected
		and story_out != null
		and story_out.text == expected
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
		and flush_timer != null
		and flush_timer.is_stopped()
	)
	tab.set(&"_story_text", "")
	var cleared_ok: bool = str(tab.get(&"_story_text")).is_empty()
	root.remove_child(tab)
	tab.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_beat_studio_tab() -> void:
	var r_small: Dictionary = _bench_beat_studio_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_beat_studio_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"BeatStudioTab story batching & get/set contract match at 4000 and 8192 tokens"
	)
	_check_linear_scaling("BeatStudioTab(story)", float(r_small["ms"]), float(r_large["ms"]))


func _bench_beat_studio_recap_once(count: int) -> Dictionary:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Node = packed.instantiate()
	root.add_child(tab)
	var cont_ui: Dictionary = tab.get(&"_continuity_ui") as Dictionary
	var recap_edit: TextEdit = cont_ui.get("recap_edit") as TextEdit
	var flush_timer: Timer = tab.get(&"_ai_flush_timer") as Timer
	var ch: Dictionary = tab.call(&"_get_active_chapter")
	var ch_id: String = str(ch.get("id", ""))
	if recap_edit != null:
		recap_edit.text = ""
	tab.set(&"_owns_ai_stream", true)
	tab.set(&"_ai_stream_mode", "recap")
	tab.set(&"_recap_stream_chapter_id", ch_id)
	tab.set(&"_recap_stream_buffer", "")
	tab.set(&"_ai_pending_tokens", "")
	var t0: int = Time.get_ticks_usec()
	for i: int in range(count):
		tab.call(&"_on_token_received", TOKEN_PIECE)
	var batched_before_flush: bool = (
		recap_edit != null
		and recap_edit.text.is_empty()
		and flush_timer != null
		and not flush_timer.is_stopped()
	)
	tab.call(&"_flush_pending_ai_tokens")
	var full: String = str(tab.get(&"_recap_stream_buffer"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var expected: String = TOKEN_PIECE.repeat(count)
	var ok: bool = (
		batched_before_flush
		and full == expected
		and recap_edit != null
		and recap_edit.text == expected
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
		and flush_timer != null
		and flush_timer.is_stopped()
	)
	tab.set(&"_recap_stream_buffer", "")
	var cleared_ok: bool = str(tab.get(&"_recap_stream_buffer")).is_empty()
	root.remove_child(tab)
	tab.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_beat_studio_recap() -> void:
	var r_small: Dictionary = _bench_beat_studio_recap_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_beat_studio_recap_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"BeatStudioTab recap batching & get/set contract match at 4000 and 8192 tokens"
	)
	_check_linear_scaling("BeatStudioTab(recap)", float(r_small["ms"]), float(r_large["ms"]))


func _bench_screenplay_once(count: int) -> Dictionary:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/screenplay_tab.tscn")
	var tab: Node = packed.instantiate()
	root.add_child(tab)
	tab.set(&"_ai_draft_active", true)
	tab.set(&"_ai_draft_buffer", "")
	tab.set(&"_ai_pending_tokens", "")
	var t0: int = Time.get_ticks_usec()
	for i: int in range(count):
		tab.call(&"_on_token_received", TOKEN_PIECE)
	var draft_full: String = str(tab.get(&"_ai_draft_buffer"))
	var pending_full: String = str(tab.get(&"_ai_pending_tokens"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var expected: String = TOKEN_PIECE.repeat(count)
	var ok: bool = draft_full == expected and pending_full == expected
	tab.set(&"_ai_draft_buffer", "")
	tab.set(&"_ai_pending_tokens", "")
	var cleared_ok: bool = (
		str(tab.get(&"_ai_draft_buffer")).is_empty()
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
	)
	root.remove_child(tab)
	tab.free()
	return {"ms": ms, "ok": ok and cleared_ok}


func _bench_and_verify_screenplay_tab() -> void:
	var r_small: Dictionary = _bench_screenplay_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_screenplay_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"ScreenplayTab output & get/set contract match at 4000 and 8192 batches"
	)
	_check_linear_scaling("ScreenplayTab", float(r_small["ms"]), float(r_large["ms"]))


func _bench_reasoning_thinking_once(count: int) -> Dictionary:
	var piece: String = (
		"Analyzing the suspect timeline and cross-referencing dossier notes "
		+ "across all witness statements before drafting visible prose. "
	).repeat(2)
	var flt: ReasoningStreamFilterCls = ReasoningStreamFilterCls.new()
	var think_signals: Array[int] = [0]
	flt.thinking_started.connect(func() -> void: think_signals[0] += 1)
	var t0: int = Time.get_ticks_usec()
	var out: String = flt.push("<think>")
	for i: int in range(count):
		out += flt.push(piece)
	out += flt.push("</think>\n\nVisible prose.")
	out += flt.flush(true)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var closed_ok: bool = out == "Visible prose." and think_signals[0] == 1

	var unclosed_out: String = flt.push("<think>")
	for i: int in range(32):
		unclosed_out += flt.push(TOKEN_PIECE)
	unclosed_out += flt.push("</thi")
	unclosed_out += flt.flush(true)
	var unclosed_ok: bool = unclosed_out == TOKEN_PIECE.repeat(32) + "</thi"
	return {"ms": ms, "ok": closed_ok and unclosed_ok}


func _bench_and_verify_reasoning_stream_filter_thinking() -> void:
	var r_small: Dictionary = _bench_reasoning_thinking_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_reasoning_thinking_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"ReasoningStreamFilter thinking stream & unclosed flush match at 4000 and 8192 chunks"
	)
	_check_linear_scaling(
		"ReasoningStreamFilter.push(think)",
		float(r_small["ms"]),
		float(r_large["ms"])
	)


func _bench_strip_think_blocks_once(count: int) -> Dictionary:
	var piece: String = (
		"Visible narrative paragraph segment carried cleanly across inline "
		+ "reasoning block boundaries without redundant copies. "
	)
	var segs: PackedStringArray = PackedStringArray()
	segs.resize(count + 1)
	segs[0] = "  <think>lead</think>\n\n"
	for i: int in range(count):
		segs[i + 1] = piece + "<think>t</think>"
	var raw: String = "".join(segs)
	var t0: int = Time.get_ticks_usec()
	var cleaned: String = ReasoningStreamFilterCls.strip_think_blocks(raw)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var ok: bool = cleaned == piece.repeat(count)
	var edge_ok: bool = (
		ReasoningStreamFilterCls.strip_think_blocks("  Hi <think>x</think> there") == "  Hi  there"
		and ReasoningStreamFilterCls.strip_think_blocks("  </think>\nDone") == "Done"
		and ReasoningStreamFilterCls.strip_think_blocks("  <think>\nOpen") == "Open"
	)
	return {"ms": ms, "ok": ok and edge_ok}


func _bench_and_verify_strip_think_blocks() -> void:
	var r_small: Dictionary = _bench_strip_think_blocks_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_strip_think_blocks_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"ReasoningStreamFilter.strip_think_blocks matches at 4000 and 8192 blocks"
	)
	_check_linear_scaling(
		"ReasoningStreamFilter.strip_think_blocks",
		float(r_small["ms"]),
		float(r_large["ms"])
	)


func _bench_gemini_interleaved_once(count: int) -> Dictionary:
	var piece: String = (
		"Visible dialogue line streamed alongside intermittent reasoning parts "
		+ "to verify constant-time buffer emptiness checks. "
	).repeat(2)
	var gd: GDScript = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var client: Node = gd.new()
	root.add_child(client)
	var lines: PackedStringArray = PackedStringArray()
	lines.resize(count)
	lines[0] = "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"%s\"}]}}]}" % piece
	for i: int in range(1, count):
		lines[i] = (
			"data: {\"candidates\":[{\"content\":{\"parts\":["
			+ "{\"text\":\"plan\",\"thought\":true},"
			+ "{\"text\":\"%s\"}"
			+ "]}}]}"
		) % piece
	var events: Node = root.get_node_or_null("Events")
	var think_signals: Array[int] = [0]
	var on_think: Callable = func(_model: String) -> void: think_signals[0] += 1
	if events != null:
		events.connect(&"thinking_started", on_think)
	client.set(&"_is_streaming", true)
	client.set(&"_thinking_notified", false)
	client.set(&"_accumulated_response", "")
	var t0: int = Time.get_ticks_usec()
	client.call(&"_process_sse_lines", lines)
	var buf_var: Variant = client.get(&"_accumulated_response_buf")
	var no_midstream_join: bool = (
		buf_var is RefCounted
		and ((buf_var as RefCounted).get(&"_chunks") as PackedStringArray).size() == count
	)
	var acc: String = str(client.get(&"_accumulated_response"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if events != null and events.is_connected(&"thinking_started", on_think):
		events.disconnect(&"thinking_started", on_think)
	var ok: bool = acc == piece.repeat(count) and think_signals[0] == 0 and no_midstream_join
	client.set(&"_accumulated_response", "")
	root.remove_child(client)
	client.free()
	return {"ms": ms, "ok": ok}


func _bench_and_verify_gemini_interleaved() -> void:
	var r_small: Dictionary = _bench_gemini_interleaved_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_gemini_interleaved_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"GeminiClient interleaved visible+thought output matches at 4000 and 8192 chunks"
	)
	_check_linear_scaling(
		"GeminiClient(interleaved)",
		float(r_small["ms"]),
		float(r_large["ms"])
	)


func _bench_ollama_interleaved_once(count: int) -> Dictionary:
	var piece: String = (
		"Visible narrative chunk streamed alongside Ollama thinking deltas "
		+ "to verify constant-time buffer emptiness checks. "
	).repeat(2)
	var gd: GDScript = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
	var client: Node = gd.new()
	root.add_child(client)
	var lines: PackedStringArray = PackedStringArray()
	lines.resize(count)
	lines[0] = "{\"message\":{\"content\":\"%s\"},\"done\":false}" % piece
	for i: int in range(1, count):
		lines[i] = "{\"message\":{\"thinking\":\"plan\",\"content\":\"%s\"},\"done\":false}" % piece
	var events: Node = root.get_node_or_null("Events")
	var think_signals: Array[int] = [0]
	var on_think: Callable = func(_model: String) -> void: think_signals[0] += 1
	if events != null:
		events.connect(&"thinking_started", on_think)
	client.set(&"_is_streaming", true)
	client.set(&"_thinking_notified", false)
	client.set(&"_accumulated_response", "")
	var t0: int = Time.get_ticks_usec()
	client.call(&"_process_chat_lines", lines)
	var buf_var: Variant = client.get(&"_accumulated_response_buf")
	var no_midstream_join: bool = (
		buf_var is RefCounted
		and ((buf_var as RefCounted).get(&"_chunks") as PackedStringArray).size() == count
	)
	var acc: String = str(client.get(&"_accumulated_response"))
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if events != null and events.is_connected(&"thinking_started", on_think):
		events.disconnect(&"thinking_started", on_think)
	var ok: bool = acc == piece.repeat(count) and think_signals[0] == 0 and no_midstream_join
	client.set(&"_accumulated_response", "")
	root.remove_child(client)
	client.free()
	return {"ms": ms, "ok": ok}


func _bench_and_verify_ollama_interleaved() -> void:
	var r_small: Dictionary = _bench_ollama_interleaved_once(SMALL_TOKEN_COUNT)
	var r_large: Dictionary = _bench_ollama_interleaved_once(LARGE_TOKEN_COUNT)
	_check(
		bool(r_small["ok"]) and bool(r_large["ok"]),
		"OllamaClient interleaved visible+thinking output matches at 4000 and 8192 chunks"
	)
	_check_linear_scaling(
		"OllamaClient(interleaved)",
		float(r_small["ms"]),
		float(r_large["ms"])
	)
