## Wave 1C UTF-8 stream, Ollama HTTP error, and atomic JSON checks.
extends RefCounted

const Utf8LineBufferCls = preload("res://scripts/ai/utf8_line_buffer.gd")
const AtomicJsonWriterCls = preload("res://scripts/data/atomic_json_writer.gd")


static func run_all(root: Node, data_store: Node, check_fn: Callable) -> void:
	_test_utf8_line_buffer(check_fn)
	_test_ollama_error_and_empty_stream(root, check_fn)
	_test_atomic_json_write_recovery(data_store, check_fn)


## Verifies incremental UTF-8 buffering across split 2-byte Cyrillic and 4-byte emoji chunks.
static func _test_utf8_line_buffer(check_fn: Callable) -> void:
	var buf: Utf8LineBufferCls = Utf8LineBufferCls.new()
	var payload_line: String = "{\"text\":\"Привет, мир! 🎬🔥\"}"
	var raw_bytes: PackedByteArray = (payload_line + "\r\n").to_utf8_buffer()
	var collected: PackedStringArray = PackedStringArray()
	for i: int in range(raw_bytes.size()):
		var piece: PackedByteArray = raw_bytes.slice(i, i + 1)
		collected.append_array(buf.push_chunk(piece))

	var parsed_ok: bool = false
	if collected.size() == 1 and collected[0] == payload_line:
		var parsed: Variant = JSON.parse_string(collected[0])
		if parsed is Dictionary:
			var parsed_dict: Dictionary = parsed
			parsed_ok = str(parsed_dict.get("text", "")) == "Привет, мир! 🎬🔥"
	check_fn.call(
		parsed_ok,
		"Utf8LineBuffer preserves 2-byte Cyrillic and 4-byte emoji across 1-byte chunks"
	)

	var tail_json: String = "{\"error\":\"модель не найдена 🚫\"}"
	var tail_bytes: PackedByteArray = tail_json.to_utf8_buffer()
	var split_at: int = 13
	var before_eof: PackedStringArray = buf.push_chunk(tail_bytes.slice(0, split_at))
	before_eof.append_array(buf.push_chunk(tail_bytes.slice(split_at)))
	var flushed: PackedStringArray = buf.flush()
	var flush_ok: bool = before_eof.is_empty() and flushed.size() == 1 and flushed[0] == tail_json
	check_fn.call(flush_ok, "Utf8LineBuffer.flush() emits trailing non-newline UTF-8 JSON line")


## Verifies OllamaClient HTTP 404 handling, empty-body termination, and split UTF-8 chat chunks.
static func _test_ollama_error_and_empty_stream(root: Node, check_fn: Callable) -> void:
	var events: Node = root.get_node_or_null("Events")
	if events == null:
		check_fn.call(false, "Events autoload present for Ollama offline tests")
		return

	var ollama_res: Resource = ResourceLoader.load("res://scripts/ai/ollama_client.gd")
	if not (ollama_res is GDScript):
		check_fn.call(false, "OllamaClient script loads via ResourceLoader")
		return
	var ollama_gd: GDScript = ollama_res
	var client_var: Variant = ollama_gd.new()
	if not (client_var is Node):
		check_fn.call(false, "OllamaClient instantiates as Node")
		return
	var client: Node = client_var
	root.add_child(client)
	var state: Dictionary = {"errors": [], "tokens": [], "finished": []}
	var on_error: Callable = func(msg: String) -> void:
		(state["errors"] as Array).append(msg)
	var on_token: Callable = func(tok: String) -> void:
		(state["tokens"] as Array).append(tok)
	var on_finished: Callable = func(full_text: String) -> void:
		(state["finished"] as Array).append(full_text)

	events.connect(&"generation_error", on_error)
	events.connect(&"token_received", on_token)
	events.connect(&"generation_finished", on_finished)

	client.set(&"_is_streaming", true)
	client.set(&"_stream_phase", 2)
	var err_json: PackedByteArray = "{\"error\":\"model 'missing' not found\"}".to_utf8_buffer()
	client.call(&"_ingest_chat_chunk", err_json.slice(0, 12), 404)
	client.call(&"_ingest_chat_chunk", err_json.slice(12), 404)
	client.call(&"_handle_chat_stream_closed", "Ollama stream closed with empty response")
	var errs_404: Array = state["errors"] as Array
	var ok_404: bool = (
		not bool(client.call(&"is_streaming"))
		and errs_404.size() == 1
		and str(errs_404[0]).contains("404")
		and str(errs_404[0]).contains("model 'missing' not found")
	)
	check_fn.call(ok_404, "OllamaClient terminates and emits error on HTTP 404 response")

	errs_404.clear()
	client.set(&"_is_streaming", true)
	client.set(&"_stream_phase", 2)
	client.set(&"_accumulated_response", "")
	client.call(&"_handle_chat_stream_closed", "Ollama stream closed with empty response")
	var ok_empty: bool = (
		not bool(client.call(&"is_streaming"))
		and errs_404.size() == 1
		and str(errs_404[0]).contains("empty response")
	)
	check_fn.call(ok_empty, "OllamaClient resets _is_streaming and emits error on empty body")

	var tokens_arr: Array = state["tokens"] as Array
	var fin_arr: Array = state["finished"] as Array
	tokens_arr.clear()
	fin_arr.clear()
	client.set(&"_is_streaming", true)
	client.set(&"_stream_phase", 2)
	client.set(&"_accumulated_response", "")
	var ndjson: PackedByteArray = (
		"{\"message\":{\"content\":\"Привет 🎬\"},\"done\":true}"
	).to_utf8_buffer()
	client.call(&"_ingest_chat_chunk", ndjson.slice(0, 23), 200)
	client.call(&"_ingest_chat_chunk", ndjson.slice(23), 200)
	client.call(&"_handle_chat_stream_closed", "Ollama stream closed with empty response")
	var ok_utf8_chat: bool = (
		not bool(client.call(&"is_streaming"))
		and tokens_arr.size() == 1
		and str(tokens_arr[0]) == "Привет 🎬"
		and fin_arr.size() == 1
		and str(fin_arr[0]) == "Привет 🎬"
	)
	check_fn.call(ok_utf8_chat, "OllamaClient flushes split UTF-8 NDJSON chat line at EOF")

	events.disconnect(&"generation_error", on_error)
	events.disconnect(&"token_received", on_token)
	events.disconnect(&"generation_finished", on_finished)
	root.remove_child(client)
	client.free()


