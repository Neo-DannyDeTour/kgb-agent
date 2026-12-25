## Pure GDScript PDF 1.4 binary writer with embedded TrueType CIDFontType2 (Latin + Cyrillic).
class_name PdfWriter
extends RefCounted

## Bundled SIL OFL monospace fonts (Courier 12pt metrics: 600/1000 em advance, Latin + Cyrillic).
const FONT_PATHS: Dictionary = {
	"regular": "res://assets/fonts/LiberationMono-Regular.ttf",
	"bold": "res://assets/fonts/LiberationMono-Bold.ttf",
	"italic": "res://assets/fonts/LiberationMono-Italic.ttf",
	"bold_italic": "res://assets/fonts/LiberationMono-BoldItalic.ttf"
}

const FONT_POSTSCRIPT_NAMES: Dictionary = {
	"regular": "LiberationMono",
	"bold": "LiberationMono-Bold",
	"italic": "LiberationMono-Italic",
	"bold_italic": "LiberationMono-BoldItalic"
}

const DEFAULT_PAGE_WIDTH_PT: float = 612.0
const DEFAULT_PAGE_HEIGHT_PT: float = 792.0
const DEFAULT_DW: int = 600

## Static cache of parsed TTF font payloads and cmap dictionaries keyed by style name.
static var _font_cache: Dictionary = {}
static var _font_cache_mutex: Mutex = Mutex.new()


## Serializes paginated pages into a valid PDF 1.4 binary byte array.
static func build_pdf(
	pages: Array[Dictionary],
	metadata: Dictionary = {},
	page_width_pt: float = DEFAULT_PAGE_WIDTH_PT,
	page_height_pt: float = DEFAULT_PAGE_HEIGHT_PT
) -> PackedByteArray:
	var used_styles: Array[String] = _collect_used_styles(pages)
	var font_records: Dictionary = {}
	var used_gids_by_style: Dictionary = {}
	var font_alias_by_style: Dictionary = {}
	var style_idx: int = 1
	for style: String in used_styles:
		var parsed: Dictionary = _load_font_data(style)
		if parsed.is_empty():
			continue
		font_records[style] = parsed
		used_gids_by_style[style] = {}
		font_alias_by_style[style] = "F%d" % style_idx
		style_idx += 1
	if font_records.is_empty():
		return PackedByteArray()

	var page_streams: Array[PackedByteArray] = []
	for page: Dictionary in pages:
		var raw_stream: PackedByteArray = _build_page_content_stream(
			page, font_records, font_alias_by_style, used_gids_by_style
		)
		page_streams.append(_compress_flate(raw_stream))

	return _assemble_pdf_binary(
		page_streams, font_records, font_alias_by_style, used_gids_by_style,
		metadata, page_width_pt, page_height_pt
	)


## Clears the static parsed font cache (useful for testing).
static func clear_font_cache() -> void:
	_font_cache_mutex.lock()
	_font_cache.clear()
	_font_cache_mutex.unlock()


## Collects the ordered list of font styles referenced across all pages (including inline runs).
static func _collect_used_styles(pages: Array[Dictionary]) -> Array[String]:
	var seen: Dictionary = {}
	var styles: Array[String] = []
	for page: Dictionary in pages:
		var items_var: Variant = page.get("items")
		if not (items_var is Array):
			continue
		for item_var: Variant in (items_var as Array):
			if not (item_var is Dictionary):
				continue
			var item: Dictionary = item_var
			var runs_var: Variant = item.get("runs")
			if runs_var is Array and not (runs_var as Array).is_empty():
				for run_var: Variant in (runs_var as Array):
					if not (run_var is Dictionary):
						continue
					var run_st: String = str(
						(run_var as Dictionary).get("font", item.get("font", "regular"))
					)
					if not FONT_PATHS.has(run_st):
						run_st = "regular"
					if not seen.has(run_st):
						seen[run_st] = true
						styles.append(run_st)
			else:
				var st: String = str(item.get("font", "regular"))
				if not FONT_PATHS.has(st):
					st = "regular"
				if not seen.has(st):
					seen[st] = true
					styles.append(st)
	if styles.is_empty():
		styles.append("regular")
	return styles


