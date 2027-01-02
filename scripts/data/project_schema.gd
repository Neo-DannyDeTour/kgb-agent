## Schema v2 builder, V1->V2 migration normalizer, and chapter/beat query helpers.
class_name ProjectSchema
extends RefCounted

## Current on-disk project schema version.
const SCHEMA_VERSION: int = 2

## Screenplay model helper preload (acyclic: ScreenplayModel does not preload ProjectSchema).
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Beat matrix ops preload for per-Act slot count normalization (acyclic).
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Centralized URL and local media validator preload (acyclic).
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
## Shared media inventory and path classification helper preload (acyclic).
const ProjectMediaInventoryCls = preload("res://scripts/data/project_media_inventory.gd")
## Entity registry helper preload (acyclic).
const EntityRegistryCls = preload("res://scripts/data/entity_registry.gd")
## Propp archetype link and framework_meta helper preload (acyclic).
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")
## Framework-agnostic pacing analytics and branching graph health helper preload (acyclic).
const PacingAnalyticsCls = preload("res://scripts/data/pacing_analytics.gd")
## Bilingual genre project template catalog helper preload (acyclic).
const ProjectTemplatesCls = preload("res://scripts/data/project_templates.gd")
## Persistent line ID registry helper preload (acyclic).
const LineIdRegistryCls = preload("res://scripts/data/line_id_registry.gd")
## Versioned metadata codec leaf preload (acyclic).
const ScriptCodecMetadataCls = preload("res://scripts/data/script_codec_metadata.gd")
## Canonical ordered keys for Vladimir Propp's 7 character archetypes.
const PROPP_ARCHETYPE_KEYS: Array[String] = [
	"hero", "villain", "donor", "helper", "princess", "dispatcher", "false_hero"
]

## Process-local counter ensuring unique IDs when adding multiple chapters in one second.
static var _chapter_uid_counter: int = 0


## Builds a default dictionary for Propp's 7 character archetype bindings.
static func make_default_propp_archetypes() -> Dictionary:
	var out: Dictionary = {}
	for key: String in PROPP_ARCHETYPE_KEYS:
		out[key] = ""
	return out


## Builds a default Propp formula container for a chapter.
static func make_default_chapter_propp() -> Dictionary:
	return {
		"formula_string": "",
		"moves": [],
		"tokens": []
	}


## Builds a default Game Bible dictionary shared across all chapters of a project.
static func make_default_bible(_premise: String = "") -> Dictionary:
	return {
		"characters": "",
		"world": "",
		"items": "",
		"enemies": "",
		"protagonist": "",
		"gameplay_mechanics": "",
		"tone_constraints": "",
		"strict_user_lore": true,
		"entities": [],
		"propp_archetypes": make_default_propp_archetypes()
	}


## Builds a default reference board dictionary for a chapter.
static func make_default_ref_board() -> Dictionary:
	return {
		"view_offset": [0.0, 0.0],
		"zoom": 1.0,
		"images": [],
		"media_refs": [],
		"groups": [],
		"links": [],
		"notes": []
	}


## Builds a default One-Page GDD structured data dictionary for a game project.
static func make_default_one_page_gdd(title: String = "") -> Dictionary:
	return {
		"orientation": "wide",
		"meta": {
			"game_name": title.strip_edges(),
			"release_date": "",
			"genre": "",
			"art_style": "",
			"platform": "",
			"price_scope": "",
			"tagline": ""
		},
		"executive_pitch": "",
		"usps": "",
		"core_loop": "",
		"mechanics_tools": "",
		"locations_flow": "",
		"encounters_boss": "",
		"story_beats": "",
		"objectives_agency": "",
		"presentation_scope": "",
		"reference_art": []
	}


## Builds a default screenplay container dictionary for a game project.
static func make_default_script(title: String = "") -> Dictionary:
	return {
		"title_page": {
			"title": title,
			"credit": "Written by",
			"author": "",
			"screenplay_by": "",
			"story_by": "",
			"based_on": "",
			"draft_date": "",
			"source": "",
			"contact": "",
			"copyright": "",
			"notes": ""
		},
		"beat_scripts": {},
		"line_registry": {}
	}


## Creates a new chapter dictionary with a collision-safe ID and empty beat matrix.
static func create_chapter(
	chapter_num: int,
	title: String,
	act_count: int = 3,
	cols_per_act: int = 3,
	rows: int = 4,
	mission: String = "",
	explicit_id: String = ""
) -> Dictionary:
	var safe_num: int = maxi(1, chapter_num)
	var ch_id: String = explicit_id.strip_edges()
	if ch_id.is_empty():
		if safe_num == 1:
			ch_id = "ch_1"
		else:
			_chapter_uid_counter += 1
			ch_id = "ch_%d_%d_%d" % [
				safe_num, int(Time.get_unix_time_from_system()), _chapter_uid_counter
			]
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Chapter %d" % safe_num
	var safe_acts: int = clampi(act_count, 1, 5)
	var safe_cols: int = clampi(cols_per_act, 1, 6)
	var safe_rows: int = maxi(1, rows)
	var slot_counts: Array[int] = []
	for _i: int in range(safe_acts):
		slot_counts.append(safe_rows * safe_cols)
	return {
		"id": ch_id,
		"chapter_num": safe_num,
		"title": clean_title,
		"mission": mission.strip_edges(),
		"framework_id": "none",
		"subtype": "",
		"craft_lens_id": "none",
		"include_beat_examples": false,
		"backtracking_mods": [],
		"matrix": {
			"act_count": safe_acts,
			"cols_per_act": safe_cols,
			"rows": safe_rows,
			"act_slot_counts": slot_counts,
			"deck_source": "kgb",
			"target_scene_count": 0,
			"cells": {}
		},
		"beat_bank": [],
		"propp": make_default_chapter_propp(),
		"prompt_text": "",
		"pitch_text": "",
		"story_text": "",
		"continuity_summary": "",
		"ref_board": make_default_ref_board()
	}


## Creates a new schema v2 game project containing one initial chapter.
static func create_game_project(
	project_id: String,
	title: String,
	first_chapter_title: String = "Chapter 1",
	act_count: int = 3,
	cols_per_act: int = 3,
	rows: int = 4,
	premise: String = "",
	template_id: String = "blank",
	lang: String = "en"
) -> Dictionary:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty():
		clean_title = "Untitled Project"
	var clean_premise: String = premise.strip_edges()
	var now_str: String = Time.get_datetime_string_from_system()
	var ch1: Dictionary = create_chapter(
		1, first_chapter_title, act_count, cols_per_act, rows, clean_premise, "ch_1"
	)
	var proj: Dictionary = {
		"schema_version": SCHEMA_VERSION,
		"id": project_id,
		"title": clean_title,
		"premise": clean_premise,
		"created_at": now_str,
		"updated_at": now_str,
		"updated_ts": Time.get_unix_time_from_system(),
		"active_chapter_id": "ch_1",
		"bible": make_default_bible(clean_premise),
		"chapters": [ch1],
		"script": make_default_script(clean_title),
		"one_page_gdd": make_default_one_page_gdd(clean_title),
		"beat_uid_seq": 1,
		"entity_uid_seq": 1
	}
	var clean_tpl: String = template_id.strip_edges().to_lower()
	if not clean_tpl.is_empty() and clean_tpl != ProjectTemplatesCls.BLANK_TEMPLATE_ID:
		ProjectTemplatesCls.apply_template_to_project(
			proj, clean_tpl, lang, clean_premise, first_chapter_title
		)
		return normalize_project(proj)
	return proj


## Validates that a parsed JSON dictionary has valid V1 or V2 project structure.
static func is_valid_project_dict(raw: Dictionary) -> bool:
	var has_export_marker: bool = (
		raw.has("format") or raw.has("export_format") or raw.has("export_schema_version")
	)
	var has_project_key: bool = false
	for key: String in ["chapters", "matrix", "bible", "script", "lore", "beat_bank"]:
		if raw.has(key):
			has_project_key = true
			break
	if raw.is_empty() or has_export_marker or not has_project_key:
		return false
	if raw.has("chapters"):
		var chs_var: Variant = raw.get("chapters")
		var chs: Array = chs_var if chs_var is Array else []
		if not (chs_var is Array) or chs.is_empty():
			return false
		for item: Variant in chs:
			if not (item is Dictionary):
				return false
			var ch_dict: Dictionary = item
			if not ch_dict.has("matrix") or not (ch_dict.get("matrix") is Dictionary):
				return false
	for dict_key: String in ["matrix", "bible", "script", "lore"]:
		if raw.has(dict_key) and not (raw.get(dict_key) is Dictionary):
			return false
	return not raw.has("beat_bank") or (raw.get("beat_bank") is Array)


## Normalizes a validated imported project dict and stamps fresh ID, title, and timestamps.
static func prepare_imported_project(
	raw: Dictionary, new_id: String, fallback_title: String
) -> Dictionary:
	var normalized: Dictionary = normalize_project(raw)
	if normalized.is_empty():
		return {}
	ProjectMediaInventoryCls.sanitize_project_media_for_json(normalized)
	var title: String = str(normalized.get("title", "")).strip_edges()
	if title.is_empty():
		title = fallback_title.strip_edges()
	if title.is_empty():
		title = "Imported Project"
	var now_str: String = Time.get_datetime_string_from_system()
	normalized["id"] = new_id
	normalized["title"] = title
	if str(normalized.get("created_at", "")).is_empty():
		normalized["created_at"] = now_str
	normalized["updated_at"] = now_str
	normalized["updated_ts"] = Time.get_unix_time_from_system()
	return normalized


