## Ink (.ink) narrative exporter following the official inkle/ink authoring specification.
class_name InkNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")


## Exports a project (or single chapter) to valid `.ink` script text.
static func export_project(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var model: Dictionary = NarrativeExportModelCls.build(project, chapter_filter_id, lang)
	return export_model(model)


## Emits valid `.ink` text from a canonical `NarrativeExportModel` dictionary.
static func export_model(model: Dictionary) -> String:
	var proj_var: Variant = model.get("project")
	var proj: Dictionary = proj_var if proj_var is Dictionary else {}
	var proj_title: String = _sanitize_single_line(str(proj.get("title", "Untitled Project")))
	var entities: Array[Dictionary] = NarrativeExportModelCls.get_model_entities(model)
	var entity_map: Dictionary = NarrativeExportModelCls.build_entity_map(model)
	var lines: Array[String] = [
		"// Exported from KGB Agent — %s" % proj_title,
		""
	]
	if not entities.is_empty():
		_append_bible_entities_comment(lines, entities)
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	if beats.is_empty():
		lines.append("// No beats in export scope.")
		lines.append("-> END")
		return "\n".join(lines) + "\n"
	var first_beat_var: Variant = beats[0]
	var first_beat: Dictionary = first_beat_var if first_beat_var is Dictionary else {}
	var first_knot: String = str(first_beat.get("node_id", "seq_0100_b_1"))
	lines.append("-> %s" % first_knot)
	lines.append("")
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		_append_beat_knot(lines, beat_var, entity_map)
	return "\n".join(lines).strip_edges() + "\n"


## Appends a sanitized top-of-file comment block summarizing structured Game Bible entities.
static func _append_bible_entities_comment(
	lines: Array[String],
	entities: Array[Dictionary]
) -> void:
	lines.append("// Game Bible Entities:")
	for ent: Dictionary in entities:
		var etype: String = NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("type", "character")), "character"
		)
		var slug: String = NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("slug", "")), ""
		)
		if slug.is_empty():
			continue
		var dname: String = _sanitize_single_line(str(ent.get("display_name", slug)))
		var role: String = _sanitize_single_line(str(ent.get("role", "")))
		var summary: String = _sanitize_single_line(str(ent.get("summary", "")))
		var is_protag: bool = (
			etype == "character" and bool(ent.get("is_protagonist", false))
		)
		var line: String = "// - [%s] %s (%s:%s)" % [etype, dname, etype, slug]
		if is_protag:
			line += " [protagonist]"
		if not role.is_empty():
			line += " [%s]" % role
		if not summary.is_empty():
			line += " — %s" % summary
		lines.append(line)
	lines.append("")


## Appends one sanitized Ink knot (`=== knot ===`) with metadata tags, body, and diverts.
static func _append_beat_knot(
	lines: Array[String],
	beat: Dictionary,
	entity_map: Dictionary = {}
) -> void:
	var node_id: String = str(beat.get("node_id", "seq_0100_b_1"))
	var seq_code: String = _sanitize_tag(str(beat.get("seq_code", "")))
	var seq_label: String = _sanitize_tag(str(beat.get("seq_label", "")))
	var beat_uid: String = _sanitize_tag(str(beat.get("beat_uid", "")))
	var ch_id: String = _sanitize_tag(str(beat.get("chapter_id", "")))
	var ch_title: String = _sanitize_tag(str(beat.get("chapter_title", "")))
	var heading: String = _sanitize_single_line(str(beat.get("heading", "")))
	lines.append("=== %s ===" % node_id)
	if not heading.is_empty():
		lines.append("// %s" % heading)
	lines.append("# seq:%s" % seq_code)
	lines.append("# seq_label:%s" % seq_label)
	lines.append("# beat_uid:%s" % beat_uid)
	lines.append("# chapter:%s" % ch_id)
	if not ch_title.is_empty():
		lines.append("# chapter_title:%s" % ch_title)
	var kgb_var: Variant = beat.get("kgb_beats")
	if kgb_var is Array:
		for ref_var: Variant in (kgb_var as Array):
			if ref_var is Dictionary:
				var ref: Dictionary = ref_var
				var bid: int = int(ref.get("id", 0))
				var b_title: String = _sanitize_tag(str(ref.get("title", "")))
				lines.append("# beat:%d:%s" % [bid, b_title])
	var tags_var: Variant = beat.get("tags")
	if tags_var is Array:
		for tag_var: Variant in (tags_var as Array):
			var clean_tag: String = _sanitize_tag(str(tag_var))
			if not clean_tag.is_empty():
				lines.append("# tag:%s" % clean_tag)
	var seen_ent_tags: Dictionary = {}
	for ent: Dictionary in NarrativeExportModelCls.resolve_beat_entities(beat, entity_map):
		var etype: String = _sanitize_tag(NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("type", "character")), "character"
		))
		var slug: String = _sanitize_tag(NarrativeExportModelCls.sanitize_identifier(
			str(ent.get("slug", "")), ""
		))
		if slug.is_empty():
			continue
		var tag_str: String = "%s:%s" % [etype, slug]
		if not seen_ent_tags.has(tag_str):
			seen_ent_tags[tag_str] = true
			lines.append("# %s" % tag_str)
	_append_beat_blocks(lines, beat)
	_append_beat_transitions(lines, beat)
	lines.append("")


