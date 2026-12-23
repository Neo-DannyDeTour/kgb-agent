## Native GDScript Final Draft (.fdx) XML bidirectional codec using Godot XMLParser.
class_name FdxCodec
extends RefCounted

## Entity registry helper preload for normalizing entity tags.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Project schema helper preload for building normalized ProjectSchema v2 projects.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Screenplay model helper preload for beat collection and Fountain classifiers.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Prefix markers embedded in `<ScriptNote>` elements for lossless KGB round-trip.
const META_TITLE_PREFIX: String = "KGB_TITLE_PAGE:"
const META_CHAPTER_PREFIX: String = "KGB_CHAPTER:"
const META_BEAT_PREFIX: String = "KGB_BEAT:"

## Standard Fountain / Final Draft title page keys preserved across round-trip.
const TITLE_PAGE_KEYS: Array[String] = [
	"title", "credit", "author", "draft_date", "source", "notes", "contact", "copyright"
]


## Exports a ProjectSchema v2 project (or single chapter) to Final Draft `.fdx` XML.
static func export_project_fdx(
	project: Dictionary,
	chapter_filter_id: String = "",
	_lang: String = "en",
	beat_override: Dictionary = {}
) -> String:
	var out: Array[String] = [
		"<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\" ?>",
		"<FinalDraft DocumentType=\"Script\" Template=\"No\" Version=\"1\">",
		"\t<Content>"
	]
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		project, chapter_filter_id
	)
	var ch_lookup: Dictionary = _build_chapter_lookup(project)
	var ov_key: String = str(beat_override.get("key", ""))
	var last_ch_id: String = ""
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var pending_notes: Array[String] = []
		if ch_id != last_ch_id:
			var ch_meta: Dictionary = _build_chapter_meta(ch_lookup, ch_id, beat)
			pending_notes.append(_make_script_note_xml(
				"KGB_CHAPTER", META_CHAPTER_PREFIX + JSON.stringify(ch_meta)
			))
			last_ch_id = ch_id
		var skey: String = "%s::%s" % [ch_id, str(beat.get("beat_uid", ""))]
		var use_ov: bool = not ov_key.is_empty() and skey == ov_key
		var seq_code: String = (
			str(beat_override.get("seq_code", "")).strip_edges()
			if use_ov and beat_override.has("seq_code")
			else str(beat.get("seq_code", ""))
		)
		var custom_title: String = (
			str(beat_override.get("custom_title", "")).strip_edges()
			if use_ov and beat_override.has("custom_title")
			else str(beat.get("custom_title", ""))
		)
		var beat_meta: Dictionary = _build_beat_meta(beat, seq_code, custom_title)
		pending_notes.append(_make_script_note_xml(
			"KGB_BEAT", META_BEAT_PREFIX + JSON.stringify(beat_meta)
		))
		var body: String = _resolve_beat_body(beat, beat_scripts, skey, use_ov, beat_override)
		var paras: Array[Dictionary] = _fountain_body_to_paragraphs(body)
		if paras.is_empty():
			out.append(_format_paragraph_xml("General", "", "", "", pending_notes))
		else:
			for p_idx: int in range(paras.size()):
				var p: Dictionary = paras[p_idx]
				var p_type: String = str(p.get("type", "Action"))
				var p_text: String = str(p.get("text", ""))
				var p_align: String = str(p.get("alignment", ""))
				var p_num: String = (
					seq_code if p_idx == 0 and p_type == "Scene Heading" else ""
				)
				var p_notes: Array[String] = pending_notes if p_idx == 0 else ([] as Array[String])
				out.append(_format_paragraph_xml(p_type, p_text, p_num, p_align, p_notes))
	out.append("\t</Content>")
	out.append_array(_build_title_page_xml(project))
	out.append("</FinalDraft>")
	return "\n".join(out) + "\n"


## Parses Final Draft `.fdx` XML into a ProjectSchema v2 dictionary (returns `{}` on error).
static func parse_fdx(xml_text: String, fallback_title: String = "Imported Script") -> Dictionary:
	var res: Dictionary = parse_fdx_result(xml_text, fallback_title)
	if not bool(res.get("ok", false)):
		return {}
	var proj_var: Variant = res.get("project")
	return proj_var if proj_var is Dictionary else {}


