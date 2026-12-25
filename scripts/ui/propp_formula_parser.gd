## Stateless parser and validator for Vladimir Propp algebraic folktale formulas.
class_name ProppFormulaParser
extends RefCounted

## Acyclic Propp archetype links preload for canonical symbol numbering.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Separators dividing tokens in Propp algebraic notation strings (excluding group brackets).
const TOKEN_SEPARATORS: String = " \t\n\r,;|->+{}/=—–:<>"

## Group bracket characters tracked for grouped repeat multipliers (e.g. `(D E F)×3`, `[H I]³`).
const GROUP_OPENERS: String = "(["
const GROUP_CLOSERS: String = ")]"

## Suffix modifier tags allowed after a base Propp symbol.
const SUFFIX_TAGS: Array[String] = [
	"_neg", "_contr", "_pos", "_def", "_neut",
	"neg", "contr", "pos", "def", "neut"
]

## Numeric digits, superscripts, and subscripts permitted in token suffixes.
const SUFFIX_DIGITS: String = "0123456789⁰¹²³⁴⁵⁶⁷⁸⁹₀₁₂₃₄₅₆₇₈₉"

## Symbolic modifier characters permitted in token suffixes.
const SUFFIX_MODIFIERS: String = "⁻⁺*°'+-_^"

## Lowercase sub-index letters allowed only after a digit or superscript/subscript.
const SUFFIX_LETTERS: String = "abcdef"

## Lowercase Roman numeral characters allowed after a caret (`^`).
const SUFFIX_CARET_ROMAN: String = "ivx"

## Superscript digits mapped positionally to [constant ASCII_DIGITS].
const SUPERSCRIPT_DIGITS: String = "⁰¹²³⁴⁵⁶⁷⁸⁹"

## Subscript digits mapped positionally to [constant ASCII_DIGITS].
const SUBSCRIPT_DIGITS: String = "₀₁₂₃₄₅₆₇₈₉"

## ASCII digits corresponding to superscript and subscript numerals.
const ASCII_DIGITS: String = "0123456789"

## Maximum cached lookup/subtype entries retained across distinct input dictionaries.
const MAX_CACHE_ENTRIES: int = 16

static var _repeat_rx: RegEx = null
static var _punct_rx: RegEx = null
static var _move_rx: RegEx = null
static var _lookup_cache: Array[Dictionary] = []
static var _subtype_cache: Array[Dictionary] = []
static var _regex_compile_count: int = 0
static var _lookup_build_count: int = 0
static var _subtype_build_count: int = 0
static var _describe_token_call_count: int = 0


## Clears cached symbol and subtype lookup tables so tests or data reloads rebuild cleanly.
static func clear_cache() -> void:
	_lookup_cache.clear()
	_subtype_cache.clear()


