## Importer for `.fdx`, `.fountain`, and `.md` scripts into ProjectSchema v2 projects.
class_name ScriptImporter
extends RefCounted

## Entity registry helper preload for normalizing imported entity tags.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Native Final Draft `.fdx` XML codec preload.
const FdxCodecCls = preload("res://scripts/data/fdx_codec.gd")

## Project schema helper preload for project/chapter creation and normalization.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Screenplay model helper preload for scene heading detection.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Fountain 1.1 note prefixes emitted by KGB Agent for lossless round-trip.
const NOTE_CHAPTER_PREFIX: String = "[[kgb:chapter "
const NOTE_BEAT_PREFIX: String = "[[kgb:beat "


## Reads a `.fdx`, `.fountain`, or `.md` file and returns a preview/import result dictionary.
static func parse_file(file_path: String) -> Dictionary:
	var abs_path: String = ProjectSettings.globalize_path(file_path.strip_edges())
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return {"ok": false, "error": "File not found"}
	var ext: String = abs_path.get_extension().to_lower()
	if ext != "fdx" and ext != "fountain" and ext != "md":
		return {"ok": false, "error": "Unsupported script format: .%s" % ext}
	var text: String = FileAccess.get_file_as_string(abs_path)
	var fallback_title: String = abs_path.get_file().get_basename().replace("_", " ").strip_edges()
	if fallback_title.is_empty():
		fallback_title = "Imported Project"
	var proj: Dictionary = {}
	if ext == "fdx":
		var fdx_res: Dictionary = FdxCodecCls.parse_fdx_result(text, fallback_title)
		if not bool(fdx_res.get("ok", false)):
			return {"ok": false, "error": str(fdx_res.get("error", "Invalid FDX file"))}
		var fdx_proj_var: Variant = fdx_res.get("project")
		proj = fdx_proj_var if fdx_proj_var is Dictionary else {}
	elif ext == "fountain":
		proj = parse_fountain(text, fallback_title)
	else:
		proj = parse_markdown(text, fallback_title)
	var summaries: Array[String] = _build_chapter_summaries(proj)
	return {
		"ok": true,
		"error": "",
		"format": ext,
		"title": str(proj.get("title", fallback_title)),
		"chapters_count": summaries.size(),
		"beats_count": ProjectSchemaCls.count_total_beats(proj),
		"media_count": 0,
		"chapter_summaries": summaries,
		"project": proj
	}


## Parses Final Draft `.fdx` XML into a normalized ProjectSchema v2 dictionary.
static func parse_fdx(text: String, fallback_title: String = "Imported Script") -> Dictionary:
	return FdxCodecCls.parse_fdx(text, fallback_title)


## Parses Final Draft `.fdx` XML and returns `{ok, error, project}`.
static func parse_fdx_result(
	text: String,
	fallback_title: String = "Imported Script"
) -> Dictionary:
	return FdxCodecCls.parse_fdx_result(text, fallback_title)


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


## Extracts Fountain 1.1 title page key-value lines including source, notes, contact, copyright.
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
		"notes": "",
		"contact": "",
		"copyright": ""
	}
	var idx: int = 0
	var matched_any: bool = false
	var last_key: String = ""
	while idx < lines.size():
		var raw: String = lines[idx]
		var trimmed: String = raw.strip_edges()
		if trimmed.is_empty():
			if matched_any:
				idx += 1
				break
			idx += 1
			continue
		if matched_any and not last_key.is_empty() and (raw.begins_with("   ") or raw.begins_with("\t")):
			var prev_val: String = str(tp.get(last_key, ""))
			tp[last_key] = trimmed if prev_val.is_empty() else "%s\n%s" % [prev_val, trimmed]
			idx += 1
			continue
		var colon: int = trimmed.find(":")
		if colon <= 0:
			break
		var key: String = trimmed.substr(0, colon).strip_edges().to_lower()
		var val: String = trimmed.substr(colon + 1).strip_edges()
		var mapped: String = _map_title_page_key(key)
		if mapped.is_empty():
			break
		tp[mapped] = val
		last_key = mapped
		matched_any = true
		idx += 1
	return {"title_page": tp, "body_start": idx if matched_any else 0}


