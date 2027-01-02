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

## Deterministic lowercase Russian Cyrillic-to-Latin transliteration table for ASCII slugs.
const CYRILLIC_TRANSLIT: Dictionary = {
	"а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "yo",
	"ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
	"н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
	"ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch",
	"ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya"
}

## Localized uppercase entity type labels for AI prompt formatting in Russian mode.
const RU_ENTITY_TYPE_LABELS: Dictionary = {
	"character": "ПЕРСОНАЖ",
	"location": "ЛОКАЦИЯ",
	"item": "ПРЕДМЕТ",
	"enemy": "ВРАГ"
}

## Propp archetype link helper preload (acyclic).
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Instrumentation counters incremented on entity lookup calls (used by perf/regression tests).
static var _build_entity_map_calls: int = 0
static var _resolve_entity_tags_calls: int = 0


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


## Transliterates lowercase Russian Cyrillic characters to deterministic ASCII Latin sequences.
static func _transliterate_cyrillic(low: String) -> String:
	var out: String = ""
	for i: int in range(low.length()):
		var ch: String = low.substr(i, 1)
		if CYRILLIC_TRANSLIT.has(ch):
			out += str(CYRILLIC_TRANSLIT[ch])
		else:
			out += ch
	return out


## Sanitizes any string into a lowercase `[a-z0-9_]` slug (transliterating Cyrillic first).
static func sanitize_slug(raw: String) -> String:
	var low: String = _transliterate_cyrillic(raw.strip_edges().to_lower())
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


## Builds a `{normalized_slug: true}` set from `entities` (optionally ignoring `exclude_id`).
static func build_used_slug_set(entities: Array, exclude_id: String = "") -> Dictionary:
	var used: Dictionary = {}
	for item_var: Variant in entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var eid: String = str(ent.get("id", "")).strip_edges()
		if not exclude_id.is_empty() and eid == exclude_id:
			continue
		var slug: String = str(ent.get("slug", "")).strip_edges().to_lower()
		if not slug.is_empty():
			used[slug] = true
	return used


