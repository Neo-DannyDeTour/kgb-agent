## Twee 3 (.twee) narrative exporter following the IFTF Twee 3 specification.
class_name TweeNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

## Default Twine 2 story format metadata emitted in `:: StoryData`.
const STORY_FORMAT: String = "Harlowe"
const STORY_FORMAT_VERSION: String = "3.3.9"


## Exports a project (or single chapter) to valid Twee 3 (`.twee`) text.
static func export_project(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var model: Dictionary = NarrativeExportModelCls.build(project, chapter_filter_id, lang)
	return export_model(model)


## Emits valid Twee 3 text from a canonical `NarrativeExportModel` dictionary.
static func export_model(model: Dictionary) -> String:
	var proj_var: Variant = model.get("project")
	var proj: Dictionary = proj_var if proj_var is Dictionary else {}
	var proj_id: String = str(proj.get("id", "kgb_project"))
	var proj_title: String = _sanitize_single_line(str(proj.get("title", "Untitled Project")))
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	var start_passage: String = "start"
	if not beats.is_empty():
		var first_var: Variant = beats[0]
		if first_var is Dictionary:
			start_passage = str((first_var as Dictionary).get("node_id", "start"))
	var ifid: String = NarrativeExportModelCls.make_deterministic_uuid(
		"kgb-twee3:%s:%s" % [proj_id, proj_title]
	)
	var story_data: Dictionary = {
		"ifid": ifid,
		"format": STORY_FORMAT,
		"format-version": STORY_FORMAT_VERSION,
		"start": start_passage,
		"zoom": 1
	}
	var entities: Array[Dictionary] = NarrativeExportModelCls.get_model_entities(model)
	var entity_map: Dictionary = NarrativeExportModelCls.build_entity_map(model)
	var lines: Array[String] = [
		":: StoryTitle",
		proj_title,
		"",
		":: StoryData",
		JSON.stringify(story_data, "\t", true),
		""
	]
	if beats.is_empty():
		lines.append(":: start [empty] {\"position\":\"100,100\",\"size\":\"100,100\"}")
		lines.append("No beats in export scope.")
		if not entities.is_empty():
			lines.append("")
			_append_bible_entities_passage(lines, entities)
		return "\n".join(lines).strip_edges() + "\n"
	for idx: int in range(beats.size()):
		var beat_var: Variant = beats[idx]
		if not (beat_var is Dictionary):
			continue
		_append_beat_passage(lines, beat_var, idx, entity_map)
	if not entities.is_empty():
		_append_bible_entities_passage(lines, entities)
	return "\n".join(lines).strip_edges() + "\n"


## Appends a structured `:: GameBibleEntities [kgb_bible]` JSON data passage.
static func _append_bible_entities_passage(
	lines: Array[String],
	entities: Array[Dictionary]
) -> void:
	lines.append(":: GameBibleEntities [kgb_bible]")
	lines.append(JSON.stringify({"entities": entities}, "\t", true))
	lines.append("")


## Appends one Twee 3 passage (`:: Name [tags] {json}`) with body and `[[...]]` links.
static func _append_beat_passage(
	lines: Array[String],
	beat: Dictionary,
	idx: int,
	entity_map: Dictionary = {}
) -> void:
	var node_id: String = str(beat.get("node_id", "seq_0100_b_1"))
	var seq_code: String = str(beat.get("seq_code", ""))
	var seq_label: String = str(beat.get("seq_label", ""))
	var beat_uid: String = str(beat.get("beat_uid", ""))
	var ch_id: String = str(beat.get("chapter_id", ""))
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var ch_title: String = str(beat.get("chapter_title", ""))
	var heading: String = _sanitize_single_line(str(beat.get("heading", "")))
	var act: int = int(beat.get("act", 0))
	var row: int = int(beat.get("row", 0))
	var col: int = int(beat.get("col", 0))
	var pos_x: int = 100 + (act * 4 + col) * 160
	var pos_y: int = 100 + ((ch_num - 1) * 8 + row) * 140
	if pos_x < 100 or pos_y < 100:
		pos_x = 100 + (idx % 6) * 160
		pos_y = 100 + (idx / 6) * 140
	var tags: Array[String] = _build_passage_tags(
		beat, seq_code, beat_uid, ch_id, entity_map
	)
	var meta: Dictionary = {
		"position": "%d,%d" % [pos_x, pos_y],
		"size": "100,100",
		"beat_uid": beat_uid,
		"seq_code": seq_code,
		"seq_label": seq_label,
		"chapter_id": ch_id,
		"chapter_title": ch_title,
		"beat_ids": beat.get("beat_ids", []),
		"entity_tags": beat.get("entity_tags", {}),
		"entity_slugs": beat.get("entity_slugs", []),
		"synopsis": _sanitize_single_line(str(beat.get("synopsis", "")))
	}
	var meta_json: String = JSON.stringify(meta, "", true)
	lines.append(":: %s [%s] %s" % [node_id, " ".join(tags), meta_json])
	if not heading.is_empty():
		lines.append(_escape_twee_line(heading))
		lines.append("")
	_append_passage_body(lines, beat)
	_append_passage_links(lines, beat)
	lines.append("")


## Builds space-separated Twee 3 passage tags (no spaces/brackets inside tags).
static func _build_passage_tags(
	beat: Dictionary,
	seq_code: String,
	beat_uid: String,
	ch_id: String,
	entity_map: Dictionary = {}
) -> Array[String]:
	var tags: Array[String] = [
		"seq_%s" % NarrativeExportModelCls.sanitize_identifier(seq_code, "0000"),
		"beat_uid_%s" % NarrativeExportModelCls.sanitize_identifier(beat_uid, "b_0"),
		"chapter_%s" % NarrativeExportModelCls.sanitize_identifier(ch_id, "ch_1")
	]
	var ids_var: Variant = beat.get("beat_ids")
	if ids_var is Array:
		for bid_var: Variant in (ids_var as Array):
			tags.append("beat_%d" % int(bid_var))
	var custom_var: Variant = beat.get("tags")
	if custom_var is Array:
		for t_var: Variant in (custom_var as Array):
			var clean_t: String = NarrativeExportModelCls.sanitize_identifier(str(t_var), "")
			if not clean_t.is_empty() and not tags.has(clean_t):
				tags.append(clean_t)
	for ent: Dictionary in NarrativeExportModelCls.resolve_beat_entities(beat, entity_map):
		var etype: String = NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("type", "character")), "character"
		)
		var slug: String = NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("slug", "")), ""
		)
		if slug.is_empty():
			continue
		var tok: String = "%s_%s" % [etype, slug]
		if not tags.has(tok):
			tags.append(tok)
	return tags


