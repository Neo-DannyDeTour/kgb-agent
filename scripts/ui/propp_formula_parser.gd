## Stateless parser and validator for Vladimir Propp algebraic folktale formulas.
class_name ProppFormulaParser
extends RefCounted

## Separators dividing tokens in Propp algebraic notation strings.
const TOKEN_SEPARATORS: String = " \t\n\r,;|->+()[]{}/=—–:<>"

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


## Parses and validates `formula_str` using `fallback_map`, `propp_data`, and `lang`.
static func parse(
	formula_str: String,
	fallback_map: Dictionary,
	propp_data: Dictionary,
	lang: String = "en"
) -> Dictionary:
	var tokens: Array[Dictionary] = []
	var outline_lines: Array[String] = []
	var suggested_beats: Array[int] = []
	var errors: Array[String] = []
	var cleaned: String = formula_str.strip_edges()
	if cleaned.is_empty():
		errors.append("Formula string is empty.")
		return {
			"valid": false,
			"tokens": tokens,
			"outline_lines": outline_lines,
			"suggested_beats": suggested_beats,
			"errors": errors
		}

	var lookup: Dictionary = _build_lookup(fallback_map, propp_data, lang)
	var subtype_lookup: Dictionary = _build_subtype_lookup(propp_data, lang)
	var move_rx: RegEx = RegEx.new()
	move_rx.compile("(?i)\\b(?:move\\s*\\d+(?:\\s*[-–]\\s*\\d+)?|m\\d+)\\s*:")
	cleaned = move_rx.sub(cleaned, " | ", true)

	var repeat_rx: RegEx = RegEx.new()
	repeat_rx.compile("(?i)^(?:[×x]\\d+|[⁰¹²³⁴⁵⁶⁷⁸⁹]+)$")
	var punct_rx: RegEx = RegEx.new()
	punct_rx.compile("^[\\-–—\\.…·]+$")

	var raw_parts: Array[String] = _split_tokens(cleaned)
	for part: String in raw_parts:
		if repeat_rx.search(part) != null or punct_rx.search(part) != null:
			continue
		var norm_part: String = part.substr(1) if part.begins_with("*") and part.length() > 1 else part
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
		tokens.append({"raw": part, "symbol": base_sym, "name": fn_name, "beats": beat_list})
		var norm_key: String = _normalize_code(norm_part)
		var sub_desc: String = str(subtype_lookup.get(norm_key, ""))
		if not sub_desc.is_empty():
			outline_lines.append("%s — %s: %s" % [part, fn_name, sub_desc])
		else:
			outline_lines.append("%s (%s)" % [part, fn_name])

	return {
		"valid": errors.is_empty() and not tokens.is_empty(),
		"tokens": tokens,
		"outline_lines": outline_lines,
		"suggested_beats": suggested_beats,
		"errors": errors
	}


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


## Builds combined Propp symbol lookup from `fallback_map` and `propp_data["functions"]`.
static func _build_lookup(
	fallback_map: Dictionary,
	propp_data: Dictionary,
	lang: String
) -> Dictionary:
	var lookup: Dictionary = fallback_map.duplicate(true)
	var use_ru: bool = (lang == "ru")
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
	var keys: Array[String] = ["subtype_details", "lack_subtype_details"]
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


## Splits `cleaned` into non-empty raw tokens across all [constant TOKEN_SEPARATORS].
static func _split_tokens(cleaned: String) -> Array[String]:
	var raw_parts: Array[String] = []
	var current: String = ""
	for i: int in range(cleaned.length()):
		var ch: String = cleaned.substr(i, 1)
		if TOKEN_SEPARATORS.contains(ch):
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
