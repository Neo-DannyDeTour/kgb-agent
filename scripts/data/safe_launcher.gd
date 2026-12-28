## Centralized allowlist validation and safe OS.shell_open wrapper for URLs and local media.
class_name SafeLauncher
extends RefCounted

## Supported image file extensions for Ref Board cards (in-app rendering).
const IMAGE_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "svg"]

## Raster-only image file extensions safe to launch in external OS viewers.
const EXTERNAL_IMAGE_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp"]

## Active document extensions that must never be passed to `OS.shell_open`.
const BLOCKED_EXTERNAL_EXTS: Array[String] = [
	"svg", "svgz", "html", "htm", "xhtml", "mhtml", "xml", "xsl", "xslt"
]

## Supported video file extensions for Ref Board media references.
const VIDEO_EXTS: Array[String] = ["mp4", "mkv", "webm", "mov", "avi"]

## Supported audio file extensions for Ref Board media references.
const AUDIO_EXTS: Array[String] = ["wav", "mp3", "ogg", "flac", "m4a"]

## Combined video and audio extensions for external media references.
const MEDIA_EXTS: Array[String] = [
	"mp4", "mkv", "webm", "mov", "avi",
	"wav", "mp3", "ogg", "flac", "m4a"
]

## Expected virtual root directory for per-project copied media assets.
const PROJECT_MEDIA_DIR: String = "user://projects_media"

## Expected virtual directory for imported optional media-pack MP4 clips.
const USER_CLIPS_DIR: String = "user://assets/clips"

## Characters forbidden inside a parsed URL host component.
const INVALID_HOST_CHARS: String = "@\\<>\"{}|^`"

## Lazily cached canonicalized allowed media root prefixes (`root + "/"`).
static var _allowed_media_root_prefixes: Array[String] = []


## Returns true if `raw_url` is a well-formed `http://` or `https://` URL with a non-empty host.
static func is_valid_web_url(raw_url: String) -> bool:
	var url: String = raw_url.strip_edges()
	if url.is_empty() or _has_control_or_whitespace(url):
		return false
	var lower: String = url.to_lower()
	var rest: String = ""
	if lower.begins_with("https://"):
		rest = url.substr(8)
	elif lower.begins_with("http://"):
		rest = url.substr(7)
	else:
		return false
	var authority: String = _extract_authority(rest)
	return _is_valid_authority(authority)


## Validates `raw_url` and opens it in the OS default web browser.
static func open_web_url(raw_url: String) -> bool:
	var clean_url: String = raw_url.strip_edges()
	if not is_valid_web_url(clean_url):
		push_warning("SafeLauncher: blocked invalid web URL: %s" % clean_url)
		return false
	return OS.shell_open(clean_url) == OK


## Validates `raw_path` against `allowed_exts` and returns the canonical OS path, or `""`.
static func validate_media_path(
	raw_path: String,
	allowed_exts: Array[String],
	require_exists: bool = true,
	allow_outside_media_dir: bool = false
) -> String:
	var trimmed: String = raw_path.strip_edges()
	if trimmed.is_empty() or _has_control_chars(trimmed) or _has_disallowed_uri_scheme(trimmed):
		return ""
	if _has_dotdot_segment(trimmed) or not _is_extension_allowed(trimmed, allowed_exts):
		return ""
	var abs_path: String = ProjectSettings.globalize_path(trimmed)
	if abs_path.is_empty() or _has_dotdot_segment(abs_path):
		return ""
	var canon: String = _canonicalize(abs_path)
	if not allow_outside_media_dir and not _is_in_allowed_media_dirs(canon):
		return ""
	if require_exists and not FileAccess.file_exists(abs_path):
		if not (trimmed.begins_with("res://") and FileAccess.file_exists(trimmed)):
			return ""
	return abs_path


## Returns true if `raw_path` passes media path, extension, and directory validation.
static func is_valid_media_path(
	raw_path: String,
	allowed_exts: Array[String],
	require_exists: bool = true,
	allow_outside_media_dir: bool = false
) -> bool:
	return not validate_media_path(
		raw_path, allowed_exts, require_exists, allow_outside_media_dir
	).is_empty()


