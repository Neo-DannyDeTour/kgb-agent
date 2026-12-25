## Pure-GDScript Final Draft (.fdx) XML exporter and XMLParser-based importer.
class_name FdxCodec
extends RefCounted

## ScreenplayModel helper preload (acyclic: does not preload ProjectSchema).
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")


## Exports a project's screenplay (or single chapter) to Final Draft `.fdx` XML.
static func export_project_fdx(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var tp: Dictionary = _extract_title_page(project)
	var beat_scripts: Dictionary = _extract_beat_scripts(project)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		project, chapter_filter_id
	)
	var bodies: Array[String] = []
	for beat: Dictionary in beats:
		var resolved: Dictionary = ScreenplayModelCls.resolve_beat_content(beat, beat_scripts)
		var unified: String = str(resolved.get("unified_body", ""))
		var seq_code: String = str(beat.get("seq_code", "")).strip_edges()
		var custom_title: String = str(beat.get("custom_title", "")).strip_edges()
		var bids: Array[int] = ScreenplayModelCls.extract_beat_ids(beat)
		var heading: String = ScreenplayModelCls.format_beat_heading(
			seq_code, custom_title, bids, lang
		).strip_edges()
		var tag_line: String = str(resolved.get("entity_tag_line", ""))
		var beat_lines: Array[String] = []
		if not heading.is_empty():
			beat_lines.append(heading)
		if not tag_line.is_empty():
			beat_lines.append(tag_line)
		if not unified.is_empty():
			if not beat_lines.is_empty():
				beat_lines.append("")
			beat_lines.append(unified)
		if not beat_lines.is_empty():
			bodies.append("\n".join(beat_lines))
	var combined_fountain: String = "\n\n".join(bodies)
	return export_fountain_to_fdx(combined_fountain, tp)


## Exports Fountain screenplay text and title-page metadata to Final Draft `.fdx` XML.
static func export_fountain_to_fdx(
	fountain_text: String,
	title_page: Dictionary = {}
) -> String:
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(fountain_text)
	var lines: Array[String] = [
		"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\" ?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>"
	]
	var pending_page_break: bool = false
	var idx: int = 0
	var count: int = tokens.size()
	while idx < count:
		var tok: Dictionary = tokens[idx]
		var ttype: String = str(tok.get("type", "action"))
		if ttype == "seq_heading":
			var seq_text: String = str(tok.get("text", "")).strip_edges()
			if not seq_text.is_empty():
				lines.append(_format_fdx_meta_paragraph("seq_heading", seq_text, "    "))
			idx += 1
			continue
		if ttype == "section":
			var raw_sec: String = str(tok.get("raw", "")).strip_edges()
			if _is_entity_tag_line(raw_sec):
				lines.append(_format_fdx_meta_paragraph("entity_tags", raw_sec, "    "))
			idx += 1
			continue
		if ttype in ["blank", "boneyard", "synopsis", "note"]:
			idx += 1
			continue
		if ttype == "page_break":
			pending_page_break = true
			idx += 1
			continue
		if ttype == "character" and not bool(tok.get("dual", false)):
			var left_grp: Dictionary = _collect_dialogue_group(tokens, idx)
			var left_tokens: Array[Dictionary] = left_grp["tokens"]
			var next_idx: int = int(left_grp["next_idx"])
			var peek_idx: int = _skip_ignored_tokens(tokens, next_idx)
			if (
				peek_idx < count
				and str(tokens[peek_idx].get("type", "")) == "character"
				and bool(tokens[peek_idx].get("dual", false))
			):
				var right_grp: Dictionary = _collect_dialogue_group(tokens, peek_idx)
				var right_tokens: Array[Dictionary] = right_grp["tokens"]
				var pb_attr: String = " StartsNewPage=\"Yes\"" if pending_page_break else ""
				pending_page_break = false
				lines.append("    <Paragraph%s>" % pb_attr)
				lines.append("      <DualDialogue>")
				for ltok: Dictionary in left_tokens:
					lines.append(_format_fdx_paragraph(ltok, false, "        "))
				for rtok: Dictionary in right_tokens:
					lines.append(_format_fdx_paragraph(rtok, false, "        "))
				lines.append("      </DualDialogue>")
				lines.append("    </Paragraph>")
				idx = int(right_grp["next_idx"])
				continue
			for l_i: int in range(left_tokens.size()):
				var use_pb: bool = pending_page_break and l_i == 0
				if use_pb:
					pending_page_break = false
				lines.append(_format_fdx_paragraph(left_tokens[l_i], use_pb, "    "))
			idx = next_idx
			continue
		lines.append(_format_fdx_paragraph(tok, pending_page_break, "    "))
		pending_page_break = false
		idx += 1
	lines.append("  </Content>")
	lines.append_array(_build_fdx_title_page(title_page))
	lines.append("</FinalDraft>")
	return "\n".join(lines) + "\n"


