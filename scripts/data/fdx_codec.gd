# gdlint: ignore = max-file-lines
## Pure-GDScript Final Draft (.fdx) XML exporter and XMLParser-based importer.
class_name FdxCodec
extends RefCounted

## ScreenplayModel helper preload (acyclic: does not preload ProjectSchema).
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Versioned metadata codec leaf preload (acyclic).
const ScriptCodecMetadataCls = preload("res://scripts/data/script_codec_metadata.gd")

## Standard Final Draft `<TagCategories>` definitions mapped to KGB Game Bible entity types.
const TAG_CATEGORIES: Array[Dictionary] = [
	{
		"type": "character", "id": "cat_character", "name": "Cast Members",
		"color": "#00003636FFFF", "number": "1"
	},
	{
		"type": "location", "id": "cat_location", "name": "Locations",
		"color": "#000080800000", "number": "2"
	},
	{
		"type": "item", "id": "cat_item", "name": "Props",
		"color": "#808000008080", "number": "3"
	},
	{
		"type": "enemy", "id": "cat_enemy", "name": "Enemies",
		"color": "#FFFF00000000", "number": "4"
	}
]

## Month names used for generic FDX title-page `draft_date` heuristic detection.
const MONTH_KEYWORDS: Array[String] = [
	"january", "february", "march", "april", "may", "june", "july", "august",
	"september", "october", "november", "december",
	"jan ", "feb ", "mar ", "apr ", "jun ", "jul ", "aug ", "sep ", "sept ",
	"oct ", "nov ", "dec "
]


## Exports a project's screenplay (or single chapter) to Final Draft `.fdx` XML.
static func export_project_fdx(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en"
) -> String:
	var tp: Dictionary = _extract_title_page(project)
	var beat_scripts: Dictionary = _extract_beat_scripts(project)
	var chapter_map: Dictionary = _build_chapter_map(project)
	var proj_meta_b64: String = ScriptCodecMetadataCls.encode_payload(
		ScriptCodecMetadataCls.build_project_meta(project)
	)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		project, chapter_filter_id
	)
	var doc_state: Dictionary = _make_export_state(project)
	var content_lines: Array[String] = []
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var pending_ch_title: String = ""
		var pending_ch_meta_b64: String = ""
		if ch_id != last_ch_id:
			var ch_num: int = maxi(1, int(beat.get("chapter_num", 1)))
			var ch_title: String = str(beat.get("chapter_title", "Chapter %d" % ch_num)).strip_edges()
			if ch_title.is_empty():
				ch_title = "Chapter %d" % ch_num
			pending_ch_title = ch_title
			var ch_var: Variant = chapter_map.get(ch_id)
			if ch_var is Dictionary:
				pending_ch_meta_b64 = ScriptCodecMetadataCls.encode_payload(
					ScriptCodecMetadataCls.build_chapter_meta(ch_var as Dictionary)
				)
			last_ch_id = ch_id
		var resolved: Dictionary = ScreenplayModelCls.resolve_beat_content(beat, beat_scripts)
		var unified: String = str(resolved.get("unified_body", ""))
		var seq_code: String = str(beat.get("seq_code", "")).strip_edges()
		var custom_title: String = str(beat.get("custom_title", "")).strip_edges()
		var bids: Array[int] = ScreenplayModelCls.extract_beat_ids(beat)
		var heading: String = ScreenplayModelCls.format_beat_heading(
			seq_code, custom_title, bids, lang
		).strip_edges()
		var beat_meta_b64: String = ScriptCodecMetadataCls.encode_payload(
			ScriptCodecMetadataCls.build_beat_meta(beat)
		)
		var tag_line: String = str(resolved.get("entity_tag_line", "")).strip_edges()
		var beat_meta: Dictionary = {
			"chapter_title": pending_ch_title,
			"chapter_meta_b64": pending_ch_meta_b64,
			"scene_title": heading,
			"tag_line": tag_line,
			"beat_meta_b64": beat_meta_b64
		}
		if not unified.is_empty() or not heading.is_empty() or not tag_line.is_empty() \
				or not pending_ch_title.is_empty() or not beat_meta_b64.is_empty() \
				or not pending_ch_meta_b64.is_empty():
			content_lines.append_array(
				_fountain_to_fdx_content_lines(unified, beat_meta, doc_state)
			)
	return _wrap_fdx_document(content_lines, tp, doc_state, proj_meta_b64)


## Exports Fountain screenplay text and title-page metadata to Final Draft `.fdx` XML.
static func export_fountain_to_fdx(
	fountain_text: String,
	title_page: Dictionary = {}
) -> String:
	var doc_state: Dictionary = _make_export_state({})
	var content_lines: Array[String] = _fountain_to_fdx_content_lines(
		fountain_text, {}, doc_state
	)
	return _wrap_fdx_document(content_lines, title_page, doc_state)


## Wraps FDX `<Content>`, `<TitlePage>`, `<SmartType>`, and `<TagData>` in Final Draft v4 XML.
static func _wrap_fdx_document(
	content_lines: Array[String],
	title_page: Dictionary,
	doc_state: Dictionary = {},
	project_meta_b64: String = ""
) -> String:
	var lines: Array[String] = [
		"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\" ?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"4\">",
		"  <Content>"
	]
	lines.append_array(content_lines)
	lines.append("  </Content>")
	lines.append_array(_build_fdx_title_page(title_page, project_meta_b64))
	lines.append_array(_build_fdx_smart_type(doc_state))
	lines.append_array(_build_fdx_tag_data(doc_state))
	lines.append("</FinalDraft>")
	return "\n".join(lines) + "\n"


## Initializes export metadata accumulators seeded from `project["bible"]["entities"]`.
static func _make_export_state(project: Dictionary) -> Dictionary:
	var state: Dictionary = {
		"tag_defs": [] as Array[Dictionary],
		"tag_def_by_key": {},
		"tag_groups": [] as Array[Dictionary],
		"next_tag_num": 1,
		"characters": [] as Array[String],
		"locations": [] as Array[String]
	}
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return state
	var ents_var: Variant = (bible_var as Dictionary).get("entities")
	if not (ents_var is Array):
		return state
	for item_var: Variant in (ents_var as Array):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
		var slug: String = _sanitize_entity_slug(str(ent.get("slug", "")))
		var label: String = str(ent.get("display_name", slug)).strip_edges()
		if slug.is_empty():
			slug = _sanitize_entity_slug(label)
		if slug.is_empty():
			continue
		if label.is_empty():
			label = slug
		var eid: String = str(ent.get("id", "")).strip_edges()
		_register_export_tag_def(state, etype, slug, label, eid)
		if etype == "character":
			_add_unique_smart_item(state["characters"] as Array[String], label.to_upper())
		elif etype == "location":
			_add_unique_smart_item(state["locations"] as Array[String], label.to_upper())
	return state


