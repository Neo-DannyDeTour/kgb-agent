## Schema v2 builder, V1->V2 migration normalizer, and chapter/beat query helpers.
class_name ProjectSchema
extends RefCounted

## Current on-disk project schema version.
const SCHEMA_VERSION: int = 2

## Screenplay model helper preload (acyclic: ScreenplayModel does not preload ProjectSchema).
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Beat matrix ops preload for per-Act slot count normalization (acyclic).
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Process-local counter ensuring unique IDs when adding multiple chapters in one second.
static var _chapter_uid_counter: int = 0


## Builds a default Game Bible dictionary shared across all chapters of a project.
static func make_default_bible(_premise: String = "") -> Dictionary:
	return {
		"characters": "",
		"world": "",
		"items": "",
		"enemies": "",
		"protagonist": "",
		"tone_constraints": "",
		"strict_user_lore": true
	}


## Builds a default reference board dictionary for a chapter.
static func make_default_ref_board() -> Dictionary:
	return {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [],
		"media_refs": []
	}


## Builds a default screenplay container dictionary for a game project.
static func make_default_script(title: String = "") -> Dictionary:
	return {
		"title_page": {
			"title": title,
			"credit": "Written by",
			"author": "",
			"draft_date": ""
		},
		"beat_scripts": {}
	}


## Creates a new chapter dictionary with a collision-safe ID and empty beat matrix.
static func create_chapter(
	chapter_num: int,
	title: String,
	act_count: int = 3,
	cols_per_act: int = 3,
	rows: int = 4,
	mission: String = "",
	explicit_id: String = ""
) -> Dictionary:
	var safe_num: int = maxi(1, chapter_num)
	var ch_id: String = explicit_id.strip_edges()
	if ch_id.is_empty():
		if safe_num == 1:
			ch_id = "ch_1"
		else:
			_chapter_uid_counter += 1
			ch_id = "ch_%d_%d_%d" % [
				safe_num, int(Time.get_unix_time_from_system()), _chapter_uid_counter
			]
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Chapter %d" % safe_num
	var safe_acts: int = clampi(act_count, 1, 5)
	var safe_cols: int = clampi(cols_per_act, 1, 6)
	var safe_rows: int = maxi(1, rows)
	var slot_counts: Array[int] = []
	for _i: int in range(safe_acts):
		slot_counts.append(safe_rows * safe_cols)
	return {
		"id": ch_id,
		"chapter_num": safe_num,
		"title": clean_title,
		"mission": mission.strip_edges(),
		"framework_id": "none",
		"subtype": "",
		"backtracking_mods": [],
		"matrix": {
			"act_count": safe_acts,
			"cols_per_act": safe_cols,
			"rows": safe_rows,
			"act_slot_counts": slot_counts,
			"cells": {}
		},
		"beat_bank": [],
		"prompt_text": "",
		"story_text": "",
		"ref_board": make_default_ref_board()
	}


## Creates a new schema v2 game project containing one initial chapter.
static func create_game_project(
	project_id: String,
	title: String,
	first_chapter_title: String = "Chapter 1",
	act_count: int = 3,
	cols_per_act: int = 3,
	rows: int = 4,
	premise: String = ""
) -> Dictionary:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Untitled Project"
	var clean_premise: String = premise.strip_edges()
	var now_str: String = Time.get_datetime_string_from_system()
	var ch1: Dictionary = create_chapter(
		1, first_chapter_title, act_count, cols_per_act, rows, clean_premise, "ch_1"
	)
	return {
		"schema_version": SCHEMA_VERSION,
		"id": project_id,
		"title": clean_title,
		"premise": clean_premise,
		"created_at": now_str,
		"updated_at": now_str,
		"updated_ts": Time.get_unix_time_from_system(),
		"active_chapter_id": "ch_1",
		"bible": make_default_bible(clean_premise),
		"chapters": [ch1],
		"script": make_default_script(clean_title),
		"beat_uid_seq": 1
	}