## Parses a Final Draft `.fdx` XML string using Godot's `XMLParser` into importable chapter/beats.
static func parse_fdx(
	xml_text: String,
	fallback_title: String = "Imported Script"
) -> Dictionary:
	var trimmed_xml: String = xml_text.strip_edges()
	if trimmed_xml.is_empty():
		return {"ok": false, "error": "Empty FDX file", "error_code": "empty_fdx"}
	var parser: XMLParser = XMLParser.new()
	var err: Error = parser.open_buffer(trimmed_xml.to_utf8_buffer())
	if err != OK:
		return {
			"ok": false,
			"error": "Failed to open FDX XML (error %d)" % int(err),
			"error_code": "fdx_xml_open_error",
			"error_args": [int(err)]
		}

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
	var raw_paragraphs: Array[Dictionary] = []
	var tp_paragraphs: Array[Dictionary] = []
	var in_content: bool = false
	var in_title_page: bool = false
	var in_dual: bool = false
	var dual_speaker_idx: int = 0
	var in_paragraph: bool = false
	var in_text: bool = false
	var cur_para: Dictionary = {}
	var cur_style: String = ""
	var cur_runs: Array[Dictionary] = []

	while parser.read() == OK:
		var ntype: XMLParser.NodeType = parser.get_node_type()
		if ntype == XMLParser.NODE_ELEMENT:
			var ename: String = parser.get_node_name()
			var is_empty_el: bool = parser.is_empty()
			if ename == "TitlePage" and not is_empty_el:
				in_title_page = true
			elif ename == "Content" and not is_empty_el:
				if not in_title_page:
					in_content = true
			elif ename == "DualDialogue" and not is_empty_el:
				in_dual = true
				dual_speaker_idx = 0
			elif ename == "Paragraph":
				var p_type: String = _get_attr(parser, "Type", "")
				var p_align: String = _get_attr(parser, "Alignment", "")
				var p_pb: bool = _get_attr(parser, "StartsNewPage", "").to_lower() == "yes"
				var p_field: String = _get_attr(parser, "KgbField", "")
				if is_empty_el:
					continue
				if not in_title_page and p_type.is_empty() and not in_dual:
					# Outer wrapper <Paragraph> around <DualDialogue>
					continue
				in_paragraph = true
				cur_runs = []
				var is_dual_second: bool = false
				if in_dual and p_type == "Character":
					dual_speaker_idx += 1
					is_dual_second = dual_speaker_idx >= 2
				cur_para = {
					"type": p_type,
					"alignment": p_align,
					"starts_new_page": p_pb,
					"dual_second": is_dual_second,
					"kgb_field": p_field
				}
			elif ename == "Text" and in_paragraph and not is_empty_el:
				in_text = true
				cur_style = _get_attr(parser, "Style", "")
		elif ntype == XMLParser.NODE_TEXT or ntype == XMLParser.NODE_CDATA:
			if in_paragraph and in_text:
				var txt: String = _unescape_xml(parser.get_node_data())
				if not txt.is_empty():
					cur_runs.append({"text": txt, "style": cur_style})
		elif ntype == XMLParser.NODE_ELEMENT_END:
			var end_name: String = parser.get_node_name()
			if end_name == "Text":
				in_text = false
				cur_style = ""
			elif end_name == "Paragraph" and in_paragraph:
				in_paragraph = false
				if in_title_page:
					cur_para["text"] = _join_text_runs_plain(cur_runs)
					tp_paragraphs.append(cur_para)
				elif in_content:
					var kgb_f: String = str(cur_para.get("kgb_field", "")).strip_edges()
					cur_para["text"] = (
						_join_text_runs_plain(cur_runs)
						if not kgb_f.is_empty()
						else _join_text_runs_to_fountain(cur_runs)
					)
					raw_paragraphs.append(cur_para)
				cur_para = {}
				cur_runs = []
			elif end_name == "DualDialogue":
				in_dual = false
				dual_speaker_idx = 0
			elif end_name == "Content" and not in_title_page:
				in_content = false
			elif end_name == "TitlePage":
				in_title_page = false

	_populate_title_page_from_fdx(tp, tp_paragraphs, fallback_title)
	if raw_paragraphs.is_empty():
		return {
			"ok": false,
			"error": "No script paragraphs found in FDX file",
			"error_code": "fdx_no_paragraphs"
		}

	var scenes: Array[Dictionary] = _group_fdx_paragraphs_into_beats(raw_paragraphs)
	var all_fountain_parts: Array[String] = []
	for sc: Dictionary in scenes:
		var b_body: String = str(sc.get("body", "")).strip_edges()
		if not b_body.is_empty():
			all_fountain_parts.append(b_body)
	var ch_title: String = str(tp.get("title", fallback_title)).strip_edges()
	if ch_title.is_empty():
		ch_title = "Imported FDX"
	return {
		"ok": not scenes.is_empty(),
		"error": "" if not scenes.is_empty() else "No beats parsed from FDX",
		"error_code": "" if not scenes.is_empty() else "fdx_no_beats",
		"title_page": tp,
		"chapters": [{"title": ch_title, "beats": scenes}],
		"fountain": "\n\n".join(all_fountain_parts)
	}


