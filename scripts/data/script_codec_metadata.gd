## Versioned (v1) structuralist metadata codec and fallback parsers for script exports/imports.
class_name ScriptCodecMetadata
extends RefCounted

## Supported metadata schema version.
const SCHEMA_VERSION: int = 1

## Wire marker prefix embedded inside Fountain boneyards and Markdown HTML comments.
const MARKER: String = "KGB-META"

## Entity registry leaf preload (acyclic).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Propp archetype links leaf preload (acyclic).
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")


## Builds a v1 project-scope metadata payload (premise and Game Bible).
static func build_project_meta(project: Dictionary) -> Dictionary:
	var bible_var: Variant = project.get("bible")
	var bible_out: Dictionary = {}
	if bible_var is Dictionary:
		var src: Dictionary = bible_var
		for k: String in [
			"characters", "world", "items", "enemies", "protagonist",
			"gameplay_mechanics", "tone_constraints"
		]:
			var v: String = str(src.get(k, ""))
			if not v.is_empty():
				bible_out[k] = v
		bible_out["strict_user_lore"] = bool(src.get("strict_user_lore", true))
		var ents_var: Variant = src.get("entities")
		if ents_var is Array and not (ents_var as Array).is_empty():
			bible_out["entities"] = (ents_var as Array).duplicate(true)
		var arch_var: Variant = src.get("propp_archetypes")
		if arch_var is Dictionary and not (arch_var as Dictionary).is_empty():
			bible_out["propp_archetypes"] = (arch_var as Dictionary).duplicate(true)
	return {
		"v": SCHEMA_VERSION,
		"scope": "project",
		"premise": str(project.get("premise", "")).strip_edges(),
		"bible": bible_out
	}


## Builds a v1 chapter-scope metadata payload with structuralist and matrix layout fields.
static func build_chapter_meta(chapter: Dictionary) -> Dictionary:
	var mat_var: Variant = chapter.get("matrix")
	var mat_out: Dictionary = {}
	if mat_var is Dictionary:
		var mat: Dictionary = mat_var
		mat_out = {
			"act_count": clampi(int(mat.get("act_count", 3)), 1, 5),
			"cols_per_act": clampi(int(mat.get("cols_per_act", 3)), 1, 6),
			"rows": maxi(1, int(mat.get("rows", 4))),
			"deck_source": str(mat.get("deck_source", "kgb")).strip_edges(),
			"target_scene_count": int(mat.get("target_scene_count", 0))
		}
		var counts_var: Variant = mat.get("act_slot_counts")
		if counts_var is Array:
			mat_out["act_slot_counts"] = (counts_var as Array).duplicate(true)
	var propp_var: Variant = chapter.get("propp")
	var propp_out: Dictionary = (
		(propp_var as Dictionary).duplicate(true) if propp_var is Dictionary else {}
	)
	var mods_var: Variant = chapter.get("backtracking_mods")
	var mods_out: Array = (
		(mods_var as Array).duplicate(true) if mods_var is Array else []
	)
	return {
		"v": SCHEMA_VERSION,
		"scope": "chapter",
		"id": str(chapter.get("id", "")).strip_edges(),
		"chapter_num": maxi(1, int(chapter.get("chapter_num", 1))),
		"framework_id": str(chapter.get("framework_id", "none")).strip_edges(),
		"subtype": str(chapter.get("subtype", "")).strip_edges(),
		"craft_lens_id": str(chapter.get("craft_lens_id", "none")).strip_edges(),
		"include_beat_examples": bool(chapter.get("include_beat_examples", false)),
		"mission": str(chapter.get("mission", "")).strip_edges(),
		"backtracking_mods": mods_out,
		"propp": propp_out,
		"matrix": mat_out,
		"story_text": str(chapter.get("story_text", "")),
		"continuity_summary": str(chapter.get("continuity_summary", ""))
	}


