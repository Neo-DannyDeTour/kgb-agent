## Headless regression test for BeatStudioTab 60 ms token batching across all streaming modes.
extends SceneTree

var _ran: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _ran:
		return true
	_ran = true
	print("=== BeatStudioTab Token Batching Regression Test ===")
	_test_timer_and_story_batching()
	_test_pitch_batching_and_finish()
	_test_recap_batching_and_chapter_switch()
	_test_stop_error_repair_and_exit_tree_cleanup()
	print("=== Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % msg)
	else:
		_failures += 1
		printerr("[FAIL] %s" % msg)


func _make_tab() -> Node:
	var packed: PackedScene = ResourceLoader.load("res://scenes/tabs/beat_studio_tab.tscn")
	var tab: Node = packed.instantiate()
	root.add_child(tab)
	return tab


func _free_tab(tab: Node) -> void:
	if tab.get_parent() != null:
		tab.get_parent().remove_child(tab)
	tab.free()


func _test_timer_and_story_batching() -> void:
	var tab: Node = _make_tab()
	var story_out: TextEdit = tab.find_child("StoryOutput", true, false) as TextEdit
	var flush_timer: Timer = tab.get(&"_ai_flush_timer") as Timer
	var edit_timer: Timer = tab.get(&"_story_edit_timer") as Timer
	_check(
		flush_timer != null
		and flush_timer.one_shot
		and is_equal_approx(flush_timer.wait_time, 0.06)
		and flush_timer.timeout.is_connected(Callable(tab, &"_flush_pending_ai_tokens")),
		"BeatStudioTab initializes one-shot 0.06s _ai_flush_timer connected to _flush_pending_ai_tokens"
	)

	tab.call(&"_on_generation_started", "story")
	_check(
		story_out.text.is_empty() and flush_timer.is_stopped(),
		"_on_generation_started('story') clears StoryOutput and stops _ai_flush_timer"
	)

	tab.call(&"_on_token_received", "Line 1 ")
	tab.call(&"_on_token_received", "continues.\n")
	tab.call(&"_on_token_received", "Line 2 ")
	_check(
		not flush_timer.is_stopped()
		and story_out.text.is_empty()
		and str(tab.get(&"_ai_pending_tokens")) == "Line 1 continues.\nLine 2 ",
		"Story mode buffers multiple tokens without immediate StoryOutput writes"
	)

	tab.call(&"_flush_pending_ai_tokens")
	_check(
		flush_timer.is_stopped()
		and story_out.text == "Line 1 continues.\nLine 2 "
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
		and not bool(tab.get(&"_story_dirty"))
		and (edit_timer == null or edit_timer.is_stopped()),
		"First story flush appends coalesced delta without triggering manual edit dirty state"
	)

	tab.call(&"_on_token_received", "<think>hidden</think>")
	tab.call(&"_on_token_received", "Tail.")
	_check(
		not flush_timer.is_stopped() and story_out.text == "Line 1 continues.\nLine 2 ",
		"Second story batch buffers until flush or finish"
	)

	tab.call(&"_on_generation_finished", "")
	_check(
		flush_timer.is_stopped()
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
		and story_out.text == "Line 1 continues.\nLine 2 Tail."
		and str(tab.get(&"_story_text")) == "Line 1 continues.\nLine 2 Tail.",
		"_on_generation_finished flushes remaining story tokens and strips think blocks"
	)
	_free_tab(tab)


func _test_pitch_batching_and_finish() -> void:
	var tab: Node = _make_tab()
	var story_out: TextEdit = tab.find_child("StoryOutput", true, false) as TextEdit
	var flush_timer: Timer = tab.get(&"_ai_flush_timer") as Timer

	tab.call(&"_on_generation_started", "pitch")
	tab.call(&"_on_token_received", "Pitch A\n")
	tab.call(&"_on_token_received", "Pitch B")
	_check(
		not flush_timer.is_stopped() and story_out.text.is_empty(),
		"Pitch mode batches tokens without immediate StoryOutput mutation"
	)

	tab.call(&"_on_generation_finished", "")
	var ch: Dictionary = tab.call(&"_get_active_chapter")
	_check(
		story_out.text == "Pitch A\nPitch B"
		and str(ch.get("pitch_text", "")) == "Pitch A\nPitch B"
		and flush_timer.is_stopped(),
		"Pitch mode flushes remainder on finish and persists pitch_text"
	)
	_free_tab(tab)


func _test_recap_batching_and_chapter_switch() -> void:
	var tab: Node = _make_tab()
	var cont_ui: Dictionary = tab.get(&"_continuity_ui") as Dictionary
	var recap_edit: TextEdit = cont_ui.get("recap_edit") as TextEdit
	var flush_timer: Timer = tab.get(&"_ai_flush_timer") as Timer
	var ch: Dictionary = tab.call(&"_get_active_chapter")
	var ch_id: String = str(ch.get("id", ""))

	recap_edit.text = "Stale recap text"
	tab.set(&"_recap_stream_chapter_id", ch_id)
	tab.call(&"_on_generation_started", "recap")
	_check(
		recap_edit.text.is_empty() and flush_timer.is_stopped(),
		"_on_generation_started('recap') clears active chapter recap_edit once"
	)

	tab.call(&"_on_token_received", "  <think>plan</think>Chapter ")
	tab.call(&"_on_token_received", "summary ")
	_check(
		not flush_timer.is_stopped() and recap_edit.text.is_empty(),
		"Recap mode buffers tokens without mutating recap_edit per token"
	)

	tab.call(&"_flush_pending_ai_tokens")
	_check(
		recap_edit.text == "  <think>plan</think>Chapter summary "
		and flush_timer.is_stopped()
		and str(tab.get(&"_ai_pending_tokens")).is_empty(),
		"Recap flush appends delta incrementally via insert_text"
	)

	tab.set(&"_recap_stream_chapter_id", "different_chapter_id")
	tab.call(&"_on_token_received", "part 2.")
	tab.call(&"_flush_pending_ai_tokens")
	_check(
		recap_edit.text == "  <think>plan</think>Chapter summary "
		and str(tab.get(&"_recap_stream_buffer")) == "  <think>plan</think>Chapter summary part 2.",
		"Recap flush skips recap_edit when active chapter does not match _recap_stream_chapter_id"
	)

	tab.set(&"_recap_stream_chapter_id", ch_id)
	tab.call(&"_on_token_received", " Done.  ")
	tab.call(&"_on_generation_finished", "")
	_check(
		recap_edit.text == "Chapter summary part 2. Done."
		and str(ch.get("continuity_summary", "")) == "Chapter summary part 2. Done."
		and flush_timer.is_stopped(),
		"Recap finish flushes remainder, strips think blocks, and saves trimmed summary"
	)
	_free_tab(tab)


func _test_stop_error_repair_and_exit_tree_cleanup() -> void:
	var tab: Node = _make_tab()
	var story_out: TextEdit = tab.find_child("StoryOutput", true, false) as TextEdit
	var flush_timer: Timer = tab.get(&"_ai_flush_timer") as Timer

	tab.set(&"_story_stream_snapshot", "Pre-stream snapshot")
	tab.set(&"_has_stream_snapshot", true)
	tab.call(&"_on_generation_started", "story")
	tab.call(&"_on_token_received", "Unflushed token")
	tab.call(&"_on_stop_pressed")
	var after_stop_ok: bool = (
		flush_timer.is_stopped()
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
		and story_out.text == "Pre-stream snapshot"
	)
	tab.call(&"_flush_pending_ai_tokens")
	_check(
		after_stop_ok and story_out.text == "Pre-stream snapshot",
		"_on_stop_pressed stops timer, clears pending tokens, and restores snapshot"
	)

	tab.set(&"_repair_stream_active", true)
	tab.set(&"_repair_backup_text", "Repair backup text")
	tab.call(&"_on_generation_started", "repair_treatment")
	tab.call(&"_on_token_received", "Broken repair delta")
	_check(
		not flush_timer.is_stopped() and story_out.text.is_empty(),
		"Repair mode buffers tokens without immediate StoryOutput writes"
	)
	tab.call(&"_on_generation_error", "simulated error")
	var after_err_ok: bool = (
		flush_timer.is_stopped()
		and str(tab.get(&"_ai_pending_tokens")).is_empty()
		and story_out.text == "Repair backup text"
	)
	tab.call(&"_flush_pending_ai_tokens")
	_check(
		after_err_ok and story_out.text == "Repair backup text",
		"_on_generation_error stops timer, clears pending tokens, and restores repair backup"
	)

	tab.call(&"_on_generation_started", "story")
	tab.call(&"_on_token_received", "Exiting token")
	root.remove_child(tab)
	_check(
		flush_timer.is_stopped() and str(tab.get(&"_ai_pending_tokens")).is_empty(),
		"_exit_tree stops _ai_flush_timer and clears pending token buffer"
	)
	tab.free()