## Validates that a parsed JSON dictionary has valid V1 or V2 project structure.
static func is_valid_project_dict(raw: Dictionary) -> bool:
	var has_project_key: bool = false
	for key: String in ["chapters", "matrix", "bible", "script", "lore", "beat_bank"]:
		if raw.has(key):
			has_project_key = true
			break
	if raw.is_empty() or not has_project_key:
		return false
	if raw.has("chapters"):
		var chs_var: Variant = raw.get("chapters")
		var chs: Array = chs_var if chs_var is Array else []
		if not (chs_var is Array) or chs.is_empty():
			return false
		for item: Variant in chs:
			if not (item is Dictionary):
				return false
	for dict_key: String in ["matrix", "bible", "script", "lore"]:
		if raw.has(dict_key) and not (raw.get(dict_key) is Dictionary):
			return false
	return not raw.has("beat_bank") or (raw.get("beat_bank") is Array)


## Normalizes a validated imported project dict and stamps fresh ID, title, and timestamps.
static func prepare_imported_project(
	raw: Dictionary, new_id: String, fallback_title: String
) -> Dictionary:
	var normalized: Dictionary = normalize_project(raw)
	if normalized.is_empty():
		return {}
	var title: String = str(normalized.get("title", "")).strip_edges()
	if title.is_empty():
		title = fallback_title.strip_edges()
	if title.is_empty():
		title = "Imported Project"
	var now_str: String = Time.get_datetime_string_from_system()
	normalized["id"] = new_id
	normalized["title"] = title
	if str(normalized.get("created_at", "")).is_empty():
		normalized["created_at"] = now_str
	normalized["updated_at"] = now_str
	normalized["updated_ts"] = Time.get_unix_time_from_system()
	return normalized


## Returns true if `path` is a `user://`, `res://`, Unix/UNC, or Windows absolute path.
static func is_explicit_path(path: String) -> bool:
	if path.begins_with("user://") or path.begins_with("res://"):
		return true
	if path.begins_with("/") or path.begins_with("\\"):
		return true
	if path.length() >= 3 and path[1] == ":" and (path[2] == "/" or path[2] == "\\"):
		var drive: int = path.unicode_at(0)
		return (drive >= 65 and drive <= 90) or (drive >= 97 and drive <= 122)
	return false


## Resolves a non-colliding export path in `export_dir`, appending `_2`, `_3` if needed.
static func resolve_unique_export_path(
	export_dir: String, safe_name: String, clean_ext: String, allow_overwrite: bool
) -> String:
	var candidate: String = export_dir.path_join("%s.%s" % [safe_name, clean_ext])
	if allow_overwrite or not FileAccess.file_exists(candidate):
		return candidate
	var suffix_idx: int = 2
	candidate = export_dir.path_join("%s_%d.%s" % [safe_name, suffix_idx, clean_ext])
	while FileAccess.file_exists(candidate):
		suffix_idx += 1
		candidate = export_dir.path_join("%s_%d.%s" % [safe_name, suffix_idx, clean_ext])
	return candidate


## Idempotently migrates V1 projects and normalizes V2 projects with valid defaults and SEQ codes.
static func normalize_project(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	var out: Dictionary = raw.duplicate(true)
	var is_legacy: bool = (
		not out.has("chapters") or int(out.get("schema_version", 1)) < SCHEMA_VERSION
	)
	if is_legacy:
		out = _migrate_v1_to_v2(out)
	out["schema_version"] = SCHEMA_VERSION
	out["beat_uid_seq"] = maxi(1, int(out.get("beat_uid_seq", 1)))
	out["bible"] = _normalize_bible(out.get("bible"))
	var chapters: Array = _normalize_chapters(out.get("chapters"))
	out["chapters"] = chapters
	var active_id: String = str(out.get("active_chapter_id", "")).strip_edges()
	if find_chapter_index(out, active_id) < 0:
		var first_ch: Dictionary = chapters[0]
		out["active_chapter_id"] = str(first_ch.get("id", "ch_1"))
	out["script"] = _normalize_script(out.get("script"), str(out.get("title", "")))
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			ScreenplayModelCls.ensure_chapter_seq_codes(ch_var, out)
	_unify_beat_notes_and_scripts(out)
	return out


## Returns the index of `chapter_id` inside `project["chapters"]`, or `-1` if missing.
static func find_chapter_index(project: Dictionary, chapter_id: String) -> int:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array) or chapter_id.is_empty():
		return -1
	var chapters: Array = chapters_var
	for i: int in range(chapters.size()):
		var ch_var: Variant = chapters[i]
		if ch_var is Dictionary:
			var ch: Dictionary = ch_var
			if str(ch.get("id", "")) == chapter_id:
				return i
	return -1


