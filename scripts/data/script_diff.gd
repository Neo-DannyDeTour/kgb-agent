## Deterministic beat-level and line-level screenplay diff and selective snapshot restore helpers.
class_name ScriptDiff
extends RefCounted

## Preloaded schema helper for chapter lookup and composite beat script keys.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")

## Preloaded screenplay helper for ordered beat collection and headings.
const ScreenplayModelCls = preload("res://scripts/data/screenplay_model.gd")

## Preloaded localization table helper for EN/RU restore and chapter fallback labels.
const LocCls = preload("res://scripts/ui/loc.gd")

## Preloaded Beat Matrix slot helper for collision-safe beat restore and slot count sync.
const BeatMatrixOpsCls = preload("res://scripts/ui/beat_matrix_ops.gd")

## Preloaded Propp archetype binding and card framework metadata helper.
const ProppArchetypeLinksCls = preload("res://scripts/data/propp_archetype_links.gd")

## Maximum DP cell count for exact LCS before falling back to linear matching.
const MAX_LCS_CELLS: int = 250000

## BBCode color hex for added lines (Final Draft ScriptCompare blue).
const COLOR_ADD_HEX: String = "#60A5FA"

## BBCode color hex for deleted lines (Final Draft ScriptCompare red strikethrough).
const COLOR_DEL_HEX: String = "#F87171"

## BBCode color hex for muted headers and fold markers.
const COLOR_MUTED_HEX: String = "#9CA3AF"

## BBCode color hex for beat section headers.
const COLOR_HEADER_HEX: String = "#F59E0B"

## BBCode color hex for field subheaders inside section diffs.
const COLOR_SUBHEADER_HEX: String = "#38BDF8"

## Ordered Game Bible multiline prose keys compared via `diff_lines()`.
const BIBLE_PROSE_KEYS: Array[String] = [
	"characters", "world", "items", "enemies", "protagonist",
	"gameplay_mechanics", "tone_constraints"
]

## Ordered chapter multiline text keys compared via `diff_lines()`.
const CHAPTER_MULTILINE_KEYS: Array[String] = [
	"mission", "pitch_text", "prompt_text", "story_text", "continuity_summary"
]

## Ordered `one_page_gdd.meta` scalar keys compared via scalar field diffs.
const GDD_META_KEYS: Array[String] = [
	"game_name", "release_date", "genre", "art_style", "platform", "price_scope", "tagline"
]

## Ordered `one_page_gdd` multiline design section keys compared via `diff_lines()`.
const GDD_SECTION_KEYS: Array[String] = [
	"executive_pitch", "usps", "core_loop", "mechanics_tools",
	"locations_flow", "encounters_boss", "story_beats", "objectives_agency", "presentation_scope"
]

## Ordered `script.title_page` scalar keys compared via scalar field diffs.
const TITLE_PAGE_SCALAR_KEYS: Array[String] = [
	"title", "credit", "author", "screenplay_by", "story_by",
	"based_on", "draft_date", "source", "contact", "copyright"
]

## Ordered `script.title_page` multiline keys compared via `diff_lines()`.
const TITLE_PAGE_MULTILINE_KEYS: Array[String] = ["notes"]

## Localized EN/RU display labels for Bible, chapter, and beat structural fields.
const FIELD_LABELS: Dictionary = {
	"characters": ["Characters", "Персонажи"],
	"world": ["World", "Мир"],
	"items": ["Items & Relics", "Предметы и артефакты"],
	"enemies": ["Enemies", "Враги"],
	"protagonist": ["Protagonist", "Протагонист"],
	"gameplay_mechanics": ["Gameplay Mechanics", "Геймплейные механики"],
	"tone_constraints": ["Tone & Scope", "Тон и рамки"],
	"strict_user_lore": ["Strict User Lore", "Строгий лор пользователя"],
	"entities": ["Entities", "Сущности"],
	"propp_archetypes.hero": ["Propp: Hero", "Пропп: Герой"],
	"propp_archetypes.villain": ["Propp: Villain", "Пропп: Вредитель"],
	"propp_archetypes.donor": ["Propp: Donor", "Пропп: Даритель"],
	"propp_archetypes.helper": ["Propp: Helper", "Пропп: Помощник"],
	"propp_archetypes.princess": ["Propp: Princess & Father", "Пропп: Царевна и её отец"],
	"propp_archetypes.dispatcher": ["Propp: Dispatcher", "Пропп: Отправитель"],
	"propp_archetypes.false_hero": ["Propp: False Hero", "Пропп: Ложный герой"],
	"mission": ["Chapter Mission", "Миссия главы"],
	"pitch_text": ["Chapter Pitch", "Питч главы"],
	"prompt_text": ["AI Prompt", "Промпт ИИ"],
	"story_text": ["AI Story Treatment", "Сюжетная разработка ИИ"],
	"continuity_summary": ["Continuity Summary", "Сводка преемственности"],
	"matrix.deck_source": ["Beat Deck Source", "Колода битов"],
	"framework_id": ["Macro Framework", "Макроструктура"],
	"subtype": ["Framework Subtype", "Подтип структуры"],
	"craft_lens_id": ["Craft Lens", "Линза мастерства"],
	"propp": ["Propp Formula", "Формула Проппа"],
	"include_beat_examples": ["Include Beat Examples", "Примеры битов"],
	"backtracking_mods": ["Backtracking Modifiers", "Модификаторы бэктрекинга"],
	"beat_bank": ["Saved Beats Bank", "Банк сохранённых битов"],
	"synopsis": ["Synopsis", "Синопсис"],
	"beat_ids": ["Beat IDs", "Биты КГБ"],
	"tags": ["Tags", "Теги"],
	"links": ["Links", "Связи"],
	"entity_tags": ["Entity Tags", "Теги сущностей"],
	"framework_meta": ["Framework Badge", "Структурная метка"],
	"coord": ["Matrix Slot", "Ячейка матрицы"],
	"color_tag": ["Color Tag", "Цветовой тег"],
	"locked": ["Locked SEQ", "Закреплён SEQ"],
	"premise": ["Project Premise", "Завязка проекта"],
	"gdd.orientation": ["GDD Orientation", "Ориентация GDD"],
	"gdd.meta.game_name": ["GDD Game Name", "GDD: Название игры"],
	"gdd.meta.release_date": ["GDD Release Date", "GDD: Дата релиза"],
	"gdd.meta.genre": ["GDD Genre", "GDD: Жанр"],
	"gdd.meta.art_style": ["GDD Art Style", "GDD: Арт-стиль"],
	"gdd.meta.platform": ["GDD Platform", "GDD: Платформа"],
	"gdd.meta.price_scope": ["GDD Price / Scope", "GDD: Цена и масштаб"],
	"gdd.meta.tagline": ["GDD Tagline", "GDD: Слоган"],
	"gdd.executive_pitch": ["Executive Pitch", "Краткий питч"],
	"gdd.usps": ["Unique Selling Points", "Ключевые особенности (USP)"],
	"gdd.core_loop": ["Core Loop", "Базовый игровой цикл"],
	"gdd.mechanics_tools": ["Mechanics & Tools", "Механики и инструменты"],
	"gdd.locations_flow": ["Locations & Flow", "Локации и прогрессия"],
	"gdd.encounters_boss": ["Encounters & Bosses", "Стычки и боссы"],
	"gdd.story_beats": ["Story Beats", "Сюжетные биты"],
	"gdd.objectives_agency": ["Objectives & Agency", "Цели и свобода игрока"],
	"gdd.presentation_scope": ["Presentation & Scope", "Подача и объём"],
	"gdd.reference_art": ["Reference Art", "Референс-арт"],
	"title": ["Title", "Название"],
	"credit": ["Credit", "Титр"],
	"author": ["Author", "Автор"],
	"screenplay_by": ["Screenplay By", "Сценарий"],
	"story_by": ["Story By", "Сюжет"],
	"based_on": ["Based On", "По мотивам"],
	"draft_date": ["Draft Date", "Дата черновика"],
	"source": ["Source", "Первоисточник"],
	"contact": ["Contact", "Контакты"],
	"copyright": ["Copyright", "Копирайт"],
	"notes": ["Notes", "Заметки"]
}


## Escapes `[` characters so user screenplay text cannot inject raw BBCode tags.
static func escape_bbcode(text: String) -> String:
	return text.replace("[", "[lb]")


