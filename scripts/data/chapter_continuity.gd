## Bounded rolling chapter recaps and cross-chapter boundary carryover helpers.
class_name ChapterContinuity
extends RefCounted

## Strict total character budget across all prior-chapter recaps injected into prompts.
const MAX_PRIOR_CONTINUITY_CHARS: int = 1600
## Preferred maximum characters for the immediately preceding chapter (N-1).
const RECENT_MAX_CHARS: int = 480
## Preferred maximum characters for the second most recent prior chapter (N-2).
const NEAR_RECENT_MAX_CHARS: int = 300
## Preferred maximum characters for older prior chapters (N-3 and earlier).
const OLDER_MAX_CHARS: int = 150
## Minimum body characters per chapter before trimming older entries on very large campaigns.
const MIN_ENTRY_BODY_CHARS: int = 36
## Maximum source treatment characters sent to AI when summarizing a single chapter recap.
const MAX_SUMMARIZE_SOURCE_CHARS: int = 3200


## Returns the raw recap text for a chapter: explicit continuity_summary, else story_text/mission.
static func get_chapter_recap_source(chapter: Dictionary) -> String:
	var summary: String = str(chapter.get("continuity_summary", "")).strip_edges()
	if not summary.is_empty():
		return summary
	var story: String = str(chapter.get("story_text", "")).strip_edges()
	if not story.is_empty():
		return story
	return str(chapter.get("mission", "")).strip_edges()


## Truncates continuity text cleanly to `max_chars` with an ellipsis suffix when exceeding budget.
static func cap_continuity_text(
	text: String,
	max_chars: int = MAX_PRIOR_CONTINUITY_CHARS
) -> String:
	var clean: String = text.strip_edges()
	if max_chars <= 0 or clean.length() <= max_chars:
		return clean
	if max_chars <= 3:
		return clean.substr(0, max_chars)
	return clean.substr(0, max_chars - 3).strip_edges() + "..."


## Builds a strictly bounded, recency-weighted prior-chapters recap block in chapter array order.
static func build_prior_chapters_recap(
	project: Dictionary,
	active_chapter_id: String,
	lang: String = "en",
	max_chars: int = MAX_PRIOR_CONTINUITY_CHARS
) -> String:
	var chapters: Array = _get_chapters_array(project)
	var active_idx: int = _find_chapter_index(chapters, active_chapter_id)
	if active_idx <= 0 or max_chars <= 0:
		return ""
	var entries: Array[Dictionary] = _collect_prior_entries(chapters, active_idx, lang)
	if entries.is_empty():
		return ""
	var fitted: Array[Dictionary] = _trim_entries_to_fit_prefixes(entries, max_chars)
	if fitted.is_empty():
		return ""
	var lines: Array[String] = _format_weighted_entries(fitted, max_chars)
	return cap_continuity_text("\n".join(lines), max_chars)


## Resolves the cross-chapter neighbor beat (`direction`: -1 for prev chapter, +1 for next).
static func get_boundary_neighbor_beat(
	project: Dictionary,
	active_chapter_id: String,
	direction: int,
	beat_scripts: Dictionary,
	collect_beats_fn: Callable,
	build_summary_fn: Callable
) -> Dictionary:
	var chapters: Array = _get_chapters_array(project)
	var active_idx: int = _find_chapter_index(chapters, active_chapter_id)
	if active_idx < 0 or direction == 0:
		return {}
	var step: int = -1 if direction < 0 else 1
	var idx: int = active_idx + step
	while idx >= 0 and idx < chapters.size():
		var ch_var: Variant = chapters[idx]
		if ch_var is Dictionary:
			var ch: Dictionary = ch_var
			var ch_id: String = str(ch.get("id", "")).strip_edges()
			if not ch_id.is_empty():
				var beats_var: Variant = collect_beats_fn.call(project, ch_id)
				if beats_var is Array and not (beats_var as Array).is_empty():
					var beats_arr: Array = beats_var
					var pick_idx: int = beats_arr.size() - 1 if step < 0 else 0
					var pick_var: Variant = beats_arr[pick_idx]
					if pick_var is Dictionary:
						var summary_var: Variant = build_summary_fn.call(pick_var, beat_scripts)
						if summary_var is Dictionary:
							var summary: Dictionary = (summary_var as Dictionary).duplicate(true)
							summary["cross_chapter"] = true
							summary["from_chapter_id"] = ch_id
							summary["from_chapter_title"] = str(ch.get("title", "")).strip_edges()
							return summary
		idx += step
	return {}


