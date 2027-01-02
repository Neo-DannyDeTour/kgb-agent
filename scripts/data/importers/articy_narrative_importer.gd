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
	var dialogue_hex_map: Dictionary = {}
	var cond_hex_map: Dictionary = {}
	var entities_from_pkg: Array[Dictionary] = []
	var chapters_out: Array[Dictionary] = []
	var dialogues: Array[Dictionary] = []
	var fragments: Array[Dictionary] = []
	var frags_by_parent: Dictionary = {}
	for item: Dictionary in all_models:
		var mtype: String = str(item.get("Type", "")).strip_edges()
		var props_var: Variant = item.get("Properties")
		if not (props_var is Dictionary):
			continue
		var props: Dictionary = props_var
		var tpl_var: Variant = item.get("Template")
		var tpl: Dictionary = tpl_var if tpl_var is Dictionary else {}
		var hex_id: String = str(props.get("Id", "")).strip_edges()
		if mtype == "Document":
			_apply_bible_document_template(model["bible"], tpl)
		elif mtype == "Entity":
			var ent: Dictionary = _parse_articy_entity(props, tpl, entities_from_pkg.size())
			entities_from_pkg.append(ent)
			if not hex_id.is_empty():
				entity_hex_map[hex_id] = ent
		elif mtype == "FlowFragment":
			var ch: Dictionary = _parse_articy_chapter(props, tpl, chapters_out.size())
			chapters_out.append(ch)
			if not hex_id.is_empty():
				chapter_hex_map[hex_id] = ch
		elif mtype == "Dialogue":
			var dlg_rec: Dictionary = {"props": props, "tpl": tpl}
			dialogues.append(dlg_rec)
			if not hex_id.is_empty():
				dialogue_hex_map[hex_id] = dlg_rec
		elif mtype == "Condition":
			if not hex_id.is_empty():
				cond_hex_map[hex_id] = {"props": props, "tpl": tpl}
		elif mtype == "DialogueFragment":
			var frag_rec: Dictionary = {"props": props, "tpl": tpl}
			fragments.append(frag_rec)
			var parent_hex: String = str(props.get("Parent", "")).strip_edges()
			if not parent_hex.is_empty():
				if not frags_by_parent.has(parent_hex):
					frags_by_parent[parent_hex] = []
				(frags_by_parent[parent_hex] as Array).append(frag_rec)
	_merge_bible_entities(model["bible"], entities_from_pkg)
	# Treat Dialogue nodes as beats when they carry Template.KgbBeat or wrap child DialogueFragments.
	var use_dialogue_beats: bool = false
	for dlg_rec: Dictionary in dialogues:
		var dtpl: Dictionary = dlg_rec["tpl"]
		var did: String = str((dlg_rec["props"] as Dictionary).get("Id", "")).strip_edges()
		if dtpl.has("KgbBeat") or frags_by_parent.has(did):
			use_dialogue_beats = true
			break
	if not use_dialogue_beats:
		for dlg_rec: Dictionary in dialogues:
			var dprops: Dictionary = dlg_rec["props"]
			var dhex: String = str(dprops.get("Id", "")).strip_edges()
			var ch_dlg: Dictionary = _parse_articy_chapter(dprops, dlg_rec["tpl"], chapters_out.size())
			chapters_out.append(ch_dlg)
			if not dhex.is_empty():
				chapter_hex_map[dhex] = ch_dlg
	var chapters_by_id: Dictionary = {}
	for ch: Dictionary in chapters_out:
		chapters_by_id[str(ch["id"])] = ch
	var beats_out: Array[Dictionary] = []
	if use_dialogue_beats:
		var dlg_id_to_node: Dictionary = {}
		for idx: int in range(dialogues.size()):
			var dp: Dictionary = dialogues[idx]["props"]
			var hex_id: String = str(dp.get("Id", "")).strip_edges()
			var nid: String = str(dp.get("TechnicalName", "")).strip_edges()
			if nid.is_empty():
				nid = "beat_%d" % (idx + 1)
			if not hex_id.is_empty():
				dlg_id_to_node[hex_id] = nid
		for idx: int in range(dialogues.size()):
			var dlg_rec: Dictionary = dialogues[idx]
			var beat: Dictionary = _build_beat_from_dialogue(
				dlg_rec, idx, dialogues, frags_by_parent, chapters_out, chapters_by_id,
				chapter_hex_map, entity_hex_map, dlg_id_to_node, cond_hex_map
			)
			beats_out.append(beat)
	else:
		if fragments.is_empty():
			return _err("No DialogueFragment nodes found in articy JSON", "no_beats_in_import")
		var frag_props_list: Array[Dictionary] = []
		var frag_id_to_node: Dictionary = {}
		for idx: int in range(fragments.size()):
			var fp: Dictionary = fragments[idx]["props"]
			frag_props_list.append(fp)
			var hex_id: String = str(fp.get("Id", "")).strip_edges()
			var nid: String = str(fp.get("TechnicalName", "")).strip_edges()
			if nid.is_empty():
				nid = "beat_%d" % (idx + 1)
			if not hex_id.is_empty():
				frag_id_to_node[hex_id] = nid
		for idx: int in range(frag_props_list.size()):
			var fp: Dictionary = frag_props_list[idx]
			var beat: Dictionary = _build_beat_from_fragment(
				fp, idx, frag_props_list, chapters_out, chapters_by_id,
				chapter_hex_map, entity_hex_map, frag_id_to_node, cond_hex_map
			)
			beats_out.append(beat)
	if beats_out.is_empty():
		return _err("No DialogueFragment nodes found in articy JSON", "no_beats_in_import")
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


