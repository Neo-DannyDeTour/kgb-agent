## Yarn Spinner (.yarn) narrative exporter following Yarn Spinner v2 tags & metadata docs.
class_name YarnNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")


## Exports a project (or single chapter) to valid `.yarn` script text.
static func export_project(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var model: Dictionary = NarrativeExportModelCls.build(project, chapter_filter_id, lang)
	return export_model(model)


## Emits valid `.yarn` text from a canonical `NarrativeExportModel` dictionary.
static func export_model(model: Dictionary) -> String:
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	var entity_map: Dictionary = NarrativeExportModelCls.build_entity_map(model)
	var lines: Array[String] = []
	if beats.is_empty():
		lines.append("title: start")
		lines.append("tags: empty")
		lines.append("---")
		lines.append("// No beats in export scope.")
		lines.append("===")
		return "\n".join(lines) + "\n"
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		_append_beat_node(lines, beat_var, entity_map)
	return "\n".join(lines).strip_edges() + "\n"


## Appends one Yarn Spinner node with metadata headers, `#line:` IDs, and `<<jump>>` transitions.
static func _append_beat_node(
	lines: Array[String],
	beat: Dictionary,
	entity_map: Dictionary = {}
) -> void:
	var node_id: String = str(beat.get("node_id", "seq_0100_b_1"))
	var seq_code: String = _sanitize_header_val(str(beat.get("seq_code", "")))
	var seq_label: String = _sanitize_header_val(str(beat.get("seq_label", "")))
	var beat_uid: String = _sanitize_header_val(str(beat.get("beat_uid", "")))
	var ch_id: String = _sanitize_header_val(str(beat.get("chapter_id", "")))
	var heading: String = _sanitize_single_line(str(beat.get("heading", "")))
	var safe_uid: String = NarrativeExportModelCls.sanitize_identifier(beat_uid, "b_0")
	var tag_tokens: Array[String] = _build_node_tags(
		beat, seq_code, beat_uid, ch_id, entity_map
	)
	var entity_pairs: Array[String] = _build_entity_header_pairs(beat, entity_map)
	lines.append("title: %s" % node_id)
	lines.append("tags: %s" % " ".join(tag_tokens))
	lines.append("seq: %s" % seq_label)
	lines.append("beat_uid: %s" % beat_uid)
	lines.append("chapter: %s" % ch_id)
	if not entity_pairs.is_empty():
		lines.append("entities: %s" % " ".join(entity_pairs))
	lines.append("---")
	if not heading.is_empty():
		lines.append("// %s" % heading)
	var line_counter: int = _append_beat_blocks(lines, beat, safe_uid)
	_append_beat_transitions(lines, beat, safe_uid, line_counter)
	lines.append("===")
	lines.append("")


## Builds space-separated Yarn node `tags:` tokens for seq, uid, chapter, KGB beats, and entities.
static func _build_node_tags(
	beat: Dictionary,
	seq_code: String,
	beat_uid: String,
	ch_id: String,
	entity_map: Dictionary = {}
) -> Array[String]:
	var tokens: Array[String] = [
		"seq_%s" % NarrativeExportModelCls.sanitize_identifier(seq_code, "0000"),
		"beat_uid_%s" % NarrativeExportModelCls.sanitize_identifier(beat_uid, "b_0"),
		"chapter_%s" % NarrativeExportModelCls.sanitize_identifier(ch_id, "ch_1")
	]
	var ids_var: Variant = beat.get("beat_ids")
	if ids_var is Array:
		for bid_var: Variant in (ids_var as Array):
			tokens.append("kgb_%d" % int(bid_var))
	var tags_var: Variant = beat.get("tags")
	if tags_var is Array:
		for t_var: Variant in (tags_var as Array):
			var clean_t: String = NarrativeExportModelCls.sanitize_identifier(str(t_var), "")
			if not clean_t.is_empty() and not tokens.has(clean_t):
				tokens.append(clean_t)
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
		if not tokens.has(tok):
			tokens.append(tok)
	return tokens


## Builds deduplicated `<type>:<slug>` pairs for the Yarn `entities:` node header.
static func _build_entity_header_pairs(
	beat: Dictionary,
	entity_map: Dictionary
) -> Array[String]:
	var pairs: Array[String] = []
	for ent: Dictionary in NarrativeExportModelCls.resolve_beat_entities(beat, entity_map):
		var etype: String = NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("type", "character")), "character"
		)
		var slug: String = NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("slug", "")), ""
		)
		if slug.is_empty():
			continue
		var pair: String = _sanitize_header_val("%s:%s" % [etype, slug])
		if not pair.is_empty() and not pairs.has(pair):
			pairs.append(pair)
	return pairs