## Builds the uncompressed PDF content stream for a single page.
static func _build_page_content_stream(
	page: Dictionary,
	font_records: Dictionary,
	font_alias_by_style: Dictionary,
	used_gids_by_style: Dictionary
) -> PackedByteArray:
	var cmds: PackedStringArray = PackedStringArray()
	var items_var: Variant = page.get("items")
	if not (items_var is Array):
		return PackedByteArray()
	var cur_gray: float = -1.0
	for item_var: Variant in (items_var as Array):
		if not (item_var is Dictionary):
			continue
		var item: Dictionary = item_var
		var gray: float = clampf(float(item.get("gray", 0.0)), 0.0, 1.0)
		var font_size: float = float(item.get("size", 12.0))
		var x_pt: float = float(item.get("x", 108.0))
		var y_pt: float = float(item.get("y", 710.0))
		var runs_var: Variant = item.get("runs")
		if runs_var is Array and not (runs_var as Array).is_empty():
			cur_gray = _emit_styled_runs(
				cmds, runs_var as Array, str(item.get("font", "regular")),
				x_pt, y_pt, font_size, gray, cur_gray,
				font_records, font_alias_by_style, used_gids_by_style
			)
			continue
		var text: String = str(item.get("text", ""))
		if text.is_empty():
			continue
		var style: String = str(item.get("font", "regular"))
		if not font_records.has(style):
			style = "regular"
		if not font_records.has(style):
			continue
		var fdata: Dictionary = font_records[style]
		var cmap: Dictionary = fdata["cmap"]
		var used_gids: Dictionary = used_gids_by_style[style]
		var hex_str: String = _encode_text_to_gid_hex(text, cmap, used_gids)
		if hex_str.is_empty():
			continue
		if not is_equal_approx(gray, cur_gray):
			cmds.append("%.2f g" % gray)
			cur_gray = gray
		var alias: String = str(font_alias_by_style[style])
		cmds.append("BT /%s %.2f Tf 1 0 0 1 %.2f %.2f Tm <%s> Tj ET" % [
			alias, font_size, x_pt, y_pt, hex_str
		])
		if bool(item.get("underline", false)):
			var ul_w: float = float(text.length()) * font_size * 0.6
			_emit_underline_stroke(cmds, x_pt, y_pt, ul_w, gray)
	var stream_str: String = "\n".join(cmds) + "\n"
	return stream_str.to_utf8_buffer()


## Emits multi-run styled text at monospace advance (`size * 0.6` pt/char) and underline strokes.
static func _emit_styled_runs(
	cmds: PackedStringArray,
	runs: Array,
	default_style: String,
	start_x: float,
	y_pt: float,
	font_size: float,
	gray: float,
	cur_gray: float,
	font_records: Dictionary,
	font_alias_by_style: Dictionary,
	used_gids_by_style: Dictionary
) -> float:
	var cur_x: float = start_x
	var char_adv: float = font_size * 0.6
	var active_gray: float = cur_gray
	for run_var: Variant in runs:
		if not (run_var is Dictionary):
			continue
		var run: Dictionary = run_var
		var r_text: String = str(run.get("text", ""))
		if r_text.is_empty():
			continue
		var r_style: String = str(run.get("font", default_style))
		if not font_records.has(r_style):
			r_style = "regular"
		if not font_records.has(r_style):
			continue
		var fdata: Dictionary = font_records[r_style]
		var cmap: Dictionary = fdata["cmap"]
		var used_gids: Dictionary = used_gids_by_style[r_style]
		var hex_str: String = _encode_text_to_gid_hex(r_text, cmap, used_gids)
		var run_w: float = float(r_text.length()) * char_adv
		if not hex_str.is_empty():
			if not is_equal_approx(gray, active_gray):
				cmds.append("%.2f g" % gray)
				active_gray = gray
			var alias: String = str(font_alias_by_style[r_style])
			cmds.append("BT /%s %.2f Tf 1 0 0 1 %.2f %.2f Tm <%s> Tj ET" % [
				alias, font_size, cur_x, y_pt, hex_str
			])
			if bool(run.get("underline", false)):
				_emit_underline_stroke(cmds, cur_x, y_pt, run_w, gray)
		cur_x += run_w
	return active_gray


## Emits a crisp 0.75pt horizontal underline stroke beneath a text run.
static func _emit_underline_stroke(
	cmds: PackedStringArray,
	x_pt: float,
	y_pt: float,
	width_pt: float,
	gray: float
) -> void:
	if width_pt <= 0.0:
		return
	var ul_y: float = y_pt - 1.5
	cmds.append("q %.2f G 0.75 w %.2f %.2f m %.2f %.2f l S Q" % [
		gray, x_pt, ul_y, x_pt + width_pt, ul_y
	])