## Returns a reference to the active chapter dict inside `project["chapters"]`, or `{}`.
static func get_active_chapter(project: Dictionary) -> Dictionary:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return {}
	var chapters: Array = chapters_var
	if chapters.is_empty():
		return {}
	var idx: int = find_chapter_index(project, str(project.get("active_chapter_id", "")))
	var use_idx: int = idx if idx >= 0 else 0
	var ch_var: Variant = chapters[use_idx]
	return ch_var if ch_var is Dictionary else {}


## Allocates and returns the next unique beat UID (`"b_<n>"`), incrementing `beat_uid_seq`.
static func next_beat_uid(project: Dictionary) -> String:
	var seq: int = maxi(1, int(project.get("beat_uid_seq", 1)))
	project["beat_uid_seq"] = seq + 1
	return "b_%d" % seq


## Builds the composite dictionary key used in `script.beat_scripts`.
static func make_script_key(chapter_id: String, beat_uid: String) -> String:
	return "%s::%s" % [chapter_id, beat_uid]


## Counts total filled beat cells across all chapters in `project`.
static func count_total_beats(project: Dictionary) -> int:
	return collect_all_beats_with_chapters(project).size()


## Collects all filled beats ordered by Chapter -> Act -> Row -> Col.
static func collect_all_beats_with_chapters(project: Dictionary) -> Array[Dictionary]:
	return ScreenplayModelCls.collect_project_beats(project, "")


## Formats a V2 (or V1) project dictionary as a One-Page Game Design Document in Markdown.
static func format_one_page_gdd_markdown(
	project: Dictionary,
	lang: String = "en",
	beat_title_fn: Callable = Callable(),
	fw_name_fn: Callable = Callable()
) -> String:
	var use_lang: String = "ru" if lang == "ru" else "en"
	var is_ru: bool = (use_lang == "ru")
	var norm: Dictionary = normalize_project(project)
	var title: String = str(norm.get("title", "")).strip_edges()
	if title.is_empty():
		title = "Без названия" if is_ru else "Untitled Project"
	var lines: Array[String] = [
		"# %s — %s" % [title, "Одностраничный GDD" if is_ru else "One-Page GDD"], ""
	]
	var updated_at: String = str(norm.get("updated_at", ""))
	if not updated_at.is_empty():
		lines.append("- **%s**: %s" % ["Обновлён" if is_ru else "Updated", updated_at])
	var chapters_var: Variant = norm.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	lines.append("- **%s**: %d" % ["Глав" if is_ru else "Chapters", chapters.size()])
	var premise: String = str(norm.get("premise", "")).strip_edges()
	if not premise.is_empty():
		lines.append("")
		lines.append("## %s" % ("Замысел / Логлайн" if is_ru else "Premise / Logline"))
		lines.append(premise)
	_append_bible_gdd_lines(lines, norm.get("bible"), is_ru)
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			_append_chapter_gdd_lines(lines, ch_var, use_lang, is_ru, beat_title_fn, fw_name_fn)
	return "\n".join(lines)