## Maps a Fountain 1.1 title-page key name to its normalized `title_page` dictionary key.
static func _map_title_page_key(key: String) -> String:
	match key:
		"title":
			return "title"
		"credit":
			return "credit"
		"author", "authors":
			return "author"
		"draft date", "date":
			return "draft_date"
		"source":
			return "source"
		"notes":
			return "notes"
		"contact":
			return "contact"
		"copyright":
			return "copyright"
	return ""


## Returns true if any line from `start_idx` onward starts with `SEQ.` or `## SEQ.`.
static func _has_seq_headings(lines: PackedStringArray, start_idx: int) -> bool:
	for i: int in range(start_idx, lines.size()):
		var up: String = lines[i].strip_edges().to_upper()
		if up.begins_with("SEQ.") or up.begins_with("## SEQ."):
			return true
	return false


## Collects chapter and beat structures from Fountain 1.1 body lines and `[[kgb:...]]` notes.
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
		if _is_legacy_entity_tag_line(trimmed):
			continue
		if _try_apply_kgb_note(trimmed, cur_ch, cur_beat):
			continue
		if trimmed.begins_with("#") and not trimmed.begins_with("##"):
			var ch_title: String = trimmed.trim_prefix("#").strip_edges()
			cur_ch = _start_chapter(chapters, ch_title)
			cur_beat = {}
			continue
		if has_seq and _is_seq_line(trimmed):
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
			var seq_raw: String = (
				trimmed.trim_prefix("##").strip_edges() if trimmed.begins_with("##") else trimmed
			)
			var parsed_seq: Dictionary = parse_seq_heading(seq_raw)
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
		if not cur_beat.is_empty() and ScreenplayModelCls.is_synopsis(trimmed):
			var b_lines_cur: Array = cur_beat["lines"]
			if b_lines_cur.is_empty() and str(cur_beat.get("synopsis", "")).is_empty():
				cur_beat["synopsis"] = trimmed.trim_prefix("=").strip_edges()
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


## Returns true if `trimmed` is a `SEQ.` or Fountain 1.1 `## SEQ.` beat header.
static func _is_seq_line(trimmed: String) -> bool:
	var up: String = trimmed.to_upper()
	return up.begins_with("SEQ.") or up.begins_with("## SEQ.")