## Builds a v1 beat-scope metadata payload from a collected beat entry or raw matrix cell.
static func build_beat_meta(beat_or_cell: Dictionary, explicit_coord: String = "") -> Dictionary:
	var coord: String = (
		explicit_coord.strip_edges()
		if not explicit_coord.strip_edges().is_empty()
		else str(beat_or_cell.get("coord", "")).strip_edges()
	)
	var beat_ids: Array[int] = _extract_int_ids(beat_or_cell.get("beat_ids"))
	var tags: Array[String] = _extract_str_list(beat_or_cell.get("tags"))
	var links: Array[Dictionary] = _extract_links(beat_or_cell.get("links"))
	var choices: Array = sanitize_choices(beat_or_cell.get("choices"))
	var fw_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
		beat_or_cell.get("framework_meta")
	)
	var entity_tags: Dictionary = EntityRegistryCls.normalize_entity_tags(
		beat_or_cell.get("entity_tags")
	)
	var payload: Dictionary = {
		"v": SCHEMA_VERSION,
		"scope": "beat",
		"beat_uid": str(beat_or_cell.get("beat_uid", "")).strip_edges(),
		"coord": coord,
		"act": int(beat_or_cell.get("act", -1)),
		"row": int(beat_or_cell.get("row", -1)),
		"col": int(beat_or_cell.get("col", -1)),
		"seq_code": str(beat_or_cell.get("seq_code", "")).strip_edges(),
		"custom_title": str(beat_or_cell.get("custom_title", "")),
		"beat_ids": beat_ids,
		"synopsis": str(beat_or_cell.get("synopsis", "")),
		"notes": str(beat_or_cell.get("notes", "")),
		"color_tag": str(beat_or_cell.get("color_tag", "")),
		"locked": bool(beat_or_cell.get("locked", false)),
		"is_custom": bool(beat_or_cell.get("is_custom", beat_ids.is_empty())),
		"tags": tags,
		"entity_tags": entity_tags,
		"links": links
	}
	if not fw_meta.is_empty():
		payload["framework_meta"] = fw_meta
	if not choices.is_empty():
		payload["choices"] = choices
	return payload


## Encodes a metadata dictionary as a single-line base64 UTF-8 JSON string.
static func encode_payload(payload: Dictionary) -> String:
	if payload.is_empty():
		return ""
	var json_str: String = JSON.stringify(payload)
	return Marshalls.utf8_to_base64(json_str)


## Decodes a base64 UTF-8 JSON payload if version matches v1; returns `{}` on unknown/bad data.
static func decode_payload(version_str: String, encoded: String) -> Dictionary:
	var ver_clean: String = version_str.strip_edges().to_lower()
	if ver_clean.begins_with("v"):
		ver_clean = ver_clean.substr(1)
	var b64: String = encoded.strip_edges()
	if (
		not ver_clean.is_valid_int()
		or ver_clean.to_int() != SCHEMA_VERSION
		or b64.is_empty()
		or not _is_valid_base64_chars(b64)
	):
		return {}
	var raw_bytes: PackedByteArray = Marshalls.base64_to_raw(b64)
	var json_str: String = raw_bytes.get_string_from_utf8() if not raw_bytes.is_empty() else ""
	if json_str.is_empty():
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(json_str) != OK or not (parser.data is Dictionary):
		return {}
	var parsed: Dictionary = parser.data
	var scope: String = str(parsed.get("scope", "")).strip_edges()
	if int(parsed.get("v", 0)) != SCHEMA_VERSION or not ["project", "chapter", "beat"].has(scope):
		return {}
	return parsed


## Formats a v1 metadata payload as a single-line Fountain boneyard block.
static func format_fountain_boneyard(payload: Dictionary) -> String:
	var b64: String = encode_payload(payload)
	if b64.is_empty():
		return ""
	return "/* %s v%d %s */" % [MARKER, SCHEMA_VERSION, b64]


## Parses a Fountain boneyard line for a `/* KGB-META v1 <b64> */` payload, or `{}`.
static func parse_fountain_boneyard(raw_line: String) -> Dictionary:
	var trimmed: String = raw_line.strip_edges()
	if not trimmed.begins_with("/*") or not trimmed.ends_with("*/") or trimmed.length() < 8:
		return {}
	var inner: String = trimmed.substr(2, trimmed.length() - 4).strip_edges()
	return _parse_marker_inner(inner)


