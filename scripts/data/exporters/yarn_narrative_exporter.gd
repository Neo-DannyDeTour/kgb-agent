## Yarn Spinner (.yarn) narrative exporter following Yarn Spinner v2 tags & metadata docs.
class_name YarnNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
## Persistent line ID registry preload.
const LineIdRegistryCls = preload("res://scripts/data/line_id_registry.gd")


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
	var chapter_map: Dictionary = _build_chapter_map(model)
	var entity_map: Dictionary = NarrativeExportModelCls.build_entity_map(model)
	var lines: Array[String] = []
	_append_metadata_block(lines, model)
	if beats.is_empty():
		lines.append("title: start")
		lines.append("tags: empty")
		lines.append("---")
		lines.append("// No beats in export scope.")
		lines.append("===")
		return "\n".join(lines) + "\n"
	var flag_names: Array[String] = NarrativeExportModelCls.collect_flag_conditions(model)
	var empty_flags: Array[String] = []
	var emitted_declares: bool = false
	for beat_var: Variant in beats:
		if not (beat_var is Dictionary):
			continue
		var node_flags: Array[String] = flag_names if not emitted_declares else empty_flags
		emitted_declares = true
		_append_beat_node(lines, beat_var, chapter_map, entity_map, node_flags)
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


## Appends a non-playable file-level comment block for Bible v2 and chapter treatments.
static func _append_metadata_block(lines: Array[String], model: Dictionary) -> void:
	var meta_lines: Array[String] = []
	var bible_var: Variant = model.get("bible")
	var bible: Dictionary = bible_var if bible_var is Dictionary else {}
	var mech: String = _sanitize_header_val(str(bible.get("gameplay_mechanics", "")))
	if not mech.is_empty():
		meta_lines.append("// @kgb.bible.gameplay_mechanics: %s" % mech)
	var arch_var: Variant = bible.get("propp_archetypes")
	if arch_var is Dictionary:
		var arch: Dictionary = arch_var
		for key: String in NarrativeExportModelCls.PROPP_ARCHETYPE_KEYS:
			var val: String = _sanitize_header_val(str(arch.get(key, "")))
			if not val.is_empty():
				meta_lines.append("// @kgb.bible.propp_archetype.%s: %s" % [key, val])
	var arch_links_var: Variant = bible.get("propp_archetype_links")
	if arch_links_var is Dictionary:
		var arch_links: Dictionary = arch_links_var
		for key: String in NarrativeExportModelCls.PROPP_ARCHETYPE_KEYS:
			var link_var: Variant = arch_links.get(key)
			if not (link_var is Dictionary):
				continue
			var link: Dictionary = link_var
			var eid: String = _sanitize_header_val(str(link.get("entity_id", "")))
			if eid.is_empty():
				continue
			var parts: Array[String] = ["entity_id=%s" % eid]
			var slug: String = _sanitize_header_val(str(link.get("entity_slug", "")))
			if not slug.is_empty():
				parts.append("entity_slug=%s" % slug)
			var dname: String = _sanitize_header_val(str(link.get("display_name", "")))
			if not dname.is_empty():
				parts.append("display_name=%s" % dname)
			meta_lines.append(
				"// @kgb.bible.propp_archetype_link.%s: %s" % [key, " | ".join(parts)]
			)
	var ents_var: Variant = bible.get("entities")
	if ents_var is Array:
		for ent_var: Variant in (ents_var as Array):
			if ent_var is Dictionary:
				meta_lines.append("// @kgb.bible.entity: %s" % _format_entity_comment(ent_var))
	var chs_var: Variant = model.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if not (ch_var is Dictionary):
				continue
			var ch: Dictionary = ch_var
			var cid: String = _sanitize_header_val(str(ch.get("id", "")))
			var treatment: String = _sanitize_header_val(str(ch.get("story_text", "")))
			if not cid.is_empty() and not treatment.is_empty():
				meta_lines.append("// @kgb.chapter.%s.story_text: %s" % [cid, treatment])
	if meta_lines.is_empty():
		return
	lines.append("// @kgb_metadata_start")
	lines.append_array(meta_lines)
	lines.append("// @kgb_metadata_end")
	lines.append("")


