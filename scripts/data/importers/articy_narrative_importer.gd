## articy:draft technical JSON (.articy.json) narrative importer.
class_name ArticyNarrativeImporter
extends RefCounted

const NarrativeImportModelCls = preload("res://scripts/data/importers/narrative_import_model.gd")
const NarrativeExportModelCls = preload("res://scripts/data/exporters/narrative_export_model.gd")
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

const NULL_OBJECT_ID: String = "0x0000000000000000"


## Parses `.articy.json` text into a canonical `NarrativeExportModel` result dictionary.
static func parse_text(text: String, fallback_title: String = "Imported articy Project") -> Dictionary:
	var clean: String = text.strip_edges()
	if clean.is_empty():
		return _err("Empty articy JSON file", "narrative_empty_file")
	var json: JSON = JSON.new()
	if json.parse(clean) != OK or not (json.data is Dictionary):
		return _err("Invalid JSON syntax", "narrative_invalid_json")
	return parse_dict(json.data as Dictionary, fallback_title)


## Parses an already-decoded `.articy.json` dictionary into a canonical model result.
static func parse_dict(raw: Dictionary, fallback_title: String = "Imported articy Project") -> Dictionary:
	if not is_articy_dict(raw):
		return _err("Unrecognized articy:draft JSON format", "narrative_invalid_dialect")
	var proj_var: Variant = raw.get("Project")
	var proj_src: Dictionary = proj_var if proj_var is Dictionary else {}
	var proj_title: String = str(proj_src.get("Name", "")).strip_edges()
	if proj_title.is_empty():
		proj_title = fallback_title
	var model: Dictionary = NarrativeImportModelCls.make_empty_model(proj_title)
	var proj_dst: Dictionary = model["project"]
	proj_dst["premise"] = str(proj_src.get("DetailName", "")).strip_edges()
	var bible_src_var: Variant = proj_src.get("Bible")
	if bible_src_var is Dictionary:
		model["bible"] = (bible_src_var as Dictionary).duplicate(true)
	var all_models: Array[Dictionary] = _collect_package_models(raw)
	var entity_hex_map: Dictionary = {}
	var chapter_hex_map: Dictionary = {}
	var frag_hex_map: Dictionary = {}
	var entities_from_pkg: Array[Dictionary] = []
	var chapters_out: Array[Dictionary] = []
	var fragments: Array[Dictionary] = []
	for item: Dictionary in all_models:
		var mtype: String = str(item.get("Type", "")).strip_edges()
		var props_var: Variant = item.get("Properties")
		if not (props_var is Dictionary):
			continue
		var props: Dictionary = props_var
		var hex_id: String = str(props.get("Id", "")).strip_edges()
		if mtype == "Entity":
			var ent: Dictionary = _parse_articy_entity(props, entities_from_pkg.size())
			entities_from_pkg.append(ent)
			if not hex_id.is_empty():
				entity_hex_map[hex_id] = ent
		elif mtype == "FlowFragment" or mtype == "Dialogue":
			var ch: Dictionary = _parse_articy_chapter(props, chapters_out.size())
			chapters_out.append(ch)
			if not hex_id.is_empty():
				chapter_hex_map[hex_id] = ch
		elif mtype == "DialogueFragment":
			fragments.append(props)
			if not hex_id.is_empty():
				frag_hex_map[hex_id] = props
	_merge_bible_entities(model["bible"], entities_from_pkg)
	if fragments.is_empty():
		return _err("No DialogueFragment nodes found in articy JSON", "no_beats_in_import")
	var frag_id_to_node: Dictionary = {}
	for idx: int in range(fragments.size()):
		var fp: Dictionary = fragments[idx]
		var hex_id: String = str(fp.get("Id", "")).strip_edges()
		var nid: String = str(fp.get("TechnicalName", "")).strip_edges()
		if nid.is_empty():
			nid = "beat_%d" % (idx + 1)
		if not hex_id.is_empty():
			frag_id_to_node[hex_id] = nid
	var chapters_by_id: Dictionary = {}
	for ch: Dictionary in chapters_out:
		chapters_by_id[str(ch["id"])] = ch
	var beats_out: Array[Dictionary] = []
	for idx: int in range(fragments.size()):
		var fp: Dictionary = fragments[idx]
		var beat: Dictionary = _build_beat_from_fragment(
			fp, idx, fragments, chapters_out, chapters_by_id,
			chapter_hex_map, entity_hex_map, frag_id_to_node
		)
		beats_out.append(beat)
	model["chapters"] = chapters_out
	model["beats"] = beats_out
	return {
		"ok": true,
		"error": "",
		"error_code": "",
		"format": "articy",
		"model": model,
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}


