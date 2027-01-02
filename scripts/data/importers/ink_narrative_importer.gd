## Ink (.ink) narrative importer supporting KGB metadata tags and standard Ink scripts.
class_name InkNarrativeImporter
extends RefCounted

const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")


## Parses `.ink` text into a canonical `NarrativeExportModel` result dictionary.
static func parse_text(text: String, fallback_title: String = "Imported Ink Project") -> Dictionary:
	var clean_text: String = text.replace("\r\n", "\n").replace("\r", "\n")
	if clean_text.strip_edges().is_empty():
		return _err("Empty Ink file", "narrative_empty_file")
	var model: Dictionary = NarrativeImportModelCls.make_empty_model(fallback_title)
	var bible: Dictionary = model["bible"]
	var chapter_treatments: Dictionary = {}
	var warnings: Array[String] = []
	var preserved_count: Array[int] = [0]
	var knots: Array[Dictionary] = []
	var cur_knot: Dictionary = {}
	var pending_choice: Dictionary = {}
	var in_block_comment: bool = false
	var lines: PackedStringArray = clean_text.split("\n")
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if in_block_comment:
			if trimmed.contains("*/"):
				in_block_comment = false
			continue
		if trimmed.begins_with("/*"):
			if not trimmed.contains("*/"):
				in_block_comment = true
			continue
		if trimmed.is_empty():
			continue
		if trimmed.begins_with("//"):
			_handle_comment_line(trimmed.substr(2).strip_edges(), model, bible, chapter_treatments, cur_knot)
			continue
		var knot_name: String = _parse_knot_header(trimmed)
		if not knot_name.is_empty():
			pending_choice = {}
			if knot_name.begins_with("function "):
				preserved_count[0] += 1
				if not cur_knot.is_empty():
					(cur_knot["blocks"] as Array).append({"type": "note", "text": "[[Ink: %s]]" % trimmed})
				continue
			cur_knot = _make_knot_acc(knot_name, knots.size())
			knots.append(cur_knot)
			continue
		if _is_ink_logic_directive(trimmed):
			preserved_count[0] += 1
			if not cur_knot.is_empty():
				(cur_knot["blocks"] as Array).append({"type": "note", "text": "[[Ink: %s]]" % trimmed})
			continue
		if cur_knot.is_empty():
			if trimmed.begins_with("->"):
				continue
			cur_knot = _make_knot_acc("start", 0)
			knots.append(cur_knot)
		if trimmed.begins_with("#"):
			_parse_ink_tag_line(trimmed.substr(1).strip_edges(), cur_knot)
			continue
		if _try_parse_choice_line(trimmed, cur_knot, pending_choice):
			continue
		if _try_parse_divert_line(trimmed, cur_knot, pending_choice):
			continue
		pending_choice = {}
		_append_ink_prose_line(trimmed, cur_knot, preserved_count)
	if knots.is_empty():
		return _err("No knots or beats found in Ink file", "no_beats_in_import")
	_finalize_ink_model(model, knots, chapter_treatments)
	if preserved_count[0] > 0:
		warnings.append("Preserved %d Ink scripting line(s) as Fountain notes." % preserved_count[0])
	return {
		"ok": true,
		"error": "",
		"error_code": "",
		"format": "ink",
		"model": model,
		"warnings": warnings,
		"preserved_lines_count": preserved_count[0]
	}


static func _make_knot_acc(knot_name: String, idx: int) -> Dictionary:
	return {
		"index": idx,
		"node_id": knot_name,
		"beat_uid": "",
		"seq_code": "",
		"chapter_id": "",
		"chapter_title": "",
		"custom_title": "",
		"heading_comment": "",
		"beat_ids": [] as Array[int],
		"tags": [] as Array[String],
		"typed_entity_pairs": [] as Array[String],
		"entity_slugs": [] as Array[String],
		"craft_lens_id": "none",
		"propp_formula": "",
		"backtracking_mods": [] as Array[String],
		"framework_meta": {},
		"blocks": [] as Array[Dictionary],
		"raw_links": [] as Array[Dictionary]
	}


