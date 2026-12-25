## Stateless deterministic validator for treatments, Fountain scenes, and anti-slop craft rules.
class_name StructuralValidator
extends RefCounted

## Shared reasoning stream filter preload for deterministic `<think>` tag detection and stripping.
const ReasoningStreamFilterCls = preload("res://scripts/ai/reasoning_stream_filter.gd")

## English anti-slop cliché phrases aligned with AI writer craft guidelines.
const CLICHES_EN: Array[String] = [
	"neon-lit",
	"shivers down",
	"tapestry",
	"testament",
	"delve",
	"symphony of chaos",
	"unbeknownst",
	"stark reminder",
	"beacon of hope",
	"kaleidoscope",
	"sent a chill down"
]

## Russian anti-slop cliché phrases mirroring the English anti-slop craft guidelines.
const CLICHES_RU: Array[String] = [
	"неоновый свет",
	"мурашки по спине",
	"мурашки побежали",
	"гобелен",
	"свидетельство того",
	"симфония хаоса",
	"сам того не зная",
	"суровое напоминание",
	"мрачное напоминание",
	"калейдоскоп",
	"маяк надежды",
	"погрузиться в глубины"
]

## Macro-framework anchor term groups (matched case-insensitively across EN and RU).
const FRAMEWORK_TERMS: Dictionary = {
	"aristotle": [
		{"label": "Mythos", "patterns": ["mythos", "мифос", "сюжет"]},
		{"label": "Ethos", "patterns": ["ethos", "этос", "характер"]},
		{"label": "Dianoia", "patterns": ["dianoia", "дианойя", "тема", "мысль"]},
		{"label": "Lexis", "patterns": ["lexis", "лексис", "речь", "диалог"]},
		{"label": "Melos", "patterns": ["melos", "мелос", "музыка", "звук"]},
		{"label": "Opsis", "patterns": ["opsis", "опсис", "зрелище"]}
	],
	"save_the_cat": [
		{"label": "Opening Image", "patterns": ["opening image", "начальный образ"]},
		{"label": "Catalyst", "patterns": ["catalyst", "катализатор"]},
		{"label": "Debate", "patterns": ["debate", "дебаты", "сомнения"]},
		{"label": "Midpoint", "patterns": ["midpoint", "мидпоинт", "поворотная точка"]},
		{"label": "All Is Lost", "patterns": ["all is lost", "всё потеряно", "все потеряно"]},
		{"label": "Dark Night", "patterns": ["dark night", "тёмная ночь", "темная ночь"]},
		{"label": "Finale", "patterns": ["finale", "финал"]}
	],
	"act_structures": [
		{"label": "Act 1 / Setup", "patterns": ["act 1", "act i", "setup", "акт 1", "завязка"]},
		{
			"label": "Act 2 / Confrontation",
			"patterns": ["act 2", "act ii", "confrontation", "акт 2", "конфронтация"]
		},
		{
			"label": "Act 3 / Resolution",
			"patterns": ["act 3", "act iii", "resolution", "акт 3", "развязка"]
		},
		{
			"label": "Climax / Twist",
			"patterns": ["climax", "kishotenketsu", "кульминация", "кисётенкецу"]
		}
	]
}

## Fountain scene heading prefixes accepted by [method validate_fountain].
const SCENE_HEADING_PREFIXES: Array[String] = [
	"INT.", "EXT.", "EST.", "INT./EXT.", "INT/EXT.", "INT/EXT", "I/E.", "I/E ",
	"ИНТ.", "НАТ.", "ИНТ./НАТ.", "ИНТ/НАТ"
]

