## Framework-agnostic pacing analytics and branching graph health metrics for V2 projects.
class_name PacingAnalytics
extends RefCounted

## Screenplay model preload for beat collection and link target resolution (acyclic).
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Propp archetype link helper preload for framework_meta normalization (acyclic).
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Maximum character length for truncated non-KGB histogram bar labels.
const MAX_SHORT_LABEL_LEN: int = 16

## Maximum signature beats selected for a chapter's Core Beat Set.
const INDIE_CORE_SET_MAX: int = 5

## Explicit unique beat denominator overrides for decks differing from raw framework lists.
const FRAMEWORK_DENOMINATORS: Dictionary = {
	"kgb": 55,
	"propp": 31,
	"campbell": 12
}

## Primary list keys per framework in `res://data/frameworks.json`.
const FRAMEWORK_LIST_KEYS: Dictionary = {
	"campbell": "stages",
	"harmon": "steps",
	"propp": "key_concepts",
	"borges": "cycles",
	"booker": "plots",
	"vonnegut": "shapes",
	"polti": "situations",
	"aristotle": "elements",
	"save_the_cat": "beats",
	"act_structures": "structures"
}

## Deterministic sort priority for framework entries with equal frequency counts.
const FRAMEWORK_SORT_ORDER: Dictionary = {
	"kgb": 0,
	"propp": 1,
	"campbell": 2,
	"harmon": 3,
	"save_the_cat": 4,
	"act_structures": 5,
	"aristotle": 6,
	"booker": 7,
	"borges": 8,
	"vonnegut": 9,
	"polti": 10,
	"custom": 11
}

## Cached per-framework unique beat denominators derived from `data/frameworks.json` + overrides.
static var _denominators_cache: Dictionary = {}


## Instrumentation counter incremented on every `compute_project_pacing_stats` call.
static var _compute_project_pacing_stats_calls: int = 0


## Computes project-wide pacing and branching graph health analytics across all chapters.
static func compute_project_pacing_stats(project: Dictionary) -> Dictionary:
	_compute_project_pacing_stats_calls += 1
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, "", false)
	var chapters_var: Variant = project.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var max_acts: int = _compute_max_acts(chapters, beats)

	var scr_var: Variant = project.get("script")
	var scr: Dictionary = scr_var if scr_var is Dictionary else {}
	var bs_var: Variant = scr.get("beat_scripts")
	var beat_scripts: Dictionary = bs_var if bs_var is Dictionary else {}

	var total_beats: int = 0
	var beat_frequency: Dictionary = {}
	var freq_entries_map: Dictionary = {}
	var framework_counts: Dictionary = {}
	var act_counts_map: Dictionary = {}
	var scripted_beats_count: int = 0

	for beat: Dictionary in beats:
		var act_idx: int = maxi(0, int(beat.get("act", 0)))
		act_counts_map[act_idx] = int(act_counts_map.get(act_idx, 0)) + 1

		var added: int = _accumulate_beat_identity(
			beat, beat_frequency, freq_entries_map, framework_counts
		)
		total_beats += added

		if _is_beat_scripted(beat, beat_scripts):
			scripted_beats_count += 1

	var per_act_counts: Array[int] = []
	for a_idx: int in range(max_acts):
		per_act_counts.append(int(act_counts_map.get(a_idx, 0)))

	var mix_info: Dictionary = _resolve_framework_mix(framework_counts, chapters)
	var frequency_entries: Array[Dictionary] = _build_sorted_frequency_entries(freq_entries_map)
	var branching: Dictionary = _compute_branching_health(beats)

	var total_cells: int = beats.size()
	var coverage_pct: float = (
		(100.0 * float(scripted_beats_count) / float(total_cells))
		if total_cells > 0 else 0.0
	)
	return {
		"chapter_count": chapters.size(),
		"total_cells": total_cells,
		"total_beats": total_beats,
		"unique_beats_count": freq_entries_map.size(),
		"unique_beats_max": int(mix_info.get("unique_beats_max", 0)),
		"framework_mix": str(mix_info.get("framework_mix", "kgb")),
		"framework_counts": framework_counts,
		"per_act_counts": per_act_counts,
		"beat_frequency": beat_frequency,
		"frequency_entries": frequency_entries,
		"scripted_beats_count": scripted_beats_count,
		"scripted_coverage_pct": coverage_pct,
		"branching": branching
	}