## Parses and validates `formula_str` using `fallback_map`, `propp_data`, and `lang`.
static func parse(
	formula_str: String,
	fallback_map: Dictionary,
	propp_data: Dictionary,
	lang: String = "en"
) -> Dictionary:
	var tokens: Array[Dictionary] = []
	var moves: Array[Dictionary] = []
	var outline_lines: Array[String] = []
	var suggested_beats: Array[int] = []
	var ordered_beats: Array[Dictionary] = []
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var cleaned: String = formula_str.strip_edges()
	if cleaned.is_empty():
		errors.append("Formula string is empty.")
		return {
			"valid": false,
			"formula_string": "",
			"tokens": tokens,
			"moves": moves,
			"outline_lines": outline_lines,
			"suggested_beats": suggested_beats,
			"ordered_beats": ordered_beats,
			"errors": errors,
			"warnings": warnings
		}

	var lookup: Dictionary = _get_cached_lookup(fallback_map, propp_data, lang)
	var subtype_lookup: Dictionary = _get_cached_subtype_lookup(propp_data, lang)
	var repeat_rx: RegEx = _get_repeat_rx()
	var punct_rx: RegEx = _get_punct_rx()

	var segments: Array[Dictionary] = _split_move_segments(cleaned)
	for seg_idx: int in range(segments.size()):
		var seg: Dictionary = segments[seg_idx]
		var move_label: String = str(seg.get("label", "Move %d" % (seg_idx + 1)))
		var move_tokens: Array[Dictionary] = []
		var raw_parts: Array[String] = _split_tokens(str(seg.get("body", "")))
		var group_stack: Array[int] = []
		var last_group: Vector2i = Vector2i(-1, -1)
		for part: String in raw_parts:
			if GROUP_OPENERS.contains(part):
				group_stack.append(tokens.size())
				last_group = Vector2i(-1, -1)
				continue
			if GROUP_CLOSERS.contains(part):
				if not group_stack.is_empty():
					var start_idx: int = group_stack.pop_back()
					last_group = Vector2i(start_idx, tokens.size())
				continue
			if repeat_rx.search(part) != null:
				var rep: int = _parse_repeat_count(part)
				_apply_repeat_multiplier(tokens, last_group, rep)
				last_group = Vector2i(-1, -1)
				continue
			if punct_rx.search(part) != null:
				continue
			last_group = Vector2i(-1, -1)
			var norm_part: String = (
				part.substr(1) if part.begins_with("*") and part.length() > 1 else part
			)
			var base_sym: String = _extract_base_symbol(norm_part, lookup)
			if base_sym.is_empty():
				errors.append("Unknown Propp token: '%s'" % part)
				continue
			var suffix: String = norm_part.substr(base_sym.length())
			if not _is_valid_suffix(suffix):
				errors.append("Unknown Propp token: '%s'" % part)
				continue
			var fn_info_var: Variant = lookup.get(base_sym)
			var fn_info: Dictionary = fn_info_var if fn_info_var is Dictionary else {}
			var fn_name: String = str(fn_info.get("name", base_sym))
			var beat_list: Array[int] = _collect_beats(fn_info, suggested_beats)
			var norm_key: String = _normalize_code(norm_part)
			var sub_desc: String = _resolve_subtype_desc(
				base_sym, norm_key, subtype_lookup, lang
			)
			var tok: Dictionary = {
				"raw": part,
				"symbol": base_sym,
				"name": fn_name,
				"subtype_desc": sub_desc,
				"beats": beat_list,
				"move_index": seg_idx,
				"move_label": move_label,
				"repeat": 1
			}
			tokens.append(tok)
			move_tokens.append(tok)
		if not move_tokens.is_empty():
			moves.append({
				"index": moves.size() + 1,
				"label": move_label,
				"tokens": move_tokens
			})

	for tok: Dictionary in tokens:
		outline_lines.append(_format_outline_line(tok))
		var tok_beats_var: Variant = tok.get("beats")
		var tok_beats: Array[int] = []
		if tok_beats_var is Array:
			for b_var: Variant in tok_beats_var:
				tok_beats.append(int(b_var))
		ordered_beats.append({
			"raw": str(tok.get("raw", "")),
			"symbol": str(tok.get("symbol", "")),
			"name": str(tok.get("name", "")),
			"subtype_desc": str(tok.get("subtype_desc", "")),
			"beat_ids": tok_beats,
			"primary_beat_id": tok_beats[0] if not tok_beats.is_empty() else 0,
			"move_index": int(tok.get("move_index", 0)),
			"move_label": str(tok.get("move_label", "")),
			"repeat": int(tok.get("repeat", 1))
		})

	warnings = _validate_morphology(moves, lookup, propp_data, lang)
	return {
		"valid": errors.is_empty() and not tokens.is_empty(),
		"formula_string": cleaned,
		"tokens": tokens,
		"moves": moves,
		"outline_lines": outline_lines,
		"suggested_beats": suggested_beats,
		"ordered_beats": ordered_beats,
		"errors": errors,
		"warnings": warnings
	}


## Decodes a single or compound Propp `token_str` into full EN/RU subtype explanations.
static func describe_token(
	token_str: String,
	fallback_map: Dictionary,
	propp_data: Dictionary,
	lang: String = "en"
) -> String:
	_describe_token_call_count += 1
	var cleaned: String = token_str.strip_edges()
	if cleaned.is_empty():
		return ""
	var use_ru: bool = (lang == "ru")
	var lookup: Dictionary = _get_cached_lookup(fallback_map, propp_data, lang)
	var subtype_lookup: Dictionary = _get_cached_subtype_lookup(propp_data, lang)
	var segments: Array[Dictionary] = _split_move_segments(cleaned)
	var lines: Array[String] = []
	for seg: Dictionary in segments:
		var body: String = str(seg.get("body", "")).strip_edges()
		var parts: Array[String] = _split_tokens(body)
		for part: String in parts:
			var line: String = _describe_single_part(part, lookup, subtype_lookup, use_ru, lang)
			if not line.is_empty():
				lines.append(line)
	return "\n".join(lines)