## Builds system and user prompts to summarize a chapter into a concise continuity recap.
static func build_chapter_recap_prompt(
	chapter: Dictionary,
	bible: Dictionary,
	beats_rows: Array[Dictionary],
	lang: String = "en"
) -> Dictionary:
	var is_ru: bool = (lang == "ru")
	var target_lang: String = "Russian" if is_ru else "English"
	var sys_parts: Array[String] = [
		"You are a narrative continuity editor writing concise chapter recaps in %s."
		% target_lang,
		"Write 2 to 4 crisp sentences summarizing ONLY concrete plot outcomes, "
		+ "character state changes, acquired items/clues, and unresolved hooks at the end "
		+ "of this chapter. Do not add markdown headings, bullet lists, or meta commentary."
	]
	if bool(bible.get("strict_user_lore", false)):
		sys_parts.append(
			"STRICT USER LORE CONSTRAINT: Stick strictly to the events, names, and facts "
			+ "provided below. Do NOT invent new characters, factions, or plot twists."
		)
	var lines: Array[String] = []
	var ch_title: String = str(chapter.get("title", "")).strip_edges()
	if not ch_title.is_empty():
		lines.append(("ГЛАВА: %s" if is_ru else "CHAPTER: %s") % ch_title)
	var mission: String = str(chapter.get("mission", "")).strip_edges()
	if not mission.is_empty():
		lines.append(("МИССИЯ ГЛАВЫ:\n%s" if is_ru else "CHAPTER MISSION:\n%s") % mission)
	var story: String = cap_continuity_text(
		str(chapter.get("story_text", "")), MAX_SUMMARIZE_SOURCE_CHARS
	)
	if not story.is_empty():
		lines.append(("ТЕКСТ ГЛАВЫ:\n%s" if is_ru else "CHAPTER TREATMENT:\n%s") % story)
	var beat_lines: Array[String] = _format_compact_beats(beats_rows)
	if not beat_lines.is_empty():
		lines.append("БИТЫ ГЛАВЫ:" if is_ru else "CHAPTER BEATS:")
		lines.append("\n".join(beat_lines))
	lines.append(
		"ЗАДАЧА: Составь краткий итог этой главы (до 400 символов) для переноса в следующие главы."
		if is_ru else
		"TASK: Write a concise continuity recap of this chapter (under 400 characters) "
		+ "to carry forward into subsequent chapters."
	)
	return {
		"system": "\n\n".join(sys_parts),
		"user": "\n\n".join(lines)
	}


## Returns true if the chapter has any story, mission, or beats to summarize.
static func has_summarizable_content(chapter: Dictionary, beats_rows: Array[Dictionary]) -> bool:
	if not str(chapter.get("story_text", "")).strip_edges().is_empty():
		return true
	if not str(chapter.get("mission", "")).strip_edges().is_empty():
		return true
	return not beats_rows.is_empty()


## Extracts `project["chapters"]` safely as an Array.
static func _get_chapters_array(project: Dictionary) -> Array:
	var chs_var: Variant = project.get("chapters")
	return chs_var if chs_var is Array else []


## Returns the 0-based array index of `chapter_id` inside `chapters`, or -1 if missing.
static func _find_chapter_index(chapters: Array, chapter_id: String) -> int:
	var clean_id: String = chapter_id.strip_edges()
	if clean_id.is_empty():
		return -1
	for i: int in range(chapters.size()):
		var item_var: Variant = chapters[i]
		if item_var is Dictionary:
			var ch: Dictionary = item_var
			if str(ch.get("id", "")).strip_edges() == clean_id:
				return i
	return -1