## Computes the maximum number of acts across chapter matrices and placed beats.
static func _compute_max_acts(chapters: Array, beats: Array[Dictionary]) -> int:
	var max_acts: int = 3
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			var ch_d: Dictionary = ch_var
			var mat_var: Variant = ch_d.get("matrix")
			if mat_var is Dictionary:
				var mat_d: Dictionary = mat_var
				max_acts = maxi(max_acts, clampi(int(mat_d.get("act_count", 3)), 1, 5))
	for beat: Dictionary in beats:
		max_acts = maxi(max_acts, maxi(0, int(beat.get("act", 0))) + 1)
	return max_acts


## Returns true if `beat` has non-empty screenplay text or cell notes.
static func _is_beat_scripted(beat: Dictionary, beat_scripts: Dictionary) -> bool:
	var ch_id: String = str(beat.get("chapter_id", ""))
	var beat_uid: String = str(beat.get("beat_uid", "")).strip_edges()
	var script_raw: String = ""
	if not beat_uid.is_empty():
		var skey: String = "%s::%s" % [ch_id, beat_uid]
		var val: Variant = beat_scripts.get(skey)
		if val is Dictionary:
			var entry: Dictionary = val
			script_raw = str(entry.get("fountain", entry.get("text", "")))
		elif val != null:
			script_raw = str(val)
	var notes_raw: String = str(beat.get("notes", ""))
	return not script_raw.strip_edges().is_empty() or not notes_raw.strip_edges().is_empty()


## Classifies `beat` across KGB, Propp, Campbell, or custom decks and updates frequency maps.
static func _accumulate_beat_identity(
	beat: Dictionary,
	beat_frequency: Dictionary,
	freq_entries_map: Dictionary,
	framework_counts: Dictionary
) -> int:
	var fw_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
		beat.get("framework_meta")
	)
	var valid_kgb_ids: Array[int] = _extract_valid_kgb_ids(beat)
	if fw_meta.is_empty() and not valid_kgb_ids.is_empty():
		for bid: int in valid_kgb_ids:
			beat_frequency[bid] = int(beat_frequency.get(bid, 0)) + 1
			var kgb_key: String = "kgb:%d" % bid
			_record_frequency_entry(
				freq_entries_map, kgb_key, "kgb", bid, "", "#%d" % bid, "", bid
			)
		framework_counts["kgb"] = int(framework_counts.get("kgb", 0)) + valid_kgb_ids.size()
		return valid_kgb_ids.size()

	if not fw_meta.is_empty():
		var fw_id: String = str(fw_meta.get("framework_id", "")).strip_edges().to_lower()
		var desc: Dictionary = _describe_framework_beat(beat, fw_meta, fw_id)
		_record_frequency_entry(
			freq_entries_map,
			str(desc["key"]),
			fw_id,
			0,
			str(desc["stage_id"]),
			str(desc["label"]),
			str(desc["tooltip"]),
			int(desc["sort_num"])
		)
		framework_counts[fw_id] = int(framework_counts.get(fw_id, 0)) + 1
		return 1

	var custom_desc: Dictionary = _describe_custom_beat(beat)
	_record_frequency_entry(
		freq_entries_map,
		str(custom_desc["key"]),
		"custom",
		0,
		"",
		str(custom_desc["label"]),
		str(custom_desc["tooltip"]),
		0
	)
	framework_counts["custom"] = int(framework_counts.get("custom", 0)) + 1
	return 1


