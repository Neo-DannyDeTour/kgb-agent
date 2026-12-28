## Exports a One-Page GDD dictionary to Markdown, HTML, plain text, JSON, and 1-page PDF.
class_name GddExporter
extends RefCounted

const PdfWriterCls = preload("res://scripts/data/pdf_writer.gd")

const WIDE_WIDTH_PT: float = 792.0
const WIDE_HEIGHT_PT: float = 612.0
const TALL_WIDTH_PT: float = 612.0
const TALL_HEIGHT_PT: float = 792.0

const META_KEYS: Array[String] = [
	"game_name", "release_date", "genre", "art_style", "platform", "price_scope", "tagline"
]

const SECTION_KEYS: Array[String] = [
	"executive_pitch",
	"usps",
	"core_loop",
	"mechanics_tools",
	"locations_flow",
	"encounters_boss",
	"story_beats",
	"objectives_agency",
	"presentation_scope"
]

const META_LABELS_EN: Dictionary = {
	"game_name": "Game Name",
	"release_date": "Release Date",
	"genre": "Genre",
	"art_style": "Art Style",
	"platform": "Platform",
	"price_scope": "Price / Scope",
	"tagline": "Tagline"
}

const META_LABELS_RU: Dictionary = {
	"game_name": "Название игры",
	"release_date": "Дата релиза",
	"genre": "Жанр",
	"art_style": "Арт-стиль",
	"platform": "Платформа",
	"price_scope": "Цена / Скоуп",
	"tagline": "Слоган"
}

const SECTION_LABELS_EN: Dictionary = {
	"executive_pitch": "Executive Pitch",
	"usps": "Unique Selling Points (USPs)",
	"core_loop": "Core Gameplay Loop & 3-7s Verbs",
	"mechanics_tools": "Mechanics & Signature Tools",
	"locations_flow": "Key Locations & 3-Zone Spatial Flow",
	"encounters_boss": "Enemies, Mixes & Climax",
	"story_beats": "Story & KGB Beat Skeleton",
	"objectives_agency": "Objectives & Player Agency",
	"presentation_scope": "Visual/Audio Readability & Scope"
}

const SECTION_LABELS_RU: Dictionary = {
	"executive_pitch": "Питч / Концепт",
	"usps": "Уникальные особенности (USPs)",
	"core_loop": "Базовый цикл и глаголы 3–7с",
	"mechanics_tools": "Механики и инструменты",
	"locations_flow": "Локации и 3-зонный поток",
	"encounters_boss": "Враги, миксы и кульминация",
	"story_beats": "Сюжет и биты КГБ",
	"objectives_agency": "Цели и свобода игрока",
	"presentation_scope": "Читаемость и границы скоупа"
}


## Builds clean Gist-style Markdown with At-a-Glance table, all sections, and reference art.
static func build_markdown(gdd: Dictionary, lang: String = "en") -> String:
	var is_ru: bool = (lang == "ru")
	var meta: Dictionary = _get_meta(gdd)
	var title: String = _resolve_title(meta, is_ru)
	var lines: Array[String] = [
		"# %s" % title,
		"_%s_" % ("Одностраничный GDD" if is_ru else "One-Page Game Design Document"),
		""
	]
	var tagline: String = str(meta.get("tagline", "")).strip_edges()
	if not tagline.is_empty():
		lines.append("> %s" % tagline)
		lines.append("")
	lines.append("## %s" % ("Краткая сводка" if is_ru else "At a Glance"))
	lines.append("")
	lines.append("| %s | %s |" % ["Поле" if is_ru else "Field", "Значение" if is_ru else "Value"])
	lines.append("| --- | --- |")
	var meta_labels: Dictionary = META_LABELS_RU if is_ru else META_LABELS_EN
	for mk: String in META_KEYS:
		var val: String = str(meta.get(mk, "")).strip_edges()
		if val.is_empty():
			val = "—"
		lines.append("| %s | %s |" % [str(meta_labels[mk]), val.replace("|", "\\|")])
	lines.append("")
	var sec_labels: Dictionary = SECTION_LABELS_RU if is_ru else SECTION_LABELS_EN
	for sk: String in SECTION_KEYS:
		var body: String = str(gdd.get(sk, "")).strip_edges()
		lines.append("## %s" % str(sec_labels[sk]))
		lines.append("")
		lines.append(body if not body.is_empty() else "—")
		lines.append("")
	lines.append("## %s" % ("Референсы и ссылки" if is_ru else "Reference Art & Links"))
	lines.append("")
	var refs: Array = _get_refs(gdd)
	if refs.is_empty():
		lines.append("—")
	else:
		for ref_d: Dictionary in refs:
			var r_title: String = str(ref_d.get("title", "")).strip_edges()
			var r_url: String = str(ref_d.get("path_or_url", "")).strip_edges()
			if not r_title.is_empty() and not r_url.is_empty():
				lines.append("- [%s](%s)" % [r_title, r_url])
			elif not r_url.is_empty():
				lines.append("- %s" % r_url)
			else:
				lines.append("- %s" % r_title)
	return "\n".join(lines) + "\n"


