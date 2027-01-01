## Privacy-preserving GitHub Releases update checker with strict semver comparison.
class_name UpdateChecker
extends Node

## Emitted whenever an update check completes (startup or manual).
signal update_check_finished(result: Dictionary)

## Public GitHub Releases latest endpoint (no auth, no user telemetry).
const LATEST_RELEASE_API_URL: String = (
	"https://api.github.com/repos/Neo-DannyDeTour/kgb-agent/releases/latest"
)

## Official GitHub Releases fallback URL when payload omits html_url.
const RELEASES_FALLBACK_URL: String = (
	"https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest"
)

## Allowed release page host prefix to prevent untrusted redirect links.
const ALLOWED_RELEASE_URL_PREFIX: String = (
	"https://github.com/Neo-DannyDeTour/kgb-agent/releases"
)

## Allowed release asset download URL prefix for in-app auto-updates.
const ALLOWED_DOWNLOAD_URL_PREFIX: String = (
	"https://github.com/Neo-DannyDeTour/kgb-agent/releases/download/"
)

## Checksums manifest filename published alongside platform core ZIP archives.
const CHECKSUMS_ASSET_NAME: String = "SHA256SUMS.txt"

## Detached RSA-SHA256 signature filename for `SHA256SUMS.txt`.
const CHECKSUMS_SIG_ASSET_NAME: String = "SHA256SUMS.txt.sig"

## Maximum seconds before an update HTTP request times out.
const REQUEST_TIMEOUT_SEC: float = 10.0

## Preloaded URL safety validator.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## True while a GitHub Releases HTTP request is currently in flight.
var _in_flight: bool = false

## True when the current in-flight check was triggered silently at startup.
var _current_is_startup: bool = false

## Cached result dictionary from the most recent check, if any.
var _last_result: Dictionary = {}

## Child HTTPRequest node used for one-shot GET checks.
var _http: HTTPRequest = null


## Initializes the child HTTPRequest node and disables idle frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_http = HTTPRequest.new()
	_http.timeout = REQUEST_TIMEOUT_SEC
	_http.max_redirects = 3
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


## Returns true if a release check request is currently active.
func is_checking() -> bool:
	return _in_flight


## Returns the most recent check result dictionary (empty if never run).
func get_last_result() -> Dictionary:
	return _last_result.duplicate(true)


## Starts a non-blocking GitHub Releases latest check; returns false if already busy.
func check_for_updates(is_startup: bool = false) -> bool:
	if _in_flight or _http == null:
		return false
	_in_flight = true
	_current_is_startup = is_startup
	var app_ver: String = get_current_version()
	var headers: PackedStringArray = PackedStringArray([
		"Accept: application/vnd.github+json",
		"User-Agent: KGB-Agent/%s" % app_ver
	])
	var err: Error = _http.request(LATEST_RELEASE_API_URL, headers, HTTPClient.METHOD_GET)
	if err != OK:
		_in_flight = false
		var fail_res: Dictionary = _make_error_result(app_ver, "network_error", 0, is_startup)
		_emit_result(fail_res)
		return false
	return true


## Returns the configured semantic application version from `project.godot`.
static func get_current_version() -> String:
	var raw: String = str(
		ProjectSettings.get_setting("application/config/version", "0.0.0")
	).strip_edges()
	return "0.0.0" if raw.is_empty() else raw


## Parses `v?MAJOR.MINOR.PATCH[-prerelease][+build]` into structured semver fields.
static func parse_semver(raw_version: String) -> Dictionary:
	var cleaned: String = raw_version.strip_edges()
	if cleaned.begins_with("v") or cleaned.begins_with("V"):
		cleaned = cleaned.substr(1)
	var plus_idx: int = cleaned.find("+")
	if plus_idx >= 0:
		cleaned = cleaned.substr(0, plus_idx)
	var prerelease: String = ""
	var dash_idx: int = cleaned.find("-")
	if dash_idx >= 0:
		prerelease = cleaned.substr(dash_idx + 1)
		cleaned = cleaned.substr(0, dash_idx)
	var parts: PackedStringArray = cleaned.split(".", false)
	if parts.size() != 3:
		return {"valid": false, "major": 0, "minor": 0, "patch": 0, "prerelease": "", "normalized": ""}
	for part: String in parts:
		if not part.is_valid_int() or int(part) < 0:
			return {
				"valid": false, "major": 0, "minor": 0, "patch": 0,
				"prerelease": "", "normalized": ""
			}
	var maj: int = int(parts[0])
	var min_v: int = int(parts[1])
	var pat: int = int(parts[2])
	return {
		"valid": true,
		"major": maj,
		"minor": min_v,
		"patch": pat,
		"prerelease": prerelease,
		"normalized": "%d.%d.%d" % [maj, min_v, pat]
	}


