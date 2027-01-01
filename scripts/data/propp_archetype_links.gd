## Acyclic helpers for Propp archetype entity bindings, sphere tags, and card `framework_meta`.
class_name ProppArchetypeLinks
extends RefCounted

## Canonical ordered keys for Vladimir Propp's 7 character archetypes.
const PROPP_ARCHETYPE_KEYS: Array[String] = [
	"hero", "villain", "donor", "helper", "princess", "dispatcher", "false_hero"
]

## Canonical ordered Stage 1 deck source identifiers (`kgb`, `custom`, and all 10 frameworks).
const SUPPORTED_DECK_SOURCES: Array[String] = [
	"kgb", "custom", "campbell", "propp",
	"harmon", "save_the_cat", "act_structures", "booker",
	"vonnegut", "polti", "aristotle", "borges"
]

## Compact localized badge labels and stage unit words for non-Propp built-in frameworks.
const FRAMEWORK_BADGE_LABELS: Dictionary = {
	"campbell": {
		"en": "Campbell", "ru": "Кэмпбелл",
		"unit_en": "Stage", "unit_ru": "Этап"
	},
	"harmon": {
		"en": "Harmon", "ru": "Хармон",
		"unit_en": "Step", "unit_ru": "Шаг"
	},
	"save_the_cat": {
		"en": "Save the Cat", "ru": "Спасите котика",
		"unit_en": "Beat", "unit_ru": "Бит"
	},
	"act_structures": {
		"en": "Act Structures", "ru": "Акт. структуры",
		"unit_en": "Model", "unit_ru": "Модель"
	},
	"booker": {
		"en": "Booker", "ru": "Букер",
		"unit_en": "Plot", "unit_ru": "Сюжет"
	},
	"vonnegut": {
		"en": "Vonnegut", "ru": "Воннегут",
		"unit_en": "Shape", "unit_ru": "Кривая"
	},
	"polti": {
		"en": "Polti", "ru": "Польти",
		"unit_en": "Situation", "unit_ru": "Ситуация"
	},
	"aristotle": {
		"en": "Aristotle", "ru": "Аристотель",
		"unit_en": "Element", "unit_ru": "Элемент"
	},
	"borges": {
		"en": "Borges", "ru": "Борхес",
		"unit_en": "Cycle", "unit_ru": "Цикл"
	}
}

## Canonical Propp function numbers (1..31, with α=0) for symbol lookup without propp_data.
const SYMBOL_FUNCTION_NUMBERS: Dictionary = {
	"α": 0, "β": 1, "γ": 2, "δ": 3, "ε": 4, "ζ": 5, "η": 6, "θ": 7,
	"A": 8, "a": 8, "B": 9, "C": 10, "↑": 11,
	"D": 12, "d": 12, "E": 13, "F": 14, "f": 14, "G": 15,
	"H": 16, "J": 17, "I": 18, "K": 19, "KF": 19,
	"↓": 20, "Pr": 21, "Rs": 22, "o": 23, "L": 24,
	"M": 25, "N": 26, "Q": 27, "Ex": 28, "T": 29, "U": 30, "W": 31, "w": 31
}

## Canonical sphere-of-action mapping from Propp symbol to archetype role key(s).
const SYMBOL_SPHERE_MAP: Dictionary = {
	"ε": ["villain"],
	"ζ": ["villain"],
	"η": ["villain"],
	"θ": ["villain"],
	"A": ["villain"],
	"a": ["princess"],
	"B": ["dispatcher"],
	"C": ["hero"],
	"↑": ["hero"],
	"D": ["donor"],
	"d": ["donor"],
	"E": ["hero"],
	"F": ["donor"],
	"f": ["donor"],
	"G": ["helper"],
	"H": ["villain", "hero"],
	"J": ["princess", "hero"],
	"I": ["hero", "villain"],
	"K": ["helper"],
	"KF": ["donor", "helper"],
	"↓": ["hero"],
	"Pr": ["villain"],
	"Rs": ["helper"],
	"o": ["hero"],
	"L": ["false_hero"],
	"M": ["princess"],
	"N": ["helper", "hero"],
	"Q": ["princess", "hero"],
	"Ex": ["false_hero"],
	"T": ["helper"],
	"U": ["princess", "false_hero"],
	"W": ["hero", "princess"],
	"w": ["hero", "princess"]
}