## Returns true if `path` is a `user://`, `res://`, Unix/UNC, or Windows absolute path.
static func is_explicit_path(path: String) -> bool:
	if path.begins_with("user://") or path.begins_with("res://"):
		return true
	if path.begins_with("/") or path.begins_with("\\"):
		return true
	if path.length() >= 3 and path[1] == ":" and (path[2] == "/" or path[2] == "\\"):
		var drive: int = path.unicode_at(0)
		return (drive >= 65 and drive <= 90) or (drive >= 97 and drive <= 122)
	return false


## Resolves a non-colliding export path in `export_dir`, appending `_2`, `_3` if needed.
static func resolve_unique_export_path(
	export_dir: String, safe_name: String, clean_ext: String, allow_overwrite: bool
) -> String:
	var candidate: String = export_dir.path_join("%s.%s" % [safe_name, clean_ext])
	if allow_overwrite or not FileAccess.file_exists(candidate):
		return candidate
	var suffix_idx: int = 2
	candidate = export_dir.path_join("%s_%d.%s" % [safe_name, suffix_idx, clean_ext])
	while FileAccess.file_exists(candidate):
		suffix_idx += 1
		candidate = export_dir.path_join("%s_%d.%s" % [safe_name, suffix_idx, clean_ext])
	return candidate


## Idempotently migrates V1 projects and normalizes V2 projects with valid defaults and SEQ codes.
static func normalize_project(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	var out: Dictionary = raw.duplicate(true)
	var is_legacy: bool = (
		not out.has("chapters") or int(out.get("schema_version", 1)) < SCHEMA_VERSION
	)
	if is_legacy:
		out = _migrate_v1_to_v2(out)
	out["schema_version"] = SCHEMA_VERSION
	out["beat_uid_seq"] = maxi(1, int(out.get("beat_uid_seq", 1)))
	out["entity_uid_seq"] = maxi(1, int(out.get("entity_uid_seq", 1)))
	out["bible"] = _normalize_bible(out.get("bible"), out)
	var chapters: Array = _normalize_chapters(out.get("chapters"))
	out["chapters"] = chapters
	var active_id: String = str(out.get("active_chapter_id", "")).strip_edges()
	if find_chapter_index(out, active_id) < 0:
		var first_ch: Dictionary = chapters[0]
		out["active_chapter_id"] = str(first_ch.get("id", "ch_1"))
	out["script"] = _normalize_script(out.get("script"), str(out.get("title", "")))
	out["one_page_gdd"] = _normalize_one_page_gdd(
		out.get("one_page_gdd"), str(out.get("title", ""))
	)
	var norm_state: Dictionary = _normalize_beat_uids(out)
	var uc_var: Variant = norm_state.get("used_codes")
	var uu_var: Variant = norm_state.get("used_uids")
	var sorted_by_ch_var: Variant = norm_state.get("sorted_coords_by_chapter")
	var sorted_by_ch: Array = sorted_by_ch_var if sorted_by_ch_var is Array else []
	var shared_state: Dictionary = {
		"used_codes": uc_var if uc_var is Dictionary else {},
		"used_uids": uu_var if uu_var is Dictionary else {}
	}
	for ch_idx: int in range(chapters.size()):
		var ch_var: Variant = chapters[ch_idx]
		if ch_var is Dictionary:
			if ch_idx < sorted_by_ch.size() and sorted_by_ch[ch_idx] is Array:
				shared_state["sorted_coords"] = sorted_by_ch[ch_idx]
			else:
				shared_state.erase("sorted_coords")
			ScreenplayModelCls.ensure_chapter_seq_codes(ch_var, out, shared_state)
	_unify_beat_notes_and_scripts(out)
	prune_orphaned_beat_scripts(out)
	prune_orphaned_beat_links(out)
	return out


## Extracts positive integer suffix from a `b_<n>` beat UID, or `0` if non-numeric.
static func _extract_beat_uid_num(buid: String) -> int:
	if not buid.begins_with("b_"):
		return 0
	var tail: String = buid.substr(2)
	if not tail.is_valid_int():
		return 0
	var num: int = tail.to_int()
	return num if num > 0 else 0


## Scans all cells, beat bank cards, and `script.beat_scripts` keys for `b_<n>` IDs,
## deduplicates colliding beat UIDs, migrates scripts and links, advances `beat_uid_seq`,
## and returns shared project state (`used_uids`, `used_codes`, `sorted_coords_by_chapter`).
static func _normalize_beat_uids(project: Dictionary) -> Dictionary:
	var uid_seq: int = maxi(1, int(project.get("beat_uid_seq", 1)))
	var used_uids: Dictionary = {}
	var used_codes: Dictionary = {}
	var has_beat_scripts: bool = false
	var beat_scripts: Dictionary = {}
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var bs_var: Variant = (scr_var as Dictionary).get("beat_scripts")
		if bs_var is Dictionary:
			has_beat_scripts = true
			beat_scripts = bs_var
			for raw_k: Variant in beat_scripts.keys():
				var skey: String = str(raw_k).strip_edges()
				var sep_idx: int = skey.rfind("::")
				var buid: String = (
					skey.substr(sep_idx + 2).strip_edges() if sep_idx >= 0 else skey
				)
				if not buid.is_empty():
					used_uids[buid] = true
				uid_seq = maxi(uid_seq, _extract_beat_uid_num(buid) + 1)
	var chapters_var: Variant = project.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	var quick_seen: Dictionary = {}
	var has_collision: bool = false
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var mat_var: Variant = ch.get("matrix")
		if mat_var is Dictionary:
			var cells_var: Variant = (mat_var as Dictionary).get("cells")
			if cells_var is Dictionary:
				for c_var: Variant in (cells_var as Dictionary).values():
					if c_var is Dictionary:
						var buid: String = str(
							(c_var as Dictionary).get("beat_uid", "")
						).strip_edges()
						uid_seq = maxi(uid_seq, _extract_beat_uid_num(buid) + 1)
						if not buid.is_empty():
							if quick_seen.has(buid):
								has_collision = true
							else:
								quick_seen[buid] = true
		var bank_var: Variant = ch.get("beat_bank")
		if bank_var is Array:
			for card_var: Variant in (bank_var as Array):
				if card_var is Dictionary:
					var buid: String = str(
						(card_var as Dictionary).get("beat_uid", "")
					).strip_edges()
					uid_seq = maxi(uid_seq, _extract_beat_uid_num(buid) + 1)
					if not buid.is_empty():
						if quick_seen.has(buid):
							has_collision = true
						else:
							quick_seen[buid] = true
	if not has_collision:
		project["beat_uid_seq"] = uid_seq
		return
	var seen_uids: Dictionary = {}
	var kept_keys: Dictionary = {}
	var kept_seq_codes: Dictionary = {}
	var remapped_keys: Dictionary = {}
	var legacy_candidates: Array[Dictionary] = []
	var sorted_coords_by_chapter: Array = []
	sorted_coords_by_chapter.resize(chapters.size())
	for ch_idx: int in range(chapters.size()):
		var ch_var: Variant = chapters[ch_idx]
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", "")).strip_edges()
		var filled_coords: Array[String] = []
		var mat_var: Variant = ch.get("matrix")
		if mat_var is Dictionary:
			var cells_var: Variant = (mat_var as Dictionary).get("cells")
			if cells_var is Dictionary:
				var cells: Dictionary = cells_var
				filled_coords = ScreenplayModelCls.get_sorted_filled_coords(ch)
				var filled_set: Dictionary = {}
				for coord: String in filled_coords:
					filled_set[coord] = true
				var remaining: Array[String] = []
				for raw_coord: Variant in cells.keys():
					var ck: String = str(raw_coord)
					if not filled_set.has(ck):
						remaining.append(ck)
				remaining.sort()
				for coord: String in filled_coords:
					var c_var: Variant = cells.get(coord)
					if not (c_var is Dictionary):
						continue
					var c_dict: Dictionary = c_var
					var code: String = str(c_dict.get("seq_code", "")).strip_edges()
					if not code.is_empty():
						ScreenplayModelCls._mark_seq_code_used(code, used_codes)
					uid_seq = _dedup_single_beat_uid(
						c_dict, ch_id, uid_seq, seen_uids, kept_keys, kept_seq_codes,
						remapped_keys, legacy_candidates, has_beat_scripts, beat_scripts
					)
				for coord: String in remaining:
					var c_var: Variant = cells.get(coord)
					if not (c_var is Dictionary):
						continue
					var c_dict: Dictionary = c_var
					uid_seq = _dedup_single_beat_uid(
						c_dict, ch_id, uid_seq, seen_uids, kept_keys, kept_seq_codes,
						remapped_keys, legacy_candidates, has_beat_scripts, beat_scripts
					)
		sorted_coords_by_chapter[ch_idx] = filled_coords
		var bank_var: Variant = ch.get("beat_bank")
		if bank_var is Array:
			for card_var: Variant in (bank_var as Array):
				if not (card_var is Dictionary):
					continue
				var card: Dictionary = card_var
				uid_seq = _dedup_single_beat_uid(
					card, ch_id, uid_seq, seen_uids, kept_keys, kept_seq_codes,
					remapped_keys, legacy_candidates, has_beat_scripts, beat_scripts
				)
	for uid_k: Variant in seen_uids.keys():
		used_uids[uid_k] = true
	project["beat_uid_seq"] = uid_seq
	var legacy_remap: Dictionary = _build_legacy_link_remap(legacy_candidates, kept_seq_codes)
	if not remapped_keys.is_empty() or not legacy_remap.is_empty():
		_rewrite_project_remapped_links(chapters, remapped_keys, legacy_remap)
	return {
		"used_uids": used_uids,
		"used_codes": used_codes,
		"sorted_coords_by_chapter": sorted_coords_by_chapter
	}


## Deduplicates one matrix cell or beat_bank card's `beat_uid`, migrating `beat_scripts` if needed.
static func _dedup_single_beat_uid(
	beat_dict: Dictionary,
	ch_id: String,
	uid_seq: int,
	seen_uids: Dictionary,
	kept_keys: Dictionary,
	kept_seq_codes: Dictionary,
	remapped_keys: Dictionary,
	legacy_candidates: Array[Dictionary],
	has_beat_scripts: bool,
	beat_scripts: Dictionary
) -> int:
	var buid: String = str(beat_dict.get("beat_uid", "")).strip_edges()
	if buid.is_empty():
		return uid_seq
	var seq_code: String = str(beat_dict.get("seq_code", "")).strip_edges()
	if seen_uids.has(buid):
		var next_seq: int = uid_seq
		var fresh_uid: String = "b_%d" % next_seq
		next_seq += 1
		while seen_uids.has(fresh_uid):
			fresh_uid = "b_%d" % next_seq
			next_seq += 1
		beat_dict["beat_uid"] = fresh_uid
		seen_uids[fresh_uid] = true
		if not ch_id.is_empty():
			var old_key: String = make_script_key(ch_id, buid)
			var new_key: String = make_script_key(ch_id, fresh_uid)
			if not kept_keys.has(old_key) and not remapped_keys.has(old_key):
				remapped_keys[old_key] = new_key
				if (
					has_beat_scripts
					and beat_scripts.has(old_key)
					and not beat_scripts.has(new_key)
				):
					beat_scripts[new_key] = beat_scripts[old_key]
					beat_scripts.erase(old_key)
			if not seq_code.is_empty():
				legacy_candidates.append({
					"seq_code": seq_code,
					"old_uid": buid,
					"new_key": new_key
				})
		return next_seq
	seen_uids[buid] = true
	if not ch_id.is_empty():
		kept_keys[make_script_key(ch_id, buid)] = true
	if not seq_code.is_empty():
		kept_seq_codes[seq_code.to_lower()] = true
		kept_seq_codes[_sanitize_legacy_token(seq_code, "0000")] = true
	return uid_seq


## Sanitizes an arbitrary string into a lowercase ASCII identifier `[a-z0-9_]` for legacy link keys.
static func _sanitize_legacy_token(raw: String, fallback: String) -> String:
	var lower: String = raw.strip_edges().to_lower()
	var out: String = ""
	var prev_under: bool = false
	for i: int in range(lower.length()):
		var code: int = lower.unicode_at(i)
		var is_alnum: bool = (
			(code >= 97 and code <= 122) or (code >= 48 and code <= 57)
		)
		if is_alnum:
			out += lower.substr(i, 1)
			prev_under = false
		elif not prev_under and not out.is_empty():
			out += "_"
			prev_under = true
	out = out.trim_suffix("_")
	if out.is_empty():
		return fallback
	return out


## Builds an unambiguous `seq_<seq>_<old_uid> -> chapter_id::new_uid` remap dictionary.
static func _build_legacy_link_remap(
	legacy_candidates: Array[Dictionary],
	kept_seq_codes: Dictionary
) -> Dictionary:
	var remap: Dictionary = {}
	for cand: Dictionary in legacy_candidates:
		var seq_code: String = str(cand.get("seq_code", "")).strip_edges()
		var old_uid: String = str(cand.get("old_uid", "")).strip_edges()
		var new_key: String = str(cand.get("new_key", "")).strip_edges()
		if seq_code.is_empty() or old_uid.is_empty() or new_key.is_empty():
			continue
		var seq_lower: String = seq_code.to_lower()
		var seq_san: String = _sanitize_legacy_token(seq_code, "0000")
		if kept_seq_codes.has(seq_lower) or kept_seq_codes.has(seq_san):
			continue
		var legacy_raw: String = "seq_%s_%s" % [seq_lower, old_uid.to_lower()]
		var legacy_san: String = "seq_%s_%s" % [
			seq_san, _sanitize_legacy_token(old_uid, "b_0")
		]
		var keys_to_map: Array[String] = [legacy_raw]
		if legacy_san != legacy_raw:
			keys_to_map.append(legacy_san)
		for lkey: String in keys_to_map:
			if remap.has(lkey):
				if str(remap[lkey]) != new_key:
					remap[lkey] = ""
			else:
				remap[lkey] = new_key
	return remap


## Rewrites link targets across all matrix cells and beat_bank cards for remapped beat UIDs.
static func _rewrite_project_remapped_links(
	chapters: Array,
	remapped_keys: Dictionary,
	legacy_remap: Dictionary
) -> void:
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", "")).strip_edges()
		var mat_var: Variant = ch.get("matrix")
		if mat_var is Dictionary:
			var cells_var: Variant = (mat_var as Dictionary).get("cells")
			if cells_var is Dictionary:
				for c_var: Variant in (cells_var as Dictionary).values():
					if c_var is Dictionary:
						_rewrite_beat_links(c_var, ch_id, remapped_keys, legacy_remap)
		var bank_var: Variant = ch.get("beat_bank")
		if bank_var is Array:
			for card_var: Variant in (bank_var as Array):
				if card_var is Dictionary:
					_rewrite_beat_links(card_var, ch_id, remapped_keys, legacy_remap)


## Rewrites canonical, same-chapter shorthand, and unambiguous legacy targets on one beat dict.
static func _rewrite_beat_links(
	beat_dict: Dictionary,
	source_ch_id: String,
	remapped_keys: Dictionary,
	legacy_remap: Dictionary
) -> void:
	var links_var: Variant = beat_dict.get("links")
	if not (links_var is Array):
		return
	var links_arr: Array = links_var
	for item_var: Variant in links_arr:
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var target: String = str(item.get("target", "")).strip_edges()
		if target.is_empty():
			continue
		if remapped_keys.has(target):
			item["target"] = str(remapped_keys[target])
			continue
		if not source_ch_id.is_empty() and target.find("::") < 0:
			var local_key: String = make_script_key(source_ch_id, target)
			if remapped_keys.has(local_key):
				item["target"] = str(remapped_keys[local_key])
				continue
		var target_lower: String = target.to_lower()
		if legacy_remap.has(target_lower):
			var mapped_legacy: String = str(legacy_remap[target_lower])
			if not mapped_legacy.is_empty():
				item["target"] = mapped_legacy


## Returns the index of `chapter_id` inside `project["chapters"]`, or `-1` if missing.
static func find_chapter_index(project: Dictionary, chapter_id: String) -> int:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array) or chapter_id.is_empty():
		return -1
	var chapters: Array = chapters_var
	for i: int in range(chapters.size()):
		var ch_var: Variant = chapters[i]
		if ch_var is Dictionary:
			var ch: Dictionary = ch_var
			if str(ch.get("id", "")) == chapter_id:
				return i
	return -1