## Encodes UTF-8 text into 4-digit big-endian hex glyph IDs and tracks used GID->Unicode pairs.
static func _encode_text_to_gid_hex(
	text: String,
	cmap: Dictionary,
	used_gids: Dictionary
) -> String:
	var hex_parts: PackedStringArray = PackedStringArray()
	var length: int = text.length()
	var fallback_gid: int = int(cmap.get(0x3F, cmap.get(0x20, 0)))
	for i: int in range(length):
		var cp: int = text.unicode_at(i)
		if cp < 0x20:
			continue
		var gid: int = int(cmap.get(cp, -1))
		if gid < 0:
			gid = fallback_gid
			if not used_gids.has(gid):
				used_gids[gid] = 0x3F
		elif not used_gids.has(gid):
			used_gids[gid] = cp
		hex_parts.append("%04X" % gid)
	return "".join(hex_parts)


## Assembles all PDF objects, cross-reference table, trailer, and EOF marker.
static func _assemble_pdf_binary(
	page_streams: Array[PackedByteArray],
	font_records: Dictionary,
	font_alias_by_style: Dictionary,
	used_gids_by_style: Dictionary,
	metadata: Dictionary,
	page_width_pt: float,
	page_height_pt: float
) -> PackedByteArray:
	var objects: Array[PackedByteArray] = []
	# Reserve slots: 1=Catalog, 2=Info, 3=Pages
	objects.append(PackedByteArray())
	objects.append(PackedByteArray())
	objects.append(PackedByteArray())

	# Build font objects (5 objects per embedded style)
	var font_resource_entries: PackedStringArray = PackedStringArray()
	for style_var: Variant in font_records.keys():
		var style: String = str(style_var)
		var fdata: Dictionary = font_records[style]
		var alias: String = str(font_alias_by_style[style])
		var used_gids: Dictionary = used_gids_by_style[style]
		var type0_id: int = _append_font_objects(objects, style, fdata, used_gids)
		font_resource_entries.append("/%s %d 0 R" % [alias, type0_id])
	var font_res_dict: String = "<< /Font << %s >> >>" % " ".join(font_resource_entries)

	# Build page and content stream objects
	var page_ids: PackedStringArray = PackedStringArray()
	for compressed_stream: PackedByteArray in page_streams:
		var content_id: int = objects.size() + 1
		objects.append(_make_flate_stream_obj(compressed_stream, -1))
		var page_id: int = objects.size() + 1
		var page_dict: String = (
			"<< /Type /Page /Parent 3 0 R /MediaBox [0 0 %.2f %.2f] "
			+ "/Resources %s /Contents %d 0 R >>"
		) % [page_width_pt, page_height_pt, font_res_dict, content_id]
		objects.append(page_dict.to_utf8_buffer())
		page_ids.append("%d 0 R" % page_id)

	# Populate reserved objects 1, 2, 3
	objects[0] = "<< /Type /Catalog /Pages 3 0 R >>".to_utf8_buffer()
	objects[1] = _build_info_dict(metadata).to_utf8_buffer()
	var pages_dict: String = "<< /Type /Pages /Kids [%s] /Count %d >>" % [
		" ".join(page_ids), page_ids.size()
	]
	objects[2] = pages_dict.to_utf8_buffer()

	# Serialize binary output with exact xref byte offsets
	var out: PackedByteArray = PackedByteArray()
	var header: PackedByteArray = "%PDF-1.4\n%\u00e2\u00e3\u00cf\u00d3\n".to_utf8_buffer()
	out.append_array(header)
	var offsets: PackedInt64Array = PackedInt64Array()
	offsets.resize(objects.size() + 1)
	offsets[0] = 0
	for idx: int in range(objects.size()):
		var obj_num: int = idx + 1
		offsets[obj_num] = out.size()
		out.append_array(("%d 0 obj\n" % obj_num).to_utf8_buffer())
		out.append_array(objects[idx])
		out.append_array("\nendobj\n".to_utf8_buffer())

	var xref_offset: int = out.size()
	var xref_lines: PackedStringArray = PackedStringArray()
	xref_lines.append("xref")
	xref_lines.append("0 %d" % (objects.size() + 1))
	xref_lines.append("0000000000 65535 f ")
	for obj_num: int in range(1, objects.size() + 1):
		xref_lines.append("%010d 00000 n " % offsets[obj_num])
	xref_lines.append("trailer")
	xref_lines.append("<< /Size %d /Root 1 0 R /Info 2 0 R >>" % (objects.size() + 1))
	xref_lines.append("startxref")
	xref_lines.append("%d" % xref_offset)
	xref_lines.append("%%EOF\n")
	out.append_array("\n".join(xref_lines).to_utf8_buffer())
	return out