## Migrates a legacy V1 project dict into a V2 game project dict.
static func _migrate_v1_to_v2(old_proj: Dictionary) -> Dictionary:
	var raw_title: String = str(old_proj.get("title", "Untitled Project")).strip_edges()
	var game_title: String = raw_title
	var ch1_title: String = "Chapter 1"
	var split_idx: int = raw_title.findn(" - chapter ")
	if split_idx > 0:
		game_title = raw_title.substr(0, split_idx).strip_edges()
		var tail: String = raw_title.substr(split_idx + 3).strip_edges()
		if not tail.is_empty():
			ch1_title = tail
	var old_lore_var: Variant = old_proj.get("lore")
	var old_lore: Dictionary = old_lore_var if old_lore_var is Dictionary else {}
	var bible: Dictionary = make_default_bible(str(old_proj.get("premise", "")))
	for k: String in ["world", "enemies", "protagonist", "tone_constraints"]:
		bible[k] = str(old_lore.get(k, ""))
	bible["strict_user_lore"] = bool(old_lore.get("strict_user_lore", true))
	var mission: String = str(old_lore.get("story_mission", "")).strip_edges()
	if mission.is_empty():
		mission = str(old_proj.get("premise", "")).strip_edges()
	var old_mat_var: Variant = old_proj.get("matrix")
	var old_mat: Dictionary = old_mat_var if old_mat_var is Dictionary else {}
	var ch1: Dictionary = create_chapter(
		1, ch1_title, int(old_mat.get("act_count", 3)), int(old_mat.get("cols_per_act", 3)),
		int(old_mat.get("rows", 4)), mission, "ch_1"
	)
	var cells_var: Variant = old_mat.get("cells")
	if cells_var is Dictionary:
		var ch1_mat: Dictionary = ch1["matrix"]
		ch1_mat["cells"] = (cells_var as Dictionary).duplicate(true)
	var bank_var: Variant = old_proj.get("beat_bank")
	ch1["beat_bank"] = (bank_var as Array).duplicate(true) if bank_var is Array else []
	var mods_var: Variant = old_proj.get("backtracking_mods")
	ch1["backtracking_mods"] = (mods_var as Array).duplicate(true) if mods_var is Array else []
	ch1["framework_id"] = str(old_proj.get("framework_id", "none"))
	ch1["subtype"] = str(old_proj.get("subtype", ""))
	ch1["prompt_text"] = str(old_proj.get("prompt_text", ""))
	ch1["story_text"] = str(old_proj.get("story_text", ""))
	return {
		"schema_version": SCHEMA_VERSION,
		"id": str(old_proj.get("id", "")),
		"title": game_title,
		"premise": str(old_proj.get("premise", "")),
		"created_at": str(old_proj.get("created_at", "")),
		"updated_at": str(old_proj.get("updated_at", "")),
		"updated_ts": float(old_proj.get("updated_ts", 0.0)),
		"active_chapter_id": "ch_1",
		"bible": bible,
		"chapters": [ch1],
		"script": make_default_script(game_title),
		"beat_uid_seq": 1
	}


## Ensures `bible` has all expected V2 keys and types.
static func _normalize_bible(bible_var: Variant) -> Dictionary:
	var out: Dictionary = make_default_bible()
	if bible_var is Dictionary:
		var src: Dictionary = bible_var
		for k: String in ["characters", "world", "items", "enemies", "protagonist",
				"tone_constraints"]:
			out[k] = str(src.get(k, ""))
		out["strict_user_lore"] = bool(src.get("strict_user_lore", true))
	return out


## Ensures `chapters` is a non-empty array of normalized chapter dictionaries.
static func _normalize_chapters(chapters_var: Variant) -> Array:
	var out: Array = []
	if chapters_var is Array:
		var arr: Array = chapters_var
		for i: int in range(arr.size()):
			var item_var: Variant = arr[i]
			if not (item_var is Dictionary):
				continue
			var src: Dictionary = item_var
			var ch_num: int = maxi(1, int(src.get("chapter_num", i + 1)))
			var mat_var: Variant = src.get("matrix")
			var mat: Dictionary = mat_var if mat_var is Dictionary else {}
			var ch: Dictionary = create_chapter(
				ch_num, str(src.get("title", "Chapter %d" % ch_num)),
				int(mat.get("act_count", 3)), int(mat.get("cols_per_act", 3)),
				int(mat.get("rows", 4)), str(src.get("mission", "")),
				str(src.get("id", "ch_%d" % ch_num))
			)
			var ch_mat: Dictionary = ch["matrix"]
			var cells_var: Variant = mat.get("cells")
			if cells_var is Dictionary:
				ch_mat["cells"] = cells_var
			var counts_var: Variant = mat.get("act_slot_counts")
			if counts_var is Array:
				ch_mat["act_slot_counts"] = counts_var
			BeatMatrixOpsCls.ensure_act_slot_counts(ch_mat)
			var bank_var: Variant = src.get("beat_bank")
			ch["beat_bank"] = bank_var if bank_var is Array else []
			var mods_var: Variant = src.get("backtracking_mods")
			ch["backtracking_mods"] = mods_var if mods_var is Array else []
			ch["framework_id"] = str(src.get("framework_id", "none"))
			ch["subtype"] = str(src.get("subtype", ""))
			ch["prompt_text"] = str(src.get("prompt_text", ""))
			ch["story_text"] = str(src.get("story_text", ""))
			ch["ref_board"] = _normalize_ref_board(src.get("ref_board"))
			out.append(ch)
	if out.is_empty():
		out.append(create_chapter(1, "Chapter 1", 3, 3, 4, "", "ch_1"))
	return out


