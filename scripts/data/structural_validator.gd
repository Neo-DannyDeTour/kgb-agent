## Stateless deterministic validator for treatments, Fountain scenes, and anti-slop craft rules.
class_name StructuralValidator
extends RefCounted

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


## Validates a chapter treatment for beat coverage, causality, clichés, and macro-framework terms.
static func validate_treatment(
	text: String,
	planned_beats: Array[Dictionary],
	framework_id: String = "none",
	_lang: String = "en"
) -> Dictionary:
	var issues: Array[Dictionary] = []
	var clean_text: String = text.strip_edges()
	var planned_ids: Array[int] = _collect_planned_beat_ids(planned_beats)
	var branch_stats: Dictionary = _collect_branch_stats(planned_beats)
	var explicit_branch_count: int = int(branch_stats.get("explicit_branch_count", 0))
	var expected_links: int = int(branch_stats.get("expected_transitions", 0))
	var choice_labels_var: Variant = branch_stats.get("choice_labels")
	var choice_labels: Array[String] = []
	if choice_labels_var is Array:
		for lbl_v: Variant in (choice_labels_var as Array):
			choice_labels.append(str(lbl_v))
	if clean_text.is_empty():
		issues.append({"severity": "error", "code": "empty_treatment", "params": {}})
		return _build_treatment_report(
			issues, planned_ids, [], planned_ids.duplicate(), 0, 0, 0, [], [],
			{
				"expected_transitions": expected_links,
				"explicit_branch_count": explicit_branch_count,
				"addressed_branch_labels": [] as Array[String],
				"unaddressed_branch_labels": choice_labels.duplicate()
			}
		)

	var covered_ids: Array[int] = []
	var missing_ids: Array[int] = []
	for bid: int in planned_ids:
		if _text_mentions_beat_id(clean_text, bid):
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

	var but_count: int = _count_pattern(
		clean_text, "(?i)(?<![\\p{L}\\p{N}_])(?:but|но)(?![\\p{L}\\p{N}_])"
	)
	var therefore_count: int = _count_pattern(
		clean_text, "(?i)(?<![\\p{L}\\p{N}_])(?:therefore|поэтому|следовательно)(?![\\p{L}\\p{N}_])"
	)
	var and_then_count: int = _count_pattern(
		clean_text,
		"(?i)(?<![\\p{L}\\p{N}_])(?:and\\s+then|[аи]\\s+(?:потом|затем))(?![\\p{L}\\p{N}_])"
	)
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

	var lower_clean: String = clean_text.to_lower()
	var addressed_branches: Array[String] = []
	var unaddressed_branches: Array[String] = []
	for lbl: String in choice_labels:
		if lower_clean.contains(lbl.to_lower()):
			addressed_branches.append(lbl)
		else:
			unaddressed_branches.append(lbl)
	if not unaddressed_branches.is_empty():
		issues.append({
			"severity": "warning",
			"code": "unaddressed_branches",
			"params": {
				"labels": unaddressed_branches,
				"addressed": addressed_branches.size(),
				"total": choice_labels.size()
			}
		})

	var cliches: Array[String] = detect_cliches(clean_text)
	if not cliches.is_empty():
		issues.append({
			"severity": "warning",
			"code": "cliches_found",
			"params": {"matches": cliches, "count": cliches.size()}
		})

	var missing_fw: Array[String] = _check_framework_terms(clean_text, framework_id)
	if not missing_fw.is_empty():
		issues.append({
			"severity": "info",
			"code": "missing_framework_terms",
			"params": {"framework_id": framework_id, "terms": missing_fw}
		})

	return _build_treatment_report(
		issues, planned_ids, covered_ids, missing_ids,
		but_count, therefore_count, and_then_count, cliches, missing_fw,
		{
			"expected_transitions": expected_links,
			"explicit_branch_count": explicit_branch_count,
			"addressed_branch_labels": addressed_branches,
			"unaddressed_branch_labels": unaddressed_branches
		}
	)


