## Headless regression test verifying GeminiClient sends API keys via x-goog-api-key header.
extends SceneTree

## Test API key sentinel value that must never appear in request URLs.
const TEST_API_KEY: String = "AIzaSyTestSecretKey1234567890"

## Number of passed assertions.
var _passes: int = 0

## Number of failed assertions.
var _failures: int = 0

## Flag ensuring tests execute once after autoloads initialize.
var _ran: bool = false


## Runs all GeminiClient header and secret-cleanup assertions on first process frame.
func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true

	_test_request_urls_and_headers()
	_test_sse_poll_connecting_headers()
	_test_finish_stream_clears_api_key()
	_test_source_has_no_query_key()

	print(
		"GeminiClient header tests complete: %d passed, %d failed" % [_passes, _failures]
	)
	quit(0 if _failures == 0 else 1)
	return true


## Verifies all four Gemini endpoints omit `key=` from URLs, URI-encode models, and set headers.
func _test_request_urls_and_headers() -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var gem_gd: GDScript = gem_res as GDScript
	_check(gem_gd != null, "Loaded gemini_client.gd script")
	if gem_gd == null:
		return
	var client: Node = gem_gd.new()
	var host_str: String = str(gem_gd.get_script_constant_map().get("HOST", ""))

	var stream_uri: String = str(client.call(&"_build_stream_uri", "gemini-4-neon"))
	_check(
		stream_uri == "/v1beta/models/gemini-4-neon:streamGenerateContent?alt=sse",
		"streamGenerateContent URI omits key query param"
	)
	_check(not stream_uri.contains("key="), "streamGenerateContent URI has no key=")

	var encoded_stream_uri: String = str(client.call(&"_build_stream_uri", "gemini-4/neon?bad=1"))
	_check(
		encoded_stream_uri.contains("gemini-4%2Fneon%3Fbad%3D1"),
		"streamGenerateContent URI encodes model segment"
	)

	var gen_url: String = str(client.call(&"_build_generate_url", "gemini-4-neon"))
	var expected_gen_url: String = (
		"https://%s/v1beta/models/gemini-4-neon:generateContent" % host_str
	)
	_check(
		gen_url == expected_gen_url,
		"generateContent URL omits key query param"
	)
	_check(not gen_url.contains("key="), "generateContent URL has no key=")

	var encoded_gen_url: String = str(client.call(&"_build_generate_url", "gemini-4/neon?bad=1"))
	_check(
		encoded_gen_url.contains("gemini-4%2Fneon%3Fbad%3D1"),
		"generateContent URL encodes model segment"
	)

	var test_url: String = str(client.call(&"_build_test_url", "gemini-4-neon"))
	_check(
		test_url == "https://generativelanguage.googleapis.com/v1beta/models/gemini-4-neon",
		"test_connection URL omits key query param"
	)
	_check(not test_url.contains("key="), "test_connection URL has no key=")

	var encoded_test_url: String = str(client.call(&"_build_test_url", "gemini-4/neon?bad=1"))
	_check(
		encoded_test_url.contains("gemini-4%2Fneon%3Fbad%3D1"),
		"test_connection URL encodes model segment"
	)

	var models_url: String = str(client.call(&"_build_models_url"))
	_check(
		models_url == "https://generativelanguage.googleapis.com/v1beta/models?pageSize=100",
		"fetch_models URL omits key query param"
	)
	_check(not models_url.contains("key="), "fetch_models URL has no key=")

	var post_var: Variant = client.call(&"_build_auth_headers", TEST_API_KEY, true)
	var post_headers: PackedStringArray = (
		post_var if post_var is PackedStringArray else PackedStringArray()
	)
	_check(
		post_headers.has("Content-Type: application/json"),
		"POST headers include Content-Type: application/json"
	)
	_check(
		post_headers.has("x-goog-api-key: " + TEST_API_KEY),
		"POST headers include x-goog-api-key"
	)

	var get_var: Variant = client.call(&"_build_auth_headers", TEST_API_KEY, false)
	var get_headers: PackedStringArray = (
		get_var if get_var is PackedStringArray else PackedStringArray()
	)
	_check(
		get_headers.size() == 1 and get_headers[0] == "x-goog-api-key: " + TEST_API_KEY,
		"GET headers contain only x-goog-api-key"
	)

	client.free()


