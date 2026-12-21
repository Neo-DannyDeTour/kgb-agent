# gdlint: ignore = max-public-methods
## Structured Game Bible entity registry, slug validation, prose seeding, and beat tag resolution.
class_name EntityRegistry
extends RefCounted

## Supported Game Bible entity types.
const ENTITY_TYPES: Array[String] = ["character", "location", "item", "enemy"]

## Mapping from entity type to beat `entity_tags` array key.
const TYPE_TO_TAG_KEY: Dictionary = {
	"character": "character_ids",
	"location": "location_ids",
	"item": "item_ids",
	"enemy": "enemy_ids"
}

## Ordered list of typed tag array keys stored in a beat cell's `entity_tags`.
const TAG_KEYS: Array[String] = ["character_ids", "location_ids", "item_ids", "enemy_ids"]


## Returns an empty typed `entity_tags` dictionary for a beat cell.
static func make_empty_entity_tags() -> Dictionary:
	return {
		"character_ids": [],
		"location_ids": [],
		"item_ids": [],
		"enemy_ids": []
	}


## Normalizes raw `entity_tags` into deduplicated string ID arrays for all four entity types.
static func normalize_entity_tags(raw_var: Variant) -> Dictionary:
	var out: Dictionary = make_empty_entity_tags()
	if not (raw_var is Dictionary):
		return out
	var src: Dictionary = raw_var
	for key: String in TAG_KEYS:
		var arr_var: Variant = src.get(key)
		var clean: Array[String] = []
		if arr_var is Array:
			var arr: Array = arr_var
			for item_var: Variant in arr:
				var eid: String = str(item_var).strip_edges()
				if not eid.is_empty() and not clean.has(eid):
					clean.append(eid)
		out[key] = clean
	return out


## Sanitizes any string into a lowercase `[a-z0-9_]` slug.
static func sanitize_slug(raw: String) -> String:
	var low: String = raw.strip_edges().to_lower()
	var buf: String = ""
	var prev_under: bool = false
	for i: int in range(low.length()):
		var ch: String = low.substr(i, 1)
		var is_alnum: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if is_alnum:
			buf += ch
			prev_under = false
		elif not prev_under and not buf.is_empty():
			buf += "_"
			prev_under = true
	return buf.trim_suffix("_")


## Returns true if `slug` is non-empty and contains only lowercase `[a-z0-9_]`.
static func is_valid_slug(slug: String) -> bool:
	if slug.is_empty():
		return false
	for i: int in range(slug.length()):
		var ch: String = slug.substr(i, 1)
		var ok: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_"
		if not ok:
			return false
	return true


## Returns true if another entity in `entities` already uses `slug` (ignoring `exclude_id`).
static func has_duplicate_slug(slug: String, entities: Array, exclude_id: String = "") -> bool:
	var clean: String = slug.strip_edges().to_lower()
	if clean.is_empty():
		return false
	for item_var: Variant in entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var eid: String = str(ent.get("id", "")).strip_edges()
		if not exclude_id.is_empty() and eid == exclude_id:
			continue
		if str(ent.get("slug", "")).strip_edges().to_lower() == clean:
			return true
	return false


## Generates a unique lowercase `[a-z0-9_]` slug not already used in `entities`.
static func make_unique_slug(
	base_text: String,
	entities: Array,
	exclude_id: String = ""
) -> String:
	var base: String = sanitize_slug(base_text)
	if base.is_empty():
		base = "entity"
	if not has_duplicate_slug(base, entities, exclude_id):
		return base
	var suffix: int = 2
	while has_duplicate_slug("%s_%d" % [base, suffix], entities, exclude_id):
		suffix += 1
	return "%s_%d" % [base, suffix]


## Allocates and returns the next immutable entity ID (`ent_<n>`), incrementing `entity_uid_seq`.
static func next_entity_uid(project: Dictionary) -> String:
	var seq: int = maxi(1, int(project.get("entity_uid_seq", 1)))
	project["entity_uid_seq"] = seq + 1
	return "ent_%d" % seq