## Formats one AST token as an FDX `<Paragraph>` XML element.
static func _format_fdx_paragraph(
	tok: Dictionary,
	starts_new_page: bool,
	indent: String
) -> String:
	var ttype: String = str(tok.get("type", "action"))
	var text: String = str(tok.get("text", ""))
	var fdx_type: String = "Action"
	var extra_attrs: String = ""
	match ttype:
		"scene_heading": fdx_type = "Scene Heading"
		"character": fdx_type = "Character"
		"parenthetical": fdx_type = "Parenthetical"
		"dialogue": fdx_type = "Dialogue"
		"transition": fdx_type = "Transition"
		"lyric": fdx_type = "Lyrics"
		"centered":
			fdx_type = "Action"
			extra_attrs += " Alignment=\"Center\""
		_:
			fdx_type = "Action"
	if starts_new_page:
		extra_attrs += " StartsNewPage=\"Yes\""
	var runs_xml: String = _fountain_inline_to_fdx_runs(text)
	return "%s<Paragraph Type=\"%s\"%s>%s</Paragraph>" % [indent, fdx_type, extra_attrs, runs_xml]


## Formats a KGB metadata element as a Final Draft-compatible General paragraph with `KgbField`.
static func _format_fdx_meta_paragraph(
	kgb_field: String,
	text: String,
	indent: String
) -> String:
	return (
		"%s<Paragraph Type=\"General\" KgbField=\"%s\"><Text>%s</Text></Paragraph>"
		% [indent, _escape_xml(kgb_field), _escape_xml(text)]
	)


## Returns true if `line` is a `# <type>:<slug>` Game Bible entity tag line.
static func _is_entity_tag_line(line: String) -> bool:
	var trimmed: String = line.strip_edges()
	if not trimmed.begins_with("#"):
		return false
	var parts: PackedStringArray = trimmed.split("#", false)
	if parts.is_empty():
		return false
	for raw_part: String in parts:
		var token: String = raw_part.strip_edges()
		if token.is_empty():
			return false
		var colon_idx: int = token.find(":")
		if colon_idx <= 0 or colon_idx >= token.length() - 1:
			return false
		var etype: String = token.substr(0, colon_idx).strip_edges()
		if not (etype in ["character", "location", "item", "enemy"]):
			return false
	return true


