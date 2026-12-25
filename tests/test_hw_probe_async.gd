## Dedicated headless regression suite for unified cross-platform async hardware probing.
extends SceneTree

## Timeout in seconds for asynchronous worker completion phases.
const ASYNC_TIMEOUT_SEC: float = 15.0

## Current async verification phase.
enum Phase {
	INIT,
	WAIT_TAGS_ASYNC_PROBE,
	WAIT_TAB_PROBE,
	WAIT_REFRESH_PROBE,
	DONE
}

var _phase: Phase = Phase.INIT
var _elapsed: float = 0.0
var _passes: int = 0
var _failures: int = 0
var _main_thread_id: int = 0
var _ai_backend: Node = null
var _events: Node = null
var _hw_checks_cls: GDScript = null
var _tags_client: Node = null
var _tags_avail_updates: Array[Dictionary] = []
var _hw_tab: Control = null


func _initialize() -> void:
	_events = root.get_node_or_null("Events")
	_ai_backend = root.get_node_or_null("AIBackend")
	_hw_checks_cls = ResourceLoader.load("res://tests/smoke_hw_probe_checks.gd") as GDScript
	_main_thread_id = OS.get_thread_caller_id()


func _process(delta: float) -> bool:
	if _phase == Phase.DONE:
		return true

	if _phase == Phase.INIT:
		print("=== Unified Async Hardware Probe Regression Suite ===")
		_check(_events != null and _ai_backend != null, "Autoloads Events and AIBackend present")
		_check(_hw_checks_cls != null, "smoke_hw_probe_checks.gd loaded")
		if _events == null or _ai_backend == null or _hw_checks_cls == null:
			_finish_and_quit()
			return true
		_hw_checks_cls.call(&"test_ai_settings_hidden_startup", root, _ai_backend, _check)
		_hw_checks_cls.call(&"test_non_blocking_hardware_probe_regressions", root, _check)
		_start_tags_async_probe_test()
		return false

	_elapsed += delta
	if _elapsed > ASYNC_TIMEOUT_SEC:
		_fail("Async phase %d timed out after %.1fs" % [int(_phase), ASYNC_TIMEOUT_SEC])
		_finish_and_quit()
		return true
	return false


func _finalize() -> void:
	if _tags_client != null and is_instance_valid(_tags_client):
		if _tags_client.is_connected(&"hardware_info_ready", _on_tags_client_hw_ready):
			_tags_client.disconnect(&"hardware_info_ready", _on_tags_client_hw_ready)
		_tags_client.free()
		_tags_client = null
	if _events != null and _events.is_connected(
		&"model_availability_updated", _on_tags_avail_updated
	):
		_events.disconnect(&"model_availability_updated", _on_tags_avail_updated)
	if _hw_checks_cls != null and _ai_backend != null:
		_hw_checks_cls.call(
			&"cleanup_hardware_probe_tab", _ai_backend, _hw_tab, _on_tab_hw_ready
		)
	if _ai_backend != null:
		var ollama_var: Variant = _ai_backend.get(&"ollama")
		if ollama_var is Node:
			var ollama_node: Node = ollama_var
			if ollama_node.is_connected(&"hardware_info_ready", _on_refresh_hw_ready):
				ollama_node.disconnect(&"hardware_info_ready", _on_refresh_hw_ready)
	_hw_tab = null


## Tests 200 OK `/api/tags` with empty cache starts async probe and populates unavailable_models.
func _start_tags_async_probe_test() -> void:
	_phase = Phase.WAIT_TAGS_ASYNC_PROBE
	_elapsed = 0.0
	_tags_avail_updates.clear()
	var ollama_script: GDScript = ResourceLoader.load(
		"res://scripts/ai/ollama_client.gd"
	) as GDScript
	_tags_client = ollama_script.new()
	root.add_child(_tags_client)
	_events.connect(&"model_availability_updated", _on_tags_avail_updated)
	_tags_client.connect(&"hardware_info_ready", _on_tags_client_hw_ready)

	var body_ok: PackedByteArray = JSON.stringify({
		"models": [
			{"name": "tiny:1b", "size": 536870912},
			{"name": "oversized:405b", "size": 549755813888}
		]
	}).to_utf8_buffer()
	var t0: int = Time.get_ticks_usec()
	_tags_client.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		200,
		PackedStringArray(),
		body_ok
	)
	var elapsed_usec: int = Time.get_ticks_usec() - t0
	_check(
		elapsed_usec < 2000,
		"200 OK _on_tags_request_completed (empty cache) completed in %d usec (< 2 ms)"
		% elapsed_usec
	)
	_check(
		float(_tags_client.get(&"_available_ram_gib_cache")) < 0.0
		and bool(_tags_client.call(&"is_hardware_probe_in_flight")),
		"200 OK _on_tags_request_completed with empty cache starts async probe without blocking"
	)


