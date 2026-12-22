## Wave 1C video visibility and timeline playhead overlay checks.
extends RefCounted

## Minimal VideoStreamPlayback stub for deterministic headless playback tests without MP4 files.
class _StubPlayback extends VideoStreamPlayback:
	var _playing: bool = false
	var _paused: bool = false
	var _pos: float = 0.0
	var _tex: ImageTexture = null

	func _play() -> void:
		_playing = true

	func _stop() -> void:
		_playing = false
		_pos = 0.0

	func _is_playing() -> bool:
		return _playing

	func _set_paused(p: bool) -> void:
		_paused = p

	func _is_paused() -> bool:
		return _paused

	func _get_length() -> float:
		return 60.0

	func _get_playback_position() -> float:
		return _pos

	func _seek(time: float) -> void:
		_pos = time

	func _update(delta: float) -> void:
		if _playing and not _paused:
			_pos += delta

	func _get_texture() -> Texture2D:
		if _tex == null:
			var img: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
			_tex = ImageTexture.create_from_image(img)
		return _tex

	func _get_channels() -> int:
		return 0

	func _get_mix_rate() -> int:
		return 44100


## Minimal VideoStream stub instantiating `_StubPlayback`.
class _StubStream extends VideoStream:
	func _instantiate_playback() -> VideoStreamPlayback:
		return _StubPlayback.new()


## Verifies MainController idle startup, VideoClipPlayer visibility gating, and duration cache.
static func run_visibility_and_timeline_checks(root: Node, check_fn: Callable) -> void:
	_test_main_visibility_gating(root, check_fn)
	_test_timeline_overlay_and_cache(root, check_fn)