## Converts Fountain screenplay text into FDX `<Content>` child XML lines without KgbField body rows.
static func _fountain_to_fdx_content_lines(
	fountain_text: String,
	beat_meta: Dictionary = {},
	doc_state: Dictionary = {}
) -> Array[String]:
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(fountain_text)
	var lines: Array[String] = []
	var pending: Dictionary = {
		"chapter": str(beat_meta.get("chapter_title", "")).strip_edges(),
		"chapter_meta_b64": str(beat_meta.get("chapter_meta_b64", "")).strip_edges(),
		"scene_title": str(beat_meta.get("scene_title", "")).strip_edges(),
		"tag_line": str(beat_meta.get("tag_line", "")).strip_edges(),
		"beat_meta_b64": str(beat_meta.get("beat_meta_b64", "")).strip_edges(),
		"summaries": [] as Array[String],
		"notes": [] as Array[String]
	}
	var pending_page_break: bool = false
	var idx: int = 0
	var count: int = tokens.size()
	while idx < count:
		var tok: Dictionary = tokens[idx]
		var ttype: String = str(tok.get("type", "action"))
		if ttype == "seq_heading":
			var seq_text: String = str(tok.get("text", "")).strip_edges()
			if not seq_text.is_empty():
				if not str(pending["scene_title"]).is_empty():
					_flush_pending_meta_paragraph(lines, pending, doc_state)
				pending["scene_title"] = seq_text
			idx += 1
			continue
		if ttype == "section":
			var raw_sec: String = str(tok.get("raw", "")).strip_edges()
			if _is_entity_tag_line(raw_sec):
				var cur_tl: String = str(pending["tag_line"])
				pending["tag_line"] = raw_sec if cur_tl.is_empty() else "%s %s" % [cur_tl, raw_sec]
			elif not raw_sec.is_empty():
				(pending["summaries"] as Array[String]).append(raw_sec)
			idx += 1
			continue
		if ttype == "synopsis":
			var syn_txt: String = str(tok.get("text", "")).strip_edges()
			if not syn_txt.is_empty():
				(pending["summaries"] as Array[String]).append(syn_txt)
			idx += 1
			continue
		if ttype == "note":
			var note_txt: String = str(tok.get("text", "")).strip_edges()
			if not note_txt.is_empty():
				(pending["notes"] as Array[String]).append(note_txt)
			idx += 1
			continue
		if ttype in ["blank", "boneyard"]:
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
				for l_i: int in range(left_tokens.size()):
					_record_smart_type_token(left_tokens[l_i], doc_state)
					var l_prefix: String = (
						_consume_pending_prefix_xml(pending, doc_state) if l_i == 0 else ""
					)
					lines.append(_format_fdx_paragraph(left_tokens[l_i], false, "        ", l_prefix))
				for rtok: Dictionary in right_tokens:
					_record_smart_type_token(rtok, doc_state)
					lines.append(_format_fdx_paragraph(rtok, false, "        "))
				lines.append("      </DualDialogue>")
				lines.append("    </Paragraph>")
				idx = int(right_grp["next_idx"])
				continue
			for l_i: int in range(left_tokens.size()):
				_record_smart_type_token(left_tokens[l_i], doc_state)
				var use_pb: bool = pending_page_break and l_i == 0
				if use_pb:
					pending_page_break = false
				var d_prefix: String = (
					_consume_pending_prefix_xml(pending, doc_state) if l_i == 0 else ""
				)
				lines.append(_format_fdx_paragraph(left_tokens[l_i], use_pb, "    ", d_prefix))
			idx = next_idx
			continue
		_record_smart_type_token(tok, doc_state)
		var p_prefix: String = _consume_pending_prefix_xml(pending, doc_state)
		lines.append(_format_fdx_paragraph(tok, pending_page_break, "    ", p_prefix))
		pending_page_break = false
		idx += 1
	_flush_pending_meta_paragraph(lines, pending, doc_state)
	return lines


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
		"screenplay_by": "",
		"story_by": "",
		"based_on": "",
		"draft_date": "",
		"source": "",
		"contact": "",
		"copyright": "",
		"notes": ""
	}
	var raw_paragraphs: Array[Dictionary] = []
	var tp_paragraphs: Array[Dictionary] = []
	var project_meta: Dictionary = {}
	var in_content: bool = false
	var in_title_page: bool = false
	var in_title_page_content: bool = false
	var in_dual: bool = false
	var dual_speaker_idx: int = 0
	var pending_dual_pb: bool = false
	var pending_dual_pb_depth: int = 0
	var para_depth: int = 0
	var outer_para_depth: int = 0
	var note_depth: int = 0
	var note_paras: Array[String] = []
	var note_cur_buf: String = ""
	var scene_props_depth: int = 0
	var summary_depth: int = 0
	var summary_cur_buf: String = ""
	var alt_depth: int = 0
	var in_tag_data: bool = false
	var cur_tag_number: String = ""
	var tag_cat_map: Dictionary = {}
	var tag_def_map: Dictionary = {}
	var tag_group_map: Dictionary = {}
	var in_smart_type: bool = false
	var smart_field: String = ""
	var smart_buf: String = ""
	var smart_characters: Array[String] = []
	var smart_locations: Array[String] = []
	var in_text: bool = false
	var cur_para: Dictionary = {}
	var cur_style: String = ""
	var cur_runs: Array[Dictionary] = []

	while parser.read() == OK:
		var ntype: XMLParser.NodeType = parser.get_node_type()
		if alt_depth > 0:
			if ntype == XMLParser.NODE_ELEMENT and parser.get_node_name() == "AlternateCollection" \
					and not parser.is_empty():
				alt_depth += 1
			elif ntype == XMLParser.NODE_ELEMENT_END \
					and parser.get_node_name() == "AlternateCollection":
				alt_depth -= 1
			continue
		if in_tag_data:
			if ntype == XMLParser.NODE_ELEMENT:
				var td_name: String = parser.get_node_name()
				var td_empty: bool = parser.is_empty()
				if td_name == "TagCategory":
					var cid: String = _get_attr(parser, "Id", "").strip_edges()
					var cname: String = _get_attr(parser, "Name", "").strip_edges()
					if not cid.is_empty():
						tag_cat_map[cid] = _map_tag_category_to_type(cid, cname)
				elif td_name == "TagDefinition":
					var did: String = _get_attr(parser, "Id", "").strip_edges()
					if not did.is_empty():
						tag_def_map[did] = {
							"cat_id": _get_attr(parser, "CatId", "").strip_edges(),
							"label": _get_attr(parser, "Label", "").strip_edges(),
							"slug": _get_attr(parser, "Slug", "").strip_edges()
						}
				elif td_name == "Tag":
					var tnum: String = _get_attr(parser, "Number", "").strip_edges()
					if not td_empty and not tnum.is_empty():
						cur_tag_number = tnum
						if not tag_group_map.has(cur_tag_number):
							tag_group_map[cur_tag_number] = [] as Array[String]
				elif td_name == "TagDefn":
					var ref_id: String = _get_attr(parser, "Id", "").strip_edges()
					if not cur_tag_number.is_empty() and not ref_id.is_empty():
						var grp_arr: Array[String] = tag_group_map[cur_tag_number]
						if not grp_arr.has(ref_id):
							grp_arr.append(ref_id)
			elif ntype == XMLParser.NODE_ELEMENT_END:
				var td_end: String = parser.get_node_name()
				if td_end == "Tag":
					cur_tag_number = ""
				elif td_end == "TagData":
					in_tag_data = false
			continue
		if in_smart_type:
			if ntype == XMLParser.NODE_ELEMENT:
				var st_name: String = parser.get_node_name()
				if not parser.is_empty():
					if st_name == "Character":
						smart_field = "character"
						smart_buf = ""
					elif st_name == "Location":
						smart_field = "location"
						smart_buf = ""
			elif ntype == XMLParser.NODE_TEXT or ntype == XMLParser.NODE_CDATA:
				if not smart_field.is_empty():
					smart_buf += _unescape_xml(parser.get_node_data())
			elif ntype == XMLParser.NODE_ELEMENT_END:
				var st_end: String = parser.get_node_name()
				if st_end == "Character" and smart_field == "character":
					_add_unique_smart_item(smart_characters, smart_buf.strip_edges())
					smart_field = ""
					smart_buf = ""
				elif st_end == "Location" and smart_field == "location":
					_add_unique_smart_item(smart_locations, smart_buf.strip_edges())
					smart_field = ""
					smart_buf = ""
				elif st_end == "SmartType":
					in_smart_type = false
					smart_field = ""
					smart_buf = ""
			continue
		if scene_props_depth > 0:
			if ntype == XMLParser.NODE_ELEMENT:
				var sp_name: String = parser.get_node_name()
				var sp_empty: bool = parser.is_empty()
				if sp_name == "SceneProperties" and not sp_empty:
					scene_props_depth += 1
				elif sp_name == "Summary" and not sp_empty:
					summary_depth += 1
					summary_cur_buf = ""
				elif sp_name == "Paragraph" and summary_depth > 0 and not sp_empty:
					summary_cur_buf = ""
				elif sp_name == "Text" and summary_depth > 0 and not sp_empty:
					in_text = true
			elif ntype == XMLParser.NODE_TEXT or ntype == XMLParser.NODE_CDATA:
				if in_text and summary_depth > 0:
					summary_cur_buf += _unescape_xml(parser.get_node_data())
			elif ntype == XMLParser.NODE_ELEMENT_END:
				var sp_end: String = parser.get_node_name()
				if sp_end == "Text":
					in_text = false
				elif sp_end == "Paragraph" and summary_depth > 0:
					var s_line: String = summary_cur_buf.strip_edges()
					if not s_line.is_empty() and outer_para_depth > 0:
						(cur_para["summary_lines"] as Array[String]).append(s_line)
					summary_cur_buf = ""
				elif sp_end == "Summary" and summary_depth > 0:
					var rem_sum: String = summary_cur_buf.strip_edges()
					if not rem_sum.is_empty() and outer_para_depth > 0:
						(cur_para["summary_lines"] as Array[String]).append(rem_sum)
					summary_cur_buf = ""
					summary_depth -= 1
				elif sp_end == "SceneProperties":
					scene_props_depth -= 1
			continue

		if ntype == XMLParser.NODE_ELEMENT:
			var ename: String = parser.get_node_name()
			var is_empty_el: bool = parser.is_empty()
			if ename == "AlternateCollection" and not is_empty_el:
				alt_depth += 1
			elif ename == "TagData" and not is_empty_el:
				in_tag_data = true
			elif ename == "SmartType" and not is_empty_el:
				in_smart_type = true
			elif ename == "TitlePage":
				var tp_meta_raw: String = _get_attr(parser, "KgbMeta", "")
				if not tp_meta_raw.is_empty():
					var tp_meta: Dictionary = ScriptCodecMetadataCls.decode_payload(
						_get_attr(parser, "KgbMetaVersion", ""), tp_meta_raw
					)
					if str(tp_meta.get("scope", "")) == "project":
						project_meta = tp_meta
				if not is_empty_el:
					in_title_page = true
					in_title_page_content = false
			elif ename == "Content" and not is_empty_el:
				if in_title_page:
					in_title_page_content = true
				else:
					in_content = true
			elif ename == "DualDialogue" and not is_empty_el:
				in_dual = true
				dual_speaker_idx = 0
			elif ename == "SceneProperties":
				if outer_para_depth > 0 and in_content and note_depth == 0:
					var sp_title: String = _get_attr(parser, "Title", "").strip_edges()
					if not sp_title.is_empty():
						cur_para["scene_title"] = sp_title
					var sp_tag_num: String = _get_attr(parser, "TagNumber", "").strip_edges()
					if not sp_tag_num.is_empty():
						var tnums: Array[String] = cur_para["tag_numbers"]
						if not tnums.has(sp_tag_num):
							tnums.append(sp_tag_num)
					var sp_meta_raw: String = _get_attr(parser, "KgbMeta", "")
					if not sp_meta_raw.is_empty():
						var sp_meta: Dictionary = ScriptCodecMetadataCls.decode_payload(
							_get_attr(parser, "KgbMetaVersion", ""), sp_meta_raw
						)
						if not sp_meta.is_empty():
							cur_para["kgb_meta"] = sp_meta
					var sp_ch_meta_raw: String = _get_attr(parser, "KgbChMeta", "")
					if not sp_ch_meta_raw.is_empty():
						var sp_ch_meta: Dictionary = ScriptCodecMetadataCls.decode_payload(
							_get_attr(parser, "KgbChMetaVersion", ""), sp_ch_meta_raw
						)
						if not sp_ch_meta.is_empty():
							cur_para["kgb_ch_meta"] = sp_ch_meta
				if not is_empty_el:
					scene_props_depth += 1
			elif ename == "ScriptNote" and not is_empty_el:
				note_depth += 1
				if note_depth == 1:
					note_paras = []
					note_cur_buf = ""
			elif ename == "Paragraph":
				var p_meta_raw: String = _get_attr(parser, "KgbMeta", "")
				var p_meta: Dictionary = (
					ScriptCodecMetadataCls.decode_payload(
						_get_attr(parser, "KgbMetaVersion", ""), p_meta_raw
					)
					if not p_meta_raw.is_empty() else {}
				)
				if is_empty_el:
					if in_content and not p_meta.is_empty():
						if str(p_meta.get("scope", "")) == "project":
							project_meta = p_meta
						else:
							raw_paragraphs.append({
								"type": _get_attr(parser, "Type", "General"),
								"alignment": _get_attr(parser, "Alignment", ""),
								"starts_new_page": false,
								"dual_second": false,
								"kgb_field": _get_attr(parser, "KgbField", ""),
								"kgb_meta": p_meta,
								"number": "",
								"text": "",
								"notes": [] as Array[String]
							})
					continue
				para_depth += 1
				if note_depth > 0:
					if note_depth == 1:
						note_cur_buf = ""
					continue
				if not in_title_page_content and not in_content:
					continue
				if outer_para_depth > 0:
					continue
				var p_type: String = _get_attr(parser, "Type", "")
				var p_align: String = _get_attr(parser, "Alignment", "")
				var p_pb: bool = _get_attr(parser, "StartsNewPage", "").to_lower() == "yes"
				var p_field: String = _get_attr(parser, "KgbField", "")
				var p_num: String = _get_attr(parser, "Number", "").strip_edges()
				if not in_title_page_content and p_type.is_empty() and not in_dual:
					# Outer wrapper <Paragraph> around <DualDialogue>
					if p_pb:
						pending_dual_pb = true
						pending_dual_pb_depth = para_depth
					continue
				if in_dual and pending_dual_pb:
					p_pb = true
					pending_dual_pb = false
					pending_dual_pb_depth = 0
				if str(p_meta.get("scope", "")) == "project":
					project_meta = p_meta
				outer_para_depth = para_depth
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
					"kgb_field": p_field,
					"kgb_meta": p_meta,
					"number": p_num,
					"scene_title": "",
					"summary_lines": [] as Array[String],
					"tag_numbers": [] as Array[String],
					"notes": [] as Array[String]
				}
			elif ename == "Text" and not is_empty_el and (outer_para_depth > 0 or note_depth > 0):
				in_text = true
				cur_style = _get_attr(parser, "Style", "")
				if note_depth == 0 and outer_para_depth > 0 and in_content:
					var txt_tnum: String = _get_attr(parser, "TagNumber", "").strip_edges()
					if not txt_tnum.is_empty():
						var p_tnums: Array[String] = cur_para["tag_numbers"]
						if not p_tnums.has(txt_tnum):
							p_tnums.append(txt_tnum)
		elif ntype == XMLParser.NODE_TEXT or ntype == XMLParser.NODE_CDATA:
			if in_text:
				var txt: String = _unescape_xml(parser.get_node_data())
				if not txt.is_empty():
					if note_depth > 0:
						note_cur_buf += txt
					elif outer_para_depth > 0:
						cur_runs.append({"text": txt, "style": cur_style})
		elif ntype == XMLParser.NODE_ELEMENT_END:
			var end_name: String = parser.get_node_name()
			if end_name == "Text":
				in_text = false
				cur_style = ""
			elif end_name == "ScriptNote" and note_depth > 0:
				note_depth -= 1
				if note_depth == 0:
					var rem_note: String = _normalize_note_line(note_cur_buf)
					if not rem_note.is_empty():
						note_paras.append(rem_note)
					note_cur_buf = ""
					if not note_paras.is_empty() and not in_title_page:
						if outer_para_depth > 0:
							var p_notes_arr: Array[String] = cur_para["notes"]
							p_notes_arr.append_array(note_paras)
						elif in_content:
							raw_paragraphs.append({
								"type": "General", "alignment": "", "starts_new_page": false,
								"dual_second": false, "kgb_field": "", "number": "",
								"scene_title": "", "summary_lines": [] as Array[String],
								"tag_numbers": [] as Array[String],
								"text": "", "notes": note_paras.duplicate()
							})
					note_paras = []
			elif end_name == "Paragraph" and para_depth > 0:
				if note_depth > 0:
					if note_depth == 1:
						var clean_np: String = _normalize_note_line(note_cur_buf)
						if not clean_np.is_empty():
							note_paras.append(clean_np)
						note_cur_buf = ""
				elif outer_para_depth > 0 and para_depth == outer_para_depth:
					outer_para_depth = 0
					if in_title_page_content:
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
				if pending_dual_pb_depth > 0 and para_depth == pending_dual_pb_depth:
					pending_dual_pb = false
					pending_dual_pb_depth = 0
				para_depth -= 1
			elif end_name == "DualDialogue":
				in_dual = false
				dual_speaker_idx = 0
				pending_dual_pb = false
				pending_dual_pb_depth = 0
			elif end_name == "Content":
				if in_title_page:
					in_title_page_content = false
				else:
					in_content = false
			elif end_name == "TitlePage":
				in_title_page = false
				in_title_page_content = false

	_populate_title_page_from_fdx(tp, tp_paragraphs, fallback_title)
	if raw_paragraphs.is_empty():
		return {
			"ok": false,
			"error": "No script paragraphs found in FDX file",
			"error_code": "fdx_no_paragraphs"
		}

	var tag_display_names: Dictionary = _resolve_parsed_tag_data(
		raw_paragraphs, tag_cat_map, tag_def_map, tag_group_map
	)
	var ch_title: String = str(tp.get("title", fallback_title)).strip_edges()
	if ch_title.is_empty():
		ch_title = "Imported FDX"
	var chapters: Array[Dictionary] = _group_fdx_paragraphs_into_chapters(raw_paragraphs, ch_title)
	var all_fountain_parts: Array[String] = []
	var total_beats: int = 0
	for ch_d: Dictionary in chapters:
		var ch_beats: Array = ch_d.get("beats", [])
		total_beats += ch_beats.size()
		for sc_var: Variant in ch_beats:
			if not (sc_var is Dictionary):
				continue
			var b_body: String = str((sc_var as Dictionary).get("body", "")).strip_edges()
			if not b_body.is_empty():
				all_fountain_parts.append(b_body)
	var has_beats: bool = total_beats > 0
	return {
		"ok": has_beats,
		"error": "" if has_beats else "No beats parsed from FDX",
		"error_code": "" if has_beats else "fdx_no_beats",
		"title_page": tp,
		"project_meta": project_meta,
		"chapters": chapters,
		"fountain": "\n\n".join(all_fountain_parts),
		"tag_display_names": tag_display_names,
		"smart_type": {
			"characters": smart_characters,
			"locations": smart_locations
		}
	}