## Appends FontFile2, FontDescriptor, CIDFontType2, ToUnicode, and Type0 objects; returns Type0 ID.
static func _append_font_objects(
	objects: Array[PackedByteArray],
	style: String,
	fdata: Dictionary,
	used_gids: Dictionary
) -> int:
	var ps_name: String = str(FONT_POSTSCRIPT_NAMES.get(style, "LiberationMono"))
	var compressed_ttf: PackedByteArray = fdata["compressed_ttf"]
	var raw_len: int = int(fdata["raw_length"])
	var font_file_id: int = objects.size() + 1
	objects.append(_make_flate_stream_obj(compressed_ttf, raw_len))

	var asc: int = int(fdata["ascent"])
	var desc: int = int(fdata["descent"])
	var bbox: Array = fdata["bbox"]
	var flags: int = 33
	var italic_angle: int = -12 if (style == "italic" or style == "bold_italic") else 0
	var stem_v: int = 110 if (style == "bold" or style == "bold_italic") else 80
	var desc_id: int = objects.size() + 1
	var desc_dict: String = (
		"<< /Type /FontDescriptor /FontName /%s /Flags %d "
		+ "/FontBBox [%d %d %d %d] /ItalicAngle %d /Ascent %d /Descent %d "
		+ "/CapHeight %d /StemV %d /FontFile2 %d 0 R >>"
	) % [
		ps_name, flags, int(bbox[0]), int(bbox[1]), int(bbox[2]), int(bbox[3]),
		italic_angle, asc, desc, asc, stem_v, font_file_id
	]
	objects.append(desc_dict.to_utf8_buffer())

	var dw: int = int(fdata.get("dw", DEFAULT_DW))
	var cid_id: int = objects.size() + 1
	var cid_dict: String = (
		"<< /Type /Font /Subtype /CIDFontType2 /BaseFont /%s "
		+ "/CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> "
		+ "/FontDescriptor %d 0 R /DW %d /CIDToGIDMap /Identity >>"
	) % [ps_name, desc_id, dw]
	objects.append(cid_dict.to_utf8_buffer())

	var cmap_raw: PackedByteArray = _build_to_unicode_cmap(used_gids).to_utf8_buffer()
	var cmap_id: int = objects.size() + 1
	objects.append(_make_flate_stream_obj(_compress_flate(cmap_raw), -1))

	var type0_id: int = objects.size() + 1
	var type0_dict: String = (
		"<< /Type /Font /Subtype /Type0 /BaseFont /%s "
		+ "/Encoding /Identity-H /DescendantFonts [%d 0 R] /ToUnicode %d 0 R >>"
	) % [ps_name, cid_id, cmap_id]
	objects.append(type0_dict.to_utf8_buffer())
	return type0_id


## Builds a PDF `/ToUnicode` CMap stream mapping every used GID back to its Unicode codepoint.
static func _build_to_unicode_cmap(used_gids: Dictionary) -> String:
	var gids: Array[int] = []
	for k_var: Variant in used_gids.keys():
		gids.append(int(k_var))
	gids.sort()
	var parts: PackedStringArray = PackedStringArray()
	parts.append("/CIDInit /ProcSet findresource begin")
	parts.append("12 dict begin")
	parts.append("begincmap")
	parts.append("/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def")
	parts.append("/CMapName /Adobe-Identity-UCS def")
	parts.append("/CMapType 2 def")
	parts.append("1 begincodespacerange")
	parts.append("<0000> <FFFF>")
	parts.append("endcodespacerange")
	var total: int = gids.size()
	var pos: int = 0
	while pos < total:
		var chunk_end: int = mini(pos + 100, total)
		parts.append("%d beginbfchar" % (chunk_end - pos))
		for i: int in range(pos, chunk_end):
			var gid: int = gids[i]
			var cp: int = int(used_gids[gid])
			parts.append("<%04X> <%s>" % [gid, _unicode_to_utf16_hex(cp)])
		parts.append("endbfchar")
		pos = chunk_end
	parts.append("endcmap")
	parts.append("CMapName currentdict /CMap defineresource pop")
	parts.append("end")
	parts.append("end")
	return "\n".join(parts) + "\n"