## Extracts valid integer KGB beat IDs (`1..55`) from `beat["beat_ids"]`.
static func _extract_valid_kgb_ids(beat: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var bids_var: Variant = beat.get("beat_ids")
	if not (bids_var is Array):
		return out
	for b_var: Variant in (bids_var as Array):
		var bid: int = int(b_var)
		if bid >= 1 and bid <= 55:
			out.append(bid)
	return out


## Builds canonical key, short label, tooltip, and sort index for a Propp/Campbell/framework beat.
static func _describe_framework_beat(
	beat: Dictionary,
	fw_meta: Dictionary,
	fw_id: String
) -> Dictionary:
	var custom_title: String = str(beat.get("custom_title", "")).strip_edges()
	var stage_id: String = str(fw_meta.get("stage_id", "")).strip_edges()
	if fw_id == "propp":
		return _describe_propp_beat(beat, fw_meta, stage_id, custom_title)
	if fw_id == "campbell":
		return _describe_campbell_beat(beat, stage_id, custom_title)
	var fallback_id: String = _fallback_card_identity(beat, custom_title)
	var token: String = stage_id if not stage_id.is_empty() else fallback_id
	var label_src: String = custom_title if not custom_title.is_empty() else token
	return {
		"key": "%s:%s" % [fw_id, token.to_lower()],
		"stage_id": stage_id,
		"label": _truncate_label(label_src),
		"tooltip": label_src,
		"sort_num": 0
	}


## Builds canonical identity and display metadata for a Propp beat card.
static func _describe_propp_beat(
	beat: Dictionary,
	fw_meta: Dictionary,
	stage_id: String,
	custom_title: String
) -> Dictionary:
	var sym: String = str(fw_meta.get("propp_symbol", "")).strip_edges()
	var sub: String = str(fw_meta.get("propp_subtype", "")).strip_edges()
	var fn_num: int = -1
	if stage_id.begins_with("propp_"):
		var num_s: String = stage_id.trim_prefix("propp_")
		if num_s.is_valid_int():
			fn_num = num_s.to_int()
	if fn_num < 0 and not sym.is_empty():
		fn_num = ProppArchetypeLinksCls.get_symbol_number(sym)
	var norm_stage: String = stage_id
	if norm_stage.is_empty() and fn_num >= 0:
		norm_stage = "propp_%d" % fn_num
	var token: String = norm_stage
	if token.is_empty():
		token = sym if not sym.is_empty() else _fallback_card_identity(beat, custom_title)
	var short_lbl: String = sym
	if short_lbl.is_empty():
		short_lbl = sub if not sub.is_empty() else (
			_truncate_label(custom_title) if not custom_title.is_empty() else token
		)
	var tip: String = custom_title
	if tip.is_empty():
		tip = sub if not sub.is_empty() else (sym if not sym.is_empty() else token)
	return {
		"key": "propp:%s" % token.to_lower(),
		"stage_id": norm_stage,
		"label": _truncate_label(short_lbl),
		"tooltip": tip,
		"sort_num": maxi(0, fn_num)
	}


## Builds canonical identity and display metadata for a Campbell 12-stage beat card.
static func _describe_campbell_beat(
	beat: Dictionary,
	stage_id: String,
	custom_title: String
) -> Dictionary:
	var stage_num: int = 0
	if stage_id.begins_with("campbell_"):
		var num_s: String = stage_id.trim_prefix("campbell_")
		if num_s.is_valid_int():
			stage_num = num_s.to_int()
	var token: String = stage_id if not stage_id.is_empty() else _fallback_card_identity(
		beat, custom_title
	)
	var short_lbl: String = ""
	if not custom_title.is_empty():
		short_lbl = _truncate_label(custom_title)
	elif stage_num > 0:
		short_lbl = "S%d" % stage_num
	else:
		short_lbl = _truncate_label(token)
	var tip: String = custom_title if not custom_title.is_empty() else (
		"Stage %d" % stage_num if stage_num > 0 else token
	)
	return {
		"key": "campbell:%s" % token.to_lower(),
		"stage_id": stage_id,
		"label": short_lbl,
		"tooltip": tip,
		"sort_num": stage_num
	}


## Builds canonical identity and display metadata for a custom index card.
static func _describe_custom_beat(beat: Dictionary) -> Dictionary:
	var custom_title: String = str(beat.get("custom_title", "")).strip_edges()
	var token: String = _fallback_card_identity(beat, custom_title)
	var display_src: String = custom_title
	if display_src.is_empty():
		var seq: String = str(beat.get("seq_code", "")).strip_edges()
		var uid: String = str(beat.get("beat_uid", "")).strip_edges()
		if not seq.is_empty():
			display_src = "SEQ. %s" % seq
		elif not uid.is_empty():
			display_src = uid
		else:
			display_src = str(beat.get("coord", "")).strip_edges()
	return {
		"key": "custom:%s" % token,
		"label": _truncate_label(display_src),
		"tooltip": display_src
	}


## Returns normalized title or unique chapter/beat card identity when title is empty.
static func _fallback_card_identity(beat: Dictionary, custom_title: String) -> String:
	if not custom_title.is_empty():
		return custom_title.to_lower()
	var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
	var uid: String = str(beat.get("beat_uid", "")).strip_edges()
	if not uid.is_empty():
		return "%s::%s" % [ch_id, uid]
	return "%s::@%s" % [ch_id, str(beat.get("coord", "")).strip_edges()]


## Truncates a display label cleanly with an ellipsis when exceeding `MAX_SHORT_LABEL_LEN`.
static func _truncate_label(text: String) -> String:
	var clean: String = text.strip_edges()
	if clean.length() <= MAX_SHORT_LABEL_LEN:
		return clean
	return clean.substr(0, MAX_SHORT_LABEL_LEN - 1).strip_edges() + "…"


## Inserts or increments an entry inside `freq_entries_map`.
static func _record_frequency_entry(
	freq_entries_map: Dictionary,
	key: String,
	framework_id: String,
	beat_id: int,
	stage_id: String,
	label: String,
	tooltip: String,
	sort_num: int
) -> void:
	if freq_entries_map.has(key):
		var existing: Dictionary = freq_entries_map[key]
		existing["count"] = int(existing.get("count", 0)) + 1
		if str(existing.get("tooltip", "")).is_empty() and not tooltip.is_empty():
			existing["tooltip"] = tooltip
		return
	freq_entries_map[key] = {
		"key": key,
		"framework_id": framework_id,
		"beat_id": beat_id,
		"stage_id": stage_id,
		"label": label,
		"tooltip": tooltip,
		"sort_num": sort_num,
		"count": 1
	}


## Determines the active framework deck mix and unique beat denominator.
static func _resolve_framework_mix(
	framework_counts: Dictionary,
	chapters: Array
) -> Dictionary:
	var active_keys: Array[String] = []
	for k_var: Variant in framework_counts.keys():
		if int(framework_counts[k_var]) > 0:
			active_keys.append(str(k_var))

	if active_keys.is_empty():
		for ch_var: Variant in chapters:
			if not (ch_var is Dictionary):
				continue
			var mat_var: Variant = (ch_var as Dictionary).get("matrix")
			var src: String = "kgb"
			if mat_var is Dictionary:
				src = str((mat_var as Dictionary).get("deck_source", "kgb")).strip_edges().to_lower()
			if src.is_empty():
				src = "kgb"
			if not active_keys.has(src):
				active_keys.append(src)

	if active_keys.is_empty():
		return {"framework_mix": "kgb", "unique_beats_max": 55}
	if active_keys.size() == 1:
		var single_fw: String = active_keys[0]
		var denoms: Dictionary = _get_framework_denominators()
		var denom: int = int(denoms.get(single_fw, 0))
		return {"framework_mix": single_fw, "unique_beats_max": denom}
	return {"framework_mix": "mixed", "unique_beats_max": 0}


## Returns cached unique beat denominators derived from `res://data/frameworks.json` + overrides.
static func _get_framework_denominators() -> Dictionary:
	if not _denominators_cache.is_empty():
		return _denominators_cache
	var resolved: Dictionary = {}
	var fw_data: Dictionary = _read_json_dict("res://data/frameworks.json")
	for fw_id_var: Variant in FRAMEWORK_LIST_KEYS.keys():
		var fw_id: String = str(fw_id_var)
		var list_key: String = str(FRAMEWORK_LIST_KEYS[fw_id])
		var fw_entry_var: Variant = fw_data.get(fw_id)
		if fw_entry_var is Dictionary:
			var items_var: Variant = (fw_entry_var as Dictionary).get(list_key)
			if items_var is Array and (items_var as Array).size() > 0:
				resolved[fw_id] = (items_var as Array).size()
	for override_key_var: Variant in FRAMEWORK_DENOMINATORS.keys():
		var override_key: String = str(override_key_var)
		resolved[override_key] = int(FRAMEWORK_DENOMINATORS[override_key])
	_denominators_cache = resolved
	return _denominators_cache


## Reads and parses a JSON dictionary file from `res_path` without requiring autoloads.
static func _read_json_dict(res_path: String) -> Dictionary:
	if not FileAccess.file_exists(res_path):
		return {}
	var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## Sorts aggregated frequency entries descending by count, then deterministically by identity.
static func _build_sorted_frequency_entries(freq_entries_map: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for entry_var: Variant in freq_entries_map.values():
		if entry_var is Dictionary:
			entries.append(entry_var)
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("count", 0))
		var cb: int = int(b.get("count", 0))
		if ca != cb:
			return ca > cb
		var fa: int = int(FRAMEWORK_SORT_ORDER.get(str(a.get("framework_id", "")), 99))
		var fb: int = int(FRAMEWORK_SORT_ORDER.get(str(b.get("framework_id", "")), 99))
		if fa != fb:
			return fa < fb
		var na: int = int(a.get("sort_num", 0))
		var nb: int = int(b.get("sort_num", 0))
		if na != nb:
			return na < nb
		return str(a.get("key", "")) < str(b.get("key", ""))
	)
	var out: Array[Dictionary] = []
	for entry: Dictionary in entries:
		out.append({
			"key": str(entry.get("key", "")),
			"framework_id": str(entry.get("framework_id", "")),
			"beat_id": int(entry.get("beat_id", 0)),
			"stage_id": str(entry.get("stage_id", "")),
			"label": str(entry.get("label", "")),
			"tooltip": str(entry.get("tooltip", "")),
			"count": int(entry.get("count", 0))
		})
	return out