## Returns true if `trimmed` is a legacy `# <type>:<slug>` entity tag line (not a chapter header).
static func _is_legacy_entity_tag_line(trimmed: String) -> bool:
	if not trimmed.begins_with("# ") or trimmed.begins_with("##"):
		return false
	var rest: String = trimmed.substr(2).strip_edges()
	if rest.is_empty():
		return false
	var space_idx: int = rest.find(" ")
	var first_tok: String = rest.substr(0, space_idx) if space_idx > 0 else rest
	var colon_idx: int = first_tok.find(":")
	if colon_idx <= 0 or colon_idx >= first_tok.length() - 1:
		return false
	var left: String = first_tok.substr(0, colon_idx)
	var right: String = first_tok.substr(colon_idx + 1)
	for j: int in range(left.length()):
		var ch: String = left.substr(j, 1)
		var is_alpha: bool = (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z")
		if not is_alpha and ch != "_":
			return false
	for k: int in range(right.length()):
		var rch: String = right.substr(k, 1)
		var is_ok: bool = (
			(rch >= "a" and rch <= "z") or (rch >= "A" and rch <= "Z")
			or (rch >= "0" and rch <= "9") or rch == "_" or rch == "-"
		)
		if not is_ok:
			return false
	return true


## Parses `[[kgb:chapter {...}]]` or `[[kgb:beat {...}]]` notes into active accumulators.
static func _try_apply_kgb_note(
	trimmed: String,
	cur_ch: Dictionary,
	cur_beat: Dictionary
) -> bool:
	if not trimmed.ends_with("]]"):
		return false
	if trimmed.begins_with(NOTE_CHAPTER_PREFIX):
		var raw_json: String = trimmed.substr(
			NOTE_CHAPTER_PREFIX.length(),
			trimmed.length() - NOTE_CHAPTER_PREFIX.length() - 2
		).strip_edges()
		var parsed: Variant = JSON.parse_string(raw_json)
		if parsed is Dictionary and not cur_ch.is_empty():
			var meta: Dictionary = parsed
			for k: String in ["id", "chapter_num", "act_count", "cols_per_act", "rows"]:
				if meta.has(k):
					cur_ch[k] = meta[k]
		return true
	if trimmed.begins_with(NOTE_BEAT_PREFIX):
		var raw_json2: String = trimmed.substr(
			NOTE_BEAT_PREFIX.length(),
			trimmed.length() - NOTE_BEAT_PREFIX.length() - 2
		).strip_edges()
		var parsed2: Variant = JSON.parse_string(raw_json2)
		if parsed2 is Dictionary and not cur_beat.is_empty():
			var bmeta: Dictionary = parsed2
			for k: String in [
				"beat_uid", "seq_code", "custom_title", "act", "row", "col",
				"beat_ids", "locked", "synopsis", "entity_tags", "tags", "links", "color_tag"
			]:
				if bmeta.has(k):
					cur_beat[k] = bmeta[k]
		return true
	return false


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
	raw_chapters: Array[Dictionary]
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
	var max_uid_num: int = 0
	for ch_idx: int in range(raw_chapters.size()):
		var raw_ch: Dictionary = raw_chapters[ch_idx]
		var ch_num: int = maxi(1, int(raw_ch.get("chapter_num", ch_idx + 1)))
		var ch_id: String = str(raw_ch.get("id", "")).strip_edges()
		if ch_id.is_empty():
			ch_id = "ch_1" if ch_num == 1 else "ch_%d" % ch_num
		var raw_beats: Array = raw_ch.get("beats", [])
		var dims: Vector3i = _compute_chapter_dims(raw_ch, raw_beats)
		var ch: Dictionary = ProjectSchemaCls.create_chapter(
			ch_num, str(raw_ch.get("title", "Chapter %d" % ch_num)),
			dims.x, dims.y, dims.z, "", ch_id
		)
		var mat: Dictionary = ch["matrix"]
		var cells: Dictionary = mat["cells"]
		var cells_per_act: int = dims.z * dims.y
		for b_idx: int in range(raw_beats.size()):
			var rb: Dictionary = raw_beats[b_idx]
			var coord: String = _resolve_beat_coord(rb, b_idx, dims, cells_per_act, cells)
			var beat_uid: String = str(rb.get("beat_uid", "")).strip_edges()
			if beat_uid.is_empty():
				beat_uid = ProjectSchemaCls.next_beat_uid(project)
			else:
				max_uid_num = maxi(max_uid_num, _extract_uid_num(beat_uid))
			var body_lines: Array = rb.get("lines", [])
			var body: String = _join_and_trim_lines(body_lines)
			var seq_code: String = str(rb.get("seq_code", "")).strip_edges()
			var custom_title: String = str(
				rb.get("custom_title", rb.get("title", ""))
			).strip_edges()
			var beat_ids: Array[int] = _to_int_array(rb.get("beat_ids"))
			if custom_title.is_empty() and body.is_empty() and beat_ids.is_empty():
				custom_title = "Beat %d" % (b_idx + 1)
			var cell: Dictionary = {
				"beat_uid": beat_uid,
				"seq_code": seq_code,
				"custom_title": custom_title,
				"beat_ids": beat_ids,
				"notes": body,
				"locked": bool(rb.get("locked", false)),
				"is_custom": beat_ids.is_empty()
			}
			if rb.has("synopsis"):
				cell["synopsis"] = str(rb.get("synopsis", ""))
			if rb.has("entity_tags"):
				cell["entity_tags"] = EntityRegistryCls.normalize_entity_tags(
					rb.get("entity_tags")
				)
			if rb.has("tags") and rb.get("tags") is Array:
				cell["tags"] = (rb.get("tags") as Array).duplicate(true)
			if rb.has("links") and rb.get("links") is Array:
				cell["links"] = (rb.get("links") as Array).duplicate(true)
			var ctag: String = str(rb.get("color_tag", "")).strip_edges()
			if not ctag.is_empty():
				cell["color_tag"] = ctag
			cells[coord] = cell
			if not body.is_empty():
				beat_scripts[ProjectSchemaCls.make_script_key(ch_id, beat_uid)] = body
		out_chapters.append(ch)
	if max_uid_num >= int(project.get("beat_uid_seq", 1)):
		project["beat_uid_seq"] = max_uid_num + 1
	if not out_chapters.is_empty():
		project["chapters"] = out_chapters
		var first_ch: Dictionary = out_chapters[0]
		project["active_chapter_id"] = str(first_ch.get("id", "ch_1"))
	return ProjectSchemaCls.normalize_project(project)


## Merges revised beat script text from `imported_project` into `active_project` non-destructively.
static func merge_imported_into_project(
	active_project: Dictionary,
	imported_project: Dictionary
) -> Dictionary:
	if active_project.is_empty() or imported_project.is_empty():
		return {
			"ok": false, "matched_count": 0, "updated_count": 0,
			"unmatched_count": 0, "total_imported": 0
		}
	var by_uid: Dictionary = {}
	var by_ch_seq: Dictionary = {}
	var by_seq: Dictionary = {}
	var seq_counts: Dictionary = {}
	var chapters_var: Variant = active_project.get("chapters")
	if chapters_var is Array:
		for ch_var: Variant in chapters_var as Array:
			if not (ch_var is Dictionary):
				continue
			var ch: Dictionary = ch_var
			var ch_id: String = str(ch.get("id", ""))
			var mat_var: Variant = ch.get("matrix")
			if not (mat_var is Dictionary):
				continue
			var cells_var: Variant = (mat_var as Dictionary).get("cells")
			if not (cells_var is Dictionary):
				continue
			var cells: Dictionary = cells_var
			for coord_var: Variant in cells.keys():
				var cell_var: Variant = cells.get(coord_var)
				if not (cell_var is Dictionary):
					continue
				var cell: Dictionary = cell_var
				var buid: String = str(cell.get("beat_uid", "")).strip_edges()
				var scode: String = str(cell.get("seq_code", "")).strip_edges()
				var rec: Dictionary = {"chapter_id": ch_id, "cell": cell, "beat_uid": buid}
				if not buid.is_empty():
					by_uid[buid] = rec
				if not scode.is_empty():
					by_ch_seq["%s::%s" % [ch_id, scode]] = rec
					seq_counts[scode] = int(seq_counts.get(scode, 0)) + 1
					by_seq[scode] = rec
	var scr_var: Variant = active_project.get("script")
	if not (scr_var is Dictionary):
		active_project["script"] = ProjectSchemaCls.make_default_script(
			str(active_project.get("title", ""))
		)
	var active_scr: Dictionary = active_project["script"]
	if not (active_scr.get("beat_scripts") is Dictionary):
		active_scr["beat_scripts"] = {}
	var active_bs: Dictionary = active_scr["beat_scripts"]
	var imp_scr_var: Variant = imported_project.get("script")
	var imp_bs: Dictionary = (
		(imp_scr_var as Dictionary).get("beat_scripts", {})
		if imp_scr_var is Dictionary and (imp_scr_var as Dictionary).get("beat_scripts") is Dictionary
		else {}
	)
	var imp_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		imported_project, ""
	)
	var matched: int = 0
	var updated: int = 0
	var unmatched: int = 0
	for ib: Dictionary in imp_beats:
		var ib_uid: String = str(ib.get("beat_uid", "")).strip_edges()
		var ib_ch: String = str(ib.get("chapter_id", "")).strip_edges()
		var ib_seq: String = str(ib.get("seq_code", "")).strip_edges()
		var target_rec: Dictionary = {}
		if not ib_uid.is_empty() and by_uid.has(ib_uid):
			target_rec = by_uid[ib_uid]
		elif not ib_seq.is_empty() and by_ch_seq.has("%s::%s" % [ib_ch, ib_seq]):
			target_rec = by_ch_seq["%s::%s" % [ib_ch, ib_seq]]
		elif not ib_seq.is_empty() and int(seq_counts.get(ib_seq, 0)) == 1 and by_seq.has(ib_seq):
			target_rec = by_seq[ib_seq]
		if target_rec.is_empty():
			unmatched += 1
			continue
		matched += 1
		var imp_key: String = ProjectSchemaCls.make_script_key(ib_ch, ib_uid)
		var new_body: String = str(imp_bs.get(imp_key, "")).strip_edges()
		if new_body.is_empty():
			new_body = str(ib.get("notes", "")).strip_edges()
		var t_ch: String = str(target_rec["chapter_id"])
		var t_uid: String = str(target_rec["beat_uid"])
		var t_cell: Dictionary = target_rec["cell"]
		var t_key: String = ProjectSchemaCls.make_script_key(t_ch, t_uid)
		var old_body: String = str(active_bs.get(t_key, t_cell.get("notes", ""))).strip_edges()
		if new_body != old_body:
			active_bs[t_key] = new_body
			t_cell["notes"] = new_body
			updated += 1
	return {
		"ok": true,
		"matched_count": matched,
		"updated_count": updated,
		"unmatched_count": unmatched,
		"total_imported": imp_beats.size()
	}