## Builds a `/Info` dictionary with UTF-16BE support for non-ASCII titles and authors.
static func _build_info_dict(metadata: Dictionary) -> String:
	var title: String = str(metadata.get("title", "Screenplay")).strip_edges()
	var author: String = str(metadata.get("author", "")).strip_edges()
	var creator: String = str(metadata.get("creator", "KGB Agent")).strip_edges()
	var entries: PackedStringArray = PackedStringArray()
	if not title.is_empty():
		entries.append("/Title %s" % _encode_pdf_string(title))
	if not author.is_empty():
		entries.append("/Author %s" % _encode_pdf_string(author))
	entries.append("/Creator %s" % _encode_pdf_string(creator))
	entries.append("/Producer %s" % _encode_pdf_string("KGB Agent Native PDF 1.4 Writer"))
	return "<< %s >>" % " ".join(entries)


## Encodes a PDF string as ASCII literal `(...)` or UTF-16BE hex `<FEFF...>` if non-ASCII.
static func _encode_pdf_string(text: String) -> String:
	var is_ascii: bool = true
	for i: int in range(text.length()):
		var cp: int = text.unicode_at(i)
		if cp < 32 or cp > 126:
			is_ascii = false
			break
	if is_ascii:
		var esc: String = text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
		return "(%s)" % esc
	var hex_parts: PackedStringArray = PackedStringArray(["FEFF"])
	for i: int in range(text.length()):
		hex_parts.append(_unicode_to_utf16_hex(text.unicode_at(i)))
	return "<%s>" % "".join(hex_parts)


## Converts a Unicode codepoint into 4-digit (BMP) or 8-digit (surrogate pair) UTF-16BE hex.
static func _unicode_to_utf16_hex(cp: int) -> String:
	if cp <= 0xFFFF:
		return "%04X" % cp
	var adj: int = cp - 0x10000
	var hi: int = 0xD800 + ((adj >> 10) & 0x3FF)
	var lo: int = 0xDC00 + (adj & 0x3FF)
	return "%04X%04X" % [hi, lo]


## Wraps a FlateDecode-compressed byte buffer into a PDF stream object payload.
static func _make_flate_stream_obj(compressed: PackedByteArray, raw_len: int) -> PackedByteArray:
	var dict_str: String = (
		"<< /Length %d /Length1 %d /Filter /FlateDecode >>\nstream\n"
		% [compressed.size(), raw_len]
		if raw_len > 0
		else "<< /Length %d /Filter /FlateDecode >>\nstream\n" % compressed.size()
	)
	var out: PackedByteArray = dict_str.to_utf8_buffer()
	out.append_array(compressed)
	out.append_array("\nendstream".to_utf8_buffer())
	return out


## Compresses bytes using zlib RFC 1950 (PDF `/FlateDecode`).
static func _compress_flate(raw: PackedByteArray) -> PackedByteArray:
	return raw.compress(FileAccess.COMPRESSION_DEFLATE)


## Loads, parses, and caches a bundled monospace TrueType font for `style`.
static func _load_font_data(style: String) -> Dictionary:
	_font_cache_mutex.lock()
	if _font_cache.has(style):
		var cached: Dictionary = _font_cache[style]
		_font_cache_mutex.unlock()
		return cached
	_font_cache_mutex.unlock()
	var path: String = str(FONT_PATHS.get(style, FONT_PATHS["regular"]))
	var raw_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if raw_bytes.is_empty():
		return {}
	var parsed: Dictionary = _parse_ttf_metrics(raw_bytes)
	if parsed.is_empty():
		return {}
	parsed["raw_length"] = raw_bytes.size()
	parsed["compressed_ttf"] = _compress_flate(raw_bytes)
	_font_cache_mutex.lock()
	if _font_cache.has(style):
		var existing: Dictionary = _font_cache[style]
		_font_cache_mutex.unlock()
		return existing
	_font_cache[style] = parsed
	_font_cache_mutex.unlock()
	return parsed