## Verifies `_poll_connecting` sends `x-goog-api-key` + JSON headers over SSE and guards empty keys.
func _test_sse_poll_connecting_headers() -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var gem_gd: GDScript = gem_res as GDScript
	if gem_gd == null:
		return

	var server: TCPServer = TCPServer.new()
	var listen_err: Error = server.listen(0, "127.0.0.1")
	_check(listen_err == OK, "Loopback TCPServer started for SSE header test")
	if listen_err != OK:
		return
	var port: int = server.get_local_port()

	_test_sse_poll_connecting_valid_key(gem_gd, server, port)
	_test_sse_poll_connecting_empty_key(gem_gd, server, port)
	server.stop()


## Verifies `_poll_connecting(STATUS_CONNECTED)` dispatches expected headers without `?key=`.
func _test_sse_poll_connecting_valid_key(
	gem_gd: GDScript,
	server: TCPServer,
	port: int
) -> void:
	var client: Node = gem_gd.new()
	var http_var: Variant = client.get(&"_http_client")
	var http_client: HTTPClient = http_var as HTTPClient
	var peer: StreamPeerTCP = _connect_loopback_peer(server, http_client, port)
	_check(peer != null, "GeminiClient._http_client connected to loopback server")
	if peer == null:
		client.free()
		return

	var uri: String = str(client.call(&"_build_stream_uri", "gemini-2.5-flash"))
	client.set(&"_active_api_key", TEST_API_KEY)
	client.set(&"_pending_uri", uri)
	client.set(&"_pending_body", "{\"contents\":[]}")
	client.set(&"_is_streaming", true)
	client.set(&"_stream_phase", 1)

	var dispatched: bool = bool(client.call(&"_poll_connecting", HTTPClient.STATUS_CONNECTED))
	_check(dispatched, "_poll_connecting dispatches SSE POST when API key is set")

	var raw_req: String = _read_loopback_request(http_client, peer)
	_check(
		raw_req.contains("POST /v1beta/models/gemini-2.5-flash:streamGenerateContent?alt=sse"),
		"SSE raw HTTP request targets streamGenerateContent?alt=sse"
	)
	_check(
		raw_req.contains("x-goog-api-key: " + TEST_API_KEY),
		"SSE raw HTTP request includes x-goog-api-key header"
	)
	_check(
		raw_req.contains("Content-Type: application/json"),
		"SSE raw HTTP request includes Content-Type: application/json header"
	)
	_check(
		not raw_req.contains("key="),
		"SSE raw HTTP request omits key= query parameter"
	)

	peer.disconnect_from_host()
	http_client.close()
	client.free()


## Verifies `_poll_connecting(STATUS_CONNECTED)` fails cleanly when `_active_api_key` is empty.
func _test_sse_poll_connecting_empty_key(
	gem_gd: GDScript,
	server: TCPServer,
	port: int
) -> void:
	var client: Node = gem_gd.new()
	var http_var: Variant = client.get(&"_http_client")
	var http_client: HTTPClient = http_var as HTTPClient
	var peer: StreamPeerTCP = _connect_loopback_peer(server, http_client, port)
	_check(peer != null, "Loopback server accepted connection for empty-key guard test")
	if peer == null:
		client.free()
		return

	var captured_errors: Array[String] = []
	var on_gen_error: Callable = func(err_msg: String) -> void:
		captured_errors.append(err_msg)
	var events: Node = root.get_node_or_null("Events")
	if events != null:
		events.connect(&"generation_error", on_gen_error)

	client.set(&"_active_api_key", "")
	client.set(&"_pending_uri", str(client.call(&"_build_stream_uri", "gemini-2.5-flash")))
	client.set(&"_pending_body", "{\"contents\":[]}")
	client.set(&"_is_streaming", true)
	client.set(&"_stream_phase", 1)

	var dispatched: bool = bool(client.call(&"_poll_connecting", HTTPClient.STATUS_CONNECTED))
	_check(not dispatched, "_poll_connecting refuses dispatch when _active_api_key is empty")
	_check(not bool(client.call(&"is_streaming")), "Empty-key guard ends streaming state")
	_check(
		captured_errors.size() == 1 and not captured_errors[0].is_empty(),
		"Empty-key guard emits generation_error with missing-key message"
	)

	peer.poll()
	var peer_bytes: int = 0
	if peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		peer_bytes = peer.get_available_bytes()
	_check(peer_bytes == 0, "Empty-key guard sends zero bytes to peer")
	_check(
		http_client.get_status() == HTTPClient.STATUS_DISCONNECTED,
		"Empty-key guard closes HTTPClient"
	)

	if events != null and events.is_connected(&"generation_error", on_gen_error):
		events.disconnect(&"generation_error", on_gen_error)
	peer.disconnect_from_host()
	http_client.close()
	client.free()