## Computes a deterministic line-level diff between `old_text` and `new_text`.
static func diff_lines(old_text: String, new_text: String) -> Array[Dictionary]:
	var old_lines: Array[String] = _split_lines(old_text)
	var new_lines: Array[String] = _split_lines(new_text)
	var prefix_len: int = 0
	var max_prefix: int = mini(old_lines.size(), new_lines.size())
	while prefix_len < max_prefix and old_lines[prefix_len] == new_lines[prefix_len]:
		prefix_len += 1

	var old_end: int = old_lines.size()
	var new_end: int = new_lines.size()
	while old_end > prefix_len and new_end > prefix_len \
			and old_lines[old_end - 1] == new_lines[new_end - 1]:
		old_end -= 1
		new_end -= 1

	var ops: Array[Dictionary] = []
	for i: int in range(prefix_len):
		ops.append({"type": "equal", "text": old_lines[i], "old_line": i + 1, "new_line": i + 1})

	var mid_old: Array[String] = old_lines.slice(prefix_len, old_end)
	var mid_new: Array[String] = new_lines.slice(prefix_len, new_end)
	if not mid_old.is_empty() or not mid_new.is_empty():
		var mid_ops: Array[Dictionary] = (
			_diff_lines_lcs(mid_old, mid_new, prefix_len, prefix_len)
			if mid_old.size() * mid_new.size() <= MAX_LCS_CELLS
			else _diff_lines_linear(mid_old, mid_new, prefix_len, prefix_len)
		)
		ops.append_array(mid_ops)

	var tail_count: int = old_lines.size() - old_end
	for t: int in range(tail_count):
		var oi: int = old_end + t
		var ni: int = new_end + t
		ops.append({"type": "equal", "text": old_lines[oi], "old_line": oi + 1, "new_line": ni + 1})
	return ops


## Compares two project snapshots across premise, Bible, GDD, title page, chapters, and beats.
static func diff_projects(base_project: Dictionary, target_project: Dictionary) -> Dictionary:
	var chapters_seen: Dictionary = {}
	var chapters_affected: Array[String] = []
	var total_added: int = 0
	var total_removed: int = 0

	var premise_diff: Dictionary = _diff_premise(base_project, target_project)
	var has_premise_changes: bool = not premise_diff.is_empty()
	if has_premise_changes:
		total_added += int(premise_diff.get("added_count", 0))
		total_removed += int(premise_diff.get("removed_count", 0))

	var bible_diff: Dictionary = _diff_bible(base_project, target_project)
	var has_bible_changes: bool = not bible_diff.is_empty()
	if has_bible_changes:
		total_added += int(bible_diff.get("added_count", 0))
		total_removed += int(bible_diff.get("removed_count", 0))

	var gdd_diff: Dictionary = _diff_one_page_gdd(base_project, target_project)
	var has_gdd_changes: bool = not gdd_diff.is_empty()
	if has_gdd_changes:
		total_added += int(gdd_diff.get("added_count", 0))
		total_removed += int(gdd_diff.get("removed_count", 0))

	var title_page_diff: Dictionary = _diff_title_page(base_project, target_project)
	var has_title_page_changes: bool = not title_page_diff.is_empty()
	if has_title_page_changes:
		total_added += int(title_page_diff.get("added_count", 0))
		total_removed += int(title_page_diff.get("removed_count", 0))

	var changed_chapters: Array[Dictionary] = _diff_chapters(
		base_project, target_project, chapters_seen, chapters_affected
	)
	for ch_diff: Dictionary in changed_chapters:
		total_added += int(ch_diff.get("added_count", 0))
		total_removed += int(ch_diff.get("removed_count", 0))

	var changed_beats: Array[Dictionary] = _diff_beats(
		base_project, target_project, chapters_seen, chapters_affected
	)
	for b_diff: Dictionary in changed_beats:
		total_added += int(b_diff.get("added_count", 0))
		total_removed += int(b_diff.get("removed_count", 0))

	var total_changes: int = (
		(1 if has_premise_changes else 0)
		+ (1 if has_bible_changes else 0)
		+ (1 if has_gdd_changes else 0)
		+ (1 if has_title_page_changes else 0)
		+ changed_chapters.size()
		+ changed_beats.size()
	)
	return {
		"premise_diff": premise_diff,
		"has_premise_changes": has_premise_changes,
		"bible_diff": bible_diff,
		"has_bible_changes": has_bible_changes,
		"gdd_diff": gdd_diff,
		"has_gdd_changes": has_gdd_changes,
		"title_page_diff": title_page_diff,
		"has_title_page_changes": has_title_page_changes,
		"changed_chapters": changed_chapters,
		"changed_chapter_count": changed_chapters.size(),
		"changed_beats": changed_beats,
		"changed_beat_count": changed_beats.size(),
		"total_change_count": total_changes,
		"added_lines": total_added,
		"removed_lines": total_removed,
		"chapters_affected": chapters_affected
	}


## Formats line diff ops into safe BBCode (blue additions, red strikethrough deletions).
static func format_line_diff_bbcode(
	line_ops: Array[Dictionary],
	context_lines: int = 3,
	lang: String = "en"
) -> String:
	if line_ops.is_empty():
		var empty_lbl: String = "(пусто)" if lang == "ru" else "(empty)"
		return "[i][color=%s]%s[/color][/i]" % [COLOR_MUTED_HEX, empty_lbl]
	var visible_flags: Array[bool] = _compute_visible_lines(line_ops, context_lines)
	var out: Array[String] = []
	var hidden_run: int = 0
	for i: int in range(line_ops.size()):
		if not visible_flags[i]:
			hidden_run += 1
			continue
		if hidden_run > 0:
			out.append("[color=%s]... (%d) ...[/color]" % [COLOR_MUTED_HEX, hidden_run])
			hidden_run = 0
		var op: Dictionary = line_ops[i]
		var op_type: String = str(op.get("type", "equal"))
		var safe_txt: String = escape_bbcode(str(op.get("text", "")))
		if op_type == "add":
			out.append("[color=%s]+ %s[/color]" % [COLOR_ADD_HEX, safe_txt])
		elif op_type == "del":
			out.append("[color=%s][s]- %s[/s][/color]" % [COLOR_DEL_HEX, safe_txt])
		else:
			out.append("  %s" % safe_txt)
	if hidden_run > 0:
		out.append("[color=%s]... (%d) ...[/color]" % [COLOR_MUTED_HEX, hidden_run])
	return "\n".join(out)


## Formats one changed beat diff entry into safe BBCode with heading, metadata, and line diff.
static func format_beat_diff_bbcode(beat_diff: Dictionary, lang: String = "en") -> String:
	var ch_num: int = int(beat_diff.get("chapter_num", 1))
	var seq: String = str(beat_diff.get("seq_code", ""))
	var title: String = str(beat_diff.get("custom_title", ""))
	var bids: Array[int] = _to_int_array(beat_diff.get("beat_ids"))
	var heading: String = ScreenplayModelCls.format_beat_heading(seq, title, bids, lang)
	var status: String = str(beat_diff.get("status", "modified")).to_upper()
	var add_c: int = int(beat_diff.get("added_count", 0))
	var del_c: int = int(beat_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s][Ch %d] %s[/color][/b]  [color=%s][%s] +%d / -%d[/color]" % [
			COLOR_HEADER_HEX, ch_num, escape_bbcode(heading),
			COLOR_MUTED_HEX, escape_bbcode(status), add_c, del_c
		]
	]
	var has_meta: bool = false
	var b_seq: String = str(beat_diff.get("base_seq", ""))
	var t_seq: String = str(beat_diff.get("target_seq", ""))
	if b_seq != t_seq and status == "MODIFIED":
		lines.append(_format_scalar_transition("SEQ", b_seq, t_seq, lang))
		has_meta = true
	var b_title: String = str(beat_diff.get("base_title", ""))
	var t_title: String = str(beat_diff.get("target_title", ""))
	if b_title != t_title and status == "MODIFIED":
		lines.append(_format_scalar_transition(
			_get_field_label("title", lang), b_title, t_title, lang
		))
		has_meta = true
	for struct_field: Dictionary in _to_dict_array(beat_diff.get("structural_fields")):
		_append_field_diff_bbcode(lines, struct_field, lang)
		has_meta = true
	var b_text: String = str(beat_diff.get("base_text", ""))
	var t_text: String = str(beat_diff.get("target_text", ""))
	var ops: Array[Dictionary] = _to_dict_array(beat_diff.get("line_ops"))
	if status != "MODIFIED" or b_text != t_text or not has_meta:
		lines.append(format_line_diff_bbcode(ops, 3, lang))
	return "\n".join(lines)


## Formats a Game Bible diff dictionary into safe BBCode.
static func format_bible_diff_bbcode(bible_diff: Dictionary, lang: String = "en") -> String:
	var heading: String = "Библия игры" if lang == "ru" else "Game Bible"
	var add_c: int = int(bible_diff.get("added_count", 0))
	var del_c: int = int(bible_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s]%s[/color][/b]  [color=%s]+%d / -%d[/color]" % [
			COLOR_HEADER_HEX, escape_bbcode(heading), COLOR_MUTED_HEX, add_c, del_c
		]
	]
	for field_diff: Dictionary in _to_dict_array(bible_diff.get("fields")):
		_append_field_diff_bbcode(lines, field_diff, lang)
	return "\n".join(lines)


