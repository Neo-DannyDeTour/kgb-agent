## Yarn Spinner (.yarn) narrative importer supporting KGB metadata headers and standard Yarn v2.
class_name YarnNarrativeImporter
extends RefCounted

const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")


## Parses `.yarn` text into a canonical `NarrativeExportModel` result dictionary.
static func parse_text(text: String, fallback_title: String = "Imported Yarn Project") -> Dictionary:
	var clean_text: String = text.replace("\r\n", "\n").replace("\r", "\n")
	if clean_text.strip_edges().is_empty():
		return _err("Empty Yarn file", "narrative_empty_file")
	var model: Dictionary = NarrativeImportModelCls.make_empty_model(fallback_title)
	var bible: Dictionary = model["bible"]
	var chapter_treatments: Dictionary = {}
	var warnings: Array[String] = []
	var preserved_count: Array[int] = [0]
	var nodes: Array[Dictionary] = []
	var state: String = "outside"
	var cur_node: Dictionary = {}
	var pending_option: Dictionary = {}
	var active_conditions: Array[String] = []
	for raw_line: String in clean_text.split("\n"):
		var trimmed: String = raw_line.strip_edges()
		if state == "outside":
			if trimmed.is_empty():
				continue
			if trimmed.begins_with("//"):
				NarrativeImportModelCls.parse_kgb_comment_metadata(
					trimmed.substr(2).strip_edges(), bible, chapter_treatments
				)
				continue
			if trimmed.contains(":"):
				cur_node = _make_node_acc(nodes.size())
				_parse_yarn_header_line(trimmed, cur_node)
				state = "header"
			continue
		if state == "header":
			if trimmed == "---":
				state = "body"
				pending_option = {}
				active_conditions.clear()
				continue
			if trimmed.is_empty() or trimmed.begins_with("//"):
				continue
			_parse_yarn_header_line(trimmed, cur_node)
			continue
		if state == "body":
			if trimmed == "===":
				nodes.append(cur_node)
				cur_node = {}
				pending_option = {}
				active_conditions.clear()
				state = "outside"
				continue
			if trimmed.is_empty():
				continue
			_parse_yarn_body_line(
				raw_line, trimmed, cur_node, pending_option, active_conditions, preserved_count
			)
	if not cur_node.is_empty() and state == "body":
		nodes.append(cur_node)
	if nodes.is_empty():
		return _err("No Yarn nodes found in file", "no_beats_in_import")
	_finalize_yarn_model(model, nodes, chapter_treatments)
	if preserved_count[0] > 0:
		warnings.append("Preserved %d Yarn command/logic line(s) as Fountain notes." % preserved_count[0])
	return {
		"ok": true,
		"error": "",
		"error_code": "",
		"format": "yarn",
		"model": model,
		"warnings": warnings,
		"preserved_lines_count": preserved_count[0]
	}


