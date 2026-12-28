## Reusable 1080p60 MP4/WebM video clip player with loop, seek, credits, and GIF drag-drop.
class_name VideoClipPlayer
extends PanelContainer

## Emitted while playing when the playback position changes.
signal playback_position_changed(position_sec: float)

## Emitted after a user attaches a custom video or converted GIF clip to a beat.
signal clip_attached(beat_id: int, saved_path: String)

enum PackDlPhase { IDLE, METADATA, DOWNLOADING }

## Available playback speed multipliers (`0.5x` through `5.0x`).
const SPEED_PRESETS: Array[float] = [0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0]
const SEEK_STEP_SEC: float = 5.0
const SEEK_FINE_STEP_SEC: float = 1.0
const SEEK_JUMP_STEP_SEC: float = 10.0
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")
const _LOC_FALLBACK: Dictionary = {
	"install_media_pack_btn": "Install Media Pack (1-Click)",
	"cancel_media_pack_btn": "Cancel",
	"media_pack_checking_release": "Checking latest release for media pack...",
	"media_pack_downloading_fmt": "Downloading media pack: %s",
	"media_pack_download_cancelled": "Media pack download cancelled.",
	"media_pack_asset_missing": (
		"Media pack not yet uploaded on latest release. "
		+ "Use Import Local .zip or Open Media Folder."
	),
	"media_pack_download_failed": (
		"Failed to download media pack. Try again or use Import Local .zip."
	),
	"media_pack_untrusted_url": "Blocked untrusted media pack download URL.",
	"media_pack_rate_limited": (
		"GitHub API rate limit reached. Try again later or use Import Local .zip."
	)
}

## Enables drag-drop or file-picker attachment of custom clips onto the player.
@export var allow_custom_drop: bool = true

## Beat ID associated with the currently loaded clip (used when attaching custom clips).
var active_beat_id: int = 0

var _source_url: String = ""
var _source_author: String = ""
var _source_title: String = ""
var _fallback_loc_key: String = ""
var _fallback_arg: String = ""
var _current_clip_path: String = ""
var _stream_length: float = 0.0
var _is_seeking_drag: bool = false
var _is_converting: bool = false
var _active_task_ids: Array[int] = []
var _playback_speed: float = 1.0
var _paused_by_visibility: bool = false
var _pending_autoplay: bool = false
var _video_frame_normal_style: StyleBox = null
var _video_frame_focus_style: StyleBoxFlat = null
var _pack_dl_phase: int = PackDlPhase.IDLE
var _pack_dl_expected_bytes: int = 0
var _delete_tmp_after_import: bool = false

@onready var _video_frame: PanelContainer = $MainVBox/VideoFrame
@onready var _player: VideoStreamPlayer = (
	$MainVBox/VideoFrame/AspectContainer/VideoStreamPlayer
)
@onready var _fallback_overlay: VBoxContainer = $MainVBox/VideoFrame/FallbackOverlay
@onready var _fallback_label: Label = _fallback_overlay.get_node("FallbackLabel")
@onready var _media_pack_actions_row: HFlowContainer = (
	_fallback_overlay.get_node("MediaPackActionsRow")
)
@onready var _install_media_pack_btn: Button = _media_pack_actions_row.get_node(
	"InstallMediaPackBtn"
)
@onready var _get_media_pack_btn: Button = _media_pack_actions_row.get_node("GetMediaPackBtn")
@onready var _import_media_pack_btn: Button = _media_pack_actions_row.get_node(
	"ImportMediaPackBtn"
)
@onready var _open_media_folder_btn: Button = _media_pack_actions_row.get_node(
	"OpenMediaFolderBtn"
)
@onready var _media_pack_progress_row: HBoxContainer = (
	_fallback_overlay.get_node("MediaPackProgressRow")
)
@onready var _media_pack_progress: ProgressBar = (
	_media_pack_progress_row.get_node("MediaPackProgress")
)
@onready var _cancel_media_pack_btn: Button = (
	_media_pack_progress_row.get_node("CancelMediaPackBtn")
)
@onready var _fallback_action_btn: Button = _fallback_overlay.get_node("FallbackActionBtn")
@onready var _seek_slider: HSlider = $MainVBox/SeekRow/SeekSlider
@onready var _timecode_label: Label = $MainVBox/SeekRow/TimecodeLabel
@onready var _play_btn: Button = $MainVBox/ControlsRow/PlayPauseBtn
@onready var _loop_btn: Button = $MainVBox/ControlsRow/LoopBtn
@onready var _mute_btn: Button = $MainVBox/ControlsRow/MuteBtn
@onready var _speed_label: Label = $MainVBox/ControlsRow/SpeedLabel
@onready var _speed_option: OptionButton = $MainVBox/ControlsRow/SpeedOption
@onready var _attach_btn: Button = $MainVBox/ControlsRow/AttachBtn
@onready var _credit_btn: Button = $MainVBox/ControlsRow/CreditBtn
@onready var _caption_label: Label = $MainVBox/CaptionLabel
@onready var _file_dialog: FileDialog = $AttachFileDialog
@onready var _media_pack_dialog: FileDialog = $MediaPackFileDialog
@onready var _media_pack_http: HTTPRequest = $MediaPackHTTPRequest
@onready var _media_pack_poll_timer: Timer = $MediaPackPollTimer