## Builds standalone print-ready HTML matching Wide (landscape 2-col) or Tall (portrait 1-col).
static func build_html(gdd: Dictionary, lang: String = "en") -> String:
	var is_ru: bool = (lang == "ru")
	var is_tall: bool = _is_tall(gdd)
	var meta: Dictionary = _get_meta(gdd)
	var title: String = _resolve_title(meta, is_ru)
	var tagline: String = str(meta.get("tagline", "")).strip_edges()
	var orient_css: String = "portrait" if is_tall else "landscape"
	var grid_css: String = "1fr" if is_tall else "1fr 1fr"
	var max_w: String = "8.5in" if is_tall else "11in"
	var html_lang: String = "ru" if is_ru else "en"
	var meta_rows: PackedStringArray = _build_html_meta_rows(meta, is_ru)
	var section_cards: PackedStringArray = _build_html_sections(gdd, is_ru)
	var refs_html: String = _build_html_refs(_get_refs(gdd), is_ru)
	var tag_html: String = (
		"<p class=\"tagline\">%s</p>" % _esc_html(tagline)
		if not tagline.is_empty() else ""
	)
	return "\n".join([
		"<!DOCTYPE html>",
		"<html lang=\"%s\">" % html_lang,
		"<head>",
		"<meta charset=\"utf-8\">",
		"<title>%s — %s</title>" % [
			_esc_html(title), "One-Page GDD"
		],
		"<style>",
		"@page { size: %s; margin: 10mm; }" % orient_css,
		"body { font-family: system-ui, -apple-system, sans-serif; color: #1a1d24; "
		+ "background: #f4f5f7; margin: 0; padding: 16px; }",
		".sheet { background: #fff; max-width: %s; margin: 0 auto; padding: 20px; " % max_w
		+ "box-shadow: 0 2px 12px rgba(0,0,0,0.08); box-sizing: border-box; }",
		"h1 { font-size: 20px; margin: 0 0 4px 0; color: #101828; }",
		".tagline { font-size: 12px; color: #475467; font-style: italic; margin: 0 0 10px 0; }",
		".meta-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 6px 12px; "
		+ "border-top: 2px solid #1d2939; border-bottom: 1px solid #d0d5dd; "
		+ "padding: 8px 0; margin-bottom: 12px; font-size: 11px; }",
		".meta-item strong { color: #344054; }",
		".cols { display: grid; grid-template-columns: %s; gap: 10px 14px; }" % grid_css,
		".card { border: 1px solid #e4e7ec; border-radius: 4px; padding: 8px 10px; "
		+ "break-inside: avoid; }",
		".card h2 { font-size: 11px; text-transform: uppercase; letter-spacing: 0.4px; "
		+ "margin: 0 0 4px 0; color: #0b57d0; border-bottom: 1px solid #eaecf0; "
		+ "padding-bottom: 2px; }",
		".card p { font-size: 10.5px; line-height: 1.38; margin: 0; white-space: pre-wrap; }",
		".refs { margin-top: 10px; border-top: 1px solid #d0d5dd; padding-top: 6px; }",
		".refs h2 { font-size: 11px; text-transform: uppercase; margin: 0 0 4px 0; "
		+ "color: #0b57d0; }",
		".ref-list { display: flex; flex-wrap: wrap; gap: 6px; }",
		".ref-card { border: 1px solid #d0d5dd; border-radius: 3px; padding: 4px 8px; "
		+ "font-size: 10px; background: #f9fafb; }",
		".ref-card a { color: #0b57d0; text-decoration: none; }",
		"@media print { body { background: #fff; padding: 0; } "
		+ ".sheet { box-shadow: none; padding: 0; max-width: none; } }",
		"</style>",
		"</head>",
		"<body>",
		"<div class=\"sheet\">",
		"<h1>%s</h1>" % _esc_html(title),
		tag_html,
		"<div class=\"meta-grid\">%s</div>" % "".join(meta_rows),
		"<div class=\"cols\">%s</div>" % "".join(section_cards),
		refs_html,
		"</div>",
		"</body>",
		"</html>"
	]) + "\n"