## Generates a unique lowercase `[a-z0-9_]` slug not already present in `used_slugs`.
static func make_unique_slug_from_set(base_text: String, used_slugs: Dictionary) -> String:
	var base: String = sanitize_slug(base_text)
	if base.is_empty():
		base = "entity"
	if not used_slugs.has(base):
		return base
	var suffix: int = 2
	while used_slugs.has("%s_%d" % [base, suffix]):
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
			var role: String = str(src.get("role", "")).strip_edges()
			var summary: String = str(src.get("summary", "")).strip_edges()
			var is_protag: bool = (
				etype == "character" and bool(src.get("is_protagonist", false))
			)
			out.append({
				"id": eid,
				"slug": slug,
				"type": etype,
				"display_name": display_name,
				"role": role,
				"aliases": aliases,
				"summary": summary,
				"is_protagonist": is_protag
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
	summary: String = "",
	is_protagonist: bool = false,
	role: String = ""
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
		"role": role.strip_edges(),
		"aliases": clean_aliases,
		"summary": summary.strip_edges(),
		"is_protagonist": clean_type == "character" and is_protagonist
	}
	ents.append(ent)
	return ent


## Returns entities matching `entity_type` with protagonist characters pinned first.
static func get_entities_of_type(project: Dictionary, entity_type: String) -> Array[Dictionary]:
	var clean_type: String = entity_type.strip_edges().to_lower()
	var protags: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for item_var: Variant in get_entities(project):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if str(ent.get("type", "character")) != clean_type:
			continue
		if clean_type == "character" and bool(ent.get("is_protagonist", false)):
			protags.append(ent)
		else:
			others.append(ent)
	protags.append_array(others)
	return protags


## Returns all character entities flagged `is_protagonist == true` inside `bible_or_lore`.
static func get_protagonists(bible_or_lore: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ents_var: Variant = bible_or_lore.get("entities")
	if not (ents_var is Array):
		return out
	for item_var: Variant in (ents_var as Array):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if (
			str(ent.get("type", "character")) == "character"
			and bool(ent.get("is_protagonist", false))
		):
			out.append(ent)
	return out


## Builds an `id -> entity Dictionary` lookup map from `project["bible"]["entities"]`.
static func build_entity_map(project: Dictionary) -> Dictionary:
	_build_entity_map_calls += 1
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
	_resolve_entity_tags_calls += 1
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


## Parses `# <type>:<slug>` tag lines, links or creates stub entities, and returns `entity_tags`.
static func resolve_tag_lines_to_entity_tags(
	project: Dictionary,
	tag_lines: Array
) -> Dictionary:
	var result: Dictionary = make_empty_entity_tags()
	if tag_lines.is_empty():
		return result
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		project["bible"] = {"entities": []}
	var existing_by_type_slug: Dictionary = {}
	for item_var: Variant in get_entities(project):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "")).strip_edges().to_lower()
		var slug: String = sanitize_slug(str(ent.get("slug", "")))
		if not etype.is_empty() and not slug.is_empty():
			var lookup_key: String = "%s::%s" % [etype, slug]
			if not existing_by_type_slug.has(lookup_key):
				existing_by_type_slug[lookup_key] = ent
	for raw_line_var: Variant in tag_lines:
		var trimmed: String = str(raw_line_var).strip_edges()
		if not trimmed.begins_with("#"):
			continue
		var parts: PackedStringArray = trimmed.split("#", false)
		for raw_part: String in parts:
			var token: String = raw_part.strip_edges()
			var colon_idx: int = token.find(":")
			if colon_idx <= 0 or colon_idx >= token.length() - 1:
				continue
			var etype: String = token.substr(0, colon_idx).strip_edges().to_lower()
			if not ENTITY_TYPES.has(etype):
				continue
			var clean_slug: String = sanitize_slug(token.substr(colon_idx + 1).strip_edges())
			if clean_slug.is_empty():
				continue
			var lookup_key: String = "%s::%s" % [etype, clean_slug]
			var eid: String = ""
			if existing_by_type_slug.has(lookup_key):
				var ex_ent: Dictionary = existing_by_type_slug[lookup_key]
				eid = str(ex_ent.get("id", "")).strip_edges()
			else:
				var stub_name: String = _humanize_slug(clean_slug)
				var new_ent: Dictionary = create_entity(project, etype, stub_name, clean_slug)
				existing_by_type_slug[lookup_key] = new_ent
				eid = str(new_ent.get("id", "")).strip_edges()
			if eid.is_empty():
				continue
			var tag_key: String = str(TYPE_TO_TAG_KEY.get(etype, "character_ids"))
			var id_list: Array = result[tag_key]
			if not id_list.has(eid):
				id_list.append(eid)
	return normalize_entity_tags(result)


## Converts an underscore-delimited entity slug into a readable title-cased stub display name.
static func _humanize_slug(slug: String) -> String:
	var words: PackedStringArray = slug.split("_", false)
	var out: PackedStringArray = PackedStringArray()
	for word: String in words:
		if word.is_empty():
			continue
		out.append(word.substr(0, 1).to_upper() + word.substr(1))
	return " ".join(out) if not out.is_empty() else slug


## Hydrates `# <type>:<slug>` tokens from `tag_line` into beat `entity_tags` and project entities.
static func hydrate_entity_tag_line(
	project: Dictionary,
	tag_line: String,
	display_name_hints: Dictionary = {}
) -> Dictionary:
	var tags: Dictionary = make_empty_entity_tags()
	var trimmed: String = tag_line.strip_edges()
	if trimmed.is_empty():
		return tags
	if not (project.get("bible") is Dictionary):
		project["bible"] = {"entities": []}
	var ents: Array = get_entities(project)
	var parts: PackedStringArray = trimmed.split(" ", false)
	var idx: int = 0
	while idx < parts.size():
		var tok: String = parts[idx].strip_edges()
		var pair: String = ""
		if tok == "#" and idx + 1 < parts.size():
			pair = parts[idx + 1].strip_edges()
			idx += 2
		elif tok.begins_with("#") and tok.length() > 1:
			pair = tok.substr(1).strip_edges()
			idx += 1
		else:
			idx += 1
			continue
		var colon: int = pair.find(":")
		if colon <= 0 or colon >= pair.length() - 1:
			continue
		var etype: String = pair.substr(0, colon).strip_edges().to_lower()
		if not ENTITY_TYPES.has(etype):
			continue
		var clean_slug: String = sanitize_slug(pair.substr(colon + 1).strip_edges())
		if clean_slug.is_empty():
			continue
		var matched_id: String = _find_entity_id_by_type_slug(ents, etype, clean_slug)
		if matched_id.is_empty():
			var hint_key: String = "%s:%s" % [etype, clean_slug]
			var dname: String = str(display_name_hints.get(hint_key, "")).strip_edges()
			if dname.is_empty():
				dname = clean_slug.replace("_", " ").capitalize()
			var created: Dictionary = create_entity(project, etype, dname, clean_slug)
			matched_id = str(created.get("id", "")).strip_edges()
		if matched_id.is_empty():
			continue
		var tag_key: String = str(TYPE_TO_TAG_KEY.get(etype, "character_ids"))
		var id_list: Array = tags[tag_key]
		if not id_list.has(matched_id):
			id_list.append(matched_id)
	return normalize_entity_tags(tags)