## Verifies atomic JSON write replaces cleanly and preserves prior valid JSON on write failure.
static func _test_atomic_json_write_recovery(data_store: Node, check_fn: Callable) -> void:
	var tmp_dir: String = "user://__smoke_atomic_tmp"
	var abs_dir: String = ProjectSettings.globalize_path(tmp_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var target_path: String = tmp_dir + "/project.json"
	var tmp_path: String = target_path + ".tmp"
	var abs_target: String = ProjectSettings.globalize_path(target_path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)

	var v1_data: Dictionary = {"version": 1, "title": "Исходный 🎬"}
	var err1: Error = AtomicJsonWriterCls.write_json(target_path, v1_data)
	var parsed1: Variant = JSON.parse_string(FileAccess.get_file_as_string(target_path))
	var ok_v1: bool = (
		err1 == OK
		and not FileAccess.file_exists(tmp_path)
		and parsed1 is Dictionary
		and str((parsed1 as Dictionary).get("title", "")) == "Исходный 🎬"
	)
	check_fn.call(ok_v1, "AtomicJsonWriter writes valid UTF-8 JSON with no leftover .tmp")

	var v2_data: Dictionary = {"version": 2, "title": "Updated"}
	var err2: Error = int(data_store.call(&"_write_json_file", target_path, v2_data)) as Error
	var parsed2: Variant = JSON.parse_string(FileAccess.get_file_as_string(target_path))
	var ok_v2: bool = (
		err2 == OK
		and not FileAccess.file_exists(tmp_path)
		and parsed2 is Dictionary
		and int((parsed2 as Dictionary).get("version", 0)) == 2
	)
	check_fn.call(ok_v2, "DataStore._write_json_file atomically replaces existing JSON file")

	DirAccess.make_dir_recursive_absolute(abs_tmp)
	var err3: Error = AtomicJsonWriterCls.write_json(target_path, {"version": 3, "title": "Bad"})
	var parsed3: Variant = JSON.parse_string(FileAccess.get_file_as_string(target_path))
	var ok_recover: bool = (
		err3 != OK
		and parsed3 is Dictionary
		and int((parsed3 as Dictionary).get("version", 0)) == 2
		and str((parsed3 as Dictionary).get("title", "")) == "Updated"
	)
	check_fn.call(
		ok_recover,
		"AtomicJsonWriter preserves previous valid JSON when temp write fails"
	)

	DirAccess.remove_absolute(abs_tmp)
	if FileAccess.file_exists(abs_target):
		DirAccess.remove_absolute(abs_target)
	DirAccess.remove_absolute(abs_dir)
