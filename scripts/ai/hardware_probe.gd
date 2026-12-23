## Cross-platform RAM and GPU VRAM/unified memory detection helpers for Linux, macOS, and Windows.
class_name HardwareProbe
extends RefCounted

## Bytes per GiB constant.
const BYTES_PER_GIB: float = 1073741824.0

## KiB per GiB constant.
const KIB_PER_GIB: float = 1048576.0


## Queries available RAM in GiB across Linux, macOS, and Windows.
static func get_available_ram_gib(os_name: String = "", mem_info: Dictionary = {}) -> float:
	var target_os: String = OS.get_name() if os_name.is_empty() else os_name
	var resolved_mem_info: Dictionary = OS.get_memory_info() if mem_info.is_empty() else mem_info
	return get_available_ram_gib_from_snapshot(target_os, resolved_mem_info)


## Worker-safe available RAM query using main-thread-captured `os_name` and `mem_info`.
static func get_available_ram_gib_from_snapshot(os_name: String, mem_info: Dictionary) -> float:
	var avail_var: Variant = mem_info.get("available")
	if avail_var != null and float(avail_var) > 0.0:
		return float(avail_var) / BYTES_PER_GIB
	if os_name != "macOS":
		var free_var: Variant = mem_info.get("free")
		if free_var != null and float(free_var) > 0.0:
			return float(free_var) / BYTES_PER_GIB
	match os_name:
		"Linux":
			return read_proc_meminfo_gib("MemAvailable:")
		"Windows":
			return _probe_windows_available_ram_gib()
		"macOS":
			return _probe_macos_available_ram_gib()
		_:
			return -1.0


## Queries GPU adapter name, VRAM/unified memory GiB, backend, and unified_memory flag.
static func get_gpu_info(
	total_ram_gib: float = -1.0,
	os_name: String = "",
	adapter_name: String = ""
) -> Dictionary:
	var target_os: String = OS.get_name() if os_name.is_empty() else os_name
	var gpu_name: String = (
		RenderingServer.get_video_adapter_name() if adapter_name.is_empty() else adapter_name
	)
	return get_gpu_info_from_snapshot(total_ram_gib, target_os, gpu_name)


## Worker-safe cross-platform GPU query using main-thread-captured `os_name` and `adapter_name`.
static func get_gpu_info_from_snapshot(
	total_ram_gib: float,
	os_name: String,
	adapter_name: String
) -> Dictionary:
	var info: Dictionary = {
		"name": adapter_name,
		"vram_gib": -1.0,
		"backend": "cpu",
		"unified_memory": false
	}
	match os_name:
		"Linux":
			_probe_linux_gpu(info)
		"Windows":
			_probe_windows_gpu(info)
		"macOS":
			_probe_macos_gpu(info, total_ram_gib)
	if str(info.get("name", "")).strip_edges().is_empty():
		info["name"] = "Unknown / Headless"
	return info


## Reads a memory line in GiB from `/proc/meminfo` on Linux.
static func read_proc_meminfo_gib(prefix: String) -> float:
	var file: FileAccess = FileAccess.open("/proc/meminfo", FileAccess.READ)
	if file == null:
		return -1.0
	var kb_val: float = -1.0
	while not file.eof_reached():
		var line: String = file.get_line()
		if line.begins_with(prefix):
			var parts: PackedStringArray = line.split(" ", false)
			if parts.size() >= 2:
				kb_val = float(parts[1])
			break
	file.close()
	if kb_val > 0.0:
		return kb_val / KIB_PER_GIB
	return -1.0


## Parses `nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits` output.
static func parse_nvidia_smi_output(raw: String) -> Dictionary:
	var clean: String = raw.strip_edges()
	if clean.is_empty():
		return {}
	var line: String = clean.split("\n")[0].strip_edges()
	var parts: PackedStringArray = line.split(",")
	if parts.size() < 2:
		return {}
	var mib_val: float = float(parts[1].strip_edges())
	if mib_val <= 0.0:
		return {}
	return {
		"name": parts[0].strip_edges(),
		"vram_gib": mib_val / 1024.0,
		"backend": "cuda",
		"unified_memory": false
	}


