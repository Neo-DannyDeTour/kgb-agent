## Persistent line ID registry and deterministic reconciliation for localization & VO mapping.
class_name LineIdRegistry
extends RefCounted

## EntityRegistry preload for Cyrillic transliteration (acyclic: EntityRegistry has no preloads).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")

## Block types eligible for persistent localization line IDs.
const LOCALIZABLE_BLOCK_TYPES: Array[String] = [
	"dialogue", "action", "centered", "lyric"
]

## Minimum fuzzy similarity score to preserve a line_id across minor edits.
const FUZZY_MATCH_THRESHOLD: float = 0.45


## Returns true if `block_type` represents localizable spoken or narration text.
static func is_localizable_block_type(block_type: String) -> bool:
	return LOCALIZABLE_BLOCK_TYPES.has(block_type.strip_edges().to_lower())


## Normalizes a block type into its canonical registry group (`dialogue` or `action`).
static func canonical_block_type(block_type: String) -> String:
	var low: String = block_type.strip_edges().to_lower()
	if low == "dialogue":
		return "dialogue"
	return "action"


## Transliterates lowercase Russian Cyrillic characters into deterministic ASCII Latin sequences.
static func transliterate_cyrillic(lower: String) -> String:
	var table: Dictionary = EntityRegistryCls.CYRILLIC_TRANSLIT
	var out: String = ""
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		if table.has(ch):
			out += str(table[ch])
		else:
			out += ch
	return out


