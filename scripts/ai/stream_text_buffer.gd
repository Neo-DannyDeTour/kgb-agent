## Shared O(1)-amortized streaming text accumulator backed by PackedStringArray.
class_name StreamTextBuffer
extends RefCounted

## Queued non-empty text chunks awaiting a single-pass join.
var _chunks: PackedStringArray = PackedStringArray()

## Cached joined string when materialized via `to_text()` or `set_text()`.
var _joined_cache: String = ""

## Whether `_joined_cache` currently reflects all chunks in `_chunks`.
var _cache_valid: bool = true

## Total character length across all accumulated chunks.
var _total_length: int = 0


## Appends a text chunk in O(1) amortized time without copying prior text.
func append(text: String) -> void:
	if text.is_empty():
		return
	_chunks.append(text)
	_total_length += text.length()
	_cache_valid = false


## Returns true when no characters have been accumulated (O(1)).
func is_empty() -> bool:
	return _total_length == 0


## Returns the total accumulated character count in O(1) time without joining.
func length() -> int:
	return _total_length


## Resets all accumulated chunks and cached state in O(1) time.
func clear() -> void:
	_chunks.clear()
	_joined_cache = ""
	_cache_valid = true
	_total_length = 0


## Replaces accumulated contents with `text` and marks the joined cache valid.
func set_text(text: String) -> void:
	_chunks.clear()
	if text.is_empty():
		_joined_cache = ""
		_cache_valid = true
		_total_length = 0
		return
	_chunks.append(text)
	_joined_cache = text
	_cache_valid = true
	_total_length = text.length()


## Returns the joined text via a single-pass `"".join(...)`, caching for O(1) repeat reads.
func to_text() -> String:
	if _cache_valid:
		return _joined_cache
	if _chunks.is_empty():
		_joined_cache = ""
		_cache_valid = true
		return ""
	if _chunks.size() == 1:
		_joined_cache = _chunks[0]
		_cache_valid = true
		return _joined_cache
	_joined_cache = "".join(_chunks)
	_chunks.clear()
	_chunks.append(_joined_cache)
	_cache_valid = true
	return _joined_cache


## Joins all accumulated chunks in a single pass, clears the buffer, and returns the text.
func take_text() -> String:
	if _total_length == 0:
		return ""
	var text: String = ""
	if _cache_valid:
		text = _joined_cache
	elif _chunks.size() == 1:
		text = _chunks[0]
	else:
		text = "".join(_chunks)
	clear()
	return text