## Formats a chapter treatment and structural metadata diff dictionary into safe BBCode.
static func format_chapter_diff_bbcode(chapter_diff: Dictionary, lang: String = "en") -> String:
	var ch_num: int = int(chapter_diff.get("chapter_num", 1))
	var ch_title: String = _resolve_chapter_title(
		str(chapter_diff.get("chapter_title", "")), ch_num, lang
	)
	var status: String = str(chapter_diff.get("status", "modified")).to_upper()
	var add_c: int = int(chapter_diff.get("added_count", 0))
	var del_c: int = int(chapter_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s][Ch %d] %s[/color][/b]  [color=%s][%s] +%d / -%d[/color]" % [
			COLOR_HEADER_HEX, ch_num, escape_bbcode(ch_title),
			COLOR_MUTED_HEX, escape_bbcode(status), add_c, del_c
		]
	]
	for field_diff: Dictionary in _to_dict_array(chapter_diff.get("fields")):
		_append_field_diff_bbcode(lines, field_diff, lang)
	return "\n".join(lines)


## Formats a screenplay Title Page diff dictionary into safe BBCode.
static func format_title_page_diff_bbcode(
	title_page_diff: Dictionary, lang: String = "en"
) -> String:
	var heading: String = "Титульный лист" if lang == "ru" else "Title Page"
	var add_c: int = int(title_page_diff.get("added_count", 0))
	var del_c: int = int(title_page_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s]%s[/color][/b]  [color=%s]+%d / -%d[/color]" % [
			COLOR_HEADER_HEX, escape_bbcode(heading), COLOR_MUTED_HEX, add_c, del_c
		]
	]
	for field_diff: Dictionary in _to_dict_array(title_page_diff.get("fields")):
		_append_field_diff_bbcode(lines, field_diff, lang)
	return "\n".join(lines)


## Formats a project Premise diff dictionary into safe BBCode.
static func format_premise_diff_bbcode(premise_diff: Dictionary, lang: String = "en") -> String:
	var heading: String = "Завязка проекта" if lang == "ru" else "Project Premise"
	var add_c: int = int(premise_diff.get("added_count", 0))
	var del_c: int = int(premise_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s]%s[/color][/b]  [color=%s]+%d / -%d[/color]" % [
			COLOR_HEADER_HEX, escape_bbcode(heading), COLOR_MUTED_HEX, add_c, del_c
		]
	]
	for field_diff: Dictionary in _to_dict_array(premise_diff.get("fields")):
		_append_field_diff_bbcode(lines, field_diff, lang)
	return "\n".join(lines)


## Formats a One-Page GDD diff dictionary into safe BBCode.
static func format_gdd_diff_bbcode(gdd_diff: Dictionary, lang: String = "en") -> String:
	var heading: String = "Одностраничный GDD" if lang == "ru" else "One-Page GDD"
	var add_c: int = int(gdd_diff.get("added_count", 0))
	var del_c: int = int(gdd_diff.get("removed_count", 0))
	var lines: Array[String] = [
		"[b][color=%s]%s[/color][/b]  [color=%s]+%d / -%d[/color]" % [
			COLOR_HEADER_HEX, escape_bbcode(heading), COLOR_MUTED_HEX, add_c, del_c
		]
	]
	for field_diff: Dictionary in _to_dict_array(gdd_diff.get("fields")):
		_append_field_diff_bbcode(lines, field_diff, lang)
	return "\n".join(lines)


## Formats a full project diff dictionary into BBCode across premise, Bible, GDD, title page,
## chapters, and beats.
static func format_project_diff_bbcode(diff_result: Dictionary, lang: String = "en") -> String:
	var sections: Array[String] = []
	var prem_var: Variant = diff_result.get("premise_diff")
	if prem_var is Dictionary and not (prem_var as Dictionary).is_empty():
		sections.append(format_premise_diff_bbcode(prem_var, lang))
	var bible_var: Variant = diff_result.get("bible_diff")
	if bible_var is Dictionary and not (bible_var as Dictionary).is_empty():
		sections.append(format_bible_diff_bbcode(bible_var, lang))
	var gdd_var: Variant = diff_result.get("gdd_diff")
	if gdd_var is Dictionary and not (gdd_var as Dictionary).is_empty():
		sections.append(format_gdd_diff_bbcode(gdd_var, lang))
	var tp_var: Variant = diff_result.get("title_page_diff")
	if tp_var is Dictionary and not (tp_var as Dictionary).is_empty():
		sections.append(format_title_page_diff_bbcode(tp_var, lang))
	for ch_diff: Dictionary in _to_dict_array(diff_result.get("changed_chapters")):
		sections.append(format_chapter_diff_bbcode(ch_diff, lang))
	for beat_diff: Dictionary in _to_dict_array(diff_result.get("changed_beats")):
		sections.append(format_beat_diff_bbcode(beat_diff, lang))
	if sections.is_empty():
		var msg: String = (
			"Изменений между этими снимками нет."
			if lang == "ru" else "No changes between these snapshots."
		)
		return "[i][color=%s]%s[/color][/i]" % [COLOR_MUTED_HEX, msg]
	return "\n\n".join(sections)