## Formats one AST token as an FDX `<Paragraph>` XML element with optional child prefix XML.
static func _format_fdx_paragraph(
	tok: Dictionary,
	starts_new_page: bool,
	indent: String,
	child_prefix_xml: String = ""
) -> String:
	var ttype: String = str(tok.get("type", "action"))
	var text: String = str(tok.get("text", ""))
	var fdx_type: String = "Action"
	var extra_attrs: String = ""
	match ttype:
		"scene_heading":
			fdx_type = "Scene Heading"
			var scene_num: String = str(tok.get("scene_number", "")).strip_edges()
			if not scene_num.is_empty():
				extra_attrs += " Number=\"%s\"" % _escape_xml(scene_num)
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
	return "%s<Paragraph Type=\"%s\"%s>%s%s</Paragraph>" % [
		indent, fdx_type, extra_attrs, child_prefix_xml, runs_xml
	]


## Consumes pending beat/scene metadata into `<SceneProperties>` and `<ScriptNote>` XML prefix.
static func _consume_pending_prefix_xml(
	pending: Dictionary,
	doc_state: Dictionary
) -> String:
	var out: String = ""
	var ch_title: String = str(pending.get("chapter", "")).strip_edges()
	var ch_meta_b64: String = str(pending.get("chapter_meta_b64", "")).strip_edges()
	var sc_title: String = str(pending.get("scene_title", "")).strip_edges()
	var tag_line: String = str(pending.get("tag_line", "")).strip_edges()
	var beat_meta_b64: String = str(pending.get("beat_meta_b64", "")).strip_edges()
	var summaries: Array[String] = pending["summaries"]
	var notes: Array[String] = pending["notes"]
	var tag_num: String = _register_export_tag_group(doc_state, tag_line)
	var sum_lines: Array[String] = []
	if not ch_title.is_empty():
		sum_lines.append("Chapter: %s" % ch_title)
	sum_lines.append_array(summaries)
	if (
		not sc_title.is_empty()
		or not tag_num.is_empty()
		or not sum_lines.is_empty()
		or not beat_meta_b64.is_empty()
		or not ch_meta_b64.is_empty()
	):
		var attrs: String = ""
		if not sc_title.is_empty():
			attrs += " Title=\"%s\"" % _escape_xml(sc_title)
		if not tag_num.is_empty():
			attrs += " TagNumber=\"%s\"" % _escape_xml(tag_num)
		if not ch_meta_b64.is_empty():
			attrs += " KgbChMetaVersion=\"%d\" KgbChMeta=\"%s\"" % [
				ScriptCodecMetadataCls.SCHEMA_VERSION, _escape_xml(ch_meta_b64)
			]
		if not beat_meta_b64.is_empty():
			attrs += " KgbMetaVersion=\"%d\" KgbMeta=\"%s\"" % [
				ScriptCodecMetadataCls.SCHEMA_VERSION, _escape_xml(beat_meta_b64)
			]
		if sum_lines.is_empty():
			out += "<SceneProperties%s/>" % attrs
		else:
			var sp_parts: PackedStringArray = PackedStringArray()
			for sl: String in sum_lines:
				sp_parts.append("<Paragraph><Text>%s</Text></Paragraph>" % _escape_xml(sl))
			out += "<SceneProperties%s><Summary>%s</Summary></SceneProperties>" % [
				attrs, "".join(sp_parts)
			]
	for n_txt: String in notes:
		out += "<ScriptNote><Paragraph><Text>%s</Text></Paragraph></ScriptNote>" % _escape_xml(n_txt)
	pending["chapter"] = ""
	pending["chapter_meta_b64"] = ""
	pending["scene_title"] = ""
	pending["tag_line"] = ""
	pending["beat_meta_b64"] = ""
	summaries.clear()
	notes.clear()
	return out


