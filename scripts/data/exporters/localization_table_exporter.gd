## Companion localization string table exporter emitting RFC 4180 UTF-8 CSV and GNU gettext PO.
class_name LocalizationTableExporter
extends RefCounted

## Supported companion localization table format identifiers.
const FMT_CSV: String = "csv"
const FMT_PO: String = "po"

## Canonical CSV column header for companion localization tables.
const CSV_HEADER: String = (
	"line_id,locale,node_id,seq_code,beat_uid,block_type,character,parenthetical,text"
)


## Normalizes a requested table format identifier to `"csv"` or `"po"`.
static func normalize_format(table_format: String) -> String:
	var low: String = table_format.strip_edges().to_lower()
	if low == FMT_PO or low == "gettext":
		return FMT_PO
	return FMT_CSV


## Returns the companion file extension (without leading dot) for `table_format`.
static func get_table_extension(table_format: String = FMT_CSV) -> String:
	if normalize_format(table_format) == FMT_PO:
		return "strings.po"
	return "strings.csv"


## Collects ordered localizable rows from a built `NarrativeExportModel` dictionary.
static func collect_rows(model: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var locale: String = str(model.get("language", "en")).strip_edges()
	if locale.is_empty():
		locale = "en"
	var beats_var: Variant = model.get("beats")
	if not (beats_var is Array):
		return rows
	for beat_var: Variant in (beats_var as Array):
		if not (beat_var is Dictionary):
			continue
		var beat: Dictionary = beat_var
		var node_id: String = str(beat.get("node_id", ""))
		var seq_code: String = str(beat.get("seq_code", ""))
		var beat_uid: String = str(beat.get("beat_uid", ""))
		var blocks_var: Variant = beat.get("blocks")
		if blocks_var is Array:
			for blk_var: Variant in (blocks_var as Array):
				if not (blk_var is Dictionary):
					continue
				var blk: Dictionary = blk_var
				var lid: String = str(blk.get("line_id", "")).strip_edges()
				if lid.is_empty():
					continue
				rows.append({
					"line_id": lid,
					"locale": locale,
					"node_id": node_id,
					"seq_code": seq_code,
					"beat_uid": beat_uid,
					"block_type": str(blk.get("type", "action")),
					"character": str(blk.get("character", "")).strip_edges(),
					"parenthetical": str(blk.get("parenthetical", "")).strip_edges(),
					"text": str(blk.get("text", "")).strip_edges()
				})
		var links_var: Variant = beat.get("links")
		if links_var is Array:
			var links: Array = links_var
			for idx: int in range(links.size()):
				var lnk_var: Variant = links[idx]
				if not (lnk_var is Dictionary):
					continue
				var lnk: Dictionary = lnk_var
				var lid: String = str(lnk.get("line_id", "")).strip_edges()
				if lid.is_empty():
					continue
				var label: String = str(lnk.get("label", "")).strip_edges()
				if label.is_empty():
					label = "Option %d" % (idx + 1)
				rows.append({
					"line_id": lid,
					"locale": locale,
					"node_id": node_id,
					"seq_code": seq_code,
					"beat_uid": beat_uid,
					"block_type": "choice",
					"character": "",
					"parenthetical": "",
					"text": label
				})
	return rows


## Exports a built `NarrativeExportModel` as a companion CSV or PO string table.
static func export_table(model: Dictionary, table_format: String = FMT_CSV) -> String:
	if normalize_format(table_format) == FMT_PO:
		return export_po(model)
	return export_csv(model)


## Exports a built `NarrativeExportModel` as an RFC 4180 UTF-8 CSV localization table.
static func export_csv(model: Dictionary) -> String:
	var lines: Array[String] = [CSV_HEADER]
	var rows: Array[Dictionary] = collect_rows(model)
	for row: Dictionary in rows:
		lines.append(_format_csv_row([
			str(row.get("line_id", "")),
			str(row.get("locale", "en")),
			str(row.get("node_id", "")),
			str(row.get("seq_code", "")),
			str(row.get("beat_uid", "")),
			str(row.get("block_type", "")),
			str(row.get("character", "")),
			str(row.get("parenthetical", "")),
			str(row.get("text", ""))
		]))
	return "\r\n".join(lines) + "\r\n"


## Exports a built `NarrativeExportModel` as a GNU gettext PO localization table.
static func export_po(model: Dictionary) -> String:
	var locale: String = str(model.get("language", "en")).strip_edges()
	if locale.is_empty():
		locale = "en"
	var proj_var: Variant = model.get("project")
	var proj: Dictionary = proj_var if proj_var is Dictionary else {}
	var proj_title: String = _escape_po_string(
		str(proj.get("title", "KGB Agent")).strip_edges()
	)
	var lines: Array[String] = [
		"msgid \"\"",
		"msgstr \"\"",
		"\"Project-Id-Version: %s\\n\"" % proj_title,
		"\"Language: %s\\n\"" % _escape_po_string(locale),
		"\"MIME-Version: 1.0\\n\"",
		"\"Content-Type: text/plain; charset=UTF-8\\n\"",
		"\"Content-Transfer-Encoding: 8bit\\n\"",
		""
	]
	var rows: Array[Dictionary] = collect_rows(model)
	for row: Dictionary in rows:
		var lid: String = str(row.get("line_id", ""))
		var row_loc: String = str(row.get("locale", locale))
		var nid: String = str(row.get("node_id", ""))
		var seq_c: String = str(row.get("seq_code", ""))
		var buid: String = str(row.get("beat_uid", ""))
		var btype: String = str(row.get("block_type", ""))
		var speaker: String = str(row.get("character", ""))
		var paren: String = str(row.get("parenthetical", ""))
		var txt: String = str(row.get("text", ""))
		lines.append(
			"#. locale: %s | node_id: %s | seq_code: %s | beat_uid: %s | block_type: %s"
			% [row_loc, nid, seq_c, buid, btype]
		)
		if not speaker.is_empty():
			lines.append("#. character: %s" % _sanitize_comment_line(speaker))
		if not paren.is_empty():
			lines.append("#. parenthetical: %s" % _sanitize_comment_line(paren))
		lines.append("#: %s:%s" % [nid, lid])
		lines.append("msgctxt \"%s\"" % _escape_po_string(lid))
		lines.append("msgid \"%s\"" % _escape_po_string(txt))
		lines.append("msgstr \"\"")
		lines.append("")
	return "\n".join(lines)


## Formats one RFC 4180 CSV row from an array of string fields.
static func _format_csv_row(fields: Array[String]) -> String:
	var escaped: PackedStringArray = PackedStringArray()
	for field: String in fields:
		escaped.append(_csv_escape(field))
	return ",".join(escaped)


## Escapes one string field according to RFC 4180.
static func _csv_escape(value: String) -> String:
	if value.contains(",") or value.contains("\"") or value.contains("\n") or value.contains("\r"):
		return "\"" + value.replace("\"", "\"\"") + "\""
	return value


## Escapes special characters for GNU gettext PO quoted strings.
static func _escape_po_string(text: String) -> String:
	var s: String = text.replace("\\", "\\\\")
	s = s.replace("\"", "\\\"")
	s = s.replace("\r\n", "\\n").replace("\n", "\\n").replace("\r", "\\r")
	s = s.replace("\t", "\\t")
	return s


## Collapses newlines for single-line PO extracted comments.
static func _sanitize_comment_line(text: String) -> String:
	return text.replace("\r\n", " ").replace("\n", " ").replace("\r", " ").strip_edges()