## Validates a local media path and opens it in the OS default viewer or player.
static func open_media_file(
	raw_path: String,
	allowed_exts: Array[String],
	allow_outside_media_dir: bool = false
) -> bool:
	var trimmed: String = raw_path.strip_edges()
	if _is_extension_allowed(trimmed, BLOCKED_EXTERNAL_EXTS):
		push_warning("SafeLauncher: blocked active format from external open: %s" % trimmed)
		return false
	var abs_path: String = validate_media_path(
		raw_path, allowed_exts, true, allow_outside_media_dir
	)
	if abs_path.is_empty():
		push_warning("SafeLauncher: blocked disallowed media path: %s" % trimmed)
		return false
	if _is_extension_allowed(abs_path, BLOCKED_EXTERNAL_EXTS):
		push_warning("SafeLauncher: blocked active format from external open: %s" % trimmed)
		return false
	return OS.shell_open(abs_path) == OK


## Validates a `user://` directory path and returns its canonical OS path, or `""`.
static func validate_user_directory(raw_dir: String) -> String:
	var trimmed: String = raw_dir.strip_edges()
	if trimmed.is_empty() or _has_control_chars(trimmed) or trimmed.contains("\\"):
		return ""
	if not trimmed.to_lower().begins_with("user://") or _has_dotdot_segment(trimmed):
		return ""
	var user_root: String = _canonicalize(ProjectSettings.globalize_path("user://"))
	var abs_dir: String = _canonicalize(ProjectSettings.globalize_path(trimmed))
	if user_root.is_empty() or abs_dir.is_empty() or _has_dotdot_segment(abs_dir):
		return ""
	if abs_dir != user_root and not abs_dir.begins_with(user_root + "/"):
		return ""
	return abs_dir


## Validates a `user://` directory and opens it in the OS file manager via `OS.shell_open`.
static func open_user_directory(raw_dir: String) -> bool:
	var abs_dir: String = validate_user_directory(raw_dir)
	if abs_dir.is_empty() or not DirAccess.dir_exists_absolute(abs_dir):
		push_warning("SafeLauncher: blocked invalid user directory: %s" % raw_dir.strip_edges())
		return false
	return OS.shell_open(abs_dir) == OK


## Ensures `user://assets/clips/` exists and opens `user://` in the OS file manager.
static func open_media_pack_folder() -> bool:
	var clips_abs: String = validate_user_directory(USER_CLIPS_DIR)
	if clips_abs.is_empty():
		return false
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(clips_abs)
	if mk_err != OK and not DirAccess.dir_exists_absolute(clips_abs):
		push_warning("SafeLauncher: could not create media pack folder: %s" % clips_abs)
		return false
	return open_user_directory("user://")


## Returns true if `text` contains ASCII control characters or any whitespace.
static func _has_control_or_whitespace(text: String) -> bool:
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if code <= 32 or code == 127:
			return true
	return false


## Returns true if `text` contains ASCII control characters (excluding regular spaces).
static func _has_control_chars(text: String) -> bool:
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if code < 32 or code == 127:
			return true
	return false


## Extracts the authority segment (`host[:port]`) before the first `/`, `?`, or `#`.
static func _extract_authority(rest: String) -> String:
	var end_idx: int = rest.length()
	for sep: String in ["/", "?", "#"]:
		var idx: int = rest.find(sep)
		if idx >= 0 and idx < end_idx:
			end_idx = idx
	return rest.substr(0, end_idx)


## Validates a URL authority segment (non-empty host, optional numeric port, no userinfo).
static func _is_valid_authority(authority: String) -> bool:
	if authority.is_empty():
		return false
	for i: int in range(INVALID_HOST_CHARS.length()):
		if authority.contains(INVALID_HOST_CHARS.substr(i, 1)):
			return false
	if authority.begins_with("["):
		return _is_valid_ipv6_authority(authority)
	var colon_idx: int = authority.find(":")
	var host: String = authority if colon_idx < 0 else authority.substr(0, colon_idx)
	if colon_idx >= 0:
		var port_str: String = authority.substr(colon_idx + 1)
		if port_str.is_empty() or not port_str.is_valid_int() or int(port_str) <= 0:
			return false
	return not host.is_empty() and not host.begins_with(".") and not host.ends_with(".")