## Parses Final Draft `.fdx` XML and returns `{ok, error, project}` with strict validation.
static func parse_fdx_result(
	xml_text: String,
	fallback_title: String = "Imported Script"
) -> Dictionary:
	var clean_xml: String = xml_text.strip_edges()
	if clean_xml.is_empty():
		return {"ok": false, "error": "FDX file is empty", "project": {}}
	var parser: XMLParser = XMLParser.new()
	var open_err: Error = parser.open_buffer(clean_xml.to_utf8_buffer())
	if open_err != OK:
		return {"ok": false, "error": "Malformed XML: failed to open buffer", "project": {}}
	var state: Dictionary = _make_parse_state(fallback_title)
	var parse_err: String = _walk_fdx_xml(parser, state)
	if not parse_err.is_empty():
		return {"ok": false, "error": parse_err, "project": {}}
	if not bool(state.get("saw_root", false)):
		return {
			"ok": false,
			"error": "Invalid FDX file: missing <FinalDraft> root element",
			"project": {}
		}
	var proj: Dictionary = _build_project_from_state(state, fallback_title)
	return {"ok": true, "error": "", "project": proj}


## Walks all XML nodes with tag-balance validation and extracts title page, paragraphs, and notes.
static func _walk_fdx_xml(parser: XMLParser, state: Dictionary) -> String:
	var stack: Array[String] = []
	while true:
		var err: Error = parser.read()
		if err == ERR_FILE_EOF:
			break
		if err != OK:
			return "Malformed XML: parser error (%d)" % int(err)
		var ntype: XMLParser.NodeType = parser.get_node_type()
		if ntype == XMLParser.NODE_ELEMENT:
			var name: String = parser.get_node_name()
			if name.is_empty():
				return "Malformed XML: empty element tag"
			var is_empty_tag: bool = parser.is_empty()
			if not is_empty_tag:
				stack.append(name)
			_handle_element_start(parser, name, stack, is_empty_tag, state)
		elif ntype == XMLParser.NODE_ELEMENT_END:
			var end_name: String = parser.get_node_name()
			if stack.is_empty() or stack[stack.size() - 1] != end_name:
				return "Malformed XML: mismatched closing tag </%s>" % end_name
			_handle_element_end(end_name, stack, state)
			stack.pop_back()
		elif ntype == XMLParser.NODE_TEXT or ntype == XMLParser.NODE_CDATA:
			_handle_text_node(parser.get_node_data(), stack, state)
	if not stack.is_empty():
		return "Malformed XML: unclosed tag <%s>" % stack[stack.size() - 1]
	return ""


## Initializes mutable parser state dictionary for `_walk_fdx_xml`.
static func _make_parse_state(fallback_title: String) -> Dictionary:
	return {
		"saw_root": false,
		"in_title_page": false,
		"in_main_content": false,
		"in_script_note": false,
		"note_depth": 0,
		"note_name": "",
		"note_chunks": [] as Array[String],
		"in_para": false,
		"para_type": "Action",
		"para_number": "",
		"para_align": "",
		"para_chunks": [] as Array[String],
		"para_notes": [] as Array[Dictionary],
		"title_page_lines": [] as Array[String],
		"title_page_meta": {},
		"paragraphs": [] as Array[Dictionary],
		"fallback_title": fallback_title
	}


## Handles opening XML elements inside `<FinalDraft>`.
static func _handle_element_start(
	parser: XMLParser,
	name: String,
	stack: Array[String],
	is_empty_tag: bool,
	state: Dictionary
) -> void:
	if name == "FinalDraft":
		state["saw_root"] = true
		return
	if name == "TitlePage" and not is_empty_tag:
		state["in_title_page"] = true
		return
	if name == "Content" and not is_empty_tag:
		if not bool(state["in_title_page"]) and stack.size() == 2:
			state["in_main_content"] = true
		return
	if name == "ScriptNote" and not is_empty_tag:
		state["in_script_note"] = true
		state["note_depth"] = stack.size()
		state["note_name"] = _get_attr(parser, "Name")
		state["note_chunks"] = [] as Array[String]
		return
	if name == "Paragraph" and not bool(state["in_script_note"]):
		if bool(state["in_main_content"]) or bool(state["in_title_page"]):
			state["in_para"] = not is_empty_tag
			state["para_type"] = _get_attr(parser, "Type", "Action")
			state["para_number"] = _get_attr(parser, "Number")
			state["para_align"] = _get_attr(parser, "Alignment")
			state["para_chunks"] = [] as Array[String]
			state["para_notes"] = [] as Array[Dictionary]