## Appends Fountain blocks as Yarn dialogue/narration lines with unique `#line:<uid>_<idx>` IDs.
static func _append_beat_blocks(
	lines: Array[String],
	beat: Dictionary,
	safe_uid: String
) -> int:
	var blocks_var: Variant = beat.get("blocks")
	var blocks: Array = blocks_var if blocks_var is Array else []
	if blocks.is_empty():
		lines.append("// (Empty beat)")
		return 1
	var line_idx: int = 1
	for blk_var: Variant in blocks:
		if not (blk_var is Dictionary):
			continue
		var blk: Dictionary = blk_var
		var b_type: String = str(blk.get("type", "action"))
		var text: String = str(blk.get("text", "")).strip_edges()
		if text.is_empty() or b_type == "character":
			continue
		if b_type == "seq_heading" or b_type == "scene_heading" \
				or b_type == "transition" or b_type == "note":
			lines.append("// %s" % _sanitize_single_line(text))
		elif b_type == "parenthetical":
			var p_char: String = str(blk.get("character", "")).strip_edges()
			var prefix: String = "%s " % p_char if not p_char.is_empty() else ""
			lines.append("// %s%s" % [prefix, _sanitize_single_line(text)])
		elif b_type == "dialogue":
			var speaker: String = _escape_yarn_text(str(blk.get("character", "")).strip_edges())
			var spoken: String = _escape_yarn_text(text)
			var line_tag: String = "#line:%s_%d" % [safe_uid, line_idx]
			if not speaker.is_empty():
				lines.append("%s: %s %s" % [speaker, spoken, line_tag])
			else:
				lines.append("%s %s" % [spoken, line_tag])
			line_idx += 1
		else:
			var line_tag: String = "#line:%s_%d" % [safe_uid, line_idx]
			lines.append("%s %s" % [_escape_yarn_text(text), line_tag])
			line_idx += 1
	return line_idx


## Appends Yarn `<<jump target>>` or shortcut option branches for outgoing links.
static func _append_beat_transitions(
	lines: Array[String],
	beat: Dictionary,
	safe_uid: String,
	start_line_idx: int
) -> void:
	var links_var: Variant = beat.get("links")
	var links: Array = links_var if links_var is Array else []
	if links.is_empty():
		return
	if links.size() == 1:
		var only_var: Variant = links[0]
		if only_var is Dictionary:
			var only: Dictionary = only_var
			var label: String = str(only.get("label", "")).strip_edges()
			var target: String = str(only.get("target_node_id", ""))
			if not label.is_empty():
				lines.append("-> %s #line:%s_%d" % [
					_escape_yarn_text(label), safe_uid, start_line_idx
				])
				lines.append("    <<jump %s>>" % target)
			else:
				lines.append("<<jump %s>>" % target)
			return
	var line_idx: int = start_line_idx
	for idx: int in range(links.size()):
		var link_var: Variant = links[idx]
		if not (link_var is Dictionary):
			continue
		var link: Dictionary = link_var
		var target: String = str(link.get("target_node_id", ""))
		var label: String = str(link.get("label", "")).strip_edges()
		if label.is_empty():
			label = "Option %d" % (idx + 1)
		lines.append("-> %s #line:%s_%d" % [_escape_yarn_text(label), safe_uid, line_idx])
		lines.append("    <<jump %s>>" % target)
		line_idx += 1


## Escapes Yarn Spinner special syntax characters inside dialogue or option text.
static func _escape_yarn_text(text: String) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("\\", "\\\\")
	s = s.replace("{", "\\{").replace("}", "\\}")
	s = s.replace("<<", "\\<<").replace(">>", "\\>>")
	s = s.replace("#", "\\#").replace("//", "\\/\\/")
	return s


## Sanitizes a Yarn header value so it cannot break header parsing or delimiters.
static func _sanitize_header_val(text: String) -> String:
	return _sanitize_single_line(text).replace("---", "-").replace("===", "=")


## Collapses newlines and trims whitespace to a single line.
static func _sanitize_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()