## Validates an IPv6 bracketed authority such as `[::1]` or `[2001:db8::1]:8080`.
static func _is_valid_ipv6_authority(authority: String) -> bool:
	var close_idx: int = authority.find("]")
	if close_idx <= 1:
		return false
	var tail: String = authority.substr(close_idx + 1)
	if tail.is_empty():
		return true
	if not tail.begins_with(":"):
		return false
	var port_str: String = tail.substr(1)
	return not port_str.is_empty() and port_str.is_valid_int() and int(port_str) > 0


## Returns true if `path` carries any URI scheme other than `user://` or `res://`.
static func _has_disallowed_uri_scheme(path: String) -> bool:
	var lower: String = path.to_lower()
	if path.contains("://"):
		return not (lower.begins_with("user://") or lower.begins_with("res://"))
	var colon_idx: int = path.find(":")
	if colon_idx < 0:
		return false
	var slash_idx: int = path.find("/")
	var bslash_idx: int = path.find("\\")
	var first_sep: int = -1
	if slash_idx >= 0 and bslash_idx >= 0:
		first_sep = mini(slash_idx, bslash_idx)
	elif slash_idx >= 0:
		first_sep = slash_idx
	elif bslash_idx >= 0:
		first_sep = bslash_idx
	if first_sep >= 0 and first_sep < colon_idx:
		return false
	return not _is_windows_drive_prefix(path, colon_idx)


## Returns true if `path` begins with a Windows drive prefix like `C:/` or `C:\`.
static func _is_windows_drive_prefix(path: String, colon_idx: int) -> bool:
	if colon_idx != 1 or path.length() < 3:
		return false
	var drive_code: int = path.to_upper().unicode_at(0)
	var sep: String = path.substr(2, 1)
	return drive_code >= 65 and drive_code <= 90 and (sep == "/" or sep == "\\")


## Returns true if any path segment equals `..`.
static func _has_dotdot_segment(path: String) -> bool:
	var normalized: String = path.replace("\\", "/")
	for part: String in normalized.split("/", false):
		if part == "..":
			return true
	return false


## Returns true if the lowercase file extension of `path` is present in `allowed_exts`.
static func _is_extension_allowed(path: String, allowed_exts: Array[String]) -> bool:
	var ext: String = path.get_extension().to_lower()
	if ext.is_empty():
		return false
	for allowed: String in allowed_exts:
		if ext == allowed.to_lower():
			return true
	return false


## Normalizes path separators and simplifies relative segments for prefix comparison.
static func _canonicalize(path: String) -> String:
	return path.replace("\\", "/").simplify_path().trim_suffix("/")


## Returns true if `canon_path` resides inside `user://projects_media` or `res://`.
static func _is_in_allowed_media_dirs(canon_path: String) -> bool:
	if _allowed_media_root_prefixes.is_empty():
		var media_abs: String = ProjectSettings.globalize_path(PROJECT_MEDIA_DIR)
		var res_abs: String = ProjectSettings.globalize_path("res://")
		if not media_abs.is_empty() and not res_abs.is_empty():
			var media_root: String = _canonicalize(media_abs)
			var res_root: String = _canonicalize(res_abs)
			if not media_root.is_empty() and not res_root.is_empty():
				_allowed_media_root_prefixes = [media_root + "/", res_root + "/"]
	var prefixes: Array[String] = _allowed_media_root_prefixes
	if prefixes.is_empty():
		var fallback_roots: Array[String] = [
			_canonicalize(ProjectSettings.globalize_path(PROJECT_MEDIA_DIR)),
			_canonicalize(ProjectSettings.globalize_path("res://"))
		]
		prefixes = []
		for root_dir: String in fallback_roots:
			if not root_dir.is_empty():
				prefixes.append(root_dir + "/")
	for prefix: String in prefixes:
		if canon_path.begins_with(prefix):
			return true
	return false
