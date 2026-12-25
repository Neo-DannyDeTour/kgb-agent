# gdlint: ignore = max-public-methods
## Data-driven validation rules for StructuralValidator (10 frameworks, decks, Propp, craft, lore).
extends RefCounted

## Preloaded helpers kept acyclic and free of autoload dependencies for headless tests.
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
const FrameworkCompilerCls = preload("res://scripts/ai/framework_prompt_compiler.gd")
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Bilingual EN/RU pairs for the 12-stage Campbell/Vogler deck (avoids autoload preload chain).
const CAMPBELL_12_BILINGUAL: Array[Array] = [
	["Ordinary World", "Обычный мир"],
	["Call to Adventure", "Зов к приключению"],
	["Refusal of the Call", "Отказ от зова"],
	["Meeting the Mentor", "Встреча с наставником"],
	["Crossing the First Threshold", "Пересечение первого порога"],
	["Tests, Allies, and Enemies", "Испытания, союзники и враги"],
	["Approach to the Inmost Cave", "Приближение к сокровенной пещере"],
	["The Ordeal", "Главное испытание"],
	["Reward (Seizing the Sword)", "Награда (Меч)"],
	["The Road Back", "Дорога назад"],
	["The Resurrection", "Воскресение"],
	["Return with the Elixir", "Возвращение с эликсиром"]
]

## Abstract/telling English phrases flagged when a Formalist or Shklovsky craft lens is active.
const ABSTRACT_PHRASES_EN: Array[String] = [
	"feels like",
	"suddenly realizes",
	"is filled with",
	"a sense of",
	"seems to be",
	"very atmospheric",
	"emotional weight",
	"inner turmoil",
	"starts to feel",
	"it becomes clear",
	"overwhelming sense of",
	"deeply symbolic"
]

## Abstract/telling Russian phrases flagged when a Formalist or Shklovsky craft lens is active.
const ABSTRACT_PHRASES_RU: Array[String] = [
	"чувствует, что",
	"внезапно понимает",
	"наполняется",
	"ощущение того",
	"кажется, что",
	"мрачная атмосфера",
	"внутренняя борьба",
	"эмоциональный накал",
	"становится ясно",
	"глубокий символизм"
]

## Standard Fountain transition suffixes excluded from uppercase character cue detection.
const TRANSITION_SUFFIXES: Array[String] = ["TO:", "IN:", "OUT:", "BLACK.", "WHITE."]

## Cached JSON data and derived framework anchor term groups for < 50 ms offline validation.
static var _frameworks_cache: Dictionary = {}
static var _propp_cache: Dictionary = {}
static var _fw_terms_cache: Dictionary = {}
static var _rx_cache: Dictionary = {}


## Strips inline `<think>...</think>` blocks (and unclosed trailing `<think>`) before validation.
static func strip_think_blocks(text: String) -> String:
	if text.is_empty():
		return ""
	var low: String = text.to_lower()
	if not low.contains("<think"):
		return text
	var rx_closed: RegEx = _get_regex("(?is)<think\\b[^>]*>.*?</think>")
	var out: String = rx_closed.sub(text, "", true) if rx_closed != null else text
	var rx_open: RegEx = _get_regex("(?is)<think\\b[^>]*>.*$")
	if rx_open != null and out.to_lower().contains("<think"):
		out = rx_open.sub(out, "", true)
	return out


## Returns true when `lower_text` contains `phrase` bounded by non-letter/digit characters.
static func contains_phrase(lower_text: String, phrase: String) -> bool:
	var low_p: String = phrase.strip_edges().to_lower()
	if low_p.is_empty() or not lower_text.contains(low_p):
		return false
	var key: String = "b:" + low_p
	var rx: RegEx = _get_regex_by_key(
		key, "(?<![\\p{L}\\p{N}_])%s(?![\\p{L}\\p{N}_])" % escape_regex(low_p)
	)
	if rx == null:
		return true
	return rx.search(lower_text) != null


## Escapes regex metacharacters in a literal phrase string.
static func escape_regex(literal: String) -> String:
	var special: String = "\\.^$|?*+()[]{}"
	var out: String = ""
	for i: int in range(literal.length()):
		var ch: String = literal.substr(i, 1)
		out += ("\\" + ch) if special.contains(ch) else ch
	return out


