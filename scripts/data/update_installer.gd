## Downloads, verifies (RSA-SHA256 + SHA-256 + OS codesign), extracts, and applies updates.
class_name UpdateInstaller
extends Node

## Emitted while downloading, verifying, or extracting a release archive.
signal progress_changed(stage: String, percent: float)

## Emitted when any stage fails; UI falls back to opening the release page.
signal update_failed(error_code: String, detail: String)

## Emitted right before quitting to let the detached swap helper replace binaries.
signal applying_update

enum Stage {
	IDLE,
	DOWNLOADING_CHECKSUMS,
	DOWNLOADING_SIGNATURE,
	DOWNLOADING_ARCHIVE,
	VERIFYING,
	EXTRACTING,
	APPLYING
}

## Timeout for fetching the small SHA256SUMS.txt manifest and detached signature.
const CHECKSUMS_TIMEOUT_SEC: float = 15.0

## Timeout for streaming the ~80 MB core platform ZIP archive.
const ARCHIVE_TIMEOUT_SEC: float = 300.0

## Minimum interval (seconds) between download progress signal emissions.
const PROGRESS_EMIT_INTERVAL_SEC: float = 0.15

## Staging root under `user://` where archives and helper scripts are prepared.
const UPDATES_USER_DIR: String = "user://updates"

## Maximum allowed `SHA256SUMS.txt` manifest size (256 KiB).
const MAX_CHECKSUMS_BYTES: int = 256 * 1024

## Maximum allowed detached signature size (4 KiB).
const MAX_SIGNATURE_BYTES: int = 4096

## Maximum allowed compressed release archive size on disk (128 MiB).
const MAX_UPDATE_ARCHIVE_BYTES: int = 128 * 1024 * 1024

## Maximum allowed number of entries inside a release ZIP archive.
const MAX_UPDATE_ZIP_ENTRIES: int = 512

## Maximum allowed uncompressed size of a single release ZIP entry (256 MiB).
const MAX_UPDATE_ENTRY_BYTES: int = 256 * 1024 * 1024

## Maximum allowed cumulative uncompressed bytes across all release ZIP entries (384 MiB).
const MAX_UPDATE_UNCOMPRESSED_BYTES: int = 384 * 1024 * 1024

## Pinned RSA PEM public keys trusted to verify `SHA256SUMS.txt.sig`.
## Populate with one or more `-----BEGIN PUBLIC KEY-----` PEM strings matching the
## `RELEASE_SIGNING_KEY_PEM` repository secret (multiple entries allow zero-downtime rotation).
## Fails closed when empty so unsigned or unconfigured builds fall back to manual download.
const PINNED_RELEASE_PUBLIC_KEYS: Array[String] = []

const _ZIP_SIG_EOCD: int = 0x06054b50
const _ZIP_SIG_ZIP64_LOCATOR: int = 0x07064b50
const _ZIP_SIG_CD_HEADER: int = 0x02014b50
const _ZIP_SIG_LOCAL_HEADER: int = 0x04034b50
const _ZIP_EOCD_MIN_BYTES: int = 22
const _ZIP_MAX_COMMENT_BYTES: int = 65535
const _ZIP_CD_HEADER_BYTES: int = 46
const _ZIP_LOCAL_HEADER_BYTES: int = 30
const _ZIP_FLAG_DATA_DESCRIPTOR: int = 0x0008
const _ZIP_U16_MAX: int = 0xFFFF
const _ZIP_U32_MAX: int = 0xFFFFFFFF

## Preloaded UpdateChecker for URL allowlist validation.
const UpdateCheckerCls = preload("res://scripts/data/update_checker.gd")

var _stage: int = Stage.IDLE
var _http: HTTPRequest = null
var _target_version: String = ""
var _asset_name: String = ""
var _asset_url: String = ""
var _asset_size: int = 0
var _checksums_url: String = ""
var _checksums_sig_url: String = ""
var _checksums_bytes: PackedByteArray = PackedByteArray()
var _expected_sha256: String = ""
var _staging_dir: String = ""
var _zip_path: String = ""
var _install_dir: String = ""
var _progress_accum: float = 0.0
var _last_emitted_pct: float = -1.0
var _generation: int = 0
var _cleanup_seq: int = 0
var _active_task_ids: Array[int] = []
var _deferred_cleanup_dirs: Array[String] = []


## Initializes the child HTTPRequest node and disables idle frame processing.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_http = HTTPRequest.new()
	_http.max_redirects = 8
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)


## Cancels in-flight work and reaps all WorkerThreadPool tasks when leaving the tree.
func _exit_tree() -> void:
	_generation += 1
	if _http != null:
		_http.cancel_request()
		_http.download_file = ""
	set_process(false)
	_reap_all_worker_tasks()
	for dir_path: String in _deferred_cleanup_dirs:
		remove_dir_recursive(dir_path)
	_deferred_cleanup_dirs.clear()


## Polls streaming download progress while fetching the platform ZIP archive.
func _process(delta: float) -> void:
	if _stage != Stage.DOWNLOADING_ARCHIVE or _http == null:
		set_process(false)
		return
	_progress_accum += delta
	if _progress_accum < PROGRESS_EMIT_INTERVAL_SEC:
		return
	_progress_accum = 0.0
	var downloaded: int = _http.get_downloaded_bytes()
	var total: int = _http.get_body_size()
	if total <= 0:
		total = _asset_size
	var pct: float = 0.0
	if total > 0:
		pct = clampf(float(downloaded) / float(total) * 100.0, 0.0, 99.0)
	if absf(pct - _last_emitted_pct) >= 1.0 or _last_emitted_pct < 0.0:
		_last_emitted_pct = pct
		progress_changed.emit("downloading", pct)


## Returns true while an update download or installation is in progress.
func is_busy() -> bool:
	return _stage != Stage.IDLE


## Cancels an active download or background install, resets state, and removes staging files.
func cancel() -> void:
	if _http != null:
		_http.cancel_request()
		_http.download_file = ""
	set_process(false)
	var was_worker_stage: bool = _stage == Stage.VERIFYING or _stage == Stage.EXTRACTING
	var old_dir: String = _staging_dir
	_reset_state()
	if old_dir.is_empty():
		return
	if was_worker_stage:
		if not _deferred_cleanup_dirs.has(old_dir):
			_deferred_cleanup_dirs.append(old_dir)
		return
	_enqueue_cleanup_dir(old_dir)