static func _handle_comment_line(
	body: String,
	model: Dictionary,
	bible: Dictionary,
	chapter_treatments: Dictionary,
	cur_knot: Dictionary
) -> void:
	if body.is_empty():
		return
	if body.begins_with("Exported from KGB Agent — "):
		var title: String = body.substr("Exported from KGB Agent — ".length()).strip_edges()
		if not title.is_empty():
			var proj: Dictionary = model["project"]
			proj["title"] = title
			var tp: Dictionary = proj["title_page"]
			tp["title"] = title
		return
	if NarrativeImportModelCls.parse_kgb_comment_metadata(body, bible, chapter_treatments):
		return
	if body == "Game Bible Entities:" or body.begins_with("- ["):
		return
	if body == "(Empty beat)" or body == "(No spoken/action lines)" or body == "No beats in export scope.":
		return
	if not cur_knot.is_empty():
		if body.begins_with("SEQ.") and str(cur_knot.get("heading_comment", "")).is_empty():
			cur_knot["heading_comment"] = body
			return
		(cur_knot["blocks"] as Array).append({"type": "note", "text": body})


static func _parse_knot_header(trimmed: String) -> String:
	if trimmed.begins_with("==="):
		var inner: String = trimmed.trim_prefix("===").trim_suffix("===").strip_edges()
		return inner
	if trimmed.begins_with("==") and not trimmed.begins_with("==="):
		var inner2: String = trimmed.trim_prefix("==").trim_suffix("==").strip_edges()
		return inner2
	if trimmed.begins_with("= ") and trimmed.length() > 2:
		return trimmed.substr(2).strip_edges()
	return ""


static func _is_ink_logic_directive(trimmed: String) -> bool:
	return (
		trimmed.begins_with("VAR ")
		or trimmed.begins_with("CONST ")
		or trimmed.begins_with("LIST ")
		or trimmed.begins_with("EXTERNAL ")
		or trimmed.begins_with("INCLUDE ")
		or trimmed.begins_with("~ ")
		or trimmed == "~"
	)


static func _parse_ink_tag_line(tag_str: String, knot: Dictionary) -> void:
	if tag_str.is_empty():
		return
	var colon: int = tag_str.find(":")
	if colon <= 0:
		(knot["tags"] as Array).append(tag_str)
		return
	var key: String = tag_str.substr(0, colon).strip_edges().to_lower()
	var val: String = tag_str.substr(colon + 1).strip_edges()
	match key:
		"seq":
			knot["seq_code"] = val
		"seq_label":
			pass
		"beat_uid":
			knot["beat_uid"] = val
		"chapter":
			knot["chapter_id"] = val
		"chapter_title":
			knot["chapter_title"] = val
		"beat":
			var c2: int = val.find(":")
			var id_str: String = val.substr(0, c2) if c2 > 0 else val
			if id_str.is_valid_int():
				var bid: int = int(id_str)
				if bid >= 1 and bid <= 55 and not (knot["beat_ids"] as Array).has(bid):
					(knot["beat_ids"] as Array).append(bid)
		"tag":
			if not val.is_empty() and not (knot["tags"] as Array).has(val):
				(knot["tags"] as Array).append(val)
		"craft_lens":
			knot["craft_lens_id"] = val
		"propp_formula":
			knot["propp_formula"] = val
		"backtracking_mod":
			if not val.is_empty() and not (knot["backtracking_mods"] as Array).has(val):
				(knot["backtracking_mods"] as Array).append(val)
		"entity":
			if not val.is_empty() and not (knot["entity_slugs"] as Array).has(val):
				(knot["entity_slugs"] as Array).append(val)
		"character", "location", "item", "enemy":
			if not val.is_empty():
				(knot["typed_entity_pairs"] as Array).append("%s:%s" % [key, val])
		"scene":
			if not val.is_empty():
				(knot["blocks"] as Array).append({"type": "scene_heading", "text": val})
		"framework":
			(knot["framework_meta"] as Dictionary)["framework_id"] = val
		"framework_stage":
			(knot["framework_meta"] as Dictionary)["stage_id"] = val
		"propp_symbol":
			(knot["framework_meta"] as Dictionary)["propp_symbol"] = val
		"propp_subtype":
			(knot["framework_meta"] as Dictionary)["propp_subtype"] = val
		"propp_move":
			(knot["framework_meta"] as Dictionary)["move_label"] = val
		"propp_move_index":
			(knot["framework_meta"] as Dictionary)["move_index"] = int(val)
		"propp_repeat":
			(knot["framework_meta"] as Dictionary)["repeat"] = int(val)
		_:
			if not (knot["tags"] as Array).has(tag_str):
				(knot["tags"] as Array).append(tag_str)