## Returns a reference to the active chapter dict inside `project["chapters"]`, or `{}`.
static func get_active_chapter(project: Dictionary) -> Dictionary:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return {}
	var chapters: Array = chapters_var
	if chapters.is_empty():
		return {}
	var idx: int = find_chapter_index(project, str(project.get("active_chapter_id", "")))
	var use_idx: int = idx if idx >= 0 else 0
	var ch_var: Variant = chapters[use_idx]
	return ch_var if ch_var is Dictionary else {}


## Allocates and returns the next unique beat UID (`"b_<n>"`), incrementing `beat_uid_seq`.
static func next_beat_uid(project: Dictionary) -> String:
	var seq: int = maxi(1, int(project.get("beat_uid_seq", 1)))
	project["beat_uid_seq"] = seq + 1
	return "b_%d" % seq


## Builds the composite dictionary key used in `script.beat_scripts`.
static func make_script_key(chapter_id: String, beat_uid: String) -> String:
	return "%s::%s" % [chapter_id, beat_uid]


## Deletes any `script.beat_scripts` key not referenced by a filled cell or parked Beat Bank card.
static func prune_orphaned_beat_scripts(project: Dictionary) -> int:
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		return 0
	var scr: Dictionary = scr_var
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		return 0
	var beat_scripts: Dictionary = bs_var
	if beat_scripts.is_empty():
		return 0
	var live_keys: Dictionary = {}
	var chapters_var: Variant = project.get("chapters")
	if chapters_var is Array:
		var chapters: Array = chapters_var
		for ch_var: Variant in chapters:
			if ch_var is Dictionary:
				_collect_chapter_live_script_keys(ch_var, live_keys)
	var to_erase: Array = []
	for key_var: Variant in beat_scripts.keys():
		if not live_keys.has(str(key_var)):
			to_erase.append(key_var)
	for key_var: Variant in to_erase:
		beat_scripts.erase(key_var)
	var lr_var: Variant = scr.get("line_registry")
	if lr_var is Dictionary and not (lr_var as Dictionary).is_empty():
		var lr: Dictionary = lr_var
		var lr_erase: Array = []
		for key_var: Variant in lr.keys():
			if not live_keys.has(str(key_var)):
				lr_erase.append(key_var)
		for key_var: Variant in lr_erase:
			lr.erase(key_var)
	return to_erase.size()


## Records live `chapter_id::beat_uid` keys from filled matrix cells and Beat Bank cards.
static func _collect_chapter_live_script_keys(ch: Dictionary, live_keys: Dictionary) -> void:
	var ch_id: String = str(ch.get("id", "")).strip_edges()
	if ch_id.is_empty():
		return
	var mat_var: Variant = ch.get("matrix")
	if mat_var is Dictionary:
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if cells_var is Dictionary:
			var cells: Dictionary = cells_var
			for c_var: Variant in cells.values():
				if c_var is Dictionary and ScreenplayModelCls.is_cell_filled(c_var as Dictionary):
					var c_dict: Dictionary = c_var
					var b_uid: String = str(c_dict.get("beat_uid", "")).strip_edges()
					if not b_uid.is_empty():
						live_keys[make_script_key(ch_id, b_uid)] = true
	var bank_var: Variant = ch.get("beat_bank")
	if bank_var is Array:
		var bank: Array = bank_var
		for card_var: Variant in bank:
			if card_var is Dictionary:
				var card: Dictionary = card_var
				var b_uid: String = str(card.get("beat_uid", "")).strip_edges()
				if not b_uid.is_empty():
					live_keys[make_script_key(ch_id, b_uid)] = true


