## Wave 1C async hardware probe verification helpers.
extends RefCounted

## Verifies hidden AISettingsTab._ready() skips sync nvidia-smi and /proc/meminfo reads.
static func test_ai_settings_hidden_startup(
	root: Node,
	ai_backend: Node,
	check_fn: Callable
) -> void:
	var ollama_var: Variant = ai_backend.get(&"ollama")
	check_fn.call(ollama_var is Node, "AIBackend.ollama node present for hardware probe test")
	if not (ollama_var is Node):
		return
	var ollama: Node = ollama_var
	var packed_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	check_fn.call(packed_res is PackedScene, "ai_settings_tab.tscn loads for hidden startup check")
	if not (packed_res is PackedScene):
		return
	var packed: PackedScene = packed_res
	var tab_node: Node = packed.instantiate()
	check_fn.call(tab_node is Control, "AISettingsTab instantiates as Control")
	if not (tab_node is Control):
		return
	var tab: Control = tab_node
	tab.visible = false
	var t0: int = Time.get_ticks_usec()
	root.add_child(tab)
	var elapsed_usec: int = Time.get_ticks_usec() - t0
	var gpu_cache_v: Variant = ollama.get(&"_gpu_info_cache")
	var gpu_cache: Dictionary = gpu_cache_v if gpu_cache_v is Dictionary else {}
	var total_cache: float = float(ollama.get(&"_total_ram_gib_cache"))
	var avail_cache: float = float(ollama.get(&"_available_ram_gib_cache"))
	var tier_cache: int = int(ollama.get(&"_hardware_tier_cache"))
	var hw_label: Label = tab.get_node_or_null(
		"MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/HardwareLabel"
	) as Label
	check_fn.call(
		not bool(ollama.call(&"has_hardware_info")) and gpu_cache.is_empty(),
		"Hidden AISettingsTab._ready() does not synchronously probe GPU"
	)
	check_fn.call(
		total_cache < 0.0 and avail_cache < 0.0 and tier_cache < 0,
		"Hidden AISettingsTab._ready() does not synchronously read /proc/meminfo"
	)
	check_fn.call(
		not bool(ollama.call(&"is_hardware_probe_in_flight")),
		"Hidden AISettingsTab._ready() does not start background hardware probe"
	)
	check_fn.call(
		hw_label != null and hw_label.text == "Probing hardware...",
		"Hidden AISettingsTab shows lightweight placeholder before first visibility"
	)
	check_fn.call(
		elapsed_usec >= 0,
		"Hidden AISettingsTab._ready() completed in %d usec (%.2f ms)" % [
			elapsed_usec,
			float(elapsed_usec) / 1000.0
		]
	)
	root.remove_child(tab)
	tab.free()


## Mounts a hidden AISettingsTab, connects `on_ready`, then shows the tab to trigger async probing.
static func start_hardware_probe_tab(
	root: Node,
	ai_backend: Node,
	on_ready: Callable
) -> Control:
	var ollama_var: Variant = ai_backend.get(&"ollama")
	if not (ollama_var is Node):
		return null
	var ollama: Node = ollama_var
	var packed_res: Resource = ResourceLoader.load("res://scenes/tabs/ai_settings_tab.tscn")
	if packed_res is PackedScene:
		var packed: PackedScene = packed_res
		var inst: Node = packed.instantiate()
		if inst is Control:
			var tab: Control = inst
			tab.visible = false
			root.add_child(tab)
			ollama.connect(&"hardware_info_ready", on_ready)
			tab.visible = true
			return tab
	ollama.connect(&"hardware_info_ready", on_ready)
	ollama.call(&"probe_hardware_async")
	return null