## Flushes any trailing unattached metadata into a non-printing empty-text `<Paragraph>`.
static func _flush_pending_meta_paragraph(
	lines: Array[String],
	pending: Dictionary,
	doc_state: Dictionary
) -> void:
	var prefix_xml: String = _consume_pending_prefix_xml(pending, doc_state)
	if not prefix_xml.is_empty():
		lines.append("    <Paragraph Type=\"Action\">%s<Text></Text></Paragraph>" % prefix_xml)


## Registers a Game Bible entity into `doc_state["tag_defs"]` and returns its definition ID.
static func _register_export_tag_def(
	doc_state: Dictionary,
	entity_type: String,
	slug: String,
	label: String,
	explicit_id: String = ""
) -> String:
	if doc_state.is_empty():
		return ""
	var clean_type: String = entity_type.strip_edges().to_lower()
	var cat_id: String = _category_id_for_type(clean_type)
	var clean_slug: String = _sanitize_entity_slug(slug)
	if clean_slug.is_empty():
		return ""
	var key: String = "%s:%s" % [clean_type, clean_slug]
	var by_key: Dictionary = doc_state["tag_def_by_key"]
	if by_key.has(key):
		return str(by_key[key])
	var def_id: String = explicit_id.strip_edges()
	if def_id.is_empty():
		def_id = "tag_%s_%s" % [clean_type, clean_slug]
	var clean_label: String = label.strip_edges()
	if clean_label.is_empty():
		clean_label = clean_slug.replace("_", " ").capitalize()
	by_key[key] = def_id
	var defs: Array[Dictionary] = doc_state["tag_defs"]
	defs.append({
		"id": def_id,
		"cat_id": cat_id,
		"type": clean_type,
		"label": clean_label,
		"slug": clean_slug
	})
	return def_id


## Registers `# <type>:<slug>` tags from `tag_line` as a `<Tag Number="N">` group and returns `N`.
static func _register_export_tag_group(doc_state: Dictionary, tag_line: String) -> String:
	var trimmed: String = tag_line.strip_edges()
	if trimmed.is_empty() or doc_state.is_empty():
		return ""
	var def_ids: Array[String] = []
	var parts: PackedStringArray = trimmed.split(" ", false)
	var idx: int = 0
	while idx < parts.size():
		var tok: String = parts[idx].strip_edges()
		var pair: String = ""
		if tok == "#" and idx + 1 < parts.size():
			pair = parts[idx + 1].strip_edges()
			idx += 2
		elif tok.begins_with("#") and tok.length() > 1:
			pair = tok.substr(1).strip_edges()
			idx += 1
		else:
			idx += 1
			continue
		var colon: int = pair.find(":")
		if colon <= 0 or colon >= pair.length() - 1:
			continue
		var etype: String = pair.substr(0, colon).strip_edges().to_lower()
		var slug: String = _sanitize_entity_slug(pair.substr(colon + 1))
		if slug.is_empty():
			continue
		var def_id: String = _register_export_tag_def(doc_state, etype, slug, "")
		if not def_id.is_empty() and not def_ids.has(def_id):
			def_ids.append(def_id)
	if def_ids.is_empty():
		return ""
	var num: int = int(doc_state.get("next_tag_num", 1))
	doc_state["next_tag_num"] = num + 1
	var groups: Array[Dictionary] = doc_state["tag_groups"]
	groups.append({"number": str(num), "def_ids": def_ids})
	return str(num)


## Records exported `Character` and `Scene Heading` names into `doc_state` `<SmartType>` lists.
static func _record_smart_type_token(tok: Dictionary, doc_state: Dictionary) -> void:
	if doc_state.is_empty():
		return
	var ttype: String = str(tok.get("type", ""))
	var text: String = str(tok.get("text", "")).strip_edges()
	if text.is_empty():
		return
	if ttype == "character":
		var p_idx: int = text.find("(")
		var cname: String = (text.substr(0, p_idx) if p_idx > 0 else text).strip_edges()
		if cname.begins_with("@"):
			cname = cname.substr(1).strip_edges()
		if not cname.is_empty():
			_add_unique_smart_item(doc_state["characters"] as Array[String], cname.to_upper())
	elif ttype == "scene_heading":
		var sn: Dictionary = _split_fountain_scene_number(text)
		var loc: String = _extract_location_from_heading(str(sn.get("heading", text)))
		if not loc.is_empty():
			_add_unique_smart_item(doc_state["locations"] as Array[String], loc.to_upper())


## Extracts the location portion from a scene heading (e.g. `INT. BUNKER - NIGHT` -> `BUNKER`).
static func _extract_location_from_heading(heading: String) -> String:
	var clean: String = heading.strip_edges()
	if clean.begins_with("."):
		clean = clean.substr(1).strip_edges()
	var upper: String = clean.to_upper()
	var prefixes: Array[String] = [
		"INT./EXT. ", "INT/EXT. ", "INT/EXT ", "I/E. ", "I/E ",
		"INT. ", "EXT. ", "EST. ", "INT ", "EXT "
	]
	for pref: String in prefixes:
		if upper.begins_with(pref):
			clean = clean.substr(pref.length()).strip_edges()
			break
	var dash_idx: int = clean.rfind(" - ")
	if dash_idx > 0:
		clean = clean.substr(0, dash_idx).strip_edges()
	return clean