## Checks whether the current runtime can self-update in place (exported + writable dir).
static func can_self_update() -> Dictionary:
	if OS.has_feature("editor"):
		return {"ok": false, "reason": "editor_mode", "install_dir": ""}
	var os_name: String = OS.get_name()
	if os_name != "Linux" and os_name != "Windows" and os_name != "macOS":
		return {"ok": false, "reason": "unsupported_os", "install_dir": ""}
	var exec_path: String = OS.get_executable_path()
	if exec_path.is_empty():
		return {"ok": false, "reason": "no_exec_path", "install_dir": ""}
	var install_dir: String = resolve_install_dir(exec_path, os_name)
	var probe_dir: String = (
		install_dir.get_base_dir() if os_name == "macOS" else install_dir
	)
	if not _is_dir_writable(probe_dir):
		return {"ok": false, "reason": "read_only", "install_dir": install_dir}
	return {"ok": true, "reason": "", "install_dir": install_dir}


## Resolves the target installation directory (or `.app` bundle path on macOS).
static func resolve_install_dir(exec_path: String, os_name: String) -> String:
	if os_name == "macOS":
		var marker: int = exec_path.find(".app/")
		if marker > 0:
			return exec_path.substr(0, marker + 4)
	return exec_path.get_base_dir()


## Returns true when `status` contains a valid version, safe asset name, and trusted URLs.
static func is_valid_update_status(status: Dictionary) -> bool:
	var version: String = str(status.get("latest_version", "")).strip_edges()
	var asset_name: String = str(status.get("asset_name", "")).strip_edges()
	var asset_url: String = str(status.get("asset_url", "")).strip_edges()
	var checksums_url: String = str(status.get("checksums_url", "")).strip_edges()
	return (
		not version.is_empty()
		and UpdateCheckerCls.is_safe_asset_name(asset_name)
		and UpdateCheckerCls.is_valid_download_url(asset_url)
		and UpdateCheckerCls.is_valid_download_url(checksums_url)
	)


## Joins `asset_name` under `staging_dir` only if it is a safe filename contained in `staging_dir`.
static func resolve_staging_zip_path(staging_dir: String, asset_name: String) -> String:
	var clean_name: String = asset_name.strip_edges()
	if staging_dir.is_empty() or not UpdateCheckerCls.is_safe_asset_name(clean_name):
		return ""
	var staging_canon: String = staging_dir.replace("\\", "/").simplify_path().trim_suffix("/")
	var zip_path: String = staging_dir.path_join(clean_name)
	var zip_canon: String = zip_path.replace("\\", "/").simplify_path()
	if staging_canon.is_empty() or not zip_canon.begins_with(staging_canon + "/"):
		return ""
	return zip_path


## Starts downloading, verifying, extracting, and applying the release in `status`.
func start_update(status: Dictionary) -> bool:
	if is_busy() or _http == null:
		return false
	var preflight: Dictionary = can_self_update()
	if not bool(preflight.get("ok", false)):
		update_failed.emit(str(preflight.get("reason", "read_only")), "")
		return false
	var version: String = str(status.get("latest_version", "")).strip_edges()
	var asset_name: String = str(status.get("asset_name", "")).strip_edges()
	var asset_url: String = str(status.get("asset_url", "")).strip_edges()
	var checksums_url: String = str(status.get("checksums_url", "")).strip_edges()
	var checksums_sig_url: String = str(status.get("checksums_sig_url", "")).strip_edges()
	var safe_ver: String = version.replace("/", "_").replace("\\", "_").replace("..", "_")
	var staging_dir: String = ProjectSettings.globalize_path(UPDATES_USER_DIR).path_join(safe_ver)
	var zip_path: String = resolve_staging_zip_path(staging_dir, asset_name)
	if (
		not is_valid_update_status(status)
		or zip_path.is_empty()
		or not UpdateCheckerCls.is_valid_download_url(checksums_sig_url)
	):
		update_failed.emit("missing_asset", "")
		return false
	_target_version = version
	_asset_name = asset_name
	_asset_url = asset_url
	_asset_size = maxi(0, int(status.get("asset_size", 0)))
	_checksums_url = checksums_url
	_checksums_sig_url = checksums_sig_url
	_checksums_bytes = PackedByteArray()
	_install_dir = str(preflight.get("install_dir", ""))
	_staging_dir = _prepare_unique_staging_dir(version)
	var unique_zip_path: String = resolve_staging_zip_path(_staging_dir, asset_name)
	if unique_zip_path.is_empty():
		_reset_state()
		update_failed.emit("missing_asset", "")
		return false
	if DirAccess.make_dir_recursive_absolute(_staging_dir) != OK:
		_reset_state()
		update_failed.emit("io_error", "staging_dir")
		return false
	_zip_path = unique_zip_path
	_stage = Stage.DOWNLOADING_CHECKSUMS
	progress_changed.emit("checksums", 0.0)
	_http.timeout = CHECKSUMS_TIMEOUT_SEC
	_http.download_file = ""
	var headers: PackedStringArray = _make_headers()
	var err: Error = _http.request(_checksums_url, headers, HTTPClient.METHOD_GET)
	if err != OK:
		_fail_and_cleanup("network_error", "checksums_request")
		return false
	return true


## Parses a `sha256sum`-formatted manifest and returns the 64-char hex digest for `filename`.
static func parse_sha256sums(text: String, filename: String) -> String:
	var target: String = filename.strip_edges()
	if target.is_empty():
		return ""
	for raw_line: String in text.split("\n", false):
		var line: String = raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var sep_idx: int = line.find(" ")
		var tab_idx: int = line.find("\t")
		if tab_idx >= 0 and (sep_idx < 0 or tab_idx < sep_idx):
			sep_idx = tab_idx
		if sep_idx <= 0:
			continue
		var digest: String = line.substr(0, sep_idx).strip_edges().to_lower()
		var entry_name: String = line.substr(sep_idx).strip_edges()
		if entry_name.begins_with("*"):
			entry_name = entry_name.substr(1)
		if entry_name.get_file() == target and is_valid_sha256_hex(digest):
			return digest
	return ""


