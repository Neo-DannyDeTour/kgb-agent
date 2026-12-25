## Incremental UTF-8 byte buffer that preserves multi-byte characters across TCP chunks.
class_name Utf8LineBuffer
extends RefCounted

## Trailing incomplete UTF-8 bytes held until the next chunk arrives.
var _pending_bytes: PackedByteArray = PackedByteArray()

## Decoded UTF-8 text buffered until a newline delimiter arrives.
var _line_buffer: String = ""


## Resets all buffered bytes and partial line text.
func clear() -> void:
	_pending_bytes.clear()
	_line_buffer = ""


## Appends a raw TCP chunk, decodes complete UTF-8 sequences, and returns complete lines.
func push_chunk(chunk: PackedByteArray) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if chunk.is_empty():
		return lines

	_pending_bytes.append_array(chunk)
	var valid_len: int = _find_complete_utf8_len(_pending_bytes)
	if valid_len > 0:
		var complete_bytes: PackedByteArray = _pending_bytes.slice(0, valid_len)
		if valid_len == _pending_bytes.size():
			_pending_bytes.clear()
		else:
			_pending_bytes = _pending_bytes.slice(valid_len)
		_line_buffer += complete_bytes.get_string_from_utf8().replace("\r\n", "\n")

	return _extract_complete_lines()


## Flushes any remaining buffered bytes and non-newline trailing text at EOF.
func flush() -> PackedStringArray:
	if not _pending_bytes.is_empty():
		_line_buffer += _pending_bytes.get_string_from_utf8().replace("\r\n", "\n")
		_pending_bytes.clear()

	var lines: PackedStringArray = _extract_complete_lines()
	if not _line_buffer.is_empty():
		var tail: String = _line_buffer
		if tail.ends_with("\r"):
			tail = tail.left(tail.length() - 1)
		lines.append(tail)
		_line_buffer = ""
	return lines


## Extracts all newline-terminated lines currently buffered, normalizing trailing CR.
func _extract_complete_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var cursor: int = 0
	var nl_pos: int = _line_buffer.find("\n", cursor)
	while nl_pos != -1:
		var line_len: int = nl_pos - cursor
		if line_len > 0 and _line_buffer.unicode_at(nl_pos - 1) == 13:
			line_len -= 1
		lines.append(_line_buffer.substr(cursor, line_len))
		cursor = nl_pos + 1
		nl_pos = _line_buffer.find("\n", cursor)
	if cursor > 0:
		_line_buffer = _line_buffer.substr(cursor) if cursor < _line_buffer.length() else ""
	return lines


## Returns the longest byte prefix length ending on a complete UTF-8 character boundary.
static func _find_complete_utf8_len(bytes: PackedByteArray) -> int:
	var total: int = bytes.size()
	if total == 0:
		return 0

	var idx: int = total - 1
	while idx >= 0 and (total - 1 - idx) < 3 and (bytes[idx] & 0xC0) == 0x80:
		idx -= 1

	if idx < 0:
		return total

	var lead: int = bytes[idx]
	var expected_len: int = _utf8_sequence_len(lead)
	var available_len: int = total - idx
	if available_len < expected_len:
		return idx
	return total


## Returns expected UTF-8 byte length for a leading byte (1 for ASCII or invalid bytes).
static func _utf8_sequence_len(lead: int) -> int:
	if (lead & 0x80) == 0x00:
		return 1
	if (lead & 0xE0) == 0xC0:
		return 2
	if (lead & 0xF0) == 0xE0:
		return 3
	if (lead & 0xF8) == 0xF0:
		return 4
	return 1