## Collects normalized prior chapter entries with recency weights and preferred caps.
static func _collect_prior_entries(
	chapters: Array,
	active_idx: int,
	lang: String
) -> Array[Dictionary]:
	var is_ru: bool = (lang == "ru")
	var entries: Array[Dictionary] = []
	for i: int in range(active_idx):
		var item_var: Variant = chapters[i]
		if not (item_var is Dictionary):
			continue
		var ch: Dictionary = item_var
		var raw_text: String = _collapse_whitespace(get_chapter_recap_source(ch))
		if raw_text.is_empty():
			continue
		var ch_title: String = _collapse_whitespace(str(ch.get("title", "")))
		if ch_title.is_empty():
			ch_title = ("Глава %d" if is_ru else "Chapter %d") % (i + 1)
		ch_title = cap_continuity_text(ch_title, 48)
		var prefix: String = (
			"- [Гл. %d: %s] " if is_ru else "- [Ch. %d: %s] "
		) % [i + 1, ch_title]
		var dist: int = active_idx - i
		var weight: int = 3 if dist == 1 else (2 if dist == 2 else 1)
		var pref_max: int = (
			RECENT_MAX_CHARS if dist == 1
			else (NEAR_RECENT_MAX_CHARS if dist == 2 else OLDER_MAX_CHARS)
		)
		entries.append({
			"prefix": prefix,
			"text": raw_text,
			"weight": weight,
			"pref_max": pref_max
		})
	return entries


## Drops oldest entries only when prefix overhead alone would starve body space.
static func _trim_entries_to_fit_prefixes(
	entries: Array[Dictionary],
	max_chars: int
) -> Array[Dictionary]:
	var kept: Array[Dictionary] = entries.duplicate()
	while kept.size() > 1:
		var min_needed: int = maxi(0, kept.size() - 1)
		for entry: Dictionary in kept:
			min_needed += str(entry.get("prefix", "")).length() + MIN_ENTRY_BODY_CHARS
		if min_needed <= max_chars:
			break
		kept.remove_at(0)
	return kept


## Allocates character budgets across prior chapters favoring recent entries over older ones.
static func _format_weighted_entries(
	entries: Array[Dictionary],
	max_chars: int
) -> Array[String]:
	var overhead: int = maxi(0, entries.size() - 1)
	var total_weight: int = 0
	for entry: Dictionary in entries:
		overhead += str(entry.get("prefix", "")).length()
		total_weight += int(entry.get("weight", 1))
	var avail_body: int = maxi(0, max_chars - overhead)
	var allocs: Array[int] = _distribute_budgets(entries, avail_body, total_weight)
	var lines: Array[String] = []
	for i: int in range(entries.size()):
		var entry: Dictionary = entries[i]
		var body: String = cap_continuity_text(str(entry.get("text", "")), allocs[i])
		lines.append(str(entry.get("prefix", "")) + body)
	return lines


## Distributes `avail_body` across entries proportionally by recency weight, redistributing slack.
static func _distribute_budgets(
	entries: Array[Dictionary],
	avail_body: int,
	total_weight: int
) -> Array[int]:
	var count: int = entries.size()
	var allocs: Array[int] = []
	var caps: Array[int] = []
	var remaining: int = avail_body
	var safe_weight: int = maxi(1, total_weight)
	for i: int in range(count):
		var entry: Dictionary = entries[i]
		var cap_len: int = mini(str(entry.get("text", "")).length(), int(entry.get("pref_max", 150)))
		caps.append(cap_len)
		var share: int = int(floor(float(avail_body * int(entry.get("weight", 1))) / safe_weight))
		var take: int = mini(cap_len, maxi(1, share))
		allocs.append(take)
		remaining -= take
	var idx: int = count - 1
	while remaining > 0 and idx >= 0:
		var room: int = caps[idx] - allocs[idx]
		if room > 0:
			var add: int = mini(room, remaining)
			allocs[idx] += add
			remaining -= add
		idx -= 1
	return allocs


## Formats a compact list of placed beats for AI chapter summarization.
static func _format_compact_beats(beats_rows: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for row: Dictionary in beats_rows:
		var title: String = str(row.get("custom_title", "")).strip_edges()
		var notes: String = _collapse_whitespace(str(row.get("notes", "")))
		var seq: String = str(row.get("seq_code", "")).strip_edges()
		var label: String = title if not title.is_empty() else seq
		if label.is_empty() and notes.is_empty():
			continue
		var line: String = "- %s" % label if not label.is_empty() else "-"
		if not notes.is_empty():
			line += ": %s" % cap_continuity_text(notes, 160)
		out.append(line)
	return out


## Collapses newlines, tabs, and repeated spaces into a single clean line.
static func _collapse_whitespace(text: String) -> String:
	var s: String = text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ")
	s = s.replace("\t", " ").strip_edges()
	while s.contains("  "):
		s = s.replace("  ", " ")
	return s