## Normalizes a raw `bible["entities"]` array and advances `project["entity_uid_seq"]`.
static func normalize_entities(raw_entities: Variant, project: Dictionary) -> Array:
	var out: Array = []
	var seq: int = maxi(1, int(project.get("entity_uid_seq", 1)))
	var seen_ids: Dictionary = {}
	if raw_entities is Array:
		var arr: Array = raw_entities
		for item_var: Variant in arr:
			if not (item_var is Dictionary):
				continue
			var src: Dictionary = item_var
			var eid: String = str(src.get("id", "")).strip_edges()
			if eid.is_empty() or seen_ids.has(eid):
				eid = "ent_%d" % seq
				seq += 1
			else:
				seq = maxi(seq, _extract_ent_seq_num(eid) + 1)
			seen_ids[eid] = true
			var etype: String = str(src.get("type", "character")).strip_edges().to_lower()
			if not ENTITY_TYPES.has(etype):
				etype = "character"
			var display_name: String = str(src.get("display_name", "")).strip_edges()
			var raw_slug: String = str(src.get("slug", "")).strip_edges()
			var slug: String = sanitize_slug(raw_slug)
			if slug.is_empty():
				var seed_base: String = display_name if not display_name.is_empty() else eid
				slug = make_unique_slug(seed_base, out, eid)
			if display_name.is_empty():
				display_name = slug
			var aliases: Array[String] = _normalize_aliases(src.get("aliases"))
			var summary: String = str(src.get("summary", "")).strip_edges()
			out.append({
				"id": eid,
				"slug": slug,
				"type": etype,
				"display_name": display_name,
				"aliases": aliases,
				"summary": summary
			})
	project["entity_uid_seq"] = seq
	return out


## Safely returns the project's `bible["entities"]` array (creating it if absent).
static func get_entities(project: Dictionary) -> Array:
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return []
	var bible: Dictionary = bible_var
	var ents_var: Variant = bible.get("entities")
	if ents_var is Array:
		return ents_var
	var fresh: Array = []
	bible["entities"] = fresh
	return fresh


## Creates, registers, and returns a new entity inside `project["bible"]["entities"]`.
static func create_entity(
	project: Dictionary,
	entity_type: String,
	display_name: String,
	slug: String = "",
	aliases: Array[String] = [],
	summary: String = ""
) -> Dictionary:
	var ents: Array = get_entities(project)
	var clean_type: String = entity_type.strip_edges().to_lower()
	if not ENTITY_TYPES.has(clean_type):
		clean_type = "character"
	var clean_name: String = display_name.strip_edges()
	var eid: String = next_entity_uid(project)
	if clean_name.is_empty():
		clean_name = eid
	var base_slug: String = slug.strip_edges()
	var final_slug: String = make_unique_slug(
		base_slug if not base_slug.is_empty() else clean_name, ents, eid
	)
	var clean_aliases: Array[String] = _normalize_aliases(aliases)
	var ent: Dictionary = {
		"id": eid,
		"slug": final_slug,
		"type": clean_type,
		"display_name": clean_name,
		"aliases": clean_aliases,
		"summary": summary.strip_edges()
	}
	ents.append(ent)
	return ent


