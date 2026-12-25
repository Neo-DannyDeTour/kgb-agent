## Importer for `.fountain`, `.fdx` screenplays, and `.md` outlines into ProjectSchema v2 projects.
class_name ScriptImporter
extends RefCounted

## Project schema helper preload for project/chapter creation and normalization.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Screenplay model helper preload for scene heading detection.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Final Draft codec preload for `.fdx` project import (acyclic).
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")

## Entity registry helper preload for initializing beat entity tags.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Post-generation extractor preload for non-destructive import entity proposals.
const PostGenExtractorCls = preload("res://scripts/data/post_gen_extractor.gd")


## Reads a `.fountain`, `.fdx`, or `.md` file and returns a preview/import result dictionary.
static func parse_file(file_path: String) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path(file_path.strip_edges())
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return {"ok": false, "error": "File not found"}
	var ext: String = abs_path.get_extension().to_lower()
	if ext != "fountain" and ext != "md" and ext != "fdx":
		return {"ok": false, "error": "Unsupported script format: .%s" % ext}
	var text: String = FileAccess.get_file_as_string(abs_path)
	var fallback_title: String = abs_path.get_file().get_basename().replace("_", " ").strip_edges()
	if fallback_title.is_empty():
		fallback_title = "Imported Project"
	var proj: Dictionary = {}
	if ext == "fdx":
		var fdx_parsed: Dictionary = FdxCodecCls.parse_fdx(text, fallback_title)
		if not bool(fdx_parsed.get("ok", false)):
			var err_out: Dictionary = {
				"ok": false,
				"error": str(fdx_parsed.get("error", "Failed to parse FDX")),
				"error_code": str(fdx_parsed.get("error_code", ""))
			}
			if fdx_parsed.has("error_args"):
				err_out["error_args"] = fdx_parsed["error_args"]
			return err_out
		proj = _build_project_from_fdx(fdx_parsed, fallback_title)
	elif ext == "fountain":
		proj = parse_fountain(text, fallback_title)
	else:
		proj = parse_markdown(text, fallback_title)
	var summaries: Array[String] = _build_chapter_summaries(proj)
	var proposals: Dictionary = extract_import_proposals(proj)
	return {
		"ok": true,
		"error": "",
		"format": ext,
		"title": str(proj.get("title", fallback_title)),
		"chapters_count": summaries.size(),
		"beats_count": ProjectSchemaCls.count_total_beats(proj),
		"media_count": 0,
		"chapter_summaries": summaries,
		"extraction_proposals": proposals,
		"project": proj
	}


## Extracts proposed characters, locations, and per-beat `entity_tags` from an imported project.
static func extract_import_proposals(project: Dictionary) -> Dictionary:
	return PostGenExtractorCls.extract_from_imported_project(project)


## Parses Fountain text into a normalized ProjectSchema v2 dictionary.
static func parse_fountain(text: String, fallback_title: String = "Imported Script") -> Dictionary:
	var lines: PackedStringArray = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var meta_res: Dictionary = _parse_fountain_title_page(lines, fallback_title)
	var title_page: Dictionary = meta_res["title_page"]
	var start_idx: int = int(meta_res["body_start"])
	var has_seq: bool = _has_seq_headings(lines, start_idx)
	var raw_chapters: Array[Dictionary] = _collect_fountain_chapters(lines, start_idx, has_seq)
	var proj_title: String = str(title_page.get("title", fallback_title)).strip_edges()
	if proj_title.is_empty():
		proj_title = fallback_title
	return _build_project_from_chapters(proj_title, title_page, raw_chapters)