## Handles closing XML elements, finalizing paragraphs and script notes.
static func _handle_element_end(name: String, stack: Array[String], state: Dictionary) -> void:
	if name == "TitlePage":
		state["in_title_page"] = false
		return
	if name == "Content" and bool(state["in_main_content"]) and stack.size() == 2:
		state["in_main_content"] = false
		return
	if name == "ScriptNote" and bool(state["in_script_note"]):
		if stack.size() == int(state["note_depth"]):
			var note_chunks: Array[String] = state["note_chunks"]
			var note_text: String = "".join(note_chunks).strip_edges()
			var note_dict: Dictionary = {
				"name": str(state["note_name"]),
				"text": note_text
			}
			_record_script_note(note_dict, state)
			state["in_script_note"] = false
			state["note_depth"] = 0
			state["note_name"] = ""
			state["note_chunks"] = [] as Array[String]
		return
	if name == "Paragraph" and not bool(state["in_script_note"]) and bool(state["in_para"]):
		state["in_para"] = false
		var chunks: Array[String] = state["para_chunks"]
		var text: String = "".join(chunks)
		if bool(state["in_title_page"]):
			var trimmed_tp: String = text.strip_edges()
			if not trimmed_tp.is_empty():
				var tp_lines: Array[String] = state["title_page_lines"]
				tp_lines.append(trimmed_tp)
		elif bool(state["in_main_content"]):
			var paras: Array[Dictionary] = state["paragraphs"]
			var p_notes: Array[Dictionary] = state["para_notes"]
			paras.append({
				"type": str(state["para_type"]),
				"number": str(state["para_number"]),
				"alignment": str(state["para_align"]),
				"text": text,
				"notes": p_notes.duplicate(true)
			})


## Captures text inside `<Text>` elements for paragraphs and `<ScriptNote>` blocks.
static func _handle_text_node(raw_text: String, stack: Array[String], state: Dictionary) -> void:
	if stack.is_empty():
		return
	var parent_tag: String = stack[stack.size() - 1]
	if parent_tag != "Text":
		return
	var decoded: String = _unescape_xml(raw_text)
	if bool(state["in_script_note"]):
		var n_chunks: Array[String] = state["note_chunks"]
		n_chunks.append(decoded)
	elif bool(state["in_para"]):
		var p_chunks: Array[String] = state["para_chunks"]
		p_chunks.append(decoded)


## Stores a parsed `<ScriptNote>` on title-page metadata or the active paragraph.
static func _record_script_note(note_dict: Dictionary, state: Dictionary) -> void:
	var note_text: String = str(note_dict.get("text", "")).strip_edges()
	if note_text.begins_with(META_TITLE_PREFIX):
		var parsed: Variant = JSON.parse_string(note_text.substr(META_TITLE_PREFIX.length()))
		if parsed is Dictionary:
			state["title_page_meta"] = parsed
		return
	if bool(state["in_para"]):
		var p_notes: Array[Dictionary] = state["para_notes"]
		p_notes.append(note_dict)


## Converts parsed FDX paragraphs, notes, and title-page data into a normalized ProjectSchema v2.
static func _build_project_from_state(state: Dictionary, fallback_title: String) -> Dictionary:
	var title_page: Dictionary = _resolve_parsed_title_page(state, fallback_title)
	var proj_title: String = str(title_page.get("title", fallback_title)).strip_edges()
	if proj_title.is_empty():
		proj_title = fallback_title
	var raw_chapters: Array[Dictionary] = _group_paragraphs_into_chapters(state["paragraphs"])
	return _assemble_project(proj_title, title_page, raw_chapters)


## Builds title-page dict from `KGB_TITLE_PAGE` note or heuristic `<TitlePage>` lines.
static func _resolve_parsed_title_page(state: Dictionary, fallback_title: String) -> Dictionary:
	var tp: Dictionary = {
		"title": fallback_title,
		"credit": "Written by",
		"author": "",
		"draft_date": "",
		"source": "",
		"notes": "",
		"contact": "",
		"copyright": ""
	}
	var meta_var: Variant = state.get("title_page_meta")
	if meta_var is Dictionary and not (meta_var as Dictionary).is_empty():
		var meta: Dictionary = meta_var
		for k: String in TITLE_PAGE_KEYS:
			if meta.has(k):
				tp[k] = str(meta.get(k, "")).strip_edges()
		if str(tp.get("title", "")).is_empty():
			tp["title"] = fallback_title
		return tp
	var lines: Array[String] = state["title_page_lines"]
	if lines.size() >= 1:
		tp["title"] = lines[0]
	if lines.size() >= 2:
		var second_low: String = lines[1].to_lower()
		if second_low.contains("written by") or second_low.contains("by"):
			tp["credit"] = lines[1]
			if lines.size() >= 3:
				tp["author"] = lines[2]
			if lines.size() >= 4:
				tp["draft_date"] = lines[3]
		else:
			tp["author"] = lines[1]
			if lines.size() >= 3:
				tp["draft_date"] = lines[2]
	return tp