## Builds a clean plain-text One-Page GDD representation.
static func build_plain_text(gdd: Dictionary, lang: String = "en") -> String:
	var is_ru: bool = (lang == "ru")
	var meta: Dictionary = _get_meta(gdd)
	var title: String = _resolve_title(meta, is_ru)
	var lines: Array[String] = [
		title.to_upper(),
		"=".repeat(mini(72, maxi(20, title.length()))),
		""
	]
	var meta_labels: Dictionary = META_LABELS_RU if is_ru else META_LABELS_EN
	for mk: String in META_KEYS:
		var val: String = str(meta.get(mk, "")).strip_edges()
		if not val.is_empty():
			lines.append("%s: %s" % [str(meta_labels[mk]), val])
	lines.append("")
	var sec_labels: Dictionary = SECTION_LABELS_RU if is_ru else SECTION_LABELS_EN
	for sk: String in SECTION_KEYS:
		lines.append("[%s]" % str(sec_labels[sk]))
		var body: String = str(gdd.get(sk, "")).strip_edges()
		lines.append(body if not body.is_empty() else "—")
		lines.append("")
	lines.append("[%s]" % ("Референсы и ссылки" if is_ru else "Reference Art & Links"))
	var refs: Array = _get_refs(gdd)
	if refs.is_empty():
		lines.append("—")
	else:
		for ref_d: Dictionary in refs:
			var r_title: String = str(ref_d.get("title", "")).strip_edges()
			var r_url: String = str(ref_d.get("path_or_url", "")).strip_edges()
			lines.append("- %s %s" % [r_title, ("(%s)" % r_url) if not r_url.is_empty() else ""])
	return "\n".join(lines).strip_edges() + "\n"


## Builds pretty-printed JSON for the One-Page GDD dictionary.
static func build_json(gdd: Dictionary) -> String:
	return JSON.stringify(gdd, "\t") + "\n"


## Builds a 1-page PDF using PdfWriter (Wide 792x612 pt landscape or Tall 612x792 pt portrait).
static func build_pdf(gdd: Dictionary, lang: String = "en") -> PackedByteArray:
	var is_ru: bool = (lang == "ru")
	var is_tall: bool = _is_tall(gdd)
	var page_w: float = TALL_WIDTH_PT if is_tall else WIDE_WIDTH_PT
	var page_h: float = TALL_HEIGHT_PT if is_tall else WIDE_HEIGHT_PT
	var meta: Dictionary = _get_meta(gdd)
	var title: String = _resolve_title(meta, is_ru)
	var font_size: float = 8.0
	var items: Array[Dictionary] = _layout_pdf_items(
		gdd, meta, title, is_ru, is_tall, page_w, page_h, font_size
	)
	if _pdf_overflows(items, 24.0):
		font_size = 7.0
		items = _layout_pdf_items(gdd, meta, title, is_ru, is_tall, page_w, page_h, font_size)
	if _pdf_overflows(items, 20.0):
		font_size = 6.2
		items = _layout_pdf_items(gdd, meta, title, is_ru, is_tall, page_w, page_h, font_size)
	var pages: Array[Dictionary] = [{"items": items}]
	var pdf_meta: Dictionary = {
		"title": title,
		"creator": "KGB Agent — One-Page GDD"
	}
	return PdfWriterCls.build_pdf(pages, pdf_meta, page_w, page_h)