## Computes branching graph topology metrics reusing ScreenplayModel link target resolution.
static func _compute_branching_health(beats: Array[Dictionary]) -> Dictionary:
	var count: int = beats.size()
	if count == 0:
		return _make_empty_branching_stats()

	var beat_links: Array[Array] = []
	beat_links.resize(count)
	var has_any_links: bool = false
	for i: int in range(count):
		var extracted: Array[Dictionary] = ScreenplayModelCls.extract_cell_links(beats[i])
		beat_links[i] = extracted
		if not extracted.is_empty():
			has_any_links = true
	if not has_any_links:
		return _make_empty_branching_stats()

	var node_index_map: Dictionary = {}
	var chapter_entry_indices: Array[int] = []
	var chapter_seen: Dictionary = {}
	var chapter_last_index: Dictionary = {}

	for i: int in range(count):
		var beat: Dictionary = beats[i]
		var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
		node_index_map[_make_beat_node_key(beat)] = i
		if not chapter_seen.has(ch_id):
			chapter_seen[ch_id] = true
			chapter_entry_indices.append(i)
		chapter_last_index[ch_id] = i

	var link_lookup: Dictionary = ScreenplayModelCls._build_beat_link_target_lookup(beats)
	var adjacency: Array[Array] = []
	var outgoing_counts: Array[int] = []
	adjacency.resize(count)
	outgoing_counts.resize(count)

	var total_links: int = 0
	var branching_beats_count: int = 0
	var max_fan_out: int = 0
	var dangling_links_count: int = 0
	var ambiguous_links_count: int = 0

	for i: int in range(count):
		var beat: Dictionary = beats[i]
		var ch_id: String = str(beat.get("chapter_id", "")).strip_edges()
		var links: Array = beat_links[i]
		var neighbors: Array = []
		var out_cnt: int = links.size()
		outgoing_counts[i] = out_cnt
		total_links += out_cnt
		max_fan_out = maxi(max_fan_out, out_cnt)
		if out_cnt > 1:
			branching_beats_count += 1

		if out_cnt == 0:
			var is_last_in_ch: bool = (int(chapter_last_index.get(ch_id, -1)) == i)
			if not is_last_in_ch and i + 1 < count:
				var next_ch_id: String = str(beats[i + 1].get("chapter_id", "")).strip_edges()
				if next_ch_id == ch_id:
					neighbors.append(i + 1)
		else:
			for link_var: Variant in links:
				var link: Dictionary = link_var as Dictionary
				var target_key: String = str(link.get("target", "")).strip_edges()
				var status: Dictionary = ScreenplayModelCls._resolve_beat_link_status(
					target_key, ch_id, link_lookup
				)
				var target_var: Variant = status.get("beat")
				if target_var is Dictionary and not (target_var as Dictionary).is_empty():
					var t_key: String = _make_beat_node_key(target_var as Dictionary)
					if node_index_map.has(t_key):
						var t_idx: int = int(node_index_map[t_key])
						if not neighbors.has(t_idx):
							neighbors.append(t_idx)
				elif bool(status.get("ambiguous", false)):
					ambiguous_links_count += 1
				else:
					dangling_links_count += 1
		adjacency[i] = neighbors

	if total_links == 0:
		return _make_empty_branching_stats()

	var unreachable_beats_count: int = _count_unreachable_beats(
		count, chapter_entry_indices, adjacency
	)
	var dead_end_beats_count: int = _count_dead_end_beats(
		beats, outgoing_counts, adjacency, chapter_last_index
	)
	return {
		"has_branching": true,
		"total_links": total_links,
		"branching_beats_count": branching_beats_count,
		"max_fan_out": max_fan_out,
		"dangling_links_count": dangling_links_count,
		"ambiguous_links_count": ambiguous_links_count,
		"unreachable_beats_count": unreachable_beats_count,
		"dead_end_beats_count": dead_end_beats_count
	}