## Entity type to beat `entity_tags` array key mapping (mirrors EntityRegistry).
const TYPE_TO_TAG_KEY: Dictionary = {
	"character": "character_ids",
	"location": "location_ids",
	"item": "item_ids",
	"enemy": "enemy_ids"
}


## Parses either a legacy plain string or a structured dict into `{entity_id, label}`.
static func parse_binding(raw_val: Variant) -> Dictionary:
	if raw_val is Dictionary:
		var src: Dictionary = raw_val
		return {
			"entity_id": str(src.get("entity_id", "")).strip_edges(),
			"label": str(src.get("label", "")).strip_edges()
		}
	if raw_val == null:
		return {"entity_id": "", "label": ""}
	return {"entity_id": "", "label": str(raw_val).strip_edges()}


## Normalizes an archetype slot value while preserving legacy strings and structured dicts.
static func normalize_binding(raw_val: Variant) -> Variant:
	if raw_val is Dictionary:
		var parsed: Dictionary = parse_binding(raw_val)
		return {
			"entity_id": str(parsed.get("entity_id", "")),
			"label": str(parsed.get("label", ""))
		}
	if raw_val == null:
		return ""
	return str(raw_val).strip_edges()


## Builds a structured archetype binding dictionary `{entity_id, label}`.
static func make_binding(entity_id: String, label: String) -> Dictionary:
	return {
		"entity_id": entity_id.strip_edges(),
		"label": label.strip_edges()
	}


## Returns the bound entity dictionary from `entity_map`, or `{}` if unbound/missing.
static func resolve_entity(raw_val: Variant, entity_map: Dictionary) -> Dictionary:
	var parsed: Dictionary = parse_binding(raw_val)
	var eid: String = str(parsed.get("entity_id", ""))
	if eid.is_empty():
		return {}
	var ent_var: Variant = entity_map.get(eid)
	return ent_var if ent_var is Dictionary else {}


## Resolves the live display name for an archetype binding, falling back to `label`.
static func resolve_display_name(raw_val: Variant, entity_map: Dictionary) -> String:
	var ent: Dictionary = resolve_entity(raw_val, entity_map)
	if not ent.is_empty():
		var dname: String = str(ent.get("display_name", "")).strip_edges()
		if not dname.is_empty():
			return dname
	var parsed: Dictionary = parse_binding(raw_val)
	return str(parsed.get("label", ""))