## Groups parsed FDX paragraphs into chapter/beat accumulators using KGB notes or Scene Headings.
static func _group_paragraphs_into_chapters(paragraphs: Array[Dictionary]) -> Array[Dictionary]:
	var chapters: Array[Dictionary] = []
	var cur_ch: Dictionary = {}
	var cur_beat: Dictionary = {}
	var has_kgb_notes: bool = _paragraphs_have_kgb_notes(paragraphs)
	for para: Dictionary in paragraphs:
		var p_notes: Array = para.get("notes", [])
		for n_var: Variant in p_notes:
			if not (n_var is Dictionary):
				continue
			var n_text: String = str((n_var as Dictionary).get("text", "")).strip_edges()
			if n_text.begins_with(META_CHAPTER_PREFIX):
				var ch_meta: Variant = JSON.parse_string(
					n_text.substr(META_CHAPTER_PREFIX.length())
				)
				if ch_meta is Dictionary:
					cur_ch = _start_chapter_from_meta(chapters, ch_meta)
					cur_beat = {}
			elif n_text.begins_with(META_BEAT_PREFIX):
				var b_meta: Variant = JSON.parse_string(n_text.substr(META_BEAT_PREFIX.length()))
				if b_meta is Dictionary:
					if cur_ch.is_empty():
						cur_ch = _start_chapter_from_meta(chapters, {"title": "Chapter 1"})
					cur_beat = _start_beat_from_meta(cur_ch, b_meta)
		var p_type: String = str(para.get("type", "Action"))
		var p_text: String = str(para.get("text", ""))
		var p_num: String = str(para.get("number", "")).strip_edges()
		if not has_kgb_notes and p_type == "Scene Heading":
			if cur_ch.is_empty():
				cur_ch = _start_chapter_from_meta(chapters, {"title": "Chapter 1"})
			cur_beat = _start_beat_from_meta(cur_ch, {
				"seq_code": p_num,
				"custom_title": p_text.strip_edges()
			})
		if cur_ch.is_empty():
			cur_ch = _start_chapter_from_meta(chapters, {"title": "Chapter 1"})
		if cur_beat.is_empty():
			cur_beat = _start_beat_from_meta(cur_ch, {"custom_title": "Opening Beat"})
		if not p_text.strip_edges().is_empty():
			var b_paras: Array = cur_beat["paragraphs"]
			b_paras.append(para)
	return chapters


## Returns true if any paragraph contains a `KGB_CHAPTER:` or `KGB_BEAT:` script note.
static func _paragraphs_have_kgb_notes(paragraphs: Array[Dictionary]) -> bool:
	for para: Dictionary in paragraphs:
		var p_notes: Array = para.get("notes", [])
		for n_var: Variant in p_notes:
			if n_var is Dictionary:
				var txt: String = str((n_var as Dictionary).get("text", "")).strip_edges()
				if txt.begins_with(META_CHAPTER_PREFIX) or txt.begins_with(META_BEAT_PREFIX):
					return true
	return false


## Assembles a normalized ProjectSchema v2 dictionary from parsed FDX chapters and beats.
static func _assemble_project(
	title: String,
	title_page: Dictionary,
	raw_chapters: Array[Dictionary]
) -> Dictionary:
	var first_title: String = "Chapter 1"
	if not raw_chapters.is_empty():
		first_title = str(raw_chapters[0].get("title", "Chapter 1"))
	var project: Dictionary = ProjectSchemaCls.create_game_project(
		"", title, first_title, 3, 3, 4, ""
	)
	var scr: Dictionary = project["script"]
	scr["title_page"] = title_page.duplicate(true)
	var beat_scripts: Dictionary = scr["beat_scripts"]
	var out_chapters: Array = []
	var max_uid_num: int = 0
	for ch_idx: int in range(raw_chapters.size()):
		var raw_ch: Dictionary = raw_chapters[ch_idx]
		var ch_num: int = maxi(1, int(raw_ch.get("chapter_num", ch_idx + 1)))
		var ch_id: String = str(raw_ch.get("id", "")).strip_edges()
		if ch_id.is_empty():
			ch_id = "ch_1" if ch_num == 1 else "ch_%d" % ch_num
		var raw_beats: Array = raw_ch.get("beats", [])
		var dims: Vector3i = _compute_chapter_dims(raw_ch, raw_beats)
		var ch: Dictionary = ProjectSchemaCls.create_chapter(
			ch_num, str(raw_ch.get("title", "Chapter %d" % ch_num)),
			dims.x, dims.y, dims.z, "", ch_id
		)
		var cells: Dictionary = (ch["matrix"] as Dictionary)["cells"]
		var cells_per_act: int = dims.z * dims.y
		for b_idx: int in range(raw_beats.size()):
			var rb: Dictionary = raw_beats[b_idx]
			var coord: String = _resolve_beat_coord(rb, b_idx, dims, cells_per_act, cells)
			var beat_uid: String = str(rb.get("beat_uid", "")).strip_edges()
			if beat_uid.is_empty():
				beat_uid = ProjectSchemaCls.next_beat_uid(project)
			else:
				max_uid_num = maxi(max_uid_num, _extract_uid_num(beat_uid))
			var body: String = _paragraphs_to_fountain_body(rb.get("paragraphs", []))
			var cell: Dictionary = _build_cell_dict(rb, beat_uid, body, b_idx)
			cells[coord] = cell
			if not body.is_empty():
				beat_scripts[ProjectSchemaCls.make_script_key(ch_id, beat_uid)] = body
		out_chapters.append(ch)
	if max_uid_num >= int(project.get("beat_uid_seq", 1)):
		project["beat_uid_seq"] = max_uid_num + 1
	if not out_chapters.is_empty():
		project["chapters"] = out_chapters
		project["active_chapter_id"] = str((out_chapters[0] as Dictionary).get("id", "ch_1"))
	return ProjectSchemaCls.normalize_project(project)