## Finds an entity ID in `entities` matching `entity_type` and `slug` (case-insensitive).
static func _find_entity_id_by_type_slug(
	entities: Array,
	entity_type: String,
	slug: String
) -> String:
	for item_var: Variant in entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if str(ent.get("type", "")).strip_edges().to_lower() != entity_type:
			continue
		if str(ent.get("slug", "")).strip_edges().to_lower() == slug:
			return str(ent.get("id", "")).strip_edges()
	return ""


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
	removed += clear_propp_archetype_entity_link(project, entity_id)
	return removed


## Refreshes fallback `label` fields on bound Propp archetypes after an entity rename.
static func sync_propp_archetype_labels(project: Dictionary) -> int:
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return 0
	var bible: Dictionary = bible_var
	var arch_var: Variant = bible.get("propp_archetypes")
	if not (arch_var is Dictionary):
		return 0
	var arch: Dictionary = arch_var
	var entity_map: Dictionary = build_entity_map(project)
	var updated: int = 0
	for key: String in ProppArchetypeLinksCls.PROPP_ARCHETYPE_KEYS:
		var parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(arch.get(key))
		var eid: String = str(parsed.get("entity_id", ""))
		if eid.is_empty():
			continue
		var ent_var: Variant = entity_map.get(eid)
		if ent_var is Dictionary:
			var ent: Dictionary = ent_var
			var dname: String = str(ent.get("display_name", "")).strip_edges()
			if not dname.is_empty() and dname != str(parsed.get("label", "")):
				arch[key] = ProppArchetypeLinksCls.make_binding(eid, dname)
				updated += 1
	return updated


## Clears stale `entity_id` links in `propp_archetypes` while keeping readable fallback text.
static func clear_propp_archetype_entity_link(
	project: Dictionary,
	entity_id: String,
	fallback_name: String = ""
) -> int:
	if entity_id.is_empty():
		return 0
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return 0
	var bible: Dictionary = bible_var
	var arch_var: Variant = bible.get("propp_archetypes")
	if not (arch_var is Dictionary):
		return 0
	var arch: Dictionary = arch_var
	var cleared: int = 0
	for key: String in ProppArchetypeLinksCls.PROPP_ARCHETYPE_KEYS:
		var parsed: Dictionary = ProppArchetypeLinksCls.parse_binding(arch.get(key))
		if str(parsed.get("entity_id", "")) != entity_id:
			continue
		var keep_lbl: String = str(parsed.get("label", "")).strip_edges()
		if keep_lbl.is_empty():
			keep_lbl = fallback_name.strip_edges()
		arch[key] = ProppArchetypeLinksCls.make_binding("", keep_lbl)
		cleared += 1
	return cleared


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
	var sources: Array[Array] = [
		["protagonist", "character", true],
		["characters", "character", false],
		["world", "location", false],
		["items", "item", false],
		["enemies", "enemy", false]
	]
	return _seed_from_sources(project, sources, false)


## Migrates legacy V2 prose (`protagonist`, `characters`, `items`, `enemies`) into structured
## `bible["entities"]` cards once when `bible["entities"]` is empty, splitting explicit mechanics
## lines into `bible["gameplay_mechanics"]` without losing data.
static func auto_migrate_bible_prose(project: Dictionary) -> int:
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return 0
	if not get_entities(project).is_empty():
		return 0
	var sources: Array[Array] = [
		["protagonist", "character", true],
		["characters", "character", false],
		["items", "item", false],
		["enemies", "enemy", false]
	]
	return _seed_from_sources(project, sources, true)


