## Beat-aligned treatment windowing helper for screenplay AI drafting prompts.
class_name TreatmentWindow
extends RefCounted

## Default maximum character budget for Stage 3 treatment context in screenplay prompts.
const DEFAULT_MAX_CHARS: int = 1800

## Minimum and maximum opening anchor sizes (chars) when windowing long treatments.
const MIN_ANCHOR_CHARS: int = 180
const MAX_ANCHOR_CHARS: int = 360

## Separator inserted between the opening anchor and the beat-aligned prose window.
const WINDOW_SEPARATOR: String = "\n[...]\n"

## Roman numeral lookup for matching explicit Act headings (Acts 1-5).
const ROMAN_ACTS: Array[String] = ["I", "II", "III", "IV", "V"]


## Computes normalized [0.0, 1.0] progress for `beat` within its chapter.
static func compute_beat_progress(
	ch_beats: Array[Dictionary],
	target_idx: int,
	beat: Dictionary,
	act_count: int = 3
) -> float:
	var safe_acts: int = maxi(1, act_count)
	var target_act: int = int(beat.get("act", -1))
	if target_act >= 0 and safe_acts > 1:
		var clamped_act: int = clampi(target_act, 0, safe_acts - 1)
		var act_start: float = float(clamped_act) / float(safe_acts)
		var act_end: float = float(clamped_act + 1) / float(safe_acts)
		var in_act_count: int = 0
		var pos_in_act: int = -1
		for idx: int in range(ch_beats.size()):
			var b: Dictionary = ch_beats[idx]
			if int(b.get("act", -1)) == target_act:
				if idx == target_idx:
					pos_in_act = in_act_count
				in_act_count += 1
		if pos_in_act >= 0 and in_act_count > 0:
			var local_t: float = (float(pos_in_act) + 0.5) / float(in_act_count)
			return lerpf(act_start, act_end, local_t)
		return lerpf(act_start, act_end, 0.5)
	if target_idx >= 0 and not ch_beats.is_empty():
		return (float(target_idx) + 0.5) / float(ch_beats.size())
	return 0.0


## Extracts a bounded treatment excerpt: opening anchor + window centered on target act/beat.
static func extract_beat_aligned_excerpt(
	text: String,
	max_chars: int = DEFAULT_MAX_CHARS,
	progress: float = -1.0,
	target_act: int = -1,
	act_count: int = 3
) -> String:
	var clean: String = text.strip_edges()
	if max_chars <= 0 or clean.length() <= max_chars:
		return clean
	var eff_progress: float = _resolve_progress(progress, target_act, act_count)
	var anchor_budget: int = clampi(int(max_chars * 0.2), MIN_ANCHOR_CHARS, MAX_ANCHOR_CHARS)
	var window_budget: int = maxi(1, max_chars - anchor_budget - WINDOW_SEPARATOR.length())
	var window_start: int = _compute_window_start(
		clean, eff_progress, target_act, anchor_budget, window_budget
	)
	if window_start <= anchor_budget + 32:
		return _truncate_head(clean, max_chars)
	var anchor: String = _trim_end_boundary(clean.substr(0, anchor_budget))
	var snapped_start: int = _snap_start_boundary(clean, window_start)
	var rem_budget: int = max_chars - anchor.length() - WINDOW_SEPARATOR.length()
	if rem_budget <= 16:
		return _truncate_head(clean, max_chars)
	var window_slice: String = _extract_window_slice(clean, snapped_start, rem_budget)
	var combined: String = anchor + WINDOW_SEPARATOR + window_slice
	if combined.length() > max_chars:
		return _truncate_head(combined, max_chars)
	return combined


## Resolves effective [0.0, 1.0] progress from explicit progress or act index.
static func _resolve_progress(progress: float, target_act: int, act_count: int) -> float:
	if progress >= 0.0:
		return clampf(progress, 0.0, 1.0)
	if target_act >= 0 and act_count > 1:
		var safe_acts: int = maxi(1, act_count)
		var clamped_act: int = clampi(target_act, 0, safe_acts - 1)
		return (float(clamped_act) + 0.5) / float(safe_acts)
	return 0.0


## Computes starting character offset for the beat-aligned prose window.
static func _compute_window_start(
	clean: String,
	eff_progress: float,
	target_act: int,
	anchor_budget: int,
	window_budget: int
) -> int:
	var max_start: int = maxi(0, clean.length() - window_budget)
	if target_act > 0:
		var act_pos: int = _find_act_heading_offset(clean, target_act + 1, anchor_budget)
		if act_pos > anchor_budget:
			return clampi(act_pos, 0, max_start)
	var center: int = int(round(eff_progress * float(clean.length())))
	var raw_start: int = center - int(window_budget / 2.0)
	return clampi(raw_start, 0, max_start)


## Finds an explicit EN/RU Act heading offset (e.g. `Act 3`, `ACT III`, `Акт 3`) beyond `min_pos`.
static func _find_act_heading_offset(clean: String, act_num: int, min_pos: int) -> int:
	if act_num < 1 or act_num > ROMAN_ACTS.size():
		return -1
	var lower: String = clean.to_lower()
	var roman: String = ROMAN_ACTS[act_num - 1].to_lower()
	var patterns: Array[String] = [
		"act %d" % act_num,
		"act %s" % roman,
		"акт %d" % act_num,
		"акт %s" % roman
	]
	var best: int = -1
	for pat: String in patterns:
		var pos: int = lower.find(pat, min_pos)
		if pos >= min_pos and (best < 0 or pos < best):
			best = pos
	if best < 0:
		return -1
	var line_start: int = clean.rfind("\n", best)
	return line_start + 1 if line_start >= min_pos else best


## Truncates `clean` from the start to `max_chars` with an ellipsis suffix.
static func _truncate_head(clean: String, max_chars: int) -> String:
	if clean.length() <= max_chars:
		return clean
	var keep: int = maxi(1, max_chars - 3)
	return _trim_end_boundary(clean.substr(0, keep)) + "..."


## Extracts the target window slice starting at `start_idx` within `budget` characters.
static func _extract_window_slice(clean: String, start_idx: int, budget: int) -> String:
	var available: int = clean.length() - start_idx
	if available <= budget:
		return clean.substr(start_idx).strip_edges()
	var keep: int = maxi(1, budget - 3)
	return _trim_end_boundary(clean.substr(start_idx, keep)) + "..."


## Trims trailing partial word when a whitespace boundary exists in the last 64 chars.
static func _trim_end_boundary(chunk: String) -> String:
	var trimmed: String = chunk.strip_edges()
	var min_cut: int = maxi(0, trimmed.length() - 64)
	for i: int in range(trimmed.length() - 1, min_cut, -1):
		var ch: String = trimmed.substr(i, 1)
		if ch == "\n" or ch == " " or ch == "\t":
			var candidate: String = trimmed.substr(0, i).strip_edges()
			if not candidate.is_empty():
				return candidate
	return trimmed


## Advances `start_idx` slightly forward to avoid starting mid-word.
static func _snap_start_boundary(clean: String, start_idx: int) -> int:
	if start_idx <= 0 or start_idx >= clean.length():
		return clampi(start_idx, 0, clean.length())
	var prev_ch: String = clean.substr(start_idx - 1, 1)
	if prev_ch == "\n" or prev_ch == " " or prev_ch == "\t":
		return start_idx
	var limit: int = mini(clean.length(), start_idx + 48)
	for i: int in range(start_idx, limit):
		var ch: String = clean.substr(i, 1)
		if ch == "\n" or ch == " " or ch == "\t":
			return mini(i + 1, clean.length())
	return start_idx