## Converts a parsed `FdxCodec.parse_fdx` payload into a normalized ProjectSchema v2 dictionary.
static func _build_project_from_fdx(
	fdx_parsed: Dictionary,
	fallback_title: String = "Imported Script"
) -> Dictionary:
	var tp_var: Variant = fdx_parsed.get("title_page")
	var title_page: Dictionary = (
		tp_var if tp_var is Dictionary
		else {"title": fallback_title, "credit": "Written by", "author": "", "draft_date": ""}
	)
	var proj_title: String = str(title_page.get("title", fallback_title)).strip_edges()
	if proj_title.is_empty():
		proj_title = fallback_title
	var raw_chapters: Array[Dictionary] = []
	var fdx_chs_var: Variant = fdx_parsed.get("chapters")
	if fdx_chs_var is Array:
		for ch_var: Variant in (fdx_chs_var as Array):
			if not (ch_var is Dictionary):
				continue
			var ch_d: Dictionary = ch_var
			var out_beats: Array[Dictionary] = []
			var bs_var: Variant = ch_d.get("beats")
			if bs_var is Array:
				for b_var: Variant in (bs_var as Array):
					if not (b_var is Dictionary):
						continue
					var b_d: Dictionary = b_var
					var b_body: String = str(b_d.get("body", ""))
					var b_lines: Array[String] = []
					if not b_body.is_empty():
						for ln: String in b_body.split("\n"):
							b_lines.append(ln)
					out_beats.append({
						"seq_code": str(b_d.get("seq_code", "")),
						"title": str(b_d.get("title", "")),
						"lines": b_lines
					})
			raw_chapters.append({
				"title": str(ch_d.get("title", "Chapter %d" % (raw_chapters.size() + 1))),
				"beats": out_beats
			})
	return _build_project_from_chapters(proj_title, title_page, raw_chapters)


## Parses a Markdown outline or exported Markdown screenplay into a ProjectSchema v2 dictionary.
static func parse_markdown(text: String, fallback_title: String = "Imported Outline") -> Dictionary:
	var lines: PackedStringArray = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var meta: Dictionary = _scan_markdown_structure(lines, fallback_title)
	var proj_title: String = str(meta["title"])
	var chapter_level: int = int(meta["chapter_level"])
	var raw_chapters: Array[Dictionary] = _collect_markdown_chapters(lines, chapter_level)
	var title_page: Dictionary = {
		"title": proj_title,
		"credit": "Written by",
		"author": "",
		"draft_date": ""
	}
	return _build_project_from_chapters(proj_title, title_page, raw_chapters)


## Parses a `SEQ. <code> — <title>` heading line into `{seq_code, title}`.
static func parse_seq_heading(line: String) -> Dictionary:
	var trimmed: String = line.strip_edges()
	if not trimmed.to_upper().begins_with("SEQ."):
		return {"seq_code": "", "title": trimmed}
	var rest: String = trimmed.substr(4).strip_edges()
	if rest.is_empty():
		return {"seq_code": "", "title": ""}
	for sep: String in [" — ", "—", " – ", "–", " - ", ": ", ":"]:
		var idx: int = rest.find(sep)
		if idx > 0:
			var code: String = rest.substr(0, idx).strip_edges()
			var title: String = rest.substr(idx + sep.length()).strip_edges()
			return {"seq_code": code, "title": title}
	var space_idx: int = rest.find(" ")
	if space_idx > 0:
		return {
			"seq_code": rest.substr(0, space_idx).strip_edges(),
			"title": rest.substr(space_idx + 1).strip_edges()
		}
	return {"seq_code": rest, "title": ""}


## Extracts Fountain title page key-value lines (`Title:`, `Credit:`, `Author:`, `Draft date:`).
static func _parse_fountain_title_page(
	lines: PackedStringArray,
	fallback_title: String
) -> Dictionary:
	var tp: Dictionary = {
		"title": fallback_title,
		"credit": "Written by",
		"author": "",
		"draft_date": "",
		"source": "",
		"contact": "",
		"copyright": "",
		"notes": ""
	}
	var idx: int = 0
	var matched_any: bool = false
	while idx < lines.size():
		var trimmed: String = lines[idx].strip_edges()
		if trimmed.is_empty():
			if matched_any:
				idx += 1
				break
			idx += 1
			continue
		var colon: int = trimmed.find(":")
		if colon <= 0:
			break
		var key: String = trimmed.substr(0, colon).strip_edges().to_lower()
		var val: String = trimmed.substr(colon + 1).strip_edges()
		if key == "title":
			tp["title"] = val
			matched_any = true
		elif key == "credit":
			tp["credit"] = val
			matched_any = true
		elif key == "author" or key == "authors":
			tp["author"] = val
			matched_any = true
		elif key == "draft date" or key == "date":
			tp["draft_date"] = val
			matched_any = true
		elif key in ["source", "notes", "contact", "copyright"]:
			tp[key] = val
			matched_any = true
		else:
			break
		idx += 1
	return {"title_page": tp, "body_start": idx if matched_any else 0}