## Removes outgoing links whose target no longer resolves to any filled cell or Beat Bank card.
static func prune_orphaned_beat_links(project: Dictionary) -> int:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return 0
	var chapters: Array = chapters_var
	var targets: Dictionary = {
		"composites": {},
		"uids": {},
		"uids_lower": {},
		"chapter_seqs": {},
		"seqs": {},
		"seqs_lower": {},
		"legacy": {}
	}
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			_collect_chapter_live_link_targets(ch_var, targets)
	var pruned_total: int = 0
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", "")).strip_edges()
		var mat_var: Variant = ch.get("matrix")
		if mat_var is Dictionary:
			var cells_var: Variant = (mat_var as Dictionary).get("cells")
			if cells_var is Dictionary:
				for c_var: Variant in (cells_var as Dictionary).values():
					if c_var is Dictionary:
						pruned_total += _prune_beat_dict_links(c_var, ch_id, targets)
		var bank_var: Variant = ch.get("beat_bank")
		if bank_var is Array:
			for card_var: Variant in (bank_var as Array):
				if card_var is Dictionary:
					pruned_total += _prune_beat_dict_links(card_var, ch_id, targets)
	return pruned_total


## Records live link target keys from filled matrix cells and Beat Bank cards in one chapter.
static func _collect_chapter_live_link_targets(ch: Dictionary, targets: Dictionary) -> void:
	var ch_id: String = str(ch.get("id", "")).strip_edges()
	var mat_var: Variant = ch.get("matrix")
	if mat_var is Dictionary:
		var cells_var: Variant = (mat_var as Dictionary).get("cells")
		if cells_var is Dictionary:
			var cells: Dictionary = cells_var
			for coord: String in ScreenplayModelCls.get_sorted_filled_coords(ch):
				var c_var: Variant = cells.get(coord)
				if c_var is Dictionary:
					_record_live_beat_link_targets(c_var, ch_id, targets)
	var bank_var: Variant = ch.get("beat_bank")
	if bank_var is Array:
		for card_var: Variant in (bank_var as Array):
			if card_var is Dictionary:
				_record_live_beat_link_targets(card_var, ch_id, targets)


## Adds canonical, shorthand, SEQ, and legacy target keys for a single live beat dictionary.
static func _record_live_beat_link_targets(
	beat_dict: Dictionary,
	ch_id: String,
	targets: Dictionary
) -> void:
	var composites: Dictionary = targets["composites"]
	var uids: Dictionary = targets["uids"]
	var uids_lower: Dictionary = targets["uids_lower"]
	var chapter_seqs: Dictionary = targets["chapter_seqs"]
	var seqs: Dictionary = targets["seqs"]
	var seqs_lower: Dictionary = targets["seqs_lower"]
	var legacy: Dictionary = targets["legacy"]
	var b_uid: String = str(beat_dict.get("beat_uid", "")).strip_edges()
	var seq_code: String = str(beat_dict.get("seq_code", "")).strip_edges()
	if not b_uid.is_empty():
		uids[b_uid] = true
		uids_lower[b_uid.to_lower()] = true
		uids_lower[_sanitize_legacy_token(b_uid, "b_0")] = true
		if not ch_id.is_empty():
			composites[make_script_key(ch_id, b_uid)] = true
		legacy["beat_%s" % b_uid.to_lower()] = true
		legacy["beat_%s" % _sanitize_legacy_token(b_uid, "b_0")] = true
	if not seq_code.is_empty():
		seqs[seq_code] = true
		seqs_lower[seq_code.to_lower()] = true
		seqs_lower[_sanitize_legacy_token(seq_code, "0000")] = true
		if not ch_id.is_empty():
			chapter_seqs[make_script_key(ch_id, seq_code)] = true
	if not seq_code.is_empty() and not b_uid.is_empty():
		legacy["seq_%s_%s" % [seq_code.to_lower(), b_uid.to_lower()]] = true
		legacy["seq_%s_%s" % [
			_sanitize_legacy_token(seq_code, "0000"),
			_sanitize_legacy_token(b_uid, "b_0")
		]] = true


## Returns true if `target` resolves to any live beat in `targets`.
static func _is_live_link_target(
	target: String,
	source_ch_id: String,
	targets: Dictionary
) -> bool:
	var clean: String = target.strip_edges()
	if clean.is_empty():
		return false
	var composites: Dictionary = targets["composites"]
	var uids: Dictionary = targets["uids"]
	var uids_lower: Dictionary = targets["uids_lower"]
	var chapter_seqs: Dictionary = targets["chapter_seqs"]
	var seqs: Dictionary = targets["seqs"]
	var seqs_lower: Dictionary = targets["seqs_lower"]
	var legacy: Dictionary = targets["legacy"]
	if clean.contains("::"):
		return composites.has(clean) or chapter_seqs.has(clean)
	if not source_ch_id.is_empty():
		var local_key: String = make_script_key(source_ch_id, clean)
		if composites.has(local_key) or chapter_seqs.has(local_key):
			return true
	if uids.has(clean) or seqs.has(clean):
		return true
	var lower_clean: String = clean.to_lower()
	if legacy.has(lower_clean):
		return true
	if lower_clean.begins_with("seq_"):
		var rest: String = lower_clean.substr(4)
		var b_idx: int = rest.rfind("_b_")
		if b_idx > 0:
			var seq_part: String = rest.substr(0, b_idx)
			var uid_part: String = rest.substr(b_idx + 1)
			return seqs_lower.has(seq_part) and uids_lower.has(uid_part)
	return false


## Filters dangling link entries out of one beat dictionary and returns the pruned count.
static func _prune_beat_dict_links(
	beat_dict: Dictionary,
	source_ch_id: String,
	targets: Dictionary
) -> int:
	var links_var: Variant = beat_dict.get("links")
	if not (links_var is Array):
		return 0
	var links_arr: Array = links_var
	if links_arr.is_empty():
		return 0
	var kept: Array[Dictionary] = []
	var pruned: int = 0
	for item_var: Variant in links_arr:
		if not (item_var is Dictionary):
			pruned += 1
			continue
		var item: Dictionary = item_var
		var target: String = str(item.get("target", "")).strip_edges()
		if _is_live_link_target(target, source_ch_id, targets):
			kept.append(item)
		else:
			pruned += 1
	if pruned > 0:
		beat_dict["links"] = kept
	return pruned


## Counts total filled beat cells across all chapters in `project`.
static func count_total_beats(project: Dictionary) -> int:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return 0
	var total: int = 0
	for ch_var: Variant in (chapters_var as Array):
		if not (ch_var is Dictionary):
			continue
		var mat_var: Variant = (ch_var as Dictionary).get("matrix")
		if not (mat_var is Dictionary):
			continue
		var cells_var: Variant = (mat_var as Dictionary).get("cells")
		if not (cells_var is Dictionary):
			continue
		for c_var: Variant in (cells_var as Dictionary).values():
			if c_var is Dictionary and ScreenplayModelCls.is_cell_filled(c_var as Dictionary):
				total += 1
	return total


## Collects all filled beats ordered by Chapter -> Act -> Row -> Col.
static func collect_all_beats_with_chapters(project: Dictionary) -> Array[Dictionary]:
	return ScreenplayModelCls.collect_project_beats(project, "")


## Computes project-wide pacing analytics across all chapters and acts in a V2 project.
static func compute_project_pacing_stats(project: Dictionary) -> Dictionary:
	return PacingAnalyticsCls.compute_project_pacing_stats(project)


## Formats a V2 (or V1) project dictionary as a One-Page Game Design Document in Markdown.
static func format_one_page_gdd_markdown(
	project: Dictionary,
	lang: String = "en",
	beat_title_fn: Callable = Callable(),
	fw_name_fn: Callable = Callable()
) -> String:
	var use_lang: String = "ru" if lang == "ru" else "en"
	var is_ru: bool = (use_lang == "ru")
	var norm: Dictionary = normalize_project(project)
	var raw_title: String = str(norm.get("title", "")).strip_edges()
	var title: String = raw_title
	if title.is_empty():
		title = "Без названия" if is_ru else "Untitled Project"
	var lines: Array[String] = [
		"# %s — %s" % [title, "Одностраничный GDD" if is_ru else "One-Page GDD"], ""
	]
	var updated_at: String = str(norm.get("updated_at", ""))
	if not updated_at.is_empty():
		lines.append("- **%s**: %s" % ["Обновлён" if is_ru else "Updated", updated_at])
	var chapters_var: Variant = norm.get("chapters")
	var chapters: Array = chapters_var if chapters_var is Array else []
	lines.append("- **%s**: %d" % ["Глав" if is_ru else "Chapters", chapters.size()])
	var proj_comment: String = ScriptCodecMetadataCls.format_markdown_comment(
		ScriptCodecMetadataCls.build_project_meta(norm)
	)
	if not proj_comment.is_empty():
		lines.append(proj_comment)
	var premise: String = str(norm.get("premise", "")).strip_edges()
	if not premise.is_empty():
		lines.append("")
		lines.append("## %s" % ("Замысел / Логлайн" if is_ru else "Premise / Logline"))
		lines.append(premise)
	_append_one_page_gdd_lines(lines, norm.get("one_page_gdd"), raw_title, is_ru)
	_append_bible_gdd_lines(lines, norm.get("bible"), is_ru)
	var entity_map: Dictionary = EntityRegistryCls.build_entity_map(norm)
	for ch_var: Variant in chapters:
		if ch_var is Dictionary:
			_append_chapter_gdd_lines(
				lines, ch_var, use_lang, is_ru, beat_title_fn, fw_name_fn, entity_map
			)
	return "\n".join(lines)


