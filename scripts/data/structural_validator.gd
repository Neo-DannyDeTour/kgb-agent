## Stateless deterministic validator for treatments, Fountain scenes, and anti-slop craft rules.
class_name StructuralValidator
extends RefCounted

## Shared reasoning stream filter preload for deterministic `<think>` tag detection and stripping.
const ReasoningStreamFilterCls = preload("res://scripts/ai/reasoning_stream_filter.gd")

## Data-driven rules helper for 10 frameworks, non-KGB decks, Propp, craft lenses, and entities.
const RulesCls = preload("res://scripts/data/structural_validator_rules.gd")

## Acyclic Propp archetype and framework_meta helper for beat-scoped Fountain Propp checks.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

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


## Validate helpers below delegate `<think>` stripping to `ReasoningStreamFilterCls`.


## Validates a chapter treatment for beat/card coverage, causality, clichés, frameworks, Propp,
## craft lens rules, and tagged entities. Optional `context` preserves backward compatibility.
static func validate_treatment(
	text: String,
	planned_beats: Array[Dictionary],
	framework_id: String = "none",
	_lang: String = "en",
	context: Dictionary = {}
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
	var stripped_text: String = strip_think_blocks(text) if has_think else text
	var think_stripped: bool = stripped_text != text
	var clean_text: String = stripped_text.strip_edges()
	var lower_text: String = clean_text.to_lower()
	var cov: Dictionary = RulesCls.check_beat_coverage(lower_text, planned_beats)
	var planned_cnt: int = int(cov.get("planned_count", 0))
	var covered_cnt: int = int(cov.get("covered_count", 0))
	var missing_ids: Array[int] = _to_int_array(cov.get("missing_kgb_ids"))
	var missing_cards: Array[String] = _to_str_array(cov.get("missing_card_labels"))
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
		var empty_extra: Dictionary = {
			"missing_card_labels": missing_cards,
			"missing_propp_moves": [],
			"missing_propp_archetypes": [],
			"craft_lens_violations": [],
			"missing_entities": [],
			"think_stripped": think_stripped,
			"has_think_blocks": has_think,
			"expected_transitions": expected_links,
			"explicit_branch_count": explicit_branch_count,
			"addressed_branch_labels": [] as Array[String],
			"unaddressed_branch_labels": choice_labels.duplicate()
		}
		return _build_treatment_report(
			issues, planned_cnt, 0, missing_ids, 0, 0, 0, [], [], empty_extra
		)
	if not missing_ids.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_beats",
			"params": {
				"ids": missing_ids,
				"covered": covered_cnt,
				"total": planned_cnt
			}
		})
	if not missing_cards.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_cards",
			"params": {
				"labels": missing_cards,
				"covered": covered_cnt,
				"total": planned_cnt
			}
		})

	var but_count: int = _count_pattern(lower_text, _CAUSALITY_BUT_PATTERN)
	var therefore_count: int = _count_pattern(lower_text, _CAUSALITY_THEREFORE_PATTERN)
	var and_then_count: int = _count_pattern(lower_text, _CAUSALITY_AND_THEN_PATTERN)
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

	var addressed_branches: Array[String] = []
	var unaddressed_branches: Array[String] = []
	for lbl: String in choice_labels:
		if lower_text.contains(lbl.to_lower()):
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

	var cliches: Array[String] = _detect_cliches_lower(lower_text)
	if not cliches.is_empty():
		issues.append({
			"severity": "warning",
			"code": "cliches_found",
			"params": {"matches": cliches, "count": cliches.size()}
		})

	var subtype: String = str(context.get("subtype", "")).strip_edges()
	var fw_override_var: Variant = context.get("frameworks_data")
	var fw_override: Dictionary = fw_override_var if fw_override_var is Dictionary else {}
	var missing_fw: Array[String] = RulesCls.check_framework_terms(
		lower_text, framework_id, subtype, fw_override
	)
	if not missing_fw.is_empty():
		issues.append({
			"severity": "info",
			"code": "missing_framework_terms",
			"params": {"framework_id": framework_id, "terms": missing_fw}
		})

	var propp_res: Dictionary = RulesCls.check_propp_constraints(lower_text, clean_text, context)
	var missing_moves: Array[String] = _to_str_array(propp_res.get("missing_moves"))
	var missing_arch: Array[String] = _to_str_array(propp_res.get("missing_archetypes"))
	if not missing_moves.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_propp_moves",
			"params": {
				"missing": missing_moves.slice(0, mini(8, missing_moves.size())),
				"covered": int(propp_res.get("covered_moves", 0)),
				"total": int(propp_res.get("total_moves", 0))
			}
		})
	if not missing_arch.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_propp_archetypes",
			"params": {"missing": missing_arch}
		})

	var lens_id: String = str(context.get("craft_lens_id", "none")).strip_edges()
	var lens_res: Dictionary = RulesCls.check_craft_lens(lower_text, clean_text, lens_id, false)
	var lens_matches: Array[String] = _to_str_array(lens_res.get("matches"))
	var lens_reason: String = str(lens_res.get("reason", ""))
	var lens_hint: String = str(lens_res.get("rule_hint", ""))
	if bool(lens_res.get("violated", false)):
		issues.append({
			"severity": "warning",
			"code": "craft_lens_violation",
			"params": {
				"lens_id": lens_id,
				"matches": lens_matches,
				"reason": lens_reason,
				"rule_hint": lens_hint
			}
		})

	var ent_res: Dictionary = RulesCls.check_entity_constraints(
		lower_text, clean_text, planned_beats, context, false
	)
	var missing_ents: Array[String] = _to_str_array(ent_res.get("missing_entities"))
	if not missing_ents.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_tagged_entities",
			"params": {"names": missing_ents, "count": missing_ents.size()}
		})

	var extra_metrics: Dictionary = {
		"missing_card_labels": missing_cards,
		"missing_propp_moves": missing_moves,
		"missing_propp_archetypes": missing_arch,
		"craft_lens_violations": lens_matches,
		"missing_entities": missing_ents,
		"think_stripped": think_stripped,
		"has_think_blocks": has_think,
		"expected_transitions": expected_links,
		"explicit_branch_count": explicit_branch_count,
		"addressed_branch_labels": addressed_branches,
		"unaddressed_branch_labels": unaddressed_branches
	}
	return _build_treatment_report(
		issues, planned_cnt, covered_cnt, missing_ids,
		but_count, therefore_count, and_then_count, cliches, missing_fw, extra_metrics
	)