## Connects UI controls, verifies invariants, checks FFmpeg extension, and disables idle process.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_play_btn.pressed.connect(_on_play_pause_pressed)
	_loop_btn.toggled.connect(_on_loop_toggled)
	_mute_btn.toggled.connect(_on_mute_toggled)
	_speed_option.item_selected.connect(_on_speed_selected)
	_attach_btn.pressed.connect(_on_attach_pressed)
	_credit_btn.pressed.connect(_on_credit_pressed)
	_fallback_action_btn.pressed.connect(_on_credit_pressed)
	_install_media_pack_btn.pressed.connect(_on_install_media_pack_pressed)
	_get_media_pack_btn.pressed.connect(_on_get_media_pack_pressed)
	_import_media_pack_btn.pressed.connect(_on_import_media_pack_pressed)
	_open_media_folder_btn.pressed.connect(_on_open_media_folder_pressed)
	_cancel_media_pack_btn.pressed.connect(_on_cancel_media_pack_pressed)
	_media_pack_http.request_completed.connect(_on_media_pack_http_completed)
	_media_pack_poll_timer.timeout.connect(_on_media_pack_poll_timeout)
	_seek_slider.drag_started.connect(_on_seek_drag_started)
	_seek_slider.drag_ended.connect(_on_seek_drag_ended)
	_seek_slider.value_changed.connect(_on_seek_value_changed)
	_seek_slider.gui_input.connect(_on_seek_slider_gui_input)
	_setup_video_frame_focus_styles()
	_video_frame.focus_entered.connect(_on_video_frame_focus_entered)
	_video_frame.focus_exited.connect(_on_video_frame_focus_exited)
	_video_frame.gui_input.connect(_on_video_frame_gui_input)
	_player.finished.connect(_on_video_finished)
	_file_dialog.file_selected.connect(_on_file_selected)
	_media_pack_dialog.file_selected.connect(_on_media_pack_zip_selected)
	Events.language_changed.connect(_on_language_changed)

	var win: Window = get_window()
	if win != null and not win.files_dropped.is_connected(_on_window_files_dropped):
		win.files_dropped.connect(_on_window_files_dropped)

	_populate_speed_options()
	ThemeBuilder.bind_option_tooltip(_speed_option)
	_player.loop = _loop_btn.button_pressed
	_mute_btn.set_pressed_no_signal(true)
	_player.volume_db = -80.0
	_player.speed_scale = _playback_speed
	_attach_btn.visible = allow_custom_drop
	_credit_btn.disabled = true
	_apply_localized_texts()
	_update_ffmpeg_availability_ui()

## Disconnects window drag-drop and language signals and reaps worker tasks on exit tree.
func _exit_tree() -> void:
	if _pack_dl_phase != PackDlPhase.IDLE:
		_media_pack_poll_timer.stop()
		_pack_dl_phase = PackDlPhase.IDLE
		_media_pack_http.cancel_request()
		MediaStoreHelper.cleanup_media_pack_tmp()
	_reap_worker_tasks()
	_is_converting = false
	var win: Window = get_window()
	if win != null and win.files_dropped.is_connected(_on_window_files_dropped):
		win.files_dropped.disconnect(_on_window_files_dropped)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)

## Pauses playback when hidden and resumes visibility-paused or deferred playback when shown.
func _notification(what: int) -> void:
	if what != NOTIFICATION_VISIBILITY_CHANGED or not is_node_ready():
		return
	if is_visible_in_tree():
		if _paused_by_visibility or _pending_autoplay:
			_paused_by_visibility = false
			_pending_autoplay = false
			if _player.stream != null:
				play()
	else:
		if is_playing():
			_paused_by_visibility = true
			_player.paused = true
			_play_btn.text = Loc.t("play_btn")
		set_process(false)

## Updates seek slider and timecode readout strictly while visible and playing.
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		if is_playing():
			_paused_by_visibility = true
			_player.paused = true
			_play_btn.text = Loc.t("play_btn")
		set_process(false)
		return
	if not _player.is_playing() or _player.paused:
		set_process(false)
		return
	var pos: float = _player.stream_position
	_refresh_length_if_needed()
	if not _is_seeking_drag:
		_seek_slider.set_value_no_signal(pos)
	_update_timecode_label(pos, _stream_length)
	playback_position_changed.emit(pos)