## Returns zeroed branching health metrics for linear projects without explicit links.
static func _make_empty_branching_stats() -> Dictionary:
	return {
		"has_branching": false,
		"total_links": 0,
		"branching_beats_count": 0,
		"max_fan_out": 0,
		"dangling_links_count": 0,
		"ambiguous_links_count": 0,
		"unreachable_beats_count": 0,
		"dead_end_beats_count": 0
	}


## Builds a unique node identity key for a collected beat dictionary.
static func _make_beat_node_key(beat: Dictionary) -> String:
	return "%s::%s::%s" % [
		str(beat.get("chapter_id", "")).strip_edges(),
		str(beat.get("beat_uid", "")).strip_edges(),
		str(beat.get("coord", "")).strip_edges()
	]


## Counts beats unreachable via explicit or implicit fallthrough links from any chapter entry.
static func _count_unreachable_beats(
	beat_count: int,
	entry_indices: Array[int],
	adjacency: Array[Array]
) -> int:
	var visited: Dictionary = {}
	var queue: Array[int] = []
	for root_idx: int in entry_indices:
		if not visited.has(root_idx):
			visited[root_idx] = true
			queue.append(root_idx)
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		var neighbors: Array = adjacency[cur]
		for nxt_var: Variant in neighbors:
			var nxt: int = int(nxt_var)
			if not visited.has(nxt):
				visited[nxt] = true
				queue.append(nxt)
	return maxi(0, beat_count - visited.size())


