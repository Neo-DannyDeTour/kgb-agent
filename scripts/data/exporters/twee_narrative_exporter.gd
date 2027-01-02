## Twee 3 (.twee) narrative exporter following the IFTF Twee 3 specification.
class_name TweeNarrativeExporter
extends RefCounted

## Canonical model preload.
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")

## ProppArchetypeLinks preload for non-ASCII Propp symbol number lookup in tags.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Default Twine 2 story format metadata emitted in `:: StoryData`.
const STORY_FORMAT: String = "Harlowe"
const STORY_FORMAT_VERSION: String = "3.3.9"

## Cached regex matching Harlowe macro calls `(name:` in passage prose.
static var _harlowe_macro_re: RegEx = null
## Cached regex matching Harlowe temp-variable leading `_` sigils in passage prose.
static var _harlowe_temp_var_re: RegEx = null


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
	var chapter_map: Dictionary = _build_chapter_map(model)
	_append_metadata_passage(lines, model)
	if beats.is_empty():
		lines.append(":: start [empty] {\"position\":\"100,100\",\"size\":\"100,100\"}")
		lines.append("No beats in export scope.")
		if not entities.is_empty():
			lines.append("")
			_append_bible_entities_passage(lines, entities)
		return "\n".join(lines).strip_edges() + "\n"
	var flag_names: Array[String] = NarrativeExportModelCls.collect_flag_conditions(model)
	if not flag_names.is_empty():
		_append_startup_flags_passage(lines, flag_names)
	for idx: int in range(beats.size()):
		var beat_var: Variant = beats[idx]
		if not (beat_var is Dictionary):
			continue
		_append_beat_passage(lines, beat_var, idx, chapter_map, entity_map)
	if not entities.is_empty():
		_append_bible_entities_passage(lines, entities)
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


## Appends a dedicated non-playable JSON metadata passage for Bible v2 and chapter structures.
static func _append_metadata_passage(lines: Array[String], model: Dictionary) -> void:
	var payload: Dictionary = {
		"bible": model.get("bible", {}),
		"chapters": model.get("chapters", [])
	}
	var meta_hdr: String = (
		":: KGBMetadata [metadata nonplayable] {\"position\":\"100,20\",\"size\":\"100,100\"}"
	)
	lines.append(meta_hdr)
	lines.append(JSON.stringify(payload, "\t", true))
	lines.append("")