static func _try_parse_choice_line(
	trimmed: String,
	knot: Dictionary,
	pending_choice: Dictionary
) -> bool:
	if not (trimmed.begins_with("*") or trimmed.begins_with("+")):
		return false
	var rest: String = trimmed.substr(1).strip_edges()
	while rest.begins_with("*") or rest.begins_with("+"):
		rest = rest.substr(1).strip_edges()
	var condition: String = ""
	if rest.begins_with("{"):
		var close_c: int = rest.find("}")
		if close_c > 1:
			condition = rest.substr(1, close_c - 1).strip_edges()
			rest = rest.substr(close_c + 1).strip_edges()
	var target: String = ""
	var arrow_idx: int = rest.find("->")
	var label_part: String = rest
	if arrow_idx >= 0:
		label_part = rest.substr(0, arrow_idx).strip_edges()
		target = rest.substr(arrow_idx + 2).strip_edges()
		var sp: int = target.find(" ")
		if sp > 0:
			target = target.substr(0, sp).strip_edges()
	if label_part.begins_with("[") and label_part.ends_with("]") and label_part.length() >= 2:
		label_part = label_part.substr(1, label_part.length() - 2).strip_edges()
	else:
		label_part = label_part.replace("[", "").replace("]", "").strip_edges()
	label_part = _unescape_ink_text(label_part)
	if not target.is_empty():
		pending_choice.clear()
		if target != "END" and target != "DONE":
			(knot["raw_links"] as Array).append({
				"target": target,
				"label": label_part,
				"condition": condition,
				"is_choice": true
			})
	else:
		pending_choice["label"] = label_part
		pending_choice["condition"] = condition
	return true


static func _try_parse_divert_line(
	trimmed: String,
	knot: Dictionary,
	pending_choice: Dictionary
) -> bool:
	if not trimmed.begins_with("->"):
		return false
	var target: String = trimmed.substr(2).strip_edges()
	var sp: int = target.find(" ")
	if sp > 0:
		target = target.substr(0, sp).strip_edges()
	if target.is_empty() or target == "END" or target == "DONE":
		pending_choice.clear()
		return true
	var label: String = str(pending_choice.get("label", ""))
	var condition: String = str(pending_choice.get("condition", ""))
	var is_choice: bool = not pending_choice.is_empty()
	pending_choice.clear()
	(knot["raw_links"] as Array).append({
		"target": target,
		"label": label,
		"condition": condition,
		"is_choice": is_choice
	})
	return true


static func _append_ink_prose_line(
	trimmed: String,
	knot: Dictionary,
	preserved_count: Array[int]
) -> void:
	if trimmed.begins_with("{") and trimmed.ends_with("}") and trimmed.contains(":"):
		preserved_count[0] += 1
		(knot["blocks"] as Array).append({"type": "note", "text": "[[Ink: %s]]" % trimmed})
		return
	var line_no_tags: String = _strip_inline_ink_tags(trimmed, knot)
	var unescaped: String = _unescape_ink_text(line_no_tags).strip_edges()
	if unescaped.is_empty():
		return
	var dlg: Dictionary = NarrativeImportModelCls.try_parse_dialogue_line(unescaped)
	if not dlg.is_empty():
		var spk: String = str(dlg["character"])
		(knot["blocks"] as Array).append({"type": "character", "text": spk})
		(knot["blocks"] as Array).append({
			"type": "dialogue",
			"character": spk,
			"text": str(dlg["text"])
		})
	else:
		(knot["blocks"] as Array).append({"type": "action", "text": unescaped})


static func _strip_inline_ink_tags(line: String, knot: Dictionary) -> String:
	var out: String = ""
	var i: int = 0
	while i < line.length():
		var ch: String = line.substr(i, 1)
		if ch == "\\" and i + 1 < line.length():
			out += line.substr(i, 2)
			i += 2
			continue
		if ch == "#":
			var tag_tail: String = line.substr(i + 1).strip_edges()
			for t_part: String in tag_tail.split("#", false):
				_parse_ink_tag_line(t_part.strip_edges(), knot)
			break
		out += ch
		i += 1
	return out.strip_edges()


static func _unescape_ink_text(text: String) -> String:
	var s: String = text
	s = s.replace("\\/\\/", "//").replace("\\/*", "/*")
	s = s.replace("-\\>", "->").replace("<\\>", "<>")
	s = s.replace("\\{", "{").replace("\\}", "}").replace("\\|", "|").replace("\\#", "#")
	if s.begins_with("\\*") or s.begins_with("\\+") or s.begins_with("\\-") or s.begins_with("\\~"):
		s = s.substr(1)
	s = s.replace("\\\\", "\\")
	return s