## Loads a video clip path with optional metadata (`beat_id`, `source_author`, `source_url`, etc.).
func load_clip(clip_path: String, meta: Dictionary = {}) -> void:
	stop()
	_current_clip_path = clip_path.strip_edges()
	active_beat_id = int(meta.get("beat_id", active_beat_id))

	var author: String = str(meta.get("source_author", ""))
	var title: String = str(meta.get("source_title", ""))
	_source_author = author
	_source_title = title
	_source_url = str(meta.get("source_url", ""))
	var caption: String = str(meta.get("caption", ""))

	_refresh_credit_button_text()
	_credit_btn.disabled = not SafeLauncherCls.is_valid_web_url(_source_url)

	_caption_label.text = caption
	_caption_label.visible = not caption.is_empty()

	if meta.has("loop"):
		set_loop_enabled(bool(meta.get("loop")))

	if _current_clip_path.is_empty():
		_player.stream = null
		if allow_custom_drop:
			var drop_key: String = (
				"clip_none_fallback" if DataStore.is_inline_video_supported()
				else "ffmpeg_unavailable"
			)
			_show_loc_fallback(drop_key)
		else:
			var empty_key: String = (
				"video_none_readonly_yt" if not _source_url.is_empty()
				else "video_none_readonly"
			)
			_show_loc_fallback(empty_key)
		return

	if not DataStore.is_inline_video_supported():
		_player.stream = null
		var no_inline_key: String = (
			"ffmpeg_missing_fallback" if not _source_url.is_empty()
			else "ffmpeg_unavailable"
		)
		_show_loc_fallback(no_inline_key)
		return

	var resolved_path: String = _resolve_media_path(_current_clip_path)
	if resolved_path.is_empty() or not DataStore.clip_file_exists(_current_clip_path):
		_player.stream = null
		if _current_clip_path.begins_with("res://assets/clips/"):
			_show_loc_fallback("clip_media_pack_missing_fmt", _current_clip_path.get_file())
		else:
			_show_loc_fallback("clip_not_found_fmt", _current_clip_path)
		return

	var stream_obj: Variant = ClassDB.instantiate(&"FFmpegVideoStream")
	if not (stream_obj is VideoStream):
		_show_loc_fallback("ffmpeg_init_failed")
		return

	var video_stream: VideoStream = stream_obj
	video_stream.set(&"file", resolved_path)
	_player.stream = video_stream
	_fallback_loc_key = ""
	_fallback_arg = ""
	_fallback_overlay.visible = false
	_media_pack_actions_row.visible = false
	_media_pack_progress_row.visible = false
	_fallback_action_btn.visible = false
	_stream_length = _player.get_stream_length()
	_seek_slider.max_value = maxf(_stream_length, 1.0)
	_seek_slider.set_value_no_signal(0.0)
	_update_timecode_label(0.0, _stream_length)

	var should_autoplay: bool = bool(meta.get("autoplay", true))
	if should_autoplay:
		if is_visible_in_tree():
			play()
		else:
			_pending_autoplay = true
			_play_btn.text = Loc.t("play_btn")
			set_process(false)
	else:
		_play_btn.text = Loc.t("play_btn")

## Loads the manifest or custom attached clip for a KGB beat ID (`1..55`).
func load_beat_clip(beat_id: int) -> void:
	active_beat_id = beat_id
	var info: Dictionary = DataStore.get_clip_info(beat_id)
	if info.is_empty():
		load_clip("", {"beat_id": beat_id})
		return
	var meta: Dictionary = info.duplicate(true)
	meta["beat_id"] = beat_id
	meta["loop"] = true
	meta["autoplay"] = true
	load_clip(str(info.get("clip_path", "")), meta)

## Starts or resumes video playback, deferring until visible if currently hidden.
func play() -> void:
	if _player.stream == null:
		return
	if not is_visible_in_tree():
		_pending_autoplay = true
		_paused_by_visibility = false
		_play_btn.text = Loc.t("play_btn")
		set_process(false)
		return
	_paused_by_visibility = false
	_pending_autoplay = false
	if _player.paused:
		_player.paused = false
	elif not _player.is_playing():
		_player.play()
	_player.speed_scale = _playback_speed
	_play_btn.text = Loc.t("pause_btn")
	set_process(true)

## Pauses video playback at the current timestamp and clears visibility resume flags.
func pause() -> void:
	_paused_by_visibility = false
	_pending_autoplay = false
	if _player.is_playing():
		_player.paused = true
	_play_btn.text = Loc.t("play_btn")
	set_process(false)

## Stops video playback and resets position to zero.
func stop() -> void:
	_paused_by_visibility = false
	_pending_autoplay = false
	_player.stop()
	_player.paused = false
	_play_btn.text = Loc.t("play_btn")
	_seek_slider.set_value_no_signal(0.0)
	_update_timecode_label(0.0, _stream_length)
	set_process(false)

## Stops playback and clears the active stream handle so the underlying file can be overwritten.
func release_stream() -> void:
	stop()
	_player.stream = null

## Seeks playback to `seconds` when supported by the active stream.
func seek(seconds: float) -> void:
	if _player.stream == null:
		return
	var target: float = maxf(seconds, 0.0)
	if _stream_length > 0.0:
		target = minf(target, _stream_length)
	_player.stream_position = target
	_seek_slider.set_value_no_signal(target)
	_update_timecode_label(target, _stream_length)

## Returns current playback timestamp in seconds.
func get_playback_position() -> float:
	return _player.stream_position

## Returns total stream length in seconds (`0.0` if unavailable).
func get_stream_length() -> float:
	_refresh_length_if_needed()
	return _stream_length

## Returns true if playback is actively running and unpaused.
func is_playing() -> bool:
	return _player.is_playing() and not _player.paused

## Sets playback speed multiplier (`0.5` to `5.0`) and syncs UI selector.
func set_playback_speed(speed: float) -> void:
	_playback_speed = clampf(speed, 0.5, 5.0)
	_player.speed_scale = _playback_speed
	for i: int in range(SPEED_PRESETS.size()):
		if is_equal_approx(SPEED_PRESETS[i], _playback_speed):
			_speed_option.select(i)
			ThemeBuilder.sync_option_tooltip(_speed_option)
			break

## Returns active playback speed multiplier (`0.5` to `5.0`).
func get_playback_speed() -> float:
	return _playback_speed