## Formats structured protagonist character entities for AI prompt injection.
static func format_protagonists_for_prompt(
	bible_or_lore: Dictionary,
	lang: String = "en"
) -> String:
	var protags: Array[Dictionary] = get_protagonists(bible_or_lore)
	if protags.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var alias_lbl: String = "Псевдонимы" if is_ru else "Aliases"
	var lines: Array[String] = []
	for ent: Dictionary in protags:
		var dname: String = str(ent.get("display_name", "")).strip_edges()
		var slug: String = str(ent.get("slug", "")).strip_edges()
		var role: String = str(ent.get("role", "")).strip_edges()
		var summary: String = str(ent.get("summary", "")).strip_edges()
		var aliases: Array[String] = _normalize_aliases(ent.get("aliases"))
		var line: String = "- ★ %s (#%s)" % [dname, slug]
		if not role.is_empty():
			line += " [%s]" % role
		if not aliases.is_empty():
			line += " | %s: %s" % [alias_lbl, ", ".join(aliases)]
		if not summary.is_empty():
			line += " — %s" % summary
		lines.append(line)
	return "\n".join(lines)


## Returns true when `bible_or_lore["entities"]` has at least one entry of `entity_type`.
static func has_entities_of_type(bible_or_lore: Dictionary, entity_type: String) -> bool:
	var ents_var: Variant = bible_or_lore.get("entities")
	if not (ents_var is Array):
		return false
	var target: String = entity_type.strip_edges().to_lower()
	for item_var: Variant in (ents_var as Array):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if str(ent.get("type", "character")).strip_edges().to_lower() == target:
			return true
	return false


## Formats structured `entities` inside a Bible or merged lore dict for AI prompt injection.
static func format_entities_for_prompt(
	bible_or_lore: Dictionary,
	lang: String = "en",
	exclude_protagonists: bool = false
) -> String:
	var ents_var: Variant = bible_or_lore.get("entities")
	if not (ents_var is Array):
		return ""
	var ents: Array = _sort_array_protagonist_first(ents_var)
	if ents.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var alias_lbl: String = "Псевдонимы" if is_ru else "Aliases"
	var lines: Array[String] = []
	for item_var: Variant in ents:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var raw_type: String = str(ent.get("type", "character")).strip_edges().to_lower()
		var is_protag: bool = (
			raw_type == "character" and bool(ent.get("is_protagonist", false))
		)
		if exclude_protagonists and is_protag:
			continue
		var tag_str: String = ""
		if is_ru:
			var ru_type: String = str(RU_ENTITY_TYPE_LABELS.get(raw_type, raw_type.to_upper()))
			tag_str = "ПЕРСОНАЖ ★ ПРОТАГОНИСТ" if is_protag else ru_type
		else:
			tag_str = "CHARACTER ★ PROTAGONIST" if is_protag else raw_type.to_upper()
		var dname: String = str(ent.get("display_name", "")).strip_edges()
		var slug: String = str(ent.get("slug", "")).strip_edges()
		var role: String = str(ent.get("role", "")).strip_edges()
		var summary: String = str(ent.get("summary", "")).strip_edges()
		var aliases: Array[String] = _normalize_aliases(ent.get("aliases"))
		var line: String = "- [%s] %s (#%s)" % [tag_str, dname, slug]
		if not role.is_empty():
			line += " (%s)" % role
		if not aliases.is_empty():
			line += " | %s: %s" % [alias_lbl, ", ".join(aliases)]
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
	var ents: Array = _sort_array_protagonist_first(ents_var)
	if ents.is_empty():
		return out
	out.append("")
	out.append("### %s" % ("Реестр сущностей" if is_ru else "Entity Registry"))
	for item_var: Variant in ents:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var etype: String = str(ent.get("type", "character"))
		var is_protag: bool = (
			etype == "character" and bool(ent.get("is_protagonist", false))
		)
		var dname: String = str(ent.get("display_name", "")).strip_edges()
		var slug: String = str(ent.get("slug", "")).strip_edges()
		var role: String = str(ent.get("role", "")).strip_edges()
		var summary: String = str(ent.get("summary", "")).strip_edges()
		var aliases: Array[String] = _normalize_aliases(ent.get("aliases"))
		var badge: String = etype
		if is_protag:
			badge = "%s ★ %s" % [etype, "ПРОТАГОНИСТ" if is_ru else "PROTAGONIST"]
		var line: String = "- **[%s]** %s (`#%s:%s`)" % [badge, dname, etype, slug]
		if not role.is_empty():
			line += " [%s]" % role
		if not aliases.is_empty():
			var al_lbl: String = "Псевдонимы" if is_ru else "Aliases"
			line += " _(%s: %s)_" % [al_lbl, ", ".join(aliases)]
		if not summary.is_empty():
			line += " — %s" % summary
		out.append(line)
	return out