## Counts non-terminal chapter beats whose explicit links all failed to resolve.
static func _count_dead_end_beats(
	beats: Array[Dictionary],
	outgoing_counts: Array[int],
	adjacency: Array[Array],
	chapter_last_index: Dictionary
) -> int:
	var dead_ends: int = 0
	for i: int in range(beats.size()):
		var ch_id: String = str(beats[i].get("chapter_id", "")).strip_edges()
		if int(chapter_last_index.get(ch_id, -1)) == i:
			continue
		if outgoing_counts[i] > 0 and adjacency[i].is_empty():
			dead_ends += 1
	return dead_ends


## Analyzes a breakdown (`entries`) or active project (`chapters`) using the indie
## chapter beat-set model (3-5 core beats per chapter evolving across chapters).
static func compute_indie_chapter_analysis(source_dict: Dictionary) -> Dictionary:
	var groups: Array[Dictionary] = []
	var source_type: String = "breakdown"
	if source_dict.has("entries") and source_dict.get("entries") is Array:
		groups = _collect_indie_chapters_from_breakdown(source_dict)
	elif source_dict.has("chapters") and source_dict.get("chapters") is Array:
		source_type = "project"
		groups = _collect_indie_chapters_from_project(source_dict)

	var seen_global: Dictionary = {}
	var first_chapter_idx_map: Dictionary = {}
	var global_counts: Dictionary = {}
	var total_occurrences: int = 0
	var chapter_results: Array[Dictionary] = []
	var sum_slots: int = 0
	var sum_evolved: int = 0

	for ch_idx: int in range(groups.size()):
		var grp: Dictionary = groups[ch_idx]
		var ordered_raw: Array[int] = grp["all_occurrences"]
		var ch_counts: Dictionary = {}
		var unique_order: Array[int] = []
		var new_beats: Array[int] = []
		var evolved_beats: Array[int] = []

		for bid: int in ordered_raw:
			total_occurrences += 1
			global_counts[bid] = int(global_counts.get(bid, 0)) + 1
			if not ch_counts.has(bid):
				ch_counts[bid] = 0
				unique_order.append(bid)
			ch_counts[bid] = int(ch_counts[bid]) + 1

		for bid: int in unique_order:
			if seen_global.has(bid):
				evolved_beats.append(bid)
			else:
				seen_global[bid] = true
				first_chapter_idx_map[bid] = ch_idx
				new_beats.append(bid)

		var core_beats: Array[int] = _pick_indie_core_beats(unique_order, ch_counts)
		var slot_count: int = unique_order.size()
		var reuse_ratio: float = (
			float(evolved_beats.size()) / float(slot_count) if slot_count > 0 else 0.0
		)
		sum_slots += slot_count
		sum_evolved += evolved_beats.size()

		chapter_results.append({
			"id": str(grp["id"]),
			"title": str(grp["title"]),
			"entry_count": int(grp["entry_count"]),
			"total_occurrences": ordered_raw.size(),
			"ordered_beats": unique_order,
			"all_occurrences": ordered_raw,
			"beat_counts": ch_counts,
			"core_beats": core_beats,
			"new_beats": new_beats,
			"evolved_beats": evolved_beats,
			"reuse_ratio": reuse_ratio
		})

	var lineage: Array[Dictionary] = _build_indie_lineage_matrix(
		chapter_results, first_chapter_idx_map, global_counts
	)
	var global_order: Array[int] = []
	for k_var: Variant in global_counts.keys():
		global_order.append(int(k_var))
	var global_core: Array[int] = _pick_indie_core_beats(global_order, global_counts)
	var overall_reuse: float = float(sum_evolved) / float(sum_slots) if sum_slots > 0 else 0.0

	return {
		"framework": "indie_chapter_set",
		"source_type": source_type,
		"chapter_count": chapter_results.size(),
		"total_beat_occurrences": total_occurrences,
		"unique_beats_count": seen_global.size(),
		"global_core_beats": global_core,
		"overall_reuse_ratio": overall_reuse,
		"chapters": chapter_results,
		"beat_lineage": lineage
	}


