## Shared canonical narrative import model, V2 project materializer, and Screenplay merge engine.
class_name NarrativeImportModel
extends RefCounted

const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

const PROPP_ARCHETYPE_KEYS: Array[String] = [
	"hero", "villain", "donor", "helper", "princess", "dispatcher", "false_hero"
]


## Creates a blank canonical `kgb_narrative_v1` intermediate dictionary.
static func make_empty_model(title: String = "Imported Project", lang: String = "en") -> Dictionary:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Imported Project"
	return {
		"schema_version": ProjectSchemaCls.SCHEMA_VERSION,
		"export_schema_version": NarrativeExportModelCls.EXPORT_SCHEMA_VERSION,
		"format": "kgb_narrative_v1",
		"language": "ru" if lang == "ru" else "en",
		"scope_chapter_id": "",
		"project": {
			"id": "",
			"title": clean_title,
			"premise": "",
			"created_at": "",
			"updated_at": "",
			"title_page": {
				"title": clean_title,
				"credit": "Written by",
				"author": "",
				"draft_date": ""
			}
		},
		"bible": make_empty_bible(),
		"chapters": [] as Array[Dictionary],
		"beats": [] as Array[Dictionary]
	}


## Creates a blank canonical Game Bible dictionary for narrative importers.
static func make_empty_bible() -> Dictionary:
	var arch: Dictionary = {}
	var arch_links: Dictionary = {}
	for key: String in PROPP_ARCHETYPE_KEYS:
		arch[key] = ""
		arch_links[key] = {"entity_id": "", "entity_slug": "", "display_name": "", "label": ""}
	return {
		"characters": "",
		"world": "",
		"items": "",
		"enemies": "",
		"protagonist": "",
		"gameplay_mechanics": "",
		"tone_constraints": "",
		"strict_user_lore": true,
		"entities": [] as Array[Dictionary],
		"propp_archetypes": arch,
		"propp_archetype_links": arch_links
	}