## Shared prose seeder supporting protagonist promotion and optional mechanics extraction.
static func _seed_from_sources(
	project: Dictionary,
	sources: Array[Array],
	extract_mechanics: bool
) -> int:
	var bible_var: Variant = project.get("bible")
	if not (bible_var is Dictionary):
		return 0
	var bible: Dictionary = bible_var
	var ents: Array = get_entities(project)
	var by_name: Dictionary = {}
	var by_slug: Dictionary = {}
	for item_var: Variant in ents:
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			by_name[str(ent.get("display_name", "")).strip_edges().to_lower()] = ent
			by_slug[str(ent.get("slug", "")).strip_edges().to_lower()] = ent
	var added: int = 0
	for pair: Array in sources:
		var source_key: String = str(pair[0])
		var etype: String = str(pair[1])
		var mark_protag: bool = bool(pair[2])
		var raw_prose: String = str(bible.get(source_key, "")).strip_edges()
		if raw_prose.is_empty():
			continue
		if extract_mechanics and source_key == "protagonist":
			var split_res: Dictionary = _split_protagonist_and_mechanics(raw_prose)
			raw_prose = str(split_res.get("entities_text", "")).strip_edges()
			var mech_lines_var: Variant = split_res.get("mechanics_lines")
			if mech_lines_var is Array:
				_append_unique_mechanics(bible, mech_lines_var as Array)
			if raw_prose.is_empty():
				continue
		for entry: Dictionary in _parse_prose_entries(raw_prose):
			var dname: String = str(entry.get("name", "")).strip_edges()
			var summary: String = str(entry.get("summary", "")).strip_edges()
			var slug_cand: String = sanitize_slug(dname)
			if dname.is_empty() or slug_cand.is_empty():
				continue
			var low_name: String = dname.to_lower()
			if by_name.has(low_name) or by_slug.has(slug_cand):
				if mark_protag:
					var existing_var: Variant = (
						by_name.get(low_name) if by_name.has(low_name) else by_slug.get(slug_cand)
					)
					if existing_var is Dictionary:
						var ex_ent: Dictionary = existing_var
						if str(ex_ent.get("type", "")) == "character":
							ex_ent["is_protagonist"] = true
				continue
			var created: Dictionary = create_entity(
				project, etype, dname, slug_cand, [], summary, mark_protag
			)
			by_name[low_name] = created
			by_slug[str(created.get("slug", "")).to_lower()] = created
			added += 1
	return added


## Returns a copy of `ents` with protagonist characters placed first, keeping relative order.
static func _sort_array_protagonist_first(ents: Array) -> Array:
	var protags: Array = []
	var others: Array = []
	for item_var: Variant in ents:
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			if (
				str(ent.get("type", "character")) == "character"
				and bool(ent.get("is_protagonist", false))
			):
				protags.append(ent)
				continue
		others.append(item_var)
	protags.append_array(others)
	return protags


## Splits explicit mechanics lines out of legacy `protagonist` prose without losing text.
static func _split_protagonist_and_mechanics(raw_text: String) -> Dictionary:
	var mech_prefixes: Array[String] = [
		"mechanics:", "gameplay mechanics:", "gameplay:", "controls:", "verbs:",
		"abilities:", "tools:", "weapons:", "механики:", "геймплей:", "управление:",
		"оружие:", "инструменты:"
	]
	var entity_lines: Array[String] = []
	var mech_lines: Array[String] = []
	for raw_line: String in raw_text.replace("\r\n", "\n").split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue
		var stripped: String = line
		for bullet: String in ["- ", "* ", "• "]:
			if stripped.begins_with(bullet):
				stripped = stripped.substr(bullet.length()).strip_edges()
				break
		var low: String = stripped.to_lower()
		var is_mech: bool = false
		for pref: String in mech_prefixes:
			if low.begins_with(pref):
				is_mech = true
				break
		if is_mech:
			mech_lines.append(stripped)
		else:
			entity_lines.append(line)
	return {
		"entities_text": "\n".join(entity_lines),
		"mechanics_lines": mech_lines
	}