## Groups timeline breakdown entries by `chapter` preserving encounter order.
static func _collect_indie_chapters_from_breakdown(bd: Dictionary) -> Array[Dictionary]:
	var entries_var: Variant = bd.get("entries")
	var entries: Array = entries_var if entries_var is Array else []
	var order: Array[String] = []
	var map: Dictionary = {}

	for item_var: Variant in entries:
		if not (item_var is Dictionary):
			continue
		var entry: Dictionary = item_var
		var ch_key: String = str(entry.get("chapter", "")).strip_edges()
		if ch_key.is_empty():
			ch_key = "Chapter 1"
		if not map.has(ch_key):
			order.append(ch_key)
			var empty_beats: Array[int] = []
			map[ch_key] = {
				"id": ch_key,
				"title": ch_key,
				"entry_count": 0,
				"all_occurrences": empty_beats
			}
		var grp: Dictionary = map[ch_key]
		grp["entry_count"] = int(grp["entry_count"]) + 1
		var occ: Array[int] = grp["all_occurrences"]
		for bid: int in _extract_valid_kgb_ids(entry):
			occ.append(bid)

	var out: Array[Dictionary] = []
	for ch_key: String in order:
		out.append(map[ch_key])
	return out


## Groups active project beat cells by chapter preserving project chapter order.
static func _collect_indie_chapters_from_project(project: Dictionary) -> Array[Dictionary]:
	var chapters_var: Variant = project.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var out: Array[Dictionary] = []

	for idx: int in range(chapters.size()):
		var ch_var: Variant = chapters[idx]
		if not (ch_var is Dictionary):
			continue
		var ch_d: Dictionary = ch_var
		var ch_id: String = str(ch_d.get("id", "ch_%d" % (idx + 1))).strip_edges()
		var ch_title: String = str(ch_d.get("title", ch_id)).strip_edges()
		if ch_title.is_empty():
			ch_title = ch_id
		var ch_beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, ch_id)
		var occ: Array[int] = []
		for beat: Dictionary in ch_beats:
			for bid: int in _extract_valid_kgb_ids(beat):
				occ.append(bid)
		if occ.is_empty():
			_append_grid_beats_fallback(ch_d, occ)
		out.append({
			"id": ch_id,
			"title": ch_title,
			"entry_count": ch_beats.size(),
			"all_occurrences": occ
		})
	return out