## Formats a v1 metadata payload as a single-line Markdown HTML comment block.
static func format_markdown_comment(payload: Dictionary) -> String:
	var b64: String = encode_payload(payload)
	if b64.is_empty():
		return ""
	return "<!-- %s v%d %s -->" % [MARKER, SCHEMA_VERSION, b64]


## Returns true if `trimmed` is a `<!-- KGB-META ... -->` comment (any version).
static func is_markdown_meta_comment(trimmed: String) -> bool:
	if not trimmed.begins_with("<!--") or not trimmed.ends_with("-->") or trimmed.length() < 10:
		return false
	var inner: String = trimmed.substr(4, trimmed.length() - 7).strip_edges()
	return inner.begins_with(MARKER + " ")


## Parses a Markdown HTML comment line for a `<!-- KGB-META v1 <b64> -->` payload, or `{}`.
static func parse_markdown_comment(raw_line: String) -> Dictionary:
	var trimmed: String = raw_line.strip_edges()
	if not trimmed.begins_with("<!--") or not trimmed.ends_with("-->") or trimmed.length() < 10:
		return {}
	var inner: String = trimmed.substr(4, trimmed.length() - 7).strip_edges()
	return _parse_marker_inner(inner)


## Parses `# <type>:<slug>` tag lines into normalized `entity_tags` resolved against `project`.
static func parse_entity_tag_lines(tag_lines: Array, project: Dictionary = {}) -> Dictionary:
	var tags: Dictionary = EntityRegistryCls.make_empty_entity_tags()
	if tag_lines.is_empty():
		return tags
	var slug_lookup: Dictionary = _build_entity_slug_lookup(project)
	for raw_item: Variant in tag_lines:
		var line: String = str(raw_item).strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("[[") and line.ends_with("]]") and line.length() > 4:
			var note_inner: String = line.substr(2, line.length() - 4).strip_edges()
			if note_inner.to_lower().begins_with("entities:"):
				line = note_inner.substr(9).strip_edges()
		var parts: PackedStringArray = line.split("#", false)
		for raw_part: String in parts:
			var token: String = raw_part.strip_edges()
			var colon_idx: int = token.find(":")
			if colon_idx <= 0 or colon_idx >= token.length() - 1:
				continue
			var etype: String = token.substr(0, colon_idx).strip_edges().to_lower()
			var slug: String = token.substr(colon_idx + 1).strip_edges().to_lower()
			if not EntityRegistryCls.TYPE_TO_TAG_KEY.has(etype) or slug.is_empty():
				continue
			var tag_key: String = str(EntityRegistryCls.TYPE_TO_TAG_KEY[etype])
			var lookup_key: String = "%s:%s" % [etype, slug]
			var resolved_id: String = str(slug_lookup.get(lookup_key, slug))
			var arr: Array = tags[tag_key]
			if not arr.has(resolved_id):
				arr.append(resolved_id)
	return EntityRegistryCls.normalize_entity_tags(tags)


## Extracts fallback positive KGB beat IDs (`#1`, `#12`, etc.) from a visible beat heading string.
static func extract_beat_ids_from_heading(heading: String) -> Array[int]:
	var ids: Array[int] = []
	var text: String = heading.strip_edges()
	if text.is_empty():
		return ids
	var n: int = text.length()
	var i: int = 0
	while i < n:
		if text.substr(i, 1) == "#":
			var prev_ok: bool = (i == 0)
			if not prev_ok:
				var prev_ch: String = text.substr(i - 1, 1)
				prev_ok = prev_ch in [" ", "[", "+", "(", "/", ",", "—", "-", ":"]
			if prev_ok:
				var j: int = i + 1
				var digits: String = ""
				while j < n:
					var c: String = text.substr(j, 1)
					if c >= "0" and c <= "9":
						digits += c
						j += 1
					else:
						break
				var next_ok: bool = (j == n)
				if not next_ok:
					var next_ch: String = text.substr(j, 1)
					next_ok = next_ch in [" ", "]", "+", ")", "/", ",", ":", ".", "—", "-"]
				if not digits.is_empty() and next_ok:
					var bid: int = digits.to_int()
					if bid >= 1 and bid <= 55 and not ids.has(bid):
						ids.append(bid)
				i = j
				continue
		i += 1
	return ids