const _BEAT_ID_PATTERN: String = (
	"(?:(?<!\\d)#([1-9]\\d?)(?!\\d)|(?<![\\p{L}\\p{N}_])(?:beat|бит)\\s*#?([1-9]\\d?)(?!\\d))"
)
const _CAUSALITY_BUT_PATTERN: String = "(?i)(?<![\\p{L}\\p{N}_])(?:but|но)(?![\\p{L}\\p{N}_])"
const _CAUSALITY_THEREFORE_PATTERN: String = (
	"(?i)(?<![\\p{L}\\p{N}_])(?:therefore|поэтому|следовательно)(?![\\p{L}\\p{N}_])"
)
const _CAUSALITY_AND_THEN_PATTERN: String = (
	"(?i)(?<![\\p{L}\\p{N}_])(?:and\\s+then|[аи]\\s+(?:потом|затем))(?![\\p{L}\\p{N}_])"
)

static var _beat_id_regex: RegEx = null
static var _beat_id_regex_attempted: bool = false
static var _causality_regex_cache: Dictionary = {}
static var _phrase_regex_cache: Dictionary = {}


## Validates a chapter treatment for beat coverage, causality, clichés, and macro-framework terms.
static func validate_treatment(
	text: String,
	planned_beats: Array[Dictionary],
	framework_id: String = "none",
	_lang: String = "en"
) -> Dictionary:
	var issues: Array[Dictionary] = []
	var think_count: int = count_think_blocks(text)
	var has_think: bool = think_count > 0
	if has_think:
		issues.append({
			"severity": "warning",
			"code": "leaked_think_blocks",
			"params": {"count": think_count}
		})
	var visible_text: String = strip_think_blocks(text) if has_think else text
	var clean_text: String = visible_text.strip_edges()
	var planned_ids: Array[int] = _collect_planned_beat_ids(planned_beats)
	if clean_text.is_empty():
		issues.append({"severity": "error", "code": "empty_treatment", "params": {}})
		return _build_treatment_report(
			issues, planned_ids, [], planned_ids.duplicate(), 0, 0, 0, [], [], has_think
		)

	var lower_text: String = clean_text.to_lower()
	var mentioned_beats: Dictionary = _extract_mentioned_beat_ids(lower_text, planned_ids)
	var covered_ids: Array[int] = []
	var missing_ids: Array[int] = []
	for bid: int in planned_ids:
		if mentioned_beats.has(bid):
			covered_ids.append(bid)
		else:
			missing_ids.append(bid)
	if not missing_ids.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_beats",
			"params": {
				"ids": missing_ids,
				"covered": covered_ids.size(),
				"total": planned_ids.size()
			}
		})

	var but_count: int = _count_pattern(lower_text, _CAUSALITY_BUT_PATTERN)
	var therefore_count: int = _count_pattern(lower_text, _CAUSALITY_THEREFORE_PATTERN)
	var and_then_count: int = _count_pattern(lower_text, _CAUSALITY_AND_THEN_PATTERN)
	var expected_links: int = maxi(0, planned_beats.size() - 1)
	if expected_links > 0 and (but_count == 0 or therefore_count == 0):
		issues.append({
			"severity": "warning",
			"code": "low_causality",
			"params": {
				"but_count": but_count,
				"therefore_count": therefore_count,
				"expected": expected_links
			}
		})
	if and_then_count > 0:
		issues.append({
			"severity": "warning",
			"code": "and_then_connector",
			"params": {"count": and_then_count}
		})

	var cliches: Array[String] = _detect_cliches_lower(lower_text)
	if not cliches.is_empty():
		issues.append({
			"severity": "warning",
			"code": "cliches_found",
			"params": {"matches": cliches, "count": cliches.size()}
		})

	var missing_fw: Array[String] = _check_framework_terms(lower_text, framework_id)
	if not missing_fw.is_empty():
		issues.append({
			"severity": "info",
			"code": "missing_framework_terms",
			"params": {"framework_id": framework_id, "terms": missing_fw}
		})

	return _build_treatment_report(
		issues, planned_ids, covered_ids, missing_ids,
		but_count, therefore_count, and_then_count, cliches, missing_fw, has_think
	)