## Enables or disables clip looping.
func set_loop_enabled(enabled: bool) -> void:
	_loop_btn.set_pressed_no_signal(enabled)
	_player.loop = enabled

## Configures whether drag-drop custom clips are accepted and updates associated beat ID.
func set_allow_custom_drop(enabled: bool, beat_id: int = 0) -> void:
	allow_custom_drop = enabled
	if beat_id > 0:
		active_beat_id = beat_id
	if is_instance_valid(_attach_btn):
		_attach_btn.visible = allow_custom_drop

func _verify_invariants() -> void:
	for node: Variant in [
		_video_frame, _player, _fallback_overlay, _fallback_label,
		_media_pack_actions_row, _install_media_pack_btn, _get_media_pack_btn,
		_import_media_pack_btn, _open_media_folder_btn, _media_pack_progress_row,
		_media_pack_progress, _cancel_media_pack_btn, _fallback_action_btn,
		_seek_slider, _timecode_label, _play_btn, _loop_btn, _mute_btn,
		_speed_label, _speed_option, _attach_btn, _credit_btn, _file_dialog,
		_media_pack_dialog, _media_pack_http, _media_pack_poll_timer
	]:
		assert(node != null)

## Populates speed selector dropdown (`0.5x` through `5.0x`) with `1.0x` selected.
func _populate_speed_options() -> void:
	_speed_option.clear()
	for i: int in range(SPEED_PRESETS.size()):
		var spd: float = SPEED_PRESETS[i]
		_speed_option.add_item("%.1fx" % spd, i)
	_speed_option.select(1)
	ThemeBuilder.sync_option_tooltip(_speed_option)

## Updates localized labels on buttons, credit text, and fallback overlay.
func _apply_localized_texts() -> void:
	_play_btn.text = Loc.t("pause_btn") if is_playing() else Loc.t("play_btn")
	_loop_btn.text = Loc.t("loop_btn")
	_mute_btn.text = Loc.t("unmute_btn") if _mute_btn.button_pressed else Loc.t("mute_btn")
	_speed_label.text = Loc.t("speed_lbl")
	_attach_btn.text = Loc.t("attach_clip_btn")
	_fallback_action_btn.text = Loc.t("watch_yt_fallback_btn")
	_install_media_pack_btn.text = _loc_t("install_media_pack_btn")
	_get_media_pack_btn.text = Loc.t("get_media_pack_btn")
	_import_media_pack_btn.text = Loc.t("import_media_pack_btn")
	_open_media_folder_btn.text = Loc.t("open_media_folder_btn")
	_cancel_media_pack_btn.text = _loc_t("cancel_media_pack_btn")
	_file_dialog.title = Loc.t("attach_dialog_title")
	_file_dialog.ok_button_text = Loc.t("attach_ok_btn")
	_media_pack_dialog.title = Loc.t("media_pack_dialog_title")
	_media_pack_dialog.ok_button_text = Loc.t("media_pack_dialog_ok")
	_refresh_credit_button_text()
	if _fallback_overlay.visible and not _fallback_loc_key.is_empty():
		_show_loc_fallback(_fallback_loc_key, _fallback_arg)

## Updates the clickable source/credit button text using cached author, title, or URL.
func _refresh_credit_button_text() -> void:
	if not _source_author.is_empty():
		_credit_btn.text = "%s: %s" % [Loc.t("source_prefix"), _source_author]
	elif not _source_title.is_empty():
		_credit_btn.text = "%s: %s" % [Loc.t("source_prefix"), _source_title]
	elif not _source_url.is_empty():
		_credit_btn.text = Loc.t("open_yt_btn")
	else:
		_credit_btn.text = Loc.t("no_source_btn")
	_credit_btn.tooltip_text = (
		"%s\n%s" % [_credit_btn.text, _source_url] if not _source_url.is_empty()
		else _credit_btn.text
	)

## Checks inline video playback availability on initial ready.
func _update_ffmpeg_availability_ui() -> void:
	if not DataStore.is_inline_video_supported():
		_show_loc_fallback("ffmpeg_unavailable")
	else:
		_show_loc_fallback("select_clip_fallback")

func _loc_t(key: String) -> String:
	var val: String = Loc.t(key)
	return val if val != key else str(_LOC_FALLBACK.get(key, key))

func _show_loc_fallback(loc_key: String, arg: String = "") -> void:
	_fallback_loc_key = loc_key
	_fallback_arg = arg
	var msg: String = _loc_t(loc_key)
	if not arg.is_empty():
		msg = msg % arg
	_show_fallback(msg)

func _show_fallback(msg: String) -> void:
	_fallback_label.text = msg
	_fallback_overlay.visible = true
	var busy: bool = _is_converting or _pack_dl_phase != PackDlPhase.IDLE
	var show_pack_actions: bool = (
		(not busy)
		and DataStore.is_inline_video_supported()
		and _is_media_pack_fallback_state()
	)
	_media_pack_actions_row.visible = show_pack_actions
	_media_pack_progress_row.visible = (
		_pack_dl_phase != PackDlPhase.IDLE and DataStore.is_inline_video_supported()
	)
	var show_yt: bool = (not _source_url.is_empty()) and (not busy)
	_fallback_action_btn.visible = show_yt
	_fallback_action_btn.tooltip_text = _source_url if show_yt else ""