## Checks bilingual EN/RU framework anchor terms derived from `data/frameworks.json` for all 10 IDs.
static func check_framework_terms(
	lower_text: String,
	framework_id: String,
	subtype: String = "",
	frameworks_override: Dictionary = {}
) -> Array[String]:
	var fw_key: String = framework_id.to_lower().strip_edges()
	var empty_out: Array[String] = []
	if fw_key.is_empty() or fw_key == "none" or fw_key == "random":
		return empty_out
	if not FrameworkCompilerCls.LIST_KEYS.has(fw_key):
		return empty_out
	var fw_data: Dictionary = (
		frameworks_override if not frameworks_override.is_empty() else _load_frameworks_json()
	)
	var groups: Array[Dictionary] = _get_framework_anchor_groups(
		fw_key, fw_data, not frameworks_override.is_empty()
	)
	if groups.is_empty():
		return empty_out

	var clean_sub: String = subtype.strip_edges()
	if clean_sub.to_lower() == "none" or clean_sub.to_lower() == "random":
		clean_sub = ""
	if not clean_sub.is_empty():
		var focused: Dictionary = _find_subtype_group(groups, clean_sub)
		if not focused.is_empty():
			var sub_missing: Array[String] = [str(focused.get("label", clean_sub))]
			return empty_out if _group_matches(lower_text, focused) else sub_missing

	var matched_count: int = 0
	var missing_labels: Array[String] = []
	for g: Dictionary in groups:
		if _group_matches(lower_text, g):
			matched_count += 1
		elif missing_labels.size() < 6:
			missing_labels.append(str(g.get("label", "")))
	return empty_out if matched_count >= mini(2, groups.size()) else missing_labels


## Evaluates beat coverage across KGB beat IDs (`1..55`) and non-KGB custom/Campbell/Propp cards.
static func check_beat_coverage(
	lower_text: String,
	planned_beats: Array[Dictionary]
) -> Dictionary:
	var kgb_ids: Array[int] = []
	var covered_kgb: Array[int] = []
	var missing_kgb: Array[int] = []
	var card_targets: Array[Dictionary] = []
	var seen_card_keys: Dictionary = {}

	for row: Dictionary in planned_beats:
		var row_ids: Array[int] = _extract_kgb_ids(row)
		if not row_ids.is_empty():
			for bid: int in row_ids:
				if not kgb_ids.has(bid):
					kgb_ids.append(bid)
			continue
		var card: Dictionary = _build_non_kgb_card_target(row)
		if not card.is_empty():
			var ckey: String = str(card.get("key", ""))
			if not seen_card_keys.has(ckey):
				seen_card_keys[ckey] = true
				card_targets.append(card)

	for bid: int in kgb_ids:
		if text_mentions_beat_id(lower_text, bid):
			covered_kgb.append(bid)
		else:
			missing_kgb.append(bid)

	var covered_cards: int = 0
	var missing_card_labels: Array[String] = []
	for card: Dictionary in card_targets:
		if _card_matches_text(lower_text, card):
			covered_cards += 1
		else:
			missing_card_labels.append(str(card.get("label", "")))

	return {
		"planned_count": kgb_ids.size() + card_targets.size(),
		"covered_count": covered_kgb.size() + covered_cards,
		"planned_kgb_ids": kgb_ids,
		"covered_kgb_ids": covered_kgb,
		"missing_kgb_ids": missing_kgb,
		"missing_card_labels": missing_card_labels
	}


## Returns true if `lower_text` references KGB beat ID `bid` (e.g. `#12`, `Beat 12`, `Бит 12`).
static func text_mentions_beat_id(lower_text: String, bid: int) -> bool:
	var num_s: String = str(bid)
	if not lower_text.contains(num_s):
		return false
	var rx: RegEx = _get_regex_by_key(
		"bid:%d" % bid,
		"(?:(?<!\\d)#%d(?!\\d)|(?<![\\p{L}\\p{N}_])(?:beat|бит)\\s*#?%d(?!\\d))" % [bid, bid]
	)
	if rx == null:
		return lower_text.contains("#%d" % bid)
	return rx.search(lower_text) != null


## Validates active Propp formula moves/tokens and bound `propp_archetypes` against `lower_text`.
static func check_propp_constraints(
	lower_text: String,
	raw_text: String,
	context: Dictionary
) -> Dictionary:
	var missing_moves: Array[String] = []
	var missing_archetypes: Array[String] = []
	var covered_moves: int = 0
	var total_moves: int = 0

	var propp_var: Variant = context.get("propp")
	if propp_var is Dictionary and not (propp_var as Dictionary).is_empty():
		var tokens: Array[Dictionary] = _collect_propp_tokens(propp_var as Dictionary)
		total_moves = tokens.size()
		var fn_lookup: Dictionary = _get_propp_function_lookup()
		for tok: Dictionary in tokens:
			if _propp_token_matches(lower_text, raw_text, tok, fn_lookup):
				covered_moves += 1
			else:
				var lbl: String = _format_propp_token_label(tok)
				if not lbl.is_empty() and not missing_moves.has(lbl):
					missing_moves.append(lbl)

	var arch_var: Variant = context.get("propp_archetypes")
	if total_moves > 0 and arch_var is Dictionary:
		var arch: Dictionary = arch_var
		var entity_map: Dictionary = _index_entities(_extract_entities_array(context))
		for role_key: String in [
			"hero", "villain", "donor", "helper", "princess", "dispatcher", "false_hero"
		]:
			var raw_binding: Variant = arch.get(role_key, "")
			var bound: String = ProppArchetypeLinksCls.resolve_display_name(
				raw_binding, entity_map
			).strip_edges()
			if bound.is_empty():
				continue
			var bound_ent: Dictionary = ProppArchetypeLinksCls.resolve_entity(
				raw_binding, entity_map
			)
			var arch_matched: bool = (
				_archetype_bound_matches(lower_text, bound)
				or (not bound_ent.is_empty() and _entity_matches_text(lower_text, bound_ent))
			)
			if not arch_matched:
				missing_archetypes.append("%s (%s)" % [bound, role_key])

	return {
		"missing_moves": missing_moves,
		"covered_moves": covered_moves,
		"total_moves": total_moves,
		"missing_archetypes": missing_archetypes
	}