## Parses PowerShell `FreePhysicalMemory` (KiB) string into GiB.
static func parse_windows_free_mem_gib(raw: String) -> float:
	for line: String in raw.strip_edges().split("\n"):
		var clean: String = line.strip_edges()
		if clean.is_valid_float():
			var kib: float = float(clean)
			if kib > 0.0:
				return kib / KIB_PER_GIB
	return -1.0


## Parses PowerShell CSV for `Win32_VideoController` (`Name,AdapterRAM`).
static func parse_windows_gpu_csv(raw: String) -> Dictionary:
	var lines: PackedStringArray = raw.strip_edges().replace("\r\n", "\n").split("\n")
	for i: int in range(lines.size()):
		var line: String = lines[i].strip_edges()
		if line.is_empty() or line.begins_with("#") or line.to_lower().contains("adapterram"):
			continue
		var parts: PackedStringArray = line.split(",")
		if parts.size() < 2:
			continue
		var name_str: String = parts[0].strip_edges().trim_prefix("\"").trim_suffix("\"")
		var ram_str: String = parts[1].strip_edges().trim_prefix("\"").trim_suffix("\"")
		var ram_bytes: float = float(ram_str) if ram_str.is_valid_float() else 0.0
		if ram_bytes <= 0.0:
			continue
		var lower_name: String = name_str.to_lower()
		var backend: String = "vulkan"
		if lower_name.contains("nvidia"):
			backend = "cuda"
		elif lower_name.contains("amd") or lower_name.contains("radeon"):
			backend = "rocm"
		return {
			"name": name_str,
			"vram_gib": ram_bytes / BYTES_PER_GIB,
			"backend": backend,
			"unified_memory": false
		}
	return {}


## Parses macOS `vm_stat` output into available GiB (free + inactive + speculative + purgeable).
static func parse_macos_vm_stat_gib(raw: String) -> float:
	var page_size: float = 4096.0
	var avail_pages: float = 0.0
	var lines: PackedStringArray = raw.replace("\r\n", "\n").split("\n")
	for line: String in lines:
		var clean: String = line.strip_edges()
		if clean.contains("page size of "):
			var idx: int = clean.find("page size of ") + 13
			var rest: String = clean.substr(idx)
			var tokens: PackedStringArray = rest.split(" ", false)
			if not tokens.is_empty() and tokens[0].is_valid_float():
				page_size = float(tokens[0])
		elif (
			clean.begins_with("Pages free:")
			or clean.begins_with("Pages inactive:")
			or clean.begins_with("Pages speculative:")
			or clean.begins_with("Pages purgeable:")
		):
			var colon_idx: int = clean.find(":")
			if colon_idx >= 0:
				var num_str: String = clean.substr(colon_idx + 1).strip_edges().trim_suffix(".")
				if num_str.is_valid_float():
					avail_pages += float(num_str)
	if avail_pages <= 0.0:
		return -1.0
	return (avail_pages * page_size) / BYTES_PER_GIB


## Parses macOS `system_profiler SPDisplaysDataType` output and Apple Silicon unified memory.
static func parse_macos_displays_info(
	raw: String,
	fallback_gpu_name: String,
	total_ram_gib: float
) -> Dictionary:
	var gpu_name: String = fallback_gpu_name
	var vram_gib: float = -1.0
	var unified: bool = false
	for line: String in raw.replace("\r\n", "\n").split("\n"):
		var clean: String = line.strip_edges()
		if clean.begins_with("Chipset Model:"):
			gpu_name = clean.substr(14).strip_edges()
		elif clean.begins_with("VRAM"):
			var colon_idx: int = clean.find(":")
			if colon_idx >= 0:
				var val_str: String = clean.substr(colon_idx + 1).strip_edges()
				var tokens: PackedStringArray = val_str.split(" ", false)
				if tokens.size() >= 2 and tokens[0].is_valid_float():
					var amount: float = float(tokens[0])
					var unit: String = tokens[1].to_upper()
					if unit.begins_with("GB"):
						vram_gib = amount
					elif unit.begins_with("MB"):
						vram_gib = amount / 1024.0
	if gpu_name.to_lower().contains("apple"):
		unified = true
		if vram_gib <= 0.0 and total_ram_gib > 0.0:
			vram_gib = total_ram_gib
	return {
		"name": gpu_name,
		"vram_gib": vram_gib,
		"backend": "metal" if (vram_gib > 0.0 or unified) else "cpu",
		"unified_memory": unified
	}