## Returns true if `raw` matches the articy:draft technical JSON top-level structure.
static func is_articy_dict(raw: Dictionary) -> bool:
	if raw.is_empty():
		return false
	var has_pkgs: bool = raw.has("Packages") and raw.get("Packages") is Array
	var has_proj_or_settings: bool = (
		(raw.has("Project") and raw.get("Project") is Dictionary)
		or (raw.has("Settings") and raw.get("Settings") is Dictionary)
	)
	return has_pkgs and has_proj_or_settings


static func _collect_package_models(raw: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pkgs_var: Variant = raw.get("Packages")
	if not (pkgs_var is Array):
		return out
	for pkg_var: Variant in (pkgs_var as Array):
		if not (pkg_var is Dictionary):
			continue
		var models_var: Variant = (pkg_var as Dictionary).get("Models")
		if not (models_var is Array):
			continue
		for m_var: Variant in (models_var as Array):
			if m_var is Dictionary:
				out.append(m_var as Dictionary)
	return out


static func _parse_articy_entity(props: Dictionary, idx: int) -> Dictionary:
	var eid: String = str(props.get("ExternalId", "")).strip_edges()
	if eid.is_empty():
		eid = "ent_%d" % (idx + 1)
	var etype: String = str(props.get("EntityType", "character")).strip_edges().to_lower()
	if not EntityRegistryCls.ENTITY_TYPES.has(etype):
		etype = "character"
	var dname: String = str(props.get("DisplayName", "")).strip_edges()
	var tech: String = str(props.get("TechnicalName", "")).strip_edges()
	if dname.is_empty():
		dname = tech if not tech.is_empty() else eid
	var slug: String = EntityRegistryCls.sanitize_slug(dname)
	if slug.is_empty():
		slug = EntityRegistryCls.sanitize_slug(tech)
	var aliases: Array[String] = []
	var al_var: Variant = props.get("Aliases")
	if al_var is Array:
		for a_var: Variant in (al_var as Array):
			var al: String = str(a_var).strip_edges()
			if not al.is_empty():
				aliases.append(al)
	return {
		"id": eid,
		"slug": slug,
		"type": etype,
		"display_name": dname,
		"role": str(props.get("Role", "")).strip_edges(),
		"aliases": aliases,
		"summary": str(props.get("Text", "")).strip_edges(),
		"is_protagonist": etype == "character" and bool(props.get("IsProtagonist", false))
	}


static func _parse_articy_chapter(props: Dictionary, idx: int) -> Dictionary:
	var ch_id: String = str(props.get("ExternalId", "")).strip_edges()
	if ch_id.is_empty():
		ch_id = "ch_%d" % (idx + 1)
	var ch_num: int = maxi(1, int(props.get("ChapterNum", idx + 1)))
	var title: String = str(props.get("DisplayName", "")).strip_edges()
	if title.is_empty():
		title = str(props.get("TechnicalName", "Chapter %d" % ch_num)).strip_edges()
	var propp_var: Variant = props.get("Propp")
	var propp: Dictionary = (propp_var as Dictionary).duplicate(true) if propp_var is Dictionary else {
		"formula_string": str(props.get("ProppFormula", "")).strip_edges(),
		"moves": [],
		"tokens": []
	}
	var mods_var: Variant = props.get("BacktrackingMods")
	return {
		"id": ch_id,
		"chapter_num": ch_num,
		"title": title,
		"mission": str(props.get("Text", "")).strip_edges(),
		"framework_id": str(props.get("FrameworkId", "none")),
		"subtype": str(props.get("Subtype", "")),
		"craft_lens_id": str(props.get("CraftLensId", "none")),
		"story_text": str(props.get("StoryText", "")).strip_edges(),
		"backtracking_mods": mods_var if mods_var is Array else [],
		"propp": propp,
		"beat_uids": []
	}


static func _merge_bible_entities(bible: Dictionary, pkg_entities: Array[Dictionary]) -> void:
	var existing_var: Variant = bible.get("entities")
	if existing_var is Array and not (existing_var as Array).is_empty():
		return
	if not pkg_entities.is_empty():
		bible["entities"] = pkg_entities


static func _build_beat_from_fragment(
	fp: Dictionary,
	idx: int,
	fragments: Array[Dictionary],
	chapters_out: Array[Dictionary],
	chapters_by_id: Dictionary,
	chapter_hex_map: Dictionary,
	entity_hex_map: Dictionary,
	frag_id_to_node: Dictionary
) -> Dictionary:
	var parent_hex: String = str(fp.get("Parent", "")).strip_edges()
	var ch_id: String = str(fp.get("ChapterId", "")).strip_edges()
	if ch_id.is_empty() and chapter_hex_map.has(parent_hex):
		ch_id = str((chapter_hex_map[parent_hex] as Dictionary).get("id", ""))
	if ch_id.is_empty():
		ch_id = "ch_1"
	if not chapters_by_id.has(ch_id):
		var cnum: int = chapters_out.size() + 1
		var ctitle: String = str(fp.get("ChapterTitle", "Chapter %d" % cnum)).strip_edges()
		if ctitle.is_empty():
			ctitle = "Chapter %d" % cnum
		var ch_new: Dictionary = {
			"id": ch_id,
			"chapter_num": cnum,
			"title": ctitle,
			"mission": "",
			"framework_id": "none",
			"subtype": "",
			"craft_lens_id": "none",
			"story_text": "",
			"backtracking_mods": [],
			"propp": {"formula_string": "", "moves": [], "tokens": []},
			"beat_uids": []
		}
		chapters_by_id[ch_id] = ch_new
		chapters_out.append(ch_new)
	var ch_dict: Dictionary = chapters_by_id[ch_id]
	var uid: String = str(fp.get("ExternalId", "")).strip_edges()
	if uid.is_empty():
		uid = "b_%d" % (idx + 1)
	var nid: String = str(fp.get("TechnicalName", "")).strip_edges()
	if nid.is_empty():
		nid = "beat_%s" % uid
	var title: String = str(fp.get("MenuText", "")).strip_edges()
	if title.is_empty():
		title = str(fp.get("DisplayName", nid)).strip_edges()
	var script_text: String = str(fp.get("Text", "")).strip_edges()
	var speaker_hex: String = str(fp.get("Speaker", "")).strip_edges()
	if not script_text.is_empty() and not speaker_hex.is_empty() and speaker_hex != NULL_OBJECT_ID:
		if entity_hex_map.has(speaker_hex):
			var spk_name: String = str((entity_hex_map[speaker_hex] as Dictionary).get("display_name", ""))
			if not spk_name.is_empty() and not script_text.contains("\n") and not script_text.to_upper().begins_with(spk_name.to_upper()):
				script_text = "%s\n%s" % [spk_name.to_upper(), script_text]
	var entity_tags: Dictionary = _resolve_articy_entity_tags(fp, entity_hex_map)
	var next_nid: String = str(fragments[idx + 1].get("TechnicalName", "")) if idx + 1 < fragments.size() else ""
	var links: Array[Dictionary] = _parse_articy_connections(fp, frag_id_to_node, next_nid)
	var beat_ids: Array[int] = []
	var bids_var: Variant = fp.get("KgbBeatIds")
	if bids_var is Array:
		for bv: Variant in (bids_var as Array):
			var bid: int = int(bv)
			if bid >= 1 and bid <= 55 and not beat_ids.has(bid):
				beat_ids.append(bid)
	var tags: Array[String] = []
	var tags_var: Variant = fp.get("Tags")
	if tags_var is Array:
		for tv: Variant in (tags_var as Array):
			var ts: String = str(tv).strip_edges()
			if not ts.is_empty() and not tags.has(ts):
				tags.append(ts)
	var synopsis: String = str(fp.get("Synopsis", fp.get("StageDirections", ""))).strip_edges()
	var beat_entry: Dictionary = {
		"index": idx,
		"node_id": nid,
		"beat_uid": uid,
		"seq_code": str(fp.get("SeqCode", "")).strip_edges(),
		"chapter_id": ch_id,
		"chapter_num": int(ch_dict.get("chapter_num", 1)),
		"chapter_title": str(ch_dict.get("title", "Chapter 1")),
		"custom_title": title,
		"title": title,
		"beat_ids": beat_ids,
		"tags": tags,
		"synopsis": synopsis,
		"notes": "",
		"entity_tags": entity_tags,
		"script_text": script_text,
		"blocks": NarrativeExportModelCls.parse_fountain_blocks(script_text),
		"links": links
	}
	var fm_var: Variant = fp.get("FrameworkMeta")
	if fm_var is Dictionary and not (fm_var as Dictionary).is_empty():
		beat_entry["framework_meta"] = (fm_var as Dictionary).duplicate(true)
	(ch_dict["beat_uids"] as Array).append(uid)
	return beat_entry


static func _resolve_articy_entity_tags(fp: Dictionary, entity_hex_map: Dictionary) -> Dictionary:
	var et_var: Variant = fp.get("EntityTags")
	if et_var is Dictionary:
		var norm: Dictionary = EntityRegistryCls.normalize_entity_tags(et_var)
		var has_any: bool = false
		for k: String in EntityRegistryCls.TAG_KEYS:
			if not (norm[k] as Array).is_empty():
				has_any = true
				break
		if has_any:
			return norm
	var tags: Dictionary = EntityRegistryCls.make_empty_entity_tags()
	var refs_var: Variant = fp.get("EntityRefs")
	if refs_var is Array:
		for r_var: Variant in (refs_var as Array):
			var rhex: String = str(r_var).strip_edges()
			if entity_hex_map.has(rhex):
				_add_ent_to_tags(tags, entity_hex_map[rhex])
	var spk_hex: String = str(fp.get("Speaker", "")).strip_edges()
	if entity_hex_map.has(spk_hex):
		_add_ent_to_tags(tags, entity_hex_map[spk_hex])
	return tags


static func _add_ent_to_tags(tags: Dictionary, ent: Dictionary) -> void:
	var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
	var eid: String = str(ent.get("id", "")).strip_edges()
	var key: String = str(EntityRegistryCls.TYPE_TO_TAG_KEY.get(etype, ""))
	if not key.is_empty() and not eid.is_empty():
		var arr: Array = tags[key]
		if not arr.has(eid):
			arr.append(eid)


static func _parse_articy_connections(
	fp: Dictionary,
	frag_id_to_node: Dictionary,
	next_nid: String
) -> Array[Dictionary]:
	var raw_links: Array[Dictionary] = []
	var pins_var: Variant = fp.get("OutputPins")
	if pins_var is Array:
		for pin_var: Variant in (pins_var as Array):
			if not (pin_var is Dictionary):
				continue
			var pin: Dictionary = pin_var
			var pin_cond: String = str(pin.get("Text", "")).strip_edges()
			var conns_var: Variant = pin.get("Connections")
			if not (conns_var is Array):
				continue
			for conn_var: Variant in (conns_var as Array):
				if not (conn_var is Dictionary):
					continue
				var conn: Dictionary = conn_var
				var target_hex: String = str(conn.get("Target", "")).strip_edges()
				var target_nid: String = str(frag_id_to_node.get(target_hex, "")).strip_edges()
				if target_nid.is_empty():
					continue
				var cond: String = str(conn.get("Condition", pin_cond)).strip_edges()
				raw_links.append({
					"target_node_id": target_nid,
					"target_beat_uid": "",
					"label": str(conn.get("Label", "")).strip_edges(),
					"condition": cond
				})
	var out: Array[Dictionary] = []
	for lk: Dictionary in raw_links:
		var is_implicit: bool = (
			raw_links.size() == 1
			and str(lk["label"]).is_empty()
			and str(lk["condition"]).is_empty()
			and not next_nid.is_empty()
			and str(lk["target_node_id"]) == next_nid
		)
		lk["is_implicit"] = is_implicit
		out.append(lk)
	return out


static func _err(msg: String, code: String) -> Dictionary:
	return {
		"ok": false,
		"error": msg,
		"error_code": code,
		"format": "articy",
		"model": {},
		"warnings": [] as Array[String],
		"preserved_lines_count": 0
	}