## Computes `(act_count, cols_per_act, rows)` covering recorded dims and beat coordinates.
static func _compute_chapter_dims(raw_ch: Dictionary, raw_beats: Array) -> Vector3i:
	var act_count: int = clampi(int(raw_ch.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(raw_ch.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(4, int(raw_ch.get("rows", 4)))
	for b_var: Variant in raw_beats:
		if b_var is Dictionary:
			var rb: Dictionary = b_var
			var a: int = int(rb.get("act", -1))
			var r: int = int(rb.get("row", -1))
			var c: int = int(rb.get("col", -1))
			if a >= 0:
				act_count = clampi(maxi(act_count, a + 1), 1, 5)
			if c >= 0:
				cols_per_act = clampi(maxi(cols_per_act, c + 1), 1, 6)
			if r >= 0:
				rows = maxi(rows, r + 1)
	var min_rows: int = ceili(float(raw_beats.size()) / float(act_count * cols_per_act))
	rows = maxi(rows, min_rows)
	return Vector3i(act_count, cols_per_act, rows)


## Resolves target matrix coordinate using recorded `(act, row, col)` or linear fallback.
static func _resolve_beat_coord(
	rb: Dictionary,
	b_idx: int,
	dims: Vector3i,
	cells_per_act: int,
	cells: Dictionary
) -> String:
	var a: int = int(rb.get("act", -1))
	var r: int = int(rb.get("row", -1))
	var c: int = int(rb.get("col", -1))
	if a >= 0 and r >= 0 and c >= 0:
		var cand: String = "a%d_r%d_c%d" % [a, r, c]
		if not cells.has(cand):
			return cand
	var act_i: int = mini(b_idx / cells_per_act, dims.x - 1)
	var rem: int = b_idx % cells_per_act
	var linear: String = "a%d_r%d_c%d" % [act_i, rem / dims.y, rem % dims.y]
	var probe: int = b_idx
	while cells.has(linear) and probe < dims.x * cells_per_act:
		probe += 1
		act_i = mini(probe / cells_per_act, dims.x - 1)
		rem = probe % cells_per_act
		linear = "a%d_r%d_c%d" % [act_i, rem / dims.y, rem % dims.y]
	return linear


## Extracts numeric suffix from `b_<n>` beat UIDs to keep `beat_uid_seq` monotonic.
static func _extract_uid_num(beat_uid: String) -> int:
	if beat_uid.begins_with("b_"):
		var rest: String = beat_uid.substr(2)
		if rest.is_valid_int():
			return rest.to_int()
	return 0


## Converts a Variant array into a typed `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		for item: Variant in value as Array:
			var bid: int = int(item)
			if bid > 0:
				out.append(bid)
	return out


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