## Verifies startup idle players, tab/sub-view auto-pause/resume, and manual pause preservation.
static func _test_main_visibility_gating(root: Node, check_fn: Callable) -> void:
	var main_res: Resource = ResourceLoader.load("res://scenes/main.tscn")
	if not (main_res is PackedScene):
		check_fn.call(false, "main.tscn failed to load for visibility gating test")
		return
	var main_packed: PackedScene = main_res
	var main_ctrl: Control = main_packed.instantiate() as Control
	root.add_child(main_ctrl)
	var tab_c: TabContainer = (
		main_ctrl.get_node("RootVBox/ContentMargin/TabContainer") as TabContainer
	)
	var lib_tab: Control = tab_c.get_child(4) as Control
	var cat_path: String = (
		"MainVBox/SubViewTabs/CatalogView/CatalogSplit/DetailScroll/DetailVBox/VideoClipPlayer"
	)
	var tl_path: String = "MainVBox/SubViewTabs/TimelineView/MainSplit/LeftVideoPane/VideoClipPlayer"
	var cat_player: Control = lib_tab.get_node_or_null(cat_path) as Control
	var tl_player: Control = lib_tab.get_node_or_null(tl_path) as Control

	if cat_player == null:
		check_fn.call(
			true,
			"Startup on TAB_PROJECTS keeps Catalog VideoClipPlayer unmounted (lazy placeholder)"
		)
		check_fn.call(
			tl_player == null,
			"Startup on TAB_PROJECTS keeps Timeline VideoClipPlayer unmounted (lazy placeholder)"
		)
		main_ctrl.call(&"select_tab", 4)
		lib_tab = tab_c.get_child(4) as Control
		cat_player = lib_tab.get_node(cat_path) as Control
		tl_player = lib_tab.get_node(tl_path) as Control
		main_ctrl.call(&"select_tab", 0)
	else:
		var init_cat_vsp: VideoStreamPlayer = cat_player.get_node(
			"MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer"
		) as VideoStreamPlayer
		var init_tl_vsp: VideoStreamPlayer = tl_player.get_node(
			"MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer"
		) as VideoStreamPlayer
		check_fn.call(
			not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing()
			and init_cat_vsp.stream == null and bool(lib_tab.get(&"_pending_clip_load")),
			"Startup on TAB_PROJECTS keeps Catalog VideoClipPlayer idle with deferred Beat 1 load"
		)
		check_fn.call(
			not bool(tl_player.call(&"is_playing")) and not tl_player.is_processing()
			and init_tl_vsp.stream == null,
			"Startup on TAB_PROJECTS keeps Timeline VideoClipPlayer idle with no stream"
		)

	var cat_vsp: VideoStreamPlayer = cat_player.get_node(
		"MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer"
	) as VideoStreamPlayer

	# Hidden play() defers autoplay without starting _process().
	cat_vsp.stream = _StubStream.new()
	cat_player.call(&"play")
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing()
		and bool(cat_player.get(&"_pending_autoplay")),
		"Hidden VideoClipPlayer.play() defers playback and disables _process()"
	)

	# Forcing _process() while hidden pauses and disables processing.
	cat_player.set_process(true)
	cat_player.call(&"_process", 0.016)
	check_fn.call(
		not cat_player.is_processing(),
		"Hidden VideoClipPlayer._process() immediately disables processing"
	)

	# Switching to TAB_55_BEATS flushes deferred Beat 1 load and triggers visibility.
	main_ctrl.call(&"select_tab", 4)
	check_fn.call(
		not bool(lib_tab.get(&"_pending_clip_load")),
		"Opening TAB_55_BEATS flushes deferred Beat 1 clip load"
	)

	# Attach stub stream while visible and verify play -> hide sub-view -> show sub-view.
	cat_vsp.stream = _StubStream.new()
	cat_player.call(&"play")
	check_fn.call(
		bool(cat_player.call(&"is_playing")) and cat_player.is_processing(),
		"Visible VideoClipPlayer.play() starts playback and _process()"
	)
	lib_tab.call(&"_switch_sub_view", 1)
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing()
		and bool(cat_player.get(&"_paused_by_visibility")),
		"Switching to Timeline sub-view pauses Catalog player on same frame"
	)
	lib_tab.call(&"_switch_sub_view", 0)
	check_fn.call(
		bool(cat_player.call(&"is_playing")) and cat_player.is_processing(),
		"Returning to Catalog sub-view auto-resumes visibility-paused player"
	)

	# Switching away from TAB_55_BEATS pauses and returning resumes.
	main_ctrl.call(&"select_tab", 0)
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing(),
		"Switching from TAB_55_BEATS to TAB_PROJECTS pauses player on same frame"
	)
	main_ctrl.call(&"select_tab", 4)
	check_fn.call(
		bool(cat_player.call(&"is_playing")) and cat_player.is_processing(),
		"Returning to TAB_55_BEATS auto-resumes visibility-paused player"
	)

	# Manual pause via Play/Pause button is preserved across hide -> show.
	cat_player.call(&"_on_play_pause_pressed")
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing(),
		"Manual pause via _on_play_pause_pressed() stops playback and _process()"
	)
	main_ctrl.call(&"select_tab", 0)
	main_ctrl.call(&"select_tab", 4)
	check_fn.call(
		not bool(cat_player.call(&"is_playing")) and not cat_player.is_processing(),
		"Returning to manually paused VideoClipPlayer keeps it paused"
	)

	root.remove_child(main_ctrl)
	main_ctrl.free()


## Verifies PlayheadOverlay setup, duration caching/invalidation, and pixel-step gating.
static func _test_timeline_overlay_and_cache(root: Node, check_fn: Callable) -> void:
	var ed_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if not (ed_res is PackedScene):
		check_fn.call(false, "beat_timeline_editor.tscn failed to load")
		return
	var ed_packed: PackedScene = ed_res
	var ed: Control = ed_packed.instantiate() as Control
	root.add_child(ed)
	ed.call(&"_load_breakdown_by_id", "hl2")
	var canvas: Control = ed.get_node(
		"MainSplit/LeftVideoPane/TimelinePanel/TimelineCanvas"
	) as Control
	var overlay: Control = canvas.get_node_or_null("PlayheadOverlay") as Control
	check_fn.call(
		overlay != null and overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"BeatTimelineEditor has PlayheadOverlay with MOUSE_FILTER_IGNORE"
	)

	var dur_1: float = float(ed.call(&"_get_timeline_duration_sec"))
	var cached_1: float = float(ed.get(&"_cached_duration_sec"))
	check_fn.call(
		dur_1 > 60.0 and is_equal_approx(dur_1, cached_1),
		"BeatTimelineEditor caches _cached_duration_sec for hl2 (%.1fs)" % dur_1
	)
	ed.call(&"_on_end_sec_changed", dur_1 + 500.0)
	var cached_2: float = float(ed.get(&"_cached_duration_sec"))
	check_fn.call(
		cached_2 < 0.0 or cached_2 >= dur_1 + 499.0,
		"BeatTimelineEditor updates _cached_duration_sec on end_sec edit"
	)
	var dur_2: float = float(ed.call(&"_get_timeline_duration_sec"))
	check_fn.call(
		dur_2 >= dur_1 + 499.0,
		"BeatTimelineEditor recomputes duration after cache invalidation"
	)

	# Hidden early return in _on_video_position_changed().
	ed.visible = false
	ed.set(&"_last_playhead_px", -1)
	ed.call(&"_on_video_position_changed", 120.0)
	check_fn.call(
		int(ed.get(&"_last_playhead_px")) == -1,
		"Hidden BeatTimelineEditor._on_video_position_changed() returns early"
	)

	root.remove_child(ed)
	ed.free()