## Migrates a legacy V1 project dict into a V2 game project dict.
static func _migrate_v1_to_v2(old_proj: Dictionary) -> Dictionary:
	var raw_title: String = str(old_proj.get("title", "Untitled Project")).strip_edges()
	var game_title: String = raw_title
	var ch1_title: String = "Chapter 1"
	var split_idx: int = raw_title.findn(" - chapter ")
	if split_idx > 0:
		game_title = raw_title.substr(0, split_idx).strip_edges()
		var tail: String = raw_title.substr(split_idx + 3).strip_edges()
		if not tail.is_empty():
			ch1_title = tail
	var old_lore_var: Variant = old_proj.get("lore")
	var old_lore: Dictionary = old_lore_var if old_lore_var is Dictionary else {}
	var bible: Dictionary = make_default_bible(str(old_proj.get("premise", "")))
	for k: String in ["world", "enemies", "protagonist", "tone_constraints"]:
		bible[k] = str(old_lore.get(k, ""))
	bible["strict_user_lore"] = bool(old_lore.get("strict_user_lore", true))
	var mission: String = str(old_lore.get("story_mission", "")).strip_edges()
	if mission.is_empty():
		mission = str(old_proj.get("premise", "")).strip_edges()
	var old_mat_var: Variant = old_proj.get("matrix")
	var old_mat: Dictionary = old_mat_var if old_mat_var is Dictionary else {}
	var ch1: Dictionary = create_chapter(
		1, ch1_title, int(old_mat.get("act_count", 3)), int(old_mat.get("cols_per_act", 3)),
		int(old_mat.get("rows", 4)), mission, "ch_1"
	)
	var cells_var: Variant = old_mat.get("cells")
	if cells_var is Dictionary:
		var ch1_mat: Dictionary = ch1["matrix"]
		ch1_mat["cells"] = (cells_var as Dictionary).duplicate(true)
	var bank_var: Variant = old_proj.get("beat_bank")
	ch1["beat_bank"] = (bank_var as Array).duplicate(true) if bank_var is Array else []
	var mods_var: Variant = old_proj.get("backtracking_mods")
	ch1["backtracking_mods"] = (mods_var as Array).duplicate(true) if mods_var is Array else []
	ch1["framework_id"] = str(old_proj.get("framework_id", "none"))
	ch1["subtype"] = str(old_proj.get("subtype", ""))
	ch1["prompt_text"] = str(old_proj.get("prompt_text", ""))
	ch1["story_text"] = str(old_proj.get("story_text", ""))
	return {
		"schema_version": SCHEMA_VERSION,
		"id": str(old_proj.get("id", "")),
		"title": game_title,
		"premise": str(old_proj.get("premise", "")),
		"created_at": str(old_proj.get("created_at", "")),
		"updated_at": str(old_proj.get("updated_at", "")),
		"updated_ts": float(old_proj.get("updated_ts", 0.0)),
		"active_chapter_id": "ch_1",
		"bible": bible,
		"chapters": [ch1],
		"script": make_default_script(game_title),
		"one_page_gdd": make_default_one_page_gdd(game_title),
		"beat_uid_seq": 1,
		"entity_uid_seq": 1
	}


## Normalizes a Propp archetypes dictionary for legacy strings and structured entity bindings.
static func normalize_propp_archetypes(arch_var: Variant) -> Dictionary:
	var out: Dictionary = make_default_propp_archetypes()
	if arch_var is Dictionary:
		var src: Dictionary = arch_var
		for key: String in PROPP_ARCHETYPE_KEYS:
			out[key] = ProppArchetypeLinksCls.normalize_binding(src.get(key, ""))
	return out


## Normalizes a chapter's `propp` dictionary (`formula_string`, `moves`, `tokens`).
static func normalize_chapter_propp(propp_var: Variant) -> Dictionary:
	var out: Dictionary = make_default_chapter_propp()
	if not (propp_var is Dictionary):
		return out
	var src: Dictionary = propp_var
	out["formula_string"] = str(src.get("formula_string", "")).strip_edges()
	var norm_tokens: Array = _normalize_propp_token_list(src.get("tokens"))
	var norm_moves: Array = []
	var moves_var: Variant = src.get("moves")
	if moves_var is Array:
		var moves_arr: Array = moves_var
		for idx: int in range(moves_arr.size()):
			var mv_var: Variant = moves_arr[idx]
			if not (mv_var is Dictionary):
				continue
			var mv: Dictionary = mv_var
			var mv_tokens: Array = _normalize_propp_token_list(mv.get("tokens"))
			var mv_label: String = str(mv.get("label", "Move %d" % (idx + 1))).strip_edges()
			if mv_label.is_empty():
				mv_label = "Move %d" % (idx + 1)
			norm_moves.append({
				"index": maxi(1, int(mv.get("index", idx + 1))),
				"label": mv_label,
				"tokens": mv_tokens
			})
	out["moves"] = norm_moves
	out["tokens"] = norm_tokens
	return out


## Normalizes an array of parsed Propp token dictionaries.
static func _normalize_propp_token_list(tokens_var: Variant) -> Array:
	var out: Array = []
	if not (tokens_var is Array):
		return out
	var arr: Array = tokens_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var tok: Dictionary = item_var
		var beats_out: Array[int] = []
		var beats_var: Variant = tok.get("beats")
		if beats_var is Array:
			for b_var: Variant in beats_var:
				var bid: int = int(b_var)
				if bid >= 1 and bid <= 55:
					beats_out.append(bid)
		out.append({
			"raw": str(tok.get("raw", "")),
			"symbol": str(tok.get("symbol", "")),
			"name": str(tok.get("name", "")),
			"subtype_desc": str(tok.get("subtype_desc", "")),
			"beats": beats_out,
			"move_index": maxi(0, int(tok.get("move_index", 0))),
			"move_label": str(tok.get("move_label", "")),
			"repeat": maxi(1, int(tok.get("repeat", 1)))
		})
	return out


## Public wrapper normalizing `bible` with all expected V2 prose keys, `entities`, and Propp.
static func normalize_bible(bible_var: Variant, project: Dictionary = {}) -> Dictionary:
	return _normalize_bible(bible_var, project)


## Ensures `bible` has all expected V2 prose keys, `strict_user_lore`, `entities`, and Propp.
static func _normalize_bible(bible_var: Variant, project: Dictionary = {}) -> Dictionary:
	var out: Dictionary = make_default_bible()
	if bible_var is Dictionary:
		var src: Dictionary = bible_var
		for k: String in ["characters", "world", "items", "enemies", "protagonist",
				"gameplay_mechanics", "tone_constraints"]:
			out[k] = str(src.get(k, ""))
		out["strict_user_lore"] = bool(src.get("strict_user_lore", true))
		out["entities"] = EntityRegistryCls.normalize_entities(src.get("entities"), project)
		out["propp_archetypes"] = normalize_propp_archetypes(src.get("propp_archetypes"))
	return out


## Normalizes a cell or bank card `links` array into `{target, label, condition}` string dicts.
static func normalize_cell_links(links_var: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (links_var is Array):
		return out
	var links_arr: Array = links_var
	for item_var: Variant in links_arr:
		if item_var is Dictionary:
			var item: Dictionary = item_var
			var target: String = str(
				item.get("target", item.get("target_beat_uid", item.get("to", "")))
			).strip_edges()
			if not target.is_empty():
				out.append({
					"target": target,
					"label": str(item.get("label", item.get("text", ""))).strip_edges(),
					"condition": str(item.get("condition", "")).strip_edges()
				})
		elif item_var != null:
			var target_str: String = str(item_var).strip_edges()
			if not target_str.is_empty():
				out.append({"target": target_str, "label": "", "condition": ""})
	return out


## Ensures `chapters` is a non-empty array of normalized chapter dictionaries.
static func _normalize_chapters(chapters_var: Variant) -> Array:
	var out: Array = []
	if chapters_var is Array:
		var arr: Array = chapters_var
		for i: int in range(arr.size()):
			var item_var: Variant = arr[i]
			if not (item_var is Dictionary):
				continue
			var src: Dictionary = item_var
			var ch_num: int = maxi(1, int(src.get("chapter_num", i + 1)))
			var mat_var: Variant = src.get("matrix")
			var mat: Dictionary = mat_var if mat_var is Dictionary else {}
			var ch: Dictionary = create_chapter(
				ch_num, str(src.get("title", "Chapter %d" % ch_num)),
				int(mat.get("act_count", 3)), int(mat.get("cols_per_act", 3)),
				int(mat.get("rows", 4)), str(src.get("mission", "")),
				str(src.get("id", "ch_%d" % ch_num))
			)
			var ch_mat: Dictionary = ch["matrix"]
			var cells_var: Variant = mat.get("cells")
			if cells_var is Dictionary:
				var norm_cells: Dictionary = cells_var
				for c_key: Variant in norm_cells.keys():
					var c_item: Variant = norm_cells.get(c_key)
					if c_item is Dictionary:
						var c_dict: Dictionary = c_item
						var et_var: Variant = c_dict.get("entity_tags")
						if not (et_var is Array) or not (et_var as Array).is_empty():
							c_dict["entity_tags"] = EntityRegistryCls.normalize_entity_tags(et_var)
						if c_dict.has("framework_meta"):
							var norm_fm: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
								c_dict.get("framework_meta")
							)
							if not norm_fm.is_empty():
								c_dict["framework_meta"] = norm_fm
						var lk_var: Variant = c_dict.get("links")
						if not (lk_var is Array) or not (lk_var as Array).is_empty():
							c_dict["links"] = normalize_cell_links(lk_var)
				ch_mat["cells"] = norm_cells
			var counts_var: Variant = mat.get("act_slot_counts")
			if counts_var is Array:
				ch_mat["act_slot_counts"] = counts_var
			BeatMatrixOpsCls.ensure_act_slot_counts(ch_mat)
			var raw_deck: String = str(mat.get("deck_source", "kgb")).strip_edges().to_lower()
			ch_mat["deck_source"] = (
				raw_deck if ProppArchetypeLinksCls.SUPPORTED_DECK_SOURCES.has(raw_deck) else "kgb"
			)
			var raw_target: int = int(mat.get("target_scene_count", 0))
			ch_mat["target_scene_count"] = 0 if raw_target <= 0 else clampi(raw_target, 1, 200)
			var bank_var: Variant = src.get("beat_bank")
			var norm_bank: Array = bank_var if bank_var is Array else []
			for b_item: Variant in norm_bank:
				if b_item is Dictionary:
					var b_dict: Dictionary = b_item
					var b_fm: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(
						b_dict.get("framework_meta")
					)
					if not b_fm.is_empty():
						b_dict["framework_meta"] = b_fm
					b_dict["entity_tags"] = EntityRegistryCls.normalize_entity_tags(
						b_dict.get("entity_tags")
					)
					if b_dict.has("links"):
						b_dict["links"] = normalize_cell_links(b_dict.get("links"))
			ch["beat_bank"] = norm_bank
			ch["propp"] = normalize_chapter_propp(src.get("propp"))
			var mods_var: Variant = src.get("backtracking_mods")
			ch["backtracking_mods"] = mods_var if mods_var is Array else []
			ch["framework_id"] = str(src.get("framework_id", "none"))
			ch["subtype"] = str(src.get("subtype", ""))
			var lens_id: String = str(src.get("craft_lens_id", "none")).strip_edges()
			ch["craft_lens_id"] = "none" if lens_id.is_empty() else lens_id
			ch["include_beat_examples"] = bool(src.get("include_beat_examples", false))
			ch["prompt_text"] = str(src.get("prompt_text", ""))
			ch["pitch_text"] = str(src.get("pitch_text", ""))
			ch["story_text"] = str(src.get("story_text", ""))
			ch["continuity_summary"] = str(src.get("continuity_summary", ""))
			ch["ref_board"] = _normalize_ref_board(src.get("ref_board"))
			out.append(ch)
	if out.is_empty():
		out.append(create_chapter(1, "Chapter 1", 3, 3, 4, "", "ch_1"))
	return out