## Appends `item` to `arr` if non-empty and not already present.
static func _add_unique_smart_item(arr: Array[String], item: String) -> void:
	var clean: String = item.strip_edges()
	if not clean.is_empty() and not arr.has(clean):
		arr.append(clean)


## Builds the `<SmartType>` XML block with `<Characters>` and `<Locations>`.
static func _build_fdx_smart_type(doc_state: Dictionary) -> Array[String]:
	var chars: Array[String] = []
	var locs: Array[String] = []
	if doc_state.has("characters") and doc_state["characters"] is Array:
		for c: Variant in (doc_state["characters"] as Array):
			_add_unique_smart_item(chars, str(c))
	if doc_state.has("locations") and doc_state["locations"] is Array:
		for l: Variant in (doc_state["locations"] as Array):
			_add_unique_smart_item(locs, str(l))
	var out: Array[String] = ["  <SmartType>"]
	if chars.is_empty():
		out.append("    <Characters/>")
	else:
		out.append("    <Characters>")
		for ch_name: String in chars:
			out.append("      <Character>%s</Character>" % _escape_xml(ch_name))
		out.append("    </Characters>")
	if locs.is_empty():
		out.append("    <Locations/>")
	else:
		out.append("    <Locations>")
		for loc_name: String in locs:
			out.append("      <Location>%s</Location>" % _escape_xml(loc_name))
		out.append("    </Locations>")
	out.append("  </SmartType>")
	return out


## Builds the `<TagData>` XML block with `<TagCategories>`, `<TagDefinitions>`, and `<Tags>`.
static func _build_fdx_tag_data(doc_state: Dictionary) -> Array[String]:
	var out: Array[String] = ["  <TagData>", "    <TagCategories>"]
	for cat: Dictionary in TAG_CATEGORIES:
		out.append(
			"      <TagCategory Color=\"%s\" Id=\"%s\" Name=\"%s\" Number=\"%s\" Style=\"Bold\"/>"
			% [
				_escape_xml(str(cat["color"])),
				_escape_xml(str(cat["id"])),
				_escape_xml(str(cat["name"])),
				_escape_xml(str(cat["number"]))
			]
		)
	out.append("    </TagCategories>")
	var defs: Array = doc_state.get("tag_defs", []) if doc_state.get("tag_defs") is Array else []
	if defs.is_empty():
		out.append("    <TagDefinitions/>")
	else:
		out.append("    <TagDefinitions>")
		for d_var: Variant in defs:
			if not (d_var is Dictionary):
				continue
			var d: Dictionary = d_var
			out.append(
				"      <TagDefinition CatId=\"%s\" Id=\"%s\" Label=\"%s\" Slug=\"%s\"/>"
				% [
					_escape_xml(str(d["cat_id"])),
					_escape_xml(str(d["id"])),
					_escape_xml(str(d["label"])),
					_escape_xml(str(d["slug"]))
				]
			)
		out.append("    </TagDefinitions>")
	var groups: Array = (
		doc_state.get("tag_groups", []) if doc_state.get("tag_groups") is Array else []
	)
	if groups.is_empty():
		out.append("    <Tags/>")
	else:
		out.append("    <Tags>")
		for g_var: Variant in groups:
			if not (g_var is Dictionary):
				continue
			var g: Dictionary = g_var
			out.append("      <Tag Number=\"%s\">" % _escape_xml(str(g["number"])))
			var dids: Array = g.get("def_ids", []) if g.get("def_ids") is Array else []
			for did_var: Variant in dids:
				out.append("        <TagDefn Id=\"%s\"/>" % _escape_xml(str(did_var)))
			out.append("      </Tag>")
		out.append("    </Tags>")
	out.append("  </TagData>")
	return out


## Resolves parsed `<TagData>` references onto `raw_paragraphs` and returns `"type:slug" -> Label`.
static func _resolve_parsed_tag_data(
	raw_paragraphs: Array[Dictionary],
	tag_cat_map: Dictionary,
	tag_def_map: Dictionary,
	tag_group_map: Dictionary
) -> Dictionary:
	var display_names: Dictionary = {}
	var def_tokens: Dictionary = {}
	for def_id_var: Variant in tag_def_map.keys():
		var def_id: String = str(def_id_var)
		var def_d: Dictionary = tag_def_map[def_id]
		var cat_id: String = str(def_d.get("cat_id", ""))
		var etype: String = str(tag_cat_map.get(cat_id, _map_tag_category_to_type(cat_id, "")))
		var label: String = str(def_d.get("label", "")).strip_edges()
		var raw_slug: String = str(def_d.get("slug", "")).strip_edges()
		var slug: String = _sanitize_entity_slug(raw_slug if not raw_slug.is_empty() else label)
		if slug.is_empty():
			continue
		def_tokens[def_id] = "# %s:%s" % [etype, slug]
		if not label.is_empty():
			display_names["%s:%s" % [etype, slug]] = label
	for p: Dictionary in raw_paragraphs:
		var tnums_var: Variant = p.get("tag_numbers")
		if not (tnums_var is Array) or (tnums_var as Array).is_empty():
			continue
		var hash_tokens: Array[String] = []
		for tnum_var: Variant in (tnums_var as Array):
			var tnum: String = str(tnum_var).strip_edges()
			var dids_var: Variant = tag_group_map.get(tnum)
			if not (dids_var is Array):
				continue
			for did_var: Variant in (dids_var as Array):
				var htok: String = str(def_tokens.get(str(did_var), ""))
				if not htok.is_empty() and not hash_tokens.has(htok):
					hash_tokens.append(htok)
		if not hash_tokens.is_empty():
			p["resolved_tag_line"] = " ".join(hash_tokens)
	return display_names


## Maps a Final Draft `<TagCategory>` ID/Name to a KGB entity type.
static func _map_tag_category_to_type(cat_id: String, cat_name: String) -> String:
	var low_id: String = cat_id.strip_edges().to_lower()
	var low_name: String = cat_name.strip_edges().to_lower()
	if low_id.contains("location") or low_name.contains("location") or low_name.contains("set"):
		return "location"
	if low_id.contains("item") or low_name.contains("prop") or low_name.contains("item"):
		return "item"
	if low_id.contains("enemy") or low_name.contains("enem") or low_name.contains("antagonist"):
		return "enemy"
	return "character"


## Returns the `<TagCategory>` ID for a KGB entity type.
static func _category_id_for_type(entity_type: String) -> String:
	match entity_type:
		"location": return "cat_location"
		"item": return "cat_item"
		"enemy": return "cat_enemy"
		_: return "cat_character"


## Sanitizes an entity slug via ScreenplayModel's EntityRegistry preload (UTF-8 / Cyrillic safe).
static func _sanitize_entity_slug(raw: String) -> String:
	return ScreenplayModelCls.EntityRegistryCls.sanitize_slug(raw)


## Returns true if `line` is a `# <type>:<slug>` Game Bible entity tag line.
static func _is_entity_tag_line(line: String) -> bool:
	return ScreenplayModelCls.is_entity_tag_line(line)


## Converts Fountain inline emphasis (`***`, `**`, `*`, `_`) into FDX `<Text>` runs.
static func _fountain_inline_to_fdx_runs(text: String) -> String:
	var runs: Array[Dictionary] = ScreenplayModelCls.parse_inline_emphasis_runs(text)
	if runs.is_empty():
		return "<Text></Text>"
	var parts: PackedStringArray = PackedStringArray()
	for run: Dictionary in runs:
		var escaped: String = _escape_xml(str(run.get("text", "")))
		var styles: PackedStringArray = PackedStringArray()
		if bool(run.get("bold", false)):
			styles.append("Bold")
		if bool(run.get("italic", false)):
			styles.append("Italic")
		if bool(run.get("underline", false)):
			styles.append("Underline")
		if styles.is_empty():
			parts.append("<Text>%s</Text>" % escaped)
		else:
			parts.append("<Text Style=\"%s\">%s</Text>" % ["+".join(styles), escaped])
	return "".join(parts)