## Returns true if any line from `start_idx` onward starts with `SEQ.`.
static func _has_seq_headings(lines: PackedStringArray, start_idx: int) -> bool:
	for i: int in range(start_idx, lines.size()):
		if lines[i].strip_edges().to_upper().begins_with("SEQ."):
			return true
	return false


## Collects chapter and beat structures from Fountain body lines.
static func _collect_fountain_chapters(
	lines: PackedStringArray,
	start_idx: int,
	has_seq: bool
) -> Array[Dictionary]:
	var chapters: Array[Dictionary] = []
	var cur_ch: Dictionary = {}
	var cur_beat: Dictionary = {}
	for i: int in range(start_idx, lines.size()):
		var raw: String = lines[i]
		var trimmed: String = raw.strip_edges()
		if trimmed.begins_with("#") and not trimmed.begins_with("##"):
			var ch_title: String = trimmed.trim_prefix("#").strip_edges()
			cur_ch = _start_chapter(chapters, ch_title)
			cur_beat = {}
			continue
		if has_seq and trimmed.to_upper().begins_with("SEQ."):
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
			var parsed_seq: Dictionary = parse_seq_heading(trimmed)
			var seq_code: String = str(parsed_seq["seq_code"])
			var b_title: String = str(parsed_seq["title"])
			cur_beat = _start_beat(cur_ch, seq_code, b_title)
			continue
		if not has_seq and _is_non_seq_beat_boundary(trimmed):
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
			var beat_title: String = (
				trimmed.trim_prefix("##").strip_edges() if trimmed.begins_with("##") else trimmed
			)
			cur_beat = _start_beat(cur_ch, "", beat_title)
			if not trimmed.begins_with("##"):
				var b_lines: Array = cur_beat["lines"]
				b_lines.append(raw)
			continue
		if trimmed.is_empty() and cur_beat.is_empty():
			continue
		if cur_ch.is_empty():
			cur_ch = _start_chapter(chapters, "Chapter 1")
		if cur_beat.is_empty():
			cur_beat = _start_beat(cur_ch, "", "Opening Beat")
		var beat_lines: Array = cur_beat["lines"]
		beat_lines.append(raw)
	return chapters


## Returns true if `trimmed` starts a new beat in a Fountain script without `SEQ.` headings.
static func _is_non_seq_beat_boundary(trimmed: String) -> bool:
	if trimmed.begins_with("##"):
		return true
	return ScreenplayModelCls._is_scene_heading(trimmed)


## Determines project title and chapter heading level (`1` for `#`, `2` for `##`) in Markdown.
static func _scan_markdown_structure(
	lines: PackedStringArray,
	fallback_title: String
) -> Dictionary:
	var h1_count: int = 0
	var h2_count: int = 0
	var first_h1: String = ""
	for line: String in lines:
		var t: String = line.strip_edges()
		if t.begins_with("# ") and not t.begins_with("##"):
			h1_count += 1
			if first_h1.is_empty():
				first_h1 = t.substr(2).strip_edges()
		elif t.begins_with("## ") and not t.begins_with("###"):
			h2_count += 1
	if h1_count == 1 and h2_count >= 1:
		return {"title": first_h1, "chapter_level": 2}
	var title: String = first_h1 if (h1_count == 1 and not first_h1.is_empty()) else fallback_title
	return {"title": title, "chapter_level": 1}