## Ensures a chapter's `ref_board` dictionary contains all expected keys.
static func _normalize_ref_board(rb_var: Variant) -> Dictionary:
	var out: Dictionary = make_default_ref_board()
	if rb_var is Dictionary:
		var src: Dictionary = rb_var
		var off_var: Variant = src.get("view_offset")
		if off_var is Array and (off_var as Array).size() >= 2:
			var off_arr: Array = off_var
			out["view_offset"] = [float(off_arr[0]), float(off_arr[1])]
		out["zoom"] = clampf(float(src.get("zoom", 1.0)), 0.1, 4.0)
		var imgs_var: Variant = src.get("images")
		out["images"] = imgs_var if imgs_var is Array else []
		var media_var: Variant = src.get("media_refs")
		out["media_refs"] = media_var if media_var is Array else []
	return out


## Ensures `script` has `title_page` and `beat_scripts` dictionaries.
static func _normalize_script(script_var: Variant, fallback_title: String) -> Dictionary:
	var out: Dictionary = make_default_script(fallback_title)
	if script_var is Dictionary:
		var src: Dictionary = script_var
		var tp_var: Variant = src.get("title_page")
		if tp_var is Dictionary:
			var tp_src: Dictionary = tp_var
			var tp_out: Dictionary = out["title_page"]
			tp_out["title"] = str(tp_src.get("title", fallback_title))
			tp_out["credit"] = str(tp_src.get("credit", "Written by"))
			tp_out["author"] = str(tp_src.get("author", ""))
			tp_out["draft_date"] = str(tp_src.get("draft_date", ""))
		var bs_var: Variant = src.get("beat_scripts")
		if bs_var is Dictionary:
			out["beat_scripts"] = bs_var
	return out


## Appends Game Bible Markdown lines to `lines`.
static func _append_bible_gdd_lines(lines: Array[String], bible_var: Variant, is_ru: bool) -> void:
	if not (bible_var is Dictionary):
		return
	var bible: Dictionary = bible_var
	var section_lines: Array[String] = []
	for sec: Array in [
		["characters", "Персонажи", "Characters"], ["world", "Мир", "World"],
		["items", "Предметы", "Items"], ["enemies", "Враги", "Enemies"],
		["protagonist", "Протагонист", "Protagonist"],
		["tone_constraints", "Тон и рамки", "Tone & Scope"]
	]:
		var body: String = str(bible.get(str(sec[0]), "")).strip_edges()
		if not body.is_empty():
			section_lines.append("- **%s**: %s" % [str(sec[1] if is_ru else sec[2]), body])
	if not section_lines.is_empty():
		lines.append("")
		lines.append("## %s" % ("Библия игры" if is_ru else "Game Bible"))
		lines.append_array(section_lines)