## Validates active Formalist / Shklovsky craft lens rules (anti-abstraction & observable action).
static func check_craft_lens(
	lower_text: String,
	raw_text: String,
	craft_lens_id: String,
	is_fountain: bool = false
) -> Dictionary:
	var lens: String = craft_lens_id.strip_edges().to_lower()
	if lens.is_empty() or lens == "none":
		return {"violated": false, "matches": [], "reason": ""}

	var found: Array[String] = []
	for phrase: String in ABSTRACT_PHRASES_EN:
		if contains_phrase(lower_text, phrase):
			found.append(phrase)
	for phrase: String in ABSTRACT_PHRASES_RU:
		if contains_phrase(lower_text, phrase):
			found.append(phrase)

	if is_fountain and (lens == "shklovsky:visual_vs_dialogue" or lens == "shklovsky_screenwriting"):
		var ratio: Dictionary = _count_fountain_action_vs_dialogue(raw_text)
		var dlg_lines: int = int(ratio.get("dialogue", 0))
		var act_lines: int = int(ratio.get("action", 0))
		if dlg_lines >= 6 and act_lines == 0:
			found.append("dialogue-only (%d lines, 0 visual action)" % dlg_lines)

	if not found.is_empty():
		return {"violated": true, "matches": found, "reason": "abstraction"}
	return {"violated": false, "matches": [], "reason": ""}


## Checks tagged `EntityRegistry` entities on beats and `strict_user_lore` Fountain character cues.
static func check_entity_constraints(
	lower_text: String,
	raw_text: String,
	beats: Array[Dictionary],
	context: Dictionary,
	is_fountain: bool = false
) -> Dictionary:
	var entities: Array = _extract_entities_array(context)
	var ent_map: Dictionary = _index_entities(entities)
	var missing_entities: Array[String] = []
	var seen_ids: Dictionary = {}

	for beat: Dictionary in beats:
		var tags_var: Variant = beat.get("entity_tags")
		if not (tags_var is Dictionary):
			continue
		var norm: Dictionary = EntityRegistryCls.normalize_entity_tags(tags_var)
		for key: String in EntityRegistryCls.TAG_KEYS:
			var arr_var: Variant = norm.get(key)
			if not (arr_var is Array):
				continue
			for id_var: Variant in (arr_var as Array):
				var eid: String = str(id_var).strip_edges()
				if eid.is_empty() or seen_ids.has(eid):
					continue
				seen_ids[eid] = true
				var ent_var: Variant = ent_map.get(eid)
				if ent_var is Dictionary:
					var ent: Dictionary = ent_var
					if not _entity_matches_text(lower_text, ent):
						missing_entities.append(str(ent.get("display_name", eid)))

	var unregistered_cues: Array[String] = []
	if is_fountain and bool(context.get("strict_user_lore", false)):
		unregistered_cues = _find_unregistered_character_cues(raw_text, entities, context)

	return {
		"missing_entities": missing_entities,
		"unregistered_cues": unregistered_cues
	}


## Loads `res://data/frameworks.json` once into static cache without requiring autoloads.
static func _load_frameworks_json() -> Dictionary:
	if not _frameworks_cache.is_empty():
		return _frameworks_cache
	_frameworks_cache = _read_json_dict("res://data/frameworks.json")
	return _frameworks_cache


## Loads `res://data/propp_data.json` once into static cache without requiring autoloads.
static func _load_propp_json() -> Dictionary:
	if not _propp_cache.is_empty():
		return _propp_cache
	_propp_cache = _read_json_dict("res://data/propp_data.json")
	return _propp_cache