func _is_media_pack_fallback_state() -> bool:
	return _fallback_loc_key in [
		"clip_media_pack_missing_fmt", "media_pack_import_failed",
		"media_pack_import_unsafe", "media_pack_import_no_clips",
		"media_pack_import_limits", "media_pack_import_write_failed",
		"media_pack_import_done_missing_fmt", "media_pack_checking_release",
		"media_pack_downloading_fmt", "media_pack_download_cancelled",
		"media_pack_asset_missing", "media_pack_download_failed",
		"media_pack_untrusted_url", "media_pack_rate_limited"
	]

## Resolves `res://` or `user://` paths to filesystem paths for FFmpeg.
func _resolve_media_path(raw_path: String) -> String:
	return DataStore.resolve_media_path(raw_path)

## Refreshes cached stream duration if FFmpeg populated length asynchronously.
func _refresh_length_if_needed() -> void:
	if _stream_length <= 0.0 and _player.stream != null:
		var len_sec: float = _player.get_stream_length()
		if len_sec > 0.0:
			_stream_length = len_sec
			_seek_slider.max_value = len_sec

## Formats seconds as `MM:SS` and updates the timecode readout label.
func _update_timecode_label(pos_sec: float, total_sec: float) -> void:
	_timecode_label.text = "%s / %s" % [_format_time(pos_sec), _format_time(total_sec)]

## Formats non-negative seconds as `MM:SS`.
func _format_time(seconds: float) -> String:
	var whole: int = maxi(int(floor(seconds)), 0)
	var mins: int = whole / 60
	var secs: int = whole % 60
	return "%02d:%02d" % [mins, secs]

func _on_play_pause_pressed() -> void:
	if is_playing():
		pause()
	else:
		play()

func _on_loop_toggled(toggled_on: bool) -> void:
	_player.loop = toggled_on

func _on_mute_toggled(toggled_on: bool) -> void:
	_player.volume_db = -80.0 if toggled_on else 0.0
	_mute_btn.text = Loc.t("unmute_btn") if toggled_on else Loc.t("mute_btn")

func _on_speed_selected(index: int) -> void:
	if index >= 0 and index < SPEED_PRESETS.size():
		set_playback_speed(SPEED_PRESETS[index])

func _on_language_changed(_lang_code: String) -> void:
	_apply_localized_texts()

func _on_attach_pressed() -> void:
	if allow_custom_drop and not _is_converting:
		UIFeedbackCls.popup_clamped(_file_dialog, Vector2i(720, 480))

func _on_credit_pressed() -> void:
	SafeLauncherCls.open_web_url(_source_url)

func _on_get_media_pack_pressed() -> void:
	SafeLauncherCls.open_web_url(UpdateChecker.RELEASES_FALLBACK_URL)

func _on_import_media_pack_pressed() -> void:
	if not _is_converting and _pack_dl_phase == PackDlPhase.IDLE:
		UIFeedbackCls.popup_clamped(_media_pack_dialog, Vector2i(720, 480))

func _on_install_media_pack_pressed() -> void:
	if _is_converting or _pack_dl_phase != PackDlPhase.IDLE:
		return
	if not DataStore.is_inline_video_supported():
		return
	MediaStoreHelper.cleanup_media_pack_tmp()
	_pack_dl_phase = PackDlPhase.METADATA
	_pack_dl_expected_bytes = 0
	_media_pack_http.download_file = ""
	_media_pack_progress.value = 0.0
	_set_media_pack_buttons_disabled(true)
	_show_loc_fallback("media_pack_checking_release")
	var hdrs: PackedStringArray = PackedStringArray([
		"Accept: application/vnd.github+json", "User-Agent: KGB-Agent"
	])
	if _media_pack_http.request(
		MediaStoreHelper.MEDIA_PACK_RELEASE_API_URL, hdrs, HTTPClient.METHOD_GET
	) != OK:
		_fail_media_pack_download("media_pack_download_failed")

func _on_cancel_media_pack_pressed() -> void:
	_media_pack_poll_timer.stop()
	_pack_dl_phase = PackDlPhase.IDLE
	_pack_dl_expected_bytes = 0
	_media_pack_http.cancel_request()
	_media_pack_http.download_file = ""
	MediaStoreHelper.cleanup_media_pack_tmp()
	_media_pack_progress.value = 0.0
	_set_media_pack_buttons_disabled(false)
	_show_loc_fallback("media_pack_download_cancelled")

func _on_media_pack_poll_timeout() -> void:
	if _pack_dl_phase != PackDlPhase.DOWNLOADING:
		_media_pack_poll_timer.stop()
		return
	var dl_bytes: int = _media_pack_http.get_downloaded_bytes()
	var total_bytes: int = _media_pack_http.get_body_size()
	if total_bytes <= 0:
		total_bytes = _pack_dl_expected_bytes
	if total_bytes > 0:
		_media_pack_progress.value = clampf(float(dl_bytes) * 100.0 / float(total_bytes), 0.0, 100.0)
	_show_loc_fallback(
		"media_pack_downloading_fmt",
		MediaStoreHelper.format_download_progress(dl_bytes, total_bytes)
	)