## Appends extracted mechanics lines to `bible["gameplay_mechanics"]` if not already present.
static func _append_unique_mechanics(bible: Dictionary, mech_lines: Array) -> void:
	var existing: String = str(bible.get("gameplay_mechanics", "")).strip_edges()
	var additions: Array[String] = []
	for m_var: Variant in mech_lines:
		var m_str: String = str(m_var).strip_edges()
		if m_str.is_empty():
			continue
		if not existing.contains(m_str):
			additions.append(m_str)
	if additions.is_empty():
		return
	var joined: String = "\n".join(additions)
	bible["gameplay_mechanics"] = joined if existing.is_empty() else "%s\n%s" % [existing, joined]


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


## Parses `# <type>:<slug>` tag line(s) (String or Array) into deduplicated `{type, slug}` tokens.
static func parse_entity_tag_tokens(raw_lines: Variant) -> Array[Dictionary]:
	var lines: Array[String] = []
	var src_arr: Array = (
		[raw_lines] if raw_lines is String
		else (raw_lines as Array if raw_lines is Array else [])
	)
	for item_var: Variant in src_arr:
		for ln: String in str(item_var).replace("\r\n", "\n").replace("\r", "\n").split("\n", false):
			lines.append(ln)
	var out: Array[Dictionary] = []
	var seen: Dictionary = {}
	for line: String in lines:
		for raw_part: String in line.strip_edges().split("#", false):
			var token: String = raw_part.strip_edges()
			var colon_idx: int = token.find(":")
			if colon_idx <= 0 or colon_idx >= token.length() - 1:
				continue
			var etype: String = token.substr(0, colon_idx).strip_edges().to_lower()
			var slug: String = sanitize_slug(token.substr(colon_idx + 1).strip_edges())
			var key: String = "%s:%s" % [etype, slug]
			if ENTITY_TYPES.has(etype) and not slug.is_empty() and not seen.has(key):
				seen[key] = true
				out.append({"type": etype, "slug": slug})
	return out


## Hydrates `# <type>:<slug>` tag line(s) into normalized `entity_tags`, auto-creating stubs if set.
static func hydrate_entity_tags_from_lines(
	project: Dictionary, raw_tag_lines: Variant, auto_create: bool = true
) -> Dictionary:
	var raw_tags: Dictionary = make_empty_entity_tags()
	var tokens: Array[Dictionary] = parse_entity_tag_tokens(raw_tag_lines)
	if tokens.is_empty():
		return normalize_entity_tags(raw_tags)
	if auto_create and not (project.get("bible") is Dictionary):
		project["bible"] = {"entities": []}
	for tok: Dictionary in tokens:
		var etype: String = str(tok.get("type", ""))
		var slug: String = str(tok.get("slug", ""))
		var tag_key: String = str(TYPE_TO_TAG_KEY.get(etype, ""))
		if tag_key.is_empty():
			continue
		var ent: Dictionary = _find_entity_by_type_and_slug(project, etype, slug)
		if ent.is_empty() and auto_create:
			ent = create_entity(project, etype, _slug_to_display_name(slug), slug)
		var eid: String = str(ent.get("id", "")).strip_edges()
		if not eid.is_empty():
			(raw_tags[tag_key] as Array).append(eid)
	return normalize_entity_tags(raw_tags)


## Finds an existing entity in `project["bible"]["entities"]` matching `entity_type` and `slug`.
static func _find_entity_by_type_and_slug(
	project: Dictionary, entity_type: String, slug: String
) -> Dictionary:
	for item_var: Variant in get_entities(project):
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			if (
				str(ent.get("type", "")).strip_edges().to_lower() == entity_type
				and sanitize_slug(str(ent.get("slug", ""))) == slug
			):
				return ent
	return {}


## Formats an entity slug (`misty_docks`) into a readable stub display name (`Misty Docks`).
static func _slug_to_display_name(slug: String) -> String:
	var words: Array[String] = []
	for part: String in slug.split("_", false):
		if not part.is_empty():
			words.append(part.substr(0, 1).to_upper() + part.substr(1))
	return " ".join(words) if not words.is_empty() else slug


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
