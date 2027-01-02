## Twine / Twee 3 (.twee) narrative importer supporting KGB metadata passages and standard Twee 3.
class_name TweeNarrativeImporter
extends RefCounted

const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

const SKIP_SPECIAL_PASSAGES: Array[String] = [
	"storystylesheet", "storyscript", "storyinit", "storyinterface", "storyauthor",
	"storysubtitle", "storybanner", "storycaption", "storymenu", "kgbinit"
]


## Parses `.twee` text into a canonical `NarrativeExportModel` result dictionary.
static func parse_text(text: String, fallback_title: String = "Imported Twine Project") -> Dictionary:
	var clean_text: String = text.replace("\r\n", "\n").replace("\r", "\n")
	if clean_text.strip_edges().is_empty():
		return _err("Empty Twee file", "narrative_empty_file")
	var passages: Array[Dictionary] = _split_twee_passages(clean_text)
	if passages.is_empty():
		return _err("No Twee 3 passages found", "no_beats_in_import")
	var model: Dictionary = NarrativeImportModelCls.make_empty_model(fallback_title)
	var warnings: Array[String] = []
	var preserved_count: Array[int] = [0]
	var beat_passages: Array[Dictionary] = []
	var kgb_chapters: Array[Dictionary] = []
	var start_passage: String = ""
	for p: Dictionary in passages:
		var pname: String = str(p["name"]).strip_edges()
		var low_name: String = pname.to_lower()
		var body: String = "\n".join(p["lines"] as PackedStringArray).strip_edges()
		if low_name == "storytitle":
			if not body.is_empty():
				var proj: Dictionary = model["project"]
				proj["title"] = body.split("\n")[0].strip_edges()
				(proj["title_page"] as Dictionary)["title"] = proj["title"]
			continue
		if low_name == "storydata":
			var sd_var: Variant = JSON.parse_string(body)
			if sd_var is Dictionary:
				start_passage = str((sd_var as Dictionary).get("start", "")).strip_edges()
			continue
		if low_name == "kgbmetadata":
			_apply_kgb_metadata_passage(body, model, kgb_chapters)
			continue
		if low_name == "gamebibleentities":
			_apply_bible_entities_passage(body, model)
			continue
		if SKIP_SPECIAL_PASSAGES.has(low_name):
			continue
		var ptags: Array[String] = p["tags"]
		if ptags.has("nonplayable") or ptags.has("kgb_bible") or ptags.has("stylesheet") or ptags.has("script") or ptags.has("startup"):
			continue
		beat_passages.append(p)
	if beat_passages.is_empty():
		return _err("No playable passages found in Twee file", "no_beats_in_import")
	if not start_passage.is_empty():
		_move_start_passage_first(beat_passages, start_passage)
	_finalize_twee_model(model, beat_passages, kgb_chapters, preserved_count)
	if preserved_count[0] > 0:
		warnings.append("Preserved %d Twine macro line(s) as Fountain notes." % preserved_count[0])
	return {
		"ok": true,
		"error": "",
		"error_code": "",
		"format": "twee",
		"model": model,
		"warnings": warnings,
		"preserved_lines_count": preserved_count[0]
	}