func _on_media_pack_http_completed(
	result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray
) -> void:
	if _pack_dl_phase == PackDlPhase.IDLE:
		return
	if _pack_dl_phase == PackDlPhase.METADATA:
		_handle_media_pack_metadata_response(result, response_code, body)
		return
	_media_pack_poll_timer.stop()
	_pack_dl_phase = PackDlPhase.IDLE
	_media_pack_http.download_file = ""
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_media_pack_download("media_pack_download_failed")
		return
	_media_pack_progress.value = 100.0
	_delete_tmp_after_import = true
	_start_media_pack_import(MediaStoreHelper.MEDIA_PACK_TMP_ZIP_PATH)

func _handle_media_pack_metadata_response(
	result: int, response_code: int, body: PackedByteArray
) -> void:
	if response_code == 403 or response_code == 429:
		_fail_media_pack_download("media_pack_rate_limited")
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail_media_pack_download("media_pack_download_failed")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		_fail_media_pack_download("media_pack_download_failed")
		return
	var asset: Dictionary = MediaStoreHelper.parse_media_pack_release_asset(parsed as Dictionary)
	if not bool(asset.get("ok", false)):
		var err_code: String = str(asset.get("error", ""))
		var loc_key: String = (
			"media_pack_untrusted_url" if err_code == "untrusted_url"
			else "media_pack_asset_missing"
		)
		_fail_media_pack_download(loc_key, err_code != "untrusted_url")
		return
	_pack_dl_phase = PackDlPhase.DOWNLOADING
	_pack_dl_expected_bytes = int(asset.get("size", 0))
	_media_pack_http.download_file = MediaStoreHelper.MEDIA_PACK_TMP_ZIP_PATH
	if _media_pack_http.request(
		str(asset.get("url", "")),
		PackedStringArray(["User-Agent: KGB-Agent"]),
		HTTPClient.METHOD_GET
	) != OK:
		_fail_media_pack_download("media_pack_download_failed")
		return
	_media_pack_poll_timer.start()
	_show_loc_fallback(
		"media_pack_downloading_fmt",
		MediaStoreHelper.format_download_progress(0, _pack_dl_expected_bytes)
	)

func _fail_media_pack_download(loc_key: String, highlight_local: bool = false) -> void:
	_media_pack_poll_timer.stop()
	_pack_dl_phase = PackDlPhase.IDLE
	_pack_dl_expected_bytes = 0
	_media_pack_http.download_file = ""
	MediaStoreHelper.cleanup_media_pack_tmp()
	_media_pack_progress.value = 0.0
	_set_media_pack_buttons_disabled(false)
	_show_loc_fallback(loc_key)
	if highlight_local and _import_media_pack_btn.visible:
		_import_media_pack_btn.grab_focus()

func _set_media_pack_buttons_disabled(disabled: bool) -> void:
	_install_media_pack_btn.disabled = disabled
	_get_media_pack_btn.disabled = disabled
	_import_media_pack_btn.disabled = disabled
	_open_media_folder_btn.disabled = disabled

func _on_open_media_folder_pressed() -> void:
	SafeLauncherCls.open_media_pack_folder()

func _on_media_pack_zip_selected(zip_path: String) -> void:
	_start_media_pack_import(zip_path)

func _on_seek_drag_started() -> void:
	_is_seeking_drag = true

func _on_seek_drag_ended(value_changed: bool) -> void:
	_is_seeking_drag = false
	if value_changed:
		seek(_seek_slider.value)

func _on_seek_value_changed(new_value: float) -> void:
	if _is_seeking_drag:
		_update_timecode_label(new_value, _stream_length)
		return
	seek(new_value)

## Prepares normal and 2px focus-ring panel StyleBoxes for `_video_frame`.
func _setup_video_frame_focus_styles() -> void:
	_video_frame_normal_style = _video_frame.get_theme_stylebox(&"panel")
	var focus_box: StyleBoxFlat = null
	if _video_frame_normal_style is StyleBoxFlat:
		focus_box = (_video_frame_normal_style as StyleBoxFlat).duplicate() as StyleBoxFlat
	else:
		focus_box = StyleBoxFlat.new()
		focus_box.bg_color = ThemeBuilder.BG_BASE
		focus_box.corner_radius_top_left = 4
		focus_box.corner_radius_top_right = 4
		focus_box.corner_radius_bottom_right = 4
		focus_box.corner_radius_bottom_left = 4
	focus_box.border_width_left = 2
	focus_box.border_width_top = 2
	focus_box.border_width_right = 2
	focus_box.border_width_bottom = 2
	focus_box.border_color = ThemeBuilder.FOCUS_RING
	_video_frame_focus_style = focus_box

func _on_video_frame_focus_entered() -> void:
	if _video_frame_focus_style != null:
		_video_frame.add_theme_stylebox_override(&"panel", _video_frame_focus_style)

func _on_video_frame_focus_exited() -> void:
	if _video_frame_normal_style != null:
		_video_frame.add_theme_stylebox_override(&"panel", _video_frame_normal_style)

func _seek_relative(delta_sec: float) -> void:
	var cur_pos: float = _player.stream_position if _player.is_playing() else _seek_slider.value
	seek(cur_pos + delta_sec)

