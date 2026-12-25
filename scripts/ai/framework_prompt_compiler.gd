## Data-driven compiler turning `DataStore.frameworks_data` entries into bounded AI system rules.
extends RefCounted

## Maximum character budget for a compiled framework system rule block.
const MAX_RULE_CHARS: int = 3200
## Preloaded Propp formula parser for canonical structural phase modes.
const ProppParserCls = preload("res://scripts/ui/propp_formula_parser.gd")

## Mapping from framework ID to its primary list key in `data/frameworks.json`.
const LIST_KEYS: Dictionary = {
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


## Compiles a grounded, bounded system-prompt rule for `framework_id` and optional `subtype`.
static func compile_framework_rule(
	frameworks_data: Dictionary,
	framework_id: String,
	subtype: String = "",
	lang: String = "en",
	propp_data: Dictionary = {}
) -> String:
	var fw_id: String = framework_id.to_lower().strip_edges()
	if fw_id.is_empty() or fw_id == "none" or fw_id == "random":
		return ""
	var fw_var: Variant = frameworks_data.get(fw_id)
	if not (fw_var is Dictionary):
		return ""
	var fw: Dictionary = fw_var
	var use_lang: String = "ru" if lang == "ru" else "en"
	var clean_sub: String = subtype.strip_edges()
	if clean_sub.to_lower() == "random" or clean_sub.to_lower() == "none":
		clean_sub = ""

	var is_ru: bool = (use_lang == "ru")
	var lines: Array[String] = []
	var fw_name: String = _loc_str(fw, "name", use_lang)
	var source: String = str(fw.get("source", "")).strip_edges()
	var fw_prefix: String = "МАКРОСТРУКТУРА" if is_ru else "MACRO FRAMEWORK"
	var header: String = "%s — %s" % [fw_prefix, fw_name.to_upper()]
	if not source.is_empty():
		header += " (%s)" % source
	lines.append(header + ":")

	var overview: String = _loc_str(fw, "summary", use_lang)
	if not overview.is_empty():
		var ov_lbl: String = "Обзор" if is_ru else "Overview"
		lines.append("%s: %s" % [ov_lbl, overview])

	if fw_id == "propp":
		_append_propp_body(lines, fw, clean_sub, use_lang, propp_data)
	elif fw_id == "save_the_cat":
		_append_save_the_cat_body(lines, fw, clean_sub, use_lang)
	else:
		_append_standard_body(lines, fw, fw_id, clean_sub, use_lang)

	return _cap_text("\n".join(lines), MAX_RULE_CHARS)


## Appends Propp Morphology phase guidance when `subtype` matches a phase, else key concepts.
static func _append_propp_body(
	lines: Array[String],
	fw: Dictionary,
	subtype: String,
	lang: String,
	propp_data: Dictionary = {}
) -> void:
	if not subtype.is_empty() and not propp_data.is_empty():
		var matched_phase: Dictionary = _match_propp_phase(propp_data, subtype, lang)
		if not matched_phase.is_empty():
			lines.append("Focus Phase: %s" % str(matched_phase.get("label", "")))
			var syms: Array[String] = _to_str_array(matched_phase.get("symbols"))
			if not syms.is_empty():
				lines.append("Phase Functions: %s" % ", ".join(syms))
			var fn_entries: Array[Dictionary] = _to_dict_array(matched_phase.get("functions"))
			for fn_d: Dictionary in fn_entries:
				var sym: String = str(fn_d.get("symbol", "")).strip_edges()
				var fn_name: String = _loc_str(fn_d, "name", lang)
				var fn_desc: String = _loc_str(fn_d, "description", lang)
				if not fn_desc.is_empty():
					lines.append("- %s — %s: %s" % [sym, fn_name, fn_desc])
				else:
					lines.append("- %s — %s" % [sym, fn_name])
			return
	var en_arr: Array[String] = _to_str_array(fw.get("key_concepts"))
	var ru_arr: Array[String] = _to_str_array(fw.get("key_concepts_ru"))
	var matched_idx: int = _match_propp_index(en_arr, ru_arr, subtype)
	if matched_idx >= 0:
		var ru_val: String = ru_arr[matched_idx] if matched_idx < ru_arr.size() else ""
		var text: String = ru_val if (lang == "ru" and not ru_val.is_empty()) else en_arr[matched_idx]
		var fc_lbl: String = "Фокус концепции" if lang == "ru" else "Focus Concept"
		lines.append("%s: %s" % [fc_lbl, text])
		return
	for i: int in range(en_arr.size()):
		var ru_val: String = ru_arr[i] if i < ru_arr.size() else ""
		var text: String = ru_val if (lang == "ru" and not ru_val.is_empty()) else en_arr[i]
		lines.append("- %s" % text)


## Matches a Propp phase slug, display label, or EN/RU phase name against `propp_data`.
static func _match_propp_phase(
	propp_data: Dictionary,
	subtype: String,
	lang: String
) -> Dictionary:
	var target: String = _normalize_match_key(subtype)
	if target.is_empty():
		return {}
	var funcs: Array[Dictionary] = _to_dict_array(propp_data.get("functions"))
	if funcs.is_empty():
		return {}
	var modes_en: Array[Dictionary] = ProppParserCls.get_structural_modes(propp_data, "en")
	var modes_ru: Array[Dictionary] = ProppParserCls.get_structural_modes(propp_data, "ru")
	var phase_order: Array[String] = []
	var phase_groups: Dictionary = {}
	for fn_d: Dictionary in funcs:
		var phase_en: String = str(fn_d.get("phase", "")).strip_edges()
		if phase_en.is_empty():
			continue
		var phase_ru: String = str(fn_d.get("phase_ru", "")).strip_edges()
		if not phase_groups.has(phase_en):
			phase_order.append(phase_en)
			phase_groups[phase_en] = {
				"en": phase_en,
				"ru": phase_ru if not phase_ru.is_empty() else phase_en,
				"symbols": [],
				"functions": []
			}
		var grp: Dictionary = phase_groups[phase_en]
		var syms: Array = grp["symbols"]
		var sym: String = str(fn_d.get("symbol", "")).strip_edges()
		if not sym.is_empty() and not syms.has(sym):
			syms.append(sym)
		(grp["functions"] as Array).append(fn_d)
	for idx: int in range(phase_order.size()):
		var phase_en: String = phase_order[idx]
		var grp: Dictionary = phase_groups[phase_en]
		var slug: String = (
			str(modes_en[idx].get("id", "")) if idx < modes_en.size() else ""
		)
		var lbl_en: String = (
			str(modes_en[idx].get("label", "")) if idx < modes_en.size() else phase_en
		)
		var lbl_ru: String = (
			str(modes_ru[idx].get("label", "")) if idx < modes_ru.size() else str(grp["ru"])
		)
		var candidates: Array[String] = [
			_normalize_match_key(slug),
			_normalize_match_key(phase_en),
			_normalize_match_key(str(grp["ru"])),
			_normalize_match_key(lbl_en),
			_normalize_match_key(lbl_ru)
		]
		if candidates.has(target):
			return {
				"id": slug,
				"label": lbl_ru if lang == "ru" else lbl_en,
				"symbols": grp["symbols"],
				"functions": grp["functions"]
			}
	return {}


## Appends Save the Cat 15-beat arc, focused beat/rule when selected, and all 8 Snyder rules.
static func _append_save_the_cat_body(
	lines: Array[String],
	fw: Dictionary,
	subtype: String,
	lang: String
) -> void:
	var is_ru: bool = (lang == "ru")
	var beats: Array[Dictionary] = _to_dict_array(fw.get("beats"))
	var rules: Array[Dictionary] = _to_dict_array(fw.get("rules"))

	var matched_beat: Dictionary = _find_matching_entry(beats, subtype)
	var matched_rule: Dictionary = (
		{} if not matched_beat.is_empty() else _find_matching_entry(rules, subtype)
	)

	var arc_parts: Array[String] = []
	for b: Dictionary in beats:
		var step_num: int = int(b.get("step", 0))
		var pct: String = str(b.get("pct", "")).strip_edges()
		var b_title: String = _loc_str(b, "title", lang)
		if pct.is_empty():
			arc_parts.append("%d. %s" % [step_num, b_title])
		else:
			arc_parts.append("%d. %s (%s)" % [step_num, b_title, pct])
	if not arc_parts.is_empty():
		var beats_lbl: String = "15 битов" if is_ru else "15 Beats"
		lines.append("%s: %s" % [beats_lbl, " | ".join(arc_parts)])

	if not matched_beat.is_empty():
		var fb_lbl: String = "Фокусный бит" if is_ru else "Focus Beat"
		lines.append("%s: %s" % [fb_lbl, _format_entry_detail(matched_beat, lang)])
	elif not matched_rule.is_empty():
		var fr_lbl: String = "Фокусное правило" if is_ru else "Focus Rule"
		lines.append("%s: %s" % [fr_lbl, _format_entry_detail(matched_rule, lang)])

	if not rules.is_empty():
		var sr_hdr: String = (
			"Правила Снайдера (%d):" % rules.size() if is_ru
			else "Snyder Rules (%d):" % rules.size()
		)
		lines.append(sr_hdr)
		var gm_lbl: String = "В игре" if is_ru else "Game"
		for r: Dictionary in rules:
			var r_title: String = _loc_str(r, "title", lang)
			var r_sum: String = _loc_str(r, "summary", lang)
			var r_app: String = _loc_str(r, "game_application", lang)
			var rule_line: String = "- %s: %s" % [r_title, r_sum]
			if not r_app.is_empty():
				rule_line += " [%s: %s]" % [gm_lbl, r_app]
			lines.append(rule_line)


## Appends standard framework entries: focused detail when subtype matches, concise overview else.
static func _append_standard_body(
	lines: Array[String],
	fw: Dictionary,
	fw_id: String,
	subtype: String,
	lang: String
) -> void:
	var list_key: String = str(LIST_KEYS.get(fw_id, ""))
	var entries: Array[Dictionary] = _to_dict_array(fw.get(list_key))
	if entries.is_empty():
		return
	var is_ru: bool = (lang == "ru")

	if not subtype.is_empty():
		var fs_lbl: String = "Фокусный подтип" if is_ru else "Focus Subtype"
		var matched: Dictionary = _find_matching_entry(entries, subtype)
		if not matched.is_empty():
			lines.append("%s: %s" % [fs_lbl, _format_entry_detail(matched, lang)])
			return
		lines.append("%s: %s" % [fs_lbl, subtype])

	if fw_id == "polti":
		var titles: Array[String] = []
		for item: Dictionary in entries:
			titles.append("#%d %s" % [int(item.get("num", 0)), _loc_str(item, "title", lang)])
		var polti_hdr: String = (
			"36 драматических ситуаций (выбери один ключевой конфликт и роли): %s" if is_ru
			else "36 Dramatic Situations (pick one core conflict & roles): %s"
		)
		lines.append(polti_hdr % ", ".join(titles))
		return

	if fw_id == "campbell":
		var stage_parts: Array[String] = []
		for item: Dictionary in entries:
			var st_num: int = int(item.get("stage", 0))
			var ph: String = _loc_str(item, "phase", lang)
			var st_title: String = _loc_str(item, "title", lang)
			stage_parts.append("%d. %s [%s]" % [st_num, st_title, ph])
		var camp_hdr: String = "17 этапов мономифа: %s" if is_ru else "17 Monomyth Stages: %s"
		lines.append(camp_hdr % " -> ".join(stage_parts))
		return

	for item: Dictionary in entries:
		lines.append("- %s" % _format_entry_compact(item, lang))


## Formats full focused guidance for a single matched framework entry.
static func _format_entry_detail(d: Dictionary, lang: String) -> String:
	var is_ru: bool = (lang == "ru")
	var parts: Array[String] = [_format_entry_label(d, lang)]
	var meta_bits: Array[String] = []
	var phase: String = _loc_str(d, "phase", lang)
	if not phase.is_empty():
		meta_bits.append("%s: %s" % ["Фаза" if is_ru else "Phase", phase])
	var pct: String = str(d.get("pct", "")).strip_edges()
	if not pct.is_empty():
		meta_bits.append("%s: %s" % ["Тайминг" if is_ru else "Timing", pct])
	if d.has("rank"):
		var rank_lbl: String = "Ранг #%d" if is_ru else "Rank #%d"
		meta_bits.append(rank_lbl % int(d.get("rank", 0)))
	if not meta_bits.is_empty():
		parts[0] += " (%s)" % ", ".join(meta_bits)

	var summary: String = _loc_str(d, "summary", lang)
	if not summary.is_empty():
		parts.append(summary)
	var arc: String = _loc_str(d, "arc", lang)
	if not arc.is_empty():
		parts.append("%s: %s" % ["Арка" if is_ru else "Arc", arc])
	var dynamic_str: String = _loc_str(d, "dynamic", lang)
	if not dynamic_str.is_empty():
		parts.append("%s: %s" % ["Динамика" if is_ru else "Dynamic", dynamic_str])
	var roles: Array[String] = _loc_str_array(d, "roles", lang)
	if not roles.is_empty():
		parts.append("%s: %s" % ["Роли" if is_ru else "Roles", ", ".join(roles)])
	var curve_str: String = _format_curve(d.get("curve"))
	if not curve_str.is_empty():
		parts.append("%s: %s" % ["Эмоциональная кривая" if is_ru else "Emotional Curve", curve_str])
	var acts: Array[String] = _loc_str_array(d, "acts", lang)
	if not acts.is_empty():
		parts.append("%s: %s" % ["Акты" if is_ru else "Acts", " | ".join(acts)])
	var when_str: String = _loc_str(d, "when_to_use", lang)
	if not when_str.is_empty():
		parts.append("%s: %s" % ["Когда использовать" if is_ru else "When to use", when_str])
	var app_str: String = _loc_str(d, "game_application", lang)
	if not app_str.is_empty():
		parts.append("%s: %s" % ["Применение в игре" if is_ru else "Game Application", app_str])
	var ex_str: String = _loc_str(d, "game_example", lang)
	if not ex_str.is_empty():
		parts.append("%s: %s" % ["Игровой пример" if is_ru else "Game Example", ex_str])
	var examples: Array[String] = _loc_str_array(d, "examples", lang)
	if not examples.is_empty():
		parts.append("%s: %s" % ["Примеры" if is_ru else "Examples", ", ".join(examples)])
	var kgb_map: String = _loc_str(d, "kgb_beat_mapping", lang)
	if not kgb_map.is_empty():
		parts.append("%s: %s" % ["Привязка к битам КГБ" if is_ru else "KGB Beat Mapping", kgb_map])
	return " ".join(parts)


## Formats a concise one-line summary for an entry in `All / General` mode.
static func _format_entry_compact(d: Dictionary, lang: String) -> String:
	var is_ru: bool = (lang == "ru")
	var bits: Array[String] = [_format_entry_label(d, lang)]
	var core: String = _loc_str(d, "summary", lang)
	if core.is_empty():
		core = _loc_str(d, "arc", lang)
	if core.is_empty():
		core = _loc_str(d, "dynamic", lang)
	if not core.is_empty():
		bits.append(core)
	var curve_str: String = _format_curve(d.get("curve"))
	if not curve_str.is_empty():
		bits.append("%s: %s" % ["Кривая" if is_ru else "Curve", curve_str])
	var app_str: String = _loc_str(d, "game_application", lang)
	if app_str.is_empty():
		app_str = _loc_str(d, "game_example", lang)
	if not app_str.is_empty():
		bits.append("%s: %s" % ["В игре" if is_ru else "Game", app_str])
	var kgb_map: String = _loc_str(d, "kgb_beat_mapping", lang)
	if not kgb_map.is_empty():
		bits.append("%s: %s" % ["Биты КГБ" if is_ru else "KGB Map", kgb_map])
	return " — ".join(bits)


## Formats a localized entry heading matching `DataStore.get_framework_subtypes`.
static func _format_entry_label(d: Dictionary, lang: String) -> String:
	var title: String = _loc_str(d, "title", lang)
	if d.has("num"):
		return "#%d %s" % [int(d.get("num", 0)), title]
	if d.has("stage"):
		return "%s %d: %s" % ["Этап" if lang == "ru" else "Stage", int(d.get("stage", 0)), title]
	if d.has("step"):
		return "%s %d: %s" % ["Шаг" if lang == "ru" else "Step", int(d.get("step", 0)), title]
	return title


## Finds a matching entry in `entries` by canonical ID, raw title, or EN/RU display label.
static func _find_matching_entry(entries: Array[Dictionary], subtype: String) -> Dictionary:
	var target: String = _normalize_match_key(subtype)
	if target.is_empty():
		return {}
	for d: Dictionary in entries:
		var candidates: Array[String] = _entry_match_keys(d)
		for cand: String in candidates:
			if cand == target:
				return d
	return {}


## Collects normalized candidate keys for matching a framework entry.
static func _entry_match_keys(d: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	var item_id: String = str(d.get("id", "")).strip_edges()
	if not item_id.is_empty():
		keys.append(_normalize_match_key(item_id))
	var t_en: String = str(d.get("title", "")).strip_edges()
	var t_ru: String = str(d.get("title_ru", "")).strip_edges()
	if not t_en.is_empty():
		keys.append(_normalize_match_key(t_en))
	if not t_ru.is_empty():
		keys.append(_normalize_match_key(t_ru))
	keys.append(_normalize_match_key(_format_entry_label(d, "en")))
	keys.append(_normalize_match_key(_format_entry_label(d, "ru")))
	return keys


## Matches a Propp key concept string in English or Russian.
static func _match_propp_index(
	en_arr: Array[String],
	ru_arr: Array[String],
	subtype: String
) -> int:
	var target: String = _normalize_match_key(subtype)
	if target.is_empty():
		return -1
	for i: int in range(en_arr.size()):
		if _normalize_match_key(en_arr[i]) == target:
			return i
		if i < ru_arr.size() and _normalize_match_key(ru_arr[i]) == target:
			return i
	return -1


## Normalizes a subtype string for case-insensitive matching (including legacy `Стадия`).
static func _normalize_match_key(raw: String) -> String:
	return raw.strip_edges().to_lower().replace("стадия ", "этап ")


## Returns localized string field (`<key>_ru` in RU mode when non-empty, else `<key>`).
static func _loc_str(d: Dictionary, key: String, lang: String) -> String:
	if lang == "ru":
		var ru_val: String = str(d.get(key + "_ru", "")).strip_edges()
		if not ru_val.is_empty():
			return ru_val
	return str(d.get(key, "")).strip_edges()


## Returns localized string array field (`<key>_ru` in RU mode when non-empty, else `<key>`).
static func _loc_str_array(d: Dictionary, key: String, lang: String) -> Array[String]:
	if lang == "ru":
		var ru_arr: Array[String] = _to_str_array(d.get(key + "_ru"))
		if not ru_arr.is_empty():
			return ru_arr
	return _to_str_array(d.get(key))


## Formats a numeric Vonnegut curve array into a compact arrow sequence.
static func _format_curve(curve_var: Variant) -> String:
	if not (curve_var is Array):
		return ""
	var arr: Array = curve_var
	var pts: Array[String] = []
	for v: Variant in arr:
		pts.append("%.1f" % float(v))
	return " -> ".join(pts)


## Converts a Variant array to a typed array of non-empty trimmed strings.
static func _to_str_array(arr_var: Variant) -> Array[String]:
	var out: Array[String] = []
	if arr_var is Array:
		var arr: Array = arr_var
		for item: Variant in arr:
			var s: String = str(item).strip_edges()
			if not s.is_empty():
				out.append(s)
	return out


## Converts a Variant array to a typed array of dictionaries.
static func _to_dict_array(arr_var: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if arr_var is Array:
		var arr: Array = arr_var
		for item: Variant in arr:
			if item is Dictionary:
				out.append(item)
	return out


## Caps compiled text to `max_chars` cleanly without splitting mid-word when possible.
static func _cap_text(text: String, max_chars: int) -> String:
	if text.length() <= max_chars:
		return text
	var sliced: String = text.substr(0, max_chars - 3).strip_edges()
	var cut: int = sliced.rfind(" ")
	if cut > max_chars / 2:
		sliced = sliced.substr(0, cut)
	return sliced + "..."