static func _make_node_acc(idx: int) -> Dictionary:
	return {
		"index": idx,
		"node_id": "node_%d" % (idx + 1),
		"beat_uid": "",
		"seq_code": "",
		"chapter_id": "",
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


static func _parse_yarn_header_line(trimmed: String, node: Dictionary) -> void:
	var colon: int = trimmed.find(":")
	if colon <= 0:
		return
	var key: String = trimmed.substr(0, colon).strip_edges().to_lower()
	var val: String = trimmed.substr(colon + 1).strip_edges()
	match key:
		"title":
			if not val.is_empty():
				node["node_id"] = val
		"seq":
			var clean_seq: String = val
			if clean_seq.to_upper().begins_with("SEQ."):
				clean_seq = clean_seq.substr(4).strip_edges()
			node["seq_code"] = clean_seq
		"beat_uid":
			node["beat_uid"] = val
		"chapter":
			node["chapter_id"] = val
		"craft_lens":
			node["craft_lens_id"] = val
		"propp_formula":
			node["propp_formula"] = val
		"backtracking_mods":
			for m: String in val.split(";", false):
				var cm: String = m.strip_edges()
				if not cm.is_empty() and not (node["backtracking_mods"] as Array).has(cm):
					(node["backtracking_mods"] as Array).append(cm)
		"entities":
			for pair: String in val.split(" ", false):
				var cp: String = pair.strip_edges()
				if cp.contains(":"):
					(node["typed_entity_pairs"] as Array).append(cp)
		"tags":
			_parse_yarn_tags_header(val, node)
		"framework_id":
			(node["framework_meta"] as Dictionary)["framework_id"] = val
		"framework_stage":
			(node["framework_meta"] as Dictionary)["stage_id"] = val
		"propp_symbol":
			(node["framework_meta"] as Dictionary)["propp_symbol"] = val
		"propp_subtype":
			(node["framework_meta"] as Dictionary)["propp_subtype"] = val
		"propp_move":
			(node["framework_meta"] as Dictionary)["move_label"] = val
		"propp_move_index":
			(node["framework_meta"] as Dictionary)["move_index"] = int(val)
		"propp_repeat":
			(node["framework_meta"] as Dictionary)["repeat"] = int(val)


static func _parse_yarn_tags_header(val: String, node: Dictionary) -> void:
	for tok: String in val.split(" ", false):
		var clean: String = tok.strip_edges()
		if clean.is_empty():
			continue
		if clean.begins_with("kgb_"):
			var num_s: String = clean.substr(4)
			if num_s.is_valid_int():
				var bid: int = int(num_s)
				if bid >= 1 and bid <= 55 and not (node["beat_ids"] as Array).has(bid):
					(node["beat_ids"] as Array).append(bid)
			continue
		if clean.begins_with("entity_"):
			var slug: String = clean.substr(7)
			if not slug.is_empty() and not (node["entity_slugs"] as Array).has(slug):
				(node["entity_slugs"] as Array).append(slug)
			continue
		if (
			clean.begins_with("seq_")
			or clean.begins_with("beat_uid_")
			or clean.begins_with("chapter_")
			or clean.begins_with("lens_")
			or _is_typed_entity_token(clean)
		):
			continue
		if not (node["tags"] as Array).has(clean):
			(node["tags"] as Array).append(clean)


static func _is_typed_entity_token(tok: String) -> bool:
	for etype: String in EntityRegistryCls.ENTITY_TYPES:
		if tok.begins_with("%s_" % etype):
			return true
	return false


static func _parse_yarn_body_line(
	raw_line: String,
	trimmed: String,
	node: Dictionary,
	pending_option: Dictionary,
	active_conditions: Array[String],
	preserved_count: Array[int]
) -> void:
	if trimmed.begins_with("//"):
		var cbody: String = trimmed.substr(2).strip_edges()
		if cbody == "(Empty beat)" or cbody == "No beats in export scope.":
			return
		if cbody.begins_with("SEQ.") and str(node.get("heading_comment", "")).is_empty():
			node["heading_comment"] = cbody
			return
		if not cbody.is_empty():
			var upper_c: String = cbody.to_upper()
			if upper_c.begins_with("INT.") or upper_c.begins_with("EXT.") or upper_c.begins_with("INT/EXT"):
				(node["blocks"] as Array).append({"type": "scene_heading", "text": cbody})
			else:
				(node["blocks"] as Array).append({"type": "note", "text": cbody})
		return
	if trimmed.begins_with("->"):
		var opt_body: String = _strip_yarn_line_tag(trimmed.substr(2).strip_edges())
		var opt_cond: String = _join_conditions(active_conditions)
		var if_idx: int = opt_body.find("<<if ")
		if if_idx >= 0:
			var close_if: int = opt_body.find(">>", if_idx)
			if close_if > if_idx:
				var inline_c: String = opt_body.substr(if_idx + 5, close_if - if_idx - 5).strip_edges()
				opt_cond = inline_c if opt_cond.is_empty() else "%s && %s" % [opt_cond, inline_c]
				opt_body = (opt_body.substr(0, if_idx) + opt_body.substr(close_if + 2)).strip_edges()
		pending_option["label"] = _unescape_yarn_text(opt_body)
		pending_option["condition"] = opt_cond
		return
	if trimmed.begins_with("<<") and trimmed.ends_with(">>"):
		_parse_yarn_command(trimmed, node, pending_option, active_conditions, preserved_count)
		return
	if not raw_line.begins_with(" ") and not raw_line.begins_with("\t"):
		pending_option.clear()
	var cleaned: String = _unescape_yarn_text(_strip_yarn_line_tag(trimmed)).strip_edges()
	if cleaned.is_empty():
		return
	var dlg: Dictionary = NarrativeImportModelCls.try_parse_dialogue_line(cleaned)
	if not dlg.is_empty():
		var spk: String = str(dlg["character"])
		(node["blocks"] as Array).append({"type": "character", "text": spk})
		(node["blocks"] as Array).append({
			"type": "dialogue",
			"character": spk,
			"text": str(dlg["text"])
		})
	else:
		(node["blocks"] as Array).append({"type": "action", "text": cleaned})


static func _parse_yarn_command(
	trimmed: String,
	node: Dictionary,
	pending_option: Dictionary,
	active_conditions: Array[String],
	preserved_count: Array[int]
) -> void:
	var inner: String = trimmed.substr(2, trimmed.length() - 4).strip_edges()
	var low: String = inner.to_lower()
	if low.begins_with("jump ") or low.begins_with("detour "):
		var sp: int = inner.find(" ")
		var target: String = inner.substr(sp + 1).strip_edges()
		var label: String = str(pending_option.get("label", ""))
		var cond: String = str(pending_option.get("condition", _join_conditions(active_conditions)))
		var is_opt: bool = not pending_option.is_empty()
		pending_option.clear()
		if not target.is_empty():
			(node["raw_links"] as Array).append({
				"target": target,
				"label": label,
				"condition": cond,
				"is_option": is_opt
			})
		return
	if low.begins_with("if "):
		active_conditions.append(inner.substr(3).strip_edges())
		preserved_count[0] += 1
		(node["blocks"] as Array).append({"type": "note", "text": "[[Yarn: %s]]" % trimmed})
		return
	if low.begins_with("elseif "):
		if not active_conditions.is_empty():
			active_conditions.pop_back()
		active_conditions.append(inner.substr(7).strip_edges())
		preserved_count[0] += 1
		(node["blocks"] as Array).append({"type": "note", "text": "[[Yarn: %s]]" % trimmed})
		return
	if low == "else":
		if not active_conditions.is_empty():
			var prev: String = active_conditions.pop_back()
			active_conditions.append("not (%s)" % prev)
		preserved_count[0] += 1
		(node["blocks"] as Array).append({"type": "note", "text": "[[Yarn: %s]]" % trimmed})
		return
	if low == "endif":
		if not active_conditions.is_empty():
			active_conditions.pop_back()
		return
	preserved_count[0] += 1
	(node["blocks"] as Array).append({"type": "note", "text": "[[Yarn: %s]]" % trimmed})


static func _join_conditions(conds: Array[String]) -> String:
	return " && ".join(conds) if not conds.is_empty() else ""


static func _strip_yarn_line_tag(line: String) -> String:
	var idx: int = line.rfind("#line:")
	if idx > 0 and line.substr(idx - 1, 1) != "\\":
		return line.substr(0, idx).strip_edges()
	return line.strip_edges()


static func _unescape_yarn_text(text: String) -> String:
	var s: String = text
	s = s.replace("\\-\\-\\-", "---").replace("\\=\\=\\=", "===")
	s = s.replace("\\->", "->").replace("\\/\\/", "//")
	s = s.replace("\\<<", "<<").replace("\\>>", ">>")
	s = s.replace("\\{", "{").replace("\\}", "}").replace("\\#", "#")
	s = s.replace("\\\\", "\\")
	return s


static func _finalize_yarn_model(
	model: Dictionary,
	nodes: Array[Dictionary],
	chapter_treatments: Dictionary
) -> void:
	var bible: Dictionary = model["bible"]
	var entities: Array = bible["entities"]
	var chapters_by_id: Dictionary = {}
	var chapters_out: Array[Dictionary] = []
	var beats_out: Array[Dictionary] = []
	for idx: int in range(nodes.size()):
		var n: Dictionary = nodes[idx]
		var ch_id: String = str(n.get("chapter_id", "")).strip_edges()
		if ch_id.is_empty():
			ch_id = "ch_1"
		if not chapters_by_id.has(ch_id):
			var ch_num: int = chapters_out.size() + 1
			var ch_entry: Dictionary = {
				"id": ch_id,
				"chapter_num": ch_num,
				"title": "Chapter %d" % ch_num,
				"mission": "",
				"framework_id": "none",
				"subtype": "",
				"craft_lens_id": str(n.get("craft_lens_id", "none")),
				"story_text": str(chapter_treatments.get(ch_id, "")),
				"backtracking_mods": n.get("backtracking_mods", []),
				"propp": {"formula_string": str(n.get("propp_formula", "")), "moves": [], "tokens": []},
				"beat_uids": []
			}
			chapters_by_id[ch_id] = ch_entry
			chapters_out.append(ch_entry)
		var ch_dict: Dictionary = chapters_by_id[ch_id]
		var uid: String = str(n.get("beat_uid", "")).strip_edges()
		if uid.is_empty():
			uid = "b_%d" % (idx + 1)
		var node_id: String = str(n.get("node_id", "beat_%s" % uid))
		var custom_title: String = _derive_title_from_node(n, node_id)
		var blocks: Array = n["blocks"]
		var script_text: String = NarrativeImportModelCls.blocks_to_fountain(blocks)
		var entity_tags: Dictionary = NarrativeImportModelCls.resolve_entity_tags_from_slugs(
			n["typed_entity_pairs"], n["entity_slugs"], entities
		)
		var next_node_id: String = str(nodes[idx + 1].get("node_id", "")) if idx + 1 < nodes.size() else ""
		var links: Array[Dictionary] = _resolve_node_links(n["raw_links"], next_node_id)
		var beat_entry: Dictionary = {
			"index": idx,
			"node_id": node_id,
			"beat_uid": uid,
			"seq_code": str(n.get("seq_code", "")).strip_edges(),
			"chapter_id": ch_id,
			"chapter_num": int(ch_dict.get("chapter_num", 1)),
			"chapter_title": str(ch_dict.get("title", "Chapter 1")),
			"custom_title": custom_title,
			"title": custom_title,
			"beat_ids": n["beat_ids"],
			"tags": n["tags"],
			"synopsis": "",
			"notes": "",
			"entity_tags": entity_tags,
			"script_text": script_text,
			"blocks": blocks,
			"links": links
		}
		var fm: Dictionary = n["framework_meta"]
		if not fm.is_empty():
			beat_entry["framework_meta"] = fm
		beats_out.append(beat_entry)
		(ch_dict["beat_uids"] as Array).append(uid)
	model["chapters"] = chapters_out
	model["beats"] = beats_out


static func _derive_title_from_node(n: Dictionary, node_id: String) -> String:
	var hc: String = str(n.get("heading_comment", "")).strip_edges()
	if not hc.is_empty():
		var dash: int = hc.find("—")
		if dash > 0:
			var after: String = hc.substr(dash + 1).strip_edges()
			if not after.is_empty():
				return after
	return node_id.replace("_", " ").capitalize()


static func _resolve_node_links(raw_links: Array, next_node_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lk_var: Variant in raw_links:
		if not (lk_var is Dictionary):
			continue
		var lk: Dictionary = lk_var
		var target: String = str(lk.get("target", "")).strip_edges()
		var label: String = str(lk.get("label", "")).strip_edges()
		var cond: String = str(lk.get("condition", "")).strip_edges()
		var is_opt: bool = bool(lk.get("is_option", false))
		var is_implicit: bool = (
			raw_links.size() == 1
			and not is_opt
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
		"format": "yarn",
		"model": {},
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}