## Computes `(act_count, cols_per_act, rows)` covering both recorded dims and beat coordinates.
static func _compute_chapter_dims(raw_ch: Dictionary, raw_beats: Array) -> Vector3i:
	var act_count: int = clampi(int(raw_ch.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(raw_ch.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(4, int(raw_ch.get("rows", 4)))
	for b_var: Variant in raw_beats:
		if b_var is Dictionary:
			var rb: Dictionary = b_var
			var a: int = int(rb.get("act", -1))
			var r: int = int(rb.get("row", -1))
			var c: int = int(rb.get("col", -1))
			if a >= 0:
				act_count = clampi(maxi(act_count, a + 1), 1, 5)
			if c >= 0:
				cols_per_act = clampi(maxi(cols_per_act, c + 1), 1, 6)
			if r >= 0:
				rows = maxi(rows, r + 1)
	var min_rows: int = ceili(float(raw_beats.size()) / float(act_count * cols_per_act))
	rows = maxi(rows, min_rows)
	return Vector3i(act_count, cols_per_act, rows)


## Resolves target matrix coordinate using recorded `(act, row, col)` or linear fallback.
static func _resolve_beat_coord(
	rb: Dictionary,
	b_idx: int,
	dims: Vector3i,
	cells_per_act: int,
	cells: Dictionary
) -> String:
	var a: int = int(rb.get("act", -1))
	var r: int = int(rb.get("row", -1))
	var c: int = int(rb.get("col", -1))
	if a >= 0 and r >= 0 and c >= 0:
		var cand: String = "a%d_r%d_c%d" % [a, r, c]
		if not cells.has(cand):
			return cand
	var act_i: int = mini(b_idx / cells_per_act, dims.x - 1)
	var rem: int = b_idx % cells_per_act
	var linear: String = "a%d_r%d_c%d" % [act_i, rem / dims.y, rem % dims.y]
	var probe: int = b_idx
	while cells.has(linear) and probe < dims.x * cells_per_act:
		probe += 1
		act_i = mini(probe / cells_per_act, dims.x - 1)
		rem = probe % cells_per_act
		linear = "a%d_r%d_c%d" % [act_i, rem / dims.y, rem % dims.y]
	return linear


## Builds a normalized matrix cell dictionary from a parsed beat accumulator.
static func _build_cell_dict(
	rb: Dictionary,
	beat_uid: String,
	body: String,
	b_idx: int
) -> Dictionary:
	var seq_code: String = str(rb.get("seq_code", "")).strip_edges()
	var custom_title: String = str(rb.get("custom_title", "")).strip_edges()
	var beat_ids: Array[int] = _to_int_array(rb.get("beat_ids"))
	if custom_title.is_empty() and body.is_empty() and beat_ids.is_empty():
		custom_title = "Beat %d" % (b_idx + 1)
	var cell: Dictionary = {
		"beat_uid": beat_uid,
		"seq_code": seq_code,
		"custom_title": custom_title,
		"beat_ids": beat_ids,
		"notes": body,
		"locked": bool(rb.get("locked", false)),
		"is_custom": beat_ids.is_empty()
	}
	if rb.has("synopsis"):
		cell["synopsis"] = str(rb.get("synopsis", ""))
	if rb.has("entity_tags"):
		cell["entity_tags"] = EntityRegistryCls.normalize_entity_tags(rb.get("entity_tags"))
	if rb.has("tags") and rb.get("tags") is Array:
		cell["tags"] = (rb.get("tags") as Array).duplicate(true)
	if rb.has("links") and rb.get("links") is Array:
		cell["links"] = (rb.get("links") as Array).duplicate(true)
	var ctag: String = str(rb.get("color_tag", "")).strip_edges()
	if not ctag.is_empty():
		cell["color_tag"] = ctag
	return cell


## Converts Fountain beat body text into typed Final Draft paragraph dictionaries.
static func _fountain_body_to_paragraphs(body: String) -> Array[Dictionary]:
	var paras: Array[Dictionary] = []
	if body.strip_edges().is_empty():
		return paras
	var lines: PackedStringArray = body.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var prev_blank: bool = true
	var in_dialogue: bool = false
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			in_dialogue = false
			prev_blank = true
			continue
		if ScreenplayModelCls.is_scene_heading(trimmed):
			var sh: String = (
				trimmed.substr(1).strip_edges()
				if trimmed.begins_with(".") and not trimmed.begins_with("..")
				else trimmed
			)
			paras.append({"type": "Scene Heading", "text": sh, "alignment": ""})
			in_dialogue = false
		elif ScreenplayModelCls.is_centered(trimmed):
			var inner: String = trimmed.substr(1, trimmed.length() - 2).strip_edges()
			paras.append({"type": "General", "text": inner, "alignment": "Center"})
			in_dialogue = false
		elif ScreenplayModelCls.is_transition(trimmed):
			var tr: String = (
				trimmed.substr(1).strip_edges() if trimmed.begins_with(">") else trimmed
			)
			paras.append({"type": "Transition", "text": tr, "alignment": ""})
			in_dialogue = false
		elif ScreenplayModelCls.is_character_cue(trimmed, prev_blank):
			var cue: String = trimmed.trim_prefix("@").trim_suffix("^").strip_edges()
			paras.append({"type": "Character", "text": cue, "alignment": ""})
			in_dialogue = true
		elif in_dialogue and ScreenplayModelCls.is_parenthetical(trimmed):
			paras.append({"type": "Parenthetical", "text": trimmed, "alignment": ""})
		elif in_dialogue:
			paras.append({"type": "Dialogue", "text": trimmed, "alignment": ""})
		else:
			paras.append({"type": "Action", "text": trimmed, "alignment": ""})
		prev_blank = false
	return paras


## Reconstructs clean Fountain screenplay text from parsed FDX paragraph dictionaries.
static func _paragraphs_to_fountain_body(paras: Array) -> String:
	var lines: Array[String] = []
	var prev_type: String = ""
	for p_var: Variant in paras:
		if not (p_var is Dictionary):
			continue
		var p: Dictionary = p_var
		var p_type: String = str(p.get("type", "Action"))
		var text: String = str(p.get("text", "")).strip_edges()
		var align: String = str(p.get("alignment", ""))
		if text.is_empty():
			continue
		var needs_blank: bool = not lines.is_empty() and not (
			p_type in ["Parenthetical", "Dialogue"]
			and prev_type in ["Character", "Parenthetical", "Dialogue"]
		)
		if needs_blank:
			lines.append("")
		if p_type == "Transition" and not (text.ends_with("TO:") and text == text.to_upper()):
			lines.append("> %s" % text)
		elif p_type == "General" and align == "Center":
			lines.append(">%s<" % text)
		elif p_type == "Parenthetical" and not (text.begins_with("(") and text.ends_with(")")):
			lines.append("(%s)" % text)
		else:
			lines.append(text)
		prev_type = p_type
	return "\n".join(lines).strip_edges()


## Builds `<TitlePage>` XML lines with visible title paragraphs and `KGB_TITLE_PAGE` note.
static func _build_title_page_xml(project: Dictionary) -> Array[String]:
	var tp: Dictionary = _get_title_page(project)
	var title: String = str(tp.get("title", project.get("title", "Untitled"))).strip_edges()
	var meta: Dictionary = {
		"title": title,
		"credit": str(tp.get("credit", "Written by")).strip_edges(),
		"author": str(tp.get("author", "")).strip_edges(),
		"draft_date": str(tp.get("draft_date", "")).strip_edges(),
		"source": str(tp.get("source", "")).strip_edges(),
		"notes": str(tp.get("notes", "")).strip_edges(),
		"contact": str(tp.get("contact", "")).strip_edges(),
		"copyright": str(tp.get("copyright", "")).strip_edges()
	}
	var out: Array[String] = ["\t<TitlePage>", "\t\t<Content>"]
	var note_xml: String = _make_script_note_xml(
		"KGB_TITLE_PAGE", META_TITLE_PREFIX + JSON.stringify(meta)
	)
	out.append("\t\t\t<Paragraph Alignment=\"Center\">%s<Text Style=\"Bold+AllCaps\">%s</Text></Paragraph>" % [
		note_xml, _escape_xml(title)
	])
	for pair: Array in [
		[str(meta["credit"]), "Center"],
		[str(meta["author"]), "Center"],
		[str(meta["source"]), "Center"],
		[str(meta["draft_date"]), "Left"],
		[str(meta["contact"]), "Left"],
		[str(meta["copyright"]), "Left"],
		[str(meta["notes"]), "Left"]
	]:
		var val: String = str(pair[0])
		if not val.is_empty():
			out.append("\t\t\t<Paragraph Alignment=\"%s\"><Text>%s</Text></Paragraph>" % [
				str(pair[1]), _escape_xml(val)
			])
	out.append("\t\t</Content>")
	out.append("\t</TitlePage>")
	return out


## Formats a single `<Paragraph>` XML line with optional `Number`, `Alignment`, and `<ScriptNote>`s.
static func _format_paragraph_xml(
	p_type: String,
	text: String,
	number: String,
	alignment: String,
	script_notes: Array[String]
) -> String:
	var attrs: String = "Type=\"%s\"" % _escape_xml(p_type)
	if not number.is_empty():
		attrs += " Number=\"%s\"" % _escape_xml(number)
	if not alignment.is_empty():
		attrs += " Alignment=\"%s\"" % _escape_xml(alignment)
	var notes_xml: String = "".join(script_notes)
	return "\t\t<Paragraph %s>%s<Text>%s</Text></Paragraph>" % [
		attrs, notes_xml, _escape_xml(text)
	]


## Formats an inline `<ScriptNote>` XML block.
static func _make_script_note_xml(note_name: String, content: String) -> String:
	return "<ScriptNote Name=\"%s\"><Paragraph><Text>%s</Text></Paragraph></ScriptNote>" % [
		_escape_xml(note_name), _escape_xml(content)
	]


## Escapes XML special characters for safe attribute and text serialization.
static func _escape_xml(text: String) -> String:
	return (
		text.replace("&", "&amp;")
		.replace("<", "&lt;")
		.replace(">", "&gt;")
		.replace("\"", "&quot;")
		.replace("'", "&apos;")
	)


## Unescapes standard XML entities in parsed text nodes.
static func _unescape_xml(text: String) -> String:
	if not text.contains("&"):
		return text
	return (
		text.replace("&apos;", "'")
		.replace("&quot;", "\"")
		.replace("&gt;", ">")
		.replace("&lt;", "<")
		.replace("&amp;", "&")
	)


## Reads an attribute value from `XMLParser` with a safe default.
static func _get_attr(parser: XMLParser, attr_name: String, default_val: String = "") -> String:
	if parser.has_attribute(attr_name):
		return _unescape_xml(parser.get_named_attribute_value(attr_name))
	return default_val


## Builds a chapter ID -> chapter dict lookup map.
static func _build_chapter_lookup(project: Dictionary) -> Dictionary:
	var lookup: Dictionary = {}
	var chs_var: Variant = project.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in chs_var as Array:
			if ch_var is Dictionary:
				var ch: Dictionary = ch_var
				lookup[str(ch.get("id", ""))] = ch
	return lookup


## Builds serializable chapter metadata for `KGB_CHAPTER` script notes.
static func _build_chapter_meta(
	ch_lookup: Dictionary,
	ch_id: String,
	beat: Dictionary
) -> Dictionary:
	var ch_var: Variant = ch_lookup.get(ch_id)
	var ch: Dictionary = ch_var if ch_var is Dictionary else {}
	var mat_var: Variant = ch.get("matrix")
	var mat: Dictionary = mat_var if mat_var is Dictionary else {}
	return {
		"id": ch_id,
		"chapter_num": maxi(1, int(ch.get("chapter_num", beat.get("chapter_num", 1)))),
		"title": str(beat.get("chapter_title", ch.get("title", "Chapter"))),
		"act_count": clampi(int(mat.get("act_count", 3)), 1, 5),
		"cols_per_act": clampi(int(mat.get("cols_per_act", 3)), 1, 6),
		"rows": maxi(4, int(mat.get("rows", 4)))
	}


## Builds serializable beat metadata for `KGB_BEAT` script notes.
static func _build_beat_meta(
	beat: Dictionary,
	seq_code: String,
	custom_title: String
) -> Dictionary:
	return {
		"beat_uid": str(beat.get("beat_uid", "")),
		"seq_code": seq_code,
		"custom_title": custom_title,
		"act": int(beat.get("act", 0)),
		"row": int(beat.get("row", 0)),
		"col": int(beat.get("col", 0)),
		"beat_ids": _to_int_array(beat.get("beat_ids")),
		"locked": bool(beat.get("locked", false)),
		"synopsis": str(beat.get("synopsis", "")),
		"entity_tags": beat.get("entity_tags", EntityRegistryCls.make_empty_entity_tags()),
		"tags": beat.get("tags", []),
		"links": beat.get("links", []),
		"color_tag": str(beat.get("color_tag", ""))
	}


## Resolves unified beat body text from override, `beat_scripts`, or `notes`.
static func _resolve_beat_body(
	beat: Dictionary,
	beat_scripts: Dictionary,
	skey: String,
	use_ov: bool,
	beat_override: Dictionary
) -> String:
	if use_ov and beat_override.has("body"):
		return str(beat_override.get("body", "")).strip_edges()
	var entry_var: Variant = beat_scripts.get(skey)
	var script_body: String = ""
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		script_body = str(entry.get("fountain", entry.get("text", ""))).strip_edges()
	elif entry_var != null:
		script_body = str(entry_var).strip_edges()
	var notes: String = str(beat.get("notes", "")).strip_edges()
	return script_body if not script_body.is_empty() else notes


## Starts a new chapter accumulator from metadata dict.
static func _start_chapter_from_meta(
	chapters: Array[Dictionary],
	meta: Dictionary
) -> Dictionary:
	var ch_title: String = str(meta.get("title", "")).strip_edges()
	if ch_title.is_empty():
		ch_title = "Chapter %d" % (chapters.size() + 1)
	var ch: Dictionary = {
		"id": str(meta.get("id", "")).strip_edges(),
		"chapter_num": maxi(1, int(meta.get("chapter_num", chapters.size() + 1))),
		"title": ch_title,
		"act_count": clampi(int(meta.get("act_count", 3)), 1, 5),
		"cols_per_act": clampi(int(meta.get("cols_per_act", 3)), 1, 6),
		"rows": maxi(4, int(meta.get("rows", 4))),
		"beats": []
	}
	chapters.append(ch)
	return ch


## Starts a new beat accumulator inside `chapter` from metadata dict.
static func _start_beat_from_meta(chapter: Dictionary, meta: Dictionary) -> Dictionary:
	var beat: Dictionary = {
		"beat_uid": str(meta.get("beat_uid", "")).strip_edges(),
		"seq_code": str(meta.get("seq_code", "")).strip_edges(),
		"custom_title": str(meta.get("custom_title", "")).strip_edges(),
		"act": int(meta.get("act", -1)),
		"row": int(meta.get("row", -1)),
		"col": int(meta.get("col", -1)),
		"beat_ids": _to_int_array(meta.get("beat_ids")),
		"locked": bool(meta.get("locked", false)),
		"paragraphs": []
	}
	if meta.has("synopsis"):
		beat["synopsis"] = str(meta.get("synopsis", ""))
	if meta.has("entity_tags"):
		beat["entity_tags"] = meta.get("entity_tags")
	if meta.has("tags"):
		beat["tags"] = meta.get("tags")
	if meta.has("links"):
		beat["links"] = meta.get("links")
	if meta.has("color_tag"):
		beat["color_tag"] = str(meta.get("color_tag", ""))
	(chapter["beats"] as Array).append(beat)
	return beat


## Extracts numeric suffix from `b_<n>` beat UIDs to keep `beat_uid_seq` monotonic.
static func _extract_uid_num(beat_uid: String) -> int:
	if beat_uid.begins_with("b_"):
		var rest: String = beat_uid.substr(2)
		if rest.is_valid_int():
			return rest.to_int()
	return 0


## Extracts `script.title_page` dictionary safely.
static func _get_title_page(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var tp_var: Variant = (scr_var as Dictionary).get("title_page")
		if tp_var is Dictionary:
			return tp_var
	return {}


## Extracts `script.beat_scripts` dictionary safely.
static func _get_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var bs_var: Variant = (scr_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}


## Converts a Variant array into a typed `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		for item: Variant in value as Array:
			var bid: int = int(item)
			if bid > 0:
				out.append(bid)
	return out