## Handles playback keyboard shortcuts when `_video_frame` is focused.
func _on_video_frame_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.ctrl_pressed or key_ev.meta_pressed or key_ev.alt_pressed:
		return
	match key_ev.keycode:
		KEY_SPACE, KEY_K:
			if not key_ev.echo:
				_on_play_pause_pressed()
			_video_frame.accept_event()
		KEY_LEFT:
			var step_sec: float = SEEK_FINE_STEP_SEC if key_ev.shift_pressed else SEEK_STEP_SEC
			_seek_relative(-step_sec)
			_video_frame.accept_event()
		KEY_RIGHT:
			var step_sec: float = SEEK_FINE_STEP_SEC if key_ev.shift_pressed else SEEK_STEP_SEC
			_seek_relative(step_sec)
			_video_frame.accept_event()
		KEY_J:
			_seek_relative(-SEEK_JUMP_STEP_SEC)
			_video_frame.accept_event()
		KEY_L:
			_seek_relative(SEEK_JUMP_STEP_SEC)
			_video_frame.accept_event()
		KEY_M:
			if not key_ev.echo:
				_mute_btn.button_pressed = not _mute_btn.button_pressed
			_video_frame.accept_event()
		KEY_R:
			if not key_ev.echo:
				_loop_btn.button_pressed = not _loop_btn.button_pressed
			_video_frame.accept_event()

## Handles Left/Right keyboard scrubbing on `_seek_slider` in practical +/-5s (+/-1s Shift) steps.
func _on_seek_slider_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.ctrl_pressed or key_ev.meta_pressed or key_ev.alt_pressed:
		return
	if key_ev.keycode == KEY_LEFT or key_ev.keycode == KEY_RIGHT:
		var dir: float = -1.0 if key_ev.keycode == KEY_LEFT else 1.0
		var step_sec: float = SEEK_FINE_STEP_SEC if key_ev.shift_pressed else SEEK_STEP_SEC
		_seek_relative(dir * step_sec)
		_seek_slider.accept_event()

func _on_video_finished() -> void:
	if not _player.loop:
		_play_btn.text = Loc.t("play_btn")
		set_process(false)

func _on_window_files_dropped(files: PackedStringArray) -> void:
	if not allow_custom_drop or not is_visible_in_tree() or files.is_empty():
		return
	var mouse_pos: Vector2 = get_global_mouse_position()
	if not get_global_rect().has_point(mouse_pos):
		return
	_handle_custom_clip_file(files[0])

func _on_file_selected(file_path: String) -> void:
	_handle_custom_clip_file(file_path)

## Imports MP4/WebM/OGV off the main thread or converts GIF to MP4 via ffmpeg.
func _handle_custom_clip_file(source_path: String) -> void:
	if _is_converting or active_beat_id <= 0:
		return
	var ext: String = source_path.get_extension().to_lower()
	if ext == "mp4" or ext == "webm" or ext == "ogv":
		_start_video_clip_import(source_path)
		return
	if ext == "gif":
		_start_gif_clip_conversion(source_path)

## Prepares and dispatches an async custom video clip copy onto WorkerThreadPool.
func _start_video_clip_import(source_path: String) -> void:
	var target_beat: int = active_beat_id
	var plan: Dictionary = DataStore.prepare_custom_clip_copy(source_path, target_beat)
	if plan.is_empty():
		_show_loc_fallback("clip_import_failed")
		return
	var dest_user_path: String = str(plan.get("dest_path", ""))
	if not bool(plan.get("needs_copy", true)):
		_finalize_custom_clip(target_beat, dest_user_path)
		return
	var src_abs: String = str(plan.get("src_abs", ""))
	var dest_abs: String = str(plan.get("dest_abs", ""))
	if _is_path_currently_loaded(dest_user_path, dest_abs):
		release_stream()
	_is_converting = true
	_show_loc_fallback("clip_copying")
	var task_id: int = WorkerThreadPool.add_task(
		_worker_copy_custom_clip.bind(src_abs, dest_abs, target_beat, dest_user_path),
		false,
		"CustomClipCopy"
	)
	_active_task_ids.append(task_id)

## Dispatches an async GIF-to-MP4 ffmpeg conversion onto WorkerThreadPool.
func _start_gif_clip_conversion(source_path: String) -> void:
	var target_beat: int = active_beat_id
	var out_user_path: String = "%s/beat_%02d_custom.mp4" % [
		DataStore.CUSTOM_CLIPS_DIR,
		target_beat
	]
	var out_abs_path: String = ProjectSettings.globalize_path(out_user_path)
	if _is_path_currently_loaded(out_user_path, out_abs_path):
		release_stream()
	_is_converting = true
	_show_loc_fallback("gif_converting")
	var task_id: int = WorkerThreadPool.add_task(
		func() -> void:
			var args: PackedStringArray = PackedStringArray([
				"-y",
				"-i", source_path,
				"-movflags", "faststart",
				"-pix_fmt", "yuv420p",
				"-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2",
				out_abs_path
			])
			var output: Array = []
			var code: int = OS.execute("ffmpeg", args, output, true)
			call_deferred(&"_on_gif_conversion_finished", target_beat, out_user_path, code == 0),
		false,
		"GifClipConvert"
	)
	_active_task_ids.append(task_id)

## Worker routine copying a custom beat clip off the main thread.
func _worker_copy_custom_clip(
	src_abs: String,
	dest_abs: String,
	target_beat: int,
	dest_user_path: String
) -> void:
	var copy_err: Error = MediaStoreHelper.copy_file_atomic(src_abs, dest_abs)
	call_deferred(&"_on_custom_clip_copy_finished", target_beat, dest_user_path, copy_err == OK)