## Returns true only when `raw_version` is a valid non-draft, non-prerelease stable tag.
static func is_stable_release(
	raw_version: String,
	is_prerelease: bool = false,
	is_draft: bool = false
) -> bool:
	if is_draft or is_prerelease:
		return false
	var parsed: Dictionary = parse_semver(raw_version)
	return bool(parsed.get("valid", false)) and str(parsed.get("prerelease", "")).is_empty()


## Compares two semantic version strings; returns -1 if current < latest, 0 equal, 1 greater.
static func compare_semver(current_ver: String, latest_ver: String) -> int:
	var cur: Dictionary = parse_semver(current_ver)
	var lat: Dictionary = parse_semver(latest_ver)
	if not bool(cur.get("valid", false)) or not bool(lat.get("valid", false)):
		return 0
	for field: String in ["major", "minor", "patch"]:
		var a: int = int(cur.get(field, 0))
		var b: int = int(lat.get(field, 0))
		if a < b:
			return -1
		if a > b:
			return 1
	return 0


## Maps HTTPRequest transport result and status code into a normalized error key.
static func evaluate_http_error(result: int, response_code: int) -> String:
	if result == HTTPRequest.RESULT_TIMEOUT:
		return "timeout"
	if response_code == 403 or response_code == 429:
		return "rate_limited"
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return "network_error"
	return ""


## Returns the expected release ZIP filename suffix for `os_name` (empty if unsupported).
static func get_platform_asset_suffix(os_name: String = "") -> String:
	var target_os: String = OS.get_name() if os_name.is_empty() else os_name
	match target_os:
		"Linux":
			return "-linux-x86_64.zip"
		"Windows":
			return "-windows-x86_64.zip"
		"macOS":
			return "-macos-universal.zip"
	return ""


## Returns true when `tail` has safe non-empty URL path segments with no traversal or delimiters.
static func _is_safe_url_tail(tail: String) -> bool:
	if tail.is_empty():
		return false
	if tail.contains("?") or tail.contains("#") or tail.contains("\\"):
		return false
	var lower: String = tail.to_lower()
	if lower.contains("%2e") or lower.contains("%2f") or lower.contains("%5c"):
		return false
	for seg: String in tail.split("/", true):
		if seg.is_empty() or seg == "." or seg == "..":
			return false
	return true


## Validates that a GitHub Release page URL belongs to this official repo with safe path segments.
static func is_valid_release_url(url: String) -> bool:
	var trimmed: String = url.strip_edges()
	if not SafeLauncherCls.is_valid_web_url(trimmed):
		return false
	if trimmed == ALLOWED_RELEASE_URL_PREFIX:
		return true
	var release_prefix: String = ALLOWED_RELEASE_URL_PREFIX + "/"
	if not trimmed.begins_with(release_prefix):
		return false
	return _is_safe_url_tail(trimmed.substr(release_prefix.length()))


## Validates that a GitHub Release asset download URL belongs to this official repo.
static func is_valid_download_url(url: String) -> bool:
	var trimmed: String = url.strip_edges()
	if not SafeLauncherCls.is_valid_web_url(trimmed):
		return false
	if not trimmed.begins_with(ALLOWED_DOWNLOAD_URL_PREFIX):
		return false
	return _is_safe_url_tail(trimmed.substr(ALLOWED_DOWNLOAD_URL_PREFIX.length()))


## Returns true when `asset_name` is a safe bare filename with no path separators or traversal.
static func is_safe_asset_name(asset_name: String) -> bool:
	if asset_name.is_empty() or asset_name != asset_name.strip_edges():
		return false
	if asset_name == "." or asset_name == ".." or asset_name.contains(".."):
		return false
	if (
		asset_name.contains("/")
		or asset_name.contains("\\")
		or asset_name.contains(":")
	):
		return false
	for i: int in range(asset_name.length()):
		var code: int = asset_name.unicode_at(i)
		if code < 32 or code == 127:
			return false
	return asset_name.get_file() == asset_name