## Formats one Bible v2 entity dictionary as a sanitized single-line Yarn comment payload.
static func _format_entity_comment(ent: Dictionary) -> String:
	var etype: String = _sanitize_header_val(str(ent.get("type", "character")))
	var slug: String = _sanitize_header_val(str(ent.get("slug", "")))
	var dname: String = _sanitize_header_val(str(ent.get("display_name", slug)))
	var parts: Array[String] = ["%s:%s" % [etype, slug], dname]
	var role: String = _sanitize_header_val(str(ent.get("role", "")))
	if not role.is_empty():
		parts.append("role=%s" % role)
	var summary: String = _sanitize_header_val(str(ent.get("summary", "")))
	if not summary.is_empty():
		parts.append("summary=%s" % summary)
	if bool(ent.get("is_protagonist", false)):
		parts.append("protagonist=true")
	return " | ".join(parts)


## Appends one Yarn Spinner node with metadata headers, `#line:` IDs, and `<<jump>>` transitions.
static func _append_beat_node(
	lines: Array[String],
	beat: Dictionary,
	chapter_map: Dictionary = {},
	entity_map: Dictionary = {},
	declared_flags: Array[String] = []
) -> void:
	var node_id: String = str(beat.get("node_id", "beat_b_1"))
	var seq_code: String = _sanitize_header_val(str(beat.get("seq_code", "")))
	var seq_label: String = _sanitize_header_val(str(beat.get("seq_label", "")))
	var beat_uid: String = _sanitize_header_val(str(beat.get("beat_uid", "")))
	var raw_ch_id: String = str(beat.get("chapter_id", ""))
	var ch_id: String = _sanitize_header_val(raw_ch_id)
	var heading: String = _sanitize_header_val(str(beat.get("heading", "")))
	var safe_prefix: String = LineIdRegistryCls.prefix_from_node_id(node_id)
	var ch_var: Variant = chapter_map.get(raw_ch_id)
	var ch: Dictionary = ch_var if ch_var is Dictionary else {}
	var tag_tokens: Array[String] = _build_node_tags(
		beat, ch, seq_code, beat_uid, ch_id, entity_map
	)
	var entity_pairs: Array[String] = _build_entity_header_pairs(beat, entity_map)
	lines.append("title: %s" % node_id)
	lines.append("tags: %s" % " ".join(tag_tokens))
	lines.append("seq: %s" % seq_label)
	lines.append("beat_uid: %s" % beat_uid)
	lines.append("chapter: %s" % ch_id)
	_append_structuralist_headers(lines, beat, ch)
	if not entity_pairs.is_empty():
		lines.append("entities: %s" % " ".join(entity_pairs))
	lines.append("---")
	for flag_name: String in declared_flags:
		lines.append("<<declare $%s = false>>" % flag_name)
	if not heading.is_empty():
		lines.append("// %s" % heading)
	var line_counter: int = _append_beat_blocks(lines, beat, safe_prefix)
	_append_beat_transitions(lines, beat, safe_prefix, line_counter)
	lines.append("===")
	lines.append("")


