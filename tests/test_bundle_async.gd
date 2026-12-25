## Headless runner for synchronous and asynchronous `.kgb.zip` bundle checks.
extends SceneTree

var _passes: int = 0
var _failures: int = 0
var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_suite()
	return false


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _run_suite() -> void:
	var ds: Node = root.get_node_or_null("DataStore")
	_check(ds != null, "DataStore autoload present")
	if ds == null:
		quit(1)
		return
	var bundle_checks_res: Resource = ResourceLoader.load("res://tests/smoke_bundle_checks.gd")
	var bundle_checks: GDScript = bundle_checks_res as GDScript
	_check(bundle_checks != null, "Loaded smoke_bundle_checks.gd")
	if bundle_checks == null:
		quit(1)
		return
	bundle_checks.call(&"_test_bundles_import_and_structured_exports", ds, _check)
	await bundle_checks.call(&"run_async_checks", self, ds, _check)
	print("=== Bundle Async Suite: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
