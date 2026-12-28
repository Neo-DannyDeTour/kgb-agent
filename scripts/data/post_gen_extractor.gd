## Deterministic post-generation extractor for Fountain drafts, pitches, treatments, and imports.
class_name PostGenExtractor
extends RefCounted

const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Ordered EN/RU scene heading prefixes stripped when extracting clean location names.
const SCENE_PREFIXES: Array[String] = [
	"INT./EXT.", "INT/EXT.", "INT/EXT", "I/E.", "I/E ",
	"ИНТ./НАТ.", "ИНТ/НАТ.", "ИНТ/НАТ",
	"INT.", "EXT.", "EST.", "ИНТ.", "НАТ."
]

## Common EN/RU time-of-day suffixes stripped from Fountain scene headings.
const TIME_SUFFIX_TOKENS: Array[String] = [
	"DAY", "NIGHT", "DAWN", "DUSK", "MORNING", "AFTERNOON", "EVENING", "LATER",
	"CONTINUOUS", "SAME", "SAME TIME", "MOMENTS LATER", "SUNSET", "SUNRISE",
	"FLASHBACK", "PRESENT", "DREAM",
	"ДЕНЬ", "НОЧЬ", "РАССВЕТ", "СУМЕРКИ", "УТРО", "ВЕЧЕР", "ПОЗЖЕ",
	"ПРОДОЛЖЕНИЕ", "ТО ЖЕ ВРЕМЯ", "ЗАКАТ", "ФЛЕШБЭК"
]

## Cyrillic-to-Latin transliteration table used when generating slugs for RU entity names.
const CYRILLIC_MAP: Dictionary = {
	"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "e",
	"ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
	"н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
	"ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch",
	"ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya"
}

static var _rx_beat: RegEx = null
static var _rx_num: RegEx = null
static var _rx_seq: RegEx = null
static var _rx_hash: RegEx = null
static var _rx_id_only: RegEx = null
static var _regex_compile_count: int = 0
static var _extract_from_imported_project_calls: int = 0


## Returns true if `proposals` contains at least one actionable entity, tag, or beat update.
static func has_proposals(proposals: Dictionary) -> bool:
	for key: String in ["new_characters", "new_locations", "beat_entity_tags", "beat_updates"]:
		var arr_var: Variant = proposals.get(key)
		if arr_var is Array and not (arr_var as Array).is_empty():
			return true
	return false


## Extracts character cues, scene locations, and beat entity tags from a single Fountain beat.
static func extract_from_fountain_beat(
	project: Dictionary, beat: Dictionary, fountain_text: String
) -> Dictionary:
	var proposals: Dictionary = _make_empty_proposals(project, "screenplay")
	if fountain_text.strip_edges().is_empty():
		return proposals
	var state: Dictionary = _make_extract_state(project)
	var ch_id: String = str(beat.get("chapter_id", ""))
	var coord: String = str(beat.get("coord", ""))
	var cell: Dictionary = _find_cell_in_chapter_index(state["chapter_index"], ch_id, coord)
	_extract_fountain_into_proposals(fountain_text, beat, cell, state, proposals)
	return proposals


## Extracts per-beat synopsis/pitch candidates and any Fountain entities from Stage 1/3 output.
static func extract_from_narrative_output(
	project: Dictionary,
	chapter_id: String,
	output_text: String,
	mode: String = "story",
	_lang: String = "en"
) -> Dictionary:
	var clean_mode: String = "pitch" if mode == "pitch" else "story"
	var proposals: Dictionary = _make_empty_proposals(project, clean_mode)
	var clean_text: String = output_text.strip_edges()
	if clean_text.is_empty():
		return proposals
	var chapter_index: Dictionary = _build_chapter_index(project)
	if not chapter_index.has(chapter_id):
		return proposals
	var seq: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, chapter_id)
	if seq.is_empty():
		return proposals
	var segments: Array[Dictionary] = segment_narrative_beats(clean_text, seq)
	var beat_updates: Array = proposals["beat_updates"]
	var state: Dictionary = _make_extract_state(project, chapter_index)
	for seg: Dictionary in segments:
		var card_idx: int = int(seg.get("beat_index", -1))
		if card_idx < 0 or card_idx >= seq.size():
			continue
		var card: Dictionary = seq[card_idx]
		var coord: String = str(card.get("coord", ""))
		var cell: Dictionary = _find_cell_in_chapter_index(chapter_index, chapter_id, coord)
		var proposed_notes: String = str(seg.get("body", "")).strip_edges()
		var proposed_title: String = str(seg.get("title", "")).strip_edges()
		if proposed_notes.is_empty() and proposed_title.is_empty():
			continue
		var cur_notes: String = _get_cell_synopsis(cell).strip_edges()
		var cur_title: String = str(cell.get("custom_title", "")).strip_edges()
		if proposed_notes == cur_notes and (proposed_title.is_empty() or proposed_title == cur_title):
			continue
		beat_updates.append({
			"chapter_id": chapter_id,
			"coord": coord,
			"beat_uid": str(card.get("beat_uid", "")),
			"seq_code": str(card.get("seq_code", "")),
			"beat_title": cur_title,
			"current_title": cur_title,
			"current_notes": cur_notes,
			"proposed_title": proposed_title,
			"proposed_notes": proposed_notes,
			"target_field": "synopsis",
			"source_mode": clean_mode
		})
		var beat_ref: Dictionary = {
			"chapter_id": chapter_id,
			"coord": coord,
			"beat_uid": str(card.get("beat_uid", "")),
			"seq_code": str(card.get("seq_code", "")),
			"custom_title": cur_title
		}
		_extract_fountain_into_proposals(proposed_notes, beat_ref, cell, state, proposals)
	return proposals