## Validates a Fountain screenplay draft for code fences, headings, parentheticals, and clichés.
static func validate_fountain(fountain_text: String) -> Dictionary:
	var issues: Array[Dictionary] = []
	var think_count: int = count_think_blocks(fountain_text)
	var has_think: bool = think_count > 0
	if has_think:
		issues.append({
			"severity": "warning",
			"code": "leaked_think_blocks",
			"params": {"count": think_count}
		})
	var visible_text: String = strip_think_blocks(fountain_text) if has_think else fountain_text
	var normalized: String = visible_text.replace("\r\n", "\n")
	var clean_text: String = normalized.strip_edges()
	var empty_lines: Array[int] = []
	var empty_cliches: Array[String] = []
	if clean_text.is_empty():
		issues.append({"severity": "info", "code": "empty_fountain", "params": {}})
		var empty_flags: Dictionary = _summarize_issue_flags(issues)
		return {
			"valid": not bool(empty_flags["has_errors"]) and not bool(empty_flags["has_warnings"]),
			"has_errors": bool(empty_flags["has_errors"]),
			"has_warnings": bool(empty_flags["has_warnings"]),
			"has_code_fences": false,
			"has_think_blocks": has_think,
			"has_scene_heading": false,
			"unclosed_parenthetical_lines": empty_lines,
			"cliche_matches": empty_cliches,
			"issues": issues
		}

	var raw_lines: PackedStringArray = normalized.split("\n")
	var fence_count: int = 0
	var has_scene_heading: bool = false
	var unclosed_parens: Array[int] = []
	for i: int in range(raw_lines.size()):
		var trimmed: String = raw_lines[i].strip_edges()
		if trimmed.begins_with("```"):
			fence_count += 1
			continue
		if trimmed.is_empty():
			continue
		if _is_scene_heading_line(trimmed):
			has_scene_heading = true
		if _is_unclosed_parenthetical(trimmed):
			unclosed_parens.append(i + 1)

	var has_fences: bool = fence_count > 0
	if has_fences:
		issues.append({
			"severity": "error",
			"code": "markdown_code_fences",
			"params": {"count": fence_count}
		})
	if not has_scene_heading:
		issues.append({
			"severity": "warning",
			"code": "missing_scene_heading",
			"params": {}
		})
	if not unclosed_parens.is_empty():
		issues.append({
			"severity": "warning",
			"code": "unclosed_parenthetical",
			"params": {"lines": unclosed_parens}
		})

	var cliches: Array[String] = detect_cliches(clean_text)
	if not cliches.is_empty():
		issues.append({
			"severity": "warning",
			"code": "cliches_found",
			"params": {"matches": cliches, "count": cliches.size()}
		})

	var flags: Dictionary = _summarize_issue_flags(issues)
	return {
		"valid": not bool(flags["has_errors"]) and not bool(flags["has_warnings"]),
		"has_errors": bool(flags["has_errors"]),
		"has_warnings": bool(flags["has_warnings"]),
		"has_code_fences": has_fences,
		"has_think_blocks": has_think,
		"has_scene_heading": has_scene_heading,
		"unclosed_parenthetical_lines": unclosed_parens,
		"cliche_matches": cliches,
		"issues": issues
	}


## Deterministically strips `<think>...</think>` blocks and orphaned think tags from `text`.
static func strip_think_blocks(text: String) -> String:
	return ReasoningStreamFilterCls.strip_think_blocks(text)


## Counts leaked `<think>` blocks or orphaned think tags in `text`.
static func count_think_blocks(text: String) -> int:
	return ReasoningStreamFilterCls.count_think_blocks(text)


## Deterministically strips markdown code fence lines (` ```... `) while preserving scene content.
static func strip_markdown_fences(text: String) -> String:
	var normalized: String = text.replace("\r\n", "\n")
	var raw_lines: PackedStringArray = normalized.split("\n")
	var kept: Array[String] = []
	var removed_any: bool = false
	for line: String in raw_lines:
		if line.strip_edges().begins_with("```"):
			removed_any = true
			continue
		kept.append(line)
	if not removed_any:
		return text
	while not kept.is_empty() and kept[0].strip_edges().is_empty():
		kept.remove_at(0)
	while not kept.is_empty() and kept[kept.size() - 1].strip_edges().is_empty():
		kept.remove_at(kept.size() - 1)
	return "\n".join(kept)