## Decodes one raw token part (ignoring pure punctuation/brackets/repeats) to a display line.
static func _describe_single_part(
	part: String,
	lookup: Dictionary,
	subtype_lookup: Dictionary,
	use_ru: bool,
	lang: String
) -> String:
	var trimmed: String = part.strip_edges()
	if trimmed.is_empty() or GROUP_OPENERS.contains(trimmed) or GROUP_CLOSERS.contains(trimmed):
		return ""
	if trimmed == "{" or trimmed == "}" or trimmed == "..." or trimmed == "…":
		return ""
	var norm_part: String = (
		trimmed.substr(1) if trimmed.begins_with("*") and trimmed.length() > 1 else trimmed
	)
	var base_sym: String = _extract_base_symbol(norm_part, lookup)
	if base_sym.is_empty():
		return ""
	var fn_info_var: Variant = lookup.get(base_sym)
	var fn_info: Dictionary = fn_info_var if fn_info_var is Dictionary else {}
	var fn_name: String = str(fn_info.get("name", base_sym))
	var norm_key: String = _normalize_code(norm_part)
	var sub_desc: String = _resolve_subtype_desc(
		base_sym, norm_key, subtype_lookup, lang
	)
	if trimmed.begins_with("*") and trimmed.length() > 1:
		var prep_tag: String = " [предварительный]" if use_ru else " [preparatory]"
		sub_desc = (sub_desc + prep_tag) if not sub_desc.is_empty() else prep_tag.strip_edges()
	if not sub_desc.is_empty():
		return "%s — %s: %s" % [trimmed, fn_name, sub_desc]
	return "%s — %s" % [trimmed, fn_name]


## Resolves subtype meaning with fallbacks for case variants, polarity tags, KF, and compounds.
static func _resolve_subtype_desc(
	base_sym: String,
	norm_key: String,
	subtype_lookup: Dictionary,
	lang: String
) -> String:
	var direct: String = str(subtype_lookup.get(norm_key, ""))
	if not direct.is_empty():
		return direct
	var use_ru: bool = (lang == "ru")
	var tag_info: Dictionary = _strip_polarity_tag(norm_key, use_ru)
	var core: String = str(tag_info.get("core", norm_key))
	var mod_lbl: String = str(tag_info.get("label", ""))
	var resolved: String = str(subtype_lookup.get(core, ""))
	if resolved.is_empty():
		var upper_core: String = _map_variant_base(core, base_sym)
		resolved = str(subtype_lookup.get(upper_core, ""))
	if resolved.is_empty() and base_sym == "KF":
		var f_key: String = "F" + core.substr(2)
		var f_desc: String = str(subtype_lookup.get(f_key, ""))
		var k_prefix: String = "Ликвидация + " if use_ru else "Liquidation + "
		resolved = (k_prefix + f_desc) if not f_desc.is_empty() else ""
	if resolved.is_empty():
		resolved = _resolve_compound_digits(core, base_sym, subtype_lookup)
	if not resolved.is_empty() and not mod_lbl.is_empty():
		return "%s (%s)" % [resolved, mod_lbl]
	return resolved


## Strips standard polarity tags (`_neg`, `_contr`, `_pos`, `_def`, `_neut`) with localized label.
static func _strip_polarity_tag(norm_key: String, use_ru: bool) -> Dictionary:
	var pairs: Array[Array] = [
		["_neg", "отрицание" if use_ru else "negated"],
		["_contr", "противоположное" if use_ru else "contrary"],
		["_pos", "положительное" if use_ru else "positive"],
		["_def", "отсрочено" if use_ru else "deferred"],
		["_neut", "нейтрально" if use_ru else "neutral"]
	]
	for pair: Array in pairs:
		var tag: String = str(pair[0])
		if norm_key.contains(tag):
			return {"core": norm_key.replace(tag, ""), "label": str(pair[1])}
	return {"core": norm_key, "label": ""}


## Maps lowercase donor/agent/wedding symbols (`d`, `f`, `w`) to uppercase lookup bases.
static func _map_variant_base(core: String, base_sym: String) -> String:
	if base_sym == "d" or base_sym == "f" or base_sym == "w":
		return base_sym.to_upper() + core.substr(base_sym.length())
	return core


## Combines compound sub/super digit subtypes (e.g. `F₉⁶`, `A₁₂¹¹`, `I⁵¹`) into joined meanings.
static func _resolve_compound_digits(
	core: String,
	base_sym: String,
	subtype_lookup: Dictionary
) -> String:
	var suffix: String = core.substr(base_sym.length())
	if suffix.length() < 2:
		return ""
	var lookup_base: String = base_sym.to_upper() if base_sym in ["d", "f", "w"] else base_sym
	var parts: Array[String] = []
	var sup_only: String = ""
	var sub_only: String = ""
	for i: int in range(suffix.length()):
		var ch: String = suffix.substr(i, 1)
		if ASCII_DIGITS.contains(ch):
			sub_only += ch
	if sub_only.length() == 2:
		var d1: String = str(subtype_lookup.get(lookup_base + sub_only.substr(0, 1), ""))
		var d2: String = str(subtype_lookup.get(lookup_base + sub_only.substr(1, 1), ""))
		if not d1.is_empty():
			parts.append(d1)
		if not d2.is_empty() and d2 != d1:
			parts.append(d2)
	elif sub_only.length() == 3:
		sup_only = str(subtype_lookup.get(lookup_base + sub_only.substr(0, 2), ""))
		var tail_d: String = str(subtype_lookup.get(lookup_base + sub_only.substr(2, 1), ""))
		if not sup_only.is_empty():
			parts.append(sup_only)
		if not tail_d.is_empty():
			parts.append(tail_d)
	return " + ".join(parts)