## Ensures a chapter's `ref_board` dictionary contains all expected keys and valid paths.
static func _normalize_ref_board(rb_var: Variant) -> Dictionary:
	var out: Dictionary = make_default_ref_board()
	if rb_var is Dictionary:
		var src: Dictionary = rb_var
		var off_var: Variant = src.get("view_offset")
		if off_var is Array and (off_var as Array).size() >= 2:
			var off_arr: Array = off_var
			out["view_offset"] = [float(off_arr[0]), float(off_arr[1])]
		out["zoom"] = clampf(float(src.get("zoom", 1.0)), 0.1, 4.0)
		out["images"] = _normalize_ref_entries(
			src.get("images"), SafeLauncherCls.IMAGE_EXTS, "images"
		)
		out["media_refs"] = _normalize_ref_entries(
			src.get("media_refs"), SafeLauncherCls.MEDIA_EXTS, "media_refs"
		)
		out["groups"] = _normalize_ref_groups(src.get("groups"))
		out["links"] = _normalize_ref_links(src.get("links"))
		out["notes"] = _normalize_ref_notes(src.get("notes"))
	return out


## Normalizes `ref_board.links` entries into `{id, title, url, kind, notes}` dictionaries.
static func _normalize_ref_links(arr_var: Variant) -> Array:
	var out: Array = []
	if not (arr_var is Array):
		return out
	var arr: Array = arr_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var src: Dictionary = item_var
		var lid: String = str(src.get("id", "")).strip_edges()
		var raw_url: String = str(src.get("url", "")).strip_edges()
		if lid.is_empty() and raw_url.is_empty():
			continue
		if lid.is_empty():
			lid = "link_%d" % (out.size() + 1)
		var raw_kind: String = str(src.get("kind", "web")).strip_edges()
		out.append({
			"id": lid,
			"title": str(src.get("title", "")).strip_edges(),
			"url": raw_url,
			"kind": raw_kind if not raw_kind.is_empty() else "web",
			"notes": str(src.get("notes", ""))
		})
	return out


## Normalizes `ref_board.notes` sticky-note entries into `{id, title, body, x, y, w, h, color}`.
static func _normalize_ref_notes(arr_var: Variant) -> Array:
	var out: Array = []
	if not (arr_var is Array):
		return out
	var arr: Array = arr_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var src: Dictionary = item_var
		var nid: String = str(src.get("id", "")).strip_edges()
		if nid.is_empty():
			nid = "note_%d" % (out.size() + 1)
		var color_str: String = str(src.get("color", "#FBBF24")).strip_edges()
		if color_str.is_empty() or not Color.html_is_valid(color_str):
			color_str = "#FBBF24"
		elif not color_str.begins_with("#"):
			color_str = "#" + color_str
		out.append({
			"id": nid,
			"title": str(src.get("title", "")).strip_edges(),
			"body": str(src.get("body", "")),
			"x": float(src.get("x", 0.0)),
			"y": float(src.get("y", 0.0)),
			"w": maxf(140.0, float(src.get("w", 240.0))),
			"h": maxf(100.0, float(src.get("h", 160.0))),
			"color": color_str
		})
	return out


## Normalizes `ref_board.groups` UE4 comment box dictionaries with safe defaults.
static func _normalize_ref_groups(arr_var: Variant) -> Array:
	var out: Array = []
	if not (arr_var is Array):
		return out
	var arr: Array = arr_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var src: Dictionary = item_var
		var gid: String = str(src.get("id", "")).strip_edges()
		if gid.is_empty():
			continue
		var raw_title: String = str(src.get("title", "Group")).strip_edges()
		var pos_var: Variant = src.get("pos")
		var pos_out: Array = [0.0, 0.0]
		if pos_var is Array and (pos_var as Array).size() >= 2:
			var p_arr: Array = pos_var
			pos_out = [float(p_arr[0]), float(p_arr[1])]
		var sz_var: Variant = src.get("size")
		var sz_out: Array = [360.0, 260.0]
		if sz_var is Array and (sz_var as Array).size() >= 2:
			var s_arr: Array = sz_var
			sz_out = [maxf(160.0, float(s_arr[0])), maxf(100.0, float(s_arr[1]))]
		var color_str: String = str(src.get("color", "#4D8BFF")).strip_edges()
		if color_str.is_empty() or not Color.html_is_valid(color_str):
			color_str = "#4D8BFF"
		elif not color_str.begins_with("#"):
			color_str = "#" + color_str
		var members_out: Array = []
		var seen: Dictionary = {}
		var members_var: Variant = src.get("member_ids")
		if members_var is Array:
			var m_arr: Array = members_var
			for mid_var: Variant in m_arr:
				var mid: String = str(mid_var).strip_edges()
				if not mid.is_empty() and not seen.has(mid):
					seen[mid] = true
					members_out.append(mid)
		out.append({
			"id": gid,
			"title": raw_title if not raw_title.is_empty() else "Group",
			"pos": pos_out,
			"size": sz_out,
			"color": color_str,
			"member_ids": members_out
		})
	return out


## Normalizes `ref_board` image/media entries and flags malformed or disallowed paths on load.
static func _normalize_ref_entries(
	arr_var: Variant, allowed_exts: Array[String], section_name: String
) -> Array:
	var out: Array = []
	if not (arr_var is Array):
		return out
	var arr: Array = arr_var
	for item_var: Variant in arr:
		if not (item_var is Dictionary):
			continue
		var entry: Dictionary = (item_var as Dictionary).duplicate(true)
		var raw_path: String = str(entry.get("path", "")).strip_edges()
		var is_valid: bool = SafeLauncherCls.is_valid_media_path(raw_path, allowed_exts, false, true)
		entry["path"] = raw_path
		entry["path_valid"] = is_valid
		if not is_valid:
			push_warning(
				"ProjectSchema: flagged invalid ref_board.%s path: %s" % [section_name, raw_path]
			)
		out.append(entry)
	return out


## Ensures `script` has `title_page` and `beat_scripts` dictionaries.
static func _normalize_script(script_var: Variant, fallback_title: String) -> Dictionary:
	var out: Dictionary = make_default_script(fallback_title)
	if script_var is Dictionary:
		var src: Dictionary = script_var
		var tp_var: Variant = src.get("title_page")
		if tp_var is Dictionary:
			var tp_src: Dictionary = tp_var
			var tp_out: Dictionary = out["title_page"]
			tp_out["title"] = str(tp_src.get("title", fallback_title))
			tp_out["credit"] = str(tp_src.get("credit", "Written by"))
			tp_out["author"] = str(tp_src.get("author", ""))
			tp_out["screenplay_by"] = str(tp_src.get("screenplay_by", ""))
			tp_out["story_by"] = str(tp_src.get("story_by", ""))
			tp_out["based_on"] = str(tp_src.get("based_on", ""))
			tp_out["draft_date"] = str(tp_src.get("draft_date", ""))
			tp_out["source"] = str(tp_src.get("source", ""))
			tp_out["contact"] = str(tp_src.get("contact", ""))
			tp_out["copyright"] = str(tp_src.get("copyright", ""))
			tp_out["notes"] = str(tp_src.get("notes", ""))
			for k_var: Variant in tp_src.keys():
				var k_str: String = str(k_var).strip_edges()
				if k_str.is_empty() or tp_out.has(k_str):
					continue
				tp_out[k_str] = str(tp_src[k_var])
		var bs_var: Variant = src.get("beat_scripts")
		if bs_var is Dictionary:
			out["beat_scripts"] = bs_var
		out["line_registry"] = LineIdRegistryCls.normalize_registry(src.get("line_registry"))
	return out


