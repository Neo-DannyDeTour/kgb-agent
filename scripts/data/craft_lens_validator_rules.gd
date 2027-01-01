## Deterministic, offline per-lens craft validation rules for StructuralValidatorRules.
extends RefCounted

## Abstract/telling English phrases flagged for Formalist and anti-telling lenses.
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

## Abstract/telling Russian phrases flagged for Formalist and anti-telling lenses.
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

## Weak additive connectors flagged under causality-focused craft lenses.
const WEAK_CONNECTORS: Array[String] = [
	"and then",
	"а потом",
	"и потом",
	"а затем",
	"и затем"
]

## Explicit causal transition cues in EN and RU.
const CAUSAL_SIGNALS: Array[String] = [
	"but", "therefore", "because", "consequently", "however", "instead", "so that",
	"forces", "triggers", "causes", "leads to", "as a result", "yet",
	"но", "поэтому", "следовательно", "потому что", "однако", "вместо этого",
	"из-за этого", "в результате", "вынуждает", "приводит к", "зато"
]

## Concrete obstacle, conflict, resistance, or reversal cues in EN and RU.
const OBSTACLE_SIGNALS: Array[String] = [
	"but", "obstacle", "conflict", "blocked", "blocks", "jams", "jammed", "fails", "failed",
	"refuses", "refused", "denies", "denied", "trapped", "ambush", "locked", "sabotage",
	"betrays", "betrayed", "threat", "danger", "dilemma", "resistance", "against", "however",
	"prevents", "stops", "collapses", "breaks", "broken", "interrupted", "forces", "forced",
	"wrong", "crisis", "cost", "friction", "counter", "detour", "delay", "delays",
	"но", "препятств", "конфликт", "заблокир", "заклинил", "провал", "отказ", "ловушк",
	"засад", "заперт", "саботаж", "преда", "угроз", "опасност", "дилемм", "сопротивлен",
	"против", "однако", "мешает", "останавлива", "рушится", "сломал", "сорвал", "вынужд",
	"не так", "кризис", "цена", "трени", "обход", "затормож", "прегражд"
]

## Forward-facing hook, mystery, shift, or escalation cues in EN and RU.
const HOOK_SIGNALS: Array[String] = [
	"what if", "who", "why", "mystery", "unknown", "signal", "next", "meanwhile",
	"suddenly", "reveals", "revealed", "discovers", "discovered", "vanishes", "vanished",
	"looms", "unanswered", "countdown", "warning", "shift", "cost", "escalates",
	"complication", "worse", "wrong", "before", "until", "still", "yet", "cliffhanger",
	"что если", "кто", "почему", "тайна", "неизвестн", "сигнал", "дальше", "тем временем",
	"внезапно", "раскрывает", "обнаруживает", "исчезает", "надвигается", "вопрос",
	"отсчёт", "предупрежден", "сдвиг", "цена", "обостряется", "осложнен", "хуже",
	"не так", "прежде чем", "пока", "всё ещё", "угроза", "крючок"
]

## Premature peaceful resolution phrases flagged under tension-delay lenses.
const PREMATURE_RESOLUTION_PHRASES: Array[String] = [
	"everything works out",
	"everyone is safe",
	"peacefully resolved",
	"no further trouble",
	"all problems are solved",
	"happily ever after",
	"всё благополучно решается",
	"все в безопасности",
	"мирно разрешается",
	"больше нет проблем",
	"все проблемы решены"
]

## Speech-tag verbs used to detect dialogue-heavy treatments without visual staging.
const TREATMENT_SPEECH_CUES: Array[String] = [
	"says", "asks", "replies", "explains", "tells", "argues", "whispers", "shouts",
	"говорит", "спрашивает", "отвечает", "объясняет", "рассказывает", "спорит", "шепчет", "кричит"
]

## Concrete visual/physical action cues expected alongside dialogue in treatments.
const TREATMENT_VISUAL_CUES: Array[String] = [
	"opens", "locks", "climbs", "grabs", "pulls", "pushes", "runs", "duck", "hides",
	"smashes", "cuts", "draws", "aims", "fires", "drops", "throws", "unlocks", "scans",
	"flashes", "flickers", "slams", "crawls", "steps", "leans", "lifts", "breaks",
	"открывает", "запирает", "лезет", "хватает", "тянет", "толкает", "бежит", "прячется",
	"ломает", "режет", "достаёт", "целится", "стреляет", "бросает", "взламывает",
	"вспыхивает", "мигает", "хлопает", "ползёт", "шагает", "поднимает", "разбивает"
]