## Verifies async hardware probe snapshot, main-thread delivery, caches, and UI label update.
static func verify_hardware_probe_ready(
	root: Node,
	ai_backend: Node,
	hw_tab: Control,
	snapshot: Dictionary,
	main_thread_id: int,
	check_fn: Callable
) -> void:
	var ollama_var: Variant = ai_backend.get(&"ollama")
	if ollama_var is Node:
		var ollama: Node = ollama_var
		check_fn.call(
			OS.get_thread_caller_id() == main_thread_id,
			"hardware_info_ready emitted on main thread"
		)
		check_fn.call(
			bool(ollama.call(&"has_hardware_info")),
			"OllamaClient.has_hardware_info() is true after async probe"
		)
		var gpu_cache_v: Variant = ollama.get(&"_gpu_info_cache")
		var gpu_cache: Dictionary = gpu_cache_v if gpu_cache_v is Dictionary else {}
		check_fn.call(
			not gpu_cache.is_empty() and gpu_cache.has("name") and gpu_cache.has("backend")
			and gpu_cache.has("unified_memory"),
			"OllamaClient._gpu_info_cache populated by async probe with unified_memory"
		)
		var tier: int = int(ollama.call(&"get_hardware_tier"))
		check_fn.call(
			tier >= 1 and tier <= 3,
			"OllamaClient.get_hardware_tier() cached valid tier (%d)" % tier
		)
		var total_ram: float = float(ollama.call(&"get_system_total_ram_gib"))
		var avail_ram: float = float(ollama.call(&"get_system_available_ram_gib"))
		check_fn.call(
			total_ram > 0.0 and avail_ram > 0.0,
			"Async probe populated RAM caches on %s (%.1f / %.1f GiB)" % [
				OS.get_name(), avail_ram, total_ram
			]
		)
	check_fn.call(
		snapshot.has("os_name") and snapshot.has("gpu") and snapshot.has("tier"),
		"hardware_info_ready snapshot contains os_name, gpu, and tier"
	)
	if hw_tab != null and is_instance_valid(hw_tab):
		var hw_label: Label = hw_tab.get_node_or_null(
			"MainScroll/MainVBox/SplitRow/OllamaPanel/OllamaVBox/HardwareLabel"
		) as Label
		check_fn.call(
			hw_label != null and hw_label.text != "Probing hardware...",
			"AISettingsTab HardwareLabel updated after hardware_info_ready"
		)
		root.remove_child(hw_tab)
		hw_tab.free()