## Appends optional Yarn v2 custom headers for chapter structuralist metadata and beat entities.
static func _append_structuralist_headers(
	lines: Array[String],
	beat: Dictionary,
	ch: Dictionary
) -> void:
	var lens_id: String = _sanitize_header_val(str(ch.get("craft_lens_id", "none")))
	if not lens_id.is_empty() and lens_id != "none":
		lines.append("craft_lens: %s" % lens_id)
	var propp_var: Variant = ch.get("propp")
	if propp_var is Dictionary:
		var formula: String = _sanitize_header_val(
			str((propp_var as Dictionary).get("formula_string", ""))
		)
		if not formula.is_empty():
			lines.append("propp_formula: %s" % formula)
	var mods_var: Variant = ch.get("backtracking_mods")
	if mods_var is Array and not (mods_var as Array).is_empty():
		var clean_mods: Array[String] = []
		for mod_var: Variant in (mods_var as Array):
			var cm: String = _sanitize_header_val(str(mod_var))
			if not cm.is_empty():
				clean_mods.append(cm)
		if not clean_mods.is_empty():
			lines.append("backtracking_mods: %s" % "; ".join(clean_mods))
	var fmeta_var: Variant = beat.get("framework_meta")
	if fmeta_var is Dictionary:
		var fmeta: Dictionary = fmeta_var
		var fw_id: String = _sanitize_header_val(str(fmeta.get("framework_id", "")))
		if not fw_id.is_empty():
			lines.append("framework_id: %s" % fw_id)
			var stage_id: String = _sanitize_header_val(str(fmeta.get("stage_id", "")))
			if not stage_id.is_empty():
				lines.append("framework_stage: %s" % stage_id)
			var sym: String = _sanitize_header_val(str(fmeta.get("propp_symbol", "")))
			if not sym.is_empty():
				lines.append("propp_symbol: %s" % sym)
			var sub: String = _sanitize_header_val(str(fmeta.get("propp_subtype", "")))
			if not sub.is_empty():
				lines.append("propp_subtype: %s" % sub)
			var mv_idx: int = maxi(0, int(fmeta.get("move_index", 0)))
			var mv_lbl: String = _sanitize_header_val(str(fmeta.get("move_label", "")))
			if not mv_lbl.is_empty():
				lines.append("propp_move: %s" % mv_lbl)
			elif mv_idx > 0:
				lines.append("propp_move: Move %d" % mv_idx)
			if mv_idx > 0:
				lines.append("propp_move_index: %d" % mv_idx)
			var rep: int = maxi(1, int(fmeta.get("repeat", 1)))
			if rep > 1:
				lines.append("propp_repeat: %d" % rep)