## Lens IDs mapped to the causality rule family.
const CAUSALITY_LENSES: Array[String] = [
	"stone_parker_but_therefore",
	"shklovsky:fabula_vs_syuzhet",
	"gaiman_ideas",
	"pixar_22_rules"
]

## Lens IDs mapped to the obstacle/conflict friction rule family.
const OBSTACLE_LENSES: Array[String] = [
	"sorkin_intention_obstacle",
	"shklovsky:obstacle_gag",
	"mckee_story",
	"verducci_11_steps"
]


## Evaluates deterministic per-lens rules and returns structured violation metadata.
static func check_craft_lens(
	lower_text: String,
	raw_text: String,
	craft_lens_id: String,
	is_fountain: bool,
	contains_phrase_fn: Callable,
	fountain_ratio_fn: Callable
) -> Dictionary:
	var lens: String = craft_lens_id.strip_edges().to_lower()
	if lens.is_empty() or lens == "none":
		return _ok_result()
	if lens.begins_with("literature_sites:"):
		lens = lens.substr(lens.find(":") + 1).strip_edges()

	var result: Dictionary = _ok_result()
	if lens == "shklovsky:visual_vs_dialogue" or lens == "shklovsky_screenwriting":
		result = _check_visual_vs_dialogue(
			lower_text, raw_text, is_fountain, contains_phrase_fn, fountain_ratio_fn
		)
	elif CAUSALITY_LENSES.has(lens):
		result = _check_causality_lens(lower_text, contains_phrase_fn)
	elif OBSTACLE_LENSES.has(lens):
		result = _check_obstacle_lens(lower_text, contains_phrase_fn)
	elif lens == "stranger_things" or lens.begins_with("stranger_things:") or (
		lens == "thesis_on_story_notes"
	):
		result = _check_hooks_and_tension_lens(lower_text, raw_text, lens, contains_phrase_fn)
	else:
		result = _check_abstraction_lens(lower_text, contains_phrase_fn)
	return result


## Returns a clean non-violated result dictionary.
static func _ok_result() -> Dictionary:
	return {"violated": false, "matches": [] as Array[String], "reason": "", "rule_hint": ""}


## Checks abstract/telling phrases for Formalist, ostranenie, and show-don't-tell lenses.
static func _check_abstraction_lens(
	lower_text: String,
	contains_phrase_fn: Callable
) -> Dictionary:
	var found: Array[String] = []
	for phrase: String in ABSTRACT_PHRASES_EN:
		if bool(contains_phrase_fn.call(lower_text, phrase)):
			found.append(phrase)
	for phrase: String in ABSTRACT_PHRASES_RU:
		if bool(contains_phrase_fn.call(lower_text, phrase)):
			found.append(phrase)
	if not found.is_empty():
		return {
			"violated": true,
			"matches": found,
			"reason": "abstraction",
			"rule_hint": "replace_abstract_telling"
		}
	return _ok_result()


## Checks visual action vs. dialogue balance in both Fountain scenes and treatments.
static func _check_visual_vs_dialogue(
	lower_text: String,
	raw_text: String,
	is_fountain: bool,
	contains_phrase_fn: Callable,
	fountain_ratio_fn: Callable
) -> Dictionary:
	var found: Array[String] = []
	if is_fountain:
		var ratio: Dictionary = fountain_ratio_fn.call(raw_text) as Dictionary
		var dlg_lines: int = int(ratio.get("dialogue", 0))
		var act_lines: int = int(ratio.get("action", 0))
		if dlg_lines >= 6 and act_lines == 0:
			found.append("dialogue-only (%d lines, 0 visual action)" % dlg_lines)
		elif dlg_lines >= 8 and act_lines > 0 and dlg_lines >= act_lines * 4:
			found.append("dialogue-heavy (%d dialogue vs %d action lines)" % [dlg_lines, act_lines])
	else:
		var speech_hits: int = _count_phrase_hits(lower_text, TREATMENT_SPEECH_CUES, contains_phrase_fn)
		var quote_chars: int = _count_quoted_chars(raw_text)
		var total_chars: int = maxi(1, raw_text.length())
		var quote_ratio: float = float(quote_chars) / float(total_chars)
		var has_visual: bool = _has_any_phrase(lower_text, TREATMENT_VISUAL_CUES, contains_phrase_fn)
		if (speech_hits >= 3 and not has_visual) or (quote_ratio >= 0.55 and raw_text.length() >= 60):
			found.append(
				"dialogue-heavy treatment (%d speech cues, %d%% quoted)"
				% [speech_hits, int(round(quote_ratio * 100.0))]
			)
	if not found.is_empty():
		return {
			"violated": true,
			"matches": found,
			"reason": "visual_vs_dialogue",
			"rule_hint": "add_visual_action_beats"
		}
	return _check_abstraction_lens(lower_text, contains_phrase_fn)


