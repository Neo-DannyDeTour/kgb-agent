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
		"// Exported from KGB Agent — %s" % proj_title
	]
	var chapter_map: Dictionary = _build_chapter_map(model)
	_append_metadata_header(lines, model)
	if not entities.is_empty():
		_append_bible_entities_comment(lines, entities)
	else:
		lines.append("")
	var beats_var: Variant = model.get("beats")
	var beats: Array = beats_var if beats_var is Array else []
	if beats.is_empty():
		lines.append("// No beats in export scope.")
		lines.append("-> END")
		return "\n".join(lines) + "\n"
	var flag_names: Array[String] = NarrativeExportModelCls.collect_flag_conditions(model)
	if not flag_names.is_empty():
		for flag_name: String in flag_names:
			lines.append("VAR %s = false" % flag_name)
		lines.append("")
	var first_beat_var: Variant = beats[0]
	var first_beat: Dictionary = first_beat_var if first_beat_var is Dictionary else {}
	var first_knot: String = str(first_beat.get("node_id", "beat_b_1"))
	lines.append("-> %s" % first_knot)
	lines.append("")
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		_append_beat_knot(lines, beat_var, chapter_map, entity_map)
	return "\n".join(lines).strip_edges() + "\n"


## Builds a `chapter_id -> chapter Dictionary` lookup map from `model["chapters"]`.
static func _build_chapter_map(model: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var chs_var: Variant = model.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				var ch: Dictionary = ch_var
				var cid: String = str(ch.get("id", ""))
				if not cid.is_empty():
					out[cid] = ch
	return out


## Appends structured single-line header comments for Bible v2 metadata and chapter treatments.
static func _append_metadata_header(lines: Array[String], model: Dictionary) -> void:
	var bible_var: Variant = model.get("bible")
	var bible: Dictionary = bible_var if bible_var is Dictionary else {}
	var mech: String = _sanitize_comment(str(bible.get("gameplay_mechanics", "")))
	if not mech.is_empty():
		lines.append("// @kgb.bible.gameplay_mechanics: %s" % mech)
	var arch_var: Variant = bible.get("propp_archetypes")
	if arch_var is Dictionary:
		var arch: Dictionary = arch_var
		for key: String in NarrativeExportModelCls.PROPP_ARCHETYPE_KEYS:
			var val: String = _sanitize_comment(str(arch.get(key, "")))
			if not val.is_empty():
				lines.append("// @kgb.bible.propp_archetype.%s: %s" % [key, val])
	var arch_links_var: Variant = bible.get("propp_archetype_links")
	if arch_links_var is Dictionary:
		var arch_links: Dictionary = arch_links_var
		for key: String in NarrativeExportModelCls.PROPP_ARCHETYPE_KEYS:
			var link_var: Variant = arch_links.get(key)
			if not (link_var is Dictionary):
				continue
			var link: Dictionary = link_var
			var eid: String = _sanitize_tag(str(link.get("entity_id", "")))
			if eid.is_empty():
				continue
			var parts: Array[String] = ["entity_id=%s" % eid]
			var slug: String = _sanitize_tag(str(link.get("entity_slug", "")))
			if not slug.is_empty():
				parts.append("entity_slug=%s" % slug)
			var dname: String = _sanitize_comment(str(link.get("display_name", "")))
			if not dname.is_empty():
				parts.append("display_name=%s" % dname)
			lines.append(
				"// @kgb.bible.propp_archetype_link.%s: %s" % [key, " | ".join(parts)]
			)
	var ents_var: Variant = bible.get("entities")
	if ents_var is Array:
		for ent_var: Variant in (ents_var as Array):
			if ent_var is Dictionary:
				lines.append("// @kgb.bible.entity: %s" % _format_entity_comment(ent_var))
	var chs_var: Variant = model.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if not (ch_var is Dictionary):
				continue
			var ch: Dictionary = ch_var
			var cid: String = _sanitize_tag(str(ch.get("id", "")))
			var treatment: String = _sanitize_comment(str(ch.get("story_text", "")))
			if not cid.is_empty() and not treatment.is_empty():
				lines.append("// @kgb.chapter.%s.story_text: %s" % [cid, treatment])


## Formats one Bible v2 entity dictionary as a sanitized single-line comment payload.
static func _format_entity_comment(ent: Dictionary) -> String:
	var etype: String = _sanitize_tag(str(ent.get("type", "character")))
	var slug: String = _sanitize_tag(str(ent.get("slug", "")))
	var dname: String = _sanitize_comment(str(ent.get("display_name", slug)))
	var parts: Array[String] = ["%s:%s" % [etype, slug], dname]
	var role: String = _sanitize_comment(str(ent.get("role", "")))
	if not role.is_empty():
		parts.append("role=%s" % role)
	var summary: String = _sanitize_comment(str(ent.get("summary", "")))
	if not summary.is_empty():
		parts.append("summary=%s" % summary)
	if bool(ent.get("is_protagonist", false)):
		parts.append("protagonist=true")
	return " | ".join(parts)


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
	chapter_map: Dictionary = {},
	entity_map: Dictionary = {}
) -> void:
	var node_id: String = str(beat.get("node_id", "beat_b_1"))
	var seq_code: String = _sanitize_tag(str(beat.get("seq_code", "")))
	var seq_label: String = _sanitize_tag(str(beat.get("seq_label", "")))
	var beat_uid: String = _sanitize_tag(str(beat.get("beat_uid", "")))
	var raw_ch_id: String = str(beat.get("chapter_id", ""))
	var ch_id: String = _sanitize_tag(raw_ch_id)
	var ch_title: String = _sanitize_tag(str(beat.get("chapter_title", "")))
	var heading: String = _sanitize_comment(str(beat.get("heading", "")))
	var ch_var: Variant = chapter_map.get(raw_ch_id)
	var ch: Dictionary = ch_var if ch_var is Dictionary else {}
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
	_append_structuralist_tags(lines, beat, ch)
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