## Extracts the matching platform ZIP, `SHA256SUMS.txt`, and `.sig` URLs from release `assets`.
static func resolve_release_assets(assets: Variant, os_name: String = "") -> Dictionary:
	var result: Dictionary = {
		"asset_name": "",
		"asset_url": "",
		"asset_size": 0,
		"checksums_url": "",
		"checksums_sig_url": ""
	}
	if not (assets is Array):
		return result
	var suffix: String = get_platform_asset_suffix(os_name)
	for entry: Variant in (assets as Array):
		if not (entry is Dictionary):
			continue
		var item: Dictionary = entry as Dictionary
		var name: String = str(item.get("name", "")).strip_edges()
		var dl_url: String = str(item.get("browser_download_url", "")).strip_edges()
		if not is_safe_asset_name(name) or not is_valid_download_url(dl_url):
			continue
		if name == CHECKSUMS_ASSET_NAME:
			result["checksums_url"] = dl_url
		elif name == CHECKSUMS_SIG_ASSET_NAME:
			result["checksums_sig_url"] = dl_url
		elif (
			not suffix.is_empty()
			and name.begins_with("KGB_Agent-")
			and name.ends_with(suffix)
		):
			result["asset_name"] = name
			result["asset_url"] = dl_url
			result["asset_size"] = maxi(0, int(item.get("size", 0)))
	return result


## Evaluates a parsed GitHub Release JSON dictionary against `current_ver`.
static func evaluate_release_payload(
	current_ver: String,
	payload: Dictionary,
	is_startup: bool = false,
	os_name: String = ""
) -> Dictionary:
	var cur_parsed: Dictionary = parse_semver(current_ver)
	var cur_norm: String = str(cur_parsed.get("normalized", current_ver))
	if cur_norm.is_empty():
		cur_norm = current_ver
	var tag_name: String = str(payload.get("tag_name", "")).strip_edges()
	var is_draft: bool = bool(payload.get("draft", false))
	var is_prerelease: bool = bool(payload.get("prerelease", false))
	if not is_stable_release(tag_name, is_prerelease, is_draft):
		return {
			"state": "up_to_date",
			"current_version": cur_norm,
			"latest_version": cur_norm,
			"release_url": RELEASES_FALLBACK_URL,
			"asset_name": "",
			"asset_url": "",
			"asset_size": 0,
			"checksums_url": "",
			"checksums_sig_url": "",
			"error_code": "",
			"http_code": 200,
			"silent": is_startup
		}
	var lat_parsed: Dictionary = parse_semver(tag_name)
	var lat_norm: String = str(lat_parsed.get("normalized", tag_name))
	var raw_url: String = str(payload.get("html_url", "")).strip_edges()
	var release_url: String = RELEASES_FALLBACK_URL
	if is_valid_release_url(raw_url):
		release_url = raw_url
	var target_os: String = OS.get_name() if os_name.is_empty() else os_name
	var assets_info: Dictionary = resolve_release_assets(payload.get("assets", []), target_os)
	var asset_name: String = str(assets_info.get("asset_name", ""))
	var cmp: int = compare_semver(cur_norm, lat_norm)
	var state: String = "up_to_date"
	if cmp < 0:
		state = "update_available" if not asset_name.is_empty() else "platform_unavailable"
	return {
		"state": state,
		"current_version": cur_norm,
		"latest_version": lat_norm,
		"os_name": target_os,
		"release_url": release_url,
		"asset_name": asset_name,
		"asset_url": str(assets_info.get("asset_url", "")),
		"asset_size": int(assets_info.get("asset_size", 0)),
		"checksums_url": str(assets_info.get("checksums_url", "")),
		"checksums_sig_url": str(assets_info.get("checksums_sig_url", "")),
		"error_code": "",
		"http_code": 200,
		"silent": is_startup
	}


## Handles HTTPRequest completion, parsing GitHub Releases JSON or degrading gracefully.
func _on_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	_in_flight = false
	var is_startup: bool = _current_is_startup
	var app_ver: String = get_current_version()
	var err_code: String = evaluate_http_error(result, response_code)
	if not err_code.is_empty():
		_emit_result(_make_error_result(app_ver, err_code, response_code, is_startup))
		return
	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_emit_result(_make_error_result(app_ver, "network_error", response_code, is_startup))
		return
	var evaluated: Dictionary = evaluate_release_payload(app_ver, parsed as Dictionary, is_startup)
	_emit_result(evaluated)


## Builds a standardized error status dictionary.
static func _make_error_result(
	current_ver: String,
	error_code: String,
	http_code: int,
	is_startup: bool
) -> Dictionary:
	return {
		"state": "error",
		"current_version": current_ver,
		"latest_version": "",
		"release_url": RELEASES_FALLBACK_URL,
		"error_code": error_code,
		"http_code": http_code,
		"silent": is_startup
	}


## Stores and broadcasts the completed update check result.
func _emit_result(status: Dictionary) -> void:
	_last_result = status.duplicate(true)
	update_check_finished.emit(status)
	var events_bus: Node = get_node_or_null("/root/Events")
	if events_bus != null:
		events_bus.emit_signal(&"update_check_completed", status)