## Sanitizes an arbitrary string into a lowercase ASCII identifier `[a-z0-9_]`.
static func sanitize_identifier(raw: String, fallback: String = "id") -> String:
	var lower: String = raw.strip_edges().to_lower()
	if lower.is_empty():
		return fallback
	var has_non_ascii: bool = false
	for i: int in range(lower.length()):
		if lower.unicode_at(i) > 127:
			has_non_ascii = true
			break
	var mapped: String = transliterate_cyrillic(lower) if has_non_ascii else lower
	var out: String = ""
	var prev_under: bool = false
	for i: int in range(mapped.length()):
		var code: int = mapped.unicode_at(i)
		var is_alnum: bool = (
			(code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		)
		if is_alnum:
			out += mapped.substr(i, 1)
			prev_under = false
		elif not prev_under and not out.is_empty():
			out += "_"
			prev_under = true
	out = out.trim_suffix("_")
	if out.is_empty():
		if has_non_ascii:
			return "u_%s" % lower.sha256_text().substr(0, 8)
		return fallback
	return out


## Builds a deterministic ASCII node identifier from `beat_uid` and `fallback_index`.
static func make_beat_node_id(beat_uid: String, fallback_index: int = 0) -> String:
	var safe_uid: String = sanitize_identifier(beat_uid, "b_%d" % (fallback_index + 1))
	return "beat_%s" % safe_uid


## Derives a collision-safe line ID prefix from a deduplicated `node_id`.
static func prefix_from_node_id(node_id: String, fallback_index: int = 0) -> String:
	var clean: String = node_id.strip_edges()
	if clean.begins_with("beat_"):
		clean = clean.substr(5)
	return sanitize_identifier(clean, "b_%d" % (fallback_index + 1))


## Normalizes a raw `project["script"]["line_registry"]` value into a valid dictionary.
static func normalize_registry(raw_var: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_var is Dictionary):
		return out
	var raw: Dictionary = raw_var
	for key_var: Variant in raw.keys():
		var reg_key: String = str(key_var).strip_edges()
		if reg_key.is_empty():
			continue
		var rec_var: Variant = raw[key_var]
		if not (rec_var is Dictionary):
			continue
		var rec: Dictionary = rec_var
		var norm_entries: Array[Dictionary] = []
		var entries_var: Variant = rec.get("entries")
		var max_seq: int = 0
		if entries_var is Array:
			for e_var: Variant in (entries_var as Array):
				if not (e_var is Dictionary):
					continue
				var ed: Dictionary = e_var
				var lid: String = str(ed.get("line_id", "")).strip_edges()
				if lid.is_empty():
					continue
				var kind: String = str(ed.get("kind", "block")).strip_edges().to_lower()
				if kind != "link":
					kind = "block"
				var btype: String = str(ed.get("block_type", "action")).strip_edges().to_lower()
				norm_entries.append({
					"line_id": lid,
					"kind": kind,
					"block_type": btype,
					"character": str(ed.get("character", "")).strip_edges(),
					"text": str(ed.get("text", "")).strip_edges(),
					"target_node_id": str(ed.get("target_node_id", "")).strip_edges(),
					"order": maxi(0, int(ed.get("order", norm_entries.size())))
				})
				var tail_num: int = _extract_trailing_int(lid)
				if tail_num > max_seq:
					max_seq = tail_num
		var prefix: String = sanitize_identifier(str(rec.get("prefix", "")), "")
		var next_seq: int = maxi(1, maxi(int(rec.get("next_seq", 1)), max_seq + 1))
		out[reg_key] = {
			"prefix": prefix,
			"next_seq": next_seq,
			"entries": norm_entries
		}
	return out


## Ensures `project["script"]["line_registry"]` exists as a normalized dictionary and returns it.
static func ensure_project_registry(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	var scr: Dictionary = scr_var if scr_var is Dictionary else {}
	if not (scr_var is Dictionary):
		project["script"] = scr
	var reg_var: Variant = scr.get("line_registry")
	if reg_var is Dictionary:
		return reg_var as Dictionary
	var fresh: Dictionary = {}
	scr["line_registry"] = fresh
	return fresh


## Collects all `line_id`s currently recorded in `registry`, optionally excluding `skip_keys`.
static func collect_used_line_ids(
	registry: Dictionary,
	skip_keys: Dictionary = {}
) -> Dictionary:
	var used: Dictionary = {}
	for key_var: Variant in registry.keys():
		var k_str: String = str(key_var)
		if skip_keys.has(k_str):
			continue
		var rec_var: Variant = registry.get(key_var)
		if not (rec_var is Dictionary):
			continue
		var entries_var: Variant = (rec_var as Dictionary).get("entries")
		if not (entries_var is Array):
			continue
		for e_var: Variant in (entries_var as Array):
			if e_var is Dictionary:
				var lid: String = str((e_var as Dictionary).get("line_id", "")).strip_edges()
				if not lid.is_empty():
					used[lid] = true
	return used


## Reconciles one beat's localizable `blocks` and optional `links` against `registry`.
## Mutates `blocks` and `links` in-place to attach `"line_id"` and updates `registry[reg_key]`.
static func reconcile_beat(
	registry: Dictionary,
	reg_key: String,
	node_id: String,
	blocks: Array[Dictionary],
	links: Array[Dictionary],
	used_line_ids: Dictionary,
	reconcile_links: bool = true,
	fallback_index: int = 0
) -> void:
	var existing_rec: Dictionary = _get_or_init_record(registry, reg_key, node_id, fallback_index)
	var prefix: String = prefix_from_node_id(node_id, fallback_index)
	existing_rec["prefix"] = prefix
	var existing_entries: Array[Dictionary] = _extract_entries(existing_rec)
	var preserved_links: Array[Dictionary] = []
	var candidate_existing: Array[Dictionary] = []
	for ex: Dictionary in existing_entries:
		if not reconcile_links and str(ex.get("kind", "block")) == "link":
			preserved_links.append(ex.duplicate(true))
		else:
			candidate_existing.append(ex)
	var items: Array[Dictionary] = _collect_beat_items(blocks, links, reconcile_links)
	var assigned_ids: Array[String] = _match_and_allocate(
		items, candidate_existing, existing_rec, prefix, used_line_ids
	)
	var updated_entries: Array[Dictionary] = []
	for idx: int in range(items.size()):
		var it: Dictionary = items[idx]
		var lid: String = assigned_ids[idx]
		var target_ref: Dictionary = it["ref"] as Dictionary
		target_ref["line_id"] = lid
		updated_entries.append({
			"line_id": lid,
			"kind": str(it["kind"]),
			"block_type": str(it["block_type"]),
			"character": str(it["character"]),
			"text": str(it["text"]),
			"target_node_id": str(it["target_node_id"]),
			"order": idx
		})
	for pl: Dictionary in preserved_links:
		var pl_id: String = str(pl.get("line_id", "")).strip_edges()
		if not pl_id.is_empty():
			used_line_ids[pl_id] = true
		updated_entries.append(pl)
	existing_rec["entries"] = updated_entries
	registry[reg_key] = existing_rec


## Extracts ordered localizable items from `blocks` and (when enabled) `links`.
static func _collect_beat_items(
	blocks: Array[Dictionary],
	links: Array[Dictionary],
	reconcile_links: bool
) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	for blk: Dictionary in blocks:
		var btype: String = str(blk.get("type", "action")).strip_edges().to_lower()
		var txt: String = str(blk.get("text", "")).strip_edges()
		if txt.is_empty() or not is_localizable_block_type(btype):
			continue
		items.append({
			"kind": "block",
			"block_type": canonical_block_type(btype),
			"character": str(blk.get("character", "")).strip_edges(),
			"text": txt,
			"target_node_id": "",
			"order": items.size(),
			"ref": blk
		})
	if not reconcile_links:
		return items
	var link_count: int = links.size()
	for idx: int in range(link_count):
		var lnk: Dictionary = links[idx]
		var label: String = str(lnk.get("label", "")).strip_edges()
		var is_localizable_link: bool = (not label.is_empty()) or link_count > 1
		if not is_localizable_link:
			continue
		var eff_label: String = label if not label.is_empty() else "Option %d" % (idx + 1)
		items.append({
			"kind": "link",
			"block_type": "choice",
			"character": "",
			"text": eff_label,
			"target_node_id": str(lnk.get("target_node_id", "")).strip_edges(),
			"order": items.size(),
			"ref": lnk
		})
	return items


## Runs 3-pass deterministic matching (exact -> fuzzy -> fresh allocation) for one beat.
static func _match_and_allocate(
	items: Array[Dictionary],
	existing: Array[Dictionary],
	rec: Dictionary,
	prefix: String,
	used_line_ids: Dictionary
) -> Array[String]:
	var n_items: int = items.size()
	var n_ex: int = existing.size()
	var assigned: Array[String] = []
	assigned.resize(n_items)
	for i: int in range(n_items):
		assigned[i] = ""
	var ex_used: Array[bool] = []
	ex_used.resize(n_ex)
	for j: int in range(n_ex):
		ex_used[j] = false
	# Pass 1: Exact match on kind, block_type, lowercased character, and normalized text.
	for i: int in range(n_items):
		var it: Dictionary = items[i]
		for j: int in range(n_ex):
			if ex_used[j]:
				continue
			var ex: Dictionary = existing[j]
			var ex_id: String = str(ex.get("line_id", "")).strip_edges()
			if ex_id.is_empty() or used_line_ids.has(ex_id):
				continue
			if _is_exact_match(it, ex):
				assigned[i] = ex_id
				used_line_ids[ex_id] = true
				ex_used[j] = true
				break
	# Pass 2: Fuzzy similarity match for minor edits on same kind/type/speaker.
	var candidates: Array[Dictionary] = []
	for i: int in range(n_items):
		if not assigned[i].is_empty():
			continue
		var it: Dictionary = items[i]
		for j: int in range(n_ex):
			if ex_used[j]:
				continue
			var ex: Dictionary = existing[j]
			var ex_id: String = str(ex.get("line_id", "")).strip_edges()
			if ex_id.is_empty() or used_line_ids.has(ex_id):
				continue
			if not _is_fuzzy_compatible(it, ex):
				continue
			var sim: float = compute_text_similarity(str(it["text"]), str(ex.get("text", "")))
			if sim >= FUZZY_MATCH_THRESHOLD:
				var pos_bonus: float = 0.01 / float(1 + absi(i - int(ex.get("order", j))))
				candidates.append({
					"item_idx": i,
					"ex_idx": j,
					"score": sim + pos_bonus
				})
	candidates.sort_custom(_sort_fuzzy_candidate)
	for cand: Dictionary in candidates:
		var ii: int = int(cand["item_idx"])
		var jj: int = int(cand["ex_idx"])
		if not assigned[ii].is_empty() or ex_used[jj]:
			continue
		var ex_id: String = str(existing[jj].get("line_id", "")).strip_edges()
		if ex_id.is_empty() or used_line_ids.has(ex_id):
			continue
		assigned[ii] = ex_id
		used_line_ids[ex_id] = true
		ex_used[jj] = true
	# Pass 3: Allocate fresh monotonic IDs for remaining unmatched items.
	var next_seq: int = maxi(1, int(rec.get("next_seq", 1)))
	for i: int in range(n_items):
		if not assigned[i].is_empty():
			continue
		var fresh_id: String = "%s_%d" % [prefix, next_seq]
		while used_line_ids.has(fresh_id):
			next_seq += 1
			fresh_id = "%s_%d" % [prefix, next_seq]
		next_seq += 1
		assigned[i] = fresh_id
		used_line_ids[fresh_id] = true
	rec["next_seq"] = next_seq
	return assigned


## Deterministic comparator sorting fuzzy match candidates by descending score, then indices.
static func _sort_fuzzy_candidate(a: Dictionary, b: Dictionary) -> bool:
	var sa: float = float(a.get("score", 0.0))
	var sb: float = float(b.get("score", 0.0))
	if not is_equal_approx(sa, sb):
		return sa > sb
	var ia: int = int(a.get("item_idx", 0))
	var ib: int = int(b.get("item_idx", 0))
	if ia != ib:
		return ia < ib
	return int(a.get("ex_idx", 0)) < int(b.get("ex_idx", 0))


## Returns true if `item` and `existing` match identically on kind, type, character, and text.
static func _is_exact_match(item: Dictionary, existing: Dictionary) -> bool:
	if str(item["kind"]) != str(existing.get("kind", "block")):
		return false
	if str(item["block_type"]) != canonical_block_type(str(existing.get("block_type", "action"))) \
			and str(item["kind"]) == "block":
		return false
	if str(item["character"]).to_lower() \
			!= str(existing.get("character", "")).strip_edges().to_lower():
		return false
	if str(item["kind"]) == "link":
		var t_new: String = str(item["target_node_id"])
		var t_old: String = str(existing.get("target_node_id", "")).strip_edges()
		if not t_new.is_empty() and not t_old.is_empty() and t_new != t_old:
			return false
	return _normalize_compare_text(str(item["text"])) == _normalize_compare_text(
		str(existing.get("text", ""))
	)


## Returns true if `item` and `existing` are eligible for fuzzy minor-edit matching.
static func _is_fuzzy_compatible(item: Dictionary, existing: Dictionary) -> bool:
	if str(item["kind"]) != str(existing.get("kind", "block")):
		return false
	if str(item["kind"]) == "block":
		if str(item["block_type"]) != canonical_block_type(
			str(existing.get("block_type", "action"))
		):
			return false
		if str(item["character"]).to_lower() \
				!= str(existing.get("character", "")).strip_edges().to_lower():
			return false
	return true


## Computes combined token-Dice and Levenshtein similarity in `[0.0, 1.0]`.
static func compute_text_similarity(a_raw: String, b_raw: String) -> float:
	var a: String = _normalize_compare_text(a_raw)
	var b: String = _normalize_compare_text(b_raw)
	if a.is_empty() and b.is_empty():
		return 1.0
	if a.is_empty() or b.is_empty():
		return 0.0
	if a == b:
		return 1.0
	var tok_sim: float = _token_dice_similarity(a, b)
	var char_sim: float = _levenshtein_similarity(a, b)
	return maxf(tok_sim, char_sim)


## Computes Dice coefficient over lowercased alphanumeric word tokens.
static func _token_dice_similarity(a: String, b: String) -> float:
	var ta: Array[String] = _tokenize_words(a)
	var tb: Array[String] = _tokenize_words(b)
	if ta.is_empty() or tb.is_empty():
		return 0.0
	var counts: Dictionary = {}
	for w: String in ta:
		counts[w] = int(counts.get(w, 0)) + 1
	var shared: int = 0
	for w: String in tb:
		var c: int = int(counts.get(w, 0))
		if c > 0:
			shared += 1
			counts[w] = c - 1
	return (2.0 * float(shared)) / float(ta.size() + tb.size())


## Computes normalized Levenshtein similarity `1.0 - dist / max(len(a), len(b))`.
static func _levenshtein_similarity(a: String, b: String) -> float:
	var la: int = a.length()
	var lb: int = b.length()
	var max_len: int = maxi(la, lb)
	if max_len == 0:
		return 1.0
	# Cap edit-distance matrix cost on very long lines by falling back to prefix/suffix bound.
	if la > 256 or lb > 256:
		return 0.0
	var prev: PackedInt32Array = PackedInt32Array()
	prev.resize(lb + 1)
	for j: int in range(lb + 1):
		prev[j] = j
	var curr: PackedInt32Array = PackedInt32Array()
	curr.resize(lb + 1)
	for i: int in range(1, la + 1):
		curr[0] = i
		var ca: int = a.unicode_at(i - 1)
		for j: int in range(1, lb + 1):
			var cost: int = 0 if ca == b.unicode_at(j - 1) else 1
			var del_c: int = prev[j] + 1
			var ins_c: int = curr[j - 1] + 1
			var sub_c: int = prev[j - 1] + cost
			curr[j] = mini(del_c, mini(ins_c, sub_c))
		var tmp: PackedInt32Array = prev
		prev = curr
		curr = tmp
	return maxf(0.0, 1.0 - float(prev[lb]) / float(max_len))


## Splits normalized text into lowercased word tokens (preserving Unicode letters & digits).
static func _tokenize_words(text: String) -> Array[String]:
	var out: Array[String] = []
	var cur: String = ""
	for i: int in range(text.length()):
		var ch: String = text.substr(i, 1)
		var code: int = text.unicode_at(i)
		var is_word: bool = (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or code > 127
		)
		if is_word:
			cur += ch
		elif not cur.is_empty():
			out.append(cur)
			cur = ""
	if not cur.is_empty():
		out.append(cur)
	return out


## Collapses internal whitespace and lowercases text for comparison.
static func _normalize_compare_text(text: String) -> String:
	var s: String = text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ")
	s = s.strip_edges().to_lower()
	while s.contains("  "):
		s = s.replace("  ", " ")
	return s


## Returns an existing normalized beat record or initializes a new one.
static func _get_or_init_record(
	registry: Dictionary,
	reg_key: String,
	node_id: String,
	fallback_index: int
) -> Dictionary:
	var rec_var: Variant = registry.get(reg_key)
	if rec_var is Dictionary:
		var src: Dictionary = rec_var
		var entries: Array[Dictionary] = _extract_entries(src)
		var max_seq: int = 0
		for e: Dictionary in entries:
			var n: int = _extract_trailing_int(str(e.get("line_id", "")))
			if n > max_seq:
				max_seq = n
		return {
			"prefix": prefix_from_node_id(node_id, fallback_index),
			"next_seq": maxi(1, maxi(int(src.get("next_seq", 1)), max_seq + 1)),
			"entries": entries
		}
	return {
		"prefix": prefix_from_node_id(node_id, fallback_index),
		"next_seq": 1,
		"entries": [] as Array[Dictionary]
	}


## Extracts typed entry dictionaries from a registry beat record.
static func _extract_entries(rec: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ev: Variant = rec.get("entries")
	if ev is Array:
		for item: Variant in (ev as Array):
			if item is Dictionary:
				out.append(item as Dictionary)
	return out


## Extracts the positive integer after the final `_` in a line ID, or `0` if absent.
static func _extract_trailing_int(line_id: String) -> int:
	var sep: int = line_id.rfind("_")
	if sep < 0 or sep + 1 >= line_id.length():
		return 0
	var tail: String = line_id.substr(sep + 1)
	if not tail.is_valid_int():
		return 0
	var val: int = tail.to_int()
	return val if val > 0 else 0