## Fallback extractor reading `beat_ids` directly from a chapter `grid` dictionary.
static func _append_grid_beats_fallback(chapter: Dictionary, out: Array[int]) -> void:
	var grid_var: Variant = chapter.get("grid")
	if not (grid_var is Dictionary):
		return
	var grid: Dictionary = grid_var
	var keys: Array = grid.keys()
	keys.sort()
	for k_var: Variant in keys:
		var cell_var: Variant = grid[k_var]
		if cell_var is Dictionary:
			for bid: int in _extract_valid_kgb_ids(cell_var as Dictionary):
				out.append(bid)


## Selects the top 3-5 signature beats ordered by frequency desc, then encounter order.
static func _pick_indie_core_beats(unique_order: Array[int], counts: Dictionary) -> Array[int]:
	var ranked: Array[Dictionary] = []
	for idx: int in range(unique_order.size()):
		var bid: int = unique_order[idx]
		ranked.append({
			"id": bid,
			"count": int(counts.get(bid, 0)),
			"order": idx
		})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a["count"])
		var cb: int = int(b["count"])
		if ca != cb:
			return ca > cb
		return int(a["order"]) < int(b["order"])
	)
	var limit: int = mini(ranked.size(), INDIE_CORE_SET_MAX)
	var out: Array[int] = []
	for i: int in range(limit):
		out.append(int(ranked[i]["id"]))
	return out


## Builds a cross-chapter beat-lineage matrix sorted by first chapter then total count desc.
static func _build_indie_lineage_matrix(
	chapter_results: Array[Dictionary],
	first_chapter_idx_map: Dictionary,
	global_counts: Dictionary
) -> Array[Dictionary]:
	var ch_count: int = chapter_results.size()
	var rows: Array[Dictionary] = []
	for k_var: Variant in first_chapter_idx_map.keys():
		var bid: int = int(k_var)
		var first_idx: int = int(first_chapter_idx_map[bid])
		var first_id: String = str(chapter_results[first_idx]["id"]) if first_idx < ch_count else ""
		var per_ch: Array[int] = []
		var present_cnt: int = 0
		for ch_d: Dictionary in chapter_results:
			var b_counts: Dictionary = ch_d["beat_counts"]
			var cnt: int = int(b_counts.get(bid, 0))
			per_ch.append(cnt)
			if cnt > 0:
				present_cnt += 1
		rows.append({
			"beat_id": bid,
			"first_chapter_idx": first_idx,
			"first_chapter_id": first_id,
			"total_count": int(global_counts.get(bid, 0)),
			"chapter_counts": per_ch,
			"chapters_present": present_cnt
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: int = int(a["first_chapter_idx"])
		var fb: int = int(b["first_chapter_idx"])
		if fa != fb:
			return fa < fb
		var ta: int = int(a["total_count"])
		var tb: int = int(b["total_count"])
		if ta != tb:
			return ta > tb
		return int(a["beat_id"]) < int(b["beat_id"])
	)
	return rows