static func _apply_bible_document_template(bible: Dictionary, tpl: Dictionary) -> void:
	var kb_var: Variant = tpl.get("KgbBible")
	if not (kb_var is Dictionary):
		return
	var kb: Dictionary = kb_var
	var field_map: Dictionary = {
		"Characters": "characters",
		"World": "world",
		"Items": "items",
		"Enemies": "enemies",
		"Protagonist": "protagonist",
		"GameplayMechanics": "gameplay_mechanics",
		"ToneConstraints": "tone_constraints"
	}
	for src_k: String in field_map.keys():
		var val: String = str(kb.get(src_k, ""))
		if not val.is_empty():
			bible[str(field_map[src_k])] = val
	if kb.has("StrictUserLore"):
		bible["strict_user_lore"] = bool(kb.get("StrictUserLore", true))
	var ents_var: Variant = kb.get("Entities")
	if ents_var is Array and not (ents_var as Array).is_empty():
		bible["entities"] = (ents_var as Array).duplicate(true)
	var arch_var: Variant = kb.get("ProppArchetypes")
	if arch_var is Dictionary and not (arch_var as Dictionary).is_empty():
		bible["propp_archetypes"] = (arch_var as Dictionary).duplicate(true)
	var links_var: Variant = kb.get("ProppArchetypeLinks")
	if links_var is Dictionary and not (links_var as Dictionary).is_empty():
		bible["propp_archetype_links"] = (links_var as Dictionary).duplicate(true)


static func _parse_articy_entity(props: Dictionary, tpl: Dictionary, idx: int) -> Dictionary:
	var ke_var: Variant = tpl.get("KgbEntity")
	var ke: Dictionary = ke_var if ke_var is Dictionary else {}
	var eid: String = str(props.get("ExternalId", "")).strip_edges()
	if eid.is_empty():
		eid = "ent_%d" % (idx + 1)
	var etype: String = str(
		ke.get("EntityType", props.get("EntityType", "character"))
	).strip_edges().to_lower()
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
	var al_var: Variant = ke.get("Aliases", props.get("Aliases"))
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
		"role": str(ke.get("Role", props.get("Role", ""))).strip_edges(),
		"aliases": aliases,
		"summary": str(props.get("Text", "")).strip_edges(),
		"is_protagonist": (
			etype == "character"
			and bool(ke.get("IsProtagonist", props.get("IsProtagonist", false)))
		)
	}