## Derives localized Propp structural modes (`{id, label}`) from `propp_data["functions"]` phases.
static func get_structural_modes(propp_data: Dictionary, lang: String = "en") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var funcs_var: Variant = propp_data.get("functions")
	if not (funcs_var is Array):
		return out
	var use_ru: bool = (lang == "ru")
	var phase_order: Array[String] = []
	var phase_info: Dictionary = {}
	var funcs_arr: Array = funcs_var
	for item_var: Variant in funcs_arr:
		if not (item_var is Dictionary):
			continue
		var fn_d: Dictionary = item_var
		var phase_en: String = str(fn_d.get("phase", "")).strip_edges()
		if phase_en.is_empty():
			continue
		var phase_ru: String = str(fn_d.get("phase_ru", "")).strip_edges()
		var sym: String = str(fn_d.get("symbol", "")).strip_edges()
		if not phase_info.has(phase_en):
			phase_order.append(phase_en)
			phase_info[phase_en] = {
				"en": phase_en,
				"ru": phase_ru if not phase_ru.is_empty() else phase_en,
				"symbols": []
			}
		var entry: Dictionary = phase_info[phase_en]
		var syms: Array = entry["symbols"]
		if not sym.is_empty() and not syms.has(sym):
			syms.append(sym)
	for phase_key: String in phase_order:
		var info: Dictionary = phase_info[phase_key]
		var syms: Array = info["symbols"]
		var sym_tag: String = ""
		if syms.size() == 1:
			sym_tag = str(syms[0])
		elif syms.size() > 1:
			sym_tag = "%s–%s" % [str(syms[0]), str(syms[syms.size() - 1])]
		var loc_name: String = str(info["ru"] if use_ru else info["en"])
		var label: String = loc_name if sym_tag.is_empty() else "%s (%s)" % [loc_name, sym_tag]
		out.append({"id": _slugify_phase(phase_key), "label": label})
	return out


## Splits `cleaned` into ordered move segments (`{label, body}`) using move headers.
static func _split_move_segments(cleaned: String) -> Array[Dictionary]:
	var move_rx: RegEx = _get_move_rx()
	var matches: Array[RegExMatch] = move_rx.search_all(cleaned)
	if matches.is_empty():
		return [{"label": "Move 1", "body": cleaned}]
	var segments: Array[Dictionary] = []
	var first_start: int = matches[0].get_start()
	if first_start > 0:
		var pre: String = cleaned.substr(0, first_start).strip_edges()
		if not pre.is_empty() and pre != "|":
			segments.append({"label": "Move 0", "body": pre})
	for i: int in range(matches.size()):
		var m: RegExMatch = matches[i]
		var lbl: String = m.get_string().strip_edges().trim_suffix(":").strip_edges()
		var body_start: int = m.get_end()
		var body_end: int = matches[i + 1].get_start() if i + 1 < matches.size() else cleaned.length()
		var body: String = cleaned.substr(body_start, body_end - body_start)
		segments.append({"label": lbl, "body": body})
	return segments


## Parses a repeat multiplier token (`×3`, `x3`, `³`) into an integer >= 1.
static func _parse_repeat_count(part: String) -> int:
	var norm: String = _normalize_code(part.strip_edges())
	var lower: String = norm.to_lower()
	if lower.begins_with("×") or lower.begins_with("x"):
		lower = lower.substr(1)
	return maxi(1, int(lower))


## Multiplies `repeat` on either the last closed group range or the most recent token.
static func _apply_repeat_multiplier(
	tokens: Array[Dictionary],
	last_group: Vector2i,
	rep: int
) -> void:
	if rep <= 1 or tokens.is_empty():
		return
	if last_group.x >= 0 and last_group.y > last_group.x:
		var end_i: int = mini(last_group.y, tokens.size())
		for idx: int in range(last_group.x, end_i):
			tokens[idx]["repeat"] = int(tokens[idx].get("repeat", 1)) * rep
		return
	var last_idx: int = tokens.size() - 1
	tokens[last_idx]["repeat"] = int(tokens[last_idx].get("repeat", 1)) * rep


## Formats one human-readable outline line for a parsed Propp token dictionary.
static func _format_outline_line(tok: Dictionary) -> String:
	var raw_s: String = str(tok.get("raw", ""))
	var fn_name: String = str(tok.get("name", ""))
	var sub_desc: String = str(tok.get("subtype_desc", ""))
	var rep: int = int(tok.get("repeat", 1))
	var rep_tag: String = " (×%d)" % rep if rep > 1 else ""
	if not sub_desc.is_empty():
		return "%s%s — %s: %s" % [raw_s, rep_tag, fn_name, sub_desc]
	return "%s%s (%s)" % [raw_s, rep_tag, fn_name]