## Returns true when `digest` is a 64-character lowercase/uppercase hexadecimal string.
static func is_valid_sha256_hex(digest: String) -> bool:
	if digest.length() != 64:
		return false
	var lower: String = digest.to_lower()
	for i: int in range(64):
		var code: int = lower.unicode_at(i)
		var is_digit: bool = code >= 48 and code <= 57
		var is_hex_alpha: bool = code >= 97 and code <= 102
		if not is_digit and not is_hex_alpha:
			return false
	return true


## Verifies the SHA-256 digest of `file_path` against `expected_hex`.
static func verify_file_sha256(file_path: String, expected_hex: String) -> bool:
	var expected: String = expected_hex.strip_edges().to_lower()
	if not is_valid_sha256_hex(expected) or not FileAccess.file_exists(file_path):
		return false
	var actual: String = FileAccess.get_sha256(file_path).strip_edges().to_lower()
	return not actual.is_empty() and actual == expected


## Verifies detached RSA-SHA256 `signature_bytes` over `manifest_bytes` against pinned keys.
static func verify_manifest_signature(
	manifest_bytes: PackedByteArray,
	signature_bytes: PackedByteArray,
	public_keys: Array[String] = PINNED_RELEASE_PUBLIC_KEYS
) -> bool:
	if (
		manifest_bytes.is_empty()
		or manifest_bytes.size() > MAX_CHECKSUMS_BYTES
		or signature_bytes.is_empty()
		or signature_bytes.size() > MAX_SIGNATURE_BYTES
		or public_keys.is_empty()
	):
		return false
	var digest: PackedByteArray = _sha256_bytes(manifest_bytes)
	if digest.size() != 32:
		return false
	var crypto: Crypto = Crypto.new()
	for raw_pem: String in public_keys:
		var pem: String = raw_pem.strip_edges()
		if pem.is_empty():
			continue
		var key: CryptoKey = CryptoKey.new()
		if key.load_from_string(pem, true) != OK:
			continue
		if crypto.verify(HashingContext.HASH_SHA256, digest, signature_bytes, key):
			return true
	return false


## Safely extracts `zip_path` into `dest_dir`, enforcing pre-inflation bounds and ZipSlip checks.
static func extract_zip_safe(
	zip_path: String,
	dest_dir: String,
	limits: Dictionary = {}
) -> Dictionary:
	var budget: Dictionary = _resolve_zip_limits(limits)
	var pre_check: Dictionary = _validate_zip_headers(zip_path, budget)
	if not bool(pre_check.get("ok", false)):
		return {"ok": false, "file_count": 0, "error": str(pre_check.get("error", "malformed_zip"))}
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(zip_path) != OK:
		return {"ok": false, "file_count": 0, "error": "zip_open_failed"}
	var res: Dictionary = _extract_zip_entries(reader, dest_dir, budget)
	reader.close()
	return res


## Verifies OS code signature of the extracted payload (`macOS` `.app` or `Windows` `.exe`).
static func verify_extracted_payload_signature(
	payload_root: String,
	os_name: String
) -> Dictionary:
	if payload_root.is_empty():
		return {"ok": false, "error": "empty_payload_root"}
	if os_name == "macOS":
		return _verify_macos_bundle_signature(payload_root)
	if os_name == "Windows":
		return _verify_windows_exe_signature(payload_root)
	if os_name == "Linux":
		var bin_path: String = payload_root.path_join(_get_payload_marker("Linux"))
		if not FileAccess.file_exists(bin_path):
			return {"ok": false, "error": "missing_linux_binary"}
		return {"ok": true, "error": ""}
	return {"ok": false, "error": "unsupported_os"}


## Locates the extracted payload directory (or `.app` bundle on macOS) inside `extracted_dir`.
static func find_payload_root(extracted_dir: String, os_name: String) -> String:
	var marker: String = _get_payload_marker(os_name)
	if marker.is_empty():
		return ""
	if os_name == "macOS":
		var direct_app: String = extracted_dir.path_join(marker)
		if DirAccess.dir_exists_absolute(direct_app):
			return direct_app
	elif FileAccess.file_exists(extracted_dir.path_join(marker)):
		return extracted_dir
	var dir: DirAccess = DirAccess.open(extracted_dir)
	if dir == null:
		return ""
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if dir.current_is_dir() and not entry.begins_with("."):
			var sub: String = extracted_dir.path_join(entry)
			var candidate: String = sub.path_join(marker)
			if os_name == "macOS" and DirAccess.dir_exists_absolute(candidate):
				dir.list_dir_end()
				return candidate
			if os_name != "macOS" and FileAccess.file_exists(candidate):
				dir.list_dir_end()
				return sub
		entry = dir.get_next()
	dir.list_dir_end()
	return ""


## Returns the POSIX shell helper script that swaps Linux files in place and relaunches.
static func build_linux_script() -> String:
	return "\n".join([
		"#!/bin/sh",
		"set -eu",
		"PID=\"$1\"",
		"PAYLOAD=\"$2\"",
		"INSTALL=\"$3\"",
		"EXEC=\"$4\"",
		"STAGING=\"$5\"",
		"i=0",
		"while kill -0 \"$PID\" 2>/dev/null && [ \"$i\" -lt 60 ]; do",
		"  sleep 0.5",
		"  i=$((i + 1))",
		"done",
		"cp -af \"$PAYLOAD/.\" \"$INSTALL/\"",
		"chmod +x \"$EXEC\"",
		"\"$EXEC\" >/dev/null 2>&1 &",
		"rm -rf \"$STAGING\""
	]) + "\n"


## Returns the POSIX shell helper script that atomically replaces the macOS `.app` bundle.
static func build_macos_script() -> String:
	return "\n".join([
		"#!/bin/sh",
		"set -eu",
		"PID=\"$1\"",
		"NEW_APP=\"$2\"",
		"TARGET_APP=\"$3\"",
		"STAGING=\"$4\"",
		"BACKUP=\"${TARGET_APP}.kgb_backup\"",
		"i=0",
		"while kill -0 \"$PID\" 2>/dev/null && [ \"$i\" -lt 60 ]; do",
		"  sleep 0.5",
		"  i=$((i + 1))",
		"done",
		"chmod +x \"$NEW_APP/Contents/MacOS/\"* 2>/dev/null || true",
		"rm -rf \"$BACKUP\"",
		"mv \"$TARGET_APP\" \"$BACKUP\"",
		"if mv \"$NEW_APP\" \"$TARGET_APP\"; then",
		"  rm -rf \"$BACKUP\"",
		"else",
		"  mv \"$BACKUP\" \"$TARGET_APP\" || true",
		"  exit 1",
		"fi",
		"open -n \"$TARGET_APP\"",
		"rm -rf \"$STAGING\""
	]) + "\n"


