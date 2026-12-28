## Stateful streaming filter and static sanitizer for inline `<think>...</think>` reasoning blocks.
class_name ReasoningStreamFilter
extends RefCounted

## Emitted once per stream the first time an opening `<think>` tag is detected.
signal thinking_started

## Shared O(1)-amortized streaming text accumulator preload.
const StreamTextBufferCls = preload("res://scripts/ai/stream_text_buffer.gd")

## Opening reasoning tag (matched case-insensitively).
const OPEN_TAG: String = "<think>"

## Closing reasoning tag (matched case-insensitively).
const CLOSE_TAG: String = "</think>"

## True while currently consuming text inside an open `<think>` block.
var _in_think: bool = false

## True once `<think>` has been observed in the current stream.
var _saw_think: bool = false

## True once any visible non-empty text has been emitted in the current stream.
var _has_emitted_visible: bool = false

## True immediately after closing a leading `<think>` block to trim leading blank lines.
var _strip_leading_ws: bool = false

## Unprocessed text or held-back partial tag prefix at chunk boundaries.
var _pending: String = ""

## Buffered text inside an unclosed `<think>` block (discarded on `</think>`, recovered on EOF).
var _think_buffer: StreamTextBufferCls = StreamTextBufferCls.new()


## Resets all streaming state and buffers for a new generation turn.
func reset() -> void:
	_in_think = false
	_saw_think = false
	_has_emitted_visible = false
	_strip_leading_ws = false
	_pending = ""
	_think_buffer.clear()


## Returns true if an opening `<think>` tag has been seen in the current stream.
func has_seen_thinking() -> bool:
	return _saw_think


## Returns true if the filter is currently inside an unclosed `<think>` block.
func is_in_thinking() -> bool:
	return _in_think


## Feeds an incoming text chunk and returns only visible prose safe to display and persist.
func push(chunk: String) -> String:
	if chunk.is_empty():
		return ""
	_pending += chunk
	var visible: String = ""

	while not _pending.is_empty():
		if _in_think:
			var close_idx: int = _pending.findn(CLOSE_TAG)
			if close_idx >= 0:
				_think_buffer.clear()
				_pending = _pending.substr(close_idx + CLOSE_TAG.length())
				_in_think = false
				if not _has_emitted_visible:
					_strip_leading_ws = true
				continue
			var close_keep: int = _partial_suffix_len(_pending, CLOSE_TAG)
			var discard_len: int = _pending.length() - close_keep
			if discard_len > 0:
				_think_buffer.append(_pending.substr(0, discard_len))
				_pending = _pending.substr(discard_len)
			break

		var open_idx: int = _pending.findn(OPEN_TAG)
		if open_idx >= 0:
			if open_idx > 0:
				visible += _emit_visible_segment(_pending.substr(0, open_idx))
			_pending = _pending.substr(open_idx + OPEN_TAG.length())
			_in_think = true
			if not _saw_think:
				_saw_think = true
				thinking_started.emit()
			continue

		var open_keep: int = _partial_suffix_len(_pending, OPEN_TAG)
		var emit_len: int = _pending.length() - open_keep
		if emit_len > 0:
			visible += _emit_visible_segment(_pending.substr(0, emit_len))
			_pending = _pending.substr(emit_len)
		break

	return visible


## Flushes trailing buffered text at stream completion or abort and resets state.
## When `recover_unclosed` is true, prose inside an unclosed `<think>` tag is recovered
## without the malformed tag so visible output is never silently lost.
func flush(recover_unclosed: bool = true) -> String:
	var out: String = ""
	if _in_think:
		if recover_unclosed:
			if not _pending.is_empty():
				_think_buffer.append(_pending)
			var recovered: String = _think_buffer.take_text()
			if not _has_emitted_visible:
				recovered = _trim_leading_ws(recovered)
			out = recovered
	elif not _pending.is_empty():
		out = _emit_visible_segment(_pending)
	reset()
	return out


## Returns true if `text` contains any `<think>` or `</think>` tag (case-insensitive).
static func has_think_tags(text: String) -> bool:
	return text.findn(OPEN_TAG) >= 0 or text.findn(CLOSE_TAG) >= 0