## Collects chapters and beats from Markdown lines, stripping fenced code markers.
static func _collect_markdown_chapters(
	lines: PackedStringArray,
	chapter_level: int
) -> Array[Dictionary]:
	var chapters: Array[Dictionary] = []
	var cur_ch: Dictionary = {}
	var cur_beat: Dictionary = {}
	var in_fence: bool = false
	for raw: String in lines:
		var trimmed: String = raw.strip_edges()
		if trimmed.begins_with("```"):
			in_fence = not in_fence
			continue
		if not in_fence:
			var h_lvl: int = _heading_level(trimmed)
			if h_lvl == 1 and chapter_level == 2:
				continue
			if h_lvl == chapter_level:
				cur_ch = _start_chapter(chapters, trimmed.substr(h_lvl).strip_edges())
				cur_beat = {}
				continue
			if h_lvl >= chapter_level + 1:
				if cur_ch.is_empty():
					cur_ch = _start_chapter(chapters, "Chapter 1")
				var heading_text: String = trimmed.substr(h_lvl).strip_edges()
				if heading_text.to_upper().begins_with("SEQ."):
					var ps: Dictionary = parse_seq_heading(heading_text)
					cur_beat = _start_beat(cur_ch, str(ps["seq_code"]), str(ps["title"]))
				else:
					cur_beat = _start_beat(cur_ch, "", heading_text)
				continue
			if trimmed.to_upper().begins_with("SEQ."):
				if cur_ch.is_empty():
					cur_ch = _start_chapter(chapters, "Chapter 1")
				var ps2: Dictionary = parse_seq_heading(trimmed)
				cur_beat = _start_beat(cur_ch, str(ps2["seq_code"]), str(ps2["title"]))
				continue
			if _is_markdown_beat_bullet(trimmed) and cur_beat.is_empty():
				if cur_ch.is_empty():
					cur_ch = _start_chapter(chapters, "Chapter 1")
				var bullet_beat: Dictionary = _parse_markdown_bullet(trimmed)
				cur_beat = _start_beat(
					cur_ch, str(bullet_beat["seq_code"]), str(bullet_beat["title"])
				)
				var b_note: String = str(bullet_beat["body"]).strip_edges()
				if not b_note.is_empty():
					var bl: Array = cur_beat["lines"]
					bl.append(b_note)
				cur_beat = {}
				continue
		if trimmed.is_empty() and cur_beat.is_empty():
			continue
		if cur_ch.is_empty():
			cur_ch = _start_chapter(chapters, "Chapter 1")
		if cur_beat.is_empty():
			cur_beat = _start_beat(cur_ch, "", "Beat 1")
		var beat_lines: Array = cur_beat["lines"]
		beat_lines.append(raw)
	return chapters


## Converts parsed chapter/beat structures into a normalized ProjectSchema v2 dictionary.
static func _build_project_from_chapters(
	title: String,
	title_page: Dictionary,
	raw_chapters: Array[Dictionary],
	out_proposals: Dictionary = {}
) -> Dictionary:
	var first_title: String = "Chapter 1"
	if not raw_chapters.is_empty():
		first_title = str(raw_chapters[0].get("title", "Chapter 1"))
	var project: Dictionary = ProjectSchemaCls.create_game_project(
		"", title, first_title, 3, 3, 4, ""
	)
	var scr: Dictionary = project["script"]
	scr["title_page"] = title_page.duplicate(true)
	var beat_scripts: Dictionary = scr["beat_scripts"]
	var out_chapters: Array = []
	for ch_idx: int in range(raw_chapters.size()):
		var raw_ch: Dictionary = raw_chapters[ch_idx]
		var ch_num: int = ch_idx + 1
		var ch_id: String = "ch_1" if ch_num == 1 else "ch_%d" % ch_num
		var raw_beats: Array = raw_ch.get("beats", [])
		var act_count: int = 3
		var cols_per_act: int = 3
		var rows: int = maxi(4, ceili(float(raw_beats.size()) / float(act_count * cols_per_act)))
		var ch: Dictionary = ProjectSchemaCls.create_chapter(
			ch_num, str(raw_ch.get("title", "Chapter %d" % ch_num)),
			act_count, cols_per_act, rows, "", ch_id
		)
		var mat: Dictionary = ch["matrix"]
		var cells: Dictionary = mat["cells"]
		var cells_per_act: int = rows * cols_per_act
		for b_idx: int in range(raw_beats.size()):
			var rb: Dictionary = raw_beats[b_idx]
			var act_i: int = mini(b_idx / cells_per_act, act_count - 1)
			var rem: int = b_idx % cells_per_act
			var coord: String = "a%d_r%d_c%d" % [act_i, rem / cols_per_act, rem % cols_per_act]
			var beat_uid: String = ProjectSchemaCls.next_beat_uid(project)
			var body_lines: Array = rb.get("lines", [])
			var body: String = _join_and_trim_lines(body_lines)
			var seq_code: String = str(rb.get("seq_code", "")).strip_edges()
			var custom_title: String = str(rb.get("title", "")).strip_edges()
			if custom_title.is_empty() and body.is_empty():
				custom_title = "Beat %d" % (b_idx + 1)
			cells[coord] = {
				"beat_uid": beat_uid,
				"seq_code": seq_code,
				"custom_title": custom_title,
				"beat_ids": [],
				"notes": body,
				"entity_tags": EntityRegistryCls.make_empty_entity_tags(),
				"locked": false,
				"is_custom": true
			}
			if not body.is_empty():
				beat_scripts[ProjectSchemaCls.make_script_key(ch_id, beat_uid)] = body
		out_chapters.append(ch)
	if not out_chapters.is_empty():
		project["chapters"] = out_chapters
		var first_ch: Dictionary = out_chapters[0]
		project["active_chapter_id"] = str(first_ch.get("id", "ch_1"))
	var normalized: Dictionary = ProjectSchemaCls.normalize_project(project)
	var extracted: Dictionary = PostGenExtractorCls.extract_from_imported_project(normalized)
	for k_var: Variant in extracted.keys():
		out_proposals[k_var] = extracted[k_var]
	return normalized