## Normalizes a Windows path to backslashes, collapsing duplicates and stripping trailing slashes.
static func normalize_windows_path(path: String) -> String:
	if path.is_empty():
		return ""
	var normalized: String = path.replace("/", "\\")
	var is_unc: bool = normalized.begins_with("\\\\")
	while normalized.contains("\\\\"):
		normalized = normalized.replace("\\\\", "\\")
	if is_unc:
		normalized = "\\" + normalized
	var is_drive_root: bool = (
		normalized.length() == 3
		and normalized.substr(1, 2) == ":\\"
	)
	if (
		not is_drive_root
		and normalized != "\\"
		and normalized != "\\\\"
		and normalized.ends_with("\\")
	):
		normalized = normalized.substr(0, normalized.length() - 1)
	return normalized


## Builds `powershell.exe -File` launch arguments with normalized Windows paths.
static func build_windows_launch_args(
	script_path: String,
	pid_str: String,
	payload_root: String,
	install_dir: String,
	exec_path: String,
	staging_dir: String
) -> PackedStringArray:
	return PackedStringArray([
		"-NoProfile",
		"-NonInteractive",
		"-WindowStyle",
		"Hidden",
		"-ExecutionPolicy",
		"Bypass",
		"-File",
		normalize_windows_path(script_path),
		pid_str,
		normalize_windows_path(payload_root),
		normalize_windows_path(install_dir),
		normalize_windows_path(exec_path),
		normalize_windows_path(staging_dir)
	])


## Returns the Windows PowerShell swap helper script that preserves `clips` and relaunches.
static func build_windows_script() -> String:
	return "\r\n".join([
		"param(",
		"\t[Parameter(Mandatory=$true)][int]$PidToWait,",
		"\t[Parameter(Mandatory=$true)][string]$PayloadDir,",
		"\t[Parameter(Mandatory=$true)][string]$InstallDir,",
		"\t[Parameter(Mandatory=$true)][string]$ExecPath,",
		"\t[Parameter(Mandatory=$true)][string]$StagingDir",
		")",
		"Wait-Process -Id $PidToWait -Timeout 30 -ErrorAction SilentlyContinue",
		"& robocopy $PayloadDir $InstallDir /E /IS /IT /R:5 /W:1 /XD \"clips\" | Out-Null",
		"Start-Process -FilePath $ExecPath -WorkingDirectory $InstallDir",
		"Remove-Item -LiteralPath $StagingDir -Recurse -Force -ErrorAction SilentlyContinue",
		"Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue"
	]) + "\r\n"


## Recursively deletes `dir_path` and all contents (no-op if absent).
static func remove_dir_recursive(dir_path: String) -> void:
	if dir_path.is_empty() or not DirAccess.dir_exists_absolute(dir_path):
		return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var full: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				remove_dir_recursive(full)
			else:
				DirAccess.remove_absolute(full)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(dir_path)


## Handles completion of checksums, detached signature, and archive HTTP requests.
func _on_http_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	if _stage == Stage.DOWNLOADING_CHECKSUMS:
		_handle_checksums_completed(result, response_code, body)
		return
	if _stage == Stage.DOWNLOADING_SIGNATURE:
		_handle_signature_completed(result, response_code, body)
		return
	if _stage == Stage.DOWNLOADING_ARCHIVE:
		set_process(false)
		_http.download_file = ""
		_handle_archive_completed(result, response_code)