## Counts `<think>` reasoning blocks (or orphaned closing tags) present in `text`.
static func count_think_blocks(text: String) -> int:
	if not has_think_tags(text):
		return 0
	var count: int = 0
	var pos: int = 0
	var text_len: int = text.length()
	while pos < text_len:
		var open_idx: int = text.findn(OPEN_TAG, pos)
		var close_idx: int = text.findn(CLOSE_TAG, pos)
		if open_idx < 0 and close_idx < 0:
			break
		if open_idx >= 0 and (close_idx < 0 or open_idx < close_idx):
			count += 1
			var match_close: int = text.findn(CLOSE_TAG, open_idx + OPEN_TAG.length())
			if match_close >= 0:
				pos = match_close + CLOSE_TAG.length()
			else:
				pos = open_idx + OPEN_TAG.length()
		else:
			count += 1
			pos = close_idx + CLOSE_TAG.length()
	return count


## Deterministically strips `<think>...</think>` blocks and orphaned think tags from `text`.
## Preserves clean text idempotently when no think tags are present.
static func strip_think_blocks(text: String) -> String:
	if not has_think_tags(text):
		return text
	var parts: PackedStringArray = PackedStringArray()
	var pos: int = 0
	var text_len: int = text.length()
	var has_non_ws_output: bool = false
	var stripped_leading: bool = false

	while pos < text_len:
		var open_idx: int = text.findn(OPEN_TAG, pos)
		var close_idx: int = text.findn(CLOSE_TAG, pos)
		if open_idx < 0 and close_idx < 0:
			var tail_seg: String = text.substr(pos)
			parts.append(tail_seg)
			if not has_non_ws_output and not tail_seg.strip_edges().is_empty():
				has_non_ws_output = true
			break
		if open_idx >= 0 and (close_idx < 0 or open_idx < close_idx):
			if open_idx > pos:
				var before_open: String = text.substr(pos, open_idx - pos)
				parts.append(before_open)
				if not has_non_ws_output and not before_open.strip_edges().is_empty():
					has_non_ws_output = true
			var match_close: int = text.findn(CLOSE_TAG, open_idx + OPEN_TAG.length())
			if match_close >= 0:
				if not has_non_ws_output:
					stripped_leading = true
				pos = match_close + CLOSE_TAG.length()
			else:
				if not has_non_ws_output:
					stripped_leading = true
				pos = open_idx + OPEN_TAG.length()
		else:
			if close_idx > pos:
				var before_close: String = text.substr(pos, close_idx - pos)
				parts.append(before_close)
				if not has_non_ws_output and not before_close.strip_edges().is_empty():
					has_non_ws_output = true
			if not has_non_ws_output:
				stripped_leading = true
			pos = close_idx + CLOSE_TAG.length()

	var out: String = "".join(parts)
	if stripped_leading:
		out = _trim_leading_ws(out)
	return out


## Applies leading whitespace trimming after a leading `<think>` block and marks visible output.
func _emit_visible_segment(segment: String) -> String:
	var out: String = segment
	if _strip_leading_ws:
		out = _trim_leading_ws(out)
		if not out.is_empty():
			_strip_leading_ws = false
	if not out.is_empty():
		_has_emitted_visible = true
	return out


## Strips leading spaces, tabs, and newlines without altering trailing whitespace.
static func _trim_leading_ws(text: String) -> String:
	var idx: int = 0
	var n: int = text.length()
	while idx < n:
		var ch: String = text.substr(idx, 1)
		if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
			idx += 1
		else:
			break
	return text.substr(idx)


## Returns the longest suffix length of `text` matching a proper prefix of ASCII `tag`.
static func _partial_suffix_len(text: String, tag: String) -> int:
	var max_len: int = mini(text.length(), tag.length() - 1)
	for candidate_len: int in range(max_len, 0, -1):
		var suffix: String = text.substr(text.length() - candidate_len, candidate_len)
		if suffix.to_lower() == tag.substr(0, candidate_len):
			return candidate_len
	return 0
