## Shared bounded per-frame HTTPClient polling and chunk-draining helper for AI streaming clients.
class_name HttpStreamHelper
extends RefCounted

## Maximum wall-clock time spent polling or draining a stream within a single frame (4 ms).
const MAX_FRAME_BUDGET_USEC: int = 4000

## Maximum number of response body chunks drained from an HTTPClient within a single frame.
const MAX_CHUNKS_PER_FRAME: int = 64

## Maximum synchronous connection-handshake poll iterations per frame.
const MAX_CONNECT_POLLS_PER_FRAME: int = 8


## Computes a monotonic microsecond deadline for the current frame using `Time.get_ticks_usec()`.
static func create_deadline_usec(budget_usec: int = MAX_FRAME_BUDGET_USEC) -> int:
	return Time.get_ticks_usec() + maxi(budget_usec, 0)


## Advances an HTTPClient through synchronous `STATUS_RESOLVING` / `STATUS_CONNECTING` transitions
## within `deadline_usec`. Stops immediately if status stops advancing to avoid busy-waiting.
static func advance_connecting(
	client: HTTPClient,
	deadline_usec: int,
	max_polls: int = MAX_CONNECT_POLLS_PER_FRAME
) -> HTTPClient.Status:
	var polls: int = 0
	var prev_status: HTTPClient.Status = client.get_status()
	while polls < max_polls and Time.get_ticks_usec() < deadline_usec:
		var poll_err: Error = client.poll()
		polls += 1
		var status: HTTPClient.Status = client.get_status()
		if poll_err != OK:
			return status
		if status != HTTPClient.STATUS_RESOLVING and status != HTTPClient.STATUS_CONNECTING:
			return status
		if status == prev_status:
			return status
		prev_status = status
	return client.get_status()


## Polls an HTTPClient once (e.g. immediately after dispatching a request) and returns its status.
static func poll_once(client: HTTPClient) -> HTTPClient.Status:
	client.poll()
	return client.get_status()


## Drains up to `max_chunks` immediately available body chunks while `STATUS_BODY` holds and
## `Time.get_ticks_usec() < deadline_usec`. Calls `on_chunk.call(chunk)` for each non-empty chunk
## and halts immediately if `on_chunk` returns `false`.
static func drain_body_chunks(
	client: HTTPClient,
	on_chunk: Callable,
	deadline_usec: int,
	max_chunks: int = MAX_CHUNKS_PER_FRAME
) -> int:
	var chunks_read: int = 0
	while chunks_read < max_chunks and Time.get_ticks_usec() < deadline_usec:
		if client.get_status() != HTTPClient.STATUS_BODY:
			break
		var chunk: PackedByteArray = client.read_response_body_chunk()
		if chunk.size() == 0:
			break
		chunks_read += 1
		var should_continue: Variant = on_chunk.call(chunk)
		if should_continue is bool and not bool(should_continue):
			break
		if client.get_status() != HTTPClient.STATUS_BODY:
			break
		var poll_err: Error = client.poll()
		if poll_err != OK:
			break
	return chunks_read
