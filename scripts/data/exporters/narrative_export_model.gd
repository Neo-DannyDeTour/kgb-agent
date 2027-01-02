## Canonical intermediate narrative model for game-engine exporters.
class_name NarrativeExportModel
extends RefCounted

## Canonical intermediate export schema version.
const EXPORT_SCHEMA_VERSION: int = 1

## ScreenplayModel preload (acyclic: ScreenplayModel does not preload exporters or ProjectSchema).
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## EntityRegistry preload (acyclic: EntityRegistry has no preloads).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## ProppArchetypeLinks preload (acyclic: no preloads of exporters or ProjectSchema).
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## LineIdRegistry preload (acyclic: preloads only EntityRegistry).
const LineIdRegistryCls = preload("res://scripts/data/line_id_registry.gd")

## Canonical ordered keys for Vladimir Propp's 7 character archetypes.
const PROPP_ARCHETYPE_KEYS: Array[String] = [
	"hero", "villain", "donor", "helper", "princess", "dispatcher", "false_hero"
]

## Builds a normalized, deterministic narrative dictionary from a V2 project.
static func build(
	project: Dictionary,
	chapter_filter_id: String = "",
	lang: String = "en",
	linear_fallback_on_broken_links: bool = false
) -> Dictionary:
	var use_lang: String = "ru" if lang == "ru" else "en"
	var clean_filter: String = chapter_filter_id.strip_edges()
	var tp: Dictionary = _extract_title_page(project)
	var proj_title: String = str(tp.get("title", project.get("title", ""))).strip_edges()
	if proj_title.is_empty():
		proj_title = str(project.get("title", "Untitled Project")).strip_edges()
	if proj_title.is_empty():
		proj_title = "Untitled Project"
	var chapters_out: Array[Dictionary] = _collect_chapters(project, clean_filter, use_lang)
	var chapter_map: Dictionary = {}
	for ch_dict: Dictionary in chapters_out:
		chapter_map[str(ch_dict.get("id", ""))] = ch_dict
	var beat_scripts: Dictionary = _extract_beat_scripts(project)
	var raw_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(
		project, clean_filter
	)
	var beats_out: Array[Dictionary] = []
	var raw_links_by_idx: Array[Array] = []
	var used_node_ids: Dictionary = {}
	for idx: int in range(raw_beats.size()):
		var raw_b: Dictionary = raw_beats[idx]
		var built: Dictionary = _build_beat_entry(
			raw_b, idx, beat_scripts, use_lang, used_node_ids
		)
		beats_out.append(built)
		var links_var: Variant = raw_b.get("links")
		raw_links_by_idx.append(links_var if links_var is Array else [])
		var ch_id: String = str(built.get("chapter_id", ""))
		if chapter_map.has(ch_id):
			var ch_entry: Dictionary = chapter_map[ch_id]
			var uids_var: Variant = ch_entry.get("beat_uids")
			if uids_var is Array:
				(uids_var as Array).append(str(built.get("beat_uid", "")))
	var full_project_lookup: Dictionary = {}
	if not clean_filter.is_empty():
		full_project_lookup = _build_full_project_beat_lookup(project)
	var diagnostics: Dictionary = _make_empty_diagnostics()
	_resolve_beat_links(
		beats_out,
		raw_links_by_idx,
		clean_filter,
		full_project_lookup,
		linear_fallback_on_broken_links,
		diagnostics
	)
	_reconcile_beats_line_ids(project, beats_out)
	var bible_out: Dictionary = _extract_bible(project)
	_collect_entity_and_speaker_diagnostics(beats_out, bible_out, diagnostics)
	_finalize_diagnostics(diagnostics)
	return {
		"schema_version": int(project.get("schema_version", 2)),
		"export_schema_version": EXPORT_SCHEMA_VERSION,
		"format": "kgb_narrative_v1",
		"language": use_lang,
		"scope_chapter_id": clean_filter,
		"project": {
			"id": str(project.get("id", "")),
			"title": proj_title,
			"premise": str(project.get("premise", "")).strip_edges(),
			"created_at": str(project.get("created_at", "")),
			"updated_at": str(project.get("updated_at", "")),
			"title_page": tp
		},
		"bible": bible_out,
		"chapters": chapters_out,
		"beats": beats_out,
		"diagnostics": diagnostics
	}


## Transliterates lowercase Russian Cyrillic characters into deterministic ASCII Latin sequences.
static func _transliterate_cyrillic(lower: String) -> String:
	var table: Dictionary = EntityRegistryCls.CYRILLIC_TRANSLIT
	var out: String = ""
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		if table.has(ch):
			out += str(table[ch])
		else:
			out += ch
	return out