## Buffers raw `SHA256SUMS.txt` bytes and fetches its detached `SHA256SUMS.txt.sig` signature.
func _handle_checksums_completed(
	result: int,
	response_code: int,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_and_cleanup("network_error", "checksums_http_%d" % response_code)
		return
	if body.is_empty() or body.size() > MAX_CHECKSUMS_BYTES:
		_fail_and_cleanup("signature_invalid", "checksums_size")
		return
	_checksums_bytes = body
	_stage = Stage.DOWNLOADING_SIGNATURE
	progress_changed.emit("checksums", 50.0)
	_http.timeout = CHECKSUMS_TIMEOUT_SEC
	_http.download_file = ""
	var err: Error = _http.request(_checksums_sig_url, _make_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_fail_and_cleanup("network_error", "signature_request")


## Verifies `SHA256SUMS.txt.sig` over raw manifest bytes before parsing digests and downloading.
func _handle_signature_completed(
	result: int,
	response_code: int,
	body: PackedByteArray
) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_and_cleanup("network_error", "signature_http_%d" % response_code)
		return
	if not verify_manifest_signature(_checksums_bytes, body):
		_fail_and_cleanup("signature_invalid", _asset_name)
		return
	var digest: String = parse_sha256sums(_checksums_bytes.get_string_from_utf8(), _asset_name)
	if digest.is_empty():
		_fail_and_cleanup("checksum_missing", _asset_name)
		return
	_expected_sha256 = digest
	_stage = Stage.DOWNLOADING_ARCHIVE
	_progress_accum = 0.0
	_last_emitted_pct = -1.0
	progress_changed.emit("downloading", 0.0)
	_http.timeout = ARCHIVE_TIMEOUT_SEC
	_http.download_file = _zip_path
	var err: Error = _http.request(_asset_url, _make_headers(), HTTPClient.METHOD_GET)
	if err != OK:
		_http.download_file = ""
		_fail_and_cleanup("network_error", "archive_request")
		return
	set_process(true)


## Dispatches SHA-256 verification, ZIP extraction, and payload discovery onto WorkerThreadPool.
func _handle_archive_completed(result: int, response_code: int) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_and_cleanup("network_error", "archive_http_%d" % response_code)
		return
	_stage = Stage.VERIFYING
	progress_changed.emit("verifying", 100.0)
	_reap_completed_tasks()
	var gen: int = _generation
	var zip_path: String = _zip_path
	var expected_sha256: String = _expected_sha256
	var asset_name: String = _asset_name
	var staging_dir: String = _staging_dir
	var extracted_dir: String = staging_dir.path_join("extracted")
	var os_name: String = OS.get_name()
	var task_id: int = WorkerThreadPool.add_task(
		_worker_verify_and_extract.bind(
			gen, zip_path, expected_sha256, asset_name, staging_dir, extracted_dir, os_name
		),
		false,
		"UpdateVerifyExtract"
	)
	_active_task_ids.append(task_id)


## Worker routine verifying archive SHA-256, safely extracting ZIP entries, and finding payload.
func _worker_verify_and_extract(
	gen: int,
	zip_path: String,
	expected_sha256: String,
	asset_name: String,
	staging_dir: String,
	extracted_dir: String,
	os_name: String
) -> void:
	if not verify_file_sha256(zip_path, expected_sha256):
		call_deferred(&"_on_worker_install_finished", gen, {
			"ok": false,
			"error_code": "checksum_mismatch",
			"detail": asset_name,
			"payload_root": "",
			"os_name": os_name,
			"staging_dir": staging_dir
		})
		return
	call_deferred(&"_on_worker_stage_extracting", gen)
	var res: Dictionary = extract_zip_safe(zip_path, extracted_dir)
	if not bool(res.get("ok", false)):
		call_deferred(&"_on_worker_install_finished", gen, {
			"ok": false,
			"error_code": "extract_failed",
			"detail": str(res.get("error", "")),
			"payload_root": "",
			"os_name": os_name,
			"staging_dir": staging_dir
		})
		return
	var payload_root: String = find_payload_root(extracted_dir, os_name)
	if payload_root.is_empty():
		call_deferred(&"_on_worker_install_finished", gen, {
			"ok": false,
			"error_code": "invalid_archive",
			"detail": os_name,
			"payload_root": "",
			"os_name": os_name,
			"staging_dir": staging_dir
		})
		return
	call_deferred(&"_on_worker_install_finished", gen, {
		"ok": true,
		"error_code": "",
		"detail": "",
		"payload_root": payload_root,
		"os_name": os_name,
		"staging_dir": staging_dir
	})


## Main-thread transition to EXTRACTING once worker SHA-256 verification succeeds.
func _on_worker_stage_extracting(gen: int) -> void:
	if gen != _generation or not is_inside_tree() or _stage != Stage.VERIFYING:
		return
	_stage = Stage.EXTRACTING
	progress_changed.emit("extracting", 100.0)


## Main-thread completion handler for background verification and extraction.
func _on_worker_install_finished(gen: int, result: Dictionary) -> void:
	_reap_completed_tasks()
	var stale_dir: String = str(result.get("staging_dir", ""))
	if gen != _generation:
		if not stale_dir.is_empty():
			_deferred_cleanup_dirs.erase(stale_dir)
			if is_inside_tree():
				_enqueue_cleanup_dir(stale_dir)
			else:
				remove_dir_recursive(stale_dir)
		return
	if not is_inside_tree() or (_stage != Stage.VERIFYING and _stage != Stage.EXTRACTING):
		return
	if not bool(result.get("ok", false)):
		_fail_and_cleanup(
			str(result.get("error_code", "extract_failed")),
			str(result.get("detail", ""))
		)
		return
	var payload_root: String = str(result.get("payload_root", ""))
	var os_name: String = str(result.get("os_name", OS.get_name()))
	var os_sig: Dictionary = verify_extracted_payload_signature(payload_root, os_name)
	if not bool(os_sig.get("ok", false)):
		_fail_and_cleanup("os_signature_invalid", str(os_sig.get("error", os_name)))
		return
	if not _spawn_swap_helper(payload_root, os_name):
		_fail_and_cleanup("helper_spawn_failed", os_name)
		return
	_stage = Stage.APPLYING
	applying_update.emit()
	get_tree().quit()


## Writes the OS-specific swap helper script and launches it detached.
func _spawn_swap_helper(payload_root: String, os_name: String) -> bool:
	var pid_str: String = str(OS.get_process_id())
	var exec_path: String = OS.get_executable_path()
	if os_name == "Windows":
		var updates_root: String = ProjectSettings.globalize_path(UPDATES_USER_DIR)
		if DirAccess.make_dir_recursive_absolute(updates_root) != OK:
			return false
		var ps1_path: String = updates_root.path_join("apply_update_%s.ps1" % pid_str)
		if not _write_text_file(ps1_path, build_windows_script()):
			return false
		var args: PackedStringArray = build_windows_launch_args(
			ps1_path, pid_str, payload_root, _install_dir, exec_path, _staging_dir
		)
		if OS.create_process("powershell.exe", args) <= 0:
			DirAccess.remove_absolute(ps1_path)
			return false
		return true
	var sh_path: String = _staging_dir.path_join("apply_update.sh")
	var script_text: String = (
		build_macos_script() if os_name == "macOS" else build_linux_script()
	)
	if not _write_text_file(sh_path, script_text):
		return false
	var sh_args: PackedStringArray = (
		PackedStringArray([sh_path, pid_str, payload_root, _install_dir, _staging_dir])
		if os_name == "macOS"
		else PackedStringArray([
			sh_path, pid_str, payload_root, _install_dir, exec_path, _staging_dir
		])
	)
	return OS.create_process("/bin/sh", sh_args) > 0


## Emits `update_failed`, schedules background staging cleanup, and resets state.
func _fail_and_cleanup(error_code: String, detail: String) -> void:
	var old_dir: String = _staging_dir
	_reset_state()
	if not old_dir.is_empty():
		_enqueue_cleanup_dir(old_dir)
	update_failed.emit(error_code, detail)


## Resets internal installer state back to IDLE and invalidates in-flight worker callbacks.
func _reset_state() -> void:
	_generation += 1
	_stage = Stage.IDLE
	_target_version = ""
	_asset_name = ""
	_asset_url = ""
	_asset_size = 0
	_checksums_url = ""
	_checksums_sig_url = ""
	_checksums_bytes = PackedByteArray()
	_expected_sha256 = ""
	_staging_dir = ""
	_zip_path = ""
	_install_dir = ""
	_progress_accum = 0.0
	_last_emitted_pct = -1.0


## Allocates a unique staging directory per update attempt and offloads any stale directory.
func _prepare_unique_staging_dir(version: String) -> String:
	_cleanup_seq += 1
	var updates_root: String = ProjectSettings.globalize_path(UPDATES_USER_DIR)
	var safe_ver: String = version.replace("/", "_").replace("\\", "_").replace("..", "_")
	var legacy_dir: String = updates_root.path_join(safe_ver)
	if DirAccess.dir_exists_absolute(legacy_dir):
		var stale_legacy: String = updates_root.path_join(
			"%s_stale_%d_%d" % [safe_ver, Time.get_ticks_usec(), _cleanup_seq]
		)
		if DirAccess.rename_absolute(legacy_dir, stale_legacy) == OK:
			_enqueue_cleanup_dir(stale_legacy)
		else:
			_enqueue_cleanup_dir(legacy_dir)
	var unique_dir: String = updates_root.path_join(
		"%s_%d_%d" % [safe_ver, Time.get_ticks_usec(), _cleanup_seq]
	)
	if DirAccess.dir_exists_absolute(unique_dir):
		var stale_unique: String = "%s_stale_%d" % [unique_dir, _cleanup_seq]
		if DirAccess.rename_absolute(unique_dir, stale_unique) == OK:
			_enqueue_cleanup_dir(stale_unique)
	return unique_dir


## Enqueues recursive deletion of `dir_path` onto WorkerThreadPool.
func _enqueue_cleanup_dir(dir_path: String) -> void:
	if dir_path.is_empty():
		return
	_reap_completed_tasks()
	var task_id: int = WorkerThreadPool.add_task(
		_worker_cleanup_dir.bind(dir_path),
		false,
		"UpdateStagingCleanup"
	)
	_active_task_ids.append(task_id)


## Worker routine deleting a staging directory off the main thread.
func _worker_cleanup_dir(dir_path: String) -> void:
	remove_dir_recursive(dir_path)
	call_deferred(&"_reap_completed_tasks")


## Reaps only finished WorkerThreadPool tasks without blocking the main thread.
func _reap_completed_tasks() -> void:
	var remaining: Array[int] = []
	for tid: int in _active_task_ids:
		if WorkerThreadPool.is_task_completed(tid):
			WorkerThreadPool.wait_for_task_completion(tid)
		else:
			remaining.append(tid)
	_active_task_ids = remaining


## Waits for and clears all tracked WorkerThreadPool tasks during teardown.
func _reap_all_worker_tasks() -> void:
	for tid: int in _active_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_active_task_ids.clear()


## Builds User-Agent headers for GitHub Release asset downloads.
func _make_headers() -> PackedStringArray:
	return PackedStringArray([
		"User-Agent: KGB-Agent/%s" % UpdateCheckerCls.get_current_version()
	])


## Writes UTF-8 text to `file_path` and returns true on success.
static func _write_text_file(file_path: String, text: String) -> bool:
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


## Probes write permissions inside `dir_path` using a temporary sentinel file.
static func _is_dir_writable(dir_path: String) -> bool:
	if dir_path.is_empty() or not DirAccess.dir_exists_absolute(dir_path):
		return false
	var probe: String = dir_path.path_join(".kgb_update_probe_%d" % OS.get_process_id())
	var f: FileAccess = FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


## Rejects absolute paths, drive letters, and `..` traversal segments inside ZIP entries.
static func _is_safe_zip_entry(rel_path: String) -> bool:
	if rel_path.is_empty() or rel_path.begins_with("/") or rel_path.contains(":"):
		return false
	for seg: String in rel_path.split("/", false):
		if seg == ".." or seg == ".":
			return false
	return true


## Returns the expected marker filename/bundle inside the extracted release payload.
static func _get_payload_marker(os_name: String) -> String:
	match os_name:
		"Linux":
			return "KGB_Agent.x86_64"
		"Windows":
			return "KGB_Agent.exe"
		"macOS":
			return "KGB_Agent.app"
	return ""


## Computes the raw 32-byte SHA-256 digest of `data` using `HashingContext`.
static func _sha256_bytes(data: PackedByteArray) -> PackedByteArray:
	var ctx: HashingContext = HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return PackedByteArray()
	if ctx.update(data) != OK:
		return PackedByteArray()
	return ctx.finish()


## Resolves ZIP extraction limits, falling back to hardened release defaults.
static func _resolve_zip_limits(overrides: Dictionary) -> Dictionary:
	return {
		"max_archive_bytes": maxi(1, int(overrides.get("max_archive_bytes", MAX_UPDATE_ARCHIVE_BYTES))),
		"max_entries": maxi(1, int(overrides.get("max_entries", MAX_UPDATE_ZIP_ENTRIES))),
		"max_entry_bytes": maxi(1, int(overrides.get("max_entry_bytes", MAX_UPDATE_ENTRY_BYTES))),
		"max_total_bytes": maxi(1, int(overrides.get("max_total_bytes", MAX_UPDATE_UNCOMPRESSED_BYTES)))
	}


## Pre-validates archive size, EOCD, and Central Directory headers before ZIP inflation.
static func _validate_zip_headers(zip_path: String, budget: Dictionary) -> Dictionary:
	var f: FileAccess = FileAccess.open(zip_path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "zip_open_failed"}
	var file_len: int = f.get_length()
	if file_len < _ZIP_EOCD_MIN_BYTES:
		f.close()
		return {"ok": false, "error": "malformed_zip"}
	if file_len > int(budget["max_archive_bytes"]):
		f.close()
		return {"ok": false, "error": "zip_archive_too_large"}
	var eocd: Dictionary = _parse_zip_eocd(f, file_len, int(budget["max_entries"]))
	if not bool(eocd.get("ok", false)):
		f.close()
		return eocd
	var cd_res: Dictionary = _validate_zip_central_directory(f, eocd, budget)
	f.close()
	return cd_res


## Locates and validates the ZIP End of Central Directory record (handling trailing comments).
static func _parse_zip_eocd(f: FileAccess, file_len: int, max_entries: int) -> Dictionary:
	var tail_size: int = mini(file_len, _ZIP_EOCD_MIN_BYTES + _ZIP_MAX_COMMENT_BYTES)
	var tail_start: int = file_len - tail_size
	f.seek(tail_start)
	var tail: PackedByteArray = f.get_buffer(tail_size)
	var eocd_rel: int = _find_eocd_offset(tail)
	if eocd_rel < 0:
		return {"ok": false, "error": "malformed_zip"}
	var eocd_abs: int = tail_start + eocd_rel
	if _has_zip64_locator(f, eocd_abs):
		return {"ok": false, "error": "unsupported_zip64"}
	return _decode_eocd_fields(tail, eocd_rel, eocd_abs, max_entries)


## Scans `tail` backwards for a valid EOCD signature matching its declared comment length.
static func _find_eocd_offset(tail: PackedByteArray) -> int:
	var tail_size: int = tail.size()
	for i: int in range(tail_size - _ZIP_EOCD_MIN_BYTES, -1, -1):
		if tail.decode_u32(i) == _ZIP_SIG_EOCD:
			var comment_len: int = tail.decode_u16(i + 20)
			if i + _ZIP_EOCD_MIN_BYTES + comment_len == tail_size:
				return i
	return -1


## Returns true if a ZIP64 EOCD Locator (`0x07064b50`) immediately precedes `eocd_abs`.
static func _has_zip64_locator(f: FileAccess, eocd_abs: int) -> bool:
	if eocd_abs < 20:
		return false
	f.seek(eocd_abs - 20)
	var loc_sig: PackedByteArray = f.get_buffer(4)
	return loc_sig.size() == 4 and loc_sig.decode_u32(0) == _ZIP_SIG_ZIP64_LOCATOR


## Decodes EOCD fields and rejects ZIP64 sentinels, multi-disk archives, and invalid bounds.
static func _decode_eocd_fields(
	tail: PackedByteArray, eocd_rel: int, eocd_abs: int, max_entries: int
) -> Dictionary:
	var disk_num: int = tail.decode_u16(eocd_rel + 4)
	var cd_disk: int = tail.decode_u16(eocd_rel + 6)
	var disk_entries: int = tail.decode_u16(eocd_rel + 8)
	var total_entries: int = tail.decode_u16(eocd_rel + 10)
	var cd_size: int = tail.decode_u32(eocd_rel + 12)
	var cd_offset: int = tail.decode_u32(eocd_rel + 16)
	if (
		disk_num == _ZIP_U16_MAX or cd_disk == _ZIP_U16_MAX
		or disk_entries == _ZIP_U16_MAX or total_entries == _ZIP_U16_MAX
		or cd_size == _ZIP_U32_MAX or cd_offset == _ZIP_U32_MAX
	):
		return {"ok": false, "error": "unsupported_zip64"}
	if disk_num != 0 or cd_disk != 0 or disk_entries != total_entries:
		return {"ok": false, "error": "malformed_zip"}
	if total_entries > max_entries:
		return {"ok": false, "error": "zip_entry_limit"}
	if cd_offset + cd_size > eocd_abs or cd_size < total_entries * _ZIP_CD_HEADER_BYTES:
		return {"ok": false, "error": "malformed_zip"}
	return {
		"ok": true, "total_entries": total_entries, "cd_size": cd_size, "cd_offset": cd_offset
	}


## Walks Central Directory entries to verify path safety, size caps, and Local File Headers.
static func _validate_zip_central_directory(
	f: FileAccess, eocd: Dictionary, budget: Dictionary
) -> Dictionary:
	var total_entries: int = int(eocd["total_entries"])
	var cd_offset: int = int(eocd["cd_offset"])
	var cd_end: int = cd_offset + int(eocd["cd_size"])
	var max_total: int = int(budget["max_total_bytes"])
	var pos: int = cd_offset
	var total_uncompressed: int = 0
	for _idx: int in range(total_entries):
		var entry_res: Dictionary = _read_cd_entry(f, pos, cd_end)
		if not bool(entry_res.get("ok", false)):
			return entry_res
		pos = int(entry_res["next_pos"])
		var err: String = _validate_cd_entry(f, entry_res, cd_offset, int(budget["max_entry_bytes"]))
		if not err.is_empty():
			return {"ok": false, "error": err}
		total_uncompressed += int(entry_res["uncompressed_size"])
		if total_uncompressed > max_total:
			return {"ok": false, "error": "zip_total_too_large"}
	return {"ok": true, "error": ""}


## Reads one Central Directory record at `pos` and rejects malformed or ZIP64 entries.
static func _read_cd_entry(f: FileAccess, pos: int, cd_end: int) -> Dictionary:
	if pos + _ZIP_CD_HEADER_BYTES > cd_end:
		return {"ok": false, "error": "malformed_zip"}
	f.seek(pos)
	var hdr: PackedByteArray = f.get_buffer(_ZIP_CD_HEADER_BYTES)
	if hdr.size() != _ZIP_CD_HEADER_BYTES or hdr.decode_u32(0) != _ZIP_SIG_CD_HEADER:
		return {"ok": false, "error": "malformed_zip"}
	var flags: int = hdr.decode_u16(8)
	var comp_size: int = hdr.decode_u32(20)
	var uncomp_size: int = hdr.decode_u32(24)
	var name_len: int = hdr.decode_u16(28)
	var extra_len: int = hdr.decode_u16(30)
	var comment_len: int = hdr.decode_u16(32)
	var local_offset: int = hdr.decode_u32(42)
	if comp_size == _ZIP_U32_MAX or uncomp_size == _ZIP_U32_MAX or local_offset == _ZIP_U32_MAX:
		return {"ok": false, "error": "unsupported_zip64"}
	var next_pos: int = pos + _ZIP_CD_HEADER_BYTES + name_len + extra_len + comment_len
	if next_pos > cd_end:
		return {"ok": false, "error": "malformed_zip"}
	var name_str: String = f.get_buffer(name_len).get_string_from_utf8()
	var extra_bytes: PackedByteArray = f.get_buffer(extra_len) if extra_len > 0 else PackedByteArray()
	if _has_zip64_extra_field(extra_bytes):
		return {"ok": false, "error": "unsupported_zip64"}
	return {
		"ok": true, "name": name_str, "flags": flags,
		"uncompressed_size": uncomp_size, "local_offset": local_offset, "next_pos": next_pos
	}


## Returns true if a ZIP extra field buffer contains a ZIP64 extended info header (`0x0001`).
static func _has_zip64_extra_field(extra: PackedByteArray) -> bool:
	var offset: int = 0
	var length: int = extra.size()
	while offset + 4 <= length:
		var header_id: int = extra.decode_u16(offset)
		var data_size: int = extra.decode_u16(offset + 2)
		if header_id == 0x0001:
			return true
		offset += 4 + data_size
	return false


## Validates a Central Directory entry's path, per-entry size cap, and Local File Header.
static func _validate_cd_entry(
	f: FileAccess, entry: Dictionary, cd_offset: int, max_entry_bytes: int
) -> String:
	var rel: String = str(entry["name"]).replace("\\", "/")
	if not _is_safe_zip_entry(rel):
		return "unsafe_zip_path"
	var uncomp_size: int = int(entry["uncompressed_size"])
	if rel.ends_with("/") and uncomp_size != 0:
		return "malformed_zip"
	if uncomp_size > max_entry_bytes:
		return "zip_entry_too_large"
	return _validate_local_header_consistency(f, entry, cd_offset)


## Cross-checks the Local File Header uncompressed size against the Central Directory.
static func _validate_local_header_consistency(
	f: FileAccess, entry: Dictionary, cd_offset: int
) -> String:
	var local_offset: int = int(entry["local_offset"])
	if local_offset + _ZIP_LOCAL_HEADER_BYTES > cd_offset:
		return "malformed_zip"
	f.seek(local_offset)
	var lfh: PackedByteArray = f.get_buffer(_ZIP_LOCAL_HEADER_BYTES)
	if lfh.size() != _ZIP_LOCAL_HEADER_BYTES or lfh.decode_u32(0) != _ZIP_SIG_LOCAL_HEADER:
		return "malformed_zip"
	var lfh_flags: int = lfh.decode_u16(6)
	var cd_flags: int = int(entry["flags"])
	if (lfh_flags & _ZIP_FLAG_DATA_DESCRIPTOR) != 0 or (cd_flags & _ZIP_FLAG_DATA_DESCRIPTOR) != 0:
		return ""
	var lfh_uncomp: int = lfh.decode_u32(22)
	if lfh_uncomp == _ZIP_U32_MAX:
		return "unsupported_zip64"
	if lfh_uncomp != int(entry["uncompressed_size"]):
		return "malformed_zip"
	return ""


## Extracts validated ZIP entries while enforcing post-inflation entry and byte caps.
static func _extract_zip_entries(
	reader: ZIPReader, dest_dir: String, budget: Dictionary
) -> Dictionary:
	var files: PackedStringArray = reader.get_files()
	if files.size() > int(budget["max_entries"]):
		return {"ok": false, "file_count": 0, "error": "zip_entry_limit"}
	var max_entry: int = int(budget["max_entry_bytes"])
	var max_total: int = int(budget["max_total_bytes"])
	var count: int = 0
	var total_bytes: int = 0
	for raw_entry: String in files:
		var rel: String = raw_entry.replace("\\", "/")
		if not _is_safe_zip_entry(rel):
			return {"ok": false, "file_count": count, "error": "unsafe_zip_path"}
		var out_path: String = dest_dir.path_join(rel)
		if rel.ends_with("/"):
			DirAccess.make_dir_recursive_absolute(out_path)
			continue
		var data: PackedByteArray = reader.read_file(raw_entry)
		var size_err: String = _check_extracted_size(data.size(), total_bytes, max_entry, max_total)
		if not size_err.is_empty():
			return {"ok": false, "file_count": count, "error": size_err}
		var write_err: String = _write_extracted_file(out_path, data)
		if not write_err.is_empty():
			return {"ok": false, "file_count": count, "error": write_err}
		total_bytes += data.size()
		count += 1
	return {"ok": true, "file_count": count, "error": ""}


## Checks post-inflation per-entry and cumulative uncompressed byte caps.
static func _check_extracted_size(
	entry_bytes: int, total_bytes: int, max_entry: int, max_total: int
) -> String:
	if entry_bytes > max_entry:
		return "zip_entry_too_large"
	if total_bytes + entry_bytes > max_total:
		return "zip_total_too_large"
	return ""


## Creates parent directories and writes extracted bytes to `out_path`.
static func _write_extracted_file(out_path: String, data: PackedByteArray) -> String:
	if DirAccess.make_dir_recursive_absolute(out_path.get_base_dir()) != OK:
		return "mkdir_failed"
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		return "write_failed"
	f.store_buffer(data)
	f.close()
	return ""


## Verifies macOS `.app` bundle signature via `codesign` and Gatekeeper `spctl`.
static func _verify_macos_bundle_signature(app_bundle_path: String) -> Dictionary:
	if not DirAccess.dir_exists_absolute(app_bundle_path):
		return {"ok": false, "error": "missing_macos_bundle"}
	var output: Array = []
	var cs_args: PackedStringArray = PackedStringArray(
		["--verify", "--deep", "--strict", app_bundle_path]
	)
	if OS.execute("codesign", cs_args, output, true) != 0:
		return {"ok": false, "error": "macos_codesign_failed"}
	var spctl_out: Array = []
	var spctl_args: PackedStringArray = PackedStringArray(
		["--assess", "--type", "execute", app_bundle_path]
	)
	if OS.execute("spctl", spctl_args, spctl_out, true) != 0:
		return {"ok": false, "error": "macos_spctl_failed"}
	return {"ok": true, "error": ""}


## Verifies Windows executable Authenticode signature via PowerShell `Get-AuthenticodeSignature`.
static func _verify_windows_exe_signature(payload_root: String) -> Dictionary:
	var exe_path: String = payload_root.path_join(_get_payload_marker("Windows"))
	if not FileAccess.file_exists(exe_path):
		return {"ok": false, "error": "missing_windows_exe"}
	var ps1_path: String = payload_root.get_base_dir().path_join(".kgb_verify_authenticode.ps1")
	var ps_script: String = "\r\n".join([
		"param([Parameter(Mandatory=$true)][string]$TargetPath)",
		"$ErrorActionPreference = 'Stop'",
		"$sig = Get-AuthenticodeSignature -LiteralPath $TargetPath",
		"if ($null -eq $sig -or $sig.Status -ne 'Valid' -or $null -eq $sig.SignerCertificate) {",
		"    exit 1",
		"}",
		"exit 0"
	]) + "\r\n"
	if not _write_text_file(ps1_path, ps_script):
		return {"ok": false, "error": "windows_verify_script_failed"}
	var output: Array = []
	var args: PackedStringArray = PackedStringArray([
		"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
		"-File", ps1_path, exe_path
	])
	var code: int = OS.execute("powershell.exe", args, output, true)
	DirAccess.remove_absolute(ps1_path)
	if code != 0:
		return {"ok": false, "error": "windows_authenticode_failed"}
	return {"ok": true, "error": ""}