## Appends formatted Fountain body lines inside a Twee 3 passage.
static func _append_passage_body(lines: Array[String], beat: Dictionary) -> void:
	var blocks_var: Variant = beat.get("blocks")
	var blocks: Array = blocks_var if blocks_var is Array else []
	if blocks.is_empty():
		return
	for blk_var: Variant in blocks:
		if not (blk_var is Dictionary):
			continue
		var blk: Dictionary = blk_var
		var b_type: String = str(blk.get("type", "action"))
		var text: String = str(blk.get("text", "")).strip_edges()
		if text.is_empty() or b_type == "character":
			continue
		if b_type == "dialogue":
			var speaker: String = str(blk.get("character", "")).strip_edges()
			if not speaker.is_empty():
				lines.append(_escape_twee_line("%s: %s" % [speaker, text]))
			else:
				lines.append(_escape_twee_line(text))
		elif b_type == "parenthetical":
			var p_char: String = str(blk.get("character", "")).strip_edges()
			var line_txt: String = "%s %s" % [p_char, text] if not p_char.is_empty() else text
			lines.append(_escape_twee_line(line_txt))
		else:
			lines.append(_escape_twee_line(text))


## Appends Twine `[[Label->target]]` links for outgoing beat links.
static func _append_passage_links(lines: Array[String], beat: Dictionary) -> void:
	var links_var: Variant = beat.get("links")
	var links: Array = links_var if links_var is Array else []
	if links.is_empty():
		return
	lines.append("")
	for link_var: Variant in links:
		if not (link_var is Dictionary):
			continue
		var link: Dictionary = link_var
		var target: String = str(link.get("target_node_id", ""))
		var label: String = _sanitize_link_label(str(link.get("label", "")))
		if label.is_empty():
			label = "Next"
		lines.append("[[%s->%s]]" % [label, target])


## Escapes leading `::` in passage body lines per IFTF Twee 3 specification.
static func _escape_twee_line(text: String) -> String:
	var clean: String = _sanitize_single_line(text)
	if clean.begins_with("::"):
		return "\\" + clean
	return clean


## Sanitizes link display text so it cannot break `[[label->target]]` syntax.
static func _sanitize_link_label(text: String) -> String:
	var clean: String = _sanitize_single_line(text)
	return clean.replace("[", "(").replace("]", ")").replace("->", " - ")


## Collapses newlines and trims whitespace to a single line.
static func _sanitize_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()