## Queries available RAM on Windows via PowerShell CIM.
static func _probe_windows_available_ram_gib() -> float:
	var output: Array = []
	var exit_code: int = OS.execute(
		"powershell",
		["-NoProfile", "-Command", "(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory"],
		output,
		true
	)
	if exit_code == 0 and not output.is_empty():
		return parse_windows_free_mem_gib(str(output[0]))
	return -1.0


## Queries available RAM on macOS via `vm_stat`.
static func _probe_macos_available_ram_gib() -> float:
	var output: Array = []
	var exit_code: int = OS.execute("vm_stat", [], output, true)
	if exit_code == 0 and not output.is_empty():
		return parse_macos_vm_stat_gib(str(output[0]))
	return -1.0


## Probes NVIDIA or DRM sysfs VRAM on Linux.
static func _probe_linux_gpu(info: Dictionary) -> void:
	if _try_nvidia_smi(info):
		return
	for card_idx: int in range(4):
		var path: String = "/sys/class/drm/card%d/device/mem_info_vram_total" % card_idx
		if FileAccess.file_exists(path):
			var f: FileAccess = FileAccess.open(path, FileAccess.READ)
			if f != null:
				var raw_bytes: String = f.get_as_text().strip_edges()
				f.close()
				if raw_bytes.is_valid_float() and float(raw_bytes) > 0.0:
					info["vram_gib"] = float(raw_bytes) / BYTES_PER_GIB
					info["backend"] = "rocm"
					return


## Probes NVIDIA (`nvidia-smi`) or `Win32_VideoController` on Windows.
static func _probe_windows_gpu(info: Dictionary) -> void:
	if _try_nvidia_smi(info):
		return
	var output: Array = []
	var cmd: String = (
		"Get-CimInstance Win32_VideoController | Select-Object -First 1 Name,AdapterRAM "
		+ "| ConvertTo-Csv -NoTypeInformation"
	)
	var exit_code: int = OS.execute("powershell", ["-NoProfile", "-Command", cmd], output, true)
	if exit_code == 0 and not output.is_empty():
		var parsed: Dictionary = parse_windows_gpu_csv(str(output[0]))
		if not parsed.is_empty():
			info.merge(parsed, true)


## Probes Metal GPU VRAM or Apple Silicon unified memory on macOS.
static func _probe_macos_gpu(info: Dictionary, total_ram_gib: float) -> void:
	var output: Array = []
	var exit_code: int = OS.execute("system_profiler", ["SPDisplaysDataType"], output, true)
	var raw: String = str(output[0]) if (exit_code == 0 and not output.is_empty()) else ""
	var parsed: Dictionary = parse_macos_displays_info(raw, str(info.get("name", "")), total_ram_gib)
	if not parsed.is_empty():
		info.merge(parsed, true)


## Runs `nvidia-smi` and merges parsed CUDA GPU metadata into `info`.
static func _try_nvidia_smi(info: Dictionary) -> bool:
	var output: Array = []
	var exit_code: int = OS.execute(
		"nvidia-smi",
		["--query-gpu=name,memory.total", "--format=csv,noheader,nounits"],
		output,
		true
	)
	if exit_code == 0 and not output.is_empty():
		var parsed: Dictionary = parse_nvidia_smi_output(str(output[0]))
		if not parsed.is_empty():
			info.merge(parsed, true)
			return true
	return false