## Appends structured Fountain blocks formatted as valid Ink prose/dialogue lines.
static func _append_beat_blocks(lines: Array[String], beat: Dictionary) -> void:
	var blocks_var: Variant = beat.get("blocks")
	var blocks: Array = blocks_var if blocks_var is Array else []
	if blocks.is_empty():
		lines.append("// (Empty beat)")
		return
	var emitted_content: bool = false
	for blk_var: Variant in blocks:
		if not (blk_var is Dictionary):
			continue
		var blk: Dictionary = blk_var
		var b_type: String = str(blk.get("type", "action"))
		var text: String = str(blk.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		if b_type == "character":
			continue
		if b_type == "seq_heading" or b_type == "note":
			lines.append("// %s" % _sanitize_single_line(text))
		elif b_type == "scene_heading":
			lines.append("# scene:%s" % _sanitize_tag(text))
		elif b_type == "transition":
			lines.append("// %s" % _sanitize_single_line(text))
		elif b_type == "parenthetical":
			var p_char: String = str(blk.get("character", "")).strip_edges()
			if not p_char.is_empty():
				lines.append("// %s %s" % [p_char, _sanitize_single_line(text)])
			else:
				lines.append("// %s" % _sanitize_single_line(text))
		elif b_type == "dialogue":
			var speaker: String = _escape_ink_text(str(blk.get("character", "")).strip_edges())
			var spoken: String = _escape_ink_text(text)
			if not speaker.is_empty():
				lines.append("%s: %s" % [speaker, spoken])
			else:
				lines.append(spoken)
			emitted_content = true
		else:
			lines.append(_escape_ink_text(text))
			emitted_content = true
	if not emitted_content:
		lines.append("// (No spoken/action lines)")


## Appends Ink diverts (`->`) or branching choices (`* [Label] -> target`) for outgoing links.
static func _append_beat_transitions(lines: Array[String], beat: Dictionary) -> void:
	var links_var: Variant = beat.get("links")
	var links: Array = links_var if links_var is Array else []
	if links.is_empty():
		lines.append("-> END")
		return
	if links.size() == 1:
		var only_var: Variant = links[0]
		if only_var is Dictionary:
			var only: Dictionary = only_var
			var label: String = str(only.get("label", "")).strip_edges()
			var target: String = str(only.get("target_node_id", ""))
			if not label.is_empty():
				lines.append("* [%s] -> %s" % [_escape_ink_choice(label), target])
			else:
				lines.append("-> %s" % target)
			return
	for idx: int in range(links.size()):
		var link_var: Variant = links[idx]
		if not (link_var is Dictionary):
			continue
		var link: Dictionary = link_var
		var target: String = str(link.get("target_node_id", ""))
		var label: String = str(link.get("label", "")).strip_edges()
		if label.is_empty():
			label = "Continue %d" % (idx + 1)
		lines.append("* [%s] -> %s" % [_escape_ink_choice(label), target])


## Escapes Ink control sequences in spoken/narration lines.
static func _escape_ink_text(text: String) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("\\", "\\\\")
	s = s.replace("{", "\\{").replace("}", "\\}").replace("|", "\\|")
	s = s.replace("#", "\\#").replace("//", "\\/\\/").replace("/*", "\\/*")
	s = s.replace("->", "-\\>")
	return s


## Escapes square brackets and Ink syntax inside choice text `[...]`.
static func _escape_ink_choice(text: String) -> String:
	return _escape_ink_text(text).replace("[", "(").replace("]", ")")


## Sanitizes text for an Ink `# key:value` tag (single line, no `#` or `//`).
static func _sanitize_tag(text: String) -> String:
	return _sanitize_single_line(text).replace("#", "").replace("//", "/")


## Collapses newlines and trims whitespace to a safe single line.
static func _sanitize_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()
