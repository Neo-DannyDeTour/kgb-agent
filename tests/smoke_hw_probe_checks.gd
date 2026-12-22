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
			not gpu_cache.is_empty() and gpu_cache.has("name") and gpu_cache.has("backend"),
			"OllamaClient._gpu_info_cache populated by async probe"
		)
		var tier: int = int(ollama.call(&"get_hardware_tier"))
		check_fn.call(
			tier >= 1 and tier <= 3,
			"OllamaClient.get_hardware_tier() cached valid tier (%d)" % tier
		)
		if OS.get_name() == "Linux":
			var total_ram: float = float(ollama.call(&"get_system_total_ram_gib"))
			var avail_ram: float = float(ollama.call(&"get_system_available_ram_gib"))
			check_fn.call(
				total_ram > 0.0 and avail_ram > 0.0,
				"Linux async probe populated RAM caches (%.1f / %.1f GiB)" % [avail_ram, total_ram]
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