func _on_tags_avail_updated(unavail: Dictionary) -> void:
	if _phase == Phase.WAIT_TAGS_ASYNC_PROBE:
		_tags_avail_updates.append(unavail.duplicate(true))


func _on_tags_client_hw_ready(snapshot: Dictionary) -> void:
	if _phase != Phase.WAIT_TAGS_ASYNC_PROBE:
		return
	_check(
		OS.get_thread_caller_id() == _main_thread_id,
		"Tags-triggered hardware_info_ready emitted on main thread"
	)
	var unavail: Dictionary = _tags_client.get(&"unavailable_models") as Dictionary
	var has_oversized: bool = unavail.has("oversized:405b") and not unavail.has("tiny:1b")
	_check(
		has_oversized and not _tags_avail_updates.is_empty()
		and _tags_avail_updates[_tags_avail_updates.size() - 1].has("oversized:405b"),
		"Async hardware_info_ready re-evaluates unavailable_models and emits availability update"
	)
	var gpu_d: Dictionary = snapshot.get("gpu", {}) as Dictionary
	_check(
		gpu_d.has("unified_memory") and float(snapshot.get("available_ram_gib", -1.0)) > 0.0,
		"Tags-triggered snapshot includes available_ram_gib and gpu.unified_memory"
	)

	if _tags_client.is_connected(&"hardware_info_ready", _on_tags_client_hw_ready):
		_tags_client.disconnect(&"hardware_info_ready", _on_tags_client_hw_ready)
	if _events.is_connected(&"model_availability_updated", _on_tags_avail_updated):
		_events.disconnect(&"model_availability_updated", _on_tags_avail_updated)
	root.remove_child(_tags_client)
	_tags_client.queue_free()
	_tags_client = null
	_start_tab_probe_test()


## Verifies AISettingsTab visibility triggers async probe and updates HardwareLabel.
func _start_tab_probe_test() -> void:
	_phase = Phase.WAIT_TAB_PROBE
	_elapsed = 0.0
	_hw_tab = _hw_checks_cls.call(
		&"start_hardware_probe_tab", root, _ai_backend, _on_tab_hw_ready
	) as Control


func _on_tab_hw_ready(snapshot: Dictionary) -> void:
	if _phase != Phase.WAIT_TAB_PROBE:
		return
	_hw_checks_cls.call(&"cleanup_hardware_probe_tab", _ai_backend, null, _on_tab_hw_ready)
	_hw_checks_cls.call(
		&"verify_hardware_probe_ready",
		root,
		_ai_backend,
		_hw_tab,
		snapshot,
		_main_thread_id,
		_check
	)
	_hw_tab = null
	_start_refresh_probe_test()


## Verifies AISettingsTab._on_refresh_pressed() calls probe_hardware_async(true).
func _start_refresh_probe_test() -> void:
	_phase = Phase.WAIT_REFRESH_PROBE
	_elapsed = 0.0
	var ollama: Node = _ai_backend.get(&"ollama") as Node
	var packed: PackedScene = ResourceLoader.load(
		"res://scenes/tabs/ai_settings_tab.tscn"
	) as PackedScene
	_hw_tab = packed.instantiate() as Control
	root.add_child(_hw_tab)
	ollama.connect(&"hardware_info_ready", _on_refresh_hw_ready)
	_hw_tab.call(&"_on_refresh_pressed")
	_check(
		bool(ollama.call(&"is_hardware_probe_in_flight")),
		"AISettingsTab._on_refresh_pressed() triggers force_refresh async hardware probe"
	)


func _on_refresh_hw_ready(snapshot: Dictionary) -> void:
	if _phase != Phase.WAIT_REFRESH_PROBE:
		return
	var ollama: Node = _ai_backend.get(&"ollama") as Node
	if ollama.is_connected(&"hardware_info_ready", _on_refresh_hw_ready):
		ollama.disconnect(&"hardware_info_ready", _on_refresh_hw_ready)
	_check(
		OS.get_thread_caller_id() == _main_thread_id
		and float(snapshot.get("available_ram_gib", -1.0)) > 0.0,
		"Manual refresh force_refresh probe completes on main thread with available_ram_gib"
	)
	if _hw_tab != null and is_instance_valid(_hw_tab):
		root.remove_child(_hw_tab)
		_hw_tab.free()
		_hw_tab = null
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
	print("=== Async Hardware Probe Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