## Connects an HTTPClient to a local TCPServer and returns the accepted peer or null on timeout.
func _connect_loopback_peer(
	server: TCPServer,
	http_client: HTTPClient,
	port: int
) -> StreamPeerTCP:
	if http_client == null:
		return null
	if http_client.connect_to_host("127.0.0.1", port) != OK:
		return null
	var peer: StreamPeerTCP = null
	var deadline_msec: int = Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline_msec:
		http_client.poll()
		if peer == null and server.is_connection_available():
			peer = server.take_connection()
		if peer != null:
			peer.poll()
			if (
				http_client.get_status() == HTTPClient.STATUS_CONNECTED
				and peer.get_status() == StreamPeerTCP.STATUS_CONNECTED
			):
				return peer
		OS.delay_msec(5)
	if peer != null:
		peer.disconnect_from_host()
	return null


## Reads the raw HTTP request headers from a connected loopback peer within a short deadline.
func _read_loopback_request(http_client: HTTPClient, peer: StreamPeerTCP) -> String:
	var raw_req: String = ""
	var deadline_msec: int = Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < deadline_msec:
		http_client.poll()
		peer.poll()
		var avail: int = peer.get_available_bytes()
		if avail > 0:
			var got: Array = peer.get_data(avail)
			if int(got[0]) == OK and got[1] is PackedByteArray:
				var chunk: PackedByteArray = got[1]
				raw_req += chunk.get_string_from_utf8()
				if raw_req.contains("\r\n\r\n"):
					break
		OS.delay_msec(5)
	return raw_req


## Verifies `_finish_stream` clears `_active_api_key` on both success and error completion.
func _test_finish_stream_clears_api_key() -> void:
	var gem_res: Resource = ResourceLoader.load("res://scripts/ai/gemini_client.gd")
	var gem_gd: GDScript = gem_res as GDScript
	if gem_gd == null:
		return
	var client: Node = gem_gd.new()

	client.set(&"_active_api_key", TEST_API_KEY)
	client.set(&"_pending_uri", str(client.call(&"_build_stream_uri", "gemini-4-neon")))
	client.set(&"_pending_body", "{}")
	client.set(&"_is_streaming", true)
	client.call(&"_finish_stream", false, "")
	_check(str(client.get(&"_active_api_key")).is_empty(), "_finish_stream(false) clears key")
	_check(str(client.get(&"_pending_uri")).is_empty(), "_finish_stream(false) clears uri")
	_check(str(client.get(&"_pending_body")).is_empty(), "_finish_stream(false) clears body")
	_check(not bool(client.call(&"is_streaming")), "_finish_stream(false) clears _is_streaming")

	client.set(&"_active_api_key", TEST_API_KEY)
	client.set(&"_pending_uri", str(client.call(&"_build_stream_uri", "gemini-4-neon")))
	client.set(&"_pending_body", "{}")
	client.set(&"_is_streaming", true)
	client.call(&"_finish_stream", true, "simulated error")
	_check(str(client.get(&"_active_api_key")).is_empty(), "_finish_stream(true) clears key")

	client.free()


## Verifies `scripts/ai/gemini_client.gd` source contains no `?key=` or `&key=` query params.
func _test_source_has_no_query_key() -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/ai/gemini_client.gd")
	_check(not src.is_empty(), "Loaded scripts/ai/gemini_client.gd source")
	_check(not src.contains("?key="), "gemini_client.gd source has no ?key= query param")
	_check(not src.contains("&key="), "gemini_client.gd source has no &key= query param")
	_check(src.contains("x-goog-api-key: "), "gemini_client.gd source defines x-goog-api-key header")


## Records assertion result and prints failure details.
func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures += 1
		printerr("FAIL: ", label)