static func _finalize_ink_model(
	model: Dictionary,
	knots: Array[Dictionary],
	chapter_treatments: Dictionary
) -> void:
	var bible: Dictionary = model["bible"]
	var entities: Array = bible["entities"]
	var chapters_by_id: Dictionary = {}
	var chapters_out: Array[Dictionary] = []
	var beats_out: Array[Dictionary] = []
	for idx: int in range(knots.size()):
		var k: Dictionary = knots[idx]
		var ch_id: String = str(k.get("chapter_id", "")).strip_edges()
		if ch_id.is_empty():
			ch_id = "ch_1"
		var ch_title: String = str(k.get("chapter_title", "")).strip_edges()
		if not chapters_by_id.has(ch_id):
			var ch_num: int = chapters_out.size() + 1
			var ch_entry: Dictionary = {
				"id": ch_id,
				"chapter_num": ch_num,
				"title": ch_title if not ch_title.is_empty() else "Chapter %d" % ch_num,
				"mission": "",
				"framework_id": "none",
				"subtype": "",
				"craft_lens_id": str(k.get("craft_lens_id", "none")),
				"story_text": str(chapter_treatments.get(ch_id, "")),
				"backtracking_mods": k.get("backtracking_mods", []),
				"propp": {"formula_string": str(k.get("propp_formula", "")), "moves": [], "tokens": []},
				"beat_uids": []
			}
			chapters_by_id[ch_id] = ch_entry
			chapters_out.append(ch_entry)
		var ch_dict: Dictionary = chapters_by_id[ch_id]
		var uid: String = str(k.get("beat_uid", "")).strip_edges()
		if uid.is_empty():
			uid = "b_%d" % (idx + 1)
		var node_id: String = str(k.get("node_id", "beat_%s" % uid))
		var custom_title: String = _derive_title_from_knot(k, node_id)
		var blocks: Array = k["blocks"]
		var script_text: String = NarrativeImportModelCls.blocks_to_fountain(blocks)
		var entity_tags: Dictionary = NarrativeImportModelCls.resolve_entity_tags_from_slugs(
			k["typed_entity_pairs"], k["entity_slugs"], entities
		)
		var next_node_id: String = str(knots[idx + 1].get("node_id", "")) if idx + 1 < knots.size() else ""
		var links: Array[Dictionary] = _resolve_knot_links(k["raw_links"], next_node_id)
		var beat_entry: Dictionary = {
			"index": idx,
			"node_id": node_id,
			"beat_uid": uid,
			"seq_code": str(k.get("seq_code", "")).strip_edges(),
			"chapter_id": ch_id,
			"chapter_num": int(ch_dict.get("chapter_num", 1)),
			"chapter_title": str(ch_dict.get("title", "Chapter 1")),
			"custom_title": custom_title,
			"title": custom_title,
			"beat_ids": k["beat_ids"],
			"tags": k["tags"],
			"synopsis": "",
			"notes": "",
			"entity_tags": entity_tags,
			"script_text": script_text,
			"blocks": blocks,
			"links": links
		}
		var fm: Dictionary = k["framework_meta"]
		if not fm.is_empty():
			beat_entry["framework_meta"] = fm
		beats_out.append(beat_entry)
		(ch_dict["beat_uids"] as Array).append(uid)
	model["chapters"] = chapters_out
	model["beats"] = beats_out


static func _derive_title_from_knot(k: Dictionary, node_id: String) -> String:
	var hc: String = str(k.get("heading_comment", "")).strip_edges()
	if not hc.is_empty():
		var dash: int = hc.find("—")
		if dash > 0:
			var after: String = hc.substr(dash + 1).strip_edges()
			if not after.is_empty():
				return after
	return node_id.replace("_", " ").capitalize()


static func _resolve_knot_links(raw_links: Array, next_node_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lk_var: Variant in raw_links:
		if not (lk_var is Dictionary):
			continue
		var lk: Dictionary = lk_var
		var target: String = str(lk.get("target", "")).strip_edges()
		var label: String = str(lk.get("label", "")).strip_edges()
		var cond: String = str(lk.get("condition", "")).strip_edges()
		var is_choice: bool = bool(lk.get("is_choice", false))
		var is_implicit: bool = (
			raw_links.size() == 1
			and not is_choice
			and label.is_empty()
			and cond.is_empty()
			and not next_node_id.is_empty()
			and target == next_node_id
		)
		out.append({
			"target_node_id": target,
			"target_beat_uid": "",
			"label": label,
			"condition": cond,
			"is_implicit": is_implicit
		})
	return out


static func _err(msg: String, code: String) -> Dictionary:
	return {
		"ok": false,
		"error": msg,
		"error_code": code,
		"format": "ink",
		"model": {},
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}