## Sanitizes an arbitrary string into a lowercase ASCII identifier `[a-z0-9_]`.
static func sanitize_identifier(raw: String, fallback: String = "id") -> String:
	var lower: String = raw.strip_edges().to_lower()
	if lower.is_empty():
		return fallback
	var has_non_ascii: bool = false
	for i: int in range(lower.length()):
		if lower.unicode_at(i) > 127:
			has_non_ascii = true
			break
	var mapped: String = _transliterate_cyrillic(lower) if has_non_ascii else lower
	var out: String = ""
	var prev_under: bool = false
	for i: int in range(mapped.length()):
		var code: int = mapped.unicode_at(i)
		var is_alnum: bool = (
			(code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		)
		if is_alnum:
			out += mapped.substr(i, 1)
			prev_under = false
		elif not prev_under and not out.is_empty():
			out += "_"
			prev_under = true
	out = out.trim_suffix("_")
	if out.is_empty():
		if has_non_ascii:
			return "u_%s" % lower.sha256_text().substr(0, 8)
		return fallback
	return out


## Builds a deterministic ASCII node/knot/passage identifier from immutable `beat_uid`.
static func make_beat_node_id(
	_seq_code: String,
	beat_uid: String,
	fallback_index: int = 0
) -> String:
	var safe_uid: String = sanitize_identifier(beat_uid, "b_%d" % (fallback_index + 1))
	return "beat_%s" % safe_uid


## Generates a deterministic uppercase UUID-v4-formatted string from a seed string.
static func make_deterministic_uuid(seed_text: String) -> String:
	var hex: String = seed_text.sha256_text().to_upper()
	if hex.length() < 32:
		hex = hex.rpad(32, "0")
	var p1: String = hex.substr(0, 8)
	var p2: String = hex.substr(8, 4)
	var p3: String = "4" + hex.substr(13, 3)
	var p4: String = "8" + hex.substr(17, 3)
	var p5: String = hex.substr(20, 12)
	return "%s-%s-%s-%s-%s" % [p1, p2, p3, p4, p5]


## Reconciles `project["script"]["line_registry"]` across all chapters and beats in-place.
static func reconcile_project_line_registry(
	project: Dictionary,
	lang: String = "en"
) -> void:
	if project.is_empty():
		return
	build(project, "", lang)


## Reconciles every beat's localizable blocks and outgoing links against `script.line_registry`.
static func _reconcile_beats_line_ids(
	project: Dictionary,
	beats_out: Array[Dictionary]
) -> void:
	var registry: Dictionary = LineIdRegistryCls.ensure_project_registry(project)
	var beat_reg_keys: Array[String] = []
	var active_reg_keys: Dictionary = {}
	for beat: Dictionary in beats_out:
		var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
		var buid: String = str(beat.get("beat_uid", "")).strip_edges()
		var nid: String = str(beat.get("node_id", "")).strip_edges()
		var base_key: String = "%s::%s" % [ch_id, buid]
		var reg_key: String = base_key
		if active_reg_keys.has(reg_key):
			reg_key = "%s::%s" % [base_key, nid]
		active_reg_keys[reg_key] = true
		beat_reg_keys.append(reg_key)
	var used_line_ids: Dictionary = LineIdRegistryCls.collect_used_line_ids(
		registry, active_reg_keys
	)
	for idx: int in range(beats_out.size()):
		var beat: Dictionary = beats_out[idx]
		var nid: String = str(beat.get("node_id", ""))
		var blocks_var: Variant = beat.get("blocks")
		var blocks: Array[Dictionary] = _as_dict_array(blocks_var)
		var links_var: Variant = beat.get("links")
		var links: Array[Dictionary] = _as_dict_array(links_var)
		LineIdRegistryCls.reconcile_beat(
			registry, beat_reg_keys[idx], nid, blocks, links, used_line_ids, true, idx
		)
		beat["blocks"] = blocks
		beat["links"] = links


## Converts an array variant into a typed `Array[Dictionary]` preserving element references.
static func _as_dict_array(val: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if val is Array:
		for item: Variant in (val as Array):
			if item is Dictionary:
				out.append(item as Dictionary)
	return out


## Parses Fountain text into typed blocks via `ScreenplayModel.parse_fountain_ast`.
static func parse_fountain_blocks(fountain_text: String) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	if fountain_text.strip_edges().is_empty():
		return blocks
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(fountain_text)
	var current_speaker: String = ""
	var current_paren: String = ""
	var current_dual: bool = false
	for tok: Dictionary in tokens:
		var ttype: String = str(tok.get("type", "action"))
		var text: String = str(tok.get("text", "")).strip_edges()
		match ttype:
			"boneyard", "section", "page_break":
				continue
			"blank":
				current_speaker = ""
				current_paren = ""
				current_dual = false
			"seq_heading", "transition":
				current_speaker = ""
				current_paren = ""
				current_dual = false
				if not text.is_empty():
					blocks.append({"type": ttype, "text": text})
			"scene_heading":
				current_speaker = ""
				current_paren = ""
				current_dual = false
				if not text.is_empty():
					var sh_blk: Dictionary = {
						"type": "scene_heading",
						"text": text,
						"scene_number": str(tok.get("scene_number", ""))
					}
					blocks.append(sh_blk)
			"synopsis":
				current_speaker = ""
				current_paren = ""
				current_dual = false
				var syn_raw: String = str(tok.get("raw", "")).strip_edges()
				blocks.append({"type": "note", "text": syn_raw if not syn_raw.is_empty() else text})
			"note":
				var note_raw: String = str(tok.get("raw", "")).strip_edges()
				blocks.append({"type": "note", "text": note_raw if not note_raw.is_empty() else text})
			"character":
				current_speaker = text
				current_paren = ""
				current_dual = bool(tok.get("dual", false))
				if not text.is_empty():
					blocks.append({"type": "character", "text": text, "dual": current_dual})
			"parenthetical":
				if not text.is_empty():
					current_paren = (
						text if current_paren.is_empty() else current_paren + " " + text
					)
					var p_dual: bool = current_dual or bool(tok.get("dual", false))
					blocks.append({
						"type": "parenthetical",
						"character": current_speaker,
						"text": text,
						"dual": p_dual
					})
			"dialogue":
				if not text.is_empty():
					var d_dual: bool = current_dual or bool(tok.get("dual", false))
					var dlg_blk: Dictionary = {
						"type": "dialogue",
						"character": current_speaker,
						"text": text,
						"dual": d_dual
					}
					if not current_paren.is_empty():
						dlg_blk["parenthetical"] = current_paren
					blocks.append(dlg_blk)
					current_paren = ""
			_:
				if not text.is_empty():
					blocks.append({"type": "action", "text": text})
	return blocks


## Builds one normalized beat dictionary and registers its unique `node_id`.
static func _build_beat_entry(
	raw_b: Dictionary,
	idx: int,
	beat_scripts: Dictionary,
	use_lang: String,
	used_node_ids: Dictionary
) -> Dictionary:
	var ch_id: String = str(raw_b.get("chapter_id", "")).strip_edges()
	var ch_num: int = maxi(1, int(raw_b.get("chapter_num", 1)))
	var ch_title: String = str(raw_b.get("chapter_title", "Chapter %d" % ch_num)).strip_edges()
	var beat_uid: String = str(raw_b.get("beat_uid", "")).strip_edges()
	if beat_uid.is_empty():
		beat_uid = "b_idx_%d" % (idx + 1)
	var seq_code: String = str(raw_b.get("seq_code", "")).strip_edges()
	if seq_code.is_empty():
		seq_code = ScreenplayModelCls.format_seq_code(
			ch_num * ScreenplayModelCls.CHAPTER_SEQ_STRIDE + idx * 10
		)
	var base_node_id: String = make_beat_node_id(seq_code, beat_uid, idx)
	var node_id: String = base_node_id
	var suffix: int = 2
	while used_node_ids.has(node_id):
		node_id = "%s_%d" % [base_node_id, suffix]
		suffix += 1
	used_node_ids[node_id] = true
	var custom_title: String = str(raw_b.get("custom_title", "")).strip_edges()
	var beat_ids: Array[int] = _to_int_array(raw_b.get("beat_ids"))
	var kgb_beats: Array[Dictionary] = _build_kgb_beat_refs(beat_ids, use_lang)
	var heading: String = ScreenplayModelCls.format_beat_heading(
		seq_code, custom_title, beat_ids, use_lang
	)
	var display_title: String = _resolve_display_title(custom_title, kgb_beats, use_lang)
	var skey: String = "%s::%s" % [ch_id, beat_uid]
	var script_body: String = _get_beat_script_text(beat_scripts, skey)
	var synopsis: String = str(raw_b.get("synopsis", "")).strip_edges()
	var notes: String = str(raw_b.get("notes", "")).strip_edges()
	if synopsis.is_empty():
		synopsis = notes
	var unified_body: String = script_body if not script_body.is_empty() else synopsis
	var tags: Array[String] = _to_string_array(raw_b.get("tags"))
	var entity_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(
		raw_b.get("entity_tags")
	)
	var entity_slugs: Array[String] = _to_string_array(raw_b.get("entity_slugs"))
	var entity_names: Array[String] = _to_string_array(raw_b.get("entity_names"))
	var entity_tag_line: String = str(raw_b.get("entity_tag_line", "")).strip_edges()
	var beat_entry: Dictionary = {
		"index": idx,
		"node_id": node_id,
		"beat_uid": beat_uid,
		"seq_code": seq_code,
		"seq_label": "SEQ. %s" % seq_code,
		"heading": heading,
		"chapter_id": ch_id,
		"chapter_num": ch_num,
		"chapter_title": ch_title,
		"act": int(raw_b.get("act", 0)),
		"row": int(raw_b.get("row", 0)),
		"col": int(raw_b.get("col", 0)),
		"coord": str(raw_b.get("coord", "")),
		"custom_title": custom_title,
		"title": display_title,
		"beat_ids": beat_ids,
		"kgb_beats": kgb_beats,
		"tags": tags,
		"locked": bool(raw_b.get("locked", false)),
		"synopsis": synopsis,
		"notes": notes,
		"entity_tags": entity_tags,
		"entity_slugs": entity_slugs,
		"entity_names": entity_names,
		"entity_tag_line": entity_tag_line,
		"script_text": unified_body,
		"blocks": parse_fountain_blocks(unified_body),
		"links": [],
		"external_links": []
	}
	ProppArchetypeLinksCls.copy_framework_meta(raw_b, beat_entry)
	return beat_entry


## Creates an empty structured export diagnostics dictionary.
static func _make_empty_diagnostics() -> Dictionary:
	return {
		"dropped_links": [] as Array[Dictionary],
		"external_chapter_links": [] as Array[Dictionary],
		"ambiguous_links": [] as Array[Dictionary],
		"dangling_entity_ids": [] as Array[Dictionary],
		"unresolved_speakers": [] as Array[Dictionary],
		"dead_end_beats": [] as Array[Dictionary],
		"summary": {
			"dropped_links_count": 0,
			"external_chapter_links_count": 0,
			"ambiguous_links_count": 0,
			"dangling_entity_ids_count": 0,
			"unresolved_speakers_count": 0,
			"dead_end_beats_count": 0,
			"total_warnings": 0
		},
		"has_warnings": false
	}


## Builds lightweight full-project beat index lookup maps for cross-chapter target detection.
static func _build_full_project_beat_lookup(project: Dictionary) -> Dictionary:
	var all_raw: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, "")
	var stubs: Array[Dictionary] = []
	var used_node_ids: Dictionary = {}
	for idx: int in range(all_raw.size()):
		var raw_b: Dictionary = all_raw[idx]
		var ch_id: String = str(raw_b.get("chapter_id", "")).strip_edges()
		var ch_num: int = maxi(1, int(raw_b.get("chapter_num", 1)))
		var ch_title: String = str(
			raw_b.get("chapter_title", "Chapter %d" % ch_num)
		).strip_edges()
		var beat_uid: String = str(raw_b.get("beat_uid", "")).strip_edges()
		if beat_uid.is_empty():
			beat_uid = "b_idx_%d" % (idx + 1)
		var seq_code: String = str(raw_b.get("seq_code", "")).strip_edges()
		if seq_code.is_empty():
			seq_code = ScreenplayModelCls.format_seq_code(
				ch_num * ScreenplayModelCls.CHAPTER_SEQ_STRIDE + idx * 10
			)
		var base_node_id: String = make_beat_node_id(seq_code, beat_uid, idx)
		var node_id: String = base_node_id
		var suffix: int = 2
		while used_node_ids.has(node_id):
			node_id = "%s_%d" % [base_node_id, suffix]
			suffix += 1
		used_node_ids[node_id] = true
		stubs.append({
			"beat_uid": beat_uid,
			"node_id": node_id,
			"seq_code": seq_code,
			"chapter_id": ch_id,
			"chapter_num": ch_num,
			"chapter_title": ch_title
		})
	return _build_beat_link_indices(stubs)


## Builds lookup indices (`by_composite`, `by_uid`, `by_node`, `by_chapter_seq`, `by_seq_matches`).
static func _build_beat_link_indices(beats: Array[Dictionary]) -> Dictionary:
	var by_composite: Dictionary = {}
	var by_uid: Dictionary = {}
	var by_node: Dictionary = {}
	var by_chapter_seq: Dictionary = {}
	var by_seq_matches: Dictionary = {}
	for b_dict: Dictionary in beats:
		var ch_id: String = str(b_dict.get("chapter_id", "")).strip_edges()
		var uid: String = str(b_dict.get("beat_uid", "")).strip_edges()
		var nid: String = str(b_dict.get("node_id", "")).strip_edges()
		var seq: String = str(b_dict.get("seq_code", "")).strip_edges()
		if not ch_id.is_empty() and not uid.is_empty():
			by_composite["%s::%s" % [ch_id, uid]] = b_dict
		if not uid.is_empty() and not by_uid.has(uid):
			by_uid[uid] = b_dict
		if not nid.is_empty():
			by_node[nid] = b_dict
			by_node[nid.to_lower()] = b_dict
		if not seq.is_empty() and not uid.is_empty():
			var legacy_raw: String = "seq_%s_%s" % [seq.to_lower(), uid.to_lower()]
			var legacy_san: String = "seq_%s_%s" % [
				sanitize_identifier(seq, "0000"), sanitize_identifier(uid, "b_0")
			]
			if not by_node.has(legacy_raw):
				by_node[legacy_raw] = b_dict
			if not by_node.has(legacy_san):
				by_node[legacy_san] = b_dict
		if not seq.is_empty():
			if not ch_id.is_empty():
				var ch_seq_key: String = "%s::%s" % [ch_id, seq]
				var ch_list_var: Variant = by_chapter_seq.get(ch_seq_key)
				var ch_list: Array = ch_list_var if ch_list_var is Array else []
				ch_list.append(b_dict)
				by_chapter_seq[ch_seq_key] = ch_list
			var seq_list_var: Variant = by_seq_matches.get(seq)
			var seq_list: Array = seq_list_var if seq_list_var is Array else []
			seq_list.append(b_dict)
			by_seq_matches[seq] = seq_list
	return {
		"by_composite": by_composite,
		"by_uid": by_uid,
		"by_node": by_node,
		"by_chapter_seq": by_chapter_seq,
		"by_seq_matches": by_seq_matches
	}


## Resolves explicit cell links, records diagnostics, preserves external stubs, and handles fallback.
static func _resolve_beat_links(
	beats_out: Array[Dictionary],
	raw_links_by_idx: Array[Array],
	clean_filter: String = "",
	full_project_lookup: Dictionary = {},
	linear_fallback_on_broken_links: bool = false,
	diagnostics: Dictionary = {}
) -> void:
	var scoped_lookup: Dictionary = _build_beat_link_indices(beats_out)
	var dropped_var: Variant = diagnostics.get("dropped_links")
	var dropped_links: Array = dropped_var if dropped_var is Array else []
	var ext_diag_var: Variant = diagnostics.get("external_chapter_links")
	var ext_diag: Array = ext_diag_var if ext_diag_var is Array else []
	var ambig_var: Variant = diagnostics.get("ambiguous_links")
	var ambig_links: Array = ambig_var if ambig_var is Array else []
	var dead_var: Variant = diagnostics.get("dead_end_beats")
	var dead_ends: Array = dead_var if dead_var is Array else []
	for idx: int in range(beats_out.size()):
		var cur: Dictionary = beats_out[idx]
		var cur_ch_id: String = str(cur.get("chapter_id", "")).strip_edges()
		var cur_uid: String = str(cur.get("beat_uid", "")).strip_edges()
		var cur_seq: String = str(cur.get("seq_code", "")).strip_edges()
		var raw_links: Array = raw_links_by_idx[idx]
		var resolved: Array[Dictionary] = []
		var external_links: Array[Dictionary] = []
		if not raw_links.is_empty():
			for link_var: Variant in raw_links:
				if not (link_var is Dictionary):
					continue
				var link_d: Dictionary = link_var
				var target_key: String = str(link_d.get("target", "")).strip_edges()
				var link_label: String = str(link_d.get("label", "")).strip_edges()
				var link_cond: String = str(link_d.get("condition", "")).strip_edges()
				var res: Dictionary = _lookup_link_status(target_key, cur_ch_id, scoped_lookup)
				var status: String = str(res.get("status", "missing"))
				if status == "resolved":
					var target_b: Dictionary = res.get("beat", {})
					resolved.append({
						"target_beat_uid": str(target_b.get("beat_uid", "")),
						"target_node_id": str(target_b.get("node_id", "")),
						"label": link_label,
						"condition": link_cond,
						"is_implicit": false
					})
				elif status == "ambiguous":
					ambig_links.append(_make_ambiguous_link_diag(
						idx, cur_uid, cur_seq, cur_ch_id, target_key, link_label,
						res.get("matches", [])
					))
				elif not clean_filter.is_empty() and not full_project_lookup.is_empty():
					var full_res: Dictionary = _lookup_link_status(
						target_key, cur_ch_id, full_project_lookup
					)
					var full_status: String = str(full_res.get("status", "missing"))
					if full_status == "resolved":
						var ext_b: Dictionary = full_res.get("beat", {})
						var ext_ch_id: String = str(ext_b.get("chapter_id", "")).strip_edges()
						var ext_uid: String = str(ext_b.get("beat_uid", "")).strip_edges()
						var ext_nid: String = str(ext_b.get("node_id", "")).strip_edges()
						var ext_seq: String = str(ext_b.get("seq_code", "")).strip_edges()
						var ext_ch_title: String = str(
							ext_b.get("chapter_title", "")
						).strip_edges()
						external_links.append({
							"target": target_key,
							"target_beat_uid": ext_uid,
							"target_node_id": ext_nid,
							"target_seq_code": ext_seq,
							"target_chapter_id": ext_ch_id,
							"target_chapter_title": ext_ch_title,
							"label": link_label,
							"condition": link_cond
						})
						ext_diag.append({
							"beat_index": idx,
							"beat_uid": cur_uid,
							"seq_code": cur_seq,
							"chapter_id": cur_ch_id,
							"target": target_key,
							"target_beat_uid": ext_uid,
							"target_node_id": ext_nid,
							"target_seq_code": ext_seq,
							"target_chapter_id": ext_ch_id,
							"label": link_label,
							"reason": "external_chapter"
						})
					elif full_status == "ambiguous":
						ambig_links.append(_make_ambiguous_link_diag(
							idx, cur_uid, cur_seq, cur_ch_id, target_key, link_label,
							full_res.get("matches", [])
						))
					else:
						dropped_links.append({
							"beat_index": idx,
							"beat_uid": cur_uid,
							"seq_code": cur_seq,
							"chapter_id": cur_ch_id,
							"target": target_key,
							"label": link_label,
							"reason": "empty_target" if target_key.is_empty() else "missing_target"
						})
				else:
					dropped_links.append({
						"beat_index": idx,
						"beat_uid": cur_uid,
						"seq_code": cur_seq,
						"chapter_id": cur_ch_id,
						"target": target_key,
						"label": link_label,
						"reason": "empty_target" if target_key.is_empty() else "missing_target"
					})
		if resolved.is_empty() and raw_links.is_empty() and idx + 1 < beats_out.size():
			var next_b: Dictionary = beats_out[idx + 1]
			resolved.append({
				"target_beat_uid": str(next_b.get("beat_uid", "")),
				"target_node_id": str(next_b.get("node_id", "")),
				"label": "",
				"condition": "",
				"is_implicit": true
			})
		elif resolved.is_empty() and not raw_links.is_empty():
			if linear_fallback_on_broken_links and idx + 1 < beats_out.size():
				var fallback_b: Dictionary = beats_out[idx + 1]
				resolved.append({
					"target_beat_uid": str(fallback_b.get("beat_uid", "")),
					"target_node_id": str(fallback_b.get("node_id", "")),
					"label": "",
					"condition": "",
					"is_implicit": true,
					"is_fallback": true
				})
			else:
				dead_ends.append({
					"beat_index": idx,
					"beat_uid": cur_uid,
					"seq_code": cur_seq,
					"chapter_id": cur_ch_id,
					"reason": (
						"external_links_only" if not external_links.is_empty()
						else "all_links_unresolved"
					)
				})
		cur["links"] = resolved
		cur["external_links"] = external_links


## Builds a deterministic diagnostic entry for an ambiguous link target.
static func _make_ambiguous_link_diag(
	beat_index: int,
	beat_uid: String,
	seq_code: String,
	chapter_id: String,
	target_key: String,
	label: String,
	matches_var: Variant
) -> Dictionary:
	var candidate_uids: Array[String] = []
	if matches_var is Array:
		for m_var: Variant in (matches_var as Array):
			if m_var is Dictionary:
				var cuid: String = str((m_var as Dictionary).get("beat_uid", "")).strip_edges()
				if not cuid.is_empty() and not candidate_uids.has(cuid):
					candidate_uids.append(cuid)
	candidate_uids.sort()
	return {
		"beat_index": beat_index,
		"beat_uid": beat_uid,
		"seq_code": seq_code,
		"chapter_id": chapter_id,
		"target": target_key,
		"label": label,
		"candidate_beat_uids": candidate_uids,
		"reason": "ambiguous_seq_code"
	}


## Resolves a link target key against lookup indices, returning `{status, beat, matches}`.
## Prefers current-chapter `seq_code` before falling back to an unambiguous global `seq_code`.
static func _lookup_link_status(
	target_key: String,
	cur_ch_id: String,
	lookup: Dictionary
) -> Dictionary:
	var result: Dictionary = {"status": "missing", "beat": {}, "matches": []}
	var clean: String = target_key.strip_edges()
	if clean.is_empty():
		return result
	var by_composite: Dictionary = lookup.get("by_composite", {})
	var by_uid: Dictionary = lookup.get("by_uid", {})
	var by_node: Dictionary = lookup.get("by_node", {})
	var by_chapter_seq: Dictionary = lookup.get("by_chapter_seq", {})
	var by_seq_matches: Dictionary = lookup.get("by_seq_matches", {})
	var local_key: String = "%s::%s" % [cur_ch_id, clean]
	var lower_clean: String = clean.to_lower()
	if by_composite.has(clean):
		result = {"status": "resolved", "beat": by_composite[clean], "matches": []}
	elif by_composite.has(local_key):
		result = {"status": "resolved", "beat": by_composite[local_key], "matches": []}
	elif by_uid.has(clean):
		result = {"status": "resolved", "beat": by_uid[clean], "matches": []}
	elif by_node.has(clean):
		result = {"status": "resolved", "beat": by_node[clean], "matches": []}
	elif by_node.has(lower_clean):
		result = {"status": "resolved", "beat": by_node[lower_clean], "matches": []}
	elif by_chapter_seq.has(local_key):
		result = _resolve_seq_match_list(by_chapter_seq.get(local_key))
	elif by_seq_matches.has(clean):
		result = _resolve_seq_match_list(by_seq_matches.get(clean))
	return result


## Evaluates a seq_code candidate array as resolved (size 1) or ambiguous (size > 1).
static func _resolve_seq_match_list(matches_var: Variant) -> Dictionary:
	if not (matches_var is Array):
		return {"status": "missing", "beat": {}, "matches": []}
	var arr: Array = matches_var
	if arr.size() == 1 and arr[0] is Dictionary:
		return {"status": "resolved", "beat": arr[0], "matches": []}
	if arr.size() > 1:
		return {"status": "ambiguous", "beat": {}, "matches": arr}
	return {"status": "missing", "beat": {}, "matches": []}


## Looks up a target beat dictionary from a link reference string (backward-compatible helper).
static func _lookup_link_target(
	target_key: String,
	cur_ch_id: String,
	by_composite: Dictionary,
	by_uid: Dictionary,
	by_node: Dictionary,
	by_chapter_seq: Dictionary,
	by_seq_matches: Dictionary
) -> Dictionary:
	var res: Dictionary = _lookup_link_status(target_key, cur_ch_id, {
		"by_composite": by_composite,
		"by_uid": by_uid,
		"by_node": by_node,
		"by_chapter_seq": by_chapter_seq,
		"by_seq_matches": by_seq_matches
	})
	var found_var: Variant = res.get("beat")
	return found_var if found_var is Dictionary else {}


## Builds a case-insensitive speaker cue map (`lowercased name/slug/alias -> entity_id`).
static func build_character_cue_map(entities: Array[Dictionary]) -> Dictionary:
	var cue_map: Dictionary = {}
	for ent: Dictionary in entities:
		if str(ent.get("type", "")).strip_edges().to_lower() != "character":
			continue
		var eid: String = str(ent.get("id", "")).strip_edges()
		if eid.is_empty():
			continue
		var keys: Array[String] = [
			str(ent.get("display_name", "")).strip_edges().to_lower(),
			str(ent.get("slug", "")).strip_edges().to_lower()
		]
		var aliases_var: Variant = ent.get("aliases")
		if aliases_var is Array:
			for al_var: Variant in (aliases_var as Array):
				keys.append(str(al_var).strip_edges().to_lower())
		for key: String in keys:
			if not key.is_empty() and not cue_map.has(key):
				cue_map[key] = eid
	return cue_map


## Looks up a lowercased Fountain speaker cue (exact or without trailing `(V.O.)` extension).
static func lookup_speaker_cue(cue: String, char_cue_map: Dictionary) -> String:
	var clean_cue: String = cue.strip_edges().to_lower()
	if clean_cue.is_empty():
		return ""
	if char_cue_map.has(clean_cue):
		return str(char_cue_map.get(clean_cue, ""))
	var paren_idx: int = clean_cue.find("(")
	if paren_idx > 0 and clean_cue.ends_with(")"):
		var base_cue: String = clean_cue.substr(0, paren_idx).strip_edges()
		if char_cue_map.has(base_cue):
			return str(char_cue_map.get(base_cue, ""))
	return ""


## Collects dangling entity IDs and unresolved dialogue speaker cues across all scoped beats.
static func _collect_entity_and_speaker_diagnostics(
	beats_out: Array[Dictionary],
	bible_out: Dictionary,
	diagnostics: Dictionary
) -> void:
	var entities: Array[Dictionary] = []
	var ents_var: Variant = bible_out.get("entities")
	if ents_var is Array:
		for item_var: Variant in (ents_var as Array):
			if item_var is Dictionary:
				entities.append(item_var as Dictionary)
	var entity_map: Dictionary = {}
	for ent: Dictionary in entities:
		var eid: String = str(ent.get("id", "")).strip_edges()
		if not eid.is_empty():
			entity_map[eid] = ent
	var char_cue_map: Dictionary = build_character_cue_map(entities)
	var dangling_var: Variant = diagnostics.get("dangling_entity_ids")
	var dangling_out: Array = dangling_var if dangling_var is Array else []
	var speakers_var: Variant = diagnostics.get("unresolved_speakers")
	var speakers_out: Array = speakers_var if speakers_var is Array else []
	for idx: int in range(beats_out.size()):
		var beat: Dictionary = beats_out[idx]
		var beat_uid: String = str(beat.get("beat_uid", "")).strip_edges()
		var seq_code: String = str(beat.get("seq_code", "")).strip_edges()
		var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
		var beat_dangling: Array = []
		var resolved_ents: Array[Dictionary] = resolve_beat_entities(
			beat, entity_map, beat_dangling
		)
		for d_var: Variant in beat_dangling:
			if d_var is Dictionary:
				var d: Dictionary = d_var
				dangling_out.append({
					"beat_index": idx,
					"beat_uid": beat_uid,
					"seq_code": seq_code,
					"chapter_id": ch_id,
					"tag_key": str(d.get("tag_key", "")),
					"entity_id": str(d.get("entity_id", ""))
				})
		var first_cue: String = _extract_first_dialogue_cue(beat)
		if not first_cue.is_empty():
			var matched_eid: String = lookup_speaker_cue(first_cue, char_cue_map)
			if matched_eid.is_empty():
				var tagged_char_count: int = 0
				for ent: Dictionary in resolved_ents:
					if str(ent.get("type", "")).strip_edges().to_lower() == "character":
						tagged_char_count += 1
				if tagged_char_count != 1:
					speakers_out.append({
						"beat_index": idx,
						"beat_uid": beat_uid,
						"seq_code": seq_code,
						"chapter_id": ch_id,
						"speaker_cue": first_cue,
						"reason": "unmatched_speaker_cue"
					})


## Returns the first dialogue block speaker cue on `beat`, or empty string if none.
static func _extract_first_dialogue_cue(beat: Dictionary) -> String:
	var blocks_var: Variant = beat.get("blocks")
	if not (blocks_var is Array):
		return ""
	for blk_var: Variant in (blocks_var as Array):
		if not (blk_var is Dictionary):
			continue
		var blk: Dictionary = blk_var
		if str(blk.get("type", "")) == "dialogue":
			return str(blk.get("character", "")).strip_edges()
	return ""


## Sorts all diagnostic arrays deterministically and computes summary totals.
static func _finalize_diagnostics(diagnostics: Dictionary) -> void:
	var link_sort: Callable = func(a: Dictionary, b: Dictionary) -> bool:
		var ai: int = int(a.get("beat_index", 0))
		var bi: int = int(b.get("beat_index", 0))
		if ai != bi:
			return ai < bi
		var at: String = str(a.get("target", ""))
		var bt: String = str(b.get("target", ""))
		if at != bt:
			return at < bt
		return str(a.get("label", "")) < str(b.get("label", ""))
	for key: String in ["dropped_links", "external_chapter_links", "ambiguous_links"]:
		var arr_var: Variant = diagnostics.get(key)
		if arr_var is Array:
			(arr_var as Array).sort_custom(link_sort)
	var dang_var: Variant = diagnostics.get("dangling_entity_ids")
	if dang_var is Array:
		(dang_var as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ai: int = int(a.get("beat_index", 0))
			var bi: int = int(b.get("beat_index", 0))
			if ai != bi:
				return ai < bi
			var ae: String = str(a.get("entity_id", ""))
			var be: String = str(b.get("entity_id", ""))
			if ae != be:
				return ae < be
			return str(a.get("tag_key", "")) < str(b.get("tag_key", ""))
		)
	var spk_var: Variant = diagnostics.get("unresolved_speakers")
	if spk_var is Array:
		(spk_var as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ai: int = int(a.get("beat_index", 0))
			var bi: int = int(b.get("beat_index", 0))
			if ai != bi:
				return ai < bi
			return str(a.get("speaker_cue", "")) < str(b.get("speaker_cue", ""))
		)
	var dead_var: Variant = diagnostics.get("dead_end_beats")
	if dead_var is Array:
		(dead_var as Array).sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ai: int = int(a.get("beat_index", 0))
			var bi: int = int(b.get("beat_index", 0))
			if ai != bi:
				return ai < bi
			return str(a.get("beat_uid", "")) < str(b.get("beat_uid", ""))
		)
	var c_drop: int = (diagnostics.get("dropped_links", []) as Array).size()
	var c_ext: int = (diagnostics.get("external_chapter_links", []) as Array).size()
	var c_amb: int = (diagnostics.get("ambiguous_links", []) as Array).size()
	var c_dang: int = (diagnostics.get("dangling_entity_ids", []) as Array).size()
	var c_spk: int = (diagnostics.get("unresolved_speakers", []) as Array).size()
	var c_dead: int = (diagnostics.get("dead_end_beats", []) as Array).size()
	var total: int = c_drop + c_ext + c_amb + c_dang + c_spk + c_dead
	diagnostics["summary"] = {
		"dropped_links_count": c_drop,
		"external_chapter_links_count": c_ext,
		"ambiguous_links_count": c_amb,
		"dangling_entity_ids_count": c_dang,
		"unresolved_speakers_count": c_spk,
		"dead_end_beats_count": c_dead,
		"total_warnings": total
	}
	diagnostics["has_warnings"] = total > 0