## Reconstructs Fountain script text from canonical `blocks` array.
static func blocks_to_fountain(blocks: Array) -> String:
	var lines: Array[String] = []
	var prev_type: String = ""
	for blk_var: Variant in blocks:
		if not (blk_var is Dictionary):
			continue
		var blk: Dictionary = blk_var
		var btype: String = str(blk.get("type", "action")).strip_edges()
		var text: String = str(blk.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		if btype == "character":
			if not lines.is_empty():
				lines.append("")
			lines.append(text.to_upper())
			prev_type = "character"
		elif btype == "dialogue":
			var speaker: String = str(blk.get("character", "")).strip_edges()
			if prev_type != "character" and prev_type != "parenthetical":
				if not lines.is_empty():
					lines.append("")
				if not speaker.is_empty():
					lines.append(speaker.to_upper())
			lines.append(text)
			prev_type = "dialogue"
		elif btype == "parenthetical":
			var p_text: String = text if text.begins_with("(") else "(%s)" % text
			if prev_type != "character" and prev_type != "dialogue":
				var p_char: String = str(blk.get("character", "")).strip_edges()
				if not p_char.is_empty():
					if not lines.is_empty():
						lines.append("")
					lines.append(p_char.to_upper())
			lines.append(p_text)
			prev_type = "parenthetical"
		elif btype == "scene_heading":
			if not lines.is_empty():
				lines.append("")
			lines.append(text)
			prev_type = "scene_heading"
		elif btype == "note":
			var note_line: String = text if (text.begins_with("[[") and text.ends_with("]]")) \
				else "[[%s]]" % text
			if not lines.is_empty():
				lines.append("")
			lines.append(note_line)
			prev_type = "note"
		elif btype == "transition":
			if not lines.is_empty():
				lines.append("")
			lines.append(text)
			prev_type = "transition"
		else:
			if not lines.is_empty():
				lines.append("")
			lines.append(text)
			prev_type = "action"
	return "\n".join(lines).strip_edges()


## Parses a `SPEAKER: Spoken line` dialogue line into `{character, text}` or `{}` if not dialogue.
static func try_parse_dialogue_line(line: String) -> Dictionary:
	var clean: String = line.strip_edges()
	var colon: int = clean.find(":")
	if colon <= 0 or colon > 42:
		return {}
	var speaker: String = clean.substr(0, colon).strip_edges()
	var spoken: String = clean.substr(colon + 1).strip_edges()
	if speaker.is_empty() or spoken.is_empty():
		return {}
	var low_spk: String = speaker.to_lower()
	if low_spk == "http" or low_spk == "https" or low_spk == "note" or low_spk == "todo":
		return {}
	if speaker.contains("//") or speaker.contains("[[") or speaker.contains("<<"):
		return {}
	if speaker.begins_with("INT.") or speaker.begins_with("EXT.") or speaker.begins_with("SEQ."):
		return {}
	return {"character": speaker, "text": spoken}


## Parses a KGB `@kgb.*` metadata comment line into `bible` and `chapter_treatments` map.
static func parse_kgb_comment_metadata(
	comment_body: String,
	bible: Dictionary,
	chapter_treatments: Dictionary
) -> bool:
	var clean: String = comment_body.strip_edges()
	if not clean.begins_with("@kgb."):
		return false
	var colon: int = clean.find(":")
	if colon <= 5:
		return false
	var key: String = clean.substr(0, colon).strip_edges()
	var val: String = clean.substr(colon + 1).strip_edges()
	if key == "@kgb.bible.gameplay_mechanics":
		bible["gameplay_mechanics"] = val
		return true
	if key.begins_with("@kgb.bible.propp_archetype."):
		var arch_key: String = key.substr("@kgb.bible.propp_archetype.".length()).strip_edges()
		if PROPP_ARCHETYPE_KEYS.has(arch_key):
			var arch: Dictionary = bible["propp_archetypes"]
			arch[arch_key] = val
		return true
	if key.begins_with("@kgb.bible.propp_archetype_link."):
		var lk_key: String = key.substr("@kgb.bible.propp_archetype_link.".length()).strip_edges()
		if PROPP_ARCHETYPE_KEYS.has(lk_key):
			_parse_archetype_link_payload(lk_key, val, bible)
		return true
	if key == "@kgb.bible.entity":
		var ent: Dictionary = _parse_entity_comment_payload(val, bible)
		if not ent.is_empty():
			var ents: Array = bible["entities"]
			ents.append(ent)
		return true
	if key.begins_with("@kgb.chapter.") and key.ends_with(".story_text"):
		var mid: String = key.substr("@kgb.chapter.".length())
		var cid: String = mid.substr(0, mid.length() - ".story_text".length()).strip_edges()
		if not cid.is_empty():
			chapter_treatments[cid] = val
		return true
	return false


## Resolves entity `<type>:<slug>` pairs or slugs into a typed `entity_tags` dictionary.
static func resolve_entity_tags_from_slugs(
	typed_pairs: Array[String],
	untyped_slugs: Array[String],
	entities: Array
) -> Dictionary:
	var tags: Dictionary = EntityRegistryCls.make_empty_entity_tags()
	var by_type_slug: Dictionary = {}
	var by_slug: Dictionary = {}
	for ent_var: Variant in entities:
		if not (ent_var is Dictionary):
			continue
		var ent: Dictionary = ent_var
		var eid: String = str(ent.get("id", "")).strip_edges()
		var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
		var slug: String = str(ent.get("slug", "")).strip_edges().to_lower()
		if eid.is_empty() or slug.is_empty():
			continue
		by_type_slug["%s:%s" % [etype, slug]] = ent
		if not by_slug.has(slug):
			by_slug[slug] = ent
	for pair: String in typed_pairs:
		var low: String = pair.strip_edges().to_lower()
		if by_type_slug.has(low):
			_add_entity_to_tags(tags, by_type_slug[low])
	for slug_raw: String in untyped_slugs:
		var low_s: String = slug_raw.strip_edges().to_lower()
		if by_slug.has(low_s):
			_add_entity_to_tags(tags, by_slug[low_s])
	return tags


## Materializes a canonical `kgb_narrative_v1` model into a normalized V2 project dictionary.
static func materialize_project(
	model: Dictionary,
	fallback_title: String = "Imported Project"
) -> Dictionary:
	var proj_meta_var: Variant = model.get("project")
	var proj_meta: Dictionary = proj_meta_var if proj_meta_var is Dictionary else {}
	var proj_title: String = str(proj_meta.get("title", "")).strip_edges()
	if proj_title.is_empty():
		proj_title = fallback_title.strip_edges()
	if proj_title.is_empty():
		proj_title = "Imported Project"
	var premise: String = str(proj_meta.get("premise", "")).strip_edges()
	var project: Dictionary = ProjectSchemaCls.create_game_project(
		"", proj_title, "Chapter 1", 3, 3, 4, premise
	)
	_apply_title_page(project, proj_meta, proj_title)
	_apply_bible(project, model.get("bible"))
	var raw_chapters: Array[Dictionary] = _collect_model_chapters(model)
	var raw_beats: Array[Dictionary] = _collect_model_beats(model)
	if raw_chapters.is_empty():
		raw_chapters = _infer_chapters_from_beats(raw_beats)
	var beats_by_ch: Dictionary = _group_beats_by_chapter(raw_beats, raw_chapters)
	var node_to_uid: Dictionary = _build_node_to_uid_map(raw_beats)
	var beat_scripts: Dictionary = {}
	var out_chapters: Array[Dictionary] = []
	for ch_idx: int in range(raw_chapters.size()):
		var ch_src: Dictionary = raw_chapters[ch_idx]
		var ch_id: String = str(ch_src.get("id", "")).strip_edges()
		if ch_id.is_empty():
			ch_id = "ch_%d" % (ch_idx + 1)
		var ch_beats: Array[Dictionary] = []
		var grp_var: Variant = beats_by_ch.get(ch_id)
		if grp_var is Array:
			for b_var: Variant in (grp_var as Array):
				if b_var is Dictionary:
					ch_beats.append(b_var as Dictionary)
		var ch_dict: Dictionary = _materialize_chapter(
			project, ch_src, ch_idx + 1, ch_id, ch_beats, node_to_uid, beat_scripts
		)
		out_chapters.append(ch_dict)
	if not out_chapters.is_empty():
		project["chapters"] = out_chapters
		project["active_chapter_id"] = str(out_chapters[0].get("id", "ch_1"))
	var scr: Dictionary = project["script"]
	scr["beat_scripts"] = beat_scripts
	return ProjectSchemaCls.normalize_project(project)


## Converts a canonical model into a `ScreenplayTab`-compatible import payload.
static func to_screenplay_import_payload(
	model: Dictionary,
	fmt_id: String,
	warnings: Array[String] = [],
	preserved_lines_count: int = 0
) -> Dictionary:
	var proj_meta_var: Variant = model.get("project")
	var proj_meta: Dictionary = proj_meta_var if proj_meta_var is Dictionary else {}
	var tp_var: Variant = proj_meta.get("title_page")
	var title_page: Dictionary = (tp_var as Dictionary).duplicate(true) if tp_var is Dictionary else {
		"title": str(proj_meta.get("title", "Imported Project")),
		"credit": "Written by",
		"author": "",
		"draft_date": ""
	}
	var raw_chapters: Array[Dictionary] = _collect_model_chapters(model)
	var raw_beats: Array[Dictionary] = _collect_model_beats(model)
	if raw_chapters.is_empty():
		raw_chapters = _infer_chapters_from_beats(raw_beats)
	var beats_by_ch: Dictionary = _group_beats_by_chapter(raw_beats, raw_chapters)
	var node_to_uid: Dictionary = _build_node_to_uid_map(raw_beats)
	var out_chapters: Array[Dictionary] = []
	for ch_idx: int in range(raw_chapters.size()):
		var ch_src: Dictionary = raw_chapters[ch_idx]
		var ch_id: String = str(ch_src.get("id", "ch_%d" % (ch_idx + 1))).strip_edges()
		var ch_title: String = str(ch_src.get("title", "Chapter %d" % (ch_idx + 1))).strip_edges()
		var grp_var: Variant = beats_by_ch.get(ch_id)
		var out_beats: Array[Dictionary] = []
		if grp_var is Array:
			for b_var: Variant in (grp_var as Array):
				if b_var is Dictionary:
					out_beats.append(_build_screenplay_beat_payload(b_var as Dictionary, node_to_uid))
		out_chapters.append({
			"id": ch_id,
			"title": ch_title,
			"mission": str(ch_src.get("mission", "")),
			"craft_lens_id": str(ch_src.get("craft_lens_id", "none")),
			"story_text": str(ch_src.get("story_text", "")),
			"backtracking_mods": ch_src.get("backtracking_mods", []),
			"propp": ch_src.get("propp", {}),
			"beats": out_beats
		})
	return {
		"ok": not raw_beats.is_empty(),
		"error": "" if not raw_beats.is_empty() else "No beats found in imported narrative",
		"error_code": "" if not raw_beats.is_empty() else "no_beats_in_import",
		"format": fmt_id,
		"is_narrative_import": true,
		"title_page": title_page,
		"chapters": out_chapters,
		"model": model,
		"warnings": warnings,
		"preserved_lines_count": preserved_lines_count
	}


## Applies a narrative or screenplay import payload to `project` in one non-destructive mutation.
## Modes: `"new_chapter"`, `"append_current"`, `"update_matching"`.
static func apply_import_to_project(
	project: Dictionary,
	payload: Dictionary,
	mode: String = "new_chapter",
	target_chapter_id: String = ""
) -> Dictionary:
	if project.is_empty() or not bool(payload.get("ok", false)):
		return {
			"ok": false,
			"error": str(payload.get("error", "Invalid import data")),
			"error_code": str(payload.get("error_code", "invalid_import_data"))
		}
	var imp_chs_var: Variant = payload.get("chapters")
	if not (imp_chs_var is Array) or (imp_chs_var as Array).is_empty():
		return {
			"ok": false,
			"error": "No beats found in imported narrative",
			"error_code": "no_beats_in_import"
		}
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = ProjectSchemaCls.make_default_script(str(project.get("title", "")))
	var scr: Dictionary = project["script"]
	if not (scr.get("beat_scripts") is Dictionary):
		scr["beat_scripts"] = {}
	var beat_scripts: Dictionary = scr["beat_scripts"]
	if mode == "update_matching":
		return _apply_update_matching(project, payload, target_chapter_id, beat_scripts)
	return _apply_add_or_append(project, payload, mode, target_chapter_id, beat_scripts)


## Counts matching beats in `project` (by `beat_uid` or `seq_code`) for previewing merge mode.
static func count_matching_beats(
	project: Dictionary,
	payload: Dictionary,
	target_chapter_id: String = ""
) -> int:
	var lookup: Dictionary = _build_project_beat_lookup(project, target_chapter_id)
	var by_uid: Dictionary = lookup["by_uid"]
	var by_ch_seq: Dictionary = lookup["by_ch_seq"]
	var by_seq: Dictionary = lookup["by_seq"]
	var matches: int = 0
	var imp_chs_var: Variant = payload.get("chapters")
	if not (imp_chs_var is Array):
		return 0
	for ch_var: Variant in (imp_chs_var as Array):
		if not (ch_var is Dictionary):
			continue
		var bs_var: Variant = (ch_var as Dictionary).get("beats")
		if not (bs_var is Array):
			continue
		for b_var: Variant in (bs_var as Array):
			if not (b_var is Dictionary):
				continue
			var b: Dictionary = b_var
			if not _find_matching_project_beat(b, by_uid, by_ch_seq, by_seq).is_empty():
				matches += 1
	return matches


## Counts explicit outgoing links across all beats in a canonical model.
static func count_model_links(model: Dictionary) -> int:
	var total: int = 0
	var beats_var: Variant = model.get("beats")
	if not (beats_var is Array):
		return 0
	for b_var: Variant in (beats_var as Array):
		if not (b_var is Dictionary):
			continue
		var links_var: Variant = (b_var as Dictionary).get("links")
		if not (links_var is Array):
			continue
		for lk_var: Variant in (links_var as Array):
			if lk_var is Dictionary and _is_explicit_link(lk_var as Dictionary):
				total += 1
	return total


## Counts structured Game Bible entities in a canonical model.
static func count_model_entities(model: Dictionary) -> int:
	var bible_var: Variant = model.get("bible")
	if not (bible_var is Dictionary):
		return 0
	var ents_var: Variant = (bible_var as Dictionary).get("entities")
	return (ents_var as Array).size() if ents_var is Array else 0


## Builds chapter summary lines (`Title (N)`) from a materialized V2 project.
static func build_chapter_summaries(project: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var chs_var: Variant = project.get("chapters")
	if not (chs_var is Array):
		return out
	for ch_var: Variant in (chs_var as Array):
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var mat_var: Variant = ch.get("matrix")
		var mat: Dictionary = mat_var if mat_var is Dictionary else {}
		var cells_var: Variant = mat.get("cells")
		var cells: Dictionary = cells_var if cells_var is Dictionary else {}
		out.append("%s (%d)" % [str(ch.get("title", "Chapter")), cells.size()])
	return out


## Parses `entity_id=... | entity_slug=... | display_name=...` archetype link comment payload.
static func _parse_archetype_link_payload(arch_key: String, payload: String, bible: Dictionary) -> void:
	var rec: Dictionary = {"entity_id": "", "entity_slug": "", "display_name": "", "label": ""}
	for part: String in payload.split("|"):
		var clean: String = part.strip_edges()
		var eq: int = clean.find("=")
		if eq <= 0:
			continue
		var k: String = clean.substr(0, eq).strip_edges()
		var v: String = clean.substr(eq + 1).strip_edges()
		if k == "entity_id" or k == "entity_slug" or k == "display_name" or k == "label":
			rec[k] = v
	if str(rec["label"]).is_empty():
		rec["label"] = str(rec["display_name"])
	var links: Dictionary = bible["propp_archetype_links"]
	links[arch_key] = rec


## Parses `<type>:<slug> | <display_name> | role=... | summary=... | protagonist=true`.
static func _parse_entity_comment_payload(payload: String, bible: Dictionary) -> Dictionary:
	var parts: PackedStringArray = payload.split("|")
	if parts.is_empty():
		return {}
	var head: String = parts[0].strip_edges()
	var colon: int = head.find(":")
	if colon <= 0:
		return {}
	var etype: String = head.substr(0, colon).strip_edges().to_lower()
	var slug: String = EntityRegistryCls.sanitize_slug(head.substr(colon + 1).strip_edges())
	if slug.is_empty():
		return {}
	if not EntityRegistryCls.ENTITY_TYPES.has(etype):
		etype = "character"
	var dname: String = parts[1].strip_edges() if parts.size() > 1 else slug
	var role: String = ""
	var summary: String = ""
	var is_protag: bool = false
	for i: int in range(2, parts.size()):
		var seg: String = parts[i].strip_edges()
		if seg.begins_with("role="):
			role = seg.substr(5).strip_edges()
		elif seg.begins_with("summary="):
			summary = seg.substr(8).strip_edges()
		elif seg == "protagonist=true":
			is_protag = (etype == "character")
	var ents: Array = bible["entities"]
	var eid: String = "ent_%d" % (ents.size() + 1)
	return {
		"id": eid,
		"slug": slug,
		"type": etype,
		"display_name": dname if not dname.is_empty() else slug,
		"role": role,
		"aliases": [] as Array[String],
		"summary": summary,
		"is_protagonist": is_protag
	}


static func _add_entity_to_tags(tags: Dictionary, ent: Dictionary) -> void:
	var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
	var eid: String = str(ent.get("id", "")).strip_edges()
	var tag_key: String = str(EntityRegistryCls.TYPE_TO_TAG_KEY.get(etype, ""))
	if tag_key.is_empty() or eid.is_empty():
		return
	var arr_var: Variant = tags.get(tag_key)
	if arr_var is Array and not (arr_var as Array).has(eid):
		(arr_var as Array).append(eid)


static func _apply_title_page(project: Dictionary, proj_meta: Dictionary, proj_title: String) -> void:
	var scr: Dictionary = project["script"]
	var tp_dst: Dictionary = scr["title_page"]
	tp_dst["title"] = proj_title
	var tp_var: Variant = proj_meta.get("title_page")
	if tp_var is Dictionary:
		var tp_src: Dictionary = tp_var
		for k: String in ["title", "credit", "author", "draft_date"]:
			var v: String = str(tp_src.get(k, "")).strip_edges()
			if not v.is_empty():
				tp_dst[k] = v


static func _apply_bible(project: Dictionary, bible_var: Variant) -> void:
	if not (bible_var is Dictionary):
		return
	var src: Dictionary = bible_var
	var dst: Dictionary = project["bible"]
	for k: String in [
		"characters", "world", "items", "enemies",
		"protagonist", "gameplay_mechanics", "tone_constraints"
	]:
		var v: String = str(src.get(k, "")).strip_edges()
		if not v.is_empty():
			dst[k] = v
	dst["strict_user_lore"] = bool(src.get("strict_user_lore", true))
	var ents_var: Variant = src.get("entities")
	if ents_var is Array:
		dst["entities"] = EntityRegistryCls.normalize_entities(ents_var, project)
	var ent_by_slug: Dictionary = {}
	for ent_var: Variant in (dst["entities"] as Array):
		if ent_var is Dictionary:
			var ent: Dictionary = ent_var
			var slug: String = str(ent.get("slug", "")).strip_edges().to_lower()
			if not slug.is_empty():
				ent_by_slug[slug] = ent
	var arch_dst: Dictionary = dst["propp_archetypes"]
	var arch_src_var: Variant = src.get("propp_archetypes")
	var arch_src: Dictionary = arch_src_var if arch_src_var is Dictionary else {}
	var links_src_var: Variant = src.get("propp_archetype_links")
	var links_src: Dictionary = links_src_var if links_src_var is Dictionary else {}
	for key: String in PROPP_ARCHETYPE_KEYS:
		var lk_var: Variant = links_src.get(key)
		if lk_var is Dictionary:
			var lk: Dictionary = lk_var
			var eid: String = str(lk.get("entity_id", "")).strip_edges()
			var eslug: String = str(lk.get("entity_slug", "")).strip_edges().to_lower()
			if eid.is_empty() and not eslug.is_empty() and ent_by_slug.has(eslug):
				eid = str((ent_by_slug[eslug] as Dictionary).get("id", ""))
			var lbl: String = str(lk.get("display_name", lk.get("label", ""))).strip_edges()
			if not eid.is_empty():
				arch_dst[key] = ProppArchetypeLinksCls.make_binding(eid, lbl)
				continue
		var raw_val: Variant = arch_src.get(key, "")
		if raw_val is Dictionary:
			arch_dst[key] = ProppArchetypeLinksCls.normalize_binding(raw_val)
		else:
			var s_val: String = str(raw_val).strip_edges()
			if not s_val.is_empty():
				arch_dst[key] = s_val


static func _collect_model_chapters(model: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chs_var: Variant = model.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				out.append(ch_var as Dictionary)
	return out


static func _collect_model_beats(model: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bs_var: Variant = model.get("beats")
	if bs_var is Array:
		for b_var: Variant in (bs_var as Array):
			if b_var is Dictionary:
				out.append(b_var as Dictionary)
	return out


static func _infer_chapters_from_beats(beats: Array[Dictionary]) -> Array[Dictionary]:
	var seen: Dictionary = {}
	var out: Array[Dictionary] = []
	for b: Dictionary in beats:
		var cid: String = str(b.get("chapter_id", "")).strip_edges()
		if cid.is_empty():
			cid = "ch_1"
		if seen.has(cid):
			continue
		seen[cid] = true
		var cnum: int = maxi(1, int(b.get("chapter_num", out.size() + 1)))
		var ctitle: String = str(b.get("chapter_title", "Chapter %d" % cnum)).strip_edges()
		if ctitle.is_empty():
			ctitle = "Chapter %d" % cnum
		out.append({"id": cid, "chapter_num": cnum, "title": ctitle})
	if out.is_empty():
		out.append({"id": "ch_1", "chapter_num": 1, "title": "Chapter 1"})
	return out


static func _group_beats_by_chapter(
	beats: Array[Dictionary],
	chapters: Array[Dictionary]
) -> Dictionary:
	var groups: Dictionary = {}
	var default_ch_id: String = str(chapters[0].get("id", "ch_1")) if not chapters.is_empty() else "ch_1"
	for ch: Dictionary in chapters:
		var cid: String = str(ch.get("id", "")).strip_edges()
		if not cid.is_empty() and not groups.has(cid):
			groups[cid] = []
	for b: Dictionary in beats:
		var cid: String = str(b.get("chapter_id", "")).strip_edges()
		if cid.is_empty() or not groups.has(cid):
			cid = default_ch_id
			if not groups.has(cid):
				groups[cid] = []
		(groups[cid] as Array).append(b)
	return groups


static func _build_node_to_uid_map(beats: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for idx: int in range(beats.size()):
		var b: Dictionary = beats[idx]
		var uid: String = str(b.get("beat_uid", "")).strip_edges()
		if uid.is_empty():
			uid = "b_%d" % (idx + 1)
			b["beat_uid"] = uid
		var nid: String = str(b.get("node_id", "")).strip_edges()
		if not nid.is_empty():
			out[nid] = uid
			out[nid.to_lower()] = uid
		out[uid] = uid
	return out


static func _materialize_chapter(
	project: Dictionary,
	ch_src: Dictionary,
	fallback_num: int,
	ch_id: String,
	ch_beats: Array[Dictionary],
	node_to_uid: Dictionary,
	beat_scripts: Dictionary
) -> Dictionary:
	var ch_num: int = maxi(1, int(ch_src.get("chapter_num", fallback_num)))
	var ch_title: String = str(ch_src.get("title", "Chapter %d" % ch_num)).strip_edges()
	if ch_title.is_empty():
		ch_title = "Chapter %d" % ch_num
	var cols: int = 3
	var max_act: int = 2
	var max_row: int = 3
	for b: Dictionary in ch_beats:
		max_act = maxi(max_act, clampi(int(b.get("act", 0)), 0, 4))
		max_row = maxi(max_row, maxi(0, int(b.get("row", 0))))
	var act_count: int = clampi(max_act + 1, 3, 5)
	var rows: int = maxi(max_row + 1, maxi(4, ceili(float(ch_beats.size()) / float(act_count * cols))))
	var ch: Dictionary = ProjectSchemaCls.create_chapter(
		ch_num, ch_title, act_count, cols, rows, str(ch_src.get("mission", "")), ch_id
	)
	ch["framework_id"] = str(ch_src.get("framework_id", "none"))
	ch["subtype"] = str(ch_src.get("subtype", ""))
	var lens: String = str(ch_src.get("craft_lens_id", "none")).strip_edges()
	ch["craft_lens_id"] = "none" if lens.is_empty() else lens
	ch["story_text"] = str(ch_src.get("story_text", ""))
	var mods_var: Variant = ch_src.get("backtracking_mods")
	ch["backtracking_mods"] = mods_var if mods_var is Array else []
	if ch_src.has("propp"):
		ch["propp"] = ProjectSchemaCls.normalize_chapter_propp(ch_src.get("propp"))
	var mat: Dictionary = ch["matrix"]
	var cells: Dictionary = mat["cells"]
	var fallback_slot: int = 0
	for b_idx: int in range(ch_beats.size()):
		var b: Dictionary = ch_beats[b_idx]
		var coord: String = _choose_cell_coord(b, cells, act_count, rows, cols, fallback_slot)
		fallback_slot += 1
		var uid: String = str(b.get("beat_uid", "")).strip_edges()
		if uid.is_empty():
			uid = ProjectSchemaCls.next_beat_uid(project)
		var cell: Dictionary = _build_matrix_cell(b, uid, node_to_uid)
		cells[coord] = cell
		var script_body: String = _resolve_beat_script_body(b)
		if not script_body.is_empty():
			beat_scripts[ProjectSchemaCls.make_script_key(ch_id, uid)] = script_body
	return ch


static func _choose_cell_coord(
	b: Dictionary,
	cells: Dictionary,
	act_count: int,
	rows: int,
	cols: int,
	fallback_slot: int
) -> String:
	var explicit_coord: String = str(b.get("coord", "")).strip_edges()
	if not explicit_coord.is_empty() and not cells.has(explicit_coord):
		return explicit_coord
	if b.has("act") and b.has("row") and b.has("col"):
		var a: int = clampi(int(b.get("act", 0)), 0, act_count - 1)
		var r: int = maxi(0, int(b.get("row", 0)))
		var c: int = clampi(int(b.get("col", 0)), 0, cols - 1)
		var cand: String = "a%d_r%d_c%d" % [a, r, c]
		if not cells.has(cand):
			return cand
	var per_act: int = maxi(1, rows * cols)
	var slot: int = fallback_slot
	while true:
		var a_i: int = mini(slot / per_act, act_count - 1)
		var rem: int = slot - a_i * per_act
		var cand2: String = "a%d_r%d_c%d" % [a_i, rem / cols, rem % cols]
		if not cells.has(cand2):
			return cand2
		slot += 1
	return "a0_r0_c0"


static func _build_matrix_cell(
	b: Dictionary,
	uid: String,
	node_to_uid: Dictionary
) -> Dictionary:
	var custom_title: String = str(b.get("custom_title", "")).strip_edges()
	if custom_title.is_empty():
		custom_title = str(b.get("title", "")).strip_edges()
	var beat_ids: Array[int] = []
	var bids_var: Variant = b.get("beat_ids")
	if bids_var is Array:
		for item_var: Variant in (bids_var as Array):
			var bid: int = int(item_var)
			if bid >= 1 and bid <= 55 and not beat_ids.has(bid):
				beat_ids.append(bid)
	var tags: Array[String] = []
	var tags_var: Variant = b.get("tags")
	if tags_var is Array:
		for t_var: Variant in (tags_var as Array):
			var ts: String = str(t_var).strip_edges()
			if not ts.is_empty() and not tags.has(ts):
				tags.append(ts)
	var cell: Dictionary = {
		"beat_uid": uid,
		"seq_code": str(b.get("seq_code", "")).strip_edges(),
		"custom_title": custom_title,
		"beat_ids": beat_ids,
		"tags": tags,
		"synopsis": str(b.get("synopsis", "")).strip_edges(),
		"notes": str(b.get("notes", "")).strip_edges(),
		"entity_tags": EntityRegistryCls.normalize_entity_tags(b.get("entity_tags")),
		"locked": bool(b.get("locked", false)),
		"is_custom": beat_ids.is_empty(),
		"links": _extract_explicit_cell_links(b, node_to_uid)
	}
	var fm: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(b.get("framework_meta"))
	if not fm.is_empty():
		cell["framework_meta"] = fm
	return cell


static func _extract_explicit_cell_links(
	b: Dictionary,
	node_to_uid: Dictionary
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var links_var: Variant = b.get("links")
	if not (links_var is Array):
		return out
	for lk_var: Variant in (links_var as Array):
		if not (lk_var is Dictionary):
			continue
		var lk: Dictionary = lk_var
		if not _is_explicit_link(lk):
			continue
		var target_uid: String = str(lk.get("target_beat_uid", "")).strip_edges()
		if target_uid.is_empty():
			var raw_t: String = str(lk.get("target_node_id", lk.get("target", ""))).strip_edges()
			target_uid = str(node_to_uid.get(raw_t, node_to_uid.get(raw_t.to_lower(), raw_t)))
		if target_uid.is_empty():
			continue
		out.append({
			"target": target_uid,
			"label": str(lk.get("label", "")).strip_edges(),
			"condition": str(lk.get("condition", "")).strip_edges()
		})
	return out


static func _is_explicit_link(lk: Dictionary) -> bool:
	if not bool(lk.get("is_implicit", false)):
		return true
	var lbl: String = str(lk.get("label", "")).strip_edges()
	var cond: String = str(lk.get("condition", "")).strip_edges()
	return not lbl.is_empty() or not cond.is_empty()


static func _resolve_beat_script_body(b: Dictionary) -> String:
	var st: String = str(b.get("script_text", "")).strip_edges()
	if not st.is_empty():
		return st
	var blocks_var: Variant = b.get("blocks")
	if blocks_var is Array and not (blocks_var as Array).is_empty():
		return blocks_to_fountain(blocks_var as Array)
	return str(b.get("synopsis", "")).strip_edges()


static func _build_screenplay_beat_payload(b: Dictionary, node_to_uid: Dictionary) -> Dictionary:
	var custom_title: String = str(b.get("custom_title", "")).strip_edges()
	if custom_title.is_empty():
		custom_title = str(b.get("title", "")).strip_edges()
	return {
		"beat_uid": str(b.get("beat_uid", "")).strip_edges(),
		"seq_code": str(b.get("seq_code", "")).strip_edges(),
		"title": custom_title,
		"body": _resolve_beat_script_body(b),
		"synopsis": str(b.get("synopsis", "")).strip_edges(),
		"beat_ids": b.get("beat_ids", []),
		"tags": b.get("tags", []),
		"entity_tags": EntityRegistryCls.normalize_entity_tags(b.get("entity_tags")),
		"links": _extract_explicit_cell_links(b, node_to_uid),
		"framework_meta": b.get("framework_meta", {})
	}


static func _apply_update_matching(
	project: Dictionary,
	payload: Dictionary,
	target_chapter_id: String,
	beat_scripts: Dictionary
) -> Dictionary:
	var lookup: Dictionary = _build_project_beat_lookup(project, target_chapter_id)
	var by_uid: Dictionary = lookup["by_uid"]
	var by_ch_seq: Dictionary = lookup["by_ch_seq"]
	var by_seq: Dictionary = lookup["by_seq"]
	var total_existing: int = int(lookup["total_existing"])
	var matched_keys: Dictionary = {}
	var unmatched_beats: Array[Dictionary] = []
	var updated_count: int = 0
	var imp_chs: Array = payload["chapters"]
	for ch_var: Variant in imp_chs:
		if not (ch_var is Dictionary):
			continue
		var bs_var: Variant = (ch_var as Dictionary).get("beats")
		if not (bs_var is Array):
			continue
		for b_var: Variant in (bs_var as Array):
			if not (b_var is Dictionary):
				continue
			var imp_b: Dictionary = b_var
			var hit: Dictionary = _find_matching_project_beat(imp_b, by_uid, by_ch_seq, by_seq)
			if hit.is_empty():
				unmatched_beats.append(imp_b)
				continue
			var ch_id: String = str(hit["chapter_id"])
			var cell: Dictionary = hit["cell"]
			var uid: String = str(cell.get("beat_uid", ""))
			var skey: String = ProjectSchemaCls.make_script_key(ch_id, uid)
			if not matched_keys.has(skey):
				matched_keys[skey] = true
				updated_count += 1
			_update_cell_from_import(cell, imp_b, beat_scripts, skey)
	var added_count: int = 0
	var focus_ch_id: String = target_chapter_id
	if not unmatched_beats.is_empty():
		var target_ch: Dictionary = _resolve_or_create_target_chapter(project, target_chapter_id)
		focus_ch_id = str(target_ch.get("id", ""))
		added_count = _append_narrative_beats_to_chapter(
			project, target_ch, beat_scripts, unmatched_beats
		)
		ScreenplayModelCls.ensure_chapter_seq_codes(target_ch, project)
	var preserved_count: int = maxi(0, total_existing - updated_count)
	return {
		"ok": (updated_count + added_count) > 0,
		"error": "" if (updated_count + added_count) > 0 else "No beats imported",
		"error_code": "" if (updated_count + added_count) > 0 else "no_beats_imported",
		"beats_updated": updated_count,
		"beats_added": added_count,
		"beats_preserved": preserved_count,
		"chapters_added": 0,
		"chapter_id": focus_ch_id,
		"preserved_lines_count": int(payload.get("preserved_lines_count", 0))
	}


static func _apply_add_or_append(
	project: Dictionary,
	payload: Dictionary,
	mode: String,
	target_chapter_id: String,
	beat_scripts: Dictionary
) -> Dictionary:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		project["chapters"] = []
	var proj_chapters: Array = project["chapters"]
	var imp_chs: Array = payload["chapters"]
	var added_count: int = 0
	var chapters_added: int = 0
	var focus_ch_id: String = target_chapter_id
	if mode == "append_current":
		var target_ch: Dictionary = _resolve_or_create_target_chapter(project, target_chapter_id)
		focus_ch_id = str(target_ch.get("id", ""))
		var all_beats: Array[Dictionary] = []
		for ch_var: Variant in imp_chs:
			if ch_var is Dictionary and (ch_var as Dictionary).get("beats") is Array:
				for b_var: Variant in ((ch_var as Dictionary)["beats"] as Array):
					if b_var is Dictionary:
						all_beats.append(b_var as Dictionary)
		added_count = _append_narrative_beats_to_chapter(project, target_ch, beat_scripts, all_beats)
		ScreenplayModelCls.ensure_chapter_seq_codes(target_ch, project)
	else:
		var next_num: int = proj_chapters.size() + 1
		for ch_var: Variant in imp_chs:
			if not (ch_var is Dictionary):
				continue
			var ich: Dictionary = ch_var
			var ch_title: String = str(ich.get("title", "Chapter %d" % next_num)).strip_edges()
			if ch_title.is_empty():
				ch_title = "Chapter %d" % next_num
			var new_ch_id: String = _make_unique_chapter_id(proj_chapters, next_num)
			var new_ch: Dictionary = ProjectSchemaCls.create_chapter(
				next_num, ch_title, 3, 3, 4, str(ich.get("mission", "")), new_ch_id
			)
			var lens: String = str(ich.get("craft_lens_id", "none")).strip_edges()
			new_ch["craft_lens_id"] = "none" if lens.is_empty() else lens
			new_ch["story_text"] = str(ich.get("story_text", ""))
			proj_chapters.append(new_ch)
			if chapters_added == 0:
				focus_ch_id = new_ch_id
			chapters_added += 1
			next_num += 1
			var ibs: Array[Dictionary] = []
			var bs_var: Variant = ich.get("beats")
			if bs_var is Array:
				for b_var: Variant in (bs_var as Array):
					if b_var is Dictionary:
						ibs.append(b_var as Dictionary)
			added_count += _append_narrative_beats_to_chapter(project, new_ch, beat_scripts, ibs)
			ScreenplayModelCls.ensure_chapter_seq_codes(new_ch, project)
	return {
		"ok": added_count > 0,
		"error": "" if added_count > 0 else "No beats imported",
		"error_code": "" if added_count > 0 else "no_beats_imported",
		"beats_updated": 0,
		"beats_added": added_count,
		"beats_preserved": 0,
		"chapters_added": chapters_added,
		"chapter_id": focus_ch_id,
		"preserved_lines_count": int(payload.get("preserved_lines_count", 0))
	}


static func _build_project_beat_lookup(
	project: Dictionary,
	target_chapter_id: String
) -> Dictionary:
	var by_uid: Dictionary = {}
	var by_ch_seq: Dictionary = {}
	var by_seq: Dictionary = {}
	var total: int = 0
	var chs_var: Variant = project.get("chapters")
	if not (chs_var is Array):
		return {"by_uid": by_uid, "by_ch_seq": by_ch_seq, "by_seq": by_seq, "total_existing": 0}
	for ch_var: Variant in (chs_var as Array):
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
		for c_var: Variant in (cells_var as Dictionary).values():
			if not (c_var is Dictionary):
				continue
			var cell: Dictionary = c_var
			total += 1
			var rec: Dictionary = {"chapter_id": ch_id, "cell": cell}
			var uid: String = str(cell.get("beat_uid", "")).strip_edges()
			if not uid.is_empty():
				by_uid[uid] = rec
			var seq: String = str(cell.get("seq_code", "")).strip_edges()
			if not seq.is_empty():
				if ch_id == target_chapter_id:
					by_ch_seq[seq] = rec
				if not by_seq.has(seq):
					by_seq[seq] = rec
	return {"by_uid": by_uid, "by_ch_seq": by_ch_seq, "by_seq": by_seq, "total_existing": total}


static func _find_matching_project_beat(
	imp_b: Dictionary,
	by_uid: Dictionary,
	by_ch_seq: Dictionary,
	by_seq: Dictionary
) -> Dictionary:
	var uid: String = str(imp_b.get("beat_uid", "")).strip_edges()
	if not uid.is_empty() and by_uid.has(uid):
		return by_uid[uid]
	var seq: String = str(imp_b.get("seq_code", "")).strip_edges()
	if not seq.is_empty():
		if by_ch_seq.has(seq):
			return by_ch_seq[seq]
		if by_seq.has(seq):
			return by_seq[seq]
	return {}


static func _update_cell_from_import(
	cell: Dictionary,
	imp_b: Dictionary,
	beat_scripts: Dictionary,
	skey: String
) -> void:
	var body: String = str(imp_b.get("body", "")).strip_edges()
	if not body.is_empty():
		beat_scripts[skey] = body
	var title: String = str(imp_b.get("title", "")).strip_edges()
	if not title.is_empty():
		cell["custom_title"] = title
	var syn: String = str(imp_b.get("synopsis", "")).strip_edges()
	if not syn.is_empty():
		cell["synopsis"] = syn
	var links_var: Variant = imp_b.get("links")
	if links_var is Array and not (links_var as Array).is_empty():
		cell["links"] = ProjectSchemaCls.normalize_cell_links(links_var)


static func _resolve_or_create_target_chapter(
	project: Dictionary,
	target_chapter_id: String
) -> Dictionary:
	var chs_var: Variant = project.get("chapters")
	if not (chs_var is Array):
		project["chapters"] = []
	var proj_chapters: Array = project["chapters"]
	for ch_var: Variant in proj_chapters:
		if ch_var is Dictionary and str((ch_var as Dictionary).get("id", "")) == target_chapter_id:
			return ch_var as Dictionary
	if not proj_chapters.is_empty() and proj_chapters[0] is Dictionary:
		return proj_chapters[0] as Dictionary
	var created: Dictionary = ProjectSchemaCls.create_chapter(1, "Chapter 1", 3, 3, 4, "", "ch_1")
	proj_chapters.append(created)
	return created


static func _make_unique_chapter_id(proj_chapters: Array, start_num: int) -> String:
	var used: Dictionary = {}
	for ch_var: Variant in proj_chapters:
		if ch_var is Dictionary:
			used[str((ch_var as Dictionary).get("id", ""))] = true
	var n: int = maxi(1, start_num)
	while used.has("ch_%d" % n):
		n += 1
	return "ch_%d" % n


static func _append_narrative_beats_to_chapter(
	project: Dictionary,
	chapter: Dictionary,
	beat_scripts: Dictionary,
	beats: Array[Dictionary]
) -> int:
	var mat: Dictionary = chapter["matrix"]
	var cells: Dictionary = mat["cells"]
	var act_count: int = maxi(1, int(mat.get("act_count", 3)))
	var cols: int = maxi(1, int(mat.get("cols_per_act", 3)))
	var rows: int = maxi(1, int(mat.get("rows", 4)))
	var ch_id: String = str(chapter.get("id", "ch_1"))
	var added: int = 0
	var slot: int = 0
	for imp_b: Dictionary in beats:
		var per_act: int = rows * cols
		while true:
			var a_i: int = mini(slot / per_act, act_count - 1)
			var rem: int = slot - a_i * per_act
			var r_i: int = rem / cols
			var c_i: int = rem % cols
			var coord: String = "a%d_r%d_c%d" % [a_i, r_i, c_i]
			slot += 1
			if not cells.has(coord):
				if r_i >= rows:
					rows = r_i + 1
					mat["rows"] = rows
				var uid: String = ProjectSchemaCls.next_beat_uid(project)
				var title: String = str(imp_b.get("title", "")).strip_edges()
				if title.is_empty():
					title = "Beat %d" % (added + 1)
				cells[coord] = {
					"beat_uid": uid,
					"seq_code": str(imp_b.get("seq_code", "")).strip_edges(),
					"custom_title": title,
					"beat_ids": imp_b.get("beat_ids", []),
					"tags": imp_b.get("tags", []),
					"synopsis": str(imp_b.get("synopsis", "")).strip_edges(),
					"notes": "",
					"entity_tags": EntityRegistryCls.normalize_entity_tags(
						imp_b.get("entity_tags")
					),
					"locked": false,
					"is_custom": (imp_b.get("beat_ids", []) as Array).is_empty(),
					"links": ProjectSchemaCls.normalize_cell_links(imp_b.get("links"))
				}
				var fm: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
					imp_b.get("framework_meta")
				)
				if not fm.is_empty():
					(cells[coord] as Dictionary)["framework_meta"] = fm
				var body: String = str(imp_b.get("body", "")).strip_edges()
				if not body.is_empty():
					beat_scripts[ProjectSchemaCls.make_script_key(ch_id, uid)] = body
				added += 1
				break
	return added