## Lays out header, At-a-Glance metadata, sections (1 or 2 columns), and Reference Art on 1 page.
static func _layout_pdf_items(
	gdd: Dictionary,
	meta: Dictionary,
	title: String,
	is_ru: bool,
	is_tall: bool,
	page_w: float,
	page_h: float,
	body_size: float
) -> Array[Dictionary]:
	var items: Array[Dictionary] = []
	var margin_x: float = 30.0
	var content_w: float = page_w - margin_x * 2.0
	var cur_y: float = page_h - 32.0
	var title_size: float = 14.0 if body_size >= 7.5 else 12.0
	var max_title_chars: int = maxi(20, int(floorf(content_w / (title_size * 0.6))))
	items.append({
		"text": title.left(max_title_chars),
		"x": margin_x,
		"y": cur_y,
		"size": title_size,
		"font": "bold",
		"gray": 0.05
	})
	cur_y -= 13.0
	var tagline: String = str(meta.get("tagline", "")).strip_edges()
	if not tagline.is_empty():
		var max_tag_chars: int = maxi(24, int(floorf(content_w / (body_size * 0.6))))
		items.append({
			"text": tagline.left(max_tag_chars),
			"x": margin_x,
			"y": cur_y,
			"size": body_size,
			"font": "italic",
			"gray": 0.3
		})
		cur_y -= 11.0
	var meta_line_parts: PackedStringArray = PackedStringArray()
	var meta_labels: Dictionary = META_LABELS_RU if is_ru else META_LABELS_EN
	for mk: String in ["release_date", "genre", "art_style", "platform", "price_scope"]:
		var val: String = str(meta.get(mk, "")).strip_edges()
		if not val.is_empty():
			meta_line_parts.append("%s: %s" % [str(meta_labels[mk]), val])
	if not meta_line_parts.is_empty():
		var max_meta_chars: int = maxi(30, int(floorf(content_w / ((body_size - 0.5) * 0.6))))
		var meta_text: String = " | ".join(meta_line_parts)
		for wrapped_m: String in _wrap_text(meta_text, max_meta_chars):
			items.append({
				"text": wrapped_m,
				"x": margin_x,
				"y": cur_y,
				"size": body_size - 0.5,
				"font": "regular",
				"gray": 0.2
			})
			cur_y -= (body_size + 1.8)
	cur_y -= 6.0
	var sec_labels: Dictionary = SECTION_LABELS_RU if is_ru else SECTION_LABELS_EN
	var line_h: float = body_size + 2.2
	if is_tall:
		var max_c: int = maxi(24, int(floorf(content_w / (body_size * 0.6))))
		for sk: String in SECTION_KEYS:
			cur_y = _emit_pdf_section(
				items, str(sec_labels[sk]), str(gdd.get(sk, "")),
				margin_x, cur_y, max_c, body_size, line_h
			)
		var refs_t: Array = _get_refs(gdd)
		if not refs_t.is_empty():
			cur_y = _emit_pdf_refs(items, refs_t, is_ru, margin_x, cur_y, max_c, body_size, line_h)
	else:
		var gutter: float = 18.0
		var col_w: float = (content_w - gutter) * 0.5
		var max_c_wide: int = maxi(20, int(floorf(col_w / (body_size * 0.6))))
		var left_x: float = margin_x
		var right_x: float = margin_x + col_w + gutter
		var left_y: float = cur_y
		var right_y: float = cur_y
		for idx: int in range(SECTION_KEYS.size()):
			var sk: String = SECTION_KEYS[idx]
			if idx < 5:
				left_y = _emit_pdf_section(
					items, str(sec_labels[sk]), str(gdd.get(sk, "")),
					left_x, left_y, max_c_wide, body_size, line_h
				)
			else:
				right_y = _emit_pdf_section(
					items, str(sec_labels[sk]), str(gdd.get(sk, "")),
					right_x, right_y, max_c_wide, body_size, line_h
				)
		var refs_w: Array = _get_refs(gdd)
		if not refs_w.is_empty():
			right_y = _emit_pdf_refs(
				items, refs_w, is_ru, right_x, right_y, max_c_wide, body_size, line_h
			)
	return items


static func _emit_pdf_section(
	items: Array[Dictionary],
	heading: String,
	body: String,
	x_pt: float,
	start_y: float,
	max_chars: int,
	font_size: float,
	line_h: float
) -> float:
	var y_pt: float = start_y
	items.append({
		"text": heading.to_upper().left(max_chars),
		"x": x_pt,
		"y": y_pt,
		"size": font_size,
		"font": "bold",
		"gray": 0.05,
		"underline": true
	})
	y_pt -= line_h
	var clean_body: String = body.strip_edges()
	if clean_body.is_empty():
		clean_body = "—"
	for line_s: String in _wrap_text(clean_body, max_chars):
		items.append({
			"text": line_s,
			"x": x_pt,
			"y": y_pt,
			"size": font_size,
			"font": "regular",
			"gray": 0.15
		})
		y_pt -= line_h
	return y_pt - 5.0


static func _emit_pdf_refs(
	items: Array[Dictionary],
	refs: Array,
	is_ru: bool,
	x_pt: float,
	start_y: float,
	max_chars: int,
	font_size: float,
	line_h: float
) -> float:
	var ref_lines: Array[String] = []
	for ref_d: Dictionary in refs:
		var r_title: String = str(ref_d.get("title", "")).strip_edges()
		var r_url: String = str(ref_d.get("path_or_url", "")).strip_edges()
		if not r_title.is_empty() and not r_url.is_empty():
			ref_lines.append("• %s — %s" % [r_title, r_url])
		else:
			ref_lines.append("• %s%s" % [r_title, r_url])
	return _emit_pdf_section(
		items,
		"Референсы и ссылки" if is_ru else "Reference Art & Links",
		"\n".join(ref_lines),
		x_pt,
		start_y,
		max_chars,
		font_size,
		line_h
	)


