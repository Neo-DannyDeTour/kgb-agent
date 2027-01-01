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

## One-Page GDD H1 title suffixes emitted by ProjectSchema (EN/RU).
const GDD_TITLE_SUFFIXES: Array[String] = [
	" — One-Page GDD",
	" — Одностраничный GDD"
]

## Lowercased EN/RU One-Page GDD section headings skipped during Markdown chapter collection.
const ONE_PAGE_GDD_SKIP_HEADINGS: Array[String] = [
	"one-page gdd",
	"одностраничный gdd",
	"metadata",
	"метаданные",
	"executive pitch",
	"краткий питч",
	"unique selling points (usps)",
	"уникальные особенности (usp)",
	"core gameplay loop",
	"базовый игровой цикл",
	"mechanics & tools",
	"механики и инструменты",
	"locations & spatial flow",
	"локации и поток пространства",
	"encounters & boss",
	"столкновения и босс",
	"story & beats",
	"сюжет и биты",
	"objectives & player agency",
	"цели и свобода игрока",
	"presentation & scope",
	"презентация и рамки скоупа",
	"reference art",
	"референс-арт"
]

## Top-level GDD metadata bullet prefixes emitted before the first `##` heading.
const TOP_GDD_META_PREFIXES: Array[String] = [
	"**Updated**:",
	"**Chapters**:",
	"**Обновлён**:",
	"**Глав**:"
]

## Chapter-level GDD metadata bullet prefixes to skip inside chapters.
const CHAPTER_SKIP_META_PREFIXES: Array[String] = [
	"**Framework**:",
	"**Макроструктура**:",
	"**Propp Formula**:",
	"**Формула Проппа**:"
]

## Chapter-level GDD mission bullet prefixes whose values populate `chapter["mission"]`.
const CHAPTER_MISSION_PREFIXES: Array[String] = [
	"**Mission**:",
	"**Миссия**:"
]

## Localized empty-cell placeholder lines emitted by One-Page GDD export.
const EMPTY_CELL_PLACEHOLDERS: Array[String] = [
	"_(No beats placed.)_",
	"_(Ячейки пусты.)_"
]

## Known credit prefixes used in italic screenplay title-page lines.
const CREDIT_PREFIXES: Array[String] = [
	"Written by ",
	"Screenplay by ",
	"Story by ",
	"By ",
	"Автор: ",
	"Автор ",
	"Сценарий: ",
	"Сценарий "
]