## Verifies non-blocking callbacks, empty-cache defaults, and cross-platform worker routing.
static func test_non_blocking_hardware_probe_regressions(
	root: Node,
	check_fn: Callable
) -> void:
	var ollama_script: GDScript = ResourceLoader.load(
		"res://scripts/ai/ollama_client.gd"
	) as GDScript
	var probe_script: GDScript = ResourceLoader.load(
		"res://scripts/ai/hardware_probe.gd"
	) as GDScript
	check_fn.call(
		ollama_script != null and probe_script != null,
		"OllamaClient and HardwareProbe scripts load for regression checks"
	)
	if ollama_script == null or probe_script == null:
		return

	# 1. Offline /api/tags must not probe hardware or populate RAM cache.
	var c_offline: Node = ollama_script.new()
	root.add_child(c_offline)
	var t0: int = Time.get_ticks_usec()
	c_offline.call(
		&"_on_tags_request_completed",
		HTTPRequest.RESULT_CANT_CONNECT,
		0,
		PackedStringArray(),
		PackedByteArray()
	)
	var offline_usec: int = Time.get_ticks_usec() - t0
	check_fn.call(
		float(c_offline.get(&"_available_ram_gib_cache")) < 0.0
		and not bool(c_offline.get(&"_hardware_probed"))
		and not bool(c_offline.call(&"is_hardware_probe_in_flight")),
		"Offline _on_tags_request_completed leaves RAM cache empty and starts no probe"
	)
	check_fn.call(
		offline_usec < 2000,
		"Offline _on_tags_request_completed completed in %d usec (< 2 ms)" % offline_usec
	)
	root.remove_child(c_offline)
	c_offline.free()

	# 2. Preload OOM error parses regex first without probing or populating RAM cache.
	var c_oom: Node = ollama_script.new()
	root.add_child(c_oom)
	c_oom.set(&"_active_model", "huge:70b")
	var oom_body: PackedByteArray = JSON.stringify({
		"error": "model requires more system memory (48.5 GiB) than is available (12.3 GiB)"
	}).to_utf8_buffer()
	var t1: int = Time.get_ticks_usec()
	c_oom.call(
		&"_on_preload_request_completed",
		HTTPRequest.RESULT_SUCCESS,
		500,
		PackedStringArray(),
		oom_body
	)
	var oom_usec: int = Time.get_ticks_usec() - t1
	var oom_info: Dictionary = c_oom.call(&"get_model_memory_info", "huge:70b") as Dictionary
	check_fn.call(
		absf(float(oom_info.get("required_gib", 0.0)) - 48.5) < 0.01
		and absf(float(oom_info.get("available_gib", -1.0)) - 12.3) < 0.01
		and float(c_oom.get(&"_available_ram_gib_cache")) < 0.0
		and not bool(c_oom.get(&"_hardware_probed"))
		and not bool(c_oom.call(&"is_hardware_probe_in_flight")),
		"_on_preload_request_completed parses OOM regex without probing or populating RAM cache"
	)
	check_fn.call(
		oom_usec < 2000,
		"OOM _on_preload_request_completed completed in %d usec (< 2 ms)" % oom_usec
	)
	root.remove_child(c_oom)
	c_oom.free()

	# 3. Empty-cache getters return safe defaults without sync probing and kick off async probe.
	var c_getters: Node = ollama_script.new()
	root.add_child(c_getters)
	var avail_empty: float = float(c_getters.call(&"get_system_available_ram_gib"))
	var gpu_empty: Dictionary = c_getters.call(&"get_gpu_info") as Dictionary
	check_fn.call(
		avail_empty < 0.0
		and gpu_empty.is_empty()
		and float(c_getters.get(&"_available_ram_gib_cache")) < 0.0
		and bool(c_getters.call(&"is_hardware_probe_in_flight")),
		"Empty-cache get_system_available_ram_gib/get_gpu_info return defaults and start async"
	)
	root.remove_child(c_getters)
	c_getters.free()

	# 4. Cross-platform worker routing through HardwareProbe includes unified_memory.
	var c_worker: Node = ollama_script.new()
	root.add_child(c_worker)
	var mac_snap: Dictionary = c_worker.call(
		&"_run_hardware_probe_worker",
		"macOS",
		{"available": 8589934592},
		36.0,
		"Apple M3 Pro"
	) as Dictionary
	var mac_gpu: Dictionary = mac_snap.get("gpu", {}) as Dictionary
	var win_snap: Dictionary = c_worker.call(
		&"_run_hardware_probe_worker",
		"Windows",
		{"available": 6442450944},
		16.0,
		"TestWinAdapter"
	) as Dictionary
	var win_gpu: Dictionary = win_snap.get("gpu", {}) as Dictionary
	var lin_snap: Dictionary = c_worker.call(
		&"_run_hardware_probe_worker",
		"Linux",
		{"available": 4294967296},
		16.0,
		"TestLinuxAdapter"
	) as Dictionary
	var lin_gpu: Dictionary = lin_snap.get("gpu", {}) as Dictionary
	check_fn.call(
		absf(float(mac_snap.get("available_ram_gib", -1.0)) - 8.0) < 0.01
		and bool(mac_gpu.get("unified_memory", false))
		and str(mac_gpu.get("backend", "")) == "metal"
		and absf(float(mac_gpu.get("vram_gib", -1.0)) - 36.0) < 0.01,
		"_run_hardware_probe_worker routes macOS via HardwareProbe with unified_memory"
	)
	check_fn.call(
		absf(float(win_snap.get("available_ram_gib", -1.0)) - 6.0) < 0.01
		and win_gpu.has("unified_memory")
		and absf(float(lin_snap.get("available_ram_gib", -1.0)) - 4.0) < 0.01
		and lin_gpu.has("unified_memory"),
		"_run_hardware_probe_worker routes Windows and Linux via HardwareProbe with unified_memory"
	)
	var direct_mac_gpu: Dictionary = probe_script.call(
		&"get_gpu_info", 36.0, "macOS", "Apple M3 Max"
	) as Dictionary
	check_fn.call(
		str(direct_mac_gpu.get("name", "")) == "Apple M3 Max"
		and bool(direct_mac_gpu.get("unified_memory", false)),
		"HardwareProbe.get_gpu_info respects caller-supplied adapter_name"
	)
	root.remove_child(c_worker)
	c_worker.free()


## Disconnects hardware_info_ready and frees any leftover probe tab during SceneTree finalize.
static func cleanup_hardware_probe_tab(
	ai_backend: Node,
	hw_tab: Control,
	on_ready: Callable
) -> void:
	if hw_tab != null and is_instance_valid(hw_tab):
		hw_tab.queue_free()
	if ai_backend == null:
		return
	var ollama_var: Variant = ai_backend.get(&"ollama")
	if ollama_var is Node:
		var ollama_node: Node = ollama_var
		if ollama_node.is_connected(&"hardware_info_ready", on_ready):
			ollama_node.disconnect(&"hardware_info_ready", on_ready)