## Safely normalizes an optional beat `choices` array without mutating source data.
static func sanitize_choices(raw_var: Variant) -> Array:
	var out: Array = []
	if not (raw_var is Array):
		return out
	for item_var: Variant in (raw_var as Array):
		if item_var is Dictionary:
			out.append((item_var as Dictionary).duplicate(true))
		elif item_var != null:
			var s: String = str(item_var).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


## Parses `KGB-META v<N> <b64>` inner text into a decoded v1 dictionary or `{}`.
static func _parse_marker_inner(inner: String) -> Dictionary:
	var prefix: String = MARKER + " "
	if not inner.begins_with(prefix):
		return {}
	var rest: String = inner.substr(prefix.length()).strip_edges()
	var sp_idx: int = rest.find(" ")
	if sp_idx <= 0:
		return {}
	var ver_str: String = rest.substr(0, sp_idx).strip_edges()
	var b64_str: String = rest.substr(sp_idx + 1).strip_edges()
	return decode_payload(ver_str, b64_str)


## Returns true if `s` contains only valid standard Base64 characters.
static func _is_valid_base64_chars(s: String) -> bool:
	for i: int in range(s.length()):
		var code: int = s.unicode_at(i)
		var ok: bool = (
			(code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or (code >= 48 and code <= 57)
			or code == 43
			or code == 47
			or code == 61
		)
		if not ok:
			return false
	return true


## Builds a `"<type>:<slug>" -> entity_id` lookup map from `project["bible"]["entities"]`.
static func _build_entity_slug_lookup(project: Dictionary) -> Dictionary:
	var lookup: Dictionary = {}
	if project.is_empty():
		return lookup
	for item_var: Variant in EntityRegistryCls.get_entities(project):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var eid: String = str(ent.get("id", "")).strip_edges()
		var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
		var slug: String = str(ent.get("slug", "")).strip_edges().to_lower()
		if not eid.is_empty() and not slug.is_empty():
			lookup["%s:%s" % [etype, slug]] = eid
	return lookup


## Extracts positive integer beat IDs from a raw Variant array.
static func _extract_int_ids(raw_var: Variant) -> Array[int]:
	var out: Array[int] = []
	if not (raw_var is Array):
		return out
	for item_var: Variant in (raw_var as Array):
		var bid: int = int(item_var)
		if bid > 0 and not out.has(bid):
			out.append(bid)
	return out


## Extracts deduplicated non-empty trimmed strings from a raw Variant array.
static func _extract_str_list(raw_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (raw_var is Array):
		return out
	for item_var: Variant in (raw_var as Array):
		var s: String = str(item_var).strip_edges()
		if not s.is_empty() and not out.has(s):
			out.append(s)
	return out


## Extracts normalized `{target, label, condition}` dictionaries from a raw Variant array.
static func _extract_links(raw_var: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw_var is Array):
		return out
	for item_var: Variant in (raw_var as Array):
		if item_var is Dictionary:
			var item: Dictionary = item_var
			var target: String = str(
				item.get("target", item.get("target_beat_uid", item.get("to", "")))
			).strip_edges()
			if not target.is_empty():
				out.append({
					"target": target,
					"label": str(item.get("label", item.get("text", ""))).strip_edges(),
					"condition": str(item.get("condition", "")).strip_edges()
				})
		elif item_var != null:
			var target_s: String = str(item_var).strip_edges()
			if not target_s.is_empty():
				out.append({"target": target_s, "label": "", "condition": ""})
	return out