## Appends one chapter's metadata, beat matrix (with `SEQ.`), and story text to `lines`.
static func _append_chapter_gdd_lines(
	lines: Array[String],
	ch: Dictionary,
	use_lang: String,
	is_ru: bool,
	beat_title_fn: Callable,
	fw_name_fn: Callable
) -> void:
	var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
	var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
	lines.append("")
	lines.append("## %s" % ch_title)
	var fw_id: String = str(ch.get("framework_id", "none"))
	var fw_label: String = str(fw_name_fn.call(fw_id, use_lang)) if fw_name_fn.is_valid() else fw_id
	var subtype: String = str(ch.get("subtype", ""))
	if not subtype.is_empty():
		fw_label += " / " + subtype
	var mat_var: Variant = ch.get("matrix")
	var mat: Dictionary = mat_var if mat_var is Dictionary else {}
	var act_count: int = clampi(int(mat.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(1, int(mat.get("rows", 4)))
	lines.append("- **%s**: %s | **%s**: %d × %d × %d" % [
		"Макроструктура" if is_ru else "Framework", fw_label,
		"Матрица" if is_ru else "Matrix", act_count, rows, cols_per_act
	])
	var mission: String = str(ch.get("mission", "")).strip_edges()
	if not mission.is_empty():
		lines.append("- **%s**: %s" % ["Миссия" if is_ru else "Mission", mission])
	var cells_var: Variant = mat.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	var sorted_coords: Array[String] = ScreenplayModelCls.get_sorted_filled_coords(ch)
	if sorted_coords.is_empty():
		lines.append("_(" + ("Ячейки пусты." if is_ru else "No beats placed.") + ")_")
	var last_act: int = -1
	for coord: String in sorted_coords:
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		var pos: Vector3i = ScreenplayModelCls.parse_coord(coord)
		if pos.x != last_act:
			lines.append("")
			lines.append("### %s %d" % ["Акт" if is_ru else "Act", pos.x + 1])
			last_act = pos.x
		var beat_txt: String = _format_gdd_cell_text(cell, use_lang, is_ru, beat_title_fn)
		var seq_code: String = str(cell.get("seq_code", "")).strip_edges()
		var seq_tag: String = "SEQ. %s " % seq_code if not seq_code.is_empty() else ""
		var line_s: String = "- **[%sA%d R%dC%d]** %s" % [
			seq_tag, pos.x + 1, pos.y + 1, pos.z + 1, beat_txt
		]
		var notes: String = str(cell.get("notes", "")).strip_edges()
		if not notes.is_empty():
			line_s += " — %s" % notes
		lines.append(line_s)
	var story_text: String = str(ch.get("story_text", "")).strip_edges()
	if not story_text.is_empty():
		lines.append("")
		lines.append("### %s" % ("Сюжет" if is_ru else "Story Treatment"))
		lines.append(story_text)


## Idempotently merges each filled beat's `notes` and `script.beat_scripts[key]`.
static func _unify_beat_notes_and_scripts(project: Dictionary) -> void:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = make_default_script(str(project.get("title", "")))
	var scr: Dictionary = project["script"]
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		scr["beat_scripts"] = {}
	var beat_scripts: Dictionary = scr["beat_scripts"]
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		_unify_chapter_beats(ch_var, beat_scripts)


## Unifies notes and screenplay text for all filled cells within one chapter.
static func _unify_chapter_beats(ch: Dictionary, beat_scripts: Dictionary) -> void:
	var ch_id: String = str(ch.get("id", ""))
	var mat_var: Variant = ch.get("matrix")
	if not (mat_var is Dictionary):
		return
	var mat: Dictionary = mat_var
	var cells_var: Variant = mat.get("cells")
	if not (cells_var is Dictionary):
		return
	var cells: Dictionary = cells_var
	for coord: String in ScreenplayModelCls.get_sorted_filled_coords(ch):
		var c_var: Variant = cells.get(coord)
		if not (c_var is Dictionary):
			continue
		var cell: Dictionary = c_var
		var beat_uid: String = str(cell.get("beat_uid", "")).strip_edges()
		if beat_uid.is_empty():
			continue
		var skey: String = make_script_key(ch_id, beat_uid)
		var notes_raw: String = str(cell.get("notes", ""))
		var notes_trim: String = notes_raw.strip_edges()
		var body_raw: String = _extract_script_raw(beat_scripts, skey)
		var body_trim: String = body_raw.strip_edges()
		if notes_trim.is_empty() and body_trim.is_empty():
			continue
		if notes_trim.is_empty():
			cell["notes"] = body_raw
		elif body_trim.is_empty():
			beat_scripts[skey] = notes_raw
		elif notes_trim != body_trim:
			if body_trim.contains(notes_trim):
				cell["notes"] = body_raw
			elif notes_trim.contains(body_trim):
				beat_scripts[skey] = notes_raw
			else:
				var merged: String = notes_trim + "\n\n" + body_trim
				cell["notes"] = merged
				beat_scripts[skey] = merged


## Returns raw script text string for `key` (supports String or Dict entries).
static func _extract_script_raw(beat_scripts: Dictionary, key: String) -> String:
	var entry_var: Variant = beat_scripts.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		return str(entry.get("fountain", entry.get("text", "")))
	if entry_var != null:
		return str(entry_var)
	return ""


## Formats beat titles for a single GDD matrix line.
static func _format_gdd_cell_text(
	cell: Dictionary,
	use_lang: String,
	is_ru: bool,
	beat_title_fn: Callable
) -> String:
	var custom_title: String = str(cell.get("custom_title", "")).strip_edges()
	var beat_labels: Array[String] = []
	for bid: int in ScreenplayModelCls.extract_beat_ids(cell):
		var b_title: String = (
			str(beat_title_fn.call(bid, use_lang))
			if beat_title_fn.is_valid() else "Beat #%d" % bid
		)
		beat_labels.append("#%d %s" % [bid, b_title])
	if not beat_labels.is_empty():
		var kgb_s: String = " + ".join(beat_labels)
		return kgb_s if custom_title.is_empty() else "%s [%s]" % [custom_title, kgb_s]
	return custom_title if not custom_title.is_empty() else (
		"Свой бит" if is_ru else "Custom Beat"
	)