## Finalizes background custom video clip copy on the main thread.
func _on_custom_clip_copy_finished(
	beat_id: int, dest_user_path: String, success: bool
) -> void:
	_reap_worker_tasks()
	_is_converting = false
	if not is_inside_tree():
		return
	if not success or not FileAccess.file_exists(dest_user_path):
		if beat_id == active_beat_id:
			_show_loc_fallback("clip_import_failed")
		return
	_finalize_custom_clip(beat_id, dest_user_path)

## Finalizes background GIF-to-MP4 conversion on the main thread.
func _on_gif_conversion_finished(beat_id: int, out_user_path: String, success: bool) -> void:
	_reap_worker_tasks()
	_is_converting = false
	if not is_inside_tree():
		return
	if not success or not FileAccess.file_exists(out_user_path):
		if beat_id == active_beat_id:
			_show_loc_fallback("gif_convert_failed")
		return
	_finalize_custom_clip(beat_id, out_user_path)

## Registers a copied/converted `user://` clip with DataStore and reloads if beat is active.
func _finalize_custom_clip(beat_id: int, dest_user_path: String) -> void:
	var saved: String = DataStore.import_custom_clip(dest_user_path, beat_id)
	if not saved.is_empty():
		clip_attached.emit(beat_id, saved)
		if beat_id == active_beat_id:
			load_beat_clip(beat_id)
	elif beat_id == active_beat_id:
		_show_loc_fallback("clip_import_failed")

## Returns true if the currently loaded stream matches the given destination clip path.
func _is_path_currently_loaded(dest_user_path: String, dest_abs: String) -> bool:
	if _current_clip_path.is_empty():
		return false
	if _current_clip_path == dest_user_path:
		return true
	var cur_abs: String = _resolve_media_path(_current_clip_path)
	return not cur_abs.is_empty() and cur_abs.simplify_path() == dest_abs.simplify_path()

## Waits for and clears all tracked WorkerThreadPool task IDs.
func _reap_worker_tasks() -> void:
	for tid: int in _active_task_ids:
		WorkerThreadPool.wait_for_task_completion(tid)
	_active_task_ids.clear()

## Dispatches off-main-thread media-pack ZIP extraction onto WorkerThreadPool.
func _start_media_pack_import(zip_path: String) -> void:
	if _is_converting:
		return
	var trimmed: String = zip_path.strip_edges()
	if trimmed.is_empty():
		return
	var zip_abs: String = ProjectSettings.globalize_path(trimmed)
	var dest_abs: String = ProjectSettings.globalize_path(MediaStoreHelper.MEDIA_PACK_CLIPS_DIR)
	_is_converting = true
	_show_loc_fallback("media_pack_importing")
	var task_id: int = WorkerThreadPool.add_task(
		_worker_import_media_pack.bind(zip_abs, dest_abs),
		false,
		"MediaPackZipImport"
	)
	_active_task_ids.append(task_id)

## Worker routine extracting validated MP4 clips from a media-pack ZIP archive.
func _worker_import_media_pack(zip_abs: String, dest_abs: String) -> void:
	var progress_cb: Callable = func(done: int, total: int) -> void:
		call_deferred(&"_on_media_pack_import_progress", done, total)
	var result: Dictionary = MediaStoreHelper.extract_media_pack_zip(
		zip_abs, dest_abs, progress_cb
	)
	call_deferred(&"_on_media_pack_import_finished", result)

## Updates fallback status text with live extraction progress on the main thread.
func _on_media_pack_import_progress(done: int, total: int) -> void:
	if not is_inside_tree() or not _is_converting:
		return
	_show_loc_fallback("media_pack_importing_fmt", "%d/%d" % [done, total])

## Finalizes background media-pack ZIP extraction and reloads the active clip if now available.
func _on_media_pack_import_finished(result: Dictionary) -> void:
	_reap_worker_tasks()
	_is_converting = false
	_set_media_pack_buttons_disabled(false)
	if _delete_tmp_after_import:
		_delete_tmp_after_import = false
		MediaStoreHelper.cleanup_media_pack_tmp()
	if not is_inside_tree():
		return
	if not bool(result.get("ok", false)):
		_show_loc_fallback(_media_pack_error_key(str(result.get("error_code", ""))))
		return
	if not _current_clip_path.is_empty() and DataStore.clip_file_exists(_current_clip_path):
		load_clip(_current_clip_path, {
			"beat_id": active_beat_id,
			"source_author": _source_author,
			"source_title": _source_title,
			"source_url": _source_url,
			"caption": _caption_label.text,
			"loop": _loop_btn.button_pressed,
			"autoplay": true
		})
		return
	var count_str: String = str(int(result.get("extracted_count", 0)))
	_show_loc_fallback("media_pack_import_done_missing_fmt", count_str)

## Maps `MediaStoreHelper.extract_media_pack_zip` error codes to localization keys.
func _media_pack_error_key(error_code: String) -> String:
	match error_code:
		"unsafe_entry":
			return "media_pack_import_unsafe"
		"no_clips":
			return "media_pack_import_no_clips"
		"too_many_entries", "file_too_large", "archive_too_large":
			return "media_pack_import_limits"
		"write_failed":
			return "media_pack_import_write_failed"
		_:
			return "media_pack_import_failed"