## Selectively restores one beat's full cell metadata, synopsis, and script independently from `source_snap`.
static func apply_beat_restore(
	active_proj: Dictionary,
	source_snap: Dictionary,
	chapter_id: String,
	beat_uid: String
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	if chapter_id.is_empty() or beat_uid.is_empty():
		return out
	var skey: String = ProjectSchemaCls.make_script_key(chapter_id, beat_uid)
	var src_scripts: Dictionary = _get_beat_scripts(source_snap)
	var src_cell_info: Dictionary = _find_cell_by_uid(source_snap, chapter_id, beat_uid)
	var has_src_cell: bool = not src_cell_info.is_empty()
	var src_synopsis: String = ""
	var has_src_script: bool = src_scripts.has(skey)
	var src_script_text: String = _get_script_raw(src_scripts, skey)
	if has_src_cell:
		var sc_dict: Dictionary = src_cell_info["cell"]
		src_synopsis = _get_cell_synopsis(sc_dict)
		var no_script: bool = not has_src_script or src_script_text.strip_edges().is_empty()
		if no_script and not sc_dict.has("synopsis"):
			var legacy_notes: String = str(sc_dict.get("notes", ""))
			if not legacy_notes.strip_edges().is_empty():
				src_script_text = legacy_notes
				has_src_script = true

	var out_scripts: Dictionary = _ensure_beat_scripts(out)
	var dst_cell_info: Dictionary = _find_cell_by_uid(out, chapter_id, beat_uid)
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(out, chapter_id)
	var chapters_var: Variant = out.get("chapters")
	var has_dst_ch: bool = (
		ch_idx >= 0 and chapters_var is Array and (chapters_var as Array)[ch_idx] is Dictionary
	)
	if not dst_cell_info.is_empty():
		var dst_coord: String = str(dst_cell_info.get("coord", ""))
		if not has_src_cell:
			if has_dst_ch and not dst_coord.is_empty():
				var ch_cells: Dictionary = _ensure_chapter_cells((chapters_var as Array)[ch_idx])
				ch_cells.erase(dst_coord)
			out_scripts.erase(skey)
		else:
			var sc_dict: Dictionary = src_cell_info["cell"]
			var dst_cell: Dictionary = dst_cell_info["cell"]
			var restored_cell: Dictionary = sc_dict.duplicate(true)
			restored_cell["synopsis"] = src_synopsis
			if sc_dict.has("synopsis"):
				restored_cell["notes"] = dst_cell.get("notes", "")
			if has_dst_ch and not dst_coord.is_empty():
				var ch_cells: Dictionary = _ensure_chapter_cells((chapters_var as Array)[ch_idx])
				ch_cells[dst_coord] = restored_cell
			if has_src_script:
				out_scripts[skey] = src_script_text
			else:
				out_scripts.erase(skey)
	elif has_src_cell and has_dst_ch:
		var dst_ch: Dictionary = (chapters_var as Array)[ch_idx]
		var ch_cells: Dictionary = _ensure_chapter_cells(dst_ch)
		var mat: Dictionary = dst_ch["matrix"]
		var counts: Array[int] = BeatMatrixOpsCls.ensure_act_slot_counts(mat)
		var coord: String = str(src_cell_info.get("coord", ""))
		var pos: Vector3i = ScreenplayModelCls.parse_coord(coord)
		var in_bounds: bool = (
			not coord.is_empty() and pos.x >= 0 and pos.x < counts.size()
			and pos.y >= 0 and pos.z >= 0
		)
		var target_coord: String = coord
		if not in_bounds or _is_coord_occupied(ch_cells, coord):
			target_coord = _find_or_add_free_slot(mat, ch_cells, pos.x)
		if not target_coord.is_empty():
			var restored_cell: Dictionary = (src_cell_info["cell"] as Dictionary).duplicate(true)
			restored_cell["synopsis"] = src_synopsis
			ch_cells[target_coord] = restored_cell
			BeatMatrixOpsCls.ensure_act_slot_counts(mat)
			if has_src_script:
				out_scripts[skey] = src_script_text
			else:
				out_scripts.erase(skey)
	else:
		out_scripts.erase(skey)
	return out


## Restores one chapter's beats and scripts from `source_snap` preserving Bible and RefBoard.
static func apply_chapter_restore(
	active_proj: Dictionary,
	source_snap: Dictionary,
	chapter_id: String
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	var src_idx: int = ProjectSchemaCls.find_chapter_index(source_snap, chapter_id)
	var src_chapters_var: Variant = source_snap.get("chapters")
	if src_idx < 0 or not (src_chapters_var is Array):
		return out
	var src_chapters: Array = src_chapters_var
	var src_ch_var: Variant = src_chapters[src_idx]
	if not (src_ch_var is Dictionary):
		return out
	var src_ch_copy: Dictionary = (src_ch_var as Dictionary).duplicate(true)

	var out_chapters_var: Variant = out.get("chapters")
	if not (out_chapters_var is Array):
		out["chapters"] = []
	var out_chapters: Array = out["chapters"]
	var dst_idx: int = ProjectSchemaCls.find_chapter_index(out, chapter_id)
	if dst_idx >= 0 and out_chapters[dst_idx] is Dictionary:
		var dst_ch: Dictionary = out_chapters[dst_idx]
		if dst_ch.has("ref_board"):
			src_ch_copy["ref_board"] = (dst_ch["ref_board"] as Dictionary).duplicate(true)
		out_chapters[dst_idx] = src_ch_copy
	else:
		out_chapters.append(src_ch_copy)

	var out_scripts: Dictionary = _ensure_beat_scripts(out)
	var prefix: String = chapter_id + "::"
	var to_remove: Array[String] = []
	for k_var: Variant in out_scripts.keys():
		var k_str: String = str(k_var)
		if k_str.begins_with(prefix):
			to_remove.append(k_str)
	for rm_k: String in to_remove:
		out_scripts.erase(rm_k)

	var src_scripts: Dictionary = _get_beat_scripts(source_snap)
	for k_var: Variant in src_scripts.keys():
		var k_str: String = str(k_var)
		if k_str.begins_with(prefix):
			out_scripts[k_str] = src_scripts[k_var]
	return out


## Selectively restores the screenplay section (`script`) from `source_snap` without editing cells.
static func apply_screenplay_restore(
	active_proj: Dictionary,
	source_snap: Dictionary
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	var src_scr_var: Variant = source_snap.get("script")
	var src_scr: Dictionary = (
		(src_scr_var as Dictionary).duplicate(true)
		if src_scr_var is Dictionary
		else ProjectSchemaCls.make_default_script(str(out.get("title", "")))
	)
	out["script"] = src_scr
	var out_scripts: Dictionary = _ensure_beat_scripts(out)
	var out_chapters_var: Variant = out.get("chapters")
	if not (out_chapters_var is Array):
		return out
	var out_chapters: Array = out_chapters_var
	for ch_var: Variant in out_chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var cells: Dictionary = _get_chapter_cells(ch)
		for coord_var: Variant in cells.keys():
			var c_var: Variant = cells.get(coord_var)
			if not (c_var is Dictionary):
				continue
			var cell: Dictionary = c_var
			var uid: String = str(cell.get("beat_uid", "")).strip_edges()
			if uid.is_empty():
				continue
			var skey: String = ProjectSchemaCls.make_script_key(ch_id, uid)
			var restored_text: String = _get_script_raw(out_scripts, skey)
			if not out_scripts.has(skey) or restored_text.strip_edges().is_empty():
				var src_info: Dictionary = _find_cell_by_uid(source_snap, ch_id, uid)
				if not src_info.is_empty():
					var src_cell: Dictionary = src_info["cell"]
					if not src_cell.has("synopsis"):
						var legacy_notes: String = str(src_cell.get("notes", ""))
						if not legacy_notes.strip_edges().is_empty():
							out_scripts[skey] = legacy_notes
	return out


## Selectively restores only `project["bible"]` from `source_snap` (deep-copied and normalized).
static func apply_bible_restore(
	active_proj: Dictionary,
	source_snap: Dictionary
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	var src_bible_var: Variant = source_snap.get("bible")
	var src_bible: Variant = (
		(src_bible_var as Dictionary).duplicate(true) if src_bible_var is Dictionary else null
	)
	out["bible"] = ProjectSchemaCls.normalize_bible(src_bible, out)
	return out


## Selectively restores only `project["one_page_gdd"]` from `source_snap` (deep-copied/normalized).
static func apply_gdd_restore(
	active_proj: Dictionary,
	source_snap: Dictionary
) -> Dictionary:
	var out: Dictionary = active_proj.duplicate(true)
	var src_gdd_var: Variant = source_snap.get("one_page_gdd")
	var src_gdd: Variant = (
		(src_gdd_var as Dictionary).duplicate(true) if src_gdd_var is Dictionary else null
	)
	out["one_page_gdd"] = ProjectSchemaCls.normalize_one_page_gdd(
		src_gdd, str(out.get("title", ""))
	)
	return out


## Dispatches selective or full snapshot restore and returns `{project, label}` or `{}`.
static func build_restore_result(
	active_proj: Dictionary,
	source_snap: Dictionary,
	snapshot_index: int,
	mode: String,
	chapter_id: String = "",
	beat_uid: String = "",
	lang: String = "en"
) -> Dictionary:
	if source_snap.is_empty():
		return {}
	if mode == "full":
		return {
			"project": source_snap.duplicate(true),
			"label": LocCls.t("history_restore_full_label_fmt", lang) % (snapshot_index + 1)
		}
	if active_proj.is_empty():
		return {}
	if mode == "beat":
		return {
			"project": apply_beat_restore(active_proj, source_snap, chapter_id, beat_uid),
			"label": LocCls.t("history_restore_beat_label_fmt", lang) % [
				beat_uid, snapshot_index + 1
			]
		}
	if mode == "chapter":
		return {
			"project": apply_chapter_restore(active_proj, source_snap, chapter_id),
			"label": LocCls.t("history_restore_chapter_label_fmt", lang) % [
				chapter_id, snapshot_index + 1
			]
		}
	if mode == "bible":
		return {
			"project": apply_bible_restore(active_proj, source_snap),
			"label": LocCls.t("history_restore_bible_label_fmt", lang) % (snapshot_index + 1)
		}
	if mode == "gdd":
		return {
			"project": apply_gdd_restore(active_proj, source_snap),
			"label": LocCls.t("history_restore_gdd_label_fmt", lang) % (snapshot_index + 1)
		}
	return {
		"project": apply_screenplay_restore(active_proj, source_snap),
		"label": LocCls.t("history_restore_script_label_fmt", lang) % (snapshot_index + 1)
	}


## Splits normalized text into an array of lines (empty string yields empty array).
static func _split_lines(text: String) -> Array[String]:
	if text.is_empty():
		return []
	var raw: PackedStringArray = text.replace("\r\n", "\n").split("\n")
	var out: Array[String] = []
	for line: String in raw:
		out.append(line)
	return out


## Exact deterministic LCS diff for trimmed middle line slices.
static func _diff_lines_lcs(
	old_lines: Array[String],
	new_lines: Array[String],
	old_offset: int,
	new_offset: int
) -> Array[Dictionary]:
	var n: int = old_lines.size()
	var m: int = new_lines.size()
	var stride: int = m + 1
	var dp: PackedInt32Array = PackedInt32Array()
	dp.resize((n + 1) * stride)
	for i: int in range(n - 1, -1, -1):
		for j: int in range(m - 1, -1, -1):
			if old_lines[i] == new_lines[j]:
				dp[i * stride + j] = dp[(i + 1) * stride + (j + 1)] + 1
			else:
				dp[i * stride + j] = maxi(dp[(i + 1) * stride + j], dp[i * stride + (j + 1)])

	var ops: Array[Dictionary] = []
	var i: int = 0
	var j: int = 0
	while i < n and j < m:
		if old_lines[i] == new_lines[j]:
			ops.append({
				"type": "equal", "text": old_lines[i],
				"old_line": old_offset + i + 1, "new_line": new_offset + j + 1
			})
			i += 1
			j += 1
		elif dp[(i + 1) * stride + j] >= dp[i * stride + (j + 1)]:
			ops.append({
				"type": "del", "text": old_lines[i],
				"old_line": old_offset + i + 1, "new_line": -1
			})
			i += 1
		else:
			ops.append({
				"type": "add", "text": new_lines[j],
				"old_line": -1, "new_line": new_offset + j + 1
			})
			j += 1
	while i < n:
		ops.append({
			"type": "del", "text": old_lines[i],
			"old_line": old_offset + i + 1, "new_line": -1
		})
		i += 1
	while j < m:
		ops.append({
			"type": "add", "text": new_lines[j],
			"old_line": -1, "new_line": new_offset + j + 1
		})
		j += 1
	return ops


## Fallback deterministic linear diff for very large line slices exceeding MAX_LCS_CELLS.
static func _diff_lines_linear(
	old_lines: Array[String],
	new_lines: Array[String],
	old_offset: int,
	new_offset: int
) -> Array[Dictionary]:
	var ops: Array[Dictionary] = []
	for i: int in range(old_lines.size()):
		ops.append({
			"type": "del", "text": old_lines[i],
			"old_line": old_offset + i + 1, "new_line": -1
		})
	for j: int in range(new_lines.size()):
		ops.append({
			"type": "add", "text": new_lines[j],
			"old_line": -1, "new_line": new_offset + j + 1
		})
	return ops


## Computes boolean visibility flags around changed lines with `context_lines` padding.
static func _compute_visible_lines(
	line_ops: Array[Dictionary],
	context_lines: int
) -> Array[bool]:
	var count: int = line_ops.size()
	var flags: Array[bool] = []
	flags.resize(count)
	if context_lines < 0:
		for i: int in range(count):
			flags[i] = true
		return flags
	var has_change: bool = false
	for i: int in range(count):
		if str(line_ops[i].get("type", "equal")) != "equal":
			has_change = true
			var lo: int = maxi(0, i - context_lines)
			var hi: int = mini(count - 1, i + context_lines)
			for k: int in range(lo, hi + 1):
				flags[k] = true
	if not has_change:
		for i: int in range(mini(count, maxi(1, context_lines * 2))):
			flags[i] = true
	return flags


## Builds an ordered key -> beat entry map for a project snapshot.
static func _collect_beat_map(project: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if project.is_empty():
		return out
	var beat_scripts: Dictionary = _get_beat_scripts(project)
	var beats: Array[Dictionary] = ScreenplayModelCls.collect_project_beats(project, "")
	var order_idx: int = 0
	for beat: Dictionary in beats:
		var ch_id: String = str(beat.get("chapter_id", ""))
		var uid: String = str(beat.get("beat_uid", "")).strip_edges()
		var coord: String = str(beat.get("coord", ""))
		var key_id: String = uid if not uid.is_empty() else coord
		var key: String = ProjectSchemaCls.make_script_key(ch_id, key_id)
		var body: String = _get_script_raw(beat_scripts, key)
		if body.strip_edges().is_empty():
			body = str(beat.get("notes", ""))
		var entry: Dictionary = beat.duplicate(true)
		entry["key"] = key
		entry["text"] = body
		entry["order"] = order_idx
		out[key] = entry
		order_idx += 1
	return out


## Merges beat keys from target and base maps in deterministic reading order.
static func _merge_ordered_keys(base_map: Dictionary, target_map: Dictionary) -> Array[String]:
	var keys: Array[String] = []
	var seen: Dictionary = {}
	for k_var: Variant in target_map.keys():
		var k: String = str(k_var)
		seen[k] = true
		keys.append(k)
	for k_var: Variant in base_map.keys():
		var k: String = str(k_var)
		if not seen.has(k):
			seen[k] = true
			keys.append(k)
	keys.sort_custom(func(a: String, b: String) -> bool:
		var ea: Dictionary = target_map[a] if target_map.has(a) else base_map[a]
		var eb: Dictionary = target_map[b] if target_map.has(b) else base_map[b]
		var ca: int = int(ea.get("chapter_num", 1))
		var cb: int = int(eb.get("chapter_num", 1))
		if ca != cb:
			return ca < cb
		var oa: int = int(ea.get("order", 0))
		var ob: int = int(eb.get("order", 0))
		if oa != ob:
			return oa < ob
		return a < b
	)
	return keys


## Finds a cell and its coord in `project` by `chapter_id` and `beat_uid`.
static func _find_cell_by_uid(
	project: Dictionary,
	chapter_id: String,
	beat_uid: String
) -> Dictionary:
	var ch_idx: int = ProjectSchemaCls.find_chapter_index(project, chapter_id)
	var chapters_var: Variant = project.get("chapters")
	if ch_idx < 0 or not (chapters_var is Array):
		return {}
	var chapters: Array = chapters_var
	var ch_var: Variant = chapters[ch_idx]
	if not (ch_var is Dictionary):
		return {}
	var cells: Dictionary = _get_chapter_cells(ch_var)
	for coord_var: Variant in cells.keys():
		var c_var: Variant = cells.get(coord_var)
		if c_var is Dictionary:
			var cell: Dictionary = c_var
			if str(cell.get("beat_uid", "")).strip_edges() == beat_uid:
				return {"coord": str(coord_var), "cell": cell}
	return {}


## Returns `project["script"]["beat_scripts"]` (or empty dict).
static func _get_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var bs_var: Variant = scr.get("beat_scripts")
		if bs_var is Dictionary:
			return bs_var
	return {}


## Ensures `project["script"]["beat_scripts"]` exists and returns it.
static func _ensure_beat_scripts(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if not (scr_var is Dictionary):
		project["script"] = ProjectSchemaCls.make_default_script(str(project.get("title", "")))
	var scr: Dictionary = project["script"]
	var bs_var: Variant = scr.get("beat_scripts")
	if not (bs_var is Dictionary):
		scr["beat_scripts"] = {}
	return scr["beat_scripts"]


## Returns `chapter["matrix"]["cells"]` (or empty dict).
static func _get_chapter_cells(chapter: Dictionary) -> Dictionary:
	var mat_var: Variant = chapter.get("matrix")
	if mat_var is Dictionary:
		var mat: Dictionary = mat_var
		var cells_var: Variant = mat.get("cells")
		if cells_var is Dictionary:
			return cells_var
	return {}


## Ensures `chapter["matrix"]["cells"]` exists and returns it.
static func _ensure_chapter_cells(chapter: Dictionary) -> Dictionary:
	var mat_var: Variant = chapter.get("matrix")
	if not (mat_var is Dictionary):
		chapter["matrix"] = {"act_count": 3, "cols_per_act": 3, "rows": 4, "cells": {}}
	var mat: Dictionary = chapter["matrix"]
	var cells_var: Variant = mat.get("cells")
	if not (cells_var is Dictionary):
		mat["cells"] = {}
	return mat["cells"]


## Returns the effective card synopsis (`synopsis` if present, else legacy `notes`).
static func _get_cell_synopsis(cell: Dictionary) -> String:
	if cell.has("synopsis"):
		return str(cell.get("synopsis", ""))
	return str(cell.get("notes", ""))


## Extracts raw script string for `key` from `beat_scripts` (handles String or Dict).
static func _get_script_raw(beat_scripts: Dictionary, key: String) -> String:
	var val: Variant = beat_scripts.get(key)
	if val is Dictionary:
		var d: Dictionary = val
		return str(d.get("fountain", d.get("text", "")))
	return str(val) if val != null else ""


## Converts an untyped Variant array into `Array[int]`.
static func _to_int_array(value: Variant) -> Array[int]:
	var out: Array[int] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			out.append(int(item))
	return out


## Converts an untyped Variant array into `Array[Dictionary]`.
static func _to_dict_array(value: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			if item is Dictionary:
				out.append(item)
	return out


## Returns true when `ch_cells[coord]` contains a filled beat card.
static func _is_coord_occupied(ch_cells: Dictionary, coord: String) -> bool:
	if not ch_cells.has(coord):
		return false
	var c_var: Variant = ch_cells.get(coord)
	if c_var is Dictionary:
		return ScreenplayModelCls.is_cell_filled(c_var)
	return false


## Finds the first unoccupied slot in `act_idx`, or appends a new slot via `BeatMatrixOps`.
static func _find_or_add_free_slot(
	mat: Dictionary,
	ch_cells: Dictionary,
	raw_act_idx: int
) -> String:
	var counts: Array[int] = BeatMatrixOpsCls.ensure_act_slot_counts(mat)
	var act_idx: int = clampi(raw_act_idx if raw_act_idx >= 0 else 0, 0, counts.size() - 1)
	var cols: int = clampi(int(mat.get("cols_per_act", 3)), 1, 6)
	for slot_idx: int in range(counts[act_idx]):
		var cand: String = BeatMatrixOpsCls.slot_index_to_coord(act_idx, slot_idx, cols)
		if not _is_coord_occupied(ch_cells, cand):
			return cand
	return BeatMatrixOpsCls.add_slot_to_act(mat, act_idx)


## Returns `project["script"]["title_page"]` (or empty dict).
static func _get_title_page(project: Dictionary) -> Dictionary:
	var scr_var: Variant = project.get("script")
	if scr_var is Dictionary:
		var scr: Dictionary = scr_var
		var tp_var: Variant = scr.get("title_page")
		if tp_var is Dictionary:
			return tp_var
	return {}


## Computes diff entries for `script.title_page` scalar and multiline fields.
static func _diff_title_page(base_project: Dictionary, target_project: Dictionary) -> Dictionary:
	var b_tp: Dictionary = _get_title_page(base_project)
	var t_tp: Dictionary = _get_title_page(target_project)
	var fields: Array[Dictionary] = []
	for key: String in TITLE_PAGE_SCALAR_KEYS:
		_append_scalar_field_diff(fields, key, str(b_tp.get(key, "")), str(t_tp.get(key, "")))
	for key: String in TITLE_PAGE_MULTILINE_KEYS:
		_append_multiline_field_diff(fields, key, str(b_tp.get(key, "")), str(t_tp.get(key, "")))
	if fields.is_empty():
		return {}
	var counts: Vector2i = _sum_field_counts(fields)
	return {
		"section_type": "title_page",
		"status": "modified",
		"fields": fields,
		"added_count": counts.x,
		"removed_count": counts.y
	}


## Computes diff entries for top-level project `premise`.
static func _diff_premise(base_project: Dictionary, target_project: Dictionary) -> Dictionary:
	var fields: Array[Dictionary] = []
	_append_multiline_field_diff(
		fields, "premise",
		str(base_project.get("premise", "")),
		str(target_project.get("premise", ""))
	)
	if fields.is_empty():
		return {}
	var counts: Vector2i = _sum_field_counts(fields)
	return {
		"section_type": "premise",
		"status": "modified",
		"fields": fields,
		"added_count": counts.x,
		"removed_count": counts.y
	}


## Computes diff entries for `one_page_gdd` orientation, meta, prose sections, and reference art.
static func _diff_one_page_gdd(base_project: Dictionary, target_project: Dictionary) -> Dictionary:
	var b_raw: Variant = base_project.get("one_page_gdd")
	var t_raw: Variant = target_project.get("one_page_gdd")
	if not (b_raw is Dictionary) and not (t_raw is Dictionary):
		return {}
	var b_gdd: Dictionary = ProjectSchemaCls.normalize_one_page_gdd(
		b_raw, str(base_project.get("title", ""))
	)
	var t_gdd: Dictionary = ProjectSchemaCls.normalize_one_page_gdd(
		t_raw, str(target_project.get("title", ""))
	)
	var fields: Array[Dictionary] = []
	_append_scalar_field_diff(
		fields, "gdd.orientation",
		str(b_gdd.get("orientation", "wide")),
		str(t_gdd.get("orientation", "wide"))
	)
	var b_meta: Dictionary = b_gdd.get("meta", {}) if b_gdd.get("meta") is Dictionary else {}
	var t_meta: Dictionary = t_gdd.get("meta", {}) if t_gdd.get("meta") is Dictionary else {}
	for mk: String in GDD_META_KEYS:
		_append_scalar_field_diff(
			fields, "gdd.meta." + mk, str(b_meta.get(mk, "")), str(t_meta.get(mk, ""))
		)
	for sk: String in GDD_SECTION_KEYS:
		_append_multiline_field_diff(
			fields, "gdd." + sk, str(b_gdd.get(sk, "")), str(t_gdd.get(sk, ""))
		)
	_append_multiline_field_diff(
		fields, "gdd.reference_art",
		_serialize_reference_art(b_gdd.get("reference_art")),
		_serialize_reference_art(t_gdd.get("reference_art"))
	)
	if fields.is_empty():
		return {}
	var counts: Vector2i = _sum_field_counts(fields)
	return {
		"section_type": "one_page_gdd",
		"status": "modified",
		"fields": fields,
		"added_count": counts.x,
		"removed_count": counts.y
	}


## Computes diff entries for shared Game Bible prose, toggle, entities, and Propp archetypes.
static func _diff_bible(base_project: Dictionary, target_project: Dictionary) -> Dictionary:
	var b_var: Variant = base_project.get("bible")
	var t_var: Variant = target_project.get("bible")
	var b_bible: Dictionary = b_var if b_var is Dictionary else {}
	var t_bible: Dictionary = t_var if t_var is Dictionary else {}
	var fields: Array[Dictionary] = []
	for key: String in BIBLE_PROSE_KEYS:
		_append_multiline_field_diff(fields, key, str(b_bible.get(key, "")), str(t_bible.get(key, "")))
	var b_strict: String = "true" if bool(b_bible.get("strict_user_lore", true)) else "false"
	var t_strict: String = "true" if bool(t_bible.get("strict_user_lore", true)) else "false"
	_append_scalar_field_diff(fields, "strict_user_lore", b_strict, t_strict)
	_append_multiline_field_diff(
		fields, "entities",
		_serialize_entities(b_bible.get("entities")),
		_serialize_entities(t_bible.get("entities"))
	)
	var b_arch_var: Variant = b_bible.get("propp_archetypes")
	var t_arch_var: Variant = t_bible.get("propp_archetypes")
	var b_arch: Dictionary = b_arch_var if b_arch_var is Dictionary else {}
	var t_arch: Dictionary = t_arch_var if t_arch_var is Dictionary else {}
	var b_ent_map: Dictionary = ProppArchetypeLinksCls.build_entity_map_from_array(
		b_bible.get("entities")
	)
	var t_ent_map: Dictionary = ProppArchetypeLinksCls.build_entity_map_from_array(
		t_bible.get("entities")
	)
	for akey: String in ProjectSchemaCls.PROPP_ARCHETYPE_KEYS:
		_append_scalar_field_diff(
			fields, "propp_archetypes." + akey,
			ProppArchetypeLinksCls.resolve_display_name(b_arch.get(akey, ""), b_ent_map),
			ProppArchetypeLinksCls.resolve_display_name(t_arch.get(akey, ""), t_ent_map)
		)
	if fields.is_empty():
		return {}
	var counts: Vector2i = _sum_field_counts(fields)
	return {
		"section_type": "bible",
		"status": "modified",
		"fields": fields,
		"added_count": counts.x,
		"removed_count": counts.y
	}


## Computes chapter-level treatment, prompt, mission, framework, Propp, and beat bank diffs.
static func _diff_chapters(
	base_project: Dictionary,
	target_project: Dictionary,
	chapters_seen: Dictionary,
	chapters_affected: Array[String]
) -> Array[Dictionary]:
	var b_map: Dictionary = _collect_chapter_map(base_project)
	var t_map: Dictionary = _collect_chapter_map(target_project)
	var ordered_ids: Array[String] = _merge_ordered_keys(b_map, t_map)
	var out: Array[Dictionary] = []
	for ch_id: String in ordered_ids:
		var has_b: bool = b_map.has(ch_id)
		var has_t: bool = t_map.has(ch_id)
		var b_ch: Dictionary = (b_map[ch_id] as Dictionary)["chapter"] if has_b else {}
		var t_ch: Dictionary = (t_map[ch_id] as Dictionary)["chapter"] if has_t else {}
		var fields: Array[Dictionary] = _diff_single_chapter_fields(b_ch, t_ch)
		if has_b and has_t and fields.is_empty():
			continue
		var status: String = "modified"
		if not has_b:
			status = "added"
		elif not has_t:
			status = "removed"
		var ref: Dictionary = t_ch if has_t else b_ch
		var ch_num: int = maxi(1, int(ref.get("chapter_num", 1)))
		var ch_title: String = str(ref.get("title", "")).strip_edges()
		_record_affected_chapter(ch_id, chapters_seen, chapters_affected)
		var counts: Vector2i = _sum_field_counts(fields)
		out.append({
			"section_type": "chapter",
			"chapter_id": ch_id,
			"chapter_num": ch_num,
			"chapter_title": ch_title,
			"status": status,
			"fields": fields,
			"added_count": counts.x,
			"removed_count": counts.y
		})
	return out


## Compares all tracked treatment and structural fields on one chapter pair.
static func _diff_single_chapter_fields(b_ch: Dictionary, t_ch: Dictionary) -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	for key: String in CHAPTER_MULTILINE_KEYS:
		_append_multiline_field_diff(fields, key, str(b_ch.get(key, "")), str(t_ch.get(key, "")))
	_append_scalar_field_diff(
		fields, "matrix.deck_source",
		_get_chapter_deck_source(b_ch), _get_chapter_deck_source(t_ch)
	)
	_append_scalar_field_diff(
		fields, "framework_id",
		str(b_ch.get("framework_id", "none")), str(t_ch.get("framework_id", "none"))
	)
	_append_scalar_field_diff(
		fields, "subtype", str(b_ch.get("subtype", "")), str(t_ch.get("subtype", ""))
	)
	_append_scalar_field_diff(
		fields, "craft_lens_id",
		str(b_ch.get("craft_lens_id", "none")), str(t_ch.get("craft_lens_id", "none"))
	)
	_append_scalar_field_diff(
		fields, "propp",
		_serialize_chapter_propp(b_ch.get("propp")), _serialize_chapter_propp(t_ch.get("propp"))
	)
	_append_scalar_field_diff(
		fields, "include_beat_examples",
		"true" if bool(b_ch.get("include_beat_examples", false)) else "false",
		"true" if bool(t_ch.get("include_beat_examples", false)) else "false"
	)
	_append_scalar_field_diff(
		fields, "backtracking_mods",
		_serialize_string_list(b_ch.get("backtracking_mods")),
		_serialize_string_list(t_ch.get("backtracking_mods"))
	)
	_append_multiline_field_diff(
		fields, "beat_bank",
		_serialize_beat_bank(b_ch.get("beat_bank")), _serialize_beat_bank(t_ch.get("beat_bank"))
	)
	return fields


## Compares screenplay and structural beat fields across matched beats.
static func _diff_beats(
	base_project: Dictionary,
	target_project: Dictionary,
	chapters_seen: Dictionary,
	chapters_affected: Array[String]
) -> Array[Dictionary]:
	var base_map: Dictionary = _collect_beat_map(base_project)
	var target_map: Dictionary = _collect_beat_map(target_project)
	var ordered_keys: Array[String] = _merge_ordered_keys(base_map, target_map)
	var changed_beats: Array[Dictionary] = []
	for key: String in ordered_keys:
		var b_var: Variant = base_map.get(key)
		var t_var: Variant = target_map.get(key)
		var has_b: bool = (b_var is Dictionary)
		var has_t: bool = (t_var is Dictionary)
		var b_entry: Dictionary = b_var if has_b else {}
		var t_entry: Dictionary = t_var if has_t else {}
		var b_text: String = str(b_entry.get("text", ""))
		var t_text: String = str(t_entry.get("text", ""))
		var b_seq: String = str(b_entry.get("seq_code", ""))
		var t_seq: String = str(t_entry.get("seq_code", ""))
		var b_title: String = str(b_entry.get("custom_title", ""))
		var t_title: String = str(t_entry.get("custom_title", ""))
		var struct_fields: Array[Dictionary] = _diff_beat_structural_fields(
			b_entry, t_entry, b_text, t_text
		)
		if has_b and has_t and b_text == t_text and b_seq == t_seq \
				and b_title == t_title and struct_fields.is_empty():
			continue
		var status: String = "modified"
		if not has_b:
			status = "added"
		elif not has_t:
			status = "removed"
		var line_ops: Array[Dictionary] = diff_lines(b_text, t_text)
		var line_counts: Vector2i = _count_line_ops(line_ops)
		var struct_counts: Vector2i = _sum_field_counts(struct_fields)
		var add_cnt: int = line_counts.x + struct_counts.x
		var del_cnt: int = line_counts.y + struct_counts.y
		var ref: Dictionary = t_entry if has_t else b_entry
		var ch_id: String = str(ref.get("chapter_id", ""))
		_record_affected_chapter(ch_id, chapters_seen, chapters_affected)
		changed_beats.append({
			"key": key,
			"chapter_id": ch_id,
			"chapter_num": int(ref.get("chapter_num", 1)),
			"chapter_title": str(ref.get("chapter_title", "")).strip_edges(),
			"beat_uid": str(ref.get("beat_uid", "")),
			"coord": str(ref.get("coord", "")),
			"seq_code": str(ref.get("seq_code", "")),
			"custom_title": str(ref.get("custom_title", "")),
			"beat_ids": ref.get("beat_ids", []),
			"status": status,
			"base_seq": b_seq,
			"target_seq": t_seq,
			"base_title": b_title,
			"target_title": t_title,
			"base_text": b_text,
			"target_text": t_text,
			"structural_fields": struct_fields,
			"added_count": add_cnt,
			"removed_count": del_cnt,
			"line_ops": line_ops
		})
	return changed_beats


## Compares beat structural metadata (`synopsis`, `beat_ids`, `tags`, `links`, `entity_tags`,
## `coord`, `color_tag`, and `locked`).
static func _diff_beat_structural_fields(
	b_entry: Dictionary,
	t_entry: Dictionary,
	b_text: String,
	t_text: String
) -> Array[Dictionary]:
	var fields: Array[Dictionary] = []
	var b_syn: String = str(b_entry.get("synopsis", ""))
	var t_syn: String = str(t_entry.get("synopsis", ""))
	if b_syn != t_syn and (b_syn != b_text or t_syn != t_text):
		_append_multiline_field_diff(fields, "synopsis", b_syn, t_syn)
	_append_scalar_field_diff(
		fields, "beat_ids",
		_serialize_beat_ids(b_entry.get("beat_ids")), _serialize_beat_ids(t_entry.get("beat_ids"))
	)
	_append_scalar_field_diff(
		fields, "tags",
		_serialize_string_list(b_entry.get("tags")), _serialize_string_list(t_entry.get("tags"))
	)
	_append_scalar_field_diff(
		fields, "links",
		_serialize_beat_links(b_entry.get("links")), _serialize_beat_links(t_entry.get("links"))
	)
	_append_scalar_field_diff(
		fields, "entity_tags",
		_serialize_entity_tags(b_entry.get("entity_tags")),
		_serialize_entity_tags(t_entry.get("entity_tags"))
	)
	_append_framework_meta_diff(
		fields, b_entry.get("framework_meta"), t_entry.get("framework_meta")
	)
	_append_scalar_field_diff(
		fields, "coord",
		str(b_entry.get("coord", "")).strip_edges(),
		str(t_entry.get("coord", "")).strip_edges()
	)
	_append_scalar_field_diff(
		fields, "color_tag",
		str(b_entry.get("color_tag", "")).strip_edges(),
		str(t_entry.get("color_tag", "")).strip_edges()
	)
	var b_locked: String = "true" if bool(b_entry.get("locked", false)) else "false"
	var t_locked: String = "true" if bool(t_entry.get("locked", false)) else "false"
	_append_scalar_field_diff(fields, "locked", b_locked, t_locked)
	return fields


## Builds an ordered `chapter_id -> {chapter, chapter_num, order}` map for a snapshot.
static func _collect_chapter_map(project: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var chs_var: Variant = project.get("chapters")
	if not (chs_var is Array):
		return out
	var chs: Array = chs_var
	for i: int in range(chs.size()):
		var ch_var: Variant = chs[i]
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", "ch_%d" % (i + 1)))
		out[ch_id] = {
			"chapter": ch,
			"chapter_num": maxi(1, int(ch.get("chapter_num", i + 1))),
			"order": i
		}
	return out


## Appends a multiline field diff entry to `fields` if `old_val != new_val`.
static func _append_multiline_field_diff(
	fields: Array[Dictionary], key: String, old_val: String, new_val: String
) -> void:
	if old_val == new_val:
		return
	var ops: Array[Dictionary] = diff_lines(old_val, new_val)
	var counts: Vector2i = _count_line_ops(ops)
	fields.append({
		"key": key,
		"kind": "multiline",
		"old_value": old_val,
		"new_value": new_val,
		"line_ops": ops,
		"added_count": counts.x,
		"removed_count": counts.y
	})


## Appends a scalar field diff entry to `fields` if `old_val != new_val`.
static func _append_scalar_field_diff(
	fields: Array[Dictionary], key: String, old_val: String, new_val: String
) -> void:
	if old_val == new_val:
		return
	fields.append({
		"key": key,
		"kind": "scalar",
		"old_value": old_val,
		"new_value": new_val,
		"added_count": 1 if not new_val.is_empty() else 0,
		"removed_count": 1 if not old_val.is_empty() else 0
	})


## Counts added (`x`) and deleted (`y`) lines across line diff ops.
static func _count_line_ops(line_ops: Array[Dictionary]) -> Vector2i:
	var add_cnt: int = 0
	var del_cnt: int = 0
	for op: Dictionary in line_ops:
		var op_t: String = str(op.get("type", "equal"))
		if op_t == "add":
			add_cnt += 1
		elif op_t == "del":
			del_cnt += 1
	return Vector2i(add_cnt, del_cnt)


## Sums `added_count` (`x`) and `removed_count` (`y`) across field diff entries.
static func _sum_field_counts(fields: Array[Dictionary]) -> Vector2i:
	var add_cnt: int = 0
	var del_cnt: int = 0
	for f: Dictionary in fields:
		add_cnt += int(f.get("added_count", 0))
		del_cnt += int(f.get("removed_count", 0))
	return Vector2i(add_cnt, del_cnt)


## Deduplicates and records `ch_id` into `chapters_affected`.
static func _record_affected_chapter(
	ch_id: String, chapters_seen: Dictionary, chapters_affected: Array[String]
) -> void:
	if not ch_id.is_empty() and not chapters_seen.has(ch_id):
		chapters_seen[ch_id] = true
		chapters_affected.append(ch_id)


## Formats one field diff entry (multiline or scalar) into BBCode lines.
static func _append_field_diff_bbcode(
	lines: Array[String], field_diff: Dictionary, lang: String
) -> void:
	var key: String = str(field_diff.get("key", ""))
	var label: String = _get_field_label(key, lang)
	var kind: String = str(field_diff.get("kind", "scalar"))
	if kind == "multiline":
		lines.append("[b][color=%s]%s[/color][/b]" % [COLOR_SUBHEADER_HEX, escape_bbcode(label)])
		lines.append(
			format_line_diff_bbcode(_to_dict_array(field_diff.get("line_ops")), 3, lang)
		)
	else:
		lines.append(_format_scalar_transition(
			label, str(field_diff.get("old_value", "")), str(field_diff.get("new_value", "")), lang
		))


## Formats a compact escaped old-to-new scalar transition line in BBCode.
static func _format_scalar_transition(
	label: String, old_val: String, new_val: String, lang: String
) -> String:
	var empty_lbl: String = "(пусто)" if lang == "ru" else "(empty)"
	var old_s: String = escape_bbcode(old_val) if not old_val.is_empty() else empty_lbl
	var new_s: String = escape_bbcode(new_val) if not new_val.is_empty() else empty_lbl
	return "%s: [color=%s][s]%s[/s][/color] -> [color=%s]%s[/color]" % [
		escape_bbcode(label), COLOR_DEL_HEX, old_s, COLOR_ADD_HEX, new_s
	]


## Resolves localized EN/RU display label for a diff field key.
static func _get_field_label(key: String, lang: String) -> String:
	if FIELD_LABELS.has(key):
		var pair: Array = FIELD_LABELS[key]
		return str(pair[1] if lang == "ru" else pair[0])
	return key


## Returns `raw_title` when non-empty, or a localized `Chapter N` / `Глава N` fallback.
static func _resolve_chapter_title(raw_title: String, ch_num: int, lang: String) -> String:
	var clean: String = raw_title.strip_edges()
	if clean.is_empty():
		return LocCls.t("history_chapter_fallback_fmt", lang) % ch_num
	return clean


## Serializes `bible["entities"]` into deterministic one-entity-per-line text.
static func _serialize_entities(entities_var: Variant) -> String:
	if not (entities_var is Array):
		return ""
	var lines: Array[String] = []
	for item_var: Variant in (entities_var as Array):
		if not (item_var is Dictionary):
			continue
		var ent: Dictionary = item_var
		var star: String = "★ " if bool(ent.get("is_protagonist", false)) else ""
		var etype: String = str(ent.get("type", "character"))
		var name_s: String = str(ent.get("display_name", ""))
		var slug: String = str(ent.get("slug", ""))
		var role: String = str(ent.get("role", "")).strip_edges()
		var summary: String = str(ent.get("summary", "")).strip_edges()
		var aliases: String = _serialize_string_list(ent.get("aliases"))
		var line: String = "[%s] %s%s (@%s)" % [etype, star, name_s, slug]
		if not role.is_empty():
			line += " | %s" % role
		if not aliases.is_empty():
			line += " | aka: %s" % aliases
		if not summary.is_empty():
			line += " — %s" % summary
		lines.append(line)
	return "\n".join(lines)


## Serializes `chapter["propp"]` into a compact deterministic string.
static func _serialize_chapter_propp(propp_var: Variant) -> String:
	if not (propp_var is Dictionary):
		return ""
	var propp: Dictionary = propp_var
	var formula: String = str(propp.get("formula_string", "")).strip_edges()
	var moves: Array = propp.get("moves", []) if propp.get("moves") is Array else []
	var tokens: Array = propp.get("tokens", []) if propp.get("tokens") is Array else []
	if formula.is_empty() and moves.is_empty() and tokens.is_empty():
		return ""
	var parts: Array[String] = []
	if not formula.is_empty():
		parts.append(formula)
	if not moves.is_empty():
		var mv_labels: Array[String] = []
		for mv_var: Variant in moves:
			if mv_var is Dictionary:
				var mv: Dictionary = mv_var
				var lbl: String = str(mv.get("label", "")).strip_edges()
				var mv_toks: Array = mv.get("tokens", []) if mv.get("tokens") is Array else []
				mv_labels.append("%s(%d)" % [lbl, mv_toks.size()])
		if not mv_labels.is_empty():
			parts.append("moves: %s" % ", ".join(mv_labels))
	elif not tokens.is_empty() and formula.is_empty():
		parts.append("tokens: %d" % tokens.size())
	return " | ".join(parts)


## Serializes `chapter["beat_bank"]` into deterministic one-card-per-line text.
static func _serialize_beat_bank(bank_var: Variant) -> String:
	if not (bank_var is Array):
		return ""
	var lines: Array[String] = []
	for card_var: Variant in (bank_var as Array):
		if not (card_var is Dictionary):
			continue
		var card: Dictionary = card_var
		var title: String = str(card.get("custom_title", card.get("title", ""))).strip_edges()
		var bids: String = _serialize_beat_ids(card.get("beat_ids"))
		var syn: String = str(card.get("synopsis", card.get("notes", ""))).strip_edges()
		var parts: Array[String] = []
		if not title.is_empty():
			parts.append(title)
		if not bids.is_empty():
			parts.append("(%s)" % bids)
		if not syn.is_empty():
			parts.append("— %s" % syn.replace("\n", " "))
		if not parts.is_empty():
			lines.append(" ".join(parts))
	return "\n".join(lines)


## Serializes integer beat IDs into `#1, #2` form.
static func _serialize_beat_ids(bids_var: Variant) -> String:
	var parts: Array[String] = []
	for bid: int in _to_int_array(bids_var):
		if bid > 0:
			parts.append("#%d" % bid)
	return ", ".join(parts)


## Serializes a string array into a comma-separated string.
static func _serialize_string_list(arr_var: Variant) -> String:
	if not (arr_var is Array):
		return ""
	var parts: Array[String] = []
	for item: Variant in (arr_var as Array):
		var s: String = str(item).strip_edges()
		if not s.is_empty():
			parts.append(s)
	return ", ".join(parts)


## Serializes beat `links` array into a deterministic readable string.
static func _serialize_beat_links(links_var: Variant) -> String:
	if not (links_var is Array):
		return ""
	var parts: Array[String] = []
	for item_var: Variant in (links_var as Array):
		if item_var is Dictionary:
			var item: Dictionary = item_var
			var target: String = str(item.get("target", "")).strip_edges()
			if target.is_empty():
				continue
			var s: String = target
			var lbl: String = str(item.get("label", "")).strip_edges()
			var cond: String = str(item.get("condition", "")).strip_edges()
			if not lbl.is_empty():
				s += " (%s)" % lbl
			if not cond.is_empty():
				s += " {%s}" % cond
			parts.append(s)
		elif item_var != null:
			var target_s: String = str(item_var).strip_edges()
			if not target_s.is_empty():
				parts.append(target_s)
	return "; ".join(parts)


## Serializes beat `entity_tags` dict into a deterministic readable string.
static func _serialize_entity_tags(tags_var: Variant) -> String:
	if not (tags_var is Dictionary):
		return ""
	var tags: Dictionary = tags_var
	var parts: Array[String] = []
	for pair: Array in [
		["character_ids", "characters"], ["location_ids", "locations"],
		["item_ids", "items"], ["enemy_ids", "enemies"]
	]:
		var vals: String = _serialize_string_list(tags.get(str(pair[0])))
		if not vals.is_empty():
			parts.append("%s: %s" % [str(pair[1]), vals])
	return "; ".join(parts)


## Returns `chapter["matrix"]["deck_source"]` defaulting to `"kgb"` for legacy snapshots.
static func _get_chapter_deck_source(chapter: Dictionary) -> String:
	var mat_var: Variant = chapter.get("matrix")
	if mat_var is Dictionary:
		var ds: String = str((mat_var as Dictionary).get("deck_source", "kgb")).strip_edges()
		if not ds.is_empty():
			return ds
	return "kgb"


## Compares normalized beat `framework_meta` and appends a deterministic scalar diff if changed.
static func _append_framework_meta_diff(
	fields: Array[Dictionary], b_raw: Variant, t_raw: Variant
) -> void:
	var b_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(b_raw)
	var t_meta: Dictionary = ProppArchetypeLinksCls.normalize_framework_meta(t_raw)
	if b_meta == t_meta:
		return
	var b_str: String = ProppArchetypeLinksCls.format_framework_badge(b_meta, "en")
	var t_str: String = ProppArchetypeLinksCls.format_framework_badge(t_meta, "en")
	var need_canonical: bool = (
		b_str == t_str
		or (not b_meta.is_empty() and b_str.is_empty())
		or (not t_meta.is_empty() and t_str.is_empty())
	)
	if need_canonical:
		b_str = _format_framework_meta_canonical(b_meta)
		t_str = _format_framework_meta_canonical(t_meta)
	_append_scalar_field_diff(fields, "framework_meta", b_str, t_str)


## Formats normalized `framework_meta` into deterministic canonical key=value fallback text.
static func _format_framework_meta_canonical(meta: Dictionary) -> String:
	if meta.is_empty():
		return ""
	var parts: Array[String] = []
	var fw_id: String = str(meta.get("framework_id", ""))
	if not fw_id.is_empty():
		parts.append("framework_id=%s" % fw_id)
	for key: String in ["stage_id", "propp_symbol", "propp_subtype", "move_label"]:
		var val: String = str(meta.get(key, ""))
		if not val.is_empty():
			parts.append("%s=%s" % [key, val])
	var mv_idx: int = int(meta.get("move_index", 0))
	if mv_idx > 0:
		parts.append("move_index=%d" % mv_idx)
	var rep: int = int(meta.get("repeat", 1))
	if rep > 1:
		parts.append("repeat=%d" % rep)
	return " | ".join(parts)


## Serializes `one_page_gdd["reference_art"]` into deterministic one-item-per-line text.
static func _serialize_reference_art(ref_var: Variant) -> String:
	if not (ref_var is Array):
		return ""
	var lines: Array[String] = []
	for item_var: Variant in (ref_var as Array):
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var title: String = str(item.get("title", "")).strip_edges()
		var path_s: String = str(item.get("path_or_url", "")).strip_edges()
		if not title.is_empty() and not path_s.is_empty():
			lines.append("%s — %s" % [title, path_s])
		elif not title.is_empty():
			lines.append(title)
		elif not path_s.is_empty():
			lines.append(path_s)
	return "\n".join(lines)