## Appends chapter structuralist tags and per-beat entity slug tags to an Ink knot.
static func _append_structuralist_tags(
	lines: Array[String],
	beat: Dictionary,
	ch: Dictionary
) -> void:
	var lens_id: String = _sanitize_tag(str(ch.get("craft_lens_id", "none")))
	if not lens_id.is_empty() and lens_id != "none":
		lines.append("# craft_lens:%s" % lens_id)
	var propp_var: Variant = ch.get("propp")
	if propp_var is Dictionary:
		var formula: String = _sanitize_tag(
			str((propp_var as Dictionary).get("formula_string", ""))
		)
		if not formula.is_empty():
			lines.append("# propp_formula:%s" % formula)
	var mods_var: Variant = ch.get("backtracking_mods")
	if mods_var is Array:
		for mod_var: Variant in (mods_var as Array):
			var clean_mod: String = _sanitize_tag(str(mod_var))
			if not clean_mod.is_empty():
				lines.append("# backtracking_mod:%s" % clean_mod)
	var slugs_var: Variant = beat.get("entity_slugs")
	if slugs_var is Array:
		for slug_var: Variant in (slugs_var as Array):
			var clean_slug: String = _sanitize_tag(str(slug_var))
			if not clean_slug.is_empty():
				lines.append("# entity:%s" % clean_slug)
	var fmeta_var: Variant = beat.get("framework_meta")
	if fmeta_var is Dictionary:
		var fmeta: Dictionary = fmeta_var
		var fw_id: String = _sanitize_tag(str(fmeta.get("framework_id", "")))
		if not fw_id.is_empty():
			lines.append("# framework:%s" % fw_id)
			var stage_id: String = _sanitize_tag(str(fmeta.get("stage_id", "")))
			if not stage_id.is_empty():
				lines.append("# framework_stage:%s" % stage_id)
			var sym: String = _sanitize_tag(str(fmeta.get("propp_symbol", "")))
			if not sym.is_empty():
				lines.append("# propp_symbol:%s" % sym)
			var sub: String = _sanitize_tag(str(fmeta.get("propp_subtype", "")))
			if not sub.is_empty():
				lines.append("# propp_subtype:%s" % sub)
			var mv_idx: int = maxi(0, int(fmeta.get("move_index", 0)))
			var mv_lbl: String = _sanitize_tag(str(fmeta.get("move_label", "")))
			if not mv_lbl.is_empty():
				lines.append("# propp_move:%s" % mv_lbl)
			elif mv_idx > 0:
				lines.append("# propp_move:Move %d" % mv_idx)
			if mv_idx > 0:
				lines.append("# propp_move_index:%d" % mv_idx)
			var rep: int = maxi(1, int(fmeta.get("repeat", 1)))
			if rep > 1:
				lines.append("# propp_repeat:%d" % rep)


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
			var lid: String = str(blk.get("line_id", "")).strip_edges()
			var id_suffix: String = " #id:%s" % _sanitize_tag(lid) if not lid.is_empty() else ""
			if not speaker.is_empty():
				lines.append("%s: %s%s" % [speaker, spoken, id_suffix])
			else:
				lines.append("%s%s" % [spoken, id_suffix])
			emitted_content = true
		else:
			var lid: String = str(blk.get("line_id", "")).strip_edges()
			var id_suffix: String = " #id:%s" % _sanitize_tag(lid) if not lid.is_empty() else ""
			lines.append("%s%s" % [_escape_ink_text(text), id_suffix])
			emitted_content = true
	if not emitted_content:
		lines.append("// (No spoken/action lines)")