## Builds the `<TitlePage>` XML block from extended title-page metadata.
static func _build_fdx_title_page(
	tp: Dictionary,
	project_meta_b64: String = ""
) -> Array[String]:
	var tp_attrs: String = ""
	if not project_meta_b64.is_empty():
		tp_attrs = " KgbMetaVersion=\"%d\" KgbMeta=\"%s\"" % [
			ScriptCodecMetadataCls.SCHEMA_VERSION, _escape_xml(project_meta_b64)
		]
	var out: Array[String] = ["  <TitlePage%s>" % tp_attrs, "    <Content>"]
	var fields: Array[Array] = [
		["title", "Center", "Bold"],
		["credit", "Center", ""],
		["author", "Center", ""],
		["screenplay_by", "Center", ""],
		["story_by", "Center", ""],
		["based_on", "Center", ""],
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


## Populates `tp` from parsed `<TitlePage><Content>` paragraphs (KgbField + 8-field generic FDX).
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

	var items: Array[Dictionary] = []
	for p: Dictionary in tp_paragraphs:
		var txt: String = str(p.get("text", "")).strip_edges()
		if not txt.is_empty():
			items.append({
				"text": txt,
				"align": str(p.get("alignment", "")).strip_edges().to_lower()
			})
	if items.is_empty():
		if str(tp.get("title", "")).is_empty():
			tp["title"] = fallback_title
		return

	var used: Dictionary = {}
	var has_title: bool = false
	var has_credit: bool = false
	var has_author: bool = false
	# Pass 1: Explicit label prefixes (e.g. `Draft Date:`, `Contact:`, `Copyright:`, `Notes:`).
	for i: int in range(items.size()):
		var lbl: Dictionary = _match_tp_explicit_label(str(items[i]["text"]))
		if lbl.is_empty():
			continue
		var key: String = str(lbl["key"])
		var val: String = str(lbl["value"])
		_append_tp_field(tp, key, val)
		used[i] = true
		if key == "title":
			has_title = true
		elif key == "credit":
			has_credit = true
		elif key == "author":
			has_author = true

	# Pass 2: Center/top block -> title, credit, author, source.
	var has_centered: bool = false
	for i: int in range(items.size()):
		if not used.has(i) and str(items[i]["align"]) == "center":
			has_centered = true
			break
	for i: int in range(items.size()):
		if used.has(i):
			continue
		var txt: String = str(items[i]["text"])
		var align: String = str(items[i]["align"])
		var in_top_block: bool = (align == "center") if has_centered else (align != "right")
		if not in_top_block:
			continue
		if _looks_like_copyright(txt) or _looks_like_contact(txt) or _looks_like_draft_date(txt):
			continue
		if not has_title:
			tp["title"] = txt
			has_title = true
			used[i] = true
			continue
		if not has_credit and not has_author and _looks_like_credit(txt):
			tp["credit"] = txt
			has_credit = true
			used[i] = true
			continue
		if not has_author and not _looks_like_source(txt):
			tp["author"] = txt
			has_author = true
			used[i] = true
			continue
		if str(tp.get("source", "")).is_empty() and (align == "center" or _looks_like_source(txt)):
			tp["source"] = txt
			used[i] = true
			continue

	# Pass 3: Remaining paragraphs -> copyright, source, draft_date, contact, notes.
	for i: int in range(items.size()):
		if used.has(i):
			continue
		var txt: String = str(items[i]["text"])
		var align: String = str(items[i]["align"])
		if _looks_like_copyright(txt):
			_append_tp_field(tp, "copyright", txt)
		elif str(tp.get("source", "")).is_empty() and _looks_like_source(txt):
			tp["source"] = txt
		elif _looks_like_draft_date(txt):
			_append_tp_field(tp, "draft_date", txt)
		elif _looks_like_contact(txt):
			_append_tp_field(tp, "contact", txt)
		elif str(tp.get("contact", "")).is_empty() and align == "left" and not _looks_like_notes(txt):
			_append_tp_field(tp, "contact", txt)
		else:
			_append_tp_field(tp, "notes", txt)
		used[i] = true

	if not has_title and str(tp.get("title", "")).is_empty():
		tp["title"] = fallback_title


## Appends a value onto `tp[key]`, joining multiple lines with `\n`.
static func _append_tp_field(tp: Dictionary, key: String, val: String) -> void:
	var clean: String = val.strip_edges()
	if clean.is_empty():
		return
	var prev: String = str(tp.get(key, "")).strip_edges()
	if prev.is_empty() or (key == "title" and prev == str(tp.get("title", ""))):
		if prev.is_empty():
			tp[key] = clean
			return
	tp[key] = "%s\n%s" % [prev, clean]


## Matches explicit `Field: Value` prefixes on generic FDX title-page lines.
static func _match_tp_explicit_label(line: String) -> Dictionary:
	var low: String = line.to_lower()
	var mapping: Array[Array] = [
		["title:", "title", true],
		["credit:", "credit", true],
		["author:", "author", true],
		["authors:", "author", true],
		["source:", "source", true],
		["draft date:", "draft_date", true],
		["date:", "draft_date", true],
		["draft:", "draft_date", true],
		["contact:", "contact", true],
		["copyright:", "copyright", false],
		["notes:", "notes", true],
		["note:", "notes", true],
		["примечание:", "notes", true],
		["заметки:", "notes", true]
	]
	for entry: Array in mapping:
		var pref: String = str(entry[0])
		if low.begins_with(pref):
			var strip_pref: bool = bool(entry[2])
			var val: String = (
				line.substr(pref.length()).strip_edges() if strip_pref else line.strip_edges()
			)
			if not val.is_empty():
				return {"key": str(entry[1]), "value": val}
	return {}


## Returns true if `line` looks like a screenplay credit line (`Written by`, `Screenplay by`, etc.).
static func _looks_like_credit(line: String) -> bool:
	var low: String = line.to_lower()
	if _looks_like_source(line):
		return false
	return (
		low == "by" or low.begins_with("by ") or low.contains("written by")
		or low.contains("screenplay by") or low.contains("story by")
		or low.contains("teleplay by") or low.contains("created by")
		or low.contains("автор") or low.contains("сценарий")
	)


## Returns true if `line` looks like a source-material attribution (`Based on...`, `Adapted from...`).
static func _looks_like_source(line: String) -> bool:
	var low: String = line.to_lower()
	return (
		low.begins_with("based on") or low.begins_with("adapted from")
		or low.begins_with("inspired by") or low.begins_with("from the ")
		or low.begins_with("по мотивам")
	)


## Returns true if `line` looks like a copyright notice.
static func _looks_like_copyright(line: String) -> bool:
	var low: String = line.to_lower()
	return (
		line.contains("©") or low.contains("(c)") or low.contains("copyright")
		or low.contains("all rights reserved") or low.contains("wga")
		or low.contains("авторские права")
	)


## Returns true if `line` looks like a draft version or calendar date.
static func _looks_like_draft_date(line: String) -> bool:
	var low: String = line.to_lower()
	if low.contains("draft") or low.contains("revision") or low.contains("shooting") \
			or low.contains("polish") or low.contains("драфт") or low.contains("версия"):
		return true
	for m: String in MONTH_KEYWORDS:
		if low.contains(m):
			return true
	var digits: int = 0
	var seps: int = 0
	for i: int in range(line.length()):
		var ch: String = line.substr(i, 1)
		if ch >= "0" and ch <= "9":
			digits += 1
		elif ch == "-" or ch == "/" or ch == ".":
			seps += 1
	return digits >= 6 and digits <= 8 and seps >= 2 and line.length() <= 16


## Returns true if `line` looks like contact information (email, phone, agency, URL, address).
static func _looks_like_contact(line: String) -> bool:
	var low: String = line.to_lower()
	if line.contains("@") or low.contains("http://") or low.contains("https://") \
			or low.contains("www.") or low.contains("agent") or low.contains("agency") \
			or low.contains("management") or low.contains("represented") \
			or low.contains("tel:") or low.contains("phone") or low.contains("suite ") \
			or low.contains("blvd") or low.contains("ave.") or low.contains("street"):
		return true
	var digits: int = 0
	for i: int in range(line.length()):
		var ch: String = line.substr(i, 1)
		if ch >= "0" and ch <= "9":
			digits += 1
	return digits >= 7 and (line.contains("-") or line.contains("(") or line.contains("+"))


## Returns true if `line` explicitly signals title-page notes.
static func _looks_like_notes(line: String) -> bool:
	var low: String = line.to_lower()
	return (
		low.begins_with("note") or low.contains("confidential")
		or low.contains("production copy") or low.contains("for review")
	)


## Splits parsed FDX `<Content>` paragraphs into chapter dicts using standard or legacy markers.
static func _group_fdx_paragraphs_into_chapters(
	paragraphs: Array[Dictionary],
	default_ch_title: String
) -> Array[Dictionary]:
	var has_ch_markers: bool = false
	for p: Dictionary in paragraphs:
		var kf: String = str(p.get("kgb_field", "")).strip_edges()
		if kf == "chapter_heading" or kf == "chapter_meta":
			has_ch_markers = true
			break
		if not _extract_chapter_marker(p).is_empty():
			has_ch_markers = true
			break
	if not has_ch_markers:
		var single_beats: Array[Dictionary] = _group_fdx_paragraphs_into_beats(paragraphs)
		if single_beats.is_empty():
			return []
		return [{"title": default_ch_title, "meta": {}, "beats": single_beats}]
	var raw_groups: Array[Dictionary] = []
	var cur_group: Dictionary = {}
	for p: Dictionary in paragraphs:
		var kf: String = str(p.get("kgb_field", "")).strip_edges()
		var p_meta_var: Variant = p.get("kgb_meta")
		var p_meta: Dictionary = p_meta_var if p_meta_var is Dictionary else {}
		if kf == "chapter_heading":
			var ch_t: String = str(p.get("text", "")).strip_edges()
			if ch_t.is_empty():
				ch_t = "Chapter %d" % (raw_groups.size() + 1)
			var ch_meta: Dictionary = (
				p_meta if str(p_meta.get("scope", "")) == "chapter" else {}
			)
			cur_group = {
				"title": ch_t,
				"meta": ch_meta,
				"paragraphs": [] as Array[Dictionary]
			}
			raw_groups.append(cur_group)
			continue
		if kf == "chapter_meta":
			if cur_group.is_empty():
				cur_group = {
					"title": default_ch_title,
					"meta": {},
					"paragraphs": [] as Array[Dictionary]
				}
				raw_groups.append(cur_group)
			if str(p_meta.get("scope", "")) == "chapter":
				cur_group["meta"] = p_meta
			continue
		var sp_ch: String = _extract_chapter_marker(p)
		var p_ch_meta_var: Variant = p.get("kgb_ch_meta")
		var p_ch_meta: Dictionary = (
			p_ch_meta_var as Dictionary
			if p_ch_meta_var is Dictionary and str((p_ch_meta_var as Dictionary).get("scope", "")) == "chapter"
			else {}
		)
		if not sp_ch.is_empty():
			cur_group = {
				"title": sp_ch,
				"meta": p_ch_meta,
				"paragraphs": [] as Array[Dictionary]
			}
			raw_groups.append(cur_group)
		elif cur_group.is_empty():
			cur_group = {
				"title": default_ch_title,
				"meta": p_ch_meta,
				"paragraphs": [] as Array[Dictionary]
			}
			raw_groups.append(cur_group)
		elif (cur_group.get("meta", {}) as Dictionary).is_empty() and not p_ch_meta.is_empty():
			cur_group["meta"] = p_ch_meta
		var grp_paras: Array[Dictionary] = cur_group["paragraphs"]
		grp_paras.append(p)
	var chapters: Array[Dictionary] = []
	for grp: Dictionary in raw_groups:
		var grp_paras: Array[Dictionary] = grp["paragraphs"]
		var ch_beats: Array[Dictionary] = _group_fdx_paragraphs_into_beats(grp_paras)
		if not ch_beats.is_empty():
			chapters.append({
				"title": str(grp.get("title", default_ch_title)),
				"meta": grp.get("meta", {}),
				"beats": ch_beats
			})
	return chapters


## Extracts a `Chapter: <title>` marker from a paragraph's `<SceneProperties><Summary>` lines.
static func _extract_chapter_marker(p: Dictionary) -> String:
	var sum_var: Variant = p.get("summary_lines")
	if not (sum_var is Array):
		return ""
	for line_var: Variant in (sum_var as Array):
		var s: String = str(line_var).strip_edges()
		if s.to_lower().begins_with("chapter:"):
			return s.substr(8).strip_edges()
	return ""


## Converts parsed FDX `<Content>` paragraphs into beat dicts grouped by SceneProperties/KGB/Heading.
static func _group_fdx_paragraphs_into_beats(paragraphs: Array[Dictionary]) -> Array[Dictionary]:
	var beats: Array[Dictionary] = []
	var cur_seq_code: String = ""
	var cur_title: String = ""
	var cur_entity_tag_line: String = ""
	var cur_synopses: Array[String] = []
	var cur_meta: Dictionary = {}
	var cur_lines: Array[String] = []
	var has_beat_header: bool = false
	var prev_type: String = ""
	for p: Dictionary in paragraphs:
		var p_type: String = str(p.get("type", "Action"))
		var p_align: String = str(p.get("alignment", ""))
		var p_pb: bool = bool(p.get("starts_new_page", false))
		var dual_second: bool = bool(p.get("dual_second", false))
		var p_field: String = str(p.get("kgb_field", "")).strip_edges()
		var p_meta_var: Variant = p.get("kgb_meta")
		var p_meta: Dictionary = p_meta_var if p_meta_var is Dictionary else {}
		var p_num: String = str(p.get("number", "")).strip_edges()
		var p_scene_title: String = str(p.get("scene_title", "")).strip_edges()
		var p_tag_line: String = str(p.get("resolved_tag_line", "")).strip_edges()
		var p_summaries: Array[String] = _get_non_chapter_summaries(p)
		var text: String = str(p.get("text", "")).strip_edges()
		var notes_var: Variant = p.get("notes")
		var p_notes: Array = notes_var if notes_var is Array else []
		if p_field == "project_meta":
			continue
		if text.is_empty() and p_notes.is_empty() and p_scene_title.is_empty() \
				and p_tag_line.is_empty() and p_summaries.is_empty() and p_meta.is_empty():
			continue
		if p_field == "beat_meta":
			if (
				not cur_lines.is_empty()
				or not cur_synopses.is_empty()
				or has_beat_header
				or not cur_entity_tag_line.is_empty()
				or not cur_meta.is_empty()
			):
				beats.append(_make_beat_dict(
					cur_seq_code, cur_title, cur_entity_tag_line, cur_synopses, cur_lines, cur_meta
				))
				cur_seq_code = ""
				cur_title = ""
				cur_entity_tag_line = ""
				cur_synopses = []
				cur_lines = []
				cur_meta = {}
				prev_type = ""
			if str(p_meta.get("scope", "")) == "beat":
				cur_meta = p_meta
				cur_seq_code = str(p_meta.get("seq_code", ""))
				cur_title = str(p_meta.get("custom_title", ""))
			has_beat_header = true
			continue

		# Legacy KgbField paragraphs (backward compatibility).
		if p_field == "seq_heading":
			if (
				not cur_lines.is_empty()
				or not cur_synopses.is_empty()
				or has_beat_header
				or not cur_entity_tag_line.is_empty()
				or not cur_meta.is_empty()
			):
				beats.append(_make_beat_dict(
					cur_seq_code, cur_title, cur_entity_tag_line, cur_synopses, cur_lines, cur_meta
				))
				cur_lines = []
				cur_synopses = []
				cur_entity_tag_line = ""
				cur_meta = {}
				prev_type = ""
			var seq_info: Dictionary = ScreenplayModelCls._parse_import_seq_line(text)
			cur_seq_code = str(seq_info.get("seq_code", ""))
			cur_title = str(seq_info.get("title", ""))
			if str(p_meta.get("scope", "")) == "beat":
				cur_meta = p_meta
			has_beat_header = true
			continue
		if p_field == "entity_tags":
			cur_entity_tag_line = _merge_tag_lines(cur_entity_tag_line, text)
			continue
		if p_field == "synopsis":
			if not text.is_empty():
				if not cur_lines.is_empty():
					cur_lines.append("")
				cur_lines.append("= %s" % text)
				cur_synopses.append(text)
			prev_type = "Synopsis"
			continue
		if p_field == "section":
			if not cur_lines.is_empty():
				cur_lines.append("")
			cur_lines.append(text if text.begins_with("#") else "# %s" % text)
			prev_type = "Section"
			continue

		# Standard <SceneProperties Title="..."> or KgbMeta beat boundary.
		var sp_is_seq: bool = p_scene_title.to_upper().begins_with("SEQ.")
		var sp_has_beat_meta: bool = (str(p_meta.get("scope", "")) == "beat")
		var sp_starts_beat: bool = (
			sp_is_seq
			or sp_has_beat_meta
			or (not p_scene_title.is_empty() and p_type != "Scene Heading")
		)
		if sp_starts_beat:
			if (
				not cur_lines.is_empty()
				or not cur_synopses.is_empty()
				or has_beat_header
				or not cur_entity_tag_line.is_empty()
				or not cur_meta.is_empty()
			):
				beats.append(_make_beat_dict(
					cur_seq_code, cur_title, cur_entity_tag_line, cur_synopses, cur_lines, cur_meta
				))
				cur_lines = []
				cur_synopses = []
				cur_entity_tag_line = ""
				cur_meta = {}
				prev_type = ""
			if sp_is_seq:
				var sp_seq: Dictionary = ScreenplayModelCls._parse_import_seq_line(p_scene_title)
				cur_seq_code = str(sp_seq.get("seq_code", ""))
				cur_title = str(sp_seq.get("title", ""))
			elif not p_scene_title.is_empty():
				cur_seq_code = ""
				cur_title = p_scene_title
			elif sp_has_beat_meta:
				cur_seq_code = str(p_meta.get("seq_code", ""))
				cur_title = str(p_meta.get("custom_title", ""))
			if sp_has_beat_meta:
				cur_meta = p_meta
			has_beat_header = true
		elif p_type == "Scene Heading":
			if not has_beat_header and (not cur_lines.is_empty() or not cur_synopses.is_empty()):
				beats.append(_make_beat_dict(
					cur_seq_code, cur_title, cur_entity_tag_line, cur_synopses, cur_lines, cur_meta
				))
				cur_seq_code = ""
				cur_title = ""
				cur_entity_tag_line = ""
				cur_synopses = []
				cur_meta = {}
				cur_lines = []
				has_beat_header = false
				prev_type = ""
			if cur_title.is_empty():
				cur_title = p_scene_title if not p_scene_title.is_empty() else text

		if not p_tag_line.is_empty():
			cur_entity_tag_line = _merge_tag_lines(cur_entity_tag_line, p_tag_line)
		for sl: String in p_summaries:
			if not cur_lines.is_empty():
				cur_lines.append("")
			if sl.begins_with("#"):
				cur_lines.append(sl)
				prev_type = "Section"
			else:
				cur_lines.append("= %s" % sl)
				cur_synopses.append(sl)
				prev_type = "Synopsis"

		if text.is_empty():
			if not p_notes.is_empty():
				if not cur_lines.is_empty():
					cur_lines.append("")
				_append_fountain_notes(cur_lines, p_notes)
				prev_type = "Note"
			continue

		if p_type == "Scene Heading":
			if not cur_lines.is_empty():
				cur_lines.append("")
			if p_pb:
				cur_lines.append("===")
				cur_lines.append("")
			var sh_line: String = (
				text if ScreenplayModelCls.is_scene_heading(text) else ".%s" % text
			)
			if not p_num.is_empty() and not sh_line.ends_with("#%s#" % p_num):
				sh_line = "%s #%s#" % [sh_line, p_num]
			cur_lines.append(sh_line)
			_append_fountain_notes(cur_lines, p_notes)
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
		_append_fountain_notes(cur_lines, p_notes)
		prev_type = p_type
	if (
		not cur_lines.is_empty()
		or not cur_synopses.is_empty()
		or has_beat_header
		or not cur_entity_tag_line.is_empty()
		or not cur_meta.is_empty()
	):
		beats.append(_make_beat_dict(
			cur_seq_code, cur_title, cur_entity_tag_line, cur_synopses, cur_lines, cur_meta
		))
	return beats


## Builds a normalized parsed beat dictionary.
static func _make_beat_dict(
	seq_code: String,
	title: String,
	entity_tag_line: String,
	synopses: Array[String],
	lines: Array[String],
	meta: Dictionary = {}
) -> Dictionary:
	return {
		"seq_code": seq_code,
		"title": title if not title.is_empty() else "Opening Scene",
		"entity_tag_line": entity_tag_line,
		"synopsis": "\n".join(synopses).strip_edges(),
		"body": "\n".join(lines).strip_edges(),
		"meta": meta
	}


## Returns `<SceneProperties><Summary>` lines excluding `Chapter: ...` markers.
static func _get_non_chapter_summaries(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var sum_var: Variant = p.get("summary_lines")
	if not (sum_var is Array):
		return out
	for line_var: Variant in (sum_var as Array):
		var s: String = str(line_var).strip_edges()
		if not s.is_empty() and not s.to_lower().begins_with("chapter:"):
			out.append(s)
	return out


## Merges two `# <type>:<slug>` tag lines while deduplicating tokens and preserving order.
static func _merge_tag_lines(existing: String, incoming: String) -> String:
	var a: String = existing.strip_edges()
	var b: String = incoming.strip_edges()
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	var tokens: Array[String] = []
	for src: String in [a, b]:
		var parts: PackedStringArray = src.split(" ", false)
		var i: int = 0
		while i < parts.size():
			if parts[i] == "#" and i + 1 < parts.size():
				var pair_tok: String = "# %s" % parts[i + 1]
				if not tokens.has(pair_tok):
					tokens.append(pair_tok)
				i += 2
			else:
				if not tokens.has(parts[i]):
					tokens.append(parts[i])
				i += 1
	return " ".join(tokens)
## Appends extracted `<ScriptNote>` lines as Fountain `[[note]]` syntax to `cur_lines`.
static func _append_fountain_notes(cur_lines: Array[String], notes: Array) -> void:
	for n_var: Variant in notes:
		var clean_n: String = str(n_var).strip_edges()
		if not clean_n.is_empty():
			cur_lines.append("[[%s]]" % clean_n)


## Normalizes raw `<ScriptNote>` paragraph text into a safe single-line Fountain note string.
static func _normalize_note_line(raw_note: String) -> String:
	var single: String = raw_note.replace("\r\n", " ").replace("\r", " ").replace("\n", " ")
	return single.replace("]]", "] ]").strip_edges()


## Joins FDX `<Text>` runs into plain text (used for `<TitlePage>` metadata).
static func _join_text_runs_plain(runs: Array[Dictionary]) -> String:
	var out: String = ""
	for r: Dictionary in runs:
		out += str(r.get("text", ""))
	return out


## Joins FDX `<Text>` runs into Fountain inline emphasis syntax with spaces outside markers.
static func _join_text_runs_to_fountain(runs: Array[Dictionary]) -> String:
	var out: String = ""
	for r: Dictionary in runs:
		var txt: String = str(r.get("text", ""))
		var style: String = str(r.get("style", "")).to_lower()
		var has_b: bool = style.contains("bold")
		var has_i: bool = style.contains("italic")
		var has_u: bool = style.contains("underline")
		if not (has_b or has_i or has_u):
			out += txt
			continue
		var n: int = txt.length()
		var start_i: int = 0
		while start_i < n and (txt.substr(start_i, 1) == " " or txt.substr(start_i, 1) == "\t"):
			start_i += 1
		var end_i: int = n - 1
		while end_i >= start_i and (txt.substr(end_i, 1) == " " or txt.substr(end_i, 1) == "\t"):
			end_i -= 1
		if start_i > end_i:
			out += txt
			continue
		var lead: String = txt.substr(0, start_i)
		var core: String = txt.substr(start_i, end_i - start_i + 1)
		var trail: String = txt.substr(end_i + 1)
		if has_b and has_i:
			core = "***%s***" % core
		elif has_b:
			core = "**%s**" % core
		elif has_i:
			core = "*%s*" % core
		if has_u:
			core = "_%s_" % core
		out += lead + core + trail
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


## Unescapes standard named and numeric (`&#...;`, `&#x...;`) XML entities back to UTF-8 text.
static func _unescape_xml(text: String) -> String:
	if not text.contains("&"):
		return text
	var out: String = ""
	var pos: int = 0
	var length: int = text.length()
	while pos < length:
		var amp_idx: int = text.find("&", pos)
		if amp_idx == -1:
			out += text.substr(pos)
			break
		out += text.substr(pos, amp_idx - pos)
		if text.substr(amp_idx, 5) == "&amp;":
			out += "&"
			pos = amp_idx + 5
		elif text.substr(amp_idx, 4) == "&lt;":
			out += "<"
			pos = amp_idx + 4
		elif text.substr(amp_idx, 4) == "&gt;":
			out += ">"
			pos = amp_idx + 4
		elif text.substr(amp_idx, 6) == "&quot;":
			out += "\""
			pos = amp_idx + 6
		elif text.substr(amp_idx, 6) == "&apos;":
			out += "'"
			pos = amp_idx + 6
		elif amp_idx + 2 < length and text.substr(amp_idx, 2) == "&#":
			var semi_idx: int = text.find(";", amp_idx + 2)
			var cp: int = -1
			if semi_idx != -1:
				var body: String = text.substr(amp_idx + 2, semi_idx - amp_idx - 2)
				cp = _parse_xml_code_point(body)
			if cp > 0:
				out += String.chr(cp)
				pos = semi_idx + 1
			else:
				out += "&"
				pos = amp_idx + 1
		else:
			out += "&"
			pos = amp_idx + 1
	return out


## Parses a decimal or hexadecimal XML numeric entity body, returning -1 if invalid/surrogate.
static func _parse_xml_code_point(body: String) -> int:
	if body.is_empty():
		return -1
	var val: int = 0
	var is_hex: bool = body.begins_with("x") or body.begins_with("X")
	var start_idx: int = 1 if is_hex else 0
	if start_idx >= body.length():
		return -1
	for i: int in range(start_idx, body.length()):
		var c: int = body.unicode_at(i)
		var digit: int = -1
		if c >= 48 and c <= 57:
			digit = c - 48
		elif is_hex and c >= 65 and c <= 70:
			digit = c - 55
		elif is_hex and c >= 97 and c <= 102:
			digit = c - 87
		if digit < 0:
			return -1
		val = val * (16 if is_hex else 10) + digit
		if val > 0x10FFFF:
			return -1
	if val <= 0 or (val >= 0xD800 and val <= 0xDFFF):
		return -1
	return val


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


## Builds an `id -> chapter Dictionary` lookup map from `project["chapters"]`.
static func _build_chapter_map(project: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var chs_var: Variant = project.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				var ch_id: String = str((ch_var as Dictionary).get("id", "")).strip_edges()
				if not ch_id.is_empty():
					out[ch_id] = ch_var
	return out