## Appends a Harlowe `startup` passage declaring false defaults for flag conditions.
static func _append_startup_flags_passage(
	lines: Array[String],
	flag_names: Array[String]
) -> void:
	lines.append(":: KGBInit [startup]")
	for flag_name: String in flag_names:
		lines.append("(set: $%s to false)" % flag_name)
	lines.append("")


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
	chapter_map: Dictionary = {},
	entity_map: Dictionary = {}
) -> void:
	var node_id: String = str(beat.get("node_id", "beat_b_1"))
	var seq_code: String = str(beat.get("seq_code", ""))
	var seq_label: String = str(beat.get("seq_label", ""))
	var beat_uid: String = str(beat.get("beat_uid", ""))
	var ch_id: String = str(beat.get("chapter_id", ""))
	var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
	var ch_title: String = str(beat.get("chapter_title", ""))
	var heading: String = _sanitize_single_line(str(beat.get("heading", "")))
	var ch_var: Variant = chapter_map.get(ch_id)
	var ch: Dictionary = ch_var if ch_var is Dictionary else {}
	var propp_var: Variant = ch.get("propp")
	var propp: Dictionary = propp_var if propp_var is Dictionary else {}
	var act: int = int(beat.get("act", 0))
	var row: int = int(beat.get("row", 0))
	var col: int = int(beat.get("col", 0))
	var pos_x: int = 100 + (act * 4 + col) * 160
	var pos_y: int = 100 + ((ch_num - 1) * 8 + row) * 140
	if pos_x < 100 or pos_y < 100:
		pos_x = 100 + (idx % 6) * 160
		pos_y = 100 + (idx / 6) * 140
	var tags: Array[String] = _build_passage_tags(
		beat, ch, seq_code, beat_uid, ch_id, entity_map
	)
	var meta: Dictionary = {
		"position": "%d,%d" % [pos_x, pos_y],
		"size": "100,100",
		"beat_uid": beat_uid,
		"seq_code": seq_code,
		"seq_label": seq_label,
		"chapter_id": ch_id,
		"chapter_title": ch_title,
		"craft_lens_id": str(ch.get("craft_lens_id", "none")),
		"propp_formula": str(propp.get("formula_string", "")),
		"backtracking_mods": ch.get("backtracking_mods", []),
		"beat_ids": beat.get("beat_ids", []),
		"entity_tags": beat.get("entity_tags", {}),
		"entity_slugs": beat.get("entity_slugs", []),
		"entity_names": beat.get("entity_names", []),
		"entity_tag_line": str(beat.get("entity_tag_line", "")),
		"synopsis": _sanitize_single_line(str(beat.get("synopsis", ""))),
		"line_map": _build_passage_line_map(beat)
	}
	var fmeta_var: Variant = beat.get("framework_meta")
	if fmeta_var is Dictionary and not (fmeta_var as Dictionary).is_empty():
		meta["framework_meta"] = fmeta_var
	var ext_meta_var: Variant = beat.get("external_links")
	if ext_meta_var is Array and not (ext_meta_var as Array).is_empty():
		meta["external_links"] = ext_meta_var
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
	ch: Dictionary,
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
	var lens_id: String = str(ch.get("craft_lens_id", "none")).strip_edges()
	if not lens_id.is_empty() and lens_id != "none":
		var clean_lens: String = "lens_%s" % NarrativeExportModelCls.sanitize_identifier(
			lens_id, "custom"
		)
		if not tags.has(clean_lens):
			tags.append(clean_lens)
	var slugs_var: Variant = beat.get("entity_slugs")
	if slugs_var is Array:
		for slug_var: Variant in (slugs_var as Array):
			var clean_s: String = NarrativeExportModelCls.sanitize_identifier(str(slug_var), "")
			if not clean_s.is_empty():
				var etok: String = "entity_%s" % clean_s
				if not tags.has(etok):
					tags.append(etok)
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
	var fmeta_var: Variant = beat.get("framework_meta")
	if fmeta_var is Dictionary:
		var fmeta: Dictionary = fmeta_var
		var fw_id: String = NarrativeExportModelCls.sanitize_identifier(
			str(fmeta.get("framework_id", "")), ""
		)
		if not fw_id.is_empty():
			var fw_tok: String = "framework_%s" % fw_id
			if not tags.has(fw_tok):
				tags.append(fw_tok)
			var stage_id: String = NarrativeExportModelCls.sanitize_identifier(
				str(fmeta.get("stage_id", "")), ""
			)
			if not stage_id.is_empty():
				var st_tok: String = "stage_%s" % stage_id
				if not tags.has(st_tok):
					tags.append(st_tok)
			var raw_sym: String = str(fmeta.get("propp_symbol", "")).strip_edges()
			if not raw_sym.is_empty():
				var clean_sym: String = ""
				if not _has_ascii_alnum(raw_sym):
					var fn_num: int = ProppArchetypeLinksCls.get_symbol_number(raw_sym)
					if fn_num >= 0:
						clean_sym = "fn_%d" % fn_num
				if clean_sym.is_empty():
					clean_sym = NarrativeExportModelCls.sanitize_identifier(raw_sym, "")
				if not clean_sym.is_empty():
					var sym_tok: String = "propp_%s" % clean_sym
					if not tags.has(sym_tok):
						tags.append(sym_tok)
			var mv_idx: int = maxi(0, int(fmeta.get("move_index", 0)))
			if mv_idx > 0:
				var mv_tok: String = "move_%d" % mv_idx
				if not tags.has(mv_tok):
					tags.append(mv_tok)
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
		if b_type == "note":
			var clean_note: String = _sanitize_html_comment(text)
			if not clean_note.is_empty():
				lines.append("<!-- %s -->" % clean_note)
		elif b_type == "dialogue":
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


## Appends Twine `[[Label->target]]` links (with Harlowe guards/comments) and external link stubs.
static func _append_passage_links(lines: Array[String], beat: Dictionary) -> void:
	var links_var: Variant = beat.get("links")
	var links: Array = links_var if links_var is Array else []
	var ext_var: Variant = beat.get("external_links")
	var ext_links: Array = ext_var if ext_var is Array else []
	if links.is_empty() and ext_links.is_empty():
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
		var link_markup: String = "[[%s->%s]]" % [label, target]
		var cond: Dictionary = NarrativeExportModelCls.parse_flag_condition(
			str(link.get("condition", ""))
		)
		if bool(cond.get("is_flag", false)):
			var flag_name: String = str(cond.get("flag", ""))
			var expr: String = (
				("not $%s" % flag_name)
				if bool(cond.get("negated", false))
				else ("$%s" % flag_name)
			)
			lines.append("(if: %s)[ %s ]" % [expr, link_markup])
			continue
		if not bool(cond.get("is_empty", true)):
			var note: String = _sanitize_html_comment(str(cond.get("raw", "")))
			if not note.is_empty():
				lines.append("<!-- @condition: %s -->" % note)
		lines.append(link_markup)
	for ext_item_var: Variant in ext_links:
		if not (ext_item_var is Dictionary):
			continue
		var ext_link: Dictionary = ext_item_var
		var lbl: String = _sanitize_html_comment(str(ext_link.get("label", "")))
		var tgt_ch: String = _sanitize_html_comment(str(ext_link.get("target_chapter_id", "")))
		var tgt_uid: String = _sanitize_html_comment(str(ext_link.get("target_beat_uid", "")))
		var tgt_nid: String = _sanitize_html_comment(str(ext_link.get("target_node_id", "")))
		var label_part: String = "%s -> " % lbl if not lbl.is_empty() else ""
		lines.append(
			"<!-- EXTERNAL LINK: %s%s / %s (%s) -->" % [label_part, tgt_ch, tgt_uid, tgt_nid]
		)


