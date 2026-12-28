## Path sanitization and video filename validation helpers shared by [DataStore].
class_name DataPathHelper
extends RefCounted

## Allowlisted video file extensions for breakdown `local_filename` references.
const ALLOWED_VIDEO_EXTENSIONS: Array[String] = ["mp4", "webm", "ogv", "mkv"]


## Sanitizes a user-provided filename stem to safe filesystem characters.
static func sanitize_filename(raw_name: String) -> String:
	var out: String = ""
	for i: int in range(raw_name.length()):
		var cp: int = raw_name.unicode_at(i)
		if cp >= 32 and cp != 127:
			out += raw_name[i]
	out = out.strip_edges()
	if out.replace(".", "").strip_edges().is_empty():
		return ""
	for bad_char: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		out = out.replace(bad_char, "_")
	while out.contains(".."):
		out = out.replace("..", "_")
	out = out.strip_edges()
	return "" if out.replace(".", "").strip_edges().is_empty() else out


## Validates that `raw_name` is a bare video filename with an allowlisted extension.
static func is_valid_video_filename(raw_name: String) -> bool:
	var clean: String = raw_name.strip_edges()
	if clean.is_empty() or clean != clean.get_file():
		return false
	if clean.begins_with(".") or clean.ends_with(".") or clean.get_basename().is_empty():
		return false
	for bad_tok: String in ["/", "\\", "..", ":", "%"]:
		if clean.contains(bad_tok):
			return false
	return ALLOWED_VIDEO_EXTENSIONS.has(clean.get_extension().to_lower())


## Returns a trimmed bare video filename if valid, or `""` otherwise.
static func sanitize_video_filename(raw_name: String) -> String:
	var clean: String = raw_name.strip_edges()
	return clean if is_valid_video_filename(clean) else ""


## Resolves and validates a confined export path inside `export_dir`, returning `""` on escape.
static func resolve_contained_export_path(
	export_dir: String,
	filename: String,
	ext: String
) -> String:
	var clean_ext: String = _sanitize_export_extension(ext)
	var safe_name: String = sanitize_filename(filename.strip_edges().trim_suffix("." + clean_ext))
	if safe_name.is_empty():
		safe_name = "export_%d" % int(Time.get_unix_time_from_system())
	var res_dir: String = ProjectSettings.globalize_path(export_dir).simplify_path().trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(res_dir)
	var out_file: String = "%s.%s" % [safe_name, clean_ext]
	var target_path: String = export_dir.path_join(out_file)
	var suffix_idx: int = 2
	while FileAccess.file_exists(target_path):
		out_file = "%s_%d.%s" % [safe_name, suffix_idx, clean_ext]
		target_path = export_dir.path_join(out_file)
		suffix_idx += 1
	var res_target: String = ProjectSettings.globalize_path(target_path).simplify_path()
	var res_base: String = res_target.get_base_dir().trim_suffix("/")
	if res_base != res_dir or res_target.get_file() != out_file:
		return ""
	return target_path


## Returns true if `clean_path` has no control chars, `res://` prefix, `..` segments, or empty file.
static func _is_safe_explicit_path(clean_path: String) -> bool:
	if clean_path.is_empty() or clean_path.to_lower().begins_with("res://"):
		return false
	for i: int in range(clean_path.length()):
		var cp: int = clean_path.unicode_at(i)
		if cp < 32 or cp == 127:
			return false
	var slash_norm: String = clean_path.replace("\\", "/")
	if slash_norm.ends_with("/"):
		return false
	for seg: String in slash_norm.split("/"):
		if seg.strip_edges() == "..":
			return false
	var file_part: String = slash_norm.get_file()
	return not file_part.is_empty() and not file_part.contains(":")


## Sanitizes a single or compound file extension (e.g., `md`, `articy.json`), defaulting to `txt`.
static func _sanitize_export_extension(ext: String) -> String:
	var parts: PackedStringArray = ext.strip_edges().to_lower().split(".", false)
	var clean_parts: PackedStringArray = PackedStringArray()
	for part: String in parts:
		var seg: String = sanitize_filename(part).replace(".", "")
		if not seg.is_empty():
			clean_parts.append(seg)
	return "txt" if clean_parts.is_empty() else ".".join(clean_parts)


## Validates an explicit export destination path and ensures its extension and parent directory.
static func resolve_explicit_export_path(raw_path: String, ext: String) -> String:
	var clean_path: String = raw_path.strip_edges()
	if not _is_safe_explicit_path(clean_path):
		return ""
	var file_part: String = clean_path.replace("\\", "/").get_file()
	var clean_ext: String = _sanitize_export_extension(ext)
	var has_ext: bool = file_part.to_lower().ends_with("." + clean_ext)
	var stem_part: String = (
		file_part.substr(0, file_part.length() - clean_ext.length() - 1)
		if has_ext else file_part
	)
	if stem_part.strip_edges().is_empty() or stem_part.replace(".", "").strip_edges().is_empty():
		return ""
	var target_path: String = clean_path if has_ext else "%s.%s" % [clean_path, clean_ext]
	var parent_dir: String = ProjectSettings.globalize_path(target_path).get_base_dir()
	if parent_dir.is_empty():
		return ""
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(parent_dir):
		return ""
	return target_path