static func _pdf_overflows(items: Array[Dictionary], min_y: float) -> bool:
	for item: Dictionary in items:
		if float(item.get("y", 100.0)) < min_y:
			return true
	return false


static func _wrap_text(text: String, max_chars: int) -> Array[String]:
	var out: Array[String] = []
	var limit: int = maxi(12, max_chars)
	for raw_para: String in text.split("\n", true):
		var para: String = raw_para.strip_edges()
		if para.is_empty():
			continue
		var words: PackedStringArray = para.split(" ", false)
		var cur: String = ""
		for w: String in words:
			if cur.is_empty():
				if w.length() <= limit:
					cur = w
				else:
					var pos: int = 0
					while pos < w.length():
						out.append(w.substr(pos, limit))
						pos += limit
			elif cur.length() + 1 + w.length() <= limit:
				cur += " " + w
			else:
				out.append(cur)
				if w.length() <= limit:
					cur = w
				else:
					var p2: int = 0
					while p2 < w.length():
						out.append(w.substr(p2, limit))
						p2 += limit
					cur = ""
		if not cur.is_empty():
			out.append(cur)
	return out


static func _build_html_meta_rows(meta: Dictionary, is_ru: bool) -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	var meta_labels: Dictionary = META_LABELS_RU if is_ru else META_LABELS_EN
	for mk: String in META_KEYS:
		if mk == "tagline":
			continue
		var val: String = str(meta.get(mk, "")).strip_edges()
		if val.is_empty():
			val = "—"
		rows.append(
			"<div class=\"meta-item\"><strong>%s:</strong> %s</div>"
			% [_esc_html(str(meta_labels[mk])), _esc_html(val)]
		)
	return rows


static func _build_html_sections(gdd: Dictionary, is_ru: bool) -> PackedStringArray:
	var cards: PackedStringArray = PackedStringArray()
	var sec_labels: Dictionary = SECTION_LABELS_RU if is_ru else SECTION_LABELS_EN
	for sk: String in SECTION_KEYS:
		var body: String = str(gdd.get(sk, "")).strip_edges()
		if body.is_empty():
			body = "—"
		cards.append(
			"<div class=\"card\"><h2>%s</h2><p>%s</p></div>"
			% [_esc_html(str(sec_labels[sk])), _esc_html(body)]
		)
	return cards


static func _build_html_refs(refs: Array, is_ru: bool) -> String:
	var heading: String = "Референсы и ссылки" if is_ru else "Reference Art & Links"
	if refs.is_empty():
		return "<div class=\"refs\"><h2>%s</h2><p style=\"font-size:10px;\">—</p></div>" % heading
	var cards: PackedStringArray = PackedStringArray()
	for ref_d: Dictionary in refs:
		var r_title: String = str(ref_d.get("title", "")).strip_edges()
		var r_url: String = str(ref_d.get("path_or_url", "")).strip_edges()
		var label: String = r_title if not r_title.is_empty() else r_url
		if r_url.begins_with("https://") or r_url.begins_with("http://"):
			cards.append(
				"<div class=\"ref-card\"><a href=\"%s\" target=\"_blank\" rel=\"noopener\">%s</a></div>"
				% [_esc_html(r_url), _esc_html(label)]
			)
		else:
			cards.append("<div class=\"ref-card\">%s</div>" % _esc_html(label))
	return (
		"<div class=\"refs\"><h2>%s</h2><div class=\"ref-list\">%s</div></div>"
		% [heading, "".join(cards)]
	)


static func _get_meta(gdd: Dictionary) -> Dictionary:
	var m_var: Variant = gdd.get("meta")
	return m_var if m_var is Dictionary else {}


static func _get_refs(gdd: Dictionary) -> Array:
	var out: Array = []
	var r_var: Variant = gdd.get("reference_art")
	if r_var is Array:
		for item: Variant in (r_var as Array):
			if item is Dictionary:
				out.append(item)
	return out


static func _is_tall(gdd: Dictionary) -> bool:
	return str(gdd.get("orientation", "wide")).strip_edges().to_lower() == "tall"


static func _resolve_title(meta: Dictionary, is_ru: bool) -> String:
	var name: String = str(meta.get("game_name", "")).strip_edges()
	if not name.is_empty():
		return name
	return "Одностраничный GDD" if is_ru else "Untitled One-Page GDD"


static func _esc_html(raw: String) -> String:
	return (
		raw.replace("&", "&amp;")
		.replace("<", "&lt;")
		.replace(">", "&gt;")
		.replace("\"", "&quot;")
	)