## Converts Fountain inline emphasis (`***`, `**`, `*`, `_`) into FDX `<Text>` runs.
static func _fountain_inline_to_fdx_runs(text: String) -> String:
	var runs: Array[String] = []
	var plain_buf: String = ""
	var i: int = 0
	var n: int = text.length()
	while i < n:
		var ch: String = text.substr(i, 1)
		if ch == "\\" and i + 1 < n:
			var nxt: String = text.substr(i + 1, 1)
			if nxt == "*" or nxt == "_":
				plain_buf += nxt
				i += 2
				continue
		if text.substr(i, 3) == "***":
			var c_bi: int = text.find("***", i + 3)
			if c_bi > i + 3:
				if not plain_buf.is_empty():
					runs.append("<Text>%s</Text>" % _escape_xml(plain_buf))
					plain_buf = ""
				runs.append(
					"<Text Style=\"Bold+Italic\">%s</Text>"
					% _escape_xml(text.substr(i + 3, c_bi - i - 3))
				)
				i = c_bi + 3
				continue
		if text.substr(i, 2) == "**":
			var c_b: int = text.find("**", i + 2)
			if c_b > i + 2:
				if not plain_buf.is_empty():
					runs.append("<Text>%s</Text>" % _escape_xml(plain_buf))
					plain_buf = ""
				runs.append(
					"<Text Style=\"Bold\">%s</Text>" % _escape_xml(text.substr(i + 2, c_b - i - 2))
				)
				i = c_b + 2
				continue
		if ch == "*":
			var c_i: int = text.find("*", i + 1)
			if c_i > i + 1:
				if not plain_buf.is_empty():
					runs.append("<Text>%s</Text>" % _escape_xml(plain_buf))
					plain_buf = ""
				runs.append(
					"<Text Style=\"Italic\">%s</Text>" % _escape_xml(text.substr(i + 1, c_i - i - 1))
				)
				i = c_i + 1
				continue
		if ch == "_":
			var prev_ok: bool = i == 0 or not _is_alnum(text.substr(i - 1, 1))
			if prev_ok:
				var c_u: int = _find_close_underscore(text, i + 1)
				if c_u > i + 1:
					if not plain_buf.is_empty():
						runs.append("<Text>%s</Text>" % _escape_xml(plain_buf))
						plain_buf = ""
					runs.append(
						"<Text Style=\"Underline\">%s</Text>"
						% _escape_xml(text.substr(i + 1, c_u - i - 1))
					)
					i = c_u + 1
					continue
		plain_buf += ch
		i += 1
	if not plain_buf.is_empty() or runs.is_empty():
		runs.append("<Text>%s</Text>" % _escape_xml(plain_buf))
	return "".join(runs)


## Builds the `<TitlePage>` XML block from extended title-page metadata.
static func _build_fdx_title_page(tp: Dictionary) -> Array[String]:
	var out: Array[String] = ["  <TitlePage>", "    <Content>"]
	var fields: Array[Array] = [
		["title", "Center", "Bold"],
		["credit", "Center", ""],
		["author", "Center", ""],
		["source", "Center", ""],
		["draft_date", "Left", ""],
		["contact", "Left", ""],
		["copyright", "Left", ""],
		["notes", "Left", ""]
	]
	for item: Array in fields:
		var key: String = str(item[0])
		var align: String = str(item[1])
		var style: String = str(item[2])
		var val: String = str(tp.get(key, "")).strip_edges()
		if val.is_empty():
			continue
		var style_attr: String = " Style=\"%s\"" % style if not style.is_empty() else ""
		out.append(
			"      <Paragraph Alignment=\"%s\" KgbField=\"%s\"><Text%s>%s</Text></Paragraph>"
			% [align, key, style_attr, _escape_xml(val)]
		)
	out.append("    </Content>")
	out.append("  </TitlePage>")
	return out


## Populates `tp` from parsed `<TitlePage>` paragraphs (supports KgbField and generic FDX).
static func _populate_title_page_from_fdx(
	tp: Dictionary,
	tp_paragraphs: Array[Dictionary],
	fallback_title: String
) -> void:
	var has_explicit: bool = false
	for p: Dictionary in tp_paragraphs:
		var kf: String = str(p.get("kgb_field", "")).strip_edges()
		var txt: String = str(p.get("text", "")).strip_edges()
		if not kf.is_empty() and tp.has(kf) and not txt.is_empty():
			tp[kf] = txt
			has_explicit = true
	if has_explicit:
		return
	var non_empty: Array[String] = []
	for p: Dictionary in tp_paragraphs:
		var txt: String = str(p.get("text", "")).strip_edges()
		if not txt.is_empty():
			non_empty.append(txt)
	if non_empty.size() >= 1:
		tp["title"] = non_empty[0]
	elif str(tp.get("title", "")).is_empty():
		tp["title"] = fallback_title
	if non_empty.size() >= 2:
		var second_low: String = non_empty[1].to_lower()
		if second_low.contains("by") or second_low.contains("written"):
			tp["credit"] = non_empty[1]
			if non_empty.size() >= 3:
				tp["author"] = non_empty[2]
		else:
			tp["author"] = non_empty[1]