## Extracts characters, locations, and per-beat entity tags across an imported project.
static func extract_from_imported_project(project: Dictionary) -> Dictionary:
	_extract_from_imported_project_calls += 1
	var proposals: Dictionary = _make_empty_proposals(project, "import")
	var state: Dictionary = _make_extract_state(project)
	var chapter_index: Dictionary = state["chapter_index"]
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, "")
	var script_var: Variant = project.get("script")
	var beat_scripts: Dictionary = {}
	if script_var is Dictionary:
		var bs_var: Variant = (script_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			beat_scripts = bs_var
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var coord: String = str(beat.get("coord", ""))
		var buid: String = str(beat.get("beat_uid", ""))
		var skey: String = "%s::%s" % [ch_id, buid]
		var body: String = str(beat_scripts.get(skey, "")).strip_edges()
		if body.is_empty():
			body = str(beat.get("notes", "")).strip_edges()
		if body.is_empty():
			continue
		var cell: Dictionary = _find_cell_in_chapter_index(chapter_index, ch_id, coord)
		_extract_fountain_into_proposals(body, beat, cell, state, proposals)
	return proposals


## Applies user-approved proposals to `project` in memory; returns mutation counts and `changed`.
static func apply_approved_sync(
	project: Dictionary, proposals: Dictionary, approved: Dictionary
) -> Dictionary:
	var created_entities: Array[Dictionary] = []
	var candidate_to_id: Dictionary = {}
	var existing_lookup: Dictionary = _build_existing_entity_lookup(project)
	var chapter_index: Dictionary = _build_chapter_index(project)
	var tags_added: int = 0
	var beats_updated: int = 0

	var app_chars: Array = _to_dict_array(approved.get("new_characters"))
	var app_locs: Array = _to_dict_array(approved.get("new_locations"))
	for item: Dictionary in app_chars + app_locs:
		var etype: String = str(item.get("type", "character")).strip_edges().to_lower()
		var dname: String = str(item.get("display_name", "")).strip_edges()
		if dname.is_empty():
			continue
		var norm_key: String = _norm_lookup_key(dname)
		var ckey: String = str(item.get("candidate_key", "%s::%s" % [etype, norm_key]))
		if existing_lookup.has(norm_key):
			var ex_ent: Dictionary = existing_lookup[norm_key]
			candidate_to_id[ckey] = str(ex_ent.get("id", ""))
			continue
		var aliases: Array[String] = _to_string_array(item.get("aliases"))
		var slug: String = str(item.get("slug", "")).strip_edges()
		var summary: String = str(item.get("summary", "")).strip_edges()
		var ent: Dictionary = EntityRegistryCls.create_entity(
			project, etype, dname, slug, aliases, summary
		)
		var eid: String = str(ent.get("id", ""))
		candidate_to_id[ckey] = eid
		existing_lookup[norm_key] = ent
		created_entities.append(ent)

	var app_tags: Array = _to_dict_array(approved.get("beat_entity_tags"))
	for tag_item: Dictionary in app_tags:
		var eid: String = str(tag_item.get("entity_id", "")).strip_edges()
		if eid.is_empty():
			var ckey: String = str(tag_item.get("candidate_key", ""))
			eid = str(candidate_to_id.get(ckey, "")).strip_edges()
		if eid.is_empty():
			continue
		var ch_id: String = str(tag_item.get("chapter_id", ""))
		var coord: String = str(tag_item.get("coord", ""))
		var cell: Dictionary = _find_cell_in_chapter_index(chapter_index, ch_id, coord)
		if cell.is_empty():
			continue
		var tag_key: String = str(tag_item.get("tag_key", "character_ids"))
		if _append_entity_tag(cell, tag_key, eid):
			tags_added += 1

	var app_updates: Array = _to_dict_array(approved.get("beat_updates"))
	for upd: Dictionary in app_updates:
		if _apply_beat_update(project, upd, chapter_index):
			beats_updated += 1

	var changed: bool = (
		not created_entities.is_empty() or tags_added > 0 or beats_updated > 0
	)
	return {
		"created_entities": created_entities,
		"tags_added": tags_added,
		"beats_updated": beats_updated,
		"changed": changed,
		"source_mode": str(proposals.get("source_mode", ""))
	}


## Segments EN/RU pitch or treatment prose into per-beat entries matched to `planned_beats`.
static func segment_narrative_beats(
	text: String, planned_beats: Array[Dictionary]
) -> Array[Dictionary]:
	var lines: PackedStringArray = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var beats_index: Dictionary = _build_planned_beats_index(planned_beats)
	var has_tier1: bool = false
	for raw_line: String in lines:
		if not _parse_beat_section_header(raw_line.strip_edges(), beats_index, false).is_empty():
			has_tier1 = true
			break
	var raw_sections: Array[Dictionary] = []
	var cur: Dictionary = {}
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		var hdr: Dictionary = {}
		if has_tier1:
			hdr = _parse_beat_section_header(trimmed, beats_index, false)
		elif not (raw_line.begins_with(" ") or raw_line.begins_with("\t")):
			hdr = _parse_beat_section_header(trimmed, beats_index, true)
		if not hdr.is_empty():
			if not cur.is_empty():
				raw_sections.append(cur)
			cur = {"beat_index": int(hdr["beat_index"]), "title": str(hdr["title"]), "lines": []}
			var inline_body: String = str(hdr.get("inline_body", "")).strip_edges()
			if not inline_body.is_empty():
				(cur["lines"] as Array).append(inline_body)
		elif not cur.is_empty():
			(cur["lines"] as Array).append(raw_line)
	if not cur.is_empty():
		raw_sections.append(cur)

	var out: Array[Dictionary] = []
	var used_indices: Dictionary = {}
	for sec: Dictionary in raw_sections:
		var bidx: int = int(sec.get("beat_index", -1))
		if bidx < 0 or bidx >= planned_beats.size() or used_indices.has(bidx):
			continue
		used_indices[bidx] = true
		var body: String = _join_trimmed_lines(sec.get("lines", []))
		out.append({
			"beat_index": bidx,
			"title": str(sec.get("title", "")).strip_edges(),
			"body": body
		})
	return out


## Extracts a clean location display name from an EN or RU Fountain scene heading.
static func extract_location_name(heading_line: String) -> String:
	var s: String = heading_line.strip_edges()
	if s.is_empty():
		return ""
	var up: String = s.to_upper()
	var stripped: String = s
	var matched_prefix: bool = false
	for prefix: String in SCENE_PREFIXES:
		if up.begins_with(prefix):
			stripped = s.substr(prefix.length()).strip_edges()
			matched_prefix = true
			break
	if not matched_prefix:
		if s.begins_with(".") and not s.begins_with("..") and s.length() > 1:
			stripped = s.substr(1).strip_edges()
		else:
			return ""
	stripped = _strip_time_suffix(stripped)
	return _format_display_name(stripped)


## Generates a valid lowercase `[a-z0-9_]` slug with Cyrillic transliteration fallback.
static func make_candidate_slug(display_name: String, existing_entities: Array) -> String:
	var base: String = EntityRegistryCls.sanitize_slug(display_name)
	if base.is_empty():
		base = EntityRegistryCls.sanitize_slug(_transliterate_cyrillic(display_name))
	if base.is_empty():
		base = "entity"
	return EntityRegistryCls.make_unique_slug(base, existing_entities)


## Creates an empty proposal dictionary carrying `strict_user_lore` from the project Bible.
static func _make_empty_proposals(project: Dictionary, source_mode: String) -> Dictionary:
	var strict_lore: bool = false
	var bible_var: Variant = project.get("bible")
	if bible_var is Dictionary:
		strict_lore = bool((bible_var as Dictionary).get("strict_user_lore", false))
	return {
		"source_mode": source_mode,
		"strict_user_lore": strict_lore,
		"new_characters": [],
		"new_locations": [],
		"beat_entity_tags": [],
		"beat_updates": []
	}


## Generates a unique lowercase `[a-z0-9_]` slug against a `{slug: true}` set.
static func _make_candidate_slug_from_set(display_name: String, used_slugs: Dictionary) -> String:
	var base: String = EntityRegistryCls.sanitize_slug(display_name)
	if base.is_empty():
		base = EntityRegistryCls.sanitize_slug(_transliterate_cyrillic(display_name))
	if base.is_empty():
		base = "entity"
	return EntityRegistryCls.make_unique_slug_from_set(base, used_slugs)


## Initializes deduplication tables and lookup indexes for a single extraction pass.
static func _make_extract_state(project: Dictionary, chapter_index: Dictionary = {}) -> Dictionary:
	var ch_idx: Dictionary = (
		chapter_index if not chapter_index.is_empty() else _build_chapter_index(project)
	)
	var existing_entities: Array = EntityRegistryCls.get_entities(project)
	return {
		"existing_lookup": _build_existing_entity_lookup(project),
		"used_slugs": EntityRegistryCls.build_used_slug_set(existing_entities),
		"chapter_index": ch_idx,
		"cell_tag_sets": {},
		"seen_new_keys": {},
		"seen_beat_tags": {}
	}


## Extracts speakers and scene headings from Fountain text into `proposals` in one AST pass.
static func _extract_fountain_into_proposals(
	fountain_text: String, beat: Dictionary, cell: Dictionary,
	state: Dictionary, proposals: Dictionary
) -> void:
	if fountain_text.strip_edges().is_empty():
		return
	var tokens: Array[Dictionary] = ScreenplayModelCls.parse_fountain_ast(fountain_text)
	var speakers: Array[String] = []
	var seen_speakers: Dictionary = {}
	var locations: Array[String] = []
	var seen_locations: Dictionary = {}
	for tok: Dictionary in tokens:
		var ttype: String = str(tok.get("type", ""))
		if ttype == "scene_heading":
			var loc_name: String = extract_location_name(str(tok.get("text", "")))
			if not loc_name.is_empty() and not seen_locations.has(loc_name):
				seen_locations[loc_name] = true
				locations.append(loc_name)
		elif ttype == "character":
			var raw_sp: String = str(tok.get("text", ""))
			var norm_sp: String = ScreenplayModelCls._normalize_speaker_cue(raw_sp)
			if not norm_sp.is_empty() and not seen_speakers.has(norm_sp):
				seen_speakers[norm_sp] = true
				speakers.append(norm_sp)
	for sp_raw: String in speakers:
		var sp_name: String = _format_display_name(sp_raw)
		_record_entity_candidate("character", sp_name, sp_raw, beat, cell, state, proposals)
	for loc_name: String in locations:
		_record_entity_candidate("location", loc_name, loc_name, beat, cell, state, proposals)


## Deduplicates one extracted entity candidate against existing Bible entries and records tags.
static func _record_entity_candidate(
	etype: String, display_name: String, source_raw: String,
	beat: Dictionary, cell: Dictionary, state: Dictionary, proposals: Dictionary
) -> void:
	if display_name.is_empty():
		return
	var norm_key: String = _norm_lookup_key(display_name)
	var existing_lookup: Dictionary = state["existing_lookup"]
	var matched_ent: Dictionary = {}
	if existing_lookup.has(norm_key):
		matched_ent = existing_lookup[norm_key]
	else:
		var slug_key: String = EntityRegistryCls.sanitize_slug(display_name)
		if not slug_key.is_empty() and existing_lookup.has(slug_key):
			matched_ent = existing_lookup[slug_key]

	var ch_id: String = str(beat.get("chapter_id", ""))
	var coord: String = str(beat.get("coord", ""))
	var buid: String = str(beat.get("beat_uid", ""))
	var seq_code: String = str(beat.get("seq_code", ""))
	var beat_title: String = str(beat.get("custom_title", "")).strip_edges()

	if not matched_ent.is_empty():
		var eid: String = str(matched_ent.get("id", ""))
		var m_type: String = str(matched_ent.get("type", etype))
		var m_tag_key: String = str(EntityRegistryCls.TYPE_TO_TAG_KEY.get(m_type, "character_ids"))
		if _cell_already_has_tag_cached(cell, ch_id, coord, m_tag_key, eid, state):
			return
		var btag_key: String = "%s::%s::id::%s" % [ch_id, coord, eid]
		var seen_tags: Dictionary = state["seen_beat_tags"]
		if seen_tags.has(btag_key):
			return
		seen_tags[btag_key] = true
		(proposals["beat_entity_tags"] as Array).append({
			"chapter_id": ch_id,
			"coord": coord,
			"beat_uid": buid,
			"seq_code": seq_code,
			"beat_title": beat_title,
			"entity_type": m_type,
			"tag_key": m_tag_key,
			"entity_id": eid,
			"candidate_key": "",
			"display_name": str(matched_ent.get("display_name", display_name)),
			"is_new": false
		})
		return

	var ckey: String = "%s::%s" % [etype, norm_key]
	var seen_new: Dictionary = state["seen_new_keys"]
	if not seen_new.has(ckey):
		var used_slugs: Dictionary = state["used_slugs"]
		var slug: String = _make_candidate_slug_from_set(display_name, used_slugs)
		var cand: Dictionary = {
			"candidate_key": ckey,
			"type": etype,
			"display_name": display_name,
			"slug": slug,
			"aliases": [],
			"summary": "",
			"source_raw": source_raw,
			"is_unregistered": true
		}
		seen_new[ckey] = cand
		used_slugs[slug] = true
		var target_key: String = "new_characters" if etype == "character" else "new_locations"
		(proposals[target_key] as Array).append(cand)

	var tag_key: String = str(EntityRegistryCls.TYPE_TO_TAG_KEY.get(etype, "character_ids"))
	var new_btag_key: String = "%s::%s::cand::%s" % [ch_id, coord, ckey]
	var seen_tags2: Dictionary = state["seen_beat_tags"]
	if not coord.is_empty() and not seen_tags2.has(new_btag_key):
		seen_tags2[new_btag_key] = true
		(proposals["beat_entity_tags"] as Array).append({
			"chapter_id": ch_id,
			"coord": coord,
			"beat_uid": buid,
			"seq_code": seq_code,
			"beat_title": beat_title,
			"entity_type": etype,
			"tag_key": tag_key,
			"entity_id": "",
			"candidate_key": ckey,
			"display_name": display_name,
			"is_new": true
		})


## Builds a case-insensitive lookup from entity display_name, aliases, and slug to entity dict.
static func _build_existing_entity_lookup(project: Dictionary) -> Dictionary:
	var lookup: Dictionary = {}
	for item_var: Variant in EntityRegistryCls.get_entities(project):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var dname: String = _norm_lookup_key(str(ent.get("display_name", "")))
		if not dname.is_empty() and not lookup.has(dname):
			lookup[dname] = ent
		var slug: String = str(ent.get("slug", "")).strip_edges().to_lower()
		if not slug.is_empty() and not lookup.has(slug):
			lookup[slug] = ent
		var aliases_var: Variant = ent.get("aliases")
		if aliases_var is Array:
			for a_var: Variant in (aliases_var as Array):
				var alias_key: String = _norm_lookup_key(str(a_var))
				if not alias_key.is_empty() and not lookup.has(alias_key):
					lookup[alias_key] = ent
	return lookup


## Compiles a regular expression once and records the compilation count.
static func _compile_regex(pattern: String) -> RegEx:
	var rx: RegEx = RegEx.new()
	if rx.compile(pattern) == OK:
		_regex_compile_count += 1
		return rx
	return null


## Returns the lazily compiled Beat/Бит section header RegEx.
static func _get_rx_beat() -> RegEx:
	if _rx_beat == null:
		_rx_beat = _compile_regex(
			"^(?:beat|бит)\\s*(#)?(\\d+)(?:\\s*(?:([:.\\-—–\\)])|\\(([^\\)]*)\\))\\s*(.*))?$"
		)
	return _rx_beat


## Returns the lazily compiled numbered heading RegEx.
static func _get_rx_num() -> RegEx:
	if _rx_num == null:
		_rx_num = _compile_regex("^(\\d+)[\\.\\)]\\s+(.+)$")
	return _rx_num


## Returns the lazily compiled embedded SEQ code RegEx.
static func _get_rx_seq() -> RegEx:
	if _rx_seq == null:
		_rx_seq = _compile_regex("(?i)seq\\.\\s*([0-9]+[a-z]?)")
	return _rx_seq


## Returns the lazily compiled embedded `#<id>` RegEx.
static func _get_rx_hash() -> RegEx:
	if _rx_hash == null:
		_rx_hash = _compile_regex("#(\\d+)")
	return _rx_hash


## Returns the lazily compiled ID-only `#<id>` title RegEx.
static func _get_rx_id_only() -> RegEx:
	if _rx_id_only == null:
		_rx_id_only = _compile_regex("^#\\d+$")
	return _rx_id_only


## Builds O(1) lookup tables for `planned_beats` by uppercase `seq_code` and KGB `beat_id`.
static func _build_planned_beats_index(planned_beats: Array[Dictionary]) -> Dictionary:
	var by_seq: Dictionary = {}
	var by_kgb_id: Dictionary = {}
	for i: int in range(planned_beats.size()):
		var beat: Dictionary = planned_beats[i]
		var seq_key: String = str(beat.get("seq_code", "")).strip_edges().to_upper()
		if not seq_key.is_empty() and not by_seq.has(seq_key):
			by_seq[seq_key] = i
		var bids_var: Variant = beat.get("beat_ids")
		if bids_var is Array:
			for b_var: Variant in (bids_var as Array):
				var bid: int = int(b_var)
				if not by_kgb_id.has(bid):
					by_kgb_id[bid] = i
	return {"by_seq": by_seq, "by_kgb_id": by_kgb_id, "count": planned_beats.size()}


## Parses a beat heading line in EN/RU and matches it to an index using `beats_index`.
## Tier 1 headers (`SEQ.`, `Beat`/`Бит`) always match; Tier 2 (`1. ...`) requires `allow_tier2`.
static func _parse_beat_section_header(
	trimmed: String, beats_index: Dictionary, allow_tier2: bool = true
) -> Dictionary:
	if trimmed.is_empty():
		return {}
	var clean: String = trimmed
	while clean.begins_with("#"):
		clean = clean.substr(1).strip_edges()
	clean = clean.trim_prefix("**").trim_prefix("__").strip_edges()
	if clean.ends_with("**"):
		clean = clean.substr(0, clean.length() - 2).strip_edges()
	if clean.ends_with("__"):
		clean = clean.substr(0, clean.length() - 2).strip_edges()
	var lower: String = clean.to_lower()

	# Tier 1, Rule 1: Explicit SEQ. <code> heading.
	if lower.begins_with("seq."):
		var rest: String = clean.substr(4).strip_edges()
		var seq_tok: String = _first_token(rest)
		var idx: int = _match_beat_by_seq_indexed(seq_tok, beats_index)
		if idx >= 0:
			var remainder: String = _strip_leading_separator(rest.substr(seq_tok.length()))
			return _split_header_title_and_body(idx, remainder)

	# Tier 1, Rule 2: Explicit "Beat #N" / "Бит #N" / "Beat N:" / "Beat N (...)" heading.
	var rx_beat: RegEx = _get_rx_beat()
	if rx_beat != null:
		var m: RegExMatch = rx_beat.search(lower)
		if m != null:
			var parsed_beat: Dictionary = _parse_beat_rule_match(clean, m, beats_index)
			if not parsed_beat.is_empty():
				return parsed_beat

	# Tier 2, Rule 3: Numbered list heading "1. ..." / "1) ..." (fallback when no Tier 1 headers).
	if allow_tier2:
		var rx_num: RegEx = _get_rx_num()
		if rx_num != null:
			var m2: RegExMatch = rx_num.search(clean)
			if m2 != null:
				var ordinal: int = int(m2.get_string(1))
				var tail2: String = m2.get_string(2).strip_edges()
				var idx2: int = _match_numbered_heading(ordinal, tail2, beats_index)
				if idx2 >= 0:
					return _split_header_title_and_body(idx2, tail2)

	return {}


## Resolves a matched Rule 2 (`Beat`/`Бит`) header, including parenthetical titles and `#<id>`.
static func _parse_beat_rule_match(
	clean: String, m: RegExMatch, beats_index: Dictionary
) -> Dictionary:
	var has_hash: bool = not m.get_string(1).is_empty()
	var num: int = int(m.get_string(2))
	var paren_start: int = m.get_start(4)
	var rest_start: int = m.get_start(5)
	var after: String = clean.substr(rest_start).strip_edges() if rest_start >= 0 else ""
	if paren_start < 0:
		var idx: int = _match_beat_by_id_or_ordinal(num, has_hash, beats_index)
		return _split_header_title_and_body(idx, after) if idx >= 0 else {}
	var paren_raw: String = clean.substr(paren_start, m.get_end(4) - paren_start)
	var paren_clean: String = paren_raw.replace("**", "").strip_edges()
	var idx_p: int = -1
	if not has_hash and not paren_clean.is_empty():
		var rx_hash: RegEx = _get_rx_hash()
		var mh: RegExMatch = rx_hash.search(paren_clean) if rx_hash != null else null
		if mh != null:
			idx_p = _match_beat_by_kgb_id_indexed(int(mh.get_string(1)), beats_index)
		if idx_p < 0:
			var rx_seq: RegEx = _get_rx_seq()
			var ms: RegExMatch = rx_seq.search(paren_clean) if rx_seq != null else null
			if ms != null:
				idx_p = _match_beat_by_seq_indexed(ms.get_string(1), beats_index)
	if idx_p < 0:
		idx_p = _match_beat_by_id_or_ordinal(num, has_hash, beats_index)
	if idx_p < 0:
		return {}
	var rx_id_only: RegEx = _get_rx_id_only()
	var paren_is_id: bool = (
		paren_clean.is_empty()
		or (rx_id_only != null and rx_id_only.search(paren_clean) != null)
	)
	var clean_after: String = _strip_leading_separator(after.replace("**", "").strip_edges())
	if paren_is_id:
		return _split_header_title_and_body(idx_p, clean_after)
	if clean_after.is_empty():
		return _split_header_title_and_body(idx_p, paren_clean)
	return {"beat_index": idx_p, "title": paren_clean, "inline_body": clean_after}


## Matches a numbered heading by embedded SEQ code, embedded KGB `#id`, or 1-based ordinal.
static func _match_numbered_heading(ordinal: int, tail: String, beats_index: Dictionary) -> int:
	var rx_seq: RegEx = _get_rx_seq()
	if rx_seq != null:
		var ms: RegExMatch = rx_seq.search(tail)
		if ms != null:
			var by_seq: int = _match_beat_by_seq_indexed(ms.get_string(1), beats_index)
			if by_seq >= 0:
				return by_seq
	var rx_hash: RegEx = _get_rx_hash()
	if rx_hash != null:
		var mh: RegExMatch = rx_hash.search(tail)
		if mh != null:
			var by_id: int = _match_beat_by_kgb_id_indexed(int(mh.get_string(1)), beats_index)
			if by_id >= 0:
				return by_id
	var count: int = int(beats_index.get("count", 0))
	if ordinal >= 1 and ordinal <= count:
		return ordinal - 1
	return -1


## Splits a beat heading tail into optional concise title and inline body text.
static func _split_header_title_and_body(beat_idx: int, raw_tail: String) -> Dictionary:
	var tail: String = raw_tail.replace("**", "").strip_edges()
	var title: String = ""
	var inline_body: String = ""
	var best_pos: int = -1
	var best_len: int = 0
	for sep: String in [" — ", " – ", ": "]:
		var pos: int = tail.find(sep)
		if pos > 0 and (best_pos < 0 or pos < best_pos):
			best_pos = pos
			best_len = sep.length()
	if best_pos > 0:
		title = tail.substr(0, best_pos).strip_edges()
		inline_body = tail.substr(best_pos + best_len).strip_edges()
	if title.is_empty():
		if tail.length() <= 64 and not tail.ends_with("."):
			title = tail
		else:
			inline_body = tail
	if title.begins_with("(") and title.ends_with(")") and title.length() >= 2:
		var inner: String = title.substr(1, title.length() - 2).strip_edges()
		if not inner.contains("(") and not inner.contains(")"):
			title = inner
	# Strip leading KGB `#N` prefix from proposed title if it only repeats the beat ID.
	if not title.is_empty():
		var rx_id_only: RegEx = _get_rx_id_only()
		if rx_id_only != null and rx_id_only.search(title) != null:
			title = ""
	return {"beat_index": beat_idx, "title": title, "inline_body": inline_body}


## Matches a beat card by its `seq_code` (case-insensitive) using `beats_index`.
static func _match_beat_by_seq_indexed(seq_code: String, beats_index: Dictionary) -> int:
	var target: String = seq_code.strip_edges().to_upper()
	if target.is_empty():
		return -1
	var by_seq: Dictionary = beats_index["by_seq"]
	return int(by_seq.get(target, -1))


## Matches a beat card containing KGB `beat_id` using `beats_index`.
static func _match_beat_by_kgb_id_indexed(beat_id: int, beats_index: Dictionary) -> int:
	var by_kgb_id: Dictionary = beats_index["by_kgb_id"]
	return int(by_kgb_id.get(beat_id, -1))


## Matches by KGB beat ID first when `#` is present, falling back to 1-based sequence ordinal.
static func _match_beat_by_id_or_ordinal(
	num: int, prefer_kgb_id: bool, beats_index: Dictionary
) -> int:
	if prefer_kgb_id:
		var by_id: int = _match_beat_by_kgb_id_indexed(num, beats_index)
		if by_id >= 0:
			return by_id
	var count: int = int(beats_index.get("count", 0))
	if num >= 1 and num <= count:
		return num - 1
	return _match_beat_by_kgb_id_indexed(num, beats_index)


## Returns the effective card synopsis via `BeatCardColors.get_cell_synopsis` (runtime load).
static func _get_cell_synopsis(cell: Dictionary) -> String:
	var colors_res: Resource = ResourceLoader.load("res://scripts/ui/beat_card_colors.gd")
	if colors_res is GDScript:
		return str((colors_res as GDScript).call(&"get_cell_synopsis", cell))
	if cell.has("synopsis"):
		return str(cell.get("synopsis", ""))
	return str(cell.get("notes", ""))


## Applies one approved beat update to `project` in place.
static func _apply_beat_update(
	project: Dictionary, upd: Dictionary, chapter_index: Dictionary = {}
) -> bool:
	var ch_id: String = str(upd.get("chapter_id", ""))
	var coord: String = str(upd.get("coord", ""))
	var cell: Dictionary = (
		_find_cell_in_chapter_index(chapter_index, ch_id, coord)
		if not chapter_index.is_empty()
		else _find_cell_in_project(project, ch_id, coord)
	)
	if cell.is_empty():
		return false
	var target_field: String = str(upd.get("target_field", "synopsis")).strip_edges().to_lower()
	if target_field == "notes":
		target_field = "synopsis"
	var prop_notes: String = str(upd.get("proposed_notes", "")).strip_edges()
	var prop_title: String = str(upd.get("proposed_title", "")).strip_edges()
	var changed: bool = false
	if (target_field == "synopsis" or target_field == "both") and not prop_notes.is_empty():
		if _get_cell_synopsis(cell).strip_edges() != prop_notes:
			cell["synopsis"] = prop_notes
			changed = true
	if (target_field == "custom_title" or target_field == "both") and not prop_title.is_empty():
		if str(cell.get("custom_title", "")).strip_edges() != prop_title:
			cell["custom_title"] = prop_title
			changed = true
	return changed


## Appends `entity_id` to `cell["entity_tags"][tag_key]` if not already present.
static func _append_entity_tag(cell: Dictionary, tag_key: String, entity_id: String) -> bool:
	var norm_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(cell.get("entity_tags"))
	var arr_var: Variant = norm_tags.get(tag_key)
	if not (arr_var is Array):
		return false
	var arr: Array = arr_var
	if arr.has(entity_id):
		return false
	arr.append(entity_id)
	cell["entity_tags"] = norm_tags
	return true


## Builds `{tag_key: {entity_id: true}}` lookup sets from a beat cell's `entity_tags`.
static func _build_cell_tag_sets(cell: Dictionary) -> Dictionary:
	var norm_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(cell.get("entity_tags"))
	var out: Dictionary = {}
	for key: String in EntityRegistryCls.TAG_KEYS:
		var id_set: Dictionary = {}
		var arr_var: Variant = norm_tags.get(key)
		if arr_var is Array:
			for item_var: Variant in (arr_var as Array):
				var eid: String = str(item_var)
				if not eid.is_empty():
					id_set[eid] = true
		out[key] = id_set
	return out


## Returns true if `cell` already has `entity_id` in `entity_tags[tag_key]`, caching per cell.
static func _cell_already_has_tag_cached(
	cell: Dictionary, ch_id: String, coord: String,
	tag_key: String, entity_id: String, state: Dictionary
) -> bool:
	if cell.is_empty() or entity_id.is_empty():
		return false
	if ch_id.is_empty() and coord.is_empty():
		return _cell_already_has_tag(cell, tag_key, entity_id)
	var cache: Dictionary = state["cell_tag_sets"]
	var cell_key: String = "%s::%s" % [ch_id, coord]
	var tag_sets_var: Variant = cache.get(cell_key)
	var tag_sets: Dictionary
	if tag_sets_var is Dictionary:
		tag_sets = tag_sets_var as Dictionary
	else:
		tag_sets = _build_cell_tag_sets(cell)
		cache[cell_key] = tag_sets
	var key_set_var: Variant = tag_sets.get(tag_key)
	return key_set_var is Dictionary and (key_set_var as Dictionary).has(entity_id)


## Returns true if `cell` already has `entity_id` in `entity_tags[tag_key]`.
static func _cell_already_has_tag(cell: Dictionary, tag_key: String, entity_id: String) -> bool:
	if cell.is_empty() or entity_id.is_empty():
		return false
	var norm_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(cell.get("entity_tags"))
	var arr_var: Variant = norm_tags.get(tag_key)
	return arr_var is Array and (arr_var as Array).has(entity_id)


## Builds a `{chapter_id: chapter_dict}` lookup index once per pass.
static func _build_chapter_index(project: Dictionary) -> Dictionary:
	var index: Dictionary = {}
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return index
	for ch_var: Variant in (chapters_var as Array):
		if ch_var is Dictionary:
			var ch: Dictionary = ch_var
			var ch_id: String = str(ch.get("id", ""))
			if not index.has(ch_id):
				index[ch_id] = ch
	return index


## Finds a beat cell dictionary by `chapter_id` and `coord` using `chapter_index`.
static func _find_cell_in_chapter_index(
	chapter_index: Dictionary, chapter_id: String, coord: String
) -> Dictionary:
	if chapter_id.is_empty() or coord.is_empty():
		return {}
	var ch_var: Variant = chapter_index.get(chapter_id)
	if not (ch_var is Dictionary):
		return {}
	var mat_var: Variant = (ch_var as Dictionary).get("matrix")
	if not (mat_var is Dictionary):
		return {}
	var cells_var: Variant = (mat_var as Dictionary).get("cells")
	if not (cells_var is Dictionary):
		return {}
	var cell_var: Variant = (cells_var as Dictionary).get(coord)
	return cell_var as Dictionary if cell_var is Dictionary else {}


## Finds a chapter dictionary by `chapter_id` inside `project["chapters"]`.
static func _find_chapter(project: Dictionary, chapter_id: String) -> Dictionary:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return {}
	for ch_var: Variant in (chapters_var as Array):
		if ch_var is Dictionary and str((ch_var as Dictionary).get("id", "")) == chapter_id:
			return ch_var as Dictionary
	return {}


## Finds a beat cell dictionary by `chapter_id` and `coord` inside `project`.
static func _find_cell_in_project(
	project: Dictionary, chapter_id: String, coord: String
) -> Dictionary:
	if chapter_id.is_empty() or coord.is_empty():
		return {}
	var ch: Dictionary = _find_chapter(project, chapter_id)
	var mat_var: Variant = ch.get("matrix")
	if not (mat_var is Dictionary):
		return {}
	var cells_var: Variant = (mat_var as Dictionary).get("cells")
	if not (cells_var is Dictionary):
		return {}
	var cell_var: Variant = (cells_var as Dictionary).get(coord)
	return cell_var as Dictionary if cell_var is Dictionary else {}


## Strips trailing `- DAY` / `— НОЧЬ` time-of-day suffixes from a location string.
static func _strip_time_suffix(raw_loc: String) -> String:
	var s: String = raw_loc.strip_edges()
	for sep: String in [" — ", " – ", " - "]:
		var idx: int = s.rfind(sep)
		if idx > 0:
			var suffix: String = s.substr(idx + sep.length()).strip_edges().to_upper()
			if _is_time_suffix(suffix):
				s = s.substr(0, idx).strip_edges()
				break
	return s


## Returns true if `upper_suffix` matches a known EN/RU scene heading time-of-day token.
static func _is_time_suffix(upper_suffix: String) -> bool:
	for tok: String in TIME_SUFFIX_TOKENS:
		if (
			upper_suffix == tok
			or upper_suffix.begins_with(tok + " ")
			or upper_suffix.begins_with(tok + "/")
		):
			return true
	return false


## Formats an uppercase cue or location string into clean title case (EN and RU safe).
static func _format_display_name(raw: String) -> String:
	var clean: String = raw.strip_edges()
	if clean.is_empty():
		return ""
	if clean != clean.to_upper():
		return clean
	var words: PackedStringArray = clean.split(" ", false)
	var out_words: PackedStringArray = PackedStringArray()
	for w: String in words:
		var lower: String = w.to_lower()
		if lower.length() > 0:
			out_words.append(lower.substr(0, 1).to_upper() + lower.substr(1))
	return " ".join(out_words)


## Normalizes a string for case-insensitive entity deduplication.
static func _norm_lookup_key(raw: String) -> String:
	var parts: PackedStringArray = raw.strip_edges().to_lower().split(" ", false)
	return " ".join(parts)


## Transliterates Cyrillic letters to ASCII Latin for readable slug generation.
static func _transliterate_cyrillic(text: String) -> String:
	var low: String = text.to_lower()
	var out: String = ""
	for i: int in range(low.length()):
		var ch: String = low.substr(i, 1)
		out += str(CYRILLIC_MAP.get(ch, ch))
	return out


## Returns the first whitespace/separator-delimited token of `text`.
static func _first_token(text: String) -> String:
	var s: String = text.strip_edges()
	var out: String = ""
	for i: int in range(s.length()):
		var ch: String = s.substr(i, 1)
		if ch in [" ", "\t", "—", "–", "-", ":"]:
			break
		out += ch
	return out


## Strips leading punctuation separators (`—`, `-`, `:`, `|`) from a header remainder.
static func _strip_leading_separator(text: String) -> String:
	var s: String = text.strip_edges()
	for sep: String in ["—", "–", "-", ":", "|"]:
		if s.begins_with(sep):
			s = s.substr(sep.length()).strip_edges()
	return s


## Joins an array of raw lines and strips leading/trailing whitespace.
static func _join_trimmed_lines(lines_arr: Array) -> String:
	var packed: PackedStringArray = PackedStringArray()
	for item: Variant in lines_arr:
		packed.append(str(item))
	return "\n".join(packed).strip_edges()


## Safely extracts an array of dictionaries from a Variant.
static func _to_dict_array(raw_var: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if raw_var is Array:
		for item: Variant in (raw_var as Array):
			if item is Dictionary:
				out.append(item as Dictionary)
	return out


## Safely extracts an array of strings from a Variant.
static func _to_string_array(raw_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw_var is Array:
		for item: Variant in (raw_var as Array):
			var s: String = str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out