## Appends a new chapter accumulator to `chapters` and returns it.
static func _start_chapter(chapters: Array[Dictionary], raw_title: String) -> Dictionary:
	var clean: String = raw_title.strip_edges()
	if clean.is_empty():
		clean = "Chapter %d" % (chapters.size() + 1)
	var ch: Dictionary = {"title": clean, "beats": []}
	chapters.append(ch)
	return ch


## Appends a new beat accumulator to `chapter["beats"]` and returns it.
static func _start_beat(chapter: Dictionary, seq_code: String, title: String) -> Dictionary:
	var beat: Dictionary = {
		"seq_code": seq_code.strip_edges(),
		"title": title.strip_edges(),
		"lines": []
	}
	var beats_arr: Array = chapter["beats"]
	beats_arr.append(beat)
	return beat


## Returns Markdown heading level (`1..6`) or `0` if `trimmed` is not a `# ` heading.
static func _heading_level(trimmed: String) -> int:
	var lvl: int = 0
	while lvl < trimmed.length() and lvl < 6 and trimmed.substr(lvl, 1) == "#":
		lvl += 1
	if lvl > 0 and lvl < trimmed.length() and trimmed.substr(lvl, 1) == " ":
		return lvl
	return 0


## Returns true if `trimmed` is a top-level Markdown bullet (`- ` or `* `).
static func _is_markdown_beat_bullet(trimmed: String) -> bool:
	return (trimmed.begins_with("- ") or trimmed.begins_with("* ")) and trimmed.length() > 2


## Parses a Markdown bullet line into `{seq_code, title, body}`.
static func _parse_markdown_bullet(trimmed: String) -> Dictionary:
	var text: String = trimmed.substr(2).strip_edges()
	var seq_code: String = ""
	if text.begins_with("**[SEQ. "):
		var close_b: int = text.find("]**")
		if close_b > 8:
			var tag_inner: String = text.substr(8, close_b - 8).strip_edges()
			var sp: int = tag_inner.find(" ")
			seq_code = tag_inner.substr(0, sp) if sp > 0 else tag_inner
			text = text.substr(close_b + 3).strip_edges()
	for sep: String in [" — ", " - ", ": "]:
		var idx: int = text.find(sep)
		if idx > 0:
			return {
				"seq_code": seq_code,
				"title": text.substr(0, idx).strip_edges(),
				"body": text.substr(idx + sep.length()).strip_edges()
			}
	return {"seq_code": seq_code, "title": text, "body": ""}


## Joins accumulated lines and strips leading/trailing blank lines.
static func _join_and_trim_lines(lines_arr: Array) -> String:
	var packed: PackedStringArray = PackedStringArray()
	for item: Variant in lines_arr:
		packed.append(str(item))
	return "\n".join(packed).strip_edges()


## Builds concise human-readable chapter summary lines for import preview dialogs.
static func _build_chapter_summaries(project: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return out
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_title: String = str(ch.get("title", "Chapter"))
		var mat_var: Variant = ch.get("matrix")
		var mat: Dictionary = mat_var if mat_var is Dictionary else {}
		var cells_var: Variant = mat.get("cells")
		var cells: Dictionary = cells_var if cells_var is Dictionary else {}
		out.append("%s (%d)" % [ch_title, cells.size()])
	return out