## Validates a Fountain screenplay draft for fences, headings, parentheticals, clichés, craft lens,
## Propp constraints, outgoing branch labels, tagged entities, and strict-lore character cues.
## Optional `context` preserves compatibility.
static func validate_fountain(
	fountain_text: String,
	context: Dictionary = {}
) -> Dictionary:
	var issues: Array[Dictionary] = []
	var think_count: int = count_think_blocks(fountain_text)
	var has_think: bool = think_count > 0
	if has_think:
		issues.append({
			"severity": "warning",
			"code": "leaked_think_blocks",
			"params": {"count": think_count}
		})
	var stripped: String = strip_think_blocks(fountain_text) if has_think else fountain_text
	var think_stripped: bool = stripped != fountain_text
	var normalized: String = stripped.replace("\r\n", "\n")
	var clean_text: String = normalized.strip_edges()
	var lower_text: String = clean_text.to_lower()
	var beat_list: Array[Dictionary] = _collect_context_beats(context)
	var branch_stats: Dictionary = _collect_branch_stats(beat_list, context.has("beats"))
	var explicit_branch_count: int = int(branch_stats.get("explicit_branch_count", 0))
	var choice_labels: Array[String] = _to_str_array(branch_stats.get("choice_labels"))
	var empty_lines: Array[int] = []
	var empty_strs: Array[String] = []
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
			"cliche_matches": empty_strs,
			"missing_propp_moves": [] as Array[String],
			"missing_propp_archetypes": [] as Array[String],
			"explicit_branch_count": explicit_branch_count,
			"addressed_branch_labels": [] as Array[String],
			"unaddressed_branch_labels": choice_labels.duplicate(),
			"missing_entities": empty_strs,
			"unregistered_speakers": empty_strs,
			"craft_lens_violations": empty_strs,
			"think_stripped": think_stripped,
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

	var lens_id: String = str(context.get("craft_lens_id", "none")).strip_edges()
	var lens_res: Dictionary = RulesCls.check_craft_lens(lower_text, clean_text, lens_id, true)
	var lens_matches: Array[String] = _to_str_array(lens_res.get("matches"))
	var lens_reason: String = str(lens_res.get("reason", ""))
	var lens_hint: String = str(lens_res.get("rule_hint", ""))
	if bool(lens_res.get("violated", false)):
		issues.append({
			"severity": "warning",
			"code": "craft_lens_violation",
			"params": {
				"lens_id": lens_id,
				"matches": lens_matches,
				"reason": lens_reason,
				"rule_hint": lens_hint
			}
		})

	var addressed_branches: Array[String] = []
	var unaddressed_branches: Array[String] = []
	for lbl: String in choice_labels:
		if lower_text.contains(lbl.to_lower()):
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

	var propp_ctx: Dictionary = _scope_fountain_propp_context(context, beat_list)
	var propp_res: Dictionary = RulesCls.check_propp_constraints(lower_text, clean_text, propp_ctx)
	var missing_moves: Array[String] = _to_str_array(propp_res.get("missing_moves"))
	var missing_arch: Array[String] = _to_str_array(propp_res.get("missing_archetypes"))
	if not missing_moves.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_propp_moves",
			"params": {
				"missing": missing_moves.slice(0, mini(8, missing_moves.size())),
				"covered": int(propp_res.get("covered_moves", 0)),
				"total": int(propp_res.get("total_moves", 0))
			}
		})
	if not missing_arch.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_propp_archetypes",
			"params": {"missing": missing_arch}
		})

	var ent_res: Dictionary = RulesCls.check_entity_constraints(
		lower_text, clean_text, beat_list, context, true
	)
	var missing_ents: Array[String] = _to_str_array(ent_res.get("missing_entities"))
	var unreg_cues: Array[String] = _to_str_array(ent_res.get("unregistered_cues"))
	if not missing_ents.is_empty():
		issues.append({
			"severity": "warning",
			"code": "missing_tagged_entities",
			"params": {"names": missing_ents, "count": missing_ents.size()}
		})
	if not unreg_cues.is_empty():
		issues.append({
			"severity": "warning",
			"code": "unregistered_character_cues",
			"params": {"speakers": unreg_cues, "count": unreg_cues.size()}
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
		"missing_propp_moves": missing_moves,
		"missing_propp_archetypes": missing_arch,
		"explicit_branch_count": explicit_branch_count,
		"addressed_branch_labels": addressed_branches,
		"unaddressed_branch_labels": unaddressed_branches,
		"missing_entities": missing_ents,
		"unregistered_speakers": unreg_cues,
		"craft_lens_violations": lens_matches,
		"think_stripped": think_stripped,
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
		if RulesCls.contains_phrase(lower_text, phrase):
			found.append(phrase)
	for phrase: String in CLICHES_RU:
		if RulesCls.contains_phrase(lower_text, phrase):
			found.append(phrase)
	return found


## Builds the structured treatment validation report dictionary from computed metrics and issues.
static func _build_treatment_report(
	issues: Array[Dictionary],
	planned_count: int,
	covered_count: int,
	missing_ids: Array[int],
	but_count: int,
	therefore_count: int,
	and_then_count: int,
	cliches: Array[String],
	missing_fw: Array[String],
	extra: Dictionary = {}
) -> Dictionary:
	var flags: Dictionary = _summarize_issue_flags(issues)
	var addr_var: Variant = extra.get("addressed_branch_labels")
	var unaddr_var: Variant = extra.get("unaddressed_branch_labels")
	var metrics: Dictionary = {
		"planned_beats_count": planned_count,
		"covered_beats_count": covered_count,
		"missing_beat_ids": missing_ids,
		"missing_card_labels": extra.get("missing_card_labels", []),
		"but_count": but_count,
		"therefore_count": therefore_count,
		"and_then_count": and_then_count,
		"cliche_matches": cliches,
		"missing_framework_terms": missing_fw,
		"missing_propp_moves": extra.get("missing_propp_moves", []),
		"missing_propp_archetypes": extra.get("missing_propp_archetypes", []),
		"craft_lens_violations": extra.get("craft_lens_violations", []),
		"missing_entities": extra.get("missing_entities", []),
		"think_stripped": bool(extra.get("think_stripped", false)),
		"expected_transitions": int(extra.get("expected_transitions", 0)),
		"explicit_branch_count": int(extra.get("explicit_branch_count", 0)),
		"addressed_branch_labels": addr_var if addr_var is Array else [],
		"unaddressed_branch_labels": unaddr_var if unaddr_var is Array else []
	}
	var has_think_val: bool = bool(extra.get("has_think_blocks", false))
	return {
		"valid": not bool(flags["has_errors"]) and not bool(flags["has_warnings"]),
		"has_errors": bool(flags["has_errors"]),
		"has_warnings": bool(flags["has_warnings"]),
		"has_think_blocks": has_think_val,
		"issues": issues,
		"metrics": metrics
	}


## Counts explicit outgoing branch transitions, implicit linear transitions, and unique labels.
static func _collect_branch_stats(
	planned_beats: Array[Dictionary],
	validate_targets: bool = true
) -> Dictionary:
	var explicit_count: int = 0
	var implicit_linear: int = 0
	var choice_labels: Array[String] = []
	var seen_labels: Dictionary = {}
	var live_targets: Dictionary = (
		_build_live_branch_targets(planned_beats) if validate_targets else {}
	)
	var last_idx: int = planned_beats.size() - 1
	for idx: int in range(planned_beats.size()):
		var row: Dictionary = planned_beats[idx]
		var cur_ch: String = str(row.get("chapter_id", "")).strip_edges()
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
				if validate_targets and not _is_live_branch_target(target, cur_ch, live_targets):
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


## Builds lookup sets of live target identifiers from `planned_beats`.
static func _build_live_branch_targets(planned_beats: Array[Dictionary]) -> Dictionary:
	var composites: Dictionary = {}
	var uids: Dictionary = {}
	var uids_no_ch: Dictionary = {}
	var chapter_seqs: Dictionary = {}
	var seqs: Dictionary = {}
	var legacy: Dictionary = {}
	for row: Dictionary in planned_beats:
		var ch_id: String = str(row.get("chapter_id", "")).strip_edges()
		var uid: String = str(row.get("beat_uid", "")).strip_edges()
		var seq: String = str(row.get("seq_code", "")).strip_edges()
		if not uid.is_empty():
			uids[uid] = true
			if ch_id.is_empty():
				uids_no_ch[uid] = true
			else:
				composites["%s::%s" % [ch_id, uid]] = true
			legacy["beat_%s" % uid.to_lower()] = true
		if not seq.is_empty():
			seqs[seq] = true
			if not ch_id.is_empty():
				chapter_seqs["%s::%s" % [ch_id, seq]] = true
		if not seq.is_empty() and not uid.is_empty():
			legacy["seq_%s_%s" % [seq.to_lower(), uid.to_lower()]] = true
	return {
		"composites": composites,
		"uids": uids,
		"uids_no_ch": uids_no_ch,
		"chapter_seqs": chapter_seqs,
		"seqs": seqs,
		"legacy": legacy
	}


## Returns true if `target` resolves to a live beat in `live_targets`.
static func _is_live_branch_target(
	target: String,
	cur_ch: String,
	live_targets: Dictionary
) -> bool:
	var composites: Dictionary = live_targets["composites"]
	var uids: Dictionary = live_targets["uids"]
	var uids_no_ch: Dictionary = live_targets["uids_no_ch"]
	var chapter_seqs: Dictionary = live_targets["chapter_seqs"]
	var seqs: Dictionary = live_targets["seqs"]
	var legacy: Dictionary = live_targets["legacy"]
	if target.contains("::"):
		if composites.has(target) or chapter_seqs.has(target):
			return true
		var sep_idx: int = target.rfind("::")
		var uid_part: String = target.substr(sep_idx + 2).strip_edges()
		return uids_no_ch.has(uid_part)
	if not cur_ch.is_empty():
		var local_key: String = "%s::%s" % [cur_ch, target]
		if composites.has(local_key) or chapter_seqs.has(local_key):
			return true
	if uids.has(target) or seqs.has(target):
		return true
	return legacy.has(target.to_lower())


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


## Counts non-overlapping regex matches for `pattern` in `lower_text`.
static func _count_pattern(lower_text: String, pattern: String) -> int:
	var rx: RegEx = RulesCls._get_regex(pattern)
	if rx == null:
		return 0
	return rx.search_all(lower_text).size()


## Extracts beat dictionaries from Fountain validation `context` (`beat` or `beats`).
static func _collect_context_beats(context: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var b_var: Variant = context.get("beat")
	if b_var is Dictionary and not (b_var as Dictionary).is_empty():
		out.append(b_var as Dictionary)
	var arr_var: Variant = context.get("beats")
	if arr_var is Array:
		for item_var: Variant in (arr_var as Array):
			if item_var is Dictionary:
				out.append(item_var as Dictionary)
	return out


## Scopes `context["propp"]` and `context["propp_archetypes"]` to `beat_list`'s Propp symbols and
## spheres when beats carry Propp `framework_meta`; clears Propp context for non-Propp beats, and
## falls back to `context` only when `beat_list` is empty.
static func _scope_fountain_propp_context(
	context: Dictionary,
	beat_list: Array[Dictionary]
) -> Dictionary:
	if beat_list.is_empty():
		return context
	var scoped_symbols: Array[String] = []
	for beat: Dictionary in beat_list:
		var meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
			beat.get("framework_meta")
		)
		if meta.is_empty() or str(meta.get("framework_id", "")) != "propp":
			continue
		var sym: String = str(meta.get("propp_symbol", "")).strip_edges()
		if not sym.is_empty() and not scoped_symbols.has(sym):
			scoped_symbols.append(sym)
	if scoped_symbols.is_empty():
		var cleared_ctx: Dictionary = context.duplicate()
		cleared_ctx["propp"] = {}
		cleared_ctx["propp_archetypes"] = {}
		return cleared_ctx

	var scoped_ctx: Dictionary = context.duplicate()
	var propp_var: Variant = context.get("propp")
	if propp_var is Dictionary and not (propp_var as Dictionary).is_empty():
		var all_tokens: Array[Dictionary] = RulesCls._collect_propp_tokens(propp_var as Dictionary)
		var matched_tokens: Array[Dictionary] = []
		for tok: Dictionary in all_tokens:
			var tok_sym: String = str(tok.get("symbol", tok.get("raw", ""))).strip_edges()
			if scoped_symbols.has(tok_sym):
				matched_tokens.append(tok)
		scoped_ctx["propp"] = {"tokens": matched_tokens} if not matched_tokens.is_empty() else {}

	var arch_var: Variant = context.get("propp_archetypes")
	if arch_var is Dictionary and not (arch_var as Dictionary).is_empty():
		var arch: Dictionary = arch_var
		var allowed_spheres: Array[String] = []
		for sym: String in scoped_symbols:
			for sphere: String in ProppArchetypeLinksCls.get_spheres_for_symbol(sym):
				if not allowed_spheres.has(sphere):
					allowed_spheres.append(sphere)
		var scoped_arch: Dictionary = {}
		for sphere: String in allowed_spheres:
			if arch.has(sphere):
				scoped_arch[sphere] = arch[sphere]
		scoped_ctx["propp_archetypes"] = scoped_arch
	return scoped_ctx


## Converts a Variant array to `Array[int]`.
static func _to_int_array(arr_var: Variant) -> Array[int]:
	var out: Array[int] = []
	if arr_var is Array:
		for item_var: Variant in (arr_var as Array):
			out.append(int(item_var))
	return out


## Converts a Variant array to `Array[String]`.
static func _to_str_array(arr_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr_var is Array:
		for item_var: Variant in (arr_var as Array):
			out.append(str(item_var))
	return out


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