static func _parse_articy_chapter(props: Dictionary, tpl: Dictionary, idx: int) -> Dictionary:
	var kc_var: Variant = tpl.get("KgbChapter")
	var kc: Dictionary = kc_var if kc_var is Dictionary else {}
	var ch_id: String = str(props.get("ExternalId", "")).strip_edges()
	if ch_id.is_empty():
		ch_id = "ch_%d" % (idx + 1)
	var ch_num: int = maxi(1, int(kc.get("ChapterNum", props.get("ChapterNum", idx + 1))))
	var title: String = str(props.get("DisplayName", "")).strip_edges()
	if title.is_empty():
		title = str(props.get("TechnicalName", "Chapter %d" % ch_num)).strip_edges()
	var propp_var: Variant = kc.get("Propp", props.get("Propp"))
	var propp: Dictionary = (propp_var as Dictionary).duplicate(true) if propp_var is Dictionary else {
		"formula_string": str(kc.get("ProppFormula", props.get("ProppFormula", ""))).strip_edges(),
		"moves": [],
		"tokens": []
	}
	var mods_var: Variant = kc.get("BacktrackingMods", props.get("BacktrackingMods"))
	return {
		"id": ch_id,
		"chapter_num": ch_num,
		"title": title,
		"mission": str(props.get("Text", "")).strip_edges(),
		"framework_id": str(kc.get("FrameworkId", props.get("FrameworkId", "none"))),
		"subtype": str(kc.get("Subtype", props.get("Subtype", ""))),
		"craft_lens_id": str(kc.get("CraftLensId", props.get("CraftLensId", "none"))),
		"story_text": str(kc.get("StoryText", props.get("StoryText", ""))).strip_edges(),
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


static func _build_beat_from_dialogue(
	dlg_rec: Dictionary,
	idx: int,
	dialogues: Array[Dictionary],
	frags_by_parent: Dictionary,
	chapters_out: Array[Dictionary],
	chapters_by_id: Dictionary,
	chapter_hex_map: Dictionary,
	entity_hex_map: Dictionary,
	dlg_id_to_node: Dictionary,
	cond_hex_map: Dictionary
) -> Dictionary:
	var dp: Dictionary = dlg_rec["props"]
	var dtpl: Dictionary = dlg_rec["tpl"]
	var kb_var: Variant = dtpl.get("KgbBeat")
	var kb: Dictionary = kb_var if kb_var is Dictionary else {}
	var dlg_hex: String = str(dp.get("Id", "")).strip_edges()
	var parent_hex: String = str(dp.get("Parent", "")).strip_edges()
	var ch_id: String = str(kb.get("ChapterId", "")).strip_edges()
	if ch_id.is_empty() and chapter_hex_map.has(parent_hex):
		ch_id = str((chapter_hex_map[parent_hex] as Dictionary).get("id", ""))
	if ch_id.is_empty():
		ch_id = "ch_1"
	if not chapters_by_id.has(ch_id):
		var cnum: int = chapters_out.size() + 1
		var ctitle: String = str(kb.get("ChapterTitle", "Chapter %d" % cnum)).strip_edges()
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
	var uid: String = str(dp.get("ExternalId", "")).strip_edges()
	if uid.is_empty():
		uid = "b_%d" % (idx + 1)
	var nid: String = str(dp.get("TechnicalName", "")).strip_edges()
	if nid.is_empty():
		nid = "beat_%s" % uid
	var child_turns: Array = frags_by_parent.get(dlg_hex, []) as Array
	var title: String = ""
	if not child_turns.is_empty() and child_turns[0] is Dictionary:
		title = str(((child_turns[0] as Dictionary).get("props", {}) as Dictionary).get("MenuText", "")).strip_edges()
	if title.is_empty():
		title = str(dp.get("DisplayName", nid)).strip_edges()
	var script_parts: Array[String] = []
	for turn_var: Variant in child_turns:
		if not (turn_var is Dictionary):
			continue
		var tp: Dictionary = (turn_var as Dictionary).get("props", {})
		var t_tpl: Dictionary = (turn_var as Dictionary).get("tpl", {})
		var kt_var: Variant = t_tpl.get("KgbDialogueTurn")
		var kt: Dictionary = kt_var if kt_var is Dictionary else {}
		var stage_dir: String = str(tp.get("StageDirections", "")).strip_edges()
		var ttext: String = str(tp.get("Text", "")).strip_edges()
		var cue: String = str(kt.get("SpeakerCue", "")).strip_edges()
		if cue.is_empty():
			var spk_hex: String = str(tp.get("Speaker", "")).strip_edges()
			if not spk_hex.is_empty() and spk_hex != NULL_OBJECT_ID and entity_hex_map.has(spk_hex):
				cue = str((entity_hex_map[spk_hex] as Dictionary).get("display_name", "")).to_upper()
		if not stage_dir.is_empty():
			script_parts.append(stage_dir)
		if not ttext.is_empty():
			if not cue.is_empty() and not ttext.to_upper().begins_with(cue.to_upper() + "\n"):
				script_parts.append("%s\n%s" % [cue, ttext])
			else:
				script_parts.append(ttext)
	var script_text: String = "\n\n".join(script_parts).strip_edges()
	var entity_tags: Dictionary = _resolve_articy_entity_tags(kb, entity_hex_map)
	var next_nid: String = (
		str((dialogues[idx + 1]["props"] as Dictionary).get("TechnicalName", ""))
		if idx + 1 < dialogues.size() else ""
	)
	var links: Array[Dictionary] = _parse_articy_connections(dp, dlg_id_to_node, next_nid, cond_hex_map)
	var beat_ids: Array[int] = []
	var bids_var: Variant = kb.get("KgbBeatIds")
	if bids_var is Array:
		for bv: Variant in (bids_var as Array):
			var bid: int = int(bv)
			if bid >= 1 and bid <= 55 and not beat_ids.has(bid):
				beat_ids.append(bid)
	var tags: Array[String] = []
	var tags_var: Variant = kb.get("Tags")
	if tags_var is Array:
		for tv: Variant in (tags_var as Array):
			var ts: String = str(tv).strip_edges()
			if not ts.is_empty() and not tags.has(ts):
				tags.append(ts)
	var synopsis: String = str(kb.get("Synopsis", dp.get("Text", ""))).strip_edges()
	var beat_entry: Dictionary = {
		"index": idx,
		"node_id": nid,
		"beat_uid": uid,
		"seq_code": str(kb.get("SeqCode", "")).strip_edges(),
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
	var fm_var: Variant = kb.get("FrameworkMeta")
	if fm_var is Dictionary and not (fm_var as Dictionary).is_empty():
		beat_entry["framework_meta"] = (fm_var as Dictionary).duplicate(true)
	(ch_dict["beat_uids"] as Array).append(uid)
	return beat_entry


static func _build_beat_from_fragment(
	fp: Dictionary,
	idx: int,
	fragments: Array[Dictionary],
	chapters_out: Array[Dictionary],
	chapters_by_id: Dictionary,
	chapter_hex_map: Dictionary,
	entity_hex_map: Dictionary,
	frag_id_to_node: Dictionary,
	cond_hex_map: Dictionary = {}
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
	var links: Array[Dictionary] = _parse_articy_connections(fp, frag_id_to_node, next_nid, cond_hex_map)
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
	next_nid: String,
	cond_hex_map: Dictionary = {}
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
				var cond: String = str(conn.get("Condition", pin_cond)).strip_edges()
				var lbl: String = str(conn.get("Label", "")).strip_edges()
				if target_nid.is_empty() and cond_hex_map.has(target_hex):
					var c_rec: Dictionary = cond_hex_map[target_hex]
					var c_props: Dictionary = c_rec["props"]
					var c_tpl: Dictionary = c_rec["tpl"]
					var expr: String = str(c_props.get("Expression", "")).strip_edges()
					if not expr.is_empty():
						cond = expr
					var kc_var: Variant = c_tpl.get("KgbCondition")
					if lbl.is_empty() and kc_var is Dictionary:
						lbl = str((kc_var as Dictionary).get("LinkLabel", "")).strip_edges()
					var c_out_var: Variant = c_props.get("OutputPins")
					if c_out_var is Array and not (c_out_var as Array).is_empty():
						var first_pin: Variant = (c_out_var as Array)[0]
						if first_pin is Dictionary:
							var c_conns: Variant = (first_pin as Dictionary).get("Connections")
							if c_conns is Array and not (c_conns as Array).is_empty() and (c_conns as Array)[0] is Dictionary:
								var real_tgt: String = str(((c_conns as Array)[0] as Dictionary).get("Target", "")).strip_edges()
								target_nid = str(frag_id_to_node.get(real_tgt, "")).strip_edges()
				if target_nid.is_empty():
					continue
				raw_links.append({
					"target_node_id": target_nid,
					"target_beat_uid": "",
					"label": lbl,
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