## Builds an `id -> entity Dictionary` lookup map from `project["bible"]["entities"]`.
static func build_entity_map(project: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for item_var: Variant in get_entities(project):
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			var eid: String = str(ent.get("id", "")).strip_edges()
			if not eid.is_empty():
				out[eid] = ent
	return out


## Resolves `raw_tags` against `entity_map`, returning tags, slugs, display names, and `#` line.
static func resolve_entity_tags(entity_map: Dictionary, raw_tags: Variant) -> Dictionary:
	var norm_tags: Dictionary = normalize_entity_tags(raw_tags)
	var slugs: Array[String] = []
	var names: Array[String] = []
	var missing_ids: Array[String] = []
	var hash_tags: Array[String] = []
	for key: String in TAG_KEYS:
		var ids_var: Variant = norm_tags.get(key)
		if not (ids_var is Array):
			continue
		var ids_arr: Array = ids_var
		for id_var: Variant in ids_arr:
			var eid: String = str(id_var).strip_edges()
			if eid.is_empty():
				continue
			var ent_var: Variant = entity_map.get(eid)
			if ent_var is Dictionary:
				var ent: Dictionary = ent_var
				var etype: String = str(ent.get("type", "character"))
				var slug: String = str(ent.get("slug", eid))
				var dname: String = str(ent.get("display_name", slug))
				if not slugs.has(slug):
					slugs.append(slug)
				if not names.has(dname):
					names.append(dname)
				var htag: String = "# %s:%s" % [etype, slug]
				if not hash_tags.has(htag):
					hash_tags.append(htag)
			elif not missing_ids.has(eid):
				missing_ids.append(eid)
	return {
		"entity_tags": norm_tags,
		"entity_slugs": slugs,
		"entity_names": names,
		"missing_ids": missing_ids,
		"tag_line": " ".join(hash_tags)
	}


## Finds all beat cells across all chapters that reference `entity_id`.
static func find_referencing_beats(project: Dictionary, entity_id: String) -> Array[Dictionary]:
	var refs: Array[Dictionary] = []
	if entity_id.is_empty():
		return refs
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return refs
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var ch_title: String = str(ch.get("title", "Chapter"))
		var mat_var: Variant = ch.get("matrix")
		if not (mat_var is Dictionary):
			continue
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if not (cells_var is Dictionary):
			continue
		var cells: Dictionary = cells_var
		for coord_var: Variant in cells.keys():
			var cell_var: Variant = cells.get(coord_var)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			if _cell_has_entity_id(cell, entity_id):
				var seq_code: String = str(cell.get("seq_code", "")).strip_edges()
				var title: String = str(cell.get("custom_title", "")).strip_edges()
				refs.append({
					"chapter_id": ch_id,
					"chapter_title": ch_title,
					"coord": str(coord_var),
					"seq_code": seq_code,
					"custom_title": title
				})
	return refs


## Removes `entity_id` from all beat cell `entity_tags` across the project; returns count removed.
static func remove_entity_references(project: Dictionary, entity_id: String) -> int:
	var removed: int = 0
	if entity_id.is_empty():
		return removed
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return removed
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var mat_var: Variant = ch.get("matrix")
		if not (mat_var is Dictionary):
			continue
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if not (cells_var is Dictionary):
			continue
		var cells: Dictionary = cells_var
		for coord_var: Variant in cells.keys():
			var cell_var: Variant = cells.get(coord_var)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			var tags_var: Variant = cell.get("entity_tags")
			if not (tags_var is Dictionary):
				continue
			var tags: Dictionary = tags_var
			for key: String in TAG_KEYS:
				var arr_var: Variant = tags.get(key)
				if arr_var is Array:
					var arr: Array = arr_var
					while arr.has(entity_id):
						arr.erase(entity_id)
						removed += 1
	return removed


## Moves an entity's beat references to the tag array matching `new_type` when its type changes.
static func migrate_entity_type_references(
	project: Dictionary,
	entity_id: String,
	new_type: String
) -> void:
	var target_key: String = str(TYPE_TO_TAG_KEY.get(new_type, "character_ids"))
	var chapters_var: Variant = project.get("chapters")
	if entity_id.is_empty() or not (chapters_var is Array):
		return
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var mat_var: Variant = ch.get("matrix")
		if not (mat_var is Dictionary):
			continue
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if not (cells_var is Dictionary):
			continue
		var cells: Dictionary = cells_var
		for coord_var: Variant in cells.keys():
			var cell_var: Variant = cells.get(coord_var)
			if not (cell_var is Dictionary):
				continue
			var cell: Dictionary = cell_var
			var tags_var: Variant = cell.get("entity_tags")
			if not (tags_var is Dictionary):
				continue
			var tags: Dictionary = tags_var
			var had_ref: bool = false
			for key: String in TAG_KEYS:
				var arr_var: Variant = tags.get(key)
				if arr_var is Array:
					var arr: Array = arr_var
					if arr.has(entity_id):
						had_ref = true
						if key != target_key:
							arr.erase(entity_id)
			if had_ref:
				var t_arr_var: Variant = tags.get(target_key)
				if not (t_arr_var is Array):
					tags[target_key] = [entity_id]
				else:
					var t_arr: Array = t_arr_var
					if not t_arr.has(entity_id):
						t_arr.append(entity_id)


## Seeds structured entities from existing Game Bible prose lines without duplicating entries.
static func seed_entities_from_prose(project: Dictionary) -> int:
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return 0
	var bible: Dictionary = bible_var
	var ents: Array = get_entities(project)
	var existing_names: Dictionary = {}
	for item_var: Variant in ents:
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			existing_names[str(ent.get("display_name", "")).strip_edges().to_lower()] = true
			existing_names[str(ent.get("slug", "")).strip_edges().to_lower()] = true
	var added: int = 0
	var sources: Array[Array] = [
		["protagonist", "character"],
		["characters", "character"],
		["world", "location"],
		["items", "item"],
		["enemies", "enemy"]
	]
	for pair: Array in sources:
		var raw_prose: String = str(bible.get(str(pair[0]), "")).strip_edges()
		if raw_prose.is_empty():
			continue
		var etype: String = str(pair[1])
		for entry: Dictionary in _parse_prose_entries(raw_prose):
			var dname: String = str(entry.get("name", "")).strip_edges()
			var summary: String = str(entry.get("summary", "")).strip_edges()
			var slug_cand: String = sanitize_slug(dname)
			if dname.is_empty() or slug_cand.is_empty():
				continue
			if existing_names.has(dname.to_lower()) or existing_names.has(slug_cand):
				continue
			var created: Dictionary = create_entity(project, etype, dname, slug_cand, [], summary)
			existing_names[dname.to_lower()] = true
			existing_names[str(created.get("slug", "")).to_lower()] = true
			added += 1
	return added


## Formats structured `entities` inside a Bible or merged lore dict for AI prompt injection.
static func format_entities_for_prompt(bible_or_lore: Dictionary) -> String:
	var ents_var: Variant = bible_or_lore.get("entities")
	if not (ents_var is Array):
		return ""
	var ents: Array = ents_var
	if ents.is_empty():
		return ""
	var lines: Array[String] = []
	for item_var: Variant in ents:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "character")).to_upper()
		var dname: String = str(ent.get("display_name", "")).strip_edges()
		var slug: String = str(ent.get("slug", "")).strip_edges()
		var summary: String = str(ent.get("summary", "")).strip_edges()
		var aliases: Array[String] = _normalize_aliases(ent.get("aliases"))
		var line: String = "- [%s] %s (#%s)" % [etype, dname, slug]
		if not aliases.is_empty():
			line += " | Aliases: %s" % ", ".join(aliases)
		if not summary.is_empty():
			line += " — %s" % summary
		lines.append(line)
	return "\n".join(lines)