## Builds an `id -> entity Dictionary` lookup map from an `entities` Array.
static func build_entity_map_from_array(entities_var: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (entities_var is Array):
		return out
	for item_var: Variant in entities_var as Array:
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			var eid: String = str(ent.get("id", "")).strip_edges()
			if not eid.is_empty():
				out[eid] = ent
	return out


## Returns canonical Propp archetype sphere key(s) for a Propp function `symbol`.
static func get_spheres_for_symbol(symbol: String) -> Array[String]:
	var out: Array[String] = []
	var clean: String = symbol.strip_edges()
	var arr_var: Variant = SYMBOL_SPHERE_MAP.get(clean)
	if arr_var is Array:
		for item_var: Variant in arr_var as Array:
			var s: String = str(item_var).strip_edges()
			if not s.is_empty() and not out.has(s):
				out.append(s)
	return out


## Builds typed `entity_tags` from Propp archetype bindings matching `symbol`'s spheres.
static func build_sphere_entity_tags(symbol: String, bible: Dictionary) -> Dictionary:
	var tags: Dictionary = {
		"character_ids": [],
		"location_ids": [],
		"item_ids": [],
		"enemy_ids": []
	}
	var spheres: Array[String] = get_spheres_for_symbol(symbol)
	if spheres.is_empty():
		return tags
	var arch_var: Variant = bible.get("propp_archetypes")
	if not (arch_var is Dictionary):
		return tags
	var arch: Dictionary = arch_var
	var entity_map: Dictionary = build_entity_map_from_array(bible.get("entities"))
	if entity_map.is_empty():
		return tags
	for sphere_key: String in spheres:
		var ent: Dictionary = resolve_entity(arch.get(sphere_key), entity_map)
		if ent.is_empty():
			continue
		var eid: String = str(ent.get("id", "")).strip_edges()
		var etype: String = str(ent.get("type", "character")).strip_edges().to_lower()
		var tag_key: String = str(TYPE_TO_TAG_KEY.get(etype, "character_ids"))
		var arr: Array = tags[tag_key]
		if not eid.is_empty() and not arr.has(eid):
			arr.append(eid)
	return tags


## Returns the canonical Propp function number (`0..31`) for `symbol`, or `-1` if unknown.
static func get_symbol_number(symbol: String) -> int:
	var clean: String = symbol.strip_edges()
	if SYMBOL_FUNCTION_NUMBERS.has(clean):
		return int(SYMBOL_FUNCTION_NUMBERS[clean])
	return -1


## Normalizes immutable card `framework_meta` into all 7 canonical fields, or `{}` if empty.
static func normalize_framework_meta(raw_var: Variant) -> Dictionary:
	if not (raw_var is Dictionary):
		return {}
	var src: Dictionary = raw_var
	var fw_id: String = str(src.get("framework_id", "")).strip_edges().to_lower()
	if fw_id.is_empty():
		return {}
	return {
		"framework_id": fw_id,
		"stage_id": str(src.get("stage_id", "")).strip_edges(),
		"propp_symbol": str(src.get("propp_symbol", "")).strip_edges(),
		"propp_subtype": str(src.get("propp_subtype", "")).strip_edges(),
		"move_index": maxi(0, int(src.get("move_index", 0))),
		"move_label": str(src.get("move_label", "")).strip_edges(),
		"repeat": maxi(1, int(src.get("repeat", 1)))
	}


## Copies normalized `framework_meta` from `src` onto `dst` if non-empty.
static func copy_framework_meta(src: Dictionary, dst: Dictionary) -> void:
	var norm: Dictionary = normalize_framework_meta(src.get("framework_meta"))
	if not norm.is_empty():
		dst["framework_meta"] = norm


## Formats a compact localized EN/RU badge string from a card's `framework_meta`.
static func format_framework_badge(meta_var: Variant, lang: String = "en") -> String:
	var meta: Dictionary = normalize_framework_meta(meta_var)
	if meta.is_empty():
		return ""
	var is_ru: bool = (lang == "ru")
	var fw_id: String = str(meta.get("framework_id", ""))
	if fw_id == "propp":
		return _format_propp_badge(meta, is_ru)
	if FRAMEWORK_BADGE_LABELS.has(fw_id):
		return _format_indexed_framework_badge(fw_id, meta, is_ru)
	var stage_id: String = str(meta.get("stage_id", ""))
	return "%s • %s" % [fw_id.capitalize(), stage_id] if not stage_id.is_empty() else fw_id


## Formats a Propp card badge (e.g. `Propp • Move 1 • A⁹ ×3`).
static func _format_propp_badge(meta: Dictionary, is_ru: bool) -> String:
	var parts: Array[String] = ["Пропп" if is_ru else "Propp"]
	var mv_lbl: String = str(meta.get("move_label", ""))
	if not mv_lbl.is_empty():
		parts.append(mv_lbl)
	var sub: String = str(meta.get("propp_subtype", ""))
	var sym: String = str(meta.get("propp_symbol", ""))
	var rep: int = int(meta.get("repeat", 1))
	var tok_s: String = sub if not sub.is_empty() else sym
	if not tok_s.is_empty():
		if rep > 1:
			tok_s += " ×%d" % rep
		parts.append(tok_s)
	return " • ".join(parts)


## Formats a compact localized badge for indexed frameworks (e.g. `Harmon • Step 1`).
static func _format_indexed_framework_badge(
	fw_id: String,
	meta: Dictionary,
	is_ru: bool
) -> String:
	var spec: Dictionary = FRAMEWORK_BADGE_LABELS[fw_id]
	var fw_lbl: String = str(spec.get("ru" if is_ru else "en", fw_id.capitalize()))
	var stage_id: String = str(meta.get("stage_id", ""))
	if stage_id.is_empty():
		return fw_lbl
	var prefix: String = "%s_" % fw_id
	var num_s: String = stage_id.trim_prefix(prefix)
	if not num_s.is_empty() and num_s.is_valid_int():
		var unit: String = str(spec.get("unit_ru" if is_ru else "unit_en", "Stage"))
		return "%s • %s %s" % [fw_lbl, unit, num_s]
	return "%s • %s" % [fw_lbl, num_s if not num_s.is_empty() else stage_id]
