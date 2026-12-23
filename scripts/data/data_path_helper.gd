## Path sanitization and video filename validation helpers shared by [DataStore].
class_name DataPathHelper
extends RefCounted

## Allowlisted video file extensions for breakdown `local_filename` references.
const ALLOWED_VIDEO_EXTENSIONS: Array[String] = ["mp4", "webm", "ogv", "mkv"]

## Project schema helper preload for explicit path recognition (acyclic).
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")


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
	var raw_ext: String = ext.trim_prefix(".").strip_edges().to_lower()
	var clean_ext: String = sanitize_filename(raw_ext).replace(".", "")
	clean_ext = "txt" if clean_ext.is_empty() else clean_ext
	var safe_name: String = sanitize_filename(filename.strip_edges().trim_suffix("." + clean_ext))
	if safe_name.is_empty():
		safe_name = "export_%d" % int(Time.get_unix_time_from_system())
	var res_dir: String = ProjectSettings.globalize_path(export_dir).simplify_path().trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(res_dir)
	var out_file: String = "%s.%s" % [safe_name, clean_ext]
	var target_path: String = export_dir.path_join(out_file)
	var res_target: String = ProjectSettings.globalize_path(target_path).simplify_path()
	var res_base: String = res_target.get_base_dir().trim_suffix("/")
	if res_base != res_dir or res_target.get_file() != out_file:
		return ""
	return target_path


## Resolves and validates an explicit export path, ensuring its parent directory exists.
static func resolve_explicit_export_path(target_path: String, ext: String) -> String:
	var clean_path: String = target_path.strip_edges()
	if not _is_safe_explicit_export_target(clean_path):
		return ""
	var raw_ext: String = ext.trim_prefix(".").strip_edges().to_lower()
	var clean_ext: String = sanitize_filename(raw_ext).replace(".", "")
	clean_ext = "txt" if clean_ext.is_empty() else clean_ext
	if not clean_path.to_lower().ends_with("." + clean_ext):
		clean_path += "." + clean_ext
	var global_target: String = ProjectSettings.globalize_path(clean_path).simplify_path()
	if clean_path.to_lower().begins_with("user://"):
		var exports_root: String = (
			ProjectSettings.globalize_path("user://exports").simplify_path().trim_suffix("/")
		)
		if not global_target.begins_with(exports_root + "/"):
			return ""
	var parent_dir: String = global_target.get_base_dir()
	if parent_dir.is_empty():
		return ""
	if not DirAccess.dir_exists_absolute(parent_dir):
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mk_err != OK and not DirAccess.dir_exists_absolute(parent_dir):
			return ""
	return clean_path


## Returns true if `clean_path` is a safe explicit export target without traversal or `res://`.
static func _is_safe_explicit_export_target(clean_path: String) -> bool:
	if clean_path.is_empty() or not ProjectSchemaCls.is_explicit_path(clean_path):
		return false
	for i: int in range(clean_path.length()):
		var cp: int = clean_path.unicode_at(i)
		if cp < 32 or cp == 127:
			return false
	var lower_path: String = clean_path.to_lower()
	var bad_user: bool = (
		lower_path.begins_with("user://") and not clean_path.begins_with("user://exports/")
	)
	if lower_path.begins_with("res://") or bad_user:
		return false
	var norm_sep: String = clean_path.replace("\\", "/")
	for seg: String in norm_sep.split("/"):
		if seg == "..":
			return false
	var leaf: String = norm_sep.get_file()
	return not leaf.is_empty() and leaf != "." and leaf != ".."