## Public helper normalizing `one_page_gdd` with valid orientation, meta, sections, and art refs.
static func normalize_one_page_gdd(gdd_var: Variant, fallback_title: String = "") -> Dictionary:
	return _normalize_one_page_gdd(gdd_var, fallback_title)


## Ensures `one_page_gdd` contains valid orientation, metadata, prose sections, and reference art.
static func _normalize_one_page_gdd(gdd_var: Variant, fallback_title: String = "") -> Dictionary:
	var out: Dictionary = make_default_one_page_gdd(fallback_title)
	if not (gdd_var is Dictionary):
		return out
	var src: Dictionary = gdd_var
	var orient: String = str(src.get("orientation", "wide")).strip_edges().to_lower()
	out["orientation"] = "tall" if orient == "tall" else "wide"
	var meta_var: Variant = src.get("meta")
	if meta_var is Dictionary:
		var meta_src: Dictionary = meta_var
		var meta_out: Dictionary = out["meta"]
		if meta_src.has("game_name"):
			meta_out["game_name"] = str(meta_src.get("game_name", ""))
		for mk: String in [
			"release_date", "genre", "art_style", "platform", "price_scope", "tagline"
		]:
			meta_out[mk] = str(meta_src.get(mk, ""))
	for sec_k: String in [
		"executive_pitch",
		"usps",
		"core_loop",
		"mechanics_tools",
		"locations_flow",
		"encounters_boss",
		"story_beats",
		"objectives_agency",
		"presentation_scope"
	]:
		out[sec_k] = str(src.get(sec_k, ""))
	var ref_out: Array = []
	var ref_var: Variant = src.get("reference_art")
	if ref_var is Array:
		for item_var: Variant in (ref_var as Array):
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var
			var r_title: String = str(item.get("title", "")).strip_edges()
			var r_path: String = str(item.get("path_or_url", "")).strip_edges()
			if r_title.is_empty() and r_path.is_empty():
				continue
			var path_cls: Dictionary = ProjectMediaInventoryCls.classify_media_path(
				r_path, SafeLauncherCls.IMAGE_EXTS, true, "", false
			)
			var is_valid: bool = bool(path_cls.get("valid", false))
			if not r_path.is_empty() and not is_valid:
				push_warning(
					"ProjectSchema: flagged invalid one_page_gdd.reference_art path_or_url: %s"
					% r_path
				)
			ref_out.append({
				"title": r_title,
				"path_or_url": r_path,
				"path_valid": is_valid
			})
	out["reference_art"] = ref_out
	return out


## Appends structured `one_page_gdd` metadata, nine prose sections, and reference art to `lines`.
static func _append_one_page_gdd_lines(
	lines: Array[String],
	gdd_var: Variant,
	project_title: String,
	is_ru: bool
) -> void:
	if not (gdd_var is Dictionary):
		return
	var gdd: Dictionary = gdd_var
	var section_lines: Array[String] = []
	var meta_lines: Array[String] = _format_one_page_gdd_meta_lines(
		gdd.get("meta"), project_title, is_ru
	)
	if not meta_lines.is_empty():
		section_lines.append("")
		section_lines.append("### %s" % ("Метаданные" if is_ru else "Metadata"))
		section_lines.append_array(meta_lines)
	for sec: Array in [
		["executive_pitch", "Краткий питч", "Executive Pitch"],
		["usps", "Уникальные особенности (USP)", "Unique Selling Points (USPs)"],
		["core_loop", "Базовый игровой цикл", "Core Gameplay Loop"],
		["mechanics_tools", "Механики и инструменты", "Mechanics & Tools"],
		["locations_flow", "Локации и поток пространства", "Locations & Spatial Flow"],
		["encounters_boss", "Столкновения и босс", "Encounters & Boss"],
		["story_beats", "Сюжет и биты", "Story & Beats"],
		["objectives_agency", "Цели и свобода игрока", "Objectives & Player Agency"],
		["presentation_scope", "Презентация и рамки скоупа", "Presentation & Scope"]
	]:
		var body: String = str(gdd.get(str(sec[0]), "")).strip_edges()
		if not body.is_empty():
			section_lines.append("")
			section_lines.append("### %s" % str(sec[1] if is_ru else sec[2]))
			section_lines.append(body)
	var art_lines: Array[String] = _format_one_page_gdd_reference_art_lines(
		gdd.get("reference_art")
	)
	if not art_lines.is_empty():
		section_lines.append("")
		section_lines.append("### %s" % ("Референс-арт" if is_ru else "Reference Art"))
		section_lines.append_array(art_lines)
	if not section_lines.is_empty():
		lines.append("")
		lines.append("## %s" % ("Одностраничный GDD" if is_ru else "One-Page GDD"))
		lines.append_array(section_lines)


## Formats populated `one_page_gdd.meta` fields as localized Markdown bullet lines.
static func _format_one_page_gdd_meta_lines(
	meta_var: Variant,
	project_title: String,
	is_ru: bool
) -> Array[String]:
	var out: Array[String] = []
	if not (meta_var is Dictionary):
		return out
	var meta: Dictionary = meta_var
	var other_fields: Array[Array] = [
		["tagline", "Слоган", "Tagline"],
		["genre", "Жанр", "Genre"],
		["art_style", "Арт-стиль", "Art Style"],
		["platform", "Платформа", "Platform"],
		["release_date", "Дата релиза", "Release Date"],
		["price_scope", "Цена / Скоуп", "Price / Scope"]
	]
	var extra_lines: Array[String] = []
	for pair: Array in other_fields:
		var val: String = str(meta.get(str(pair[0]), "")).strip_edges()
		if not val.is_empty():
			extra_lines.append("- **%s**: %s" % [str(pair[1] if is_ru else pair[2]), val])
	var game_name: String = str(meta.get("game_name", "")).strip_edges()
	var has_custom_name: bool = (
		not game_name.is_empty() and game_name != project_title.strip_edges()
	)
	if not extra_lines.is_empty() or has_custom_name:
		if not game_name.is_empty():
			out.append("- **%s**: %s" % [
				"Название игры" if is_ru else "Game Name", game_name
			])
		out.append_array(extra_lines)
	return out