## Converts parsed FDX `<Content>` paragraphs into beat dicts grouped by KGB seq or Scene Heading.
static func _group_fdx_paragraphs_into_beats(paragraphs: Array[Dictionary]) -> Array[Dictionary]:
	var beats: Array[Dictionary] = []
	var cur_seq_code: String = ""
	var cur_title: String = ""
	var cur_entity_tag_line: String = ""
	var cur_lines: Array[String] = []
	var has_beat_header: bool = false
	var prev_type: String = ""
	for p: Dictionary in paragraphs:
		var p_type: String = str(p.get("type", "Action"))
		var p_align: String = str(p.get("alignment", ""))
		var p_pb: bool = bool(p.get("starts_new_page", false))
		var dual_second: bool = bool(p.get("dual_second", false))
		var p_field: String = str(p.get("kgb_field", "")).strip_edges()
		var text: String = str(p.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		if p_field == "seq_heading":
			if not cur_lines.is_empty() or has_beat_header or not cur_entity_tag_line.is_empty():
				beats.append({
					"seq_code": cur_seq_code,
					"title": cur_title if not cur_title.is_empty() else "Opening Scene",
					"entity_tag_line": cur_entity_tag_line,
					"body": "\n".join(cur_lines).strip_edges()
				})
				cur_lines = []
				cur_entity_tag_line = ""
				prev_type = ""
			var seq_info: Dictionary = ScreenplayModelCls._parse_import_seq_line(text)
			cur_seq_code = str(seq_info.get("seq_code", ""))
			cur_title = str(seq_info.get("title", ""))
			has_beat_header = true
			continue
		if p_field == "entity_tags":
			cur_entity_tag_line = (
				text if cur_entity_tag_line.is_empty()
				else "%s %s" % [cur_entity_tag_line, text]
			)
			continue
		if p_type == "Scene Heading":
			if not cur_lines.is_empty():
				beats.append({
					"seq_code": cur_seq_code,
					"title": cur_title if not cur_title.is_empty() else "Opening Scene",
					"entity_tag_line": cur_entity_tag_line,
					"body": "\n".join(cur_lines).strip_edges()
				})
				cur_seq_code = ""
				cur_title = ""
				cur_entity_tag_line = ""
				cur_lines = []
				has_beat_header = false
			if cur_title.is_empty():
				cur_title = text
			if p_pb:
				cur_lines.append("===")
				cur_lines.append("")
			var sh_line: String = (
				text if ScreenplayModelCls.is_scene_heading(text) else ".%s" % text
			)
			cur_lines.append(sh_line)
			prev_type = p_type
			continue
		if p_pb:
			if not cur_lines.is_empty():
				cur_lines.append("")
			cur_lines.append("===")
		var need_blank: bool = (
			not cur_lines.is_empty()
			and not (
				p_type in ["Parenthetical", "Dialogue"]
				and prev_type in ["Character", "Parenthetical", "Dialogue"]
			)
		)
		if need_blank:
			cur_lines.append("")
		match p_type:
			"Character":
				var c_line: String = text
				if _has_lowercase_before_paren(c_line):
					c_line = "@%s" % c_line
				if dual_second:
					c_line += " ^"
				cur_lines.append(c_line)
			"Parenthetical":
				var paren_line: String = (
					text if (text.begins_with("(") and text.ends_with(")")) else "(%s)" % text
				)
				cur_lines.append(paren_line)
			"Dialogue":
				cur_lines.append(text)
			"Transition":
				var tr_line: String = (
					text if (text.ends_with("TO:") and text == text.to_upper())
					else "> %s" % text
				)
				cur_lines.append(tr_line)
			"Lyrics":
				cur_lines.append("~%s" % text)
			_:
				if p_align.to_lower() == "center":
					cur_lines.append("> %s <" % text)
				elif ScreenplayModelCls.is_scene_heading(text) or ScreenplayModelCls.is_transition(text):
					cur_lines.append("!%s" % text)
				else:
					cur_lines.append(text)
		prev_type = p_type
	if not cur_lines.is_empty() or has_beat_header or not cur_entity_tag_line.is_empty():
		beats.append({
			"seq_code": cur_seq_code,
			"title": cur_title if not cur_title.is_empty() else "Opening Scene",
			"entity_tag_line": cur_entity_tag_line,
			"body": "\n".join(cur_lines).strip_edges()
		})
	return beats


## Joins FDX `<Text>` runs into plain text (used for `<TitlePage>` metadata).
static func _join_text_runs_plain(runs: Array[Dictionary]) -> String:
	var out: String = ""
	for r: Dictionary in runs:
		out += str(r.get("text", ""))
	return out


## Joins FDX `<Text>` runs into Fountain inline emphasis syntax.
static func _join_text_runs_to_fountain(runs: Array[Dictionary]) -> String:
	var out: String = ""
	for r: Dictionary in runs:
		var txt: String = str(r.get("text", ""))
		var style: String = str(r.get("style", "")).to_lower()
		var has_b: bool = style.contains("bold")
		var has_i: bool = style.contains("italic")
		var has_u: bool = style.contains("underline")
		if has_b and has_i:
			out += "***%s***" % txt
		elif has_b:
			out += "**%s**" % txt
		elif has_i:
			out += "*%s*" % txt
		elif has_u:
			out += "_%s_" % txt
		else:
			out += txt
	return out


## Collects one character cue plus its contiguous parenthetical/dialogue AST tokens.
static func _collect_dialogue_group(tokens: Array[Dictionary], start_idx: int) -> Dictionary:
	var group: Array[Dictionary] = [tokens[start_idx]]
	var j: int = start_idx + 1
	var count: int = tokens.size()
	while j < count:
		var ttype: String = str(tokens[j].get("type", ""))
		if ttype == "parenthetical" or ttype == "dialogue":
			group.append(tokens[j])
			j += 1
		else:
			break
	return {"tokens": group, "next_idx": j}


## Skips blank and non-printing tokens while checking for a paired dual-dialogue block.
static func _skip_ignored_tokens(tokens: Array[Dictionary], start_idx: int) -> int:
	var j: int = start_idx
	var count: int = tokens.size()
	while j < count:
		var tok: Dictionary = tokens[j]
		var ttype: String = str(tok.get("type", ""))
		if ttype == "section" and _is_entity_tag_line(str(tok.get("raw", ""))):
			break
		if ttype in ["blank", "boneyard", "section", "synopsis", "note"]:
			j += 1
		else:
			break
	return j


## Returns true if character name before `(` contains lowercase letters (needs `@` prefix).
static func _has_lowercase_before_paren(name: String) -> bool:
	var p_idx: int = name.find("(")
	var base: String = name.substr(0, p_idx).strip_edges() if p_idx > 0 else name
	for i: int in range(base.length()):
		var ch: String = base.substr(i, 1)
		if ch != ch.to_upper():
			return true
	return false


## Safely reads a named XML attribute from `parser`, returning `default_val` if absent.
static func _get_attr(parser: XMLParser, attr_name: String, default_val: String) -> String:
	if parser.has_attribute(attr_name):
		return _unescape_xml(parser.get_named_attribute_value(attr_name))
	return default_val


## Escapes XML special characters while preserving UTF-8 / Cyrillic text.
static func _escape_xml(text: String) -> String:
	return (
		text.replace("&", "&amp;")
		.replace("<", "&lt;")
		.replace(">", "&gt;")
		.replace("\"", "&quot;")
		.replace("'", "&apos;")
	)


## Unescapes standard XML entities back to UTF-8 text.
static func _unescape_xml(text: String) -> String:
	return (
		text.replace("&apos;", "'")
		.replace("&quot;", "\"")
		.replace("&gt;", ">")
		.replace("&lt;", "<")
		.replace("&amp;", "&")
	)


## Finds closing `_` bounded on the right by end-of-string or non-alphanumeric char.
static func _find_close_underscore(text: String, start_idx: int) -> int:
	var n: int = text.length()
	for j: int in range(start_idx, n):
		if text.substr(j, 1) == "_":
			if j + 1 >= n or not _is_alnum(text.substr(j + 1, 1)):
				return j
	return -1


## Returns true if `ch` is a Unicode letter or ASCII digit.
static func _is_alnum(ch: String) -> bool:
	if ch.is_empty():
		return false
	if ch != ch.to_lower() or ch != ch.to_upper():
		return true
	return ch >= "0" and ch <= "9"


## Extracts `script.title_page` safely from a project dict.
static func _extract_title_page(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var tp_var: Variant = (scr_var as Dictionary).get("title_page")
		if tp_var is Dictionary:
			return tp_var
	return {"title": str(project.get("title", "Untitled"))}


## Extracts `script.beat_scripts` safely from a project dict.
static func _extract_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var bs_var: Variant = (scr_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}