## Collects normalized chapter metadata filtered by optional `chapter_filter_id`.
static func _collect_chapters(
	project: Dictionary,
	chapter_filter_id: String,
	use_lang: String = "en"
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return out
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", "")).strip_edges()
		if not chapter_filter_id.is_empty() and ch_id != chapter_filter_id:
			continue
		var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
		var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num)).strip_edges()
		var lens_id: String = str(ch.get("craft_lens_id", "none")).strip_edges()
		if lens_id.is_empty():
			lens_id = "none"
		out.append({
			"id": ch_id,
			"chapter_num": ch_num,
			"title": ch_title,
			"mission": str(ch.get("mission", "")).strip_edges(),
			"framework_id": str(ch.get("framework_id", "none")),
			"subtype": str(ch.get("subtype", "")),
			"craft_lens_id": lens_id,
			"story_text": str(ch.get("story_text", "")).strip_edges(),
			"backtracking_mods": _resolve_backtracking_mods(ch.get("backtracking_mods"), use_lang),
			"propp": _extract_chapter_propp(ch.get("propp")),
			"beat_uids": []
		})
	return out


## Extracts normalized chapter Propp morphology (`formula_string`, `moves`, `tokens`).
static func _extract_chapter_propp(propp_var: Variant) -> Dictionary:
	var out: Dictionary = {
		"formula_string": "",
		"moves": [] as Array[Dictionary],
		"tokens": [] as Array[Dictionary]
	}
	if not (propp_var is Dictionary):
		return out
	var src: Dictionary = propp_var
	out["formula_string"] = str(src.get("formula_string", "")).strip_edges()
	out["tokens"] = _extract_propp_tokens(src.get("tokens"))
	var norm_moves: Array[Dictionary] = []
	var moves_var: Variant = src.get("moves")
	if moves_var is Array:
		var moves_arr: Array = moves_var
		for idx: int in range(moves_arr.size()):
			var mv_var: Variant = moves_arr[idx]
			if not (mv_var is Dictionary):
				continue
			var mv: Dictionary = mv_var
			var mv_label: String = str(mv.get("label", "Move %d" % (idx + 1))).strip_edges()
			if mv_label.is_empty():
				mv_label = "Move %d" % (idx + 1)
			norm_moves.append({
				"index": maxi(1, int(mv.get("index", idx + 1))),
				"label": mv_label,
				"tokens": _extract_propp_tokens(mv.get("tokens"))
			})
	out["moves"] = norm_moves
	return out