## Builds space-separated Yarn node `tags:` tokens for seq, uid, chapter, KGB beats, and entities.
static func _build_node_tags(
	beat: Dictionary,
	ch: Dictionary,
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
	var lens_id: String = str(ch.get("craft_lens_id", "none")).strip_edges()
	if not lens_id.is_empty() and lens_id != "none":
		var clean_lens: String = "lens_%s" % NarrativeExportModelCls.sanitize_identifier(
			lens_id, "custom"
		)
		if not tokens.has(clean_lens):
			tokens.append(clean_lens)
	var slugs_var: Variant = beat.get("entity_slugs")
	if slugs_var is Array:
		for slug_var: Variant in (slugs_var as Array):
			var clean_s: String = NarrativeExportModelCls.sanitize_identifier(str(slug_var), "")
			if not clean_s.is_empty():
				var etok: String = "entity_%s" % clean_s
				if not tokens.has(etok):
					tokens.append(etok)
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
			var raw_speaker: String = str(blk.get("character", "")).strip_edges()
			var speaker: String = _escape_yarn_text(raw_speaker, true)
			var lid: String = str(blk.get("line_id", "")).strip_edges()
			if lid.is_empty():
				lid = "%s_%d" % [safe_uid, line_idx]
			var line_tag: String = "#line:%s" % lid
			if not speaker.is_empty():
				var spoken: String = _escape_yarn_text(text, false)
				lines.append("%s: %s %s" % [speaker, spoken, line_tag])
			else:
				lines.append("%s %s" % [_escape_yarn_text(text, true), line_tag])
			line_idx += 1
		else:
			var lid: String = str(blk.get("line_id", "")).strip_edges()
			if lid.is_empty():
				lid = "%s_%d" % [safe_uid, line_idx]
			var line_tag: String = "#line:%s" % lid
			lines.append("%s %s" % [_escape_yarn_text(text, true), line_tag])
			line_idx += 1
	return line_idx


## Appends Yarn `<<jump target>>` or shortcut option branches for outgoing links.
static func _append_beat_transitions(
	lines: Array[String],
	beat: Dictionary,
	safe_uid: String,
	start_line_idx: int
) -> void:
	_append_external_link_comments(lines, beat)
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
			var cond: Dictionary = NarrativeExportModelCls.parse_flag_condition(
				str(only.get("condition", ""))
			)
			if not label.is_empty():
				var only_lid: String = str(only.get("line_id", "")).strip_edges()
				_append_yarn_option(lines, label, target, safe_uid, start_line_idx, cond, only_lid)
			else:
				_append_yarn_jump(lines, target, cond)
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
		var cond: Dictionary = NarrativeExportModelCls.parse_flag_condition(
			str(link.get("condition", ""))
		)
		var lid: String = str(link.get("line_id", "")).strip_edges()
		_append_yarn_option(lines, label, target, safe_uid, line_idx, cond, lid)
		line_idx += 1


## Appends a Yarn shortcut option with optional `<<if ...>>` guard or `// @condition:` comment.
static func _append_yarn_option(
	lines: Array[String],
	label: String,
	target: String,
	safe_uid: String,
	line_idx: int,
	cond: Dictionary,
	line_id: String = ""
) -> void:
	var safe_label: String = _escape_yarn_text(label, true)
	var lid: String = line_id if not line_id.is_empty() else "%s_%d" % [safe_uid, line_idx]
	if bool(cond.get("is_flag", false)):
		var flag_name: String = str(cond.get("flag", ""))
		var expr: String = (
			("not $%s" % flag_name) if bool(cond.get("negated", false)) else ("$%s" % flag_name)
		)
		lines.append("-> %s <<if %s>> #line:%s" % [safe_label, expr, lid])
		lines.append("    <<jump %s>>" % target)
		return
	if not bool(cond.get("is_empty", true)):
		var note: String = _sanitize_header_val(str(cond.get("raw", "")))
		if not note.is_empty():
			lines.append("// @condition: %s" % note)
	lines.append("-> %s #line:%s" % [safe_label, lid])
	lines.append("    <<jump %s>>" % target)


## Appends a Yarn `<<jump>>` statement with optional `<<if ...>>` block or `// @condition:` comment.
static func _append_yarn_jump(
	lines: Array[String],
	target: String,
	cond: Dictionary
) -> void:
	if bool(cond.get("is_flag", false)):
		var flag_name: String = str(cond.get("flag", ""))
		var expr: String = (
			("not $%s" % flag_name) if bool(cond.get("negated", false)) else ("$%s" % flag_name)
		)
		lines.append("<<if %s>>" % expr)
		lines.append("    <<jump %s>>" % target)
		lines.append("<<endif>>")
		return
	if not bool(cond.get("is_empty", true)):
		var note: String = _sanitize_header_val(str(cond.get("raw", "")))
		if not note.is_empty():
			lines.append("// @condition: %s" % note)
	lines.append("<<jump %s>>" % target)


## Appends sanitized Yarn comments preserving cross-chapter links severed by chapter filtering.
static func _append_external_link_comments(lines: Array[String], beat: Dictionary) -> void:
	var ext_var: Variant = beat.get("external_links")
	if not (ext_var is Array):
		return
	for item_var: Variant in (ext_var as Array):
		if not (item_var is Dictionary):
			continue
		var ext_link: Dictionary = item_var
		var lbl: String = _sanitize_header_val(str(ext_link.get("label", "")))
		var tgt_ch: String = _sanitize_header_val(str(ext_link.get("target_chapter_id", "")))
		var tgt_uid: String = _sanitize_header_val(str(ext_link.get("target_beat_uid", "")))
		var tgt_nid: String = _sanitize_header_val(str(ext_link.get("target_node_id", "")))
		var label_part: String = "%s -> " % lbl if not lbl.is_empty() else ""
		lines.append(
			"// EXTERNAL LINK: %s%s / %s (%s)" % [label_part, tgt_ch, tgt_uid, tgt_nid]
		)


## Escapes Yarn Spinner special syntax characters inside dialogue, narration, or option text.
static func _escape_yarn_text(text: String, escape_colons: bool = true) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("\\", "\\\\")
	s = s.replace("{", "\\{").replace("}", "\\}")
	s = s.replace("<<", "\\<<").replace(">>", "\\>>")
	s = s.replace("#", "\\#").replace("//", "\\/\\/")
	if escape_colons:
		s = s.replace(":", "\\:")
	if s.begins_with("->"):
		s = "\\->" + s.substr(2)
	elif s.begins_with("---"):
		s = s.replace("---", "\\-\\-\\-")
	elif s.begins_with("==="):
		s = s.replace("===", "\\=\\=\\=")
	return s


## Sanitizes a Yarn header or comment value so it cannot break header parsing or delimiters.
static func _sanitize_header_val(text: String) -> String:
	var s: String = _sanitize_single_line(text)
	s = s.replace("---", "-").replace("===", "=").replace("//", "/").replace("#", "")
	s = s.replace("::", ":").replace("[", "(").replace("]", ")")
	return s.strip_edges()


## Collapses newlines and trims whitespace to a single line.
static func _sanitize_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()