## Validates a Fountain screenplay draft for code fences, headings, parentheticals, and clichés.
static func validate_fountain(fountain_text: String) -> Dictionary:
	var issues: Array[Dictionary] = []
	var normalized: String = fountain_text.replace("\r\n", "\n")
	var clean_text: String = normalized.strip_edges()
	var empty_lines: Array[int] = []
	var empty_cliches: Array[String] = []
	if clean_text.is_empty():
		issues.append({"severity": "info", "code": "empty_fountain", "params": {}})
		return {
			"valid": true,
			"has_errors": false,
			"has_warnings": false,
			"has_code_fences": false,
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
		"has_scene_heading": has_scene_heading,
		"unclosed_parenthetical_lines": unclosed_parens,
		"cliche_matches": cliches,
		"issues": issues
	}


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
	var found: Array[String] = []
	var lower_text: String = text.to_lower()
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
	branch_metrics: Dictionary = {}
) -> Dictionary:
	var flags: Dictionary = _summarize_issue_flags(issues)
	var addr_var: Variant = branch_metrics.get("addressed_branch_labels")
	var unaddr_var: Variant = branch_metrics.get("unaddressed_branch_labels")
	return {
		"valid": not bool(flags["has_errors"]) and not bool(flags["has_warnings"]),
		"has_errors": bool(flags["has_errors"]),
		"has_warnings": bool(flags["has_warnings"]),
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
			"expected_transitions": int(branch_metrics.get("expected_transitions", 0)),
			"explicit_branch_count": int(branch_metrics.get("explicit_branch_count", 0)),
			"addressed_branch_labels": addr_var if addr_var is Array else [],
			"unaddressed_branch_labels": unaddr_var if unaddr_var is Array else []
		}
	}


## Counts explicit outgoing branch transitions, implicit linear transitions, and unique labels.
static func _collect_branch_stats(planned_beats: Array[Dictionary]) -> Dictionary:
	var explicit_count: int = 0
	var implicit_linear: int = 0
	var choice_labels: Array[String] = []
	var seen_labels: Dictionary = {}
	var last_idx: int = planned_beats.size() - 1
	for idx: int in range(planned_beats.size()):
		var row: Dictionary = planned_beats[idx]
		var links_var: Variant = row.get("links")
		var row_explicit: int = 0
		if links_var is Array:
			for link_var: Variant in (links_var as Array):
				if not (link_var is Dictionary):
					continue
				var link: Dictionary = link_var
				var target: String = str(link.get("target", "")).strip_edges()
				if target.is_empty():
					continue
				row_explicit += 1
				var lbl: String = str(link.get("label", "")).strip_edges()
				if not lbl.is_empty():
					var key: String = lbl.to_lower()
					if not seen_labels.has(key):
						seen_labels[key] = true
						choice_labels.append(lbl)
		if row_explicit > 0:
			explicit_count += row_explicit
		elif idx < last_idx:
			implicit_linear += 1
	return {
		"explicit_branch_count": explicit_count,
		"expected_transitions": explicit_count + implicit_linear,
		"choice_labels": choice_labels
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


## Returns true if `text` references KGB beat ID `bid` (e.g. `#12`, `Beat 12`, or `Бит 12`).
static func _text_mentions_beat_id(text: String, bid: int) -> bool:
	var lower_text: String = text.to_lower()
	var rx: RegEx = RegEx.new()
	var err: Error = rx.compile(
		"(?:(?<!\\d)#%d(?!\\d)|(?<![\\p{L}\\p{N}_])(?:beat|бит)\\s*#?%d(?!\\d))" % [bid, bid]
	)
	if err != OK:
		return lower_text.contains("#%d" % bid)
	return rx.search(lower_text) != null


## Counts non-overlapping regex matches for `pattern` in `text` (Unicode case-insensitive).
static func _count_pattern(text: String, pattern: String) -> int:
	var rx: RegEx = RegEx.new()
	if rx.compile(pattern) != OK:
		return 0
	return rx.search_all(text.to_lower()).size()


## Returns true when `lower_text` contains `phrase` bounded by non-letter/digit characters.
static func _contains_phrase(lower_text: String, phrase: String) -> bool:
	var escaped: String = _escape_regex(phrase)
	var rx: RegEx = RegEx.new()
	if rx.compile("(?i)(?<![\\p{L}\\p{N}_])%s(?![\\p{L}\\p{N}_])" % escaped) != OK:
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


## Checks whether macro-framework anchor terms appear in `text`; returns missing labels if weak.
static func _check_framework_terms(text: String, framework_id: String) -> Array[String]:
	var fw_key: String = framework_id.to_lower().strip_edges()
	var groups_var: Variant = FRAMEWORK_TERMS.get(fw_key)
	if not (groups_var is Array):
		return []
	var lower_text: String = text.to_lower()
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