## Formats structured `bible["entities"]` as Markdown lines for One-Page GDD export.
static func format_entities_for_gdd(bible: Dictionary, is_ru: bool) -> Array[String]:
	var out: Array[String] = []
	var ents_var: Variant = bible.get("entities")
	if not (ents_var is Array):
		return out
	var ents: Array = ents_var
	if ents.is_empty():
		return out
	out.append("")
	out.append("### %s" % ("Реестр сущностей" if is_ru else "Entity Registry"))
	for item_var: Variant in ents:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "character"))
		var dname: String = str(ent.get("display_name", "")).strip_edges()
		var slug: String = str(ent.get("slug", "")).strip_edges()
		var summary: String = str(ent.get("summary", "")).strip_edges()
		var aliases: Array[String] = _normalize_aliases(ent.get("aliases"))
		var line: String = "- **[%s]** %s (`#%s:%s`)" % [etype, dname, etype, slug]
		if not aliases.is_empty():
			var al_lbl: String = "Псевдонимы" if is_ru else "Aliases"
			line += " _(%s: %s)_" % [al_lbl, ", ".join(aliases)]
		if not summary.is_empty():
			line += " — %s" % summary
		out.append(line)
	return out


## Extracts integer suffix from an `ent_<n>` ID, or `0` if non-numeric.
static func _extract_ent_seq_num(eid: String) -> int:
	if not eid.begins_with("ent_"):
		return 0
	var tail: String = eid.substr(4)
	return tail.to_int() if tail.is_valid_int() else 0


## Normalizes raw aliases (Array or comma-separated String) into a deduplicated `Array[String]`.
static func _normalize_aliases(raw_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if raw_var is Array:
		var arr: Array = raw_var
		for item_var: Variant in arr:
			var s: String = str(item_var).strip_edges()
			if not s.is_empty() and not out.has(s):
				out.append(s)
	elif raw_var is String:
		var parts: PackedStringArray = (raw_var as String).split(",")
		for p: String in parts:
			var s: String = p.strip_edges()
			if not s.is_empty() and not out.has(s):
				out.append(s)
	return out


## Returns true if `cell["entity_tags"]` contains `entity_id` in any typed array.
static func _cell_has_entity_id(cell: Dictionary, entity_id: String) -> bool:
	var tags_var: Variant = cell.get("entity_tags")
	if not (tags_var is Dictionary):
		return false
	var tags: Dictionary = tags_var
	for key: String in TAG_KEYS:
		var arr_var: Variant = tags.get(key)
		if arr_var is Array and (arr_var as Array).has(entity_id):
			return true
	return false


## Parses multi-line or comma-separated prose lore into `[{"name", "summary"}]` candidates.
static func _parse_prose_entries(raw_prose: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for raw_line: String in raw_prose.replace("\r\n", "\n").split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue
		for bullet: String in ["- ", "* ", "• "]:
			if line.begins_with(bullet):
				line = line.substr(bullet.length()).strip_edges()
				break
		var sep_res: Dictionary = _split_name_and_summary(line)
		var has_summary: bool = not str(sep_res.get("summary", "")).is_empty()
		if has_summary:
			entries.append(sep_res)
			continue
		if line.contains(","):
			for part: String in line.split(","):
				var clean_part: String = part.strip_edges()
				if not clean_part.is_empty():
					entries.append({"name": clean_part, "summary": ""})
		else:
			entries.append({"name": line, "summary": ""})
	return entries


## Splits a single prose line on `:` / ` — ` / ` - ` into `{name, summary}`.
static func _split_name_and_summary(line: String) -> Dictionary:
	for sep: String in [":", " — ", " - "]:
		var idx: int = line.find(sep)
		if idx > 0:
			var name_part: String = line.substr(0, idx).strip_edges()
			var sum_part: String = line.substr(idx + sep.length()).strip_edges()
			if not name_part.is_empty() and name_part.length() <= 64:
				return {"name": name_part, "summary": sum_part}
	return {"name": line, "summary": ""}