## Creates a 3-frame probe verifying zero marker-canvas redraws on hl2_breakdown.json playback.
static func start_timeline_draw_probe(
	root: Node,
	check_fn: Callable,
	on_done: Callable
) -> void:
	var ed_res: Resource = ResourceLoader.load("res://scenes/ui/beat_timeline_editor.tscn")
	if not (ed_res is PackedScene):
		check_fn.call(false, "Timeline draw probe could not load beat_timeline_editor.tscn")
		on_done.call()
		return
	var ed_packed: PackedScene = ed_res
	var ed: Control = ed_packed.instantiate() as Control
	root.add_child(ed)
	ed.call(&"_load_breakdown_by_id", "hl2")
	var canvas: Control = ed.get_node(
		"MainSplit/LeftVideoPane/TimelinePanel/TimelineCanvas"
	) as Control
	var overlay: Control = canvas.get_node("PlayheadOverlay") as Control
	var state: Dictionary = {
		"frame": 0, "canvas_draws": 0, "overlay_draws": 0, "pixel_steps": 0
	}
	var probe: Node = Node.new()
	probe.set_script(_make_probe_script())
	probe.set(&"editor", ed)
	probe.set(&"canvas", canvas)
	probe.set(&"overlay", overlay)
	probe.set(&"state", state)
	probe.set(&"check_fn", check_fn)
	probe.set(&"on_done", on_done)
	root.add_child(probe)


## Builds a tiny Node script that steps 3 frames to measure real CanvasItem.draw callbacks.
static func _make_probe_script() -> GDScript:
	var scr: GDScript = GDScript.new()
	scr.source_code = (
		"extends Node\n"
		+ "var editor: Control\n"
		+ "var canvas: Control\n"
		+ "var overlay: Control\n"
		+ "var state: Dictionary\n"
		+ "var check_fn: Callable\n"
		+ "var on_done: Callable\n"
		+ "func _process(_delta: float) -> void:\n"
		+ "\tvar f: int = int(state['frame']) + 1\n"
		+ "\tstate['frame'] = f\n"
		+ "\tif f == 2:\n"
		+ "\t\tcanvas.draw.connect(func() -> void: state['canvas_draws'] += 1)\n"
		+ "\t\toverlay.draw.connect(func() -> void: state['overlay_draws'] += 1)\n"
		+ "\t\tvar dur: float = float(editor.call(&'_get_timeline_duration_sec'))\n"
		+ "\t\tvar prev_px: int = int(editor.get(&'_last_playhead_px'))\n"
		+ "\t\tfor i: int in range(300):\n"
		+ "\t\t\teditor.call(&'_on_video_position_changed', float(i) * (dur * 0.05 / 300.0))\n"
		+ "\t\t\tvar cur_px: int = int(editor.get(&'_last_playhead_px'))\n"
		+ "\t\t\tif cur_px != prev_px:\n"
		+ "\t\t\t\tstate['pixel_steps'] += 1\n"
		+ "\t\t\t\tprev_px = cur_px\n"
		+ "\telif f >= 4:\n"
		+ "\t\tvar c_draws: int = int(state['canvas_draws'])\n"
		+ "\t\tvar o_draws: int = int(state['overlay_draws'])\n"
		+ "\t\tvar steps: int = int(state['pixel_steps'])\n"
		+ "\t\tcheck_fn.call(c_draws == 0, 'Playback triggers 0 marker-canvas redraws')\n"
		+ "\t\tcheck_fn.call(o_draws > 0 and o_draws <= steps, 'PlayheadOverlay draws <= steps')\n"
		+ "\t\teditor.queue_free()\n"
		+ "\t\tqueue_free()\n"
		+ "\t\ton_done.call()\n"
	)
	scr.reload()
	return scr