## Extracts a normalized array of Propp token dictionaries.
static func _extract_propp_tokens(tokens_var: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (tokens_var is Array):
		return out
	var arr: Array = tokens_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var tok: Dictionary = item_var
		var beats_out: Array[int] = []
		var beats_var: Variant = tok.get("beats")
		if beats_var is Array:
			for b_var: Variant in (beats_var as Array):
				var bid: int = int(b_var)
				if bid >= 1 and bid <= 55:
					beats_out.append(bid)
		out.append({
			"raw": str(tok.get("raw", "")),
			"symbol": str(tok.get("symbol", "")),
			"name": str(tok.get("name", "")),
			"subtype_desc": str(tok.get("subtype_desc", "")),
			"beats": beats_out,
			"move_index": maxi(0, int(tok.get("move_index", 0))),
			"move_label": str(tok.get("move_label", "")),
			"repeat": maxi(1, int(tok.get("repeat", 1)))
		})
	return out


## Returns normalized Game Bible entities from a built canonical export `model`.
static func get_model_entities(model: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var bible_var: Variant = model.get("bible")
	if not (bible_var is Dictionary):
		return out
	var bible: Dictionary = bible_var
	var ents_var: Variant = bible.get("entities")
	if not (ents_var is Array):
		return out
	for item_var: Variant in (ents_var as Array):
		if item_var is Dictionary:
			out.append(item_var as Dictionary)
	return out


## Builds an `entity_id -> entity Dictionary` lookup map from a built canonical export `model`.
static func build_entity_map(model: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for ent: Dictionary in get_model_entities(model):
		var eid: String = str(ent.get("id", "")).strip_edges()
		if not eid.is_empty():
			out[eid] = ent
	return out


## Resolves tagged entities on `beat` in canonical type order, optionally recording dangling IDs.
static func resolve_beat_entities(
	beat: Dictionary,
	entity_map: Dictionary,
	dangling_ids_out: Array = []
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tags_var: Variant = beat.get("entity_tags")
	if not (tags_var is Dictionary):
		return out
	var tags: Dictionary = tags_var
	var seen: Dictionary = {}
	var seen_dangling: Dictionary = {}
	for key: String in EntityRegistryCls.TAG_KEYS:
		var ids_var: Variant = tags.get(key)
		if not (ids_var is Array):
			continue
		for id_var: Variant in (ids_var as Array):
			var eid: String = str(id_var).strip_edges()
			if eid.is_empty() or seen.has(eid):
				continue
			if not entity_map.has(eid):
				if not seen_dangling.has(eid):
					seen_dangling[eid] = true
					dangling_ids_out.append({"tag_key": key, "entity_id": eid})
				continue
			var ent_var: Variant = entity_map.get(eid)
			if ent_var is Dictionary:
				seen[eid] = true
				out.append(ent_var as Dictionary)
	return out


## Extracts normalized Game Bible fields (legacy prose + V2 structuralist registries).
static func _extract_bible(project: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"characters": "",
		"world": "",
		"items": "",
		"enemies": "",
		"protagonist": "",
		"gameplay_mechanics": "",
		"tone_constraints": "",
		"strict_user_lore": true,
		"entities": [] as Array[Dictionary],
		"propp_archetypes": _extract_propp_archetypes(null, {}),
		"propp_archetype_links": _extract_propp_archetype_links(null, {})
	}
	var bible_var: Variant = project.get("bible")
	if bible_var is Dictionary:
		var src: Dictionary = bible_var
		for key: String in [
			"characters", "world", "items", "enemies",
			"protagonist", "gameplay_mechanics", "tone_constraints"
		]:
			out[key] = str(src.get(key, "")).strip_edges()
		out["strict_user_lore"] = bool(src.get("strict_user_lore", true))
		var norm_entities: Array[Dictionary] = _extract_bible_entities(project)
		out["entities"] = norm_entities
		var entity_map: Dictionary = ProppArchetypeLinksCls.build_entity_map_from_array(
			norm_entities
		)
		var raw_arch: Variant = src.get("propp_archetypes")
		out["propp_archetypes"] = _extract_propp_archetypes(raw_arch, entity_map)
		out["propp_archetype_links"] = _extract_propp_archetype_links(raw_arch, entity_map)
	return out


## Extracts resolved Propp archetype display names with all 7 canonical keys.
static func _extract_propp_archetypes(
	arch_var: Variant,
	entity_map: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	var src: Dictionary = arch_var if arch_var is Dictionary else {}
	for key: String in PROPP_ARCHETYPE_KEYS:
		out[key] = ProppArchetypeLinksCls.resolve_display_name(
			src.get(key, ""), entity_map
		)
	return out


## Extracts structured Propp archetype link records `{entity_id, entity_slug, display_name, label}`.
static func _extract_propp_archetype_links(
	arch_var: Variant,
	entity_map: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	var src: Dictionary = arch_var if arch_var is Dictionary else {}
	for key: String in PROPP_ARCHETYPE_KEYS:
		var raw_val: Variant = src.get(key, "")
		var parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(raw_val)
		var eid: String = str(parsed.get("entity_id", "")).strip_edges()
		var label: String = str(parsed.get("label", "")).strip_edges()
		var ent: Dictionary = ProppArchetypeLinksCls.resolve_entity(raw_val, entity_map)
		var slug: String = str(ent.get("slug", "")).strip_edges()
		var display_name: String = ProppArchetypeLinksCls.resolve_display_name(
			raw_val, entity_map
		)
		out[key] = {
			"entity_id": eid,
			"entity_slug": slug,
			"display_name": display_name,
			"label": label
		}
	return out


## Extracts normalized entities from `EntityRegistry.get_entities`, protagonists first.
static func _extract_bible_entities(project: Dictionary) -> Array[Dictionary]:
	var protags: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	var raw_entities: Array = EntityRegistryCls.get_entities(project)
	var seen_ids: Dictionary = {}
	for idx: int in range(raw_entities.size()):
		var item_var: Variant = raw_entities[idx]
		if not (item_var is Dictionary):
			continue
		var src: Dictionary = item_var
		var eid: String = str(src.get("id", "")).strip_edges()
		if eid.is_empty() or seen_ids.has(eid):
			eid = "ent_%d" % (idx + 1)
		seen_ids[eid] = true
		var etype: String = str(src.get("type", "character")).strip_edges().to_lower()
		if not EntityRegistryCls.ENTITY_TYPES.has(etype):
			etype = "character"
		var display_name: String = str(src.get("display_name", "")).strip_edges()
		var slug: String = EntityRegistryCls.sanitize_slug(str(src.get("slug", "")))
		if slug.is_empty():
			slug = EntityRegistryCls.sanitize_slug(
				display_name if not display_name.is_empty() else eid
			)
		if slug.is_empty():
			slug = sanitize_identifier(eid, "entity_%d" % (idx + 1))
		if display_name.is_empty():
			display_name = slug
		var is_protag: bool = (
			etype == "character" and bool(src.get("is_protagonist", false))
		)
		var norm: Dictionary = {
			"id": eid,
			"slug": slug,
			"type": etype,
			"display_name": display_name,
			"role": str(src.get("role", "")).strip_edges(),
			"aliases": _to_string_array(src.get("aliases")),
			"summary": str(src.get("summary", "")).strip_edges(),
			"is_protagonist": is_protag
		}
		if is_protag:
			protags.append(norm)
		else:
			others.append(norm)
	protags.append_array(others)
	return protags


## Extracts normalized title-page metadata from `project["script"]["title_page"]`.
static func _extract_title_page(project: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"title": str(project.get("title", "")).strip_edges(),
		"credit": "Written by",
		"author": "",
		"draft_date": ""
	}
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var tp_var: Variant = scr.get("title_page")
		if tp_var is Dictionary:
			var tp: Dictionary = tp_var
			for key: String in ["title", "credit", "author", "draft_date"]:
				var val: String = str(tp.get(key, out[key])).strip_edges()
				out[key] = val
	return out


## Extracts `project["script"]["beat_scripts"]` dictionary safely.
static func _extract_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}


## Extracts trimmed script text for a `chapter_id::beat_uid` key.
static func _get_beat_script_text(beat_scripts: Dictionary, key: String) -> String:
	var entry_var: Variant = beat_scripts.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		return str(entry.get("fountain", entry.get("text", ""))).strip_edges()
	if entry_var != null:
		return str(entry_var).strip_edges()
	return ""


## Resolves KGB beat titles via thread-safe ScreenplayModel cache (falling back to DataStore).
static func _build_kgb_beat_refs(beat_ids: Array[int], use_lang: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bid: int in beat_ids:
		var b_title: String = ScreenplayModelCls._lookup_beat_title(bid, use_lang)
		out.append({"id": bid, "title": b_title})
	return out


## Resolves a human-readable beat title from custom title or KGB beat references.
static func _resolve_display_title(
	custom_title: String,
	kgb_beats: Array[Dictionary],
	use_lang: String
) -> String:
	if not custom_title.is_empty():
		return custom_title
	if not kgb_beats.is_empty():
		var parts: Array[String] = []
		for ref: Dictionary in kgb_beats:
			parts.append("#%d %s" % [int(ref.get("id", 0)), str(ref.get("title", ""))])
		return " + ".join(parts)
	return "Свой бит" if use_lang == "ru" else "Custom Beat"


## Converts an untyped Variant array into a typed `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			out.append(int(item))
	return out


## Converts an untyped Variant array into a typed `Array[String]`.
static func _to_string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			var s: String = str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


## Resolves canonical backtracking modifier IDs via DataStore while passing custom text through.
static func _resolve_backtracking_mods(value: Variant, use_lang: String) -> Array[String]:
	var raw_list: Array[String] = _to_string_array(value)
	if raw_list.is_empty():
		return raw_list
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		var loop: MainLoop = Engine.get_main_loop()
		if loop is SceneTree:
			var tree: SceneTree = loop
			var ds: Node = tree.root.get_node_or_null(^"DataStore")
			if ds != null and ds.has_method(&"resolve_backtracking_mods"):
				var resolved_var: Variant = ds.call(
					&"resolve_backtracking_mods", raw_list, use_lang
				)
				if resolved_var is Array:
					return _to_string_array(resolved_var)
	return raw_list


## Parses a link condition string into a simple boolean flag descriptor or free-text fallback.
## Recognizes `flag`, `!flag`, `! flag`, and `not flag` (ASCII identifier `[A-Za-z_][A-Za-z0-9_]*`).
static func parse_flag_condition(raw_condition: String) -> Dictionary:
	var clean: String = raw_condition.strip_edges()
	var result: Dictionary = {
		"is_empty": clean.is_empty(),
		"is_flag": false,
		"flag": "",
		"negated": false,
		"raw": clean
	}
	if clean.is_empty():
		return result
	var body: String = clean
	var negated: bool = false
	if body.begins_with("!"):
		negated = true
		body = body.substr(1).strip_edges()
	elif body.length() > 3 and body.substr(0, 3).to_lower() == "not":
		var sep: String = body.substr(3, 1)
		if sep == " " or sep == "\t":
			negated = true
			body = body.substr(3).strip_edges()
	if _is_valid_flag_identifier(body):
		result["is_flag"] = true
		result["flag"] = body
		result["negated"] = negated
	return result


## Collects deduplicated simple boolean flag names across all beat links in deterministic order.
static func collect_flag_conditions(model: Dictionary) -> Array[String]:
	var flags: Array[String] = []
	var seen: Dictionary = {}
	var beats_var: Variant = model.get("beats")
	if not (beats_var is Array):
		return flags
	for beat_var: Variant in (beats_var as Array):
		if not (beat_var is Dictionary):
			continue
		var links_var: Variant = (beat_var as Dictionary).get("links")
		if not (links_var is Array):
			continue
		for link_var: Variant in (links_var as Array):
			if not (link_var is Dictionary):
				continue
			var cond_raw: String = str((link_var as Dictionary).get("condition", ""))
			var parsed: Dictionary = parse_flag_condition(cond_raw)
			if bool(parsed.get("is_flag", false)):
				var flag_name: String = str(parsed.get("flag", ""))
				if not flag_name.is_empty() and not seen.has(flag_name):
					seen[flag_name] = true
					flags.append(flag_name)
	return flags


## Returns true if `ident` is a valid ASCII identifier and not a reserved boolean keyword.
static func _is_valid_flag_identifier(ident: String) -> bool:
	if ident.is_empty():
		return false
	var lower: String = ident.to_lower()
	if lower == "true" or lower == "false" or lower == "null" \
			or lower == "and" or lower == "or" or lower == "not":
		return false
	for i: int in range(ident.length()):
		var code: int = ident.unicode_at(i)
		var is_alpha: bool = (
			(code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95
		)
		var is_digit: bool = code >= 48 and code <= 57
		if i == 0:
			if not is_alpha:
				return false
		elif not is_alpha and not is_digit:
			return false
	return true