## Checks weak 'and then' chains and missing BUT/THEREFORE causal transitions.
static func _check_causality_lens(
	lower_text: String,
	contains_phrase_fn: Callable
) -> Dictionary:
	var found: Array[String] = []
	for weak: String in WEAK_CONNECTORS:
		if bool(contains_phrase_fn.call(lower_text, weak)):
			found.append(weak)
	var has_causal: bool = _has_any_phrase(lower_text, CAUSAL_SIGNALS, contains_phrase_fn)
	if not has_causal and lower_text.length() >= 45:
		found.append("missing BUT/THEREFORE causal transition")
	if not found.is_empty():
		return {
			"violated": true,
			"matches": found,
			"reason": "causality",
			"rule_hint": "enforce_but_therefore_causality"
		}
	return _ok_result()


## Checks presence of obstacle, conflict, resistance, or dramatic friction signals.
static func _check_obstacle_lens(
	lower_text: String,
	contains_phrase_fn: Callable
) -> Dictionary:
	if lower_text.length() < 30:
		return _ok_result()
	if not _has_any_signal(lower_text, OBSTACLE_SIGNALS, contains_phrase_fn):
		return {
			"violated": true,
			"matches": ["missing obstacle or conflict friction"] as Array[String],
			"reason": "obstacle_conflict",
			"rule_hint": "add_intention_and_obstacle"
		}
	return _ok_result()


## Checks Stranger Things / Thesis on Story tension, complications, and forward-facing hooks.
static func _check_hooks_and_tension_lens(
	lower_text: String,
	raw_text: String,
	lens: String,
	contains_phrase_fn: Callable
) -> Dictionary:
	var found: Array[String] = []
	for phrase: String in PREMATURE_RESOLUTION_PHRASES:
		if bool(contains_phrase_fn.call(lower_text, phrase)):
			found.append(phrase)
	var needs_conflict: bool = (lens != "stranger_things:1" and lens != "stranger_things:4")
	var needs_hook: bool = (lens != "stranger_things:2")
	if lower_text.length() >= 35:
		if needs_conflict and not _has_any_signal(lower_text, OBSTACLE_SIGNALS, contains_phrase_fn):
			found.append("missing conflict or complication")
		var has_hook: bool = (
			raw_text.contains("?") or _has_any_signal(lower_text, HOOK_SIGNALS, contains_phrase_fn)
		)
		if needs_hook and not has_hook:
			found.append("missing forward-facing hook or unresolved question")
	if not found.is_empty():
		return {
			"violated": true,
			"matches": found,
			"reason": "hooks_and_tension",
			"rule_hint": "add_complication_and_forward_hook"
		}
	return _ok_result()


## Returns true if `lower_text` matches any phrase via `contains_phrase_fn`.
static func _has_any_phrase(
	lower_text: String,
	phrases: Array[String],
	contains_phrase_fn: Callable
) -> bool:
	for p: String in phrases:
		if bool(contains_phrase_fn.call(lower_text, p)):
			return true
	return false


## Returns true if `lower_text` matches any whole phrase or Cyrillic stem signal.
static func _has_any_signal(
	lower_text: String,
	signals: Array[String],
	contains_phrase_fn: Callable
) -> bool:
	for sig: String in signals:
		if sig.length() >= 5 and _is_cyrillic_stem(sig):
			if lower_text.contains(sig):
				return true
		elif bool(contains_phrase_fn.call(lower_text, sig)):
			return true
	return false


## Counts how many phrases from `phrases` appear in `lower_text`.
static func _count_phrase_hits(
	lower_text: String,
	phrases: Array[String],
	contains_phrase_fn: Callable
) -> int:
	var hits: int = 0
	for p: String in phrases:
		if bool(contains_phrase_fn.call(lower_text, p)):
			hits += 1
	return hits


## Counts characters enclosed inside straight or guillemet quotation marks.
static func _count_quoted_chars(raw_text: String) -> int:
	var inside_dq: bool = false
	var inside_guil: bool = false
	var quoted: int = 0
	for i: int in range(raw_text.length()):
		var ch: String = raw_text.substr(i, 1)
		if ch == "\"":
			inside_dq = not inside_dq
		elif ch == "«":
			inside_guil = true
		elif ch == "»":
			inside_guil = false
		elif inside_dq or inside_guil:
			quoted += 1
	return quoted


## Returns true if `text` starts with a Cyrillic character (supports Russian inflected stems).
static func _is_cyrillic_stem(text: String) -> bool:
	if text.is_empty():
		return false
	var code: int = text.unicode_at(0)
	return code >= 0x0400 and code <= 0x04FF