## Escapes Twee 3 / Harlowe 3.3.9 control sequences in passage body lines.
static func _escape_twee_line(text: String) -> String:
	var clean: String = _sanitize_single_line(text)
	clean = clean.replace("[[", "&#91;&#91;").replace("]]", "&#93;&#93;")
	clean = _escape_harlowe_syntax(clean)
	if clean.begins_with("::"):
		return "\\" + clean
	return clean


## Escapes Harlowe macro calls `(name:` and variable sigils `$` and leading `_`.
static func _escape_harlowe_syntax(text: String) -> String:
	if _harlowe_macro_re == null:
		_harlowe_macro_re = RegEx.new()
		_harlowe_macro_re.compile("\\(([A-Za-z0-9_-]+):")
	if _harlowe_temp_var_re == null:
		_harlowe_temp_var_re = RegEx.new()
		_harlowe_temp_var_re.compile("(?<![A-Za-z0-9_])_(?=[A-Za-z0-9_])")
	var out: String = _harlowe_macro_re.sub(text, "&#40;$1:", true)
	out = out.replace("$", "&#36;")
	out = _harlowe_temp_var_re.sub(out, "&#95;", true)
	return out


## Sanitizes a Fountain note block for safe emission inside an HTML comment (`<!-- ... -->`).
static func _sanitize_html_comment(text: String) -> String:
	var clean: String = _sanitize_single_line(text)
	if clean.begins_with("[[") and clean.ends_with("]]") and clean.length() >= 4:
		clean = clean.substr(2, clean.length() - 4).strip_edges()
	clean = clean.replace("[[", "&#91;&#91;").replace("]]", "&#93;&#93;")
	while clean.contains("--"):
		clean = clean.replace("--", "-")
	return clean.strip_edges()


## Sanitizes link display text so it cannot break `[[label->target]]` syntax.
static func _sanitize_link_label(text: String) -> String:
	var clean: String = _sanitize_single_line(text)
	clean = clean.replace("[", "(").replace("]", ")")
	clean = clean.replace("->", " - ").replace("<-", " - ").replace("|", "/")
	return clean.strip_edges()


## Builds a deterministic `line_id -> text` map for all localizable blocks and links in `beat`.
static func _build_passage_line_map(beat: Dictionary) -> Dictionary:
	var line_map: Dictionary = {}
	var blocks_var: Variant = beat.get("blocks")
	if blocks_var is Array:
		for blk_var: Variant in (blocks_var as Array):
			if not (blk_var is Dictionary):
				continue
			var blk: Dictionary = blk_var
			var lid: String = str(blk.get("line_id", "")).strip_edges()
			if not lid.is_empty():
				line_map[lid] = _escape_twee_line(str(blk.get("text", "")))
	var links_var: Variant = beat.get("links")
	if links_var is Array:
		var links: Array = links_var
		for idx: int in range(links.size()):
			var lnk_var: Variant = links[idx]
			if not (lnk_var is Dictionary):
				continue
			var lnk: Dictionary = lnk_var
			var lid: String = str(lnk.get("line_id", "")).strip_edges()
			if lid.is_empty():
				continue
			var label: String = _sanitize_single_line(str(lnk.get("label", "")))
			if label.is_empty():
				label = "Option %d" % (idx + 1)
			line_map[lid] = label
	return line_map


## Collapses newlines and trims whitespace to a single line.
static func _sanitize_single_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()


## Returns true if `text` contains at least one ASCII alphanumeric character (`A-Z`, `a-z`, `0-9`).
static func _has_ascii_alnum(text: String) -> bool:
	for i: int in range(text.length()):
		var code: int = text.unicode_at(i)
		if (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
		):
			return true
	return false