## Reads and parses a JSON dictionary file from `res_path`.
static func _read_json_dict(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		return {}
	var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## Derives and caches bilingual anchor term groups for `fw_key` from `fw_data`.
static func _get_framework_anchor_groups(
	fw_key: String,
	fw_data: Dictionary,
	bypass_cache: bool
) -> Array[Dictionary]:
	if not bypass_cache and _fw_terms_cache.has(fw_key):
		var cached_var: Variant = _fw_terms_cache.get(fw_key)
		if cached_var is Array:
			return cached_var as Array[Dictionary]

	var fw_var: Variant = fw_data.get(fw_key)
	if not (fw_var is Dictionary):
		return []
	var fw: Dictionary = fw_var
	var groups: Array[Dictionary] = []

	if fw_key == "propp":
		groups = _derive_propp_framework_groups(fw)
	elif fw_key == "act_structures":
		groups = _derive_act_structure_groups(fw)
	else:
		var list_key: String = str(FrameworkCompilerCls.LIST_KEYS.get(fw_key, ""))
		var arr_var: Variant = fw.get(list_key)
		if arr_var is Array:
			for item_var: Variant in (arr_var as Array):
				if item_var is Dictionary:
					var g: Dictionary = _derive_entry_group(item_var as Dictionary, fw_key)
					if not g.is_empty():
						groups.append(g)
		if fw_key == "save_the_cat":
			var rules_var: Variant = fw.get("rules")
			if rules_var is Array:
				for r_var: Variant in (rules_var as Array):
					if r_var is Dictionary:
						var rg: Dictionary = _derive_entry_group(r_var as Dictionary, fw_key)
						if not rg.is_empty():
							groups.append(rg)

	if not bypass_cache:
		_fw_terms_cache[fw_key] = groups
	return groups


## Derives act-phase and structure-level bilingual anchor groups for `act_structures`.
static func _derive_act_structure_groups(fw: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var arr_var: Variant = fw.get("structures")
	if not (arr_var is Array):
		return groups
	for item_var: Variant in (arr_var as Array):
		if not (item_var is Dictionary):
			continue
		var entry: Dictionary = item_var
		var g: Dictionary = _derive_entry_group(entry, "act_structures")
		if not g.is_empty():
			groups.append(g)
		var acts_en: Variant = entry.get("acts")
		var acts_ru: Variant = entry.get("acts_ru")
		if acts_en is Array:
			var en_arr: Array = acts_en
			var ru_arr: Array = acts_ru if acts_ru is Array else []
			for i: int in range(en_arr.size()):
				var en_head: String = _split_before_colon(str(en_arr[i]))
				var ru_head: String = (
					_split_before_colon(str(ru_arr[i])) if i < ru_arr.size() else ""
				)
				var pats: Array[String] = []
				_add_title_variants(pats, en_head)
				_add_title_variants(pats, ru_head)
				if not pats.is_empty():
					groups.append({"label": en_head, "keys": [], "patterns": pats})
	return groups


## Returns the header portion of an act string before `:`.
static func _split_before_colon(raw: String) -> String:
	var s: String = raw.strip_edges()
	var idx: int = s.find(":")
	return s.substr(0, idx).strip_edges() if idx > 0 else s


## Derives bilingual anchor groups for the `propp` framework entry in `data/frameworks.json`.
static func _derive_propp_framework_groups(fw: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = [
		{
			"label": "Propp Function / Функция",
			"keys": ["function", "functions", "функция", "функции"],
			"patterns": ["propp", "пропп", "function", "functions", "функция", "функции", "функций"]
		},
		{
			"label": "Paired Cause-Effect / Парные функции",
			"keys": ["paired", "парные"],
			"patterns": [
				"interdiction", "violation", "villainy", "donor", "magical agent", "struggle",
				"victory", "pursuit", "rescue", "запрет", "нарушение", "вредительство",
				"даритель", "волшебное средство", "борьба", "победа", "погоня", "спасение",
				"γδ", "ηθ", "def", "prrs"
			]
		},
		{
			"label": "Moves & Archetypes / Ходы и архетипы",
			"keys": ["move", "moves", "archetype", "ход", "ходы", "архетип"],
			"patterns": [
				"move", "moves", "archetype", "archetypes", "hero", "villain", "helper",
				"ход", "ходы", "ходов", "архетип", "архетипы", "герой", "вредитель", "помощник"
			]
		}
	]
	var en_arr: Variant = fw.get("key_concepts")
	var ru_arr: Variant = fw.get("key_concepts_ru")
	if en_arr is Array:
		for i: int in range((en_arr as Array).size()):
			var en_s: String = str((en_arr as Array)[i]).strip_edges()
			var ru_s: String = (
				str((ru_arr as Array)[i]).strip_edges()
				if (ru_arr is Array and i < (ru_arr as Array).size()) else ""
			)
			if i < groups.size():
				var ks: Array = groups[i]["keys"]
				if not en_s.is_empty():
					ks.append(en_s.to_lower())
				if not ru_s.is_empty():
					ks.append(ru_s.to_lower())
	return groups


## Derives one bilingual anchor term group from a `data/frameworks.json` entry dictionary.
static func _derive_entry_group(entry: Dictionary, fw_key: String) -> Dictionary:
	var t_en: String = str(entry.get("title", "")).strip_edges()
	var t_ru: String = str(entry.get("title_ru", "")).strip_edges()
	if t_en.is_empty() and t_ru.is_empty():
		return {}
	var patterns: Array[String] = []
	_add_title_variants(patterns, t_en)
	_add_title_variants(patterns, t_ru)

	if fw_key == "act_structures":
		for act_key: String in ["acts", "acts_ru"]:
			var acts_var: Variant = entry.get(act_key)
			if acts_var is Array:
				for a_var: Variant in (acts_var as Array):
					var a_str: String = str(a_var).strip_edges()
					var colon: int = a_str.find(":")
					var head: String = a_str.substr(0, colon) if colon > 0 else a_str
					_add_title_variants(patterns, head)

	var keys: Array[String] = []
	var eid: String = str(entry.get("id", "")).strip_edges().to_lower()
	if not eid.is_empty():
		keys.append(eid)
	if not t_en.is_empty():
		keys.append(t_en.to_lower())
	if not t_ru.is_empty():
		keys.append(t_ru.to_lower())
	keys.append(FrameworkCompilerCls._format_entry_label(entry, "en").to_lower())
	keys.append(FrameworkCompilerCls._format_entry_label(entry, "ru").to_lower())

	return {
		"label": t_en if not t_en.is_empty() else t_ru,
		"keys": keys,
		"patterns": patterns
	}


## Extracts clean case-folded match variants from a bilingual title (splitting parens/slashes).
static func _add_title_variants(dest: Array[String], raw_title: String) -> void:
	var clean: String = raw_title.strip_edges()
	if clean.is_empty():
		return
	var low: String = clean.to_lower()
	_append_pattern(dest, low)
	var paren_idx: int = low.find("(")
	if paren_idx >= 0:
		var before: String = low.substr(0, paren_idx).strip_edges()
		_append_pattern(dest, before)
		var close_idx: int = low.find(")", paren_idx)
		if close_idx > paren_idx + 1:
			var inside: String = low.substr(paren_idx + 1, close_idx - paren_idx - 1).strip_edges()
			for part: String in inside.split(","):
				var p_clean: String = part.strip_edges()
				if not p_clean.contains("%") and not p_clean.contains("–"):
					_append_pattern(dest, p_clean)
	for slash_part: String in low.split("/"):
		var sp: String = slash_part.strip_edges()
		var p_idx: int = sp.find("(")
		if p_idx > 0:
			sp = sp.substr(0, p_idx).strip_edges()
		_append_pattern(dest, sp)


## Appends `pat` (plus article-stripped and Cyrillic `ё->е` variants) if valid and unique.
static func _append_pattern(dest: Array[String], pat: String) -> void:
	var clean: String = pat.strip_edges().trim_prefix("«").trim_suffix("»").strip_edges()
	if clean.length() < 2:
		return
	if not dest.has(clean):
		dest.append(clean)
	for art: String in ["the ", "a ", "an "]:
		if clean.begins_with(art) and clean.length() > art.length() + 2:
			var stripped: String = clean.substr(art.length()).strip_edges()
			if not dest.has(stripped):
				dest.append(stripped)
	if clean.contains("ё"):
		var no_yo: String = clean.replace("ё", "е")
		if not dest.has(no_yo):
			dest.append(no_yo)


## Finds the anchor group matching `subtype` (canonical ID, title, or display label).
static func _find_subtype_group(groups: Array[Dictionary], subtype: String) -> Dictionary:
	var target: String = FrameworkCompilerCls._normalize_match_key(subtype)
	for g: Dictionary in groups:
		var ks_var: Variant = g.get("keys")
		if ks_var is Array:
			for k_var: Variant in (ks_var as Array):
				if FrameworkCompilerCls._normalize_match_key(str(k_var)) == target:
					return g
	return {}


## Returns true if any pattern in anchor `group` matches `lower_text`.
static func _group_matches(lower_text: String, group: Dictionary) -> bool:
	var pats_var: Variant = group.get("patterns")
	if not (pats_var is Array):
		return false
	for p_var: Variant in (pats_var as Array):
		if contains_phrase(lower_text, str(p_var)):
			return true
	return false


## Extracts valid KGB beat IDs (`1..55`) from a planned beat row.
static func _extract_kgb_ids(row: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var bids_var: Variant = row.get("beat_ids")
	if bids_var is Array:
		for b_var: Variant in (bids_var as Array):
			var bid: int = int(b_var)
			if bid >= 1 and bid <= 55 and not out.has(bid):
				out.append(bid)
	return out


## Builds a non-KGB card coverage target from `custom_title`, Campbell/Propp titles, and `seq_code`.
static func _build_non_kgb_card_target(row: Dictionary) -> Dictionary:
	var title: String = str(row.get("custom_title", "")).strip_edges()
	var seq: String = str(row.get("seq_code", "")).strip_edges()
	if title.is_empty() and seq.is_empty():
		return {}
	var label: String = title if not title.is_empty() else "SEQ. %s" % seq
	var patterns: Array[String] = []
	if not seq.is_empty():
		_append_pattern(patterns, "seq. %s" % seq.to_lower())
		_append_pattern(patterns, "seq %s" % seq.to_lower())
		_append_pattern(patterns, seq.to_lower())
	if not title.is_empty():
		_add_title_variants(patterns, title)
		var stripped_num: String = _strip_leading_index(title)
		if stripped_num != title:
			_add_title_variants(patterns, stripped_num)
		_add_campbell_bilingual_patterns(patterns, stripped_num)
		_add_propp_card_patterns(patterns, title)
	return {
		"key": "%s|%s" % [seq.to_lower(), title.to_lower()],
		"label": label,
		"patterns": patterns
	}


## Strips a leading `"1. "` / `"12. "` stage numbering prefix from Campbell/custom card titles.
static func _strip_leading_index(title: String) -> String:
	var rx: RegEx = _get_regex("^\\d+\\.\\s*")
	if rx == null:
		return title
	return rx.sub(title, "", false).strip_edges()


## Adds bilingual Campbell 12-stage counterparts when `stage_title` matches a Campbell card.
static func _add_campbell_bilingual_patterns(dest: Array[String], stage_title: String) -> void:
	var low: String = stage_title.strip_edges().to_lower()
	if low.is_empty():
		return
	for pair: Array in CAMPBELL_12_BILINGUAL:
		var en_t: String = str(pair[0])
		var ru_t: String = str(pair[1])
		if low == en_t.to_lower() or low == ru_t.to_lower():
			_add_title_variants(dest, en_t)
			_add_title_variants(dest, ru_t)
			return


## Adds Propp symbol and bilingual function name patterns when `title` is a Propp deck card.
static func _add_propp_card_patterns(dest: Array[String], title: String) -> void:
	var space_idx: int = title.find(" ")
	if space_idx <= 0 or space_idx > 4:
		return
	var sym: String = title.substr(0, space_idx).strip_edges()
	var rest: String = title.substr(space_idx + 1).strip_edges()
	if rest.is_empty():
		return
	_add_title_variants(dest, rest)
	var lookup: Dictionary = _get_propp_function_lookup()
	var fn_var: Variant = lookup.get(sym.to_lower())
	if fn_var is Dictionary:
		var fn_d: Dictionary = fn_var
		_add_title_variants(dest, str(fn_d.get("name", "")))
		_add_title_variants(dest, str(fn_d.get("name_ru", "")))


## Returns true if any candidate pattern of a non-KGB `card` appears in `lower_text`.
static func _card_matches_text(lower_text: String, card: Dictionary) -> bool:
	var pats_var: Variant = card.get("patterns")
	if not (pats_var is Array):
		return false
	for p_var: Variant in (pats_var as Array):
		if contains_phrase(lower_text, str(p_var)):
			return true
	return false


## Collects ordered Propp token dictionaries from `propp["moves"]` or `propp["tokens"]`.
static func _collect_propp_tokens(propp: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var moves_var: Variant = propp.get("moves")
	if moves_var is Array and not (moves_var as Array).is_empty():
		for mv_var: Variant in (moves_var as Array):
			if mv_var is Dictionary:
				var m_toks: Variant = (mv_var as Dictionary).get("tokens")
				if m_toks is Array:
					for t_var: Variant in (m_toks as Array):
						if t_var is Dictionary:
							out.append(t_var as Dictionary)
	if out.is_empty():
		var toks_var: Variant = propp.get("tokens")
		if toks_var is Array:
			for t_var: Variant in (toks_var as Array):
				if t_var is Dictionary:
					out.append(t_var as Dictionary)
	return out


## Indexes `propp_data.json["functions"]` by lowercased symbol.
static func _get_propp_function_lookup() -> Dictionary:
	var out: Dictionary = {}
	var pdata: Dictionary = _load_propp_json()
	var fns_var: Variant = pdata.get("functions")
	if fns_var is Array:
		for f_var: Variant in (fns_var as Array):
			if f_var is Dictionary:
				var f_d: Dictionary = f_var
				var sym: String = str(f_d.get("symbol", "")).strip_edges().to_lower()
				if not sym.is_empty():
					out[sym] = f_d
	return out


## Returns true if `raw_text` or `lower_text` references a Propp token's symbol or EN/RU name.
static func _propp_token_matches(
	lower_text: String,
	raw_text: String,
	tok: Dictionary,
	fn_lookup: Dictionary
) -> bool:
	var raw_sym: String = str(tok.get("raw", "")).strip_edges()
	var base_sym: String = str(tok.get("symbol", raw_sym)).strip_edges()
	var matched: bool = not raw_sym.is_empty() and raw_sym.length() >= 2 and raw_text.contains(raw_sym)
	if not matched and not base_sym.is_empty():
		if base_sym.length() == 1:
			var rx: RegEx = _get_regex_by_key(
				"psym:" + base_sym,
				"(?<![\\p{L}\\p{N}_])%s(?![\\p{L}\\p{N}_])" % escape_regex(base_sym)
			)
			matched = rx != null and rx.search(raw_text) != null
		else:
			matched = contains_phrase(lower_text, base_sym)
	if not matched:
		var tok_name: String = str(tok.get("name", "")).strip_edges()
		matched = not tok_name.is_empty() and contains_phrase(lower_text, tok_name)
	if not matched:
		var fn_var: Variant = fn_lookup.get(base_sym.to_lower())
		if fn_var is Dictionary:
			var fn_d: Dictionary = fn_var
			matched = (
				contains_phrase(lower_text, str(fn_d.get("name", "")))
				or contains_phrase(lower_text, str(fn_d.get("name_ru", "")))
			)
	return matched


## Formats a compact display label for a missing Propp token.
static func _format_propp_token_label(tok: Dictionary) -> String:
	var raw_s: String = str(tok.get("raw", tok.get("symbol", ""))).strip_edges()
	var name_s: String = str(tok.get("name", "")).strip_edges()
	if not raw_s.is_empty() and not name_s.is_empty():
		return "%s (%s)" % [raw_s, name_s]
	return raw_s if not raw_s.is_empty() else name_s


## Returns true if a bound Propp archetype string (or its primary name) appears in `lower_text`.
static func _archetype_bound_matches(lower_text: String, bound: String) -> bool:
	var pats: Array[String] = []
	_add_title_variants(pats, bound)
	for sep: String in [" — ", " - ", ":"]:
		var idx: int = bound.find(sep)
		if idx > 0:
			_add_title_variants(pats, bound.substr(0, idx))
	for p: String in pats:
		if contains_phrase(lower_text, p):
			return true
	return false


## Counts Fountain dialogue lines vs visual action lines for Shklovsky visual-action checks.
static func _count_fountain_action_vs_dialogue(raw_text: String) -> Dictionary:
	var lines: PackedStringArray = raw_text.replace("\r\n", "\n").split("\n")
	var prev_blank: bool = true
	var in_dialogue: bool = false
	var dialogue_lines: int = 0
	var action_lines: int = 0
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			prev_blank = true
			in_dialogue = false
			continue
		if trimmed.begins_with("```") or _is_heading_or_transition(trimmed):
			prev_blank = false
			in_dialogue = false
			continue
		if _is_character_cue_line(trimmed, prev_blank):
			in_dialogue = true
		elif in_dialogue:
			if not trimmed.begins_with("("):
				dialogue_lines += 1
		else:
			action_lines += 1
		prev_blank = false
	return {"dialogue": dialogue_lines, "action": action_lines}


## Extracts the entities array from `context["entities"]` or `context["bible"]["entities"]`.
static func _extract_entities_array(context: Dictionary) -> Array:
	var ents_var: Variant = context.get("entities")
	if ents_var is Array:
		return ents_var as Array
	var bible_var: Variant = context.get("bible")
	if bible_var is Dictionary:
		var b_ents: Variant = (bible_var as Dictionary).get("entities")
		if b_ents is Array:
			return b_ents as Array
	return []


## Builds an `id -> entity Dictionary` map from `entities`.
static func _index_entities(entities: Array) -> Dictionary:
	var out: Dictionary = {}
	for item_var: Variant in entities:
		if item_var is Dictionary:
			var ent: Dictionary = item_var
			var eid: String = str(ent.get("id", "")).strip_edges()
			if not eid.is_empty():
				out[eid] = ent
	return out


## Returns true if `lower_text` mentions an entity by `display_name`, `slug`, or any alias.
static func _entity_matches_text(lower_text: String, ent: Dictionary) -> bool:
	var dname: String = str(ent.get("display_name", "")).strip_edges()
	if not dname.is_empty() and contains_phrase(lower_text, dname):
		return true
	var slug: String = str(ent.get("slug", "")).strip_edges()
	if not slug.is_empty():
		if contains_phrase(lower_text, slug) or contains_phrase(lower_text, slug.replace("_", " ")):
			return true
	var aliases_var: Variant = ent.get("aliases")
	if aliases_var is Array:
		for al_var: Variant in (aliases_var as Array):
			if contains_phrase(lower_text, str(al_var)):
				return true
	return false


## Finds uppercase Fountain character cues not present in registered characters or Propp archetypes.
static func _find_unregistered_character_cues(
	raw_text: String,
	entities: Array,
	context: Dictionary
) -> Array[String]:
	var allowed: Dictionary = {}
	for item_var: Variant in entities:
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		if str(ent.get("type", "")).strip_edges().to_lower() != "character":
			continue
		var dname: String = str(ent.get("display_name", "")).strip_edges().to_upper()
		var slug: String = str(ent.get("slug", "")).strip_edges().to_upper()
		if not dname.is_empty():
			allowed[dname] = true
		if not slug.is_empty():
			allowed[slug] = true
			allowed[slug.replace("_", " ")] = true
		var al_var: Variant = ent.get("aliases")
		if al_var is Array:
			for a_v: Variant in (al_var as Array):
				var al: String = str(a_v).strip_edges().to_upper()
				if not al.is_empty():
					allowed[al] = true

	var arch_var: Variant = context.get("propp_archetypes")
	if arch_var is Dictionary:
		var entity_map: Dictionary = _index_entities(entities)
		for v_var: Variant in (arch_var as Dictionary).values():
			var b_str: String = ProppArchetypeLinksCls.resolve_display_name(
				v_var, entity_map
			).strip_edges().to_upper()
			if not b_str.is_empty():
				allowed[b_str] = true

	if allowed.is_empty():
		return []

	var unknown: Array[String] = []
	var lines: PackedStringArray = raw_text.replace("\r\n", "\n").split("\n")
	var prev_blank: bool = true
	for raw_line: String in lines:
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			prev_blank = true
			continue
		if _is_character_cue_line(trimmed, prev_blank):
			var speaker: String = _normalize_speaker_cue(trimmed)
			if not speaker.is_empty() and not allowed.has(speaker) and not unknown.has(speaker):
				unknown.append(speaker)
		prev_blank = false
	return unknown


## Returns true if `trimmed` is a Fountain scene heading or transition line.
static func _is_heading_or_transition(trimmed: String) -> bool:
	var upper: String = trimmed.to_upper()
	for pref: String in [
		"INT.", "EXT.", "EST.", "INT./EXT.", "INT/EXT.", "INT/EXT", "I/E.", "I/E ",
		"ИНТ.", "НАТ.", "ИНТ./НАТ.", "ИНТ/НАТ"
	]:
		if upper.begins_with(pref):
			return true
	if trimmed.begins_with(".") and not trimmed.begins_with("..") and trimmed.length() > 1:
		return true
	if trimmed.begins_with(">"):
		return true
	for suf: String in TRANSITION_SUFFIXES:
		if upper.ends_with(suf):
			return true
	return false


## Returns true if `trimmed` is a Fountain uppercase character cue line following a blank line.
static func _is_character_cue_line(trimmed: String, prev_blank: bool) -> bool:
	if not prev_blank or trimmed.is_empty() or trimmed.length() > 48:
		return false
	if trimmed.begins_with("@"):
		return trimmed.length() > 1
	if _is_heading_or_transition(trimmed) or trimmed.begins_with("(") or trimmed.begins_with("#"):
		return false
	if trimmed.begins_with("```") or trimmed.ends_with(".") or trimmed.ends_with("!"):
		return false
	var core: String = _normalize_speaker_cue(trimmed)
	if core.length() < 2 or core != core.to_upper() or core == core.to_lower():
		return false
	return true


## Strips Fountain `@` / `^` markers and trailing `(V.O.)`-style extensions from a cue line.
static func _normalize_speaker_cue(cue_line: String) -> String:
	var s: String = cue_line.trim_prefix("@").trim_suffix("^").strip_edges()
	var paren_idx: int = s.find("(")
	if paren_idx > 0:
		s = s.substr(0, paren_idx).strip_edges()
	return s.to_upper()


## Compiles and caches a regex by its pattern string.
static func _get_regex(pattern: String) -> RegEx:
	return _get_regex_by_key(pattern, pattern)


## Compiles and caches a regex under `cache_key`.
static func _get_regex_by_key(cache_key: String, pattern: String) -> RegEx:
	if _rx_cache.has(cache_key):
		return _rx_cache[cache_key] as RegEx
	var rx: RegEx = RegEx.new()
	if rx.compile(pattern) != OK:
		return null
	_rx_cache[cache_key] = rx
	return rx