## Parses TTF `head`, `hhea`, `hmtx`, and `cmap` (format 4) tables into PDF font metrics.
static func _parse_ttf_metrics(data: PackedByteArray) -> Dictionary:
	if data.size() < 12:
		return {}
	var num_tables: int = _u16(data, 4)
	var tables: Dictionary = {}
	for i: int in range(num_tables):
		var rec: int = 12 + i * 16
		if rec + 16 > data.size():
			break
		var tag: String = data.slice(rec, rec + 4).get_string_from_ascii()
		tables[tag] = [_u32(data, rec + 8), _u32(data, rec + 12)]
	if not tables.has("head") or not tables.has("hhea") or not tables.has("cmap"):
		return {}
	var head_off: int = int((tables["head"] as Array)[0])
	var upm: int = maxi(1, _u16(data, head_off + 18))
	var scale: float = 1000.0 / float(upm)
	var bbox: Array[int] = [
		int(roundf(float(_s16(data, head_off + 36)) * scale)),
		int(roundf(float(_s16(data, head_off + 38)) * scale)),
		int(roundf(float(_s16(data, head_off + 40)) * scale)),
		int(roundf(float(_s16(data, head_off + 42)) * scale))
	]
	var hhea_off: int = int((tables["hhea"] as Array)[0])
	var ascent: int = int(roundf(float(_s16(data, hhea_off + 4)) * scale))
	var descent: int = int(roundf(float(_s16(data, hhea_off + 6)) * scale))
	var num_hmetrics: int = maxi(1, _u16(data, hhea_off + 34))
	var cmap_off: int = int((tables["cmap"] as Array)[0])
	var cmap: Dictionary = _parse_cmap_format4(data, cmap_off)
	var dw: int = DEFAULT_DW
	if tables.has("hmtx"):
		var hmtx_off: int = int((tables["hmtx"] as Array)[0])
		var gid_a: int = int(cmap.get(0x41, 0))
		var metric_idx: int = mini(gid_a, num_hmetrics - 1)
		var adv_a: int = _u16(data, hmtx_off + metric_idx * 4)
		if adv_a > 0:
			dw = int(roundf(float(adv_a) * scale))
	return {
		"upm": upm,
		"bbox": bbox,
		"ascent": ascent,
		"descent": descent,
		"dw": dw,
		"cmap": cmap
	}


## Parses Windows Unicode BMP `cmap` format 4 subtable into a `{codepoint: gid}` dictionary.
static func _parse_cmap_format4(data: PackedByteArray, cmap_off: int) -> Dictionary:
	var cmap: Dictionary = {}
	var num_sub: int = _u16(data, cmap_off + 2)
	var f4_off: int = -1
	for i: int in range(num_sub):
		var rec: int = cmap_off + 4 + i * 8
		var pid: int = _u16(data, rec)
		var eid: int = _u16(data, rec + 2)
		var sub_off: int = _u32(data, rec + 4)
		var abs_sub: int = cmap_off + sub_off
		if abs_sub + 14 > data.size():
			continue
		var fmt: int = _u16(data, abs_sub)
		if fmt == 4 and ((pid == 3 and eid == 1) or pid == 0):
			f4_off = abs_sub
			if pid == 3 and eid == 1:
				break
	if f4_off < 0:
		return cmap
	var seg_count: int = _u16(data, f4_off + 6) / 2
	var end_base: int = f4_off + 14
	var start_base: int = end_base + seg_count * 2 + 2
	var delta_base: int = start_base + seg_count * 2
	var range_base: int = delta_base + seg_count * 2
	for s: int in range(seg_count):
		var end_c: int = _u16(data, end_base + s * 2)
		var start_c: int = _u16(data, start_base + s * 2)
		if start_c == 0xFFFF and end_c == 0xFFFF:
			break
		var id_delta: int = _s16(data, delta_base + s * 2)
		var id_ro: int = _u16(data, range_base + s * 2)
		for cp: int in range(start_c, end_c + 1):
			var gid: int = 0
			if id_ro == 0:
				gid = (cp + id_delta) & 0xFFFF
			else:
				var glyph_loc: int = range_base + s * 2 + id_ro + (cp - start_c) * 2
				if glyph_loc + 2 <= data.size():
					var raw_gid: int = _u16(data, glyph_loc)
					if raw_gid != 0:
						gid = (raw_gid + id_delta) & 0xFFFF
			if gid > 0:
				cmap[cp] = gid
	return cmap


## Reads an unsigned 16-bit big-endian integer from `data` at `off`.
static func _u16(data: PackedByteArray, off: int) -> int:
	return (int(data[off]) << 8) | int(data[off + 1])


## Reads a signed 16-bit big-endian integer from `data` at `off`.
static func _s16(data: PackedByteArray, off: int) -> int:
	var val: int = _u16(data, off)
	return val - 65536 if val >= 32768 else val


## Reads an unsigned 32-bit big-endian integer from `data` at `off`.
static func _u32(data: PackedByteArray, off: int) -> int:
	return (
		(int(data[off]) << 24)
		| (int(data[off + 1]) << 16)
		| (int(data[off + 2]) << 8)
		| int(data[off + 3])
	)