static func _split_twee_passages(clean_text: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cur: Dictionary = {}
	for raw_line: String in clean_text.split("\n"):
		if raw_line.begins_with("::"):
			if not cur.is_empty():
				out.append(cur)
			cur = _parse_passage_header(raw_line.substr(2).strip_edges())
			continue
		if not cur.is_empty():
			var lines_arr: PackedStringArray = cur["lines"]
			lines_arr.append(raw_line)
			cur["lines"] = lines_arr
	if not cur.is_empty():
		out.append(cur)
	return out


static func _parse_passage_header(header: String) -> Dictionary:
	var rest: String = header.strip_edges()
	var meta: Dictionary = {}
	var brace_idx: int = _find_header_json_start(rest)
	if brace_idx >= 0:
		var json_part: String = rest.substr(brace_idx).strip_edges()
		var parsed_meta: Variant = JSON.parse_string(json_part)
		if parsed_meta is Dictionary:
			meta = parsed_meta
			rest = rest.substr(0, brace_idx).strip_edges()
	var tags: Array[String] = []
	var open_b: int = rest.find("[")
	var close_b: int = rest.rfind("]")
	if open_b >= 0 and close_b > open_b:
		var tag_str: String = rest.substr(open_b + 1, close_b - open_b - 1).strip_edges()
		for tok: String in tag_str.split(" ", false):
			var ct: String = tok.strip_edges()
			if not ct.is_empty():
				tags.append(ct)
		rest = rest.substr(0, open_b).strip_edges()
	return {
		"name": rest.replace("\\[", "[").replace("\\]", "]").replace("\\{", "{").replace("\\}", "}"),
		"tags": tags,
		"meta": meta,
		"lines": PackedStringArray()
	}


static func _find_header_json_start(s: String) -> int:
	if not s.ends_with("}"):
		return -1
	var depth: int = 0
	var in_str: bool = false
	var escaped: bool = false
	for i: int in range(s.length() - 1, -1, -1):
		var ch: String = s.substr(i, 1)
		if escaped:
			escaped = false
			continue
		if ch == "\\" and in_str:
			escaped = true
			continue
		if ch == "\"":
			in_str = not in_str
			continue
		if in_str:
			continue
		if ch == "}":
			depth += 1
		elif ch == "{":
			depth -= 1
			if depth == 0:
				return i
	return -1


static func _apply_kgb_metadata_passage(
	body: String,
	model: Dictionary,
	kgb_chapters: Array[Dictionary]
) -> void:
	var parsed: Variant = JSON.parse_string(body)
	if not (parsed is Dictionary):
		return
	var src: Dictionary = parsed
	var bible_var: Variant = src.get("bible")
	if bible_var is Dictionary:
		model["bible"] = (bible_var as Dictionary).duplicate(true)
	var chs_var: Variant = src.get("chapters")
	if chs_var is Array:
		for ch_var: Variant in (chs_var as Array):
			if ch_var is Dictionary:
				kgb_chapters.append((ch_var as Dictionary).duplicate(true))


static func _apply_bible_entities_passage(body: String, model: Dictionary) -> void:
	var parsed: Variant = JSON.parse_string(body)
	if not (parsed is Dictionary):
		return
	var ents_var: Variant = (parsed as Dictionary).get("entities")
	if not (ents_var is Array) or (ents_var as Array).is_empty():
		return
	var bible: Dictionary = model["bible"]
	var existing_var: Variant = bible.get("entities")
	if existing_var is Array and not (existing_var as Array).is_empty():
		return
	bible["entities"] = (ents_var as Array).duplicate(true)


static func _move_start_passage_first(passages: Array[Dictionary], start_name: String) -> void:
	for i: int in range(passages.size()):
		if str(passages[i].get("name", "")) == start_name:
			if i > 0:
				var p: Dictionary = passages[i]
				passages.remove_at(i)
				passages.insert(0, p)
			return


static func _finalize_twee_model(
	model: Dictionary,
	passages: Array[Dictionary],
	kgb_chapters: Array[Dictionary],
	preserved_count: Array[int]
) -> void:
	var chapters_by_id: Dictionary = {}
	var chapters_out: Array[Dictionary] = []
	for ch: Dictionary in kgb_chapters:
		var cid: String = str(ch.get("id", "")).strip_edges()
		if not cid.is_empty() and not chapters_by_id.has(cid):
			ch["beat_uids"] = []
			chapters_by_id[cid] = ch
			chapters_out.append(ch)
	var beats_out: Array[Dictionary] = []
	for idx: int in range(passages.size()):
		var p: Dictionary = passages[idx]
		var pname: String = str(p["name"]).strip_edges()
		var meta: Dictionary = p["meta"]
		var ptags: Array[String] = p["tags"]
		var ch_id: String = str(meta.get("chapter_id", "")).strip_edges()
		if ch_id.is_empty():
			ch_id = "ch_1"
		var ch_title: String = str(meta.get("chapter_title", "")).strip_edges()
		if not chapters_by_id.has(ch_id):
			var ch_num: int = chapters_out.size() + 1
			var ch_entry: Dictionary = {
				"id": ch_id,
				"chapter_num": ch_num,
				"title": ch_title if not ch_title.is_empty() else "Chapter %d" % ch_num,
				"mission": "",
				"framework_id": "none",
				"subtype": "",
				"craft_lens_id": str(meta.get("craft_lens_id", "none")),
				"story_text": "",
				"backtracking_mods": meta.get("backtracking_mods", []),
				"propp": {"formula_string": str(meta.get("propp_formula", "")), "moves": [], "tokens": []},
				"beat_uids": []
			}
			chapters_by_id[ch_id] = ch_entry
			chapters_out.append(ch_entry)
		var ch_dict: Dictionary = chapters_by_id[ch_id]
		var uid: String = str(meta.get("beat_uid", "")).strip_edges()
		if uid.is_empty():
			uid = "b_%d" % (idx + 1)
		var parsed_body: Dictionary = _parse_twee_body(p["lines"] as PackedStringArray, preserved_count)
		var blocks: Array[Dictionary] = parsed_body["blocks"]
		var raw_links: Array[Dictionary] = parsed_body["links"]
		var heading_title: String = str(parsed_body.get("heading_title", "")).strip_edges()
		var custom_title: String = heading_title if not heading_title.is_empty() else pname
		var next_name: String = str(passages[idx + 1].get("name", "")) if idx + 1 < passages.size() else ""
		var links: Array[Dictionary] = _resolve_twee_links(raw_links, next_name)
		var custom_tags: Array[String] = _extract_custom_twee_tags(ptags)
		var beat_ids: Array[int] = []
		var bids_var: Variant = meta.get("beat_ids")
		if bids_var is Array:
			for bv: Variant in (bids_var as Array):
				var bid: int = int(bv)
				if bid >= 1 and bid <= 55 and not beat_ids.has(bid):
					beat_ids.append(bid)
		var beat_entry: Dictionary = {
			"index": idx,
			"node_id": pname,
			"beat_uid": uid,
			"seq_code": str(meta.get("seq_code", "")).strip_edges(),
			"chapter_id": ch_id,
			"chapter_num": int(ch_dict.get("chapter_num", 1)),
			"chapter_title": str(ch_dict.get("title", "Chapter 1")),
			"custom_title": custom_title,
			"title": custom_title,
			"beat_ids": beat_ids,
			"tags": custom_tags,
			"synopsis": str(meta.get("synopsis", "")).strip_edges(),
			"notes": "",
			"entity_tags": EntityRegistryCls.normalize_entity_tags(meta.get("entity_tags")),
			"script_text": NarrativeImportModelCls.blocks_to_fountain(blocks),
			"blocks": blocks,
			"links": links
		}
		var fm_var: Variant = meta.get("framework_meta")
		if fm_var is Dictionary and not (fm_var as Dictionary).is_empty():
			beat_entry["framework_meta"] = (fm_var as Dictionary).duplicate(true)
		beats_out.append(beat_entry)
		(ch_dict["beat_uids"] as Array).append(uid)
	model["chapters"] = chapters_out
	model["beats"] = beats_out


static func _parse_twee_body(lines: PackedStringArray, preserved_count: Array[int]) -> Dictionary:
	var blocks: Array[Dictionary] = []
	var links: Array[Dictionary] = []
	var heading_title: String = ""
	var saw_content: bool = false
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			continue
		if not saw_content and trimmed.begins_with("SEQ."):
			var dash: int = trimmed.find("—")
			if dash > 0:
				heading_title = trimmed.substr(dash + 1).strip_edges()
			saw_content = true
			continue
		saw_content = true
		if trimmed.begins_with("<!--") and trimmed.ends_with("-->") and trimmed.length() >= 7:
			var note_txt: String = _unescape_twee_text(trimmed.substr(4, trimmed.length() - 7).strip_edges())
			if not note_txt.is_empty():
				blocks.append({"type": "note", "text": note_txt})
			continue
		if _try_parse_conditional_twee_link(trimmed, links):
			continue
		if _try_parse_twee_links_in_line(trimmed, links):
			continue
		if _is_twine_macro_line(trimmed):
			preserved_count[0] += 1
			blocks.append({"type": "note", "text": "[[Twine: %s]]" % trimmed})
			continue
		var unescaped: String = _unescape_twee_text(trimmed)
		var dlg: Dictionary = NarrativeImportModelCls.try_parse_dialogue_line(unescaped)
		if not dlg.is_empty():
			var spk: String = str(dlg["character"])
			blocks.append({"type": "character", "text": spk})
			blocks.append({"type": "dialogue", "character": spk, "text": str(dlg["text"])})
		else:
			blocks.append({"type": "action", "text": unescaped})
	return {"blocks": blocks, "links": links, "heading_title": heading_title}


static func _try_parse_conditional_twee_link(trimmed: String, links: Array[Dictionary]) -> bool:
	if trimmed.begins_with("(if:") and trimmed.contains("[[") and trimmed.contains("]]"):
		var close_p: int = trimmed.find(")")
		if close_p > 4:
			var cond: String = trimmed.substr(4, close_p - 4).strip_edges()
			return _extract_bracket_links(trimmed.substr(close_p + 1), cond, links)
	if trimmed.begins_with("<<if ") and trimmed.contains("[[") and trimmed.contains("]]"):
		var close_g: int = trimmed.find(">>")
		if close_g > 5:
			var cond2: String = trimmed.substr(5, close_g - 5).strip_edges()
			return _extract_bracket_links(trimmed.substr(close_g + 2), cond2, links)
	return false


static func _try_parse_twee_links_in_line(trimmed: String, links: Array[Dictionary]) -> bool:
	if not (trimmed.begins_with("[[") and trimmed.ends_with("]]")):
		return false
	return _extract_bracket_links(trimmed, "", links)


static func _extract_bracket_links(
	text: String,
	condition: String,
	links: Array[Dictionary]
) -> bool:
	var found: bool = false
	var pos: int = 0
	while true:
		var open_i: int = text.find("[[", pos)
		if open_i < 0:
			break
		var close_i: int = text.find("]]", open_i + 2)
		if close_i < 0:
			break
		var inner: String = text.substr(open_i + 2, close_i - open_i - 2).strip_edges()
		pos = close_i + 2
		if inner.is_empty():
			continue
		var label: String = ""
		var target: String = inner
		if inner.contains("->"):
			var idx: int = inner.find("->")
			label = inner.substr(0, idx).strip_edges()
			target = inner.substr(idx + 2).strip_edges()
		elif inner.contains("<-"):
			var idx2: int = inner.find("<-")
			target = inner.substr(0, idx2).strip_edges()
			label = inner.substr(idx2 + 2).strip_edges()
		elif inner.contains("|"):
			var idx3: int = inner.find("|")
			label = inner.substr(0, idx3).strip_edges()
			target = inner.substr(idx3 + 1).strip_edges()
		if not target.is_empty():
			links.append({"target": target, "label": label, "condition": condition})
			found = true
	return found


static func _is_twine_macro_line(trimmed: String) -> bool:
	if trimmed.begins_with("<<") and trimmed.contains(">>"):
		return true
	if trimmed.begins_with("(") and trimmed.contains(":"):
		return true
	return false


static func _unescape_twee_text(text: String) -> String:
	var s: String = text
	if s.begins_with("\\::"):
		s = s.substr(1)
	return s.replace("&#91;&#91;", "[[").replace("&#93;&#93;", "]]")


static func _resolve_twee_links(raw_links: Array[Dictionary], next_name: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lk: Dictionary in raw_links:
		var target: String = str(lk.get("target", "")).strip_edges()
		var label: String = str(lk.get("label", "")).strip_edges()
		var cond: String = str(lk.get("condition", "")).strip_edges()
		var is_implicit: bool = (
			raw_links.size() == 1
			and (label.is_empty() or label == "Next")
			and cond.is_empty()
			and not next_name.is_empty()
			and target == next_name
		)
		out.append({
			"target_node_id": target,
			"target_beat_uid": "",
			"label": "" if is_implicit else label,
			"condition": cond,
			"is_implicit": is_implicit
		})
	return out


static func _extract_custom_twee_tags(ptags: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for t: String in ptags:
		if (
			t.begins_with("seq_") or t.begins_with("beat_uid_") or t.begins_with("chapter_")
			or t.begins_with("beat_") or t.begins_with("lens_") or t.begins_with("entity_")
			or t.begins_with("framework_") or t.begins_with("stage_") or t.begins_with("propp_")
			or t.begins_with("move_") or _is_typed_entity_tag(t)
		):
			continue
		if not out.has(t):
			out.append(t)
	return out


static func _is_typed_entity_tag(tok: String) -> bool:
	for etype: String in EntityRegistryCls.ENTITY_TYPES:
		if tok.begins_with("%s_" % etype):
			return true
	return false


static func _err(msg: String, code: String) -> Dictionary:
	return {
		"ok": false,
		"error": msg,
		"error_code": code,
		"format": "twee",
		"model": {},
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}