## Formats populated `one_page_gdd.reference_art` entries as Markdown bullet lines.
static func _format_one_page_gdd_reference_art_lines(art_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if not (art_var is Array):
		return out
	for item_var: Variant in (art_var as Array):
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var r_title: String = str(item.get("title", "")).strip_edges()
		var r_path: String = str(item.get("path_or_url", "")).strip_edges()
		if not r_title.is_empty() and not r_path.is_empty():
			out.append("- **%s**: %s" % [r_title, r_path])
		elif not r_title.is_empty():
			out.append("- **%s**" % r_title)
		elif not r_path.is_empty():
			out.append("- %s" % r_path)
	return out


## Appends Game Bible Markdown lines (including bound Propp archetypes) to `lines`.
static func _append_bible_gdd_lines(lines: Array[String], bible_var: Variant, is_ru: bool) -> void:
	if not (bible_var is Dictionary):
		return
	var bible: Dictionary = bible_var
	var section_lines: Array[String] = []
	var protag_ents: Array[Dictionary] = EntityRegistryCls.get_protagonists(bible)
	if not protag_ents.is_empty():
		var p_labels: Array[String] = []
		for ent: Dictionary in protag_ents:
			var pname: String = str(ent.get("display_name", "")).strip_edges()
			var prole: String = str(ent.get("role", "")).strip_edges()
			var psum: String = str(ent.get("summary", "")).strip_edges()
			var item_s: String = "★ %s" % pname
			if not prole.is_empty():
				item_s += " [%s]" % prole
			if not psum.is_empty():
				item_s += " — %s" % psum
			p_labels.append(item_s)
		section_lines.append("- **%s**: %s" % [
			"Протагонист" if is_ru else "Protagonist", "; ".join(p_labels)
		])
	for sec: Array in [
		["characters", "Персонажи", "Characters"], ["world", "Мир", "World"],
		["items", "Предметы", "Items"], ["enemies", "Враги", "Enemies"],
		["protagonist", "Протагонист", "Protagonist"],
		["gameplay_mechanics", "Геймплейные механики", "Gameplay Mechanics"],
		["tone_constraints", "Тон и рамки", "Tone & Scope"]
	]:
		var skey: String = str(sec[0])
		if skey == "protagonist" and not protag_ents.is_empty():
			continue
		var body: String = str(bible.get(skey, "")).strip_edges()
		if not body.is_empty():
			section_lines.append("- **%s**: %s" % [str(sec[1] if is_ru else sec[2]), body])
	var entity_lines: Array[String] = EntityRegistryCls.format_entities_for_gdd(bible, is_ru)
	var ent_map: Dictionary = ProppArchetypeLinksCls.build_entity_map_from_array(
		bible.get("entities")
	)
	var arch_lines: Array[String] = _format_propp_archetypes_gdd_lines(
		bible.get("propp_archetypes"), is_ru, ent_map
	)
	if not section_lines.is_empty() or not entity_lines.is_empty() or not arch_lines.is_empty():
		lines.append("")
		lines.append("## %s" % ("Библия игры" if is_ru else "Game Bible"))
		lines.append_array(section_lines)
		lines.append_array(entity_lines)
		if not arch_lines.is_empty():
			lines.append("")
			lines.append("### %s" % (
				"Архетипы персонажей Проппа" if is_ru else "Propp Character Archetypes"
			))
			lines.append_array(arch_lines)


## Formats non-empty Propp archetype bindings as Markdown bullet lines.
static func _format_propp_archetypes_gdd_lines(
	arch_var: Variant,
	is_ru: bool,
	entity_map: Dictionary = {}
) -> Array[String]:
	var out: Array[String] = []
	if not (arch_var is Dictionary):
		return out
	var arch: Dictionary = arch_var
	for pair: Array in [
		["hero", "Герой", "Hero"],
		["villain", "Вредитель", "Villain"],
		["donor", "Даритель", "Donor"],
		["helper", "Помощник", "Helper"],
		["princess", "Царевна и её отец", "Princess & Father"],
		["dispatcher", "Отправитель", "Dispatcher"],
		["false_hero", "Ложный герой", "False Hero"]
	]:
		var val: String = ProppArchetypeLinksCls.resolve_display_name(
			arch.get(str(pair[0]), ""), entity_map
		)
		if not val.is_empty():
			out.append("- **%s**: %s" % [str(pair[1] if is_ru else pair[2]), val])
	return out


## Appends one chapter's metadata, beat matrix (with `SEQ.`), and story text to `lines`.
static func _append_chapter_gdd_lines(
	lines: Array[String],
	ch: Dictionary,
	use_lang: String,
	is_ru: bool,
	beat_title_fn: Callable,
	fw_name_fn: Callable,
	entity_map: Dictionary = {}
) -> void:
	var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
	var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
	lines.append("")
	lines.append("## %s" % ch_title)
	var ch_comment: String = ScriptCodecMetadataCls.format_markdown_comment(
		ScriptCodecMetadataCls.build_chapter_meta(ch)
	)
	if not ch_comment.is_empty():
		lines.append(ch_comment)
	var fw_id: String = str(ch.get("framework_id", "none"))
	var fw_label: String = str(fw_name_fn.call(fw_id, use_lang)) if fw_name_fn.is_valid() else fw_id
	var subtype: String = str(ch.get("subtype", ""))
	if not subtype.is_empty():
		fw_label += " / " + subtype
	var mat_var: Variant = ch.get("matrix")
	var mat: Dictionary = mat_var if mat_var is Dictionary else {}
	var act_count: int = clampi(int(mat.get("act_count", 3)), 1, 5)
	var cols_per_act: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	var rows: int = maxi(1, int(mat.get("rows", 4)))
	lines.append("- **%s**: %s | **%s**: %d × %d × %d" % [
		"Макроструктура" if is_ru else "Framework", fw_label,
		"Матрица" if is_ru else "Matrix", act_count, rows, cols_per_act
	])
	var mission: String = str(ch.get("mission", "")).strip_edges()
	if not mission.is_empty():
		lines.append("- **%s**: %s" % ["Миссия" if is_ru else "Mission", mission])
	_append_chapter_propp_gdd_lines(lines, ch.get("propp"), is_ru)
	var cells_var: Variant = mat.get("cells")
	var cells: Dictionary = cells_var if cells_var is Dictionary else {}
	var sorted_coords: Array[String] = ScreenplayModelCls.get_sorted_filled_coords(ch)
	if sorted_coords.is_empty():
		lines.append("_(" + ("Ячейки пусты." if is_ru else "No beats placed.") + ")_")
	var last_act: int = -1
	for coord: String in sorted_coords:
		var cell_var: Variant = cells.get(coord)
		if not (cell_var is Dictionary):
			continue
		var cell: Dictionary = cell_var
		var pos: Vector3i = ScreenplayModelCls.parse_coord(coord)
		if pos.x != last_act:
			lines.append("")
			lines.append("### %s %d" % ["Акт" if is_ru else "Act", pos.x + 1])
			last_act = pos.x
		var beat_txt: String = _format_gdd_cell_text(cell, use_lang, is_ru, beat_title_fn)
		var seq_code: String = str(cell.get("seq_code", "")).strip_edges()
		var seq_tag: String = "SEQ. %s " % seq_code if not seq_code.is_empty() else ""
		var line_s: String = "- **[%sA%d R%dC%d]** %s" % [
			seq_tag, pos.x + 1, pos.y + 1, pos.z + 1, beat_txt
		]
		var notes: String = (
			str(cell.get("synopsis", "")).strip_edges()
			if cell.has("synopsis") else str(cell.get("notes", "")).strip_edges()
		)
		if not notes.is_empty():
			line_s += " — %s" % notes
		lines.append(line_s)
		var resolved: Dictionary = EntityRegistryCls.resolve_entity_tags(
			entity_map, cell.get("entity_tags")
		)
		var tag_line: String = str(resolved.get("tag_line", "")).strip_edges()
		if not tag_line.is_empty():
			lines.append("  %s" % tag_line)
		var beat_comment: String = ScriptCodecMetadataCls.format_markdown_comment(
			ScriptCodecMetadataCls.build_beat_meta(cell, coord)
		)
		if not beat_comment.is_empty():
			lines.append("  %s" % beat_comment)
	var story_text: String = str(ch.get("story_text", "")).strip_edges()
	if not story_text.is_empty():
		lines.append("")
		lines.append("### %s" % ("Сюжет" if is_ru else "Story Treatment"))
		lines.append(story_text)


## Appends a chapter's Propp formula and move outline to One-Page GDD Markdown `lines`.
static func _append_chapter_propp_gdd_lines(
	lines: Array[String],
	propp_var: Variant,
	is_ru: bool
) -> void:
	if not (propp_var is Dictionary):
		return
	var propp: Dictionary = propp_var
	var formula_str: String = str(propp.get("formula_string", "")).strip_edges()
	var moves_var: Variant = propp.get("moves")
	var moves: Array = moves_var if moves_var is Array else []
	if formula_str.is_empty() and moves.is_empty():
		return
	if not formula_str.is_empty():
		lines.append("- **%s**: `%s`" % [
			"Формула Проппа" if is_ru else "Propp Formula", formula_str
		])
	for mv_var: Variant in moves:
		if not (mv_var is Dictionary):
			continue
		var mv: Dictionary = mv_var
		var mv_lbl: String = str(mv.get("label", "Move")).strip_edges()
		var toks_var: Variant = mv.get("tokens")
		var toks: Array = toks_var if toks_var is Array else []
		var parts: Array[String] = []
		for t_var: Variant in toks:
			if not (t_var is Dictionary):
				continue
			var tok: Dictionary = t_var
			var raw_s: String = str(tok.get("raw", ""))
			var name_s: String = str(tok.get("name", ""))
			var sub_s: String = str(tok.get("subtype_desc", "")).strip_edges()
			var rep: int = int(tok.get("repeat", 1))
			var rep_s: String = " ×%d" % rep if rep > 1 else ""
			if not sub_s.is_empty():
				parts.append("%s%s (%s: %s)" % [raw_s, rep_s, name_s, sub_s])
			else:
				parts.append("%s%s (%s)" % [raw_s, rep_s, name_s])
		if not parts.is_empty():
			lines.append("  - **%s**: %s" % [mv_lbl, " → ".join(parts)])


## Idempotently merges each filled beat's `notes` and `script.beat_scripts[key]`.
static func _unify_beat_notes_and_scripts(project: Dictionary) -> void:
	var chapters_var: Variant = project.get("chapters")
	if not (chapters_var is Array):
		return
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = make_default_script(str(project.get("title", "")))
	var scr: Dictionary = project["script"]
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		scr["beat_scripts"] = {}
	var beat_scripts: Dictionary = scr["beat_scripts"]
	var chapters: Array = chapters_var
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		_unify_chapter_beats(ch_var, beat_scripts)


## Migrates legacy `notes` into decoupled `synopsis` & `beat_scripts` without overwriting either.
static func _unify_chapter_beats(ch: Dictionary, beat_scripts: Dictionary) -> void:
	var ch_id: String = str(ch.get("id", ""))
	var mat_var: Variant = ch.get("matrix")
	if not (mat_var is Dictionary):
		return
	var mat: Dictionary = mat_var
	var cells_var: Variant = mat.get("cells")
	if not (cells_var is Dictionary):
		return
	var cells: Dictionary = cells_var
	for c_var: Variant in cells.values():
		if not (c_var is Dictionary) or not ScreenplayModelCls.is_cell_filled(c_var as Dictionary):
			continue
		var cell: Dictionary = c_var
		if cell.has("synopsis"):
			continue
		var beat_uid: String = str(cell.get("beat_uid", "")).strip_edges()
		if beat_uid.is_empty():
			continue
		var skey: String = make_script_key(ch_id, beat_uid)
		var notes_raw: String = str(cell.get("notes", ""))
		var notes_trim: String = notes_raw.strip_edges()
		var body_trim: String = _extract_script_raw(beat_scripts, skey).strip_edges()
		cell["synopsis"] = notes_raw
		if body_trim.is_empty() and not notes_trim.is_empty():
			beat_scripts[skey] = notes_raw


## Returns raw script text string for `key` (supports String or Dict entries).
static func _extract_script_raw(beat_scripts: Dictionary, key: String) -> String:
	var entry_var: Variant = beat_scripts.get(key)
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var
		return str(entry.get("fountain", entry.get("text", "")))
	if entry_var != null:
		return str(entry_var)
	return ""


## Formats beat titles for a single GDD matrix line.
static func _format_gdd_cell_text(
	cell: Dictionary,
	use_lang: String,
	is_ru: bool,
	beat_title_fn: Callable
) -> String:
	var custom_title: String = str(cell.get("custom_title", "")).strip_edges()
	var beat_labels: Array[String] = []
	for bid: int in ScreenplayModelCls.extract_beat_ids(cell):
		var b_title: String = (
			str(beat_title_fn.call(bid, use_lang))
			if beat_title_fn.is_valid() else "Beat #%d" % bid
		)
		beat_labels.append("#%d %s" % [bid, b_title])
	if not beat_labels.is_empty():
		var kgb_s: String = " + ".join(beat_labels)
		return kgb_s if custom_title.is_empty() else "%s [%s]" % [custom_title, kgb_s]
	return custom_title if not custom_title.is_empty() else (
		"Свой бит" if is_ru else "Custom Beat"
	)