## Appends Ink diverts (`->`) or sticky branching choices (`+ [Label] -> target`) for links.
static func _append_beat_transitions(lines: Array[String], beat: Dictionary) -> void:
	_append_external_link_comments(lines, beat)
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
			var cond: Dictionary = NarrativeExportModelCls.parse_flag_condition(
				str(only.get("condition", ""))
			)
			if not label.is_empty():
				var only_lid: String = str(only.get("line_id", "")).strip_edges()
				_append_ink_choice(lines, label, target, cond, only_lid)
			else:
				_append_ink_divert(lines, target, cond)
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
		var cond: Dictionary = NarrativeExportModelCls.parse_flag_condition(
			str(link.get("condition", ""))
		)
		var lid: String = str(link.get("line_id", "")).strip_edges()
		_append_ink_choice(lines, label, target, cond, lid)


## Appends a sticky Ink choice (`+`), adding a native `{flag}` guard or `@condition:` comment.
static func _append_ink_choice(
	lines: Array[String],
	label: String,
	target: String,
	cond: Dictionary,
	line_id: String = ""
) -> void:
	var safe_label: String = _escape_ink_choice(label)
	var id_sfx: String = " #id:%s" % _sanitize_tag(line_id) if not line_id.is_empty() else ""
	if bool(cond.get("is_flag", false)):
		var flag_name: String = str(cond.get("flag", ""))
		var expr: String = ("not %s" % flag_name) if bool(cond.get("negated", false)) else flag_name
		lines.append("+ {%s} [%s] -> %s%s" % [expr, safe_label, target, id_sfx])
		return
	if not bool(cond.get("is_empty", true)):
		var note: String = _sanitize_comment(str(cond.get("raw", "")))
		if not note.is_empty():
			lines.append("// @condition: %s" % note)
	lines.append("+ [%s] -> %s%s" % [safe_label, target, id_sfx])


## Appends a single unlabeled Ink divert (`->`), adding a conditional block or comment if guarded.
static func _append_ink_divert(
	lines: Array[String],
	target: String,
	cond: Dictionary
) -> void:
	if bool(cond.get("is_flag", false)):
		var flag_name: String = str(cond.get("flag", ""))
		var expr: String = ("not %s" % flag_name) if bool(cond.get("negated", false)) else flag_name
		lines.append("{%s:" % expr)
		lines.append("    -> %s" % target)
		lines.append("}")
		lines.append("-> END")
		return
	if not bool(cond.get("is_empty", true)):
		var note: String = _sanitize_comment(str(cond.get("raw", "")))
		if not note.is_empty():
			lines.append("// @condition: %s" % note)
	lines.append("-> %s" % target)


## Appends sanitized Ink comments preserving cross-chapter links severed by chapter filtering.
static func _append_external_link_comments(lines: Array[String], beat: Dictionary) -> void:
	var ext_var: Variant = beat.get("external_links")
	if not (ext_var is Array):
		return
	for item_var: Variant in (ext_var as Array):
		if not (item_var is Dictionary):
			continue
		var ext_link: Dictionary = item_var
		var lbl: String = _sanitize_comment(str(ext_link.get("label", "")))
		var tgt_ch: String = _sanitize_tag(str(ext_link.get("target_chapter_id", "")))
		var tgt_uid: String = _sanitize_tag(str(ext_link.get("target_beat_uid", "")))
		var tgt_nid: String = _sanitize_tag(str(ext_link.get("target_node_id", "")))
		var label_part: String = "%s -> " % lbl if not lbl.is_empty() else ""
		lines.append(
			"// EXTERNAL LINK: %s%s / %s (%s)" % [label_part, tgt_ch, tgt_uid, tgt_nid]
		)


## Escapes Ink control sequences in spoken/narration lines.
static func _escape_ink_text(text: String) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("\\", "\\\\")
	s = s.replace("{", "\\{").replace("}", "\\}").replace("|", "\\|")
	s = s.replace("#", "\\#").replace("//", "\\/\\/").replace("/*", "\\/*")
	s = s.replace("->", "-\\>").replace("<>", "<\\>")
	if s.begins_with("*") or s.begins_with("+") or s.begins_with("-") \
			or s.begins_with("~") or s.begins_with("=") or s.begins_with("<-"):
		s = "\\" + s
	return s


## Escapes square brackets and Ink syntax inside choice text `[...]`.
static func _escape_ink_choice(text: String) -> String:
	return _escape_ink_text(text).replace("[", "(").replace("]", ")")


## Sanitizes text for an Ink `# key:value` tag (single line, no format-reserved tokens).
static func _sanitize_tag(text: String) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("#", "").replace("//", "/").replace("/*", "/").replace("*/", "/")
	s = s.replace("---", "-").replace("===", "=").replace("::", ":")
	s = s.replace("[", "(").replace("]", ")")
	return s.strip_edges()


## Sanitizes text for a single-line Ink `//` comment without format-reserved tokens.
static func _sanitize_comment(text: String) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("//", "/").replace("/*", "/").replace("*/", "/").replace("#", "")
	s = s.replace("---", "-").replace("===", "=").replace("::", ":")
	s = s.replace("[", "(").replace("]", ")")
	return s.strip_edges()


## Collapses newlines and trims whitespace to a safe single line.
static func _sanitize_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()