## Converts an English phase heading into a stable snake_case identifier.
static func _slugify_phase(phase_en: String) -> String:
	var out: String = ""
	var prev_us: bool = false
	var lower: String = phase_en.to_lower().strip_edges()
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		var is_alnum: bool = (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if is_alnum:
			out += ch
			prev_us = false
		elif not prev_us and not out.is_empty():
			out += "_"
			prev_us = true
	return out.trim_suffix("_")


## Collects typed beat IDs from `fn_info` and appends unique entries to `suggested_beats`.
static func _collect_beats(fn_info: Dictionary, suggested_beats: Array[int]) -> Array[int]:
	var beat_list: Array[int] = []
	var beats_var: Variant = fn_info.get("beats")
	if beats_var is Array:
		var beats_arr: Array = beats_var
		for b_var: Variant in beats_arr:
			var b_id: int = int(b_var)
			beat_list.append(b_id)
			if not suggested_beats.has(b_id):
				suggested_beats.append(b_id)
	return beat_list


## Returns the lazily compiled repeat multiplier regex (`×3`, `x3`, `³`).
static func _get_repeat_rx() -> RegEx:
	if _repeat_rx == null:
		_repeat_rx = RegEx.new()
		_repeat_rx.compile("(?i)^(?:[×x]\\d+|[⁰¹²³⁴⁵⁶⁷⁸⁹]+)$")
		_regex_compile_count += 1
	return _repeat_rx


## Returns the lazily compiled pure-punctuation token regex.
static func _get_punct_rx() -> RegEx:
	if _punct_rx == null:
		_punct_rx = RegEx.new()
		_punct_rx.compile("^[\\-–—\\.…·]+$")
		_regex_compile_count += 1
	return _punct_rx


## Returns the lazily compiled move header regex (`Move 1:`, `Move 1-2:`, `M1:`).
static func _get_move_rx() -> RegEx:
	if _move_rx == null:
		_move_rx = RegEx.new()
		_move_rx.compile("(?i)\\b(?:move\\s*\\d+(?:\\s*[-–]\\s*\\d+)?|m\\d+)\\s*:")
		_regex_compile_count += 1
	return _move_rx


## Returns cached merged symbol lookup keyed by `fallback_map`, `propp_data`, and `lang`.
static func _get_cached_lookup(
	fallback_map: Dictionary,
	propp_data: Dictionary,
	lang: String
) -> Dictionary:
	var fb_empty: bool = fallback_map.is_empty()
	var fb_size: int = fallback_map.size()
	var fb_ro: bool = fallback_map.is_read_only()
	var pd_empty: bool = propp_data.is_empty()
	var funcs_var: Variant = propp_data.get("functions")
	var funcs_size: int = (funcs_var as Array).size() if funcs_var is Array else -1
	for entry: Dictionary in _lookup_cache:
		if str(entry.get("lang", "")) != lang:
			continue
		var pd_match: bool = (
			(bool(entry.get("pd_empty", false)) and pd_empty)
			or (
				is_same(entry.get("pd_ref"), propp_data)
				and is_same(entry.get("funcs_ref"), funcs_var)
				and int(entry.get("funcs_size", -2)) == funcs_size
			)
		)
		if not pd_match:
			continue
		if _fallback_matches_entry(entry, fallback_map, fb_empty, fb_size, fb_ro):
			return entry["result"] as Dictionary
	var built: Dictionary = _build_lookup(fallback_map, propp_data, lang)
	built.make_read_only()
	_lookup_build_count += 1
	if _lookup_cache.size() >= MAX_CACHE_ENTRIES:
		_lookup_cache.pop_front()
	_lookup_cache.append({
		"lang": lang,
		"fb_empty": fb_empty,
		"fb_ro": fb_ro,
		"fb_ref": fallback_map,
		"fb_refs": [fallback_map],
		"fb_size": fb_size,
		"pd_empty": pd_empty,
		"pd_ref": propp_data,
		"funcs_ref": funcs_var,
		"funcs_size": funcs_size,
		"result": built
	})
	return built


## Matches `fallback_map` against a lookup cache entry via O(1) identity or read-only aliasing.
static func _fallback_matches_entry(
	entry: Dictionary,
	fallback_map: Dictionary,
	fb_empty: bool,
	fb_size: int,
	fb_ro: bool
) -> bool:
	if bool(entry.get("fb_empty", false)) and fb_empty:
		return true
	if int(entry.get("fb_size", -1)) != fb_size:
		return false
	var refs: Array = entry.get("fb_refs", []) as Array
	for ref_v: Variant in refs:
		if is_same(ref_v, fallback_map):
			return true
	if fb_ro and bool(entry.get("fb_ro", false)) and entry.get("fb_ref") == fallback_map:
		refs.append(fallback_map)
		return true
	return false


## Returns cached normalized subtype lookup keyed by `propp_data` and `lang`.
static func _get_cached_subtype_lookup(propp_data: Dictionary, lang: String) -> Dictionary:
	var pd_empty: bool = propp_data.is_empty()
	var funcs_var: Variant = propp_data.get("functions")
	var funcs_size: int = (funcs_var as Array).size() if funcs_var is Array else -1
	for entry: Dictionary in _subtype_cache:
		if str(entry.get("lang", "")) != lang:
			continue
		var pd_match: bool = (
			(bool(entry.get("pd_empty", false)) and pd_empty)
			or (
				is_same(entry.get("pd_ref"), propp_data)
				and is_same(entry.get("funcs_ref"), funcs_var)
				and int(entry.get("funcs_size", -2)) == funcs_size
			)
		)
		if pd_match:
			return entry["result"] as Dictionary
	var built: Dictionary = _build_subtype_lookup(propp_data, lang)
	built.make_read_only()
	_subtype_build_count += 1
	if _subtype_cache.size() >= MAX_CACHE_ENTRIES:
		_subtype_cache.pop_front()
	_subtype_cache.append({
		"lang": lang,
		"pd_empty": pd_empty,
		"pd_ref": propp_data,
		"funcs_ref": funcs_var,
		"funcs_size": funcs_size,
		"result": built
	})
	return built


## Builds combined Propp symbol lookup from `fallback_map` and `propp_data["functions"]`.
static func _build_lookup(
	fallback_map: Dictionary,
	propp_data: Dictionary,
	lang: String
) -> Dictionary:
	var lookup: Dictionary = fallback_map.duplicate(true)
	var use_ru: bool = (lang == "ru")
	var builtin_en: Dictionary = {
		"d": "Preparatory / Unfulfilled Donor Function",
		"f": "Partial / Preparatory Magical Agent",
		"KF": "Combined Liquidation & Magical Agent",
		"w": "Reward / Marriage Variant",
		"X": "Bridge / Connective",
		"Y": "Connective Sign / Forking Marker",
		"§": "Unclassified Episode / Connective",
		"λ": "Motif / Structural Variant"
	}
	var builtin_ru: Dictionary = {
		"d": "Подготовительная функция дарителя",
		"f": "Частичное волшебное средство",
		"KF": "Ликвидация и получение средства",
		"w": "Награда / брак (вариант)",
		"X": "Связка / переход",
		"Y": "Маркер ветвления / связка",
		"§": "Неклассифицированный эпизод",
		"λ": "Мотив / структурный вариант"
	}
	for b_sym_var: Variant in builtin_ru.keys():
		var b_sym: String = str(b_sym_var)
		if not lookup.has(b_sym):
			lookup[b_sym] = {
				"name": str(builtin_ru[b_sym]) if use_ru else str(builtin_en[b_sym])
			}
		elif use_ru:
			var existing_b: Dictionary = lookup[b_sym]
			existing_b["name"] = str(builtin_ru[b_sym])
			lookup[b_sym] = existing_b
	var funcs_var: Variant = propp_data.get("functions")
	if funcs_var is Array:
		var funcs_arr: Array = funcs_var
		for item_var: Variant in funcs_arr:
			if not (item_var is Dictionary):
				continue
			var fn_dict: Dictionary = item_var
			var sym: String = str(fn_dict.get("symbol", "")).strip_edges()
			if sym.is_empty():
				continue
			var ex: Dictionary = lookup[sym] if lookup.get(sym) is Dictionary else {}
			var base_name: String = str(fn_dict.get("name", ex.get("name", sym)))
			var ru_name: String = str(fn_dict.get("name_ru", "")).strip_edges()
			ex["name"] = ru_name if use_ru and not ru_name.is_empty() else base_name
			lookup[sym] = ex
			if sym == "A" and use_ru and lookup.get("a") is Dictionary:
				var lack_ex: Dictionary = lookup["a"]
				var lack_ru: String = str(fn_dict.get("lack_name_ru", "")).strip_edges()
				if not lack_ru.is_empty():
					lack_ex["name"] = lack_ru
					lookup["a"] = lack_ex
	return lookup


## Builds normalized subtype code lookup from `subtype_details` and `lack_subtype_details`.
static func _build_subtype_lookup(propp_data: Dictionary, lang: String) -> Dictionary:
	var out: Dictionary = {}
	var funcs_var: Variant = propp_data.get("functions")
	if not (funcs_var is Array):
		return out
	var funcs_arr: Array = funcs_var
	var keys: Array[String] = [
		"subtype_details", "lack_subtype_details", "variant_subtype_details"
	]
	for item_var: Variant in funcs_arr:
		if not (item_var is Dictionary):
			continue
		var fn_dict: Dictionary = item_var
		for detail_key: String in keys:
			_index_subtype_list(fn_dict.get(detail_key), lang, out)
	return out


## Indexes a single `subtype_details` array into `out` under normalized code keys.
static func _index_subtype_list(list_var: Variant, lang: String, out: Dictionary) -> void:
	if not (list_var is Array):
		return
	var use_ru: bool = (lang == "ru")
	var details_arr: Array = list_var
	for d_var: Variant in details_arr:
		if not (d_var is Dictionary):
			continue
		var d: Dictionary = d_var
		var code: String = str(d.get("code", "")).strip_edges()
		if code.is_empty():
			continue
		var en_txt: String = str(d.get("en", "")).strip_edges()
		var ru_txt: String = str(d.get("ru", "")).strip_edges()
		var desc: String = ru_txt if use_ru and not ru_txt.is_empty() else en_txt
		if not desc.is_empty():
			out[_normalize_code(code)] = desc


## Normalizes superscript and subscript digits to ASCII while preserving base symbol case.
static func _normalize_code(code: String) -> String:
	var out: String = ""
	for i: int in range(code.length()):
		var ch: String = code.substr(i, 1)
		var sup_idx: int = SUPERSCRIPT_DIGITS.find(ch)
		if sup_idx >= 0:
			out += ASCII_DIGITS.substr(sup_idx, 1)
			continue
		var sub_idx: int = SUBSCRIPT_DIGITS.find(ch)
		if sub_idx >= 0:
			out += ASCII_DIGITS.substr(sub_idx, 1)
			continue
		out += ch
	return out


## Splits `cleaned` into non-empty raw tokens, keeping group brackets and `×` repeat prefixes.
static func _split_tokens(cleaned: String) -> Array[String]:
	var raw_parts: Array[String] = []
	var current: String = ""
	for i: int in range(cleaned.length()):
		var ch: String = cleaned.substr(i, 1)
		if GROUP_OPENERS.contains(ch) or GROUP_CLOSERS.contains(ch):
			if not current.is_empty():
				raw_parts.append(current)
				current = ""
			raw_parts.append(ch)
		elif ch == "×":
			if not current.is_empty():
				raw_parts.append(current)
			current = ch
		elif TOKEN_SEPARATORS.contains(ch):
			if not current.is_empty():
				raw_parts.append(current)
				current = ""
		else:
			current += ch
	if not current.is_empty():
		raw_parts.append(current)
	return raw_parts


## Matches longest known Propp base symbol (2-char then 1-char) at start of `token_str`.
static func _extract_base_symbol(token_str: String, lookup: Dictionary) -> String:
	var trimmed: String = token_str.strip_edges()
	var two_ch: String = trimmed.left(2)
	if lookup.has(two_ch):
		return two_ch
	var one_ch: String = trimmed.left(1)
	if lookup.has(one_ch):
		return one_ch
	return ""


## Validates Propp symbol suffix characters after removing standard polarity/state tags.
static func _is_valid_suffix(suffix: String) -> bool:
	if suffix.is_empty():
		return true
	var stripped: String = suffix
	for tag: String in SUFFIX_TAGS:
		stripped = stripped.replace(tag, "")
	if stripped.is_empty():
		return true
	var saw_digit: bool = false
	var saw_caret: bool = false
	for i: int in range(stripped.length()):
		var ch: String = stripped.substr(i, 1)
		if SUFFIX_DIGITS.contains(ch):
			saw_digit = true
		elif SUFFIX_MODIFIERS.contains(ch):
			if ch == "^":
				saw_caret = true
		elif SUFFIX_LETTERS.contains(ch) and saw_digit:
			continue
		elif SUFFIX_CARET_ROMAN.contains(ch) and saw_caret:
			continue
		else:
			return false
	return true


## Validates per-move Propp function order (1..31) and cause-effect chains as advisory warnings.
static func _validate_morphology(
	moves: Array[Dictionary],
	lookup: Dictionary,
	propp_data: Dictionary,
	lang: String
) -> Array[String]:
	var warnings: Array[String] = []
	if moves.is_empty():
		return warnings
	var num_map: Dictionary = _build_symbol_number_map(propp_data)
	var use_ru: bool = (lang == "ru")
	for mv: Dictionary in moves:
		var mv_label: String = str(mv.get("label", "Move 1")).strip_edges()
		var toks_var: Variant = mv.get("tokens")
		if not (toks_var is Array):
			continue
		var toks: Array = toks_var
		_check_move_sequence_order(mv_label, toks, num_map, use_ru, warnings)
		_check_move_cause_effect_pairs(mv_label, toks, lookup, use_ru, warnings)
	return warnings


## Builds a `symbol -> function number (0..31)` map from `propp_data` with canonical fallbacks.
static func _build_symbol_number_map(propp_data: Dictionary) -> Dictionary:
	var out: Dictionary = ProppArchetypeLinksCls.SYMBOL_FUNCTION_NUMBERS.duplicate()
	var funcs_var: Variant = propp_data.get("functions")
	if funcs_var is Array:
		for item_var: Variant in funcs_var as Array:
			if not (item_var is Dictionary):
				continue
			var fn_d: Dictionary = item_var
			var sym: String = str(fn_d.get("symbol", "")).strip_edges()
			var num: int = int(fn_d.get("number", -1))
			if not sym.is_empty() and num >= 0:
				out[sym] = num
	return out


## Checks monotonic order across Propp functions 1..31 within a single move.
static func _check_move_sequence_order(
	mv_label: String,
	toks: Array,
	num_map: Dictionary,
	use_ru: bool,
	warnings: Array[String]
) -> void:
	var max_num: int = 0
	var max_sym: String = ""
	for tok_var: Variant in toks:
		if not (tok_var is Dictionary):
			continue
		var tok: Dictionary = tok_var
		var sym: String = str(tok.get("symbol", "")).strip_edges()
		var raw_s: String = str(tok.get("raw", sym)).strip_edges()
		var num: int = int(num_map.get(sym, -1))
		if num < 1 or num > 31:
			continue
		if num < max_num:
			var msg: String = (
				"[%s] Нарушен порядок функций: %s (№%d) идёт после %s (№%d)"
				if use_ru else
				"[%s] Out-of-order function: %s (#%d) appears after %s (#%d)"
			) % [mv_label, raw_s, num, max_sym, max_num]
			warnings.append(msg)
		elif num > max_num:
			max_num = num
			max_sym = raw_s


## Checks Propp cause-effect chains (`γ→δ`, `η→θ`, `A/a→K`, `D→E→F`, `H→I`, `Pr→Rs`, `M→N`).
static func _check_move_cause_effect_pairs(
	mv_label: String,
	toks: Array,
	lookup: Dictionary,
	use_ru: bool,
	warnings: Array[String]
) -> void:
	var present: Dictionary = {}
	for tok_var: Variant in toks:
		if tok_var is Dictionary:
			var sym: String = str((tok_var as Dictionary).get("symbol", "")).strip_edges()
			if not sym.is_empty():
				present[sym] = true
	var rules: Array[Array] = [
		[["γ"], ["δ"], "γ", "δ"],
		[["η"], ["θ"], "η", "θ"],
		[["A", "a"], ["K", "KF"], "A/a", "K"],
		[["D", "d"], ["E"], "D", "E"],
		[["D", "d", "E"], ["F", "f", "KF"], "D/E", "F"],
		[["H"], ["I"], "H", "I"],
		[["Pr"], ["Rs"], "Pr", "Rs"],
		[["M"], ["N"], "M", "N"]
	]
	for rule: Array in rules:
		var triggers: Array = rule[0]
		var partners: Array = rule[1]
		var trig_lbl: String = str(rule[2])
		var partner_sym: String = str(rule[3])
		if _has_any_symbol(present, triggers) and not _has_any_symbol(present, partners):
			var partner_name: String = _lookup_partner_name(partner_sym, lookup, use_ru)
			var msg: String = (
				"[%s] Незавершённая пара: для %s отсутствует парная функция %s (%s)"
				if use_ru else
				"[%s] Incomplete pair: %s is missing partner %s (%s)"
			) % [mv_label, trig_lbl, partner_sym, partner_name]
			warnings.append(msg)


## Returns true if any symbol in `candidates` is present in `present`.
static func _has_any_symbol(present: Dictionary, candidates: Array) -> bool:
	for sym_var: Variant in candidates:
		if present.has(str(sym_var)):
			return true
	return false


## Resolves localized display name for a missing partner Propp symbol.
static func _lookup_partner_name(sym: String, lookup: Dictionary, use_ru: bool) -> String:
	var info_var: Variant = lookup.get(sym)
	if info_var is Dictionary:
		var nm: String = str((info_var as Dictionary).get("name", "")).strip_edges()
		if not nm.is_empty():
			return nm
	var fallback_en: Dictionary = {
		"δ": "Violation", "θ": "Complicity", "K": "Liquidation",
		"E": "Hero's Reaction", "F": "Receipt of Magical Agent",
		"I": "Victory", "Rs": "Rescue", "N": "Solution"
	}
	var fallback_ru: Dictionary = {
		"δ": "Нарушение", "θ": "Пособничество", "K": "Ликвидация беды",
		"E": "Реакция героя", "F": "Получение волшебного средства",
		"I": "Победа", "Rs": "Спасение", "N": "Решение задачи"
	}
	return str(fallback_ru.get(sym, sym) if use_ru else fallback_en.get(sym, sym))