## Detects English and Russian anti-slop cliché phrases in `text` (case-insensitive).
static func detect_cliches(text: String) -> Array[String]:
	return _detect_cliches_lower(text.to_lower())


## Detects English and Russian anti-slop cliché phrases in already-lowercased `lower_text`.
static func _detect_cliches_lower(lower_text: String) -> Array[String]:
	var found: Array[String] = []
	for phrase: String in CLICHES_EN:
		if _contains_phrase(lower_text, phrase):
			found.append(phrase)
	for phrase: String in CLICHES_RU:
		if _contains_phrase(lower_text, phrase):
			found.append(phrase)
	return found


## Builds the structured treatment validation report dictionary from computed metrics and issues.
static func _build_treatment_report(
	issues: Array[Dictionary],
	planned_ids: Array[int],
	covered_ids: Array[int],
	missing_ids: Array[int],
	but_count: int,
	therefore_count: int,
	and_then_count: int,
	cliches: Array[String],
	missing_fw: Array[String],
	has_think_blocks: bool = false
) -> Dictionary:
	var flags: Dictionary = _summarize_issue_flags(issues)
	return {
		"valid": not bool(flags["has_errors"]) and not bool(flags["has_warnings"]),
		"has_errors": bool(flags["has_errors"]),
		"has_warnings": bool(flags["has_warnings"]),
		"has_think_blocks": has_think_blocks,
		"issues": issues,
		"metrics": {
			"planned_beats_count": planned_ids.size(),
			"covered_beats_count": covered_ids.size(),
			"missing_beat_ids": missing_ids,
			"but_count": but_count,
			"therefore_count": therefore_count,
			"and_then_count": and_then_count,
			"cliche_matches": cliches,
			"missing_framework_terms": missing_fw,
			"has_think_blocks": has_think_blocks
		}
	}


## Summarizes whether `issues` contains any error or warning severity entries.
static func _summarize_issue_flags(issues: Array[Dictionary]) -> Dictionary:
	var has_errors: bool = false
	var has_warnings: bool = false
	for issue: Dictionary in issues:
		var sev: String = str(issue.get("severity", ""))
		if sev == "error":
			has_errors = true
		elif sev == "warning":
			has_warnings = true
	return {"has_errors": has_errors, "has_warnings": has_warnings}


## Extracts unique ordered KGB beat IDs (`1..55`) from `planned_beats` rows.
static func _collect_planned_beat_ids(planned_beats: Array[Dictionary]) -> Array[int]:
	var out: Array[int] = []
	for row: Dictionary in planned_beats:
		var bids_var: Variant = row.get("beat_ids")
		if bids_var is Array:
			var bids: Array = bids_var
			for b_var: Variant in bids:
				var bid: int = int(b_var)
				if bid >= 1 and bid <= 55 and not out.has(bid):
					out.append(bid)
	return out


## Returns the lazily compiled regex for extracting beat IDs (`1..55`) from lowercased text.
static func _get_beat_id_regex() -> RegEx:
	if not _beat_id_regex_attempted:
		_beat_id_regex_attempted = true
		var rx: RegEx = RegEx.new()
		if rx.compile(_BEAT_ID_PATTERN) == OK:
			_beat_id_regex = rx
	return _beat_id_regex


## Returns a lazily compiled regex from `cache` for `key` and `pattern`, or `null` on compile error.
static func _get_cached_regex(cache: Dictionary, key: String, pattern: String) -> RegEx:
	if cache.has(key):
		var cached_var: Variant = cache[key]
		if cached_var is RegEx:
			var cached_rx: RegEx = cached_var
			return cached_rx
		return null
	var rx: RegEx = RegEx.new()
	if rx.compile(pattern) != OK:
		cache[key] = null
		return null
	cache[key] = rx
	return rx