## Reads a `.fountain`, `.fdx`, or `.md` file and returns a preview/import result dictionary.
static func parse_file(file_path: String, include_proposals: bool = true) -> Dictionary:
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
	var proposals: Dictionary = extract_import_proposals(proj) if include_proposals else {}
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
	var parsed: Dictionary = ScreenplayModelCls.parse_fountain_import(text, fallback_title)
	var tp_var: Variant = parsed.get("title_page")
	var title_page: Dictionary = tp_var if tp_var is Dictionary else {
		"title": fallback_title,
		"credit": "Written by",
		"author": "",
		"draft_date": ""
	}
	var raw_chapters: Array[Dictionary] = []
	var chapters_var: Variant = parsed.get("chapters")
	if chapters_var is Array:
		for ch_var: Variant in (chapters_var as Array):
			if ch_var is Dictionary:
				raw_chapters.append(ch_var as Dictionary)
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
					out_beats.append({
						"seq_code": str(b_d.get("seq_code", "")),
						"title": str(b_d.get("title", "")),
						"body": str(b_d.get("body", "")),
						"synopsis": str(b_d.get("synopsis", "")),
						"entity_tag_line": str(b_d.get("entity_tag_line", ""))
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
	var title_page: Dictionary = _extract_markdown_title_page(lines, proj_title, chapter_level)
	var collected: Dictionary = _collect_markdown_chapters(lines, chapter_level)
	var raw_chapters: Array[Dictionary] = collected["chapters"]
	var premise: String = str(collected.get("premise", ""))
	return _build_project_from_chapters(proj_title, title_page, raw_chapters, premise)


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


## Determines project title and chapter heading level (`1` for `#`, `2` for `##`) in Markdown.
static func _scan_markdown_structure(
	lines: PackedStringArray,
	fallback_title: String
) -> Dictionary:
	var h1_count: int = 0
	var h2_count: int = 0
	var first_h1: String = ""
	var in_fence: bool = false
	for line: String in lines:
		var t: String = line.strip_edges()
		if t.begins_with("```"):
			in_fence = not in_fence
			continue
		if in_fence or _is_entity_tag_line(t):
			continue
		if t.begins_with("# ") and not t.begins_with("##"):
			h1_count += 1
			if first_h1.is_empty():
				first_h1 = _strip_gdd_title_suffix(t.substr(2).strip_edges())
		elif t.begins_with("## ") and not t.begins_with("###"):
			h2_count += 1
	if h1_count == 1 and h2_count >= 1:
		var clean_h1: String = first_h1 if not first_h1.is_empty() else fallback_title
		return {"title": clean_h1, "chapter_level": 2}
	var title: String = first_h1 if (h1_count == 1 and not first_h1.is_empty()) else fallback_title
	return {"title": title, "chapter_level": 1}


## Strips One-Page GDD suffix (`— One-Page GDD` / `— Одностраничный GDD`) from an H1 title.
static func _strip_gdd_title_suffix(raw_title: String) -> String:
	var clean: String = raw_title.strip_edges()
	for suffix: String in GDD_TITLE_SUFFIXES:
		if clean.ends_with(suffix):
			return clean.substr(0, clean.length() - suffix.length()).strip_edges()
	return clean


## Extracts italic credit/author and draft_date lines between `# Title` and the first `##` heading.
static func _extract_markdown_title_page(
	lines: PackedStringArray,
	proj_title: String,
	chapter_level: int
) -> Dictionary:
	var tp: Dictionary = {
		"title": proj_title,
		"credit": "Written by",
		"author": "",
		"draft_date": ""
	}
	if chapter_level != 2:
		return tp
	var italics: Array[String] = []
	var seen_h1: bool = false
	var in_fence: bool = false
	for raw: String in lines:
		var trimmed: String = raw.strip_edges()
		if trimmed.begins_with("```"):
			in_fence = not in_fence
			continue
		if in_fence:
			continue
		var h_lvl: int = _heading_level(trimmed)
		if h_lvl == 1 and not seen_h1:
			seen_h1 = true
			continue
		if h_lvl >= 2:
			break
		if seen_h1 and _is_italic_line(trimmed):
			italics.append(trimmed.substr(1, trimmed.length() - 2).strip_edges())
	_apply_italic_title_meta(tp, italics)
	return tp


## Populates `credit`, `author`, and `draft_date` on `tp` from header italic lines.
static func _apply_italic_title_meta(tp: Dictionary, italics: Array[String]) -> void:
	for idx: int in range(italics.size()):
		var entry: String = italics[idx]
		if entry.is_empty():
			continue
		var parsed_credit: Dictionary = _parse_credit_author_line(entry)
		if bool(parsed_credit["matched"]) and str(tp["author"]).is_empty():
			tp["credit"] = str(parsed_credit["credit"])
			tp["author"] = str(parsed_credit["author"])
			continue
		if idx == 0 and italics.size() >= 2 and str(tp["author"]).is_empty():
			tp["author"] = entry
			continue
		if str(tp["draft_date"]).is_empty():
			tp["draft_date"] = entry


## Parses `<credit> <author>` if `entry` starts with a known credit prefix or contains ` by `.
static func _parse_credit_author_line(entry: String) -> Dictionary:
	var lower: String = entry.to_lower()
	for pref: String in CREDIT_PREFIXES:
		var pref_l: String = pref.to_lower()
		if lower.begins_with(pref_l):
			var author: String = entry.substr(pref.length()).strip_edges()
			if not author.is_empty():
				return {
					"matched": true,
					"credit": entry.substr(0, pref.length()).strip_edges(),
					"author": author
				}
	var by_idx: int = lower.find(" by ")
	if by_idx > 0:
		var author_part: String = entry.substr(by_idx + 4).strip_edges()
		if not author_part.is_empty():
			return {
				"matched": true,
				"credit": entry.substr(0, by_idx + 3).strip_edges(),
				"author": author_part
			}
	return {"matched": false, "credit": "", "author": ""}


## Collects chapters, beats, premise, and separated script/synopsis fields from Markdown lines.
static func _collect_markdown_chapters(
	lines: PackedStringArray,
	chapter_level: int
) -> Dictionary:
	var chapters: Array[Dictionary] = []
	var premise_lines: Array[String] = []
	var cur_ch: Dictionary = {}
	var cur_beat: Dictionary = {}
	var cur_beat_from_bullet: bool = false
	var cur_act: int = -1
	var in_fence: bool = false
	var in_story_treatment: bool = false
	var in_propp_moves: bool = false
	var section_mode: String = "header" if chapter_level == 2 else "chapter"
	for raw: String in lines:
		var trimmed: String = raw.strip_edges()
		if trimmed.begins_with("```"):
			in_fence = not in_fence
			continue
		if in_fence:
			if section_mode == "skip":
				continue
			if section_mode == "premise":
				premise_lines.append(raw)
				continue
			if in_story_treatment and not cur_ch.is_empty():
				(cur_ch["story_lines"] as Array).append(raw)
				continue
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
				section_mode = "chapter"
			if cur_beat.is_empty():
				cur_beat = _start_beat(cur_ch, "", "Beat 1", cur_act)
				cur_beat_from_bullet = false
			(cur_beat["script_lines"] as Array).append(raw)
			continue
		var h_lvl: int = _heading_level(trimmed)
		if h_lvl == 1 and chapter_level == 2:
			continue
		if h_lvl == chapter_level:
			var h_text: String = trimmed.substr(h_lvl).strip_edges()
			cur_beat = {}
			cur_beat_from_bullet = false
			cur_act = -1
			in_story_treatment = false
			in_propp_moves = false
			if _is_premise_heading(h_text):
				section_mode = "premise"
				cur_ch = {}
				continue
			if _is_bible_heading(h_text) or _is_one_page_gdd_heading(h_text):
				section_mode = "skip"
				cur_ch = {}
				continue
			section_mode = "chapter"
			cur_ch = _start_chapter(chapters, h_text)
			continue
		if section_mode == "skip":
			continue
		if section_mode == "premise":
			premise_lines.append(raw)
			continue
		if section_mode == "header":
			if trimmed.is_empty() or _is_italic_line(trimmed) or _is_top_gdd_meta_bullet(trimmed):
				continue
		if h_lvl >= chapter_level + 1:
			in_propp_moves = false
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
				section_mode = "chapter"
			var sub_text: String = trimmed.substr(h_lvl).strip_edges()
			if _is_story_treatment_heading(sub_text):
				in_story_treatment = true
				cur_beat = {}
				cur_beat_from_bullet = false
				continue
			in_story_treatment = false
			var act_idx: int = _parse_act_heading(sub_text)
			if act_idx >= 0:
				cur_act = act_idx
				cur_beat = {}
				cur_beat_from_bullet = false
				continue
			if sub_text.to_upper().begins_with("SEQ."):
				var ps: Dictionary = parse_seq_heading(sub_text)
				cur_beat = _start_beat(cur_ch, str(ps["seq_code"]), str(ps["title"]), cur_act)
			else:
				cur_beat = _start_beat(cur_ch, "", sub_text, cur_act)
			cur_beat_from_bullet = false
			continue
		if in_story_treatment and not cur_ch.is_empty():
			(cur_ch["story_lines"] as Array).append(raw)
			continue
		if _is_entity_tag_line(trimmed):
			if not cur_beat.is_empty():
				(cur_beat["tag_lines"] as Array).append(trimmed)
			continue
		if not cur_ch.is_empty() and EMPTY_CELL_PLACEHOLDERS.has(trimmed):
			continue
		if in_propp_moves:
			if _is_indented_bullet(raw):
				continue
			if not trimmed.is_empty():
				in_propp_moves = false
		if not cur_ch.is_empty() and _is_chapter_meta_bullet(trimmed):
			var mission_val: String = _extract_chapter_mission(trimmed)
			if not mission_val.is_empty():
				cur_ch["mission"] = mission_val
			elif _is_propp_formula_bullet(trimmed):
				in_propp_moves = true
			continue
		if trimmed.to_upper().begins_with("SEQ."):
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
				section_mode = "chapter"
			var ps2: Dictionary = parse_seq_heading(trimmed)
			cur_beat = _start_beat(cur_ch, str(ps2["seq_code"]), str(ps2["title"]), cur_act)
			cur_beat_from_bullet = false
			continue
		if _is_markdown_beat_bullet(trimmed) and (cur_beat.is_empty() or cur_beat_from_bullet):
			if cur_ch.is_empty():
				cur_ch = _start_chapter(chapters, "Chapter 1")
				section_mode = "chapter"
			var bullet_beat: Dictionary = _parse_markdown_bullet(trimmed)
			cur_beat = _start_beat(
				cur_ch, str(bullet_beat["seq_code"]), str(bullet_beat["title"]), cur_act
			)
			cur_beat_from_bullet = true
			var b_note: String = str(bullet_beat["body"]).strip_edges()
			if not b_note.is_empty():
				(cur_beat["synopsis_lines"] as Array).append(b_note)
			continue
		if trimmed.begins_with(">") and not cur_beat.is_empty():
			var q_line: String = trimmed.substr(1)
			if q_line.begins_with(" "):
				q_line = q_line.substr(1)
			(cur_beat["synopsis_lines"] as Array).append(q_line)
			continue
		if trimmed.is_empty() and (cur_beat.is_empty() or cur_beat_from_bullet):
			continue
		if cur_ch.is_empty():
			cur_ch = _start_chapter(chapters, "Chapter 1")
			section_mode = "chapter"
		if cur_beat.is_empty():
			cur_beat = _start_beat(cur_ch, "", "Beat 1", cur_act)
			cur_beat_from_bullet = false
		if cur_beat_from_bullet:
			(cur_beat["synopsis_lines"] as Array).append(trimmed)
		else:
			(cur_beat["lines"] as Array).append(raw)
	return {
		"chapters": chapters,
		"premise": _join_and_trim_lines(premise_lines)
	}


## Converts parsed chapter/beat structures into a normalized ProjectSchema v2 dictionary.
static func _build_project_from_chapters(
	title: String,
	title_page: Dictionary,
	raw_chapters: Array[Dictionary],
	premise: String = ""
) -> Dictionary:
	var first_title: String = "Chapter 1"
	if not raw_chapters.is_empty():
		first_title = str(raw_chapters[0].get("title", "Chapter 1"))
	var project: Dictionary = ProjectSchemaCls.create_game_project(
		"", title, first_title, 3, 3, 4, premise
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
		var layout: Dictionary = _compute_chapter_matrix_layout(raw_beats)
		var act_count: int = int(layout["act_count"])
		var cols_per_act: int = int(layout["cols_per_act"])
		var rows: int = int(layout["rows"])
		var has_explicit_acts: bool = bool(layout["has_explicit_acts"])
		var act_quotas: Array[int] = (
			ScreenplayModelCls.compute_act_beat_counts(raw_beats.size(), act_count)
			if not has_explicit_acts else ([] as Array[int])
		)
		var ch_mission: String = str(raw_ch.get("mission", "")).strip_edges()
		var ch: Dictionary = ProjectSchemaCls.create_chapter(
			ch_num, str(raw_ch.get("title", "Chapter %d" % ch_num)),
			act_count, cols_per_act, rows, ch_mission, ch_id
		)
		var ch_story: String = _join_and_trim_lines(raw_ch.get("story_lines", []))
		if not ch_story.is_empty():
			ch["story_text"] = ch_story
		var mat: Dictionary = ch["matrix"]
		var cells: Dictionary = mat["cells"]
		var cells_per_act: int = rows * cols_per_act
		var act_offsets: Dictionary = {}
		var quota_coords: Array[String] = []
		if not has_explicit_acts:
			for act_i: int in range(act_count):
				var quota: int = act_quotas[act_i] if act_i < act_quotas.size() else 0
				for slot_i: int in range(quota):
					quota_coords.append(
						"a%d_r%d_c%d" % [act_i, slot_i / cols_per_act, slot_i % cols_per_act]
					)
		for b_idx: int in range(raw_beats.size()):
			var rb: Dictionary = raw_beats[b_idx]
			var coord: String = (
				quota_coords[b_idx]
				if not has_explicit_acts and b_idx < quota_coords.size()
				else _assign_beat_coord(
					rb, b_idx, has_explicit_acts, act_count, cols_per_act, cells_per_act, act_offsets
				)
			)
			var beat_uid: String = ProjectSchemaCls.next_beat_uid(project)
			var resolved: Dictionary = _resolve_imported_beat_fields(rb)
			var script_body: String = str(resolved["script_body"])
			var synopsis_text: String = str(resolved["synopsis"])
			var seq_code: String = str(rb.get("seq_code", "")).strip_edges()
			var custom_title: String = str(rb.get("title", "")).strip_edges()
			if custom_title.is_empty():
				custom_title = "Beat %d" % (b_idx + 1)
			var raw_tag_lines: Array[String] = []
			var single_tag_line: String = str(rb.get("entity_tag_line", "")).strip_edges()
			if not single_tag_line.is_empty():
				raw_tag_lines.append(single_tag_line)
			var tag_lines_var: Variant = rb.get("tag_lines")
			if tag_lines_var is Array:
				for tl_var: Variant in (tag_lines_var as Array):
					var tl: String = str(tl_var).strip_edges()
					if not tl.is_empty():
						raw_tag_lines.append(tl)
			var entity_tags: Dictionary = EntityRegistryCls.hydrate_entity_tags_from_lines(
				project, raw_tag_lines, true
			)
			cells[coord] = {
				"beat_uid": beat_uid,
				"seq_code": seq_code,
				"custom_title": custom_title,
				"beat_ids": [],
				"synopsis": synopsis_text,
				"notes": "",
				"entity_tags": entity_tags,
				"locked": false,
				"is_custom": true
			}
			if not script_body.is_empty():
				beat_scripts[ProjectSchemaCls.make_script_key(ch_id, beat_uid)] = script_body
		out_chapters.append(ch)
	if not out_chapters.is_empty():
		project["chapters"] = out_chapters
		var first_ch: Dictionary = out_chapters[0]
		project["active_chapter_id"] = str(first_ch.get("id", "ch_1"))
	return ProjectSchemaCls.normalize_project(project)


## Computes act count, rows, and whether explicit `### Act N` placement is active for a chapter.
static func _compute_chapter_matrix_layout(raw_beats: Array) -> Dictionary:
	var cols_per_act: int = 3
	var has_explicit_acts: bool = false
	var max_act_idx: int = 2
	var per_act_counts: Dictionary = {}
	for rb_var: Variant in raw_beats:
		if not (rb_var is Dictionary):
			continue
		var act_val: int = int((rb_var as Dictionary).get("act", -1))
		if act_val >= 0:
			has_explicit_acts = true
			var clamped: int = clampi(act_val, 0, 4)
			max_act_idx = maxi(max_act_idx, clamped)
			per_act_counts[clamped] = int(per_act_counts.get(clamped, 0)) + 1
		else:
			per_act_counts[0] = int(per_act_counts.get(0, 0)) + 1
	var act_count: int = clampi(max_act_idx + 1, 3, 5) if has_explicit_acts else 3
	var rows: int = 4
	if has_explicit_acts:
		var max_per_act: int = 0
		for cnt_var: Variant in per_act_counts.values():
			max_per_act = maxi(max_per_act, int(cnt_var))
		rows = maxi(4, ceili(float(max_per_act) / float(cols_per_act)))
	else:
		var act_quotas: Array[int] = ScreenplayModelCls.compute_act_beat_counts(
			raw_beats.size(), act_count
		)
		var max_per_act: int = act_quotas[0] if not act_quotas.is_empty() else 0
		rows = maxi(4, ceili(float(max_per_act) / float(cols_per_act)))
	return {
		"act_count": act_count,
		"cols_per_act": cols_per_act,
		"rows": rows,
		"has_explicit_acts": has_explicit_acts
	}


## Computes the matrix coordinate string (`aX_rY_cZ`) for an imported beat.
static func _assign_beat_coord(
	rb: Dictionary,
	b_idx: int,
	has_explicit_acts: bool,
	act_count: int,
	cols_per_act: int,
	cells_per_act: int,
	act_offsets: Dictionary
) -> String:
	if has_explicit_acts:
		var raw_act: int = int(rb.get("act", -1))
		var act_i: int = clampi(raw_act if raw_act >= 0 else 0, 0, act_count - 1)
		var slot: int = int(act_offsets.get(act_i, 0))
		act_offsets[act_i] = slot + 1
		return "a%d_r%d_c%d" % [act_i, slot / cols_per_act, slot % cols_per_act]
	var seq_act: int = mini(b_idx / cells_per_act, act_count - 1)
	var rem: int = b_idx % cells_per_act
	return "a%d_r%d_c%d" % [seq_act, rem / cols_per_act, rem % cols_per_act]


## Separates accumulated script, synopsis, and plain fallback lines into cell/script fields.
static func _resolve_imported_beat_fields(rb: Dictionary) -> Dictionary:
	if rb.has("body"):
		return {
			"script_body": str(rb.get("body", "")).strip_edges(),
			"synopsis": str(rb.get("synopsis", "")).strip_edges(),
			"notes": ""
		}
	var script_text: String = _join_and_trim_lines(rb.get("script_lines", []))
	var synopsis_text: String = _join_and_trim_lines(rb.get("synopsis_lines", []))
	var plain_text: String = _join_and_trim_lines(rb.get("lines", []))
	if not script_text.is_empty() or not synopsis_text.is_empty():
		var effective_script: String = script_text
		if not plain_text.is_empty():
			effective_script = (
				plain_text if effective_script.is_empty()
				else "%s\n\n%s" % [effective_script, plain_text]
			)
		return {
			"script_body": effective_script,
			"synopsis": synopsis_text,
			"notes": ""
		}
	return {
		"script_body": plain_text,
		"synopsis": plain_text,
		"notes": ""
	}


## Appends a new chapter accumulator to `chapters` and returns it.
static func _start_chapter(chapters: Array[Dictionary], raw_title: String) -> Dictionary:
	var clean: String = raw_title.strip_edges()
	if clean.is_empty():
		clean = "Chapter %d" % (chapters.size() + 1)
	var ch: Dictionary = {
		"title": clean,
		"mission": "",
		"story_lines": [],
		"beats": []
	}
	chapters.append(ch)
	return ch


## Appends a new beat accumulator to `chapter["beats"]` and returns it.
static func _start_beat(
	chapter: Dictionary,
	seq_code: String,
	title: String,
	act_idx: int = -1
) -> Dictionary:
	var beat: Dictionary = {
		"seq_code": seq_code.strip_edges(),
		"title": title.strip_edges(),
		"act": act_idx,
		"lines": [],
		"script_lines": [],
		"synopsis_lines": [],
		"tag_lines": []
	}
	var beats_arr: Array = chapter["beats"]
	beats_arr.append(beat)
	return beat


## Returns Markdown heading level (`1..6`) or `0` if `trimmed` is not a `# ` heading.
static func _heading_level(trimmed: String) -> int:
	if _is_entity_tag_line(trimmed):
		return 0
	var lvl: int = 0
	while lvl < trimmed.length() and lvl < 6 and trimmed.substr(lvl, 1) == "#":
		lvl += 1
	if lvl > 0 and lvl < trimmed.length() and trimmed.substr(lvl, 1) == " ":
		return lvl
	return 0


## Returns true if `trimmed` consists solely of `# <type>:<slug>` entity tag tokens.
static func _is_entity_tag_line(trimmed: String) -> bool:
	if not trimmed.begins_with("# "):
		return false
	var tokens: PackedStringArray = trimmed.split(" ", false)
	if tokens.size() < 2 or tokens.size() % 2 != 0:
		return false
	for i: int in range(0, tokens.size(), 2):
		if tokens[i] != "#":
			return false
		var pair: String = tokens[i + 1]
		var colon: int = pair.find(":")
		if colon <= 0 or colon >= pair.length() - 1:
			return false
		if not EntityRegistryCls.ENTITY_TYPES.has(pair.substr(0, colon).to_lower()):
			return false
	return true


## Returns true if `trimmed` is wrapped in single underscores (`_..._`).
static func _is_italic_line(trimmed: String) -> bool:
	return trimmed.length() > 2 and trimmed.begins_with("_") and trimmed.ends_with("_") \
		and not trimmed.begins_with("__")


## Returns true if `trimmed` is a top-level GDD metadata bullet (`Updated`, `Chapters`, RU).
static func _is_top_gdd_meta_bullet(trimmed: String) -> bool:
	if not _is_markdown_beat_bullet(trimmed):
		return false
	var body: String = trimmed.substr(2).strip_edges()
	for pref: String in TOP_GDD_META_PREFIXES:
		if body.begins_with(pref):
			return true
	return false


## Returns true if `heading_text` is the GDD Premise / Logline section heading (EN/RU).
static func _is_premise_heading(heading_text: String) -> bool:
	var low: String = heading_text.strip_edges().to_lower()
	return low == "premise / logline" or low == "замысел / логлайн"


## Returns true if `heading_text` is the GDD Game Bible section heading (EN/RU).
static func _is_bible_heading(heading_text: String) -> bool:
	var low: String = heading_text.strip_edges().to_lower()
	return low == "game bible" or low == "библия игры"


## Returns true if `heading_text` is a structured One-Page GDD section heading (EN/RU).
static func _is_one_page_gdd_heading(heading_text: String) -> bool:
	var low: String = heading_text.strip_edges().to_lower()
	return ONE_PAGE_GDD_SKIP_HEADINGS.has(low)


## Returns true if `heading_text` is the GDD Story Treatment subheading (EN/RU).
static func _is_story_treatment_heading(heading_text: String) -> bool:
	var low: String = heading_text.strip_edges().to_lower()
	return low == "story treatment" or low == "сюжет"


## Parses `Act <N>` / `Акт <N>` subheadings into a 0-based act index, or `-1` if not matched.
static func _parse_act_heading(heading_text: String) -> int:
	var clean: String = heading_text.strip_edges()
	var low: String = clean.to_lower()
	var rest: String = ""
	if low.begins_with("act "):
		rest = clean.substr(4).strip_edges()
	elif low.begins_with("акт "):
		rest = clean.substr(4).strip_edges()
	else:
		return -1
	if rest.is_valid_int():
		var act_num: int = int(rest)
		if act_num >= 1:
			return act_num - 1
	return -1


## Returns true if `trimmed` is a chapter-level GDD metadata bullet (Framework/Mission/Propp).
static func _is_chapter_meta_bullet(trimmed: String) -> bool:
	if not _is_markdown_beat_bullet(trimmed):
		return false
	var body: String = trimmed.substr(2).strip_edges()
	for pref: String in CHAPTER_SKIP_META_PREFIXES:
		if body.begins_with(pref):
			return true
	for pref: String in CHAPTER_MISSION_PREFIXES:
		if body.begins_with(pref):
			return true
	return false


## Extracts the mission string from `- **Mission**: ...` / `- **Миссия**: ...`, or `""`.
static func _extract_chapter_mission(trimmed: String) -> String:
	var body: String = trimmed.substr(2).strip_edges()
	for pref: String in CHAPTER_MISSION_PREFIXES:
		if body.begins_with(pref):
			return body.substr(pref.length()).strip_edges()
	return ""


## Returns true if `trimmed` is a chapter Propp Formula metadata bullet (EN/RU).
static func _is_propp_formula_bullet(trimmed: String) -> bool:
	var body: String = trimmed.substr(2).strip_edges()
	return body.begins_with("**Propp Formula**:") or body.begins_with("**Формула Проппа**:")


## Returns true if `raw` is an indented Markdown bullet line (used for Propp move outlines).
static func _is_indented_bullet(raw: String) -> bool:
	if not (raw.begins_with(" ") or raw.begins_with("\t")):
		return false
	var trimmed: String = raw.strip_edges()
	return trimmed.begins_with("- ") or trimmed.begins_with("* ")


## Returns true if `trimmed` is a top-level Markdown bullet (`- ` or `* `).
static func _is_markdown_beat_bullet(trimmed: String) -> bool:
	return (trimmed.begins_with("- ") or trimmed.begins_with("* ")) and trimmed.length() > 2


## Parses a Markdown bullet line into `{seq_code, title, body}`.
static func _parse_markdown_bullet(trimmed: String) -> Dictionary:
	var text: String = trimmed.substr(2).strip_edges()
	var seq_code: String = ""
	if text.begins_with("**["):
		var close_b: int = text.find("]**")
		if close_b > 3:
			var bracket_inner: String = text.substr(3, close_b - 3).strip_edges()
			if bracket_inner.begins_with("SEQ. "):
				var tag_inner: String = bracket_inner.substr(5).strip_edges()
				var sp: int = tag_inner.find(" ")
				seq_code = tag_inner.substr(0, sp) if sp > 0 else tag_inner
				text = text.substr(close_b + 3).strip_edges()
			elif _is_gdd_coord_tag(bracket_inner):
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


## Returns true if `tag_inner` matches a GDD matrix coordinate badge like `A1 R1C1`.
static func _is_gdd_coord_tag(tag_inner: String) -> bool:
	var parts: PackedStringArray = tag_inner.split(" ", false)
	if parts.size() != 2:
		return false
	return parts[0].begins_with("A") and parts[0].substr(1).is_valid_int() \
		and parts[1].begins_with("R") and parts[1].contains("C")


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