## Returns the lazily compiled word-bounded regex for a literal `phrase`.
static func _get_phrase_regex(phrase: String) -> RegEx:
	if _phrase_regex_cache.has(phrase):
		var cached_var: Variant = _phrase_regex_cache[phrase]
		if cached_var is RegEx:
			var cached_rx: RegEx = cached_var
			return cached_rx
		return null
	var escaped: String = _escape_regex(phrase)
	var pattern: String = "(?i)(?<![\\p{L}\\p{N}_])%s(?![\\p{L}\\p{N}_])" % escaped
	return _get_cached_regex(_phrase_regex_cache, phrase, pattern)


## Extracts all mentioned KGB beat IDs (`1..55`) from `lower_text` into a Dictionary set.
static func _extract_mentioned_beat_ids(
	lower_text: String,
	planned_ids: Array[int]
) -> Dictionary:
	var mentioned: Dictionary = {}
	var rx: RegEx = _get_beat_id_regex()
	if rx == null:
		for bid: int in planned_ids:
			if lower_text.contains("#%d" % bid):
				mentioned[bid] = true
		return mentioned
	var matches: Array[RegExMatch] = rx.search_all(lower_text)
	for m: RegExMatch in matches:
		var id_str: String = m.get_string(1)
		if id_str.is_empty():
			id_str = m.get_string(2)
		if id_str.is_empty():
			continue
		var bid: int = int(id_str)
		if bid >= 1 and bid <= 55:
			mentioned[bid] = true
	return mentioned


## Counts non-overlapping regex matches for `pattern` in already-lowercased `lower_text`.
static func _count_pattern(lower_text: String, pattern: String) -> int:
	var rx: RegEx = _get_cached_regex(_causality_regex_cache, pattern, pattern)
	if rx == null:
		return 0
	return rx.search_all(lower_text).size()


## Returns true when `lower_text` contains `phrase` bounded by non-letter/digit characters.
static func _contains_phrase(lower_text: String, phrase: String) -> bool:
	var rx: RegEx = _get_phrase_regex(phrase)
	if rx == null:
		return lower_text.contains(phrase)
	return rx.search(lower_text) != null


## Escapes regex metacharacters in a literal phrase string.
static func _escape_regex(literal: String) -> String:
	var special: String = "\\.^$|?*+()[]{}"
	var out: String = ""
	for i: int in range(literal.length()):
		var ch: String = literal.substr(i, 1)
		if special.contains(ch):
			out += "\\" + ch
		else:
			out += ch
	return out


## Checks whether macro-framework anchor terms appear in `lower_text`; returns missing labels.
static func _check_framework_terms(lower_text: String, framework_id: String) -> Array[String]:
	var fw_key: String = framework_id.to_lower().strip_edges()
	var groups_var: Variant = FRAMEWORK_TERMS.get(fw_key)
	if not (groups_var is Array):
		return []
	var groups: Array = groups_var
	var matched_count: int = 0
	var missing_labels: Array[String] = []
	for g_var: Variant in groups:
		if not (g_var is Dictionary):
			continue
		var g: Dictionary = g_var
		var pats_var: Variant = g.get("patterns")
		var matched: bool = false
		if pats_var is Array:
			var pats: Array = pats_var
			for p_var: Variant in pats:
				if _contains_phrase(lower_text, str(p_var)):
					matched = true
					break
		if matched:
			matched_count += 1
		else:
			missing_labels.append(str(g.get("label", "")))
	if matched_count >= 2:
		return []
	return missing_labels


## Returns true if `trimmed` is a Fountain scene heading (`INT.`, `EXT.`, or forced `.HEADING`).
static func _is_scene_heading_line(trimmed: String) -> bool:
	var upper: String = trimmed.to_upper()
	for pref: String in SCENE_HEADING_PREFIXES:
		if upper.begins_with(pref):
			return true
	return trimmed.begins_with(".") and not trimmed.begins_with("..") and trimmed.length() > 1


## Returns true if `trimmed` begins a Fountain parenthetical without a closing `)`.
static func _is_unclosed_parenthetical(trimmed: String) -> bool:
	if not trimmed.begins_with("("):
		return false
	return trimmed.count("(") > trimmed.count(")")
